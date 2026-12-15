--!strict
local Bot = require("./Bot")
local Derive = require("./Derive")
Derive.apply()
local run = Bot.play(Bot.PLAYERS.engaged, { seed = 1, seconds = 300 * 60, sunrises = 0, log = true })
for _, mark in run.marks do
	print(mark.time // 60, mark.label)
end
print(run.session.data.layout, run.session.data.glow, run.session.yardRate)
for k, v in run.session.data.bag do
	print(k, v)
end
