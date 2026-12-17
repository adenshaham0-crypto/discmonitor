--!strict
-- YardDress (build/polish/spec.md 2.4 and 7.1, P2): exact dress counts per tier, the caps' geometry, the maxDress
-- priority, the beam path and the Sunseed. Sessions come from Game.open on the starter data, as GoldenGuard's do.
local Blueprint = require("../../src/shared/Logic/Blueprint")
local Game = require("../../src/shared/Logic/Game")
local Palette = require("../../src/shared/Config/Palette")
local Quality = require("../../src/shared/Logic/Quality")
local Rng = require("../../src/shared/Util/Rng")
local TableUtil = require("../../src/shared/Util/TableUtil")
local TestKit = require("../lib/TestKit")
local YardBlueprint = require("../../src/shared/World/YardBlueprint")
local YardDress = require("../../src/shared/World/YardDress")

local EPS = 1e-9

local function open(layout: string): Game.Session
	local data = TableUtil.deepCopy(Game.newData(1, 1800000000))
	data.layout = layout
	return Game.open(data)
end

local function dressOf(session: Game.Session, params: Quality.Params): Blueprint.Blueprint
	return YardDress.dress(session.data.yardSize, session.terrain, session.pieces, session.result, params)
end

-- Dress plus Sunseed: the persistent parts DressController builds.
local function total(layout: string, tier: Quality.Tier): number
	local session = open(layout)
	return #dressOf(session, Quality.PARAMS[tier]).parts
		+ #YardDress.sunseed(session.data.yardSize, session.terrain).parts
end

local function named(bp: Blueprint.Blueprint, name: string): { Blueprint.PartSpec }
	local found: { Blueprint.PartSpec } = {}
	for _, spec in bp.parts do
		if spec.name == name then
			table.insert(found, spec)
		end
	end
	return found
end

local function withCap(maxDress: number, lights: number?): Quality.Params
	local params = table.clone(Quality.PARAMS.medium)
	params.maxDress = maxDress
	if lights ~= nil then
		params.lights = lights
	end
	return params
end

local function matricesClose(a: { number }, b: { number }, eps: number): boolean
	for index = 1, 9 do
		if math.abs(a[index] - b[index]) > eps then
			return false
		end
	end
	return true
end

local function multiply(a: { number }, b: { number }): { number }
	local m = table.create(9, 0)
	for row = 0, 2 do
		for col = 1, 3 do
			m[row * 3 + col] = a[row * 3 + 1] * b[col] + a[row * 3 + 2] * b[3 + col] + a[row * 3 + 3] * b[6 + col]
		end
	end
	return m
end

-- Checks that every cap of the crystal named `shardName` sits on its shard: the two wedges of shard i are caps
-- 2i - 1 and 2i, their midpoint lies h/2 + capH/2 up the shard's own Y axis, each is w/4 to either side along its Z
-- axis, and each turns as the shard does (then 0 or 180 degrees about the shard's Y).
local function capsSit(t: TestKit.TestKit, session: Game.Session, x: number, y: number)
	local size = session.data.yardSize
	local drawn = YardBlueprint.pieces(size, session.terrain, session.pieces, session.result)
	local shards = named(drawn, `Crystal_{x}_{y}`)
	local caps = named(dressOf(session, Quality.PARAMS.high), `Cap_{x}_{y}`)
	t.expect(#shards).toBeAtLeast(3)
	t.expect(#caps).toBe(2 * #shards)
	for index, shard in shards do
		local m = Blueprint.rotationMatrix(shard.rot)
		local w, h = shard.size[1], shard.size[2]
		local capH = YardDress.CAP_RATIO * w
		local a, b = caps[2 * index - 1], caps[2 * index]
		local up = h / 2 + capH / 2
		for axis = 1, 3 do
			local row = (axis - 1) * 3
			local mid = (a.pos[axis] + b.pos[axis]) / 2
			t.expect(math.abs(mid - (shard.pos[axis] + m[row + 2] * up))).toBeLessThan(1e-6)
			local side = (b.pos[axis] - a.pos[axis]) / 2
			t.expect(math.abs(side - m[row + 3] * w / 4)).toBeLessThan(1e-6)
		end
		t.expect(a.size[1]).toBeCloseTo(w, EPS)
		t.expect(a.size[2]).toBeCloseTo(capH, EPS)
		t.expect(a.size[3]).toBeCloseTo(w / 2, EPS)
		t.expect(a.shape).toBe("Wedge")
		t.expect(matricesClose(Blueprint.rotationMatrix(a.rot), m, 1e-9)).toBe(true)
		local turned = multiply(m, Blueprint.rotationMatrix({ 0, 180, 0 }))
		t.expect(matricesClose(Blueprint.rotationMatrix(b.rot), turned, 1e-9)).toBe(true)
	end
end

return function(t: TestKit.TestKit)
	t.describe("YardDress.dress counts", function()
		t.it("dresses the starter (c1@3,5, unlit) with 19 parts on medium and high and 13 on low", function()
			t.expect(total("c1@3,5", "medium")).toBe(19)
			t.expect(total("c1@3,5", "high")).toBe(19)
			t.expect(total("c1@3,5", "low")).toBe(13)
		end)

		t.it("dresses m1@3,3;c1@3,5 (lit) with 23 parts on medium and high and 22 on low", function()
			t.expect(total("m1@3,3;c1@3,5", "medium")).toBe(23)
			t.expect(total("m1@3,3;c1@3,5", "high")).toBe(23)
			t.expect(total("m1@3,3;c1@3,5", "low")).toBe(22)
		end)

		t.it("gives a lit crystal Neon caps, a Core with its light, two halos, and the mirror a glint", function()
			local session = open("m1@3,3;c1@3,5")
			local bp = dressOf(session, Quality.PARAMS.medium)
			local caps = named(bp, "Cap_3_5")
			t.expect(#caps).toBe(6)
			-- Lead tuning: a lit cap is mix(tier, beam, 0.55), warmer than the old mix(tier, beamFocused, 0.45).
			for _, cap in caps do
				t.expect(cap.material).toBe("Neon")
				t.expect(cap.color).toEqual(Palette.mix(Palette.tier(1), Palette.beam, 0.55))
				t.expect(cap.color).toEqual({ 242, 226, 162 })
			end
			local core = named(bp, "Core_3_5")[1]
			t.expect(core.shape).toBe("Ball")
			t.expect(core.size).toEqual({ 0.6, 0.6, 0.6 })
			t.expect(core.transparency).toBe(1)
			local wx, wz = YardBlueprint.tileCenter(3, 5)
			t.expect(core.pos).toEqual({ wx, 1.2, wz })
			t.expect(core.light).toEqual({ range = 12, brightness = 1.2, color = Palette.tier(1) })
			local outer = named(bp, "HaloOuter_3_5")[1]
			t.expect(outer.shape).toBe("Cylinder")
			t.expect(outer.size).toEqual({ 0.06, 4.8, 4.8 })
			t.expect(outer.pos).toEqual({ wx, 0.24, wz })
			t.expect(outer.material).toBe("Neon")
			t.expect(outer.transparency).toBe(0.55)
			local inner = named(bp, "HaloInner_3_5")[1]
			t.expect(inner.size).toEqual({ 0.06, 3.9, 3.9 })
			t.expect(inner.pos).toEqual({ wx, 0.25, wz })
			-- (3 + 5) is even: tileA.
			t.expect(inner.color).toEqual(Palette.tileA)
			t.expect(inner.material).toBe("SmoothPlastic")
			local glint = named(bp, "MirrorGlint_3_3")[1]
			local gx, gz = YardBlueprint.tileCenter(3, 3)
			-- Lead tuning: the glint is 0.5 thick (was 0.34) at transparency 0.2 (was 0.45).
			t.expect(glint.shape).toBe("Block")
			t.expect(glint.size).toEqual({ 0.3, 2.8, 0.5 })
			t.expect(glint.pos).toEqual({ gx, 2.3, gz })
			t.expect(glint.rot).toEqual({ 0, -45, 0 })
			t.expect(glint.color).toEqual(Palette.text)
			t.expect(glint.material).toBe("Neon")
			t.expect(glint.transparency).toBe(0.2)
			t.expect(#named(dressOf(session, Quality.PARAMS.low), "MirrorGlint_3_3")).toBe(0)
		end)

		t.it("gives an unlit crystal glass caps on medium and high only", function()
			local session = open("c1@3,5")
			local caps = named(dressOf(session, Quality.PARAMS.medium), "Cap_3_5")
			t.expect(#caps).toBe(6)
			-- Lead tuning: a faint warm tint, mix(dull, beam, 0.2) at transparency 0.25, so it still reads as crystal.
			for _, cap in caps do
				t.expect(cap.material).toBe("Glass")
				t.expect(cap.transparency).toBe(0.25)
				t.expect(cap.color).toEqual(Palette.mix(Palette.dull, Palette.beam, 0.2))
				t.expect(cap.color).toEqual({ 125, 120, 118 })
			end
			t.expect(#dressOf(session, Quality.PARAMS.low).parts).toBe(0)
			t.expect(#named(dressOf(session, Quality.PARAMS.medium), "Core_3_5")).toBe(0)
		end)

		t.it("tints caps by the tier when lit and by beam alone when unlit", function()
			-- c3@5,5, c2@3,4 and c1@4,5 are lit, c1@1,1 is not (see the maxDress layout below).
			local bp = dressOf(open("c1@1,1;m1@3,3;c2@3,4;m1@3,5;c1@4,5;c3@5,5"), Quality.PARAMS.high)
			for _, lit in
				{ { name = "Cap_5_5", tier = 3 }, { name = "Cap_3_4", tier = 2 }, { name = "Cap_4_5", tier = 1 } }
			do
				local caps = named(bp, lit.name)
				t.expect(#caps).toBe(6)
				for _, cap in caps do
					t.expect(cap.material).toBe("Neon")
					t.expect(cap.transparency).toBeNil()
					t.expect(cap.color).toEqual(Palette.mix(Palette.tier(lit.tier), Palette.beam, 0.55))
				end
			end
			local unlitCaps = named(bp, "Cap_1_1")
			t.expect(#unlitCaps).toBe(6)
			for _, cap in unlitCaps do
				t.expect(cap.color).toEqual(Palette.mix(Palette.dull, Palette.beam, 0.2))
			end
			-- An unlit cap of a higher tier takes the same tint: the tier shows only once it is lit.
			local higher = named(dressOf(open("c3@3,5"), Quality.PARAMS.medium), "Cap_3_5")
			t.expect(#higher).toBe(6)
			for _, cap in higher do
				t.expect(cap.material).toBe("Glass")
				t.expect(cap.transparency).toBe(0.25)
				t.expect(cap.color).toEqual(Palette.mix(Palette.dull, Palette.beam, 0.2))
			end
		end)

		t.it("makes every part non-colliding and shadowless, and every blueprint valid", function()
			for _, layout in { "c1@3,5", "m1@3,3;c1@3,5", "c1@1,1;m1@3,3;c2@3,4;m1@3,5;c1@4,5;c3@5,5" } do
				local session = open(layout)
				for _, tier in Quality.TIERS do
					local bp = dressOf(session, Quality.PARAMS[tier])
					bp:merge(YardDress.sunseed(session.data.yardSize, session.terrain))
					t.expect(#bp:validate()).toBe(0)
					for _, spec in bp.parts do
						t.expect(spec.collide).toBe(false)
						t.expect(spec.shadow).toBe(false)
					end
				end
			end
		end)
	end)

	t.describe("YardDress geometry", function()
		t.it("toEuler inverts Blueprint.rotationMatrix for 200 seeded random rotations", function()
			local rng = Rng.new(57)
			for _ = 1, 200 do
				local rot = { rng:nextRange(-89, 89), rng:nextRange(-179, 179), rng:nextRange(-179, 179) }
				local m = Blueprint.rotationMatrix(rot)
				local back = YardDress.toEuler(m)
				for axis = 1, 3 do
					t.expect(math.abs(back[axis] - rot[axis])).toBeLessThan(1e-9)
				end
				t.expect(matricesClose(Blueprint.rotationMatrix(back), m, 1e-9)).toBe(true)
				-- Any orientation, also past 90 degrees of pitch, comes back as the same rotation.
				local wild = { rng:nextRange(-180, 180), rng:nextRange(-360, 360), rng:nextRange(-360, 360) }
				local wm = Blueprint.rotationMatrix(wild)
				t.expect(matricesClose(Blueprint.rotationMatrix(YardDress.toEuler(wm)), wm, 1e-9)).toBe(true)
			end
		end)

		t.it("sits every cap of a lit crystal on its shard", function()
			capsSit(t, open("m1@3,3;c1@3,5"), 3, 5)
		end)

		t.it("sits every cap of an unlit crystal on its shard, tilted shards included", function()
			capsSit(t, open("c1@3,5"), 3, 5)
			capsSit(t, open("c1@1,1;m1@3,3;c2@3,4;m1@3,5;c1@4,5;c3@5,5"), 1, 1)
		end)
	end)

	t.describe("YardDress maxDress", function()
		-- Lit, by tier then key: c3@5,5, c2@3,4, c1@4,5 (9 parts each); glints on 3,3 and 3,5; unlit caps on 1,1 (6).
		local layout = "c1@1,1;m1@3,3;c2@3,4;m1@3,5;c1@4,5;c3@5,5"

		local function keeps(maxDress: number): { [string]: number }
			local seen: { [string]: number } = {}
			for _, spec in dressOf(open(layout), withCap(maxDress)).parts do
				local name = spec.name or "?"
				seen[name] = (seen[name] or 0) + 1
			end
			return seen
		end

		t.it("has the layout lit as the test expects", function()
			local session = open(layout)
			t.expect(session.data.layout).toBe(layout)
			t.expect(#dressOf(session, Quality.PARAMS.high).parts).toBe(27 + 2 + 6)
		end)

		t.it("keeps the Sunseed first: nothing of the dress under 14", function()
			t.expect((next(keeps(13)))).toBeNil()
		end)

		t.it("keeps lit crystals by tier, whole, before anything else", function()
			local first = keeps(13 + 9)
			t.expect(first.Cap_5_5).toBe(6)
			t.expect(first.Core_5_5).toBe(1)
			t.expect(first.HaloOuter_5_5).toBe(1)
			t.expect(first.HaloInner_5_5).toBe(1)
			t.expect(first.Cap_3_4).toBeNil()
			-- Room for 8 more is not room for the next crystal, and nothing of lower priority takes its place.
			local stuck = keeps(13 + 17)
			t.expect(stuck.Cap_3_4).toBeNil()
			t.expect(stuck.MirrorGlint_3_3).toBeNil()
			t.expect(stuck.Cap_1_1).toBeNil()
			local two = keeps(13 + 18)
			t.expect(two.Cap_3_4).toBe(6)
			t.expect(two.Core_4_5).toBeNil()
		end)

		t.it("keeps mirror glints after every lit crystal, and unlit caps last", function()
			local glints = keeps(13 + 27 + 1)
			t.expect(glints.Core_4_5).toBe(1)
			t.expect(glints.MirrorGlint_3_3).toBe(1)
			t.expect(glints.MirrorGlint_3_5).toBeNil()
			local noUnlit = keeps(13 + 27 + 2 + 5)
			t.expect(noUnlit.MirrorGlint_3_5).toBe(1)
			t.expect(noUnlit.Cap_1_1).toBeNil()
			local all = keeps(13 + 27 + 2 + 6)
			t.expect(all.Cap_1_1).toBe(6)
		end)

		t.it("gives the light to the first `lights` lit crystals, by tier then key", function()
			local bp = dressOf(open(layout), withCap(220, 2))
			t.expect(named(bp, "Core_5_5")[1].light).toBeTruthy()
			t.expect(named(bp, "Core_3_4")[1].light).toBeTruthy()
			t.expect(named(bp, "Core_4_5")[1].light).toBeNil()
		end)
	end)

	t.describe("YardDress.beamPath and sunseed", function()
		t.it("gives the bars' ends of YardBlueprint.beam, in segment order", function()
			for _, layout in { "c1@3,5", "m1@3,3;c1@3,5", "c1@1,1;m1@3,3;c2@3,4;m1@3,5;c1@4,5;c3@5,5" } do
				local session = open(layout)
				local path = YardDress.beamPath(session.result)
				local bars: { [string]: Blueprint.PartSpec } = {}
				local barCount = 0
				for _, spec in YardBlueprint.beam(session.result).parts do
					if string.match(spec.name or "", "^Beam_%d+$") then
						bars[spec.name :: string] = spec
						barCount += 1
					end
				end
				t.expect(#path).toBe(barCount)
				local lastIndex = 0
				for _, entry in path do
					t.expect(entry.index).toBeGreaterThan(lastIndex)
					lastIndex = entry.index
					local bar = bars[`Beam_{entry.index}`]
					t.expect(bar).toBeTruthy()
					local segment = session.result.segments[entry.index]
					t.expect(entry.power).toBe(segment.power)
					for axis = 1, 3 do
						local half = bar.size[axis] / 2
						local lo, hi = bar.pos[axis] - half, bar.pos[axis] + half
						local ends = { entry.a[axis], entry.b[axis] }
						table.sort(ends)
						if math.abs(entry.a[axis] - entry.b[axis]) > EPS then
							t.expect(ends[1]).toBeCloseTo(lo, EPS)
							t.expect(ends[2]).toBeCloseTo(hi, EPS)
						else
							t.expect(entry.a[axis]).toBeCloseTo(bar.pos[axis], EPS)
						end
					end
					t.expect(entry.a[2]).toBe(YardBlueprint.BEAM_HEIGHT)
				end
			end
			t.expect(#YardDress.beamPath(nil)).toBe(0)
		end)

		t.it("meets the sleeves at a turn so the corner is covered once", function()
			-- The first mirror: bar 1 runs east from the Sunseed to the mirror, bar 2 turns south to the crystal.
			local session = open("m1@3,3;c1@3,5")
			local path = YardDress.beamPath(session.result)
			t.expect(#path).toBe(2)
			local ends = YardDress.sleeveEnds(path, { [1] = 1.8, [2] = 2.4 })
			local one, two = path[1], path[2]
			local ex, ez = math.sign(one.b[1] - one.a[1]), math.sign(one.b[3] - one.a[3])
			local sx, sz = math.sign(two.b[1] - two.a[1]), math.sign(two.b[3] - two.a[3])
			t.expect(ex * sx + ez * sz).toBe(0)
			-- The Sunseed's start and the beam's last end stay; bar 1 runs on by half bar 2's band, bar 2 starts half
			-- bar 1's band later.
			t.expect(ends[1].a).toEqual(one.a)
			t.expect(ends[2].b).toEqual(two.b)
			t.expect(ends[1].b).toEqual({ one.b[1] + ex * 1.2, one.b[2], one.b[3] + ez * 1.2 })
			t.expect(ends[2].a).toEqual({ two.a[1] + sx * 0.9, two.a[2], two.a[3] + sz * 0.9 })
			-- A sleeve with no width (not built) moves nothing at its joint.
			local bare = YardDress.sleeveEnds(path, { [1] = 1.8 })
			t.expect(bare[1].b).toEqual(one.b)
			t.expect(bare[2].a).toEqual({ two.a[1] + sx * 0.9, two.a[2], two.a[3] + sz * 0.9 })
			-- The bar ends of beamPath are left as they were.
			t.expect(YardDress.beamPath(session.result)[1].b).toEqual(one.b)

			-- A straight continuation keeps its ends; a branch off it starts half the incoming band later.
			local h = YardBlueprint.BEAM_HEIGHT
			local tee: YardDress.Path = {
				{ a = { 0, h, 0 }, b = { 6, h, 0 }, power = 1, index = 1 },
				{ a = { 6, h, 0 }, b = { 18, h, 0 }, power = 1, index = 2 },
				{ a = { 6, h, 0 }, b = { 6, h, 12 }, power = 1, index = 3 },
			}
			local split = YardDress.sleeveEnds(tee, { [1] = 2, [2] = 2, [3] = 2 })
			t.expect(split[1].b).toEqual({ 6, h, 0 })
			t.expect(split[2].a).toEqual({ 6, h, 0 })
			t.expect(split[3].a).toEqual({ 6, h, 1 })
			t.expect(split[3].b).toEqual({ 6, h, 12 })
			t.expect((next(YardDress.sleeveEnds({}, {})))).toBe(nil)
		end)

		t.it("builds a 13-part brass Sunseed, none of it gold", function()
			local session = open("c1@3,5")
			local bp = YardDress.sunseed(session.data.yardSize, session.terrain)
			t.expect(#bp.parts).toBe(13)
			t.expect(#named(bp, "CageBar")).toBe(4)
			t.expect(#named(bp, "CageCrown")).toBe(8)
			t.expect(#named(bp, "Corona")).toBe(1)
			for _, spec in bp.parts do
				local gold = spec.color[1] == Palette.gold[1]
					and spec.color[2] == Palette.gold[2]
					and spec.color[3] == Palette.gold[3]
				t.expect(gold).toBe(false)
			end
			for _, spec in named(bp, "CageBar") do
				t.expect(spec.color).toEqual(Palette.brass)
				t.expect(spec.material).toBe("Metal")
			end
			local corona = named(bp, "Corona")[1]
			local sx, sz = YardBlueprint.tileCenter(0, 3)
			t.expect(corona.pos).toEqual({ sx, YardBlueprint.BEAM_HEIGHT, sz })
			t.expect(corona.color).toEqual(Palette.sunseed)
			t.expect(corona.transparency).toBe(0.75)
			-- The crown's bars run along its circle.
			for _, spec in named(bp, "CageCrown") do
				local m = Blueprint.rotationMatrix(spec.rot)
				local along = { m[3], m[6], m[9] }
				local out = { spec.pos[1] - sx, 0, spec.pos[3] - sz }
				t.expect(math.abs(along[1] * out[1] + along[3] * out[3])).toBeLessThan(1e-9)
				t.expect(math.sqrt(out[1] ^ 2 + out[3] ^ 2)).toBeCloseTo(1.75, 1e-9)
			end
		end)
	end)
end
