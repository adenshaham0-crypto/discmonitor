--!strict
-- Hud: everything that is on screen all the time.
--
-- Responsible for the Glow counter and rate, the goal chip, the Beacon meter, the piece tray, the
-- selected-piece bar, and the Expand, Sunrise, Yard View and Shop buttons. It shows and it asks; it decides
-- nothing:
--   * numbers come from SessionController.glow() and the mirror session (Game.price, Game.owned, Costs,
--     Goals), the Beacon meter from the attributes of Workspace.Glowyard.Beacon;
--   * the tray calls BuildController.setTool, the selected-piece bar and the Expand button call
--     SessionController.act, and the Shop and Sunrise buttons open their panels.
-- The tray shows, for each kind, the price of the next one and owned / cap, greyed out when locked or at the
-- cap. Every button has a stable Name and does its work in its Activated handler.
--
-- SKELETON: the contract names this module without signatures; a UI module is built by init(), like Toast.

local Hud = {}

-- Builds the HUD and subscribes it to the controllers. Called once, after every controller's init().
function Hud.init()
	error("not implemented: Hud.init")
end

return Hud
