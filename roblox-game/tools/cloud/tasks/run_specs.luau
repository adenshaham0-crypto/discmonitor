--!strict
--@timeout 240s
--@check specs
-- The in-engine spec run (D54 item 12): every spec that does not need Lune runs inside real Roblox, and
-- its pass count must equal the Lune count.
--
-- Runs as a Luau Execution task on the SPEC place (specs.project.json), not on the game place. Sent by
-- tools/cloud/specs.sh. The spec place holds ReplicatedStorage.Repo with src and tests side by side, so
-- a spec's require("../../src/shared/Util/Rng") and require("../lib/TestKit") are meant to resolve as
-- they do on disk. If they do not, every spec shows up here as "failed to load spec" with the engine's
-- own error message, which is the answer to that question.
--
-- This script does not yield, and the specs do not either (they are pure and pass time in as arguments).
--
-- The list of specs to skip and the Lune pass counts are computed by tools/cloud/make_golden.luau from
-- the spec files themselves. A skipped spec is listed with its reason and is never required.
-- Returns the report: { specs = { { name, status = "ok" | "failed" | "skipped", passed, failed,
-- failures, reason?, seconds } }, passed, failed, skipped } plus `ok` and `problems`.
-- Prints one line per spec and "SPECS OK ..." or "SPECS FAIL ...".

local args = { ... }
local injected: any = args[1]
if type(injected) ~= "table" or injected.kit == nil or type(injected.golden) ~= "table" then
	error("the spec run must be sent with tools/cloud/specs.sh, which adds the kit and the expected values", 0)
end
local Kit: any = injected.kit
local expected: any = injected.golden.specs

type SpecResult = {
	name: string,
	status: "ok" | "failed" | "skipped",
	passed: number,
	failed: number,
	failures: { string },
	reason: string?,
	seconds: number,
}

local problems: { string } = {}
local specs: { SpecResult } = {}
local report = {
	check = "SPECS",
	ok = false,
	problems = problems,
	placeVersion = game.PlaceVersion,
	specs = specs,
	passed = 0,
	failed = 0,
	skipped = 0,
}

local function finish()
	report.ok = #problems == 0
	if report.ok then
		print(
			`SPECS OK placeVersion={game.PlaceVersion} specs={#specs - report.skipped} passed={report.passed} failed=0 skipped={report.skipped} same-as-lune`
		)
	else
		print(
			`SPECS FAIL placeVersion={game.PlaceVersion} passed={report.passed} failed={report.failed} skipped={report.skipped} problems={#problems}`
		)
		for index, problem in problems do
			if index > 60 then
				print(`SPECS ... and {#problems - 60} more`)
				break
			end
			print("SPECS problem: " .. problem)
		end
	end
	return report
end

local folder = Kit.find(game, Kit.SPECS_FOLDER)
local testKitModule = Kit.find(game, Kit.TEST_KIT)
if folder == nil or testKitModule == nil then
	table.insert(
		problems,
		`{Kit.SPECS_FOLDER} or {Kit.TEST_KIT} is missing: this is not the spec place (build/specs.rbxl)`
	)
	return finish()
end

local kitOk, TestKit = pcall(require :: any, testKitModule)
if not kitOk then
	table.insert(problems, `require({Kit.TEST_KIT}) failed: {tostring(TestKit)}`)
	return finish()
end

-- "Rng.spec" -> "Rng"
local modules: { [string]: Instance } = {}
local names: { string } = {}
for _, child in folder:GetChildren() do
	local name = string.match(child.Name, "^(.+)%.spec$")
	if name ~= nil and child:IsA("ModuleScript") then
		modules[name] = child
		table.insert(names, name)
	end
end
table.sort(names)

local nameDifferences: { string } = {}
Kit.diff(expected.names, names, 0, "specNames", nameDifferences)
for _, difference in nameDifferences do
	table.insert(problems, "the place does not hold the specs Lune has: " .. difference)
end

for _, name in names do
	local reason: string? = expected.skip[name]
	if reason ~= nil then
		report.skipped += 1
		table.insert(specs, {
			name = name,
			status = "skipped" :: "skipped",
			passed = 0,
			failed = 0,
			failures = {},
			reason = reason,
			seconds = 0,
		})
		print(`skip {name}  ({reason})`)
		continue
	end

	local started = os.clock()
	local kit, results = TestKit.new()
	local loadOk, specOrErr = pcall(require :: any, modules[name])
	if not loadOk then
		results.failed += 1
		table.insert(results.failures, `{name}: failed to load spec\n      {tostring(specOrErr)}`)
	elseif type(specOrErr) ~= "function" then
		results.failed += 1
		table.insert(results.failures, `{name}: the spec module returned a {type(specOrErr)}, not a function`)
	else
		local ranOk, runErr = pcall(specOrErr, kit)
		if not ranOk then
			results.failed += 1
			table.insert(results.failures, `{name}: spec body errored\n      {tostring(runErr)}`)
		end
	end

	report.passed += results.passed
	report.failed += results.failed
	table.insert(specs, {
		name = name,
		status = if results.failed == 0 then "ok" :: "ok" else "failed" :: "failed",
		passed = results.passed,
		failed = results.failed,
		failures = results.failures,
		seconds = os.clock() - started,
	})
	print(`{if results.failed == 0 then "ok  " else "FAIL"} {name}  ({results.passed} passed, {results.failed} failed)`)

	for index, failure in results.failures do
		if index <= 5 then
			table.insert(problems, failure)
		end
	end
	if #results.failures > 5 then
		table.insert(problems, `{name}: and {#results.failures - 5} more failures (all are in the returned report)`)
	end

	local lune = expected.expected[name]
	if lune == nil then
		table.insert(problems, `{name}: Lune has no count for this spec`)
	elseif lune.passed ~= results.passed or lune.failed ~= results.failed then
		table.insert(
			problems,
			`{name}: {results.passed} passed and {results.failed} failed here, {lune.passed} passed and {lune.failed} failed under Lune`
		)
	end
end

return finish()
