--!strict
-- BoardAnswers (Round Toy Contract 3.5): the server-only answers. Every par layout traces to its par, and placing it
-- through Round.act gives exactly 1000 points.
local TestKit = require("../lib/TestKit")
local BeamSim = require("../../src/shared/Logic/BeamSim")
local BoardAnswers = require("../../src/server/Data/BoardAnswers")
local BoardPool = require("../../src/shared/Config/BoardPool")
local Layout = require("../../src/shared/Logic/Layout")
local Round = require("../../src/shared/Logic/Round")

local TOLERANCE = 1e-9 -- relative

local function near(a: number, b: number): boolean
	return math.abs(a - b) <= TOLERANCE * math.max(1, math.abs(b))
end

return function(t: TestKit.TestKit)
	t.describe("BoardAnswers", function()
		t.it("has one answer per board and one board per answer", function()
			local count = 0
			for id, answer in BoardAnswers.byId do
				count += 1
				t.expect(answer.id).toBe(id)
				t.expect(BoardPool.byId(id) ~= nil).toBe(true)
				t.expect(answer.par).toBe((BoardPool.byId(id) :: Round.Board).par)
			end
			t.expect(count).toBe(#BoardPool.boards)
			for _, board in BoardPool.boards do
				t.expect(BoardAnswers.byId[board.id] ~= nil).toBe(true)
			end
		end)

		t.it("holds layouts that decode, fit the tray and use free tiles only", function()
			for _, board in BoardPool.boards do
				local answer = BoardAnswers.byId[board.id]
				local pieces = Layout.decode(answer.layout)
				if pieces == nil then
					error(`board {board.id}: the layout does not decode`)
				end
				t.expect(Layout.encode(pieces)).toBe(answer.layout)
				local tray = (Round.recipe(board.recipe) :: Round.Recipe).tray
				local used: { [string]: number } = {}
				for key, piece in pieces do
					local code = Layout.bagCode(piece) :: string
					used[code] = (used[code] or 0) + 1
					local x, y = BeamSim.xy(key)
					t.expect(x >= 1 and x <= 5 and y >= 1 and y <= 5).toBe(true)
				end
				for code, count in used do
					if count > (tray[code] or 0) then
						error(`board {board.id}: {count} {code} in the layout, the tray holds {tray[code] or 0}`)
					end
				end
			end
		end)

		t.it("traces every par layout to its par", function()
			for _, board in BoardPool.boards do
				local answer = BoardAnswers.byId[board.id]
				local pieces = Layout.decode(answer.layout) :: Layout.Pieces
				local rate = BeamSim.trace(Layout.toGrid(5, Round.terrain(board), pieces)).rate
				if not (near(rate, answer.par) and near(rate, board.par)) then
					error(`board {board.id}: the layout traces to {rate}, par is {board.par}`)
				end
			end
		end)

		t.it("gives exactly 1000 points when the par layout is placed through Round.act", function()
			for _, board in BoardPool.boards do
				local pieces = Layout.decode(BoardAnswers.byId[board.id].layout) :: Layout.Pieces
				local keys: { number } = {}
				for key in pieces do
					table.insert(keys, key)
				end
				table.sort(keys)
				local round = Round.open(board, 0)
				for _, key in keys do
					local x, y = BeamSim.xy(key)
					local piece = pieces[key]
					local action = { type = "place", code = Layout.bagCode(piece), x = x, y = y, o = piece.o }
					local outcome = Round.act(round, action, round.startsAt + 0.5)
					if not outcome.ok then
						error(`board {board.id}: placing {action.code} at {x},{y} was refused: {outcome.reason}`)
					end
				end
				t.expect(Round.points(round)).toBe(1000)
			end
		end)

		t.it("keeps the builder's facts consistent", function()
			for _, board in BoardPool.boards do
				local answer = BoardAnswers.byId[board.id]
				t.expect(answer.batches >= 2 and answer.batches <= 4).toBe(true)
				t.expect(answer.greedy <= answer.planner).toBe(true)
				t.expect(math.clamp(answer.greedy, 200, 400)).toBe(board.bronze)
				t.expect(math.clamp(answer.planner, 500, 700)).toBe(board.silver)
				t.expect(board.guide).toBe(answer.crossStep ~= nil and answer.crossStep <= 8)
			end
		end)
	end)
end
