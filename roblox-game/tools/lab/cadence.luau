--!strict
-- How often does a player get to buy something?   lune run tools/lab/cadence.luau [player] [minutes]
local process = require("@lune/process")
local Bot = require("./Bot")

local player = Bot.PLAYERS[process.args[1] or "engaged"]
local minutes = tonumber(process.args[2]) or 90
local run = Bot.play(player, { seed = 1, seconds = minutes * 60, sunrises = 0 })

local WINDOWS = { { 0, 2 }, { 2, 5 }, { 5, 10 }, { 10, 20 }, { 20, 40 }, { 40, 60 }, { 60, 90 }, { 90, 150 } }
print(`{player.name}: purchases and waits by stretch of play`)
print("| Minutes | Purchases | Average wait | Longest wait |")
print("|---|---|---|---|")
for _, window in WINDOWS do
	local from, to = window[1] * 60, math.min(window[2], minutes) * 60
	if from >= to then
		break
	end
	local count, longest, previous = 0, 0, from
	for _, time in run.purchaseTimes do
		if time > from and time <= to then
			count += 1
			longest = math.max(longest, time - previous)
			previous = time
		end
	end
	longest = math.max(longest, to - previous)
	print(
		`| {window[1]}-{math.min(window[2], minutes)} | {count} | {if count > 0
			then string.format("%.0f s", (to - from) / count)
			else "-"} | {string.format("%.0f s", longest)} |`
	)
end
