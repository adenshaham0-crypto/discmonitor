--!strict
-- WorldService: builds the public world once at boot and owns the instances in it.
--
-- Responsible for Workspace.Glowyard (the World scenery model, the Beacon model, the Plots folder with
-- Plot1..Plot8, each holding a Base model and a Spawn location) and for the Lighting setup. After boot it
-- only rebuilds a plot's Base and the Beacon's lit parts on request. It decides nothing about the game:
-- geometry comes from WorldGen and YardBlueprint, built through BlueprintBuilder, and who owns a plot is
-- YardService's business.
--
-- Tree and attributes: First Playable Contract, "Public world tree". A plot model's pivot is
-- WorldGen.plotTransform(index), so plot-local studs are YardBlueprint's coordinates.
--
-- SKELETON: signatures are the contract (First Playable Contract, "Server glue"); bodies are not written yet.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local YardGen = require(ReplicatedStorage.Shared.Logic.YardGen)

local WorldService = {}

-- Builds Workspace.Glowyard and the Lighting setup. Every plot starts free: OwnerUserId = 0, OwnerName = "",
-- Layout = "", YardSize = 5, YardSeed = 0 and an empty Base.
function WorldService.init()
	error("not implemented: WorldService.init")
end

-- `index` is 1..WorldGen.PLOT_COUNT.
function WorldService.plot(index: number): Model
	error("not implemented: WorldService.plot")
end

-- All plots, in index order.
function WorldService.plots(): { Model }
	error("not implemented: WorldService.plots")
end

function WorldService.beacon(): Model
	error("not implemented: WorldService.beacon")
end

-- Replaces the plot's Base (slab, tiles, rocks, geodes, Sunseed) for a yard of `size`. nil terrain leaves
-- the Base empty, which is how a free plot looks.
function WorldService.rebuildBase(plot: Model, size: number, terrain: YardGen.Terrain?)
	error("not implemented: WorldService.rebuildBase")
end

-- Writes the Beacon's Charges / Needed / AuroraEnds attributes and rebuilds the lit part of the tower.
function WorldService.setBeacon(charges: number, needed: number, auroraEnds: number)
	error("not implemented: WorldService.setBeacon")
end

return WorldService
