--!strict
-- Builds the global environment a simulated script runs in.
--
-- Three layers, like Roblox:
--   world   : datatypes, Enum, Instance, task, os/tick/time bound to the virtual clock (shared by every context)
--   context : game/workspace, print/warn, _G and shared (one set per server / client "VM")
--   script  : `script` and `require` (string requires resolve relative to that script)
-- Scripts are loaded with injectGlobals = false, so nothing from Lune leaks in: a global that is not listed here
-- is nil, and Roblox globals the harness does not implement are stubs that fail loudly when used.
-- Each script gets a flat copy of the globals (no __index chain), so reading `math` or `task` is one table lookup.

local ApiDump = require("./ApiDump")
local CFrame = require("../datatypes/CFrame")
local Color = require("../datatypes/Color")
local DateTime = require("../datatypes/DateTime")
local Dim = require("../datatypes/Dim")
local Enums = require("./Enums")
local Errors = require("./Errors")
local Font = require("../datatypes/Font")
local Instances = require("./Instances")
local Params = require("../datatypes/Params")
local Random = require("../datatypes/Random")
local TweenInfo = require("../datatypes/TweenInfo")
local Types = require("./Types")
local Vector = require("../datatypes/Vector")

local Environment = {}

local function formatArgs(...: any): string
	local count = select("#", ...)
	local parts = table.create(count)
	for i = 1, count do
		parts[i] = tostring((select(i, ...)))
	end
	return table.concat(parts, " ")
end

local function finishPcall(ok: boolean, ...: any): (boolean, ...any)
	if ok then
		return true, ...
	end
	return false, Errors.clean((...))
end

local function expectCallable(value: any, name: string, position: number)
	local kind = type(value)
	if kind ~= "function" and kind ~= "thread" then
		error(`invalid argument #{position} to '{name}' (function or thread expected)`, 3)
	end
end

-- A Roblox global the harness knows about but does not implement: indexing or calling it explains what to do.
local function stub(world: any, name: string): any
	local function fail(suffix: string): never
		local message = `[harness] the Roblox global {name}{suffix} is not mocked by the headless runtime `
			.. "(add it in tools/harness/core/Environment.luau)"
		world:violation(message)
		error(message, 0)
	end
	return setmetatable({}, {
		__index = function(_: any, key: any): any
			return fail("." .. tostring(key))
		end,
		__newindex = function(_: any, key: any)
			fail("." .. tostring(key))
		end,
		__call = function(): any
			return fail("()")
		end,
	})
end

local function buildCoroutine(scheduler: any): any
	local function finishResume(ok: boolean, ...: any): (boolean, ...any)
		if ok then
			return true, ...
		end
		local failure: any = ...
		return false, failure.value
	end
	local function finishWrap(ok: boolean, ...: any): ...any
		if ok then
			return ...
		end
		local failure: any = ...
		error(failure.value, 0)
	end
	return table.freeze({
		create = function(fn: any): thread
			if type(fn) ~= "function" then
				error("invalid argument #1 to 'create' (function expected)", 2)
			end
			return scheduler:create(scheduler.current, fn)
		end,
		wrap = function(fn: any): any
			if type(fn) ~= "function" then
				error("invalid argument #1 to 'wrap' (function expected)", 2)
			end
			local thread = scheduler:create(scheduler.current, fn)
			return function(...: any): ...any
				return finishWrap(scheduler:resume(thread, ...))
			end
		end,
		resume = function(thread: any, ...: any): (boolean, ...any)
			if type(thread) ~= "thread" then
				error("invalid argument #1 to 'resume' (thread expected)", 2)
			end
			return finishResume(scheduler:resume(thread, ...))
		end,
		close = function(thread: any): (boolean, any)
			if type(thread) ~= "thread" then
				error("invalid argument #1 to 'close' (thread expected)", 2)
			end
			local info = scheduler.threads[thread]
			if info then
				info.cancelled = true
			end
			return coroutine.close(thread)
		end,
		yield = coroutine.yield,
		status = coroutine.status,
		running = coroutine.running,
		isyieldable = coroutine.isyieldable,
	})
end

local function buildTask(scheduler: any): any
	return table.freeze({
		spawn = function(fn: any, ...: any): thread
			expectCallable(fn, "spawn", 1)
			return scheduler:spawn(fn, ...)
		end,
		defer = function(fn: any, ...: any): thread
			expectCallable(fn, "defer", 1)
			return scheduler:defer(fn, ...)
		end,
		delay = function(seconds: any, fn: any, ...: any): thread
			if seconds ~= nil and type(seconds) ~= "number" then
				error("invalid argument #1 to 'delay' (number expected)", 2)
			end
			expectCallable(fn, "delay", 2)
			return scheduler:delay(seconds or 0, fn, ...)
		end,
		wait = function(seconds: any): number
			if seconds ~= nil and type(seconds) ~= "number" then
				error("invalid argument #1 to 'wait' (number expected)", 2)
			end
			return scheduler:wait(seconds)
		end,
		cancel = function(thread: any)
			if type(thread) ~= "thread" then
				error("invalid argument #1 to 'cancel' (thread expected)", 2)
			end
			scheduler:cancel(thread)
		end,
		-- Parallel Luau is not simulated: everything already runs serially.
		synchronize = function() end,
		desynchronize = function() end,
	})
end

local function buildDebug(): any
	return table.freeze({
		traceback = function(a: any, b: any, _c: any): string
			if type(a) == "thread" then
				local trace = Errors.traceback(a)
				return if type(b) == "string" then b .. "\n" .. trace else trace
			end
			local level: number = if type(b) == "number" then b else 1
			local trace = Errors.traceback(level + 1)
			if a ~= nil then
				return tostring(a) .. "\n" .. trace
			end
			return trace
		end,
		info = debug.info,
		profilebegin = function() end,
		profileend = function() end,
		setmemorycategory = function() end,
		resetmemorycategory = function() end,
		getmemorycategory = function(): string
			return "Default"
		end,
	})
end

local BASE_LIBRARY = {
	"assert",
	"error",
	"setmetatable",
	"ipairs",
	"pairs",
	"next",
	"rawequal",
	"rawget",
	"rawset",
	"rawlen",
	"select",
	"tonumber",
	"tostring",
	"type",
	"unpack",
	"newproxy",
	"gcinfo",
	"math",
	"string",
	"table",
	"bit32",
	"utf8",
	"buffer",
	"vector",
}

-- Globals shared by every context of a world.
function Environment.world(world: any): { [string]: any }
	if world.globals then
		return world.globals
	end
	local scheduler = world.scheduler
	local globals: { [string]: any } = {}
	local host: { [string]: any } = getfenv() :: any

	for _, name in BASE_LIBRARY do
		globals[name] = host[name]
	end
	globals._VERSION = "Luau"
	globals.typeof = Types.typeof
	globals.getmetatable = Types.getmetatable
	globals.pcall = function(fn: any, ...: any): (boolean, ...any)
		return finishPcall(pcall(fn, ...))
	end
	globals.xpcall = function(fn: any, handler: any, ...: any): (boolean, ...any)
		return xpcall(fn, function(err: any): any
			return handler(Errors.clean(err))
		end, ...)
	end
	globals.collectgarbage = function(mode: any): number
		if mode ~= "count" then
			error("collectgarbage must be called with 'count'; use gcinfo() instead", 2)
		end
		return gcinfo()
	end
	globals.loadstring = function()
		error("loadstring() is not available", 2)
	end
	globals.coroutine = buildCoroutine(scheduler)
	globals.task = buildTask(scheduler)
	globals.debug = buildDebug()

	-- Time: everything follows the virtual clock.
	globals.os = table.freeze({
		time = function(parts: any): number
			if parts ~= nil then
				return os.time(parts) :: number
			end
			return math.floor(world:unixTime())
		end,
		clock = function(): number
			return world:cpuClock()
		end,
		date = function(format: any, time: any): any
			return os.date(format or "%c", time or math.floor(world:unixTime()))
		end,
		difftime = os.difftime,
	})
	globals.tick = function(): number
		return world:unixTime()
	end
	globals.time = function(): number
		return world:elapsed()
	end
	globals.elapsedTime = globals.time

	-- Deprecated scheduling globals still work, but using them is recorded as a violation so the scenario fails.
	globals.wait = function(seconds: any): (number, number)
		world:deprecated("wait() (use task.wait)")
		local elapsed = scheduler:wait(math.max(seconds or 0, 1 / 30))
		return elapsed, world:elapsed()
	end
	globals.spawn = function(fn: any)
		world:deprecated("spawn() (use task.spawn)")
		expectCallable(fn, "spawn", 1)
		scheduler:delay(0, fn)
	end
	globals.delay = function(seconds: any, fn: any)
		world:deprecated("delay() (use task.delay)")
		expectCallable(fn, "delay", 2)
		scheduler:delay(seconds or 0, fn)
	end

	-- Roblox datatypes
	globals.Vector3 = Vector.Vector3
	globals.Vector2 = Vector.Vector2
	globals.Ray = Vector.Ray
	globals.CFrame = CFrame.CFrame
	globals.Color3 = Color.Color3
	globals.ColorSequence = Color.ColorSequence
	globals.ColorSequenceKeypoint = Color.ColorSequenceKeypoint
	globals.BrickColor = Color.BrickColor
	globals.UDim = Dim.UDim
	globals.UDim2 = Dim.UDim2
	globals.Rect = Dim.Rect
	globals.NumberRange = Dim.NumberRange
	globals.NumberSequence = Dim.NumberSequence
	globals.NumberSequenceKeypoint = Dim.NumberSequenceKeypoint
	globals.Font = Font.Font
	globals.Enum = Enums.root
	globals.TweenInfo = table.freeze({ new = TweenInfo.new })
	globals.DateTime = table.freeze(DateTime.build(function(): number
		return math.floor(world:unixTime() * 1000)
	end))
	globals.Random = table.freeze(Random.build(Vector.Vector3, function(): number
		return world:nextSeed()
	end))
	local raycastParams, overlapParams = Params.build(Enums.root)
	globals.RaycastParams = table.freeze(raycastParams)
	globals.OverlapParams = table.freeze(overlapParams)

	globals.Instance = table.freeze({
		new = function(className: any, parent: any): any
			if type(className) ~= "string" then
				error(`invalid argument #1 to 'new' (string expected, got {Types.typeof(className)})`, 2)
			end
			if not ApiDump.isCreatable(className) then
				error(`Unable to create an Instance of type "{className}"`, 2)
			end
			local instance = Instances.create(world, className).proxy
			if parent ~= nil then
				instance.Parent = parent
			end
			return instance
		end,
		fromExisting = function(existing: any): any
			local rec = Instances.record(existing)
			if rec == nil then
				error(`invalid argument #1 to 'fromExisting' (Instance expected, got {Types.typeof(existing)})`, 2)
			end
			local copy = Instances.create(world, rec.className)
			copy.name = rec.name
			copy.props = table.clone(rec.props)
			return copy.proxy
		end,
	})

	-- Anything else Roblox declares as a global fails loudly instead of being a silent nil.
	local perContext = { game = true, workspace = true, script = true, shared = true, plugin = true }
	local perScript = { print = true, warn = true, require = true }
	for _, name in ApiDump.globalNames() do
		if globals[name] == nil and not perContext[name] and not perScript[name] then
			globals[name] = stub(world, name)
		end
	end

	world.globals = globals
	return globals
end

-- Globals of one context (one simulated Luau VM).
function Environment.context(world: any, ctx: any): { [string]: any }
	if ctx.globals then
		return ctx.globals
	end
	local globals = table.clone(Environment.world(world))
	globals.game = world.game
	globals.workspace = world.workspace
	globals.shared = {}
	globals._G = {}
	globals.print = function(...: any)
		world:log("print", ctx, formatArgs(...))
	end
	globals.warn = function(...: any)
		world:log("warning", ctx, formatArgs(...), Errors.traceback(1))
	end
	ctx.globals = globals
	return globals
end

-- Environment for one Script / LocalScript / ModuleScript. `requireFrom(target)` resolves require() for it.
function Environment.script(world: any, ctx: any, scriptProxy: any, requireFrom: (target: any) -> any): { [string]: any }
	local env = table.clone(Environment.context(world, ctx))
	env.script = scriptProxy
	env.require = requireFrom
	return env
end

return Environment
