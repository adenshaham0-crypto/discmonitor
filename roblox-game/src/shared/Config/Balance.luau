--!strict
-- Every tuning number of the game lives here so balance changes are data changes.
-- Design intent and pacing targets: vault/02 Design/Economy and Balance.md and Beam Rules.md.
-- All values are first guesses until the economy bot and layout solver have confirmed them.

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
	geodeMult: number, -- a geode pays this many times a crystal of its tier
	minPower: number, -- a branch weaker than this ends
	maxSegments: number, -- hard cap on beam segments per trace
}

Balance.beam = {
	runup = 0.03,
	prismPower = 0.7,
	lensMult = 2,
	lensTiles = 6,
	crossMult = 1,
	geodeMult = 3,
	minPower = 0.01,
	maxSegments = 256,
} :: BeamRules

-- Crystals -------------------------------------------------------------------------------------
Balance.MAX_TIER = 10
-- Glow per second of a tier-n crystal at power 1 and reach 0.
Balance.crystalRate = { 1, 6, 40, 250, 1600, 10000, 65000, 420000, 2700000, 18000000 }
-- crystalUpgradeCost[t] is the price of taking one crystal from tier t to tier t + 1.
Balance.crystalUpgradeCost = { 120, 1500, 20000, 250000, 3200000, 40000000, 520000000, 6800000000, 90000000000 }
Balance.crystal = { baseCost = 10, growth = 1.18 }

-- A geode's tier is the player's best crystal tier plus this.
Balance.geode = { tierBonus = 0 }

-- Other pieces ---------------------------------------------------------------------------------
Balance.mirror = { free = 3, baseCost = 25, growth = 1.6 }
Balance.prism = { baseCost = 5000, growth = 8 }
Balance.lens = { baseCost = 100000, growth = 10 }
Balance.tunnel = { baseCost = 2000000, growth = 20, unlockSunrises = 1 }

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
	[7] = 6000,
	[8] = 150000,
	[9] = 4000000,
	[10] = 120000000,
	[11] = 4000000000,
} :: { [number]: number }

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
Balance.star = {
	intervalMin = 50,
	intervalMax = 80,
	lifetime = 30,
	rewardSeconds = 60,
	minReward = 25,
	firstReward = 250,
	chargedMult = 3,
	streakStep = 0.10,
	streakMax = 1.0,
}

Balance.beacon = {
	chargesPerPlayer = 6,
	chargedCatch = 2,
	auroraSeconds = 180,
	boughtAuroraSeconds = 600,
	queueCapSeconds = 3600,
}

Balance.meteorShower = { everySeconds = 600, lastsSeconds = 60, rateMult = 3 }

-- Sunrise --------------------------------------------------------------------------------------
Balance.sunrise = { threshold = 25000000, yardChoices = 3 }

-- Away earnings --------------------------------------------------------------------------------
Balance.lantern = { hours = 8, passHours = 24, rate = 1.0 }

-- Time Skips -----------------------------------------------------------------------------------
Balance.timeSkip = { skip_15m = 900, skip_1h = 3600, skip_8h = 28800 } :: { [string]: number }
Balance.timeSkipDailyLimit = 5

Balance.starterKit = { mirrors = 3, lenses = 1, glow = 5000 }

return Balance
