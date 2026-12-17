--!strict
local Balance = require("../../src/shared/Config/Balance")
local BoardPool = require("../../src/shared/Config/BoardPool")
local Costs = require("../../src/shared/Logic/Costs")
local Game = require("../../src/shared/Logic/Game")
local HudModel = require("../../src/shared/Logic/HudModel")
local Round = require("../../src/shared/Logic/Round")
local TestKit = require("../lib/TestKit")

-- The starter yard: c1@3,5 placed, three free mirrors in the bag, no Glow.
local function starter(): Game.Session
	return Game.open(Game.newData(1, 1000))
end

return function(t: TestKit.TestKit)
	t.describe("HudModel.tray", function()
		t.it("shows the bag's free mirrors as usable with no Glow", function()
			local tray = HudModel.tray(starter(), "mirror", 0)
			t.expect(tray.inBag).toBe(3)
			t.expect(tray.owned).toBe(3)
			t.expect(tray.cap).toBe(Costs.cap("mirror", 5))
			t.expect(tray.price).toBe(Costs.piece("mirror", 3))
			t.expect(tray.affordable).toBe(false)
			t.expect(tray.usable).toBe(true)
		end)

		t.it("greys the crystal until Glow reaches its price, judged with the Glow it is given", function()
			local session = starter()
			local price = Game.price(session, "crystal") :: number
			t.expect(price).toBe(12)
			t.expect(HudModel.tray(session, "crystal", price - 0.01).usable).toBe(false)
			t.expect(HudModel.tray(session, "crystal", price).usable).toBe(true)
			-- session.data.glow plays no part: only the value passed in counts.
			session.data.glow = 1e9
			t.expect(HudModel.tray(session, "crystal", 0).usable).toBe(false)
		end)

		t.it("greys a kind at the cap even when Glow would pay, unless the bag holds one", function()
			local session = starter()
			local cap = Costs.cap("crystal", session.data.yardSize)
			session.data.bag.c1 = cap - 1 -- with the placed one, exactly the cap
			local full = HudModel.tray(session, "crystal", 1e12)
			t.expect(full.atCap).toBe(true)
			t.expect(full.usable).toBe(true)
			-- Now place them all: still at the cap, and nothing left in the bag.
			for y = 1, 5 do
				for x = 1, 5 do
					if (session.data.bag.c1 or 0) > 0 then
						Game.place(session, "c1", x, y, 0)
					end
				end
			end
			t.expect(Game.owned(session, "crystal")).toBe(cap)
			local capped = HudModel.tray(session, "crystal", 1e12)
			t.expect(capped.atCap).toBe(true)
			t.expect(capped.inBag).toBe(0)
			t.expect(capped.usable).toBe(false)
		end)

		t.it("follows the price after a purchase", function()
			local session = starter()
			session.data.glow = 100
			t.expect(Game.buy(session, "crystal").ok).toBe(true)
			local tray = HudModel.tray(session, "crystal", 0)
			t.expect(tray.owned).toBe(2)
			t.expect(tray.inBag).toBe(1)
			t.expect(tray.price).toBe(Costs.piece("crystal", 2))
			t.expect(tray.usable).toBe(true)
		end)
	end)

	t.describe("HudModel.bar", function()
		t.it("is nil with no selection or an empty tile", function()
			local session = starter()
			t.expect(HudModel.bar(session, nil, nil, 0)).toBeNil()
			t.expect(HudModel.bar(session, 1, 1, 0)).toBeNil()
		end)

		t.it("offers Upgrade with the price for a crystal, greyed until Glow pays it", function()
			local session = starter()
			local bar = HudModel.bar(session, 3, 5, 0) :: HudModel.Bar
			t.expect(bar.kind).toBe("crystal")
			t.expect(bar.upgrade).toBe(true)
			t.expect(bar.upgradePrice).toBe(Costs.upgrade(1))
			t.expect(bar.canUpgrade).toBe(false)
			local paid = HudModel.bar(session, 3, 5, Costs.upgrade(1) :: number) :: HudModel.Bar
			t.expect(paid.canUpgrade).toBe(true)
		end)

		t.it("offers no Upgrade for a mirror", function()
			local session = starter()
			t.expect(Game.place(session, "m", 3, 3, 1).ok).toBe(true)
			local bar = HudModel.bar(session, 3, 3, 1e12) :: HudModel.Bar
			t.expect(bar.kind).toBe("mirror")
			t.expect(bar.upgrade).toBe(false)
			t.expect(bar.upgradePrice).toBeNil()
			t.expect(bar.canUpgrade).toBe(false)
		end)
	end)

	t.describe("HudModel texts", function()
		t.it("never shows more Glow than there is", function()
			t.expect(HudModel.glowText(12.65)).toBe("12.6")
			t.expect(HudModel.glowText(11.99)).toBe("11.9")
			t.expect(HudModel.glowText(12)).toBe("12")
			t.expect(HudModel.glowText(999.99)).toBe("999.9")
			t.expect(HudModel.glowText(12345.9)).toBe("12,345")
			t.expect(HudModel.glowText(0 / 0)).toBe("0")
			t.expect(HudModel.glowText(-3)).toBe("0")
		end)

		t.it("writes the rate per second", function()
			t.expect(HudModel.rateText(1.15)).toBe("1.15/s")
			t.expect(HudModel.rateText(0)).toBe("0/s")
		end)

		t.it("pops the signed difference, and nothing when the rate did not change", function()
			t.expect(HudModel.popText(0, 1.15)).toBe("+1.15")
			t.expect(HudModel.popText(1.15, 0)).toBe("-1.15")
			t.expect(HudModel.popText(1.15, 1.15)).toBeNil()
			t.expect(HudModel.popText(1, 1 + 1e-9)).toBeNil()
		end)
	end)
	t.describe("HudModel round (Round Toy R1)", function()
		local board = BoardPool.byRecipe("tight5")[1]
		local OPEN = 5000
		local function opened(): (Round.Round, Round.View)
			local round = Round.open(board, OPEN)
			return round, Round.view(round)
		end

		t.it("playVisible: at 40 lifetime Glow, or after one round", function()
			t.expect(Balance.round.playAfterGlow).toBe(40)
			t.expect(HudModel.playVisible(39.9, 0)).toBe(false)
			t.expect(HudModel.playVisible(40, 0)).toBe(true)
			t.expect(HudModel.playVisible(0, 1)).toBe(true)
		end)

		t.it("counts 3, 2, 1 during the countdown and shows the full length", function()
			local round, view = opened()
			local at0 = HudModel.round(board, view, round.session, OPEN)
			t.expect(at0.phase).toBe("countdown")
			t.expect(at0.count).toBe(3)
			t.expect(at0.timerText).toBe("2:00")
			t.expect(HudModel.round(board, view, round.session, OPEN + 1.5).count).toBe(2)
			t.expect(HudModel.round(board, view, round.session, OPEN + 2.999).count).toBe(1)
			local live = HudModel.round(board, view, round.session, view.startsAt)
			t.expect(live.phase).toBe("live")
			t.expect(live.count).toBe(nil)
			t.expect(live.seconds).toBe(120)
		end)

		t.it("turns the timer gold in the last 15 s and reads 0:00 at the end", function()
			local round, view = opened()
			t.expect(HudModel.round(board, view, round.session, view.endsAt - 15.1).gold).toBe(false)
			local late = HudModel.round(board, view, round.session, view.endsAt - 15)
			t.expect(late.gold).toBe(true)
			t.expect(late.timerText).toBe("0:15")
			t.expect(HudModel.round(board, view, round.session, view.endsAt - 0.4).timerText).toBe("0:01")
			local over = HudModel.round(board, view, round.session, view.endsAt)
			t.expect(over.phase).toBe("over")
			t.expect(over.timerText).toBe("0:00")
			t.expect(over.gold).toBe(false)
		end)

		t.it("shows live points from the mirror, the server's best, the pace line and the tray", function()
			local round, view = opened()
			local start = HudModel.round(board, view, round.session, view.startsAt)
			t.expect(start.points).toBe(0)
			t.expect(start.best).toBe(0)
			t.expect(start.ghost).toBe(0)
			t.expect(start.mirrors).toBe(Balance.round.recipes.tight5.tray.m)
			t.expect(start.crystals).toBe(Balance.round.recipes.tight5.tray.c1)
			local full = HudModel.round(board, view, round.session, view.endsAt - 1)
			t.expect(full.ghost).toBe(board.silver)
			t.expect(full.ticks.sun).toBe(Balance.round.sun / Balance.round.scaleMax)
			t.expect(full.ticks.bronze).toBe(board.bronze / Balance.round.scaleMax)
			-- A crystal from the bag: the mirror's points follow Round.pointsOf of its rate.
			local outcome = Round.act(round, { type = "place", code = "c1", x = 3, y = 2 }, view.startsAt + 1)
			t.expect(outcome.ok).toBe(true)
			local after = HudModel.round(board, Round.view(round), round.session, view.startsAt + 1)
			t.expect(after.points).toBe(Round.pointsOf(board, round.session.yardRate))
			t.expect(after.best).toBe(Round.points(round))
			t.expect(after.crystals).toBe(Balance.round.recipes.tight5.tray.c1 - 1)
		end)

		t.it("medalOf is Round.medalOf, and the points pop shows whole points", function()
			for _, points in { 0, board.bronze - 1, board.bronze, board.silver, 850, 999, 1000, 1200 } do
				t.expect(HudModel.medalOf(board, points)).toBe(Round.medalOf(board, points))
			end
			t.expect(HudModel.pointsPopText(0, 120)).toBe("+120")
			t.expect(HudModel.pointsPopText(500, 455)).toBe("-45")
			t.expect(HudModel.pointsPopText(300, 300)).toBe(nil)
		end)
	end)

	t.describe("HudModel polish pass 1", function()
		t.it("trayProgress: Glow as a share of the price, clamped to 0..1", function()
			local tray = HudModel.tray(starter(), "crystal", 0)
			local price = tray.price :: number
			t.expect(price).toBe(12)
			t.expect(HudModel.trayProgress(tray, 0)).toBe(0)
			t.expect(HudModel.trayProgress(tray, price / 2)).toBe(0.5)
			t.expect(HudModel.trayProgress(tray, price)).toBe(1)
			t.expect(HudModel.trayProgress(tray, price * 10)).toBe(1)
			t.expect(HudModel.trayProgress(tray, -5)).toBe(0)
			t.expect(HudModel.trayProgress(tray, 0 / 0)).toBe(0)
		end)

		t.it("trayProgress: a kind with no price is full", function()
			local unknown: HudModel.Tray = {
				kind = "nonsense",
				price = nil,
				owned = 0,
				cap = 0,
				inBag = 0,
				atCap = true,
				affordable = false,
				usable = false,
			}
			t.expect(HudModel.trayProgress(unknown, 0)).toBe(1)
			t.expect(HudModel.trayProgress(unknown, 1e9)).toBe(1)
		end)

		t.it("homecomingText: nothing under 1 Glow, else + HudModel.number of the whole gain", function()
			t.expect(HudModel.homecomingText(10, 10)).toBeNil()
			t.expect(HudModel.homecomingText(10, 10.99)).toBeNil()
			t.expect(HudModel.homecomingText(10, 5)).toBeNil()
			t.expect(HudModel.homecomingText(0, 0 / 0)).toBeNil()
			t.expect(HudModel.homecomingText(10, 11)).toBe("+1")
			t.expect(HudModel.homecomingText(0.4, 12.4)).toBe("+12")
			t.expect(HudModel.homecomingText(0, 12.4)).toBe("+12")
			t.expect(HudModel.homecomingText(0, 136.18)).toBe("+136")
			t.expect(HudModel.homecomingText(0, 1.99)).toBe("+1")
			t.expect(HudModel.homecomingText(11.5, 218.5)).toBe("+207")
			t.expect(HudModel.homecomingText(0, 1500)).toBe("+1.5K")
		end)

		t.it("homecomingText floors the gain, never rounds it up (lead decision: +12 for 12.4)", function()
			-- The pop names the whole Glow earned: 12.4 and 12.99 both read "+12", never "+12.4" or "+13".
			t.expect(HudModel.homecomingText(0, 12.4)).toBe("+12")
			t.expect(HudModel.homecomingText(100, 112.4)).toBe("+12")
			t.expect(HudModel.homecomingText(0, 12.5)).toBe("+12")
			t.expect(HudModel.homecomingText(0, 12.99)).toBe("+12")
			t.expect(HudModel.homecomingText(0, 13)).toBe("+13")
		end)
	end)
end
