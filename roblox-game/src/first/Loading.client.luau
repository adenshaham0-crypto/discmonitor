--!strict
-- Loading: the first screen of the game (build/polish/spec.md 3.5, P5). A LocalScript in ReplicatedFirst
-- (ReplicatedFirst.Glowyard.Loading), so it runs before anything else has replicated: Kit, Theme and Palette are not
-- there yet. That is why it is self-contained, requires nothing, and is the one ScreenGui not built by Kit (Yard Toy
-- Contract U2 as amended by D57).
--
-- What it shows: the GLOWYARD wordmark on the midnight sea, the Sunseed dot breathing, and a thin bar that eases
-- toward 0.9 of the screen width while it waits. Every size and position is Scale (U1). Its four colours are Palette
-- values written out (sea, trim, sunseed, text), because Palette cannot be required yet;
-- tools/cloud/polish/p5_shell.luau checks that each Color3.fromRGB literal in this file equals a Palette colour.
--
-- Ready means any of: the local player's attribute GlowyardDrawn is true (Main.client sets it after the first
-- draw); a plot under Workspace.Glowyard.Plots whose OwnerUserId is the local user has Client.Pieces (the yard is
-- drawn); or READY_LIMIT seconds have passed, so a slow join never leaves the player behind this screen. It looks
-- every POLL_SECONDS. On ready the bar runs to the full width, the group fades out over FADE_SECONDS, and the screen
-- is destroyed at DESTROY_AT by task.delay, whatever the tweens did. The two finishing tweens (bar and fade) have
-- their end values assigned by a task.delay, as Kit.tween does, so the screen ends in the right state even where
-- tweens do not run. While waiting, each poll assigns the bar its place on the curve before the short tween to the
-- next one, so the bar is right at every poll; and the Sunseed's endless breathing tween is cancelled just before
-- the Destroy.
--
-- Nothing here warns or prints, and every engine call that could fail is wrapped in pcall.

local Players = game:GetService("Players")
local ReplicatedFirst = game:GetService("ReplicatedFirst")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

-- Palette.sea, Palette.trim, Palette.sunseed and Palette.text.
local SEA = Color3.fromRGB(8, 8, 20)
local TRIM = Color3.fromRGB(80, 230, 255)
local SUNSEED = Color3.fromRGB(255, 196, 64)
local TEXT = Color3.fromRGB(240, 244, 255)

-- Above Theme.displayOrder.Fade (90): the top layer of the game while it lives.
local DISPLAY_ORDER = 100
-- Seconds between two looks at whether the game is ready.
local POLL_SECONDS = 0.1
-- The longest the screen waits for the first draw, in seconds.
local READY_LIMIT = 25
-- The bar's width eases toward BAR_TARGET as BAR_TARGET * (1 - e^(-t / BAR_TIME)), t in seconds.
local BAR_TARGET = 0.9
local BAR_TIME = 4
local BAR_HEIGHT = 0.004
local BAR_Y = 0.7
-- Seconds for the bar's last run to the full width (as long as Kit's progress-bar slide).
local BAR_FINISH_SECONDS = 0.25
-- The Sunseed dot breathes from transparency 0 to SEED_LOW and back, SEED_SECONDS each way (the corona's breathing,
-- spec 2.6).
local SEED_LOW = 0.5
local SEED_SECONDS = 1.8
local SEED_SIZE = 0.05
-- The wordmark's largest text size, in pixels.
local WORDMARK_MAX = 96
-- The fade-out, and when the screen is destroyed.
local FADE_SECONDS = 0.6
local DESTROY_AT = 0.7
-- Seconds after a tween's end at which its end value is assigned (Theme.motion.restGuard).
local REST_GUARD = 0.05

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

-- Plays a tween; pcall, because nothing here may throw.
local function tween(instance: Instance, seconds: number, goal: { [string]: any }, style: Enum.EasingStyle)
	pcall(function()
		local info = TweenInfo.new(seconds, style, Enum.EasingDirection.Out)
		TweenService:Create(instance, info, goal):Play()
	end)
end

-- Assigns `goal` REST_GUARD after a tween of `seconds` should have ended.
local function settle(instance: Instance, seconds: number, goal: { [string]: any })
	task.delay(seconds + REST_GUARD, function()
		for key, value in goal do
			pcall(function()
				(instance :: any)[key] = value
			end)
		end
	end)
end

local function barSize(seconds: number): UDim2
	return UDim2.fromScale(BAR_TARGET * (1 - math.exp(-seconds / BAR_TIME)), BAR_HEIGHT)
end

local screen = Instance.new("ScreenGui")
screen.Name = "Loading"
screen.DisplayOrder = DISPLAY_ORDER
screen.ScreenInsets = Enum.ScreenInsets.None
screen.IgnoreGuiInset = true
screen.ResetOnSpawn = false
screen.ZIndexBehavior = Enum.ZIndexBehavior.Sibling

local group = Instance.new("CanvasGroup")
group.Name = "Group"
group.Size = UDim2.fromScale(1, 1)
group.Position = UDim2.fromScale(0, 0)
group.BackgroundTransparency = 1
group.BorderSizePixel = 0
group.GroupTransparency = 0
group.Parent = screen

local back = Instance.new("Frame")
back.Name = "Back"
back.Size = UDim2.fromScale(1, 1)
back.Position = UDim2.fromScale(0, 0)
back.BackgroundColor3 = SEA
back.BackgroundTransparency = 0
back.BorderSizePixel = 0
back.Parent = group

local wordmark = Instance.new("TextLabel")
wordmark.Name = "Wordmark"
wordmark.Text = "GLOWYARD"
wordmark.Size = UDim2.fromScale(0.6, 0.18)
wordmark.Position = UDim2.fromScale(0.5, 0.42)
wordmark.AnchorPoint = Vector2.new(0.5, 0.5)
wordmark.BackgroundTransparency = 1
wordmark.BorderSizePixel = 0
wordmark.TextColor3 = TRIM
wordmark.TextScaled = true
wordmark.TextWrapped = false
local fontOk = pcall(function()
	wordmark.FontFace = Font.fromEnum(Enum.Font.FredokaOne)
end)
if not fontOk then
	pcall(function()
		wordmark.Font = Enum.Font.FredokaOne
	end)
end
local wordmarkLimit = Instance.new("UITextSizeConstraint")
wordmarkLimit.MaxTextSize = WORDMARK_MAX
wordmarkLimit.Parent = wordmark
wordmark.Parent = group

local seed = Instance.new("Frame")
seed.Name = "Seed"
seed.Size = UDim2.fromScale(SEED_SIZE, SEED_SIZE)
seed.Position = UDim2.fromScale(0.5, 0.6)
seed.AnchorPoint = Vector2.new(0.5, 0.5)
seed.SizeConstraint = Enum.SizeConstraint.RelativeYY
seed.BackgroundColor3 = SUNSEED
seed.BackgroundTransparency = 0
seed.BorderSizePixel = 0
local round = Instance.new("UICorner")
round.CornerRadius = UDim.new(0.5, 0)
round.Parent = seed
seed.Parent = group

local bar = Instance.new("Frame")
bar.Name = "Bar"
bar.Size = barSize(0)
bar.Position = UDim2.fromScale(0, BAR_Y)
bar.AnchorPoint = Vector2.new(0, 0.5)
bar.BackgroundColor3 = TEXT
bar.BackgroundTransparency = 0
bar.BorderSizePixel = 0
bar.Parent = group

-- The Parent last: the whole screen appears at once, then Roblox's own loading screen goes.
screen.Parent = playerGui
pcall(ReplicatedFirst.RemoveDefaultLoadingScreen, ReplicatedFirst)

-- The Sunseed breathes for as long as the screen lives; the loop is cancelled just before the Destroy (as Kit.loop's
-- stop() would), so no endless tween outlives the screen.
local seedLoop: Tween? = nil
pcall(function()
	local info = TweenInfo.new(SEED_SECONDS, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true)
	local loop = TweenService:Create(seed, info, { BackgroundTransparency = SEED_LOW })
	seedLoop = loop
	loop:Play()
end)

-- The local player's plot is drawn: its Client folder holds Pieces.
local function plotDrawn(): boolean
	local ok, drawn = pcall(function(): boolean
		local root = Workspace:FindFirstChild("Glowyard")
		local plots = if root ~= nil then root:FindFirstChild("Plots") else nil
		if plots == nil then
			return false
		end
		for _, plot in plots:GetChildren() do
			if plot:GetAttribute("OwnerUserId") == player.UserId then
				local client = plot:FindFirstChild("Client")
				if client ~= nil and client:FindFirstChild("Pieces") ~= nil then
					return true
				end
			end
		end
		return false
	end)
	return ok and drawn == true
end

local function ready(elapsed: number): boolean
	if elapsed >= READY_LIMIT then
		return true
	end
	local ok, drawn = pcall(function(): any
		return player:GetAttribute("GlowyardDrawn")
	end)
	if ok and drawn == true then
		return true
	end
	return plotDrawn()
end

local started = os.clock()
while not ready(os.clock() - started) do
	-- Each step puts the bar where the curve is now and tweens it to where the curve will be at the next look.
	local now = os.clock() - started
	pcall(function()
		bar.Size = barSize(now)
	end)
	tween(bar, POLL_SECONDS, { Size = barSize(now + POLL_SECONDS) }, Enum.EasingStyle.Linear)
	task.wait(POLL_SECONDS)
end

-- Ready: the bar runs to the full width and the screen fades out. The delayed Destroy is the guarantee.
local full = { Size = UDim2.fromScale(1, BAR_HEIGHT) }
local gone = { GroupTransparency = 1 }
tween(bar, BAR_FINISH_SECONDS, full, Enum.EasingStyle.Quad)
tween(group, FADE_SECONDS, gone, Enum.EasingStyle.Quad)
settle(bar, BAR_FINISH_SECONDS, full)
settle(group, FADE_SECONDS, gone)
task.delay(DESTROY_AT, function()
	pcall(function()
		local loop = seedLoop
		if loop ~= nil then
			loop:Cancel()
		end
	end)
	pcall(function()
		screen:Destroy()
	end)
end)
