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
-- Nothing here touches a player, the camera or input when the module is required; init and start are idempotent and
-- never throw, and nothing waits for SessionController or the plot: a poll without them shows no cue.

local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Onboarding = require(ReplicatedStorage.Shared.Logic.Onboarding)

local RoundController = require(script.Parent.RoundController)
local SessionController = require(script.Parent.SessionController)
local YardRenderer = require(script.Parent.YardRenderer)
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

local function update()
	local now = os.clock()
	lastPoll = now
	local cue = cueNow(now)
	local key = keyOf(cue)
	if key == currentKey then
		return
	end
	current, currentKey = cue, key
	pcall(YardRenderer.setCue, cue)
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
-- mirror, instead of up to a poll later (the ghost has the mirror's own shape, and the two would overlap).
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
	Kit.connect(RunService, "Heartbeat", onHeartbeat)
	update()
end

-- The cue on screen now (a copy), or nil.
function OnboardingController.cue(): Onboarding.Cue?
	local cue = current
	return if cue ~= nil then table.clone(cue) else nil
end

return OnboardingController
