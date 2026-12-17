--!strict
-- Scenery: the world around the local plot as plain Blueprint data (build/polish/spec.md 2.3, D57).
--
-- Pure: SceneController builds it on the owner's client, into the plot's Client folder through BlueprintBuilder;
-- tools/scenes/scenery.luau renders it off-platform, and Scenery.spec pins it. The server never draws it, and no
-- other player sees it.
--
-- A glass sea far below the floating island, a cyan pool of underglow beneath it (2·side across, so a rim of it
-- shows past the slab's edges), star glints scattered on the water in the clear strips beside the island, and small
-- islets at the sides of the view, two of them with a lantern. Coordinates are plot-local, the frame of
-- YardBlueprint: (cx, cz, side) = YardBlueprint.slab(size), and u = side / 39 scales everything with the island
-- (u = 1 at the starter size 5). The sea's top is SEA_DEPTH·u below the slab top; it is 640 studs across at every
-- size, so it fills the camera's view below the island (the camera's top edge looks 60 degrees down).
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
-- 667 x 375 and 20:9 for sizes 5, 8 and 11 (Scenery.spec). `lamp` marks the rows that carry the lanterns: 5 and 6,
-- the islets in the clear top corners of the phone view, where the slab hides nothing. A tier that does not build
-- every marked row (low builds 4) puts its lamps on its first islets instead (lampIslets), so every tier with 2 or
-- more islets has 2 lamps.
Scenery.ISLETS = {
	{ fx = -0.78, y = -10, fz = -0.04, r = 4.6, lamp = false },
	{ fx = 0.78, y = -12, fz = 0.10, r = 4.8, lamp = false },
	{ fx = -0.80, y = -16, fz = 0.24, r = 3.6, lamp = false },
	{ fx = 0.76, y = -9, fz = 0.36, r = 3.8, lamp = false },
	{ fx = 0.84, y = -18, fz = -0.42, r = 3.2, lamp = true },
	{ fx = -0.84, y = -20, fz = -0.50, r = 3.0, lamp = true },
} :: { Islet }

-- The side of the starter slab (size 5): u = side / UNIT_SIDE.
local UNIT_SIDE = 39
local SEA_SIZE = 640
local GLINT_SEED = 4099
local ISLET_SEED = 7000
-- The underglow disc's diameter, as a share of the side: wider than the slab, so a rim of it shows around the island.
local UNDERGLOW_SPAN = 2.0
-- A glint drawn in the island's column (|dx| below this share of the side, at any dz: from the game camera the slab
-- covers most of that band of sea, near and far) is drawn again, at most GLINT_REDRAWS times; the last draw is kept.
-- So the glints land in the clear sea strips between the slab and the HUD columns.
local GLINT_HIDDEN = 0.85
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

-- Which of the first `islets` rows carry a lamp, and how many: the rows marked `lamp` when all of them are built,
-- else the first rows, as many as are marked (and at most `islets`). High and medium (6 islets) light 5 and 6; low
-- (4 islets) lights 1 and 2. build and count both read this, so they always agree.
local function lampIslets(islets: number): ({ [number]: boolean }, number)
	local marked: { number } = {}
	for index, row in Scenery.ISLETS do
		if row.lamp then
			table.insert(marked, index)
		end
	end
	local lit: { [number]: boolean } = {}
	local lamps = 0
	if #marked == 0 or marked[#marked] <= islets then
		for _, index in marked do
			lit[index] = true
			lamps += 1
		end
	else
		for index = 1, math.min(#marked, islets) do
			lit[index] = true
			lamps += 1
		end
	end
	return lit, lamps
end

-- The exact number of parts build gives for `params`, at any size: 1 + sheen + 1 + glints + (5·islets + lamps) +
-- (drift > 0 and 1 or 0). The lamps are 2 whenever islets >= 2 (every tier), which is section 2.3's 5·islets + 2.
function Scenery.count(params: Quality.Params): number
	local islets = isletCount(params)
	local _, lamps = lampIslets(islets)
	return 1
		+ (if params.sheen then 1 else 0)
		+ 1
		+ math.max(0, math.floor(params.glints))
		+ 5 * islets
		+ lamps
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
		while math.abs(x - cx) < hidden and redraws < GLINT_REDRAWS do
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

local function islet(
	bp: Blueprint.Blueprint,
	index: number,
	lamp: boolean,
	cx: number,
	cz: number,
	side: number,
	u: number
)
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

	-- The lamp sits on the island side of the top, clear of both shards: (px - 0.3R, pz - 0.2R) on a right-hand islet
	-- and the mirror, (px + 0.3R, pz + 0.2R), on a left-hand one, so it never hides under a HUD column or in a shard.
	if lamp then
		local inward = if row.fx < 0 then -1 else 1
		bp:ball(
			0.7 * u,
			{ px - inward * 0.3 * radius, py + 1.1 * u, pz - inward * 0.2 * radius },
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
	bp:cylinder(UNDERGLOW_SPAN * side, 0.2, { cx, sea + 0.3, cz }, Palette.underglow, quiet("Underglow", "Neon", 0.82))

	glints(bp, math.max(0, math.floor(params.glints)), cx, cz, side, u)

	local islets = isletCount(params)
	local lit = lampIslets(islets)
	for index = 1, islets do
		islet(bp, index, lit[index] == true, cx, cz, side, u)
	end

	if params.drift > 0 then
		bp:block({ 1.6 * side, 1, 1.2 * side }, { cx, 10 * u, cz }, Palette.glint, quiet("Drift", "SmoothPlastic", 1))
	end
	return bp
end

return Scenery
