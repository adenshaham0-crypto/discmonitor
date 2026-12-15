--!strict
-- Turns a Rojo project into Instances, and runs the scripts in it.
--
--  * build(): default.project.json + the folders it points at -> the DataModel, with Rojo's file rules
--    (X.luau -> ModuleScript, X.server.luau -> Script, X.client.luau -> LocalScript, directory -> Folder,
--    init.*.luau -> the directory itself becomes the script).
--  * require(): by Instance, or by string resolved against the instance tree the way Roblox does ("./X" is a sibling
--    of the requiring script, "../X" a child of its grandparent, "@self/X" a child of the script, "@game/..." from
--    the DataModel). Every context (the server, each client) has its own module cache.
--  * run(): starts a Script / LocalScript in a context.
--
-- Chunks are named after their source file ("src/server/Main.server.luau:12: ..."), because the people reading
-- these errors have the files and no Studio.

local fs = require("@lune/fs")
local luau = require("@lune/luau")
local serde = require("@lune/serde")

local ApiDump = require("./ApiDump")
local Enums = require("./Enums")
local Environment = require("./Environment")
local Errors = require("./Errors")
local Instances = require("./Instances")
local Json = require("./Json")
local Types = require("./Types")

local Color = require("../datatypes/Color")
local Vector = require("../datatypes/Vector")

local Loader = {}

-- Building ---------------------------------------------------------------------------------------------------------

local SCRIPT_SUFFIXES: { { string } } = {
	{ ".server.luau", "Script" },
	{ ".client.luau", "LocalScript" },
	{ ".server.lua", "Script" },
	{ ".client.lua", "LocalScript" },
	{ ".luau", "ModuleScript" },
	{ ".lua", "ModuleScript" },
}

local function joinPath(a: string, b: string): string
	if a == "" or a == "." then
		return b
	end
	return if string.sub(a, -1) == "/" then a .. b else a .. "/" .. b
end

local function parentDirectory(path: string): string
	return string.match(path, "^(.*)/[^/]*$") or "."
end

local function endsWith(text: string, suffix: string): boolean
	return #text >= #suffix and string.sub(text, -#suffix) == suffix
end

-- { name, className } for a script file name, or nil for any other file.
local function scriptKind(fileName: string): (string?, string?)
	for _, entry in SCRIPT_SUFFIXES do
		if endsWith(fileName, entry[1]) then
			return string.sub(fileName, 1, #fileName - #entry[1]), entry[2]
		end
	end
	return nil, nil
end

local function newScript(world: any, className: string, name: string, path: string): any
	local rec = Instances.create(world, className, false)
	rec.name = name
	rec.sourcePath = path
	return rec
end

-- Converts a value from a project file's "$properties" into what the property expects.
local function convertProperty(rec: any, key: string, value: any): any
	local declared = Instances.propertyType(rec, key)
	if declared == nil then
		error(`[harness] {rec.className}.{key} (set in $properties) is not a property of {rec.className}`, 0)
	end
	if type(value) == "table" and #value > 0 then
		if declared == "Vector3" then
			return Vector.v3(value[1], value[2], value[3])
		elseif declared == "Vector2" then
			return Vector.v2(value[1], value[2])
		elseif declared == "Color3" then
			return Color.c3(value[1], value[2], value[3])
		end
		error(`[harness] $properties.{key}: array values are only supported for Vector3, Vector2 and Color3`, 0)
	elseif type(value) == "table" then
		error(`[harness] $properties.{key}: explicit property syntax is not supported by the headless runtime`, 0)
	elseif type(value) == "string" and string.sub(declared, 1, 4) == "Enum" then
		local item = Enums.item(string.sub(declared, 5), value)
		if item == nil then
			error(`[harness] $properties.{key}: "{value}" is not an item of {declared}`, 0)
		end
		return item
	end
	return value
end

local buildPath: (world: any, path: string, name: string) -> any

local function addDirectoryChildren(world: any, parent: any, directory: string)
	local entries = fs.readDir(directory)
	table.sort(entries)
	for _, entry in entries do
		local baseName = scriptKind(entry)
		if baseName == "init" then
			continue
		end
		local child = buildPath(world, joinPath(directory, entry), entry)
		if child ~= nil then
			Instances.setParent(child, parent)
		end
	end
end

-- Builds the instance for one file or directory (nil for files Rojo would also ignore).
function buildPath(world: any, path: string, name: string): any
	if fs.isDir(path) then
		local rec = nil
		for _, entry in SCRIPT_SUFFIXES do
			local initPath = joinPath(path, "init" .. entry[1])
			if fs.isFile(initPath) then
				rec = newScript(world, entry[2], name, initPath)
				break
			end
		end
		if rec == nil then
			rec = Instances.create(world, "Folder", false)
			rec.name = name
		end
		addDirectoryChildren(world, rec, path)
		return rec
	end
	local baseName, className = scriptKind(name)
	if baseName ~= nil and className ~= nil then
		return newScript(world, className, baseName, path)
	elseif endsWith(name, ".meta.json") or name == ".gitkeep" or name == ".DS_Store" then
		return nil
	elseif endsWith(name, ".json") then
		-- Rojo turns a plain JSON file into a ModuleScript that returns the decoded value.
		local rec = newScript(world, "ModuleScript", string.sub(name, 1, -6), path)
		rec.jsonModule = true
		return rec
	elseif endsWith(name, ".txt") then
		local rec = Instances.create(world, "StringValue", false)
		rec.name = string.sub(name, 1, -5)
		Instances.rawSet(rec, "Value", fs.readFile(path))
		return rec
	end
	error(`[harness] {path}: the headless runtime does not know how Rojo maps this file type`, 0)
end

local function buildNode(world: any, node: any, name: string, parent: any, projectDirectory: string): any
	local className: string? = node["$className"]
	local path: string? = node["$path"]
	local rec
	if parent ~= nil and parent.className == "DataModel" then
		-- Children of the DataModel are services: named after their class unless the project says otherwise.
		rec = world:service(className or name)
	elseif path ~= nil then
		rec = buildPath(world, joinPath(projectDirectory, path), name)
		if rec == nil then
			error(`[harness] {name}: $path "{path}" does not produce an instance`, 0)
		end
	else
		local inferred = className
		if inferred == nil and parent ~= nil and ApiDump.hasClass(name) then
			-- Rojo infers well-known containers such as StarterPlayer.StarterPlayerScripts from their name.
			inferred = name
		end
		if inferred == nil then
			error(`[harness] project node "{name}" has neither $className nor $path`, 0)
		end
		local existing = parent and Instances.findChild(parent, name, nil)
		if existing ~= nil and existing.className == inferred then
			rec = existing
		else
			rec = Instances.create(world, inferred, false)
		end
	end
	if path ~= nil and parent ~= nil and parent.className == "DataModel" then
		addDirectoryChildren(world, rec, joinPath(projectDirectory, path))
	end
	rec.name = if parent ~= nil and parent.className == "DataModel" then rec.name else name

	local properties: { [string]: any } = node["$properties"] or {}
	for key, value in properties do
		Instances.set(rec, key, convertProperty(rec, key, value))
	end
	if rec.parent == nil and parent ~= nil then
		Instances.setParent(rec, parent)
	end

	local childNames = {}
	for key in node do
		if type(key) == "string" and string.sub(key, 1, 1) ~= "$" then
			table.insert(childNames, key)
		end
	end
	table.sort(childNames)
	for _, childName in childNames do
		buildNode(world, node[childName], childName, rec, projectDirectory)
	end
	return rec
end

-- Fills the world's DataModel from a Rojo project file.
function Loader.build(world: any, projectPath: string)
	if not fs.isFile(projectPath) then
		error(`[harness] Rojo project file not found: {projectPath} (paths are relative to the working directory)`, 0)
	end
	local ok, project = pcall(serde.decode, "json" :: any, fs.readFile(projectPath))
	if not ok or type(project) ~= "table" or type(project.tree) ~= "table" then
		error(`[harness] {projectPath} is not a valid Rojo project file`, 0)
	end
	local tree = project.tree
	if tree["$className"] ~= "DataModel" then
		error(`[harness] {projectPath}: the headless runtime needs a place project (tree.$className = "DataModel")`, 0)
	end
	local directory = parentDirectory(projectPath)
	local names = {}
	for key in tree do
		if type(key) == "string" and string.sub(key, 1, 1) ~= "$" then
			table.insert(names, key)
		end
	end
	table.sort(names)
	for _, name in names do
		buildNode(world, tree[name], name, world.gameRec, directory)
	end
end

-- Creates a script from source text (fixtures and self-tests that do not need files).
function Loader.createScript(world: any, className: string, name: string, source: string, parent: any): any
	if className ~= "Script" and className ~= "LocalScript" and className ~= "ModuleScript" then
		error(`[harness] createScript: "{className}" is not a script class`, 0)
	end
	local rec = Instances.create(world, className, false)
	rec.name = name
	rec.source = source
	if parent ~= nil then
		Instances.setParent(rec, parent)
	end
	return rec
end

-- Loading ----------------------------------------------------------------------------------------------------------

local function chunkName(rec: any): string
	if rec.sourcePath ~= nil then
		return "@" .. rec.sourcePath
	end
	return "=" .. Instances.fullName(rec)
end

-- "src/server/Main.server.luau" or the instance path, for messages.
function Loader.describe(rec: any): string
	return rec.sourcePath or Instances.fullName(rec)
end

local function sourceOf(rec: any): string
	if rec.source == nil then
		local text = fs.readFile(rec.sourcePath)
		if rec.jsonModule then
			text = "return game:GetService('HttpService'):JSONDecode(" .. string.format("%q", text) .. ")"
		end
		rec.source = text
	end
	return rec.source
end

local function compile(world: any, ctx: any, rec: any): (...any) -> ...any
	local env = Environment.script(world, ctx, rec.proxy, function(target: any): any
		return Loader.require(world, ctx, rec, target)
	end)
	local ok, chunk = pcall(luau.load, sourceOf(rec), {
		debugName = chunkName(rec),
		environment = env,
		injectGlobals = false,
	})
	if not ok then
		local message = Errors.message(chunk)
		message = string.gsub(message, "^syntax error: ", "")
		error(message, 0)
	end
	return chunk
end

local function resolveString(world: any, ctx: any, from: any, path: string): any
	if from == nil then
		error("require with a string path needs a calling script", 0)
	end
	local segments = string.split(path, "/")
	local first = segments[1]
	local current
	if first == "." then
		current = from.parent
	elseif first == ".." then
		current = from.parent and from.parent.parent
	elseif first == "@self" then
		current = from
	elseif first == "@game" then
		current = world.gameRec
	elseif string.sub(first, 1, 1) == "@" then
		error(`[harness] require("{path}"): the alias {first} is not supported by the headless runtime`, 0)
	else
		error(`require path must start with a valid prefix: ./, ../, or @ (got "{path}")`, 0)
	end
	local walked = first
	for i = 2, #segments do
		local segment = segments[i]
		if current == nil then
			break
		end
		if segment == "" or segment == "." then
			continue
		elseif segment == ".." then
			current = current.parent
		else
			local child = Instances.findChild(current, segment, ctx)
			if child == nil then
				error(
					`error requiring module "{path}": {Instances.describe(current)} has no child named "{segment}" `
						.. `(resolved from {Loader.describe(from)})`,
					0
				)
			end
			current = child
		end
		walked ..= "/" .. segment
	end
	if current == nil then
		error(`error requiring module "{path}": the path leaves the instance tree after "{walked}"`, 0)
	end
	return current
end

-- require() as seen by a script (`from`, nil for scenario code) running in `ctx`.
function Loader.require(world: any, ctx: any, from: any, target: any): any
	local rec
	if type(target) == "string" then
		rec = resolveString(world, ctx, from, target)
	else
		rec = Instances.record(target)
		if rec == nil then
			if type(target) == "number" then
				error("[harness] require(assetId) is not available in the headless runtime", 0)
			end
			error("Attempted to call require with invalid argument(s).", 0)
		end
	end
	if rec.className ~= "ModuleScript" then
		error(`Attempted to call require with a {rec.className} ({Instances.fullName(rec)}); only ModuleScripts can be required`, 0)
	end

	local scheduler = world.scheduler
	local entry = ctx.modules[rec]
	if entry == nil then
		entry = { state = "loading", waiters = {}, value = nil, thread = nil }
		ctx.modules[rec] = entry
		local okCompile, chunk = pcall(compile, world, ctx, rec)
		if not okCompile then
			entry.state = "error"
			world:log("error", ctx, Errors.message(chunk), "")
			error("Requested module experienced an error while loading", 0)
		end
		local thread = scheduler:create(ctx, chunk, {
			silent = true,
			onDone = function(ok: boolean, ...: any)
				if ok then
					if select("#", ...) ~= 1 then
						entry.state = "error"
						world:log(
							"error",
							ctx,
							`{Loader.describe(rec)}: Module code did not return exactly one value`,
							""
						)
					else
						entry.state = "done"
						entry.value = (...)
					end
				else
					local failure: any = ...
					entry.state = "error"
					world:log("error", ctx, failure.value, failure.traceback)
				end
				for _, waiter in entry.waiters do
					scheduler:defer(waiter)
				end
				entry.waiters = {}
			end,
		})
		entry.thread = thread
		scheduler:run(thread)
	elseif entry.state == "loading" then
		local status = coroutine.status(entry.thread)
		if status == "normal" or status == "running" then
			error(
				`Requested module was required recursively: {Loader.describe(rec)} is still loading and requires `
					.. `{if from then Loader.describe(from) else "the caller"} (directly or through other modules), which requires it back`,
				0
			)
		end
	end
	if entry.state == "loading" then
		-- The module yielded while loading: wait for it, as Roblox does.
		table.insert(entry.waiters, scheduler:currentThread(`require({Instances.fullName(rec)})`))
		coroutine.yield()
	end
	if entry.state == "done" then
		return entry.value
	end
	error("Requested module experienced an error while loading", 0)
end

-- Running ----------------------------------------------------------------------------------------------------------

-- Starts a Script or LocalScript in a context (once per context).
function Loader.run(world: any, ctx: any, rec: any)
	if ctx.running[rec] or ctx.dead then
		return
	end
	if Instances.get(rec, "Enabled") == false then
		return
	end
	ctx.running[rec] = true
	local ok, chunk = pcall(compile, world, ctx, rec)
	if not ok then
		world:log("error", ctx, Errors.message(chunk), "")
		return
	end
	world.scheduler:spawnIn(ctx, chunk)
end

local function runnableBy(rec: any, ctx: any): boolean
	if rec.className == "Script" then
		return ctx.kind == "server"
	elseif rec.className == "LocalScript" then
		return ctx.kind == "client" and Instances.visibleTo(rec, ctx)
	end
	return false
end

-- Whether `rec` sits somewhere scripts of its kind run, for this context.
local function inRunningContainer(world: any, rec: any, ctx: any): boolean
	local current = rec.parent
	while current ~= nil do
		if ctx.kind == "server" then
			if current.className == "ServerScriptService" or current.className == "Workspace" then
				return true
			end
		else
			local player = ctx.playerRec
			if current == player then
				-- PlayerScripts, PlayerGui and Backpack all live under the Player.
				return true
			elseif player ~= nil and world.characterOf and world.characterOf(player) == current then
				return true
			elseif current.className == "ReplicatedFirst" then
				return true
			end
		end
		current = current.parent
	end
	return false
end

-- Runs every script below `root` that this context should run, in tree order.
function Loader.runAll(world: any, ctx: any, root: any)
	local function visit(rec: any)
		if runnableBy(rec, ctx) and inRunningContainer(world, rec, ctx) then
			Loader.run(world, ctx, rec)
		end
		for _, child in table.clone(rec.children) do
			visit(child)
		end
	end
	visit(root)
end

-- Scripts that arrive in a running container after the world started (cloned into Workspace, PlayerGui, ...).
function Loader.install(world: any)
	table.insert(world.membershipWatchers, function(subjects: { any }, nowInGame: boolean)
		if not nowInGame or not world.started then
			return
		end
		for _, rec in subjects do
			if rec.className == "Script" or rec.className == "LocalScript" then
				world.scheduler:deferInternal(function()
					if rec.destroyed then
						return
					end
					for _, ctx in world:contexts() do
						if runnableBy(rec, ctx) and inRunningContainer(world, rec, ctx) then
							Loader.run(world, ctx, rec)
						end
					end
				end)
			end
		end
	end)
end

Loader.Json = Json
Loader.Types = Types

return Loader
