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
	-- Every piece the player owns, placed or not, by bag code: { m = 8, c1 = 4, c2 = 2 }.
	inventory: { [string]: number },
	rules: Balance.BeamRules?,
}
export type Solution = {
	pieces: Layout.Pieces,
	rate: number,
	factor: number, -- rate in units of one plain pass of the best crystal owned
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
	bag: { [string]: number },
	codes: { string }, -- every code in the inventory, in a fixed order
	bagTotal: number,
}

local WEIGHTS: { [string]: number } = { c = 5, m = 4, p = 1.5, l = 1.5, t = 1 }

-- The best crystal tier in an inventory (1 if it has no crystals).
local function bestTier(inventory: { [string]: number }): number
	local best = 1
	for code, count in inventory do
		local piece = Layout.fromBagCode(code)
		if count > 0 and piece ~= nil and piece.kind == "crystal" and (piece.tier or 1) > best then
			best = piece.tier or 1
		end
	end
	return best
end

-- A yard holding everything its size allows, with every crystal at one tier. Tunnels are left
-- out unless asked for, because they unlock after the first Sunrise.
function Solver.problem(
	n: number,
	terrain: YardGen.Terrain,
	tier: number?,
	rules: Balance.BeamRules?,
	tunnels: boolean?
): Problem
	local caps = Balance.caps[n]
	local inventory: { [string]: number } = { m = caps.mirror, ["c" .. tostring(tier or 1)] = caps.crystal }
	if caps.prism > 0 then
		inventory.p = caps.prism
	end
	if caps.lens > 0 then
		inventory.l = caps.lens
	end
	if tunnels then
		for id = 1, caps.tunnel do
			inventory["t" .. tostring(id)] = 2
		end
	end
	return { n = n, terrain = terrain, inventory = inventory, rules = rules }
end

local function newState(problem: Problem, start: Layout.Pieces?): State
	local cells: { [number]: BeamSim.Cell } = {}
	local free: { number } = {}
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
			cells[geode.key] = { kind = "geode", id = geode.species }
			local index = table.find(free, geode.key)
			if index ~= nil then
				table.remove(free, index)
			end
		end
	end

	local bag: { [string]: number } = {}
	local codes: { string } = {}
	local bagTotal = 0
	for code, count in problem.inventory do
		if count > 0 and Layout.fromBagCode(code) ~= nil then
			bag[code] = count
			bagTotal += count
			table.insert(codes, code)
		end
	end
	table.sort(codes)

	local state: State = {
		problem = problem,
		grid = { n = problem.n, entry = problem.terrain.entry, cells = cells },
		cells = cells,
		free = free,
		pieceKeys = {},
		slot = {},
		bag = bag,
		codes = codes,
		bagTotal = bagTotal,
	}
	if start ~= nil then
		-- Begin from an existing layout, keeping only pieces the inventory really has.
		local keys: { number } = {}
		for key in start do
			table.insert(keys, key)
		end
		table.sort(keys)
		for _, key in keys do
			local piece = start[key]
			local code = Layout.bagCode(piece)
			local x, y = BeamSim.xy(key)
			if code ~= nil and (bag[code] or 0) > 0 and YardGen.isFree(problem.terrain, problem.n, x, y) then
				bag[code] -= 1
				state.bagTotal -= 1
				cells[key] = { kind = piece.kind, o = piece.o, tier = piece.tier, id = piece.id }
				table.insert(state.pieceKeys, key)
				state.slot[key] = #state.pieceKeys
			end
		end
	end
	return state
end

-- Puts `piece` on the tile (or empties it), keeping the bag and the piece list in step.
local function set(state: State, key: number, piece: BeamSim.Cell?)
	local old = state.cells[key]
	if old ~= nil then
		local code = Layout.bagCode(old) :: string
		state.bag[code] = (state.bag[code] or 0) + 1
		state.bagTotal += 1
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
		local code = Layout.bagCode(piece) :: string
		state.bag[code] -= 1
		state.bagTotal -= 1
		table.insert(state.pieceKeys, key)
		state.slot[key] = #state.pieceKeys
	end
end

-- A random piece from the bag, or nil if the bag is empty.
local function draw(state: State, rng: Rng.Rng, except: string?): BeamSim.Cell?
	local total = 0
	for _, code in state.codes do
		if code ~= except and state.bag[code] > 0 then
			total += WEIGHTS[string.sub(code, 1, 1)] * state.bag[code]
		end
	end
	if total <= 0 then
		return nil
	end
	local roll = rng:nextNumber() * total
	for _, code in state.codes do
		if code ~= except and state.bag[code] > 0 then
			roll -= WEIGHTS[string.sub(code, 1, 1)] * state.bag[code]
			if roll <= 0 then
				return Layout.fromBagCode(code, rng:nextInt(0, 1))
			end
		end
	end
	return nil
end

-- Applies one random edit. Records what it overwrote in changed/olds so it can be undone.
local function propose(state: State, rng: Rng.Rng, changed: { number }, olds: { Slot }): boolean
	local cells = state.cells
	local pieceCount = #state.pieceKeys
	local roll = rng:nextNumber()
	if pieceCount == 0 or (roll < 0.3 and state.bagTotal > 0) then
		local piece = draw(state, rng, nil)
		local key = state.free[rng:nextInt(1, #state.free)]
		if piece == nil or cells[key] ~= nil then
			return false
		end
		table.insert(changed, key)
		table.insert(olds, false :: Slot)
		set(state, key, piece)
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
		table.insert(olds, (b or false) :: Slot)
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
		set(state, key, nil)
		set(state, key, { kind = piece.kind, o = 1 - (piece.o or 0) })
	else
		-- Swap a placed piece for a different one from the bag.
		local key = state.pieceKeys[rng:nextInt(1, pieceCount)]
		local piece = cells[key]
		local other = draw(state, rng, Layout.bagCode(piece))
		if other == nil then
			return false
		end
		table.insert(changed, key)
		table.insert(olds, piece)
		set(state, key, nil)
		set(state, key, other)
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
		factor = result.rate / Balance.crystalRate[bestTier(problem.inventory)],
		result = result,
	}
end

-- One annealing run. startTemp and endTemp are relative: a move that loses that share of the
-- current rate is accepted with probability 1/e. Use 0 for both to get a plain hill climb.
local function run(
	problem: Problem,
	start: Layout.Pieces?,
	iterations: number,
	seed: number,
	startTemp: number,
	endTemp: number
): Layout.Pieces
	local state = newState(problem, start)
	local rng = Rng.new(seed)
	local rules = problem.rules
	local changed: { number } = {}
	local olds: { Slot } = {}
	local floor = Balance.crystalRate[bestTier(problem.inventory)]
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
				accept = rng:nextNumber() < math.exp((rate - current) / (temp * math.max(current, floor)))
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

-- The best layout found from an empty yard. Not guaranteed optimal, but more restarts rarely
-- move it.
function Solver.anneal(problem: Problem, options: Options?): Solution
	local iterations = if options and options.iterations then options.iterations else 40000
	local restarts = if options and options.restarts then options.restarts else 3
	local seed = if options and options.seed then options.seed else 1
	local best: Solution? = nil
	for attempt = 1, restarts do
		local solution = finish(problem, run(problem, nil, iterations, seed * 7919 + attempt, 0.12, 0.0005))
		if best == nil or solution.rate > best.rate then
			best = solution
		end
	end
	return best :: Solution
end

-- A player who tries `tries` random edits from an empty yard and keeps whatever is not worse.
function Solver.climb(problem: Problem, tries: number, seed: number?): Solution
	return finish(problem, run(problem, nil, tries, seed or 1, 0, 0))
end

-- A player who rearranges an existing layout: `tries` random edits, keeping what is not worse.
-- With `temperature` it anneals instead, which is what a careful player's rethink looks like.
function Solver.improve(
	problem: Problem,
	start: Layout.Pieces,
	tries: number,
	seed: number?,
	temperature: number?
): Solution
	local temp = temperature or 0
	local found = finish(problem, run(problem, start, tries, seed or 1, temp, temp / 200))
	local before = finish(problem, start)
	return if found.rate >= before.rate then found else before
end

-- No mirrors at all: crystals on the Sunseed's own line, best ones farthest along.
function Solver.straightLine(problem: Problem): Solution
	local tiers: { number } = {}
	for code, count in problem.inventory do
		local piece = Layout.fromBagCode(code)
		if piece ~= nil and piece.kind == "crystal" then
			for _ = 1, count do
				table.insert(tiers, piece.tier or 1)
			end
		end
	end
	table.sort(tiers)
	local tiles: { number } = {}
	local x, y, dir = BeamSim.start(problem.terrain.entry, problem.n)
	for _ = 1, problem.n do
		x += if dir == 1 then 1 elseif dir == 3 then -1 else 0
		y += if dir == 2 then 1 elseif dir == 4 then -1 else 0
		if problem.terrain.rocks[BeamSim.key(x, y)] then
			break
		end
		if YardGen.isFree(problem.terrain, problem.n, x, y) then
			table.insert(tiles, BeamSim.key(x, y))
		end
	end
	local pieces: Layout.Pieces = {}
	for offset = 0, math.min(#tiles, #tiers) - 1 do
		pieces[tiles[#tiles - offset]] = { kind = "crystal", tier = tiers[#tiers - offset] }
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
