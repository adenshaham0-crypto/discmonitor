--!strict
-- A dry run of chunk 3 under Lune: both boot scripts with the HUD, one player, taps on the yard and on HUD buttons.
-- Usage: lune run tools/cloud/dryrun_chunk3.luau [--golden <golden.json>]
-- tools/cloud/selftest.luau runs it (so tools/verify.sh does), after dryrun_chunk2.luau, which still checks the
-- boot counts, the redraw rule and the chunk 2 taps. Needs build/game.rbxl and a golden.json from make_golden.luau.
--
-- THIS IS NOT AN ENGINE RUN AND PROVES NOTHING ABOUT ROBLOX. The scripts and modules are the real ones, taken
-- from the place file Rojo built, but they run against tools/cloud/engine_standin.luau: one DataModel shared by
-- the server and the one client, remotes delivered by hand, Heartbeat and render steps fired by hand, and a
-- button tap is world.activate(button), which fires Activated without any screen. Layout on a real phone, the
-- 44 px minimum in pixels and what a touch on a button does to the yard underneath are for the phone run.
--
-- Passes when:
--   both BOOT-OK lines say chunk=<golden boot.chunk>;
--   the HUD: PlayerGui holds a ScreenGui named Hud with ResetOnSpawn false and ScreenInsets CoreUISafeInsets,
--   a Frame named Safe, every U5 name of chunk 3 (Glow, Rate, RatePop, Tray, Tray_mirror, Tray_crystal, Bar,
--   Upgrade, PickUp), a UISizeConstraint of at least 44 x 44 on every TextButton, and no size or position with a
--   pixel part (U1);
--   tap speed: for a place and two flips on (3,3), with the server's answer held back, the yard is already
--   redrawn when the InputEnded handler returns: 0 render steps, 0 Heartbeats and 0 waits between the release
--   and the new drawing, and one "[Glowyard] TAPMS" line per tap, written at the next render step (none before
--   it). The line's numbers are printed (os.clock on this machine, which says nothing about a phone). (The
--   release path is the same as chunk 2's; chunk 2's code would pass the "0 steps" part too.);
--   one tap = one tile: a touch that begins on (3,3) and lifts over (4,3) flips (3,3) and places nothing on
--   (4,3) (the lit tile is the one acted on). A flip back restores the yard;
--   Glow: over about two seconds of real time, the Glow label (its `Glow` attribute and its text, which must be
--   HudModel.glowText of it) stays within one second of income of the server's Glow, and counts up;
--   buying: a tap on Tray_crystal while Glow is under the price changes nothing (the tool stays the mirror and no
--   action is sent). With enough Glow it selects the crystal tool. Two quick taps on (3,4) then send one Act call
--   (a double tap buys once), and while
--   the call is held back neither the client's mirror nor the server's Layout has the crystal (rule S3: a purchase
--   is not shown early). Once it goes through both show c1@3,4, the ACT line says ok=true, the tool is back to
--   the mirror, and the Glow label has dropped by about the price and agrees with the server again;
--   upgrading: a tap on the crystal selects it: Bar shows, Upgrade carries Price = Game.upgradePrice and
--   Usable = false. A tap on Upgrade then sends nothing. With enough Glow, Usable is true; two quick taps on
--   Upgrade send one Act call, Upgrade reads Usable = false while it waits, and the answer gives c2@3,4 on the
--   server and the client;
--   picking up: a tap on PickUp puts the crystal in the bag at once (rule S1), the tool becomes the crystal, and a
--   tap on (3,4) puts it back from the bag, drawn before the server answers;
--   nothing printed a warning or an error other than the BOOT-OK, PIVOT, ACT and TAPMS lines.
-- Prints "dryrun3: OK ..." or "dryrun3: FAIL ..." and exits 0 or 1.

local fs = require("@lune/fs")
local process = require("@lune/process")
local serde = require("@lune/serde")
local task = require("@lune/task")

local roblox = require("@lune/roblox")

local Standin = require("./engine_standin")
local Kit = require("./tasks/kit")
local Game = require("../../src/shared/Logic/Game")
local HudModel = require("../../src/shared/Logic/HudModel")
local PlotGrid = require("../../src/shared/World/PlotGrid")
local YardBlueprint = require("../../src/shared/World/YardBlueprint")
local YardView = require("../../src/shared/World/YardView")

local PLACE = "build/game.rbxl"
local USER_ID = 4343
local USER_NAME = "DryRun3"
local MIRROR_X, MIRROR_Y = 3, 3
local CRYSTAL_X, CRYSTAL_Y = 3, 4
-- How long, in real seconds, the Glow label is watched, and how often it is read.
local GLOW_READS = 3
local GLOW_READ_SECONDS = 0.7

local goldenFile = "build/cloud/golden.json"
local argIndex = 1
while argIndex <= #process.args do
	local arg = process.args[argIndex]
	if arg == "--golden" then
		argIndex += 1
		goldenFile = process.args[argIndex] or ""
	else
		print(`dryrun3: unexpected argument {arg}`)
		process.exit(2)
	end
	argIndex += 1
end
for _, file in { PLACE, goldenFile } do
	if not fs.isFile(file) then
		print(`dryrun3: {file} is missing: run tools/verify.sh, or make_golden.luau for golden.json`)
		process.exit(2)
	end
end
local golden = serde.decode("json", fs.readFile(goldenFile))
local STAGE = golden.boot.stage
local CHUNK = golden.boot.chunk

local problems: { string } = {}
local function problem(text: string)
	table.insert(problems, text)
end
local notes: { string } = {}

-- Lets every spawned and deferred thread run, and the server flush its state, a few times over.
local function settle()
	for _ = 1, 5 do
		task.wait(0.02)
	end
end

local world = Standin.world(PLACE)
local dataModel = world.dataModel
local function linesWith(text: string): { string }
	local found: { string } = {}
	for _, line in world.printed do
		if string.find(line, text, 1, true) then
			table.insert(found, line)
		end
	end
	return found
end

-- Fires Heartbeat, lets the server's state reach the client, then fires it again so the HUD (which refreshes at
-- most every 0.1 s, on Heartbeat) shows it.
local function beat()
	world.fireHeartbeat()
	settle()
	task.wait(0.11)
	world.fireHeartbeat()
	settle()
end

-- Boot ------------------------------------------------------------------------------------------------------

local server = Standin.vm(world, "server")
server.runScript(dataModel:GetService("ServerScriptService").Server.Main)
settle()
local player = world.addPlayer(USER_ID, USER_NAME)
world.client = player
settle()
world.fireHeartbeat()
settle()
local client = Standin.vm(world, "client")
client.runScript(dataModel:GetService("StarterPlayer").StarterPlayerScripts.Client.Main)
settle()
beat()

for _, side in { "server", "client" } do
	if #linesWith(`[Glowyard] BOOT-OK side={side} stage={STAGE} chunk={CHUNK} `) ~= 1 then
		problem(`the {side} printed no chunk {CHUNK} BOOT-OK line`)
	end
end

local controllers = dataModel:GetService("StarterPlayer").StarterPlayerScripts.Client.Controllers
local sessionController = client.require(controllers.SessionController)
local buildController = client.require(controllers.BuildController)
local renderer = client.require(controllers.YardRenderer)
local yardService = server.require(dataModel:GetService("ServerScriptService").Server.Services.YardService)
local plot = dataModel:GetService("Workspace").Glowyard.Plots:FindFirstChild("Plot1")
local serverSession = yardService.session(player)
local camera = dataModel:GetService("Workspace").CurrentCamera

local function mirrorLayout(): string?
	local mirror = sessionController.session()
	return if mirror then mirror.data.layout else nil
end
local function serverLayout(): string?
	return if plot then plot:GetAttribute("Layout") else nil
end

-- The HUD (U1, U2, U5) ---------------------------------------------------------------------------------------

local want = Kit.CHUNK3.hud
local playerGui = player:FindFirstChild("PlayerGui")
local hud = playerGui and playerGui:FindFirstChild(want.screen)
local named: { [string]: any } = {}
if hud == nil or not hud:IsA("ScreenGui") then
	problem(`PlayerGui has no ScreenGui named {want.screen}`)
else
	if hud.ResetOnSpawn ~= false then
		problem("the HUD's ResetOnSpawn is not false (U2)")
	end
	if hud.ScreenInsets ~= roblox.Enum.ScreenInsets.CoreUISafeInsets then
		problem(`the HUD's ScreenInsets is {tostring(hud.ScreenInsets)}, expected CoreUISafeInsets (U2)`)
	end
	local safe = hud:FindFirstChild(want.safe)
	if safe == nil or not safe:IsA("Frame") then
		problem(`the HUD has no Frame named {want.safe} (U2)`)
	end
	local buttons = 0
	for _, item in hud:GetDescendants() do
		if table.find(want.names, item.Name) then
			named[item.Name] = item
		end
		if item:IsA("GuiObject") then
			local size, position = item.Size, item.Position
			if size.X.Offset ~= 0 or size.Y.Offset ~= 0 or position.X.Offset ~= 0 or position.Y.Offset ~= 0 then
				problem(`{item:GetFullName()} has a size or position with a pixel part (U1)`)
			end
		end
		if item:IsA("TextButton") then
			buttons += 1
			local constraint = item:FindFirstChildOfClass("UISizeConstraint")
			if constraint == nil or constraint.MinSize.X < want.touchMin or constraint.MinSize.Y < want.touchMin then
				problem(`button {item.Name} has no UISizeConstraint of at least {want.touchMin} x {want.touchMin} (U1)`)
			end
		end
	end
	for _, name in want.names do
		if named[name] == nil then
			problem(`the HUD has nothing named {name} (U5)`)
		end
	end
	table.insert(notes, `HUD built: {#want.names} U5 names, {buttons} buttons at least {want.touchMin} px`)
end
local glowLabel = named.Glow
local trayCrystal = named.Tray_crystal
local bar = named.Bar
local upgrade = named.Upgrade
local pickUp = named.PickUp

-- Taps ------------------------------------------------------------------------------------------------------

-- Pixel (x, y) of a plot-local point on the stand-in camera: the inverse of its ScreenPointToRay.
local function screenPoint(localPoint: { number }): (number, number)
	local ox, oy, oz = PlotGrid.origin(1)
	local point = roblox.Vector3.new(ox + localPoint[1], oy + localPoint[2], oz + localPoint[3])
	local p = camera.CFrame:PointToObjectSpace(point)
	local width, height = Standin.VIEWPORT[1], Standin.VIEWPORT[2]
	local tanHalf = math.tan(math.rad(camera.FieldOfView) / 2)
	local nx = (p.X / -p.Z) / (tanHalf * width / height)
	local ny = (p.Y / -p.Z) / tanHalf
	return (nx + 1) / 2 * width, (1 - ny) / 2 * height
end

local function tilePosition(x: number, y: number): any
	local tx, tz = YardBlueprint.tileCenter(x, y)
	local sx, sy = screenPoint({ tx, YardView.PLANE_Y, tz })
	return roblox.Vector3.new(sx, sy, 0)
end

-- A touch pressed on tile (x, y) and released on tile (toX, toY) (the same tile by default), with nothing in
-- between: no wait, no render step, no Heartbeat. Returns whether the yard had been redrawn when the InputEnded
-- handler returned. The same table stands for the InputObject at both ends, as one finger keeps one InputObject.
local function tap(x: number, y: number, toX: number?, toY: number?): boolean
	local input = { UserInputType = roblox.Enum.UserInputType.Touch, Position = tilePosition(x, y) }
	local before = renderer.lastDraw()
	world.inputBegan:Fire(input, false)
	input.Position = tilePosition(toX or x, toY or y)
	world.inputEnded:Fire(input, false)
	return renderer.lastDraw() ~= before
end

local function actCount(): number
	return #linesWith("[Glowyard] ACT ")
end
local function newest(text: string): string
	local lines = linesWith(text)
	return lines[#lines] or ""
end

-- Lets a held Act call through and waits until the answer and the next `data` are in.
local function release()
	world.holdInvokes = false
	settle()
	beat()
end

local function labelGlow(): number
	local value = if glowLabel then glowLabel:GetAttribute("Glow") else nil
	return if type(value) == "number" then value else -1
end

-- The server's Glow now: its session settled at this whole second, as the one-second loop does. The server's
-- own value between two whole seconds lies between this and one more second of income.
local function serverGlow(): number
	if serverSession == nil then
		return -1
	end
	Game.settle(serverSession, os.time())
	return serverSession.data.glow
end

local function grant(amount: number)
	if serverSession ~= nil then
		Game.grant(serverSession, amount)
		yardService.publish(player)
		beat()
	end
end

if plot == nil or serverSession == nil or camera == nil or glowLabel == nil then
	problem("cannot run the chunk 3 steps: no Plot1, no server session, no camera or no Glow label")
else
	world.fireRenderStep()

	-- 1. Tap speed: a place, a flip and a flip back on (3,3), each with the answer held back. -------------------
	local tapNotes: { string } = {}
	for index, action in { "place", "flip", "flip" } do
		local tapsBefore = #linesWith("[Glowyard] TAPMS ")
		world.holdInvokes = true
		local drawn = tap(MIRROR_X, MIRROR_Y)
		local label = `tap {index} ({action}) on ({MIRROR_X},{MIRROR_Y})`
		if not drawn then
			problem(`{label}: the yard was not redrawn by the time the InputEnded handler returned`)
		end
		if #linesWith("[Glowyard] TAPMS ") ~= tapsBefore then
			problem(`{label}: the TAPMS line was written before the next frame`)
		end
		-- The next frame: the Yard View render step writes the line.
		world.fireRenderStep()
		local tapLines = linesWith("[Glowyard] TAPMS ")
		local line = tapLines[#tapLines]
		if #tapLines ~= tapsBefore + 1 or line == nil then
			problem(`{label}: {#tapLines - tapsBefore} TAPMS lines, expected 1`)
		elseif
			not string.find(line, `tile={MIRROR_X},{MIRROR_Y} ms=`, 1, true)
			or not string.find(line, `action={action}`, 1, true)
		then
			problem(`{label}: unexpected TAPMS line: {line}`)
		else
			local ms, rel, frame, down =
				string.match(line, " ms=([%d%.]+) release=([%d%.]+) frame=([%d%.]+) down=([%d%.]+) action=")
			if ms == nil then
				problem(`{label}: the TAPMS line lacks ms, release, frame or down: {line}`)
			end
			table.insert(tapNotes, `{action} ms={ms} release={rel} frame={frame} down={down}`)
		end
		release()
		if mirrorLayout() ~= serverLayout() then
			problem(
				`{label}: after the answer the mirror is {tostring(mirrorLayout())}, the server's {tostring(
					serverLayout()
				)}`
			)
		end
	end
	table.insert(
		notes,
		`tap to redraw: 0 render steps, 0 Heartbeats, 0 waits after the release ({table.concat(tapNotes, ", ")}; Lune os.clock, not a phone)`
	)
	if serverLayout() ~= "m1@3,3;c1@3,5" then
		problem(`after place, flip, flip the server's Layout is {tostring(serverLayout())}, expected m1@3,3;c1@3,5`)
	end

	-- 1b. One tap = one tile: the finger lands on (3,3) and lifts over (4,3). The lit tile, (3,3), is acted on.
	world.holdInvokes = true
	tap(MIRROR_X, MIRROR_Y, MIRROR_X + 1, MIRROR_Y)
	world.fireRenderStep()
	if not string.find(newest("[Glowyard] TAPMS "), `tile={MIRROR_X},{MIRROR_Y} `, 1, true) then
		problem(`a touch that began on (3,3) and lifted over (4,3) acted elsewhere: {newest("[Glowyard] TAPMS ")}`)
	end
	release()
	if serverLayout() ~= "m0@3,3;c1@3,5" then
		problem(
			`a touch from (3,3) lifted over (4,3): the server's Layout is {tostring(serverLayout())}, expected m0@3,3;c1@3,5`
		)
	end
	world.holdInvokes = true
	tap(MIRROR_X, MIRROR_Y)
	world.fireRenderStep()
	release()
	if serverLayout() ~= "m1@3,3;c1@3,5" or mirrorLayout() ~= serverLayout() then
		problem(`after flipping back the server has {tostring(serverLayout())}, the client {tostring(mirrorLayout())}`)
	end
	table.insert(notes, "a touch that drifts from (3,3) to (4,3) before it lifts acts on (3,3)")

	-- 2. The Glow label tracks the server within one second of income. ----------------------------------------
	local rate = serverSession.baseRate
	local first, last = labelGlow(), -1
	local worst = 0
	for _ = 1, GLOW_READS do
		task.wait(GLOW_READ_SECONDS)
		beat()
		local shown, truth = labelGlow(), serverGlow()
		last = shown
		worst = math.max(worst, math.abs(shown - truth))
		if math.abs(shown - truth) > rate + 1e-9 then
			problem(
				`the Glow label shows {shown}, the server has {truth}: more than one second of income ({rate}) apart`
			)
		end
		if glowLabel.Text ~= HudModel.glowText(shown) then
			problem(
				`the Glow label reads "{glowLabel.Text}", HudModel.glowText({shown}) is "{HudModel.glowText(shown)}"`
			)
		end
	end
	if not (rate > 0 and last > first) then
		problem(`the Glow label did not count up at rate {rate}: {first} then {last}`)
	end
	table.insert(notes, `Glow label within {string.format("%.2f", worst)} of the server at rate {rate}/s`)

	-- 3. Buying a crystal. -------------------------------------------------------------------------------------
	local price = Game.price(serverSession, "crystal") or math.huge
	if labelGlow() >= price then
		problem(`cannot test the greyed Crystal button: Glow {labelGlow()} already pays {price}`)
	end
	local acts = actCount()
	world.activate(trayCrystal)
	settle()
	if buildController.tool() ~= "mirror" or actCount() ~= acts then
		problem(
			`a tap on a greyed Tray_crystal changed the tool to {tostring(buildController.tool())} or sent an action`
		)
	end
	if trayCrystal:GetAttribute("Usable") ~= false then
		problem(
			`Tray_crystal is Usable={tostring(trayCrystal:GetAttribute("Usable"))} at Glow {labelGlow()}, price {price}`
		)
	end
	grant(price + 8)
	if trayCrystal:GetAttribute("Usable") ~= true or trayCrystal:GetAttribute("Price") ~= price then
		problem(
			`with Glow {labelGlow()} Tray_crystal is Usable={tostring(trayCrystal:GetAttribute("Usable"))} Price={tostring(
				trayCrystal:GetAttribute("Price")
			)}, expected true and {price}`
		)
	end
	world.activate(trayCrystal)
	settle()
	if buildController.tool() ~= "crystal" then
		problem(`a tap on Tray_crystal left the tool at {tostring(buildController.tool())}`)
	end
	local glowBefore = labelGlow()
	local layoutBefore = serverLayout()
	world.holdInvokes = true
	local tapsBefore = #linesWith("[Glowyard] TAPMS ")
	tap(CRYSTAL_X, CRYSTAL_Y)
	settle()
	if not buildController.purchasePending() then
		problem("BuildController.purchasePending() is false while the crystal purchase waits for the server")
	end
	-- A second quick tap while the first purchase waits must not buy again.
	tap(CRYSTAL_X, CRYSTAL_Y)
	settle()
	world.fireRenderStep()
	local crystalAt = `c1@{CRYSTAL_X},{CRYSTAL_Y}`
	if world.invokesWaiting ~= 1 then
		problem(`the crystal tap sent {world.invokesWaiting} Act calls, expected 1`)
	end
	if string.find(mirrorLayout() or "", crystalAt, 1, true) or serverLayout() ~= layoutBefore then
		problem(
			`S3: before the server answered, the mirror is {tostring(mirrorLayout())} and the server {tostring(
				serverLayout()
			)}; a purchase must not show early`
		)
	end
	if #linesWith("[Glowyard] TAPMS ") ~= tapsBefore then
		problem("the crystal purchase wrote a TAPMS line, but it must not be drawn before the server answers")
	end
	release()
	local bought = newest("[Glowyard] ACT ")
	if not string.find(serverLayout() or "", crystalAt, 1, true) or mirrorLayout() ~= serverLayout() then
		problem(
			`after the answer the server has {tostring(serverLayout())} and the client {tostring(mirrorLayout())}, expected {crystalAt} on both`
		)
	end
	if not string.find(bought, `type=place x={CRYSTAL_X} y={CRYSTAL_Y} ok=true`, 1, true) then
		problem(`unexpected ACT line for the crystal: {bought}`)
	end
	if buildController.tool() ~= "mirror" then
		problem(`after buying the crystal the tool is {tostring(buildController.tool())}, expected mirror again`)
	end
	-- The label keeps counting while the call is answered (about half a second here), so the drop is the price
	-- less a little income; it must also agree with the server again.
	local drop = glowBefore - labelGlow()
	local newRate = serverSession.baseRate
	if drop < price - 2 * newRate or drop > price + 1 then
		problem(`the Glow label went from {glowBefore} to {labelGlow()}, expected a drop of about {price}`)
	end
	if math.abs(labelGlow() - serverGlow()) > newRate + 1e-9 then
		problem(`after the purchase the Glow label shows {labelGlow()}, the server has {serverGlow()}`)
	end
	table.insert(
		notes,
		`crystal bought only after the server agreed (S3), Glow label {string.format("%.2f", glowBefore)} -> {string.format(
			"%.2f",
			labelGlow()
		)}`
	)

	-- 4. Upgrading it. ----------------------------------------------------------------------------------------
	tap(CRYSTAL_X, CRYSTAL_Y)
	beat()
	local sx, sy = buildController.selection()
	local upgradePrice = Game.upgradePrice(serverSession, CRYSTAL_X, CRYSTAL_Y)
	if sx ~= CRYSTAL_X or sy ~= CRYSTAL_Y or not bar.Visible or not upgrade.Visible then
		problem(
			`a tap on the crystal: selection {tostring(sx)},{tostring(sy)}, Bar visible {tostring(bar.Visible)}, Upgrade visible {tostring(
				upgrade.Visible
			)}`
		)
	end
	if upgrade:GetAttribute("Price") ~= upgradePrice or upgrade:GetAttribute("Usable") ~= false then
		problem(
			`Upgrade carries Price={tostring(upgrade:GetAttribute("Price"))} Usable={tostring(
				upgrade:GetAttribute("Usable")
			)}, expected {tostring(upgradePrice)} and false`
		)
	end
	acts = actCount()
	world.activate(upgrade)
	settle()
	if actCount() ~= acts then
		problem("a tap on a greyed Upgrade sent an action")
	end
	grant((upgradePrice or 0) + 5)
	if upgrade:GetAttribute("Usable") ~= true then
		problem(`with Glow {labelGlow()} Upgrade is still not usable (price {tostring(upgradePrice)})`)
	end
	world.holdInvokes = true
	world.activate(upgrade)
	settle()
	-- A second quick tap while the upgrade waits must send nothing, and the button reads as not usable.
	world.activate(upgrade)
	settle()
	world.fireHeartbeat()
	task.wait(0.11)
	world.fireHeartbeat()
	settle()
	if world.invokesWaiting ~= 1 then
		problem(`two quick taps on Upgrade sent {world.invokesWaiting} Act calls, expected 1`)
	end
	if upgrade:GetAttribute("Usable") ~= false then
		problem("Upgrade reads Usable while an upgrade is waiting for the server")
	end
	local tierTwo = `c2@{CRYSTAL_X},{CRYSTAL_Y}`
	if string.find(mirrorLayout() or "", tierTwo, 1, true) then
		problem(`S3: the upgrade showed on the client before the server answered: {tostring(mirrorLayout())}`)
	end
	release()
	if not string.find(serverLayout() or "", tierTwo, 1, true) or mirrorLayout() ~= serverLayout() then
		problem(
			`after the upgrade the server has {tostring(serverLayout())} and the client {tostring(mirrorLayout())}, expected {tierTwo}`
		)
	end
	if not string.find(newest("[Glowyard] ACT "), `type=upgrade x={CRYSTAL_X} y={CRYSTAL_Y} ok=true`, 1, true) then
		problem(`unexpected ACT line for the upgrade: {newest("[Glowyard] ACT ")}`)
	end
	if buildController.purchasePending() then
		problem("BuildController.purchasePending() is still true after the upgrade's data arrived")
	end
	table.insert(
		notes,
		`upgraded to {tierTwo} only after the server agreed; a double tap on Crystal or Upgrade buys once`
	)

	-- 5. Picking it up and putting it back. ----------------------------------------------------------------------
	world.holdInvokes = true
	world.activate(pickUp)
	settle()
	if string.find(mirrorLayout() or "", `@{CRYSTAL_X},{CRYSTAL_Y}`, 1, true) then
		problem(`S1: Pick up was not shown at once: mirror {tostring(mirrorLayout())}`)
	end
	if buildController.tool() ~= "crystal" then
		problem(`after Pick up the tool is {tostring(buildController.tool())}, expected crystal`)
	end
	release()
	if mirrorLayout() ~= serverLayout() or string.find(serverLayout() or "", `@{CRYSTAL_X},{CRYSTAL_Y}`, 1, true) then
		problem(`after Pick up the server has {tostring(serverLayout())} and the client {tostring(mirrorLayout())}`)
	end
	world.holdInvokes = true
	if not tap(CRYSTAL_X, CRYSTAL_Y) then
		problem("placing the crystal back from the bag was not drawn before the server answered (S1)")
	end
	release()
	if not string.find(serverLayout() or "", tierTwo, 1, true) or mirrorLayout() ~= serverLayout() then
		problem(
			`after putting it back the server has {tostring(serverLayout())} and the client {tostring(mirrorLayout())}, expected {tierTwo}`
		)
	end
	if buildController.tool() ~= "mirror" then
		problem(`after putting the crystal back the tool is {tostring(buildController.tool())}, expected mirror`)
	end
	table.insert(notes, "picked up and put back from the bag, drawn at once")
end

world.removePlayer(player)
settle()

for _, line in world.errors do
	problem(`printed: {line}`)
end
for _, line in linesWith("[Glowyard] TAPMS ") do
	print(line)
end
if #problems == 0 then
	print(
		`dryrun3: OK chunk {CHUNK} HUD and taps under the Lune stand-in: {table.concat(notes, "; ")} (not an engine run)`
	)
	process.exit(0)
end
for _, line in world.printed do
	print(line)
end
print(`dryrun3: FAIL problems={#problems}`)
for _, text in problems do
	print(`dryrun3: problem: {text}`)
end
process.exit(1)
