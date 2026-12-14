-- Type identity for harness-made values.
--
-- Roblox objects such as RBXScriptSignal, TweenInfo or Instance are userdata, so type() must say "userdata" and
-- typeof() the Roblox type name.  Luau ignores __type on newproxy userdata, so the harness keeps its own registry and
-- gives simulated code a typeof() that consults it.

local Types = {}

local names: { [any]: string } = setmetatable({}, { __mode = "k" }) :: any

-- Creates an opaque userdata whose behaviour comes from `meta` (__index, __newindex, __tostring, ...).
function Types.proxy(typeName: string, meta: { [string]: any }): any
	local proxy = newproxy(true)
	local mt = getmetatable(proxy)
	for key, value in meta do
		mt[key] = value
	end
	mt.__metatable = "The metatable is locked"
	names[proxy] = typeName
	return proxy
end

function Types.register(value: any, typeName: string)
	names[value] = typeName
end

function Types.nameOf(value: any): string?
	return names[value]
end

-- The typeof() given to simulated code.
function Types.typeof(value: any): string
	local kind = type(value)
	if kind == "userdata" then
		return names[value] or typeof(value)
	elseif kind == "vector" then
		return "Vector3"
	end
	return kind
end

-- Human-readable type for error messages ("Instance", "Vector3", "string", ...).
Types.describe = Types.typeof

return Types
