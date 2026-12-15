--!strict
-- One simulated game server with its clients: the DataModel, the virtual clock, the execution contexts and the log.
--
-- Nothing in here sleeps or reads real time. A scenario moves the clock with world:advance(seconds); each frame
-- delivers network traffic, resumes whatever task.wait / task.delay became due, updates tweens and fires the
-- RunService events, so the game sees the same frame structure it would see in Roblox.

local fs = require("@lune/fs")
local luau = require("@lune/luau")
local process = require("@lune/process")
local stdio = require("@lune/stdio")

local ApiDump = require("./ApiDump")
local Environment = require("./Environment")
local Errors = require("./Errors")
local Instances = require("./Instances")
local Loader = require("./Loader")
local Mocks = require("./Mocks")
local Scheduler = require("./Scheduler")
local Signal = require("./Signal")

local World: any = {}
World.__index = World

-- A flick divides evenly into every common frame rate, so frame times add up without rounding drift.
local FLICKS_PER_SECOND = 705600000
local DEFAULT_FRAME_RATE = 60
local DEFAULT_UNIX_TIME = 1800000000 -- 2027-01-15, fixed so every run replays identically
local DEFAULT_AWAIT_TIMEOUT = 30

export type Options = {
	-- Rojo project to load; false for an empty DataModel. Default "default.project.json".
	project: (string | boolean)?,
	-- Roblox API definitions. Default "tools/.cache/globalTypes.d.luau".
	apiDump: string?,
	-- RunService:IsStudio(). Default false.
	studio: boolean?,
	-- "ok" (default), "studioNoApiAccess" (every call fails with 403) or "unpublished" (GetDataStore throws).
	dataStores: string?,
	-- Shares DataStores, purchases and other state that outlives a server with another world.
	cloud: any?,
	unixTime: number?,
	seed: number?,
	-- "Immediate" (what Workspace.SignalBehavior = Default means today) or "Deferred".
	signalBehavior: string?,
	frameRate: number?,
	-- Run the server Scripts inside Harness.new. Default true.
	autoStart: boolean?,
	-- Print every log line as it happens (also HARNESS_ECHO=1).
	echo: boolean?,
	placeId: number?,
	gameId: number?,
	jobId: string?,
	-- Called after the DataModel is built and before any script runs.
	setup: ((world: any) -> ())?,
}

export type Entry = {
	level: string, -- "print" | "warning" | "error"
	source: string, -- "server", "client:<name>" or "harness"
	message: string,
	traceback: string,
	time: number,
	-- Set for problems the harness itself detected (unmocked API, lossy remote argument, deprecated call).
	violation: boolean,
	-- Set once a scenario has said this entry was expected.
	expected: boolean,
}

local ECHO_COLORS: { [string]: any } = { warning = "yellow", error = "red" }

local function formatEntry(entry: Entry): string
	local label = if entry.level == "print" then "" else `{string.upper(entry.level)}: `
	local text = `[{string.format("%9.3f", entry.time)}] [{entry.source}] {label}{entry.message}`
	if entry.traceback ~= "" and entry.level ~= "print" then
		for line in string.gmatch(entry.traceback, "[^\n]+") do
			text ..= "\n      " .. line
		end
	end
	return text
end
World.formatEntry = formatEntry

function World.new(options: Options?): any
	local opts: Options = options or {}
	local self: any = setmetatable({}, World)
	self.options = opts

	local apiDump = opts.apiDump or "tools/.cache/globalTypes.d.luau"
	ApiDump.load(apiDump)

	self.clock = { now = 0 }
	self.flicks = 0
	self.frameFlicks = math.floor(FLICKS_PER_SECOND / (opts.frameRate or DEFAULT_FRAME_RATE) + 0.5)
	self.startUnixTime = opts.unixTime or DEFAULT_UNIX_TIME
	self.seedCounter = opts.seed or 1
	self.entries = {} :: { Entry }
	self.echo = opts.echo == true or (process.env.HARNESS_ECHO ~= nil and process.env.HARNESS_ECHO ~= "")
	self.studio = opts.studio == true
	self.cloud = opts.cloud or { createdBy = "harness" }
	self.started = false
	self.closed = false
	self.shuttingDown = false

	self.scheduler = Scheduler.new(self.clock, function(ctx: any, value: any, traceback: string)
		self:log("error", ctx, Errors.message(value), traceback)
	end)
	self.scheduler.signalBehavior = opts.signalBehavior or "Immediate"
	Signal.setDeprecatedReporter(function(what: string)
		self:deprecated(what)
	end)

	self.serverContext = self:_newContext("server", "server")
	self.clientContexts = {} :: { any }
	self.services = {} :: { [string]: any }
	self.descendantSignals = 0
	self.ancestrySignals = 0
	self.membershipWatchers = {} :: { any }
	self.frameHooks = {} :: { (dt: number) -> () }
	self.closeCallbacks = {} :: { any }

	Mocks.load(require("../mocks/All"))

	local gameRec = Instances.create(self, "DataModel", false)
	gameRec.name = "Game"
	self.gameRec = gameRec
	self.game = gameRec.proxy
	self.workspace = self:service("Workspace").proxy
	for _, hook in Mocks.worldHooks do
		hook(self)
	end
	Loader.install(self)

	if opts.project ~= false then
		local project = if type(opts.project) == "string" then opts.project else "default.project.json"
		Loader.build(self, project)
	end
	if opts.setup then
		opts.setup(self)
	end
	if opts.autoStart ~= false then
		self:start()
	end
	return self
end

function World._newContext(self: any, kind: string, name: string): any
	return { kind = kind, name = name, dead = false, modules = {}, running = {}, playerRec = nil, world = self }
end

-- The server context followed by every live client context.
function World.contexts(self: any): { any }
	local list = { self.serverContext }
	for _, ctx in self.clientContexts do
		if not ctx.dead then
			table.insert(list, ctx)
		end
	end
	return list
end

-- Services ---------------------------------------------------------------------------------------------------------

-- The record of a service, created on first use (game:GetService).
function World.service(self: any, className: string): any
	local rec = self.services[className]
	if rec == nil then
		if not ApiDump.isService(className) then
			error(`'{className}' is not a valid Service name`, 0)
		end
		rec = Instances.create(self, className, false)
		-- A few services are not named after their class.
		rec.name = if className == "RunService" then "Run Service" else className
		self.services[className] = rec
		rec.parent = self.gameRec
		table.insert(self.gameRec.children, rec)
	end
	return rec
end

-- Time -------------------------------------------------------------------------------------------------------------

-- Seconds since the world was created.
function World.elapsed(self: any): number
	return self.clock.now
end

-- Unix time with fractions (tick(), Workspace:GetServerTimeNow()).
function World.unixTime(self: any): number
	return self.startUnixTime + self.clock.now
end

function World.cpuClock(self: any): number
	-- os.clock() counts from process start; the offset keeps code from assuming it starts at zero.
	return 12.5 + self.clock.now
end

-- A fresh deterministic seed (Random.new() without arguments, GUIDs).
function World.nextSeed(self: any): number
	self.seedCounter = (self.seedCounter * 1103515245 + 12345) % 2147483648
	return self.seedCounter
end

-- Log --------------------------------------------------------------------------------------------------------------

local function sourceName(ctx: any): string
	if ctx == nil then
		return "harness"
	elseif ctx.kind == "server" then
		return "server"
	end
	return "client:" .. ctx.name
end

function World.log(self: any, level: string, ctx: any, message: string, traceback: string?, violation: boolean?)
	local entry: Entry = {
		level = level,
		source = sourceName(ctx),
		message = message,
		traceback = traceback or "",
		time = self.clock.now,
		violation = violation == true,
		expected = false,
	}
	table.insert(self.entries, entry)
	if self.echo then
		local color = ECHO_COLORS[level]
		local text = formatEntry(entry)
		if color then
			text = stdio.color(color) .. text .. stdio.color("reset")
		end
		stdio.write(text .. "\n")
	end
end

-- Records something the harness itself objects to. It is logged as an error, so the scenario fails.
function World.violation(self: any, message: string)
	self:log("error", self.scheduler.current, message, Errors.traceback(2), true)
end

function World.deprecated(self: any, what: string)
	self:violation(`[harness] deprecated API used: {what}`)
end

-- Entries, optionally of one level ("print", "warning", "error").
function World.logs(self: any, level: string?): { Entry }
	local list = {}
	for _, entry in self.entries do
		if level == nil or entry.level == level then
			table.insert(list, entry)
		end
	end
	return list
end

-- Everything logged so far as text.
function World.output(self: any, level: string?): string
	local lines = {}
	for _, entry in self:logs(level) do
		table.insert(lines, formatEntry(entry))
	end
	return table.concat(lines, "\n")
end

-- Whether some print/warn/error line contains `text`.
function World.printed(self: any, text: string, level: string?): boolean
	for _, entry in self.entries do
		if (level == nil or entry.level == level) and string.find(entry.message, text, 1, true) then
			return true
		end
	end
	return false
end

local function expect(self: any, level: string, text: string): number
	local count = 0
	for _, entry in self.entries do
		if entry.level == level and not entry.expected and string.find(entry.message, text, 1, true) then
			entry.expected = true
			count += 1
		end
	end
	if count == 0 then
		local seen = self:output(level)
		error(
			`expected a logged {level} containing "{text}", but there was none. Logged {level}s:\n`
				.. (if seen == "" then "  (none)" else seen),
			3
		)
	end
	return count
end

-- Declares that an error containing `text` was supposed to happen; fails if none was logged. Returns the count.
function World.expectError(self: any, text: string): number
	return expect(self, "error", text)
end

function World.expectWarning(self: any, text: string): number
	return expect(self, "warning", text)
end

-- Unexpected entries of the given levels, as text ("" when there are none).
function World.problems(self: any, includeWarnings: boolean?): string
	local lines = {}
	for _, entry in self.entries do
		if not entry.expected and (entry.level == "error" or (includeWarnings and entry.level == "warning")) then
			table.insert(lines, formatEntry(entry))
		end
	end
	return table.concat(lines, "\n")
end

-- Fails unless nothing was logged with warn() or as an error (other than entries already expected).
function World.assertClean(self: any)
	local problems = self:problems(true)
	if problems ~= "" then
		error("expected no errors or warnings, but these were logged:\n" .. problems, 2)
	end
end

-- Running code -----------------------------------------------------------------------------------------------------

function World._requireTopLevel(self: any, what: string)
	if self.scheduler.depth > 0 then
		error(`[harness] {what} must be called from the scenario itself, not from inside simulated code`, 3)
	end
	if self.closed then
		error(`[harness] {what}: this world was closed`, 3)
	end
end

-- Runs the server Scripts. Called by Harness.new unless autoStart = false.
function World.start(self: any)
	self:_requireTopLevel("world:start()")
	if self.started then
		return
	end
	self.started = true
	Loader.runAll(self, self.serverContext, self.gameRec)
	self.scheduler:flush()
end

function World._frame(self: any, flicks: number)
	local scheduler = self.scheduler
	local dt = flicks / FLICKS_PER_SECOND
	scheduler.frame += 1
	self.flicks += flicks
	self.clock.now = self.flicks / FLICKS_PER_SECOND
	scheduler:runDue()
	scheduler:flush()
	for _, hook in self.frameHooks do
		hook(dt)
	end
	scheduler:flush()
end

-- Moves virtual time forward, frame by frame. `step` is the frame length in seconds (default 1/60); use a larger
-- one to cross hours quickly when per-frame fidelity does not matter.
function World.advance(self: any, seconds: number, step: number?)
	self:_requireTopLevel("world:advance()")
	if type(seconds) ~= "number" or seconds < 0 then
		error("world:advance(seconds): seconds must be a non-negative number", 2)
	end
	local frameFlicks = self.frameFlicks
	if step ~= nil then
		frameFlicks = math.max(1, math.floor(step * FLICKS_PER_SECOND + 0.5))
	end
	local remaining = math.floor(seconds * FLICKS_PER_SECOND + 0.5)
	self.scheduler:flush()
	while remaining > 0 do
		local flicks = math.min(frameFlicks, remaining)
		remaining -= flicks
		self:_frame(flicks)
	end
end

-- Runs `frames` frames (default 1).
function World.step(self: any, frames: number?)
	self:_requireTopLevel("world:step()")
	self.scheduler:flush()
	for _ = 1, frames or 1 do
		self:_frame(self.frameFlicks)
	end
end

local function rethrow(failure: any, what: string): never
	local message = Errors.message(failure.value)
	if failure.traceback ~= "" then
		message ..= "\n" .. failure.traceback
	end
	error(`{what} failed: {message}`, 0)
end

-- Context handles ---------------------------------------------------------------------------------------------------

local Handle: any = {}
Handle.__index = Handle

local function newHandle(world: any, ctx: any): any
	local handle = ctx.handle
	if handle == nil then
		handle = setmetatable({ world = world, context = ctx, game = world.game }, Handle)
		handle.player = ctx.playerRec and ctx.playerRec.proxy
		ctx.handle = handle
	end
	return handle
end

local function checkAlive(self: any, what: string)
	if self.context.dead then
		error(`[harness] {what}: the {self.context.kind} context "{self.context.name}" is no longer running`, 3)
	end
end

-- Runs `fn` as code of this context. It must finish without yielding; its results are returned and an error in it
-- is raised to the caller (it does not go to the log).
function Handle.run(self: any, fn: (...any) -> ...any, ...: any): ...any
	local world = self.world
	world:_requireTopLevel("context:run()")
	checkAlive(self, "run")
	local scheduler = world.scheduler
	local outcome: any = nil
	local thread = scheduler:create(self.context, fn, {
		silent = true,
		onDone = function(ok: boolean, ...: any)
			outcome = table.pack(ok, ...)
		end,
	})
	scheduler:run(thread, ...)
	scheduler:flush()
	if outcome == nil then
		scheduler:cancel(thread)
		error(
			"[harness] context:run(): the function yielded. Use context:await(fn) for code that waits, "
				.. "or context:spawn(fn) to leave it running.",
			2
		)
	elseif not outcome[1] then
		rethrow(outcome[2], "context:run()")
	end
	return table.unpack(outcome, 2, outcome.n)
end

-- Like run, but lets `fn` yield: frames are stepped until it finishes (at most `timeout` virtual seconds,
-- default 30).
function Handle.await(self: any, fn: (...any) -> ...any, ...: any): ...any
	return self:awaitFor(DEFAULT_AWAIT_TIMEOUT, fn, ...)
end

function Handle.awaitFor(self: any, timeout: number, fn: (...any) -> ...any, ...: any): ...any
	local world = self.world
	world:_requireTopLevel("context:await()")
	checkAlive(self, "await")
	local scheduler = world.scheduler
	local outcome: any = nil
	local thread = scheduler:create(self.context, fn, {
		silent = true,
		onDone = function(ok: boolean, ...: any)
			outcome = table.pack(ok, ...)
		end,
	})
	scheduler:run(thread, ...)
	scheduler:flush()
	local deadline = world.clock.now + timeout
	while outcome == nil and world.clock.now < deadline and not self.context.dead do
		world:_frame(world.frameFlicks)
	end
	if outcome == nil then
		local where = Errors.traceback(thread)
		scheduler:cancel(thread)
		error(
			`[harness] context:await(): still waiting after {timeout} virtual seconds. The function is suspended at:\n{where}`,
			2
		)
	elseif not outcome[1] then
		rethrow(outcome[2], "context:await()")
	end
	return table.unpack(outcome, 2, outcome.n)
end

-- Starts `fn` as a new thread of this context and returns immediately; an error in it is logged like a script's.
function Handle.spawn(self: any, fn: (...any) -> ...any, ...: any): thread
	local world = self.world
	checkAlive(self, "spawn")
	local thread = world.scheduler:spawnIn(self.context, fn, ...)
	if world.scheduler.depth == 0 then
		world.scheduler:flush()
	end
	return thread
end

-- The Instance at a dotted path from `game`, as this context sees it ("ReplicatedStorage.Shared.Util.Format").
function Handle.find(self: any, path: string): any
	local rec, missing = Instances.resolvePath(self.world.gameRec, path, self.context)
	if rec == nil then
		error(`[harness] {self.context.name}: no instance at "game.{path}" ("{missing}" was not found)`, 2)
	end
	return rec.proxy
end

-- Like find, but returns nil instead of raising.
function Handle.tryFind(self: any, path: string): any
	local rec = Instances.resolvePath(self.world.gameRec, path, self.context)
	return rec and rec.proxy
end

-- require() in this context: a ModuleScript, or a dotted path to one. Uses the context's own module cache, so the
-- table returned is the very one the game's scripts in this context are using.
function Handle.require(self: any, target: any): any
	local module = if type(target) == "string" then self:find(target) else target
	local world = self.world
	return self:await(function(): any
		return Loader.require(world, self.context, nil, module)
	end)
end

-- Compiles and runs a piece of Luau as this context (globals as in a script, no `script`). May yield.
function Handle.exec(self: any, source: string, ...: any): ...any
	local world = self.world
	local ctx = self.context
	local env = Environment.script(world, ctx, nil, function(target: any): any
		return Loader.require(world, ctx, nil, target)
	end)
	local chunk = luau.load(source, { debugName = "=exec", environment = env, injectGlobals = false })
	return self:await(chunk, ...)
end

function World.server(self: any): any
	return newHandle(self, self.serverContext)
end

-- The handle of a player's client context.
function World.client(self: any, player: any): any
	local rec = Instances.record(player)
	for _, ctx in self.clientContexts do
		if ctx.playerRec == rec then
			return newHandle(self, ctx)
		end
	end
	error("[harness] world:client(player): that is not a player added with world:addPlayer()", 2)
end

-- The Instance at a dotted path from `game`, seen from outside every context (everything is visible).
function World.find(self: any, path: string): any
	local rec, missing = Instances.resolvePath(self.gameRec, path, nil)
	if rec == nil then
		error(`[harness] no instance at "game.{path}" ("{missing}" was not found)`, 2)
	end
	return rec.proxy
end

-- Creates a Script / LocalScript / ModuleScript from source text.
function World.createScript(self: any, className: string, name: string, source: string, parent: any): any
	return Loader.createScript(self, className, name, source, Instances.record(parent)).proxy
end

-- Creates an Instance from outside every context (it is replicated to everyone).
function World.create(self: any, className: string, properties: { [string]: any }?, parent: any): any
	local rec = Instances.create(self, className, false)
	local proxy = rec.proxy
	for key, value in properties or {} :: { [string]: any } do
		proxy[key] = value
	end
	if parent ~= nil then
		proxy.Parent = parent
	end
	return proxy
end

-- Shutdown ---------------------------------------------------------------------------------------------------------

-- Closes the server the way Roblox does: BindToClose callbacks run while every player is removed, and the server
-- waits for the callbacks for at most 30 seconds. Returns { completed, seconds }.
function World.shutdown(self: any): { completed: boolean, seconds: number }
	self:_requireTopLevel("world:shutdown()")
	if self.shuttingDown then
		error("[harness] world:shutdown() was already called", 2)
	end
	self.shuttingDown = true
	local scheduler = self.scheduler
	local started = self.clock.now
	local pending = 0
	for _, callback in self.closeCallbacks do
		pending += 1
		local thread = scheduler:create(self.serverContext, callback.fn, {
			onDone = function()
				pending -= 1
			end,
		})
		scheduler:run(thread, callback.reason)
	end
	scheduler:flush()
	if self.removeAllPlayers then
		self.removeAllPlayers()
	end
	local deadline = started + 30
	while pending > 0 and self.clock.now < deadline do
		self:_frame(self.frameFlicks)
	end
	local completed = pending == 0
	if not completed then
		self:log(
			"warning",
			nil,
			`[harness] {pending} BindToClose callback(s) were still running after 30 seconds; Roblox would have killed the server here`,
			""
		)
	end
	self.serverContext.dead = true
	for _, ctx in self.clientContexts do
		ctx.dead = true
	end
	return { completed = completed, seconds = self.clock.now - started }
end

-- Stops everything. A closed world can still be inspected (log, tree) but no longer runs code.
function World.close(self: any)
	self.closed = true
	self.serverContext.dead = true
	for _, ctx in self.clientContexts do
		ctx.dead = true
	end
	self.scheduler:reset()
end

World.fileExists = fs.isFile

return World
