--!strict
--@timeout 60s
--@check smoke1
-- SMOKE-1: the game place loads its pure modules in real Roblox and they compute what Lune computes.
--
-- Runs as a Luau Execution task on the game place (default.project.json), sent by tools/cloud/task.sh.
-- A task is not a running game: no Script has run, there is no client, RunService:IsRunning() is false.
-- This script does not yield: no task.wait, no DataStore, no WaitForChild.
--
-- What it does:
--   1. requires, inside pcall, every ModuleScript under the folders in Kit.SWEEP_FOLDERS and the two
--      modules in Kit.SWEEP_MODULES. These modules reach each other with relative string requires
--      ("./Sibling", "../Util/Rng"), so this is the first proof that those resolve in the engine.
--   2. runs Kit.probe against the loaded modules and compares every value with the one Lune computed.
--   3. reports what kind of environment it ran in.
-- Returns one table. `ok` is the verdict, `problems` says why not. Prints "SMOKE-1 OK ..." or
-- "SMOKE-1 FAIL ...".

local args = { ... }
local injected: any = args[1]
if type(injected) ~= "table" or injected.kit == nil or type(injected.golden) ~= "table" then
	error("SMOKE-1 must be sent with tools/cloud/task.sh, which adds the kit and the expected values", 0)
end
local Kit: any = injected.kit
local expected: any = injected.golden.smoke1

local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local problems: { string } = {}

-- 1. The sweep -------------------------------------------------------------------------------------------

local modules: { Instance } = {}
for _, folderName in Kit.SWEEP_FOLDERS do
	local folder = Kit.find(game, folderName)
	if folder == nil then
		table.insert(problems, `folder {folderName} is not in the place`)
	else
		for _, item in folder:GetDescendants() do
			if item:IsA("ModuleScript") then
				table.insert(modules, item)
			end
		end
	end
end
for _, moduleName in Kit.SWEEP_MODULES do
	local module = Kit.find(game, moduleName)
	if module == nil or not module:IsA("ModuleScript") then
		table.insert(problems, `module {moduleName} is not in the place`)
	else
		table.insert(modules, module)
	end
end
table.sort(modules, function(a: Instance, b: Instance): boolean
	return a:GetFullName() < b:GetFullName()
end)

local loaded: { string } = {}
local failed: { string } = {}
for _, module in modules do
	local ok, err = pcall(require :: any, module)
	if ok then
		table.insert(loaded, module:GetFullName())
	else
		table.insert(failed, `{module:GetFullName()}: {tostring(err)}`)
	end
end
for _, failure in failed do
	table.insert(problems, "require failed: " .. failure)
end

-- The list Lune expects comes from the same Rojo project, so a difference means the published file is
-- not the tree that was built here.
local listDifferences: { string } = {}
Kit.diff(expected.modules, loaded, 0, "loaded", listDifferences)
if #failed == 0 and #listDifferences > 0 then
	table.insert(problems, `loaded {#loaded} modules, expected {expected.moduleCount}`)
	for _, difference in listDifferences do
		table.insert(problems, difference)
	end
end

-- 2. The probe -------------------------------------------------------------------------------------------

local function req(path: string): any
	local fullName = Kit.SHARED .. "." .. string.gsub(path, "/", ".")
	local module = Kit.find(game, fullName)
	if module == nil then
		error(`{fullName} is not in the place`, 0)
	end
	return (require :: any)(module)
end

local differences: { string } = {}
local probeOk, probeResult = pcall(Kit.probe, req)
local golden: any = nil
if probeOk then
	golden = probeResult
	Kit.diff(expected.probe, golden, Kit.TOLERANCE, "golden", differences)
	for _, difference in differences do
		table.insert(problems, "differs from Lune: " .. difference)
	end
else
	table.insert(problems, "the probe threw: " .. tostring(probeResult))
end

-- 3. The environment -------------------------------------------------------------------------------------

local function className(fullName: string): string
	local instance = Kit.find(game, fullName)
	return if instance then instance.ClassName else ""
end

local serverMainClass = className(Kit.SERVER_MAIN)
local clientMainClass = className(Kit.CLIENT_MAIN)
local isServer = RunService:IsServer()
local streaming = Workspace.StreamingEnabled

if serverMainClass ~= expected.serverMainClass then
	table.insert(problems, `{Kit.SERVER_MAIN} is "{serverMainClass}", expected "{expected.serverMainClass}"`)
end
if clientMainClass ~= expected.clientMainClass then
	table.insert(problems, `{Kit.CLIENT_MAIN} is "{clientMainClass}", expected "{expected.clientMainClass}"`)
end
if streaming then
	table.insert(problems, "Workspace.StreamingEnabled is true, the project file sets it to false")
end
if not isServer then
	table.insert(problems, "RunService:IsServer() is false")
end

-- Facts nobody could look up in the documentation. Recorded, never judged. Each is one guarded call.
local playersOk, playerCount = pcall(function(): number
	return #game:GetService("Players"):GetPlayers()
end)
local jsonOk, json = pcall(function(): string
	return game:GetService("HttpService"):JSONEncode({ a = 1 })
end)

local ok = #problems == 0
local result = {
	check = "SMOKE-1",
	ok = ok,
	problems = problems,
	placeVersion = game.PlaceVersion,
	placeId = game.PlaceId,
	universeId = game.GameId,
	isServer = isServer,
	isClient = RunService:IsClient(),
	isStudio = RunService:IsStudio(),
	isRunning = RunService:IsRunning(),
	isRunMode = RunService:IsRunMode(),
	streaming = streaming,
	loaded = #loaded,
	loadedNames = loaded,
	failed = failed,
	hasServerMain = serverMainClass == "Script",
	hasClientMain = clientMainClass == "LocalScript",
	golden = golden,
	differences = differences,
	environment = {
		luau = _VERSION,
		playersService = playersOk,
		playerCount = if playersOk then playerCount else -1,
		jsonEncode = if jsonOk then json else "",
	},
}

if ok then
	print(`SMOKE-1 OK placeVersion={game.PlaceVersion} loaded={#loaded} failed=0 golden=same-as-lune`)
else
	print(`SMOKE-1 FAIL placeVersion={game.PlaceVersion} loaded={#loaded} failed={#failed} problems={#problems}`)
	for index, problem in problems do
		if index > 40 then
			print(`SMOKE-1 ... and {#problems - 40} more`)
			break
		end
		print("SMOKE-1 problem: " .. problem)
	end
end

return result
