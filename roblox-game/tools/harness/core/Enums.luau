--!strict
-- The `Enum` global given to simulated code.
--
-- Enum names and item names come from the Roblox API definitions the project type-checks against; numeric values
-- come from Lune's bundled reflection database (the definitions file does not carry them). Every item is a single
-- shared userdata, so items compare with == and work as table keys exactly like in Roblox.

local roblox = require("@lune/roblox")

local ApiDump = require("./ApiDump")
local Types = require("./Types")

local RawEnum = (roblox :: any).Enum

local Enums = {}

type EnumState = { name: string, items: { [string]: any }, list: { any }, proxy: any }

local enumStates: { [string]: any } = {}
local stateOf: { [any]: EnumState } = setmetatable({}, { __mode = "k" }) :: any

local function readOnly(_self: any, key: any)
	error(`{tostring(key)} cannot be assigned to`, 2)
end

-- name -> numeric value for the items Lune knows.
local function luneValues(enumName: string): { [string]: number }
	local values: { [string]: number } = {}
	local ok, raw = pcall(function(): any
		return RawEnum[enumName]
	end)
	if ok and raw ~= nil then
		for _, item in raw:GetEnumItems() do
			values[item.Name] = item.Value
		end
	end
	return values
end

local itemMeta: { [string]: any } = {
	__newindex = readOnly,
	__tostring = function(self: any): string
		return `Enum.{self.EnumType.Name}.{self.Name}`
	end,
}

local enumMethods: { [string]: any } = {}

function enumMethods.GetEnumItems(self: any): { any }
	return table.clone(stateOf[self].list)
end

function enumMethods.FromName(self: any, name: any): any
	if type(name) ~= "string" then
		return nil
	end
	return stateOf[self].items[name]
end

function enumMethods.FromValue(self: any, value: any): any
	for _, item in stateOf[self].list do
		local meta: any = getmetatable(item)
		if rawget(meta.__index, "Value") == value then
			return item
		end
	end
	return nil
end

local enumMeta: { [string]: any } = {
	__index = function(self: any, key: any): any
		local state = stateOf[self]
		local item = state.items[key]
		if item ~= nil then
			return item
		end
		local method = enumMethods[key]
		if method ~= nil then
			return method
		end
		if key == "Name" then
			return state.name
		end
		error(`{tostring(key)} is not a valid member of "Enum.{state.name}"`, 2)
	end,
	__newindex = readOnly,
	__tostring = function(self: any): string
		return stateOf[self].name
	end,
}

local function build(enumName: string): EnumState?
	local declared = ApiDump.enumItems(enumName)
	if declared == nil then
		return nil
	end
	local proxy = Types.proxy("Enum", enumMeta)
	local state: EnumState = { name = enumName, items = {}, list = {}, proxy = proxy }
	stateOf[proxy] = state
	local values = luneValues(enumName)
	local itemLookup = {
		__index = function(fields: any, key: any): any
			if key == "Value" then
				error(
					`[harness] the numeric Value of Enum.{enumName}.{fields.Name} is unknown to the headless runtime `
						.. "(the item is newer than Lune's reflection database)",
					0
				)
			elseif key == "IsA" then
				return function(_self: any, name: any): boolean
					return name == enumName
				end
			end
			error(`{tostring(key)} is not a valid member of "Enum.{enumName}.{fields.Name}"`, 2)
		end,
	}
	for _, itemName in declared do
		local item = Types.proxy("EnumItem", itemMeta)
		local fields = setmetatable({ Name = itemName, EnumType = proxy, Value = values[itemName] }, itemLookup)
		getmetatable(item).__index = fields
		state.items[itemName] = item
		table.insert(state.list, item)
	end
	table.sort(state.list, function(a: any, b: any): boolean
		local av, bv = values[a.Name], values[b.Name]
		if av ~= nil and bv ~= nil and av ~= bv then
			return av < bv
		elseif (av == nil) ~= (bv == nil) then
			return av ~= nil
		end
		return a.Name < b.Name
	end)
	return state
end

local function stateFor(enumName: string): EnumState?
	local state: any = enumStates[enumName]
	if state == nil then
		state = build(enumName) or false
		enumStates[enumName] = state
	end
	return state or nil
end

-- The enum type object for a name (Enum.Material), or nil when the API definitions do not declare it.
function Enums.type(enumName: string): any
	local state = stateFor(enumName)
	return state and state.proxy
end

-- Enum.<enumName>.<itemName>, or nil.
function Enums.item(enumName: string, itemName: string): any
	local state = stateFor(enumName)
	return state and state.items[itemName]
end

function Enums.isItem(value: any): boolean
	return Types.is(value, "EnumItem")
end

-- "Material" for Enum.Material.Plastic.
function Enums.typeNameOf(item: any): string
	return item.EnumType.Name
end

-- Converts what Roblox accepts for an enum property (item, name or number) into an item of `enumName`.
function Enums.coerce(enumName: string, value: any): any
	local state = stateFor(enumName)
	if state == nil then
		return nil
	end
	if type(value) == "string" then
		return state.items[value]
	elseif type(value) == "number" then
		return enumMethods.FromValue(state.proxy, value)
	elseif Types.is(value, "EnumItem") and value.EnumType == state.proxy then
		return value
	end
	return nil
end

-- The item an enum-typed property holds when nothing better is known: value 0, else the lowest value.
function Enums.first(enumName: string): any
	local state = stateFor(enumName)
	return state and state.list[1]
end

local rootMethods: { [string]: any } = {}

function rootMethods.GetEnums(): { any }
	local list = {}
	for _, name in ApiDump.enumNames() do
		table.insert(list, Enums.type(name))
	end
	return list
end

-- The `Enum` global.
Enums.root = Types.proxy("Enums", {
	__index = function(_self: any, key: any): any
		if type(key) == "string" then
			local state = stateFor(key)
			if state then
				return state.proxy
			end
			local method = rootMethods[key]
			if method ~= nil then
				return method
			end
		end
		error(`{tostring(key)} is not a valid member of "Enum"`, 2)
	end,
	__newindex = readOnly,
	__tostring = function(): string
		return "Enums"
	end,
})

return Enums
