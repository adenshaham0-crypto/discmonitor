--!strict
-- The Instance tree, in plain Luau.
--
-- An Instance is a newproxy userdata (so type() is "userdata" and it works as a table key) whose metatable points at
-- a record: class, name, parent, children, stored properties, attributes, tags and signals. Member access is
-- resolved once per class and name, in this order:
--   1. behaviour registered in core/Mocks (methods, computed properties, callbacks),
--   2. members declared by the Roblox API definitions: events get a signal, properties are stored (type-checked on
--      write, engine default on first read), methods nobody mocked raise "not mocked",
--   3. children by name,
-- and anything else raises "<name> is not a valid member of <Class>", which is the main thing this runtime is for.
--
-- Replication is modelled by visibility, not by copying: every context shares one tree, an instance created by a
-- client is only visible to that client, and the children of server-only containers are invisible to clients.

local ApiDump = require("./ApiDump")
local Enums = require("./Enums")
local Errors = require("./Errors")
local Mocks = require("./Mocks")
local Reflection = require("./Reflection")
local Signal = require("./Signal")
local Types = require("./Types")

local CFrame = require("../datatypes/CFrame")
local Color = require("../datatypes/Color")
local Dim = require("../datatypes/Dim")
local Vector = require("../datatypes/Vector")

local Instances = {}

local METHOD, COMPUTED, STORED, EVENT, CALLBACK, UNMOCKED, DEPRECATED = 1, 2, 3, 4, 5, 6, 7

type ClassInfo = {
	name: string,
	chain: { string },
	members: { [any]: any },
	serverOnly: boolean,
	isValueBase: boolean,
	createHooks: { any },
	destroyHooks: { any },
	parentHooks: { any },
	cloneHooks: { any },
}

local classes: { [string]: ClassInfo } = {}

-- Containers that do not replicate: a client sees them empty.
local SERVER_ONLY = { ServerScriptService = true, ServerStorage = true }

local nextId = 0

-- Records -----------------------------------------------------------------------------------------------------------

-- The record behind an Instance, or nil for anything else.
local function recordOf(value: any): any
	if type(value) == "userdata" then
		local mt = getmetatable(value)
		if type(mt) == "table" then
			return rawget(mt, "__rec")
		end
	end
	return nil
end
Instances.record = recordOf

function Instances.is(value: any): boolean
	return recordOf(value) ~= nil
end

local function fullName(rec: any): string
	local names = { rec.name }
	local current = rec.parent
	while current ~= nil and current.parent ~= nil do
		table.insert(names, 1, current.name)
		current = current.parent
	end
	if current ~= nil and current.className ~= "DataModel" then
		table.insert(names, 1, current.name)
	end
	return table.concat(names, ".")
end
Instances.fullName = fullName

local function describe(rec: any): string
	return `{rec.className} "{fullName(rec)}"`
end
Instances.describe = describe

local function currentContext(rec: any): any
	return rec.world.scheduler.current
end

local function isClient(ctx: any): boolean
	return ctx ~= nil and ctx.kind == "client"
end

-- Whether `rec` exists for the code running in `ctx` (nil = the scenario itself, which sees everything).
local function visibleTo(rec: any, ctx: any): boolean
	local owner = rec.localTo
	return owner == nil or ctx == nil or owner == ctx
end
Instances.visibleTo = visibleTo

-- The children of `rec` that `ctx` can see (a fresh list).
local function childrenFor(rec: any, ctx: any): { any }
	local children = rec.children
	if ctx == nil then
		return table.clone(children)
	end
	if rec.class.serverOnly and ctx.kind == "client" then
		return {}
	end
	local list = table.create(#children)
	for _, child in children do
		local owner = child.localTo
		if owner == nil or owner == ctx then
			table.insert(list, child)
		end
	end
	return list
end
Instances.childrenFor = childrenFor

local function findChild(rec: any, name: string, ctx: any): any
	if ctx ~= nil and rec.class.serverOnly and ctx.kind == "client" then
		return nil
	end
	for _, child in rec.children do
		if child.name == name then
			local owner = child.localTo
			if owner == nil or ctx == nil or owner == ctx then
				return child
			end
		end
	end
	return nil
end
Instances.findChild = findChild

local function isA(rec: any, className: string): boolean
	return table.find(rec.class.chain, className) ~= nil
end
Instances.isA = isA

local function isDescendantOf(rec: any, ancestor: any): boolean
	local current = rec.parent
	while current ~= nil do
		if current == ancestor then
			return true
		end
		current = current.parent
	end
	return false
end
Instances.isDescendantOf = isDescendantOf

-- Whether the instance is inside the DataModel (as opposed to parented to nil or to a detached tree).
local function inGame(rec: any): boolean
	local root = rec.world.gameRec
	local current = rec
	while current ~= nil do
		if current == root then
			return true
		end
		current = current.parent
	end
	return false
end
Instances.inGame = inGame

local function collectDescendants(rec: any, ctx: any, out: { any })
	for _, child in childrenFor(rec, ctx) do
		table.insert(out, child)
		if #child.children > 0 then
			collectDescendants(child, ctx, out)
		end
	end
end

-- Signals -----------------------------------------------------------------------------------------------------------

local function eventSignal(rec: any, key: string): any
	local signals = rec.signals
	if signals == nil then
		signals = {}
		rec.signals = signals
	end
	local signal = signals[key]
	if signal == nil then
		signal = Signal.new(rec.world.scheduler, `{rec.className}.{key}`)
		signals[key] = signal
		local world = rec.world
		if key == "Changed" then
			rec.watched = true
		elseif key == "DescendantAdded" or key == "DescendantRemoving" then
			world.descendantSignals += 1
		elseif key == "AncestryChanged" then
			world.ancestrySignals += 1
		end
	end
	return signal
end

-- Fires an event so that only the contexts that can see `subject` hear about it.
local function fireAbout(signal: any, subject: any, ...: any)
	local owner = subject.localTo
	if owner == nil then
		Signal.fire(signal, ...)
	else
		Signal.fireFiltered(signal, function(ctx: any): boolean
			return ctx == nil or ctx == owner
		end, ...)
	end
end

-- Fires an API event if anything ever asked for its signal (a cheap no-op otherwise).
function Instances.fire(rec: any, eventName: string, ...: any)
	local signal = rec.signals and rec.signals[eventName]
	if signal then
		Signal.fire(signal, ...)
	end
end

-- Like fire, but only for listeners whose context satisfies `predicate(ctx)`.
function Instances.fireFiltered(rec: any, eventName: string, predicate: (ctx: any) -> boolean, ...: any)
	local signal = rec.signals and rec.signals[eventName]
	if signal then
		Signal.fireFiltered(signal, predicate, ...)
	end
end

-- Fires Changed / GetPropertyChangedSignal for one property.
local function notifyChanged(rec: any, key: string, newValue: any)
	if not rec.watched then
		return
	end
	local changed = rec.signals and rec.signals.Changed
	if changed then
		if rec.class.isValueBase then
			-- ValueBase.Changed passes the new value instead of the property name.
			if key == "Value" then
				Signal.fire(changed, newValue)
			end
		else
			Signal.fire(changed, key)
		end
	end
	local signal = rec.propSignals and rec.propSignals[key]
	if signal then
		Signal.fire(signal)
	end
end
Instances.notifyChanged = notifyChanged

-- Property type checks ---------------------------------------------------------------------------------------------

local STRING_ALIASES = { ContentId = true, ProtectedString = true, BinaryString = true, QDir = true, QFont = true }

-- Roblox datatypes the harness implements; a property of any other declared type accepts whatever it is given.
local DATATYPES = {
	Vector3 = true,
	Vector2 = true,
	CFrame = true,
	Color3 = true,
	UDim = true,
	UDim2 = true,
	Rect = true,
	NumberRange = true,
	NumberSequence = true,
	ColorSequence = true,
	Font = true,
	BrickColor = true,
	Ray = true,
	TweenInfo = true,
	DateTime = true,
}

local function assignError(key: string, expected: string, value: any): never
	local got = Types.typeof(value)
	local rec = recordOf(value)
	if rec then
		got = rec.className
	end
	error(`Unable to assign property {key}. {expected} expected, got {got}`, 0)
end

local function truncate(value: number): number
	return if value >= 0 then math.floor(value) else math.ceil(value)
end

-- Returns check(value) -> stored value, which raises when a script assigns the wrong type.
local function compileCheck(className: string, key: string, typeText: string?): (value: any) -> any
	local text = typeText or "any"
	local optional = string.sub(text, -1) == "?"
	local base = if optional then string.sub(text, 1, -2) else text
	local info = Reflection.property(className, key)
	local storage = info and info.storage

	if base == "number" then
		local convert: ((number) -> number)? = nil
		if storage == "Float32" then
			convert = Types.f32
		elseif storage == "Int32" or storage == "Int64" then
			convert = truncate
		end
		return function(value: any): any
			if type(value) ~= "number" then
				assignError(key, "number", value)
			end
			return if convert then convert(value) else value
		end
	elseif base == "string" or STRING_ALIASES[base] then
		return function(value: any): any
			if type(value) == "number" then
				-- Roblox coerces numbers assigned to string properties.
				return tostring(value)
			elseif type(value) ~= "string" then
				assignError(key, "string", value)
			end
			return value
		end
	elseif base == "boolean" then
		return function(value: any): any
			if type(value) ~= "boolean" then
				assignError(key, "boolean", value)
			end
			return value
		end
	elseif string.sub(base, 1, 4) == "Enum" and ApiDump.enumItems(string.sub(base, 5)) ~= nil then
		local enumName = string.sub(base, 5)
		return function(value: any): any
			-- An enum item's name or number is accepted in place of the item, as in Roblox.
			local item = Enums.coerce(enumName, value)
			if item == nil then
				if type(value) == "string" or type(value) == "number" then
					error(`Unable to assign property {key}. Invalid value {tostring(value)} for enum {enumName}`, 0)
				end
				assignError(key, "EnumItem", value)
			end
			return item
		end
	elseif DATATYPES[base] then
		return function(value: any): any
			if not Types.is(value, base) and not (optional and value == nil) then
				assignError(key, base, value)
			end
			return value
		end
	elseif ApiDump.hasClass(base) and ApiDump.isA(base, "Instance") then
		return function(value: any): any
			if value == nil then
				return nil
			end
			local rec = recordOf(value)
			if rec == nil then
				assignError(key, "Instance", value)
			elseif not isA(rec, base) then
				assignError(key, base, value)
			end
			return value
		end
	end
	return function(value: any): any
		return value
	end
end

-- The value a property holds when neither a mock nor the reflection database knows its default.
local function fallbackDefault(typeText: string?): any
	local text = typeText or "any"
	if string.sub(text, -1) == "?" then
		return nil
	end
	if text == "number" then
		return 0
	elseif text == "string" or STRING_ALIASES[text] then
		return ""
	elseif text == "boolean" then
		return false
	elseif text == "Vector3" then
		return Vector.Vector3.zero
	elseif text == "Vector2" then
		return Vector.Vector2.zero
	elseif text == "CFrame" then
		return CFrame.CFrame.identity
	elseif text == "Color3" then
		return Color.c3(0, 0, 0)
	elseif text == "UDim" then
		return Dim.udim(0, 0)
	elseif text == "UDim2" then
		return Dim.udim2(0, 0, 0, 0)
	elseif text == "Rect" then
		return Dim.Rect.new()
	elseif string.sub(text, 1, 4) == "Enum" then
		local first = Enums.first(string.sub(text, 5))
		if first ~= nil then
			return first
		end
	elseif ApiDump.hasClass(text) and ApiDump.isA(text, "Instance") then
		return nil
	end
	return Reflection.NONE
end

-- Member resolution ------------------------------------------------------------------------------------------------

local function classInfo(className: string): ClassInfo
	local info = classes[className]
	if info == nil then
		local chain = ApiDump.chain(className)
		local function hooks(root: { [string]: { any } }): { any }
			local list = {}
			-- Base classes first, so a subclass hook can refine what its ancestors set up.
			for i = #chain, 1, -1 do
				local registered: { any } = root[chain[i]] or {}
				for _, hook in registered do
					table.insert(list, hook)
				end
			end
			return list
		end
		info = {
			name = className,
			chain = chain,
			members = {},
			serverOnly = SERVER_ONLY[className] == true,
			isValueBase = table.find(chain, "ValueBase") ~= nil,
			createHooks = hooks(Mocks.createHooks),
			destroyHooks = hooks(Mocks.destroyHooks),
			parentHooks = hooks(Mocks.parentHooks),
			cloneHooks = hooks(Mocks.cloneHooks),
		}
		classes[className] = info
	end
	return info
end

local function makeMethod(name: string, impl: (rec: any, ...any) -> ...any): (...any) -> ...any
	return function(self: any, ...: any): ...any
		local rec = recordOf(self)
		if rec == nil then
			error(`Expected ':' not '.' calling member function {name}`, 2)
		end
		return impl(rec, ...)
	end
end

local function resolve(className: string, key: any): any
	if type(key) ~= "string" then
		return false
	end
	local chain = ApiDump.chain(className)
	for _, ancestor in chain do
		local properties = Mocks.properties[ancestor]
		if properties and properties[key] then
			return { kind = COMPUTED, get = properties[key].get, set = properties[key].set }
		end
		local methods = Mocks.methods[ancestor]
		if methods and methods[key] then
			return { kind = METHOD, fn = makeMethod(key, methods[key]) }
		end
		local callbacks = Mocks.callbacks[ancestor]
		if callbacks and callbacks[key] then
			return { kind = CALLBACK, onSet = callbacks[key] }
		end
	end
	local member = ApiDump.member(className, key)
	if member == nil then
		return false
	end
	if member.deprecated then
		return { kind = DEPRECATED, what = member.kind, use = member.deprecated }
	end
	if member.kind == "event" then
		return { kind = EVENT }
	elseif member.kind == "method" then
		return { kind = UNMOCKED, what = "method" }
	elseif member.kind == "callback" then
		return { kind = UNMOCKED, what = "callback" }
	end

	local default: any = Reflection.NONE
	local hasMockDefault = false
	for _, ancestor in chain do
		local defaults = Mocks.defaults[ancestor]
		if defaults and defaults[key] ~= nil then
			default = defaults[key]
			hasMockDefault = true
			break
		end
	end
	if not hasMockDefault then
		default = Reflection.default(className, key)
		if default == Reflection.NONE then
			default = fallbackDefault(member.type)
		end
	end
	local info = Reflection.property(className, key)
	return {
		kind = STORED,
		type = member.type,
		check = compileCheck(className, key, member.type),
		default = default,
		dynamicDefault = hasMockDefault and type(default) == "function",
		readOnly = info ~= nil and info.readOnly,
	}
end

local function memberOf(rec: any, key: any): any
	local members = rec.class.members
	local member = members[key]
	if member == nil then
		member = resolve(rec.className, key)
		members[key] = member
	end
	return member
end

local function failUnmocked(rec: any, key: string, member: any): never
	local message
	if member.kind == DEPRECATED then
		local hint = if type(member.use) == "string" then ` (use {member.use})` else ""
		message = `[harness] {rec.className}.{key} is deprecated in Roblox{hint}; the headless runtime refuses deprecated members`
	elseif member.what == "callback" then
		message = `[harness] the callback {rec.className}.{key} is a real Roblox API that the headless runtime does not mock yet. `
			.. `Add m.callback("{rec.className}", "{key}", ...) in tools/harness/mocks/ (see tools/harness/README.md)`
	else
		message = `[harness] {rec.className}:{key}() is a real Roblox API that the headless runtime does not mock yet. `
			.. `Add m.method("{rec.className}", "{key}", function(rec, ...) end) in tools/harness/mocks/ `
			.. "(see tools/harness/README.md)"
	end
	rec.world:violation(message)
	error(message, 0)
end

local function readStored(rec: any, key: string, member: any): any
	local value = rec.props[key]
	if value ~= nil then
		return value
	end
	if rec.assigned and rec.assigned[key] then
		-- Explicitly assigned nil (object references).
		return nil
	end
	local default = member.default
	if member.dynamicDefault then
		return default(rec)
	elseif default == Reflection.NONE then
		local message = `[harness] {rec.className}.{key} has no known default value in the headless runtime. `
			.. `Give it one with m.default("{rec.className}", "{key}", ...) in tools/harness/mocks/Defaults.luau`
		rec.world:violation(message)
		error(message, 0)
	end
	return default
end

local function index(self: any, key: any): any
	local rec = getmetatable(self).__rec
	local members = rec.class.members
	local member = members[key]
	if member == nil then
		member = resolve(rec.className, key)
		members[key] = member
	end
	if member then
		local kind = member.kind
		if kind == STORED then
			return readStored(rec, key, member)
		elseif kind == METHOD then
			return member.fn
		elseif kind == COMPUTED then
			return member.get(rec)
		elseif kind == EVENT then
			return eventSignal(rec, key)
		elseif kind == CALLBACK then
			error(`{key} is a callback member of {rec.className}; you can only set the callback value, get is not available`, 2)
		end
		failUnmocked(rec, key, member)
	end
	if type(key) == "string" then
		local child = findChild(rec, key, rec.world.scheduler.current)
		if child ~= nil then
			return child.proxy
		end
	end
	error(`{tostring(key)} is not a valid member of {describe(rec)}`, 2)
end

local function writeStored(rec: any, key: string, value: any, member: any)
	local stored = member.check(value)
	local old
	if rec.watched then
		old = readStored(rec, key, member)
	end
	rec.props[key] = stored
	if stored == nil then
		if rec.assigned == nil then
			rec.assigned = {}
		end
		rec.assigned[key] = true
	end
	if rec.watched and old ~= stored then
		notifyChanged(rec, key, stored)
	end
end

local function newindex(self: any, key: any, value: any)
	local rec = getmetatable(self).__rec
	local members = rec.class.members
	local member = members[key]
	if member == nil then
		member = resolve(rec.className, key)
		members[key] = member
	end
	if member then
		local kind = member.kind
		if kind == STORED then
			if member.readOnly then
				error(`Unable to assign property {key}. Property is read only`, 2)
			end
			return writeStored(rec, key, value, member)
		elseif kind == COMPUTED then
			if member.set == nil then
				error(`Unable to assign property {key}. Property is read only`, 2)
			end
			return member.set(rec, value)
		elseif kind == CALLBACK then
			if value ~= nil and type(value) ~= "function" then
				error(`Unable to assign callback {key}. function expected, got {Types.typeof(value)}`, 2)
			end
			if rec.callbacks == nil then
				rec.callbacks = {}
			end
			rec.callbacks[key] = value
			return member.onSet(rec, value)
		elseif kind == UNMOCKED or kind == DEPRECATED then
			failUnmocked(rec, key, member)
		end
		error(`{key} cannot be assigned to`, 2)
	end
	error(`{tostring(key)} is not a valid member of {describe(rec)}`, 2)
end

local function instanceToString(self: any): string
	return getmetatable(self).__rec.name
end

-- Creation ---------------------------------------------------------------------------------------------------------

local function newRecord(world: any, className: string): any
	if not ApiDump.hasClass(className) then
		error(`Unable to create an Instance of type "{className}"`, 0)
	end
	nextId += 1
	local proxy = newproxy(true)
	local rec = {
		proxy = proxy,
		id = nextId,
		className = className,
		class = classInfo(className),
		world = world,
		name = className,
		parent = nil,
		children = {},
		props = {},
		destroyed = false,
		parentLocked = false,
		watched = false,
		localTo = nil,
	}
	local mt = getmetatable(proxy) :: any
	mt.__index = index
	mt.__newindex = newindex
	mt.__tostring = instanceToString
	mt.__type = "Instance"
	mt.__rec = rec
	return rec
end

-- Creates an Instance of any class the API definitions declare (creatability is the caller's business).
-- The new instance belongs to the running context: made by a client it is invisible to everyone else. Harness code
-- passes `owner` to decide that itself: a client context, or false for "replicated to everyone".
function Instances.create(world: any, className: string, owner: any): any
	local rec = newRecord(world, className)
	if owner == nil then
		owner = world.scheduler.current
	end
	if isClient(owner) then
		rec.localTo = owner
	end
	for _, hook in rec.class.createHooks do
		hook(rec)
	end
	return rec
end

-- Per-instance scratch state for mocks (remote queues, tween progress, ...).
function Instances.state(rec: any): { [string]: any }
	local state = rec.state
	if state == nil then
		state = {}
		rec.state = state
	end
	return state
end

-- Harness-side property access: no read-only check, no type check, no Changed signal.
function Instances.rawSet(rec: any, key: string, value: any)
	rec.props[key] = value
end

-- Sets a property the way a script would, but ignoring read-only, and fires the change signals.
function Instances.set(rec: any, key: string, value: any)
	local member = memberOf(rec, key)
	if not member or member.kind ~= STORED then
		error(`[harness] {rec.className}.{key} is not a stored property`, 0)
	end
	writeStored(rec, key, value, member)
end

function Instances.get(rec: any, key: string): any
	local member = memberOf(rec, key)
	if not member then
		error(`[harness] {rec.className}.{key} is not a member`, 0)
	elseif member.kind == STORED then
		return readStored(rec, key, member)
	elseif member.kind == COMPUTED then
		return member.get(rec)
	end
	error(`[harness] {rec.className}.{key} is not a property`, 0)
end

-- What kind of member `key` is for this class: "method", "property", "event", "callback", "unmocked" or nil.
function Instances.memberKind(rec: any, key: string): string?
	local member = memberOf(rec, key)
	if not member then
		return nil
	end
	local kind = member.kind
	if kind == METHOD then
		return "method"
	elseif kind == EVENT then
		return "event"
	elseif kind == CALLBACK then
		return "callback"
	elseif kind == UNMOCKED or kind == DEPRECATED then
		return "unmocked"
	end
	return "property"
end

-- The declared type of a stored property ("Vector3", "EnumMaterial", "number", ...), or nil.
function Instances.propertyType(rec: any, key: string): string?
	local member = memberOf(rec, key)
	if member and member.kind == STORED then
		return member.type or "any"
	end
	return nil
end

-- The signal of an API event, created on first use.
function Instances.signal(rec: any, eventName: string): any
	local member = memberOf(rec, eventName)
	if not member or member.kind ~= EVENT then
		local known = table.concat(ApiDump.events(rec.className), ", ")
		error(`[harness] "{eventName}" is not an event of {rec.className}. Events: {known}`, 0)
	end
	return eventSignal(rec, eventName)
end

-- Hierarchy --------------------------------------------------------------------------------------------------------

local function wakeWaiters(parent: any, child: any)
	local waiters = parent.waiters
	if waiters == nil then
		return
	end
	local list = waiters[child.name]
	if list == nil then
		return
	end
	local scheduler = parent.world.scheduler
	local remaining = {}
	for _, waiter in list do
		if waiter.done then
			continue
		elseif visibleTo(child, waiter.ctx) then
			waiter.done = true
			scheduler:defer(waiter.thread, child.proxy)
		else
			table.insert(remaining, waiter)
		end
	end
	waiters[child.name] = if #remaining > 0 then remaining else nil
end

local function fireDescendantEvent(eventName: string, from: any, subjects: { any })
	local ancestor = from
	while ancestor ~= nil do
		local signal = ancestor.signals and ancestor.signals[eventName]
		if signal then
			for _, subject in subjects do
				fireAbout(signal, subject, subject.proxy)
			end
		end
		ancestor = ancestor.parent
	end
end

local function setParent(rec: any, newParent: any)
	local old = rec.parent
	if old == newParent then
		return
	end
	if rec.parentLocked then
		local target = if newParent then newParent.name else "NULL"
		local current = if old then old.name else "NULL"
		error(`The Parent property of {rec.name} is locked, current parent: {current}, new parent {target}`, 0)
	end
	if newParent == rec then
		error(`Attempt to set {fullName(rec)} as its own parent`, 0)
	elseif newParent ~= nil and isDescendantOf(newParent, rec) then
		error(
			`Attempt to set parent of {fullName(rec)} to {fullName(newParent)} would result in circular reference`,
			0
		)
	end
	local world = rec.world
	if rec.className == "DataModel" or (old ~= nil and old == world.gameRec and world.services[rec.className] == rec) then
		error(`Cannot change Parent of type {rec.className}`, 0)
	end

	-- The subtree matters to DescendantAdded / AncestryChanged listeners and to whoever tracks what is inside the
	-- DataModel (tags, scripts that start when they arrive in a running container).
	local subjects = { rec }
	if #rec.children > 0 then
		collectDescendants(rec, nil, subjects)
	end
	local wasInGame = inGame(rec)

	if old ~= nil then
		if world.descendantSignals > 0 then
			fireDescendantEvent("DescendantRemoving", old, subjects)
		end
		local position = table.find(old.children, rec)
		if position then
			table.remove(old.children, position)
		end
	end
	rec.parent = newParent
	if newParent ~= nil then
		table.insert(newParent.children, rec)
	end

	if old ~= nil then
		local signal = old.signals and old.signals.ChildRemoved
		if signal then
			fireAbout(signal, rec, rec.proxy)
		end
	end
	if newParent ~= nil then
		local signal = newParent.signals and newParent.signals.ChildAdded
		if signal then
			fireAbout(signal, rec, rec.proxy)
		end
		wakeWaiters(newParent, rec)
		if world.descendantSignals > 0 then
			fireDescendantEvent("DescendantAdded", newParent, subjects)
		end
	end
	if world.ancestrySignals > 0 then
		local parentProxy = newParent and newParent.proxy
		for _, subject in subjects do
			local signal = subject.signals and subject.signals.AncestryChanged
			if signal then
				Signal.fire(signal, rec.proxy, parentProxy)
			end
		end
	end
	notifyChanged(rec, "Parent", newParent and newParent.proxy)

	local nowInGame = inGame(rec)
	if nowInGame ~= wasInGame then
		for _, watcher in world.membershipWatchers do
			watcher(subjects, nowInGame)
		end
	end
	for _, hook in rec.class.parentHooks do
		hook(rec, old)
	end
end
Instances.setParent = setParent

local function disconnectAll(rec: any)
	for _, group in { rec.signals, rec.propSignals, rec.attrSignals, rec.extraSignals } do
		for _, signal in group do
			Signal.disconnectAll(signal)
		end
	end
	rec.waiters = nil
end

local function destroy(rec: any)
	if rec.destroyed then
		return
	end
	rec.destroyed = true
	local destroying = rec.signals and rec.signals.Destroying
	if destroying then
		Signal.fireForced(destroying)
	end
	setParent(rec, nil)
	rec.parentLocked = true
	for _, child in table.clone(rec.children) do
		destroy(child)
	end
	for _, hook in rec.class.destroyHooks do
		hook(rec)
	end
	disconnectAll(rec)
end
Instances.destroy = destroy

local function cloneInto(rec: any, map: { [any]: any }): any
	local copy = newRecord(rec.world, rec.className)
	local ctx = rec.world.scheduler.current
	if isClient(ctx) then
		copy.localTo = ctx
	end
	-- Creation hooks first: they set up a blank instance, and the copied state below must win over that.
	for _, hook in copy.class.createHooks do
		hook(copy)
	end
	copy.name = rec.name
	copy.props = table.clone(rec.props)
	copy.assigned = rec.assigned and table.clone(rec.assigned)
	copy.attributes = rec.attributes and table.clone(rec.attributes)
	copy.source = rec.source
	copy.sourcePath = rec.sourcePath
	map[rec.proxy] = copy
	for _, hook in copy.class.cloneHooks do
		hook(copy, rec)
	end
	for _, child in rec.children do
		if child.props.Archivable ~= false then
			local childCopy = cloneInto(child, map)
			childCopy.parent = copy
			table.insert(copy.children, childCopy)
		end
	end
	return copy
end

local function clone(rec: any): any
	if rec.props.Archivable == false then
		return nil
	end
	local map: { [any]: any } = {}
	local copy = cloneInto(rec, map)
	-- References that pointed inside the original subtree must point inside the copy.
	for _, cloned in map do
		for key, value in cloned.props do
			local target = map[value]
			if target ~= nil then
				cloned.props[key] = target.proxy
			end
		end
	end
	return copy
end
Instances.clone = clone

-- Attributes -------------------------------------------------------------------------------------------------------

local ATTRIBUTE_TYPES = {
	string = true,
	boolean = true,
	number = true,
	UDim = true,
	UDim2 = true,
	BrickColor = true,
	Color3 = true,
	Vector2 = true,
	Vector3 = true,
	CFrame = true,
	NumberSequence = true,
	ColorSequence = true,
	NumberRange = true,
	Rect = true,
	Font = true,
	EnumItem = true,
}

local function checkAttributeName(name: any)
	if type(name) ~= "string" then
		error(`Attribute name must be a string, got {Types.typeof(name)}`, 0)
	elseif #name == 0 or #name > 100 then
		error("Attribute name must be between 1 and 100 characters", 0)
	elseif string.find(name, "[^%w_]") then
		error(`Attribute name "{name}" contains characters other than letters, digits and underscores`, 0)
	elseif string.sub(name, 1, 3) == "RBX" then
		error("Attribute names starting with RBX are reserved", 0)
	end
end

-- Base Instance behaviour ------------------------------------------------------------------------------------------

local m = Mocks.api

local function expectString(value: any, position: number, method: string): string
	if type(value) ~= "string" then
		error(`invalid argument #{position} to '{method}' (string expected, got {Types.typeof(value)})`, 0)
	end
	return value
end

local function proxies(records: { any }): { any }
	local list = table.create(#records)
	for i, rec in records do
		list[i] = rec.proxy
	end
	return list
end

m.property("Instance", "Name", function(rec: any): any
	return rec.name
end, function(rec: any, value: any)
	if type(value) == "number" then
		value = tostring(value)
	elseif type(value) ~= "string" then
		assignError("Name", "string", value)
	end
	if rec.name ~= value then
		rec.name = value
		notifyChanged(rec, "Name", value)
		if rec.parent ~= nil then
			wakeWaiters(rec.parent, rec)
		end
	end
end)

m.property("Instance", "ClassName", function(rec: any): any
	return rec.className
end)

m.property("Instance", "Parent", function(rec: any): any
	local parent = rec.parent
	return parent and parent.proxy
end, function(rec: any, value: any)
	local parent = nil
	if value ~= nil then
		parent = recordOf(value)
		if parent == nil then
			assignError("Parent", "Instance", value)
		end
	end
	setParent(rec, parent)
end)

m.methods("Instance", {
	Destroy = function(rec: any)
		destroy(rec)
	end,
	Clone = function(rec: any): any
		local copy = clone(rec)
		return copy and copy.proxy
	end,
	ClearAllChildren = function(rec: any)
		for _, child in childrenFor(rec, currentContext(rec)) do
			destroy(child)
		end
	end,
	GetChildren = function(rec: any): any
		return proxies(childrenFor(rec, currentContext(rec)))
	end,
	GetDescendants = function(rec: any): any
		local out = {}
		collectDescendants(rec, currentContext(rec), out)
		return proxies(out)
	end,
	FindFirstChild = function(rec: any, name: any, recursive: any): any
		expectString(name, 1, "FindFirstChild")
		local ctx = currentContext(rec)
		local found = findChild(rec, name, ctx)
		if found == nil and recursive then
			local out = {}
			collectDescendants(rec, ctx, out)
			for _, descendant in out do
				if descendant.name == name then
					found = descendant
					break
				end
			end
		end
		return found and found.proxy
	end,
	FindFirstChildOfClass = function(rec: any, className: any): any
		expectString(className, 1, "FindFirstChildOfClass")
		for _, child in childrenFor(rec, currentContext(rec)) do
			if child.className == className then
				return child.proxy
			end
		end
		return nil
	end,
	FindFirstChildWhichIsA = function(rec: any, className: any, recursive: any): any
		expectString(className, 1, "FindFirstChildWhichIsA")
		local ctx = currentContext(rec)
		local candidates = childrenFor(rec, ctx)
		if recursive then
			candidates = {}
			collectDescendants(rec, ctx, candidates)
		end
		for _, child in candidates do
			if isA(child, className) then
				return child.proxy
			end
		end
		return nil
	end,
	FindFirstDescendant = function(rec: any, name: any): any
		expectString(name, 1, "FindFirstDescendant")
		local out = {}
		collectDescendants(rec, currentContext(rec), out)
		for _, descendant in out do
			if descendant.name == name then
				return descendant.proxy
			end
		end
		return nil
	end,
	FindFirstAncestor = function(rec: any, name: any): any
		expectString(name, 1, "FindFirstAncestor")
		local current = rec.parent
		while current ~= nil do
			if current.name == name then
				return current.proxy
			end
			current = current.parent
		end
		return nil
	end,
	FindFirstAncestorOfClass = function(rec: any, className: any): any
		expectString(className, 1, "FindFirstAncestorOfClass")
		local current = rec.parent
		while current ~= nil do
			if current.className == className then
				return current.proxy
			end
			current = current.parent
		end
		return nil
	end,
	FindFirstAncestorWhichIsA = function(rec: any, className: any): any
		expectString(className, 1, "FindFirstAncestorWhichIsA")
		local current = rec.parent
		while current ~= nil do
			if isA(current, className) then
				return current.proxy
			end
			current = current.parent
		end
		return nil
	end,
	WaitForChild = function(rec: any, name: any, timeout: any): any
		expectString(name, 1, "WaitForChild")
		if timeout ~= nil and type(timeout) ~= "number" then
			error(`invalid argument #2 to 'WaitForChild' (number expected, got {Types.typeof(timeout)})`, 0)
		end
		local world = rec.world
		local scheduler = world.scheduler
		local ctx = scheduler.current
		local found = findChild(rec, name, ctx)
		if found ~= nil then
			return found.proxy
		end
		local thread = scheduler:currentThread(`{fullName(rec)}:WaitForChild("{name}")`)
		local waiter = { thread = thread, ctx = ctx, done = false }
		if rec.waiters == nil then
			rec.waiters = {}
		end
		if rec.waiters[name] == nil then
			rec.waiters[name] = {}
		end
		table.insert(rec.waiters[name], waiter)
		if timeout ~= nil then
			scheduler:after(timeout, function()
				if not waiter.done then
					waiter.done = true
					scheduler:run(thread, nil)
				end
			end)
		else
			local where = Errors.traceback(2)
			scheduler:after(5, function()
				if not waiter.done and not (ctx and ctx.dead) then
					world:log(
						"warning",
						ctx,
						`Infinite yield possible on '{fullName(rec)}:WaitForChild("{name}")'`,
						where
					)
				end
			end)
		end
		return coroutine.yield()
	end,
	IsA = function(rec: any, className: any): any
		expectString(className, 1, "IsA")
		return isA(rec, className)
	end,
	IsDescendantOf = function(rec: any, ancestor: any): any
		local ancestorRec = recordOf(ancestor)
		if ancestorRec == nil then
			-- Roblox treats nil as "the root above everything that has no parent".
			return ancestor == nil and rec.parent == nil
		end
		return isDescendantOf(rec, ancestorRec)
	end,
	IsAncestorOf = function(rec: any, descendant: any): any
		local descendantRec = recordOf(descendant)
		return descendantRec ~= nil and isDescendantOf(descendantRec, rec)
	end,
	GetFullName = function(rec: any): any
		return fullName(rec)
	end,
	GetDebugId = function(rec: any): any
		return tostring(rec.id)
	end,
	GetActor = function(): any
		return nil
	end,
	GetAttribute = function(rec: any, name: any): any
		expectString(name, 1, "GetAttribute")
		return rec.attributes and rec.attributes[name]
	end,
	GetAttributes = function(rec: any): any
		return if rec.attributes then table.clone(rec.attributes) else {}
	end,
	SetAttribute = function(rec: any, name: any, value: any)
		checkAttributeName(name)
		if value ~= nil and not ATTRIBUTE_TYPES[Types.typeof(value)] then
			local got = if recordOf(value) then "Instance" else Types.typeof(value)
			error(`{got} is not a supported attribute type`, 0)
		end
		if rec.attributes == nil then
			rec.attributes = {}
		end
		local old = rec.attributes[name]
		if old == value then
			return
		end
		rec.attributes[name] = value
		local signals = rec.signals
		if signals and signals.AttributeChanged then
			Signal.fire(signals.AttributeChanged, name)
		end
		local signal = rec.attrSignals and rec.attrSignals[name]
		if signal then
			Signal.fire(signal)
		end
	end,
	GetAttributeChangedSignal = function(rec: any, name: any): any
		expectString(name, 1, "GetAttributeChangedSignal")
		if rec.attrSignals == nil then
			rec.attrSignals = {}
		end
		local signal = rec.attrSignals[name]
		if signal == nil then
			signal = Signal.new(rec.world.scheduler, `{rec.className}.AttributeChanged({name})`)
			rec.attrSignals[name] = signal
		end
		return signal
	end,
	GetPropertyChangedSignal = function(rec: any, name: any): any
		expectString(name, 1, "GetPropertyChangedSignal")
		local member = memberOf(rec, name)
		if not member or (member.kind ~= STORED and member.kind ~= COMPUTED) then
			error(`{name} is not a valid property name.`, 0)
		end
		if rec.propSignals == nil then
			rec.propSignals = {}
		end
		local signal = rec.propSignals[name]
		if signal == nil then
			signal = Signal.new(rec.world.scheduler, `{rec.className}.{name}Changed`)
			rec.propSignals[name] = signal
			rec.watched = true
		end
		return signal
	end,
})

-- Registers a mock-owned signal so that Destroy disconnects it too.
function Instances.trackSignal(rec: any, signal: any)
	if rec.extraSignals == nil then
		rec.extraSignals = {}
	end
	table.insert(rec.extraSignals, signal)
end

-- Resolves "A.B.C" below `rec` as seen by `ctx`; returns the record or nil plus the name that was not found.
function Instances.resolvePath(rec: any, path: string, ctx: any): (any, string?)
	local current = rec
	for name in string.gmatch(path, "[^%.]+") do
		local child = findChild(current, name, ctx)
		if child == nil then
			return nil, name
		end
		current = child
	end
	return current, nil
end

return Instances
