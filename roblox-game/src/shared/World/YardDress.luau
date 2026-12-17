--!strict
-- YardDress: the client's dress on the local yard, as plain Blueprint data (build/polish/spec.md 2.4, D57).
--
-- Pure. DressController builds it into the plot's `Client/Dress` Model after every YardRenderer.drawn, so the
-- dress always matches the drawing: every part is derived from YardBlueprint.pieces and from the beam's segments,
-- never from a guess of its own.
--   dress     crystal caps (two Wedges per shard, a gable on each shard's top), and for every lit crystal a Core (an
--             invisible ball that carries the light and the motes) and a halo (a Neon disc plus a tile-coloured
--             occluder on top of it, which leaves a 0.45-stud ring, since there is no torus); a glint on each mirror.
--             Capped by params.maxDress, Sunseed included.
--   sunseed   the brass cage the client draws over the server's gold one (whose 4 SunseedCage parts the client hides
--             with LocalTransparencyModifier), and the corona around the seed. 13 parts, none gold.
--   beamPath  the bars' end points at BEAM_HEIGHT, in segment order: the sleeves and the bead follow it.
--   sleeveEnds  where each sleeve's two Attachments go: the bar's ends, moved at a 90-degree joint so that the two
--             flat-ended bands cover the corner once (no notch outside the turn, no doubled square inside it).
-- Every part is collide = false and shadow = false. Exact counts (YardDress.spec): the starter (c1@3,5, unlit) is 19
-- on medium and high and 13 on low; after m1@3,3 (lit) it is 23 and 22.

local BeamSim = require("../Logic/BeamSim")
local Blueprint = require("../Logic/Blueprint")
local Layout = require("../Logic/Layout")
local Palette = require("../Config/Palette")
local Quality = require("../Logic/Quality")
local YardBlueprint = require("./YardBlueprint")
local YardGen = require("../Logic/YardGen")

local YardDress = {}

export type Path = { { a: Blueprint.Vec3, b: Blueprint.Vec3, power: number, index: number } }

-- A cap is CAP_RATIO times as tall as its shard is wide.
YardDress.CAP_RATIO = 0.9

-- Parts YardDress.sunseed always has (4 bars, 8 crown bars, the corona). The dress's maxDress counts them first.
local SUNSEED_PARTS = 13

-- Caps (lead tuning after the P2 art review: lit caps read flat from the game camera, so they mix further toward the
-- warmer `beam`): a lit cap is mix(tier, beam, 0.55); an unlit one is a faint warm tint of the dull glass,
-- mix(dull, beam, 0.2), so an unlit crystal still reads as crystal.
local LIT_CAP_MIX = 0.55
local UNLIT_CAP_MIX = 0.2
local UNLIT_TRANSPARENCY = 0.25

-- Lit crystal extras.
local CORE_DIAMETER = 0.6
local CORE_Y = 1.2
local CORE_LIGHT_RANGE = 12
local CORE_LIGHT_BRIGHTNESS = 1.2
local HALO_HEIGHT = 0.06
local HALO_OUTER_DIAMETER = 4.8
local HALO_OUTER_Y = 0.24
local HALO_OUTER_TRANSPARENCY = 0.55
local HALO_INNER_DIAMETER = 3.9
local HALO_INNER_Y = 0.25

-- Mirror glints (medium and high: params.unlitCaps). 0.5 thick across the 0.3 glass and transparency 0.2 (lead
-- tuning after the P2 art review: at 0.34 and 0.45 the glint was faint).
local GLINT_SIZE = { 0.3, 2.8, 0.5 }
local GLINT_Y = 2.3
local GLINT_TRANSPARENCY = 0.2

-- The Sunseed's cage and corona.
local CAGE_BAR_DIAMETER = 0.3
local CAGE_BAR_HEIGHT = 3.8
local CAGE_BAR_OFFSET = 1.5
local CROWN_SIZE = { 0.28, 0.28, 1.5 }
local CROWN_RADIUS = 1.75
local CROWN_Y = 3.75
local CROWN_BARS = 8
local CORONA_DIAMETER = 3.4
local CORONA_TRANSPARENCY = 0.75

-- Row-major 3x3 product a * b.
local function multiply(a: { number }, b: { number }): { number }
	local m = table.create(9, 0)
	for row = 0, 2 do
		for col = 1, 3 do
			m[row * 3 + col] = a[row * 3 + 1] * b[col] + a[row * 3 + 2] * b[3 + col] + a[row * 3 + 3] * b[6 + col]
		end
	end
	return m
end

-- m * v for a row-major 3x3 m.
local function apply(m: { number }, v: Blueprint.Vec3): Blueprint.Vec3
	return {
		m[1] * v[1] + m[2] * v[2] + m[3] * v[3],
		m[4] * v[1] + m[5] * v[2] + m[6] * v[3],
		m[7] * v[1] + m[8] * v[2] + m[9] * v[3],
	}
end

-- The Orientation (degrees, applied Y, X, Z) of a rotation matrix from Blueprint.rotationMatrix: its inverse.
function YardDress.toEuler(m: { number }): Blueprint.Vec3
	return {
		math.deg(math.asin(math.clamp(-m[6], -1, 1))),
		math.deg(math.atan2(m[3], m[9])),
		math.deg(math.atan2(m[4], m[5])),
	}
end

local function options(name: string, material: string, transparency: number?, rot: Blueprint.Vec3?): Blueprint.Options
	return {
		name = name,
		material = material,
		transparency = transparency,
		rot = rot,
		collide = false,
		shadow = false,
	}
end

local function tileName(prefix: string, x: number, y: number): string
	return `{prefix}_{x}_{y}`
end

-- The two cap wedges on one shard, appended to `into`.
local function capShard(
	into: { Blueprint.PartSpec },
	shard: Blueprint.PartSpec,
	color: Palette.Color,
	material: string,
	transparency: number?,
	name: string
)
	local w, h = shard.size[1], shard.size[2]
	local capH = YardDress.CAP_RATIO * w
	local m = Blueprint.rotationMatrix(shard.rot)
	local p = shard.pos
	-- The tall faces of the two wedges meet on the shard's centre line, as in YardBlueprint's prism.
	for _, side in { { -1, 0 }, { 1, 180 } } do
		local offset = apply(m, { 0, h / 2 + capH / 2, side[1] * w / 4 })
		local rot = YardDress.toEuler(multiply(m, Blueprint.rotationMatrix({ 0, side[2], 0 })))
		local scratch = Blueprint.new()
		table.insert(
			into,
			scratch:wedge(
				{ w, capH, w / 2 },
				{ p[1] + offset[1], p[2] + offset[2], p[3] + offset[3] },
				color,
				options(name, material, transparency, rot)
			)
		)
	end
end

-- Crystals by tier descending, then key ascending (the order of the dress's lights, motes and cap).
local function byTierThenKey(pieces: Layout.Pieces): (number, number) -> boolean
	return function(a: number, b: number): boolean
		local ta, tb = pieces[a].tier or 1, pieces[b].tier or 1
		if ta ~= tb then
			return ta > tb
		end
		return a < b
	end
end

-- Caps, cores, halos and mirror glints for the drawing of `pieces` and `result`, in priority order (lit crystals,
-- mirror glints, unlit caps), cut so that the dress and the Sunseed together stay within params.maxDress. A group
-- (one crystal's parts, or one glint) is kept whole or not at all, and nothing after the first group that does not
-- fit is kept.
function YardDress.dress(
	size: number,
	terrain: YardGen.Terrain,
	pieces: Layout.Pieces,
	result: BeamSim.Result?,
	params: Quality.Params
): Blueprint.Blueprint
	local pay = if result then result.pay else {}
	local drawn = YardBlueprint.pieces(size, terrain, pieces, result)

	-- The shards of every crystal, by tile key, in drawing order.
	local shards: { [number]: { Blueprint.PartSpec } } = {}
	local lit: { number } = {}
	local unlit: { number } = {}
	for _, spec in drawn.parts do
		local xText, yText = string.match(spec.name or "", "^Crystal_(%d+)_(%d+)$")
		local x, y = tonumber(xText), tonumber(yText)
		if x == nil or y == nil then
			continue
		end
		local key = BeamSim.key(x, y)
		local piece = pieces[key]
		if piece == nil or piece.kind ~= "crystal" then
			continue
		end
		local list = shards[key]
		if list == nil then
			list = {}
			shards[key] = list
			table.insert(if pay[key] ~= nil then lit else unlit, key)
		end
		table.insert(list, spec)
	end
	local order = byTierThenKey(pieces)
	table.sort(lit, order)
	table.sort(unlit, order)

	local groups: { { Blueprint.PartSpec } } = {}

	for index, key in lit do
		local x, y = BeamSim.xy(key)
		local wx, wz = YardBlueprint.tileCenter(x, y)
		local tierColor = Palette.tier(pieces[key].tier or 1)
		local group: { Blueprint.PartSpec } = {}
		local scratch = Blueprint.new()
		local capColor = Palette.mix(tierColor, Palette.beam, LIT_CAP_MIX)
		for _, shard in shards[key] do
			capShard(group, shard, capColor, "Neon", nil, tileName("Cap", x, y))
		end
		local coreOptions = options(tileName("Core", x, y), "Neon", 1)
		if index <= params.lights then
			coreOptions.light = { range = CORE_LIGHT_RANGE, brightness = CORE_LIGHT_BRIGHTNESS, color = tierColor }
		end
		table.insert(group, scratch:ball(CORE_DIAMETER, { wx, CORE_Y, wz }, tierColor, coreOptions))
		table.insert(
			group,
			scratch:cylinder(
				HALO_OUTER_DIAMETER,
				HALO_HEIGHT,
				{ wx, HALO_OUTER_Y, wz },
				tierColor,
				options(tileName("HaloOuter", x, y), "Neon", HALO_OUTER_TRANSPARENCY)
			)
		)
		table.insert(
			group,
			scratch:cylinder(
				HALO_INNER_DIAMETER,
				HALO_HEIGHT,
				{ wx, HALO_INNER_Y, wz },
				if (x + y) % 2 == 0 then Palette.tileA else Palette.tileB,
				options(tileName("HaloInner", x, y), "SmoothPlastic", 0)
			)
		)
		table.insert(groups, group)
	end

	if params.unlitCaps then
		local mirrors: { number } = {}
		for key, piece in pieces do
			if piece.kind == "mirror" then
				table.insert(mirrors, key)
			end
		end
		table.sort(mirrors)
		for _, key in mirrors do
			local x, y = BeamSim.xy(key)
			local wx, wz = YardBlueprint.tileCenter(x, y)
			local yaw = if pieces[key].o == 1 then -45 else 45
			local scratch = Blueprint.new()
			table.insert(groups, {
				scratch:block(
					GLINT_SIZE,
					{ wx, GLINT_Y, wz },
					Palette.text,
					options(tileName("MirrorGlint", x, y), "Neon", GLINT_TRANSPARENCY, { 0, yaw, 0 })
				),
			})
		end

		local unlitColor = Palette.mix(Palette.dull, Palette.beam, UNLIT_CAP_MIX)
		for _, key in unlit do
			local x, y = BeamSim.xy(key)
			local group: { Blueprint.PartSpec } = {}
			for _, shard in shards[key] do
				capShard(group, shard, unlitColor, "Glass", UNLIT_TRANSPARENCY, tileName("Cap", x, y))
			end
			table.insert(groups, group)
		end
	end

	local bp = Blueprint.new()
	local budget = params.maxDress - SUNSEED_PARTS
	for _, group in groups do
		if #bp.parts + #group > budget then
			break
		end
		for _, spec in group do
			bp:add(spec)
		end
	end
	return bp
end

-- The client's Sunseed: 4 brass bars and an 8-bar brass crown over the server's hidden gold cage, and a corona
-- around the seed at beam height. 13 parts.
function YardDress.sunseed(size: number, terrain: YardGen.Terrain): Blueprint.Blueprint
	local bp = Blueprint.new()
	local sx, sy = BeamSim.start(terrain.entry, size)
	local wx, wz = YardBlueprint.tileCenter(sx, sy)
	for _, offset in { { 1, 1 }, { -1, 1 }, { 1, -1 }, { -1, -1 } } do
		bp:cylinder(
			CAGE_BAR_DIAMETER,
			CAGE_BAR_HEIGHT,
			{ wx + offset[1] * CAGE_BAR_OFFSET, CAGE_BAR_HEIGHT / 2, wz + offset[2] * CAGE_BAR_OFFSET },
			Palette.brass,
			options("CageBar", "Metal")
		)
	end
	for k = 0, CROWN_BARS - 1 do
		local degrees = k * 360 / CROWN_BARS
		local a = math.rad(degrees)
		-- Yaw -a turns the bar's long (local Z) axis along the crown's circle.
		bp:block(
			CROWN_SIZE,
			{ wx + CROWN_RADIUS * math.cos(a), CROWN_Y, wz + CROWN_RADIUS * math.sin(a) },
			Palette.brass,
			options("CageCrown", "Metal", nil, { 0, -degrees, 0 })
		)
	end
	bp:ball(
		CORONA_DIAMETER,
		{ wx, YardBlueprint.BEAM_HEIGHT, wz },
		Palette.sunseed,
		options("Corona", "Neon", CORONA_TRANSPARENCY)
	)
	return bp
end

-- Every bar of YardBlueprint.beam(result), as its two end points at BEAM_HEIGHT, in segment order. `index` is the
-- segment's index in result.segments, so entry n of the drawing is the part named Beam_<index>. Segments of zero
-- length draw no bar and are left out, as YardBlueprint.beam leaves them out.
function YardDress.beamPath(result: BeamSim.Result?): Path
	local path: Path = {}
	if result == nil then
		return path
	end
	local height = YardBlueprint.BEAM_HEIGHT
	for index, segment in result.segments do
		local x1, z1 = YardBlueprint.tileCenter(segment.x1, segment.y1)
		local x2, z2 = YardBlueprint.tileCenter(segment.x2, segment.y2)
		if math.abs(x2 - x1) + math.abs(z2 - z1) > 0 then
			table.insert(path, { a = { x1, height, z1 }, b = { x2, height, z2 }, power = segment.power, index = index })
		end
	end
	return path
end

-- The unit step of a path entry along its one axis, as (dx, dz).
local function heading(a: Blueprint.Vec3, b: Blueprint.Vec3): (number, number)
	return math.sign(b[1] - a[1]), math.sign(b[3] - a[3])
end

local function pointKey(v: Blueprint.Vec3): string
	return `{v[1]},{v[3]}`
end

-- Where the two Attachments of each sleeve go, by the entry's `index`, for the sleeves of `path` whose widths
-- `widths` gives (by index; a missing width is 0). A camera-facing band has flat ends, so two bands that meet centre
-- to centre at a turn leave a notch on the outside of the corner and a doubled square on the inside. At a joint
-- where an entry starts at another's end and turns 90 degrees, the incoming band therefore runs on by half the
-- widest band that turns off there, and the turning band starts half the incoming band's width later: the corner
-- square is then covered exactly once. A band that a straight continuation follows (or that continues one) keeps
-- its end, and the Sunseed's start and the beam's last end never move. The bar ends of beamPath are unchanged.
function YardDress.sleeveEnds(
	path: Path,
	widths: { [number]: number }
): { [number]: { a: Blueprint.Vec3, b: Blueprint.Vec3 } }
	local starting: { [string]: { number } } = {}
	local ending: { [string]: { number } } = {}
	for position, entry in path do
		local from, to = pointKey(entry.a), pointKey(entry.b)
		starting[from] = starting[from] or {}
		table.insert(starting[from], position)
		ending[to] = ending[to] or {}
		table.insert(ending[to], position)
	end
	-- Half the widest band among `others` that turns 90 degrees from heading (hx, hz), or 0 if one runs straight on.
	local function turning(others: { number }?, own: number, hx: number, hz: number): number
		local half = 0
		for _, position in others or {} do
			if position ~= own then
				local other = path[position]
				local ox, oz = heading(other.a, other.b)
				local dot = hx * ox + hz * oz
				if dot == 1 then
					return 0
				elseif dot == 0 then
					half = math.max(half, (widths[other.index] or 0) / 2)
				end
			end
		end
		return half
	end
	local ends: { [number]: { a: Blueprint.Vec3, b: Blueprint.Vec3 } } = {}
	for position, entry in path do
		local hx, hz = heading(entry.a, entry.b)
		local length = math.abs(entry.b[1] - entry.a[1]) + math.abs(entry.b[3] - entry.a[3])
		local reach = turning(starting[pointKey(entry.b)], position, hx, hz)
		local skip = math.min(turning(ending[pointKey(entry.a)], position, hx, hz), length / 2)
		ends[entry.index] = {
			a = { entry.a[1] + hx * skip, entry.a[2], entry.a[3] + hz * skip },
			b = { entry.b[1] + hx * reach, entry.b[2], entry.b[3] + hz * reach },
		}
	end
	return ends
end

return YardDress
