--!strict
-- Onboarding.cue, rule 1 (build/polish/spec.md 4.2 and 7.1, P4): the ghost mirror on the starter yard, and nil once a
-- crystal has been lit, the ghost tile is taken, or it is not free to build on. The Cue is the contract's shape.
local Balance = require("../../src/shared/Config/Balance")
local BeamSim = require("../../src/shared/Logic/BeamSim")
local Game = require("../../src/shared/Logic/Game")
local Onboarding = require("../../src/shared/Logic/Onboarding")
local TableUtil = require("../../src/shared/Util/TableUtil")
local TestKit = require("../lib/TestKit")

-- The starter data, as YardService opens it, with `layout` in place of its own.
local function open(layout: string?): Game.Session
	local data = TableUtil.deepCopy(Game.newData(1, 1800000000))
	if layout ~= nil then
		data.layout = layout
	end
	return Game.open(data)
end

local function context(lifetimeGlow: number?): Onboarding.Context
	return { t = 0, idle = 0, glow = 0, lifetimeGlow = lifetimeGlow or 0 }
end

-- The fields of the contract's Cue and the type of each (a "?" type may be nil).
local CUE_FIELDS: { [string]: string } = {
	id = "string",
	where = "string",
	x = "number?",
	y = "number?",
	kind = "string?",
	o = "number?",
	fromX = "number?",
	fromY = "number?",
	button = "string?",
}

return function(t: TestKit.TestKit)
	t.describe("Balance.firstMinute", function()
		t.it("adds the ghost and keeps starAt", function()
			t.expect(Balance.firstMinute.ghost).toEqual({ x = 3, y = 3, o = 1 })
			t.expect(Balance.firstMinute.starAt).toBe(45)
		end)
	end)

	t.describe("Onboarding.cue", function()
		t.it("gives the starter the ghost mirror on (3,3), o = 1", function()
			local session = open()
			t.expect(session.data.layout).toBe("c1@3,5")
			local cue = Onboarding.cue(session, context())
			t.expect(cue).toEqual({ id = "ghostMirror", where = "tile", x = 3, y = 3, kind = "mirror", o = 1 })
			t.expect(Onboarding.GHOST_MIRROR).toBe("ghostMirror")
		end)

		t.it("gives nil once any Glow has been earned", function()
			local session = open()
			t.expect(Onboarding.cue(session, context(0.5))).toBeNil()
			t.expect(Onboarding.cue(session, context(40))).toBeNil()
		end)

		t.it("gives nil when (3,3) is taken, even by a mirror that lights nothing", function()
			local lighting = open("m1@3,3;c1@3,5")
			t.expect(Onboarding.cue(lighting, context())).toBeNil()
			local dark = open("m0@3,3;c1@3,5")
			t.expect(dark.result.pay[BeamSim.key(3, 5)]).toBeNil()
			t.expect(dark.pieces[BeamSim.key(3, 3)] ~= nil).toBe(true)
			t.expect(Onboarding.cue(dark, context())).toBeNil()
		end)

		t.it("gives nil while a crystal is lit, with (3,3) still empty", function()
			local session = open("m1@2,3;c1@2,5")
			t.expect(session.result.pay[BeamSim.key(2, 5)] ~= nil).toBe(true)
			t.expect(session.pieces[BeamSim.key(3, 3)]).toBeNil()
			t.expect(Onboarding.cue(session, context())).toBeNil()
		end)

		t.it("gives nil when the ghost tile is a rock", function()
			local session = open()
			local terrain = table.clone(session.terrain)
			terrain.rocks = table.clone(terrain.rocks)
			terrain.rocks[BeamSim.key(3, 3)] = true
			local rocky = table.clone(session)
			rocky.terrain = terrain
			t.expect(Onboarding.cue(rocky, context())).toBeNil()
			-- The starter's own terrain is untouched.
			t.expect(Onboarding.cue(open(), context())).toEqual({
				id = "ghostMirror",
				where = "tile",
				x = 3,
				y = 3,
				kind = "mirror",
				o = 1,
			})
		end)

		t.it("matches the contract's Cue shape and leaves the session alone", function()
			local session = open()
			local before = TableUtil.deepCopy(session.data)
			local cue = Onboarding.cue(session, context())
			t.expect(cue ~= nil).toBe(true)
			if cue == nil then
				return
			end
			for key, value in cue :: any do
				local want = CUE_FIELDS[key]
				t.expect(want ~= nil).toBe(true)
				if want ~= nil then
					t.expect(type(value)).toBe((string.gsub(want, "%?$", "")))
				end
			end
			for key, want in CUE_FIELDS do
				if string.sub(want, -1) ~= "?" then
					t.expect((cue :: any)[key] ~= nil).toBe(true)
				end
			end
			t.expect(cue.where == "tile" or cue.where == "tray" or cue.where == "bar").toBe(true)
			t.expect(session.data).toEqual(before)
			-- Pure: the same question gives the same answer.
			t.expect(Onboarding.cue(session, context())).toEqual(cue)
		end)
	end)
end
