--!strict
-- The sound map (build/polish/spec.md 2.9 and 4.2): 22 keys, each with a group, a volume and an id that is silence
-- or an asset id; the chain pitch; the medal keys.
local Sounds = require("../../src/shared/Config/Sounds")
local TestKit = require("../lib/TestKit")

local ORDER = {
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
}

local VOLUME = {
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
}

return function(t: TestKit.TestKit)
	t.describe("Sounds keys", function()
		t.it("lists the 22 keys once each, in the spec's order", function()
			t.expect(#Sounds.KEYS).toBe(22)
			t.expect(Sounds.KEYS).toEqual(ORDER)
		end)

		t.it("gives every key a group, a volume in 0..1 and an id that is silence or an asset id", function()
			local ids = Sounds.ids :: { [string]: string }
			local groups = Sounds.group :: { [string]: string }
			local volumes = Sounds.volume :: { [string]: number }
			for _, key in Sounds.KEYS do
				local group = groups[key]
				t.expect(group == "Ui" or group == "Sfx" or group == "Music").toBe(true)
				local volume = volumes[key]
				t.expect(type(volume)).toBe("number")
				t.expect(volume).toBeAtLeast(0)
				t.expect(volume).toBeAtMost(1)
				t.expect(volume).toBe((VOLUME :: { [string]: number })[key])
				local id = ids[key]
				t.expect(type(id)).toBe("string")
				t.expect(id == "" or string.match(id, "^rbxassetid://%d+$") ~= nil).toBe(true)
				t.expect(Sounds.id(key)).toBe(id)
			end
			-- No stray entries beyond the 22 keys.
			for _, map in { ids, groups, volumes } :: { { [string]: any } } do
				local count = 0
				for _ in map do
					count += 1
				end
				t.expect(count).toBe(22)
			end
		end)

		t.it("ships an asset id for every key, with medalNone reusing uiBack (D57)", function()
			for _, key in Sounds.KEYS do
				t.expect(string.match(Sounds.id(key), "^rbxassetid://%d+$") ~= nil).toBe(true)
			end
			t.expect(Sounds.id("medalNone")).toBe(Sounds.id("uiBack"))
			local distinct: { [string]: boolean } = {}
			local count = 0
			for _, key in Sounds.KEYS do
				local id = Sounds.id(key)
				if not distinct[id] then
					distinct[id] = true
					count += 1
				end
			end
			t.expect(count).toBe(21)
		end)

		t.it("puts the ui keys in Ui, the music in Music and everything else in Sfx", function()
			for _, key in Sounds.KEYS do
				local want = if string.sub(key, 1, 2) == "ui"
					then "Ui"
					elseif string.sub(key, 1, 5) == "music" then "Music"
					else "Sfx"
				t.expect(Sounds.group[key]).toBe(want)
			end
		end)

		t.it("has the group volumes and timings of section 2.9", function()
			t.expect(Sounds.GROUP_VOLUME).toEqual({ Ui = 0.5, Sfx = 0.7, Music = 0.35 })
			t.expect(Sounds.MUSIC_FADE).toBe(1.5)
			t.expect(Sounds.MIN_GAP).toBe(0.05)
			t.expect(Sounds.CHAIN_STEP).toBe(0.06)
			t.expect(Sounds.CHAIN_MAX).toBe(8)
		end)
	end)

	t.describe("Sounds.chainPitch", function()
		t.it("runs from 1.00 at the first link to 1.42 at the eighth and stays there", function()
			t.expect(Sounds.chainPitch(1)).toBe(1)
			t.expect(Sounds.chainPitch(2)).toBeCloseTo(1.06, 1e-12)
			t.expect(Sounds.chainPitch(8)).toBeCloseTo(1.42, 1e-12)
			t.expect(Sounds.chainPitch(20)).toBeCloseTo(1.42, 1e-12)
		end)

		t.it("treats an index below 1 as 1", function()
			t.expect(Sounds.chainPitch(0)).toBe(1)
			t.expect(Sounds.chainPitch(-5)).toBe(1)
			t.expect(Sounds.chainPitch(0 / 0)).toBe(1)
		end)

		t.it("never decreases", function()
			local previous = -math.huge
			for index = -2, 30 do
				local pitch = Sounds.chainPitch(index)
				t.expect(pitch).toBeAtLeast(previous)
				previous = pitch
			end
		end)
	end)

	t.describe("Sounds.medalKey", function()
		t.it("maps all five medals", function()
			t.expect(Sounds.medalKey("none")).toBe("medalNone")
			t.expect(Sounds.medalKey("bronze")).toBe("medalBronze")
			t.expect(Sounds.medalKey("silver")).toBe("medalSilver")
			t.expect(Sounds.medalKey("gold")).toBe("medalGold")
			t.expect(Sounds.medalKey("sun")).toBe("medalSun")
		end)
	end)
end
