--!strict
-- OnboardingController: asks Onboarding.cue what the first minute should point at, and has YardRenderer draw it.
--
-- Polish pass 1 (D57, build/polish/spec.md 3.4 and 4.6). Twice a second, on Heartbeat, in home mode only, it builds
-- the cue's context (t: seconds since start; idle: seconds since the last UserInputService.InputBegan; glow and
-- lifetimeGlow from SessionController) and calls Onboarding.cue on the mirror session. When the cue's id|x|y|o
-- changes it calls YardRenderer.setCue, which draws `Client/Ghost`. In round mode the cue is nil, at once on the mode
-- change and on every poll. A new mirror session (SessionController.changed) also polls at once, so the ghost leaves
-- with the tap that fills its tile. There are no words anywhere (U6): the hint is the ghost piece and its pulsing ring.
--
-- The hold hint (Onboarding.HOLD_PIECE: hold this mirror, then Pick up). YardRenderer draws the ring on the tile; on
-- every poll this also projects the tile's centre (on the tile tops, YardView.PLANE_Y) to the screen with
-- Camera:WorldToScreenPoint, which gives GUI pixels, the space of InputObject.Position, and hands it to HoldRing.hint,
-- which places the Ring by the Touch overlay's AbsolutePosition and AbsoluteSize as it places a real press (one
-- space end to end). The hint is cleared when the cue changes, on every press (BuildController.pressChanged with a
-- Press), in round mode, while the cued mirror is selected (the hold is done; Pick up is next), and when the tile is
-- not on screen; the next poll brings it back while the cue still asks for it.
--
-- Nothing here touches a player, the camera or input when the module is required; init and start are idempotent and
-- never throw, and nothing waits for SessionController or the plot: a poll without them shows no cue.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Onboarding = require(ReplicatedStorage.Shared.Logic.Onboarding)
local YardBlueprint = require(ReplicatedStorage.Shared.World.YardBlueprint)
local YardView = require(ReplicatedStorage.Shared.World.YardView)

local BuildController = require(script.Parent.BuildController)
local RoundController = require(script.Parent.RoundController)
local SessionController = require(script.Parent.SessionController)
local YardRenderer = require(script.Parent.YardRenderer)
local HoldRing = require(script.Parent.Parent.UI.HoldRing)
local Kit = require(script.Parent.Parent.UI.Kit)

-- Seconds between two polls (2 Hz).
local POLL_SECONDS = 0.5

local OnboardingController = {}

local initialized = false
local started = false
-- os.clock() at start (t = 0), at the newest input, and at the newest poll.
local startedAt = 0
local lastInput = 0
local lastPoll = -math.huge
-- The cue last handed to YardRenderer.setCue, and its id|x|y|o.
local current: Onboarding.Cue? = nil
local currentKey = ""

local function keyOf(cue: Onboarding.Cue?): string
	if cue == nil then
		return ""
	end
	return `{cue.id}|{tostring(cue.x)}|{tostring(cue.y)}|{tostring(cue.o)}`
end

local function context(now: number): Onboarding.Context
	local okGlow, glow = pcall(SessionController.glow)
	local okLifetime, lifetime = pcall(SessionController.lifetimeGlow)
	return {
		t = now - startedAt,
		idle = now - lastInput,
		glow = if okGlow and type(glow) == "number" then glow else 0,
		lifetimeGlow = if okLifetime and type(lifetime) == "number" then lifetime else 0,
	}
end

-- The cue for now: nil in round mode or before the mirror session exists.
local function cueNow(now: number): Onboarding.Cue?
	if RoundController.mode() == "round" then
		return nil
	end
	local session = SessionController.session()
	if session == nil then
		return nil
	end
	local ok, cue = pcall(Onboarding.cue, session, context(now))
	return if ok then cue else nil
end

-- The centre of tile (x, y) on the local player's plot in GUI pixels (Camera:WorldToScreenPoint), or nil when there
-- is no camera or plot, or the point is not on screen.
local function tileScreen(x: number, y: number): (number?, number?)
	local ok, sx, sy = pcall(function(): (number?, number?)
		local camera = Workspace.CurrentCamera
		local plot = SessionController.plot()
		if camera == nil or plot == nil then
			return nil, nil
		end
		local wx, wz = YardBlueprint.tileCenter(x, y)
		local point = YardRenderer.origin(plot) * Vector3.new(wx, YardView.PLANE_Y, wz)
		local screen, onScreen = camera:WorldToScreenPoint(point)
		if not onScreen then
			return nil, nil
		end
		return screen.X, screen.Y
	end)
	if ok then
		return sx, sy
	end
	return nil, nil
end

-- The hold hint for `cue`: HoldRing.hint on the cued mirror for a holdPiece cue (see the header), cleared otherwise.
local function driveHint(cue: Onboarding.Cue?)
	if cue == nil or cue.id ~= Onboarding.HOLD_PIECE or RoundController.mode() == "round" then
		HoldRing.clearHint()
		return
	end
	local x, y = cue.x, cue.y
	if x == nil or y == nil then
		HoldRing.clearHint()
		return
	end
	local selectedX, selectedY = BuildController.selection()
	local sx, sy = tileScreen(x, y)
	if sx == nil or sy == nil or (selectedX == x and selectedY == y) then
		HoldRing.clearHint()
		return
	end
	HoldRing.hint(sx, sy)
end

local function update()
	local now = os.clock()
	lastPoll = now
	local cue = cueNow(now)
	local key = keyOf(cue)
	if key ~= currentKey then
		current, currentKey = cue, key
		pcall(HoldRing.clearHint)
		pcall(YardRenderer.setCue, cue)
	end
	pcall(driveHint, cue)
end

local function onHeartbeat()
	if os.clock() - lastPoll >= POLL_SECONDS then
		update()
	end
end

-- Starts the idle clock (every UserInputService.InputBegan resets it).
function OnboardingController.init()
	if initialized then
		return
	end
	initialized = true
	lastInput = os.clock()
	Kit.connect(UserInputService, "InputBegan", function()
		lastInput = os.clock()
	end)
end

-- Starts the clock of `t`, polls once now, then twice a second on Heartbeat. A mode change polls at once, and so
-- does a new mirror session: the tap that places the first mirror removes the ghost in the same frame that draws the
-- mirror, instead of up to a poll later (the ghost has the mirror's own shape, and the two would overlap). Every
-- press clears the hold hint at once.
function OnboardingController.start()
	if started then
		return
	end
	started = true
	OnboardingController.init()
	startedAt = os.clock()
	RoundController.modeChanged:connect(function()
		update()
	end)
	SessionController.changed:connect(function()
		update()
	end)
	BuildController.pressChanged:connect(function(press: BuildController.Press?)
		if press ~= nil then
			pcall(HoldRing.clearHint)
		end
	end)
	Kit.connect(RunService, "Heartbeat", onHeartbeat)
	update()
end

-- The cue on screen now (a copy), or nil.
function OnboardingController.cue(): Onboarding.Cue?
	local cue = current
	return if cue ~= nil then table.clone(cue) else nil
end

return OnboardingController
