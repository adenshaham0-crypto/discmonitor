--!strict
-- Turns a task script into the one self-contained script that is sent to Roblox.
-- Usage: lune run tools/cloud/bundle.luau <task.luau> <out.luau> [--golden <golden.json>]
--
-- A Luau Execution task receives a single script and can only require what is inside the place, so
-- anything a task needs from the build machine has to be pasted into it. The bundle is:
--
--   local function __glowyard_task(...) <line 1 of the task script>
--   <the rest of the task script, unchanged>
--   end
--   return __glowyard_task({ kit = <tools/cloud/tasks/kit.luau>, golden = <golden.json as a Luau table> })
--
-- The task script reads that table from `...`. Its first line stays on line 1, so a line number in an
-- engine error message is the line number in the task file.
-- The expected values are those in build/cloud/golden.json: run make_golden.luau first.

local fs = require("@lune/fs")
local luau = require("@lune/luau")
local process = require("@lune/process")
local serde = require("@lune/serde")

local KIT_FILE = "tools/cloud/tasks/kit.luau"
local MAX_SCRIPT_BYTES = 4 * 1000 * 1000 -- "Scripts can be up to 4 MB in size" (LuauExecutionSessionTask)

local function fail(message: string): never
	print("bundle: " .. message)
	process.exit(2)
	error(message)
end

local function isArray(value: { [any]: any }): boolean
	local count = 0
	for _ in value do
		count += 1
	end
	return count == #value
end

-- A JSON-shaped value as Luau source. Keys are sorted so the same input always gives the same text.
local function toLuau(value: any): string
	local kind = type(value)
	if kind == "string" then
		return string.format("%q", value)
	elseif kind == "number" then
		if value ~= value then
			return "(0/0)"
		elseif value == math.huge then
			return "math.huge"
		elseif value == -math.huge then
			return "-math.huge"
		end
		return string.format("%.17g", value)
	elseif kind == "boolean" then
		return tostring(value)
	elseif kind == "table" then
		local parts: { string } = {}
		if isArray(value) then
			for _, item in value do
				table.insert(parts, toLuau(item))
			end
		else
			local keys: { any } = {}
			for key in value do
				table.insert(keys, key)
			end
			table.sort(keys, function(a, b)
				return tostring(a) < tostring(b)
			end)
			for _, key in keys do
				table.insert(parts, `[{toLuau(key)}] = {toLuau(value[key])}`)
			end
		end
		return "{ " .. table.concat(parts, ", ") .. " }"
	end
	return fail(`cannot write a {kind} into a task script`)
end

local taskFile: string? = nil
local outFile: string? = nil
local goldenFile = "build/cloud/golden.json"
local index = 1
while index <= #process.args do
	local arg = process.args[index]
	if arg == "--golden" then
		index += 1
		goldenFile = process.args[index] or fail("--golden needs a file")
	elseif taskFile == nil then
		taskFile = arg
	elseif outFile == nil then
		outFile = arg
	else
		fail(`unexpected argument {arg}`)
	end
	index += 1
end
if taskFile == nil or outFile == nil then
	fail("usage: lune run tools/cloud/bundle.luau <task.luau> <out.luau> [--golden <golden.json>]")
end
assert(taskFile and outFile)
if not fs.isFile(taskFile) then
	fail(`{taskFile} does not exist`)
end
if not fs.isFile(goldenFile) then
	fail(`{goldenFile} does not exist: run "lune run tools/cloud/make_golden.luau" first`)
end

local golden = serde.decode("json", fs.readFile(goldenFile))
local bundle = table.concat({
	"local function __glowyard_task(...) " .. fs.readFile(taskFile),
	"end",
	"return __glowyard_task({ kit = (function()",
	fs.readFile(KIT_FILE),
	"end)(), golden = " .. toLuau(golden) .. " })",
	"",
}, "\n")

-- A syntax error here would only show up as a failed task after a publish, so catch it now.
local compiled, compileError = pcall(luau.compile, bundle)
if not compiled then
	fail(`{taskFile} does not compile once bundled: {tostring(compileError)}`)
end
if #bundle > MAX_SCRIPT_BYTES then
	fail(`{taskFile} is {#bundle} bytes once bundled, over the 4 MB limit for a task script`)
end

fs.writeFile(outFile, bundle)
print(`bundle: {taskFile} -> {outFile} ({#bundle} bytes)`)
