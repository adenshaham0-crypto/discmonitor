--!strict
-- Theme: the colours, fonts, metrics and motion of every piece of UI, so that a restyle is a change to this file.
--
-- Responsible only for values. Colours come from Shared.Config.Palette, which the world and the previewer draw from
-- too: glass-chip panels on a midnight sea, one cyan accent (`primary`, the trim), an arena violet for round mode
-- and `ember` for a hot timer. Gold (`premium`, and the gold medal) means the gold medal or the top tier and nothing
-- else; the Glow currency is `sun` (sunseed). Every colour meaning also has a shape: medals carry letters
-- (`medalLetter`).
--
-- The fields of Architecture section 5, plus what the Yard Toy needs (Yard Toy Contract 4.1, 4.5 U1 to U3), plus
-- polish pass 1 (D57, build/polish/spec.md 2.6 to 2.8 and 4.3): `rgb`, the new colours, `fonts` and `roleFont`
-- (TextRoles), `medalLetter`, `stroke`, `gradient`, `motion`, `lipDepth` and `displayOrder`. Theme.rgb is the only
-- Palette -> Color3 path outside BlueprintBuilder, and nothing outside this file picks a colour or a font (D52).
-- Requiring it touches no player, camera or PlayerGui, so a server task can require it.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Palette = require(ReplicatedStorage.Shared.Config.Palette)
local TextRoles = require(ReplicatedStorage.Shared.Logic.TextRoles)

export type Colors = {
	background: Color3,
	panel: Color3,
	panelAlt: Color3,
	stroke: Color3,
	text: Color3,
	textDim: Color3,
	accent: Color3,
	accentText: Color3, -- text drawn on top of `accent`
	good: Color3,
	warn: Color3,
	bad: Color3,
	premium: Color3,
	-- Polish pass 1.
	textSoft: Color3, -- secondary text; textDim is the same colour
	ink: Color3, -- text on bright buttons
	panelTop: Color3, -- glass-chip gradient, top
	panelBottom: Color3, -- glass-chip gradient, bottom
	panelEdge: Color3, -- panel and secondary button stroke
	primary: Color3, -- the primary button's top (the trim)
	primaryDeep: Color3, -- the primary button's bottom
	arena: Color3, -- round mode
	ember: Color3, -- the timer when hot
	brass: Color3, -- the Sunseed cage
	sun: Color3, -- the Glow currency (sunseed): the glow icon, sun-dots
	sunCore: Color3, -- the bright core of a sun (beamFocused)
	ghost: Color3, -- the onboarding ghost
}

-- A vertical gradient (UIGradient Shade, Rotation 90): `top` at the top, `bottom` at the bottom.
export type Gradient = { top: Color3, bottom: Color3 }

export type Fonts = { display: Font, body: Font, bodyBold: Font }

export type Motion = {
	pressScale: number, -- a pressed button's Face shrinks to this (UIScale Press)
	pressIn: number, -- seconds to press (Quad Out)
	pressOut: number, -- seconds to release (Back Out)
	popScale: number, -- Kit.pop's default scale (UIScale Pop)
	popTime: number, -- seconds back to 1 (Back Out)
	wobbleDeg: number, -- Kit.wobble's swing in degrees
	wobbleTime: number, -- seconds: 3 half-cycles, damped
	fadeIn: number, -- seconds (Quad)
	fadeOut: number, -- seconds (Quad); also Kit.flash
	springRate: number, -- lerp rate per second of a spring (the score fill)
	restGuard: number, -- seconds after an animation's end at which its rest value is re-asserted
}

-- The Palette colour as a Color3. The only Palette -> Color3 path outside BlueprintBuilder.
local function rgb(color: Palette.Color): Color3
	return Color3.fromRGB(color[1], color[2], color[3])
end

local Theme = {}

Theme.rgb = rgb

Theme.colors = {
	background = rgb(Palette.sea),
	panel = rgb(Palette.panel),
	panelAlt = rgb(Palette.slab),
	stroke = rgb(Palette.tileB),
	text = rgb(Palette.text),
	-- Was dull, which fails 4.5:1 on panel.
	textDim = rgb(Palette.textSoft),
	accent = rgb(Palette.trim),
	accentText = rgb(Palette.sea),
	good = rgb(Palette.good),
	warn = rgb(Palette.warn),
	bad = rgb(Palette.bad),
	premium = rgb(Palette.gold),
	textSoft = rgb(Palette.textSoft),
	ink = rgb(Palette.ink),
	panelTop = rgb(Palette.panelTop),
	panelBottom = rgb(Palette.panelBottom),
	panelEdge = rgb(Palette.panelEdge),
	primary = rgb(Palette.trim),
	primaryDeep = rgb(Palette.primaryDeep),
	arena = rgb(Palette.arena),
	ember = rgb(Palette.ember),
	brass = rgb(Palette.brass),
	sun = rgb(Palette.sunseed),
	sunCore = rgb(Palette.beamFocused),
	ghost = rgb(Palette.ghost),
} :: Colors

-- Pure white: the background a UIGradient tints (a gradient multiplies its GuiObject's colour, so a white
-- background shows the gradient's own colours), and the light end of a highlight.
Theme.white = Color3.new(1, 1, 1)

-- One plate colour per medal of a round (Round Toy Contract 3.9). "none" is the dull grey of a plain panel.
Theme.medal = {
	none = rgb(Palette.dull),
	bronze = rgb(Palette.bronze),
	silver = rgb(Palette.silver),
	gold = rgb(Palette.gold),
	sun = rgb(Palette.beamFocused),
} :: { [string]: Color3 }

-- The letter every medal also carries, so no medal is told by colour alone.
Theme.medalLetter = { none = "-", bronze = "B", silver = "S", gold = "G", sun = "SUN" } :: { [string]: string }

-- Fonts (section 2.7): Fredoka One for display text, Builder Sans for the body.
Theme.fonts = {
	display = Font.fromEnum(Enum.Font.FredokaOne),
	body = Font.new("rbxasset://fonts/families/BuilderSans.json", Enum.FontWeight.Medium),
	bodyBold = Font.new("rbxasset://fonts/families/BuilderSans.json", Enum.FontWeight.Bold),
} :: Fonts
-- The old names, kept.
Theme.font = Theme.fonts.body
Theme.fontBold = Theme.fonts.bodyBold
-- The nearest Enum.Font of each, for an engine stand-in that refuses FontFace (Kit falls back to Font).
Theme.fontEnum = {
	display = Enum.Font.FredokaOne,
	body = Enum.Font.GothamMedium,
	bodyBold = Enum.Font.GothamBold,
} :: { display: Enum.Font, body: Enum.Font, bodyBold: Enum.Font }

-- The font of a kind: "display", "body" or "bodyBold" (TextRoles.Spec.font).
function Theme.fontOf(kind: string): Font
	if kind == "display" then
		return Theme.fonts.display
	elseif kind == "bodyBold" then
		return Theme.fonts.bodyBold
	end
	return Theme.fonts.body
end

-- The font of each text role (TextRoles.ROLES[role].font).
local roleFont: { [TextRoles.Role]: Font } = {}
for role, spec in TextRoles.ROLES do
	roleFont[role] = Theme.fontOf(spec.font)
end
Theme.roleFont = roleFont

Theme.corner = UDim.new(0, 14)
Theme.cornerSmall = UDim.new(0, 8)
-- Pixels between a panel's edge and its content.
Theme.padding = 12

-- Stroke thicknesses in pixels: a panel's and a button's Edge, a selected tray card, the Play pulse.
Theme.stroke = { panel = 2, button = 2, selected = 3, pulse = 3 }
-- A glass-chip panel's background, and its Edge stroke.
Theme.panelTransparency = 0.08
Theme.edgeTransparency = 0.35

-- The vertical gradients of panels and of the four button styles.
Theme.gradient = {
	panel = { top = Theme.colors.panelTop, bottom = Theme.colors.panelBottom },
	primary = { top = Theme.colors.primary, bottom = Theme.colors.primaryDeep },
	secondary = { top = Theme.colors.panelTop, bottom = Theme.colors.panelBottom },
	danger = { top = Theme.colors.bad, bottom = rgb(Palette.mix(Palette.bad, Palette.ink, 0.4)) },
} :: { panel: Gradient, primary: Gradient, secondary: Gradient, danger: Gradient }

-- Motion (section 2.6). Every animation re-asserts its rest value restGuard seconds after it ends, so an engine
-- stand-in without a tween engine still ends in the right state.
Theme.motion = {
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
} :: Motion

-- How far a button's Lip shows below its Face, as a share of the button's height. A press sinks the Face by
-- lipDepth * 0.6.
Theme.lipDepth = 0.08

-- The DisplayOrder of each ScreenGui. Loading (ReplicatedFirst, not built by Kit) uses 100.
Theme.displayOrder = { Hud = 0, Results = 5, Away = 6, Touch = 20, Fx = 30, Fade = 90 }

-- Space between the safe area of the screen and everything on it, on every side (U2). The ScreenGui already keeps
-- clear of the notch, the rounded corners and Roblox's top-bar buttons (ScreenInsets = CoreUISafeInsets); this
-- is a little more room so nothing touches that edge. Pixels, because it is a gap, not a size: a Scale gap
-- would be wider at the sides than at the top and bottom of a landscape phone.
Theme.safeMargin = UDim.new(0, 8)

-- The smallest a button may be, in pixels, both ways (U1). Kit puts it in each button's UISizeConstraint.
Theme.touchMin = 44

-- Text sizes in pixels for text without a role. Text is scaled to its box (TextScaled) and kept between these by a
-- UITextSizeConstraint (U1). `textMin` keeps a small phone readable; `textMax` is the default ceiling; `textBig` is
-- for the Glow counter. Text with a role takes its limits from TextRoles instead.
Theme.textMin = 12
Theme.textMax = 28
Theme.textBig = 44
-- The 3-2-1 of a round's countdown (Round Toy Contract 3.9).
Theme.textHuge = 96

-- How a button that cannot be used now looks (unaffordable, at the cap): its colours are faded by these
-- transparencies. It still answers a tap, so the caller can flash it as a refusal (U6).
Theme.dimBackground = 0.6
Theme.dimText = 0.5

return Theme
