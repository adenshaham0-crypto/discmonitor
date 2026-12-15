--!strict
-- SessionController: the client's mirror of the server's Game.Session for the local player.
--
-- Yard Toy Contract 4.5 (D50). The mirror is Game.open on a deep copy of the newest `data` the server sent, so
-- prices, the beam and the rate on screen come from the same code the server enforces. Glow on screen is moved
-- forward between the server's samples by GlowClock, against the server's clock (Workspace:GetServerTimeNow).
--
-- Rule S4: while an `act` waits for its answer, an arriving `data` is kept but the mirror is not rebuilt. In
-- chunk 1 nothing can be waiting, because `act` is chunk 2, so every `data` rebuilds the mirror at once.
--
-- Built in chunk 1: init, start, session, changed, plotChanged, glow, lifetimeGlow, plot, owns.
-- Chunk 2: act, with rules S1 to S5.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Game = require(ReplicatedStorage.Shared.Logic.Game)
local GlowClock = require(ReplicatedStorage.Shared.Logic.GlowClock)
local Guard = require(ReplicatedStorage.Shared.Util.Guard)
local PlotGrid = require(ReplicatedStorage.Shared.World.PlotGrid)
local Signal = require(ReplicatedStorage.Shared.Util.Signal)
local TableUtil = require(ReplicatedStorage.Shared.Util.TableUtil)

local StateController = require(script.Parent.StateController)

-- How long to wait for the plot model after the `plot` key names it. The server builds a plot before it
-- sends the key, so this only runs out if something is broken.
local PLOT_WAIT_SECONDS = 30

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
-- Acts waiting for the server's answer (rule S4). Raised and lowered by `act` from chunk 2.
local pendingActs = 0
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

-- Yields. Chunk 2 (rules S1 to S5).
function SessionController.act(action: { [string]: any }): Game.Outcome
	error("not implemented: SessionController.act (Yard Toy chunk 2)")
end

-- Always false in the Toy, which has no passes.
function SessionController.owns(passKey: string): boolean
	return false
end

return SessionController
