--!strict
-- Random datatype (Lune does not provide one).
--
-- Deterministic: Random.new() without a seed draws its seed from the harness seed sequence, so a scenario replays
-- identically.  The generator is xoshiro128** on 32-bit words; it does NOT reproduce Roblox's exact number
-- sequence for a given seed (Roblox uses PCG32), only its API and distribution.

local Types = require("../core/Types")

local Random = {}

local states = setmetatable({}, { __mode = "k" })

local function rotl(x: number, k: number): number
	return bit32.lrotate(x, k)
end

-- 32-bit multiply without exceeding 2^53.
local function mul32(a: number, b: number): number
	local aLow, aHigh = bit32.band(a, 0xFFFF), bit32.rshift(a, 16)
	local bLow, bHigh = bit32.band(b, 0xFFFF), bit32.rshift(b, 16)
	local low = aLow * bLow
	local mid = bit32.band(aHigh * bLow + aLow * bHigh, 0xFFFF)
	return bit32.band(low + mid * 0x10000, 0xFFFFFFFF)
end

local function splitmix(seed: number): (number, number)
	seed = bit32.band(seed + 0x9E3779B9, 0xFFFFFFFF)
	local z = seed
	z = mul32(bit32.bxor(z, bit32.rshift(z, 16)), 0x85EBCA6B)
	z = mul32(bit32.bxor(z, bit32.rshift(z, 13)), 0xC2B2AE35)
	z = bit32.bxor(z, bit32.rshift(z, 16))
	return seed, z
end

local function nextWord(state): number
	local s = state.s
	local result = mul32(rotl(mul32(s[2], 5), 7), 9)
	local t = bit32.lshift(s[2], 9)
	s[3] = bit32.bxor(s[3], s[1])
	s[4] = bit32.bxor(s[4], s[2])
	s[2] = bit32.bxor(s[2], s[3])
	s[1] = bit32.bxor(s[1], s[4])
	s[3] = bit32.bxor(s[3], t)
	s[4] = rotl(s[4], 11)
	return result
end

local function nextFraction(state): number
	-- 53 random bits -> [0, 1)
	local high = bit32.rshift(nextWord(state), 5)
	local low = bit32.rshift(nextWord(state), 6)
	return (high * 67108864 + low) / 9007199254740992
end

local function seedState(seed: number)
	local s = {}
	local x = bit32.band(math.floor(seed) % 4294967296, 0xFFFFFFFF)
	for i = 1, 4 do
		x, s[i] = splitmix(x)
	end
	if s[1] == 0 and s[2] == 0 and s[3] == 0 and s[4] == 0 then
		s[1] = 1
	end
	return { s = s }
end

local methods = {}

function methods.NextNumber(self, min, max)
	local state = states[self]
	local fraction = nextFraction(state)
	if min == nil and max == nil then
		return fraction
	end
	if type(min) ~= "number" or type(max) ~= "number" then
		error("invalid arguments to NextNumber: expected (min: number, max: number)", 2)
	end
	return min + (max - min) * fraction
end

function methods.NextInteger(self, min, max)
	local state = states[self]
	if type(min) ~= "number" or type(max) ~= "number" then
		error("invalid argument #1 to 'NextInteger' (number expected)", 2)
	end
	min, max = math.floor(min), math.floor(max)
	if min > max then
		error("invalid argument #2 to 'NextInteger' (interval is empty)", 2)
	end
	return min + math.floor(nextFraction(state) * (max - min + 1))
end

function methods.Shuffle(self, list)
	local state = states[self]
	for i = #list, 2, -1 do
		local j = 1 + math.floor(nextFraction(state) * i)
		list[i], list[j] = list[j], list[i]
	end
end

function methods.Clone(self)
	local state = states[self]
	local proxy = Types.proxy("Random", Random._meta)
	states[proxy] = { s = table.clone(state.s) }
	return proxy
end

-- Datatype constructors are injected by Environment so this file does not depend on Lune's Vector3.
function Random.build(Vector3: any, nextSeed: () -> number)
	function methods.NextUnitVector(self)
		local state = states[self]
		local z = 2 * nextFraction(state) - 1
		local angle = 2 * math.pi * nextFraction(state)
		local radius = math.sqrt(1 - z * z)
		return Vector3.new(radius * math.cos(angle), radius * math.sin(angle), z)
	end

	return {
		new = function(seed)
			if seed ~= nil and type(seed) ~= "number" then
				error("invalid argument #1 to 'new' (number expected)", 2)
			end
			local proxy = Types.proxy("Random", Random._meta)
			states[proxy] = seedState(seed or nextSeed())
			return proxy
		end,
	}
end

Random._meta = {
	__index = function(_, key)
		local method = methods[key]
		if method == nil then
			error(`{tostring(key)} is not a valid member of Random`, 2)
		end
		return method
	end,
	__newindex = function(_, key)
		error(`{tostring(key)} cannot be assigned to`, 2)
	end,
	__tostring = function()
		return "Random"
	end,
}

return Random
