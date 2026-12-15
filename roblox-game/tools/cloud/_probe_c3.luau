--!nocheck
local task = require("@lune/task")
local roblox = require("@lune/roblox")
local Standin = require("./engine_standin")
local PlotGrid = require("../../src/shared/World/PlotGrid")
local YardBlueprint = require("../../src/shared/World/YardBlueprint")
local YardView = require("../../src/shared/World/YardView")

local function settle() for _ = 1, 5 do task.wait(0.02) end end
local world = Standin.world("build/game.rbxl")
local dm = world.dataModel
local server = Standin.vm(world, "server")
server.runScript(dm:GetService("ServerScriptService").Server.Main)
settle()
local player = world.addPlayer(4242, "Probe")
world.client = player
settle(); world.fireHeartbeat(); settle()
local client = Standin.vm(world, "client")
client.runScript(dm:GetService("StarterPlayer").StarterPlayerScripts.Client.Main)
settle(); world.fireHeartbeat(); settle()
local C = dm:GetService("StarterPlayer").StarterPlayerScripts.Client
local Hud = client.require(C.UI.Hud)
local Build = client.require(C.Controllers.BuildController)
local Session = client.require(C.Controllers.SessionController)
local Renderer = client.require(C.Controllers.YardRenderer)
local guiRoot = roblox.Instance.new("Folder")
if Hud.screen() == nil then Hud.init() end
print("hud parent", Hud.screen().Parent:GetFullName(), Hud.screen().ScreenInsets)
local gui = Hud.screen()
settle(); world.fireHeartbeat(); settle()
local safe = gui.Safe
local function show(tag)
  local tm, tc = safe.Tray.Tray_mirror, safe.Tray.Tray_crystal
  print(tag, "Glow", safe.Glow.Text, "Rate", safe.Rate.Text, "Pop", safe.RatePop.Text, safe.RatePop.TextTransparency,
    "| mirror", tm.Price.Text, tm.Count.Text, tm.Bag.Text, tm:GetAttribute("Usable"), tm:GetAttribute("Selected"),
    "| crystal", tc.Price.Text, tc.Count.Text, tc.Bag.Text, tc:GetAttribute("Usable"), tc:GetAttribute("Selected"),
    "| bar", safe.Bar.Visible, safe.Bar.Upgrade.Visible, safe.Bar.Upgrade.Price.Text, safe.Bar.Upgrade:GetAttribute("Usable"),
    "| layout", Session.session().data.layout)
end
show("start")
world.activate(safe.Tray.Tray_crystal)
print("crystal tapped at 0 glow: tool", Build.tool(), "colour", safe.Tray.Tray_crystal.BackgroundColor3)
local camera = dm:GetService("Workspace").CurrentCamera
world.fireRenderStep()
local function screenPoint(x, y)
  local wx, wz = YardBlueprint.tileCenter(x, y)
  local ox, oy, oz = PlotGrid.origin(1)
  local p = camera.CFrame:PointToObjectSpace(roblox.Vector3.new(ox + wx, oy + YardView.PLANE_Y, oz + wz))
  local w, h = Standin.VIEWPORT[1], Standin.VIEWPORT[2]
  local t = math.tan(math.rad(camera.FieldOfView) / 2)
  return ((p.X / -p.Z) / (t * w / h) + 1) / 2 * w, (1 - (p.Y / -p.Z) / t) / 2 * h
end
local plot = dm:GetService("Workspace").Glowyard.Plots.Plot1
local function tap(x, y, hold)
  local sx, sy = screenPoint(x, y)
  local input = { UserInputType = roblox.Enum.UserInputType.Touch, Position = roblox.Vector3.new(sx, sy, 0) }
  world.holdInvokes = true
  world.inputBegan:Fire(input, false)
  local press = plot.Client:FindFirstChild("Press")
  if hold then task.wait(0.5) end
  local before = Renderer.lastDraw()
  world.inputEnded:Fire(input, false)
  -- No settle, no render step, no heartbeat: has the yard been redrawn already?
  local same = Renderer.lastDraw() ~= before
  print(("tap %d,%d: press plate on InputBegan=%s; redrawn before any frame or wait=%s; Act calls held=%d"):format(x, y, tostring(press ~= nil), tostring(same), world.invokesWaiting))
  world.holdInvokes = false
  settle(); world.fireHeartbeat(); settle()
end
tap(3, 3)
show("after mirror")
-- Give Glow on the server so a crystal is affordable.
local YS = server.require(dm:GetService("ServerScriptService").Server.Services.YardService)
YS.mutate(player, function(session) session.data.glow = 20 end)
YS.publish(player)
world.fireHeartbeat(); settle()
task.wait(0.15); world.fireHeartbeat(); settle()
show("glow 20")
world.activate(safe.Tray.Tray_crystal)
show("crystal tool")
tap(3, 4)
show("bought crystal")
tap(3, 4)
show("selected crystal")
local onUp = safe.Bar.Upgrade
YS.mutate(player, function(session) session.data.glow = 300 end)
YS.publish(player); world.fireHeartbeat(); settle(); task.wait(0.15); world.fireHeartbeat(); settle()
show("glow 300")
world.activate(safe.Bar.Upgrade)
settle(); world.fireHeartbeat(); settle()
show("after upgrade")
world.activate(safe.Bar.PickUp)
settle(); world.fireHeartbeat(); settle()
show("after pickup")
tap(1, 1, true)
show("hold empty")
tap(2, 4)
show("crystal from bag")
tap(3, 3, true)
show("hold mirror")
print("selection", Build.selection(), "selected plate", plot.Client:FindFirstChild("Selected") ~= nil)
for _, line in world.printed do if string.find(line, "TAPMS") or string.find(line, "ACT plot") then print(line) end end
print("errors:", #world.errors)
for _, e in world.errors do print(" ", e) end
