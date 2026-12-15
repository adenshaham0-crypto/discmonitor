--!strict
-- Theme: the colours, fonts and metrics of every piece of UI, so that a restyle is a change to this file.
--
-- Responsible only for values. Colours come from Shared.Config.Palette, which the world and the previewer
-- draw from too: dark translucent panels, one cyan accent, and a single gold (`premium`) that marks things
-- bought with Robux and is used for nothing else.
--
-- SKELETON: the fields are the contract (Architecture, section 5). The values are a first pass so that code
-- written against Theme type-checks; whoever builds the Kit tunes them.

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

-- Fonts that ship with the client.
Theme.font = Font.fromEnum(Enum.Font.GothamMedium)
Theme.fontBold = Font.fromEnum(Enum.Font.GothamBold)

Theme.corner = UDim.new(0, 14)
Theme.cornerSmall = UDim.new(0, 8)
-- Pixels between a panel's edge and its content, before the screen's UIScale.
Theme.padding = 12

return Theme
