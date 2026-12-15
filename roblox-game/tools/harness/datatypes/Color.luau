--!strict
-- Color3, ColorSequenceKeypoint, ColorSequence and a small BrickColor.

local Types = require("../core/Types")

local f32 = Types.f32
local num = Types.num

local Color = {}

local function expectNumber(value: any, position: number, name: string, default: number?): number
	if value == nil and default ~= nil then
		return default
	end
	if type(value) ~= "number" then
		error(`invalid argument #{position} to '{name}' (number expected, got {Types.typeof(value)})`, 3)
	end
	return value
end

-- Color3 -----------------------------------------------------------------------------------------------------------

local color3Methods: { [string]: any } = {}
local makeColor3: (fields: { [string]: any }) -> any

local function newColor3(r: number, g: number, b: number): any
	return makeColor3({ R = f32(r), G = f32(g), B = f32(b) })
end

local function isColor3(value: any): boolean
	return Types.is(value, "Color3")
end

local function toHSV(r: number, g: number, b: number): (number, number, number)
	local max, min = math.max(r, g, b), math.min(r, g, b)
	local delta = max - min
	local hue = 0
	if delta > 0 then
		if max == r then
			hue = ((g - b) / delta) % 6
		elseif max == g then
			hue = (b - r) / delta + 2
		else
			hue = (r - g) / delta + 4
		end
		hue /= 6
	end
	return hue, if max == 0 then 0 else delta / max, max
end

local function fromHSV(h: number, s: number, v: number): (number, number, number)
	local sector = (h % 1) * 6
	local index = math.floor(sector)
	local fraction = sector - index
	local p, q, t = v * (1 - s), v * (1 - s * fraction), v * (1 - s * (1 - fraction))
	if index == 0 then
		return v, t, p
	elseif index == 1 then
		return q, v, p
	elseif index == 2 then
		return p, v, t
	elseif index == 3 then
		return p, q, v
	elseif index == 4 then
		return t, p, v
	end
	return v, p, q
end

function color3Methods.Lerp(self: any, goal: any, alpha: any): any
	if not isColor3(goal) then
		error(`invalid argument #1 to 'Lerp' (Color3 expected, got {Types.typeof(goal)})`, 2)
	end
	local t = expectNumber(alpha, 2, "Lerp")
	return newColor3(self.R + (goal.R - self.R) * t, self.G + (goal.G - self.G) * t, self.B + (goal.B - self.B) * t)
end

function color3Methods.ToHSV(self: any): (number, number, number)
	return toHSV(self.R, self.G, self.B)
end

function color3Methods.ToHex(self: any): string
	local function channel(value: number): number
		return math.clamp(math.floor(value * 255 + 0.5), 0, 255)
	end
	return string.format("%02x%02x%02x", channel(self.R), channel(self.G), channel(self.B))
end

makeColor3 = Types.record("Color3", {
	fields = { "R", "G", "B" },
	methods = color3Methods,
	derive = function(fields: any, key: any): any
		if key == "r" then
			return fields.R
		elseif key == "g" then
			return fields.G
		elseif key == "b" then
			return fields.B
		end
		return nil
	end,
})

Color.Color3 = table.freeze({
	new = function(r: any, g: any, b: any): any
		return newColor3(expectNumber(r, 1, "new", 0), expectNumber(g, 2, "new", 0), expectNumber(b, 3, "new", 0))
	end,
	fromRGB = function(r: any, g: any, b: any): any
		return newColor3(
			expectNumber(r, 1, "fromRGB", 0) / 255,
			expectNumber(g, 2, "fromRGB", 0) / 255,
			expectNumber(b, 3, "fromRGB", 0) / 255
		)
	end,
	fromHSV = function(h: any, s: any, v: any): any
		return newColor3(
			fromHSV(expectNumber(h, 1, "fromHSV"), expectNumber(s, 2, "fromHSV"), expectNumber(v, 3, "fromHSV"))
		)
	end,
	fromHex = function(hex: any): any
		if type(hex) ~= "string" then
			error(`invalid argument #1 to 'fromHex' (string expected, got {Types.typeof(hex)})`, 2)
		end
		local digits = string.gsub(hex, "^#", "")
		if #digits == 3 then
			digits = string.gsub(digits, ".", "%0%0")
		end
		local r, g, b = string.match(digits, "^(%x%x)(%x%x)(%x%x)$")
		if r == nil then
			error("Unable to convert characters to hex value", 2)
		end
		return newColor3(
			(tonumber(r, 16) :: number) / 255,
			(tonumber(g, 16) :: number) / 255,
			(tonumber(b, 16) :: number) / 255
		)
	end,
	toHSV = function(color: any): (number, number, number)
		return toHSV(color.R, color.G, color.B)
	end,
})

-- ColorSequence ----------------------------------------------------------------------------------------------------

local makeColorKeypoint = Types.record("ColorSequenceKeypoint", { fields = { "Time", "Value" } })

local function newColorKeypoint(time: any, value: any): any
	if not isColor3(value) then
		error(`invalid argument #2 to 'new' (Color3 expected, got {Types.typeof(value)})`, 3)
	end
	return makeColorKeypoint({ Time = f32(expectNumber(time, 1, "new")), Value = value })
end

Color.ColorSequenceKeypoint = table.freeze({
	new = function(time: any, value: any): any
		return newColorKeypoint(time, value)
	end,
})

local makeColorSequence = Types.record("ColorSequence", {
	fields = {},
	tostring = function(self: any): string
		local out = {}
		for _, keypoint in self.Keypoints do
			table.insert(out, `{num(keypoint.Time)} {tostring(keypoint.Value)} 0`)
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

Color.ColorSequence = table.freeze({
	new = function(first: any, second: any): any
		local keypoints: { any }
		if isColor3(first) then
			keypoints = { newColorKeypoint(0, first), newColorKeypoint(1, if second == nil then first else second) }
		elseif type(first) == "table" then
			if #first < 2 then
				error("ColorSequence: requires at least 2 keypoints", 2)
			end
			keypoints = table.clone(first)
			for i, keypoint in keypoints do
				if not Types.is(keypoint, "ColorSequenceKeypoint") then
					error(`ColorSequence.new: entry #{i} is not a ColorSequenceKeypoint`, 2)
				elseif i > 1 and keypoint.Time < keypoints[i - 1].Time then
					error("ColorSequence: all keypoints must be ordered by time", 2)
				end
			end
			if keypoints[1].Time ~= 0 or keypoints[#keypoints].Time ~= 1 then
				error("ColorSequence must start at time=0.0 and end at time=1.0", 2)
			end
		else
			error(`invalid argument #1 to 'new' (Color3 or table expected, got {Types.typeof(first)})`, 2)
		end
		return makeColorSequence({ Keypoints = table.freeze(keypoints) })
	end,
})

-- BrickColor -------------------------------------------------------------------------------------------------------
-- Only the palette entries that code is likely to name. Unknown names fall back to "Medium stone grey", as in Roblox.

local PALETTE: { { any } } = {
	{ 1, "White", 242, 243, 243 },
	{ 5, "Brick yellow", 215, 197, 154 },
	{ 18, "Nougat", 204, 142, 105 },
	{ 21, "Bright red", 196, 40, 28 },
	{ 23, "Bright blue", 13, 105, 172 },
	{ 24, "Bright yellow", 245, 205, 48 },
	{ 26, "Black", 27, 42, 53 },
	{ 28, "Dark green", 40, 127, 71 },
	{ 37, "Bright green", 75, 151, 75 },
	{ 38, "Dark orange", 160, 95, 53 },
	{ 45, "Light blue", 180, 210, 228 },
	{ 101, "Medium red", 218, 134, 122 },
	{ 102, "Medium blue", 110, 153, 202 },
	{ 104, "Bright violet", 107, 50, 124 },
	{ 106, "Bright orange", 218, 133, 65 },
	{ 119, "Br. yellowish green", 164, 189, 71 },
	{ 135, "Sand blue", 116, 134, 157 },
	{ 141, "Earth green", 39, 70, 45 },
	{ 151, "Sand green", 120, 144, 130 },
	{ 153, "Sand red", 149, 121, 119 },
	{ 192, "Reddish brown", 105, 64, 40 },
	{ 194, "Medium stone grey", 163, 162, 165 },
	{ 199, "Dark stone grey", 99, 95, 98 },
	{ 208, "Light stone grey", 229, 228, 223 },
	{ 226, "Cool yellow", 253, 234, 141 },
	{ 1001, "Institutional white", 248, 248, 248 },
	{ 1002, "Mid gray", 205, 205, 205 },
	{ 1003, "Really black", 17, 17, 17 },
	{ 1004, "Really red", 255, 0, 0 },
	{ 1009, "New Yeller", 255, 255, 0 },
	{ 1010, "Really blue", 0, 0, 255 },
	{ 1020, "Lime green", 0, 255, 0 },
	{ 1032, "Hot pink", 255, 0, 191 },
}

local makeBrickColor = Types.record("BrickColor", {
	fields = { "Number" },
	tostring = function(self: any): string
		return self.Name
	end,
	derive = function(fields: any, key: any): any
		if key == "r" then
			return fields.Color.R
		elseif key == "g" then
			return fields.Color.G
		elseif key == "b" then
			return fields.Color.B
		end
		return nil
	end,
})

local brickByName: { [string]: any } = {}
local brickByNumber: { [number]: any } = {}
local brickList: { any } = {}
for _, entry in PALETTE do
	local brick = makeBrickColor({
		Number = entry[1],
		Name = entry[2],
		Color = newColor3(entry[3] / 255, entry[4] / 255, entry[5] / 255),
	})
	brickByName[entry[2]] = brick
	brickByNumber[entry[1]] = brick
	table.insert(brickList, brick)
end

local function closestBrick(r: number, g: number, b: number): any
	local best, bestDistance = brickList[1], math.huge
	for _, brick in brickList do
		local color = brick.Color
		local distance = (color.R - r) ^ 2 + (color.G - g) ^ 2 + (color.B - b) ^ 2
		if distance < bestDistance then
			best, bestDistance = brick, distance
		end
	end
	return best
end

local brickConstructors: { [string]: any } = {
	new = function(first: any, g: any, b: any): any
		if type(first) == "string" then
			return brickByName[first] or brickByName["Medium stone grey"]
		elseif isColor3(first) then
			return closestBrick(first.R, first.G, first.B)
		elseif type(first) == "number" and g ~= nil then
			return closestBrick(first, g, b)
		elseif type(first) == "number" then
			return brickByNumber[first] or brickByName["Medium stone grey"]
		end
		error(`invalid argument #1 to 'new' (string, number or Color3 expected, got {Types.typeof(first)})`, 2)
	end,
	palette = function(index: any): any
		return brickList[(index % #brickList) + 1]
	end,
	random = function(): any
		-- Deterministic on purpose: a headless run must replay identically.
		return brickByName["Medium stone grey"]
	end,
}
for functionName, colorName in
	{
		White = "White",
		Gray = "Medium stone grey",
		DarkGray = "Dark stone grey",
		Black = "Black",
		Red = "Bright red",
		Yellow = "Bright yellow",
		Green = "Dark green",
		Blue = "Bright blue",
	} :: { [string]: string }
do
	brickConstructors[functionName] = function(): any
		return brickByName[colorName]
	end
end
Color.BrickColor = table.freeze(brickConstructors)

Color.c3 = newColor3
Color.isColor3 = isColor3

return Color
