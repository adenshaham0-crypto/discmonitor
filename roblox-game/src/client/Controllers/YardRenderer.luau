--!strict
-- YardRenderer: draws the local player's pieces and beam on their own device.
--
-- Yard Toy Contract 4.2 and chunk 1. The server builds each plot's Base. This module builds the plot's
-- `Client` folder, which only this client has: Instances a client creates are not sent to the server or to
-- other players. It holds `Pieces` and `Beam`, drawn from SessionController's mirror session with the same
-- pure functions the server used for Stage 0 (YardBlueprint through BlueprintBuilder). Other players' plots
-- show their Base only (the Toy leaves them out).
--
-- A redraw happens only when the plot, the yard size, the yard seed or the layout text changed; Glow ticking
-- alone never rebuilds a part.
--
-- A redraw rebuilds every part of Pieces and Beam. That is about ten parts on the starter yard (chunk 2 dry run:
-- 7 piece parts and 3 beam parts after the first mirror), so it is not worth redrawing only what changed; the
-- chunk 3 TAPMS line measures the real cost on a phone. Every redraw runs without a yield, in the same
-- resumption as the tap that caused it (BuildController), so it shows in the next frame.
--
-- Built in chunk 1: init, start, tileToWorld, drawn, lastDraw. Chunk 2 adds flash and origin (BuildController
-- places the camera and reads taps against the same origin the drawing uses). Chunk 3 adds press (the tile under
-- a finger lights while it is down) and select (a plate under the selected piece). Chunk 5 adds the star.
--
-- Polish pass 1 (D57, build/polish/spec.md 3.4) adds setCue and cue: the first-minute hint (U6, no words) drawn as
-- the Model `Ghost` in the plot's Client folder, beside Pieces and Beam and never inside them. A ghost mirror is a
-- ForceField pedestal and glass where the mirror would stand, over a Neon ring that breathes (Kit.loop). A cue on a
-- tile with no `kind` (Onboarding's flipPiece and holdPiece, on a mirror the player placed) is the breathing ring
-- alone, around that mirror; HoldRing's hold hint for holdPiece is OnboardingController's, on the screen. Every
-- ghost part is collide = false, so CanQuery is false too. OnboardingController decides the cue; this module only
-- draws it, and draws it again on a new plot.
--
-- Pass 2 scaffold (D59, build/pass2/spec.md 4.2 and 6.2 item 12) adds hintGhost(hint), a no-op stub until P3 draws
-- the guided round's hint there (3.3.5); OnboardingController (P4) calls it.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Blueprint = require(ReplicatedStorage.Shared.Logic.Blueprint)
local BlueprintBuilder = require(ReplicatedStorage.Shared.World.BlueprintBuilder)
local Game = require(ReplicatedStorage.Shared.Logic.Game)
local Onboarding = require(ReplicatedStorage.Shared.Logic.Onboarding)
local Palette = require(ReplicatedStorage.Shared.Config.Palette)
local PlotGrid = require(ReplicatedStorage.Shared.World.PlotGrid)
local Round = require(ReplicatedStorage.Shared.Logic.Round)
local Signal = require(ReplicatedStorage.Shared.Util.Signal)
local YardBlueprint = require(ReplicatedStorage.Shared.World.YardBlueprint)

local SessionController = require(script.Parent.SessionController)
local Kit = require(script.Parent.Parent.UI.Kit)

export type Draw = { plot: Model, pieces: number, beam: number }

local CLIENT_FOLDER = "Client"
-- How far GetPivot() may sit from the expected origin and still count as the same (contract 2.6).
local PIVOT_TOLERANCE = 0.01
-- A flash is a thin neon plate on the tile that fades out over this many seconds.
local FLASH_SECONDS = 0.35
local FLASH_TRANSPARENCY = 0.3
-- The plate under a finger that is down, and how fast it fades once the finger lifts.
local PRESS_NAME = "Press"
local PRESS_TRANSPARENCY = 0.55
local PRESS_FADE_SECONDS = 0.15
-- The plate under the selected piece.
local SELECTED_NAME = "Selected"
local SELECTED_TRANSPARENCY = 0.35
-- The onboarding ghost (spec 3.4): its Model, and its ring's breathing between these transparencies over this many
-- seconds each way (spec 2.6, "Breathing").
local GHOST_NAME = "Ghost"
local GHOST_RING_REST = 0.35
local GHOST_RING_FAINT = 0.8
local GHOST_RING_SECONDS = 1.1

local YardRenderer = {}

-- fire(plot, pieceParts, beamParts) after every redraw. The client boot line is printed from the first one.
YardRenderer.drawn = Signal.new() :: Signal.Signal<Model, number, number>

local drawnPlot: Model? = nil
local drawnKey: string? = nil
local drawnFolder: Folder? = nil
local last: Draw? = nil
local pivotChecked: { [Model]: true } = setmetatable({}, { __mode = "k" }) :: any
local started = false

local function countParts(root: Instance): number
	local total = 0
	for _, item in root:GetDescendants() do
		if item:IsA("BasePart") then
			total += 1
		end
	end
	return total
end

-- Prints once per plot what GetPivot() shows on this client next to the origin used, which settles the
-- unconfirmed replication of WorldPivot (contract 2.6). The drawing never depends on the answer.
local function checkPivot(plot: Model, expected: Vector3)
	if pivotChecked[plot] then
		return
	end
	pivotChecked[plot] = true
	local seen = plot:GetPivot().Position
	local function xyz(v: Vector3): string
		-- "+ 0" turns a negative zero into "0".
		return string.format("%g,%g,%g", v.X + 0, v.Y + 0, v.Z + 0)
	end
	local match = (seen - expected).Magnitude <= PIVOT_TOLERANCE
	-- warn, not print: Roblox keeps only Warning and Error lines in the client and server logs that
	-- tools/cloud/session.sh reads (Observability guide, "Read client logs"; seen on version 7, where print lines were absent).
	warn(`[Glowyard] PIVOT plot={plot.Name} client={xyz(seen)} expected={xyz(expected)} match={match}`)
end

-- The plot's origin: worked out from its `Index` attribute, as ToyWorld.origin places it on the server. Only a
-- plot without a valid Index falls back to GetPivot, whose replication is unconfirmed.
local function originOf(plot: Model): CFrame
	local index = plot:GetAttribute("Index")
	if PlotGrid.isIndex(index) then
		local x, y, z = PlotGrid.origin(index :: number)
		local origin = CFrame.new(x, y, z)
		checkPivot(plot, origin.Position)
		return origin
	end
	return plot:GetPivot()
end

local function drawKey(session: Game.Session): string
	local data = session.data
	return `{data.yardSize}|{data.yardSeed}|{data.layout}`
end

local function clearDrawn()
	local folder = drawnFolder
	if folder then
		folder:Destroy()
	end
	drawnPlot, drawnKey, drawnFolder, last = nil, nil, nil, nil
end

local function folderFor(plot: Model): Folder
	local existing = plot:FindFirstChild(CLIENT_FOLDER)
	if existing and existing:IsA("Folder") then
		return existing
	end
	local folder = Instance.new("Folder")
	folder.Name = CLIENT_FOLDER
	folder.Parent = plot
	return folder
end

-- The onboarding ghost --------------------------------------------------------------------------------------------

-- The cue setCue was last given (a copy), the Model drawn for it, and its ring's breathing loop.
local currentCue: Onboarding.Cue? = nil
local ghostModel: Model? = nil
local ghostLoop: Kit.LoopHandle? = nil

local function cueKey(cue: Onboarding.Cue?): string
	if cue == nil then
		return ""
	end
	return `{cue.id}|{tostring(cue.x)}|{tostring(cue.y)}|{tostring(cue.o)}|{tostring(cue.kind)}|{cue.where}`
end

local function removeGhost()
	local loop = ghostLoop
	ghostLoop = nil
	if loop ~= nil then
		loop:stop()
	end
	local model = ghostModel
	ghostModel = nil
	if model ~= nil then
		model:Destroy()
	end
end

-- The ghost of `cue` as a Blueprint in plot space: for a mirror, a pedestal and a pane where the mirror would stand
-- ("\" for o = 1, "/" otherwise, as YardBlueprint draws a mirror), over a ring on the tile. Any other cue on a tile
-- (flipPiece, holdPiece: no kind) gets the ring alone.
local function ghostBlueprint(cue: Onboarding.Cue, x: number, y: number): Blueprint.Blueprint
	local bp = Blueprint.new()
	local wx, wz = YardBlueprint.tileCenter(x, y)
	if cue.kind == "mirror" then
		local yaw = if cue.o == 1 then -45 else 45
		bp:cylinder(2.2, 0.5, { wx, 0.45, wz }, Palette.ghost, {
			material = "ForceField",
			name = "GhostPedestal",
			collide = false,
			shadow = false,
		})
		bp:block({ 5.4, 3.2, 0.3 }, { wx, 2.3, wz }, Palette.ghost, {
			material = "ForceField",
			rot = { 0, yaw, 0 },
			name = "GhostGlass",
			collide = false,
			shadow = false,
		})
	end
	bp:cylinder(5.2, 0.06, { wx, 0.24, wz }, Palette.ghost, {
		material = "Neon",
		transparency = GHOST_RING_REST,
		name = "GhostRing",
		collide = false,
		shadow = false,
	})
	return bp
end

-- Draws the current cue on the local player's plot, replacing any ghost already drawn. Nothing for no cue, a cue that
-- is not on a tile, or no plot.
local function drawGhost()
	removeGhost()
	local cue = currentCue
	local plot = SessionController.plot()
	if cue == nil or plot == nil or cue.where ~= "tile" then
		return
	end
	local x, y = cue.x, cue.y
	if x == nil or y == nil then
		return
	end
	local model =
		BlueprintBuilder.build(ghostBlueprint(cue, x, y), originOf(plot), folderFor(plot), { name = GHOST_NAME })
	ghostModel = model
	local ring = model:FindFirstChild("GhostRing")
	if ring ~= nil then
		ghostLoop = Kit.loop(
			ring,
			GHOST_RING_SECONDS,
			{ Transparency = GHOST_RING_FAINT },
			{ Transparency = GHOST_RING_REST }
		)
	end
end

local function redraw()
	local plot = SessionController.plot()
	local session = SessionController.session()
	if plot ~= drawnPlot then
		clearDrawn()
	end
	if plot == nil or session == nil then
		return
	end

	local key = drawKey(session)
	local folder = drawnFolder
	if key == drawnKey and folder ~= nil and folder.Parent == plot then
		return
	end

	folder = folderFor(plot)
	for _, name in { "Pieces", "Beam" } do
		local old = folder:FindFirstChild(name)
		if old then
			old:Destroy()
		end
	end

	-- No yield from here to the end, so the old and the new drawing are never on screen together.
	local origin = originOf(plot)
	local size, terrain = session.data.yardSize, session.terrain
	local pieces = BlueprintBuilder.build(
		YardBlueprint.pieces(size, terrain, session.pieces, session.result),
		origin,
		folder,
		{ name = "Pieces" }
	)
	local beam = BlueprintBuilder.build(YardBlueprint.beam(session.result), origin, folder, { name = "Beam" })

	drawnPlot, drawnKey, drawnFolder = plot, key, folder
	local draw: Draw = { plot = plot, pieces = countParts(pieces), beam = countParts(beam) }
	last = draw
	-- A new plot (or a lost Client folder) took the ghost with it: draw it again there.
	local ghost, cue = ghostModel, currentCue
	if cue ~= nil and cue.where == "tile" and (ghost == nil or ghost.Parent ~= folder) then
		drawGhost()
	end
	YardRenderer.drawn:fire(plot, draw.pieces, draw.beam)
end

-- A flat plate on tile (x, y), just above the tile tops (0.2), in the plot's Client folder. Not part of Pieces or
-- Beam, so a redraw leaves it alone and the part counts of the checks do not see it.
local function plate(
	plot: Model,
	x: number,
	y: number,
	name: string,
	color: { number },
	transparency: number,
	lift: number
): BasePart
	local wx, wz = YardBlueprint.tileCenter(x, y)
	local side = YardBlueprint.TILE - 0.4
	local spec: Blueprint.PartSpec = {
		shape = "Block",
		size = { side, 0.1, side },
		pos = { wx, lift, wz },
		color = color,
		material = "Neon",
		transparency = transparency,
		collide = false,
		shadow = false,
		name = name,
	}
	local part = BlueprintBuilder.createPart(spec, originOf(plot))
	part.Parent = folderFor(plot)
	return part
end

-- Nothing to wire; present so Main can drive every controller through the same init/start sequence.
function YardRenderer.init() end

-- Redraws whenever the mirror session or the local player's plot changes. SessionController must be started
-- too (in any order).
function YardRenderer.start()
	if started then
		return
	end
	started = true
	SessionController.changed:connect(redraw)
	SessionController.plotChanged:connect(redraw)
	redraw()
end

-- World position of the centre of tile (x, y) on the slab top of `plot` (plot-local Y = 0). Works for
-- fractional tile coordinates too.
function YardRenderer.tileToWorld(plot: Model, x: number, y: number): Vector3
	local wx, wz = YardBlueprint.tileCenter(x, y)
	return originOf(plot) * Vector3.new(wx, 0, wz)
end

-- The plot's origin as the drawing uses it: tile centres are YardBlueprint.tileCenter in this frame, on the
-- slab top (local Y = 0). Worked out from the plot's Index attribute, not GetPivot (contract 2.6, chunk 1 note).
function YardRenderer.origin(plot: Model): CFrame
	return originOf(plot)
end

-- Briefly lights tile (x, y) of the local player's plot: "good" green, "bad" red (rule U6: a refusal flashes the
-- tile; there is no text). The plate lives in the plot's Client folder and removes itself.
function YardRenderer.flash(x: number, y: number, kind: "good" | "bad")
	local plot = SessionController.plot()
	if plot == nil then
		return
	end
	local color = if kind == "good" then Palette.good else Palette.bad
	local part = plate(plot, x, y, `Flash_{x}_{y}`, color, FLASH_TRANSPARENCY, 0.26)
	TweenService:Create(part, TweenInfo.new(FLASH_SECONDS), { Transparency = 1 }):Play()
	task.delay(FLASH_SECONDS, function()
		part:Destroy()
	end)
end

local pressPart: BasePart? = nil

-- Lights tile (x, y) while a finger or the mouse button is down on it, so the yard answers the touch at once even
-- though the action itself waits for the release (contract 4.5: a press held 0.45 s is a hold). `nil` fades
-- the light out. One at a time.
function YardRenderer.press(x: number?, y: number?)
	local old = pressPart
	pressPart = nil
	if old ~= nil then
		local part = old
		TweenService:Create(part, TweenInfo.new(PRESS_FADE_SECONDS), { Transparency = 1 }):Play()
		task.delay(PRESS_FADE_SECONDS, function()
			part:Destroy()
		end)
	end
	local plot = SessionController.plot()
	if x == nil or y == nil or plot == nil then
		return
	end
	pressPart = plate(plot, x, y, PRESS_NAME, Palette.text, PRESS_TRANSPARENCY, 0.25)
end

local selectedPart: BasePart? = nil

-- Marks the selected piece's tile with a plate (BuildController calls this when the selection changes); `nil`
-- removes it.
function YardRenderer.select(x: number?, y: number?)
	local old = selectedPart
	selectedPart = nil
	if old ~= nil then
		old:Destroy()
	end
	local plot = SessionController.plot()
	if x == nil or y == nil or plot == nil then
		return
	end
	selectedPart = plate(plot, x, y, SELECTED_NAME, Palette.trim, SELECTED_TRANSPARENCY, 0.24)
end

-- Shows `cue` as the plot's Client/Ghost Model (OnboardingController calls this when the cue changes); nil removes
-- the ghost. A cue equal to the one shown, whose ghost is still in place (inside the plot's live Client folder),
-- changes nothing; any other cue destroys the ghost and builds it again. Never touches Pieces or Beam.
function YardRenderer.setCue(cue: Onboarding.Cue?)
	local ghost = ghostModel
	local plot = SessionController.plot()
	-- Once the Client folder is destroyed, the ghost has no parent and the plot no Client folder: both are nil, so the
	-- folder itself must exist for the ghost to count as in place.
	local folder = if plot ~= nil then plot:FindFirstChild(CLIENT_FOLDER) else nil
	if
		cueKey(cue) == cueKey(currentCue)
		and (cue == nil or (ghost ~= nil and folder ~= nil and ghost.Parent == folder))
	then
		return
	end
	currentCue = if cue ~= nil then table.clone(cue) else nil
	drawGhost()
end

-- The guided round's hint (one step, build/pass2/spec.md 3.4.3) as a ghost on the board; nil removes it. A no-op
-- stub from the pass 2 scaffold (6.2 item 12); P3 writes the body (3.3.5).
function YardRenderer.hintGhost(_hint: Round.Hint?) end

-- The cue setCue was last given (a copy), or nil.
function YardRenderer.cue(): Onboarding.Cue?
	local cue = currentCue
	return if cue ~= nil then table.clone(cue) else nil
end

-- The newest drawing and its part counts, nil before the first one (or after the plot was lost).
function YardRenderer.lastDraw(): Draw?
	return last
end

return YardRenderer
