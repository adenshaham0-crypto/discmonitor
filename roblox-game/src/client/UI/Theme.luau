--!strict
-- Theme: the colours, fonts and metrics of every piece of UI, so that a restyle is a change to this file.
--
-- Responsible only for values. Colours come from Shared.Config.Palette, which the world and the previewer
-- draw from too: dark translucent panels, one cyan accent, and a single gold (`premium`) that marks things
-- bought with Robux and is used for nothing else.
--
-- The fields of Architecture section 5, plus what the Yard Toy needs (Yard Toy Contract 4.1, 4.5 U1 to U3):
-- `safeMargin`, `touchMin`, the text size limits, and the look of a button that cannot be used now. Nothing
-- outside this file picks a colour or a font (D52). Requiring it touches no player, camera or PlayerGui, so a
-- server task can require it.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Palette = require(ReplicatedStorage.Shared.Config.Palette)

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
}

local function rgb(color: Palette.Color): Color3
	return Color3.fromRGB(color[1], color[2], color[3])
end

local Theme = {}

Theme.colors = {
	background = rgb(Palette.sea),
	panel = rgb(Palette.panel),
	panelAlt = rgb(Palette.slab),
	stroke = rgb(Palette.tileB),
	text = rgb(Palette.text),
	textDim = rgb(Palette.dull),
	accent = rgb(Palette.trim),
	accentText = rgb(Palette.sea),
	good = rgb(Palette.good),
	warn = rgb(Palette.warn),
	bad = rgb(Palette.bad),
	premium = rgb(Palette.gold),
} :: Colors

-- One plate colour per medal of a round (Round Toy Contract 3.9). "none" is the dull grey of a plain panel.
Theme.medal = {
	none = rgb(Palette.dull),
	bronze = rgb(Palette.bronze),
	silver = rgb(Palette.silver),
	gold = rgb(Palette.gold),
	sun = rgb(Palette.beamFocused),
} :: { [string]: Color3 }

-- Fonts that ship with the client.
Theme.font = Font.fromEnum(Enum.Font.GothamMedium)
Theme.fontBold = Font.fromEnum(Enum.Font.GothamBold)

Theme.corner = UDim.new(0, 14)
Theme.cornerSmall = UDim.new(0, 8)
-- Pixels between a panel's edge and its content. There is no UIScale in the Toy (U1).
Theme.padding = 12

-- Space between the safe area of the screen and everything on it, on every side (U2). The ScreenGui already keeps
-- clear of the notch, the rounded corners and Roblox's top-bar buttons (ScreenInsets = CoreUISafeInsets); this
-- is a little more room so nothing touches that edge. Pixels, because it is a gap, not a size: a Scale gap
-- would be wider at the sides than at the top and bottom of a landscape phone.
Theme.safeMargin = UDim.new(0, 8)

-- The smallest a button may be, in pixels, both ways (U1). Kit puts it in each button's UISizeConstraint.
Theme.touchMin = 44

-- Text sizes in pixels. Text is scaled to its box (TextScaled) and kept between these by a UITextSizeConstraint
-- (U1). `textMin` keeps a small phone readable; `textMax` is the default ceiling; `textBig` is for the Glow
-- counter.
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
