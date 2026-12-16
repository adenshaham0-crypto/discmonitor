--!strict
-- GlowClock: Glow between two server samples, for the client's screen.
--
-- The server sends a sample with every `data` write (Yard Toy Contract 4.3): `glow = { value, rate, at }`,
-- where `at` is the server clock (Workspace:GetServerTimeNow) when the sample was taken. The client moves the
-- value forward at `rate` until the next sample comes. The server pays at most Game.MAX_ONLINE_GAP seconds in
-- one settle, so the client never runs further ahead than that either.
--
-- Pure: the clock comes in as `now`. SessionController is the glue that calls it.

local Game = require("./Game")
local Guard = require("../Util/Guard")

local GlowClock = {}

export type Sample = { value: number, rate: number, at: number }

-- The sample in `raw`, or nil when it is missing or malformed. A negative value or rate is not a sample the
-- server can send, so it is refused rather than drawn.
function GlowClock.read(raw: any): Sample?
	if type(raw) ~= "table" then
		return nil
	end
	local value, rate, at = raw.value, raw.rate, raw.at
	if not (Guard.isFiniteNumber(value) and Guard.isFiniteNumber(rate) and Guard.isFiniteNumber(at)) then
		return nil
	end
	if value < 0 or rate < 0 then
		return nil
	end
	return { value = value, rate = rate, at = at }
end

-- Seconds of income since the sample: never negative (a clock behind the sample's) and never past the
-- longest stretch the server pays in one settle.
function GlowClock.elapsed(sample: Sample, now: number): number
	local seconds = now - sample.at
	if not (seconds > 0) then
		return 0
	end
	return math.min(seconds, Game.MAX_ONLINE_GAP)
end

-- Glow at `now`.
function GlowClock.valueAt(sample: Sample, now: number): number
	return sample.value + sample.rate * GlowClock.elapsed(sample, now)
end

-- Glow the server has already paid by `now`: the sample's value plus one rate for each WHOLE second since the
-- sample. The server settles only at whole seconds (os.time()), and its loop takes each sample right after a
-- whole second begins (YardService), so between two samples the server's Glow is the sample's value, not the
-- smooth valueAt. The HUD judges what can be bought with this, so a button never lights up while the server
-- would still refuse the purchase (`cant_afford`); the counter keeps showing the smooth valueAt.
function GlowClock.paidAt(sample: Sample, now: number): number
	return sample.value + sample.rate * math.floor(GlowClock.elapsed(sample, now))
end

-- Lifetime Glow at `now`. `lifetime` and `glow` are data.lifetimeGlow and data.glow from the newest `data`
-- write. Everything Glow gained since that write is also lifetime Glow; spending is not taken back.
function GlowClock.lifetimeAt(lifetime: number, glow: number, sample: Sample, now: number): number
	local gained = GlowClock.valueAt(sample, now) - glow
	return lifetime + (if gained > 0 then gained else 0)
end

return GlowClock
