--!strict
local TestKit = require("../lib/TestKit")
local Balance = require("../../src/shared/Config/Balance")
local BeamSim = require("../../src/shared/Logic/BeamSim")
local Game = require("../../src/shared/Logic/Game")
local Blueprint = require("../../src/shared/Logic/Blueprint")
local Layout = require("../../src/shared/Logic/Layout")
local Palette = require("../../src/shared/Config/Palette")
local Rng = require("../../src/shared/Util/Rng")
local YardBlueprint = require("../../src/shared/World/YardBlueprint")
local YardGen = require("../../src/shared/Logic/YardGen")

local function named(bp: Blueprint.Blueprint, prefix: string): { Blueprint.PartSpec }
	local found: { Blueprint.PartSpec } = {}
	for _, part in bp.parts do
		if part.name ~= nil and string.sub(part.name, 1, #prefix) == prefix then
			table.insert(found, part)
		end
	end
	return found
end

local function traced(size: number, terrain: YardGen.Terrain, text: string): (Layout.Pieces, BeamSim.Result)
	local pieces = Layout.decode(text) :: Layout.Pieces
	return pieces, BeamSim.trace(Layout.toGrid(size, terrain, pieces))
end

return function(t: TestKit.TestKit)
	t.describe("YardBlueprint tiles", function()
		t.it("maps every tile to a point and back", function()
			for y = 1, Balance.MAX_YARD do
				for x = 1, Balance.MAX_YARD do
					local wx, wz = YardBlueprint.tileCenter(x, y)
					local bx, by = YardBlueprint.tileAt(wx, wz)
					t.expect(bx).toBe(x)
					t.expect(by).toBe(y)
					-- anywhere inside the tile maps to it
					local cx, cy = YardBlueprint.tileAt(wx + 2.9, wz - 2.9)
					t.expect(cx).toBe(x)
					t.expect(cy).toBe(y)
				end
			end
		end)

		t.it("puts east at +X and south at +Z, one tile apart", function()
			local ax, az = YardBlueprint.tileCenter(1, 1)
			local bx, bz = YardBlueprint.tileCenter(2, 3)
			t.expect(bx - ax).toBe(YardBlueprint.TILE)
			t.expect(bz - az).toBe(2 * YardBlueprint.TILE)
		end)

		t.it("returns nil outside the grid", function()
			local wx, wz = YardBlueprint.tileCenter(0, 1)
			t.expect((YardBlueprint.tileAt(wx, wz))).toBeNil()
			local ex, ez = YardBlueprint.tileCenter(Balance.MAX_YARD + 1, 1)
			t.expect((YardBlueprint.tileAt(ex, ez))).toBeNil()
			t.expect((YardBlueprint.tileAt(1e9, 0))).toBeNil()
		end)

		t.it("keeps tiles in place when the yard grows", function()
			local small = YardBlueprint.base(5, YardGen.starter())
			local large = YardBlueprint.base(9, YardGen.starter())
			t.expect(named(small, "Tile_3_3")[1].pos).toEqual(named(large, "Tile_3_3")[1].pos)
		end)
	end)

	t.describe("YardBlueprint.base", function()
		t.it("is a valid blueprint with one tile per open tile", function()
			for size = Balance.START_YARD, Balance.MAX_YARD do
				local bp = YardBlueprint.base(size, YardGen.generate(40 + size))
				t.expect(bp:validate()).toEqual({})
				t.expect(#named(bp, "Tile_")).toBe(size * size)
			end
		end)

		t.it("draws only the rocks and geodes inside the yard", function()
			local terrain = YardGen.generate(77)
			for size = Balance.START_YARD, Balance.MAX_YARD do
				local bp = YardBlueprint.base(size, terrain)
				local rocks, geodes = 0, 0
				for key in terrain.rocks do
					local x, y = BeamSim.xy(key)
					if x <= size and y <= size then
						rocks += 1
						t.expect(#named(bp, `Rock_{x}_{y}`) > 0).toBe(true)
					end
				end
				for _, geode in terrain.geodes do
					if geode.x <= size and geode.y <= size then
						geodes += 1
					end
				end
				t.expect(#named(bp, "Rock_")).toBe(rocks * 3)
				t.expect(#named(bp, "Geode_")).toBe(geodes)
			end
		end)

		t.it("holds every tile and the Sunseed on the slab", function()
			for _, seed in { 3, 12, 500 } do
				local terrain = YardGen.generate(seed)
				for size = Balance.START_YARD, Balance.MAX_YARD do
					local bp = YardBlueprint.base(size, terrain)
					local cx, cz, side = YardBlueprint.slab(size)
					local function onSlab(part: Blueprint.PartSpec): boolean
						return math.abs(part.pos[1] - cx) <= side / 2 and math.abs(part.pos[3] - cz) <= side / 2
					end
					for _, part in named(bp, "Tile_") do
						t.expect(onSlab(part)).toBe(true)
					end
					local sunseed = named(bp, "Sunseed")
					t.expect(#sunseed > 0).toBe(true)
					for _, part in sunseed do
						t.expect(onSlab(part)).toBe(true)
					end
				end
			end
		end)

		t.it("puts the Sunseed on the beam's line, outside the tiles", function()
			local terrain = YardGen.starter()
			local bp = YardBlueprint.base(5, terrain)
			local seed = named(bp, "Sunseed")[2]
			local wx, wz = YardBlueprint.tileCenter(0, terrain.entry.index)
			t.expect(seed.pos[1]).toBe(wx)
			t.expect(seed.pos[3]).toBe(wz)
			t.expect(seed.pos[2]).toBe(YardBlueprint.BEAM_HEIGHT)
		end)
	end)

	t.describe("YardBlueprint.pieces", function()
		t.it("draws every piece on its own tile", function()
			local terrain = YardGen.starter()
			local pieces, result = traced(9, terrain, "m1@3,3;c1@3,5;p0@1,1;l@2,2;t1@5,5;t1@1,5;c4@5,1")
			local bp = YardBlueprint.pieces(9, terrain, pieces, result)
			t.expect(bp:validate()).toEqual({})
			for name, tile in
				{
					Mirror_3_3 = { 3, 3 },
					Crystal_3_5 = { 3, 5 },
					Prism_1_1 = { 1, 1 },
					Lens_2_2 = { 2, 2 },
					Tunnel_5_5 = { 5, 5 },
				} :: { [string]: { number } }
			do
				local parts = named(bp, name)
				t.expect(#parts > 0).toBe(true)
				local wx, wz = YardBlueprint.tileCenter(tile[1], tile[2])
				for _, part in parts do
					t.expect(math.abs(part.pos[1] - wx) <= YardBlueprint.TILE / 2).toBe(true)
					t.expect(math.abs(part.pos[3] - wz) <= YardBlueprint.TILE / 2).toBe(true)
				end
			end
		end)

		t.it("turns a mirror to match its orientation", function()
			local terrain = YardGen.starter()
			local pieces = Layout.decode("m0@1,1;m1@2,2") :: Layout.Pieces
			local bp = YardBlueprint.pieces(5, terrain, pieces, nil)
			local function glassYaw(name: string): number
				for _, part in named(bp, name) do
					if part.material == "Glass" then
						return (part.rot :: { number })[2]
					end
				end
				return 0 / 0
			end
			t.expect(glassYaw("Mirror_1_1")).toBe(45)
			t.expect(glassYaw("Mirror_2_2")).toBe(-45)
		end)

		t.it("lights crystals the beam reaches and leaves the rest dull", function()
			local terrain = YardGen.starter()
			local pieces, result = traced(5, terrain, "c2@2,3;c2@5,5")
			local bp = YardBlueprint.pieces(5, terrain, pieces, result)
			for _, part in named(bp, "Crystal_2_3") do
				t.expect(part.material).toBe("Neon")
				t.expect(part.color).toEqual(Palette.tier(2))
			end
			for _, part in named(bp, "Crystal_5_5") do
				t.expect(part.material).toBe("Glass")
			end
		end)

		t.it("builds the same crystal every time", function()
			local terrain = YardGen.generate(5)
			local pieces, result = traced(7, terrain, "c7@2,2;c3@4,4")
			local a = YardBlueprint.pieces(7, terrain, pieces, result)
			local b = YardBlueprint.pieces(7, terrain, pieces, result)
			t.expect(a.parts).toEqual(b.parts)
		end)

		t.it("lights a geode's seam only when the beam reaches it", function()
			local terrain = YardGen.starter()
			local geode = terrain.geodes[1]
			local dark = YardBlueprint.pieces(5, terrain, {}, BeamSim.trace(Layout.toGrid(5, terrain, {})))
			t.expect(named(dark, "GeodeSeam")[1].material).toBe("Glass")
			local pieces, result = traced(5, terrain, `m1@{geode.x},3`)
			local lit = YardBlueprint.pieces(5, terrain, pieces, result)
			t.expect(named(lit, "GeodeSeam")[1].material).toBe("Neon")
			t.expect(named(lit, "GeodeSeam")[1].color).toEqual(Palette.species(geode.species))
		end)
	end)

	t.describe("YardBlueprint.beam", function()
		t.it("draws one neon bar per segment, at beam height", function()
			local terrain = YardGen.starter()
			local _, result = traced(5, terrain, "m1@3,3;c1@3,5")
			local bp = YardBlueprint.beam(result)
			t.expect(bp:validate()).toEqual({})
			t.expect(#named(bp, "Beam_")).toBe(#result.segments)
			for _, part in bp.parts do
				t.expect(part.material).toBe("Neon")
				t.expect(part.pos[2]).toBe(YardBlueprint.BEAM_HEIGHT)
				t.expect(part.collide).toBe(false)
			end
		end)

		t.it("runs each bar between the two ends of its segment", function()
			local terrain = YardGen.starter()
			local _, result = traced(5, terrain, "m1@3,3")
			local bp = YardBlueprint.beam(result)
			-- Sunseed (0,3) to the mirror (3,3): three tiles along X.
			local first = bp.parts[1]
			local ax = YardBlueprint.tileCenter(0, 3)
			local bx = YardBlueprint.tileCenter(3, 3)
			t.expect(first.size[1]).toBe(3 * YardBlueprint.TILE)
			t.expect(first.pos[1]).toBe((ax + bx) / 2)
			-- then south from the mirror and out of the yard: along Z.
			local second = bp.parts[2]
			t.expect(second.size[3]).toBe(2.5 * YardBlueprint.TILE)
		end)

		t.it("draws a focused beam thicker and brighter", function()
			local terrain = YardGen.generate(8, { rockDensity = 0, entrySide = "W", entryIndex = 3 })
			local _, result = traced(9, terrain, "l@2,3")
			local bp = YardBlueprint.beam(result)
			t.expect(#named(bp, "Beam_")).toBe(3)
			t.expect(bp.parts[2].size[2] > bp.parts[1].size[2]).toBe(true)
			t.expect(bp.parts[2].color).toEqual(Palette.beamFocused)
			t.expect(bp.parts[1].color).toEqual(Palette.beam)
		end)
	end)

	t.describe("YardBlueprint markers (chunk 1)", function()
		-- Segment ends that start no other segment, worked out here independently of YardBlueprint.
		local function openEnds(result: BeamSim.Result): { number }
			local found: { number } = {}
			for index, segment in result.segments do
				local continues = false
				for _, other in result.segments do
					if other.x1 == segment.x2 and other.y1 == segment.y2 then
						continues = true
					end
				end
				if not continues then
					table.insert(found, index)
				end
			end
			return found
		end

		t.it("marks the starter's dull crystal and the end of its beam", function()
			local session = Game.open(Game.newData(0, 0))
			local data = session.data
			local pieces = YardBlueprint.pieces(data.yardSize, session.terrain, session.pieces, session.result)
			local waiting = named(pieces, "Waiting_")
			t.expect(#waiting).toBe(1)
			t.expect(waiting[1].name).toBe("Waiting_3_5")
			local wx, wz = YardBlueprint.tileCenter(3, 5)
			t.expect(waiting[1].pos[1]).toBe(wx)
			t.expect(waiting[1].pos[3]).toBe(wz)
			t.expect(waiting[1].collide).toBe(false)

			local beam = YardBlueprint.beam(session.result)
			local ends = named(beam, "BeamEnd_")
			t.expect(#ends).toBe(1)
			t.expect(ends[1].name).toBe("BeamEnd_1")
			-- The starter beam runs west to east along row 3 and leaves the yard half a tile past the edge.
			local ex, ez = YardBlueprint.tileCenter(5.5, 3)
			t.expect(ends[1].pos).toEqual({ ex, YardBlueprint.BEAM_HEIGHT, ez })
			t.expect(ends[1].collide).toBe(false)
		end)

		t.it("gives the starter state the part counts the chunk 1 checks use", function()
			local session = Game.open(Game.newData(0, 0))
			local data = session.data
			t.expect(YardBlueprint.base(data.yardSize, session.terrain):count()).toBe(39)
			-- three crystal shards, one geode seam, one Waiting ring
			t.expect(YardBlueprint.pieces(data.yardSize, session.terrain, session.pieces, session.result):count())
				.toBe(5)
			-- one bar, one end marker
			t.expect(YardBlueprint.beam(session.result):count()).toBe(2)
		end)

		t.it("drops the Waiting ring once the beam reaches the crystal", function()
			local terrain = YardGen.starter()
			local pieces, result = traced(5, terrain, "m1@3,3;c1@3,5")
			t.expect(#named(YardBlueprint.pieces(5, terrain, pieces, result), "Waiting_")).toBe(0)
			-- Without a trace every crystal counts as unlit.
			local mixed = Layout.decode("c1@3,5;c2@1,1") :: Layout.Pieces
			local bp = YardBlueprint.pieces(5, terrain, mixed, nil)
			t.expect(#named(bp, "Waiting_3_5")).toBe(1)
			t.expect(#named(bp, "Waiting_1_1")).toBe(1)
		end)

		t.it("puts no end marker where a mirror turns the beam", function()
			local terrain = YardGen.starter()
			local _, result = traced(5, terrain, "m1@3,3")
			t.expect(#result.segments).toBe(2)
			local ends = named(YardBlueprint.beam(result), "BeamEnd_")
			t.expect(#ends).toBe(1)
			t.expect(ends[1].name).toBe("BeamEnd_2")
			local ex, ez = YardBlueprint.tileCenter(3, 5.5)
			t.expect(ends[1].pos[1]).toBe(ex)
			t.expect(ends[1].pos[3]).toBe(ez)
		end)

		t.it("keeps the end marker small, so it does not hide the crystal next to it", function()
			-- Chunk 1's phone screenshot: the end ball was big and hid the crystal. Flip the starter's first mirror
			-- towards the crystal: the beam runs through (3,5) and ends half a tile past it.
			local terrain = YardGen.starter()
			local pieces, result = traced(5, terrain, "m1@3,3;c1@3,5")
			local ends = named(YardBlueprint.beam(result), "BeamEnd_")
			t.expect(#ends).toBe(1)
			local marker = ends[1]
			t.expect(marker.shape).toBe("Ball")
			-- A cap just wider than the bar it ends: 0.45 + 0.2 for a full-strength beam.
			t.expect(marker.size[1]).toBeCloseTo(0.65, 1e-9)
			-- Its edge stays well clear of the crystal's main shard (2 studs wide, on the tile centre).
			local cx, cz = YardBlueprint.tileCenter(3, 5)
			local away = math.sqrt((marker.pos[1] - cx) ^ 2 + (marker.pos[3] - cz) ^ 2) - marker.size[1] / 2
			t.expect(away).toBeAtLeast(2)
			local crystal = named(YardBlueprint.pieces(5, terrain, pieces, result), "Crystal_3_5")
			t.expect(marker.size[1]).toBeLessThan(crystal[1].size[1] / 2)
		end)

		t.it("never makes an end marker wider than its beam plus BEAM_END_EXTRA", function()
			local rng = Rng.new(77)
			for _ = 1, 40 do
				local size = rng:nextInt(Balance.START_YARD, Balance.MAX_YARD)
				local terrain = YardGen.generate(rng:nextInt(1, 100000))
				local pieces: Layout.Pieces = {}
				for _ = 1, rng:nextInt(0, 16) do
					local x, y = rng:nextInt(1, size), rng:nextInt(1, size)
					if YardGen.isFree(terrain, size, x, y) then
						local roll = rng:nextInt(1, 3)
						pieces[BeamSim.key(x, y)] = if roll == 1
							then { kind = "mirror", o = rng:nextInt(0, 1) }
							elseif roll == 2 then { kind = "prism", o = rng:nextInt(0, 1) }
							else { kind = "lens" }
					end
				end
				local result = BeamSim.trace(Layout.toGrid(size, terrain, pieces))
				local beam = YardBlueprint.beam(result)
				for _, marker in named(beam, "BeamEnd_") do
					local index = tonumber(string.match(marker.name :: string, "^BeamEnd_(%d+)$")) :: number
					local bar = beam.parts[index]
					local thick = math.min(bar.size[1], bar.size[2], bar.size[3])
					t.expect(marker.size[1]).toBeCloseTo(thick + YardBlueprint.BEAM_END_EXTRA, 1e-9)
					t.expect(marker.size[1]).toBeAtMost(1.1)
				end
			end
		end)

		t.it("marks each branch a prism makes", function()
			local terrain = YardGen.generate(8, { rockDensity = 0, entrySide = "W", entryIndex = 3 })
			local _, result = traced(7, terrain, "p0@3,3")
			local ends = named(YardBlueprint.beam(result), "BeamEnd_")
			t.expect(#ends).toBe(2)
			t.expect(#ends).toBe(#openEnds(result))
		end)

		t.it("marks exactly the open segment ends on random yards", function()
			local rng = Rng.new(2024)
			for _ = 1, 60 do
				local size = rng:nextInt(Balance.START_YARD, Balance.MAX_YARD)
				local terrain = YardGen.generate(rng:nextInt(1, 100000))
				local pieces: Layout.Pieces = {}
				for _ = 1, rng:nextInt(0, 20) do
					local x, y = rng:nextInt(1, size), rng:nextInt(1, size)
					if YardGen.isFree(terrain, size, x, y) then
						local roll = rng:nextInt(1, 4)
						pieces[BeamSim.key(x, y)] = if roll == 1
							then { kind = "mirror", o = rng:nextInt(0, 1) }
							elseif roll == 2 then { kind = "crystal", tier = 1 }
							elseif roll == 3 then { kind = "prism", o = rng:nextInt(0, 1) }
							else { kind = "tunnel", id = 1 }
					end
				end
				local result = BeamSim.trace(Layout.toGrid(size, terrain, pieces))
				local beam = YardBlueprint.beam(result)
				local expected: { string } = {}
				for _, index in openEnds(result) do
					table.insert(expected, `BeamEnd_{index}`)
				end
				local actual: { string } = {}
				for _, part in named(beam, "BeamEnd_") do
					table.insert(actual, part.name :: string)
				end
				t.expect(actual).toEqual(expected)
				t.expect(#beam.parts).toBe(#result.segments + #expected)

				local waiting = 0
				for key, piece in pieces do
					if piece.kind == "crystal" and result.pay[key] == nil then
						waiting += 1
						local x, y = BeamSim.xy(key)
						t.expect(#named(YardBlueprint.pieces(size, terrain, pieces, result), `Waiting_{x}_{y}`)).toBe(1)
					end
				end
				t.expect(#named(YardBlueprint.pieces(size, terrain, pieces, result), "Waiting_")).toBe(waiting)
			end
		end)
	end)

	t.describe("YardBlueprint.build", function()
		t.it("is valid for random yards and layouts", function()
			local rng = Rng.new(99)
			for _ = 1, 40 do
				local size = rng:nextInt(Balance.START_YARD, Balance.MAX_YARD)
				local terrain = YardGen.generate(rng:nextInt(1, 100000))
				local pieces: Layout.Pieces = {}
				for _ = 1, rng:nextInt(0, 30) do
					local x, y = rng:nextInt(1, size), rng:nextInt(1, size)
					if YardGen.isFree(terrain, size, x, y) then
						local roll = rng:nextInt(1, 5)
						pieces[BeamSim.key(x, y)] = if roll == 1
							then { kind = "mirror", o = rng:nextInt(0, 1) }
							elseif roll == 2 then { kind = "crystal", tier = rng:nextInt(1, Balance.MAX_TIER) }
							elseif roll == 3 then { kind = "prism", o = rng:nextInt(0, 1) }
							elseif roll == 4 then { kind = "lens" }
							else { kind = "tunnel", id = rng:nextInt(1, 2) }
					end
				end
				local result = BeamSim.trace(Layout.toGrid(size, terrain, pieces))
				local bp = YardBlueprint.build(size, terrain, pieces, result)
				t.expect(bp:validate()).toEqual({})
				t.expect(bp:count() < 900).toBe(true)
			end
		end)
	end)

	t.describe("Palette", function()
		t.it("converts hue, saturation and value", function()
			t.expect(Palette.hsv(0, 1, 1)).toEqual({ 255, 0, 0 })
			t.expect(Palette.hsv(120, 1, 1)).toEqual({ 0, 255, 0 })
			t.expect(Palette.hsv(240, 1, 1)).toEqual({ 0, 0, 255 })
			t.expect(Palette.hsv(360, 1, 1)).toEqual({ 255, 0, 0 })
			t.expect(Palette.hsv(77, 0, 1)).toEqual({ 255, 255, 255 })
			t.expect(Palette.hsv(77, 1, 0)).toEqual({ 0, 0, 0 })
		end)

		t.it("gives every tier a valid colour that differs from its neighbours", function()
			for tier = 1, Balance.MAX_TIER do
				local color = Palette.tier(tier)
				for _, component in color do
					t.expect(component >= 0 and component <= 255 and component % 1 == 0).toBe(true)
				end
				if tier > 1 then
					local previous = Palette.tier(tier - 1)
					local distance = math.abs(color[1] - previous[1])
						+ math.abs(color[2] - previous[2])
						+ math.abs(color[3] - previous[3])
					t.expect(distance >= 30).toBe(true)
				end
			end
			t.expect(Palette.tier(-3)).toEqual(Palette.tier(1))
			t.expect(Palette.tier(999)).toEqual(Palette.gold)
		end)

		t.it("mixes colours", function()
			t.expect(Palette.mix({ 0, 0, 0 }, { 200, 100, 50 }, 0.5)).toEqual({ 100, 50, 25 })
			t.expect(Palette.mix({ 10, 10, 10 }, { 200, 100, 50 }, 0)).toEqual({ 10, 10, 10 })
			t.expect(Palette.mix({ 10, 10, 10 }, { 200, 100, 50 }, 7)).toEqual({ 200, 100, 50 })
		end)
	end)
end
