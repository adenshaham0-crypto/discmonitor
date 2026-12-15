--!strict
-- The whole first run on one page, for comparing the curve before and after a balance change:
-- when each milestone is reached, the "new things" of the first ten minutes, and the longest
-- wait between two purchases in every ten-minute window. One sitting, no Sunrise taken.
--   lune run tools/lab/curve.luau [player ...] [--minutes=180] [--seeds=1]
-- With --seeds=N it plays seeds 1 to N and prints the average of each number. One seed is one
-- story; the average is the steadier figure. A milestone that not every seed reached is marked
-- with how many did, and its average covers only those.
local process = require("@lune/process")
local Balance = require("../../src/shared/Config/Balance")
local Bot = require("./Bot")
local Format = require("../../src/shared/Util/Format")

local names: { string } = {}
local minutes, seeds = 180, 1
for _, arg in process.args do
	local key, value = string.match(arg, "^%-%-(%a+)=(%d+)$")
	if key == "minutes" then
		minutes = tonumber(value) :: number
	elseif key == "seeds" then
		seeds = tonumber(value) :: number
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
	local whole = math.floor(seconds + 0.5)
	return string.format("%d:%02d", whole // 60, whole % 60)
end

-- runs[name] holds one run per seed.
local runs: { [string]: { Bot.Run } } = {}
for _, name in names do
	local player = Bot.PLAYERS[name]
	assert(player ~= nil, `unknown player "{name}"`)
	runs[name] = {}
	for seed = 1, seeds do
		table.insert(runs[name], Bot.play(player, { seed = seed, seconds = minutes * 60, sunrises = 0 }))
	end
end

-- The average over the seeds that have a value, and how many of them do.
local function average(name: string, value: (Bot.Run) -> number?): (number?, number)
	local sum, count = 0, 0
	for _, run in runs[name] do
		local got = value(run)
		if got ~= nil then
			sum += got
			count += 1
		end
	end
	return if count > 0 then sum / count else nil, count
end

local function row(label: string, cell: (name: string) -> string)
	local cells: { string } = {}
	for _, name in names do
		table.insert(cells, cell(name))
	end
	print(`| {label} | {table.concat(cells, " | ")} |`)
end

local function timeRow(label: string, markLabel: string)
	row(label, function(name)
		local at, count = average(name, function(run)
			return Bot.markTime(run, markLabel)
		end)
		return clock(at) .. (if count > 0 and count < seeds then ` ({count} of {seeds})` else "")
	end)
end

local function header(first: string)
	local dashes: { string } = {}
	for _ in names do
		table.insert(dashes, "---")
	end
	print(`| {first} | {table.concat(names, " | ")} |`)
	print(`|---|{table.concat(dashes, "|")}|`)
end

local which = if seeds == 1 then "seed 1" else `average of seeds 1 to {seeds}`
print(`### Milestones, {which}, one sitting of {minutes} minutes (minutes:seconds)\n`)
header("Milestone")
timeRow("First star caught", "first star")
for size = Balance.START_YARD + 1, Balance.MAX_YARD do
	timeRow(`Yard {size}x{size}`, `expand to {size}`)
end
for _, kind in { "prism", "lens" } do
	timeRow(`First {kind} owned`, `first {kind}`)
	timeRow(`First {kind} placed`, `first {kind} placed`)
end
for tier = 2, Balance.MAX_TIER do
	timeRow(`Half of the crystals at tier {tier}`, `half at tier {tier}`)
end
timeRow(`Sunrise available ({Format.abbreviate(Balance.sunrise.threshold)})`, "Sunrise available")
row("Purchases", function(name)
	local count = average(name, function(run)
		return run.purchases
	end)
	return string.format("%.0f", count or 0)
end)

print("\n### New things in the first 10 minutes\n")
for _, name in names do
	local stretches: { number } = {}
	for seed, run in runs[name] do
		local list: { string } = {}
		for _, item in run.news do
			if item.time <= 600 then
				table.insert(list, `{item.label} {clock(item.time)}`)
			end
		end
		local longest, began = Bot.longestQuiet(run, 0, 600)
		table.insert(stretches, longest)
		print(
			`- **{name}, seed {seed}**: longest stretch with nothing new {clock(longest)} (from {clock(began)}).`
				.. ` {table.concat(list, ", ")}.`
		)
	end
	if seeds > 1 then
		table.sort(stretches)
		print(
			`- **{name}, all {seeds} seeds**: middle value {clock(stretches[(seeds + 1) // 2])},`
				.. ` shortest {clock(stretches[1])}, longest {clock(stretches[seeds])}.`
		)
	end
end

print(`\n### Longest wait between two purchases, by 10-minute window, {which} (seconds)\n`)
header("Minutes")
for from = 0, minutes - 10, 10 do
	row(`{from}-{from + 10}`, function(name)
		local wait = average(name, function(run)
			return Bot.longestWait(run, from * 60, (from + 10) * 60)
		end)
		return string.format("%.0f", wait or 0)
	end)
end
