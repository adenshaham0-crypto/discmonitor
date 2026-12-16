--!strict
-- SessionController: the client's mirror of the server's Game.Session for the local player.
--
-- Yard Toy Contract 4.5 (D50). The mirror is Game.open on a deep copy of the newest `data` the server sent, so
-- prices, the beam and the rate on screen come from the same code the server enforces. Glow on screen is moved
-- forward between the server's samples by GlowClock, against the server's clock (Workspace:GetServerTimeNow).
--
-- `act` follows rules S1 to S5 of the contract:
--   S1  flip, pickup, move and place with a `code` (from the bag) are applied to the mirror first, with
--       Game.dispatch, and `changed` fires, so the yard redraws before the server answers.
--   S2  every action is sent, also one the mirror refused; the server's answer is what `act` returns, and no
--       answer within REPLY_SECONDS returns { ok = false, reason = "no_reply" }.
--   S3  purchases (place with a `kind`, buy, upgrade, expand) are not applied early.
--   S4  while any `act` waits, an arriving `data` is kept but the mirror is not rebuilt.
--   S5  if the server refuses (or does not answer) an action the mirror applied, the mirror is rebuilt at once
--       from the newest `data`, which undoes the edit.
-- One addition the contract leaves open: when the last waiting `act` gets its answer and a `data` was kept
-- meanwhile, the mirror is rebuilt then (otherwise a purchase whose `data` came before the answer would never
-- show). The one exception: if every answer in that wait accepted an edit the mirror had already made, and the
-- kept `data` does not yet show the mirror's layout, that `data` is older than the edits. The server sends a
-- `data` after every accepted action, so the next one rebuilds; a timer rebuilds anyway after SETTLE_SECONDS.
--
-- Built in chunk 1: init, start, session, changed, plotChanged, glow, lifetimeGlow, plot, owns.
-- Chunk 2: act. Chunk 3: paidGlow.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Game = require(ReplicatedStorage.Shared.Logic.Game)
local GlowClock = require(ReplicatedStorage.Shared.Logic.GlowClock)
local Guard = require(ReplicatedStorage.Shared.Util.Guard)
local Net = require(ReplicatedStorage.Shared.Net.Net)
local PlotGrid = require(ReplicatedStorage.Shared.World.PlotGrid)
local Signal = require(ReplicatedStorage.Shared.Util.Signal)
local TableUtil = require(ReplicatedStorage.Shared.Util.TableUtil)

local StateController = require(script.Parent.StateController)

-- How long to wait for the plot model after the `plot` key names it. The server builds a plot before it
-- sends the key, so this only runs out if something is broken.
local PLOT_WAIT_SECONDS = 30
-- How long `act` waits for the server's answer before it returns "no_reply" (my choice; the contract names no
-- number). Normal answers take a round trip, well under a second.
local REPLY_SECONDS = 10
-- After a wait whose kept `data` looked older than the mirror's edits: rebuild after this long if no newer
-- `data` has rebuilt the mirror by then.
local SETTLE_SECONDS = 2

-- Rule S1: the actions the mirror applies before the server answers. `place` counts only with a `code`.
local OPTIMISTIC: { [string]: boolean } = { flip = true, pickup = true, move = true }

local SessionController = {}

-- fire(session) after every rebuild of the mirror.
SessionController.changed = Signal.new() :: Signal.Signal<Game.Session>
-- fire(plot) when the local player's plot model is found, or fire(nil) when it is lost.
SessionController.plotChanged = Signal.new() :: Signal.Signal<Model?>

local mirror: Game.Session? = nil
-- The newest `data` the server sent, untouched (StateController shares it with every reader).
local newestData: { [string]: any }? = nil
local sample: GlowClock.Sample? = nil
local plotModel: Model? = nil
-- Bumped on every `plot` change, so an older search that finishes late cannot overwrite a newer one.
local plotSearch = 0
-- Acts waiting for the server's answer (rule S4).
local pendingActs = 0
-- A `data` arrived while an act was waiting and was kept without a rebuild (rule S4).
local keptWhileWaiting = false
-- True while every act answered since the wait began was an edit the mirror applied and the server accepted.
local onlyAcceptedEdits = true
-- Counts rebuilds, so the settle timer can tell whether a newer `data` already rebuilt the mirror.
local rebuilds = 0
local started = false

local function rebuild()
	local data = newestData
	if data == nil then
		return
	end
	-- Game.open repairs its argument in place, so it gets a private copy.
	local ok, result = pcall(Game.open, TableUtil.deepCopy(data) :: any)
	if not ok then
		warn(`[Glowyard] MIRROR-FAIL reason={tostring(result)}`)
		return
	end
	local session = result :: Game.Session
	mirror = session
	rebuilds += 1
	SessionController.changed:fire(session)
end

local function onGlow(value: any)
	local read = GlowClock.read(value)
	if read ~= nil then
		sample = read
	end
end

local function onData(value: any)
	if type(value) ~= "table" then
		-- The key was removed (the session closed): there is nothing left to mirror.
		newestData = nil
		mirror = nil
		return
	end
	newestData = value
	-- StateController stores a whole patch before it calls any observer, and calls them in the patch's own order,
	-- not the order they were connected. A `data` write comes with a fresh `glow` in the same patch, so take that
	-- sample now: otherwise `changed` handlers could read glow() and lifetimeGlow() against the old one.
	onGlow(StateController.get("glow"))
	if pendingActs == 0 then
		rebuild()
	else
		keptWhileWaiting = true
	end
end

local function setPlot(model: Model?)
	if plotModel == model then
		return
	end
	plotModel = model
	SessionController.plotChanged:fire(model)
end

local function findPlot(index: number): Model?
	local root = Workspace:WaitForChild("Glowyard", PLOT_WAIT_SECONDS)
	local plots = root and root:WaitForChild("Plots", PLOT_WAIT_SECONDS)
	local found = plots and plots:WaitForChild(PlotGrid.plotName(index), PLOT_WAIT_SECONDS)
	return if found and found:IsA("Model") then found else nil
end

local function onPlot(value: any)
	plotSearch += 1
	local search = plotSearch
	if not PlotGrid.isIndex(value) then
		setPlot(nil)
		return
	end
	local index = value :: number
	local found = findPlot(index)
	if search ~= plotSearch then
		return
	end
	if found == nil then
		warn(`[Glowyard] PLOT-MISSING index={index} waited={PLOT_WAIT_SECONDS}`)
	end
	setPlot(found)
end

-- Nothing to wire; present so Main can drive every controller through the same init/start sequence.
function SessionController.init() end

-- Observes the `data`, `glow` and `plot` state keys. StateController must be started too (in any order).
function SessionController.start()
	if started then
		return
	end
	started = true
	-- onData reads the newest `glow` itself before it rebuilds, so the order of these lines does not matter.
	StateController.observe("glow", onGlow)
	StateController.observe("data", onData)
	StateController.observe("plot", onPlot)
end

-- nil until the first `data` has arrived. Read-only: treat the session and everything in it as immutable.
function SessionController.session(): Game.Session?
	return mirror
end

-- Glow right now, moved forward from the last sample, and the mirror's base rate. (0, 0) before any data.
function SessionController.glow(): (number, number)
	local session = mirror
	local rate = if session then session.baseRate else 0
	local clock = sample
	if clock ~= nil then
		return GlowClock.valueAt(clock, Workspace:GetServerTimeNow()), rate
	end
	return if session then session.data.glow else 0, rate
end

-- Glow the server has already paid: the last sample plus one rate per whole second since it (GlowClock.paidAt).
-- The server settles at whole seconds only, so this, not glow(), is what it will judge a purchase against. The
-- HUD greys buttons with it (chunk 3 fixer; the contract's 4.5 names glow()). Before any sample: data.glow.
function SessionController.paidGlow(): number
	local clock = sample
	if clock ~= nil then
		return GlowClock.paidAt(clock, Workspace:GetServerTimeNow())
	end
	local session = mirror
	return if session then session.data.glow else 0
end

-- data.lifetimeGlow of the newest `data`, moved forward by the same Glow gained since that write.
function SessionController.lifetimeGlow(): number
	local data = newestData
	if data == nil then
		return 0
	end
	local lifetime = if Guard.isFiniteNumber(data.lifetimeGlow) then data.lifetimeGlow :: number else 0
	local glow = if Guard.isFiniteNumber(data.glow) then data.glow :: number else 0
	local clock = sample
	if clock == nil then
		return lifetime
	end
	return GlowClock.lifetimeAt(lifetime, glow, clock, Workspace:GetServerTimeNow())
end

-- The local player's plot model in Workspace.Glowyard.Plots, nil until the `plot` key has arrived and the
-- model has been found.
function SessionController.plot(): Model?
	return plotModel
end

local function isOptimistic(action: { [string]: any }): boolean
	local kind = action.type
	if kind == "place" then
		return action.code ~= nil
	end
	return type(kind) == "string" and OPTIMISTIC[kind] == true
end

-- The server's answer as a clean Outcome, or nil if it is not one (Net returns nil for a dropped call).
local function readOutcome(answer: any): Game.Outcome?
	if type(answer) ~= "table" or type(answer.ok) ~= "boolean" then
		return nil
	end
	return {
		ok = answer.ok,
		reason = if type(answer.reason) == "string" then answer.reason else nil,
		cost = if Guard.isFiniteNumber(answer.cost) then answer.cost else nil,
	}
end

-- Sends the action through the Act remote and yields until the answer or REPLY_SECONDS, whichever is first.
-- Returns nil when there was no answer in time or the call failed.
local function invokeAct(action: { [string]: any }): any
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
		local ok, answer = pcall(Net.invokeServer, "Act", action)
		finish(if ok then answer else nil)
	end)
	task.delay(REPLY_SECONDS, finish, nil)
	return coroutine.yield()
end

-- The last waiting act got its answer and a `data` was kept meanwhile (see the header).
local function settleAfterWait()
	local data, current = newestData, mirror
	if onlyAcceptedEdits and data ~= nil and current ~= nil and data.layout ~= current.data.layout then
		local seen = rebuilds
		task.delay(SETTLE_SECONDS, function()
			if rebuilds == seen and pendingActs == 0 then
				rebuild()
			end
		end)
		return
	end
	rebuild()
end

-- Yields until the server answers (rules S1 to S5). Returns the server's Outcome, or
-- { ok = false, reason = "no_reply" } when there is none.
function SessionController.act(action: { [string]: any }): Game.Outcome
	local applied = false
	local session = mirror
	if session ~= nil and type(action) == "table" and isOptimistic(action) then
		-- S1. Game.dispatch leaves the session untouched when it refuses.
		local early = Game.dispatch(session, action, math.floor(Workspace:GetServerTimeNow()))
		if early.ok then
			applied = true
			SessionController.changed:fire(session)
		end
	end

	if pendingActs == 0 then
		keptWhileWaiting = false
		onlyAcceptedEdits = true
	end
	pendingActs += 1
	local noReply: Game.Outcome = { ok = false, reason = "no_reply" }
	local outcome = readOutcome(invokeAct(action)) or noReply
	pendingActs -= 1

	if not (applied and outcome.ok) then
		onlyAcceptedEdits = false
	end
	if applied and not outcome.ok then
		-- S5: undo the early edit now, whatever else is still waiting.
		keptWhileWaiting = false
		rebuild()
	elseif pendingActs == 0 and keptWhileWaiting then
		keptWhileWaiting = false
		settleAfterWait()
	end
	return outcome
end

-- Always false in the Toy, which has no passes.
function SessionController.owns(passKey: string): boolean
	return false
end

return SessionController
