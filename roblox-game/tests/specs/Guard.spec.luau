--!strict
local Guard = require("../../src/shared/Util/Guard")
local TestKit = require("../lib/TestKit")

local NAN = 0 / 0
local INF = math.huge

return function(t: TestKit.TestKit)
	-- What a hostile client can put in any remote argument slot instead of the expected type.
	local function nonNumbers(): { any }
		return { "5", "", true, false, {}, { 1 }, function() end, coroutine.create(function() end) }
	end

	t.describe("Guard", function()
		t.describe("isFiniteNumber", function()
			t.it("accepts ordinary numbers", function()
				for _, value in { 0, -0, 1, -1.5, 1e-300, 1e308, -1e308, 2 ^ 53 } do
					t.expect(Guard.isFiniteNumber(value)).toBe(true)
				end
			end)

			t.it("rejects NaN and infinities", function()
				t.expect(Guard.isFiniteNumber(NAN)).toBe(false)
				t.expect(Guard.isFiniteNumber(INF)).toBe(false)
				t.expect(Guard.isFiniteNumber(-INF)).toBe(false)
			end)

			t.it("rejects everything that is not a number", function()
				t.expect(Guard.isFiniteNumber(nil)).toBe(false)
				for _, value in nonNumbers() do
					t.expect(Guard.isFiniteNumber(value)).toBe(false)
				end
			end)
		end)

		t.describe("isInteger", function()
			t.it("accepts whole numbers", function()
				for _, value in { 0, -0, 1, -1, 42, -1000000, 2 ^ 31, 2 ^ 53, -(2 ^ 53) } do
					t.expect(Guard.isInteger(value)).toBe(true)
				end
			end)

			t.it("rejects fractions, NaN and infinities", function()
				for _, value in { 0.5, -1.5, 1e-9, 2 ^ 51 + 0.5, NAN, INF, -INF } do
					t.expect(Guard.isInteger(value)).toBe(false)
				end
			end)

			t.it("rejects everything that is not a number", function()
				t.expect(Guard.isInteger(nil)).toBe(false)
				t.expect(Guard.isInteger(nil, 0, 10)).toBe(false)
				for _, value in nonNumbers() do
					t.expect(Guard.isInteger(value)).toBe(false)
					t.expect(Guard.isInteger(value, 0, 10)).toBe(false)
				end
			end)

			t.it("rejects magnitudes a double cannot count exactly when no bound is given", function()
				t.expect(Guard.isInteger(2 ^ 53 + 2)).toBe(false)
				t.expect(Guard.isInteger(-(2 ^ 53) - 2)).toBe(false)
				t.expect(Guard.isInteger(1e300)).toBe(false)
				t.expect(Guard.isInteger(-1e300)).toBe(false)
				t.expect(Guard.isInteger(1e300, 1)).toBe(false)
				t.expect(Guard.isInteger(-1e300, nil, 10)).toBe(false)
			end)

			t.it("treats both bounds as inclusive", function()
				t.expect(Guard.isInteger(1, 1, 5)).toBe(true)
				t.expect(Guard.isInteger(3, 1, 5)).toBe(true)
				t.expect(Guard.isInteger(5, 1, 5)).toBe(true)
				t.expect(Guard.isInteger(0, 1, 5)).toBe(false)
				t.expect(Guard.isInteger(6, 1, 5)).toBe(false)
				t.expect(Guard.isInteger(-3, -5, -1)).toBe(true)
				t.expect(Guard.isInteger(7, 7, 7)).toBe(true)
				t.expect(Guard.isInteger(2.5, 1, 5)).toBe(false)
			end)

			t.it("applies a single bound on its own", function()
				t.expect(Guard.isInteger(1, 1)).toBe(true)
				t.expect(Guard.isInteger(1000000, 1)).toBe(true)
				t.expect(Guard.isInteger(0, 1)).toBe(false)
				t.expect(Guard.isInteger(-7, 1)).toBe(false)
				t.expect(Guard.isInteger(10, nil, 10)).toBe(true)
				t.expect(Guard.isInteger(-1000000, nil, 10)).toBe(true)
				t.expect(Guard.isInteger(11, nil, 10)).toBe(false)
			end)
		end)

		t.describe("isString", function()
			t.it("accepts strings up to 64 bytes by default", function()
				t.expect(Guard.isString("")).toBe(true)
				t.expect(Guard.isString("sword")).toBe(true)
				t.expect(Guard.isString(string.rep("a", 64))).toBe(true)
				t.expect(Guard.isString(string.rep("a", 65))).toBe(false)
				t.expect(Guard.isString(string.rep("a", 100000))).toBe(false)
			end)

			t.it("honours a custom maximum length", function()
				t.expect(Guard.isString("abc", 3)).toBe(true)
				t.expect(Guard.isString("abcd", 3)).toBe(false)
				t.expect(Guard.isString(string.rep("a", 200), 200)).toBe(true)
				t.expect(Guard.isString(string.rep("a", 201), 200)).toBe(false)
				t.expect(Guard.isString("", 0)).toBe(true)
				t.expect(Guard.isString("a", 0)).toBe(false)
			end)

			t.it("measures length in bytes, not characters", function()
				t.expect(#"é").toBe(2)
				t.expect(Guard.isString("é", 2)).toBe(true)
				t.expect(Guard.isString("é", 1)).toBe(false)
				t.expect(Guard.isString(string.rep("é", 32))).toBe(true)
				t.expect(Guard.isString(string.rep("é", 33))).toBe(false)
			end)

			t.it("rejects invalid UTF-8", function()
				t.expect(Guard.isString("\xff")).toBe(false)
				t.expect(Guard.isString("ok\xc3")).toBe(false)
				t.expect(Guard.isString("\xed\xa0\x80")).toBe(false)
				t.expect(Guard.isString("naïve ✓ 日本")).toBe(true)
			end)

			t.it("rejects everything that is not a string", function()
				t.expect(Guard.isString(nil)).toBe(false)
				for _, value in { 5, 0, true, false, {}, { "a" }, function() end } :: { any } do
					t.expect(Guard.isString(value)).toBe(false)
				end
			end)
		end)

		t.describe("isBoolean", function()
			t.it("accepts only true and false", function()
				t.expect(Guard.isBoolean(true)).toBe(true)
				t.expect(Guard.isBoolean(false)).toBe(true)
				t.expect(Guard.isBoolean(nil)).toBe(false)
				for _, value in { 0, 1, "true", "false", "", {}, function() end } :: { any } do
					t.expect(Guard.isBoolean(value)).toBe(false)
				end
			end)
		end)

		t.describe("isKeyOf", function()
			local shop = { sword = { price = 10 }, shield = { price = 5 }, disabled = false }

			t.it("accepts string keys present in the dictionary", function()
				t.expect(Guard.isKeyOf("sword", shop)).toBe(true)
				t.expect(Guard.isKeyOf("shield", shop)).toBe(true)
			end)

			t.it("counts a key whose value is false as present", function()
				t.expect(Guard.isKeyOf("disabled", shop)).toBe(true)
			end)

			t.it("rejects absent keys", function()
				t.expect(Guard.isKeyOf("bow", shop)).toBe(false)
				t.expect(Guard.isKeyOf("", shop)).toBe(false)
				t.expect(Guard.isKeyOf("Sword", shop)).toBe(false)
				t.expect(Guard.isKeyOf("sword", {})).toBe(false)
			end)

			t.it("rejects non-string values even when they are keys", function()
				local byIndex: { [any]: any } = { "first", "second" }
				byIndex[true] = "flag"
				t.expect(Guard.isKeyOf(1, byIndex)).toBe(false)
				t.expect(Guard.isKeyOf(true, byIndex)).toBe(false)
				t.expect(Guard.isKeyOf(nil, shop)).toBe(false)
				t.expect(Guard.isKeyOf({}, shop)).toBe(false)
				t.expect(Guard.isKeyOf(5, shop)).toBe(false)
			end)

			t.it("ignores keys that are only reachable through a metatable", function()
				local class = { secretMethod = function() end }
				local instance = setmetatable({ own = 1 }, { __index = class })
				t.expect(Guard.isKeyOf("own", instance :: any)).toBe(true)
				t.expect(Guard.isKeyOf("secretMethod", instance :: any)).toBe(false)
			end)
		end)
	end)
end
