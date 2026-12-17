--!strict
-- Polish pass 1 palette (build/polish/spec.md 2.1): the 22 new keys (the spec's 23 less nightFill, which 12.2 R5
-- removed with the OutdoorAmbient write), the contrast pairs and hue distances, and the old keys the world and the
-- checks rely on, pinned.
local Palette = require("../../src/shared/Config/Palette")
local TestKit = require("../lib/TestKit")

local NEW_KEYS: { [string]: { number } } = {
	seaDeep = { 6, 8, 26 },
	seaSheen = { 44, 58, 150 },
	glint = { 200, 220, 255 },
	underglow = { 60, 200, 240 },
	islet = { 52, 48, 76 },
	isletDark = { 36, 33, 54 },
	lantern = { 255, 214, 140 },
	brass = { 190, 140, 90 },
	arena = { 168, 120, 255 },
	ember = { 255, 132, 92 },
	textSoft = { 170, 176, 210 },
	ink = { 10, 10, 24 },
	panelTop = { 34, 32, 74 },
	panelBottom = { 18, 17, 42 },
	panelEdge = { 88, 96, 170 },
	primaryDeep = { 28, 150, 205 },
	ghost = { 150, 210, 255 },
	haze = { 40, 36, 92 },
	hazeDecay = { 18, 16, 48 },
	gradeTint = { 236, 232, 255 },
	gradeTintRound = { 240, 226, 255 },
	moonShift = { 40, 40, 90 },
}

local PINNED: { [string]: { number } } = {
	sea = { 8, 8, 20 },
	trim = { 80, 230, 255 },
	beam = { 255, 214, 102 },
	sunseed = { 255, 196, 64 },
	gold = { 255, 200, 60 },
	warn = { 255, 190, 70 },
}

local function colorOf(name: string): { number }
	return (Palette :: any)[name]
end

-- WCAG 2 relative luminance of an sRGB colour with components 0..255.
local function luminance(color: { number }): number
	local function channel(value: number): number
		local c = value / 255
		return if c <= 0.03928 then c / 12.92 else ((c + 0.055) / 1.055) ^ 2.4
	end
	return 0.2126 * channel(color[1]) + 0.7152 * channel(color[2]) + 0.0722 * channel(color[3])
end

local function contrast(a: { number }, b: { number }): number
	local la, lb = luminance(a), luminance(b)
	local hi, lo = math.max(la, lb), math.min(la, lb)
	return (hi + 0.05) / (lo + 0.05)
end

-- HSV hue in degrees, 0..360.
local function hue(color: { number }): number
	local r, g, b = color[1] / 255, color[2] / 255, color[3] / 255
	local max, min = math.max(r, g, b), math.min(r, g, b)
	local delta = max - min
	if delta == 0 then
		return 0
	end
	local h
	if max == r then
		h = ((g - b) / delta) % 6
	elseif max == g then
		h = (b - r) / delta + 2
	else
		h = (r - g) / delta + 4
	end
	return (h * 60) % 360
end

local function hueDistance(a: { number }, b: { number }): number
	local d = math.abs(hue(a) - hue(b)) % 360
	return math.min(d, 360 - d)
end

return function(t: TestKit.TestKit)
	t.describe("Palette pass 1 keys", function()
		t.it("has the 22 new keys as three integers in 0..255, with the spec's values", function()
			local count = 0
			for name, want in NEW_KEYS do
				count += 1
				local color = colorOf(name)
				t.expect(type(color)).toBe("table")
				t.expect(#color).toBe(3)
				for index = 1, 3 do
					local value = color[index]
					t.expect(type(value)).toBe("number")
					t.expect(value).toBe(math.floor(value))
					t.expect(value).toBeAtLeast(0)
					t.expect(value).toBeAtMost(255)
				end
				t.expect(color).toEqual(want)
			end
			t.expect(count).toBe(22)
		end)

		t.it(
			"has no nightFill: the OutdoorAmbient it tinted does nothing with GlobalShadows false (12.2 R5)",
			function()
				t.expect(colorOf("nightFill")).toBeNil()
			end
		)

		t.it("keeps the old keys the world and the checks rely on", function()
			for name, want in PINNED do
				t.expect(colorOf(name)).toEqual(want)
			end
		end)
	end)

	t.describe("Palette contrast (WCAG relative luminance)", function()
		local contrastPairs: { { string | number } } = {
			{ "text", "panel", 7.0 },
			{ "textSoft", "panel", 4.5 },
			{ "textSoft", "panelTop", 4.5 },
			{ "ink", "trim", 7.0 },
			{ "ink", "primaryDeep", 4.5 },
			{ "ember", "panel", 4.5 },
		}
		for _, pair in contrastPairs do
			local fore, back, minimum = pair[1] :: string, pair[2] :: string, pair[3] :: number
			t.it(`{fore} on {back} is at least {minimum}:1`, function()
				t.expect(contrast(colorOf(fore), colorOf(back))).toBeAtLeast(minimum)
			end)
		end

		t.it("measures white on black as 21:1 and a colour on itself as 1:1", function()
			t.expect(contrast({ 255, 255, 255 }, { 0, 0, 0 })).toBeCloseTo(21, 1e-9)
			t.expect(contrast(Palette.trim, Palette.trim)).toBeCloseTo(1, 1e-12)
		end)
	end)

	t.describe("Palette hue distances (HSV hue, degrees)", function()
		t.it("keeps ember at least 25 degrees from gold", function()
			t.expect(hueDistance(Palette.ember, Palette.gold)).toBeAtLeast(25)
		end)
		t.it("keeps arena at least 90 degrees from gold", function()
			t.expect(hueDistance(Palette.arena, Palette.gold)).toBeAtLeast(90)
		end)
		t.it("keeps arena at least 45 degrees from trim", function()
			t.expect(hueDistance(Palette.arena, Palette.trim)).toBeAtLeast(45)
		end)
		t.it("measures hue the HSV way", function()
			t.expect(hue({ 255, 0, 0 })).toBeCloseTo(0, 1e-9)
			t.expect(hue({ 0, 255, 0 })).toBeCloseTo(120, 1e-9)
			t.expect(hue({ 0, 0, 255 })).toBeCloseTo(240, 1e-9)
			t.expect(hueDistance({ 255, 0, 10 }, { 255, 10, 0 })).toBeLessThan(10)
		end)
	end)
end
