--!strict
-- Derive: every price that is not an upgrade price, worked out from the upgrade prices, so one
-- fitted table drives the whole curve (D16). tools/lab/fit.luau applies these rules while it
-- fits and prints the result to paste into Balance; the pacing spec checks that Balance still
-- agrees with them, so nobody edits one of these prices by hand.

local Balance = require("../../src/shared/Config/Balance")

local Derive = {}

export type Prices = {
	expand: { [number]: number },
	prism: number,
	lens: number,
	tunnel: number,
}

-- `c[t]` is the price of taking a crystal from tier t to tier t + 1.
function Derive.prices(c: { number }): Prices
	return {
		expand = {
			-- The first star pays at least 250 Glow (Balance.star.firstReward): exactly this.
			[6] = 250,
			-- A bigger yard costs a few upgrades of the tier the player is on when it should
			-- arrive. The first ten minutes are meant to bring something new about every three
			-- minutes (D28): 6x6 in the first minute, 7x7 (with its free prism) at about minute
			-- 3 to 4, 8x8 at about minute 6 to 7.
			[7] = 3 * c[2],
			[8] = 4 * c[3],
			-- Unchanged by D28: about minutes 22, 58 and 105 for the engaged player (the last one
			-- after the point where the first Sunrise becomes available).
			[9] = 4 * c[8],
			[10] = 4 * c[11],
			[11] = 4 * c[13],
		},
		-- The first prism is free (Balance.unlockGift), so this is the price of the second one.
		-- It is what the second prism cost before D28, so every paid prism costs what it did.
		prism = 24 * c[4],
		-- About three times the price of the 8x8 yard that unlocks it, so the first lens comes
		-- two to three minutes after that yard and not in the same breath.
		lens = 3 * c[4],
		-- Tunnels unlock only after the first Sunrise, which D29 leaves untuned until the Sunrise
		-- ladder (D30). So the tunnel price does not follow the refitted upgrade prices: it stays at
		-- what it was before the D28 refit.
		tunnel = 360000,
	}
end

-- Writes the derived prices into Balance (in memory only).
function Derive.apply()
	local prices = Derive.prices(Balance.crystalUpgradeCost)
	for size, cost in prices.expand do
		Balance.expandCost[size] = cost
	end
	Balance.prism.baseCost = prices.prism
	Balance.lens.baseCost = prices.lens
	Balance.tunnel.baseCost = prices.tunnel
end

return Derive
