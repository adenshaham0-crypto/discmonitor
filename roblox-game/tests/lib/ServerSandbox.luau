--!strict
-- ServerSandbox: runs the real server-data services (DataService, MonetizationService, StoreService,
-- Telemetry) under Lune, with no Roblox.
--
-- Each service file is loaded with luau.load into an environment that holds stand-ins for exactly what those
-- files use: `game` and its services (DataStoreService, MarketplaceService, PolicyService, AnalyticsService,
-- Players, RunService, Workspace), `task`, `Enum`, a `require` that follows the Rojo tree, and an `os` whose
-- clock is virtual. Time moves only when a spec calls advance(), so backoff, lock expiry, autosave and
-- shutdown run in microseconds and in a fixed order.
--
-- What this proves and what it does not: the control flow of the services (what is written when, what is
-- answered to Roblox, what happens on failure) is executed for real. The stand-ins are written from the
-- documented behaviour of the engine; they are not the engine. A spec that passes here says nothing about
-- limits, timing or errors that only the live platform produces.
--
-- The stand-ins are deliberately strict where it is cheap: a DataStore value that could not be stored
-- (mixed tables, non-string keys, NaN, functions) raises, values are copied on the way in and out like a
-- real round trip, and cancelling the running thread raises as it does in Roblox.

local fs = require("@lune/fs")
local luau = require("@lune/luau")

local ServerSandbox = {}

export type Player = { [string]: any }
export type Handle = { done: boolean, results: { any }, n: number }

local EPOCH = 1_800_000_000

local function deepCopy(value: any): any
	if type(value) ~= "table" then
		return value
	end
	local copy = {}
	for key, item in value do
		copy[key] = deepCopy(item)
	end
	return copy
end

-- Raises when `value` is something a DataStore refuses or would silently change.
local function checkStorable(value: any, path: string)
	local kind = type(value)
	if kind == "boolean" or kind == "string" then
		return
	elseif kind == "number" then
		if value ~= value then
			error(`DataStore: NaN at {path}`, 0)
		end
		return
	elseif kind ~= "table" then
		error(`DataStore: cannot store a {kind} at {path}`, 0)
	end
	local count, strings = 0, 0
	for key, item in value do
		count += 1
		if type(key) == "string" then
			strings += 1
		elseif type(key) ~= "number" then
			error(`DataStore: key of type {type(key)} at {path}`, 0)
		end
		checkStorable(item, `{path}.{tostring(key)}`)
	end
	if strings ~= 0 and strings ~= count then
		error(`DataStore: mixed table at {path}`, 0)
	end
	if strings == 0 and count ~= #value then
		error(`DataStore: array with holes at {path}`, 0)
	end
end

local function normalize(path: string): string
	local parts: { string } = {}
	for part in string.gmatch(path, "[^/]+") do
		if part == ".." then
			table.remove(parts)
		elseif part ~= "." then
			table.insert(parts, part)
		end
	end
	return table.concat(parts, "/")
end

local function dirname(path: string): string
	return string.match(path, "^(.*)/[^/]*$") or ""
end

-- `options.studio` (default false), `options.jobId` (default "job-1"; "" is what Studio reports),
-- `options.data` (the DataStore contents, shared between sandboxes to play two servers or a restart),
-- `options.clock` (shared for the same reason).
function ServerSandbox.new(options: { [string]: any }?)
	local opts: { [string]: any } = options or {}
	local sb = {}

	sb.clock = opts.clock or { now = 0 }
	sb.errors = {} :: { string }
	sb.warnings = {} :: { string }

	local clock = sb.clock
	local timers: { any } = {}
	local deferred: { any } = {}
	local sequence = 0
	local waiting: { [thread]: any } = {}

	-- Scheduler ------------------------------------------------------------------------------------

	local function resume(thread: thread, ...: any)
		local ok, problem = coroutine.resume(thread, ...)
		if not ok then
			table.insert(sb.errors, debug.traceback(thread, tostring(problem)))
		end
	end

	local function toThread(callback: any): thread
		return if type(callback) == "thread" then callback else coroutine.create(callback)
	end

	local task = {}
	function task.spawn(callback: any, ...: any): thread
		local thread = toThread(callback)
		resume(thread, ...)
		return thread
	end
	function task.defer(callback: any, ...: any): thread
		local thread = toThread(callback)
		table.insert(deferred, { thread = thread, args = table.pack(...) })
		return thread
	end
	function task.delay(seconds: number, callback: any, ...: any): thread
		local thread = toThread(callback)
		sequence += 1
		table.insert(
			timers,
			{ at = clock.now + math.max(0, seconds), seq = sequence, thread = thread, args = table.pack(...) }
		)
		return thread
	end
	function task.wait(seconds: number?): number
		local thread = coroutine.running()
		local started = clock.now
		sequence += 1
		local timer = { at = clock.now + math.max(0, seconds or 0), seq = sequence, thread = thread, wait = true }
		waiting[thread] = timer
		table.insert(timers, timer)
		coroutine.yield()
		return clock.now - started
	end
	function task.cancel(thread: thread)
		local status = coroutine.status(thread)
		if status == "running" or status == "normal" then
			error("cannot cancel thread", 2)
		end
		if status == "suspended" then
			coroutine.close(thread)
		end
	end

	local function flush()
		local guard = 0
		while #deferred > 0 do
			guard += 1
			assert(guard < 10000, "ServerSandbox: deferred callbacks never settle")
			local entry = table.remove(deferred, 1)
			if coroutine.status(entry.thread) == "suspended" then
				resume(entry.thread, table.unpack(entry.args, 1, entry.args.n))
			end
		end
	end
	sb.flush = flush

	local function nextTimer(target: number): number?
		local best: number? = nil
		for index, timer in timers do
			if timer.at <= target then
				local current = if best then timers[best] else nil
				if current == nil or timer.at < current.at or (timer.at == current.at and timer.seq < current.seq) then
					best = index
				end
			end
		end
		return best
	end

	-- Moves virtual time forward, running everything that falls due on the way, in order.
	function sb.advance(seconds: number)
		local target = clock.now + seconds
		flush()
		while true do
			local index = nextTimer(target)
			if index == nil then
				break
			end
			local timer = table.remove(timers, index)
			clock.now = math.max(clock.now, timer.at)
			local thread = timer.thread
			if coroutine.status(thread) == "suspended" then
				if timer.wait then
					-- A waiting thread that something else has resumed since is no longer this timer's.
					if waiting[thread] == timer then
						waiting[thread] = nil
						resume(thread)
					end
				else
					resume(thread, table.unpack(timer.args, 1, timer.args.n))
				end
			end
			flush()
		end
		clock.now = math.max(clock.now, target)
	end

	-- Runs `callback` as a server thread. The handle fills in when it returns, which may take advance().
	function sb.run(callback: (...any) -> ...any, ...: any): Handle
		local handle: Handle = { done = false, results = {}, n = 0 }
		task.spawn(function(...: any)
			local results = table.pack(callback(...))
			handle.results = results
			handle.n = results.n
			handle.done = true
		end, ...)
		flush()
		return handle
	end

	-- Signals --------------------------------------------------------------------------------------

	local function newSignal()
		local handlers: { any } = {}
		local signal = {}
		function signal.Connect(_self: any, handler: (...any) -> ())
			local link = { handler = handler, Connected = true }
			function link.Disconnect(_link: any)
				link.Connected = false
				local index = table.find(handlers, link)
				if index then
					table.remove(handlers, index)
				end
			end
			table.insert(handlers, link)
			return link
		end
		function signal.Fire(_self: any, ...: any)
			for _, link in table.clone(handlers) do
				if link.Connected then
					task.spawn(link.handler, ...)
				end
			end
		end
		return signal
	end

	-- Enum -----------------------------------------------------------------------------------------
	-- Any name is accepted; the strict type-check is what proves the names exist. Items are cached so that
	-- comparing two reads of the same item works.

	local Enum = setmetatable({}, {
		__index = function(self: any, typeName: string)
			local items = setmetatable({}, {
				__index = function(inner: any, itemName: string)
					local item = table.freeze({ Name = itemName, EnumType = typeName })
					rawset(inner, itemName, item)
					return item
				end,
			})
			rawset(self, typeName, items)
			return items
		end,
	}) :: any
	sb.Enum = Enum

	-- Players --------------------------------------------------------------------------------------

	local present: { Player } = {}
	local Players = { PlayerAdded = newSignal(), PlayerRemoving = newSignal() }
	function Players.GetPlayers(_self: any): { Player }
		return table.clone(present)
	end
	function Players.GetPlayerByUserId(_self: any, userId: number): Player?
		for _, player in present do
			if player.UserId == userId then
				return player
			end
		end
		return nil
	end

	function sb.removePlayer(player: Player)
		local index = table.find(present, player)
		if index == nil then
			return
		end
		Players.PlayerRemoving:Fire(player)
		table.remove(present, index)
		player.Parent = nil
		flush()
	end

	function sb.addPlayer(userId: number, name: string?): Player
		local player: Player = {
			UserId = userId,
			Name = name or `Player{userId}`,
			DisplayName = name or `Player{userId}`,
			Parent = Players,
			kicked = nil,
		}
		function player.Kick(self: Player, message: string?)
			assert(message == nil or #message <= 500, "Kick message over 500 bytes")
			self.kicked = message or ""
			task.defer(sb.removePlayer, self)
		end
		table.insert(present, player)
		Players.PlayerAdded:Fire(player)
		flush()
		return player
	end

	-- DataStoreService -----------------------------------------------------------------------------

	-- `data[storeName][key]` is what is stored. `failNext` requests raise before anything is read;
	-- `ghostNext` requests are written and then raise, like a write whose answer was lost.
	local dataStore = {
		data = opts.data or {},
		calls = 0,
		writes = 0,
		failNext = 0,
		ghostNext = 0,
		failMessage = "502: API Services rejected request with error. HTTP 500 (Internal Server Error)",
		latency = 0,
		budget = 100,
		unavailable = false,
		userIds = {} :: { [string]: any },
		-- One entry per value written: { key, at (virtual seconds) }.
		log = {} :: { { key: string, at: number } },
	}
	sb.dataStore = dataStore

	local DataStoreService = {}
	function DataStoreService.GetDataStore(_self: any, storeName: string)
		if dataStore.unavailable then
			error("You must publish this place to the web to access DataStore.", 0)
		end
		dataStore.data[storeName] = dataStore.data[storeName] or {}
		local store = {}
		function store.UpdateAsync(_store: any, key: string, transform: (any, any) -> ...any)
			assert(type(key) == "string" and #key >= 1 and #key <= 50, "DataStore key must be 1 to 50 characters")
			dataStore.calls += 1
			if dataStore.latency > 0 then
				task.wait(dataStore.latency)
			end
			if dataStore.failNext > 0 then
				dataStore.failNext -= 1
				error(dataStore.failMessage, 0)
			end
			local contents = dataStore.data[storeName]
			local running = coroutine.running()
			local value, userIds = transform(deepCopy(contents[key]), {})
			assert(coroutine.running() == running, "an UpdateAsync transform must not yield")
			if value == nil then
				return nil
			end
			checkStorable(value, key)
			contents[key] = deepCopy(value)
			dataStore.userIds[key] = userIds
			dataStore.writes += 1
			table.insert(dataStore.log, { key = key, at = clock.now })
			if dataStore.ghostNext > 0 then
				dataStore.ghostNext -= 1
				error(dataStore.failMessage, 0)
			end
			return deepCopy(value), {}
		end
		return store
	end
	function DataStoreService.GetRequestBudgetForRequestType(_self: any, _requestType: any): number
		return dataStore.budget
	end

	-- MarketplaceService ---------------------------------------------------------------------------

	local market = {
		owned = {} :: { [number]: { [number]: boolean } },
		ownsFailNext = 0,
		ownsCalls = 0,
		latency = 0,
		prompts = {} :: { any },
		service = nil :: any,
	}
	sb.market = market

	local MarketplaceService: { [string]: any } = { PromptGamePassPurchaseFinished = newSignal() }
	market.service = MarketplaceService
	function MarketplaceService.UserOwnsGamePassAsync(_self: any, userId: number, passId: number): boolean
		market.ownsCalls += 1
		if market.latency > 0 then
			task.wait(market.latency)
		end
		if market.ownsFailNext > 0 then
			market.ownsFailNext -= 1
			error("HTTP 500 (Internal Server Error)", 0)
		end
		local passes = market.owned[userId]
		return passes ~= nil and passes[passId] == true
	end
	function MarketplaceService.PromptGamePassPurchase(_self: any, player: Player, id: number)
		table.insert(market.prompts, { kind = "pass", player = player, id = id })
	end
	function MarketplaceService.PromptProductPurchase(_self: any, player: Player, id: number)
		table.insert(market.prompts, { kind = "product", player = player, id = id })
	end

	-- Calls the installed ProcessReceipt as Roblox would. The handle's first result is the decision.
	function sb.deliverReceipt(receipt: { [string]: any }): Handle
		return sb.run(function()
			return MarketplaceService.ProcessReceipt(receipt)
		end)
	end

	-- PolicyService and AnalyticsService -----------------------------------------------------------

	local policy = {
		info = {
			ArePaidRandomItemsRestricted = false,
			AreAdsAllowed = true,
			AllowedExternalLinkReferences = {},
		} :: any,
		failNext = 0,
		calls = 0,
	}
	sb.policy = policy
	local PolicyService = {}
	function PolicyService.GetPolicyInfoForPlayerAsync(_self: any, _player: Player): any
		policy.calls += 1
		if policy.failNext > 0 then
			policy.failNext -= 1
			error("PolicyService: request failed", 0)
		end
		return deepCopy(policy.info)
	end

	local analytics = { events = {} :: { any }, throws = false }
	sb.analytics = analytics
	local AnalyticsService = {}
	for _, method in { "LogOnboardingFunnelStepEvent", "LogEconomyEvent", "LogCustomEvent" } do
		AnalyticsService[method] = function(_self: any, ...: any)
			if analytics.throws then
				error("AnalyticsService: not enabled", 0)
			end
			table.insert(analytics.events, { method = method, args = table.pack(...) })
		end
	end

	-- game -----------------------------------------------------------------------------------------

	local RunService = {}
	function RunService.IsStudio(_self: any): boolean
		return opts.studio == true
	end
	function RunService.IsServer(_self: any): boolean
		return true
	end

	local Workspace = {}
	function Workspace.GetServerTimeNow(_self: any): number
		return EPOCH + clock.now
	end

	local closers: { () -> () } = {}
	local services: { [string]: any } = {
		AnalyticsService = AnalyticsService,
		DataStoreService = DataStoreService,
		MarketplaceService = MarketplaceService,
		Players = Players,
		PolicyService = PolicyService,
		RunService = RunService,
		Workspace = Workspace,
	}
	local game: { [string]: any } = { JobId = if opts.jobId ~= nil then opts.jobId else "job-1", PlaceId = 1 }
	function game.GetService(_self: any, name: string): any
		local service = services[name]
		if service == nil then
			error(`ServerSandbox: no stand-in for service {name}`, 2)
		end
		return service
	end
	function game.BindToClose(_self: any, callback: () -> ())
		table.insert(closers, callback)
	end

	-- Shuts the server down as Roblox does: every BindToClose callback at once, at most 30 seconds.
	-- Returns the seconds it took, and whether every callback had returned by then.
	function sb.close(): (number, boolean)
		local started = clock.now
		local handles: { Handle } = {}
		for _, callback in closers do
			table.insert(handles, sb.run(callback))
		end
		local function finished(): boolean
			for _, handle in handles do
				if not handle.done then
					return false
				end
			end
			return true
		end
		while not finished() and clock.now - started < 30 do
			sb.advance(0.25)
		end
		return clock.now - started, finished()
	end

	-- Modules --------------------------------------------------------------------------------------

	local modules: { [string]: any } = {}
	local loading: { [string]: boolean } = {}

	local function node(path: string): any
		return setmetatable({ __path = path, Name = string.match(path, "[^/]+$") }, {
			__index = function(_self: any, name: string): any
				if name == "Parent" then
					return node(dirname(path))
				end
				local child = `{path}/{name}`
				if fs.isDir(child) or fs.isFile(child .. ".luau") then
					return node(child)
				end
				error(`ServerSandbox: {name} is not a child of {path}`, 2)
			end,
		})
	end
	services.ReplicatedStorage = { Shared = node("src/shared") }
	services.ServerScriptService = { Server = node("src/server") }

	local sandboxOs = table.clone(os)
	sandboxOs.clock = function(): number
		return clock.now
	end
	sandboxOs.time = function(): number
		return EPOCH + math.floor(clock.now)
	end

	local load: (path: string) -> any
	local function environment(path: string): { [string]: any }
		return {
			game = game,
			workspace = Workspace,
			task = task,
			Enum = Enum,
			os = sandboxOs,
			script = node(path),
			warn = function(...: any)
				local parts = table.pack(...)
				for index = 1, parts.n do
					parts[index] = tostring(parts[index])
				end
				table.insert(sb.warnings, table.concat(parts, " "))
			end,
			require = function(target: any): any
				if type(target) == "string" then
					return load(normalize(`{dirname(path)}/{target}`))
				end
				return load(target.__path)
			end,
		}
	end

	function load(path: string): any
		local cached = modules[path]
		if cached ~= nil then
			return cached
		end
		assert(not loading[path], `ServerSandbox: {path} requires itself`)
		loading[path] = true
		local source = fs.readFile(path .. ".luau")
		local chunk = luau.load(source, { debugName = path, environment = environment(path) })
		local module = chunk()
		loading[path] = nil
		modules[path] = module
		return module
	end

	-- The module at `path` (from the project root, no extension), loaded inside this sandbox.
	function sb.require(path: string): any
		return load(normalize(path))
	end

	-- Puts `module` in place of the file at `path`. For the services this unit does not own.
	function sb.override(path: string, module: any)
		modules[normalize(path)] = module
	end

	return sb
end

return ServerSandbox
