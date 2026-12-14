--!strict
-- Helpers for plain data tables (profiles, config, remote payloads): acyclic, no metatables.

local TableUtil = {}

-- reconcile only ever merges into these: an empty table qualifies, an array or mixed table never does.
local function isStringKeyed(t: { [any]: any }): boolean
	for key in t do
		if type(key) ~= "string" then
			return false
		end
	end
	return true
end

local function copy(value: any): any
	if type(value) ~= "table" then
		return value
	end
	local clone = table.clone(value)
	for key, item in clone do
		if type(item) == "table" then
			clone[key] = copy(item)
		end
	end
	return clone
end

function TableUtil.deepCopy<T>(value: T): T
	return copy(value)
end

function TableUtil.deepEqual(a: any, b: any): boolean
	if a == b then
		return true
	end
	if type(a) ~= "table" or type(b) ~= "table" then
		return false
	end
	for key, value in a do
		if not TableUtil.deepEqual(value, b[key]) then
			return false
		end
	end
	for key in b do
		if a[key] == nil then
			return false
		end
	end
	return true
end

-- Adds what a newer template introduced without touching what the player already has. Arrays are data, not
-- schema: an existing array is never merged into (string keys on an array would not survive a DataStore save)
-- and array-style template entries are never spliced into an existing table.
function TableUtil.reconcile(target: { [any]: any }, template: { [any]: any }): { [any]: any }
	if not isStringKeyed(target) then
		return target
	end
	for key, templateValue in template do
		if type(key) == "string" then
			local current = target[key]
			if current == nil then
				-- Deep copy: two players must never share one default table.
				target[key] = copy(templateValue)
			elseif type(current) == "table" and type(templateValue) == "table" then
				TableUtil.reconcile(current, templateValue)
			end
		end
	end
	return target
end

function TableUtil.count(t: { [any]: any }): number
	local total = 0
	for _ in t do
		total += 1
	end
	return total
end

function TableUtil.keys<K>(t: { [K]: any }): { K }
	local list: { K } = {}
	local keyType: string? = nil
	local uniform = true
	for key in t do
		table.insert(list, key)
		if keyType == nil then
			keyType = type(key)
		elseif keyType ~= type(key) then
			uniform = false
		end
	end
	if uniform and (keyType == "string" or keyType == "number") then
		table.sort(list :: { any })
	end
	return list
end

-- True when the keys are exactly 1..n. An empty table counts as an (empty) array.
function TableUtil.isArray(t: { [any]: any }): boolean
	for i = 1, TableUtil.count(t) do
		if t[i] == nil then
			return false
		end
	end
	return true
end

return TableUtil
