--!strict
-- DateTime datatype (Lune does not provide a Roblox-compatible one).  DateTime.now() follows the virtual clock.
-- Local time is treated as UTC: a headless run has no time zone.

local Types = require("../core/Types")

local DateTime = {}

local states = setmetatable({}, { __mode = "k" }) -- proxy -> unix milliseconds

local MONTHS = {
	"January",
	"February",
	"March",
	"April",
	"May",
	"June",
	"July",
	"August",
	"September",
	"October",
	"November",
	"December",
}
local WEEKDAYS = { "Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday" }

-- Days since 1970-01-01 for a civil date (proleptic Gregorian), and back.
local function daysFromCivil(year: number, month: number, day: number): number
	if month <= 2 then
		year -= 1
	end
	local era = year // 400
	local yearOfEra = year - era * 400
	local dayOfYear = (153 * (month + (if month > 2 then -3 else 9)) + 2) // 5 + day - 1
	local dayOfEra = yearOfEra * 365 + yearOfEra // 4 - yearOfEra // 100 + dayOfYear
	return era * 146097 + dayOfEra - 719468
end

local function civilFromDays(days: number): (number, number, number)
	days += 719468
	local era = days // 146097
	local dayOfEra = days - era * 146097
	local yearOfEra = (dayOfEra - dayOfEra // 1460 + dayOfEra // 36524 - dayOfEra // 146096) // 365
	local year = yearOfEra + era * 400
	local dayOfYear = dayOfEra - (365 * yearOfEra + yearOfEra // 4 - yearOfEra // 100)
	local monthIndex = (5 * dayOfYear + 2) // 153
	local day = dayOfYear - (153 * monthIndex + 2) // 5 + 1
	local month = if monthIndex < 10 then monthIndex + 3 else monthIndex - 9
	if month <= 2 then
		year += 1
	end
	return year, month, day
end

local function breakDown(millis: number)
	local seconds = millis // 1000
	local days = seconds // 86400
	local remainder = seconds - days * 86400
	local year, month, day = civilFromDays(days)
	return {
		Year = year,
		Month = month,
		Day = day,
		Hour = remainder // 3600,
		Minute = (remainder % 3600) // 60,
		Second = remainder % 60,
		Millisecond = millis - seconds * 1000,
	},
		(days + 4) % 7 + 1 -- weekday, 1 = Sunday
end

local meta

local function make(millis: number)
	local proxy = Types.proxy("DateTime", meta)
	states[proxy] = math.floor(millis)
	return proxy
end

local function pad(value: number, width: number): string
	return string.format("%0" .. width .. "d", value)
end

-- The subset of the moment-style tokens Roblox documents for FormatUniversalTime that games actually use.
local function format(millis: number, pattern: string): string
	local parts, weekday = breakDown(millis)
	local hour12 = parts.Hour % 12
	if hour12 == 0 then
		hour12 = 12
	end
	local tokens = {
		YYYY = pad(parts.Year, 4),
		YY = pad(parts.Year % 100, 2),
		MMMM = MONTHS[parts.Month],
		MMM = string.sub(MONTHS[parts.Month], 1, 3),
		MM = pad(parts.Month, 2),
		M = tostring(parts.Month),
		DD = pad(parts.Day, 2),
		D = tostring(parts.Day),
		dddd = WEEKDAYS[weekday],
		ddd = string.sub(WEEKDAYS[weekday], 1, 3),
		HH = pad(parts.Hour, 2),
		H = tostring(parts.Hour),
		hh = pad(hour12, 2),
		h = tostring(hour12),
		mm = pad(parts.Minute, 2),
		m = tostring(parts.Minute),
		ss = pad(parts.Second, 2),
		s = tostring(parts.Second),
		SSS = pad(parts.Millisecond, 3),
		A = if parts.Hour < 12 then "AM" else "PM",
		a = if parts.Hour < 12 then "am" else "pm",
	}
	local out = {}
	local i = 1
	while i <= #pattern do
		local char = string.sub(pattern, i, i)
		if char == "[" then
			local close = string.find(pattern, "]", i, true)
			if close then
				table.insert(out, string.sub(pattern, i + 1, close - 1))
				i = close + 1
				continue
			end
		end
		if string.match(char, "%a") then
			local run = string.match(pattern, "^" .. char .. "+", i) :: string
			local replacement = tokens[run]
			if replacement == nil then
				error(`[harness] DateTime format token "{run}" is not supported by the headless runtime`, 0)
			end
			table.insert(out, replacement)
			i += #run
		else
			table.insert(out, char)
			i += 1
		end
	end
	return table.concat(out)
end

local methods = {}

function methods.ToUniversalTime(self)
	return (breakDown(states[self]))
end

methods.ToLocalTime = methods.ToUniversalTime

function methods.ToIsoDate(self)
	local parts = breakDown(states[self])
	return string.format(
		"%04d-%02d-%02dT%02d:%02d:%02dZ",
		parts.Year,
		parts.Month,
		parts.Day,
		parts.Hour,
		parts.Minute,
		parts.Second
	)
end

function methods.FormatUniversalTime(self, pattern, _locale)
	if type(pattern) ~= "string" then
		error("invalid argument #1 to 'FormatUniversalTime' (string expected)", 2)
	end
	return format(states[self], pattern)
end

methods.FormatLocalTime = methods.FormatUniversalTime

meta = {
	__index = function(self, key)
		if key == "UnixTimestamp" then
			return states[self] // 1000
		elseif key == "UnixTimestampMillis" then
			return states[self]
		end
		local method = methods[key]
		if method == nil then
			error(`{tostring(key)} is not a valid member of DateTime`, 2)
		end
		return method
	end,
	__newindex = function(_, key)
		error(`{tostring(key)} cannot be assigned to`, 2)
	end,
	__eq = function(a, b)
		return states[a] ~= nil and states[a] == states[b]
	end,
	__lt = function(a, b)
		return states[a] < states[b]
	end,
	__le = function(a, b)
		return states[a] <= states[b]
	end,
	__tostring = function(self)
		return tostring(states[self])
	end,
}

-- `nowMillis` returns the virtual wall-clock time in milliseconds.
function DateTime.build(nowMillis: () -> number)
	local function fromParts(year: any, month: any, day: any, hour: any, minute: any, second: any, millisecond: any): any
		local days = daysFromCivil(year or 1970, month or 1, day or 1)
		return make(
			(days * 86400 + (hour or 0) * 3600 + (minute or 0) * 60 + (second or 0)) * 1000 + (millisecond or 0)
		)
	end
	return {
		now = function()
			return make(nowMillis())
		end,
		fromUnixTimestamp = function(seconds)
			if type(seconds) ~= "number" then
				error("invalid argument #1 to 'fromUnixTimestamp' (number expected)", 2)
			end
			return make(seconds * 1000)
		end,
		fromUnixTimestampMillis = function(millis)
			if type(millis) ~= "number" then
				error("invalid argument #1 to 'fromUnixTimestampMillis' (number expected)", 2)
			end
			return make(millis)
		end,
		fromUniversalTime = fromParts,
		fromLocalTime = fromParts,
		fromIsoDate = function(text)
			if type(text) ~= "string" then
				return nil
			end
			local year: any, month: any, day: any, hour: any, minute: any, second: any =
				string.match(text, "^(%d%d%d%d)-(%d%d)-(%d%d)[T ](%d%d):(%d%d):(%d%d)")
			if year == nil then
				year, month, day = string.match(text, "^(%d%d%d%d)-(%d%d)-(%d%d)$")
				if year == nil then
					return nil
				end
				hour, minute, second = "0", "0", "0"
			end
			return fromParts(
				tonumber(year),
				tonumber(month),
				tonumber(day),
				tonumber(hour),
				tonumber(minute),
				tonumber(second),
				0
			)
		end,
	}
end

return DateTime
