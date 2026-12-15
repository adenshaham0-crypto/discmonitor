--!strict
--@timeout 60s
--@check smoke1
-- SMOKE-1: the game place loads its pure modules in real Roblox and they compute what Lune computes.
--
-- Runs as a Luau Execution task on the game place (default.project.json), sent by tools/cloud/task.sh.
-- A task is not a running game: no Script has run, there is no client, RunService:IsRunning() is false.
-- This script does not yield: no task.wait, no DataStore call, no WaitForChild.
--
-- What it does:
--   1. requires, inside pcall, every ModuleScript under the folders in Kit.SWEEP_FOLDERS and the two
--      modules in Kit.SWEEP_MODULES. These modules reach each other with relative string requires
--      ("./Sibling", "../Util/Rng"), so this is the first proof that those resolve in the engine.
--   2. runs Kit.probe against the loaded modules.
--   3. reports what kind of environment it ran in.
-- The pass rules are Kit.checkSmoke1 (tools/cloud/tasks/kit.luau), applied here and again on the build
-- machine. Returns one table: `ok` is the verdict, `problems` says why not.
-- Prints "SMOKE-1 OK ..." or "SMOKE-1 FAIL ...".

local args = { ... }
local injected: any = args[1]
if type(injected) ~= "table" or injected.kit == nil or type(injected.golden) ~= "table" then
	error("SMOKE-1 must be sent with tools/cloud/task.sh, which adds the kit and the expected values", 0)
end
local Kit: any = injected.kit
local expected: any = injected.golden.smoke1

local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

-- 1. The sweep -------------------------------------------------------------------------------------------

local missing: { string } = {}
local modules: { Instance } = {}
for _, folderName in Kit.SWEEP_FOLDERS do
	local folder = Kit.find(game, folderName)
	if folder == nil then
		table.insert(missing, folderName)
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
		table.insert(missing, moduleName)
	else
		table.insert(modules, module)
	end
end
table.sort(modules, function(a: Instance, b: Instance): boolean
	return a:GetFullName() < b:GetFullName()
end)

local loadedNames: { string } = {}
local failed: { string } = {}
for _, module in modules do
	local ok, err = pcall(require :: any, module)
	if ok then
		table.insert(loadedNames, module:GetFullName())
	else
		table.insert(failed, `{module:GetFullName()}: {tostring(err)}`)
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

local probeOk, probeResult = pcall(Kit.probe, req)

-- 3. The environment -------------------------------------------------------------------------------------

local function className(fullName: string): string
	local instance = Kit.find(game, fullName)
	return if instance then instance.ClassName else ""
end

-- Facts nobody could look up in the documentation. Recorded, never judged. Each is one guarded call.
local playersOk, playerCount = pcall(function(): number
	return #game:GetService("Players"):GetPlayers()
end)
local jsonOk, json = pcall(function(): string
	return game:GetService("HttpService"):JSONEncode({ a = 1 })
end)

local serverMainClass = className(Kit.SERVER_MAIN)
local clientMainClass = className(Kit.CLIENT_MAIN)
local problems: { string } = {}
local result = {
	check = "SMOKE-1",
	ok = false,
	problems = problems,
	placeVersion = game.PlaceVersion,
	placeId = game.PlaceId,
	universeId = game.GameId,
	isServer = RunService:IsServer(),
	isClient = RunService:IsClient(),
	isStudio = RunService:IsStudio(),
	isRunning = RunService:IsRunning(),
	isRunMode = RunService:IsRunMode(),
	streaming = Workspace.StreamingEnabled,
	loaded = #loadedNames,
	loadedNames = loadedNames,
	failed = failed,
	missing = missing,
	serverMainClass = serverMainClass,
	clientMainClass = clientMainClass,
	hasServerMain = serverMainClass == "Script",
	hasClientMain = clientMainClass == "LocalScript",
	golden = if probeOk then probeResult else nil,
	probeError = if probeOk then nil else tostring(probeResult),
	environment = {
		luau = _VERSION,
		playersService = playersOk,
		playerCount = if playersOk then playerCount else -1,
		jsonEncode = if jsonOk then json else "",
	},
}

Kit.checkSmoke1(expected, result, problems)
result.ok = Kit.verdict("SMOKE-1", `placeVersion={game.PlaceVersion} loaded={#loadedNames} failed={#failed}`, problems)
return result
