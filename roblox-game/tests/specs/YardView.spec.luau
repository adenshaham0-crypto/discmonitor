--!strict
local Balance = require("../../src/shared/Config/Balance")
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
	end)
end
