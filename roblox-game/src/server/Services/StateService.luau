--!strict
-- Replicated key/value store, one table per player: the only way gameplay state reaches the UI.
--
-- Values cross a RemoteEvent as-is, so they must be remote-serialisable: booleans, numbers, strings, Roblox
-- datatypes, and tables that are either pure arrays (no holes) or dictionaries with string keys, nested the same
-- way. Functions, metatables, mixed tables and non-replicated instances do not survive the trip.
-- Tables are stored by reference and never diffed: after changing one in place, call set() with it again.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Net = require(ReplicatedStorage.Shared.Net.Net)

export type State = { [string]: any }

-- A client asks once, plus a slow retry if its first try failed; the full snapshot is the largest payload we send.
local GET_STATE_LIMIT: Net.HandlerOptions = { rate = 1, burst = 5 }

local StateService = {}

local states: { [Player]: State } = {}
-- Keys written since the last flush. Every code path that creates a `states` entry also marks a key here, which is
-- what lets flush() find and drop state written for a player who has already left.
local dirty: { [Player]: { [string]: true } } = {}

local function markDirty(player: Player, key: string)
	local keys = dirty[player]
	if keys == nil then
		keys = {}
		dirty[player] = keys
	end
	keys[key] = true
end

local function flush()
	for player, keys in dirty do
		-- Cleared first so that a failure below cannot leave this entry to fail again on every frame.
		dirty[player] = nil

		local state = states[player]
		if player.Parent == nil then
			-- Written after PlayerRemoving ran (a service finishing a yield): nobody else will ever clean it up.
			states[player] = nil
			continue
		end

		local patch: State = {}
		local removedKeys: { string } = {}
		for key in keys do
			local value = if state then state[key] else nil
			if value == nil then
				table.insert(removedKeys, key)
			else
				patch[key] = value
			end
		end
		Net.fireClient(player, "StateSync", patch, removedKeys)
	end
end

-- Nothing to wire; present so Main can drive every service through the same init/start sequence.
function StateService.init() end

function StateService.start()
	Net.onServerInvoke("GetState", function(player: Player): State
		-- Keys still dirty are deliberately sent again by the next flush: the client lets a patch it has already
		-- applied win over this snapshot, which is only correct if nothing in the snapshot is left unsent.
		return states[player] or {}
	end, GET_STATE_LIMIT)

	Players.PlayerRemoving:Connect(function(player: Player)
		states[player] = nil
		dirty[player] = nil
	end)

	RunService.Heartbeat:Connect(flush)
end

-- `value` must be remote-serialisable (see the top of this file). nil removes the key.
function StateService.set(player: Player, key: string, value: any)
	local state = states[player]
	if state == nil then
		if value == nil then
			return
		end
		state = {}
		states[player] = state
	elseif state[key] == value and type(value) ~= "table" then
		-- Same primitive as before: nothing to send. A table may have been changed in place, so it always counts.
		return
	end
	state[key] = value
	markDirty(player, key)
end

-- A table cannot hold nil, so this cannot remove keys; use set(player, key, nil) for that.
function StateService.setMany(player: Player, patch: State)
	for key, value in patch do
		StateService.set(player, key, value)
	end
end

function StateService.get(player: Player, key: string): any
	local state = states[player]
	return if state then state[key] else nil
end

-- Drops every key for the player. If they are still in the game their client is told on the next flush.
function StateService.clear(player: Player)
	local state = states[player]
	if state == nil then
		return
	end
	states[player] = nil
	for key in state do
		markDirty(player, key)
	end
end

return StateService
