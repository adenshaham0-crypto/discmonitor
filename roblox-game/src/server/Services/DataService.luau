--!strict
-- DataService: loads, saves and releases each player's profile, with a session lock so that only one
-- server writes a profile at a time.
--
-- Responsible for all DataStore I/O: UpdateAsync only, the lock refreshed on every save, retries with
-- exponential backoff inside the request budget, an autosave staggered across players, and releasing every
-- profile on BindToClose. The rules it applies live in Server.Logic (ProfileEnvelope, Migrations).
--
-- The table returned by loadAsync / get is the live profile: services mutate it in place and it is what the
-- next save writes. `profile.receipts` and `profile.passGrants` belong to MonetizationService.
-- The key is "p_" .. player.UserId.
--
-- What keeps data safe, in one place:
--   * A profile is created only when the store itself answers "this key has no value". A read that fails
--     never becomes a fresh profile; after the retries the player is kicked with a plain message instead.
--   * Every write first checks, inside the same UpdateAsync, that the stored lock is still this server's.
--     If it is not, nothing is written, this server forgets the profile and the player is kicked.
--   * Writes for one profile run one at a time, in order. A save asked for while another is out does not
--     share that one's result (it may have been read before the caller's change); it gets the next write.
--   * A stored value that is not a valid envelope is never overwritten: the player is kicked and the value
--     stays for a person to look at.
--
-- When DataStores cannot be used at all in Studio (no API access, or an unpublished place) an in-memory store
-- takes over, through the same code path, so the game still runs and the lock logic is still exercised. That
-- fallback is never taken on a live server.

local DataStoreService = game:GetService("DataStoreService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")

local Signal = require(ReplicatedStorage.Shared.Util.Signal)
local TableUtil = require(ReplicatedStorage.Shared.Util.TableUtil)
local Migrations = require(ServerScriptService.Server.Logic.Migrations)
local ProfileEnvelope = require(ServerScriptService.Server.Logic.ProfileEnvelope)

export type Profile = { [string]: any }
export type Config = {
	storeName: string,
	template: Profile, -- default profile data, deep-copied per player; must include receipts = {} and passGrants = {}
	migrations: { Migrations.Migration },
}

local KEY_PREFIX = "p_"

local AUTOSAVE_SECONDS = 120
local AUTOSAVE_TICK_SECONDS = 1
-- BindToClose gives 30 s. Stopping at 25 leaves room for a request that is already out to come back.
local CLOSE_BUDGET_SECONDS = 25

-- One operation is tried this many times, waiting 1, 2, 4, 8 s (plus jitter) in between.
local REQUEST_ATTEMPTS = 5
local BACKOFF_BASE_SECONDS = 1
local BACKOFF_MAX_SECONDS = 16
local BACKOFF_JITTER = 0.25
-- While the server is closing there is no time for long waits.
local CLOSING_WAIT_SECONDS = 1

-- Another server's live lock usually means the player has just left it and its final save is still out.
local LOCK_RETRIES = 6
local LOCK_RETRY_SECONDS = 5

local BUDGET_POLL_SECONDS = 0.5
-- If the budget still reads empty after this, the request is sent anyway and the engine queues it.
local BUDGET_WAIT_SECONDS = 10

-- A profile whose player left this long ago without releaseAsync being called is released here.
local ORPHAN_SECONDS = 15

-- Kick messages are shown to players as they are. Under 500 bytes each (longer ones are dropped by the engine).
local MESSAGE_UNAVAILABLE = "We could not load your progress because Roblox's data service is not responding right now. "
	.. "Nothing was changed and your progress is safe. Please try again in a few minutes."
local MESSAGE_LOCKED = "Your progress is still being saved by the server you just left. "
	.. "Please wait a moment and join again."
local MESSAGE_UNREADABLE = "We could not read your saved progress safely, so we left it untouched. "
	.. "Please try again later."
local MESSAGE_LOST = "Your progress was opened on another server, so this one stopped saving it. "
	.. "Please rejoin to keep playing."

-- What a transform hands to UpdateAsync: the value to store (nil cancels the write) and the user ids to tag
-- the key with.
type Transform = (stored: any) -> (any, { number }?)

-- One write for one profile. Callers that ask while it is still queued share it.
type Job = { release: boolean, waiters: { thread }, done: boolean, ok: boolean }

type Record = {
	player: Player,
	key: string,
	userIds: { number }?,
	envelope: ProfileEnvelope.Envelope, -- envelope.data is the live profile
	queued: Job?,
	pumping: boolean,
	releasing: boolean,
	lost: boolean, -- another server holds the lock; nothing more is written from here
	nextAutosaveAt: number,
	goneSince: number?,
}

type Pending = { cancelled: boolean, waiters: { thread }, done: boolean, result: Profile? }

local DataService = {}

-- fire(player, data) once a profile has been loaded and locked.
DataService.onLoaded = Signal.new() :: Signal.Signal<Player, Profile>
-- fire(player, data) just before the final save, while the data can still be changed.
DataService.onReleasing = Signal.new() :: Signal.Signal<Player, Profile>

local config: Config? = nil
local started = false
local isStudio = false
local jobId = ""

local dataStore: DataStore? = nil
local mock = false
local mockStore: { [string]: any } = {}
-- Becomes true with the first request that reaches the real store. Before that, in Studio, a failure means
-- "DataStores are unavailable here", and since nothing has been read nothing real can be overwritten.
local reachedStore = false

local records: { [Player]: Record } = {}
local loading: { [Player]: Pending } = {}
-- The load and the release under way for a key. A player who rejoins the server they have just left is a new
-- Player with the same key, and two operations on one key must not overlap: they could land in either order.
local loadingKeys: { [string]: Pending } = {}
local releasingKeys: { [string]: Job } = {}

local closing = false
local closeDeadline = math.huge
-- Loads and releases under way. BindToClose waits for this to reach 0.
local busy = 0
local idleWaiters: { thread } = {}
local staggerIndex = 0

local function resume(thread: thread)
	-- A waiter that was cancelled from outside is dead, and resuming it would throw here.
	if coroutine.status(thread) == "suspended" then
		task.spawn(thread)
	end
end

local function settleBusy(change: number)
	busy += change
	if busy <= 0 and #idleWaiters > 0 then
		local waiting = idleWaiters
		idleWaiters = {}
		for _, thread in waiting do
			resume(thread)
		end
	end
end

local function kick(player: Player, message: string)
	if player.Parent == nil then
		return
	end
	local ok, problem = pcall(function()
		player:Kick(message)
	end)
	if not ok then
		warn(`[DataService] could not kick user {player.UserId}: {tostring(problem)}`)
	end
end

local function useMock(reason: any)
	mock = true
	warn(
		`[DataService] DataStores are unavailable in Studio ({tostring(reason)}). `
			.. "Using an in-memory store: the game runs, and nothing is saved when it stops."
	)
end

-- Requests ----------------------------------------------------------------------------------------

local function hasBudget(): boolean
	-- UpdateAsync spends one read and one write.
	local ok, enough = pcall(function(): boolean
		return DataStoreService:GetRequestBudgetForRequestType(Enum.DataStoreRequestType.StandardRead) >= 1
			and DataStoreService:GetRequestBudgetForRequestType(Enum.DataStoreRequestType.StandardWrite) >= 1
	end)
	return not ok or enough
end

local function waitForBudget()
	local waited = 0
	while not hasBudget() do
		if waited >= (if closing then CLOSING_WAIT_SECONDS else BUDGET_WAIT_SECONDS) then
			break
		end
		waited += task.wait(BUDGET_POLL_SECONDS)
	end
end

-- Waits before a retry. False when the server is closing and there is no time left to wait.
local function pause(seconds: number): boolean
	local length = seconds
	if closing then
		length = math.min(length, CLOSING_WAIT_SECONDS)
		if os.clock() + length >= closeDeadline then
			return false
		end
	end
	task.wait(length)
	return true
end

local function mockUpdate(key: string, transform: Transform)
	-- Copies in and out stand in for serialisation, so the game cannot come to rely on sharing a table
	-- with the store.
	local value = transform(TableUtil.deepCopy(mockStore[key]))
	if value ~= nil then
		mockStore[key] = TableUtil.deepCopy(value)
	end
end

local function attempt(key: string, transform: Transform): (boolean, string?)
	if mock then
		local ok, problem = pcall(mockUpdate, key, transform)
		return ok, if ok then nil else tostring(problem)
	end

	local store = dataStore
	if store == nil then
		local current = config :: Config
		local ok, result = pcall(function(): DataStore
			return DataStoreService:GetDataStore(current.storeName)
		end)
		if not ok then
			return false, tostring(result)
		end
		store = result
		dataStore = store
	end

	waitForBudget()
	local target = store :: DataStore
	local ok, problem = pcall(function()
		target:UpdateAsync(key, function(stored: any, _info: DataStoreKeyInfo): (any, { number }?, {}?)
			local value, userIds = transform(stored)
			return value, userIds, nil
		end)
	end)
	if ok then
		reachedStore = true
		return true, nil
	end
	return false, tostring(problem)
end

-- One UpdateAsync with retries. True when a request went through: `transform` ran against the stored value
-- and what it returned was written (or, if it returned nil, nothing was). False when no attempt was
-- confirmed; the last one may still have been applied, which is why every transform re-reads the lock.
local function request(key: string, transform: Transform): boolean
	for try = 1, REQUEST_ATTEMPTS do
		local ok, problem = attempt(key, transform)
		if not ok and isStudio and not mock and not reachedStore then
			useMock(problem)
			ok, problem = attempt(key, transform)
		end
		if ok then
			return true
		end
		warn(`[DataService] request for {key} failed (try {try} of {REQUEST_ATTEMPTS}): {tostring(problem)}`)
		if try == REQUEST_ATTEMPTS then
			break
		end
		local delay = math.min(BACKOFF_MAX_SECONDS, BACKOFF_BASE_SECONDS * 2 ^ (try - 1))
		-- Jitter, so that servers hit by the same outage do not all retry in the same instant.
		delay *= 1 + BACKOFF_JITTER * math.random()
		if not pause(delay) then
			break
		end
	end
	return false
end

-- Writes -------------------------------------------------------------------------------------------

local function forget(record: Record)
	if records[record.player] == record then
		records[record.player] = nil
	end
end

-- Saves the record's envelope, refreshing the lock or, for a release, removing it.
local function write(record: Record, release: boolean): boolean
	local outcome = "failed"
	local function transform(stored: any): (any, { number }?)
		outcome = "failed"
		-- No valid envelope, no lock, or somebody else's lock: this server is no longer the writer.
		if not ProfileEnvelope.isValid(stored) or not ProfileEnvelope.ownedBy(stored, jobId) then
			outcome = "lost"
			return nil
		end
		local now = os.time()
		local envelope = record.envelope
		if release then
			ProfileEnvelope.release(envelope, now)
		else
			ProfileEnvelope.acquire(envelope, jobId, now)
			envelope.updatedAt = now
		end
		outcome = "saved"
		return envelope, record.userIds
	end

	if not request(record.key, transform) then
		warn(`[DataService] {record.key} was not saved: the data store could not be reached`)
		return false
	end
	if outcome == "saved" then
		record.nextAutosaveAt = os.clock() + AUTOSAVE_SECONDS
		return true
	end
	if outcome == "lost" then
		record.lost = true
		forget(record)
		if release then
			-- Either an earlier try of this release did land, or another server took the profile over. In
			-- both cases the store is no longer ours to write and the player is already leaving.
			warn(`[DataService] {record.key} no longer carried this server's lock at release; nothing was written`)
		else
			warn(`[DataService] {record.key} is locked by another server; this server stops saving it`)
			kick(record.player, MESSAGE_LOST)
		end
	end
	return false
end

local function finish(job: Job, ok: boolean)
	job.ok = ok
	job.done = true
	for _, thread in job.waiters do
		resume(thread)
	end
end

local function await(job: Job): boolean
	if not job.done then
		table.insert(job.waiters, coroutine.running())
		while not job.done do
			coroutine.yield()
		end
	end
	return job.ok
end

-- Runs the record's queued writes one after another, on a thread of its own: whoever asked for a save may
-- be cancelled while waiting, and that must not leave a write half-owned.
local function pump(record: Record)
	while true do
		local job = record.queued
		if job == nil then
			break
		end
		record.queued = nil

		local ok = false
		if not record.lost then
			local ran, result = pcall(write, record, job.release)
			if ran then
				ok = result
			else
				warn(`[DataService] saving {record.key} raised an error: {tostring(result)}`)
			end
		end

		if job.release then
			if releasingKeys[record.key] == job then
				releasingKeys[record.key] = nil
			end
			finish(job, ok)
			-- Nothing may be written after the lock has been given back.
			local late = record.queued
			record.queued = nil
			if late ~= nil then
				finish(late, false)
			end
			settleBusy(-1)
			break
		end
		finish(job, ok)
	end
	record.pumping = false
end

-- Adds a write for the record, or joins the one that has not started yet.
local function enqueue(record: Record, release: boolean): Job
	local queued = record.queued
	local job: Job = if queued ~= nil then queued else { release = false, waiters = {}, done = false, ok = false }
	record.queued = job
	if release and not job.release then
		job.release = true
		releasingKeys[record.key] = job
		settleBusy(1)
	end
	if not record.pumping then
		record.pumping = true
		task.spawn(pump, record)
	end
	return job
end

-- Loading ------------------------------------------------------------------------------------------

local function keyOf(player: Player): string
	return KEY_PREFIX .. tostring(player.UserId)
end

-- Takes the session lock for `key`. Returns "acquired" with the envelope, or why not: "failed" (no request
-- got through), "locked" (another server holds it), "corrupt" (the stored value is not an envelope) or
-- "migration" (a schema upgrade threw). Nothing is written in any of the refusing cases.
local function acquire(
	current: Config,
	key: string,
	userIds: { number }?,
	player: Player,
	pending: Pending
): (string, ProfileEnvelope.Envelope?, string?)
	local outcome = "failed"
	local acquired: ProfileEnvelope.Envelope? = nil
	local detail: string? = nil

	local function transform(stored: any): (any, { number }?)
		outcome, acquired, detail = "failed", nil, nil
		local now = os.time()
		local envelope: ProfileEnvelope.Envelope
		if stored == nil then
			-- The store answered, and there is nothing under this key: a first visit.
			envelope = ProfileEnvelope.fresh(current.template, #current.migrations, now)
		elseif not ProfileEnvelope.isValid(stored) then
			outcome = "corrupt"
			return nil
		elseif not ProfileEnvelope.canAcquire(stored, jobId, now) then
			outcome = "locked"
			return nil
		else
			local existing = stored :: ProfileEnvelope.Envelope
			local ok, data, version =
				pcall(Migrations.apply, existing.data, existing.schemaVersion, current.migrations, current.template)
			if not ok then
				outcome = "migration"
				detail = tostring(data)
				return nil
			end
			existing.data = data
			existing.schemaVersion = version
			envelope = existing
		end
		ProfileEnvelope.acquire(envelope, jobId, now)
		outcome = "acquired"
		acquired = envelope
		return envelope, userIds
	end

	local lockTries = 0
	while true do
		if not request(key, transform) then
			return "failed", nil, nil
		end
		if outcome ~= "locked" then
			break
		end
		lockTries += 1
		if lockTries > LOCK_RETRIES or pending.cancelled or closing or player.Parent == nil then
			break
		end
		if not pause(LOCK_RETRY_SECONDS) then
			break
		end
	end
	return outcome, acquired, detail
end

local function awaitPending(pending: Pending)
	if not pending.done then
		table.insert(pending.waiters, coroutine.running())
		while not pending.done do
			coroutine.yield()
		end
	end
end

-- Yields until nothing else on this server is using `key`, then claims it for `pending`.
local function claimKey(key: string, pending: Pending)
	while true do
		local stale: Record? = nil
		for _, record in records do
			if record.key == key then
				stale = record
				break
			end
		end
		local release = releasingKeys[key]
		local otherLoad = loadingKeys[key]
		if stale ~= nil then
			-- The same user's earlier visit is still loaded here. Its final save has to land before this
			-- read, or this visit would start from older data and then find its lock removed.
			if stale.releasing then
				-- Its release is being prepared and is not queued yet; there is nothing to wait on so far.
				task.wait()
			else
				DataService.releaseAsync(stale.player)
			end
		elseif release ~= nil then
			await(release)
		elseif otherLoad ~= nil then
			awaitPending(otherLoad)
		else
			break
		end
	end
	loadingKeys[key] = pending
end

local function load(current: Config, player: Player, key: string, pending: Pending): Profile?
	-- Studio test players have negative ids, which a key cannot be tagged with.
	local userIds = if player.UserId > 0 then { player.UserId } else nil

	claimKey(key, pending)

	local outcome, envelope, detail = acquire(current, key, userIds, player, pending)

	if outcome == "acquired" and envelope ~= nil then
		staggerIndex += 1
		-- Spread first saves over the second half of the interval (golden-ratio steps never bunch up), so
		-- players who joined together are not saved together.
		local phase = (staggerIndex * 0.6180339887) % 1
		local record: Record = {
			player = player,
			key = key,
			userIds = userIds,
			envelope = envelope,
			queued = nil,
			pumping = false,
			releasing = false,
			lost = false,
			nextAutosaveAt = os.clock() + AUTOSAVE_SECONDS * (0.5 + 0.5 * phase),
			goneSince = nil,
		}
		if pending.cancelled or closing or player.Parent == nil then
			-- The player left, or the server began to close, while the request was out. The lock is ours
			-- now, so it has to be given back or the profile stays shut for LOCK_EXPIRY_SECONDS.
			record.releasing = true
			await(enqueue(record, true))
			return nil
		end
		records[player] = record
		DataService.onLoaded:fire(player, envelope.data)
		return envelope.data
	end

	if outcome == "locked" then
		warn(`[DataService] {key} is locked by another server; the player was asked to rejoin`)
		kick(player, MESSAGE_LOCKED)
	elseif outcome == "corrupt" then
		warn(`[DataService] {key} holds a value that is not a profile envelope. It was NOT overwritten.`)
		kick(player, MESSAGE_UNREADABLE)
	elseif outcome == "migration" then
		warn(`[DataService] migrating {key} failed, nothing was written: {tostring(detail)}`)
		kick(player, MESSAGE_UNREADABLE)
	else
		warn(`[DataService] {key} could not be loaded: the data store could not be reached`)
		kick(player, MESSAGE_UNAVAILABLE)
	end
	return nil
end

-- Autosave and shutdown ----------------------------------------------------------------------------

local function autosaveLoop()
	while not closing do
		task.wait(AUTOSAVE_TICK_SECONDS)
		if closing then
			break
		end
		local now = os.clock()
		local due: Record? = nil
		local orphans: { Player } = {}
		for player, record in records do
			if record.releasing then
				continue
			end
			if player.Parent == nil then
				-- releaseAsync should have come with PlayerRemoving. If the leave sequence broke, the lock
				-- would otherwise be held until it expires.
				local since = record.goneSince or now
				record.goneSince = since
				if now - since >= ORPHAN_SECONDS then
					table.insert(orphans, player)
				end
			elseif now >= record.nextAutosaveAt and (due == nil or record.nextAutosaveAt < due.nextAutosaveAt) then
				due = record
			end
		end
		-- At most one autosave starts per tick, which keeps saves apart even if their times have drifted
		-- together.
		if due ~= nil then
			due.nextAutosaveAt = now + AUTOSAVE_SECONDS
			enqueue(due, false)
		end
		for _, player in orphans do
			warn(`[DataService] user {player.UserId} left without a release; releasing the profile now`)
			task.spawn(DataService.releaseAsync, player)
		end
	end
end

local function onClose()
	closing = true
	closeDeadline = os.clock() + CLOSE_BUDGET_SECONDS

	local players: { Player } = {}
	for player in records do
		table.insert(players, player)
	end
	for _, player in players do
		task.spawn(DataService.releaseAsync, player)
	end

	if busy > 0 then
		local thread = coroutine.running()
		local timedOut = false
		table.insert(idleWaiters, thread)
		local timer = task.delay(CLOSE_BUDGET_SECONDS, function()
			timedOut = true
			local index = table.find(idleWaiters, thread)
			if index ~= nil then
				table.remove(idleWaiters, index)
			end
			task.spawn(thread)
		end)
		coroutine.yield()
		-- Woken by the timer, it is the timer's own thread that is running us: cancelling it would throw.
		if not timedOut then
			task.cancel(timer)
		end
	end
	if busy > 0 then
		warn(`[DataService] the server is closing with {busy} profile operation(s) unfinished`)
	end
end

-- Public -------------------------------------------------------------------------------------------

function DataService.init(newConfig: Config)
	assert(config == nil, "DataService.init was called twice")
	assert(
		type(newConfig.template.receipts) == "table" and type(newConfig.template.passGrants) == "table",
		"DataService: the template must include receipts = {} and passGrants = {}"
	)
	-- Copies, so a later change to the caller's tables cannot change what a new player starts with.
	local current: Config = {
		storeName = newConfig.storeName,
		template = TableUtil.deepCopy(newConfig.template),
		migrations = table.clone(newConfig.migrations),
	}
	config = current
	isStudio = RunService:IsStudio()
	-- JobId is empty in Studio. One fixed name there means a Studio session that crashed does not lock the
	-- next one out of its own test data.
	jobId = if game.JobId ~= "" then game.JobId else "studio"

	local ok, result = pcall(function(): DataStore
		return DataStoreService:GetDataStore(current.storeName)
	end)
	if ok then
		dataStore = result
	elseif isStudio then
		useMock(result)
	else
		-- Tried again with every request; until one works, players are turned away rather than given a
		-- profile that could not be saved.
		warn(`[DataService] GetDataStore failed: {tostring(result)}`)
	end
end

-- Autosave loop and BindToClose. Does not hook PlayerAdded: YardService drives the join sequence.
function DataService.start()
	assert(config ~= nil, "DataService.init must run before DataService.start")
	if started then
		return
	end
	started = true
	task.spawn(autosaveLoop)
	game:BindToClose(onClose)
end

-- Yields. Session-locked acquire with retries. On failure the player is kicked with a friendly message and
-- nil is returned. nil without a kick when the player left, or the server began closing, in the meantime.
function DataService.loadAsync(player: Player): Profile?
	local current = config
	assert(current ~= nil, "DataService.init must run before DataService.loadAsync")

	local record = records[player]
	if record ~= nil then
		return record.envelope.data
	end
	local existing = loading[player]
	if existing ~= nil then
		-- A second caller shares the first one's answer instead of racing it for the lock.
		awaitPending(existing)
		return existing.result
	end
	if closing or player.Parent == nil then
		return nil
	end

	local key = keyOf(player)
	local pending: Pending = { cancelled = false, waiters = {}, done = false, result = nil }
	loading[player] = pending
	settleBusy(1)
	local ok, result = pcall(load, current, player, key, pending)
	loading[player] = nil
	if loadingKeys[key] == pending then
		loadingKeys[key] = nil
	end
	if ok then
		pending.result = result
	else
		warn(`[DataService] loading user {player.UserId} raised an error: {tostring(result)}`)
		kick(player, MESSAGE_UNAVAILABLE)
	end
	pending.done = true
	for _, thread in pending.waiters do
		resume(thread)
	end
	settleBusy(-1)
	return pending.result
end

-- The live, mutable profile data. nil until loaded and after release. Never yields.
function DataService.get(player: Player): Profile?
	local record = records[player]
	return if record ~= nil then record.envelope.data else nil
end

-- Yields. True only when the write was confirmed, and that write was read from the profile after this call
-- was made. A save that finds the lock owned by another server kicks the player and does not write.
function DataService.saveAsync(player: Player): boolean
	local record = records[player]
	if record == nil or record.releasing or record.lost then
		return false
	end
	return await(enqueue(record, false))
end

-- Yields. Final save and unlock; call from PlayerRemoving. Safe to call for a player who never finished
-- loading (the load then hands its lock back) and safe to call twice (the second call waits for the first).
function DataService.releaseAsync(player: Player)
	local record = records[player]
	if record == nil then
		local pending = loading[player]
		if pending ~= nil then
			pending.cancelled = true
			return
		end
		local job = releasingKeys[keyOf(player)]
		if job ~= nil then
			await(job)
		end
		return
	end
	if record.releasing then
		-- Called again from inside an onReleasing handler: the release it is part of has not been queued yet.
		return
	end
	record.releasing = true
	-- Handlers run before the write is queued, so what they change is in the final save (as long as they
	-- do not yield first).
	DataService.onReleasing:fire(player, record.envelope.data)
	forget(record)
	await(enqueue(record, true))
end

-- True when the in-memory store is in use because DataStores are unavailable.
function DataService.isMock(): boolean
	return mock
end

return DataService
