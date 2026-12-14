-- The `Enum` global given to simulated code.
--
-- Lune's EnumItem userdata work as property values, but two things differ from Roblox and are fixed here:
--  * identity: Lune creates a new userdata for every access, so `t[Enum.KeyCode.E]` never finds its key again.
--    Every item is canonicalised (one userdata per item for the whole process);
--  * coverage: Lune's bundled reflection database is older than the API definitions the project type-checks
--    against, so some enums / items (e.g. Enum.DataStoreRequestType.StandardRead) do not exist.  Those get synthetic
--    stand-ins that work as tokens (Name, EnumType, ==, table keys) but cannot be stored in Lune properties.

local roblox = require("@lune/roblox")

local ApiDump = require("./ApiDump")
local Types = require("./Types")

local RawEnum = (roblox :: any).Enum

local Enums = {}

local canonical: { [string]: any } = {} -- "Enum.Material.Plastic" -> the one item everyone shares
local synthetic: { [any]: { name: string, enumName: string } } = setmetatable({}, { __mode = "k" }) :: any
local enumStates: { [any]: any } = setmetatable({}, { __mode = "k" }) :: any
local enumTypes: { [string]: any } = {}

-- Maps any Lune EnumItem to its canonical instance.
function Enums.canon(item: any): any
	local key = tostring(item)
	local existing = canonical[key]
	if existing == nil then
		canonical[key] = item
		return item
	end
	return existing
end

function Enums.isItem(value: any): boolean
	return type(value) == "userdata" and (synthetic[value] ~= nil or typeof(value) == "EnumItem")
end

function Enums.isSynthetic(value: any): boolean
	return synthetic[value] ~= nil
end

-- "Material" for Enum.Material.Plastic.
function Enums.typeNameOf(item: any): string
	local info = synthetic[item]
	if info then
		return info.enumName
	end
	return string.match(tostring(item), "^Enum%.([%w_]+)%.") or "?"
end

local syntheticMeta = {
	__index = function(self, key)
		local info = synthetic[self]
		if key == "Name" then
			return info.name
		elseif key == "EnumType" then
			return Enums.type(info.enumName)
		elseif key == "Value" then
			error(
				`[harness] Enum.{info.enumName}.{info.name} is newer than Lune's reflection database, `
					.. "so its numeric Value is unknown to the headless runtime",
				0
			)
		elseif key == "IsA" then
			return function(_, enumName)
				return enumName == info.enumName
			end
		end
		error(`{tostring(key)} is not a valid member of "Enum.{info.enumName}.{info.name}"`, 0)
	end,
	__newindex = function(_, key)
		error(`{tostring(key)} cannot be assigned to`, 0)
	end,
	__tostring = function(self)
		local info = synthetic[self]
		return `Enum.{info.enumName}.{info.name}`
	end,
}

local function lookupItem(state, name: string): any
	local cached = state.items[name]
	if cached ~= nil then
		return cached or nil
	end
	local item = nil
	if state.raw ~= nil then
		local ok, value = pcall(function()
			return state.raw[name]
		end)
		if ok and typeof(value) == "EnumItem" then
			item = Enums.canon(value)
		end
	end
	if item == nil then
		local declared = ApiDump.enumItems(state.name)
		if declared and table.find(declared, name) then
			item = Types.proxy("EnumItem", syntheticMeta)
			synthetic[item] = { name = name, enumName = state.name }
			canonical[`Enum.{state.name}.{name}`] = item
		end
	end
	state.items[name] = item or false
	return item
end

local function allItems(state): { any }
	if state.list == nil then
		local list = {}
		local seen = {}
		if state.raw ~= nil then
			for _, raw in state.raw:GetEnumItems() do
				local item = lookupItem(state, raw.Name)
				if item ~= nil and not seen[item] then
					seen[item] = true
					table.insert(list, item)
				end
			end
		end
		for _, name in ApiDump.enumItems(state.name) or {} do
			local item = lookupItem(state, name)
			if item ~= nil and not seen[item] then
				seen[item] = true
				table.insert(list, item)
			end
		end
		state.list = list
	end
	return table.clone(state.list)
end

local enumTypeMethods = {}

function enumTypeMethods.GetEnumItems(self)
	return allItems(enumStates[self])
end

function enumTypeMethods.FromName(self, name)
	if type(name) ~= "string" then
		return nil
	end
	return lookupItem(enumStates[self], name)
end

function enumTypeMethods.FromValue(self, value)
	for _, item in allItems(enumStates[self]) do
		if not synthetic[item] and item.Value == value then
			return item
		end
	end
	return nil
end

local enumTypeMeta = {
	__index = function(self, key)
		local method = enumTypeMethods[key]
		if method then
			return method
		end
		local state = enumStates[self]
		local item = if type(key) == "string" then lookupItem(state, key) else nil
		if item == nil then
			error(`{tostring(key)} is not a valid member of "Enum.{state.name}"`, 2)
		end
		return item
	end,
	__newindex = function(_, key)
		error(`{tostring(key)} cannot be assigned to`, 2)
	end,
	__tostring = function(self)
		return enumStates[self].name
	end,
}

-- The enum type object for a name (Enum.Material), or nil when neither Lune nor the API definitions know it.
function Enums.type(enumName: string): any
	local existing = enumTypes[enumName]
	if existing ~= nil then
		return existing or nil
	end
	local ok, raw = pcall(function()
		return RawEnum[enumName]
	end)
	if not ok then
		raw = nil
	end
	if raw == nil and ApiDump.enumItems(enumName) == nil then
		enumTypes[enumName] = false
		return nil
	end
	local proxy = Types.proxy("Enum", enumTypeMeta)
	enumStates[proxy] = { name = enumName, raw = raw, items = {}, list = nil }
	enumTypes[enumName] = proxy
	return proxy
end

-- Converts what Roblox accepts for an enum property (item, name or number) into an item of `enumName`.
function Enums.coerce(enumName: string, value: any): any
	local enumType = Enums.type(enumName)
	if enumType == nil then
		return nil
	end
	if type(value) == "string" then
		return enumTypeMethods.FromName(enumType, value)
	elseif type(value) == "number" then
		return enumTypeMethods.FromValue(enumType, value)
	end
	return nil
end

local rootMethods = {}

function rootMethods.GetEnums()
	local names = {}
	local seen = {}
	for _, raw in RawEnum:GetEnums() do
		local name = tostring(raw)
		name = string.match(name, "([%w_]+)$") or name
		if not seen[name] then
			seen[name] = true
			table.insert(names, name)
		end
	end
	for _, name in ApiDump.enumNames() do
		if not seen[name] then
			seen[name] = true
			table.insert(names, name)
		end
	end
	table.sort(names)
	local list = {}
	for _, name in names do
		local enumType = Enums.type(name)
		if enumType then
			table.insert(list, enumType)
		end
	end
	return list
end

-- The `Enum` global.
Enums.root = Types.proxy("Enums", {
	__index = function(_, key)
		local method = rootMethods[key]
		if method then
			return method
		end
		local enumType = if type(key) == "string" then Enums.type(key) else nil
		if enumType == nil then
			error(`{tostring(key)} is not a valid member of "Enum"`, 2)
		end
		return enumType
	end,
	__newindex = function(_, key)
		error(`{tostring(key)} cannot be assigned to`, 2)
	end,
	__tostring = function()
		return "Enums"
	end,
})

return Enums
