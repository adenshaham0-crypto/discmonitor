--!strict
-- CFrame: a position plus a 3x3 rotation matrix, stored row-major as the twelve numbers GetComponents returns
-- (x, y, z, R00, R01, R02, R10, R11, R12, R20, R21, R22) in fields[1..12], rounded to single precision.
-- Conventions match Roblox: RightVector, UpVector and -LookVector are the matrix columns; Angles() is Rx * Ry * Rz;
-- fromOrientation() is Ry * Rx * Rz.

local Types = require("../core/Types")
local Vector = require("./Vector")

local f32 = Types.f32
local num = Types.num
local v3 = Vector.v3
local isV3 = Vector.isV3

local methods: { [string]: any } = {}
local meta: { [string]: any } = {}
local lookup: any

type Components = { number }

local function make(c: Components): any
	for i = 1, 12 do
		c[i] = f32(c[i])
	end
	local proxy = Types.proxy("CFrame", meta)
	getmetatable(proxy).__index = setmetatable(c :: any, lookup)
	return proxy
end

local function isCFrame(value: any): boolean
	return Types.is(value, "CFrame")
end

-- The raw component array behind a CFrame (never mutated after creation).
local function parts(value: any): Components
	return getmetatable(value).__index
end

local function expectCFrame(value: any, position: number, name: string): Components
	if not isCFrame(value) then
		error(`invalid argument #{position} to '{name}' (CFrame expected, got {Types.typeof(value)})`, 3)
	end
	return parts(value)
end

local function expectV3(value: any, position: number, name: string): any
	if not isV3(value) then
		error(`invalid argument #{position} to '{name}' (Vector3 expected, got {Types.typeof(value)})`, 3)
	end
	return value
end

local function expectNumber(value: any, position: number, name: string): number
	if type(value) ~= "number" then
		error(`invalid argument #{position} to '{name}' (number expected, got {Types.typeof(value)})`, 3)
	end
	return value
end

-- Matrix helpers (plain numbers, no rounding until make) ------------------------------------------------------------

local function multiply(a: Components, b: Components): Components
	local a00, a01, a02 = a[4], a[5], a[6]
	local a10, a11, a12 = a[7], a[8], a[9]
	local a20, a21, a22 = a[10], a[11], a[12]
	local bx, by, bz = b[1], b[2], b[3]
	local b00, b01, b02 = b[4], b[5], b[6]
	local b10, b11, b12 = b[7], b[8], b[9]
	local b20, b21, b22 = b[10], b[11], b[12]
	return {
		a[1] + a00 * bx + a01 * by + a02 * bz,
		a[2] + a10 * bx + a11 * by + a12 * bz,
		a[3] + a20 * bx + a21 * by + a22 * bz,
		a00 * b00 + a01 * b10 + a02 * b20,
		a00 * b01 + a01 * b11 + a02 * b21,
		a00 * b02 + a01 * b12 + a02 * b22,
		a10 * b00 + a11 * b10 + a12 * b20,
		a10 * b01 + a11 * b11 + a12 * b21,
		a10 * b02 + a11 * b12 + a12 * b22,
		a20 * b00 + a21 * b10 + a22 * b20,
		a20 * b01 + a21 * b11 + a22 * b21,
		a20 * b02 + a21 * b12 + a22 * b22,
	}
end

local function inverse(a: Components): Components
	local x, y, z = a[1], a[2], a[3]
	-- The rotation is orthonormal, so its inverse is its transpose.
	return {
		-(a[4] * x + a[7] * y + a[10] * z),
		-(a[5] * x + a[8] * y + a[11] * z),
		-(a[6] * x + a[9] * y + a[12] * z),
		a[4],
		a[7],
		a[10],
		a[5],
		a[8],
		a[11],
		a[6],
		a[9],
		a[12],
	}
end

local function rotationX(angle: number): Components
	local c, s = math.cos(angle), math.sin(angle)
	return { 0, 0, 0, 1, 0, 0, 0, c, -s, 0, s, c }
end

local function rotationY(angle: number): Components
	local c, s = math.cos(angle), math.sin(angle)
	return { 0, 0, 0, c, 0, s, 0, 1, 0, -s, 0, c }
end

local function rotationZ(angle: number): Components
	local c, s = math.cos(angle), math.sin(angle)
	return { 0, 0, 0, c, -s, 0, s, c, 0, 0, 0, 1 }
end

local function fromQuaternion(x: number, y: number, z: number, qx: number, qy: number, qz: number, qw: number): Components
	local length = math.sqrt(qx * qx + qy * qy + qz * qz + qw * qw)
	if length == 0 then
		return { x, y, z, 1, 0, 0, 0, 1, 0, 0, 0, 1 }
	end
	qx, qy, qz, qw = qx / length, qy / length, qz / length, qw / length
	return {
		x,
		y,
		z,
		1 - 2 * (qy * qy + qz * qz),
		2 * (qx * qy - qz * qw),
		2 * (qx * qz + qy * qw),
		2 * (qx * qy + qz * qw),
		1 - 2 * (qx * qx + qz * qz),
		2 * (qy * qz - qx * qw),
		2 * (qx * qz - qy * qw),
		2 * (qy * qz + qx * qw),
		1 - 2 * (qx * qx + qy * qy),
	}
end

local function toQuaternion(a: Components): (number, number, number, number)
	local m00, m01, m02 = a[4], a[5], a[6]
	local m10, m11, m12 = a[7], a[8], a[9]
	local m20, m21, m22 = a[10], a[11], a[12]
	local trace = m00 + m11 + m22
	if trace > 0 then
		local s = math.sqrt(trace + 1) * 2
		return (m21 - m12) / s, (m02 - m20) / s, (m10 - m01) / s, s / 4
	elseif m00 > m11 and m00 > m22 then
		local s = math.sqrt(1 + m00 - m11 - m22) * 2
		return s / 4, (m01 + m10) / s, (m02 + m20) / s, (m21 - m12) / s
	elseif m11 > m22 then
		local s = math.sqrt(1 + m11 - m00 - m22) * 2
		return (m01 + m10) / s, s / 4, (m12 + m21) / s, (m02 - m20) / s
	end
	local s = math.sqrt(1 + m22 - m00 - m11) * 2
	return (m02 + m20) / s, (m12 + m21) / s, s / 4, (m10 - m01) / s
end

local function normalize(x: number, y: number, z: number): (number, number, number, number)
	local length = math.sqrt(x * x + y * y + z * z)
	if length == 0 then
		return 0, 0, 0, 0
	end
	return x / length, y / length, z / length, length
end

-- A frame at (x, y, z) whose -Z axis points along `look`.
local function looking(x: number, y: number, z: number, lx: number, ly: number, lz: number, up: any): Components
	local length
	lx, ly, lz, length = normalize(lx, ly, lz)
	if length == 0 then
		return { x, y, z, 1, 0, 0, 0, 1, 0, 0, 0, 1 }
	end
	local ux, uy, uz = up.X, up.Y, up.Z
	-- right = look x up
	local rx, ry, rz, rightLength = normalize(ly * uz - lz * uy, lz * ux - lx * uz, lx * uy - ly * ux)
	if rightLength == 0 then
		-- Looking straight along `up`: any perpendicular will do, pick the one Roblox keeps stable.
		if math.abs(lx) < 0.9 then
			rx, ry, rz = normalize(0, lz, -ly)
		else
			rx, ry, rz = normalize(-lz, 0, lx)
		end
	end
	-- up' = right x look
	local vx, vy, vz = ry * lz - rz * ly, rz * lx - rx * lz, rx * ly - ry * lx
	return { x, y, z, rx, vx, -lx, ry, vy, -ly, rz, vz, -lz }
end

local function axisAngle(ax: number, ay: number, az: number, angle: number): Components
	local length
	ax, ay, az, length = normalize(ax, ay, az)
	if length == 0 then
		return { 0, 0, 0, 1, 0, 0, 0, 1, 0, 0, 0, 1 }
	end
	local c, s = math.cos(angle), math.sin(angle)
	local t = 1 - c
	return {
		0,
		0,
		0,
		t * ax * ax + c,
		t * ax * ay - s * az,
		t * ax * az + s * ay,
		t * ax * ay + s * az,
		t * ay * ay + c,
		t * ay * az - s * ax,
		t * ax * az - s * ay,
		t * ay * az + s * ax,
		t * az * az + c,
	}
end

-- Values ------------------------------------------------------------------------------------------------------------

lookup = {
	__index = function(c: any, key: any): any
		local method = methods[key]
		if method ~= nil then
			return method
		end
		if key == "Position" or key == "p" then
			return v3(c[1], c[2], c[3])
		elseif key == "X" or key == "x" then
			return c[1]
		elseif key == "Y" or key == "y" then
			return c[2]
		elseif key == "Z" or key == "z" then
			return c[3]
		elseif key == "Rotation" then
			return make({ 0, 0, 0, c[4], c[5], c[6], c[7], c[8], c[9], c[10], c[11], c[12] })
		elseif key == "LookVector" or key == "lookVector" then
			return v3(-c[6], -c[9], -c[12])
		elseif key == "RightVector" or key == "XVector" or key == "rightVector" then
			return v3(c[4], c[7], c[10])
		elseif key == "UpVector" or key == "YVector" or key == "upVector" then
			return v3(c[5], c[8], c[11])
		elseif key == "ZVector" then
			return v3(c[6], c[9], c[12])
		end
		error(`{tostring(key)} is not a valid member of CFrame`, 2)
	end,
}

meta.__newindex = function(_self: any, key: any)
	error(`{tostring(key)} cannot be assigned to`, 2)
end
meta.__tostring = function(self: any): string
	local c = parts(self)
	local out = table.create(12)
	for i = 1, 12 do
		out[i] = num(c[i])
	end
	return table.concat(out, ", ")
end
meta.__eq = function(a: any, b: any): boolean
	local ca, cb = parts(a), parts(b)
	for i = 1, 12 do
		if ca[i] ~= cb[i] then
			return false
		end
	end
	return true
end
meta.__mul = function(a: any, b: any): any
	if not isCFrame(a) then
		error(`attempt to perform arithmetic (mul) on {Types.typeof(a)} and CFrame`, 2)
	end
	local c = parts(a)
	if isCFrame(b) then
		return make(multiply(c, parts(b)))
	elseif isV3(b) then
		local x, y, z = b.X, b.Y, b.Z
		return v3(
			c[1] + c[4] * x + c[5] * y + c[6] * z,
			c[2] + c[7] * x + c[8] * y + c[9] * z,
			c[3] + c[10] * x + c[11] * y + c[12] * z
		)
	end
	error(`attempt to perform arithmetic (mul) on CFrame and {Types.typeof(b)}`, 2)
end
meta.__add = function(a: any, b: any): any
	if not (isCFrame(a) and isV3(b)) then
		error(`attempt to perform arithmetic (add) on {Types.typeof(a)} and {Types.typeof(b)}`, 2)
	end
	local c = table.clone(parts(a))
	c[1], c[2], c[3] = c[1] + b.X, c[2] + b.Y, c[3] + b.Z
	return make(c)
end
meta.__sub = function(a: any, b: any): any
	if not (isCFrame(a) and isV3(b)) then
		error(`attempt to perform arithmetic (sub) on {Types.typeof(a)} and {Types.typeof(b)}`, 2)
	end
	local c = table.clone(parts(a))
	c[1], c[2], c[3] = c[1] - b.X, c[2] - b.Y, c[3] - b.Z
	return make(c)
end

function methods.Inverse(self: any): any
	return make(inverse(expectCFrame(self, 1, "Inverse")))
end

function methods.Lerp(self: any, goal: any, alpha: any): any
	local a = expectCFrame(self, 1, "Lerp")
	local b = expectCFrame(goal, 2, "Lerp")
	local t = expectNumber(alpha, 3, "Lerp")
	local ax, ay, az, aw = toQuaternion(a)
	local bx, by, bz, bw = toQuaternion(b)
	local dot = ax * bx + ay * by + az * bz + aw * bw
	if dot < 0 then
		-- Take the short way round.
		bx, by, bz, bw, dot = -bx, -by, -bz, -bw, -dot
	end
	local scaleA, scaleB
	if dot > 0.9995 then
		scaleA, scaleB = 1 - t, t
	else
		local theta = math.acos(dot)
		local sinTheta = math.sin(theta)
		scaleA, scaleB = math.sin((1 - t) * theta) / sinTheta, math.sin(t * theta) / sinTheta
	end
	return make(
		fromQuaternion(
			a[1] + (b[1] - a[1]) * t,
			a[2] + (b[2] - a[2]) * t,
			a[3] + (b[3] - a[3]) * t,
			ax * scaleA + bx * scaleB,
			ay * scaleA + by * scaleB,
			az * scaleA + bz * scaleB,
			aw * scaleA + bw * scaleB
		)
	)
end

function methods.ToWorldSpace(self: any, ...: any): ...any
	local a = expectCFrame(self, 1, "ToWorldSpace")
	local results = table.pack(...)
	for i = 1, results.n do
		results[i] = make(multiply(a, expectCFrame(results[i], i + 1, "ToWorldSpace")))
	end
	return table.unpack(results, 1, results.n)
end

function methods.ToObjectSpace(self: any, ...: any): ...any
	local a = inverse(expectCFrame(self, 1, "ToObjectSpace"))
	local results = table.pack(...)
	for i = 1, results.n do
		results[i] = make(multiply(a, expectCFrame(results[i], i + 1, "ToObjectSpace")))
	end
	return table.unpack(results, 1, results.n)
end

function methods.PointToWorldSpace(self: any, ...: any): ...any
	expectCFrame(self, 1, "PointToWorldSpace")
	local results = table.pack(...)
	for i = 1, results.n do
		results[i] = self * expectV3(results[i], i + 1, "PointToWorldSpace")
	end
	return table.unpack(results, 1, results.n)
end

function methods.PointToObjectSpace(self: any, ...: any): ...any
	local inverted = make(inverse(expectCFrame(self, 1, "PointToObjectSpace")))
	local results = table.pack(...)
	for i = 1, results.n do
		results[i] = inverted * expectV3(results[i], i + 1, "PointToObjectSpace")
	end
	return table.unpack(results, 1, results.n)
end

function methods.VectorToWorldSpace(self: any, ...: any): ...any
	local c = expectCFrame(self, 1, "VectorToWorldSpace")
	local results = table.pack(...)
	for i = 1, results.n do
		local v = expectV3(results[i], i + 1, "VectorToWorldSpace")
		local x, y, z = v.X, v.Y, v.Z
		results[i] = v3(c[4] * x + c[5] * y + c[6] * z, c[7] * x + c[8] * y + c[9] * z, c[10] * x + c[11] * y + c[12] * z)
	end
	return table.unpack(results, 1, results.n)
end

function methods.VectorToObjectSpace(self: any, ...: any): ...any
	local c = expectCFrame(self, 1, "VectorToObjectSpace")
	local results = table.pack(...)
	for i = 1, results.n do
		local v = expectV3(results[i], i + 1, "VectorToObjectSpace")
		local x, y, z = v.X, v.Y, v.Z
		results[i] = v3(c[4] * x + c[7] * y + c[10] * z, c[5] * x + c[8] * y + c[11] * z, c[6] * x + c[9] * y + c[12] * z)
	end
	return table.unpack(results, 1, results.n)
end

function methods.GetComponents(self: any): ...number
	return table.unpack(expectCFrame(self, 1, "GetComponents"), 1, 12)
end
methods.components = methods.GetComponents

function methods.ToEulerAnglesXYZ(self: any): (number, number, number)
	local c = expectCFrame(self, 1, "ToEulerAnglesXYZ")
	local sinY = math.clamp(c[6], -1, 1)
	if math.abs(sinY) > 0.99999 then
		-- Gimbal lock: Z is folded into X.
		return math.atan2(c[11], c[8]), math.asin(sinY), 0
	end
	return math.atan2(-c[9], c[12]), math.asin(sinY), math.atan2(-c[5], c[4])
end
methods.ToEulerAngles = methods.ToEulerAnglesXYZ

function methods.ToEulerAnglesYXZ(self: any): (number, number, number)
	local c = expectCFrame(self, 1, "ToEulerAnglesYXZ")
	local sinX = math.clamp(-c[9], -1, 1)
	if math.abs(sinX) > 0.99999 then
		return math.asin(sinX), math.atan2(-c[10], c[4]), 0
	end
	return math.asin(sinX), math.atan2(c[6], c[12]), math.atan2(c[7], c[8])
end
methods.ToOrientation = methods.ToEulerAnglesYXZ

function methods.ToAxisAngle(self: any): (any, number)
	local x, y, z, w = toQuaternion(expectCFrame(self, 1, "ToAxisAngle"))
	local sinHalf = math.sqrt(x * x + y * y + z * z)
	if sinHalf < 1e-9 then
		return v3(1, 0, 0), 0
	end
	return v3(x / sinHalf, y / sinHalf, z / sinHalf), 2 * math.atan2(sinHalf, w)
end

function methods.Orthonormalize(self: any): any
	local c = expectCFrame(self, 1, "Orthonormalize")
	local rx, ry, rz = normalize(c[4], c[7], c[10])
	local ux, uy, uz = c[5], c[8], c[11]
	local dot = ux * rx + uy * ry + uz * rz
	ux, uy, uz = normalize(ux - dot * rx, uy - dot * ry, uz - dot * rz)
	local bx, by, bz = ry * uz - rz * uy, rz * ux - rx * uz, rx * uy - ry * ux
	return make({ c[1], c[2], c[3], rx, ux, bx, ry, uy, by, rz, uz, bz })
end

function methods.FuzzyEq(self: any, other: any, epsilon: any): boolean
	local a = expectCFrame(self, 1, "FuzzyEq")
	local b = expectCFrame(other, 2, "FuzzyEq")
	local eps = if type(epsilon) == "number" then epsilon else 1e-5
	for i = 1, 12 do
		if math.abs(a[i] - b[i]) > eps then
			return false
		end
	end
	return true
end

function methods.AngleBetween(self: any, other: any): number
	local a = expectCFrame(self, 1, "AngleBetween")
	local b = expectCFrame(other, 2, "AngleBetween")
	local relative = multiply(inverse(a), b)
	local trace = relative[4] + relative[8] + relative[12]
	return math.acos(math.clamp((trace - 1) / 2, -1, 1))
end

-- Constructors -----------------------------------------------------------------------------------------------------

local identity = make({ 0, 0, 0, 1, 0, 0, 0, 1, 0, 0, 0, 1 })

local function eulerXYZ(rx: number, ry: number, rz: number): Components
	return multiply(multiply(rotationX(rx), rotationY(ry)), rotationZ(rz))
end

local function eulerYXZ(rx: number, ry: number, rz: number): Components
	return multiply(multiply(rotationY(ry), rotationX(rx)), rotationZ(rz))
end

local ROTATION_ORDERS: { [string]: { string } } = {
	XYZ = { "X", "Y", "Z" },
	XZY = { "X", "Z", "Y" },
	YZX = { "Y", "Z", "X" },
	YXZ = { "Y", "X", "Z" },
	ZXY = { "Z", "X", "Y" },
	ZYX = { "Z", "Y", "X" },
}

local constructors: { [string]: any } = {}

function constructors.new(...: any): any
	local count = select("#", ...)
	if count == 0 then
		return identity
	end
	local first, second = ...
	if isV3(first) then
		if count == 1 then
			return make({ first.X, first.Y, first.Z, 1, 0, 0, 0, 1, 0, 0, 0, 1 })
		end
		local target = expectV3(second, 2, "new")
		return make(
			looking(
				first.X,
				first.Y,
				first.Z,
				target.X - first.X,
				target.Y - first.Y,
				target.Z - first.Z,
				Vector.Vector3.yAxis
			)
		)
	end
	local values = { ... }
	for i = 1, count do
		expectNumber(values[i], i, "new")
	end
	if count == 3 then
		return make({ values[1], values[2], values[3], 1, 0, 0, 0, 1, 0, 0, 0, 1 })
	elseif count == 7 then
		return make(fromQuaternion(values[1], values[2], values[3], values[4], values[5], values[6], values[7]))
	elseif count == 12 then
		return make(values)
	end
	error("Invalid number of arguments: " .. count, 2)
end

function constructors.Angles(rx: any, ry: any, rz: any): any
	return make(
		eulerXYZ(expectNumber(rx, 1, "Angles"), expectNumber(ry, 2, "Angles"), expectNumber(rz, 3, "Angles"))
	)
end
constructors.fromEulerAnglesXYZ = constructors.Angles

function constructors.fromEulerAnglesYXZ(rx: any, ry: any, rz: any): any
	return make(
		eulerYXZ(
			expectNumber(rx, 1, "fromEulerAnglesYXZ"),
			expectNumber(ry, 2, "fromEulerAnglesYXZ"),
			expectNumber(rz, 3, "fromEulerAnglesYXZ")
		)
	)
end
constructors.fromOrientation = constructors.fromEulerAnglesYXZ

function constructors.fromEulerAngles(rx: any, ry: any, rz: any, order: any): any
	local angles = {
		X = expectNumber(rx, 1, "fromEulerAngles"),
		Y = expectNumber(ry, 2, "fromEulerAngles"),
		Z = expectNumber(rz, 3, "fromEulerAngles"),
	}
	local axes = ROTATION_ORDERS[if order == nil then "XYZ" else order.Name]
	local rotations = { X = rotationX, Y = rotationY, Z = rotationZ }
	local result = rotations[axes[1]](angles[axes[1]])
	result = multiply(result, rotations[axes[2]](angles[axes[2]]))
	result = multiply(result, rotations[axes[3]](angles[axes[3]]))
	return make(result)
end

function constructors.lookAt(at: any, target: any, up: any): any
	expectV3(at, 1, "lookAt")
	expectV3(target, 2, "lookAt")
	return make(
		looking(
			at.X,
			at.Y,
			at.Z,
			target.X - at.X,
			target.Y - at.Y,
			target.Z - at.Z,
			if up == nil then Vector.Vector3.yAxis else expectV3(up, 3, "lookAt")
		)
	)
end

function constructors.lookAlong(at: any, direction: any, up: any): any
	expectV3(at, 1, "lookAlong")
	expectV3(direction, 2, "lookAlong")
	return make(
		looking(
			at.X,
			at.Y,
			at.Z,
			direction.X,
			direction.Y,
			direction.Z,
			if up == nil then Vector.Vector3.yAxis else expectV3(up, 3, "lookAlong")
		)
	)
end

function constructors.fromMatrix(position: any, vx: any, vy: any, vz: any): any
	expectV3(position, 1, "fromMatrix")
	expectV3(vx, 2, "fromMatrix")
	expectV3(vy, 3, "fromMatrix")
	if vz == nil then
		vz = vx:Cross(vy).Unit
	else
		expectV3(vz, 4, "fromMatrix")
	end
	return make({ position.X, position.Y, position.Z, vx.X, vy.X, vz.X, vx.Y, vy.Y, vz.Y, vx.Z, vy.Z, vz.Z })
end

function constructors.fromAxisAngle(axis: any, angle: any): any
	expectV3(axis, 1, "fromAxisAngle")
	return make(axisAngle(axis.X, axis.Y, axis.Z, expectNumber(angle, 2, "fromAxisAngle")))
end

function constructors.fromRotationBetweenVectors(from: any, to: any): any
	expectV3(from, 1, "fromRotationBetweenVectors")
	expectV3(to, 2, "fromRotationBetweenVectors")
	local a, b = from.Unit, to.Unit
	local dot = a:Dot(b)
	if dot > 0.99999 then
		return identity
	elseif dot < -0.99999 then
		-- Opposite vectors: half a turn about any perpendicular axis.
		local axis = a:Cross(Vector.Vector3.xAxis)
		if axis.Magnitude < 1e-3 then
			axis = a:Cross(Vector.Vector3.yAxis)
		end
		return make(axisAngle(axis.X, axis.Y, axis.Z, math.pi))
	end
	local axis = a:Cross(b)
	return make(axisAngle(axis.X, axis.Y, axis.Z, math.acos(dot)))
end

constructors.identity = identity

local CFrame = {}

CFrame.CFrame = table.freeze(constructors)
CFrame.is = isCFrame
CFrame.parts = parts
-- Builds a CFrame from twelve components without argument checks.
function CFrame.fromComponents(c: Components): any
	return make(c)
end

return CFrame
