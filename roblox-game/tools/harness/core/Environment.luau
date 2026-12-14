-- Builds the global environment a simulated script runs in.
--
-- Three layers, like Roblox:
--   world   : datatypes, Enum, Instance, task, os/tick/time bound to the virtual clock (shared by every context)
--   context : game/workspace, print/warn, _G and shared (one set per server / client "VM")
--   script  : `script` and `require` (string requires resolve relative to that script)
-- Scripts are loaded with injectGlobals = false, so nothing from Lune leaks in: a global that is not listed here
-- is nil, and Roblox globals the harness does not implement are stubs that fail loudly when used.

local roblox = require("@lune/roblox")

local ApiDump = require("./ApiDump")
local DateTime = require("../datatypes/DateTime")
local Enums = require("./Enums")
local Errors = require("./Errors")
local Instances = require("./Instances")
local Params = require("../datatypes/Params")
local Random = require("../datatypes/Random")
local TweenInfo = require("../datatypes/TweenInfo")
local Types = require("./Types")

local Environment = {}

local LUNE_DATATYPES = {
	"Axes",
	"BrickColor",
	"CFrame",
	"Color3",
	"ColorSequence",
	"ColorSequenceKeypoint",
	"Content",
	"Faces",
	"Font",
	"NumberRange",
	"NumberSequence",
	"NumberSequenceKeypoint",
	"PhysicalProperties",
	"Ray",
	"Rect",
	"Region3",
	"Region3int16",
	"UDim",
	"UDim2",
	"Vector2",
	"Vector2int16",
	"Vector3",
	"Vector3int16",
}

local function formatArgs(...): string
	local count = select("#", ...)
	local parts = table.create(count)
	for i = 1, count do
		parts[i] = tostring((select(i, ...)))
	end
	return table.concat(parts, " ")
end

local function finishPcall(ok: boolean, ...)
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
local function stub(world, name: string)
	local function fail(suffix: string): never
		local message = `[harness] the Roblox global {name}{suffix} is not mocked by the headless runtime `
			.. "(add it in tools/harness/core/Environment.luau)"
		world:violation(message)
		error(message, 0)
	end
	return setmetatable({}, {
		__index = function(_, key)
			return fail("." .. tostring(key))
		end,
		__newindex = function(_, key)
			fail("." .. tostring(key))
		end,
		__call = function()
			return fail("()")
		end,
	})
end

local function buildCoroutine(scheduler)
	local function finishResume(ok: boolean, ...)
		if ok then
			return true, ...
		end
		return false, (...).value
	end
	local function finishWrap(ok: boolean, ...)
		if ok then
			return ...
		end
		error((...).value, 0)
	end
	return table.freeze({
		create = function(fn)
			if type(fn) ~= "function" then
				error("invalid argument #1 to 'create' (function expected)", 2)
			end
			return scheduler:create(scheduler.current, fn)
		end,
		wrap = function(fn)
			if type(fn) ~= "function" then
				error("invalid argument #1 to 'wrap' (function expected)", 2)
			end
			local thread = scheduler:create(scheduler.current, fn)
			return function(...)
				return finishWrap(scheduler:resume(thread, ...))
			end
		end,
		resume = function(thread, ...)
			if type(thread) ~= "thread" then
				error("invalid argument #1 to 'resume' (thread expected)", 2)
			end
			return finishResume(scheduler:resume(thread, ...))
		end,
		close = function(thread)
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

local function buildTask(scheduler)
	return table.freeze({
		spawn = function(fn, ...)
			expectCallable(fn, "spawn", 1)
			return scheduler:spawn(fn, ...)
		end,
		defer = function(fn, ...)
			expectCallable(fn, "defer", 1)
			return scheduler:defer(fn, ...)
		end,
		delay = function(seconds, fn, ...)
			if seconds ~= nil and type(seconds) ~= "number" then
				error("invalid argument #1 to 'delay' (number expected)", 2)
			end
			expectCallable(fn, "delay", 2)
			return scheduler:delay(seconds or 0, fn, ...)
		end,
		wait = function(seconds)
			if seconds ~= nil and type(seconds) ~= "number" then
				error("invalid argument #1 to 'wait' (number expected)", 2)
			end
			return scheduler:wait(seconds)
		end,
		cancel = function(thread)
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

local function buildDebug()
	return table.freeze({
		traceback = function(a, b, c)
			if type(a) == "thread" then
				local text = debug.traceback(a, b or "", c)
				return Errors.traceback(a) .. (if text == "" then "" else "")
			end
			local message = a
			local trace = Errors.traceback((b or 1) + 1)
			if message ~= nil then
				return tostring(message) .. "\n" .. trace
			end
			return trace
		end,
		info = debug.info,
		profilebegin = function() end,
		profileend = function() end,
		setmemorycategory = function() end,
		resetmemorycategory = function() end,
		getmemorycategory = function()
			return "Default"
		end,
	})
end

-- Globals shared by every context of a world.
function Environment.world(world)
	if world.globals then
		return world.globals
	end
	local scheduler = world.scheduler
	local globals: { [string]: any } = {}

	-- Luau base library
	for _, name in
		{
			"assert",
			"error",
			"getmetatable",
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
	do
		globals[name] = (getfenv() :: any)[name]
	end
	globals._VERSION = "Luau"
	globals.typeof = Types.typeof
	globals.pcall = function(fn, ...)
		return finishPcall(pcall(fn, ...))
	end
	globals.xpcall = function(fn, handler, ...)
		return xpcall(fn, function(err)
			return handler(Errors.clean(err))
		end, ...)
	end
	globals.collectgarbage = function(mode)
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
		time = function(parts)
			if parts ~= nil then
				return os.time(parts)
			end
			return math.floor(world:unixTime())
		end,
		clock = function()
			return world:cpuClock()
		end,
		date = function(format, time)
			return os.date(format or "%c", time or math.floor(world:unixTime()))
		end,
		difftime = os.difftime,
	})
	globals.tick = function()
		return world:unixTime()
	end
	globals.time = function()
		return world:elapsed()
	end
	globals.elapsedTime = globals.time

	-- Deprecated scheduling globals still work, but using them is recorded as an error so the scenario fails.
	globals.wait = function(seconds)
		world:deprecated("wait() (use task.wait)")
		local elapsed = scheduler:wait(math.max(seconds or 0, 1 / 30))
		return elapsed, world:elapsed()
	end
	globals.spawn = function(fn)
		world:deprecated("spawn() (use task.spawn)")
		expectCallable(fn, "spawn", 1)
		scheduler:delay(0, fn)
	end
	globals.delay = function(seconds, fn)
		world:deprecated("delay() (use task.delay)")
		expectCallable(fn, "delay", 2)
		scheduler:delay(seconds or 0, fn)
	end
	globals.Wait, globals.Spawn, globals.Delay = globals.wait, globals.spawn, globals.delay

	-- Roblox datatypes
	for _, name in LUNE_DATATYPES do
		globals[name] = (roblox :: any)[name]
	end
	globals.Enum = Enums.root
	globals.TweenInfo = table.freeze({ new = TweenInfo.new })
	globals.DateTime = table.freeze(DateTime.build(function()
		return math.floor(world:unixTime() * 1000)
	end))
	globals.Random = table.freeze(Random.build((roblox :: any).Vector3, function()
		return world.harness:nextSeed()
	end))
	local raycastParams, overlapParams = Params.build(Enums.root)
	globals.RaycastParams = table.freeze(raycastParams)
	globals.OverlapParams = table.freeze(overlapParams)

	globals.Instance = table.freeze({
		new = function(className, parent)
			if type(className) ~= "string" then
				error(`invalid argument #1 to 'new' (string expected, got {Types.typeof(className)})`, 2)
			end
			if not ApiDump.isCreatable(className) then
				error(`Unable to create an Instance of type "{className}"`, 2)
			end
			local instance = Instances.create(world.space, className)
			if parent ~= nil then
				instance.Parent = parent
			end
			return instance
		end,
		fromExisting = function()
			local message = "[harness] Instance.fromExisting is not mocked by the headless runtime"
			world:violation(message)
			error(message, 0)
		end,
	})

	-- Anything else Roblox declares as a global fails loudly instead of being a silent nil.
	for _, name in ApiDump.globalNames() do
		if
			globals[name] == nil
			and name ~= "game"
			and name ~= "workspace"
			and name ~= "script"
			and name ~= "shared"
		then
			if name ~= "plugin" and name ~= "print" and name ~= "warn" and name ~= "require" then
				globals[name] = stub(world, name)
			end
		end
	end

	world.globals = globals
	return globals
end

-- Globals of one context (one simulated Luau VM).
function Environment.context(world, ctx)
	if ctx.globals then
		return ctx.globals
	end
	local globals = setmetatable({}, { __index = Environment.world(world) })
	globals.game = world.game
	globals.workspace = world.workspace
	globals.shared = {}
	globals._G = {}
	globals.print = function(...)
		world:log("print", ctx, formatArgs(...))
	end
	globals.warn = function(...)
		world:log("warning", ctx, formatArgs(...), Errors.traceback(1))
	end
	-- require without a calling script: instances and "@game/..." paths only.
	globals.require = function(target)
		return world.loader:require(ctx, nil, target)
	end
	ctx.globals = globals
	return globals
end

-- Environment for one Script / LocalScript / ModuleScript.
function Environment.script(world, ctx, scriptProxy)
	local env = setmetatable({}, { __index = Environment.context(world, ctx) })
	env.script = scriptProxy
	env.require = function(target)
		return world.loader:require(ctx, scriptProxy, target)
	end
	return env
end

return Environment
