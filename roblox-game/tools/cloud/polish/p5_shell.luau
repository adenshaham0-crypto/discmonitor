--!strict
-- Polish check p5_shell (build/polish/spec.md 7.1, P5), on a booted world: the shell around the game.
--   The place: ReplicatedFirst.Glowyard.Loading is a LocalScript, Lighting.Technology is Future, LightingStyle is
--   Realistic and PrioritizeLightingQuality is true (12.2), and the lighting triad (ClockTime 0, Ambient 0.6 0.6 0.75,
--   GlobalShadows false) is unchanged.
--   Loading: every Color3.fromRGB literal in src/first/Loading.client.luau equals a Palette colour, and the file
--   requires, warns and prints nothing. Its source, run in the client vm (client.load), builds PlayerGui.Loading
--   (DisplayOrder 100, ScreenInsets None, Group, Back, Wordmark, Seed, Bar, Scale only) and removes Roblox's loading
--   screen. While nothing is ready (the plot made to look unowned, no GlowyardDrawn) it stays, and the bar, read at 0.2
--   and 0.5 s, sits on the curve 0.9 (1 - e^(-t/4)) (at most one poll behind) and grows. After
--   player:SetAttribute("GlowyardDrawn", true) a 5 ms poll sees the Bar at 1, then GroupTransparency 1 no sooner than
--   0.6 s on, then the Destroy (about 0.7 s on), all within 1.0 s. A copy of the source with READY_LIMIT 25 swapped for
--   0.3 goes by itself with nothing ready. Run again with the plot drawn and owned, it is gone within 1.0 s too.
--   ShellController: world.coreGui has Backpack, Health, EmotesMenu and PlayerList false (Chat untouched), the
--   ResetButtonCallback is false, hideAvatar sets LocalTransparencyModifier 1 on a Part, a Decal and an accessory
--   Handle of a test model, and the 1 Hz poll hides LocalPlayer.Character again.
--   SoundController: the 3 SoundGroups at their volumes and the GlowyardSounds folder; every key with an id has its
--   pool (3 Sounds, a music key 1 Looped), in its group, with its id. Kit.playSound("lit") adds one entry of speed 1
--   to world.soundsPlayed, a repeat within MIN_GAP adds none, and pitch 1.06 adds one of speed 1.06. Silence: with
--   lit's id set to "" playSound adds nothing (restored after); and in a fresh client vm whose Sounds has tick's id set
--   to "", init makes no Sound for tick and playSound("tick") adds nothing. The yard music plays at start, and the
--   round music takes over on a round: both play mid-crossfade (about 0.55 s in and 0.15 s before MUSIC_FADE ends),
--   and the yard music has stopped after it.
--   TransitionController: the Fade overlay (DisplayOrder 90, ScreenInsets None) holds Cover and Flash, hidden and not
--   Active. On modeChanged (a round started as dryrun_round1 starts one, then Home) Cover is Visible at transparency
--   0 and is hidden by 0.55 s. A round that ends by time shows Flash at 0.75, hidden by 0.35 s; a round ended by Done
--   shows no Flash.

local fs = require("@lune/fs")
local task = require("@lune/task")

local LOADING_FILE = "src/first/Loading.client.luau"
local CORE_HIDDEN = { "Backpack", "Health", "EmotesMenu", "PlayerList" }
local GROUP_NAMES = { Ui = "GlowyardUi", Sfx = "GlowyardSfx", Music = "GlowyardMusic" }
local FOLDER_NAME = "GlowyardSounds"
local SILENT_KEY = "tick"
local EPS = 1e-6
-- The Loading bar's curve while it waits (spec 3.5): BAR_TARGET * (1 - e^(-t / BAR_TIME)), t in seconds.
local BAR_TARGET = 0.9
local BAR_TIME = 4
-- How far behind the curve the bar may be when read: one 0.1 s poll step plus the scheduler's slack.
local BAR_LAG = 0.2
-- After ready (spec 3.5): GroupTransparency 0 to 1 over FADE_SECONDS, and Destroy at DESTROY_AT.
local FADE_SECONDS = 0.6
local DESTROY_AT = 0.7
-- The 25 s limit as Loading writes it, and the limit the check runs a copy with instead.
local READY_LIMIT_LINE = "local READY_LIMIT = 25\n"
local SHORT_LIMIT = 0.3
-- A gap between two 5 ms samples longer than this means the scheduler stalled (the fade's end lasts 50 ms).
local STALL = 0.04
-- A Color3.fromRGB call with three integer literals.
local RGB_LITERAL = "Color3%.fromRGB%(%s*(%d+)%s*,%s*(%d+)%s*,%s*(%d+)%s*%)"
-- What the self-contained Loading script must not contain.
local FORBIDDEN = {
	{ what = "Color3.new", pattern = "Color3%.new%(" },
	{ what = "Color3.fromHSV", pattern = "Color3%.fromHSV%(" },
	{ what = "Color3.fromHex", pattern = "Color3%.fromHex%(" },
	{ what = "a require", pattern = "%f[%w_]require%s*%(" },
	{ what = "a warn", pattern = "%f[%w_]warn%s*%(" },
	{ what = "a print", pattern = "%f[%w_]print%s*%(" },
}

-- The Cover or the Flash at the moment of a modeChanged or resultChanged: the mode, or the result's endedBy.
type Seen = { value: any, visible: boolean, transparency: number, at: number }

return {
	name = "p5_shell",
	run = function(ctx: any)
		local problem = ctx.problem
		local world = ctx.world
		local dataModel = ctx.dataModel
		local player = ctx.player
		local playerGui = ctx.playerGui
		local plot = ctx.plot
		local Palette = ctx.sharedModule("Config.Palette")
		local Sounds = ctx.sharedModule("Config.Sounds")
		local Theme = ctx.clientModule("UI.Theme")
		local Kit = ctx.clientModule("UI.Kit")
		local RoundController = ctx.clientModule("Controllers.RoundController")

		local function near(a: any, b: number): boolean
			return type(a) == "number" and math.abs(a - b) < EPS
		end
		-- Waits until `condition()` or `seconds` have passed; true if the condition held.
		local function waitFor(seconds: number, condition: () -> boolean): boolean
			local deadline = os.clock() + seconds
			while not condition() do
				if os.clock() >= deadline then
					return false
				end
				task.wait(0.01)
			end
			return true
		end
		local function waitUntil(at: number)
			local left = at - os.clock()
			if left > 0 then
				task.wait(left)
			end
		end
		-- Fires Heartbeats (the server's StateService sends its changes on Heartbeat) until `condition()`, at most 3 s.
		local function pump(condition: () -> boolean): boolean
			local deadline = os.clock() + 3
			repeat
				ctx.settle()
				world.fireHeartbeat()
				ctx.settle()
				if condition() then
					return true
				end
			until os.clock() >= deadline
			return false
		end

		-- 1. The place. ---------------------------------------------------------------------------------------------
		local replicatedFirst = dataModel:GetService("ReplicatedFirst")
		local folder = replicatedFirst:FindFirstChild("Glowyard")
		local loadingScript = folder and folder:FindFirstChild("Loading")
		if loadingScript == nil or not loadingScript:IsA("LocalScript") then
			problem("build/game.rbxl has no LocalScript ReplicatedFirst.Glowyard.Loading")
		end
		local lighting = dataModel:GetService("Lighting")
		if lighting.Technology ~= ctx.roblox.Enum.Technology.Future then
			problem(`Lighting.Technology is {tostring(lighting.Technology)}, expected Future`)
		end
		-- The hardening of 12.2: Technology is deprecated in favour of these two, so the place sets them as well.
		if lighting.LightingStyle ~= ctx.roblox.Enum.LightingStyle.Realistic then
			problem(`Lighting.LightingStyle is {tostring(lighting.LightingStyle)}, expected Realistic`)
		end
		if lighting.PrioritizeLightingQuality ~= true then
			problem(
				`Lighting.PrioritizeLightingQuality is {tostring(lighting.PrioritizeLightingQuality)}, expected true`
			)
		end
		local ambient = lighting.Ambient
		if
			lighting.ClockTime ~= 0
			or lighting.GlobalShadows ~= false
			or math.abs(ambient.R - 0.6) > 1e-3
			or math.abs(ambient.G - 0.6) > 1e-3
			or math.abs(ambient.B - 0.75) > 1e-3
		then
			problem("the lighting triad (ClockTime 0, Ambient 0.6 0.6 0.75, GlobalShadows false) changed")
		end

		-- 2. The Loading source: its colours are Palette colours, and it stands alone. ---------------------------
		local source = fs.readFile(LOADING_FILE)
		local paletteColors: { { number } } = {}
		for _, value in Palette do
			if
				type(value) == "table"
				and #value == 3
				and type(value[1]) == "number"
				and type(value[2]) == "number"
				and type(value[3]) == "number"
			then
				table.insert(paletteColors, value)
			end
		end
		local function isPalette(r: number, g: number, b: number): boolean
			for _, color in paletteColors do
				if color[1] == r and color[2] == g and color[3] == b then
					return true
				end
			end
			return false
		end
		local literals = 0
		for r, g, b in string.gmatch(source, RGB_LITERAL) do
			literals += 1
			if not isPalette(tonumber(r) :: number, tonumber(g) :: number, tonumber(b) :: number) then
				problem(`Loading's Color3.fromRGB({r}, {g}, {b}) is not a Palette colour`)
			end
		end
		local _, calls = string.gsub(source, "Color3%.fromRGB%(", "")
		if calls ~= literals then
			problem(`Loading has {calls} Color3.fromRGB calls but only {literals} with three integer literals`)
		end
		if literals == 0 then
			problem("Loading has no Color3.fromRGB literal: the colour scan found nothing to check")
		end
		for _, forbidden in FORBIDDEN do
			if string.find(source, forbidden.pattern) then
				problem(`Loading contains {forbidden.what}: it uses Palette literals only and stands alone, silently`)
			end
		end
		-- The negative test: the scan sees a colour that is not in the Palette.
		local fakeLiterals = 0
		for r, g, b in string.gmatch("local x = Color3.fromRGB(1, 2, 3)", RGB_LITERAL) do
			fakeLiterals += 1
			if isPalette(tonumber(r) :: number, tonumber(g) :: number, tonumber(b) :: number) then
				problem("the Palette scan took 1, 2, 3 for a Palette colour")
			end
		end
		if fakeLiterals ~= 1 then
			problem("the Palette scan does not see a Color3.fromRGB literal")
		end

		-- 3. Loading, run in the client vm. --------------------------------------------------------------------------
		local runSource: string = if loadingScript ~= nil then loadingScript.Source else source
		local function runLoading(label: string, sourceText: string?)
			local chunk = ctx.client.load(sourceText or runSource, `ReplicatedFirst.Glowyard.Loading ({label})`)
			task.spawn(function()
				local ok, err = pcall(chunk)
				if not ok then
					problem(`Loading threw ({label}): {tostring(err)}`)
				end
			end)
		end
		local owner = plot and plot:GetAttribute("OwnerUserId")
		local drawnBefore = player:GetAttribute("GlowyardDrawn")
		local function curve(seconds: number): number
			return BAR_TARGET * (1 - math.exp(-math.max(seconds, 0) / BAR_TIME))
		end
		local function screenParts(): (any, any, any)
			local screen = playerGui:FindFirstChild("Loading")
			local group = screen and screen:FindFirstChild("Group")
			local bar = group and group:FindFirstChild("Bar")
			return screen, group, bar
		end
		local function gone(): boolean
			return playerGui:FindFirstChild("Loading") == nil
		end
		if plot == nil then
			problem("no Plot1 in the booted world")
		else
			-- Nothing is ready: the plot looks unowned, and the attribute is unset.
			plot:SetAttribute("OwnerUserId", -1)
			player:SetAttribute("GlowyardDrawn", nil)
			if playerGui:FindFirstChild("Loading") ~= nil then
				problem("PlayerGui has a Loading screen before the script ran")
			end
			-- The script's clock starts between these two readings: it does not yield before its first poll.
			local bootedAt = os.clock()
			runLoading("waiting")
			local bootedBy = os.clock()
			local loading = playerGui:FindFirstChild("Loading")
			if loading == nil or not loading:IsA("ScreenGui") then
				problem("the Loading script made no ScreenGui Loading in PlayerGui")
			else
				if loading.DisplayOrder ~= 100 then
					problem(`Loading's DisplayOrder is {loading.DisplayOrder}, expected 100`)
				end
				if
					loading.ScreenInsets ~= ctx.roblox.Enum.ScreenInsets.None
					or loading.IgnoreGuiInset ~= true
					or loading.ResetOnSpawn ~= false
				then
					problem("Loading is not ScreenInsets None, IgnoreGuiInset true, ResetOnSpawn false")
				end
				local group = loading:FindFirstChild("Group")
				if group == nil or not group:IsA("CanvasGroup") or group.Size ~= ctx.roblox.UDim2.fromScale(1, 1) then
					problem("Loading has no CanvasGroup Group of Scale (1, 1)")
				else
					local function part(name: string, className: string): any
						local found = group:FindFirstChild(name)
						if found == nil or not found:IsA(className) then
							problem(`Loading.Group has no {className} {name}`)
							return nil
						end
						return found
					end
					local back = part("Back", "Frame")
					if back ~= nil and back.BackgroundColor3 ~= Theme.rgb(Palette.sea) then
						problem("Loading's Back is not the sea colour")
					end
					local wordmark = part("Wordmark", "TextLabel")
					if wordmark ~= nil then
						local limit = wordmark:FindFirstChildOfClass("UITextSizeConstraint")
						if
							wordmark.Text ~= "GLOWYARD"
							or wordmark.TextColor3 ~= Theme.rgb(Palette.trim)
							or wordmark.TextScaled ~= true
							or wordmark.FontFace ~= Theme.fonts.display
							or wordmark.Size ~= ctx.roblox.UDim2.fromScale(0.6, 0.18)
							or wordmark.Position ~= ctx.roblox.UDim2.fromScale(0.5, 0.42)
							or wordmark.AnchorPoint ~= ctx.roblox.Vector2.new(0.5, 0.5)
							or limit == nil
							or limit.MaxTextSize ~= 96
						then
							problem(
								"Loading's Wordmark is not GLOWYARD in trim, Fredoka One, scaled, max 96, at (0.5, 0.42)"
							)
						end
					end
					local seed = part("Seed", "Frame")
					if seed ~= nil then
						if
							seed.BackgroundColor3 ~= Theme.rgb(Palette.sunseed)
							or seed.SizeConstraint ~= ctx.roblox.Enum.SizeConstraint.RelativeYY
							or seed.Size ~= ctx.roblox.UDim2.fromScale(0.05, 0.05)
							or seed.Position ~= ctx.roblox.UDim2.fromScale(0.5, 0.6)
							or seed:FindFirstChildOfClass("UICorner") == nil
						then
							problem("Loading's Seed is not a sunseed circle, RelativeYY, 0.05 at (0.5, 0.6)")
						end
					end
					local bar = part("Bar", "Frame")
					if bar ~= nil then
						if
							bar.BackgroundColor3 ~= Theme.rgb(Palette.text)
							or not near(bar.Size.Y.Scale, 0.004)
							or not near(bar.Position.Y.Scale, 0.7)
						then
							problem("Loading's Bar is not a 0.004-high strip in text at y 0.7")
						end
					end
				end
				local sized = ctx.pixelSized(loading)
				if #sized > 0 then
					problem(`Loading has pixel sizes: {table.concat(sized, ", ")}`)
				end
			end
			if world.loadingRemoved ~= true then
				problem("Loading did not call ReplicatedFirst:RemoveDefaultLoadingScreen")
			end

			-- While waiting, the Bar sits on the curve as of the script's last poll: never ahead of the curve, at most
			-- BAR_LAG behind it (the stand-in's tweens do nothing). Read twice, it has grown.
			local function barOnCurve(at: number): number?
				waitUntil(bootedAt + at)
				local now = os.clock()
				local screen, group, bar = screenParts()
				if screen == nil then
					problem(`Loading went away {at} s in, while nothing was ready`)
					return nil
				end
				if group ~= nil and group.GroupTransparency ~= 0 then
					problem("Loading started to fade while nothing was ready")
				end
				local width = if bar ~= nil then bar.Size.X.Scale else -1
				local low = curve(now - bootedBy - BAR_LAG)
				local high = curve(now - bootedAt)
				if width < low - EPS or width > high + EPS then
					problem(
						`{string.format("%.3f", now - bootedAt)} s into waiting the Bar's width is {string.format(
							"%.4f",
							width
						)}, expected {string.format("%.4f", low)} to {string.format("%.4f", high)} (0.9 (1 - e^(-t/4)))`
					)
				end
				return width
			end
			local early = barOnCurve(0.2)
			local later = barOnCurve(0.5)
			if early ~= nil and later ~= nil and later <= early then
				problem(`the Bar did not ease while waiting: {early} at 0.2 s, {later} at 0.5 s`)
			end

			-- Ready: the Bar runs to 1, the group fades out over FADE_SECONDS and the screen is destroyed DESTROY_AT
			-- after ready, which is the script's next poll. The stand-in's tweens do nothing, so a 5 ms poll sees the
			-- guarded end values, in order: Bar 1 (at about 0.30 s), GroupTransparency 1 (0.65 s), then the Destroy.
			player:SetAttribute("GlowyardDrawn", true)
			local setAt = os.clock()
			local lastSeen = setAt
			local barFullAt: number? = nil
			local fadedAt: number? = nil
			local goneAt: number? = nil
			while true do
				local now = os.clock()
				local screen, group, bar = screenParts()
				if screen == nil then
					goneAt = now
					break
				end
				if now - setAt > 1.0 then
					break
				end
				lastSeen = now
				if barFullAt == nil and bar ~= nil and near(bar.Size.X.Scale, 1) then
					barFullAt = now
				end
				if fadedAt == nil and group ~= nil and near(group.GroupTransparency, 1) then
					fadedAt = now
				end
				task.wait(0.005)
			end
			if goneAt == nil then
				problem("Loading is still there 1.0 s after GlowyardDrawn = true")
			else
				if barFullAt == nil then
					problem("the Bar did not run to the full width before Loading was destroyed")
				end
				local gap = goneAt - lastSeen
				if fadedAt == nil then
					if gap > STALL then
						ctx.note(
							`the scheduler stalled {string.format("%.3f", gap)} s before the Destroy: the fade's end went unseen`
						)
					else
						problem(
							"Loading was destroyed before its GroupTransparency reached 1: the 0.6 s fade did not finish"
						)
					end
				elseif fadedAt - setAt < FADE_SECONDS - 0.05 then
					problem(
						`GroupTransparency reached 1 {string.format("%.3f", fadedAt - setAt)} s after GlowyardDrawn: the fade is shorter than 0.6 s`
					)
				end
				if goneAt - setAt < DESTROY_AT - 0.02 then
					problem(
						`Loading was destroyed {string.format("%.3f", goneAt - setAt)} s after GlowyardDrawn, expected 0.7 s after ready`
					)
				end
			end

			-- The time limit: the same source with READY_LIMIT at SHORT_LIMIT s, and nothing ready, goes by itself.
			player:SetAttribute("GlowyardDrawn", nil)
			local shortSource, swaps = string.gsub(runSource, READY_LIMIT_LINE, `local READY_LIMIT = {SHORT_LIMIT}\n`)
			if swaps ~= 1 then
				problem(
					`Loading has {swaps} lines "local READY_LIMIT = 25": the 25 s limit is not where the check expects it`
				)
			elseif not gone() then
				problem("a Loading screen was left before the time-limit run")
			else
				runLoading("limit", shortSource)
				if gone() then
					problem("the time-limit Loading run made no screen")
				elseif not waitFor(SHORT_LIMIT + DESTROY_AT + 0.5, gone) then
					problem(
						`with READY_LIMIT {SHORT_LIMIT} s and nothing ready, Loading is still there after {SHORT_LIMIT + DESTROY_AT + 0.5} s: the time limit does not end the wait`
					)
				end
			end

			-- The world path: the plot is owned and drawn, and the attribute is unset.
			plot:SetAttribute("OwnerUserId", owner)
			player:SetAttribute("GlowyardDrawn", nil)
			runLoading("drawn")
			if gone() then
				problem("the drawn-plot Loading run made no screen")
			end
			if not waitFor(1.0, gone) then
				problem("Loading is still there 1.0 s after it started on an owned, drawn plot")
			end
			player:SetAttribute("GlowyardDrawn", drawnBefore)
		end

		-- 4. ShellController. -----------------------------------------------------------------------------------------
		local Shell = ctx.clientModule("Controllers.ShellController")
		Shell.init()
		Shell.start()
		task.wait(0.05)
		for _, name in CORE_HIDDEN do
			if world.coreGui[name] ~= false then
				problem(`world.coreGui.{name} is {tostring(world.coreGui[name])}, expected false`)
			end
		end
		if world.coreGui.Chat == false then
			problem("ShellController turned the Chat off")
		end
		if world.core.ResetButtonCallback ~= false then
			problem(`ResetButtonCallback is {tostring(world.core.ResetButtonCallback)}, expected false`)
		end
		local Instance = ctx.roblox.Instance
		local avatar = Instance.new("Model")
		avatar.Name = "P5Avatar"
		local torso = Instance.new("Part", avatar)
		torso.Name = "Torso"
		local face = Instance.new("Decal", torso)
		local hat = Instance.new("Accessory", avatar)
		local handle = Instance.new("Part", hat)
		handle.Name = "Handle"
		Shell.hideAvatar(avatar)
		for _, item in { torso, face, handle } do
			if item.LocalTransparencyModifier ~= 1 then
				problem(
					`hideAvatar left {item.ClassName} {item.Name} at LocalTransparencyModifier {item.LocalTransparencyModifier}`
				)
			end
		end
		local okThrow = pcall(Shell.hideAvatar, Instance.new("Folder"))
		if not okThrow then
			problem("hideAvatar threw on a Folder")
		end
		-- The 1 Hz poll on LocalPlayer.Character.
		local okCharacter = pcall(function()
			player.Character = avatar
		end)
		if okCharacter then
			torso.LocalTransparencyModifier = 0
			task.wait(1.05)
			world.fireHeartbeat()
			ctx.settle()
			if torso.LocalTransparencyModifier ~= 1 then
				problem("the 1 Hz poll did not hide LocalPlayer.Character again")
			end
			pcall(function()
				player.Character = nil
			end)
		else
			ctx.note("Player.Character cannot be set under Lune: the 1 Hz poll was not exercised")
		end

		-- 5. SoundController. -----------------------------------------------------------------------------------------
		local SoundController = ctx.clientModule("Controllers.SoundController")
		SoundController.init()
		SoundController.start()
		-- pass 2: the music starts on the first applySettings (build/pass2/spec.md 3.6)
		SoundController.applySettings({ music = true, sounds = true })
		local soundService = dataModel:GetService("SoundService")
		local groups: { [string]: any } = {}
		for group, name in GROUP_NAMES do
			local found = soundService:FindFirstChild(name)
			if found == nil or not found:IsA("SoundGroup") then
				problem(`SoundService has no SoundGroup {name}`)
			else
				groups[group] = found
				if not near(found.Volume, Sounds.GROUP_VOLUME[group]) then
					problem(`{name}.Volume is {found.Volume}, expected {Sounds.GROUP_VOLUME[group]}`)
				end
			end
		end
		local soundFolder = soundService:FindFirstChild(FOLDER_NAME)
		if soundFolder == nil or not soundFolder:IsA("Folder") then
			problem(`SoundService has no Folder {FOLDER_NAME}`)
		end
		local function poolOf(root: any, key: string): { any }
			local found: { any } = {}
			for _, item in if root ~= nil then root:GetChildren() else {} do
				if item:IsA("Sound") and string.match(item.Name, "^(.+)_%d+$") == key then
					table.insert(found, item)
				end
			end
			return found
		end
		local pooled = 0
		for _, key in Sounds.KEYS do
			local id = Sounds.id(key)
			local pool = poolOf(soundFolder, key)
			local music = Sounds.group[key] == "Music"
			if id == "" then
				if #pool ~= 0 then
					problem(`{key} has the id "" but {#pool} Sounds`)
				end
				continue
			end
			pooled += 1
			local want = if music then 1 else 3
			if #pool ~= want then
				problem(`{key} has {#pool} Sounds, expected {want}`)
			end
			for _, sound in pool do
				if sound.SoundId ~= id or sound.Looped ~= music or sound.SoundGroup ~= groups[Sounds.group[key]] then
					problem(`{sound.Name} is not {id}, Looped {music}, in {GROUP_NAMES[Sounds.group[key]]}`)
				end
			end
		end
		if SoundController.music() ~= "yard" then
			problem(`after start the music is {tostring(SoundController.music())}, expected yard`)
		end
		local yardMusic = poolOf(soundFolder, "musicYard")[1]
		local roundMusic = poolOf(soundFolder, "musicRound")[1]
		if Sounds.id("musicYard") ~= "" and (yardMusic == nil or yardMusic.IsPlaying ~= true) then
			problem("the yard music does not play after start")
		end

		local played = world.soundsPlayed
		local function playedSince(before: number): { any }
			local list: { any } = {}
			for index = before + 1, #played do
				table.insert(list, played[index])
			end
			return list
		end
		task.wait(0.06)
		local before = #played
		Kit.playSound("lit")
		local first = playedSince(before)
		if #first ~= 1 or first[1].id ~= Sounds.id("lit") or not near(first[1].speed, 1) then
			problem(`Kit.playSound("lit") added {#first} entries to world.soundsPlayed, expected one of speed 1.0`)
		end
		before = #played
		Kit.playSound("lit", { pitch = 1.06 })
		if #playedSince(before) ~= 0 then
			problem("a second lit within MIN_GAP played")
		end
		task.wait(0.06)
		before = #played
		Kit.playSound("lit", { pitch = Sounds.chainPitch(2), volume = 0.5 })
		local second = playedSince(before)
		if #second ~= 1 or not near(second[1].speed, 1.06) then
			problem(`Kit.playSound("lit", pitch 1.06) added {#second} entries, expected one of speed 1.06`)
		end
		local litVolumes: { string } = {}
		local litHalf = false
		for _, sound in poolOf(soundFolder, "lit") do
			table.insert(litVolumes, tostring(sound.Volume))
			if near(sound.Volume, Sounds.volume.lit * 0.5) and near(sound.PlaybackSpeed, 1.06) then
				litHalf = true
			end
		end
		if not litHalf then
			problem(`no lit Sound has Volume volume.lit * 0.5 and speed 1.06: {table.concat(litVolumes, ", ")}`)
		end
		-- Silence: an id of "" plays nothing, and the id restored plays again.
		local litId = Sounds.ids.lit
		Sounds.ids.lit = ""
		task.wait(0.06)
		before = #played
		local okSilent = pcall(Kit.playSound, "lit")
		if not okSilent or #playedSince(before) ~= 0 then
			problem('with lit\'s id set to "", Kit.playSound("lit") played or threw')
		end
		Sounds.ids.lit = litId
		task.wait(0.06)
		before = #played
		Kit.playSound("lit")
		if #playedSince(before) ~= 1 then
			problem('with lit\'s id restored, Kit.playSound("lit") did not play')
		end

		-- init with an id of "": a fresh client vm, with this world's sound instances moved aside meanwhile.
		local fresh = ctx.Standin.vm(world, "client")
		local shared = dataModel:GetService("ReplicatedStorage").Shared
		local clientRoot = dataModel:GetService("StarterPlayer").StarterPlayerScripts.Client
		local freshSounds = fresh.require(shared.Config.Sounds)
		local silentId = freshSounds.ids[SILENT_KEY]
		freshSounds.ids[SILENT_KEY] = ""
		local aside: { any } = {}
		for _, name in { GROUP_NAMES.Ui, GROUP_NAMES.Sfx, GROUP_NAMES.Music, FOLDER_NAME } do
			local item = soundService:FindFirstChild(name)
			if item ~= nil then
				item.Parent = nil
				table.insert(aside, item)
			end
		end
		local okFresh, freshErr = pcall(function()
			local freshController = fresh.require(clientRoot.Controllers.SoundController)
			local freshKit = fresh.require(clientRoot.UI.Kit)
			freshController.init()
			local freshFolder = soundService:FindFirstChild(FOLDER_NAME)
			if #poolOf(freshFolder, SILENT_KEY) ~= 0 then
				problem(`init with {SILENT_KEY}'s id set to "" made {#poolOf(freshFolder, SILENT_KEY)} Sounds for it`)
			end
			if #poolOf(freshFolder, "lit") ~= 3 then
				problem("init in a fresh vm made no lit pool (the silence test has no control)")
			end
			task.wait(0.06)
			local mark = #played
			freshKit.playSound(SILENT_KEY)
			if #playedSince(mark) ~= 0 then
				problem(`Kit.playSound("{SILENT_KEY}") played with its id set to ""`)
			end
			freshKit.playSound("lit")
			if #playedSince(mark) ~= 1 then
				problem('in the fresh vm, Kit.playSound("lit") did not play (the silence test has no control)')
			end
		end)
		if not okFresh then
			problem(`the fresh-vm silence test threw: {tostring(freshErr)}`)
		end
		freshSounds.ids[SILENT_KEY] = silentId
		for _, name in { GROUP_NAMES.Ui, GROUP_NAMES.Sfx, GROUP_NAMES.Music, FOLDER_NAME } do
			local item = soundService:FindFirstChild(name)
			if item ~= nil then
				item:Destroy()
			end
		end
		for _, item in aside do
			item.Parent = soundService
		end

		-- 6. TransitionController. -------------------------------------------------------------------------------------
		local Transition = ctx.clientModule("Controllers.TransitionController")
		Transition.init()
		Transition.start()
		local fade = playerGui:FindFirstChild("Fade")
		local cover = Transition.cover()
		local flash = fade and fade:FindFirstChild("Flash")
		if fade == nil or not fade:IsA("ScreenGui") then
			problem("PlayerGui has no ScreenGui Fade")
		elseif
			fade.DisplayOrder ~= 90
			or fade.ScreenInsets ~= ctx.roblox.Enum.ScreenInsets.None
			or fade.IgnoreGuiInset ~= true
			or fade:FindFirstChild("Safe") ~= nil
		then
			problem("Fade is not a Kit.overlay at DisplayOrder 90")
		end
		if cover == nil or fade == nil or cover ~= fade:FindFirstChild("Cover") then
			problem("TransitionController.cover() is not Fade.Cover")
		end
		if
			cover == nil
			or cover.Visible ~= false
			or cover.Active ~= false
			or cover.BackgroundColor3 ~= Theme.colors.background
			or cover.Size ~= ctx.roblox.UDim2.fromScale(1, 1)
		then
			problem("Cover is not a hidden, inactive, full-screen frame in the background colour")
		end
		if
			flash == nil
			or not flash:IsA("Frame")
			or flash.Visible ~= false
			or flash.Active ~= false
			or flash.BackgroundColor3 ~= Theme.colors.text
		then
			problem("Flash is not a hidden, inactive frame in the text colour")
		end
		for _, item in if fade ~= nil then fade:GetDescendants() else {} do
			if item:IsA("GuiButton") then
				problem(`Fade holds a button {item.Name}: overlays are never interactive`)
			end
		end
		local sizedFade = ctx.pixelSized(fade)
		if #sizedFade > 0 then
			problem(`Fade has pixel sizes: {table.concat(sizedFade, ", ")}`)
		end
		if cover == nil or flash == nil then
			return
		end

		-- What the Cover and the Flash were at the moment of each change (this handler runs after TransitionController's).
		local modes: { Seen } = {}
		local results: { Seen } = {}
		RoundController.modeChanged:connect(function(mode: string)
			table.insert(
				modes,
				{ value = mode, visible = cover.Visible, transparency = cover.BackgroundTransparency, at = os.clock() }
			)
		end)
		RoundController.resultChanged:connect(function(result: any)
			table.insert(results, {
				value = if result ~= nil then result.endedBy else nil,
				visible = flash.Visible,
				transparency = flash.BackgroundTransparency,
				at = os.clock(),
			})
		end)
		local function expectCover(index: number, mode: string)
			if not waitFor(3, function(): boolean
				return #modes >= index
			end) then
				problem(`no modeChanged to {mode} arrived`)
				return
			end
			local seen = modes[index]
			if seen.value ~= mode or seen.visible ~= true or not near(seen.transparency, 0) then
				problem(
					`on modeChanged {tostring(seen.value)} the Cover was Visible {tostring(seen.visible)} at {seen.transparency}, expected Visible at 0 (mode {mode})`
				)
			end
			waitUntil(seen.at + 0.55)
			if cover.Visible ~= false or not near(cover.BackgroundTransparency, 1) then
				problem(
					`0.55 s after modeChanged {mode} the Cover is Visible {tostring(cover.Visible)} at {cover.BackgroundTransparency}`
				)
			end
		end
		local function button(screenName: string, name: string): any
			local screen = playerGui:FindFirstChild(screenName)
			local found = screen and screen:FindFirstChild(name, true)
			if found == nil or not found:IsA("GuiButton") then
				problem(`{screenName} has no button {name}`)
				return nil
			end
			return found
		end
		local function startRound(): boolean
			local play = button("Hud", "Play")
			if play == nil then
				return false
			end
			world.activate(play)
			return pump(function(): boolean
				return RoundController.mode() == "round"
			end)
		end
		local function goHome()
			local home = button("Results", "Home")
			if home ~= nil then
				world.activate(home)
				pump(function(): boolean
					return RoundController.mode() == "home"
				end)
			end
		end

		-- The yard music's rise from start ends at its volume before any round (so the crossfade below starts from it).
		if
			yardMusic ~= nil
			and not waitFor(Sounds.MUSIC_FADE + 0.3, function(): boolean
				return near(yardMusic.Volume, Sounds.volume.musicYard)
			end)
		then
			problem(
				`the yard music is at {yardMusic.Volume} {Sounds.MUSIC_FADE + 0.3} s after start, expected volume.musicYard`
			)
		end

		-- A round, started as dryrun_round1 starts one.
		ctx.skip(40)
		ctx.beat()
		if not startRound() then
			problem("Play did not start a round")
			return
		end
		expectCover(1, "round")
		if SoundController.music() ~= "round" then
			problem(`in a round the music is {tostring(SoundController.music())}, expected round`)
		end
		-- Mid-crossfade both musics play: the yard one not yet silent, the round one not yet at its volume (the
		-- stand-in's tweens do nothing, so the guarded end values come at MUSIC_FADE).
		local function midCrossfade()
			if #modes < 1 or yardMusic == nil or roundMusic == nil then
				return
			end
			local into = os.clock() - modes[1].at
			if into >= Sounds.MUSIC_FADE then
				problem(`the crossfade was read {string.format("%.2f", into)} s in, after MUSIC_FADE: nothing to see`)
			elseif
				yardMusic.IsPlaying ~= true
				or yardMusic.Volume <= EPS
				or roundMusic.IsPlaying ~= true
				or roundMusic.Volume >= Sounds.volume.musicRound - EPS
			then
				problem(
					`{string.format("%.2f", into)} s into a round's crossfade the yard music plays {tostring(
						yardMusic.IsPlaying
					)} at {yardMusic.Volume} and the round music {tostring(roundMusic.IsPlaying)} at {roundMusic.Volume}: no crossfade over MUSIC_FADE`
				)
			end
		end
		-- About 0.55 s in, and again 0.15 s before MUSIC_FADE ends, so a crossfade much shorter than 1.5 s fails.
		midCrossfade()
		if #modes >= 1 then
			waitUntil(modes[1].at + Sounds.MUSIC_FADE - 0.15)
			midCrossfade()
			waitUntil(modes[1].at + Sounds.MUSIC_FADE + 0.15)
			if yardMusic ~= nil and (yardMusic.IsPlaying ~= false or not near(yardMusic.Volume, 0)) then
				problem("the yard music still plays after the crossfade into a round")
			end
			if
				roundMusic ~= nil
				and (roundMusic.IsPlaying ~= true or not near(roundMusic.Volume, Sounds.volume.musicRound))
			then
				problem("the round music does not play at its volume after the crossfade")
			end
		end

		-- Time runs out: the Flash.
		ctx.skip(130)
		if not pump(function(): boolean
			return #results >= 1
		end) then
			problem("the round did not end by time (no resultChanged)")
		else
			local seen = results[1]
			if seen.value ~= "time" or seen.visible ~= true or not near(seen.transparency, 0.75) then
				problem(
					`on a result by {tostring(seen.value)} the Flash was Visible {tostring(seen.visible)} at {seen.transparency}, expected Visible at 0.75`
				)
			end
			waitUntil(seen.at + 0.35)
			if flash.Visible ~= false or not near(flash.BackgroundTransparency, 1) then
				problem(
					`0.35 s after the time-up the Flash is Visible {tostring(flash.Visible)} at {flash.BackgroundTransparency}`
				)
			end
		end
		goHome()
		expectCover(2, "home")
		if SoundController.music() ~= "yard" then
			problem(`back home the music is {tostring(SoundController.music())}, expected yard`)
		end

		-- A round ended by Done: a Cover each way, and no Flash.
		local resultsBefore = #results
		if not startRound() then
			problem("Play did not start a second round")
			return
		end
		expectCover(3, "round")
		local done = button("Hud", "Done")
		if done ~= nil then
			world.activate(done)
			if
				not pump(function(): boolean
					for index = resultsBefore + 1, #results do
						if results[index].value ~= nil then
							return true
						end
					end
					return false
				end)
			then
				problem("Done gave no result")
			end
			for index = resultsBefore + 1, #results do
				local seen = results[index]
				if seen.value == "done" and seen.visible then
					problem("a round ended by Done showed the Flash")
				end
			end
			if flash.Visible then
				problem("the Flash shows after a round ended by Done")
			end
		end
		goHome()
		expectCover(4, "home")
		ctx.note(
			`Loading, CoreGui flags, hideAvatar, {pooled} sound pools, music yard/round, Cover on {#modes} mode changes, Flash on a time-up only`
		)
	end,
}
