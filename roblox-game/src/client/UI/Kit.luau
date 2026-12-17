--!strict
-- Kit: the constructors every screen is built from. There are no images and no Studio-made UI; each helper
-- creates instances in code, styled from Theme.
--
-- Responsible for the things that must be the same everywhere (Yard Toy Contract 4.5, U1 to U3, as amended
-- by D57):
--   * every size and position is Scale; Kit refuses a size or position with a pixel part. A UIScale exists only
--     as an animation driver, named Press (buttons) or Pop (anything popped), and rests at Scale 1: every
--     animation re-asserts its rest value when it ends, and no layout depends on it;
--   * every button is a hit box carrying a UISizeConstraint with a minimum of Theme.touchMin (44 px) both
--     ways; what it looks like is its Face (and Lip), which the press motion moves, so callers never style the
--     hit box itself;
--   * every piece of text is scaled to its box and carries a UITextSizeConstraint; text with a role
--     (TextRoles: hero, title, label, caption, micro) takes the role's size as its maximum, so text of one
--     role matches across the screen;
--   * one ScreenGui per screen: Kit.screen for panels (ResetOnSpawn = false, ScreenInsets = CoreUISafeInsets,
--     one full-size Frame named `Safe` padded by Theme.safeMargin; callers parent everything to
--     Kit.safeArea(screen)), Kit.overlay for the full-screen layers Fx, Touch and Fade;
--   * every colour and font comes from Theme (D52);
--   * a press response on every button (the Face shrinks to Theme.motion.pressScale and sinks onto its Lip),
--     never hover-only; a button's tap can play a sound through Kit.playSound;
--   * nothing waits for Tween.Completed and nothing uses RenderStepped: Kit.tween and Kit.animate guarantee
--     their end state with task.delay, so a stand-in without a tween engine still ends in the right state;
--   * the Parent is set last.
-- Callers give every button and panel a stable Name, because engine checks find them by name.
--
-- Requiring Kit touches no player, camera or PlayerGui (the chunk 2 rule), so a server task can require it.
-- Only Kit.screen and Kit.overlay without a parent read Players.LocalPlayer, when they are called. Events that
-- a stand-in may lack (GuiObject.InputBegan, GetPropertyChangedSignal) are reached only through Kit.connect
-- and Kit.propertyChanged, which return nil instead of throwing.
--
-- Built in chunk 3: new, screen, safeArea, panel, label, button, setDimmed, progressBar, tween.
-- Built in polish pass 1 (D57): overlay, face, setText, flash, icon, stroke, gradient, pop, wobble, loop,
-- animate, countTo, connect, propertyChanged, viewportHeight, reducedMotion, playSound, setSoundPlayer,
-- soundLog. playSound calls the player SoundController registers and does nothing when none is registered
-- (a server task, a test). modal keeps throwing: the game has no window yet.
-- Built in pass 2 (D59, build/pass2/spec.md 6.2): icons next, music, sound, and IconProps.off, which draws the
-- IconSlash bar across any icon.

-- Notes on the pass-1 helpers (build/polish/spec.md 2.6, 2.8 and 4.4):
--   * Kit.panel is a glass chip (Shade gradient panelTop to panelBottom, Edge stroke in panelEdge, background
--     transparency Theme.panelTransparency) unless the caller gives it a `color` (a plain plate of that colour, as
--     in chunk 3) or a `transparency` of 1 (an invisible container).
--   * A button's Face is white under its Shade gradient (a UIGradient multiplies the colour it sits on), so the
--     gradient shows its own colours; Kit.flash tints that white and tweens it back.
--   * Kit.tween, Kit.loop and the press motion share one generation counter per instance and property: a guard
--     assigns each property of its goal only if no newer tween or loop has started on that property of that instance
--     since. A newer tween of another property leaves it alone, as TweenService does (a release tween on a Face, then
--     a Kit.flash of the same Face, both land). The counters live in a weak table keyed by the instance. Under Lune an
--     instance can be handed out as more than one userdata, so there a missed lookup falls back to comparing keys
--     with ==, and the per-instance tables are strong (an entry's key userdata may die while the instance lives).
--   * Kit.animate runs every animation from one Heartbeat connection, made when the first animation starts and
--     dropped when the last one ends. An error in a step or done function is reported (task.spawn(error)) without
--     stopping the other animations.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Palette = require(ReplicatedStorage.Shared.Config.Palette)
local Sounds = require(ReplicatedStorage.Shared.Config.Sounds)
local TextRoles = require(ReplicatedStorage.Shared.Logic.TextRoles)
local Theme = require(script.Parent.Theme)

local Kit = {}

export type PanelProps = {
	name: string?,
	size: UDim2?,
	position: UDim2?,
	anchor: Vector2?,
	parent: Instance?,
	-- A plain plate of this colour. Without one the panel is a glass chip (see the header).
	color: Color3?,
	-- 0 is solid, 1 invisible. Default: Theme.panelTransparency for a glass chip, 0.15 for a coloured plate. 1 makes
	-- an invisible container, with no gradient and no stroke.
	transparency: number?,
	-- Round the corners with Theme.corner. Default true.
	rounded: boolean?,
}

export type LabelProps = {
	text: string,
	name: string?,
	size: UDim2?,
	position: UDim2?,
	anchor: Vector2?,
	parent: Instance?,
	-- The largest the text may grow to, in pixels (UITextSizeConstraint.MaxTextSize). Default Theme.textMax.
	-- Ignored when `role` is given.
	textSize: number?,
	bold: boolean?,
	color: Color3?,
	align: Enum.TextXAlignment?,
	-- A text role (TextRoles): its font, and its size as MaxTextSize, re-applied when the viewport changes.
	role: TextRoles.Role?,
}

export type IconKind =
	"glow"
	| "mirror"
	| "crystal"
	| "upgrade"
	| "pickup"
	| "medal"
	| "timer"
	| "next"
	| "music"
	| "sound"

export type ButtonStyle = "primary" | "secondary" | "ghost" | "danger"

export type ButtonProps = {
	text: string,
	name: string?,
	size: UDim2?,
	position: UDim2?,
	anchor: Vector2?,
	parent: Instance?,
	-- The Face's gradient runs from `color` to color mixed 30 % toward ink, instead of the style's.
	color: Color3?,
	textColor: Color3?,
	-- Kept from chunk 3, and ignored: a button's Label always has a text role (`role`, default "label"), whose size
	-- is its MaxTextSize, as LabelProps.textSize is ignored when a role is given.
	textSize: number?,
	onActivated: (() -> ())?,
	-- Default "secondary".
	style: ButtonStyle?,
	-- The Label's text role. Default "label".
	role: TextRoles.Role?,
	-- The sound a tap plays. Default "uiButton"; false plays none.
	sound: (Sounds.Key | false)?,
	-- An icon on the Face, left of the text (or centred when the text is "").
	icon: IconKind?,
}

export type ProgressBarProps = {
	name: string?,
	size: UDim2?,
	position: UDim2?,
	anchor: Vector2?,
	parent: Instance?,
	color: Color3?,
}

-- `set` takes a fraction 0..1; `tween` animates the change.
export type ProgressBar = { root: Frame, set: (fraction: number, tween: boolean?) -> () }

export type ModalProps = { name: string, title: string, size: UDim2? }

-- `root` is the window, `body` the area below the title bar that the caller fills.
export type Modal = {
	root: Frame,
	body: Frame,
	open: () -> (),
	close: () -> (),
	toggle: () -> (),
	isOpen: () -> boolean,
}

export type IconProps = {
	name: string?,
	size: UDim2?,
	position: UDim2?,
	anchor: Vector2?,
	parent: Instance?,
	color: Color3?,
	letter: string?,
	-- Pass 2 (D59): IconSlash, a bar in Theme `warn` rotated 45 degrees across the icon (the sound toggle's "off").
	off: boolean?,
}

export type SoundOpts = { pitch: number?, volume: number? }

export type LoopHandle = { stop: (self: LoopHandle) -> () }

export type SoundEntry = { key: Sounds.Key, pitch: number, at: number }

-- The name of the full-size Frame inside every Kit screen (U2).
Kit.SAFE_NAME = "Safe"

-- How long the progress bar takes to slide to a new value, in seconds.
local BAR_SECONDS = 0.25
-- Kit.soundLog keeps this many calls.
local SOUND_LOG_SIZE = 64
-- The shade a button's Lip takes: its gradient's bottom mixed this far toward ink.
local LIP_INK = 0.45
-- A `color` prop's gradient bottom: the colour mixed this far toward ink.
local COLOR_INK = 0.3
-- How far a pressed Face sinks, as a share of lipDepth.
local SINK_SHARE = 0.6
-- Kit.wobble swings through this many half-cycles.
local WOBBLE_HALF_CYCLES = 3

local FULL = UDim2.fromScale(1, 1)
local ORIGIN = UDim2.fromScale(0, 0)
local CENTRE = UDim2.fromScale(0.5, 0.5)
local NO_ANCHOR = Vector2.new(0, 0)
local MID_ANCHOR = Vector2.new(0.5, 0.5)
local ROUND = UDim.new(0.5, 0)

-- U1: Scale only. A size or position with a pixel part is a mistake in the caller, so it throws at once, where
-- it is easy to find, instead of looking right on one screen and wrong on another.
local function scaleOnly(value: UDim2, what: string, name: string?): UDim2
	if value.X.Offset ~= 0 or value.Y.Offset ~= 0 then
		error(`Kit: {what} of {name or "?"} has a pixel part; use UDim2.fromScale (Yard Toy Contract U1)`, 3)
	end
	return value
end

-- Instance.new(className) with `props` assigned and `children` parented to it. Parent is applied last, after
-- every other property and child.
function Kit.new(className: string, props: { [string]: any }?, children: { Instance }?): Instance
	local instance = Instance.new(className)
	local parent: any = nil
	if props ~= nil then
		for key, value in props do
			if key == "Parent" then
				parent = value
			else
				(instance :: any)[key] = value
			end
		end
	end
	if children ~= nil then
		for _, child in children do
			child.Parent = instance
		end
	end
	if parent ~= nil then
		instance.Parent = parent
	end
	return instance
end

-- Per-instance bookkeeping --------------------------------------------------------------------------------------

-- In Roblox an instance is always the same userdata, so a table lookup finds it. Lune's roblox library hands out a
-- new userdata on every read, so there a missed lookup compares keys with == (which Lune answers per instance).
local stableIdentity = rawequal(game:GetService("Workspace"), game:GetService("Workspace"))

local function keyOf(map: { [any]: any }, instance: Instance): Instance
	if map[instance] ~= nil or stableIdentity then
		return instance
	end
	for key in map do
		if key == instance then
			return key
		end
	end
	return instance
end

-- Weak keys only where an instance is one userdata. Under Lune an entry stays keyed by the userdata that made it,
-- which may die while the instance lives (and while a newer guard, holding a newer userdata, still needs the entry),
-- so there the maps are strong; a stand-in world is a short-lived process.
local function weakMap(): { [any]: any }
	if not stableIdentity then
		return {}
	end
	return setmetatable({}, { __mode = "k" }) :: any
end

-- The generation of the newest Kit.tween or Kit.loop on each property of each instance.
local generations: { [any]: { [string]: number } } = weakMap()
-- The last generation handed out, across all instances.
local lastGeneration = 0
-- The colour a target of Kit.flash rests at (not needed for a Face, which rests at white).
local flashRest: { [any]: Color3 } = weakMap()
-- The cancel function of each target's running Kit.wobble.
local wobbles: { [any]: () -> () } = weakMap()

-- Starts a new generation for the properties named by the keys of `properties` (and of `more`) on `instance`, so
-- that any older guard leaves those properties alone.
local function bump(instance: Instance, properties: { [string]: any }, more: { [string]: any }?): number
	lastGeneration += 1
	local key = keyOf(generations, instance)
	local current = generations[key]
	if current == nil then
		current = {}
		generations[key] = current
	end
	for property in properties do
		current[property] = lastGeneration
	end
	if more ~= nil then
		for property in more do
			current[property] = lastGeneration
		end
	end
	return lastGeneration
end

-- The part of `goal` that generation `generation` still owns on `instance`: the properties no newer tween or loop
-- has started on since.
local function stillOwned(instance: Instance, goal: { [string]: any }, generation: number): { [string]: any }
	local owned: { [string]: any } = {}
	local current = generations[keyOf(generations, instance)]
	if current == nil then
		return owned
	end
	for property, value in goal do
		if current[property] == generation then
			owned[property] = value
		end
	end
	return owned
end

local function assign(instance: Instance, values: { [string]: any })
	for key, value in values do
		pcall(function()
			(instance :: any)[key] = value
		end)
	end
end

local function report(err: any)
	task.spawn(error, tostring(err), 0)
end

-- Text and fonts --------------------------------------------------------------------------------------------------

type FontKind = "display" | "body" | "bodyBold"

local function setFont(label: TextLabel, kind: FontKind)
	local ok = pcall(function()
		label.FontFace = Theme.fontOf(kind)
	end)
	if not ok then
		local fallback = Theme.fontEnum
		pcall(function()
			label.Font = if kind == "display"
				then fallback.display
				elseif kind == "bodyBold" then fallback.bodyBold
				else fallback.body
		end)
	end
end

local function corner(parent: Instance, radius: UDim)
	Kit.new("UICorner", { CornerRadius = radius, Parent = parent })
end

local function textLimit(parent: Instance, maxSize: number?)
	local max = math.max(maxSize or Theme.textMax, Theme.textMin)
	Kit.new("UITextSizeConstraint", { MinTextSize = Theme.textMin, MaxTextSize = max, Parent = parent })
end

-- The role's limits on `constraint` now, and again whenever the camera's viewport changes size. The engine asks for
-- MaxTextSize >= MinTextSize, so the minimum drops to 1 before the new maximum is written, and only then rises to its
-- own value: on a big shrink (hero from 120 / 72 to 64 / 38) the old minimum would otherwise sit above the new maximum
-- for a moment. Each write has its own pcall, so one failing write does not skip the others.
local function roleLimit(label: TextLabel, role: TextRoles.Role)
	local constraint = Kit.new("UITextSizeConstraint", { Parent = label }) :: UITextSizeConstraint
	local function apply()
		local height = Kit.viewportHeight()
		pcall(function()
			constraint.MinTextSize = 1
		end)
		pcall(function()
			constraint.MaxTextSize = TextRoles.size(role, height)
		end)
		pcall(function()
			constraint.MinTextSize = TextRoles.minSize(role, height)
		end)
	end
	apply()
	local ok, camera = pcall(function(): Camera?
		return Workspace.CurrentCamera
	end)
	if ok and camera ~= nil then
		local connection = Kit.propertyChanged(camera, "ViewportSize", apply)
		if connection ~= nil then
			local conn: RBXScriptConnection = connection
			Kit.connect(label, "Destroying", function()
				conn:Disconnect()
			end)
		end
	end
end

-- Screens -----------------------------------------------------------------------------------------------------------

local function playerGui(what: string): Instance
	local player = Players.LocalPlayer
	if player == nil then
		error(`{what}: no local player; pass a parent (a server task has no PlayerGui)`, 3)
	end
	return player:WaitForChild("PlayerGui")
end

-- A ScreenGui named `name` with ResetOnSpawn = false and ScreenInsets = CoreUISafeInsets, which keeps its
-- contents clear of the notch, the screen corners and Roblox's top-bar buttons. It holds one full-size,
-- see-through Frame named `Safe`, padded by Theme.safeMargin on every side; parent everything to
-- Kit.safeArea(screen). `parent` defaults to the local player's PlayerGui (read only now, never at require
-- time); a server task passes a Folder of its own.
function Kit.screen(name: string, displayOrder: number?, parent: Instance?): ScreenGui
	local target: Instance = if parent ~= nil then parent else playerGui("Kit.screen")
	local screen = Kit.new("ScreenGui", {
		Name = name,
		ResetOnSpawn = false,
		ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		DisplayOrder = displayOrder or 0,
	}) :: ScreenGui
	local safe = Kit.new("Frame", {
		Name = Kit.SAFE_NAME,
		Size = FULL,
		Position = ORIGIN,
		-- Not Active, so it does not sink input: a touch on the yard under it still reaches UserInputService
		-- with gameProcessedEvent false (GuiObject.Active; that this holds on a phone is on the chunk 3 checklist).
		Active = false,
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Parent = screen,
	})
	local margin = Theme.safeMargin
	Kit.new("UIPadding", {
		PaddingTop = margin,
		PaddingBottom = margin,
		PaddingLeft = margin,
		PaddingRight = margin,
		Parent = safe,
	})
	screen.Parent = target
	return screen
end

-- A full-screen layer (Fx, Touch, Fade): ResetOnSpawn = false, ScreenInsets = None and IgnoreGuiInset = true, so
-- Scale (0, 0) to (1, 1) is the whole screen, under the notch and the top bar too. No Safe frame, and nothing on it
-- is meant to be tapped. `parent` defaults to the local player's PlayerGui, read only now.
function Kit.overlay(name: string, displayOrder: number, parent: Instance?): ScreenGui
	local target: Instance = if parent ~= nil then parent else playerGui("Kit.overlay")
	local screen = Kit.new("ScreenGui", {
		Name = name,
		ResetOnSpawn = false,
		ScreenInsets = Enum.ScreenInsets.None,
		IgnoreGuiInset = true,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		DisplayOrder = displayOrder,
	}) :: ScreenGui
	screen.Parent = target
	return screen
end

-- The `Safe` frame of a screen made by Kit.screen (U2). Throws if there is none.
function Kit.safeArea(screen: ScreenGui): Frame
	local safe = screen:FindFirstChild(Kit.SAFE_NAME)
	if safe == nil or not safe:IsA("Frame") then
		error(`Kit.safeArea: {screen:GetFullName()} has no {Kit.SAFE_NAME} frame; make it with Kit.screen`, 2)
	end
	return safe
end

-- Styling helpers -----------------------------------------------------------------------------------------------------

-- A UIStroke on `parent` (named `name`, default "Edge"), drawn on its border. If `parent` already has a UIStroke of
-- that name, it is restyled instead of doubled.
function Kit.stroke(parent: GuiObject, color: Color3, thickness: number, name: string?): UIStroke
	local strokeName = name or "Edge"
	local existing = parent:FindFirstChild(strokeName)
	if existing ~= nil and existing:IsA("UIStroke") then
		existing.Color = color
		existing.Thickness = thickness
		return existing
	end
	return Kit.new("UIStroke", {
		Name = strokeName,
		Color = color,
		Thickness = thickness,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		Parent = parent,
	}) :: UIStroke
end

-- A vertical UIGradient on `parent` (named `name`, default "Shade", Rotation 90) from `top` to `bottom`. The
-- gradient multiplies `parent`'s own colour, so give it a white background to show these colours. An existing
-- UIGradient of that name is recoloured instead of doubled.
function Kit.gradient(parent: GuiObject, top: Color3, bottom: Color3, name: string?): UIGradient
	local gradientName = name or "Shade"
	local colors = ColorSequence.new(top, bottom)
	local existing = parent:FindFirstChild(gradientName)
	if existing ~= nil and existing:IsA("UIGradient") then
		existing.Color = colors
		return existing
	end
	return Kit.new("UIGradient", {
		Name = gradientName,
		Color = colors,
		Rotation = 90,
		Parent = parent,
	}) :: UIGradient
end

-- A glass chip: rounded, a Shade gradient from panelTop to panelBottom, an Edge stroke in panelEdge. Default: fills
-- its parent. With a `color` it is a plain plate of that colour instead, and with `transparency` 1 an invisible
-- container (see the header).
function Kit.panel(props: PanelProps): Frame
	local plain = props.color ~= nil or (props.transparency ~= nil and props.transparency >= 1)
	local frame = Kit.new("Frame", {
		Name = props.name or "Panel",
		Size = scaleOnly(props.size or FULL, "size", props.name),
		Position = scaleOnly(props.position or ORIGIN, "position", props.name),
		AnchorPoint = props.anchor or NO_ANCHOR,
		Active = false, -- does not sink input; see Kit.screen
		BackgroundColor3 = if plain then props.color or Theme.colors.panel else Theme.white,
		BackgroundTransparency = props.transparency or (if plain then 0.15 else Theme.panelTransparency),
		BorderSizePixel = 0,
	}) :: Frame
	if props.rounded ~= false then
		corner(frame, Theme.corner)
	end
	if not plain then
		Kit.gradient(frame, Theme.gradient.panel.top, Theme.gradient.panel.bottom)
		local edge = Kit.stroke(frame, Theme.colors.panelEdge, Theme.stroke.panel)
		edge.Transparency = Theme.edgeTransparency
	end
	frame.Parent = props.parent
	return frame
end

-- Text on a see-through background, scaled to its box. With a `role` it takes the role's font and size limits
-- (TextRoles); without one it is kept between Theme.textMin and `textSize`.
function Kit.label(props: LabelProps): TextLabel
	local label = Kit.new("TextLabel", {
		Name = props.name or "Label",
		Text = props.text,
		Size = scaleOnly(props.size or FULL, "size", props.name),
		Position = scaleOnly(props.position or ORIGIN, "position", props.name),
		AnchorPoint = props.anchor or NO_ANCHOR,
		Active = false, -- does not sink input; see Kit.screen
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		TextColor3 = props.color or Theme.colors.text,
		TextScaled = true,
		TextWrapped = true,
		TextXAlignment = props.align or Enum.TextXAlignment.Center,
		TextYAlignment = Enum.TextYAlignment.Center,
	}) :: TextLabel
	local role = props.role
	if role ~= nil then
		setFont(label, (TextRoles.ROLES[role] or TextRoles.ROLES.label).font)
		roleLimit(label, role)
	else
		setFont(label, if props.bold then "bodyBold" else "body")
		textLimit(label, props.textSize)
	end
	label.Parent = props.parent
	return label
end

-- Icons -------------------------------------------------------------------------------------------------------------

type IconPart = {
	name: string,
	size: UDim2,
	position: UDim2,
	color: Color3,
	rotation: number?,
	round: boolean?,
	anchor: Vector2?,
}

local function iconPart(parent: Instance, spec: IconPart): Frame
	local frame = Kit.new("Frame", {
		Name = spec.name,
		Size = spec.size,
		Position = spec.position,
		AnchorPoint = spec.anchor or MID_ANCHOR,
		Rotation = spec.rotation or 0,
		Active = false,
		BackgroundColor3 = spec.color,
		BackgroundTransparency = 0,
		BorderSizePixel = 0,
	}) :: Frame
	if spec.round then
		corner(frame, ROUND)
	end
	frame.Parent = parent
	return frame
end

-- A chevron "^" (pointing up) or "v" (down) of two bars at +-45 degrees, centred at (0.5, y).
local function chevron(parent: Instance, name: string, y: number, up: boolean, color: Color3)
	local tilt = if up then -45 else 45
	iconPart(parent, {
		name = `{name}L`,
		size = UDim2.fromScale(0.42, 0.11),
		position = UDim2.fromScale(0.36, y),
		color = color,
		rotation = tilt,
		round = true,
	})
	iconPart(parent, {
		name = `{name}R`,
		size = UDim2.fromScale(0.42, 0.11),
		position = UDim2.fromScale(0.64, y),
		color = color,
		rotation = -tilt,
		round = true,
	})
end

-- A small picture built from Frames (section 2.8): Scale only, square (UIAspectRatioConstraint 1), see-through
-- behind its parts. `color` replaces the main colour of the kind; `letter` is the medal's letter. Its parts are named
-- Icon* (IconDisc, IconCore, IconBase, IconGlass, IconGem, IconShard, IconUpperL/R, IconLowerL/R, IconDownL/R,
-- IconDial, IconHand), plus the medal's Letter, so no part can take a name the HUD's checks look up (spec 1.2).
-- Pass 2 (D59, build/pass2/spec.md 4.4) adds `next` (IconChevronA and IconChevronB, a ">"), `music` (IconNote, a
-- round head, and IconStem), `sound` (IconSpeaker, a box; IconCone, a wedge; IconWave, an arc of a UIStroke ring)
-- and, with `off`, IconSlash over any kind. `options` may be left out (4.2: `Kit.icon("sound")`).
function Kit.icon(kind: IconKind, options: IconProps?): Frame
	local props: IconProps = options or {}
	local icon = Kit.new("Frame", {
		Name = props.name or "Icon",
		Size = scaleOnly(props.size or FULL, "size", props.name),
		Position = scaleOnly(props.position or ORIGIN, "position", props.name),
		AnchorPoint = props.anchor or NO_ANCHOR,
		Active = false,
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
	}) :: Frame
	Kit.new("UIAspectRatioConstraint", { AspectRatio = 1, Parent = icon })
	local colors = Theme.colors
	if kind == "glow" then
		local disc = iconPart(icon, {
			name = "IconDisc",
			size = UDim2.fromScale(0.9, 0.9),
			position = CENTRE,
			color = props.color or colors.sun,
			round = true,
		})
		Kit.stroke(disc, colors.sunCore, Theme.stroke.button)
		iconPart(icon, {
			name = "IconCore",
			size = UDim2.fromScale(0.5, 0.5),
			position = CENTRE,
			color = colors.sunCore,
			round = true,
		})
	elseif kind == "mirror" then
		local mirror = props.color or Theme.rgb(Palette.mirror)
		iconPart(icon, {
			name = "IconBase",
			size = UDim2.fromScale(0.35, 0.35),
			position = UDim2.fromScale(0.5, 0.82),
			color = Theme.rgb(Palette.pedestal),
			round = true,
		})
		local glass = iconPart(icon, {
			name = "IconGlass",
			size = UDim2.fromScale(0.22, 0.95),
			position = CENTRE,
			color = Theme.white,
			rotation = 45,
		})
		Kit.gradient(glass, Theme.white, mirror)
	elseif kind == "crystal" then
		local tier = props.color or Theme.rgb(Palette.tier(1))
		local gem = iconPart(icon, {
			name = "IconGem",
			size = UDim2.fromScale(0.62, 0.62),
			position = UDim2.fromScale(0.56, 0.44),
			color = Theme.white,
			rotation = 45,
		})
		-- The lighter top: the gradient turns with the 45-degree frame, so it runs at 45 to stay vertical on screen.
		Kit.gradient(gem, tier:Lerp(Theme.white, 0.5), tier).Rotation = 45
		iconPart(icon, {
			name = "IconShard",
			size = UDim2.fromScale(0.34, 0.34),
			position = UDim2.fromScale(0.26, 0.74),
			color = tier,
			rotation = 45,
		})
	elseif kind == "upgrade" then
		local color = props.color or colors.good
		chevron(icon, "IconUpper", 0.34, true, color)
		chevron(icon, "IconLower", 0.64, true, color)
	elseif kind == "pickup" then
		local color = props.color or colors.text
		chevron(icon, "IconDown", 0.4, false, color)
		iconPart(icon, {
			name = "IconBase",
			size = UDim2.fromScale(0.7, 0.1),
			position = UDim2.fromScale(0.5, 0.82),
			color = color,
			round = true,
		})
	elseif kind == "medal" then
		iconPart(icon, {
			name = "IconDisc",
			size = UDim2.fromScale(0.94, 0.94),
			position = CENTRE,
			color = props.color or Theme.medal.none,
			round = true,
		})
		local letter = Kit.new("TextLabel", {
			Name = "Letter",
			Text = props.letter or "",
			Size = UDim2.fromScale(0.7, 0.6),
			Position = CENTRE,
			AnchorPoint = MID_ANCHOR,
			Active = false,
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			TextColor3 = colors.ink,
			TextScaled = true,
			TextWrapped = false,
		}) :: TextLabel
		setFont(letter, "display")
		-- Small enough for a tick-row icon, large enough for the results plate.
		Kit.new("UITextSizeConstraint", {
			MinTextSize = TextRoles.minSize("micro"),
			MaxTextSize = TextRoles.size("hero", Kit.viewportHeight()),
			Parent = letter,
		})
		letter.Parent = icon
	elseif kind == "timer" then
		local color = props.color or colors.text
		local dial = Kit.new("Frame", {
			Name = "IconDial",
			Size = UDim2.fromScale(0.84, 0.84),
			Position = CENTRE,
			AnchorPoint = MID_ANCHOR,
			Active = false,
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
		}) :: Frame
		corner(dial, ROUND)
		Kit.stroke(dial, color, Theme.stroke.button)
		dial.Parent = icon
		iconPart(icon, {
			name = "IconHand",
			size = UDim2.fromScale(0.08, 0.34),
			position = CENTRE,
			anchor = Vector2.new(0.5, 1),
			color = color,
			round = true,
		})
	elseif kind == "next" then
		-- A ">": two bars at +45 and -45 degrees whose right ends meet at the middle.
		local color = props.color or colors.text
		iconPart(icon, {
			name = "IconChevronA",
			size = UDim2.fromScale(0.42, 0.11),
			position = UDim2.fromScale(0.46, 0.355),
			color = color,
			rotation = 45,
			round = true,
		})
		iconPart(icon, {
			name = "IconChevronB",
			size = UDim2.fromScale(0.42, 0.11),
			position = UDim2.fromScale(0.46, 0.645),
			color = color,
			rotation = -45,
			round = true,
		})
	elseif kind == "music" then
		-- A note: a round head low on the left, and a stem rising from its right side.
		local color = props.color or colors.text
		iconPart(icon, {
			name = "IconNote",
			size = UDim2.fromScale(0.36, 0.36),
			position = UDim2.fromScale(0.4, 0.7),
			color = color,
			round = true,
		})
		iconPart(icon, {
			name = "IconStem",
			size = UDim2.fromScale(0.09, 0.6),
			position = UDim2.fromScale(0.535, 0.4),
			color = color,
		})
	elseif kind == "sound" then
		-- A speaker: a box, a wedge widening to the right, and an arc beyond it.
		local color = props.color or colors.text
		iconPart(icon, {
			name = "IconSpeaker",
			size = UDim2.fromScale(0.16, 0.26),
			position = UDim2.fromScale(0.22, 0.5),
			color = color,
		})
		-- The wedge is a square turned 45 degrees whose right half a hard-edged UIGradient hides: the gradient turns
		-- with the frame, so it runs at -45 to cut along the screen's vertical through the centre.
		local cone = iconPart(icon, {
			name = "IconCone",
			size = UDim2.fromScale(0.34, 0.34),
			position = UDim2.fromScale(0.52, 0.5),
			color = color,
			rotation = 45,
		})
		Kit.new("UIGradient", {
			Rotation = -45,
			Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 0),
				NumberSequenceKeypoint.new(0.5, 0),
				NumberSequenceKeypoint.new(0.501, 1),
				NumberSequenceKeypoint.new(1, 1),
			}),
			Parent = cone,
		})
		-- The arc: a round frame's UIStroke, of which a hard-edged UIGradient keeps only the right-hand part.
		local wave = Kit.new("Frame", {
			Name = "IconWave",
			Size = UDim2.fromScale(0.64, 0.64),
			Position = UDim2.fromScale(0.5, 0.5),
			AnchorPoint = MID_ANCHOR,
			Active = false,
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
		}) :: Frame
		corner(wave, ROUND)
		local ring = Kit.stroke(wave, color, Theme.stroke.button)
		Kit.new("UIGradient", {
			Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 1),
				NumberSequenceKeypoint.new(0.7, 1),
				NumberSequenceKeypoint.new(0.701, 0),
				NumberSequenceKeypoint.new(1, 0),
			}),
			Parent = ring,
		})
		wave.Parent = icon
	else
		error(`Kit.icon: unknown kind {tostring(kind)}`, 2)
	end
	if props.off then
		-- Made last, so it lies over the icon's own parts.
		iconPart(icon, {
			name = "IconSlash",
			size = UDim2.fromScale(1, 0.1),
			position = CENTRE,
			color = colors.warn,
			rotation = 45,
			round = true,
		})
	end
	icon.Parent = props.parent
	return icon
end

-- Buttons -----------------------------------------------------------------------------------------------------------

type Look = { top: Color3, bottom: Color3, text: Color3, edge: Color3 }

local function lookOf(style: ButtonStyle, color: Color3?): Look
	local colors = Theme.colors
	local look: Look
	if style == "primary" then
		local g = Theme.gradient.primary
		look = { top = g.top, bottom = g.bottom, text = colors.ink, edge = g.bottom }
	elseif style == "danger" then
		local g = Theme.gradient.danger
		look = { top = g.top, bottom = g.bottom, text = colors.ink, edge = g.bottom }
	else
		local g = Theme.gradient.secondary
		look = { top = g.top, bottom = g.bottom, text = colors.text, edge = colors.panelEdge }
	end
	if color ~= nil then
		look.top = color
		look.bottom = color:Lerp(colors.ink, COLOR_INK)
	end
	return look
end

-- The Face of a button made by Kit.button, or nil (a button made some other way).
function Kit.face(button: GuiButton): Frame?
	local face = button:FindFirstChild("Face")
	if face ~= nil and face:IsA("Frame") then
		return face
	end
	return nil
end

local function faceLabel(button: GuiButton): TextLabel?
	local face = Kit.face(button)
	local label = face and face:FindFirstChild("Label")
	if label ~= nil and label:IsA("TextLabel") then
		return label
	end
	return nil
end

-- A button: an invisible TextButton hit box, at least Theme.touchMin pixels both ways whatever its Scale size
-- gives, holding a Lip and a Face (section 2.8). The Face holds the Label and an optional Icon; a press shrinks it
-- to Theme.motion.pressScale and sinks it onto the Lip. `onActivated` is connected to Activated, which fires for
-- touch, mouse and gamepad, after the tap's sound (`sound`, default "uiButton").
function Kit.button(props: ButtonProps): TextButton
	local style: ButtonStyle = props.style or "secondary"
	local look = lookOf(style, props.color)
	local ghost = style == "ghost"
	local button = Kit.new("TextButton", {
		Name = props.name or "Button",
		Text = "",
		Size = scaleOnly(props.size or FULL, "size", props.name),
		Position = scaleOnly(props.position or ORIGIN, "position", props.name),
		AnchorPoint = props.anchor or NO_ANCHOR,
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		AutoButtonColor = false,
		TextTransparency = 1,
	}) :: TextButton
	Kit.new("UISizeConstraint", {
		MinSize = Vector2.new(Theme.touchMin, Theme.touchMin),
		Parent = button,
	})

	if not ghost then
		local lip = Kit.new("Frame", {
			Name = "Lip",
			AnchorPoint = MID_ANCHOR,
			Position = UDim2.fromScale(0.5, 0.5 + Theme.lipDepth),
			Size = FULL,
			Active = false,
			BackgroundColor3 = look.bottom:Lerp(Theme.colors.ink, LIP_INK),
			BackgroundTransparency = 0,
			BorderSizePixel = 0,
			ZIndex = 0,
		})
		corner(lip, Theme.cornerSmall)
		lip.Parent = button
	end

	local face = Kit.new("Frame", {
		Name = "Face",
		AnchorPoint = MID_ANCHOR,
		Position = CENTRE,
		Size = FULL,
		Active = false,
		BackgroundColor3 = Theme.white,
		BackgroundTransparency = if ghost then 1 else 0,
		BorderSizePixel = 0,
	}) :: Frame
	corner(face, Theme.cornerSmall)
	Kit.gradient(face, look.top, look.bottom)
	Kit.stroke(face, look.edge, Theme.stroke.button)
	local press = Kit.new("UIScale", { Name = "Press", Scale = 1, Parent = face }) :: UIScale

	local iconKind = props.icon
	local hasText = props.text ~= ""
	if iconKind ~= nil then
		Kit.icon(iconKind, {
			name = "Icon",
			size = if hasText then UDim2.fromScale(0.3, 0.76) else UDim2.fromScale(0.8, 0.8),
			position = if hasText then UDim2.fromScale(0.06, 0.5) else CENTRE,
			anchor = if hasText then Vector2.new(0, 0.5) else MID_ANCHOR,
			parent = face,
		})
	end
	local label = Kit.label({
		name = "Label",
		text = props.text,
		size = if iconKind ~= nil and hasText then UDim2.fromScale(0.56, 0.8) else UDim2.fromScale(0.9, 0.8),
		position = if iconKind ~= nil and hasText then UDim2.fromScale(0.4, 0.1) else UDim2.fromScale(0.05, 0.1),
		color = props.textColor or look.text,
		bold = true,
		role = props.role or "label",
	})
	label.Parent = face
	face.Parent = button

	-- Press motion: down on InputBegan, back on InputEnded or Activated. The tweens' guards re-assert the values,
	-- and a release always supersedes a press still in flight (one generation counter per instance and property).
	local motion = Theme.motion
	local sunk = UDim2.fromScale(0.5, 0.5 + Theme.lipDepth * SINK_SHARE)
	local down = false
	local function pressDown()
		down = true
		Kit.tween(press, motion.pressIn, { Scale = motion.pressScale }, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
		Kit.tween(face, motion.pressIn, { Position = sunk }, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	end
	local function pressUp()
		if not down then
			return
		end
		down = false
		Kit.tween(press, motion.pressOut, { Scale = 1 }, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
		Kit.tween(face, motion.pressOut, { Position = CENTRE }, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
	end
	local function isPress(input: any): boolean
		local kind = input and input.UserInputType
		return kind == Enum.UserInputType.Touch or kind == Enum.UserInputType.MouseButton1
	end
	Kit.connect(button, "InputBegan", function(input: any)
		if isPress(input) then
			pressDown()
		end
	end)
	Kit.connect(button, "InputEnded", function(input: any)
		if isPress(input) then
			pressUp()
		end
	end)

	local sound = props.sound
	local onActivated = props.onActivated
	button.Activated:Connect(function()
		pressUp()
		if sound ~= false then
			Kit.playSound(if sound ~= nil then sound else "uiButton")
		end
		if onActivated ~= nil then
			onActivated()
		end
	end)
	button.Parent = props.parent
	return button
end

-- The Label's text of a button made by Kit.button (the hit box's own Text stays ""); for any other TextButton,
-- its Text.
function Kit.setText(button: GuiButton, text: string)
	local label = faceLabel(button)
	if label ~= nil then
		label.Text = text
	elseif button:IsA("TextButton") then
		button.Text = text
	end
end

-- Every see-through-able part of an icon: frames that are not see-through at rest (a stroke-only ring is), their
-- strokes, and the medal's letter.
local function dimIcon(icon: Instance, transparency: number)
	for _, item in icon:GetDescendants() do
		if item:IsA("Frame") then
			if item.BackgroundTransparency < 1 then
				item.BackgroundTransparency = transparency
			end
		elseif item:IsA("UIStroke") then
			item.Transparency = transparency
		elseif item:IsA("TextLabel") then
			item.TextTransparency = transparency
		end
	end
end

-- Fades a button that cannot be used now (unaffordable, at the cap), or brings it back. It stays tappable, so
-- the caller can answer the tap with a flash (U6). Sets the attribute `Dimmed`, which a check can read. A button
-- with a Face dims its Face (and Lip) by Theme.dimBackground and its Label and Icon by Theme.dimText; any other
-- button fades its own background and text, as in chunk 3.
function Kit.setDimmed(button: GuiButton, dimmed: boolean)
	local face = Kit.face(button)
	if face ~= nil then
		local background = if dimmed then Theme.dimBackground else 0
		local text = if dimmed then Theme.dimText else 0
		if face.BackgroundTransparency < 1 then
			face.BackgroundTransparency = background
		end
		local lip = button:FindFirstChild("Lip")
		if lip ~= nil and lip:IsA("Frame") then
			lip.BackgroundTransparency = background
		end
		local label = face:FindFirstChild("Label")
		if label ~= nil and label:IsA("TextLabel") then
			label.TextTransparency = text
		end
		local icon = face:FindFirstChild("Icon")
		if icon ~= nil then
			dimIcon(icon, text)
		end
	else
		button.BackgroundTransparency = if dimmed then Theme.dimBackground else 0
		if button:IsA("TextButton") then
			button.TextTransparency = if dimmed then Theme.dimText else 0
		end
	end
	button:SetAttribute("Dimmed", dimmed)
end

-- Turns the background of `target`'s Face (or of `target` itself, if it has none) to `color`, then tweens it back
-- to its rest colour over `seconds` (default Theme.motion.fadeOut, 0.35 s). A Face rests at white under its
-- gradient; any other target at the colour it had when it was first flashed.
function Kit.flash(target: GuiObject, color: Color3, seconds: number?)
	local surface: GuiObject = target
	local rest: Color3
	local face = if target:IsA("GuiButton") then Kit.face(target) else nil
	if face ~= nil then
		surface = face
		rest = Theme.white
	else
		local key = keyOf(flashRest, target)
		rest = flashRest[key] or target.BackgroundColor3
		flashRest[key] = rest
	end
	surface.BackgroundColor3 = color
	Kit.tween(surface, seconds or Theme.motion.fadeOut, { BackgroundColor3 = rest })
end

-- Progress bar -----------------------------------------------------------------------------------------------------

-- A track with a fill that grows from the left. `set(fraction)` clamps to 0..1; with `tween` it slides.
function Kit.progressBar(props: ProgressBarProps): ProgressBar
	local root = Kit.new("Frame", {
		Name = props.name or "ProgressBar",
		Size = scaleOnly(props.size or FULL, "size", props.name),
		Position = scaleOnly(props.position or ORIGIN, "position", props.name),
		AnchorPoint = props.anchor or NO_ANCHOR,
		BackgroundColor3 = Theme.colors.panelAlt,
		BackgroundTransparency = 0,
		BorderSizePixel = 0,
		ClipsDescendants = true,
	}) :: Frame
	corner(root, Theme.cornerSmall)
	local fill = Kit.new("Frame", {
		Name = "Fill",
		Size = UDim2.fromScale(0, 1),
		Position = ORIGIN,
		BackgroundColor3 = props.color or Theme.colors.accent,
		BackgroundTransparency = 0,
		BorderSizePixel = 0,
		Parent = root,
	}) :: Frame
	corner(fill, Theme.cornerSmall)

	local running: Tween? = nil
	local function set(fraction: number, tween: boolean?)
		local clamped = if fraction == fraction then math.clamp(fraction, 0, 1) else 0
		local goal = UDim2.fromScale(clamped, 1)
		if running ~= nil then
			running:Cancel()
			running = nil
		end
		if tween then
			running = Kit.tween(fill, BAR_SECONDS, { Size = goal })
		else
			-- A tween still in flight must not put its older goal back.
			bump(fill, { Size = goal })
			fill.Size = goal
		end
	end

	root.Parent = props.parent
	return { root = root, set = set }
end

-- Centred window over a dim backdrop, with a title and a close button. Opening one closes any other.
-- Not in the Toy (Yard Toy Contract 4.1).
function Kit.modal(_props: ModalProps): Modal
	error("not implemented: Kit.modal")
end

-- Motion ----------------------------------------------------------------------------------------------------------

-- Creates and plays the tween, and returns it so the caller can cancel it. Default easing: Quad, Out. The goal is
-- guaranteed: task.delay(seconds + Theme.motion.restGuard) assigns it, unless this tween was cancelled; a property
-- that a newer Kit.tween or Kit.loop on the same instance has started on since is left to that newer one (see the
-- header). Nothing ever waits for Tween.Completed.
function Kit.tween(
	instance: Instance,
	seconds: number,
	goal: { [string]: any },
	style: Enum.EasingStyle?,
	direction: Enum.EasingDirection?
): Tween
	local info = TweenInfo.new(seconds, style or Enum.EasingStyle.Quad, direction or Enum.EasingDirection.Out)
	local tween = TweenService:Create(instance, info, goal)
	tween:Play()
	local generation = bump(instance, goal)
	task.delay(math.max(seconds, 0) + Theme.motion.restGuard, function()
		local owned = stillOwned(instance, goal, generation)
		if next(owned) == nil then
			return
		end
		local okState, state = pcall(function(): any
			return tween.PlaybackState
		end)
		if okState and state == Enum.PlaybackState.Cancelled then
			return
		end
		assign(instance, owned)
	end)
	return tween
end

-- Tweens `instance` from `rest` to `goal` and back for ever: TweenInfo(seconds, Sine, InOut, -1, true, delayTime).
-- `rest` is assigned first. stop() cancels the loop and assigns `rest` again. A loop supersedes any Kit.tween guard
-- still pending on the properties it drives (the keys of `goal` and `rest`).
function Kit.loop(
	instance: Instance,
	seconds: number,
	goal: { [string]: any },
	rest: { [string]: any },
	delayTime: number?
): LoopHandle
	bump(instance, goal, rest)
	assign(instance, rest)
	local info = TweenInfo.new(seconds, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true, delayTime or 0)
	local tween = TweenService:Create(instance, info, goal)
	tween:Play()
	local stopped = false
	local handle = {}
	function handle.stop(_self: LoopHandle)
		if stopped then
			return
		end
		stopped = true
		pcall(function()
			tween:Cancel()
		end)
		bump(instance, goal, rest)
		assign(instance, rest)
	end
	return handle :: LoopHandle
end

type Animation = {
	started: number,
	seconds: number,
	step: (alpha: number) -> (),
	done: (() -> ())?,
	ended: boolean,
	reachedOne: boolean,
}

local animations: { Animation } = {}
local heartbeat: RBXScriptConnection? = nil

local function removeAnimation(animation: Animation)
	local at = table.find(animations, animation)
	if at ~= nil then
		table.remove(animations, at)
	end
	local connection = heartbeat
	if #animations == 0 and connection ~= nil then
		heartbeat = nil
		connection:Disconnect()
	end
end

local function finish(animation: Animation)
	if animation.ended then
		return
	end
	animation.ended = true
	removeAnimation(animation)
	if not animation.reachedOne then
		animation.reachedOne = true
		local ok, err = pcall(animation.step, 1)
		if not ok then
			report(err)
		end
	end
	local done = animation.done
	if done ~= nil then
		local ok, err = pcall(done)
		if not ok then
			report(err)
		end
	end
end

local function onHeartbeat()
	local now = os.clock()
	for _, animation in table.clone(animations) do
		if animation.ended then
			continue
		end
		local alpha = math.clamp((now - animation.started) / animation.seconds, 0, 1)
		if alpha >= 1 then
			finish(animation)
		else
			local ok, err = pcall(animation.step, alpha)
			if not ok then
				report(err)
				finish(animation)
			end
		end
	end
end

-- Calls `step(alpha)` every Heartbeat with alpha from 0 to 1 over `seconds`, then `done`. All animations share one
-- Heartbeat connection, made lazily. step(1) and then `done` always run exactly once (a task.delay guard covers a
-- missing Heartbeat), unless the returned cancel function is called first.
function Kit.animate(seconds: number, step: (alpha: number) -> (), done: (() -> ())?): () -> ()
	local animation: Animation = {
		started = os.clock(),
		seconds = seconds,
		step = step,
		done = done,
		ended = false,
		reachedOne = false,
	}
	local function cancel()
		if not animation.ended then
			animation.ended = true
			removeAnimation(animation)
		end
	end
	if not (seconds > 0) then
		finish(animation)
		return cancel
	end
	table.insert(animations, animation)
	if heartbeat == nil then
		heartbeat = RunService.Heartbeat:Connect(onHeartbeat)
	end
	task.delay(seconds + Theme.motion.restGuard, finish, animation)
	return cancel
end

-- Counts `label`'s text from `from` to `to` over `seconds` (Quad Out), each value through `format`. Ends on
-- format(to). Returns the cancel function.
function Kit.countTo(label: TextLabel, from: number, to: number, seconds: number, format: (number) -> string): () -> ()
	return Kit.animate(seconds, function(alpha: number)
		local eased = 1 - (1 - alpha) * (1 - alpha)
		label.Text = format(from + (to - from) * eased)
	end, function()
		label.Text = format(to)
	end)
end

-- Pops `target`: its UIScale "Pop" jumps to `scale` (default Theme.motion.popScale) and goes back to 1 over
-- `seconds` (default popTime, Back Out). Does nothing when reduced motion is on.
function Kit.pop(target: GuiObject, scale: number?, seconds: number?)
	if Kit.reducedMotion() then
		return
	end
	local existing = target:FindFirstChild("Pop")
	local pop: UIScale
	if existing ~= nil and existing:IsA("UIScale") then
		pop = existing
	else
		pop = Kit.new("UIScale", { Name = "Pop", Scale = 1, Parent = target }) :: UIScale
	end
	pop.Scale = scale or Theme.motion.popScale
	Kit.tween(pop, seconds or Theme.motion.popTime, { Scale = 1 }, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
end

-- Wobbles `target`'s Rotation: a damped sine of `degrees` (default Theme.motion.wobbleDeg), three half-cycles over
-- `seconds` (default wobbleTime). Rests at Rotation 0. Does nothing when reduced motion is on.
function Kit.wobble(target: GuiObject, degrees: number?, seconds: number?)
	if Kit.reducedMotion() then
		return
	end
	local key = keyOf(wobbles, target)
	local running = wobbles[key]
	if running ~= nil then
		running()
	end
	local swing = degrees or Theme.motion.wobbleDeg
	local stop: (() -> ())? = nil
	local cancel = Kit.animate(seconds or Theme.motion.wobbleTime, function(alpha: number)
		target.Rotation = swing * math.sin(alpha * WOBBLE_HALF_CYCLES * math.pi) * (1 - alpha)
	end, function()
		target.Rotation = 0
		if stop ~= nil and wobbles[key] == stop then
			wobbles[key] = nil
		end
	end)
	local function stopNow()
		cancel()
		target.Rotation = 0
	end
	stop = stopNow
	wobbles[key] = stopNow
end

-- Engine access through pcall --------------------------------------------------------------------------------------

-- `instance[event]:Connect(fn)`, or nil when the event does not exist (an engine stand-in may lack it).
function Kit.connect(instance: Instance, event: string, fn: (...any) -> ()): RBXScriptConnection?
	local ok, connection = pcall(function(): any
		return (instance :: any)[event]:Connect(fn)
	end)
	return if ok then connection else nil
end

-- `instance:GetPropertyChangedSignal(property):Connect(fn)`, or nil when the stand-in lacks it.
function Kit.propertyChanged(instance: Instance, property: string, fn: () -> ()): RBXScriptConnection?
	local ok, connection = pcall(function(): any
		return instance:GetPropertyChangedSignal(property):Connect(fn)
	end)
	return if ok then connection else nil
end

-- The current camera's viewport height in pixels, or TextRoles.FALLBACK_HEIGHT when it is unreadable or under 200
-- (a camera not sized yet).
function Kit.viewportHeight(): number
	local ok, height = pcall(function(): number
		local camera = Workspace.CurrentCamera
		return if camera ~= nil then camera.ViewportSize.Y else 0
	end)
	if ok and type(height) == "number" and height >= 200 then
		return height
	end
	return TextRoles.FALLBACK_HEIGHT
end

-- The player's Reduced Motion setting (GuiService.ReducedMotionEnabled), false when it cannot be read.
function Kit.reducedMotion(): boolean
	local ok, enabled = pcall(function(): any
		return (game:GetService("GuiService") :: any).ReducedMotionEnabled
	end)
	return ok and enabled == true
end

-- Sound -------------------------------------------------------------------------------------------------------------

local soundPlayer: ((key: Sounds.Key, opts: SoundOpts?) -> ())? = nil
local soundEntries: { SoundEntry } = {}

-- Logs the call (Kit.soundLog), then hands it to the player SoundController registered, if any. Never throws.
function Kit.playSound(key: Sounds.Key, opts: SoundOpts?)
	local pitch = if opts ~= nil and opts.pitch ~= nil then opts.pitch else 1
	table.insert(soundEntries, { key = key, pitch = pitch, at = os.clock() })
	while #soundEntries > SOUND_LOG_SIZE do
		table.remove(soundEntries, 1)
	end
	local player = soundPlayer
	if player ~= nil then
		pcall(player, key, opts)
	end
end

-- Registers the function Kit.playSound hands its calls to (SoundController.play), or removes it with nil.
function Kit.setSoundPlayer(player: ((key: Sounds.Key, opts: SoundOpts?) -> ())?)
	soundPlayer = player
end

-- The last 64 Kit.playSound calls, oldest first (a copy).
function Kit.soundLog(): { SoundEntry }
	local copy: { SoundEntry } = {}
	for index, entry in soundEntries do
		copy[index] = { key = entry.key, pitch = entry.pitch, at = entry.at }
	end
	return copy
end

return Kit
