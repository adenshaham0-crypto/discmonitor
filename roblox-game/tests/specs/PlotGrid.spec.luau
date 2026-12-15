--!strict
local PlotGrid = require("../../src/shared/World/PlotGrid")
local TestKit = require("../lib/TestKit")

return function(t: TestKit.TestKit)
	t.describe("PlotGrid", function()
		t.it("puts Plot1 at the world origin and the rest 120 studs apart along X", function()
			t.expect({ PlotGrid.origin(1) }).toEqual({ 0, 0, 0 })
			t.expect({ PlotGrid.origin(2) }).toEqual({ 120, 0, 0 })
			t.expect({ PlotGrid.origin(8) }).toEqual({ 840, 0, 0 })
		end)

		t.it("names plots Plot1 to Plot8", function()
			t.expect(PlotGrid.plotName(1)).toBe("Plot1")
			t.expect(PlotGrid.plotName(PlotGrid.MAX_PLOTS)).toBe("Plot8")
		end)

		t.it("accepts only whole plot numbers from 1 to 8", function()
			for index = 1, PlotGrid.MAX_PLOTS do
				t.expect(PlotGrid.isIndex(index)).toBe(true)
			end
			for _, junk in { 0, 9, 1.5, -1, 0 / 0, math.huge, "1", {} } :: { any } do
				t.expect(PlotGrid.isIndex(junk)).toBe(false)
			end
			t.expect(PlotGrid.isIndex(nil)).toBe(false)
		end)
	end)
end
