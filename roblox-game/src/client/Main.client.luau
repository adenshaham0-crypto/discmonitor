--!strict
-- Client entry point: the only LocalScript. Boot is staged (D54 item 14): this file starts only what the
-- current stage or chunk has built, and names it here.
--
-- STAGE 1, CHUNK 1 (Yard Toy Contract 4.6) starts StateController, SessionController and YardRenderer: every
-- init, then every start. The yard's pieces and beam are drawn here, on this device, from the `data` key.
-- Not started yet, and not required: BuildController (chunk 2), Hud and Kit (chunk 3), FxController and the
-- other UI modules. Their boot order is in the First Playable Contract (Stage 2).

local StateController = require(script.Parent.Controllers.StateController)
local SessionController = require(script.Parent.Controllers.SessionController)
local YardRenderer = require(script.Parent.Controllers.YardRenderer)

-- If nothing has been drawn after this long, the log says so and what the state shows.
local BOOT_WAIT_SECONDS = 60

StateController.init()
SessionController.init()
YardRenderer.init()

StateController.start()
SessionController.start()
YardRenderer.start()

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
	warn(`[Glowyard] BOOT-OK side=client stage=1 chunk=1 plot={plot.Name} pieces={pieces} beam={beam} pivot={where}`)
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
			`[Glowyard] BOOT-FAIL side=client stage=1 chunk=1 reason=no-draw ready={tostring(
				StateController.get("ready")
			)} plot={tostring(StateController.get("plot"))} waited={BOOT_WAIT_SECONDS}`
		)
	end
end)
