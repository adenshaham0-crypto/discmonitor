--!strict
-- JSON with Roblox's HttpService:JSONEncode / JSONDecode conventions (also used to size DataStore values).
--
-- Differences from a generic encoder that matter to game code:
--  * an empty table encodes as [] (Roblox cannot tell an empty array from an empty dictionary);
--  * a table with an array part encodes as an array and silently loses its other keys;
--  * values JSON cannot express (functions, Instances, Roblox datatypes) encode as null.

local serde = require("@lune/serde")

local Json = {}

local ESCAPES = {
	['"'] = '\\"',
	["\\"] = "\\\\",
	["\b"] = "\\b",
	["\f"] = "\\f",
	["\n"] = "\\n",
	["\r"] = "\\r",
	["\t"] = "\\t",
}

local function escapeChar(char: string): string
	return ESCAPES[char] or string.format("\\u%04x", string.byte(char))
end

local function encodeString(value: string): string
	return '"' .. string.gsub(value, '[%c"\\]', escapeChar) .. '"'
end

local function encodeNumber(value: number): string
	if value ~= value or value == math.huge or value == -math.huge then
		-- JSON has no spelling for these.
		return "null"
	elseif value == math.floor(value) and math.abs(value) < 2 ^ 53 then
		return string.format("%d", value)
	end
	return tostring(value)
end

local function encodeValue(value: any, out: { string }, seen: { [any]: boolean })
	local kind = type(value)
	if kind == "string" then
		table.insert(out, encodeString(value))
	elseif kind == "number" then
		table.insert(out, encodeNumber(value))
	elseif kind == "boolean" then
		table.insert(out, if value then "true" else "false")
	elseif kind == "table" then
		if seen[value] then
			error("tables cannot be cyclic", 0)
		end
		seen[value] = true
		local length = #value
		if length > 0 or next(value) == nil then
			table.insert(out, "[")
			for i = 1, length do
				if i > 1 then
					table.insert(out, ",")
				end
				encodeValue(value[i], out, seen)
			end
			table.insert(out, "]")
		else
			local keys = {}
			for key in value do
				if type(key) == "string" or type(key) == "number" then
					table.insert(keys, key)
				end
			end
			table.sort(keys, function(a, b)
				return tostring(a) < tostring(b)
			end)
			table.insert(out, "{")
			for i, key in keys do
				if i > 1 then
					table.insert(out, ",")
				end
				table.insert(out, encodeString(tostring(key)))
				table.insert(out, ":")
				encodeValue(value[key], out, seen)
			end
			table.insert(out, "}")
		end
		seen[value] = nil
	else
		table.insert(out, "null")
	end
end

function Json.encode(value: any): string
	local out = {}
	encodeValue(value, out, {})
	return table.concat(out)
end

function Json.decode(text: string): any
	local ok, result = pcall(serde.decode, "json" :: any, text)
	if not ok then
		error("Can't parse JSON", 0)
	end
	return result
end

return Json
