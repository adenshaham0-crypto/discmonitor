--!strict
local TestKit = require("../lib/TestKit")
local Balance = require("../../src/shared/Config/Balance")
local Catalog = require("../../src/shared/Config/Catalog")
local Costs = require("../../src/shared/Logic/Costs")
local Game = require("../../src/shared/Logic/Game")
local ShopRules = require("../../src/shared/Logic/ShopRules")
local TableUtil = require("../../src/shared/Util/TableUtil")

local DAY = 86400
-- Midnight UTC of some day, so offsets within the day read plainly.
local MIDNIGHT = 20_000 * DAY
local NOW = MIDNIGHT + 12 * 3600
local LIMIT = Balance.timeSkipDailyLimit
local KIT = Balance.starterKit

local function fresh(): Game.Session
	return Game.open(Game.newData(777, NOW))
end

-- The starter yard with its first mirror placed, so it earns.
local function earning(): Game.Session
	local session = fresh()
	Game.place(session, "m", 3, 3, 1)
	return session
end

-- A generated yard of the given size, as it is right after a Sunrise.
local function grown(size: number, sunrises: number?): Game.Session
	local data = Game.newData(999, NOW)
	data.glow = 1e18
	data.yardSize = size
	data.sunrises = sunrises or 0
	return Game.open(data)
end

return function(t: TestKit.TestKit)
	t.describe("ShopRules Time Skip value", function()
		t.it("knows the seconds of every Time Skip product and of nothing else", function()
			t.expect(ShopRules.skipSeconds("skip_15m")).toBe(900)
			t.expect(ShopRules.skipSeconds("skip_1h")).toBe(3600)
			t.expect(ShopRules.skipSeconds("skip_8h")).toBe(28800)
			t.expect(ShopRules.skipSeconds("starter_kit")).toBeNil()
			t.expect(ShopRules.skipSeconds("light_beacon")).toBeNil()
			t.expect(ShopRules.skipSeconds("")).toBeNil()
			t.expect(ShopRules.skipSeconds(nil)).toBeNil()
			t.expect(ShopRules.skipSeconds(900)).toBeNil()
			t.expect(ShopRules.skipSeconds({})).toBeNil()
		end)

		t.it("treats exactly the Catalog's skip products as Time Skips", function()
			for key in Catalog.products do
				local isSkip = string.sub(key, 1, 5) == "skip_"
				t.expect(ShopRules.skipSeconds(key) ~= nil).toBe(isSkip)
			end
		end)

		t.it("is worth the yard's base rate times the seconds", function()
			local session = earning()
			t.expect(session.baseRate).toBeGreaterThan(0)
			t.expect(ShopRules.skipValue(session, "skip_15m", nil)).toBeCloseTo(session.baseRate * 900)
			t.expect(ShopRules.skipValue(session, "skip_8h", nil)).toBeCloseTo(session.baseRate * 28800)
		end)

		t.it("counts the multipliers the player owns but not the Aurora", function()
			local session = earning()
			local base = ShopRules.skipValue(session, "skip_1h", nil)
			t.expect(ShopRules.skipValue(session, "skip_1h", { doubleGlow = true })).toBeCloseTo(base * 2)
			t.expect(ShopRules.skipValue(session, "skip_1h", { plus = true })).toBeCloseTo(base * 1.1)
			t.expect(ShopRules.skipValue(session, "skip_1h", { aurora = true, friends = 3, posts = 5 }))
				.toBeCloseTo(base)
		end)

		t.it("is exactly what Game.grantSeconds then adds, so the amount shown is the amount granted", function()
			for _, key in { "skip_15m", "skip_1h", "skip_8h" } do
				for _, live in { {}, { doubleGlow = true }, { doubleGlow = true, plus = true, aurora = true } } do
					local session = earning()
					local shown = ShopRules.skipValue(session, key, live)
					local before = session.data.glow
					local granted = Game.grantSeconds(session, ShopRules.skipSeconds(key) :: number, live)
					t.expect(granted).toBe(shown)
					t.expect(session.data.glow - before).toBe(shown)
				end
			end
		end)

		t.it("is 0 for a yard that earns nothing and for a key that is not a Time Skip", function()
			t.expect(ShopRules.skipValue(fresh(), "skip_8h", { doubleGlow = true })).toBe(0)
			t.expect(ShopRules.skipValue(earning(), "starter_kit", nil)).toBe(0)
			t.expect(ShopRules.skipValue(earning(), nil, nil)).toBe(0)
		end)

		t.it("does not change the session", function()
			local session = earning()
			local before = TableUtil.deepCopy(session.data)
			ShopRules.skipValue(session, "skip_8h", { doubleGlow = true })
			t.expect(session.data).toEqual(before)
		end)
	end)

	t.describe("ShopRules daily Time Skip guard", function()
		t.it("numbers days from the unix epoch in UTC", function()
			t.expect(ShopRules.day(0)).toBe(0)
			t.expect(ShopRules.day(DAY - 1)).toBe(0)
			t.expect(ShopRules.day(DAY)).toBe(1)
			t.expect(ShopRules.day(MIDNIGHT)).toBe(20_000)
			t.expect(ShopRules.day(MIDNIGHT - 1)).toBe(19_999)
			t.expect(ShopRules.day(MIDNIGHT + DAY - 1)).toBe(20_000)
			t.expect(ShopRules.day(MIDNIGHT + 0.5)).toBe(20_000)
		end)

		t.it("offers the full limit to a player with no record", function()
			t.expect(LIMIT).toBe(5)
			t.expect(ShopRules.skipsToday(nil, NOW)).toBe(0)
			t.expect(ShopRules.skipsLeft(nil, NOW)).toBe(LIMIT)
		end)

		t.it("counts down one per recorded skip and stops at the limit", function()
			local record: any = nil
			for used = 1, LIMIT do
				record = ShopRules.recordSkip(record, NOW + used)
				t.expect(record).toEqual({ day = ShopRules.day(NOW), count = used })
				t.expect(ShopRules.skipsToday(record, NOW + used)).toBe(used)
				t.expect(ShopRules.skipsLeft(record, NOW + used)).toBe(LIMIT - used)
			end
			t.expect(ShopRules.skipsLeft(record, NOW + 60)).toBe(0)
		end)

		t.it("keeps counting past the limit without ever offering a negative number", function()
			-- A skip bought outside the shop is still granted and still counted.
			local record: any = { day = ShopRules.day(NOW), count = LIMIT }
			record = ShopRules.recordSkip(record, NOW)
			t.expect(record.count).toBe(LIMIT + 1)
			t.expect(ShopRules.skipsLeft(record, NOW)).toBe(0)
		end)

		t.it("holds until the last second of the UTC day and resets at midnight", function()
			local record = { day = ShopRules.day(NOW), count = LIMIT }
			t.expect(ShopRules.skipsLeft(record, MIDNIGHT)).toBe(0)
			t.expect(ShopRules.skipsLeft(record, MIDNIGHT + DAY - 1)).toBe(0)
			t.expect(ShopRules.skipsLeft(record, MIDNIGHT + DAY)).toBe(LIMIT)
			t.expect(ShopRules.skipsToday(record, MIDNIGHT + DAY)).toBe(0)
		end)

		t.it("starts a new count on a new day", function()
			local record = { day = ShopRules.day(NOW), count = 4 }
			local nextDay = ShopRules.recordSkip(record, NOW + DAY)
			t.expect(nextDay).toEqual({ day = ShopRules.day(NOW) + 1, count = 1 })
			-- The old record is left as it was.
			t.expect(record).toEqual({ day = ShopRules.day(NOW), count = 4 })
		end)

		t.it("ignores a record dated in the future", function()
			local record = { day = ShopRules.day(NOW) + 3, count = LIMIT }
			t.expect(ShopRules.skipsLeft(record, NOW)).toBe(LIMIT)
			t.expect(ShopRules.recordSkip(record, NOW)).toEqual({ day = ShopRules.day(NOW), count = 1 })
		end)

		t.it("treats a malformed stored record as nothing recorded", function()
			local today = ShopRules.day(NOW)
			local bad: { any } = {
				false,
				7,
				"record",
				{},
				{ count = 3 },
				{ day = today },
				{ day = today, count = -2 },
				{ day = today, count = 1.5 },
				{ day = today, count = 0 / 0 },
				{ day = today, count = "3" },
				{ day = tostring(today), count = 3 },
			}
			for _, record in bad do
				t.expect(ShopRules.skipsToday(record, NOW)).toBe(0)
				t.expect(ShopRules.skipsLeft(record, NOW)).toBe(LIMIT)
				t.expect(ShopRules.recordSkip(record, NOW)).toEqual({ day = today, count = 1 })
			end
		end)

		t.it("offers nothing more for an absurdly large stored count", function()
			t.expect(ShopRules.skipsLeft({ day = ShopRules.day(NOW), count = 1e9 }, NOW)).toBe(0)
		end)
	end)

	t.describe("ShopRules Aurora queue", function()
		local beacon = Balance.beacon
		local T = 5_000_000.25

		t.it("has nothing queued when there is no Aurora", function()
			t.expect(ShopRules.auroraQueued(0, T)).toBe(0)
			t.expect(ShopRules.canQueueAurora(0, T)).toBe(true)
		end)

		t.it("has nothing queued once the Aurora has ended", function()
			t.expect(ShopRules.auroraQueued(T - 1, T)).toBe(0)
			t.expect(ShopRules.auroraQueued(T, T)).toBe(0)
		end)

		t.it("measures the seconds still to run", function()
			t.expect(ShopRules.auroraQueued(T + 180, T)).toBe(180)
			t.expect(ShopRules.auroraQueued(T + 0.5, T)).toBe(0.5)
		end)

		t.it("allows a purchase exactly up to the queue cap", function()
			local room = beacon.queueCapSeconds - beacon.boughtAuroraSeconds
			t.expect(ShopRules.canQueueAurora(T + room - 1, T)).toBe(true)
			t.expect(ShopRules.canQueueAurora(T + room, T)).toBe(true)
			t.expect(ShopRules.canQueueAurora(T + room + 1, T)).toBe(false)
			t.expect(ShopRules.canQueueAurora(T + beacon.queueCapSeconds, T)).toBe(false)
		end)

		t.it("fits as many bought Auroras as the cap holds, back to back", function()
			local ends = 0
			local bought = 0
			while ShopRules.canQueueAurora(ends, T) do
				ends = math.max(ends, T) + beacon.boughtAuroraSeconds
				bought += 1
				t.expect(bought).toBeAtMost(100)
			end
			t.expect(bought).toBe(beacon.queueCapSeconds / beacon.boughtAuroraSeconds)
			t.expect(ShopRules.auroraQueued(ends, T)).toBe(beacon.queueCapSeconds)
		end)

		t.it("treats a missing or malformed attribute as no Aurora", function()
			for _, bad in { "soon", false, {}, 0 / 0, math.huge } :: { any } do
				t.expect(ShopRules.auroraQueued(bad, T)).toBe(0)
				t.expect(ShopRules.canQueueAurora(bad, T)).toBe(true)
			end
			t.expect(ShopRules.auroraQueued(nil, T)).toBe(0)
		end)
	end)

	t.describe("ShopRules Starter Kit", function()
		t.it("owes nothing to a player without a kit", function()
			local session = fresh()
			local mirrors, lenses = ShopRules.kitDue(session, 0, nil)
			t.expect(mirrors).toBe(0)
			t.expect(lenses).toBe(0)
			local before = TableUtil.deepCopy(session.data)
			local record, gaveMirrors, gaveLenses = ShopRules.kitDeliver(session, 0, nil)
			t.expect(gaveMirrors).toBe(0)
			t.expect(gaveLenses).toBe(0)
			t.expect(record).toEqual({ run = 0, mirrors = 0, lenses = 0 })
			t.expect(session.data).toEqual(before)
		end)

		t.it("hands a new player the mirrors at once and holds the lens until the yard can own one", function()
			local session = fresh()
			t.expect(Costs.cap("lens", session.data.yardSize)).toBe(0)
			local record, mirrors, lenses = ShopRules.kitDeliver(session, 1, nil)
			t.expect(mirrors).toBe(KIT.mirrors)
			t.expect(lenses).toBe(0)
			t.expect(record).toEqual({ run = 0, mirrors = KIT.mirrors, lenses = 0 })
			t.expect(session.data.bag).toEqual({ m = Balance.mirror.free + KIT.mirrors })
			t.expect(Game.owned(session, "mirror")).toBe(Balance.mirror.free + KIT.mirrors)
			t.expect(Game.check(session)).toBeNil()
		end)

		t.it("lets the kit's pieces be placed like any other", function()
			local session = fresh()
			ShopRules.kitDeliver(session, 1, nil)
			for column = 1, 5 do
				t.expect(Game.place(session, "m", column, 2, 0).ok).toBe(true)
			end
			t.expect(Game.check(session)).toBeNil()
		end)

		t.it("does nothing when called again with the saved record", function()
			local session = fresh()
			local record = ShopRules.kitDeliver(session, 1, nil)
			local before = TableUtil.deepCopy(session.data)
			for _ = 1, 3 do
				local again, mirrors, lenses = ShopRules.kitDeliver(session, 1, record)
				t.expect(mirrors).toBe(0)
				t.expect(lenses).toBe(0)
				t.expect(again).toEqual(record)
				record = again
			end
			t.expect(session.data).toEqual(before)
		end)

		t.it("does not hand the pieces out twice after a save and reload", function()
			local session = fresh()
			local record = ShopRules.kitDeliver(session, 1, nil)
			local reloaded = Game.open(TableUtil.deepCopy(session.data))
			local _, mirrors, lenses = ShopRules.kitDeliver(reloaded, 1, TableUtil.deepCopy(record))
			t.expect(mirrors).toBe(0)
			t.expect(lenses).toBe(0)
			t.expect(Game.owned(reloaded, "mirror")).toBe(Balance.mirror.free + KIT.mirrors)
		end)

		t.it("delivers the lens when the yard grows to a size that may own one", function()
			local session = grown(7)
			local record = ShopRules.kitDeliver(session, 1, nil)
			t.expect(record.lenses).toBe(0)
			t.expect(Game.owned(session, "lens")).toBe(0)

			t.expect(Game.expand(session).ok).toBe(true)
			t.expect(Costs.cap("lens", session.data.yardSize)).toBeGreaterThan(0)
			local dueMirrors, dueLenses = ShopRules.kitDue(session, 1, record)
			t.expect(dueMirrors).toBe(0)
			t.expect(dueLenses).toBe(KIT.lenses)

			local after, mirrors, lenses = ShopRules.kitDeliver(session, 1, record)
			t.expect(mirrors).toBe(0)
			t.expect(lenses).toBe(KIT.lenses)
			t.expect(after).toEqual({ run = 0, mirrors = KIT.mirrors, lenses = KIT.lenses })
			t.expect(session.data.bag.l).toBe(KIT.lenses)
			t.expect(Game.owned(session, "lens")).toBe(KIT.lenses)
			t.expect(Game.check(session)).toBeNil()
		end)

		t.it("counts toward the caps: a kit lens fills the slot a bought lens would", function()
			local session = grown(8)
			ShopRules.kitDeliver(session, 1, nil)
			t.expect(Costs.cap("lens", 8)).toBe(1)
			t.expect(Game.buy(session, "lens").reason).toBe(Game.Reason.cap)
		end)

		t.it("never pushes a kind past its cap, and delivers the rest as the cap rises", function()
			local session = grown(5)
			local cap = Costs.cap("mirror", 5)
			while Game.owned(session, "mirror") < cap - 1 do
				t.expect(Game.buy(session, "mirror").ok).toBe(true)
			end
			-- Room for exactly one of the three.
			local record, mirrors = ShopRules.kitDeliver(session, 1, nil)
			t.expect(mirrors).toBe(1)
			t.expect(record.mirrors).toBe(1)
			t.expect(Game.owned(session, "mirror")).toBe(cap)
			t.expect(Game.check(session)).toBeNil()

			local _, none = ShopRules.kitDeliver(session, 1, record)
			t.expect(none).toBe(0)

			t.expect(Game.expand(session).ok).toBe(true)
			local grownCap = Costs.cap("mirror", 6)
			local after, more = ShopRules.kitDeliver(session, 1, record)
			t.expect(more).toBe(grownCap - cap)
			t.expect(after.mirrors).toBe(1 + grownCap - cap)
			t.expect(Game.owned(session, "mirror")).toBe(grownCap)
			t.expect(Game.check(session)).toBeNil()
		end)

		t.it("gives nothing to a yard that is already full of bought pieces", function()
			local session = grown(5)
			while Game.owned(session, "mirror") < Costs.cap("mirror", 5) do
				Game.buy(session, "mirror")
			end
			local before = TableUtil.deepCopy(session.data)
			local record, mirrors, lenses = ShopRules.kitDeliver(session, 1, nil)
			t.expect(mirrors).toBe(0)
			t.expect(lenses).toBe(0)
			t.expect(record).toEqual({ run = 0, mirrors = 0, lenses = 0 })
			t.expect(session.data).toEqual(before)
		end)

		t.it("comes back after a Sunrise", function()
			local session = grown(8)
			local record = ShopRules.kitDeliver(session, 1, nil)
			t.expect(record).toEqual({ run = 0, mirrors = KIT.mirrors, lenses = KIT.lenses })

			session.data.runGlow = Balance.sunrise.threshold
			t.expect(Game.sunrise(session, 1, NOW + 10).ok).toBe(true)
			-- The Sunrise swept the bag back to the free mirrors and one crystal.
			t.expect(session.data.bag).toEqual({ m = Balance.mirror.free, c1 = 1 })
			t.expect(session.data.sunrises).toBe(1)

			local after, mirrors, lenses = ShopRules.kitDeliver(session, 1, record)
			t.expect(mirrors).toBe(KIT.mirrors)
			-- Back to the starting size, where no lens may be owned yet.
			t.expect(lenses).toBe(0)
			t.expect(after).toEqual({ run = 1, mirrors = KIT.mirrors, lenses = 0 })
			t.expect(session.data.bag.m).toBe(Balance.mirror.free + KIT.mirrors)
			t.expect(Game.check(session)).toBeNil()

			local _, repeatMirrors = ShopRules.kitDeliver(session, 1, after)
			t.expect(repeatMirrors).toBe(0)
		end)

		t.it("comes back after every Sunrise, not only the first", function()
			local session = grown(5)
			local record: any = nil
			for run = 0, 3 do
				local mirrors: number
				record, mirrors = ShopRules.kitDeliver(session, 1, record)
				t.expect(mirrors).toBe(KIT.mirrors)
				t.expect(record.run).toBe(run)
				session.data.runGlow = Balance.sunrise.threshold
				t.expect(Game.sunrise(session, 2, NOW + run).ok).toBe(true)
			end
		end)

		t.it("honours a second kit bought outside the shop, still inside the caps", function()
			local session = grown(9)
			t.expect(Costs.cap("lens", 9)).toBe(2)
			local record, mirrors, lenses = ShopRules.kitDeliver(session, 2, nil)
			t.expect(mirrors).toBe(2 * KIT.mirrors)
			t.expect(lenses).toBe(2 * KIT.lenses)
			t.expect(record).toEqual({ run = 0, mirrors = 2 * KIT.mirrors, lenses = 2 * KIT.lenses })
			t.expect(Game.check(session)).toBeNil()
		end)

		t.it("tops up when a second kit arrives after the first was delivered", function()
			local session = grown(9)
			local record = ShopRules.kitDeliver(session, 1, nil)
			local after, mirrors, lenses = ShopRules.kitDeliver(session, 2, record)
			t.expect(mirrors).toBe(KIT.mirrors)
			t.expect(lenses).toBe(KIT.lenses)
			t.expect(after).toEqual({ run = 0, mirrors = 2 * KIT.mirrors, lenses = 2 * KIT.lenses })
		end)

		t.it("bounds what a corrupt kit count could hand out", function()
			local session = grown(11)
			local _, mirrors, lenses = ShopRules.kitDeliver(session, 1e9, nil)
			t.expect(mirrors).toBe(Costs.cap("mirror", 11) - Balance.mirror.free)
			t.expect(lenses).toBe(Costs.cap("lens", 11))
			t.expect(Game.check(session)).toBeNil()
		end)

		t.it("treats a malformed kit count as no kit", function()
			for _, bad in { -1, 1.5, 0 / 0, "1", true, {} } :: { any } do
				local session = fresh()
				local mirrors, lenses = ShopRules.kitDue(session, bad, nil)
				t.expect(mirrors).toBe(0)
				t.expect(lenses).toBe(0)
			end
			local mirrors = ShopRules.kitDue(fresh(), nil, nil)
			t.expect(mirrors).toBe(0)
		end)

		t.it("treats a malformed stored record as nothing delivered in this run", function()
			local bad: { any } = {
				false,
				3,
				"kit",
				{},
				{ mirrors = 3, lenses = 1 },
				{ run = "0", mirrors = 3, lenses = 1 },
				{ run = 5, mirrors = 3, lenses = 1 },
			}
			for _, record in bad do
				local session = fresh()
				local mirrors = ShopRules.kitDue(session, 1, record)
				t.expect(mirrors).toBe(KIT.mirrors)
			end
			-- The right run with junk counts: each junk count reads as 0.
			local session = fresh()
			local mirrors = ShopRules.kitDue(session, 1, { run = 0, mirrors = -4, lenses = "x" })
			t.expect(mirrors).toBe(KIT.mirrors)
		end)

		t.it("does not take pieces back when the record says more was delivered than the kit holds", function()
			local session = fresh()
			local before = TableUtil.deepCopy(session.data)
			local record, mirrors, lenses = ShopRules.kitDeliver(session, 1, { run = 0, mirrors = 99, lenses = 99 })
			t.expect(mirrors).toBe(0)
			t.expect(lenses).toBe(0)
			t.expect(record).toEqual({ run = 0, mirrors = 99, lenses = 99 })
			t.expect(session.data).toEqual(before)
		end)

		t.it("returns a new record and leaves the one it was given alone", function()
			local session = fresh()
			local given = { run = 0, mirrors = 1, lenses = 0 }
			local record = ShopRules.kitDeliver(session, 1, given)
			t.expect(record == given).toBe(false)
			t.expect(given).toEqual({ run = 0, mirrors = 1, lenses = 0 })
			t.expect(record).toEqual({ run = 0, mirrors = KIT.mirrors, lenses = 0 })
		end)

		t.it("only ever adds mirrors and lenses to the bag, and no Glow", function()
			local session = grown(11)
			local before = TableUtil.deepCopy(session.data)
			ShopRules.kitDeliver(session, 1, nil)
			local after = TableUtil.deepCopy(session.data)
			t.expect(after.bag.m - (before.bag.m or 0)).toBe(KIT.mirrors)
			t.expect(after.bag.l - (before.bag.l or 0)).toBe(KIT.lenses)
			after.bag = before.bag
			t.expect(after).toEqual(before)
		end)

		t.it("names the kit's one-time Glow", function()
			t.expect(ShopRules.kitGlow()).toBe(KIT.glow)
			t.expect(ShopRules.kitGlow()).toBe(5000)
		end)
	end)
end
