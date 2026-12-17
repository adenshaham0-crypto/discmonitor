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
-- A tap on a button that cannot be used now is refused without words (U6, no Toast): the button wobbles, flashes
-- red and plays `refuse`; a tray card also shows a red cross for a moment.
--
-- Chunk 3 builds the Toy subset: `Glow`, `Rate`, `RatePop`, `Tray` with `Tray_mirror` and `Tray_crystal`, and
-- `Bar` with `Upgrade` and `PickUp` (U5 names). Expand, Tray_prism, Tray_lens (chunk 4) and the goal chip
-- (chunk 5) come later. The Beacon meter and the Sunrise, Yard View and Shop buttons are Stage 2.
--
-- Layout (U4, landscape): the yard keeps the full height of the screen in the middle. Glow, the rate and the
-- rate pop sit at the top of the left column, the selected-piece bar (Upgrade above Pick up) at the bottom of
-- it, the tray in the right column. The columns are HudLayout.LEFT_WIDTH and RIGHT_WIDTH wide, the same numbers the
-- camera framing keeps clear of.
-- Everything is parented to Kit.safeArea, whose ScreenGui keeps clear of the notch, the corners and Roblox's
-- top-bar buttons (U2). Every size and position is Scale (U1); Kit gives each button its 44 px minimum.
--
-- Each tray button carries attributes a check can read without parsing text: `Price`, `Owned`, `Cap`, `InBag`,
-- `Usable`, `Selected` (and Kit's `Dimmed`). The Glow label carries `Glow`, the number it shows before rounding.
--
-- Round Toy R1 (Round Toy Contract 3.9). In yard mode the right column gains `Play` (text "Round") at its bottom,
-- shown once HudModel.playVisible says so and pulsing until the first round of the visit. In round mode the HUD
-- shows, from HudModel.round: `Timer` (attributes Seconds, Gold), `Score` (a vertical bar: ScoreFill for the live
-- points, ScoreBest for the server's best, Ghost for the pace line labelled "Pace", and Tick_bronze, Tick_silver,
-- Tick_gold, Tick_sun; attributes Points, Best, Ghost), `Points` under it, `Done`, the `Countdown` over the yard
-- (attribute Count), and the tray with bag counts only (no prices, dimmed at 0). The bar keeps Pick up only. Hidden in
-- round mode: Glow, Rate, Upgrade, Play and every price. Once the round's `result` arrives the round elements hide
-- and ResultsPanel takes over. RatePop shows the change in points of each edit ("+120").
--
-- Polish pass 1 (D57, build/polish/spec.md 2.6 to 2.9 and 3.3) restyles all of it on the pass-1 Kit and adds motion
-- and sound, without changing a name, a ClassName, an attribute or what is visible when:
--   * Glow sits in a glass chip (`GlowChip`) beside a sun icon; RatePop pops and rises while it fades;
--   * the tray cards lead with the piece's icon, hold the price row (or the bag count), a Count badge, the
--     affordability `Fill` (HudModel.trayProgress; reaching full pops the card with `uiSelect`; none at the cap) and a
--     `Cross` shown for a refusal; a tap that selects plays `uiSelect`;
--   * Play pulses through a Kit.loop on its `Pulse` stroke, not inside refresh();
--   * the round's `Timer` is a chip at the top of the left column (the contract's place: at the top centre, spec 3.3,
--     it covered part of the board's far row), ember in the last Balance.round.goldTimer seconds, beating with
--     `tick` at each whole second from 10; ScoreFill follows the points on a spring (Kit.animate); each medal tick
--     carries its letter (`TickLetter`) in a lane of its own, right of the track and left of the "Pace" caption's; the
--     countdown pops with `countBeep`, and going live shows `Go` with `go`;
--   * coming home from a round pops "+N" (HudModel.homecomingText, the Glow earned meanwhile) with `coins`.
-- New names are those of spec 4.9 only (GlowChip, Fill, Cross, TickLetter, Go, and Kit's Face, Lip, Label, Icon,
-- Shade, Edge, Press, Pop), so no check that finds a name by its last occurrence finds the wrong thing.
--
-- Requiring this module touches no player, camera or PlayerGui (contract chunk 1 note); init does, unless it is
-- given a parent (a server task does that, ROUND-1 step 11).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Balance = require(ReplicatedStorage.Shared.Config.Balance)
local HudLayout = require(ReplicatedStorage.Shared.Config.HudLayout)
local Game = require(ReplicatedStorage.Shared.Logic.Game)
local HudModel = require(ReplicatedStorage.Shared.Logic.HudModel)
local Round = require(ReplicatedStorage.Shared.Logic.Round)

local BuildController = require(script.Parent.Parent.Controllers.BuildController)
local RoundController = require(script.Parent.Parent.Controllers.RoundController)
local SessionController = require(script.Parent.Parent.Controllers.SessionController)
local Kit = require(script.Parent.Kit)
local Theme = require(script.Parent.Theme)

local Hud = {}

-- Column widths, as a share of the safe area (HudLayout, which the camera framing reads too). Measured on the pose
-- YardView builds (chunk 2 maths): on a 667 x 375 screen at 5x5 the yard's tiles start about 182 px from the left
-- edge (the porch, which is not a tile, from about 106 px) and end about 560 px from it, so the left column stays
-- under about 105 px and the right one is about 91 px wide, at least Theme.touchMin.
local LEFT_WIDTH = HudLayout.LEFT_WIDTH
local RIGHT_WIDTH = HudLayout.RIGHT_WIDTH

-- How often the counter and the greying are brought up to date. At 0.1 s the counter is never more than a
-- tenth of a second of income behind (contract chunk 3: within one second of income of the server).
local REFRESH_SECONDS = 0.1

-- RatePop: it fades over this long while it rises this share of the safe area's height (spec 3.3).
local RATE_POP_SECONDS = 0.9
local RATE_POP_RISE = 0.04
-- Where RatePop rests: under Rate at home, between the score bar's lowest caption and Points in a round (clear of both
-- at rest; its rise takes it up into the bar's foot as it fades).
local RATE_POP_HOME = UDim2.fromScale(0, 0.215)
local RATE_POP_ROUND = UDim2.fromScale(0, 0.46)
local RATE_POP_HEIGHT = 0.07
-- A refused tray card shows its cross this long.
local CROSS_SECONDS = 0.5
-- A tray card's affordability fill (trim) is this see-through; a card whose fill reaches full pops to READY_POP.
local FILL_TRANSPARENCY = 0.75
local READY_POP = 1.08
-- After a round, how long the homecoming pop waits for the paid Glow to reach the mirror.
local HOMECOMING_WINDOW = 1.5

-- The round HUD's left column, top to bottom, as shares of the safe area's height (Round Toy Contract 3.9): the Timer
-- chip at the top, the score bar, RatePop, Points, then Done. The timer sits at the top of the left column, not at the
-- top centre of spec 3.3, where it covered part of the board's far row (lead decision after pass 1; the contract and
-- Yard Toy U4 win). A tick letter or the "Pace" caption is centred on its line, so it reaches half its height (0.09 of
-- the bar) past the bar's top or bottom when its line sits there: the bar starts far enough under the chip that the
-- two never meet, and RatePop rests far enough under the bar to be clear of all it draws. That holds at rest only: as
-- RatePop rises (RATE_POP_RISE) and fades, its box's top passes into the bar's foot. The selected-piece bar keeps the
-- bottom 0.36 (from 0.64), but a round shows only its Pick up, from about 0.827, so Done stays clear of it even where
-- Kit's 44 px minimum makes it taller than its share (a 280 px safe area: a 375 px phone under a 58 px top bar and a
-- 21 px home inset); under the 36 px reference top bar Done's own share is 44 px or more on each screen it is laid out
-- for, so the minimum does not stretch it there. The timer and Points are tall enough for the title role's maximum to
-- bind under the reference top bar (32 px on a 375 px phone), so they match Glow (spec 2.7). Laid out for 667 x 375,
-- 852 x 393 and 1024 x 768; p3_hud checks it in pixels on all three, the text roles and RatePop's resting place too.
local TIMER_TOP, TIMER_HEIGHT = 0, 0.11
local SCORE_TOP, SCORE_HEIGHT = 0.15, 0.28
local POINTS_TOP, POINTS_HEIGHT = 0.53, 0.11
local DONE_TOP, DONE_HEIGHT = 0.65, 0.15
-- The score bar's lanes, as shares of its column's width, left to right: the track; the medal ticks, a short stub past
-- it; the tick letters; the "Pace" caption. The letters and the caption never share a lane, so the caption can sit on
-- a medal line (it does for the last fifth of every round, where Round.pace stops at Silver) without printing over the
-- letter. The caption is tall enough for its role's maximum to bind (14 px on a 375 px phone, even on its 280 px
-- safe area); a letter's box is LETTER_LINES line heights (LINE_HEIGHT of the bar each) tall, enough for the micro
-- role's (12 px there).
local TRACK_WIDTH = 0.32
local TICK_WIDTH = TRACK_WIDTH + 0.04
local LETTER_LEFT, LETTER_WIDTH = TRACK_WIDTH + 0.06, 0.24
local PACE_LEFT = LETTER_LEFT + LETTER_WIDTH + 0.02
local PACE_HEIGHT = 0.18
local LINE_HEIGHT = 0.02
local LETTER_LINES = 8
-- Play, at the bottom of the right column.
local PLAY_HEIGHT = 0.16
-- How fast Play pulses until the first round, in cycles a second; its Pulse stroke's transparency swings between
-- these two (rest first).
local PULSE_RATE = 1.2
local PULSE_REST, PULSE_FAR = 0.1, 0.75
-- The countdown's numbers and GO pop from this scale; GO shows this long.
local COUNT_POP = 1.3
local GO_SECONDS = 0.5
-- The timer beats (pops and ticks) at each whole second from this one down, at this scale.
local BEAT_FROM = 10
local BEAT_POP = 1.12
-- ScoreFill's spring: it moves toward the points at Theme.motion.springRate per second, snaps within SNAP, and
-- lands for sure at the end of one Kit.animate of SPRING_SECONDS (by then it is within 0.5 % of the way).
local SPRING_SECONDS = 0.45
local SPRING_SNAP = 0.002
local MEDALS = { "bronze", "silver", "gold", "sun" }

type TrayButton = {
	button: TextButton,
	price: TextLabel,
	priceIcon: Frame,
	count: TextLabel,
	bag: TextLabel,
	fill: Frame,
	cross: TextLabel,
	stroke: UIStroke,
	-- What the card shows now, so each change is made (and each pop played) once.
	selected: boolean?,
	progress: number?,
	crossShown: number,
}

local built = false
local screen: ScreenGui? = nil
local glowChip: Frame? = nil
local glowLabel: TextLabel? = nil
local rateLabel: TextLabel? = nil
local ratePop: TextLabel? = nil
local bar: Frame? = nil
local upgradeButton: TextButton? = nil
local upgradePrice: TextLabel? = nil
local upgradePriceIcon: Frame? = nil
local pickUpButton: TextButton? = nil
local trayButtons: { [string]: TrayButton } = {}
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
local pulseLoop: Kit.LoopHandle? = nil
local playSending = false
local timerLabel: TextLabel? = nil
local scoreBar: ScoreBar? = nil
local pointsLabel: TextLabel? = nil
local doneButton: TextButton? = nil
local doneSending = false
local countdownLabel: TextLabel? = nil
local goLabel: TextLabel? = nil
local goShown = 0

-- What the round HUD showed last, so a beat, a beep or GO plays once per change. Reset for each round.
local roundKey: string? = nil
local lastCount: number? = nil
local lastPhase: string? = nil
local lastSecond: number? = nil

-- ScoreFill's spring.
local fillShown = 0
local fillTarget = 0
local fillCancel: (() -> ())? = nil
local fillClock = 0

-- The homecoming: the Glow last shown at home, the Glow when the round began, and the pop waiting for the paid Glow.
local lastHomeGlow: number? = nil
local glowAtRoundStart: number? = nil
type Homecoming = { before: number, since: number }
local homecoming: Homecoming? = nil

-- Every part of an icon fades with its button (Kit.setDimmed does this for the Face's own Icon).
local function fadeIcon(icon: Instance, transparency: number)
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

-- A refusal (U6): the Face wobbles, the button flashes red, and `refuse` plays.
local function refuse(button: TextButton)
	local face = Kit.face(button)
	if face ~= nil then
		Kit.wobble(face)
	end
	Kit.flash(button, Theme.colors.bad)
	Kit.playSound("refuse")
end

-- A refused tray card also shows its cross for CROSS_SECONDS.
local function refuseTray(entry: TrayButton)
	refuse(entry.button)
	entry.crossShown += 1
	local shown = entry.crossShown
	local cross = entry.cross
	cross.Visible = true
	Kit.pop(cross, COUNT_POP)
	task.delay(CROSS_SECONDS, function()
		if entry.crossShown == shown then
			cross.Visible = false
		end
	end)
end

-- RatePop: `text` in `color`, popped, then rising while it fades out.
local function showPop(text: string, color: Color3)
	local pop = ratePop
	if pop == nil then
		return
	end
	local base = if RoundController.mode() == "round" then RATE_POP_ROUND else RATE_POP_HOME
	pop.Text = text
	pop.TextColor3 = color
	pop.TextTransparency = 0
	pop.Position = base
	Kit.pop(pop)
	Kit.tween(pop, RATE_POP_SECONDS, {
		TextTransparency = 1,
		Position = UDim2.fromScale(base.X.Scale, base.Y.Scale - RATE_POP_RISE),
	})
end

local function setSelected(entry: TrayButton, selected: boolean)
	entry.stroke.Enabled = selected
	if entry.selected == selected then
		return
	end
	entry.selected = selected
	local face = Kit.face(entry.button)
	if face ~= nil then
		-- The Face's own Edge turns accent too, so the outline reads at the Face's size.
		if selected then
			Kit.stroke(face, Theme.colors.accent, Theme.stroke.selected)
		else
			Kit.stroke(face, Theme.colors.panelEdge, Theme.stroke.button)
		end
	end
end

-- The affordability fill (nil hides it); reaching full pops the card and plays uiSelect once per crossing. Coming back
-- from hidden (a kind leaving its cap, a mode change) starts again without a pop.
local function setProgress(entry: TrayButton, progress: number?)
	local fill = entry.fill
	if progress == nil then
		fill.Visible = false
		entry.progress = nil
		return
	end
	fill.Visible = true
	fill.Size = UDim2.fromScale(1, progress)
	local before = entry.progress
	entry.progress = progress
	if before ~= nil and before < 1 and progress >= 1 then
		Kit.pop(entry.button, READY_POP)
		Kit.playSound("uiSelect")
	end
end

-- Kit.setDimmed fades the button's Face, Label and Icon; the card's own labels and price icon fade with it.
local function dimTray(entry: TrayButton, dimmed: boolean)
	Kit.setDimmed(entry.button, dimmed)
	local text = if dimmed then Theme.dimText else 0
	entry.price.TextTransparency = text
	entry.count.TextTransparency = text
	entry.bag.TextTransparency = text
	entry.count.BackgroundTransparency = if dimmed then Theme.dimBackground else 0
	fadeIcon(entry.priceIcon, text)
end

local function trayAttributes(
	button: TextButton,
	tray: HudModel.Tray?,
	inBag: number,
	usable: boolean,
	selected: boolean
)
	button:SetAttribute("Price", if tray then tray.price else nil)
	button:SetAttribute("Owned", if tray then tray.owned else nil)
	button:SetAttribute("Cap", if tray then tray.cap else nil)
	button:SetAttribute("InBag", inBag)
	button:SetAttribute("Usable", usable)
	button:SetAttribute("Selected", selected)
end

-- Round mode: bag counts only, no prices, dimmed at 0 (contract 3.9).
local function refreshRoundTray(session: Game.Session)
	local tool = BuildController.tool()
	for kind, entry in trayButtons do
		local count = HudModel.tray(session, kind, 0).inBag
		entry.price.Visible = false
		entry.count.Visible = false
		entry.bag.Visible = true
		entry.bag.Text = `x{count}`
		dimTray(entry, count == 0)
		setSelected(entry, tool == kind)
		setProgress(entry, nil)
		trayAttributes(entry.button, nil, count, count > 0, tool == kind)
	end
end

-- `glow` is SessionController.paidGlow(). The bottom row shows the bag count while the bag holds that kind (placing
-- one is free), the price otherwise.
local function refreshTray(session: Game.Session, glow: number)
	local tool = BuildController.tool()
	for kind, entry in trayButtons do
		local tray = HudModel.tray(session, kind, glow)
		local price = tray.price
		local fromBag = tray.inBag > 0
		entry.price.Text = if price ~= nil then HudModel.number(price) else "-"
		entry.price.Visible = not fromBag
		entry.count.Text = `{tray.owned}/{tray.cap}`
		entry.count.Visible = true
		entry.bag.Text = if fromBag then `x{tray.inBag}` else ""
		entry.bag.Visible = fromBag
		dimTray(entry, not tray.usable)
		setSelected(entry, tool == kind)
		-- A kind at its cap cannot be bought, whatever the Glow: its card shows no affordability fill and never pops
		-- "ready" (Costs still prices the next one).
		setProgress(entry, if tray.atCap then nil else HudModel.trayProgress(tray, glow))
		trayAttributes(entry.button, tray, tray.inBag, tray.usable, tool == kind)
	end
end

-- `glow` is SessionController.paidGlow().
local function refreshBar(session: Game.Session, glow: number)
	local frame, upgrade, price, priceIcon = bar, upgradeButton, upgradePrice, upgradePriceIcon
	if frame == nil or upgrade == nil or price == nil or priceIcon == nil then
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
	Kit.setDimmed(upgrade, not usable)
	local text = if usable then 0 else Theme.dimText
	price.TextTransparency = text
	fadeIcon(priceIcon, text)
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

local function applyFill(fraction: number)
	local score = scoreBar
	if score ~= nil then
		score.fill.Size = UDim2.fromScale(1, fraction)
	end
end

-- Moves ScoreFill toward `target` on a spring (Theme.motion.springRate per second, Kit.animate's one Heartbeat). Its
-- last step lands on the target, so the rest value holds even with no Heartbeat at all.
local function driveFill(target: number)
	if target == fillTarget and fillCancel ~= nil then
		return
	end
	fillTarget = target
	local running = fillCancel
	if running ~= nil then
		fillCancel = nil
		running()
	end
	if math.abs(target - fillShown) <= SPRING_SNAP then
		fillShown = target
		applyFill(target)
		return
	end
	fillClock = os.clock()
	local rate = Theme.motion.springRate
	local cancel: (() -> ())? = nil
	cancel = Kit.animate(SPRING_SECONDS, function(alpha: number)
		local now = os.clock()
		local dt = math.max(now - fillClock, 0)
		fillClock = now
		if alpha >= 1 then
			fillShown = fillTarget
		else
			fillShown += (fillTarget - fillShown) * (1 - math.exp(-rate * dt))
			if math.abs(fillTarget - fillShown) <= SPRING_SNAP then
				fillShown = fillTarget
			end
		end
		applyFill(fillShown)
	end, function()
		if fillCancel == cancel then
			fillCancel = nil
		end
	end)
	fillCancel = cancel
end

local function hideGo()
	goShown += 1
	setVisible(goLabel, false)
end

-- Going live: GO for GO_SECONDS, with `go`. The countdown itself hides at once (refreshRound).
local function showGo()
	local go = goLabel
	if go == nil then
		return
	end
	goShown += 1
	local shown = goShown
	go.Visible = true
	Kit.pop(go, COUNT_POP)
	Kit.playSound("go")
	task.delay(GO_SECONDS, function()
		if goShown == shown then
			go.Visible = false
		end
	end)
end

local function showRound(showing: boolean)
	local score = scoreBar
	setVisible(timerLabel, showing)
	setVisible(if score then score.root else nil, showing)
	setVisible(pointsLabel, showing)
	setVisible(doneButton, showing)
	if not showing then
		setVisible(countdownLabel, false)
		if goLabel ~= nil and goLabel.Visible then
			hideGo()
		end
	end
end

local function hideRound()
	showRound(false)
end

-- The countdown, GO and the timer's beat: each plays once per change it shows.
local function roundMoments(hud: HudModel.RoundHud)
	local countdown, timer = countdownLabel, timerLabel
	if countdown ~= nil then
		countdown.Visible = hud.phase == "countdown"
		countdown.Text = if hud.count ~= nil then tostring(hud.count) else ""
		countdown:SetAttribute("Count", hud.count)
		if hud.phase == "countdown" and hud.count ~= nil and hud.count ~= lastCount then
			Kit.pop(countdown, COUNT_POP)
			Kit.playSound("countBeep")
		end
	end
	lastCount = hud.count
	if hud.phase == "live" and lastPhase == "countdown" then
		showGo()
	end
	lastPhase = hud.phase
	if timer ~= nil then
		timer.Text = hud.timerText
		timer.TextColor3 = if hud.gold then Theme.colors.ember else Theme.colors.text
		timer:SetAttribute("Seconds", hud.seconds)
		timer:SetAttribute("Gold", hud.gold)
		if hud.phase == "live" and hud.seconds >= 1 and hud.seconds <= BEAT_FROM and hud.seconds ~= lastSecond then
			Kit.pop(timer, BEAT_POP)
			Kit.playSound("tick")
		end
	end
	lastSecond = hud.seconds
end

-- The round HUD: timer, score bar, points, countdown and tray, from HudModel.round. Hidden once the result is in.
local function refreshRound(session: Game.Session)
	local board, view = RoundController.board(), RoundController.view()
	local showing = board ~= nil and view ~= nil and RoundController.result() == nil
	showRound(showing)
	local score, points = scoreBar, pointsLabel
	if board == nil or view == nil or not showing then
		return
	end
	local key = `{view.board}|{view.startsAt}`
	if key ~= roundKey then
		-- A new round: every moment plays again, and the fill starts empty.
		roundKey = key
		lastCount, lastPhase, lastSecond = nil, nil, nil
		local running = fillCancel
		fillCancel = nil
		if running ~= nil then
			running()
		end
		fillShown, fillTarget = 0, 0
		applyFill(0)
	end
	local hud = HudModel.round(board, view, session, Workspace:GetServerTimeNow())
	local top = Balance.round.scaleMax
	roundMoments(hud)
	if score ~= nil then
		driveFill(math.clamp(hud.points / top, 0, 1))
		placeLine(score.best, hud.best / top)
		placeLine(score.ghost, hud.ghost / top)
		placeLine(score.pace, hud.ghost / top)
		for medal, tick in score.ticks do
			placeLine(tick, (hud.ticks :: any)[medal] or 0)
		end
		score.root:SetAttribute("Points", hud.points)
		score.root:SetAttribute("Best", hud.best)
		score.root:SetAttribute("Ghost", hud.ghost)
	end
	if points ~= nil then
		points.Text = tostring(hud.points)
		points:SetAttribute("Points", hud.points)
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
	if stroke == nil then
		return
	end
	local pulsing = button.Visible and played == 0
	stroke.Enabled = pulsing
	local running = pulseLoop
	if pulsing and running == nil then
		-- One full swing (there and back) every 1 / PULSE_RATE seconds.
		pulseLoop = Kit.loop(stroke, 0.5 / PULSE_RATE, { Transparency = PULSE_FAR }, { Transparency = PULSE_REST })
	elseif not pulsing and running ~= nil then
		pulseLoop = nil
		running:stop()
	end
end

-- After a round: the Glow the yard earned meanwhile, once the paid Glow has reached the mirror.
local function refreshHomecoming(glow: number)
	local pending = homecoming
	if pending == nil then
		return
	end
	local text = HudModel.homecomingText(pending.before, glow)
	if text ~= nil then
		homecoming = nil
		showPop(text, Theme.colors.good)
		Kit.playSound("coins")
	elseif os.clock() - pending.since > HOMECOMING_WINDOW then
		homecoming = nil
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
	setVisible(glowChip, not inRound)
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
	refreshHomecoming(glow)
	lastHomeGlow = glow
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
	local before, beforeKey = shownRate, shownKey
	local value, key = shownValue(session)
	shownRate, shownKey = value, key
	if before ~= nil and beforeKey == key then
		local inRound = string.sub(key, 1, 5) == "round"
		local text = if inRound then HudModel.pointsPopText(before, value) else HudModel.popText(before, value)
		if text ~= nil then
			showPop(text, if value > before then Theme.colors.good else Theme.colors.bad)
			local points = pointsLabel
			if inRound and value > before and points ~= nil then
				Kit.pop(points)
			end
		end
	end
	refresh()
end

local function onModeChanged(mode: string)
	if mode == "round" then
		-- The Glow when the round began: the last Glow shown at home.
		glowAtRoundStart = lastHomeGlow
		homecoming = nil
	else
		local before = glowAtRoundStart
		glowAtRoundStart = nil
		if before ~= nil then
			homecoming = { before = before, since = os.clock() }
		end
		roundKey = nil
	end
	-- The tray's fill starts again without a pop.
	for _, entry in trayButtons do
		entry.progress = nil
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
		refuseTray(entry)
		return
	end
	Kit.playSound("uiSelect")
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
		refuse(button)
		return
	end
	task.spawn(function()
		if not BuildController.upgradeSelection().ok then
			refuse(button)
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
			refuse(button)
		end
	end)
end

-- Play and Done send a Round command; a refusal (or no answer) is refused on the button. A second tap while one is on
-- its way does nothing.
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
			refuse(button)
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
			refuse(button)
		end
	end)
end

-- A horizontal line across the score bar: `width` of the bar from `x`, in `color`.
local function line(name: string, parent: Instance, x: number, width: number, color: Color3): Frame
	local frame = Kit.panel({
		name = name,
		size = UDim2.fromScale(width, LINE_HEIGHT),
		position = UDim2.fromScale(x, 1),
		anchor = Vector2.new(0, 0.5),
		parent = parent,
		color = color,
		transparency = 0,
		rounded = false,
	})
	return frame
end

-- The vertical score bar of a round: the glass track with its fill, the best line, the pace line and the medal ticks,
-- each tick with its medal's letter.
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
	})
	-- White under its gradient, so the gradient shows its own colours: arena at the bottom, the beam's focus on top.
	local fill = Kit.panel({
		name = "ScoreFill",
		size = UDim2.fromScale(1, 0),
		position = UDim2.fromScale(0, 1),
		anchor = Vector2.new(0, 1),
		parent = track,
		color = Theme.white,
		transparency = 0,
	})
	Kit.gradient(fill, Theme.colors.sunCore, Theme.colors.arena)
	-- Ticks are placed for each board on refresh (its Bronze and Silver lines differ).
	local ticks: { [string]: Frame } = {}
	for _, medal in MEDALS do
		local tick = line(`Tick_{medal}`, root, 0, TICK_WIDTH, Theme.medal[medal])
		-- The medal's letter just past the line's end, in the letters' own lane, so no tick is told by colour alone. Its
		-- box is given against the thin line (LETTER_LINES line heights tall), so it moves with the line.
		Kit.label({
			name = "TickLetter",
			text = Theme.medalLetter[medal] or "",
			size = UDim2.fromScale(LETTER_WIDTH / TICK_WIDTH, LETTER_LINES),
			position = UDim2.fromScale(LETTER_LEFT / TICK_WIDTH, 0.5),
			anchor = Vector2.new(0, 0.5),
			parent = tick,
			color = Theme.medal[medal],
			align = Enum.TextXAlignment.Left,
			role = "micro",
		})
		ticks[medal] = tick
	end
	local best = line("ScoreBest", root, 0, TRACK_WIDTH, Theme.colors.text)
	local ghost = line("Ghost", root, 0, TRACK_WIDTH, Theme.colors.textSoft)
	-- The pace line's name, at its height in the caption lane: "Pace", never a person (contract 7, item 10).
	local pace = Kit.label({
		name = "PaceLabel",
		text = "Pace",
		size = UDim2.fromScale(1 - PACE_LEFT, PACE_HEIGHT),
		position = UDim2.fromScale(PACE_LEFT, 1),
		anchor = Vector2.new(0, 0.5),
		parent = root,
		color = Theme.colors.textSoft,
		align = Enum.TextXAlignment.Left,
		role = "caption",
	})
	return { root = root, fill = fill, best = best, ghost = ghost, pace = pace, ticks = ticks }
end

-- A price: the number (caption role) with a small sun icon just left of it.
local function priceLabel(parent: Instance, size: UDim2, position: UDim2, anchor: Vector2): (TextLabel, Frame)
	local price = Kit.label({
		name = "Price",
		text = "",
		size = size,
		position = position,
		anchor = anchor,
		parent = parent,
		color = Theme.colors.text,
		align = Enum.TextXAlignment.Left,
		role = "caption",
	})
	local icon = Kit.icon("glow", {
		name = "Icon",
		size = UDim2.fromScale(0.4, 0.8),
		position = UDim2.fromScale(-0.04, 0.5),
		anchor = Vector2.new(1, 0.5),
		parent = price,
	})
	return price, icon
end

-- A tray card (D45, icon first): the piece's icon in the top 62 %, the price row (or the bag count) at the bottom, the
-- owned / cap badge at the top right, the affordability fill behind the icon, and the refusal cross over it.
local function makeTrayButton(parent: Instance, kind: string, order: number): TrayButton
	local button = Kit.button({
		name = `Tray_{kind}`,
		text = "",
		size = UDim2.fromScale(1, 0.47),
		parent = parent,
		style = "secondary",
		sound = false,
		onActivated = function()
			onTray(kind)
		end,
	})
	button.LayoutOrder = order
	Kit.new("UICorner", { CornerRadius = Theme.cornerSmall, Parent = button })
	local face = Kit.face(button) or button
	local fill = Kit.panel({
		name = "Fill",
		size = UDim2.fromScale(1, 0),
		position = UDim2.fromScale(0, 1),
		anchor = Vector2.new(0, 1),
		parent = face,
		color = Theme.colors.primary,
		transparency = FILL_TRANSPARENCY,
		rounded = false,
	})
	Kit.new("UICorner", { CornerRadius = Theme.cornerSmall, Parent = fill })
	fill.ZIndex = 0
	local iconKind = if kind == "crystal" then "crystal" else "mirror"
	Kit.icon(iconKind, {
		name = "Icon",
		size = UDim2.fromScale(0.9, 0.58),
		position = UDim2.fromScale(0.5, 0.04),
		anchor = Vector2.new(0.5, 0),
		parent = face,
	})
	local price, priceIcon = priceLabel(face, UDim2.fromScale(0.56, 0.3), UDim2.fromScale(0.4, 0.97), Vector2.new(0, 1))
	local count = Kit.label({
		name = "Count",
		text = "",
		size = UDim2.fromScale(0.42, 0.2),
		position = UDim2.fromScale(0.97, 0.03),
		anchor = Vector2.new(1, 0),
		parent = face,
		color = Theme.colors.ink,
		role = "micro",
	})
	count.BackgroundColor3 = Theme.colors.accent
	count.BackgroundTransparency = 0
	Kit.new("UICorner", { CornerRadius = UDim.new(0.5, 0), Parent = count })
	local bag = Kit.label({
		name = "Bag",
		text = "",
		size = UDim2.fromScale(0.9, 0.3),
		position = UDim2.fromScale(0.5, 0.97),
		anchor = Vector2.new(0.5, 1),
		parent = face,
		color = Theme.colors.good,
		role = "label",
	})
	bag.Visible = false
	local cross = Kit.label({
		name = "Cross",
		text = "X",
		size = UDim2.fromScale(0.8, 0.58),
		position = UDim2.fromScale(0.5, 0.04),
		anchor = Vector2.new(0.5, 0),
		parent = face,
		color = Theme.colors.bad,
		role = "title",
	})
	cross.ZIndex = 2
	cross.Visible = false
	-- The selected tool is outlined.
	local stroke = Kit.new("UIStroke", {
		Name = "Selected",
		Color = Theme.colors.accent,
		Thickness = Theme.stroke.selected,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		Enabled = false,
		Parent = button,
	}) :: UIStroke
	return {
		button = button,
		price = price,
		priceIcon = priceIcon,
		count = count,
		bag = bag,
		fill = fill,
		cross = cross,
		stroke = stroke,
		selected = nil,
		progress = nil,
		crossShown = 0,
	}
end

-- Builds the HUD and subscribes it to the controllers. Called once by Main.client, after every controller's
-- init and before any start (contract 4.6). `parent` is for a check that has no PlayerGui; Main passes nothing,
-- and the ScreenGui goes to the local player's PlayerGui.
function Hud.init(parent: Instance?)
	if built then
		return
	end
	built = true
	local gui = Kit.screen("Hud", Theme.displayOrder.Hud, parent)
	screen = gui
	local safe = Kit.safeArea(gui)

	-- Left column, top: the Glow chip (a sun icon and Glow), the rate under it and the rate pop.
	local chip = Kit.panel({
		name = "GlowChip",
		size = UDim2.fromScale(LEFT_WIDTH, 0.13),
		parent = safe,
	})
	glowChip = chip
	-- The icon about 30 % of the chip, Glow the rest (spec 3.3), with a little air at both ends.
	Kit.icon("glow", {
		name = "Icon",
		size = UDim2.fromScale(0.28, 0.7),
		position = UDim2.fromScale(0.03, 0.5),
		anchor = Vector2.new(0, 0.5),
		parent = chip,
	})
	glowLabel = Kit.label({
		name = "Glow",
		text = "0",
		size = UDim2.fromScale(0.66, 0.84),
		position = UDim2.fromScale(0.32, 0.08),
		parent = chip,
		color = Theme.colors.text,
		align = Enum.TextXAlignment.Left,
		role = "title",
	})
	rateLabel = Kit.label({
		name = "Rate",
		text = "0/s",
		size = UDim2.fromScale(LEFT_WIDTH, 0.07),
		position = UDim2.fromScale(0, 0.14),
		parent = safe,
		color = Theme.colors.textSoft,
		align = Enum.TextXAlignment.Left,
		role = "caption",
	})
	local pop = Kit.label({
		name = "RatePop",
		text = "",
		size = UDim2.fromScale(LEFT_WIDTH, RATE_POP_HEIGHT),
		position = RATE_POP_HOME,
		parent = safe,
		color = Theme.colors.good,
		align = Enum.TextXAlignment.Left,
		role = "label",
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
		style = "secondary",
		onActivated = onUpgrade,
	})
	local upgradeFace = Kit.face(upgrade) or upgrade
	Kit.icon("upgrade", {
		name = "Icon",
		size = UDim2.fromScale(0.34, 0.8),
		position = UDim2.fromScale(0.04, 0.5),
		anchor = Vector2.new(0, 0.5),
		parent = upgradeFace,
	})
	upgradePrice, upgradePriceIcon =
		priceLabel(upgradeFace, UDim2.fromScale(0.4, 0.6), UDim2.fromScale(0.56, 0.5), Vector2.new(0, 0.5))
	upgradeButton = upgrade
	pickUpButton = Kit.button({
		name = "PickUp",
		text = "Pick up",
		size = UDim2.fromScale(1, 0.48),
		position = UDim2.fromScale(0, 0.52),
		parent = frame,
		style = "secondary",
		icon = "pickup",
		onActivated = onPickUp,
	})

	-- Yard mode, right column bottom: Play (R1), hidden until HudModel.playVisible.
	local play = Kit.button({
		name = "Play",
		text = "Round",
		size = UDim2.fromScale(RIGHT_WIDTH, PLAY_HEIGHT),
		position = UDim2.fromScale(1, 1),
		anchor = Vector2.new(1, 1),
		parent = safe,
		style = "primary",
		onActivated = onPlay,
	})
	play.Visible = false
	Kit.new("UICorner", { CornerRadius = Theme.cornerSmall, Parent = play })
	playStroke = Kit.new("UIStroke", {
		Name = "Pulse",
		Color = Theme.colors.accent,
		Thickness = Theme.stroke.pulse,
		Transparency = PULSE_REST,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		Enabled = false,
		Parent = play,
	}) :: UIStroke
	playButton = play

	-- Round mode (R1), the left column: the timer chip at its top (where Glow's chip sits at home), then the score bar,
	-- the points and Done; the countdown and GO over the yard.
	local timer = Kit.label({
		name = "Timer",
		text = "",
		size = UDim2.fromScale(LEFT_WIDTH, TIMER_HEIGHT),
		position = UDim2.fromScale(0, TIMER_TOP),
		parent = safe,
		color = Theme.colors.text,
		role = "title",
	})
	-- A chip of its own: a solid glass colour (a gradient would tint the text too) with an arena Edge.
	timer.BackgroundColor3 = Theme.colors.panelTop:Lerp(Theme.colors.panelBottom, 0.5)
	timer.BackgroundTransparency = Theme.panelTransparency
	Kit.new("UICorner", { CornerRadius = Theme.corner, Parent = timer })
	Kit.stroke(timer, Theme.colors.arena, Theme.stroke.panel)
	timer.Visible = false
	timerLabel = timer
	local score = makeScoreBar(safe)
	score.root.Visible = false
	scoreBar = score
	local points = Kit.label({
		name = "Points",
		text = "0",
		size = UDim2.fromScale(LEFT_WIDTH, POINTS_HEIGHT),
		position = UDim2.fromScale(0, POINTS_TOP),
		parent = safe,
		color = Theme.colors.text,
		align = Enum.TextXAlignment.Left,
		role = "title",
	})
	points.Visible = false
	pointsLabel = points
	local done = Kit.button({
		name = "Done",
		text = "Done",
		size = UDim2.fromScale(LEFT_WIDTH, DONE_HEIGHT),
		position = UDim2.fromScale(0, DONE_TOP),
		parent = safe,
		style = "secondary",
		onActivated = onDone,
	})
	done.Visible = false
	doneButton = done
	local countdown = Kit.label({
		name = "Countdown",
		text = "",
		size = UDim2.fromScale(0.2, 0.35),
		position = UDim2.fromScale(0.5, 0.45),
		anchor = Vector2.new(0.5, 0.5),
		parent = safe,
		color = Theme.colors.sun,
		role = "hero",
	})
	countdown.Visible = false
	countdownLabel = countdown
	local go = Kit.label({
		name = "Go",
		text = "GO",
		size = UDim2.fromScale(0.3, 0.35),
		position = UDim2.fromScale(0.5, 0.45),
		anchor = Vector2.new(0.5, 0.5),
		parent = safe,
		color = Theme.colors.good,
		role = "hero",
	})
	go.Visible = false
	goLabel = go

	SessionController.changed:connect(onSessionChanged)
	BuildController.trayRefused:connect(function(kind: string)
		local entry = trayButtons[kind]
		if entry ~= nil then
			refuseTray(entry)
		end
	end)
	RoundController.modeChanged:connect(onModeChanged)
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
