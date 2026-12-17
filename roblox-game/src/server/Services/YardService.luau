--!strict
-- YardService (Yard Toy subset): the authoritative Game.Session of every player and the plot each one owns.
-- One yard per player, no saving, no shop, no Beacon (Yard Toy Contract 4.4).
--
-- Two layers:
--   the core   open, close, act, tick. Needs no Player and takes `now` (whole unix seconds) as an argument,
--              so a Luau Execution task can drive it with fixed values. Writes the plot attributes.
--   the player layer   init, start, session, plotOf, mutate, publish, live, onOpened, onClosing. Connects
--              players to the core and writes the four state keys through StateService.
--
-- Join: open(player.UserId, player.DisplayName, os.time()), then player.RespawnLocation = plot.Spawn, then
-- the state keys `ready`, `plot`, `data`, `glow`, then onOpened. A player who finds no free plot gets
-- `ready = false`, a FULL warning in the log and no yard.
-- Leave: onClosing, then close.
--
-- The server builds no Pieces and no Beam: the owning client draws them under plot.Client from `data`.
-- It never computes a price, a reward or a rate; every rule is a call into Shared.Logic.Game.
--
-- Built in chunk 1: the core open and close, init, start (join and leave only), session, plotOf, publish,
-- onOpened, onClosing, and tick, mutate, live (empty in the Toy).
-- Built in chunk 2: the Act handler (Yard Toy Contract 4.3 and 4.4). It checks only that the argument is a table
-- with fewer than 8 keys, calls act, publishes on success, and logs one ACT line per call with warn (4.6). warn,
-- not print, because Roblox's server log keeps only Warning and Error lines. Limit: 10 calls a second, bursts
-- of 20, per player, through Net's RateLimiter.
-- Built in chunk 3: tick reports whether it changed more than Glow, and the one-second loop (`second`, run from
-- Heartbeat each time os.time() moves to a new whole second). Every second it settles each player's session and
-- sends the `glow` sample { value, rate, at } (contract 4.3). It sends `data` only when the tick changed more
-- than Glow, so the full table is not resent every second. Each sample's `at` is the moment of the whole second
-- its value was settled for, and an action settles at the second the loop last ran for (catchUp), so the
-- client's counter does not step back after an action (fixer, after a review).
-- Built in Round Toy R1 (Round Toy Contract 3.7): a slot keeps its yard session for life, and a round is parked
-- beside it. While a round is parked the synced session (the one in `data` and on the plot's attributes) is the
-- round's; the yard earns nothing online (tick and the loop skip it, no `glow` is sent) and is paid at unpark with
-- Game.collectAway, rate x time away under the Lantern cap. park, unpark, refreshPlot (which also writes the plot's
-- Mode and BoardId), synced, slot, now, setRoundRoute; the Act handler hands an action to RoundService's route while
-- a round is parked. swap is R2.
-- Pass 2 scaffold (D59, build/pass2/spec.md 3.1.6, 4.2 and 6.2 item 6): a Slot gains `history` (its
-- RoundHistory.History, a new one at open until the player layer loads the profile), `dealKey`, `lastPay` and
-- `finalized`; onFinalizing is declared (nothing fires it yet); markDirty is a no-op stub; swap (R2 Next) is built.
-- The rest of pass 2's player layer (the load at join, finalize, the save) is P5's.
-- Not built yet: the star, ready and catch (chunk 5), the recorder (R3). setAurora keeps throwing.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")
local Workspace = game:GetService("Workspace")

local Accrual = require(ReplicatedStorage.Shared.Logic.Accrual)
local Game = require(ReplicatedStorage.Shared.Logic.Game)
local Net = require(ReplicatedStorage.Shared.Net.Net)
local Round = require(ReplicatedStorage.Shared.Logic.Round)
local RoundHistory = require(ReplicatedStorage.Shared.Logic.RoundHistory)
local Signal = require(ReplicatedStorage.Shared.Util.Signal)
local StateService = require(ServerScriptService.Server.Services.StateService)
local ToyWorld = require(ServerScriptService.Server.Services.ToyWorld)

local YardService = {}

-- ends = 0: the star waits until it is caught. Chunk 5.
export type Star = { id: number, x: number, y: number, ends: number }

export type Slot = {
	index: number, -- the plot index, 1 to ToyWorld.MAX_PLOTS
	plot: Model,
	session: Game.Session,
	openedAt: number, -- the `now` passed to open
	readyAt: number?, -- chunk 5
	star: Star?, -- chunk 5
	starCount: number, -- chunk 5
	nextStarAt: number?, -- chunk 5
	-- rec: Recording.Stream? joins in R3, with the Recording module.
	round: Round.Round?, -- the parked round (R1); nil at home
	parkedAt: number?, -- the yard's `now` (whole seconds) when the round was parked
	results: { Round.Result }, -- every round this slot finished, oldest first (RoundService appends)
	history: RoundHistory.History, -- always set: profile.rounds live, RoundHistory.new() in tasks (D59)
	dealKey: number?, -- RoundService, at the first pick (D59)
	lastPay: { seconds: number, share: number, why: string, amount: number }?, -- RoundService.finish (D59)
	finalized: boolean?, -- YardService.finalize (D59)
}

-- What the Act handler calls instead of the yard while a round is parked: RoundService's route (R1).
export type RoundRoute = (player: Player, slot: Slot, action: any, now: number) -> Game.Outcome

-- fire(player, session) at the end of the join sequence.
YardService.onOpened = Signal.new() :: Signal.Signal<Player, Game.Session>
-- fire(player, session) at the start of the leave sequence, while the session can still be changed.
YardService.onClosing = Signal.new() :: Signal.Signal<Player, Game.Session>
-- fire(slot, nowUnix, roundNow?) inside finalize (D59, build/pass2/spec.md 3.1.6); its handlers never yield.
-- Declared by the scaffold; nothing fires it until P5 builds finalize.
YardService.onFinalizing = Signal.new() :: Signal.Signal<Slot, number, number?>

-- The open slots by plot index. A slot is open while slots[slot.index] is that slot.
local slots: { [number]: Slot } = {}
local slotOf: { [Player]: Slot } = {}
local started = false
local roundRoute: RoundRoute? = nil
-- The whole second the loop last ran for (os.time()). The loop runs again when os.time() differs.
local lastSecond: number? = nil
-- Workspace:GetServerTimeNow() when the loop ran for lastSecond: the moment every session was settled for that
-- whole second. Every `glow` sample carries this as `at` (see publishGlow). nil before start (a task).
local secondAt: number? = nil

-- The Act remote (Yard Toy Contract 4.3): 10 calls a second per player, bursts of 20.
local ACT_LIMIT: Net.HandlerOptions = { rate = 10, burst = 20 }
-- An action table has at most 6 keys (type, code or kind, x, y, o; or type, x, y, toX, toY). The handler refuses
-- a table with this many keys or more before it reaches Game.
local ACT_MAX_KEYS = 8
-- A field of an untrusted action is cut to this many characters in the ACT line.
local LOG_FIELD_LENGTH = 24
-- The refusal of a yard action while a round is parked (the same word RoundService uses for "a round is on").
local BUSY = "busy"

local function isOpen(slot: Slot): boolean
	return type(slot) == "table" and slots[slot.index] == slot
end

local function numberAttribute(plot: Model, name: string): number
	local value = plot:GetAttribute(name)
	return if type(value) == "number" then value else 0
end

-- The attributes that follow the session: everything but the owner.
local function writeYard(plot: Model, session: Game.Session)
	local data = session.data
	plot:SetAttribute("YardSeed", data.yardSeed)
	plot:SetAttribute("YardSize", data.yardSize)
	plot:SetAttribute("Layout", data.layout)
	plot:SetAttribute("Rate", session.baseRate)
end

-- The session the plot and `data` show: the parked round's while there is one, else the yard's.
local function synced(slot: Slot): Game.Session
	local round = slot.round
	return if round ~= nil then round.session else slot.session
end

-- 0 at home. Game.Data has no board id, so it comes from the parked round.
local function boardIdOf(slot: Slot): number
	local round = slot.round
	return if round ~= nil then round.board.id else 0
end

-- Rebuilds the plot's Base when the synced session's yard is not the one the Base was built for: another size,
-- another seed, or another board (Round Toy Contract 3.7).
local function matchBase(slot: Slot)
	local plot = slot.plot
	local session = synced(slot)
	local data = session.data
	if
		numberAttribute(plot, "YardSize") ~= data.yardSize
		or numberAttribute(plot, "YardSeed") ~= data.yardSeed
		or numberAttribute(plot, "BoardId") ~= boardIdOf(slot)
	then
		ToyWorld.rebuildBase(plot, data.yardSize, session.terrain)
	end
end

-- The Base and every attribute that follows the synced session, plus Mode ("home" or "round") and BoardId.
function YardService.refreshPlot(slot: Slot)
	matchBase(slot)
	local plot = slot.plot
	writeYard(plot, synced(slot))
	plot:SetAttribute("Mode", if slot.round ~= nil then "round" else "home")
	plot:SetAttribute("BoardId", boardIdOf(slot))
end

----------------------------------------------------------------------------------------------------------------
-- The core

-- Claims the lowest free plot, 1 to ToyWorld.MAX_PLOTS, for a new starter session. Returns nil when every plot
-- is taken. `key` is the player's UserId (it seeds the yards the player is offered later), `name` their
-- DisplayName.
function YardService.open(key: number, name: string, now: number): Slot?
	local index: number? = nil
	for candidate = 1, ToyWorld.MAX_PLOTS do
		if slots[candidate] == nil then
			index = candidate
			break
		end
	end
	if index == nil then
		return nil
	end

	local session = Game.open(Game.newData(key, now))
	local plot = ToyWorld.plot(index)
	plot:SetAttribute("OwnerUserId", key)
	plot:SetAttribute("OwnerName", name)

	local slot: Slot = {
		index = index,
		plot = plot,
		session = session,
		openedAt = now,
		starCount = 0,
		results = {},
		history = RoundHistory.new(),
	}
	slots[index] = slot
	-- Mode "home" and BoardId 0 from the first moment.
	YardService.refreshPlot(slot)
	return slot
end

-- Frees the slot's plot: free attributes, and the starter Base if the yard had grown or a board was on it. A parked
-- round is dropped with the slot; nothing is saved. Mode and BoardId go back to "home" and 0, so a player who leaves
-- mid-round leaves no round on the plot. Closing a slot that is already closed does nothing.
function YardService.close(slot: Slot, _now: number)
	if not isOpen(slot) then
		return
	end
	slots[slot.index] = nil
	slot.round = nil
	slot.parkedAt = nil
	ToyWorld.free(slot.plot)
	slot.plot:SetAttribute("Mode", "home")
	slot.plot:SetAttribute("BoardId", 0)
end

-- Settles, applies one action, then updates the attributes (and the Base if the yard size changed). Never
-- throws on bad input: Game.dispatch refuses anything malformed. A closed slot refuses with bad_request. While a
-- round is parked the yard is not playable here: refused with busy (the Act handler sends round actions to
-- RoundService instead).
function YardService.act(slot: Slot, action: any, now: number): Game.Outcome
	if not isOpen(slot) then
		return { ok = false, reason = Game.Reason.badRequest }
	end
	if slot.round ~= nil then
		return { ok = false, reason = BUSY }
	end
	local session = slot.session
	Game.settle(session, now)
	local outcome = Game.dispatch(session, action, now)
	if outcome.ok then
		YardService.refreshPlot(slot)
	end
	return outcome
end

-- The session the plot and `data` show: the parked round's while there is one, else the yard's.
function YardService.synced(slot: Slot): Game.Session
	return synced(slot)
end

-- Parks a round beside the yard: settles the yard at `nowUnix` (whole seconds, from YardService.now() in the live
-- game), then the round's session becomes the synced one. Throws if a round is already parked (R2's swap replaces
-- one). The yard earns nothing until unpark.
function YardService.park(slot: Slot, round: Round.Round, nowUnix: number)
	if slot.round ~= nil then
		error("YardService.park: a round is already parked on this slot", 2)
	end
	Game.settle(slot.session, nowUnix)
	slot.round = round
	slot.parkedAt = nowUnix
	YardService.refreshPlot(slot)
end

-- Ends the park: pays the yard for the time away (Game.collectAway: rate x time, capped by the Lantern's hours) and
-- makes the yard the synced session again. Returns what was paid. A slot with nothing parked is paid the same way,
-- which is a no-op when it was settled at `nowUnix`.
function YardService.unpark(slot: Slot, nowUnix: number): Game.Away
	local away = Game.collectAway(slot.session, nowUnix)
	slot.round = nil
	slot.parkedAt = nil
	YardService.refreshPlot(slot)
	return away
end

-- Player layer: P5 replaces the body with DataService.saveSoon for the slot's player. Never yields.
function YardService.markDirty(_slot: Slot) end

-- R2 Next (Round Toy Contract line 440): replaces an ended parked round with a new one. parkedAt stays, so the
-- yard's away time keeps counting from the first park.
function YardService.swap(slot: Slot, round: Round.Round)
	local parked = slot.round
	if parked == nil or parked.endedAt == nil then
		error("YardService.swap: no ended round is parked on this slot", 2)
	end
	slot.round = round
	YardService.refreshPlot(slot)
end

-- One field of an untrusted action as it appears in the ACT line: tostring, cut to LOG_FIELD_LENGTH bytes, and
-- every byte that is not a printable ASCII letter, digit or punctuation mark replaced by "_". So a field cannot
-- add words or lines of its own to the log, and cannot carry control bytes (an escape code or a backspace)
-- that would change how the line looks in a terminal. A UTF-8 character cut in half also becomes "_".
local function logField(value: any): string
	local text = tostring(value)
	if #text > LOG_FIELD_LENGTH then
		text = string.sub(text, 1, LOG_FIELD_LENGTH) .. "..."
	end
	return (string.gsub(text, "[^%w%p]", "_"))
end
YardService.logField = logField

-- The log line for one action (Yard Toy Contract 4.6), made after `act` returned `outcome`:
--   [Glowyard] ACT plot=<i> type=<t> x=<x> y=<y> ok=<bool> reason=<r> layout=<text>
-- The Act handler emits it with warn, until the recorder replaces it in chunk 6. `action` is untrusted, so every
-- field is shown through logField and a missing one reads "nil". `reason` is "-" when there is none.
function YardService.actLine(slot: Slot, action: any, outcome: Game.Outcome): string
	local fields = if type(action) == "table" then action else {}
	local reason = if outcome.reason ~= nil then outcome.reason else "-"
	return `[Glowyard] ACT plot={slot.index} type={logField(fields.type)} x={logField(fields.x)} y={logField(fields.y)} ok={outcome.ok} reason={reason} layout={slot.session.data.layout}`
end

-- Adds the income earned up to `now` (Game.settle, so a gap longer than Game.MAX_ONLINE_GAP pays only that many
-- seconds). Returns true when the tick changed more than Glow and the Atlas clocks: when an Atlas entry was
-- completed, which changes the rate. Then the attributes are written again, and the player layer resends
-- `data`. From chunk 5 it also runs the star schedule. Does nothing on a closed slot and returns false.
function YardService.tick(slot: Slot, now: number): boolean
	if not isOpen(slot) or slot.round ~= nil then
		-- A parked yard is paid at unpark.
		return false
	end
	local _, completed = Game.settle(slot.session, now)
	if #completed > 0 then
		writeYard(slot.plot, slot.session)
		return true
	end
	return false
end

----------------------------------------------------------------------------------------------------------------
-- The player layer

local function join(player: Player)
	if slotOf[player] ~= nil then
		return
	end
	local slot = YardService.open(player.UserId, player.DisplayName, os.time())
	if slot == nil then
		StateService.set(player, "ready", false)
		warn(`[Glowyard] FULL plots={ToyWorld.MAX_PLOTS} players={#Players:GetPlayers()}`)
		return
	end
	slotOf[player] = slot

	local spawn = slot.plot:FindFirstChild("Spawn")
	if spawn ~= nil and spawn:IsA("SpawnLocation") then
		-- Whether this applies to the very first spawn is unconfirmed (Yard Toy Contract 4.4).
		player.RespawnLocation = spawn
	end

	StateService.set(player, "plot", slot.index)
	YardService.publish(player)
	StateService.set(player, "ready", true)
	YardService.onOpened:fire(player, slot.session)
end

-- Defined with the one-second loop below; the Act handler and mutate call it first.
local catchUp: () -> number

-- True for a table with fewer than ACT_MAX_KEYS keys. Stops counting at the limit, so a huge table costs little.
local function smallTable(value: any): boolean
	if type(value) ~= "table" then
		return false
	end
	local count = 0
	for _ in next, value do
		count += 1
		if count >= ACT_MAX_KEYS then
			return false
		end
	end
	return true
end

-- The Act handler (Yard Toy Contract 4.4). Net has already applied the rate limit and runs this inside xpcall.
-- A player without a yard (all plots were taken) is refused and nothing is logged, since there is no plot.
local function onAct(player: Player, action: any): Game.Outcome
	local slot = slotOf[player]
	if slot == nil then
		return { ok = false, reason = Game.Reason.badRequest }
	end
	local now = catchUp()
	local route = roundRoute
	if slot.round ~= nil and route ~= nil and smallTable(action) then
		-- Round mode: RoundService writes its own ROUND line and publishes (Round Toy Contract 3.8).
		return route(player, slot, action, Workspace:GetServerTimeNow())
	end
	local outcome: Game.Outcome = if smallTable(action)
		then YardService.act(slot, action, now)
		else { ok = false, reason = Game.Reason.badRequest }
	warn(YardService.actLine(slot, action, outcome))
	if outcome.ok then
		YardService.publish(player)
	end
	return outcome
end

local function leave(player: Player)
	local slot = slotOf[player]
	if slot == nil then
		return
	end
	YardService.onClosing:fire(player, slot.session)
	slotOf[player] = nil
	YardService.close(slot, os.time())
end

-- The `glow` sample (contract 4.3): the Glow in `data`, the base rate, and `at`, the server time the value
-- belongs to. The client moves the value forward from `at` (GlowClock).
-- `at` is secondAt, the moment the loop settled every session for the current whole second, not the time of
-- sending. Every settle happens at a whole second (catchUp makes sure an act or a mutate settles at the same
-- second as the loop), so data.glow is the Glow at that moment. Stamping it with the time of sending instead
-- made the counter step back after every action made in the middle of a second, then jump at the next one
-- (chunk 3 review). Before start (a task, no loop) it is the time of sending.
local function publishGlow(player: Player, session: Game.Session)
	StateService.set(player, "glow", {
		value = session.data.glow,
		rate = session.baseRate,
		at = secondAt or Workspace:GetServerTimeNow(),
	})
end

-- One step of the one-second loop, for the whole second `now`: ticks every player's slot, then sends the
-- player their `glow` sample, and `data` too when the tick changed more than Glow. Slots that belong to no
-- player (a Luau Execution task drives those with its own fixed `now`) are left alone, so the loop cannot move
-- a task's clock. Public so a dry run can drive it; the live game calls it from Heartbeat.
function YardService.second(now: number)
	for player, slot in slotOf do
		if slot.round ~= nil then
			-- Parked: no settle and no `glow`; the yard is paid at unpark.
			continue
		end
		if YardService.tick(slot, now) then
			YardService.publish(player)
		else
			publishGlow(player, slot.session)
		end
	end
end

-- Runs the one-second loop now if os.time() has moved past the whole second it last ran for, and returns the
-- whole second to settle at. Called every frame (Heartbeat), and first thing by the Act handler and mutate, so
-- that an action arriving just after a new second begins, before this frame's Heartbeat, does not settle at a
-- second the loop has not sampled yet. Running at the start of each second keeps a sample's value (settled at a
-- whole second) and its `at` less than one frame apart. Before start it only returns os.time().
catchUp = function(): number
	local now = os.time()
	if started and now ~= lastSecond then
		lastSecond = now
		secondAt = Workspace:GetServerTimeNow()
		YardService.second(now)
	end
	return now
end

local function onHeartbeat()
	catchUp()
end

-- Runs the one-second loop if a new whole second has begun and returns the whole second it settled at (os.time()
-- before start). The only source of the yard's `now` for park and unpark in the live game, so a park or an unpark
-- settles at the same second the loop stamps its `glow` samples with (Round Toy Contract 3.7).
function YardService.now(): number
	return catchUp()
end

-- Sets (or clears, with nil) what the Act handler calls while a round is parked. RoundService.start sets it.
function YardService.setRoundRoute(route: RoundRoute?)
	roundRoute = route
end

-- Nothing to wire before start(). ToyWorld.init() is called by Main before this.
function YardService.init() end

-- Registers the Act handler, hooks PlayerAdded and PlayerRemoving, opens a yard for every player already
-- present, and starts the one-second loop on Heartbeat. CatchStar and Ready (chunk 5) join here in their chunk.
function YardService.start()
	if started then
		return
	end
	started = true
	Net.onServerInvoke("Act", onAct, ACT_LIMIT)
	Players.PlayerAdded:Connect(join)
	Players.PlayerRemoving:Connect(leave)
	for _, player in Players:GetPlayers() do
		join(player)
	end
	lastSecond = os.time()
	secondAt = Workspace:GetServerTimeNow()
	RunService.Heartbeat:Connect(onHeartbeat)
end

-- nil before the join sequence has opened the session, after the player has left, and when no plot was free.
function YardService.session(player: Player): Game.Session?
	local slot = slotOf[player]
	return if slot then slot.session else nil
end

function YardService.plotOf(player: Player): Model?
	local slot = slotOf[player]
	return if slot then slot.plot else nil
end

-- No live multipliers in the Toy: no passes, no Aurora, no friends bonus.
function YardService.live(_player: Player): Accrual.Live
	return {}
end

-- Settle, run `fn`, write the attributes, publish. How another service changes a session. Does nothing for a
-- player without a session.
function YardService.mutate(player: Player, fn: (session: Game.Session, now: number) -> ())
	local slot = slotOf[player]
	if slot == nil then
		return
	end
	local now = catchUp()
	Game.settle(slot.session, now)
	fn(slot.session, now)
	YardService.refreshPlot(slot)
	YardService.publish(player)
end

-- Sends `data` and `glow` to the player (Yard Toy Contract 4.3). `glow` is { value, rate, at }: the Glow in
-- `data`, the base rate, and the server time of the whole second it was settled for (publishGlow). `data` is the
-- synced session's: the round's while one is parked, and then no `glow` is sent (Round Toy Contract 3.7). Does
-- nothing for a player without a session.
function YardService.publish(player: Player)
	local slot = slotOf[player]
	if slot == nil then
		return
	end
	StateService.set(player, "data", synced(slot).data)
	if slot.round == nil then
		publishGlow(player, slot.session)
	end
end

-- The slot of a player, nil before the join sequence opened it, after they left, or when no plot was free.
function YardService.slot(player: Player): Slot?
	return slotOf[player]
end

-- Not in the Toy: there is no Aurora.
function YardService.setAurora(_active: boolean)
	error("not implemented: YardService.setAurora")
end

return YardService
