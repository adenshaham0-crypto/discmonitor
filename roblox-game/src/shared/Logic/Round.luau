--!strict
-- Round: one timed round on a fixed board (Round Toy Contract 3.4).
--
-- A round is a synthetic save opened as a Game session on the board's terrain, with the recipe's tray in the bag and
-- no Glow. Only placing from the bag, moving, flipping and picking up reach Game; nothing bought can change a round,
-- and nothing here earns (no Game.settle). The score is the highest beam rate the board reached at any moment, as
-- points of the board's par: a later worse edit never lowers it.
--
-- Pure: time comes in as an argument (server time in seconds) and nothing yields. `pause`, where a function takes
-- it, is the caller's hook to spread a long search over frames.
--
-- Purchase-proof: this module may reach only the modules RoundPurity.spec allows. Never require Entitlements,
-- Catalog, ShopRules, Net or anything under src/server or src/client from here.

local Balance = require("../Config/Balance")
local BoardPool = require("../Config/BoardPool")
local Guard = require("../Util/Guard")
local BeamSim = require("./BeamSim")
local Game = require("./Game")
local Layout = require("./Layout")
local YardGen = require("./YardGen")

local Round = {}

export type Board = BoardPool.Board
export type Medal = "none" | "bronze" | "silver" | "gold" | "sun"
export type Phase = "countdown" | "live" | "over"
export type Recipe = { id: string, n: number, tray: { [string]: number }, length: number }
export type Gain = { t: number, points: number } -- t: seconds after startsAt
-- Exactly a Game action, so it can be sent as one.
export type Edit = {
	type: string, -- "place" | "flip" | "pickup" | "move"
	code: string?,
	x: number,
	y: number,
	o: number?,
	toX: number?,
	toY: number?,
}
export type Hint = { steps: { Edit } } -- R2: one step, or the two steps of a pair

export type Round = {
	board: Board,
	recipe: Recipe,
	session: Game.Session,
	openedAt: number,
	startsAt: number,
	endsAt: number,
	endedAt: number?,
	endedBy: ("time" | "done")?,
	bestRate: number,
	bestAt: number?, -- seconds after startsAt when bestRate was first reached
	bestLayout: string,
	climb: { Gain }, -- one entry per raise of the best
	edits: number,
	refused: number,
	guided: boolean, -- R2
	hint: Hint?, -- R2
	stallFrom: number, -- R2
	hints: number, -- R2
}

export type Result = {
	board: number,
	recipe: string,
	points: number,
	medal: Medal,
	bestRate: number,
	bestAt: number?,
	bestLayout: string,
	layout: string,
	edits: number,
	refused: number,
	endedBy: "time" | "done",
	startsAt: number,
	endedAt: number,
	guided: boolean,
}

-- The `round` state key. Never holds a layout.
export type View = {
	board: number,
	recipe: string,
	startsAt: number,
	endsAt: number,
	best: number, -- points of the best rate (Round.points), so the client draws it without par
	bestAt: number?,
	guided: boolean,
	hint: Hint?,
}

-- The `result` state key.
export type ResultView = {
	board: number,
	recipe: string,
	points: number,
	medal: Medal,
	bestAt: number?,
	edits: number,
	endedBy: "time" | "done",
	answer: string?, -- R2: the par layout, only after the round is over
	nextRecipe: string?, -- R2
	unlocked: { string }?, -- R2
}

Round.Reason = { notStarted = "round_not_started", over = "round_over", locked = "round_locked" }
-- The only actions a round accepts. "place" only with `code` (from the bag); a buy-and-place is refused.
Round.ALLOWED = { place = true, move = true, flip = true, pickup = true } :: { [string]: boolean }

-- A rate must beat the best by more than this to count as a raise.
local EPSILON = 1e-9
-- Codes a round tray can hold, in the bots' fixed order (Round Toy Contract 3.6, step 4).
local EDIT_CODES = { "c1", "m" }

local function refuse(round: Round, reason: string): Game.Outcome
	round.refused += 1
	return { ok = false, reason = reason }
end

local function specOf(board: Board): YardGen.BoardSpec
	return {
		seed = board.seed,
		rockDensity = board.rockDensity,
		entrySide = board.entrySide,
		entryIndex = board.entryIndex,
	}
end

function Round.recipe(id: string): Recipe?
	local recipe = Balance.round.recipes[id]
	if recipe == nil then
		return nil
	end
	return { id = id, n = recipe.n, tray = table.clone(recipe.tray), length = recipe.length }
end

local function recipeOf(board: Board): Recipe
	local recipe = Round.recipe(board.recipe)
	if recipe == nil then
		error(`Round: board {tostring(board.id)} has an unknown recipe {tostring(board.recipe)}`, 3)
	end
	return recipe
end

function Round.terrain(board: Board): YardGen.Terrain
	return YardGen.board(specOf(board))
end

-- The synthetic save a round plays on: an empty board of the recipe's size with the tray in the bag and no Glow.
function Round.newData(board: Board, now: number): Game.Data
	local recipe = recipeOf(board)
	local data = Game.newData(0, now)
	data.layout = ""
	data.bag = table.clone(recipe.tray)
	data.yardSize = recipe.n
	data.yardSeed = board.seed
	data.board = specOf(board)
	return data
end

function Round.open(board: Board, now: number, guided: boolean?): Round
	local recipe = recipeOf(board)
	local startsAt = now + Balance.round.countdown
	return {
		board = board,
		recipe = recipe,
		session = Game.open(Round.newData(board, now)),
		openedAt = now,
		startsAt = startsAt,
		endsAt = startsAt + recipe.length,
		endedAt = nil,
		endedBy = nil,
		bestRate = 0,
		bestAt = nil,
		bestLayout = "",
		climb = {},
		edits = 0,
		refused = 0,
		guided = guided == true,
		hint = nil,
		stallFrom = startsAt,
		hints = 0,
	}
end

function Round.phase(round: Round, now: number): Phase
	if round.endedAt ~= nil or now >= round.endsAt then
		return "over"
	elseif now < round.startsAt then
		return "countdown"
	end
	return "live"
end

function Round.pointsOf(board: Board, rate: number): number
	if not (Guard.isFiniteNumber(board.par) and board.par > 0) or not Guard.isFiniteNumber(rate) then
		return 0
	end
	return math.floor(1000 * rate / board.par + 0.5)
end

function Round.points(round: Round): number
	return Round.pointsOf(round.board, round.bestRate)
end

function Round.lines(board: Board): { bronze: number, silver: number, gold: number, sun: number }
	return { bronze = board.bronze, silver = board.silver, gold = Balance.round.gold, sun = Balance.round.sun }
end

function Round.medalOf(board: Board, points: number): Medal
	local lines = Round.lines(board)
	if points >= lines.sun then
		return "sun"
	elseif points >= lines.gold then
		return "gold"
	elseif points >= lines.silver then
		return "silver"
	elseif points >= lines.bronze then
		return "bronze"
	end
	return "none"
end

-- The pace line: climbs from 0 to the board's Silver line over `paceShare` of the round, then stays there.
-- `length` is the round's length in seconds. The client's HUD calls this with the times of the `round` key.
function Round.pace(board: Board, startsAt: number, length: number, now: number): number
	local span = Balance.round.paceShare * length
	local share = if span > 0 then math.clamp((now - startsAt) / span, 0, 1) else 1
	return math.floor(board.silver * share + 0.5)
end

function Round.paceAt(round: Round, now: number): number
	return Round.pace(round.board, round.startsAt, round.recipe.length, now)
end

-- R2: the hint clearing rule. R0 and R1: nothing.
function Round.afterEdit(_round: Round, _action: any, _now: number) end

-- Plays one action. First match wins: a bad time, a finished round, the countdown, a non-table, an action outside
-- the allow-list, then Game.dispatch. Every refusal counts in `refused`.
function Round.act(round: Round, action: any, now: number): Game.Outcome
	if not Guard.isFiniteNumber(now) then
		return refuse(round, Game.Reason.badRequest)
	end
	if round.endedAt ~= nil or now >= round.endsAt then
		return refuse(round, Round.Reason.over)
	end
	if now < round.startsAt then
		return refuse(round, Round.Reason.notStarted)
	end
	if type(action) ~= "table" then
		return refuse(round, Game.Reason.badRequest)
	end
	local kind = action.type
	if type(kind) ~= "string" or not Round.ALLOWED[kind] or (kind == "place" and action.code == nil) then
		return refuse(round, Round.Reason.locked)
	end
	local outcome = Game.dispatch(round.session, action, now)
	if not outcome.ok then
		round.refused += 1
		return outcome
	end
	round.edits += 1
	local session = round.session
	if session.yardRate > round.bestRate + EPSILON then
		round.bestRate = session.yardRate
		round.bestAt = now - round.startsAt
		round.bestLayout = session.data.layout
		round.stallFrom = now
		table.insert(round.climb, { t = now - round.startsAt, points = Round.points(round) })
	end
	Round.afterEdit(round, action, now)
	return outcome
end

-- Ends the round once; a second call changes nothing.
function Round.finish(round: Round, now: number, by: "time" | "done")
	if round.endedAt ~= nil then
		return
	end
	local at = if Guard.isFiniteNumber(now) then now else round.endsAt
	round.endedAt = math.min(at, round.endsAt)
	round.endedBy = by
end

-- Valid after finish.
function Round.result(round: Round): Result
	local points = Round.points(round)
	return {
		board = round.board.id,
		recipe = round.recipe.id,
		points = points,
		medal = Round.medalOf(round.board, points),
		bestRate = round.bestRate,
		bestAt = round.bestAt,
		bestLayout = round.bestLayout,
		layout = round.session.data.layout,
		edits = round.edits,
		refused = round.refused,
		endedBy = round.endedBy or "time",
		startsAt = round.startsAt,
		endedAt = round.endedAt or round.endsAt,
		guided = round.guided,
	}
end

function Round.view(round: Round): View
	return {
		board = round.board.id,
		recipe = round.recipe.id,
		startsAt = round.startsAt,
		endsAt = round.endsAt,
		best = Round.points(round),
		bestAt = round.bestAt,
		guided = round.guided,
		hint = round.hint,
	}
end

-- The bots ----------------------------------------------------------------------------------------------------------

local function freeTiles(terrain: YardGen.Terrain, n: number, pieces: Layout.Pieces): { { number } }
	local tiles: { { number } } = {}
	for y = 1, n do
		for x = 1, n do
			if pieces[BeamSim.key(x, y)] == nil and YardGen.isFree(terrain, n, x, y) then
				table.insert(tiles, { x, y })
			end
		end
	end
	return tiles
end

-- Every legal round edit, in the fixed order of Round Toy Contract 3.6 step 4: for code "c1", then "m", place it on
-- each empty free tile in key order (mirrors with o = 0, then o = 1); then for each placed piece in key order: flip
-- (mirrors only), pick up, then move to each empty free tile in key order.
function Round.edits(terrain: YardGen.Terrain, n: number, pieces: Layout.Pieces, bag: { [string]: number }): { Edit }
	local list: { Edit } = {}
	local tiles = freeTiles(terrain, n, pieces)
	for _, code in EDIT_CODES do
		if (bag[code] or 0) > 0 then
			for _, tile in tiles do
				if code == "m" then
					table.insert(list, { type = "place", code = code, x = tile[1], y = tile[2], o = 0 })
					table.insert(list, { type = "place", code = code, x = tile[1], y = tile[2], o = 1 })
				else
					table.insert(list, { type = "place", code = code, x = tile[1], y = tile[2] })
				end
			end
		end
	end
	local keys: { number } = {}
	for key in pieces do
		table.insert(keys, key)
	end
	table.sort(keys)
	for _, key in keys do
		local x, y = BeamSim.xy(key)
		if pieces[key].kind == "mirror" then
			table.insert(list, { type = "flip", x = x, y = y })
		end
		table.insert(list, { type = "pickup", x = x, y = y })
		for _, tile in tiles do
			table.insert(list, { type = "move", x = x, y = y, toX = tile[1], toY = tile[2] })
		end
	end
	return list
end

-- The pieces and bag after `edit`, as new tables (the arguments are not changed). Only edits Round.edits lists.
function Round.apply(
	pieces: Layout.Pieces,
	bag: { [string]: number },
	edit: Edit
): (Layout.Pieces, { [string]: number })
	local nextPieces: Layout.Pieces = table.clone(pieces)
	local nextBag = table.clone(bag)
	local key = BeamSim.key(edit.x, edit.y)
	if edit.type == "place" then
		local code = edit.code :: string
		nextPieces[key] = Layout.fromBagCode(code, edit.o) :: Layout.Piece
		local left = (nextBag[code] or 0) - 1
		nextBag[code] = if left > 0 then left else nil
	elseif edit.type == "flip" then
		local piece = nextPieces[key]
		nextPieces[key] = { kind = piece.kind, o = if piece.o == 1 then 0 else 1 }
	elseif edit.type == "pickup" then
		local code = Layout.bagCode(nextPieces[key]) :: string
		nextPieces[key] = nil
		nextBag[code] = (nextBag[code] or 0) + 1
	elseif edit.type == "move" then
		local to = BeamSim.key(edit.toX :: number, edit.toY :: number)
		nextPieces[key], nextPieces[to] = nextPieces[to], nextPieces[key]
	end
	return nextPieces, nextBag
end

-- One step of the bots: the first single edit with the highest rate above best + 1e-9; if there is none and `pairs`
-- is set, the first highest pair (e1 from this state, e2 from the state after e1) above best + 1e-9. Returns the
-- edits (nil if none) and the new rate (best if none). Calls `pause` after every 1,000 traces.
function Round.step(
	terrain: YardGen.Terrain,
	n: number,
	pieces: Layout.Pieces,
	bag: { [string]: number },
	best: number,
	pairs: boolean,
	pause: (() -> ())?
): ({ Edit }?, number)
	local traces = 0
	local function rateOf(candidate: Layout.Pieces): number
		traces += 1
		if pause ~= nil and traces % 1000 == 0 then
			pause()
		end
		return BeamSim.trace(Layout.toGrid(n, terrain, candidate)).rate
	end

	local singles = Round.edits(terrain, n, pieces, bag)
	local top, topEdit = -math.huge, nil :: Edit?
	for _, edit in singles do
		local rate = rateOf((Round.apply(pieces, bag, edit)))
		if rate > top then
			top, topEdit = rate, edit
		end
	end
	if topEdit ~= nil and top > best + EPSILON then
		return { topEdit }, top
	end
	if not pairs then
		return nil, best
	end

	local pairTop, pairFirst, pairSecond = -math.huge, nil :: Edit?, nil :: Edit?
	for _, first in singles do
		local afterPieces, afterBag = Round.apply(pieces, bag, first)
		for _, second in Round.edits(terrain, n, afterPieces, afterBag) do
			local rate = rateOf((Round.apply(afterPieces, afterBag, second)))
			if rate > pairTop then
				pairTop, pairFirst, pairSecond = rate, first, second
			end
		end
	end
	if pairFirst ~= nil and pairSecond ~= nil and pairTop > best + EPSILON then
		return { pairFirst, pairSecond }, pairTop
	end
	return nil, best
end

return Round
