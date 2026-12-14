-- Instance proxies: the layer between simulated code and Lune's Instances.
--
-- Why proxies: Lune hands out a *new* userdata every time an Instance is read (`part.Parent`, FindFirstChild, ...),
-- so `==` works but table keys do not, and Lune cannot observe property writes or add events.  Simulated code
-- therefore never sees a Lune Instance; it sees one canonical proxy per Instance (found through GetDebugId), whose
-- __index / __newindex dispatch, in this order, to:
--   1. members registered in core/Mocks (methods, properties, destroy hooks),
--   2. events declared by the Roblox API definitions (one lazily created Signal per instance and event),
--   3. Lune's own properties and hierarchy methods (values wrapped / unwrapped on the way),
--   4. children by name,
-- and otherwise fail loudly: a real Roblox member the harness does not implement is reported as "not mocked" with
-- the class and member name, not as a generic missing member.

local roblox = require("@lune/roblox")

local ApiDump = require("./ApiDump")
local Enums = require("./Enums")
local Errors = require("./Errors")
local Mocks = require("./Mocks")
local Signal = require("./Signal")
local Types = require("./Types")

local RawInstance = (roblox :: any).Instance
local reflection = (roblox :: any).getReflectionDatabase()

local Instances = {}

local METHOD, PROPERTY, EVENT, RAW, UNMOCKED = 1, 2, 3, 4, 5

local records = setmetatable({}, { __mode = "k" }) -- proxy -> record
local classMembers: { [string]: { [string]: any } } = {}

-- Hierarchy methods Lune implements natively and faithfully enough to pass straight through.
local NATIVE_METHODS = {
	FindFirstAncestor = true,
	FindFirstAncestorOfClass = true,
	FindFirstAncestorWhichIsA = true,
	FindFirstChild = true,
	FindFirstChildOfClass = true,
	FindFirstChildWhichIsA = true,
	GetChildren = true,
	GetDescendants = true,
	GetFullName = true,
	IsA = true,
	IsAncestorOf = true,
	IsDescendantOf = true,
	GetAttribute = true,
	GetAttributes = true,
	GetTags = true,
	HasTag = true,
	GetDebugId = true,
}

-- Containers that do not replicate: a client sees them empty.
local SERVER_ONLY = { ServerScriptService = true, ServerStorage = true }
local HIDDEN_FROM_CLIENT = {
	GetChildren = "list",
	GetDescendants = "list",
	FindFirstChild = "nil",
	FindFirstChildOfClass = "nil",
	FindFirstChildWhichIsA = "nil",
}

local function isClientRunning(world): boolean
	local ctx = world.scheduler.current
	return ctx ~= nil and ctx.kind == "client"
end

local function describe(rec): string
	local ok, name = pcall(function()
		return rec.raw:GetFullName()
	end)
	return `{rec.className} "{if ok then name else "?"}"`
end

local function recordOrFail(self, method: string)
	local rec = records[self]
	if rec == nil then
		if Types.nameOf(self) == "Instance" then
			error("[harness] this Instance belongs to a server that was restarted or a harness that was closed", 0)
		end
		error(`Expected ':' not '.' calling member function {method}`, 0)
	end
	return rec
end

-- Wrapping ---------------------------------------------------------------------------------------------------------

local index, newindex

local function instanceToString(self): string
	local rec = records[self]
	return if rec then rec.raw.Name else "<disposed Instance>"
end

local function newRecord(space, raw, id: string)
	local className = raw.ClassName
	local members = classMembers[className]
	if members == nil then
		members = {}
		classMembers[className] = members
	end
	local proxy = newproxy(true)
	local mt = getmetatable(proxy)
	mt.__index = index
	mt.__newindex = newindex
	mt.__tostring = instanceToString
	mt.__metatable = "The metatable is locked"
	Types.register(proxy, "Instance")
	local rec = {
		raw = raw,
		proxy = proxy,
		id = id,
		className = className,
		space = space,
		world = space.world,
		members = members,
		serverOnly = SERVER_ONLY[className] == true,
	}
	records[proxy] = rec
	space.byId[id] = rec
	return rec
end

-- A space is one DataModel's worth of proxies (one per world).
function Instances.newSpace(world)
	return { world = world, byId = {}, descendantSignals = 0, ancestrySignals = 0, shadowed = 0 }
end

-- Forgets every proxy of a space and frees the Lune instances behind them.
function Instances.disposeSpace(space)
	for _, rec in space.byId do
		records[rec.proxy] = nil
		pcall(function()
			rec.raw:Destroy()
		end)
	end
	space.byId = {}
end

function Instances.wrap(space, raw): any
	local id = raw:GetDebugId()
	local rec = space.byId[id]
	if rec == nil then
		rec = newRecord(space, raw, id)
	end
	return rec.proxy
end

-- The record of an already wrapped Lune instance, or nil (never creates a proxy).
function Instances.lookup(space, raw)
	return space.byId[raw:GetDebugId()]
end

function Instances.record(proxy)
	return records[proxy]
end

function Instances.is(value: any): boolean
	return records[value] ~= nil
end

-- Proxy -> Lune instance; anything else is returned unchanged.
function Instances.unwrap(value: any): any
	local rec = records[value]
	return if rec then rec.raw else value
end

local function wrapValue(space, value: any): any
	if type(value) == "userdata" then
		local kind = typeof(value)
		if kind == "Instance" then
			return Instances.wrap(space, value)
		elseif kind == "EnumItem" then
			return Enums.canon(value)
		end
	end
	return value
end
Instances.wrapValue = wrapValue

local function wrapResult(space, value: any): any
	if type(value) == "table" then
		for key, item in value do
			if type(item) == "userdata" then
				value[key] = wrapValue(space, item)
			end
		end
		return value
	end
	return wrapValue(space, value)
end

-- Creates a new Instance of any class Lune knows (no creatability check: that is Environment's job).
function Instances.create(space, className: string): any
	local ok, raw = pcall(RawInstance.new, className)
	if not ok then
		error(
			`[harness] cannot create "{className}": Lune's reflection database does not know this class ({Errors.message(
				raw
			)})`,
			0
		)
	end
	return Instances.wrap(space, raw)
end

-- Member resolution ------------------------------------------------------------------------------------------------

local function databaseProperty(className: string, key: string)
	local current: string? = className
	while current ~= nil do
		local class = reflection:GetClass(current)
		if class == nil then
			return nil
		end
		local property = class.Properties[key]
		if property then
			return property
		end
		current = class.Superclass
	end
	return nil
end

local function makeMethod(name: string, impl)
	return function(self, ...)
		local rec = recordOrFail(self, name)
		return impl(rec.world, self, ...)
	end
end

local function makeNative(name: string)
	local hidden = HIDDEN_FROM_CLIENT[name]
	return function(self, a, b)
		local rec = recordOrFail(self, name)
		if hidden and rec.serverOnly and isClientRunning(rec.world) then
			return if hidden == "list" then {} else nil
		end
		local raw = rec.raw
		local ok, result
		if b ~= nil then
			ok, result = pcall(raw[name], raw, Instances.unwrap(a), Instances.unwrap(b))
		elseif a ~= nil then
			ok, result = pcall(raw[name], raw, Instances.unwrap(a))
		else
			ok, result = pcall(raw[name], raw)
		end
		if not ok then
			error(Errors.message(result), 0)
		end
		return wrapResult(rec.space, result)
	end
end

local function resolve(className: string, key: any)
	if type(key) ~= "string" then
		return false
	end
	local chain = ApiDump.chain(className)
	for _, ancestor in chain do
		local properties = Mocks.properties[ancestor]
		if properties and properties[key] then
			return { kind = PROPERTY, get = properties[key].get, set = properties[key].set }
		end
		local methods = Mocks.methods[ancestor]
		if methods and methods[key] then
			return { kind = METHOD, fn = makeMethod(key, methods[key]) }
		end
	end
	local member = ApiDump.member(className, key)
	if member == nil then
		if NATIVE_METHODS[key] then
			return { kind = METHOD, fn = makeNative(key) }
		end
		return false
	end
	if member.kind == "event" then
		return { kind = EVENT }
	elseif member.kind == "method" then
		if NATIVE_METHODS[key] then
			return { kind = METHOD, fn = makeNative(key) }
		end
		return { kind = UNMOCKED, what = "method", deprecated = member.deprecated }
	elseif member.kind == "callback" then
		return { kind = UNMOCKED, what = "callback", deprecated = member.deprecated }
	end
	local resolved = { kind = RAW, type = member.type, readOnly = false, enumName = nil :: string? }
	local info = databaseProperty(className, key)
	if info and info.Tags and table.find(info.Tags, "ReadOnly") then
		resolved.readOnly = true
	end
	resolved.enumName = string.match(member.type or "", "^Enum([%w_]+)%??$")
	for _, ancestor in chain do
		local defaults = Mocks.defaults[ancestor]
		if defaults and defaults[key] ~= nil then
			resolved.default = defaults[key]
			break
		end
	end
	return resolved
end

local function memberOf(rec, key)
	local member = rec.members[key]
	if member == nil then
		member = resolve(rec.className, key)
		rec.members[key] = member
	end
	return member
end

local function failUnmocked(rec, key: string, member): never
	local message
	if member.deprecated then
		local hint = if type(member.deprecated) == "string" then ` (use {member.deprecated})` else ""
		message =
			`[harness] {rec.className}.{key} is deprecated in Roblox{hint} and is not available in the headless runtime`
	elseif member.what == "callback" then
		message = `[harness] the callback {rec.className}.{key} is a real Roblox API that the headless runtime does not mock yet. `
			.. `Add it with m.property("{rec.className}", "{key}", ...) in tools/harness/mocks/ (see tools/harness/README.md, "Adding a mock")`
	else
		message = `[harness] {rec.className}:{key}() is a real Roblox API that the headless runtime does not mock yet. `
			.. `Add it with m.method("{rec.className}", "{key}", function(w, self, ...) end) in tools/harness/mocks/ `
			.. '(see tools/harness/README.md, "Adding a mock")'
	end
	rec.world:violation(message)
	error(message, 0)
end

-- Reads --------------------------------------------------------------------------------------------------------------

local function rawIndex(raw, key)
	return raw[key]
end

-- Returns (true, value) or (false, Lune's error) without logging anything.
local function tryRead(rec, self, key: string, member): (boolean, any)
	local shadow = rec.shadow
	if shadow ~= nil then
		local value = shadow[key]
		if value ~= nil then
			return true, value
		end
	end
	local ok, value = pcall(rawIndex, rec.raw, key)
	if ok then
		return true, wrapValue(rec.space, value)
	end
	local default = member.default
	if default ~= nil then
		if type(default) == "function" then
			return true, default(rec.world, self)
		end
		return true, default
	end
	return false, value
end

local function readRaw(rec, self, key: string, member)
	local ok, value = tryRead(rec, self, key, member)
	if ok then
		return value
	end
	local message = `[harness] {rec.className}.{key} has no value in the headless runtime `
		.. `(Lune: {Errors.message(value)}). Give it one with m.default("{rec.className}", "{key}", ...) `
		.. "in tools/harness/mocks/Defaults.luau"
	rec.world:violation(message)
	error(message, 0)
end

local function eventSignal(rec, key: string)
	local signals = rec.signals
	if signals == nil then
		signals = {}
		rec.signals = signals
	end
	local signal = signals[key]
	if signal == nil then
		signal = Signal.new(rec.world.scheduler, `{rec.className}.{key}`)
		signals[key] = signal
		local space = rec.space
		if key == "Changed" then
			rec.watch = true
		elseif key == "DescendantAdded" or key == "DescendantRemoving" then
			space.descendantSignals += 1
		elseif key == "AncestryChanged" then
			space.ancestrySignals += 1
		end
	end
	return signal
end

function index(self, key)
	local rec = records[self]
	if rec == nil then
		error("[harness] this Instance belongs to a server that was restarted or a harness that was closed", 2)
	end
	local member = rec.members[key]
	if member == nil then
		member = resolve(rec.className, key)
		rec.members[key] = member
	end
	if member then
		local kind = member.kind
		if kind == METHOD then
			return member.fn
		elseif kind == RAW then
			return readRaw(rec, self, key, member)
		elseif kind == PROPERTY then
			return member.get(rec.world, self)
		elseif kind == EVENT then
			return eventSignal(rec, key)
		end
		failUnmocked(rec, key, member)
	end
	if type(key) == "string" and not (rec.serverOnly and isClientRunning(rec.world)) then
		local child = rec.raw:FindFirstChild(key)
		if child ~= nil then
			return Instances.wrap(rec.space, child)
		end
	end
	error(`{tostring(key)} is not a valid member of {describe(rec)}`, 2)
end

-- Writes -------------------------------------------------------------------------------------------------------------

local function rawNewindex(raw, key, value)
	raw[key] = value
end

local function peek(rec, self, key: string, member)
	local ok, value = tryRead(rec, self, key, member)
	return if ok then value else nil
end

local function expectedType(member): string
	local name = string.gsub(member.type or "value", "%?$", "")
	if string.sub(name, 1, 4) == "Enum" then
		return "EnumItem"
	end
	return name
end

-- Fires Changed / GetPropertyChangedSignal for one property.
function Instances.notifyChanged(proxy, key: string, newValue: any)
	local rec = records[proxy]
	local signals = rec.signals
	local changed = signals and signals.Changed
	if changed then
		if rec.isValueBase == nil then
			rec.isValueBase = ApiDump.isA(rec.className, "ValueBase")
		end
		if rec.isValueBase then
			-- ValueBase.Changed passes the new value instead of the property name.
			if key == "Value" then
				Signal.fire(changed, newValue)
			end
		else
			Signal.fire(changed, key)
		end
	end
	local propertySignals = rec.propertySignals
	local signal = propertySignals and propertySignals[key]
	if signal then
		Signal.fire(signal)
	end
end

local function setShadow(rec, key: string, value: any)
	local shadow = rec.shadow
	if shadow == nil then
		shadow = {}
		rec.shadow = shadow
		rec.space.shadowed += 1
	end
	shadow[key] = value
end

local function writeRaw(rec, self, key: string, value: any, member)
	local watched = rec.watch
	local old
	if watched then
		old = peek(rec, self, key, member)
	end
	local valueRecord = records[value]
	if Enums.isSynthetic(value) then
		-- Enum items newer than Lune's database cannot be stored natively.
		setShadow(rec, key, value)
	else
		local ok, err = pcall(rawNewindex, rec.raw, key, if valueRecord then valueRecord.raw else value)
		if ok then
			if rec.shadow then
				rec.shadow[key] = nil
			end
		else
			local message = Errors.message(err)
			local valueKind = type(value)
			if member.enumName and (valueKind == "string" or valueKind == "number") then
				-- Roblox accepts an enum item's name or value for enum properties.
				local item = Enums.coerce(member.enumName, value)
				if item == nil then
					error(
						`Unable to assign property {key}. Invalid value {tostring(value)} for enum {member.enumName}`,
						0
					)
				end
				return writeRaw(rec, self, key, item, member)
			elseif string.find(message, "onvert", 1, true) then
				error(`Unable to assign property {key}. {expectedType(member)} expected, got {Types.typeof(value)}`, 0)
			end
			-- Lune does not know or cannot store this property (alias, or newer than its database): keep the value
			-- on the harness side so reads see what was written.
			setShadow(rec, key, value)
		end
	end
	if watched then
		local new = peek(rec, self, key, member)
		if new ~= old then
			Instances.notifyChanged(self, key, new)
		end
	end
end

function newindex(self, key, value)
	local rec = records[self]
	if rec == nil then
		error("[harness] this Instance belongs to a server that was restarted or a harness that was closed", 2)
	end
	local member = rec.members[key]
	if member == nil then
		member = resolve(rec.className, key)
		rec.members[key] = member
	end
	if member then
		local kind = member.kind
		if kind == RAW then
			if member.readOnly then
				error(`Unable to assign property {key}. Property is read only`, 2)
			end
			return writeRaw(rec, self, key, value, member)
		elseif kind == PROPERTY then
			if member.set == nil then
				error(`Unable to assign property {key}. Property is read only`, 2)
			end
			return member.set(rec.world, self, value)
		elseif kind == UNMOCKED then
			failUnmocked(rec, key, member)
		end
		error(`{key} cannot be assigned to`, 2)
	end
	error(`{tostring(key)} is not a valid member of {describe(rec)}`, 2)
end

-- Helpers for mocks and the harness --------------------------------------------------------------------------------

-- What kind of member `key` is for this instance: "method", "property", "event", "unmocked" or nil.
function Instances.memberKind(proxy, key: string): string?
	local rec = records[proxy]
	local member = memberOf(rec, key)
	if not member then
		return nil
	end
	local kind = member.kind
	if kind == METHOD then
		return "method"
	elseif kind == EVENT then
		return "event"
	elseif kind == UNMOCKED then
		return "unmocked"
	end
	return "property"
end

-- The generic signal for an API event, created on first use.
function Instances.signal(proxy, eventName: string): any
	local rec = records[proxy]
	local member = memberOf(rec, eventName)
	if not member or member.kind ~= EVENT then
		local known = table.concat(ApiDump.events(rec.className), ", ")
		error(`[harness] "{eventName}" is not an event of {rec.className}. Events: {known}`, 0)
	end
	return eventSignal(rec, eventName)
end

-- Fires an API event if anything ever asked for its signal (cheap no-op otherwise).
function Instances.fire(proxy, eventName: string, ...)
	local rec = records[proxy]
	local signal = rec.signals and rec.signals[eventName]
	if signal then
		Signal.fire(signal, ...)
	end
end

function Instances.existingSignal(proxy, eventName: string): any
	local rec = records[proxy]
	return rec.signals and rec.signals[eventName]
end

-- Per-instance scratch state for mocks (remote queues, tween progress, ...).
function Instances.state(proxy): { [string]: any }
	local rec = records[proxy]
	local state = rec.state
	if state == nil then
		state = {}
		rec.state = state
	end
	return state
end

-- Writes a property from harness code: no read-only check, no Changed signal.
function Instances.rawSet(proxy, key: string, value: any)
	local rec = records[proxy]
	local valueRecord = records[value]
	local ok = not Enums.isSynthetic(value)
		and pcall(rawNewindex, rec.raw, key, if valueRecord then valueRecord.raw else value)
	if ok then
		if rec.shadow then
			rec.shadow[key] = nil
		end
	else
		setShadow(rec, key, value)
	end
end

-- Reads a property from harness code without raising: returns nil when it has no value.
function Instances.rawGet(proxy, key: string): any
	local rec = records[proxy]
	if rec.shadow and rec.shadow[key] ~= nil then
		return rec.shadow[key]
	end
	local ok, value = pcall(rawIndex, rec.raw, key)
	if ok then
		return wrapValue(rec.space, value)
	end
	return nil
end

function Instances.fullName(proxy): string
	local rec = records[proxy]
	return rec.raw:GetFullName()
end

function Instances.describe(proxy): string
	return describe(records[proxy])
end

-- Disconnects everything listening to an instance (Destroy).
function Instances.disconnectAll(proxy)
	local rec = records[proxy]
	for _, group in { rec.signals, rec.propertySignals, rec.attributeSignals, rec.extraSignals } do
		for _, signal in group do
			Signal.disconnectAll(signal)
		end
	end
end

-- Registers a mock-owned signal so that Destroy disconnects it too.
function Instances.trackSignal(proxy, signal)
	local rec = records[proxy]
	if rec.extraSignals == nil then
		rec.extraSignals = {}
	end
	table.insert(rec.extraSignals, signal)
end

-- Runs the destroy hooks registered for the instance's class chain.
function Instances.runDestroyHooks(proxy)
	local rec = records[proxy]
	for _, ancestor in ApiDump.chain(rec.className) do
		local hooks = Mocks.destroyHooks[ancestor]
		if hooks then
			for _, hook in hooks do
				hook(rec.world, proxy)
			end
		end
	end
end

return Instances
