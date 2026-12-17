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
--   Lune's YardBlueprint counts.
--   GlowyardTier "low" and refresh(): 22 dress parts and no sleeves.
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
		local SessionController = ctx.clientModule("Controllers.SessionController")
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

		-- 2. The first mirror. ------------------------------------------------------------------------------------------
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

		-- 3. Low tier. ----------------------------------------------------------------------------------------------------
		player:SetAttribute("GlowyardTier", "low")
		DressController.refresh()
		if dressParts() ~= 22 then
			problem(`on low the Dress has {dressParts()} parts, expected 22`)
		end
		if sleeves() ~= 0 or DressController.sleeve(1) ~= nil then
			problem(`on low there are {sleeves()} sleeves, expected none`)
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
