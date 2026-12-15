--!strict
-- ProfileEnvelope: the value that is actually stored in the DataStore for one player, and the session lock
-- that stops two servers from writing the same profile.
--
-- Responsible for the envelope's shape, for creating a fresh one from the template, and for every lock
-- decision (may this server take it, does it still own it, release). DataService does the I/O and calls
-- these inside UpdateAsync, so each one is a plain function of its arguments: time comes in as `now`, the
-- server's identity as `jobId`.
--
-- acquire and release change the envelope they are given and return that same table. DataService depends on
-- it: `envelope.data` is the live profile the rest of the server holds a reference to.
--
-- Requires: none, deliberately. This file sits in ServerScriptService and Shared.Util in ReplicatedStorage. A
-- relative string require to src/shared resolves on disk (Lune, the type-checker) but not in the DataModel,
-- where the two trees share no parent folder, so it would pass every check here and fail in Roblox. The deep
-- copy that fresh() needs is therefore a private helper in this file (plain data only).

local ProfileEnvelope = {}

export type Lock = { jobId: string, time: number }
export type Envelope = {
	data: { [string]: any },
	lock: Lock?,
	schemaVersion: number,
	createdAt: number,
	updatedAt: number,
}

-- A lock older than this belongs to a server that crashed without releasing it.
ProfileEnvelope.LOCK_EXPIRY_SECONDS = 600

local function isFinite(value: any): boolean
	return type(value) == "number" and value == value and value ~= math.huge and value ~= -math.huge
end

local function deepCopy(value: any): any
	if type(value) ~= "table" then
		return value
	end
	local clone = table.clone(value)
	for key, item in clone do
		if type(item) == "table" then
			clone[key] = deepCopy(item)
		end
	end
	return clone
end

-- A new, unlocked envelope whose data is a deep copy of `template`.
function ProfileEnvelope.fresh(template: { [string]: any }, schemaVersion: number, now: number): Envelope
	return {
		data = deepCopy(template),
		lock = nil,
		schemaVersion = schemaVersion,
		createdAt = now,
		updatedAt = now,
	}
end

-- True if there is no envelope, no lock, the lock is ours, or the lock is older than LOCK_EXPIRY_SECONDS.
function ProfileEnvelope.canAcquire(envelope: Envelope?, jobId: string, now: number): boolean
	if envelope == nil then
		return true
	end
	local lock = envelope.lock
	if lock == nil or lock.jobId == jobId then
		return true
	end
	local age = now - lock.time
	-- A live server restamps its lock on every save, so a lock this old was left behind by a crash. A lock
	-- stamped further in the future than a lock can last was written by a broken clock; honouring it would
	-- shut the player out until that time arrives. NaN fails both comparisons and keeps the lock.
	return age > ProfileEnvelope.LOCK_EXPIRY_SECONDS or age < -ProfileEnvelope.LOCK_EXPIRY_SECONDS
end

-- Returns the envelope with our lock stamped at `now`. Also how a save refreshes the lock.
function ProfileEnvelope.acquire(envelope: Envelope, jobId: string, now: number): Envelope
	envelope.lock = { jobId = jobId, time = now }
	return envelope
end

-- True only while the stored lock names this server. No lock at all is not ours: another server may have
-- taken the profile over and released it again since we last wrote.
function ProfileEnvelope.ownedBy(envelope: Envelope?, jobId: string): boolean
	if envelope == nil then
		return false
	end
	local lock = envelope.lock
	return lock ~= nil and lock.jobId == jobId
end

-- Returns the envelope with the lock removed and updatedAt stamped.
function ProfileEnvelope.release(envelope: Envelope, now: number): Envelope
	envelope.lock = nil
	envelope.updatedAt = now
	return envelope
end

-- Structural check of whatever came back from the DataStore, before anything indexes into it.
function ProfileEnvelope.isValid(value: any): boolean
	if type(value) ~= "table" then
		return false
	end
	if type(value.data) ~= "table" then
		return false
	end
	local version = value.schemaVersion
	if not isFinite(version) or version < 0 or version % 1 ~= 0 then
		return false
	end
	if not isFinite(value.createdAt) or not isFinite(value.updatedAt) then
		return false
	end
	local lock = value.lock
	if lock ~= nil then
		if type(lock) ~= "table" or type(lock.jobId) ~= "string" or not isFinite(lock.time) then
			return false
		end
	end
	return true
end

return ProfileEnvelope
