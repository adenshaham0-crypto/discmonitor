--!strict
-- Onboarding: the one thing the first minutes point at, with no words (Yard Toy Contract chunk 5 and U6).
--
-- Pure. Onboarding.cue looks at the player's session and a little context and returns a Cue, or nil when there is
-- nothing to point at. OnboardingController (client) asks twice a second in home mode, and YardRenderer.setCue draws
-- the answer as `Client/Ghost`: a see-through ghost piece with a pulsing ring.
--
-- Polish pass 1 (D57, build/polish/spec.md 4.2) builds rule 1 of the contract only: while no crystal has ever been
-- lit (lifetime Glow is still 0 and no crystal is lit now), and the ghost tile (Balance.firstMinute.ghost) is inside
-- the yard, empty and free to build on, the cue is the ghost mirror on that tile. The other rules (star, crossing,
-- pattern, affordable button) wait for chunk 5. The Cue and Context shapes are the contract's.

local Balance = require("../Config/Balance")
local BeamSim = require("./BeamSim")
local Game = require("./Game")
local YardGen = require("./YardGen")

local Onboarding = {}

export type Cue = {
	id: string,
	where: "tile" | "tray" | "bar",
	x: number?,
	y: number?,
	kind: string?,
	o: number?,
	fromX: number?,
	fromY: number?,
	button: string?,
}

-- t: seconds since the player first saw the yard. idle: seconds since the player's last input.
export type Context = { t: number, idle: number, glow: number, lifetimeGlow: number, star: any? }

-- The id of the rule 1 cue: the ghost mirror that lights the starter crystal.
Onboarding.GHOST_MIRROR = "ghostMirror"

-- True when some crystal is lit now (a crystal's tile key is in result.pay; a lit geode does not count).
local function crystalLit(session: Game.Session): boolean
	for key in session.result.pay do
		local piece = session.pieces[key]
		if piece ~= nil and piece.kind == "crystal" then
			return true
		end
	end
	return false
end

-- The one cue to show now, or nil. Rule 1 only (see the header).
function Onboarding.cue(session: Game.Session, context: Context): Cue?
	local lifetime = context.lifetimeGlow
	if type(lifetime) ~= "number" or not (lifetime <= 0) then
		return nil
	end
	if crystalLit(session) then
		return nil
	end
	local ghost = Balance.firstMinute.ghost
	local x, y = ghost.x, ghost.y
	if not YardGen.isFree(session.terrain, session.data.yardSize, x, y) then
		return nil
	end
	if session.pieces[BeamSim.key(x, y)] ~= nil then
		return nil
	end
	return { id = Onboarding.GHOST_MIRROR, where = "tile", x = x, y = y, kind = "mirror", o = ghost.o }
end

return Onboarding
