--!strict
-- ShellController: what Roblox draws around the game (build/polish/spec.md 3.5, P5). It makes no instance.
--
-- init(), through pcall: StarterGui:SetCoreGuiEnabled(..., false) for the Backpack, Health, EmotesMenu and PlayerList
-- (the Chat stays), and StarterGui:SetCore("ResetButtonCallback", false), which throws until Roblox's core scripts
-- have registered it, so it is tried every RESET_RETRY_SECONDS, at most RESET_TRIES times, in its own thread.
--
-- The avatar is hidden on this client only: hideAvatar(character) sets LocalTransparencyModifier = 1 on every BasePart
-- and Decal under the character. start() applies it to LocalPlayer.Character now and on every CharacterAdded
-- (through Kit.connect), to parts added to that character later (accessories load late), and again once a second
-- from one Heartbeat connection, because Roblox's camera scripts may reset the modifier. The character still exists
-- and still stands on its spawn; nothing about it changes for the server or for other players.
--
-- Requiring this module touches no player, camera or PlayerGui (the chunk 2 rule); only init and start do. Every
-- engine call goes through pcall, and no handler throws.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local StarterGui = game:GetService("StarterGui")

local Kit = require(script.Parent.Parent.UI.Kit)

-- The core GUI this game turns off. The Chat stays.
local HIDDEN_CORE_GUI: { Enum.CoreGuiType } = {
	Enum.CoreGuiType.Backpack,
	Enum.CoreGuiType.Health,
	Enum.CoreGuiType.EmotesMenu,
	Enum.CoreGuiType.PlayerList,
}
local RESET_RETRY_SECONDS = 0.5
local RESET_TRIES = 10
-- Seconds between two re-applications of hideAvatar to the local character.
local POLL_SECONDS = 1

local ShellController = {}

local initialized = false
local started = false

local function hidePart(item: Instance)
	if item:IsA("BasePart") or item:IsA("Decal") then
		pcall(function()
			(item :: any).LocalTransparencyModifier = 1
		end)
	end
end

-- Hides `character` on this client: LocalTransparencyModifier = 1 on every BasePart and Decal descendant. Never throws.
function ShellController.hideAvatar(character: Instance)
	pcall(function()
		for _, item in character:GetDescendants() do
			hidePart(item)
		end
	end)
end

-- The core GUI flags now, and the reset button in its own thread. Idempotent.
function ShellController.init()
	if initialized then
		return
	end
	initialized = true
	for _, kind in HIDDEN_CORE_GUI do
		pcall(function()
			StarterGui:SetCoreGuiEnabled(kind, false)
		end)
	end
	task.spawn(function()
		for try = 1, RESET_TRIES do
			local ok = pcall(function()
				StarterGui:SetCore("ResetButtonCallback", false)
			end)
			if ok or try == RESET_TRIES then
				return
			end
			task.wait(RESET_RETRY_SECONDS)
		end
	end)
end

local function localCharacter(): Instance?
	local ok, character = pcall(function(): Instance?
		local player = Players.LocalPlayer
		return if player ~= nil then player.Character else nil
	end)
	return if ok then character else nil
end

-- Hides a character now, and every BasePart or Decal added under it later.
local function watch(character: Instance?)
	if character == nil then
		return
	end
	ShellController.hideAvatar(character)
	Kit.connect(character, "DescendantAdded", function(item: Instance)
		pcall(hidePart, item)
	end)
end

-- Hides the local avatar now, on every CharacterAdded, and once a second. Idempotent.
function ShellController.start()
	if started then
		return
	end
	started = true
	watch(localCharacter())
	local player = Players.LocalPlayer
	if player ~= nil then
		Kit.connect(player, "CharacterAdded", function(character: Instance)
			pcall(watch, character)
		end)
	end
	local last = os.clock()
	pcall(function()
		RunService.Heartbeat:Connect(function()
			local now = os.clock()
			if now - last < POLL_SECONDS then
				return
			end
			last = now
			local character = localCharacter()
			if character ~= nil then
				ShellController.hideAvatar(character)
			end
		end)
	end)
end

return ShellController
