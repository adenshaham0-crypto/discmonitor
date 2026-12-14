--!strict
local TestKit = require("../lib/TestKit")
local Balance = require("../../src/shared/Config/Balance")
local Costs = require("../../src/shared/Logic/Costs")

return function(t: TestKit.TestKit)
	t.describe("Costs.piece", function()
		t.it("prices crystals by how many are owned", function()
			t.expect(Costs.piece("crystal", 0)).toBe(10)
			t.expect(Costs.piece("crystal", 1)).toBe(12)
			t.expect(Costs.piece("crystal", 10)).toBe(52)
		end)

		t.it("prices mirrors from the first one past the free ones", function()
			local free = Balance.mirror.free
			t.expect(Costs.piece("mirror", free)).toBe(25)
			t.expect(Costs.piece("mirror", free + 1)).toBe(40)
			t.expect(Costs.piece("mirror", 0)).toBe(25)
		end)

		t.it("prices prisms, lenses and tunnels", function()
			t.expect(Costs.piece("prism", 0)).toBe(Balance.prism.baseCost)
			t.expect(Costs.piece("prism", 2)).toBe(Balance.prism.baseCost * Balance.prism.growth ^ 2)
			t.expect(Costs.piece("lens", 1)).toBe(Balance.lens.baseCost * Balance.lens.growth)
			t.expect(Costs.piece("tunnel", 1)).toBe(Balance.tunnel.baseCost * Balance.tunnel.growth)
		end)

		t.it("always rises, is a whole number, and treats a negative count as zero", function()
			for _, kind in Costs.KINDS do
				local previous = 0
				for owned = 0, 30 do
					local price = Costs.piece(kind, owned) :: number
					t.expect(price % 1).toBe(0)
					t.expect(price >= previous).toBe(true)
					previous = price
				end
				t.expect(Costs.piece(kind, -5)).toBe(Costs.piece(kind, 0))
			end
		end)

		t.it("returns nil for an unknown kind", function()
			t.expect(Costs.piece("rock", 0)).toBeNil()
			t.expect(Costs.piece("", 0)).toBeNil()
		end)
	end)

	t.describe("Costs.upgrade and Costs.expand", function()
		t.it("has a price for every tier but the last", function()
			for tier = 1, Balance.MAX_TIER - 1 do
				t.expect((Costs.upgrade(tier) :: number) > 0).toBe(true)
			end
			t.expect(Costs.upgrade(Balance.MAX_TIER)).toBeNil()
			t.expect(Costs.upgrade(0)).toBeNil()
		end)

		t.it("makes every tier cost more than the one before", function()
			for tier = 2, Balance.MAX_TIER - 1 do
				t.expect((Costs.upgrade(tier) :: number) > (Costs.upgrade(tier - 1) :: number)).toBe(true)
			end
		end)

		t.it("has a price for every expansion but the last", function()
			for size = Balance.START_YARD, Balance.MAX_YARD - 1 do
				t.expect((Costs.expand(size) :: number) > 0).toBe(true)
			end
			t.expect(Costs.expand(Balance.MAX_YARD)).toBeNil()
		end)
	end)

	t.describe("Costs.cap and Costs.unlocked", function()
		t.it("never shrinks as the yard grows", function()
			for _, kind in Costs.KINDS do
				for size = Balance.START_YARD + 1, Balance.MAX_YARD do
					t.expect(Costs.cap(kind, size) >= Costs.cap(kind, size - 1)).toBe(true)
				end
			end
		end)

		t.it("always leaves room for every allowed piece", function()
			for size = Balance.START_YARD, Balance.MAX_YARD do
				local pieces = 0
				for _, kind in Costs.KINDS do
					pieces += Costs.cap(kind, size) * (if kind == "tunnel" then 2 else 1)
				end
				-- Worst case terrain: the densest rocks allowed plus three geodes.
				local open = size * size - math.ceil(0.3 * size * size) - 3
				t.expect(pieces <= open).toBe(true)
			end
		end)

		t.it("is zero outside the yard sizes that exist", function()
			t.expect(Costs.cap("mirror", 4)).toBe(0)
			t.expect(Costs.cap("mirror", 12)).toBe(0)
			t.expect(Costs.cap("rock", 5)).toBe(0)
		end)

		t.it("locks prisms and lenses by size and tunnels by Sunrise", function()
			t.expect(Costs.unlocked("mirror", 5, 0)).toBe(true)
			t.expect(Costs.unlocked("prism", 5, 0)).toBe(false)
			t.expect(Costs.unlocked("prism", 7, 0)).toBe(true)
			t.expect(Costs.unlocked("lens", 7, 0)).toBe(false)
			t.expect(Costs.unlocked("lens", 8, 0)).toBe(true)
			t.expect(Costs.unlocked("tunnel", 11, 0)).toBe(false)
			t.expect(Costs.unlocked("tunnel", 6, 1)).toBe(true)
			t.expect(Costs.unlocked("tunnel", 5, 1)).toBe(false)
		end)
	end)
end
