--!strict
--@timeout 60s
--@check smoke2
-- SMOKE-2: the Stage 0 yard is built by real Roblox, and built once.
--
-- Runs as a Luau Execution task on the game place, sent by tools/cloud/task.sh. Scripts do not run in a
-- task, so this calls the same entry point Main.server.luau calls: ToyWorld.buildStage0() (Yard Toy
-- Contract, section 2.5). It calls it twice. It does not call WorldService (D54 item 13).
-- This script does not yield, and buildStage0 does not either.
--
-- Compared with what Lune computed from the same blueprints (tools/cloud/make_golden.luau):
--   the facts ToyWorld.describe reports (counts exact, bounds within 0.05 studs, positions within 0.001),
--   the second call's facts equal to the first's, the instances under Workspace.Glowyard by class,
--   the plot's children, and the Lighting properties set in default.project.json.
-- Also returned, not judged: what was in Workspace before the call (shows whether anything of the old
-- Baseplate place survived the publish) and the plot's attributes.
-- Returns one table with `ok` and `problems`. Prints "SMOKE-2 OK ..." or "SMOKE-2 FAIL ...".

local args = { ... }
local injected: any = args[1]
if type(injected) ~= "table" or injected.kit == nil or type(injected.golden) ~= "table" then
	error("SMOKE-2 must be sent with tools/cloud/task.sh, which adds the kit and the expected values", 0)
end
local Kit: any = injected.kit
local expected: any = injected.golden.smoke2

local Lighting = game:GetService("Lighting")
local Workspace = game:GetService("Workspace")

local problems: { string } = {}
local notCompared: { string } = {}

local function childrenOf(parent: Instance): { string }
	local names: { string } = {}
	for _, child in parent:GetChildren() do
		table.insert(names, `{child.Name}:{child.ClassName}`)
	end
	table.sort(names)
	return names
end

local function finish(result: { [string]: any }): { [string]: any }
	local ok = #problems == 0
	result.check = "SMOKE-2"
	result.ok = ok
	result.problems = problems
	result.notCompared = notCompared
	result.placeVersion = game.PlaceVersion
	if ok then
		local first = result.first
		print(`SMOKE-2 OK placeVersion={game.PlaceVersion} parts={first.parts} layout={first.layout} secondCall=same`)
	else
		print(`SMOKE-2 FAIL placeVersion={game.PlaceVersion} problems={#problems}`)
		for index, problem in problems do
			if index > 40 then
				print(`SMOKE-2 ... and {#problems - 40} more`)
				break
			end
			print("SMOKE-2 problem: " .. problem)
		end
	end
	return result
end

local workspaceBefore = childrenOf(Workspace)

-- The build ----------------------------------------------------------------------------------------------

local module = Kit.find(game, Kit.TOY_WORLD)
if module == nil or not module:IsA("ModuleScript") then
	table.insert(problems, `{Kit.TOY_WORLD} is not a ModuleScript in the place`)
	return finish({ workspaceBefore = workspaceBefore })
end

local requireOk, ToyWorld = pcall(require :: any, module)
if not requireOk then
	table.insert(problems, `require({Kit.TOY_WORLD}) failed: {tostring(ToyWorld)}`)
	return finish({ workspaceBefore = workspaceBefore })
end
if type(ToyWorld) ~= "table" or type(ToyWorld.buildStage0) ~= "function" then
	table.insert(problems, `{Kit.TOY_WORLD} has no buildStage0 function`)
	return finish({ workspaceBefore = workspaceBefore })
end

local firstOk, first = pcall(ToyWorld.buildStage0)
if not firstOk or type(first) ~= "table" then
	table.insert(problems, `buildStage0() failed: {tostring(first)}`)
	return finish({ workspaceBefore = workspaceBefore, workspaceAfter = childrenOf(Workspace) })
end
local secondOk, second = pcall(ToyWorld.buildStage0)
if not secondOk or type(second) ~= "table" then
	table.insert(problems, `the second buildStage0() failed: {tostring(second)}`)
	second = nil
end

-- The facts ----------------------------------------------------------------------------------------------

local VECTOR_TOLERANCE = { boundsMin = 0.05, boundsMax = 0.05, pivot = 0.001, spawn = 0.001, sunseed = 0.001 }

if expected.facts == nil then
	table.insert(notCompared, "facts: make_golden had no expected facts (see its notes)")
else
	local differences: { string } = {}
	local expectedPlain: { [string]: any } = {}
	local actualPlain: { [string]: any } = {}
	for key, value in expected.facts do
		if VECTOR_TOLERANCE[key] == nil then
			expectedPlain[key] = value
		else
			Kit.vec(value, first[key], VECTOR_TOLERANCE[key], "first." .. key, differences)
		end
	end
	for key, value in first do
		if VECTOR_TOLERANCE[key] == nil then
			actualPlain[key] = value
		end
	end
	Kit.diff(expectedPlain, actualPlain, Kit.TOLERANCE, "first", differences)
	for _, difference in differences do
		table.insert(problems, "differs from Lune: " .. difference)
	end
end

if second ~= nil then
	local differences: { string } = {}
	Kit.diff(first, second, 0, "second", differences)
	for _, difference in differences do
		table.insert(problems, "the second call changed something: " .. difference)
	end
end

-- The tree -----------------------------------------------------------------------------------------------

local workspaceAfter = childrenOf(Workspace)
local created: { string } = {}
for _, name in workspaceAfter do
	if table.find(workspaceBefore, name) == nil then
		table.insert(created, name)
	end
end

local classes: { [string]: number } = {}
local plotChildren: { string } = {}
local plotAttributes: { [string]: any } = {}
local rootName: string = expected.rootName or ToyWorld.ROOT_NAME or "Glowyard"
local root = Workspace:FindFirstChild(rootName)
if root == nil then
	table.insert(problems, `Workspace.{rootName} does not exist after buildStage0()`)
else
	classes[root.ClassName] = 1
	for _, item in root:GetDescendants() do
		classes[item.ClassName] = (classes[item.ClassName] or 0) + 1
	end
	local plots = root:FindFirstChild("Plots")
	local plot = plots and plots:FindFirstChild("Plot1")
	if plot == nil then
		table.insert(problems, `Workspace.{rootName}.Plots.Plot1 does not exist after buildStage0()`)
	else
		plotChildren = childrenOf(plot)
		for name, value in plot:GetAttributes() do
			plotAttributes[name] = value
		end
	end
end

local expectedCreated = { `{rootName}:Folder` }
local treeDifferences: { string } = {}
Kit.diff(expectedCreated, created, 0, "createdInWorkspace", treeDifferences)
if expected.classes ~= nil then
	Kit.diff(expected.classes, classes, 0, "classes", treeDifferences)
end
if expected.plotChildren ~= nil then
	Kit.diff(expected.plotChildren, plotChildren, 0, "plotChildren", treeDifferences)
end
for _, difference in treeDifferences do
	table.insert(problems, "tree: " .. difference)
end

-- Lighting -----------------------------------------------------------------------------------------------

local ambient = Lighting.Ambient
local lighting = {
	clockTime = Lighting.ClockTime,
	globalShadows = Lighting.GlobalShadows,
	ambient = { ambient.R, ambient.G, ambient.B },
}
if expected.lighting == nil then
	table.insert(notCompared, "lighting: default.project.json has no Lighting block")
else
	local differences: { string } = {}
	Kit.vec({ expected.lighting.clockTime }, { lighting.clockTime }, 0.01, "lighting.clockTime", differences)
	Kit.vec(expected.lighting.ambient, lighting.ambient, 0.01, "lighting.ambient", differences)
	if lighting.globalShadows ~= expected.lighting.globalShadows then
		table.insert(
			differences,
			`lighting.globalShadows: expected {tostring(expected.lighting.globalShadows)}, got {tostring(
				lighting.globalShadows
			)}`
		)
	end
	for _, difference in differences do
		table.insert(problems, "differs from the project file: " .. difference)
	end
end

return finish({
	first = first,
	second = second,
	lighting = lighting,
	classes = classes,
	created = created,
	plotChildren = plotChildren,
	plotAttributes = plotAttributes,
	workspaceBefore = workspaceBefore,
	workspaceAfter = workspaceAfter,
})
