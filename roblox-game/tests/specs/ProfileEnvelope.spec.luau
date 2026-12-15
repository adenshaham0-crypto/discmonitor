--!strict
local ProfileEnvelope = require("../../src/server/Logic/ProfileEnvelope")
local TestKit = require("../lib/TestKit")

local EXPIRY = ProfileEnvelope.LOCK_EXPIRY_SECONDS
local NOW = 1_800_000_000

local function locked(jobId: string, time: number): ProfileEnvelope.Envelope
	return {
		data = { coins = 5 },
		lock = { jobId = jobId, time = time },
		schemaVersion = 2,
		createdAt = 100,
		updatedAt = 200,
	}
end

return function(t: TestKit.TestKit)
	t.describe("ProfileEnvelope", function()
		t.it("keeps the lock expiry the contract names", function()
			t.expect(EXPIRY).toBe(600)
		end)

		t.describe("fresh", function()
			t.it("builds an unlocked envelope stamped with the version and the time", function()
				local envelope = ProfileEnvelope.fresh({ coins = 0 }, 3, NOW)
				t.expect(envelope).toEqual({
					data = { coins = 0 },
					schemaVersion = 3,
					createdAt = NOW,
					updatedAt = NOW,
				})
				t.expect(envelope.lock).toBeNil()
				t.expect(ProfileEnvelope.isValid(envelope)).toBe(true)
			end)

			t.it("deep-copies the template so two players never share a table", function()
				local template = { receipts = {}, nested = { list = { 1, 2 }, deep = { flag = true } } }
				local first = ProfileEnvelope.fresh(template, 0, NOW)
				local second = ProfileEnvelope.fresh(template, 0, NOW)

				t.expect(first.data == template).toBe(false)
				t.expect(first.data.receipts == template.receipts).toBe(false)
				t.expect(first.data.nested.deep == template.nested.deep).toBe(false)
				t.expect(first.data.receipts == second.data.receipts).toBe(false)

				table.insert(first.data.receipts, "purchase-1")
				first.data.nested.deep.flag = false
				table.insert(first.data.nested.list, 3)
				t.expect(template).toEqual({ receipts = {}, nested = { list = { 1, 2 }, deep = { flag = true } } })
				t.expect(second.data).toEqual({ receipts = {}, nested = { list = { 1, 2 }, deep = { flag = true } } })
			end)

			t.it("accepts a frozen template and returns mutable data", function()
				local template = table.freeze({ stats = table.freeze({ level = 1 }) })
				local envelope = ProfileEnvelope.fresh(template :: any, 0, NOW)
				envelope.data.stats.level = 2
				envelope.data.added = true
				t.expect(envelope.data).toEqual({ stats = { level = 2 }, added = true })
				t.expect(template.stats.level).toBe(1)
			end)

			t.it("keeps false and zero defaults", function()
				local envelope = ProfileEnvelope.fresh({ game = false, firstJoinAt = 0 }, 0, NOW)
				t.expect(envelope.data.game).toBe(false)
				t.expect(envelope.data.firstJoinAt).toBe(0)
			end)
		end)

		t.describe("canAcquire", function()
			t.it("allows a key that has never been written", function()
				t.expect(ProfileEnvelope.canAcquire(nil, "job-a", NOW)).toBe(true)
			end)

			t.it("allows an envelope with no lock", function()
				local envelope = ProfileEnvelope.fresh({}, 0, NOW - 50)
				t.expect(ProfileEnvelope.canAcquire(envelope, "job-a", NOW)).toBe(true)
			end)

			t.it("allows our own lock, however old or new", function()
				t.expect(ProfileEnvelope.canAcquire(locked("job-a", NOW), "job-a", NOW)).toBe(true)
				t.expect(ProfileEnvelope.canAcquire(locked("job-a", NOW - 5), "job-a", NOW)).toBe(true)
				t.expect(ProfileEnvelope.canAcquire(locked("job-a", NOW - 10 * EXPIRY), "job-a", NOW)).toBe(true)
			end)

			t.it("refuses another server's live lock", function()
				t.expect(ProfileEnvelope.canAcquire(locked("job-b", NOW), "job-a", NOW)).toBe(false)
				t.expect(ProfileEnvelope.canAcquire(locked("job-b", NOW - 1), "job-a", NOW)).toBe(false)
				t.expect(ProfileEnvelope.canAcquire(locked("job-b", NOW - 120), "job-a", NOW)).toBe(false)
			end)

			t.it("holds a lock up to and including the expiry, and frees it one second later", function()
				t.expect(ProfileEnvelope.canAcquire(locked("job-b", NOW - (EXPIRY - 1)), "job-a", NOW)).toBe(false)
				t.expect(ProfileEnvelope.canAcquire(locked("job-b", NOW - EXPIRY), "job-a", NOW)).toBe(false)
				t.expect(ProfileEnvelope.canAcquire(locked("job-b", NOW - (EXPIRY + 1)), "job-a", NOW)).toBe(true)
				t.expect(ProfileEnvelope.canAcquire(locked("job-b", NOW - 100 * EXPIRY), "job-a", NOW)).toBe(true)
			end)

			t.it("respects a lock stamped slightly ahead of our clock", function()
				t.expect(ProfileEnvelope.canAcquire(locked("job-b", NOW + 3), "job-a", NOW)).toBe(false)
				t.expect(ProfileEnvelope.canAcquire(locked("job-b", NOW + EXPIRY), "job-a", NOW)).toBe(false)
			end)

			t.it("does not let a lock from the far future shut a player out", function()
				t.expect(ProfileEnvelope.canAcquire(locked("job-b", NOW + EXPIRY + 1), "job-a", NOW)).toBe(true)
				t.expect(ProfileEnvelope.canAcquire(locked("job-b", NOW * 10), "job-a", NOW)).toBe(true)
			end)

			t.it("treats an empty job id like any other", function()
				-- Studio reports an empty JobId; two Studio sessions must still not be mistaken for each other
				-- by accident of a nil comparison.
				t.expect(ProfileEnvelope.canAcquire(locked("", NOW), "", NOW)).toBe(true)
				t.expect(ProfileEnvelope.canAcquire(locked("", NOW), "job-a", NOW)).toBe(false)
				t.expect(ProfileEnvelope.canAcquire(locked("job-b", NOW), "", NOW)).toBe(false)
			end)
		end)

		t.describe("acquire", function()
			t.it("stamps our lock and returns the same envelope", function()
				local envelope = ProfileEnvelope.fresh({ coins = 1 }, 0, 100)
				local data = envelope.data
				local result = ProfileEnvelope.acquire(envelope, "job-a", NOW)
				t.expect(result == envelope).toBe(true)
				t.expect(result.data == data).toBe(true)
				t.expect(result.lock).toEqual({ jobId = "job-a", time = NOW })
				t.expect(ProfileEnvelope.ownedBy(result, "job-a")).toBe(true)
				t.expect(ProfileEnvelope.isValid(result)).toBe(true)
			end)

			t.it("leaves the data and the timestamps alone", function()
				local envelope = locked("job-b", 5)
				ProfileEnvelope.acquire(envelope, "job-a", NOW)
				t.expect(envelope.data).toEqual({ coins = 5 })
				t.expect(envelope.schemaVersion).toBe(2)
				t.expect(envelope.createdAt).toBe(100)
				t.expect(envelope.updatedAt).toBe(200)
			end)

			t.it("refreshes the time of a lock we already hold", function()
				local envelope = locked("job-a", NOW - 120)
				ProfileEnvelope.acquire(envelope, "job-a", NOW)
				t.expect(envelope.lock).toEqual({ jobId = "job-a", time = NOW })
				-- Refreshed, so another server keeps waiting for a full expiry from now.
				t.expect(ProfileEnvelope.canAcquire(envelope, "job-b", NOW + EXPIRY)).toBe(false)
				t.expect(ProfileEnvelope.canAcquire(envelope, "job-b", NOW + EXPIRY + 1)).toBe(true)
			end)

			t.it("uses a new lock table each time, so a stored copy is not changed by a later stamp", function()
				local envelope = ProfileEnvelope.fresh({}, 0, 100)
				ProfileEnvelope.acquire(envelope, "job-a", 100)
				local firstLock = envelope.lock
				ProfileEnvelope.acquire(envelope, "job-a", 200)
				t.expect(envelope.lock == firstLock).toBe(false)
				t.expect(firstLock).toEqual({ jobId = "job-a", time = 100 })
			end)
		end)

		t.describe("ownedBy", function()
			t.it("is false for a missing envelope and for an unlocked one", function()
				t.expect(ProfileEnvelope.ownedBy(nil, "job-a")).toBe(false)
				t.expect(ProfileEnvelope.ownedBy(ProfileEnvelope.fresh({}, 0, NOW), "job-a")).toBe(false)
			end)

			t.it("is true only for the server named in the lock", function()
				local envelope = locked("job-a", NOW)
				t.expect(ProfileEnvelope.ownedBy(envelope, "job-a")).toBe(true)
				t.expect(ProfileEnvelope.ownedBy(envelope, "job-b")).toBe(false)
				t.expect(ProfileEnvelope.ownedBy(envelope, "")).toBe(false)
			end)

			t.it("does not expire: an old lock of ours is still ours until someone takes it", function()
				t.expect(ProfileEnvelope.ownedBy(locked("job-a", NOW - 10 * EXPIRY), "job-a")).toBe(true)
			end)
		end)

		t.describe("release", function()
			t.it("removes the lock, stamps updatedAt and returns the same envelope", function()
				local envelope = locked("job-a", 150)
				local result = ProfileEnvelope.release(envelope, NOW)
				t.expect(result == envelope).toBe(true)
				t.expect(result.lock).toBeNil()
				t.expect(result.updatedAt).toBe(NOW)
				t.expect(result.createdAt).toBe(100)
				t.expect(result.data).toEqual({ coins = 5 })
				t.expect(ProfileEnvelope.isValid(result)).toBe(true)
			end)

			t.it("lets any server acquire straight away", function()
				local envelope = ProfileEnvelope.release(locked("job-a", NOW), NOW)
				t.expect(ProfileEnvelope.ownedBy(envelope, "job-a")).toBe(false)
				t.expect(ProfileEnvelope.canAcquire(envelope, "job-b", NOW)).toBe(true)
			end)

			t.it("is harmless on an envelope that has no lock", function()
				local envelope = ProfileEnvelope.fresh({}, 0, 100)
				ProfileEnvelope.release(envelope, NOW)
				t.expect(envelope.lock).toBeNil()
				t.expect(envelope.updatedAt).toBe(NOW)
			end)
		end)

		t.describe("the lock hand-over between two servers", function()
			t.it("goes A acquires, B waits, A releases, B acquires, A no longer owns", function()
				local envelope = ProfileEnvelope.fresh({}, 0, NOW)
				t.expect(ProfileEnvelope.canAcquire(envelope, "A", NOW)).toBe(true)
				ProfileEnvelope.acquire(envelope, "A", NOW)

				t.expect(ProfileEnvelope.canAcquire(envelope, "B", NOW + 10)).toBe(false)
				ProfileEnvelope.release(envelope, NOW + 20)

				t.expect(ProfileEnvelope.canAcquire(envelope, "B", NOW + 21)).toBe(true)
				ProfileEnvelope.acquire(envelope, "B", NOW + 21)
				t.expect(ProfileEnvelope.ownedBy(envelope, "A")).toBe(false)
				t.expect(ProfileEnvelope.ownedBy(envelope, "B")).toBe(true)
			end)

			t.it("lets B take over a crashed A, after which A's late save finds it no longer owns the key", function()
				local envelope = ProfileEnvelope.acquire(ProfileEnvelope.fresh({}, 0, NOW), "A", NOW)
				t.expect(ProfileEnvelope.canAcquire(envelope, "B", NOW + EXPIRY + 1)).toBe(true)
				ProfileEnvelope.acquire(envelope, "B", NOW + EXPIRY + 1)
				t.expect(ProfileEnvelope.ownedBy(envelope, "A")).toBe(false)
			end)
		end)

		t.describe("isValid", function()
			local function valid(): { [string]: any }
				return { data = {}, schemaVersion = 0, createdAt = 1, updatedAt = 2 }
			end

			t.it("accepts what this module produces", function()
				t.expect(ProfileEnvelope.isValid(valid())).toBe(true)
				t.expect(ProfileEnvelope.isValid(ProfileEnvelope.fresh({ a = 1 }, 7, NOW))).toBe(true)
				t.expect(ProfileEnvelope.isValid(locked("job-a", NOW))).toBe(true)
			end)

			t.it("accepts unknown extra fields, which a newer server may have added", function()
				local value = valid()
				value.somethingNew = { 1, 2, 3 }
				t.expect(ProfileEnvelope.isValid(value)).toBe(true)
			end)

			t.it("rejects anything that is not a table", function()
				t.expect(ProfileEnvelope.isValid(nil)).toBe(false)
				t.expect(ProfileEnvelope.isValid(5)).toBe(false)
				t.expect(ProfileEnvelope.isValid("envelope")).toBe(false)
				t.expect(ProfileEnvelope.isValid(true)).toBe(false)
				t.expect(ProfileEnvelope.isValid({})).toBe(false)
				t.expect(ProfileEnvelope.isValid({ 1, 2, 3 })).toBe(false)
			end)

			t.it("rejects missing or mistyped data", function()
				for _, bad in { false, 0, "data" } :: { any } do
					local value = valid()
					value.data = bad
					t.expect(ProfileEnvelope.isValid(value)).toBe(false)
				end
				local missing = valid()
				missing.data = nil
				t.expect(ProfileEnvelope.isValid(missing)).toBe(false)
			end)

			t.it("rejects a schema version that is not a whole number from 0 up", function()
				for _, bad in { -1, 1.5, 0 / 0, math.huge, -math.huge, "1", false, {} } :: { any } do
					local value = valid()
					value.schemaVersion = bad
					t.expect(ProfileEnvelope.isValid(value)).toBe(false)
				end
				local missing = valid()
				missing.schemaVersion = nil
				t.expect(ProfileEnvelope.isValid(missing)).toBe(false)

				local high = valid()
				high.schemaVersion = 12
				t.expect(ProfileEnvelope.isValid(high)).toBe(true)
			end)

			t.it("rejects timestamps that are not finite numbers", function()
				for _, field in { "createdAt", "updatedAt" } do
					for _, bad in { 0 / 0, math.huge, -math.huge, "1", false, {} } :: { any } do
						local value = valid()
						value[field] = bad
						t.expect(ProfileEnvelope.isValid(value)).toBe(false)
					end
					local missing = valid()
					missing[field] = nil
					t.expect(ProfileEnvelope.isValid(missing)).toBe(false)
				end
			end)

			t.it("rejects a malformed lock", function()
				local badLocks: { any } = {
					false,
					0,
					"job-a",
					{},
					{ jobId = "job-a" },
					{ time = NOW },
					{ jobId = 5, time = NOW },
					{ jobId = "job-a", time = "soon" },
					{ jobId = "job-a", time = 0 / 0 },
					{ jobId = "job-a", time = math.huge },
				}
				for _, bad in badLocks do
					local value = valid()
					value.lock = bad
					t.expect(ProfileEnvelope.isValid(value)).toBe(false)
				end
			end)

			t.it("never throws, whatever it is given", function()
				local odd: { any } = { function() end, { data = function() end }, { lock = { jobId = {} } } }
				for _, value in odd do
					t.expect(ProfileEnvelope.isValid(value)).toBe(false)
				end
			end)
		end)
	end)
end
