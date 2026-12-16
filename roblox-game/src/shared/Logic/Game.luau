--!strict
-- Game: one player's run, and every action that can change it.
--
-- `Data` is what gets saved. A `Session` is the same data opened for play: terrain generated,
-- layout decoded, beam traced. The server owns the authoritative Session for each player; the
-- client opens its own copy from replicated Data to draw the yard and to preview an edit before
-- sending it. Every function here is pure: time comes in as an argument and nothing yields.
--
-- Actions never throw on bad input. They return { ok = false, reason = ... } and leave the
-- session untouched, so anything a client sends can be passed straight to Game.dispatch.

local Balance = require("../Config/Balance")
local Guard = require("../Util/Guard")
local Rng = require("../Util/Rng")
local Accrual = require("./Accrual")
local BeamSim = require("./BeamSim")
local Costs = require("./Costs")
local Layout = require("./Layout")
local YardGen = require("./YardGen")

local Game = {}

export type Data = {
	glow: number,
	runGlow: number, -- earned since the last Sunrise
	lifetimeGlow: number,
	rays: number,
	sunrises: number,
	playerSeed: number, -- fixes which yards this player is offered
	yardSeed: number, -- 0 is the fixed starter yard
	yardSize: number,
	layout: string, -- placed pieces, as Layout text
	bag: { [string]: number }, -- owned pieces that are not placed, by bag code
	atlas: { [string]: number }, -- species id (as text) -> seconds its geode has been lit
	settledAt: number, -- unix time income was last added
	bestRate: number,
	longestBeam: number,
	starsCaught: number,
	starStreak: number,
	-- A round's board (Round Toy Contract 3.3). Set only by Round.newData; never saved. When present, the terrain is
	-- the board's, not the yard seed's.
	board: YardGen.BoardSpec?,
}

export type Session = {
	data: Data,
	terrain: YardGen.Terrain,
	pieces: Layout.Pieces,
	result: BeamSim.Result,
	yardRate: number, -- the beam alone
	baseRate: number, -- yard rate x permanent multipliers
}

export type Outcome = { ok: boolean, reason: string?, cost: number? }
export type Offer = { seed: number, entry: BeamSim.Entry, species: { number }, trait: string }
export type Away = { seconds: number, gain: number, full: boolean }

-- Reasons an action can be refused. The client maps these to messages.
Game.Reason = {
	badRequest = "bad_request",
	locked = "locked",
	cap = "cap",
	cantAfford = "cant_afford",
	noneInBag = "none_in_bag",
	badTile = "bad_tile",
	occupied = "occupied",
	empty = "empty",
	notFlippable = "not_flippable",
	notCrystal = "not_crystal",
	maxTier = "max_tier",
	maxSize = "max_size",
	notReady = "not_ready",
}

-- A gap between two online settles longer than this means the caller forgot to settle, or the
-- player was away and collectAway was skipped. Either way it is not paid as online time.
Game.MAX_ONLINE_GAP = 300
local MAX_BAG_COUNT = 64

local KIND_SET: { [string]: boolean } = { crystal = true, mirror = true, prism = true, lens = true, tunnel = true }

local function refuse(reason: string): Outcome
	return { ok = false, reason = reason }
end

local function clean(value: any): number
	return if Guard.isFiniteNumber(value) and value > 0 then value else 0
end

function Game.newData(playerSeed: number, now: number): Data
	return {
		glow = 0,
		runGlow = 0,
		lifetimeGlow = 0,
		rays = 0,
		sunrises = 0,
		playerSeed = playerSeed,
		yardSeed = 0,
		yardSize = Balance.START_YARD,
		-- One dull crystal off the beam; the first mirror the player places lights it.
		layout = "c1@3,5",
		bag = { m = Balance.mirror.free },
		atlas = {},
		settledAt = now,
		bestRate = 0,
		longestBeam = 0,
		starsCaught = 0,
		starStreak = 0,
	}
end

local function terrainOf(data: Data): YardGen.Terrain
	if data.board ~= nil then
		return YardGen.board(data.board)
	end
	return if data.yardSeed == 0 then YardGen.starter() else YardGen.generate(data.yardSeed)
end

-- Completed Atlas pages: a page counts once every species on it has been recorded.
function Game.atlasPages(data: Data): number
	local atlas = Balance.atlas
	local pages = 0
	for first = 1, atlas.species, atlas.perPage do
		local complete = true
		for species = first, first + atlas.perPage - 1 do
			if (data.atlas[tostring(species)] or 0) < atlas.seconds then
				complete = false
				break
			end
		end
		if complete then
			pages += 1
		end
	end
	return pages
end

local function rerate(session: Session)
	local data = session.data
	session.baseRate = session.yardRate * Accrual.permanent(data.rays, Game.atlasPages(data))
	if session.baseRate > data.bestRate then
		data.bestRate = session.baseRate
	end
end

-- Call after any change to pieces, yard size or terrain: re-encodes, re-traces and re-rates.
local function refresh(session: Session)
	local data = session.data
	data.layout = Layout.encode(session.pieces)
	local result = BeamSim.trace(Layout.toGrid(data.yardSize, session.terrain, session.pieces))
	session.result = result
	session.yardRate = result.rate
	if result.reach > data.longestBeam then
		data.longestBeam = result.reach
	end
	rerate(session)
end

local function addToBag(data: Data, code: string, count: number)
	data.bag[code] = math.min(MAX_BAG_COUNT, (data.bag[code] or 0) + count)
end

local function takeFromBag(data: Data, code: string)
	local left = (data.bag[code] or 0) - 1
	data.bag[code] = if left > 0 then left else nil
end

-- Opens saved data for play. Repairs anything that is not a legal state (a corrupt layout, a
-- piece on a rock, junk in the bag) rather than failing, and never loses a legally owned piece.
function Game.open(data: Data): Session
	data.glow = clean(data.glow)
	data.runGlow = clean(data.runGlow)
	data.lifetimeGlow = clean(data.lifetimeGlow)
	data.bestRate = clean(data.bestRate)
	data.rays = math.floor(clean(data.rays))
	data.sunrises = math.floor(clean(data.sunrises))
	data.longestBeam = math.floor(clean(data.longestBeam))
	data.starsCaught = math.floor(clean(data.starsCaught))
	data.starStreak = math.floor(clean(data.starStreak))
	data.settledAt = clean(data.settledAt)
	data.playerSeed = math.floor(clean(data.playerSeed))
	data.yardSeed = math.floor(clean(data.yardSeed))
	data.board = YardGen.boardSpec(data.board)
	if data.board ~= nil then
		data.yardSeed = data.board.seed
	end
	if not Guard.isInteger(data.yardSize, Balance.START_YARD, Balance.MAX_YARD) then
		data.yardSize = Balance.START_YARD
	end

	local bag: { [string]: number } = {}
	if type(data.bag) == "table" then
		for code, count in data.bag :: { [any]: any } do
			if Layout.fromBagCode(code) ~= nil and Guard.isInteger(count, 1) then
				bag[code] = math.min(MAX_BAG_COUNT, count)
			end
		end
	end
	data.bag = bag

	local atlas: { [string]: number } = {}
	if type(data.atlas) == "table" then
		for id, seconds in data.atlas :: { [any]: any } do
			local species = tonumber(id)
			if
				type(id) == "string"
				and species ~= nil
				and Guard.isInteger(species, 1, Balance.atlas.species)
				and Guard.isFiniteNumber(seconds)
				and seconds > 0
			then
				atlas[id] = math.min(seconds, Balance.atlas.seconds)
			end
		end
	end
	data.atlas = atlas

	local terrain = terrainOf(data)
	local decoded = Layout.decode(data.layout)
	local pieces: Layout.Pieces = {}
	if decoded ~= nil then
		for key, piece in decoded do
			local x, y = BeamSim.xy(key)
			if YardGen.isFree(terrain, data.yardSize, x, y) then
				pieces[key] = piece
			else
				-- Not a legal tile (it should never happen): hand the piece back instead of deleting it.
				local code = Layout.bagCode(piece)
				if code ~= nil then
					addToBag(data, code, 1)
				end
			end
		end
	end

	local session: Session = {
		data = data,
		terrain = terrain,
		pieces = pieces,
		result = BeamSim.trace({ n = data.yardSize, entry = terrain.entry, cells = {} }),
		yardRate = 0,
		baseRate = 0,
	}
	refresh(session)
	return session
end

local function bagCount(data: Data, kind: string): number
	local total = 0
	for code, count in data.bag do
		local piece = Layout.fromBagCode(code)
		if piece ~= nil and piece.kind == kind then
			total += count
		end
	end
	return total
end

-- How many of a kind the player owns, placed or in the bag. Tunnels are counted in pairs.
function Game.owned(session: Session, kind: string): number
	local total = Layout.count(session.pieces, kind) + bagCount(session.data, kind)
	return if kind == "tunnel" then math.ceil(total / 2) else total
end

-- Price of the next piece of a kind, or nil if there is no such kind.
function Game.price(session: Session, kind: string): number?
	return Costs.piece(kind, Game.owned(session, kind))
end

-- Price of raising the crystal on (x, y) one tier: what Game.upgrade would charge now. nil when the tile holds no
-- crystal, the crystal is at the top tier, or (x, y) is not a tile. Changes nothing. The selected-piece bar shows
-- it next to Upgrade (Yard Toy Contract, chunk 3).
function Game.upgradePrice(session: Session, x: any, y: any): number?
	if not (Guard.isInteger(x, 1, Balance.MAX_YARD) and Guard.isInteger(y, 1, Balance.MAX_YARD)) then
		return nil
	end
	local piece = session.pieces[BeamSim.key(x, y)]
	if piece == nil or piece.kind ~= "crystal" then
		return nil
	end
	local tier = piece.tier or 1
	if tier >= Balance.MAX_TIER then
		return nil
	end
	return Costs.upgrade(tier)
end

local function credit(data: Data, amount: number)
	data.glow += amount
	data.runGlow += amount
	data.lifetimeGlow += amount
end

-- Adds the income earned since the last settle while the player is in the game. Returns the Glow
-- gained and the species whose Atlas entry was completed by this stretch of time.
function Game.settle(session: Session, now: number, live: Accrual.Live?): (number, { number })
	local data = session.data
	local completed: { number } = {}
	local elapsed = now - data.settledAt
	if not (elapsed > 0) then
		if data.settledAt > now + 3600 then
			-- A timestamp from the future (a bad clock or bad data) must not freeze income.
			data.settledAt = now
		end
		return 0, completed
	end
	elapsed = math.min(elapsed, Game.MAX_ONLINE_GAP)
	data.settledAt = now

	local gain = session.baseRate * Accrual.live(live) * elapsed
	credit(data, gain)

	local need = Balance.atlas.seconds
	for _, geode in session.terrain.geodes do
		if session.result.pay[geode.key] ~= nil then
			local id = tostring(geode.species)
			local before = data.atlas[id] or 0
			if before < need then
				local after = math.min(need, before + elapsed)
				data.atlas[id] = after
				if after >= need then
					table.insert(completed, geode.species)
				end
			end
		end
	end
	if #completed > 0 then
		rerate(session)
	end
	return gain, completed
end

-- Adds what the yard earned while the player was away (the Lantern). Call once when a saved
-- profile is opened, before the first settle.
function Game.collectAway(session: Session, now: number, live: Accrual.Live?, longLantern: boolean?): Away
	local data = session.data
	local elapsed = now - data.settledAt
	local seconds = Accrual.awaySeconds(elapsed, longLantern)
	local gain = session.baseRate * Accrual.awayLive(live) * seconds
	credit(data, gain)
	data.settledAt = now
	return { seconds = seconds, gain = gain, full = elapsed > seconds }
end

-- Glow from outside the beam (stars, gifts, Time Skips). Counts toward the run.
function Game.grant(session: Session, amount: number)
	if Guard.isFiniteNumber(amount) and amount > 0 then
		credit(session.data, amount)
	end
end

-- `seconds` of income at the base rate, plus the multipliers the player owns.
function Game.grantSeconds(session: Session, seconds: number, live: Accrual.Live?): number
	local amount = session.baseRate * Accrual.awayLive(live) * math.max(0, seconds)
	Game.grant(session, amount)
	return amount
end

function Game.catchStar(session: Session, charged: boolean): number
	local data = session.data
	local reward = Accrual.starReward(session.baseRate, charged, data.starStreak, data.starsCaught == 0)
	credit(data, reward)
	data.starsCaught += 1
	data.starStreak += 1
	return reward
end

function Game.missStar(session: Session)
	session.data.starStreak = 0
end

-- Actions ---------------------------------------------------------------------------------------

local function tileKey(x: any, y: any): number?
	if Guard.isInteger(x, 1, Balance.MAX_YARD) and Guard.isInteger(y, 1, Balance.MAX_YARD) then
		return BeamSim.key(x, y)
	end
	return nil
end

-- The orientation, 0 or 1, that gives the higher yard rate if a piece of `kind` were placed on (x, y) now.
-- 0 on a tie, and 0 for anything that cannot be placed there (a kind with no orientation, a tile outside the
-- yard, on a rock or geode, or already taken, junk). Changes nothing: the trace runs on a copy of the pieces.
-- The client gives a new mirror or prism this orientation when a tap places it (Yard Toy Contract 4.5).
function Game.bestOrientation(session: Session, kind: string, x: number, y: number): number
	if kind ~= "mirror" and kind ~= "prism" then
		return 0
	end
	local key = tileKey(x, y)
	local data = session.data
	if key == nil or session.pieces[key] ~= nil or not YardGen.isFree(session.terrain, data.yardSize, x, y) then
		return 0
	end
	local best, bestRate = 0, -math.huge
	for o = 0, 1 do
		local pieces: Layout.Pieces = table.clone(session.pieces)
		pieces[key] = { kind = kind, o = o }
		local rate = BeamSim.trace(Layout.toGrid(data.yardSize, session.terrain, pieces)).rate
		if rate > bestRate then
			best, bestRate = o, rate
		end
	end
	return best
end

-- Buys one piece into the bag (a tunnel comes as a pair).
function Game.buy(session: Session, kind: any): Outcome
	if type(kind) ~= "string" or not KIND_SET[kind] then
		return refuse(Game.Reason.badRequest)
	end
	local data = session.data
	if not Costs.unlocked(kind, data.yardSize, data.sunrises) then
		return refuse(Game.Reason.locked)
	end
	local owned = Game.owned(session, kind)
	if owned >= Costs.cap(kind, data.yardSize) then
		return refuse(Game.Reason.cap)
	end
	local cost = Costs.piece(kind, owned) :: number
	if data.glow < cost then
		return refuse(Game.Reason.cantAfford)
	end
	data.glow -= cost
	if kind == "tunnel" then
		addToBag(data, "t" .. tostring(owned + 1), 2)
	elseif kind == "crystal" then
		addToBag(data, "c1", 1)
	else
		addToBag(data, string.sub(kind, 1, 1), 1)
	end
	return { ok = true, cost = cost }
end

-- Moves a piece from the bag onto an empty tile.
function Game.place(session: Session, code: any, x: any, y: any, o: any): Outcome
	local key = tileKey(x, y)
	local piece = Layout.fromBagCode(code, if o == 1 then 1 else 0)
	if key == nil or piece == nil then
		return refuse(Game.Reason.badRequest)
	end
	local data = session.data
	if (data.bag[code] or 0) < 1 then
		return refuse(Game.Reason.noneInBag)
	end
	if not YardGen.isFree(session.terrain, data.yardSize, x, y) then
		return refuse(Game.Reason.badTile)
	end
	if session.pieces[key] ~= nil then
		return refuse(Game.Reason.occupied)
	end
	takeFromBag(data, code)
	session.pieces[key] = piece
	refresh(session)
	return { ok = true }
end

-- Buys a piece and places it in one step. Nothing is charged unless the tile can take it.
function Game.buyAndPlace(session: Session, kind: any, x: any, y: any, o: any): Outcome
	local key = tileKey(x, y)
	if key == nil or type(kind) ~= "string" or not KIND_SET[kind] then
		return refuse(Game.Reason.badRequest)
	end
	if not YardGen.isFree(session.terrain, session.data.yardSize, x, y) then
		return refuse(Game.Reason.badTile)
	end
	if session.pieces[key] ~= nil then
		return refuse(Game.Reason.occupied)
	end
	local pairsBefore = Game.owned(session, kind)
	local bought = Game.buy(session, kind)
	if not bought.ok then
		return bought
	end
	local code = if kind == "tunnel"
		then "t" .. tostring(pairsBefore + 1)
		elseif kind == "crystal" then "c1"
		else string.sub(kind, 1, 1)
	local placed = Game.place(session, code, x, y, o)
	return if placed.ok then bought else placed
end

-- Moves a placed piece to another tile, swapping if that tile holds a piece too.
function Game.move(session: Session, fromX: any, fromY: any, toX: any, toY: any): Outcome
	local from, to = tileKey(fromX, fromY), tileKey(toX, toY)
	if from == nil or to == nil then
		return refuse(Game.Reason.badRequest)
	end
	local pieces = session.pieces
	local piece = pieces[from]
	if piece == nil then
		return refuse(Game.Reason.empty)
	end
	if not YardGen.isFree(session.terrain, session.data.yardSize, toX, toY) then
		return refuse(Game.Reason.badTile)
	end
	if from ~= to then
		pieces[from] = pieces[to]
		pieces[to] = piece
		refresh(session)
	end
	return { ok = true }
end

-- Turns a mirror or prism the other way.
function Game.flip(session: Session, x: any, y: any): Outcome
	local key = tileKey(x, y)
	if key == nil then
		return refuse(Game.Reason.badRequest)
	end
	local piece = session.pieces[key]
	if piece == nil then
		return refuse(Game.Reason.empty)
	end
	if piece.kind ~= "mirror" and piece.kind ~= "prism" then
		return refuse(Game.Reason.notFlippable)
	end
	session.pieces[key] = { kind = piece.kind, o = if piece.o == 1 then 0 else 1 }
	refresh(session)
	return { ok = true }
end

-- Returns a placed piece to the bag.
function Game.pickUp(session: Session, x: any, y: any): Outcome
	local key = tileKey(x, y)
	if key == nil then
		return refuse(Game.Reason.badRequest)
	end
	local piece = session.pieces[key]
	local code = if piece ~= nil then Layout.bagCode(piece) else nil
	if piece == nil or code == nil then
		return refuse(Game.Reason.empty)
	end
	session.pieces[key] = nil
	addToBag(session.data, code, 1)
	refresh(session)
	return { ok = true }
end

-- Returns every placed piece to the bag.
function Game.clear(session: Session): Outcome
	for _, piece in session.pieces do
		local code = Layout.bagCode(piece)
		if code ~= nil then
			addToBag(session.data, code, 1)
		end
	end
	table.clear(session.pieces)
	refresh(session)
	return { ok = true }
end

-- Raises a placed crystal by one tier.
function Game.upgrade(session: Session, x: any, y: any): Outcome
	local key = tileKey(x, y)
	if key == nil then
		return refuse(Game.Reason.badRequest)
	end
	local piece = session.pieces[key]
	if piece == nil then
		return refuse(Game.Reason.empty)
	end
	if piece.kind ~= "crystal" then
		return refuse(Game.Reason.notCrystal)
	end
	local tier = piece.tier or 1
	local cost = Costs.upgrade(tier)
	if cost == nil or tier >= Balance.MAX_TIER then
		return refuse(Game.Reason.maxTier)
	end
	local data = session.data
	if data.glow < cost then
		return refuse(Game.Reason.cantAfford)
	end
	data.glow -= cost
	session.pieces[key] = { kind = "crystal", tier = tier + 1 }
	refresh(session)
	return { ok = true, cost = cost }
end

-- Puts the free pieces that come with the yard's new size into the bag (Balance.unlockGift),
-- never more than the yard may hold.
local function giveUnlockGift(session: Session)
	local data = session.data
	local gift = Balance.unlockGift[data.yardSize]
	if gift == nil then
		return
	end
	for code, count in gift do
		local piece = Layout.fromBagCode(code)
		if piece ~= nil then
			local room = Costs.cap(piece.kind, data.yardSize) - Game.owned(session, piece.kind)
			if room > 0 then
				addToBag(data, code, math.min(count, room))
			end
		end
	end
end

-- Grows the yard by one tile in each direction. Some sizes come with a free piece.
function Game.expand(session: Session): Outcome
	local data = session.data
	local cost = Costs.expand(data.yardSize)
	if cost == nil then
		return refuse(Game.Reason.maxSize)
	end
	if data.glow < cost then
		return refuse(Game.Reason.cantAfford)
	end
	data.glow -= cost
	data.yardSize += 1
	giveUnlockGift(session)
	refresh(session)
	return { ok = true, cost = cost }
end

-- The yards this player may choose from at their next Sunrise. Fixed by the player's seed and
-- the number of Sunrises so far, so they can be shown from the first minute of a run.
function Game.yardOffers(data: Data): { Offer }
	local rng = Rng.new(data.playerSeed):fork("sunrise"):fork(data.sunrises + 1)
	local offers: { Offer } = {}
	for index = 1, Balance.sunrise.yardChoices do
		local seed = rng:fork(index):nextInt(1, 2147483646)
		local terrain = YardGen.generate(seed)
		local species: { number } = {}
		for _, geode in terrain.geodes do
			table.insert(species, geode.species)
		end
		table.insert(offers, { seed = seed, entry = terrain.entry, species = species, trait = terrain.trait })
	end
	return offers
end

-- Rays the player would gain by taking a Sunrise now.
function Game.sunriseRays(session: Session): number
	return Accrual.raysFor(session.data.runGlow)
end

-- Trades the yard for a new one. Keeps Rays, the Atlas and lifetime records; resets the rest.
-- Settle before calling so the run total is up to date.
function Game.sunrise(session: Session, choice: any, now: number): Outcome
	local data = session.data
	local rays = Accrual.raysFor(data.runGlow)
	if rays < 1 then
		return refuse(Game.Reason.notReady)
	end
	if not Guard.isInteger(choice, 1, Balance.sunrise.yardChoices) then
		return refuse(Game.Reason.badRequest)
	end
	local offer = Game.yardOffers(data)[choice]
	data.rays += rays
	data.sunrises += 1
	data.glow = 0
	data.runGlow = 0
	data.yardSeed = offer.seed
	data.board = nil
	data.yardSize = Balance.START_YARD
	data.bag = { m = Balance.mirror.free, c1 = 1 }
	data.settledAt = now
	table.clear(session.pieces)
	session.terrain = terrainOf(data)
	refresh(session)
	return { ok = true }
end

-- Applies an action table sent by a client. Anything malformed is refused, never thrown.
--   { type = "place", code = "m", x = 3, y = 3, o = 1 }      from the bag
--   { type = "place", kind = "mirror", x = 3, y = 3, o = 1 } buy and place
--   { type = "buy", kind = "crystal" }
--   { type = "move", x = 1, y = 1, toX = 2, toY = 2 }
--   { type = "flip" | "pickup" | "upgrade", x = 1, y = 1 }
--   { type = "clear" } { type = "expand" } { type = "sunrise", choice = 2 }
function Game.dispatch(session: Session, action: any, now: number): Outcome
	if type(action) ~= "table" then
		return refuse(Game.Reason.badRequest)
	end
	local kind = action.type
	if kind == "place" then
		if action.code ~= nil then
			return Game.place(session, action.code, action.x, action.y, action.o)
		end
		return Game.buyAndPlace(session, action.kind, action.x, action.y, action.o)
	elseif kind == "buy" then
		return Game.buy(session, action.kind)
	elseif kind == "move" then
		return Game.move(session, action.x, action.y, action.toX, action.toY)
	elseif kind == "flip" then
		return Game.flip(session, action.x, action.y)
	elseif kind == "pickup" then
		return Game.pickUp(session, action.x, action.y)
	elseif kind == "upgrade" then
		return Game.upgrade(session, action.x, action.y)
	elseif kind == "clear" then
		return Game.clear(session)
	elseif kind == "expand" then
		return Game.expand(session)
	elseif kind == "sunrise" then
		return Game.sunrise(session, action.choice, now)
	end
	return refuse(Game.Reason.badRequest)
end

-- Checks that a session is a legal state. Returns a description of the first problem, or nil.
-- Used by the tests after every action; cheap enough to run in a live server when debugging.
function Game.check(session: Session): string?
	local data = session.data
	for _, field in { "glow", "runGlow", "lifetimeGlow", "rays", "sunrises", "bestRate", "settledAt" } do
		local value = (data :: any)[field]
		if not Guard.isFiniteNumber(value) or value < 0 then
			return `{field} is {tostring(value)}`
		end
	end
	if not Guard.isInteger(data.yardSize, Balance.START_YARD, Balance.MAX_YARD) then
		return `yard size is {tostring(data.yardSize)}`
	end
	local decoded = Layout.decode(data.layout)
	if decoded == nil then
		return "saved layout does not decode"
	end
	if Layout.encode(session.pieces) ~= data.layout then
		return "saved layout is out of date"
	end
	for key in session.pieces do
		local x, y = BeamSim.xy(key)
		if not YardGen.isFree(session.terrain, data.yardSize, x, y) then
			return `piece on an illegal tile {x},{y}`
		end
	end
	for code, count in data.bag do
		if Layout.fromBagCode(code) == nil or not Guard.isInteger(count, 1, MAX_BAG_COUNT) then
			return `bad bag entry {tostring(code)} = {tostring(count)}`
		end
	end
	for kind in KIND_SET do
		if Game.owned(session, kind) > Costs.cap(kind, data.yardSize) then
			return `owns more {kind} pieces than the yard allows`
		end
	end
	if session.yardRate ~= session.result.rate then
		return "cached rate is out of date"
	end
	return nil
end

return Game
