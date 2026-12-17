--!strict
-- TransitionController: the in-between moments (build/polish/spec.md 3.5, P5).
--
-- init() makes the full-screen layer Fade (Kit.overlay, Theme.displayOrder.Fade = 90) with two Frames, both full
-- screen, never interactive (Active false) and hidden at rest (Visible false, BackgroundTransparency 1):
--   * Cover, in Theme.colors.background: on every mode change after the first mode this client knew (yard to round,
--     round to yard), it shows at transparency 0 and fades to 1 over COVER_SECONDS, then hides. It hides the swap of
--     the yard and the board.
--   * Flash, in Theme.colors.text: when a round's result arrives and the round ended by time, it shows at
--     FLASH_FROM and fades to 1 over FLASH_SECONDS, then hides. This is the time-up hit-stop; it never delays the
--     results, which show at once under it.
-- Each fade is a Kit.tween, whose guard assigns the end value even where tweens do not run, and each hide is a
-- task.delay at the same moment (the duration plus Theme.motion.restGuard); a newer fade of the same frame takes over
-- from an older one's hide.
--
-- "The first mode" is the mode RoundController reports when start() runs: RoundController fires modeChanged only on
-- a change, so every fire after start() is a real swap and gets the Cover.
--
-- Requiring this module touches no player, camera or PlayerGui (the chunk 2 rule); only init does. No handler throws.

local Kit = require(script.Parent.Parent.UI.Kit)
local Theme = require(script.Parent.Parent.UI.Theme)
local RoundController = require(script.Parent.RoundController)

local SCREEN_NAME = "Fade"
local COVER_SECONDS = 0.45
local FLASH_FROM = 0.75
local FLASH_SECONDS = 0.25

local TransitionController = {}

local initialized = false
local started = false
local coverFrame: Frame? = nil
local flashFrame: Frame? = nil
-- The newest fade of each frame; an older fade's hide leaves a newer one alone.
local coverRun = 0
local flashRun = 0
-- The mode last seen, and whether a result was in at the last look.
local lastMode: string? = nil
local hadResult = false

local function layer(screen: ScreenGui, name: string, color: Color3, zIndex: number): Frame
	return Kit.new("Frame", {
		Name = name,
		Size = UDim2.fromScale(1, 1),
		Position = UDim2.fromScale(0, 0),
		AnchorPoint = Vector2.new(0, 0),
		Active = false,
		BackgroundColor3 = color,
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Visible = false,
		ZIndex = zIndex,
		Parent = screen,
	}) :: Frame
end

-- Builds the Fade layer with Cover and Flash, both hidden. Idempotent.
function TransitionController.init()
	if initialized then
		return
	end
	initialized = true
	local ok, screen = pcall(function(): ScreenGui
		return Kit.overlay(SCREEN_NAME, Theme.displayOrder.Fade)
	end)
	if not ok then
		return
	end
	coverFrame = layer(screen, "Cover", Theme.colors.background, 1)
	flashFrame = layer(screen, "Flash", Theme.colors.text, 2)
end

-- Shows `frame` at transparency `from`, fades it to 1 over `seconds` and hides it at the end, unless `isCurrent()`
-- says a newer fade of the same frame has started since.
local function fade(frame: Frame, from: number, seconds: number, isCurrent: () -> boolean)
	pcall(function()
		frame.BackgroundTransparency = from
		frame.Visible = true
		Kit.tween(frame, seconds, { BackgroundTransparency = 1 })
	end)
	task.delay(seconds + Theme.motion.restGuard, function()
		if isCurrent() then
			pcall(function()
				frame.Visible = false
			end)
		end
	end)
end

local function playCover()
	local frame = coverFrame
	if frame == nil then
		return
	end
	coverRun += 1
	local run = coverRun
	fade(frame, 0, COVER_SECONDS, function(): boolean
		return run == coverRun
	end)
end

local function playFlash()
	local frame = flashFrame
	if frame == nil then
		return
	end
	flashRun += 1
	local run = flashRun
	fade(frame, FLASH_FROM, FLASH_SECONDS, function(): boolean
		return run == flashRun
	end)
end

local function onMode(mode: string)
	if mode == lastMode then
		return
	end
	lastMode = mode
	playCover()
end

local function onResult(result: any)
	local fresh = result ~= nil and not hadResult
	hadResult = result ~= nil
	if fresh and type(result) == "table" and result.endedBy == "time" then
		playFlash()
	end
end

-- Follows RoundController: the Cover on every mode change, the Flash on a result that ended by time. Idempotent.
function TransitionController.start()
	if started then
		return
	end
	started = true
	lastMode = RoundController.mode()
	hadResult = RoundController.result() ~= nil
	RoundController.modeChanged:connect(function(mode: string)
		pcall(onMode, mode)
	end)
	RoundController.resultChanged:connect(function(result: any)
		pcall(onResult, result)
	end)
end

-- The Cover frame, or nil before init (or when the layer could not be made).
function TransitionController.cover(): Frame?
	return coverFrame
end

return TransitionController
