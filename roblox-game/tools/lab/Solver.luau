--!strict
-- Solver: searches for high-earning layouts with simulated annealing, using BeamSim as the score.
-- A design tool, never shipped: it answers "is there one layout that always wins?" and gives the
-- economy model realistic income figures for each yard size.

local Balance = require("../../src/shared/Config/Balance")
local BeamSim = require("../../src/shared/Logic/BeamSim")
local Layout = require("../../src/shared/Logic/Layout")
local Rng = require("../../src/shared/Util/Rng")
local YardGen = require("../../src/shared/Logic/YardGen")

local Solver = {}

export type Problem = {
	n: number,
	terrain: YardGen.Terrain,
	caps: Balance.Caps,
	tier: number, -- every crystal is this tier; geodes are one above
	rules: Balance.BeamRules?,
}
export type Solution = {
	pieces: Layout.Pieces,
	rate: number,
	factor: number, -- rate in units of one plain crystal pass (rate / crystalRate[tier])
	result: BeamSim.Result,
}
export type Stats = {
	mirrors: number,
	crystals: number,
	prisms: number,
	lenses: number,
	tunnels: number,
	crystalsLit: number,
	crossLit: number,
	geodesLit: number,
	geodeShare: number, -- share of the rate that comes from geodes
	reach: number,
	turns: number, -- mirrors the beam actually touches
}

type Slot = BeamSim.Cell | false
type State = {
	problem: Problem,
	grid: BeamSim.Grid,
	cells: { [number]: BeamSim.Cell },
	free: { number },
	pieceKeys: { number },
	slot: { [number]: number },
	counts: { [string]: number },
	tunnelEnds: { [number]: number },
}

local KINDS = { "crystal", "mirror", "prism", "lens", "tunnel" }
local WEIGHTS: { [string]: number } = { crystal = 5, mirror = 4, prism = 1.5, lens = 1.5, tunnel = 1 }

function Solver.problem(n: number, terrain: YardGen.Terrain, tier: number?, rules: Balance.BeamRules?): Problem
	return { n = n, terrain = terrain, caps = Balance.caps[n], tier = tier or 1, rules = rules }
end

local function capOf(state: State, kind: string): number
	local caps = state.problem.caps
	if kind == "crystal" then
		return caps.crystal
	elseif kind == "mirror" then
		return caps.mirror
	elseif kind == "prism" then
		return caps.prism
	elseif kind == "lens" then
		return caps.lens
	end
	return caps.tunnel * 2
end

local function newState(problem: Problem): State
	local cells: { [number]: BeamSim.Cell } = {}
	local free: { number } = {}
	local geodeTier = math.min(Balance.MAX_TIER, problem.tier + Balance.geode.tierBonus)
	for y = 1, problem.n do
		for x = 1, problem.n do
			local key = BeamSim.key(x, y)
			if problem.terrain.rocks[key] then
				cells[key] = { kind = "rock" }
			else
				table.insert(free, key)
			end
		end
	end
	for _, geode in problem.terrain.geodes do
		if geode.x <= problem.n and geode.y <= problem.n then
			cells[geode.key] = { kind = "geode", tier = geodeTier, id = geode.species }
			local index = table.find(free, geode.key)
			if index ~= nil then
				table.remove(free, index)
			end
		end
	end
	return {
		problem = problem,
		grid = { n = problem.n, entry = problem.terrain.entry, cells = cells },
		cells = cells,
		free = free,
		pieceKeys = {},
		slot = {},
		counts = { crystal = 0, mirror = 0, prism = 0, lens = 0, tunnel = 0 },
		tunnelEnds = {},
	}
end

local function set(state: State, key: number, piece: BeamSim.Cell?)
	local old = state.cells[key]
	if old ~= nil then
		state.counts[old.kind] -= 1
		if old.kind == "tunnel" and old.id ~= nil then
			state.tunnelEnds[old.id] -= 1
		end
		local keys = state.pieceKeys
		local index = state.slot[key]
		local last = keys[#keys]
		keys[index] = last
		state.slot[last] = index
		keys[#keys] = nil
		state.slot[key] = nil
	end
	state.cells[key] = piece :: any
	if piece ~= nil then
		state.counts[piece.kind] += 1
		if piece.kind == "tunnel" and piece.id ~= nil then
			state.tunnelEnds[piece.id] = (state.tunnelEnds[piece.id] or 0) + 1
		end
		table.insert(state.pieceKeys, key)
		state.slot[key] = #state.pieceKeys
	end
end

local function pickKind(state: State, rng: Rng.Rng, except: string?): string?
	local total = 0
	for _, kind in KINDS do
		if kind ~= except and state.counts[kind] < capOf(state, kind) then
			total += WEIGHTS[kind]
		end
	end
	if total <= 0 then
		return nil
	end
	local roll = rng:nextNumber() * total
	for _, kind in KINDS do
		if kind ~= except and state.counts[kind] < capOf(state, kind) then
			roll -= WEIGHTS[kind]
			if roll <= 0 then
				return kind
			end
		end
	end
	return nil
end

local function newPiece(state: State, kind: string, rng: Rng.Rng): BeamSim.Cell
	if kind == "crystal" then
		return { kind = "crystal", tier = state.problem.tier }
	elseif kind == "mirror" or kind == "prism" then
		return { kind = kind, o = rng:nextInt(0, 1) }
	elseif kind == "lens" then
		return { kind = "lens" }
	end
	local id = 1
	for candidate = 1, state.problem.caps.tunnel do
		if (state.tunnelEnds[candidate] or 0) < 2 then
			id = candidate
			break
		end
	end
	return { kind = "tunnel", id = id }
end

-- Applies one random edit. Records what it overwrote in changed/olds so it can be undone.
local function propose(state: State, rng: Rng.Rng, changed: { number }, olds: { Slot }): boolean
	local cells = state.cells
	local pieceCount = #state.pieceKeys
	local roll = rng:nextNumber()
	if roll < 0.3 or pieceCount == 0 then
		local kind = pickKind(state, rng, nil)
		local key = state.free[rng:nextInt(1, #state.free)]
		if kind == nil or cells[key] ~= nil then
			return false
		end
		table.insert(changed, key)
		table.insert(olds, false)
		set(state, key, newPiece(state, kind, rng))
	elseif roll < 0.4 then
		local key = state.pieceKeys[rng:nextInt(1, pieceCount)]
		table.insert(changed, key)
		table.insert(olds, cells[key])
		set(state, key, nil)
	elseif roll < 0.7 then
		local from = state.pieceKeys[rng:nextInt(1, pieceCount)]
		local to = state.free[rng:nextInt(1, #state.free)]
		if to == from then
			return false
		end
		local a, b = cells[from], cells[to]
		table.insert(changed, from)
		table.insert(olds, a)
		table.insert(changed, to)
		table.insert(olds, b or false)
		set(state, from, nil)
		if b ~= nil then
			set(state, to, nil)
		end
		set(state, to, a)
		if b ~= nil then
			set(state, from, b)
		end
	elseif roll < 0.85 then
		local key = state.pieceKeys[rng:nextInt(1, pieceCount)]
		local piece = cells[key]
		if piece.kind ~= "mirror" and piece.kind ~= "prism" then
			return false
		end
		table.insert(changed, key)
		table.insert(olds, piece)
		set(state, key, { kind = piece.kind, o = 1 - (piece.o or 0) })
	else
		local key = state.pieceKeys[rng:nextInt(1, pieceCount)]
		local piece = cells[key]
		local kind = pickKind(state, rng, piece.kind)
		if kind == nil then
			return false
		end
		table.insert(changed, key)
		table.insert(olds, piece)
		set(state, key, nil)
		set(state, key, newPiece(state, kind, rng))
	end
	return true
end

local function snapshot(state: State): Layout.Pieces
	local pieces: Layout.Pieces = {}
	for _, key in state.pieceKeys do
		local piece = state.cells[key]
		pieces[key] = { kind = piece.kind, o = piece.o, tier = piece.tier, id = piece.id }
	end
	return pieces
end

local function finish(problem: Problem, pieces: Layout.Pieces): Solution
	local result = BeamSim.trace(Layout.toGrid(problem.n, problem.terrain, pieces), problem.rules)
	return {
		pieces = pieces,
		rate = result.rate,
		factor = result.rate / Balance.crystalRate[problem.tier],
		result = result,
	}
end

-- One annealing run. startTemp and endTemp are relative: a move that loses that share of the
-- current rate is accepted with probability 1/e. Use 0 for both to get a plain hill climb.
local function run(
	problem: Problem,
	iterations: number,
	seed: number,
	startTemp: number,
	endTemp: number
): Layout.Pieces
	local state = newState(problem)
	local rng = Rng.new(seed)
	local rules = problem.rules
	local changed: { number } = {}
	local olds: { Slot } = {}
	local current = BeamSim.trace(state.grid, rules).rate
	local best = current
	local bestPieces = snapshot(state)
	local cooling = if startTemp > 0 and endTemp > 0 then (endTemp / startTemp) ^ (1 / iterations) else 1
	local temp = startTemp

	for _ = 1, iterations do
		table.clear(changed)
		table.clear(olds)
		if propose(state, rng, changed, olds) then
			local rate = BeamSim.trace(state.grid, rules).rate
			local accept = rate >= current
			if not accept and temp > 0 then
				local scale = math.max(current, Balance.crystalRate[problem.tier])
				accept = rng:nextNumber() < math.exp((rate - current) / (temp * scale))
			end
			if accept then
				current = rate
				if rate > best then
					best = rate
					bestPieces = snapshot(state)
				end
			else
				for index = #changed, 1, -1 do
					set(state, changed[index], olds[index] or nil)
				end
			end
		end
		temp *= cooling
	end
	return bestPieces
end

export type Options = { iterations: number?, restarts: number?, seed: number? }

-- The best layout found. Not guaranteed optimal, but more restarts rarely move it.
function Solver.anneal(problem: Problem, options: Options?): Solution
	local iterations = if options and options.iterations then options.iterations else 40000
	local restarts = if options and options.restarts then options.restarts else 3
	local seed = if options and options.seed then options.seed else 1
	local best: Solution? = nil
	for attempt = 1, restarts do
		local solution = finish(problem, run(problem, iterations, seed * 7919 + attempt, 0.12, 0.0005))
		if best == nil or solution.rate > best.rate then
			best = solution
		end
	end
	return best :: Solution
end

-- A player who tries `tries` random edits and keeps whatever is not worse.
function Solver.climb(problem: Problem, tries: number, seed: number?): Solution
	return finish(problem, run(problem, tries, seed or 1, 0, 0))
end

-- No mirrors at all: crystals on the Sunseed's own line, as many as fit.
function Solver.straightLine(problem: Problem): Solution
	local pieces: Layout.Pieces = {}
	local x, y, dir = BeamSim.start(problem.terrain.entry, problem.n)
	local placed = 0
	for _ = 1, problem.n do
		x += if dir == 1 then 1 elseif dir == 3 then -1 else 0
		y += if dir == 2 then 1 elseif dir == 4 then -1 else 0
		if problem.terrain.rocks[BeamSim.key(x, y)] then
			break
		end
		if placed < problem.caps.crystal and YardGen.isFree(problem.terrain, problem.n, x, y) then
			pieces[BeamSim.key(x, y)] = { kind = "crystal", tier = problem.tier }
			placed += 1
		end
	end
	return finish(problem, pieces)
end

function Solver.stats(problem: Problem, solution: Solution): Stats
	local pieces = solution.pieces
	local pay = solution.result.pay
	local crystalsLit, geodesLit, geodePay, turns = 0, 0, 0, 0
	for key, piece in pieces do
		if piece.kind == "crystal" and pay[key] ~= nil then
			crystalsLit += 1
		elseif piece.kind == "mirror" and solution.result.litTiles[key] then
			turns += 1
		end
	end
	for _, geode in problem.terrain.geodes do
		if pay[geode.key] ~= nil then
			geodesLit += 1
			geodePay += pay[geode.key]
		end
	end
	return {
		mirrors = Layout.count(pieces, "mirror"),
		crystals = Layout.count(pieces, "crystal"),
		prisms = Layout.count(pieces, "prism"),
		lenses = Layout.count(pieces, "lens"),
		tunnels = Layout.count(pieces, "tunnel"),
		crystalsLit = crystalsLit,
		crossLit = solution.result.crossLit,
		geodesLit = geodesLit,
		geodeShare = if solution.rate > 0 then geodePay / solution.rate else 0,
		reach = solution.result.reach,
		turns = turns,
	}
end

-- Text picture of a layout: lit tiles are drawn bright, unlit ones dim.
--   / \ mirror   o crystal   O crystal lit on both axes   G geode   # rock
--   < > prism (side branch left / right)   L lens   T tunnel   + lit empty tile   . unlit tile
function Solver.render(problem: Problem, solution: Solution): string
	local grid = Layout.toGrid(problem.n, problem.terrain, solution.pieces)
	local lit = solution.result.litTiles
	local rows: { string } = {}
	local entry = problem.terrain.entry
	if entry.side == "N" then
		table.insert(rows, "  " .. string.rep("  ", entry.index - 1) .. "v")
	end
	for y = 1, problem.n do
		local row: { string } = { if entry.side == "W" and entry.index == y then ">" else " " }
		for x = 1, problem.n do
			local key = BeamSim.key(x, y)
			local cell = grid.cells[key]
			local mark = if lit[key] then "+" else "."
			if cell ~= nil then
				if cell.kind == "rock" then
					mark = "#"
				elseif cell.kind == "geode" then
					mark = if solution.result.pay[key] ~= nil then "G" else "g"
				elseif cell.kind == "mirror" then
					mark = if cell.o == 1 then "\\" else "/"
				elseif cell.kind == "crystal" then
					local value = solution.result.pay[key]
					mark = if value == nil
						then "x"
						elseif value > 1.9 * Balance.crystalRate[cell.tier or 1] then "O"
						else "o"
				elseif cell.kind == "prism" then
					mark = if cell.o == 1 then ">" else "<"
				elseif cell.kind == "lens" then
					mark = "L"
				elseif cell.kind == "tunnel" then
					mark = "T"
				end
			end
			table.insert(row, mark)
		end
		table.insert(rows, table.concat(row, " "))
	end
	return table.concat(rows, "\n")
end

return Solver
