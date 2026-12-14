--!strict
-- Type checks for remote arguments. A client can send anything in any position, including NaN, infinities,
-- huge strings and tables, so every check starts from `any` and answers with a plain boolean.

local Guard = {}

-- Beyond 2^53 a double can no longer tell n from n + 1, so such values are not usable as integers.
local MAX_SAFE_INTEGER = 2 ^ 53
local DEFAULT_MAX_STRING_LENGTH = 64

function Guard.isFiniteNumber(v: any): boolean
	return type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge
end

-- Bounds are inclusive and default to the exactly-representable range.
function Guard.isInteger(v: any, min: number?, max: number?): boolean
	return type(v) == "number" and v % 1 == 0 and v >= (min or -MAX_SAFE_INTEGER) and v <= (max or MAX_SAFE_INTEGER)
end

-- maxLength counts bytes. Invalid UTF-8 is rejected as well: DataStores refuse to save it and nothing a real
-- client sends as text contains it.
function Guard.isString(v: any, maxLength: number?): boolean
	return type(v) == "string" and #v <= (maxLength or DEFAULT_MAX_STRING_LENGTH) and utf8.len(v) ~= nil
end

function Guard.isBoolean(v: any): boolean
	return type(v) == "boolean"
end

-- rawget: only keys stored in the dictionary itself count, not ones reachable through a metatable.
function Guard.isKeyOf(v: any, dictionary: { [string]: any }): boolean
	return type(v) == "string" and rawget(dictionary, v) ~= nil
end

return Guard
