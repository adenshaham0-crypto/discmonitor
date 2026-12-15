--!strict
-- UDim, UDim2, Rect, NumberRange, NumberSequenceKeypoint and NumberSequence.

local Types = require("../core/Types")
local Vector = require("./Vector")

local f32 = Types.f32
local num = Types.num

local Dim = {}

local function expectNumber(value: any, position: number, name: string, default: number?): number
	if value == nil and default ~= nil then
		return default
	end
	if type(value) ~= "number" then
		error(`invalid argument #{position} to '{name}' (number expected, got {Types.typeof(value)})`, 3)
	end
	return value
end

-- UDim -------------------------------------------------------------------------------------------------------------

local makeUDim: (fields: { [string]: any }) -> any

local function newUDim(scale: number, offset: number): any
	-- Offsets are whole pixels in Roblox (int32); scale is a float.
	return makeUDim({ Scale = f32(scale), Offset = if offset >= 0 then math.floor(offset) else math.ceil(offset) })
end

local function isUDim(value: any): boolean
	return Types.is(value, "UDim")
end

makeUDim = Types.record("UDim", {
	fields = { "Scale", "Offset" },
	ops = {
		__add = function(a: any, b: any): any
			if not (isUDim(a) and isUDim(b)) then
				error(`attempt to perform arithmetic (add) on {Types.typeof(a)} and {Types.typeof(b)}`, 2)
			end
			return newUDim(a.Scale + b.Scale, a.Offset + b.Offset)
		end,
		__sub = function(a: any, b: any): any
			if not (isUDim(a) and isUDim(b)) then
				error(`attempt to perform arithmetic (sub) on {Types.typeof(a)} and {Types.typeof(b)}`, 2)
			end
			return newUDim(a.Scale - b.Scale, a.Offset - b.Offset)
		end,
		__unm = function(a: any): any
			return newUDim(-a.Scale, -a.Offset)
		end,
	},
})

Dim.UDim = table.freeze({
	new = function(scale: any, offset: any): any
		return newUDim(expectNumber(scale, 1, "new", 0), expectNumber(offset, 2, "new", 0))
	end,
})

-- UDim2 ------------------------------------------------------------------------------------------------------------

local makeUDim2: (fields: { [string]: any }) -> any
local udim2Methods: { [string]: any } = {}

local function newUDim2(xScale: number, xOffset: number, yScale: number, yOffset: number): any
	return makeUDim2({ X = newUDim(xScale, xOffset), Y = newUDim(yScale, yOffset) })
end

local function isUDim2(value: any): boolean
	return Types.is(value, "UDim2")
end

function udim2Methods.Lerp(self: any, goal: any, alpha: any): any
	if not isUDim2(goal) then
		error(`invalid argument #1 to 'Lerp' (UDim2 expected, got {Types.typeof(goal)})`, 2)
	end
	local t = expectNumber(alpha, 2, "Lerp")
	local function mix(a: number, b: number): number
		return a + (b - a) * t
	end
	return newUDim2(
		mix(self.X.Scale, goal.X.Scale),
		mix(self.X.Offset, goal.X.Offset),
		mix(self.Y.Scale, goal.Y.Scale),
		mix(self.Y.Offset, goal.Y.Offset)
	)
end

makeUDim2 = Types.record("UDim2", {
	fields = { "X", "Y" },
	methods = udim2Methods,
	tostring = function(self: any): string
		return `\{{num(self.X.Scale)}, {num(self.X.Offset)}}, \{{num(self.Y.Scale)}, {num(self.Y.Offset)}}`
	end,
	derive = function(fields: any, key: any): any
		if key == "Width" then
			return fields.X
		elseif key == "Height" then
			return fields.Y
		end
		return nil
	end,
	ops = {
		__add = function(a: any, b: any): any
			if not (isUDim2(a) and isUDim2(b)) then
				error(`attempt to perform arithmetic (add) on {Types.typeof(a)} and {Types.typeof(b)}`, 2)
			end
			return makeUDim2({ X = a.X + b.X, Y = a.Y + b.Y })
		end,
		__sub = function(a: any, b: any): any
			if not (isUDim2(a) and isUDim2(b)) then
				error(`attempt to perform arithmetic (sub) on {Types.typeof(a)} and {Types.typeof(b)}`, 2)
			end
			return makeUDim2({ X = a.X - b.X, Y = a.Y - b.Y })
		end,
		__unm = function(a: any): any
			return makeUDim2({ X = -a.X, Y = -a.Y })
		end,
	},
})

Dim.UDim2 = table.freeze({
	new = function(a: any, b: any, c: any, d: any): any
		if isUDim(a) then
			if not isUDim(b) then
				error(`invalid argument #2 to 'new' (UDim expected, got {Types.typeof(b)})`, 2)
			end
			return makeUDim2({ X = a, Y = b })
		end
		return newUDim2(
			expectNumber(a, 1, "new", 0),
			expectNumber(b, 2, "new", 0),
			expectNumber(c, 3, "new", 0),
			expectNumber(d, 4, "new", 0)
		)
	end,
	fromScale = function(x: any, y: any): any
		return newUDim2(expectNumber(x, 1, "fromScale"), 0, expectNumber(y, 2, "fromScale"), 0)
	end,
	fromOffset = function(x: any, y: any): any
		return newUDim2(0, expectNumber(x, 1, "fromOffset"), 0, expectNumber(y, 2, "fromOffset"))
	end,
})

-- Rect -------------------------------------------------------------------------------------------------------------

local makeRect = Types.record("Rect", {
	fields = { "Min", "Max" },
	derive = function(fields: any, key: any): any
		if key == "Width" then
			return fields.Max.X - fields.Min.X
		elseif key == "Height" then
			return fields.Max.Y - fields.Min.Y
		end
		return nil
	end,
})

Dim.Rect = table.freeze({
	new = function(a: any, b: any, c: any, d: any): any
		if a == nil then
			return makeRect({ Min = Vector.Vector2.zero, Max = Vector.Vector2.zero })
		elseif Vector.isV2(a) then
			if not Vector.isV2(b) then
				error(`invalid argument #2 to 'new' (Vector2 expected, got {Types.typeof(b)})`, 2)
			end
			return makeRect({ Min = a, Max = b })
		end
		return makeRect({
			Min = Vector.v2(expectNumber(a, 1, "new"), expectNumber(b, 2, "new")),
			Max = Vector.v2(expectNumber(c, 3, "new"), expectNumber(d, 4, "new")),
		})
	end,
})

-- NumberRange ------------------------------------------------------------------------------------------------------

local makeNumberRange = Types.record("NumberRange", { fields = { "Min", "Max" } })

Dim.NumberRange = table.freeze({
	new = function(min: any, max: any): any
		local low = expectNumber(min, 1, "new")
		local high = expectNumber(max, 2, "new", low)
		if low > high then
			error("NumberRange: invalid range", 2)
		end
		return makeNumberRange({ Min = f32(low), Max = f32(high) })
	end,
})

-- NumberSequence ---------------------------------------------------------------------------------------------------

local makeNumberKeypoint = Types.record("NumberSequenceKeypoint", { fields = { "Time", "Value", "Envelope" } })

local function newNumberKeypoint(time: any, value: any, envelope: any): any
	return makeNumberKeypoint({
		Time = f32(expectNumber(time, 1, "new")),
		Value = f32(expectNumber(value, 2, "new")),
		Envelope = f32(expectNumber(envelope, 3, "new", 0)),
	})
end

Dim.NumberSequenceKeypoint = table.freeze({
	new = function(time: any, value: any, envelope: any): any
		return newNumberKeypoint(time, value, envelope)
	end,
})

local makeNumberSequence = Types.record("NumberSequence", {
	fields = {},
	tostring = function(self: any): string
		local out = {}
		for _, keypoint in self.Keypoints do
			table.insert(out, `{num(keypoint.Time)} {num(keypoint.Value)} {num(keypoint.Envelope)}`)
		end
		return table.concat(out, " ")
	end,
	ops = {
		__eq = function(a: any, b: any): boolean
			local left, right = a.Keypoints, b.Keypoints
			if #left ~= #right then
				return false
			end
			for i, keypoint in left do
				if keypoint ~= right[i] then
					return false
				end
			end
			return true
		end,
	},
})

Dim.NumberSequence = table.freeze({
	new = function(first: any, second: any): any
		local keypoints: { any }
		if type(first) == "number" then
			keypoints = {
				newNumberKeypoint(0, first, 0),
				newNumberKeypoint(1, if second == nil then first else expectNumber(second, 2, "new"), 0),
			}
		elseif type(first) == "table" then
			if #first < 2 then
				error("NumberSequence: requires at least 2 keypoints", 2)
			end
			keypoints = table.clone(first)
			for i, keypoint in keypoints do
				if not Types.is(keypoint, "NumberSequenceKeypoint") then
					error(`NumberSequence.new: entry #{i} is not a NumberSequenceKeypoint`, 2)
				elseif i > 1 and keypoint.Time < keypoints[i - 1].Time then
					error("NumberSequence: all keypoints must be ordered by time", 2)
				end
			end
			if keypoints[1].Time ~= 0 or keypoints[#keypoints].Time ~= 1 then
				error("NumberSequence must start at time=0.0 and end at time=1.0", 2)
			end
		else
			error(`invalid argument #1 to 'new' (number or table expected, got {Types.typeof(first)})`, 2)
		end
		return makeNumberSequence({ Keypoints = table.freeze(keypoints) })
	end,
})

Dim.udim = newUDim
Dim.udim2 = newUDim2
Dim.isUDim = isUDim
Dim.isUDim2 = isUDim2

return Dim
