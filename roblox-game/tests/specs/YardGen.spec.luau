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
end
