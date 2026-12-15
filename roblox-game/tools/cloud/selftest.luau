--!strict
-- Checks the cloud tools on the build machine, without Roblox.
-- Usage: lune run tools/cloud/selftest.luau [--full]
--
-- THIS IS NOT AN ENGINE RUN AND PROVES NOTHING ABOUT ROBLOX. It exists so that a typo in a task script
-- is found here and not after a publish. It needs build/game.rbxl and build/specs.rbxl (tools/verify.sh
-- builds both first).
--
-- What it does:
--   1. runs make_golden.luau, then bundles every task script exactly as task.sh would (the bundler also
--      checks that the result compiles).
--   2. runs the bundled SMOKE-1, SMOKE-2 and spec-run scripts under Lune. `game` is the place file Rojo
--      built, read with Lune's roblox library, so the instance names, classes and Lighting properties
--      are the real ones. `require` of a ModuleScript loads the file it was built from, through Lune.
--      SMOKE-2 gets a stand-in ToyWorld that creates an empty tree of the right shape and returns the
--      expected facts, because the real one needs the engine.
--   3. feeds each returned table through compare.luau, as task.sh does.
--   4. repeats 2 and 3 with one expected value changed, and requires a FAIL each time.
-- SMOKE-3 is only bundled and compiled: there is no DataStore here.
--
-- Without --full (this is what tools/verify.sh runs, in well under a second) the spec run is only bundled
-- and compiled. With --full the specs are also run under Lune for their pass counts and the spec-run
-- script is run against build/specs.rbxl, which takes about five seconds. specs.sh does that before it
-- uploads anything. Everything is written under build/cloud/selftest/; golden.json is left alone.

local fs = require("@lune/fs")
local luau = require("@lune/luau")
local process = require("@lune/process")
local roblox = require("@lune/roblox")
local serde = require("@lune/serde")

local Kit = require("./tasks/kit")

local OUT = "build/cloud/selftest"
local GOLDEN = OUT .. "/golden.json"
local FULL = table.find(process.args, "--full") ~= nil

local failures = 0
local function check(condition: boolean, message: string)
	if not condition then
		failures += 1
		print("selftest: FAILED: " .. message)
	end
end

local function run(program: string, params: { string }): (boolean, string)
	local result = process.exec(program, params)
	return result.ok, result.stdout .. result.stderr
end

local function must(program: string, params: { string }): string
	local ok, output = run(program, params)
	if not ok then
		print(output)
		print(`selftest: FAILED: {program} {table.concat(params, " ")}`)
		process.exit(1)
	end
	return output
end

type Node = { name: string, className: string, filePaths: { string }?, children: { Node }? }

-- Full instance name -> the file Rojo built it from.
local function filesOf(project: string): { [string]: string }
	local root: Node = serde.decode("json", must("rojo", { "sourcemap", project }))
	local files: { [string]: string } = {}
	local function walk(node: Node, prefix: string)
		for _, child in node.children or {} do
			local fullName = if prefix == "" then child.name else `{prefix}.{child.name}`
			if child.filePaths and string.match(child.filePaths[1], "%.luau$") then
				files[fullName] = child.filePaths[1]
			end
			walk(child, fullName)
		end
	end
	walk(root, "")
	return files
end

-- Runs a bundled task script against a place file. Returns the task as Roblox would report it, and
-- everything it printed.
local function runTask(
	bundleFile: string,
	placeFile: string,
	project: string,
	overrides: ((dataModel: any) -> { [string]: any })?
): (any, { string })
	local dataModel = roblox.deserializePlace(fs.readFile(placeFile))
	local files = filesOf(project)
	local replaced = if overrides then overrides(dataModel) else {}

	local runService = {
		IsServer = function(): boolean
			return true
		end,
		IsClient = function(): boolean
			return false
		end,
		IsStudio = function(): boolean
			return false
		end,
		IsRunning = function(): boolean
			return false
		end,
		IsRunMode = function(): boolean
			return false
		end,
	}
	local players = {
		GetPlayers = function(): { any }
			return {}
		end,
	}
	local httpService = {
		JSONEncode = function(_self: any, value: any): string
			return serde.encode("json", value)
		end,
	}
	local stubs: { [string]: any } = { RunService = runService, Players = players, HttpService = httpService }
	-- Lune's DataModel has no PlaceVersion, PlaceId or GameId, and no RunService behaviour.
	local game = setmetatable({}, {
		__index = function(_, key: string): any
			if key == "PlaceVersion" or key == "PlaceId" or key == "GameId" then
				return 0
			elseif key == "GetService" then
				return function(_self: any, name: string): any
					return stubs[name] or dataModel:GetService(name)
				end
			end
			return dataModel[key]
		end,
	})

	local printed: { string } = {}
	local environment = {
		game = game,
		workspace = dataModel:GetService("Workspace"),
		print = function(...: any)
			local parts: { string } = {}
			for _, value in { ... } do
				table.insert(parts, tostring(value))
			end
			table.insert(printed, table.concat(parts, " "))
		end,
		require = function(target: any): any
			local fullName: string = target:GetFullName()
			if replaced[fullName] ~= nil then
				return replaced[fullName]
			end
			local file = files[fullName]
			if file == nil then
				error(`selftest: no file for {fullName}`, 0)
			end
			return require("../../" .. string.gsub(file, "%.luau$", ""))
		end,
	}

	local chunk = luau.load(fs.readFile(bundleFile), { debugName = bundleFile, environment = environment })
	local ok, result = pcall(chunk)
	if not ok then
		return { state = "FAILED", error = { code = "SCRIPT_ERROR", message = tostring(result) } }, printed
	end
	-- Through JSON and back, as the real result is: this also proves the table can be serialised.
	local encodedOk, encoded = pcall(serde.encode, "json", { state = "COMPLETE", output = { results = { result } } })
	if not encodedOk then
		return { state = "FAILED", error = { code = "NOT_JSON", message = tostring(encoded) } }, printed
	end
	return serde.decode("json", encoded), printed
end

-- A ToyWorld that makes the tree SMOKE-2 expects without real parts logic, and reports the given facts.
local function standInToyWorld(facts: any, classes: any, rootName: string): (dataModel: any) -> { [string]: any }
	return function(dataModel: any): { [string]: any }
		local Instance = roblox.Instance
		local function make(className: string, name: string, parent: any): any
			local instance = Instance.new(className)
			instance.Name = name
			instance.Parent = parent
			return instance
		end
		local ToyWorld = { ROOT_NAME = rootName }
		function ToyWorld.buildStage0(): any
			local workspace = dataModel:GetService("Workspace")
			if workspace:FindFirstChild(rootName) == nil then
				local root = make("Folder", rootName, nil)
				local plot = make("Model", "Plot1", make("Folder", "Plots", root))
				plot:SetAttribute("Index", 1)
				local base = make("Model", "Base", plot)
				make("Model", "Pieces", plot)
				make("Model", "Beam", plot)
				for index = 1, classes.Part do
					local part = make("Part", "Part" .. index, base)
					if index <= classes.PointLight then
						make("PointLight", "PointLight", part)
					end
				end
				make("SpawnLocation", "Spawn", plot)
				root.Parent = workspace
			end
			return table.clone(facts)
		end
		return { [Kit.TOY_WORLD] = ToyWorld }
	end
end

local function lastLine(printed: { string }): string
	return printed[#printed] or "(nothing printed)"
end

local function verdictLine(printed: { string }, label: string): string
	for _, line in printed do
		if string.sub(line, 1, #label + 1) == label .. " " then
			return line
		end
	end
	return lastLine(printed)
end

-- 1. Golden values and bundles ----------------------------------------------------------------------------

for _, file in { "build/game.rbxl", "build/specs.rbxl" } do
	if not fs.isFile(file) then
		print(`selftest: {file} is missing: run tools/verify.sh, which builds it`)
		process.exit(1)
	end
end
fs.writeDir(OUT)
local goldenArgs = { "run", "tools/cloud/make_golden.luau", "--out", GOLDEN }
if not FULL then
	table.insert(goldenArgs, "--quick")
end
must("lune", goldenArgs)
local golden = serde.decode("json", fs.readFile(GOLDEN))

local TASKS = { "smoke1", "smoke2", "smoke3", "run_specs" }
for _, name in TASKS do
	must("lune", {
		"run",
		"tools/cloud/bundle.luau",
		`tools/cloud/tasks/{name}.luau`,
		`{OUT}/{name}.bundle.luau`,
		"--golden",
		GOLDEN,
	})
end

-- A copy of the golden values with one thing changed, and the bundles made from it.
local function wrongGolden(change: (golden: any) -> ()): string
	local copy = serde.decode("json", fs.readFile(GOLDEN))
	change(copy)
	local file = `{OUT}/golden.wrong.json`
	fs.writeFile(file, serde.encode("json", copy))
	return file
end

type Case = {
	name: string,
	label: string,
	kind: string,
	place: string,
	project: string,
	overrides: ((dataModel: any) -> { [string]: any })?,
	spoil: (golden: any) -> (),
	rerunWhenSpoiled: boolean,
}

local smoke2 = golden.smoke2
local cases: { Case } = {
	{
		name = "smoke1",
		label = "SMOKE-1",
		kind = "smoke1",
		place = "build/game.rbxl",
		project = "default.project.json",
		spoil = function(copy: any)
			copy.smoke1.probe.rng.ints[3] += 1
		end,
		rerunWhenSpoiled = true,
	},
}
if smoke2.facts ~= nil then
	table.insert(cases, {
		name = "smoke2",
		label = "SMOKE-2",
		kind = "smoke2",
		place = "build/game.rbxl",
		project = "default.project.json",
		overrides = standInToyWorld(smoke2.facts, smoke2.classes, smoke2.rootName),
		spoil = function(copy: any)
			copy.smoke2.facts.boundsMax[2] += 0.5
		end,
		rerunWhenSpoiled = true,
	})
else
	print("selftest: SMOKE-2 not exercised, there are no expected facts (ToyWorld.luau is missing)")
end
if FULL then
	table.insert(cases, {
		name = "run_specs",
		label = "SPECS",
		kind = "specs",
		place = "build/specs.rbxl",
		project = "specs.project.json",
		spoil = function(copy: any)
			copy.specs.expected.Rng.passed += 1
		end,
		-- Running every spec a second time would only repeat the same code path: compare.luau applies
		-- the same rule to the first report.
		rerunWhenSpoiled = false,
	})
end

-- 2 to 4. Run, compare, then run against a wrong expectation -------------------------------------------------

for _, case in cases do
	local bundle = `{OUT}/{case.name}.bundle.luau`
	local taskFile = `{OUT}/{case.name}.task.json`

	local task, printed = runTask(bundle, case.place, case.project, case.overrides)
	fs.writeFile(taskFile, serde.encode("json", task, true))
	local result = if task.state == "COMPLETE" then task.output.results[1] else nil
	local line = verdictLine(printed, case.label)
	check(task.state == "COMPLETE", `{case.name} threw: {if task.error then task.error.message else ""}`)
	check(result ~= nil and result.ok == true, `{case.name} did not report ok: {line}`)
	check(string.find(line, case.label .. " OK", 1, true) == 1, `{case.name} did not print "{case.label} OK": {line}`)
	local compared, compareOutput =
		run("lune", { "run", "tools/cloud/compare.luau", case.kind, taskFile, "--golden", GOLDEN })
	check(compared, `compare.luau rejected the {case.name} result:\n{compareOutput}`)
	if result ~= nil and result.ok then
		print(`selftest: {line}`)
	else
		for _, printedLine in printed do
			print("    " .. printedLine)
		end
	end

	-- The same run must fail, inside the task and in compare.luau, when one expected value is wrong.
	local wrong = wrongGolden(case.spoil)
	if case.rerunWhenSpoiled then
		local wrongBundle = `{OUT}/{case.name}.wrong.bundle.luau`
		must("lune", {
			"run",
			"tools/cloud/bundle.luau",
			`tools/cloud/tasks/{case.name}.luau`,
			wrongBundle,
			"--golden",
			wrong,
		})
		local wrongTask, wrongPrinted = runTask(wrongBundle, case.place, case.project, case.overrides)
		local wrongResult = if wrongTask.state == "COMPLETE" then wrongTask.output.results[1] else nil
		local wrongLine = verdictLine(wrongPrinted, case.label)
		check(
			wrongResult ~= nil and wrongResult.ok == false and #wrongResult.problems > 0,
			`{case.name} did not report a problem when an expected value was changed`
		)
		check(
			string.find(wrongLine, case.label .. " FAIL", 1, true) == 1,
			`{case.name} did not print "{case.label} FAIL" when an expected value was changed: {wrongLine}`
		)
	end
	local wrongCompared = run("lune", { "run", "tools/cloud/compare.luau", case.kind, taskFile, "--golden", wrong })
	check(not wrongCompared, `compare.luau accepted the {case.name} result against a changed expected value`)
end

if failures > 0 then
	print(`selftest: {failures} checks failed`)
	process.exit(1)
end
print(
	`selftest: cloud tools OK on the build machine: {#TASKS} task scripts bundle and compile, {#cases} ran against stand-ins{if FULL
		then ""
		else " (the spec run was not exercised, use --full)"}`
)
print("selftest: this is not an engine run")
