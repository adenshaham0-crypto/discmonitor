--!strict
--@timeout 60s
--@check chunk2
-- CHUNK-2: the Route A check of Yard Toy chunk 2 (Yard Toy Contract, section 5, chunk 2).
--
-- Runs as a Luau Execution task on the game place, sent by tools/cloud/task.sh. Scripts do not run in a
-- task, so this calls YardService's core with fixed values instead of a player, a remote and os.time():
--   1. requires, inside pcall, every module the chunk 2 boot scripts require (server and client; the list is
--      read from the two Main files by make_golden.luau). Nothing is started. BuildController is new in the
--      list: requiring it must not touch the camera, input or the local player (contract chunk 1 note).
--   2. reads the three project-file properties of contract 4.5 (StarterPlayer.DevTouchMovementMode,
--      DevComputerMovementMode, StarterGui.ScreenOrientation) from the place.
--   3. ToyWorld.init(), then YardService.open(Kit.CHUNK2.key, Kit.CHUNK2.name, now).
--   4. sends every action of Kit.CHUNK2.steps through YardService.act(slot, action, now + step), inside pcall:
--      place a mirror at (3,3) with o = 1; flip it; flip it back; place the other two bag mirrors; try a
--      fourth; junk (nil, a number, {}, a bad code, a NaN coordinate); then close the slot and act on it.
--      After each step it reads the plot's Layout, Rate and YardSize attributes and makes the ACT line with
--      YardService.actLine (the Act handler emits the same line with warn in a live server).
--   5. looks for anything the server must not draw (Pieces, Beam, Client) under the plot.
-- It does not call YardService.start (no players in a task) or Net.setupServer (nothing is published here), so
-- the Act remote, its rate limit and the warn of the ACT line are not exercised: a phone run shows those.
-- Nothing here yields: no task.wait, no WaitForChild, no DataStore call.
--
-- Compared with what Lune computed from the same actions straight through Game (make_golden.luau): every
-- outcome (ok, reason, cost) and the Layout, Rate and YardSize after it. Also checked against the values the
-- contract itself names (Kit.chunk2Contract): Layout m1@3,3;c1@3,5, then m0@3,3;c1@3,5, then back; Rate 1.15,
-- 0, 1.15; the fourth mirror none_in_bag; every junk action and the closed slot bad_request.
-- The pass rules are Kit.checkChunk2 (tools/cloud/tasks/kit.luau), applied here and again on the build
-- machine. Returns one table with `ok` and `problems`. Prints "CHUNK-2 OK ..." or "CHUNK-2 FAIL ...".

local args = { ... }
local injected: any = args[1]
if type(injected) ~= "table" or injected.kit == nil or type(injected.golden) ~= "table" then
	error("CHUNK-2 must be sent with tools/cloud/task.sh, which adds the kit and the expected values", 0)
end
local Kit: any = injected.kit
local expected: any = injected.golden.chunk2
local plan: any = Kit.CHUNK2

local StarterGui = game:GetService("StarterGui")
local StarterPlayer = game:GetService("StarterPlayer")

local requireFailed: { string } = {}
local result: { [string]: any } = {
	check = "CHUNK-2",
	placeVersion = game.PlaceVersion,
	requireFailed = requireFailed,
	project = {
		devTouchMovementMode = StarterPlayer.DevTouchMovementMode.Name,
		devComputerMovementMode = StarterPlayer.DevComputerMovementMode.Name,
		screenOrientation = StarterGui.ScreenOrientation.Name,
	},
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

-- 3 to 5. The script ---------------------------------------------------------------------------------------

local function numberOr(value: any, fallback: number): number
	return if type(value) == "number" then value else fallback
end

-- Returns a sentence when something stops the script.
local function run(): string?
	local ToyWorld = load(Kit.TOY_WORLD)
	local YardService = load(Kit.YARD_SERVICE)
	if type(ToyWorld) ~= "table" or type(YardService) ~= "table" then
		return "ToyWorld or YardService could not be required"
	end
	for _, name in { "open", "close", "act", "actLine" } do
		if type(YardService[name]) ~= "function" then
			return `YardService has no {name} function`
		end
	end
	local now: number = plan.now

	local initOk, initError = pcall(ToyWorld.init)
	if not initOk then
		return `ToyWorld.init() threw: {tostring(initError)}`
	end
	local openOk, slot = pcall(YardService.open, plan.key, plan.name, now)
	if not openOk then
		return `YardService.open threw: {tostring(slot)}`
	end
	if slot == nil then
		return "YardService.open returned nil with every plot free"
	end
	result.plotIndex = slot.index
	local plot: Instance = slot.plot

	for index, step in plan.steps do
		local closed = false
		if step.closeFirst then
			local closeOk, closeError = pcall(YardService.close, slot, now + index)
			if not closeOk then
				table.insert(
					result.threw,
					`step {index} ({step.label}): YardService.close threw: {tostring(closeError)}`
				)
			end
			closed = true
		end
		local action = step.action()
		local ok, outcome: any = pcall(YardService.act, slot, action, now + index)
		if not ok or type(outcome) ~= "table" then
			table.insert(result.threw, `step {index} ({step.label}): {tostring(outcome)}`)
			outcome = { ok = false, reason = "threw" }
		end
		table.insert(result.steps, {
			label = step.label,
			ok = outcome.ok == true,
			reason = if type(outcome.reason) == "string" then outcome.reason else "",
			cost = numberOr(outcome.cost, 0),
			layout = plot:GetAttribute("Layout"),
			rate = plot:GetAttribute("Rate"),
			size = plot:GetAttribute("YardSize"),
			closed = closed,
		})
		local lineOk, line = pcall(YardService.actLine, slot, action, outcome)
		table.insert(result.actLines, if lineOk then line else `actLine threw: {tostring(line)}`)
	end

	for _, item: Instance in plot:GetDescendants() do
		if item.Name == "Pieces" or item.Name == "Beam" or item.Name == "Client" then
			table.insert(result.serverDrawn, item:GetFullName())
		end
	end
	return nil
end
result.error = run()

local problems: { string } = {}
local notCompared: { string } = {}
Kit.checkChunk2(expected, result, problems, notCompared)
result.problems = problems
result.notCompared = notCompared
local layouts: { string } = {}
for index = 1, 3 do
	local step = result.steps[index]
	table.insert(layouts, if type(step) == "table" then tostring(step.layout) else "?")
end
result.ok = Kit.verdict(
	"CHUNK-2",
	`placeVersion={game.PlaceVersion} steps={#result.steps} layouts={table.concat(layouts, "|")}`,
	problems
)
return result
