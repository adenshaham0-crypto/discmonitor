--!strict
-- Judges, on the build machine, what a task returned from Roblox against what Lune computed.
-- Usage: lune run tools/cloud/compare.luau <smoke1|chunk1|chunk2|chunk3|round0|round1|specs> <task.json> [--version N] [--golden <file>]
--
-- <task.json> is the task as Roblox returns it once it has finished (tools/cloud/task.sh saves it under
-- build/cloud/). The returned table is output.results[1]. The pass rules are the same functions the task
-- ran inside Roblox (tools/cloud/tasks/kit.luau), applied here to the returned facts, so the verdict does
-- not rest on the line the engine printed. Exit code 0: no difference. 1: differences, listed. 2: bad input.

local fs = require("@lune/fs")
local process = require("@lune/process")
local serde = require("@lune/serde")

local Kit = require("./tasks/kit")

local function fail(message: string): never
	print("compare: " .. message)
	process.exit(2)
	error(message)
end

local kind: string? = nil
local taskFile: string? = nil
local goldenFile = "build/cloud/golden.json"
local version: number? = nil
local index = 1
while index <= #process.args do
	local arg = process.args[index]
	if arg == "--golden" then
		index += 1
		goldenFile = process.args[index] or fail("--golden needs a file")
	elseif arg == "--version" then
		index += 1
		version = tonumber(process.args[index]) or fail("--version needs a number")
	elseif kind == nil then
		kind = arg
	elseif taskFile == nil then
		taskFile = arg
	else
		fail(`unexpected argument {arg}`)
	end
	index += 1
end
if kind == nil or taskFile == nil then
	fail(
		"usage: lune run tools/cloud/compare.luau <smoke1|chunk1|chunk2|chunk3|round0|round1|specs> <task.json> [--version N]"
	)
end
assert(kind and taskFile)
for _, file in { taskFile, goldenFile } do
	if not fs.isFile(file) then
		fail(`{file} does not exist`)
	end
end

local golden = serde.decode("json", fs.readFile(goldenFile))
local task = serde.decode("json", fs.readFile(taskFile))
local KINDS = { smoke1 = true, chunk1 = true, chunk2 = true, chunk3 = true, round0 = true, round1 = true, specs = true }
local expected = if KINDS[kind] then golden[kind] else nil
if expected == nil then
	fail(`unknown check "{kind}": use smoke1, chunk1, chunk2, chunk3, round0, round1 or specs`)
end

local problems: { string } = {}
local notes: { string } = {}
local summary = ""

local result = if type(task.output) == "table" and type(task.output.results) == "table"
	then task.output.results[1]
	else nil
if task.state ~= "COMPLETE" then
	table.insert(problems, `the task state is {tostring(task.state)}, not COMPLETE`)
elseif type(result) ~= "table" then
	table.insert(problems, "the task returned no table (output.results[1])")
elseif kind == "smoke1" then
	Kit.checkSmoke1(expected, result, problems)
	summary = `{tostring(result.loaded)} of {expected.moduleCount} modules loaded, probe values within {Kit.TOLERANCE}`
elseif kind == "chunk1" then
	Kit.checkChunk1(expected, result, problems, notes)
	summary =
		`{expected.maxPlots} plots {expected.spacing} studs apart, {tostring(expected.facts.free.baseParts)} base parts each, nothing drawn on the server`
elseif kind == "chunk2" then
	Kit.checkChunk2(expected, result, problems, notes)
	local layouts: { string } = {}
	for index = 1, 3 do
		table.insert(layouts, tostring(expected.steps[index].layout))
	end
	summary =
		`{#expected.steps} actions through YardService.act, Layout {table.concat(layouts, " then ")}, every outcome as in Lune and the contract`
elseif kind == "chunk3" then
	Kit.checkChunk3(expected, result, problems, notes)
	local last = expected.steps[#expected.steps]
	summary =
		`{#expected.steps} steps through YardService.act and tick, Layout {tostring(last.layout)}, Glow {string.format(
			"%.2f",
			last.glow
		)}, every outcome as in Lune and the contract, the HUD built`
elseif kind == "round0" then
	Kit.checkRound0(expected, result, problems, notes)
	local run = expected.run
	summary =
		`{#run.boards} par layouts re-traced, {#run.steps} script steps on board {tostring(run.scriptBoard)}, result {tostring(
			run.result.points
		)} points, answers only under ServerScriptService`
elseif kind == "round1" then
	Kit.checkRound1(expected, result, problems, notes)
	local run = expected.run
	summary =
		`boards {tostring(run.b1.id)}, {tostring(run.b2.id)}, {tostring(run.b3.id)} through YardService and RoundService, round 1 {tostring(
			run.r1End.result.points
		)} points, the yard paid for the time away, a mid-round leave, the R1 HUD and results panel built`
elseif kind == "specs" then
	Kit.checkSpecs(expected, result, problems)
	summary = `{expected.specCount} specs, {expected.caseCount} cases`
end

if type(result) == "table" then
	if result.ok ~= (#problems == 0) then
		table.insert(
			notes,
			`the task itself reported ok={tostring(result.ok)}, the build machine finds {#problems} problems`
		)
	end
	if version ~= nil and result.placeVersion ~= version then
		table.insert(
			notes,
			`the task ran on version {version} and game.PlaceVersion reported {tostring(result.placeVersion)}`
		)
	end
end

for _, note in notes do
	print(`compare: note: {note}`)
end
if #problems == 0 then
	print(`compare: {kind} is the same as Lune ({summary})`)
else
	print(`compare: {kind} DIFFERS from Lune, {#problems} problems`)
	for _, problem in problems do
		print("  - " .. problem)
	end
	process.exit(1)
end
