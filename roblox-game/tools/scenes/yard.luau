--!strict
-- A solved yard for tools/preview.luau. The yard is chosen by the YARD environment variable:
--   YARD="starter 5"  (default)  or  YARD="<seed> <size> [tier]"
local process = require("@lune/process")
local BeamSim = require("../../src/shared/Logic/BeamSim")
local Blueprint = require("../../src/shared/Logic/Blueprint")
local Layout = require("../../src/shared/Logic/Layout")
local Rng = require("../../src/shared/Util/Rng")
local Solver = require("../lab/Solver")
local YardBlueprint = require("../../src/shared/World/YardBlueprint")
local YardGen = require("../../src/shared/Logic/YardGen")

return function(): Blueprint.Blueprint
	local parts = string.split(process.env.YARD or "starter 5", " ")
	local size = tonumber(parts[2]) or 5
	local tier = tonumber(parts[3]) or 3
	local terrain = if parts[1] == "starter" then YardGen.starter() else YardGen.generate(tonumber(parts[1]) or 1)

	local best = Solver.anneal(Solver.problem(size, terrain, tier), { iterations = 60000, restarts = 2 })
	-- Mix the tiers a little so the picture shows the colour ramp, as a real yard would.
	local rng = Rng.new(size * 31 + tier)
	for _, piece in best.pieces do
		if piece.kind == "crystal" then
			piece.tier = math.max(1, tier + rng:nextInt(-2, 2))
		end
	end
	local result = BeamSim.trace(Layout.toGrid(size, terrain, best.pieces))
	return YardBlueprint.build(size, terrain, best.pieces, result)
end
