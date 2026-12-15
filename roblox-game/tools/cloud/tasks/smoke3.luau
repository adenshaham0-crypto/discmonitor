--!strict
--@timeout 90s
-- SMOKE-3: one DataStore round trip (set, get, remove, get) from real Roblox against the DEV experience.
-- Not part of the Stage 0 gate: the Yard Toy Contract moves it to chunk 6. It is ready so that it can run
-- the day saving is looked at.
--
-- NOT YET RUN AGAINST ROBLOX.
--
-- Runs as a Luau Execution task on any published version of the game place, sent by tools/cloud/task.sh.
-- It needs nothing from the place and nothing from the kit, so it can also be pasted into Studio.
--
-- THIS SCRIPT YIELDS. DataStore calls wait for Roblox's servers, and nobody has confirmed that a waiting
-- call is resumed inside a task (RunService:IsRunning() is false there). The guard is the task's own
-- timeout, set on the --@timeout line above: if a call never comes back, Roblox ends the task with
-- DEADLINE_EXCEEDED and the log shows the last "SMOKE-3 step" line that was reached. There is no
-- task.wait and no retry loop here.
--
-- What it touches: one key, written once and removed, in a store named ZZ_EngineSmoke that no game code
-- uses. The key name contains the time, so two runs never collide. The empty store stays behind in the
-- DEV experience; a removed key leaves a deleted version that Roblox clears on its own schedule.
-- Returns one table with `ok`, `problems` and one entry per step. Prints "SMOKE-3 OK ..." or
-- "SMOKE-3 FAIL ...".

local DataStoreService = game:GetService("DataStoreService")

local STORE_NAME = "ZZ_EngineSmoke"
local key = `smoke3_{game.PlaceVersion}_{os.time()}_{math.random(100000, 999999)}`
local value = { text = "glowyard", number = 12345.5, list = { 1, 2, 3 }, flag = true }

type Step = { name: string, ok: boolean, seconds: number, error: string? }
local steps: { Step } = {}
local problems: { string } = {}

local function same(a: any, b: any): boolean
	if type(a) ~= "table" or type(b) ~= "table" then
		return a == b
	end
	for k, v in a do
		if not same(v, b[k]) then
			return false
		end
	end
	for k in b do
		if a[k] == nil then
			return false
		end
	end
	return true
end

-- Runs one call inside pcall, times it, records it. Returns whether it worked and what it returned.
local function step(name: string, body: () -> any): (boolean, any)
	print(`SMOKE-3 step {name} ...`)
	local started = os.clock()
	local ok, result = pcall(body)
	local entry: Step = { name = name, ok = ok, seconds = os.clock() - started }
	if not ok then
		entry.error = tostring(result)
		table.insert(problems, `{name} threw: {tostring(result)}`)
	end
	table.insert(steps, entry)
	return ok, result
end

local storeOk, store = step("GetDataStore", function(): any
	return DataStoreService:GetDataStore(STORE_NAME)
end)

if storeOk then
	local setOk = step("SetAsync", function(): any
		return store:SetAsync(key, value)
	end)

	if setOk then
		local getOk, got = step("GetAsync", function(): any
			return (store:GetAsync(key))
		end)
		if getOk and not same(got, value) then
			table.insert(problems, "GetAsync did not return the value that was set")
		end
	end

	-- Always try to clean up, whatever happened above.
	local removeOk, removed = step("RemoveAsync", function(): any
		return (store:RemoveAsync(key))
	end)
	if removeOk and setOk and not same(removed, value) then
		table.insert(problems, "RemoveAsync did not return the value that was set")
	end

	local afterOk, after = step("GetAsync after remove", function(): any
		return (store:GetAsync(key))
	end)
	if afterOk and after ~= nil then
		table.insert(problems, "the key still has a value after RemoveAsync")
	end
end

local ok = #problems == 0
if ok then
	print(`SMOKE-3 OK placeVersion={game.PlaceVersion} store={STORE_NAME} steps={#steps}`)
else
	print(`SMOKE-3 FAIL placeVersion={game.PlaceVersion} problems={#problems}`)
	for _, problem in problems do
		print("SMOKE-3 problem: " .. problem)
	end
end

return {
	check = "SMOKE-3",
	ok = ok,
	problems = problems,
	placeVersion = game.PlaceVersion,
	store = STORE_NAME,
	key = key,
	steps = steps,
}
