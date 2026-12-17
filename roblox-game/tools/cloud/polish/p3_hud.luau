--!strict
-- Polish check p3_hud (build/polish/spec.md 7.1, P3), on a booted world: the HUD and the results panel restyled on the
-- pass-1 Kit keep every name, class and visibility the dry runs read, and their new motion and sound land in their
-- rest states under the stand-in (whose TweenService does nothing and whose Heartbeat fires only when the check says
-- so):
--   every TextButton of Hud and Results has a Face and a UISizeConstraint of at least 44, and nothing is sized in
--   pixels; the reserved names (the CHUNK3 and ROUND1 lists of tasks/kit, plus Glow, Rate, MedalName, the UIStroke
--   Pulse under Play and Selected under each tray card) occur once each, in their screen, with their class, and every
--   other descendant has a name of spec 4.9 (or its class name); Glow reads HudModel.glowText of its Glow; every
--   TickLetter sits in a lane of the score bar that the "Pace" caption never enters; the results backdrop reaches past
--   the safe area, and Skip draws no Edge;
--   the Timer chip sits at the top of the left column (inside HudLayout's left edge), above the score track and clear
--   of all the score bar draws; at 667x375, 852x393 and 1024x768 the timer, the bar with its letters and caption,
--   Points, Done and Pick up never overlap, nothing starts under the top inset, and the buttons are 44 x 44 px or more;
--   the "Pace" caption and the tick letters are tall enough for their roles' maxima to bind (spec 2.7), and under the
--   reference top bar so are the Timer and Points, and Done's own share reaches Kit's 44 px;
--   a tap on Tray_crystal while it cannot be paid logs `refuse`, shows its Cross, and the Face's Rotation rests at 0;
--   the crystal card's Fill rises to full and plays uiSelect once the Glow pays it; at its cap (the client's cap
--   lowered for a beat) it shows no Fill and plays nothing; Play's Pulse is on before the first round;
--   a round started as dryrun_round1 starts one (a tap on (3,3), 40 s idle, Play): Timer "2:00", Countdown visible with
--   Count 3 (countBeep), Go there; live: the countdown hides, Go shows (go); the answer placed by taps: ScoreFill on
--   its target after 0.5 s of beats; RatePop shows "+N" and rests (before its rise) in the left column, under all the
--   score bar draws and above Points, in pixels on all three screens; a skip into the last 15 s: the timer is ember,
--   no tick letter meets the "Pace" caption at the final pace, and under 10 s the timer beats (tick);
--   Done: after settle and one beat Medal is visible with the result's medal and ResultPoints carries its points;
--   the text counts up (shows a value between 0 and the points) and is final by 2.7 s, MedalName reads in its plate's
--   colour, the backdrop and the plate are at rest, the tick row is lit up to the medal, and uiOpen, the medal's sound
--   and coins were played; Home: Medal hides at once, Glow and Play show, the Pulse is off, and the homecoming "+N"
--   pops with coins; in a second round, Skip activated once the count is seen under way makes the text final at once;
--   a server task's Hud.init(folder) and ResultsPanel.init(folder) build both screens (ROUND-1 step 11).

local task = require("@lune/task")

local TaskKit = require("../tasks/kit")
local BeamSim = require("../../../src/shared/Logic/BeamSim")
local BoardAnswers = require("../../../src/server/Data/BoardAnswers")
local Layout = require("../../../src/shared/Logic/Layout")

-- UDim scales are stored as 32-bit floats.
local EPS = 1e-6

-- The class of every reserved name (spec 1.2).
local HUD_CLASSES: { [string]: string } = {
	Glow = "TextLabel",
	Rate = "TextLabel",
	RatePop = "TextLabel",
	Tray = "Frame",
	Tray_mirror = "TextButton",
	Tray_crystal = "TextButton",
	Bar = "Frame",
	Upgrade = "TextButton",
	PickUp = "TextButton",
	Play = "TextButton",
	Timer = "TextLabel",
	Score = "Frame",
	ScoreFill = "Frame",
	ScoreBest = "Frame",
	Ghost = "Frame",
	Tick_bronze = "Frame",
	Tick_silver = "Frame",
	Tick_gold = "Frame",
	Tick_sun = "Frame",
	Points = "TextLabel",
	Done = "TextButton",
	Countdown = "TextLabel",
}
local RESULTS_CLASSES: { [string]: string } = {
	Medal = "Frame",
	MedalName = "TextLabel",
	ResultPoints = "TextLabel",
	Home = "TextButton",
}
-- Names in the screens before pass 1 that are not reserved, and the names spec 4.9 adds.
local OLD_NAMES = { "Safe", "Panel", "Price", "Count", "Bag", "Track", "PaceLabel", "Pulse", "Selected" }
local NEW_NAMES = {
	"Face",
	"Lip",
	"Label",
	"Icon",
	"Letter",
	"Shade",
	"Edge",
	"Press",
	"Pop",
	"IconDisc",
	"IconCore",
	"IconBase",
	"IconGlass",
	"IconGem",
	"IconShard",
	"IconUpperL",
	"IconUpperR",
	"IconLowerL",
	"IconLowerR",
	"IconDownL",
	"IconDownR",
	"IconDial",
	"IconHand",
	"GlowChip",
	"Fill",
	"Cross",
	"TickLetter",
	"Go",
	"Dim",
	"Skip",
	"TickRow",
	-- Pass 2 (D59, build/pass2/spec.md 4.4 and 6.2 item 14).
	"SoundToggle",
	"CuePulse",
	"Next",
	"RewardRow",
	"RewardText",
	"IconSlash",
	"IconChevronA",
	"IconChevronB",
	"IconNote",
	"IconStem",
	"IconSpeaker",
	"IconCone",
	"IconWave",
}
local RANK: { [string]: number } = { none = 0, bronze = 1, silver = 2, gold = 3, sun = 4 }
local MEDALS = { "bronze", "silver", "gold", "sun" }

-- A GuiObject's box in its parent's units (Scale only, so no pixels are needed): `parent` is the parent's own box.
type Rect = { x: number, y: number, w: number, h: number }
local WHOLE: Rect = { x = 0, y = 0, w = 1, h = 1 }
local function rectIn(item: any, parent: Rect): Rect
	local size, position, anchor = item.Size, item.Position, item.AnchorPoint
	local w, h = parent.w * size.X.Scale, parent.h * size.Y.Scale
	return {
		x = parent.x + parent.w * position.X.Scale - anchor.X * w,
		y = parent.y + parent.h * position.Y.Scale - anchor.Y * h,
		w = w,
		h = h,
	}
end
local function sharesX(a: Rect, b: Rect, eps: number?): boolean
	local e = eps or EPS
	return a.x < b.x + b.w - e and b.x < a.x + a.w - e
end
local function overlaps(a: Rect, b: Rect, eps: number?): boolean
	local e = eps or EPS
	return sharesX(a, b, e) and a.y < b.y + b.h - e and b.y < a.y + a.h - e
end
-- A box in pixels is a Scale box times a few hundred pixels, and so is its float32 noise: two boxes that only touch
-- (RatePop's foot is Points' top) can seem to share a hair. In pixels they overlap only by more than this.
local PX_EPS = 1e-3
-- Whether any of `list` overlaps any of `others`, all in pixels.
local function anyOverlap(list: { Rect }, others: { Rect }): boolean
	for _, a in list do
		for _, b in others do
			if overlaps(a, b, PX_EPS) then
				return true
			end
		end
	end
	return false
end

-- One thing of the round's left column: its boxes in the safe area's units (the score bar has many).
type ColumnEntry = { name: string, item: any, boxes: { Rect } }
-- The screens the left column is laid out for, and the insets it is checked under: Roblox's top bar (36 px in the
-- StarterGui reference, about 58 px today: Yard Toy Contract, chunk 2 note) and, in the worst case, a notch on both
-- sides and a home inset at the bottom.
local SCREENS = { { 667, 375 }, { 852, 393 }, { 1024, 768 } }
type Inset = { top: number, bottom: number, side: number, reference: boolean }
local INSETS: { Inset } = {
	{ top = 36, bottom = 0, side = 0, reference = true },
	{ top = 58, bottom = 21, side = 59, reference = false },
}
-- RatePop rises this share of the safe area's height while it fades (spec 3.3).
local RATE_POP_RISE = 0.04

return {
	name = "p3_hud",
	run = function(ctx: any)
		local problem = ctx.problem
		local note = ctx.note
		local world = ctx.world
		local visible = ctx.visible
		local Kit = ctx.clientModule("UI.Kit")
		local Theme = ctx.clientModule("UI.Theme")
		local Hud = ctx.clientModule("UI.Hud")
		local ResultsPanel = ctx.clientModule("UI.ResultsPanel")
		local roundController = ctx.clientModule("Controllers.RoundController")
		local buildController = ctx.clientModule("Controllers.BuildController")
		local sessionController = ctx.clientModule("Controllers.SessionController")
		local HudModel = ctx.sharedModule("Logic.HudModel")
		local HudLayout = ctx.sharedModule("Config.HudLayout")
		local TextRoles = ctx.sharedModule("Logic.TextRoles")
		local Balance = ctx.sharedModule("Config.Balance")
		local Sounds = ctx.sharedModule("Config.Sounds")
		local workspace = ctx.dataModel:GetService("Workspace")

		-- Every Kit.playSound key logged since `since` (os.clock), oldest first.
		local function soundsSince(since: number): { string }
			local keys: { string } = {}
			for _, entry in Kit.soundLog() do
				if entry.at >= since then
					table.insert(keys, entry.key)
				end
			end
			return keys
		end
		local function count(list: { string }, key: string): number
			local n = 0
			for _, item in list do
				if item == key then
					n += 1
				end
			end
			return n
		end
		-- Beats until at least `seconds` of real time have passed.
		local function beatFor(seconds: number)
			local started = os.clock()
			repeat
				ctx.beat()
			until os.clock() - started >= seconds
		end
		local function sameColor(a: any, b: any): boolean
			return typeof(a) == "Color3"
				and typeof(b) == "Color3"
				and math.abs(a.R - b.R) + math.abs(a.G - b.G) + math.abs(a.B - b.B) < 0.01
		end

		-- The safe area's size in pixels on a `width` x `height` screen under `inset`, inside Theme.safeMargin.
		local function safeSize(width: number, height: number, inset: Inset): (number, number)
			local margin = HudLayout.SAFE_MARGIN_PX
			return width - 2 * inset.side - 2 * margin, height - inset.top - inset.bottom - 2 * margin
		end
		-- An entry's boxes in pixels on a safe area `safeW` x `safeH`: a button's UISizeConstraint grows it past its
		-- Scale box, away from its AnchorPoint.
		local function pixelBoxes(entry: ColumnEntry, safeW: number, safeH: number): { Rect }
			local constraint = if entry.item:IsA("TextButton")
				then entry.item:FindFirstChildOfClass("UISizeConstraint")
				else nil
			local list: { Rect } = {}
			for _, box in entry.boxes do
				local w, h = box.w * safeW, box.h * safeH
				local px: Rect = { x = box.x * safeW, y = box.y * safeH, w = w, h = h }
				if constraint ~= nil then
					local anchor = entry.item.AnchorPoint
					px.w = math.max(w, constraint.MinSize.X)
					px.h = math.max(h, constraint.MinSize.Y)
					px.x -= anchor.X * (px.w - w)
					px.y -= anchor.Y * (px.h - h)
				end
				table.insert(list, px)
			end
			return list
		end

		-- The round's left column (Round Toy Contract 3.9; the lead's decision after pass 1 over spec 3.3's top centre,
		-- where the chip covered part of the board's far row): the Timer chip sits at the top of the left column, inside
		-- its inner edge (HudLayout), above the score track and clear of everything the score bar can draw, wherever its
		-- lines sit; Points, Done and Pick up follow without overlap. Then in pixels, on each SCREEN under each INSETS
		-- case, with Kit's minimum growing a button past its Scale box from its anchor: no two of these overlap, nothing
		-- starts above the safe area (under the top inset), the buttons are 44 x 44 px or more, and the timer's right
		-- edge is inside HudLayout.innerEdges. The "Pace" caption and each tick letter are tall enough for their roles'
		-- maxima to bind (spec 2.7) everywhere, and the Timer and Points for the title role's under the reference top
		-- bar; there Done's own share is Kit's minimum or more, so the minimum does not stretch it past its box.
		-- Returns the column, for RatePop's round place (checked in the round).
		local function leftColumn(found: { [string]: any }): { ColumnEntry }?
			local timer, score, points, done, bar, pickUp =
				found.Timer, found.Score, found.Points, found.Done, found.Bar, found.PickUp
			if timer == nil or score == nil or points == nil or done == nil or bar == nil or pickUp == nil then
				problem("the left column lacks one of Timer, Score, Points, Done, Bar and PickUp")
				return nil
			end
			local timerBox = rectIn(timer, WHOLE)
			local scoreBox = rectIn(score, WHOLE)
			if timerBox.x < -EPS or timerBox.x + timerBox.w > HudLayout.LEFT_WIDTH + EPS then
				problem(
					`the Timer spans x {timerBox.x} to {timerBox.x + timerBox.w} of the safe area, not inside the left column (0 to {HudLayout.LEFT_WIDTH})`
				)
			end
			if timerBox.y < -EPS then
				problem(`the Timer starts at y {timerBox.y}, above the safe area (under the top inset)`)
			end
			local track = score:FindFirstChild("Track")
			local trackBox = track and rectIn(track, scoreBox)
			if trackBox == nil or timerBox.y + timerBox.h > trackBox.y + EPS then
				problem(
					`the Timer (y {timerBox.y} to {timerBox.y + timerBox.h}) is not above the score track (from {trackBox and trackBox.y})`
				)
			end
			-- Every box the score bar can draw: the bar, the track with its fill, and each line (Tick_*, ScoreBest, Ghost,
			-- the PaceLabel) with what it carries, with the line at the bar's top and at its bottom (the HUD moves only a
			-- line's Position.Y).
			local scoreBoxes: { Rect } = { scoreBox }
			local reach = { top = scoreBox.y, bottom = scoreBox.y + scoreBox.h }
			for _, child in score:GetChildren() do
				if not child:IsA("GuiObject") then
					continue
				end
				local ends = if child.Name == "Track" then { child.Position.Y.Scale } else { 0, 1 }
				for _, y in ends do
					local moved = {
						Size = child.Size,
						Position = { X = child.Position.X, Y = { Scale = y } },
						AnchorPoint = child.AnchorPoint,
					}
					local box = rectIn(moved, scoreBox)
					local boxes = { box }
					for _, inner in child:GetChildren() do
						if inner:IsA("GuiObject") then
							table.insert(boxes, rectIn(inner, box))
						end
					end
					for _, each in boxes do
						table.insert(scoreBoxes, each)
						reach.top = math.min(reach.top, each.y)
						reach.bottom = math.max(reach.bottom, each.y + each.h)
					end
				end
			end
			for _, box in scoreBoxes do
				if overlaps(timerBox, box) then
					problem(
						`the Timer (y {timerBox.y} to {timerBox.y + timerBox.h}) meets the score bar, which reaches up to y {reach.top}`
					)
					break
				end
			end
			local barBox = rectIn(bar, WHOLE)
			local doneBox = rectIn(done, WHOLE)
			local column: { ColumnEntry } = {
				{ name = "Timer", item = timer, boxes = { timerBox } },
				{ name = "Score", item = score, boxes = scoreBoxes },
				{ name = "Points", item = points, boxes = { rectIn(points, WHOLE) } },
				{ name = "Done", item = done, boxes = { doneBox } },
				{ name = "PickUp", item = pickUp, boxes = { rectIn(pickUp, barBox) } },
			}
			-- The text boxes whose height must let their role's maximum bind (spec 2.7), as shares of the safe area's
			-- height: the "Pace" caption and each tick letter (given against its thin line) on every inset case, the
			-- Timer and Points under the reference top bar.
			local roleBoxes: { { name: string, role: string, h: number, everywhere: boolean } } = {
				{ name = "Timer", role = "title", h = timerBox.h, everywhere = false },
				{ name = "Points", role = "title", h = rectIn(points, WHOLE).h, everywhere = false },
			}
			local paceLabel = score:FindFirstChild("PaceLabel")
			if paceLabel ~= nil then
				table.insert(
					roleBoxes,
					{ name = "PaceLabel", role = "caption", h = rectIn(paceLabel, scoreBox).h, everywhere = true }
				)
			end
			for _, medal in MEDALS do
				local tick = score:FindFirstChild(`Tick_{medal}`)
				local letter = tick and tick:FindFirstChild("TickLetter")
				if letter ~= nil then
					local h = rectIn(letter, rectIn(tick, scoreBox)).h
					table.insert(
						roleBoxes,
						{ name = `Tick_{medal}'s letter`, role = "micro", h = h, everywhere = true }
					)
				end
			end
			if #roleBoxes ~= 3 + #MEDALS then
				problem("the score bar lacks its PaceLabel or a TickLetter")
			end
			local doneConstraint = done:FindFirstChildOfClass("UISizeConstraint")
			local doneMin = if doneConstraint then doneConstraint.MinSize.Y else 44
			local margin = HudLayout.SAFE_MARGIN_PX
			for _, screen in SCREENS do
				local width, height = screen[1], screen[2]
				local innerLeft = HudLayout.innerEdges(width)
				local timerRight = -1 + 2 * (margin + (timerBox.x + timerBox.w) * (width - 2 * margin)) / width
				if timerRight > innerLeft + 1e-6 then
					problem(
						`at {width}x{height} the Timer's right edge (NDC {timerRight}) is past HudLayout's {innerLeft}`
					)
				end
				for _, inset in INSETS do
					local safeW, safeH = safeSize(width, height, inset)
					local where = `at {width}x{height} under a {inset.top} px top bar`
					if inset.bottom > 0 then
						where ..= ` and a {inset.bottom} px home inset`
					end
					local pixels: { { Rect } } = {}
					for index, entry in column do
						local list = pixelBoxes(entry, safeW, safeH)
						for _, px in list do
							if entry.item:IsA("TextButton") and (px.w < 44 or px.h < 44) then
								problem(`{where} {entry.name} is {px.w} x {px.h} px, under 44 x 44`)
							end
							if px.y < -EPS then
								problem(
									`{where} {entry.name} starts {-px.y} px above the safe area (under the top inset)`
								)
							end
						end
						for before = 1, index - 1 do
							if anyOverlap(pixels[before], list) then
								problem(`{where} {column[before].name} and {entry.name} overlap`)
							end
						end
						pixels[index] = list
					end
					for _, entry in roleBoxes do
						if not (entry.everywhere or inset.reference) then
							continue
						end
						local px, want = entry.h * safeH, TextRoles.size(entry.role, height)
						if px < want - 1e-6 then
							problem(
								`{where} {entry.name}'s box is {px} px tall, under the {entry.role} role's {want} px: the maximum does not bind`
							)
						end
					end
					if inset.reference and doneBox.h * safeH < doneMin - 1e-6 then
						problem(
							`{where} Done's own share is {doneBox.h * safeH} px tall: Kit's {doneMin} px minimum stretches it past its box`
						)
					end
				end
			end
			return column
		end

		local hud = ctx.playerGui and ctx.playerGui:FindFirstChild("Hud")
		local results = ctx.playerGui and ctx.playerGui:FindFirstChild("Results")
		if hud == nil or results == nil then
			problem("PlayerGui has no Hud or no Results ScreenGui")
			return
		end
		if Hud.screen() ~= hud or ResultsPanel.screen() ~= results then
			problem("Hud.screen() or ResultsPanel.screen() is not the ScreenGui in PlayerGui")
		end
		if hud.DisplayOrder ~= Theme.displayOrder.Hud or results.DisplayOrder ~= Theme.displayOrder.Results then
			problem(`DisplayOrder Hud {hud.DisplayOrder}, Results {results.DisplayOrder}: expected 0 and 5`)
		end

		-- 1. Structure: Faces, 44 px, Scale only, reserved names, new names. -----------------------------------------
		local function structure(screens: { [string]: any }, label: string): { [string]: any }
			local named: { [string]: any } = {}
			local reserved: { [string]: string } = {}
			for name, class in HUD_CLASSES do
				reserved[name] = class
			end
			for name, class in RESULTS_CLASSES do
				reserved[name] = class
			end
			local allowed: { [string]: boolean } = {}
			for name in reserved do
				allowed[name] = true
			end
			for _, name in OLD_NAMES do
				allowed[name] = true
			end
			for _, name in NEW_NAMES do
				allowed[name] = true
			end
			local strange: { [string]: boolean } = {}
			for screenName, gui in screens do
				local home = if screenName == "Hud" then HUD_CLASSES else RESULTS_CLASSES
				local counts: { [string]: number } = {}
				local buttons = 0
				for _, item in gui:GetDescendants() do
					local name: string = item.Name
					if reserved[name] ~= nil then
						counts[name] = (counts[name] or 0) + 1
						named[name] = item
						if home[name] == nil then
							problem(`{label}{screenName} holds {name}, which belongs to the other screen`)
						elseif not item:IsA(reserved[name]) or item.ClassName ~= reserved[name] then
							problem(`{label}{screenName}.{name} is a {item.ClassName}, expected {reserved[name]}`)
						end
					end
					if not allowed[name] and name ~= item.ClassName then
						strange[`{screenName}:{name}`] = true
					end
					if item:IsA("TextButton") then
						buttons += 1
						local constraint = item:FindFirstChildOfClass("UISizeConstraint")
						if constraint == nil or constraint.MinSize.X < 44 or constraint.MinSize.Y < 44 then
							problem(`{label}{screenName}.{name} has no UISizeConstraint of at least 44 x 44`)
						end
						if Kit.face(item) == nil then
							problem(`{label}{screenName}.{name} has no Face`)
						end
					end
					if name == "Pulse" then
						local parent = item.Parent
						if not item:IsA("UIStroke") or parent == nil or parent.Name ~= "Play" then
							problem(`{label}a Pulse that is not a UIStroke under Play: {item:GetFullName()}`)
						end
						counts.Pulse = (counts.Pulse or 0) + 1
					elseif name == "Selected" then
						local parent = item.Parent
						if not item:IsA("UIStroke") or parent == nil or string.sub(parent.Name, 1, 5) ~= "Tray_" then
							problem(`{label}a Selected that is not a UIStroke under a tray card: {item:GetFullName()}`)
						end
						counts.Selected = (counts.Selected or 0) + 1
					end
				end
				for name in home do
					if (counts[name] or 0) ~= 1 then
						problem(`{label}{screenName} has {counts[name] or 0} things named {name}, expected 1`)
					end
				end
				if screenName == "Hud" then
					if (counts.Pulse or 0) ~= 1 then
						problem(`{label}Hud has {counts.Pulse or 0} Pulse strokes, expected 1`)
					end
					if (counts.Selected or 0) ~= #HudModel.TRAY_KINDS then
						problem(
							`{label}Hud has {counts.Selected or 0} Selected strokes, expected {#HudModel.TRAY_KINDS}`
						)
					end
				end
				local sized = ctx.pixelSized(gui)
				if #sized > 0 then
					problem(`{label}{screenName} has pixel sizes: {table.concat(sized, ", ")}`)
				end
				named[`#buttons_{screenName}`] = buttons
			end
			local odd: { string } = {}
			for name in strange do
				table.insert(odd, name)
			end
			table.sort(odd)
			if #odd > 0 then
				problem(`{label}names outside spec 1.2 and 4.9: {table.concat(odd, ", ")}`)
			end
			return named
		end
		local named = structure({ Hud = hud, Results = results }, "")
		-- The lists the dry runs and ROUND-1 read.
		for _, name in TaskKit.CHUNK3.hud.names do
			if named[name] == nil then
				problem(`the HUD has nothing named {name} (CHUNK3 list)`)
			end
		end
		for _, screenName in { "Hud", "Results" } do
			for _, name in (TaskKit.ROUND1.hud :: any)[screenName] do
				if named[name] == nil then
					problem(`{screenName} has nothing named {name} (ROUND1 list)`)
				end
			end
		end
		local panel = results:FindFirstChild("Safe") and results.Safe:FindFirstChild("Panel")
		local order: { string } = {}
		for _, item in if panel then panel:GetChildren() else {} do
			if item:IsA("GuiObject") then
				table.insert(order, item.Name)
			end
		end
		if table.concat(order, ",") ~= "Dim,Skip,Medal,ResultPoints,TickRow,Home" then
			problem(`the results panel's children are {table.concat(order, ",")}, expected Dim,Skip,Medal,...`)
		end
		-- The backdrop dims the whole screen, past the safe area on every side, not a box inside it.
		local dimFrame = panel and panel:FindFirstChild("Dim")
		local dimRect = dimFrame and rectIn(dimFrame, WHOLE)
		if
			dimRect == nil
			or dimRect.x >= 0
			or dimRect.y >= 0
			or dimRect.x + dimRect.w <= 1
			or dimRect.y + dimRect.h <= 1
		then
			problem("the Dim backdrop does not reach past the safe area on every side")
		end
		-- Skip is an invisible tap layer: no frame drawn around the whole screen.
		local skipButton = panel and panel:FindFirstChild("Skip")
		local skipFace = skipButton and Kit.face(skipButton)
		local skipEdge = skipFace and skipFace:FindFirstChild("Edge")
		if skipEdge ~= nil and skipEdge:IsA("UIStroke") and skipEdge.Enabled then
			problem("Skip's Edge is drawn: a rounded frame around the whole results screen")
		end
		local trayMirror, trayCrystal = named.Tray_mirror, named.Tray_crystal
		for _, card in { trayMirror, trayCrystal } do
			local face = card and Kit.face(card)
			for _, part in { "Icon", "Fill", "Cross", "Price", "Count", "Bag" } do
				if face == nil or face:FindFirstChild(part) == nil then
					problem(`{card and card.Name or "a tray card"} has no {part} on its Face`)
				end
			end
			local selected = card and card:FindFirstChild("Selected")
			if selected ~= nil and (selected.Thickness ~= 3 or not sameColor(selected.Color, Theme.colors.accent)) then
				problem(`{card.Name}'s Selected stroke is not 3 px accent`)
			end
		end
		-- Each tick carries its letter, in a lane the "Pace" caption (which slides up the bar with the pace line) never
		-- enters, so the two never print over each other whatever the pace.
		local paceLabel = named.Score and named.Score:FindFirstChild("PaceLabel")
		local paceLane = paceLabel and rectIn(paceLabel, WHOLE)
		if paceLane == nil then
			problem("the score bar has no PaceLabel")
		end
		for _, medal in MEDALS do
			local tick = named[`Tick_{medal}`]
			local letter = tick and tick:FindFirstChild("TickLetter")
			if letter == nil or letter.Text ~= Theme.medalLetter[medal] then
				problem(`Tick_{medal} has no TickLetter reading {Theme.medalLetter[medal]}`)
			elseif paceLane ~= nil and sharesX(rectIn(letter, rectIn(tick, WHOLE)), paceLane) then
				problem(`Tick_{medal}'s letter shares a lane with the Pace caption`)
			end
		end
		local leftEntries = leftColumn(named)
		local go: any = nil
		for _, item in hud:GetDescendants() do
			if item.Name == "Go" then
				go = item
			end
		end
		if go == nil or not go:IsA("TextLabel") or go.Visible then
			problem("the HUD has no hidden TextLabel Go")
		end

		-- 2. Glow. -------------------------------------------------------------------------------------------------
		ctx.beat()
		local glow = named.Glow
		local shown = glow and glow:GetAttribute("Glow")
		if glow == nil or type(shown) ~= "number" or glow.Text ~= HudModel.glowText(shown) then
			problem(`Glow reads "{glow and glow.Text}" for Glow {tostring(shown)}`)
		end
		if glow ~= nil and glow.Parent and glow.Parent.Name ~= "GlowChip" then
			problem("Glow is not in its GlowChip")
		end

		-- 3. A refused tray tap. --------------------------------------------------------------------------------------
		if trayCrystal ~= nil then
			if trayCrystal:GetAttribute("Usable") ~= false then
				problem(`Tray_crystal is Usable={tostring(trayCrystal:GetAttribute("Usable"))} at boot`)
			end
			local since = os.clock()
			world.activate(trayCrystal)
			ctx.settle()
			local face = Kit.face(trayCrystal)
			local cross = face and face:FindFirstChild("Cross")
			if count(soundsSince(since), "refuse") ~= 1 then
				problem(`a tap on the unaffordable Tray_crystal logged {table.concat(soundsSince(since), ",")}`)
			end
			if cross == nil or not cross.Visible then
				problem("a refused Tray_crystal does not show its Cross")
			end
			if buildController.tool() ~= "mirror" then
				problem(`a refused Tray_crystal changed the tool to {tostring(buildController.tool())}`)
			end
			world.fireHeartbeat()
			task.wait(0.15)
			world.fireHeartbeat()
			task.wait(0.25)
			if face == nil or face.Rotation ~= 0 then
				problem(`the refused card's Face did not rest at Rotation 0: {face and face.Rotation}`)
			end
			task.wait(0.2)
			if cross ~= nil and cross.Visible then
				problem("the refusal Cross still shows after 0.6 s")
			end
		end

		-- 4. The yard earns: the crystal card fills and pops, and Play shows with its Pulse. -------------------------------
		ctx.tap(3, 3)
		local function fillOf(card: any): number
			local face = card and Kit.face(card)
			local fill = face and face:FindFirstChild("Fill")
			return if fill then fill.Size.Y.Scale else -1
		end
		local crystalBefore, mirrorBefore = fillOf(trayCrystal), fillOf(trayMirror)
		local earnSince = os.clock()
		for _ = 1, 8 do
			ctx.skip(5)
			ctx.beat()
		end
		local crystalAfter, mirrorAfter = fillOf(trayCrystal), fillOf(trayMirror)
		if not (crystalBefore >= 0 and crystalBefore < 1) or crystalAfter ~= 1 then
			problem(`Tray_crystal's Fill went from {crystalBefore} to {crystalAfter}, expected below 1, then 1`)
		end
		local crossings = 1 + (if mirrorBefore < 1 and mirrorAfter == 1 then 1 else 0)
		if count(soundsSince(earnSince), "uiSelect") ~= crossings then
			problem(
				`{crossings} cards reached full and uiSelect played {count(soundsSince(earnSince), "uiSelect")} times`
			)
		end
		-- A kind at its cap cannot be bought: its card shows no fill and never pops "ready", however much Glow there is.
		-- The client's cap for crystals is lowered to what is owned for one beat (Costs reads Balance.caps live), then
		-- put back; the fill returns without a pop.
		local session = sessionController.session()
		local caps = session and Balance.caps[session.data.yardSize]
		local crystalFill = trayCrystal and Kit.face(trayCrystal) and Kit.face(trayCrystal):FindFirstChild("Fill")
		local owned = trayCrystal and trayCrystal:GetAttribute("Owned")
		if caps == nil or crystalFill == nil or type(owned) ~= "number" then
			problem("cannot try a capped tray card: no caps, no crystal Fill or no Owned attribute")
		else
			local savedCap = caps.crystal
			local capSince = os.clock()
			caps.crystal = owned
			local ok, err = pcall(function()
				ctx.beat()
				if trayCrystal:GetAttribute("Cap") ~= owned then
					problem(`the lowered crystal cap did not reach the tray (Cap {trayCrystal:GetAttribute("Cap")})`)
				elseif crystalFill.Visible then
					problem(`Tray_crystal at its cap shows its Fill at {crystalFill.Size.Y.Scale}`)
				end
				if trayCrystal:GetAttribute("InBag") == 0 and trayCrystal:GetAttribute("Usable") ~= false then
					problem("Tray_crystal at its cap with an empty bag is still Usable")
				end
			end)
			caps.crystal = savedCap
			if not ok then
				problem(`the capped tray case threw: {tostring(err)}`)
			end
			ctx.beat()
			if not crystalFill.Visible or crystalFill.Size.Y.Scale ~= 1 then
				problem(`after the cap was put back Tray_crystal's Fill is not full: {crystalFill.Size.Y.Scale}`)
			end
			if count(soundsSince(capSince), "uiSelect") ~= 0 then
				problem(`the capped crystal card played uiSelect: {table.concat(soundsSince(capSince), ",")}`)
			end
		end
		local play = named.Play
		local pulse = play and play:FindFirstChild("Pulse")
		if play == nil or not visible(play) then
			problem(`Play does not show after 40 s idle (lifetime Glow {sessionController.lifetimeGlow()})`)
		end
		if pulse == nil or pulse.Enabled ~= true then
			problem("Play's Pulse is not enabled before the first round")
		elseif math.abs(pulse.Transparency - 0.1) > 1e-6 then
			problem(`Play's Pulse does not start from its rest transparency 0.1: {pulse.Transparency}`)
		end

		-- 5. A round. -------------------------------------------------------------------------------------------------
		local function startRound(): number
			local since = os.clock()
			world.activate(play)
			ctx.settle()
			ctx.beat()
			return since
		end
		local function placeAnswer(kinds: { string })
			local board = roundController.board()
			local answer = board and BoardAnswers.byId[board.id]
			if answer == nil then
				problem("no answer for the round's board")
				return
			end
			local pieces = Layout.decode(answer.layout) or {}
			local keys: { number } = {}
			for key in pieces do
				table.insert(keys, key)
			end
			table.sort(keys)
			for _, kind in kinds do
				for _, key in keys do
					local piece = pieces[key]
					if piece.kind ~= kind then
						continue
					end
					local x, y = BeamSim.xy(key)
					if kind == "crystal" and buildController.tool() ~= "crystal" then
						world.activate(trayCrystal)
						ctx.settle()
					end
					ctx.tap(x, y)
					local placed = sessionController.session()
					local now = placed and placed.pieces[key]
					if now ~= nil and kind == "mirror" and now.o ~= piece.o then
						ctx.tap(x, y)
					end
				end
			end
		end

		local roundSince = startRound()
		local timer, countdown = named.Timer, named.Countdown
		if roundController.mode() ~= "round" then
			problem(`Play did not start a round: mode {roundController.mode()}`)
			return
		end
		if timer == nil or timer.Text ~= "2:00" then
			problem(`the timer reads {timer and timer.Text} in the countdown, expected 2:00`)
		end
		if countdown == nil or countdown:GetAttribute("Count") ~= 3 or not visible(countdown) then
			problem(
				`the countdown shows {countdown and tostring(countdown:GetAttribute("Count"))}, expected 3, visible`
			)
		end
		if go == nil or go.Visible then
			problem("Go is missing or shows during the countdown")
		end
		if count(soundsSince(roundSince), "countBeep") < 1 then
			problem("the countdown played no countBeep")
		end
		local edge = timer and timer:FindFirstChild("Edge")
		if edge == nil or not sameColor(edge.Color, Theme.colors.arena) then
			problem("the timer chip has no arena Edge")
		end
		ctx.skip(3)
		ctx.beat()
		if countdown ~= nil and visible(countdown) then
			problem("the countdown still shows after 3 s")
		end
		if go == nil or not visible(go) then
			problem("Go does not show as the round goes live")
		end
		if count(soundsSince(roundSince), "go") ~= 1 then
			problem(`going live played go {count(soundsSince(roundSince), "go")} times`)
		end
		task.wait(0.5)
		if go ~= nil and go.Visible then
			problem("Go still shows 0.5 s after the round went live")
		end

		placeAnswer({ "crystal", "mirror" })
		beatFor(0.5)
		local score, scoreFill = named.Score, named.ScoreFill
		local points = score and score:GetAttribute("Points")
		if type(points) ~= "number" or points <= 0 then
			problem(`after the answer the score shows {tostring(points)} points`)
		elseif scoreFill ~= nil then
			local target = math.clamp(points / Balance.round.scaleMax, 0, 1)
			if math.abs(scoreFill.Size.Y.Scale - target) > EPS then
				problem(`ScoreFill is at {scoreFill.Size.Y.Scale} after 0.5 s of beats, its target {target}`)
			end
		end
		local ratePop = named.RatePop
		if ratePop == nil or string.sub(ratePop.Text, 1, 1) ~= "+" then
			problem(`RatePop shows "{ratePop and ratePop.Text}" after the points rose`)
		elseif leftEntries ~= nil then
			-- RatePop's round place, at rest (it rises RATE_POP_RISE from there while it fades): inside the left column,
			-- clear of the Timer, of everything the score bar can draw and of Points, Done and Pick up, in pixels on every
			-- screen and inset case. Under the stand-in it rests there until Kit.tween's guard assigns its goal, risen
			-- and see-through, so a see-through RatePop is put back down by the rise.
			local rest = rectIn(ratePop, WHOLE)
			if ratePop.TextTransparency > 1 - EPS then
				rest.y += RATE_POP_RISE
			end
			if rest.x < -EPS or rest.x + rest.w > HudLayout.LEFT_WIDTH + EPS or rest.y < -EPS then
				problem(`in a round RatePop rests at x {rest.x}, y {rest.y}, not inside the left column`)
			end
			local pop: ColumnEntry = { name = "RatePop", item = ratePop, boxes = { rest } }
			local met: { [string]: boolean } = {}
			for _, screen in SCREENS do
				for _, inset in INSETS do
					local safeW, safeH = safeSize(screen[1], screen[2], inset)
					local mine = pixelBoxes(pop, safeW, safeH)
					for _, entry in leftEntries do
						if not met[entry.name] and anyOverlap(mine, pixelBoxes(entry, safeW, safeH)) then
							met[entry.name] = true
							problem(
								`in a round RatePop rests at y {rest.y} to {rest.y + rest.h}, over {entry.name} (first at {screen[1]}x{screen[2]})`
							)
						end
					end
				end
			end
		end

		local view = roundController.view()
		if view ~= nil and timer ~= nil then
			local left = view.endsAt - workspace:GetServerTimeNow()
			ctx.skip(math.max(0, math.floor(left) - 12))
			ctx.beat()
			if not sameColor(timer.TextColor3, Theme.colors.ember) or timer:GetAttribute("Gold") ~= true then
				problem(
					`in the last 15 s the timer is {tostring(timer.TextColor3)}, Gold {tostring(
						timer:GetAttribute("Gold")
					)}; expected ember`
				)
			end
			-- The round's final pace: the pace line has stopped on the Silver line (Round.pace). No tick letter's box
			-- may meet the "Pace" caption's there.
			local paceLabel = score and score:FindFirstChild("PaceLabel")
			if paceLabel ~= nil then
				local paceRect = rectIn(paceLabel, WHOLE)
				for _, medal in MEDALS do
					local tick = named[`Tick_{medal}`]
					local letter = tick and tick:FindFirstChild("TickLetter")
					if letter ~= nil and overlaps(rectIn(letter, rectIn(tick, WHOLE)), paceRect) then
						problem(`at the round's final pace the Pace caption overlaps Tick_{medal}'s letter`)
					end
				end
				local silver = named.Tick_silver
				if silver ~= nil and math.abs(silver.Position.Y.Scale - paceLabel.Position.Y.Scale) > 1e-4 then
					note(
						`the final pace sits at {paceLabel.Position.Y.Scale}, the Silver line at {silver.Position.Y.Scale}`
					)
				end
			end
			local beatSince = os.clock()
			ctx.skip(4)
			ctx.beat()
			if count(soundsSince(beatSince), "tick") < 1 or timer:FindFirstChild("Pop") == nil then
				problem(`under 10 s the timer did not beat: {table.concat(soundsSince(beatSince), ",")}`)
			end
		end

		-- 6. Done: the results ceremony. --------------------------------------------------------------------------------
		local medal, resultPoints, home = named.Medal, named.ResultPoints, named.Home
		local doneSince = os.clock()
		world.activate(named.Done)
		ctx.settle()
		ctx.beat()
		local result = roundController.result()
		if result == nil then
			problem("Done brought no result")
			return
		end
		if
			medal == nil
			or not visible(medal)
			or medal:GetAttribute("Medal") ~= result.medal
			or resultPoints == nil
			or resultPoints:GetAttribute("Points") ~= result.points
		then
			problem(
				`after settle and a beat the results show {tostring(medal and medal:GetAttribute("Medal"))} {tostring(
					resultPoints and resultPoints:GetAttribute("Points")
				)}, visible={medal and visible(medal)}; the result is {result.medal} {result.points}`
			)
		end
		local finalText = tostring(math.floor(result.points + 0.5))
		-- Whether the text ever stood between 0 and the final points: the points count up rather than jump.
		local counted = false
		while os.clock() - doneSince < 2.7 do
			world.fireHeartbeat()
			task.wait(0.05)
			local shownPoints = resultPoints and tonumber(resultPoints.Text)
			if shownPoints ~= nil and shownPoints > 0 and shownPoints < result.points then
				counted = true
			end
		end
		if resultPoints ~= nil and resultPoints.Text ~= finalText then
			problem(`ResultPoints reads "{resultPoints.Text}" 2.7 s after Done, expected {finalText}`)
		end
		if result.points >= 2 and not counted then
			problem(`ResultPoints never showed a value between 0 and {finalText}: the points do not count up`)
		end
		local nameInk = if result.medal == "none" then Theme.colors.text else Theme.colors.ink
		if named.MedalName ~= nil and not sameColor(named.MedalName.TextColor3, nameInk) then
			problem(
				`MedalName on the {result.medal} plate is {tostring(named.MedalName.TextColor3)}, expected {nameInk}`
			)
		end
		local dim = panel and panel:FindFirstChild("Dim")
		if dim == nil or math.abs(dim.BackgroundTransparency - 0.35) > 1e-6 then
			problem(`the backdrop rests at {dim and dim.BackgroundTransparency}, expected 0.35`)
		end
		if medal ~= nil and (medal.BackgroundTransparency ~= 0 or named.MedalName.TextTransparency ~= 0) then
			problem("the medal plate did not come in")
		end
		local pop = medal and medal:FindFirstChild("Pop")
		if pop ~= nil and pop.Scale ~= 1 then
			problem(`the medal plate's punch did not rest at 1: {pop.Scale}`)
		end
		local row = panel and panel:FindFirstChild("TickRow")
		local lit = 0
		for _, icon in if row then row:GetChildren() else {} do
			local disc = icon:FindFirstChild("IconDisc")
			if disc ~= nil and disc.BackgroundTransparency == 0 then
				lit += 1
			end
		end
		local wantLit = 0
		for _, threshold in
			{
				{ "bronze", Balance.round.bronzeMin },
				{ "silver", Balance.round.silverMin },
				{ "gold", Balance.round.gold },
				{ "sun", Balance.round.sun },
			}
		do
			if result.points >= threshold[2] and RANK[threshold[1]] <= (RANK[result.medal] or 0) then
				wantLit += 1
			end
		end
		if lit ~= wantLit then
			problem(`the tick row lit {lit} medals for {result.points} points ({result.medal}), expected {wantLit}`)
		end
		local ceremonySounds = soundsSince(doneSince)
		for _, key in { "uiOpen", Sounds.medalKey(result.medal), "coins" } do
			if count(ceremonySounds, key) ~= 1 then
				problem(
					`the ceremony played {key} {count(ceremonySounds, key)} times: {table.concat(ceremonySounds, ",")}`
				)
			end
		end
		if visible(timer) or visible(named.Done) or visible(score) then
			problem("the round HUD still shows with the results")
		end
		local roundSounds = soundsSince(roundSince)
		for _, key in { "countBeep", "go", Sounds.medalKey(result.medal) } do
			if count(roundSounds, key) < 1 then
				problem(`Kit.soundLog holds no {key} for the round`)
			end
		end
		if count(roundSounds, "countBeep") ~= 3 then
			note(
				`the countdown beeped {count(roundSounds, "countBeep")} times (the dry run samples the countdown once)`
			)
		end

		-- 7. Home. ---------------------------------------------------------------------------------------------------------
		local homeSince = os.clock()
		world.activate(home)
		ctx.settle()
		ctx.beat()
		if roundController.mode() ~= "home" then
			problem(`after Home the mode is {roundController.mode()}`)
		end
		if visible(medal) or not visible(glow) or not visible(play) then
			problem("after Home the results panel shows, or Glow or Play is hidden")
		end
		if pulse ~= nil and pulse.Enabled then
			problem("Play still pulses after the first round")
		end
		local homeSounds = soundsSince(homeSince)
		if ratePop == nil or string.sub(ratePop.Text, 1, 1) ~= "+" or count(homeSounds, "coins") ~= 1 then
			problem(`no homecoming pop: RatePop "{ratePop and ratePop.Text}", sounds {table.concat(homeSounds, ",")}`)
		else
			note(`homecoming pop "{ratePop.Text}"`)
		end
		if count(homeSounds, "uiBack") ~= 1 then
			problem(`Home played {table.concat(homeSounds, ",")}, expected uiBack`)
		end

		-- 8. A second round: Skip during the count. -----------------------------------------------------------------------
		startRound()
		ctx.skip(3)
		ctx.beat()
		if roundController.mode() == "round" then
			placeAnswer({ "crystal" })
			local skip = panel and panel:FindFirstChild("Skip")
			world.activate(named.Done)
			-- Heartbeats until the count is under way: the second result is in (its Points attribute is set), its
			-- ceremony has shown "0", and the text has moved on to a value short of the final one. So Skip lands
			-- mid-count by construction, not by timing, and a result that does not count up fails here.
			local second: any = nil
			local sawZero = false
			local midText: string? = nil
			local deadline = os.clock() + 3
			while os.clock() < deadline do
				world.fireHeartbeat()
				task.wait(0.03)
				second = roundController.result()
				if second ~= nil and resultPoints ~= nil and resultPoints:GetAttribute("Points") == second.points then
					local text = resultPoints.Text
					local shownPoints = tonumber(text)
					if text == "0" then
						sawZero = true
					elseif sawZero and shownPoints ~= nil and shownPoints > 0 and shownPoints < second.points then
						midText = text
						break
					end
				end
			end
			if second == nil or skip == nil or resultPoints == nil then
				problem("the second round brought no result, or the panel has no Skip")
			elseif second.points < 2 then
				problem(`the second round scored {second.points}: too few to try Skip mid-count`)
			elseif midText == nil then
				problem(
					`the second round's points never counted up (saw "0": {sawZero}, now "{resultPoints.Text}"), so Skip could not land mid-count`
				)
			else
				local want = tostring(math.floor(second.points + 0.5))
				world.activate(skip)
				local after = resultPoints.Text
				if after ~= want then
					problem(`Skip at "{midText}" left ResultPoints at "{after}", expected {want} at once`)
				end
				ctx.settle()
				if medal ~= nil and medal.BackgroundTransparency ~= 0 then
					problem("after Skip the medal plate is not shown")
				end
				local secondInk = if second.medal == "none" then Theme.colors.text else Theme.colors.ink
				if named.MedalName ~= nil and not sameColor(named.MedalName.TextColor3, secondInk) then
					problem(`MedalName on the {second.medal} plate is {tostring(named.MedalName.TextColor3)}`)
				end
				note(`second round {second.points} ({second.medal}): Skip turned "{midText}" into "{after}"`)
			end
		else
			problem("Play did not start a second round")
		end

		-- 9. A server task builds both screens into a folder (ROUND-1 step 11). -------------------------------------------
		local taskVm = ctx.Standin.vm(world, "task")
		local client = ctx.dataModel:GetService("StarterPlayer").StarterPlayerScripts.Client
		local okHud, serverHud = pcall(taskVm.require, client.UI.Hud)
		local okResults, serverResults = pcall(taskVm.require, client.UI.ResultsPanel)
		if not okHud or not okResults then
			problem(
				`a server task could not require Hud or ResultsPanel: {tostring(serverHud)} {tostring(serverResults)}`
			)
		else
			local folder = ctx.roblox.Instance.new("Folder")
			folder.Name = "P3ServerUi"
			local okInit, err = pcall(function()
				serverHud.init(folder)
				serverResults.init(folder)
			end)
			if not okInit then
				problem(`Hud.init(folder) or ResultsPanel.init(folder) threw in a server task: {tostring(err)}`)
			else
				local serverHudGui, serverResultsGui = folder:FindFirstChild("Hud"), folder:FindFirstChild("Results")
				if serverHudGui == nil or serverResultsGui == nil then
					problem("a server task's init made no Hud or no Results in its folder")
				else
					structure({ Hud = serverHudGui, Results = serverResultsGui }, "server task: ")
				end
			end
			task.wait(0.2)
			folder:Destroy()
		end

		note(
			`{named["#buttons_Hud"]} HUD and {named["#buttons_Results"]} results buttons with Faces; round 1 {result.points} {result.medal}`
		)
	end,
}
