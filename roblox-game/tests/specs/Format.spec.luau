--!strict
local Format = require("../../src/shared/Util/Format")
local TestKit = require("../lib/TestKit")

local NAN = 0 / 0
local INF = math.huge

return function(t: TestKit.TestKit)
	-- Each case is { expected, arguments... }. The arguments are part of the compared text so that a failure
	-- names the input that produced it.
	local function expectAll(format: (...any) -> string, cases: { { any } })
		for _, case in cases do
			local arguments = {}
			for i = 2, #case do
				table.insert(arguments, tostring(case[i]))
			end
			local label = table.concat(arguments, ", ")
			t.expect(`({label}) -> {format(table.unpack(case, 2))}`).toBe(`({label}) -> {case[1]}`)
		end
	end

	t.describe("Format", function()
		t.describe("abbreviate", function()
			t.it("matches the contract examples", function()
				expectAll(Format.abbreviate, {
					{ "999", 999 },
					{ "1.23K", 1234 },
					{ "1.5M", 1.5e6 },
					{ "1.23e36", 1.2345e36 },
				})
			end)

			t.it("shows values below 1000 plainly", function()
				expectAll(Format.abbreviate, {
					{ "0", 0 },
					{ "1", 1 },
					{ "5", 5 },
					{ "42", 42 },
					{ "999", 999 },
					{ "0.5", 0.5 },
					{ "12.5", 12.5 },
					{ "999.4", 999.4 },
					{ "999.99", 999.99 },
					{ "999.99", 999.994 },
					{ "0.01", 0.006 },
					{ "0", 0.004 },
				})
			end)

			t.it("uses each suffix from its threshold", function()
				expectAll(Format.abbreviate, {
					{ "1K", 1e3 },
					{ "1M", 1e6 },
					{ "1B", 1e9 },
					{ "1T", 1e12 },
					{ "1Qa", 1e15 },
					{ "1Qi", 1e18 },
					{ "1Sx", 1e21 },
					{ "1Sp", 1e24 },
					{ "1Oc", 1e27 },
					{ "1No", 1e30 },
					{ "1Dc", 1e33 },
				})
			end)

			t.it("keeps three integer digits inside a suffix", function()
				expectAll(Format.abbreviate, {
					{ "12.35K", 12345 },
					{ "123.46K", 123456 },
					{ "123.46M", 123456789 },
					{ "999.99K", 999990 },
					{ "999.99K", 999994 },
					{ "4.5Qa", 4.5e15 },
					{ "9.01Qa", 2 ^ 53 },
					{ "1.23Dc", 1.234e33 },
					{ "100Dc", 1e35 },
					{ "999Dc", 999e33 },
					{ "999.99Dc", 9.9999e35 },
				})
			end)

			t.it("carries into the next suffix instead of printing 1000", function()
				expectAll(Format.abbreviate, {
					{ "1K", 999.999 },
					{ "1K", 999.995 },
					{ "1M", 999999 },
					{ "1M", 999995 },
					{ "1B", 999999999 },
					{ "1T", 999999999999 },
					{ "1Qa", 999999999999999 },
					{ "1Dc", 9.99999e32 },
				})
			end)

			t.it("switches to scientific notation from 1e36", function()
				expectAll(Format.abbreviate, {
					{ "1e36", 1e36 },
					{ "1.5e36", 1.5e36 },
					{ "1.23e36", 1.234e36 },
					{ "9.99e36", 9.99e36 },
					{ "1.5e40", 1.5e40 },
					{ "1e100", 1e100 },
					{ "1.8e308", 1.7976931348623157e308 },
				})
			end)

			t.it("carries across the scientific boundary and between exponents", function()
				expectAll(Format.abbreviate, {
					-- 999.999Dc rounds to 1000Dc, which has no suffix left to promote into.
					{ "1e36", 9.99999e35 },
					{ "1e37", 9.999e36 },
					{ "1e100", 9.9999e99 },
				})
			end)

			t.it("handles negatives, including values that round to zero", function()
				expectAll(Format.abbreviate, {
					{ "-5", -5 },
					{ "-999", -999 },
					{ "-1.23K", -1234 },
					{ "-1M", -999999 },
					{ "-1.5Dc", -1.5e33 },
					{ "-1e36", -1e36 },
					{ "-1.23e40", -1.234e40 },
					{ "-0.5", -0.5 },
					{ "0", -0.001 },
					{ "0", -0 },
				})
			end)

			t.it("renders NaN as 0 and infinities as ∞", function()
				expectAll(Format.abbreviate, {
					{ "0", NAN },
					{ "∞", INF },
					{ "-∞", -INF },
					{ "0", NAN, 0 },
					{ "∞", INF, 5 },
				})
			end)

			t.it("honours the decimals argument", function()
				expectAll(Format.abbreviate, {
					{ "1K", 1234, 0 },
					{ "2K", 1500, 0 },
					{ "1.2K", 1234, 1 },
					{ "1.23K", 1234, 2 },
					{ "1.234K", 1234, 3 },
					{ "1.235M", 1234567, 3 },
					{ "12.3", 12.345, 1 },
					{ "999", 999.4, 0 },
					{ "1K", 999.5, 0 },
					{ "1M", 999500, 0 },
					{ "2e36", 1.6e36, 0 },
					{ "1.2346e40", 1.23456789e40, 4 },
					{ "1e37", 9.96e36, 1 },
				})
			end)

			t.it("sanitises odd decimals values", function()
				expectAll(Format.abbreviate, {
					{ "1.23K", 1234, 2.9 },
					{ "1K", 1234, -3 },
					{ "1.234567891K", 1234.5678912345, 20 },
				})
			end)

			t.it("trims trailing zeros but not significant ones", function()
				expectAll(Format.abbreviate, {
					{ "1.2K", 1200 },
					{ "1.01K", 1010 },
					{ "1K", 1001 },
					{ "10K", 10000 },
					{ "100K", 100000 },
					{ "10.5K", 10500 },
					{ "100", 100 },
					{ "1.1e36", 1.1e36 },
					{ "1.05e36", 1.05e36 },
				})
			end)
		end)

		t.describe("commas", function()
			t.it("groups digits in threes", function()
				expectAll(Format.commas, {
					{ "0", 0 },
					{ "7", 7 },
					{ "999", 999 },
					{ "1,000", 1000 },
					{ "12,345", 12345 },
					{ "123,456", 123456 },
					{ "1,234,567", 1234567 },
					{ "1,000,000,000,000,000", 1e15 },
				})
			end)

			t.it("rounds to the nearest integer first", function()
				expectAll(Format.commas, {
					{ "1,234,567", 1234567.4 },
					{ "1,234,568", 1234567.5 },
					{ "1,000", 999.5 },
					{ "0", 0.49 },
					{ "1", 0.5 },
				})
			end)

			t.it("handles negatives without ever printing -0", function()
				expectAll(Format.commas, {
					{ "-1", -1 },
					{ "-999", -999 },
					{ "-1,000", -1000 },
					{ "-1,234,567", -1234567 },
					{ "-1", -0.5 },
					{ "0", -0.4 },
					{ "0", -0 },
				})
			end)

			t.it("stays exact at the edge of integer precision and beyond", function()
				expectAll(Format.commas, {
					{ "4,503,599,627,370,497", 4503599627370497 },
					{ "9,007,199,254,740,991", 2 ^ 53 - 1 },
					{ "9,007,199,254,740,992", 2 ^ 53 },
					{ "1,000,000,000,000,000,000,000", 1e21 },
				})
			end)

			t.it("renders NaN as 0 and infinities as ∞", function()
				expectAll(Format.commas, { { "0", NAN }, { "∞", INF }, { "-∞", -INF } })
			end)
		end)

		t.describe("duration", function()
			t.it("matches the contract examples", function()
				expectAll(Format.duration, {
					{ "45s", 45 },
					{ "2m 5s", 125 },
					{ "1h 2m", 3725 },
					{ "1d 1h", 90000 },
				})
			end)

			t.it("shows the two most significant units", function()
				expectAll(Format.duration, {
					{ "0s", 0 },
					{ "1s", 1 },
					{ "59s", 59 },
					{ "1m 1s", 61 },
					{ "59m 59s", 3599 },
					{ "1h 1m", 3660 },
					{ "1h 1m", 3661 },
					{ "23h 59m", 86399 },
					{ "1d 1h", 90061 },
					{ "6d 23h", 604799 },
					{ "11574d 1h", 1e9 },
				})
			end)

			t.it("drops a zero minor unit", function()
				expectAll(Format.duration, {
					{ "1m", 60 },
					{ "2m", 120 },
					{ "1h", 3600 },
					{ "1h", 3659 },
					{ "1d", 86400 },
					{ "1d", 89999 },
					{ "2d", 172800 },
				})
			end)

			t.it("floors fractions and clamps bad input", function()
				expectAll(Format.duration, {
					{ "45s", 45.9 },
					{ "0s", 0.5 },
					{ "59s", 59.999 },
					{ "0s", -5 },
					{ "0s", NAN },
					{ "0s", -INF },
					{ "∞", INF },
				})
			end)
		end)

		t.describe("clock", function()
			t.it("matches the contract examples", function()
				expectAll(Format.clock, {
					{ "01:05", 65 },
					{ "1:02:05", 3725 },
				})
			end)

			t.it("pads minutes and seconds, and adds hours only when needed", function()
				expectAll(Format.clock, {
					{ "00:00", 0 },
					{ "00:05", 5 },
					{ "00:59", 59 },
					{ "01:00", 60 },
					{ "09:59", 599 },
					{ "10:00", 600 },
					{ "59:59", 3599 },
					{ "1:00:00", 3600 },
					{ "1:00:01", 3601 },
					{ "9:59:59", 35999 },
					{ "24:00:00", 86400 },
					{ "100:00:00", 360000 },
					{ "277777:46:40", 1e9 },
				})
			end)

			t.it("floors fractions and clamps bad input", function()
				expectAll(Format.clock, {
					{ "01:05", 65.9 },
					{ "00:59", 59.999 },
					{ "00:00", -3 },
					{ "00:00", NAN },
					{ "00:00", -INF },
					{ "∞", INF },
				})
			end)
		end)

		t.describe("percent", function()
			t.it("matches the contract example", function()
				expectAll(Format.percent, { { "26%", 0.256 } })
			end)

			t.it("rounds to whole percents by default", function()
				expectAll(Format.percent, {
					{ "0%", 0 },
					{ "7%", 0.07 },
					{ "50%", 0.5 },
					{ "99%", 0.9949 },
					{ "100%", 0.999 },
					{ "100%", 1 },
					{ "150%", 1.5 },
					{ "1250%", 12.5 },
					{ "0%", 0.004 },
					{ "1%", 0.006 },
				})
			end)

			t.it("honours decimals and trims trailing zeros", function()
				expectAll(Format.percent, {
					{ "25.6%", 0.256, 1 },
					{ "12.34%", 0.1234, 2 },
					{ "12.5%", 0.125, 1 },
					{ "33.3%", 1 / 3, 1 },
					{ "66.67%", 2 / 3, 2 },
					{ "50%", 0.5, 2 },
					{ "0.1%", 0.001, 1 },
					{ "26%", 0.256, 0 },
				})
			end)

			t.it("handles negatives, NaN and infinities", function()
				expectAll(Format.percent, {
					{ "-10%", -0.1 },
					{ "-12.5%", -0.125, 1 },
					{ "0%", -0.001 },
					{ "0%", NAN },
					{ "∞%", INF },
					{ "-∞%", -INF },
					-- The multiplication by 100 overflows; it must still read as infinite, not as garbage.
					{ "∞%", 1e308 },
				})
			end)
		end)

		t.describe("multiplier", function()
			t.it("matches the contract examples", function()
				expectAll(Format.multiplier, {
					{ "x2", 2 },
					{ "x1.5", 1.5 },
					{ "x1.25", 1.25 },
				})
			end)

			t.it("keeps at most two decimals and abbreviates large boosts", function()
				expectAll(Format.multiplier, {
					{ "x1", 1 },
					{ "x0.5", 0.5 },
					{ "x10", 10 },
					{ "x100", 100 },
					{ "x1.25", 1.254 },
					{ "x1.26", 1.256 },
					{ "x1.5K", 1500 },
					{ "x2.5M", 2.5e6 },
					{ "x0", 0 },
					{ "x0", NAN },
					{ "x∞", INF },
				})
			end)
		end)
	end)
end
