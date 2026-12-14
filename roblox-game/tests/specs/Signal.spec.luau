--!strict
local fs = require("@lune/fs")
local luau = require("@lune/luau")

local Signal = require("../../src/shared/Util/Signal")
local TestKit = require("../lib/TestKit")

-- The module adapts to its host: errors go to `warn` (or `print` when there is none) and handlers are spawned
-- when Roblox's `task` exists. Loading a private copy with chosen globals lets the spec exercise each branch,
-- and keeps deliberate handler errors out of the test output.
local function loadSignal(environment: { [string]: any }, injectGlobals: boolean): typeof(Signal)
	local source = fs.readFile("src/shared/Util/Signal.luau")
	return luau.load(source, { debugName = "Signal", environment = environment, injectGlobals = injectGlobals })()
end

-- Stand-in for Roblox's task library: like the real task.spawn it runs the function at once in a new coroutine.
local function fakeTask(): ({ spawn: (...any) -> thread }, { thread })
	local threads: { thread } = {}
	local library = {
		spawn = function(callback: (...any) -> ...any, ...: any): thread
			local thread = coroutine.create(callback)
			table.insert(threads, thread)
			assert(coroutine.resume(thread, ...))
			return thread
		end,
	}
	return library, threads
end

-- Fires from a coroutine of its own and tells whether fire() ran to its end. A handler whose yield leaked into
-- the caller (fire did not spawn it) would leave this coroutine suspended instead.
local function fireReturns(signal: Signal.Signal, ...: any): boolean
	local caller = coroutine.create(function(...)
		signal:fire(...)
	end)
	assert(coroutine.resume(caller, ...))
	return coroutine.status(caller) == "dead"
end

return function(t: TestKit.TestKit)
	t.describe("Signal", function()
		t.describe("connect and fire", function()
			t.it("runs handlers in connection order", function()
				local signal = Signal.new()
				local log = {}
				for i = 1, 5 do
					signal:connect(function()
						table.insert(log, i)
					end)
				end
				signal:fire()
				t.expect(log).toEqual({ 1, 2, 3, 4, 5 })
				signal:fire()
				t.expect(log).toEqual({ 1, 2, 3, 4, 5, 1, 2, 3, 4, 5 })
			end)

			t.it("passes every argument, including nil and false", function()
				local signal = Signal.new()
				local count, a, b, c, d
				signal:connect(function(...)
					count = select("#", ...)
					a, b, c, d = ...
				end)
				signal:fire("x", nil, false, nil)
				t.expect(count).toBe(4)
				t.expect(a).toBe("x")
				t.expect(b).toBeNil()
				t.expect(c).toBe(false)
				t.expect(d).toBeNil()
			end)

			t.it("does nothing when nobody is connected", function()
				Signal.new():fire(1, 2, 3)
			end)

			t.it("calls the same function once per connection", function()
				local signal = Signal.new()
				local calls = 0
				local function handler()
					calls += 1
				end
				signal:connect(handler)
				signal:connect(handler)
				signal:fire()
				t.expect(calls).toBe(2)
			end)

			t.it("keeps signals independent", function()
				local first, second = Signal.new(), Signal.new()
				local log = {}
				first:connect(function()
					table.insert(log, "first")
				end)
				second:connect(function()
					table.insert(log, "second")
				end)
				second:fire()
				t.expect(log).toEqual({ "second" })
			end)
		end)

		t.describe("disconnect", function()
			t.it("stops delivery and flips connected", function()
				local signal = Signal.new()
				local calls = 0
				local connection = signal:connect(function()
					calls += 1
				end)
				t.expect(connection.connected).toBe(true)
				signal:fire()
				connection:disconnect()
				t.expect(connection.connected).toBe(false)
				signal:fire()
				t.expect(calls).toBe(1)
			end)

			t.it("is idempotent and leaves other connections alone", function()
				local signal = Signal.new()
				local log = {}
				local first = signal:connect(function()
					table.insert(log, "first")
				end)
				signal:connect(function()
					table.insert(log, "second")
				end)
				signal:connect(function()
					table.insert(log, "third")
				end)
				first:disconnect()
				first:disconnect()
				signal:fire()
				t.expect(log).toEqual({ "second", "third" })
			end)

			t.it("lets a handler disconnect itself while the signal fires", function()
				local signal = Signal.new()
				local log = {}
				local own: Signal.Connection
				own = signal:connect(function()
					table.insert(log, "self")
					own:disconnect()
				end)
				signal:connect(function()
					table.insert(log, "other")
				end)
				signal:fire()
				signal:fire()
				t.expect(log).toEqual({ "self", "other", "other" })
			end)

			t.it("skips a later handler that an earlier one disconnected during the same fire", function()
				local signal = Signal.new()
				local log = {}
				local victim: Signal.Connection
				signal:connect(function()
					table.insert(log, "killer")
					victim:disconnect()
				end)
				victim = signal:connect(function()
					table.insert(log, "victim")
				end)
				signal:connect(function()
					table.insert(log, "bystander")
				end)
				signal:fire()
				t.expect(log).toEqual({ "killer", "bystander" })
			end)

			t.it("still runs the rest when a handler disconnects an earlier one", function()
				local signal = Signal.new()
				local log = {}
				local early = signal:connect(function()
					table.insert(log, "early")
				end)
				signal:connect(function()
					table.insert(log, "middle")
					early:disconnect()
				end)
				signal:connect(function()
					table.insert(log, "late")
				end)
				signal:fire()
				signal:fire()
				t.expect(log).toEqual({ "early", "middle", "late", "middle", "late" })
			end)

			t.it("runs a handler connected during a fire only from the next fire", function()
				local signal = Signal.new()
				local log = {}
				local added = false
				signal:connect(function()
					table.insert(log, "outer")
					if not added then
						added = true
						signal:connect(function()
							table.insert(log, "inner")
						end)
					end
				end)
				signal:fire()
				t.expect(log).toEqual({ "outer" })
				signal:fire()
				t.expect(log).toEqual({ "outer", "outer", "inner" })
			end)
		end)

		t.describe("once", function()
			t.it("fires exactly once with the arguments", function()
				local signal = Signal.new()
				local received = {}
				local connection = signal:once(function(value)
					table.insert(received, value)
				end)
				t.expect(connection.connected).toBe(true)
				signal:fire("first")
				t.expect(connection.connected).toBe(false)
				signal:fire("second")
				t.expect(received).toEqual({ "first" })
			end)

			t.it("can be disconnected before it ever fires", function()
				local signal = Signal.new()
				local calls = 0
				local connection = signal:once(function()
					calls += 1
				end)
				connection:disconnect()
				signal:fire()
				t.expect(calls).toBe(0)
			end)

			t.it("does not re-enter when its handler fires the signal again", function()
				local signal = Signal.new()
				local calls = 0
				signal:once(function()
					calls += 1
					signal:fire()
				end)
				signal:fire()
				t.expect(calls).toBe(1)
			end)

			t.it("keeps order with regular connections", function()
				local signal = Signal.new()
				local log = {}
				signal:connect(function()
					table.insert(log, "a")
				end)
				signal:once(function()
					table.insert(log, "once")
				end)
				signal:connect(function()
					table.insert(log, "b")
				end)
				signal:fire()
				signal:fire()
				t.expect(log).toEqual({ "a", "once", "b", "a", "b" })
			end)
		end)

		t.describe("error isolation", function()
			t.it("keeps running later handlers and reports the error through warn", function()
				local warnings = {}
				local Loud = loadSignal({
					warn = function(...)
						table.insert(warnings, table.concat({ ... }, " "))
					end,
				}, true)
				local signal = Loud.new()
				local log = {}
				signal:connect(function()
					table.insert(log, "before")
				end)
				local function explode()
					error("kaboom")
				end
				signal:connect(function()
					explode()
				end)
				signal:connect(function()
					table.insert(log, "after")
				end)

				signal:fire()
				t.expect(log).toEqual({ "before", "after" })
				t.expect(#warnings).toBe(1)
				t.expect(warnings[1]).toContain("kaboom")
				-- Only a traceback taken at the point of failure can name the function that raised.
				t.expect(warnings[1]).toContain("explode")

				signal:fire()
				t.expect(log).toEqual({ "before", "after", "before", "after" })
				t.expect(#warnings).toBe(2)
			end)

			t.it("survives error values that are not strings", function()
				local warnings = {}
				local Loud = loadSignal({
					warn = function(message)
						table.insert(warnings, message)
					end,
				}, true)
				local signal = Loud.new()
				local reached = false
				signal:connect(function()
					error({ code = 7 })
				end)
				signal:connect(function()
					error(nil)
				end)
				signal:connect(function()
					reached = true
				end)
				signal:fire()
				t.expect(reached).toBe(true)
				t.expect(#warnings).toBe(2)
			end)

			t.it("reports an erroring once handler and still disconnects it", function()
				local warnings = {}
				local Loud = loadSignal({
					warn = function(message)
						table.insert(warnings, message)
					end,
				}, true)
				local signal = Loud.new()
				local connection = signal:once(function()
					error("only once")
				end)
				signal:fire()
				signal:fire()
				t.expect(connection.connected).toBe(false)
				t.expect(#warnings).toBe(1)
			end)

			t.it("falls back to print where warn does not exist", function()
				local printed = {}
				local Quiet = loadSignal({
					debug = debug,
					setmetatable = setmetatable,
					table = table,
					tostring = tostring,
					xpcall = xpcall,
					print = function(message)
						table.insert(printed, message)
					end,
				}, false)
				local signal = Quiet.new()
				local reached = false
				signal:connect(function()
					error("quiet failure")
				end)
				signal:connect(function()
					reached = true
				end)
				signal:fire()
				t.expect(reached).toBe(true)
				t.expect(#printed).toBe(1)
				t.expect(printed[1]).toContain("quiet failure")
			end)
		end)

		t.describe("with the task library (Roblox)", function()
			t.it("spawns each handler so one that yields does not stall the others", function()
				local task, threads = fakeTask()
				local Spawning = loadSignal({ task = task }, true)
				local signal = Spawning.new()
				local log = {}
				signal:connect(function(value)
					table.insert(log, "slow starts " .. value)
					coroutine.yield()
					table.insert(log, "slow ends")
				end)
				signal:connect(function(value)
					table.insert(log, "fast " .. value)
				end)

				t.expect(fireReturns(signal, "x")).toBe(true)
				t.expect(log).toEqual({ "slow starts x", "fast x" })
				t.expect(#threads).toBe(2)
				t.expect(coroutine.status(threads[1])).toBe("suspended")
				t.expect(coroutine.status(threads[2])).toBe("dead")

				coroutine.resume(threads[1])
				t.expect(log).toEqual({ "slow starts x", "fast x", "slow ends" })
			end)

			t.it("still isolates and reports errors, including after a yield", function()
				local task, threads = fakeTask()
				local warnings = {}
				local Spawning = loadSignal({
					task = task,
					warn = function(message)
						table.insert(warnings, message)
					end,
				}, true)
				local signal = Spawning.new()
				local reached = false
				signal:connect(function()
					error("early failure")
				end)
				signal:connect(function()
					coroutine.yield()
					error("late failure")
				end)
				signal:connect(function()
					reached = true
				end)

				t.expect(fireReturns(signal)).toBe(true)
				t.expect(reached).toBe(true)
				t.expect(#warnings).toBe(1)
				t.expect(warnings[1]).toContain("early failure")

				t.expect(coroutine.resume(threads[2])).toBe(true)
				t.expect(#warnings).toBe(2)
				t.expect(warnings[2]).toContain("late failure")
			end)

			t.it("honours disconnect and once", function()
				local task = fakeTask()
				local Spawning = loadSignal({ task = task }, true)
				local signal = Spawning.new()
				local log = {}
				local connection = signal:connect(function()
					table.insert(log, "regular")
				end)
				signal:once(function()
					table.insert(log, "once")
				end)
				signal:fire()
				connection:disconnect()
				signal:fire()
				t.expect(log).toEqual({ "regular", "once" })
			end)
		end)

		t.describe("destroy", function()
			t.it("disconnects every handler", function()
				local signal = Signal.new()
				local calls = 0
				local first = signal:connect(function()
					calls += 1
				end)
				local second = signal:once(function()
					calls += 1
				end)
				signal:destroy()
				t.expect(first.connected).toBe(false)
				t.expect(second.connected).toBe(false)
				signal:fire()
				t.expect(calls).toBe(0)
			end)

			t.it("leaves the signal inert: later connects are dead on arrival", function()
				local signal = Signal.new()
				signal:destroy()
				local calls = 0
				local connection = signal:connect(function()
					calls += 1
				end)
				local onceConnection = signal:once(function()
					calls += 1
				end)
				t.expect(connection.connected).toBe(false)
				t.expect(onceConnection.connected).toBe(false)
				signal:fire()
				t.expect(calls).toBe(0)
				connection:disconnect()
				signal:destroy()
			end)

			t.it("stops the handlers that have not run yet when called during a fire", function()
				local signal = Signal.new()
				local log = {}
				signal:connect(function()
					table.insert(log, "destroyer")
					signal:destroy()
				end)
				signal:connect(function()
					table.insert(log, "never")
				end)
				signal:fire()
				signal:fire()
				t.expect(log).toEqual({ "destroyer" })
			end)

			t.it("tolerates disconnecting after destroy", function()
				local signal = Signal.new()
				local connection = signal:connect(function() end)
				signal:destroy()
				connection:disconnect()
				t.expect(connection.connected).toBe(false)
			end)
		end)
	end)
end
