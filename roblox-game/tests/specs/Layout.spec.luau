--!strict
local TestKit = require("../lib/TestKit")
local Balance = require("../../src/shared/Config/Balance")
local BeamSim = require("../../src/shared/Logic/BeamSim")
local Layout = require("../../src/shared/Logic/Layout")
local Rng = require("../../src/shared/Util/Rng")
local YardGen = require("../../src/shared/Logic/YardGen")

local function sample(): Layout.Pieces
	return {
		[BeamSim.key(3, 3)] = { kind = "mirror", o = 1 },
		[BeamSim.key(3, 5)] = { kind = "crystal", tier = 1 },
		[BeamSim.key(1, 1)] = { kind = "mirror", o = 0 },
		[BeamSim.key(4, 2)] = { kind = "prism", o = 1 },
		[BeamSim.key(5, 5)] = { kind = "lens" },
		[BeamSim.key(2, 4)] = { kind = "tunnel", id = 2 },
		[BeamSim.key(11, 11)] = { kind = "crystal", tier = 10 },
	}
end

return function(t: TestKit.TestKit)
	t.describe("Layout.encode / decode", function()
		t.it("encodes in tile order", function()
			t.expect(Layout.encode(sample())).toBe("m0@1,1;p1@4,2;m1@3,3;t2@2,4;c1@3,5;l@5,5;c10@11,11")
			t.expect(Layout.encode({})).toBe("")
		end)

		t.it("round-trips", function()
			local decoded, problem = Layout.decode(Layout.encode(sample()))
			t.expect(problem).toBeNil()
			t.expect(decoded).toEqual(sample())
			local empty = Layout.decode("")
			t.expect(empty).toEqual({})
		end)

		t.it("round-trips random layouts", function()
			local rng = Rng.new(42)
			for _ = 1, 300 do
				local pieces: Layout.Pieces = {}
				for _ = 1, rng:nextInt(0, 40) do
					local key = BeamSim.key(rng:nextInt(1, Balance.MAX_YARD), rng:nextInt(1, Balance.MAX_YARD))
					local roll = rng:nextInt(1, 5)
					pieces[key] = if roll == 1
						then { kind = "mirror", o = rng:nextInt(0, 1) }
						elseif roll == 2 then { kind = "crystal", tier = rng:nextInt(1, Balance.MAX_TIER) }
						elseif roll == 3 then { kind = "prism", o = rng:nextInt(0, 1) }
						elseif roll == 4 then { kind = "lens" }
						else { kind = "tunnel", id = rng:nextInt(1, Layout.MAX_TUNNEL_ID) }
				end
				local decoded = Layout.decode(Layout.encode(pieces))
				t.expect(decoded).toEqual(pieces)
			end
		end)

		t.it("rejects malformed text", function()
			local bad: { any } = {
				42,
				{},
				"m2@1,1",
				"m@1,1",
				"c0@1,1",
				"c11@1,1",
				"l1@1,1",
				"t5@1,1",
				"x1@1,1",
				"m0@0,1",
				"m0@12,1",
				"m0@1,12",
				"m0@1",
				"m0@1,1;",
				";m0@1,1",
				"m0@1,1;;c1@2,2",
				"m0@1,1;c1@1,1",
				"m0@-1,1",
				"m0@1.5,1",
				"m0 @1,1",
				"rock@1,1",
				"g3@1,1",
				string.rep("m0@1,1;", 400),
			}
			for _, text in bad do
				local decoded, problem = Layout.decode(text)
				t.expect(decoded).toBeNil()
				t.expect(type(problem)).toBe("string")
			end
		end)
	end)

	t.describe("Layout counts and tiers", function()
		t.it("counts pieces by kind", function()
			t.expect(Layout.count(sample(), "mirror")).toBe(2)
			t.expect(Layout.count(sample(), "crystal")).toBe(2)
			t.expect(Layout.count(sample(), "lens")).toBe(1)
			t.expect(Layout.count(sample(), "rock")).toBe(0)
		end)

		t.it("ties geodes to the best crystal tier, capped", function()
			local bonus = Balance.geode.tierBonus
			t.expect(Layout.bestTier({})).toBe(1)
			t.expect(Layout.geodeTier({})).toBe(1 + bonus)
			t.expect(Layout.geodeTier({ [1] = { kind = "crystal", tier = 4 } })).toBe(4 + bonus)
			t.expect(Layout.geodeTier(sample())).toBe(Balance.MAX_TIER)
		end)
	end)

	t.describe("Layout.toGrid", function()
		t.it("combines terrain and pieces inside the yard", function()
			local terrain = YardGen.starter()
			local grid = Layout.toGrid(5, terrain, sample())
			t.expect(grid.n).toBe(5)
			t.expect(grid.entry).toEqual(terrain.entry)
			t.expect(grid.cells[BeamSim.key(3, 3)]).toEqual({ kind = "mirror", o = 1 })
			-- outside the 5 x 5 yard
			t.expect(grid.cells[BeamSim.key(11, 11)]).toBeNil()
			for key, cell in grid.cells do
				local x, y = BeamSim.xy(key)
				t.expect(x <= 5 and y <= 5).toBe(true)
				if terrain.rocks[key] then
					t.expect(cell.kind).toBe("rock")
				end
			end
		end)

		t.it("lets terrain win over a piece placed on it", function()
			local terrain = YardGen.generate(31)
			local geode = terrain.geodes[1]
			local pieces: Layout.Pieces = { [geode.key] = { kind = "mirror", o = 0 } }
			local rockKey: number? = next(terrain.rocks)
			if rockKey ~= nil then
				pieces[rockKey] = { kind = "lens" }
			end
			local grid = Layout.toGrid(Balance.MAX_YARD, terrain, pieces)
			t.expect(grid.cells[geode.key].kind).toBe("geode")
			t.expect(grid.cells[geode.key].tier).toBe(1 + Balance.geode.tierBonus)
			t.expect(grid.cells[geode.key].id).toBe(geode.species)
			if rockKey ~= nil then
				t.expect(grid.cells[rockKey].kind).toBe("rock")
			end
		end)

		t.it("makes the starter yard earn with the tutorial layout", function()
			local pieces = Layout.decode("m1@3,3;c1@3,5")
			local result = BeamSim.trace(Layout.toGrid(5, YardGen.starter(), pieces :: Layout.Pieces))
			t.expect(result.rate > 0).toBe(true)
			t.expect(result.pay[BeamSim.key(3, 5)] ~= nil).toBe(true)
		end)
	end)
end
