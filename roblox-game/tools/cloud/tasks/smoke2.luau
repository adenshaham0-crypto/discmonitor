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
-- The pass rules are Kit.checkSmoke2 (tools/cloud/tasks/kit.luau), applied here and again on the build
-- machine. Returns one table with `ok` and `problems`. Prints "SMOKE-2 OK ..." or "SMOKE-2 FAIL ...".

local args = { ... }
local injected: any = args[1]
if type(injected) ~= "table" or injected.kit == nil or type(injected.golden) ~= "table" then
	error("SMOKE-2 must be sent with tools/cloud/task.sh, which adds the kit and the expected values", 0)
end
local Kit: any = injected.kit
local expected: any = injected.golden.smoke2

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
local result: { [string]: any } = {
	check = "SMOKE-2",
	placeVersion = game.PlaceVersion,
	workspaceBefore = childrenOf(Workspace),
	lighting = {
		clockTime = Lighting.ClockTime,
		globalShadows = Lighting.GlobalShadows,
		ambient = { ambient.R, ambient.G, ambient.B },
	},
}

-- Calls the entry point twice. Returns a sentence when something stops it.
local function build(): string?
	local module = Kit.find(game, Kit.TOY_WORLD)
	if module == nil or not module:IsA("ModuleScript") then
		return `{Kit.TOY_WORLD} is not a ModuleScript in the place`
	end
	local requireOk, ToyWorld = pcall(require :: any, module)
	if not requireOk then
		return `require({Kit.TOY_WORLD}) failed: {tostring(ToyWorld)}`
	end
	if type(ToyWorld) ~= "table" or type(ToyWorld.buildStage0) ~= "function" then
		return `{Kit.TOY_WORLD} has no buildStage0 function`
	end
	local firstOk, first = pcall(ToyWorld.buildStage0)
	if not firstOk then
		return `buildStage0() threw: {tostring(first)}`
	end
	result.first = first
	local secondOk, second = pcall(ToyWorld.buildStage0)
	if not secondOk then
		return `the second buildStage0() threw: {tostring(second)}`
	end
	result.second = second
	return nil
end
result.error = build()

-- What is in the world now, read without trusting ToyWorld.describe.
local workspaceAfter = childrenOf(Workspace)
local created: { string } = {}
for _, name in workspaceAfter do
	if table.find(result.workspaceBefore, name) == nil then
		table.insert(created, name)
	end
end
local classes: { [string]: number } = {}
local plotChildren: { string } = {}
local plotAttributes: { [string]: any } = {}
local root = Workspace:FindFirstChild(expected.rootName or "Glowyard")
if root ~= nil then
	classes[root.ClassName] = 1
	for _, item in root:GetDescendants() do
		classes[item.ClassName] = (classes[item.ClassName] or 0) + 1
	end
	local plots = root:FindFirstChild("Plots")
	local plot = plots and plots:FindFirstChild("Plot1")
	if plot ~= nil then
		plotChildren = childrenOf(plot)
		for name, value in plot:GetAttributes() do
			plotAttributes[name] = value
		end
	end
end
result.workspaceAfter = workspaceAfter
result.created = created
result.classes = classes
result.plotChildren = plotChildren
result.plotAttributes = plotAttributes

local problems: { string } = {}
local notCompared: { string } = {}
Kit.checkSmoke2(expected, result, problems, notCompared)
result.problems = problems
result.notCompared = notCompared
local first = result.first
result.ok = Kit.verdict(
	"SMOKE-2",
	`placeVersion={game.PlaceVersion} parts={if type(first) == "table" then tostring(first.parts) else "?"}`,
	problems
)
return result
