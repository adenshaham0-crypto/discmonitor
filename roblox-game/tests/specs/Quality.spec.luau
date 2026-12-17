--!strict
-- Quality tiers and the governor (build/polish/spec.md 4.2 and 6).
local Quality = require("../../src/shared/Logic/Quality")
local TestKit = require("../lib/TestKit")

-- Feeds `frames` frames of `dt` seconds each, starting after time `now`. Returns the time of the last frame and
-- every step taken, as { time, tier }.
local function run(g: Quality.Governor, now: number, frames: number, dt: number): (number, { { any } })
	local steps: { { any } } = {}
	local t = now
	for _ = 1, frames do
		t += dt
		local tier, changed = Quality.sample(g, dt, t)
		if changed then
			table.insert(steps, { t, tier })
		end
	end
	return t, steps
end

return function(t: TestKit.TestKit)
	t.describe("Quality.PARAMS", function()
		t.it("matches the table of section 4.2", function()
			t.expect(Quality.TIERS).toEqual({ "low", "medium", "high" })
			t.expect(Quality.PARAMS.low).toEqual({
				glints = 12,
				islets = 4,
				sheen = false,
				atmosphere = false,
				drift = 0,
				lights = 2,
				sleeves = 0,
				motes = 0,
				bead = false,
				unlitCaps = false,
				maxDress = 80,
				bloomSize = 18,
				animHz = 15,
				burst = 8,
			})
			t.expect(Quality.PARAMS.medium).toEqual({
				glints = 28,
				islets = 6,
				sheen = true,
				atmosphere = true,
				drift = 3,
				lights = 6,
				sleeves = 24,
				motes = 6,
				bead = true,
				unlitCaps = true,
				maxDress = 140,
				bloomSize = 24,
				animHz = 30,
				burst = 16,
			})
			t.expect(Quality.PARAMS.high).toEqual({
				glints = 48,
				islets = 6,
				sheen = true,
				atmosphere = true,
				drift = 6,
				lights = 12,
				sleeves = 40,
				motes = 12,
				bead = true,
				unlitCaps = true,
				maxDress = 220,
				bloomSize = 32,
				animHz = 60,
				burst = 24,
			})
		end)

		t.it("has the governor's constants", function()
			t.expect(Quality.WINDOW).toBe(5)
			t.expect(Quality.MIN_FRAMES).toBe(150)
			t.expect(Quality.COOLDOWN).toBe(20)
			t.expect(Quality.FLOOR).toEqual({ high = 50, medium = 30 })
		end)
	end)

	t.describe("Quality.initial", function()
		t.it("starts at medium on touch, else high, capped by the saved level", function()
			local cases: { { any } } = {
				{ false, 0, "high" },
				{ false, 2, "low" },
				{ false, 5, "medium" },
				{ false, 8, "high" },
				{ true, 0, "medium" },
				{ true, 2, "low" },
				{ true, 5, "medium" },
				{ true, 8, "medium" },
			}
			for _, case in cases do
				t.expect(Quality.initial(case[1], case[2])).toBe(case[3])
			end
		end)

		t.it("caps at the bounds of each band", function()
			t.expect(Quality.initial(false, 1)).toBe("low")
			t.expect(Quality.initial(false, 3)).toBe("low")
			t.expect(Quality.initial(false, 4)).toBe("medium")
			t.expect(Quality.initial(false, 6)).toBe("medium")
			t.expect(Quality.initial(false, 7)).toBe("high")
			t.expect(Quality.initial(false, 10)).toBe("high")
			t.expect(Quality.initial(true, 10)).toBe("medium")
		end)
	end)

	t.describe("Quality governor", function()
		t.it("starts where it is told, with no samples", function()
			local g = Quality.newGovernor("high", 100)
			t.expect(g.tier).toBe("high")
			t.expect(g.lastStep).toBe(100)
			t.expect(#g.samples).toBe(0)
		end)

		t.it(
			"steps once under a sustained 20 fps, not again within 20 s, then once more to low, and no lower",
			function()
				local g = Quality.newGovernor("high", 0)
				local now, steps = run(g, 0, 20 * 120, 1 / 20)
				t.expect(now).toBeCloseTo(120, 1e-6)
				t.expect(#steps).toBe(2)
				t.expect(steps[1][2]).toBe("medium")
				t.expect(steps[2][2]).toBe("low")
				-- The first step waits out the cooldown from the start, the second the cooldown from the first.
				t.expect(steps[1][1]).toBeAtLeast(Quality.COOLDOWN - 1e-6)
				t.expect(steps[1][1]).toBeLessThan(Quality.COOLDOWN + 1)
				t.expect(steps[2][1] - steps[1][1]).toBeAtLeast(Quality.COOLDOWN - 1e-6)
				t.expect(steps[2][1] - steps[1][1]).toBeLessThan(Quality.COOLDOWN + 1)
				t.expect(g.tier).toBe("low")
			end
		)

		t.it("clears the window when it steps", function()
			local g = Quality.newGovernor("high", 0)
			local now = 0
			local stepped = false
			while not stepped and now < 60 do
				now += 1 / 20
				local _, changed = Quality.sample(g, 1 / 20, now)
				stepped = changed
			end
			t.expect(stepped).toBe(true)
			t.expect(#g.samples).toBe(0)
			t.expect(g.lastStep).toBeCloseTo(now, 1e-9)
		end)

		t.it("never steps up, however fast the frames come", function()
			for _, tier in Quality.TIERS do
				local g = Quality.newGovernor(tier, 0)
				local _, steps = run(g, 0, 120 * 60, 1 / 120)
				t.expect(#steps).toBe(0)
				t.expect(g.tier).toBe(tier)
			end
		end)

		t.it("does not step at a frame rate above the floor", function()
			local g = Quality.newGovernor("high", 0)
			local _, steps = run(g, 0, 55 * 60, 1 / 55)
			t.expect(#steps).toBe(0)
			local m = Quality.newGovernor("medium", 0)
			local _, mediumSteps = run(m, 0, 35 * 60, 1 / 35)
			t.expect(#mediumSteps).toBe(0)
		end)

		t.it("never steps on fewer than 150 frames, however slow", function()
			local g = Quality.newGovernor("high", 0)
			local _, steps = run(g, 0, Quality.MIN_FRAMES - 1, 1)
			t.expect(#steps).toBe(0)
			t.expect(g.tier).toBe("high")
			-- The 150th slow frame is enough once the cooldown is over.
			local _, more = run(g, Quality.MIN_FRAMES - 1, 1, 1)
			t.expect(#more).toBe(1)
		end)

		t.it("needs the window to cover 5 s as well as 150 frames (section 6: after 5 s and 150 frames)", function()
			-- 200 frames at about 41.7 fps, under the high floor, well past the cooldown: 4.8 s is not yet 5 s.
			local g = Quality.newGovernor("high", 0)
			local now, steps = run(g, 100, 200, 0.024)
			t.expect(#steps).toBe(0)
			t.expect(g.tier).toBe("high")
			-- The 209th frame takes the window to 5.016 s, and the governor steps.
			local _, more = run(g, now, 10, 0.024)
			t.expect(#more).toBe(1)
			t.expect(more[1][2]).toBe("medium")
			t.expect(more[1][1]).toBeCloseTo(100 + 209 * 0.024, 1e-6)
		end)

		t.it("ignores a frame with no time", function()
			local g = Quality.newGovernor("high", 0)
			local tier, changed = Quality.sample(g, 0, 1)
			t.expect(tier).toBe("high")
			t.expect(changed).toBe(false)
			t.expect(#g.samples).toBe(0)
			Quality.sample(g, 0 / 0, 1)
			t.expect(#g.samples).toBe(0)
		end)

		t.it("keeps the window bounded", function()
			local g = Quality.newGovernor("low", 0)
			run(g, 0, 60 * 30, 1 / 60)
			-- 5 s at 60 fps, give or take a frame.
			t.expect(#g.samples).toBeAtMost(5 * 60 + 2)
			local slow = Quality.newGovernor("low", 0)
			run(slow, 0, 1000, 1)
			t.expect(#slow.samples).toBe(Quality.MIN_FRAMES)
		end)
	end)
end
