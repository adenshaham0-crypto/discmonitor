--!strict
-- FxController: the moments the server announces through the Fx remote, drawn on this client.
--
-- Responsible for bursts, number pops and the Aurora sky. Purely cosmetic: nothing here changes state, and
-- every effect is built from parts, UI objects and the sounds that ship with the Roblox client.
--
-- Fx(kind: string, payload: table?) kinds:
--   "starCaught" { plot: number, x: number, y: number, charged: boolean, gain: number }   sent to everyone
--   "auroraStart" { ends: number }                                                       server time
--   "sunrise" { plot: number }
--   "species" { id: number }                                                             owner only
-- "auroraStart" is an event, so a client that joins during an Aurora has only the Beacon's AuroraEnds
-- attribute to go by.
--
-- SKELETON: the contract names this module without signatures; init / start follow the controller convention.

local FxController = {}

function FxController.init()
	error("not implemented: FxController.init")
end

-- Connects the Fx remote.
function FxController.start()
	error("not implemented: FxController.start")
end

return FxController
