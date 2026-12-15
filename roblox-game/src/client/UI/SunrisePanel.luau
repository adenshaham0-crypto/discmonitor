--!strict
-- SunrisePanel: the modal in which the player takes a Sunrise and chooses one of the offered yards.
--
-- Responsible for showing what a Sunrise gives and costs right now, and for sending the choice. Everything
-- on it is read from the mirror session with the functions the server enforces: Game.sunriseRays for the Rays
-- the run has earned, Game.yardOffers for the yards on offer (Balance.sunrise.yardChoices of them),
-- Goals.sunriseProgress before the threshold is reached. The choice goes through SessionController.act as the
-- sunrise action documented above Game.dispatch; the server answers "not_ready" if the run is short.
--
-- SKELETON: the contract names this module without signatures; init / open / close / isOpen are the obvious
-- shape for a panel built on Kit.modal.

local SunrisePanel = {}

-- Builds the panel, closed. Called once, after every controller's init().
function SunrisePanel.init()
	error("not implemented: SunrisePanel.init")
end

function SunrisePanel.open()
	error("not implemented: SunrisePanel.open")
end

function SunrisePanel.close()
	error("not implemented: SunrisePanel.close")
end

function SunrisePanel.isOpen(): boolean
	error("not implemented: SunrisePanel.isOpen")
end

return SunrisePanel
