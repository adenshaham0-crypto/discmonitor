--!strict
-- Lightweight event object. In Roblox each handler runs through task.spawn, so a handler that yields cannot stall
-- the code that fired the signal; under Lune (no `task` global) handlers are called directly.
-- A handler connected while a fire is in progress first runs on the next fire. After destroy() the signal is
-- inert: fire does nothing and connect returns an already-disconnected connection.

export type Connection = { disconnect: (self: Connection) -> (), connected: boolean }
export type Signal<T... = ...any> = {
	connect: (self: Signal<T...>, handler: (T...) -> ()) -> Connection,
	once: (self: Signal<T...>, handler: (T...) -> ()) -> Connection,
	fire: (self: Signal<T...>, T...) -> (),
	destroy: (self: Signal<T...>) -> (),
}

type Handler = (...any) -> ()
type Link = { connected: boolean, disconnect: (self: Link) -> (), handler: Handler, owner: State }
-- `links` is copy-on-write: it is replaced, never mutated, so a fire in progress keeps the list it started with.
type State = { links: { Link }, destroyed: boolean }

local Signal = {}

local Methods = {}
Methods.__index = Methods

-- Runs as the xpcall message handler, i.e. before the stack unwinds, so the traceback points at the failing line.
local function report(message: any)
	local text = "[Signal] handler error: " .. debug.traceback(tostring(message), 2)
	if warn then
		warn(text)
	else
		print(text)
	end
end

local function invoke(handler: Handler, ...: any)
	xpcall(handler, report, ...)
end

local function run(handler: Handler, ...: any)
	-- Under Lune `task` is an undefined global, and reading one yields nil rather than erroring.
	if task then
		task.spawn(invoke, handler, ...)
	else
		invoke(handler, ...)
	end
end

local function disconnect(link: Link)
	if not link.connected then
		return
	end
	link.connected = false
	local owner = link.owner
	local index = table.find(owner.links, link)
	if index then
		local links = table.clone(owner.links)
		table.remove(links, index)
		owner.links = links
	end
end

function Methods.connect(self: State, handler: Handler): Connection
	local link: Link = { connected = not self.destroyed, disconnect = disconnect, handler = handler, owner = self }
	if link.connected then
		local links = table.clone(self.links)
		table.insert(links, link)
		self.links = links
	end
	return (link :: any) :: Connection
end

function Methods.once(self: State, handler: Handler): Connection
	local connection: Connection
	connection = Methods.connect(self, function(...)
		-- Disconnect first so a handler that fires the signal again cannot re-enter itself.
		connection:disconnect()
		handler(...)
	end)
	return connection
end

function Methods.fire(self: State, ...: any)
	for _, link in self.links do
		-- An earlier handler in this same fire may have disconnected this one.
		if link.connected then
			run(link.handler, ...)
		end
	end
end

function Methods.destroy(self: State)
	for _, link in self.links do
		link.connected = false
	end
	self.links = {}
	self.destroyed = true
end

function Signal.new(): Signal<...any>
	return (setmetatable({ links = {}, destroyed = false }, Methods) :: any) :: Signal<...any>
end

return Signal
