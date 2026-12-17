--!strict
-- YardView: the fixed camera that looks down at the yard, and the maths that turns a tap into a tile
-- (Yard Toy Contract 4.5, D50).
--
-- Pure: no Roblox types, so it runs under Lune. Every point is plot-local studs as a { x, y, z } table, in the
-- frame of YardBlueprint: +X is east, +Z is south, tile (1, 1) is the north-west corner, the slab top is
-- Y = 0 and the tile tops are Y = PLANE_Y. BuildController turns a pose into a camera with
-- YardRenderer.origin(plot) * CFrame.lookAt(eye, target), and turns a tap into a plot-local ray in that same
-- frame before calling tileUnder. YardRenderer.origin is the frame the drawing uses, worked out from the plot's
-- Index attribute; it equals plot:GetPivot() while plots are unrotated and the pivot replicates (contract 2.6).
--
-- The camera looks north, down at PITCH degrees, so north is the top of the screen and east is the right.
-- It frames tile columns 0..size (column 0 is the porch on the west where the Sunseed and the avatar stand)
-- and rows 1..size, plus a quarter tile of margin on every side. It is centred left to right and top to
-- bottom, and as close as the screen allows.
--
-- Screen coordinates in project and screenRay are normalised: -1 is the left or bottom edge of the view,
-- 1 the right or top edge.
--
-- Polish pass 1 (D57, build/polish/spec.md 3.4 and 4.2) adds the framing fix for wide-HUD screens: the HUD's two
-- columns cover the sides of the view, and on a 4:3 or 16:10 tablet the yard, framed for the whole screen, runs
-- under them. `clears` tells whether every tile column stays between the columns' inner edges (HudLayout.innerEdges,
-- in the same normalised x), and `poseClear` returns pose() itself when it does (every phone but the smallest), or
-- else a pose panned along world X by the least that clears, and pulled back only when no pan alone can. Pitch and
-- field of view never change.

local HudLayout = require("../Config/HudLayout")
local YardBlueprint = require("./YardBlueprint")

local YardView = {}

export type Vec3 = { number }
export type Pose = { eye: Vec3, target: Vec3, fov: number }
-- The inner edges of the HUD's columns in normalised screen x (-1 the left edge of the view, 1 the right).
export type Edges = { left: number, right: number }

YardView.PITCH = 75 -- degrees below the horizon
YardView.FOV = 30 -- vertical field of view in degrees
-- The top of a tile (YardBlueprint.base: 0.2 studs thick, standing on the slab top at Y = 0). Taps are read on
-- this plane.
YardView.PLANE_Y = 0.2
-- Extra room around the framed tiles, in studs: a quarter tile.
YardView.MARGIN = YardBlueprint.TILE / 4

local DEFAULT_ASPECT = 16 / 9
local SEARCH_STEPS = 60
-- poseClear: how far the eye may be pulled back along its view, as a multiple of pose()'s distance to the target,
-- and how many halvings the search for the smallest pull that clears takes.
local CLEAR_PULL_MAX = 1.8
local CLEAR_STEPS = 24
-- poseClear: how far inside the clear limit, in normalised x, a pan puts the tile edge it moves, so rounding in
-- project can never leave that edge a hair outside (about a millionth of a pixel on any screen).
local CLEAR_SLACK = 1e-9
-- YardView.pose keeps this many poses, by size and then by clean aspect, so the same arguments give the same table.
local POSE_MEMO_MAX = 64
local poseMemo: { [number]: { [number]: Pose } } = {}
local poseMemoCount = 0

local function finite(value: any): boolean
	return type(value) == "number" and value == value and value ~= math.huge and value ~= -math.huge
end

local function isVec3(value: any): boolean
	return type(value) == "table" and finite(value[1]) and finite(value[2]) and finite(value[3])
end

local function sub(a: Vec3, b: Vec3): Vec3
	return { a[1] - b[1], a[2] - b[2], a[3] - b[3] }
end

local function dot(a: Vec3, b: Vec3): number
	return a[1] * b[1] + a[2] * b[2] + a[3] * b[3]
end

local function cross(a: Vec3, b: Vec3): Vec3
	return { a[2] * b[3] - a[3] * b[2], a[3] * b[1] - a[1] * b[3], a[1] * b[2] - a[2] * b[1] }
end

local function unit(a: Vec3): Vec3
	local length = math.sqrt(dot(a, a))
	return { a[1] / length, a[2] / length, a[3] / length }
end

local function cot(angle: number): number
	return math.cos(angle) / math.sin(angle)
end

local function cleanAspect(aspect: any): number
	return if finite(aspect) and aspect > 0 then aspect else DEFAULT_ASPECT
end

-- The framed rectangle on the tile plane: west, north, east, south edges in plot-local studs.
local function frame(size: number): (number, number, number, number)
	local west, north = YardBlueprint.tileCenter(-0.5, 0.5)
	local east, south = YardBlueprint.tileCenter(size + 0.5, size + 0.5)
	local margin = YardView.MARGIN
	return west - margin, north - margin, east + margin, south + margin
end

-- The camera's axes: forward, right and up. CFrame.lookAt(eye, target) with the default up vector (+Y) gives
-- the same right and up.
local function axes(pose: Pose): (Vec3, Vec3, Vec3)
	local forward = unit(sub(pose.target, pose.eye))
	local right = unit(cross(forward, { 0, 1, 0 }))
	local up = cross(right, forward)
	return forward, right, up
end

-- The pose YardView.pose describes, computed afresh; `ratio` is already clean.
local function computePose(size: number, ratio: number): Pose
	local pitch = math.rad(YardView.PITCH)
	local half = math.rad(YardView.FOV) / 2
	local tanHalfWidth = math.tan(half) * ratio

	local west, north, east, south = frame(size)
	local long = south - north
	local wide = east - west

	-- The camera height above the tile plane that puts the near edge at `beta` below the middle and the far edge
	-- at `beta` above it.
	local function heightFor(beta: number): number
		return long / (cot(pitch - beta) - cot(pitch + beta))
	end
	-- How far in front of the camera, along its view, the near edge is.
	local function nearDepth(beta: number): number
		return heightFor(beta) * math.cos(beta) / math.sin(pitch + beta)
	end
	local needDepth = (wide / 2) / tanHalfWidth

	local beta = math.min(half, math.pi / 2 - pitch)
	if nearDepth(beta) < needDepth then
		-- Narrow screen: find the largest beta whose near edge still fits across. nearDepth grows as beta shrinks.
		local fits, tooWide = 0, beta
		for _ = 1, SEARCH_STEPS do
			local middle = (fits + tooWide) / 2
			if middle > 0 and nearDepth(middle) >= needDepth then
				fits = middle
			else
				tooWide = middle
			end
		end
		beta = if fits > 0 then fits else tooWide / 2
	end

	local height = heightFor(beta)
	local eyeZ = south + height * cot(pitch + beta)
	local centreX = (west + east) / 2
	local planeY = YardView.PLANE_Y
	local pose: Pose = {
		eye = { centreX, planeY + height, eyeZ },
		-- Where the middle of the view meets the tile plane.
		target = { centreX, planeY, eyeZ - height * cot(pitch) },
		fov = YardView.FOV,
	}
	-- Frozen, because YardView.pose hands the same table to every caller.
	table.freeze(pose.eye :: any)
	table.freeze(pose.target :: any)
	table.freeze(pose :: any)
	return pose
end

-- Where the camera stands and looks for a yard of `size` on a screen `aspect` wide (width / height).
--
-- Seen from the side, the near (south) edge of the frame is `beta` below the middle of the view and the far
-- (north) edge `beta` above it, so the yard sits in the middle top to bottom. The largest beta that fits the
-- screen gives the closest camera: half the field of view, unless the near edge is too wide for the screen;
-- then beta is made smaller, which lifts the camera until it fits.
--
-- The same (size, aspect) gives the same table every time, frozen (polish pass 1: poseClear returns this very table
-- when the HUD does not cover the yard, so a caller can tell with rawequal that nothing moved). Up to POSE_MEMO_MAX
-- poses are kept; then the memo starts again.
function YardView.pose(size: number, aspect: number): Pose
	local ratio = cleanAspect(aspect)
	local memoBySize = if size == size then poseMemo[size] else nil
	local remembered = if memoBySize ~= nil then memoBySize[ratio] else nil
	if remembered ~= nil then
		return remembered
	end
	local pose = computePose(size, ratio)
	if size == size then
		if poseMemoCount >= POSE_MEMO_MAX then
			table.clear(poseMemo)
			poseMemoCount = 0
		end
		local bySize = poseMemo[size]
		if bySize == nil then
			bySize = {}
			poseMemo[size] = bySize
		end
		bySize[ratio] = pose
		poseMemoCount += 1
	end
	return pose
end

-- Where a plot-local point appears in the view of `pose`: normalised screen x and y, and its depth along the
-- view (negative when the point is behind the camera).
function YardView.project(pose: Pose, aspect: number, point: Vec3): (number, number, number)
	local forward, right, up = axes(pose)
	local half = math.rad(pose.fov) / 2
	local offset = sub(point, pose.eye)
	local depth = dot(offset, forward)
	local x = dot(offset, right) / depth / (math.tan(half) * cleanAspect(aspect))
	local y = dot(offset, up) / depth / math.tan(half)
	return x, y, depth
end

-- The plot-local ray through a normalised screen point, as Camera:ScreenPointToRay gives it once moved into
-- plot space: it starts at the eye. The direction is not of unit length.
function YardView.screenRay(pose: Pose, aspect: number, x: number, y: number): (Vec3, Vec3)
	local forward, right, up = axes(pose)
	local tanHalf = math.tan(math.rad(pose.fov) / 2)
	local across = x * tanHalf * cleanAspect(aspect)
	local upward = y * tanHalf
	local direction = {
		forward[1] + right[1] * across + up[1] * upward,
		forward[2] + right[2] * across + up[2] * upward,
		forward[3] + right[3] * across + up[3] * upward,
	}
	return { pose.eye[1], pose.eye[2], pose.eye[3] }, direction
end

-- Where a ray meets the horizontal plane Y = planeY: its X and Z. nil when the ray runs parallel to the plane,
-- points away from it, or any input is not a finite number.
function YardView.hitPlane(origin: Vec3, direction: Vec3, planeY: number): (number?, number?)
	if not isVec3(origin) or not isVec3(direction) or not finite(planeY) then
		return nil, nil
	end
	local dy = direction[2]
	if dy == 0 then
		return nil, nil
	end
	local distance = (planeY - origin[2]) / dy
	if not (distance >= 0) then
		return nil, nil
	end
	local x = origin[1] + direction[1] * distance
	local z = origin[3] + direction[3] * distance
	if not finite(x) or not finite(z) then
		return nil, nil
	end
	return x, z
end

-- The tile a ray points at, read on the tile tops. nil outside the current yard of `size`: the porch, the sea,
-- tiles the yard has not grown into yet, or a ray that misses the plane.
function YardView.tileUnder(origin: Vec3, direction: Vec3, size: number): (number?, number?)
	local worldX, worldZ = YardView.hitPlane(origin, direction, YardView.PLANE_Y)
	if worldX == nil or worldZ == nil or not finite(size) then
		return nil, nil
	end
	local x, y = YardBlueprint.tileAt(worldX, worldZ)
	if x == nil or y == nil or x > size or y > size then
		return nil, nil
	end
	return x, y
end

-- The shortest on-screen side, in pixels, of the smallest tile of a yard of `size` seen through pose(size,
-- aspect) on a screen `viewportHeight` pixels tall. A tile here is its full 6-stud square, the area a tap
-- counts for. The far (north) row is the smallest; its tiles are measured across their far edge and from top
-- to bottom.
function YardView.tilePixels(size: number, aspect: number, viewportHeight: number): number
	local ratio = cleanAspect(aspect)
	local pose = YardView.pose(size, ratio)
	local halfWidthPixels = ratio * viewportHeight / 2
	local halfHeightPixels = viewportHeight / 2
	local planeY = YardView.PLANE_Y
	local smallest = math.huge
	for y = 1, size do
		for x = 1, size do
			local west, north = YardBlueprint.tileCenter(x - 0.5, y - 0.5)
			local east, south = YardBlueprint.tileCenter(x + 0.5, y + 0.5)
			local nwX, nwY = YardView.project(pose, ratio, { west, planeY, north })
			local neX = YardView.project(pose, ratio, { east, planeY, north })
			local swX, swY = YardView.project(pose, ratio, { west, planeY, south })
			local seX = YardView.project(pose, ratio, { east, planeY, south })
			local across = math.min(neX - nwX, seX - swX) * halfWidthPixels
			local tall = (nwY - swY) * halfHeightPixels
			smallest = math.min(smallest, across, tall)
		end
	end
	return smallest
end

-- The outer edges of tile columns 1..size (the porch, column 0, is left out) and of rows 1..size, on the tile plane:
-- west, north, east, south in plot-local studs.
local function tileArea(size: number): (number, number, number, number)
	local west, north = YardBlueprint.tileCenter(0.5, 0.5)
	local east, south = YardBlueprint.tileCenter(size + 0.5, size + 0.5)
	return west, north, east, south
end

-- True when every tile column 1..size, on both the near (south) and the far (north) row, appears in front of the
-- camera and between `edges.left + CLEAR_PAD` and `edges.right - CLEAR_PAD` in normalised screen x. Only the sides
-- are checked: the HUD's columns are what a tile could run under.
function YardView.clears(pose: Pose, aspect: number, size: number, edges: Edges): boolean
	local ratio = cleanAspect(aspect)
	local pad = HudLayout.CLEAR_PAD
	local low, high = edges.left + pad, edges.right - pad
	local west, north, east, south = tileArea(size)
	local planeY = YardView.PLANE_Y
	for _, z in { north, south } do
		for _, x in { west, east } do
			local screenX, _, depth = YardView.project(pose, ratio, { x, planeY, z })
			if not (depth > 0) or not (screenX >= low and screenX <= high) then
				return false
			end
		end
	end
	return true
end

-- pose(size, aspect) itself (the same table) when it clears `edges`. Otherwise a pose with the same pitch and field
-- of view, with eye and target moved together along world X by the smallest shift that brings every tile column
-- between `edges.left + CLEAR_PAD` and `edges.right - CLEAR_PAD` (the overshooting edge lands CLEAR_SLACK inside its
-- limit), never by more than the shift that centres the near row of tiles between the two edges. A frame that
-- overshoots by a hair is panned by a hair: the pan grows from nothing as the overshoot does, so the porch, the
-- Sunseed and the avatar keep their place on a small phone. Only when the tiles are wider than the gap, so that no pan
-- clears, is the eye also pulled back from the target along the view, by a factor between 1 and CLEAR_PULL_MAX, the
-- smallest that clears (a binary search of CLEAR_STEPS halvings), with the least pan for that pull; when even the
-- largest pull does not clear, that pose is returned.
function YardView.poseClear(size: number, aspect: number, edges: Edges): Pose
	local ratio = cleanAspect(aspect)
	local base = YardView.pose(size, ratio)
	if YardView.clears(base, ratio, size, edges) then
		return base
	end

	local pad = HudLayout.CLEAR_PAD
	local low, high = edges.left + pad + CLEAR_SLACK, edges.right - pad - CLEAR_SLACK
	local west, north, east, south = tileArea(size)
	local planeY = YardView.PLANE_Y
	local centreX = (west + east) / 2
	local middle = (edges.left + edges.right) / 2
	local tanHalfWidth = math.tan(math.rad(base.fov) / 2) * ratio
	-- pose() looks straight north, so the view runs in the Y-Z plane, its direction does not depend on X, and the
	-- camera's right is world +X: a point at depth d along the view is at x = (X - eyeX) / (d * tanHalfWidth) on
	-- screen, and moving eye and target by s along X moves it by -s / (d * tanHalfWidth).
	local back = sub(base.eye, base.target)
	local forward = unit({ -back[1], -back[2], -back[3] })
	local nearPoint = { centreX, planeY, south }
	-- What `clears` looks at: the outer tile columns on the near and the far row.
	local corners: { Vec3 } = {
		{ west, planeY, north },
		{ east, planeY, north },
		{ west, planeY, south },
		{ east, planeY, south },
	}

	local function pulled(factor: number): Pose
		-- Unpulled, the eye is pose()'s own, to the bit: a pan moves X alone.
		local eye = if factor == 1
			then base.eye
			else {
				base.target[1] + back[1] * factor,
				base.target[2] + back[2] * factor,
				base.target[3] + back[3] * factor,
			}
		-- The shift that centres the near row between the edges.
		local depth = dot(sub(nearPoint, eye), forward)
		local centring = centreX - middle * depth * tanHalfWidth - eye[1]
		-- The shifts that keep every corner within [low, high]: x <= high needs
		-- s >= X - eyeX - high * d * tanHalfWidth, and x >= low needs s <= X - eyeX - low * d * tanHalfWidth.
		-- A corner behind the camera leaves none.
		local least, most = -math.huge, math.huge
		for _, corner in corners do
			local cornerDepth = dot(sub(corner, eye), forward)
			if not (cornerDepth > 0) then
				least, most = math.huge, -math.huge
				break
			end
			local across = corner[1] - eye[1]
			least = math.max(least, across - high * cornerDepth * tanHalfWidth)
			most = math.min(most, across - low * cornerDepth * tanHalfWidth)
		end
		local shift = centring
		if least <= most then
			-- The least move into [least, most], held between no move and centring.
			local move = if least > 0 then least elseif most < 0 then most else 0
			local capLow, capHigh = math.min(0, centring), math.max(0, centring)
			shift = if move < capLow then capLow elseif move > capHigh then capHigh else move
		end
		return {
			eye = { eye[1] + shift, eye[2], eye[3] },
			target = { base.target[1] + shift, base.target[2], base.target[3] },
			fov = base.fov,
		}
	end

	local first = pulled(1)
	if YardView.clears(first, ratio, size, edges) then
		return first
	end
	local fails, fits = 1, CLEAR_PULL_MAX
	for _ = 1, CLEAR_STEPS do
		local factor = (fails + fits) / 2
		if YardView.clears(pulled(factor), ratio, size, edges) then
			fits = factor
		else
			fails = factor
		end
	end
	return pulled(fits)
end

return YardView
