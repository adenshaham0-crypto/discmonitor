--!strict
-- Plays several real days: a session, then hours away, repeated. Shows what the Lantern is worth
-- and on which day the first Sunrise arrives.
--   lune run tools/lab/days.luau [player=casual] [sessionMinutes=15] [sessionsPerDay=2] [days=4]
local process = require("@lune/process")
local Balance = require("../../src/shared/Config/Balance")
local Bot = require("./Bot")
local Format = require("../../src/shared/Util/Format")
local Game = require("../../src/shared/Logic/Game")
local Layout = require("../../src/shared/Logic/Layout")

local player = Bot.PLAYERS[process.args[1] or "casual"]
local minutes = tonumber(process.args[2]) or 15
local perDay = tonumber(process.args[3]) or 2
local days = tonumber(process.args[4]) or 4

local data: Game.Data? = nil
local played = 0
print(`{player.name}: {perDay} sessions of {minutes} min a day`)
print("day.session | came back to | bought with it | at the end: base Glow/s | yard | best tier | Sunrises | Rays")
for day = 1, days do
	for index = 1, perDay do
		local back = "-"
		local worth = "-"
		if data ~= nil then
			-- Sessions are spread over the waking day; the long gap is overnight.
			local hours = if index == 1 then 24 - (perDay - 1) * 5 else 5
			local opened = Game.open(data)
			local away = Bot.away(data, hours, player)
			back =
				`{Format.abbreviate(away.gain)} ({Format.duration(away.seconds)}{if away.full then ", full" else ""})`
			worth = `{string.format("%.0f", away.gain / math.max(1, opened.baseRate) / 60)} min of income`
		end
		local run = Bot.play(player, { seed = 5, seconds = minutes * 60, sunrises = 99, data = data })
		data = run.session.data
		played += minutes
		local final = data :: Game.Data
		print(
			`{day}.{index} ({played} min played) | {back} | {worth} | {Format.abbreviate(run.session.baseRate)} | {final.yardSize}x{final.yardSize} | {Layout.bestTier(
				run.session.pieces
			)} | {final.sunrises} | {final.rays}`
		)
	end
end
print(`Sunrise threshold: {Format.abbreviate(Balance.sunrise.threshold)} Glow in one run`)
