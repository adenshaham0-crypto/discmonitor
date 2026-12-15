--!strict
-- Toast: short messages that slide in, stay a moment and leave. The game's only way to tell the player
-- something in words: a refused action, a purchase that is not available yet, a grant.
--
-- Responsible for the toast stack and for the "Toast" remote, through which the server shows the same
-- thing: Toast(text: string, kind: string?). The text is always written by the game, never by a player.
--
-- SKELETON: signatures are the contract (Architecture, section 5); bodies are not written yet.

local Toast = {}

export type Kind = "info" | "good" | "warn" | "bad"

-- Builds the screen and listens to the "Toast" remote. The remote's kind arrives as a plain string, so it is
-- checked against Kind before use.
function Toast.init()
	error("not implemented: Toast.init")
end

-- `kind` defaults to "info".
function Toast.show(text: string, kind: Kind?)
	error("not implemented: Toast.show")
end

return Toast
