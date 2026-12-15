--!strict
-- Registry of class behaviour: everything an Instance does beyond storing properties.
--
-- A mock file (tools/harness/mocks/<Name>.luau) returns `function(m) ... end` and declares members with the API
-- below. Registration is static (per class, shared by every world); implementations receive the instance's record
-- `rec` first (rec.proxy is the Instance scripts see, rec.world the world it lives in), so all state lives in the
-- world or the record, never in the mock module.
--
--   m.method("Players", "GetPlayers", function(rec, ...) ... end)
--   m.property("Players", "LocalPlayer", function(rec) ... end, function(rec, value) ... end)
--   m.default("Camera", "FieldOfView", 70)                 -- value, or function(rec) -> value
--   m.callback("RemoteFunction", "OnServerInvoke", function(rec, fn) ... end)
--   m.onCreate("Humanoid", function(rec) ... end)
--   m.onWorld(function(world) ... end)                      -- per-world state and scenario-facing controls
--
-- Members are looked up through the class hierarchy, most derived class first.

export type Getter = (rec: any) -> any
export type Setter = (rec: any, value: any) -> ()
export type Hook = (rec: any) -> ()

local Mocks = {
	methods = {} :: { [string]: { [string]: any } },
	properties = {} :: { [string]: { [string]: { get: Getter, set: Setter? } } },
	defaults = {} :: { [string]: { [string]: any } },
	callbacks = {} :: { [string]: { [string]: any } },
	createHooks = {} :: { [string]: { Hook } },
	destroyHooks = {} :: { [string]: { Hook } },
	parentHooks = {} :: { [string]: { any } },
	cloneHooks = {} :: { [string]: { any } },
	worldHooks = {} :: { (world: any) -> () },
	loaded = false,
}

local function bucket(root: { [string]: any }, className: string): any
	local entry = root[className]
	if entry == nil then
		entry = {}
		root[className] = entry
	end
	return entry
end

local m = {}

-- Raises a Roblox-style engine error (no "Script:line:" prefix; the traceback carries the location).
function m.fail(message: string): never
	error(message, 0)
end

function m.method(className: string, name: string, impl: (rec: any, ...any) -> ...any)
	bucket(Mocks.methods, className)[name] = impl
end

function m.methods(className: string, impls: { [string]: (rec: any, ...any) -> ...any })
	for name, impl in impls do
		m.method(className, name, impl)
	end
end

-- Methods that exist but have nothing to do in a headless run (Sound:Play, ParticleEmitter:Emit, ...).
function m.noop(className: string, names: { string })
	for _, name in names do
		m.method(className, name, function() end)
	end
end

-- A property implemented by the harness. Without a setter it is read-only.
function m.property(className: string, name: string, get: Getter, set: Setter?)
	bucket(Mocks.properties, className)[name] = { get = get, set = set }
end

-- The value a stored property has until a script assigns it, for properties whose engine default the reflection
-- database does not know (or gets wrong for a headless run). `value` may be a function (rec) -> any.
function m.default(className: string, name: string, value: any)
	bucket(Mocks.defaults, className)[name] = value
end

function m.defaults(className: string, values: { [string]: any })
	for name, value in values do
		m.default(className, name, value)
	end
end

-- A callback member (RemoteFunction.OnServerInvoke, MarketplaceService.ProcessReceipt): write-only for scripts.
-- `onSet(rec, fn)` runs after every assignment; the current function is kept in rec.callbacks[name].
function m.callback(className: string, name: string, onSet: ((rec: any, fn: any) -> ())?)
	bucket(Mocks.callbacks, className)[name] = onSet or function() end
end

-- Called when an instance of the class (or a subclass) is created, cloned or destroyed, or changes parent.
function m.onCreate(className: string, hook: Hook)
	table.insert(bucket(Mocks.createHooks, className), hook)
end

function m.onClone(className: string, hook: (rec: any, original: any) -> ())
	table.insert(bucket(Mocks.cloneHooks, className), hook)
end

function m.onDestroy(className: string, hook: Hook)
	table.insert(bucket(Mocks.destroyHooks, className), hook)
end

function m.onParent(className: string, hook: (rec: any, oldParent: any) -> ())
	table.insert(bucket(Mocks.parentHooks, className), hook)
end

-- Called once for every world right after its DataModel is created; add world state and test controls here.
function m.onWorld(hook: (world: any) -> ())
	table.insert(Mocks.worldHooks, hook)
end

Mocks.api = m

export type Api = typeof(m)

-- Runs every mock installer once per process.
function Mocks.load(installers: { (api: Api) -> () })
	if Mocks.loaded then
		return
	end
	Mocks.loaded = true
	for _, install in installers do
		install(m)
	end
end

return Mocks
