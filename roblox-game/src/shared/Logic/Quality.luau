--!strict
-- Quality: the three graphics tiers and the governor that steps down between them (build/polish/spec.md 4.2 and 6).
--
-- Pure. SceneController (P1) picks the starting tier with Quality.initial and feeds every Heartbeat's dt to
-- Quality.sample; the scenery, the dress and the effects read their budgets from PARAMS. The governor only ever
-- steps down, one tier at a time, at most once per COOLDOWN seconds, and never below "low": a phone that cannot hold
-- the floor gets a lighter scene, and a fast one never oscillates.

local Quality = {}

export type Tier = "low" | "medium" | "high"
export type Params = {
	glints: number, -- star glints on the sea
	islets: number, -- islets around the plot (rows of the Scenery table)
	sheen: boolean, -- the ForceField sheen on the sea
	atmosphere: boolean, -- the GlowyardAtmosphere effect
	drift: number, -- drift motes per second
	lights: number, -- client PointLights on lit crystals
	sleeves: number, -- Beam sleeves on the beam
	motes: number, -- mote emitters on lit crystals
	bead: boolean, -- the bead that runs along the beam
	unlitCaps: boolean, -- glass caps on unlit crystals, and the mirror glints
	maxDress: number, -- persistent dress parts
	bloomSize: number, -- GlowyardBloom.Size
	animHz: number, -- the dress update rate (bead, regrow)
	burst: number, -- particles per ignition burst
}

Quality.TIERS = { "low", "medium", "high" } :: { Tier }

Quality.PARAMS = {
	low = {
		glints = 12,
		islets = 4,
		sheen = false,
		atmosphere = false,
		drift = 0,
		lights = 2,
		sleeves = 0,
		motes = 0,
		bead = false,
		unlitCaps = false,
		maxDress = 80,
		bloomSize = 18,
		animHz = 15,
		burst = 8,
	},
	medium = {
		glints = 28,
		islets = 6,
		sheen = true,
		atmosphere = true,
		drift = 3,
		lights = 6,
		sleeves = 24,
		motes = 6,
		bead = true,
		unlitCaps = true,
		maxDress = 140,
		bloomSize = 24,
		animHz = 30,
		burst = 16,
	},
	high = {
		glints = 48,
		islets = 6,
		sheen = true,
		atmosphere = true,
		drift = 6,
		lights = 12,
		sleeves = 40,
		motes = 12,
		bead = true,
		unlitCaps = true,
		maxDress = 220,
		bloomSize = 32,
		animHz = 60,
		burst = 24,
	},
} :: { [Tier]: Params }

-- The governor's window: it judges at least WINDOW seconds and at least MIN_FRAMES frames of play.
Quality.WINDOW = 5
Quality.MIN_FRAMES = 150
-- Seconds between two steps, and from the governor's start to its first step (the loading hitch is not judged).
Quality.COOLDOWN = 20
-- The average fps under which the governor steps down from each tier ("low" has none: it is the bottom).
Quality.FLOOR = { high = 50, medium = 30 } :: { [Tier]: number }

local RANK: { [Tier]: number } = { low = 1, medium = 2, high = 3 }

-- The starting tier: "medium" on a touch device, else "high", capped by the player's own Roblox graphics setting
-- (UserGameSettings.SavedQualityLevel.Value): 1..3 caps at "low", 4..6 at "medium"; 0 (automatic) and 7..10 do not
-- cap.
function Quality.initial(touch: boolean, savedLevel: number): Tier
	local start: Tier = if touch then "medium" else "high"
	local cap: Tier = "high"
	if savedLevel >= 1 and savedLevel < 4 then
		cap = "low"
	elseif savedLevel >= 4 and savedLevel < 7 then
		cap = "medium"
	end
	return if RANK[cap] < RANK[start] then cap else start
end

export type Governor = { tier: Tier, lastStep: number, samples: { { t: number, dt: number } } }

-- A governor at `tier`, started at time `now` (seconds, any clock that sample is given too).
function Quality.newGovernor(tier: Tier, now: number): Governor
	return { tier = tier, lastStep = now, samples = {} }
end

-- Records one frame (`dt` seconds long, ending at `now`) and returns the tier and whether it just changed.
-- The window keeps the frames of the last WINDOW seconds, but never fewer than the last MIN_FRAMES frames: a phone
-- at 20 fps needs 7.5 s for 150 frames, and the spec's "after 5 s and 150 frames below the floor" (section 6) asks
-- for both. The governor steps down one tier (never up, never below low) when now - lastStep >= COOLDOWN, the window
-- holds at least MIN_FRAMES frames covering at least WINDOW seconds, and its average fps (#samples / sum of dt) is
-- under FLOOR[tier]. A step clears the window. (Read literally, the 4.2 comment "keeps samples within WINDOW s" could
-- never hold 150 frames at 20 fps, where 7.1 requires a step; this reading meets both 4.2's numbers and section 6.)
function Quality.sample(g: Governor, dt: number, now: number): (Tier, boolean)
	if not (dt > 0) or dt == math.huge then
		return g.tier, false
	end
	local samples = g.samples
	table.insert(samples, { t = now, dt = dt })
	-- Drop frames older than the window while more than MIN_FRAMES remain.
	local drop = 0
	local count = #samples
	while count - drop > Quality.MIN_FRAMES and samples[drop + 1].t < now - Quality.WINDOW do
		drop += 1
	end
	if drop > 0 then
		table.move(samples, drop + 1, count, 1)
		for index = count - drop + 1, count do
			samples[index] = nil
		end
	end

	local floor: number? = Quality.FLOOR[g.tier]
	if floor == nil or now - g.lastStep < Quality.COOLDOWN or #samples < Quality.MIN_FRAMES then
		return g.tier, false
	end
	local total = 0
	for _, entry in samples do
		total += entry.dt
	end
	if total < Quality.WINDOW or #samples / total >= floor then
		return g.tier, false
	end
	g.tier = Quality.TIERS[RANK[g.tier] - 1]
	g.lastStep = now
	table.clear(samples)
	return g.tier, true
end

return Quality
