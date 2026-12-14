--!strict
-- Prints every purchase a bot makes.   lune run tools/lab/log.luau [player] [minutes] [seed]
local process = require("@lune/process")
local Bot = require("./Bot")
local player = Bot.PLAYERS[process.args[1] or "engaged"]
local minutes = tonumber(process.args[2]) or 10
local run =
	Bot.play(player, { seed = tonumber(process.args[3]) or 1, seconds = minutes * 60, sunrises = 0, log = true })
print(run.session.data.layout)
