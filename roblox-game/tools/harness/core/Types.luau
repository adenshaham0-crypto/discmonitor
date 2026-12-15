--!strict
-- Type identity for harness-made values.
--
-- Roblox objects (Instance, Vector3, RBXScriptSignal, ...) are userdata: type() must say "userdata" and typeof()
-- the Roblox type name. Every harness value is a newproxy userdata whose own metatable carries `__type`; simulated
-- code gets a typeof() that reads it and a getmetatable() that reports the metatable as locked, like Roblox.

local Types = {}

-- Creates an opaque userdata whose behaviour comes from `meta` (__index, __newindex, __tostring, ...).
function Types.proxy(typeName: string, meta: { [string]: any }): any
	local proxy = newproxy(true)
	local mt = getmetatable(proxy) :: any
	for key, value in meta do
		mt[key] = value
	end
	mt.__type = typeName
	return proxy
end

-- The harness metatable of a value, or nil when the value was not made by the harness.
function Types.meta(value: any): any
	if type(value) == "userdata" then
		local mt = getmetatable(value)
		if type(mt) == "table" and rawget(mt, "__type") ~= nil then
			return mt
		end
	end
	return nil
end

-- The typeof() given to simulated code.
function Types.typeof(value: any): string
	local kind = type(value)
	if kind == "userdata" then
		local mt = getmetatable(value)
		if type(mt) == "table" then
			local name: any = rawget(mt, "__type")
			if name ~= nil then
				return name
			end
		end
		return "userdata"
	elseif kind == "vector" then
		return "Vector3"
	end
	return kind
end

function Types.is(value: any, typeName: string): boolean
	if type(value) ~= "userdata" then
		return false
	end
	local mt = getmetatable(value)
	return type(mt) == "table" and rawget(mt, "__type") == typeName
end

-- The getmetatable() given to simulated code: harness objects look locked, everything else behaves normally.
function Types.getmetatable(value: any): any
	local mt = getmetatable(value)
	if type(value) == "userdata" and type(mt) == "table" and rawget(mt, "__type") ~= nil then
		return "The metatable is locked"
	end
	return mt
end

-- Rounds to the nearest single-precision float, which is what Roblox stores in Vector3, CFrame, Color3 and UDim.
local scratch = buffer.create(4)
function Types.f32(value: number): number
	buffer.writef32(scratch, 0, value)
	return buffer.readf32(scratch, 0)
end

-- Formats a number the way Roblox prints datatype components: nine significant digits, which is enough to
-- round-trip a single-precision float, and no fraction for whole numbers.
function Types.num(value: number): string
	if value == math.floor(value) and math.abs(value) < 1e15 then
		return string.format("%d", value)
	end
	return string.format("%.9g", value)
end

export type RecordSpec = {
	-- Fields compared by == and listed by the default tostring.
	fields: { string },
	methods: { [string]: any }?,
	-- Computes a member that is not stored (aliases, derived values); returning nil means "no such member".
	derive: ((fields: any, key: any) -> any)?,
	tostring: ((self: any) -> string)?,
	-- Extra metamethods (__add, __sub, ...).
	ops: { [string]: any }?,
	-- Fields that scripts may assign (Font.Weight and friends); everything else is read-only.
	mutable: { [string]: (value: any) -> any }?,
}

-- Defines a small immutable value type and returns its constructor: make(fields) -> userdata.
function Types.record(typeName: string, spec: RecordSpec): (fields: { [string]: any }) -> any
	local methods = spec.methods or {}
	local derive = spec.derive
	local fieldNames = spec.fields
	local mutable = spec.mutable
	local lookup = {
		__index = function(fields: any, key: any): any
			local method = methods[key]
			if method ~= nil then
				return method
			end
			if derive then
				local value = derive(fields, key)
				if value ~= nil then
					return value
				end
			end
			error(`{tostring(key)} is not a valid member of {typeName}`, 2)
		end,
	}
	local meta: { [string]: any } = {}
	meta.__newindex = function(self: any, key: any, value: any)
		local convert = mutable and mutable[key]
		if not convert then
			error(`{tostring(key)} cannot be assigned to`, 2)
		end
		rawset(getmetatable(self).__index, key, convert(value))
	end
	meta.__eq = function(a: any, b: any): boolean
		for _, name in fieldNames do
			if a[name] ~= b[name] then
				return false
			end
		end
		return true
	end
	meta.__tostring = spec.tostring
		or function(self: any): string
			local out = table.create(#fieldNames)
			for i, name in fieldNames do
				local value = self[name]
				out[i] = if type(value) == "number" then Types.num(value) else tostring(value)
			end
			return table.concat(out, ", ")
		end
	local ops: { [string]: any } = spec.ops or {}
	for name, fn in ops do
		meta[name] = fn
	end
	return function(fields: { [string]: any }): any
		local proxy = Types.proxy(typeName, meta)
		getmetatable(proxy).__index = setmetatable(fields, lookup)
		return proxy
	end
end

return Types
