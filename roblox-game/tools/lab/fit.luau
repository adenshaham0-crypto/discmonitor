--!strict
-- Fits the cost tables to target timings by playing the engaged bot and adjusting.
--   lune run tools/lab/fit.luau [rounds=6] [seeds=2]
-- Prints the tables to paste into Balance. It changes Balance in memory only.
local process = require("@lune/process")
local Balance = require("../../src/shared/Config/Balance")
local Bot = require("./Bot")
local Format = require("../../src/shared/Util/Format")

local rounds = tonumber(process.args[1]) or 6
local seeds = tonumber(process.args[2]) or 2

-- Minute at which half of the placed crystals should have reached each tier, in one run with
-- no Sunrise, for the engaged player.
local TARGET: { number } = { 0.75, 2, 3.5, 5.5, 8.2, 11.8, 16.6, 23, 32, 43, 59, 80, 108, 145, 196, 263 }
local HORIZON = 300

-- Everything else is priced from the upgrade costs, so one table drives the whole curve.
local function derive()
	local c = Balance.crystalUpgradeCost
	-- A bigger yard costs about four upgrades of the tier the player is on when it should arrive:
	-- 6x6 in the second minute, then about minutes 5, 12, 22, 58 and 105 (the last one after the
	-- point where the first Sunrise becomes available).
	Balance.expandCost[6] = 250
	Balance.expandCost[7] = 4 * c[3]
	Balance.expandCost[8] = 4 * c[6]
	Balance.expandCost[9] = 4 * c[8]
	Balance.expandCost[10] = 4 * c[11]
	Balance.expandCost[11] = 4 * c[13]
	Balance.prism.baseCost = 3 * c[4]
	Balance.lens.baseCost = 3 * c[6]
	Balance.tunnel.baseCost = 3 * c[5]
end

local function measure(): { [number]: number }
	local sum: { [number]: number } = {}
	local count: { [number]: number } = {}
	for seed = 1, seeds do
		local run = Bot.play(Bot.PLAYERS.engaged, { seed = seed, seconds = HORIZON * 60, sunrises = 0 })
		for _, mark in run.marks do
			local tier = tonumber(string.match(mark.label, "^half at tier (%d+)$"))
			if tier ~= nil then
				sum[tier] = (sum[tier] or 0) + mark.time / 60
				count[tier] = (count[tier] or 0) + 1
			end
		end
	end
	local reached: { [number]: number } = { [1] = TARGET[1] }
	for tier = 2, Balance.MAX_TIER do
		if count[tier] == seeds then
			reached[tier] = sum[tier] / seeds
		end
	end
	return reached
end

-- Least-squares quadratic through points (i, values[i]). A smooth curve keeps the price ladder
-- monotone; adjusting each tier on its own oscillates, because tiers are bought out of order.
local function smooth(values: { number }): { number }
	local n = #values
	local s0, s1, s2, s3, s4, t0, t1, t2 = 0, 0, 0, 0, 0, 0, 0, 0
	for i, v in values do
		s0 += 1
		s1 += i
		s2 += i ^ 2
		s3 += i ^ 3
		s4 += i ^ 4
		t0 += v
		t1 += v * i
		t2 += v * i ^ 2
	end
	-- Solve [s0 s1 s2; s1 s2 s3; s2 s3 s4] [a b c] = [t0 t1 t2] by Cramer's rule.
	local function det(
		a: number,
		b: number,
		c: number,
		d: number,
		e: number,
		f: number,
		g: number,
		h: number,
		k: number
	)
		return a * (e * k - f * h) - b * (d * k - f * g) + c * (d * h - e * g)
	end
	local base = det(s0, s1, s2, s1, s2, s3, s2, s3, s4)
	local a = det(t0, s1, s2, t1, s2, s3, t2, s3, s4) / base
	local b = det(s0, t0, s2, s1, t1, s3, s2, t2, s4) / base
	local c = det(s0, s1, t0, s1, s2, t1, s2, s3, t2) / base
	local out: { number } = {}
	for i = 1, n do
		out[i] = a + b * i + c * i ^ 2
	end
	return out
end

derive()
for round = 1, rounds do
	local reached = measure()
	local line: { string } = {}
	local wanted: { number } = {}
	for tier = 2, Balance.MAX_TIER do
		local at = reached[tier]
		table.insert(line, if at then string.format("%.0f", at) else "-")
		-- Reached too early: dearer. Too late or never: cheaper.
		local ratio = TARGET[tier] / (at or HORIZON * 2)
		wanted[tier - 1] = math.log(Balance.crystalUpgradeCost[tier - 1]) + 0.7 * math.log(ratio)
	end
	for index, value in smooth(wanted) do
		Balance.crystalUpgradeCost[index] = math.exp(value)
	end
	derive()
	print(`round {round}: minutes to reach tiers 2-{Balance.MAX_TIER}: {table.concat(line, " ")}`)
end

local function nice(value: number): number
	local magnitude = 10 ^ math.floor(math.log10(value))
	local lead = value / magnitude
	local rounded = if lead < 1.75 then math.floor(lead * 10 + 0.5) / 10 else math.floor(lead * 4 + 0.5) / 4
	return math.floor(rounded * magnitude + 0.5)
end

local costs: { string } = {}
for tier = 1, Balance.MAX_TIER - 1 do
	Balance.crystalUpgradeCost[tier] = nice(Balance.crystalUpgradeCost[tier])
	table.insert(costs, string.format("%d", Balance.crystalUpgradeCost[tier]))
end
derive()
print("\ncrystalUpgradeCost = { " .. table.concat(costs, ", ") .. " }")
local expand: { string } = {}
for size = 6, 11 do
	table.insert(expand, `[{size}] = {string.format("%d", Balance.expandCost[size])}`)
end
print("expandCost = { " .. table.concat(expand, ", ") .. " }")
print(
	`prism {Format.abbreviate(Balance.prism.baseCost)}, lens {Format.abbreviate(Balance.lens.baseCost)}, tunnel {Format.abbreviate(
		Balance.tunnel.baseCost
	)}`
)

local final = measure()
local check: { string } = {}
for tier = 2, Balance.MAX_TIER do
	table.insert(check, if final[tier] then string.format("%.0f/%d", final[tier], TARGET[tier]) else `-/{TARGET[tier]}`)
end
print("with rounded costs, minutes reached/target: " .. table.concat(check, "  "))
