--!strict
-- The HUD columns and their inner edges in NDC (build/polish/spec.md 4.2).
local HudLayout = require("../../src/shared/Config/HudLayout")
local TestKit = require("../lib/TestKit")

return function(t: TestKit.TestKit)
	t.describe("HudLayout", function()
		t.it("has the column widths, margin and pad of section 4.2", function()
			t.expect(HudLayout.LEFT_WIDTH).toBe(0.15)
			t.expect(HudLayout.RIGHT_WIDTH).toBe(0.14)
			t.expect(HudLayout.SAFE_MARGIN_PX).toBe(8)
			t.expect(HudLayout.CLEAR_PAD).toBe(0.02)
		end)

		t.it("gives the reference inner edges to 1e-4", function()
			local cases = {
				{ 667, -0.68321, 0.70273 },
				{ 852, -0.68685, 0.70648 },
				{ 1024, -0.68906, 0.70875 },
			}
			for _, case in cases do
				local left, right = HudLayout.innerEdges(case[1])
				t.expect(left).toBeCloseTo(case[2], 1e-4)
				t.expect(right).toBeCloseTo(case[3], 1e-4)
			end
		end)

		t.it("follows the formula across widths, left of centre on the left and right of it on the right", function()
			-- From 100 px up: the formula holds for every width, with no fallback for a small one.
			for width = 100, 2800, 37 do
				local left, right = HudLayout.innerEdges(width)
				t.expect(left).toBeCloseTo(-1 + 2 * (8 + 0.15 * (width - 16)) / width, 1e-12)
				t.expect(right).toBeCloseTo(1 - 2 * (8 + 0.14 * (width - 16)) / width, 1e-12)
				t.expect(left).toBeLessThan(0)
				t.expect(right).toBeGreaterThan(0)
			end
		end)
	end)
end
