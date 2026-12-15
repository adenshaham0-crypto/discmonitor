--!strict
-- Parses the Roblox API surface out of tools/.cache/globalTypes.d.luau (the luau-lsp definitions file).
--
-- The harness needs to know, for every class: its superclass, which members are events, methods, callbacks or
-- properties, and which are deprecated.  That is what makes every event of every class available automatically and
-- lets unmocked members fail with a precise message instead of a vague "not a valid member".
--
-- Both declaration syntaxes are accepted: `declare extern type X extends Y with` (current luau-lsp) and
-- `declare class X extends Y` (older files).

local fs = require("@lune/fs")
local serde = require("@lune/serde")

local ApiDump = {}

export type Member = {
	kind: "event" | "method" | "property" | "callback",
	deprecated: (string | boolean)?,
	type: string?,
}
export type Class = { name: string, super: string?, members: { [string]: Member } }

local classes: { [string]: Class } = {}
local enums: { [string]: { string } } = {}
local creatable: { [string]: boolean } = {}
local services: { [string]: boolean } = {}
local globals: { [string]: boolean } = {}
local loadedFrom: string? = nil

local resolved: { [string]: { [string]: Member | false } } = {}
local chains: { [string]: { string } } = {}

local function parseMember(line: string): (string?, Member?)
	local methodName = string.match(line, "^%s+function ([%w_]+)%(")
	if methodName then
		return methodName, { kind = "method" }
	end
	local name: any, typeText: any = string.match(line, "^%s+([%w_]+): (.+)$")
	if name == nil then
		return nil, nil
	end
	if string.sub(typeText, 1, 15) == "RBXScriptSignal" then
		return name, { kind = "event", type = typeText }
	elseif string.sub(typeText, 1, 1) == "(" and string.find(typeText, "->", 1, true) then
		return name, { kind = "callback", type = typeText }
	end
	return name, { kind = "property", type = typeText }
end

-- Reads and indexes the definitions file once per process.
function ApiDump.load(path: string)
	if loadedFrom == path then
		return
	end
	if loadedFrom ~= nil then
		error(`[harness] ApiDump already loaded from {loadedFrom}; cannot switch to {path} in the same process`, 0)
	end
	if not fs.isFile(path) then
		error(
			`[harness] Roblox API definitions not found at {path}. Run tools/verify.sh once (it downloads them) `
				.. "or pass { apiDump = <path> } to Harness.new.",
			0
		)
	end
	local text = fs.readFile(path)

	local firstLine = string.match(text, "^[^\n]*") or ""
	if string.sub(firstLine, 1, 12) == "--#METADATA#" then
		local ok, metadata = pcall(serde.decode, "json" :: any, string.sub(firstLine, 13))
		if ok and type(metadata) == "table" then
			for _, name in metadata.CREATABLE_INSTANCES or {} do
				creatable[name] = true
			end
			for _, name in metadata.SERVICES or {} do
				services[name] = true
			end
		end
	end

	local currentClass: any = nil
	local currentEnum: any = nil
	local pendingDeprecation: any = nil
	for line in string.gmatch(text, "[^\n]+") do
		local first = string.byte(line, 1)
		if first == 100 then -- "d": a new top-level declaration
			currentClass, currentEnum, pendingDeprecation = nil, nil, nil
			local name: any, super: any = string.match(line, "^declare extern type ([%w_]+) extends ([%w_]+) with")
			if name == nil then
				name = string.match(line, "^declare extern type ([%w_]+) with")
			end
			if name == nil then
				name, super = string.match(line, "^declare class ([%w_]+) extends ([%w_]+)")
			end
			if name == nil then
				name = string.match(line, "^declare class ([%w_]+)")
			end
			if name ~= nil then
				local enumName: any = string.match(name, "^Enum([%w_]+)_INTERNAL$")
				if enumName then
					currentEnum = {}
					enums[enumName] = currentEnum
				elseif super ~= "EnumItem" and name ~= "Enum" and name ~= "EnumItem" then
					currentClass = { name = name, super = super, members = {} }
					classes[name] = currentClass
				end
			else
				local globalName = string.match(line, "^declare ([%w_]+):")
					or string.match(line, "^declare function ([%w_]+)")
				if globalName then
					globals[globalName] = true
				end
			end
		elseif first == 101 and line == "end" then
			currentClass, currentEnum = nil, nil
		elseif first == 9 then -- tab: a member line
			if currentEnum then
				local item = string.match(line, "^\t([%w_]+): Enum")
				if item then
					table.insert(currentEnum, item)
				end
			elseif currentClass then
				if string.byte(line, 2) == 64 then -- "@": annotation for the next member
					pendingDeprecation = string.match(line, 'use = "([^"]+)"') or true
				else
					local name, member = parseMember(line)
					if name and member then
						member.deprecated = pendingDeprecation
						-- A deprecated lowercase alias must not shadow the real member declared with the same name.
						if currentClass.members[name] == nil or not member.deprecated then
							currentClass.members[name] = member
						end
					end
					pendingDeprecation = nil
				end
			end
		end
	end
	loadedFrom = path
end

function ApiDump.isLoaded(): boolean
	return loadedFrom ~= nil
end

function ApiDump.hasClass(className: string): boolean
	return classes[className] ~= nil
end

function ApiDump.superclass(className: string): string?
	local class = classes[className]
	return class and class.super
end

-- { className, superclass, ..., "Instance", "Object" }
function ApiDump.chain(className: string): { string }
	local chain = chains[className]
	if chain == nil then
		chain = {}
		local current: string? = className
		while current ~= nil and #chain < 64 do
			table.insert(chain, current)
			local class = classes[current]
			current = class and class.super
		end
		chains[className] = chain
	end
	return chain
end

function ApiDump.isA(className: string, ancestor: string): boolean
	return table.find(ApiDump.chain(className), ancestor) ~= nil
end

-- Finds a member on the class or any superclass.
function ApiDump.member(className: string, name: string): Member?
	local cache = resolved[className]
	if cache == nil then
		cache = {}
		resolved[className] = cache
	end
	local hit: any = cache[name]
	if hit == nil then
		hit = false
		for _, ancestor in ApiDump.chain(className) do
			local class = classes[ancestor]
			local member = class and class.members[name]
			if member then
				hit = member
				break
			end
		end
		cache[name] = hit
	end
	return hit or nil
end

function ApiDump.isEvent(className: string, name: string): boolean
	local member = ApiDump.member(className, name)
	return member ~= nil and member.kind == "event"
end

-- Every event name of a class, inherited ones included (sorted).
function ApiDump.events(className: string): { string }
	local seen, list = {}, {}
	for _, ancestor in ApiDump.chain(className) do
		local class = classes[ancestor]
		if class then
			for name, member in class.members do
				if member.kind == "event" and not seen[name] then
					seen[name] = true
					table.insert(list, name)
				end
			end
		end
	end
	table.sort(list)
	return list
end

-- Every property name of a class, inherited ones included (sorted).
function ApiDump.properties(className: string): { string }
	local seen, list = {}, {}
	for _, ancestor in ApiDump.chain(className) do
		local class = classes[ancestor]
		if class then
			for name, member in class.members do
				if member.kind == "property" and not seen[name] then
					seen[name] = true
					table.insert(list, name)
				end
			end
		end
	end
	table.sort(list)
	return list
end

function ApiDump.isCreatable(className: string): boolean
	return creatable[className] == true
end

function ApiDump.isService(className: string): boolean
	return services[className] == true
end

-- Whether `name` is a global Roblox declares for scripts (game, RaycastParams, UserSettings, ...).
function ApiDump.isGlobal(name: string): boolean
	return globals[name] == true
end

function ApiDump.globalNames(): { string }
	local list = {}
	for name in globals do
		table.insert(list, name)
	end
	table.sort(list)
	return list
end

-- Every method name of a class, inherited ones included (sorted).
function ApiDump.methods(className: string): { string }
	local seen, list = {}, {}
	for _, ancestor in ApiDump.chain(className) do
		local class = classes[ancestor]
		if class then
			for name, member in class.members do
				if member.kind == "method" and not seen[name] then
					seen[name] = true
					table.insert(list, name)
				end
			end
		end
	end
	table.sort(list)
	return list
end

function ApiDump.serviceNames(): { string }
	local list = {}
	for name in services do
		table.insert(list, name)
	end
	table.sort(list)
	return list
end

function ApiDump.enumNames(): { string }
	local list = {}
	for name in enums do
		table.insert(list, name)
	end
	table.sort(list)
	return list
end

function ApiDump.enumItems(enumName: string): { string }?
	return enums[enumName]
end

return ApiDump
