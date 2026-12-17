--!strict
-- Polish check p4_input (build/polish/spec.md 7.1, P4), on a booted world: input feedback, framing and the onboarding
-- cue, with the tap verb unchanged.
--   * The frozen names of 4.5 and 4.6 exist: BuildController.HOLD_SECONDS 0.45 and pressChanged, YardRenderer.setCue
--     and cue, OnboardingController init, start and cue, HoldRing init and ring.
--   * Framing: on the stand-in's 667 x 375 camera, after a render step, the camera CFrame is exactly origin *
--     CFrame.lookAt of YardView.pose(5, 667 / 375) (from a Lune copy of YardView), and that pose is the pre-pass one:
--     6ca9717's numbers, pinned here to 1e-9. poseClear is that very pose table. With the viewport set to a 1024 x 768
--     tablet the camera follows YardView.poseClear and moves; set back, it is the phone pose again.
--   * After OnboardingController.init and start (twice, idempotent), Plot1.Client.Ghost is one Model of 3 parts
--     (GhostPedestal, GhostGlass, GhostRing), every one CanQuery and CanCollide false, coloured ghost; the ring rests
--     at transparency 0.35 and breathes (a TweenService:Create of 1.1 s to 0.8, repeating and reversing); the cue is
--     ghostMirror (3,3) o = 1; Pieces and Beam hold nothing of it.
--   * HoldRing: init builds the Touch overlay (DisplayOrder 20, ScreenInsets None) with a Ring that is Visible false,
--     Scale only, RelativeYY, 0.16 x 0.16, an Edge of 3 px trim and a Fill. ctx.press(3, 3) fires pressChanged with
--     x 3 and y 3, the finger's pixel, began and hold 0.45; the Ring stays hidden for the first 0.1 s; held, it shows
--     under the finger with a trim Edge, then reaches the hold (Edge transparency 0 and text, near white, which
--     stands apart from the trim: accent is the trim itself; Fill 0.7); ctx.release fires nil, the
--     hold acts on release as before, and the Ring rests Visible false. A hold on the crystal fires a Press with x 3,
--     y 5 and the finger's pixel, selects the crystal and logs uiSelect.
--   * The Ring's centre lands within 1 px of the finger, in GUI pixels (the Touch overlay's AbsolutePosition plus the
--     Ring's Scale times its AbsoluteSize), in three cases: no inset with the overlay unmeasurable (Lune throws on
--     AbsolutePosition, so HoldRing falls back to the viewport: the stand-in's screen is the 667 x 375 viewport), a
--     notched phone (the overlay at (-59, -58), 970 x 451: an 852 x 393 safe area inside the screen, with the camera's
--     ViewportSize that safe area; the old Scale of finger / ViewportSize put the Ring 13 to 30 px off there), and no
--     inset with the overlay measured (0, 0), 667 x 375. The check writes AbsolutePosition and AbsoluteSize on the
--     overlay itself, which Lune allows.
--   * A crystal the starter cannot afford, tapped on an empty tile, is refused by the server and logs refuse (send's
--     refusal branch); the layout does not change.
--   * A first-minute dead end (the lead's recovery cues): a first tap on (3,4) places m0@3,4, from which no tap lights
--     the crystal. The cue is holdPiece on (3,4), drawn as Client.Ghost with the GhostRing alone over (3,4), and the
--     HoldRing hold hint plays at once at the tile's centre on screen (HoldRing.hintPoint is that pixel; the Ring's
--     centre is within 1 px of it under the notched overlay), rests, and plays again about 2 s later; the Ring and its
--     Fill are never Active. A press clears the hint; the hold selects the mirror, Pick up returns it to the bag (layout
--     c1@3,5), and the cue is the ghost mirror on (3,3) again, with no hint.
--   * A full ctx.tap(3, 3) places the mirror as dryrun_chunk3 expects (one TAPMS line at the next render step,
--     tile=3,3 action=place, and the layout m1@3,3;c1@3,5 on the server and in the mirror), the Pieces and Beam part
--     counts match Lune's YardBlueprint, the Ghost is gone by the time the session with the mirror arrives, and in
--     any case within 0.6 s with Heartbeats running.
--   * A tap on a rock (the 5 x 5 starter has none, so the first rock or geode of the yard: both take tapTile's
--     refusal branch) logs refuse in Kit.soundLog.
-- The runner adds: nothing printed an error (world.errors is empty).

local task = require("@lune/task")

local YardBlueprintLune = require("../../../src/shared/World/YardBlueprint")
local YardViewLune = require("../../../src/shared/World/YardView")

local GHOST_PARTS = { "GhostPedestal", "GhostGlass", "GhostRing" }
local EPS = 1e-6
-- YardView.pose(5, 667 / 375) as it stood before polish pass 1 (commit 6ca9717), to 17 digits: the phone camera must
-- stay exactly this (spec 7.1, P4). tests/specs/YardView.spec.luau pins every phone and size 5 to 8 the same way.
local PRE_PASS_EYE = { -21, 57.357676649772976, -1.4999999999999964 }
local PRE_PASS_TARGET = { -21, 0.2, -16.815353299545905 }
-- The HoldRing shows 0.12 s after a press began; before this the Ring must still be hidden.
local RING_HIDDEN_UNTIL = 0.1
-- The hold comes at 0.45 s; before this the Edge must still be the trim.
local RING_TRIM_UNTIL = 0.4
-- How far apart (summed over R, G and B, 0 to 3) the ready Edge's colour and the trim must be to show.
local READY_APART = 0.3
-- A notched phone in landscape, as the review modelled the iPhone 16: the camera's ViewportSize is the 852 x 393 safe
-- area, and the full-screen Touch overlay sits at (-59, -58) in GUI pixels with the whole 970 x 451 screen as its size.
local NOTCH_VIEWPORT = { 852, 393 }
local NOTCH_CORNER = { -59, -58 }
local NOTCH_SIZE = { 970, 451 }
-- How far (px) the Ring's centre may be from the point it marks (spec 9.2 allows 10 on a phone; the sum is exact).
local CENTRE_PX = 1
-- The hold hint's cycle (HoldRing.HINT_PERIOD is 2 s): the next cycle must start within this window after the first.
local HINT_AGAIN_MIN = 1.7
local HINT_AGAIN_MAX = 2.6

return {
	name = "p4_input",
	run = function(ctx: any)
		local problem = ctx.problem
		local note = ctx.note
		local world = ctx.world
		local roblox = ctx.roblox
		local plot = ctx.plot
		local camera = ctx.camera

		local Kit = ctx.clientModule("UI.Kit")
		local Theme = ctx.clientModule("UI.Theme")
		local HoldRing = ctx.clientModule("UI.HoldRing")
		local BuildController = ctx.clientModule("Controllers.BuildController")
		local YardRenderer = ctx.clientModule("Controllers.YardRenderer")
		local OnboardingController = ctx.clientModule("Controllers.OnboardingController")
		local SessionController = ctx.clientModule("Controllers.SessionController")
		local HudLayout = ctx.sharedModule("Config.HudLayout")
		local Palette = ctx.sharedModule("Config.Palette")
		local YardView = ctx.sharedModule("World.YardView")
		local BeamSim = ctx.sharedModule("Logic.BeamSim")
		local Balance = ctx.sharedModule("Config.Balance")
		local PlotGrid = ctx.sharedModule("World.PlotGrid")
		local YardGen = ctx.sharedModule("Logic.YardGen")

		if plot == nil or camera == nil then
			problem("no Plot1 or no camera in the booted world")
			return
		end

		local function near(a: any, b: number, eps: number?): boolean
			return type(a) == "number" and math.abs(a - b) <= (eps or EPS)
		end
		local function waitUntil(seconds: number, since: number)
			local left = since + seconds - os.clock()
			if left > 0 then
				task.wait(left)
			end
		end
		local function countParts(root: any): number
			local total = 0
			if root == nil then
				return 0
			end
			for _, item in root:GetDescendants() do
				if item:IsA("BasePart") then
					total += 1
				end
			end
			return total
		end
		local function soundCount(key: string): number
			local total = 0
			for _, entry in Kit.soundLog() do
				if entry.key == key then
					total += 1
				end
			end
			return total
		end
		local function clientFolder(): any
			return plot:FindFirstChild("Client")
		end
		local function ghosts(): { any }
			local found = {}
			local folder = clientFolder()
			if folder ~= nil then
				for _, child in folder:GetChildren() do
					if child.Name == "Ghost" then
						table.insert(found, child)
					end
				end
			end
			return found
		end
		-- The camera's CFrame components against `want`'s, exactly, once `want` has been stored in a CFrame property as
		-- the camera's was (Lune's property storage rounds a CFrame, so both go through it).
		local probe = roblox.Instance.new("Camera")
		local function sameFrame(got: any, want: any): (boolean, number)
			probe.CFrame = want
			local a = { got:GetComponents() }
			local b = { probe.CFrame:GetComponents() }
			local worst = 0
			local same = true
			for index = 1, 12 do
				if a[index] ~= b[index] then
					same = false
					worst = math.max(worst, math.abs(a[index] - b[index]))
				end
			end
			return same, worst
		end
		-- The pixel the runner's ctx.press puts the finger on for tile (x, y): the centre of the tile, through the
		-- stand-in's pinhole camera as it stands now (the same sum as dryrun_polish's screenPoint).
		local function tileScreen(x: number, y: number): (number, number)
			local tx, tz = YardBlueprintLune.tileCenter(x, y)
			local ox, oy, oz = PlotGrid.origin(1)
			local p = camera.CFrame:PointToObjectSpace(roblox.Vector3.new(ox + tx, oy + YardViewLune.PLANE_Y, oz + tz))
			local viewWidth, viewHeight = ctx.Standin.VIEWPORT[1], ctx.Standin.VIEWPORT[2]
			local tanHalf = math.tan(math.rad(camera.FieldOfView) / 2)
			local nx = (p.X / -p.Z) / (tanHalf * viewWidth / viewHeight)
			local ny = (p.Y / -p.Z) / tanHalf
			return (nx + 1) / 2 * viewWidth, (1 - ny) / 2 * viewHeight
		end
		-- Problems with the Press pressChanged fired for a press on tile (x, y), or nil when it is right: the tile, the
		-- finger's pixel (InputObject.Position, stored as 32-bit floats, hence 0.01 px), began and hold.
		local function pressProblem(press: any, x: number, y: number): string?
			if type(press) ~= "table" then
				return `pressChanged fired {tostring(press)}`
			end
			if press.x ~= x or press.y ~= y then
				return `the Press is on ({tostring(press.x)},{tostring(press.y)})`
			end
			local wantX, wantY = tileScreen(x, y)
			if not near(press.screenX, wantX, 0.01) or not near(press.screenY, wantY, 0.01) then
				local got = `({tostring(press.screenX)}, {tostring(press.screenY)})`
				return `the Press is at pixel {got}, the finger at ({wantX}, {wantY})`
			end
			if type(press.began) ~= "number" or press.hold ~= 0.45 then
				return `the Press has began {tostring(press.began)} and hold {tostring(press.hold)}, expected hold 0.45`
			end
			return nil
		end

		-- 1. The frozen names. ------------------------------------------------------------------------------------
		if BuildController.HOLD_SECONDS ~= 0.45 then
			problem(`BuildController.HOLD_SECONDS is {tostring(BuildController.HOLD_SECONDS)}, expected 0.45`)
		end
		if
			type(BuildController.pressChanged) ~= "table"
			or type(BuildController.pressChanged.connect) ~= "function"
		then
			problem("BuildController.pressChanged is not a Signal")
		end
		for _, pair in
			{
				{ YardRenderer, "setCue" },
				{ YardRenderer, "cue" },
				{ OnboardingController, "init" },
				{ OnboardingController, "start" },
				{ OnboardingController, "cue" },
				{ HoldRing, "init" },
				{ HoldRing, "ring" },
			} :: { { any } }
		do
			if type(pair[1][pair[2]]) ~= "function" then
				problem(`{pair[2]} is not a function`)
			end
		end

		-- 2. Framing. ---------------------------------------------------------------------------------------------
		local lookAt = ctx.client.env.CFrame.lookAt
		local function vector(t: { number }): any
			return roblox.Vector3.new(t[1], t[2], t[3])
		end
		local origin = YardRenderer.origin(plot)
		local width, height = ctx.Standin.VIEWPORT[1], ctx.Standin.VIEWPORT[2]
		local phoneAspect = width / height
		if width ~= 667 or height ~= 375 then
			problem(`the stand-in viewport is {width} x {height}, expected the 667 x 375 phone`)
		end
		world.fireRenderStep()
		-- The pose of this branch's YardView, held to the pre-pass numbers, so a change to pose itself fails here too.
		local prePass = YardViewLune.pose(5, phoneAspect)
		for index = 1, 3 do
			if
				not near(prePass.eye[index], PRE_PASS_EYE[index], 1e-9)
				or not near(prePass.target[index], PRE_PASS_TARGET[index], 1e-9)
			then
				problem(`YardView.pose(5, {width}/{height}) is not the pre-pass pose (component {index})`)
			end
		end
		local phoneFrame = origin * lookAt(vector(prePass.eye), vector(prePass.target))
		local same, worst = sameFrame(camera.CFrame, phoneFrame)
		if not same then
			problem(
				`at {width} x {height} the camera is not origin * YardView.pose(5, {width}/{height}) (off by {worst})`
			)
		end
		if camera.FieldOfView ~= YardViewLune.FOV then
			problem(`the camera's field of view is {camera.FieldOfView}`)
		end
		local left, right = HudLayout.innerEdges(width)
		local phoneEdges = { left = left, right = right }
		if not rawequal(YardView.poseClear(5, phoneAspect, phoneEdges), YardView.pose(5, phoneAspect)) then
			problem("on the stand-in phone, YardView.poseClear is not YardView.pose's own table")
		end

		-- A 1024 x 768 tablet: the camera follows poseClear, which moves it; then back to the phone.
		camera.ViewportSize = roblox.Vector2.new(1024, 768)
		world.fireRenderStep()
		local tabletLeft, tabletRight = HudLayout.innerEdges(1024)
		local tabletEdges = { left = tabletLeft, right = tabletRight }
		local cleared = YardViewLune.poseClear(5, 1024 / 768, tabletEdges)
		local tabletFrame = origin * lookAt(vector(cleared.eye), vector(cleared.target))
		local tabletSame, tabletWorst = sameFrame(camera.CFrame, tabletFrame)
		if not tabletSame then
			problem(`at 1024 x 768 the camera is not origin * YardView.poseClear(...) (off by {tabletWorst})`)
		end
		if rawequal(cleared, YardViewLune.pose(5, 1024 / 768)) then
			problem("at 1024 x 768 poseClear did not move the camera; the HUD covers the yard there")
		end
		if not YardViewLune.clears(cleared, 1024 / 768, 5, tabletEdges) then
			problem("at 1024 x 768 the cleared pose does not clear the HUD")
		end
		camera.ViewportSize = roblox.Vector2.new(width, height)
		world.fireRenderStep()
		if not sameFrame(camera.CFrame, phoneFrame) then
			problem("back at the phone viewport the camera did not return to the phone pose")
		end

		-- 3. The onboarding ghost. --------------------------------------------------------------------------------
		local piecesBefore = countParts(clientFolder() and clientFolder():FindFirstChild("Pieces"))
		local beamBefore = countParts(clientFolder() and clientFolder():FindFirstChild("Beam"))
		OnboardingController.init()
		OnboardingController.start()
		OnboardingController.init()
		OnboardingController.start()
		ctx.settle()
		local found = ghosts()
		if #found ~= 1 then
			problem(`Plot1.Client has {#found} children named Ghost after OnboardingController.start, expected 1`)
		end
		local ghost = found[1]
		if ghost ~= nil then
			if not ghost:IsA("Model") then
				problem(`Client.Ghost is a {ghost.ClassName}, expected a Model`)
			end
			local parts = {}
			for _, item in ghost:GetDescendants() do
				if item:IsA("BasePart") then
					table.insert(parts, item)
				end
			end
			if #parts ~= 3 then
				problem(`Client.Ghost has {#parts} parts, expected 3`)
			end
			local ghostColor = Theme.rgb(Palette.ghost)
			for _, part in parts do
				if part.CanQuery ~= false or part.CanCollide ~= false then
					problem(
						`{part.Name} has CanQuery {tostring(part.CanQuery)}, CanCollide {tostring(part.CanCollide)}`
					)
				end
				local c = part.Color
				if
					math.abs(c.R - ghostColor.R) + math.abs(c.G - ghostColor.G) + math.abs(c.B - ghostColor.B) > 0.01
				then
					problem(`{part.Name} is not the ghost colour`)
				end
			end
			for _, name in GHOST_PARTS do
				if ghost:FindFirstChild(name) == nil then
					problem(`Client.Ghost has no {name}`)
				end
			end
			local ring = ghost:FindFirstChild("GhostRing")
			if ring ~= nil and (not near(ring.Transparency, 0.35) or ring.Material ~= roblox.Enum.Material.Neon) then
				problem(`GhostRing is not Neon resting at 0.35 (transparency {ring.Transparency})`)
			end
			local glass = ghost:FindFirstChild("GhostGlass")
			if glass ~= nil then
				-- The plot is unrotated, so the part's own CFrame carries the blueprint's yaw.
				local _, yaw = glass.CFrame:ToEulerAnglesYXZ()
				if not near(math.deg(yaw), -45, 1e-3) or glass.Material ~= roblox.Enum.Material.ForceField then
					problem(`GhostGlass is not ForceField at yaw -45 (o = 1): yaw {math.deg(yaw)}`)
				end
				local wantCentre = YardRenderer.tileToWorld(plot, 3, 3)
				local at = glass.CFrame.Position
				if math.abs(at.X - wantCentre.X) > 1e-3 or math.abs(at.Z - wantCentre.Z) > 1e-3 then
					problem("GhostGlass is not over tile (3,3)")
				end
			end
		end
		local cue = OnboardingController.cue()
		if cue == nil or cue.id ~= "ghostMirror" or cue.x ~= 3 or cue.y ~= 3 or cue.o ~= 1 or cue.kind ~= "mirror" then
			problem("OnboardingController.cue() is not ghostMirror (3,3) o = 1 on the starter")
		end
		local drawnCue = YardRenderer.cue()
		if drawnCue == nil or drawnCue.id ~= "ghostMirror" then
			problem("YardRenderer.cue() is not the ghost mirror")
		end
		local folder = clientFolder()
		for _, name in { "Pieces", "Beam" } do
			local root = folder and folder:FindFirstChild(name)
			for _, item in if root then root:GetDescendants() else {} do
				if string.sub(item.Name, 1, 5) == "Ghost" then
					problem(`{item.Name} is inside Client.{name}`)
				end
			end
		end
		if countParts(folder and folder:FindFirstChild("Pieces")) ~= piecesBefore then
			problem("drawing the ghost changed the part count of Client.Pieces")
		end
		if countParts(folder and folder:FindFirstChild("Beam")) ~= beamBefore then
			problem("drawing the ghost changed the part count of Client.Beam")
		end
		-- The same cue again changes nothing; nil removes the ghost and the cue brings it back.
		local before = ghosts()[1]
		YardRenderer.setCue(YardRenderer.cue())
		if ghosts()[1] ~= before then
			problem("setCue with the same cue rebuilt the ghost")
		end
		YardRenderer.setCue(nil)
		if #ghosts() ~= 0 or YardRenderer.cue() ~= nil then
			problem("setCue(nil) did not remove the ghost")
		end
		-- Drawn again, the GhostRing breathes: a Kit.loop, i.e. one TweenService:Create on it of 1.1 s, repeating for
		-- ever and reversing, towards transparency 0.8. The stand-in's tweens do nothing, so the Create call is what
		-- there is to see; it is recorded for the length of this one setCue.
		local tweenService = ctx.client.env.game:GetService("TweenService")
		local originalCreate = tweenService.Create
		local creates: { { instance: any, info: any, goal: any } } = {}
		tweenService.Create = function(self: any, instance: any, info: any, goal: any): any
			table.insert(creates, { instance = instance, info = info, goal = goal })
			return originalCreate(self, instance, info, goal)
		end
		local okDraw = pcall(YardRenderer.setCue, cue)
		tweenService.Create = originalCreate
		if not okDraw or #ghosts() ~= 1 then
			problem("setCue(cue) did not draw the ghost again")
		end
		local breathing = false
		for _, call in creates do
			local info = call.info
			local args = if type(info) == "table" and type(info.args) == "table" then info.args else nil
			local seconds: any, repeats: any, reverses: any = nil, nil, nil
			if args ~= nil then
				seconds, repeats, reverses = args[1], args[4], args[5]
			else
				pcall(function()
					seconds, repeats, reverses = info.Time, info.RepeatCount, info.Reverses
				end)
			end
			if
				call.instance.Name == "GhostRing"
				and type(call.goal) == "table"
				and near(call.goal.Transparency, 0.8)
				and near(seconds, 1.1)
				and repeats == -1
				and reverses == true
			then
				breathing = true
			end
		end
		if not breathing then
			problem(`the GhostRing has no looping tween to transparency 0.8 over 1.1 s ({#creates} tweens created)`)
		end

		-- 4. The hold ring. ---------------------------------------------------------------------------------------
		HoldRing.init()
		HoldRing.init()
		local touch = ctx.playerGui and ctx.playerGui:FindFirstChild("Touch")
		local ring = HoldRing.ring()
		if touch == nil or not touch:IsA("ScreenGui") then
			problem("PlayerGui has no Touch ScreenGui after HoldRing.init")
		else
			if touch.DisplayOrder ~= 20 or touch.ScreenInsets ~= roblox.Enum.ScreenInsets.None then
				problem(
					`the Touch overlay has DisplayOrder {touch.DisplayOrder}, ScreenInsets {tostring(touch.ScreenInsets)}`
				)
			end
			local count = 0
			for _, child in ctx.playerGui:GetChildren() do
				if child.Name == "Touch" then
					count += 1
				end
			end
			if count ~= 1 then
				problem(`{count} Touch overlays after two HoldRing.init calls`)
			end
			for _, path in ctx.pixelSized(touch) do
				problem(`{path} has a size or position with a pixel part (U1)`)
			end
		end
		local edge = ring and ring:FindFirstChild("Edge")
		local fill = ring and ring:FindFirstChild("Fill")
		if ring == nil or ring.Name ~= "Ring" or ring.Parent ~= touch then
			problem("HoldRing.ring() is not the Ring in the Touch overlay")
			return
		end
		if ctx.visible(ring) then
			problem("the Ring is visible before any press")
		end
		if
			ring.Size ~= roblox.UDim2.fromScale(0.16, 0.16)
			or ring.SizeConstraint ~= roblox.Enum.SizeConstraint.RelativeYY
			or ring.AnchorPoint ~= roblox.Vector2.new(0.5, 0.5)
		then
			problem("the Ring is not Scale (0.16, 0.16), RelativeYY, anchored at its centre")
		end
		local corner = ring:FindFirstChildOfClass("UICorner")
		if corner == nil or corner.CornerRadius ~= roblox.UDim.new(0.5, 0) then
			problem("the Ring is not a circle (UICorner 0.5)")
		end
		if edge == nil or not edge:IsA("UIStroke") or edge.Thickness ~= 3 or edge.Color ~= Theme.colors.primary then
			problem("the Ring has no Edge UIStroke of 3 px in trim")
		end
		if fill == nil or not fill:IsA("Frame") then
			problem("the Ring has no Fill frame")
		end

		local events: { any } = {}
		BuildController.pressChanged:connect(function(press: any)
			table.insert(events, if press == nil then "nil" else press)
		end)

		-- The Touch overlay's AbsolutePosition and AbsoluteSize as HoldRing reads them, or nil when they cannot be read
		-- (plain Lune throws on both until something writes them).
		local function overlayRect(): { number }?
			local ok, rect = pcall(function(): { number }
				local corner, extent = touch.AbsolutePosition, touch.AbsoluteSize
				return { corner.X, corner.Y, extent.X, extent.Y }
			end)
			return if ok then rect else nil
		end
		-- Writes the overlay's AbsolutePosition and AbsoluteSize (Lune lets a script write both); false if it refused.
		local function setOverlay(corner: { number }, extent: { number }): boolean
			local ok = pcall(function()
				touch.AbsolutePosition = roblox.Vector2.new(corner[1], corner[2])
				touch.AbsoluteSize = roblox.Vector2.new(extent[1], extent[2])
			end)
			return ok
		end
		-- The Ring's centre in GUI pixels when the overlay's top-left corner is (cornerX, cornerY) and its size
		-- (sizeX, sizeY): the Ring is anchored at its centre, so that is its Position in the overlay.
		local function ringCentre(cornerX: number, cornerY: number, sizeX: number, sizeY: number): (number, number)
			local position = ring.Position
			return cornerX + position.X.Scale * sizeX + position.X.Offset,
				cornerY + position.Y.Scale * sizeY + position.Y.Offset
		end
		-- A problem when the Ring's centre, on an overlay at `corner` of size `extent`, is more than CENTRE_PX from the
		-- point (x, y) in GUI pixels, or the Ring has a pixel Offset.
		local function centreProblem(what: string, corner: { number }, extent: { number }, x: number, y: number)
			local position = ring.Position
			local cx, cy = ringCentre(corner[1], corner[2], extent[1], extent[2])
			if
				position.X.Offset ~= 0
				or position.Y.Offset ~= 0
				or math.abs(cx - x) > CENTRE_PX
				or math.abs(cy - y) > CENTRE_PX
			then
				problem(
					string.format(
						"%s: the Ring's centre is at (%.2f, %.2f) px, the point at (%.2f, %.2f) (Position %s)",
						what,
						cx,
						cy,
						x,
						y,
						tostring(position)
					)
				)
			end
		end

		-- A hold on the empty ghost tile: the press, the ring, the hold, the release. Nothing is placed.
		local layoutBefore = plot:GetAttribute("Layout")
		local pressedAt = os.clock()
		ctx.press(3, 3)
		-- A moment in, before the ring's 0.12 s, the Ring is still hidden (a short tap never shows it).
		task.wait(0.03)
		local early = os.clock() - pressedAt
		if early < RING_HIDDEN_UNTIL then
			if ring.Visible then
				problem(string.format("the Ring is visible %.3f s into a press, before 0.12 s", early))
			end
		else
			note(string.format("the Ring could not be looked at before 0.12 s (%.3f s had passed)", early))
		end
		ctx.settle()
		local press = events[1]
		local pressWrong = pressProblem(press, 3, 3)
		if pressWrong ~= nil then
			problem(`ctx.press(3, 3): {pressWrong}`)
		end
		waitUntil(0.3, pressedAt)
		if not ctx.visible(ring) then
			problem("0.3 s into a press the Ring is not visible")
		elseif type(press) == "table" then
			-- Case 1, no inset, overlay unmeasurable: HoldRing falls back to the finger as a share of the viewport plus
			-- the top inset (0 here); the stand-in's screen is the whole 667 x 375 viewport, at (0, 0).
			if overlayRect() ~= nil then
				note("the Touch overlay was already measurable; the fallback case ran on its AbsolutePosition")
			end
			centreProblem("no inset, overlay unmeasurable", { 0, 0 }, { width, height }, press.screenX, press.screenY)
		end
		-- Before the hold the Edge is the trim; looked at only while the hold is surely still ahead.
		local growing = os.clock() - pressedAt
		if edge ~= nil and growing < RING_TRIM_UNTIL then
			if edge.Color ~= Theme.colors.primary then
				problem(string.format("%.3f s into a press the Edge is %s, not trim", growing, tostring(edge.Color)))
			end
		elseif edge ~= nil then
			note(string.format("the Edge could not be looked at before the hold (%.3f s had passed)", growing))
		end
		waitUntil(0.65, pressedAt)
		-- The ready cue: the Edge turns text (near white). Theme.colors.accent is the trim itself, so turning accent
		-- showed nothing; text must stand apart from the trim.
		local ready, trim = Theme.colors.text, Theme.colors.primary
		local apart = math.abs(ready.R - trim.R) + math.abs(ready.G - trim.G) + math.abs(ready.B - trim.B)
		if apart < READY_APART then
			problem(string.format("Theme.colors.text is only %.3f from the trim; the ready Edge would not show", apart))
		end
		if edge ~= nil and (not near(edge.Transparency, 0) or edge.Color ~= ready) then
			problem(
				`at the hold the Edge is at transparency {edge.Transparency} in {tostring(edge.Color)}, not 0 in text`
			)
		end
		if fill ~= nil and fill.Size ~= roblox.UDim2.fromScale(0.7, 0.7) then
			problem(`at the hold the Fill is {tostring(fill.Size)}, expected Scale 0.7`)
		end
		ctx.release(3, 3)
		ctx.settle()
		if events[#events] ~= "nil" or #events ~= 2 then
			problem(`ctx.release(3, 3) did not fire pressChanged(nil) once ({#events} events)`)
		end
		waitUntil(0.35, os.clock())
		if ctx.visible(ring) or ring.Visible then
			problem("the Ring is still visible 0.35 s after a release")
		end
		local pop = ring:FindFirstChild("Pop")
		if pop ~= nil and pop.Scale ~= 1 then
			problem(`the Ring's Pop rests at {pop.Scale}, not 1`)
		end
		if plot:GetAttribute("Layout") ~= layoutBefore then
			problem(`a hold on (3,3) changed the layout to {tostring(plot:GetAttribute("Layout"))}`)
		end

		-- A hold on the crystal selects it, with uiSelect. Case 2, a notched phone: the overlay is measured at
		-- NOTCH_CORNER with NOTCH_SIZE, and the camera's ViewportSize is the NOTCH_VIEWPORT safe area inside it.
		if not setOverlay(NOTCH_CORNER, NOTCH_SIZE) then
			problem("the check could not write the Touch overlay's AbsolutePosition and AbsoluteSize")
		end
		camera.ViewportSize = roblox.Vector2.new(NOTCH_VIEWPORT[1], NOTCH_VIEWPORT[2])
		local selects = soundCount("uiSelect")
		local heldAt = os.clock()
		local holdEvents = #events
		ctx.press(3, 5)
		waitUntil(0.3, heldAt)
		local notchPress = events[holdEvents + 1]
		if not ctx.visible(ring) then
			problem("0.3 s into the hold on the crystal the Ring is not visible")
		elseif type(notchPress) == "table" then
			centreProblem("notched phone", NOTCH_CORNER, NOTCH_SIZE, notchPress.screenX, notchPress.screenY)
		end
		waitUntil(0.55, heldAt)
		ctx.release(3, 5)
		ctx.settle()
		camera.ViewportSize = roblox.Vector2.new(width, height)
		-- The second press is on another row of the same column, so a Press with x and y swapped shows here.
		local holdWrong = pressProblem(events[holdEvents + 1], 3, 5)
		if holdWrong ~= nil then
			problem(`ctx.press(3, 5): {holdWrong}`)
		end
		if #events ~= holdEvents + 2 or events[#events] ~= "nil" then
			problem(`the hold on (3,5) fired pressChanged {#events - holdEvents} times, expected a Press and then nil`)
		end
		local sx, sy = BuildController.selection()
		if sx ~= 3 or sy ~= 5 then
			problem(`a hold on the crystal at (3,5) selected {tostring(sx)},{tostring(sy)}`)
		end
		if soundCount("uiSelect") ~= selects + 1 then
			problem("a hold that selected a piece did not log uiSelect")
		end
		BuildController.clearSelection()
		waitUntil(0.35, os.clock())
		if ring.Visible then
			problem("the Ring is visible at rest after the second hold")
		end

		-- 4b. A purchase the server refuses flashes its tile red with refuse (send's branch, not tapTile's): the crystal
		-- tool on an empty tile while the starter has less Glow than any crystal costs. Nothing changes in the yard.
		local starter = SessionController.session()
		local okGlow, glowNow = pcall(SessionController.glow)
		local freeX, freeY = nil, nil
		if starter ~= nil then
			local size = starter.data.yardSize
			for y = 1, size do
				for x = 1, size do
					local key = BeamSim.key(x, y)
					if
						freeX == nil
						and not (x == 3 and y == 3)
						and starter.pieces[key] == nil
						and YardGen.isFree(starter.terrain, size, x, y)
					then
						freeX, freeY = x, y
					end
				end
			end
		end
		if not okGlow or type(glowNow) ~= "number" or glowNow >= Balance.crystal.baseCost then
			problem(`the starter has Glow {tostring(glowNow)}, not less than a crystal's {Balance.crystal.baseCost}`)
		elseif freeX == nil or freeY == nil then
			problem("the starter yard has no empty free tile besides (3,3)")
		else
			local refusals = soundCount("refuse")
			local layoutAtStart = plot:GetAttribute("Layout")
			BuildController.setTool("crystal")
			ctx.tap(freeX, freeY)
			BuildController.setTool("mirror")
			if soundCount("refuse") ~= refusals + 1 then
				problem(`a crystal the starter cannot afford, tapped on ({freeX},{freeY}), did not log refuse once`)
			end
			if plot:GetAttribute("Layout") ~= layoutAtStart then
				problem(`a refused crystal changed the layout to {tostring(plot:GetAttribute("Layout"))}`)
			end
		end

		-- 4c. A first-minute dead end and the hold hint. ----------------------------------------------------------
		-- A first tap on (3,4) takes o = 0 (neither way lights anything), and from m0@3,4 no tap lights the crystal: the
		-- cue is holdPiece on (3,4). The overlay is still the notched one, so the hint's Ring must be placed by it.
		-- Frames run as on a device (a Heartbeat every 0.02 s from a side thread, which also follows the Ring), from
		-- before the tap until the hint has played twice.
		local hintSeen: { { at: number, visible: boolean, x: number, y: number } } = {}
		local hintFrames = true
		local wasVisible = false
		task.spawn(function()
			while hintFrames do
				world.fireHeartbeat()
				local now = ring.Visible
				if now ~= wasVisible then
					wasVisible = now
					local cx, cy = ringCentre(NOTCH_CORNER[1], NOTCH_CORNER[2], NOTCH_SIZE[1], NOTCH_SIZE[2])
					table.insert(hintSeen, { at = os.clock(), visible = now, x = cx, y = cy })
				end
				task.wait(0.02)
			end
		end)
		local deadTapAt = os.clock()
		ctx.tap(3, 4)
		-- The next frame writes this tap's TAPMS line, so section 5 counts only its own.
		world.fireRenderStep()
		local deadEnd = "m0@3,4;c1@3,5"
		if plot:GetAttribute("Layout") ~= deadEnd then
			problem(`a first tap on (3,4) made the layout {tostring(plot:GetAttribute("Layout"))}, expected {deadEnd}`)
		end
		local holdCue = OnboardingController.cue()
		if holdCue == nil or holdCue.id ~= "holdPiece" or holdCue.x ~= 3 or holdCue.y ~= 4 or holdCue.kind ~= nil then
			problem(`at {deadEnd} OnboardingController.cue() is not holdPiece on (3,4)`)
		end
		local drawnHold = YardRenderer.cue()
		if drawnHold == nil or drawnHold.id ~= "holdPiece" or drawnHold.x ~= 3 or drawnHold.y ~= 4 then
			problem(`at {deadEnd} YardRenderer.cue() is not holdPiece on (3,4)`)
		end
		local ringOnly = ghosts()
		if #ringOnly ~= 1 then
			problem(`at {deadEnd} Plot1.Client has {#ringOnly} children named Ghost, expected 1`)
		else
			local parts = {}
			for _, item in ringOnly[1]:GetDescendants() do
				if item:IsA("BasePart") then
					table.insert(parts, item)
				end
			end
			local wantCentre = YardRenderer.tileToWorld(plot, 3, 4)
			local at = if #parts == 1 then parts[1].CFrame.Position else nil
			if
				#parts ~= 1
				or parts[1].Name ~= "GhostRing"
				or at == nil
				or math.abs(at.X - wantCentre.X) > 1e-3
				or math.abs(at.Z - wantCentre.Z) > 1e-3
			then
				problem(`at {deadEnd} Client.Ghost is not the GhostRing alone over (3,4) ({#parts} parts)`)
			end
		end
		local tileX, tileY = tileScreen(3, 4)
		local hintX, hintY = HoldRing.hintPoint()
		if hintX == nil or hintY == nil or not near(hintX, tileX, 0.01) or not near(hintY, tileY, 0.01) then
			problem(
				`HoldRing.hintPoint() is ({tostring(hintX)}, {tostring(hintY)}), the tile (3,4) on screen ({tileX}, {tileY})`
			)
		end
		if ring.Active ~= false or (fill ~= nil and fill.Active ~= false) then
			problem("the Ring or its Fill is Active, so the hold hint could take a touch")
		end
		waitUntil(2.9, deadTapAt)
		hintFrames = false
		task.wait(0.05)
		-- The cycles seen: shown, hidden, shown again about HINT_PERIOD later.
		local first, rested, again = hintSeen[1], hintSeen[2], hintSeen[3]
		if first == nil or not first.visible then
			problem("the hold hint never showed after the tap that made the dead end")
		else
			if first.at - deadTapAt > 0.6 then
				problem(string.format("the hold hint first showed %.2f s after the tap", first.at - deadTapAt))
			end
			if math.abs(first.x - tileX) > CENTRE_PX or math.abs(first.y - tileY) > CENTRE_PX then
				problem(
					string.format(
						"the hold hint's Ring is centred at (%.2f, %.2f) px, the tile (3,4) at (%.2f, %.2f)",
						first.x,
						first.y,
						tileX,
						tileY
					)
				)
			end
			if rested == nil or rested.visible or rested.at - first.at > 1.2 then
				problem("the hold hint did not rest hidden within 1.2 s of showing")
			elseif again == nil or not again.visible then
				problem("the hold hint did not show again")
			elseif again.at - first.at < HINT_AGAIN_MIN or again.at - first.at > HINT_AGAIN_MAX then
				problem(string.format("the hold hint showed again %.2f s after it first did", again.at - first.at))
			else
				note(
					string.format(
						"the hold hint showed %.2f s after the tap, rested after %.2f s, and showed again after %.2f s",
						first.at - deadTapAt,
						rested.at - first.at,
						again.at - first.at
					)
				)
			end
		end

		-- Case 3, no inset with the overlay measured: (0, 0), 667 x 375, the stand-in's own screen. The hold on (3,4)
		-- clears the hint at once, shows the press's own Ring under the finger, and selects the mirror.
		if not setOverlay({ 0, 0 }, { width, height }) then
			problem("the check could not write the Touch overlay's AbsolutePosition and AbsoluteSize")
		end
		local mirrorEvents = #events
		local holdAt = os.clock()
		ctx.press(3, 4)
		if HoldRing.hintPoint() ~= nil then
			problem("a press on the yard did not clear the hold hint")
		end
		waitUntil(0.3, holdAt)
		local plainPress = events[mirrorEvents + 1]
		if not ctx.visible(ring) then
			problem("0.3 s into the hold on (3,4) the Ring is not visible")
		elseif type(plainPress) == "table" then
			centreProblem(
				"no inset, overlay measured",
				{ 0, 0 },
				{ width, height },
				plainPress.screenX,
				plainPress.screenY
			)
		end
		waitUntil(0.55, holdAt)
		ctx.release(3, 4)
		ctx.settle()
		local heldX, heldY = BuildController.selection()
		if heldX ~= 3 or heldY ~= 4 then
			problem(`the hold on the mirror at (3,4) selected {tostring(heldX)},{tostring(heldY)}`)
		end
		local okPick, picked = pcall(BuildController.pickUpSelection)
		ctx.settle()
		ctx.beat()
		if not okPick or type(picked) ~= "table" or picked.ok ~= true then
			problem(`Pick up on (3,4) did not succeed ({tostring(okPick)}, {tostring(picked and picked.reason)})`)
		end
		if plot:GetAttribute("Layout") ~= "c1@3,5" then
			problem(`after Pick up the server's Layout is {tostring(plot:GetAttribute("Layout"))}, expected c1@3,5`)
		end
		local backCue = OnboardingController.cue()
		if
			backCue == nil
			or backCue.id ~= "ghostMirror"
			or backCue.x ~= 3
			or backCue.y ~= 3
			or backCue.o ~= 1
			or backCue.kind ~= "mirror"
		then
			problem("after Pick up OnboardingController.cue() is not the ghost mirror on (3,3) o = 1")
		end
		local backGhost = ghosts()
		if #backGhost ~= 1 or countParts(backGhost[1]) ~= 3 or backGhost[1]:FindFirstChild("GhostGlass") == nil then
			problem("after Pick up Client.Ghost is not the ghost mirror again")
		end
		if HoldRing.hintPoint() ~= nil then
			problem("after Pick up the hold hint is still set")
		end
		waitUntil(0.35, os.clock())
		if ring.Visible then
			problem("the Ring is visible 0.35 s after Pick up (the hold hint must be gone)")
		end

		-- 5. The tap that places the first mirror. ----------------------------------------------------------------
		-- Frames run as on a device: a Heartbeat every 0.02 s from a side thread, which also notes when the Ghost goes.
		-- They start 0.6 s before the tap, so OnboardingController's 2 Hz poll is in its own rhythm, not lined up with it.
		local tapsBefore = #ctx.linesWith("[Glowyard] TAPMS ")
		local eventsBefore = #events
		local framesOn = true
		local tappedAt: number? = nil
		local goneAt: number? = nil
		-- The ghost has the mirror's own shape, so it must leave as the mirror arrives, not a poll later:
		-- OnboardingController re-asks on SessionController.changed. This handler, connected after it, looks at the
		-- first session that holds the mirror on (3,3).
		local ghostsWithMirror: number? = nil
		local mirrorKey = BeamSim.key(3, 3)
		local watch = SessionController.changed:connect(function(session: any)
			if ghostsWithMirror == nil and session ~= nil and session.pieces[mirrorKey] ~= nil then
				ghostsWithMirror = #ghosts()
			end
		end)
		task.spawn(function()
			while framesOn do
				world.fireHeartbeat()
				if goneAt == nil and tappedAt ~= nil and #ghosts() == 0 then
					goneAt = os.clock()
				end
				task.wait(0.02)
			end
		end)
		task.wait(0.6)
		if #ghosts() ~= 1 then
			problem("the Ghost went away before the tap, with only Heartbeats running")
		end
		tappedAt = os.clock()
		ctx.tap(3, 3)
		world.fireRenderStep()
		local taps = ctx.linesWith("[Glowyard] TAPMS ")
		local line = taps[#taps]
		if #taps ~= tapsBefore + 1 or line == nil then
			problem(`a tap on (3,3) wrote {#taps - tapsBefore} TAPMS lines, expected 1`)
		elseif
			not string.find(line, "tile=3,3 ms=", 1, true)
			or not string.find(line, "action=place", 1, true)
			or string.match(line, " ms=[%d%.]+ release=[%d%.]+ frame=[%d%.]+ down=[%d%.]+ action=") == nil
		then
			problem(`unexpected TAPMS line: {line}`)
		end
		waitUntil(0.75, tappedAt :: number)
		framesOn = false
		task.wait(0.05)
		watch:disconnect()
		if ghostsWithMirror == nil then
			problem("SessionController.changed never brought a session with the mirror on (3,3)")
		elseif ghostsWithMirror ~= 0 then
			problem(`the Ghost was still drawn ({ghostsWithMirror}) when the session with the mirror on (3,3) arrived`)
		end
		local gone = goneAt
		if gone == nil then
			problem("the Ghost is still there 0.75 s after the tap that placed the mirror")
		elseif gone - (tappedAt :: number) > 0.6 then
			problem(
				string.format("the Ghost went %.2f s after the tap, expected within 0.6 s", gone - (tappedAt :: number))
			)
		else
			note(
				string.format(
					"the Ghost was gone %.2f s after the tap (Heartbeat every 0.02 s, poll at 2 Hz)",
					gone - (tappedAt :: number)
				)
			)
		end
		ctx.beat()
		if plot:GetAttribute("Layout") ~= "m1@3,3;c1@3,5" then
			problem(
				`after the tap the server's Layout is {tostring(plot:GetAttribute("Layout"))}, expected m1@3,3;c1@3,5`
			)
		end
		local mirror = SessionController.session()
		if mirror == nil or mirror.data.layout ~= "m1@3,3;c1@3,5" then
			problem(`after the tap the mirror's layout is {tostring(mirror and mirror.data.layout)}`)
		end
		if events[eventsBefore + 1] == nil or events[eventsBefore + 1] == "nil" or events[#events] ~= "nil" then
			problem("the tap did not fire pressChanged with a Press and then nil")
		end
		if OnboardingController.cue() ~= nil or YardRenderer.cue() ~= nil then
			problem("after the first mirror the cue is not nil")
		end
		if mirror ~= nil then
			local size = mirror.data.yardSize
			local wantPieces = #YardBlueprintLune.pieces(size, mirror.terrain, mirror.pieces, mirror.result).parts
			local wantBeam = #YardBlueprintLune.beam(mirror.result).parts
			local nowFolder = clientFolder()
			local gotPieces = countParts(nowFolder and nowFolder:FindFirstChild("Pieces"))
			local gotBeam = countParts(nowFolder and nowFolder:FindFirstChild("Beam"))
			if gotPieces ~= wantPieces or gotBeam ~= wantBeam then
				problem(
					`Client.Pieces and Beam hold {gotPieces} and {gotBeam} parts; Lune's YardBlueprint gives {wantPieces} and {wantBeam}`
				)
			end
		end
		waitUntil(0.3, os.clock())
		if ring.Visible then
			problem("the Ring is visible at rest after a tap")
		end

		-- 6. A tap on a rock refuses with a sound. ----------------------------------------------------------------
		local rockX, rockY = nil, nil
		if mirror ~= nil then
			local size = mirror.data.yardSize
			for y = 1, size do
				for x = 1, size do
					local key = BeamSim.key(x, y)
					local isGeode = false
					for _, geode in mirror.terrain.geodes do
						if geode.key == key then
							isGeode = true
						end
					end
					if rockX == nil and (mirror.terrain.rocks[key] or isGeode) and mirror.pieces[key] == nil then
						rockX, rockY = x, y
					end
				end
			end
		end
		if rockX == nil or rockY == nil then
			problem("the yard has no rock or geode to tap")
		else
			local refusals = soundCount("refuse")
			ctx.tap(rockX, rockY)
			if soundCount("refuse") ~= refusals + 1 then
				problem(`a tap on the rock or geode at ({rockX},{rockY}) did not log refuse once`)
			else
				note(`refuse logged for a tap on ({rockX},{rockY}) (the starter's 5 x 5 has a geode there and no rock)`)
			end
		end
	end,
}
