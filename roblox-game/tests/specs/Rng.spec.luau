--!strict
local Rng = require("../../src/shared/Util/Rng")
local TestKit = require("../lib/TestKit")

local TWO_32 = 4294967296

-- The raw 32-bit outputs behind nextNumber, which is what the golden values pin.
local function draws(rng: Rng.Rng, count: number): { number }
	local out = {}
	for i = 1, count do
		out[i] = rng:nextNumber() * TWO_32
	end
	return out
end

local function sorted(list: { number }): { number }
	local copy = table.clone(list)
	table.sort(copy)
	return copy
end

return function(t: TestKit.TestKit)
	t.describe("Rng", function()
		-- Golden values were produced by independent reference implementations (Python big integers and the
		-- canonical JavaScript splitmix32). They must never change: a drift here means saved seeds replay differently.
		t.describe("golden sequences", function()
			t.it("pins the stream for fixed seeds", function()
				t.expect(draws(Rng.new(12345), 5)).toEqual({ 312370311, 140535456, 1847039951, 3058266045, 4245999072 })
				t.expect(draws(Rng.new(0), 5)).toEqual({ 1684164658, 3653269916, 2939563536, 2141751570, 3295091513 })
				t.expect(draws(Rng.new(1), 5)).toEqual({ 4114278092, 2788919815, 2346554250, 2297666396, 308437902 })
			end)

			t.it("pins negative seeds and seeds beyond 32 bits", function()
				t.expect(draws(Rng.new(-1), 5)).toEqual({ 2957796267, 276537552, 2006453010, 28337419, 3685833564 })
				t.expect(draws(Rng.new(4294967296), 3)).toEqual({ 2555361936, 3052288556, 544278167 })
				t.expect(draws(Rng.new(8000000123), 3)).toEqual({ 2472206463, 1200793804, 660292583 })
				t.expect(draws(Rng.new(2 ^ 53), 3)).toEqual({ 1286310710, 1761517422, 1670052024 })
			end)

			t.it("does not confuse a seed with the same seed plus 2^32", function()
				t.expect(draws(Rng.new(12345 + TWO_32), 3)).toEqual({ 3269054002, 2219975718, 2375634353 })
			end)

			t.it("uses the integer part of a fractional seed", function()
				t.expect(draws(Rng.new(3.7), 3)).toEqual(draws(Rng.new(3), 3))
				t.expect(draws(Rng.new(-12345.5), 3)).toEqual({ 4170720912, 1730092634, 2019132212 })
			end)

			t.it("pins the derived helpers", function()
				local dice = Rng.new(2024)
				local rolls = {}
				for i = 1, 12 do
					rolls[i] = dice:nextInt(1, 6)
				end
				t.expect(rolls).toEqual({ 2, 1, 3, 4, 3, 4, 6, 6, 1, 1, 1, 2 })

				t.expect(Rng.new(42):shuffle({ 1, 2, 3, 4, 5, 6, 7, 8, 9, 10 }))
					.toEqual({ 5, 9, 3, 6, 4, 2, 1, 7, 8, 10 })

				local picker = Rng.new(99)
				local picks = {}
				for i = 1, 10 do
					picks[i] = picker:pick({ "a", "b", "c", "d" })
				end
				t.expect(table.concat(picks)).toBe("bbacacbadb")

				local coin = Rng.new(5)
				local flips = {}
				for i = 1, 10 do
					flips[i] = if coin:chance(0.5) then "H" else "T"
				end
				t.expect(table.concat(flips)).toBe("HTHHTTTTHT")

				local loot = Rng.new(7)
				local drops = {}
				for i = 1, 12 do
					drops[i] = loot:weighted({
						{ item = "c", weight = 70 },
						{ item = "r", weight = 25 },
						{ item = "e", weight = 5 },
					})
				end
				t.expect(table.concat(drops)).toBe("rcccccrccccc")

				local ranged = Rng.new(12345)
				t.expect(ranged:nextRange(-5, 5)).toBeCloseTo(-4.272706194315106, 1e-12)
				t.expect(ranged:nextRange(-5, 5)).toBeCloseTo(-4.672790393233299, 1e-12)
			end)
		end)

		t.describe("determinism", function()
			t.it("gives the same sequence for the same seed", function()
				t.expect(draws(Rng.new(777), 200)).toEqual(draws(Rng.new(777), 200))
			end)

			t.it("gives unrelated sequences for neighbouring seeds", function()
				local a, b = draws(Rng.new(1000), 500), draws(Rng.new(1001), 500)
				local equal, bothLow = 0, 0
				for i = 1, 500 do
					if a[i] == b[i] then
						equal += 1
					end
					if a[i] < TWO_32 / 2 and b[i] < TWO_32 / 2 then
						bothLow += 1
					end
				end
				t.expect(equal).toBe(0)
				-- Independent streams agree on "low half" a quarter of the time.
				t.expect(bothLow / 500).toBeCloseTo(0.25, 0.06)
			end)

			t.it("spreads the first draw of consecutive seeds", function()
				local sum = 0
				local seen = {}
				for seed = 1, 1000 do
					local first = Rng.new(seed):nextNumber()
					t.expect(seen[first]).toBeNil()
					seen[first] = true
					sum += first
				end
				t.expect(sum / 1000).toBeCloseTo(0.5, 0.03)
			end)
		end)

		t.describe("nextNumber", function()
			t.it("stays in [0, 1) over many draws", function()
				local rng = Rng.new(1)
				local low, high = math.huge, -math.huge
				for _ = 1, 20000 do
					local value = rng:nextNumber()
					low, high = math.min(low, value), math.max(high, value)
				end
				t.expect(low).toBeAtLeast(0)
				t.expect(high).toBeLessThan(1)
				-- ...and actually uses the whole interval.
				t.expect(low).toBeLessThan(0.001)
				t.expect(high).toBeGreaterThan(0.999)
			end)

			t.it("is roughly uniform", function()
				local rng = Rng.new(2)
				local buckets = table.create(10, 0)
				local sum = 0
				for _ = 1, 20000 do
					local value = rng:nextNumber()
					sum += value
					buckets[math.floor(value * 10) + 1] += 1
				end
				t.expect(sum / 20000).toBeCloseTo(0.5, 0.01)
				for _, count in buckets do
					-- Expected 2000 per bucket with a standard deviation of about 42.
					t.expect(count).toBeGreaterThan(1800)
					t.expect(count).toBeLessThan(2200)
				end
			end)

			t.it("has no visible bias in the low tail that rare drops depend on", function()
				local rng = Rng.new(3)
				local hits = 0
				for _ = 1, 200000 do
					if rng:nextNumber() < 0.01 then
						hits += 1
					end
				end
				-- Expected 2000 with a standard deviation of about 44.
				t.expect(hits).toBeGreaterThan(1800)
				t.expect(hits).toBeLessThan(2200)
			end)
		end)

		t.describe("nextRange", function()
			t.it("stays in [min, max) over many draws", function()
				local rng = Rng.new(4)
				for _, range in { { 0, 1 }, { -5, 5 }, { 10, 10.5 }, { -1000000, -999999 }, { 0, 1e12 } } do
					local min, max = range[1], range[2]
					local low, high = math.huge, -math.huge
					for _ = 1, 5000 do
						local value = rng:nextRange(min, max)
						low, high = math.min(low, value), math.max(high, value)
					end
					t.expect(low).toBeAtLeast(min)
					t.expect(high).toBeLessThan(max)
					-- Both ends of the interval are approached.
					t.expect(low).toBeLessThan(min + (max - min) * 0.01)
					t.expect(high).toBeGreaterThan(max - (max - min) * 0.01)
				end
			end)

			t.it("never returns max even when rounding would land on it", function()
				-- Doubles near 1e15 are 0.125 apart, so one draw in eight would round up to max.
				local rng = Rng.new(5)
				local min, max = 1e15, 1e15 + 0.5
				for _ = 1, 5000 do
					local value = rng:nextRange(min, max)
					t.expect(value).toBeAtLeast(min)
					t.expect(value).toBeLessThan(max)
				end
			end)

			t.it("returns min for an empty interval", function()
				t.expect(Rng.new(6):nextRange(3, 3)).toBe(3)
			end)

			t.it("rejects a reversed or NaN interval", function()
				local rng = Rng.new(6)
				t.expect(function()
					rng:nextRange(2, 1)
				end).toThrow()
				t.expect(function()
					rng:nextRange(0 / 0, 1)
				end).toThrow()
			end)
		end)

		t.describe("nextInt", function()
			t.it("returns integers covering both inclusive bounds", function()
				local rng = Rng.new(7)
				local counts = table.create(6, 0)
				for _ = 1, 12000 do
					local value = rng:nextInt(1, 6)
					t.expect(value % 1).toBe(0)
					t.expect(value).toBeAtLeast(1)
					t.expect(value).toBeAtMost(6)
					counts[value] += 1
				end
				for _, count in counts do
					-- Expected 2000 per face with a standard deviation of about 41.
					t.expect(count).toBeGreaterThan(1800)
					t.expect(count).toBeLessThan(2200)
				end
			end)

			t.it("handles negative, single-value and wide ranges", function()
				local rng = Rng.new(8)
				local seen = {}
				for _ = 1, 2000 do
					local value = rng:nextInt(-3, 3)
					t.expect(value).toBeAtLeast(-3)
					t.expect(value).toBeAtMost(3)
					seen[value] = true
				end
				for value = -3, 3 do
					t.expect(seen[value]).toBe(true)
				end

				t.expect(rng:nextInt(5, 5)).toBe(5)

				for _ = 1, 2000 do
					local value = rng:nextInt(1, 1000000000)
					t.expect(value % 1).toBe(0)
					t.expect(value).toBeAtLeast(1)
					t.expect(value).toBeAtMost(1000000000)
				end
			end)

			t.it("rejects a reversed or NaN range", function()
				local rng = Rng.new(8)
				t.expect(function()
					rng:nextInt(5, 1)
				end).toThrow()
				t.expect(function()
					rng:nextInt(1, 0 / 0)
				end).toThrow()
			end)
		end)

		t.describe("chance", function()
			t.it("is never true at 0 or below and always true at 1 or above", function()
				local rng = Rng.new(9)
				for _ = 1, 2000 do
					t.expect(rng:chance(0)).toBe(false)
					t.expect(rng:chance(-1)).toBe(false)
					t.expect(rng:chance(1)).toBe(true)
					t.expect(rng:chance(2)).toBe(true)
				end
			end)

			t.it("matches its probability", function()
				local rng = Rng.new(10)
				local hits = 0
				for _ = 1, 20000 do
					if rng:chance(0.25) then
						hits += 1
					end
				end
				t.expect(hits / 20000).toBeCloseTo(0.25, 0.015)
			end)

			t.it("consumes exactly one draw whatever the probability", function()
				local a, b = Rng.new(11), Rng.new(11)
				a:chance(0)
				a:chance(1)
				b:nextNumber()
				b:nextNumber()
				t.expect(a:nextNumber()).toBe(b:nextNumber())
			end)
		end)

		t.describe("pick", function()
			t.it("returns members of the list and reaches all of them", function()
				local rng = Rng.new(12)
				local list = { "a", "b", "c", "d", "e" }
				local counts: { [string]: number } = {}
				for _ = 1, 5000 do
					local item = rng:pick(list)
					counts[item] = (counts[item] or 0) + 1
				end
				for _, item in list do
					-- Expected 1000 each with a standard deviation of about 28.
					t.expect(counts[item]).toBeGreaterThan(850)
					t.expect(counts[item]).toBeLessThan(1150)
				end
			end)

			t.it("returns the only member of a single-item list", function()
				t.expect(Rng.new(13):pick({ "only" })).toBe("only")
			end)

			t.it("errors on an empty list", function()
				t.expect(function()
					Rng.new(13):pick({})
				end).toThrow()
			end)
		end)

		t.describe("weighted", function()
			t.it("follows the weights", function()
				local rng = Rng.new(14)
				local entries = {
					{ item = "common", weight = 6 },
					{ item = "rare", weight = 3 },
					{ item = "epic", weight = 1 },
				}
				local counts: { [string]: number } = { common = 0, rare = 0, epic = 0 }
				for _ = 1, 30000 do
					counts[rng:weighted(entries)] += 1
				end
				t.expect(counts.common / 30000).toBeCloseTo(0.6, 0.015)
				t.expect(counts.rare / 30000).toBeCloseTo(0.3, 0.015)
				t.expect(counts.epic / 30000).toBeCloseTo(0.1, 0.01)
			end)

			t.it("does not depend on the scale of the weights", function()
				local small, large = Rng.new(15), Rng.new(15)
				for _ = 1, 500 do
					local a = small:weighted({ { item = 1, weight = 0.25 }, { item = 2, weight = 0.75 } })
					local b = large:weighted({ { item = 1, weight = 250 }, { item = 2, weight = 750 } })
					t.expect(a).toBe(b)
				end
			end)

			t.it("never chooses entries whose weight is zero or negative", function()
				local rng = Rng.new(16)
				local entries = {
					{ item = "never-zero", weight = 0 },
					{ item = "yes", weight = 2 },
					{ item = "never-negative", weight = -5 },
					{ item = "also", weight = 1 },
					{ item = "never-trailing", weight = 0 },
				}
				local counts: { [string]: number } = {}
				for _ = 1, 3000 do
					local item = rng:weighted(entries)
					counts[item] = (counts[item] or 0) + 1
				end
				t.expect(counts["never-zero"]).toBeNil()
				t.expect(counts["never-negative"]).toBeNil()
				t.expect(counts["never-trailing"]).toBeNil()
				-- The negative weight must not eat into the others' share: still 2 to 1.
				t.expect(counts.yes / 3000).toBeCloseTo(2 / 3, 0.03)
				t.expect(counts.also / 3000).toBeCloseTo(1 / 3, 0.03)
			end)

			t.it("returns the only entry and supports falsy items", function()
				t.expect(Rng.new(17):weighted({ { item = "only", weight = 0.001 } })).toBe("only")
				t.expect(Rng.new(17):weighted({ { item = false, weight = 1 } })).toBe(false)
			end)

			t.it("errors when the total weight is not positive and finite", function()
				local rng = Rng.new(18)
				t.expect(function()
					rng:weighted({})
				end).toThrow()
				t.expect(function()
					rng:weighted({ { item = "a", weight = 0 }, { item = "b", weight = 0 } })
				end).toThrow()
				t.expect(function()
					rng:weighted({ { item = "a", weight = -1 } })
				end).toThrow()
				t.expect(function()
					rng:weighted({ { item = "a", weight = 0 / 0 } })
				end).toThrow()
				t.expect(function()
					rng:weighted({ { item = "a", weight = math.huge } })
				end).toThrow()
			end)
		end)

		t.describe("shuffle", function()
			t.it("returns the same table, permuted in place", function()
				local rng = Rng.new(19)
				local list = {}
				for i = 1, 100 do
					list[i] = i
				end
				local original = table.clone(list)
				local result = rng:shuffle(list)
				t.expect(result == list).toBe(true)
				t.expect(#list).toBe(100)
				t.expect(sorted(list)).toEqual(original)
				t.expect(t.deepEqual(list, original)).toBe(false)
			end)

			t.it("keeps duplicates", function()
				local list = Rng.new(20):shuffle({ 1, 1, 2, 2, 2, 3 })
				t.expect(sorted(list)).toEqual({ 1, 1, 2, 2, 2, 3 })
			end)

			t.it("leaves empty and single-item lists alone", function()
				t.expect(Rng.new(21):shuffle({})).toEqual({})
				t.expect(Rng.new(21):shuffle({ "x" })).toEqual({ "x" })
			end)

			t.it("puts every item in every position about equally often", function()
				local rng = Rng.new(22)
				local firstCounts = table.create(4, 0)
				local lastCounts = table.create(4, 0)
				for _ = 1, 8000 do
					local list = rng:shuffle({ 1, 2, 3, 4 })
					firstCounts[list[1]] += 1
					lastCounts[list[4]] += 1
				end
				for item = 1, 4 do
					-- Expected 2000 with a standard deviation of about 39.
					t.expect(firstCounts[item]).toBeGreaterThan(1800)
					t.expect(firstCounts[item]).toBeLessThan(2200)
					t.expect(lastCounts[item]).toBeGreaterThan(1800)
					t.expect(lastCounts[item]).toBeLessThan(2200)
				end
			end)
		end)

		t.describe("fork", function()
			t.it("pins the child streams", function()
				local parent = Rng.new(12345)
				t.expect(draws(parent:fork("a"), 3)).toEqual({ 515056028, 649425620, 1532293888 })
				t.expect(draws(parent:fork("b"), 3)).toEqual({ 391097362, 4086078919, 4155459199 })
				t.expect(draws(parent:fork(7), 3)).toEqual({ 790527950, 3093604507, 3012152544 })
				t.expect(draws(parent:fork("7"), 3)).toEqual({ 3810548957, 627090641, 221157724 })
			end)

			t.it("does not advance the parent", function()
				local forked, untouched = Rng.new(23), Rng.new(23)
				local child = forked:fork("loot")
				draws(child, 50)
				forked:fork(1)
				forked:fork(2)
				t.expect(draws(forked, 20)).toEqual(draws(untouched, 20))
			end)

			t.it("is deterministic: same parent position and label, same child", function()
				local parent = Rng.new(24)
				t.expect(draws(parent:fork("chunk"), 20)).toEqual(draws(parent:fork("chunk"), 20))
				t.expect(draws(Rng.new(24):fork("chunk"), 20)).toEqual(draws(parent:fork("chunk"), 20))
				t.expect(draws(Rng.new(24):fork(3), 20)).toEqual(draws(parent:fork(3), 20))
			end)

			t.it("follows the parent's position", function()
				local parent = Rng.new(12345)
				parent:nextNumber()
				t.expect(draws(parent:fork("a"), 3)).toEqual({ 1452207291, 289654053, 4240343486 })
			end)

			t.it("gives streams independent of the parent and of each other", function()
				local parent = Rng.new(25)
				local a, b = draws(parent:fork("a"), 2000), draws(parent:fork("b"), 2000)
				local own = draws(parent, 2000)
				local half = TWO_32 / 2
				local equalAB, equalParent, bothLowAB, bothLowParent = 0, 0, 0, 0
				for i = 1, 2000 do
					if a[i] == b[i] then
						equalAB += 1
					end
					if a[i] == own[i] then
						equalParent += 1
					end
					if a[i] < half and b[i] < half then
						bothLowAB += 1
					end
					if a[i] < half and own[i] < half then
						bothLowParent += 1
					end
				end
				t.expect(equalAB).toBe(0)
				t.expect(equalParent).toBe(0)
				t.expect(bothLowAB / 2000).toBeCloseTo(0.25, 0.04)
				t.expect(bothLowParent / 2000).toBeCloseTo(0.25, 0.04)
			end)

			t.it("spreads children of consecutive numeric labels", function()
				local parent = Rng.new(26)
				local seen = {}
				local sum = 0
				for label = 1, 1000 do
					local first = parent:fork(label):nextNumber()
					t.expect(seen[first]).toBeNil()
					seen[first] = true
					sum += first
				end
				t.expect(sum / 1000).toBeCloseTo(0.5, 0.03)
			end)

			t.it("does not collapse onto the parent for seed 0 and label 0", function()
				t.expect(draws(Rng.new(0):fork(0), 3)).toEqual({ 751444949, 491433693, 2139116859 })
			end)

			t.it("can be forked again", function()
				local root = Rng.new(27)
				local viaChain = draws(root:fork("world"):fork("trees"), 10)
				t.expect(viaChain).toEqual(draws(Rng.new(27):fork("world"):fork("trees"), 10))
				t.expect(t.deepEqual(viaChain, draws(root:fork("trees"):fork("world"), 10))).toBe(false)
			end)

			t.it("rejects a non-finite label", function()
				local parent = Rng.new(28)
				t.expect(function()
					parent:fork(0 / 0)
				end).toThrow()
				t.expect(function()
					parent:fork(math.huge)
				end).toThrow()
			end)
		end)

		t.describe("hashString", function()
			t.it("matches the published FNV-1a test vectors", function()
				t.expect(Rng.hashString("")).toBe(2166136261)
				t.expect(Rng.hashString("a")).toBe(3826002220)
				t.expect(Rng.hashString("foobar")).toBe(3214735720)
			end)

			t.it("is stable for arbitrary and multi-byte text", function()
				t.expect(Rng.hashString("hello world")).toBe(3582672807)
				t.expect(Rng.hashString("daily:2026-12-14")).toBe(134209596)
				t.expect(Rng.hashString("héllo ✓")).toBe(3031106471)
			end)

			t.it("returns 32-bit integers that differ for similar strings", function()
				local seen = {}
				for i = 1, 2000 do
					local hash = Rng.hashString("item_" .. i)
					t.expect(hash % 1).toBe(0)
					t.expect(hash).toBeAtLeast(0)
					t.expect(hash).toBeLessThan(TWO_32)
					t.expect(seen[hash]).toBeNil()
					seen[hash] = true
				end
				t.expect(Rng.hashString("ab") == Rng.hashString("ba")).toBe(false)
			end)

			t.it("makes a usable seed", function()
				local seed = Rng.hashString("server-42")
				t.expect(draws(Rng.new(seed), 5)).toEqual(draws(Rng.new(Rng.hashString("server-42")), 5))
			end)
		end)

		t.describe("seed validation", function()
			t.it("rejects seeds that are not finite numbers", function()
				t.expect(function()
					Rng.new(0 / 0)
				end).toThrow()
				t.expect(function()
					Rng.new(math.huge)
				end).toThrow()
				t.expect(function()
					Rng.new(-math.huge)
				end).toThrow()
				t.expect(function()
					Rng.new("12345" :: any)
				end).toThrow()
				t.expect(function()
					Rng.new(nil :: any)
				end).toThrow()
			end)
		end)
	end)
end
