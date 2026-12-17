--!strict
-- Polish check p2_dress (build/polish/spec.md 7.1, P2), on a booted world: the dress and the crystal-lit moments.
--   After DressController and FxController start (after boot, as a check does before integration): Plot1.Client.Dress
--   has 19 parts (the starter on medium: the check sets GlowyardTier "medium" first, whatever wrote it before), the
--   4 Base SunseedCage parts have LocalTransparencyModifier 1, the Trim is `trim`, and the unlit starter crystal's 6
--   caps are Glass in mix(dull, beam, 0.2) at transparency 0.25 (the lead's tuning of the dress).
--   A tap on (3, 3) places the first mirror: at the release the new second bar is held dark for the regrow, with its
--   sleeve; after 1.3 s of beats the Dress has 23 parts, Sleeve_1 is a Beam 4 x the bar's thickness wide, lastEvents
--   holds placed and lit (whole kinds: unlit is not lit), world.emitted grew by at least 16, Kit.soundLog holds place,
--   lit and coins, every Beam_n is revealed (LocalTransparencyModifier 0) and every Sleeve_n shows again (Enabled),
--   the two sleeves meet at the mirror where YardDress.sleeveEnds puts them, no IgniteRing or sun-dot is left, a bead
--   ran, the lit Core has its Motes and breathes again at rest 1, its caps are Neon in mix(tier, beam, 0.55), the
--   MirrorGlint_3_3 is a Neon 0.3 x 2.8 x 0.5 at transparency 0.2, and Client.Pieces and Client.Beam still hold
--   Lune's YardBlueprint counts. The Fx overlay is given the AbsolutePosition and AbsoluteSize a full-screen
--   ScreenGui has on a phone with a cutout (it spreads past the safe area that Camera.ViewportSize measures), and
--   each of the 3 sun-dots starts within 2 px of its crystal top's Camera:WorldToScreenPoint, in that same GUI space.
--   The stand-in has no top bar to tell WorldToScreenPoint from WorldToViewportPoint, so FxController's source is
--   read: its sunDots calls WorldToScreenPoint, and no WorldToViewportPoint before the overlay's Absolute reads.
--   The tier steps down as the governor steps it (SceneController.setTier("low"), then DressController's 1 Hz poll
--   rebuilds the Dress): no infinite tween is left live on a destroyed instance (the pulse's renewed breathing goes
--   with the old Dress), and the Dress's live infinite tweens stay within section 6's cap (2 per lit crystal, 1 per
--   mirror glint, the Corona). The check counts tweens by wrapping the stand-in's TweenService:Create, with the
--   engine's rule that a newer tween on a property cancels the older one. Then 22 dress parts and no sleeves, and
--   refresh() keeps 22.
--   A round started as dryrun_round1 starts one (skip 40 s, beat, Play): the Trim is `arena` and the gold cage stays
--   hidden on the rebuilt Base, and the only event is a swap; after Done and Home the Trim is `trim` again, the cage
--   hidden, and the only event a swap. Then the first edit at home (a tap that flips the mirror) gives `flipped`, no
--   swap, and the `flip` sound.
-- The runner adds every line of world.errors as a problem (no warn, no handler error).

local task = require("@lune/task")

local Game = require("../../../src/shared/Logic/Game")
local TableUtil = require("../../../src/shared/Util/TableUtil")
local YardBlueprint = require("../../../src/shared/World/YardBlueprint")
local YardDress = require("../../../src/shared/World/YardDress")

local WAIT_SECONDS = 1.3
-- The Fx overlay as a full-screen ScreenGui (ScreenInsets None) sits on a phone with a cutout: Camera.ViewportSize
-- is the device safe area (the stand-in's VIEWPORT, whose top left the stand-in's WorldToScreenPoint measures from),
-- and the overlay spreads past it by these many pixels on the left, top, right and bottom.
local INSET_LEFT, INSET_TOP, INSET_RIGHT, INSET_BOTTOM = 48, 12, 24, 20
-- How far (px) a sun-dot may start from its crystal's projected point.
local DOT_SLACK = 2
-- The sun-dots of one newly lit crystal (spec 2.5).
local DOTS_PER_CRYSTAL = 3
-- The longest the 1 Hz poll may take to see a tier change, and the time after the rebuild by which the glint's
-- repeating sweep has taken over from its first one (GLINT_SWEEP plus the rest guard).
local POLL_WAIT = 2.5
local SETTLE_AFTER_REBUILD = 1.4

return {
	name = "p2_dress",
	run = function(ctx: any)
		local problem, note = ctx.problem, ctx.note
		local world, plot, player = ctx.world, ctx.plot, ctx.player
		local Kit = ctx.clientModule("UI.Kit")
		local Palette = ctx.sharedModule("Config.Palette")
		local DressController = ctx.clientModule("Controllers.DressController")
		local FxController = ctx.clientModule("Controllers.FxController")
		local RoundController = ctx.clientModule("Controllers.RoundController")
		local SceneController = ctx.clientModule("Controllers.SceneController")
		local SessionController = ctx.clientModule("Controllers.SessionController")
		local YardRenderer = ctx.clientModule("Controllers.YardRenderer")
		if plot == nil then
			problem("no Plot1")
			return
		end

		local function partsIn(root: any): number
			local total = 0
			if root ~= nil then
				for _, item in root:GetDescendants() do
					if item:IsA("BasePart") then
						total += 1
					end
				end
			end
			return total
		end
		local function folder(name: string): any
			local client = plot:FindFirstChild("Client")
			return if client ~= nil then client:FindFirstChild(name) else nil
		end
		local function dressParts(): number
			return partsIn(folder("Dress"))
		end
		local function baseNamed(name: string): { any }
			local found: { any } = {}
			local base = plot:FindFirstChild("Base")
			if base ~= nil then
				for _, item in base:GetChildren() do
					if item.Name == name and item:IsA("BasePart") then
						table.insert(found, item)
					end
				end
			end
			return found
		end
		local function sameColor(color: any, palette: { number }): boolean
			return math.round(color.R * 255) == palette[1]
				and math.round(color.G * 255) == palette[2]
				and math.round(color.B * 255) == palette[3]
		end
		local function checkSkin(label: string, trim: { number }, trimName: string)
			local cages = baseNamed("SunseedCage")
			if #cages ~= 4 then
				problem(`{label}: the Base has {#cages} SunseedCage parts, expected 4`)
			end
			for _, cage in cages do
				if cage.LocalTransparencyModifier ~= 1 then
					problem(
						`{label}: a SunseedCage has LocalTransparencyModifier {cage.LocalTransparencyModifier}, expected 1`
					)
				end
			end
			local trims = baseNamed("Trim")
			if #trims ~= 4 then
				problem(`{label}: the Base has {#trims} Trim parts, expected 4`)
			end
			for _, part in trims do
				if not sameColor(part.Color, trim) then
					problem(`{label}: a Trim part is {tostring(part.Color)}, expected {trimName}`)
				end
			end
		end
		local function kinds(): string
			local list: { string } = {}
			for _, event in FxController.lastEvents() do
				table.insert(list, event.kind)
			end
			return table.concat(list, ",")
		end
		-- Whole kinds only: "unlit" is not "lit".
		local function hasKind(kind: string): boolean
			for _, event in FxController.lastEvents() do
				if event.kind == kind then
					return true
				end
			end
			return false
		end
		local function soundsSince(from: number): { [string]: boolean }
			local keys: { [string]: boolean } = {}
			for _, entry in Kit.soundLog() do
				if entry.at >= from then
					keys[entry.key] = true
				end
			end
			return keys
		end
		local function sleeves(): number
			local total = 0
			for _, item in ctx.descendants(folder("Fx")) do
				if item:IsA("Beam") and string.match(item.Name, "^Sleeve_%d+$") then
					total += 1
				end
			end
			return total
		end
		local function barThickness(index: number): number?
			local beam = folder("Beam")
			local bar = if beam ~= nil then beam:FindFirstChild(`Beam_{index}`) else nil
			if bar == nil then
				return nil
			end
			return math.min(bar.Size.X, bar.Size.Y, bar.Size.Z)
		end
		local function checkSleeve(label: string, index: number)
			local sleeve = DressController.sleeve(index)
			local thickness = barThickness(index)
			if sleeve == nil or not sleeve:IsA("Beam") or sleeve.Name ~= `Sleeve_{index}` then
				problem(
					`{label}: DressController.sleeve({index}) is {tostring(sleeve)}, expected the Beam Sleeve_{index}`
				)
			elseif thickness == nil then
				problem(`{label}: no Beam_{index} bar to measure`)
			elseif math.abs(sleeve.Width0 - 4 * thickness) > 1e-4 or math.abs(sleeve.Width1 - 4 * thickness) > 1e-4 then
				problem(`{label}: Sleeve_{index} is {sleeve.Width0} and {sleeve.Width1} wide, expected 4 x {thickness}`)
			elseif
				not sleeve.FaceCamera
				or sleeve.Segments ~= 1
				or sleeve.Attachment0 == nil
				or sleeve.Attachment1 == nil
			then
				problem(
					`{label}: Sleeve_{index} does not face the camera, has {sleeve.Segments} segments, or lacks an end`
				)
			elseif sleeve.Enabled ~= true then
				problem(`{label}: Sleeve_{index} is not Enabled`)
			end
		end
		-- Every Sleeve_n in Client.Fx shows (none is left dark by the regrow).
		local function checkSleevesShow(label: string)
			for _, item in ctx.descendants(folder("Fx")) do
				if item:IsA("Beam") and string.match(item.Name, "^Sleeve_%d+$") and item.Enabled ~= true then
					problem(`{label}: {item.Name} is not Enabled`)
				end
			end
		end
		-- Vector3 holds 32-bit floats, so a position matches to 1e-4.
		local function near(position: any, want: { number }): boolean
			return position ~= nil
				and math.abs(position.X - want[1]) < 1e-4
				and math.abs(position.Y - want[2]) < 1e-4
				and math.abs(position.Z - want[3]) < 1e-4
		end
		local function show(position: any): string
			return if position == nil then "nil" else `({position.X}, {position.Y}, {position.Z})`
		end
		local function dressNamed(name: string): { any }
			local found: { any } = {}
			local dress = folder("Dress")
			if dress ~= nil then
				for _, item in dress:GetChildren() do
					if item.Name == name and item:IsA("BasePart") then
						table.insert(found, item)
					end
				end
			end
			return found
		end
		-- The lead's tuning of the dress, as built: every Cap_<x>_<y> part has this material, colour and transparency.
		local function checkCaps(label: string, name: string, material: string, color: { number }, transparency: number)
			local caps = dressNamed(name)
			if #caps ~= 6 then
				problem(`{label}: the Dress has {#caps} {name} parts, expected 6`)
			end
			for _, cap in caps do
				if cap.Material ~= ctx.roblox.Enum.Material[material] then
					problem(`{label}: a {name} part is {tostring(cap.Material)}, expected {material}`)
				elseif not sameColor(cap.Color, color) then
					problem(`{label}: a {name} part is {tostring(cap.Color)}, expected ({table.concat(color, ", ")})`)
				elseif math.abs(cap.Transparency - transparency) > 1e-4 then
					problem(`{label}: a {name} part has Transparency {cap.Transparency}, expected {transparency}`)
				end
			end
		end
		-- The top of crystal (x, y) on the screen, in the GUI space (Camera:WorldToScreenPoint): its highest cap's
		-- top above the tile centre, where FxController starts the burst and the sun-dots. Nil without caps.
		local function crystalScreenPoint(x: number, y: number): any
			local top: number? = nil
			for _, cap in dressNamed(`Cap_{x}_{y}`) do
				local capTop = cap.CFrame.Y + cap.Size.Y / 2
				if top == nil or capTop > top then
					top = capTop
				end
			end
			if top == nil then
				return nil
			end
			local ground = YardRenderer.tileToWorld(plot, x, y)
			return ctx.camera:WorldToScreenPoint(ctx.roblox.Vector3.new(ground.X, top, ground.Z))
		end
		-- Lune hands out a new userdata for the same instance on each read: instances are compared with ==.
		local function same(a: any, b: any): boolean
			local ok, equal = pcall(function(): boolean
				return a == b
			end)
			return ok and equal == true
		end
		local function inside(instance: any, root: any): boolean
			local ok, within = pcall(function(): boolean
				return root ~= nil and instance:IsDescendantOf(root)
			end)
			return ok and within == true
		end

		-- Every tween the client creates from here on, as the engine would run it: Play starts it; Cancel, or a newer
		-- tween playing on one of its properties of the same instance, ends it (TweenService: the initial tween is
		-- cancelled and overwritten). `infinite`: RepeatCount -1.
		type TweenRecord = { instance: any, keys: { string }, infinite: boolean, live: boolean }
		local tweenLog: { TweenRecord } = {}
		local tweenService = ctx.client.env.game:GetService("TweenService")
		local createTween = tweenService.Create
		local function repeatCount(info: any): number
			local ok, count = pcall(function(): any
				if type(info) == "table" and info.args ~= nil then
					return info.args[4]
				end
				return info.RepeatCount
			end)
			return if ok and type(count) == "number" then count else 0
		end
		local function overlaps(a: { string }, b: { string }): boolean
			for _, key in a do
				if table.find(b, key) ~= nil then
					return true
				end
			end
			return false
		end
		tweenService.Create = function(self: any, instance: any, info: any, goal: any): any
			local tween = createTween(self, instance, info, goal)
			local record: TweenRecord =
				{ instance = instance, keys = {}, infinite = repeatCount(info) < 0, live = false }
			for key in goal do
				table.insert(record.keys, key)
			end
			table.insert(tweenLog, record)
			local play, cancel = tween.Play, tween.Cancel
			tween.Play = function(...: any)
				play(...)
				for _, other in tweenLog do
					if
						other ~= record
						and other.live
						and overlaps(other.keys, record.keys)
						and same(other.instance, instance)
					then
						other.live = false
					end
				end
				record.live = true
			end
			tween.Cancel = function(...: any)
				cancel(...)
				record.live = false
			end
			return tween
		end
		local function stopRecordingTweens()
			tweenService.Create = createTween
		end
		-- The infinite tweens made on `instance`, and how many of them are live.
		local function liveLoopsOn(instance: any): (number, number)
			local all, live = 0, 0
			for _, record in tweenLog do
				if record.infinite and same(record.instance, instance) then
					all += 1
					if record.live then
						live += 1
					end
				end
			end
			return all, live
		end

		-- 1. Start both controllers after boot. -----------------------------------------------------------------------
		player:SetAttribute("GlowyardTier", "medium")
		DressController.init()
		DressController.start()
		FxController.init()
		FxController.start()
		-- A second call returns at once.
		DressController.start()
		FxController.start()
		ctx.settle()
		if dressParts() ~= 19 then
			problem(`after start the Dress has {dressParts()} parts, expected 19 (the starter on medium)`)
		end
		if DressController.dress() == nil or DressController.dress() ~= folder("Dress") then
			problem("DressController.dress() is not Plot1.Client.Dress")
		end
		checkSkin("home", Palette.trim, "trim")
		local fx = folder("Fx")
		if fx == nil or fx:FindFirstChild("DressRoot") == nil then
			problem("Plot1.Client.Fx has no DressRoot")
		end
		checkSleeve("starter", 1)
		-- The starter crystal is unlit: its caps are the faint tint mix(dull, beam, 0.2), Glass at 0.25.
		checkCaps("starter", "Cap_3_5", "Glass", Palette.mix(Palette.dull, Palette.beam, 0.2), 0.25)
		if #FxController.lastEvents() ~= 0 then
			problem(`FxController.start() played events: {kinds()}`)
		end
		-- The Fx overlay as the engine lays out a full-screen ScreenGui on a phone with a cutout (Lune has no layout:
		-- the check writes the two read-only properties the engine would compute).
		local fxOverlay = ctx.playerGui and ctx.playerGui:FindFirstChild("Fx")
		local overlayCorner: any, overlaySize: any = nil, nil
		local okInset = pcall(function()
			local viewport = ctx.Standin.VIEWPORT
			overlayCorner = ctx.roblox.Vector2.new(-INSET_LEFT, -INSET_TOP)
			overlaySize =
				ctx.roblox.Vector2.new(viewport[1] + INSET_LEFT + INSET_RIGHT, viewport[2] + INSET_TOP + INSET_BOTTOM)
			fxOverlay.AbsolutePosition = overlayCorner
			fxOverlay.AbsoluteSize = overlaySize
		end)
		if not okInset then
			problem("could not give the Fx overlay an inset AbsolutePosition and AbsoluteSize")
		end

		-- 2. The first mirror. ------------------------------------------------------------------------------------------
		-- Each sun-dot's Position as it is made (Kit.new), before any Heartbeat moves it, and the lit crystal's
		-- projected top at that moment.
		local dotStarts: { { position: any, expected: any } } = {}
		local kitNew = Kit.new
		Kit.new = function(className: string, ...: any): any
			local made = kitNew(className, ...)
			pcall(function()
				if made.Name == "Dot" then
					table.insert(dotStarts, { position = made.Position, expected = crystalScreenPoint(3, 5) })
				end
			end)
			return made
		end
		local emittedBefore = world.emitted
		local soundsFrom = os.clock()
		world.fireRenderStep()
		ctx.press(3, 3)
		ctx.release(3, 3)
		-- ctx.tap, with a look between the release and its settle: the release redrew the yard at once (an
		-- optimistic place), and the second bar waits for the regrowing head.
		local beam = folder("Beam")
		local second = if beam ~= nil then beam:FindFirstChild("Beam_2") else nil
		if second == nil then
			problem("the release did not redraw the beam with a second bar")
		elseif second.LocalTransparencyModifier ~= 1 then
			problem(
				`at the release Beam_2 has LocalTransparencyModifier {second.LocalTransparencyModifier}, expected 1`
			)
		end
		local heldSleeve = DressController.sleeve(2)
		if heldSleeve ~= nil and heldSleeve.Enabled then
			problem("at the release Sleeve_2 already shows")
		end
		-- The rest of ctx.tap.
		ctx.settle()
		ctx.beat()
		local tapped = os.clock()
		local beadsSeen = 0
		local ringsSeen = 0
		while os.clock() - tapped < WAIT_SECONDS do
			world.fireHeartbeat()
			task.wait(0.03)
			local beads, rings = 0, 0
			for _, item in ctx.descendants(folder("Fx")) do
				if item.Name == "Bead" then
					beads += 1
				elseif item.Name == "IgniteRing" then
					rings += 1
				end
			end
			beadsSeen = math.max(beadsSeen, beads)
			ringsSeen = math.max(ringsSeen, rings)
		end
		ctx.beat()
		Kit.new = kitNew

		-- The sun-dots start on their crystal, in the overlay's own space: the dot's centre (Position over the
		-- overlay's AbsoluteSize, from its AbsolutePosition) is the crystal top's WorldToScreenPoint.
		if #dotStarts ~= DOTS_PER_CRYSTAL then
			problem(`{#dotStarts} sun-dots flew for the one newly lit crystal, expected {DOTS_PER_CRYSTAL}`)
		end
		if okInset then
			local worst, worstText = -1, ""
			for index, start in dotStarts do
				local position, expected = start.position, start.expected
				if expected == nil then
					worst, worstText = math.huge, `sun-dot {index}: the lit crystal (3, 5) has no caps to project`
					break
				end
				local px = overlayCorner.X + position.X.Scale * overlaySize.X + position.X.Offset
				local py = overlayCorner.Y + position.Y.Scale * overlaySize.Y + position.Y.Offset
				local off = math.max(math.abs(px - expected.X), math.abs(py - expected.Y))
				if off > worst then
					worst = off
					worstText =
						`sun-dot {index} starts at ({math.round(px)}, {math.round(py)}) px, {math.round(off)} px from its crystal's projected point ({math.round(
							expected.X
						)}, {math.round(expected.Y)}), on an overlay at ({-INSET_LEFT}, {-INSET_TOP})`
				end
			end
			if worst > DOT_SLACK then
				problem(worstText)
			end
		end
		-- Which projection the start comes from. In the engine Camera:WorldToScreenPoint counts the top bar (the GUI
		-- space of AbsolutePosition) and WorldToViewportPoint does not, so a start taken from WorldToViewportPoint
		-- would sit one top bar low. The stand-in's two are one projection with no inset, and Lune 0.10 refuses to
		-- implement a Camera method twice, so the dots above cannot tell them apart: the check reads the source
		-- FxController runs instead. In sunDots (comments left out), WorldToScreenPoint is called, and
		-- WorldToViewportPoint is not called before the last read of the overlay's AbsolutePosition or AbsoluteSize
		-- (the ViewportSize fallback after them may use it).
		local fxSource: string? = nil
		pcall(function()
			local module =
				ctx.dataModel:GetService("StarterPlayer").StarterPlayerScripts.Client.Controllers.FxController
			if type(module.Source) == "string" then
				fxSource = module.Source
			end
		end)
		local function projectionProblem(source: string?): string?
			if source == nil then
				return "could not read FxController's source"
			end
			local code = string.gsub(source, "%-%-[^\n]*", "")
			local first = string.find(code, "local function sunDots(", 1, true)
			if first == nil then
				return "FxController has no local function sunDots"
			end
			local last = string.find(code, "\nend\n", first, true)
			local body = string.sub(code, first, last or #code)
			if string.find(body, ":WorldToScreenPoint(", 1, true) == nil then
				return "FxController's sunDots never calls Camera:WorldToScreenPoint"
			end
			local lastRead: number? = nil
			local from = 1
			while true do
				local at = string.find(body, ".Absolute", from, true)
				if at == nil then
					break
				end
				lastRead = at
				from = at + 1
			end
			if lastRead == nil then
				return "FxController's sunDots never reads the overlay's AbsolutePosition or AbsoluteSize"
			end
			local viewport = string.find(body, ":WorldToViewportPoint(", 1, true)
			if viewport ~= nil and viewport < lastRead then
				return "FxController's sunDots calls Camera:WorldToViewportPoint before it reads the overlay's AbsolutePosition and AbsoluteSize: the start would sit one top bar low in the engine (WorldToScreenPoint counts the GUI inset)"
			end
			return nil
		end
		local projectionText = projectionProblem(fxSource)
		if projectionText ~= nil then
			problem(projectionText)
		end

		if dressParts() ~= 23 then
			problem(`after the mirror the Dress has {dressParts()} parts, expected 23`)
		end
		checkSleeve("mirror", 1)
		checkSleeve("mirror", 2)
		checkSleevesShow("after the regrow")
		local list = kinds()
		if not hasKind("placed") or not hasKind("lit") then
			problem(`FxController.lastEvents() is {list}, expected placed and lit`)
		end
		if world.emitted - emittedBefore < 16 then
			problem(`the mirror emitted {world.emitted - emittedBefore} particles, expected at least 16`)
		end
		local keys = soundsSince(soundsFrom)
		for _, key in { "place", "lit", "coins" } do
			if not keys[key] then
				problem(`Kit.soundLog() has no {key} after the mirror`)
			end
		end
		local bars = 0
		for _, item in ctx.descendants(folder("Beam")) do
			if item:IsA("BasePart") and string.match(item.Name, "^Beam_%d+$") then
				bars += 1
				if item.LocalTransparencyModifier ~= 0 then
					problem(`{item.Name} ends with LocalTransparencyModifier {item.LocalTransparencyModifier}`)
				end
			end
		end
		if bars ~= 2 then
			problem(`Client.Beam has {bars} Beam_n bars, expected 2`)
		end
		if ringsSeen < 1 or ringsSeen > 8 then
			problem(`{ringsSeen} IgniteRings at once, expected 1 to 8`)
		end
		if beadsSeen < 1 or beadsSeen > 2 then
			problem(`{beadsSeen} Beads at once, expected 1 or 2 on medium`)
		end
		for _, item in ctx.descendants(folder("Fx")) do
			if item.Name == "IgniteRing" then
				problem("an IgniteRing is left after 1.3 s")
			end
		end
		local overlay = ctx.playerGui and ctx.playerGui:FindFirstChild("Fx")
		if overlay == nil or not overlay:IsA("ScreenGui") then
			problem("PlayerGui has no Fx overlay")
		else
			for _, item in overlay:GetDescendants() do
				if item.Name == "Dot" then
					problem("a sun-dot is left after 1.3 s")
					break
				end
			end
			for _, text in ctx.pixelSized(overlay) do
				problem(`pixel-sized in the Fx overlay: {text}`)
			end
		end
		local emitter = fx and fx:FindFirstChild("FxEmitter")
		if emitter == nil or emitter:FindFirstChild("Burst") == nil then
			problem("Plot1.Client.Fx has no FxEmitter with its Burst")
		end
		local dress = folder("Dress")
		local core = dress and dress:FindFirstChild("Core_3_5")
		local light = core and core:FindFirstChildOfClass("PointLight")
		if core == nil or core:FindFirstChild("Motes") == nil then
			problem("the lit crystal's Core has no Motes")
		end
		if light == nil or math.abs(light.Brightness - 1) > 1e-6 then
			problem(
				`the lit Core's light is at {light and light.Brightness}, expected its breathing rest 1 after the pulse`
			)
		end
		-- The lit crystal's caps are Neon mix(tier, beam, 0.55); the mirror's glint is 0.5 thick at transparency 0.2.
		checkCaps("mirror", "Cap_3_5", "Neon", Palette.mix(Palette.tier(1), Palette.beam, 0.55), 0)
		local glints = dressNamed("MirrorGlint_3_3")
		local glint = glints[1]
		if #glints ~= 1 then
			problem(`after the mirror the Dress has {#glints} MirrorGlint_3_3 parts, expected 1`)
		elseif not near(glint.Size, { 0.3, 2.8, 0.5 }) then
			problem(`MirrorGlint_3_3 is {show(glint.Size)}, expected (0.3, 2.8, 0.5)`)
		elseif math.abs(glint.Transparency - 0.2) > 1e-4 or glint.Material ~= ctx.roblox.Enum.Material.Neon then
			problem(
				`MirrorGlint_3_3 is {tostring(glint.Material)} at Transparency {glint.Transparency}, expected Neon at 0.2`
			)
		end
		local session = SessionController.session()
		if session == nil then
			problem("no mirror session")
		else
			local lune = Game.open(TableUtil.deepCopy(session.data))
			local size = lune.data.yardSize
			local wantPieces = #YardBlueprint.pieces(size, lune.terrain, lune.pieces, lune.result).parts
			local wantBeam = #YardBlueprint.beam(lune.result).parts
			local seenPieces, seenBeam = partsIn(folder("Pieces")), partsIn(folder("Beam"))
			if seenPieces ~= wantPieces or seenBeam ~= wantBeam then
				problem(
					`Client.Pieces and Client.Beam hold {seenPieces} and {seenBeam} parts, Lune's YardBlueprint {wantPieces} and {wantBeam}`
				)
			end
			-- The two sleeves meet at the mirror as Lune's YardDress.sleeveEnds places them (the corner covered once).
			local widths: { [number]: number } = {}
			for _, spec in YardBlueprint.beam(lune.result).parts do
				local index = tonumber(string.match(spec.name or "", "^Beam_(%d+)$"))
				if index ~= nil then
					widths[index] = 4 * math.min(spec.size[1], spec.size[2], spec.size[3])
				end
			end
			local ends = YardDress.sleeveEnds(YardDress.beamPath(lune.result), widths)
			local sleeveOne, sleeveTwo = DressController.sleeve(1), DressController.sleeve(2)
			local elbowOut = sleeveOne and sleeveOne.Attachment1 and sleeveOne.Attachment1.Position
			local elbowIn = sleeveTwo and sleeveTwo.Attachment0 and sleeveTwo.Attachment0.Position
			if ends[1] == nil or ends[2] == nil then
				problem("Lune's YardDress.sleeveEnds has no ends for bars 1 and 2")
			elseif not near(elbowOut, ends[1].b) or not near(elbowIn, ends[2].a) then
				problem(
					`at the mirror Sleeve_1 ends at {show(elbowOut)} and Sleeve_2 starts at {show(elbowIn)}, YardDress.sleeveEnds puts them at ({table.concat(
						ends[1].b,
						", "
					)}) and ({table.concat(ends[2].a, ", ")})`
				)
			end
			note(
				`mirror: dress 23, events {list}, emitted {world.emitted - emittedBefore}, beads {beadsSeen}, rings {ringsSeen}, pieces {seenPieces} beam {seenBeam}`
			)
		end

		-- 3. Low tier, as the governor steps down. -------------------------------------------------------------------
		-- The pulse has handed the lit Core's light back to its breathing: the Dress's own loop and the renewed one
		-- were made on it, and one is live.
		local medium = folder("Dress")
		local made, live = liveLoopsOn(light)
		if light == nil or made < 2 or live ~= 1 then
			problem(
				`before the tier change the lit Core's light has {made} infinite tweens ({live} live), expected its breathing renewed after the pulse (2 or more, 1 live)`
			)
		end
		-- SceneController.setTier writes the attribute (tierChanged fires at once); DressController's 1 Hz poll
		-- rebuilds the Dress up to a second later.
		SceneController.setTier("low", "p2_dress")
		local stepped = os.clock()
		while same(folder("Dress"), medium) and os.clock() - stepped < POLL_WAIT do
			world.fireHeartbeat()
			task.wait(0.05)
		end
		if same(folder("Dress"), medium) then
			problem(`the poll did not rebuild the Dress within {POLL_WAIT} s of setTier("low")`)
		end
		local rebuilt = os.clock()
		while os.clock() - rebuilt < SETTLE_AFTER_REBUILD do
			world.fireHeartbeat()
			task.wait(0.05)
		end
		-- No infinite tween outlives its instance; the Dress's live ones (and any left on a destroyed instance) stay
		-- within section 6's cap.
		local lowDress = folder("Dress")
		local gone: { string } = {}
		local owned = 0
		for _, record in tweenLog do
			if not (record.infinite and record.live) then
				continue
			end
			if not inside(record.instance, ctx.dataModel) then
				table.insert(gone, table.concat(record.keys, "+"))
				owned += 1
			elseif inside(record.instance, lowDress) then
				owned += 1
			end
		end
		if #gone > 0 then
			problem(
				`after the poll's rebuild on low, {#gone} infinite tweens are still live on destroyed instances ({table.concat(
					gone,
					", "
				)})`
			)
		end
		local litCount = 0
		local lowSession = SessionController.session()
		if lowSession ~= nil then
			for key in lowSession.result.pay do
				local piece = lowSession.pieces[key]
				if piece ~= nil and piece.kind == "crystal" then
					litCount += 1
				end
			end
		end
		local glintCount = 0
		if lowDress ~= nil then
			for _, item in lowDress:GetChildren() do
				if string.match(item.Name, "^MirrorGlint_") then
					glintCount += 1
				end
			end
		end
		local coronaCount = if lowDress ~= nil and lowDress:FindFirstChild("Corona") ~= nil then 1 else 0
		local cap = 2 * litCount + glintCount + coronaCount
		if owned > cap then
			problem(
				`after the poll's rebuild on low, {owned} infinite tweens are live on the Dress or destroyed instances, over the cap {cap} (2 x {litCount} lit, {glintCount} glints, {coronaCount} Corona)`
			)
		end
		stopRecordingTweens()
		note(`low: {owned} live infinite tweens on the Dress (cap {cap}), {#gone} on destroyed instances`)
		if dressParts() ~= 22 then
			problem(`on low the Dress has {dressParts()} parts, expected 22`)
		end
		if sleeves() ~= 0 or DressController.sleeve(1) ~= nil then
			problem(`on low there are {sleeves()} sleeves, expected none`)
		end
		-- refresh() rebuilds at once, at the tier the attribute names.
		DressController.refresh()
		if dressParts() ~= 22 then
			problem(`after refresh() on low the Dress has {dressParts()} parts, expected 22`)
		end

		-- 4. A round, as dryrun_round1 starts one, then Done and Home. -----------------------------------------------
		local function button(name: string): any
			for _, item in ctx.descendants(ctx.playerGui) do
				if item.Name == name and item:IsA("GuiButton") then
					return item
				end
			end
			return nil
		end
		local play, done, home = button("Play"), button("Done"), button("Home")
		if play == nil or done == nil or home == nil then
			problem("no Play, Done or Home button to start and end a round")
			return
		end
		local homeBase = plot:FindFirstChild("Base")
		ctx.skip(40)
		ctx.beat()
		world.activate(play)
		ctx.settle()
		ctx.beat()
		if RoundController.mode() ~= "round" then
			problem(`after Play the mode is {RoundController.mode()}`)
		else
			if plot:FindFirstChild("Base") == homeBase then
				note("the Base was not rebuilt for the round")
			end
			checkSkin("round", Palette.arena, "arena")
			if kinds() ~= "swap" then
				problem(`entering the round gave events {kinds()}, expected swap alone`)
			end
		end
		world.activate(done)
		ctx.settle()
		ctx.beat()
		world.activate(home)
		ctx.settle()
		ctx.beat()
		if RoundController.mode() ~= "home" then
			problem(`after Home the mode is {RoundController.mode()}`)
		else
			checkSkin("home again", Palette.trim, "trim")
			if kinds() ~= "swap" then
				problem(`coming home gave events {kinds()}, expected swap alone`)
			end
			-- The first edit after the round celebrates as any edit does (the home drawing came before
			-- modeChanged(home), so its snapshot was stamped "round" until the mode arrived): a tap flips the mirror.
			local flipFrom = os.clock()
			ctx.tap(3, 3)
			if not hasKind("flipped") or hasKind("swap") then
				problem(`the first edit at home after the round gave events {kinds()}, expected flipped and no swap`)
			end
			if not soundsSince(flipFrom).flip then
				problem("Kit.soundLog() has no flip after the first edit at home after the round")
			end
			note(`first edit at home after the round: events {kinds()}`)
		end
	end,
}
