--!strict
-- A dry run of Round Toy R1 under Lune: both boot scripts, one player, a whole round through the HUD.
-- Usage: lune run tools/cloud/dryrun_round1.luau [--golden <golden.json>]
-- tools/cloud/selftest.luau runs it (so tools/verify.sh does). Needs build/game.rbxl and a golden.json.
--
-- THIS IS NOT AN ENGINE RUN AND PROVES NOTHING ABOUT ROBLOX. The scripts and modules are the real ones from the place
-- file Rojo built, run against tools/cloud/engine_standin.luau: one DataModel shared by the server and the one client,
-- remotes delivered by hand, Heartbeat and render steps fired by hand, a button tap is world.activate(button), and
-- world.skip moves server time and os.time() forward without waiting. How the round looks and feels on a phone, and
-- the real clocks, are for the phone run (C1).
--
-- Passes when (Round Toy Contract R1, dryrun_round1):
--   both BOOT-OK lines say chunk=<golden boot.chunk>; PlayerGui holds the Hud and Results ScreenGuis with every R1 name;
--   the player places one mirror and then does nothing: Play is hidden at 30 s (34.5 Glow) and shows at 40 s without
--   another action (lifetime Glow moves with the Glow clock, not with `data`). Its Pulse (pass 2, D59, build/pass2/
--   spec.md 6.2 item 13b): after waiting up to 1.5 s of real time for the client's first CUE line, either the Pulse is
--   on and the client printed no CUE line (a build without P4's teaching), or the Pulse is off and the last CUE id is
--   a walk id, buy_crystal or crossing (P4 holds the pulse while the yard walk is in progress, 3.4.4);
--   Play starts a round: a START line; mode round; the client's mirror is the board's (its terrain is Round.terrain
--   of the board: rocks where it puts them) and the server's Base was rebuilt for it; the countdown shows 3 and the
--   timer 2:00; Glow, Rate and Play are hidden; the tray shows the bag (5 mirrors, 4 crystals); a tap on the board in
--   the countdown sends nothing;
--   after the countdown, taps through the camera place the board's answer (crystals from Tray_crystal, then mirrors,
--   flipped where the answer says): every edit is a ROUND act line with ok=true, the Points label follows the mirror,
--   Score's Best reaches 1000; with the bag empty a tap on a free tile sends nothing and flashes the tray (no buy);
--   Done ends the round: an END line with points 1000 and medal sun; the results panel shows Sun and 1000; the round
--   HUD hides;
--   Home sent in the middle of a server second (x.5): a HOME line whose paid equals the rate times away (to 0.01);
--   mode home; the yard's layout is back; Glow shows, and sampled every frame for 3 s it never goes down and stays
--   within one second of income of the server; Play shows and no longer pulses;
--   nothing printed a warning or an error other than the BOOT-OK, PIVOT, ACT, TAPMS, ANSWERS and ROUND lines (and the
--   lines engine_standin.luau whitelists for pass 2, CUE among them).
-- Prints "dryrun-r1: OK ..." or "dryrun-r1: FAIL ..." and exits 0 or 1.

local fs = require("@lune/fs")
local process = require("@lune/process")
local serde = require("@lune/serde")
local task = require("@lune/task")

local roblox = require("@lune/roblox")

local Standin = require("./engine_standin")
local Kit = require("./tasks/kit")
local BeamSim = require("../../src/shared/Logic/BeamSim")
local BoardAnswers = require("../../src/server/Data/BoardAnswers")
local Game = require("../../src/shared/Logic/Game")
local Layout = require("../../src/shared/Logic/Layout")
local PlotGrid = require("../../src/shared/World/PlotGrid")
local Round = require("../../src/shared/Logic/Round")
local YardBlueprint = require("../../src/shared/World/YardBlueprint")
local YardView = require("../../src/shared/World/YardView")

local PLACE = "build/game.rbxl"
-- How long the Play check waits, in real seconds, for the client's first CUE line (6.2 item 13b).
local CUE_WAIT_SECONDS = 1.5
-- The CUE ids of the yard walk (build/pass2/spec.md 3.4.2): Play's Pulse waits while one of them is shown.
local WALK_CUE_IDS = { buy_crystal = true, crossing = true }
local USER_ID = 5151
local USER_NAME = "DryRunR1"

local goldenFile = "build/cloud/golden.json"
local argIndex = 1
while argIndex <= #process.args do
	local arg = process.args[argIndex]
	if arg == "--golden" then
		argIndex += 1
		goldenFile = process.args[argIndex] or ""
	else
		print(`dryrun-r1: unexpected argument {arg}`)
		process.exit(2)
	end
	argIndex += 1
end
for _, file in { PLACE, goldenFile } do
	if not fs.isFile(file) then
		print(`dryrun-r1: {file} is missing: run tools/verify.sh, or make_golden.luau for golden.json`)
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

-- Heartbeat, the state reaching the client, then Heartbeat again so the HUD (which refreshes at most every 0.1 s)
-- shows it.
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
local roundController = client.require(controllers.RoundController)
local buildController = client.require(controllers.BuildController)
local services = dataModel:GetService("ServerScriptService").Server.Services
local yardService = server.require(services.YardService)
local plot = dataModel:GetService("Workspace").Glowyard.Plots:FindFirstChild("Plot1")
local camera = dataModel:GetService("Workspace").CurrentCamera
local slot = yardService.slot(player)

-- The UI ------------------------------------------------------------------------------------------------------

local want = Kit.ROUND1.hud
local playerGui = player:FindFirstChild("PlayerGui")
local named: { [string]: any } = {}
for _, screenName in { "Hud", "Results" } do
	local screen = playerGui and playerGui:FindFirstChild(screenName)
	if screen == nil then
		problem(`PlayerGui has no ScreenGui named {screenName}`)
		continue
	end
	for _, item in screen:GetDescendants() do
		if table.find((want :: any)[screenName], item.Name) or item.Name == "Glow" or item.Name == "Rate" then
			named[item.Name] = item
		end
	end
	for _, name in (want :: any)[screenName] do
		if named[name] == nil then
			problem(`{screenName} has nothing named {name}`)
		end
	end
end

local function visible(item: any): boolean
	-- Visible all the way up to the ScreenGui.
	local at = item
	while at ~= nil and not at:IsA("ScreenGui") do
		if at:IsA("GuiObject") and not at.Visible then
			return false
		end
		at = at.Parent
	end
	return at ~= nil
end

-- Taps ------------------------------------------------------------------------------------------------------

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

-- A touch on tile (x, y), then the answer and the next state.
local function tap(x: number, y: number)
	world.fireRenderStep()
	local input = { UserInputType = roblox.Enum.UserInputType.Touch, Position = tilePosition(x, y) }
	world.inputBegan:Fire(input, false)
	world.inputEnded:Fire(input, false)
	settle()
	beat()
end

local function count(text: string): number
	return #linesWith(text)
end
local function newest(text: string): string
	local lines = linesWith(text)
	return lines[#lines] or ""
end

-- The id of the client's newest `[Glowyard] CUE id=<id> ...` line, or nil when the client has printed none.
local function lastCueId(): string?
	local found: string? = nil
	for _, line in world.printed do
		if string.sub(line, 1, 8) == "client: " and string.find(line, "[Glowyard] CUE ", 1, true) then
			found = string.match(line, "%[Glowyard%] CUE id=(%S+)") or ""
		end
	end
	return found
end

local function serverGlow(): number
	if slot == nil then
		return -1
	end
	Game.settle(slot.session, world.osTime())
	return slot.session.data.glow
end

local function attr(item: any, name: string): any
	return if item ~= nil then item:GetAttribute(name) else nil
end

if plot == nil or slot == nil or camera == nil or named.Play == nil or named.Glow == nil then
	problem("cannot run the R1 steps: no Plot1, no slot, no camera, or no Play or Glow on the HUD")
else
	world.fireRenderStep()

	-- 1. One mirror, then nothing: Play shows at 40 lifetime Glow. ----------------------------------------------
	tap(3, 3)
	if plot:GetAttribute("Layout") ~= "m1@3,3;c1@3,5" then
		problem(`the first mirror gave Layout {tostring(plot:GetAttribute("Layout"))}, expected m1@3,3;c1@3,5`)
	end
	local dataWrites = count("[Glowyard] ACT ")
	if visible(named.Play) then
		problem("Play shows before the yard has earned anything")
	end
	for _ = 1, 6 do
		world.skip(5)
		beat()
	end
	if visible(named.Play) then
		problem(`Play shows at 30 s idle (lifetime Glow {sessionController.lifetimeGlow()}), before 40`)
	end
	for _ = 1, 2 do
		world.skip(5)
		beat()
	end
	-- Pass 2 (6.2 item 13b): wait up to CUE_WAIT_SECONDS of real time for the client's first CUE line, then one more
	-- beat so the HUD shows the pulse that came with it. The lead requires the second form at step 6 (6.3 e).
	local cueFrom = os.clock()
	while lastCueId() == nil and os.clock() - cueFrom < CUE_WAIT_SECONDS do
		beat()
	end
	if lastCueId() ~= nil then
		beat()
	end
	if not visible(named.Play) then
		problem(`Play does not show after 40 s idle (lifetime Glow {sessionController.lifetimeGlow()})`)
	end
	if count("[Glowyard] ACT ") ~= dataWrites then
		problem("an action was sent while the player sat idle")
	end
	local pulse = named.Play:FindFirstChild("Pulse")
	local cueId = lastCueId()
	if pulse == nil then
		problem("Play has no Pulse")
	elseif cueId == nil then
		if pulse.Enabled ~= true then
			problem("Play does not pulse before the first round (the client printed no CUE line)")
		end
	elseif pulse.Enabled ~= false or not WALK_CUE_IDS[cueId] then
		problem(
			`Play's Pulse is {tostring(pulse.Enabled)} with the last CUE id {cueId}: expected it off with a walk cue (buy_crystal or crossing), or on with no CUE line`
		)
	end
	table.insert(
		notes,
		if cueId == nil then "Play pulses (no CUE line)" else `Play's Pulse waits for the walk (last CUE id {cueId})`
	)
	table.insert(
		notes,
		`Play shows after 40 s idle with no other action (lifetime Glow {math.floor(sessionController.lifetimeGlow())})`
	)

	-- 2. Play: the countdown on the board. -------------------------------------------------------------------
	local yardLayout = plot:GetAttribute("Layout")
	world.activate(named.Play)
	settle()
	beat()
	if count("[Glowyard] ROUND event=start ") ~= 1 then
		problem(`Play gave {count("[Glowyard] ROUND event=start ")} START lines, expected 1`)
	end
	local board = roundController.board()
	local mirror = sessionController.session()
	if roundController.mode() ~= "round" or board == nil or mirror == nil then
		problem(`after Play the mode is {roundController.mode()} and the board is {tostring(board and board.id)}`)
	else
		local terrain = Round.terrain(board)
		local rocksOk = true
		for key in terrain.rocks do
			if not mirror.terrain.rocks[key] then
				rocksOk = false
			end
		end
		for key in mirror.terrain.rocks do
			if not terrain.rocks[key] then
				rocksOk = false
			end
		end
		if not rocksOk or mirror.data.yardSeed ~= board.seed then
			problem(`the client's mirror is not on board {board.id}'s terrain`)
		end
		if plot:GetAttribute("BoardId") ~= board.id or plot:GetAttribute("Mode") ~= "round" then
			problem(
				`the plot says Mode {tostring(plot:GetAttribute("Mode"))} BoardId {tostring(
					plot:GetAttribute("BoardId")
				)}`
			)
		end
		local base = plot:FindFirstChild("Base")
		local baseParts = 0
		if base ~= nil then
			for _, item in base:GetDescendants() do
				if item:IsA("BasePart") then
					baseParts += 1
				end
			end
		end
		local wantParts = #YardBlueprint.base(5, terrain).parts
		if baseParts ~= wantParts then
			problem(`the server's Base has {baseParts} parts, the board's blueprint {wantParts}`)
		end
		if attr(named.Countdown, "Count") ~= 3 or not visible(named.Countdown) then
			problem(`the countdown shows {tostring(attr(named.Countdown, "Count"))}, expected 3`)
		end
		if named.Timer.Text ~= "2:00" then
			problem(`the timer reads {named.Timer.Text} in the countdown, expected 2:00`)
		end
		if visible(named.Glow) or visible(named.Rate) or visible(named.Play) then
			problem("Glow, Rate or Play still shows in round mode")
		end
		if attr(named.Tray_mirror, "InBag") ~= 5 or attr(named.Tray_crystal, "InBag") ~= 4 then
			problem(
				`the tray shows {tostring(attr(named.Tray_mirror, "InBag"))} mirrors and {tostring(
					attr(named.Tray_crystal, "InBag")
				)} crystals, expected 5 and 4`
			)
		end
		-- A tap in the countdown sends nothing.
		local acts = count("[Glowyard] ROUND event=act ")
		tap(1, 1)
		if count("[Glowyard] ROUND event=act ") ~= acts then
			problem("a tap during the countdown sent an action")
		end
		table.insert(notes, `Play: board {board.id} in a 3-2-1, terrain and Base are the board's`)

		-- 3. Live: place the answer through taps. ---------------------------------------------------------------
		world.skip(3)
		beat()
		if visible(named.Countdown) then
			problem("the countdown still shows after 3 s")
		end
		local answer = BoardAnswers.byId[board.id]
		local pieces = Layout.decode(answer.layout) or {}
		local keys: { number } = {}
		for key in pieces do
			table.insert(keys, key)
		end
		table.sort(keys)
		local accepted = 0
		local function place(kind: string)
			for _, key in keys do
				local piece = pieces[key]
				if piece.kind ~= kind then
					continue
				end
				local x, y = BeamSim.xy(key)
				if kind == "crystal" and buildController.tool() ~= "crystal" then
					world.activate(named.Tray_crystal)
					settle()
				end
				tap(x, y)
				local placed = sessionController.session()
				local now = placed and placed.pieces[key]
				if now ~= nil and kind == "mirror" and now.o ~= piece.o then
					tap(x, y)
				end
				accepted += 1
			end
		end
		place("crystal")
		place("mirror")
		local points = attr(named.Score, "Points")
		local best = attr(named.Score, "Best")
		if plot:GetAttribute("Layout") ~= answer.layout then
			problem(
				`after the taps the server's Layout is {tostring(plot:GetAttribute("Layout"))}, the answer {answer.layout}`
			)
		end
		if best ~= 1000 or points ~= 1000 or attr(named.Points, "Points") ~= 1000 then
			problem(`after the answer: Points {tostring(points)}, Best {tostring(best)}, expected 1000`)
		end
		local okLines = 0
		for _, line in linesWith("[Glowyard] ROUND event=act ") do
			if string.find(line, " ok=true ", 1, true) then
				okLines += 1
			end
		end
		if okLines < accepted then
			problem(`{okLines} accepted ROUND act lines for {accepted} pieces`)
		end
		-- The bag is empty: a tap on a free tile sends nothing (no buy in a round).
		local acts2 = count("[Glowyard] ROUND event=act ")
		local session = sessionController.session()
		local freeX, freeY = 0, 0
		if session ~= nil then
			for y = 1, 5 do
				for x = 1, 5 do
					if
						freeX == 0
						and session.pieces[BeamSim.key(x, y)] == nil
						and not session.terrain.rocks[BeamSim.key(x, y)]
					then
						freeX, freeY = x, y
					end
				end
			end
		end
		if freeX > 0 then
			tap(freeX, freeY)
			if count("[Glowyard] ROUND event=act ") ~= acts2 then
				problem("a tap with an empty bag sent an action")
			end
		end
		table.insert(notes, `{accepted} pieces placed by taps, Best 1000, an empty bag sends nothing`)

		-- 4. Done. ------------------------------------------------------------------------------------------------
		world.activate(named.Done)
		settle()
		beat()
		local ending = newest("[Glowyard] ROUND event=end ")
		if
			not string.find(ending, " points=1000 medal=sun ", 1, true) or not string.find(ending, " by=done ", 1, true)
		then
			problem(`the END line is {ending}`)
		end
		if
			not visible(named.Medal)
			or attr(named.Medal, "Medal") ~= "sun"
			or attr(named.ResultPoints, "Points") ~= 1000
		then
			problem(
				`the results panel shows {tostring(attr(named.Medal, "Medal"))} {tostring(
					attr(named.ResultPoints, "Points")
				)}, visible={visible(named.Medal)}`
			)
		end
		if visible(named.Timer) or visible(named.Done) or visible(named.Score) then
			problem("the round HUD still shows with the results")
		end

		-- 5. Home in the middle of a server second, then the Glow label. ------------------------------------------
		local workspace = dataModel:GetService("Workspace")
		for _ = 1, 200 do
			local t = workspace:GetServerTimeNow()
			local fraction = t - math.floor(t)
			if fraction >= 0.45 and fraction <= 0.55 then
				break
			end
			task.wait(0.01)
		end
		local sentAt = workspace:GetServerTimeNow()
		world.activate(named.Home)
		settle()
		beat()
		local homeLine = newest("[Glowyard] ROUND event=home ")
		local away, paid = string.match(homeLine, " away=(%d+) paid=(%S+) ")
		local rate = slot.session.baseRate
		if away == nil or math.abs((tonumber(paid) or -1) - rate * (tonumber(away) or 0)) > 0.01 then
			problem(`the HOME line is {homeLine}, at rate {rate}`)
		end
		if roundController.mode() ~= "home" or plot:GetAttribute("Layout") ~= yardLayout then
			problem(`after Home: mode {roundController.mode()}, Layout {tostring(plot:GetAttribute("Layout"))}`)
		end
		if visible(named.Medal) or not visible(named.Glow) or not visible(named.Play) then
			problem("after Home the results panel shows, or Glow or Play is hidden")
		end
		if pulse ~= nil and pulse.Enabled then
			problem("Play still pulses after the first round")
		end
		local previous = -math.huge
		local worst, samples, fell = 0, 0, 0
		local started = os.clock()
		while os.clock() - started < 3 do
			world.fireHeartbeat()
			task.wait(0.03)
			world.fireHeartbeat()
			local shown = attr(named.Glow, "Glow")
			if type(shown) == "number" then
				samples += 1
				if shown < previous - 1e-9 then
					fell += 1
				end
				previous = shown
				worst = math.max(worst, math.abs(shown - serverGlow()))
			end
		end
		if fell > 0 then
			problem(`the Glow label went down {fell} times in 3 s after Home`)
		end
		if worst > rate + 1e-9 then
			problem(`the Glow label was {worst} away from the server, more than one second of income ({rate})`)
		end
		table.insert(
			notes,
			`Home at server time {string.format("%.2f", sentAt % 1)} past a second: paid {paid} for {away} s; Glow label never fell in {samples} samples, within {string.format(
				"%.2f",
				worst
			)} of the server`
		)
	end
end

for _, line in world.errors do
	problem(`unexpected output: {line}`)
end

if #problems > 0 then
	print(`dryrun-r1: FAIL chunk {CHUNK} round under the Lune stand-in (not an engine run)`)
	for _, text in problems do
		print(`  - {text}`)
	end
	process.exit(1)
end
print(`dryrun-r1: OK chunk {CHUNK} round under the Lune stand-in: {table.concat(notes, "; ")} (not an engine run)`)
