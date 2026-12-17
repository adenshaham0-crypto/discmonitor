--!strict
-- Onboarding: the one thing the first minutes point at, with no words (Yard Toy Contract chunk 5 and U6).
--
-- Pure (it remembers its last answer for the same state, so a repeated poll is cheap; the answer never depends on
-- that). Onboarding.cue looks at the player's session and a little context and returns a Cue, or nil when there is
-- nothing to point at. OnboardingController (client) asks twice a second in home mode, and YardRenderer.setCue draws
-- the answer as `Client/Ghost`: a see-through ghost piece with a pulsing ring, or the ring alone.
--
-- Polish pass 1 (D57, build/polish/spec.md 4.2, and the lead's decision after the review) builds rule 1 of the
-- contract, with recovery cues so that the first minute can never dead-end at Glow 0. While no crystal has ever been
-- lit (lifetime Glow is still 0 and no crystal is lit now), the cue is the FIRST of:
--   1. ghostMirror on the ghost tile (Balance.firstMinute.ghost), if that tile is free and empty, the player has a
--      mirror to place there, and a tap there would light a crystal. "A tap" is what BuildController.tapTile sends for
--      the mirror tool on an empty tile: Game.bestOrientation, then a place from the bag if the bag holds a mirror,
--      otherwise a buy and place. The cue's `o` is that orientation (1, "\", on the starter yard).
--   2. ghostMirror on another free, empty tile where such a tap would light a crystal: the one nearest the ghost tile
--      (Manhattan distance), ties broken by tile key (BeamSim.key), so the choice is always the same.
--   3. flipPiece on a placed mirror whose flip (a tap on it: Game.flip) would light a crystal; ring only.
--   4. holdPiece on a placed mirror whose pick-up (a hold, then Pick up: Game.pickUp, back to the bag) would light a
--      crystal outright or make rule 1 or 2 true; ring only, and OnboardingController adds HoldRing's hold hint.
--      Further (an addition to the lead's list that only ever replaces its nil): when no single pick-up does it,
--      holdPiece on the first mirror whose pick-up leaves a state where these rules, with one pick-up fewer, still find
--      a way; at most MAX_PICKUPS pick-ups in all. Two mirrors in the way (a first tap on (1,3), then one on (2,3))
--      would otherwise dead-end again; a player with no Glow owns at most Balance.mirror.free mirrors, and with every
--      one picked up rule 1 holds on the starter yard, so from any such state the cue lights a crystal within
--      MAX_PICKUPS + 1 follows.
--   5. nil.
-- With no crystal on the yard at all (the player picked the starter crystal up), no mirror action can light one, so
-- the cue is nil at once, without the search. In rules 3 and 4 the mirrors are tried nearest the ghost tile first,
-- ties by tile key. Only mirrors the player placed count there: a crystal, rocks, geodes and the Sunseed (the beam's
-- entry) are never flipped or picked up by a cue. Every candidate action runs through Game.dispatch, as
-- SessionController.act runs the real one, on a copy of the session (the caller's session is never changed), and
-- "lights a crystal" means a crystal's tile key is in the copy's result.pay afterwards. So a cue promises exactly what
-- the action it shows will do. The other rules of the contract (star, crossing, pattern, affordable button) wait for
-- chunk 5. The Cue and Context shapes are the contract's.

local Balance = require("../Config/Balance")
local TableUtil = require("../Util/TableUtil")
local BeamSim = require("./BeamSim")
local Game = require("./Game")
local Layout = require("./Layout")
local YardGen = require("./YardGen")

local Onboarding = {}

-- The most pick-ups a cue may lead through before the action that lights a crystal (rule 4): every mirror a player
-- can own before the first Glow.
local MAX_PICKUPS = Balance.mirror.free

export type Cue = {
	id: string,
	where: "tile" | "tray" | "bar",
	x: number?,
	y: number?,
	kind: string?,
	o: number?,
	fromX: number?,
	fromY: number?,
	button: string?,
}

-- t: seconds since the player first saw the yard. idle: seconds since the player's last input.
export type Context = { t: number, idle: number, glow: number, lifetimeGlow: number, star: any? }

-- The id of the ghost mirror cue (rules 1 and 2): place a mirror here.
Onboarding.GHOST_MIRROR = "ghostMirror"
-- The id of the flip cue (rule 3): tap this mirror to turn it.
Onboarding.FLIP_PIECE = "flipPiece"
-- The id of the hold cue (rule 4): hold this mirror, then Pick up.
Onboarding.HOLD_PIECE = "holdPiece"

-- True when some crystal is lit now (a crystal's tile key is in result.pay; a lit geode does not count).
local function crystalLit(session: Game.Session): boolean
	for key in session.result.pay do
		local piece = session.pieces[key]
		if piece ~= nil and piece.kind == "crystal" then
			return true
		end
	end
	return false
end

-- True when a crystal stands on the yard, lit or not.
local function crystalPlaced(session: Game.Session): boolean
	for _, piece in session.pieces do
		if piece.kind == "crystal" then
			return true
		end
	end
	return false
end

-- A copy of `session` that Game's actions may change freely: its own data, pieces and result; the terrain, which no
-- action changes, is shared.
local function copy(session: Game.Session): Game.Session
	return {
		data = TableUtil.deepCopy(session.data),
		terrain = session.terrain,
		pieces = table.clone(session.pieces),
		result = session.result,
		yardRate = session.yardRate,
		baseRate = session.baseRate,
	}
end

-- The bag code BuildController places for the mirror tool: the first mirror code in the bag (there is one, "m"), or
-- nil when the bag holds no mirror.
local function mirrorCode(session: Game.Session): string?
	local best: string? = nil
	for code, count in session.data.bag do
		local piece = Layout.fromBagCode(code)
		if piece ~= nil and piece.kind == "mirror" and count > 0 and (best == nil or code < best) then
			best = code
		end
	end
	return best
end

-- What a tap with the mirror tool on the empty tile (x, y) does, as BuildController.tapTile sends it in home mode:
-- the session after it (a copy) and the orientation it used, or nil when the tap would place nothing (the tile is
-- taken or not free, or the player has no mirror in the bag and cannot buy one).
local function tapEmpty(session: Game.Session, x: number, y: number): (Game.Session?, number)
	if session.pieces[BeamSim.key(x, y)] ~= nil or not YardGen.isFree(session.terrain, session.data.yardSize, x, y) then
		return nil, 0
	end
	local o = Game.bestOrientation(session, "mirror", x, y)
	local code = mirrorCode(session)
	local action = if code ~= nil
		then { type = "place", code = code, x = x, y = y, o = o }
		else { type = "place", kind = "mirror", x = x, y = y, o = o }
	local after = copy(session)
	if not Game.dispatch(after, action, after.data.settledAt).ok then
		return nil, o
	end
	return after, o
end

-- Tiles (x, y) in the order the cue tries them: nearest the ghost tile first (Manhattan distance), then by tile key.
local function nearestFirst(tiles: { number }, ghostX: number, ghostY: number): { number }
	local function distance(key: number): number
		local x, y = BeamSim.xy(key)
		return math.abs(x - ghostX) + math.abs(y - ghostY)
	end
	table.sort(tiles, function(a: number, b: number): boolean
		local da, db = distance(a), distance(b)
		if da ~= db then
			return da < db
		end
		return a < b
	end)
	return tiles
end

local function ghostCue(x: number, y: number, o: number): Cue
	return { id = Onboarding.GHOST_MIRROR, where = "tile", x = x, y = y, kind = "mirror", o = o }
end

-- Rules 1 and 2: the ghost mirror on the ghost tile if a tap there lights a crystal, otherwise on the nearest other
-- free, empty tile where one does; nil when no single tap lights one.
local function placementCue(session: Game.Session): Cue?
	local ghost = Balance.firstMinute.ghost
	local gx, gy = ghost.x, ghost.y
	local after, o = tapEmpty(session, gx, gy)
	if after ~= nil and crystalLit(after) then
		return ghostCue(gx, gy, o)
	end
	local size = session.data.yardSize
	local tiles: { number } = {}
	for y = 1, size do
		for x = 1, size do
			local key = BeamSim.key(x, y)
			if
				not (x == gx and y == gy)
				and session.pieces[key] == nil
				and YardGen.isFree(session.terrain, size, x, y)
			then
				table.insert(tiles, key)
			end
		end
	end
	for _, key in nearestFirst(tiles, gx, gy) do
		local x, y = BeamSim.xy(key)
		local placed, orientation = tapEmpty(session, x, y)
		if placed ~= nil and crystalLit(placed) then
			return ghostCue(x, y, orientation)
		end
	end
	return nil
end

-- The player's placed mirrors, nearest the ghost tile first.
local function mirrors(session: Game.Session): { number }
	local found: { number } = {}
	for key, piece in session.pieces do
		if piece.kind == "mirror" then
			table.insert(found, key)
		end
	end
	local ghost = Balance.firstMinute.ghost
	return nearestFirst(found, ghost.x, ghost.y)
end

-- The session after `action` on a copy, or nil when Game refuses it.
local function tried(session: Game.Session, action: { [string]: any }): Game.Session?
	local after = copy(session)
	if not Game.dispatch(after, action, after.data.settledAt).ok then
		return nil
	end
	return after
end

-- What one Onboarding.cue call has already worked out, by layout: one call only starts from one session, and a
-- pick-up only moves a mirror to the bag, so within a call the layout says the whole state. `leads` is by layout and
-- pickups; `placement` holds placementCue's answer, boxed so that a nil answer is kept too.
type Memo = { leads: { [string]: boolean }, placement: { [string]: { cue: Cue? } } }

-- placementCue, worked out once per layout in a call (rule 4 asks it of each pick-up, and rule 4 further again).
local function placementOf(session: Game.Session, memo: Memo): Cue?
	local layout = session.data.layout
	local known = memo.placement[layout]
	if known == nil then
		known = { cue = placementCue(session) }
		memo.placement[layout] = known
	end
	return known.cue
end

local recovery: (session: Game.Session, pickups: number, memo: Memo) -> Cue?

-- True when the unlit `session` has a cue that uses at most `pickups` more pick-ups.
local function leads(session: Game.Session, pickups: number, memo: Memo): boolean
	local key = `{session.data.layout}|{pickups}`
	local known = memo.leads[key]
	if known == nil then
		known = recovery(session, pickups, memo) ~= nil
		memo.leads[key] = known
	end
	return known
end

-- Rules 1 to 4 on a session with no crystal lit, and rule 4 further: when no single pick-up does it, a pick-up after
-- which these rules still find a way, with at most `pickups` pick-ups in all before the action that lights a crystal.
function recovery(session: Game.Session, pickups: number, memo: Memo): Cue?
	-- Rules 1 and 2.
	local placement = placementOf(session, memo)
	if placement ~= nil then
		return placement
	end
	local placed = mirrors(session)
	-- Rule 3: a flip.
	for _, key in placed do
		local x, y = BeamSim.xy(key)
		local after = tried(session, { type = "flip", x = x, y = y })
		if after ~= nil and crystalLit(after) then
			return { id = Onboarding.FLIP_PIECE, where = "tile", x = x, y = y }
		end
	end
	if pickups < 1 then
		return nil
	end
	-- Rule 4: a hold and Pick up.
	local picked: { [number]: Game.Session } = {}
	for _, key in placed do
		local x, y = BeamSim.xy(key)
		local after = tried(session, { type = "pickup", x = x, y = y })
		if after ~= nil then
			picked[key] = after
			if crystalLit(after) or placementOf(after, memo) ~= nil then
				return { id = Onboarding.HOLD_PIECE, where = "tile", x = x, y = y }
			end
		end
	end
	-- Rule 4, further: two or three mirrors in the way (two mirrors on the beam's row before (3,3), say) need a pick-up
	-- each; the first of them, in the same order, is cued, and the next cue takes it from there.
	if pickups < 2 then
		return nil
	end
	for _, key in placed do
		local after = picked[key]
		if after ~= nil and leads(after, pickups - 1, memo) then
			local x, y = BeamSim.xy(key)
			return { id = Onboarding.HOLD_PIECE, where = "tile", x = x, y = y }
		end
	end
	return nil
end

-- The last answer of the rules, for the state it was worked out for (the terrain table, and the yard size, layout,
-- bag and Glow, which are all the rules read). OnboardingController asks twice a second and the state rarely changes,
-- so a repeat costs one string; the answer is the same either way (a copy is returned).
local lastTerrain: YardGen.Terrain? = nil
local lastKey = ""
local lastCue: Cue? = nil

local function stateKey(session: Game.Session): string
	local data = session.data
	local bag: { string } = {}
	for code, count in data.bag do
		table.insert(bag, `{code}={count}`)
	end
	table.sort(bag)
	return `{data.yardSize}|{data.layout}|{data.glow}|{table.concat(bag, ",")}`
end

-- The one cue to show now, or nil (the rules are in the header).
function Onboarding.cue(session: Game.Session, context: Context): Cue?
	local lifetime = context.lifetimeGlow
	if type(lifetime) ~= "number" or not (lifetime <= 0) then
		return nil
	end
	if crystalLit(session) then
		return nil
	end
	-- No crystal on the yard (the player picked it up): no mirror tap, flip or pick-up can light one, so the rules
	-- could only answer nil; skip their search.
	if not crystalPlaced(session) then
		return nil
	end
	local key = stateKey(session)
	if not (rawequal(session.terrain, lastTerrain) and key == lastKey) then
		lastTerrain, lastKey, lastCue =
			session.terrain, key, recovery(session, MAX_PICKUPS, { leads = {}, placement = {} })
	end
	local cue = lastCue
	return if cue ~= nil then table.clone(cue) else nil
end

return Onboarding
