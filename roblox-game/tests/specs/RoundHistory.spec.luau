--!strict
-- RoundHistory (D59, build/pass2/spec.md 3.2.1): saw, record, repair, medalCount, bestEver and view.
local BoardPool = require("../../src/shared/Config/BoardPool")
local RoundHistory = require("../../src/shared/Logic/RoundHistory")
local TestKit = require("../lib/TestKit")

-- What a JSON encode and decode (a DataStore write and read) does to tables of these shapes: a table whose keys are
-- exactly 1..n stays an array, every other key becomes a string, and numbers, strings and booleans stay as they are.
local function jsonLike(value: any): any
	if type(value) ~= "table" then
		return value
	end
	local size = 0
	local integers = true
	for key in value do
		size += 1
		if type(key) ~= "number" or key ~= math.floor(key) or key < 1 then
			integers = false
		end
	end
	local out = {}
	if integers and size == #value then
		for index = 1, size do
			out[index] = jsonLike(value[index])
		end
	else
		for key, item in value do
			out[tostring(key)] = jsonLike(item)
		end
	end
	return out
end

-- Every board id of a recipe, in id order.
local function idsOf(recipe: string): { number }
	local ids: { number } = {}
	for _, board in BoardPool.byRecipe(recipe) do
		table.insert(ids, board.id)
	end
	return ids
end

local function hasId(value: any, depth: number?): boolean
	-- True when any number in `value` (keys included) is a board id of the pool.
	if type(value) == "number" then
		return BoardPool.byId(value) ~= nil
	elseif type(value) == "string" then
		local parsed = tonumber(value)
		return parsed ~= nil and BoardPool.byId(parsed) ~= nil
	elseif type(value) == "table" and (depth or 0) < 8 then
		for key, item in value do
			if hasId(key, (depth or 0) + 1) or hasId(item, (depth or 0) + 1) then
				return true
			end
		end
	end
	return false
end

return function(t: TestKit.TestKit)
	t.describe("RoundHistory", function()
		local tight = idsOf("tight5")
		local classic = idsOf("classic5")

		t.it("starts empty, with an empty played list for each recipe of the pool", function()
			local h = RoundHistory.new()
			t.expect(h).toEqual({
				poolVersion = BoardPool.VERSION,
				n = 0,
				started = 0,
				medals = { none = 0, bronze = 0, silver = 0, gold = 0, sun = 0 },
				played = { tight5 = {}, classic5 = {} },
				best = {},
				day = 0,
				paidToday = 0,
			})
			t.expect(RoundHistory.new() ~= h).toBe(true)
		end)

		t.it("saw counts the start and moves the id to the end without duplicating it", function()
			local h = RoundHistory.new()
			RoundHistory.saw(h, tight[1], "tight5")
			RoundHistory.saw(h, tight[2], "tight5")
			RoundHistory.saw(h, tight[3], "tight5")
			t.expect(h.played.tight5).toEqual({ tight[1], tight[2], tight[3] })
			RoundHistory.saw(h, tight[1], "tight5")
			t.expect(h.played.tight5).toEqual({ tight[2], tight[3], tight[1] })
			RoundHistory.saw(h, tight[1], "tight5")
			t.expect(h.played.tight5).toEqual({ tight[2], tight[3], tight[1] })
			RoundHistory.saw(h, classic[1], "classic5")
			t.expect(h.played.classic5).toEqual({ classic[1] })
			t.expect(h.started).toBe(6)
			t.expect(h.n).toBe(0)
		end)

		t.it("record counts the round and its medal and keeps the best points per board", function()
			local h = RoundHistory.new()
			RoundHistory.record(h, tight[1], 520, "silver")
			t.expect(h.n).toBe(1)
			t.expect(h.medals).toEqual({ none = 0, bronze = 0, silver = 1, gold = 0, sun = 0 })
			t.expect(h.best).toEqual({ [tostring(tight[1])] = 520 })
			RoundHistory.record(h, tight[1], 300, "bronze")
			t.expect(h.best[tostring(tight[1])]).toBe(520)
			RoundHistory.record(h, tight[1], 1000, "sun")
			t.expect(h.best[tostring(tight[1])]).toBe(1000)
			RoundHistory.record(h, tight[2], 0, "none")
			t.expect(h.best[tostring(tight[2])]).toBe(0)
			t.expect(h.n).toBe(4)
			t.expect(h.medals).toEqual({ none = 1, bronze = 1, silver = 1, gold = 0, sun = 1 })
			-- A second medal of a kind adds to its count (Deal's Classic 5 unlock reads the total).
			RoundHistory.record(h, tight[3], 610, "silver")
			t.expect(h.n).toBe(5)
			t.expect(h.medals).toEqual({ none = 1, bronze = 1, silver = 2, gold = 0, sun = 1 })
			t.expect(h.best[tostring(tight[3])]).toBe(610)
			-- record does not touch the started count or the played lists.
			t.expect(h.started).toBe(0)
			t.expect(h.played.tight5).toEqual({})
		end)

		t.it("medalCount counts bronze, silver, gold and sun, not none", function()
			local h = RoundHistory.new()
			t.expect(RoundHistory.medalCount(h)).toBe(0)
			RoundHistory.record(h, tight[1], 0, "none")
			RoundHistory.record(h, tight[1], 0, "none")
			t.expect(RoundHistory.medalCount(h)).toBe(0)
			RoundHistory.record(h, tight[1], 400, "bronze")
			RoundHistory.record(h, tight[2], 700, "silver")
			RoundHistory.record(h, tight[3], 850, "gold")
			RoundHistory.record(h, classic[1], 1000, "sun")
			t.expect(RoundHistory.medalCount(h)).toBe(4)
			RoundHistory.record(h, tight[4], 380, "bronze")
			t.expect(h.medals.bronze).toBe(2)
			t.expect(h.medals.none).toBe(2)
			t.expect(RoundHistory.medalCount(h)).toBe(5)
		end)

		t.it("bestEver is the highest best, 0 when empty or after a round of 0 points", function()
			local h = RoundHistory.new()
			t.expect(RoundHistory.bestEver(h)).toBe(0)
			RoundHistory.record(h, tight[1], 0, "none")
			t.expect(RoundHistory.bestEver(h)).toBe(0)
			RoundHistory.record(h, tight[2], 211, "none")
			RoundHistory.record(h, classic[1], 640, "silver")
			RoundHistory.record(h, tight[1], 400, "bronze")
			t.expect(RoundHistory.bestEver(h)).toBe(640)
		end)

		t.it("view holds the counts and no board id", function()
			local h = RoundHistory.new()
			RoundHistory.saw(h, tight[1], "tight5")
			RoundHistory.record(h, tight[1], 1000, "sun")
			RoundHistory.saw(h, classic[2], "classic5")
			RoundHistory.record(h, classic[2], 0, "none")
			local view = RoundHistory.view(h)
			t.expect(view).toEqual({ n = 2, medals = 1 })
			t.expect(hasId(view)).toBe(false)
			-- The view is a new table: changing it does not change the history.
			view.n = 99
			t.expect(h.n).toBe(2)
		end)

		t.it("repair returns the same table and leaves a clean history as it is", function()
			local h = RoundHistory.new()
			RoundHistory.saw(h, tight[2], "tight5")
			RoundHistory.saw(h, tight[1], "tight5")
			RoundHistory.record(h, tight[1], 760, "silver")
			RoundHistory.saw(h, classic[3], "classic5")
			h.day = 20500
			h.paidToday = 3
			local before = table.clone(h)
			local repaired = RoundHistory.repair(h)
			t.expect(repaired == h).toBe(true)
			t.expect(repaired.played.tight5).toEqual({ tight[2], tight[1] })
			t.expect(repaired.played.classic5).toEqual({ classic[3] })
			t.expect(repaired.best).toEqual({ [tostring(tight[1])] = 760 })
			t.expect(repaired.n).toBe(before.n)
			t.expect(repaired.started).toBe(3)
			t.expect(repaired.day).toBe(20500)
			t.expect(repaired.paidToday).toBe(3)
		end)

		t.it("repair drops unknown, foreign-recipe, duplicate and non-integer ids", function()
			local h = RoundHistory.new() :: any
			h.played = {
				tight5 = { tight[1], 999999, classic[1], tight[2], tight[1], 1001.5, "1003", tight[3] },
				classic5 = { classic[2], tight[4], classic[2], -1, 0, classic[1] },
				tight9 = { tight[5] },
			}
			h.best = {
				[tostring(tight[1])] = 640,
				["999999"] = 500, -- unknown board
				[" " .. tostring(tight[2])] = 300, -- not tostring(id)
				[tostring(tight[3])] = "a lot", -- not a number
				[tostring(tight[4])] = -20, -- clamped to 0
				[tostring(classic[1])] = 512.7, -- a whole number
			}
			local repaired = RoundHistory.repair(h)
			-- A duplicate keeps its last place, the most recent begin.
			t.expect(repaired.played.tight5).toEqual({ tight[2], tight[1], tight[3] })
			t.expect(repaired.played.classic5).toEqual({ classic[2], classic[1] })
			t.expect((repaired.played :: any).tight9).toBeNil()
			t.expect(repaired.best).toEqual({
				[tostring(tight[1])] = 640,
				[tostring(tight[4])] = 0,
				[tostring(classic[1])] = 512,
			})
		end)

		t.it("repair clamps counts to whole numbers >= 0 and keeps started >= n", function()
			local h = {
				poolVersion = BoardPool.VERSION,
				n = 7.8,
				started = 3,
				medals = { none = -2, bronze = "x", silver = 2.5, gold = 0 / 0, sun = math.huge },
				played = "not a table",
				best = 12,
				day = -4,
				paidToday = 2.9,
				extra = "kept",
			}
			local repaired = RoundHistory.repair(h) :: any
			t.expect(repaired.n).toBe(7)
			t.expect(repaired.started).toBe(7)
			t.expect(repaired.medals).toEqual({ none = 0, bronze = 0, silver = 2, gold = 0, sun = 0 })
			t.expect(repaired.played).toEqual({ tight5 = {}, classic5 = {} })
			t.expect(repaired.best).toEqual({})
			t.expect(repaired.day).toBe(0)
			t.expect(repaired.paidToday).toBe(2)
			t.expect(repaired.extra).toBe("kept")
		end)

		t.it("repair turns anything that is not a table into a new history, and never throws", function()
			t.expect(RoundHistory.repair(nil)).toEqual(RoundHistory.new())
			for _, value in { false, true, 0, "rounds", math.huge } :: { any } do
				t.expect(RoundHistory.repair(value)).toEqual(RoundHistory.new())
			end
			t.expect(RoundHistory.repair({})).toEqual(RoundHistory.new())
			local frozen = table.freeze({ n = 2, started = 2 })
			local fromFrozen = RoundHistory.repair(frozen)
			t.expect(fromFrozen ~= frozen).toBe(true)
			t.expect(fromFrozen.n).toBe(2)
			t.expect(table.isfrozen(frozen)).toBe(true)
			local odd = {
				poolVersion = BoardPool.VERSION,
				played = { tight5 = { tight5 = {} }, [1] = { tight[1] } },
				best = { [true :: any] = 1, [tostring(tight[1])] = { 5 } },
				medals = "none",
			}
			local ok, oddRepaired = pcall(RoundHistory.repair, odd)
			t.expect(ok).toBe(true)
			t.expect(oddRepaired).toEqual(RoundHistory.new())
		end)

		t.it("survives a JSON-like round trip unchanged", function()
			local h = RoundHistory.new()
			for index = 1, 4 do
				RoundHistory.saw(h, tight[index], "tight5")
				RoundHistory.record(h, tight[index], 100 * index, if index > 2 then "bronze" else "none")
			end
			RoundHistory.saw(h, classic[1], "classic5")
			RoundHistory.saw(h, tight[2], "tight5")
			h.day = 20440
			h.paidToday = 4
			local stored = jsonLike(h)
			local loaded = RoundHistory.repair(stored)
			t.expect(loaded).toEqual(h)
			t.expect(loaded.played.tight5).toEqual({ tight[1], tight[3], tight[4], tight[2] })
			-- An empty played list comes back as an empty table either way.
			local empty = RoundHistory.repair(jsonLike(RoundHistory.new()))
			t.expect(empty).toEqual(RoundHistory.new())
			-- Ids written as numbers as keys of `best` (not JSON-safe) are read back under tostring(id).
			local numbered = RoundHistory.new() :: any
			numbered.best = { [tight[1]] = 300, [tostring(tight[1])] = 200 }
			t.expect(RoundHistory.repair(numbered).best).toEqual({ [tostring(tight[1])] = 300 })
		end)

		t.it("repair of an old poolVersion empties played and best and keeps every count", function()
			local h = RoundHistory.new()
			RoundHistory.saw(h, tight[1], "tight5")
			RoundHistory.record(h, tight[1], 1000, "sun")
			RoundHistory.saw(h, classic[1], "classic5")
			RoundHistory.record(h, classic[1], 450, "bronze")
			RoundHistory.saw(h, tight[2], "tight5")
			h.day = 20441
			h.paidToday = 2
			h.poolVersion = BoardPool.VERSION + 1
			local repaired = RoundHistory.repair(h)
			t.expect(repaired.poolVersion).toBe(BoardPool.VERSION)
			t.expect(repaired.played).toEqual({ tight5 = {}, classic5 = {} })
			t.expect(repaired.best).toEqual({})
			t.expect(repaired.n).toBe(2)
			t.expect(repaired.started).toBe(3)
			t.expect(repaired.medals).toEqual({ none = 0, bronze = 1, silver = 0, gold = 0, sun = 1 })
			t.expect(repaired.day).toBe(20441)
			t.expect(repaired.paidToday).toBe(2)
			-- A missing poolVersion is an old one too.
			local missing = RoundHistory.new() :: any
			RoundHistory.saw(missing, tight[1], "tight5")
			missing.poolVersion = nil
			t.expect(RoundHistory.repair(missing).played.tight5).toEqual({})
			-- A second repair changes nothing.
			local snapshot = jsonLike(repaired)
			t.expect(RoundHistory.repair(repaired)).toEqual(snapshot)
		end)

		t.it("a second repair of a damaged history changes nothing", function()
			local h = {
				poolVersion = BoardPool.VERSION,
				n = 3,
				started = 1,
				medals = { bronze = 2 },
				played = { tight5 = { tight[3], tight[3], classic[1], tight[1] } },
				best = { [tostring(tight[3])] = 401.9, nope = 1 },
				day = 1.5,
			}
			local once = RoundHistory.repair(h)
			local copy = jsonLike(once)
			local twice = RoundHistory.repair(once)
			t.expect(twice).toEqual(copy)
			t.expect(twice.played.tight5).toEqual({ tight[3], tight[1] })
			t.expect(twice.started).toBe(3)
			t.expect(twice.paidToday).toBe(0)
		end)
	end)
end
