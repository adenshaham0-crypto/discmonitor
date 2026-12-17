--!strict
-- ResultsPanel: the end of a round (Round Toy Contract 3.9, chunk R1).
--
-- A ScreenGui named Results, shown while the round's `result` key is there. It keeps the board in view: the medal
-- plate and the points sit in the left column, Home in the right one. It shows and it asks; it decides nothing: the
-- medal comes in the `result` key (the server's Round.medalOf), and its colour from Theme.
--   Medal         a plate in the medal's colour with its letter and name; attribute Medal
--   ResultPoints  the points; attribute Points
--   Home          sends "home"; a refusal is shown on it
-- No offer, price or shop link ever appears here (Competitive Rounds Proposal, section 3). Next, the recipe chip and
-- the Keeper's line reveal are R2.
--
-- Polish pass 1 (D57, build/polish/spec.md 3.3) makes the result a short ceremony, timed by Logic/Ceremony (pure):
-- the `Dim` backdrop fades in (uiOpen), the medal plate punches in with its medal's sound, the points count up and the
-- `TickRow` lights a medal icon as the count passes each threshold, and "coins" plays at the end of the count. The
-- children, in creation order (so each draws over the one before):
--   Dim           the backdrop over the safe area and past it to the screen's edges, in the background colour
--   Skip          a see-through ghost button over everything below it (its Edge not drawn): a tap jumps the ceremony
--                 to its end
--   Medal, ResultPoints, TickRow, Home
-- What the checks read is final the moment the result arrives: Medal is visible with its `Medal` attribute, and
-- ResultPoints carries its `Points`. The ceremony moves only children, a Pop scale, transparencies and text, never
-- `Visible`; after Home the panel hides at once. Every step re-asserts its end state at the timeline's `home` step
-- (task.delay), so a client without a tween engine ends in the same state.
--
-- Requiring this module touches no player, camera or PlayerGui (Yard Toy Contract chunk 1 note); init does, unless it
-- is given a parent (a server task does that, ROUND-1 step 11).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Ceremony = require(ReplicatedStorage.Shared.Logic.Ceremony)
local HudLayout = require(ReplicatedStorage.Shared.Config.HudLayout)
local Round = require(ReplicatedStorage.Shared.Logic.Round)

local RoundController = require(script.Parent.Parent.Controllers.RoundController)
local Kit = require(script.Parent.Kit)
local Theme = require(script.Parent.Theme)

local ResultsPanel = {}

-- The same columns as the Hud, so the yard stays in view.
local LEFT_WIDTH = HudLayout.LEFT_WIDTH
local RIGHT_WIDTH = HudLayout.RIGHT_WIDTH
-- The backdrop's see-through-ness once it has faded in.
local DIM_REST = 0.35
-- The medal plate punches in from this scale.
local PUNCH_FROM = 0.6
-- A medal icon in the tick row before its threshold is passed, and the pop when it lights.
local UNLIT = 0.7
local TICK_POP = 1.3
-- The medal plate's gradient: the medal's colour lightened toward white at the top and darkened toward ink below.
local PLATE_LIGHT = 0.25
local PLATE_DARK = 0.35
-- The medal icon's disc, a little lighter than its plate.
local DISC_LIGHT = 0.35
-- The backdrop reaches past the safe area on every side by this share of it, so it dims the whole screen (the bands
-- under the notch, the top bar and the safe margin too) instead of drawing a hard edge across the yard.
local DIM_OVERHANG = 0.5
-- The medal plate (left column), centred on its own middle so its punch grows from the centre (a UIScale keeps the
-- AnchorPoint still).
local PLATE_TOP, PLATE_HEIGHT = 0.05, 0.3
-- The points under the plate, tall enough for the hero role's maximum to bind on a phone, and the tick row under them.
local POINTS_TOP, POINTS_HEIGHT = 0.37, 0.2
local ROW_TOP, ROW_HEIGHT = 0.59, 0.08
-- A tick row icon's width, as a share of the row (each is centred in its quarter).
local TICK_SIZE = 0.22

-- The medal's name on its plate. Names of things, not instructions (U6).
local MEDAL_NAMES: { [string]: string } =
	{ none = "No medal", bronze = "Bronze", silver = "Silver", gold = "Gold", sun = "Sun" }
-- The tick row, lowest first, and each medal's rank (a tick lights only up to the result's own medal).
local TICK_MEDALS = { "bronze", "silver", "gold", "sun" }
local RANK: { [string]: number } = { none = 0, bronze = 1, silver = 2, gold = 3, sun = 4 }

local built = false
local screen: ScreenGui? = nil
local root: Frame? = nil
local dim: Frame? = nil
local medalPlate: Frame? = nil
local medalIcon: Frame? = nil
local medalLabel: TextLabel? = nil
local pointsLabel: TextLabel? = nil
local tickIcons: { [string]: Frame } = {}
local homeButton: TextButton? = nil
local sending = false

-- The ceremony now on screen. `generation` cancels the steps of an older one; `steps` is its timeline.
type Running = {
	generation: number,
	points: number,
	medal: string,
	steps: { Ceremony.Step },
	cancelCount: (() -> ())?,
	medalShown: boolean,
	countSounded: boolean,
	finished: boolean,
}
local generation = 0
local running: Running? = nil
-- The result the ceremony belongs to, so the same result seen again (a mode change, a resend) does not restart it.
local shownKey: string? = nil

local function pointsText(value: number): string
	return tostring(math.floor(value + 0.5))
end

-- Every part of an icon at `transparency` (all of a medal icon's parts are solid at rest).
local function iconAlpha(icon: Instance, transparency: number)
	for _, item in icon:GetDescendants() do
		if item:IsA("Frame") then
			item.BackgroundTransparency = transparency
		elseif item:IsA("UIStroke") then
			item.Transparency = transparency
		elseif item:IsA("TextLabel") then
			item.TextTransparency = transparency
		end
	end
end

-- The plate's look for `medal`: its gradient, its icon's disc and letter, and its name's colour. The name is ink on the
-- bright medal plates and light text on the dull "none" plate, where ink would read at only about 2.5:1 (the light
-- text reads at 5.8:1 or more there).
local function dressPlate(medal: string)
	local plate, icon = medalPlate, medalIcon
	if plate == nil or icon == nil then
		return
	end
	local color = Theme.medal[medal] or Theme.medal.none
	Kit.gradient(plate, color:Lerp(Theme.white, PLATE_LIGHT), color:Lerp(Theme.colors.ink, PLATE_DARK))
	if medalLabel ~= nil then
		medalLabel.TextColor3 = if Theme.medal[medal] == nil or medal == "none"
			then Theme.colors.text
			else Theme.colors.ink
	end
	local disc = icon:FindFirstChild("IconDisc")
	if disc ~= nil and disc:IsA("Frame") then
		disc.BackgroundColor3 = color:Lerp(Theme.white, DISC_LIGHT)
	end
	local letter = icon:FindFirstChild("Letter")
	if letter ~= nil and letter:IsA("TextLabel") then
		letter.Text = Theme.medalLetter[medal] or ""
	end
end

-- The medal plate and everything on it, shown (0) or not yet punched in (1).
local function plateAlpha(transparency: number)
	local plate, icon, name = medalPlate, medalIcon, medalLabel
	if plate == nil or icon == nil or name == nil then
		return
	end
	plate.BackgroundTransparency = transparency
	local edge = plate:FindFirstChild("Edge")
	if edge ~= nil and edge:IsA("UIStroke") then
		edge.Transparency = transparency
	end
	iconAlpha(icon, transparency)
	name.TextTransparency = transparency
end

local function lightTick(medal: string, lit: boolean)
	local icon = tickIcons[medal]
	if icon ~= nil then
		iconAlpha(icon, if lit then 0 else UNLIT)
	end
end

-- Whether a tick step lights its icon: only up to the result's own medal, so the row never claims more than the
-- plate (a board's Bronze and Silver lines sit above the row's fixed minimums).
local function lights(state: Running, step: Ceremony.Step): boolean
	local medal = step.medal or ""
	return (RANK[medal] or 99) <= (RANK[state.medal] or 0)
end

-- A step's end state, as if it had run to the end.
local function finishStep(state: Running, step: Ceremony.Step)
	if step.kind == "backdrop" then
		if dim ~= nil then
			dim.BackgroundTransparency = DIM_REST
		end
	elseif step.kind == "medal" then
		plateAlpha(0)
	elseif step.kind == "count" then
		local cancel = state.cancelCount
		state.cancelCount = nil
		if cancel ~= nil then
			cancel()
		end
		if pointsLabel ~= nil then
			pointsLabel.Text = pointsText(state.points)
		end
		-- The count's sound plays at its end, once, however the end comes (its own end, `home`, or Skip).
		local sound = step.sound
		if sound ~= nil and not state.countSounded then
			state.countSounded = true
			Kit.playSound(sound)
		end
	elseif step.kind == "tick" then
		if lights(state, step) then
			lightTick(step.medal or "", true)
		end
	end
end

-- Every step's end state: the ceremony's final screen.
local function finishAll(state: Running)
	state.finished = true
	for _, step in state.steps do
		finishStep(state, step)
	end
end

local function startStep(state: Running, step: Ceremony.Step)
	if state.generation ~= generation or state.finished then
		return
	end
	if step.kind == "backdrop" then
		local backdrop = dim
		if backdrop ~= nil then
			backdrop.BackgroundTransparency = 1
			Kit.tween(backdrop, step.duration, { BackgroundTransparency = DIM_REST })
		end
	elseif step.kind == "medal" then
		state.medalShown = true
		plateAlpha(0)
		local plate = medalPlate
		if plate ~= nil and step.duration > 0 then
			Kit.pop(plate, PUNCH_FROM, step.duration)
		end
	elseif step.kind == "count" then
		local label = pointsLabel
		if label ~= nil then
			state.cancelCount = Kit.countTo(label, 0, state.points, step.duration, pointsText)
		end
		task.delay(step.duration, function()
			if state.generation == generation then
				finishStep(state, step)
			end
		end)
	elseif step.kind == "tick" then
		local medal = step.medal or ""
		if lights(state, step) then
			lightTick(medal, true)
			local icon = tickIcons[medal]
			if icon ~= nil then
				Kit.pop(icon, TICK_POP)
			end
		end
	elseif step.kind == "home" then
		finishAll(state)
		return
	end
	-- Every sound except the count's (which plays at its end) plays as its step starts.
	local sound = step.sound
	if sound ~= nil and step.kind ~= "count" then
		Kit.playSound(sound)
	end
end

-- Stops the ceremony on screen, if any: its pending steps do nothing, and its count stops.
local function stopCeremony()
	generation += 1
	local state = running
	running = nil
	if state ~= nil then
		local cancel = state.cancelCount
		state.cancelCount = nil
		if cancel ~= nil then
			cancel()
		end
	end
end

-- The ceremony for `points` and `medal`: the screen's start state, then Ceremony.timeline's steps on task.delay.
local function startCeremony(points: number, medal: string)
	stopCeremony()
	local reduced = Kit.reducedMotion()
	local state: Running = {
		generation = generation,
		points = points,
		medal = medal,
		steps = Ceremony.timeline(points, medal, reduced),
		cancelCount = nil,
		medalShown = false,
		countSounded = false,
		finished = false,
	}
	running = state
	-- The start state: no backdrop yet, the plate not punched in, the count at 0, the tick row unlit.
	if dim ~= nil then
		dim.BackgroundTransparency = 1
	end
	dressPlate(medal)
	plateAlpha(1)
	if pointsLabel ~= nil then
		pointsLabel.Text = pointsText(0)
	end
	for _, tickMedal in TICK_MEDALS do
		lightTick(tickMedal, false)
	end
	for _, step in state.steps do
		if step.at <= 0 then
			startStep(state, step)
		else
			task.delay(step.at, startStep, state, step)
		end
	end
end

-- Skip: the ceremony jumps to its final screen (the medal's sound still plays if the plate had not come in yet).
local function onSkip()
	local state = running
	if state == nil or state.finished or state.generation ~= generation then
		return
	end
	if not state.medalShown then
		state.medalShown = true
		for _, step in state.steps do
			if step.kind == "medal" and step.sound ~= nil then
				Kit.playSound(step.sound)
			end
		end
	end
	finishAll(state)
	local plate = medalPlate
	if plate ~= nil then
		-- A punch still in flight lands now.
		Kit.pop(plate, 1, 0)
	end
end

local function resultKey(result: Round.ResultView): string
	return `{result.board}|{result.points}|{result.medal}|{result.edits}|{result.endedBy}|{tostring(result.bestAt)}`
end

local function show()
	local frame, plate, points = root, medalPlate, pointsLabel
	if frame == nil or plate == nil or points == nil then
		return
	end
	local result = RoundController.result()
	local showing = result ~= nil and RoundController.mode() == "round"
	frame.Visible = showing
	if result == nil or not showing then
		if shownKey ~= nil then
			shownKey = nil
			stopCeremony()
		end
		return
	end
	-- Final at once: the attributes a check reads, and the plate's name.
	local name = result.medal
	plate:SetAttribute("Medal", name)
	points:SetAttribute("Points", result.points)
	if medalLabel ~= nil then
		medalLabel.Text = MEDAL_NAMES[name] or name
	end
	local key = resultKey(result)
	if key ~= shownKey then
		shownKey = key
		startCeremony(result.points, name)
	end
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
			-- A refusal (U6): the Face wobbles, the button flashes red, and `refuse` plays.
			local face = Kit.face(button)
			if face ~= nil then
				Kit.wobble(face)
			end
			Kit.flash(button, Theme.colors.bad)
			Kit.playSound("refuse")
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
	local gui = Kit.screen("Results", Theme.displayOrder.Results, parent)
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

	-- A plain plate in the background colour, see-through until the ceremony fades it in. It covers the safe area and
	-- overhangs it on every side (Scale only), and the screen lets it reach under the notch too, so the whole screen
	-- dims evenly. It does not sink input (Kit.panel), and nothing else on this screen leaves the safe area.
	dim = Kit.panel({
		name = "Dim",
		size = UDim2.fromScale(1 + 2 * DIM_OVERHANG, 1 + 2 * DIM_OVERHANG),
		position = UDim2.fromScale(0.5, 0.5),
		anchor = Vector2.new(0.5, 0.5),
		parent = frame,
		color = Theme.colors.background,
		transparency = 1,
		rounded = false,
	})
	pcall(function()
		gui.ClipToDeviceSafeArea = false
	end)
	local skip = Kit.button({
		name = "Skip",
		text = "",
		size = UDim2.fromScale(1, 1),
		parent = frame,
		style = "ghost",
		sound = false,
		onActivated = onSkip,
	})
	-- Skip is an invisible tap layer the size of the panel: its ghost Edge would draw a rounded frame around the whole
	-- screen that shrinks and sinks with every press, so the Edge is kept but not drawn.
	local skipFace = Kit.face(skip)
	local skipEdge = if skipFace ~= nil then skipFace:FindFirstChild("Edge") else nil
	if skipEdge ~= nil and skipEdge:IsA("UIStroke") then
		skipEdge.Enabled = false
	end

	local plate = Kit.panel({
		name = "Medal",
		size = UDim2.fromScale(LEFT_WIDTH, PLATE_HEIGHT),
		position = UDim2.fromScale(LEFT_WIDTH / 2, PLATE_TOP + PLATE_HEIGHT / 2),
		anchor = Vector2.new(0.5, 0.5),
		parent = frame,
		color = Theme.white,
		transparency = 0,
	})
	Kit.gradient(plate, Theme.medal.none, Theme.medal.none)
	local edge = Kit.stroke(plate, Theme.colors.panelEdge, Theme.stroke.panel)
	edge.Transparency = 0
	medalPlate = plate
	medalIcon = Kit.icon("medal", {
		name = "Icon",
		size = UDim2.fromScale(0.9, 0.52),
		position = UDim2.fromScale(0.5, 0.05),
		anchor = Vector2.new(0.5, 0),
		parent = plate,
		color = Theme.medal.none,
		letter = Theme.medalLetter.none,
	})
	-- Tall enough for the title role's maximum to bind (32 px on a 375 px phone under the top bar).
	medalLabel = Kit.label({
		name = "MedalName",
		text = "",
		size = UDim2.fromScale(0.92, 0.38),
		position = UDim2.fromScale(0.5, 0.97),
		anchor = Vector2.new(0.5, 1),
		parent = plate,
		color = Theme.colors.text,
		role = "title",
	})
	local points = Kit.label({
		name = "ResultPoints",
		text = "",
		size = UDim2.fromScale(LEFT_WIDTH, POINTS_HEIGHT),
		position = UDim2.fromScale(0, POINTS_TOP),
		parent = frame,
		color = Theme.colors.text,
		role = "hero",
	})
	-- A number is never broken across two lines: a long one shrinks to fit the column instead.
	points.TextWrapped = false
	pointsLabel = points
	local row = Kit.panel({
		name = "TickRow",
		size = UDim2.fromScale(LEFT_WIDTH, ROW_HEIGHT),
		position = UDim2.fromScale(0, ROW_TOP),
		parent = frame,
		transparency = 1,
		rounded = false,
	})
	-- Each icon centred in its quarter of the row, so its pop grows from its middle.
	for order, medal in TICK_MEDALS do
		local icon = Kit.icon("medal", {
			name = "Icon",
			size = UDim2.fromScale(TICK_SIZE, 1),
			position = UDim2.fromScale((order - 0.5) / #TICK_MEDALS, 0.5),
			anchor = Vector2.new(0.5, 0.5),
			parent = row,
			color = Theme.medal[medal],
			letter = Theme.medalLetter[medal],
		})
		tickIcons[medal] = icon
		lightTick(medal, false)
	end
	homeButton = Kit.button({
		name = "Home",
		text = "Home",
		size = UDim2.fromScale(RIGHT_WIDTH, 0.16),
		position = UDim2.fromScale(1, 1),
		anchor = Vector2.new(1, 1),
		parent = frame,
		style = "primary",
		sound = "uiBack",
		onActivated = onHome,
	})

	RoundController.resultChanged:connect(function()
		show()
	end)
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
