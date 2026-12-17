--!strict
--@timeout 120s
--@check round1
-- ROUND-1: the Route A check of Round Toy R1 (Round Toy Contract, R1, Route A).
--
-- Runs as a Luau Execution task on the game place, sent by tools/cloud/task.sh. Scripts do not run in a task, so this
-- calls YardService's and RoundService's cores with fixed times (the yard's whole unix seconds, the round's server
-- time) instead of a player, the remotes and the clocks:
--   1. requires, inside pcall, every module the R1 boot scripts require (server and client; the list is read from the
--      two Main files by make_golden.luau). Nothing is started.
--   2 to 10. ToyWorld.init(), then Kit.round1 with a driver over the place's YardService and RoundService: the yard
--      earns; round 1 on the lowest-id Tight 5 board, played to Sun with the answer (BoardAnswers, a server module)
--      and ended by time; home, paid for the time away; round 2 ended with Done; commands with nothing parked; a
--      player who leaves mid-round and the next player who joins. It also keeps the ROUND log lines RoundService makes
--      (startLine, actLine, endLine through onEnded, homeLine), without warn.
--   11. builds the HUD and the results panel with Hud.init(folder) and ResultsPanel.init(folder) into a Folder that is
--      never parented, and reads back every R1 name, each button's 44 px minimum and any size with a pixel part;
--      then looks for Pieces, Beam or Client under the plot (the server draws none).
-- No step waits: no task.wait, no WaitForChild, no DataStore call. RoundService.start is not called (no players).
--
-- Compared with Kit.round1 run under Lune on a model written straight on Round and Game (make_golden.luau), and with
-- the values the contract names (Kit.round1Contract). The pass rules are Kit.checkRound1, applied here and again on
-- the build machine. Prints "ROUND-1 OK ..." or "ROUND-1 FAIL ...".

local args = { ... }
local injected: any = args[1]
if type(injected) ~= "table" or injected.kit == nil or type(injected.golden) ~= "table" then
	error("ROUND-1 must be sent with tools/cloud/task.sh, which adds the kit and the expected values", 0)
end
local Kit: any = injected.kit
local expected: any = injected.golden.round1
local plan: any = Kit.ROUND1

local requireFailed: { string } = {}
local result: { [string]: any } = {
	check = "ROUND-1",
	placeVersion = game.PlaceVersion,
	requireFailed = requireFailed,
	threw = {},
	serverDrawn = {},
	lines = { start = {}, act = {}, ["end"] = {}, home = {} },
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
	if not table.find(bootModules, fullName) then
		table.insert(bootModules, fullName)
	end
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

-- 2 to 10. The script --------------------------------------------------------------------------------------

local plotsSeen: { Instance } = {}

local function run(): string?
	local ToyWorld = load(Kit.TOY_WORLD)
	local YardService = load(Kit.YARD_SERVICE)
	local RoundService = load(plan.roundService)
	local BoardPool = load(Kit.ROUND0.pool)
	local BoardAnswers = load(Kit.ROUND0.answers)
	local Layout = load(Kit.ROUND0.layout)
	local BeamSim = load(Kit.ROUND0.beamSim)
	local required: { [string]: any } = {
		ToyWorld = ToyWorld,
		YardService = YardService,
		RoundService = RoundService,
		BoardPool = BoardPool,
		BoardAnswers = BoardAnswers,
		Layout = Layout,
		BeamSim = BeamSim,
	}
	for name, value in required do
		if type(value) ~= "table" then
			return `{name} could not be required`
		end
	end
	local initOk, initError = pcall(ToyWorld.init)
	if not initOk then
		return `ToyWorld.init() threw: {tostring(initError)}`
	end

	-- Every call goes through pcall, so one that throws is reported and the script goes on.
	local function call(label: string, fn: any, ...: any): any
		local packed = table.pack(pcall(fn, ...))
		if not packed[1] then
			table.insert(result.threw, `{label}: {tostring(packed[2])}`)
			return nil
		end
		return packed[2]
	end

	RoundService.onEnded:connect(function(slot: any, roundResult: any)
		table.insert(result.lines["end"], (RoundService.endLine(slot, roundResult)))
	end)

	local function attribute(plot: Instance, name: string): any
		return plot:GetAttribute(name)
	end

	local d: { [string]: any } = { Layout = Layout, BeamSim = BeamSim }
	function d.open(key: number, name: string, nowUnix: number): any
		local slot = call("YardService.open", YardService.open, key, name, nowUnix)
		if slot ~= nil then
			table.insert(plotsSeen, slot.plot)
		end
		return slot
	end
	function d.yardAct(slot: any, action: any, nowUnix: number): any
		return call("YardService.act", YardService.act, slot, action, nowUnix)
	end
	function d.yardTick(slot: any, nowUnix: number)
		call("YardService.tick", YardService.tick, slot, nowUnix)
	end
	function d.pick(slot: any): any
		return call("RoundService.pick", RoundService.pick, slot) or BoardPool.byRecipe("tight5")[1]
	end
	function d.board(id: number): any
		return BoardPool.byId(id)
	end
	function d.begin(slot: any, board: any, now: number, nowUnix: number)
		local round = call("RoundService.begin", RoundService.begin, slot, board, now, nowUnix)
		if round ~= nil then
			table.insert(result.lines.start, (RoundService.startLine(slot, round)))
		end
	end
	function d.act(slot: any, action: any, now: number): any
		local outcome = call("RoundService.act", RoundService.act, slot, action, now)
		if outcome ~= nil then
			table.insert(result.lines.act, (RoundService.actLine(slot, action, outcome, now)))
		end
		return outcome
	end
	function d.tick(slot: any, now: number): any
		return call("RoundService.tick", RoundService.tick, slot, now)
	end
	function d.done(slot: any, now: number): any
		return call("RoundService.done", RoundService.done, slot, now)
	end
	function d.home(slot: any, now: number, nowUnix: number): any
		local away = call("RoundService.home", RoundService.home, slot, now, nowUnix)
		if away ~= nil then
			table.insert(result.lines.home, (RoundService.homeLine(slot, away)))
		end
		return away
	end
	function d.close(slot: any, nowUnix: number)
		call("YardService.close", YardService.close, slot, nowUnix)
	end
	function d.attrs(slot: any): any
		local plot = slot.plot
		local out: { [string]: any } = {}
		for _, name in { "Mode", "BoardId", "YardSeed", "YardSize", "Layout", "Rate", "OwnerUserId" } do
			out[name] = attribute(plot, name)
		end
		return out
	end
	function d.baseParts(slot: any): number
		local facts = call("ToyWorld.describe", ToyWorld.describe, slot.plot)
		return if facts ~= nil then facts.baseParts else -1
	end
	function d.plotIndex(slot: any): number
		return slot.index
	end
	function d.boardSeed(slot: any): number?
		local session = call("YardService.synced", YardService.synced, slot)
		local board = session and session.data.board
		return if board ~= nil then board.seed else nil
	end
	function d.yardGlow(slot: any): number
		return slot.session.data.glow
	end
	function d.view(slot: any, now: number): any
		return call("RoundService.view", RoundService.view, slot, now)
	end
	function d.resultView(slot: any): any
		return call("RoundService.resultView", RoundService.resultView, slot)
	end
	function d.tightBoards(): any
		local list = {}
		for _, board in BoardPool.byRecipe("tight5") do
			table.insert(list, { id = board.id, seed = board.seed })
		end
		return list
	end
	function d.answerLayout(id: number): string
		local answer = BoardAnswers.byId[id]
		return if answer then answer.layout else ""
	end

	local ok, value = pcall(Kit.round1, d)
	if not ok then
		return `Kit.round1 threw: {tostring(value)}`
	end
	result.run = value

	for _, plot in plotsSeen do
		for _, item: Instance in plot:GetDescendants() do
			if item.Name == "Pieces" or item.Name == "Beam" or item.Name == "Client" then
				table.insert(result.serverDrawn, item:GetFullName())
			end
		end
	end
	return nil
end
result.error = run()

-- 11. The HUD and the results panel --------------------------------------------------------------------------

local function readUi(): { [string]: any }
	local Hud = load(Kit.HUD)
	local ResultsPanel = load(plan.resultsPanel)
	if type(Hud) ~= "table" or type(ResultsPanel) ~= "table" then
		return { error = "Hud or ResultsPanel could not be required" }
	end
	local folder = Instance.new("Folder")
	folder.Name = "Round1Ui"
	local okHud, errHud = pcall(Hud.init, folder)
	if not okHud then
		folder:Destroy()
		return { error = `Hud.init threw: {tostring(errHud)}` }
	end
	local okResults, errResults = pcall(ResultsPanel.init, folder)
	if not okResults then
		folder:Destroy()
		return { error = `ResultsPanel.init threw: {tostring(errResults)}` }
	end
	local report: { [string]: any } = { names = {}, buttons = {}, pixelSized = {} }
	for _, screenName in { "Hud", "Results" } do
		local screen = folder:FindFirstChild(screenName)
		local found: { [string]: string } = {}
		report.names[screenName] = found
		if screen ~= nil then
			for _, item in screen:GetDescendants() do
				if table.find(plan.hud[screenName], item.Name) then
					found[item.Name] = item.ClassName
				end
				if item:IsA("GuiObject") then
					local size, position = item.Size, item.Position
					if size.X.Offset ~= 0 or size.Y.Offset ~= 0 or position.X.Offset ~= 0 or position.Y.Offset ~= 0 then
						table.insert(report.pixelSized, item:GetFullName())
					end
				end
				if item:IsA("TextButton") then
					local constraint = item:FindFirstChildOfClass("UISizeConstraint")
					report.buttons[`{screenName}.{item.Name}`] = if constraint
						then { x = constraint.MinSize.X, y = constraint.MinSize.Y }
						else false
				end
			end
		end
	end
	folder:Destroy()
	return report
end
local uiOk, ui = pcall(readUi)
result.hud = if uiOk then ui else { error = tostring(ui) }

local problems: { string } = {}
local notCompared: { string } = {}
Kit.checkRound1(expected, result, problems, notCompared)
result.problems = problems
result.notCompared = notCompared
local run1 = result.run or {}
local r1 = run1.r1End and run1.r1End.result or {}
local r2 = run1.r2Result or {}
result.ok = Kit.verdict(
	"ROUND-1",
	`placeVersion={game.PlaceVersion} boards={tostring(run1.b1 and run1.b1.id)},{tostring(run1.b2 and run1.b2.id)},{tostring(
		run1.b3 and run1.b3.id
	)} round1={tostring(r1.points)} {tostring(r1.medal)} round2={tostring(r2.points)} {tostring(r2.medal)} glow={tostring(
		run1.home2 and run1.home2.yardGlow
	)}`,
	problems
)
return result
