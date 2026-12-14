--!strict
-- Smoke-test scene for tools/preview.luau: one of every primitive.
local Blueprint = require("../../src/shared/Logic/Blueprint")

return function(): Blueprint.Blueprint
	local bp = Blueprint.new()
	bp:block({ 40, 1, 40 }, { 0, -0.5, 0 }, { 60, 70, 90 })
	bp:block({ 6, 6, 6 }, { -10, 3, 0 }, { 230, 80, 80 })
	bp:ball(6, { 0, 3, 0 }, { 80, 200, 120 })
	bp:cylinder(5, 8, { 10, 4, 0 }, { 80, 140, 240 })
	bp:wedge({ 6, 4, 8 }, { 0, 2, 12 }, { 240, 200, 80 })
	bp:block({ 0.6, 0.6, 30 }, { 0, 8, 0 }, { 120, 255, 255 }, { material = "Neon", rot = { 0, 45, 0 } })
	bp:block({ 8, 8, 0.4 }, { -10, 4, -12 }, { 180, 220, 255 }, { material = "Glass", transparency = 0.6 })
	return bp
end
