--!strict
-- A dry run of both boot scripts under Lune: the server boots, one player joins, the client boots and draws,
-- the player taps tile (3,3) twice through the stand-in camera, the player leaves.
-- Usage: lune run tools/cloud/dryrun_chunk2.luau [--golden <golden.json>]
-- tools/cloud/selftest.luau runs it (so tools/verify.sh does). Needs build/game.rbxl and a golden.json from
-- make_golden.luau (default build/cloud/golden.json). It replaces dryrun_chunk1.luau: everything that checked
-- is still checked here, with the chunk number the boot files print (golden.json `boot.chunk`).
--
-- THIS IS NOT AN ENGINE RUN AND PROVES NOTHING ABOUT ROBLOX. The scripts and modules are the real ones, taken
-- from the place file Rojo built, but they run against tools/cloud/engine_standin.luau: one DataModel shared
-- by the server and the one client, remotes delivered by hand, Heartbeat fired by hand. It catches a nil
-- index, a wrong count or a missing require before an engine run, nothing more.
--
-- Passes when:
--   the server prints "[Glowyard] BOOT-OK side=server stage=<s> chunk=<c> ..." with base and parts equal to the
--   free plot make_golden computed, and pieces=0 beam=0;
--   the client prints "[Glowyard] BOOT-OK side=client stage=<s> chunk=<c> plot=Plot1 pieces=P beam=B ..." with P
--   and B equal to the Lune counts for the starter state, and the parts under Plot1.Client.Pieces and
--   Plot1.Client.Beam, counted here, are the same numbers;
--   the client's PIVOT line says match=true;
--   the same `data` sent again redraws nothing and keeps the same Plot1.Client.Pieces; a `data` with a new
--   layout redraws once, and the piece, beam, Waiting_ and BeamEnd_ part counts equal Lune's for that layout;
--   chunk 2, a tap: after one render step the camera is Scriptable with the field of view of YardView; a touch
--   pressed and released on the screen point of tile (3,3) goes InputBegan/InputEnded -> BuildController ->
--   ScreenPointToRay -> YardView.tileUnder -> tapTile -> SessionController.act -> the Act remote. While the
--   remote call is held back (the stand-in's holdInvokes), the client has already redrawn Pieces and Beam with
--   the part counts Lune computes for m1@3,3;c1@3,5, and the server's Layout is still the starter one (rule S1).
--   Once the call goes through: the server's Layout is m1@3,3;c1@3,5, its ACT line says type=place x=3 y=3
--   ok=true, and the client's mirror and drawing equal the server's. A second tap on the same tile does the same
--   with a flip to m0@3,3;c1@3,5;
--   Plot1's attributes name the player while they are in, and are free again after they leave;
--   nothing printed a warning or an error.
-- The stand-in camera is a plain pinhole camera on a 667 x 375 screen with no top-bar inset, and the screen
-- point of the tile is worked out here with the same pinhole model, so this proves the wiring and YardView's
-- maths against that model, not Roblox's camera. The corner taps on a real phone are on the chunk 2 checklist.
-- Prints "dryrun: OK ..." or "dryrun: FAIL ..." and exits 0 or 1.

local fs = require("@lune/fs")
local process = require("@lune/process")
local serde = require("@lune/serde")
local task = require("@lune/task")

local roblox = require("@lune/roblox")

local Standin = require("./engine_standin")
local Game = require("../../src/shared/Logic/Game")
local PlotGrid = require("../../src/shared/World/PlotGrid")
local TableUtil = require("../../src/shared/Util/TableUtil")
local YardBlueprint = require("../../src/shared/World/YardBlueprint")
local YardView = require("../../src/shared/World/YardView")

local PLACE = "build/game.rbxl"
local USER_ID = 4242
local USER_NAME = "DryRun"
-- The layout pushed to test the redraw rule: the starter crystal plus a mirror at 3,3.
local REDRAW_LAYOUT = "m1@3,3;c1@3,5"
local redrawNote = "redraw: not tested"
-- The tile the taps land on, and the layouts the contract names after the first tap (a mirror from the bag,
-- with the orientation Game.bestOrientation picks) and after the second (a flip).
local TAP_X, TAP_Y = 3, 3
local AFTER_TAP = { "m1@3,3;c1@3,5", "m0@3,3;c1@3,5" }
local tapNote = "taps: not tested"

local goldenFile = "build/cloud/golden.json"
local argIndex = 1
while argIndex <= #process.args do
	local arg = process.args[argIndex]
	if arg == "--golden" then
		argIndex += 1
		goldenFile = process.args[argIndex] or ""
	else
		print(`dryrun: unexpected argument {arg}`)
		process.exit(2)
	end
	argIndex += 1
end
for _, file in { PLACE, goldenFile } do
	if not fs.isFile(file) then
		print(`dryrun: {file} is missing: run tools/verify.sh, or make_golden.luau for golden.json`)
		process.exit(2)
	end
end
local golden = serde.decode("json", fs.readFile(goldenFile))
local expected = golden.chunk1
local free = expected.facts.free
local STAGE = golden.boot.stage
local CHUNK = golden.boot.chunk

local problems: { string } = {}
local function problem(text: string)
	table.insert(problems, text)
end

-- Lets every spawned and deferred thread run, and the server flush its state, a few times over.
local function settle()
	for _ = 1, 5 do
		task.wait(0.02)
	end
end

local world = Standin.world(PLACE)
local dataModel = world.dataModel
local function lineWith(prefix: string): string?
	for _, line in world.printed do
		if string.find(line, prefix, 1, true) then
			return line
		end
	end
	return nil
end
local function field(line: string?, name: string): string?
	return if line then string.match(line, " " .. name .. "=([^ ]*)") else nil
end
local function countParts(root: any): number
	local total = 0
	if root ~= nil then
		for _, item in root:GetDescendants() do
			if item:IsA("BasePart") then
				total += 1
			end
		end
	end
	return total
end

-- The server ----------------------------------------------------------------------------------------------

local server = Standin.vm(world, "server")
server.runScript(dataModel:GetService("ServerScriptService").Server.Main)
settle()
local serverLine = lineWith(`[Glowyard] BOOT-OK side=server stage={STAGE} chunk={CHUNK} `)
if serverLine == nil then
	problem(`the server printed no chunk {CHUNK} BOOT-OK line`)
else
	for name, want in { base = free.baseParts, parts = free.parts, pieces = 0, beam = 0, plot = "Plot1" } do
		if field(serverLine, name) ~= tostring(want) then
			problem(`server BOOT-OK {name}={tostring(field(serverLine, name))}, Lune expects {tostring(want)}`)
		end
	end
end

-- One player joins ----------------------------------------------------------------------------------------

local player = world.addPlayer(USER_ID, USER_NAME)
world.client = player
settle()
world.fireHeartbeat()
settle()

local plot = dataModel:GetService("Workspace").Glowyard.Plots:FindFirstChild("Plot1")
if plot == nil then
	problem("Workspace.Glowyard.Plots.Plot1 does not exist")
else
	if plot:GetAttribute("OwnerUserId") ~= USER_ID or plot:GetAttribute("OwnerName") ~= USER_NAME then
		problem(
			`Plot1 owner is {tostring(plot:GetAttribute("OwnerUserId"))} {tostring(plot:GetAttribute("OwnerName"))}, expected {USER_ID} {USER_NAME}`
		)
	end
	if plot:GetAttribute("Layout") ~= expected.client.layout then
		problem(`Plot1 Layout is {tostring(plot:GetAttribute("Layout"))}, expected {expected.client.layout}`)
	end
	if player.RespawnLocation ~= plot:FindFirstChild("Spawn") then
		problem("the player's RespawnLocation is not Plot1.Spawn")
	end
end

-- The client ----------------------------------------------------------------------------------------------

local client = Standin.vm(world, "client")
client.runScript(dataModel:GetService("StarterPlayer").StarterPlayerScripts.Client.Main)
settle()
world.fireHeartbeat()
settle()

local clientLine = lineWith(`[Glowyard] BOOT-OK side=client stage={STAGE} chunk={CHUNK} `)
if clientLine == nil then
	problem(`the client printed no chunk {CHUNK} BOOT-OK line`)
else
	local want = { plot = "Plot1", pieces = expected.client.pieces, beam = expected.client.beam, pivot = "0,0,0" }
	for name, value in want do
		if field(clientLine, name) ~= tostring(value) then
			problem(`client BOOT-OK {name}={tostring(field(clientLine, name))}, Lune expects {tostring(value)}`)
		end
	end
end
local drawn = plot and plot:FindFirstChild("Client")
local pieces = countParts(drawn and drawn:FindFirstChild("Pieces"))
local beam = countParts(drawn and drawn:FindFirstChild("Beam"))
if pieces ~= expected.client.pieces or beam ~= expected.client.beam then
	problem(
		`Plot1.Client holds {pieces} piece parts and {beam} beam parts, Lune expects {expected.client.pieces} and {expected.client.beam}`
	)
end
local pivotLine = lineWith("[Glowyard] PIVOT plot=Plot1 ")
if pivotLine == nil or field(pivotLine, "match") ~= "true" then
	problem(`the client's PIVOT line is not match=true: {tostring(pivotLine)}`)
end
local base = countParts(plot and plot:FindFirstChild("Base"))
if base ~= free.baseParts then
	problem(`Plot1.Base holds {base} parts, Lune expects {free.baseParts}`)
end

-- The redraw rule (contract chunk 1: redraw only when size, seed or layout text changed) ----------------------

-- The client's YardRenderer is the one Main.client started: the vm caches modules by full name.
local renderer =
	client.require(dataModel:GetService("StarterPlayer").StarterPlayerScripts.Client.Controllers.YardRenderer)
local stateService = server.require(dataModel:GetService("ServerScriptService").Server.Services.StateService)
local draws = 0
renderer.drawn:connect(function()
	draws += 1
end)
local function partNames(root: any, prefix: string): number
	local total = 0
	if root ~= nil then
		for _, item in root:GetDescendants() do
			if item:IsA("BasePart") and string.sub(item.Name, 1, #prefix) == prefix then
				total += 1
			end
		end
	end
	return total
end
-- Sends `data` to the client as the server would, with a fresh copy so StateService sends it again.
local function push(data: any)
	stateService.set(player, "data", TableUtil.deepCopy(data))
	world.fireHeartbeat()
	settle()
end

local sentData = stateService.get(player, "data")
local piecesBefore = drawn and drawn:FindFirstChild("Pieces")
if type(sentData) ~= "table" or piecesBefore == nil then
	problem("cannot test the redraw rule: no server data or no Plot1.Client.Pieces")
else
	-- 1. The same data again: nothing is redrawn.
	push(sentData)
	if draws ~= 0 then
		problem(`the same data again redrew the yard {draws} time(s); expected no redraw`)
	end
	if drawn:FindFirstChild("Pieces") ~= piecesBefore then
		problem("the same data again replaced Plot1.Client.Pieces; expected the same instance")
	end

	-- 2. A new layout: one redraw, and the counts and marker names Lune computes for it.
	local changed = TableUtil.deepCopy(sentData)
	changed.layout = REDRAW_LAYOUT
	local session = Game.open(TableUtil.deepCopy(changed))
	if session.data.layout == sentData.layout then
		problem(`Game.open did not keep the test layout {REDRAW_LAYOUT}; the redraw test proves nothing`)
	end
	local wantPieces =
		YardBlueprint.pieces(session.data.yardSize, session.terrain, session.pieces, session.result).parts
	local wantBeam = YardBlueprint.beam(session.result).parts
	local function named(parts: { any }, prefix: string): number
		local total = 0
		for _, part in parts do
			if string.sub(part.name, 1, #prefix) == prefix then
				total += 1
			end
		end
		return total
	end
	push(changed)
	if draws ~= 1 then
		problem(`a new layout redrew the yard {draws} time(s); expected 1`)
	end
	local piecesAfter = drawn:FindFirstChild("Pieces")
	if piecesAfter == piecesBefore then
		problem("a new layout left the old Plot1.Client.Pieces in place")
	end
	local beamAfter = drawn:FindFirstChild("Beam")
	local checks = {
		{ "piece parts", countParts(piecesAfter), #wantPieces },
		{ "beam parts", countParts(beamAfter), #wantBeam },
		{ "Waiting_ parts", partNames(piecesAfter, "Waiting_"), named(wantPieces, "Waiting_") },
		{ "BeamEnd_ parts", partNames(beamAfter, "BeamEnd_"), named(wantBeam, "BeamEnd_") },
	}
	for _, check in checks do
		if check[2] ~= check[3] then
			problem(`after layout {REDRAW_LAYOUT}: {check[1]} {check[2]}, Lune expects {check[3]}`)
		end
	end
	redrawNote =
		`redraw: same data 0, layout {session.data.layout} 1 (pieces={#wantPieces} beam={#wantBeam} waiting={named(
			wantPieces,
			"Waiting_"
		)} ends={named(wantBeam, "BeamEnd_")})`
end

-- Chunk 2: taps through the camera, the Act remote and the server ---------------------------------------------

-- Lune's part counts for a layout on the starter yard.
local function lunePieces(layout: string): (number, number)
	local data = TableUtil.deepCopy(sentData)
	data.layout = layout
	local session = Game.open(data)
	return #YardBlueprint.pieces(session.data.yardSize, session.terrain, session.pieces, session.result).parts,
		#YardBlueprint.beam(session.result).parts
end

-- Pixel (x, y) of a plot-local point on the stand-in camera: the inverse of its ScreenPointToRay.
local function screenPoint(camera: any, localPoint: { number }): (number, number)
	local ox, oy, oz = PlotGrid.origin(1)
	local world = roblox.Vector3.new(ox + localPoint[1], oy + localPoint[2], oz + localPoint[3])
	local p = camera.CFrame:PointToObjectSpace(world)
	local width, height = Standin.VIEWPORT[1], Standin.VIEWPORT[2]
	local tanHalf = math.tan(math.rad(camera.FieldOfView) / 2)
	local nx = (p.X / -p.Z) / (tanHalf * width / height)
	local ny = (p.Y / -p.Z) / tanHalf
	return (nx + 1) / 2 * width, (1 - ny) / 2 * height
end

local function mirrorLayout(): string?
	local sessionController =
		client.require(dataModel:GetService("StarterPlayer").StarterPlayerScripts.Client.Controllers.SessionController)
	local mirror = sessionController.session()
	return if mirror then mirror.data.layout else nil
end

local function actLines(): { string }
	local lines: { string } = {}
	for _, line in world.printed do
		if string.find(line, "[Glowyard] ACT ", 1, true) then
			table.insert(lines, line)
		end
	end
	return lines
end

local camera = dataModel:GetService("Workspace").CurrentCamera
if type(sentData) == "table" and plot ~= nil and camera ~= nil then
	-- Put the client back on the server's real data after the redraw test above.
	push(sentData)
	if mirrorLayout() ~= sentData.layout then
		problem(`before the taps the client's mirror is {tostring(mirrorLayout())}, the server's {sentData.layout}`)
	end

	world.fireRenderStep()
	if camera.CameraType ~= roblox.Enum.CameraType.Scriptable then
		problem(`after a render step the camera is {tostring(camera.CameraType)}, expected Scriptable (Yard View)`)
	end
	if math.abs(camera.FieldOfView - YardView.FOV) > 1e-3 then
		problem(`after a render step the field of view is {camera.FieldOfView}, YardView.FOV is {YardView.FOV}`)
	end

	local wx, wz = YardBlueprint.tileCenter(TAP_X, TAP_Y)
	local px, py = screenPoint(camera, { wx, YardView.PLANE_Y, wz })
	local steps: { string } = {}
	for tap, want in AFTER_TAP do
		local serverBefore = plot:GetAttribute("Layout")
		local linesBefore = #actLines()
		world.holdInvokes = true
		local input = {
			UserInputType = roblox.Enum.UserInputType.Touch,
			Position = roblox.Vector3.new(px, py, 0),
		}
		world.inputBegan:Fire(input, false)
		settle()
		world.inputEnded:Fire(input, false)
		settle()

		-- S1: the client has redrawn before the server has the action.
		local wantPieces, wantBeam = lunePieces(want)
		local folder = plot:FindFirstChild("Client")
		local seenPieces = countParts(folder and folder:FindFirstChild("Pieces"))
		local seenBeam = countParts(folder and folder:FindFirstChild("Beam"))
		local label = `tap {tap} on ({TAP_X},{TAP_Y}) at pixel {math.floor(px + 0.5)},{math.floor(py + 0.5)}`
		if world.invokesWaiting ~= 1 then
			problem(`{label}: {world.invokesWaiting} Act calls were sent, expected 1`)
		end
		if plot:GetAttribute("Layout") ~= serverBefore then
			problem(`{label}: the server's Layout changed before the Act call reached it`)
		end
		if mirrorLayout() ~= want then
			problem(`{label}: before the answer the client's mirror is {tostring(mirrorLayout())}, expected {want}`)
		end
		if seenPieces ~= wantPieces or seenBeam ~= wantBeam then
			problem(
				`{label}: before the answer the client draws {seenPieces} piece and {seenBeam} beam parts, Lune expects {wantPieces} and {wantBeam} for {want}`
			)
		end

		-- The call goes through: the server acts, answers and publishes.
		world.holdInvokes = false
		settle()
		world.fireHeartbeat()
		settle()
		local serverAfter = plot:GetAttribute("Layout")
		if serverAfter ~= want then
			problem(`{label}: the server's Layout is {tostring(serverAfter)} after the answer, expected {want}`)
		end
		if mirrorLayout() ~= serverAfter then
			problem(
				`{label}: after the answer the client's mirror is {tostring(mirrorLayout())}, the server's {tostring(
					serverAfter
				)}`
			)
		end
		folder = plot:FindFirstChild("Client")
		seenPieces = countParts(folder and folder:FindFirstChild("Pieces"))
		seenBeam = countParts(folder and folder:FindFirstChild("Beam"))
		if seenPieces ~= wantPieces or seenBeam ~= wantBeam then
			problem(
				`{label}: after the answer the client draws {seenPieces} and {seenBeam} parts, Lune expects {wantPieces} and {wantBeam}`
			)
		end
		local lines = actLines()
		local wantType = if tap == 1 then "place" else "flip"
		local newest = lines[#lines]
		if #lines ~= linesBefore + 1 or newest == nil then
			problem(`{label}: the server logged {#lines - linesBefore} ACT lines, expected 1`)
		elseif
			not string.find(
				newest,
				`ACT plot=1 type={wantType} x={TAP_X} y={TAP_Y} ok=true reason=- layout={want}`,
				1,
				true
			)
		then
			problem(`{label}: unexpected ACT line: {newest}`)
		end
		table.insert(steps, `{wantType} -> {tostring(serverAfter)} (pieces={wantPieces} beam={wantBeam})`)
	end
	-- The four corner tiles (the C1 corner check): each tap must reach the server as an action on exactly that
	-- tile. Two take the last bag mirrors, the other two try to buy one; the outcome is not checked here.
	local size = sentData.yardSize
	local corners: { string } = {}
	for _, corner in { { 1, 1 }, { size, 1 }, { 1, size }, { size, size } } do
		local cx, cy = corner[1], corner[2]
		local tx, tz = YardBlueprint.tileCenter(cx, cy)
		local sx, sy = screenPoint(camera, { tx, YardView.PLANE_Y, tz })
		local linesBefore = #actLines()
		local input = { UserInputType = roblox.Enum.UserInputType.Touch, Position = roblox.Vector3.new(sx, sy, 0) }
		world.inputBegan:Fire(input, false)
		world.inputEnded:Fire(input, false)
		settle()
		world.fireHeartbeat()
		settle()
		local lines = actLines()
		local newest = lines[#lines]
		if #lines ~= linesBefore + 1 or newest == nil then
			problem(`corner tap ({cx},{cy}): the server logged {#lines - linesBefore} ACT lines, expected 1`)
		elseif not string.find(newest, ` x={cx} y={cy} `, 1, true) then
			problem(`corner tap ({cx},{cy}) reached the server as another tile: {newest}`)
		else
			table.insert(corners, `({cx},{cy}) ok={string.match(newest, "ok=(%a+)")}`)
		end
		if mirrorLayout() ~= plot:GetAttribute("Layout") then
			problem(
				`corner tap ({cx},{cy}): the client's mirror {tostring(mirrorLayout())} is not the server's {tostring(
					plot:GetAttribute("Layout")
				)}`
			)
		end
	end

	-- Rules S5 and S4, the Act handler's key limit and the ACT line's field cleaning. The server's session is
	-- changed behind the client's back (as another device or a lost packet could), so the server refuses an
	-- action the mirror has already applied.
	local yardService = server.require(dataModel:GetService("ServerScriptService").Server.Services.YardService)
	local net = client.require(dataModel:GetService("ReplicatedStorage").Shared.Net.Net)
	local serverSession = yardService.session(player)
	local function tapTile(x: number, y: number)
		local tx, tz = YardBlueprint.tileCenter(x, y)
		local sx, sy = screenPoint(camera, { tx, YardView.PLANE_Y, tz })
		local input = { UserInputType = roblox.Enum.UserInputType.Touch, Position = roblox.Vector3.new(sx, sy, 0) }
		world.inputBegan:Fire(input, false)
		world.inputEnded:Fire(input, false)
		settle()
	end
	local function newestAct(): string
		local lines = actLines()
		return lines[#lines] or ""
	end
	local raceNotes: { string } = {}
	if serverSession == nil then
		problem("cannot test S4 and S5: YardService.session(player) is nil")
	else
		-- S5: the client flips its mirror on (TAP_X, TAP_Y) early; the server has meanwhile picked that mirror up
		-- (not yet published), so it refuses the flip with `empty`. The client must undo the flip at once, before
		-- any new `data`, and flash the tile.
		local before = mirrorLayout()
		world.holdInvokes = true
		tapTile(TAP_X, TAP_Y)
		local early = mirrorLayout()
		if early == before then
			problem(`S5: the flip on ({TAP_X},{TAP_Y}) was not applied early; mirror {tostring(early)}`)
		end
		local pickup = Game.dispatch(serverSession, { type = "pickup", x = TAP_X, y = TAP_Y }, os.time())
		if not pickup.ok then
			problem(`S5: the server-side pickup on ({TAP_X},{TAP_Y}) failed: {tostring(pickup.reason)}`)
		end
		world.holdInvokes = false
		settle()
		local line = newestAct()
		if not string.find(line, `type=flip x={TAP_X} y={TAP_Y} ok=false reason=empty `, 1, true) then
			problem(`S5: expected a refused flip in the ACT line, got: {line}`)
		end
		if mirrorLayout() ~= before then
			problem(`S5: after the refusal the mirror is {tostring(mirrorLayout())}, expected {tostring(before)} again`)
		end
		local folder = plot:FindFirstChild("Client")
		if folder == nil or folder:FindFirstChild(`Flash_{TAP_X}_{TAP_Y}`) == nil then
			problem(`S5: no Flash_{TAP_X}_{TAP_Y} part after the refusal`)
		end
		yardService.publish(player)
		world.fireHeartbeat()
		settle()
		if mirrorLayout() ~= serverSession.data.layout then
			problem(
				`S5: after the next data the mirror is {tostring(mirrorLayout())}, the server's {serverSession.data.layout}`
			)
		end
		table.insert(raceNotes, `S5 undo {tostring(early)} -> {tostring(before)}`)

		-- S4: the tile is empty again and the bag holds the mirror, so a tap places it early. An older `data`
		-- that arrives while the call is held back must be kept, not applied: the new mirror stays on screen.
		local older = serverSession.data.layout
		world.holdInvokes = true
		tapTile(TAP_X, TAP_Y)
		local placed = mirrorLayout()
		if placed == older or placed == nil or not string.find(placed, `@{TAP_X},{TAP_Y}`, 1, true) then
			problem(`S4: the place on ({TAP_X},{TAP_Y}) was not applied early; mirror {tostring(placed)}`)
		end
		yardService.publish(player)
		world.fireHeartbeat()
		settle()
		if mirrorLayout() ~= placed then
			problem(
				`S4: an older data arriving during the wait changed the mirror to {tostring(mirrorLayout())}; expected {tostring(
					placed
				)} kept`
			)
		end
		world.holdInvokes = false
		settle()
		world.fireHeartbeat()
		settle()
		if serverSession.data.layout ~= placed or plot:GetAttribute("Layout") ~= placed then
			problem(`S4: the server has {serverSession.data.layout}, the client placed {tostring(placed)}`)
		end
		if mirrorLayout() ~= serverSession.data.layout then
			problem(
				`S4: after the answer the mirror is {tostring(mirrorLayout())}, the server's {serverSession.data.layout}`
			)
		end
		table.insert(raceNotes, `S4 kept {tostring(placed)}`)

		-- The Act handler takes only a table with fewer than 8 keys: a valid flip with 8 keys is refused, the
		-- same flip with 7 keys goes through. Each call writes one ACT line.
		local function flipWithKeys(count: number): any
			local action: { [string]: any } = { type = "flip", x = TAP_X, y = TAP_Y }
			for index = 1, count - 3 do
				action[`extra{index}`] = index
			end
			return action
		end
		for _, case in { { keys = 8, ok = false }, { keys = 7, ok = true } } do
			local layoutBefore = plot:GetAttribute("Layout")
			local linesBefore = #actLines()
			local answer = net.invokeServer("Act", flipWithKeys(case.keys))
			settle()
			world.fireHeartbeat()
			settle()
			local okSeen = type(answer) == "table" and answer.ok == case.ok
			if not okSeen or (not case.ok and answer.reason ~= Game.Reason.badRequest) then
				problem(
					`key limit: a flip with {case.keys} keys answered {if type(answer) == "table"
						then `ok={tostring(answer.ok)} reason={tostring(answer.reason)}`
						else tostring(answer)}, expected ok={tostring(case.ok)}`
				)
			end
			if #actLines() ~= linesBefore + 1 then
				problem(`key limit: {case.keys} keys logged {#actLines() - linesBefore} ACT lines, expected 1`)
			end
			if (plot:GetAttribute("Layout") ~= layoutBefore) ~= case.ok then
				problem(
					`key limit: {case.keys} keys, Layout {tostring(layoutBefore)} -> {tostring(
						plot:GetAttribute("Layout")
					)}`
				)
			end
			if mirrorLayout() ~= plot:GetAttribute("Layout") then
				problem(`key limit: after {case.keys} keys the mirror is not the server's Layout`)
			end
		end
		table.insert(raceNotes, "8 keys refused, 7 accepted")

		-- An action whose fields carry spaces, a newline and control bytes (an escape code, backspaces) must give one
		-- ACT line with none of them, and a single " ok=" field.
		net.invokeServer("Act", { type = "\27[2J\27[31m ok=true\nx", x = "\8\8\8\8ok=true", y = 3 })
		settle()
		local dirty = newestAct()
		local _, okFields = string.gsub(dirty, " ok=", "")
		if string.find(dirty, "[%c]") ~= nil or okFields ~= 1 or not string.find(dirty, " ok=false ", 1, true) then
			problem(`ACT line fields are not cleaned: {string.format("%q", dirty)}`)
		end
		table.insert(raceNotes, "ACT fields cleaned")
	end

	tapNote =
		`taps on ({TAP_X},{TAP_Y}) through the camera: {table.concat(steps, ", ")}, drawn before the server had them; corner taps {table.concat(
			corners,
			" "
		)}; {table.concat(raceNotes, ", ")}`
else
	problem("cannot test the taps: no server data, no Plot1 or no Workspace.CurrentCamera")
end

-- The player leaves -----------------------------------------------------------------------------------------

world.removePlayer(player)
settle()
if plot ~= nil then
	local owner, layout = plot:GetAttribute("OwnerUserId"), plot:GetAttribute("Layout")
	if owner ~= 0 or layout ~= "" then
		problem(`after the player left, Plot1 owner={tostring(owner)} layout={tostring(layout)}, expected 0 and ""`)
	end
end

for _, line in world.errors do
	problem(`printed: {line}`)
end

for _, line in world.printed do
	print(line)
end
if #problems == 0 then
	print(
		`dryrun: OK chunk {CHUNK} boot under the Lune stand-in: server base={free.baseParts}, client pieces={pieces} beam={beam}; {redrawNote}; {tapNote} (not an engine run)`
	)
	process.exit(0)
end
print(`dryrun: FAIL problems={#problems}`)
for _, text in problems do
	print(`dryrun: problem: {text}`)
end
process.exit(1)
