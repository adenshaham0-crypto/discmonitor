--!strict
-- TextRoles: the five sizes text comes in (build/polish/spec.md 2.7 and 4.2).
--
-- Pure. Every label stays TextScaled inside its box; its UITextSizeConstraint takes the role's size as MaxTextSize
-- and minSize as MinTextSize. Boxes are sized so that the maximum binds, which makes all text of one role the same
-- size across the screen. A role's size is a share of the viewport's height, rounded and clamped, so a small phone
-- and a tablet both read well. Kit.label applies it; Theme.roleFont picks the font.

local TextRoles = {}

export type Role = "hero" | "title" | "label" | "caption" | "micro"
export type Spec = { share: number, min: number, max: number, font: "display" | "body" | "bodyBold" }

TextRoles.ROLES = {
	-- Countdown, Go, ResultPoints, the medal letter.
	hero = { share = 0.16, min = 44, max = 120, font = "display" },
	-- Glow, Timer, Points, MedalName.
	title = { share = 0.085, min = 24, max = 56, font = "display" },
	-- Button text, Bag.
	label = { share = 0.05, min = 14, max = 30, font = "bodyBold" },
	-- Rate, Price, Pace.
	caption = { share = 0.038, min = 12, max = 22, font = "body" },
	-- The Count badge, tick letters.
	micro = { share = 0.032, min = 11, max = 18, font = "body" },
} :: { [Role]: Spec }

-- The viewport height used when none is known (nil, or below MIN_HEIGHT: a camera not sized yet): the smallest
-- phone of Yard Toy Contract 4.5, in landscape.
TextRoles.FALLBACK_HEIGHT = 375
local MIN_HEIGHT = 200
-- No text is ever smaller than this, in pixels.
local FLOOR = 11

local function specOf(role: Role): Spec
	return TextRoles.ROLES[role] or TextRoles.ROLES.label
end

-- The role's maximum text size in pixels for a viewport `viewportHeightPx` high:
-- clamp(round(share * h), min, max).
function TextRoles.size(role: Role, viewportHeightPx: number?): number
	local given = viewportHeightPx
	local h: number = if given ~= nil and given >= MIN_HEIGHT then given else TextRoles.FALLBACK_HEIGHT
	local spec = specOf(role)
	return math.clamp(math.floor(spec.share * h + 0.5), spec.min, spec.max)
end

-- The smallest the role's text may shrink to: max(11, floor(0.6 * size)).
function TextRoles.minSize(role: Role, viewportHeightPx: number?): number
	return math.max(FLOOR, math.floor(0.6 * TextRoles.size(role, viewportHeightPx)))
end

return TextRoles
