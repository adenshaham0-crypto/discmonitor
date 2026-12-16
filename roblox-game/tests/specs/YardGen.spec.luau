--!strict
local TestKit = require("../lib/TestKit")
local Balance = require("../../src/shared/Config/Balance")
local BeamSim = require("../../src/shared/Logic/BeamSim")
local YardGen = require("../../src/shared/Logic/YardGen")

local function countRocks(terrain: YardGen.Terrain): number
	local total = 0
	for _ in terrain.rocks do
		total += 1
	end
	return total
end

-- Flood fill from the entry tile; returns how many open tiles are reachable and how many exist.
local function reach(terrain: YardGen.Terrain, n: number): (number, number)
	local sx, sy, dir = BeamSim.start(terrain.entry, n)
	local fx = sx + (if dir == 1 then 1 elseif dir == 3 then -1 else 0)
	local fy = sy + (if dir == 2 then 1 elseif dir == 4 then -1 else 0)
	local open = 0
	for y = 1, n do
		for x = 1, n do
			if not terrain.rocks[BeamSim.key(x, y)] then
				open += 1
			end
		end
	end
	local seen: { [number]: boolean } = { [BeamSim.key(fx, fy)] = true }
	local stack = { { fx, fy } }
	local reached = 1
	while #stack > 0 do
		local tile = table.remove(stack) :: { number }
		for _, step in { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } } do
			local x, y = tile[1] + step[1], tile[2] + step[2]
			if x >= 1 and x <= n and y >= 1 and y <= n then
				local key = BeamSim.key(x, y)
				if not seen[key] and not terrain.rocks[key] then
					seen[key] = true
					reached += 1
					table.insert(stack, { x, y })
				end
			end
		end
	end
	return reached, open
end

return function(t: TestKit.TestKit)
	t.describe("YardGen.generate", function()
		t.it("is deterministic for a seed", function()
			local a = YardGen.generate(1234)
			local b = YardGen.generate(1234)
			t.expect(a).toEqual(b)
		end)

		t.it("differs between seeds", function()
			local distinct: { [string]: boolean } = {}
			local count = 0
			for seed = 1, 40 do
				local terrain = YardGen.generate(seed)
				local keys: { number } = {}
				for key in terrain.rocks do
					table.insert(keys, key)
				end
				table.sort(keys)
				local signature = table.concat(keys, ",")
				if not distinct[signature] then
					distinct[signature] = true
					count += 1
				end
			end
			t.expect(count).toBe(40)
		end)

		t.it("places one geode per band, inside its band and outside the previous one", function()
			for seed = 1, 200 do
				local terrain = YardGen.generate(seed)
				t.expect(#terrain.geodes).toBe(#Balance.yard.geodeBands)
				local previous = 0
				for index, band in Balance.yard.geodeBands do
					local geode = terrain.geodes[index]
					t.expect(geode.x <= band and geode.y <= band).toBe(true)
					t.expect(geode.x > previous or geode.y > previous).toBe(true)
					t.expect(geode.key).toBe(BeamSim.key(geode.x, geode.y))
					t.expect(terrain.rocks[geode.key]).toBeNil()
					previous = band
				end
			end
		end)

		t.it("gives each geode in a yard a different species", function()
			for seed = 1, 200 do
				local terrain = YardGen.generate(seed)
				local seen: { [number]: boolean } = {}
				for _, geode in terrain.geodes do
					t.expect(geode.species >= 1 and geode.species <= YardGen.SPECIES_COUNT).toBe(true)
					t.expect(seen[geode.species]).toBeNil()
					seen[geode.species] = true
				end
			end
		end)

		t.it("never puts a geode on the Sunseed's own line", function()
			for seed = 1, 200 do
				local terrain = YardGen.generate(seed)
				for _, geode in terrain.geodes do
					if terrain.entry.side == "W" then
						t.expect(geode.y ~= terrain.entry.index).toBe(true)
					else
						t.expect(geode.x ~= terrain.entry.index).toBe(true)
					end
				end
			end
		end)

		t.it("keeps the tiles in front of the Sunseed clear", function()
			for seed = 1, 200 do
				local terrain = YardGen.generate(seed)
				local x, y, dir = BeamSim.start(terrain.entry, Balance.MAX_YARD)
				for _ = 1, Balance.yard.clearRun do
					x += if dir == 1 then 1 elseif dir == 3 then -1 else 0
					y += if dir == 2 then 1 elseif dir == 4 then -1 else 0
					t.expect(terrain.rocks[BeamSim.key(x, y)]).toBeNil()
				end
			end
		end)

		t.it("keeps every open tile reachable at every yard size", function()
			for seed = 1, 150 do
				local terrain = YardGen.generate(seed)
				for n = Balance.START_YARD, Balance.MAX_YARD do
					local reached, open = reach(terrain, n)
					t.expect(reached).toBe(open)
				end
			end
		end)

		t.it("places roughly the configured share of rocks", function()
			local total = 0
			for seed = 1, 100 do
				total += countRocks(YardGen.generate(seed))
			end
			local average = total / 100
			local target = Balance.yard.rockDensity * Balance.MAX_YARD * Balance.MAX_YARD
			t.expect(average > target * 0.8 and average <= target + 0.5).toBe(true)
		end)

		t.it("only uses west or north entries, inside the starting yard", function()
			for seed = 1, 100 do
				local entry = YardGen.generate(seed).entry
				t.expect(entry.side == "W" or entry.side == "N").toBe(true)
				t.expect(entry.index >= 1 and entry.index <= Balance.START_YARD).toBe(true)
			end
			t.expect(YardGen.generate(5, { entrySide = "E" }).entry.side).toBe("W")
			t.expect(YardGen.generate(5, { entrySide = "S" }).entry.side).toBe("N")
			t.expect(YardGen.generate(5, { entrySide = "N", entryIndex = 99 }).entry.index).toBe(Balance.START_YARD)
		end)

		t.it("honours options", function()
			local none = YardGen.generate(9, { rockDensity = 0 })
			t.expect(countRocks(none)).toBe(0)
			local fixed = YardGen.generate(9, { species = { 3, 14, 15 }, trait = "frosted" })
			t.expect(fixed.geodes[1].species).toBe(3)
			t.expect(fixed.geodes[2].species).toBe(14)
			t.expect(fixed.geodes[3].species).toBe(15)
			t.expect(fixed.trait).toBe("frosted")
		end)
	end)

	t.describe("YardGen.starter", function()
		t.it("is fixed and leaves the tutorial tiles free", function()
			local a, b = YardGen.starter(), YardGen.starter()
			t.expect(a).toEqual(b)
			t.expect(a.entry).toEqual({ side = "W", index = 3 })
			for _, tile in { { 1, 3 }, { 2, 3 }, { 3, 3 }, { 4, 3 }, { 5, 3 }, { 3, 4 }, { 3, 5 } } do
				t.expect(YardGen.isFree(a, Balance.START_YARD, tile[1], tile[2])).toBe(true)
			end
		end)

		t.it("pays out with one mirror at (3, 3) and a crystal at (3, 5)", function()
			local terrain = YardGen.starter()
			local cells: { [number]: BeamSim.Cell } = {
				[BeamSim.key(3, 3)] = { kind = "mirror", o = 1 },
				[BeamSim.key(3, 5)] = { kind = "crystal", tier = 1 },
			}
			for key in terrain.rocks do
				local x, y = BeamSim.xy(key)
				if x <= 5 and y <= 5 then
					cells[key] = { kind = "rock" }
				end
			end
			local result = BeamSim.trace({ n = 5, entry = terrain.entry, cells = cells })
			t.expect(result.rate > 0).toBe(true)
		end)
	end)

	t.describe("YardGen.isFree", function()
		t.it("rejects rocks, geodes and tiles outside the yard", function()
			local terrain = YardGen.generate(77)
			local geode = terrain.geodes[1]
			t.expect(YardGen.isFree(terrain, 5, geode.x, geode.y)).toBe(false)
			for key in terrain.rocks do
				local x, y = BeamSim.xy(key)
				t.expect(YardGen.isFree(terrain, Balance.MAX_YARD, x, y)).toBe(false)
			end
			t.expect(YardGen.isFree(terrain, 5, 0, 1)).toBe(false)
			t.expect(YardGen.isFree(terrain, 5, 6, 1)).toBe(false)
			t.expect(YardGen.isFree(terrain, 5, 1, 6)).toBe(false)
		end)
	end)
	t.describe("YardGen.boardSpec and YardGen.board (Round Toy Contract 3.3)", function()
		local SPEC = { seed = 100001, rockDensity = 0.12, entrySide = "W", entryIndex = 3 }

		t.it("keeps a valid spec as a clean copy", function()
			local copy =
				YardGen.boardSpec({ seed = 100001, rockDensity = 0.12, entrySide = "W", entryIndex = 3, extra = 1 })
			t.expect(copy).toEqual(SPEC)
			t.expect(YardGen.boardSpec({ seed = 7, rockDensity = 0, entrySide = "N", entryIndex = 1 }))
				.toEqual({ seed = 7, rockDensity = 0, entrySide = "N", entryIndex = 1 })
		end)

		t.it("turns junk into nil and never throws", function()
			local function with(key: string, value: any): { [string]: any }
				local copy: { [string]: any } = table.clone(SPEC)
				copy[key] = value
				return copy
			end
			for _, junk in
				{
					nil :: any,
					"board",
					42,
					{},
					with("seed", 0),
					with("seed", -5),
					with("seed", 1.5),
					with("seed", "100001"),
					with("seed", 0 / 0),
					with("seed", 2147483647),
					with("rockDensity", 0 / 0),
					with("rockDensity", -0.01),
					with("rockDensity", 0.31),
					with("rockDensity", math.huge),
					with("rockDensity", "0.1"),
					with("entrySide", "E"),
					with("entrySide", "w"),
					with("entrySide", 1),
					with("entryIndex", 9),
					with("entryIndex", 0),
					with("entryIndex", 2.5),
					with("entryIndex", Balance.START_YARD + 1),
				}
			do
				t.expect(YardGen.boardSpec(junk)).toBeNil()
			end
		end)

		t.it("returns the same table twice for the same spec, equal to YardGen.generate with those options", function()
			local first = YardGen.board(SPEC)
			t.expect(YardGen.board(table.clone(SPEC))).toBe(first)
			t.expect(first).toEqual(YardGen.generate(SPEC.seed, {
				rockDensity = SPEC.rockDensity,
				entrySide = SPEC.entrySide,
				entryIndex = SPEC.entryIndex,
			}))
			t.expect(first.entry).toEqual({ side = "W", index = 3 })
			local other = YardGen.board({ seed = 100001, rockDensity = 0.12, entrySide = "W", entryIndex = 2 })
			t.expect(other == first).toBe(false)
		end)

		t.it("still answers correctly after the cache was emptied", function()
			local first = YardGen.board(SPEC)
			for seed = 1, 70 do
				YardGen.board({ seed = 500000 + seed, rockDensity = 0.1, entrySide = "W", entryIndex = 3 })
			end
			t.expect(YardGen.board(SPEC)).toEqual(first)
		end)
	end)
end
