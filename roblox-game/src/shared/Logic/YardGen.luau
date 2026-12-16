--!strict
-- YardGen: turns a seed into the fixed terrain of a yard (rocks, geodes, where the Sunseed sits).
--
-- Terrain is generated once for the largest yard; a smaller yard is simply its top-left n x n
-- corner, so growing a yard uncovers terrain that was always there. Generation guarantees that,
-- at every yard size, the tiles in front of the Sunseed are clear and every open tile can be
-- reached from the entry tile, so no geode is ever walled in.

local Balance = require("../Config/Balance")
local Rng = require("../Util/Rng")
local BeamSim = require("./BeamSim")

local YardGen = {}

export type Geode = { x: number, y: number, key: number, species: number }
export type Terrain = {
	seed: number,
	entry: BeamSim.Entry,
	rocks: { [number]: boolean },
	geodes: { Geode },
	trait: string,
}
export type Options = {
	rockDensity: number?,
	entrySide: string?,
	entryIndex: number?,
	trait: string?,
	species: { number }?, -- one per geode band; defaults to seeded picks
	keepClear: { { number } }?, -- extra tiles { x, y } that must stay free of rocks and geodes
}

YardGen.SPECIES_COUNT = Balance.atlas.species
YardGen.STARTER_SEED = 7

local MAX = Balance.MAX_YARD
local SIDES: { [string]: boolean } = { W = true, N = true, E = true, S = true }

-- The first `count` tiles the beam crosses, as { x, y } pairs, in a yard of size n.
local function entryRun(entry: BeamSim.Entry, n: number, count: number): { { number } }
	local x, y, dir = BeamSim.start(entry, n)
	local dx = if dir == 1 then 1 elseif dir == 3 then -1 else 0
	local dy = if dir == 2 then 1 elseif dir == 4 then -1 else 0
	local run: { { number } } = {}
	for _ = 1, count do
		x += dx
		y += dy
		if x < 1 or x > n or y < 1 or y > n then
			break
		end
		table.insert(run, { x, y })
	end
	return run
end

-- True when every non-rock tile of the n x n corner can be reached from the entry tile.
local function connected(rocks: { [number]: boolean }, entry: BeamSim.Entry, n: number): boolean
	local first = entryRun(entry, n, 1)[1]
	if first == nil or rocks[BeamSim.key(first[1], first[2])] then
		return false
	end
	local open = 0
	for y = 1, n do
		for x = 1, n do
			if not rocks[BeamSim.key(x, y)] then
				open += 1
			end
		end
	end
	local seen: { [number]: boolean } = { [BeamSim.key(first[1], first[2])] = true }
	local stack: { { number } } = { first }
	local reached = 1
	while #stack > 0 do
		local tile = table.remove(stack) :: { number }
		for _, step in { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } } do
			local x, y = tile[1] + step[1], tile[2] + step[2]
			if x >= 1 and x <= n and y >= 1 and y <= n then
				local key = BeamSim.key(x, y)
				if not seen[key] and not rocks[key] then
					seen[key] = true
					reached += 1
					table.insert(stack, { x, y })
				end
			end
		end
	end
	return reached == open
end

local function connectedAtEverySize(rocks: { [number]: boolean }, entry: BeamSim.Entry): boolean
	for n = Balance.START_YARD, MAX do
		if not connected(rocks, entry, n) then
			return false
		end
	end
	return true
end

local function build(seed: number, options: Options?): Terrain
	local rng = Rng.new(seed)
	local density = if options and options.rockDensity then options.rockDensity else Balance.yard.rockDensity
	local side = if options and options.entrySide and SIDES[options.entrySide] then options.entrySide else "W"
	-- The Sunseed must sit inside the smallest yard, and away from its corners.
	local index = if options and options.entryIndex
		then math.clamp(math.floor(options.entryIndex), 1, Balance.START_YARD)
		else rng:fork("entry"):nextInt(2, Balance.START_YARD - 1)
	-- West and north entries are natural for a yard that grows to the south-east. For east and
	-- south entries the Sunseed would have to move as the yard grows, so they are mapped onto
	-- the fixed edges instead.
	if side == "E" then
		side = "W"
	elseif side == "S" then
		side = "N"
	end
	local entry: BeamSim.Entry = { side = side, index = index }

	local reserved: { [number]: boolean } = {}
	for _, tile in entryRun(entry, MAX, Balance.yard.clearRun) do
		reserved[BeamSim.key(tile[1], tile[2])] = true
	end
	if options and options.keepClear then
		for _, tile in options.keepClear do
			reserved[BeamSim.key(tile[1], tile[2])] = true
		end
	end

	-- Geodes: one per band, never on the Sunseed's own line (so each needs at least one mirror).
	local geodes: { Geode } = {}
	local geodeAt: { [number]: boolean } = {}
	local geodeRng = rng:fork("geodes")
	local speciesRng = rng:fork("species")
	local usedSpecies: { [number]: boolean } = {}
	local previousBand = 0
	for bandIndex, band in Balance.yard.geodeBands do
		local candidates: { { number } } = {}
		for y = 1, band do
			for x = 1, band do
				local inPrevious = x <= previousBand and y <= previousBand
				local onEntryLine = if side == "W" then y == index else x == index
				local key = BeamSim.key(x, y)
				if not inPrevious and not onEntryLine and not reserved[key] then
					table.insert(candidates, { x, y })
				end
			end
		end
		if #candidates > 0 then
			local tile = geodeRng:pick(candidates)
			local fixed: number? = if options and options.species then options.species[bandIndex] else nil
			local species: number = fixed or speciesRng:nextInt(1, YardGen.SPECIES_COUNT)
			while fixed == nil and usedSpecies[species] do
				species = speciesRng:nextInt(1, YardGen.SPECIES_COUNT)
			end
			usedSpecies[species] = true
			local key = BeamSim.key(tile[1], tile[2])
			geodeAt[key] = true
			table.insert(geodes, { x = tile[1], y = tile[2], key = key, species = species })
		end
		previousBand = band
	end

	-- Rocks: try tiles in a seeded order, keeping a rock only if the yard stays fully connected
	-- at every size.
	local rocks: { [number]: boolean } = {}
	local eligible: { { number } } = {}
	for y = 1, MAX do
		for x = 1, MAX do
			local key = BeamSim.key(x, y)
			if not reserved[key] and not geodeAt[key] then
				table.insert(eligible, { x, y })
			end
		end
	end
	rng:fork("rocks"):shuffle(eligible)
	local target = math.floor(math.clamp(density, 0, 0.3) * MAX * MAX + 0.5)
	local placed = 0
	for _, tile in eligible do
		if placed >= target then
			break
		end
		local key = BeamSim.key(tile[1], tile[2])
		rocks[key] = true
		if connectedAtEverySize(rocks, entry) then
			placed += 1
		else
			rocks[key] = nil
		end
	end

	return {
		seed = seed,
		entry = entry,
		rocks = rocks,
		geodes = geodes,
		trait = if options and options.trait then options.trait else "plain",
	}
end

-- Terrain is immutable once built, so yards generated with default options are kept and shared.
-- Callers must not modify a Terrain.
local cache: { [number]: Terrain } = {}
local cached = 0
local CACHE_LIMIT = 256

function YardGen.generate(seed: number, options: Options?): Terrain
	if options ~= nil then
		return build(seed, options)
	end
	local terrain = cache[seed]
	if terrain == nil then
		if cached >= CACHE_LIMIT then
			table.clear(cache)
			cached = 0
		end
		terrain = build(seed, nil)
		cache[seed] = terrain
		cached += 1
	end
	return terrain
end

-- A round board's terrain options (Round Toy Contract 3.3). A board is generated from its seed with these options,
-- so the same board looks the same on every server and client.
export type BoardSpec = { seed: number, rockDensity: number, entrySide: string, entryIndex: number }

local BOARD_SIDES: { [string]: boolean } = { W = true, N = true }

local function isInteger(value: any, min: number, max: number): boolean
	return type(value) == "number" and value == value and value % 1 == 0 and value >= min and value <= max
end

-- A clean copy of `value` when it is a valid BoardSpec, else nil. Never throws.
function YardGen.boardSpec(value: any): BoardSpec?
	if type(value) ~= "table" then
		return nil
	end
	local seed, density, side, index = value.seed, value.rockDensity, value.entrySide, value.entryIndex
	if not isInteger(seed, 1, 2147483646) then
		return nil
	end
	if type(density) ~= "number" or density ~= density or density < 0 or density > 0.3 then
		return nil
	end
	if type(side) ~= "string" or not BOARD_SIDES[side] then
		return nil
	end
	if not isInteger(index, 1, Balance.START_YARD) then
		return nil
	end
	return { seed = seed, rockDensity = density, entrySide = side, entryIndex = index }
end

-- Board terrain, cached by its options: the client rebuilds its mirror on every `data`, and one generation costs a
-- few milliseconds. Callers must not modify a Terrain.
local boardCache: { [string]: Terrain } = {}
local boardCached = 0
local BOARD_CACHE_LIMIT = 64

function YardGen.board(spec: BoardSpec): Terrain
	local key = `{spec.seed}|{spec.rockDensity}|{spec.entrySide}|{spec.entryIndex}`
	local terrain = boardCache[key]
	if terrain == nil then
		if boardCached >= BOARD_CACHE_LIMIT then
			table.clear(boardCache)
			boardCached = 0
		end
		terrain = build(spec.seed, {
			rockDensity = spec.rockDensity,
			entrySide = spec.entrySide,
			entryIndex = spec.entryIndex,
		})
		boardCache[key] = terrain
		boardCached += 1
	end
	return terrain :: Terrain
end

-- The first yard every player gets. Fixed, so the first minute plays out the same for everyone:
-- the starting crystal sits at (3, 5) and one mirror at (3, 3) lights it.
local starterTerrain: Terrain? = nil

function YardGen.starter(): Terrain
	if starterTerrain == nil then
		starterTerrain = build(YardGen.STARTER_SEED, {
			entrySide = "W",
			entryIndex = 3,
			keepClear = { { 1, 3 }, { 2, 3 }, { 3, 3 }, { 4, 3 }, { 5, 3 }, { 3, 4 }, { 3, 5 } },
		})
	end
	return starterTerrain :: Terrain
end

-- True if a player piece may be placed on the tile (inside the yard, not a rock, not a geode).
function YardGen.isFree(terrain: Terrain, n: number, x: number, y: number): boolean
	if x < 1 or x > n or y < 1 or y > n then
		return false
	end
	local key = BeamSim.key(x, y)
	if terrain.rocks[key] then
		return false
	end
	for _, geode in terrain.geodes do
		if geode.key == key then
			return false
		end
	end
	return true
end

return YardGen
