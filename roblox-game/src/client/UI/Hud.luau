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
-- Requiring this module touches no player, camera or PlayerGui (contract chunk 1 note); init does.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Game = require(ReplicatedStorage.Shared.Logic.Game)
local HudModel = require(ReplicatedStorage.Shared.Logic.HudModel)

local BuildController = require(script.Parent.Parent.Controllers.BuildController)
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
-- The rate last shown, for RatePop. nil until the first session.
local shownRate: number? = nil
local lastRefresh = -math.huge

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
	upgrade.Visible = state.upgrade
	local cost = state.upgradePrice
	local usable = state.canUpgrade and not BuildController.purchasePending()
	price.Text = if cost ~= nil then HudModel.number(cost) else "-"
	dim(upgrade, not usable, { price, title })
	upgrade:SetAttribute("Price", cost)
	upgrade:SetAttribute("Usable", usable)
end

-- Brings every number and every greyed button up to date with the newest mirror and Glow.
local function refresh()
	local session = SessionController.session()
	local label, rate = glowLabel, rateLabel
	if label == nil or rate == nil then
		return
	end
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

-- After every rebuild of the mirror: pop the rate difference if the rate changed, then refresh.
local function onSessionChanged(session: Game.Session)
	local pop = ratePop
	local before = shownRate
	shownRate = session.baseRate
	if pop ~= nil and before ~= nil then
		local text = HudModel.popText(before, session.baseRate)
		if text ~= nil then
			pop.Text = text
			pop.TextColor3 = if session.baseRate > before then Theme.colors.good else Theme.colors.bad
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
	if not HudModel.tray(session, kind, SessionController.paidGlow()).usable then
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

	SessionController.changed:connect(onSessionChanged)
	BuildController.toolChanged:connect(function()
		refresh()
	end)
	BuildController.selectionChanged:connect(function()
		refresh()
	end)
	RunService.Heartbeat:Connect(onHeartbeat)
	local session = SessionController.session()
	if session ~= nil then
		shownRate = session.baseRate
	end
	refresh()
end

-- The HUD's ScreenGui, nil before init.
function Hud.screen(): ScreenGui?
	return screen
end

return Hud
