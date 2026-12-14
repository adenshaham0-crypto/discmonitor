--!strict
-- Accrual: how a yard's rate turns into Glow. Pure arithmetic on numbers from Balance.
--
--   yard rate  = BeamSim.trace(...).rate
--   base rate  = yard rate x permanent multipliers (Rays, Atlas pages)
--   income     = base rate x live multipliers (pass, Roblox Plus, Aurora, Spark Posts, friends)
--
-- Star rewards, Time Skips and leaderboards use the base rate, so a temporary boost is never
-- counted twice and a purchase can never move a board.

local Balance = require("../Config/Balance")

local Accrual = {}

export type Live = {
	doubleGlow: boolean?,
	plus: boolean?,
	aurora: boolean?,
	posts: number?, -- active Spark Post bonuses
	friends: number?, -- friends in the server
}

function Accrual.permanent(rays: number, atlasPages: number): number
	local m = Balance.multiplier
	return (1 + m.perRay * math.max(0, rays)) * (1 + m.atlasPage * math.max(0, atlasPages))
end

function Accrual.live(live: Live?): number
	if live == nil then
		return 1
	end
	local m = Balance.multiplier
	local total = 1
	if live.doubleGlow then
		total *= m.doubleGlowPass
	end
	if live.plus then
		total *= m.plusPerk
	end
	if live.aurora then
		total *= m.aurora
	end
	total *= 1 + math.min(m.sparkPostMax, m.sparkPost * math.max(0, live.posts or 0))
	total *= 1 + math.min(m.friendMax, m.friend * math.max(0, live.friends or 0))
	return total
end

-- The multipliers that also apply while the player is away: the ones they own, not the ones
-- that depend on who else is around.
function Accrual.awayLive(live: Live?): number
	if live == nil then
		return 1
	end
	return Accrual.live({ doubleGlow = live.doubleGlow, plus = live.plus })
end

-- Seconds of away time that count: none for a negative gap, capped by the Lantern.
function Accrual.awaySeconds(elapsed: number, longLantern: boolean?): number
	if elapsed ~= elapsed or elapsed <= 0 then
		return 0
	end
	local hours = if longLantern then Balance.lantern.passHours else Balance.lantern.hours
	return math.min(elapsed, hours * 3600)
end

-- Glow for catching a star. `streak` is how many stars in a row were caught before this one.
function Accrual.starReward(baseRate: number, charged: boolean, streak: number, first: boolean?): number
	local s = Balance.star
	local reward = math.max(s.minReward, baseRate * s.rewardSeconds)
	if first then
		reward = math.max(reward, s.firstReward)
	end
	if charged then
		reward *= s.chargedMult
	end
	reward *= 1 + math.min(s.streakMax, s.streakStep * math.max(0, streak))
	return math.floor(reward + 0.5)
end

-- Rays a Sunrise would add after earning `runGlow` this run.
function Accrual.raysFor(runGlow: number): number
	if runGlow ~= runGlow or runGlow < Balance.sunrise.threshold then
		return 0
	end
	return math.floor(Balance.sunrise.raysAtThreshold * math.sqrt(runGlow / Balance.sunrise.threshold))
end

return Accrual
