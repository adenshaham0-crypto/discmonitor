--!strict
-- WorldGen: the shared world as plain Blueprint data, and where each yard sits in it.
--
-- Responsible for the static scenery (sea, plaza ring, bridges, the dark Beacon tower), the lit part of the
-- tower for a charge level, the position and facing of each of the eight plots, and the plot-local point a
-- character spawns at. Pure, so the same data is built by WorldService (through BlueprintBuilder), rendered by
-- tools/preview.luau and pinned by a spec.
--
-- Coordinates: world studs. A plot's transform is the pivot of its model, i.e. the yard origin that
-- YardBlueprint works in (tile grid's local 0,0,0, slab top at local Y = 0).
--
-- SKELETON: signatures are the contract (First Playable Contract, "Pure"); bodies are not written yet.

local Blueprint = require("../Logic/Blueprint")

local WorldGen = {}

-- World position of a plot's origin and its rotation about Y in degrees.
export type Transform = { x: number, y: number, z: number, yaw: number }
export type Point = { x: number, y: number, z: number }

WorldGen.PLOT_COUNT = 8

-- `index` is 1..PLOT_COUNT. The yard is turned so that its porch faces the Beacon.
function WorldGen.plotTransform(index: number): Transform
	error("not implemented: WorldGen.plotTransform")
end

-- Sea, plaza ring, bridges and the Beacon tower with nothing lit.
function WorldGen.scenery(): Blueprint.Blueprint
	error("not implemented: WorldGen.scenery")
end

-- The lit parts of the tower for a charge level: `fraction` is Charges / Needed in 0..1.
function WorldGen.beaconLights(fraction: number, aurora: boolean): Blueprint.Blueprint
	error("not implemented: WorldGen.beaconLights")
end

-- Where a character stands after spawning on a yard of `size`: plot-local studs, on the porch.
function WorldGen.spawnPoint(size: number): Point
	error("not implemented: WorldGen.spawnPoint")
end

return WorldGen
