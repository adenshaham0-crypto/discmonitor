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
	print(`[Glowyard] BOOT-OK side=client stage=0 plot={plot.Name} parts={parts}`)
end
