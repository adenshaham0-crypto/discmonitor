--!strict
--@timeout 60s
--@check chunk3
-- CHUNK-3: the Route A check of Yard Toy chunk 3 (Yard Toy Contract, section 5, chunk 3).
--
-- Runs as a Luau Execution task on the game place, sent by tools/cloud/task.sh. Scripts do not run in a
-- task, so this calls YardService's core with fixed values instead of a player, a remote and os.time():
--   1. requires, inside pcall, every module the chunk 3 boot scripts require (server and client; the list is
--      read from the two Main files by make_golden.luau). Nothing is started. Hud is new in the list: requiring
--      it, Kit and Theme must not touch the local player or PlayerGui (contract chunk 1 note).
--   2. ToyWorld.init(), then YardService.open(Kit.CHUNK3.key, Kit.CHUNK3.name, now).
--   3. runs the script of Kit.CHUNK3 (contract chunk 3, Route A) through YardService.act and YardService.tick,
--      each inside pcall: light the crystal (a mirror at (3,3) with o = 1); tick 11 s; buy and place a crystal at
--      (3,4); try an upgrade too early; tick one second at a time until the upgrade is affordable (the price is
--      Game.upgradePrice, the same function the server charges with); upgrade; one tick of 1000 s.
--      After each step it reads the session's Glow (not an attribute) and the plot's Layout, Rate and YardSize,
--      and for each act makes the ACT line with YardService.actLine.
--   4. calls YardService.second (the one-second loop) once, far in the future, as a smoke check: it must run
--      without an error in the engine. It proves nothing about the loop's own work: the task's slot belongs to no
--      player, so it is not in the loop's list at all (only a join puts a slot there), and its Glow cannot move.
--   5. builds the HUD with Hud.init(folder) into a Folder that is never parented, and reads back the ScreenGui's
--      ResetOnSpawn and ScreenInsets, the U5 names, each TextButton's UISizeConstraint.MinSize and any size or
--      position with a pixel part. This is the first time Kit's instances and properties meet the real engine.
--   6. looks for anything the server must not draw (Pieces, Beam, Client) under the plot.
-- It does not call YardService.start (no players in a task) or Net.setupServer, so the Act remote, the Heartbeat
-- loop and the warn of the ACT line are not exercised: a phone run shows those. No step waits: no task.wait, no
-- WaitForChild, no DataStore call.
--
-- Compared with what Lune computed from the same script straight through Game (make_golden.luau): every outcome
-- (ok, reason, cost), Glow, Rate, Layout and YardSize after it, and what each tick paid. Also checked against the
-- values the contract itself names (Kit.chunk3Contract): Glow 12.65 after 11 s, the crystal costs 12, the early
-- upgrade returns cant_afford, the later one succeeds and Layout shows c2, the long tick pays 300 s of income only.
-- The pass rules are Kit.checkChunk3 (tools/cloud/tasks/kit.luau), applied here and again on the build machine.
-- Returns one table with `ok` and `problems`. Prints "CHUNK-3 OK ..." or "CHUNK-3 FAIL ...".

local args = { ... }
local injected: any = args[1]
if type(injected) ~= "table" or injected.kit == nil or type(injected.golden) ~= "table" then
	error("CHUNK-3 must be sent with tools/cloud/task.sh, which adds the kit and the expected values", 0)
end
local Kit: any = injected.kit
local expected: any = injected.golden.chunk3
local plan: any = Kit.CHUNK3

local requireFailed: { string } = {}
local result: { [string]: any } = {
	check = "CHUNK-3",
	placeVersion = game.PlaceVersion,
	requireFailed = requireFailed,
	steps = {},
	actLines = {},
	threw = {},
	serverDrawn = {},
}

-- 1. The boot's modules ----------------------------------------------------------------------------------

local bootModules: { string } = {}
local function load(fullName: string): any
	local module = Kit.find(game, fullName)
	if module == nil or not module:IsA("ModuleScript") then
		table.insert(requireFailed, `{fullName} is not a ModuleScript in the place`)
		return nil
	end
	local ok, value = pcall(require :: any, module)
	if not ok then
		table.insert(requireFailed, `{fullName}: {tostring(value)}`)
		return nil
	end
	table.insert(bootModules, fullName)
	return value
end
for _, side in { "server", "client" } do
	for _, fullName in expected.bootModules[side] or {} do
		load(fullName)
	end
end
result.bootModules = { server = {}, client = {} }
for _, side in { "server", "client" } do
	for _, fullName in expected.bootModules[side] or {} do
		if table.find(bootModules, fullName) then
			table.insert(result.bootModules[side], fullName)
		end
	end
end

-- 2 to 4. The script ---------------------------------------------------------------------------------------

local function numberOr(value: any, fallback: number): number
	return if type(value) == "number" then value else fallback
end

-- Returns a sentence when something stops the script.
local function run(): string?
	local ToyWorld = load(Kit.TOY_WORLD)
	local YardService = load(Kit.YARD_SERVICE)
	local Game = load(Kit.GAME)
	if type(ToyWorld) ~= "table" or type(YardService) ~= "table" or type(Game) ~= "table" then
		return "ToyWorld, YardService or Game could not be required"
	end
	for _, name in { "open", "act", "tick", "second", "actLine" } do
		if type(YardService[name]) ~= "function" then
			return `YardService has no {name} function`
		end
	end

	local initOk, initError = pcall(ToyWorld.init)
	if not initOk then
		return `ToyWorld.init() threw: {tostring(initError)}`
	end
	local openOk, slot = pcall(YardService.open, plan.key, plan.name, plan.now)
	if not openOk then
		return `YardService.open threw: {tostring(slot)}`
	end
	if slot == nil then
		return "YardService.open returned nil with every plot free"
	end
	result.plotIndex = slot.index
	local plot: Instance = slot.plot
	local crystal = plan.crystal

	local function glowNow(): number
		return numberOr(slot.session.data.glow, -1)
	end
	local function tick(index: number, now: number): boolean
		local ok, err = pcall(YardService.tick, slot, now)
		if not ok then
			table.insert(
				result.threw,
				`step {index} ({plan.steps[index].label}): YardService.tick threw: {tostring(err)}`
			)
		end
		return ok
	end

	local second = plan.now
	for index, step in plan.steps do
		local record: { [string]: any } = { label = step.label, ok = true, reason = "", cost = 0 }
		local before = glowNow()
		if step.kind == "act" then
			if not step.follows then
				second = plan.now + step.at
			end
			local action = step.action()
			local ok, outcome: any = pcall(YardService.act, slot, action, second)
			if not ok or type(outcome) ~= "table" then
				table.insert(result.threw, `step {index} ({step.label}): {tostring(outcome)}`)
				outcome = { ok = false, reason = "threw" }
			end
			record.ok = outcome.ok == true
			record.reason = if type(outcome.reason) == "string" then outcome.reason else ""
			record.cost = numberOr(outcome.cost, 0)
			local lineOk, line = pcall(YardService.actLine, slot, action, outcome)
			table.insert(result.actLines, if lineOk then line else `actLine threw: {tostring(line)}`)
		elseif step.kind == "tick" then
			second = plan.now + step.at
			record.ok = tick(index, second)
		elseif step.kind == "tickAfter" then
			second += step.seconds
			record.ok = tick(index, second)
		elseif step.kind == "tickUntil" then
			local ticks = 0
			while ticks < plan.maxTicks do
				local price = Game.upgradePrice(slot.session, crystal.x, crystal.y)
				if type(price) ~= "number" or glowNow() >= price then
					break
				end
				second += 1
				ticks += 1
				if not tick(index, second) then
					record.ok = false
					break
				end
			end
			record.ticks = ticks
		else
			return `unknown step kind {tostring(step.kind)}`
		end
		record.at = second - plan.now
		record.glow = glowNow()
		record.paid = record.glow - before
		record.layout = plot:GetAttribute("Layout")
		record.rate = plot:GetAttribute("Rate")
		record.size = plot:GetAttribute("YardSize")
		table.insert(result.steps, record)
	end

	-- Smoke check: the loop runs without an error. The slot is not in its list (no player), so Glow stays put.
	local before = glowNow()
	local loopOk, loopError = pcall(YardService.second, second + 2000)
	if not loopOk then
		table.insert(result.threw, `YardService.second threw: {tostring(loopError)}`)
	end
	result.loop = { before = before, after = glowNow() }

	for _, item: Instance in plot:GetDescendants() do
		if item.Name == "Pieces" or item.Name == "Beam" or item.Name == "Client" then
			table.insert(result.serverDrawn, item:GetFullName())
		end
	end
	return nil
end
result.error = run()

-- 5. The HUD -----------------------------------------------------------------------------------------------

local function readHud(): { [string]: any }
	local Hud = load(Kit.HUD)
	if type(Hud) ~= "table" or type(Hud.init) ~= "function" then
		return { error = "Hud could not be required" }
	end
	local folder = Instance.new("Folder")
	folder.Name = "Chunk3Hud"
	local ok, err = pcall(Hud.init, folder)
	if not ok then
		folder:Destroy()
		return { error = `Hud.init threw: {tostring(err)}` }
	end
	local want = plan.hud
	local screen = folder:FindFirstChild(want.screen)
	local report: { [string]: any } = { names = {}, buttons = {}, pixelSized = {} }
	if screen == nil then
		folder:Destroy()
		return { error = `Hud.init built nothing named {want.screen}` }
	end
	report.screenName = screen.Name
	report.screenClass = screen.ClassName
	if screen:IsA("ScreenGui") then
		report.resetOnSpawn = screen.ResetOnSpawn
		report.screenInsets = screen.ScreenInsets.Name
	end
	local safe = screen:FindFirstChild(want.safe)
	report.safe = safe ~= nil and safe:IsA("Frame")
	for _, item in screen:GetDescendants() do
		if table.find(want.names, item.Name) then
			report.names[item.Name] = item.ClassName
		end
		if item:IsA("GuiObject") then
			local size, position = item.Size, item.Position
			if size.X.Offset ~= 0 or size.Y.Offset ~= 0 or position.X.Offset ~= 0 or position.Y.Offset ~= 0 then
				table.insert(report.pixelSized, item:GetFullName())
			end
		end
		if item:IsA("TextButton") then
			local constraint = item:FindFirstChildOfClass("UISizeConstraint")
			report.buttons[item.Name] = if constraint
				then { x = constraint.MinSize.X, y = constraint.MinSize.Y }
				else false
		end
	end
	folder:Destroy()
	return report
end
local hudOk, hud = pcall(readHud)
result.hud = if hudOk then hud else { error = tostring(hud) }

local problems: { string } = {}
local notCompared: { string } = {}
Kit.checkChunk3(expected, result, problems, notCompared)
result.problems = problems
result.notCompared = notCompared
local summary: { string } = {}
for _, step in result.steps do
	table.insert(summary, if step.ok then string.format("%.2f", step.glow) else tostring(step.reason))
end
result.ok = Kit.verdict(
	"CHUNK-3",
	`placeVersion={game.PlaceVersion} steps={#result.steps} glow={table.concat(summary, "|")}`,
	problems
)
return result
