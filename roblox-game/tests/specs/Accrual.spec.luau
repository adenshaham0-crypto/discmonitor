--!strict
local TestKit = require("../lib/TestKit")
local Balance = require("../../src/shared/Config/Balance")
local Accrual = require("../../src/shared/Logic/Accrual")

return function(t: TestKit.TestKit)
	t.describe("Accrual.permanent", function()
		t.it("is 1 with nothing", function()
			t.expect(Accrual.permanent(0, 0)).toBe(1)
		end)

		t.it("adds 10% per Ray and 5% per Atlas page, multiplied together", function()
			t.expect(Accrual.permanent(5, 0)).toBeCloseTo(1.5)
			t.expect(Accrual.permanent(0, 2)).toBeCloseTo(1.1)
			t.expect(Accrual.permanent(10, 6)).toBeCloseTo(2 * 1.3)
		end)

		t.it("ignores negative input", function()
			t.expect(Accrual.permanent(-3, -1)).toBe(1)
		end)
	end)

	t.describe("Accrual.live", function()
		t.it("is 1 with nothing", function()
			t.expect(Accrual.live(nil)).toBe(1)
			t.expect(Accrual.live({})).toBe(1)
		end)

		t.it("applies each source", function()
			t.expect(Accrual.live({ doubleGlow = true })).toBeCloseTo(2)
			t.expect(Accrual.live({ plus = true })).toBeCloseTo(1.1)
			t.expect(Accrual.live({ aurora = true })).toBeCloseTo(2)
			t.expect(Accrual.live({ posts = 2 })).toBeCloseTo(1.1)
			t.expect(Accrual.live({ friends = 1 })).toBeCloseTo(1.1)
		end)

		t.it("caps Spark Posts and friends", function()
			t.expect(Accrual.live({ posts = 50 })).toBeCloseTo(1 + Balance.multiplier.sparkPostMax)
			t.expect(Accrual.live({ friends = 50 })).toBeCloseTo(1 + Balance.multiplier.friendMax)
			t.expect(Accrual.live({ posts = -4, friends = -4 })).toBe(1)
		end)

		t.it("multiplies everything together", function()
			local all = Accrual.live({ doubleGlow = true, plus = true, aurora = true, posts = 5, friends = 3 })
			t.expect(all).toBeCloseTo(2 * 1.1 * 2 * 1.25 * 1.3)
		end)

		t.it("keeps only owned multipliers while away", function()
			local live = { doubleGlow = true, plus = true, aurora = true, posts = 5, friends = 3 }
			t.expect(Accrual.awayLive(live)).toBeCloseTo(2 * 1.1)
			t.expect(Accrual.awayLive(nil)).toBe(1)
		end)
	end)

	t.describe("Accrual.awaySeconds", function()
		t.it("counts time up to the Lantern's limit", function()
			t.expect(Accrual.awaySeconds(600)).toBe(600)
			t.expect(Accrual.awaySeconds(100 * 3600)).toBe(Balance.lantern.hours * 3600)
			t.expect(Accrual.awaySeconds(100 * 3600, true)).toBe(Balance.lantern.passHours * 3600)
		end)

		t.it("is zero for no time, negative time and nonsense", function()
			t.expect(Accrual.awaySeconds(0)).toBe(0)
			t.expect(Accrual.awaySeconds(-50)).toBe(0)
			t.expect(Accrual.awaySeconds(0 / 0)).toBe(0)
		end)
	end)

	t.describe("Accrual.starReward", function()
		local star = Balance.star

		t.it("pays a fixed number of seconds of base rate", function()
			t.expect(Accrual.starReward(100, false, 0)).toBe(100 * star.rewardSeconds)
		end)

		t.it("never pays less than the minimum", function()
			t.expect(Accrual.starReward(0, false, 0)).toBe(star.minReward)
			t.expect(Accrual.starReward(0.1, false, 0)).toBe(star.minReward)
		end)

		t.it("guarantees the first star", function()
			t.expect(Accrual.starReward(0.1, false, 0, true)).toBe(star.firstReward)
			t.expect(Accrual.starReward(1000, false, 0, true)).toBe(1000 * star.rewardSeconds)
		end)

		t.it("multiplies a charged catch", function()
			t.expect(Accrual.starReward(100, true, 0)).toBe(100 * star.rewardSeconds * star.chargedMult)
		end)

		t.it("adds a bonus per star of streak, up to the cap", function()
			local base = 100 * star.rewardSeconds
			t.expect(Accrual.starReward(100, false, 3)).toBe(math.floor(base * (1 + 3 * star.streakStep) + 0.5))
			t.expect(Accrual.starReward(100, false, 500)).toBe(math.floor(base * (1 + star.streakMax) + 0.5))
			t.expect(Accrual.starReward(100, false, -2)).toBe(base)
		end)
	end)

	t.describe("Accrual.raysFor", function()
		t.it("is zero below the threshold", function()
			t.expect(Accrual.raysFor(0)).toBe(0)
			t.expect(Accrual.raysFor(Balance.sunrise.threshold - 1)).toBe(0)
			t.expect(Accrual.raysFor(0 / 0)).toBe(0)
		end)

		t.it("grows with the square root of the run", function()
			local threshold, base = Balance.sunrise.threshold, Balance.sunrise.raysAtThreshold
			t.expect(Accrual.raysFor(threshold)).toBe(base)
			t.expect(Accrual.raysFor(threshold * 4)).toBe(base * 2)
			t.expect(Accrual.raysFor(threshold * 100)).toBe(base * 10)
			t.expect(Accrual.raysFor(threshold * 2)).toBe(math.floor(base * math.sqrt(2)))
		end)
	end)
end
