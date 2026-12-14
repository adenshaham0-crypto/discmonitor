--!strict
-- Plays the economy with scripted players and prints when each milestone is reached.
--   lune run tools/lab/pacing.luau [player ...] [--minutes=180] [--seeds=3] [--sunrises=1]
local process = require("@lune/process")
local Bot = require("./Bot")
local Format = require("../../src/shared/Util/Format")

local names: { string } = {}
local minutes, seeds, sunrises = 180, 2, 1
for _, arg in process.args do
	local key, value = string.match(arg, "^%-%-(%a+)=(%d+)$")
	if key == "minutes" then
		minutes = tonumber(value) :: number
	elseif key == "seeds" then
		seeds = tonumber(value) :: number
	elseif key == "sunrises" then
		sunrises = tonumber(value) :: number
	else
		table.insert(names, arg)
	end
end
if #names == 0 then
	names = { "casual", "engaged", "expert" }
end

local function clock(seconds: number): string
	return string.format("%d:%02d", seconds // 60, seconds % 60)
end

local CHECKPOINTS = { 1, 2, 5, 10, 15, 30, 45, 60, 90, 120, 180 }

for _, name in names do
	local player = Bot.PLAYERS[name]
	if player == nil then
		print(`unknown player "{name}"`)
		continue
	end
	for seed = 1, seeds do
		local started = os.clock()
		local run = Bot.play(player, { seed = seed, seconds = minutes * 60, sunrises = sunrises })
		print(
			`\n## {name}, seed {seed}: {run.purchases} purchases, stars {string.format("%.0f%%", run.starShare * 100)} of Glow,`
				.. ` Aurora {string.format("%.0f%%", run.auroraShare * 100)} of the time ({string.format(
					"%.1f",
					os.clock() - started
				)} s to simulate)`
		)
		local line: { string } = {}
		for _, mark in run.marks do
			table.insert(line, `{mark.label} {clock(mark.time)}`)
		end
		print("  " .. table.concat(line, " | "))
		print("  minute | base Glow/s | lifetime Glow | yard | best tier")
		for _, checkpoint in CHECKPOINTS do
			for _, sample in run.samples do
				if sample.time == checkpoint * 60 then
					print(
						`  {string.format("%6d", checkpoint)} | {string.format("%11s", Format.abbreviate(sample.rate))} | {string.format(
							"%13s",
							Format.abbreviate(sample.glow)
						)} | {sample.size}x{sample.size} | {sample.bestTier}`
					)
				end
			end
		end
	end
end
