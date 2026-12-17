--!strict
-- FxController: the crystal-lit moments on this client (build/polish/spec.md 2.5, 3.2 and 6, D57).
--
-- On every YardRenderer.drawn it takes FxModel.snapshot of the mirror session (and RoundController's mode), diffs it
-- with the snapshot of the drawing before, stores it, and plays the events. start() takes the first snapshot at once,
-- with no effects, so only edits celebrate; a swap (a new seed, size or mode) plays nothing, since the Fade cover
-- hides it. On modeChanged the stored snapshot takes the new mode (the mode and the data arrive in either order), so
-- the first edit after a round still celebrates.
--   * The causality beat: the beam appears to regrow from the first changed segment. New Beam_n bars (with their
--     BeamEnd_n caps) and their sleeves are held dark (LocalTransparencyModifier 1, Enabled false) until the head
--     reaches their start; a task.delay(maxDelay + 0.1) guard always reveals everything. A client may set only
--     LocalTransparencyModifier on a Beam bar, and nothing is ever parented into Client.Pieces or Client.Beam.
--   * Ignition, per newly lit crystal, when the head arrives: a burst from the shared `Burst` emitter (on the hidden
--     `FxEmitter` part in Client/Fx) at the crystal's top; an `IgniteRing` disc that widens and fades (at most 8 at
--     once); the Core light pulses 0 -> 3.2 -> 1.2, then breathes again (DressController.relight: the Dress owns the
--     loop, so any rebuild stops it, a tier change too); the chime, rising in pitch along a chain; and sun-dots (3 per
--     crystal, at most 12 per edit) that fly on an arc from the crystal to the Hud's Glow (Points in a round), where
--     the first arrival pops it and plays `coins` (at most every 0.5 s). Both ends of the flight are measured in the
--     GUI space against the Fx overlay's AbsolutePosition and AbsoluteSize (the start from
--     Camera:WorldToScreenPoint), not scaled by Camera.ViewportSize, which is the device safe area and not the
--     full-screen overlay. Reduced motion: no dots and no pop, the `coins` still sounds.
--   * placed: `place` (`buy` for a crystal) and a small trim burst; flipped: `flip` (the dress rebuild restarts the
--     mirror's glint, whose first sweep starts at once); removed: `pickup` and a small burst; upgraded: `buy` and the
--     ignition burst without the chime; unlit and swap: nothing.
-- No Lua runs per frame here: timing is task.delay, motion is Kit.animate (one shared lazy Heartbeat) and Kit.tween.
-- Every handler is guarded: a failure is swallowed, never thrown into a Signal. Requiring this module touches no
-- player, camera or PlayerGui.
--
-- API: init, start, lastEvents().
--
-- Kept from the skeleton, as a note for later chunks (nothing sends these yet): moments the server will announce
-- through an Fx remote, Fx(kind: string, payload: table?):
--   "starCaught" { plot: number, x: number, y: number, charged: boolean, gain: number }   sent to everyone
--   "auroraStart" { ends: number }                                                       server time
--   "sunrise" { plot: number }
--   "species" { id: number }                                                             owner only
-- "auroraStart" is an event, so a client that joins during an Aurora has only the Beacon's AuroraEnds attribute to
-- go by.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local BlueprintBuilder = require(ReplicatedStorage.Shared.World.BlueprintBuilder)
local FxModel = require(ReplicatedStorage.Shared.Logic.FxModel)
local Palette = require(ReplicatedStorage.Shared.Config.Palette)
local Quality = require(ReplicatedStorage.Shared.Logic.Quality)
local Sounds = require(ReplicatedStorage.Shared.Config.Sounds)
local YardBlueprint = require(ReplicatedStorage.Shared.World.YardBlueprint)

local Kit = require(script.Parent.Parent.UI.Kit)
local Theme = require(script.Parent.Parent.UI.Theme)
local DressController = require(script.Parent.DressController)
local RoundController = require(script.Parent.RoundController)
local SessionController = require(script.Parent.SessionController)
local YardRenderer = require(script.Parent.YardRenderer)

local CLIENT_FOLDER = "Client"
local FX_FOLDER = "Fx"
local OVERLAY_NAME = "Fx"
local TIER_ATTRIBUTE = "GlowyardTier"

-- The regrow's guard, after the last start.
local REVEAL_GUARD = 0.1
-- The shared burst emitter (spec 2.5).
local BURST_SIZE = 0.5
local BURST_SPEED = { 8, 14 }
local BURST_LIFETIME = { 0.4, 0.7 }
local BURST_SPREAD = 180
local BURST_DRAG = 4
-- Particles of the small burst on a placed or removed piece, and the height it leaves the tile at.
local EDIT_EMIT = 6
local EDIT_EMIT_Y = 2
-- A crystal's top when its caps cannot be found, above its tile.
local CRYSTAL_TOP_FALLBACK = 4
-- IgniteRing: a Neon disc just above the halo, 2 to 7 studs across, 0.2 to 1 transparent, in 0.45 s.
local RING_FROM, RING_TO = 2, 7
local RING_FADE_FROM = 0.2
local RING_SECONDS = 0.45
local RING_THICKNESS = 0.06
local RING_Y = 0.3
local RING_MAX = 8
-- The Core light's pulse, then the breathing DressController gives it again (the pulse's tween takes the property
-- over).
local PULSE_PEAK, PULSE_IN = 3.2, 0.12
local PULSE_SETTLE, PULSE_OUT = 1.2, 0.5
-- Sun-dots.
local DOTS_PER_CRYSTAL = 3
local DOTS_MAX = 12
local DOT_HEIGHT = 0.018
local DOT_FLIGHT = 0.6
local DOT_STAGGER = 0.05
-- How far above the higher end the arc's control point rises, as a share of the screen height.
local ARC_LIFT = 0.15
local POP_SCALE = 1.15
local COINS_GAP = 0.5
-- Where the Glow and Points labels' centres are when their AbsolutePosition and AbsoluteSize cannot be read.
local GLOW_FALLBACK = { 0.09, 0.08 }
local POINTS_FALLBACK = { 0.09, 0.5 }

type Ring = { part: BasePart, cancel: () -> () }

local FxController = {}

local started = false
local previous: FxModel.Snapshot? = nil
local lastList: { FxModel.Event } = {}
local rings: { Ring } = {}
local lastCoins = -math.huge

-- Runs `fn` and swallows any failure: a Signal handler must never throw (spec 1.2).
local function guarded(fn: (...any) -> (), ...: any)
	pcall(fn, ...)
end

local function setProperty(instance: Instance, property: string, value: any)
	pcall(function()
		(instance :: any)[property] = value
	end)
end

local function readParams(): Quality.Params
	local ok, value = pcall(function(): any
		local player = Players.LocalPlayer
		return if player ~= nil then player:GetAttribute(TIER_ATTRIBUTE) else nil
	end)
	if ok and (value == "low" or value == "medium" or value == "high") then
		return Quality.PARAMS[value :: Quality.Tier]
	end
	return Quality.PARAMS.medium
end

local function childFolder(parent: Instance, name: string): Folder
	local existing = parent:FindFirstChild(name)
	if existing ~= nil and existing:IsA("Folder") then
		return existing
	end
	local folder = Instance.new("Folder")
	folder.Name = name
	folder.Parent = parent
	return folder
end

local function fxFolder(plot: Model): Folder
	return childFolder(childFolder(plot, CLIENT_FOLDER), FX_FOLDER)
end

-- The `Fx` overlay in the local PlayerGui, made once.
local function overlay(): ScreenGui?
	local ok, screen = pcall(function(): ScreenGui?
		local player = Players.LocalPlayer
		local playerGui = if player ~= nil then player:FindFirstChild("PlayerGui") else nil
		if playerGui == nil then
			return nil
		end
		local existing = playerGui:FindFirstChild(OVERLAY_NAME)
		if existing ~= nil and existing:IsA("ScreenGui") then
			return existing
		end
		return Kit.overlay(OVERLAY_NAME, Theme.displayOrder.Fx, playerGui)
	end)
	return if ok then screen else nil
end

-- Bursts ------------------------------------------------------------------------------------------------------------

-- The shared Burst emitter on the hidden FxEmitter part in Client/Fx, made once per folder.
local function burstEmitter(plot: Model): ParticleEmitter?
	local fx = fxFolder(plot)
	local holder = fx:FindFirstChild("FxEmitter")
	if holder == nil or not holder:IsA("BasePart") then
		local part = BlueprintBuilder.createPart({
			shape = "Block",
			size = { 0.2, 0.2, 0.2 },
			pos = { 0, 0, 0 },
			color = Palette.beamFocused,
			transparency = 1,
			collide = false,
			shadow = false,
			name = "FxEmitter",
		}, YardRenderer.origin(plot))
		pcall(function()
			local burst = Instance.new("ParticleEmitter")
			burst.Name = "Burst"
			burst.Enabled = false
			burst.Size = NumberSequence.new({
				NumberSequenceKeypoint.new(0, BURST_SIZE),
				NumberSequenceKeypoint.new(1, 0),
			})
			burst.Speed = NumberRange.new(BURST_SPEED[1], BURST_SPEED[2])
			burst.Lifetime = NumberRange.new(BURST_LIFETIME[1], BURST_LIFETIME[2])
			burst.SpreadAngle = Vector2.new(BURST_SPREAD, BURST_SPREAD)
			burst.Drag = BURST_DRAG
			burst.LightEmission = 1
			burst.Parent = part
		end)
		part.Parent = fx
		holder = part
	end
	local burst = (holder :: Instance):FindFirstChild("Burst")
	return if burst ~= nil and burst:IsA("ParticleEmitter") then burst else nil
end

-- Moves the emitter to `at` and emits `count` particles from `color` to white.
local function emit(plot: Model, at: Vector3, color: Palette.Color, count: number)
	local burst = burstEmitter(plot)
	if burst == nil then
		return
	end
	local holder = burst.Parent
	if holder ~= nil then
		setProperty(holder, "CFrame", CFrame.new(at))
	end
	-- Colour bleed is accepted (lead decision, recorded in the vault): the one shared Burst emitter is recoloured
	-- before each Emit, so particles still alive from an earlier burst take the new colour.
	setProperty(burst, "Color", ColorSequence.new(Theme.rgb(color), Theme.white))
	pcall(function()
		burst:Emit(count)
	end)
end

-- The top of crystal (x, y): the highest cap of the dress, or a little above the tile.
local function crystalTop(plot: Model, x: number, y: number): Vector3
	local best: number? = nil
	local dress = DressController.dress()
	if dress ~= nil then
		local name = `Cap_{x}_{y}`
		for _, item in dress:GetChildren() do
			if item.Name == name and item:IsA("BasePart") then
				-- The cap's centre plus half its height: the top of a wedge leaning no more than a shard does.
				local ok, top = pcall(function(): number
					return item.CFrame.Y + item.Size.Y / 2
				end)
				if ok and (best == nil or top > best) then
					best = top
				end
			end
		end
	end
	local ground = YardRenderer.tileToWorld(plot, x, y)
	return Vector3.new(ground.X, best or (ground.Y + CRYSTAL_TOP_FALLBACK), ground.Z)
end

local function pieceSpot(plot: Model, event: FxModel.Event): Vector3
	return YardRenderer.tileToWorld(plot, event.x or 0, event.y or 0) + Vector3.new(0, EDIT_EMIT_Y, 0)
end

-- The ring --------------------------------------------------------------------------------------------------------------

local function ring(plot: Model, x: number, y: number, color: Palette.Color)
	while #rings >= RING_MAX do
		local oldest = table.remove(rings, 1) :: Ring
		oldest.cancel()
		pcall(function()
			oldest.part:Destroy()
		end)
	end
	local wx, wz = YardBlueprint.tileCenter(x, y)
	local part = BlueprintBuilder.createPart({
		shape = "Cylinder",
		size = { RING_THICKNESS, RING_FROM, RING_FROM },
		pos = { wx, RING_Y, wz },
		rot = { 0, 0, 90 },
		color = color,
		material = "Neon",
		transparency = RING_FADE_FROM,
		collide = false,
		shadow = false,
		name = "IgniteRing",
	}, YardRenderer.origin(plot))
	part.Parent = fxFolder(plot)
	local entry: Ring = {
		part = part,
		cancel = function() end,
	}
	table.insert(rings, entry)
	entry.cancel = Kit.animate(RING_SECONDS, function(alpha: number)
		local across = RING_FROM + (RING_TO - RING_FROM) * alpha
		part.Size = Vector3.new(RING_THICKNESS, across, across)
		part.Transparency = RING_FADE_FROM + (1 - RING_FADE_FROM) * alpha
	end, function()
		local at = table.find(rings, entry)
		if at ~= nil then
			table.remove(rings, at)
		end
		part:Destroy()
	end)
end

-- The Core light ------------------------------------------------------------------------------------------------------

-- 0 -> PULSE_PEAK -> PULSE_SETTLE, then the breathing again (a tween of a property cancels any loop on it). The
-- renewed loop is DressController's, so the Dress's next build stops it: a drawing, or a tier change, which rebuilds
-- the Dress with no drawing. DressController.relight does nothing once this light's Dress is gone.
local function pulse(x: number, y: number, key: number)
	local dress = DressController.dress()
	local core = if dress ~= nil then dress:FindFirstChild(`Core_{x}_{y}`) else nil
	local light = if core ~= nil then core:FindFirstChildOfClass("PointLight") else nil
	if core == nil or light == nil then
		return
	end
	local glow: PointLight = light
	setProperty(glow, "Brightness", 0)
	Kit.tween(glow, PULSE_IN, { Brightness = PULSE_PEAK })
	task.delay(PULSE_IN, function()
		Kit.tween(glow, PULSE_OUT, { Brightness = PULSE_SETTLE })
		task.delay(PULSE_OUT + Theme.motion.restGuard * 2, DressController.relight, glow, key)
	end)
end

-- Sun-dots --------------------------------------------------------------------------------------------------------------

-- The first arrival of a crystal's dots: the target pops and `coins` plays, at most every COINS_GAP seconds.
local function arrive(target: GuiObject?)
	local now = os.clock()
	if now - lastCoins < COINS_GAP then
		return
	end
	lastCoins = now
	if target ~= nil then
		Kit.pop(target, POP_SCALE)
	end
	Kit.playSound("coins")
end

-- The label the dots fly to (Glow at home, Points in a round) and its centre in the overlay's Scale.
local function hudTarget(screen: ScreenGui): (GuiObject?, number, number)
	local round = RoundController.mode() == "round"
	local fallback = if round then POINTS_FALLBACK else GLOW_FALLBACK
	local okFind, found = pcall(function(): GuiObject?
		local player = Players.LocalPlayer
		local playerGui = if player ~= nil then player:FindFirstChild("PlayerGui") else nil
		local hud = if playerGui ~= nil then playerGui:FindFirstChild("Hud") else nil
		local item = if hud ~= nil then hud:FindFirstChild(if round then "Points" else "Glow", true) else nil
		return if item ~= nil and item:IsA("GuiObject") then item else nil
	end)
	local target: GuiObject? = if okFind then found else nil
	if target == nil then
		return nil, fallback[1], fallback[2]
	end
	local okCentre, centre = pcall(function(): { number }?
		local position, size = (target :: any).AbsolutePosition, (target :: any).AbsoluteSize
		local corner, extent = (screen :: any).AbsolutePosition, (screen :: any).AbsoluteSize
		if size.X <= 0 or size.Y <= 0 or extent.X <= 0 or extent.Y <= 0 then
			return nil
		end
		return {
			(position.X + size.X / 2 - corner.X) / extent.X,
			(position.Y + size.Y / 2 - corner.Y) / extent.Y,
		}
	end)
	if okCentre and centre ~= nil then
		return target, centre[1], centre[2]
	end
	return target, fallback[1], fallback[2]
end

local function launchDot(screen: ScreenGui, from: { number }, to: { number }, target: GuiObject?, first: boolean)
	local dot = Kit.new("Frame", {
		Name = "Dot",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.fromScale(DOT_HEIGHT, DOT_HEIGHT),
		Position = UDim2.fromScale(from[1], from[2]),
		BackgroundColor3 = Theme.colors.sun,
		BackgroundTransparency = 0,
		BorderSizePixel = 0,
		Parent = screen,
	}, {
		Kit.new("UIAspectRatioConstraint", { AspectRatio = 1, DominantAxis = Enum.DominantAxis.Height }),
		Kit.new("UICorner", { CornerRadius = UDim.new(0.5, 0) }),
	}) :: Frame
	local cx, cy = (from[1] + to[1]) / 2, math.min(from[2], to[2]) - ARC_LIFT
	Kit.animate(DOT_FLIGHT, function(alpha: number)
		local rest = 1 - alpha
		local px = rest * rest * from[1] + 2 * rest * alpha * cx + alpha * alpha * to[1]
		local py = rest * rest * from[2] + 2 * rest * alpha * cy + alpha * alpha * to[2]
		dot.Position = UDim2.fromScale(px, py)
	end, function()
		dot:Destroy()
		if first then
			arrive(target)
		end
	end)
end

local function sunDots(top: Vector3, count: number)
	if count <= 0 then
		return
	end
	if Kit.reducedMotion() then
		task.delay(DOT_FLIGHT, guarded, arrive, nil)
		return
	end
	local screen = overlay()
	if screen == nil then
		return
	end
	-- The crystal's point in the overlay's Scale, as hudTarget measures the label: Camera:WorldToScreenPoint gives it
	-- in the GUI space (it counts the GUI inset), the space of the overlay's AbsolutePosition and AbsoluteSize. When
	-- those cannot be read (or the size is 0), a share of Camera.ViewportSize instead, which is right only where the
	-- device safe area is the whole screen.
	local okPoint, start = pcall(function(): { number }?
		local camera = Workspace.CurrentCamera
		local okOverlay, inOverlay = pcall(function(): { number }?
			local point = (camera :: any):WorldToScreenPoint(top)
			local corner, extent = (screen :: any).AbsolutePosition, (screen :: any).AbsoluteSize
			if point.Z <= 0 or extent.X <= 0 or extent.Y <= 0 then
				return nil
			end
			return { (point.X - corner.X) / extent.X, (point.Y - corner.Y) / extent.Y }
		end)
		if okOverlay and inOverlay ~= nil then
			return inOverlay
		end
		local point = (camera :: any):WorldToViewportPoint(top)
		local viewport = (camera :: Camera).ViewportSize
		if point.Z <= 0 or viewport.X <= 0 or viewport.Y <= 0 then
			return nil
		end
		return { point.X / viewport.X, point.Y / viewport.Y }
	end)
	if not okPoint or start == nil then
		return
	end
	local target, tx, ty = hudTarget(screen)
	for index = 1, count do
		task.delay((index - 1) * DOT_STAGGER, guarded, launchDot, screen, start, { tx, ty }, target, index == 1)
	end
end

-- Events ----------------------------------------------------------------------------------------------------------------

local function ignite(plot: Model, event: FxModel.Event, burstCount: number, dots: number)
	local key, x, y = event.key, event.x, event.y
	local snapshot = previous
	-- A later drawing may have darkened it again (a quick second edit, a refused place rolled back).
	if key == nil or x == nil or y == nil or snapshot == nil or snapshot.lit[key] == nil or plot.Parent == nil then
		return
	end
	local tierColor = Palette.tier(event.tier or 1)
	local order = event.order or 1
	Kit.playSound(if order == 1 then "lit" else "chain", { pitch = Sounds.chainPitch(order) })
	local wx, wz = YardBlueprint.tileCenter(x, y)
	local top = YardRenderer.origin(plot) * Vector3.new(wx, CRYSTAL_TOP_FALLBACK, wz)
	pcall(function()
		top = crystalTop(plot, x, y)
	end)
	-- Each part on its own, so one that fails leaves the others to play.
	guarded(emit, plot, top, tierColor, burstCount)
	guarded(ring, plot, x, y, tierColor)
	guarded(pulse, x, y, key)
	guarded(sunDots, top, dots)
end

-- Bar n is dark while the regrowing head has not reached it. Reveals it (and its sleeve, unless a newer regrow holds
-- the current bar n dark).
local function reveal(plot: Model, part: BasePart, index: number)
	setProperty(part, "LocalTransparencyModifier", 0)
	local sleeve = DressController.sleeve(index)
	if sleeve == nil then
		return
	end
	local ok, held = pcall(function(): boolean
		local bar = (plot:FindFirstChild(CLIENT_FOLDER) :: any):FindFirstChild("Beam"):FindFirstChild(`Beam_{index}`)
		return bar ~= nil and bar.LocalTransparencyModifier >= 1
	end)
	if not (ok and held) then
		setProperty(sleeve, "Enabled", true)
	end
end

local function regrow(plot: Model, old: FxModel.Snapshot, new: FxModel.Snapshot)
	local first, starts = FxModel.regrow(old.segments, new.segments)
	local client = plot:FindFirstChild(CLIENT_FOLDER)
	local beam = if client ~= nil then client:FindFirstChild("Beam") else nil
	if first == nil or beam == nil then
		return
	end
	local held: { { part: BasePart, index: number } } = {}
	local last = 0
	for index = first, #new.segments do
		local delay = starts[index] or 0
		if delay <= 0 then
			continue
		end
		last = math.max(last, delay)
		for _, name in { `Beam_{index}`, `BeamEnd_{index}` } do
			local part = beam:FindFirstChild(name)
			if part ~= nil and part:IsA("BasePart") then
				setProperty(part, "LocalTransparencyModifier", 1)
				table.insert(held, { part = part, index = index })
				task.delay(delay, guarded, reveal, plot, part, index)
			end
		end
		local sleeve = DressController.sleeve(index)
		if sleeve ~= nil then
			setProperty(sleeve, "Enabled", false)
		end
	end
	if #held > 0 then
		task.delay(last + REVEAL_GUARD, function()
			for _, entry in held do
				guarded(reveal, plot, entry.part, entry.index)
			end
		end)
	end
end

local function play(plot: Model, old: FxModel.Snapshot, new: FxModel.Snapshot, events: { FxModel.Event })
	local params = readParams()
	guarded(regrow, plot, old, new)
	local dotsLeft = DOTS_MAX
	for _, event in events do
		local kind = event.kind
		if kind == "placed" then
			Kit.playSound(if event.pieceKind == "crystal" then "buy" else "place")
			guarded(emit, plot, pieceSpot(plot, event), Palette.trim, EDIT_EMIT)
		elseif kind == "flipped" then
			Kit.playSound("flip")
		elseif kind == "removed" then
			Kit.playSound("pickup")
			guarded(emit, plot, pieceSpot(plot, event), Palette.trim, EDIT_EMIT)
		elseif kind == "upgraded" then
			Kit.playSound("buy")
			guarded(function()
				emit(plot, crystalTop(plot, event.x or 0, event.y or 0), Palette.tier(event.tier or 1), params.burst)
			end)
		elseif kind == "lit" then
			local dots = math.min(DOTS_PER_CRYSTAL, dotsLeft)
			dotsLeft -= dots
			task.delay(event.delay or 0, guarded, ignite, plot, event, params.burst, dots)
		end
	end
end

local function onDrawn(plot: Model)
	local session = SessionController.session()
	if session == nil then
		return
	end
	local snapshot = FxModel.snapshot(session, RoundController.mode())
	local old = previous
	local events = FxModel.diff(old, snapshot)
	previous = snapshot
	lastList = events
	-- The breathing the pulses renewed on the old Dress's lights is the Dress's own: its rebuild has stopped it.
	if old == nil or (events[1] ~= nil and events[1].kind == "swap") then
		return
	end
	play(plot, old, snapshot, events)
end

-- The `mode` key and the new yard's `data` reach this client in either order: leaving a round draws the home yard
-- while the mode still reads "round", and modeChanged(home) comes after. The stored snapshot would keep that stale
-- mode, and the first edit at home would diff as a lone swap and play nothing. So the stored snapshot (the newest
-- drawing) takes the new mode; nothing plays. The drawing of the other yard is still a swap by its seed (a round
-- plays on its board's seed, a home yard on its own).
local function onMode(mode: string)
	local snapshot = previous
	if snapshot ~= nil and snapshot.mode ~= mode then
		local restamped = table.clone(snapshot)
		restamped.mode = mode
		previous = restamped
	end
end

-- Nothing to wire before start; present so Main drives every controller through the same init/start sequence.
function FxController.init() end

-- Takes the first snapshot (no effects), makes the Fx overlay and plays every later drawing's events.
function FxController.start()
	if started then
		return
	end
	started = true
	local session = SessionController.session()
	if session ~= nil then
		guarded(function()
			previous = FxModel.snapshot(session, RoundController.mode())
		end)
	end
	overlay()
	YardRenderer.drawn:connect(function(plot: Model)
		guarded(onDrawn, plot)
	end)
	RoundController.modeChanged:connect(function(mode: string)
		guarded(onMode, mode)
	end)
end

-- The events of the newest drawing (a copy): a lone swap after a new seed, size or mode.
function FxController.lastEvents(): { FxModel.Event }
	return table.clone(lastList)
end

return FxController
