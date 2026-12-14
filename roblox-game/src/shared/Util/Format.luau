--!strict
-- Number and time formatting for UI text. Pure, so client and server render identical strings and specs can pin
-- them. Rounding is done arithmetically (half up): string.format("%.2f") breaks ties differently per platform.

local Format = {}

local INFINITY = "∞"
local SUFFIXES = { "K", "M", "B", "T", "Qa", "Qi", "Sx", "Sp", "Oc", "No", "Dc" }
-- Literals rather than 1000 ^ tier: from 1e24 up the value is inexact and pow() may round it differently per platform.
local UNITS = { 1e3, 1e6, 1e9, 1e12, 1e15, 1e18, 1e21, 1e24, 1e27, 1e30, 1e33 }
local SCIENTIFIC_FROM = 1e36

-- NaN reads as zero and infinities as "∞", so a broken number never reaches the screen as "nan" or "inf".
local function special(n: number): string?
	if n ~= n then
		return "0"
	elseif n == math.huge then
		return INFINITY
	elseif n == -math.huge then
		return "-" .. INFINITY
	end
	return nil
end

local function places(decimals: number?, default: number): number
	return math.clamp(math.floor(decimals or default), 0, 9)
end

-- %d overflows past 2^63; %.0f prints any integral double.
local function integer(n: number): string
	return string.format("%.0f", n)
end

-- Non-negative value -> decimal text with at most `decimals` places, trailing zeros trimmed.
local function fixed(value: number, decimals: number): string
	local scale = 10 ^ decimals
	local whole = math.floor(value)
	local fraction = math.floor((value - whole) * scale + 0.5)
	if fraction >= scale then
		whole += 1
		fraction = 0
	end
	if fraction == 0 then
		return integer(whole)
	end
	return integer(whole) .. "." .. (string.gsub(string.format(`%0{decimals}d`, fraction), "0+$", ""))
end

-- `text` is the formatted magnitude of n; a value that rounded to zero must not show as "-0".
local function signed(n: number, text: string): string
	return if n < 0 and text ~= "0" then "-" .. text else text
end

local function wholeSeconds(seconds: number): number
	return if seconds > 0 then math.floor(seconds) else 0
end

-- The two most significant units; a zero minor unit is dropped ("2m", not "2m 0s").
local function unitPair(major: number, majorUnit: string, minor: number, minorUnit: string): string
	local text = integer(major) .. majorUnit
	return if minor > 0 then text .. " " .. integer(minor) .. minorUnit else text
end

function Format.abbreviate(n: number, decimals: number?): string
	local odd = special(n)
	if odd then
		return odd
	end
	local precision = places(decimals, 2)
	local magnitude = math.abs(n)

	if magnitude < SCIENTIFIC_FROM then
		local tier = 0
		while tier < #UNITS and magnitude >= UNITS[tier + 1] do
			tier += 1
		end
		local text = fixed(if tier == 0 then magnitude else magnitude / UNITS[tier], precision)
		if text == "1000" then
			-- Rounding carried into the next unit (999999 -> "1000K"): promote it. Past "Dc" that is 1e36.
			tier += 1
			text = "1"
		end
		return signed(n, text .. (if tier == 0 then "" else SUFFIXES[tier] or "e" .. tier * 3))
	end

	-- %e is safe here: a value this large is never an exact decimal tie, and it carries 9.999e36 to 1e37 itself.
	local mantissa, exponent = string.match(string.format(`%.{precision}e`, magnitude), "^(.-)e%+?0*(%d+)$")
	return signed(n, (string.gsub(mantissa :: string, "%.?0+$", "")) .. "e" .. exponent :: string)
end

function Format.commas(n: number): string
	local odd = special(n)
	if odd then
		return odd
	end
	local digits = integer(math.round(math.abs(n)))
	local groups = { string.sub(digits, 1, (#digits - 1) % 3 + 1) }
	for i = #groups[1] + 1, #digits, 3 do
		table.insert(groups, string.sub(digits, i, i + 2))
	end
	return signed(n, table.concat(groups, ","))
end

function Format.duration(seconds: number): string
	if seconds == math.huge then
		return INFINITY
	end
	local total = wholeSeconds(seconds)
	local days = math.floor(total / 86400)
	local hours = math.floor(total / 3600) % 24
	local minutes = math.floor(total / 60) % 60
	if days > 0 then
		return unitPair(days, "d", hours, "h")
	elseif hours > 0 then
		return unitPair(hours, "h", minutes, "m")
	end
	return if minutes > 0 then unitPair(minutes, "m", total % 60, "s") else integer(total) .. "s"
end

function Format.clock(seconds: number): string
	if seconds == math.huge then
		return INFINITY
	end
	local total = wholeSeconds(seconds)
	local hours = math.floor(total / 3600)
	local minutes = math.floor(total / 60) % 60
	if hours > 0 then
		return string.format("%s:%02d:%02d", integer(hours), minutes, total % 60)
	end
	return string.format("%02d:%02d", minutes, total % 60)
end

function Format.percent(fraction: number, decimals: number?): string
	local value = fraction * 100
	return (special(value) or signed(value, fixed(math.abs(value), places(decimals, 0)))) .. "%"
end

function Format.multiplier(x: number): string
	return "x" .. Format.abbreviate(x, 2)
end

return Format
