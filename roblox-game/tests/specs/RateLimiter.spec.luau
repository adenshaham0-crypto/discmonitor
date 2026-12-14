--!strict
local RateLimiter = require("../../src/shared/Util/RateLimiter")
local TestKit = require("../lib/TestKit")

return function(t: TestKit.TestKit)
	-- Replays { time, expected } steps against one key and reports the whole outcome at once, so a failure shows
	-- where the timeline diverged. All times and rates are binary fractions: the arithmetic is exact.
	local function expectTimeline(limiter: RateLimiter.RateLimiter, key: any, steps: { { any } })
		local expected, actual = {}, {}
		for i, step in steps do
			expected[i] = `t={step[1]} {step[2]}`
			actual[i] = `t={step[1]} {limiter:allow(key, step[1])}`
		end
		t.expect(actual).toEqual(expected)
	end

	local function drain(limiter: RateLimiter.RateLimiter, key: any, now: number): number
		local allowed = 0
		while limiter:allow(key, now) do
			allowed += 1
			assert(allowed < 100000, "bucket never emptied")
		end
		return allowed
	end

	t.describe("RateLimiter", function()
		t.describe("burst", function()
			t.it("starts every key with a full bucket", function()
				local limiter = RateLimiter.new(1, 3)
				expectTimeline(limiter, "player", {
					{ 100, true },
					{ 100, true },
					{ 100, true },
					{ 100, false },
					{ 100, false },
				})
			end)

			t.it("starts full whatever the first timestamp is", function()
				t.expect(drain(RateLimiter.new(1, 5), "a", 0)).toBe(5)
				t.expect(drain(RateLimiter.new(1, 5), "a", -50)).toBe(5)
				t.expect(drain(RateLimiter.new(1, 5), "a", 1e9)).toBe(5)
			end)

			t.it("never holds more than the burst, however long the key was idle", function()
				local limiter = RateLimiter.new(10, 4)
				t.expect(drain(limiter, "player", 0)).toBe(4)
				t.expect(drain(limiter, "player", 3600)).toBe(4)
				t.expect(drain(limiter, "player", 1e9)).toBe(4)
			end)
		end)

		t.describe("refill", function()
			t.it("is continuous in elapsed time", function()
				-- 2 tokens per second, so one token every 0.5 s.
				local limiter = RateLimiter.new(2, 4)
				t.expect(drain(limiter, "player", 0)).toBe(4)
				expectTimeline(limiter, "player", {
					{ 0.25, false }, -- holds 0.5
					{ 0.5, true }, -- reached 1, spent
					{ 0.5, false },
					{ 0.75, false }, -- holds 0.5
					{ 1.25, true }, -- holds 1.5, spends 1
					{ 1.25, false }, -- holds 0.5
					{ 1.5, true }, -- the half token carried over
					{ 1.5, false },
				})
			end)

			t.it("keeps the fraction earned before a denied request", function()
				local limiter = RateLimiter.new(1, 1)
				expectTimeline(limiter, "player", {
					{ 0, true },
					{ 0.5, false },
					{ 0.75, false },
					{ 1, true }, -- 0.5 + 0.25 + 0.25: the denials did not reset the clock
					{ 1.5, false },
					{ 2, true },
				})
			end)

			t.it("refills several tokens over a long gap, up to the burst", function()
				local limiter = RateLimiter.new(2, 8)
				t.expect(drain(limiter, "player", 0)).toBe(8)
				t.expect(drain(limiter, "player", 1.5)).toBe(3)
				t.expect(drain(limiter, "player", 2.75)).toBe(2) -- 2.5 earned, half a token left over
				t.expect(drain(limiter, "player", 3)).toBe(1) -- 0.5 + 0.5
				t.expect(drain(limiter, "player", 100)).toBe(8)
			end)

			t.it("sustains exactly the configured rate after the burst is spent", function()
				-- A client spamming 64 requests per second for 10 seconds against 8/s with a burst of 16.
				local limiter = RateLimiter.new(8, 16)
				local allowed = 0
				for tick = 0, 640 do
					if limiter:allow("spammer", tick / 64) then
						allowed += 1
					end
				end
				t.expect(allowed).toBe(16 + 8 * 10)
			end)

			t.it("never refills at rate 0", function()
				local limiter = RateLimiter.new(0, 2)
				expectTimeline(limiter, "player", {
					{ 0, true },
					{ 1, true },
					{ 2, false },
					{ 1e6, false },
				})
			end)
		end)

		t.describe("cost", function()
			t.it("defaults to 1", function()
				local limiter = RateLimiter.new(1, 2)
				t.expect(limiter:allow("player", 0)).toBe(true)
				t.expect(limiter:allow("player", 0, 1)).toBe(true)
				t.expect(limiter:allow("player", 0)).toBe(false)
			end)

			t.it("spends that many tokens", function()
				local limiter = RateLimiter.new(1, 10)
				t.expect(limiter:allow("player", 0, 4)).toBe(true)
				t.expect(limiter:allow("player", 0, 4)).toBe(true)
				t.expect(limiter:allow("player", 0, 4)).toBe(false)
				t.expect(limiter:allow("player", 0, 2)).toBe(true)
				t.expect(limiter:allow("player", 0, 1)).toBe(false)
				t.expect(limiter:allow("player", 0, 0.5)).toBe(false)
			end)

			t.it("spends nothing when the request is denied", function()
				local limiter = RateLimiter.new(1, 3)
				t.expect(limiter:allow("player", 0, 5)).toBe(false)
				t.expect(limiter:allow("player", 0, 5)).toBe(false)
				t.expect(drain(limiter, "player", 0)).toBe(3)
			end)

			t.it("never allows a cost above the burst", function()
				local limiter = RateLimiter.new(100, 5)
				t.expect(limiter:allow("player", 0, 6)).toBe(false)
				t.expect(limiter:allow("player", 1e6, 6)).toBe(false)
				t.expect(limiter:allow("player", 1e6, 5)).toBe(true)
			end)

			t.it("supports fractional and zero costs", function()
				local limiter = RateLimiter.new(1, 1)
				t.expect(limiter:allow("player", 0, 0.5)).toBe(true)
				t.expect(limiter:allow("player", 0, 0.5)).toBe(true)
				t.expect(limiter:allow("player", 0, 0.5)).toBe(false)
				t.expect(limiter:allow("player", 0, 0)).toBe(true)
			end)

			t.it("rejects a negative or NaN cost instead of minting tokens", function()
				local limiter = RateLimiter.new(1, 2)
				t.expect(function()
					limiter:allow("player", 0, -1)
				end).toThrow()
				t.expect(function()
					limiter:allow("player", 0, 0 / 0)
				end).toThrow()
				t.expect(drain(limiter, "player", 0)).toBe(2)
			end)
		end)

		t.describe("keys", function()
			t.it("gives each key its own bucket", function()
				local limiter = RateLimiter.new(1, 2)
				t.expect(drain(limiter, "alice", 0)).toBe(2)
				t.expect(limiter:allow("bob", 0)).toBe(true)
				t.expect(limiter:allow("alice", 0)).toBe(false)
				t.expect(limiter:allow("bob", 0)).toBe(true)
				t.expect(limiter:allow("bob", 0)).toBe(false)
			end)

			t.it("accepts any value as a key", function()
				local limiter = RateLimiter.new(1, 1)
				local playerA, playerB = { name = "A" }, { name = "B" }
				t.expect(limiter:allow(playerA, 0)).toBe(true)
				t.expect(limiter:allow(playerA, 0)).toBe(false)
				t.expect(limiter:allow(playerB, 0)).toBe(true)
				t.expect(limiter:allow(12345, 0)).toBe(true)
				t.expect(limiter:allow(12345, 0)).toBe(false)
				t.expect(limiter:allow(true, 0)).toBe(true)
			end)

			t.it("keeps limiters independent of each other", function()
				local strict, loose = RateLimiter.new(1, 1), RateLimiter.new(1, 3)
				t.expect(drain(strict, "player", 0)).toBe(1)
				t.expect(drain(loose, "player", 0)).toBe(3)
			end)
		end)

		t.describe("clock going backwards", function()
			t.it("grants nothing for the jump and does not error", function()
				local limiter = RateLimiter.new(2, 4)
				t.expect(drain(limiter, "player", 100)).toBe(4)
				expectTimeline(limiter, "player", {
					{ 50, false },
					{ 0, false },
					{ -1000, false },
				})
			end)

			t.it("resumes refilling from the new reading", function()
				local limiter = RateLimiter.new(2, 4)
				t.expect(drain(limiter, "player", 100)).toBe(4)
				expectTimeline(limiter, "player", {
					{ 50, false },
					{ 50.25, false }, -- holds 0.5
					{ 50.5, true },
					{ 50.5, false },
					-- Jumping forward again to the original timeline is ordinary elapsed time.
					{ 100, true },
				})
			end)

			t.it("keeps the tokens that were already there", function()
				local limiter = RateLimiter.new(1, 3)
				t.expect(limiter:allow("player", 100)).toBe(true)
				expectTimeline(limiter, "player", {
					{ 10, true },
					{ 5, true },
					{ 1, false },
				})
			end)
		end)

		t.describe("forget", function()
			t.it("gives the key a fresh, full bucket", function()
				local limiter = RateLimiter.new(1, 3)
				t.expect(drain(limiter, "player", 0)).toBe(3)
				limiter:forget("player")
				t.expect(drain(limiter, "player", 0)).toBe(3)
			end)

			t.it("only affects that key and tolerates unknown keys", function()
				local limiter = RateLimiter.new(1, 2)
				t.expect(drain(limiter, "alice", 0)).toBe(2)
				t.expect(drain(limiter, "bob", 0)).toBe(2)
				limiter:forget("alice")
				limiter:forget("nobody")
				limiter:forget("alice")
				t.expect(limiter:allow("bob", 0)).toBe(false)
				t.expect(limiter:allow("alice", 0)).toBe(true)
			end)

			t.it("releases the memory held for the key", function()
				local limiter = RateLimiter.new(8, 16)
				local players = {}
				for i = 1, 500 do
					players[i] = { userId = i }
					limiter:allow(players[i], i)
					limiter:allow(players[i], i, 100) -- denied requests are tracked too
				end
				-- Reaching into the instance is the only way to prove nothing is retained.
				local buckets: { [any]: any } = (limiter :: any).buckets
				local held = 0
				for _ in buckets do
					held += 1
				end
				t.expect(held).toBe(500)

				for _, player in players do
					limiter:forget(player)
				end
				t.expect((next(buckets))).toBeNil()
			end)
		end)

		t.describe("construction", function()
			t.it("rejects configurations that cannot work", function()
				t.expect(function()
					RateLimiter.new(-1, 5)
				end).toThrow()
				t.expect(function()
					RateLimiter.new(1, 0)
				end).toThrow()
				t.expect(function()
					RateLimiter.new(1, -5)
				end).toThrow()
				t.expect(function()
					RateLimiter.new(0 / 0, 5)
				end).toThrow()
				t.expect(function()
					RateLimiter.new(1, 0 / 0)
				end).toThrow()
			end)

			t.it("accepts fractional rates and bursts", function()
				-- One request every 4 seconds.
				local limiter = RateLimiter.new(0.25, 1)
				expectTimeline(limiter, "player", {
					{ 0, true },
					{ 2, false },
					{ 4, true },
					{ 6, false },
					{ 8, true },
				})
			end)
		end)
	end)
end
