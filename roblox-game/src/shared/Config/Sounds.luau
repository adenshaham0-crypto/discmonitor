--!strict
-- Sounds: every sound of the game by key, with its group, volume and asset id (build/polish/spec.md 2.9 and 4.2).
--
-- Pure data, so a spec can check it and SMOKE-1 can sweep it. Kit.playSound(key) logs the call and hands it to the
-- player SoundController registers; SoundController plays nothing for a key whose id is "" (silence). The ids are
-- the Creator Store picks of build/polish/sounds.md (D44); an engine probe on DEV v17 loaded all 21 distinct ids.
-- They ship on DEV so the owner can hear them, and the owner approves or swaps each before any public release
-- (D57). Swap an id only after probing it in the engine: an id that cannot load writes an Error.

local Sounds = {}

export type Key =
	"uiSelect"
	| "uiButton"
	| "uiOpen"
	| "uiBack"
	| "place"
	| "flip"
	| "pickup"
	| "refuse"
	| "lit"
	| "chain"
	| "buy"
	| "coins"
	| "countBeep"
	| "go"
	| "tick"
	| "medalNone"
	| "medalBronze"
	| "medalSilver"
	| "medalGold"
	| "medalSun"
	| "musicYard"
	| "musicRound"

export type Group = "Ui" | "Sfx" | "Music"

-- The 22 keys, in the order of the Key type (and of build/polish/sounds.md).
Sounds.KEYS = {
	"uiSelect",
	"uiButton",
	"uiOpen",
	"uiBack",
	"place",
	"flip",
	"pickup",
	"refuse",
	"lit",
	"chain",
	"buy",
	"coins",
	"countBeep",
	"go",
	"tick",
	"medalNone",
	"medalBronze",
	"medalSilver",
	"medalGold",
	"medalSun",
	"musicYard",
	"musicRound",
} :: { Key }

-- "" is silence; otherwise "rbxassetid://<digits>". medalNone reuses uiBack's sound.
Sounds.ids = {
	uiSelect = "rbxassetid://10066968815",
	uiButton = "rbxassetid://10128760939",
	uiOpen = "rbxassetid://10066931761",
	uiBack = "rbxassetid://10066914500",
	place = "rbxassetid://9114596112",
	flip = "rbxassetid://9120709477",
	pickup = "rbxassetid://10128766965",
	refuse = "rbxassetid://17208353912",
	lit = "rbxassetid://9116394545",
	chain = "rbxassetid://9126073001",
	buy = "rbxassetid://10066947742",
	coins = "rbxassetid://9113849492",
	countBeep = "rbxassetid://9116731116",
	go = "rbxassetid://9126073318",
	tick = "rbxassetid://9119717523",
	medalNone = "rbxassetid://10066914500",
	medalBronze = "rbxassetid://9040172794",
	medalSilver = "rbxassetid://9040172806",
	medalGold = "rbxassetid://1844692556",
	medalSun = "rbxassetid://1845411858",
	musicYard = "rbxassetid://121364462444914",
	musicRound = "rbxassetid://138643244821938",
} :: { [Key]: string }

Sounds.group = {
	uiSelect = "Ui",
	uiButton = "Ui",
	uiOpen = "Ui",
	uiBack = "Ui",
	place = "Sfx",
	flip = "Sfx",
	pickup = "Sfx",
	refuse = "Sfx",
	lit = "Sfx",
	chain = "Sfx",
	buy = "Sfx",
	coins = "Sfx",
	countBeep = "Sfx",
	go = "Sfx",
	tick = "Sfx",
	medalNone = "Sfx",
	medalBronze = "Sfx",
	medalSilver = "Sfx",
	medalGold = "Sfx",
	medalSun = "Sfx",
	musicYard = "Music",
	musicRound = "Music",
} :: { [Key]: Group }

-- Each sound's own volume, 0..1 (section 2.9). SoundController multiplies it by the call's `volume`.
Sounds.volume = {
	uiSelect = 0.5,
	uiButton = 0.5,
	uiOpen = 0.5,
	uiBack = 0.5,
	place = 0.6,
	flip = 0.6,
	pickup = 0.6,
	refuse = 0.6,
	lit = 0.7,
	chain = 0.7,
	buy = 0.6,
	coins = 0.4,
	countBeep = 0.6,
	go = 0.7,
	tick = 0.5,
	medalNone = 0.7,
	medalBronze = 0.7,
	medalSilver = 0.7,
	medalGold = 0.7,
	medalSun = 0.7,
	musicYard = 0.35,
	musicRound = 0.35,
} :: { [Key]: number }

-- The volume of each SoundGroup. Typed with an indexer, so a caller can index it with a Group and loop over it.
Sounds.GROUP_VOLUME = { Ui = 0.5, Sfx = 0.7, Music = 0.35 } :: { [Group]: number }
-- Seconds of the crossfade between the yard and the round music.
Sounds.MUSIC_FADE = 1.5
-- Seconds within which the same key does not play again.
Sounds.MIN_GAP = 0.05
-- The rise in pitch per crystal of an ignition chain, and the link at which it stops rising.
Sounds.CHAIN_STEP = 0.06
Sounds.CHAIN_MAX = 8

local MEDAL_KEYS: { [string]: Key } = {
	none = "medalNone",
	bronze = "medalBronze",
	silver = "medalSilver",
	gold = "medalGold",
	sun = "medalSun",
}

-- The asset id of a key, "" for silence (and for a key that is not in the map).
function Sounds.id(key: Key): string
	return Sounds.ids[key] or ""
end

-- The PlaybackSpeed of link `index` of a chain: 1 + CHAIN_STEP * (min(index, CHAIN_MAX) - 1), so 1.00 to 1.42.
-- An index below 1 (or not a number) counts as 1.
function Sounds.chainPitch(index: number): number
	local i = if index == index and index >= 1 then index else 1
	return 1 + Sounds.CHAIN_STEP * (math.min(i, Sounds.CHAIN_MAX) - 1)
end

-- The key a round's medal plays: "none" -> "medalNone", ... "sun" -> "medalSun". An unknown medal plays medalNone.
function Sounds.medalKey(medal: string): Key
	return MEDAL_KEYS[medal] or "medalNone"
end

return Sounds
