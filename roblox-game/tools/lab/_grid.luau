--!strict
-- scratch: grid over derive multipliers with a fixed upgrade table
local process = require("@lune/process")
local Balance = require("../../src/shared/Config/Balance")
local Bot = require("./Bot")
local Derive = require("./Derive")
local c = Balance.crystalUpgradeCost
local t = { 250, 1200, 5500, 25000, 110000, 500000, 2250000, 9750000, 42500000, 175000000 }
for i, v in t do
	c[i] = v
end
Derive.apply()
local seeds = tonumber(process.args[1]) or 8
local function stats(name: string): string
	local quiet = {}
	local s7, s8, sl, nl = 0, 0, 0, 0
	local ok = 0
	for seed = 1, seeds do
		local run = Bot.play(Bot.PLAYERS[name], { seed = seed, seconds = 900, sunrises = 0 })
		local q = Bot.longestQuiet(run, 0, 600)
		table.insert(quiet, q)
		if q <= 200 then
			ok += 1
		end
		s7 += (Bot.markTime(run, "expand to 7") or 900) / 60
		s8 += (Bot.markTime(run, "expand to 8") or 900) / 60
		sl += (Bot.markTime(run, "first lens placed") or 900) / 60
	end
	table.sort(quiet)
	return string.format(
		"%s 7x7 %.1f 8x8 %.1f lens %.1f | quiet med %d max %d ok %d/%d",
		name, s7 / seeds, s8 / seeds, sl / seeds, quiet[(seeds + 1) // 2], quiet[seeds], ok, seeds
	)
end
for _, a7 in { 2.5, 3 } do
	for _, a8 in { 3, 3.5, 4 } do
		for _, aL in { 2.5, 3, 3.5, 4 } do
			Balance.expandCost[7] = a7 * c[2]
			Balance.expandCost[8] = a8 * c[3]
			Balance.lens.baseCost = aL * c[4]
			print(`a7={a7} a8={a8} aL={aL}:  {stats("casual")}  ||  {stats("engaged")}`)
		end
	end
end
