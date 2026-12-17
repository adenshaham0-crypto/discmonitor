--!strict
-- Polish check p1_scene (build/polish/spec.md 7.1, P1), on a booted world: SceneController's light, post stack,
-- scenery and tiers under the stand-in, which is a touch device with SavedQualityLevel 0, so the starting tier is
-- medium. Before integration Main.client does not start SceneController, so this check calls init and start itself
-- (both idempotent, so the same steps pass once Main starts it).
--   * after init and start: the Lighting values of section 2.2, the three named effects with the medium values (Bloom
--     24 and an Atmosphere), no Sky, DepthOfField or SunRays, and ClockTime, Ambient and GlobalShadows unchanged;
--     OutdoorAmbient, LightingStyle and PrioritizeLightingQuality are as build/game.rbxl has them (12.2 R5: the client
--     writes no OutdoorAmbient), and the place has LightingStyle Realistic and PrioritizeLightingQuality true;
--   * Plot1.Client.Scenery has 64 parts, none of them CanQuery, CanCollide or CastShadow, the sea's top 40 studs under
--     the plot, and a Drift ParticleEmitter with section 2.3's values at rate 3; the attribute GlowyardTier is
--     "medium"; exactly one `[Glowyard] SCENE tier=medium why=initial fps=0 scenery=64 lighting=Realistic/true` line;
--   * at every tier, the lead's scenery tuning after pass 1 holds in the built world: the Underglow is 2·side across,
--     no Glint lies in the island's column (|x - cx| < 0.85·side), and the two IsletLamps stand on islets 5 and 6
--     (medium and high) or, on low's 4 islets, on islets 1 and 2;
--   * a second init and start change nothing; a fake Base rebuild (ToyWorld.rebuildBase, then the session's changed and
--     plotChanged signals) neither duplicates nor rebuilds the Scenery;
--   * setTier("low", "check"): 36 parts, no Atmosphere, Bloom Size 18, no Drift, the attribute "low", tierChanged fired
--     and one `SCENE tier=low why=check` line;
--   * a round started as dryrun_round1 starts one (a tap on 3,3, 40 s skipped, a beat, Play): timed from modeChanged,
--     the grade's TintColor is still gradeTint 0.5 s in and gradeTintRound 0.7 s in (only the Kit.tween guard moves
--     it: the stand-in's tweens do nothing), and the same back to gradeTint after Home; the Base rebuilds of round
--     entry and exit leave exactly one Scenery;
--   * setTier("high", "check"): 84 parts, Bloom 32, an Atmosphere and a Drift emitter at rate 6;
--   * Scenery is never duplicated (one in Plot1.Client, none anywhere else), every SCENE line has the form of 4.7 as
--     12.2 amends it (`... scenery=<n> lighting=<style>/<hq>`) and, on this place, ends `lighting=Realistic/true`, and
--     nothing else is printed as an error (the runner checks world.errors).
-- Last, it renders tools/scenes/scenery.luau through tools/preview.luau to build/polish/scenery.png (not committed),
-- the view of the spec's command (yaw 0, pitch 75), for a visual look.

local fs = require("@lune/fs")
local process = require("@lune/process")
local task = require("@lune/task")

local EPS = 1e-4
local COLOR_EPS = 1e-3
-- The grade's tint, timed from modeChanged (section 2.2: 0.6 s; Kit.tween's guard assigns it at 0.6 + restGuard 0.05):
-- still the old tint at TINT_EARLY, the new one at TINT_LATE. A tween of 0.45 s or less, or over 0.65 s, fails.
local TINT_EARLY = 0.5
local TINT_LATE = 0.7
-- The SCENE line of 4.7 as 12.2 amends it; the lighting field is a style name or '?', then true, false or '?'.
local SCENE_LINE =
	"^client: WARN %[Glowyard%] SCENE tier=(%a+) why=(%S+) fps=(%d+%.?%d*) scenery=(%d+) lighting=([%a%?]+)/([%a%?]+)$"
-- The lighting field on this place: default.project.json sets LightingStyle Realistic and PrioritizeLightingQuality.
local LIGHTING_FIELD = "lighting=Realistic/true"
local PREVIEW_OUT = "build/polish/scenery.png"
-- The lead's tuning after pass 1: the underglow's diameter and the glints' column, as shares of the side, and the
-- islets that carry the two lamps on each tier.
local UNDERGLOW_SPAN = 2.0
local GLINT_COLUMN = 0.85
local LAMP_ISLETS: { [string]: { number } } = { low = { 1, 2 }, medium = { 5, 6 }, high = { 5, 6 } }

return {
	name = "p1_scene",
	run = function(ctx: any)
		local problem = ctx.problem
		local note = ctx.note
		local world = ctx.world
		local plot = ctx.plot
		local lighting = ctx.dataModel:GetService("Lighting")
		local workspace = ctx.dataModel:GetService("Workspace")

		local Palette = ctx.sharedModule("Config.Palette")
		local PlotGrid = ctx.sharedModule("World.PlotGrid")
		local Quality = ctx.sharedModule("Logic.Quality")
		local Scenery = ctx.sharedModule("World.Scenery")
		local YardBlueprint = ctx.sharedModule("World.YardBlueprint")
		local YardGen = ctx.sharedModule("Logic.YardGen")
		local Theme = ctx.clientModule("UI.Theme")
		local RoundController = ctx.clientModule("Controllers.RoundController")
		local SessionController = ctx.clientModule("Controllers.SessionController")
		local SceneController = ctx.clientModule("Controllers.SceneController")

		local function near(value: any, want: number): boolean
			return type(value) == "number" and math.abs(value - want) <= EPS
		end
		local function sameColor(value: any, want: any): boolean
			return typeof(value) == "Color3"
				and math.abs(value.R - want.R) <= COLOR_EPS
				and math.abs(value.G - want.G) <= COLOR_EPS
				and math.abs(value.B - want.B) <= COLOR_EPS
		end
		local function show(value: any): string
			if typeof(value) == "Color3" then
				return string.format("(%.3f, %.3f, %.3f)", value.R, value.G, value.B)
			end
			return tostring(value)
		end
		local function sceneLines(): { string }
			return ctx.linesWith("[Glowyard] SCENE ")
		end

		-- 0. The frozen API of section 4.6. ------------------------------------------------------------------------
		for _, name in { "init", "start", "tier", "scenery", "setTier" } do
			if type(SceneController[name]) ~= "function" then
				problem(`SceneController.{name} is not a function`)
			end
		end
		local signal = SceneController.tierChanged
		if type(signal) ~= "table" or type(signal.connect) ~= "function" then
			problem("SceneController.tierChanged is not a Signal")
			return
		end
		local fired: { string } = {}
		-- Retyped after the guard: the refinement above leaves an error type in the union.
		local tierChanged: any = signal
		tierChanged:connect(function(tier: string)
			table.insert(fired, tier)
		end)
		-- When each mode last began (os.clock, the clock Kit.tween's guard runs on): the tint is timed from there.
		local modeAt: { [string]: number } = {}
		RoundController.modeChanged:connect(function(mode: string)
			modeAt[mode] = os.clock()
		end)

		if plot == nil then
			problem("no Plot1 after boot")
			return
		end
		local clockBefore, ambientBefore, shadowsBefore = lighting.ClockTime, lighting.Ambient, lighting.GlobalShadows

		-- The checks run after every step. -------------------------------------------------------------------------
		local function sceneries(): { any }
			local found: { any } = {}
			for _, item in workspace:GetDescendants() do
				if item.Name == "Scenery" then
					table.insert(found, item)
				end
			end
			return found
		end

		-- The lead's tuning, in the world: the Underglow's diameter, the glints out of the island's column, and which
		-- islets the lamps stand on (by their section 2.3 spot on the island side of the top: (px - 0.3R, py + 1.1u,
		-- pz - 0.2R) on a right-hand islet, the mirror on a left-hand one). Plot1 sits unturned
		-- at PlotGrid.origin(1), so a plot-local spot plus that origin is its world position.
		local function checkTuning(model: any, tier: string, step: string)
			local session = SessionController.session()
			local size = if session ~= nil then session.data.yardSize else 5
			local ox, oy, oz = PlotGrid.origin(1)
			local cx, cz, side = YardBlueprint.slab(size)
			local u = side / 39
			local glints = 0
			-- The islet each lamp stands on, 0 for none.
			local lit: { number } = {}
			for _, item in model:GetDescendants() do
				if not item:IsA("BasePart") then
					continue
				end
				local at = item.CFrame.Position
				if item.Name == "Underglow" then
					local want = UNDERGLOW_SPAN * side
					if not near(item.Size.Y, want) or not near(item.Size.Z, want) then
						problem(`{step}: the Underglow is {item.Size.Y} across, expected {want} (2·side)`)
					end
				elseif item.Name == "Glint" then
					if math.abs(at.X - (ox + cx)) < GLINT_COLUMN * side - EPS then
						glints += 1
					end
				elseif item.Name == "IsletLamp" then
					local which = 0
					for index, row in Scenery.ISLETS do
						local r = row.r * u
						local inward = if row.fx < 0 then -1 else 1
						if
							near(at.X, ox + cx + row.fx * side - inward * 0.3 * r)
							and near(at.Y, oy + row.y * u + 1.1 * u)
							and near(at.Z, oz + cz + row.fz * side - inward * 0.2 * r)
						then
							which = index
						end
					end
					table.insert(lit, which)
				end
			end
			if glints > 0 then
				problem(`{step}: {glints} Glints in the island's column (|x - cx| < {GLINT_COLUMN}·side)`)
			end
			table.sort(lit)
			local got, want = table.concat(lit, ", "), table.concat(LAMP_ISLETS[tier], ", ")
			if got ~= want then
				problem(`{step}: the IsletLamps stand on islets {got}, expected {want} on {tier}`)
			end
		end

		-- Exactly one Scenery, in Plot1.Client, built for `tier`. Returns it.
		local function checkScenery(tier: string, step: string): any
			local all = sceneries()
			local client = plot:FindFirstChild("Client")
			local model = client and client:FindFirstChild("Scenery")
			if #all ~= 1 or model == nil or all[1] ~= model then
				problem(`{step}: {#all} Scenery models in the workspace, expected one in Plot1.Client`)
				return model
			end
			if not model:IsA("Model") then
				problem(`{step}: Plot1.Client.Scenery is a {model.ClassName}, not a Model`)
			end
			local params = Quality.PARAMS[tier]
			local want = Scenery.count(params)
			local parts, queried = 0, 0
			for _, item in model:GetDescendants() do
				if item:IsA("BasePart") then
					parts += 1
					if item.CanQuery or item.CanCollide or item.CastShadow then
						queried += 1
					end
				end
			end
			if parts ~= want then
				problem(`{step}: Scenery has {parts} parts, expected {want} on {tier}`)
			end
			if queried > 0 then
				problem(`{step}: {queried} Scenery parts have CanQuery, CanCollide or CastShadow on`)
			end
			if SceneController.scenery() ~= model then
				problem(`{step}: SceneController.scenery() is not Plot1.Client.Scenery`)
			end
			checkTuning(model, tier, step)
			if SceneController.tier() ~= tier then
				problem(`{step}: SceneController.tier() is {tostring(SceneController.tier())}, expected {tier}`)
			end
			if ctx.player:GetAttribute("GlowyardTier") ~= tier then
				problem(`{step}: the GlowyardTier attribute is {tostring(ctx.player:GetAttribute("GlowyardTier"))}`)
			end
			local drift = model:FindFirstChild("Drift")
			if params.drift > 0 then
				local emitter = drift and drift:FindFirstChildWhichIsA("ParticleEmitter")
				if emitter == nil then
					problem(`{step}: no Drift ParticleEmitter on {tier}`)
				elseif
					not near(emitter.Rate, params.drift)
					or not near(emitter.Drag, 0.5)
					or not near(emitter.LightEmission, 1)
					or not near(emitter.LightInfluence, 0)
					or emitter.Shape ~= ctx.roblox.Enum.ParticleEmitterShape.Box
					or emitter.ShapeStyle ~= ctx.roblox.Enum.ParticleEmitterShapeStyle.Volume
					or not near(emitter.Lifetime.Min, 6)
					or not near(emitter.Lifetime.Max, 9)
					or not near(emitter.Speed.Min, 0.4)
					or not near(emitter.Speed.Max, 1.0)
				then
					problem(`{step}: the Drift emitter is not section 2.3's (Rate {show(emitter.Rate)})`)
				end
				if not near(emitter.SpreadAngle.X, 180) or not near(emitter.SpreadAngle.Y, 180) then
					problem(
						`{step}: the Drift emitter's SpreadAngle is {tostring(emitter.SpreadAngle)}, expected 180, 180`
					)
				end
				for _, curve in
					{
						{ name = "Size", want = { { 0, 0 }, { 0.2, 0.22 }, { 0.8, 0.22 }, { 1, 0 } } },
						{ name = "Transparency", want = { { 0, 1 }, { 0.2, 0.2 }, { 0.8, 0.2 }, { 1, 1 } } },
					}
				do
					local keys = emitter[curve.name].Keypoints
					local same = #keys == #curve.want
					for index, point in curve.want do
						local key = keys[index]
						same = same and key ~= nil and near(key.Time, point[1]) and near(key.Value, point[2])
					end
					if not same then
						problem(`{step}: the Drift emitter's {curve.name} is not section 2.3's`)
					end
				end
				local colors = emitter.Color.Keypoints
				if
					#colors ~= 2
					or not near(colors[1].Time, 0)
					or not sameColor(colors[1].Value, Theme.rgb(Palette.glint))
					or not near(colors[2].Time, 1)
					or not sameColor(colors[2].Value, Theme.rgb(Palette.beam))
				then
					problem(`{step}: the Drift emitter's Color is not glint -> beam`)
				end
			elseif drift ~= nil then
				problem(`{step}: a Drift part on {tier}, which has no drift`)
			end
			return model
		end

		local function child(name: string, className: string): any
			local found = lighting:FindFirstChild(name)
			if found ~= nil and not found:IsA(className) then
				problem(`Lighting.{name} is a {found.ClassName}, not a {className}`)
				return nil
			end
			return found
		end

		local function checkPost(tier: string, step: string)
			local params = Quality.PARAMS[tier]
			for _, name in { "GlowyardBloom", "GlowyardGrade", "GlowyardAtmosphere" } do
				local count = 0
				for _, item in lighting:GetChildren() do
					if item.Name == name then
						count += 1
					end
				end
				if count > 1 then
					problem(`{step}: {count} Lighting children named {name}`)
				end
			end
			local bloom = child("GlowyardBloom", "BloomEffect")
			if bloom == nil then
				problem(`{step}: no GlowyardBloom`)
			elseif
				not near(bloom.Intensity, 1)
				or not near(bloom.Threshold, 0.9)
				or not near(bloom.Size, params.bloomSize)
			then
				problem(
					`{step}: GlowyardBloom Intensity {bloom.Intensity} Threshold {bloom.Threshold} Size {bloom.Size}, expected 1, 0.9, {params.bloomSize}`
				)
			end
			local grade = child("GlowyardGrade", "ColorCorrectionEffect")
			if grade == nil then
				problem(`{step}: no GlowyardGrade`)
			elseif
				not near(grade.Brightness, -0.03)
				or not near(grade.Contrast, 0.16)
				or not near(grade.Saturation, 0.12)
			then
				problem(
					`{step}: GlowyardGrade Brightness {grade.Brightness} Contrast {grade.Contrast} Saturation {grade.Saturation}`
				)
			end
			local atmosphere = child("GlowyardAtmosphere", "Atmosphere")
			if params.atmosphere then
				if atmosphere == nil then
					problem(`{step}: no GlowyardAtmosphere on {tier}`)
				elseif
					not near(atmosphere.Density, 0.36)
					or not near(atmosphere.Offset, 0)
					or not sameColor(atmosphere.Color, Theme.rgb(Palette.haze))
					or not sameColor(atmosphere.Decay, Theme.rgb(Palette.hazeDecay))
					or not near(atmosphere.Glare, 0)
					or not near(atmosphere.Haze, 1.4)
				then
					problem(`{step}: GlowyardAtmosphere is not section 2.2's (Density {atmosphere.Density})`)
				end
			elseif atmosphere ~= nil then
				problem(`{step}: a GlowyardAtmosphere on {tier}`)
			end
			for _, className in { "Sky", "DepthOfFieldEffect", "SunRaysEffect" } do
				if lighting:FindFirstChildWhichIsA(className) ~= nil then
					problem(`{step}: Lighting has a {className}`)
				end
			end
		end

		local function checkTriad(step: string)
			local ambient = lighting.Ambient
			if lighting.ClockTime ~= clockBefore or not near(lighting.ClockTime, 0) then
				problem(`{step}: ClockTime is {lighting.ClockTime}`)
			end
			if
				ambient ~= ambientBefore
				or not near(ambient.R, 0.6)
				or not near(ambient.G, 0.6)
				or not near(ambient.B, 0.75)
			then
				problem(`{step}: Ambient is {show(ambient)}`)
			end
			if lighting.GlobalShadows ~= shadowsBefore or lighting.GlobalShadows ~= false then
				problem(`{step}: GlobalShadows is {tostring(lighting.GlobalShadows)}`)
			end
		end

		local function checkLines(step: string)
			for _, line in sceneLines() do
				local tier, _, _, _, style, hq = string.match(line, SCENE_LINE)
				if tier == nil then
					problem(`{step}: a SCENE line not of the section 4.7 form (as 12.2 amends it): {line}`)
				elseif `lighting={style}/{hq}` ~= LIGHTING_FIELD then
					problem(`{step}: a SCENE line's lighting field is not {LIGHTING_FIELD}: {line}`)
				end
			end
		end

		local function gradeTint(): any
			local grade = lighting:FindFirstChild("GlowyardGrade")
			return if grade ~= nil then grade.TintColor else nil
		end

		-- 1. init and start. -----------------------------------------------------------------------------------------
		SceneController.init()
		SceneController.start()
		ctx.settle()
		ctx.beat()

		checkTriad("after init")
		local lightingWant: { { any } } = {
			{ "Brightness", 1.5 },
			{ "EnvironmentDiffuseScale", 0.3 },
			{ "EnvironmentSpecularScale", 0.8 },
			{ "ExposureCompensation", 0.1 },
		}
		for _, entry in lightingWant do
			if not near(lighting[entry[1]], entry[2]) then
				problem(`Lighting.{entry[1]} is {lighting[entry[1]]}, expected {entry[2]}`)
			end
		end
		-- What the place file says, read fresh: the client never writes these (12.2 R5 and the lighting hardening).
		local placeLighting = ctx.roblox.deserializePlace(fs.readFile("build/game.rbxl")):GetService("Lighting")
		if not sameColor(lighting.OutdoorAmbient, placeLighting.OutdoorAmbient) then
			problem(
				`Lighting.OutdoorAmbient is {show(lighting.OutdoorAmbient)}, expected the place's {show(
					placeLighting.OutdoorAmbient
				)}: the client wrote it`
			)
		end
		if
			lighting.LightingStyle ~= placeLighting.LightingStyle
			or lighting.PrioritizeLightingQuality ~= placeLighting.PrioritizeLightingQuality
		then
			problem(
				`Lighting.LightingStyle {tostring(lighting.LightingStyle)} or PrioritizeLightingQuality {tostring(
					lighting.PrioritizeLightingQuality
				)} is not the place's`
			)
		end
		if
			placeLighting.LightingStyle ~= ctx.roblox.Enum.LightingStyle.Realistic
			or placeLighting.PrioritizeLightingQuality ~= true
		then
			problem(
				`build/game.rbxl has LightingStyle {tostring(placeLighting.LightingStyle)} and PrioritizeLightingQuality {tostring(
					placeLighting.PrioritizeLightingQuality
				)}, expected Realistic and true`
			)
		end
		if not sameColor(lighting.ColorShift_Top, Theme.rgb(Palette.moonShift)) then
			problem(`Lighting.ColorShift_Top is {show(lighting.ColorShift_Top)}, expected moonShift`)
		end
		checkPost("medium", "after init")
		if not sameColor(gradeTint(), Theme.rgb(Palette.gradeTint)) then
			problem(`the grade's TintColor is {show(gradeTint())} at home, expected gradeTint`)
		end

		local first = checkScenery("medium", "after start")
		if first ~= nil then
			local sea = first:FindFirstChild("Sea")
			local _, oy = PlotGrid.origin(1)
			if sea == nil then
				problem("Scenery has no Sea")
			else
				-- Lune has no BasePart.Position; the CFrame holds it.
				local top = sea.CFrame.Position.Y + sea.Size.Y / 2
				if not near(top, oy - Scenery.SEA_DEPTH) or not near(sea.Size.X, 640) then
					problem(`the Sea's top is at {top}, expected {oy - Scenery.SEA_DEPTH}`)
				end
			end
		end
		local initial = ctx.linesWith("[Glowyard] SCENE tier=medium why=initial")
		if #initial ~= 1 then
			problem(`{#initial} SCENE tier=medium why=initial lines, expected 1`)
		elseif
			initial[1] ~= `client: WARN [Glowyard] SCENE tier=medium why=initial fps=0 scenery=64 {LIGHTING_FIELD}`
		then
			problem(`the initial SCENE line is {initial[1]}`)
		end
		if #sceneLines() ~= 1 then
			problem(`{#sceneLines()} SCENE lines after start, expected 1`)
		end
		checkLines("after start")

		-- 2. A second init and start, and a fake Base rebuild: nothing changes. -------------------------------------
		SceneController.init()
		SceneController.start()
		local ToyWorld = ctx.serverModule("Services.ToyWorld")
		ToyWorld.rebuildBase(plot, 5, YardGen.starter())
		SessionController.changed:fire(SessionController.session())
		SessionController.plotChanged:fire(plot)
		ctx.settle()
		ctx.beat()
		local afterRebuild = checkScenery("medium", "after a fake Base rebuild")
		if afterRebuild ~= first then
			problem("a fake Base rebuild or a second start rebuilt the Scenery")
		end
		if #sceneLines() ~= 1 then
			problem(`{#sceneLines()} SCENE lines after a second start and a fake Base rebuild, expected 1`)
		end
		checkTriad("after a fake Base rebuild")

		-- 3. setTier low. ----------------------------------------------------------------------------------------------
		SceneController.setTier("low", "check")
		ctx.settle()
		checkScenery("low", "after setTier low")
		checkPost("low", "after setTier low")
		local lowLines = ctx.linesWith("[Glowyard] SCENE tier=low")
		if #lowLines ~= 1 then
			problem(`{#lowLines} SCENE tier=low lines, expected 1`)
		elseif lowLines[1] ~= `client: WARN [Glowyard] SCENE tier=low why=check fps=0 scenery=36 {LIGHTING_FIELD}` then
			problem(`the setTier SCENE line is {lowLines[1]}`)
		end
		if fired[#fired] ~= "low" then
			problem(`tierChanged gave {tostring(fired[#fired])} after setTier low`)
		end

		-- 4. A round: the grade tints to arena violet, then back at home. -----------------------------------------------
		ctx.tap(3, 3)
		ctx.skip(40)
		ctx.beat()
		local hud = ctx.playerGui and ctx.playerGui:FindFirstChild("Hud")
		local results = ctx.playerGui and ctx.playerGui:FindFirstChild("Results")
		local function button(screen: any, name: string): any
			if screen == nil then
				return nil
			end
			for _, item in screen:GetDescendants() do
				if item.Name == name and item:IsA("GuiButton") then
					return item
				end
			end
			return nil
		end
		-- Waits (in short steps, a beat if the remote needs one) until `mode` begins; returns when it did, or nil.
		local function began(mode: string): number?
			for _ = 1, 3 do
				for _ = 1, 50 do
					if modeAt[mode] ~= nil then
						return modeAt[mode]
					end
					task.wait(0.01)
				end
				ctx.beat()
			end
			return modeAt[mode]
		end
		-- The tint from `old` to `new` over 0.6 s, timed from modeChanged: still `old` at TINT_EARLY (only the guard
		-- moves it here, and not before 0.6 + restGuard), and `new` at TINT_LATE, just after the guard's 0.65 s.
		local function checkTint(at: number, old: string, new: string, step: string)
			local early = at + TINT_EARLY - os.clock()
			if early > 0 then
				task.wait(early)
				if not sameColor(gradeTint(), Theme.rgb(Palette[old])) then
					problem(
						`{step}: the grade's TintColor is {show(gradeTint())} {TINT_EARLY} s in, expected still {old}`
					)
				end
			else
				note(
					`{step}: modeChanged was seen {string.format("%.2f", -early + TINT_EARLY)} s late; early tint not checked`
				)
			end
			local late = at + TINT_LATE - os.clock()
			if late > 0 then
				task.wait(late)
			end
			if not sameColor(gradeTint(), Theme.rgb(Palette[new])) then
				problem(`{step}: the grade's TintColor is {show(gradeTint())} {TINT_LATE} s in, expected {new}`)
			end
		end

		local play = button(hud, "Play")
		if play == nil then
			problem("the Hud has no Play button")
		else
			table.clear(modeAt)
			world.activate(play)
			local roundAt = began("round")
			if roundAt == nil or RoundController.mode() ~= "round" then
				problem(`Play did not start a round (mode {RoundController.mode()})`)
			else
				checkTint(roundAt, "gradeTint", "gradeTintRound", "in a round")
				ctx.settle()
				ctx.beat()
				checkScenery("low", "in a round, after the Base rebuild")
				checkTriad("in a round")

				-- Home, through Done and the results.
				ctx.skip(3)
				ctx.beat()
				local done = button(hud, "Done")
				if done ~= nil then
					world.activate(done)
					ctx.settle()
					ctx.beat()
				end
				local home = button(results, "Home")
				local homeAt: number? = nil
				if home ~= nil then
					table.clear(modeAt)
					world.activate(home)
					homeAt = began("home")
				end
				if homeAt == nil or RoundController.mode() ~= "home" then
					note(
						`the round did not end through Done and Home (mode {RoundController.mode()}); home tint not checked`
					)
				else
					checkTint(homeAt, "gradeTintRound", "gradeTint", "after Home")
					ctx.settle()
					ctx.beat()
					checkScenery("low", "after Home, after the Base rebuild")
				end
			end
		end

		-- 5. setTier high. ---------------------------------------------------------------------------------------------
		SceneController.setTier("high", "check")
		ctx.settle()
		checkScenery("high", "after setTier high")
		checkPost("high", "after setTier high")
		if #ctx.linesWith(`[Glowyard] SCENE tier=high why=check fps=0 scenery=84 {LIGHTING_FIELD}`) ~= 1 then
			problem(`no single SCENE tier=high why=check fps=0 scenery=84 {LIGHTING_FIELD} line`)
		end
		if fired[#fired] ~= "high" then
			problem(`tierChanged gave {tostring(fired[#fired])} after setTier high`)
		end
		if #sceneLines() ~= 3 then
			problem(`{#sceneLines()} SCENE lines in all, expected 3 (initial, low, high)`)
		end
		checkLines("at the end")
		checkTriad("at the end")
		note(`SCENE lines: {table.concat(sceneLines(), " | ")}`)

		-- 6. The preview render, for a visual look (not committed). ----------------------------------------------------
		pcall(fs.writeDir, "build/polish")
		local render =
			process.exec("lune", { "run", "tools/preview.luau", "tools/scenes/scenery.luau", PREVIEW_OUT, "0", "75" })
		if not render.ok or not fs.isFile(PREVIEW_OUT) then
			problem(`tools/preview.luau could not render tools/scenes/scenery.luau: {render.stdout}{render.stderr}`)
		else
			note(`rendered {PREVIEW_OUT}`)
		end
	end,
}
