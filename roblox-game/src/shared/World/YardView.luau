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

local YardBlueprint = require("./YardBlueprint")

local YardView = {}

export type Vec3 = { number }
export type Pose = { eye: Vec3, target: Vec3, fov: number }

YardView.PITCH = 75 -- degrees below the horizon
YardView.FOV = 30 -- vertical field of view in degrees
-- The top of a tile (YardBlueprint.base: 0.2 studs thick, standing on the slab top at Y = 0). Taps are read on
-- this plane.
YardView.PLANE_Y = 0.2
-- Extra room around the framed tiles, in studs: a quarter tile.
YardView.MARGIN = YardBlueprint.TILE / 4

local DEFAULT_ASPECT = 16 / 9
local SEARCH_STEPS = 60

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

-- Where the camera stands and looks for a yard of `size` on a screen `aspect` wide (width / height).
--
-- Seen from the side, the near (south) edge of the frame is `beta` below the middle of the view and the far
-- (north) edge `beta` above it, so the yard sits in the middle top to bottom. The largest beta that fits the
-- screen gives the closest camera: half the field of view, unless the near edge is too wide for the screen;
-- then beta is made smaller, which lifts the camera until it fits.
function YardView.pose(size: number, aspect: number): Pose
	local ratio = cleanAspect(aspect)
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
	return {
		eye = { centreX, planeY + height, eyeZ },
		-- Where the middle of the view meets the tile plane.
		target = { centreX, planeY, eyeZ - height * cot(pitch) },
		fov = YardView.FOV,
	}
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

return YardView
