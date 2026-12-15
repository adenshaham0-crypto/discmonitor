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
-- The pass rules are Kit.checkSpecs (tools/cloud/tasks/kit.luau), applied here and again on the build
-- machine. Returns the report: { specs = { { name, status = "ok" | "failed" | "skipped", passed, failed,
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

local specs: { SpecResult } = {}
local report: { [string]: any } = {
	check = "SPECS",
	placeVersion = game.PlaceVersion,
	specs = specs,
	passed = 0,
	failed = 0,
	skipped = 0,
}

-- Runs every spec in the place. Returns a sentence when the place is not the spec place.
local function run(): string?
	local folder = Kit.find(game, Kit.SPECS_FOLDER)
	local testKitModule = Kit.find(game, Kit.TEST_KIT)
	if folder == nil or testKitModule == nil then
		return `{Kit.SPECS_FOLDER} or {Kit.TEST_KIT} is missing: this is not the spec place (build/specs.rbxl)`
	end
	local kitOk, TestKit = pcall(require :: any, testKitModule)
	if not kitOk then
		return `require({Kit.TEST_KIT}) failed: {tostring(TestKit)}`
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
		print(
			`{if results.failed == 0 then "ok  " else "FAIL"} {name}  ({results.passed} passed, {results.failed} failed)`
		)
	end
	return nil
end
report.error = run()

local problems: { string } = {}
Kit.checkSpecs(expected, report, problems)
report.problems = problems
report.ok = Kit.verdict(
	"SPECS",
	`placeVersion={game.PlaceVersion} specs={#specs - report.skipped} passed={report.passed} failed={report.failed} skipped={report.skipped}`,
	problems
)
return report
