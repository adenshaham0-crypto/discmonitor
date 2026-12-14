--!strict
local Balance = require("../../src/shared/Config/Balance")
local BeamSim = require("../../src/shared/Logic/BeamSim")
local Rng = require("../../src/shared/Util/Rng")
local TestKit = require("../lib/TestKit")

type Cell = BeamSim.Cell

local function grid(n: number, cells: { { any } }, side: string?, index: number?): BeamSim.Grid
	local map: { [number]: Cell } = {}
	for _, entry in cells do
		map[BeamSim.key(entry[1], entry[2])] = entry[3]
	end
	return { n = n, entry = { side = side or "W", index = index or 3 }, cells = map }
end

local function mirror(o: number): Cell
	return { kind = "mirror", o = o }
end

local function crystal(tier: number?): Cell
	return { kind = "crystal", tier = tier or 1 }
end

local SLASH, BACK = 0, 1
local RATE = Balance.crystalRate

return function(t: TestKit.TestKit)
	t.describe("BeamSim keys", function()
		t.it("round-trips every tile of the largest yard", function()
			for y = 1, Balance.MAX_YARD do
				for x = 1, Balance.MAX_YARD do
					local kx, ky = BeamSim.xy(BeamSim.key(x, y))
					t.expect(kx).toBe(x)
					t.expect(ky).toBe(y)
				end
			end
		end)
	end)

	t.describe("BeamSim straight beam", function()
		t.it("crosses an empty yard and pays nothing", function()
			local result = BeamSim.trace(grid(5, {}))
			t.expect(result.rate).toBe(0)
			t.expect(result.tilesLit).toBe(5)
			t.expect(result.reach).toBe(5)
			t.expect(#result.segments).toBe(1)
			t.expect(result.segments[1]).toEqual({ x1 = 0, y1 = 3, x2 = 5.5, y2 = 3, power = 1 })
			t.expect(result.truncated).toBe(false)
		end)

		t.it("pays a crystal its tier value with run-up", function()
			local result = BeamSim.trace(grid(5, { { 3, 3, crystal(1) } }))
			t.expect(result.rate).toBeCloseTo(1 * (1 + 0.03 * 3))
			t.expect(result.pay[BeamSim.key(3, 3)]).toBeCloseTo(1.09)
			t.expect(result.crossLit).toBe(0)
		end)

		t.it("pays more the farther along the beam a crystal sits", function()
			local near = BeamSim.trace(grid(5, { { 1, 3, crystal(2) } })).rate
			local far = BeamSim.trace(grid(5, { { 5, 3, crystal(2) } })).rate
			t.expect(near).toBeCloseTo(RATE[2] * 1.03)
			t.expect(far).toBeCloseTo(RATE[2] * 1.15)
		end)

		t.it("does not pay a crystal the beam misses", function()
			t.expect(BeamSim.trace(grid(5, { { 3, 1, crystal(5) } })).rate).toBe(0)
		end)

		t.it("pays a geode a share of every lit crystal's tier value", function()
			local share = Balance.beam.geodeShare
			local result = BeamSim.trace(grid(5, {
				{ 1, 3, crystal(3) },
				{ 2, 3, { kind = "geode" } },
				{ 4, 3, crystal(2) },
				{ 5, 5, crystal(6) }, -- not lit, so it does not count
			}))
			local power = RATE[3] + RATE[2]
			t.expect(result.crystalPower).toBe(power)
			t.expect(result.pay[BeamSim.key(2, 3)]).toBeCloseTo(share * power * 1.06)
			t.expect(result.rate).toBeCloseTo(RATE[3] * 1.03 + RATE[2] * 1.12 + share * power * 1.06)
		end)

		t.it("lists a lit geode even when no crystal is lit", function()
			local result = BeamSim.trace(grid(5, { { 2, 3, { kind = "geode" } } }))
			t.expect(result.rate).toBe(0)
			t.expect(result.pay[BeamSim.key(2, 3)]).toBe(0)
			t.expect(result.crossLit).toBe(0)
		end)

		t.it("unknown tiers pay nothing instead of erroring", function()
			t.expect(BeamSim.trace(grid(5, { { 2, 3, crystal(99) } })).rate).toBe(0)
		end)
	end)

	t.describe("BeamSim entry", function()
		t.it("fires from each side", function()
			t.expect(BeamSim.trace(grid(5, { { 2, 4, crystal() } }, "N", 2)).rate).toBeCloseTo(1.12)
			t.expect(BeamSim.trace(grid(5, { { 4, 2, crystal() } }, "E", 2)).rate).toBeCloseTo(1.06)
			t.expect(BeamSim.trace(grid(5, { { 2, 4, crystal() } }, "S", 2)).rate).toBeCloseTo(1.06)
			t.expect(BeamSim.trace(grid(5, { { 2, 4, crystal() } }, "W", 4)).rate).toBeCloseTo(1.06)
		end)

		t.it("clamps an out-of-range entry index", function()
			local result = BeamSim.trace(grid(5, { { 3, 5, crystal() } }, "W", 99))
			t.expect(result.rate).toBeCloseTo(1.09)
			t.expect(BeamSim.trace(grid(5, { { 3, 1, crystal() } }, "W", -4)).rate).toBeCloseTo(1.09)
		end)
	end)

	t.describe("BeamSim mirrors", function()
		t.it("a backslash mirror turns an eastbound beam south", function()
			local result = BeamSim.trace(grid(5, { { 3, 3, mirror(BACK) }, { 3, 5, crystal() } }))
			t.expect(result.rate).toBeCloseTo(1 + 0.03 * 5)
			t.expect(#result.segments).toBe(2)
			t.expect(result.segments[2]).toEqual({ x1 = 3, y1 = 3, x2 = 3, y2 = 5.5, power = 1 })
		end)

		t.it("a slash mirror turns an eastbound beam north", function()
			local result = BeamSim.trace(grid(5, { { 3, 3, mirror(SLASH) }, { 3, 1, crystal() } }))
			t.expect(result.rate).toBeCloseTo(1.15)
		end)

		t.it("turns every direction correctly for both orientations", function()
			-- { side, index, mirror x, mirror y, orientation, crystal x, crystal y }
			local cases = {
				{ "W", 3, 3, 3, SLASH, 3, 2 },
				{ "W", 3, 3, 3, BACK, 3, 4 },
				{ "E", 3, 3, 3, SLASH, 3, 4 },
				{ "E", 3, 3, 3, BACK, 3, 2 },
				{ "N", 3, 3, 3, SLASH, 2, 3 },
				{ "N", 3, 3, 3, BACK, 4, 3 },
				{ "S", 3, 3, 3, SLASH, 4, 3 },
				{ "S", 3, 3, 3, BACK, 2, 3 },
			}
			for _, c in cases do
				local result =
					BeamSim.trace(grid(5, { { c[3], c[4], mirror(c[5]) }, { c[6], c[7], crystal() } }, c[1], c[2]))
				t.expect(result.rate).toBeCloseTo(1 + 0.03 * 4)
			end
		end)

		t.it("a mirror tile itself is lit but pays nothing", function()
			local result = BeamSim.trace(grid(5, { { 3, 3, mirror(BACK) } }))
			t.expect(result.litTiles[BeamSim.key(3, 3)]).toBe(true)
			t.expect(result.rate).toBe(0)
			t.expect(result.tilesLit).toBe(5)
		end)
	end)

	t.describe("BeamSim rocks", function()
		t.it("stop the beam at their face", function()
			local result = BeamSim.trace(grid(5, { { 3, 3, { kind = "rock" } }, { 4, 3, crystal() } }))
			t.expect(result.rate).toBe(0)
			t.expect(result.tilesLit).toBe(2)
			t.expect(result.litTiles[BeamSim.key(3, 3)]).toBeNil()
			t.expect(result.segments[1]).toEqual({ x1 = 0, y1 = 3, x2 = 2.5, y2 = 3, power = 1 })
			t.expect(result.reach).toBe(2)
		end)

		t.it("a rock on the first tile leaves the yard dark", function()
			local result = BeamSim.trace(grid(5, { { 1, 3, { kind = "rock" } } }))
			t.expect(result.tilesLit).toBe(0)
			t.expect(result.rate).toBe(0)
		end)
	end)

	t.describe("BeamSim crossings", function()
		-- East along row 3, south down column 5, west along row 5, north up column 3: the beam
		-- crosses its own first leg at (3, 3).
		local function crossing(extra: { { any } }?): BeamSim.Grid
			local cells: { { any } } = {
				{ 5, 3, mirror(BACK) },
				{ 5, 5, mirror(SLASH) },
				{ 3, 5, mirror(BACK) },
			}
			if extra then
				for _, cell in extra do
					table.insert(cells, cell)
				end
			end
			return grid(5, cells)
		end

		t.it("pays a crystal once per axis", function()
			local result = BeamSim.trace(crossing({ { 3, 3, crystal() } }))
			-- horizontal pass at reach 3, vertical pass at reach 11
			t.expect(result.rate).toBeCloseTo((1 + 0.03 * 3) + (1 + 0.03 * 11))
			t.expect(result.crossLit).toBe(1)
			t.expect(result.reach).toBe(13)
		end)

		t.it("applies the crossing multiplier only when both axes are lit", function()
			local rules = table.clone(Balance.beam)
			rules.crossMult = 1.5
			local crossed = BeamSim.trace(crossing({ { 3, 3, crystal() } }), rules)
			t.expect(crossed.rate).toBeCloseTo(((1 + 0.03 * 3) + (1 + 0.03 * 11)) * 1.5)
			local single = BeamSim.trace(crossing({ { 2, 3, crystal() } }), rules)
			t.expect(single.rate).toBeCloseTo(1 + 0.03 * 2)
		end)

		t.it("counts a tile crossed twice as one lit tile", function()
			local result = BeamSim.trace(crossing())
			-- row 3 (5) + column 5 rows 4-5 (2) + row 5 columns 3-4 (2) + column 3 rows 4, 2, 1 (3)
			t.expect(result.tilesLit).toBe(12)
		end)
	end)

	t.describe("BeamSim prisms", function()
		t.it("split the beam into two weaker branches", function()
			local result = BeamSim.trace(grid(5, {
				{ 2, 3, { kind = "prism", o = 0 } },
				{ 4, 3, crystal() },
				{ 2, 1, crystal() },
			}))
			t.expect(result.pay[BeamSim.key(4, 3)]).toBeCloseTo(0.7 * (1 + 0.03 * 4))
			t.expect(result.pay[BeamSim.key(2, 1)]).toBeCloseTo(0.7 * (1 + 0.03 * 4))
			t.expect(result.rate).toBeCloseTo(2 * 0.7 * 1.12)
		end)

		t.it("orientation 1 sends the side branch to the right", function()
			local result = BeamSim.trace(grid(5, {
				{ 2, 3, { kind = "prism", o = 1 } },
				{ 2, 5, crystal() },
				{ 2, 1, crystal() },
			}))
			t.expect(result.pay[BeamSim.key(2, 5)]).toBeCloseTo(0.7 * 1.12)
			t.expect(result.pay[BeamSim.key(2, 1)]).toBeNil()
		end)

		t.it("left and right are relative to the direction of travel", function()
			-- Beam travelling south: its left is east.
			local result = BeamSim.trace(grid(5, {
				{ 3, 2, { kind = "prism", o = 0 } },
				{ 5, 2, crystal() },
				{ 1, 2, crystal() },
			}, "N", 3))
			t.expect(result.pay[BeamSim.key(5, 2)]).toBeCloseTo(0.7 * 1.12)
			t.expect(result.pay[BeamSim.key(1, 2)]).toBeNil()
		end)

		t.it("two prisms in a row compound", function()
			local result = BeamSim.trace(grid(5, {
				{ 1, 3, { kind = "prism", o = 0 } },
				{ 2, 3, { kind = "prism", o = 0 } },
				{ 5, 3, crystal() },
			}))
			t.expect(result.pay[BeamSim.key(5, 3)]).toBeCloseTo(0.49 * 1.15)
		end)

		t.it("a prism feeding a mirror loop still terminates", function()
			local result = BeamSim.trace(grid(5, {
				{ 2, 3, { kind = "prism", o = 0 } },
				{ 2, 1, mirror(SLASH) },
				{ 4, 1, mirror(BACK) },
				{ 4, 3, mirror(SLASH) },
			}))
			t.expect(result.truncated).toBe(false)
			t.expect(#result.segments < 40).toBe(true)
		end)
	end)

	t.describe("BeamSim lenses", function()
		t.it("focus the beam for the next few tiles only", function()
			local cells: { { any } } = { { 2, 3, { kind = "lens" } } }
			for x = 1, 11 do
				if x ~= 2 then
					table.insert(cells, { x, 3, crystal() })
				end
			end
			local result = BeamSim.trace(grid(11, cells))
			local mult, tiles = Balance.beam.lensMult, Balance.beam.lensTiles
			t.expect(result.pay[BeamSim.key(1, 3)]).toBeCloseTo(1.03)
			for x = 3, 11 do
				local focused = x - 2 <= tiles
				local expected = (if focused then mult else 1) * (1 + 0.03 * x)
				t.expect(result.pay[BeamSim.key(x, 3)]).toBeCloseTo(expected)
			end
		end)

		t.it("do not stack: a second lens only restarts the count", function()
			local result = BeamSim.trace(grid(5, {
				{ 1, 3, { kind = "lens" } },
				{ 2, 3, { kind = "lens" } },
				{ 5, 3, crystal() },
			}))
			t.expect(result.rate).toBeCloseTo(Balance.beam.lensMult * 1.15)
		end)

		t.it("cannot be farmed by looping the beam through one lens", function()
			-- A closed loop of four mirrors with a lens and a crystal on it.
			local result = BeamSim.trace(grid(5, {
				{ 2, 3, mirror(SLASH) },
				{ 2, 1, mirror(SLASH) },
				{ 4, 1, mirror(BACK) },
				{ 4, 3, mirror(SLASH) },
				{ 3, 1, { kind = "lens" } },
				{ 3, 3, crystal() },
			}))
			local pay = result.pay[BeamSim.key(3, 3)]
			t.expect(pay ~= nil).toBe(true)
			-- At most one focused pass on each axis, whatever the route.
			t.expect(pay <= 2 * Balance.beam.lensMult * (1 + 0.03 * 25)).toBe(true)
		end)

		t.it("keeps focus through a prism on both branches", function()
			local result = BeamSim.trace(grid(5, {
				{ 1, 3, { kind = "lens" } },
				{ 2, 3, { kind = "prism", o = 1 } },
				{ 4, 3, crystal() },
				{ 2, 5, crystal() },
			}))
			local mult, prism = Balance.beam.lensMult, Balance.beam.prismPower
			t.expect(result.pay[BeamSim.key(4, 3)]).toBeCloseTo(mult * prism * 1.12)
			t.expect(result.pay[BeamSim.key(2, 5)]).toBeCloseTo(mult * prism * 1.12)
		end)

		t.it("cuts the drawn beam where its brightness changes", function()
			local result = BeamSim.trace(grid(11, { { 2, 3, { kind = "lens" } } }))
			local mult, tiles = Balance.beam.lensMult, Balance.beam.lensTiles
			t.expect(#result.segments).toBe(3)
			t.expect(result.segments[1]).toEqual({ x1 = 0, y1 = 3, x2 = 2, y2 = 3, power = 1 })
			t.expect(result.segments[2]).toEqual({ x1 = 2, y1 = 3, x2 = 2 + tiles, y2 = 3, power = mult })
			t.expect(result.segments[3]).toEqual({ x1 = 2 + tiles, y1 = 3, x2 = 11.5, y2 = 3, power = 1 })
		end)
	end)

	t.describe("BeamSim tunnels", function()
		t.it("carry the beam to the other end in the same direction", function()
			local result = BeamSim.trace(grid(5, {
				{ 2, 3, { kind = "tunnel", id = 1 } },
				{ 2, 5, { kind = "tunnel", id = 1 } },
				{ 4, 5, crystal() },
				{ 4, 3, crystal() },
			}))
			-- reach: (1,3) = 1, tunnel entry = 2, then (3,5) = 3, (4,5) = 4
			t.expect(result.pay[BeamSim.key(4, 5)]).toBeCloseTo(1.12)
			t.expect(result.pay[BeamSim.key(4, 3)]).toBeNil()
			t.expect(result.litTiles[BeamSim.key(2, 5)]).toBe(true)
		end)

		t.it("an unpaired tunnel end is just an empty tile", function()
			local result = BeamSim.trace(grid(5, { { 2, 3, { kind = "tunnel", id = 1 } }, { 4, 3, crystal() } }))
			t.expect(result.rate).toBeCloseTo(1.12)
		end)

		t.it("tunnels with different ids do not connect", function()
			local result = BeamSim.trace(grid(5, {
				{ 2, 3, { kind = "tunnel", id = 1 } },
				{ 2, 5, { kind = "tunnel", id = 2 } },
				{ 4, 3, crystal() },
			}))
			t.expect(result.rate).toBeCloseTo(1.12)
		end)

		t.it("a tunnel that feeds itself terminates", function()
			-- Exit end sits on the entry row behind a mirror pair that sends the beam back in.
			local result = BeamSim.trace(grid(5, {
				{ 3, 3, { kind = "tunnel", id = 1 } },
				{ 1, 1, { kind = "tunnel", id = 1 } },
				{ 5, 1, mirror(BACK) },
				{ 5, 3, mirror(SLASH) },
			}))
			t.expect(result.truncated).toBe(false)
			t.expect(#result.segments < 40).toBe(true)
		end)
	end)

	t.describe("BeamSim limits", function()
		t.it("stops at the segment cap and says so", function()
			local rules = table.clone(Balance.beam)
			rules.maxSegments = 2
			local result = BeamSim.trace(
				grid(5, {
					{ 2, 3, mirror(BACK) },
					{ 2, 4, mirror(BACK) },
					{ 4, 4, mirror(SLASH) },
					{ 4, 2, mirror(SLASH) },
				}),
				rules
			)
			t.expect(result.truncated).toBe(true)
			t.expect(#result.segments).toBe(2)
		end)

		t.it("ends a branch that has become too weak", function()
			local rules = table.clone(Balance.beam)
			rules.prismPower = 0.05
			local result = BeamSim.trace(
				grid(5, {
					{ 1, 3, { kind = "prism", o = 0 } },
					{ 2, 3, { kind = "prism", o = 0 } },
					{ 4, 3, crystal(10) },
				}),
				rules
			)
			-- 0.05 * 0.05 = 0.0025 < minPower, so the straight branch dies after the second prism
			t.expect(result.pay[BeamSim.key(4, 3)]).toBeNil()
		end)

		t.it("is deterministic", function()
			local g = grid(7, {
				{ 4, 3, mirror(BACK) },
				{ 4, 6, { kind = "prism", o = 1 } },
				{ 2, 6, crystal(3) },
				{ 4, 7, crystal(2) },
				{ 6, 6, { kind = "lens" } },
			})
			t.expect(BeamSim.trace(g)).toEqual(BeamSim.trace(g))
		end)

		t.it("never errors, loops or returns nonsense on random yards", function()
			local rng = Rng.new(20261214)
			local kinds = { "rock", "mirror", "crystal", "geode", "prism", "lens", "tunnel" }
			local sides = { "W", "N", "E", "S" }
			for _ = 1, 600 do
				local n = rng:nextInt(5, Balance.MAX_YARD)
				local cells: { [number]: Cell } = {}
				for y = 1, n do
					for x = 1, n do
						if rng:chance(0.45) then
							local kind = rng:pick(kinds)
							cells[BeamSim.key(x, y)] = {
								kind = kind,
								o = rng:nextInt(0, 1),
								tier = rng:nextInt(1, 10),
								id = rng:nextInt(1, 2),
							}
						end
					end
				end
				local result = BeamSim.trace({
					n = n,
					entry = { side = rng:pick(sides), index = rng:nextInt(1, n) },
					cells = cells,
				})
				t.expect(result.rate >= 0).toBe(true)
				t.expect(result.rate < math.huge).toBe(true)
				t.expect(result.rate == result.rate).toBe(true)
				t.expect(#result.segments <= Balance.beam.maxSegments).toBe(true)
				t.expect(result.tilesLit <= n * n).toBe(true)
				for key, value in result.pay do
					local cell = cells[key]
					t.expect(cell ~= nil and (cell.kind == "crystal" or cell.kind == "geode")).toBe(true)
					-- A lit geode pays nothing while no crystal is lit; a lit crystal always pays.
					t.expect(if cell.kind == "crystal" then value > 0 else value >= 0).toBe(true)
				end
			end
		end)
	end)
end
