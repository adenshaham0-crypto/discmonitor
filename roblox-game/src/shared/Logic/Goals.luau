--!strict
-- Goals: the goal chip on the HUD. Looks at a session and names the first milestone the player has not
-- reached yet, with a progress figure, and reports how far the run is toward a Sunrise.
--
-- Responsible for the list of milestones and their wording. Reads the session only; it never changes one.
--
-- SKELETON: signatures are the contract (First Playable Contract, "Pure"); bodies are not written yet.

local Game = require("./Game")

local Goals = {}

-- `id` is stable (analytics and tests key on it); `text` is what the chip shows; `progress` counts toward
-- `target` in the goal's own unit.
export type Goal = { id: string, text: string, progress: number, target: number }

-- The first unmet milestone. The chip is always on screen, so this never returns nil.
function Goals.current(session: Game.Session): Goal
	error("not implemented: Goals.current")
end

-- 0..1 toward Balance.sunrise.threshold for this run.
function Goals.sunriseProgress(session: Game.Session): number
	error("not implemented: Goals.sunriseProgress")
end

return Goals
