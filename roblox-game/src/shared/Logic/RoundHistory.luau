--!strict
-- RoundHistory: the round history a player keeps over all visits (D59, build/pass2/spec.md 3.2.1). Pure: no Roblox
-- API, no clock and no randomness, so its rules have a Lune spec (tests/specs/RoundHistory.spec.luau).
--
-- The saved profile holds it as `profile.rounds`, and the slot as `slot.history`: in the live game they are the same
-- table, so nothing is copied back. Its fields:
--   poolVersion  BoardPool.VERSION when it was last repaired. A rebuilt pool may give an old id to another board, so
--                repair clears `played` and `best` when it differs
--   n            rounds finished (recorded), over all visits
--   started      rounds begun, over all visits (n <= started)
--   medals       how many finished rounds ended with each medal, "none" included
--   played       per recipe, the board ids begun, least recently begun first, each id at most once (Deal rule 4)
--   best         [tostring(boardId)] = the best points on that board, a whole number >= 0
--   day          the UTC day number that paidToday counts (RoundPay)
--   paidToday    rounds paid in full on `day` (RoundPay)
-- Every table in it is a pure array or has only string keys, so it stores in a DataStore unchanged; that is why
-- `best` is keyed by tostring(id).
--
-- Who writes it: RoundService calls `saw` when a round begins and `record` when it finishes (in the one
-- non-yielding block with RoundPay, 3.2.4); ProfileSchema.repair runs `repair` on every load. Deal reads it.
-- It requires BoardPool only, so Deal's closure stays { Deal, BoardPool, Balance, Rng, RoundHistory }, and Round
-- never reaches it (RoundPurity.spec).

local BoardPool = require("../Config/BoardPool")

local RoundHistory = {}

export type Medal = "none" | "bronze" | "silver" | "gold" | "sun"
export type History = {
	poolVersion: number,
	n: number,
	started: number,
	medals: { none: number, bronze: number, silver: number, gold: number, sun: number },
	played: { [string]: { number } },
	best: { [string]: number },
	day: number,
	paidToday: number,
}

local MEDALS: { Medal } = { "none", "bronze", "silver", "gold", "sun" }

-- Every recipe of the board pool, in name order: the keys of `played`.
local RECIPES: { string } = {}
for _, board in BoardPool.boards do
	if not table.find(RECIPES, board.recipe) then
		table.insert(RECIPES, board.recipe)
	end
end
table.sort(RECIPES)

local function isFinite(value: any): boolean
	return type(value) == "number" and value == value and value ~= math.huge and value ~= -math.huge
end

local function isInteger(value: any): boolean
	return isFinite(value) and math.floor(value) == value
end

-- A count: a whole number >= 0. Anything that is not a finite number is 0.
local function count(value: any): number
	if not isFinite(value) then
		return 0
	end
	return math.max(0, math.floor(value))
end

-- The board id a `best` key names, or nil. The key is tostring(id) exactly ("1001"), or the id itself, and the id
-- is a board of the pool.
local function bestId(key: any): number?
	local id: any = nil
	if type(key) == "string" then
		local parsed = tonumber(key)
		if parsed ~= nil and tostring(parsed) == key then
			id = parsed
		end
	elseif type(key) == "number" then
		id = key
	end
	if isInteger(id) and BoardPool.byId(id) ~= nil then
		return id
	end
	return nil
end

-- `list` as a clean `played` list of `recipe`: the whole numbers at positions 1, 2, ... in position order (a sparse
-- array keeps its order), only ids of boards of that recipe, each once. A duplicate keeps its last place, the most
-- recent one, as `saw` would have left it.
local function repairList(list: any, recipe: string): { number }
	local out: { number } = {}
	if type(list) ~= "table" then
		return out
	end
	local positions: { number } = {}
	for key in list :: { [any]: any } do
		if isInteger(key) and key >= 1 then
			table.insert(positions, key)
		end
	end
	table.sort(positions)
	for _, position in positions do
		local id = list[position]
		if isInteger(id) then
			local board = BoardPool.byId(id)
			if board ~= nil and board.recipe == recipe then
				local at = table.find(out, id)
				if at ~= nil then
					table.remove(out, at)
				end
				table.insert(out, id)
			end
		end
	end
	return out
end

-- An empty history: no round begun or finished, an empty `played` list for every recipe of the pool.
function RoundHistory.new(): History
	local played: { [string]: { number } } = {}
	for _, recipe in RECIPES do
		played[recipe] = {}
	end
	return {
		poolVersion = BoardPool.VERSION,
		n = 0,
		started = 0,
		medals = { none = 0, bronze = 0, silver = 0, gold = 0, sun = 0 },
		played = played,
		best = {},
		day = 0,
		paidToday = 0,
	}
end

local function repairInPlace(h: any): History
	if h.poolVersion ~= BoardPool.VERSION then
		-- The pool was rebuilt: an old id may now name another board. The counts stay.
		h.played = {}
		h.best = {}
	end
	h.poolVersion = BoardPool.VERSION

	h.n = count(h.n)
	h.started = math.max(count(h.started), h.n)
	h.day = count(h.day)
	h.paidToday = count(h.paidToday)

	local oldMedals = if type(h.medals) == "table" then h.medals else {}
	local medals: { [string]: number } = {}
	for _, medal in MEDALS do
		medals[medal] = count(oldMedals[medal])
	end
	h.medals = medals

	local oldPlayed = if type(h.played) == "table" then h.played else {}
	local played: { [string]: { number } } = {}
	for _, recipe in RECIPES do
		played[recipe] = repairList(oldPlayed[recipe], recipe)
	end
	h.played = played

	local oldBest = if type(h.best) == "table" then h.best else {}
	local best: { [string]: number } = {}
	for key, value in oldBest :: { [any]: any } do
		local id = bestId(key)
		if id ~= nil and isFinite(value) then
			local name = tostring(id)
			local points = count(value)
			local seen = best[name]
			best[name] = if seen == nil then points else math.max(seen, points)
		end
	end
	h.best = best
	return h :: History
end

-- `value` as a History. A table is repaired in place and returned (a frozen one is repaired as a copy); anything else
-- gives new(). Never throws. Drops ids unknown to BoardPool.byId, duplicates and non-integers; played[recipe] keeps
-- only ids of that recipe, and `played` only the pool's recipes; counts become whole numbers >= 0; started is at
-- least n. When poolVersion is not BoardPool.VERSION it first clears `played` and `best` (n, started, medals, day and
-- paidToday stay), then sets poolVersion. A second repair changes nothing.
function RoundHistory.repair(value: any): History
	if type(value) ~= "table" then
		return RoundHistory.new()
	end
	local target = if table.isfrozen(value) then table.clone(value) else value
	local ok, repaired = pcall(repairInPlace, target)
	if ok then
		return repaired
	end
	return RoundHistory.new()
end

-- At a round's begin: one more round started, and the board moves to the end of played[recipe] (added if new).
function RoundHistory.saw(h: History, board: number, recipe: string)
	h.started += 1
	local list = h.played[recipe]
	if list == nil then
		list = {}
		h.played[recipe] = list
	end
	local at = table.find(list, board)
	if at ~= nil then
		table.remove(list, at)
	end
	table.insert(list, board)
end

-- At a round's finish: one more round finished, its medal counted, and the board's best raised to `points` (a whole
-- number >= 0) when higher.
function RoundHistory.record(h: History, board: number, points: number, medal: Medal)
	h.n += 1
	local medals = h.medals :: any
	medals[medal] = (medals[medal] or 0) + 1
	local key = tostring(board)
	local score = count(points)
	local seen = h.best[key]
	h.best[key] = if seen == nil then score else math.max(seen, score)
end

-- Rounds that won a medal: bronze + silver + gold + sun.
function RoundHistory.medalCount(h: History): number
	local medals = h.medals
	return medals.bronze + medals.silver + medals.gold + medals.sun
end

-- The highest best on any board, 0 when no round has been recorded (RoundPay's first-round floor).
function RoundHistory.bestEver(h: History): number
	local most = 0
	for _, points in h.best do
		if points > most then
			most = points
		end
	end
	return most
end

-- The `history` state key: how many rounds were finished and how many won a medal. No board ids.
function RoundHistory.view(h: History): { n: number, medals: number }
	return { n = h.n, medals = RoundHistory.medalCount(h) }
end

return RoundHistory
