--!strict
-- The only module that touches RemoteEvent / RemoteFunction instances. Everything else names a remote by the string
-- listed in RemoteNames, so a typo fails loudly at the call site instead of creating or waiting for a stray remote.
--
-- Client -> server traffic is untrusted: every server handler is rate-limited per player and runs inside xpcall,
-- and an invoke handler is bounded in time so the client's InvokeServer always returns.
-- The server never invokes a client: a client that withholds its reply would hang the calling server thread.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local RateLimiter = require(ReplicatedStorage.Shared.Util.RateLimiter)
local RemoteNames = require(script.Parent.RemoteNames)

-- Token bucket per player, per remote. Defaults: 8 calls/s sustained, bursts of 16.
export type HandlerOptions = { rate: number?, burst: number? }

type Kind = "RemoteEvent" | "RemoteFunction"

local FOLDER_NAME = "Remotes"
local DEFAULT_RATE = 8
local DEFAULT_BURST = 16
-- Longest an invoke handler may take. After this the client is answered with nil and the handler is cancelled.
local INVOKE_TIMEOUT_SECONDS = 10
-- Dropped calls are reported at most this often per remote, so a spamming client cannot flood the log instead.
local DROP_WARN_INTERVAL_SECONDS = 30

local isServer = RunService:IsServer()

local kinds: { [string]: Kind } = {}
-- Server: filled by setupServer. Client: filled lazily as remotes are first used.
local remotes: { [string]: Instance } = {}
local limiters: { RateLimiter.RateLimiter } = {}
local hasServerHandler: { [string]: true } = {}
local isSetUp = false

local function declare(names: { string }, kind: Kind)
	for _, name in names do
		-- Remotes share one folder, so a repeated name would make the client's WaitForChild ambiguous.
		if kinds[name] ~= nil then
			error(`RemoteNames lists "{name}" more than once`)
		end
		kinds[name] = kind
	end
end
declare(RemoteNames.events, "RemoteEvent")
declare(RemoteNames.functions, "RemoteFunction")

local Net = {}

local function assertServer(functionName: string)
	if not isServer then
		error(`Net.{functionName} can only be called on the server`, 3)
	end
end

local function assertClient(functionName: string)
	if isServer then
		error(`Net.{functionName} can only be called on the client`, 3)
	end
end

-- Creates ReplicatedStorage.Remotes with one remote per RemoteNames entry. Safe to call more than once.
function Net.setupServer()
	assertServer("setupServer")
	if isSetUp then
		return
	end
	isSetUp = true

	local folder = Instance.new("Folder")
	folder.Name = FOLDER_NAME
	for name, kind in kinds do
		local remote = Instance.new(kind)
		remote.Name = name
		remote.Parent = folder
		remotes[name] = remote
	end
	folder.Parent = ReplicatedStorage

	Players.PlayerRemoving:Connect(function(player: Player)
		for _, limiter in limiters do
			limiter:forget(player.UserId)
		end
	end)
end

-- Errors are raised at level 4: resolve <- eventNamed/functionNamed <- Net.x <- the caller that passed the name.
local function resolve(name: string, kind: Kind): Instance
	if kinds[name] ~= kind then
		error(`Net: "{name}" is not a {kind} listed in RemoteNames`, 4)
	end
	local remote = remotes[name]
	if remote == nil then
		if isServer then
			Net.setupServer()
			remote = remotes[name]
		else
			remote = ReplicatedStorage:WaitForChild(FOLDER_NAME):WaitForChild(name)
			remotes[name] = remote
		end
	end
	return remote
end

local function eventNamed(name: string): RemoteEvent
	return resolve(name, "RemoteEvent") :: RemoteEvent
end

local function functionNamed(name: string): RemoteFunction
	return resolve(name, "RemoteFunction") :: RemoteFunction
end

-- Registers `name` as handled and returns its admission check: true when this call from `player` may run.
local function admission(name: string, options: HandlerOptions?): (player: Player) -> boolean
	-- One handler per remote keeps "per player, per remote" literally true (and OnServerInvoke holds only one anyway).
	if hasServerHandler[name] then
		error(`Net: "{name}" already has a server handler`, 3)
	end
	hasServerHandler[name] = true

	local rate = if options and options.rate then options.rate else DEFAULT_RATE
	local burst = if options and options.burst then options.burst else DEFAULT_BURST
	local limiter = RateLimiter.new(rate, burst)
	table.insert(limiters, limiter)
	local lastWarnAt = -math.huge

	return function(player: Player): boolean
		-- A call can be delivered after its sender left. Admitting it would run game logic for a player whose
		-- data is being released, and would recreate a bucket that PlayerRemoving has already forgotten.
		if player.Parent == nil then
			return false
		end
		local now = os.clock()
		if limiter:allow(player.UserId, now) then
			return true
		end
		if now - lastWarnAt >= DROP_WARN_INTERVAL_SECONDS then
			lastWarnAt = now
			warn(`[Net] "{name}" is over its rate limit for user {player.UserId}; dropping calls`)
		end
		return false
	end
end

-- Runs as the xpcall message handler, i.e. before the stack unwinds, so the traceback points at the failing line.
local function errorReporter(name: string): (message: any) -> ()
	return function(message: any)
		warn(`[Net] handler for "{name}" failed: {debug.traceback(tostring(message), 2)}`)
	end
end

function Net.fireClient(player: Player, name: string, ...: any)
	assertServer("fireClient")
	local remote = eventNamed(name)
	-- Callers often get here after a yield, by which time the player may have left.
	if player.Parent ~= nil then
		remote:FireClient(player, ...)
	end
end

function Net.fireAllClients(name: string, ...: any)
	assertServer("fireAllClients")
	eventNamed(name):FireAllClients(...)
end

-- At most one handler per remote. Calls over the rate limit are dropped; a handler error is logged, never rethrown.
function Net.onServerEvent(name: string, handler: (player: Player, ...any) -> (), options: HandlerOptions?)
	assertServer("onServerEvent")
	local remote = eventNamed(name)
	local admit = admission(name, options)
	local report = errorReporter(name)

	remote.OnServerEvent:Connect(function(player: Player, ...: any)
		if admit(player) then
			xpcall(handler, report, player, ...)
		end
	end)
end

-- At most one handler per remote. The client always gets an answer: the handler's results, or nil when the call was
-- rate-limited, the handler errored, or it was still yielding after INVOKE_TIMEOUT_SECONDS (it is then cancelled
-- mid-yield, so invoke handlers must be quick and must not leave state half-written across a yield).
function Net.onServerInvoke(name: string, handler: (player: Player, ...any) -> ...any, options: HandlerOptions?)
	assertServer("onServerInvoke")
	local remote = functionNamed(name)
	local admit = admission(name, options)
	local report = errorReporter(name)

	remote.OnServerInvoke = function(player: Player, ...: any): ...any
		if not admit(player) then
			return nil
		end

		-- The handler runs on its own thread. If it ran on this one and never came back from a yield, nothing
		-- could make this callback return, and the client's InvokeServer would hang with it.
		local caller = coroutine.running()
		local callerIsWaiting = false
		local results: { [number]: any, n: number }? = nil
		local worker = task.spawn(function(...: any)
			results = table.pack(xpcall(handler, report, player, ...))
			if callerIsWaiting then
				task.spawn(caller)
			end
		end, ...)

		if results == nil then
			local timer = task.delay(INVOKE_TIMEOUT_SECONDS, function()
				task.cancel(worker)
				warn(`[Net] handler for "{name}" was cancelled after yielding for {INVOKE_TIMEOUT_SECONDS}s`)
				task.spawn(caller)
			end)
			callerIsWaiting = true
			coroutine.yield()
			-- Resumed by the worker: the timer is still pending. Resumed by the timer: it is the thread running
			-- us, and cancelling a running thread is an error.
			if results ~= nil then
				task.cancel(timer)
			end
		end

		if results ~= nil and results[1] then
			return table.unpack(results, 2, results.n)
		end
		return nil
	end
end

function Net.fireServer(name: string, ...: any)
	assertClient("fireServer")
	eventNamed(name):FireServer(...)
end

-- Yields. Returns nil when the server dropped the call or its handler failed (see onServerInvoke).
function Net.invokeServer(name: string, ...: any): ...any
	assertClient("invokeServer")
	return functionNamed(name):InvokeServer(...)
end

function Net.onClientEvent(name: string, handler: (...any) -> ()): RBXScriptConnection
	assertClient("onClientEvent")
	return eventNamed(name).OnClientEvent:Connect(handler)
end

return Net
