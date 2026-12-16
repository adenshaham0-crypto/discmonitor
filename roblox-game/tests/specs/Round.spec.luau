--!strict
-- Round (Round Toy Contract 3.4): the pure round rules, and the bots' step that tools/lab/boards.luau builds on.
local TestKit = require("../lib/TestKit")
local Balance = require("../../src/shared/Config/Balance")
local BeamSim = require("../../src/shared/Logic/BeamSim")
local BoardAnswers = require("../../src/server/Data/BoardAnswers")
local BoardPool = require("../../src/shared/Config/BoardPool")
local Game = require("../../src/shared/Logic/Game")
local Layout = require("../../src/shared/Logic/Layout")
local Rng = require("../../src/shared/Util/Rng")
local Round = require("../../src/shared/Logic/Round")
local YardGen = require("../../src/shared/Logic/YardGen")

local OPEN = 100 -- every round here opens at 100: startsAt 103
local LAYOUT_PATTERN = "[mcpl]%d?@%d+,%d+"

-- A board made the way tools/lab/boards.luau makes candidate `seed` (contract 3.6 step 1), with the given numbers.
local function candidate(recipe: string, seed: number, par: number, bronze: number?, silver: number?): Round.Board
	local rng = Rng.new(seed):fork("board")
	rng:chance(0.5)
	local entryIndex = rng:nextInt(2, 4)
	local rockDensity = (8 + rng:nextInt(0, 8)) / 100
	return {
		id = seed,
		recipe = recipe,
		seed = seed,
		rockDensity = rockDensity,
		entrySide = "W",
		entryIndex = entryIndex,
		par = par,
		bronze = bronze or 384,
		silver = silver or 700,
		difficulty = "medium",
		guide = false,
	}
end

local TIGHT = candidate("tight5", 100001, 8.272, 384, 700)

-- The lowest-id board of a recipe in the pool, with its answer's place actions in key order.
local function poolBoard(recipe: string): (Round.Board, { { [string]: any } })
	local board = BoardPool.byRecipe(recipe)[1]
	local pieces = Layout.decode(BoardAnswers.byId[board.id].layout) or {}
	local keys: { number } = {}
	for key in pieces do
		table.insert(keys, key)
	end
	table.sort(keys)
	local actions: { { [string]: any } } = {}
	for _, key in keys do
		local x, y = BeamSim.xy(key)
		local piece = pieces[key]
		table.insert(actions, { type = "place", code = Layout.bagCode(piece), x = x, y = y, o = piece.o })
	end
	return board, actions
end

-- The first empty free tile in key order.
local function emptyTile(round: Round.Round): (number, number)
	local session = round.session
	for y = 1, round.recipe.n do
		for x = 1, round.recipe.n do
			if session.pieces[BeamSim.key(x, y)] == nil and YardGen.isFree(session.terrain, round.recipe.n, x, y) then
				return x, y
			end
		end
	end
	error("no empty tile")
end

-- Every string anywhere in a value.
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
	t.describe("Round.open and the synthetic save", function()
		t.it("opens an empty board with the tray in the bag and no Glow", function()
			local round = Round.open(TIGHT, OPEN)
			local data = round.session.data
			t.expect(round.startsAt).toBe(OPEN + Balance.round.countdown)
			t.expect(round.endsAt).toBe(round.startsAt + Balance.round.recipes.tight5.length)
			t.expect(round.stallFrom).toBe(round.startsAt)
			t.expect(round.bestRate).toBe(0)
			t.expect(round.bestLayout).toBe("")
			t.expect(round.guided).toBe(false)
			t.expect(data.layout).toBe("")
			t.expect(data.glow).toBe(0)
			t.expect(data.bag).toEqual({ m = 5, c1 = 4 })
			t.expect(data.yardSize).toBe(5)
			t.expect(data.yardSeed).toBe(TIGHT.seed)
			t.expect(round.session.terrain).toBe(Round.terrain(TIGHT))
			t.expect(Game.check(round.session)).toBeNil()
			t.expect(Round.open(TIGHT, OPEN, true).guided).toBe(true)
		end)

		t.it("gives each recipe its own tray and length, and copies the tray", function()
			local classic = candidate("classic5", 200001, 17.1, 319, 700)
			local round = Round.open(classic, OPEN)
			t.expect(round.session.data.bag).toEqual({ m = 8, c1 = 6 })
			t.expect(round.endsAt - round.startsAt).toBe(150)
			round.session.data.bag.m = 0
			t.expect(Balance.round.recipes.classic5.tray.m).toBe(8)
			t.expect(Round.recipe("nope")).toBeNil()
			t.expect(function()
				Round.open(candidate("nope", 100001, 1), OPEN)
			end).toThrow()
		end)
	end)

	t.describe("Round.act refusals, first match wins", function()
		t.it("refuses a bad clock, a finished round, the countdown and a non-table, in that order", function()
			local round = Round.open(TIGHT, OPEN)
			local starts = round.startsAt
			local place = { type = "place", code = "m", x = 2, y = 2, o = 0 }
			t.expect(Round.act(round, place, 0 / 0).reason).toBe(Game.Reason.badRequest)
			t.expect(Round.act(round, place, math.huge).reason).toBe(Game.Reason.badRequest)
			t.expect(Round.act(round, place, "103" :: any).reason).toBe(Game.Reason.badRequest)
			t.expect(Round.act(round, "flip", starts - 1).reason).toBe(Round.Reason.notStarted)
			t.expect(Round.act(round, place, round.endsAt).reason).toBe(Round.Reason.over)
			t.expect(Round.act(round, nil, starts).reason).toBe(Game.Reason.badRequest)
			t.expect(Round.act(round, "flip", starts).reason).toBe(Game.Reason.badRequest)
			Round.finish(round, starts + 5, "done")
			t.expect(Round.act(round, place, starts - 1).reason).toBe(Round.Reason.over)
			t.expect(Round.act(round, place, starts + 1).reason).toBe(Round.Reason.over)
			t.expect(round.refused).toBe(9)
			t.expect(round.edits).toBe(0)
		end)

		t.it("never lets a buy, buy-and-place, upgrade, expand, sunrise or clear reach Game", function()
			local round = Round.open(TIGHT, OPEN)
			local now = round.startsAt + 1
			t.expect(Round.act(round, { type = "place", code = "c1", x = 2, y = 2 }, now).ok).toBe(true)
			local before = Game.check(round.session)
			local layout = round.session.data.layout
			for _, action in
				{
					{ type = "buy", kind = "mirror" },
					{ type = "place", kind = "mirror", x = 3, y = 3 },
					{ type = "upgrade", x = 2, y = 2 },
					{ type = "expand" },
					{ type = "sunrise", choice = 1 },
					{ type = "clear" },
					{ type = "teleport" },
					{ type = 5 },
					{},
				} :: { any }
			do
				t.expect(Round.act(round, action, now).reason).toBe(Round.Reason.locked)
			end
			t.expect(round.session.data.layout).toBe(layout)
			t.expect(round.session.data.glow).toBe(0)
			t.expect(round.session.data.yardSize).toBe(5)
			t.expect(Game.check(round.session)).toBe(before)
			t.expect(round.refused).toBe(9)
		end)

		t.it("passes Game's own refusals through and counts them", function()
			local round = Round.open(TIGHT, OPEN)
			local now = round.startsAt
			t.expect(Round.act(round, { type = "place", code = "c1", x = 0, y = 0 }, now).reason)
				.toBe(Game.Reason.badRequest)
			t.expect(Round.act(round, { type = "flip", x = 4, y = 4 }, now).ok).toBe(false)
			t.expect(round.refused).toBe(2)
		end)

		t.it("holds to the tray: a sixth mirror on Tight 5 is none_in_bag", function()
			local round = Round.open(TIGHT, OPEN)
			local now = round.startsAt
			local placed = 0
			for y = 1, 5 do
				for x = 1, 5 do
					if placed < 5 and YardGen.isFree(round.session.terrain, 5, x, y) then
						t.expect(Round.act(round, { type = "place", code = "m", x = x, y = y, o = 0 }, now).ok)
							.toBe(true)
						placed += 1
					end
				end
			end
			t.expect(round.session.data.bag.m or 0).toBe(0)
			local x, y = emptyTile(round)
			t.expect(Round.act(round, { type = "place", code = "m", x = x, y = y, o = 0 }, now).reason)
				.toBe(Game.Reason.noneInBag)
		end)
	end)

	t.describe("Round time edges", function()
		t.it("refuses startsAt - 0.001, accepts startsAt and endsAt - 0.001, refuses endsAt", function()
			local round = Round.open(TIGHT, OPEN)
			local x, y = emptyTile(round)
			local function place(at: number): Game.Outcome
				return Round.act(round, { type = "place", code = "c1", x = x, y = y }, at)
			end
			local function pickup(at: number): Game.Outcome
				return Round.act(round, { type = "pickup", x = x, y = y }, at)
			end
			t.expect(place(round.startsAt - 0.001).reason).toBe(Round.Reason.notStarted)
			t.expect(Round.phase(round, round.startsAt - 0.001)).toBe("countdown")
			t.expect(place(round.startsAt).ok).toBe(true)
			t.expect(Round.phase(round, round.startsAt)).toBe("live")
			t.expect(pickup(round.endsAt - 0.001).ok).toBe(true)
			t.expect(place(round.endsAt).reason).toBe(Round.Reason.over)
			t.expect(Round.phase(round, round.endsAt)).toBe("over")
		end)

		t.it("finishes once: a second finish changes nothing, and endedAt is never after endsAt", function()
			local round = Round.open(TIGHT, OPEN)
			Round.finish(round, round.startsAt + 20, "done")
			Round.finish(round, round.startsAt + 30, "time")
			t.expect(round.endedAt).toBe(round.startsAt + 20)
			t.expect(round.endedBy).toBe("done")
			t.expect(Round.phase(round, round.startsAt + 21)).toBe("over")
			local late = Round.open(TIGHT, OPEN)
			Round.finish(late, late.endsAt + 99, "time")
			t.expect(late.endedAt).toBe(late.endsAt)
		end)

		t.it("gives 0 points and endedBy done for Done in the countdown", function()
			local round = Round.open(TIGHT, OPEN)
			Round.finish(round, OPEN + 1, "done")
			local result = Round.result(round)
			t.expect(result.points).toBe(0)
			t.expect(result.medal).toBe("none")
			t.expect(result.endedBy).toBe("done")
			t.expect(result.endedAt).toBe(OPEN + 1)
			t.expect(result.bestAt).toBeNil()
		end)
	end)

	t.describe("Round scoring", function()
		t.it("keeps the best reached: par then a flip of a mirror stays at 1000 points", function()
			local board, actions = poolBoard("tight5")
			local round = Round.open(board, OPEN)
			for index, action in actions do
				t.expect(Round.act(round, action, round.startsAt + index).ok).toBe(true)
			end
			t.expect(Round.points(round)).toBe(1000)
			local reachedAt = round.bestAt
			local mirror = nil
			for _, action in actions do
				if action.code == "m" then
					mirror = action
				end
			end
			assert(mirror ~= nil, "the first Tight 5 answer has no mirror")
			t.expect(Round.act(round, { type = "flip", x = mirror.x, y = mirror.y }, round.startsAt + 50).ok).toBe(true)
			t.expect(round.session.yardRate < round.bestRate).toBe(true)
			t.expect(Round.points(round)).toBe(1000)
			-- Back to par later: bestAt stays the first time it was reached.
			t.expect(Round.act(round, { type = "flip", x = mirror.x, y = mirror.y }, round.startsAt + 60).ok).toBe(true)
			t.expect(round.bestAt).toBe(reachedAt)
			t.expect(round.bestAt).toBe(#actions)
			Round.finish(round, round.startsAt + 70, "done")
			local result = Round.result(round)
			t.expect(result.points).toBe(1000)
			t.expect(result.medal).toBe("sun")
			t.expect(result.bestLayout).toBe(BoardAnswers.byId[board.id].layout)
			t.expect(result.edits).toBe(#actions + 2)
		end)

		t.it("records one climb entry per raise, in points, at seconds after startsAt", function()
			local board, actions = poolBoard("tight5")
			local round = Round.open(board, OPEN)
			local last = -1
			for index, action in actions do
				Round.act(round, action, round.startsAt + index)
			end
			t.expect(#round.climb >= 1).toBe(true)
			for _, gain in round.climb do
				t.expect(gain.points > last).toBe(true)
				t.expect(gain.t >= 1 and gain.t <= #actions).toBe(true)
				last = gain.points
			end
			t.expect(round.climb[#round.climb].points).toBe(1000)
		end)

		t.it("turns a rate into points of par, and 0 for a bad par", function()
			t.expect(Round.pointsOf(TIGHT, 0)).toBe(0)
			t.expect(Round.pointsOf(TIGHT, 8.272)).toBe(1000)
			t.expect(Round.pointsOf(TIGHT, 8.272 / 2)).toBe(500)
			t.expect(Round.pointsOf(TIGHT, 8.272 * 1.05)).toBe(1050)
			local broken = table.clone(TIGHT)
			broken.par = 0
			t.expect(Round.pointsOf(broken, 5)).toBe(0)
			broken.par = 0 / 0
			t.expect(Round.pointsOf(broken, 5)).toBe(0)
			t.expect(Round.pointsOf(TIGHT, 0 / 0)).toBe(0)
		end)

		t.it("gives each medal at its line and the one below a point under it; above 1000 is sun", function()
			local lines = Round.lines(TIGHT)
			t.expect(lines).toEqual({ bronze = 384, silver = 700, gold = Balance.round.gold, sun = Balance.round.sun })
			local expected = {
				{ lines.bronze - 1, "none" },
				{ lines.bronze, "bronze" },
				{ lines.silver - 1, "bronze" },
				{ lines.silver, "silver" },
				{ lines.gold - 1, "silver" },
				{ lines.gold, "gold" },
				{ lines.sun - 1, "gold" },
				{ lines.sun, "sun" },
				{ 1100, "sun" },
				{ 0, "none" },
			}
			for _, case in expected do
				t.expect(Round.medalOf(TIGHT, case[1] :: number)).toBe(case[2])
			end
		end)

		t.it("draws the pace line from 0 to the Silver line over paceShare of the round", function()
			local round = Round.open(TIGHT, OPEN)
			local span = Balance.round.paceShare * round.recipe.length
			t.expect(Round.paceAt(round, round.startsAt - 2)).toBe(0)
			t.expect(Round.paceAt(round, round.startsAt)).toBe(0)
			t.expect(Round.paceAt(round, round.startsAt + span / 2)).toBe(350)
			t.expect(Round.paceAt(round, round.startsAt + span)).toBe(TIGHT.silver)
			t.expect(Round.paceAt(round, round.endsAt)).toBe(TIGHT.silver)
		end)
		t.it("Round.pace gives the same line from the times alone, as the client's HUD calls it", function()
			local round = Round.open(TIGHT, OPEN)
			local length = round.endsAt - round.startsAt
			for _, offset in { -5, 0, 10, 47.5, 96, 120, 500 } do
				local now = round.startsAt + offset
				t.expect(Round.pace(TIGHT, round.startsAt, length, now)).toBe(Round.paceAt(round, now))
			end
		end)
	end)

	t.describe("Round.view", function()
		t.it("holds no layout string, even after the par layout is placed", function()
			local board, actions = poolBoard("tight5")
			local round = Round.open(board, OPEN, true)
			for index, action in actions do
				Round.act(round, action, round.startsAt + index)
			end
			local view = Round.view(round)
			t.expect(view.board).toBe(board.id)
			t.expect(view.best).toBe(Round.points(round))
			-- In points, not a rate: the par layout is 1000.
			t.expect(view.best).toBe(1000)
			t.expect(view.guided).toBe(true)
			for _, text in strings(view, {}) do
				t.expect(string.find(text, LAYOUT_PATTERN) == nil).toBe(true)
			end
		end)
	end)

	t.describe("Round.edits and Round.step", function()
		t.it("lists edits in the fixed order: crystals, then mirrors o = 0 and o = 1, then each piece", function()
			local terrain = Round.terrain(TIGHT)
			local list = Round.edits(terrain, 5, {}, { c1 = 1, m = 1 })
			local free = 0
			for y = 1, 5 do
				for x = 1, 5 do
					if YardGen.isFree(terrain, 5, x, y) then
						free += 1
					end
				end
			end
			t.expect(#list).toBe(free * 3)
			t.expect(list[1].code).toBe("c1")
			t.expect(list[free + 1]).toEqual({ type = "place", code = "m", x = list[1].x, y = list[1].y, o = 0 })
			t.expect(list[free + 2].o).toBe(1)
			local x, y = list[1].x, list[1].y
			local placed = Round.apply({}, { c1 = 1 }, list[1])
			local after = Round.edits(terrain, 5, placed, {})
			t.expect(after[1]).toEqual({ type = "pickup", x = x, y = y })
			t.expect(#after).toBe(1 + free - 1)
		end)

		t.it("follows the greedy path of the builder's self-test on its six boards", function()
			local boards = {
				{ candidate("tight5", 100001, 8.272), 384 },
				{ candidate("tight5", 100003, 9.64), 459 },
				{ candidate("tight5", 100019, 7.038), 628 },
				{ candidate("classic5", 200001, 17.1), 319 },
				{ candidate("classic5", 200003, 17.202), 185 },
				{ candidate("classic5", 200006, 13.794), 395 },
			}
			for _, case in boards do
				local board = case[1] :: Round.Board
				local terrain = Round.terrain(board)
				local pieces: Layout.Pieces = {}
				local bag = table.clone((Round.recipe(board.recipe) :: Round.Recipe).tray)
				local rate = BeamSim.trace(Layout.toGrid(5, terrain, pieces)).rate
				local steps = 0
				while steps < 50 do
					local step, nextRate = Round.step(terrain, 5, pieces, bag, rate, false)
					if step == nil then
						break
					end
					t.expect(#step).toBe(1)
					t.expect(nextRate > rate).toBe(true)
					pieces, bag = Round.apply(pieces, bag, step[1])
					rate = nextRate
					steps += 1
				end
				t.expect(Round.pointsOf(board, rate)).toBe(case[2])
			end
		end)

		t.it("calls pause every 1,000 traces and leaves its arguments alone", function()
			local terrain = Round.terrain(TIGHT)
			local pieces: Layout.Pieces = {}
			local bag = { m = 5, c1 = 4 }
			local paused = 0
			local step = Round.step(terrain, 5, pieces, bag, math.huge, true, function()
				paused += 1
			end)
			t.expect(step).toBeNil()
			t.expect(paused >= 1).toBe(true)
			t.expect(next(pieces)).toBeNil()
			t.expect(bag).toEqual({ m = 5, c1 = 4 })
		end)
	end)

	t.describe("Round fuzz", function()
		t.it("keeps Game.check nil and points never falling over 300 random actions on 5 boards", function()
			local boards = { BoardPool.byRecipe("tight5")[1], BoardPool.byRecipe("tight5")[2] }
			for _, board in BoardPool.byRecipe("classic5") do
				if #boards < 5 then
					table.insert(boards, board)
				end
			end
			local rng = Rng.new(4711)
			local kinds = { "place", "place", "move", "flip", "pickup", "buy", "upgrade", "clear" }
			for _, board in boards do
				local round = Round.open(board, OPEN)
				local points = 0
				for step = 1, 300 do
					local kind = kinds[rng:nextInt(1, #kinds)]
					local action: { [string]: any } = { type = kind, x = rng:nextInt(0, 6), y = rng:nextInt(0, 6) }
					if kind == "place" then
						action.code = if rng:chance(0.5) then "m" else "c1"
						action.o = rng:nextInt(0, 1)
					elseif kind == "move" then
						action.toX = rng:nextInt(0, 6)
						action.toY = rng:nextInt(0, 6)
					end
					Round.act(round, action, round.startsAt + step * 0.3)
					local problem = Game.check(round.session)
					if problem ~= nil then
						error(`board {board.id}, step {step}: {problem}`)
					end
					local now = Round.points(round)
					if now < points then
						error(`board {board.id}, step {step}: points fell from {points} to {now}`)
					end
					points = now
				end
				t.expect(round.edits + round.refused).toBe(300)
				t.expect(round.session.data.glow).toBe(0)
			end
		end)
	end)
end
