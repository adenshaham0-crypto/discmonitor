-- RBXScriptSignal / RBXScriptConnection mock.
--
-- Simulated code only ever sees the opaque signal and connection objects (Connect, Once, Wait, ConnectParallel,
-- Connected, Disconnect).  Harness code fires them through the module functions below.
--
-- Fidelity notes:
--  * every handler runs in its own thread, in the context (server / client) that connected it;
--  * an error in a handler is logged by the scheduler and never reaches the code that fired the signal;
--  * Immediate mode runs handlers during the fire, newest connection first (what Roblox does today);
--    Deferred mode queues them for the next resumption point, oldest first, and skips connections that were
--    disconnected in between.

local Types = require("./Types")

local Signal = {}

local states = setmetatable({}, { __mode = "k" }) -- signal proxy -> state, connection proxy -> connection

local deprecatedReporter: ((what: string) -> ())? = nil

-- Lets the harness decide what happens when simulated code uses :connect() / :wait() / :disconnect().
function Signal.setDeprecatedReporter(reporter: ((what: string) -> ())?)
	deprecatedReporter = reporter
end

local function disconnect(conn)
	if not conn.connected then
		return
	end
	conn.connected = false
	local list = conn.state.connections
	local index = table.find(list, conn)
	if index then
		table.remove(list, index)
	end
end

local connectionMethods = {}

function connectionMethods.Disconnect(self)
	local conn = states[self]
	if conn == nil then
		error("Expected ':' not '.' calling member function Disconnect", 2)
	end
	disconnect(conn)
end

function connectionMethods.disconnect(self)
	if deprecatedReporter then
		deprecatedReporter("RBXScriptConnection:disconnect() (use :Disconnect())")
	end
	connectionMethods.Disconnect(self)
end

local connectionMeta = {
	__index = function(self, key)
		if key == "Connected" then
			return states[self].connected
		end
		local method = connectionMethods[key]
		if method then
			return method
		end
		error(`{tostring(key)} is not a valid member of RBXScriptConnection`, 2)
	end,
	__newindex = function(_, key)
		error(`{tostring(key)} cannot be assigned to`, 2)
	end,
	__tostring = function()
		return "Connection"
	end,
}

local function connect(self, fn, once: boolean, method: string)
	local state = states[self]
	if state == nil then
		error(`Expected ':' not '.' calling member function {method}`, 3)
	end
	if type(fn) ~= "function" then
		error("Attempt to connect failed: Passed value is not a function", 3)
	end
	local conn = {
		state = state,
		fn = fn,
		once = once,
		connected = true,
		ctx = state.scheduler.current,
	}
	conn.proxy = Types.proxy("RBXScriptConnection", connectionMeta)
	states[conn.proxy] = conn
	table.insert(state.connections, conn)
	if state.onConnect then
		state.onConnect(conn.ctx)
	end
	return conn.proxy
end

local signalMethods = {}

function signalMethods.Connect(self, fn)
	return connect(self, fn, false, "Connect")
end

function signalMethods.Once(self, fn)
	return connect(self, fn, true, "Once")
end

-- Parallel Luau is not simulated: the handler simply runs serially.
function signalMethods.ConnectParallel(self, fn)
	return connect(self, fn, false, "ConnectParallel")
end

function signalMethods.Wait(self)
	local state = states[self]
	if state == nil then
		error("Expected ':' not '.' calling member function Wait", 2)
	end
	local thread = state.scheduler:currentThread(`{state.name}:Wait()`)
	table.insert(state.waiting, thread)
	return coroutine.yield()
end

function signalMethods.connect(self, fn)
	if deprecatedReporter then
		deprecatedReporter("RBXScriptSignal:connect() (use :Connect())")
	end
	return connect(self, fn, false, "connect")
end

function signalMethods.wait(self)
	if deprecatedReporter then
		deprecatedReporter("RBXScriptSignal:wait() (use :Wait())")
	end
	return signalMethods.Wait(self)
end

local signalMeta = {
	__index = function(_, key)
		local method = signalMethods[key]
		if method then
			return method
		end
		error(`{tostring(key)} is not a valid member of RBXScriptSignal`, 2)
	end,
	__newindex = function(_, key)
		error(`{tostring(key)} cannot be assigned to`, 2)
	end,
	__tostring = function(self)
		return "Signal " .. states[self].shortName
	end,
}

-- `name` is only used in messages ("Players.PlayerAdded").
function Signal.new(scheduler, name: string): any
	local proxy = Types.proxy("RBXScriptSignal", signalMeta)
	states[proxy] = {
		scheduler = scheduler,
		name = name,
		shortName = string.match(name, "([^%.]+)$") or name,
		connections = {},
		waiting = {},
		onConnect = nil,
	}
	return proxy
end

function Signal.is(value: any): boolean
	local state = states[value]
	return state ~= nil and state.connections ~= nil
end

local function invoke(scheduler, conn, forced: boolean, ...)
	if scheduler.signalBehavior == "Deferred" then
		local args = table.pack(...)
		scheduler:deferInternal(function()
			-- Roblox drops a deferred invocation when the connection was disconnected before it resumed.
			if forced or conn.connected or conn.once then
				scheduler:run(scheduler:create(conn.ctx, conn.fn), table.unpack(args, 1, args.n))
			end
		end)
	else
		scheduler:run(scheduler:create(conn.ctx, conn.fn), ...)
	end
end

local function fire(state, predicate, forced: boolean, ...)
	local scheduler = state.scheduler
	local deferred = scheduler.signalBehavior == "Deferred"
	local count = #state.connections
	if count > 0 then
		local snapshot = table.clone(state.connections)
		local first, last, step = count, 1, -1
		if deferred then
			first, last, step = 1, count, 1
		end
		for index = first, last, step do
			local conn = snapshot[index]
			local ctx = conn.ctx
			if conn.connected and not (ctx and ctx.dead) and (predicate == nil or predicate(ctx)) then
				if conn.once then
					disconnect(conn)
				end
				invoke(scheduler, conn, forced, ...)
			end
		end
	end
	if #state.waiting > 0 then
		-- Swap the list first: a resumed thread that calls :Wait() again must wait for the next fire.
		local waiting = state.waiting
		state.waiting = {}
		for _, thread in waiting do
			local info = scheduler.threads[thread]
			if predicate ~= nil and not predicate(info and info.ctx) then
				table.insert(state.waiting, thread)
			elseif deferred then
				scheduler:defer(thread, ...)
			else
				scheduler:run(thread, ...)
			end
		end
	end
end

function Signal.fire(signal, ...)
	fire(states[signal], nil, false, ...)
end

-- Fires only the connections whose connecting context satisfies `predicate(ctx)` (ctx is nil for scenario code).
function Signal.fireFiltered(signal, predicate: (ctx: any) -> boolean, ...)
	fire(states[signal], predicate, false, ...)
end

-- Like fire, but deferred handlers still run if the connection is torn down before the resumption point
-- (Instance.Destroying).
function Signal.fireForced(signal, ...)
	fire(states[signal], nil, true, ...)
end

function Signal.connectionCount(signal, predicate: ((ctx: any) -> boolean)?): number
	local state = states[signal]
	if predicate == nil then
		return #state.connections
	end
	local count = 0
	for _, conn in state.connections do
		if predicate(conn.ctx) then
			count += 1
		end
	end
	return count
end

function Signal.hasListeners(signal): boolean
	local state = states[signal]
	return #state.connections > 0 or #state.waiting > 0
end

-- `callback(ctx)` runs after every successful Connect/Once (used to drain queued remote events).
function Signal.onConnect(signal, callback: (ctx: any) -> ())
	states[signal].onConnect = callback
end

function Signal.disconnectAll(signal)
	local state = states[signal]
	for _, conn in state.connections do
		conn.connected = false
	end
	state.connections = {}
	state.waiting = {}
end

function Signal.nameOf(signal): string
	return states[signal].name
end

return Signal
