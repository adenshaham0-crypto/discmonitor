--!strict
-- Computes, under Lune, everything an engine check is compared against, and writes it to
-- build/cloud/golden.json.  Usage: lune run tools/cloud/make_golden.luau [--print] [--out <file> [--quick]]
--
-- Nothing in the output is typed by hand. Each value comes from the real modules in src/, from the place
-- trees Rojo would build (rojo sourcemap), or from the spec files themselves:
--   smoke1  the ModuleScripts the sweep must load, and the probe values (tools/cloud/tasks/kit.luau)
--   smoke2  the facts ToyWorld.describe should report for the Stage 0 yard, and the Lighting block
--   specs   which specs cannot run in Roblox and why, and the pass counts of the others under Lune
--
-- It is run again before every engine check, so the expected values always match the code just published.
-- --quick leaves out the Lune pass counts (running the specs takes two seconds). It is for selftest.luau
-- only and must be given with --out, so the real golden.json is never a partial one.

local fs = require("@lune/fs")
local process = require("@lune/process")
local serde = require("@lune/serde")

local Game = require("../../src/shared/Logic/Game")
local YardBlueprint = require("../../src/shared/World/YardBlueprint")
local TestKit = require("../../tests/lib/TestKit")
local Kit = require("./tasks/kit")

local DEFAULT_OUT = "build/cloud/golden.json"
local TOY_WORLD = "src/server/Services/ToyWorld.luau"

type Node = { name: string, className: string, filePaths: { string }?, children: { Node }? }

local function fail(message: string): never
	print("make_golden: " .. message)
	process.exit(2)
	error(message)
end

local function sourcemap(project: string): Node
	local result = process.exec("rojo", { "sourcemap", project })
	if not result.ok then
		fail(`rojo sourcemap {project} failed\n{result.stderr}`)
	end
	return serde.decode("json", result.stdout)
end

-- Every node of a sourcemap by its full name ("ReplicatedStorage.Shared.Util.Rng"), as GetFullName gives it.
local function index(root: Node): { [string]: Node }
	local byName: { [string]: Node } = {}
	local function walk(node: Node, prefix: string)
		for _, child in node.children or {} do
			local fullName = if prefix == "" then child.name else `{prefix}.{child.name}`
			byName[fullName] = child
			walk(child, fullName)
		end
	end
	walk(root, "")
	return byName
end

local function moduleNamesUnder(byName: { [string]: Node }, folder: string): { string }
	local names: { string } = {}
	for fullName, node in byName do
		if node.className == "ModuleScript" and string.sub(fullName, 1, #folder + 1) == folder .. "." then
			table.insert(names, fullName)
		end
	end
	return names
end

-- SMOKE-1 -----------------------------------------------------------------------------------------------

local function smoke1(game: { [string]: Node }): { [string]: any }
	local modules: { string } = {}
	for _, folder in Kit.SWEEP_FOLDERS do
		if game[folder] == nil then
			fail(`{folder} is not in the place Rojo builds`)
		end
		for _, name in moduleNamesUnder(game, folder) do
			table.insert(modules, name)
		end
	end
	for _, name in Kit.SWEEP_MODULES do
		if game[name] == nil or game[name].className ~= "ModuleScript" then
			fail(`{name} is not a ModuleScript in the place Rojo builds`)
		end
		table.insert(modules, name)
	end
	table.sort(modules)

	local probe = Kit.probe(function(path: string): any
		return require("../../src/shared/" .. path)
	end)

	local serverMain = game[Kit.SERVER_MAIN]
	local clientMain = game[Kit.CLIENT_MAIN]
	return {
		modules = modules,
		moduleCount = #modules,
		probe = probe,
		serverMainClass = if serverMain then serverMain.className else "",
		clientMainClass = if clientMain then clientMain.className else "",
	}
end

-- SMOKE-2 -----------------------------------------------------------------------------------------------

-- Half the size of a part's box along the world axes, after BasePart.Orientation (degrees; Y, then X, then Z).
local function worldHalfExtents(size: { number }, rot: { number }?): (number, number, number)
	local hx, hy, hz = size[1] / 2, size[2] / 2, size[3] / 2
	if rot == nil then
		return hx, hy, hz
	end
	local cx, sx = math.cos(math.rad(rot[1])), math.sin(math.rad(rot[1]))
	local cy, sy = math.cos(math.rad(rot[2])), math.sin(math.rad(rot[2]))
	local cz, sz = math.cos(math.rad(rot[3])), math.sin(math.rad(rot[3]))
	-- R = Ry * Rx * Rz, row by row.
	local r11, r12, r13 = cy * cz + sy * sx * sz, sy * sx * cz - cy * sz, sy * cx
	local r21, r22, r23 = cx * sz, cx * cz, -sx
	local r31, r32, r33 = cy * sx * sz - sy * cz, sy * sz + cy * sx * cz, cy * cx
	return math.abs(r11) * hx + math.abs(r12) * hy + math.abs(r13) * hz,
		math.abs(r21) * hx + math.abs(r22) * hy + math.abs(r23) * hz,
		math.abs(r31) * hx + math.abs(r32) * hy + math.abs(r33) * hz
end

local function toyWorldNumber(source: string, name: string): number
	local text = string.match(source, "ToyWorld%." .. name .. "%s*=%s*(%-?[%d%.]+)")
	local value = tonumber(text)
	if value == nil then
		return fail(`could not read ToyWorld.{name} from {TOY_WORLD}`)
	end
	return value
end

local function smoke2(): { [string]: any }
	local notes: { string } = {}
	local out: { [string]: any } = { entry = Kit.TOY_WORLD, notes = notes }

	-- The Lighting block of the game's project file is what the published place should carry.
	local project = serde.decode("json", fs.readFile("default.project.json"))
	local lighting = project.tree.Lighting and project.tree.Lighting["$properties"]
	if lighting ~= nil then
		out.lighting = {
			clockTime = lighting.ClockTime,
			globalShadows = lighting.GlobalShadows,
			ambient = lighting.Ambient,
		}
	else
		table.insert(notes, "default.project.json has no Lighting block, so lighting is reported but not compared")
	end

	if not fs.isFile(TOY_WORLD) then
		table.insert(notes, `{TOY_WORLD} does not exist, so there are no expected facts`)
		return out
	end
	local source = fs.readFile(TOY_WORLD)
	local rootName = string.match(source, 'ToyWorld%.ROOT_NAME%s*=%s*"([^"]+)"')
	if rootName == nil then
		fail(`could not read ToyWorld.ROOT_NAME from {TOY_WORLD}`)
	end
	local spawnTileX = toyWorldNumber(source, "SPAWN_TILE_X")
	local spawnTileY = toyWorldNumber(source, "SPAWN_TILE_Y")

	-- The same calls ToyWorld.buildStage0 makes, with plot 1 at the world origin.
	local session = Game.open(Game.newData(0, 0))
	local data = session.data
	local layers = {
		{ name = "Base", blueprint = YardBlueprint.base(data.yardSize, session.terrain) },
		{
			name = "Pieces",
			blueprint = YardBlueprint.pieces(data.yardSize, session.terrain, session.pieces, session.result),
		},
		{ name = "Beam", blueprint = YardBlueprint.beam(session.result) },
	}

	local spawnX, spawnZ = YardBlueprint.tileCenter(spawnTileX, spawnTileY)
	local spawnPos = { spawnX, -0.5, spawnZ }
	local spawnSize = { 6, 1, 6 }

	local counts = { Base = 0, Pieces = 0, Beam = 0 }
	local tiles, lights = 0, 0
	local sunseed: { number }? = nil
	local min = { math.huge, math.huge, math.huge }
	local max = { -math.huge, -math.huge, -math.huge }
	local function grow(pos: { number }, hx: number, hy: number, hz: number)
		local half = { hx, hy, hz }
		for axis = 1, 3 do
			min[axis] = math.min(min[axis], pos[axis] - half[axis])
			max[axis] = math.max(max[axis], pos[axis] + half[axis])
		end
	end
	for _, layer in layers do
		for _, spec in layer.blueprint.parts do
			counts[layer.name] += 1
			if spec.light ~= nil then
				lights += 1
			end
			local name = spec.name or spec.shape
			if string.sub(name, 1, 5) == "Tile_" then
				tiles += 1
			elseif name == "Sunseed" then
				sunseed = spec.pos
			end
			grow(spec.pos, worldHalfExtents(spec.size, spec.rot))
		end
	end
	grow(spawnPos, worldHalfExtents(spawnSize, nil))

	local partCount = counts.Base + counts.Pieces + counts.Beam
	out.facts = {
		plotName = "Plot1",
		plotPath = `Workspace.{rootName}.Plots.Plot1`,
		index = 1,
		yardSize = data.yardSize,
		yardSeed = data.yardSeed,
		layout = data.layout,
		rate = session.baseRate,
		parts = partCount + 1,
		baseParts = counts.Base,
		pieceParts = counts.Pieces,
		beamParts = counts.Beam,
		tiles = tiles,
		lights = lights,
		unanchored = 0,
		boundsMin = min,
		boundsMax = max,
		pivot = { 0, 0, 0 },
		spawn = spawnPos,
		sunseed = sunseed or {},
	}
	-- Everything under Workspace.<root>, the root included, by class.
	out.classes = {
		Folder = 2,
		Model = 4,
		Part = partCount,
		PointLight = lights,
		SpawnLocation = 1,
	}
	out.rootName = rootName
	out.plotChildren = { "Base:Model", "Beam:Model", "Pieces:Model", "Spawn:SpawnLocation" }
	return out
end

-- The spec run -------------------------------------------------------------------------------------------

local function dirName(path: string): string
	return string.match(path, "^(.*)/[^/]*$") or "."
end

-- "tests/specs" + "../../src/shared/Util/Rng" -> "src/shared/Util/Rng"
local function resolve(dir: string, relative: string): string
	local parts: { string } = string.split(dir, "/")
	for _, piece in string.split(relative, "/") do
		if piece == ".." then
			table.remove(parts)
		elseif piece ~= "." and piece ~= "" then
			table.insert(parts, piece)
		end
	end
	return table.concat(parts, "/")
end

local function specs(place: { [string]: Node }, quick: boolean): { [string]: any }
	local inPlace: { [string]: boolean } = {}
	for _, node in place do
		for _, path in node.filePaths or {} do
			inPlace[path] = true
		end
	end

	-- Why a file cannot load in the spec place, following its string requires. nil means it can.
	local verdicts: { [string]: string | boolean } = {}
	local function blocker(file: string): string?
		local known = verdicts[file]
		if known ~= nil then
			return if type(known) == "string" then known else nil
		end
		verdicts[file] = true
		for target in string.gmatch(fs.readFile(file), 'require%(%s*"([^"]+)"%s*%)') do
			local reason: string? = nil
			if string.sub(target, 1, 1) == "@" then
				reason = `requires "{target}", which only exists under Lune`
			else
				local required = resolve(dirName(file), target) .. ".luau"
				if not inPlace[required] then
					reason = `requires {required}, which is not in the spec place`
				else
					local deeper = blocker(required)
					if deeper ~= nil then
						reason = `requires {required}, which {deeper}`
					end
				end
			end
			if reason ~= nil then
				verdicts[file] = reason
				return reason
			end
		end
		return nil
	end

	local folder = Kit.SPECS_FOLDER
	local names: { string } = {}
	local files: { [string]: string } = {}
	for fullName, node in place do
		local name = string.match(fullName, "^" .. string.gsub(folder, "%.", "%%.") .. "%.(.+)%.spec$")
		if name ~= nil and node.className == "ModuleScript" and node.filePaths then
			table.insert(names, name)
			files[name] = node.filePaths[1]
		end
	end
	table.sort(names)
	if #names == 0 then
		fail(`no spec ModuleScripts under {folder} in specs.project.json`)
	end

	local skip: { [string]: string } = {}
	local expected: { [string]: { passed: number, failed: number } } = {}
	local specCount, caseCount = 0, 0
	for _, name in names do
		local reason = blocker(files[name])
		if reason ~= nil then
			skip[name] = reason
			continue
		end
		if quick then
			continue
		end
		local kit, results = TestKit.new()
		local ok, specOrErr = pcall(require, "../../" .. string.gsub(files[name], "%.luau$", ""))
		if not ok then
			results.failed += 1
		elseif not pcall(specOrErr :: any, kit) then
			results.failed += 1
		end
		expected[name] = { passed = results.passed, failed = results.failed }
		specCount += 1
		caseCount += results.passed + results.failed
	end

	if not quick and specCount == 0 then
		fail(`every spec under {folder} would be skipped in the engine, so the spec run would prove nothing`)
	end

	return {
		folder = folder,
		testKit = Kit.TEST_KIT,
		names = names,
		skip = skip,
		expected = expected,
		specCount = specCount,
		caseCount = caseCount,
		quick = quick,
	}
end

-- Main ---------------------------------------------------------------------------------------------------

local outFile = DEFAULT_OUT
local quick, printAll = false, false
local argIndex = 1
while argIndex <= #process.args do
	local arg = process.args[argIndex]
	if arg == "--out" then
		argIndex += 1
		outFile = process.args[argIndex] or fail("--out needs a file")
	elseif arg == "--quick" then
		quick = true
	elseif arg == "--print" then
		printAll = true
	else
		fail(`unexpected argument {arg}`)
	end
	argIndex += 1
end
if quick and outFile == DEFAULT_OUT then
	fail(`--quick must be given with --out, so that {DEFAULT_OUT} always holds the Lune pass counts`)
end

local golden = {
	smoke1 = smoke1(index(sourcemap("default.project.json"))),
	smoke2 = smoke2(),
	specs = specs(index(sourcemap("specs.project.json")), quick),
}

fs.writeDir(dirName(outFile))
fs.writeFile(outFile, serde.encode("json", golden, true) .. "\n")

if printAll then
	print(serde.encode("json", golden, true))
else
	local skipped: { string } = {}
	for name in golden.specs.skip do
		table.insert(skipped, name)
	end
	table.sort(skipped)
	local facts = golden.smoke2.facts
	print(`golden: {golden.smoke1.moduleCount} modules to load, probe layout {golden.smoke1.probe.starter.layout}`)
	print(
		if facts
			then `golden: stage 0 yard {facts.parts} parts ({facts.baseParts} base, {facts.pieceParts} pieces, {facts.beamParts} beam, 1 spawn)`
			else "golden: no stage 0 facts (ToyWorld.luau is missing)"
	)
	print(
		if quick
			then "golden: quick mode, the specs were not run under Lune"
			else `golden: {golden.specs.specCount} specs and {golden.specs.caseCount} cases expected in the engine`
	)
	print(`golden: specs that cannot run in Roblox: {table.concat(skipped, ", ")}`)
	print(`golden: wrote {outFile}`)
end
