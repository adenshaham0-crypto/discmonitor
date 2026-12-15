--!strict
-- scratch: lune run tools/lab/_try.luau i7 a7 i8 a8 iL aL [minutes] [seeds] [players]
local process = require("@lune/process")
local Balance = require("../../src/shared/Config/Balance")
local Bot = require("./Bot")
local a = process.args
local c = Balance.crystalUpgradeCost
local function num(i: number, d: number): number
	return tonumber(a[i]) or d
end
Balance.expandCost[7] = num(2, 4) * c[num(1, 3)]
Balance.expandCost[8] = num(4, 4) * c[num(3, 6)]
Balance.lens.baseCost = num(6, 3) * c[num(5, 6)]
Balance.prism.baseCost = 24 * c[4]
local minutes = num(7, 12)
local seeds = num(8, 3)
local players = string.split(a[9] or "casual,engaged", ",")
local function clock(seconds: number?): string
	if seconds == nil then
		return "-"
	end
	return string.format("%d:%02d", seconds // 60, seconds % 60)
end
print(`7x7 {Balance.expandCost[7]}  8x8 {Balance.expandCost[8]}  lens {Balance.lens.baseCost}`)
for _, name in players do
	for seed = 1, seeds do
		local run = Bot.play(Bot.PLAYERS[name], { seed = seed, seconds = minutes * 60, sunrises = 0 })
		local list = {}
		for _, item in run.news do
			table.insert(list, `{item.label} {clock(item.time)}`)
		end
		local longest, began = Bot.longestQuiet(run, 0, 600)
		print(`{name} s{seed}: quiet {clock(longest)} from {clock(began)} | {table.concat(list, ", ")}`)
	end
end
