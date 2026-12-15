--!strict
local ReceiptLedger = require("../../src/server/Logic/ReceiptLedger")
local TestKit = require("../lib/TestKit")

local MAX = ReceiptLedger.MAX_ENTRIES

local function filled(count: number): { string }
	local ledger: { string } = {}
	for index = 1, count do
		ledger[index] = "id-" .. tostring(index)
	end
	return ledger
end

return function(t: TestKit.TestKit)
	t.describe("ReceiptLedger", function()
		t.it("keeps the cap the contract names", function()
			t.expect(MAX).toBe(250)
		end)

		t.describe("has", function()
			t.it("is false on an empty ledger", function()
				t.expect(ReceiptLedger.has({}, "a")).toBe(false)
			end)

			t.it("finds an id anywhere in the ledger", function()
				local ledger = { "a", "b", "c" }
				t.expect(ReceiptLedger.has(ledger, "a")).toBe(true)
				t.expect(ReceiptLedger.has(ledger, "b")).toBe(true)
				t.expect(ReceiptLedger.has(ledger, "c")).toBe(true)
				t.expect(ReceiptLedger.has(ledger, "d")).toBe(false)
			end)

			t.it("matches whole ids only, with exact case", function()
				local ledger = { "abc-123" }
				t.expect(ReceiptLedger.has(ledger, "abc")).toBe(false)
				t.expect(ReceiptLedger.has(ledger, "abc-1234")).toBe(false)
				t.expect(ReceiptLedger.has(ledger, "ABC-123")).toBe(false)
				t.expect(ReceiptLedger.has(ledger, "")).toBe(false)
			end)

			t.it("is not fooled by stored values that are not strings", function()
				local ledger = { 123, false, { "a" }, "real" } :: { any }
				t.expect(ReceiptLedger.has(ledger, "123")).toBe(false)
				t.expect(ReceiptLedger.has(ledger, "a")).toBe(false)
				t.expect(ReceiptLedger.has(ledger, "real")).toBe(true)
			end)
		end)

		t.describe("add", function()
			t.it("appends in order", function()
				local ledger: { string } = {}
				ReceiptLedger.add(ledger, "a")
				ReceiptLedger.add(ledger, "b")
				ReceiptLedger.add(ledger, "c")
				t.expect(ledger).toEqual({ "a", "b", "c" })
			end)

			t.it("ignores an id that is already recorded, wherever it sits", function()
				local ledger = { "a", "b", "c" }
				ReceiptLedger.add(ledger, "a")
				ReceiptLedger.add(ledger, "b")
				ReceiptLedger.add(ledger, "c")
				t.expect(ledger).toEqual({ "a", "b", "c" })
			end)

			t.it("does not move a repeated id to the end, so it is not kept alive past its turn", function()
				local ledger = filled(MAX)
				ReceiptLedger.add(ledger, "id-1")
				t.expect(ledger[1]).toBe("id-1")
				ReceiptLedger.add(ledger, "new")
				t.expect(ReceiptLedger.has(ledger, "id-1")).toBe(false)
			end)

			t.it("holds exactly MAX_ENTRIES without dropping anything", function()
				local ledger = filled(MAX - 1)
				ReceiptLedger.add(ledger, "last")
				t.expect(#ledger).toBe(MAX)
				t.expect(ledger[1]).toBe("id-1")
				t.expect(ledger[MAX]).toBe("last")
			end)

			t.it("drops the oldest id when one more than MAX_ENTRIES is added", function()
				local ledger = filled(MAX)
				ReceiptLedger.add(ledger, "newest")
				t.expect(#ledger).toBe(MAX)
				t.expect(ReceiptLedger.has(ledger, "id-1")).toBe(false)
				t.expect(ledger[1]).toBe("id-2")
				t.expect(ledger[MAX - 1]).toBe("id-" .. tostring(MAX))
				t.expect(ledger[MAX]).toBe("newest")
			end)

			t.it("stays a gap-free array of the newest ids over many additions", function()
				local ledger: { string } = {}
				for index = 1, MAX * 3 + 7 do
					ReceiptLedger.add(ledger, "id-" .. tostring(index))
				end
				t.expect(#ledger).toBe(MAX)
				local total = 0
				for _ in ledger do
					total += 1
				end
				t.expect(total).toBe(MAX)
				for index = 1, MAX do
					t.expect(ledger[index]).toBe("id-" .. tostring(MAX * 2 + 7 + index))
				end
			end)

			t.it("trims a stored ledger that is already far over the cap", function()
				local ledger = filled(MAX + 40)
				ReceiptLedger.add(ledger, "newest")
				t.expect(#ledger).toBe(MAX)
				t.expect(ledger[1]).toBe("id-42")
				t.expect(ledger[MAX]).toBe("newest")
				t.expect(ledger[MAX + 1]).toBeNil()
			end)

			t.it("makes has true for the id just added and keeps it true for the next MAX - 1 purchases", function()
				local ledger: { string } = {}
				ReceiptLedger.add(ledger, "watched")
				for index = 1, MAX - 1 do
					ReceiptLedger.add(ledger, "id-" .. tostring(index))
					t.expect(ReceiptLedger.has(ledger, "watched")).toBe(true)
				end
				ReceiptLedger.add(ledger, "one-too-many")
				t.expect(ReceiptLedger.has(ledger, "watched")).toBe(false)
			end)

			t.it("makes a retried receipt a no-op: add twice, granted once", function()
				local ledger: { string } = {}
				local grants = 0
				for _ = 1, 3 do
					if not ReceiptLedger.has(ledger, "purchase-1") then
						grants += 1
						ReceiptLedger.add(ledger, "purchase-1")
					end
				end
				t.expect(grants).toBe(1)
				t.expect(ledger).toEqual({ "purchase-1" })
			end)
		end)

		t.describe("clean", function()
			t.it("returns the very same table for a healthy ledger", function()
				local empty: { string } = {}
				t.expect(ReceiptLedger.clean(empty) == empty).toBe(true)
				local ledger = { "a", "b", "c" }
				t.expect(ReceiptLedger.clean(ledger) == ledger).toBe(true)
				local full = filled(MAX)
				t.expect(ReceiptLedger.clean(full) == full).toBe(true)
			end)

			t.it("gives an empty ledger for anything that is not a table", function()
				for _, bad in { false, true, 0, 12, "ids" } :: { any } do
					t.expect(ReceiptLedger.clean(bad)).toEqual({})
				end
				t.expect(ReceiptLedger.clean(nil)).toEqual({})
			end)

			t.it("drops entries that are not purchase ids and keeps the rest in order", function()
				local stored = { "a", 5, "b", false, { "x" }, "", "c" } :: { any }
				local cleaned = ReceiptLedger.clean(stored)
				t.expect(cleaned).toEqual({ "a", "b", "c" })
				t.expect(cleaned == stored).toBe(false)
			end)

			t.it("drops duplicates, keeping the first", function()
				t.expect(ReceiptLedger.clean({ "a", "b", "a", "c", "b" })).toEqual({ "a", "b", "c" })
			end)

			t.it("turns a dictionary into an empty array rather than a mixed table", function()
				local cleaned = ReceiptLedger.clean({ first = "a", second = "b" })
				t.expect(cleaned).toEqual({})
				ReceiptLedger.add(cleaned, "new")
				t.expect(cleaned).toEqual({ "new" })
			end)

			t.it("keeps the numbered ids of a mixed or sparse table, in order", function()
				t.expect(ReceiptLedger.clean({ "a", "b", note = "x" } :: { [any]: any })).toEqual({ "a", "b" })
				t.expect(ReceiptLedger.clean({ [1] = "a", [3] = "c", [7] = "g" })).toEqual({ "a", "c", "g" })
				t.expect(ReceiptLedger.clean({ [0] = "z", [1] = "a" })).toEqual({ "z", "a" })
			end)

			t.it("keeps only the newest MAX_ENTRIES of an oversized ledger", function()
				local cleaned = ReceiptLedger.clean(filled(MAX + 25))
				t.expect(#cleaned).toBe(MAX)
				t.expect(cleaned[1]).toBe("id-26")
				t.expect(cleaned[MAX]).toBe("id-" .. tostring(MAX + 25))
			end)

			t.it("always returns something add and has can work on", function()
				local inputs: { any } = { 0, {}, { 1, 2, 3 }, { a = { b = 1 } }, { "x", "x" }, "text" }
				for _, input in inputs do
					local ledger = ReceiptLedger.clean(input)
					ReceiptLedger.add(ledger, "p1")
					ReceiptLedger.add(ledger, "p1")
					t.expect(ReceiptLedger.has(ledger, "p1")).toBe(true)
					local total = 0
					for key, value in ledger :: { [any]: any } do
						total += 1
						t.expect(type(key)).toBe("number")
						t.expect(type(value)).toBe("string")
					end
					t.expect(total).toBe(#ledger)
				end
			end)
		end)
	end)
end
