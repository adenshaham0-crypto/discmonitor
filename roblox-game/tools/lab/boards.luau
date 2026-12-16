--!strict
-- boards: builds the round board pool offline (Round Toy Contract 3.6) and writes
--   src/shared/Config/BoardPool.luau    (public: id, options, par as a number, Bronze and Silver lines, difficulty)
--   src/server/Data/BoardAnswers.luau   (server only: the par layout, search facts, bot results)
--
--   lune run tools/lab/boards.luau [--recipe tight5|classic5|all] [--count 60] [--candidates 120]
--   lune run tools/lab/boards.luau --recipe tight5 --from 1 --to 30 --part build/boards/tight5-1.json
--   lune run tools/lab/boards.luau --merge <part> [<part> ...] [--count 60]
--   lune run tools/lab/boards.luau --selftest      the six pinned candidates of the contract (R0)
--   lune run tools/lab/boards.luau --check         re-trace every stored par layout; exit 1 on any difference
--
-- Deterministic: the same arguments give byte-identical files, however the work was split into parts. No clock, no
-- math.random and no table iteration order reaches an output or a decision. Numbers that must read back bit for bit
-- (par, rates, shares) are written in the shortest form that does.

local fs = require("@lune/fs")
local process = require("@lune/process")
local serde = require("@lune/serde")

local Balance = require("../../src/shared/Config/Balance")
local BeamSim = require("../../src/shared/Logic/BeamSim")
local Layout = require("../../src/shared/Logic/Layout")
local Round = require("../../src/shared/Logic/Round")
local Rng = require("../../src/shared/Util/Rng")
local YardGen = require("../../src/shared/Logic/YardGen")
local Solver = require("./Solver")

local POOL_FILE = "src/shared/Config/BoardPool.luau"
local ANSWERS_FILE = "src/server/Data/BoardAnswers.luau"
local TOOL = "boards.luau v1"
local N = 5
local SEED_BASE: { [string]: number } = { tight5 = 100000, classic5 = 200000 }
local ID_BASE: { [string]: number } = { tight5 = 1000, classic5 = 2000 }
local RECIPES = { "tight5", "classic5" }

local pool = Balance.round.pool
local roundCfg = Balance.round

-- Everything measured about one candidate. Floats are kept as numbers here and written with `num`.
type Candidate = {
	recipe: string,
	index: number,
	seed: number,
	rockDensity: number,
	entrySide: string,
	entryIndex: number,
	verdict: string, -- "keep" or a reject reason
	par: number,
	layout: string,
	batches: number,
	near: number,
	line: number,
	tinker1k: number,
	tinker3k: number,
	greedy: number,
	greedyEdits: number,
	planner: number,
	plannerEdits: number,
	crossLit: number,
	crossStep: number?,
}

-- The shortest decimal form that reads back as exactly the same number.
local function num(value: number): string
	if value == math.floor(value) and math.abs(value) < 2 ^ 53 then
		return string.format("%d", value)
	end
	for digits = 1, 17 do
		local text = string.format(`%.{digits}g`, value)
		if tonumber(text) == value then
			return text
		end
	end
	return string.format("%.17g", value)
end

local function pointsOf(rate: number, par: number): number
	if not (par > 0) then
		return 0
	end
	return math.floor(1000 * rate / par + 0.5)
end

local function median(values: { number }): number
	local sorted = table.clone(values)
	table.sort(sorted)
	return sorted[math.floor((#sorted + 1) / 2)]
end

local function traceOf(terrain: YardGen.Terrain, pieces: Layout.Pieces): BeamSim.Result
	return BeamSim.trace(Layout.toGrid(N, terrain, pieces))
end

-- Step 1: the board's options, drawn from its seed.
local function optionsOf(recipe: string, index: number): (number, YardGen.BoardSpec)
	local seed = SEED_BASE[recipe] + index
	local rng = Rng.new(seed):fork("board")
	rng:chance(0.5) -- reserved for the entry side; west only in version 1, so north can return without a reshuffle
	local entryIndex = rng:nextInt(2, 4)
	-- 0.08 + 0.01 x k, kept to two decimals so the stored value is the plain number.
	local rockDensity = (8 + rng:nextInt(0, 8)) / 100
	return seed, { seed = seed, rockDensity = rockDensity, entrySide = "W", entryIndex = entryIndex }
end

-- Greedy: the first edit with the highest rate, while it beats the current rate.
local function runGreedy(terrain: YardGen.Terrain, tray: { [string]: number })
	local pieces: Layout.Pieces = {}
	local bag = table.clone(tray)
	local rate = traceOf(terrain, pieces).rate
	local edits = 0
	while true do
		local step, nextRate = Round.step(terrain, N, pieces, bag, rate, false)
		if step == nil then
			break
		end
		pieces, bag = Round.apply(pieces, bag, step[1])
		rate = nextRate
		edits += 1
	end
	return pieces, bag, rate, edits
end

-- Pops then pairs (the Silver bot), from greedy's end. Returns the best rate, edits, and the first step (a pair counts
-- as one) after which a crystal is lit both ways.
local function runPlanner(
	terrain: YardGen.Terrain,
	startPieces: Layout.Pieces,
	startBag: { [string]: number },
	startRate: number
): (number, number, number?)
	local pieces, bag, best = startPieces, startBag, startRate
	local edits, steps = 0, 0
	local crossStep: number? = nil
	while edits < pool.maxBotEdits do
		local step, nextRate = Round.step(terrain, N, pieces, bag, best, true)
		if step == nil then
			break
		end
		for _, edit in step do
			pieces, bag = Round.apply(pieces, bag, edit)
		end
		edits += #step
		steps += 1
		best = nextRate
		if crossStep == nil and traceOf(terrain, pieces).crossLit >= 1 then
			crossStep = steps
		end
	end
	return best, edits, crossStep
end

-- Steps 1 to 5 for one candidate.
local function evaluate(recipe: string, index: number): Candidate
	local recipeCfg = roundCfg.recipes[recipe]
	local seed, spec = optionsOf(recipe, index)
	local terrain = YardGen.board(spec)
	local problem: Solver.Problem = { n = N, terrain = terrain, inventory = table.clone(recipeCfg.tray) }
	local candidate: Candidate = {
		recipe = recipe,
		index = index,
		seed = seed,
		rockDensity = spec.rockDensity,
		entrySide = spec.entrySide,
		entryIndex = spec.entryIndex,
		verdict = "keep",
		par = 0,
		layout = "",
		batches = 0,
		near = 0,
		line = 0,
		tinker1k = 0,
		tinker3k = 0,
		greedy = 0,
		greedyEdits = 0,
		planner = 0,
		plannerEdits = 0,
		crossLit = 0,
		crossStep = nil,
	}

	-- Step 2: par from batches of restarts, until the two highest batch bests agree.
	local batchBests: { number } = {}
	local rates: { number } = {}
	local par, parPieces = -math.huge, nil :: Layout.Pieces?
	local agreed = false
	for batch = 1, pool.maxBatches do
		local batchBest = -math.huge
		for k = (batch - 1) * pool.batch + 1, batch * pool.batch do
			local solution =
				Solver.anneal(problem, { restarts = 1, seed = seed * 100 + k, iterations = pool.iterations })
			table.insert(rates, solution.rate)
			if solution.rate > batchBest then
				batchBest = solution.rate
			end
			if solution.rate > par then
				par, parPieces = solution.rate, solution.pieces
			end
		end
		table.insert(batchBests, batchBest)
		candidate.batches = batch
		if batch >= 2 then
			local sorted = table.clone(batchBests)
			table.sort(sorted, function(a, b)
				return a > b
			end)
			if sorted[1] - sorted[2] <= pool.agree * sorted[1] then
				agreed = true
				break
			end
		end
	end
	candidate.par = par
	candidate.layout = Layout.encode(parPieces :: Layout.Pieces)
	candidate.crossLit = traceOf(terrain, parPieces :: Layout.Pieces).crossLit
	for _, rate in rates do
		if rate >= par * (1 - pool.agree) then
			candidate.near += 1
		end
	end
	if not agreed then
		candidate.verdict = "par_unsure"
		return candidate
	end

	-- Step 3: the cheap filters.
	candidate.line = Solver.straightLine(problem).rate / par
	local shares1k: { number } = {}
	local shares3k: { number } = {}
	for j = 1, 5 do
		table.insert(shares1k, Solver.climb(problem, 1000, seed * 10 + j).rate / par)
		table.insert(shares3k, Solver.climb(problem, 3000, seed * 10 + j).rate / par)
	end
	candidate.tinker1k = median(shares1k)
	candidate.tinker3k = median(shares3k)

	-- Step 4: the bots.
	local greedyPieces, greedyBag, greedyRate, greedyEdits = runGreedy(terrain, recipeCfg.tray)
	candidate.greedy = pointsOf(greedyRate, par)
	candidate.greedyEdits = greedyEdits
	local plannerRate, plannerEdits, crossStep = runPlanner(terrain, greedyPieces, greedyBag, greedyRate)
	candidate.planner = pointsOf(plannerRate, par)
	candidate.plannerEdits = plannerEdits
	candidate.crossStep = crossStep

	if candidate.line >= pool.lineMax then
		candidate.verdict = "line"
	elseif candidate.tinker3k >= pool.mashMax then
		candidate.verdict = "mashing"
	elseif candidate.greedy < roundCfg.bronzeMin then
		candidate.verdict = "greedy_low"
	elseif candidate.planner < roundCfg.silverMin then
		candidate.verdict = "silver_unreached"
	end
	return candidate
end

local function describe(c: Candidate): string
	return string.format(
		"%s #%d seed %d: %s par %s batches %d near %d line %.3f greedy %d (%d) planner %d (%d) tinker %.2f / %.2f cross %d step %s",
		c.recipe,
		c.index,
		c.seed,
		c.verdict,
		num(c.par),
		c.batches,
		c.near,
		c.line,
		c.greedy,
		c.greedyEdits,
		c.planner,
		c.plannerEdits,
		c.tinker1k,
		c.tinker3k,
		c.crossLit,
		if c.crossStep then tostring(c.crossStep) else "-"
	)
end

-- Parts: JSON with every float as its exact text, so a merge reads back bit for bit.
local FLOATS = { "rockDensity", "par", "line", "tinker1k", "tinker3k" }

local function toPart(c: Candidate): { [string]: any }
	local out: { [string]: any } = table.clone(c) :: any
	for _, field in FLOATS do
		out[field] = num((c :: any)[field])
	end
	return out
end

local function fromPart(raw: { [string]: any }): Candidate
	local c: { [string]: any } = table.clone(raw)
	for _, field in FLOATS do
		c[field] = tonumber(raw[field])
	end
	return c :: any
end

-- Steps 6 to 8 for one recipe: the par spread, difficulty thirds, and the first `count` survivors.
type Kept = { board: { [string]: any }, answer: { [string]: any } }

local function select(recipe: string, candidates: { Candidate }, count: number): ({ Kept }, { [string]: number })
	local rejects: { [string]: number } = {}
	local survivors: { Candidate } = {}
	for _, c in candidates do
		if c.verdict == "keep" then
			table.insert(survivors, c)
		else
			rejects[c.verdict] = (rejects[c.verdict] or 0) + 1
		end
	end

	-- Step 6: nearest-rank 10th and 90th percentiles of the surviving pars.
	local pars: { number } = {}
	for _, c in survivors do
		table.insert(pars, c.par)
	end
	table.sort(pars)
	local m = #pars
	local spread: { Candidate } = {}
	if m > 0 then
		local low = pars[math.max(1, math.ceil(pool.spread * m))]
		local high = pars[math.max(1, math.ceil((1 - pool.spread) * m))]
		for _, c in survivors do
			if c.par < low or c.par > high then
				rejects.par_spread = (rejects.par_spread or 0) + 1
			else
				table.insert(spread, c)
			end
		end
	end

	-- Step 7: difficulty by rank thirds of the 1,000-try tinker share (highest = easiest; ties: lower candidate first).
	local ranked = table.clone(spread)
	table.sort(ranked, function(a, b)
		if a.tinker1k ~= b.tinker1k then
			return a.tinker1k > b.tinker1k
		end
		return a.index < b.index
	end)
	local third = math.floor(#ranked / 3)
	local difficulty: { [number]: string } = {}
	for rank, c in ranked do
		difficulty[c.index] = if rank <= third then "easy" elseif rank > #ranked - third then "hard" else "medium"
	end

	-- Step 8: the first `count` survivors in candidate order.
	local kept: { Kept } = {}
	for _, c in spread do
		if #kept >= count then
			break
		end
		local id = ID_BASE[recipe] + #kept + 1
		local bronze = math.clamp(c.greedy, roundCfg.bronzeMin, roundCfg.bronzeMax)
		local silver = math.clamp(c.planner, roundCfg.silverMin, roundCfg.silverMax)
		table.insert(kept, {
			board = {
				id = id,
				recipe = recipe,
				seed = c.seed,
				rockDensity = c.rockDensity,
				entrySide = c.entrySide,
				entryIndex = c.entryIndex,
				par = c.par,
				bronze = bronze,
				silver = silver,
				difficulty = difficulty[c.index],
				guide = c.crossStep ~= nil and (c.crossStep :: number) <= pool.guideSteps,
			},
			answer = {
				id = id,
				par = c.par,
				layout = c.layout,
				batches = c.batches,
				near = c.near,
				greedy = c.greedy,
				greedyEdits = c.greedyEdits,
				planner = c.planner,
				plannerEdits = c.plannerEdits,
				line = c.line,
				tinker1k = c.tinker1k,
				tinker3k = c.tinker3k,
				crossLit = c.crossLit,
				crossStep = c.crossStep,
			},
		})
	end
	return kept, rejects
end

local function boardLine(b: { [string]: any }): string
	return string.format(
		'\t{ id = %d, recipe = "%s", seed = %d, rockDensity = %s, entrySide = "%s", entryIndex = %d, par = %s, bronze = %d, silver = %d, difficulty = "%s", guide = %s },',
		b.id,
		b.recipe,
		b.seed,
		num(b.rockDensity),
		b.entrySide,
		b.entryIndex,
		num(b.par),
		b.bronze,
		b.silver,
		b.difficulty,
		tostring(b.guide)
	)
end

local function answerLine(a: { [string]: any }): string
	local cross = if a.crossStep ~= nil then string.format(", crossStep = %d", a.crossStep) else ""
	return string.format(
		'\t[%d] = { id = %d, par = %s, layout = "%s", batches = %d, near = %d, greedy = %d, greedyEdits = %d, planner = %d, plannerEdits = %d, line = %s, tinker1k = %s, tinker3k = %s, crossLit = %d%s },',
		a.id,
		a.id,
		num(a.par),
		a.layout,
		a.batches,
		a.near,
		a.greedy,
		a.greedyEdits,
		a.planner,
		a.plannerEdits,
		num(a.line),
		num(a.tinker1k),
		num(a.tinker3k),
		a.crossLit,
		cross
	)
end

local function writeFiles(kept: { [string]: { Kept } }, candidatesBuilt: { [string]: number })
	local boardLines: { string } = {}
	local answerLines: { string } = {}
	for _, recipe in RECIPES do
		for _, k in kept[recipe] or {} do
			table.insert(boardLines, boardLine(k.board))
			table.insert(answerLines, answerLine(k.answer))
		end
	end

	local poolText = table.concat({
		"--!strict",
		"-- GENERATED by tools/lab/boards.luau. Never edited by hand (Round Toy Contract 3.5).",
		"-- The public board pool: what every client may know about a board. Par is a number here on purpose (the client",
		"-- turns its own rate into points with it); the layout that reaches par lives only in ServerScriptService",
		"-- (the answers module under src/server/Data). Numbers are written in the shortest form that reads back bit for bit.",
		"",
		'export type Difficulty = "easy" | "medium" | "hard"',
		"export type Board = {",
		"\tid: number, -- tight5: 1001.., classic5: 2001..",
		'\trecipe: string, -- "tight5" | "classic5"',
		"\tseed: number,",
		"\trockDensity: number,",
		"\tentrySide: string,",
		"\tentryIndex: number,",
		"\tpar: number,",
		"\tbronze: number,",
		"\tsilver: number,",
		"\tdifficulty: Difficulty,",
		"\tguide: boolean,",
		"}",
		"",
		"local BoardPool = {}",
		"",
		"BoardPool.VERSION = 1",
		string.format(
			'BoardPool.BUILT = { tool = "%s", candidates = { tight5 = %d, classic5 = %d } }',
			TOOL,
			candidatesBuilt.tight5 or 0,
			candidatesBuilt.classic5 or 0
		),
		"",
		"-- stylua: ignore start",
		"BoardPool.boards = {",
		table.concat(boardLines, "\n"),
		"} :: { Board }",
		"-- stylua: ignore end",
		"",
		"local byId: { [number]: Board } = {}",
		"for _, board in BoardPool.boards do",
		"\tbyId[board.id] = board",
		"end",
		"",
		"function BoardPool.byId(id: number): Board?",
		"\treturn byId[id]",
		"end",
		"",
		"-- Every board of a recipe, in id order.",
		"function BoardPool.byRecipe(recipe: string): { Board }",
		"\tlocal list: { Board } = {}",
		"\tfor _, board in BoardPool.boards do",
		"\t\tif board.recipe == recipe then",
		"\t\t\ttable.insert(list, board)",
		"\t\tend",
		"\tend",
		"\ttable.sort(list, function(a: Board, b: Board): boolean",
		"\t\treturn a.id < b.id",
		"\tend)",
		"\treturn list",
		"end",
		"",
		"return BoardPool",
		"",
	}, "\n")

	local answersText = table.concat({
		"--!strict",
		"-- GENERATED by tools/lab/boards.luau. Never edited by hand (Round Toy Contract 3.5).",
		"-- The answers to the board pool: each board's par layout and what the builder measured. Server only: this file",
		"-- lives in ServerScriptService, which Roblox does not send to clients. Required only by RoundService and the",
		"-- Route A tasks; nothing under src/shared or src/client may name it.",
		"",
		"export type Answer = {",
		"\tid: number,",
		"\tpar: number,",
		"\tlayout: string, -- Layout text",
		"\tbatches: number, -- restart batches run",
		"\tnear: number, -- restarts within 2% of par",
		"\tgreedy: number, -- points",
		"\tgreedyEdits: number,",
		"\tplanner: number, -- pops then pairs, points",
		"\tplannerEdits: number,",
		"\tline: number,",
		"\ttinker1k: number,",
		"\ttinker3k: number,",
		"\tcrossLit: number,",
		"\tcrossStep: number?, -- Silver bot steps from greedy's end to its first crossing; nil if none",
		"}",
		"",
		"local BoardAnswers = {}",
		"",
		"-- stylua: ignore start",
		"BoardAnswers.byId = {",
		table.concat(answerLines, "\n"),
		"} :: { [number]: Answer }",
		"-- stylua: ignore end",
		"",
		"return BoardAnswers",
		"",
	}, "\n")

	fs.writeDir("src/server/Data")
	fs.writeFile(POOL_FILE, poolText)
	fs.writeFile(ANSWERS_FILE, answersText)
	print(`wrote {POOL_FILE} ({#boardLines} boards) and {ANSWERS_FILE}`)
end

-- Arguments -----------------------------------------------------------------------------------------------------------

local args = process.args
local options: { [string]: string } = {}
local merges: { string } = {}
local flags: { [string]: boolean } = {}
do
	local i = 1
	while i <= #args do
		local arg = args[i]
		if arg == "--selftest" or arg == "--check" then
			flags[string.sub(arg, 3)] = true
			i += 1
		elseif arg == "--merge" then
			i += 1
			while i <= #args and string.sub(args[i], 1, 2) ~= "--" do
				table.insert(merges, args[i])
				i += 1
			end
		elseif string.sub(arg, 1, 2) == "--" and args[i + 1] ~= nil then
			options[string.sub(arg, 3)] = args[i + 1]
			i += 2
		else
			print(`boards: unknown argument {arg}`)
			process.exit(2)
		end
	end
end

local count = tonumber(options.count) or pool.count
local candidatesWanted = tonumber(options.candidates) or pool.candidates

if flags.selftest then
	-- Round Toy Contract section 4, R0: values measured while the contract was written, with exactly these steps.
	local expected = {
		{ "tight5", 1, 8.272, 384, 808, 0.384, 0.59, 0.59, "keep", 6 },
		{ "tight5", 3, 9.64, 459, 748, 0.459, 0.55, 0.64, "keep", 8 },
		{ "tight5", 19, 7.038, 628, 843, 0.628, 0.84, 1.00, "line", nil },
		{ "classic5", 1, 17.1, 319, 748, 0.319, 0.77, 0.86, "keep", nil },
		{ "classic5", 3, 17.202, 185, 730, 0.185, 0.57, 0.76, "greedy_low", nil },
		{ "classic5", 6, 13.794, 395, 395, 0.395, 0.46, 0.69, "silver_unreached", nil },
	} :: { { any } }
	local failures = 0
	local function check(label: string, ok: boolean, got: any, want: any)
		if not ok then
			failures += 1
			print(`  FAIL {label}: got {tostring(got)}, expected {tostring(want)}`)
		end
	end
	local function round2(value: number): number
		return math.floor(value * 100 + 0.5) / 100
	end
	for _, row in expected do
		local c = evaluate(row[1], row[2])
		print(describe(c))
		local label = `{row[1]} #{row[2]}`
		check(`{label} par`, math.abs(c.par - row[3]) <= 1e-9 * row[3], num(c.par), row[3])
		check(`{label} batches`, c.batches == 2, c.batches, 2)
		check(`{label} greedy`, c.greedy == row[4], c.greedy, row[4])
		check(`{label} planner`, c.planner == row[5], c.planner, row[5])
		check(`{label} line`, math.floor(c.line * 1000 + 0.5) / 1000 == row[6], c.line, row[6])
		check(`{label} tinker 1k`, round2(c.tinker1k) == row[7], c.tinker1k, row[7])
		check(`{label} tinker 3k`, round2(c.tinker3k) == row[8], c.tinker3k, row[8])
		check(`{label} verdict`, c.verdict == row[9], c.verdict, row[9])
		if row[10] ~= nil then
			check(`{label} crossStep`, c.crossStep == row[10], c.crossStep, row[10])
		end
	end
	if failures > 0 then
		print(`boards selftest: {failures} checks FAILED`)
		process.exit(1)
	end
	print("boards selftest: all six candidates match the contract")
	process.exit(0)
end

if flags.check then
	local BoardPool = require("../../src/shared/Config/BoardPool")
	local BoardAnswers = require("../../src/server/Data/BoardAnswers")
	local failures = 0
	for _, board in BoardPool.boards do
		local answer = BoardAnswers.byId[board.id]
		local pieces = if answer then Layout.decode(answer.layout) else nil
		local rate = if pieces then traceOf(Round.terrain(board), pieces).rate else -1
		if answer == nil or pieces == nil or rate ~= board.par or rate ~= answer.par then
			failures += 1
			print(`board {board.id}: traced {num(rate)}, par {num(board.par)}`)
		end
	end
	print(`boards check: {#BoardPool.boards} boards, {failures} differences`)
	process.exit(if failures > 0 then 1 else 0)
end

if #merges > 0 then
	local byRecipe: { [string]: { [number]: Candidate } } = {}
	for _, file in merges do
		local raw = serde.decode("json", fs.readFile(file))
		for _, entry in raw.candidates do
			local c = fromPart(entry)
			byRecipe[c.recipe] = byRecipe[c.recipe] or {}
			byRecipe[c.recipe][c.index] = c
		end
	end
	local kept: { [string]: { Kept } } = {}
	local built: { [string]: number } = {}
	local short = false
	for _, recipe in RECIPES do
		local found = byRecipe[recipe] or {}
		local list: { Candidate } = {}
		local i = 1
		while found[i] ~= nil do
			table.insert(list, found[i])
			i += 1
		end
		if found[i + 1] ~= nil or (next(found) ~= nil and #list == 0) then
			print(`boards: {recipe} parts are not contiguous from candidate 1 (missing {i})`)
			process.exit(2)
		end
		built[recipe] = #list
		local recipeKept, rejects = select(recipe, list, count)
		kept[recipe] = recipeKept
		local reasons: { string } = {}
		for reason, n in rejects do
			table.insert(reasons, `{reason} {n}`)
		end
		table.sort(reasons)
		print(`{recipe}: {#list} candidates, kept {#recipeKept}; rejected: {table.concat(reasons, ", ")}`)
		if #list > 0 and #recipeKept < count then
			print(`boards: {recipe} has only {#recipeKept} boards, {count} wanted: run more --candidates`)
			short = true
		end
	end
	if short then
		process.exit(1)
	end
	writeFiles(kept, built)
	process.exit(0)
end

-- Build candidates (all of a recipe, or a part).
local recipeArg = options.recipe or "all"
local recipes = if recipeArg == "all" then RECIPES else { recipeArg }
for _, recipe in recipes do
	if roundCfg.recipes[recipe] == nil then
		print(`boards: unknown recipe {recipe}`)
		process.exit(2)
	end
end
local from = tonumber(options.from) or 1
local to = tonumber(options.to) or candidatesWanted

local results: { Candidate } = {}
for _, recipe in recipes do
	for index = from, to do
		local c = evaluate(recipe, index)
		print(describe(c))
		table.insert(results, c)
	end
end

if options.part ~= nil then
	local entries: { any } = {}
	for _, c in results do
		table.insert(entries, toPart(c))
	end
	fs.writeFile(options.part, serde.encode("json", { tool = TOOL, candidates = entries }, true))
	print(`wrote part {options.part} ({#entries} candidates)`)
	process.exit(0)
end

local kept: { [string]: { Kept } } = {}
local built: { [string]: number } = {}
for _, recipe in recipes do
	local list: { Candidate } = {}
	for _, c in results do
		if c.recipe == recipe then
			table.insert(list, c)
		end
	end
	built[recipe] = #list
	kept[recipe] = (select(recipe, list, count))
	if #kept[recipe] < count then
		print(`boards: {recipe} has only {#kept[recipe]} boards, {count} wanted: run more --candidates`)
		process.exit(1)
	end
end
writeFiles(kept, built)
