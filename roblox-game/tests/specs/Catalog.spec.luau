--!strict
local TestKit = require("../lib/TestKit")
local Balance = require("../../src/shared/Config/Balance")
local Catalog = require("../../src/shared/Config/Catalog")
local Format = require("../../src/shared/Util/Format")

type Def = Catalog.PassDef

local function sortedKeys(dictionary: { [string]: any }): { string }
	local keys: { string } = {}
	for key in dictionary do
		table.insert(keys, key)
	end
	table.sort(keys)
	return keys
end

local function sorted(list: { string }): { string }
	local copy = table.clone(list)
	table.sort(copy)
	return copy
end

-- Every definition of both kinds, for checks that apply to all of them.
local function everything(): { Def }
	local all: { Def } = {}
	for _, def in Catalog.passes do
		table.insert(all, def)
	end
	for _, def in Catalog.products do
		table.insert(all, def)
	end
	return all
end

return function(t: TestKit.TestKit)
	t.describe("Catalog contents", function()
		t.it("lists the four passes of the Monetization note with their suggested prices", function()
			t.expect(sortedKeys(Catalog.passes)).toEqual({
				"blueprint_book",
				"double_glow",
				"long_lantern",
				"spectrum_pack",
			})
			t.expect(Catalog.passes.double_glow.name).toBe("Double Glow")
			t.expect(Catalog.passes.double_glow.price).toBe(249)
			t.expect(Catalog.passes.long_lantern.name).toBe("Long Night Lantern")
			t.expect(Catalog.passes.long_lantern.price).toBe(149)
			t.expect(Catalog.passes.spectrum_pack.name).toBe("Spectrum Pack")
			t.expect(Catalog.passes.spectrum_pack.price).toBe(129)
			t.expect(Catalog.passes.blueprint_book.name).toBe("Blueprint Book")
			t.expect(Catalog.passes.blueprint_book.price).toBe(99)
		end)

		t.it("lists the five products of the Monetization note with their suggested prices", function()
			t.expect(sortedKeys(Catalog.products)).toEqual({
				"light_beacon",
				"skip_15m",
				"skip_1h",
				"skip_8h",
				"starter_kit",
			})
			t.expect(Catalog.products.starter_kit.name).toBe("Starter Kit")
			t.expect(Catalog.products.starter_kit.price).toBe(79)
			t.expect(Catalog.products.light_beacon.name).toBe("Light the Beacon")
			t.expect(Catalog.products.light_beacon.price).toBe(59)
			t.expect(Catalog.products.skip_15m.name).toBe("Time Skip 15 min")
			t.expect(Catalog.products.skip_15m.price).toBe(10)
			t.expect(Catalog.products.skip_1h.name).toBe("Time Skip 1 hour")
			t.expect(Catalog.products.skip_1h.price).toBe(39)
			t.expect(Catalog.products.skip_8h.name).toBe("Time Skip 8 hours")
			t.expect(Catalog.products.skip_8h.price).toBe(149)
		end)

		t.it("has every id at 0 until the items exist on Creator Hub", function()
			for _, def in everything() do
				t.expect(def.id).toBe(0)
			end
		end)

		t.it("stores each definition under its own key", function()
			for key, def in Catalog.passes do
				t.expect(def.key).toBe(key)
			end
			for key, def in Catalog.products do
				t.expect(def.key).toBe(key)
			end
		end)

		t.it("never uses one key for both a pass and a product", function()
			for key in Catalog.passes do
				t.expect(Catalog.products[key]).toBeNil()
			end
		end)

		t.it("gives every item a name, a description and a whole positive suggested price", function()
			for _, def in everything() do
				t.expect(type(def.name)).toBe("string")
				t.expect(#def.name).toBeGreaterThan(0)
				t.expect(#def.name).toBeAtMost(50)
				t.expect(type(def.description)).toBe("string")
				t.expect(#def.description).toBeGreaterThan(20)
				t.expect(#def.description).toBeAtMost(240)
				t.expect(def.price % 1).toBe(0)
				t.expect(def.price).toBeGreaterThan(0)
			end
		end)

		t.it("has keys that are safe as state keys, attribute suffixes and analytics SKUs", function()
			for _, def in everything() do
				t.expect(string.match(def.key, "^[a-z][a-z0-9_]*$")).toBe(def.key)
				t.expect(#def.key).toBeAtMost(32)
			end
		end)

		t.it("lists every key exactly once in the display order", function()
			t.expect(sorted(Catalog.passOrder)).toEqual(sortedKeys(Catalog.passes))
			t.expect(sorted(Catalog.productOrder)).toEqual(sortedKeys(Catalog.products))
		end)
	end)

	t.describe("Catalog copy", function()
		t.it("never states a price: what a player pays is fetched live", function()
			for _, def in everything() do
				local text = string.lower(def.name .. " " .. def.description)
				t.expect(string.find(text, "robux", 1, true)).toBeNil()
				t.expect(string.find(text, "r$", 1, true)).toBeNil()
				t.expect(string.find(text, tostring(def.price), 1, true)).toBeNil()
			end
		end)

		t.it("uses no pressure wording", function()
			local banned = {
				"last chance",
				"limited",
				"hurry",
				"only today",
				"sale",
				"% off",
				"best value",
				"don't miss",
				"now!",
				"lucky",
				"chance",
				"random",
			}
			for _, def in everything() do
				local text = string.lower(def.name .. " " .. def.description)
				for _, phrase in banned do
					t.expect(string.find(text, phrase, 1, true)).toBeNil()
				end
			end
		end)

		t.it("is plain ASCII, so it needs no font fallback and saves anywhere", function()
			for _, def in everything() do
				t.expect(string.find(def.name .. def.description, "[^\32-\126]")).toBeNil()
			end
		end)

		t.it("quotes the Double Glow multiplier the game applies", function()
			t.expect(Balance.multiplier.doubleGlowPass).toBe(2)
			t.expect(Catalog.passes.double_glow.description).toContain("doubled")
		end)

		t.it("quotes the Lantern hours the game applies", function()
			local text = Catalog.passes.long_lantern.description
			t.expect(text).toContain(`{Balance.lantern.passHours} hours`)
			t.expect(text).toContain(`instead of {Balance.lantern.hours}`)
		end)

		t.it("quotes the Starter Kit contents the game grants", function()
			local kit = Balance.starterKit
			local text = Catalog.products.starter_kit.description
			t.expect(text).toContain(`{kit.mirrors} mirrors`)
			t.expect(text).toContain(`{kit.lenses} lens`)
			t.expect(text).toContain(`{Format.commas(kit.glow)} Glow`)
			t.expect(text).toContain("Once per account")
		end)

		t.it("quotes the bought Aurora's length, effect and queue cap", function()
			local beacon = Balance.beacon
			local text = Catalog.products.light_beacon.description
			t.expect(text).toContain(`{beacon.boughtAuroraSeconds / 60} minute Aurora`)
			t.expect(text).toContain(`{beacon.queueCapSeconds / 60} minutes`)
			t.expect(Balance.multiplier.aurora).toBe(2)
			t.expect(text).toContain("doubles")
		end)

		t.it("names each Time Skip by the time it grants", function()
			local expected = {
				skip_15m = { seconds = 15 * 60, phrase = "15 minutes", name = "15 min" },
				skip_1h = { seconds = 3600, phrase = "1 hour", name = "1 hour" },
				skip_8h = { seconds = 8 * 3600, phrase = "8 hours", name = "8 hours" },
			}
			for key, want in expected do
				t.expect(Balance.timeSkip[key]).toBe(want.seconds)
				t.expect(Catalog.products[key].description).toContain(want.phrase)
				t.expect(Catalog.products[key].name).toContain(want.name)
			end
		end)

		t.it("has a product for every Time Skip in Balance and no skip product without one", function()
			for key in Balance.timeSkip do
				t.expect(Catalog.products[key] ~= nil).toBe(true)
			end
			for key in Catalog.products do
				if string.sub(key, 1, 5) == "skip_" then
					t.expect(Balance.timeSkip[key] ~= nil).toBe(true)
				end
			end
		end)
	end)

	t.describe("Catalog lookups", function()
		t.it("finds nothing for id 0, although every unconfigured item has it", function()
			t.expect(Catalog.passById(0)).toBeNil()
			t.expect(Catalog.productById(0)).toBeNil()
		end)

		t.it("finds nothing for an id nobody has", function()
			t.expect(Catalog.passById(123456)).toBeNil()
			t.expect(Catalog.productById(123456)).toBeNil()
			t.expect(Catalog.passById(-1)).toBeNil()
			t.expect(Catalog.productById(0.5)).toBeNil()
		end)

		t.it("finds an item once its id is filled in, and only in its own kind", function()
			local pass = Catalog.passes.double_glow
			local product = Catalog.products.skip_1h
			pass.id = 111
			product.id = 222
			local foundPass, foundProduct = Catalog.passById(111), Catalog.productById(222)
			local crossPass, crossProduct = Catalog.passById(222), Catalog.productById(111)
			local zeroPass, zeroProduct = Catalog.passById(0), Catalog.productById(0)
			pass.id = 0
			product.id = 0

			t.expect(foundPass == pass).toBe(true)
			t.expect(foundProduct == product).toBe(true)
			t.expect(crossPass).toBeNil()
			t.expect(crossProduct).toBeNil()
			-- The other items still carry 0 and must stay unreachable.
			t.expect(zeroPass).toBeNil()
			t.expect(zeroProduct).toBeNil()
		end)
	end)
end
