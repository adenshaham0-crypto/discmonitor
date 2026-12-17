--!strict
-- Polish check p1_scene (build/polish/spec.md 7.1, P1), on a booted world: SceneController's light, post stack,
-- scenery and tiers under the stand-in, which is a touch device with SavedQualityLevel 0, so the starting tier is
-- medium. Before integration Main.client does not start SceneController, so this check calls init and start itself
-- (both idempotent, so the same steps pass once Main starts it).
--   * after init and start: the Lighting values of section 2.2, the three named effects with the medium values (Bloom
--     24 and an Atmosphere), no Sky, DepthOfField or SunRays, and ClockTime, Ambient and GlobalShadows unchanged;
--   * Plot1.Client.Scenery has 64 parts, none of them CanQuery, CanCollide or CastShadow, the sea's top 40 studs under
--     the plot, and a Drift ParticleEmitter at rate 3; the attribute GlowyardTier is "medium"; exactly one
--     `[Glowyard] SCENE tier=medium why=initial fps=0 scenery=64` line;
--   * a second init and start change nothing; a fake Base rebuild (ToyWorld.rebuildBase, then the session's changed and
--     plotChanged signals) neither duplicates nor rebuilds the Scenery;
--   * setTier("low", "check"): 36 parts, no Atmosphere, Bloom Size 18, no Drift, the attribute "low", tierChanged fired
--     and one `SCENE tier=low why=check` line;
--   * a round started as dryrun_round1 starts one (a tap on 3,3, 40 s skipped, a beat, Play): the grade's TintColor is
--     gradeTintRound 0.7 s later (the Kit.tween guard; the stand-in's tweens do nothing), and gradeTint again 0.7 s
--     after Home; the Base rebuilds of round entry and exit leave exactly one Scenery;
--   * setTier("high", "check"): 84 parts, Bloom 32, an Atmosphere and a Drift emitter at rate 6;
--   * Scenery is never duplicated (one in Plot1.Client, none anywhere else), every SCENE line has the section 4.7 form,
--     and nothing else is printed as an error (the runner checks world.errors).
-- Last, it renders tools/scenes/scenery.luau through tools/preview.luau to build/polish/scenery.png (not committed),
-- the view of the spec's command (yaw 0, pitch 75), for a visual look.

local fs = require("@lune/fs")
local process = require("@lune/process")
local task = require("@lune/task")

local EPS = 1e-4
local COLOR_EPS = 1e-3
local GUARD_WAIT = 0.7
local SCENE_LINE = "^client: WARN %[Glowyard%] SCENE tier=(%a+) why=(%S+) fps=(%d+%.?%d*) scenery=(%d+)$"
local PREVIEW_OUT = "build/polish/scenery.png"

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
		signal:connect(function(tier: string)
			table.insert(fired, tier)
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
				if string.match(line, SCENE_LINE) == nil then
					problem(`{step}: a SCENE line not of the section 4.7 form: {line}`)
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
		if not sameColor(lighting.OutdoorAmbient, Theme.rgb(Palette.nightFill)) then
			problem(`Lighting.OutdoorAmbient is {show(lighting.OutdoorAmbient)}, expected nightFill`)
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
		elseif initial[1] ~= "client: WARN [Glowyard] SCENE tier=medium why=initial fps=0 scenery=64" then
			problem(`the initial SCENE line is {initial[1]}`)
		end
		if #sceneLines() ~= 1 then
			problem(`{#sceneLines()} SCENE lines after start, expected 1`)
		end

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
		elseif lowLines[1] ~= "client: WARN [Glowyard] SCENE tier=low why=check fps=0 scenery=36" then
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
		local play = button(hud, "Play")
		if play == nil then
			problem("the Hud has no Play button")
		else
			world.activate(play)
			ctx.settle()
			ctx.beat()
			if RoundController.mode() ~= "round" then
				problem(`Play did not start a round (mode {RoundController.mode()})`)
			else
				task.wait(GUARD_WAIT)
				if not sameColor(gradeTint(), Theme.rgb(Palette.gradeTintRound)) then
					problem(`the grade's TintColor is {show(gradeTint())} in a round, expected gradeTintRound`)
				end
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
				if home ~= nil then
					world.activate(home)
					ctx.settle()
					ctx.beat()
				end
				if RoundController.mode() ~= "home" then
					note(
						`the round did not end through Done and Home (mode {RoundController.mode()}); home tint not checked`
					)
				else
					task.wait(GUARD_WAIT)
					if not sameColor(gradeTint(), Theme.rgb(Palette.gradeTint)) then
						problem(`the grade's TintColor is {show(gradeTint())} after Home, expected gradeTint`)
					end
					checkScenery("low", "after Home, after the Base rebuild")
				end
			end
		end

		-- 5. setTier high. ---------------------------------------------------------------------------------------------
		SceneController.setTier("high", "check")
		ctx.settle()
		checkScenery("high", "after setTier high")
		checkPost("high", "after setTier high")
		if #ctx.linesWith("[Glowyard] SCENE tier=high why=check fps=0 scenery=84") ~= 1 then
			problem("no single SCENE tier=high why=check fps=0 scenery=84 line")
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
