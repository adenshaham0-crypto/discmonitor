--!strict
-- FxModel: what changed between two drawings of the local yard, as the events FxController celebrates
-- (build/polish/spec.md 2.5 and 4.2, D57).
--
-- Pure and stateless. A Snapshot is a deep copy of what a drawing showed (no table is shared with the session, so a
-- later edit of the mirror cannot change it); diff compares two of them. A change of seed, size or mode is a `swap`
-- and nothing else: the Fade cover hides it. Otherwise the pieces give placed, removed, flipped and upgraded in key
-- order, then every crystal the edit lit gives `lit`, with the delay at which the regrowing beam's head reaches it
-- and its order in the chain (1 is the first to light; capped at MAX_CHAIN, which caps the chime's pitch), then every
-- crystal it left dark gives `unlit`.
--
-- The causality beat: after an edit the beam appears to regrow from the first segment that changed, its head moving
-- at HEAD_SPEED studs per second, faster when needed so that the whole regrow takes at most MAX_REGROW seconds.
-- regrow gives each new segment the delay at which the head reaches its start: the distance along the beam from the
-- first changed segment's start. litDelay gives a tile the delay at which the head reaches it.
--
-- A refused optimistic edit rolls back through the same diff: the mirror is rebuilt, a refused place gives
-- `removed` plus `unlit`, which never celebrate.

local BeamSim = require("./BeamSim")
local Game = require("./Game")
local YardBlueprint = require("../World/YardBlueprint")

local FxModel = {}

export type Snapshot = {
	seed: number,
	size: number,
	mode: string,
	layout: string,
	pieces: { [number]: { kind: string, o: number?, tier: number? } },
	lit: { [number]: number },
	segments: { BeamSim.Segment },
}

export type EventKind = "placed" | "removed" | "flipped" | "upgraded" | "lit" | "unlit" | "swap"

export type Event = {
	kind: EventKind,
	key: number?,
	x: number?,
	y: number?,
	pieceKind: string?,
	tier: number?,
	order: number?,
	delay: number?,
}

FxModel.HEAD_SPEED = 140
FxModel.MAX_REGROW = 1.2
FxModel.MAX_CHAIN = 8

local TILE = YardBlueprint.TILE

-- What the session's drawing shows, copied. `lit` holds every crystal of result.pay, with what it pays.
function FxModel.snapshot(session: Game.Session, mode: string): Snapshot
	local data = session.data
	local pieces: { [number]: { kind: string, o: number?, tier: number? } } = {}
	for key, piece in session.pieces do
		pieces[key] = { kind = piece.kind, o = piece.o, tier = piece.tier }
	end
	local lit: { [number]: number } = {}
	for key, value in session.result.pay do
		local piece = session.pieces[key]
		if piece ~= nil and piece.kind == "crystal" then
			lit[key] = value
		end
	end
	local segments: { BeamSim.Segment } = {}
	for index, segment in session.result.segments do
		segments[index] = { x1 = segment.x1, y1 = segment.y1, x2 = segment.x2, y2 = segment.y2, power = segment.power }
	end
	return {
		seed = data.yardSeed,
		size = data.yardSize,
		mode = mode,
		layout = data.layout,
		pieces = pieces,
		lit = lit,
		segments = segments,
	}
end

local function sameSegment(a: BeamSim.Segment, b: BeamSim.Segment): boolean
	return a.x1 == b.x1 and a.y1 == b.y1 and a.x2 == b.x2 and a.y2 == b.y2 and a.power == b.power
end

-- A segment's length in studs (segments run along one axis).
local function studs(segment: BeamSim.Segment): number
	return (math.abs(segment.x2 - segment.x1) + math.abs(segment.y2 - segment.y1)) * TILE
end

-- The first segment that differs from the old drawing's (nil when none does), the delay at which the regrowing head
-- reaches the start of every segment from there on, and the head's speed in studs per second. A segment's start is
-- reached along the segment that leads into it: the nearest earlier segment that ends where it starts (the one
-- before it, after a tunnel's jump). One that starts on an unchanged segment starts at once.
function FxModel.regrow(
	oldSegments: { BeamSim.Segment },
	newSegments: { BeamSim.Segment }
): (number?, { [number]: number }, number)
	local starts: { [number]: number } = {}
	local first: number? = nil
	for index, segment in newSegments do
		local old = oldSegments[index]
		if old == nil or not sameSegment(old, segment) then
			first = index
			break
		end
	end
	if first == nil then
		return nil, starts, FxModel.HEAD_SPEED
	end
	local from = first :: number

	local total = 0
	for index = from, #newSegments do
		total += studs(newSegments[index])
	end
	local speed = math.max(FxModel.HEAD_SPEED, total / FxModel.MAX_REGROW)

	local distance: { [number]: number } = {}
	for index = from, #newSegments do
		local segment = newSegments[index]
		local along = 0
		if index > from then
			local lead: number? = nil
			for earlier = index - 1, 1, -1 do
				local candidate = newSegments[earlier]
				if candidate.x2 == segment.x1 and candidate.y2 == segment.y1 then
					lead = earlier
					break
				end
			end
			local leader = lead or index - 1
			if leader >= from then
				along = distance[leader] + studs(newSegments[leader])
			end
		end
		distance[index] = along
		starts[index] = along / speed
	end
	return first, starts, speed
end

-- How far along `segment` tile (x, y) lies, in tiles, or nil when the segment does not pass over it.
local function alongSegment(segment: BeamSim.Segment, x: number, y: number): number?
	if segment.y1 == segment.y2 and y == segment.y1 then
		if x >= math.min(segment.x1, segment.x2) and x <= math.max(segment.x1, segment.x2) then
			return math.abs(x - segment.x1)
		end
	elseif segment.x1 == segment.x2 and x == segment.x1 then
		if y >= math.min(segment.y1, segment.y2) and y <= math.max(segment.y1, segment.y2) then
			return math.abs(y - segment.y1)
		end
	end
	return nil
end

-- The delay at which the regrowing head reaches tile (x, y): 0 when an unchanged segment (one before `first`) or no
-- regrow at all reaches it, else the earliest arrival over the new segments that pass over it.
function FxModel.litDelay(
	newSegments: { BeamSim.Segment },
	first: number?,
	starts: { [number]: number },
	speed: number,
	x: number,
	y: number
): number
	if first == nil then
		return 0
	end
	local best = math.huge
	for index, segment in newSegments do
		local along = alongSegment(segment, x, y)
		if along == nil then
			continue
		end
		if index < first then
			return 0
		end
		local start = starts[index]
		if start ~= nil then
			best = math.min(best, start + along * TILE / speed)
		end
	end
	return if best == math.huge then 0 else best
end

-- The keys of `a` and of `b`, once each, ascending.
local function sortedKeys(a: { [number]: any }, b: { [number]: any }?): { number }
	local keys: { number } = {}
	for key in a do
		table.insert(keys, key)
	end
	if b ~= nil then
		for key in b do
			if a[key] == nil then
				table.insert(keys, key)
			end
		end
	end
	table.sort(keys)
	return keys
end

local function pieceEvent(kind: EventKind, key: number, piece: { kind: string, o: number?, tier: number? }): Event
	local x, y = BeamSim.xy(key)
	return {
		kind = kind,
		key = key,
		x = x,
		y = y,
		pieceKind = piece.kind,
		tier = if piece.kind == "crystal" then piece.tier or 1 else nil,
	}
end

-- The events between two drawings (see the header).
function FxModel.diff(old: Snapshot?, new: Snapshot): { Event }
	if old == nil or old.seed ~= new.seed or old.size ~= new.size or old.mode ~= new.mode then
		return { { kind = "swap" } }
	end
	local events: { Event } = {}

	for _, key in sortedKeys(old.pieces, new.pieces) do
		local before, after = old.pieces[key], new.pieces[key]
		if before == nil and after ~= nil then
			table.insert(events, pieceEvent("placed", key, after))
		elseif before ~= nil and after == nil then
			table.insert(events, pieceEvent("removed", key, before))
		elseif before ~= nil and after ~= nil then
			if before.kind ~= after.kind then
				-- Another piece on this tile (a move that swapped two pieces).
				table.insert(events, pieceEvent("placed", key, after))
			elseif (after.kind == "mirror" or after.kind == "prism") and (before.o or 0) ~= (after.o or 0) then
				table.insert(events, pieceEvent("flipped", key, after))
			elseif after.kind == "crystal" and (after.tier or 1) > (before.tier or 1) then
				table.insert(events, pieceEvent("upgraded", key, after))
			end
		end
	end

	local first, starts, speed = FxModel.regrow(old.segments, new.segments)
	local lit: { Event } = {}
	for _, key in sortedKeys(new.lit) do
		if old.lit[key] == nil then
			local event = pieceEvent("lit", key, new.pieces[key] or { kind = "crystal" })
			event.delay = FxModel.litDelay(new.segments, first, starts, speed, event.x :: number, event.y :: number)
			table.insert(lit, event)
		end
	end
	table.sort(lit, function(a: Event, b: Event): boolean
		local da, db = a.delay :: number, b.delay :: number
		if da ~= db then
			return da < db
		end
		return (a.key :: number) < (b.key :: number)
	end)
	for index, event in lit do
		event.order = math.min(index, FxModel.MAX_CHAIN)
		table.insert(events, event)
	end

	for _, key in sortedKeys(old.lit) do
		if new.lit[key] == nil then
			table.insert(events, pieceEvent("unlit", key, old.pieces[key] or { kind = "crystal" }))
		end
	end
	return events
end

return FxModel
