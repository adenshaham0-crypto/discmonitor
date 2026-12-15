--!strict
-- Client entry point: the only LocalScript. Boot is staged (D54 item 14): this file starts only what the
-- current stage has built, and names it here.
--
-- STAGE 0 - Engine smoke starts nothing. It waits for the yard the server built and reports what arrived.
-- Not started yet, and not required: StateController, SessionController, YardRenderer, BuildController,
-- FxController and every UI module. Their boot order is in the First Playable Contract.

local Workspace = game:GetService("Workspace")

local function findPlot(): Instance?
	local root = Workspace:WaitForChild("Glowyard", 30)
	local plots = root and root:WaitForChild("Plots", 10)
	return plots and plots:WaitForChild("Plot1", 10)
end

local plot = findPlot()
if plot == nil then
	warn("[Glowyard] BOOT-FAIL side=client stage=0 reason=no-plot")
else
	local parts = 0
	for _, item in plot:GetDescendants() do
		if item:IsA("BasePart") then
			parts += 1
		end
	end
	-- The server set the plot's WorldPivot to (0, 0, 0). The engine reference tags Model.WorldPivot
	-- NotReplicated, so this line reports what the client actually sees (Yard Toy Contract 2.6). "+ 0"
	-- turns a negative zero into "0".
	local pivot = if plot:IsA("Model") then plot:GetPivot().Position else Vector3.zero
	local where = string.format("%g,%g,%g", pivot.X + 0, pivot.Y + 0, pivot.Z + 0)
	print(`[Glowyard] BOOT-OK side=client stage=0 plot={plot.Name} parts={parts} pivot={where}`)
end
