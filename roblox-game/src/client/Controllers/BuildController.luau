--!strict
-- BuildController: Yard View, tap-to-tile, and what a tap or hold does on the local player's own yard.
--
-- Yard Toy Contract 4.5 and chunk 2 (D50). It turns input into intent and draws no UI and decides no rule:
--   Yard View   a fixed Scriptable camera over the player's plot, placed every frame from YardView.pose by a
--               function bound with RunService:BindToRenderStep. The function also sets CameraType back to
--               Scriptable if anything changed it: whether the default camera scripts do that when a character
--               respawns is unconfirmed (contract 4.5).
--   Tap to tile one handler for Touch and MouseButton1 (UserInputService InputBegan and InputEnded, ignored when
--               gameProcessedEvent is true). On release: camera:ScreenPointToRay at the input position, the ray
--               moved into plot space, then YardView.tileUnder. A press held HOLD_SECONDS or longer is a hold.
--   tapTile     what a tap means, first match wins (the star branch is chunk 5):
--                 a mirror or prism              flip
--                 a crystal or lens              select it
--                 nothing, free, a tool selected place from the bag if it holds that kind, otherwise buy and
--                                                place. A new mirror or prism takes Game.bestOrientation
--                 nothing else                   clear the selection; a rock or geode flashes
--   holdTile    selects any piece (a hold on an empty tile clears the selection). There is no Move button:
--               pick up, then place.
-- Every edit goes through SessionController.act, which applies the cheap ones to the mirror before the server
-- answers. A refusal flashes the tile red; a placement the server accepts flashes it green.
--
-- Chunk 3, the tools and the selected-piece bar (the HUD only draws them):
--   * the HUD tray calls setTool. After a placement the tool goes back to the mirror once the bag holds no more of
--     the kind just placed, so a crystal is bought one tap of Crystal at a time and a later tap on an empty tile
--     does not spend Glow on another by surprise (my choice; the contract does not say);
--   * upgradeSelection and pickUpSelection are the bar's Upgrade and Pick up. Picking a piece up selects its
--     kind as the tool, so the next tap on a free tile puts it back down;
--   * YardRenderer.select marks the selected tile.
--
-- Tap speed (chunk 3, after the owner's chunk 2 phone run: "taps aren't instant but they're not slow"). The
-- action still happens on release, because a press held HOLD_SECONDS is a hold and must not flip first. Two
-- things make it feel immediate:
--   * the tile under the finger lights on InputBegan (YardRenderer.press), before the release;
--   * on release nothing waits: the handler calls tapTile in the same resumption, and tapTile, Game.dispatch on
--     the mirror, `changed` and YardRenderer's redraw all run before the first yield (the Act call), so the new
--     yard is on screen in the next frame.
-- Each tap that redrew the yard before the server answered writes
--   [Glowyard] TAPMS tile=<x>,<y> ms=<n> release=<n> action=<type>
-- with warn (Roblox keeps only Warning and Error lines in the logs tools/cloud/session.sh reads). `ms` runs
-- from InputBegan to the end of the redraw, `release` from InputEnded to the end of the redraw, both from
-- os.clock() in milliseconds. So `ms - release` is how long the finger was down, and `release` is the code.
--
-- Plot space is the frame YardRenderer draws in (YardRenderer.origin): worked out from the plot's Index
-- attribute, not GetPivot, because whether WorldPivot replicates is unconfirmed (contract 2.6). The plots are
-- unrotated, so if the pivot does replicate the two are the same frame.
--
-- Nothing here touches the local player, the camera or input when the module is required (contract chunk 1
-- note): a Route A task requires every client module on the server.
--
-- Built in chunk 2: everything in 4.5 except the star branch. Chunk 3 adds the crystal tool's bar, chunk 4
-- the expanding view (pose already follows yardSize), chunk 5 the star and Ready.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local BeamSim = require(ReplicatedStorage.Shared.Logic.BeamSim)
local Game = require(ReplicatedStorage.Shared.Logic.Game)
local Guard = require(ReplicatedStorage.Shared.Util.Guard)
local Layout = require(ReplicatedStorage.Shared.Logic.Layout)
local Signal = require(ReplicatedStorage.Shared.Util.Signal)
local YardGen = require(ReplicatedStorage.Shared.Logic.YardGen)
local YardView = require(ReplicatedStorage.Shared.World.YardView)

local SessionController = require(script.Parent.SessionController)
local YardRenderer = require(script.Parent.YardRenderer)

-- A piece kind: "mirror" | "crystal" | "prism" | "lens" | "tunnel".
export type Tool = string

local RENDER_STEP_NAME = "GlowyardYardView"
-- A press held this long or longer is a hold (contract 4.5).
local HOLD_SECONDS = 0.45
-- A release of the other input type (Touch after MouseButton1, or the reverse) this soon after a handled one
-- is taken as the same press reported twice and ignored. Whether a phone reports a tap as both is unconfirmed;
-- this only guards against it.
local TWIN_SECONDS = 0.1
-- Used only if the viewport reports no height yet.
local FALLBACK_ASPECT = 16 / 9

local TOOLS: { [string]: boolean } = { mirror = true, crystal = true, prism = true, lens = true, tunnel = true }

local BuildController = {}

-- fire(kind: Tool?) when the selected tool changes.
BuildController.toolChanged = Signal.new() :: Signal.Signal<Tool?>
-- fire(x: number?, y: number?) when the selected tile changes; nil, nil when the selection is cleared.
BuildController.selectionChanged = Signal.new() :: Signal.Signal<number?, number?>
-- fire(on: boolean) when Yard View is turned on or off.
BuildController.yardViewChanged = Signal.new() :: Signal.Signal<boolean>

local currentTool: Tool? = nil
local selectedX: number? = nil
local selectedY: number? = nil
local yardViewOn = false
local started = false

-- Presses in progress: os.clock() at InputBegan. Keyed by the InputObject for a touch (each finger keeps its
-- own), and by the string "mouse" for the left button.
local presses: { [any]: number } = {}
-- The press whose tile is lit (YardRenderer.press), if any.
local litPress: any = nil
-- The type of the last action `send` passed to SessionController.act, for the TAPMS line.
local lastSent: string? = nil
local lastRelease: { at: number, kind: Enum.UserInputType }? = nil

-- The pose for the newest (size, aspect), so a still yard costs one table lookup per frame.
type Pose = { cframe: CFrame, fov: number }
local poseKey: string? = nil
local poseCache: Pose? = nil

local function vector(t: { number }): Vector3
	return Vector3.new(t[1], t[2], t[3])
end

local function poseFor(size: number, aspect: number): Pose
	local key = `{size}|{aspect}`
	local cached = poseCache
	if key == poseKey and cached ~= nil then
		return cached
	end
	local pose = YardView.pose(size, aspect)
	local fresh: Pose = { cframe = CFrame.lookAt(vector(pose.eye), vector(pose.target)), fov = pose.fov }
	poseKey, poseCache = key, fresh
	return fresh
end

-- Bound to the render step while Yard View is on. Until the plot and the mirror exist there is nothing to frame,
-- so the camera is left alone.
local function frameYard()
	local camera = Workspace.CurrentCamera
	local plot = SessionController.plot()
	local session = SessionController.session()
	if camera == nil or plot == nil or session == nil then
		return
	end
	if camera.CameraType ~= Enum.CameraType.Scriptable then
		camera.CameraType = Enum.CameraType.Scriptable
	end
	local viewport = camera.ViewportSize
	local aspect = if viewport.Y > 0 then viewport.X / viewport.Y else FALLBACK_ASPECT
	local pose = poseFor(session.data.yardSize, aspect)
	camera.CFrame = YardRenderer.origin(plot) * pose.cframe
	camera.FieldOfView = pose.fov
end

local function setSelection(x: number?, y: number?)
	if x == selectedX and y == selectedY then
		return
	end
	selectedX, selectedY = x, y
	YardRenderer.select(x, y)
	BuildController.selectionChanged:fire(x, y)
end

-- (x, y) as whole tile numbers inside the current yard, or nil.
local function tileIn(session: Game.Session, x: any, y: any): number?
	local size = session.data.yardSize
	if Guard.isInteger(x, 1, size) and Guard.isInteger(y, 1, size) then
		return BeamSim.key(x, y)
	end
	return nil
end

local function isGeode(session: Game.Session, key: number): boolean
	for _, geode in session.terrain.geodes do
		if geode.key == key then
			return true
		end
	end
	return false
end

-- The bag code to place for a tool, or nil if the bag holds none of that kind. A crystal comes out at its
-- highest tier (a crystal that was picked up keeps its tier), a tunnel end with its lowest pair id.
local function bagCodeFor(session: Game.Session, kind: string): string?
	local best: string? = nil
	local bestRank = -math.huge
	for code, count in session.data.bag do
		local piece = Layout.fromBagCode(code)
		if piece ~= nil and piece.kind == kind and count > 0 then
			local rank = if kind == "crystal" then piece.tier or 1 elseif kind == "tunnel" then -(piece.id or 1) else 0
			if rank > bestRank or (rank == bestRank and best ~= nil and code < best) then
				best, bestRank = code, rank
			end
		end
	end
	return best
end

-- Sends an action and flashes the tile with the answer: red for any refusal, green for an accepted placement.
-- Yields until the server answers; returns its Outcome.
local function send(action: { [string]: any }, x: number, y: number): Game.Outcome
	lastSent = action.type
	local outcome = SessionController.act(action)
	if not outcome.ok then
		YardRenderer.flash(x, y, "bad")
	elseif action.type == "place" then
		YardRenderer.flash(x, y, "good")
	end
	return outcome
end

-- After every rebuild of the mirror: a selection whose piece is gone is cleared.
local function onSessionChanged(session: Game.Session)
	local x, y = selectedX, selectedY
	if x == nil or y == nil then
		return
	end
	local key = tileIn(session, x, y)
	if key == nil or session.pieces[key] == nil then
		setSelection(nil, nil)
	end
end

-- The tile under a screen point, or nil.
local function tileAtScreen(position: Vector3): (number?, number?)
	local camera = Workspace.CurrentCamera
	local plot = SessionController.plot()
	local session = SessionController.session()
	if camera == nil or plot == nil or session == nil then
		return nil, nil
	end
	local ray = camera:ScreenPointToRay(position.X, position.Y)
	local origin = YardRenderer.origin(plot)
	local from = origin:PointToObjectSpace(ray.Origin)
	local direction = origin:VectorToObjectSpace(ray.Direction)
	return YardView.tileUnder(
		{ from.X, from.Y, from.Z },
		{ direction.X, direction.Y, direction.Z },
		session.data.yardSize
	)
end

local function pressKey(input: InputObject): any
	if input.UserInputType == Enum.UserInputType.Touch then
		return input
	elseif input.UserInputType == Enum.UserInputType.MouseButton1 then
		return "mouse"
	end
	return nil
end

local function onInputBegan(input: InputObject, gameProcessedEvent: boolean)
	if gameProcessedEvent then
		return
	end
	local key = pressKey(input)
	if key == nil then
		return
	end
	presses[key] = os.clock()
	if yardViewOn then
		-- Light the tile at once; the action waits for the release (a long press is a hold).
		local x, y = tileAtScreen(input.Position)
		YardRenderer.press(x, y)
		litPress = if x ~= nil then key else nil
	end
end

local function round1(seconds: number): string
	return string.format("%.1f", seconds * 1000)
end

local function onInputEnded(input: InputObject, gameProcessedEvent: boolean)
	local key = pressKey(input)
	if key == nil then
		return
	end
	local began = presses[key]
	presses[key] = nil
	if litPress ~= nil and litPress == key then
		litPress = nil
		YardRenderer.press(nil, nil)
	end
	if began == nil or gameProcessedEvent or not yardViewOn then
		return
	end
	local now = os.clock()
	local kind = input.UserInputType
	local last = lastRelease
	if last ~= nil and last.kind ~= kind and now - last.at < TWIN_SECONDS then
		return
	end
	local x, y = tileAtScreen(input.Position)
	if x == nil or y == nil then
		return
	end
	lastRelease = { at = now, kind = kind }
	if now - began >= HOLD_SECONDS then
		task.spawn(BuildController.holdTile, x, y)
		return
	end
	-- task.spawn runs tapTile now, up to its first yield (the Act call), so an optimistic edit is already applied
	-- to the mirror and drawn when it returns. tapTile may then wait for the server; this handler does not.
	local drawBefore = YardRenderer.lastDraw()
	lastSent = nil
	task.spawn(BuildController.tapTile, x, y)
	local drawAfter = YardRenderer.lastDraw()
	if drawAfter ~= nil and drawAfter ~= drawBefore then
		local done = os.clock()
		warn(
			`[Glowyard] TAPMS tile={x},{y} ms={round1(done - began)} release={round1(done - now)} action={lastSent or "-"}`
		)
	end
end

-- Nothing to wire; present so Main can drive every controller through the same init/start sequence.
function BuildController.init() end

-- Selects the mirror tool, turns Yard View on and connects the input handlers. Each handler ends in tapTile or
-- holdTile, so a test can drive the game without a screen. SessionController must be started too.
function BuildController.start()
	if started then
		return
	end
	started = true
	SessionController.changed:connect(onSessionChanged)
	UserInputService.InputBegan:Connect(onInputBegan)
	UserInputService.InputEnded:Connect(onInputEnded)
	BuildController.setTool("mirror")
	BuildController.setYardView(true)
end

-- nil puts the tool away. The HUD tray calls this (chunk 3).
function BuildController.setTool(kind: Tool?)
	if kind ~= nil and not TOOLS[kind] then
		error(`BuildController.setTool: unknown tool {tostring(kind)}`)
	end
	if kind == currentTool then
		return
	end
	currentTool = kind
	BuildController.toolChanged:fire(kind)
end

function BuildController.tool(): Tool?
	return currentTool
end

-- Everything a tap on tile (x, y) of your own yard does (contract 4.5). Yields while the server answers.
function BuildController.tapTile(x: number, y: number)
	local session = SessionController.session()
	if session == nil then
		return
	end
	local key = tileIn(session, x, y)
	if key == nil then
		return
	end

	local piece = session.pieces[key]
	if piece ~= nil and (piece.kind == "mirror" or piece.kind == "prism") then
		send({ type = "flip", x = x, y = y }, x, y)
		return
	end
	if piece ~= nil and (piece.kind == "crystal" or piece.kind == "lens") then
		setSelection(x, y)
		return
	end

	local tool = currentTool
	if piece == nil and tool ~= nil and YardGen.isFree(session.terrain, session.data.yardSize, x, y) then
		local o: number? = nil
		if tool == "mirror" or tool == "prism" then
			o = Game.bestOrientation(session, tool, x, y)
		end
		local code = bagCodeFor(session, tool)
		local outcome = if code ~= nil
			then send({ type = "place", code = code, x = x, y = y, o = o }, x, y)
			else send({ type = "place", kind = tool, x = x, y = y, o = o }, x, y)
		-- Back to the mirror once the bag holds no more of this kind (see the header). The mirror may have been
		-- rebuilt while this waited, so it is read again.
		local now = SessionController.session()
		if outcome.ok and tool ~= "mirror" and currentTool == tool and now ~= nil and bagCodeFor(now, tool) == nil then
			BuildController.setTool("mirror")
		end
		return
	end

	setSelection(nil, nil)
	if session.terrain.rocks[key] or isGeode(session, key) then
		YardRenderer.flash(x, y, "bad")
	end
end

-- A hold on tile (x, y): selects any piece there, which is how a mirror gets picked up. A hold on an empty tile
-- clears the selection.
function BuildController.holdTile(x: number, y: number)
	local session = SessionController.session()
	if session == nil then
		return
	end
	local key = tileIn(session, x, y)
	if key ~= nil and session.pieces[key] ~= nil then
		setSelection(x, y)
	else
		setSelection(nil, nil)
	end
end

-- The selected tile on the local player's yard, or nil, nil.
function BuildController.selection(): (number?, number?)
	return selectedX, selectedY
end

-- Clears the selection (the HUD does this when a tray button is tapped).
function BuildController.clearSelection()
	setSelection(nil, nil)
end

-- The bar's Upgrade: raises the selected crystal one tier. A purchase, so the yard changes only when the server's
-- `data` arrives (rule S3). Yields until the server answers; a refusal also flashes the tile. Returns the answer,
-- or { ok = false, reason = "empty" } when nothing is selected.
function BuildController.upgradeSelection(): Game.Outcome
	local x, y = selectedX, selectedY
	if x == nil or y == nil then
		return { ok = false, reason = Game.Reason.empty }
	end
	return send({ type = "upgrade", x = x, y = y }, x, y)
end

-- The bar's Pick up: puts the selected piece back in the bag (applied to the mirror at once, rule S1), clears the
-- selection, and selects that kind as the tool so the next tap on a free tile puts it back down. Yields until the
-- server answers. Returns the answer, or { ok = false, reason = "empty" } when nothing is selected.
function BuildController.pickUpSelection(): Game.Outcome
	local x, y = selectedX, selectedY
	local session = SessionController.session()
	if x == nil or y == nil or session == nil then
		return { ok = false, reason = Game.Reason.empty }
	end
	local key = tileIn(session, x, y)
	local piece = if key ~= nil then session.pieces[key] else nil
	if piece ~= nil and TOOLS[piece.kind] then
		BuildController.setTool(piece.kind)
	end
	setSelection(nil, nil)
	return send({ type = "pickup", x = x, y = y }, x, y)
end

-- Yard View is the fixed camera over your yard. `false` unbinds it and gives the camera back to Roblox's default
-- (CameraType Custom). The Toy never turns it off and no check uses that path.
function BuildController.setYardView(on: boolean)
	if on == yardViewOn then
		return
	end
	yardViewOn = on
	if on then
		RunService:BindToRenderStep(RENDER_STEP_NAME, Enum.RenderPriority.Camera.Value, frameYard)
	else
		RunService:UnbindFromRenderStep(RENDER_STEP_NAME)
		presses = {}
		litPress = nil
		YardRenderer.press(nil, nil)
		local camera = Workspace.CurrentCamera
		if camera ~= nil then
			camera.CameraType = Enum.CameraType.Custom
		end
	end
	BuildController.yardViewChanged:fire(on)
end

return BuildController
