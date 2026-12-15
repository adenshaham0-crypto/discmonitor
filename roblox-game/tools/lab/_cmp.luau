--!strict
-- scratch: lune run tools/lab/_cmp.luau variant player minutes seeds
local process = require("@lune/process")
local Balance = require("../../src/shared/Config/Balance")
local Bot = require("./Bot")
local a = process.args
local c = Balance.crystalUpgradeCost
local variant = a[1] or "old"
local e = Balance.expandCost
if variant == "old" then
	e[7] = 4 * c[3]
	e[8] = 4 * c[6]
	Balance.prism.baseCost = 24 * c[4]
	Balance.lens.baseCost = 3 * c[6]
elseif variant == "C" then
	e[7] = 3 * c[2]
	e[8] = 4 * c[6]
	Balance.prism.baseCost = 24 * c[4]
	Balance.lens.baseCost = 3 * c[6]
elseif variant == "B" then
	e[7] = 3 * c[2]
	e[8] = 4 * c[4]
	Balance.prism.baseCost = 24 * c[4]
	Balance.lens.baseCost = 3 * c[5]
elseif variant == "A" then
	e[7] = 3 * c[2]
	e[8] = 4 * c[3]
	Balance.prism.baseCost = 24 * c[4]
	Balance.lens.baseCost = 3 * c[4]
end
local player = Bot.PLAYERS[a[2] or "engaged"]
local minutes = tonumber(a[3]) or 120
local seeds = tonumber(a[4]) or 3
local LABELS = {
	"expand to 7", "expand to 8", "first lens placed", "expand to 9", "expand to 10", "expand to 11",
	"half at tier 3", "half at tier 5", "half at tier 7", "half at tier 9", "half at tier 11", "half at tier 13",
	"Sunrise available",
}
print(variant, player.name)
local sums: { [string]: number } = {}
local counts: { [string]: number } = {}
for seed = 1, seeds do
	local run = Bot.play(player, { seed = seed, seconds = minutes * 60, sunrises = 0 })
	local line = {}
	for _, label in LABELS do
		local at = Bot.markTime(run, label)
		table.insert(line, if at then string.format("%.1f", at / 60) else "-")
		if at then
			sums[label] = (sums[label] or 0) + at / 60
			counts[label] = (counts[label] or 0) + 1
		end
	end
	local quiet = Bot.longestQuiet(run, 0, 600)
	local waits = {}
	for from = 0, minutes - 10, 10 do
		table.insert(waits, tostring(Bot.longestWait(run, from * 60, from * 60 + 600)))
	end
	print(`s{seed}: {table.concat(line, " ")} | quiet {quiet} | n={run.purchases} lit={run.session.result.rate > 0} waits {table.concat(waits, " ")}`)
end
local line = {}
for _, label in LABELS do
	table.insert(line, if counts[label] then string.format("%.1f(%d)", sums[label] / counts[label], counts[label]) else "-")
end
print("avg: " .. table.concat(line, " "))
