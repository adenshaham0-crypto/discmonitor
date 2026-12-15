--!strict
-- Entitlements: what a player's passes and perks do, as plain values the rules understand.
--
-- Responsible for turning live ownership (the `owns` dictionary keyed by Catalog pass key, the Roblox
-- subscription flag, the server's Aurora) into the Accrual.Live table used for income, and into the Lantern
-- length. Nothing here is ever saved: passes can be on trial, refunded or bought outside the game, so the
-- result is recomputed from MonetizationService.ownsPass every time it is needed.
--
-- The server and the client both call this (the client from its replicated `owns` key), so the income a
-- player sees and the income the server pays come from the same lines.

local Accrual = require("./Accrual")

local Entitlements = {}

-- [passKey] = true for every pass the player owns right now.
export type Owns = { [string]: boolean }

-- The Catalog passes that change a rule. The other passes are cosmetic or client features and grant nothing
-- here. tests/specs/Entitlements.spec.luau checks that these keys exist in Shared.Config.Catalog.
Entitlements.DOUBLE_GLOW = "double_glow"
Entitlements.LONG_LANTERN = "long_lantern"

-- Only an explicit `true` counts. The dictionary reaches the client through a remote and may not have arrived
-- yet, so anything else (a missing table included) means "not owned".
local function has(owns: Owns, key: string): boolean
	return type(owns) == "table" and owns[key] == true
end

-- Always the same three fields, each a plain boolean, so two results can be compared to see whether a
-- player's multipliers changed. Spark Posts and the friend bonus are not part of the first playable.
function Entitlements.live(owns: Owns, hasPlus: boolean, aurora: boolean): Accrual.Live
	return {
		doubleGlow = has(owns, Entitlements.DOUBLE_GLOW),
		plus = hasPlus == true,
		aurora = aurora == true,
	}
end

-- True when the Lantern stores Balance.lantern.passHours instead of Balance.lantern.hours.
function Entitlements.longLantern(owns: Owns): boolean
	return has(owns, Entitlements.LONG_LANTERN)
end

return Entitlements
