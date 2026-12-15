--!strict
-- Property defaults and storage details that the API definitions file does not carry.
--
-- Lune bundles rbx-dom's reflection database: per class, the default value of every serialised property and, per
-- property, its storage type (Float32 / Int32 / ...) and tags (ReadOnly, ...). The harness only reads that data; the
-- values are converted into the harness's own datatypes so nothing from Lune ever reaches simulated code.

local roblox = require("@lune/roblox")

local CFrame = require("../datatypes/CFrame")
local Color = require("../datatypes/Color")
local Dim = require("../datatypes/Dim")
local Enums = require("./Enums")
local Font = require("../datatypes/Font")
local Vector = require("../datatypes/Vector")

local database = (roblox :: any).getReflectionDatabase()

local Reflection = {}

-- Sentinel: "the database has no usable value" (nil is a legitimate default for object references).
local NONE = table.freeze({ "no default" })
Reflection.NONE = NONE

local converters: { [string]: (value: any) -> any } = {}

function converters.number(value: any): any
	return value
end
converters.string = converters.number
converters.boolean = converters.number

function converters.EnumItem(value: any): any
	local enumName: any, itemName: any = string.match(tostring(value), "^Enum%.([%w_]+)%.([%w_]+)$")
	if enumName == nil then
		return NONE
	end
	local item = Enums.item(enumName, itemName)
	return if item == nil then NONE else item
end

function converters.Vector3(value: any): any
	return Vector.v3(value.X, value.Y, value.Z)
end

function converters.Vector2(value: any): any
	return Vector.v2(value.X, value.Y)
end

function converters.CFrame(value: any): any
	return CFrame.fromComponents({ value:GetComponents() })
end

function converters.Color3(value: any): any
	return Color.c3(value.R, value.G, value.B)
end

function converters.UDim(value: any): any
	return Dim.udim(value.Scale, value.Offset)
end

function converters.UDim2(value: any): any
	return Dim.udim2(value.X.Scale, value.X.Offset, value.Y.Scale, value.Y.Offset)
end

function converters.Rect(value: any): any
	return Dim.Rect.new(value.Min.X, value.Min.Y, value.Max.X, value.Max.Y)
end

function converters.NumberRange(value: any): any
	return Dim.NumberRange.new(value.Min, value.Max)
end

function converters.NumberSequence(value: any): any
	local keypoints = {}
	for _, keypoint in value.Keypoints do
		table.insert(keypoints, Dim.NumberSequenceKeypoint.new(keypoint.Time, keypoint.Value, keypoint.Envelope))
	end
	return Dim.NumberSequence.new(keypoints)
end

function converters.ColorSequence(value: any): any
	local keypoints = {}
	for _, keypoint in value.Keypoints do
		table.insert(keypoints, Color.ColorSequenceKeypoint.new(keypoint.Time, converters.Color3(keypoint.Value)))
	end
	return Color.ColorSequence.new(keypoints)
end

function converters.Font(value: any): any
	return Font.Font.new(value.Family, value.Weight.Name, value.Style.Name)
end

function converters.BrickColor(value: any): any
	return Color.BrickColor.new(value.Name)
end

function converters.Ray(value: any): any
	return Vector.Ray.new(converters.Vector3(value.Origin), converters.Vector3(value.Direction))
end

local function convert(value: any): any
	local converter = converters[typeof(value)]
	if converter == nil then
		return NONE
	end
	local ok, result = pcall(converter, value)
	return if ok then result else NONE
end

local function classOf(className: string): any
	local ok, class = pcall(function(): any
		return database:GetClass(className)
	end)
	return if ok then class else nil
end

local defaultCache: { [string]: { [string]: any } } = {}

-- The engine default of a property, or Reflection.NONE when the database does not know one.
function Reflection.default(className: string, key: string): any
	local cache = defaultCache[className]
	if cache == nil then
		cache = {}
		defaultCache[className] = cache
	end
	local hit = cache[key]
	if hit ~= nil then
		return hit
	end
	local result: any = NONE
	local current: string? = className
	while current ~= nil do
		local class = classOf(current)
		if class == nil then
			break
		end
		local raw = class.DefaultProperties[key]
		if raw ~= nil then
			result = convert(raw)
			break
		end
		current = class.Superclass
	end
	cache[key] = result
	return result
end

export type Property = { readOnly: boolean, storage: string?, hidden: boolean }

local propertyCache: { [string]: { [string]: Property | false } } = {}

-- Storage type and tags of a property, or nil when the database does not list it.
function Reflection.property(className: string, key: string): Property?
	local cache = propertyCache[className]
	if cache == nil then
		cache = {}
		propertyCache[className] = cache
	end
	local hit: any = cache[key]
	if hit == nil then
		hit = false
		local current: string? = className
		while current ~= nil do
			local class = classOf(current)
			if class == nil then
				break
			end
			local info = class.Properties[key]
			if info ~= nil then
				local tags: { string } = info.Tags or {}
				hit = {
					readOnly = table.find(tags, "ReadOnly") ~= nil or info.Scriptability == "Read",
					storage = info.Datatype,
					hidden = table.find(tags, "Hidden") ~= nil,
				}
				break
			end
			current = class.Superclass
		end
		cache[key] = hit
	end
	return hit or nil
end

return Reflection
