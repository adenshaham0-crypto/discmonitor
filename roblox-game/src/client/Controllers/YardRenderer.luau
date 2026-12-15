--!strict
-- YardRenderer: draws the pieces, the beam and the star of every plot from that plot's public attributes.
--
-- Responsible for each plot's local, non-replicated folder (Workspace.Glowyard.Plots.PlotN.Client). The
-- server builds the collidable Base; everything a layout adds is drawn here, on each client, from the same
-- pure functions (Layout.decode, YardGen, BeamSim, YardBlueprint through BlueprintBuilder). It reads
-- attributes only, so every yard is drawn the same way whether or not it is the local player's.
--
-- SKELETON: signatures are the contract (First Playable Contract, "Client glue"); bodies are not written yet.

local YardRenderer = {}

function YardRenderer.init()
	error("not implemented: YardRenderer.init")
end

-- Watches Workspace.Glowyard.Plots and rebuilds a plot's Client folder when its Layout, YardSize, YardSeed or
-- Star* attributes change.
function YardRenderer.start()
	error("not implemented: YardRenderer.start")
end

-- World position of the centre of tile (x, y) on the slab top of `plot`: the plot's pivot applied to
-- YardBlueprint.tileCenter(x, y).
function YardRenderer.tileToWorld(plot: Model, x: number, y: number): Vector3
	error("not implemented: YardRenderer.tileToWorld")
end

return YardRenderer
