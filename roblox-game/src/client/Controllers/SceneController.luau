--!strict
-- SceneController: the light, the post stack, the scenery around the local plot and the quality tier, all on this
-- device only (build/polish/spec.md 2.2, 2.3, 3.1, 6 and D57).
--
--   init()   the Lighting values of section 2.2 (Brightness, the environment scales, exposure, ColorShift_Top) and
--            three children of Lighting: GlowyardBloom, GlowyardGrade and, on medium and high, GlowyardAtmosphere. No
--            Sky and no depth of field. ClockTime, Ambient, GlobalShadows, Technology, LightingStyle,
--            PrioritizeLightingQuality and FogEnd are never written: the place file owns them, and compareLighting
--            reads the first three. Nor is OutdoorAmbient: with GlobalShadows false the engine ignores it and lights
--            everything with Ambient (spec 12.2, R5). It picks the starting tier,
--            Quality.initial(UserInputService.TouchEnabled, the player's SavedQualityLevel), and writes it to the
--            LocalPlayer attribute GlowyardTier, which DressController reads.
--   start()  builds the plot's Scenery model (Scenery.build through BlueprintBuilder, into plot.Client) as soon as
--            the plot and the session exist, and again when the plot, the yard size or the tier changes; hangs the
--            drift ParticleEmitter on its Drift part; tweens the grade's tint to arena violet in a round and back at
--            home; and runs the governor: every Heartbeat feeds Quality.sample, which steps the tier down (never up)
--            when the phone cannot hold the tier's floor. A long pause (an app switch) counts as one slow frame.
--   setTier(tier, why)  rebuilds the scenery and the post stack for `tier`, writes the attribute, fires tierChanged
--            and logs one line. The governor calls it with why = "governor"; checks may call it too.
--
-- The log line, a warn because Roblox keeps only Warning and Error lines in the logs session.sh reads:
--   [Glowyard] SCENE tier=<tier> why=<initial|governor|...> fps=<0, or the governor's average> scenery=<parts>
--     lighting=<style>/<hq>
-- (one line). style is Lighting.LightingStyle.Name and hq is tostring(Lighting.PrioritizeLightingQuality), each read
-- in a pcall and '?' when the read fails, so the logs show the lighting properties this client loaded from the place
-- file (it sets Realistic and true, next to Technology Future). They are a preference, not the shading path: the
-- renderer may still scale shadows and shaders down at low quality levels or on devices that cannot draw them, and
-- the field reads the same. Technology itself is never read: it is RobloxScriptSecurity, and a script's read throws.
-- The first scenery build prints why=initial once; every setTier prints one line. Nothing else here prints. The
-- Heartbeat work is Quality.sample plus a constant-time running sum that gives the average a step was judged on.
--
-- Only the local plot gets scenery: other players' plots show their Base, as the Toy has always drawn them. The old
-- Scenery is destroyed and the new one parented with no yield in between, so the two are never both on screen and
-- there is never more than one. A Base rebuild (round entry and exit) touches only plot.Base, so the Scenery stays.
--
-- Safe to require anywhere: nothing here touches the local player, the camera, UserSettings or Lighting until init
-- or start. Both are idempotent. Every engine call a stand-in may lack goes through pcall or Kit.connect, and no
-- handler throws: a failure leaves the scene as it was.

local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local BlueprintBuilder = require(ReplicatedStorage.Shared.World.BlueprintBuilder)
local Game = require(ReplicatedStorage.Shared.Logic.Game)
local Palette = require(ReplicatedStorage.Shared.Config.Palette)
local Quality = require(ReplicatedStorage.Shared.Logic.Quality)
local Scenery = require(ReplicatedStorage.Shared.World.Scenery)
local Signal = require(ReplicatedStorage.Shared.Util.Signal)

local Kit = require(script.Parent.Parent.UI.Kit)
local Theme = require(script.Parent.Parent.UI.Theme)
local RoundController = require(script.Parent.RoundController)
local SessionController = require(script.Parent.SessionController)
local YardRenderer = require(script.Parent.YardRenderer)

local CLIENT_FOLDER = "Client"
local SCENERY_NAME = "Scenery"
local DRIFT_NAME = "Drift"
local BLOOM_NAME = "GlowyardBloom"
local GRADE_NAME = "GlowyardGrade"
local ATMOSPHERE_NAME = "GlowyardAtmosphere"
local TIER_ATTRIBUTE = "GlowyardTier"
-- Seconds the grade's tint takes to swap between home and round.
local GRADE_SECONDS = 0.6
-- The longest frame the governor judges as it is, in seconds (4 fps). Why the cap: an app switch must not step the
-- tier down. A longer Heartbeat step is a pause, not a frame rate (the app sent to the background, a locked screen,
-- a window drag, a load stall), and is judged as this long: Quality.sample averages over time, so one raw 3 s frame
-- among 149 frames at 60 fps reads 27 fps and would step a phone down for the rest of the session, where section 6
-- asks for 5 s and 150 frames below the floor. A device that really runs this slowly still reads under every floor
-- and steps. (Lead decision after pass 1: build/polish/spec.md section 12.)
local PAUSE_FRAME = 0.25

local SceneController = {}

-- fire(tier) after every setTier, the governor's steps included.
SceneController.tierChanged = Signal.new() :: Signal.Signal<Quality.Tier>

local initialized = false
local started = false
local currentTier: Quality.Tier = "medium"
local governor: Quality.Governor? = nil
-- The governor's average fps for the next setTier line; 0 for any other caller.
local pendingFps = 0
-- Whether the first scenery build has been logged (why=initial), or a setTier line came first.
local announced = false

local scenery: Model? = nil
-- What the current scenery was built for.
local builtPlot: Model? = nil
local builtSize: number? = nil
local builtTier: Quality.Tier? = nil

local function params(): Quality.Params
	return Quality.PARAMS[currentTier]
end

local function set(instance: Instance, property: string, value: any)
	pcall(function()
		(instance :: any)[property] = value
	end)
end

-- The child of Lighting named `name`, of `className`, made if missing.
local function effect(className: string, name: string): Instance?
	local ok, found = pcall(function(): Instance?
		local existing = Lighting:FindFirstChild(name)
		if existing ~= nil and existing.ClassName == className then
			return existing
		end
		local made = Instance.new(className)
		made.Name = name
		made.Parent = Lighting
		return made
	end)
	return if ok then found else nil
end

local function gradeTint(mode: string): Color3
	return Theme.rgb(if mode == "round" then Palette.gradeTintRound else Palette.gradeTint)
end

-- Section 2.2's Lighting values. Never ClockTime, Ambient, GlobalShadows, Technology, LightingStyle,
-- PrioritizeLightingQuality or FogEnd, and no OutdoorAmbient (ignored with GlobalShadows false; spec 12.2, R5).
local function applyLighting()
	set(Lighting, "Brightness", 1.5)
	set(Lighting, "EnvironmentDiffuseScale", 0.3)
	set(Lighting, "EnvironmentSpecularScale", 0.8)
	set(Lighting, "ExposureCompensation", 0.1)
	set(Lighting, "ColorShift_Top", Theme.rgb(Palette.moonShift))
end

-- The post stack for the current tier: bloom size, the grade, and the atmosphere on medium and high only. The
-- grade's tint is left alone once made: the mode owns it.
local function applyPost()
	local tier = params()
	local bloom = effect("BloomEffect", BLOOM_NAME)
	if bloom ~= nil then
		set(bloom, "Intensity", 1.0)
		set(bloom, "Threshold", 0.9)
		set(bloom, "Size", tier.bloomSize)
	end

	local hadGrade = Lighting:FindFirstChild(GRADE_NAME) ~= nil
	local grade = effect("ColorCorrectionEffect", GRADE_NAME)
	if grade ~= nil then
		set(grade, "Brightness", -0.03)
		set(grade, "Contrast", 0.16)
		set(grade, "Saturation", 0.12)
		if not hadGrade then
			set(grade, "TintColor", gradeTint(RoundController.mode()))
		end
	end

	if tier.atmosphere then
		local atmosphere = effect("Atmosphere", ATMOSPHERE_NAME)
		if atmosphere ~= nil then
			set(atmosphere, "Density", 0.36)
			set(atmosphere, "Offset", 0)
			set(atmosphere, "Color", Theme.rgb(Palette.haze))
			set(atmosphere, "Decay", Theme.rgb(Palette.hazeDecay))
			set(atmosphere, "Glare", 0)
			set(atmosphere, "Haze", 1.4)
		end
	else
		pcall(function()
			for _, child in Lighting:GetChildren() do
				if child.Name == ATMOSPHERE_NAME then
					child:Destroy()
				end
			end
		end)
	end
end

local function writeAttribute()
	pcall(function()
		Players.LocalPlayer:SetAttribute(TIER_ATTRIBUTE, currentTier)
	end)
end

-- The drift motes (section 2.3): glint to beam specks drifting through a box above the island.
local function addDrift(model: Model, rate: number)
	pcall(function()
		local part = model:FindFirstChild(DRIFT_NAME)
		if part == nil or not part:IsA("BasePart") then
			return
		end
		local emitter = Instance.new("ParticleEmitter")
		emitter.Name = DRIFT_NAME
		set(emitter, "Shape", Enum.ParticleEmitterShape.Box)
		set(emitter, "ShapeStyle", Enum.ParticleEmitterShapeStyle.Volume)
		set(emitter, "Rate", rate)
		set(emitter, "Lifetime", NumberRange.new(6, 9))
		set(emitter, "Speed", NumberRange.new(0.4, 1.0))
		set(emitter, "SpreadAngle", Vector2.new(180, 180))
		set(emitter, "Drag", 0.5)
		set(
			emitter,
			"Size",
			NumberSequence.new({
				NumberSequenceKeypoint.new(0, 0),
				NumberSequenceKeypoint.new(0.2, 0.22),
				NumberSequenceKeypoint.new(0.8, 0.22),
				NumberSequenceKeypoint.new(1, 0),
			})
		)
		set(
			emitter,
			"Transparency",
			NumberSequence.new({
				NumberSequenceKeypoint.new(0, 1),
				NumberSequenceKeypoint.new(0.2, 0.2),
				NumberSequenceKeypoint.new(0.8, 0.2),
				NumberSequenceKeypoint.new(1, 1),
			})
		)
		-- Explicit keypoints: the same as ColorSequence.new(glint, beam) in Roblox, but Lune 0.10's two-colour
		-- constructor puts the first colour at both ends, so the stand-in would not show the beam end.
		set(
			emitter,
			"Color",
			ColorSequence.new({
				ColorSequenceKeypoint.new(0, Theme.rgb(Palette.glint)),
				ColorSequenceKeypoint.new(1, Theme.rgb(Palette.beam)),
			})
		)
		set(emitter, "LightEmission", 1)
		set(emitter, "LightInfluence", 0)
		emitter.Parent = part
	end)
end

local function alive(model: Model?, plot: Model): boolean
	if model == nil then
		return false
	end
	local ok, inside = pcall(function(): boolean
		return model:IsDescendantOf(plot)
	end)
	return ok and inside
end

-- Destroys the current scenery, and any stray Scenery in `plot`'s Client folder.
local function clear(plot: Model?)
	local old = scenery
	scenery, builtPlot, builtSize, builtTier = nil, nil, nil, nil
	pcall(function()
		if old ~= nil then
			old:Destroy()
		end
		local folder = if plot ~= nil then plot:FindFirstChild(CLIENT_FOLDER) else nil
		if folder ~= nil then
			for _, child in folder:GetChildren() do
				if child.Name == SCENERY_NAME then
					child:Destroy()
				end
			end
		end
	end)
end

local function folderFor(plot: Model): Instance
	local existing = plot:FindFirstChild(CLIENT_FOLDER)
	if existing ~= nil and existing:IsA("Folder") then
		return existing
	end
	local folder = Instance.new("Folder")
	folder.Name = CLIENT_FOLDER
	folder.Parent = plot
	return folder
end

-- Builds the scenery for the local plot, unless the current one already fits (same plot, size and tier, still in
-- the plot) and `force` is false. Returns the number of parts built, or nil when nothing was built.
local function build(force: boolean): number?
	local plot = SessionController.plot()
	local session: Game.Session? = SessionController.session()
	if plot == nil then
		clear(builtPlot)
		return nil
	end
	if session == nil then
		return nil
	end
	local size = session.data.yardSize
	if not force and builtPlot == plot and builtSize == size and builtTier == currentTier and alive(scenery, plot) then
		return nil
	end

	local tier = params()
	local blueprint = Scenery.build(size, tier)
	-- No yield from the destroy to the parenting: BlueprintBuilder.build parents the finished model last.
	local ok, model = pcall(function(): Model
		local origin = YardRenderer.origin(plot)
		local folder = folderFor(plot)
		clear(builtPlot)
		clear(plot)
		return BlueprintBuilder.build(blueprint, origin, folder, { name = SCENERY_NAME })
	end)
	if not ok then
		return nil
	end
	scenery, builtPlot, builtSize, builtTier = model, plot, size, currentTier
	if tier.drift > 0 then
		addDrift(model, tier.drift)
	end
	return #blueprint.parts
end

-- The SCENE line's lighting field: LightingStyle's name and PrioritizeLightingQuality, '?' for either read that fails.
-- Never Technology (RobloxScriptSecurity: a script's read throws).
local function lightingField(): string
	local okStyle, style = pcall(function(): string
		return Lighting.LightingStyle.Name
	end)
	local okHq, hq = pcall(function(): string
		return tostring(Lighting.PrioritizeLightingQuality)
	end)
	return `{if okStyle then style else "?"}/{if okHq then hq else "?"}`
end

-- fps is the governor's window average to one decimal (a step at 29.96 must not read "fps=30" next to a floor of
-- 30), and a plain 0 for every other line.
local function line(why: string, fps: number, parts: number)
	local shown = if fps > 0 then string.format("%.1f", fps) else "0"
	warn(`[Glowyard] SCENE tier={currentTier} why={why} fps={shown} scenery={parts} lighting={lightingField()}`)
end

-- Rebuilds when the plot, the yard size or the tier no longer match. The first build is logged as why=initial.
local function refresh()
	local parts = build(false)
	if parts ~= nil and not announced then
		announced = true
		line("initial", 0, parts)
	end
end

-- A running copy of the governor's window (Quality.sample's rule: every frame of the last WINDOW seconds, never fewer
-- than the last MIN_FRAMES), so a step's SCENE line can give the average fps the governor judged without walking the
-- window every frame. Two arrays from `head` to `tail`; the dropped front is compacted now and then.
local COMPACT_AT = 4096
local frameTimes: { number } = {}
local frameDts: { number } = {}
local head, tail, windowSum = 1, 0, 0

local function resetWindow()
	frameTimes, frameDts = {}, {}
	head, tail, windowSum = 1, 0, 0
end

-- Adds one frame and returns the window's average fps, as Quality.sample is about to judge it.
local function addFrame(dt: number, now: number): number
	tail += 1
	frameTimes[tail], frameDts[tail] = now, dt
	windowSum += dt
	local cutoff = now - Quality.WINDOW
	while tail - head + 1 > Quality.MIN_FRAMES and frameTimes[head] < cutoff do
		windowSum -= frameDts[head]
		frameTimes[head], frameDts[head] = nil :: any, nil :: any
		head += 1
	end
	if head > COMPACT_AT then
		local times, dts = table.move(frameTimes, head, tail, 1, {}), table.move(frameDts, head, tail, 1, {})
		frameTimes, frameDts = times, dts
		tail -= head - 1
		head = 1
	end
	return if windowSum > 0 then (tail - head + 1) / windowSum else 0
end

local function onHeartbeat(dt: number)
	local g = governor
	-- The frames Quality.sample ignores are not counted here either.
	if g == nil or type(dt) ~= "number" or not (dt > 0) or dt == math.huge then
		return
	end
	local now = os.clock()
	-- A pause is judged as one PAUSE_FRAME, here and in the running copy, so the SCENE line gives what was judged.
	local judged = math.min(dt, PAUSE_FRAME)
	local fps = addFrame(judged, now)
	local tier, changed = Quality.sample(g, judged, now)
	if changed then
		pendingFps = fps
		SceneController.setTier(tier, "governor")
	end
end

local function onMode(mode: string)
	pcall(function()
		local grade = Lighting:FindFirstChild(GRADE_NAME)
		if grade ~= nil then
			Kit.tween(grade, GRADE_SECONDS, { TintColor = gradeTint(mode) })
		end
	end)
end

-- Lighting, the post stack and the starting tier (section 2.2 and 3.1). Client only; idempotent.
function SceneController.init()
	if initialized then
		return
	end
	local okSide, isClient = pcall(function(): boolean
		return RunService:IsClient()
	end)
	if okSide and not isClient then
		return
	end
	initialized = true

	local okTouch, touch = pcall(function(): boolean
		return UserInputService.TouchEnabled == true
	end)
	local okSaved, saved = pcall(function(): number
		local level = UserSettings():GetService("UserGameSettings").SavedQualityLevel.Value
		return if type(level) == "number" then level else 0
	end)
	currentTier = Quality.initial(okTouch and touch, if okSaved then saved else 0)
	writeAttribute()
	applyLighting()
	applyPost()
end

-- The scenery, the grade on mode changes and the governor. Needs SessionController, RoundController and
-- YardRenderer's origin; any start order works. Idempotent.
function SceneController.start()
	if started then
		return
	end
	SceneController.init()
	if not initialized then
		return
	end
	started = true

	SessionController.plotChanged:connect(function()
		pcall(refresh)
	end)
	SessionController.changed:connect(function()
		pcall(refresh)
	end)
	RoundController.modeChanged:connect(onMode)
	-- The grade starts at the tint of the mode the game is in now.
	pcall(function()
		local grade = Lighting:FindFirstChild(GRADE_NAME)
		if grade ~= nil then
			(grade :: any).TintColor = gradeTint(RoundController.mode())
		end
	end)

	governor = Quality.newGovernor(currentTier, os.clock())
	resetWindow()
	Kit.connect(RunService, "Heartbeat", function(dt: any)
		pcall(onHeartbeat, dt)
	end)

	pcall(refresh)
end

function SceneController.tier(): Quality.Tier
	return currentTier
end

-- The local plot's Scenery model, or nil before the first build or after the plot is gone.
function SceneController.scenery(): Model?
	local model, plot = scenery, builtPlot
	if model ~= nil and plot ~= nil and alive(model, plot) then
		return model
	end
	return nil
end

-- Switches to `tier`: the scenery and the post stack are rebuilt, the attribute written, tierChanged fired and one
-- SCENE line logged. An unknown tier is ignored.
function SceneController.setTier(tier: Quality.Tier, why: string)
	if Quality.PARAMS[tier] == nil then
		return
	end
	local fps = pendingFps
	pendingFps = 0
	currentTier = tier
	if governor ~= nil then
		-- A fresh window and cooldown at the new tier.
		governor = Quality.newGovernor(tier, os.clock())
		resetWindow()
	end
	pcall(applyPost)
	local okBuild, parts = pcall(build, true)
	local count = if okBuild and parts ~= nil then parts else 0
	if count > 0 then
		announced = true
	end
	writeAttribute()
	SceneController.tierChanged:fire(tier)
	line(tostring(why), fps, count)
end

return SceneController
