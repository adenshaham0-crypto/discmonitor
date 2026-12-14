--!strict
-- Guards the feel of the economy. A scripted player plays the real rules; if a balance change
-- makes the opening drag, opens a long dead wait, or brings the first Sunrise far too early,
-- these fail. The bounds are deliberately loose: they catch breakage, not taste.
local TestKit = require("../lib/TestKit")
local Balance = require("../../src/shared/Config/Balance")
local Bot = require("../../tools/lab/Bot")
local Game = require("../../src/shared/Logic/Game")

local function markTime(run: Bot.Run, label: string): number?
	for _, mark in run.marks do
		if mark.label == label then
			return mark.time
		end
	end
	return nil
end

local function longestWait(run: Bot.Run, from: number, to: number): number
	local longest, previous = 0, from
	for _, time in run.purchaseTimes do
		if time > from and time <= to then
			longest = math.max(longest, time - previous)
			previous = time
		end
	end
	return math.max(longest, to - previous)
end

return function(t: TestKit.TestKit)
	t.describe("Pacing: casual player, first 30 minutes", function()
		local run = Bot.play(Bot.PLAYERS.casual, { seed = 1, seconds = 30 * 60, sunrises = 0 })

		t.it("earns within seconds and buys something in the first half minute", function()
			t.expect((markTime(run, "first Glow") :: number) <= 15).toBe(true)
			t.expect(run.purchaseTimes[1] <= 30).toBe(true)
		end)

		t.it("grows the yard within two and a half minutes, and again within twelve", function()
			t.expect((markTime(run, "expand to 6") :: number) <= 150).toBe(true)
			t.expect((markTime(run, "expand to 7") :: number) <= 12 * 60).toBe(true)
		end)

		t.it("always has something to buy soon", function()
			t.expect(longestWait(run, 0, 5 * 60) <= 60).toBe(true)
			t.expect(longestWait(run, 5 * 60, 15 * 60) <= 120).toBe(true)
			t.expect(longestWait(run, 15 * 60, 30 * 60) <= 300).toBe(true)
			t.expect(#run.purchaseTimes >= 60).toBe(true)
		end)

		t.it("sees an Aurora, but is not in one most of the time", function()
			t.expect(markTime(run, "first Aurora") ~= nil).toBe(true)
			t.expect(run.auroraShare < 0.4).toBe(true)
		end)

		t.it("does not live off stars alone", function()
			t.expect(run.starShare > 0.03 and run.starShare < 0.5).toBe(true)
		end)

		t.it("ends in a legal state", function()
			t.expect(Game.check(run.session)).toBeNil()
		end)
	end)

	t.describe("Pacing: engaged player, first 45 minutes", function()
		local run = Bot.play(Bot.PLAYERS.engaged, { seed = 1, seconds = 45 * 60, sunrises = 0 })

		t.it("is not offered a Sunrise in the first half hour of one sitting", function()
			local at = markTime(run, "Sunrise available")
			t.expect(at == nil or at >= 30 * 60).toBe(true)
		end)

		t.it("unlocks prisms and lenses along the way", function()
			t.expect(markTime(run, "first prism") ~= nil).toBe(true)
			t.expect(markTime(run, "first lens") ~= nil).toBe(true)
			t.expect(run.session.data.yardSize >= 9).toBe(true)
		end)

		t.it("has not run out of things to buy", function()
			t.expect(run.session.data.yardSize < Balance.MAX_YARD).toBe(true)
			t.expect(longestWait(run, 30 * 60, 45 * 60) <= 420).toBe(true)
		end)
	end)

	t.describe("Pacing: coming back", function()
		t.it("makes the first night away worth more than the first session, and enough to move on", function()
			local first = Bot.play(Bot.PLAYERS.casual, { seed = 2, seconds = 15 * 60, sunrises = 0 })
			local data = first.session.data
			local before = data.lifetimeGlow
			local away = Bot.away(data, 16, Bot.PLAYERS.casual)
			t.expect(away.full).toBe(true)
			t.expect(away.seconds).toBe(Balance.lantern.hours * 3600)
			t.expect(away.gain > before).toBe(true)
			local second = Bot.play(Bot.PLAYERS.casual, { seed = 2, seconds = 5 * 60, sunrises = 0, data = data })
			t.expect(#second.purchaseTimes >= 10).toBe(true)
		end)
	end)
end
