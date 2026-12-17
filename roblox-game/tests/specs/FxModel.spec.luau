--!strict
-- FxModel (build/polish/spec.md 2.5, 4.2 and 7.1, P2): swaps, the causality beat's delays, chains, removals, upgrades,
-- copies without aliasing, and the rollback of a refused place. Sessions come from Game.open on the starter data.
local BeamSim = require("../../src/shared/Logic/BeamSim")
local FxModel = require("../../src/shared/Logic/FxModel")
local Game = require("../../src/shared/Logic/Game")
local TableUtil = require("../../src/shared/Util/TableUtil")
local TestKit = require("../lib/TestKit")

local EPS = 1e-9
local STARTER = "c1@3,5"
local MIRRORED = "m1@3,3;c1@3,5"
-- Three crystals one mirror lights: m1@3,3 turns the beam south over c1@3,4 to m1@3,5, which turns it east over
-- c1@4,5 and c1@5,5.
local CHAIN_BEFORE = "c1@3,4;m1@3,5;c1@4,5;c1@5,5"
local CHAIN_AFTER = "m1@3,3;c1@3,4;m1@3,5;c1@4,5;c1@5,5"

local function open(layout: string): Game.Session
	local data = TableUtil.deepCopy(Game.newData(1, 1800000000))
	data.layout = layout
	return Game.open(data)
end

local function snap(layout: string, mode: string?): FxModel.Snapshot
	return FxModel.snapshot(open(layout), mode or "home")
end

local function kinds(events: { FxModel.Event }): string
	local list: { string } = {}
	for _, event in events do
		table.insert(list, event.kind)
	end
	return table.concat(list, ",")
end

return function(t: TestKit.TestKit)
	t.describe("FxModel.diff", function()
		t.it("gives exactly one swap when there is no old snapshot or the seed, size or mode changed", function()
			local base = snap(MIRRORED)
			t.expect(FxModel.diff(nil, base)).toEqual({ { kind = "swap" } })
			local seed = TableUtil.deepCopy(base)
			seed.seed = 1001
			t.expect(FxModel.diff(base, seed)).toEqual({ { kind = "swap" } })
			local size = TableUtil.deepCopy(base)
			size.size = 6
			t.expect(FxModel.diff(base, size)).toEqual({ { kind = "swap" } })
			t.expect(FxModel.diff(base, snap(MIRRORED, "round"))).toEqual({ { kind = "swap" } })
			-- Even with pieces and light changing at the same time.
			t.expect(FxModel.diff(snap(STARTER), snap(MIRRORED, "round"))).toEqual({ { kind = "swap" } })
		end)

		t.it("gives nothing for the same drawing", function()
			t.expect(#FxModel.diff(snap(MIRRORED), snap(MIRRORED))).toBe(0)
		end)

		t.it("places m1@3,3 on the starter, then lights the crystal once the head has come 30 studs", function()
			local events = FxModel.diff(snap(STARTER), snap(MIRRORED))
			t.expect(kinds(events)).toBe("placed,lit")
			local placed, lit = events[1], events[2]
			t.expect(placed.key).toBe(BeamSim.key(3, 3))
			t.expect(placed.x).toBe(3)
			t.expect(placed.y).toBe(3)
			t.expect(placed.pieceKind).toBe("mirror")
			t.expect(lit.key).toBe(BeamSim.key(3, 5))
			t.expect(lit.pieceKind).toBe("crystal")
			t.expect(lit.tier).toBe(1)
			t.expect(lit.order).toBe(1)
			-- From the Sunseed at (0, 3) to the mirror (3 tiles), then down to the crystal (2 tiles): 30 studs.
			t.expect(lit.delay).toBeCloseTo(30 / 140, EPS)
		end)

		t.it(
			"lights a chain of three crystals in order, at delays that never fall and stay within MAX_REGROW",
			function()
				local events = FxModel.diff(snap(CHAIN_BEFORE), snap(CHAIN_AFTER))
				t.expect(kinds(events)).toBe("placed,lit,lit,lit")
				local wantKeys = { BeamSim.key(3, 4), BeamSim.key(4, 5), BeamSim.key(5, 5) }
				local wantStuds = { 24, 36, 42 }
				local last = -1
				for index = 1, 3 do
					local event = events[index + 1]
					t.expect(event.order).toBe(index)
					t.expect(event.key).toBe(wantKeys[index])
					t.expect(event.delay).toBeCloseTo(wantStuds[index] / 140, EPS)
					t.expect(event.delay :: number).toBeAtLeast(last)
					t.expect(event.delay :: number).toBeAtMost(FxModel.MAX_REGROW)
					last = event.delay :: number
				end
			end
		)

		t.it("removes the mirror: removed and unlit, and no lit", function()
			t.expect(kinds(FxModel.diff(snap(MIRRORED), snap(STARTER)))).toBe("removed,unlit")
		end)

		t.it("flips the mirror away: flipped and unlit", function()
			local events = FxModel.diff(snap(MIRRORED), snap("m0@3,3;c1@3,5"))
			t.expect(kinds(events)).toBe("flipped,unlit")
			t.expect(events[1].pieceKind).toBe("mirror")
		end)

		t.it("upgrades a lit crystal: upgraded and nothing else", function()
			local events = FxModel.diff(snap(MIRRORED), snap("m1@3,3;c2@3,5"))
			t.expect(kinds(events)).toBe("upgraded")
			t.expect(events[1].tier).toBe(2)
			t.expect(events[1].key).toBe(BeamSim.key(3, 5))
		end)

		t.it("lights a crystal placed on an unchanged beam at once", function()
			local events = FxModel.diff(snap(MIRRORED), snap("c1@2,3;m1@3,3;c1@3,5"))
			t.expect(kinds(events)).toBe("placed,lit")
			t.expect(events[1].pieceKind).toBe("crystal")
			t.expect(events[2].delay).toBe(0)
			t.expect(events[2].order).toBe(1)
		end)

		t.it("rolls back a refused place (A, A plus a mirror, A) as exactly removed and unlit", function()
			local a1, withMirror, a2 = snap(STARTER), snap(MIRRORED), snap(STARTER)
			t.expect(kinds(FxModel.diff(a1, withMirror))).toBe("placed,lit")
			local rollback = FxModel.diff(withMirror, a2)
			t.expect(#rollback).toBe(2)
			t.expect(rollback[1].kind).toBe("removed")
			t.expect(rollback[1].key).toBe(BeamSim.key(3, 3))
			t.expect(rollback[2].kind).toBe("unlit")
			t.expect(rollback[2].key).toBe(BeamSim.key(3, 5))
		end)
	end)

	t.describe("FxModel.snapshot", function()
		t.it("copies the session: changing it afterwards leaves the snapshot as it was", function()
			local session = open(MIRRORED)
			local taken = FxModel.snapshot(session, "home")
			local copy = TableUtil.deepCopy(taken)
			t.expect(taken.layout).toBe(MIRRORED)
			t.expect(taken.lit[BeamSim.key(3, 5)]).toBeTruthy()
			t.expect(taken.lit[BeamSim.key(3, 3)]).toBeNil()
			session.pieces[BeamSim.key(3, 5)].tier = 9
			session.pieces[BeamSim.key(3, 3)].o = 0
			session.pieces[BeamSim.key(1, 1)] = { kind = "mirror", o = 1 }
			session.result.segments[1].x2 = 99
			table.insert(session.result.segments, { x1 = 1, y1 = 1, x2 = 2, y2 = 1, power = 1 })
			session.result.pay[BeamSim.key(3, 5)] = 1234
			session.result.pay[BeamSim.key(1, 1)] = 5
			session.data.layout = "changed"
			session.data.yardSeed = 77
			t.expect(taken).toEqual(copy)
		end)
	end)

	t.describe("FxModel.regrow and litDelay", function()
		local function straight(fromX: number, length: number): BeamSim.Segment
			return { x1 = fromX, y1 = 1, x2 = fromX + length, y2 = 1, power = 1 }
		end

		t.it("starts every new segment where the head reaches it, at 140 studs per second", function()
			local old = snap(STARTER).segments
			local new = snap(MIRRORED).segments
			local first, starts, speed = FxModel.regrow(old, new)
			t.expect(first).toBe(1)
			t.expect(speed).toBe(140)
			t.expect(starts[1]).toBe(0)
			t.expect(starts[2]).toBeCloseTo(18 / 140, EPS)
		end)

		t.it("speeds the head up so that a long regrow takes at most MAX_REGROW", function()
			local segments = { straight(0, 10), straight(10, 10), straight(20, 10) }
			local first, starts, speed = FxModel.regrow({}, segments)
			-- 30 tiles of 6 studs: 180 studs in 1.2 s.
			t.expect(first).toBe(1)
			t.expect(speed).toBeCloseTo(150, EPS)
			t.expect(starts[3]).toBeCloseTo(120 / 150, EPS)
			t.expect(FxModel.litDelay(segments, first, starts, speed, 30, 1)).toBeCloseTo(1.2, EPS)
			t.expect(FxModel.litDelay(segments, first, starts, speed, 25, 1)).toBeCloseTo(150 / 150, EPS)
		end)

		t.it("gives no first segment and no starts when nothing changed", function()
			local same = snap(MIRRORED).segments
			local first, starts, speed = FxModel.regrow(same, TableUtil.deepCopy(same))
			t.expect(first).toBeNil()
			t.expect((next(starts))).toBeNil()
			t.expect(speed).toBe(FxModel.HEAD_SPEED)
		end)

		t.it("gives 0 to a tile an unchanged segment reaches", function()
			local segments = { straight(0, 4), { x1 = 4, y1 = 1, x2 = 4, y2 = 5, power = 1 } }
			local old = { straight(0, 4), { x1 = 4, y1 = 1, x2 = 4, y2 = 0.5, power = 1 } }
			local first, starts, speed = FxModel.regrow(old, segments)
			t.expect(first).toBe(2)
			t.expect(starts[2]).toBe(0)
			t.expect(FxModel.litDelay(segments, first, starts, speed, 2, 1)).toBe(0)
			t.expect(FxModel.litDelay(segments, first, starts, speed, 4, 3)).toBeCloseTo(12 / 140, EPS)
			t.expect(FxModel.litDelay(segments, nil, {}, 140, 4, 3)).toBe(0)
		end)
	end)
end
