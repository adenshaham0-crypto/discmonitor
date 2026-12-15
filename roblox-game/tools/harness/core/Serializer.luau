--!strict
-- What happens to values when they leave a Luau VM: through a remote / bindable, or into a DataStore.
--
-- Remotes (per the Roblox "Remote events and callbacks" argument limitations):
--  * tables are deep-copied, metatables are lost, and the same table sent twice arrives as two tables;
--  * functions, threads and foreign userdata arrive as nil;
--  * Instances arrive by reference (nil when the receiver cannot see them);
--  * a table with an array part is sent as an array: its other keys are dropped;
--  * non-string keys of a dictionary are converted to strings;
--  * cyclic tables raise.
-- Every lossy conversion is also reported through `report`, because in practice it is always a bug in the caller.
--
-- DataStores are stricter: anything that would not survive is rejected with the error Roblox raises.

local Instances = require("./Instances")
local Json = require("./Json")
local Types = require("./Types")

local Serializer = {}

export type RemoteOptions = {
	report: ((problem: string) -> ())?,
	-- Bindables stay inside one VM: functions and threads pass through.
	keepFunctions: boolean?,
	-- Returns false for Instances the receiver cannot see.
	canSee: ((instance: any) -> boolean)?,
}

local PASS_BY_VALUE = {
	Vector3 = true,
	Vector2 = true,
	CFrame = true,
	Color3 = true,
	UDim = true,
	UDim2 = true,
	Rect = true,
	Ray = true,
	Region3 = true,
	NumberRange = true,
	NumberSequence = true,
	NumberSequenceKeypoint = true,
	ColorSequence = true,
	ColorSequenceKeypoint = true,
	BrickColor = true,
	Font = true,
	Faces = true,
	Axes = true,
	PhysicalProperties = true,
	Vector3int16 = true,
	Vector2int16 = true,
	Region3int16 = true,
	Content = true,
	EnumItem = true,
	Enum = true,
	TweenInfo = true,
	DateTime = true,
	RaycastParams = true,
	OverlapParams = true,
}

local function copyRemote(value: any, options: RemoteOptions, path: string, active: { [any]: boolean }): any
	local kind = type(value)
	if kind == "nil" or kind == "boolean" or kind == "number" or kind == "string" or kind == "vector" then
		return value
	elseif kind == "buffer" then
		local copy = buffer.create(buffer.len(value))
		buffer.copy(copy, 0, value)
		return copy
	elseif kind == "function" or kind == "thread" then
		if options.keepFunctions then
			return value
		end
		if options.report then
			options.report(`{kind} at {path} cannot cross the network boundary and arrives as nil`)
		end
		return nil
	elseif kind == "userdata" then
		if Instances.is(value) then
			if options.canSee and not options.canSee(value) then
				if options.report then
					options.report(
						`Instance {Instances.fullName(Instances.record(value))} at {path} does not replicate to the receiver and arrives as nil`
					)
				end
				return nil
			end
			return value
		end
		if PASS_BY_VALUE[Types.typeof(value)] then
			return value
		end
		if options.report then
			options.report(`{Types.typeof(value)} at {path} cannot cross the network boundary and arrives as nil`)
		end
		return nil
	end

	-- table
	if active[value] then
		error("tables cannot be cyclic", 0)
	end
	active[value] = true
	if getmetatable(value) ~= nil and options.report then
		options.report(`table at {path} has a metatable, which is lost when it is sent`)
	end
	local copy = {}
	local length = #value
	if length > 0 then
		for i = 1, length do
			copy[i] = copyRemote(value[i], options, `{path}[{i}]`, active)
		end
		if options.report then
			for key in value do
				if type(key) ~= "number" or key < 1 or key > length or key % 1 ~= 0 then
					options.report(
						`mixed table at {path}: it has an array part, so key {tostring(key)} (and every other non-array key) is dropped`
					)
					break
				end
			end
		end
	else
		for key, item in value do
			local keyKind = type(key)
			local newKey = key
			if keyKind ~= "string" then
				newKey = tostring(key)
				if options.report then
					options.report(
						`{Types.typeof(key)} key {newKey} at {path} is converted to the string "{newKey}" when sent`
					)
				end
			end
			copy[newKey] = copyRemote(item, options, `{path}.{newKey}`, active)
		end
	end
	active[value] = nil
	return copy
end

-- Copies an argument list the way the network layer would.  Returns a packed table ({ n = count, ... }).
function Serializer.remoteArgs(options: RemoteOptions, ...): { [any]: any }
	local count = select("#", ...)
	local packed = { n = count }
	for i = 1, count do
		packed[i] = copyRemote((select(i, ...)), options, `argument #{i}`, {})
	end
	return packed
end

-- DataStore values -------------------------------------------------------------------------------------------------

Serializer.MAX_DATASTORE_BYTES = 4194304

local function storeKind(value: any): string
	local kind = Types.typeof(value)
	if kind == "table" then
		return if #value > 0 then "Array" else "Dictionary"
	end
	return kind
end

local function validate(value: any, path: string, active: { [any]: boolean }): (any, string?)
	local kind = type(value)
	if kind == "boolean" then
		return value, nil
	elseif kind == "string" then
		if utf8.len(value) == nil then
			return nil, `string at {path} is not valid UTF-8`
		end
		return value, nil
	elseif kind == "number" then
		if value ~= value then
			return nil, `number at {path} is NaN`
		elseif value == math.huge or value == -math.huge then
			return nil, `number at {path} is infinite`
		end
		return value, nil
	elseif kind == "buffer" then
		local copy = buffer.create(buffer.len(value))
		buffer.copy(copy, 0, value)
		return copy, nil
	elseif kind ~= "table" then
		return nil, `{storeKind(value)} at {path}`
	end

	if active[value] then
		return nil, `cyclic table at {path}`
	end
	active[value] = true
	local copy = {}
	local length = #value
	local count = 0
	for key, item in value do
		count += 1
		local keyKind = type(key)
		if length > 0 then
			if keyKind ~= "number" or key % 1 ~= 0 or key < 1 or key > length then
				return nil, `mixed table at {path} (array with extra key {tostring(key)})`
			end
		elseif keyKind ~= "string" then
			return nil, `{Types.typeof(key)} key {tostring(key)} at {path} (dictionary keys must be strings)`
		elseif utf8.len(key) == nil then
			return nil, `dictionary key at {path} is not valid UTF-8`
		end
		local stored, problem = validate(item, if keyKind == "string" then `{path}.{key}` else `{path}[{key}]`, active)
		if problem then
			return nil, problem
		end
		copy[key] = stored
	end
	if length > 0 and count ~= length then
		return nil, `array with holes at {path}`
	end
	active[value] = nil
	return copy, nil
end

-- Deep-copies a value for storage.  Returns (copy, nil) or (nil, { code, name, message }).
function Serializer.forDataStore(value: any): (any, { code: number, name: string, message: string }?)
	if value == nil then
		return nil, { code = 103, name = "ValueNotAllowed", message = "Can't allow nil in DataStore." }
	end
	local copy, problem = validate(value, "value", {})
	if problem then
		return nil,
			{
				code = 104,
				name = "CantStoreValue",
				message = `Can't store {storeKind(value)} in DataStore. Data stores can only accept valid UTF-8 characters. ({problem})`,
			}
	end
	local size = #Json.encode(copy)
	if size > Serializer.MAX_DATASTORE_BYTES then
		return nil,
			{
				code = 105,
				name = "ValueTooLarge",
				message = `Serialized value exceeds {Serializer.MAX_DATASTORE_BYTES} limit. (it is {size} bytes)`,
			}
	end
	return copy, nil
end

-- Plain deep copy for values that already passed validation (reads hand out fresh tables every time).
function Serializer.deepCopy(value: any): any
	if type(value) == "table" then
		local copy = {}
		for key, item in value do
			copy[key] = Serializer.deepCopy(item)
		end
		return copy
	elseif type(value) == "buffer" then
		local copy = buffer.create(buffer.len(value))
		buffer.copy(copy, 0, value)
		return copy
	end
	return value
end

return Serializer
