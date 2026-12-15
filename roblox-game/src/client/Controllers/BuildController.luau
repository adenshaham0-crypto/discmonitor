--!strict
-- BuildController: Yard View, tap-to-tile, and the edit interaction on the local player's own yard.
--
-- Responsible for turning input into intent. A tap or click becomes a tile
-- (plot:GetPivot():PointToObjectSpace(point), then YardBlueprint.tileAt), the tile becomes a call to
-- tapTile, and tapTile decides what that means and asks the server through SessionController.act (or the
-- CatchStar remote for a star). It owns the selected tool, the selected tile and the Yard View camera; it
-- draws no UI and decides no rule.
--
-- What a tap does (First Playable Contract, "The edit interaction"), touch first and mouse identical:
--   empty tile, tool selected    place that piece: from the bag if it has one, otherwise buy and place
--   mirror or prism              flip it (one tap)
--   any other piece of yours,    select it; the selected-piece bar offers Upgrade, Move (then tap the
--   or a long press on a mirror  destination) and Pick up
--   star                         CatchStar
--   empty tile, no tool          clear the selection
-- Editing is only possible on your own plot.
--
-- SKELETON: signatures are the contract (First Playable Contract, "Client glue"); bodies are not written yet.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Signal = require(ReplicatedStorage.Shared.Util.Signal)

local BuildController = {}

-- A piece kind: "mirror" | "crystal" | "prism" | "lens" | "tunnel".
export type Tool = string

-- fire(kind: Tool?) when the selected tool changes.
BuildController.toolChanged = Signal.new() :: Signal.Signal<Tool?>
-- fire(x: number?, y: number?) when the selected tile changes; nil, nil when the selection is cleared.
BuildController.selectionChanged = Signal.new() :: Signal.Signal<number?, number?>
-- fire(on: boolean) when Yard View is entered or left.
BuildController.yardViewChanged = Signal.new() :: Signal.Signal<boolean>

function BuildController.init()
	error("not implemented: BuildController.init")
end

-- Connects the input handlers. Each of them ends in tapTile, so a test can drive the game without a screen.
function BuildController.start()
	error("not implemented: BuildController.start")
end

-- nil puts the tool away. The HUD tray calls this.
function BuildController.setTool(kind: Tool?)
	error("not implemented: BuildController.setTool")
end

function BuildController.tool(): Tool?
	error("not implemented: BuildController.tool")
end

-- Everything a tap on tile (x, y) of your own yard does. May yield while the server answers.
function BuildController.tapTile(x: number, y: number)
	error("not implemented: BuildController.tapTile")
end

-- The selected tile on the local player's yard, or nil, nil.
function BuildController.selection(): (number?, number?)
	error("not implemented: BuildController.selection")
end

-- Yard View is a fixed angled top-down camera over your yard; leaving it returns to the character camera.
function BuildController.setYardView(on: boolean)
	error("not implemented: BuildController.setYardView")
end

return BuildController
