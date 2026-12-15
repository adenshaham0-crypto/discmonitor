--!strict
-- Client entry point: the only LocalScript. It decides the boot order and nothing else.
--
-- init() wires a module to the ones before it; start() connects events and begins to produce them. Every
-- controller and every screen is initialised before any controller starts, so nothing that is announced
-- (the first state snapshot, the first session) can be missed by a module that was not listening yet.
-- The order is the one in the First Playable Contract.
--
-- Client modules reach each other through `script`, not through StarterPlayer: the copies that run are the
-- ones Roblox places in this player's PlayerScripts, and requiring the StarterPlayerScripts originals would
-- load a second, separate set of modules.

local Client = script.Parent

local Controllers = Client.Controllers
local BuildController = require(Controllers.BuildController)
local FxController = require(Controllers.FxController)
local SessionController = require(Controllers.SessionController)
local StateController = require(Controllers.StateController)
local YardRenderer = require(Controllers.YardRenderer)

local UI = Client.UI
local AwayPanel = require(UI.AwayPanel)
local Hud = require(UI.Hud)
local ShopPanel = require(UI.ShopPanel)
local SunrisePanel = require(UI.SunrisePanel)
local Toast = require(UI.Toast)

StateController.init()
SessionController.init()
YardRenderer.init()
BuildController.init()
FxController.init()

-- Toast first so that anything after it can already report a problem; the HUD last because its buttons open
-- the panels.
Toast.init()
ShopPanel.init()
AwayPanel.init()
SunrisePanel.init()
Hud.init()

StateController.start()
SessionController.start()
YardRenderer.start()
BuildController.start()
FxController.start()
