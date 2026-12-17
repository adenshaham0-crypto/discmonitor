--!strict
-- HudLayout: the HUD's two columns (Yard Toy Contract U4), shared by the HUD and the camera framing
-- (build/polish/spec.md 3.3, 3.4 and 4.2).
--
-- Pure. Hud and ResultsPanel size their columns with LEFT_WIDTH and RIGHT_WIDTH (shares of the safe area's width);
-- BuildController frames the yard between the columns' inner edges, as YardView.poseClear(size, aspect,
-- HudLayout.innerEdges(viewport width)) in normalised device coordinates (-1 is the screen's left edge, 1 its right).

local HudLayout = {}

-- The left column (Glow, rate, the selected-piece bar, the round's timer and score) and the right one (the tray,
-- Play, Home), as shares of the safe area's width.
HudLayout.LEFT_WIDTH = 0.15
HudLayout.RIGHT_WIDTH = 0.14
-- Theme.safeMargin, in pixels: the gap between the screen's safe area and the HUD on every side.
HudLayout.SAFE_MARGIN_PX = 8
-- NDC kept free between the outer tile columns and a HUD column's inner edge.
HudLayout.CLEAR_PAD = 0.02

-- The inner edges of the two columns in NDC, for a viewport `viewportWidthPx` pixels wide:
--   left = -1 + 2 * (8 + 0.15 * (W - 16)) / W ;  right = 1 - 2 * (8 + 0.14 * (W - 16)) / W
-- 667 -> (-0.68321, 0.70273) ; 852 -> (-0.68685, 0.70648) ; 1024 -> (-0.68906, 0.70875).
-- Side insets (the notch) are ignored on purpose: on phones the yard's pose clears the columns with room to spare
-- (568 x 320 at size 5 is the one case short, by 0.28 px, and YardView.poseClear pans that much), and on tablets
-- they are 0.
-- The formula is used as is for every W, with no fallback for a small one: a caller whose camera is not sized yet
-- must pass a real width or wait for one.
function HudLayout.innerEdges(viewportWidthPx: number): (number, number)
	local w = viewportWidthPx
	local margin = HudLayout.SAFE_MARGIN_PX
	local inner = w - 2 * margin
	local left = -1 + 2 * (margin + HudLayout.LEFT_WIDTH * inner) / w
	local right = 1 - 2 * (margin + HudLayout.RIGHT_WIDTH * inner) / w
	return left, right
end

return HudLayout
