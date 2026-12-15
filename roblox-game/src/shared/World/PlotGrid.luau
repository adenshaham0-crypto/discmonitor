--!strict
-- PlotGrid: where the Toy's plots stand, as plain numbers.
--
-- Plots stand in a row along world X, 120 studs apart, unrotated, slab top at Y = 0 (Yard Toy Contract 4.2).
-- The server places them with ToyWorld.origin. The client works the same origin out from the plot's `Index`
-- attribute, because the Model reference tags `WorldPivot` NotReplicated: whether a client's GetPivot() sees
-- the pivot the server set is **unconfirmed** (contract 2.6). ToyWorld.PLOT_SPACING must stay equal to
-- PlotGrid.SPACING.
--
-- Pure: no Roblox types, so it runs under Lune.

local PlotGrid = {}

PlotGrid.SPACING = 120
PlotGrid.MAX_PLOTS = 8

-- True for a whole number from 1 to MAX_PLOTS.
function PlotGrid.isIndex(index: any): boolean
	return type(index) == "number" and index % 1 == 0 and index >= 1 and index <= PlotGrid.MAX_PLOTS
end

-- World position of plot `index`'s origin.
function PlotGrid.origin(index: number): (number, number, number)
	return (index - 1) * PlotGrid.SPACING, 0, 0
end

-- The plot model's name under Workspace.Glowyard.Plots.
function PlotGrid.plotName(index: number): string
	return `Plot{index}`
end

return PlotGrid
