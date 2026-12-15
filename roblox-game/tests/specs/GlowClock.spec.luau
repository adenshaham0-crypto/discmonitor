--!strict
local Game = require("../../src/shared/Logic/Game")
local GlowClock = require("../../src/shared/Logic/GlowClock")
local TestKit = require("../lib/TestKit")

return function(t: TestKit.TestKit)
	t.describe("GlowClock.read", function()
		t.it("accepts a well-formed sample and copies it", function()
			local raw = { value = 12.5, rate = 2, at = 1000 }
			local sample = GlowClock.read(raw)
			t.expect(sample).toEqual({ value = 12.5, rate = 2, at = 1000 })
			t.expect(sample == raw).toBe(false)
		end)

		t.it("refuses junk", function()
			t.expect(GlowClock.read(nil)).toBeNil()
			t.expect(GlowClock.read(5)).toBeNil()
			t.expect(GlowClock.read({})).toBeNil()
			t.expect(GlowClock.read({ value = 1, rate = 1 })).toBeNil()
			t.expect(GlowClock.read({ value = "1", rate = 1, at = 0 })).toBeNil()
			t.expect(GlowClock.read({ value = 0 / 0, rate = 1, at = 0 })).toBeNil()
			t.expect(GlowClock.read({ value = 1, rate = math.huge, at = 0 })).toBeNil()
			t.expect(GlowClock.read({ value = -1, rate = 1, at = 0 })).toBeNil()
			t.expect(GlowClock.read({ value = 1, rate = -1, at = 0 })).toBeNil()
		end)
	end)

	t.describe("GlowClock.valueAt", function()
		local sample: GlowClock.Sample = { value = 100, rate = 3, at = 50 }

		t.it("moves the value forward at the sample's rate", function()
			t.expect(GlowClock.valueAt(sample, 50)).toBe(100)
			t.expect(GlowClock.valueAt(sample, 52.5)).toBeCloseTo(107.5)
		end)

		t.it("never goes back when the clock is behind the sample", function()
			t.expect(GlowClock.valueAt(sample, 10)).toBe(100)
			t.expect(GlowClock.valueAt(sample, 0 / 0)).toBe(100)
		end)

		t.it("stops after the longest stretch the server pays in one settle", function()
			local far = GlowClock.valueAt(sample, 50 + Game.MAX_ONLINE_GAP * 10)
			t.expect(far).toBe(100 + 3 * Game.MAX_ONLINE_GAP)
		end)

		t.it("matches what Game.settle pays for the same stretch", function()
			local session = Game.open(Game.newData(1, 1000))
			local ok = Game.dispatch(session, { type = "place", code = "m", x = 3, y = 3, o = 1 }, 1000)
			t.expect(ok.ok).toBe(true)
			t.expect(session.baseRate).toBeGreaterThan(0)
			local clock = GlowClock.read({ value = session.data.glow, rate = session.baseRate, at = 1000 })
			Game.settle(session, 1040, nil)
			t.expect(GlowClock.valueAt(clock :: GlowClock.Sample, 1040)).toBeCloseTo(session.data.glow, 1e-9)
		end)
	end)

	t.describe("GlowClock.lifetimeAt", function()
		local sample: GlowClock.Sample = { value = 40, rate = 2, at = 0 }

		t.it("adds the Glow gained since the data write", function()
			t.expect(GlowClock.lifetimeAt(500, 40, sample, 10)).toBe(520)
		end)

		t.it("never takes lifetime Glow away", function()
			t.expect(GlowClock.lifetimeAt(500, 90, sample, 10)).toBe(500)
		end)
	end)
end
