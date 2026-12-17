--!strict
-- The polish checks of pass 1 under Lune (build/polish/spec.md 4.8): one check file per package, each run on a fresh
-- world.
-- Usage: lune run tools/cloud/dryrun_polish.luau --golden <golden.json> [--only <name>]
-- tools/cloud/selftest.luau runs it (so tools/verify.sh does), after dryrun_round1.luau. Needs build/game.rbxl and a
-- golden.json from make_golden.luau.
--
-- THIS IS NOT AN ENGINE RUN AND PROVES NOTHING ABOUT ROBLOX. The scripts and modules are the real ones from the place
-- file Rojo built, run against tools/cloud/engine_standin.luau, as dryrun_chunk3.luau runs them.
--
-- It finds tools/cloud/polish/*.luau, sorted by name. Each file returns { name: string, world: boolean?,
-- run: (ctx: Ctx) -> () }; `world` defaults to true. A check with world ~= false gets a fresh world booted exactly as
-- dryrun_chunk3 boots one: build/game.rbxl, Server.Main, addPlayer(1, "Polish"), Client.Main, settle, beat. After
-- `run`, every line in world.errors is a problem, and so is an error thrown by `run`.
-- The stand-in keeps one world per process, and a world's threads (the server's loops, the HUD's timers) run on after
-- the next world is made, so each check runs in a child process of its own: this script runs itself again with
-- `--child <name>` for every check and reads the child's verdict line.
--
-- ctx.roblox is Lune's roblox library, except that its Instance.new (which, as in Roblox, takes an optional parent)
-- gives every new BasePart and Decal a readable LocalTransparencyModifier of 0, every new BasePart a readable Position
-- (CFrame.Position) and every Sound a readable IsPlaying, as the stand-in's vms do (engine_standin's header): Lune
-- itself cannot read any of them before a write. An instance made any other way gets them from
-- ctx.Standin.readable(instance). Its ColorSequence is Standin.ColorSequence, so ColorSequence.new(c0, c1) gives the
-- keypoints (0, c0) and (1, c1) as in Roblox (Lune's own puts c0 at both).
-- BasePart.Position follows CFrame at the stand-in's frame boundaries (engine_standin's header); ctx.settle (and so
-- ctx.beat and ctx.tap) ends on one, Standin.syncPositions(), so a check reads Position = CFrame.Position after it.
-- Before every check the runner asserts both fixes (standinProblems below): in ctx.roblox, in the client vm, and on
-- every BasePart of the booted world. A failure there is a problem of that check. Before any check, the parent
-- process asserts each of the stand-in's frame boundaries on its own, on a bare world where no script runs
-- (boundaryProblems below); a failure there prints `dryrun-polish: the stand-in's frame boundaries FAIL` and its
-- problems, and fails the run.
--
-- Prints `polish[<name>]: OK` or `polish[<name>]: FAIL` followed by each problem, then `dryrun-polish: OK (<n> checks)`
-- or `dryrun-polish: FAIL ...`, and exits 0 or 1. Zero check files count as OK; an --only name that matches no check
-- fails.

local fs = require("@lune/fs")
local process = require("@lune/process")
local serde = require("@lune/serde")
local task = require("@lune/task")

local roblox = require("@lune/roblox")

local Standin = require("./engine_standin")
local PlotGrid = require("../../src/shared/World/PlotGrid")
local YardBlueprint = require("../../src/shared/World/YardBlueprint")
local YardView = require("../../src/shared/World/YardView")

local PLACE = "build/game.rbxl"
local CHECK_DIR = "tools/cloud/polish"
local SELF = "tools/cloud/dryrun_polish.luau"
local USER_ID = 1
local USER_NAME = "Polish"

export type Ctx = {
	world: any,
	dataModel: any,
	roblox: any,
	Standin: any,
	golden: any,
	server: any,
	client: any,
	player: any,
	plot: any,
	playerGui: any,
	camera: any,
	settle: () -> (),
	beat: () -> (),
	skip: (seconds: number) -> (),
	problem: (text: string) -> (),
	note: (text: string) -> (),
	linesWith: (text: string) -> { string },
	clientModule: (dotted: string) -> any, -- e.g. "Controllers.SceneController", via client.require
	serverModule: (dotted: string) -> any, -- under ServerScriptService.Server
	sharedModule: (dotted: string) -> any, -- under ReplicatedStorage.Shared, client side
	tap: (x: number, y: number) -> (), -- the dryrun_round1 tap (render step, began, ended, settle, beat)
	press: (x: number, y: number) -> (), -- InputBegan only
	release: (x: number, y: number) -> (), -- InputEnded only
	descendants: (root: any) -> { any },
	visible: (item: any) -> boolean, -- the dryrun_round1 helper
	pixelSized: (root: any) -> { string }, -- every GuiObject with a non-zero Offset in Size or Position
}

export type Check = { name: string, world: boolean?, run: (ctx: Ctx) -> () }

-- ctx.roblox: Lune's roblox library with an Instance.new whose instances read like Roblox's and a ColorSequence.new
-- that takes two colours as Roblox does (see the header).
local ctxRoblox = setmetatable({
	ColorSequence = Standin.ColorSequence,
	Instance = setmetatable({
		new = function(className: string, parent: any?): any
			local instance = Standin.readable(roblox.Instance.new(className))
			if parent ~= nil then
				instance.Parent = parent
			end
			return instance
		end,
	}, { __index = roblox.Instance }),
}, { __index = roblox })

-- Arguments ---------------------------------------------------------------------------------------------------------

local goldenFile = "build/cloud/golden.json"
local only: string? = nil
local child: string? = nil
local argIndex = 1
while argIndex <= #process.args do
	local arg = process.args[argIndex]
	if arg == "--golden" then
		argIndex += 1
		goldenFile = process.args[argIndex] or ""
	elseif arg == "--only" then
		argIndex += 1
		only = process.args[argIndex]
	elseif arg == "--child" then
		argIndex += 1
		child = process.args[argIndex]
	else
		print(`dryrun-polish: unexpected argument {arg}`)
		process.exit(2)
	end
	argIndex += 1
end
for _, file in { PLACE, goldenFile } do
	if not fs.isFile(file) then
		print(`dryrun-polish: {file} is missing: run tools/verify.sh, or make_golden.luau for golden.json`)
		process.exit(2)
	end
end

-- The check files, sorted by name: { stem, path }.
local function checkFiles(): { { stem: string, path: string } }
	local found: { { stem: string, path: string } } = {}
	if not fs.isDir(CHECK_DIR) then
		return found
	end
	local names = fs.readDir(CHECK_DIR)
	table.sort(names)
	for _, name in names do
		local stem = string.match(name, "^(.+)%.luau$")
		if stem ~= nil and fs.isFile(`{CHECK_DIR}/{name}`) then
			table.insert(found, { stem = stem, path = `./polish/{stem}` })
		end
	end
	return found
end

local function loadCheck(path: string): (Check?, string?)
	local ok, value = pcall(require, path)
	if not ok then
		return nil, `could not load: {tostring(value)}`
	end
	if type(value) ~= "table" or type(value.name) ~= "string" or type(value.run) ~= "function" then
		return nil, "does not return { name: string, world: boolean?, run: (ctx) -> () }"
	end
	return value :: Check, nil
end

-- Child: one check ----------------------------------------------------------------------------------------------------

local function settle()
	for _ = 1, 5 do
		task.wait(0.02)
	end
	-- A frame boundary: every BasePart's Position follows its CFrame (engine_standin's header). No world: nothing.
	Standin.syncPositions()
end

-- The stand-in's Roblox fixes of the pass 1 tuning (engine_standin's header), asserted before every check: in
-- ctx.roblox and, given one, the client vm, ColorSequence.new(c0, c1) has the keypoints (0, c0) and (1, c1) while one
-- colour and a keypoint list keep Lune's own; a fresh Part reads Position (0, 0, 0); after a CFrame write and
-- Standin.syncPositions, Position is CFrame.Position; after a Position write, the CFrame moves there and keeps its
-- rotation; after a Position write and then a CFrame write, the CFrame stays. With a world, every BasePart of the
-- DataModel reads Position = CFrame.Position after the boot's settle.
local function standinProblems(client: any?, dataModel: any?): { string }
	local found: { string } = {}
	local Color3, Vector3, CFrame = roblox.Color3, roblox.Vector3, roblox.CFrame
	local red, blue = Color3.new(1, 0, 0), Color3.new(0, 0, 1)
	local function shape(sequence: any): string
		local parts: { string } = {}
		for _, key in sequence.Keypoints do
			table.insert(parts, `{key.Time}={tostring(key.Value)}`)
		end
		return table.concat(parts, " ")
	end
	local function expectKeys(label: string, sequence: any, times: { number }, colors: { any })
		local keys = sequence.Keypoints
		local same = #keys == #times
		for index = 1, #times do
			same = same
				and keys[index] ~= nil
				and keys[index].Time == times[index]
				and keys[index].Value == colors[index]
		end
		if not same then
			table.insert(found, `stand-in: {label} has the keypoints {shape(sequence)}`)
		end
	end
	local libraries: { { label: string, lib: any } } = { { label = "ctx.roblox", lib = ctxRoblox } }
	if client ~= nil then
		table.insert(libraries, { label = "the client vm", lib = client.env })
	end
	for _, entry in libraries do
		local label, lib = entry.label, entry.lib
		local ok, err = pcall(function()
			local sequence = lib.ColorSequence
			expectKeys(`{label} ColorSequence.new(red, blue)`, sequence.new(red, blue), { 0, 1 }, { red, blue })
			expectKeys(`{label} ColorSequence.new(red)`, sequence.new(red), { 0, 1 }, { red, red })
			local listed = sequence.new({
				lib.ColorSequenceKeypoint.new(0, blue),
				lib.ColorSequenceKeypoint.new(0.5, red),
				lib.ColorSequenceKeypoint.new(1, blue),
			})
			expectKeys(`{label} ColorSequence.new(keypoints)`, listed, { 0, 0.5, 1 }, { blue, red, blue })

			local part = lib.Instance.new("Part")
			local readable, fresh = pcall(function(): any
				return part.Position
			end)
			if not readable or fresh ~= Vector3.zero then
				-- An error's first line only, not its traceback.
				local shown = string.match(tostring(fresh), "^[^\r\n]*")
				table.insert(found, `stand-in: a Part from {label} Instance.new reads Position {shown}`)
			end
			local turned = CFrame.new(3, 4, 5) * CFrame.Angles(0, 0.5, 0)
			part.CFrame = turned
			Standin.syncPositions(part)
			if part.Position ~= turned.Position then
				table.insert(found, `stand-in: after a CFrame write ({label}) Position reads {tostring(part.Position)}`)
			end
			-- The rotation as stored (Lune's round trip through the instance moves it by about 1e-5).
			local held = part.CFrame
			part.Position = Vector3.new(-1, 2, -3)
			Standin.syncPositions(part)
			if part.CFrame ~= held.Rotation + Vector3.new(-1, 2, -3) or part.Position ~= Vector3.new(-1, 2, -3) then
				table.insert(
					found,
					`stand-in: after a Position write ({label}) the CFrame is {tostring(part.CFrame)}, Position {tostring(
						part.Position
					)}`
				)
			end
			-- A Position write and then a CFrame write: the CFrame stays, as in Roblox for that order.
			part.Position = Vector3.new(7, 7, 7)
			part.CFrame = CFrame.new(-5, -5, -5)
			Standin.syncPositions(part)
			if part.CFrame.Position ~= Vector3.new(-5, -5, -5) or part.Position ~= Vector3.new(-5, -5, -5) then
				local now, position = tostring(part.CFrame), tostring(part.Position)
				table.insert(
					found,
					`stand-in: after a Position and then a CFrame write ({label}) the CFrame is {now}, Position {position}`
				)
			end
			part:Destroy()
		end)
		if not ok then
			table.insert(found, `stand-in: the {label} assertions threw: {tostring(err)}`)
		end
	end
	if dataModel ~= nil then
		local parts, apart = 0, 0
		for _, item in dataModel:GetDescendants() do
			if item:IsA("BasePart") then
				parts += 1
				local same, position = pcall(function(): any
					return item.Position
				end)
				if not same or position ~= item.CFrame.Position then
					apart += 1
					if apart <= 3 then
						local shown = string.match(tostring(position), "^[^\r\n]*")
						table.insert(
							found,
							`stand-in: {item:GetFullName()} reads Position {shown}, CFrame.Position {tostring(
								item.CFrame.Position
							)}`
						)
					end
				end
			end
		end
		if parts == 0 then
			table.insert(found, "stand-in: the booted world has no BasePart to check Position on")
		elseif apart > 3 then
			table.insert(found, `stand-in: {apart} of {parts} BaseParts read a Position that is not CFrame.Position`)
		end
	end
	return found
end

local function runChild(name: string)
	local problems: { string } = {}
	local notes: { string } = {}
	local function problem(text: string)
		table.insert(problems, text)
	end
	local function note(text: string)
		table.insert(notes, text)
	end
	local function finish(label: string)
		if #problems == 0 then
			print(`polish[{label}]: OK`)
			for _, text in notes do
				print(`    note: {text}`)
			end
			process.exit(0)
		end
		print(`polish[{label}]: FAIL`)
		for _, text in problems do
			print(`  - {text}`)
		end
		for _, text in notes do
			print(`    note: {text}`)
		end
		process.exit(1)
	end

	local check: Check? = nil
	for _, file in checkFiles() do
		local loaded, err = loadCheck(file.path)
		if loaded ~= nil and loaded.name == name then
			check = loaded
			break
		elseif loaded == nil and file.stem == name then
			problem(`{file.path}.luau {err}`)
			finish(name)
		end
	end
	if check == nil then
		problem(`no check named {name} in {CHECK_DIR}`)
		finish(name)
		return
	end

	local golden = serde.decode("json", fs.readFile(goldenFile))
	local ctx: any = {
		golden = golden,
		roblox = ctxRoblox,
		Standin = Standin,
		settle = settle,
		problem = problem,
		note = note,
		descendants = function(root: any): { any }
			if root == nil then
				return {}
			end
			return root:GetDescendants()
		end,
		visible = function(item: any): boolean
			-- Visible all the way up to the ScreenGui.
			local at = item
			while at ~= nil and not at:IsA("ScreenGui") do
				if at:IsA("GuiObject") and not at.Visible then
					return false
				end
				at = at.Parent
			end
			return at ~= nil
		end,
		pixelSized = function(root: any): { string }
			local found: { string } = {}
			if root == nil then
				return found
			end
			local items: { any } = root:GetDescendants()
			table.insert(items, 1, root)
			for _, item in items do
				if item:IsA("GuiObject") then
					local size, position = item.Size, item.Position
					if size.X.Offset ~= 0 or size.Y.Offset ~= 0 or position.X.Offset ~= 0 or position.Y.Offset ~= 0 then
						local fullName: string = item:GetFullName()
						table.insert(found, fullName)
					end
				end
			end
			return found
		end,
	}

	local world: any = nil
	if check.world ~= false then
		world = Standin.world(PLACE) :: any
		local dataModel = world.dataModel
		local function linesWith(text: string): { string }
			local found: { string } = {}
			for _, line in world.printed do
				if string.find(line, text, 1, true) then
					table.insert(found, line)
				end
			end
			return found
		end
		local function beat()
			world.fireHeartbeat()
			settle()
			task.wait(0.11)
			world.fireHeartbeat()
			settle()
		end

		-- Boot, exactly as dryrun_chunk3.
		local server = Standin.vm(world, "server")
		server.runScript(dataModel:GetService("ServerScriptService").Server.Main)
		settle()
		local player = world.addPlayer(USER_ID, USER_NAME)
		world.client = player
		settle()
		world.fireHeartbeat()
		settle()
		local client = Standin.vm(world, "client")
		client.runScript(dataModel:GetService("StarterPlayer").StarterPlayerScripts.Client.Main)
		settle()
		beat()

		local camera = dataModel:GetService("Workspace").CurrentCamera
		local function moduleAt(vm: any, root: any, dotted: string): any
			local at = root
			for segment in string.gmatch(dotted, "[^%.]+") do
				local nextAt = at and at:FindFirstChild(segment)
				if nextAt == nil then
					error(`no module {dotted} under {root:GetFullName()}`, 2)
				end
				at = nextAt
			end
			return vm.require(at)
		end

		-- Pixel (x, y) of a plot-local point on the stand-in camera: the inverse of its ScreenPointToRay.
		local function screenPoint(localPoint: { number }): (number, number)
			local ox, oy, oz = PlotGrid.origin(1)
			local point = roblox.Vector3.new(ox + localPoint[1], oy + localPoint[2], oz + localPoint[3])
			local p = camera.CFrame:PointToObjectSpace(point)
			local width, height = Standin.VIEWPORT[1], Standin.VIEWPORT[2]
			local tanHalf = math.tan(math.rad(camera.FieldOfView) / 2)
			local nx = (p.X / -p.Z) / (tanHalf * width / height)
			local ny = (p.Y / -p.Z) / tanHalf
			return (nx + 1) / 2 * width, (1 - ny) / 2 * height
		end
		local function tilePosition(x: number, y: number): any
			local tx, tz = YardBlueprint.tileCenter(x, y)
			local sx, sy = screenPoint({ tx, YardView.PLANE_Y, tz })
			return roblox.Vector3.new(sx, sy, 0)
		end
		-- One finger keeps one InputObject from press to release, as in dryrun_chunk3.
		local finger: any = nil

		ctx.world = world
		ctx.dataModel = dataModel
		ctx.server = server
		ctx.client = client
		ctx.player = player
		ctx.plot = dataModel:GetService("Workspace").Glowyard.Plots:FindFirstChild("Plot1")
		ctx.playerGui = player:FindFirstChild("PlayerGui")
		ctx.camera = camera
		ctx.beat = beat
		ctx.skip = function(seconds: number)
			world.skip(seconds)
		end
		ctx.linesWith = linesWith
		ctx.clientModule = function(dotted: string): any
			return moduleAt(client, dataModel:GetService("StarterPlayer").StarterPlayerScripts.Client, dotted)
		end
		ctx.serverModule = function(dotted: string): any
			return moduleAt(server, dataModel:GetService("ServerScriptService").Server, dotted)
		end
		ctx.sharedModule = function(dotted: string): any
			return moduleAt(client, dataModel:GetService("ReplicatedStorage").Shared, dotted)
		end
		ctx.tap = function(x: number, y: number)
			world.fireRenderStep()
			local input = { UserInputType = roblox.Enum.UserInputType.Touch, Position = tilePosition(x, y) }
			world.inputBegan:Fire(input, false)
			world.inputEnded:Fire(input, false)
			settle()
			beat()
		end
		ctx.press = function(x: number, y: number)
			finger = { UserInputType = roblox.Enum.UserInputType.Touch, Position = tilePosition(x, y) }
			world.inputBegan:Fire(finger, false)
		end
		ctx.release = function(x: number, y: number)
			local input = finger or { UserInputType = roblox.Enum.UserInputType.Touch, Position = tilePosition(x, y) }
			finger = nil
			input.Position = tilePosition(x, y)
			world.inputEnded:Fire(input, false)
		end
	else
		local function absent(what: string): () -> ()
			return function()
				error(`ctx.{what} needs a world; this check has world = false`, 2)
			end
		end
		ctx.settle = settle
		ctx.beat = absent("beat")
		ctx.skip = absent("skip")
		ctx.linesWith = function(_text: string): { string }
			return {}
		end
		ctx.clientModule = absent("clientModule")
		ctx.serverModule = absent("serverModule")
		ctx.sharedModule = absent("sharedModule")
		ctx.tap = absent("tap")
		ctx.press = absent("press")
		ctx.release = absent("release")
	end

	for _, text in standinProblems(ctx.client, ctx.dataModel) do
		problem(text)
	end
	local ok, err = pcall(check.run, ctx :: Ctx)
	if not ok then
		problem(`run threw: {tostring(err)}`)
	end
	if world ~= nil then
		for _, line in world.errors do
			problem(`printed: {line}`)
		end
	end
	finish(check.name)
end

if child ~= nil then
	runChild(child)
	return
end

-- Parent: every check, each in a child process ------------------------------------------------------------------------

-- The stand-in's frame boundaries for BasePart.Position (engine_standin's header), each one on its own, on a bare
-- world: no script runs in it, so no game handler fires, and the probe's own handler and render step stand in for game
-- code. When a world is made, every BasePart of the place file (if it holds any) reads Position = CFrame.Position. On a
-- Workspace part, Position reads the position of: in a heartbeat handler, the CFrame written before
-- world.fireHeartbeat; after it, the CFrame that handler wrote; after world.fireRenderStep, the CFrame a bound
-- render-step function wrote; after settle, the CFrame written before it.
local function boundaryProblems(): { string }
	local found: { string } = {}
	local CFrame = roblox.CFrame
	local ok, err = pcall(function()
		local bare = Standin.world(PLACE) :: any
		-- Every BasePart the place file holds (none, while the server builds every part at run time).
		local parts, apart = 0, 0
		for _, item in bare.dataModel:GetDescendants() do
			if item:IsA("BasePart") then
				parts += 1
				local same, position = pcall(function(): any
					return item.Position
				end)
				if not same or position ~= item.CFrame.Position then
					apart += 1
				end
			end
		end
		if apart > 0 then
			table.insert(found, `stand-in: when a world is made, {apart} of {parts} BaseParts read another Position`)
		end
		-- A part in Workspace, made as game code makes one (a vm's Instance.new; a "task" vm runs nothing).
		local part: any = Standin.vm(bare, "task").env.Instance.new("Part", bare.dataModel:GetService("Workspace"))
		-- The part's Position, or the first line of the error a read throws.
		local function positionOf(): any
			local readable, position = pcall(function(): any
				return part.Position
			end)
			return if readable then position else string.match(tostring(position), "^[^\r\n]*")
		end
		local function expect(label: string, seen: any, written: any)
			if seen ~= written.Position then
				local want = tostring(written.Position)
				table.insert(found, `stand-in: {label} reads Position {tostring(seen)}, not {want}`)
			end
		end

		local before, during = CFrame.new(11, 12, 13), CFrame.new(21, 22, 23)
		local seen: any = nil
		local connection = bare.heartbeat:Connect(function()
			seen = positionOf()
			pcall(function()
				part.CFrame = during
			end)
		end)
		part.CFrame = before
		bare.fireHeartbeat()
		connection:Disconnect()
		expect("a heartbeat handler, after a CFrame write before world.fireHeartbeat,", seen, before)
		expect("the caller, after a heartbeat handler's CFrame write,", positionOf(), during)

		local bound = CFrame.new(31, 32, 33)
		bare.renderSteps.StandinBoundaryProbe = {
			priority = 0,
			fn = function(_step: number)
				part.CFrame = bound
			end,
		}
		bare.fireRenderStep()
		bare.renderSteps.StandinBoundaryProbe = nil
		expect("the caller, after a bound render-step function's CFrame write,", positionOf(), bound)

		local settled = CFrame.new(41, 42, 43)
		part.CFrame = settled
		settle()
		expect("the caller, after a CFrame write and settle,", positionOf(), settled)
	end)
	if not ok then
		table.insert(found, `stand-in: the frame boundary probe threw: {tostring(err)}`)
	end
	return found
end

local boundaries = boundaryProblems()
if #boundaries > 0 then
	print("dryrun-polish: the stand-in's frame boundaries FAIL")
	for _, text in boundaries do
		print(`  - {text}`)
	end
end

local names: { string } = {}
local loadProblems: { string } = {}
for _, file in checkFiles() do
	local check, err = loadCheck(file.path)
	if check == nil then
		table.insert(loadProblems, `polish[{file.stem}]: FAIL\n  - {file.path}.luau {err}`)
	elseif only == nil or check.name == only or file.stem == only then
		table.insert(names, check.name)
	end
end

local failed = #loadProblems
local total = #names + #loadProblems
for _, text in loadProblems do
	print(text)
end
if only ~= nil and #names == 0 and failed == 0 then
	print(`polish[{only}]: FAIL`)
	print(`  - no check named {only} in {CHECK_DIR}`)
	failed += 1
	total += 1
end

for _, name in names do
	local result = process.exec("lune", { "run", SELF, "--golden", goldenFile, "--child", name })
	local output = result.stdout .. result.stderr
	local verdict: string? = nil
	for line in string.gmatch(output, "[^\r\n]+") do
		if string.find(line, `polish[{name}]: `, 1, true) == 1 then
			verdict = line
		end
	end
	if result.ok and verdict == `polish[{name}]: OK` then
		-- The verdict and its notes.
		local started = false
		for line in string.gmatch(result.stdout, "[^\r\n]+") do
			if line == verdict then
				started = true
			end
			if started then
				print(line)
			end
		end
	else
		failed += 1
		if verdict == nil then
			print(`polish[{name}]: FAIL`)
			print(`  - the check process ended (exit {result.code}) without a verdict:`)
			for line in string.gmatch(output, "[^\r\n]+") do
				print(`    {line}`)
			end
		else
			local started = false
			for line in string.gmatch(result.stdout, "[^\r\n]+") do
				if line == verdict then
					started = true
				end
				if started then
					print(line)
				end
			end
			if result.stderr ~= "" then
				print("  stderr:")
				for line in string.gmatch(result.stderr, "[^\r\n]+") do
					print(`    {line}`)
				end
			end
		end
	end
end

if failed > 0 or #boundaries > 0 then
	local why: { string } = {}
	if failed > 0 then
		table.insert(why, `{failed} of {total} checks failed`)
	end
	if #boundaries > 0 then
		table.insert(why, "the stand-in's frame boundaries failed")
	end
	print(`dryrun-polish: FAIL ({table.concat(why, "; ")}) (not an engine run)`)
	process.exit(1)
end
print(`dryrun-polish: OK ({#names} checks)`)
process.exit(0)
