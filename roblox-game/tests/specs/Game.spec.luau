--!strict
local TestKit = require("../lib/TestKit")
local Balance = require("../../src/shared/Config/Balance")
local BeamSim = require("../../src/shared/Logic/BeamSim")
local Costs = require("../../src/shared/Logic/Costs")
local Game = require("../../src/shared/Logic/Game")
local Layout = require("../../src/shared/Logic/Layout")
local Rng = require("../../src/shared/Util/Rng")
local TableUtil = require("../../src/shared/Util/TableUtil")
local YardGen = require("../../src/shared/Logic/YardGen")

local NOW = 1_800_000_000
local Reason = Game.Reason

local function fresh(): Game.Session
	return Game.open(Game.newData(12345, NOW))
end

local function rich(amount: number?): Game.Session
	local session = fresh()
	session.data.glow = amount or 1e15
	return session
end

-- A session on a generated yard of the given size with plenty of Glow.
local function grown(size: number, sunrises: number?): Game.Session
	local data = Game.newData(999, NOW)
	data.glow = 1e18
	data.yardSize = size
	data.sunrises = sunrises or 0
	return Game.open(data)
end

return function(t: TestKit.TestKit)
	t.describe("Game start", function()
		t.it("begins with a dull crystal, three mirrors and no income", function()
			local session = fresh()
			t.expect(session.data.layout).toBe("c1@3,5")
			t.expect(session.data.bag).toEqual({ m = Balance.mirror.free })
			t.expect(session.yardRate).toBe(0)
			t.expect(session.data.yardSize).toBe(Balance.START_YARD)
			t.expect(Game.check(session)).toBeNil()
		end)

		t.it("lights the crystal with the first mirror", function()
			local session = fresh()
			local outcome = Game.place(session, "m", 3, 3, 1)
			t.expect(outcome.ok).toBe(true)
			t.expect(session.yardRate).toBeCloseTo(1 + 0.03 * 5)
			t.expect(session.data.bag.m).toBe(Balance.mirror.free - 1)
			t.expect(session.data.layout).toBe("m1@3,3;c1@3,5")
			t.expect(Game.check(session)).toBeNil()
		end)

		t.it("survives a save and load", function()
			local session = rich()
			Game.place(session, "m", 3, 3, 1)
			Game.buyAndPlace(session, "crystal", 3, 4, 0)
			local copy = Game.open(TableUtil.deepCopy(session.data))
			t.expect(copy.yardRate).toBe(session.yardRate)
			t.expect(copy.data).toEqual(session.data)
		end)
	end)

	t.describe("Game.settle", function()
		t.it("adds rate times elapsed time", function()
			local session = fresh()
			Game.place(session, "m", 3, 3, 1)
			local gain = Game.settle(session, NOW + 10)
			t.expect(gain).toBeCloseTo(11.5)
			t.expect(session.data.glow).toBeCloseTo(11.5)
			t.expect(session.data.runGlow).toBeCloseTo(11.5)
			t.expect(session.data.lifetimeGlow).toBeCloseTo(11.5)
			t.expect(session.data.settledAt).toBe(NOW + 10)
		end)

		t.it("applies live multipliers", function()
			local session = fresh()
			Game.place(session, "m", 3, 3, 1)
			local gain = Game.settle(session, NOW + 10, { doubleGlow = true, aurora = true })
			t.expect(gain).toBeCloseTo(11.5 * 4)
		end)

		t.it("pays nothing when time has not moved forward", function()
			local session = fresh()
			Game.place(session, "m", 3, 3, 1)
			t.expect((Game.settle(session, NOW))).toBe(0)
			t.expect((Game.settle(session, NOW - 500))).toBe(0)
			t.expect((Game.settle(session, 0 / 0))).toBe(0)
			t.expect(session.data.settledAt).toBe(NOW)
			t.expect(session.data.glow).toBe(0)
		end)

		t.it("never pays a long gap as online time", function()
			local session = fresh()
			Game.place(session, "m", 3, 3, 1)
			local gain = Game.settle(session, NOW + 86400)
			t.expect(gain).toBeCloseTo(1.15 * Game.MAX_ONLINE_GAP)
			t.expect(session.data.settledAt).toBe(NOW + 86400)
		end)

		-- The chunk 3 check (Yard Toy Contract): one tick of 1000 s pays 300 s only.
		t.it("pays a 1000 s gap as MAX_ONLINE_GAP seconds", function()
			local session = fresh()
			Game.place(session, "m", 3, 3, 1)
			t.expect(Game.MAX_ONLINE_GAP).toBe(300)
			local gain = Game.settle(session, NOW + 1000)
			t.expect(gain).toBeCloseTo(1.15 * 300)
			t.expect(session.data.glow).toBeCloseTo(1.15 * 300)
			t.expect(session.data.settledAt).toBe(NOW + 1000)
		end)

		t.it("repairs a timestamp from the future", function()
			local session = fresh()
			session.data.settledAt = NOW + 10 * 86400
			t.expect((Game.settle(session, NOW))).toBe(0)
			t.expect(session.data.settledAt).toBe(NOW)
		end)

		t.it("applies Rays to the base rate", function()
			local data = Game.newData(1, NOW)
			data.rays = 5
			local session = Game.open(data)
			Game.place(session, "m", 3, 3, 1)
			t.expect(session.baseRate).toBeCloseTo(1.15 * 1.5)
			t.expect(session.data.bestRate).toBeCloseTo(1.15 * 1.5)
		end)
	end)

	t.describe("Game.collectAway", function()
		t.it("pays the time away at the base rate", function()
			local session = fresh()
			Game.place(session, "m", 3, 3, 1)
			local away = Game.collectAway(session, NOW + 3600)
			t.expect(away.seconds).toBe(3600)
			t.expect(away.gain).toBeCloseTo(1.15 * 3600)
			t.expect(away.full).toBe(false)
			t.expect(session.data.glow).toBeCloseTo(1.15 * 3600)
			t.expect(session.data.settledAt).toBe(NOW + 3600)
		end)

		t.it("stops at the Lantern's limit", function()
			local session = fresh()
			Game.place(session, "m", 3, 3, 1)
			local away = Game.collectAway(session, NOW + 5 * 86400)
			t.expect(away.seconds).toBe(Balance.lantern.hours * 3600)
			t.expect(away.full).toBe(true)
		end)

		t.it("lasts longer with the Long Lantern", function()
			local session = fresh()
			Game.place(session, "m", 3, 3, 1)
			local away = Game.collectAway(session, NOW + 5 * 86400, nil, true)
			t.expect(away.seconds).toBe(Balance.lantern.passHours * 3600)
		end)

		t.it("counts owned multipliers but not social ones", function()
			local session = fresh()
			Game.place(session, "m", 3, 3, 1)
			local away = Game.collectAway(session, NOW + 100, { doubleGlow = true, aurora = true, friends = 3 })
			t.expect(away.gain).toBeCloseTo(1.15 * 100 * 2)
		end)

		t.it("pays nothing for a clock that went backwards", function()
			local session = fresh()
			Game.place(session, "m", 3, 3, 1)
			local away = Game.collectAway(session, NOW - 999)
			t.expect(away.gain).toBe(0)
			t.expect(away.seconds).toBe(0)
		end)
	end)

	t.describe("Game.buy", function()
		t.it("charges the price and puts the piece in the bag", function()
			local session = rich(100)
			local price = Game.price(session, "crystal") :: number
			local outcome = Game.buy(session, "crystal")
			t.expect(outcome.ok).toBe(true)
			t.expect(outcome.cost).toBe(price)
			t.expect(session.data.glow).toBe(100 - price)
			t.expect(session.data.bag.c1).toBe(1)
			t.expect((Game.price(session, "crystal") :: number) > price).toBe(true)
		end)

		t.it("refuses when the player cannot pay, and changes nothing", function()
			local session = rich(5)
			local before = TableUtil.deepCopy(session.data)
			local outcome = Game.buy(session, "crystal")
			t.expect(outcome.ok).toBe(false)
			t.expect(outcome.reason).toBe(Reason.cantAfford)
			t.expect(session.data).toEqual(before)
		end)

		t.it("refuses past the cap", function()
			local session = rich()
			local cap = Costs.cap("mirror", Balance.START_YARD)
			for _ = Balance.mirror.free + 1, cap do
				t.expect(Game.buy(session, "mirror").ok).toBe(true)
			end
			t.expect(Game.owned(session, "mirror")).toBe(cap)
			t.expect(Game.buy(session, "mirror").reason).toBe(Reason.cap)
		end)

		t.it("refuses pieces that are not unlocked yet", function()
			local session = rich()
			t.expect(Game.buy(session, "prism").reason).toBe(Reason.locked)
			t.expect(Game.buy(session, "lens").reason).toBe(Reason.locked)
			t.expect(Game.buy(session, "tunnel").reason).toBe(Reason.locked)
			t.expect(Game.buy(grown(7), "prism").ok).toBe(true)
			t.expect(Game.buy(grown(11), "tunnel").reason).toBe(Reason.locked)
		end)

		t.it("sells tunnels in pairs after a Sunrise", function()
			local session = grown(9, 1)
			t.expect(Game.buy(session, "tunnel").ok).toBe(true)
			t.expect(session.data.bag.t1).toBe(2)
			t.expect(Game.owned(session, "tunnel")).toBe(1)
			t.expect(Game.buy(session, "tunnel").ok).toBe(true)
			t.expect(session.data.bag.t2).toBe(2)
			t.expect(Game.buy(session, "tunnel").reason).toBe(Reason.cap)
		end)

		t.it("refuses anything that is not a kind", function()
			local session = rich()
			for _, kind in { "rock", "geode", "", 5, true, {}, "Crystal" } :: { any } do
				t.expect(Game.buy(session, kind).reason).toBe(Reason.badRequest)
			end
		end)
	end)

	t.describe("Game.place", function()
		t.it("refuses an occupied tile, a missing piece and tiles outside the yard", function()
			local session = fresh()
			t.expect(Game.place(session, "m", 3, 5, 0).reason).toBe(Reason.occupied)
			t.expect(Game.place(session, "l", 1, 1, 0).reason).toBe(Reason.noneInBag)
			t.expect(Game.place(session, "m", 6, 1, 0).reason).toBe(Reason.badTile)
			t.expect(Game.place(session, "m", 12, 1, 0).reason).toBe(Reason.badRequest)
			t.expect(Game.place(session, "m", 0, 1, 0).reason).toBe(Reason.badRequest)
			t.expect(Game.place(session, "m", 1.5, 1, 0).reason).toBe(Reason.badRequest)
			t.expect(Game.place(session, "m", "1", 1, 0).reason).toBe(Reason.badRequest)
			t.expect(Game.place(session, "m", 0 / 0, 1, 0).reason).toBe(Reason.badRequest)
			t.expect(Game.place(session, "zz", 1, 1, 0).reason).toBe(Reason.badRequest)
			t.expect(Game.place(session, nil, 1, 1, 0).reason).toBe(Reason.badRequest)
			t.expect(session.data.bag.m).toBe(Balance.mirror.free)
		end)

		t.it("refuses rocks and geodes", function()
			local session = grown(11)
			Game.buy(session, "crystal")
			local geode = session.terrain.geodes[1]
			t.expect(Game.place(session, "c1", geode.x, geode.y, 0).reason).toBe(Reason.badTile)
			local rockKey = next(session.terrain.rocks) :: number
			local x, y = BeamSim.xy(rockKey)
			t.expect(Game.place(session, "c1", x, y, 0).reason).toBe(Reason.badTile)
			t.expect(session.data.bag.c1).toBe(1)
		end)

		t.it("treats any orientation other than 1 as 0", function()
			local session = fresh()
			Game.place(session, "m", 1, 1, "sideways")
			t.expect(session.pieces[BeamSim.key(1, 1)]).toEqual({ kind = "mirror", o = 0 })
		end)
	end)

	t.describe("Game.buyAndPlace", function()
		t.it("buys and places in one step", function()
			local session = rich(100)
			local price = Game.price(session, "crystal") :: number
			local outcome = Game.buyAndPlace(session, "crystal", 2, 3, 0)
			t.expect(outcome.ok).toBe(true)
			t.expect(outcome.cost).toBe(price)
			t.expect(session.pieces[BeamSim.key(2, 3)]).toEqual({ kind = "crystal", tier = 1 })
			t.expect(session.data.bag.c1).toBeNil()
			t.expect(session.yardRate).toBeCloseTo(1.06)
		end)

		t.it("charges nothing when the tile cannot take a piece", function()
			local session = rich(100)
			t.expect(Game.buyAndPlace(session, "crystal", 3, 5, 0).reason).toBe(Reason.occupied)
			t.expect(Game.buyAndPlace(session, "crystal", 9, 9, 0).reason).toBe(Reason.badTile)
			t.expect(Game.buyAndPlace(session, "crystal", 99, 9, 0).reason).toBe(Reason.badRequest)
			t.expect(Game.buyAndPlace(session, "boulder", 1, 1, 0).reason).toBe(Reason.badRequest)
			t.expect(session.data.glow).toBe(100)
		end)

		t.it("places one end of a new tunnel and keeps the other", function()
			local session = grown(9, 1)
			t.expect(Game.buyAndPlace(session, "tunnel", 1, 1, 0).ok).toBe(true)
			t.expect(session.pieces[BeamSim.key(1, 1)]).toEqual({ kind = "tunnel", id = 1 })
			t.expect(session.data.bag.t1).toBe(1)
		end)
	end)

	t.describe("Game.move, flip, pickUp, clear", function()
		t.it("moves a piece to an empty tile", function()
			local session = fresh()
			t.expect(Game.move(session, 3, 5, 2, 3).ok).toBe(true)
			t.expect(session.data.layout).toBe("c1@2,3")
			t.expect(session.yardRate).toBeCloseTo(1.06)
		end)

		t.it("swaps two pieces", function()
			local session = fresh()
			Game.place(session, "m", 3, 3, 1)
			t.expect(Game.move(session, 3, 3, 3, 5).ok).toBe(true)
			t.expect(session.data.layout).toBe("c1@3,3;m1@3,5")
		end)

		t.it("refuses an empty source, a bad target, and does nothing for the same tile", function()
			local session = fresh()
			t.expect(Game.move(session, 1, 1, 2, 2).reason).toBe(Reason.empty)
			t.expect(Game.move(session, 3, 5, 8, 8).reason).toBe(Reason.badTile)
			t.expect(Game.move(session, 3, 5, 3, "x").reason).toBe(Reason.badRequest)
			t.expect(Game.move(session, 3, 5, 3, 5).ok).toBe(true)
			t.expect(session.data.layout).toBe("c1@3,5")
		end)

		t.it("flips mirrors only", function()
			local session = fresh()
			Game.place(session, "m", 3, 3, 0)
			t.expect(session.yardRate).toBe(0)
			t.expect(Game.flip(session, 3, 3).ok).toBe(true)
			t.expect(session.yardRate > 0).toBe(true)
			t.expect(Game.flip(session, 3, 5).reason).toBe(Reason.notFlippable)
			t.expect(Game.flip(session, 1, 1).reason).toBe(Reason.empty)
		end)

		t.it("picks a piece up into the bag", function()
			local session = fresh()
			t.expect(Game.pickUp(session, 3, 5).ok).toBe(true)
			t.expect(session.data.layout).toBe("")
			t.expect(session.data.bag.c1).toBe(1)
			t.expect(Game.pickUp(session, 3, 5).reason).toBe(Reason.empty)
		end)

		t.it("clears the yard into the bag without losing anything", function()
			local session = rich()
			Game.place(session, "m", 3, 3, 1)
			Game.buyAndPlace(session, "crystal", 1, 1, 0)
			Game.upgrade(session, 1, 1)
			t.expect(Game.clear(session).ok).toBe(true)
			t.expect(session.data.layout).toBe("")
			t.expect(session.data.bag).toEqual({ m = Balance.mirror.free, c1 = 1, c2 = 1 })
			t.expect(session.yardRate).toBe(0)
		end)
	end)

	t.describe("Game.upgrade", function()
		t.it("raises a crystal one tier for its price", function()
			local session = rich(1000)
			local outcome = Game.upgrade(session, 3, 5)
			t.expect(outcome.ok).toBe(true)
			t.expect(outcome.cost).toBe(Costs.upgrade(1))
			t.expect(session.data.glow).toBe(1000 - (Costs.upgrade(1) :: number))
			t.expect(session.data.layout).toBe("c2@3,5")
		end)

		t.it("lifts geodes along with the crystals that are lit", function()
			local session = rich()
			local geode = session.terrain.geodes[1]
			Game.place(session, "m", geode.x, 3, 1)
			Game.move(session, 3, 5, 2, 3)
			local before = session.result.pay[geode.key]
			t.expect(before > 0).toBe(true)
			Game.upgrade(session, 2, 3)
			local ratio = Balance.crystalRate[2] / Balance.crystalRate[1]
			t.expect(session.result.pay[geode.key]).toBeCloseTo(before * ratio)
		end)

		t.it("stops at the top tier", function()
			local session = rich()
			for _ = 1, Balance.MAX_TIER - 1 do
				t.expect(Game.upgrade(session, 3, 5).ok).toBe(true)
			end
			t.expect(Game.upgrade(session, 3, 5).reason).toBe(Reason.maxTier)
			t.expect(session.data.layout).toBe(`c{Balance.MAX_TIER}@3,5`)
		end)

		t.it("refuses what is not a crystal, and what the player cannot pay for", function()
			local session = fresh()
			Game.place(session, "m", 1, 1, 0)
			t.expect(Game.upgrade(session, 1, 1).reason).toBe(Reason.notCrystal)
			t.expect(Game.upgrade(session, 2, 2).reason).toBe(Reason.empty)
			t.expect(Game.upgrade(session, 3, 5).reason).toBe(Reason.cantAfford)
		end)
	end)

	t.describe("Game.upgradePrice", function()
		t.it("is the price Game.upgrade charges, tier by tier", function()
			local session = rich()
			for tier = 1, Balance.MAX_TIER - 1 do
				local price = Game.upgradePrice(session, 3, 5)
				t.expect(price).toBe(Costs.upgrade(tier))
				local outcome = Game.upgrade(session, 3, 5)
				t.expect(outcome.ok).toBe(true)
				t.expect(outcome.cost).toBe(price)
			end
		end)

		t.it("is nil at the top tier, on a piece that is not a crystal, on an empty tile and on junk", function()
			local session = rich()
			for _ = 1, Balance.MAX_TIER - 1 do
				Game.upgrade(session, 3, 5)
			end
			t.expect(Game.upgradePrice(session, 3, 5)).toBe(nil)
			Game.place(session, "m", 1, 1, 0)
			t.expect(Game.upgradePrice(session, 1, 1)).toBe(nil)
			t.expect(Game.upgradePrice(session, 2, 2)).toBe(nil)
			t.expect(Game.upgradePrice(session, 0, 1)).toBe(nil)
			t.expect(Game.upgradePrice(session, 0 / 0, 1)).toBe(nil)
			t.expect(Game.upgradePrice(session, "3", 5)).toBe(nil)
			t.expect(Game.upgradePrice(session, 3.5, 5)).toBe(nil)
		end)

		t.it("changes nothing", function()
			local session = rich(1000)
			local before = TableUtil.deepCopy(session.data)
			Game.upgradePrice(session, 3, 5)
			t.expect(session.data).toEqual(before)
		end)
	end)

	t.describe("Game.expand", function()
		t.it("grows the yard for its price", function()
			local session = rich(1000)
			local outcome = Game.expand(session)
			t.expect(outcome.ok).toBe(true)
			t.expect(outcome.cost).toBe(Balance.expandCost[6])
			t.expect(session.data.yardSize).toBe(6)
			t.expect(session.data.glow).toBe(1000 - Balance.expandCost[6])
			t.expect(Game.place(session, "m", 6, 6, 0).ok).toBe(true)
		end)

		t.it("hands over a free prism when the yard reaches 7x7", function()
			local start = Balance.expandCost[6] + Balance.expandCost[7] + Balance.expandCost[8]
			local session = rich(start)
			t.expect(Game.expand(session).ok).toBe(true)
			t.expect(session.data.bag.p).toBeNil()
			t.expect(Game.owned(session, "prism")).toBe(0)

			local outcome = Game.expand(session)
			t.expect(outcome.ok).toBe(true)
			t.expect(outcome.cost).toBe(Balance.expandCost[7])
			t.expect(session.data.yardSize).toBe(7)
			t.expect(session.data.bag.p).toBe(1)
			t.expect(Game.owned(session, "prism")).toBe(1)
			-- Nothing but the expansions was charged, and the gift can be placed at once.
			t.expect(session.data.glow).toBe(Balance.expandCost[8])
			t.expect(Game.place(session, "p", 7, 7, 0).ok).toBe(true)
			t.expect(Game.check(session)).toBeNil()
			-- A 7x7 yard holds one prism, so there is none to buy yet.
			t.expect(Game.buy(session, "prism").reason).toBe(Reason.cap)

			-- The next size gives nothing; the second prism is the first one with a price.
			t.expect(Game.expand(session).ok).toBe(true)
			t.expect(Game.owned(session, "prism")).toBe(1)
			t.expect(Game.price(session, "prism")).toBe(Balance.prism.baseCost)
			session.data.glow = Balance.prism.baseCost
			local bought = Game.buy(session, "prism")
			t.expect(bought.ok).toBe(true)
			t.expect(bought.cost).toBe(Balance.prism.baseCost)
			t.expect(session.data.glow).toBe(0)
			t.expect(Game.owned(session, "prism")).toBe(2)
			t.expect(Game.check(session)).toBeNil()
		end)

		t.it("gives the free prism through dispatch too, and again in the run after a Sunrise", function()
			local session = rich()
			t.expect(Game.dispatch(session, { type = "expand" }, NOW).ok).toBe(true)
			t.expect(Game.dispatch(session, { type = "expand" }, NOW).ok).toBe(true)
			t.expect(session.data.bag.p).toBe(1)

			session.data.runGlow = Balance.sunrise.threshold
			t.expect(Game.sunrise(session, 1, NOW).ok).toBe(true)
			t.expect(Game.owned(session, "prism")).toBe(0)
			session.data.glow = 1e15
			t.expect(Game.expand(session).ok).toBe(true)
			t.expect(Game.expand(session).ok).toBe(true)
			t.expect(session.data.yardSize).toBe(7)
			t.expect(session.data.bag.p).toBe(1)
			t.expect(Game.check(session)).toBeNil()
		end)

		t.it("never gives a piece the yard has no room for", function()
			-- Not a state play can reach: a prism already in the bag of a 6x6 yard.
			local data = Game.newData(1, NOW)
			data.glow = 1e15
			data.yardSize = 6
			data.bag.p = 1
			local session = Game.open(data)
			t.expect(Game.expand(session).ok).toBe(true)
			t.expect(Game.owned(session, "prism")).toBe(Costs.cap("prism", 7))
			t.expect(Game.check(session)).toBeNil()
		end)

		t.it("refuses when too expensive and at full size", function()
			t.expect(Game.expand(fresh()).reason).toBe(Reason.cantAfford)
			local session = rich()
			for _ = Balance.START_YARD + 1, Balance.MAX_YARD do
				t.expect(Game.expand(session).ok).toBe(true)
			end
			t.expect(Game.expand(session).reason).toBe(Reason.maxSize)
			t.expect(Game.check(session)).toBeNil()
		end)
	end)

	t.describe("Game stars", function()
		t.it("guarantees the first star and builds a streak", function()
			local session = fresh()
			local first = Game.catchStar(session, false)
			t.expect(first).toBe(Balance.star.firstReward)
			t.expect(session.data.glow).toBe(first)
			t.expect(session.data.runGlow).toBe(first)
			local second = Game.catchStar(session, false)
			t.expect(second).toBe(math.floor(Balance.star.minReward * (1 + Balance.star.streakStep) + 0.5))
			t.expect(session.data.starStreak).toBe(2)
			Game.missStar(session)
			t.expect(session.data.starStreak).toBe(0)
			t.expect(session.data.starsCaught).toBe(2)
		end)

		t.it("pays Time Skips at the base rate with owned multipliers only", function()
			local session = fresh()
			Game.place(session, "m", 3, 3, 1)
			local amount = Game.grantSeconds(session, 900, { doubleGlow = true, aurora = true })
			t.expect(amount).toBeCloseTo(1.15 * 900 * 2)
			t.expect(session.data.glow).toBeCloseTo(amount)
			t.expect(Game.grantSeconds(session, -50)).toBe(0)
		end)

		t.it("ignores nonsense grants", function()
			local session = fresh()
			Game.grant(session, -100)
			Game.grant(session, 0 / 0)
			Game.grant(session, math.huge)
			t.expect(session.data.glow).toBe(0)
		end)
	end)

	t.describe("Game Atlas", function()
		t.it("records a species after its geode has been lit long enough", function()
			local session = fresh()
			local geode = session.terrain.geodes[1]
			local id = tostring(geode.species)
			Game.settle(session, NOW + 100)
			t.expect(session.data.atlas[id]).toBeNil()

			Game.place(session, "m", geode.x, 3, 1)
			t.expect(session.result.pay[geode.key] ~= nil).toBe(true)
			local _, none = Game.settle(session, NOW + 400)
			t.expect(session.data.atlas[id]).toBe(300)
			t.expect(#none).toBe(0)
			local _, done = Game.settle(session, NOW + 700)
			t.expect(session.data.atlas[id]).toBe(Balance.atlas.seconds)
			t.expect(done).toEqual({ geode.species })
			local _, again = Game.settle(session, NOW + 900)
			t.expect(#again).toBe(0)
		end)

		t.it("does not count time away", function()
			local session = fresh()
			local geode = session.terrain.geodes[1]
			Game.place(session, "m", geode.x, 3, 1)
			Game.collectAway(session, NOW + 7200)
			t.expect(session.data.atlas[tostring(geode.species)]).toBeNil()
		end)

		t.it("pays 5% per completed page", function()
			local data = Game.newData(1, NOW)
			for species = 1, Balance.atlas.perPage do
				data.atlas[tostring(species)] = Balance.atlas.seconds
			end
			t.expect(Game.atlasPages(data)).toBe(1)
			data.atlas["1"] = Balance.atlas.seconds - 1
			t.expect(Game.atlasPages(data)).toBe(0)
			data.atlas["1"] = Balance.atlas.seconds
			local session = Game.open(data)
			Game.place(session, "m", 3, 3, 1)
			t.expect(session.baseRate).toBeCloseTo(1.15 * 1.05)
		end)
	end)

	t.describe("Game.sunrise", function()
		t.it("is refused until the run has earned enough", function()
			local session = rich()
			t.expect(Game.sunriseRays(session)).toBe(0)
			t.expect(Game.sunrise(session, 1, NOW).reason).toBe(Reason.notReady)
		end)

		t.it("trades the yard for Rays and a chosen new yard", function()
			local session = rich()
			Game.place(session, "m", 3, 3, 1)
			Game.expand(session)
			session.data.runGlow = Balance.sunrise.threshold * 9
			session.data.atlas["7"] = 123
			local offers = Game.yardOffers(session.data)
			local rays = Balance.sunrise.raysAtThreshold * 3
			t.expect(Game.sunriseRays(session)).toBe(rays)

			t.expect(Game.sunrise(session, 4, NOW + 50).reason).toBe(Reason.badRequest)
			t.expect(Game.sunrise(session, "1", NOW + 50).reason).toBe(Reason.badRequest)
			local outcome = Game.sunrise(session, 2, NOW + 50)
			t.expect(outcome.ok).toBe(true)
			local data = session.data
			t.expect(data.rays).toBe(rays)
			t.expect(data.sunrises).toBe(1)
			t.expect(data.glow).toBe(0)
			t.expect(data.runGlow).toBe(0)
			t.expect(data.yardSize).toBe(Balance.START_YARD)
			t.expect(data.yardSeed).toBe(offers[2].seed)
			t.expect(data.layout).toBe("")
			t.expect(data.bag).toEqual({ m = Balance.mirror.free, c1 = 1 })
			t.expect(data.atlas["7"]).toBe(123)
			t.expect(data.settledAt).toBe(NOW + 50)
			t.expect(session.terrain).toEqual(YardGen.generate(offers[2].seed))
			t.expect(Game.check(session)).toBeNil()
		end)

		t.it("offers yards that are fixed in advance and change after each Sunrise", function()
			local data = Game.newData(777, NOW)
			local first = Game.yardOffers(data)
			t.expect(#first).toBe(Balance.sunrise.yardChoices)
			t.expect(Game.yardOffers(data)).toEqual(first)
			t.expect(first[1].seed ~= first[2].seed and first[2].seed ~= first[3].seed).toBe(true)
			t.expect(#first[1].species).toBe(3)
			data.sunrises = 1
			t.expect(Game.yardOffers(data)[1].seed ~= first[1].seed).toBe(true)
			local other = Game.newData(778, NOW)
			t.expect(Game.yardOffers(other)[1].seed ~= first[1].seed).toBe(true)
		end)
	end)

	t.describe("Game.open repairs bad data", function()
		t.it("drops a layout that does not decode", function()
			local data = Game.newData(1, NOW)
			data.layout = "this is not a layout"
			local session = Game.open(data)
			t.expect(session.data.layout).toBe("")
			t.expect(Game.check(session)).toBeNil()
		end)

		t.it("returns pieces on illegal tiles to the bag", function()
			local data = Game.newData(1, NOW)
			local geode = YardGen.starter().geodes[1]
			data.layout = `c3@{geode.x},{geode.y};m0@9,9;c1@3,5`
			local session = Game.open(data)
			t.expect(session.data.layout).toBe("c1@3,5")
			t.expect(session.data.bag.c3).toBe(1)
			t.expect(session.data.bag.m).toBe(Balance.mirror.free + 1)
		end)

		t.it("cleans numbers, the bag and the atlas", function()
			local data = Game.newData(1, NOW) :: any
			data.glow = 0 / 0
			data.runGlow = -50
			data.rays = math.huge
			data.yardSize = 40
			data.bag = { m = 2, junk = 5, c1 = -1, l = 1.5, c4 = 1000, [7] = 3 }
			data.atlas = { ["3"] = 50, ["99"] = 50, abc = 5, ["4"] = -2, ["5"] = 1e9 }
			local session = Game.open(data)
			t.expect(session.data.glow).toBe(0)
			t.expect(session.data.runGlow).toBe(0)
			t.expect(session.data.rays).toBe(0)
			t.expect(session.data.yardSize).toBe(Balance.START_YARD)
			t.expect(session.data.bag).toEqual({ m = 2, c4 = 64 })
			t.expect(session.data.atlas).toEqual({ ["3"] = 50, ["5"] = Balance.atlas.seconds })
		end)

		t.it("copes with missing tables", function()
			local data = Game.newData(1, NOW) :: any
			data.bag = nil
			data.atlas = "nope"
			data.layout = nil
			local session = Game.open(data)
			t.expect(session.data.bag).toEqual({})
			t.expect(session.data.atlas).toEqual({})
			t.expect(session.data.layout).toBe("")
		end)
	end)

	t.describe("Game.bestOrientation", function()
		t.it("turns the starter's first mirror and prism towards the crystal", function()
			local session = fresh()
			-- The beam runs east along row 3; the crystal waits at (3,5), to the south.
			t.expect(Game.bestOrientation(session, "mirror", 3, 3)).toBe(1)
			t.expect(Game.bestOrientation(session, "prism", 3, 3)).toBe(1)
		end)

		t.it("picks 0 when 0 is better", function()
			local data = Game.newData(12345, NOW)
			data.layout = "c1@3,1"
			local session = Game.open(data)
			t.expect(Game.bestOrientation(session, "mirror", 3, 3)).toBe(0)
			t.expect(Game.bestOrientation(session, "prism", 3, 3)).toBe(0)
		end)

		t.it("picks 0 on a tie", function()
			local session = fresh()
			-- Neither way reaches the crystal, or the beam at all.
			t.expect(Game.bestOrientation(session, "mirror", 1, 1)).toBe(0)
			t.expect(Game.bestOrientation(session, "mirror", 5, 5)).toBe(0)
			t.expect(Game.bestOrientation(session, "mirror", 4, 3)).toBe(0)
		end)

		t.it("changes nothing", function()
			local session = rich()
			Game.place(session, "m", 4, 3, 1)
			local data = TableUtil.deepCopy(session.data)
			local pieces = TableUtil.deepCopy(session.pieces)
			local rate, bestRate = session.yardRate, session.data.bestRate
			for y = 0, 6 do
				for x = 0, 6 do
					Game.bestOrientation(session, "mirror", x, y)
					Game.bestOrientation(session, "prism", x, y)
				end
			end
			t.expect(session.data).toEqual(data)
			t.expect(session.pieces).toEqual(pieces)
			t.expect(session.yardRate).toBe(rate)
			t.expect(session.data.bestRate).toBe(bestRate)
			t.expect(Game.check(session)).toBeNil()
		end)

		t.it("answers 0 for a tile that cannot take the piece, and for junk", function()
			local session = fresh()
			local nan = 0 / 0
			t.expect(Game.bestOrientation(session, "mirror", 3, 5)).toBe(0) -- the crystal is there
			t.expect(Game.bestOrientation(session, "mirror", 6, 3)).toBe(0) -- outside the 5x5 yard
			t.expect(Game.bestOrientation(session, "mirror", 0, 3)).toBe(0)
			local junk: { { any } } = {
				{ "crystal", 3, 3 },
				{ "lens", 3, 3 },
				{ nil, 3, 3 },
				{ 7, 3, 3 },
				{ "mirror", nan, 3 },
				{ "mirror", 3, nan },
				{ "mirror", 2.5, 3 },
				{ "mirror", math.huge, 3 },
				{ "mirror", "3", 3 },
				{ "mirror", nil, nil },
			}
			for _, args in junk do
				t.expect(Game.bestOrientation(session, args[1], args[2], args[3])).toBe(0)
			end
			for key in YardGen.starter().rocks do
				local x, y = BeamSim.xy(key)
				t.expect(Game.bestOrientation(session, "mirror", x, y)).toBe(0)
			end
		end)
	end)

	t.describe("Game.dispatch", function()
		t.it("refuses the chunk 2 junk without throwing or changing anything", function()
			local session = fresh()
			local before = TableUtil.deepCopy(session.data)
			local nan = 0 / 0
			local junk: { any } = {
				42,
				{},
				{ type = "place", code = "zz", x = 3, y = 3, o = 1 },
				{ type = "place", code = "m", x = nan, y = 3, o = 1 },
				{ type = "place", code = "m", x = 3, y = nan, o = 1 },
				{ type = "flip", x = nan, y = nan },
				{ type = "place", kind = "mirror", x = nan, y = 3 },
				{ type = "move", x = 3, y = 5, toX = nan, toY = 5 },
			}
			for _, action in junk do
				local outcome = Game.dispatch(session, action, NOW)
				t.expect(outcome.ok).toBe(false)
				t.expect(outcome.reason).toBe(Reason.badRequest)
			end
			t.expect(Game.dispatch(session, nil, NOW).reason).toBe(Reason.badRequest)
			t.expect(session.data).toEqual(before)
		end)

		t.it("routes every action type", function()
			local session = rich()
			t.expect(Game.dispatch(session, { type = "place", code = "m", x = 3, y = 3, o = 1 }, NOW).ok).toBe(true)
			t.expect(Game.dispatch(session, { type = "place", kind = "crystal", x = 1, y = 3 }, NOW).ok).toBe(true)
			t.expect(Game.dispatch(session, { type = "buy", kind = "mirror" }, NOW).ok).toBe(true)
			t.expect(Game.dispatch(session, { type = "move", x = 1, y = 3, toX = 2, toY = 3 }, NOW).ok).toBe(true)
			t.expect(Game.dispatch(session, { type = "flip", x = 3, y = 3 }, NOW).ok).toBe(true)
			t.expect(Game.dispatch(session, { type = "upgrade", x = 2, y = 3 }, NOW).ok).toBe(true)
			t.expect(Game.dispatch(session, { type = "pickup", x = 2, y = 3 }, NOW).ok).toBe(true)
			t.expect(Game.dispatch(session, { type = "expand" }, NOW).ok).toBe(true)
			t.expect(Game.dispatch(session, { type = "clear" }, NOW).ok).toBe(true)
			t.expect(Game.dispatch(session, { type = "sunrise", choice = 1 }, NOW).reason).toBe(Reason.notReady)
			t.expect(Game.check(session)).toBeNil()
		end)

		t.it("refuses anything malformed", function()
			local session = rich()
			local bad: { any } = {
				false,
				42,
				"place",
				{},
				{ type = "dance" },
				{ type = 7 },
				{ type = "place" },
				{ type = "place", code = {}, x = 1, y = 1 },
				{ type = "move", x = 1 },
				{ type = "buy" },
				{ type = "upgrade", x = "a", y = "b" },
			}
			local before = TableUtil.deepCopy(session.data)
			for _, action in bad do
				local outcome = Game.dispatch(session, action, NOW)
				t.expect(outcome.ok).toBe(false)
				t.expect(outcome.reason).toBe(Reason.badRequest)
			end
			t.expect(Game.dispatch(session, nil, NOW).ok).toBe(false)
			t.expect(session.data).toEqual(before)
		end)
	end)

	t.describe("Game under random play", function()
		t.it("stays legal through thousands of random and hostile actions", function()
			local rng = Rng.new(20261215)
			local kinds: { any } = { "crystal", "mirror", "prism", "lens", "tunnel", "rock", 3, nil }
			local codes: { any } = { "m", "p", "l", "c1", "c2", "c5", "t1", "t2", "x", "", 9 }
			-- Clearing and Sunrise are rare so yards get full enough to exercise everything else.
			local types = {
				{ item = "place", weight = 30 },
				{ item = "buy", weight = 10 },
				{ item = "move", weight = 20 },
				{ item = "flip", weight = 10 },
				{ item = "pickup", weight = 6 },
				{ item = "upgrade", weight = 15 },
				{ item = "expand", weight = 6 },
				{ item = "clear", weight = 1 },
				{ item = "sunrise", weight = 2 },
			}
			local succeeded: { [string]: number } = {}

			for run = 1, 12 do
				local session = Game.open(Game.newData(run * 31, NOW))
				local now = NOW
				for _ = 1, 500 do
					now += rng:nextInt(0, 20)
					Game.settle(session, now, { aurora = rng:chance(0.2) })
					if rng:chance(0.3) then
						Game.grant(session, 10 ^ rng:nextRange(0, 12))
					end
					local function coordinate(): any
						local roll = rng:nextNumber()
						if roll < 0.9 then
							return rng:nextInt(1, session.data.yardSize)
						elseif roll < 0.95 then
							return rng:nextInt(-2, 14)
						end
						return rng:pick({ 0.5, "3", 0 / 0, math.huge } :: { any })
					end
					local action: any = {
						type = rng:weighted(types),
						x = coordinate(),
						y = coordinate(),
						toX = coordinate(),
						toY = coordinate(),
						o = rng:nextInt(0, 2),
						choice = rng:nextInt(0, 4),
					}
					if rng:chance(0.5) then
						action.code = rng:pick(codes)
					else
						action.kind = rng:pick(kinds)
					end

					local glowBefore = session.data.glow
					local outcome = Game.dispatch(session, action, now)
					if outcome.ok then
						succeeded[action.type] = (succeeded[action.type] or 0) + 1
					end
					if outcome.ok and action.type ~= "sunrise" then
						t.expect(session.data.glow).toBe(glowBefore - (outcome.cost or 0))
					elseif not outcome.ok then
						t.expect(session.data.glow).toBe(glowBefore)
						t.expect(type(outcome.reason)).toBe("string")
					end
					local problem = Game.check(session)
					if problem ~= nil then
						error(`run {run}: {problem} after {action.type}`)
					end
				end
				-- Whatever happened, the saved form reopens to the same yard.
				local reopened = Game.open(TableUtil.deepCopy(session.data))
				t.expect(reopened.yardRate).toBe(session.yardRate)
				t.expect(Layout.encode(reopened.pieces)).toBe(session.data.layout)
			end
			-- The test is only worth something if every kind of action actually went through.
			for _, entry in types do
				t.expect((succeeded[entry.item] or 0) >= 10).toBe(true)
			end
		end)
	end)
	t.describe("Game boards (Round Toy Contract 3.3)", function()
		local SPEC = { seed = 100003, rockDensity = 0.11, entrySide = "W", entryIndex = 4 }

		local function boardData(board: any): Game.Data
			local data = Game.newData(0, NOW)
			data.layout = ""
			data.bag = { m = 5, c1 = 4 }
			data.yardSize = 5
			data.yardSeed = 4242
			data.board = board
			return data
		end

		t.it("plays on the board's terrain and sets yardSeed to its seed", function()
			local session = Game.open(boardData(table.clone(SPEC)))
			t.expect(session.data.board).toEqual(SPEC)
			t.expect(session.data.yardSeed).toBe(SPEC.seed)
			t.expect(session.terrain).toBe(YardGen.board(SPEC))
			t.expect(Game.check(session)).toBeNil()
		end)

		t.it("drops a junk board and falls back to the terrain of yardSeed", function()
			for _, junk in
				{
					"board",
					{ seed = "100003", rockDensity = 0.11, entrySide = "W", entryIndex = 4 },
					{ seed = 100003, rockDensity = 0 / 0, entrySide = "W", entryIndex = 4 },
					{ seed = 100003, rockDensity = 0.11, entrySide = "E", entryIndex = 4 },
					{ seed = 100003, rockDensity = 0.11, entrySide = "W", entryIndex = 9 },
				}
			do
				local session = Game.open(boardData(junk))
				t.expect(session.data.board).toBeNil()
				t.expect(session.data.yardSeed).toBe(4242)
				t.expect(session.terrain).toEqual(YardGen.generate(4242))
				t.expect(Game.check(session)).toBeNil()
			end
		end)

		t.it("keeps Game.check nil through 200 random round actions on a board", function()
			local session = Game.open(boardData(table.clone(SPEC)))
			local rng = Rng.new(31337)
			local kinds = { "place", "place", "move", "flip", "pickup" }
			local codes = { "m", "c1" }
			for step = 1, 200 do
				local kind = kinds[rng:nextInt(1, #kinds)]
				local action: { [string]: any } = { type = kind, x = rng:nextInt(0, 6), y = rng:nextInt(0, 6) }
				if kind == "place" then
					action.code = codes[rng:nextInt(1, 2)]
					action.o = rng:nextInt(0, 1)
				elseif kind == "move" then
					action.toX = rng:nextInt(0, 6)
					action.toY = rng:nextInt(0, 6)
				end
				Game.dispatch(session, action, NOW + step)
				local problem = Game.check(session)
				if problem ~= nil then
					error(`step {step} ({kind}): {problem}`)
				end
			end
			t.expect(session.data.board).toEqual(SPEC)
		end)

		t.it("clears the board at Sunrise", function()
			local session = Game.open(boardData(table.clone(SPEC)))
			session.data.glow = 1e15
			session.data.runGlow = Balance.sunrise.threshold * 9
			local offers = Game.yardOffers(session.data)
			t.expect(Game.sunrise(session, 1, NOW + 10).ok).toBe(true)
			t.expect(session.data.board).toBeNil()
			t.expect(session.data.yardSeed).toBe(offers[1].seed)
			t.expect(session.terrain).toEqual(YardGen.generate(offers[1].seed))
			t.expect(Game.check(session)).toBeNil()
		end)
	end)
end
