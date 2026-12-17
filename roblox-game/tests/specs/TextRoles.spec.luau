--!strict
-- The five text roles (build/polish/spec.md 2.7 and 4.2).
local TestKit = require("../lib/TestKit")
local TextRoles = require("../../src/shared/Logic/TextRoles")

local ROLE_NAMES: { TextRoles.Role } = { "hero", "title", "label", "caption", "micro" }

return function(t: TestKit.TestKit)
	t.describe("TextRoles.ROLES", function()
		t.it("has the five roles of section 2.7", function()
			t.expect(TextRoles.ROLES.hero).toEqual({ share = 0.16, min = 44, max = 120, font = "display" })
			t.expect(TextRoles.ROLES.title).toEqual({ share = 0.085, min = 24, max = 56, font = "display" })
			t.expect(TextRoles.ROLES.label).toEqual({ share = 0.05, min = 14, max = 30, font = "bodyBold" })
			t.expect(TextRoles.ROLES.caption).toEqual({ share = 0.038, min = 12, max = 22, font = "body" })
			t.expect(TextRoles.ROLES.micro).toEqual({ share = 0.032, min = 11, max = 18, font = "body" })
			local count = 0
			for _ in TextRoles.ROLES do
				count += 1
			end
			t.expect(count).toBe(5)
			t.expect(TextRoles.FALLBACK_HEIGHT).toBe(375)
		end)
	end)

	t.describe("TextRoles.size", function()
		t.it("gives the reference values", function()
			t.expect(TextRoles.size("label", 375)).toBe(19)
			t.expect(TextRoles.size("title", 393)).toBe(33)
			t.expect(TextRoles.size("hero", 375)).toBe(60)
			t.expect(TextRoles.size("hero", 768)).toBe(120)
			t.expect(TextRoles.size("caption", 375)).toBe(14)
			t.expect(TextRoles.size("micro", 375)).toBe(12)
		end)

		t.it("uses the fallback height when the height is nil or below 200", function()
			for _, role in ROLE_NAMES do
				local fallback = TextRoles.size(role, 375)
				t.expect(TextRoles.size(role, nil)).toBe(fallback)
				t.expect(TextRoles.size(role)).toBe(fallback)
				t.expect(TextRoles.size(role, 199)).toBe(fallback)
				t.expect(TextRoles.size(role, 0)).toBe(fallback)
				t.expect(TextRoles.size(role, 0 / 0)).toBe(fallback)
			end
		end)

		t.it("stays within min and max for heights 100 to 2000, and never shrinks as the screen grows", function()
			for _, role in ROLE_NAMES do
				local spec = TextRoles.ROLES[role]
				local previous = 0
				for h = 200, 2000 do
					local size = TextRoles.size(role, h)
					t.expect(size).toBeAtLeast(spec.min)
					t.expect(size).toBeAtMost(spec.max)
					t.expect(size).toBe(math.floor(size))
					t.expect(size).toBeAtLeast(previous)
					previous = size
				end
				for h = 100, 199 do
					local size = TextRoles.size(role, h)
					t.expect(size).toBeAtLeast(spec.min)
					t.expect(size).toBeAtMost(spec.max)
				end
			end
		end)
	end)

	t.describe("TextRoles.minSize", function()
		t.it("is max(11, floor(0.6 * size)), never under 11", function()
			for _, role in ROLE_NAMES do
				for h = 100, 2000, 7 do
					local size = TextRoles.size(role, h)
					local minimum = TextRoles.minSize(role, h)
					t.expect(minimum).toBe(math.max(11, math.floor(0.6 * size)))
					t.expect(minimum).toBeAtLeast(11)
					t.expect(minimum).toBeAtMost(size)
				end
			end
			t.expect(TextRoles.minSize("hero", 375)).toBe(36)
			t.expect(TextRoles.minSize("micro", 375)).toBe(11)
		end)
	end)
end
