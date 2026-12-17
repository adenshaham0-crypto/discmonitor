--!strict
-- Scenery: the world around the local plot as plain Blueprint data (build/polish/spec.md 2.3, D57).
--
-- Pure: SceneController builds it on the owner's client, into the plot's Client folder through BlueprintBuilder;
-- tools/scenes/scenery.luau renders it off-platform, and Scenery.spec pins it. The server never draws it, and no
-- other player sees it.
--
-- A glass sea far below the floating island, a cyan pool of underglow beneath it, star glints scattered on the
-- water, and small islets at the sides of the view, two of them with a lantern. Coordinates are plot-local, the
-- frame of YardBlueprint: (cx, cz, side) = YardBlueprint.slab(size), and u = side / 39 scales everything with the
-- island (u = 1 at the starter size 5). The sea's top is SEA_DEPTH·u below the slab top; it is 640 studs across
-- at every size, so it fills the camera's view below the island (the camera's top edge looks 60 degrees down).
--
-- Every part is collide = false (so CanQuery is false: taps and rays pass through) and shadow = false. The tier's
-- Quality.Params choose how much is built; Scenery.count gives the exact part count without building, and at size
-- 5 it is 36 (low), 64 (medium) and 84 (high). The Drift part is invisible: SceneController hangs the drift
-- ParticleEmitter on it. No part here carries a light (lights are reserved for crystals, section 6).

local Blueprint = require("../Logic/Blueprint")
local Palette = require("../Config/Palette")
local Quality = require("../Logic/Quality")
local Rng = require("../Util/Rng")
local YardBlueprint = require("./YardBlueprint")

local Scenery = {}

export type Islet = { fx: number, y: number, fz: number, r: number, lamp: boolean }

-- How far below the slab top the sea's top lies, in u.
Scenery.SEA_DEPTH = 40

-- The islets, in build order: a tier builds the first `islets` rows. Position (cx + fx·side, y·u, cz + fz·side),
-- radius r·u. The positions were derived from target screen points on an iPhone 16 (852 x 393) and hold on
-- 667 x 375 and 20:9 for sizes 5, 8 and 11 (Scenery.spec).
Scenery.ISLETS = {
	{ fx = -0.78, y = -10, fz = -0.04, r = 4.6, lamp = true },
	{ fx = 0.78, y = -12, fz = 0.10, r = 4.8, lamp = true },
	{ fx = -0.80, y = -16, fz = 0.24, r = 3.6, lamp = false },
	{ fx = 0.76, y = -9, fz = 0.36, r = 3.8, lamp = false },
	{ fx = 0.84, y = -18, fz = -0.42, r = 3.2, lamp = false },
	{ fx = -0.84, y = -20, fz = -0.50, r = 3.0, lamp = false },
} :: { Islet }

-- The side of the starter slab (size 5): u = side / UNIT_SIDE.
local UNIT_SIDE = 39
local SEA_SIZE = 640
local GLINT_SEED = 4099
local ISLET_SEED = 7000
-- A glint drawn under the island (|dx| and |dz| both below this share of the side) is drawn again, at most
-- GLINT_REDRAWS times; the last draw is kept.
local GLINT_HIDDEN = 0.6
local GLINT_REDRAWS = 8
-- Every GLINT_TINT_EVERY-th glint is half trim, so the field is not one flat white.
local GLINT_TINT_EVERY = 6

local function quiet(name: string, material: string, transparency: number?): Blueprint.Options
	return { name = name, material = material, transparency = transparency, collide = false, shadow = false }
end

-- How many of the ISLETS rows a tier builds.
local function isletCount(params: Quality.Params): number
	return math.clamp(math.floor(params.islets), 0, #Scenery.ISLETS)
end

-- How many of those rows carry a lamp.
local function lampCount(islets: number): number
	local lamps = 0
	for index = 1, islets do
		if Scenery.ISLETS[index].lamp then
			lamps += 1
		end
	end
	return lamps
end

-- The exact number of parts build gives for `params`, at any size: 1 + sheen + 1 + glints + (5·islets + lamps) +
-- (drift > 0 and 1 or 0). The lamps are 2 whenever islets >= 2 (every tier), which is section 2.3's 5·islets + 2.
function Scenery.count(params: Quality.Params): number
	local islets = isletCount(params)
	return 1
		+ (if params.sheen then 1 else 0)
		+ 1
		+ math.max(0, math.floor(params.glints))
		+ 5 * islets
		+ lampCount(islets)
		+ (if params.drift > 0 then 1 else 0)
end

local function glints(bp: Blueprint.Blueprint, count: number, cx: number, cz: number, side: number, u: number)
	local rng = Rng.new(GLINT_SEED)
	local y = -Scenery.SEA_DEPTH * u + 0.45
	local hidden = GLINT_HIDDEN * side
	local tinted = Palette.mix(Palette.glint, Palette.trim, 0.5)
	for index = 1, count do
		local x = cx + side * rng:nextRange(-1.6, 1.6)
		local z = cz + side * rng:nextRange(-1.0, 0.55)
		local redraws = 0
		while math.abs(x - cx) < hidden and math.abs(z - cz) < hidden and redraws < GLINT_REDRAWS do
			x = cx + side * rng:nextRange(-1.6, 1.6)
			z = cz + side * rng:nextRange(-1.0, 0.55)
			redraws += 1
		end
		local diameter = u * rng:nextRange(0.35, 0.75)
		local transparency = rng:nextRange(0.15, 0.5)
		local color = if index % GLINT_TINT_EVERY == 0 then tinted else Palette.glint
		bp:ball(diameter, { x, y, z }, color, quiet("Glint", "Neon", transparency))
	end
end

local function islet(bp: Blueprint.Blueprint, index: number, cx: number, cz: number, side: number, u: number)
	local row = Scenery.ISLETS[index]
	local px, py, pz = cx + row.fx * side, row.y * u, cz + row.fz * side
	local radius = row.r * u
	local yaw = 37 * index
	local rng = Rng.new(ISLET_SEED + index)
	local under = py - 0.6 * u

	bp:cylinder(2 * radius, 1.2 * u, { px, py, pz }, Palette.islet, quiet("IsletTop", "Slate"))
	local rock = quiet("IsletRock", "Slate")
	rock.rot = { 180, yaw, 0 }
	bp:wedge({ 1.6 * radius, 1.5 * radius, 0.9 * radius }, { px, under - 0.75 * radius, pz }, Palette.isletDark, rock)
	local spur = quiet("IsletRock", "Slate")
	spur.rot = { 180, yaw + 90, 0 }
	local a = math.rad(yaw)
	bp:wedge(
		{ 1.1 * radius, 1.0 * radius, 0.7 * radius },
		{ px + 0.3 * radius * math.cos(a), under - 0.5 * radius, pz + 0.3 * radius * math.sin(a) },
		Palette.isletDark,
		spur
	)

	-- Two glass shards standing on the top, at (+0.35R, -0.2R) and (-0.35R, +0.2R).
	local top = py + 0.6 * u
	for j = 1, 2 do
		local sign = if j == 1 then 1 else -1
		local height = u * rng:nextRange(1.4, 2.4)
		local shard = quiet("IsletShard", "Glass", 0.2)
		shard.rot = { rng:nextRange(-12, 12), rng:nextRange(0, 90), rng:nextRange(-12, 12) }
		local color = Palette.mix(Palette.dull, Palette.tier(2 + 3 * ((index + j) % 4)), 0.35)
		bp:block(
			{ 0.55 * u, height, 0.55 * u },
			{ px + sign * 0.35 * radius, top + height / 2, pz - sign * 0.2 * radius },
			color,
			shard
		)
	end

	if row.lamp then
		bp:ball(
			0.7 * u,
			{ px - 0.3 * radius, py + 1.1 * u, pz + 0.2 * radius },
			Palette.lantern,
			quiet("IsletLamp", "Neon")
		)
	end
end

-- The scenery of a yard of `size` at the budget of `params`: Sea, SeaSheen (if sheen), Underglow, the glints, the
-- islets and Drift (if drift > 0), in that order. Deterministic: the same size and params give the same blueprint.
function Scenery.build(size: number, params: Quality.Params): Blueprint.Blueprint
	local bp = Blueprint.new()
	local cx, cz, side = YardBlueprint.slab(size)
	local u = side / UNIT_SIDE
	local sea = -Scenery.SEA_DEPTH * u

	bp:block({ SEA_SIZE, 1, SEA_SIZE }, { cx, sea - 0.5, cz }, Palette.seaDeep, quiet("Sea", "SmoothPlastic"))
	if params.sheen then
		bp:block(
			{ SEA_SIZE, 0.2, SEA_SIZE },
			{ cx, sea + 0.15, cz },
			Palette.seaSheen,
			quiet("SeaSheen", "ForceField", 0)
		)
	end
	bp:cylinder(1.5 * side, 0.2, { cx, sea + 0.3, cz }, Palette.underglow, quiet("Underglow", "Neon", 0.82))

	glints(bp, math.max(0, math.floor(params.glints)), cx, cz, side, u)

	for index = 1, isletCount(params) do
		islet(bp, index, cx, cz, side, u)
	end

	if params.drift > 0 then
		bp:block({ 1.6 * side, 1, 1.2 * side }, { cx, 10 * u, cz }, Palette.glint, quiet("Drift", "SmoothPlastic", 1))
	end
	return bp
end

return Scenery
