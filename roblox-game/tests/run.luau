--!strict
-- Runs every tests/specs/*.spec.luau under Lune.  Usage: lune run tests/run.luau [filter]
local fs = require("@lune/fs")
local process = require("@lune/process")

local TestKit = require("./lib/TestKit")

local filter = process.args[1]
local specDir = "tests/specs"
local files = fs.readDir(specDir)
table.sort(files)

local totalPassed, totalFailed = 0, 0
local allFailures: { string } = {}

for _, file in files do
	local name = string.match(file, "^(.+)%.spec%.luau$")
	if name and (filter == nil or string.find(name, filter, 1, true)) then
		local kit, results = TestKit.new()
		local ok, specOrErr = pcall(require, "./specs/" .. name .. ".spec")
		if not ok then
			results.failed += 1
			table.insert(results.failures, `{name}: failed to load spec\n      {tostring(specOrErr)}`)
		else
			local ranOk, runErr = pcall(specOrErr :: any, kit)
			if not ranOk then
				results.failed += 1
				table.insert(results.failures, `{name}: spec body errored\n      {tostring(runErr)}`)
			end
		end
		local mark = if results.failed == 0 then "ok  " else "FAIL"
		print(`{mark} {name}  ({results.passed} passed, {results.failed} failed)`)
		totalPassed += results.passed
		totalFailed += results.failed
		for _, failure in results.failures do
			table.insert(allFailures, failure)
		end
	end
end

print("")
for _, failure in allFailures do
	print("  x " .. failure)
end
print(`{totalPassed} passed, {totalFailed} failed`)
if totalFailed > 0 then
	process.exit(1)
end
