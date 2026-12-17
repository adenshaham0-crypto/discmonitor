--!strict
-- AwayPanel: the away moment (D59 item 8, build/pass2/spec.md 3.5). Shows what the Lantern collected while the player
-- was away: the time away and "+Glow", with no words.
--
-- What P5 builds here: the ScreenGui `Away` (Theme.displayOrder.Away, 6) with AwayDim, AwaySkip, AwayCard, AwayTime,
-- AwayGain and AwayFull, all Kit and Scale only. It opens once per visit, when the `away` state key ({ seconds, gain,
-- full }, set at join only when the time away is 60 s or more) is present and the LocalPlayer attribute GlowyardDrawn
-- is true, so never under Loading. It closes on a tap or after 6 s, and close fires DismissAway so the server removes
-- the key. The Glow is already in the player's total (Game.collectAway ran at join), so the panel grants nothing.
--
-- STUB (pass 2 scaffold, build/pass2/spec.md 6.2 item 11): the skeleton's error() bodies became no-ops with the 3.5
-- signatures, so the lead can wire init and start into Main.client (6.3 c) before P5 lands. Nothing is built and
-- requiring it touches no player, camera or PlayerGui, so it is safe to require on a server. Body: P5.

local AwayPanel = {}

-- Nothing is built until needed. Body: P5.
function AwayPanel.init() end

-- Body: P5 (StateController.observe("away", ...) and the LocalPlayer attribute GlowyardDrawn).
function AwayPanel.start() end

-- Body: P5 (builds and shows the panel for `away`).
function AwayPanel.open(_away: { seconds: number, gain: number, full: boolean }) end

-- Body: P5 (fires DismissAway, then destroys the ScreenGui).
function AwayPanel.close() end

-- False until P5 builds the panel.
function AwayPanel.isOpen(): boolean
	return false
end

return AwayPanel
