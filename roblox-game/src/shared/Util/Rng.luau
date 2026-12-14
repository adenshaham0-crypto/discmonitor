--!strict
-- Deterministic pseudo-random numbers. The same seed gives the same sequence in Roblox and under Lune, so world
-- generation and reward rolls can be replayed and pinned in specs (the engine's Random promises neither).
-- Generator: splitmix32, a Weyl counter pushed through a bijective mixer. As a bijection it emits every 32-bit
-- value exactly once per period, so rare-drop odds are not skewed (mulberry32, the usual pick, over-produces
-- low values by about 0.2%). Seeds go through the same mixer, so neighbouring seeds diverge at once.

export type Rng = {
	nextNumber: (self: Rng) -> number,
	nextRange: (self: Rng, min: number, max: number) -> number,
	nextInt: (self: Rng, min: number, max: number) -> number,
	chance: (self: Rng, p: number) -> boolean,
	pick: <T>(self: Rng, list: { T }) -> T,
	weighted: <T>(self: Rng, entries: { { item: T, weight: number } }) -> T,
	shuffle: <T>(self: Rng, list: { T }) -> { T },
	fork: (self: Rng, label: string | number) -> Rng,
}

type State = { state: number }

local TWO_32 = 4294967296
local WEYL_INCREMENT = 0x9E3779B9
-- Any odd constant other than the increment: keeps a fork from collapsing onto its parent (mix32(0) == 0).
local FORK_SALT = 0x85EBCA6B

local Rng = {}

local Methods = {}
Methods.__index = Methods

-- 32-bit multiply through 16-bit halves: a plain a * b can reach 2^64 and a double would drop the low bits.
local function mul32(a: number, b: number): number
	local aLow, aHigh = bit32.band(a, 0xFFFF), bit32.rshift(a, 16)
	local bLow, bHigh = bit32.band(b, 0xFFFF), bit32.rshift(b, 16)
	return ((aHigh * bLow + aLow * bHigh) % 65536 * 65536 + aLow * bLow) % TWO_32
end

-- Xorshift-multiply finaliser (Hash Prospector constants): a bijection on 32-bit integers in which every input
-- bit affects every output bit.
local function mix32(h: number): number
	h = mul32(bit32.bxor(h, bit32.rshift(h, 16)), 0x21F0AAAD)
	h = mul32(bit32.bxor(h, bit32.rshift(h, 15)), 0x735A2D97)
	return bit32.bxor(h, bit32.rshift(h, 15))
end

-- Any finite number -> 32 mixed bits. The high word is folded in because ids such as UserIds exceed 2^32.
local function scramble(n: number): number
	if type(n) ~= "number" or n ~= n or math.abs(n) == math.huge then
		error(`Rng: expected a finite number, got {n}`, 3)
	end
	local whole = math.floor(n)
	local low = whole % TWO_32
	local high = math.floor(whole / TWO_32) % TWO_32
	return mix32(bit32.bxor(low, mix32(high)))
end

local function fromState(state: number): Rng
	return (setmetatable({ state = state }, Methods) :: any) :: Rng
end

function Methods.nextNumber(self: State): number
	local state = (self.state + WEYL_INCREMENT) % TWO_32
	self.state = state
	return mix32(state) / TWO_32
end

function Methods.nextRange(self: State, min: number, max: number): number
	if not (min <= max) then
		error(`Rng.nextRange: min ({min}) must not exceed max ({max})`, 2)
	end
	local value = min + (max - min) * Methods.nextNumber(self)
	-- Rounding can land exactly on max when the span is tiny next to the magnitude; keep the interval half-open.
	return if value < max then value else min
end

function Methods.nextInt(self: State, min: number, max: number): number
	if not (min <= max) then
		error(`Rng.nextInt: min ({min}) must not exceed max ({max})`, 2)
	end
	return min + math.floor(Methods.nextNumber(self) * (max - min + 1))
end

-- Always consumes exactly one draw, so the stream stays aligned whatever p is.
function Methods.chance(self: State, p: number): boolean
	return Methods.nextNumber(self) < p
end

function Methods.pick<T>(self: State, list: { T }): T
	if #list == 0 then
		error("Rng.pick: list is empty", 2)
	end
	return list[Methods.nextInt(self, 1, #list)]
end

-- Entries whose weight is not positive can never be chosen.
function Methods.weighted<T>(self: State, entries: { { item: T, weight: number } }): T
	local total = 0
	for _, entry in entries do
		if entry.weight > 0 then
			total += entry.weight
		end
	end
	if not (total > 0 and total < math.huge) then
		error(`Rng.weighted: total weight must be positive and finite, got {total}`, 2)
	end

	local roll = Methods.nextNumber(self) * total
	local chosen: { item: T, weight: number }? = nil
	for _, entry in entries do
		if entry.weight > 0 then
			chosen = entry
			roll -= entry.weight
			-- Float residue can leave roll at 0 after the final entry; `chosen` is then the last eligible one.
			if roll < 0 then
				break
			end
		end
	end
	return (chosen :: { item: T, weight: number }).item
end

function Methods.shuffle<T>(self: State, list: { T }): { T }
	for i = #list, 2, -1 do
		local j = Methods.nextInt(self, 1, i)
		list[i], list[j] = list[j], list[i]
	end
	return list
end

-- The child depends on the parent's current position and the label only; the parent is left untouched, so
-- forking the same label twice without drawing in between yields the same stream.
function Methods.fork(self: State, label: string | number): Rng
	local labelBits = if type(label) == "string" then Rng.hashString(label) else scramble(label)
	return fromState(mix32((bit32.bxor(self.state, labelBits) + FORK_SALT) % TWO_32))
end

function Rng.new(seed: number): Rng
	return fromState(scramble(seed))
end

-- FNV-1a, 32-bit: depends only on the bytes of `s`, never on the platform or the session.
function Rng.hashString(s: string): number
	local hash = 0x811C9DC5
	for i = 1, #s do
		hash = mul32(bit32.bxor(hash, string.byte(s, i)), 0x01000193)
	end
	return hash
end

return Rng
