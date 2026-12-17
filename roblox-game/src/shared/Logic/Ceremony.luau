--!strict
-- Ceremony: the timeline of the results screen after a round (build/polish/spec.md 3.3 and 4.2, polish pass 1, D57).
--
-- Pure, so its times have a Lune spec. Client/UI/ResultsPanel plays the steps with task.delay; nothing here decides
-- a medal or a number, it only says when each part of the screen moves:
--   backdrop  the Dim backdrop fades in; plays uiOpen
--   medal     the medal plate punches in; plays the medal's sound (Sounds.medalKey)
--   count     the points count up from 0 over `duration` (Quad Out); "coins" plays at its END
--   tick      one per medal threshold the points reached (Balance.round bronzeMin, silverMin, gold, sun): its icon in
--             the tick row lights at the moment the count shows it. The count is Quad Out (Kit.countTo: at a share u
--             of its time it shows points * (1 - (1 - u)^2)), so a threshold at a share r of the points is passed at
--             u = 1 - sqrt(1 - r), with r clamped into 0..1; `medal` names the threshold
--   home      the end: every part is at its final state
-- Every other step's sound plays at its start. Reduced motion (Kit.reducedMotion) keeps the fades and the count, and
-- drops the punch: a shorter backdrop, the medal at once, a 0.4 s count. Every timeline ends by TOTAL_MAX.

local Balance = require("../Config/Balance")
local Sounds = require("../Config/Sounds")

local Ceremony = {}

export type StepKind = "backdrop" | "medal" | "count" | "tick" | "home"
export type Step = { at: number, kind: StepKind, duration: number, sound: Sounds.Key?, medal: string? }

-- No timeline runs past this many seconds.
Ceremony.TOTAL_MAX = 2.6

-- The steps' times in seconds (section 4.2).
local BACKDROP_SECONDS = 0.25
local MEDAL_AT, MEDAL_SECONDS = 0.15, 0.35
local COUNT_AT = 0.45
local COUNT_MIN, COUNT_MAX = 0.6, 1.4
-- The count's length grows by this many seconds per 1000 points.
local COUNT_PER_THOUSAND = 0.8
local REDUCED_BACKDROP_SECONDS = 0.2
local REDUCED_COUNT_AT = 0.1
local REDUCED_COUNT_SECONDS = 0.4

-- The thresholds the tick row lights, lowest first.
local THRESHOLDS: { { medal: string, points: number } } = {
	{ medal = "bronze", points = Balance.round.bronzeMin },
	{ medal = "silver", points = Balance.round.silverMin },
	{ medal = "gold", points = Balance.round.gold },
	{ medal = "sun", points = Balance.round.sun },
}

-- A finite number, or 0.
local function finite(value: number): number
	if value ~= value or value == math.huge or value == -math.huge then
		return 0
	end
	return value
end

-- The share of a Quad Out count's time (1 - (1 - u)^2 of the way at a share u of it, as Kit.countTo eases) at which
-- it reaches `share` of its total: u = 1 - sqrt(1 - share), with `share` clamped into 0..1. It is 0 at 0, 1 at 1 and
-- rising, so the ticks keep the count's window and their order.
local function quadOutTime(share: number): number
	return 1 - math.sqrt(1 - math.clamp(share, 0, 1))
end

-- How long the points take to count up: 0.4 s with reduced motion, otherwise 0.6 s plus 0.8 s per 1000 points,
-- kept within 0.6 to 1.4 s.
function Ceremony.countSeconds(points: number, reduced: boolean): number
	if reduced then
		return REDUCED_COUNT_SECONDS
	end
	return math.clamp(COUNT_MIN + finite(points) / 1000 * COUNT_PER_THOUSAND, COUNT_MIN, COUNT_MAX)
end

-- The steps of the ceremony for `points` and `medal` (the result's own), sorted by `at`.
function Ceremony.timeline(points: number, medal: string, reduced: boolean): { Step }
	local total = finite(points)
	local countAt = if reduced then REDUCED_COUNT_AT else COUNT_AT
	local count = Ceremony.countSeconds(total, reduced)
	local backdrop: Step = {
		at = 0,
		kind = "backdrop",
		duration = if reduced then REDUCED_BACKDROP_SECONDS else BACKDROP_SECONDS,
		sound = "uiOpen",
	}
	local plate: Step = {
		at = if reduced then 0 else MEDAL_AT,
		kind = "medal",
		duration = if reduced then 0 else MEDAL_SECONDS,
		sound = Sounds.medalKey(medal),
		medal = medal,
	}
	local counting: Step = { at = countAt, kind = "count", duration = count, sound = "coins" }
	local steps: { Step } = { backdrop, plate, counting }
	if total > 0 then
		for _, threshold in THRESHOLDS do
			if total >= threshold.points then
				local tick: Step = {
					at = countAt + count * quadOutTime(threshold.points / total),
					kind = "tick",
					duration = 0,
					medal = threshold.medal,
				}
				table.insert(steps, tick)
			end
		end
	end
	local home: Step = { at = countAt + count, kind = "home", duration = 0 }
	table.insert(steps, home)
	return steps
end

return Ceremony
