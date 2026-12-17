--!strict
local Balance = require("../../src/shared/Config/Balance")
local Ceremony = require("../../src/shared/Logic/Ceremony")
local Sounds = require("../../src/shared/Config/Sounds")
local TestKit = require("../lib/TestKit")

local MEDALS = { "none", "bronze", "silver", "gold", "sun" }
local THRESHOLDS = {
	{ medal = "bronze", points = Balance.round.bronzeMin },
	{ medal = "silver", points = Balance.round.silverMin },
	{ medal = "gold", points = Balance.round.gold },
	{ medal = "sun", points = Balance.round.sun },
}
local POINTS = { 0, 1, 150, 200, 450, 500, 849, 850, 999, 1000, 1100, 5000, -10 }

local function stepsOf(steps: { Ceremony.Step }, kind: Ceremony.StepKind): { Ceremony.Step }
	local found: { Ceremony.Step } = {}
	for _, step in steps do
		if step.kind == kind then
			table.insert(found, step)
		end
	end
	return found
end

local function reachedCount(points: number): number
	local reached = 0
	for _, threshold in THRESHOLDS do
		if points > 0 and points >= threshold.points then
			reached += 1
		end
	end
	return reached
end

return function(t: TestKit.TestKit)
	t.describe("Ceremony.countSeconds", function()
		t.it("grows with the points and clamps to 0.6..1.4 s", function()
			t.expect(Ceremony.countSeconds(0, false)).toBeCloseTo(0.6, 1e-9)
			t.expect(Ceremony.countSeconds(500, false)).toBeCloseTo(1.0, 1e-9)
			t.expect(Ceremony.countSeconds(1000, false)).toBeCloseTo(1.4, 1e-9)
			t.expect(Ceremony.countSeconds(5000, false)).toBeCloseTo(1.4, 1e-9)
			t.expect(Ceremony.countSeconds(-100, false)).toBeCloseTo(0.6, 1e-9)
			t.expect(Ceremony.countSeconds(0 / 0, false)).toBeCloseTo(0.6, 1e-9)
		end)

		t.it("is 0.4 s with reduced motion, whatever the points", function()
			for _, points in POINTS do
				t.expect(Ceremony.countSeconds(points, true)).toBe(0.4)
			end
		end)
	end)

	t.describe("Ceremony.timeline", function()
		t.it("ends by TOTAL_MAX (2.6 s), sorted, with one backdrop, medal, count and home", function()
			t.expect(Ceremony.TOTAL_MAX).toBe(2.6)
			for _, reduced in { false, true } do
				for _, medal in MEDALS do
					for _, points in POINTS do
						local steps = Ceremony.timeline(points, medal, reduced)
						for index, step in steps do
							t.expect(step.at).toBeAtLeast(0)
							t.expect(step.at + step.duration).toBeAtMost(Ceremony.TOTAL_MAX)
							if index > 1 then
								t.expect(step.at).toBeAtLeast(steps[index - 1].at)
							end
						end
						t.expect(#stepsOf(steps, "backdrop")).toBe(1)
						t.expect(#stepsOf(steps, "medal")).toBe(1)
						t.expect(#stepsOf(steps, "count")).toBe(1)
						t.expect(#stepsOf(steps, "home")).toBe(1)
						t.expect(steps[#steps].kind).toBe("home")
					end
				end
			end
		end)

		t.it("opens the backdrop at 0 with uiOpen: 0.25 s, or 0.2 s reduced", function()
			local backdrop = Ceremony.timeline(700, "silver", false)[1]
			t.expect(backdrop.kind).toBe("backdrop")
			t.expect(backdrop.at).toBe(0)
			t.expect(backdrop.duration).toBe(0.25)
			t.expect(backdrop.sound).toBe("uiOpen")
			local reduced = Ceremony.timeline(700, "silver", true)[1]
			t.expect(reduced.kind).toBe("backdrop")
			t.expect(reduced.duration).toBe(0.2)
		end)

		t.it("punches the medal in at 0.15 s for 0.35 s (at 0, still, when reduced) with Sounds.medalKey", function()
			for _, medal in MEDALS do
				local plate = stepsOf(Ceremony.timeline(600, medal, false), "medal")[1]
				t.expect(plate.at).toBe(0.15)
				t.expect(plate.duration).toBe(0.35)
				t.expect(plate.sound).toBe(Sounds.medalKey(medal))
				t.expect(plate.medal).toBe(medal)
				local still = stepsOf(Ceremony.timeline(600, medal, true), "medal")[1]
				t.expect(still.at).toBe(0)
				t.expect(still.duration).toBe(0)
				t.expect(still.sound).toBe(Sounds.medalKey(medal))
			end
		end)

		t.it("counts from 0.45 s for countSeconds with coins (0.1 s for 0.4 s when reduced), then home", function()
			local steps = Ceremony.timeline(1000, "sun", false)
			local count = stepsOf(steps, "count")[1]
			t.expect(count.at).toBe(0.45)
			t.expect(count.duration).toBeCloseTo(Ceremony.countSeconds(1000, false), 1e-12)
			t.expect(count.sound).toBe("coins")
			local home = stepsOf(steps, "home")[1]
			t.expect(home.at).toBeCloseTo(count.at + count.duration, 1e-12)
			t.expect(home.duration).toBe(0)
			local reduced = Ceremony.timeline(1000, "sun", true)
			local fast = stepsOf(reduced, "count")[1]
			t.expect(fast.at).toBe(0.1)
			t.expect(fast.duration).toBe(0.4)
			t.expect(stepsOf(reduced, "home")[1].at).toBeCloseTo(0.5, 1e-12)
		end)

		t.it("ticks once per threshold reached, sorted, inside the count window", function()
			for _, reduced in { false, true } do
				for _, points in POINTS do
					local steps = Ceremony.timeline(points, "none", reduced)
					local count = stepsOf(steps, "count")[1]
					local ticks = stepsOf(steps, "tick")
					t.expect(#ticks).toBe(reachedCount(points))
					for index, tick in ticks do
						local threshold = THRESHOLDS[index]
						t.expect(tick.medal).toBe(threshold.medal)
						-- Quad Out: the count shows `threshold` at a share 1 - sqrt(1 - threshold / points) of its time.
						local share = math.clamp(threshold.points / points, 0, 1)
						t.expect(tick.at).toBeCloseTo(count.at + count.duration * (1 - math.sqrt(1 - share)), 1e-12)
						t.expect(tick.at).toBeAtLeast(count.at)
						t.expect(tick.at).toBeAtMost(count.at + count.duration + 1e-12)
						if index > 1 then
							t.expect(tick.at).toBeGreaterThan(ticks[index - 1].at)
						end
					end
				end
			end
		end)

		t.it("ticks the sun at the very end of the count for exactly 1000 points", function()
			local steps = Ceremony.timeline(1000, "sun", false)
			local ticks = stepsOf(steps, "tick")
			t.expect(#ticks).toBe(4)
			t.expect(ticks[4].at).toBeCloseTo(0.45 + 1.4, 1e-12)
		end)

		t.it("lights each tick as the Quad Out count shows its threshold (reference values for 1000 points)", function()
			-- 1000 points count for 1.4 s from 0.45 s. Bronze 200 of 1000 lights at 0.45 + 1.4 * (1 - sqrt(0.8)), Silver
			-- 500 at 0.45 + 1.4 * (1 - sqrt(0.5)), Gold 850 at 0.45 + 1.4 * (1 - sqrt(0.15)), Sun 1000 at the end.
			local ticks = stepsOf(Ceremony.timeline(1000, "sun", false), "tick")
			t.expect(#ticks).toBe(4)
			t.expect(ticks[1].medal).toBe("bronze")
			t.expect(ticks[1].at).toBeCloseTo(0.45 + 1.4 * (1 - math.sqrt(0.8)), 1e-12)
			t.expect(ticks[1].at).toBeCloseTo(0.5978, 1e-4)
			t.expect(ticks[2].medal).toBe("silver")
			t.expect(ticks[2].at).toBeCloseTo(0.45 + 1.4 * (1 - math.sqrt(0.5)), 1e-12)
			t.expect(ticks[2].at).toBeCloseTo(0.8600, 1e-4)
			t.expect(ticks[3].medal).toBe("gold")
			t.expect(ticks[3].at).toBeCloseTo(0.45 + 1.4 * (1 - math.sqrt(0.15)), 1e-12)
			t.expect(ticks[3].at).toBeCloseTo(1.3078, 1e-4)
			t.expect(ticks[4].medal).toBe("sun")
			t.expect(ticks[4].at).toBeCloseTo(1.85, 1e-12)
			-- Not the linear count's time: Bronze at a fifth of the points lights well before a fifth of the count.
			t.expect(ticks[1].at).toBeLessThan(0.45 + 1.4 * 0.2 - 0.1)
		end)

		t.it("lights a tick when the eased count shows its threshold, as Kit.countTo eases", function()
			-- Kit.countTo shows from + (to - from) * (1 - (1 - a)^2) at a share a of its time. At each tick's time the
			-- count shows exactly the threshold, for every total and with reduced motion too.
			for _, reduced in { false, true } do
				for _, points in { 200, 640, 999, 1000, 1100, 5000 } do
					local steps = Ceremony.timeline(points, "none", reduced)
					local count = stepsOf(steps, "count")[1]
					for index, tick in stepsOf(steps, "tick") do
						local alpha = (tick.at - count.at) / count.duration
						local shown = points * (1 - (1 - alpha) * (1 - alpha))
						t.expect(shown).toBeCloseTo(THRESHOLDS[index].points, 1e-9)
					end
				end
			end
		end)

		t.it("keeps a reduced count's ticks on the same curve: Bronze 200 of 400, u = 1 - sqrt(0.5)", function()
			local ticks = stepsOf(Ceremony.timeline(400, "bronze", true), "tick")
			t.expect(#ticks).toBe(1)
			t.expect(ticks[1].at).toBeCloseTo(0.1 + 0.4 * (1 - math.sqrt(0.5)), 1e-12)
		end)

		t.it("has no ticks for 0 points or under Bronze's minimum", function()
			t.expect(#stepsOf(Ceremony.timeline(0, "none", false), "tick")).toBe(0)
			t.expect(#stepsOf(Ceremony.timeline(Balance.round.bronzeMin - 1, "none", false), "tick")).toBe(0)
			t.expect(#stepsOf(Ceremony.timeline(0 / 0, "none", false), "tick")).toBe(0)
		end)
	end)
end
