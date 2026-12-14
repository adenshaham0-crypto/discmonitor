--!strict
-- Client mirror of StateService: the local player's replicated key/value state, plus change observers for the UI.
-- Read-only on this side; the server is the only writer.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Net = require(ReplicatedStorage.Shared.Net.Net)
local Signal = require(ReplicatedStorage.Shared.Util.Signal)

export type State = { [string]: any }

-- GetState answers nil when the server dropped or failed the call; keep asking, slowly enough to stay under its limit.
local SNAPSHOT_RETRY_SECONDS = 3

local StateController = {}

local state: State = {}
local observers: { [string]: Signal.Signal<...any> } = {}
local isReady = false
local readyWaiters: { thread } = {}
-- Keys touched by patches that were applied before the first snapshot; nil once that snapshot has been merged.
local patchedBeforeSnapshot: { [string]: true }? = {}

-- Merges the whole update before telling anyone, so an observer that reads other keys sees all of it.
local function apply(patch: State, removedKeys: { string })
	local previous: State = {}
	local changed: { string } = {}
	for key, value in patch do
		local old = state[key]
		-- A repeated primitive is not a change (the server re-sends keys around the snapshot). Tables always are.
		if old ~= value or type(value) == "table" then
			previous[key] = old
			state[key] = value
			table.insert(changed, key)
		end
	end
	for _, key in removedKeys do
		local old = state[key]
		if old ~= nil then
			previous[key] = old
			state[key] = nil
			table.insert(changed, key)
		end
	end

	for _, key in changed do
		local signal = observers[key]
		if signal then
			signal:fire(state[key], previous[key])
		end
	end
end

local function onStateSync(patch: State, removedKeys: { string })
	local touched = patchedBeforeSnapshot
	if touched then
		for key in patch do
			touched[key] = true
		end
		for _, key in removedKeys do
			touched[key] = true
		end
	end
	apply(patch, removedKeys)
end

local function onSnapshot(snapshot: State)
	-- The snapshot and the patches are not guaranteed to be handled in the order the server produced them. A key a
	-- patch has already written or removed must not be reverted by the snapshot: either that patch is newer, or
	-- the key was still dirty on the server when the snapshot was taken and is about to be sent again.
	local touched = patchedBeforeSnapshot
	patchedBeforeSnapshot = nil
	if touched then
		for key in touched do
			snapshot[key] = nil
		end
	end
	apply(snapshot, {})

	isReady = true
	for _, thread in readyWaiters do
		-- A waiter may have been cancelled meanwhile; resuming a dead thread would throw and strand the rest.
		if coroutine.status(thread) == "suspended" then
			task.spawn(thread)
		end
	end
	table.clear(readyWaiters)
end

local function fetchSnapshot()
	while true do
		local ok, result = pcall(Net.invokeServer, "GetState")
		if ok and type(result) == "table" then
			onSnapshot(result)
			return
		end
		warn(`[StateController] GetState failed ({tostring(result)}); retrying in {SNAPSHOT_RETRY_SECONDS}s`)
		task.wait(SNAPSHOT_RETRY_SECONDS)
	end
end

-- Nothing to wire; present so Main can drive every controller through the same init/start sequence.
function StateController.init() end

-- May yield briefly while the remotes replicate; the snapshot itself is fetched in the background.
function StateController.start()
	Net.onClientEvent("StateSync", onStateSync)
	task.spawn(fetchSnapshot)
end

-- Tables returned here are shared with every other reader: treat them as read-only.
function StateController.get(key: string): any
	return state[key]
end

-- Calls back with (new, old) on every change of `key`, and once right away with (value, nil) if it already has a
-- value. Each callback runs on its own thread, so one that errors or yields cannot hold up the others.
function StateController.observe(key: string, callback: (new: any, old: any) -> ()): () -> ()
	local signal: Signal.Signal<...any> = observers[key] or Signal.new()
	observers[key] = signal
	local connection = signal:connect(callback)

	local value = state[key]
	if value ~= nil then
		task.spawn(callback, value, nil)
	end

	return function()
		connection:disconnect()
	end
end

-- Yields until the first full snapshot has been merged. Before that, get() only knows keys patched so far.
function StateController.waitUntilReady()
	if isReady then
		return
	end
	table.insert(readyWaiters, coroutine.running())
	coroutine.yield()
end

return StateController
