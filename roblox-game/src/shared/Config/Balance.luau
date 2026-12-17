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
Balance.tunnel = { baseCost = 360000, growth = 20, unlockSunrises = 1 }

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
	-- The ghost mirror of the first-minute hint (Onboarding.cue rule 1, polish pass 1): the tile and orientation
	-- ("\") of the first mirror that lights the starter crystal.
	ghost = { x = 3, y = 3, o = 1 },
	-- Teaching past the first mirror (D59; build/pass2/spec.md 3.4). Cues are derived from state; nothing is saved.
	-- No Glow threshold ends them: the walk ends itself, and the buy cue stops once a crystal has been upgraded.
	teach = {
		-- Seconds after the yard is visible before the walk's mirror steps show (D27: the crossing within 2 minutes).
		mirrorFrom = 20,
		idle = 12, -- seconds without input before the tray or upgrade cue shows
		-- Play's Pulse waits while the walk is in progress, at most this many seconds after the yard is visible.
		pulseAfter = 120,
		-- The starter crossing, in this order; the income never drops (1.15 > 2.21 > 2.21 > 2.21 > 2.50 > 3.80).
		walk = {
			{ kind = "crystal", x = 2, y = 3 },
			{ kind = "mirror", x = 4, y = 3, o = 1 },
			{ kind = "mirror", x = 4, y = 5, o = 0 },
			{ pickup = true, x = 3, y = 3 },
			{ kind = "mirror", x = 2, y = 5, o = 1 },
		},
		roundCueRounds = 1, -- the round cue shows while the saved history.n is below this
	},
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

-- Rounds (Round Toy Contract 3.2) ---------------------------------------------------------------
-- Every value is a guess unless the contract marks it measured; the R3 recordings and the Round Toy gate set them.
-- `pool` holds the filter values tools/lab/boards.luau builds the board pool with (Round Toy Contract 3.6), so the
-- game and the builder cannot disagree.
export type RoundRecipe = { n: number, tray: { [string]: number }, length: number }

Balance.round = {
	countdown = 3, -- seconds of 3-2-1 before edits open
	recipes = {
		tight5 = { n = 5, tray = { m = 5, c1 = 4 }, length = 120 },
		classic5 = { n = 5, tray = { m = 8, c1 = 6 }, length = 150 },
	} :: { [string]: RoundRecipe },
	order = { "tight5", "classic5" }, -- unlock order (R2)
	bronzeMin = 200, -- Bronze = clamp(greedy points)
	bronzeMax = 400,
	silverMin = 500, -- Silver = clamp(pops-then-pairs points)
	silverMax = 700,
	gold = 850,
	sun = 1000,
	scaleMax = 1100, -- top of the score bar
	goldTimer = 15, -- the timer turns gold in the last 15 s
	paceShare = 0.8, -- the pace line reaches the board's Silver line at 80% of the round
	playAfterGlow = 40, -- the Play button appears at this lifetime Glow
	stallSeconds = 10, -- guided round: a hint shows after 10 s without a gain or a hint (R2)
	unlockClassic = 2, -- rounds with a medal needed for Classic 5 (R2)
	firstEasy = 2, -- the first rounds are easy Tight 5 boards (R2)
	mix = { easy = 0.4, medium = 0.4, hard = 0.2 }, -- (R2)
	hintMax = 8, -- guided round: at most this many hints per round (D59)
	-- Glow from a finished round, in seconds of the yard's base rate (D59; Competitive Rounds Proposal 175-179)
	reward = {
		seconds = { none = 0, bronze = 120, silver = 180, gold = 240, sun = 300 },
		firstRound = 180, -- the first round that scores (no earlier recorded round scored) pays at least this
		fullPerDay = 15, -- rounds per UTC day paid in full
		lateShare = 0.25, -- share paid for each later round that day
	},
	pool = {
		candidates = 120,
		count = 60,
		agree = 0.02, -- two batch bests within 2% make par
		batch = 12, -- restarts per batch
		maxBatches = 4,
		iterations = 40000, -- the Solver's default
		lineMax = 0.55, -- reject a board whose straight line earns this share of par or more
		mashMax = 0.90, -- reject a board where 3,000 random kept edits reach this share of par
		spread = 0.10, -- drop pars under the 10th or over the 90th percentile
		guideSteps = 8, -- a guided board's Silver bot lights a crossing within this many steps
		maxBotEdits = 200, -- the Silver bot stops after this many edits
	},
}

return Balance
