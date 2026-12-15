--!strict
-- TweenInfo datatype (Lune does not provide one).  Immutable, compared by value, typeof() == "TweenInfo".

local Enums = require("../core/Enums")
local Types = require("../core/Types")

local TweenInfo = {}

local states = setmetatable({}, { __mode = "k" })

local FIELDS = { "Time", "EasingStyle", "EasingDirection", "RepeatCount", "Reverses", "DelayTime" }

local meta = {
	__index = function(self, key)
		local state = states[self]
		local value = state[key]
		if value == nil then
			error(`{tostring(key)} is not a valid member of TweenInfo`, 2)
		end
		return value
	end,
	__newindex = function(_, key)
		error(`{tostring(key)} cannot be assigned to`, 2)
	end,
	__eq = function(a, b)
		local left, right = states[a], states[b]
		if left == nil or right == nil then
			return false
		end
		for _, field in FIELDS do
			if left[field] ~= right[field] then
				return false
			end
		end
		return true
	end,
	__tostring = function(self)
		local state = states[self]
		return `Time:{state.Time} DelayTime:{state.DelayTime} RepeatCount:{state.RepeatCount} Reverses:{if state.Reverses
			then "True"
			else "False"} EasingDirection:{state.EasingDirection.Name} EasingStyle:{state.EasingStyle.Name}`
	end,
}

local function expectNumber(value: any, default: number, position: string, what: string): number
	if value == nil then
		return default
	end
	if type(value) ~= "number" then
		error(`TweenInfo.new {position} argument expects a number for {what}.`, 3)
	end
	return value
end

local function expectEnum(value: any, default: any, enumName: string, position: string): any
	if value == nil then
		return default
	end
	if not Enums.isItem(value) or Enums.typeNameOf(value) ~= enumName then
		error(`TweenInfo.new {position} argument expects an Enum.{enumName} input.`, 3)
	end
	return value
end

function TweenInfo.new(time, easingStyle, easingDirection, repeatCount, reverses, delayTime)
	local state = {
		Time = expectNumber(time, 1, "first", "time"),
		EasingStyle = expectEnum(easingStyle, Enums.root.EasingStyle.Quad, "EasingStyle", "second"),
		EasingDirection = expectEnum(easingDirection, Enums.root.EasingDirection.Out, "EasingDirection", "third"),
		RepeatCount = expectNumber(repeatCount, 0, "fourth", "repeat count"),
		Reverses = false,
		DelayTime = expectNumber(delayTime, 0, "sixth", "delay time"),
	}
	if reverses ~= nil then
		if type(reverses) ~= "boolean" then
			error("TweenInfo.new fifth argument expects a bool for reverses.", 2)
		end
		state.Reverses = reverses
	end
	local proxy = Types.proxy("TweenInfo", meta)
	states[proxy] = state
	return proxy
end

function TweenInfo.is(value: any): boolean
	return states[value] ~= nil
end

return TweenInfo
