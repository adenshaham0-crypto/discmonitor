--!strict
-- BoardPool (Round Toy Contract 3.5): the public pool every client can read. The rules on the generated file.
local TestKit = require("../lib/TestKit")
local Balance = require("../../src/shared/Config/Balance")
local BoardPool = require("../../src/shared/Config/BoardPool")
local YardGen = require("../../src/shared/Logic/YardGen")

local LAYOUT_PATTERN = "[mcpl]%d?@%d+,%d+"
local DIFFICULTIES = { easy = true, medium = true, hard = true }
local FIRST_ID = { tight5 = 1001, classic5 = 2001 }
local SEED_BASE = { tight5 = 100000, classic5 = 200000 }

local function strings(value: any, out: { string }, seen: { [any]: boolean }?): { string }
	local visited = seen or {}
	if type(value) == "string" then
		table.insert(out, value)
	elseif type(value) == "table" and not visited[value] then
		visited[value] = true
		for key, item in value do
			strings(key, out, visited)
			strings(item, out, visited)
		end
	end
	return out
end

return function(t: TestKit.TestKit)
	t.describe("BoardPool", function()
		t.it("holds the pool count of each recipe, with ids in order from 1001 and 2001", function()
			local pool = Balance.round.pool
			for recipe, first in FIRST_ID do
				local boards = BoardPool.byRecipe(recipe)
				t.expect(#boards).toBe(pool.count)
				for index, board in boards do
					t.expect(board.id).toBe(first + index - 1)
					t.expect(board.recipe).toBe(recipe)
				end
			end
			t.expect(#BoardPool.boards).toBe(2 * pool.count)
			t.expect(BoardPool.byRecipe("nope")).toEqual({})
		end)

		t.it("has unique ids and seeds, no seed 0, and finds each board by id", function()
			local ids: { [number]: boolean } = {}
			local seeds: { [number]: boolean } = {}
			for _, board in BoardPool.boards do
				t.expect(ids[board.id]).toBeNil()
				t.expect(seeds[board.seed]).toBeNil()
				ids[board.id] = true
				seeds[board.seed] = true
				t.expect(board.seed ~= 0).toBe(true)
				t.expect(BoardPool.byId(board.id)).toBe(board)
			end
			t.expect(BoardPool.byId(999)).toBeNil()
			t.expect(BoardPool.byId(0 / 0)).toBeNil()
		end)

		t.it("keeps every option in range", function()
			local candidates = Balance.round.pool.candidates
			for _, board in BoardPool.boards do
				local base = SEED_BASE[board.recipe]
				t.expect(board.seed > base and board.seed <= base + candidates * 4).toBe(true)
				t.expect(YardGen.boardSpec(board) ~= nil).toBe(true)
				t.expect(board.entrySide).toBe("W")
				t.expect(board.entryIndex >= 2 and board.entryIndex <= 4).toBe(true)
				t.expect(board.rockDensity >= 0.08 - 1e-12 and board.rockDensity <= 0.16 + 1e-12).toBe(true)
				t.expect(board.par == board.par and board.par > 0 and board.par < math.huge).toBe(true)
				t.expect(DIFFICULTIES[board.difficulty]).toBe(true)
				t.expect(type(board.guide)).toBe("boolean")
			end
		end)

		t.it("has bronze < silver < gold, each line within its bounds", function()
			local round = Balance.round
			for _, board in BoardPool.boards do
				t.expect(board.bronze < board.silver and board.silver < round.gold).toBe(true)
				t.expect(board.bronze >= round.bronzeMin and board.bronze <= round.bronzeMax).toBe(true)
				t.expect(board.silver >= round.silverMin and board.silver <= round.silverMax).toBe(true)
				t.expect(board.bronze % 1).toBe(0)
				t.expect(board.silver % 1).toBe(0)
			end
		end)

		t.it("holds no string that looks like a layout", function()
			for _, text in strings(BoardPool, {}) do
				if string.find(text, LAYOUT_PATTERN) then
					error(`BoardPool holds a layout-like string: {text}`)
				end
			end
		end)
	end)
end
