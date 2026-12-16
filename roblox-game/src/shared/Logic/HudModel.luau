--!strict
-- HudModel: what the HUD shows, worked out from the mirror session and the Glow on screen.
--
-- Pure, so the rules behind every number and every greyed button have a Lune spec. Client/UI/Hud only draws
-- what this returns (Yard Toy Contract chunk 3). Prices and caps come from Game.price, Game.owned, Costs and
-- Game.upgradePrice, the same code the server enforces. `glow` is the Glow the server has already paid
-- (SessionController.paidGlow: the last sample plus whole seconds of income), not session.data.glow, which is
-- only as fresh as the last `data` write, and not the smooth counter, which runs up to one second of income ahead
-- of what the server will accept (contract 4.5 and its chunk 3 note).

local BeamSim = require("./BeamSim")
local Costs = require("./Costs")
local Game = require("./Game")
local Layout = require("./Layout")
local Format = require("../Util/Format")

local HudModel = {}

-- The tray buttons of chunk 3, top to bottom. Chunk 4 adds prism and lens.
HudModel.TRAY_KINDS = { "mirror", "crystal" }

-- A rate change smaller than this is not shown (it is rounding, not a change).
HudModel.POP_EPSILON = 1e-6

export type Tray = {
	kind: string,
	price: number?, -- the price of the next one; nil for an unknown kind
	owned: number, -- placed and in the bag
	cap: number, -- how many this yard may own
	inBag: number, -- owned but not placed: placing one of these is free
	atCap: boolean, -- owned >= cap: no more can be bought
	affordable: boolean, -- the next one can be paid for with `glow`
	usable: boolean, -- a tap on a free tile can put one down now: from the bag, or bought
}

export type Bar = {
	x: number,
	y: number,
	kind: string, -- the kind of the selected piece
	upgrade: boolean, -- show Upgrade: the piece is a crystal
	upgradePrice: number?, -- nil at the top tier
	canUpgrade: boolean, -- upgradePrice is not nil and `glow` pays it
}

local function inBag(session: Game.Session, kind: string): number
	local total = 0
	for code, count in session.data.bag do
		local piece = Layout.fromBagCode(code)
		if piece ~= nil and piece.kind == kind and count > 0 then
			total += count
		end
	end
	return total
end

-- The tray button of one kind. Not usable when the bag holds none of that kind and the next one is either
-- past the cap or more than `glow`.
function HudModel.tray(session: Game.Session, kind: string, glow: number): Tray
	local owned = Game.owned(session, kind)
	local cap = Costs.cap(kind, session.data.yardSize)
	local price = Game.price(session, kind)
	local bag = inBag(session, kind)
	local atCap = owned >= cap
	local affordable = price ~= nil and glow >= price
	return {
		kind = kind,
		price = price,
		owned = owned,
		cap = cap,
		inBag = bag,
		atCap = atCap,
		affordable = affordable,
		usable = bag > 0 or (not atCap and affordable),
	}
end

-- The selected-piece bar for the piece on (x, y), or nil when nothing is selected or the tile is empty.
function HudModel.bar(session: Game.Session, x: number?, y: number?, glow: number): Bar?
	if x == nil or y == nil then
		return nil
	end
	local piece = session.pieces[BeamSim.key(x, y)]
	if piece == nil then
		return nil
	end
	local isCrystal = piece.kind == "crystal"
	local price = if isCrystal then Game.upgradePrice(session, x, y) else nil
	return {
		x = x,
		y = y,
		kind = piece.kind,
		upgrade = isCrystal,
		upgradePrice = price,
		canUpgrade = price ~= nil and glow >= price,
	}
end

-- Glow for the counter. It is cut down, never rounded up, so it never shows more than the smooth value, and keeps enough digits to stay within one second of income of the server's value: one decimal
-- under 1000 (cut down, not rounded), whole numbers with commas under ten million, then 12.34M and so on.
function HudModel.glowText(glow: number): string
	if glow ~= glow then
		return "0"
	end
	local value = math.max(glow, 0)
	if value < 1000 then
		local tenths = math.floor(value * 10 + 1e-9)
		local whole, tenth = tenths // 10, tenths % 10
		return if tenth == 0 then string.format("%d", whole) else string.format("%d.%d", whole, tenth)
	elseif value < 1e7 then
		return Format.commas(math.floor(value))
	end
	return Format.abbreviate(value, 2)
end

-- A price or a rate: up to two decimals, then 1.2K, 3.45M and so on (Format.abbreviate).
function HudModel.number(value: number): string
	return Format.abbreviate(value, 2)
end

-- The rate under the counter: Glow per second.
function HudModel.rateText(rate: number): string
	return HudModel.number(rate) .. "/s"
end

-- The text that pops next to the rate after a change: "+1.15" or "-1.15". nil when nothing changed.
function HudModel.popText(before: number, after: number): string?
	local delta = after - before
	if delta ~= delta or math.abs(delta) < HudModel.POP_EPSILON then
		return nil
	end
	local text = HudModel.number(math.abs(delta))
	if text == "0" then
		return nil
	end
	return (if delta > 0 then "+" else "-") .. text
end

return HudModel
