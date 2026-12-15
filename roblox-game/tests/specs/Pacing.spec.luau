--!strict
-- Guards the feel of the economy. A scripted player plays the real rules; if a balance change
-- makes the opening drag, opens a long dead wait, or brings the first Sunrise far too early,
-- these fail. The bounds are deliberately loose: they catch breakage, not taste.
local TestKit = require("../lib/TestKit")
local Balance = require("../../src/shared/Config/Balance")
local Bot = require("../../tools/lab/Bot")
local Derive = require("../../tools/lab/Derive")
local Game = require("../../src/shared/Logic/Game")

local markTime = Bot.markTime
local longestWait = Bot.longestWait

-- D28: in the first ten minutes no stretch of about three minutes passes without a new thing (a
-- yard expansion, the first placement of a new kind of piece, the first star caught, a reward
-- that unlocks something; a new crystal tier does not count). The bot is played on five seeds
-- and "about" is read as:
--   the middle seed of the five: 3 minutes plus a tolerance of 30 seconds;
--   the worst seed of the five: 4 minutes 30 seconds.
-- The rule cannot hold on every seed. After the first minute the rules have only three new
-- things to give before the 9x9 yard (7x7 with its free prism, 8x8, the first lens), and they
-- have nine minutes to cover, so any player who is a little faster or slower than planned gets
-- one stretch longer than three minutes. Before D28 the middle seed was about 5 minutes.
local QUIET_SEEDS = 5
local QUIET_MIDDLE = 3 * 60 + 30
local QUIET_WORST = 4 * 60 + 30

-- The longest stretch with nothing new in the first ten minutes, for seeds 1 to QUIET_SEEDS,
-- shortest first.
local function quietStretches(player: Bot.Player): { number }
	local stretches: { number } = {}
	for seed = 1, QUIET_SEEDS do
		local run = Bot.play(player, { seed = seed, seconds = 10 * 60, sunrises = 0 })
		local longest = Bot.longestQuiet(run, 0, 10 * 60)
		table.insert(stretches, longest)
	end
	table.sort(stretches)
	return stretches
end

return function(t: TestKit.TestKit)
	t.describe("Pacing: casual player, first 30 minutes", function()
		local run = Bot.play(Bot.PLAYERS.casual, { seed = 1, seconds = 30 * 60, sunrises = 0 })

		t.it("earns within seconds and buys something in the first half minute", function()
			t.expect((markTime(run, "first Glow") :: number) <= 15).toBe(true)
			t.expect(run.purchaseTimes[1] <= 30).toBe(true)
		end)

		t.it("catches the scripted first star in the first minute and grows the yard within two", function()
			local star = markTime(run, "first star") :: number
			t.expect(star >= Balance.firstMinute.starAt and star <= 60).toBe(true)
			t.expect((markTime(run, "expand to 6") :: number) <= 120).toBe(true)
		end)

		-- D28 targets, with "about" read the way the Yard Toy Contract reads it.
		t.it("reaches 7x7 at about minute 3 to 4 (between 2:30 and 4:30)", function()
			local at = markTime(run, "expand to 7") :: number
			t.expect(at >= 150 and at <= 270).toBe(true)
		end)

		t.it("places the free prism by about minute 5 to 6 (by 6:30), without paying for it", function()
			t.expect(markTime(run, "first prism")).toBe(markTime(run, "expand to 7"))
			t.expect((markTime(run, "first prism placed") :: number) <= 390).toBe(true)
		end)

		t.it("reaches 8x8 within ten minutes and its first lens within fifteen", function()
			t.expect((markTime(run, "expand to 8") :: number) <= 10 * 60).toBe(true)
			t.expect((markTime(run, "first lens placed") :: number) <= 15 * 60).toBe(true)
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

	t.describe("Pacing: something new about every three minutes in the first ten (D28)", function()
		for _, name in { "casual", "engaged" } do
			local stretches = quietStretches(Bot.PLAYERS[name])

			t.it(`holds for the {name} player on the middle seed, within the tolerance`, function()
				t.expect(stretches[(QUIET_SEEDS + 1) // 2] <= QUIET_MIDDLE).toBe(true)
			end)

			t.it(`never leaves the {name} player longer than four and a half minutes`, function()
				t.expect(stretches[QUIET_SEEDS] <= QUIET_WORST).toBe(true)
			end)
		end

		t.it("records the new things it counts, in order", function()
			local run = Bot.play(Bot.PLAYERS.casual, { seed = 1, seconds = 10 * 60, sunrises = 0 })
			local labels: { string } = {}
			local previous = 0
			for _, item in run.news do
				table.insert(labels, item.label)
				t.expect(item.time >= previous).toBe(true)
				previous = item.time
			end
			t.expect(labels).toEqual({
				"first mirror placed",
				"first star caught",
				"yard 6x6",
				"yard 7x7",
				"reward: free prism",
				"first prism placed",
				"yard 8x8",
			})
			-- A stretch is measured between new things, and to both ends of the window.
			t.expect(Bot.longestQuiet(run, 0, 10 * 60) >= 10 * 60 - previous).toBe(true)
			t.expect((Bot.longestQuiet(run, 0, 30))).toBe(22)
		end)
	end)

	t.describe("Pacing: prices come from the fit", function()
		-- D16: nobody edits an expansion or piece price by hand. Change the rule in
		-- tools/lab/Derive.luau, run tools/lab/fit.luau and paste what it prints.
		t.it("keeps every derived price in Balance equal to its rule", function()
			local prices = Derive.prices(Balance.crystalUpgradeCost)
			for size = Balance.START_YARD + 1, Balance.MAX_YARD do
				t.expect(Balance.expandCost[size]).toBe(prices.expand[size])
			end
			t.expect(Balance.prism.baseCost).toBe(prices.prism)
			t.expect(Balance.lens.baseCost).toBe(prices.lens)
			t.expect(Balance.tunnel.baseCost).toBe(prices.tunnel)
			-- Frozen by D29 until the Sunrise ladder (D30): the fit leaves these five alone, and they
			-- also set the 10x10 and 11x11 prices through Derive, so a hand edit must fail here.
			t.expect({ table.unpack(Balance.crystalUpgradeCost, 11, 15) }).toEqual({
				750000000,
				3250000000,
				14000000000,
				60000000000,
				275000000000,
			})
		end)

		t.it("lets the first star pay for the first expansion", function()
			t.expect(Balance.star.firstReward >= Balance.expandCost[Balance.START_YARD + 1]).toBe(true)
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
