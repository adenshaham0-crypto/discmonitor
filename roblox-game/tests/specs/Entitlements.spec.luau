--!strict
local TestKit = require("../lib/TestKit")
local Balance = require("../../src/shared/Config/Balance")
local Catalog = require("../../src/shared/Config/Catalog")
local Accrual = require("../../src/shared/Logic/Accrual")
local Entitlements = require("../../src/shared/Logic/Entitlements")
local Game = require("../../src/shared/Logic/Game")

local NOW = 1_800_000_000
local NONE: Entitlements.Owns = {}

local function everyPass(): Entitlements.Owns
	local owns: Entitlements.Owns = {}
	for key in Catalog.passes do
		owns[key] = true
	end
	return owns
end

-- A session that earns something: the starter yard with its first mirror placed.
local function earning(): Game.Session
	local session = Game.open(Game.newData(4242, NOW))
	Game.place(session, "m", 3, 3, 1)
	return session
end

return function(t: TestKit.TestKit)
	t.describe("Entitlements keys", function()
		t.it("names passes that exist in the Catalog", function()
			t.expect(Catalog.passes[Entitlements.DOUBLE_GLOW] ~= nil).toBe(true)
			t.expect(Catalog.passes[Entitlements.LONG_LANTERN] ~= nil).toBe(true)
			t.expect(Entitlements.DOUBLE_GLOW == Entitlements.LONG_LANTERN).toBe(false)
		end)
	end)

	t.describe("Entitlements.live", function()
		t.it("gives no multiplier to a player who owns nothing", function()
			local live = Entitlements.live(NONE, false, false)
			t.expect(live).toEqual({ doubleGlow = false, plus = false, aurora = false })
			t.expect(Accrual.live(live)).toBe(1)
			t.expect(Accrual.awayLive(live)).toBe(1)
		end)

		t.it("always returns the same three boolean fields, so results can be compared", function()
			for _, owns in { NONE, everyPass() } do
				for _, plus in { false, true } do
					for _, aurora in { false, true } do
						local live = Entitlements.live(owns, plus, aurora) :: { [string]: any }
						local fields = 0
						for _, value in live do
							fields += 1
							t.expect(type(value)).toBe("boolean")
						end
						t.expect(fields).toBe(3)
					end
				end
			end
		end)

		t.it("doubles income for Double Glow, online and in the Lantern", function()
			local live = Entitlements.live({ double_glow = true }, false, false)
			t.expect(live.doubleGlow).toBe(true)
			t.expect(Accrual.live(live)).toBe(Balance.multiplier.doubleGlowPass)
			t.expect(Accrual.awayLive(live)).toBe(Balance.multiplier.doubleGlowPass)
		end)

		t.it("adds the subscriber perk, online and in the Lantern", function()
			local live = Entitlements.live(NONE, true, false)
			t.expect(live.plus).toBe(true)
			t.expect(Accrual.live(live)).toBeCloseTo(Balance.multiplier.plusPerk)
			t.expect(Accrual.awayLive(live)).toBeCloseTo(Balance.multiplier.plusPerk)
		end)

		t.it("applies the Aurora only while the player is online", function()
			local live = Entitlements.live(NONE, false, true)
			t.expect(live.aurora).toBe(true)
			t.expect(Accrual.live(live)).toBe(Balance.multiplier.aurora)
			t.expect(Accrual.awayLive(live)).toBe(1)
		end)

		t.it("stacks every source by multiplication", function()
			local m = Balance.multiplier
			local live = Entitlements.live({ double_glow = true }, true, true)
			t.expect(Accrual.live(live)).toBeCloseTo(m.doubleGlowPass * m.plusPerk * m.aurora)
			t.expect(Accrual.awayLive(live)).toBeCloseTo(m.doubleGlowPass * m.plusPerk)
		end)

		t.it("gives nothing for the passes that are cosmetic or client features", function()
			local owns: Entitlements.Owns = { long_lantern = true, spectrum_pack = true, blueprint_book = true }
			t.expect(Entitlements.live(owns, false, false)).toEqual({
				doubleGlow = false,
				plus = false,
				aurora = false,
			})
		end)

		t.it("gives a player who owns every pass exactly the Double Glow multiplier", function()
			t.expect(Accrual.live(Entitlements.live(everyPass(), false, false))).toBe(Balance.multiplier.doubleGlowPass)
		end)

		t.it("counts only an explicit true as owned", function()
			local odd: { any } = { false, 0, 1, "true", {} }
			for _, value in odd do
				local owns = { double_glow = value, long_lantern = value } :: any
				t.expect(Entitlements.live(owns, false, false).doubleGlow).toBe(false)
				t.expect(Entitlements.longLantern(owns)).toBe(false)
			end
		end)

		t.it("ignores keys that are not passes", function()
			local owns: Entitlements.Owns = { doubleGlow = true, DOUBLE_GLOW = true, starter_kit = true }
			t.expect(Entitlements.live(owns, false, false).doubleGlow).toBe(false)
		end)

		t.it("treats an ownership table that has not arrived yet as owning nothing", function()
			-- The client reads `owns` from replicated state, which is absent until the first snapshot.
			local missing: any = nil
			t.expect(Entitlements.live(missing, false, false)).toEqual({
				doubleGlow = false,
				plus = false,
				aurora = false,
			})
			t.expect(Entitlements.longLantern(missing)).toBe(false)
			t.expect(Entitlements.live("double_glow" :: any, false, false).doubleGlow).toBe(false)
		end)

		t.it("turns anything but true into false for the two flags", function()
			local live = Entitlements.live(NONE, nil :: any, 1 :: any)
			t.expect(live.plus).toBe(false)
			t.expect(live.aurora).toBe(false)
		end)

		t.it("does not change or keep the table it is given", function()
			local owns: Entitlements.Owns = { double_glow = true }
			local live = Entitlements.live(owns, false, false)
			t.expect(owns).toEqual({ double_glow = true })
			owns.double_glow = nil
			t.expect(live.doubleGlow).toBe(true)
			t.expect(Entitlements.live(owns, false, false).doubleGlow).toBe(false)
		end)

		t.it("drives the income the game pays", function()
			local plain, boosted = earning(), earning()
			local gainPlain = Game.settle(plain, NOW + 60, Entitlements.live(NONE, false, false))
			local gainBoosted = Game.settle(boosted, NOW + 60, Entitlements.live({ double_glow = true }, false, true))
			t.expect(gainPlain).toBeGreaterThan(0)
			t.expect(gainBoosted).toBeCloseTo(gainPlain * Balance.multiplier.doubleGlowPass * Balance.multiplier.aurora)
		end)
	end)

	t.describe("Entitlements.longLantern", function()
		t.it("is false without the pass and true with it", function()
			t.expect(Entitlements.longLantern(NONE)).toBe(false)
			t.expect(Entitlements.longLantern({ double_glow = true })).toBe(false)
			t.expect(Entitlements.longLantern({ long_lantern = true })).toBe(true)
			t.expect(Entitlements.longLantern(everyPass())).toBe(true)
		end)

		t.it("lengthens the time the Lantern stores from 8 hours to 24", function()
			local away = 30 * 3600
			t.expect(Accrual.awaySeconds(away, Entitlements.longLantern(NONE))).toBe(Balance.lantern.hours * 3600)
			t.expect(Accrual.awaySeconds(away, Entitlements.longLantern({ long_lantern = true })))
				.toBe(Balance.lantern.passHours * 3600)
		end)

		t.it("drives the away earnings the game pays", function()
			local short, long = earning(), earning()
			local later = NOW + 30 * 3600
			local awayShort = Game.collectAway(short, later, nil, Entitlements.longLantern(NONE))
			local awayLong = Game.collectAway(long, later, nil, Entitlements.longLantern({ long_lantern = true }))
			t.expect(awayShort.seconds).toBe(Balance.lantern.hours * 3600)
			t.expect(awayLong.seconds).toBe(Balance.lantern.passHours * 3600)
			t.expect(awayLong.gain).toBeCloseTo(awayShort.gain * Balance.lantern.passHours / Balance.lantern.hours)
			t.expect(awayShort.full).toBe(true)
			t.expect(awayLong.full).toBe(true)
		end)
	end)
end
