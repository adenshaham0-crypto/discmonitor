--!strict
-- Palette: every colour in the game, as { r, g, b } with components 0..255, so the world
-- generators, the UI and the off-platform previewer all draw from one place.
-- Look: neon on midnight. See vault/02 Design/World and Visual Language.md.

local Balance = require("./Balance")

local Palette = {}

export type Color = { number }

Palette.sea = { 8, 8, 20 }
Palette.slab = { 20, 18, 44 }
Palette.slabEdge = { 12, 11, 28 }
Palette.tileA = { 34, 32, 70 }
Palette.tileB = { 42, 40, 84 }
Palette.tileLocked = { 22, 21, 46 }
Palette.trim = { 80, 230, 255 }
Palette.rock = { 58, 56, 74 }
Palette.rockDark = { 44, 42, 58 }
Palette.beam = { 255, 214, 102 }
Palette.beamFocused = { 255, 244, 200 }
Palette.sunseed = { 255, 196, 64 }
Palette.gold = { 255, 200, 60 }
-- The medal plates of a round (Round Toy Contract 3.9). Gold is Palette.gold, Sun is beamFocused.
Palette.bronze = { 214, 140, 80 }
Palette.silver = { 200, 212, 230 }
Palette.mirror = { 190, 225, 255 }
Palette.glass = { 205, 230, 255 }
Palette.pedestal = { 30, 28, 60 }
Palette.geodeShell = { 46, 40, 66 }
Palette.dull = { 92, 96, 122 }
Palette.good = { 90, 230, 140 }
Palette.warn = { 255, 190, 70 }
Palette.bad = { 255, 95, 95 }
Palette.text = { 240, 244, 255 }
Palette.panel = { 16, 15, 36 }
Palette.tunnel = { { 255, 120, 200 }, { 120, 255, 170 }, { 150, 160, 255 }, { 255, 170, 110 } }

-- Polish pass 1 (D57, build/polish/spec.md section 2.1). Yellow discipline: `beam` is the world's light only,
-- `sunseed` the Glow currency, `gold` the gold medal or the top tier only, `ember` the timer when hot. Palette.spec
-- checks the contrast pairs and hue distances of section 2.1.
-- The world around the local plot (client-only scenery).
Palette.seaDeep = { 6, 8, 26 }
Palette.seaSheen = { 44, 58, 150 }
Palette.glint = { 200, 220, 255 }
Palette.underglow = { 60, 200, 240 }
Palette.islet = { 52, 48, 76 }
Palette.isletDark = { 36, 33, 54 }
Palette.lantern = { 255, 214, 140 }
-- The client's Sunseed cage; gold stays reserved for medals and the top tier.
Palette.brass = { 190, 140, 90 }
-- Round mode: trim, timer chip, score fill.
Palette.arena = { 168, 120, 255 }
-- The timer in the last Balance.round.goldTimer seconds.
Palette.ember = { 255, 132, 92 }
-- UI: secondary text, text on bright buttons, the glass-chip panel and its stroke, the primary button's bottom.
Palette.textSoft = { 170, 176, 210 }
Palette.ink = { 10, 10, 24 }
Palette.panelTop = { 34, 32, 74 }
Palette.panelBottom = { 18, 17, 42 }
Palette.panelEdge = { 88, 96, 170 }
Palette.primaryDeep = { 28, 150, 205 }
-- The onboarding ghost mirror and its ring.
Palette.ghost = { 150, 210, 255 }
-- Post and lighting, set by the client: Atmosphere, colour grade, OutdoorAmbient, ColorShift_Top.
Palette.haze = { 40, 36, 92 }
Palette.hazeDecay = { 18, 16, 48 }
Palette.gradeTint = { 236, 232, 255 }
Palette.gradeTintRound = { 240, 226, 255 }
Palette.nightFill = { 70, 64, 128 }
Palette.moonShift = { 40, 40, 90 }

-- hue in degrees, saturation and value 0..1
function Palette.hsv(hue: number, saturation: number, value: number): Color
	local h = (hue % 360) / 60
	local c = value * saturation
	local x = c * (1 - math.abs(h % 2 - 1))
	local r, g, b = 0, 0, 0
	if h < 1 then
		r, g = c, x
	elseif h < 2 then
		r, g = x, c
	elseif h < 3 then
		g, b = c, x
	elseif h < 4 then
		g, b = x, c
	elseif h < 5 then
		r, b = x, c
	else
		r, b = c, x
	end
	local m = value - c
	return { math.floor((r + m) * 255 + 0.5), math.floor((g + m) * 255 + 0.5), math.floor((b + m) * 255 + 0.5) }
end

-- Crystal colour by tier: soft white, then green through cyan, blue, violet and magenta, with
-- gold kept for the last tier.
function Palette.tier(tier: number): Color
	local top = Balance.MAX_TIER
	local t = math.clamp(math.floor(tier), 1, top)
	if t == 1 then
		return { 225, 240, 235 }
	elseif t == top then
		return Palette.gold
	end
	return Palette.hsv(120 + (t - 2) * 200 / math.max(1, top - 3), 0.72, 1)
end

-- One of 48 fixed colours for a crystal species (the glowing seam of its geode).
function Palette.species(species: number): Color
	return Palette.hsv(species * 137.5, 0.55, 1)
end

function Palette.mix(a: Color, b: Color, amount: number): Color
	local k = math.clamp(amount, 0, 1)
	return {
		math.floor(a[1] + (b[1] - a[1]) * k + 0.5),
		math.floor(a[2] + (b[2] - a[2]) * k + 0.5),
		math.floor(a[3] + (b[3] - a[3]) * k + 0.5),
	}
end

return Palette
