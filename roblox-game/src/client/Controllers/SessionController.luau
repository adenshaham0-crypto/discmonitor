--!strict
-- SessionController: the client's read-only mirror of the server's Game.Session for the local player.
--
-- Responsible for rebuilding a session with Game.open from a copy of the `data` state key every time it
-- arrives, so that prices, caps, the beam and the Sunrise offers on screen are computed by the same code the
-- server enforces. Also the one place that sends an action (the Act remote) and turns a refusal into a plain
-- message, and the one place that extrapolates Glow between the server's samples:
--   glow.value + glow.rate * (Workspace:GetServerTimeNow() - glow.at)
--
-- Nothing here changes the game: the server is the only writer, and the mirror is rebuilt from what it sends.
--
-- SKELETON: signatures are the contract (First Playable Contract, "Client glue"); bodies are not written yet.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Game = require(ReplicatedStorage.Shared.Logic.Game)
local Signal = require(ReplicatedStorage.Shared.Util.Signal)

local SessionController = {}

-- fire(session) after every rebuild.
SessionController.changed = Signal.new() :: Signal.Signal<Game.Session>

function SessionController.init()
	error("not implemented: SessionController.init")
end

-- Observes the `data`, `glow`, `plot` and `owns` state keys.
function SessionController.start()
	error("not implemented: SessionController.start")
end

-- nil until the first `data` has arrived. Read-only: treat the session and everything in it as immutable.
function SessionController.session(): Game.Session?
	error("not implemented: SessionController.session")
end

-- Glow right now (extrapolated from the last sample) and income per second with every live multiplier.
function SessionController.glow(): (number, number)
	error("not implemented: SessionController.glow")
end

-- The local player's plot model in Workspace.Glowyard.Plots, nil until the `plot` key has arrived.
function SessionController.plot(): Model?
	error("not implemented: SessionController.plot")
end

-- Yields. Invokes Act with one of the action tables documented above Game.dispatch. A refusal comes back as
-- { ok = false, reason = <Game.Reason> } and is also shown to the player as a Toast in plain words.
function SessionController.act(action: { [string]: any }): Game.Outcome
	error("not implemented: SessionController.act")
end

-- From the `owns` state key. Never a reason to grant anything: the server checks ownership itself.
function SessionController.owns(passKey: string): boolean
	error("not implemented: SessionController.owns")
end

return SessionController
