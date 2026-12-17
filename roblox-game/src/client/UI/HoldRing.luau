--!strict
-- HoldRing: the ring under a finger that shows a press turning into a hold (build/polish/spec.md 3.4).
--
-- The tap verb does not change: a tap acts on release, and a press held BuildController.HOLD_SECONDS (0.45 s) or
-- longer is a hold, decided on release. This only shows the hold coming. From BuildController.pressChanged:
--   * 0.12 s after the press began, if it is still down, the Ring appears centred under the finger (its InputObject
--     position as a share of the viewport, plus the top inset of GuiService:GetGuiInset, because the Touch overlay
--     ignores the inset and InputObject.Position does not);
--   * from 0.12 s to 0.45 s its Fill grows from nothing to 0.7 of the ring and its Edge goes from transparency 0.6 to
--     0 (Kit.animate); at 0.45 s the Edge turns from trim to text (near white: Theme.colors.accent is the trim
--     itself, so it would not show) and the Ring pops (1.12): the press is a hold now;
--   * on release a ready ring pops and fades out in 0.15 s, any other ring fades out in 0.1 s.
-- At rest the Ring is not Visible, and every fade re-asserts that with a task.delay guard, so a stand-in without a
-- tween engine or a Heartbeat still ends hidden.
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

local HoldRing = {}

local initialized = false
local ring: Frame? = nil
local edge: UIStroke? = nil
local fill: Frame? = nil
-- Bumped on every pressChanged, so a timer or animation of an older press leaves the ring alone.
local generation = 0
-- Whether the ring is showing the current press, and whether that press reached the hold.
local shown = false
local ready = false
-- Cancels the running grow or fade animation.
local cancelMotion: (() -> ())? = nil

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
	local size = viewport()
	if size == nil then
		return
	end
	frame.Position = UDim2.fromScale(press.screenX / size.X, (press.screenY + topInset()) / size.Y)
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
	ring, edge, fill = frame, stroke, inner
	BuildController.pressChanged:connect(onPressChanged)
end

-- The Ring, or nil before init.
function HoldRing.ring(): Frame?
	return ring
end

return HoldRing
