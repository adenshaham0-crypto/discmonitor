-- Registry of everything the harness adds on top of Lune's bare Instances.
--
-- A mock file (tools/harness/mocks/<Name>.luau) returns `function(m) ... end` and declares members with the `m`
-- API below.  Registration is static (per class, shared by every world); implementations receive the world `w` they
-- are running in as first argument, so all state lives in `w` / `w.cloud`, never in the mock module.
--
--   m.method("Players", "GetPlayers", function(w, self, ...) ... end)
--   m.property("Players", "LocalPlayer", function(w, self) ... end, function(w, self, value) ... end)
--   m.default("Camera", "ViewportSize", function(w, self) ... end)     -- only used when Lune has no value
--   m.onWorld(function(w) ... end)                                     -- per-world state
--   m.onHarness(function(h, internals) ... end)                        -- scenario API (h.market, h.dataStores, ...)
--
-- Members are looked up through the class hierarchy, most derived class first.

local Mocks = {
	methods = {} :: { [string]: { [string]: any } },
	properties = {} :: { [string]: { [string]: { get: any, set: any? } } },
	defaults = {} :: { [string]: { [string]: any } },
	destroyHooks = {} :: { [string]: { any } },
	worldHooks = {} :: { any },
	harnessHooks = {} :: { any },
	loaded = false,
}

local function bucket(root, className: string)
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

function m.method(className: string, name: string, impl: (w: any, self: any, ...any) -> ...any)
	bucket(Mocks.methods, className)[name] = impl
end

function m.methods(className: string, impls: { [string]: any })
	for name, impl in impls do
		m.method(className, name, impl)
	end
end

-- Methods that exist but have nothing to do in a headless run (Sound:Play, GuiObject:TweenPosition, ...).
function m.noop(className: string, names: { string })
	for _, name in names do
		m.method(className, name, function() end)
	end
end

-- A property implemented by the harness.  Without a setter it is read-only.
function m.property(
	className: string,
	name: string,
	get: (w: any, self: any) -> any,
	set: ((w: any, self: any, value: any) -> ())?
)
	bucket(Mocks.properties, className)[name] = { get = get, set = set }
end

-- Fallback value for a property Lune cannot provide (computed, aliased or newer than its database).
-- `value` may be a function (w, self) -> any.  A script-assigned value always wins over the default.
function m.default(className: string, name: string, value: any)
	bucket(Mocks.defaults, className)[name] = value
end

function m.defaults(className: string, values: { [string]: any })
	for name, value in values do
		m.default(className, name, value)
	end
end

-- Called when an instance of the class (or a subclass) is destroyed.
function m.onDestroy(className: string, hook: (w: any, self: any) -> ())
	table.insert(bucket(Mocks.destroyHooks, className), hook)
end

-- Called once for every world (server run) right after its DataModel is loaded.
function m.onWorld(hook: (w: any) -> ())
	table.insert(Mocks.worldHooks, hook)
end

-- Called once per Harness.new; add scenario-facing API to `h` here.  `internals.world()` returns the live world.
function m.onHarness(hook: (h: any, internals: any) -> ())
	table.insert(Mocks.harnessHooks, hook)
end

Mocks.api = m

-- Loads every mock named in mocks/List.luau.  `modules` exposes the core modules as m.Instances, m.Signal, ...
function Mocks.load(modules: { [string]: any })
	if Mocks.loaded then
		return
	end
	Mocks.loaded = true
	for name, module in modules do
		(m :: any)[name] = module
	end
	local list = require("../mocks/List") :: { string }
	for _, name in list do
		local install = (require)("../mocks/" .. name)
		if type(install) ~= "function" then
			error(`[harness] tools/harness/mocks/{name}.luau must return function(m) ... end`, 0)
		end
		install(m)
	end
end

return Mocks
