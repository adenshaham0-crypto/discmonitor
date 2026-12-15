--!strict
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

local states: { [any]: any } = setmetatable({}, { __mode = "k" }) :: any -- signal proxy -> state, connection proxy -> connection

local deprecatedReporter: any = nil

-- Lets the harness decide what happens when simulated code uses :connect() / :wait() / :disconnect().
function Signal.setDeprecatedReporter(reporter: ((what: string) -> ())?)
	deprecatedReporter = reporter
end

local function disconnect(conn: any)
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

local connectionMethods: { [string]: any } = {}

function connectionMethods.Disconnect(self: any)
	local conn: any = states[self]
	if conn == nil then
		error("Expected ':' not '.' calling member function Disconnect", 2)
	end
	disconnect(conn)
end

function connectionMethods.disconnect(self: any)
	if deprecatedReporter then
		deprecatedReporter("RBXScriptConnection:disconnect() (use :Disconnect())")
	end
	connectionMethods.Disconnect(self)
end

local connectionMeta: { [string]: any } = {
	__index = function(self: any, key: any): any
		if key == "Connected" then
			return states[self].connected
		end
		local method = connectionMethods[key]
		if method then
			return method
		end
		error(`{tostring(key)} is not a valid member of RBXScriptConnection`, 2)
	end,
	__newindex = function(_: any, key: any)
		error(`{tostring(key)} cannot be assigned to`, 2)
	end,
	__tostring = function(): string
		return "Connection"
	end,
}

local function connect(self: any, fn: any, once: boolean, method: string): any
	local state: any = states[self]
	if state == nil then
		error(`Expected ':' not '.' calling member function {method}`, 3)
	end
	if type(fn) ~= "function" then
		error("Attempt to connect failed: Passed value is not a function", 3)
	end
	local conn: any = {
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

local signalMethods: { [string]: any } = {}

function signalMethods.Connect(self: any, fn: any): any
	return connect(self, fn, false, "Connect")
end

function signalMethods.Once(self: any, fn: any): any
	return connect(self, fn, true, "Once")
end

-- Parallel Luau is not simulated: the handler simply runs serially.
function signalMethods.ConnectParallel(self: any, fn: any): any
	return connect(self, fn, false, "ConnectParallel")
end

function signalMethods.Wait(self: any): ...any
	local state: any = states[self]
	if state == nil then
		error("Expected ':' not '.' calling member function Wait", 2)
	end
	local thread = state.scheduler:currentThread(`{state.name}:Wait()`)
	table.insert(state.waiting, thread)
	return coroutine.yield()
end

function signalMethods.connect(self: any, fn: any): any
	if deprecatedReporter then
		deprecatedReporter("RBXScriptSignal:connect() (use :Connect())")
	end
	return connect(self, fn, false, "connect")
end

function signalMethods.wait(self: any): ...any
	if deprecatedReporter then
		deprecatedReporter("RBXScriptSignal:wait() (use :Wait())")
	end
	return signalMethods.Wait(self)
end

local signalMeta: { [string]: any } = {
	__index = function(_: any, key: any): any
		local method = signalMethods[key]
		if method then
			return method
		end
		error(`{tostring(key)} is not a valid member of RBXScriptSignal`, 2)
	end,
	__newindex = function(_: any, key: any)
		error(`{tostring(key)} cannot be assigned to`, 2)
	end,
	__tostring = function(self: any): string
		return "Signal " .. states[self].shortName
	end,
}

-- `name` is only used in messages ("Players.PlayerAdded").
function Signal.new(scheduler: any, name: string): any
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

local function invoke(scheduler: any, conn: any, forced: boolean, ...: any)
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

local function fire(state: any, predicate: any, forced: boolean, ...: any)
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

function Signal.fire(signal: any, ...: any)
	fire(states[signal], nil, false, ...)
end

-- Fires only the connections whose connecting context satisfies `predicate(ctx)` (ctx is nil for scenario code).
function Signal.fireFiltered(signal: any, predicate: (ctx: any) -> boolean, ...: any)
	fire(states[signal], predicate, false, ...)
end

-- Like fire, but deferred handlers still run if the connection is torn down before the resumption point
-- (Instance.Destroying).
function Signal.fireForced(signal: any, ...: any)
	fire(states[signal], nil, true, ...)
end

function Signal.connectionCount(signal: any, predicate: ((ctx: any) -> boolean)?): number
	local state: any = states[signal]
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

function Signal.hasListeners(signal: any): boolean
	local state: any = states[signal]
	return #state.connections > 0 or #state.waiting > 0
end

-- `callback(ctx)` runs after every successful Connect/Once (used to drain queued remote events).
function Signal.onConnect(signal: any, callback: (ctx: any) -> ())
	states[signal].onConnect = callback
end

function Signal.disconnectAll(signal: any)
	local state: any = states[signal]
	for _, conn in state.connections do
		conn.connected = false
	end
	state.connections = {}
	state.waiting = {}
end

function Signal.nameOf(signal: any): string
	return states[signal].name
end

return Signal
