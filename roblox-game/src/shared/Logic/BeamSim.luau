--!strict
-- BeamSim: traces the beam of light through a yard and works out what every crystal pays.
--
-- This one function IS the economy. The server calls it to decide income; the client calls the
-- same function to draw the beam and to preview an edit before it is sent. It is pure and total:
-- it never errors, never yields and always terminates, whatever layout it is given.
-- The rules are specified in vault/02 Design/Beam Rules.md.

local Balance = require("../Config/Balance")

local BeamSim = {}

-- kind is one of "rock" | "mirror" | "crystal" | "geode" | "prism" | "lens" | "tunnel".
--   mirror: o = 0 is "/", o = 1 is "\"
--   prism:  o = 0 sends the side branch to the beam's left, o = 1 to its right
--   crystal: tier 1..Balance.MAX_TIER
--   geode:   no tier of its own; it is worth a share of every lit crystal (see trace)
--   tunnel: id pairs the two ends
export type Cell = { kind: string, o: number?, tier: number?, id: number? }
-- side is "W" | "N" | "E" | "S": the edge the Sunseed sits outside of; index is the row (W, E)
-- or column (N, S) it fires along.
export type Entry = { side: string, index: number }
export type Grid = { n: number, entry: Entry, cells: { [number]: Cell } }

-- A straight piece of beam in tile coordinates (tile centres are whole numbers), for rendering.
export type Segment = { x1: number, y1: number, x2: number, y2: number, power: number }

export type Result = {
	rate: number, -- Glow per second of the whole yard, before any multiplier
	pay: { [number]: number }, -- tile key -> Glow per second, for every lit crystal and geode
	litTiles: { [number]: boolean }, -- every tile a beam passes through
	tilesLit: number,
	segments: { Segment },
	reach: number, -- the farthest any branch travelled, in tiles (the "beam length" stat)
	crossLit: number, -- crystals lit on both axes
	crystalPower: number, -- sum of the tier values of all lit crystals; geodes are a share of it
	truncated: boolean, -- true if the segment cap ended the trace early
}

local STRIDE = Balance.GRID_STRIDE

-- Directions: 1 = east (+x), 2 = south (+y), 3 = west, 4 = north.
local DX = { 1, 0, -1, 0 }
local DY = { 0, 1, 0, -1 }
local MIRROR = {
	[0] = { 4, 3, 2, 1 }, -- "/"
	[1] = { 2, 1, 4, 3 }, -- "\"
}
local LEFT = { 4, 1, 2, 3 }
local RIGHT = { 2, 3, 4, 1 }

function BeamSim.key(x: number, y: number): number
	return (y - 1) * STRIDE + x
end

function BeamSim.xy(key: number): (number, number)
	local x = (key - 1) % STRIDE + 1
	return x, (key - x) / STRIDE + 1
end

-- Where the beam starts (the Sunseed, one tile outside the grid) and which way it travels.
function BeamSim.start(entry: Entry, n: number): (number, number, number)
	local index = math.clamp(math.floor(entry.index), 1, n)
	if entry.side == "N" then
		return index, 0, 2
	elseif entry.side == "E" then
		return n + 1, index, 3
	elseif entry.side == "S" then
		return index, n + 1, 4
	end
	return 0, index, 1
end

type Branch = { x: number, y: number, dir: number, power: number, reach: number, focus: number }

function BeamSim.trace(grid: Grid, rulesOverride: Balance.BeamRules?): Result
	local rules: Balance.BeamRules = rulesOverride or Balance.beam
	local n = grid.n
	local cells = grid.cells
	local tierRate = Balance.crystalRate

	local bestH: { [number]: number } = {}
	local bestV: { [number]: number } = {}
	local visited: { [number]: boolean } = {}
	local litTiles: { [number]: boolean } = {}
	local segments: { Segment } = {}
	local maxReach = 0
	local truncated = false

	local tunnelEnds: { [number]: { number } } = {}
	for key, cell in cells do
		local id = cell.id
		if cell.kind == "tunnel" and id ~= nil then
			local ends = tunnelEnds[id]
			if ends == nil then
				ends = {}
				tunnelEnds[id] = ends
			end
			table.insert(ends, key)
		end
	end

	local function push(x1: number, y1: number, x2: number, y2: number, power: number)
		if x1 ~= x2 or y1 ~= y2 then
			table.insert(segments, { x1 = x1, y1 = y1, x2 = x2, y2 = y2, power = power })
		end
	end

	local startX, startY, startDir = BeamSim.start(grid.entry, n)
	local queue: { Branch } = { { x = startX, y = startY, dir = startDir, power = 1, reach = 0, focus = 0 } }
	local head = 1

	while head <= #queue and not truncated do
		local branch = queue[head]
		head += 1
		local x, y, dir, power, reach = branch.x, branch.y, branch.dir, branch.power, branch.reach
		-- focus: tiles of lens focus left. strength: what the beam is worth on its next step.
		local focus = branch.focus
		local fromX, fromY = x, y
		local drawn = if focus > 0 then power * rules.lensMult else power

		while true do
			if #segments >= rules.maxSegments then
				truncated = true
				break
			end
			if power < rules.minPower then
				push(fromX, fromY, x, y, drawn)
				break
			end

			local strength = if focus > 0 then power * rules.lensMult else power
			if strength ~= drawn then
				-- The beam changes brightness here (a prism, a lens, or focus running out).
				push(fromX, fromY, x, y, drawn)
				fromX, fromY = x, y
				drawn = strength
			end

			local nextX, nextY = x + DX[dir], y + DY[dir]
			if nextX < 1 or nextX > n or nextY < 1 or nextY > n then
				-- Leaves the yard: draw it half a tile past the edge.
				push(fromX, fromY, x + DX[dir] * 0.5, y + DY[dir] * 0.5, drawn)
				break
			end

			local key = (nextY - 1) * STRIDE + nextX
			local cell = cells[key]
			if cell ~= nil and cell.kind == "rock" then
				push(fromX, fromY, nextX - DX[dir] * 0.5, nextY - DY[dir] * 0.5, drawn)
				break
			end

			local visitKey = key * 4 + dir - 1
			if visited[visitKey] then
				-- Already travelled this tile in this direction: a loop.
				push(fromX, fromY, nextX, nextY, drawn)
				break
			end
			visited[visitKey] = true

			x, y = nextX, nextY
			reach += 1
			if focus > 0 then
				focus -= 1
			end
			litTiles[key] = true
			if reach > maxReach then
				maxReach = reach
			end

			if cell ~= nil then
				local kind = cell.kind
				if kind == "crystal" or kind == "geode" then
					-- How good this pass is. The tier value is applied at the end, because a
					-- geode's value depends on which crystals turned out to be lit.
					local value = strength * (1 + rules.runup * reach)
					local best = if dir % 2 == 1 then bestH else bestV
					if value > (best[key] or 0) then
						best[key] = value
					end
				elseif kind == "mirror" then
					push(fromX, fromY, x, y, drawn)
					fromX, fromY = x, y
					dir = (MIRROR[cell.o or 0] or MIRROR[0])[dir]
				elseif kind == "prism" then
					push(fromX, fromY, x, y, drawn)
					fromX, fromY = x, y
					power *= rules.prismPower
					local side = if cell.o == 1 then RIGHT[dir] else LEFT[dir]
					table.insert(queue, { x = x, y = y, dir = side, power = power, reach = reach, focus = focus })
				elseif kind == "lens" then
					-- Focus does not stack: passing a lens again only restarts the count.
					focus = rules.lensTiles
				elseif kind == "tunnel" then
					local ends = if cell.id ~= nil then tunnelEnds[cell.id] else nil
					if ends ~= nil and #ends == 2 then
						local exitKey = if ends[1] == key then ends[2] else ends[1]
						local exitVisit = exitKey * 4 + dir - 1
						push(fromX, fromY, x, y, drawn)
						if visited[exitVisit] then
							break
						end
						visited[exitVisit] = true
						litTiles[exitKey] = true
						x, y = BeamSim.xy(exitKey)
						fromX, fromY = x, y
					end
				end
			end
		end
	end

	-- Sum in key order so the same layout gives bit-identical results on server and client.
	local keys: { number } = {}
	for key in bestH do
		table.insert(keys, key)
	end
	for key in bestV do
		if bestH[key] == nil then
			table.insert(keys, key)
		end
	end
	table.sort(keys)

	local crystalPower = 0
	for _, key in keys do
		local cell = cells[key]
		if cell.kind == "crystal" then
			crystalPower += tierRate[cell.tier or 1] or 0
		end
	end
	local geodeValue = rules.geodeShare * crystalPower

	local pay: { [number]: number } = {}
	local rate = 0
	local crossLit = 0
	for _, key in keys do
		local cell = cells[key]
		local h, v = bestH[key] or 0, bestV[key] or 0
		local value = (h + v) * (if cell.kind == "geode" then geodeValue else tierRate[cell.tier or 1] or 0)
		if h > 0 and v > 0 then
			if cell.kind == "crystal" then
				crossLit += 1
			end
			value *= rules.crossMult
		end
		-- A lit geode is listed even while it pays nothing, so "is it lit" has one answer.
		pay[key] = value
		rate += value
	end

	local tilesLit = 0
	for _ in litTiles do
		tilesLit += 1
	end

	return {
		rate = rate,
		pay = pay,
		litTiles = litTiles,
		tilesLit = tilesLit,
		segments = segments,
		reach = maxReach,
		crossLit = crossLit,
		crystalPower = crystalPower,
		truncated = truncated,
	}
end

return BeamSim
