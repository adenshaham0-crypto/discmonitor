--!strict
-- RoundService: one solo round on the player's own plot (Round Toy Contract 3.8, chunk R1).
--
-- Two layers, like YardService:
--   the core   pick, begin, act, tick, done, home, view, resultView, clock and the log lines. Needs no Player:
--              every function takes the slot and its times as arguments, so a Luau Execution task can drive a whole
--              round with fixed values. The core fires the signals, so a task that calls it sees them too.
--   the player layer   init and start: the Round remote, the route YardService sends Act to while a round is
--              parked, the Heartbeat that ends a round on time, the ROUND log lines and the state keys `mode`,
--              `round` and `result`.
--
-- Times: a round runs on server time cut to whole milliseconds (`now`, RoundService.clock()); the yard keeps whole
-- unix seconds (`nowUnix`, from YardService.now() in the live game). begin and home take both.
--
-- It decides no rule: the round's rules are Shared.Logic.Round, the yard's are Game, the park and the pay for the time
-- away are YardService. Nothing bought can reach a round (Round.act's allow-list), and nothing here saves.
--
-- Built in R1: everything above except `next` and the hints (R2).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")
local Workspace = game:GetService("Workspace")

local BoardPool = require(ReplicatedStorage.Shared.Config.BoardPool)
local Game = require(ReplicatedStorage.Shared.Logic.Game)
local Net = require(ReplicatedStorage.Shared.Net.Net)
local Round = require(ReplicatedStorage.Shared.Logic.Round)
local Signal = require(ReplicatedStorage.Shared.Util.Signal)
local StateService = require(ServerScriptService.Server.Services.StateService)
local YardService = require(ServerScriptService.Server.Services.YardService)

local RoundService = {}

type Slot = YardService.Slot

-- Refusals of the Round remote and the core (Round Toy Contract 3.8).
RoundService.Reason = { busy = "busy", notInRound = "not_in_round", notOver = "not_over" }

-- The recipe R1 deals, in id order.
RoundService.R1_RECIPE = "tight5"

-- fire(slot, round, now) when a round begins.
RoundService.onStarted = Signal.new() :: Signal.Signal<Slot, Round.Round, number>
-- fire(slot, action, outcome, now) after every round action, refusals too.
RoundService.onActed = Signal.new() :: Signal.Signal<Slot, any, Game.Outcome, number>
-- fire(slot, result) when a round ends, by time or by Done.
RoundService.onEnded = Signal.new() :: Signal.Signal<Slot, Round.Result>
-- fire(slot, away, now) when the player is back home.
RoundService.onHome = Signal.new() :: Signal.Signal<Slot, Game.Away, number>

-- The Round remote: 2 calls a second, bursts of 4 (contract 3.8).
local ROUND_LIMIT: Net.HandlerOptions = { rate = 2, burst = 4 }

local started = false

local function refuse(reason: string): Game.Outcome
	return { ok = false, reason = reason }
end

----------------------------------------------------------------------------------------------------------------
-- The core

-- R1: the Tight 5 board after the last one this slot finished, in id order (the first one at first, and the first
-- again after the last). Never guided in R1.
function RoundService.pick(slot: Slot): (BoardPool.Board, boolean)
	local boards = BoardPool.byRecipe(RoundService.R1_RECIPE)
	if #boards == 0 then
		error(`RoundService.pick: the pool has no {RoundService.R1_RECIPE} board`, 2)
	end
	local last: Round.Result? = nil
	for index = #slot.results, 1, -1 do
		local result = slot.results[index]
		if result.recipe == RoundService.R1_RECIPE then
			last = result
			break
		end
	end
	if last == nil then
		return boards[1], false
	end
	for index, board in boards do
		if board.id == last.board then
			return boards[index % #boards + 1], false
		end
	end
	return boards[1], false
end

-- Opens a round on `board` and parks it beside the yard. Throws if a round is already parked.
function RoundService.begin(
	slot: Slot,
	board: BoardPool.Board,
	now: number,
	nowUnix: number,
	guided: boolean?
): Round.Round
	if slot.round ~= nil then
		error("RoundService.begin: a round is already parked on this slot", 2)
	end
	local round = Round.open(board, now, guided)
	YardService.park(slot, round, nowUnix)
	RoundService.onStarted:fire(slot, round, now)
	return round
end

local function finish(slot: Slot, round: Round.Round, now: number, by: "time" | "done")
	Round.finish(round, now, by)
	local result = Round.result(round)
	table.insert(slot.results, result)
	RoundService.onEnded:fire(slot, result)
end

-- Ends a live round at endsAt, by time. True when this call ended it.
function RoundService.tick(slot: Slot, now: number): boolean
	local round = slot.round
	if round == nil or round.endedAt ~= nil or not (now >= round.endsAt) then
		return false
	end
	finish(slot, round, now, "time")
	return true
end

-- One round action (Round.act's rules). The plot's attributes follow an accepted one.
function RoundService.act(slot: Slot, action: any, now: number): Game.Outcome
	local round = slot.round
	if round == nil then
		return refuse(RoundService.Reason.notInRound)
	end
	local outcome = Round.act(round, action, now)
	if outcome.ok then
		YardService.refreshPlot(slot)
	end
	RoundService.onActed:fire(slot, action, outcome, now)
	return outcome
end

-- The Done button: ends a live round now (during the countdown too, with 0 points). A round whose time is up is
-- ended by time first, and Done is then refused with round_over.
function RoundService.done(slot: Slot, now: number): Game.Outcome
	local round = slot.round
	if round == nil then
		return refuse(RoundService.Reason.notInRound)
	end
	RoundService.tick(slot, now)
	if round.endedAt ~= nil then
		return refuse(Round.Reason.over)
	end
	finish(slot, round, now, "done")
	return { ok = true }
end

-- Back to the yard: a live round is ended first (by time if its time is up, else as Done), then the yard is unparked
-- and paid for the time away. nil when nothing is parked.
function RoundService.home(slot: Slot, now: number, nowUnix: number): Game.Away?
	local round = slot.round
	if round == nil then
		return nil
	end
	RoundService.tick(slot, now)
	if round.endedAt == nil then
		finish(slot, round, now, "done")
	end
	local away = YardService.unpark(slot, nowUnix)
	RoundService.onHome:fire(slot, away, now)
	return away
end

-- The round's `now` in the live game: server time cut to whole milliseconds, so a recording can store it as two
-- integers and a replay rebuilds the same number (R3). Tasks pass fixed values instead.
function RoundService.clock(): number
	local t = Workspace:GetServerTimeNow()
	local s = math.floor(t)
	local ms = math.floor((t - s) * 1000)
	return s + ms / 1000
end

-- The `round` state key, nil when nothing is parked.
function RoundService.view(slot: Slot, _now: number): Round.View?
	local round = slot.round
	return if round ~= nil then Round.view(round) else nil
end

-- The `result` state key: nil until the parked round is over.
function RoundService.resultView(slot: Slot): Round.ResultView?
	local round = slot.round
	if round == nil or round.endedAt == nil then
		return nil
	end
	local result = Round.result(round)
	return {
		board = result.board,
		recipe = result.recipe,
		points = result.points,
		medal = result.medal,
		bestAt = result.bestAt,
		edits = result.edits,
		endedBy = result.endedBy,
	}
end

-- The log lines (contract 3.11) ------------------------------------------------------------------------------

local function fixed(value: number?, digits: number): string
	if value == nil or value ~= value then
		return "-"
	end
	return string.format(`%.{digits}f`, value)
end

-- [Glowyard] ROUND event=start plot=<i> board=<id> recipe=<r> guided=<bool> startsAt=<s> endsAt=<s>
function RoundService.startLine(slot: Slot, round: Round.Round): string
	return `[Glowyard] ROUND event=start plot={slot.index} board={round.board.id} recipe={round.recipe.id} guided={round.guided} startsAt={fixed(
		round.startsAt,
		3
	)} endsAt={fixed(round.endsAt, 3)}`
end

-- [Glowyard] ROUND event=act plot=<i> board=<id> t=<s> type=<t> code=<c> x=<x> y=<y> o=<o> ok=<bool> reason=<r>
--   points=<p> best=<b>
-- `t` is seconds after startsAt, one decimal; `points` the points of the rate after the action, `best` the round's
-- best. Every field of the untrusted action goes through YardService.logField.
function RoundService.actLine(slot: Slot, action: any, outcome: Game.Outcome, now: number): string
	local fields = if type(action) == "table" then action else {}
	local round = slot.round
	local reason = if outcome.reason ~= nil then outcome.reason else "-"
	local log = YardService.logField
	if round == nil then
		return `[Glowyard] ROUND event=act plot={slot.index} board=0 t=- type={log(fields.type)} code={log(fields.code)} x={log(
			fields.x
		)} y={log(fields.y)} o={log(fields.o)} ok={outcome.ok} reason={reason} points=0 best=0`
	end
	local points = Round.pointsOf(round.board, round.session.yardRate)
	return `[Glowyard] ROUND event=act plot={slot.index} board={round.board.id} t={fixed(now - round.startsAt, 1)} type={log(
		fields.type
	)} code={log(fields.code)} x={log(fields.x)} y={log(fields.y)} o={log(fields.o)} ok={outcome.ok} reason={reason} points={points} best={Round.points(
		round
	)}`
end

-- [Glowyard] ROUND event=end plot=<i> board=<id> points=<p> medal=<m> bestAt=<s> edits=<n> refused=<n> by=<time|done>
--   layout=<bestLayout>
function RoundService.endLine(slot: Slot, result: Round.Result): string
	return `[Glowyard] ROUND event=end plot={slot.index} board={result.board} points={result.points} medal={result.medal} bestAt={fixed(
		result.bestAt,
		1
	)} edits={result.edits} refused={result.refused} by={result.endedBy} layout={result.bestLayout}`
end

-- [Glowyard] ROUND event=home plot=<i> away=<seconds> paid=<glow> glow=<value> rate=<yard rate>
-- `rate` is one field more than contract 3.11 lists: with it session.sh checks paid = rate x away from the line alone.
function RoundService.homeLine(slot: Slot, away: Game.Away): string
	return `[Glowyard] ROUND event=home plot={slot.index} away={fixed(away.seconds, 0)} paid={fixed(away.gain, 3)} glow={fixed(
		slot.session.data.glow,
		3
	)} rate={fixed(slot.session.baseRate, 4)}`
end

----------------------------------------------------------------------------------------------------------------
-- The player layer

local function playerOf(slot: Slot): Player?
	for _, player in Players:GetPlayers() do
		if YardService.slot(player) == slot then
			return player
		end
	end
	return nil
end

-- `round` and `result` as they are now.
local function publishRound(player: Player, slot: Slot, now: number)
	StateService.set(player, "round", RoundService.view(slot, now))
	StateService.set(player, "result", RoundService.resultView(slot))
end

local function onEnded(slot: Slot, result: Round.Result)
	warn(RoundService.endLine(slot, result))
	local player = playerOf(slot)
	if player ~= nil then
		publishRound(player, slot, RoundService.clock())
	end
end

local function onHome(slot: Slot, away: Game.Away, _now: number)
	warn(RoundService.homeLine(slot, away))
	local player = playerOf(slot)
	if player ~= nil then
		StateService.set(player, "mode", "home")
		StateService.set(player, "round", nil)
		StateService.set(player, "result", nil)
		YardService.publish(player)
	end
end

-- The route YardService sends Act to while a round is parked (contract 3.8). The `now` YardService passes is
-- ignored: the round runs on RoundService.clock().
local function route(player: Player, slot: Slot, action: any, _now: number): Game.Outcome
	local now = RoundService.clock()
	local round = slot.round
	local bestBefore = if round ~= nil then round.bestRate else 0
	local outcome = RoundService.act(slot, action, now)
	warn(RoundService.actLine(slot, action, outcome, now))
	if outcome.ok then
		YardService.publish(player)
		local after = slot.round
		if after ~= nil and after.bestRate ~= bestBefore then
			StateService.set(player, "round", RoundService.view(slot, now))
		end
	end
	return outcome
end

local function onRound(player: Player, command: any): Game.Outcome
	local slot = YardService.slot(player)
	if slot == nil then
		return refuse(Game.Reason.badRequest)
	end
	if command == "play" then
		if slot.round ~= nil then
			return refuse(RoundService.Reason.busy)
		end
		local board, guided = RoundService.pick(slot)
		local now = RoundService.clock()
		local round = RoundService.begin(slot, board, now, YardService.now(), guided)
		warn(RoundService.startLine(slot, round))
		StateService.set(player, "mode", "round")
		publishRound(player, slot, now)
		YardService.publish(player)
		return { ok = true }
	elseif command == "done" then
		local outcome = RoundService.done(slot, RoundService.clock())
		-- onEnded wrote the END line and the keys.
		return outcome
	elseif command == "home" then
		if slot.round == nil then
			return refuse(RoundService.Reason.notInRound)
		end
		RoundService.home(slot, RoundService.clock(), YardService.now())
		return { ok = true }
	end
	return refuse(Game.Reason.badRequest)
end

local function onHeartbeat()
	local now = RoundService.clock()
	for _, player in Players:GetPlayers() do
		local slot = YardService.slot(player)
		if slot ~= nil and slot.round ~= nil then
			-- Ends a round whose time is up; onEnded writes the END line and the keys.
			RoundService.tick(slot, now)
		end
	end
end

-- Nothing to wire before start().
function RoundService.init() end

-- The Round remote, the Act route, the end-of-round Heartbeat, the log lines and the `mode` key at join. Call after
-- YardService.start().
function RoundService.start()
	if started then
		return
	end
	started = true
	RoundService.onEnded:connect(onEnded)
	RoundService.onHome:connect(onHome)
	YardService.onOpened:connect(function(player: Player)
		StateService.set(player, "mode", "home")
	end)
	-- Players who joined before this ran (YardService.start opens them at once).
	for _, player in Players:GetPlayers() do
		if YardService.slot(player) ~= nil then
			StateService.set(player, "mode", "home")
		end
	end
	YardService.setRoundRoute(route)
	Net.onServerInvoke("Round", onRound, ROUND_LIMIT)
	RunService.Heartbeat:Connect(onHeartbeat)
end

return RoundService
