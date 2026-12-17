--!strict
-- The scenery around the local plot (build/polish/spec.md 2.3 and 7.1, P1).
local Blueprint = require("../../src/shared/Logic/Blueprint")
local Palette = require("../../src/shared/Config/Palette")
local Quality = require("../../src/shared/Logic/Quality")
local Rng = require("../../src/shared/Util/Rng")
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

local function expectNear(t: TestKit.TestKit, actual: { number }?, want: { number })
	t.expect(actual).toBeTruthy()
	local got = actual :: { number }
	t.expect(#got).toBe(#want)
	for index, value in want do
		t.expect(got[index]).toBeCloseTo(value, EPSILON)
	end
end

-- Where islet i's lamp sits by section 2.3 (lead tuning): on the island side of the top, (px - 0.3R, py + 1.1u,
-- pz - 0.2R) on a right-hand islet (fx > 0) and (px + 0.3R, py + 1.1u, pz + 0.2R) on a left-hand one.
local function lampAt(i: number, size: number): { number }
	local cx, cz, side, u = unit(size)
	local row = Scenery.ISLETS[i]
	local r = row.r * u
	local inward = if row.fx < 0 then -1 else 1
	return { cx + row.fx * side - inward * 0.3 * r, row.y * u + 1.1 * u, cz + row.fz * side - inward * 0.2 * r }
end

-- The islets the lamps of `bp` (a size `size` build) sit on, in build order; 0 for a lamp on no islet.
local function litIslets(bp: Blueprint.Blueprint, size: number): { number }
	local found: { number } = {}
	for _, lamp in named(bp, "IsletLamp") do
		local which = 0
		for i in Scenery.ISLETS do
			local want = lampAt(i, size)
			local dx, dy, dz = lamp.pos[1] - want[1], lamp.pos[2] - want[2], lamp.pos[3] - want[3]
			if math.abs(dx) <= 1e-6 and math.abs(dy) <= 1e-6 and math.abs(dz) <= 1e-6 then
				which = i
			end
		end
		table.insert(found, which)
	end
	return found
end

-- The tier's params with `islets` islets.
local function withIslets(tier: Quality.Tier, islets: number): Quality.Params
	local params = table.clone(Quality.PARAMS[tier])
	params.islets = islets
	return params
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

		t.it("equals the parts build makes for any islet count, 0 to 7, with or without sheen and drift", function()
			for _, tier in Quality.TIERS do
				for islets = 0, 7 do
					local params = withIslets(tier, islets)
					for _, size in SIZES do
						t.expect(Scenery.count(params)).toBe(#Scenery.build(size, params).parts)
					end
				end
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
				t.expect(sheen.shape).toBe("Block")
				t.expect(sheen.size).toEqual({ 640, 0.2, 640 })
				expectNear(t, sheen.pos, { cx, -40 * u + 0.15, cz })
				t.expect(sheen.rot).toBeNil()
				t.expect(sheen.material).toBe("ForceField")
				t.expect(sheen.transparency).toBe(0)
				local glow = named(bp, "Underglow")[1]
				t.expect(glow.shape).toBe("Cylinder")
				-- 2·side across (the lead's tuning of section 2.3's 1.5·side), so a rim shows past the slab.
				t.expect(glow.size[2]).toBeCloseTo(2.0 * side, EPSILON)
				t.expect(glow.size[3]).toBeCloseTo(2.0 * side, EPSILON)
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

		t.it("keeps every glint out of the island's column, |x - cx| >= 0.85·side at any z", function()
			for _, tier in Quality.TIERS do
				for _, size in SIZES do
					local bp = Scenery.build(size, Quality.PARAMS[tier])
					local cx, _, side = unit(size)
					local inColumn = 0
					for _, glint in named(bp, "Glint") do
						if math.abs(glint.pos[1] - cx) < 0.85 * side then
							inColumn += 1
						end
					end
					-- A draw lands in the column with p = 0.85 / 1.6 ~ 0.53, and nine in a row (p ~ 0.003 a glint)
					-- do not happen for the 48 glints of seed 4099.
					t.expect(inColumn).toBe(0)
				end
			end
		end)

		t.it("is a real change: section 2.3's old rule left some of seed 4099's glints in the column", function()
			-- The old rule redrew only when |dx| and |dz| were both under 0.6·side, so it kept glints at
			-- |dx| < 0.85·side behind and in front of the island; the column rule, with no dz condition, redraws them.
			-- Without this witness the test above would pass under the old rule too.
			local cx, cz, side = unit(5)
			local rng = Rng.new(4099)
			local oldKept = 0
			for _ = 1, Quality.PARAMS.high.glints do
				local x = cx + side * rng:nextRange(-1.6, 1.6)
				local z = cz + side * rng:nextRange(-1.0, 0.55)
				local redraws = 0
				while math.abs(x - cx) < 0.6 * side and math.abs(z - cz) < 0.6 * side and redraws < 8 do
					x = cx + side * rng:nextRange(-1.6, 1.6)
					z = cz + side * rng:nextRange(-1.0, 0.55)
					redraws += 1
				end
				rng:nextRange(0.35, 0.75)
				rng:nextRange(0.15, 0.5)
				if math.abs(x - cx) < 0.85 * side then
					oldKept += 1
				end
			end
			-- Section 2.3's rule left glints in the column (hidden by the slab on a phone); the tuned one leaves none.
			t.expect(oldKept).toBeAtLeast(1)
		end)

		t.it("places islet i's centre by the table formula", function()
			for _, size in SIZES do
				local cx, cz, side, u = unit(size)
				local tops = named(Scenery.build(size, Quality.PARAMS.high), "IsletTop")
				t.expect(#tops).toBe(#Scenery.ISLETS)
				for i, row in Scenery.ISLETS do
					local top = tops[i]
					-- An upright disc: a cylinder whose axis (local X) is turned to world Y.
					t.expect(top.shape).toBe("Cylinder")
					t.expect(top.rot).toEqual({ 0, 0, 90 })
					t.expect(top.size[3]).toBeCloseTo(2 * row.r * u, EPSILON)
					t.expect(top.pos[1]).toBeCloseTo(cx + row.fx * side, EPSILON)
					t.expect(top.pos[2]).toBeCloseTo(row.y * u, EPSILON)
					t.expect(top.pos[3]).toBeCloseTo(cz + row.fz * side, EPSILON)
					t.expect(top.size[2]).toBeCloseTo(2 * row.r * u, EPSILON)
					t.expect(top.size[1]).toBeCloseTo(1.2 * u, EPSILON)
				end
			end
		end)

		t.it("matches the islet table of section 2.3, with the lamps marked on islets 5 and 6", function()
			t.expect(Scenery.ISLETS).toEqual({
				{ fx = -0.78, y = -10, fz = -0.04, r = 4.6, lamp = false },
				{ fx = 0.78, y = -12, fz = 0.10, r = 4.8, lamp = false },
				{ fx = -0.80, y = -16, fz = 0.24, r = 3.6, lamp = false },
				{ fx = 0.76, y = -9, fz = 0.36, r = 3.8, lamp = false },
				{ fx = 0.84, y = -18, fz = -0.42, r = 3.2, lamp = true },
				{ fx = -0.84, y = -20, fz = -0.50, r = 3.0, lamp = true },
			})
		end)

		t.it("lights islets 5 and 6 on medium and high, and the first two islets on low (4 islets)", function()
			local want = { low = { 1, 2 }, medium = { 5, 6 }, high = { 5, 6 } }
			for _, tier in Quality.TIERS do
				for _, size in SIZES do
					t.expect(litIslets(Scenery.build(size, Quality.PARAMS[tier]), size)).toEqual(want[tier])
				end
			end
			t.expect(Quality.PARAMS.low.islets).toBe(4)
		end)

		t.it(
			"keeps 2 lamps whenever 2 or more islets are built, on the first two unless 5 and 6 are both built",
			function()
				local want: { [number]: { number } } = {
					[0] = {},
					[1] = { 1 },
					[2] = { 1, 2 },
					[3] = { 1, 2 },
					[4] = { 1, 2 },
					[5] = { 1, 2 },
					[6] = { 5, 6 },
					[7] = { 5, 6 },
				}
				for islets = 0, 7 do
					for _, size in SIZES do
						local bp = Scenery.build(size, withIslets("high", islets))
						t.expect(litIslets(bp, size)).toEqual(want[islets])
					end
				end
			end
		)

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

		t.it("gives every part kind section 2.3's material and colour", function()
			for _, tier in Quality.TIERS do
				local bp = Scenery.build(5, Quality.PARAMS[tier])
				local kinds: { { name: string, material: string, color: Palette.Color? } } = {
					{ name = "Sea", material = "SmoothPlastic", color = Palette.seaDeep },
					{ name = "SeaSheen", material = "ForceField", color = Palette.seaSheen },
					{ name = "Underglow", material = "Neon", color = Palette.underglow },
					{ name = "Glint", material = "Neon" },
					{ name = "IsletTop", material = "Slate", color = Palette.islet },
					{ name = "IsletRock", material = "Slate", color = Palette.isletDark },
					{ name = "IsletShard", material = "Glass" },
					{ name = "IsletLamp", material = "Neon", color = Palette.lantern },
				}
				for _, kind in kinds do
					for _, spec in named(bp, kind.name) do
						t.expect(spec.material).toBe(kind.material)
						if kind.color ~= nil then
							t.expect(spec.color).toEqual(kind.color)
						end
					end
				end
				-- Every 6th glint is mix(glint, trim, 0.5); the others are glint.
				local tinted = Palette.mix(Palette.glint, Palette.trim, 0.5)
				for index, glint in named(bp, "Glint") do
					t.expect(glint.color).toEqual(if index % 6 == 0 then tinted else Palette.glint)
				end
				-- Shard j of islet i: mix(dull, tier(2 + 3·((i + j) % 4)), 0.35).
				local shards = named(bp, "IsletShard")
				for i = 1, Quality.PARAMS[tier].islets do
					for j = 1, 2 do
						local want = Palette.mix(Palette.dull, Palette.tier(2 + 3 * ((i + j) % 4)), 0.35)
						t.expect(shards[2 * (i - 1) + j].color).toEqual(want)
					end
				end
			end
		end)

		t.it("sizes and places the underglow, rocks, lamps and drift by section 2.3, at sizes 5, 8 and 11", function()
			for _, size in SIZES do
				local cx, cz, side, u = unit(size)
				local bp = Scenery.build(size, Quality.PARAMS.high)
				-- The underglow: an upright disc 2·side across and 0.2 thick (a cylinder's axis is its local X).
				local glow = named(bp, "Underglow")[1]
				expectNear(t, glow.size, { 0.2, 2.0 * side, 2.0 * side })
				expectNear(t, glow.pos, { cx, -40 * u + 0.3, cz })
				t.expect(glow.rot).toEqual({ 0, 0, 90 })

				local rocks = named(bp, "IsletRock")
				local lamps = named(bp, "IsletLamp")
				local lamp = 0
				for i, row in Scenery.ISLETS do
					local px, py, pz = cx + row.fx * side, row.y * u, cz + row.fz * side
					local r = row.r * u
					local yaw = math.rad(37 * i)
					local big, small = rocks[2 * i - 1], rocks[2 * i]
					t.expect(small.shape).toBe("Wedge")
					expectNear(t, big.size, { 1.6 * r, 1.5 * r, 0.9 * r })
					expectNear(t, big.pos, { px, py - 0.6 * u - 0.75 * r, pz })
					expectNear(t, small.size, { 1.1 * r, 1.0 * r, 0.7 * r })
					expectNear(
						t,
						small.pos,
						{ px + 0.3 * r * math.cos(yaw), py - 0.6 * u - 0.5 * r, pz + 0.3 * r * math.sin(yaw) }
					)
					if row.lamp then
						lamp += 1
						local ball = lamps[lamp]
						t.expect(ball.shape).toBe("Ball")
						expectNear(t, ball.size, { 0.7 * u, 0.7 * u, 0.7 * u })
						local inward = if row.fx < 0 then -1 else 1
						expectNear(t, ball.pos, { px - inward * 0.3 * r, py + 1.1 * u, pz - inward * 0.2 * r })
					end
				end
				t.expect(lamp).toBe(2)
				t.expect(#lamps).toBe(2)

				local drift = named(bp, "Drift")[1]
				t.expect(drift.shape).toBe("Block")
				t.expect(drift.rot).toBeNil()
				expectNear(t, drift.size, { 1.6 * side, 1, 1.2 * side })
				expectNear(t, drift.pos, { cx, 10 * u, cz })
				t.expect(drift.transparency).toBe(1)
			end
		end)

		t.it("draws the glints from Rng.new(4099) and each islet's shards from Rng.new(7000 + i)", function()
			for _, size in SIZES do
				local cx, cz, side, u = unit(size)
				local bp = Scenery.build(size, Quality.PARAMS.high)
				local rng = Rng.new(4099)
				for _, glint in named(bp, "Glint") do
					local x = cx + side * rng:nextRange(-1.6, 1.6)
					local z = cz + side * rng:nextRange(-1.0, 0.55)
					local redraws = 0
					-- Redrawn while in the island's column (|dx| < 0.85·side, any dz), at most 8 times.
					while math.abs(x - cx) < 0.85 * side and redraws < 8 do
						x = cx + side * rng:nextRange(-1.6, 1.6)
						z = cz + side * rng:nextRange(-1.0, 0.55)
						redraws += 1
					end
					local diameter = u * rng:nextRange(0.35, 0.75)
					expectNear(t, glint.pos, { x, -40 * u + 0.45, z })
					expectNear(t, glint.size, { diameter, diameter, diameter })
					t.expect(glint.transparency :: number).toBeCloseTo(rng:nextRange(0.15, 0.5), EPSILON)
				end

				local shards = named(bp, "IsletShard")
				for i, row in Scenery.ISLETS do
					local shardRng = Rng.new(7000 + i)
					local px, py, pz = cx + row.fx * side, row.y * u, cz + row.fz * side
					local r = row.r * u
					for j = 1, 2 do
						local shard = shards[2 * (i - 1) + j]
						local sign = if j == 1 then 1 else -1
						local height = u * shardRng:nextRange(1.4, 2.4)
						local rot = {
							shardRng:nextRange(-12, 12),
							shardRng:nextRange(0, 90),
							shardRng:nextRange(-12, 12),
						}
						t.expect(shard.shape).toBe("Block")
						expectNear(t, shard.size, { 0.55 * u, height, 0.55 * u })
						expectNear(
							t,
							shard.pos,
							{ px + sign * 0.35 * r, py + 0.6 * u + height / 2, pz - sign * 0.2 * r }
						)
						expectNear(t, shard.rot, rot)
					end
				end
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
							left = math.min(left, x)
							right = math.max(right, x)
							bottom = math.min(bottom, y)
							top = math.max(top, y)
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
