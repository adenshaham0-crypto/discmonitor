--!strict
-- Onboarding.cue (build/polish/spec.md 4.2 and 7.1, P4, and the lead's recovery cues after the review): the ghost mirror
-- on the starter yard; nil once a crystal has been lit; and, while no crystal has ever been lit, a cue that always
-- leads to a lit crystal: a ghost mirror only where a tap lights one, else a flip, else a hold and Pick up. The Cue is
-- the contract's shape.
local Balance = require("../../src/shared/Config/Balance")
local BeamSim = require("../../src/shared/Logic/BeamSim")
local Game = require("../../src/shared/Logic/Game")
local Layout = require("../../src/shared/Logic/Layout")
local Onboarding = require("../../src/shared/Logic/Onboarding")
local YardGen = require("../../src/shared/Logic/YardGen")
local TableUtil = require("../../src/shared/Util/TableUtil")
local TestKit = require("../lib/TestKit")

-- The starter data, as YardService opens it, with `layout` (and `bag`, `glow`) in place of its own.
local function open(layout: string?, bag: { [string]: number }?, glow: number?): Game.Session
	local data = TableUtil.deepCopy(Game.newData(1, 1800000000))
	if layout ~= nil then
		data.layout = layout
	end
	if bag ~= nil then
		data.bag = bag
	end
	if glow ~= nil then
		data.glow = glow
	end
	return Game.open(data)
end

local function context(lifetimeGlow: number?): Onboarding.Context
	return { t = 0, idle = 0, glow = 0, lifetimeGlow = lifetimeGlow or 0 }
end

-- True when a crystal is lit (its tile key is in result.pay).
local function crystalLit(session: Game.Session): boolean
	for key in session.result.pay do
		local piece = session.pieces[key]
		if piece ~= nil and piece.kind == "crystal" then
			return true
		end
	end
	return false
end

-- A tap with the mirror tool on the empty tile (x, y), as BuildController.tapTile sends it in home mode: the orientation
-- Game.bestOrientation gives, from the bag if it holds a mirror, otherwise bought. Changes `session`.
local function tap(session: Game.Session, x: number, y: number): Game.Outcome
	local o = Game.bestOrientation(session, "mirror", x, y)
	local code: string? = nil
	for bagCode, count in session.data.bag do
		local piece = Layout.fromBagCode(bagCode)
		if piece ~= nil and piece.kind == "mirror" and count > 0 and (code == nil or bagCode < code) then
			code = bagCode
		end
	end
	local action = if code ~= nil
		then { type = "place", code = code, x = x, y = y, o = o }
		else { type = "place", kind = "mirror", x = x, y = y, o = o }
	return Game.dispatch(session, action, session.data.settledAt)
end

-- Follows the cue on `session` (changing it) until a crystal is lit, at most `limit` times. Returns the number of cues
-- followed, or nil and the reason when a cue was missing or broke a promise: a ghost whose tap lights nothing, a ghost
-- whose `o` is not the tap's, or a flip or hold on anything but a placed mirror.
local function follow(session: Game.Session, limit: number): (number?, string?)
	local followed = 0
	while not crystalLit(session) do
		if followed >= limit then
			return nil, `no crystal lit after {limit} cues (layout {session.data.layout})`
		end
		local cue = Onboarding.cue(session, context())
		if cue == nil then
			return nil, `no cue at layout {session.data.layout}`
		end
		local x, y = cue.x, cue.y
		if cue.where ~= "tile" or x == nil or y == nil then
			return nil, `a cue off the yard at layout {session.data.layout}`
		end
		followed += 1
		if cue.id == Onboarding.GHOST_MIRROR then
			local want = Game.bestOrientation(session, "mirror", x, y)
			if not tap(session, x, y).ok then
				return nil, `the tap on the ghost ({x},{y}) was refused at layout {session.data.layout}`
			end
			if not crystalLit(session) then
				return nil, `the ghost on ({x},{y}) lit nothing (layout now {session.data.layout})`
			end
			if cue.o ~= want or cue.kind ~= "mirror" then
				return nil, `the ghost on ({x},{y}) has o {tostring(cue.o)}, a tap uses {want}`
			end
		else
			local piece = session.pieces[BeamSim.key(x, y)]
			if piece == nil or piece.kind ~= "mirror" then
				return nil, `{cue.id} on ({x},{y}), which holds no mirror`
			end
			local kind = if cue.id == Onboarding.FLIP_PIECE
				then "flip"
				elseif cue.id == Onboarding.HOLD_PIECE then "pickup"
				else nil
			if kind == nil then
				return nil, `unknown cue {cue.id}`
			end
			if not Game.dispatch(session, { type = kind, x = x, y = y }, session.data.settledAt).ok then
				return nil, `{kind} on ({x},{y}) was refused`
			end
		end
	end
	return followed, nil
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

local STARTER_GHOST = { id = "ghostMirror", where = "tile", x = 3, y = 3, kind = "mirror", o = 1 }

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
			t.expect(cue).toEqual(STARTER_GHOST)
			t.expect(Onboarding.GHOST_MIRROR).toBe("ghostMirror")
			t.expect(Onboarding.FLIP_PIECE).toBe("flipPiece")
			t.expect(Onboarding.HOLD_PIECE).toBe("holdPiece")
		end)

		t.it("gives nil once any Glow has been earned", function()
			local session = open()
			t.expect(Onboarding.cue(session, context(0.5))).toBeNil()
			t.expect(Onboarding.cue(session, context(40))).toBeNil()
			t.expect(Onboarding.cue(open("m0@3,4;c1@3,5"), context(1))).toBeNil()
		end)

		t.it("gives nil while a crystal is lit, with (3,3) still empty", function()
			local session = open("m1@2,3;c1@2,5")
			t.expect(session.result.pay[BeamSim.key(2, 5)] ~= nil).toBe(true)
			t.expect(session.pieces[BeamSim.key(3, 3)]).toBeNil()
			t.expect(Onboarding.cue(session, context())).toBeNil()
			t.expect(Onboarding.cue(open("m1@3,3;c1@3,5"), context())).toBeNil()
		end)

		t.it("gives flipPiece, ring only, on a mirror on (3,3) turned the wrong way", function()
			local dark = open("m0@3,3;c1@3,5")
			t.expect(dark.result.pay[BeamSim.key(3, 5)]).toBeNil()
			t.expect(Onboarding.cue(dark, context())).toEqual({ id = "flipPiece", where = "tile", x = 3, y = 3 })
		end)

		-- The review's dead ends: a first tap on (1,3), (2,3) or (3,4) takes o = 0 (a tie: neither way lights anything),
		-- and then a mirror on (3,3) lights nothing. The cue is the hold on that mirror; after Pick up the ghost is back
		-- on (3,3), and its tap lights the crystal.
		for _, case in
			{
				{ layout = "m0@1,3;c1@3,5", x = 1, y = 3 },
				{ layout = "m0@2,3;c1@3,5", x = 2, y = 3 },
				{ layout = "m0@3,4;c1@3,5", x = 3, y = 4 },
			}
		do
			t.it(
				`{case.layout}: holdPiece on ({case.x},{case.y}), then the ghost on (3,3) lights the crystal`,
				function()
					local session = open()
					t.expect(Game.bestOrientation(session, "mirror", case.x, case.y)).toBe(0)
					t.expect(tap(session, case.x, case.y).ok).toBe(true)
					t.expect(session.data.layout).toBe(case.layout)
					t.expect(crystalLit(session)).toBe(false)
					-- The old dead end: a tap on (3,3) would light nothing.
					local probe = open(case.layout, TableUtil.deepCopy(session.data.bag))
					t.expect(tap(probe, 3, 3).ok).toBe(true)
					t.expect(crystalLit(probe)).toBe(false)
					local cue = Onboarding.cue(session, context())
					t.expect(cue).toEqual({ id = "holdPiece", where = "tile", x = case.x, y = case.y })
					t.expect(Game.pickUp(session, case.x, case.y).ok).toBe(true)
					t.expect(Onboarding.cue(session, context())).toEqual(STARTER_GHOST)
					t.expect(tap(session, 3, 3).ok).toBe(true)
					t.expect(crystalLit(session)).toBe(true)
					t.expect(Onboarding.cue(session, context())).toBeNil()
				end
			)
		end

		t.it("moves the ghost to the nearest tile whose tap lights a crystal when (3,3) cannot", function()
			-- A first mirror on (1,3) or (2,3) turned "\" sends the beam down that column: one more mirror at its foot
			-- turns it east onto the crystal.
			t.expect(Onboarding.cue(open("m1@1,3;c1@3,5"), context())).toEqual({
				id = "ghostMirror",
				where = "tile",
				x = 1,
				y = 5,
				kind = "mirror",
				o = 1,
			})
			t.expect(Onboarding.cue(open("m1@2,3;c1@3,5"), context())).toEqual({
				id = "ghostMirror",
				where = "tile",
				x = 2,
				y = 5,
				kind = "mirror",
				o = 1,
			})
		end)

		t.it("shows a ghost only when the player has a mirror to place, as a tap would get one", function()
			-- Three mirrors placed off the beam's way, none in the bag and no Glow to buy one: no ghost. The hold on
			-- the placed mirror nearest (3,3) (that is (2,1), 3 tiles away) gives one back.
			local placed = "m0@1,1;m0@2,1;m0@5,5;c1@3,5"
			t.expect(Onboarding.cue(open(placed, {}), context())).toEqual({
				id = "holdPiece",
				where = "tile",
				x = 2,
				y = 1,
			})
			-- With the Glow for a fourth mirror, a tap would buy and place it: the ghost is back.
			local price = Game.price(open(placed, {}), "mirror") :: number
			t.expect(Onboarding.cue(open(placed, {}, price), context())).toEqual(STARTER_GHOST)
		end)

		t.it("gives holdPiece when a pick-up alone lights the crystal", function()
			-- The right mirror on (3,3), and a mirror on (3,4) in the way down to the crystal.
			t.expect(Onboarding.cue(open("m1@3,3;m0@3,4;c1@3,5", { m = 1 }), context())).toEqual({
				id = "holdPiece",
				where = "tile",
				x = 3,
				y = 4,
			})
		end)

		t.it("holds the mirrors in the way one at a time when no single pick-up does it", function()
			-- A first tap on (1,3), then one on (2,3): both take o = 0 and both stand in the beam's way to (3,3). No one
			-- pick-up lights anything; the cue holds the mirror nearest (3,3) first, then the other, then the ghost.
			local session = open()
			t.expect(tap(session, 1, 3).ok).toBe(true)
			t.expect(tap(session, 2, 3).ok).toBe(true)
			t.expect(session.data.layout).toBe("m0@1,3;m0@2,3;c1@3,5")
			t.expect(Onboarding.cue(session, context())).toEqual({ id = "holdPiece", where = "tile", x = 2, y = 3 })
			local followed, why = follow(session, 4)
			t.expect(why).toBeNil()
			t.expect(followed).toBe(3)
			-- All three free mirrors in the way: three holds, then the ghost (4 cues, the most there can be).
			local three = open("m0@1,3;m0@2,3;m0@3,4;c1@3,5", {})
			t.expect(Onboarding.cue(three, context())).toEqual({ id = "holdPiece", where = "tile", x = 2, y = 3 })
			local threeFollowed, threeWhy = follow(three, 4)
			t.expect(threeWhy).toBeNil()
			t.expect(threeFollowed).toBe(4)
		end)

		t.it("leads every yard of one or two mirrors with no crystal lit to a lit crystal within 4 cues", function()
			-- Every way the three free mirrors can stand, one or two of them, either way round, on the starter's free,
			-- empty tiles, the rest in the bag: if no crystal is lit, following the cues lights one, and no ghost shown
			-- lights nothing. (Checked once, off the suite, for up to three mirrors: all 14346 unlit yards, at most 4
			-- cues.)
			local starter = open()
			local size = starter.data.yardSize
			local tiles: { number } = {}
			for y = 1, size do
				for x = 1, size do
					if starter.pieces[BeamSim.key(x, y)] == nil and YardGen.isFree(starter.terrain, size, x, y) then
						table.insert(tiles, BeamSim.key(x, y))
					end
				end
			end
			local unlit = 0
			local failures: { string } = {}
			local function check(mirrors: { { number } })
				local pieces = table.clone(starter.pieces)
				for _, mirror in mirrors do
					pieces[mirror[1]] = { kind = "mirror", o = mirror[2] }
				end
				local session = open(Layout.encode(pieces), { m = Balance.mirror.free - #mirrors })
				if crystalLit(session) then
					return
				end
				unlit += 1
				local followed, why = follow(session, 4)
				if followed == nil then
					table.insert(failures, tostring(why))
				end
			end
			for i, first in tiles do
				for firstO = 0, 1 do
					check({ { first, firstO } })
					for j = i + 1, #tiles do
						for secondO = 0, 1 do
							check({ { first, firstO }, { tiles[j], secondO } })
						end
					end
				end
			end
			t.expect(unlit > 1000).toBe(true)
			t.expect(failures[1]).toBeNil()
			t.expect(#failures).toBe(0)
		end)

		t.it("gives nil when the ghost tile is a rock and no single action lights the crystal", function()
			local session = open()
			local terrain = table.clone(session.terrain)
			terrain.rocks = table.clone(terrain.rocks)
			terrain.rocks[BeamSim.key(3, 3)] = true
			local rocky = table.clone(session)
			rocky.terrain = terrain
			t.expect(Onboarding.cue(rocky, context())).toBeNil()
			-- The starter's own terrain is untouched.
			t.expect(Onboarding.cue(open(), context())).toEqual(STARTER_GHOST)
		end)

		t.it("gives nil at once when the crystal is off the yard, and the ghost again when it is back", function()
			-- The starter crystal picked up (a hold, then Pick up): no mirror action can light a crystal, so no cue.
			local session = open()
			t.expect(Game.pickUp(session, 3, 5).ok).toBe(true)
			t.expect(session.data.bag.c1).toBe(1)
			t.expect(Onboarding.cue(session, context())).toBeNil()
			-- The review's costliest such states (three mirrors placed, the crystal in the bag).
			t.expect(Onboarding.cue(open("m0@1,1;m1@2,5;m1@5,5", { c1 = 1 }), context())).toBeNil()
			t.expect(Onboarding.cue(open("m0@1,1;m0@2,1;m0@5,5", { c1 = 1 }), context())).toBeNil()
			-- The crystal back on its tile: the ghost is back on (3,3).
			t.expect(Game.place(session, "c1", 3, 5, 0).ok).toBe(true)
			t.expect(session.data.layout).toBe("c1@3,5")
			t.expect(Onboarding.cue(session, context())).toEqual(STARTER_GHOST)
		end)

		t.it(
			"leads every first mirror to a lit crystal within 4 cues, and never shows a ghost that lights nothing",
			function()
				-- Every legal first action: a mirror either way round on every free, empty tile of the starter yard (a tap,
				-- then a flip for the other way). Then the cue is followed as the player would: a ghost is tapped, flipPiece
				-- is a tap on the mirror, holdPiece is a hold and Pick up.
				local starter = open()
				local size = starter.data.yardSize
				local cases = 0
				for y = 1, size do
					for x = 1, size do
						if starter.pieces[BeamSim.key(x, y)] == nil and YardGen.isFree(starter.terrain, size, x, y) then
							for o = 0, 1 do
								local session = open()
								local placed =
									Game.dispatch(session, { type = "place", code = "m", x = x, y = y, o = o }, 0)
								t.expect(placed.ok).toBe(true)
								cases += 1
								local followed, why = follow(session, 4)
								if followed == nil then
									t.expect(`m{o}@{x},{y}: {tostring(why)}`).toBe(`m{o}@{x},{y}: lit within 4 cues`)
								end
							end
						end
					end
				end
				-- 23 free, empty tiles on the starter (25, less the crystal and the geode), each either way round.
				t.expect(cases).toBe(46)
			end
		)

		t.it("matches the contract's Cue shape and leaves the session alone", function()
			for _, session in { open(), open("m0@3,4;c1@3,5"), open("m0@3,3;c1@3,5"), open("m1@1,3;c1@3,5") } do
				local before = TableUtil.deepCopy(session.data)
				local piecesBefore = TableUtil.deepCopy(session.pieces)
				local resultBefore = session.result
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
				t.expect(session.pieces).toEqual(piecesBefore)
				t.expect(rawequal(session.result, resultBefore)).toBe(true)
				-- Pure: the same question gives the same answer.
				t.expect(Onboarding.cue(session, context())).toEqual(cue)
			end
		end)
	end)
end
