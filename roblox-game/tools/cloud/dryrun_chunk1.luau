--!strict
-- A dry run of both chunk 1 boot scripts under Lune: the server boots, one player joins, the client boots
-- and draws, the player leaves. Usage: lune run tools/cloud/dryrun_chunk1.luau [--golden <golden.json>]
-- tools/cloud/selftest.luau runs it (so tools/verify.sh does). Needs build/game.rbxl and a golden.json from
-- make_golden.luau (default build/cloud/golden.json).
--
-- THIS IS NOT AN ENGINE RUN AND PROVES NOTHING ABOUT ROBLOX. The scripts and modules are the real ones, taken
-- from the place file Rojo built, but they run against tools/cloud/engine_standin.luau: one DataModel shared
-- by the server and the one client, remotes delivered by hand, Heartbeat fired by hand. It catches a nil
-- index, a wrong count or a missing require before an engine run, nothing more.
--
-- Passes when:
--   the server prints "[Glowyard] BOOT-OK side=server stage=1 chunk=1 ..." with base and parts equal to the
--   free plot make_golden computed, and pieces=0 beam=0;
--   the client prints "[Glowyard] BOOT-OK side=client stage=1 chunk=1 plot=Plot1 pieces=P beam=B ..." with P and
--   B equal to the Lune counts for the starter state, and the parts under Plot1.Client.Pieces and
--   Plot1.Client.Beam, counted here, are the same numbers;
--   the client's PIVOT line says match=true;
--   the same `data` sent again redraws nothing and keeps the same Plot1.Client.Pieces; a `data` with a new
--   layout redraws once, and the piece, beam, Waiting_ and BeamEnd_ part counts equal Lune's for that layout;
--   Plot1's attributes name the player while they are in, and are free again after they leave;
--   nothing printed a warning or an error.
-- Prints "dryrun: OK ..." or "dryrun: FAIL ..." and exits 0 or 1.

local fs = require("@lune/fs")
local process = require("@lune/process")
local serde = require("@lune/serde")
local task = require("@lune/task")

local Standin = require("./engine_standin")
local Game = require("../../src/shared/Logic/Game")
local TableUtil = require("../../src/shared/Util/TableUtil")
local YardBlueprint = require("../../src/shared/World/YardBlueprint")

local PLACE = "build/game.rbxl"
local USER_ID = 4242
local USER_NAME = "DryRun"
-- The layout pushed to test the redraw rule: the starter crystal plus a mirror at 3,3.
local REDRAW_LAYOUT = "m1@3,3;c1@3,5"
local redrawNote = "redraw: not tested"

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
local expected = serde.decode("json", fs.readFile(goldenFile)).chunk1
local free = expected.facts.free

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
local serverLine = lineWith("[Glowyard] BOOT-OK side=server stage=1 chunk=1 ")
if serverLine == nil then
	problem("the server printed no chunk 1 BOOT-OK line")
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

local clientLine = lineWith("[Glowyard] BOOT-OK side=client stage=1 chunk=1 ")
if clientLine == nil then
	problem("the client printed no chunk 1 BOOT-OK line")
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
		`dryrun: OK chunk 1 boot under the Lune stand-in: server base={free.baseParts}, client pieces={pieces} beam={beam}; {redrawNote} (not an engine run)`
	)
	process.exit(0)
end
print(`dryrun: FAIL problems={#problems}`)
for _, text in problems do
	print(`dryrun: problem: {text}`)
end
process.exit(1)
