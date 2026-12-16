--!strict
-- Hud: everything that is on screen all the time.
--
-- Yard Toy Contract 4.5 (U1 to U6) and chunk 3. It shows and it asks; it decides nothing:
--   * every number and every greyed button comes from HudModel (pure, with a Lune spec), fed with the mirror
--     session. The counter shows SessionController.glow(), Glow moved smoothly forward from the server's last
--     sample. Buttons are greyed against SessionController.paidGlow(), the Glow the server has already paid at
--     its last whole second, because the server settles only at whole seconds: judged on glow(), a button lit up
--     to one second of income before the server would accept the purchase (chunk 3 review; contract 4.5 names
--     glow(), see the chunk 3 note). So a button can light up to one second after the counter passes its price;
--   * while a purchase is on its way (BuildController.purchasePending), Upgrade is greyed, so a double tap does
--     not buy twice;
--   * the tray calls BuildController.setTool, the bar calls BuildController.upgradeSelection and
--     pickUpSelection, which send through SessionController.act.
-- A tap on a button that cannot be used now flashes it red and does nothing else (U6: no text, no Toast).
--
-- Chunk 3 builds the Toy subset: `Glow`, `Rate`, `RatePop`, `Tray` with `Tray_mirror` and `Tray_crystal`, and
-- `Bar` with `Upgrade` and `PickUp` (U5 names). Expand, Tray_prism, Tray_lens (chunk 4) and the goal chip
-- (chunk 5) come later. The Beacon meter and the Sunrise, Yard View and Shop buttons are Stage 2.
--
-- Layout (U4, landscape): the yard keeps the full height of the screen in the middle. Glow, the rate and the
-- rate pop sit at the top of the left column, the selected-piece bar (Upgrade above Pick up) at the bottom of
-- it, the tray in the right column.
-- Everything is parented to Kit.safeArea, whose ScreenGui keeps clear of the notch, the corners and Roblox's
-- top-bar buttons (U2). Every size and position is Scale (U1); Kit gives each button its 44 px minimum.
--
-- Each tray button carries attributes a check can read without parsing text: `Price`, `Owned`, `Cap`, `InBag`,
-- `Usable`, `Selected` (and Kit's `Dimmed`). The Glow label carries `Glow`, the number it shows before rounding.
--
-- Round Toy R1 (Round Toy Contract 3.9). In yard mode the right column gains `Play` (text "Round") at its bottom,
-- shown once HudModel.playVisible says so and pulsing until the first round of the visit. In round mode the HUD
-- shows, from HudModel.round: `Timer` (top of the left column, gold in the last seconds; attributes Seconds, Gold),
-- `Score` (a vertical bar: ScoreFill for the live points, ScoreBest for the server's best, Ghost for the pace line
-- labelled "Pace", and Tick_bronze, Tick_silver, Tick_gold, Tick_sun; attributes Points, Best, Ghost), `Points`
-- under it, `Done`, the `Countdown` over the yard (attribute Count), and the tray with bag counts only (no prices,
-- dimmed at 0). The bar keeps Pick up only. Hidden in round mode: Glow, Rate, Upgrade, Play and every price. Once
-- the round's `result` arrives the round elements hide and ResultsPanel takes over. RatePop shows the change in
-- points of each edit ("+120").
--
-- Requiring this module touches no player, camera or PlayerGui (contract chunk 1 note); init does.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Balance = require(ReplicatedStorage.Shared.Config.Balance)
local Game = require(ReplicatedStorage.Shared.Logic.Game)
local HudModel = require(ReplicatedStorage.Shared.Logic.HudModel)
local Round = require(ReplicatedStorage.Shared.Logic.Round)

local BuildController = require(script.Parent.Parent.Controllers.BuildController)
local RoundController = require(script.Parent.Parent.Controllers.RoundController)
local SessionController = require(script.Parent.Parent.Controllers.SessionController)
local Kit = require(script.Parent.Kit)
local Theme = require(script.Parent.Theme)

local Hud = {}

-- Column widths, as a share of the safe area. Measured on the pose YardView builds (chunk 2 maths): on a
-- 667 x 375 screen at 5x5 the yard's tiles start about 182 px from the left edge (the porch, which is not a
-- tile, from about 106 px) and end about 560 px from it, so the left column stays under about 105 px and the
-- right one is about 91 px wide, at least Theme.touchMin. On an iPhone 16 in landscape (852 x 393) there is more
-- room on both sides even after the notch inset.
local LEFT_WIDTH = 0.15
local RIGHT_WIDTH = 0.14

-- How often the counter and the greying are brought up to date. At 0.1 s the counter is never more than a
-- tenth of a second of income behind (contract chunk 3: within one second of income of the server).
local REFRESH_SECONDS = 0.1
-- How long a refusal flash and a rate pop last.
local FLASH_SECONDS = 0.35
local POP_SECONDS = 1.2

-- The names on the tray buttons. Names of things, not instructions (U6).
local TITLES: { [string]: string } = { mirror = "Mirror", crystal = "Crystal", prism = "Prism", lens = "Lens" }

-- The round HUD's left column, top to bottom, as shares of the safe area's height. The selected-piece bar keeps
-- the bottom 0.36 (from 0.64), so nothing here reaches it.
local TIMER_HEIGHT = 0.1
local SCORE_TOP, SCORE_HEIGHT = 0.11, 0.3
local POINTS_TOP, POINTS_HEIGHT = 0.42, 0.08
local DONE_TOP, DONE_HEIGHT = 0.51, 0.12
-- The bar's track takes this share of the column's width; the labels sit to its right.
local TRACK_WIDTH = 0.32
-- Play, at the bottom of the right column.
local PLAY_HEIGHT = 0.16
-- How fast Play pulses until the first round, in cycles a second.
local PULSE_RATE = 1.2
local MEDALS = { "bronze", "silver", "gold", "sun" }

type TrayButton = { button: TextButton, price: TextLabel, count: TextLabel, bag: TextLabel, stroke: UIStroke }

local built = false
local screen: ScreenGui? = nil
local glowLabel: TextLabel? = nil
local rateLabel: TextLabel? = nil
local ratePop: TextLabel? = nil
local bar: Frame? = nil
local upgradeButton: TextButton? = nil
local upgradePrice: TextLabel? = nil
local upgradeTitle: TextLabel? = nil
local pickUpButton: TextButton? = nil
local trayButtons: { [string]: TrayButton } = {}
-- The colour each button returns to after a flash.
local baseColors: { [GuiObject]: Color3 } = {}
-- The value last shown by RatePop's rule: the rate at home, the live points in a round. nil until the first session.
local shownRate: number? = nil
-- Which session shownRate belongs to (mode and yard seed), so swapping the yard for a board pops nothing.
local shownKey: string? = nil
local lastRefresh = -math.huge

-- The round HUD (R1).
type ScoreBar = {
	root: Frame,
	fill: Frame,
	best: Frame,
	ghost: Frame,
	pace: TextLabel,
	ticks: { [string]: Frame },
}
local playButton: TextButton? = nil
local playStroke: UIStroke? = nil
local playSending = false
local timerLabel: TextLabel? = nil
local scoreBar: ScoreBar? = nil
local pointsLabel: TextLabel? = nil
local doneButton: TextButton? = nil
local doneSending = false
local countdownLabel: TextLabel? = nil

local function flash(button: GuiObject)
	local base = baseColors[button] or button.BackgroundColor3
	baseColors[button] = base
	button.BackgroundColor3 = Theme.colors.bad
	Kit.tween(button, FLASH_SECONDS, { BackgroundColor3 = base })
end

-- Kit.setDimmed fades the button and its own text; the labels inside it fade with it.
local function dim(button: TextButton, dimmed: boolean, labels: { TextLabel })
	Kit.setDimmed(button, dimmed)
	for _, label in labels do
		label.TextTransparency = if dimmed then Theme.dimText else 0
	end
end

-- Round mode: bag counts only, no prices, dimmed at 0 (contract 3.9).
local function refreshRoundTray(session: Game.Session)
	local tool = BuildController.tool()
	for kind, entry in trayButtons do
		local count = HudModel.tray(session, kind, 0).inBag
		entry.price.Text = ""
		entry.count.Text = ""
		entry.bag.Text = `x{count}`
		dim(entry.button, count == 0, { entry.price, entry.count, entry.bag })
		entry.stroke.Enabled = tool == kind
		local button = entry.button
		button:SetAttribute("Price", nil)
		button:SetAttribute("Owned", nil)
		button:SetAttribute("Cap", nil)
		button:SetAttribute("InBag", count)
		button:SetAttribute("Usable", count > 0)
		button:SetAttribute("Selected", tool == kind)
	end
end

-- `glow` is SessionController.paidGlow().
local function refreshTray(session: Game.Session, glow: number)
	local tool = BuildController.tool()
	for kind, entry in trayButtons do
		local tray = HudModel.tray(session, kind, glow)
		local price = tray.price
		entry.price.Text = if price ~= nil then HudModel.number(price) else "-"
		entry.count.Text = `{tray.owned}/{tray.cap}`
		entry.bag.Text = if tray.inBag > 0 then `x{tray.inBag}` else ""
		dim(entry.button, not tray.usable, { entry.price, entry.count, entry.bag })
		entry.stroke.Enabled = tool == kind
		local button = entry.button
		button:SetAttribute("Price", price)
		button:SetAttribute("Owned", tray.owned)
		button:SetAttribute("Cap", tray.cap)
		button:SetAttribute("InBag", tray.inBag)
		button:SetAttribute("Usable", tray.usable)
		button:SetAttribute("Selected", tool == kind)
	end
end

-- `glow` is SessionController.paidGlow().
local function refreshBar(session: Game.Session, glow: number)
	local frame, upgrade, price, title = bar, upgradeButton, upgradePrice, upgradeTitle
	if frame == nil or upgrade == nil or price == nil or title == nil then
		return
	end
	local x, y = BuildController.selection()
	local state = HudModel.bar(session, x, y, glow)
	frame.Visible = state ~= nil
	if state == nil then
		return
	end
	-- A round offers no Upgrade: Pick up only.
	upgrade.Visible = state.upgrade and RoundController.mode() ~= "round"
	local cost = state.upgradePrice
	local usable = state.canUpgrade and not BuildController.purchasePending()
	price.Text = if cost ~= nil then HudModel.number(cost) else "-"
	dim(upgrade, not usable, { price, title })
	upgrade:SetAttribute("Price", cost)
	upgrade:SetAttribute("Usable", usable)
end

local function setVisible(item: GuiObject?, visible: boolean)
	if item ~= nil then
		item.Visible = visible
	end
end

-- A horizontal line across the score bar at `fraction` of its height (0 at the bottom).
local function placeLine(line: GuiObject, fraction: number)
	line.Position = UDim2.fromScale(line.Position.X.Scale, 1 - math.clamp(fraction, 0, 1))
end

local function showRound(showing: boolean)
	local bar = scoreBar
	setVisible(timerLabel, showing)
	setVisible(if bar then bar.root else nil, showing)
	setVisible(pointsLabel, showing)
	setVisible(doneButton, showing)
	if not showing then
		setVisible(countdownLabel, false)
	end
end

local function hideRound()
	showRound(false)
end

-- The round HUD: timer, score bar, points, countdown and tray, from HudModel.round. Hidden once the result is in.
local function refreshRound(session: Game.Session)
	local board, view = RoundController.board(), RoundController.view()
	local showing = board ~= nil and view ~= nil and RoundController.result() == nil
	showRound(showing)
	local timer, bar, points, countdown = timerLabel, scoreBar, pointsLabel, countdownLabel
	if board == nil or view == nil or not showing then
		return
	end
	local hud = HudModel.round(board, view, session, Workspace:GetServerTimeNow())
	local top = Balance.round.scaleMax
	if timer ~= nil then
		timer.Text = hud.timerText
		timer.TextColor3 = if hud.gold then Theme.colors.warn else Theme.colors.text
		timer:SetAttribute("Seconds", hud.seconds)
		timer:SetAttribute("Gold", hud.gold)
	end
	if bar ~= nil then
		bar.fill.Size = UDim2.fromScale(1, math.clamp(hud.points / top, 0, 1))
		placeLine(bar.best, hud.best / top)
		placeLine(bar.ghost, hud.ghost / top)
		placeLine(bar.pace, hud.ghost / top)
		for medal, tick in bar.ticks do
			placeLine(tick, (hud.ticks :: any)[medal] or 0)
		end
		bar.root:SetAttribute("Points", hud.points)
		bar.root:SetAttribute("Best", hud.best)
		bar.root:SetAttribute("Ghost", hud.ghost)
	end
	if points ~= nil then
		points.Text = tostring(hud.points)
		points:SetAttribute("Points", hud.points)
	end
	if countdown ~= nil then
		countdown.Visible = hud.phase == "countdown"
		countdown.Text = if hud.count ~= nil then tostring(hud.count) else ""
		countdown:SetAttribute("Count", hud.count)
	end
	refreshRoundTray(session)
end

-- Play: shown on the yard once HudModel.playVisible says so; pulses until the first round of the visit.
local function refreshPlay(inRound: boolean)
	local button = playButton
	if button == nil then
		return
	end
	local played = RoundController.roundsPlayed()
	button.Visible = not inRound and HudModel.playVisible(SessionController.lifetimeGlow(), played)
	local stroke = playStroke
	if stroke ~= nil then
		stroke.Enabled = button.Visible and played == 0
		stroke.Transparency = 0.5 - 0.5 * math.sin(os.clock() * PULSE_RATE * 2 * math.pi)
	end
end

-- Brings every number and every greyed button up to date with the newest mirror and Glow.
local function refresh()
	local session = SessionController.session()
	local label, rate = glowLabel, rateLabel
	if label == nil or rate == nil then
		return
	end
	local inRound = RoundController.mode() == "round"
	label.Visible = not inRound
	rate.Visible = not inRound
	refreshPlay(inRound)
	local tray = trayButtons.mirror
	if tray ~= nil and tray.button.Parent ~= nil then
		-- The tray hides with the round HUD once the result is in.
		(tray.button.Parent :: GuiObject).Visible = not (inRound and RoundController.result() ~= nil)
	end
	if inRound then
		if session ~= nil then
			refreshRound(session)
			refreshBar(session, 0)
		end
		return
	end
	hideRound()
	local glow, baseRate = SessionController.glow()
	label.Text = HudModel.glowText(glow)
	label:SetAttribute("Glow", glow)
	rate.Text = HudModel.rateText(baseRate)
	if session == nil then
		return
	end
	local paid = SessionController.paidGlow()
	refreshTray(session, paid)
	refreshBar(session, paid)
end

-- What RatePop compares: the live points in a round, the rate at home.
local function shownValue(session: Game.Session): (number, string)
	local board = RoundController.board()
	if RoundController.mode() == "round" and board ~= nil then
		return Round.pointsOf(board, session.yardRate), `round|{session.data.yardSeed}`
	end
	return session.baseRate, `home|{session.data.yardSeed}`
end

-- After every rebuild of the mirror: pop the difference if it changed, then refresh.
local function onSessionChanged(session: Game.Session)
	local pop = ratePop
	local before, beforeKey = shownRate, shownKey
	local value, key = shownValue(session)
	shownRate, shownKey = value, key
	if pop ~= nil and before ~= nil and beforeKey == key then
		local text = if string.sub(key, 1, 5) == "round"
			then HudModel.pointsPopText(before, value)
			else HudModel.popText(before, value)
		if text ~= nil then
			pop.Text = text
			pop.TextColor3 = if value > before then Theme.colors.good else Theme.colors.bad
			pop.TextTransparency = 0
			Kit.tween(pop, POP_SECONDS, { TextTransparency = 1 })
		end
	end
	refresh()
end

local function onHeartbeat()
	local now = os.clock()
	if now - lastRefresh < REFRESH_SECONDS then
		return
	end
	lastRefresh = now
	refresh()
end

local function onTray(kind: string)
	local session = SessionController.session()
	local entry = trayButtons[kind]
	if session == nil or entry == nil then
		return
	end
	local tray = HudModel.tray(session, kind, SessionController.paidGlow())
	-- In a round only the bag counts: nothing can be bought.
	local usable = if RoundController.mode() == "round" then tray.inBag > 0 else tray.usable
	if not usable then
		flash(entry.button)
		return
	end
	BuildController.clearSelection()
	BuildController.setTool(kind)
end

local function onUpgrade()
	local session, button = SessionController.session(), upgradeButton
	if session == nil or button == nil then
		return
	end
	local x, y = BuildController.selection()
	local state = HudModel.bar(session, x, y, SessionController.paidGlow())
	if state == nil or not state.canUpgrade or BuildController.purchasePending() then
		flash(button)
		return
	end
	task.spawn(function()
		if not BuildController.upgradeSelection().ok then
			flash(button)
		end
	end)
end

local function onPickUp()
	local button = pickUpButton
	if button == nil then
		return
	end
	task.spawn(function()
		if not BuildController.pickUpSelection().ok then
			flash(button)
		end
	end)
end

-- Play and Done send a Round command; a refusal (or no answer) flashes the button. A second tap while one is on its
-- way does nothing.
local function onPlay()
	local button = playButton
	if button == nil or playSending then
		return
	end
	playSending = true
	task.spawn(function()
		local outcome = RoundController.command("play")
		playSending = false
		if not outcome.ok then
			flash(button)
		end
	end)
end

local function onDone()
	local button = doneButton
	if button == nil or doneSending then
		return
	end
	doneSending = true
	task.spawn(function()
		local outcome = RoundController.command("done")
		doneSending = false
		if not outcome.ok then
			flash(button)
		end
	end)
end

-- A line across the score bar: `width` of the bar from `x`, in `color`.
local function line(name: string, parent: Instance, x: number, width: number, color: Color3): Frame
	local frame = Kit.panel({
		name = name,
		size = UDim2.fromScale(width, 0.02),
		position = UDim2.fromScale(x, 1),
		anchor = Vector2.new(0, 0.5),
		parent = parent,
		color = color,
		transparency = 0,
		rounded = false,
	})
	return frame
end

-- The vertical score bar of a round: the track with its fill, the best line, the pace line and the medal ticks.
local function makeScoreBar(parent: Instance): ScoreBar
	local root = Kit.panel({
		name = "Score",
		size = UDim2.fromScale(LEFT_WIDTH, SCORE_HEIGHT),
		position = UDim2.fromScale(0, SCORE_TOP),
		parent = parent,
		transparency = 1,
		rounded = false,
	})
	local track = Kit.panel({
		name = "Track",
		size = UDim2.fromScale(TRACK_WIDTH, 1),
		parent = root,
		color = Theme.colors.panelAlt,
		transparency = 0.15,
		rounded = false,
	})
	local fill = Kit.panel({
		name = "ScoreFill",
		size = UDim2.fromScale(1, 0),
		position = UDim2.fromScale(0, 1),
		anchor = Vector2.new(0, 1),
		parent = track,
		color = Theme.colors.accent,
		transparency = 0,
		rounded = false,
	})
	-- Ticks are placed for each board on refresh (its Bronze and Silver lines differ).
	local ticks: { [string]: Frame } = {}
	for _, medal in MEDALS do
		ticks[medal] = line(`Tick_{medal}`, root, 0, TRACK_WIDTH + 0.12, Theme.medal[medal])
	end
	local best = line("ScoreBest", root, 0, TRACK_WIDTH, Theme.colors.text)
	local ghost = line("Ghost", root, 0, TRACK_WIDTH, Theme.colors.textDim)
	-- The pace line's name, beside it: "Pace", never a person (contract 7, item 10).
	local pace = Kit.label({
		name = "PaceLabel",
		text = "Pace",
		size = UDim2.fromScale(1 - TRACK_WIDTH - 0.14, 0.12),
		position = UDim2.fromScale(TRACK_WIDTH + 0.14, 1),
		anchor = Vector2.new(0, 0.5),
		parent = root,
		color = Theme.colors.textDim,
		align = Enum.TextXAlignment.Left,
	})
	return { root = root, fill = fill, best = best, ghost = ghost, pace = pace, ticks = ticks }
end

-- A tray button: the piece's name on top, the next one's price in the middle, owned / cap and the bag count at
-- the bottom.
local function makeTrayButton(parent: Instance, kind: string, order: number): TrayButton
	local button = Kit.button({
		name = `Tray_{kind}`,
		text = "",
		size = UDim2.fromScale(1, 0.47),
		parent = parent,
		color = Theme.colors.panelAlt,
		textColor = Theme.colors.text,
		onActivated = function()
			onTray(kind)
		end,
	})
	button.LayoutOrder = order
	baseColors[button] = button.BackgroundColor3
	Kit.label({
		name = "Title",
		text = TITLES[kind] or kind,
		size = UDim2.fromScale(0.9, 0.36),
		position = UDim2.fromScale(0.05, 0.04),
		parent = button,
		bold = true,
	})
	local price = Kit.label({
		name = "Price",
		text = "",
		size = UDim2.fromScale(0.9, 0.32),
		position = UDim2.fromScale(0.05, 0.38),
		parent = button,
		bold = true,
		color = Theme.colors.accent,
	})
	local count = Kit.label({
		name = "Count",
		text = "",
		size = UDim2.fromScale(0.55, 0.26),
		position = UDim2.fromScale(0.05, 0.7),
		parent = button,
		color = Theme.colors.textDim,
		align = Enum.TextXAlignment.Left,
	})
	local bag = Kit.label({
		name = "Bag",
		text = "",
		size = UDim2.fromScale(0.35, 0.26),
		position = UDim2.fromScale(0.6, 0.7),
		parent = button,
		color = Theme.colors.good,
		align = Enum.TextXAlignment.Right,
	})
	-- The selected tool is outlined.
	local stroke = Kit.new("UIStroke", {
		Name = "Selected",
		Color = Theme.colors.accent,
		Thickness = 3,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		Enabled = false,
		Parent = button,
	}) :: UIStroke
	return { button = button, price = price, count = count, bag = bag, stroke = stroke }
end

-- Builds the HUD and subscribes it to the controllers. Called once by Main.client, after every controller's
-- init and before any start (contract 4.6). `parent` is for a check that has no PlayerGui; Main passes nothing,
-- and the ScreenGui goes to the local player's PlayerGui.
function Hud.init(parent: Instance?)
	if built then
		return
	end
	built = true
	local gui = Kit.screen("Hud", nil, parent)
	screen = gui
	local safe = Kit.safeArea(gui)

	-- Left column, top: Glow, and the rate with its pop beside it.
	glowLabel = Kit.label({
		name = "Glow",
		text = "0",
		size = UDim2.fromScale(LEFT_WIDTH, 0.13),
		parent = safe,
		bold = true,
		textSize = Theme.textBig,
		color = Theme.colors.text,
		align = Enum.TextXAlignment.Left,
	})
	rateLabel = Kit.label({
		name = "Rate",
		text = "0/s",
		size = UDim2.fromScale(LEFT_WIDTH, 0.08),
		position = UDim2.fromScale(0, 0.13),
		parent = safe,
		color = Theme.colors.accent,
		align = Enum.TextXAlignment.Left,
	})
	local pop = Kit.label({
		name = "RatePop",
		text = "",
		size = UDim2.fromScale(LEFT_WIDTH, 0.07),
		position = UDim2.fromScale(0, 0.21),
		parent = safe,
		bold = true,
		color = Theme.colors.good,
		align = Enum.TextXAlignment.Left,
	})
	pop.TextTransparency = 1
	ratePop = pop

	-- Right column: the tray.
	local tray = Kit.panel({
		name = "Tray",
		size = UDim2.fromScale(RIGHT_WIDTH, 0.5),
		position = UDim2.fromScale(1, 0),
		anchor = Vector2.new(1, 0),
		parent = safe,
		transparency = 1,
		rounded = false,
	})
	Kit.new("UIListLayout", {
		FillDirection = Enum.FillDirection.Vertical,
		SortOrder = Enum.SortOrder.LayoutOrder,
		Padding = UDim.new(0.04, 0),
		Parent = tray,
	})
	for order, kind in HudModel.TRAY_KINDS do
		trayButtons[kind] = makeTrayButton(tray, kind, order)
	end

	-- Left column, bottom: the selected-piece bar, hidden while nothing is selected.
	local frame = Kit.panel({
		name = "Bar",
		size = UDim2.fromScale(LEFT_WIDTH, 0.36),
		position = UDim2.fromScale(0, 1),
		anchor = Vector2.new(0, 1),
		parent = safe,
		transparency = 1,
		rounded = false,
	})
	frame.Visible = false
	bar = frame
	local upgrade = Kit.button({
		name = "Upgrade",
		text = "",
		size = UDim2.fromScale(1, 0.48),
		parent = frame,
		onActivated = onUpgrade,
	})
	baseColors[upgrade] = upgrade.BackgroundColor3
	upgradeTitle = Kit.label({
		name = "Title",
		text = "Upgrade",
		size = UDim2.fromScale(0.9, 0.5),
		position = UDim2.fromScale(0.05, 0.04),
		parent = upgrade,
		bold = true,
		color = Theme.colors.accentText,
	})
	upgradePrice = Kit.label({
		name = "Price",
		text = "",
		size = UDim2.fromScale(0.9, 0.42),
		position = UDim2.fromScale(0.05, 0.54),
		parent = upgrade,
		bold = true,
		color = Theme.colors.accentText,
	})
	upgradeButton = upgrade
	local pickUp = Kit.button({
		name = "PickUp",
		text = "Pick up",
		size = UDim2.fromScale(1, 0.48),
		position = UDim2.fromScale(0, 0.52),
		parent = frame,
		color = Theme.colors.panelAlt,
		textColor = Theme.colors.text,
		onActivated = onPickUp,
	})
	baseColors[pickUp] = pickUp.BackgroundColor3
	pickUpButton = pickUp

	-- Yard mode, right column bottom: Play (R1), hidden until HudModel.playVisible.
	local play = Kit.button({
		name = "Play",
		text = "Round",
		size = UDim2.fromScale(RIGHT_WIDTH, PLAY_HEIGHT),
		position = UDim2.fromScale(1, 1),
		anchor = Vector2.new(1, 1),
		parent = safe,
		onActivated = onPlay,
	})
	play.Visible = false
	baseColors[play] = play.BackgroundColor3
	playStroke = Kit.new("UIStroke", {
		Name = "Pulse",
		Color = Theme.colors.text,
		Thickness = 3,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		Enabled = false,
		Parent = play,
	}) :: UIStroke
	playButton = play

	-- Round mode (R1), left column: the timer, the score bar, the points and Done; the countdown over the yard.
	local timer = Kit.label({
		name = "Timer",
		text = "",
		size = UDim2.fromScale(LEFT_WIDTH, TIMER_HEIGHT),
		parent = safe,
		bold = true,
		textSize = Theme.textBig,
		color = Theme.colors.text,
		align = Enum.TextXAlignment.Left,
	})
	timer.Visible = false
	timerLabel = timer
	local bar = makeScoreBar(safe)
	bar.root.Visible = false
	scoreBar = bar
	local points = Kit.label({
		name = "Points",
		text = "0",
		size = UDim2.fromScale(LEFT_WIDTH, POINTS_HEIGHT),
		position = UDim2.fromScale(0, POINTS_TOP),
		parent = safe,
		bold = true,
		color = Theme.colors.accent,
		align = Enum.TextXAlignment.Left,
	})
	points.Visible = false
	pointsLabel = points
	local done = Kit.button({
		name = "Done",
		text = "Done",
		size = UDim2.fromScale(LEFT_WIDTH, DONE_HEIGHT),
		position = UDim2.fromScale(0, DONE_TOP),
		parent = safe,
		color = Theme.colors.panelAlt,
		textColor = Theme.colors.text,
		onActivated = onDone,
	})
	done.Visible = false
	baseColors[done] = done.BackgroundColor3
	doneButton = done
	local countdown = Kit.label({
		name = "Countdown",
		text = "",
		size = UDim2.fromScale(0.2, 0.35),
		position = UDim2.fromScale(0.5, 0.45),
		anchor = Vector2.new(0.5, 0.5),
		parent = safe,
		bold = true,
		textSize = Theme.textHuge,
		color = Theme.colors.text,
	})
	countdown.Visible = false
	countdownLabel = countdown

	SessionController.changed:connect(onSessionChanged)
	BuildController.trayRefused:connect(function(kind: string)
		local entry = trayButtons[kind]
		if entry ~= nil then
			flash(entry.button)
		end
	end)
	RoundController.modeChanged:connect(function()
		refresh()
	end)
	RoundController.viewChanged:connect(function()
		refresh()
	end)
	RoundController.resultChanged:connect(function()
		refresh()
	end)
	BuildController.toolChanged:connect(function()
		refresh()
	end)
	BuildController.selectionChanged:connect(function()
		refresh()
	end)
	RunService.Heartbeat:Connect(onHeartbeat)
	local session = SessionController.session()
	if session ~= nil then
		shownRate, shownKey = shownValue(session)
	end
	refresh()
end

-- The HUD's ScreenGui, nil before init.
function Hud.screen(): ScreenGui?
	return screen
end

return Hud
