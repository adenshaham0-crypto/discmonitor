--!strict
-- SoundController: every sound of the game on this client (build/polish/spec.md 2.9 and 3.5, P5).
--
-- init() makes, under SoundService, the SoundGroups GlowyardUi, GlowyardSfx and GlowyardMusic (at
-- Sounds.GROUP_VOLUME) and the Folder GlowyardSounds. Each key whose Sounds.id is not "" gets a pool there: 3 Sounds
-- named <key>_1 to <key>_3, played in turn so a quick repeat does not cut the last one off, or for a music key one
-- looped Sound, <key>_1. A key whose id is "" gets no Sound at all: that is silence, and it stays allowed (D44, D57).
-- Then init registers SoundController.play with Kit.setSoundPlayer, so every Kit.playSound reaches it.
--
-- play(key, opts) does nothing for an id of "" (or a key without a pool), and nothing when the same key played less
-- than Sounds.MIN_GAP seconds ago. Otherwise the next Sound of the pool gets PlaybackSpeed opts.pitch (default 1) and
-- Volume Sounds.volume[key] * opts.volume (default 1), and plays.
--
-- setMusic("yard" | "round" | nil) crossfades over Sounds.MUSIC_FADE with Kit.tween on Volume: the old music fades to
-- 0 and stops, the new one starts at 0 and rises to its Sounds.volume. start() plays the music of the current mode
-- and follows RoundController.modeChanged, and preloads every Sound it made (ContentProvider:PreloadAsync, in its own
-- thread, through pcall).
--
-- Requiring this module touches no player, camera, PlayerGui or SoundService instance (the chunk 2 rule); only init and
-- start do. Every engine call goes through pcall, and no handler throws.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Sounds = require(ReplicatedStorage.Shared.Config.Sounds)

local Kit = require(script.Parent.Parent.UI.Kit)
local Theme = require(script.Parent.Parent.UI.Theme)
local RoundController = require(script.Parent.RoundController)

export type Music = "yard" | "round"

-- The instance names of section 4.9.
local GROUP_NAMES: { [Sounds.Group]: string } = {
	Ui = "GlowyardUi",
	Sfx = "GlowyardSfx",
	Music = "GlowyardMusic",
}
local FOLDER_NAME = "GlowyardSounds"
-- Sounds per key: a pool for effects, one looped Sound for music.
local POOL_SIZE = 3
local MUSIC_KEYS: { [Music]: Sounds.Key } = { yard = "musicYard", round = "musicRound" }

local SoundController = {}

local initialized = false
local started = false
-- Each key's Sounds, and the index of the one that played last.
local pools: { [Sounds.Key]: { Sound } } = {}
local turns: { [Sounds.Key]: number } = {}
-- os.clock() of each key's last play.
local lastPlayed: { [Sounds.Key]: number } = {}
-- Every Sound made, for the preload.
local made: { Instance } = {}
local currentMusic: Music? = nil

local function isMusic(key: Sounds.Key): boolean
	return Sounds.group[key] == "Music"
end

-- Sounds.volume[key], or 1 for a key with no volume of its own.
local function baseVolume(key: Sounds.Key): number
	local volume = Sounds.volume[key]
	return if type(volume) == "number" then volume else 1
end

local function makeGroups(soundService: Instance): { [Sounds.Group]: SoundGroup }
	local groups: { [Sounds.Group]: SoundGroup } = {}
	for group, name in GROUP_NAMES do
		local soundGroup = Instance.new("SoundGroup")
		soundGroup.Name = name
		soundGroup.Volume = Sounds.GROUP_VOLUME[group] or 1
		soundGroup.Parent = soundService
		groups[group] = soundGroup
	end
	return groups
end

local function makePool(key: Sounds.Key, id: string, group: SoundGroup?, folder: Folder)
	local music = isMusic(key)
	local count = if music then 1 else POOL_SIZE
	local pool: { Sound } = {}
	for index = 1, count do
		local sound = Instance.new("Sound")
		sound.Name = `{key}_{index}`
		sound.SoundId = id
		sound.Volume = if music then 0 else baseVolume(key)
		sound.Looped = music
		sound.SoundGroup = group
		sound.Parent = folder
		table.insert(pool, sound)
		table.insert(made, sound)
	end
	pools[key] = pool
	turns[key] = 0
end

-- The SoundGroups, the folder and a pool for every key with an id; then Kit's sound player. Idempotent.
function SoundController.init()
	if initialized then
		return
	end
	initialized = true
	local ok = pcall(function()
		local soundService = game:GetService("SoundService")
		local groups = makeGroups(soundService)
		local folder = Instance.new("Folder")
		folder.Name = FOLDER_NAME
		for _, key in Sounds.KEYS do
			local id = Sounds.id(key)
			if id ~= "" then
				makePool(key, id, groups[Sounds.group[key]], folder)
			end
		end
		folder.Parent = soundService
	end)
	if not ok then
		-- Nothing to play: play() finds no pool and stays silent.
		pools = {}
	end
	Kit.setSoundPlayer(SoundController.play)
end

-- Plays `key` (Kit.playSound hands its calls here). Silent for an id of "", a key without a pool, or a repeat within
-- Sounds.MIN_GAP seconds. Never throws.
function SoundController.play(key: Sounds.Key, opts: Kit.SoundOpts?)
	pcall(function()
		if Sounds.id(key) == "" then
			return
		end
		local pool = pools[key]
		if pool == nil or #pool == 0 then
			return
		end
		local now = os.clock()
		local last = lastPlayed[key]
		if last ~= nil and now - last < Sounds.MIN_GAP then
			return
		end
		lastPlayed[key] = now
		local turn = (turns[key] or 0) % #pool + 1
		turns[key] = turn
		local sound = pool[turn]
		local pitch = if opts ~= nil and opts.pitch ~= nil then opts.pitch else 1
		local scale = if opts ~= nil and opts.volume ~= nil then opts.volume else 1
		sound.PlaybackSpeed = pitch
		sound.Volume = baseVolume(key) * scale
		pcall(sound.Play, sound)
	end)
end

-- The looped Sound of a music, or nil when its id is "" (silence) or init has not run.
local function musicSound(which: Music?): Sound?
	if which == nil then
		return nil
	end
	local key = MUSIC_KEYS[which]
	if key == nil or Sounds.id(key) == "" then
		return nil
	end
	local pool = pools[key]
	return if pool ~= nil then pool[1] else nil
end

local function isPlaying(sound: Sound): boolean
	local ok, playing = pcall(function(): boolean
		return sound.IsPlaying
	end)
	return ok and playing == true
end

-- Crossfades to the music of `which` ("yard", "round", or nil for none) over Sounds.MUSIC_FADE. Never throws.
function SoundController.setMusic(which: Music?)
	if which == currentMusic then
		return
	end
	local old = musicSound(currentMusic)
	currentMusic = which
	local fade = Sounds.MUSIC_FADE
	local new = musicSound(which)
	if old ~= nil and old ~= new then
		local fading: Sound = old
		pcall(Kit.tween, fading, fade, { Volume = 0 }, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut)
		-- Stopped once faded, unless a newer change has made it the music again (its rise supersedes the fade).
		task.delay(fade + Theme.motion.restGuard, function()
			if musicSound(currentMusic) ~= fading then
				pcall(fading.Stop, fading)
			end
		end)
	end
	if new ~= nil then
		local rising: Sound = new
		local key = if which ~= nil then MUSIC_KEYS[which] else nil
		if not isPlaying(rising) then
			pcall(function()
				rising.Volume = 0
			end)
			pcall(rising.Play, rising)
		end
		pcall(
			Kit.tween,
			rising,
			fade,
			{ Volume = if key ~= nil then baseVolume(key) else 0 },
			Enum.EasingStyle.Sine,
			Enum.EasingDirection.InOut
		)
	end
end

-- The music now: "yard", "round" or nil.
function SoundController.music(): string?
	return currentMusic
end

-- Pass 2 (D59, build/pass2/spec.md 3.6): applies the player's sound settings, music and all other sounds. A no-op
-- stub from the pass 2 scaffold (6.2 item 12), so p5_shell can call it before P4 lands; P4 writes the body.
function SoundController.applySettings(_s: { music: boolean, sounds: boolean }) end

-- The music of the current mode, then the music of every mode change; the preload in its own thread. Idempotent.
function SoundController.start()
	if started then
		return
	end
	started = true
	local function follow(mode: string)
		pcall(SoundController.setMusic, if mode == "round" then "round" else "yard")
	end
	follow(RoundController.mode())
	RoundController.modeChanged:connect(follow)
	local list = table.clone(made)
	task.spawn(function()
		pcall(function()
			game:GetService("ContentProvider"):PreloadAsync(list)
		end)
	end)
end

return SoundController
