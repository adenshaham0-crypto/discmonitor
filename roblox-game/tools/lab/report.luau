--!strict
-- Runs the solver over many yards and prints a table per rule variant.
--   lune run tools/lab/report.luau [seedsPerSize] [variant ...]
local process = require("@lune/process")
local Balance = require("../../src/shared/Config/Balance")
local Solver = require("./Solver")
local TableUtil = require("../../src/shared/Util/TableUtil")
local YardGen = require("../../src/shared/Logic/YardGen")

type Variant = { name: string, note: string, rules: { [string]: number }, caps: ((n: number) -> Balance.Caps)? }

local VARIANTS: { Variant } = {
	{ name = "current", note = "rules as configured in Balance", rules = {} },
	{ name = "geode6", note = "geode pays 6x a crystal (one tier above)", rules = { geodeMult = 6 } },
	{ name = "geode2", note = "geode pays 2x a crystal", rules = { geodeMult = 2 } },
	{ name = "geode3", note = "geode pays 3x a crystal", rules = { geodeMult = 3 } },
	{ name = "norunup", note = "no run-up bonus", rules = { runup = 0 } },
	{ name = "runup6", note = "run-up 6% per tile", rules = { runup = 0.06 } },
	{ name = "cross15", note = "crossed crystals pay x1.5 on top", rules = { crossMult = 1.5 } },
	{ name = "lens125", note = "lens x1.25", rules = { lensMult = 1.25 } },
}

local seedsPerSize = tonumber(process.args[1]) or 6
local wanted: { [string]: boolean } = {}
for index = 2, #process.args do
	wanted[process.args[index]] = true
end
if next(wanted) == nil then
	wanted.current = true
end

local function fmt(value: number): string
	return string.format("%.1f", value)
end

for _, variant in VARIANTS do
	if not wanted[variant.name] then
		continue
	end
	local rules = TableUtil.deepCopy(Balance.beam) :: any
	for key, value in variant.rules do
		rules[key] = value
	end
	print(`\n### {variant.name} — {variant.note}\n`)
	print(
		"| Yard | Best (min-max) | Line | 300 tries | 3,000 tries | Mirrors | Crystals lit | Crossed | Prisms | Lenses | Geode share | Reach |"
	)
	print("|---|---|---|---|---|---|---|---|---|---|---|---|")
	for n = Balance.START_YARD, Balance.MAX_YARD do
		local sum: { [string]: number } = {}
		local low, high = math.huge, 0
		local function add(key: string, value: number)
			sum[key] = (sum[key] or 0) + value
		end
		for seed = 1, seedsPerSize do
			local terrain = YardGen.generate(seed * 101 + n)
			local problem = Solver.problem(n, terrain, 1, rules)
			problem.caps = TableUtil.deepCopy(problem.caps) :: Balance.Caps
			problem.caps.tunnel = 0
			local iterations = if n <= 7 then 60000 else 150000
			local best = Solver.anneal(problem, { iterations = iterations, restarts = 3, seed = seed })
			local stats = Solver.stats(problem, best)
			low = math.min(low, best.factor)
			high = math.max(high, best.factor)
			add("best", best.factor)
			add("line", Solver.straightLine(problem).factor)
			add("c300", Solver.climb(problem, 300, seed).factor)
			add("c3000", Solver.climb(problem, 3000, seed).factor)
			add("mirrors", stats.mirrors)
			add("lit", stats.crystalsLit)
			add("crossed", stats.crossLit)
			add("prisms", stats.prisms)
			add("lenses", stats.lenses)
			add("geode", stats.geodeShare)
			add("reach", stats.reach)
		end
		local function mean(key: string): number
			return (sum[key] or 0) / seedsPerSize
		end
		local caps = Balance.caps[n]
		print(
			`| {n}x{n} | {fmt(mean("best"))} ({fmt(low)}-{fmt(high)}) | {fmt(mean("line"))} | {fmt(mean("c300"))} | {fmt(
				mean("c3000")
			)} | {fmt(mean("mirrors"))}/{caps.mirror} | {fmt(mean("lit"))}/{caps.crystal} | {fmt(mean("crossed"))} | {fmt(
				mean("prisms")
			)}/{caps.prism} | {fmt(mean("lenses"))}/{caps.lens} | {string.format("%.0f%%", mean("geode") * 100)} | {fmt(
				mean("reach")
			)} |`
		)
	end
end
