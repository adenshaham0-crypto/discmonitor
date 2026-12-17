--!strict
-- Guards what golden.json records (build/polish/spec.md 1.1 and 7.1): polish pass 1 must not move the server Base or
-- the piece and beam part counts. Through Game.open on the starter data, as dryrun_chunk2's lunePieces does.
local Game = require("../../src/shared/Logic/Game")
local TableUtil = require("../../src/shared/Util/TableUtil")
local TestKit = require("../lib/TestKit")
local YardBlueprint = require("../../src/shared/World/YardBlueprint")

-- The starter data, as YardService opens it, with `layout` in place of its own.
local function open(layout: string): Game.Session
	local data = TableUtil.deepCopy(Game.newData(1, 1800000000))
	data.layout = layout
	return Game.open(data)
end

local function counts(layout: string): (number, number, number)
	local session = open(layout)
	local size = session.data.yardSize
	return #YardBlueprint.base(size, session.terrain).parts,
		#YardBlueprint.pieces(size, session.terrain, session.pieces, session.result).parts,
		#YardBlueprint.beam(session.result).parts
end

return function(t: TestKit.TestKit)
	t.describe("GoldenGuard", function()
		t.it("keeps the starter's Base at 39 parts", function()
			local base = counts("c1@3,5")
			t.expect(base).toBe(39)
		end)

		t.it("draws c1@3,5 with 5 piece parts and 2 beam parts (golden boot.pieces and boot.beam)", function()
			local session = open("c1@3,5")
			t.expect(session.data.layout).toBe("c1@3,5")
			local _, pieces, beam = counts("c1@3,5")
			t.expect(pieces).toBe(5)
			t.expect(beam).toBe(2)
		end)

		t.it("draws m1@3,3;c1@3,5 with 7 piece parts and 3 beam parts", function()
			local base, pieces, beam = counts("m1@3,3;c1@3,5")
			t.expect(base).toBe(39)
			t.expect(pieces).toBe(7)
			t.expect(beam).toBe(3)
		end)
	end)
end
