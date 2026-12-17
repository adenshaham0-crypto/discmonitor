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
--   2. runs the bundled SMOKE-1, CHUNK-1, CHUNK-2, CHUNK-3, ROUND-0 and spec-run scripts under Lune. `game` is the place file
--      Rojo built, read with Lune's roblox library, so the instance names, classes, Lighting and project-file
--      properties are the real ones. For SMOKE-1 and the spec run, `require` of a ModuleScript loads the file it
--      was built from, through Lune. CHUNK-1 to CHUNK-3 and ROUND-0 run the real ToyWorld and YardService (and Hud) from the place's
--      own module sources, through tools/cloud/engine_standin.luau, which stands in for the few engine methods
--      Lune lacks (GetPivot, GetBoundingBox, ...).
--   3. feeds each returned table through compare.luau, as task.sh does.
--   4. repeats 2 and 3 with one expected value changed, and requires a FAIL each time. For CHUNK-2, CHUNK-3 and
--      ROUND-1 it also feeds Kit.chunk2Contract, Kit.chunk3Contract and Kit.round1Contract copies of Lune's values
--      with one contract value changed, and requires a problem each time.
--   5. runs tools/cloud/dryrun_chunk2.luau: both boot scripts, one player joins, the client draws, taps on the
--      yard go through the camera, BuildController, SessionController, the Act remote and YardService.
--   6. runs tools/cloud/dryrun_chunk3.luau: the HUD builds (U1, U2, U5), the tap-to-redraw steps of a place and a
--      flip are counted, the Glow label is compared with the server, a crystal is bought, upgraded, picked up and
--      put back through the HUD buttons. It waits about two seconds of real time to watch the Glow label.
--   7. runs tools/cloud/dryrun_round1.luau: Play shows after 40 s idle (world.skip, no real wait), a round on the
--      board through the HUD and taps, Done, the results panel, Home in the middle of a second, and the Glow label
--      watched for three seconds of real time after it.
--   8. runs tools/cloud/dryrun_polish.luau with the same golden values: every polish check of pass 1
--      (tools/cloud/polish/*.luau, build/polish/spec.md 4.8), each on a fresh world in a process of its own, and
--      requires its line "dryrun-polish: OK".
-- SMOKE-3 is only bundled and compiled: there is no DataStore here.
--
-- Without --full (this is what tools/verify.sh runs, in a minute or two, mostly the real-time waits of the
-- four dry runs) the spec run is only bundled
-- and compiled. With --full the specs are also run under Lune for their pass counts and the spec-run
-- script is run against build/specs.rbxl, which takes about five seconds. specs.sh does that before it
-- uploads anything. Everything is written under build/cloud/selftest/; golden.json is left alone.

local fs = require("@lune/fs")
local luau = require("@lune/luau")
local process = require("@lune/process")
local roblox = require("@lune/roblox")
local serde = require("@lune/serde")

local Standin = require("./engine_standin")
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

-- Calls a loaded task script and returns the task as Roblox would report it.
local function asTask(chunk: (...any) -> ...any): any
	local ok, result = pcall(chunk)
	if not ok then
		return { state = "FAILED", error = { code = "SCRIPT_ERROR", message = tostring(result) } }
	end
	-- Through JSON and back, as the real result is: this also proves the table can be serialised.
	local encodedOk, encoded = pcall(serde.encode, "json", { state = "COMPLETE", output = { results = { result } } })
	if not encodedOk then
		return { state = "FAILED", error = { code = "NOT_JSON", message = tostring(encoded) } }
	end
	return serde.decode("json", encoded)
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
	return asTask(chunk), printed
end

-- Runs a bundled task script against a place file with the real game modules, through engine_standin.luau.
local function runTaskInStandin(bundleFile: string, placeFile: string): (any, { string })
	local world = Standin.world(placeFile)
	local vm = Standin.vm(world, "task")
	local printed: { string } = {}
	vm.env.print = function(...: any)
		local parts: { string } = {}
		for _, value in { ... } do
			table.insert(parts, tostring(value))
		end
		table.insert(printed, table.concat(parts, " "))
	end
	local reported = asTask(vm.load(fs.readFile(bundleFile), bundleFile))
	for _, line in world.errors do
		table.insert(printed, line)
	end
	return reported, printed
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

local TASKS = { "smoke1", "chunk1", "chunk2", "chunk3", "round0", "round1", "smoke3", "run_specs" }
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
	standin: boolean?,
	spoil: (golden: any) -> (),
	rerunWhenSpoiled: boolean,
}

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
table.insert(cases, {
	name = "chunk1",
	label = "CHUNK-1",
	kind = "chunk1",
	place = "build/game.rbxl",
	project = "default.project.json",
	standin = true,
	spoil = function(copy: any)
		copy.chunk1.facts.second.boundsMax[2] += 0.5
	end,
	rerunWhenSpoiled = true,
})
table.insert(cases, {
	name = "chunk2",
	label = "CHUNK-2",
	kind = "chunk2",
	place = "build/game.rbxl",
	project = "default.project.json",
	standin = true,
	spoil = function(copy: any)
		copy.chunk2.steps[2].layout = copy.chunk2.steps[1].layout
	end,
	rerunWhenSpoiled = true,
})
table.insert(cases, {
	name = "chunk3",
	label = "CHUNK-3",
	kind = "chunk3",
	place = "build/game.rbxl",
	project = "default.project.json",
	standin = true,
	spoil = function(copy: any)
		copy.chunk3.steps[2].glow += 0.01
	end,
	rerunWhenSpoiled = true,
})
table.insert(cases, {
	name = "round0",
	label = "ROUND-0",
	kind = "round0",
	place = "build/game.rbxl",
	project = "default.project.json",
	standin = true,
	spoil = function(copy: any)
		copy.round0.run.boards[1].rate += 0.01
	end,
	rerunWhenSpoiled = true,
})
table.insert(cases, {
	name = "round1",
	label = "ROUND-1",
	kind = "round1",
	place = "build/game.rbxl",
	project = "default.project.json",
	standin = true,
	spoil = function(copy: any)
		copy.round1.run.home1.yardGlow += 0.01
	end,
	rerunWhenSpoiled = true,
})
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

	local function runCase(file: string): (any, { string })
		if case.standin then
			return runTaskInStandin(file, case.place)
		end
		return runTask(file, case.place, case.project, case.overrides)
	end
	local task, printed = runCase(bundle)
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
		local wrongTask, wrongPrinted = runCase(wrongBundle)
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

-- The contract's own chunk 2 values must catch a rules regression even when Lune and the engine agree on it.
do
	for _, spoil in
		{
			function(steps: any)
				steps[2].rate = steps[1].rate
			end,
			function(steps: any)
				steps[3].layout = steps[2].layout
			end,
			function(steps: any)
				steps[6].reason = "bad_request"
			end,
			function(steps: any)
				steps[11].ok = true
			end,
		}
	do
		local steps = serde.decode("json", fs.readFile(GOLDEN)).chunk2.steps
		local clean: { string } = {}
		Kit.chunk2Contract(steps, clean, "")
		check(#clean == 0, `Kit.chunk2Contract finds problems in Lune's own steps: {table.concat(clean, "; ")}`)
		spoil(steps)
		local found: { string } = {}
		Kit.chunk2Contract(steps, found, "")
		check(#found > 0, "Kit.chunk2Contract accepted steps with a contract value changed")
	end
end

-- The same for chunk 3: Glow 12.65, the crystal's price, the early refusal, c2 and the 300 s cap.
do
	for _, spoil in
		{
			function(steps: any)
				steps[2].glow = steps[2].glow * 2
			end,
			function(steps: any)
				steps[3].cost = 13
			end,
			function(steps: any)
				steps[4].reason = "bad_request"
			end,
			function(steps: any)
				steps[6].layout = steps[5].layout
			end,
			function(steps: any)
				steps[7].paid = steps[7].rate * 1000
			end,
		}
	do
		local steps = serde.decode("json", fs.readFile(GOLDEN)).chunk3.steps
		local clean: { string } = {}
		Kit.chunk3Contract(steps, clean, "")
		check(#clean == 0, `Kit.chunk3Contract finds problems in Lune's own steps: {table.concat(clean, "; ")}`)
		spoil(steps)
		local found: { string } = {}
		Kit.chunk3Contract(steps, found, "")
		check(#found > 0, "Kit.chunk3Contract accepted steps with a contract value changed")
	end
end

-- The same for ROUND-1: the contract's values catch a glue regression even when the model and the services agree.
do
	for _, spoil in
		{
			function(run: any)
				run.home1.away.gain = run.home1.away.gain * 2
			end,
			function(run: any)
				run.afterBegin.attrs.Mode = "home"
			end,
			function(run: any)
				run.b2.id = run.b1.id
			end,
			function(run: any)
				run.closed.attrs.BoardId = run.b3.id
			end,
			function(run: any)
				run.idle.done.reason = "round_over"
			end,
		}
	do
		local copy = serde.decode("json", fs.readFile(GOLDEN)).round1.run
		local clean: { string } = {}
		Kit.round1Contract(copy, clean, "")
		check(#clean == 0, `Kit.round1Contract finds problems in Lune's own run: {table.concat(clean, "; ")}`)
		spoil(copy)
		local found: { string } = {}
		Kit.round1Contract(copy, found, "")
		check(#found > 0, "Kit.round1Contract accepted a run with a contract value changed")
	end
end

-- 5. Both boot scripts, against the same stand-in, with taps ---------------------------------------------------

local dryOk, dryOutput = run("lune", { "run", "tools/cloud/dryrun_chunk2.luau", "--golden", GOLDEN })
check(dryOk, `dryrun_chunk2.luau failed:\n{dryOutput}`)
if dryOk then
	for line in string.gmatch(dryOutput, "[^\n]+") do
		if
			string.find(line, "BOOT-OK", 1, true)
			or string.find(line, "[Glowyard] ACT", 1, true)
			or string.find(line, "dryrun: OK", 1, true)
		then
			print(`selftest: {line}`)
		end
	end
end

-- 6. Chunk 3: the HUD, a crystal bought and upgraded through HUD buttons, the Glow label against the server ------

local dry3Ok, dry3Output = run("lune", { "run", "tools/cloud/dryrun_chunk3.luau", "--golden", GOLDEN })
check(dry3Ok, `dryrun_chunk3.luau failed:\n{dry3Output}`)
if dry3Ok then
	for line in string.gmatch(dry3Output, "[^\n]+") do
		if string.find(line, "dryrun3: OK", 1, true) then
			print(`selftest: {line}`)
		end
	end
end

-- 7. Round Toy R1: Play after 40 s idle, a round through the HUD, Done, results, Home mid-second ---------------

local dryR1Ok, dryR1Output = run("lune", { "run", "tools/cloud/dryrun_round1.luau", "--golden", GOLDEN })
check(dryR1Ok, `dryrun_round1.luau failed:\n{dryR1Output}`)
if dryR1Ok then
	for line in string.gmatch(dryR1Output, "[^\n]+") do
		if string.find(line, "dryrun-r1: OK", 1, true) then
			print(`selftest: {line}`)
		end
	end
end

-- 8. Polish pass 1: every polish check, each on a fresh world ------------------------------------------------------

local polishOk, polishOutput = run("lune", { "run", "tools/cloud/dryrun_polish.luau", "--golden", GOLDEN })
local polishLine = string.find(polishOutput, "dryrun-polish: OK", 1, true) ~= nil
check(polishOk and polishLine, `dryrun_polish.luau failed:\n{polishOutput}`)
if polishOk and polishLine then
	for line in string.gmatch(polishOutput, "[^\r\n]+") do
		if string.find(line, "polish[", 1, true) == 1 or string.find(line, "dryrun-polish: OK", 1, true) then
			print(`selftest: {line}`)
		end
	end
end

if failures > 0 then
	print(`selftest: {failures} checks failed`)
	process.exit(1)
end
print(
	`selftest: cloud tools OK on the build machine: {#TASKS} task scripts bundle and compile, {#cases} ran against stand-ins, the chunk 2 boot and tap, chunk 3 HUD, R1 round and polish dry runs passed (boot files say chunk {golden.boot.chunk}){if FULL
		then ""
		else " (the spec run was not exercised, use --full)"}`
)
print("selftest: this is not an engine run")
