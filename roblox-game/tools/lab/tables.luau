--!strict
-- Prints the economy tables straight from Balance, as Markdown, for the vault.
--   lune run tools/lab/tables.luau
local Balance = require("../../src/shared/Config/Balance")
local Costs = require("../../src/shared/Logic/Costs")
local Format = require("../../src/shared/Util/Format")

local function short(value: number): string
	return Format.abbreviate(value)
end

print("### Crystal tiers\n")
print("| Tier | Glow/s | Upgrade to reach it |")
print("|---|---|---|")
for tier = 1, Balance.MAX_TIER do
	local cost = if tier == 1 then "bought as tier 1" else short(Balance.crystalUpgradeCost[tier - 1])
	print(`| {tier} | {short(Balance.crystalRate[tier])} | {cost} |`)
end

print("\n### Pieces\n")
print("| Piece | First one | Each further one | Unlocks |")
print("|---|---|---|---|")
print(
	`| Crystal | {short(Costs.piece("crystal", 1) :: number)} (you start with one) | x{Balance.crystal.growth} | start |`
)
print(
	`| Mirror | {Balance.mirror.free} free, then {short(Balance.mirror.baseCost)} | x{Balance.mirror.growth} | start |`
)
local prismGiftSize = 0
for size, gift in Balance.unlockGift do
	if gift.p ~= nil then
		prismGiftSize = size
	end
end
print(
	`| Prism | {Balance.prism.free} free with the {prismGiftSize}x{prismGiftSize} yard, then {short(
		Balance.prism.baseCost
	)} | x{Balance.prism.growth} | 7x7 yard |`
)
print(`| Lens | {short(Balance.lens.baseCost)} | x{Balance.lens.growth} | 8x8 yard |`)
print(`| Tunnel pair | {short(Balance.tunnel.baseCost)} | x{Balance.tunnel.growth} | first Sunrise, 6x6 yard |`)

print("\n### Yard sizes\n")
print("| Yard | Cost to grow to it | Mirrors | Crystals | Prisms | Lenses | Tunnel pairs |")
print("|---|---|---|---|---|---|---|")
for size = Balance.START_YARD, Balance.MAX_YARD do
	local caps = Balance.caps[size]
	local cost = if size == Balance.START_YARD then "start" else short(Balance.expandCost[size])
	print(`| {size}x{size} | {cost} | {caps.mirror} | {caps.crystal} | {caps.prism} | {caps.lens} | {caps.tunnel} |`)
end
