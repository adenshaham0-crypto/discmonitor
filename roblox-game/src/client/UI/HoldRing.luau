--!strict
-- HoldRing: the ring under a finger that shows a press turning into a hold (build/polish/spec.md 3.4).
--
-- The tap verb does not change: a tap acts on release, and a press held BuildController.HOLD_SECONDS (0.45 s) or
-- longer is a hold, decided on release. This only shows the hold coming. From BuildController.pressChanged:
--   * 0.12 s after the press began, if it is still down, the Ring appears centred under the finger (see "Where" below);
--   * from 0.12 s to 0.45 s its Fill grows from nothing to 0.7 of the ring and its Edge goes from transparency 0.6 to
--     0 (Kit.animate); at 0.45 s the Edge turns from trim to text (near white: Theme.colors.accent is the trim
--     itself, so it would not show) and the Ring pops (1.12): the press is a hold now;
--   * on release a ready ring pops and fades out in 0.15 s, any other ring fades out in 0.1 s.
-- At rest the Ring is not Visible, and every fade re-asserts that with a task.delay guard, so a stand-in without a
-- tween engine or a Heartbeat still ends hidden.
--
-- The hold hint (Onboarding's holdPiece cue; OnboardingController drives it): hint(screenX, screenY) plays the same
-- Ring at that point about every HINT_PERIOD seconds, as a real hold draws it: it appears, fills over the real hold
-- time (BuildController.HOLD_SECONDS), turns ready and pops, rests a beat and fades out. A cycle is skipped while a
-- press is down or the press's own ring is still showing, and a press takes the Ring over at once. clearHint() stops
-- the loop and hides a hint that is showing. The hint is the very Ring, never Active, so it blocks no input.
--
-- Where: a point arrives in GUI pixels, the space InputObject.Position and Camera:WorldToScreenPoint share with
-- GuiBase2d.AbsolutePosition (the CoreUISafeInsets space, whose origin is under the top bar). The Ring lives in the
-- full-screen Touch overlay, whose AbsolutePosition is that origin's offset from the screen's corner (negative on a
-- notched phone or under the top bar) and whose AbsoluteSize is the whole screen, so the Ring's Scale is the point
-- minus the overlay's AbsolutePosition, over its AbsoluteSize: one space end to end, notch or not. Camera.ViewportSize
-- is only the device safe area, so scaling by it put the Ring up to 30 px beside the finger on a notched phone. Only
-- when the overlay's AbsolutePosition or AbsoluteSize cannot be read (pcall: a stand-in) or is still 0 does the Ring
-- fall back to the point as a share of the viewport, plus the top inset of GuiService:GetGuiInset.
--
-- The Ring lives in the full-screen `Touch` overlay (Kit.overlay, DisplayOrder Theme.displayOrder.Touch): Scale only,
-- SizeConstraint RelativeYY so it stays round, never Active, nothing on it is tapped. Requiring this module touches no
-- player, camera or PlayerGui; init does, once. HoldRing has no start: init subscribes.

local GuiService = game:GetService("GuiService")
local Workspace = game:GetService("Workspace")

local BuildController = require(script.Parent.Parent.Controllers.BuildController)
local Kit = require(script.Parent.Kit)
local Theme = require(script.Parent.Theme)

-- Seconds after the press began at which the ring appears.
local APPEAR_AFTER = 0.12
-- The ring's size as a share of the viewport's height, and its Edge in pixels.
local RING_SIZE = 0.16
local EDGE_PX = 3
-- The Edge's transparency when the ring appears; it reaches 0 at the hold.
local EDGE_START = 0.6
-- The Fill's largest size, as a share of the ring, and its transparency.
local FILL_MAX = 0.7
local FILL_TRANSPARENCY = 0.5
-- The pop at the hold and on a ready release.
local READY_POP = 1.12
-- Fade-out seconds on release: a ready ring, any other ring.
local FADE_READY = 0.15
local FADE_OTHER = 0.1
-- The hold hint: seconds from one cycle's start to the next, and how long a cycle shows the ready ring before it
-- fades (in FADE_READY).
local HINT_PERIOD = 2
local HINT_READY_SECONDS = 0.25

local HoldRing = {}

local initialized = false
local overlay: ScreenGui? = nil
local ring: Frame? = nil
local edge: UIStroke? = nil
local fill: Frame? = nil
-- Bumped on every pressChanged and every hint cycle, so a timer or animation of an older press or cycle leaves the
-- ring alone.
local generation = 0
-- Whether the ring is showing the current press, and whether that press reached the hold.
local shown = false
local ready = false
-- Cancels the running grow or fade animation.
local cancelMotion: (() -> ())? = nil
-- The hold hint: its point in GUI pixels (nil: no hint), whether its loop runs, the loop's token (bumped by clearHint,
-- so an older loop stops), whether a press is down (pressChanged gave a Press and not yet nil), and whether the ring
-- is showing a hint cycle now.
local hintX: number? = nil
local hintY: number? = nil
local hintLooping = false
local hintToken = 0
local pressDown = false
local hinting = false

local function stopMotion()
	local cancel = cancelMotion
	cancelMotion = nil
	if cancel ~= nil then
		cancel()
	end
end

-- The viewport in pixels, or nil when the camera is not there or not sized yet.
local function viewport(): Vector2?
	local ok, size = pcall(function(): Vector2?
		local camera = Workspace.CurrentCamera
		return if camera ~= nil then camera.ViewportSize else nil
	end)
	if ok and size ~= nil and size.X >= 1 and size.Y >= 1 then
		return size
	end
	return nil
end

-- The top inset (GuiService:GetGuiInset), 0 when it cannot be read.
local function topInset(): number
	local ok, topLeft = pcall(function(): Vector2
		return (GuiService:GetGuiInset())
	end)
	if ok and typeof(topLeft) == "Vector2" then
		return topLeft.Y
	end
	return 0
end

-- The Touch overlay's top-left corner and size in GUI pixels (GuiBase2d.AbsolutePosition and AbsoluteSize), or nil
-- when they cannot be read (a stand-in throws) or the size is not known yet.
local function overlayRect(): (Vector2?, Vector2?)
	local screen = overlay
	if screen == nil then
		return nil, nil
	end
	local ok, corner, extent = pcall(function(): (Vector2, Vector2)
		return screen.AbsolutePosition, screen.AbsoluteSize
	end)
	if ok and typeof(corner) == "Vector2" and typeof(extent) == "Vector2" and extent.X >= 1 and extent.Y >= 1 then
		return corner, extent
	end
	return nil, nil
end

-- The Ring's Position for a point in GUI pixels (see "Where" in the header), or nil when neither the overlay nor the
-- viewport can be measured.
local function placeAt(screenX: number, screenY: number): UDim2?
	local corner, extent = overlayRect()
	if corner ~= nil and extent ~= nil then
		return UDim2.fromScale((screenX - corner.X) / extent.X, (screenY - corner.Y) / extent.Y)
	end
	local size = viewport()
	if size == nil then
		return nil
	end
	return UDim2.fromScale(screenX / size.X, (screenY + topInset()) / size.Y)
end

-- The rest state: hidden, if no newer press owns the ring.
local function rest(mine: number)
	local frame = ring
	if frame ~= nil and generation == mine then
		shown, ready = false, false
		frame.Visible = false
	end
end

-- 0.12 s into press `mine`: shows the ring under the finger and grows it until the hold.
local function appear(mine: number, press: BuildController.Press)
	local frame, stroke, inner = ring, edge, fill
	if generation ~= mine or frame == nil or stroke == nil or inner == nil then
		return
	end
	local position = placeAt(press.screenX, press.screenY)
	if position == nil then
		return
	end
	frame.Position = position
	stroke.Color = Theme.colors.primary
	stroke.Transparency = EDGE_START
	inner.Size = UDim2.fromScale(0, 0)
	inner.BackgroundTransparency = FILL_TRANSPARENCY
	shown, ready = true, false
	frame.Visible = true
	stopMotion()
	local seconds = math.max(press.began + press.hold - os.clock(), 0)
	cancelMotion = Kit.animate(seconds, function(alpha: number)
		if generation == mine then
			inner.Size = UDim2.fromScale(FILL_MAX * alpha, FILL_MAX * alpha)
			stroke.Transparency = EDGE_START * (1 - alpha)
		end
	end, function()
		if generation == mine and shown then
			ready = true
			stroke.Color = Theme.colors.text
			Kit.pop(frame, READY_POP)
		end
	end)
end

-- The press ended: a ready ring pops and fades in FADE_READY, any other in FADE_OTHER; a ring not shown stays hidden.
local function release(mine: number)
	local frame, stroke, inner = ring, edge, fill
	stopMotion()
	if frame == nil or stroke == nil or inner == nil then
		return
	end
	if not shown then
		rest(mine)
		return
	end
	local seconds = if ready then FADE_READY else FADE_OTHER
	if ready then
		Kit.pop(frame, READY_POP)
	end
	local edgeFrom, fillFrom = stroke.Transparency, inner.BackgroundTransparency
	cancelMotion = Kit.animate(seconds, function(alpha: number)
		if generation == mine then
			stroke.Transparency = edgeFrom + (1 - edgeFrom) * alpha
			inner.BackgroundTransparency = fillFrom + (1 - fillFrom) * alpha
		end
	end, function()
		rest(mine)
	end)
	task.delay(seconds + Theme.motion.restGuard, rest, mine)
end

local function onPressChanged(press: BuildController.Press?)
	generation += 1
	local mine = generation
	-- A hint cycle never outlives a press change: the press owns the ring now (a hint shows only while none is down).
	hinting = false
	pressDown = press ~= nil
	if press == nil then
		release(mine)
		return
	end
	-- A new press takes the ring over at once, from hidden.
	stopMotion()
	shown, ready = false, false
	local frame = ring
	if frame ~= nil then
		frame.Visible = false
	end
	local delay = math.max(press.began + APPEAR_AFTER - os.clock(), 0)
	task.delay(delay, appear, mine, press)
end

-- The hold hint ------------------------------------------------------------------------------------------------------

-- The rest state of hint cycle `mine`: hidden, if no newer press or cycle owns the ring.
local function restHint(mine: number)
	local frame = ring
	if frame ~= nil and generation == mine and hinting then
		hinting = false
		frame.Visible = false
	end
end

-- Hint cycle `mine` reached its end: the ready ring fades out in FADE_READY.
local function fadeHint(mine: number)
	local frame, stroke, inner = ring, edge, fill
	if frame == nil or stroke == nil or inner == nil or generation ~= mine or not hinting then
		return
	end
	stopMotion()
	local edgeFrom, fillFrom = stroke.Transparency, inner.BackgroundTransparency
	cancelMotion = Kit.animate(FADE_READY, function(alpha: number)
		if generation == mine then
			stroke.Transparency = edgeFrom + (1 - edgeFrom) * alpha
			inner.BackgroundTransparency = fillFrom + (1 - fillFrom) * alpha
		end
	end, function()
		restHint(mine)
	end)
end

-- One hint cycle at the hint's point, as a real hold draws the Ring: it appears, fills over HOLD_SECONDS, turns ready
-- and pops, then fades. Nothing while a press is down, the press's ring still shows, or a cycle still runs.
local function playHint()
	local frame, stroke, inner = ring, edge, fill
	local x, y = hintX, hintY
	if frame == nil or stroke == nil or inner == nil or x == nil or y == nil or pressDown or shown or hinting then
		return
	end
	local position = placeAt(x, y)
	if position == nil then
		return
	end
	generation += 1
	local mine = generation
	stopMotion()
	hinting = true
	frame.Position = position
	stroke.Color = Theme.colors.primary
	stroke.Transparency = EDGE_START
	inner.Size = UDim2.fromScale(0, 0)
	inner.BackgroundTransparency = FILL_TRANSPARENCY
	frame.Visible = true
	local grow = BuildController.HOLD_SECONDS
	cancelMotion = Kit.animate(grow, function(alpha: number)
		if generation == mine then
			inner.Size = UDim2.fromScale(FILL_MAX * alpha, FILL_MAX * alpha)
			stroke.Transparency = EDGE_START * (1 - alpha)
		end
	end, function()
		if generation == mine and hinting then
			stroke.Color = Theme.colors.text
			Kit.pop(frame, READY_POP)
			task.delay(HINT_READY_SECONDS, fadeHint, mine)
		end
	end)
	task.delay(grow + HINT_READY_SECONDS + FADE_READY + Theme.motion.restGuard, restHint, mine)
end

-- The hint loop of `token`: a cycle now, the next one HINT_PERIOD later, until clearHint.
local function hintTick(token: number)
	if token ~= hintToken or hintX == nil then
		return
	end
	task.delay(HINT_PERIOD, hintTick, token)
	playHint()
end

-- Builds the Touch overlay and its Ring (hidden) and listens to BuildController.pressChanged. `parent` defaults to
-- the local player's PlayerGui. A second call does nothing.
function HoldRing.init(parent: Instance?)
	if initialized then
		return
	end
	initialized = true
	local screen = Kit.overlay("Touch", Theme.displayOrder.Touch, parent)
	local frame = Kit.new("Frame", {
		Name = "Ring",
		Size = UDim2.fromScale(RING_SIZE, RING_SIZE),
		SizeConstraint = Enum.SizeConstraint.RelativeYY,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Active = false,
		Visible = false,
	}) :: Frame
	Kit.new("UICorner", { CornerRadius = UDim.new(0.5, 0), Parent = frame })
	local stroke = Kit.stroke(frame, Theme.colors.primary, EDGE_PX)
	stroke.Transparency = EDGE_START
	local inner = Kit.new("Frame", {
		Name = "Fill",
		Size = UDim2.fromScale(0, 0),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		BackgroundColor3 = Theme.colors.primary,
		BackgroundTransparency = FILL_TRANSPARENCY,
		BorderSizePixel = 0,
		Active = false,
		Parent = frame,
	}) :: Frame
	Kit.new("UICorner", { CornerRadius = UDim.new(0.5, 0), Parent = inner })
	frame.Parent = screen
	overlay, ring, edge, fill = screen, frame, stroke, inner
	BuildController.pressChanged:connect(onPressChanged)
end

-- The Ring, or nil before init.
function HoldRing.ring(): Frame?
	return ring
end

-- Shows the hold hint at (screenX, screenY), in GUI pixels (Camera:WorldToScreenPoint, as InputObject.Position): a
-- cycle at once if the loop is not running yet (and no press is down), then about every HINT_PERIOD seconds. A call
-- while the loop runs only moves the point; the next cycle uses it. A point that is not a finite number is ignored.
function HoldRing.hint(screenX: number, screenY: number)
	if
		type(screenX) ~= "number"
		or type(screenY) ~= "number"
		or screenX ~= screenX
		or screenY ~= screenY
		or math.abs(screenX) == math.huge
		or math.abs(screenY) == math.huge
	then
		return
	end
	hintX, hintY = screenX, screenY
	if hintLooping then
		return
	end
	hintLooping = true
	hintToken += 1
	hintTick(hintToken)
end

-- Stops the hold hint and hides a cycle that is showing. A press's ring is left alone.
function HoldRing.clearHint()
	hintX, hintY = nil, nil
	hintLooping = false
	hintToken += 1
	if hinting then
		hinting = false
		generation += 1
		stopMotion()
		local frame = ring
		if frame ~= nil then
			frame.Visible = false
		end
	end
end

-- The hold hint's point in GUI pixels, or nil, nil when there is no hint.
function HoldRing.hintPoint(): (number?, number?)
	return hintX, hintY
end

return HoldRing
