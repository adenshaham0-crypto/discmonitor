--!strict
-- Every tuning number of the game lives here so balance changes are data changes.
-- Design intent and pacing targets: vault/02 Design/Economy and Balance.md and Beam Rules.md.
-- The costs are fitted with scripted players (tools/lab); nothing here has been tuned on people.

local Balance = {}

-- Yard grid ------------------------------------------------------------------------------------
Balance.START_YARD = 5
Balance.MAX_YARD = 11
-- A tile's key is (y - 1) * GRID_STRIDE + x. The stride is larger than MAX_YARD so keys stay
-- stable when a yard grows.
Balance.GRID_STRIDE = 16

-- Beam rules -----------------------------------------------------------------------------------
export type BeamRules = {
	runup: number, -- extra strength per tile travelled
	prismPower: number, -- power of each branch leaving a prism
	lensMult: number, -- strength multiplier while the beam is focused
	lensTiles: number, -- how many tiles past a lens the beam stays focused
	crossMult: number, -- multiplier on a crystal lit on both axes (1 = just the two passes)
	geodeShare: number, -- a geode's value per pass, as a share of the tier values of all lit crystals
	minPower: number, -- a branch weaker than this ends
	maxSegments: number, -- hard cap on beam segments per trace
}

Balance.beam = {
	runup = 0.03,
	prismPower = 0.7,
	lensMult = 2,
	lensTiles = 6,
	crossMult = 1,
	geodeShare = 0.1,
	minPower = 0.01,
	maxSegments = 256,
} :: BeamRules

-- Crystals -------------------------------------------------------------------------------------
Balance.MAX_TIER = 16
-- Glow per second of a tier-n crystal at power 1 and reach 0. About x3 per tier: small steps
-- bought often, rather than a few big ones with long waits in between.
Balance.crystalRate =
	{ 1, 3, 9, 28, 80, 250, 750, 2250, 6500, 20000, 60000, 180000, 550000, 1600000, 4750000, 14000000 }
-- crystalUpgradeCost[t] is the price of taking one crystal from tier t to tier t + 1.
-- Fitted by tools/lab/fit.luau; never edited by hand (D16). Last refit: 2026-12-15, for the
-- first-ten-minutes targets of D28. The last five were left as they were (frozen by D29).
Balance.crystalUpgradeCost = {
	250,
	1200,
	5500,
	25000,
	110000,
	500000,
	2250000,
	9750000,
	42500000,
	175000000,
	750000000,
	3250000000,
	14000000000,
	60000000000,
	275000000000,
}
Balance.crystal = { baseCost = 10, growth = 1.18 }

-- Other pieces ---------------------------------------------------------------------------------
-- The base costs of prisms, lenses and tunnels, and every expandCost below, are worked out from
-- the upgrade costs by the rules in tools/lab/Derive.luau and printed by tools/lab/fit.luau. The
-- pacing spec fails if they stop agreeing, so change the rule and refit instead of editing them.
Balance.mirror = { free = 3, baseCost = 25, growth = 1.6 }
-- `free` prisms are handed over, not bought (see unlockGift), and the price ladder starts
-- counting after them, the same way it does for the free mirrors.
Balance.prism = { free = 1, baseCost = 600000, growth = 8 }
Balance.lens = { baseCost = 75000, growth = 10 }
Balance.tunnel = { baseCost = 330000, growth = 20, unlockSunrises = 1 }

-- How many of each piece a yard of a given size may hold.
export type Caps = { mirror: number, crystal: number, prism: number, lens: number, tunnel: number }

Balance.caps = {
	[5] = { mirror = 8, crystal = 6, prism = 0, lens = 0, tunnel = 0 },
	[6] = { mirror = 9, crystal = 9, prism = 0, lens = 0, tunnel = 1 },
	[7] = { mirror = 10, crystal = 12, prism = 1, lens = 0, tunnel = 1 },
	[8] = { mirror = 11, crystal = 16, prism = 2, lens = 1, tunnel = 1 },
	[9] = { mirror = 12, crystal = 20, prism = 3, lens = 2, tunnel = 2 },
	[10] = { mirror = 13, crystal = 25, prism = 4, lens = 2, tunnel = 2 },
	[11] = { mirror = 14, crystal = 30, prism = 4, lens = 3, tunnel = 2 },
} :: { [number]: Caps }

-- expandCost[n] is the price of growing the yard to n x n.
Balance.expandCost = {
	[6] = 250,
	[7] = 3600,
	[8] = 22000,
	[9] = 39000000,
	[10] = 3000000000,
	[11] = 56000000000,
} :: { [number]: number }

-- Free pieces that arrive in the bag when the yard grows to a size, by bag code. This is the
-- reward behind the goal "Grow to 7x7: unlocks Prisms" (D28). It happens again in every run,
-- because a Sunrise starts the yard small and empty again. Not for tunnels (they come in pairs).
Balance.unlockGift = {
	[7] = { p = 1 },
} :: { [number]: { [string]: number } }

-- Yard generation ------------------------------------------------------------------------------
Balance.yard = {
	rockDensity = 0.08,
	-- Each geode is placed inside the square of this size and outside the previous one, so a
	-- growing yard keeps uncovering new ones.
	geodeBands = { 5, 8, 11 },
	-- Tiles in front of the Sunseed that are always free of rocks.
	clearRun = 3,
}

-- Multipliers ----------------------------------------------------------------------------------
Balance.multiplier = {
	perRay = 0.10,
	doubleGlowPass = 2,
	plusPerk = 1.10,
	aurora = 2,
	sparkPost = 0.05,
	sparkPostMax = 0.25,
	friend = 0.10,
	friendMax = 0.30,
	atlasPage = 0.05,
}

-- Stars, Beacon, Aurora ------------------------------------------------------------------------
-- The scripted first minute (D27). Seconds from the moment the player can see the yard.
-- The Toy's first-minute chunk adds its other delays here (D54 item 26).
Balance.firstMinute = {
	-- When the first star ever lands. It waits until it is caught.
	starAt = 45,
}

Balance.star = {
	intervalMin = 50,
	intervalMax = 80,
	lifetime = 30,
	rewardSeconds = 20,
	minReward = 25,
	firstReward = 250,
	chargedMult = 2,
	streakStep = 0.05,
	streakMax = 0.5,
}

Balance.beacon = {
	chargesPerPlayer = 10,
	chargedCatch = 2,
	auroraSeconds = 180,
	boughtAuroraSeconds = 600,
	queueCapSeconds = 3600,
}

Balance.meteorShower = { everySeconds = 600, lastsSeconds = 60, rateMult = 3 }

-- Sunrise --------------------------------------------------------------------------------------
-- rays gained = floor(raysAtThreshold x sqrt(run Glow / threshold)), available from the threshold.
Balance.sunrise = { threshold = 20000000000, raysAtThreshold = 5, yardChoices = 3 }

-- Atlas ---------------------------------------------------------------------------------------
-- A species is recorded once its geode has been lit for `seconds` of play time in total.
Balance.atlas = { species = 48, perPage = 8, seconds = 600 }

-- Away earnings --------------------------------------------------------------------------------
Balance.lantern = { hours = 8, passHours = 24, rate = 1.0 }

-- Time Skips -----------------------------------------------------------------------------------
Balance.timeSkip = { skip_15m = 900, skip_1h = 3600, skip_8h = 28800 } :: { [string]: number }
Balance.timeSkipDailyLimit = 5

Balance.starterKit = { mirrors = 3, lenses = 1, glow = 5000 }

return Balance
