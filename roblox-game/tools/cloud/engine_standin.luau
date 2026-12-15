--!strict
-- A stand-in for the few engine features the chunk 1 tools need, so the REAL game modules can run under
-- Lune against the place file Rojo built. Used by selftest.luau (the chunk 1 task) and dryrun_chunk1.luau
-- (both boot scripts, one player).
--
-- THIS IS NOT ROBLOX AND PROVES NOTHING ABOUT ROBLOX. It catches logic errors (a nil index, a wrong count, a
-- missing require) before an engine run. What is real here: the instances, their classes, names, properties
-- and attributes (Lune's roblox library), the module sources as Rojo built them into the place, and every
-- line of game code that runs. What is written here from the documented behaviour, and may be wrong:
--   Model:GetPivot (the WorldPivot), Model:GetBoundingBox, Instance:WaitForChild (polls, gives up after at
--   most two real seconds), Workspace:GetServerTimeNow, CollectionService:AddTag, RunService (IsServer,
--   IsClient, Heartbeat fired only when the caller says so), Players (PlayerAdded, PlayerRemoving,
--   GetPlayers, LocalPlayer), and the remotes: FireClient, FireAllClients, FireServer, InvokeServer,
--   OnServerEvent, OnClientEvent, OnServerInvoke. Events fired at a client before it listens are queued, as
--   Roblox does. There is ONE client at most, and server and client share ONE DataModel, so anything a
--   client creates is visible to the server here, unlike in Roblox.
-- Every require of a ModuleScript loads its Source from the place with luau.load, with its own `script`.
-- Each side ("vm") has its own module cache, as a server and a client do. One world at a time per process.

local fs = require("@lune/fs")
local luau = require("@lune/luau")
local roblox = require("@lune/roblox")
local task = require("@lune/task")

local Standin = {}

-- Server time at the start of a world: GetServerTimeNow() is this plus the seconds since.
local SERVER_EPOCH = 1800000000
-- The longest real time a WaitForChild stand-in waits before it gives up and returns nil.
local MAX_REAL_WAIT = 2

type Handler = (...any) -> ()

local function newSignal(): any
	local handlers: { Handler } = {}
	local signal = {}
	function signal.Connect(_self: any, handler: Handler): any
		table.insert(handlers, handler)
		return {
			Connected = true,
			Disconnect = function(connection: any)
				connection.Connected = false
				local at = table.find(handlers, handler)
				if at then
					table.remove(handlers, at)
				end
			end,
		}
	end
	function signal.Fire(_self: any, ...: any)
		for _, handler in table.clone(handlers) do
			task.spawn(handler, ...)
		end
	end
	return signal
end

export type World = {
	dataModel: any,
	printed: { string },
	errors: { string },
	started: number,
	players: { any },
	client: any?,
	heartbeat: any,
	playerAdded: any,
	playerRemoving: any,
	remotes: { [string]: any },
	addPlayer: (userId: number, name: string) -> any,
	removePlayer: (player: any) -> (),
	fireHeartbeat: () -> (),
}

local active: World? = nil
local installed = false

local function world(): World
	local current = active
	if current == nil then
		error("engine_standin: no world: call Standin.world first", 2)
	end
	return current
end

-- The routing record of one remote, by full name.
local function remoteOf(instance: any): any
	local remotes = world().remotes
	local name = instance:GetFullName()
	local record = remotes[name]
	if record == nil then
		record = { server = {}, client = {}, queued = {}, invoke = nil }
		remotes[name] = record
	end
	return record
end

local function deliverToClient(record: any, ...: any)
	if #record.client == 0 then
		table.insert(record.queued, table.pack(...))
		return
	end
	for _, handler in table.clone(record.client) do
		task.defer(handler, ...)
	end
end

local function connector(list: (record: any) -> { Handler }, onFirst: ((record: any) -> ())?): (any) -> any
	return function(instance: any): any
		return {
			Connect = function(_self: any, handler: Handler): any
				local record = remoteOf(instance)
				local handlers = list(record)
				table.insert(handlers, handler)
				if onFirst and #handlers == 1 then
					onFirst(record)
				end
				return {
					Connected = true,
					Disconnect = function(connection: any)
						connection.Connected = false
						local at = table.find(handlers, handler)
						if at then
							table.remove(handlers, at)
						end
					end,
				}
			end,
		}
	end
end

local function sameUser(a: any, b: any): boolean
	return a ~= nil and b ~= nil and a.UserId == b.UserId
end

-- The engine methods Lune's roblox library does not have. Installed once per process.
local function install()
	if installed then
		return
	end
	installed = true
	local CFrame, Vector3 = roblox.CFrame, roblox.Vector3

	roblox.implementMethod("Model", "GetPivot", function(self: any): any
		local ok, pivot = pcall(function()
			return self.WorldPivot
		end)
		return if ok and pivot ~= nil then pivot else CFrame.new()
	end)
	roblox.implementMethod("Model", "GetBoundingBox", function(self: any): (any, any)
		local lo = { math.huge, math.huge, math.huge }
		local hi = { -math.huge, -math.huge, -math.huge }
		for _, part in self:GetDescendants() do
			if part:IsA("BasePart") then
				local cf, size = part.CFrame, part.Size
				local axes = { cf.XVector, cf.YVector, cf.ZVector }
				local half = { size.X / 2, size.Y / 2, size.Z / 2 }
				local pos = { cf.Position.X, cf.Position.Y, cf.Position.Z }
				for a = 1, 3 do
					local extent = 0
					for b = 1, 3 do
						local v = axes[b]
						local component = if a == 1 then v.X elseif a == 2 then v.Y else v.Z
						extent += math.abs(component) * half[b]
					end
					lo[a] = math.min(lo[a], pos[a] - extent)
					hi[a] = math.max(hi[a], pos[a] + extent)
				end
			end
		end
		local centre = Vector3.new((lo[1] + hi[1]) / 2, (lo[2] + hi[2]) / 2, (lo[3] + hi[3]) / 2)
		return CFrame.new(centre), Vector3.new(hi[1] - lo[1], hi[2] - lo[2], hi[3] - lo[3])
	end)
	roblox.implementMethod("Instance", "WaitForChild", function(self: any, name: string, timeout: number?): any
		local found = self:FindFirstChild(name)
		local limit = math.min(timeout or MAX_REAL_WAIT, MAX_REAL_WAIT)
		local waited = 0
		while found == nil and waited < limit do
			waited += task.wait(0.01)
			found = self:FindFirstChild(name)
		end
		return found
	end)
	roblox.implementMethod("Workspace", "GetServerTimeNow", function(_self: any): number
		return SERVER_EPOCH + (os.clock() - world().started)
	end)

	-- Remotes.
	roblox.implementMethod("RemoteEvent", "FireClient", function(self: any, player: any, ...: any)
		if sameUser(player, world().client) then
			deliverToClient(remoteOf(self), ...)
		end
	end)
	roblox.implementMethod("RemoteEvent", "FireAllClients", function(self: any, ...: any)
		if world().client ~= nil then
			deliverToClient(remoteOf(self), ...)
		end
	end)
	roblox.implementMethod("RemoteEvent", "FireServer", function(self: any, ...: any)
		local player = world().client
		for _, handler in table.clone(remoteOf(self).server) do
			task.defer(handler, player, ...)
		end
	end)
	roblox.implementProperty(
		"RemoteEvent",
		"OnServerEvent",
		connector(function(record: any): { Handler }
			return record.server
		end)
	)
	roblox.implementProperty(
		"RemoteEvent",
		"OnClientEvent",
		connector(function(record: any): { Handler }
			return record.client
		end, function(record: any)
			local queued = record.queued
			record.queued = {}
			for _, args in queued do
				deliverToClient(record, table.unpack(args, 1, args.n))
			end
		end)
	)
	roblox.implementProperty("RemoteFunction", "OnServerInvoke", function(self: any): any
		return remoteOf(self).invoke
	end, function(self: any, value: any)
		remoteOf(self).invoke = value
	end)
	roblox.implementMethod("RemoteFunction", "InvokeServer", function(self: any, ...: any): ...any
		local invoke = remoteOf(self).invoke
		if invoke == nil then
			error(`engine_standin: {self:GetFullName()} has no OnServerInvoke`, 0)
		end
		return invoke(world().client, ...)
	end)
end

-- A fresh DataModel from the place file. Replaces any earlier world.
function Standin.world(placeFile: string): World
	install()
	local dataModel = roblox.deserializePlace(fs.readFile(placeFile))
	local new: World
	new = {
		dataModel = dataModel,
		printed = {},
		errors = {},
		started = os.clock(),
		players = {},
		client = nil,
		heartbeat = newSignal(),
		playerAdded = newSignal(),
		playerRemoving = newSignal(),
		remotes = {},
		addPlayer = function(userId: number, name: string): any
			local player = roblox.Instance.new("Player")
			player.UserId = userId
			player.Name = name
			player.DisplayName = name
			player.Parent = dataModel:GetService("Players")
			table.insert(new.players, player)
			new.playerAdded:Fire(player)
			return player
		end,
		removePlayer = function(player: any)
			for index, other in new.players do
				if sameUser(other, player) then
					table.remove(new.players, index)
					break
				end
			end
			new.playerRemoving:Fire(player)
			player.Parent = nil
		end,
		fireHeartbeat = function()
			new.heartbeat:Fire(1 / 60)
		end,
	}
	active = new
	return new
end

export type Vm = {
	side: string,
	env: { [string]: any },
	require: (target: any) -> any,
	runScript: (scriptInstance: any) -> (),
	load: (source: string, debugName: string) -> (...any) -> ...any,
}

-- One side of the game: "server", "client" (needs the world's client player) or "task" (a Luau Execution
-- task: a server where nothing is running). Each has its own module cache.
function Standin.vm(w: World, side: string): Vm
	local dataModel = w.dataModel
	local isServer = side ~= "client"
	local runService = {
		IsServer = function(): boolean
			return isServer
		end,
		IsClient = function(): boolean
			return not isServer
		end,
		IsStudio = function(): boolean
			return false
		end,
		IsRunning = function(): boolean
			return side ~= "task"
		end,
		IsRunMode = function(): boolean
			return false
		end,
		Heartbeat = w.heartbeat,
	}
	local players = {
		PlayerAdded = w.playerAdded,
		PlayerRemoving = w.playerRemoving,
		LocalPlayer = if side == "client" then w.client else nil,
		GetPlayers = function(): { any }
			return table.clone(w.players)
		end,
	}
	local collection = {
		AddTag = function(_self: any, instance: any, tag: string)
			assert(type(tag) == "string", "AddTag: the tag must be a string")
			instance:AddTag(tag)
		end,
		HasTag = function(_self: any, instance: any, tag: string): boolean
			return instance:HasTag(tag)
		end,
	}
	local stubs: { [string]: any } = { RunService = runService, Players = players, CollectionService = collection }
	local game = setmetatable({}, {
		__index = function(_, key: string): any
			if key == "PlaceVersion" or key == "PlaceId" or key == "GameId" then
				return 0
			elseif key == "GetService" then
				return function(_self: any, name: string): any
					return stubs[name] or dataModel:GetService(name)
				end
			end
			return dataModel[key]
		end,
	})

	local function capture(prefix: string): (...any) -> ()
		return function(...: any)
			local parts: { string } = {}
			for index = 1, select("#", ...) do
				table.insert(parts, tostring((select(index, ...))))
			end
			local line = prefix .. table.concat(parts, " ")
			table.insert(w.printed, `{side}: {line}`)
			-- The boot and PIVOT lines use warn on purpose (Roblox logs keep only Warning and Error), so they are not failures.
			if
				prefix ~= ""
				and not string.find(line, "[Glowyard] BOOT-OK", 1, true)
				and not string.find(line, "[Glowyard] PIVOT", 1, true)
			then
				table.insert(w.errors, `{side}: {line}`)
			end
		end
	end

	local base: { [string]: any } = {
		game = game,
		workspace = dataModel:GetService("Workspace"),
		task = task,
		print = capture(""),
		warn = capture("WARN "),
	}
	for name, value in roblox :: any do
		if string.match(name, "^%u") then
			base[name] = value
		end
	end

	local cache: { [string]: { any } } = {}
	local vm: Vm
	local function envFor(scriptInstance: any?): { [string]: any }
		local env = table.clone(base)
		env.script = scriptInstance
		env.require = function(target: any): any
			return vm.require(if type(target) == "string" then { from = scriptInstance, path = target } else target)
		end
		return env
	end

	local function resolve(target: any): any
		if type(target) == "table" and target.path ~= nil then
			-- A string require: "./X" is a sibling, "../X" one folder up.
			local from = target.from
			if from == nil then
				error(`engine_standin: string require "{target.path}" with no script`, 0)
			end
			local at = from.Parent
			for segment in string.gmatch(target.path, "[^/]+") do
				if segment == ".." then
					at = at.Parent
				elseif segment ~= "." then
					local child = at:FindFirstChild(segment)
					if child == nil then
						error(`engine_standin: {from:GetFullName()} requires "{target.path}": no {segment}`, 0)
					end
					at = child
				end
			end
			return at
		end
		return target
	end

	vm = {
		side = side,
		env = base,
		require = function(target: any): any
			local module = resolve(target)
			if module == nil or module.ClassName ~= "ModuleScript" then
				error(`engine_standin: require of something that is not a ModuleScript`, 0)
			end
			local key = module:GetFullName()
			local cached = cache[key]
			if cached ~= nil then
				return cached[1]
			end
			local chunk = luau.load(module.Source, { debugName = key, environment = envFor(module) })
			local value = chunk()
			cache[key] = { value }
			return value
		end,
		runScript = function(scriptInstance: any)
			local chunk = luau.load(
				scriptInstance.Source,
				{ debugName = scriptInstance:GetFullName(), environment = envFor(scriptInstance) }
			)
			task.spawn(function()
				local ok, err = pcall(chunk)
				if not ok then
					capture("ERROR ")(`{scriptInstance:GetFullName()}: {tostring(err)}`)
				end
			end)
		end,
		load = function(source: string, debugName: string): (...any) -> ...any
			return luau.load(source, { debugName = debugName, environment = envFor(nil) })
		end,
	}
	if side == "client" and w.client == nil then
		error("engine_standin: a client vm needs a player: set world.client first", 2)
	end
	return vm
end

return Standin
