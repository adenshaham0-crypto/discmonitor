--!strict
-- The whole first run on one page, for comparing the curve before and after a balance change:
-- when each milestone is reached, the "new things" of the first ten minutes, and the longest
-- wait between two purchases in every ten-minute window. One sitting, no Sunrise taken.
--   lune run tools/lab/curve.luau [player ...] [--minutes=180] [--seed=1]
local process = require("@lune/process")
local Balance = require("../../src/shared/Config/Balance")
local Bot = require("./Bot")
local Format = require("../../src/shared/Util/Format")

local names: { string } = {}
local minutes, seed = 180, 1
for _, arg in process.args do
	local key, value = string.match(arg, "^%-%-(%a+)=(%d+)$")
	if key == "minutes" then
		minutes = tonumber(value) :: number
	elseif key == "seed" then
		seed = tonumber(value) :: number
	else
		table.insert(names, arg)
	end
end
if #names == 0 then
	names = { "casual", "engaged", "expert" }
end

local function clock(seconds: number?): string
	if seconds == nil then
		return "-"
	end
	return string.format("%d:%02d", seconds // 60, seconds % 60)
end

local runs: { Bot.Run } = {}
for _, name in names do
	local player = Bot.PLAYERS[name]
	assert(player ~= nil, `unknown player "{name}"`)
	table.insert(runs, Bot.play(player, { seed = seed, seconds = minutes * 60, sunrises = 0 }))
end

local function row(label: string, cell: (Bot.Run) -> string)
	local cells: { string } = {}
	for _, run in runs do
		table.insert(cells, cell(run))
	end
	print(`| {label} | {table.concat(cells, " | ")} |`)
end

local function header(first: string)
	local dashes: { string } = {}
	for _ in names do
		table.insert(dashes, "---")
	end
	print(`| {first} | {table.concat(names, " | ")} |`)
	print(`|---|{table.concat(dashes, "|")}|`)
end

print(`### Milestones, seed {seed}, one sitting of {minutes} minutes (minutes:seconds)\n`)
header("Milestone")
for size = Balance.START_YARD + 1, Balance.MAX_YARD do
	row(`Yard {size}x{size}`, function(run)
		return clock(Bot.markTime(run, `expand to {size}`))
	end)
end
for _, kind in { "prism", "lens" } do
	row(`First {kind} owned`, function(run)
		return clock(Bot.markTime(run, `first {kind}`))
	end)
	row(`First {kind} placed`, function(run)
		return clock(Bot.markTime(run, `first {kind} placed`))
	end)
end
for tier = 2, Balance.MAX_TIER do
	row(`Half of the crystals at tier {tier}`, function(run)
		return clock(Bot.markTime(run, `half at tier {tier}`))
	end)
end
row(`Sunrise available ({Format.abbreviate(Balance.sunrise.threshold)})`, function(run)
	return clock(Bot.markTime(run, "Sunrise available"))
end)
row("Purchases", function(run)
	return tostring(run.purchases)
end)

print("\n### New things in the first 10 minutes\n")
for _, run in runs do
	local list: { string } = {}
	for _, item in run.news do
		if item.time <= 600 then
			table.insert(list, `{item.label} {clock(item.time)}`)
		end
	end
	local longest, began = Bot.longestQuiet(run, 0, 600)
	print(`- **{run.player.name}**: {table.concat(list, ", ")}.`)
	print(`  Longest stretch with nothing new: {clock(longest)}, from {clock(began)} to {clock(began + longest)}.`)
end

print("\n### Longest wait between two purchases, by 10-minute window (seconds)\n")
header("Minutes")
for from = 0, minutes - 10, 10 do
	row(`{from}-{from + 10}`, function(run)
		return string.format("%d", Bot.longestWait(run, from * 60, (from + 10) * 60))
	end)
end
