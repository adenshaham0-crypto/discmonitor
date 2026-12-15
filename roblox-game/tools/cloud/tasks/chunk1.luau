--!strict
--@timeout 60s
--@check chunk1
-- CHUNK-1: the Route A check of Yard Toy chunk 1 (Yard Toy Contract, section 5, chunk 1).
--
-- Runs as a Luau Execution task on the game place, sent by tools/cloud/task.sh. Scripts do not run in a
-- task, so this calls what Main.server.luau calls, with fixed values instead of players and os.time():
--   1. requires, inside pcall, every module the chunk 1 boot scripts require (server and client; the list is
--      read from the two Main files by make_golden.luau). Nothing is started.
--   2. ToyWorld.init(), then describes Plot1: a free plot with the starter Base and a Spawn pad.
--   3. YardService.open twice (Kit.CHUNK1.first and .second), describes both plots, reads their attributes.
--   4. closes the first slot and describes Plot1 again: free, with the starter Base.
--   5. opens a third slot, which must get Plot1 back (the very same Model).
--   6. opens until open returns nil: plots 3 to 8, then nil.
--   7. with every plot taken, counts the instances under Workspace.Glowyard by class and looks for anything
--      the server must not draw (Pieces, Beam, Client).
--   8. closes every slot and reads every plot's attributes: all free again.
-- It does not call YardService.start (no players in a task) or Net.setupServer (nothing is published here).
-- Nothing here yields: no task.wait, no WaitForChild, no DataStore call.
--
-- Compared with what Lune computed from the same Game sessions and blueprints (make_golden.luau): the
-- describe facts of each plot (counts exact, bounds within 0.05 studs, positions within 0.001), which plot
-- each open got, the pivots 120 studs apart, the owner attributes, the instances by class when full, and the
-- Lighting block of default.project.json. Checked inside the task only, against the live sessions: every
-- plot's yard attributes equal the session that owns it.
-- The pass rules are Kit.checkChunk1 (tools/cloud/tasks/kit.luau), applied here and again on the build
-- machine. Returns one table with `ok` and `problems`. Prints "CHUNK-1 OK ..." or "CHUNK-1 FAIL ...".

local args = { ... }
local injected: any = args[1]
if type(injected) ~= "table" or injected.kit == nil or type(injected.golden) ~= "table" then
	error("CHUNK-1 must be sent with tools/cloud/task.sh, which adds the kit and the expected values", 0)
end
local Kit: any = injected.kit
local expected: any = injected.golden.chunk1
local plan: any = Kit.CHUNK1

local Lighting = game:GetService("Lighting")
local Workspace = game:GetService("Workspace")

local function childrenOf(parent: Instance): { string }
	local names: { string } = {}
	for _, child in parent:GetChildren() do
		table.insert(names, `{child.Name}:{child.ClassName}`)
	end
	table.sort(names)
	return names
end

local ambient = Lighting.Ambient
local requireFailed: { string } = {}
local result: { [string]: any } = {
	check = "CHUNK-1",
	placeVersion = game.PlaceVersion,
	workspaceBefore = childrenOf(Workspace),
	lighting = {
		clockTime = Lighting.ClockTime,
		globalShadows = Lighting.GlobalShadows,
		ambient = { ambient.R, ambient.G, ambient.B },
	},
	requireFailed = requireFailed,
	facts = {},
	indexes = {},
	owners = {},
	attributeMismatches = {},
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

-- 2 to 8. The script ---------------------------------------------------------------------------------------

local function attribute(plot: Instance, name: string): any
	return plot:GetAttribute(name)
end

-- Every yard attribute of an open slot's plot against its session. Appends what differs.
local function matchSession(slot: any, key: number, name: string)
	local plot, session = slot.plot, slot.session
	local want: { [string]: any } = {
		OwnerUserId = key,
		OwnerName = name,
		YardSeed = session.data.yardSeed,
		YardSize = session.data.yardSize,
		Layout = session.data.layout,
		Rate = session.baseRate,
		Index = slot.index,
	}
	for attributeName, value in want do
		local got = attribute(plot, attributeName)
		if got ~= value then
			table.insert(
				result.attributeMismatches,
				`{plot.Name}.{attributeName} is {tostring(got)}, the session says {tostring(value)}`
			)
		end
	end
end

local function owner(plot: Instance): { any }
	return { plot.Name, attribute(plot, "OwnerUserId"), attribute(plot, "OwnerName") }
end

-- Returns a sentence when something stops the script.
local function run(): string?
	local ToyWorld = load(Kit.TOY_WORLD)
	local YardService = load(Kit.YARD_SERVICE)
	if type(ToyWorld) ~= "table" or type(YardService) ~= "table" then
		return "ToyWorld or YardService could not be required"
	end
	for _, name in { "init", "plot", "plots", "describe" } do
		if type(ToyWorld[name]) ~= "function" then
			return `ToyWorld has no {name} function`
		end
	end
	for _, name in { "open", "close" } do
		if type(YardService[name]) ~= "function" then
			return `YardService has no {name} function`
		end
	end
	local now: number = plan.now

	-- 2.
	local initOk, initError = pcall(ToyWorld.init)
	if not initOk then
		return `ToyWorld.init() threw: {tostring(initError)}`
	end
	local plot1 = ToyWorld.plot(1)
	result.facts.initial = ToyWorld.describe(plot1)

	-- 3.
	local openOk, first, second = pcall(function()
		local a = YardService.open(plan.first.key, plan.first.name, now)
		local b = YardService.open(plan.second.key, plan.second.name, now + 1)
		return a, b
	end)
	if not openOk then
		return `YardService.open threw: {tostring(first)}`
	end
	if first == nil or second == nil then
		return "YardService.open returned nil with every plot free"
	end
	table.insert(result.indexes, first.index)
	table.insert(result.indexes, second.index)
	result.facts.first = ToyWorld.describe(first.plot)
	result.facts.second = ToyWorld.describe(second.plot)
	result.plotChildren = childrenOf(first.plot)
	table.insert(result.owners, owner(first.plot))
	table.insert(result.owners, owner(second.plot))
	matchSession(first, plan.first.key, plan.first.name)
	matchSession(second, plan.second.key, plan.second.name)

	-- 4.
	local closeOk, closeError = pcall(YardService.close, first, now + 2)
	if not closeOk then
		return `YardService.close threw: {tostring(closeError)}`
	end
	result.facts.freed = ToyWorld.describe(first.plot)
	table.insert(result.owners, owner(first.plot))

	-- 5.
	local thirdOk, third = pcall(YardService.open, plan.third.key, plan.third.name, now + 3)
	if not thirdOk then
		return `the third YardService.open threw: {tostring(third)}`
	end
	if third == nil then
		return "the third YardService.open returned nil with a plot free"
	end
	table.insert(result.indexes, third.index)
	result.reusedSamePlot = third.plot == first.plot
	matchSession(third, plan.third.key, plan.third.name)

	-- 6.
	local open: { any } = { second, third }
	for try = 1, plan.maxFillTries do
		local key = plan.fill + try
		local fillOk, slot = pcall(YardService.open, key, `Fill{try}`, now + 3 + try)
		if not fillOk then
			return `YardService.open threw while filling: {tostring(slot)}`
		end
		if slot == nil then
			table.insert(result.indexes, 0)
			break
		end
		table.insert(result.indexes, slot.index)
		table.insert(open, slot)
		matchSession(slot, key, `Fill{try}`)
	end

	-- 7.
	local root = Workspace:FindFirstChild(expected.rootName)
	local classes: { [string]: number } = {}
	if root ~= nil then
		classes[root.ClassName] = 1
		for _, item in root:GetDescendants() do
			classes[item.ClassName] = (classes[item.ClassName] or 0) + 1
		end
	end
	result.classesWhenFull = classes
	local serverDrawn: { string } = result.serverDrawn
	for _, plot in ToyWorld.plots() do
		for _, item: Instance in plot:GetDescendants() do
			if item.Name == "Pieces" or item.Name == "Beam" or item.Name == "Client" then
				table.insert(serverDrawn, item:GetFullName())
			end
		end
	end

	-- 8.
	for _, slot in open do
		local ok, err = pcall(YardService.close, slot, now + 100)
		if not ok then
			return `YardService.close threw while emptying: {tostring(err)}`
		end
	end
	local freeAtEnd: { string } = {}
	for _, plot in ToyWorld.plots() do
		local facts = ToyWorld.describe(plot)
		table.insert(
			freeAtEnd,
			`{plot.Name} owner={tostring(attribute(plot, "OwnerUserId"))} name={tostring(attribute(plot, "OwnerName"))} layout={facts.layout} size={facts.yardSize} seed={facts.yardSeed} rate={facts.rate} base={facts.baseParts}`
		)
	end
	result.freeAtEnd = freeAtEnd
	return nil
end
result.error = run()

local created: { string } = {}
for _, name in childrenOf(Workspace) do
	if table.find(result.workspaceBefore, name) == nil then
		table.insert(created, name)
	end
end
result.created = created

local problems: { string } = {}
local notCompared: { string } = {}
Kit.checkChunk1(expected, result, problems, notCompared)
result.problems = problems
result.notCompared = notCompared
local second = result.facts.second
result.ok = Kit.verdict(
	"CHUNK-1",
	`placeVersion={game.PlaceVersion} opens={#result.indexes} base={if type(second) == "table"
		then tostring(second.baseParts)
		else "?"}`,
	problems
)
return result
