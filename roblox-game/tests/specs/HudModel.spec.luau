--!strict
local Costs = require("../../src/shared/Logic/Costs")
local Game = require("../../src/shared/Logic/Game")
local HudModel = require("../../src/shared/Logic/HudModel")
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
end
