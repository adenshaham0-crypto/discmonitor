--!strict
local TableUtil = require("../../src/shared/Util/TableUtil")
local TestKit = require("../lib/TestKit")

return function(t: TestKit.TestKit)
	t.describe("TableUtil", function()
		t.describe("deepCopy", function()
			t.it("returns non-table values as they are", function()
				t.expect(TableUtil.deepCopy(5)).toBe(5)
				t.expect(TableUtil.deepCopy("text")).toBe("text")
				t.expect(TableUtil.deepCopy(false)).toBe(false)
				t.expect(TableUtil.deepCopy(nil)).toBeNil()
			end)

			t.it("copies every level into new tables", function()
				local original = {
					coins = 10,
					settings = { music = true, volume = { master = 0.5 } },
					inventory = { { id = "sword", level = 2 }, { id = "shield", level = 1 } },
				}
				local copy = TableUtil.deepCopy(original)
				t.expect(copy).toEqual(original)
				t.expect(copy == original).toBe(false)
				t.expect(copy.settings == original.settings).toBe(false)
				t.expect(copy.settings.volume == original.settings.volume).toBe(false)
				t.expect(copy.inventory == original.inventory).toBe(false)
				t.expect(copy.inventory[1] == original.inventory[1]).toBe(false)
			end)

			t.it("isolates the copy from later changes to the original, and the reverse", function()
				local original = { stats = { level = 1 }, list = { 1, 2, 3 } }
				local copy = TableUtil.deepCopy(original)
				original.stats.level = 99
				table.insert(original.list, 4)
				copy.stats.extra = true
				t.expect(copy.stats.level).toBe(1)
				t.expect(copy.list).toEqual({ 1, 2, 3 })
				t.expect((original.stats :: any).extra).toBeNil()
			end)

			t.it("keeps array order and length, and non-string keys", function()
				local original: { [any]: any } = { list = { "a", "b", "c" }, [5] = "five", [true] = { flag = 1 } }
				local copy = TableUtil.deepCopy(original)
				t.expect(#copy.list).toBe(3)
				t.expect(copy.list).toEqual({ "a", "b", "c" })
				t.expect(copy[5]).toBe("five")
				t.expect(copy[true]).toEqual({ flag = 1 })
			end)

			t.it("copies empty tables", function()
				local original = { empty = {} }
				local copy = TableUtil.deepCopy(original)
				t.expect(copy).toEqual({ empty = {} })
				t.expect(copy.empty == original.empty).toBe(false)
			end)

			t.it("returns a mutable copy of a frozen template", function()
				local frozen = table.freeze({ nested = table.freeze({ value = 1 }) })
				local copy: any = TableUtil.deepCopy(frozen)
				copy.nested.value = 2
				copy.added = true
				t.expect(copy).toEqual({ nested = { value = 2 }, added = true })
				t.expect(frozen.nested.value).toBe(1)
			end)
		end)

		t.describe("deepEqual", function()
			t.it("compares primitives by value", function()
				t.expect(TableUtil.deepEqual(1, 1)).toBe(true)
				t.expect(TableUtil.deepEqual("a", "a")).toBe(true)
				t.expect(TableUtil.deepEqual(nil, nil)).toBe(true)
				t.expect(TableUtil.deepEqual(1, 2)).toBe(false)
				t.expect(TableUtil.deepEqual(1, "1")).toBe(false)
				t.expect(TableUtil.deepEqual(false, nil)).toBe(false)
				t.expect(TableUtil.deepEqual(0, false)).toBe(false)
			end)

			t.it("compares tables by content at every depth", function()
				t.expect(TableUtil.deepEqual({}, {})).toBe(true)
				t.expect(TableUtil.deepEqual({ 1, 2, 3 }, { 1, 2, 3 })).toBe(true)
				t.expect(TableUtil.deepEqual({ a = { b = { c = 1 } } }, { a = { b = { c = 1 } } })).toBe(true)
				t.expect(TableUtil.deepEqual({ a = { b = { c = 1 } } }, { a = { b = { c = 2 } } })).toBe(false)
				local shared = { x = 1 }
				t.expect(TableUtil.deepEqual(shared, shared)).toBe(true)
			end)

			t.it("notices a missing or extra key on either side", function()
				t.expect(TableUtil.deepEqual({ a = 1 }, { a = 1, b = 2 })).toBe(false)
				t.expect(TableUtil.deepEqual({ a = 1, b = 2 }, { a = 1 })).toBe(false)
				t.expect(TableUtil.deepEqual({ 1, 2 }, { 1, 2, 3 })).toBe(false)
				t.expect(TableUtil.deepEqual({ 1, 2, 3 }, { 1, 2 })).toBe(false)
				t.expect(TableUtil.deepEqual({ a = false }, {})).toBe(false)
				t.expect(TableUtil.deepEqual({}, { a = false })).toBe(false)
			end)

			t.it("does not equate a table with a non-table", function()
				t.expect(TableUtil.deepEqual({}, nil)).toBe(false)
				t.expect(TableUtil.deepEqual(nil, {})).toBe(false)
				t.expect(TableUtil.deepEqual({ 1 }, 1)).toBe(false)
				t.expect(TableUtil.deepEqual({ a = {} }, { a = 0 })).toBe(false)
			end)

			t.it("is order-sensitive for arrays", function()
				t.expect(TableUtil.deepEqual({ 1, 2 }, { 2, 1 })).toBe(false)
			end)
		end)

		t.describe("reconcile", function()
			t.it("fills missing keys and returns the target", function()
				local target = { coins = 5 }
				local result = TableUtil.reconcile(target, { coins = 0, gems = 0, name = "Player" })
				t.expect(result == target).toBe(true)
				t.expect(target).toEqual({ coins = 5, gems = 0, name = "Player" })
			end)

			t.it("never overwrites an existing value, even a falsy one", function()
				local target = { muted = false, coins = 0, name = "" }
				TableUtil.reconcile(target, { muted = true, coins = 100, name = "Default" })
				t.expect(target).toEqual({ muted = false, coins = 0, name = "" })
			end)

			t.it("recurses into nested dictionaries", function()
				local target = { settings = { music = false, audio = { master = 0.2 } } }
				TableUtil.reconcile(target, {
					settings = { music = true, sfx = true, audio = { master = 1, voice = 1 } },
				})
				t.expect(target).toEqual({
					settings = { music = false, sfx = true, audio = { master = 0.2, voice = 1 } },
				})
			end)

			t.it("fills a nested dictionary that exists but is empty", function()
				local target = { settings = {} }
				TableUtil.reconcile(target, { settings = { music = true } })
				t.expect(target).toEqual({ settings = { music = true } })
			end)

			t.it("inserts deep copies so nothing is shared with the template or another player", function()
				local template = { stats = { level = 1, perks = { "starter" } }, receipts = {} }
				local alice = TableUtil.reconcile({}, template)
				local bob = TableUtil.reconcile({}, template)

				t.expect(alice.stats == template.stats).toBe(false)
				t.expect(alice.stats.perks == template.stats.perks).toBe(false)
				t.expect(alice.receipts == template.receipts).toBe(false)
				t.expect(alice.stats == bob.stats).toBe(false)
				t.expect(alice.receipts == bob.receipts).toBe(false)

				alice.stats.level = 50
				table.insert(alice.stats.perks, "vip")
				table.insert(alice.receipts, "purchase-1")
				t.expect(template).toEqual({ stats = { level = 1, perks = { "starter" } }, receipts = {} })
				t.expect(bob).toEqual({ stats = { level = 1, perks = { "starter" } }, receipts = {} })
			end)

			t.it("deep-copies values inserted inside an existing nested dictionary", function()
				local template = { settings = { keybinds = { jump = "Space" } } }
				local target: any = { settings = {} }
				TableUtil.reconcile(target, template)
				t.expect(target.settings.keybinds == template.settings.keybinds).toBe(false)
				target.settings.keybinds.jump = "W"
				t.expect(template.settings.keybinds.jump).toBe("Space")
			end)

			t.it("leaves an existing array untouched", function()
				local shorter = { items = { "a" } }
				TableUtil.reconcile(shorter, { items = { "x", "y", "z" } })
				t.expect(shorter).toEqual({ items = { "a" } })

				-- A template that became a dictionary must not add string keys to a saved array:
				-- a mixed table cannot be stored in a DataStore.
				local retyped = { items = { "a", "b" } }
				TableUtil.reconcile(retyped, { items = { capacity = 10 } })
				t.expect(retyped).toEqual({ items = { "a", "b" } })

				local nested = { rows = { { id = 1 }, { id = 2 } } }
				TableUtil.reconcile(nested, { rows = { { id = 0, tag = "new" } } })
				t.expect(nested).toEqual({ rows = { { id = 1 }, { id = 2 } } })
			end)

			t.it("does not splice template array entries into an existing empty table", function()
				local target = { receipts = {}, order = {} }
				TableUtil.reconcile(target, { receipts = { "default-id" }, order = { 3, 2, 1 } })
				t.expect(target).toEqual({ receipts = {}, order = {} })
			end)

			t.it("copies a whole array when the key is missing", function()
				local template = { order = { 3, 2, 1 } }
				local target = TableUtil.reconcile({}, template)
				t.expect(target).toEqual({ order = { 3, 2, 1 } })
				t.expect(target.order == template.order).toBe(false)
			end)

			t.it("leaves the target alone when it is itself an array or a mixed table", function()
				local list = { "a", "b" }
				TableUtil.reconcile(list, { extra = true })
				t.expect(list).toEqual({ "a", "b" })

				local mixed = { "a", name = "x" }
				TableUtil.reconcile(mixed, { extra = true })
				t.expect(mixed).toEqual({ "a", name = "x" })
			end)

			t.it("ignores non-string template keys", function()
				local target = { name = "x" }
				TableUtil.reconcile(target, { [1] = "one", [true] = "yes", gems = 3 })
				t.expect(target).toEqual({ name = "x", gems = 3 })
			end)

			t.it("keeps the existing value when the types disagree", function()
				local target = { settings = 5, coins = { legacy = true } }
				TableUtil.reconcile(target, { settings = { music = true }, coins = 0 })
				t.expect(target).toEqual({ settings = 5, coins = { legacy = true } })
			end)

			t.it("never modifies the template and is idempotent", function()
				local template = { a = 1, nested = { b = 2, list = { 1, 2 } } }
				local snapshot = TableUtil.deepCopy(template)
				local target = { nested = { extra = true } }
				TableUtil.reconcile(target, template)
				local afterFirst = TableUtil.deepCopy(target)
				TableUtil.reconcile(target, template)
				t.expect(target).toEqual(afterFirst)
				t.expect(target).toEqual({ a = 1, nested = { b = 2, list = { 1, 2 }, extra = true } })
				t.expect(template).toEqual(snapshot)
			end)

			t.it("accepts a frozen template", function()
				local template = table.freeze({ stats = table.freeze({ level = 1 }) })
				local target = TableUtil.reconcile({}, template :: any)
				target.stats.level = 2
				t.expect(target.stats.level).toBe(2)
				t.expect(template.stats.level).toBe(1)
			end)
		end)

		t.describe("count", function()
			t.it("counts every key", function()
				t.expect(TableUtil.count({})).toBe(0)
				t.expect(TableUtil.count({ 1, 2, 3 })).toBe(3)
				t.expect(TableUtil.count({ a = 1, b = 2 })).toBe(2)
				t.expect(TableUtil.count({ 1, 2, a = 1, [10] = true })).toBe(4)
				t.expect(TableUtil.count({ a = false })).toBe(1)
			end)
		end)

		t.describe("keys", function()
			t.it("returns string keys sorted", function()
				t.expect(TableUtil.keys({ pear = 1, apple = 2, mango = 3, banana = 4 })).toEqual({
					"apple",
					"banana",
					"mango",
					"pear",
				})
			end)

			t.it("returns number keys sorted numerically", function()
				t.expect(TableUtil.keys({ [10] = "a", [2] = "b", [-1] = "c", [33] = "d", [2.5] = "e" })).toEqual({
					-1,
					2,
					2.5,
					10,
					33,
				})
				t.expect(TableUtil.keys({ "x", "y", "z" })).toEqual({ 1, 2, 3 })
			end)

			t.it("returns every key of a mixed table, in no promised order", function()
				local keys = TableUtil.keys({ "first", name = "x", [true] = 1 } :: { [any]: any })
				t.expect(#keys).toBe(3)
				t.expect(keys).toContain(1)
				t.expect(keys).toContain("name")
				t.expect(keys).toContain(true)
			end)

			t.it("returns keys that cannot be sorted without erroring", function()
				local keys = TableUtil.keys({ [true] = 1, [false] = 2 })
				t.expect(#keys).toBe(2)
				t.expect(keys).toContain(true)
				t.expect(keys).toContain(false)
			end)

			t.it("returns an empty list for an empty table", function()
				t.expect(TableUtil.keys({})).toEqual({})
			end)
		end)

		t.describe("isArray", function()
			t.it("accepts tables whose keys are exactly 1..n", function()
				t.expect(TableUtil.isArray({})).toBe(true)
				t.expect(TableUtil.isArray({ 1, 2, 3 })).toBe(true)
				t.expect(TableUtil.isArray({ "only" })).toBe(true)
				t.expect(TableUtil.isArray({ false, false })).toBe(true)
				t.expect(TableUtil.isArray({ { 1 }, { 2 } })).toBe(true)
			end)

			t.it("rejects dictionaries, mixed tables and sparse arrays", function()
				t.expect(TableUtil.isArray({ a = 1 })).toBe(false)
				t.expect(TableUtil.isArray({ 1, 2, a = 1 })).toBe(false)
				t.expect(TableUtil.isArray({ [1] = "a", [3] = "c" })).toBe(false)
				t.expect(TableUtil.isArray({ [2] = "b" })).toBe(false)
				t.expect(TableUtil.isArray({ [0] = "zero" })).toBe(false)
				t.expect(TableUtil.isArray({ [1.5] = "half" })).toBe(false)
				t.expect(TableUtil.isArray({ [1] = "a", [2] = "b", [4] = "d" })).toBe(false)
			end)
		end)
	end)
end
