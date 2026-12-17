--!strict
-- A stand-in for the few engine features the chunk tools need, so the REAL game modules can run under
-- Lune against the place file Rojo built. Used by selftest.luau (the chunk 1, 2 and 3 tasks), dryrun_chunk2.luau
-- (both boot scripts, one player, taps on the yard) and dryrun_chunk3.luau (the HUD, taps on its buttons).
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
--   Roblox does. Tables sent through any remote, both ways, are copied, as a remote does; `holdInvokes`
--   keeps a call from reaching the server until the caller lets it go, which stands in for network delay.
--   Chunk 2 adds: RunService:BindToRenderStep and UnbindFromRenderStep (the bound functions run only when the
--   caller fires a render step), UserInputService.InputBegan and InputEnded (fired by the caller with a plain
--   table for the InputObject), TweenService:Create (the tween does nothing; Play and Cancel are accepted),
--   TweenInfo.new, CFrame.lookAt (Lune's own points the wrong way), and Camera:ScreenPointToRay for a plain
--   pinhole camera with a VIEWPORT-sized screen and no
--   top-bar inset (Roblox's own accounts for the inset; that is one of the things a phone run checks).
--   Chunk 3 adds: a PlayerGui in every player, and GuiButton.Activated, which fires only when the caller says
--   so (world.activate(button)): there is no screen, so nothing here knows where a button is or whether a tap
--   would reach it.
--   Round Toy R1 adds world.skip(seconds): moves server time (GetServerTimeNow) and os.time() in every vm forward
--   together by whole seconds, so a dry run can sit idle for 40 s without waiting 40 real seconds. world.osTime()
--   is os.time() as the game code sees it.
--   Polish pass 1 (build/polish/spec.md 4.7) adds: ParticleEmitter:Emit (counted in world.emitted), Sound:Play,
--   Stop, Pause and Resume with IsPlaying (Play logs { id, speed } in world.soundsPlayed), Camera:WorldToViewportPoint
--   and WorldToScreenPoint (the inverse of the pinhole ScreenPointToRay above: no inset), GuiService:GetGuiInset
--   (zeros), StarterGui:SetCoreGuiEnabled, GetCoreGuiEnabled and SetCore (recorded in world.coreGui and world.core),
--   ContentProvider:PreloadAsync (does nothing), ReplicatedFirst:RemoveDefaultLoadingScreen (sets
--   world.loadingRemoved), a global UserSettings() whose UserGameSettings has SavedQualityLevel.Value 0, TouchEnabled
--   true on the UserInputService stub, and a readable LocalTransparencyModifier (default 0) on every BasePart and
--   Decal. Lune's roblox library knows that property but has no default for it, so reading it before any write
--   throws, and implementProperty cannot replace a property the library knows: so every BasePart and Decal of the
--   place, and every one Instance.new makes in a vm, gets LocalTransparencyModifier = 0 written at once (and every
--   Sound IsPlaying = false). An instance a tool makes with Lune's own roblox.Instance.new does not: a check that
--   builds a test model calls Standin.readable(instance) on it (dryrun_polish's ctx.roblox.Instance.new does this
--   itself), or makes it with a vm's env.Instance.new. The warn whitelist gains "[Glowyard] SCENE ".
--   Polish pass 1 tuning adds two more places where Lune 0.10.4 is not Roblox:
--   * ColorSequence.new(c0, c1): Lune puts c0 at both keypoints; Roblox's keypoints are (0, c0) and (1, c1). Every vm
--     env gets Standin.ColorSequence instead (patched as CFrame.lookAt is; dryrun_polish's ctx.roblox uses it too):
--     two colours give those two keypoints, one colour or a keypoint list goes to Lune's own, which gets them right.
--   * BasePart.Position: Lune stores Position and CFrame as two separate properties, so Position has no default (a
--     read before a write throws, like LocalTransparencyModifier) and writing either one leaves the other as it was.
--     Neither implementProperty (the library knows Position) nor the Instance metatable (locked) can tie them, so
--     the stand-in mirrors them, and records the Position and CFrame it leaves on each part. Every BasePart of the
--     place, and every one a vm's Instance.new or Standin.readable gets, is mirrored at once; and at each frame
--     boundary (when a world is made, before and after the handlers of world.fireHeartbeat, after the bound
--     functions of world.fireRenderStep, and on Standin.syncPositions(), which dryrun_polish's settle calls) every
--     BasePart in the DataModel is mirrored again. A part with no record (new, of the place file, a Clone, one made
--     with Lune's own Instance.new) takes its CFrame: Position = CFrame.Position, written with no read first. A
--     recorded part whose Position alone changed since its last mirror has its CFrame moved there with its rotation
--     kept, as Roblox's Position setter does; if its CFrame changed too, the CFrame wins, as it did before this
--     tuning (the stand-in cannot tell which was written last, and a CFrame written back unchanged looks unwritten).
--     So Position reads as CFrame.Position from the boundary after a CFrame write on, not on the very next line
--     (Standin.syncPositions(part) mirrors one part, or a model, at once). Game code still reads CFrame.Position, as
--     ToyWorld does, which is right at once. The mirror of a new part runs inside whatever makes it, so a TAPMS
--     frame's redraw includes it (as a new part's cost is in Roblox's); the boundary passes are outside that frame.
--   There is ONE client at most, and server and client share ONE DataModel, so anything a client creates is
--   visible to the server here, unlike in Roblox.
-- Every require of a ModuleScript loads its Source from the place with luau.load, with its own `script`.
-- Each side ("vm") has its own module cache, as a server and a client do. One world at a time per process.

local fs = require("@lune/fs")
local luau = require("@lune/luau")
local roblox = require("@lune/roblox")
local task = require("@lune/task")

local Vector3 = roblox.Vector3

local Standin = {}

-- Server time at the start of a world: GetServerTimeNow() is this plus the seconds since.
local SERVER_EPOCH = 1800000000
-- The longest real time a WaitForChild stand-in waits before it gives up and returns nil.
local MAX_REAL_WAIT = 2
-- The screen of the stand-in camera, in pixels: the smallest phone of Yard Toy Contract 4.5, in landscape.
Standin.VIEWPORT = { 667, 375 }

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
	-- Seconds world.skip has added to server time and os.time().
	offset: number,
	playerAdded: any,
	playerRemoving: any,
	remotes: { [string]: any },
	renderSteps: { [string]: { priority: number, fn: (number) -> () } },
	inputBegan: any,
	inputEnded: any,
	-- The Activated signal of every GuiButton something has read it from: { button, signal } pairs.
	buttons: { { button: any, signal: any } },
	-- While true, an InvokeServer waits before it reaches the server. `invokesWaiting` counts the calls held.
	holdInvokes: boolean,
	invokesWaiting: number,
	addPlayer: (userId: number, name: string) -> any,
	removePlayer: (player: any) -> (),
	fireHeartbeat: () -> (),
	fireRenderStep: () -> (),
	activate: (button: any) -> (),
	skip: (seconds: number) -> (),
	osTime: () -> number,
	-- Polish pass 1: particles ParticleEmitter:Emit was asked for, every Sound:Play, the StarterGui core settings,
	-- and whether ReplicatedFirst:RemoveDefaultLoadingScreen was called.
	emitted: number,
	soundsPlayed: { { id: string, speed: number } },
	coreGui: { [string]: boolean },
	core: { [string]: any },
	loadingRemoved: boolean,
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

-- What a remote does to a table argument: the receiver gets a copy. (Roblox also drops functions, metatables
-- and mixed keys; nothing here sends those.)
local function copyArgument(value: any): any
	if type(value) ~= "table" then
		return value
	end
	local copy = {}
	for key, item in value do
		copy[copyArgument(key)] = copyArgument(item)
	end
	return copy
end

-- The engine methods Lune's roblox library does not have. Installed once per process.
local function install()
	if installed then
		return
	end
	installed = true
	local CFrame = roblox.CFrame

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
		local current = world()
		return SERVER_EPOCH + (os.clock() - current.started) + current.offset
	end)

	-- Remotes.
	-- Every remote hands the receiver copies of its table arguments (and an invoke's caller copies of the
	-- answer), so a later change on one side is not seen by the other until it is sent again.
	local function copyAll(...: any): ...any
		local args = table.pack(...)
		for index = 1, args.n do
			args[index] = copyArgument(args[index])
		end
		return table.unpack(args, 1, args.n)
	end
	roblox.implementMethod("RemoteEvent", "FireClient", function(self: any, player: any, ...: any)
		if sameUser(player, world().client) then
			deliverToClient(remoteOf(self), copyAll(...))
		end
	end)
	roblox.implementMethod("RemoteEvent", "FireAllClients", function(self: any, ...: any)
		if world().client ~= nil then
			deliverToClient(remoteOf(self), copyAll(...))
		end
	end)
	roblox.implementMethod("RemoteEvent", "FireServer", function(self: any, ...: any)
		local player = world().client
		for _, handler in table.clone(remoteOf(self).server) do
			task.defer(handler, player, copyAll(...))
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
		local current = world()
		if current.holdInvokes then
			current.invokesWaiting += 1
			while current.holdInvokes do
				task.wait(0.01)
			end
			current.invokesWaiting -= 1
		end
		local invoke: ((...any) -> ...any)? = remoteOf(self).invoke
		if invoke == nil then
			error(`engine_standin: {self:GetFullName()} has no OnServerInvoke`, 0)
		end
		return copyAll(invoke(current.client, copyAll(...)))
	end)

	-- GuiButton.Activated: one signal per button. Lune hands out a new userdata for the same instance on each
	-- read, so the button is found with ==, not used as a table key.
	roblox.implementProperty("GuiButton", "Activated", function(self: any): any
		local buttons = world().buttons
		for _, entry in buttons do
			if entry.button == self then
				return entry.signal
			end
		end
		local signal = newSignal()
		table.insert(buttons, { button = self, signal = signal })
		return signal
	end)

	-- A pinhole camera: the ray from the camera's position through pixel (x, y) of a VIEWPORT-sized screen,
	-- with the camera's vertical FieldOfView. No top-bar inset. Returns a Ray with a unit direction.
	roblox.implementMethod("Camera", "ScreenPointToRay", function(self: any, x: number, y: number, depth: number?): any
		local width, height = Standin.VIEWPORT[1], Standin.VIEWPORT[2]
		local tanHalf = math.tan(math.rad(self.FieldOfView) / 2)
		local nx = (2 * x / width - 1) * tanHalf * (width / height)
		local ny = (1 - 2 * y / height) * tanHalf
		local cframe = self.CFrame
		local direction = cframe:VectorToWorldSpace(Vector3.new(nx, ny, -1)).Unit
		return roblox.Ray.new(cframe.Position + direction * (depth or 0), direction)
	end)

	-- Polish pass 1 ------------------------------------------------------------------------------------------------

	-- The inverse of ScreenPointToRay: pixel (x, y) of a world point on the VIEWPORT-sized screen, and its depth along
	-- the view (the same maths as dryrun_round1's screenPoint). onScreen: in front of the camera and inside the screen.
	local function project(self: any, point: any): (any, boolean)
		local width, height = Standin.VIEWPORT[1], Standin.VIEWPORT[2]
		local tanHalf = math.tan(math.rad(self.FieldOfView) / 2)
		local p = self.CFrame:PointToObjectSpace(point)
		local depth = -p.Z
		if depth == 0 then
			return Vector3.new(0, 0, 0), false
		end
		local nx = (p.X / depth) / (tanHalf * width / height)
		local ny = (p.Y / depth) / tanHalf
		local px, py = (nx + 1) / 2 * width, (1 - ny) / 2 * height
		return Vector3.new(px, py, depth), depth > 0 and px >= 0 and px <= width and py >= 0 and py <= height
	end
	roblox.implementMethod("Camera", "WorldToViewportPoint", project)
	roblox.implementMethod("Camera", "WorldToScreenPoint", project)

	roblox.implementMethod("ParticleEmitter", "Emit", function(_self: any, count: number?)
		-- Roblox's default particleCount is 16.
		world().emitted += if type(count) == "number" then count else 16
	end)

	local function soundId(sound: any): string
		local ok, id = pcall(function(): any
			return sound.SoundId
		end)
		return if ok and type(id) == "string" then id else ""
	end
	local function setPlaying(sound: any, playing: boolean)
		pcall(function()
			sound.IsPlaying = playing
		end)
		pcall(function()
			sound.Playing = playing
		end)
	end
	roblox.implementMethod("Sound", "Play", function(self: any)
		local ok, speed = pcall(function(): any
			return self.PlaybackSpeed
		end)
		table.insert(
			world().soundsPlayed,
			{ id = soundId(self), speed = if ok and type(speed) == "number" then speed else 1 }
		)
		setPlaying(self, true)
	end)
	roblox.implementMethod("Sound", "Stop", function(self: any)
		setPlaying(self, false)
	end)
	roblox.implementMethod("Sound", "Pause", function(self: any)
		setPlaying(self, false)
	end)
	roblox.implementMethod("Sound", "Resume", function(self: any)
		setPlaying(self, true)
	end)

	roblox.implementMethod("GuiService", "GetGuiInset", function(_self: any): (any, any)
		return roblox.Vector2.new(0, 0), roblox.Vector2.new(0, 0)
	end)

	local function coreName(kind: any): string
		local ok, name = pcall(function(): any
			return kind.Name
		end)
		return if ok and type(name) == "string" then name else tostring(kind)
	end
	roblox.implementMethod("StarterGui", "SetCoreGuiEnabled", function(_self: any, kind: any, enabled: boolean)
		world().coreGui[coreName(kind)] = enabled == true
	end)
	roblox.implementMethod("StarterGui", "GetCoreGuiEnabled", function(_self: any, kind: any): boolean
		return world().coreGui[coreName(kind)] ~= false
	end)
	roblox.implementMethod("StarterGui", "SetCore", function(_self: any, name: string, value: any)
		world().core[name] = value
	end)

	roblox.implementMethod("ContentProvider", "PreloadAsync", function(_self: any, _list: any, _callback: any) end)
	roblox.implementMethod("ReplicatedFirst", "RemoveDefaultLoadingScreen", function(_self: any)
		world().loadingRemoved = true
	end)
end

-- ColorSequence as Roblox has it (see the header): ColorSequence.new(c0, c1) gives the keypoints (0, c0) and (1, c1).
-- One colour or a keypoint list goes to Lune's own ColorSequence.new, which gets them right.
Standin.ColorSequence = setmetatable({
	new = function(...: any): any
		local first, second = ...
		if typeof(first) == "Color3" and typeof(second) == "Color3" then
			return roblox.ColorSequence.new({
				roblox.ColorSequenceKeypoint.new(0, first),
				roblox.ColorSequenceKeypoint.new(1, second),
			})
		end
		return roblox.ColorSequence.new(...)
	end,
}, { __index = roblox.ColorSequence })

-- The BasePart.Position mirror (see the header): the Position and the CFrame the stand-in last left on each BasePart,
-- by its GetDebugId (Lune hands out a new userdata for the same instance on each read). Cleared when a world is made.
type Mirror = { position: any, cframe: any }
local mirrored: { [string]: Mirror } = {}

-- Ties one BasePart's Position to its CFrame. A part with no record takes its CFrame, written at once with no read of
-- Position first (Lune's failing read is the costly part of a new part). A recorded part whose Position alone changed
-- since the last mirror has its CFrame moved there, rotation kept (Roblox's Position setter); if its CFrame changed
-- too, the CFrame wins, as with no record: Position becomes CFrame.Position.
local function mirrorPosition(part: any)
	pcall(function()
		local cframe = part.CFrame
		local id: string = part:GetDebugId()
		local last = mirrored[id]
		if last == nil then
			local position = cframe.Position
			part.Position = position
			mirrored[id] = { position = position, cframe = cframe }
			return
		end
		local ok, stored = pcall(function(): any
			return part.Position
		end)
		if ok and stored ~= last.position and cframe == last.cframe then
			part.CFrame = cframe.Rotation + stored
			-- As stored, so the next mirror compares like with like (Lune's round trip moves a rotation by ~1e-5).
			cframe = part.CFrame
		end
		local position = cframe.Position
		if not ok or stored ~= position then
			part.Position = position
		end
		last.position = position
		last.cframe = cframe
	end)
end

-- What makes LocalTransparencyModifier readable here (see the header): a BasePart or Decal gets it written as 0, a
-- Sound gets IsPlaying false, so the first read finds a value instead of Lune's "missing default value". A BasePart
-- also gets Position = CFrame.Position (the mirror above).
-- Exported as Standin.readable for instances a tool makes itself with Lune's roblox.Instance.new.
local function readableDefaults(instance: any)
	if instance:IsA("BasePart") or instance:IsA("Decal") then
		pcall(function()
			instance.LocalTransparencyModifier = 0
		end)
		if instance:IsA("BasePart") then
			mirrorPosition(instance)
		end
	elseif instance:IsA("Sound") then
		pcall(function()
			instance.IsPlaying = false
		end)
	end
end

-- Gives `instance` (and every descendant) the readable defaults above. Returns `instance`.
function Standin.readable(instance: any): any
	readableDefaults(instance)
	for _, item in instance:GetDescendants() do
		readableDefaults(item)
	end
	return instance
end

-- A frame boundary for BasePart.Position (see the header): mirrors every BasePart in `root` (itself and its
-- descendants), by default the active world's DataModel. Does nothing with no root and no world.
function Standin.syncPositions(root: any?)
	local at = root
	if at == nil then
		local current = active
		if current == nil then
			return
		end
		at = current.dataModel
	end
	if at:IsA("BasePart") then
		mirrorPosition(at)
	end
	for _, item in at:GetDescendants() do
		if item:IsA("BasePart") then
			mirrorPosition(item)
		end
	end
end

-- A fresh DataModel from the place file. Replaces any earlier world.
function Standin.world(placeFile: string): World
	install()
	local dataModel = roblox.deserializePlace(fs.readFile(placeFile))
	table.clear(mirrored)
	local new: World
	new = {
		dataModel = dataModel,
		printed = {},
		errors = {},
		started = os.clock(),
		players = {},
		client = nil,
		heartbeat = newSignal(),
		offset = 0,
		playerAdded = newSignal(),
		playerRemoving = newSignal(),
		remotes = {},
		renderSteps = {},
		inputBegan = newSignal(),
		inputEnded = newSignal(),
		buttons = {},
		holdInvokes = false,
		invokesWaiting = 0,
		emitted = 0,
		soundsPlayed = {},
		coreGui = {},
		core = {},
		loadingRemoved = false,
		addPlayer = function(userId: number, name: string): any
			local player = roblox.Instance.new("Player")
			player.UserId = userId
			player.Name = name
			player.DisplayName = name
			local gui = roblox.Instance.new("PlayerGui")
			gui.Name = "PlayerGui"
			gui.Parent = player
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
		-- A frame boundary for Position on both sides: the handlers read it mirrored, and so does the caller after
		-- them (each handler has run up to its first yield by then).
		fireHeartbeat = function()
			Standin.syncPositions(dataModel)
			new.heartbeat:Fire(1 / 60)
			Standin.syncPositions(dataModel)
		end,
		skip = function(seconds: number)
			assert(seconds == math.floor(seconds) and seconds >= 0, "world.skip takes whole seconds")
			new.offset += seconds
		end,
		osTime = function(): number
			return os.time() + new.offset
		end,
		-- A tap on a GuiButton: fires its Activated signal, as Roblox does for a touch or a click on it.
		activate = function(button: any)
			for _, entry in new.buttons do
				if entry.button == button then
					entry.signal:Fire()
					return
				end
			end
		end,
		-- Runs every bound render-step function once, lowest priority first, as the engine does each frame.
		fireRenderStep = function()
			local bound: { { priority: number, fn: (number) -> () } } = {}
			for _, entry in new.renderSteps do
				table.insert(bound, entry)
			end
			table.sort(
				bound,
				function(
					a: { priority: number, fn: (number) -> () },
					b: { priority: number, fn: (number) -> () }
				): boolean
					return a.priority < b.priority
				end
			)
			for _, entry in bound do
				entry.fn(1 / 60)
			end
			-- After the bound functions, so the time a step measures (the TAPMS frame) does not include this pass. It
			-- does include the mirror of each part the redraw makes (the vm's Instance.new; see the header).
			Standin.syncPositions(dataModel)
		end,
	}
	local camera = dataModel:GetService("Workspace").CurrentCamera
	if camera ~= nil then
		camera.ViewportSize = roblox.Vector2.new(Standin.VIEWPORT[1], Standin.VIEWPORT[2])
	end
	for _, instance in dataModel:GetDescendants() do
		readableDefaults(instance)
	end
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
		BindToRenderStep = function(_self: any, name: string, priority: number, fn: (number) -> ())
			assert(type(name) == "string" and type(priority) == "number" and type(fn) == "function")
			w.renderSteps[name] = { priority = priority, fn = fn }
		end,
		UnbindFromRenderStep = function(_self: any, name: string)
			w.renderSteps[name] = nil
		end,
	}
	local userInput = { InputBegan = w.inputBegan, InputEnded = w.inputEnded, TouchEnabled = true }
	local tweens = {
		Create = function(_self: any, instance: any, info: any, goal: any): any
			assert(typeof(instance) == "Instance" and type(info) == "table" and type(goal) == "table")
			return {
				Play = function(_tween: any) end,
				Cancel = function(_tween: any) end,
			}
		end,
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
	local stubs: { [string]: any } = {
		RunService = runService,
		Players = players,
		CollectionService = collection,
		UserInputService = userInput,
		TweenService = tweens,
	}
	local game = setmetatable({}, {
		__index = function(_, key: string): any
			if key == "PlaceVersion" or key == "PlaceId" or key == "GameId" then
				return 0
			elseif key == "GetService" then
				return function(_self: any, name: string): any
					return stubs[name] or dataModel:GetService(name)
				end
			elseif key == "IsLoaded" then
				-- The place file is loaded before any script runs here.
				return function(_self: any): boolean
					return true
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
			-- The boot, PIVOT, ACT, TAPMS, ANSWERS, ROUND and SCENE lines use warn on purpose (Roblox logs keep only
			-- Warning and Error), so they are not failures. ANSWERS says visible=true here, since server and client share one
			-- DataModel in this stand-in; only a real client can say false. Pass 2 (D59, build/pass2/spec.md 3.9 and 4.3)
			-- adds the DATA, VISIT, FUNNEL, SETTINGS, BOOT-WAIT and CUE lines. FULL and [Telemetry] stay failures.
			if
				prefix ~= ""
				and not string.find(line, "[Glowyard] BOOT-OK", 1, true)
				and not string.find(line, "[Glowyard] PIVOT", 1, true)
				and not string.find(line, "[Glowyard] ACT", 1, true)
				and not string.find(line, "[Glowyard] TAPMS", 1, true)
				and not string.find(line, "[Glowyard] ANSWERS", 1, true)
				and not string.find(line, "[Glowyard] ROUND ", 1, true)
				and not string.find(line, "[Glowyard] SCENE ", 1, true)
				and not string.find(line, "[Glowyard] DATA ", 1, true)
				and not string.find(line, "[Glowyard] VISIT ", 1, true)
				and not string.find(line, "[Glowyard] FUNNEL ", 1, true)
				and not string.find(line, "[Glowyard] SETTINGS ", 1, true)
				and not string.find(line, "[Glowyard] BOOT-WAIT ", 1, true)
				and not string.find(line, "[Glowyard] CUE ", 1, true)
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
		-- os.time() moves with world.skip; everything else in os is Lune's.
		os = setmetatable({
			time = function(when: any?): number
				if when ~= nil then
					return os.time(when)
				end
				return os.time() + w.offset
			end,
		}, { __index = os }),
	}
	for name, value in roblox :: any do
		if string.match(name, "^%u") then
			base[name] = value
		end
	end
	-- Lune 0.10's CFrame.lookAt does not match Roblox: lookAt(origin, (0, 0, -5)) has LookVector (0, 0, 1). Roblox's
	-- reference: the result is at `at` and its LookVector points at `target`. Built here from fromMatrix, which
	-- Lune gets right, so the game code that calls CFrame.lookAt (the Yard View camera, the spawn pad) gets the
	-- frame Roblox would give it.
	base.CFrame = setmetatable({
		lookAt = function(at: any, target: any, up: any?): any
			local look = (target - at).Unit
			local right = look:Cross(up or Vector3.new(0, 1, 0)).Unit
			return roblox.CFrame.fromMatrix(at, right, right:Cross(look), -look)
		end,
	}, { __index = roblox.CFrame })
	-- Lune 0.10's ColorSequence.new(c0, c1) puts c0 at both keypoints (see the header and Standin.ColorSequence).
	base.ColorSequence = Standin.ColorSequence
	-- Instance.new as Roblox has it (an optional parent), with LocalTransparencyModifier and Position readable (see the
	-- header).
	base.Instance = setmetatable({
		new = function(className: string, parent: any?): any
			local instance = roblox.Instance.new(className)
			readableDefaults(instance)
			if parent ~= nil then
				instance.Parent = parent
			end
			return instance
		end,
	}, { __index = roblox.Instance })
	-- UserSettings():GetService("UserGameSettings").SavedQualityLevel.Value is 0 (automatic) here.
	base.UserSettings = function(): any
		return {
			GetService = function(_self: any, _name: string): any
				return { SavedQualityLevel = { Value = 0 } }
			end,
		}
	end
	if base.TweenInfo == nil then
		base.TweenInfo = {
			new = function(...: any): any
				return { args = table.pack(...) }
			end,
		}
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
