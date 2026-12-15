--!strict
-- Stars: when and where a star falls on a yard, whether catching it there counts as charged, and what a
-- catch is worth to the Beacon.
--
-- Responsible only for the schedule and the Beacon arithmetic. The Glow a catch pays is Accrual.starReward,
-- applied by Game.catchStar; EventsService owns the timers and the replication. Deterministic: every random
-- choice comes from the Rng passed in, so a spec can replay a whole evening of stars.
--
-- SKELETON: signatures are the contract (First Playable Contract, "Pure"); bodies are not written yet.

local Rng = require("../Util/Rng")
local Game = require("./Game")

local Stars = {}

-- Seconds until the next star on a plot, from Balance.star. `first` is the first star of a visit, which
-- comes early so a new player meets one quickly.
function Stars.nextDelay(rng: Rng.Rng, first: boolean): number
	error("not implemented: Stars.nextDelay")
end

-- A tile for the star: empty, not a rock, inside the current yard. nil, nil when the yard is full.
function Stars.pickTile(session: Game.Session, rng: Rng.Rng): (number?, number?)
	error("not implemented: Stars.pickTile")
end

-- True when the beam passes through that tile in the session's current trace.
function Stars.isCharged(session: Game.Session, x: number, y: number): boolean
	error("not implemented: Stars.isCharged")
end

-- Charges that start an Aurora with `players` present: Balance.beacon.chargesPerPlayer each, and never less
-- than one player's worth.
function Stars.beaconNeeded(players: number): number
	error("not implemented: Stars.beaconNeeded")
end

-- Charges one catch adds to the Beacon: 1, or Balance.beacon.chargedCatch when the star was charged.
function Stars.beaconCharge(charged: boolean): number
	error("not implemented: Stars.beaconCharge")
end

return Stars
