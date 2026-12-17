--!strict
-- Polish check p0_kit (build/polish/spec.md 7.1, P0), on a booted world: the frozen Theme and Kit of section 4.3 and
-- 4.4 exist, and Kit behaves under the stand-in, whose TweenService does nothing and whose Heartbeat fires only when
-- the check says so:
--   Kit.button makes the hit box, Lip, Face, Label, Press and a UISizeConstraint of 44, with the hit box see-through;
--   setDimmed sets the Dimmed attribute and dims the Face; Kit.tween reaches its goal through its guard, a newer
--   tween of the same property supersedes an older guard, and a newer tween of another property does not (the
--   generation is per instance and property, as TweenService cancels per property); the guards and the flash land
--   even when a garbage collection runs between a second call on an instance and its guard; Kit.animate calls done
--   exactly once, and cancel prevents it; countTo ends on format(to); Kit.pop and Kit.wobble rest at 1 and 0;
--   Kit.loop's stop sets the rest values; Kit.overlay has ScreenInsets None and no Safe frame; every Kit.icon kind is
--   Scale only, and next, music and sound build with no props and lay IconSlash over themselves with props.off (pass 2,
--   build/pass2/spec.md 4.2); playSound with no player only logs, and with a registered player it calls it with the
--   pitch; a button tap logs its sound; a server-side
--   Kit.screen(name, nil, folder) with buttons works (the ROUND-1 step 11 situation: a task vm, no local player); the
--   HUD built with this Kit still has a Face on every button; and (12.2 R6) a hero label's UITextSizeConstraint follows
--   the viewport from 750 px high to 400 and back (120 / 72, 64 / 38, 120 / 72) with MaxTextSize >= MinTextSize after
--   every single write, watched through a proxy constraint and a Camera ViewportSize signal this step adds and removes.

local task = require("@lune/task")

local THEME_COLORS = {
	"background",
	"panel",
	"panelAlt",
	"stroke",
	"text",
	"textDim",
	"accent",
	"accentText",
	"good",
	"warn",
	"bad",
	"premium",
	"textSoft",
	"ink",
	"panelTop",
	"panelBottom",
	"panelEdge",
	"primary",
	"primaryDeep",
	"arena",
	"ember",
	"brass",
	"sun",
	"sunCore",
	"ghost",
}

local KIT_FUNCTIONS = {
	"new",
	"screen",
	"safeArea",
	"panel",
	"label",
	"button",
	"setDimmed",
	"progressBar",
	"tween",
	"modal",
	"overlay",
	"face",
	"setText",
	"flash",
	"icon",
	"stroke",
	"gradient",
	"pop",
	"wobble",
	"loop",
	"animate",
	"countTo",
	"connect",
	"propertyChanged",
	"viewportHeight",
	"reducedMotion",
	"playSound",
	"setSoundPlayer",
	"soundLog",
}

local ICON_KINDS = { "glow", "mirror", "crystal", "upgrade", "pickup", "medal", "timer", "next", "music", "sound" }

local EPS = 1e-6

return {
	name = "p0_kit",
	run = function(ctx: any)
		local roblox = ctx.roblox
		local problem = ctx.problem
		local world = ctx.world
		local Kit = ctx.clientModule("UI.Kit")
		local Theme = ctx.clientModule("UI.Theme")
		local TextRoles = ctx.sharedModule("Logic.TextRoles")
		local Sounds = ctx.sharedModule("Config.Sounds")
		local Palette = ctx.sharedModule("Config.Palette")

		local function near(a: any, b: number): boolean
			return type(a) == "number" and math.abs(a - b) < EPS
		end
		local function child(parent: any, name: string, className: string?): any
			local found = if parent ~= nil then parent:FindFirstChild(name) else nil
			if found ~= nil and className ~= nil and not found:IsA(className) then
				return nil
			end
			return found
		end

		-- 1. The frozen names of 4.3 and 4.4. ---------------------------------------------------------------------
		for _, name in KIT_FUNCTIONS do
			if type(Kit[name]) ~= "function" then
				problem(`Kit.{name} is not a function`)
			end
		end
		if Kit.SAFE_NAME ~= "Safe" then
			problem(`Kit.SAFE_NAME is {tostring(Kit.SAFE_NAME)}`)
		end
		if pcall(Kit.modal, { name = "M", title = "M" }) then
			problem("Kit.modal no longer throws")
		end
		local okRgb, trimColor = pcall(Theme.rgb, Palette.trim)
		if not okRgb or typeof(trimColor) ~= "Color3" then
			problem("Theme.rgb does not turn a Palette colour into a Color3")
		end
		for _, name in THEME_COLORS do
			if typeof(Theme.colors[name]) ~= "Color3" then
				problem(`Theme.colors.{name} is not a Color3`)
			end
		end
		if Theme.colors.textDim ~= Theme.rgb(Palette.textSoft) then
			problem("Theme.colors.textDim is not textSoft")
		end
		if Theme.colors.primary ~= Theme.rgb(Palette.trim) or Theme.colors.sun ~= Theme.rgb(Palette.sunseed) then
			problem("Theme.colors.primary is not trim, or sun is not sunseed")
		end
		if Theme.colors.sunCore ~= Theme.rgb(Palette.beamFocused) then
			problem("Theme.colors.sunCore is not beamFocused")
		end
		for _, name in { "display", "body", "bodyBold" } do
			if typeof(Theme.fonts[name]) ~= "Font" then
				problem(`Theme.fonts.{name} is not a Font`)
			end
		end
		if Theme.font ~= Theme.fonts.body or Theme.fontBold ~= Theme.fonts.bodyBold then
			problem("Theme.font and Theme.fontBold are not the body fonts")
		end
		for role, spec in TextRoles.ROLES do
			local want = if spec.font == "display"
				then Theme.fonts.display
				elseif spec.font == "bodyBold" then Theme.fonts.bodyBold
				else Theme.fonts.body
			if Theme.roleFont[role] ~= want then
				problem(`Theme.roleFont.{role} is not the {spec.font} font`)
			end
		end
		local letters = Theme.medalLetter or {}
		if
			letters.none ~= "-"
			or letters.bronze ~= "B"
			or letters.silver ~= "S"
			or letters.gold ~= "G"
			or letters.sun ~= "SUN"
		then
			problem("Theme.medalLetter is not none -, bronze B, silver S, gold G, sun SUN")
		end
		local stroke = Theme.stroke or {}
		if stroke.panel ~= 2 or stroke.button ~= 2 or stroke.selected ~= 3 or stroke.pulse ~= 3 then
			problem("Theme.stroke is not panel 2, button 2, selected 3, pulse 3")
		end
		if Theme.panelTransparency ~= 0.08 or Theme.edgeTransparency ~= 0.35 or Theme.lipDepth ~= 0.08 then
			problem("Theme.panelTransparency, edgeTransparency or lipDepth is off")
		end
		local gradient = Theme.gradient or {}
		for _, style in { "panel", "primary", "secondary", "danger" } do
			local g = gradient[style]
			if g == nil or typeof(g.top) ~= "Color3" or typeof(g.bottom) ~= "Color3" then
				problem(`Theme.gradient.{style} is not a table of top and bottom Color3s`)
			end
		end
		if
			gradient.primary
			and (gradient.primary.top ~= Theme.colors.primary or gradient.primary.bottom ~= Theme.colors.primaryDeep)
		then
			problem("Theme.gradient.primary is not trim to primaryDeep")
		end
		if gradient.danger and gradient.danger.bottom ~= Theme.rgb(Palette.mix(Palette.bad, Palette.ink, 0.4)) then
			problem("Theme.gradient.danger's bottom is not mix(bad, ink, 0.4)")
		end
		local motion = Theme.motion or {}
		local wantMotion: { [string]: number } = {
			pressScale = 0.92,
			pressIn = 0.06,
			pressOut = 0.14,
			popScale = 1.15,
			popTime = 0.18,
			wobbleDeg = 6,
			wobbleTime = 0.3,
			fadeIn = 0.18,
			fadeOut = 0.35,
			springRate = 12,
			restGuard = 0.05,
		}
		for key, value in wantMotion do
			if motion[key] ~= value then
				problem(`Theme.motion.{key} is {tostring(motion[key])}, expected {value}`)
			end
		end
		local order = Theme.displayOrder or {}
		if order.Hud ~= 0 or order.Results ~= 5 or order.Touch ~= 20 or order.Fx ~= 30 or order.Fade ~= 90 then
			problem("Theme.displayOrder is not Hud 0, Results 5, Touch 20, Fx 30, Fade 90")
		end

		-- A scratch screen in the client's PlayerGui for everything below.
		local screen = Kit.screen("PolishKit", 50)
		local safe = Kit.safeArea(screen)
		if screen.Parent ~= ctx.playerGui then
			problem("Kit.screen without a parent did not go to the local player's PlayerGui")
		end

		-- 2. Kit.button. -------------------------------------------------------------------------------------------
		local activations = 0
		local button = Kit.button({
			name = "PolishButton",
			text = "Round",
			size = roblox.UDim2.fromScale(0.2, 0.1),
			parent = safe,
			style = "primary",
			onActivated = function()
				activations += 1
			end,
		})
		if not button:IsA("TextButton") then
			problem("Kit.button did not return a TextButton")
		end
		if
			button.BackgroundTransparency ~= 1
			or button.Text ~= ""
			or button.TextTransparency ~= 1
			or button.AutoButtonColor ~= false
		then
			problem(
				`the hit box is not see-through: BackgroundTransparency {button.BackgroundTransparency}, Text "{button.Text}", TextTransparency {button.TextTransparency}, AutoButtonColor {tostring(
					button.AutoButtonColor
				)}`
			)
		end
		local constraint = button:FindFirstChildOfClass("UISizeConstraint")
		if constraint == nil or constraint.MinSize.X < 44 or constraint.MinSize.Y < 44 then
			problem("the hit box has no UISizeConstraint of at least 44 x 44")
		end
		local lip = child(button, "Lip", "Frame")
		if lip == nil then
			problem("a primary button has no Lip")
		else
			if
				not near(lip.Position.Y.Scale, 0.5 + Theme.lipDepth)
				or not near(lip.Position.X.Scale, 0.5)
				or lip.Size ~= roblox.UDim2.fromScale(1, 1)
				or lip.AnchorPoint ~= roblox.Vector2.new(0.5, 0.5)
			then
				problem("the Lip is not at (0.5, 0.5 + lipDepth), size (1, 1), anchor (0.5, 0.5)")
			end
			local wantLip = Theme.colors.primaryDeep:Lerp(Theme.colors.ink, 0.45)
			local got = lip.BackgroundColor3
			if math.abs(got.R - wantLip.R) + math.abs(got.G - wantLip.G) + math.abs(got.B - wantLip.B) > 0.01 then
				problem("the Lip's colour is not mix(primaryDeep, ink, 0.45)")
			end
			if lip:FindFirstChildOfClass("UICorner") == nil then
				problem("the Lip has no UICorner")
			end
		end
		local face = child(button, "Face", "Frame")
		if face == nil then
			problem("the button has no Face")
		else
			if Kit.face(button) ~= face then
				problem("Kit.face does not return the Face")
			end
			if
				face.Position ~= roblox.UDim2.fromScale(0.5, 0.5)
				or face.Size ~= roblox.UDim2.fromScale(1, 1)
				or face.AnchorPoint ~= roblox.Vector2.new(0.5, 0.5)
			then
				problem("the Face is not at (0.5, 0.5), size (1, 1), anchor (0.5, 0.5)")
			end
			if face:FindFirstChildOfClass("UICorner") == nil then
				problem("the Face has no UICorner")
			end
			local shade = child(face, "Shade", "UIGradient")
			if shade == nil or shade.Rotation ~= 90 then
				problem("the Face has no UIGradient Shade at Rotation 90")
			end
			local edge = child(face, "Edge", "UIStroke")
			if edge == nil or edge.Thickness ~= 2 or edge.ApplyStrokeMode ~= roblox.Enum.ApplyStrokeMode.Border then
				problem("the Face has no 2 px Border UIStroke Edge")
			end
			local press = child(face, "Press", "UIScale")
			if press == nil or press.Scale ~= 1 then
				problem("the Face has no UIScale Press resting at 1")
			end
			local label = child(face, "Label", "TextLabel")
			if label == nil or label.Text ~= "Round" then
				problem("the Face has no Label reading Round")
			else
				local limit = label:FindFirstChildOfClass("UITextSizeConstraint")
				local want = TextRoles.size("label", Kit.viewportHeight())
				if
					limit == nil
					or limit.MaxTextSize ~= want
					or limit.MinTextSize ~= TextRoles.minSize("label", 375)
				then
					problem(`the Label's UITextSizeConstraint is not the label role's ({want})`)
				end
				if label.FontFace ~= Theme.roleFont.label then
					problem("the Label's font is not the label role's (bodyBold)")
				end
				if label.TextColor3 ~= Theme.colors.ink then
					problem("a primary button's Label is not ink")
				end
				Kit.setText(button, "Go")
				if label.Text ~= "Go" or button.Text ~= "" then
					problem("Kit.setText did not write the Label (and only the Label)")
				end
			end
		end
		if Kit.viewportHeight() ~= 375 then
			problem(`Kit.viewportHeight() is {Kit.viewportHeight()} on the stand-in's 667 x 375 camera`)
		end
		if Kit.reducedMotion() ~= false then
			problem("Kit.reducedMotion() is not false on the stand-in")
		end
		if Kit.connect(button, "InputBegan", function() end) ~= nil then
			problem("Kit.connect returned a connection for InputBegan, which the stand-in does not have")
		end
		if Kit.propertyChanged(button, "Size", function() end) ~= nil then
			problem("Kit.propertyChanged returned a connection, but the stand-in has no GetPropertyChangedSignal")
		end
		if Kit.connect(button, "Activated", function() end) == nil then
			problem("Kit.connect returned nil for Activated, which the stand-in has")
		end

		local ghost = Kit.button({ name = "PolishGhost", text = "", parent = safe, style = "ghost", sound = false })
		if child(ghost, "Lip") ~= nil then
			problem("a ghost button has a Lip")
		end
		local ghostFace = child(ghost, "Face", "Frame")
		if ghostFace == nil or ghostFace.BackgroundTransparency ~= 1 then
			problem("a ghost button's Face is not see-through")
		end
		local tinted = Kit.button({
			name = "PolishTinted",
			text = "Tint",
			parent = safe,
			color = Theme.colors.good,
			textColor = Theme.colors.text,
			icon = "upgrade",
			sound = "uiBack",
		})
		local tintedFace = child(tinted, "Face", "Frame")
		if child(tintedFace, "Icon", "Frame") == nil then
			problem("a button with an icon has no Icon on its Face")
		end
		local tintedLabel = child(tintedFace, "Label", "TextLabel")
		if tintedLabel == nil or tintedLabel.TextColor3 ~= Theme.colors.text then
			problem("the textColor prop did not colour the Label")
		end
		local roleButton = Kit.button({ name = "PolishRole", text = "9", parent = safe, role = "hero" })
		local roleLabel = child(child(roleButton, "Face"), "Label", "TextLabel")
		local roleLimit = roleLabel and roleLabel:FindFirstChildOfClass("UITextSizeConstraint")
		if roleLimit == nil or roleLimit.MaxTextSize ~= TextRoles.size("hero", 375) then
			problem("a button with role hero does not take the hero size")
		end

		-- Taps play their sounds, then call onActivated.
		Kit.setSoundPlayer(nil)
		local logBefore = #Kit.soundLog()
		world.activate(button)
		world.activate(ghost)
		world.activate(tinted)
		ctx.settle()
		if activations ~= 1 then
			problem(`onActivated ran {activations} times for one tap`)
		end
		local log = Kit.soundLog()
		local tail: { string } = {}
		for index = logBefore + 1, #log do
			table.insert(tail, log[index].key)
		end
		if table.concat(tail, ",") ~= "uiButton,uiBack" then
			problem(`three taps (default, sound false, sound uiBack) logged {table.concat(tail, ",")}`)
		end

		-- 3. setDimmed. -------------------------------------------------------------------------------------------
		Kit.setDimmed(button, true)
		local label = child(face, "Label", "TextLabel")
		if button:GetAttribute("Dimmed") ~= true then
			problem("setDimmed(true) did not set the Dimmed attribute")
		end
		if face ~= nil and not near(face.BackgroundTransparency, Theme.dimBackground) then
			problem(`a dimmed Face's BackgroundTransparency is {face.BackgroundTransparency}`)
		end
		if label ~= nil and not near(label.TextTransparency, Theme.dimText) then
			problem(`a dimmed Label's TextTransparency is {label.TextTransparency}`)
		end
		if button.BackgroundTransparency ~= 1 then
			problem("setDimmed made the hit box visible")
		end
		Kit.setDimmed(tinted, true)
		local tintedIcon = child(tintedFace, "Icon")
		for _, item in if tintedIcon then tintedIcon:GetDescendants() else {} do
			if item:IsA("Frame") and item.BackgroundTransparency < 1 and not near(item.BackgroundTransparency, 0.5) then
				problem(`a dimmed icon part {item.Name} is at {item.BackgroundTransparency}`)
			end
		end
		Kit.setDimmed(button, false)
		Kit.setDimmed(tinted, false)
		if button:GetAttribute("Dimmed") ~= false or (face ~= nil and face.BackgroundTransparency ~= 0) then
			problem("setDimmed(false) did not bring the Face back")
		end
		if label ~= nil and label.TextTransparency ~= 0 then
			problem("setDimmed(false) did not bring the Label back")
		end

		-- 4. Kit.tween's guard. -------------------------------------------------------------------------------------
		local frame = Kit.panel({ name = "PolishTween", size = roblox.UDim2.fromScale(0.1, 0.1), parent = safe })
		if child(frame, "Shade", "UIGradient") == nil or child(frame, "Edge", "UIStroke") == nil then
			problem("a default Kit.panel is not a glass chip (Shade and Edge)")
		end
		if not near(frame.BackgroundTransparency, Theme.panelTransparency) then
			problem("a default Kit.panel's BackgroundTransparency is not Theme.panelTransparency")
		end
		local container = Kit.panel({ name = "PolishContainer", parent = safe, transparency = 1, rounded = false })
		if child(container, "Edge") ~= nil or child(container, "Shade") ~= nil then
			problem("an invisible Kit.panel (transparency 1) got a gradient or a stroke")
		end
		frame.BackgroundTransparency = 0
		local tween = Kit.tween(frame, 0.1, { BackgroundTransparency = 0.5 })
		if tween == nil then
			problem("Kit.tween returned nothing")
		end
		if frame.BackgroundTransparency ~= 0 then
			problem("the stand-in tween moved the value at once (it should do nothing)")
		end
		task.wait(0.3)
		if not near(frame.BackgroundTransparency, 0.5) then
			problem(`Kit.tween's guard did not reach the goal: {frame.BackgroundTransparency}`)
		end
		-- A newer tween supersedes an older guard.
		frame.Rotation = 0
		Kit.tween(frame, 0.05, { Rotation = 10 })
		Kit.tween(frame, 0.3, { Rotation = 20 })
		task.wait(0.2)
		if frame.Rotation ~= 0 then
			problem(`an older Kit.tween guard fired after a newer tween started: Rotation {frame.Rotation}`)
		end
		task.wait(0.3)
		if frame.Rotation ~= 20 then
			problem(`the newer Kit.tween did not reach its goal: Rotation {frame.Rotation}`)
		end
		frame.Rotation = 0
		-- The same holds when the instance is found again (Lune hands out a new userdata on every read).
		Kit.tween(frame, 0.05, { BackgroundTransparency = 0.2 })
		Kit.tween(safe:FindFirstChild("PolishTween"), 0.3, { BackgroundTransparency = 0.9 })
		task.wait(0.2)
		if not near(frame.BackgroundTransparency, 0.5) then
			problem(`a guard fired after a newer tween on the same frame found again: {frame.BackgroundTransparency}`)
		end
		task.wait(0.3)
		if not near(frame.BackgroundTransparency, 0.9) then
			problem(`the newer tween on the frame found again did not land: {frame.BackgroundTransparency}`)
		end
		-- A newer tween of another property leaves the older guard's property alone, as TweenService does.
		frame.BackgroundTransparency = 0
		frame.Rotation = 0
		Kit.tween(frame, 0.05, { BackgroundTransparency = 0.4 })
		Kit.tween(frame, 0.05, { Rotation = 12 })
		task.wait(0.25)
		if not near(frame.BackgroundTransparency, 0.4) or frame.Rotation ~= 12 then
			problem(
				`two tweens of different properties did not both land: BackgroundTransparency {frame.BackgroundTransparency} (goal 0.4), Rotation {frame.Rotation} (goal 12)`
			)
		end
		-- A guard that a newer tween has partly superseded assigns only the properties still its own.
		Kit.tween(frame, 0.05, { BackgroundTransparency = 0.3, Rotation = 5 })
		Kit.tween(frame, 0.3, { Rotation = 7 })
		task.wait(0.2)
		if not near(frame.BackgroundTransparency, 0.3) or frame.Rotation ~= 12 then
			problem(
				`a partly superseded guard: BackgroundTransparency {frame.BackgroundTransparency} (goal 0.3), Rotation {frame.Rotation} (expected 12, untouched)`
			)
		end
		task.wait(0.3)
		if frame.Rotation ~= 7 then
			problem(`the newer tween of Rotation did not land: Rotation {frame.Rotation}`)
		end
		frame.Rotation = 0

		-- 5. Kit.loop. -------------------------------------------------------------------------------------------
		local handle = Kit.loop(frame, 0.4, { BackgroundTransparency = 0.75 }, { BackgroundTransparency = 0.1 }, 0.2)
		if not near(frame.BackgroundTransparency, 0.1) then
			problem("Kit.loop did not start from its rest values")
		end
		frame.BackgroundTransparency = 0.6
		handle:stop()
		if not near(frame.BackgroundTransparency, 0.1) then
			problem("Kit.loop's stop() did not set the rest values")
		end
		handle:stop()

		-- 6. Kit.animate. -------------------------------------------------------------------------------------------
		local steps: { number } = {}
		local doneCount = 0
		Kit.animate(0.15, function(alpha: number)
			table.insert(steps, alpha)
		end, function()
			doneCount += 1
		end)
		for _ = 1, 3 do
			world.fireHeartbeat()
			task.wait(0.03)
		end
		task.wait(0.25)
		for _ = 1, 3 do
			world.fireHeartbeat()
			task.wait(0.02)
		end
		task.wait(0.1)
		if doneCount ~= 1 then
			problem(`Kit.animate called done {doneCount} times, expected 1`)
		end
		if steps[#steps] ~= 1 then
			problem(`Kit.animate's last step was {tostring(steps[#steps])}, expected 1`)
		end
		local ones = 0
		for _, alpha in steps do
			if alpha == 1 then
				ones += 1
			end
		end
		if ones ~= 1 then
			problem(`Kit.animate called step(1) {ones} times`)
		end
		local cancelledDone = 0
		local cancel = Kit.animate(0.1, function() end, function()
			cancelledDone += 1
		end)
		cancel()
		world.fireHeartbeat()
		task.wait(0.25)
		world.fireHeartbeat()
		if cancelledDone ~= 0 then
			problem("a cancelled Kit.animate still called done")
		end
		-- Without any Heartbeat at all, the guard alone finishes it.
		local guardDone = 0
		Kit.animate(0.05, function() end, function()
			guardDone += 1
		end)
		task.wait(0.2)
		if guardDone ~= 1 then
			problem(`with no Heartbeat, Kit.animate's guard called done {guardDone} times`)
		end

		-- 7. countTo. --------------------------------------------------------------------------------------------
		local counter = Kit.label({ name = "PolishCount", text = "", parent = safe, role = "hero" })
		local counterLimit = counter:FindFirstChildOfClass("UITextSizeConstraint")
		if counterLimit == nil or counterLimit.MaxTextSize ~= 60 or counterLimit.MinTextSize ~= 36 then
			problem("Kit.label with role hero is not limited to 36..60 at 375 px")
		end
		if counter.FontFace ~= Theme.fonts.display then
			problem("Kit.label with role hero is not in the display font")
		end
		local function format(value: number): string
			return `{math.floor(value + 0.5)} pts`
		end
		Kit.countTo(counter, 0, 1000, 0.15, format)
		world.fireHeartbeat()
		task.wait(0.3)
		if counter.Text ~= format(1000) then
			problem(`countTo ended on "{counter.Text}", expected "{format(1000)}"`)
		end

		-- 8. pop and wobble. -----------------------------------------------------------------------------------------
		Kit.pop(frame)
		local pop = child(frame, "Pop", "UIScale")
		if pop == nil or not near(pop.Scale, Theme.motion.popScale) then
			problem("Kit.pop did not set a UIScale Pop to popScale")
		end
		Kit.wobble(frame)
		world.fireHeartbeat()
		task.wait(0.5)
		world.fireHeartbeat()
		if pop ~= nil and pop.Scale ~= 1 then
			problem(`Kit.pop did not rest at 1: {pop.Scale}`)
		end
		if frame.Rotation ~= 0 then
			problem(`Kit.wobble did not rest at Rotation 0: {frame.Rotation}`)
		end
		local pops = 0
		for _, item in frame:GetChildren() do
			if item:IsA("UIScale") then
				pops += 1
			end
		end
		Kit.pop(frame, 1.3, 0.05)
		task.wait(0.2)
		local popsAfter = 0
		for _, item in frame:GetChildren() do
			if item:IsA("UIScale") then
				popsAfter += 1
			end
		end
		if pops ~= 1 or popsAfter ~= 1 then
			problem(`Kit.pop made {popsAfter} UIScales after two pops, expected 1`)
		end

		-- 9. flash, right after a release (the refused-tap case): both the release and the flash land. -------------------
		if face ~= nil then
			local centre = roblox.UDim2.fromScale(0.5, 0.5)
			face.Position = roblox.UDim2.fromScale(0.5, 0.5 + Theme.lipDepth * 0.6)
			Kit.tween(face, Theme.motion.pressOut, { Position = centre })
			Kit.flash(button, Theme.colors.bad)
			if face.BackgroundColor3 ~= Theme.colors.bad then
				problem("Kit.flash did not turn the Face to the flash colour")
			end
			task.wait(0.5)
			if face.BackgroundColor3 ~= Theme.white then
				problem("Kit.flash did not bring the Face back to its rest colour")
			end
			if face.Position ~= centre then
				problem(`a release tween followed by Kit.flash left the Face at {face.Position.Y.Scale}, not 0.5`)
			end
		end

		-- 9b. The guards survive a garbage collection between a second call and its guard. Lune hands out a new
		-- userdata on every read, so Kit's entry for an instance may be keyed by an older userdata than the one the
		-- newest guard holds; that older one dying must not take the entry with it while the instance lives.
		local function collectTwice(): boolean
			-- Two full cycles, each seen through a weak canary: the first may have marked the dropped userdata already.
			for _ = 1, 2 do
				local canary: { [any]: boolean } = setmetatable({}, { __mode = "k" }) :: any
				canary[{}] = true
				local rounds = 0
				while next(canary) ~= nil do
					rounds += 1
					if rounds > 20000 then
						return false
					end
					local junk = table.create(256)
					for i = 1, 256 do
						junk[i] = { i }
					end
				end
			end
			return true
		end
		-- Kit.tween, with the two userdatas held by the check so that the order is certain.
		local gcFrame = Kit.panel({ name = "PolishGc", size = roblox.UDim2.fromScale(0.1, 0.1), parent = safe })
		gcFrame.Rotation = 0
		local older: any = safe:FindFirstChild("PolishGc")
		Kit.tween(older, 0.05, { Rotation = 3 })
		task.wait(0.15)
		local newer: any = safe:FindFirstChild("PolishGc")
		Kit.tween(newer, 0.2, { Rotation = 9 })
		older = nil
		newer = nil
		if not collectTwice() then
			problem("could not force two garbage collections for the Kit.tween guard test")
		end
		task.wait(0.35)
		if gcFrame.Rotation ~= 9 then
			problem(`after a garbage collection, a second Kit.tween's guard did not land: Rotation {gcFrame.Rotation}`)
		end
		-- Kit.pop and Kit.flash, twice on the same target, which find the Pop and the Face anew on every call.
		local gcButton = Kit.button({
			name = "PolishGcButton",
			text = "Again",
			size = roblox.UDim2.fromScale(0.2, 0.1),
			parent = safe,
			sound = false,
		})
		Kit.pop(gcButton, 1.3, 0.05)
		Kit.flash(gcButton, Theme.colors.bad, 0.05)
		task.wait(0.15)
		Kit.pop(gcButton, 1.3, 0.2)
		Kit.flash(gcButton, Theme.colors.bad, 0.2)
		if not collectTwice() then
			problem("could not force two garbage collections for the Kit.pop and Kit.flash test")
		end
		task.wait(0.35)
		local gcPop = child(gcButton, "Pop", "UIScale")
		if gcPop == nil or gcPop.Scale ~= 1 then
			problem(
				`after a garbage collection, a second Kit.pop did not rest at 1: {if gcPop ~= nil
					then gcPop.Scale
					else "no Pop"}`
			)
		end
		local gcFace = Kit.face(gcButton)
		if gcFace == nil or gcFace.BackgroundColor3 ~= Theme.white then
			problem("after a garbage collection, a second Kit.flash did not bring the Face back to white")
		end

		-- 10. overlay. -----------------------------------------------------------------------------------------------
		local overlay = Kit.overlay("PolishOverlay", Theme.displayOrder.Fx)
		if overlay.Parent ~= ctx.playerGui then
			problem("Kit.overlay without a parent did not go to the local player's PlayerGui")
		end
		if overlay.ScreenInsets ~= roblox.Enum.ScreenInsets.None or overlay.IgnoreGuiInset ~= true then
			problem("Kit.overlay is not ScreenInsets None with IgnoreGuiInset")
		end
		if overlay.ResetOnSpawn ~= false or overlay.DisplayOrder ~= 30 then
			problem("Kit.overlay is not ResetOnSpawn false at its DisplayOrder")
		end
		if overlay:FindFirstChild("Safe") ~= nil then
			problem("Kit.overlay has a Safe frame")
		end

		-- 11. icons. -----------------------------------------------------------------------------------------------------
		for _, kind in ICON_KINDS do
			local icon = Kit.icon(kind, {
				name = `PolishIcon_{kind}`,
				size = roblox.UDim2.fromScale(0.1, 0.1),
				parent = safe,
				letter = "G",
				color = if kind == "medal" then Theme.medal.gold else nil,
			})
			local sized = ctx.pixelSized(icon)
			if #sized > 0 then
				problem(`Kit.icon("{kind}") has pixel sizes: {table.concat(sized, ", ")}`)
			end
			local aspect = icon:FindFirstChildOfClass("UIAspectRatioConstraint")
			if aspect == nil or aspect.AspectRatio ~= 1 then
				problem(`Kit.icon("{kind}") has no UIAspectRatioConstraint 1`)
			end
			if #icon:GetChildren() < 2 then
				problem(`Kit.icon("{kind}") is empty`)
			end
			if kind == "medal" then
				local letter = child(icon, "Letter", "TextLabel")
				if letter == nil or letter.Text ~= "G" or letter.FontFace ~= Theme.fonts.display then
					problem('Kit.icon("medal") has no Letter in the display font')
				end
			end
		end
		-- Pass 2's call forms (build/pass2/spec.md 4.2, 3.6): props may be left out, and props.off adds IconSlash.
		for _, kind in { "next", "music", "sound" } do
			local okBare, bare = pcall(Kit.icon, kind)
			if not okBare then
				problem(`Kit.icon("{kind}") with no props threw: {tostring(bare)}`)
			else
				bare:Destroy()
			end
			local off = Kit.icon(kind, { off = true })
			if child(off, "IconSlash", "Frame") == nil then
				problem('Kit.icon("' .. kind .. '", { off = true }) has no IconSlash')
			end
			off:Destroy()
		end
		local everything = ctx.pixelSized(screen)
		if #everything > 0 then
			problem(`the scratch screen has pixel sizes: {table.concat(everything, ", ")}`)
		end

		-- 12. playSound and the log. --------------------------------------------------------------------------------
		Kit.setSoundPlayer(nil)
		local before = #Kit.soundLog()
		Kit.playSound("lit", { pitch = Sounds.chainPitch(2) })
		local afterLog = Kit.soundLog()
		local last = afterLog[#afterLog]
		if #afterLog ~= math.min(before + 1, 64) or last == nil or last.key ~= "lit" or not near(last.pitch, 1.06) then
			problem("Kit.playSound with no player did not log { key = lit, pitch = 1.06 }")
		end
		if last ~= nil and type(last.at) ~= "number" then
			problem("a soundLog entry has no time")
		end
		local heard: { { any } } = {}
		Kit.setSoundPlayer(function(key: string, opts: any)
			table.insert(heard, { key, opts and opts.pitch })
		end)
		Kit.playSound("chain", { pitch = 1.12 })
		Kit.playSound("coins")
		Kit.setSoundPlayer(function()
			error("a sound player that throws")
		end)
		local okThrow = pcall(Kit.playSound, "go")
		Kit.setSoundPlayer(nil)
		if #heard ~= 2 or heard[1][1] ~= "chain" or heard[1][2] ~= 1.12 or heard[2][1] ~= "coins" then
			problem("the registered sound player was not called with the key and the pitch")
		end
		if not okThrow then
			problem("Kit.playSound threw when the registered player did")
		end
		for _ = 1, 70 do
			Kit.playSound("tick")
		end
		local full = Kit.soundLog()
		if #full ~= 64 then
			problem(`Kit.soundLog holds {#full} entries, expected the last 64`)
		end
		for index = 2, #full do
			if full[index].at < full[index - 1].at then
				problem("Kit.soundLog is not oldest first")
				break
			end
		end
		full[1].key = "uiOpen"
		if Kit.soundLog()[1].key == "uiOpen" then
			problem("Kit.soundLog hands out its own table, not a copy")
		end

		screen:Destroy()
		overlay:Destroy()

		-- 13. A server task: Kit.screen(name, nil, folder) with buttons, no local player. -----------------------------
		local taskVm = ctx.Standin.vm(world, "task")
		local client = ctx.dataModel:GetService("StarterPlayer").StarterPlayerScripts.Client
		local okRequire, serverKit = pcall(taskVm.require, client.UI.Kit)
		if not okRequire then
			problem(`a server task could not require Kit: {tostring(serverKit)}`)
		else
			local folder = roblox.Instance.new("Folder")
			folder.Name = "PolishServerUi"
			local okBuild, err = pcall(function()
				local gui = serverKit.screen("PolishServer", nil, folder)
				local area = serverKit.safeArea(gui)
				for index, style in { "primary", "secondary", "ghost", "danger" } do
					serverKit.button({
						name = `ServerButton{index}`,
						text = style,
						size = roblox.UDim2.fromScale(0.2, 0.1),
						position = roblox.UDim2.fromScale(0, 0.12 * index),
						parent = area,
						style = style,
						icon = "glow",
						onActivated = function() end,
					})
				end
				serverKit.label({ name = "ServerLabel", text = "x", parent = area, role = "title" })
				serverKit.panel({ name = "ServerPanel", parent = area })
				serverKit.overlay("PolishServerOverlay", 30, folder)
			end)
			if not okBuild then
				problem(`a server-side Kit.screen with buttons threw: {tostring(err)}`)
			else
				local gui = folder:FindFirstChild("PolishServer")
				local buttons = 0
				for _, item in if gui then gui:GetDescendants() else {} do
					if item:IsA("TextButton") then
						buttons += 1
						local c = item:FindFirstChildOfClass("UISizeConstraint")
						if c == nil or c.MinSize.X < 44 or c.MinSize.Y < 44 or child(item, "Face", "Frame") == nil then
							problem(`server-side button {item.Name} has no Face or no 44 px UISizeConstraint`)
						end
					end
				end
				if buttons ~= 4 then
					problem(`the server-side screen has {buttons} buttons, expected 4`)
				end
				local sized = ctx.pixelSized(gui)
				if #sized > 0 then
					problem(`the server-side screen has pixel sizes: {table.concat(sized, ", ")}`)
				end
				if folder:FindFirstChild("PolishServerOverlay") == nil then
					problem("a server-side Kit.overlay with a parent was not made")
				end
			end
			if pcall(serverKit.screen, "NoParent") then
				problem("Kit.screen without a parent did not throw in a server task (no local player)")
			end
			if pcall(serverKit.overlay, "NoParent", 30) then
				problem("Kit.overlay without a parent did not throw in a server task (no local player)")
			end
			folder:Destroy()
		end

		-- 14. The HUD and the results panel, built with this Kit at boot. --------------------------------------------
		local hudButtons = 0
		for _, screenName in { "Hud", "Results" } do
			local gui = ctx.playerGui and ctx.playerGui:FindFirstChild(screenName)
			if gui == nil then
				problem(`PlayerGui has no {screenName}`)
				continue
			end
			for _, item in gui:GetDescendants() do
				if item:IsA("TextButton") then
					hudButtons += 1
					if Kit.face(item) == nil then
						problem(`{screenName}.{item.Name} has no Face`)
					end
				end
			end
		end
		ctx.note(`Kit and Theme frozen names present; {hudButtons} HUD and results buttons have a Face`)

		-- 15. A role's text limits follow the viewport, and MaxTextSize >= MinTextSize holds after every write. ----------
		-- The stand-in has no GetPropertyChangedSignal, and Lune cannot watch a property write, so for this step only
		-- the Camera gets a GetPropertyChangedSignal("ViewportSize") that the check fires itself, and the client vm's
		-- Instance.new hands out every UITextSizeConstraint inside a proxy that passes each write on and then checks
		-- the engine's rule (UITextSizeConstraint: MaxTextSize >= MinTextSize). A hero label is built at 1334 x 750
		-- (limits 120 / 72), shrunk to 711 x 400 (64 / 38) and grown back. Everything is undone after the step: the
		-- Camera's method throws again, as the stand-in's did, and Instance.new and the viewport are restored.
		local camera = ctx.camera
		local env = ctx.client and ctx.client.env
		if camera == nil or env == nil or type(env.Instance) ~= "table" then
			problem("no camera or client vm env for the roleLimit step")
		else
			local viewportBefore = camera.ViewportSize
			local listening = true
			local handlers: { () -> () } = {}
			roblox.implementMethod("Camera", "GetPropertyChangedSignal", function(self: any, property: string): any
				if not listening or property ~= "ViewportSize" then
					error(`GetPropertyChangedSignal is not a valid member of {self.ClassName}`, 2)
				end
				return {
					Connect = function(_signal: any, handler: () -> ()): any
						table.insert(handlers, handler)
						return {
							Disconnect = function()
								local at = table.find(handlers, handler)
								if at ~= nil then
									table.remove(handlers, at)
								end
							end,
						}
					end,
				}
			end)
			-- Every write to a spied constraint's limits, and the ones that broke the rule.
			local writes: { string } = {}
			local broken: { string } = {}
			local constraints: { any } = {}
			local function spied(real: any): any
				table.insert(constraints, real)
				return setmetatable({}, {
					__index = function(_proxy: any, key: string): any
						local value: any = real[key]
						if type(value) ~= "function" then
							return value
						end
						-- A method: called on the proxy, it runs on the real instance.
						local method: any = value
						return function(_self: any, ...: any): ...any
							return method(real, ...)
						end
					end,
					__newindex = function(_proxy: any, key: string, value: any)
						real[key] = value
						if key == "MaxTextSize" or key == "MinTextSize" then
							local entry = `{key}={tostring(value)} -> {real.MaxTextSize} / {real.MinTextSize}`
							table.insert(writes, entry)
							if real.MinTextSize > real.MaxTextSize then
								table.insert(broken, entry)
							end
						end
					end,
				})
			end
			local instanceNew = env.Instance.new
			env.Instance.new = function(className: string, parent: any?): any
				local made = instanceNew(className, parent)
				return if className == "UITextSizeConstraint" then spied(made) else made
			end

			local okRole, roleErr = pcall(function()
				local function resize(width: number, height: number)
					camera.ViewportSize = roblox.Vector2.new(width, height)
					for _, handler in table.clone(handlers) do
						handler()
					end
				end
				local function expectLimits(height: number, step: string)
					local real = constraints[1]
					local wantMax, wantMin = TextRoles.size("hero", height), TextRoles.minSize("hero", height)
					if real == nil then
						problem(`roleLimit {step}: no UITextSizeConstraint`)
					elseif real.MaxTextSize ~= wantMax or real.MinTextSize ~= wantMin then
						local got = `{real.MaxTextSize} / {real.MinTextSize}`
						problem(`roleLimit {step}: the hero limits are {got}, expected {wantMax} / {wantMin}`)
					end
				end
				camera.ViewportSize = roblox.Vector2.new(1334, 750)
				local hero = Kit.label({ name = "PolishRoleLimit", text = "3", role = "hero" })
				env.Instance.new = instanceNew
				if #constraints ~= 1 then
					problem(`a hero label made {#constraints} UITextSizeConstraints, expected 1`)
				end
				if #handlers == 0 then
					problem("roleLimit does not listen to the camera's ViewportSize")
				end
				expectLimits(750, "at 1334 x 750")
				resize(711, 400)
				expectLimits(400, "after a shrink to 711 x 400")
				resize(1334, 750)
				expectLimits(750, "after growing back to 1334 x 750")
				hero:Destroy()
			end)
			env.Instance.new = instanceNew
			listening = false
			camera.ViewportSize = viewportBefore
			if not okRole then
				problem(`the roleLimit step threw: {tostring(roleErr)}`)
			end
			local allWrites = table.concat(writes, "; ")
			if #broken > 0 then
				local when = table.concat(broken, "; ")
				problem(`roleLimit left MinTextSize above MaxTextSize after {when} (all writes: {allWrites})`)
			end
			if Kit.viewportHeight() ~= 375 or Kit.propertyChanged(camera, "ViewportSize", function() end) ~= nil then
				problem("the roleLimit step did not restore the 667 x 375 camera without GetPropertyChangedSignal")
			end
			ctx.note(`roleLimit writes: {allWrites}`)
		end
	end,
}
