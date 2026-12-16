--!strict
-- RoundController: the round on this client (Round Toy Contract 3.9, chunk R1).
--
-- It observes the state keys `mode`, `round` and `result` and sends the Round remote's commands ("play", "done",
-- "home"). It decides nothing: the server owns the round, and the HUD draws what HudModel works out from these
-- keys and the mirror session (SessionController, which mirrors the round's `data` while a round is on).
--
-- A command yields until the server answers; no answer within REPLY_SECONDS returns { ok = false,
-- reason = "no_reply" }. Whether the answer or the `StateSync` of the same change arrives first is unconfirmed
-- (contract R1), so nothing here waits for either: every reader goes by the keys.
--
-- Requiring this module touches no player, camera or PlayerGui (Yard Toy Contract chunk 1 note).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local BoardPool = require(ReplicatedStorage.Shared.Config.BoardPool)
local Game = require(ReplicatedStorage.Shared.Logic.Game)
local Guard = require(ReplicatedStorage.Shared.Util.Guard)
local Net = require(ReplicatedStorage.Shared.Net.Net)
local Round = require(ReplicatedStorage.Shared.Logic.Round)
local Signal = require(ReplicatedStorage.Shared.Util.Signal)

local StateController = require(script.Parent.StateController)

-- How long a command waits for the server's answer (the same as SessionController.act).
local REPLY_SECONDS = 10

local RoundController = {}

-- fire(mode) when the mode changes.
RoundController.modeChanged = Signal.new() :: Signal.Signal<string>
-- fire(view?) when the `round` key changes.
RoundController.viewChanged = Signal.new() :: Signal.Signal<Round.View?>
-- fire(result?) when the `result` key changes.
RoundController.resultChanged = Signal.new() :: Signal.Signal<Round.ResultView?>

local currentMode = "home"
local currentView: Round.View? = nil
local currentResult: Round.ResultView? = nil
local played = 0
local started = false

-- The `round` key as a view, or nil if it is not one.
local function readView(value: any): Round.View?
	if
		type(value) ~= "table"
		or not Guard.isFiniteNumber(value.board)
		or not Guard.isFiniteNumber(value.startsAt)
		or not Guard.isFiniteNumber(value.endsAt)
	then
		return nil
	end
	return value :: Round.View
end

local function readResult(value: any): Round.ResultView?
	if type(value) ~= "table" or not Guard.isFiniteNumber(value.points) or type(value.medal) ~= "string" then
		return nil
	end
	return value :: Round.ResultView
end

local function onMode(value: any)
	local mode = if value == "round" then "round" else "home"
	if mode == currentMode then
		return
	end
	currentMode = mode
	RoundController.modeChanged:fire(mode)
end

local function onView(value: any)
	currentView = readView(value)
	RoundController.viewChanged:fire(currentView)
end

local function onResult(value: any, old: any)
	local result = readResult(value)
	if result ~= nil and readResult(old) == nil then
		-- A result arrived: one more round played in this visit.
		played += 1
	end
	currentResult = result
	RoundController.resultChanged:fire(result)
end

-- Nothing to wire; present so Main can drive every controller through the same init/start sequence.
function RoundController.init() end

-- Observes `mode`, `round` and `result`. StateController must be started too (in any order).
function RoundController.start()
	if started then
		return
	end
	started = true
	StateController.observe("mode", onMode)
	StateController.observe("round", onView)
	StateController.observe("result", onResult)
end

function RoundController.mode(): string
	return currentMode
end

function RoundController.view(): Round.View?
	return currentView
end

function RoundController.result(): Round.ResultView?
	return currentResult
end

-- Rounds whose result this client has seen in this visit.
function RoundController.roundsPlayed(): number
	return played
end

-- The board of the round on, from the public pool. nil at home.
function RoundController.board(): BoardPool.Board?
	local view = currentView
	if currentMode ~= "round" or view == nil then
		return nil
	end
	return BoardPool.byId(view.board)
end

-- "countdown", "live" or "over" for the round on, by server time; "over" once its result is in. nil at home.
function RoundController.phase(): Round.Phase?
	local view = currentView
	if currentMode ~= "round" or view == nil then
		return nil
	end
	if currentResult ~= nil then
		return "over"
	end
	local now = Workspace:GetServerTimeNow()
	if now >= view.endsAt then
		return "over"
	elseif now < view.startsAt then
		return "countdown"
	end
	return "live"
end

-- The server's answer as a clean Outcome, or nil.
local function readOutcome(answer: any): Game.Outcome?
	if type(answer) ~= "table" or type(answer.ok) ~= "boolean" then
		return nil
	end
	return { ok = answer.ok, reason = if type(answer.reason) == "string" then answer.reason else nil }
end

-- Sends a command through the Round remote and yields until the answer or REPLY_SECONDS. `recipe` is R2's.
function RoundController.command(name: string, recipe: string?): Game.Outcome
	local thread = coroutine.running()
	local finished = false
	local function finish(answer: any)
		if finished then
			return
		end
		finished = true
		-- defer, not spawn: if the call fails at once, this runs before the thread below has yielded.
		task.defer(thread, answer)
	end
	task.spawn(function()
		local ok, answer = pcall(function(): any
			if recipe ~= nil then
				return Net.invokeServer("Round", name, recipe)
			end
			return Net.invokeServer("Round", name)
		end)
		finish(if ok then answer else nil)
	end)
	task.delay(REPLY_SECONDS, finish, nil)
	local answer = coroutine.yield()
	return readOutcome(answer) or { ok = false, reason = "no_reply" }
end

return RoundController
