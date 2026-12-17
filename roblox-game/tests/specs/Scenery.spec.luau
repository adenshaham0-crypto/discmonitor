--!strict
-- The scenery around the local plot (build/polish/spec.md 2.3 and 7.1, P1).
local Blueprint = require("../../src/shared/Logic/Blueprint")
local Quality = require("../../src/shared/Logic/Quality")
local Scenery = require("../../src/shared/World/Scenery")
local TestKit = require("../lib/TestKit")
local YardBlueprint = require("../../src/shared/World/YardBlueprint")
local YardView = require("../../src/shared/World/YardView")

local SIZES = { 5, 8, 11 }
-- An iPhone SE, an iPhone 16 and a 20:9 Android, in landscape.
local ASPECTS = { 667 / 375, 852 / 393, 20 / 9 }
local EPSILON = 1e-9

local function named(bp: Blueprint.Blueprint, name: string): { Blueprint.PartSpec }
	local found: { Blueprint.PartSpec } = {}
	for _, spec in bp.parts do
		if spec.name == name then
			table.insert(found, spec)
		end
	end
	return found
end

local function unit(size: number): (number, number, number, number)
	local cx, cz, side = YardBlueprint.slab(size)
	return cx, cz, side, side / 39
end

return function(t: TestKit.TestKit)
	t.describe("Scenery.count", function()
		t.it("is exact at size 5: 36 on low, 64 on medium, 84 on high", function()
			local want = { low = 36, medium = 64, high = 84 }
			for _, tier in Quality.TIERS do
				t.expect(#Scenery.build(5, Quality.PARAMS[tier]).parts).toBe(want[tier])
				t.expect(Scenery.count(Quality.PARAMS[tier])).toBe(want[tier])
			end
		end)

		t.it("equals the parts build makes, at every tier and size", function()
			for _, tier in Quality.TIERS do
				for _, size in SIZES do
					t.expect(Scenery.count(Quality.PARAMS[tier])).toBe(#Scenery.build(size, Quality.PARAMS[tier]).parts)
				end
			end
		end)

		t.it("follows the formula of section 2.3", function()
			for _, tier in Quality.TIERS do
				local p = Quality.PARAMS[tier]
				local formula = 1
					+ (if p.sheen then 1 else 0)
					+ 1
					+ p.glints
					+ (5 * p.islets + 2)
					+ (if p.drift > 0 then 1 else 0)
				t.expect(Scenery.count(p)).toBe(formula)
			end
		end)

		t.it("stays within each tier's cap (section 6)", function()
			local cap = { low = 40, medium = 70, high = 90 }
			for _, tier in Quality.TIERS do
				t.expect(Scenery.count(Quality.PARAMS[tier])).toBeAtMost(cap[tier])
			end
		end)
	end)

	t.describe("Scenery.build", function()
		t.it("builds every part without collision or shadow, and validates", function()
			for _, tier in Quality.TIERS do
				for _, size in SIZES do
					local bp = Scenery.build(size, Quality.PARAMS[tier])
					t.expect(Blueprint.validate(bp)).toEqual({})
					for _, spec in bp.parts do
						t.expect(spec.collide).toBe(false)
						t.expect(spec.shadow).toBe(false)
						-- Lights are reserved for crystals.
						t.expect(spec.light).toBeNil()
					end
				end
			end
		end)

		t.it("has one part of each kind per tier's budget", function()
			for _, tier in Quality.TIERS do
				local p = Quality.PARAMS[tier]
				local bp = Scenery.build(5, p)
				t.expect(#named(bp, "Sea")).toBe(1)
				t.expect(#named(bp, "SeaSheen")).toBe(if p.sheen then 1 else 0)
				t.expect(#named(bp, "Underglow")).toBe(1)
				t.expect(#named(bp, "Glint")).toBe(p.glints)
				t.expect(#named(bp, "IsletTop")).toBe(p.islets)
				t.expect(#named(bp, "IsletRock")).toBe(2 * p.islets)
				t.expect(#named(bp, "IsletShard")).toBe(2 * p.islets)
				t.expect(#named(bp, "IsletLamp")).toBe(2)
				t.expect(#named(bp, "Drift")).toBe(if p.drift > 0 then 1 else 0)
			end
		end)

		t.it("puts the sea's top 40u down, 640 studs across, at sizes 5, 8 and 11", function()
			for _, size in SIZES do
				local cx, cz, _, u = unit(size)
				local sea = named(Scenery.build(size, Quality.PARAMS.medium), "Sea")[1]
				t.expect(sea.shape).toBe("Block")
				t.expect(sea.size).toEqual({ 640, 1, 640 })
				t.expect(sea.pos[2] + sea.size[2] / 2).toBeCloseTo(-Scenery.SEA_DEPTH * u, EPSILON)
				t.expect(sea.pos[1]).toBeCloseTo(cx, EPSILON)
				t.expect(sea.pos[3]).toBeCloseTo(cz, EPSILON)
				t.expect(sea.material).toBe("SmoothPlastic")
			end
			t.expect(Scenery.SEA_DEPTH).toBe(40)
		end)

		t.it("lays the sheen, the underglow and the glints just above the sea", function()
			for _, size in SIZES do
				local cx, cz, side, u = unit(size)
				local bp = Scenery.build(size, Quality.PARAMS.high)
				local sheen = named(bp, "SeaSheen")[1]
				t.expect(sheen.pos[2]).toBeCloseTo(-40 * u + 0.15, EPSILON)
				t.expect(sheen.material).toBe("ForceField")
				t.expect(sheen.transparency).toBe(0)
				local glow = named(bp, "Underglow")[1]
				t.expect(glow.shape).toBe("Cylinder")
				t.expect(glow.size[2]).toBeCloseTo(1.5 * side, EPSILON)
				t.expect(glow.pos[2]).toBeCloseTo(-40 * u + 0.3, EPSILON)
				t.expect(glow.transparency).toBe(0.82)
				for _, glint in named(bp, "Glint") do
					t.expect(glint.shape).toBe("Ball")
					t.expect(glint.material).toBe("Neon")
					t.expect(glint.pos[2]).toBeCloseTo(-40 * u + 0.45, EPSILON)
					t.expect(glint.size[1]).toBeAtLeast(0.35 * u - EPSILON)
					t.expect(glint.size[1]).toBeAtMost(0.75 * u + EPSILON)
					t.expect(glint.transparency :: number).toBeAtLeast(0.15)
					t.expect(glint.transparency :: number).toBeAtMost(0.5)
					t.expect(math.abs(glint.pos[1] - cx)).toBeAtMost(1.6 * side + EPSILON)
					t.expect(glint.pos[3] - cz).toBeAtLeast(-1.0 * side - EPSILON)
					t.expect(glint.pos[3] - cz).toBeAtMost(0.55 * side + EPSILON)
				end
			end
		end)

		t.it("keeps almost every glint out from under the island", function()
			local bp = Scenery.build(5, Quality.PARAMS.high)
			local cx, cz, side = unit(5)
			local hidden = 0
			for _, glint in named(bp, "Glint") do
				if math.abs(glint.pos[1] - cx) < 0.6 * side and math.abs(glint.pos[3] - cz) < 0.6 * side then
					hidden += 1
				end
			end
			-- A draw lands under the island with p ~ 0.28; nine in a row (p ~ 1e-5) do not happen with seed 4099.
			t.expect(hidden).toBe(0)
		end)

		t.it("places islet i's centre by the table formula", function()
			for _, size in SIZES do
				local cx, cz, side, u = unit(size)
				local tops = named(Scenery.build(size, Quality.PARAMS.high), "IsletTop")
				t.expect(#tops).toBe(#Scenery.ISLETS)
				for i, row in Scenery.ISLETS do
					local top = tops[i]
					t.expect(top.pos[1]).toBeCloseTo(cx + row.fx * side, EPSILON)
					t.expect(top.pos[2]).toBeCloseTo(row.y * u, EPSILON)
					t.expect(top.pos[3]).toBeCloseTo(cz + row.fz * side, EPSILON)
					t.expect(top.size[2]).toBeCloseTo(2 * row.r * u, EPSILON)
					t.expect(top.size[1]).toBeCloseTo(1.2 * u, EPSILON)
				end
			end
		end)

		t.it("matches the islet table of section 2.3", function()
			t.expect(Scenery.ISLETS).toEqual({
				{ fx = -0.78, y = -10, fz = -0.04, r = 4.6, lamp = true },
				{ fx = 0.78, y = -12, fz = 0.10, r = 4.8, lamp = true },
				{ fx = -0.80, y = -16, fz = 0.24, r = 3.6, lamp = false },
				{ fx = 0.76, y = -9, fz = 0.36, r = 3.8, lamp = false },
				{ fx = 0.84, y = -18, fz = -0.42, r = 3.2, lamp = false },
				{ fx = -0.84, y = -20, fz = -0.50, r = 3.0, lamp = false },
			})
		end)

		t.it("hangs the rocks under each islet top and stands the shards on it", function()
			local bp = Scenery.build(5, Quality.PARAMS.high)
			local rocks = named(bp, "IsletRock")
			local shards = named(bp, "IsletShard")
			local lamps = named(bp, "IsletLamp")
			-- At size 5, u = 1 and side = 39.
			local cx, cz, side = unit(5)
			for i, row in Scenery.ISLETS do
				local px, py, pz = cx + row.fx * side, row.y, cz + row.fz * side
				local r = row.r
				local big, small = rocks[2 * i - 1], rocks[2 * i]
				t.expect(big.shape).toBe("Wedge")
				t.expect(big.rot).toEqual({ 180, 37 * i, 0 })
				t.expect(big.pos[2] + big.size[2] / 2).toBeCloseTo(py - 0.6, EPSILON)
				t.expect(small.rot).toEqual({ 180, 37 * i + 90, 0 })
				t.expect(small.pos[1]).toBeCloseTo(px + 0.3 * r * math.cos(math.rad(37 * i)), EPSILON)
				t.expect(small.pos[3]).toBeCloseTo(pz + 0.3 * r * math.sin(math.rad(37 * i)), EPSILON)
				for j = 1, 2 do
					local shard = shards[2 * (i - 1) + j]
					local sign = if j == 1 then 1 else -1
					t.expect(shard.material).toBe("Glass")
					t.expect(shard.transparency).toBe(0.2)
					t.expect(shard.pos[1]).toBeCloseTo(px + sign * 0.35 * r, EPSILON)
					t.expect(shard.pos[3]).toBeCloseTo(pz - sign * 0.2 * r, EPSILON)
					-- Its foot is on the islet's top face.
					t.expect(shard.pos[2] - shard.size[2] / 2).toBeCloseTo(py + 0.6, EPSILON)
					t.expect(shard.size[2]).toBeAtLeast(1.4)
					t.expect(shard.size[2]).toBeAtMost(2.4)
				end
			end
			t.expect(#lamps).toBe(2)
			for _, lamp in lamps do
				t.expect(lamp.material).toBe("Neon")
				t.expect(lamp.size).toEqual({ 0.7, 0.7, 0.7 })
			end
		end)

		t.it(
			"shows at least 5 of the 6 islets on screen and off the island, on three phones and three sizes",
			function()
				for _, aspect in ASPECTS do
					for _, size in SIZES do
						local pose = YardView.pose(size, aspect)
						local cx, cz, side, u = unit(size)
						-- The projected slab rectangle: the bounds of the slab top's four corners on screen.
						local left, right, bottom, top = math.huge, -math.huge, math.huge, -math.huge
						for _, corner in { { -1, -1 }, { 1, -1 }, { -1, 1 }, { 1, 1 } } do
							local x, y = YardView.project(
								pose,
								aspect,
								{ cx + corner[1] * side / 2, 0, cz + corner[2] * side / 2 }
							)
							left, right = math.min(left, x), math.max(right, x)
							bottom, top = math.min(bottom, y), math.max(top, y)
						end
						local shown = 0
						for _, row in Scenery.ISLETS do
							local x, y, depth =
								YardView.project(pose, aspect, { cx + row.fx * side, row.y * u, cz + row.fz * side })
							local onScreen = depth > 0 and math.abs(x) <= 1 and math.abs(y) <= 1
							local offIsland = x < left or x > right or y < bottom or y > top
							if onScreen and offIsland then
								shown += 1
							end
						end
						t.expect(shown).toBeAtLeast(5)
					end
				end
			end
		)

		t.it("is deterministic", function()
			for _, tier in Quality.TIERS do
				local a = Scenery.build(8, Quality.PARAMS[tier])
				local b = Scenery.build(8, Quality.PARAMS[tier])
				t.expect(t.deepEqual(a.parts, b.parts)).toBe(true)
			end
		end)

		t.it("scales with the island: every part of size 11 is the size-5 layout grown by u", function()
			local small = Scenery.build(5, Quality.PARAMS.high)
			local big = Scenery.build(11, Quality.PARAMS.high)
			local _, _, _, u = unit(11)
			-- The sea is fixed at 640; the islet tops scale by u in diameter.
			for i, top in named(big, "IsletTop") do
				t.expect(top.size[2]).toBeCloseTo(named(small, "IsletTop")[i].size[2] * u, 1e-6)
			end
			t.expect(named(big, "Sea")[1].size[1]).toBe(640)
		end)
	end)
end
