--!strict
-- Costs: what things cost and how many a yard may hold. Pure functions of Balance.

local Balance = require("../Config/Balance")

local Costs = {}

Costs.KINDS = { "crystal", "mirror", "prism", "lens", "tunnel" }

local function round(value: number): number
	return math.floor(value + 0.5)
end

-- Price of the next piece of `kind` when `owned` are already owned (tunnels are owned in pairs).
-- nil for an unknown kind.
function Costs.piece(kind: string, owned: number): number?
	local count = math.max(0, owned)
	if kind == "crystal" then
		return round(Balance.crystal.baseCost * Balance.crystal.growth ^ count)
	elseif kind == "mirror" then
		return round(Balance.mirror.baseCost * Balance.mirror.growth ^ math.max(0, count - Balance.mirror.free))
	elseif kind == "prism" then
		-- The free prisms are gifts (Balance.unlockGift); the ladder starts after them.
		return round(Balance.prism.baseCost * Balance.prism.growth ^ math.max(0, count - Balance.prism.free))
	elseif kind == "lens" then
		return round(Balance.lens.baseCost * Balance.lens.growth ^ count)
	elseif kind == "tunnel" then
		return round(Balance.tunnel.baseCost * Balance.tunnel.growth ^ count)
	end
	return nil
end

-- Price of taking a crystal from `tier` to the next one; nil at the top tier.
function Costs.upgrade(tier: number): number?
	return Balance.crystalUpgradeCost[tier]
end

-- Price of growing a yard of `size` by one; nil when it is already as large as it gets.
function Costs.expand(size: number): number?
	return Balance.expandCost[size + 1]
end

-- How many of `kind` a yard of `size` may own (tunnels in pairs).
function Costs.cap(kind: string, size: number): number
	local caps = Balance.caps[size]
	if caps == nil then
		return 0
	elseif kind == "crystal" then
		return caps.crystal
	elseif kind == "mirror" then
		return caps.mirror
	elseif kind == "prism" then
		return caps.prism
	elseif kind == "lens" then
		return caps.lens
	elseif kind == "tunnel" then
		return caps.tunnel
	end
	return 0
end

-- Tunnels need a Sunrise; everything else is available as soon as the yard has room for one.
function Costs.unlocked(kind: string, size: number, sunrises: number): boolean
	if kind == "tunnel" and sunrises < Balance.tunnel.unlockSunrises then
		return false
	end
	return Costs.cap(kind, size) > 0
end

return Costs
