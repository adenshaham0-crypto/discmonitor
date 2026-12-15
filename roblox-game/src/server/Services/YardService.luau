--!strict
-- YardService: the authoritative Game.Session of every player, the plot each one stands on, the Act remote
-- and the one-second tick.
--
-- Responsible for the join and leave sequences, for being the only writer of sessions, and for publishing
-- every change: the player's private state (`ready`, `plot`, `data`, `glow`, `live`, `away` through
-- StateService) and the public plot attributes. It never computes a price, a reward or a rate; every rule is
-- a call into Shared.Logic.Game.
--
-- Join, each step guarded against the player leaving: DataService.loadAsync ->
-- MonetizationService.loadPlayerAsync -> create profile.game if false -> Game.open -> Game.collectAway
-- (publish `away` if 60 s or more) -> claim a free plot -> WorldService.rebuildBase -> write attributes ->
-- set player.RespawnLocation and move the character to the porch -> publish -> onOpened.
-- Leave: onClosing -> settle -> free the plot (attributes reset, Base emptied) -> DataService.releaseAsync.
--
-- Every action and every grant goes Game.settle(session, now, live) first, then the change, then publish.
-- `now` is os.time(). The profile saved by DataService holds the same Game.Data table the session mutates,
-- so nothing is copied back.
--
-- SKELETON: signatures are the contract (First Playable Contract, "Server glue"); bodies are not written yet.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Accrual = require(ReplicatedStorage.Shared.Logic.Accrual)
local Game = require(ReplicatedStorage.Shared.Logic.Game)
local Signal = require(ReplicatedStorage.Shared.Util.Signal)

local YardService = {}

-- fire(player, session) at the end of the join sequence.
YardService.onOpened = Signal.new() :: Signal.Signal<Player, Game.Session>
-- fire(player, session) at the start of the leave sequence, while the session can still be changed.
YardService.onClosing = Signal.new() :: Signal.Signal<Player, Game.Session>

function YardService.init()
	error("not implemented: YardService.init")
end

-- Hooks PlayerAdded / PlayerRemoving (and players already present), serves Act, starts the tick.
function YardService.start()
	error("not implemented: YardService.start")
end

-- nil until the join sequence has opened the session, and after the player has left.
function YardService.session(player: Player): Game.Session?
	error("not implemented: YardService.session")
end

function YardService.plotOf(player: Player): Model?
	error("not implemented: YardService.plotOf")
end

-- The live multipliers that apply to this player right now: Entitlements plus the current Aurora.
function YardService.live(player: Player): Accrual.Live
	error("not implemented: YardService.live")
end

-- Settle, run `fn`, publish. How every other service changes a session.
function YardService.mutate(player: Player, fn: (session: Game.Session, now: number) -> ())
	error("not implemented: YardService.mutate")
end

-- Pushes `data` and `glow` to the player and the public attributes to their plot.
function YardService.publish(player: Player)
	error("not implemented: YardService.publish")
end

-- Called by EventsService. Settles everyone first, so the boost applies only from now on.
function YardService.setAurora(active: boolean)
	error("not implemented: YardService.setAurora")
end

return YardService
