--!strict
local Balance = require("../../src/shared/Config/Balance")
local HudLayout = require("../../src/shared/Config/HudLayout")
local TestKit = require("../lib/TestKit")
local YardBlueprint = require("../../src/shared/World/YardBlueprint")
local YardView = require("../../src/shared/World/YardView")

-- The small phone of the contract (an iPhone SE in landscape), and a few other screens.
local SMALL_WIDTH, SMALL_HEIGHT = 667, 375
local SMALL = SMALL_WIDTH / SMALL_HEIGHT
local ASPECTS = { SMALL, 2532 / 1170, 4 / 3, 16 / 9, 1, 0.6 }
local EPSILON = 1e-6

-- The four corners of what the camera must show: columns 0..size, rows 1..size, a quarter tile of margin.
local function frameCorners(size: number): { YardView.Vec3 }
	local west, north = YardBlueprint.tileCenter(-0.5, 0.5)
	local east, south = YardBlueprint.tileCenter(size + 0.5, size + 0.5)
	local m = YardView.MARGIN
	local y = YardView.PLANE_Y
	return {
		{ west - m, y, north - m },
		{ east + m, y, north - m },
		{ west - m, y, south + m },
		{ east + m, y, south + m },
	}
end

-- The tile a tap at a plot-local point on the tile plane would hit, going through the screen like a real tap.
local function tapAt(size: number, aspect: number, wx: number, wz: number): (number?, number?)
	local pose = YardView.pose(size, aspect)
	local sx, sy = YardView.project(pose, aspect, { wx, YardView.PLANE_Y, wz })
	local origin, direction = YardView.screenRay(pose, aspect, sx, sy)
	return YardView.tileUnder(origin, direction, size)
end

-- Polish pass 1 (build/polish/spec.md 7.1, P4): the framing between the HUD's columns.
-- Phones in landscape, where every pose already clears the HUD, and tablets (4:3, the 11" iPad, 16:10), where it
-- does not.
local PHONES = { { 667, 375 }, { 852, 393 }, { 900, 405 }, { 932, 430 } }
local TABLETS = { { 1024, 768 }, { 1194, 834 }, { 1280, 800 } }
-- Screens whose framed tiles overshoot a HUD column yet fit between the two columns, so a pan alone clears them
-- (polish pass 1 tuning, input decision 1): the smallest phone (568 x 320, whose 5 x 5 overshoots the right column by
-- a third of a pixel) and a 1024 x 600 tablet (every size overshoots).
local PANNED = { { 568, 320 }, { 1024, 600 } }
-- Screens whose tiles are wider than the gap, so the eye is pulled back too: 4:3 and the 12.9" iPad.
local WHOLE_YARD = { { 1024, 768 }, { 2732, 2048 } }

local function edgesFor(width: number): YardView.Edges
	local left, right = HudLayout.innerEdges(width)
	return { left = left, right = right }
end

-- Normalised screen x of the outer edges of tile columns 1..size (the porch left out) on the near (south) row, the
-- widest on screen: west and east.
local function nearRowSpan(pose: YardView.Pose, size: number, aspect: number): (number, number)
	local west, south = YardBlueprint.tileCenter(0.5, size + 0.5)
	local east = YardBlueprint.tileCenter(size + 0.5, size + 0.5)
	local westX = YardView.project(pose, aspect, { west, YardView.PLANE_Y, south })
	local eastX = YardView.project(pose, aspect, { east, YardView.PLANE_Y, south })
	return westX, eastX
end

-- The eye's distance to the target.
local function distanceOf(pose: YardView.Pose): number
	local dx = pose.eye[1] - pose.target[1]
	local dy = pose.eye[2] - pose.target[2]
	local dz = pose.eye[3] - pose.target[3]
	return math.sqrt(dx * dx + dy * dy + dz * dz)
end

-- The pre-pass poses, pinned: YardView.pose as it stood before polish pass 1 (commit 6ca9717), printed to 17
-- digits. On a screen as wide as a phone in landscape (and on 4:3) the height limits the frame, so the pose depends
-- on the size alone; narrower screens lift the camera. Spec 3.4 keeps every phone pose bit-identical, so a change to
-- pose itself, not only to poseClear, fails here.
type PinnedPose = { size: number, aspect: number?, eye: { number }, target: { number } }
local PRE_PASS_WIDE: { PinnedPose } = {
	{ size = 5, eye = { -21, 57.357676649772976, -1.4999999999999964 }, target = { -21, 0.2, -16.815353299545905 } },
	{ size = 6, eye = { -18, 67.749981495186248, 4.5000000000000044 }, target = { -18, 0.2, -13.599962990372433 } },
	{ size = 7, eye = { -15, 78.142286340599512, 10.500000000000005 }, target = { -15, 0.2, -10.384572681198959 } },
	{ size = 8, eye = { -12, 88.53459118601279, 16.500000000000007 }, target = { -12, 0.2, -7.1691823720254888 } },
}
local PRE_PASS_NARROW: { PinnedPose } = {
	{
		size = 5,
		aspect = 1,
		eye = { -21, 74.3916006439635, 2.7941491860612997 },
		target = { -21, 0.2, -17.08543029166108 },
	},
	{
		size = 5,
		aspect = 0.6,
		eye = { -21, 121.34344243830606, 15.02147162343427 },
		target = { -21, 0.2, -17.438815946236037 },
	},
}

-- The pitch of a pose in degrees below the horizon.
local function pitchOf(pose: YardView.Pose): number
	local dy = pose.eye[2] - pose.target[2]
	local dz = pose.eye[3] - pose.target[3]
	return math.deg(math.atan2(dy, dz))
end

-- The tile a tap at (wx, wz) hits through the screen of `pose`, and where on the screen the point is.
local function tapThrough(
	pose: YardView.Pose,
	size: number,
	aspect: number,
	wx: number,
	wz: number
): (number?, number?, number, number)
	local sx, sy = YardView.project(pose, aspect, { wx, YardView.PLANE_Y, wz })
	local origin, direction = YardView.screenRay(pose, aspect, sx, sy)
	local x, y = YardView.tileUnder(origin, direction, size)
	return x, y, sx, sy
end

-- The shortest on-screen side, in pixels, of the smallest tile seen through `pose` (YardView.tilePixels' measure for
-- any pose).
local function tilePixelsOf(pose: YardView.Pose, size: number, aspect: number, viewportHeight: number): number
	local halfWidthPixels = aspect * viewportHeight / 2
	local halfHeightPixels = viewportHeight / 2
	local planeY = YardView.PLANE_Y
	local smallest = math.huge
	for y = 1, size do
		for x = 1, size do
			local west, north = YardBlueprint.tileCenter(x - 0.5, y - 0.5)
			local east, south = YardBlueprint.tileCenter(x + 0.5, y + 0.5)
			local nwX, nwY = YardView.project(pose, aspect, { west, planeY, north })
			local neX = YardView.project(pose, aspect, { east, planeY, north })
			local swX, swY = YardView.project(pose, aspect, { west, planeY, south })
			local seX = YardView.project(pose, aspect, { east, planeY, south })
			smallest =
				math.min(smallest, math.min(neX - nwX, seX - swX) * halfWidthPixels, (nwY - swY) * halfHeightPixels)
		end
	end
	return smallest
end

return function(t: TestKit.TestKit)
	t.describe("YardView.pose", function()
		t.it("uses the contract's pitch and field of view", function()
			t.expect(YardView.PITCH).toBe(75)
			t.expect(YardView.FOV).toBe(30)
			t.expect(YardView.MARGIN).toBe(YardBlueprint.TILE / 4)
			local pose = YardView.pose(5, SMALL)
			t.expect(pose.fov).toBe(30)
			local dy = pose.eye[2] - pose.target[2]
			local dz = pose.eye[3] - pose.target[3]
			t.expect(math.deg(math.atan2(dy, dz))).toBeCloseTo(75, 1e-9)
			-- Looks north: the eye is south of what it looks at, straight above the middle column.
			t.expect(dz).toBeGreaterThan(0)
			t.expect(pose.eye[1]).toBe(pose.target[1])
			t.expect(pose.target[2]).toBe(YardView.PLANE_Y)
		end)

		t.it("shows the whole frame, centred, as close as the screen allows", function()
			for size = Balance.START_YARD, Balance.MAX_YARD do
				for _, aspect in ASPECTS do
					local pose = YardView.pose(size, aspect)
					local xs: { number } = {}
					local ys: { number } = {}
					local tightest = 0
					for _, corner in frameCorners(size) do
						local x, y, depth = YardView.project(pose, aspect, corner)
						t.expect(depth).toBeGreaterThan(0)
						t.expect(math.abs(x)).toBeAtMost(1 + EPSILON)
						t.expect(math.abs(y)).toBeAtMost(1 + EPSILON)
						tightest = math.max(tightest, math.abs(x), math.abs(y))
						table.insert(xs, x)
						table.insert(ys, y)
					end
					-- One edge touches the side of the screen, so the camera could not come any closer.
					t.expect(tightest).toBeCloseTo(1, 1e-6)
					-- Centred: north-west mirrors north-east, and the top edge mirrors the bottom edge.
					t.expect(xs[1] + xs[2]).toBeCloseTo(0, 1e-9)
					t.expect(ys[1] + ys[3]).toBeCloseTo(0, 1e-6)
				end
			end
		end)

		t.it("survives a screen size that is not ready yet", function()
			for _, aspect in { 0, -1, 0 / 0, math.huge } :: { number } do
				local pose = YardView.pose(5, aspect)
				for _, value in { pose.eye[1], pose.eye[2], pose.eye[3], pose.target[3] } do
					t.expect(value == value and math.abs(value) < math.huge).toBe(true)
				end
			end
		end)
	end)

	t.describe("YardView.hitPlane", function()
		t.it("finds where a ray meets the plane", function()
			local x, z = YardView.hitPlane({ 1, 10, 2 }, { 0.5, -2, -1 }, 0)
			t.expect(x).toBeCloseTo(3.5, 1e-12)
			t.expect(z).toBeCloseTo(-3, 1e-12)
		end)

		t.it("returns nil for a ray that never reaches the plane", function()
			t.expect(YardView.hitPlane({ 0, 10, 0 }, { 1, 0, 0 }, 0)).toBeNil()
			t.expect(YardView.hitPlane({ 0, 10, 0 }, { 0, 1, 0 }, 0)).toBeNil()
		end)

		t.it("returns nil for junk instead of throwing", function()
			local nan = 0 / 0
			local junk: { { any } } = {
				{ nil, { 0, -1, 0 }, 0 },
				{ { 0, 10, 0 }, nil, 0 },
				{ { 0, 10, 0 }, { 0, -1, 0 }, nan },
				{ { nan, 10, 0 }, { 0, -1, 0 }, 0 },
				{ { 0, 10, 0 }, { 0, -1, math.huge }, 0 },
				{ { 0, 10 }, { 0, -1, 0 }, 0 },
				{ "eye", { 0, -1, 0 }, 0 },
				{ { 0, 10, 0 }, { "a", -1, 0 }, 0 },
			}
			for _, args in junk do
				local x, z = YardView.hitPlane(args[1], args[2], args[3])
				t.expect(x).toBeNil()
				t.expect(z).toBeNil()
			end
		end)
	end)

	t.describe("YardView.tileUnder", function()
		t.it("finds every tile of the yard through its own screen point", function()
			for size = Balance.START_YARD, Balance.MAX_YARD do
				for _, aspect in ASPECTS do
					for y = 1, size do
						for x = 1, size do
							local wx, wz = YardBlueprint.tileCenter(x, y)
							local hitX, hitY = tapAt(size, aspect, wx, wz)
							t.expect(hitX).toBe(x)
							t.expect(hitY).toBe(y)
							-- Near a corner of the tile still counts for it.
							local cornerX, cornerY = tapAt(size, aspect, wx - 2.8, wz + 2.8)
							t.expect(cornerX).toBe(x)
							t.expect(cornerY).toBe(y)
						end
					end
				end
			end
		end)

		t.it("finds the four corner tiles from the four corners of the frame on a small phone", function()
			for size = Balance.START_YARD, 8 do
				local corners = { { 1, 1 }, { size, 1 }, { 1, size }, { size, size } }
				for _, corner in corners do
					local wx, wz = YardBlueprint.tileCenter(corner[1], corner[2])
					local x, y = tapAt(size, SMALL, wx, wz)
					t.expect({ x, y }).toEqual(corner)
				end
			end
		end)

		t.it("returns nil outside the current yard", function()
			local size = 5
			local outside = {
				{ 0, 3 }, -- the porch, where the Sunseed stands
				{ 3, 0 }, -- the north porch
				{ 6, 3 }, -- a tile the yard has not grown into yet
				{ 3, 6 },
				{ -2, 3 }, -- the sea
				{ 3, 7 },
			}
			for _, place in outside do
				local wx, wz = YardBlueprint.tileCenter(place[1], place[2])
				local x, y = tapAt(size, SMALL, wx, wz)
				t.expect(x).toBeNil()
				t.expect(y).toBeNil()
			end
			-- A ray into the sky, and junk.
			t.expect(YardView.tileUnder({ 0, 50, 0 }, { 0, 1, 0 }, size)).toBeNil()
			t.expect(YardView.tileUnder({ 0, 50, 0 }, { 0, -1, 0 }, 0 / 0)).toBeNil()
			t.expect(YardView.tileUnder(nil :: any, { 0, -1, 0 }, size)).toBeNil()
		end)
	end)

	t.describe("YardView.tilePixels", function()
		t.it("keeps tiles big enough to tap on a 667 x 375 phone", function()
			local five = YardView.tilePixels(5, SMALL, SMALL_HEIGHT)
			local six = YardView.tilePixels(6, SMALL, SMALL_HEIGHT)
			local seven = YardView.tilePixels(7, SMALL, SMALL_HEIGHT)
			local eight = YardView.tilePixels(8, SMALL, SMALL_HEIGHT)
			t.expect(five).toBeAtLeast(44)
			t.expect(six).toBeAtLeast(44)
			t.expect(seven).toBeAtLeast(40)
			-- 8x8 is not asserted here: chunk 4 settles it on a phone (D55 item 1). The value is printed so it is seen.
			print(
				string.format(
					"    YardView.tilePixels at %dx%d: 5x5 %.1f, 6x6 %.1f, 7x7 %.1f, 8x8 %.1f px",
					SMALL_WIDTH,
					SMALL_HEIGHT,
					five,
					six,
					seven,
					eight
				)
			)
		end)

		t.it("gets smaller as the yard grows", function()
			local last = math.huge
			for size = Balance.START_YARD, Balance.MAX_YARD do
				local pixels = YardView.tilePixels(size, SMALL, SMALL_HEIGHT)
				t.expect(pixels).toBeLessThan(last)
				t.expect(pixels).toBeGreaterThan(0)
				last = pixels
			end
		end)

		t.it("scales with the screen height", function()
			t.expect(YardView.tilePixels(5, SMALL, 2 * SMALL_HEIGHT))
				.toBeCloseTo(2 * YardView.tilePixels(5, SMALL, SMALL_HEIGHT), 1e-9)
		end)

		t.it("keeps 5x5 tiles at least 60 px on a 1024 x 768 tablet, framed or cleared", function()
			local aspect = 1024 / 768
			t.expect(YardView.tilePixels(5, aspect, 768)).toBeAtLeast(60)
			t.expect(tilePixelsOf(YardView.poseClear(5, aspect, edgesFor(1024)), 5, aspect, 768)).toBeAtLeast(60)
		end)
	end)

	t.describe("YardView.pose memo", function()
		t.it("gives the same frozen table for the same size and aspect", function()
			local pose = YardView.pose(6, SMALL)
			t.expect(rawequal(pose, YardView.pose(6, SMALL))).toBe(true)
			t.expect(rawequal(pose, YardView.pose(7, SMALL))).toBe(false)
			t.expect(table.isfrozen(pose)).toBe(true)
			t.expect(table.isfrozen(pose.eye)).toBe(true)
			t.expect(table.isfrozen(pose.target)).toBe(true)
			-- A screen not sized yet takes the default aspect, as before.
			t.expect(rawequal(YardView.pose(5, 0), YardView.pose(5, 16 / 9))).toBe(true)
		end)
	end)

	t.describe("YardView.clears and poseClear", function()
		t.it("returns pose itself on phones, where every tile column already clears the HUD", function()
			for _, screen in PHONES do
				local aspect = screen[1] / screen[2]
				local edges = edgesFor(screen[1])
				for size = 5, 8 do
					local pose = YardView.pose(size, aspect)
					t.expect(YardView.clears(pose, aspect, size, edges)).toBe(true)
					t.expect(rawequal(YardView.poseClear(size, aspect, edges), pose)).toBe(true)
				end
			end
		end)

		t.it("frames every phone with the pre-pass pose, to 1e-9", function()
			local function expectPinned(pose: YardView.Pose, pinned: PinnedPose)
				for index = 1, 3 do
					t.expect(pose.eye[index]).toBeCloseTo(pinned.eye[index], 1e-9)
					t.expect(pose.target[index]).toBeCloseTo(pinned.target[index], 1e-9)
				end
				t.expect(pose.fov).toBe(30)
			end
			for _, screen in PHONES do
				local aspect = screen[1] / screen[2]
				for _, pinned in PRE_PASS_WIDE do
					expectPinned(YardView.poseClear(pinned.size, aspect, edgesFor(screen[1])), pinned)
					expectPinned(YardView.pose(pinned.size, aspect), pinned)
				end
			end
			for _, pinned in PRE_PASS_NARROW do
				expectPinned(YardView.pose(pinned.size, pinned.aspect or 0), pinned)
			end
		end)

		t.it("moves the camera on a 4:3 tablet, where the framed yard runs under the HUD", function()
			local aspect = 1024 / 768
			local edges = edgesFor(1024)
			local pose = YardView.pose(5, aspect)
			t.expect(YardView.clears(pose, aspect, 5, edges)).toBe(false)
			t.expect(rawequal(YardView.poseClear(5, aspect, edges), pose)).toBe(false)
		end)

		t.it("clears the HUD on tablets with the same pitch and field of view, every tile tappable", function()
			for _, screen in TABLETS do
				local aspect = screen[1] / screen[2]
				local edges = edgesFor(screen[1])
				for size = 5, 8 do
					local base = YardView.pose(size, aspect)
					local pose = YardView.poseClear(size, aspect, edges)
					t.expect(YardView.clears(pose, aspect, size, edges)).toBe(true)
					t.expect(pose.fov).toBe(YardView.FOV)
					t.expect(pitchOf(pose)).toBeCloseTo(YardView.PITCH, 1e-9)
					-- Still looking straight north: eye and target on one world X.
					t.expect(pose.eye[1]).toBeCloseTo(pose.target[1], 1e-9)
					-- Pulled back along the view by at most 1.8 times pose()'s distance, never pushed in.
					local function distance(p: YardView.Pose): number
						local dx = p.eye[1] - p.target[1]
						local dy = p.eye[2] - p.target[2]
						local dz = p.eye[3] - p.target[3]
						return math.sqrt(dx * dx + dy * dy + dz * dz)
					end
					local pull = distance(pose) / distance(base)
					t.expect(pull).toBeAtLeast(1 - 1e-9)
					t.expect(pull).toBeAtMost(1.8 + 1e-9)
					for y = 1, size do
						for x = 1, size do
							local wx, wz = YardBlueprint.tileCenter(x, y)
							local hitX, hitY, sx, sy = tapThrough(pose, size, aspect, wx, wz)
							t.expect(hitX).toBe(x)
							t.expect(hitY).toBe(y)
							t.expect(math.abs(sx)).toBeAtMost(1)
							t.expect(math.abs(sy)).toBeAtMost(1)
						end
					end
				end
			end
		end)

		t.it("does not count the porch, column 0", function()
			-- A pose that frames the tiles exactly between the edges, with the porch beyond the left edge, clears.
			local aspect = 1024 / 768
			local edges = edgesFor(1024)
			local pose = YardView.poseClear(5, aspect, edges)
			local porchX = YardBlueprint.tileCenter(0, 5)
			local _, south = YardBlueprint.tileCenter(5, 5.5)
			local sx = YardView.project(pose, aspect, { porchX, YardView.PLANE_Y, south })
			t.expect(sx).toBeLessThan(edges.left + HudLayout.CLEAR_PAD)
			t.expect(YardView.clears(pose, aspect, 5, edges)).toBe(true)
		end)

		t.it("refuses tiles beyond either edge or behind the camera", function()
			local pose = YardView.pose(5, SMALL)
			t.expect(YardView.clears(pose, SMALL, 5, { left = -0.2, right = 1 })).toBe(false)
			t.expect(YardView.clears(pose, SMALL, 5, { left = -1, right = 0.2 })).toBe(false)
			local behind: YardView.Pose =
				{ eye = { pose.eye[1], pose.eye[2], -100 }, target = { pose.eye[1], 0, -200 }, fov = YardView.FOV }
			t.expect(YardView.clears(behind, SMALL, 5, { left = -100, right = 100 })).toBe(false)
		end)

		t.it(
			"pans 568 x 320 and 1024 x 600 by the least shift that clears, never past centring, never pulled back",
			function()
				local pad = HudLayout.CLEAR_PAD
				local panned = 0
				for _, screen in PANNED do
					local aspect = screen[1] / screen[2]
					local edges = edgesFor(screen[1])
					local low, high = edges.left + pad, edges.right - pad
					for size = 5, 8 do
						local base = YardView.pose(size, aspect)
						local pose = YardView.poseClear(size, aspect, edges)
						t.expect(YardView.clears(pose, aspect, size, edges)).toBe(true)
						-- Only world X moves: the same height, depth, pitch and field of view, looking straight north.
						t.expect(pose.eye[2]).toBe(base.eye[2])
						t.expect(pose.eye[3]).toBe(base.eye[3])
						t.expect(pose.target[2]).toBe(base.target[2])
						t.expect(pose.target[3]).toBe(base.target[3])
						t.expect(pose.eye[1]).toBeCloseTo(pose.target[1], 1e-12)
						t.expect(pose.fov).toBe(YardView.FOV)
						t.expect(distanceOf(pose)).toBeCloseTo(distanceOf(base), 1e-9)
						local baseWest, baseEast = nearRowSpan(base, size, aspect)
						local west, east = nearRowSpan(pose, size, aspect)
						local over = math.max(baseEast - high, 0)
						local under = math.max(low - baseWest, 0)
						if over == 0 and under == 0 then
							t.expect(rawequal(pose, base)).toBe(true)
						else
							panned += 1
							-- Least: the edge that overshot now sits on its limit, so the pan is exactly the overshoot.
							local pan = east - baseEast
							t.expect(west - baseWest).toBeCloseTo(pan, 1e-9)
							if over > 0 then
								t.expect(under).toBe(0)
								t.expect(east).toBeCloseTo(high, 1e-6)
								t.expect(pan).toBeCloseTo(-over, 1e-6)
							else
								t.expect(west).toBeCloseTo(low, 1e-6)
								t.expect(pan).toBeCloseTo(under, 1e-6)
							end
							-- Never past centring: the same way as the pan that centres the near row, and no further.
							local centring = (edges.left + edges.right) / 2 - (baseWest + baseEast) / 2
							t.expect(pan * centring).toBeGreaterThan(0)
							t.expect(math.abs(pan)).toBeAtMost(math.abs(centring))
						end
						-- The porch column, where the Sunseed and the avatar stand, stays clear of the left HUD
						-- column on every row.
						for y = 1, size do
							local porchX, porchZ = YardBlueprint.tileCenter(0, y)
							local porchScreenX = YardView.project(pose, aspect, { porchX, YardView.PLANE_Y, porchZ })
							t.expect(porchScreenX).toBeGreaterThan(edges.left + pad)
						end
					end
				end
				-- 568 x 320 at size 5 and 1024 x 600 at every size.
				t.expect(panned).toBe(5)
			end
		)

		t.it("moves the 568 x 320 phone's 5 x 5 by under a pixel, not the 29.5 px of a full centring", function()
			local width = 568
			local aspect = width / 320
			local edges = edgesFor(width)
			local base = YardView.pose(5, aspect)
			local pose = YardView.poseClear(5, aspect, edges)
			-- The frame does overshoot the right column there, by a third of a pixel.
			t.expect(YardView.clears(base, aspect, 5, edges)).toBe(false)
			local baseWest, baseEast = nearRowSpan(base, 5, aspect)
			local _, east = nearRowSpan(pose, 5, aspect)
			local panPixels = math.abs(east - baseEast) * width / 2
			t.expect(panPixels).toBeGreaterThan(0)
			t.expect(panPixels).toBeAtMost(1)
			local centringPixels = math.abs((edges.left + edges.right) / 2 - (baseWest + baseEast) / 2) * width / 2
			t.expect(centringPixels).toBeGreaterThan(25)
		end)

		t.it("pans continuously: one pixel less width never moves the yard by half a pixel", function()
			-- Each sweep runs from wide enough that nothing pans, through the pan alone, into the pull-back of a
			-- squarer screen. At every width the pan is how far the porch and the near row's outer tile edges sit, in
			-- pixels, from where pose() puts them.
			local sweeps = { { height = 320, from = 480, to = 660 }, { height = 600, from = 760, to = 1200 } }
			for _, sweep in sweeps do
				for size = 5, 8 do
					local still, panOnly, pulledBack = 0, 0, 0
					local last: { number }? = nil
					local worst = 0
					for width = sweep.from, sweep.to do
						local aspect = width / sweep.height
						local base = YardView.pose(size, aspect)
						local pose = YardView.poseClear(size, aspect, edgesFor(width))
						if rawequal(pose, base) then
							still += 1
						elseif math.abs(distanceOf(pose) / distanceOf(base) - 1) <= 1e-12 then
							panOnly += 1
						else
							pulledBack += 1
						end
						local function pixels(x: number, z: number): number
							local onPose = YardView.project(pose, aspect, { x, YardView.PLANE_Y, z })
							local onBase = YardView.project(base, aspect, { x, YardView.PLANE_Y, z })
							return (onPose - onBase) * width / 2
						end
						local west, south = YardBlueprint.tileCenter(0.5, size + 0.5)
						local east = YardBlueprint.tileCenter(size + 0.5, size + 0.5)
						local porchX, porchZ = YardBlueprint.tileCenter(0, size)
						local now = { pixels(porchX, porchZ), pixels(west, south), pixels(east, south) }
						if last ~= nil then
							for index = 1, #now do
								worst = math.max(worst, math.abs(now[index] - last[index]))
							end
						end
						last = now
					end
					t.expect(still).toBeGreaterThan(0)
					t.expect(panOnly).toBeGreaterThan(0)
					t.expect(pulledBack).toBeGreaterThan(0)
					t.expect(worst).toBeLessThan(0.5)
				end
			end
		end)

		t.it("keeps the whole yard inside the HUD's inner edges on 1024 x 768 and 2732 x 2048", function()
			local pad = HudLayout.CLEAR_PAD
			for _, screen in WHOLE_YARD do
				local aspect = screen[1] / screen[2]
				local edges = edgesFor(screen[1])
				for size = 5, 8 do
					local pose = YardView.poseClear(size, aspect, edges)
					t.expect(YardView.clears(pose, aspect, size, edges)).toBe(true)
					t.expect(pitchOf(pose)).toBeCloseTo(YardView.PITCH, 1e-9)
					t.expect(pose.fov).toBe(YardView.FOV)
					-- Every corner of every tile, not only the outer columns of the near and far rows.
					for y = 1, size do
						for x = 1, size do
							for _, corner in { { -0.5, -0.5 }, { 0.5, -0.5 }, { -0.5, 0.5 }, { 0.5, 0.5 } } do
								local wx, wz = YardBlueprint.tileCenter(x + corner[1], y + corner[2])
								local sx, sy, depth = YardView.project(pose, aspect, { wx, YardView.PLANE_Y, wz })
								t.expect(depth).toBeGreaterThan(0)
								t.expect(sx).toBeAtLeast(edges.left + pad)
								t.expect(sx).toBeAtMost(edges.right - pad)
								t.expect(math.abs(sy)).toBeAtMost(1)
							end
						end
					end
				end
			end
		end)
	end)
end
