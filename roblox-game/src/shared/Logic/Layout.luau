--!strict
-- Layout: the pieces a player has placed in their yard, and the compact text form used to save
-- them and to replicate them to other clients.
--
-- Text form: tokens joined by ";", each "<code>@<x>,<y>", sorted by tile.
--   m0 m1  mirror "/" and "\"        c1..c10  crystal of that tier
--   p0 p1  prism, side branch left / right     l  lens        t1..t4  tunnel end of that pair
-- Example: "m1@3,3;c1@3,5"

local Balance = require("../Config/Balance")
local BeamSim = require("./BeamSim")
local YardGen = require("./YardGen")

local Layout = {}

export type Piece = BeamSim.Cell
export type Pieces = { [number]: Piece }

Layout.MAX_TEXT_LENGTH = 2048
Layout.MAX_TUNNEL_ID = 4

function Layout.count(pieces: Pieces, kind: string): number
	local total = 0
	for _, piece in pieces do
		if piece.kind == kind then
			total += 1
		end
	end
	return total
end

-- Highest crystal tier among the pieces (1 when there are no crystals).
function Layout.bestTier(pieces: Pieces): number
	local best = 1
	for _, piece in pieces do
		if piece.kind == "crystal" and (piece.tier or 1) > best then
			best = piece.tier or 1
		end
	end
	return best
end

local function code(piece: Piece): string?
	if piece.kind == "mirror" then
		return if piece.o == 1 then "m1" else "m0"
	elseif piece.kind == "crystal" then
		return "c" .. tostring(piece.tier or 1)
	elseif piece.kind == "prism" then
		return if piece.o == 1 then "p1" else "p0"
	elseif piece.kind == "lens" then
		return "l"
	elseif piece.kind == "tunnel" then
		return "t" .. tostring(piece.id or 1)
	end
	return nil
end

-- The name a piece goes by while it is in the bag: its code without an orientation.
-- "m" mirror, "p" prism, "l" lens, "c1".."c10" crystal, "t1".."t4" tunnel end.
function Layout.bagCode(piece: Piece): string?
	if piece.kind == "mirror" then
		return "m"
	elseif piece.kind == "prism" then
		return "p"
	elseif piece.kind == "lens" then
		return "l"
	elseif piece.kind == "crystal" then
		return "c" .. tostring(piece.tier or 1)
	elseif piece.kind == "tunnel" then
		return "t" .. tostring(piece.id or 1)
	end
	return nil
end

-- The piece a bag code stands for, or nil if the code is not one.
function Layout.fromBagCode(bagCode: any, o: number?): Piece?
	if type(bagCode) ~= "string" or #bagCode > 3 then
		return nil
	end
	local orientation = if o == 1 then 1 else 0
	if bagCode == "m" then
		return { kind = "mirror", o = orientation }
	elseif bagCode == "p" then
		return { kind = "prism", o = orientation }
	elseif bagCode == "l" then
		return { kind = "lens" }
	end
	local letter, digits = string.match(bagCode, "^([ct])(%d+)$")
	local number = tonumber(digits)
	if letter == "c" and number ~= nil and number >= 1 and number <= Balance.MAX_TIER then
		return { kind = "crystal", tier = number }
	elseif letter == "t" and number ~= nil and number >= 1 and number <= Layout.MAX_TUNNEL_ID then
		return { kind = "tunnel", id = number }
	end
	return nil
end

function Layout.encode(pieces: Pieces): string
	local keys: { number } = {}
	for key in pieces do
		table.insert(keys, key)
	end
	table.sort(keys)
	local tokens: { string } = {}
	for _, key in keys do
		local token = code(pieces[key])
		if token ~= nil then
			local x, y = BeamSim.xy(key)
			table.insert(tokens, `{token}@{x},{y}`)
		end
	end
	return table.concat(tokens, ";")
end

local function parsePiece(token: string): Piece?
	local letter, digits = string.match(token, "^(%a)(%d*)$")
	if letter == nil then
		return nil
	end
	local number = tonumber(digits)
	if letter == "m" and (number == 0 or number == 1) then
		return { kind = "mirror", o = number }
	elseif letter == "p" and (number == 0 or number == 1) then
		return { kind = "prism", o = number }
	elseif letter == "c" and number ~= nil and number >= 1 and number <= Balance.MAX_TIER then
		return { kind = "crystal", tier = number }
	elseif letter == "l" and digits == "" then
		return { kind = "lens" }
	elseif letter == "t" and number ~= nil and number >= 1 and number <= Layout.MAX_TUNNEL_ID then
		return { kind = "tunnel", id = number }
	end
	return nil
end

-- Parses saved or replicated text. Returns nil and a reason for anything malformed, so corrupt
-- or hostile input can never become a half-valid layout.
function Layout.decode(text: any): (Pieces?, string?)
	if type(text) ~= "string" then
		return nil, "layout is not a string"
	end
	if #text > Layout.MAX_TEXT_LENGTH then
		return nil, "layout is too long"
	end
	local pieces: Pieces = {}
	if text == "" then
		return pieces, nil
	end
	for token in string.gmatch(text .. ";", "([^;]*);") do
		local pieceCode, xText, yText = string.match(token, "^(%a%d*)@(%d+),(%d+)$")
		if pieceCode == nil then
			return nil, `bad token "{token}"`
		end
		local piece = parsePiece(pieceCode)
		local x, y = tonumber(xText), tonumber(yText)
		if piece == nil or x == nil or y == nil then
			return nil, `bad piece "{token}"`
		end
		if x < 1 or x > Balance.MAX_YARD or y < 1 or y > Balance.MAX_YARD then
			return nil, `tile out of range in "{token}"`
		end
		local key = BeamSim.key(x, y)
		if pieces[key] ~= nil then
			return nil, `two pieces on tile {x},{y}`
		end
		pieces[key] = piece
	end
	return pieces, nil
end

-- The grid BeamSim traces: terrain and pieces inside the n x n yard. Pieces that sit outside the
-- yard, or on a rock or geode, are ignored rather than trusted.
function Layout.toGrid(n: number, terrain: YardGen.Terrain, pieces: Pieces): BeamSim.Grid
	local cells: { [number]: BeamSim.Cell } = {}
	for key, piece in pieces do
		local x, y = BeamSim.xy(key)
		if YardGen.isFree(terrain, n, x, y) then
			cells[key] = piece
		end
	end
	for key in terrain.rocks do
		local x, y = BeamSim.xy(key)
		if x <= n and y <= n then
			cells[key] = { kind = "rock" }
		end
	end
	for _, geode in terrain.geodes do
		if geode.x <= n and geode.y <= n then
			cells[geode.key] = { kind = "geode", id = geode.species }
		end
	end
	return { n = n, entry = terrain.entry, cells = cells }
end

return Layout
