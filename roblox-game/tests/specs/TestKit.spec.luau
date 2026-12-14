--!strict
local TestKit = require("../lib/TestKit")

return function(t: TestKit.TestKit)
	t.describe("TestKit", function()
		t.it("compares deeply", function()
			t.expect({ a = { 1, 2 } }).toEqual({ a = { 1, 2 } })
			t.expect(t.deepEqual({ 1 }, { 1, 2 })).toBe(false)
		end)
		t.it("detects throws", function()
			t.expect(function()
				error("boom")
			end).toThrow()
		end)
	end)
end
