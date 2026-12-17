--!strict
-- DressController: the living dress on the local yard (build/polish/spec.md 2.4, 3.2 and 6, D57).
--
-- After every YardRenderer.drawn it destroys the old `Client/Dress` Model and builds YardDress.dress plus
-- YardDress.sunseed into a new one, with no yield between the two, at the origin the drawing uses. Then, from the
-- same session and the tier (LocalPlayer attribute GlowyardTier, default "medium", read into Quality.PARAMS):
--   * sleeves: a Roblox Beam `Sleeve_n` over every beam bar n <= params.sleeves, between two Attachments under
--     `DressRoot` (an invisible anchored part at the plot origin, in `Client/Fx`, so the Dress part counts are exact):
--     4 x the bar's thickness wide, facing the camera, a solid band (no texture: D44); at a turn the two bands meet
--     so that the corner is covered once (YardDress.sleeveEnds);
--   * motes: a `Motes` ParticleEmitter on the Core of the first params.motes lit crystals (tier, then key);
--   * breathing, through Kit.loop (TweenService, no Lua per frame): each lit crystal's Core light and outer halo,
--     the corona; and each mirror's glint sweeps along its glass (one way, then a pause; the first sweep at once).
--     FxController's ignition pulse takes a Core light's Brightness over, and relight() then breathes it again with
--     a loop the Dress owns, so every rebuild stops it with the rest (a tier change rebuilds without a drawing);
--   * the bead: a `Bead` ball in `Client/Fx` that runs the beam from the Sunseed every 2 s (medium and high).
-- The server's Base is skinned locally: its 4 gold SunseedCage parts get LocalTransparencyModifier 1 (the brass cage
-- of the dress stands in for them) and its 4 Trim parts take `arena` in round mode and `trim` at home. These are the
-- only properties a client sets on a server part (spec 1.2). The Base is rebuilt on round entry and exit, so the skin
-- is applied again on modeChanged, on drawn and by a 1 Hz poll (FindFirstChild; no ChildAdded).
-- One Heartbeat connection drives the bead (throttled to params.animHz) and the 1 Hz poll, which also re-reads the
-- tier attribute and rebuilds when it changed.
--
-- Nothing is ever parented into Client.Pieces or Client.Beam (dryrun_chunk2 counts their parts). Parts are made only
-- by BlueprintBuilder; the Attachments, Beams and ParticleEmitters hang on parts it made. Every handler is guarded:
-- a failure is swallowed, never thrown into a Signal. Requiring this module touches no player, camera or PlayerGui.
--
-- API: init, start (idempotent; builds at once when YardRenderer.lastDraw exists), dress(), sleeve(n), refresh(),
-- relight(light, key).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Blueprint = require(ReplicatedStorage.Shared.Logic.Blueprint)
local BlueprintBuilder = require(ReplicatedStorage.Shared.World.BlueprintBuilder)
local BeamSim = require(ReplicatedStorage.Shared.Logic.BeamSim)
local Game = require(ReplicatedStorage.Shared.Logic.Game)
local Palette = require(ReplicatedStorage.Shared.Config.Palette)
local Quality = require(ReplicatedStorage.Shared.Logic.Quality)
local YardBlueprint = require(ReplicatedStorage.Shared.World.YardBlueprint)
local YardDress = require(ReplicatedStorage.Shared.World.YardDress)

local Kit = require(script.Parent.Parent.UI.Kit)
local Theme = require(script.Parent.Parent.UI.Theme)
local RoundController = require(script.Parent.RoundController)
local SessionController = require(script.Parent.SessionController)
local YardRenderer = require(script.Parent.YardRenderer)

local CLIENT_FOLDER = "Client"
local DRESS_NAME = "Dress"
local FX_FOLDER = "Fx"
local ROOT_NAME = "DressRoot"
local TIER_ATTRIBUTE = "GlowyardTier"
local DEFAULT_TIER: Quality.Tier = "medium"

-- Sleeves (spec 2.4).
local SLEEVE_WIDTH = 4
local SLEEVE_TRANSPARENCY = 0.72
-- Motes (spec 2.4).
local MOTE_RATE = 1
local MOTE_SPEED = { 1.5, 2.5 }
local MOTE_LIFETIME = { 1.6, 2.2 }
local MOTE_SIZE = 0.25
-- Breathing (spec 2.4 and 2.6).
local CRYSTAL_BREATH = 2.4
local CORE_REST, CORE_PEAK = 1.0, 1.5
local HALO_REST, HALO_PEAK = 0.5, 0.8
local BREATH_STEP = 0.17
local CORONA_BREATH = 1.8
local CORONA_REST, CORONA_PEAK = 0.65, 0.85
local GLINT_SWEEP = 1.2
local GLINT_PAUSE = 2.3
local GLINT_TRAVEL = 2.4
-- The bead (spec 2.4 and 2.6).
local BEAD_DIAMETER = 0.9
local BEAD_SPEED = 40
local BEAD_EVERY = 2.0
local BEAD_MAX = 2
-- How early (seconds) a Heartbeat may come and still take the next step: frame-time jitter, not a rate.
local STEP_SLACK = 0.002
-- The Base skin poll.
local POLL_SECONDS = 1

type Leg = { a: Blueprint.Vec3, b: Blueprint.Vec3, length: number, from: number }
type Bead = { part: BasePart, born: number }

local DressController = {}

local started = false
local dressModel: Model? = nil
local dressRoot: BasePart? = nil
local dressedPlot: Model? = nil
local origin = CFrame.new()
local currentTier: Quality.Tier = DEFAULT_TIER
local params: Quality.Params = Quality.PARAMS[DEFAULT_TIER]
local sleeves: { [number]: Beam } = {}
local loops: { Kit.LoopHandle } = {}
local route: { Leg } = {}
local routeLength = 0
local beads: { Bead } = {}
local lastSpawn = -math.huge
local lastStep = -math.huge
local lastPoll = -math.huge

-- Runs `fn` and swallows any failure: a Signal handler must never throw (spec 1.2).
local function guarded(fn: (...any) -> (), ...: any)
	pcall(fn, ...)
end

local function readTier(): Quality.Tier
	local ok, value = pcall(function(): any
		local player = Players.LocalPlayer
		return if player ~= nil then player:GetAttribute(TIER_ATTRIBUTE) else nil
	end)
	if ok and (value == "low" or value == "medium" or value == "high") then
		return value
	end
	return DEFAULT_TIER
end

local function childFolder(parent: Instance, name: string): Folder
	local existing = parent:FindFirstChild(name)
	if existing ~= nil and existing:IsA("Folder") then
		return existing
	end
	local folder = Instance.new("Folder")
	folder.Name = name
	folder.Parent = parent
	return folder
end

local function fxFolder(plot: Model): Folder
	return childFolder(childFolder(plot, CLIENT_FOLDER), FX_FOLDER)
end

local function setProperty(instance: Instance, property: string, value: any)
	pcall(function()
		(instance :: any)[property] = value
	end)
end

-- The Base skin -------------------------------------------------------------------------------------------------------

-- Hides the server's gold cage and colours the Trim for the mode, on whatever Base the plot has now.
local function applySkin(plot: Model?)
	if plot == nil then
		return
	end
	local base = plot:FindFirstChild("Base")
	if base == nil then
		return
	end
	local trim = Theme.rgb(if RoundController.mode() == "round" then Palette.arena else Palette.trim)
	for _, item in base:GetChildren() do
		if not item:IsA("BasePart") then
			continue
		end
		if item.Name == "SunseedCage" then
			setProperty(item, "LocalTransparencyModifier", 1)
		elseif item.Name == "Trim" then
			setProperty(item, "Color", trim)
		end
	end
end

-- Teardown ------------------------------------------------------------------------------------------------------------

local function clearBeads()
	for _, bead in beads do
		pcall(function()
			bead.part:Destroy()
		end)
	end
	table.clear(beads)
end

local function teardown()
	for _, handle in loops do
		pcall(function()
			handle:stop()
		end)
	end
	table.clear(loops)
	clearBeads()
	table.clear(sleeves)
	table.clear(route)
	routeLength = 0
	local root = dressRoot
	dressRoot = nil
	if root ~= nil then
		pcall(function()
			root:Destroy()
		end)
	end
	local model = dressModel
	dressModel = nil
	if model ~= nil then
		pcall(function()
			model:Destroy()
		end)
	end
end

-- Pieces of the build -------------------------------------------------------------------------------------------------

-- Lit crystal keys by tier descending, then key ascending (the order YardDress gives lights in).
local function litOrder(session: Game.Session): { number }
	local keys: { number } = {}
	for key in session.result.pay do
		local piece = session.pieces[key]
		if piece ~= nil and piece.kind == "crystal" then
			table.insert(keys, key)
		end
	end
	table.sort(keys, function(a: number, b: number): boolean
		local ta, tb = session.pieces[a].tier or 1, session.pieces[b].tier or 1
		if ta ~= tb then
			return ta > tb
		end
		return a < b
	end)
	return keys
end

-- The thickness of every bar of the drawing, by segment index, from the same blueprint YardRenderer drew.
local function barThickness(session: Game.Session): { [number]: number }
	local thickness: { [number]: number } = {}
	for _, spec in YardBlueprint.beam(session.result).parts do
		local index = tonumber(string.match(spec.name or "", "^Beam_(%d+)$"))
		if index ~= nil then
			thickness[index] = math.min(spec.size[1], spec.size[2], spec.size[3])
		end
	end
	return thickness
end

local function barHidden(plot: Model, index: number): boolean
	local ok, hidden = pcall(function(): boolean
		local bar = (plot:FindFirstChild(CLIENT_FOLDER) :: any):FindFirstChild("Beam"):FindFirstChild(`Beam_{index}`)
		return bar ~= nil and bar.LocalTransparencyModifier >= 1
	end)
	return ok and hidden == true
end

local function buildSleeves(plot: Model, root: BasePart, session: Game.Session, path: YardDress.Path)
	if params.sleeves <= 0 then
		return
	end
	local thickness = barThickness(session)
	local widths: { [number]: number } = {}
	for _, entry in path do
		if entry.index <= params.sleeves then
			widths[entry.index] = SLEEVE_WIDTH * (thickness[entry.index] or 0.45)
		end
	end
	-- At a turn the two bands meet so that the corner is covered once (YardDress.sleeveEnds).
	local ends = YardDress.sleeveEnds(path, widths)
	for _, entry in path do
		local index = entry.index
		local width = widths[index]
		if width == nil then
			continue
		end
		local color = Theme.rgb(if entry.power > 1 then Palette.beamFocused else Palette.beam)
		local span = ends[index] or { a = entry.a, b = entry.b }
		local ok, sleeve = pcall(function(): Beam
			local a0 = Instance.new("Attachment")
			a0.Position = Vector3.new(span.a[1], span.a[2], span.a[3])
			a0.Parent = root
			local a1 = Instance.new("Attachment")
			a1.Position = Vector3.new(span.b[1], span.b[2], span.b[3])
			a1.Parent = root
			local beam = Instance.new("Beam")
			beam.Name = `Sleeve_{index}`
			beam.Attachment0 = a0
			beam.Attachment1 = a1
			beam.Width0 = width
			beam.Width1 = width
			beam.FaceCamera = true
			beam.LightEmission = 1
			beam.LightInfluence = 0
			beam.Transparency = NumberSequence.new(SLEEVE_TRANSPARENCY)
			beam.Color = ColorSequence.new(color)
			beam.Segments = 1
			beam.Texture = ""
			-- A bar FxController holds back for the regrow keeps its sleeve dark until the head reaches it.
			beam.Enabled = not barHidden(plot, index)
			beam.Parent = root
			return beam
		end)
		if ok then
			sleeves[index] = sleeve
		end
	end
end

local function buildMotes(model: Model, session: Game.Session, lit: { number })
	for rank, key in lit do
		if rank > params.motes then
			break
		end
		local x, y = BeamSim.xy(key)
		local core = model:FindFirstChild(`Core_{x}_{y}`)
		if core == nil then
			continue
		end
		local tier = Theme.rgb(Palette.tier(session.pieces[key].tier or 1))
		pcall(function()
			local motes = Instance.new("ParticleEmitter")
			motes.Name = "Motes"
			motes.Rate = MOTE_RATE
			motes.EmissionDirection = Enum.NormalId.Top
			motes.Speed = NumberRange.new(MOTE_SPEED[1], MOTE_SPEED[2])
			motes.Lifetime = NumberRange.new(MOTE_LIFETIME[1], MOTE_LIFETIME[2])
			motes.Size = NumberSequence.new({
				NumberSequenceKeypoint.new(0, MOTE_SIZE),
				NumberSequenceKeypoint.new(1, 0),
			})
			motes.Color = ColorSequence.new(tier, Theme.rgb(Palette.beamFocused))
			motes.LightEmission = 1
			motes.Parent = core
		end)
	end
end

-- A one-way loop: `part` sweeps from `from` to `to` in GLINT_SWEEP, waits GLINT_PAUSE, and starts again. The first
-- sweep starts at once (a dress rebuild, so a flip too, restarts the glint at once: spec 2.5); TweenInfo's DelayTime
-- also delays a tween's first play, so the repeating tween takes over only after that first sweep, by a task.delay
-- that a stop() in between cancels. stop() cancels whichever tween runs and puts the part back at `rest`.
local function sweep(part: BasePart, from: CFrame, to: CFrame, rest: CFrame): Kit.LoopHandle
	local tween: Tween? = nil
	local stopped = false
	local function play(info: TweenInfo)
		pcall(function()
			part.CFrame = from
			local created = TweenService:Create(part, info, { CFrame = to })
			created:Play()
			tween = created
		end)
	end
	local function cancel()
		local running = tween
		tween = nil
		if running ~= nil then
			pcall(function()
				running:Cancel()
			end)
		end
	end
	play(TweenInfo.new(GLINT_SWEEP, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut))
	task.delay(GLINT_SWEEP + Theme.motion.restGuard, function()
		if stopped then
			return
		end
		cancel()
		play(TweenInfo.new(GLINT_SWEEP, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, false, GLINT_PAUSE))
	end)
	local handle = {}
	function handle.stop(_self: Kit.LoopHandle)
		if stopped then
			return
		end
		stopped = true
		cancel()
		setProperty(part, "CFrame", rest)
	end
	return handle :: Kit.LoopHandle
end

-- The breathing of lit crystal `key`'s Core light, out of step with its neighbours by its key.
local function breatheCore(light: Instance, key: number): Kit.LoopHandle
	return Kit.loop(
		light,
		CRYSTAL_BREATH,
		{ Brightness = CORE_PEAK },
		{ Brightness = CORE_REST },
		(key % 7) * BREATH_STEP
	)
end

local function startLoops(model: Model, lit: { number })
	for _, key in lit do
		local x, y = BeamSim.xy(key)
		local delayTime = (key % 7) * BREATH_STEP
		local core = model:FindFirstChild(`Core_{x}_{y}`)
		local light = if core ~= nil then core:FindFirstChildOfClass("PointLight") else nil
		if light ~= nil then
			table.insert(loops, breatheCore(light, key))
		end
		local halo = model:FindFirstChild(`HaloOuter_{x}_{y}`)
		if halo ~= nil then
			table.insert(
				loops,
				Kit.loop(halo, CRYSTAL_BREATH, { Transparency = HALO_PEAK }, { Transparency = HALO_REST }, delayTime)
			)
		end
	end
	local corona = model:FindFirstChild("Corona")
	if corona ~= nil then
		table.insert(
			loops,
			Kit.loop(corona, CORONA_BREATH, { Transparency = CORONA_PEAK }, { Transparency = CORONA_REST })
		)
	end
	for _, item in model:GetChildren() do
		if item:IsA("BasePart") and string.match(item.Name, "^MirrorGlint_") then
			-- Along the glass's own axis (local X of the glint, which turns with the glass).
			local rest = item.CFrame
			local from = rest * CFrame.new(-GLINT_TRAVEL, 0, 0)
			local to = rest * CFrame.new(GLINT_TRAVEL, 0, 0)
			table.insert(loops, sweep(item, from, to, rest))
		end
	end
end

-- The bead's route: the bars from the Sunseed while each starts where the last one ended (or, after a tunnel, is the
-- next segment and starts no other bar's branch). A prism's side branch is not part of it.
local function buildRoute(path: YardDress.Path)
	table.clear(route)
	routeLength = 0
	local ends: { [string]: boolean } = {}
	local previous: { a: Blueprint.Vec3, b: Blueprint.Vec3, power: number, index: number }? = nil
	for _, entry in path do
		local last = previous
		if last ~= nil then
			local joined = entry.a[1] == last.b[1] and entry.a[3] == last.b[3]
			local tunnel = entry.index == last.index + 1 and not ends[`{entry.a[1]},{entry.a[3]}`]
			if not joined and not tunnel then
				break
			end
		end
		local length = math.abs(entry.b[1] - entry.a[1]) + math.abs(entry.b[3] - entry.a[3])
		table.insert(route, { a = entry.a, b = entry.b, length = length, from = routeLength })
		routeLength += length
		ends[`{entry.b[1]},{entry.b[3]}`] = true
		previous = entry
	end
end

local function beadAt(distance: number): CFrame?
	for _, leg in route do
		if distance <= leg.from + leg.length then
			local t = if leg.length > 0 then (distance - leg.from) / leg.length else 0
			return origin
				* CFrame.new(
					leg.a[1] + (leg.b[1] - leg.a[1]) * t,
					leg.a[2] + (leg.b[2] - leg.a[2]) * t,
					leg.a[3] + (leg.b[3] - leg.a[3]) * t
				)
		end
	end
	return nil
end

local function spawnBead(plot: Model, now: number)
	local spec: Blueprint.PartSpec = {
		shape = "Ball",
		size = { BEAD_DIAMETER, BEAD_DIAMETER, BEAD_DIAMETER },
		pos = { 0, 0, 0 },
		color = Palette.beamFocused,
		material = "Neon",
		collide = false,
		shadow = false,
		name = "Bead",
	}
	local part = BlueprintBuilder.createPart(spec, beadAt(0) or origin)
	part.Parent = fxFolder(plot)
	local bead: Bead = { part = part, born = now }
	table.insert(beads, bead)
end

local function stepBeads(now: number)
	local plot = dressedPlot
	if plot == nil or plot.Parent == nil or not params.bead or routeLength <= 0 then
		clearBeads()
		return
	end
	for index = #beads, 1, -1 do
		local bead = beads[index]
		local where = beadAt((now - bead.born) * BEAD_SPEED)
		if where == nil or bead.part.Parent == nil then
			pcall(function()
				bead.part:Destroy()
			end)
			table.remove(beads, index)
		else
			setProperty(bead.part, "CFrame", where)
		end
	end
	if #beads < BEAD_MAX and now - lastSpawn >= BEAD_EVERY then
		lastSpawn = now
		spawnBead(plot, now)
	end
end

-- The build -----------------------------------------------------------------------------------------------------------

local function build(plot: Model)
	local session = SessionController.session()
	currentTier = readTier()
	params = Quality.PARAMS[currentTier]
	local client = childFolder(plot, CLIENT_FOLDER)
	local fx = childFolder(client, FX_FOLDER)

	-- No yield from here to the parenting of the new Dress.
	teardown()
	local staleDress = client:FindFirstChild(DRESS_NAME)
	if staleDress ~= nil then
		staleDress:Destroy()
	end
	local staleRoot = fx:FindFirstChild(ROOT_NAME)
	if staleRoot ~= nil then
		staleRoot:Destroy()
	end
	dressedPlot = plot
	if session == nil then
		applySkin(plot)
		return
	end
	origin = YardRenderer.origin(plot)
	local size, terrain = session.data.yardSize, session.terrain
	local blueprint = YardDress.dress(size, terrain, session.pieces, session.result, params)
	blueprint:merge(YardDress.sunseed(size, terrain))
	local model = BlueprintBuilder.build(blueprint, origin, client, { name = DRESS_NAME })
	dressModel = model

	local root = BlueprintBuilder.createPart({
		shape = "Block",
		size = { 0.2, 0.2, 0.2 },
		pos = { 0, 0, 0 },
		color = Palette.beam,
		transparency = 1,
		collide = false,
		shadow = false,
		name = ROOT_NAME,
	}, origin)
	root.Parent = fx
	dressRoot = root

	local path = YardDress.beamPath(session.result)
	local lit = litOrder(session)
	buildSleeves(plot, root, session, path)
	buildMotes(model, session, lit)
	startLoops(model, lit)
	buildRoute(path)
	lastSpawn = -math.huge
	applySkin(plot)
end

local function rebuild()
	local last = YardRenderer.lastDraw()
	local plot = if last ~= nil then last.plot else dressedPlot
	if plot ~= nil then
		build(plot)
	end
end

local function poll()
	if readTier() ~= currentTier then
		rebuild()
		return
	end
	applySkin(dressedPlot or SessionController.plot())
end

local function onHeartbeat()
	local now = os.clock()
	if now - lastPoll >= POLL_SECONDS then
		lastPoll = now
		guarded(poll)
	end
	-- At params.animHz on average: the step keeps its phase (lastStep moves on by one period, not to `now`), and a
	-- frame a hair early still counts, so a period of whole frames is not missed for frame-time jitter. After a stall
	-- of two periods or more it starts again from now instead of catching up.
	local period = 1 / math.max(params.animHz, 1)
	local gap = now - lastStep
	if gap < period - STEP_SLACK then
		return
	end
	lastStep = if gap < 2 * period then lastStep + period else now
	guarded(stepBeads, now)
end

-- Nothing to wire before start; present so Main drives every controller through the same init/start sequence.
function DressController.init() end

-- Dresses every drawing from now on, and the current one at once if there is one.
function DressController.start()
	if started then
		return
	end
	started = true
	YardRenderer.drawn:connect(function(plot: Model)
		guarded(build, plot)
	end)
	RoundController.modeChanged:connect(function()
		guarded(applySkin, dressedPlot or SessionController.plot())
	end)
	pcall(function()
		RunService.Heartbeat:Connect(onHeartbeat)
	end)
	if YardRenderer.lastDraw() ~= nil then
		guarded(rebuild)
	end
end

-- The current Client/Dress Model, nil before the first build or once it is gone.
function DressController.dress(): Model?
	local model = dressModel
	if model ~= nil and model.Parent ~= nil then
		return model
	end
	return nil
end

-- The Beam Sleeve_n over bar n of the current drawing, nil when it has none (n > params.sleeves, or low tier).
function DressController.sleeve(n: number): Beam?
	local sleeve = sleeves[n]
	if sleeve ~= nil and sleeve.Parent ~= nil then
		return sleeve
	end
	return nil
end

-- Rebuilds the dress now, for the current drawing and the tier the attribute names now.
function DressController.refresh()
	guarded(rebuild)
end

-- Breathes `light`, the Core PointLight of lit crystal `key`, again after FxController's ignition pulse (a tween of
-- the Brightness cancelled the Dress's own loop on it). The new loop joins the Dress's loops, so the next build
-- stops it with the rest: a drawing, refresh() and the poll's tier rebuild alike. A light that is not in the current
-- Dress (it was rebuilt during the pulse) is left alone.
function DressController.relight(light: PointLight, key: number)
	guarded(function()
		local model = dressModel
		if model == nil or model.Parent == nil or not light:IsDescendantOf(model) then
			return
		end
		table.insert(loops, breatheCore(light, key))
	end)
end

return DressController
