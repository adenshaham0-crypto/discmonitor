--!strict
local Migrations = require("../../src/server/Logic/Migrations")
local TableUtil = require("../../src/shared/Util/TableUtil")
local TestKit = require("../lib/TestKit")

type Data = { [string]: any }

-- A list of migrations that records which ones ran, in order.
local function recording(count: number): ({ Migrations.Migration }, { number })
	local ran: { number } = {}
	local list: { Migrations.Migration } = {}
	for index = 1, count do
		list[index] = function(_data: Data)
			table.insert(ran, index)
		end
	end
	return list, ran
end

-- Realistic, idempotent upgrades: each checks whether its work is already done.
local function realMigrations(): { Migrations.Migration }
	return {
		-- 1: coins was renamed to glow
		function(data: Data)
			if data.coins ~= nil then
				data.glow = (data.glow or 0) + data.coins
				data.coins = nil
			end
		end,
		-- 2: inventory entries became tables
		function(data: Data)
			if type(data.items) == "table" then
				for index, item in data.items do
					if type(item) == "string" then
						data.items[index] = { id = item, level = 1 }
					end
				end
			end
		end,
		-- 3: a flag became a counter
		function(data: Data)
			if type(data.tutorial) == "boolean" then
				data.tutorial = if data.tutorial then 1 else 0
			end
		end,
	}
end

return function(t: TestKit.TestKit)
	t.describe("Migrations", function()
		t.describe("apply: which migrations run", function()
			t.it("runs every migration, in order, for version 0", function()
				local list, ran = recording(4)
				local _, version = Migrations.apply({}, 0, list, {})
				t.expect(ran).toEqual({ 1, 2, 3, 4 })
				t.expect(version).toBe(4)
			end)

			t.it("runs only the ones after fromVersion", function()
				local list, ran = recording(4)
				local _, version = Migrations.apply({}, 2, list, {})
				t.expect(ran).toEqual({ 3, 4 })
				t.expect(version).toBe(4)
			end)

			t.it("runs just the last one for a profile one version behind", function()
				local list, ran = recording(4)
				Migrations.apply({}, 3, list, {})
				t.expect(ran).toEqual({ 4 })
			end)

			t.it("runs nothing for a profile that is up to date", function()
				local list, ran = recording(4)
				local _, version = Migrations.apply({}, 4, list, {})
				t.expect(ran).toEqual({})
				t.expect(version).toBe(4)
			end)

			t.it("runs nothing for a profile from a newer server, and reports the version this server knows", function()
				local list, ran = recording(2)
				local _, version = Migrations.apply({}, 5, list, {})
				t.expect(ran).toEqual({})
				t.expect(version).toBe(2)
			end)

			t.it("returns version 0 and only reconciles when there are no migrations", function()
				local data, version = Migrations.apply({ a = 1 }, 0, {}, { a = 0, b = 2 })
				t.expect(version).toBe(0)
				t.expect(data).toEqual({ a = 1, b = 2 })
			end)

			t.it("runs everything again when the stored version cannot be trusted", function()
				for _, bad in { -1, -100, 1.5, 0 / 0, -math.huge } do
					local list, ran = recording(3)
					local _, version = Migrations.apply({}, bad, list, {})
					t.expect(ran).toEqual({ 1, 2, 3 })
					t.expect(version).toBe(3)
				end
				for _, bad in { "2", false, {} } :: { any } do
					local list, ran = recording(3)
					Migrations.apply({}, bad, list, {})
					t.expect(ran).toEqual({ 1, 2, 3 })
				end
			end)

			t.it("does not trust an infinite version either", function()
				local list, ran = recording(3)
				local _, version = Migrations.apply({}, math.huge, list, {})
				t.expect(ran).toEqual({ 1, 2, 3 })
				t.expect(version).toBe(3)
			end)

			t.it("runs nothing for a huge whole-number version", function()
				local list, ran = recording(3)
				Migrations.apply({}, 2 ^ 40, list, {})
				t.expect(ran).toEqual({})
			end)
		end)

		t.describe("apply: what happens to the data", function()
			t.it("changes the table it was given and returns it", function()
				local data: Data = { coins = 5 }
				local result = Migrations.apply(data, 0, realMigrations(), {})
				t.expect(result == data).toBe(true)
				t.expect(data).toEqual({ glow = 5 })
			end)

			t.it("hands each migration the result of the one before", function()
				local list: { Migrations.Migration } = {
					function(data: Data)
						data.steps = { "one" }
					end,
					function(data: Data)
						table.insert(data.steps, "two")
					end,
					function(data: Data)
						table.insert(data.steps, "three")
					end,
				}
				local data = Migrations.apply({}, 0, list, {})
				t.expect(data.steps).toEqual({ "one", "two", "three" })
			end)

			t.it("upgrades a version 0 profile through every step", function()
				local data: Data = { coins = 10, items = { "lamp", "rope" }, tutorial = true }
				local result, version =
					Migrations.apply(data, 0, realMigrations(), { glow = 0, items = {}, tutorial = 0 })
				t.expect(version).toBe(3)
				t.expect(result).toEqual({
					glow = 10,
					items = { { id = "lamp", level = 1 }, { id = "rope", level = 1 } },
					tutorial = 1,
				})
			end)

			t.it(
				"reconciles after the migrations, so a migration can supply a value the template would default",
				function()
					local list: { Migrations.Migration } = {
						function(data: Data)
							if data.name == nil then
								data.name = "migrated"
							end
						end,
					}
					local data = Migrations.apply({}, 0, list, { name = "default", extra = true })
					t.expect(data).toEqual({ name = "migrated", extra = true })
				end
			)

			t.it("lets an error in a migration reach the caller, with the data it had got to", function()
				local list: { Migrations.Migration } = {
					function(data: Data)
						data.first = true
					end,
					function(_data: Data)
						error("broken upgrade")
					end,
					function(data: Data)
						data.third = true
					end,
				}
				local data: Data = {}
				t.expect(function()
					Migrations.apply(data, 0, list, { filled = true })
				end).toThrow()
				-- Nothing after the failure ran: not the later migration, not the reconcile.
				t.expect(data).toEqual({ first = true })
			end)
		end)

		t.describe("apply: idempotence", function()
			t.it("gives the same data when the whole upgrade runs twice from version 0", function()
				local template = { glow = 0, items = {}, tutorial = 0, settings = { music = true } }
				local data: Data = { coins = 10, items = { "lamp" }, tutorial = false }
				Migrations.apply(data, 0, realMigrations(), template)
				local once = TableUtil.deepCopy(data)
				Migrations.apply(data, 0, realMigrations(), template)
				t.expect(data).toEqual(once)
			end)

			t.it("gives the same data when a crash made the last migrations run again", function()
				local template = { glow = 0, items = {}, tutorial = 0 }
				local data: Data = { coins = 3, items = { "lamp" }, tutorial = true }
				Migrations.apply(data, 0, realMigrations(), template)
				local once = TableUtil.deepCopy(data)
				for from = 0, 3 do
					Migrations.apply(data, from, realMigrations(), template)
					t.expect(data).toEqual(once)
				end
			end)

			t.it("changes nothing on an up-to-date profile that matches the template", function()
				local template = { glow = 0, receipts = {}, settings = { music = true } }
				local data: Data = { glow = 12, receipts = { "p1" }, settings = { music = false } }
				local before = TableUtil.deepCopy(data)
				local _, version = Migrations.apply(data, 3, realMigrations(), template)
				t.expect(data).toEqual(before)
				t.expect(version).toBe(3)
			end)

			t.it("survives an older server saving a newer profile and the newer one loading it again", function()
				-- New server (3 migrations) upgrades, old server (2 migrations) loads and saves at version 2,
				-- new server loads again and reruns migration 3.
				local template = { glow = 0, tutorial = 0 }
				local data: Data = { coins = 4, tutorial = true }
				local all = realMigrations()
				local _, v3 = Migrations.apply(data, 0, all, template)
				local upgraded = TableUtil.deepCopy(data)
				local _, v2 = Migrations.apply(data, v3, { all[1], all[2] }, template)
				t.expect(v2).toBe(2)
				local _, again = Migrations.apply(data, v2, all, template)
				t.expect(again).toBe(3)
				t.expect(data).toEqual(upgraded)
			end)
		end)

		t.describe("apply: reconciling with the template", function()
			t.it("fills missing keys without touching existing ones, even falsy ones", function()
				local data = Migrations.apply({ game = false, firstJoinAt = 0 }, 0, {}, {
					game = { glow = 0 },
					firstJoinAt = 99,
					receipts = {},
					passGrants = {},
				})
				t.expect(data).toEqual({ game = false, firstJoinAt = 0, receipts = {}, passGrants = {} })
			end)

			t.it("fills nested dictionaries and leaves arrays alone", function()
				local data = Migrations.apply(
					{ settings = { music = false }, receipts = { "p1" } },
					0,
					{},
					{ settings = { music = true, sfx = true }, receipts = { "default" } }
				)
				t.expect(data).toEqual({ settings = { music = false, sfx = true }, receipts = { "p1" } })
			end)

			t.it("inserts deep copies, so nothing is shared with the template or another player", function()
				local template = { receipts = {}, nested = { list = { 1 } } }
				local first = Migrations.apply({}, 0, {}, template)
				local second = Migrations.apply({}, 0, {}, template)
				t.expect(first.receipts == template.receipts).toBe(false)
				t.expect(first.nested == template.nested).toBe(false)
				t.expect(first.nested.list == template.nested.list).toBe(false)
				t.expect(first.receipts == second.receipts).toBe(false)
				table.insert(first.receipts, "p1")
				table.insert(first.nested.list, 2)
				t.expect(template).toEqual({ receipts = {}, nested = { list = { 1 } } })
				t.expect(second).toEqual({ receipts = {}, nested = { list = { 1 } } })
			end)

			t.it("accepts a frozen template", function()
				local template = table.freeze({ stats = table.freeze({ level = 1 }) })
				local data = Migrations.apply({}, 0, {}, template :: any)
				data.stats.level = 2
				t.expect(template.stats.level).toBe(1)
			end)

			t.it("behaves exactly like TableUtil.reconcile, whose rules it has to copy", function()
				-- This file cannot require Shared.Util from ServerScriptService (see its header), so it carries
				-- its own reconcile. These cases are the edge cases of TableUtil's spec.
				local cases: { { target: any, template: any } } = {
					{ target = { coins = 5 }, template = { coins = 0, gems = 0, name = "Player" } },
					{
						target = { muted = false, coins = 0, name = "" },
						template = { muted = true, coins = 9, name = "x" },
					},
					{
						target = { settings = { music = false, audio = { master = 0.2 } } },
						template = { settings = { music = true, sfx = true, audio = { master = 1, voice = 1 } } },
					},
					{ target = { settings = {} }, template = { settings = { music = true } } },
					{ target = { items = { "a" } }, template = { items = { "x", "y", "z" } } },
					{ target = { items = { "a", "b" } }, template = { items = { capacity = 10 } } },
					{
						target = { rows = { { id = 1 }, { id = 2 } } },
						template = { rows = { { id = 0, tag = "new" } } },
					},
					{ target = { receipts = {}, order = {} }, template = { receipts = { "d" }, order = { 3, 2, 1 } } },
					{ target = {}, template = { order = { 3, 2, 1 } } },
					{ target = { "a", "b" }, template = { extra = true } },
					{ target = { "a", name = "x" }, template = { extra = true } },
					{ target = { name = "x" }, template = { [1] = "one", [true] = "yes", gems = 3 } },
					{
						target = { settings = 5, coins = { legacy = true } },
						template = { settings = { music = true }, coins = 0 },
					},
					{
						target = { nested = { extra = true } },
						template = { a = 1, nested = { b = 2, list = { 1, 2 } } },
					},
					{ target = { game = false }, template = { game = { glow = 1 } } },
				}
				for _, case in cases do
					local expected = TableUtil.reconcile(TableUtil.deepCopy(case.target), case.template)
					local templateBefore = TableUtil.deepCopy(case.template)
					local actual = Migrations.apply(TableUtil.deepCopy(case.target), 0, {}, case.template)
					t.expect(actual).toEqual(expected)
					t.expect(case.template).toEqual(templateBefore)
				end
			end)
		end)
	end)
end
