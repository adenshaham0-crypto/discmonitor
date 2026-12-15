--!strict
-- YardBlueprint: the geometry of one yard as plain Blueprint data.
--
-- Pure: the same function draws a yard for the Roblox client (through BlueprintBuilder), for the
-- off-platform previewer and for the tests. The yard's origin is the centre of the full-size
-- grid on the top surface of the slab; +X is east, +Z is south, tile (1, 1) is the north-west
-- corner. A yard grows towards the south-east, so tiles never move when it expands.
--
-- The three layers are separate so the client can rebuild only what changed:
--   base   slab, tiles, rocks, geode shells, Sunseed       (changes when the yard grows)
--   pieces mirrors, crystals, prisms, lenses, tunnels      (changes with the layout)
--   beam   the light itself                                (changes with the layout)
--
-- Two kinds of marker parts have fixed names so engine checks can count them (Yard Toy Contract, chunk 1):
--   Waiting_<x>_<y>  in pieces: one per crystal the beam does not reach
--   BeamEnd_<n>      in beam: one per segment whose end is not the start of another segment; n is the
--                    segment's index in result.segments
-- How they look is a greybox guess. Chunk 1's phone screenshot showed the BeamEnd ball too big: it hid the
-- crystal next to it. Since chunk 2 it is a small cap just wider than its beam (BEAM_END_EXTRA).

local Balance = require("../Config/Balance")
local Palette = require("../Config/Palette")
local BeamSim = require("../Logic/BeamSim")
local Blueprint = require("../Logic/Blueprint")
local Layout = require("../Logic/Layout")
local Rng = require("../Util/Rng")
local YardGen = require("../Logic/YardGen")

local YardBlueprint = {}

YardBlueprint.TILE = 6
YardBlueprint.BEAM_HEIGHT = 2.4
-- How much wider than its beam the BeamEnd cap is, in studs.
YardBlueprint.BEAM_END_EXTRA = 0.2
local TILE = YardBlueprint.TILE
local MAX = Balance.MAX_YARD
local HALF = (MAX + 1) / 2

-- World X and Z of a tile's centre. Works for fractional tile coordinates too.
function YardBlueprint.tileCenter(x: number, y: number): (number, number)
	return (x - HALF) * TILE, (y - HALF) * TILE
end

-- The tile under a point on the slab, or nil if the point is outside the full-size grid.
function YardBlueprint.tileAt(worldX: number, worldZ: number): (number?, number?)
	local x = math.floor(worldX / TILE + HALF + 0.5)
	local y = math.floor(worldZ / TILE + HALF + 0.5)
	if x < 1 or x > MAX or y < 1 or y > MAX then
		return nil, nil
	end
	return x, y
end

local function tileName(prefix: string, x: number, y: number): string
	return `{prefix}_{x}_{y}`
end

-- Centre and side length of the slab for a yard of `size`: the open tiles plus a one-tile porch
-- on the north and west sides, where the Sunseed stands. The island grows with the yard.
function YardBlueprint.slab(size: number): (number, number, number)
	local side = (size + 1) * TILE + 3
	local centreX, centreZ = YardBlueprint.tileCenter(size / 2, size / 2)
	return centreX, centreZ, side
end

function YardBlueprint.base(size: number, terrain: YardGen.Terrain): Blueprint.Blueprint
	local bp = Blueprint.new()
	local cx, cz, slab = YardBlueprint.slab(size)

	bp:block({ slab, 4, slab }, { cx, -2, cz }, Palette.slab, { name = "Slab" })
	-- A keel underneath so the slab reads as a floating island.
	bp:block({ slab * 0.7, 3, slab * 0.7 }, { cx, -5.5, cz }, Palette.slabEdge, { name = "Keel", collide = false })
	bp:block({ slab * 0.4, 3, slab * 0.4 }, { cx, -8.5, cz }, Palette.slabEdge, { name = "Keel", collide = false })
	for _, side in { -1, 1 } do
		local at = side * (slab / 2 - 0.25)
		local trim: Blueprint.Options = { material = "Neon", collide = false, shadow = false, name = "Trim" }
		bp:block({ slab, 0.3, 0.5 }, { cx, 0.05, cz + at }, Palette.trim, trim)
		bp:block({ 0.5, 0.3, slab }, { cx + at, 0.05, cz }, Palette.trim, trim)
	end

	for y = 1, size do
		for x = 1, size do
			local wx, wz = YardBlueprint.tileCenter(x, y)
			bp:block(
				{ TILE - 0.3, 0.2, TILE - 0.3 },
				{ wx, 0.1, wz },
				if (x + y) % 2 == 0 then Palette.tileA else Palette.tileB,
				{ name = tileName("Tile", x, y), tags = { "YardTile" }, shadow = false }
			)
		end
	end

	for key in terrain.rocks do
		local x, y = BeamSim.xy(key)
		if x <= size and y <= size then
			local wx, wz = YardBlueprint.tileCenter(x, y)
			local rng = Rng.new(terrain.seed * 131 + key)
			local name = tileName("Rock", x, y)
			bp:block({ 3.6, 2.6, 3.2 }, { wx, 1.3, wz }, Palette.rock, {
				material = "Slate",
				rot = { 0, rng:nextInt(0, 89), 0 },
				name = name,
			})
			bp:wedge({ 2.4, 2, 2.6 }, { wx + 1.3, 1, wz - 1.1 }, Palette.rockDark, {
				material = "Slate",
				rot = { 0, rng:nextInt(0, 359), 0 },
				name = name,
			})
			bp:wedge({ 2, 1.5, 2.2 }, { wx - 1.4, 0.75, wz + 1.2 }, Palette.rockDark, {
				material = "Slate",
				rot = { 0, rng:nextInt(0, 359), 0 },
				name = name,
			})
		end
	end

	for _, geode in terrain.geodes do
		if geode.x <= size and geode.y <= size then
			local wx, wz = YardBlueprint.tileCenter(geode.x, geode.y)
			bp:ball(4.2, { wx, 2.1, wz }, Palette.geodeShell, {
				material = "Granite",
				name = tileName("Geode", geode.x, geode.y),
				tags = { "Geode" },
			})
		end
	end

	-- The Sunseed: a caged spark one tile outside the edge it fires across.
	local sx, sy = BeamSim.start(terrain.entry, size)
	local wx, wz = YardBlueprint.tileCenter(sx, sy)
	bp:cylinder(3.4, 1, { wx, 0.5, wz }, Palette.pedestal, { name = "SunseedBase" })
	bp:ball(2.4, { wx, YardBlueprint.BEAM_HEIGHT, wz }, Palette.sunseed, {
		material = "Neon",
		name = "Sunseed",
		shadow = false,
		light = { range = 60, brightness = 1.2, color = Palette.sunseed },
	})
	for _, offset in { { 1.5, 1.5 }, { -1.5, 1.5 }, { 1.5, -1.5 }, { -1.5, -1.5 } } do
		bp:cylinder(0.25, 3.6, { wx + offset[1], 1.8, wz + offset[2] }, Palette.gold, {
			material = "Metal",
			name = "SunseedCage",
			collide = false,
		})
	end
	return bp
end

local function crystal(
	bp: Blueprint.Blueprint,
	wx: number,
	wz: number,
	tier: number,
	lit: boolean,
	seed: number,
	name: string
)
	local rng = Rng.new(seed)
	local color = if lit then Palette.tier(tier) else Palette.mix(Palette.dull, Palette.tier(tier), 0.25)
	local material = if lit then "Neon" else "Glass"
	local height = 3 + 0.22 * tier
	local shards = 3 + (if tier >= 6 then 1 else 0) + (if tier >= 12 then 1 else 0)
	for index = 1, shards do
		local tall = if index == 1 then height else height * rng:nextRange(0.45, 0.8)
		local wide = if index == 1 then 2 else rng:nextRange(1.1, 1.6)
		local angle = math.rad((index - 1) * (360 / math.max(1, shards - 1)) + rng:nextRange(-25, 25))
		local away = if index == 1 then 0 else rng:nextRange(1.2, 1.7)
		bp:block(
			{ wide, tall, wide },
			{ wx + math.cos(angle) * away, tall / 2 + 0.2, wz + math.sin(angle) * away },
			color,
			{
				material = material,
				rot = { if index == 1 then 0 else rng:nextRange(-14, 14), rng:nextRange(0, 90), rng:nextRange(-14, 14) },
				transparency = if lit then 0 else 0.25,
				name = name,
				shadow = false,
			}
		)
	end
end

function YardBlueprint.pieces(
	size: number,
	terrain: YardGen.Terrain,
	pieces: Layout.Pieces,
	result: BeamSim.Result?
): Blueprint.Blueprint
	local bp = Blueprint.new()
	local pay = if result then result.pay else {}

	local keys: { number } = {}
	for key in pieces do
		table.insert(keys, key)
	end
	table.sort(keys)

	for _, key in keys do
		local piece = pieces[key]
		local x, y = BeamSim.xy(key)
		local wx, wz = YardBlueprint.tileCenter(x, y)
		if piece.kind == "crystal" then
			local lit = pay[key] ~= nil
			crystal(bp, wx, wz, piece.tier or 1, lit, terrain.seed * 977 + key, tileName("Crystal", x, y))
			if not lit then
				-- A faint gold ring under a dull crystal: this one is waiting for the beam.
				bp:cylinder(4.6, 0.12, { wx, 0.27, wz }, Palette.mix(Palette.dull, Palette.beam, 0.5), {
					material = "Neon",
					transparency = 0.55,
					name = tileName("Waiting", x, y),
					collide = false,
					shadow = false,
				})
			end
		elseif piece.kind == "mirror" then
			-- "/" runs from south-west to north-east, "\" from north-west to south-east.
			local yaw = if piece.o == 1 then -45 else 45
			local name = tileName("Mirror", x, y)
			bp:cylinder(2.2, 0.5, { wx, 0.45, wz }, Palette.pedestal, { name = name })
			bp:block({ 5.4, 3.2, 0.3 }, { wx, 2.3, wz }, Palette.mirror, {
				material = "Glass",
				transparency = 0.35,
				rot = { 0, yaw, 0 },
				name = name,
			})
			bp:block({ 5.6, 0.25, 0.45 }, { wx, 4.0, wz }, Palette.trim, {
				material = "Neon",
				rot = { 0, yaw, 0 },
				name = name,
				collide = false,
				shadow = false,
			})
		elseif piece.kind == "prism" then
			local name = tileName("Prism", x, y)
			bp:cylinder(2.6, 0.5, { wx, 0.45, wz }, Palette.pedestal, { name = name })
			-- Two wedges back to back make a triangular prism.
			bp:wedge({ 2.6, 3, 1.5 }, { wx, 2.2, wz - 0.75 }, Palette.glass, {
				material = "Glass",
				transparency = 0.3,
				name = name,
			})
			bp:wedge({ 2.6, 3, 1.5 }, { wx, 2.2, wz + 0.75 }, Palette.glass, {
				material = "Glass",
				transparency = 0.3,
				rot = { 0, 180, 0 },
				name = name,
			})
			bp:ball(0.8, { wx, 4.1, wz }, if piece.o == 1 then Palette.warn else Palette.good, {
				material = "Neon",
				name = name,
				collide = false,
				shadow = false,
			})
		elseif piece.kind == "lens" then
			local name = tileName("Lens", x, y)
			bp:cylinder(2.2, 0.5, { wx, 0.45, wz }, Palette.pedestal, { name = name })
			bp:cylinder(3.8, 0.35, { wx, 2.6, wz }, Palette.glass, {
				material = "Glass",
				transparency = 0.4,
				rot = { 0, 45, 0 },
				name = name,
			})
			bp:cylinder(4.2, 0.2, { wx, 2.6, wz }, Palette.beamFocused, {
				material = "Neon",
				transparency = 0.5,
				rot = { 0, 45, 0 },
				name = name,
				collide = false,
				shadow = false,
			})
		elseif piece.kind == "tunnel" then
			local name = tileName("Tunnel", x, y)
			local color = Palette.tunnel[piece.id or 1] or Palette.tunnel[1]
			bp:cylinder(4.4, 0.4, { wx, 0.4, wz }, color, { material = "Neon", name = name, shadow = false })
			bp:cylinder(3.4, 0.5, { wx, 0.42, wz }, Palette.sea, { name = name, collide = false })
			for _, side in { -1, 1 } do
				bp:block({ 0.5, 3.6, 0.5 }, { wx + side * 1.9, 1.8, wz + side * 1.9 }, color, {
					material = "Neon",
					name = name,
					shadow = false,
				})
			end
		end
	end

	-- A geode's seam glows in its species colour once the beam reaches it.
	for _, geode in terrain.geodes do
		if geode.x <= size and geode.y <= size then
			local wx, wz = YardBlueprint.tileCenter(geode.x, geode.y)
			local lit = pay[geode.key] ~= nil
			local color = if lit then Palette.species(geode.species) else Palette.dull
			bp:cylinder(4.5, 0.35, { wx, 2.1, wz }, color, {
				material = if lit then "Neon" else "Glass",
				rot = { 0, 0, 62 },
				name = tileName("GeodeSeam", geode.x, geode.y),
				collide = false,
				shadow = false,
			})
		end
	end
	return bp
end

-- Thickness of a beam bar: thin after a prism, thick while focused by a lens.
local function beamThickness(power: number): number
	return math.clamp(0.25 + 0.2 * power, 0.2, 0.9)
end

function YardBlueprint.beam(result: BeamSim.Result): Blueprint.Blueprint
	local bp = Blueprint.new()
	local height = YardBlueprint.BEAM_HEIGHT
	for index, segment in result.segments do
		local x1, z1 = YardBlueprint.tileCenter(segment.x1, segment.y1)
		local x2, z2 = YardBlueprint.tileCenter(segment.x2, segment.y2)
		local length = math.abs(x2 - x1) + math.abs(z2 - z1)
		if length > 0 then
			local thick = beamThickness(segment.power)
			local horizontal = math.abs(x2 - x1) > 0
			bp:block(
				if horizontal then { length, thick, thick } else { thick, thick, length },
				{ (x1 + x2) / 2, height, (z1 + z2) / 2 },
				if segment.power > 1 then Palette.beamFocused else Palette.beam,
				{
					material = "Neon",
					transparency = if segment.power < 1 then 0.25 else 0,
					collide = false,
					shadow = false,
					name = `Beam_{index}`,
				}
			)
		end
	end

	-- Where the light stops: every segment end that does not start another segment (a wall, a rock, a loop,
	-- a tunnel mouth). Added after all the bars, so bar n is still bp.parts[n]. A small cap, only a little wider
	-- than the bar it ends, so it never hides a piece standing next to it.
	local starts: { [string]: boolean } = {}
	for _, segment in result.segments do
		starts[`{segment.x1},{segment.y1}`] = true
	end
	for index, segment in result.segments do
		if not starts[`{segment.x2},{segment.y2}`] then
			local wx, wz = YardBlueprint.tileCenter(segment.x2, segment.y2)
			local diameter = beamThickness(segment.power) + YardBlueprint.BEAM_END_EXTRA
			bp:ball(diameter, { wx, height, wz }, if segment.power > 1 then Palette.beamFocused else Palette.beam, {
				material = "Neon",
				collide = false,
				shadow = false,
				name = `BeamEnd_{index}`,
			})
		end
	end
	return bp
end

-- Everything at once: used by the previewer, and for other players' yards seen from afar.
function YardBlueprint.build(
	size: number,
	terrain: YardGen.Terrain,
	pieces: Layout.Pieces,
	result: BeamSim.Result
): Blueprint.Blueprint
	local bp = YardBlueprint.base(size, terrain)
	bp:merge(YardBlueprint.pieces(size, terrain, pieces, result))
	bp:merge(YardBlueprint.beam(result))
	return bp
end

return YardBlueprint
