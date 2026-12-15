--!strict
-- AwayPanel: "while you were away". Shows what the Lantern collected when the player comes back.
--
-- Responsible for one thing: when the `away` state key ({ seconds, gain, full }) is present, show it; when
-- the player closes the panel, fire DismissAway so the server removes the key. The Glow is already in the
-- player's total by the time this opens (Game.collectAway ran during the join sequence), so the panel
-- reports and grants nothing. `full` means the Lantern reached its limit.
--
-- SKELETON: the contract names this module without signatures; init / open / close / isOpen are the obvious
-- shape for a panel built on Kit.modal.

local AwayPanel = {}

-- Builds the panel, closed, and observes the `away` state key. Called once, after every controller's init().
function AwayPanel.init()
	error("not implemented: AwayPanel.init")
end

function AwayPanel.open()
	error("not implemented: AwayPanel.open")
end

-- Also fires DismissAway.
function AwayPanel.close()
	error("not implemented: AwayPanel.close")
end

function AwayPanel.isOpen(): boolean
	error("not implemented: AwayPanel.isOpen")
end

return AwayPanel
