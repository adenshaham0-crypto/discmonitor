--!strict
-- The scenery around the starter plot for tools/preview.luau (build/polish/spec.md 7.1, P1): YardBlueprint.base of
-- the starter yard plus Scenery.build(5, Quality.PARAMS.high).
--
--   lune run tools/preview.luau tools/scenes/scenery.luau build/polish/scenery.png 0 75
--
-- yaw 0 and pitch 75 are the game camera's angles (YardView: it looks north, 75 degrees down). The renderer is
-- orthographic and frames everything it draws, so a 640-stud sea would shrink the island to a speck. The view is
-- chosen with the SCENERY_VIEW environment variable:
--   near (default)  the sea and its sheen trimmed to the band the glints, islets and underglow use; every other part
--                   as built.
--   full            every part exactly as built, the whole 640-stud sea included (a wide view).
--   game            what an iPhone 16 (852 x 393, YardView.pose(5, 852 / 393)) shows through the game camera: every
--                   part is moved and scaled about its centre by the camera's perspective (big flat blocks and the
--                   underglow disc are cut into small plates first, so the slab keeps its trapezoid), parts whose
--                   centre is off screen are dropped, and the sea becomes a backdrop that fills the screen behind
--                   everything. Render it with yaw 0, pitch 75 and a width of 1704 for a 2x phone screen. The HUD
--                   columns (HudLayout: 15% left, 14% right) are not drawn; they cover the outer strips.
-- SCENERY_TIER=low|medium|high (default high) picks the tier's Quality.PARAMS; a phone starts at medium.
-- The renderer has no ForceField material: the sheen, transparency 0 in the game, is drawn at SHEEN_SEE_THROUGH so
-- the sea shows through it as it does through the shimmer in Roblox. Lighting, bloom, neon glow, the atmosphere and
-- the drift motes are not drawn at all.
local process = require("@lune/process")

local Blueprint = require("../../src/shared/Logic/Blueprint")
local Palette = require("../../src/shared/Config/Palette")
local Quality = require("../../src/shared/Logic/Quality")
local Scenery = require("../../src/shared/World/Scenery")
local YardBlueprint = require("../../src/shared/World/YardBlueprint")
local YardGen = require("../../src/shared/Logic/YardGen")
local YardView = require("../../src/shared/World/YardView")

local SIZE = 5
local PHONE_ASPECT = 852 / 393
local SHEEN_SEE_THROUGH = 0.8
-- Big flat parts are cut into pieces at most this wide (studs) before the perspective warp: blocks wider than
-- PIECE, and upright discs wider than DISC_MIN (the underglow; an islet top is small enough to warp whole).
local PIECE = 1.5
local DISC_MIN = 20

type Vec3 = { number }

local function copy(spec: Blueprint.PartSpec): Blueprint.PartSpec
	return {
		shape = spec.shape,
		size = table.clone(spec.size),
		pos = table.clone(spec.pos),
		color = table.clone(spec.color),
		rot = if spec.rot then table.clone(spec.rot) else nil,
		material = spec.material,
		transparency = spec.transparency,
		collide = spec.collide,
		shadow = spec.shadow,
		name = spec.name,
	}
end

local function scene(): Blueprint.Blueprint
	local tier = Quality.PARAMS[process.env.SCENERY_TIER :: any] or Quality.PARAMS.high
	local bp = Blueprint.new()
	bp:merge(YardBlueprint.base(SIZE, YardGen.starter()))
	bp:merge(Scenery.build(SIZE, tier))
	for _, spec in bp.parts do
		if spec.name == "SeaSheen" then
			spec.transparency = SHEEN_SEE_THROUGH
		end
	end
	return bp
end

-- The sea and its sheen cut down to the band around the island that the glints, the islets and the underglow use.
-- The glints end 0.55·side and the islets about 0.46·side south of the centre (0.7·side keeps a 0.15·side margin
-- past the glints); the underglow disc (2·side across) reaches further, so the
-- south edge is taken from the built disc, with a small margin, so the disc never hangs past the sea.
local function near(full: Blueprint.Blueprint): Blueprint.Blueprint
	local cx, cz, side = YardBlueprint.slab(SIZE)
	local reach = 0.7 * side
	for _, spec in full.parts do
		if spec.name == "Underglow" then
			-- An upright cylinder's size is { height, diameter, diameter }.
			reach = math.max(reach, spec.size[3] / 2 + 0.05 * side)
		end
	end
	local west, east = cx - 1.75 * side, cx + 1.75 * side
	local north, south = cz - 1.15 * side, cz + reach
	local out = Blueprint.new()
	for _, spec in full.parts do
		local part = copy(spec)
		if part.name == "Sea" or part.name == "SeaSheen" then
			part.size = { east - west, part.size[2], south - north }
			part.pos = { (west + east) / 2, part.pos[2], (north + south) / 2 }
		end
		out:add(part)
	end
	return out
end

local function sub(a: Vec3, b: Vec3): Vec3
	return { a[1] - b[1], a[2] - b[2], a[3] - b[3] }
end

local function dot(a: Vec3, b: Vec3): number
	return a[1] * b[1] + a[2] * b[2] + a[3] * b[3]
end

local function unit(a: Vec3): Vec3
	local length = math.sqrt(dot(a, a))
	return { a[1] / length, a[2] / length, a[3] / length }
end

local function cross(a: Vec3, b: Vec3): Vec3
	return { a[2] * b[3] - a[3] * b[2], a[3] * b[1] - a[1] * b[3], a[1] * b[2] - a[2] * b[1] }
end

-- A big flat part cut into a grid of pieces at most PIECE studs wide in X and Z, so that each piece can take its
-- own perspective scale: an unrotated block, or an upright cylinder (a disc, as a grid of plates inside its circle).
local function pieces(spec: Blueprint.PartSpec): { Blueprint.PartSpec }
	local width, height, depth = spec.size[1], spec.size[2], spec.size[3]
	local disc = false
	if spec.shape == "Cylinder" and spec.rot ~= nil and spec.rot[1] == 0 and spec.rot[2] == 0 and spec.rot[3] == 90 then
		-- Upright cylinder: the axis (local X) is world Y.
		width, height, depth = spec.size[2], spec.size[1], spec.size[3]
		disc = width > DISC_MIN
	end
	local block = spec.shape == "Block" and spec.rot == nil and (width > PIECE or depth > PIECE)
	if not block and not disc then
		return { spec }
	end
	local nx = math.ceil(width / PIECE)
	local nz = math.ceil(depth / PIECE)
	local w, d = width / nx, depth / nz
	local out: { Blueprint.PartSpec } = {}
	for i = 1, nx do
		for k = 1, nz do
			local dx, dz = -width / 2 + (i - 0.5) * w, -depth / 2 + (k - 0.5) * d
			if disc and (dx / (width / 2)) ^ 2 + (dz / (depth / 2)) ^ 2 > 1 then
				continue
			end
			local part = copy(spec)
			part.shape = "Block"
			part.rot = nil
			part.size = { w, height, d }
			part.pos = { spec.pos[1] + dx, spec.pos[2], spec.pos[3] + dz }
			table.insert(out, part)
		end
	end
	return out
end

-- The phone's view through the game camera, flattened so that the orthographic renderer at yaw 0, pitch 75 draws
-- it in perspective (see the header).
local function game(full: Blueprint.Blueprint): Blueprint.Blueprint
	local pose = YardView.pose(SIZE, PHONE_ASPECT)
	local eye = pose.eye
	local forward = unit(sub(pose.target, eye))
	local right = unit(cross(forward, { 0, 1, 0 }))
	local up = cross(right, forward)
	local tanHalf = math.tan(math.rad(pose.fov) / 2)
	-- Lateral offsets are scaled to the depth of the view's centre.
	local reference = math.sqrt(dot(sub(pose.target, eye), sub(pose.target, eye)))
	local halfWidth, halfHeight = reference * tanHalf * PHONE_ASPECT, reference * tanHalf

	local out = Blueprint.new()
	local deepest = 0
	for _, spec in full.parts do
		if spec.name == "Sea" or spec.name == "SeaSheen" then
			continue
		end
		for _, part in pieces(spec) do
			local offset = sub(part.pos, eye)
			local depth = dot(offset, forward)
			if depth <= 1 then
				continue
			end
			local k = reference / depth
			local x, y = dot(offset, right) * k, dot(offset, up) * k
			if math.abs(x) > halfWidth or math.abs(y) > halfHeight then
				continue
			end
			part.pos = {
				eye[1] + forward[1] * depth + right[1] * x + up[1] * y,
				eye[2] + forward[2] * depth + right[2] * x + up[2] * y,
				eye[3] + forward[3] * depth + right[3] * x + up[3] * y,
			}
			part.size = { part.size[1] * k, part.size[2] * k, part.size[3] * k }
			deepest = math.max(deepest, depth)
			out:add(part)
		end
	end

	-- The sea fills the screen behind everything: a camera-facing backdrop (local Z is the view's back direction at
	-- rot {-75, 0, 0}), and the sheen just in front of it.
	local pitch = YardView.PITCH
	for _, layer in
		{
			{ name = "Sea", depth = deepest + 6, color = Palette.seaDeep, transparency = 0 },
			{
				name = "SeaSheen",
				depth = deepest + 5,
				color = Palette.seaSheen,
				transparency = SHEEN_SEE_THROUGH,
			},
		}
	do
		out:block({ 2 * halfWidth, 2 * halfHeight, 0.1 }, {
			eye[1] + forward[1] * layer.depth,
			eye[2] + forward[2] * layer.depth,
			eye[3] + forward[3] * layer.depth,
		}, layer.color, { name = layer.name, rot = { -pitch, 0, 0 }, transparency = layer.transparency })
	end
	return out
end

return function(): Blueprint.Blueprint
	local view = process.env.SCENERY_VIEW or "near"
	local full = scene()
	if view == "full" then
		return full
	elseif view == "game" then
		return game(full)
	end
	return near(full)
end
