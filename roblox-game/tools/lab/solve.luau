--!strict
-- Solves one yard and prints the layout.
--   lune run tools/lab/solve.luau [seed|starter] [size] [iterations] [restarts] [tunnels]
local process = require("@lune/process")
local Solver = require("./Solver")
local YardGen = require("../../src/shared/Logic/YardGen")
local Balance = require("../../src/shared/Config/Balance")
local Layout = require("../../src/shared/Logic/Layout")

local which = process.args[1] or "starter"
local size = tonumber(process.args[2]) or 5
local iterations = tonumber(process.args[3]) or 40000
local restarts = tonumber(process.args[4]) or 3
local terrain = if which == "starter" then YardGen.starter() else YardGen.generate(tonumber(which) or 1)
local caps = Balance.caps[size]
local problem = Solver.problem(size, terrain, 1, nil, process.args[5] == "tunnels")

local started = os.clock()
local best = Solver.anneal(problem, { iterations = iterations, restarts = restarts })
local elapsed = os.clock() - started
local stats = Solver.stats(problem, best)
local line = Solver.straightLine(problem)

print(`yard {which} {size}x{size}: best factor {string.format("%.2f", best.factor)}`)
print(
	`  straight line {string.format("%.2f", line.factor)}, climb(300) {string.format(
		"%.2f",
		Solver.climb(problem, 300).factor
	)}, climb(3000) {string.format("%.2f", Solver.climb(problem, 3000).factor)}`
)
print(
	`  mirrors {stats.mirrors}/{caps.mirror} (touched {stats.turns}), crystals {stats.crystals}/{caps.crystal}`
		.. ` (lit {stats.crystalsLit}, crossed {stats.crossLit}), prisms {stats.prisms}, lenses {stats.lenses}, tunnels {stats.tunnels}`
)
print(
	`  geodes lit {stats.geodesLit}, geode share {string.format("%.0f%%", stats.geodeShare * 100)}, reach {stats.reach}`
)
print(Solver.render(problem, best))
print(Layout.encode(best.pieces))
print(string.format("  %.1fs, %.0f traces/s", elapsed, iterations * restarts / elapsed))
