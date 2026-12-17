--!strict
-- Client entry point: the only LocalScript. Boot is staged (D54 item 14): this file starts only what the
-- current stage or chunk has built, and names it here.
--
-- STAGE 1, CHUNK 3 (Yard Toy Contract 4.6) starts StateController, SessionController, YardRenderer and
-- BuildController: every init, then Hud.init(), then every start. The yard's pieces and beam are drawn here, on
-- this device, from the `data` key (chunk 1). BuildController (chunk 2) holds the fixed Yard View camera and turns
-- a tap on a tile into an action sent through SessionController.act. Controls are off through the project file
-- (contract 4.5). The Hud (chunk 3, built with Kit and Theme) shows Glow, the rate, the tray and the
-- selected-piece bar; it is built after the controllers' init and before any start, so it hears their first
-- signals. Not started yet, and not required: FxController and the other UI modules. Their boot order is in the
-- First Playable Contract (Stage 2).
--
-- ROUND TOY R0 (Round Toy Contract 3.12) starts nothing new. After loading ends it prints one ANSWERS line: a smoke
-- check, by name, that the board answers (server only) did not reach this device. It is not a proof; Roblox's rule
-- that ServerScriptService is not replicated is.
--
-- ROUND TOY R1 (Round Toy Contract 3.12) adds RoundController with the controllers (after SessionController: it
-- observes `mode`, `round` and `result`, and BuildController and the HUD read it), and ResultsPanel.init() after
-- Hud.init(). The HUD gains the Play button and the round HUD.
--
-- POLISH PASS 1 (D57, build/polish/spec.md section 8) adds the client-only look-and-feel layer. SoundController
-- inits first, so Kit's sound player is registered before any button exists; ShellController and SceneController
-- follow, then the existing controllers, then Dress, Fx, Onboarding and Transition, then the UI (HoldRing after
-- ResultsPanel). The new controllers start after the existing ones. The first draw also sets the GlowyardDrawn
-- attribute on the local player, which ends the ReplicatedFirst loading screen.

local StateController = require(script.Parent.Controllers.StateController)
local SessionController = require(script.Parent.Controllers.SessionController)
local RoundController = require(script.Parent.Controllers.RoundController)
local YardRenderer = require(script.Parent.Controllers.YardRenderer)
local BuildController = require(script.Parent.Controllers.BuildController)
local Hud = require(script.Parent.UI.Hud)
local ResultsPanel = require(script.Parent.UI.ResultsPanel)
local SceneController = require(script.Parent.Controllers.SceneController)
local DressController = require(script.Parent.Controllers.DressController)
local FxController = require(script.Parent.Controllers.FxController)
local OnboardingController = require(script.Parent.Controllers.OnboardingController)
local SoundController = require(script.Parent.Controllers.SoundController)
local TransitionController = require(script.Parent.Controllers.TransitionController)
local ShellController = require(script.Parent.Controllers.ShellController)
local HoldRing = require(script.Parent.UI.HoldRing)

local Players = game:GetService("Players")

-- The stage and chunk this boot belongs to, in both log lines (Round Toy Contract 3.11). tools/cloud/session.sh reads
-- the same values from golden.json, which make_golden.luau takes from these lines.
local STAGE = "round"
local CHUNK = "P1"

-- If nothing has been drawn after this long, the log says so and what the state shows.
local BOOT_WAIT_SECONDS = 60

SoundController.init()
ShellController.init()
SceneController.init()

StateController.init()
SessionController.init()
RoundController.init()
YardRenderer.init()
BuildController.init()

DressController.init()
FxController.init()
OnboardingController.init()
TransitionController.init()

Hud.init()
ResultsPanel.init()
HoldRing.init()

StateController.start()
SessionController.start()
RoundController.start()
YardRenderer.start()
BuildController.start()

SceneController.start()
DressController.start()
FxController.start()
OnboardingController.start()
TransitionController.start()
SoundController.start()
ShellController.start()

local booted = false

-- Printed once, after the first draw. `pieces` and `beam` count the parts under Client.Pieces and Client.Beam.
-- `pivot` is what GetPivot() shows here: the server set the plot's WorldPivot, which the engine reference tags
-- NotReplicated (Yard Toy Contract 2.6). The drawing does not depend on it; YardRenderer prints a PIVOT line too.
local function boot(plot: Model, pieces: number, beam: number)
	if booted then
		return
	end
	booted = true
	local pivot = plot:GetPivot().Position
	-- "+ 0" turns a negative zero into "0".
	local where = string.format("%g,%g,%g", pivot.X + 0, pivot.Y + 0, pivot.Z + 0)
	-- warn, not print: Roblox keeps only Warning and Error lines in the client and server logs that
	-- tools/cloud/session.sh reads (Observability guide, "Read client logs"; seen on version 7, where print lines were absent).
	warn(
		`[Glowyard] BOOT-OK side=client stage={STAGE} chunk={CHUNK} plot={plot.Name} pieces={pieces} beam={beam} pivot={where}`
	)
	-- The ReplicatedFirst loading screen waits for this attribute (spec 3.5).
	local localPlayer = Players.LocalPlayer
	if localPlayer then
		localPlayer:SetAttribute("GlowyardDrawn", true)
	end
end

local first = YardRenderer.lastDraw()
if first ~= nil then
	boot(first.plot, first.pieces, first.beam)
else
	YardRenderer.drawn:once(boot)
end

task.delay(BOOT_WAIT_SECONDS, function()
	if not booted then
		warn(
			`[Glowyard] BOOT-FAIL side=client stage={STAGE} chunk={CHUNK} reason=no-draw ready={tostring(
				StateController.get("ready")
			)} plot={tostring(StateController.get("plot"))} waited={BOOT_WAIT_SECONDS}`
		)
	end
end)

-- The ANSWERS smoke line (Round Toy Contract R0, 3.12). `visible` is true if ServerScriptService shows any child here,
-- or an instance with the answers' name is found under one of the containers below or the local player. A search
-- that throws gives visible=unknown and names its container. Not all of `game`: a LocalScript searching every
-- service might touch locked instances. The name is only a string this line searches for; nothing here requires it.
local ANSWERS_NAME = "BoardAnswers"
local ANSWERS_CONTAINERS =
	{ "ReplicatedStorage", "ReplicatedFirst", "Workspace", "Lighting", "StarterPlayer", "StarterGui", "ServerStorage" }

task.spawn(function()
	if not game:IsLoaded() then
		game.Loaded:Wait()
	end
	local visible = false
	local unknown: { string } = {}
	local sssOk, sssChildren = pcall(function()
		return #game:GetService("ServerScriptService"):GetChildren()
	end)
	if not sssOk then
		table.insert(unknown, "ServerScriptService")
	elseif sssChildren > 0 then
		visible = true
	end
	local function search(label: string, root: () -> Instance?)
		local ok, found = pcall(function()
			local container = root()
			return if container then container:FindFirstChild(ANSWERS_NAME, true) else nil
		end)
		if not ok then
			table.insert(unknown, label)
		elseif found ~= nil then
			visible = true
		end
	end
	for _, name in ANSWERS_CONTAINERS do
		search(name, function()
			return game:GetService(name)
		end)
	end
	search("LocalPlayer", function()
		return game:GetService("Players").LocalPlayer
	end)
	if not visible and #unknown > 0 then
		warn(`[Glowyard] ANSWERS side=client visible=unknown containers={table.concat(unknown, ",")}`)
	else
		warn(`[Glowyard] ANSWERS side=client visible={tostring(visible)}`)
	end
end)
