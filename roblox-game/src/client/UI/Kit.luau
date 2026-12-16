--!strict
-- Kit: the handful of constructors every screen is built from. There are no images and no Studio-made UI;
-- each helper creates instances in code, styled from Theme.
--
-- Responsible for the things that must be the same everywhere (Yard Toy Contract 4.5, U1 to U3):
--   * every size and position is Scale; Kit refuses a size or position with a pixel part. No UIScale;
--   * every button carries a UISizeConstraint with a minimum of Theme.touchMin (44 px) both ways;
--   * every piece of text is scaled to its box and carries a UITextSizeConstraint (Theme.textMin to textMax);
--   * one ScreenGui per screen, ResetOnSpawn = false, ScreenInsets = CoreUISafeInsets, holding one full-size
--     Frame named `Safe` padded by Theme.safeMargin; callers parent everything to Kit.safeArea(screen);
--   * every colour and font comes from Theme (D52);
--   * a press response on every button (AutoButtonColor darkens it while pressed), never hover-only;
--   * the Parent is set last.
-- Callers give every button and panel a stable Name, because engine checks find them by name.
--
-- Requiring Kit touches no player, camera or PlayerGui (the chunk 2 rule), so a server task can require it.
-- Only Kit.screen without a parent reads Players.LocalPlayer, when it is called.
--
-- Built in chunk 3: new, screen, safeArea, panel, label, button, setDimmed, progressBar, tween. modal and
-- playSound keep throwing: the Toy has no window and no sound.

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")

local Theme = require(script.Parent.Theme)

local Kit = {}

export type PanelProps = {
	name: string?,
	size: UDim2?,
	position: UDim2?,
	anchor: Vector2?,
	parent: Instance?,
	color: Color3?,
	-- 0 is solid, 1 invisible. Default 0.15: panels are dark and a little see-through.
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
	textSize: number?,
	bold: boolean?,
	color: Color3?,
	align: Enum.TextXAlignment?,
}

export type ButtonProps = {
	text: string,
	name: string?,
	size: UDim2?,
	position: UDim2?,
	anchor: Vector2?,
	parent: Instance?,
	color: Color3?,
	textColor: Color3?,
	-- The largest the text may grow to, in pixels. Default Theme.textMax.
	textSize: number?,
	onActivated: (() -> ())?,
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

export type SoundKind = "click" | "success" | "error" | "coin"

-- The name of the full-size Frame inside every Kit screen (U2).
Kit.SAFE_NAME = "Safe"

-- How long the progress bar takes to slide to a new value, in seconds.
local BAR_SECONDS = 0.25

local FULL = UDim2.fromScale(1, 1)
local ORIGIN = UDim2.fromScale(0, 0)
local NO_ANCHOR = Vector2.new(0, 0)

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

local function corner(parent: Instance, radius: UDim)
	Kit.new("UICorner", { CornerRadius = radius, Parent = parent })
end

local function textLimit(parent: Instance, maxSize: number?)
	local max = math.max(maxSize or Theme.textMax, Theme.textMin)
	Kit.new("UITextSizeConstraint", { MinTextSize = Theme.textMin, MaxTextSize = max, Parent = parent })
end

-- A ScreenGui named `name` with ResetOnSpawn = false and ScreenInsets = CoreUISafeInsets, which keeps its
-- contents clear of the notch, the screen corners and Roblox's top-bar buttons. It holds one full-size,
-- see-through Frame named `Safe`, padded by Theme.safeMargin on every side; parent everything to
-- Kit.safeArea(screen). `parent` defaults to the local player's PlayerGui (read only now, never at require
-- time); a server task passes a Folder of its own.
function Kit.screen(name: string, displayOrder: number?, parent: Instance?): ScreenGui
	local target: Instance? = parent
	if target == nil then
		local player = Players.LocalPlayer
		if player == nil then
			error("Kit.screen: no local player; pass a parent (a server task has no PlayerGui)", 2)
		end
		target = player:WaitForChild("PlayerGui")
	end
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

-- The `Safe` frame of a screen made by Kit.screen (U2). Throws if there is none.
function Kit.safeArea(screen: ScreenGui): Frame
	local safe = screen:FindFirstChild(Kit.SAFE_NAME)
	if safe == nil or not safe:IsA("Frame") then
		error(`Kit.safeArea: {screen:GetFullName()} has no {Kit.SAFE_NAME} frame; make it with Kit.screen`, 2)
	end
	return safe
end

-- A dark, rounded frame. Default: fills its parent.
function Kit.panel(props: PanelProps): Frame
	local frame = Kit.new("Frame", {
		Name = props.name or "Panel",
		Size = scaleOnly(props.size or FULL, "size", props.name),
		Position = scaleOnly(props.position or ORIGIN, "position", props.name),
		AnchorPoint = props.anchor or NO_ANCHOR,
		Active = false, -- does not sink input; see Kit.screen
		BackgroundColor3 = props.color or Theme.colors.panel,
		BackgroundTransparency = props.transparency or 0.15,
		BorderSizePixel = 0,
	}) :: Frame
	if props.rounded ~= false then
		corner(frame, Theme.corner)
	end
	frame.Parent = props.parent
	return frame
end

-- Text on a see-through background, scaled to its box and kept between Theme.textMin and `textSize`.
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
		FontFace = if props.bold then Theme.fontBold else Theme.font,
		TextColor3 = props.color or Theme.colors.text,
		TextScaled = true,
		TextWrapped = true,
		TextXAlignment = props.align or Enum.TextXAlignment.Center,
		TextYAlignment = Enum.TextYAlignment.Center,
	}) :: TextLabel
	textLimit(label, props.textSize)
	label.Parent = props.parent
	return label
end

-- A rounded button, at least Theme.touchMin pixels both ways whatever its Scale size gives. AutoButtonColor
-- darkens it while pressed, on touch and mouse alike. `onActivated` is connected to Activated, which fires for
-- touch, mouse and gamepad. No click sound: Kit.playSound is not built in the Toy.
function Kit.button(props: ButtonProps): TextButton
	local button = Kit.new("TextButton", {
		Name = props.name or "Button",
		Text = props.text,
		Size = scaleOnly(props.size or FULL, "size", props.name),
		Position = scaleOnly(props.position or ORIGIN, "position", props.name),
		AnchorPoint = props.anchor or NO_ANCHOR,
		BackgroundColor3 = props.color or Theme.colors.accent,
		BackgroundTransparency = 0,
		BorderSizePixel = 0,
		AutoButtonColor = true,
		FontFace = Theme.fontBold,
		TextColor3 = props.textColor or Theme.colors.accentText,
		TextScaled = true,
		TextWrapped = true,
	}) :: TextButton
	corner(button, Theme.cornerSmall)
	Kit.new("UISizeConstraint", {
		MinSize = Vector2.new(Theme.touchMin, Theme.touchMin),
		Parent = button,
	})
	textLimit(button, props.textSize)
	local onActivated = props.onActivated
	if onActivated ~= nil then
		button.Activated:Connect(function()
			onActivated()
		end)
	end
	button.Parent = props.parent
	return button
end

-- Fades a button that cannot be used now (unaffordable, at the cap), or brings it back. It stays tappable, so
-- the caller can answer the tap with a flash (U6). Sets the attribute `Dimmed`, which a check can read.
function Kit.setDimmed(button: GuiButton, dimmed: boolean)
	button.BackgroundTransparency = if dimmed then Theme.dimBackground else 0
	if button:IsA("TextButton") then
		button.TextTransparency = if dimmed then Theme.dimText else 0
	end
	button:SetAttribute("Dimmed", dimmed)
end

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

-- Creates and plays the tween, and returns it so the caller can wait for it or cancel it. Default easing: Quad,
-- Out.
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
	return tween
end

-- Built-in rbxasset sounds only. Silently does nothing if the sound is missing.
-- Not in the Toy (Yard Toy Contract 4.1).
function Kit.playSound(_kind: SoundKind)
	error("not implemented: Kit.playSound")
end

return Kit
