--!strict
-- Vector3, Vector2 and Ray. Components are rounded to single precision, as in Roblox, so a value that goes through
-- a vector comes back with the same rounding error the engine would give it.
--
-- Representation (shared by every datatype in this folder): a newproxy userdata whose metatable's __index is a
-- plain table of fields, so reading X / Y / Z never calls a function. Anything not stored (methods, derived
-- values such as Magnitude) falls through to the type's `lookup`, which raises for unknown names.

local Types = require("../core/Types")

local f32 = Types.f32
local num = Types.num

local Vector = {}

local function fail(message: string, level: number?): never
	error(message, (level or 1) + 1)
end

local function expectNumber(value: any, position: number, name: string): number
	if value == nil then
		return 0
	end
	if type(value) ~= "number" then
		fail(`invalid argument #{position} to '{name}' (number expected, got {Types.typeof(value)})`, 3)
	end
	return value
end

local function readOnly(_self: any, key: any)
	error(`{tostring(key)} cannot be assigned to`, 2)
end

-- Vector3 ----------------------------------------------------------------------------------------------------------

local v3Methods: { [string]: any } = {}
local v3Meta: { [string]: any } = {}
local v3Lookup: any

local function rawV3(x: number, y: number, z: number): any
	local fields = setmetatable({ X = x, Y = y, Z = z }, v3Lookup)
	local proxy = Types.proxy("Vector3", v3Meta)
	getmetatable(proxy).__index = fields
	return proxy
end

local function newV3(x: number, y: number, z: number): any
	return rawV3(f32(x), f32(y), f32(z))
end

local function isV3(value: any): boolean
	return Types.is(value, "Vector3")
end

local function expectV3(value: any, position: number, name: string): any
	if not isV3(value) then
		fail(`invalid argument #{position} to '{name}' (Vector3 expected, got {Types.typeof(value)})`, 3)
	end
	return value
end

v3Lookup = {
	__index = function(fields: any, key: any): any
		local method = v3Methods[key]
		if method ~= nil then
			return method
		end
		if key == "Magnitude" or key == "magnitude" then
			local magnitude = f32(math.sqrt(fields.X * fields.X + fields.Y * fields.Y + fields.Z * fields.Z))
			rawset(fields, "Magnitude", magnitude)
			return magnitude
		elseif key == "Unit" or key == "unit" then
			local magnitude = math.sqrt(fields.X * fields.X + fields.Y * fields.Y + fields.Z * fields.Z)
			local unit
			if magnitude == 0 then
				-- Roblox returns NaN components for the unit of a zero vector.
				unit = rawV3(0 / 0, 0 / 0, 0 / 0)
			else
				unit = newV3(fields.X / magnitude, fields.Y / magnitude, fields.Z / magnitude)
			end
			rawset(fields, "Unit", unit)
			return unit
		elseif key == "x" then
			return fields.X
		elseif key == "y" then
			return fields.Y
		elseif key == "z" then
			return fields.Z
		end
		error(`{tostring(key)} is not a valid member of Vector3`, 2)
	end,
}

local function arithmeticError(op: string, a: any, b: any): never
	error(`attempt to perform arithmetic ({op}) on {Types.typeof(a)} and {Types.typeof(b)}`, 3)
end

v3Meta.__newindex = readOnly
v3Meta.__tostring = function(self: any): string
	return `{num(self.X)}, {num(self.Y)}, {num(self.Z)}`
end
v3Meta.__eq = function(a: any, b: any): boolean
	return a.X == b.X and a.Y == b.Y and a.Z == b.Z
end
v3Meta.__unm = function(a: any): any
	return rawV3(-a.X, -a.Y, -a.Z)
end
v3Meta.__add = function(a: any, b: any): any
	if not (isV3(a) and isV3(b)) then
		arithmeticError("add", a, b)
	end
	return newV3(a.X + b.X, a.Y + b.Y, a.Z + b.Z)
end
v3Meta.__sub = function(a: any, b: any): any
	if not (isV3(a) and isV3(b)) then
		arithmeticError("sub", a, b)
	end
	return newV3(a.X - b.X, a.Y - b.Y, a.Z - b.Z)
end
v3Meta.__mul = function(a: any, b: any): any
	if type(a) == "number" then
		return newV3(a * b.X, a * b.Y, a * b.Z)
	elseif type(b) == "number" then
		return newV3(a.X * b, a.Y * b, a.Z * b)
	elseif isV3(a) and isV3(b) then
		return newV3(a.X * b.X, a.Y * b.Y, a.Z * b.Z)
	end
	return arithmeticError("mul", a, b)
end
v3Meta.__div = function(a: any, b: any): any
	if type(a) == "number" then
		return newV3(a / b.X, a / b.Y, a / b.Z)
	elseif type(b) == "number" then
		return newV3(a.X / b, a.Y / b, a.Z / b)
	elseif isV3(a) and isV3(b) then
		return newV3(a.X / b.X, a.Y / b.Y, a.Z / b.Z)
	end
	return arithmeticError("div", a, b)
end
v3Meta.__idiv = function(a: any, b: any): any
	if type(b) == "number" and isV3(a) then
		return newV3(a.X // b, a.Y // b, a.Z // b)
	elseif isV3(a) and isV3(b) then
		return newV3(a.X // b.X, a.Y // b.Y, a.Z // b.Z)
	end
	return arithmeticError("idiv", a, b)
end

function v3Methods.Dot(self: any, other: any): number
	expectV3(self, 1, "Dot")
	expectV3(other, 2, "Dot")
	return f32(self.X * other.X + self.Y * other.Y + self.Z * other.Z)
end

function v3Methods.Cross(self: any, other: any): any
	expectV3(self, 1, "Cross")
	expectV3(other, 2, "Cross")
	return newV3(
		self.Y * other.Z - self.Z * other.Y,
		self.Z * other.X - self.X * other.Z,
		self.X * other.Y - self.Y * other.X
	)
end

function v3Methods.Lerp(self: any, goal: any, alpha: any): any
	expectV3(self, 1, "Lerp")
	expectV3(goal, 2, "Lerp")
	if type(alpha) ~= "number" then
		fail(`invalid argument #3 to 'Lerp' (number expected, got {Types.typeof(alpha)})`, 2)
	end
	return newV3(
		self.X + (goal.X - self.X) * alpha,
		self.Y + (goal.Y - self.Y) * alpha,
		self.Z + (goal.Z - self.Z) * alpha
	)
end

function v3Methods.FuzzyEq(self: any, other: any, epsilon: any): boolean
	expectV3(self, 1, "FuzzyEq")
	expectV3(other, 2, "FuzzyEq")
	local eps = if type(epsilon) == "number" then epsilon else 1e-5
	return math.abs(self.X - other.X) <= eps
		and math.abs(self.Y - other.Y) <= eps
		and math.abs(self.Z - other.Z) <= eps
end

function v3Methods.Abs(self: any): any
	return rawV3(math.abs(self.X), math.abs(self.Y), math.abs(self.Z))
end

function v3Methods.Ceil(self: any): any
	return rawV3(math.ceil(self.X), math.ceil(self.Y), math.ceil(self.Z))
end

function v3Methods.Floor(self: any): any
	return rawV3(math.floor(self.X), math.floor(self.Y), math.floor(self.Z))
end

function v3Methods.Sign(self: any): any
	return rawV3(math.sign(self.X), math.sign(self.Y), math.sign(self.Z))
end

function v3Methods.Max(self: any, ...: any): any
	local x, y, z = self.X, self.Y, self.Z
	for i = 1, select("#", ...) do
		local other = expectV3((select(i, ...)), i + 1, "Max")
		x, y, z = math.max(x, other.X), math.max(y, other.Y), math.max(z, other.Z)
	end
	return rawV3(x, y, z)
end

function v3Methods.Min(self: any, ...: any): any
	local x, y, z = self.X, self.Y, self.Z
	for i = 1, select("#", ...) do
		local other = expectV3((select(i, ...)), i + 1, "Min")
		x, y, z = math.min(x, other.X), math.min(y, other.Y), math.min(z, other.Z)
	end
	return rawV3(x, y, z)
end

function v3Methods.Angle(self: any, other: any, axis: any): number
	expectV3(self, 1, "Angle")
	expectV3(other, 2, "Angle")
	local cross = v3Methods.Cross(self, other)
	local angle = math.atan2(cross.Magnitude, v3Methods.Dot(self, other))
	if axis ~= nil and v3Methods.Dot(cross, expectV3(axis, 3, "Angle")) < 0 then
		angle = -angle
	end
	return angle
end

local NORMAL_IDS: { [string]: { number } } = {
	Right = { 1, 0, 0 },
	Top = { 0, 1, 0 },
	Back = { 0, 0, 1 },
	Left = { -1, 0, 0 },
	Bottom = { 0, -1, 0 },
	Front = { 0, 0, -1 },
}
local AXES: { [string]: { number } } = { X = { 1, 0, 0 }, Y = { 0, 1, 0 }, Z = { 0, 0, 1 } }

local function fromEnum(table_: { [string]: { number } }, item: any, name: string): any
	local components: any = if Types.is(item, "EnumItem") then table_[item.Name] else nil
	if components == nil then
		fail(`invalid argument #1 to '{name}' (EnumItem expected, got {Types.typeof(item)})`, 3)
	end
	return rawV3(components[1], components[2], components[3])
end

Vector.Vector3 = table.freeze({
	new = function(x: any, y: any, z: any): any
		return newV3(expectNumber(x, 1, "new"), expectNumber(y, 2, "new"), expectNumber(z, 3, "new"))
	end,
	FromNormalId = function(item: any): any
		return fromEnum(NORMAL_IDS, item, "FromNormalId")
	end,
	FromAxis = function(item: any): any
		return fromEnum(AXES, item, "FromAxis")
	end,
	zero = rawV3(0, 0, 0),
	one = rawV3(1, 1, 1),
	xAxis = rawV3(1, 0, 0),
	yAxis = rawV3(0, 1, 0),
	zAxis = rawV3(0, 0, 1),
})

-- Vector2 ----------------------------------------------------------------------------------------------------------

local v2Methods: { [string]: any } = {}
local v2Meta: { [string]: any } = {}
local v2Lookup: any

local function rawV2(x: number, y: number): any
	local fields = setmetatable({ X = x, Y = y }, v2Lookup)
	local proxy = Types.proxy("Vector2", v2Meta)
	getmetatable(proxy).__index = fields
	return proxy
end

local function newV2(x: number, y: number): any
	return rawV2(f32(x), f32(y))
end

local function isV2(value: any): boolean
	return Types.is(value, "Vector2")
end

local function expectV2(value: any, position: number, name: string): any
	if not isV2(value) then
		fail(`invalid argument #{position} to '{name}' (Vector2 expected, got {Types.typeof(value)})`, 3)
	end
	return value
end

v2Lookup = {
	__index = function(fields: any, key: any): any
		local method = v2Methods[key]
		if method ~= nil then
			return method
		end
		if key == "Magnitude" or key == "magnitude" then
			return f32(math.sqrt(fields.X * fields.X + fields.Y * fields.Y))
		elseif key == "Unit" or key == "unit" then
			local magnitude = math.sqrt(fields.X * fields.X + fields.Y * fields.Y)
			if magnitude == 0 then
				return rawV2(0 / 0, 0 / 0)
			end
			return newV2(fields.X / magnitude, fields.Y / magnitude)
		elseif key == "x" then
			return fields.X
		elseif key == "y" then
			return fields.Y
		end
		error(`{tostring(key)} is not a valid member of Vector2`, 2)
	end,
}

v2Meta.__newindex = readOnly
v2Meta.__tostring = function(self: any): string
	return `{num(self.X)}, {num(self.Y)}`
end
v2Meta.__eq = function(a: any, b: any): boolean
	return a.X == b.X and a.Y == b.Y
end
v2Meta.__unm = function(a: any): any
	return rawV2(-a.X, -a.Y)
end
v2Meta.__add = function(a: any, b: any): any
	if not (isV2(a) and isV2(b)) then
		arithmeticError("add", a, b)
	end
	return newV2(a.X + b.X, a.Y + b.Y)
end
v2Meta.__sub = function(a: any, b: any): any
	if not (isV2(a) and isV2(b)) then
		arithmeticError("sub", a, b)
	end
	return newV2(a.X - b.X, a.Y - b.Y)
end
v2Meta.__mul = function(a: any, b: any): any
	if type(a) == "number" then
		return newV2(a * b.X, a * b.Y)
	elseif type(b) == "number" then
		return newV2(a.X * b, a.Y * b)
	elseif isV2(a) and isV2(b) then
		return newV2(a.X * b.X, a.Y * b.Y)
	end
	return arithmeticError("mul", a, b)
end
v2Meta.__div = function(a: any, b: any): any
	if type(a) == "number" then
		return newV2(a / b.X, a / b.Y)
	elseif type(b) == "number" then
		return newV2(a.X / b, a.Y / b)
	elseif isV2(a) and isV2(b) then
		return newV2(a.X / b.X, a.Y / b.Y)
	end
	return arithmeticError("div", a, b)
end
v2Meta.__idiv = function(a: any, b: any): any
	if type(b) == "number" and isV2(a) then
		return newV2(a.X // b, a.Y // b)
	elseif isV2(a) and isV2(b) then
		return newV2(a.X // b.X, a.Y // b.Y)
	end
	return arithmeticError("idiv", a, b)
end

function v2Methods.Dot(self: any, other: any): number
	expectV2(self, 1, "Dot")
	expectV2(other, 2, "Dot")
	return f32(self.X * other.X + self.Y * other.Y)
end

function v2Methods.Cross(self: any, other: any): number
	expectV2(self, 1, "Cross")
	expectV2(other, 2, "Cross")
	return f32(self.X * other.Y - self.Y * other.X)
end

function v2Methods.Lerp(self: any, goal: any, alpha: any): any
	expectV2(self, 1, "Lerp")
	expectV2(goal, 2, "Lerp")
	if type(alpha) ~= "number" then
		fail(`invalid argument #3 to 'Lerp' (number expected, got {Types.typeof(alpha)})`, 2)
	end
	return newV2(self.X + (goal.X - self.X) * alpha, self.Y + (goal.Y - self.Y) * alpha)
end

function v2Methods.FuzzyEq(self: any, other: any, epsilon: any): boolean
	expectV2(self, 1, "FuzzyEq")
	expectV2(other, 2, "FuzzyEq")
	local eps = if type(epsilon) == "number" then epsilon else 1e-5
	return math.abs(self.X - other.X) <= eps and math.abs(self.Y - other.Y) <= eps
end

function v2Methods.Abs(self: any): any
	return rawV2(math.abs(self.X), math.abs(self.Y))
end

function v2Methods.Ceil(self: any): any
	return rawV2(math.ceil(self.X), math.ceil(self.Y))
end

function v2Methods.Floor(self: any): any
	return rawV2(math.floor(self.X), math.floor(self.Y))
end

function v2Methods.Sign(self: any): any
	return rawV2(math.sign(self.X), math.sign(self.Y))
end

function v2Methods.Max(self: any, ...: any): any
	local x, y = self.X, self.Y
	for i = 1, select("#", ...) do
		local other = expectV2((select(i, ...)), i + 1, "Max")
		x, y = math.max(x, other.X), math.max(y, other.Y)
	end
	return rawV2(x, y)
end

function v2Methods.Min(self: any, ...: any): any
	local x, y = self.X, self.Y
	for i = 1, select("#", ...) do
		local other = expectV2((select(i, ...)), i + 1, "Min")
		x, y = math.min(x, other.X), math.min(y, other.Y)
	end
	return rawV2(x, y)
end

function v2Methods.Angle(self: any, other: any, isSigned: any): number
	expectV2(self, 1, "Angle")
	expectV2(other, 2, "Angle")
	local angle = math.atan2(v2Methods.Cross(self, other), v2Methods.Dot(self, other))
	return if isSigned then angle else math.abs(angle)
end

Vector.Vector2 = table.freeze({
	new = function(x: any, y: any): any
		return newV2(expectNumber(x, 1, "new"), expectNumber(y, 2, "new"))
	end,
	zero = rawV2(0, 0),
	one = rawV2(1, 1),
	xAxis = rawV2(1, 0),
	yAxis = rawV2(0, 1),
})

-- Ray --------------------------------------------------------------------------------------------------------------

local rayMethods: { [string]: any } = {}
local rayMeta: { [string]: any } = {}
local rayLookup: any

local function newRay(origin: any, direction: any): any
	local fields = setmetatable({ Origin = origin, Direction = direction }, rayLookup)
	local proxy = Types.proxy("Ray", rayMeta)
	getmetatable(proxy).__index = fields
	return proxy
end

rayLookup = {
	__index = function(fields: any, key: any): any
		local method = rayMethods[key]
		if method ~= nil then
			return method
		end
		if key == "Unit" then
			return newRay(fields.Origin, fields.Direction.Unit)
		end
		error(`{tostring(key)} is not a valid member of Ray`, 2)
	end,
}

rayMeta.__newindex = readOnly
rayMeta.__tostring = function(self: any): string
	return `\{{tostring(self.Origin)}}, \{{tostring(self.Direction)}}`
end
rayMeta.__eq = function(a: any, b: any): boolean
	return a.Origin == b.Origin and a.Direction == b.Direction
end

function rayMethods.ClosestPoint(self: any, point: any): any
	expectV3(point, 2, "ClosestPoint")
	local direction = self.Direction
	local along = math.max(0, v3Methods.Dot(point - self.Origin, direction))
	return self.Origin + direction * along
end

function rayMethods.Distance(self: any, point: any): number
	return (rayMethods.ClosestPoint(self, point) - point).Magnitude
end

Vector.Ray = table.freeze({
	new = function(origin: any, direction: any): any
		return newRay(
			if origin == nil then Vector.Vector3.zero else expectV3(origin, 1, "new"),
			if direction == nil then Vector.Vector3.zero else expectV3(direction, 2, "new")
		)
	end,
})

-- For other harness modules: construct without argument checks.
Vector.v3 = newV3
Vector.v2 = newV2
Vector.isV3 = isV3
Vector.isV2 = isV2

return Vector
