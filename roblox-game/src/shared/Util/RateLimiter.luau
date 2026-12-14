--!strict
-- Token bucket per key. The caller passes `now` (seconds from any steady clock), which keeps this pure and lets
-- specs replay exact timelines. A key holds one small bucket until forget(key) is called for it.

export type RateLimiter = {
	allow: (self: RateLimiter, key: any, now: number, cost: number?) -> boolean,
	forget: (self: RateLimiter, key: any) -> (),
}

type Bucket = { tokens: number, updatedAt: number }
type State = { rate: number, burst: number, buckets: { [any]: Bucket } }

local RateLimiter = {}

local Methods = {}
Methods.__index = Methods

function Methods.allow(self: State, key: any, now: number, cost: number?): boolean
	local price = cost or 1
	if not (price >= 0) then
		-- A negative cost would mint tokens past the burst cap.
		error(`RateLimiter.allow: cost must be >= 0, got {price}`, 2)
	end

	local bucket = self.buckets[key]
	if bucket == nil then
		bucket = { tokens = self.burst, updatedAt = now }
		self.buckets[key] = bucket
	else
		local elapsed = now - bucket.updatedAt
		if elapsed > 0 then
			bucket.tokens = math.min(self.burst, bucket.tokens + elapsed * self.rate)
		end
		-- A clock that jumped backwards earns nothing, and refilling resumes from the new reading.
		bucket.updatedAt = now
	end

	if bucket.tokens < price then
		return false
	end
	bucket.tokens -= price
	return true
end

function Methods.forget(self: State, key: any)
	self.buckets[key] = nil
end

function RateLimiter.new(ratePerSecond: number, burst: number): RateLimiter
	if not (ratePerSecond >= 0 and burst > 0) then
		error(`RateLimiter.new: need ratePerSecond >= 0 and burst > 0, got {ratePerSecond} and {burst}`, 2)
	end
	return (setmetatable({ rate = ratePerSecond, burst = burst, buckets = {} }, Methods) :: any) :: RateLimiter
end

return RateLimiter
