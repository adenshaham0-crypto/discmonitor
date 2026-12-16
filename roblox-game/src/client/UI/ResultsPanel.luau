--!strict
-- ResultsPanel: the end of a round (Round Toy Contract 3.9, chunk R1).
--
-- A ScreenGui named Results, shown while the round's `result` key is there. It keeps the board visible in the middle:
-- the medal plate and the points sit in the left column, Home in the right one. It shows and it asks; it decides
-- nothing: the medal comes in the `result` key (the server's Round.medalOf), and its colour from Theme.
--   Medal         a plate in the medal's colour with its name; attribute Medal
--   ResultPoints  the points; attribute Points
--   Home          sends "home"; a refusal flashes it
-- No offer, price or shop link ever appears here (Competitive Rounds Proposal, section 3). Next, the recipe chip and
-- the Keeper's line reveal are R2.
--
-- Requiring this module touches no player, camera or PlayerGui (Yard Toy Contract chunk 1 note); init does.

local RoundController = require(script.Parent.Parent.Controllers.RoundController)
local Kit = require(script.Parent.Kit)
local Theme = require(script.Parent.Theme)

local ResultsPanel = {}

-- The same columns as the Hud, so the yard stays in view.
local LEFT_WIDTH = 0.15
local RIGHT_WIDTH = 0.14
local FLASH_SECONDS = 0.35

-- The medal's name on its plate. Names of things, not instructions (U6).
local MEDAL_NAMES: { [string]: string } =
	{ none = "No medal", bronze = "Bronze", silver = "Silver", gold = "Gold", sun = "Sun" }

local built = false
local screen: ScreenGui? = nil
local root: Frame? = nil
local medalPlate: Frame? = nil
local medalLabel: TextLabel? = nil
local pointsLabel: TextLabel? = nil
local homeButton: TextButton? = nil
local homeColor: Color3? = nil
local sending = false

local function show()
	local frame, plate, medal, points = root, medalPlate, medalLabel, pointsLabel
	if frame == nil or plate == nil or medal == nil or points == nil then
		return
	end
	local result = RoundController.result()
	frame.Visible = result ~= nil and RoundController.mode() == "round"
	if result == nil then
		return
	end
	local name = result.medal
	plate.BackgroundColor3 = Theme.medal[name] or Theme.medal.none
	plate:SetAttribute("Medal", name)
	medal.Text = MEDAL_NAMES[name] or name
	points.Text = tostring(result.points)
	points:SetAttribute("Points", result.points)
end

local function flash(button: TextButton)
	local base = homeColor or button.BackgroundColor3
	homeColor = base
	button.BackgroundColor3 = Theme.colors.bad
	Kit.tween(button, FLASH_SECONDS, { BackgroundColor3 = base })
end

local function onHome()
	local button = homeButton
	if button == nil or sending then
		return
	end
	sending = true
	task.spawn(function()
		local outcome = RoundController.command("home")
		sending = false
		if not outcome.ok then
			flash(button)
		end
	end)
end

-- Builds the panel and subscribes it to RoundController. Called once by Main.client after Hud.init(). `parent` is for
-- a check that has no PlayerGui; Main passes nothing, and the ScreenGui goes to the local player's PlayerGui.
function ResultsPanel.init(parent: Instance?)
	if built then
		return
	end
	built = true
	local gui = Kit.screen("Results", nil, parent)
	screen = gui
	local safe = Kit.safeArea(gui)
	local frame = Kit.panel({
		name = "Panel",
		parent = safe,
		transparency = 1,
		rounded = false,
	})
	frame.Visible = false
	root = frame

	local plate = Kit.panel({
		name = "Medal",
		size = UDim2.fromScale(LEFT_WIDTH, 0.3),
		position = UDim2.fromScale(0, 0.05),
		parent = frame,
		color = Theme.medal.none,
		transparency = 0,
	})
	medalPlate = plate
	medalLabel = Kit.label({
		name = "MedalName",
		text = "",
		size = UDim2.fromScale(0.9, 0.5),
		position = UDim2.fromScale(0.05, 0.25),
		parent = plate,
		bold = true,
		color = Theme.colors.accentText,
	})
	pointsLabel = Kit.label({
		name = "ResultPoints",
		text = "",
		size = UDim2.fromScale(LEFT_WIDTH, 0.14),
		position = UDim2.fromScale(0, 0.38),
		parent = frame,
		bold = true,
		textSize = Theme.textBig,
		color = Theme.colors.text,
	})
	local home = Kit.button({
		name = "Home",
		text = "Home",
		size = UDim2.fromScale(RIGHT_WIDTH, 0.16),
		position = UDim2.fromScale(1, 1),
		anchor = Vector2.new(1, 1),
		parent = frame,
		onActivated = onHome,
	})
	homeColor = home.BackgroundColor3
	homeButton = home

	RoundController.resultChanged:connect(show)
	RoundController.modeChanged:connect(function()
		show()
	end)
	show()
end

-- The panel's ScreenGui, nil before init.
function ResultsPanel.screen(): ScreenGui?
	return screen
end

return ResultsPanel
