--!strict
--@timeout 120s
--@check round0
-- ROUND-0: the Route A check of Round Toy chunk R0 (Round Toy Contract, section 4, R0).
--
-- Runs as a Luau Execution task on the game place, sent by tools/cloud/task.sh. Scripts do not run in a task and
-- nothing here needs a player:
--   1. requires, inside pcall, BoardPool, Round, BeamSim, Layout, YardGen, BoardAnswers (under ServerScriptService)
--      and every module the R0 boot scripts require (the list is read from the two Main files by make_golden.luau).
--      Nothing is started.
--   2. re-traces every stored par layout (Kit.round0): the board's terrain by Round.terrain, the answer decoded,
--      BeamSim.trace, then a Round.open with every answer piece placed through Round.act; the terrain as a string.
--   3. plays the scripted round of the contract on the lowest-id Tight 5 board (Kit.round0): the countdown refusal,
--      every answer piece, flips, a pickup, a move, five actions a round must refuse, two malformed ones, Done.
--   4. checks what decides that a client cannot see the answers: BoardAnswers's full name; no instance named
--      BoardAnswers under ReplicatedStorage, ReplicatedFirst, StarterPlayer, StarterGui, StarterPack, Workspace or
--      Lighting; no layout-like string and no answer's layout in any table a ReplicatedStorage.Shared.Config module
--      returns. Roblox documents that ServerScriptService is not replicated; the phone's ANSWERS line is the client
--      side's smoke check.
-- No step waits: no task.wait, no WaitForChild, no DataStore call.
--
-- Compared with what Lune computed from the same Kit.round0 (make_golden.luau), within Kit.TOLERANCE, and with the
-- values the contract names (Kit.round0Contract): 60 + 60 boards, every par re-traced within 1e-9, 1000 points per
-- board, the refusal reasons of the script, and a Sun result. The pass rules are Kit.checkRound0, applied here and
-- again on the build machine. Returns one table with `ok` and `problems`. Prints "ROUND-0 OK ..." or "ROUND-0 FAIL ...".

local args = { ... }
local injected: any = args[1]
if type(injected) ~= "table" or injected.kit == nil or type(injected.golden) ~= "table" then
	error("ROUND-0 must be sent with tools/cloud/task.sh, which adds the kit and the expected values", 0)
end
local Kit: any = injected.kit
local expected: any = injected.golden.round0
local plan: any = Kit.ROUND0

local requireFailed: { string } = {}
local result: { [string]: any } = {
	check = "ROUND-0",
	placeVersion = game.PlaceVersion,
	requireFailed = requireFailed,
}

-- 1. The modules ---------------------------------------------------------------------------------------------

local loadedNames: { string } = {}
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
	table.insert(loadedNames, fullName)
	return value
end

local modules: { [string]: any } = {
	BoardPool = load(plan.pool),
	Round = load(plan.round),
	BeamSim = load(plan.beamSim),
	Layout = load(plan.layout),
	YardGen = load(plan.yardGen),
	BoardAnswers = load(plan.answers),
}
for _, side in { "server", "client" } do
	for _, fullName in expected.bootModules[side] or {} do
		load(fullName)
	end
end
result.bootModules = { server = {}, client = {} }
for _, side in { "server", "client" } do
	for _, fullName in expected.bootModules[side] or {} do
		if table.find(loadedNames, fullName) then
			table.insert(result.bootModules[side], fullName)
		end
	end
end

-- 2 and 3. The re-trace and the scripted round -----------------------------------------------------------------

local function run(): string?
	for name, module in modules do
		if type(module) ~= "table" then
			return `{name} could not be required`
		end
	end
	local ok, value = pcall(Kit.round0, modules)
	if not ok then
		return `Kit.round0 threw: {tostring(value)}`
	end
	result.run = value
	return nil
end
result.error = run()

-- 4. Visibility -----------------------------------------------------------------------------------------------

local function visibility(): { [string]: any }
	local report: { [string]: any } = { found = {}, layouts = {}, configModules = 0 }
	local answersModule = Kit.find(game, plan.answers)
	report.answersFullName = if answersModule then answersModule:GetFullName() else nil
	for _, serviceName in plan.hiddenFrom do
		local ok, found = pcall(function()
			return game:GetService(serviceName):FindFirstChild(plan.answersName, true)
		end)
		if not ok then
			table.insert(report.found, `{serviceName}: the search threw: {tostring(found)}`)
		elseif found ~= nil then
			table.insert(report.found, found:GetFullName())
		end
	end
	local answerLayouts: { [string]: boolean } = {}
	if type(modules.BoardAnswers) == "table" then
		for _, answer in modules.BoardAnswers.byId do
			answerLayouts[answer.layout] = true
		end
	end
	local config = Kit.find(game, plan.config)
	if config == nil then
		table.insert(report.layouts, `{plan.config} is missing`)
		return report
	end
	for _, module in config:GetDescendants() do
		if module:IsA("ModuleScript") then
			local ok, value = pcall(require :: any, module)
			if not ok then
				table.insert(report.layouts, `{module:GetFullName()}: require failed: {tostring(value)}`)
			else
				report.configModules += 1
				Kit.layoutStrings(value, answerLayouts, module:GetFullName(), report.layouts)
			end
		end
	end
	return report
end
local visOk, vis = pcall(visibility)
result.visibility = if visOk then vis else { found = { `the visibility checks threw: {tostring(vis)}` }, layouts = {} }

local problems: { string } = {}
local notCompared: { string } = {}
Kit.checkRound0(expected, result, problems, notCompared)
result.problems = problems
result.notCompared = notCompared
local runValue = result.run or {}
result.ok = Kit.verdict(
	"ROUND-0",
	`placeVersion={game.PlaceVersion} boards={#(runValue.boards or {})} script={#(runValue.steps or {})} steps on board {tostring(
		runValue.scriptBoard
	)} points={tostring(type(runValue.result) == "table" and runValue.result.points)}`,
	problems
)
return result
