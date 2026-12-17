--!strict
-- Computes, under Lune, everything an engine check is compared against, and writes it to
-- build/cloud/golden.json.  Usage: lune run tools/cloud/make_golden.luau [--print] [--out <file> [--quick]]
--
-- Nothing in the output is typed by hand. Each value comes from the real modules in src/, from the place
-- trees Rojo would build (rojo sourcemap), or from the spec files themselves:
--   smoke1  the ModuleScripts the sweep must load, and the probe values (tools/cloud/tasks/kit.luau)
--   chunk1  the facts ToyWorld.describe should report for a free and an owned plot, which plot each open
--           gets, the instances when every plot is taken, the modules the chunk 1 boot requires, the part
--           counts the client draws for the starter state, and the Lighting block
--   chunk2  every outcome of the chunk 2 script (Kit.CHUNK2) run straight through Game.settle and
--           Game.dispatch, with the Layout, Rate and YardSize after each step; the modules the chunk 2 boot
--           requires; the three project-file properties of contract 4.5. Stops if Lune's steps disagree with
--           the values the contract names (Kit.chunk2Contract), so a rules regression cannot become "expected"
--   chunk3  every outcome of the chunk 3 script (Kit.CHUNK3: light the crystal, tick, buy a crystal, upgrade
--           too early, tick until affordable, upgrade, a 1000 s tick) run straight through Game.settle and
--           Game.dispatch, with Glow, Rate, Layout and YardSize after each step and what each tick paid; the
--           modules the chunk 3 boot requires (Hud must be one). Stops if Lune's steps disagree with the values
--           the contract names (Kit.chunk3Contract)
--   round0  Kit.round0 run under Lune (every par layout re-traced, the scripted round on the lowest-id Tight 5
--           board, its result) and the modules the R0 boot requires. Stops if Lune's run disagrees with the values
--           the Round Toy Contract names (Kit.round0Contract)
--   round1  Kit.round1 run under Lune on a model of YardService's and RoundService's cores written here straight on
--           Round and Game (park = Game.settle, unpark = Game.collectAway, the R1 pick rule, the plot's attributes
--           and its Base part count from YardBlueprint), and the modules the R1 boot requires. Stops if the run
--           disagrees with the values the Round Toy Contract names (Kit.round1Contract)
--   boot    the stage and chunk both Main files print in their BOOT-OK lines (`local STAGE = "round"`,
--           `local CHUNK = "R0"`; a number works too), which must be the same in both, and the part counts the
--           client draws for the starter state. session.sh reads it
--   specs   which specs cannot run in Roblox and why, and the pass counts of the others under Lune
--
-- It is run again before every engine check, so the expected values always match the code just published.
-- --quick leaves out the Lune pass counts (running the specs takes two seconds). It is for selftest.luau
-- only and must be given with --out, so the real golden.json is never a partial one.

local fs = require("@lune/fs")
local process = require("@lune/process")
local serde = require("@lune/serde")

local Balance = require("../../src/shared/Config/Balance")
local Game = require("../../src/shared/Logic/Game")
local YardGen = require("../../src/shared/Logic/YardGen")
local PlotGrid = require("../../src/shared/World/PlotGrid")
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

-- Plot geometry ------------------------------------------------------------------------------------------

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

-- The modules a boot script requires, by full name: `require(script.Parent.X.Y)` and
-- `require(ReplicatedStorage.X.Y)` lines, read from the file the place builds the script from.
local function bootModules(game: { [string]: Node }, mainName: string): { string }
	local main = game[mainName]
	local file = main and main.filePaths and main.filePaths[1]
	if file == nil then
		return fail(`{mainName} is not in the place Rojo builds`)
	end
	local parent = string.match(mainName, "^(.*)%.[^%.]+$") or ""
	local names: { string } = {}
	local source = fs.readFile(file)
	for path in string.gmatch(source, "require%(%s*script%.Parent%.([%w_%.]+)%s*%)") do
		table.insert(names, `{parent}.{path}`)
	end
	for path in string.gmatch(source, "require%(%s*ReplicatedStorage%.([%w_%.]+)%s*%)") do
		table.insert(names, `ReplicatedStorage.{path}`)
	end
	if string.find(source, "require%(%s*[\"']") then
		fail(`{file} has a string require; make_golden.luau only reads instance-path requires`)
	end
	for _, name in names do
		if game[name] == nil or game[name].className ~= "ModuleScript" then
			fail(`{file} requires {name}, which is not a ModuleScript in the place Rojo builds`)
		end
	end
	table.sort(names)
	return names
end

-- CHUNK-1 ----------------------------------------------------------------------------------------------

type Layer = { name: string, blueprint: any }

-- What ToyWorld.describe should report for plot `index` holding `layers` (the server builds the Base only),
-- with the given attribute values. The same arithmetic as ToyWorld: plot origin from PlotGrid, unrotated.
local function plotFacts(
	rootName: string,
	index: number,
	layers: { Layer },
	spawnTile: { number },
	attributes: { yardSize: number, yardSeed: number, layout: string, rate: number }
): ({ [string]: any }, { [string]: number })
	local ox, oy, oz = PlotGrid.origin(index)
	local spawnX, spawnZ = YardBlueprint.tileCenter(spawnTile[1], spawnTile[2])
	local spawnPos = { ox + spawnX, oy - 0.5, oz + spawnZ }
	local spawnSize = { 6, 1, 6 }

	local counts: { [string]: number } = { Base = 0, Pieces = 0, Beam = 0 }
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
	local partCount = 0
	for _, layer in layers do
		for _, spec in layer.blueprint.parts do
			counts[layer.name] += 1
			partCount += 1
			if spec.light ~= nil then
				lights += 1
			end
			local name = spec.name or spec.shape
			local pos = { ox + spec.pos[1], oy + spec.pos[2], oz + spec.pos[3] }
			if string.sub(name, 1, 5) == "Tile_" then
				tiles += 1
			elseif name == "Sunseed" then
				sunseed = pos
			end
			grow(pos, worldHalfExtents(spec.size, spec.rot))
		end
	end
	grow(spawnPos, worldHalfExtents(spawnSize, nil))

	local plotName = PlotGrid.plotName(index)
	local facts = {
		plotName = plotName,
		plotPath = `Workspace.{rootName}.Plots.{plotName}`,
		index = index,
		yardSize = attributes.yardSize,
		yardSeed = attributes.yardSeed,
		layout = attributes.layout,
		rate = attributes.rate,
		parts = partCount + 1,
		baseParts = counts.Base,
		pieceParts = counts.Pieces,
		beamParts = counts.Beam,
		tiles = tiles,
		lights = lights,
		unanchored = 0,
		boundsMin = min,
		boundsMax = max,
		pivot = { ox, oy, oz },
		spawn = spawnPos,
		sunseed = sunseed or {},
	}
	return facts, { parts = partCount, lights = lights }
end

local function chunk1(game: { [string]: Node }): { [string]: any }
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

	local source = fs.readFile(TOY_WORLD)
	local rootName = string.match(source, 'ToyWorld%.ROOT_NAME%s*=%s*"([^"]+)"')
	if rootName == nil then
		return fail(`could not read ToyWorld.ROOT_NAME from {TOY_WORLD}`)
	end
	local spawnTile = { toyWorldNumber(source, "SPAWN_TILE_X"), toyWorldNumber(source, "SPAWN_TILE_Y") }

	-- A free plot: the starter Base, free attributes (Yard Toy Contract 4.2).
	local starterBase = YardBlueprint.base(Balance.START_YARD, YardGen.starter())
	local function free(index: number): ({ [string]: any }, { [string]: number })
		return plotFacts(
			rootName,
			index,
			{ { name = "Base", blueprint = starterBase } },
			spawnTile,
			{ yardSize = Balance.START_YARD, yardSeed = 0, layout = "", rate = 0 }
		)
	end
	-- An owned plot: the Base of the session's yard, the session's attributes. The same Game calls
	-- YardService.open makes.
	local plan = Kit.CHUNK1
	local function owned(index: number, key: number, now: number): ({ [string]: any }, any)
		local session = Game.open(Game.newData(key, now))
		local data = session.data
		local facts = plotFacts(
			rootName,
			index,
			{ { name = "Base", blueprint = YardBlueprint.base(data.yardSize, session.terrain) } },
			spawnTile,
			{ yardSize = data.yardSize, yardSeed = data.yardSeed, layout = data.layout, rate = session.baseRate }
		)
		return facts, session
	end

	local freeFacts, freeCounts = free(1)
	local firstFacts, firstSession = owned(1, plan.first.key, plan.now)
	local secondFacts = owned(2, plan.second.key, plan.now + 1)
	out.facts = { free = freeFacts, first = firstFacts, second = secondFacts }
	out.spacing = PlotGrid.SPACING
	out.maxPlots = PlotGrid.MAX_PLOTS
	out.rootName = rootName

	-- Lowest free plot wins: 1 and 2, then 1 again after the close, then the rest, then nil (0 here).
	local indexes = { 1, 2, 1 }
	for index = 3, PlotGrid.MAX_PLOTS do
		table.insert(indexes, index)
	end
	table.insert(indexes, 0)
	out.indexes = indexes

	out.owners = {
		{ "Plot1", plan.first.key, plan.first.name },
		{ "Plot2", plan.second.key, plan.second.name },
		{ "Plot1", 0, "" },
	}
	out.plotChildren = { "Base:Model", "Spawn:SpawnLocation" }

	-- Every plot built and taken: each is a Model with a Base Model, the starter base parts and a Spawn.
	local plots = PlotGrid.MAX_PLOTS
	out.classesWhenFull = {
		Folder = 2,
		Model = 2 * plots,
		Part = freeCounts.parts * plots,
		PointLight = freeCounts.lights * plots,
		SpawnLocation = plots,
	}
	local freeAtEnd: { string } = {}
	for index = 1, plots do
		table.insert(
			freeAtEnd,
			`{PlotGrid.plotName(index)} owner=0 name= layout= size={Balance.START_YARD} seed=0 rate=0 base={freeFacts.baseParts}`
		)
	end
	out.freeAtEnd = freeAtEnd

	out.bootModules = {
		server = bootModules(game, Kit.SERVER_MAIN),
		client = bootModules(game, Kit.CLIENT_MAIN),
	}

	-- What the owning client draws under plot.Client for the starter state (contract chunk 1, routes C1 and B):
	-- the same YardBlueprint calls YardRenderer makes.
	local data = firstSession.data
	out.client = {
		pieces = #YardBlueprint.pieces(data.yardSize, firstSession.terrain, firstSession.pieces, firstSession.result).parts,
		beam = #YardBlueprint.beam(firstSession.result).parts,
		layout = data.layout,
	}
	return out
end

-- CHUNK-2 ----------------------------------------------------------------------------------------------

-- The plot attributes a free plot carries (Yard Toy Contract 4.2), which YardService.close leaves behind.
local function chunk2(game: { [string]: Node }): { [string]: any }
	local plan = Kit.CHUNK2
	local out: { [string]: any } = { notes = {} }

	-- The three properties of contract 4.5, as Rojo writes them from the project file.
	local project = serde.decode("json", fs.readFile("default.project.json"))
	local function property(service: string, name: string): string
		local block = project.tree[service] and project.tree[service]["$properties"]
		local value = block and block[name]
		if type(value) ~= "string" then
			return fail(`default.project.json does not set {service}.{name} (contract 4.5, chunk 2)`)
		end
		return value
	end
	out.project = {
		devTouchMovementMode = property("StarterPlayer", "DevTouchMovementMode"),
		devComputerMovementMode = property("StarterPlayer", "DevComputerMovementMode"),
		screenOrientation = property("StarterGui", "ScreenOrientation"),
	}

	-- The same calls YardService.open and YardService.act make, straight through Game.
	local session = Game.open(Game.newData(plan.key, plan.now))
	local layout, rate, size = session.data.layout, session.baseRate, session.data.yardSize
	local steps: { any } = {}
	local closed = false
	for index, step in plan.steps do
		local now = plan.now + index
		local outcome: Game.Outcome
		if step.closeFirst then
			closed = true
			-- A closed slot: the plot's attributes are a free plot's.
			layout, rate, size = "", 0, Balance.START_YARD
		end
		if closed then
			outcome = { ok = false, reason = Game.Reason.badRequest }
		else
			Game.settle(session, now)
			outcome = Game.dispatch(session, step.action(), now)
			if outcome.ok then
				layout, rate, size = session.data.layout, session.baseRate, session.data.yardSize
			end
		end
		table.insert(steps, {
			label = step.label,
			ok = outcome.ok,
			reason = outcome.reason or "",
			cost = outcome.cost or 0,
			layout = layout,
			rate = rate,
			size = size,
			closed = closed,
		})
	end
	local disagree: { string } = {}
	Kit.chunk2Contract(steps, disagree, "")
	if #disagree > 0 then
		return fail(
			`Lune's run of the chunk 2 script disagrees with the contract (Kit.CHUNK2.contract):\n  {table.concat(
				disagree,
				"\n  "
			)}`
		)
	end
	out.steps = steps
	out.bootModules = {
		server = bootModules(game, Kit.SERVER_MAIN),
		client = bootModules(game, Kit.CLIENT_MAIN),
	}
	return out
end

-- CHUNK-3 ----------------------------------------------------------------------------------------------

-- The chunk 3 script (Kit.CHUNK3) through the same Game calls YardService.act and YardService.tick make:
-- act = Game.settle then Game.dispatch, attributes written on success; tick = Game.settle, attributes written
-- again only when an Atlas entry completed.
local function chunk3(game: { [string]: Node }): { [string]: any }
	local plan = Kit.CHUNK3
	local out: { [string]: any } = { notes = {} }
	local session = Game.open(Game.newData(plan.key, plan.now))
	local layout, rate, size = session.data.layout, session.baseRate, session.data.yardSize
	local function attributes()
		layout, rate, size = session.data.layout, session.baseRate, session.data.yardSize
	end
	local function tick(now: number)
		local _, completed = Game.settle(session, now)
		if #completed > 0 then
			attributes()
		end
	end
	local steps: { any } = {}
	local second = plan.now
	for _, step in plan.steps do
		local record: { [string]: any } = { label = step.label, ok = true, reason = "", cost = 0 }
		local before = session.data.glow
		if step.kind == "act" then
			if not step.follows then
				second = plan.now + step.at
			end
			Game.settle(session, second)
			local outcome = Game.dispatch(session, step.action(), second)
			if outcome.ok then
				attributes()
			end
			record.ok = outcome.ok
			record.reason = outcome.reason or ""
			record.cost = outcome.cost or 0
		elseif step.kind == "tick" then
			second = plan.now + step.at
			tick(second)
		elseif step.kind == "tickAfter" then
			second += step.seconds
			tick(second)
		elseif step.kind == "tickUntil" then
			local ticks = 0
			while ticks < plan.maxTicks do
				local price = Game.upgradePrice(session, plan.crystal.x, plan.crystal.y)
				if price == nil or session.data.glow >= price then
					break
				end
				second += 1
				ticks += 1
				tick(second)
			end
			record.ticks = ticks
		else
			return fail(`Kit.CHUNK3 has a step of unknown kind {tostring(step.kind)}`)
		end
		record.at = second - plan.now
		record.glow = session.data.glow
		record.paid = session.data.glow - before
		record.layout = layout
		record.rate = rate
		record.size = size
		table.insert(steps, record)
	end
	local disagree: { string } = {}
	Kit.chunk3Contract(steps, disagree, "")
	if #disagree > 0 then
		return fail(
			`Lune's run of the chunk 3 script disagrees with the contract (Kit.CHUNK3.contract):\n  {table.concat(
				disagree,
				"\n  "
			)}`
		)
	end
	out.steps = steps
	out.bootModules = {
		server = bootModules(game, Kit.SERVER_MAIN),
		client = bootModules(game, Kit.CLIENT_MAIN),
	}
	if not table.find(out.bootModules.client, Kit.HUD) then
		return fail(`the client boot does not require {Kit.HUD} (contract 4.6, chunk 3)`)
	end
	return out
end

-- The boot lines ------------------------------------------------------------------------------------------

-- `local NAME = 3` or `local NAME = "R0"`: the value as text, or nil.
local function bootValue(source: string, name: string): string?
	return string.match(source, `\nlocal {name} = "([%w]+)"\n`) or string.match(source, `\nlocal {name} = (%d+)\n`)
end

local function boot(game: { [string]: Node }, client: { [string]: any }): { [string]: any }
	local chunks: { string } = {}
	local stages: { string } = {}
	for _, mainName in { Kit.SERVER_MAIN, Kit.CLIENT_MAIN } do
		local main = game[mainName]
		local file = main and main.filePaths and main.filePaths[1]
		local source = if file then fs.readFile(file) else ""
		local chunk = bootValue(source, "CHUNK")
		local stage = bootValue(source, "STAGE")
		if chunk == nil or stage == nil then
			return fail(
				`{file or mainName} has no "local CHUNK = ..." or "local STAGE = ..." line, which its BOOT-OK line prints`
			)
		end
		table.insert(chunks, chunk)
		table.insert(stages, stage)
	end
	if chunks[1] ~= chunks[2] or stages[1] ~= stages[2] then
		return fail(
			`the server boot says stage {stages[1]} chunk {chunks[1]} and the client boot says stage {stages[2]} chunk {chunks[2]}`
		)
	end
	return { stage = stages[1], chunk = chunks[1], pieces = client.pieces, beam = client.beam, layout = client.layout }
end

-- ROUND-0 --------------------------------------------------------------------------------------------------

local function round0(game: { [string]: Node }): { [string]: any }
	local modules = {
		BoardPool = require("../../src/shared/Config/BoardPool"),
		Round = require("../../src/shared/Logic/Round"),
		BeamSim = require("../../src/shared/Logic/BeamSim"),
		Layout = require("../../src/shared/Logic/Layout"),
		YardGen = YardGen,
		BoardAnswers = require("../../src/server/Data/BoardAnswers"),
	}
	local plan = Kit.ROUND0
	for _, fullName in { plan.pool, plan.round, plan.beamSim, plan.layout, plan.yardGen, plan.answers } do
		local node = game[fullName]
		if node == nil or node.className ~= "ModuleScript" then
			return fail(`{fullName} is not a ModuleScript in default.project.json`)
		end
	end
	local run = Kit.round0(modules)
	local disagree: { string } = {}
	Kit.round0Contract(run, disagree, "")
	if #disagree > 0 then
		return fail(
			`Lune's run of ROUND-0 disagrees with the Round Toy Contract (Kit.round0Contract):\n  {table.concat(
				disagree,
				"\n  "
			)}`
		)
	end
	return {
		run = run,
		bootModules = {
			server = bootModules(game, Kit.SERVER_MAIN),
			client = bootModules(game, Kit.CLIENT_MAIN),
		},
		notes = {
			"the client side of the answers' visibility is the phone's ANSWERS line (contract R0, C1), not this task",
		},
	}
end

-- ROUND-1 --------------------------------------------------------------------------------------------------

-- A model of YardService's and RoundService's cores for Kit.round1, written straight on Round and Game. It is a second
-- implementation of the glue: where the place's services and this model disagree, ROUND-1 fails.
local function round1Driver(): { [string]: any }
	local BoardPool = require("../../src/shared/Config/BoardPool")
	local BoardAnswers = require("../../src/server/Data/BoardAnswers")
	local Round = require("../../src/shared/Logic/Round")
	local Layout = require("../../src/shared/Logic/Layout")
	local BeamSim = require("../../src/shared/Logic/BeamSim")
	local START = Balance.START_YARD
	local starterParts = #YardBlueprint.base(START, YardGen.starter()).parts

	-- The plots by index: their attributes and Base part count. A plot not yet used is free.
	type Plot = { attrs: { [string]: any }, baseParts: number }
	local plots: { [number]: Plot } = {}
	local open: { [number]: any } = {}
	local function freePlot(): Plot
		return {
			attrs = {
				Mode = "home",
				BoardId = 0,
				YardSeed = 0,
				YardSize = START,
				Layout = "",
				Rate = 0,
				OwnerUserId = 0,
			},
			baseParts = starterParts,
		}
	end
	local function plotOf(index: number): Plot
		local plot = plots[index]
		if plot == nil then
			plot = freePlot()
			plots[index] = plot
		end
		return plot
	end
	local function synced(slot: any): any
		return if slot.round ~= nil then slot.round.session else slot.session
	end
	local function refresh(slot: any)
		local plot = plotOf(slot.index)
		local session = synced(slot)
		local data = session.data
		local boardId = if slot.round ~= nil then slot.round.board.id else 0
		if
			plot.attrs.YardSize ~= data.yardSize
			or plot.attrs.YardSeed ~= data.yardSeed
			or plot.attrs.BoardId ~= boardId
		then
			plot.baseParts = #YardBlueprint.base(data.yardSize, session.terrain).parts
		end
		plot.attrs.YardSeed = data.yardSeed
		plot.attrs.YardSize = data.yardSize
		plot.attrs.Layout = data.layout
		plot.attrs.Rate = session.baseRate
		plot.attrs.Mode = if slot.round ~= nil then "round" else "home"
		plot.attrs.BoardId = boardId
	end
	local function finish(slot: any, now: number, by: string)
		Round.finish(slot.round, now, by :: any)
		table.insert(slot.results, Round.result(slot.round))
	end
	local function tick(slot: any, now: number): boolean
		local round = slot.round
		if round == nil or round.endedAt ~= nil or not (now >= round.endsAt) then
			return false
		end
		finish(slot, now, "time")
		return true
	end

	local d: { [string]: any } = { Layout = Layout, BeamSim = BeamSim }
	function d.open(key: number, _name: string, nowUnix: number): any
		for index = 1, 8 do
			if open[index] == nil then
				local slot = { index = index, session = Game.open(Game.newData(key, nowUnix)), results = {} }
				open[index] = slot
				plotOf(index).attrs.OwnerUserId = key
				refresh(slot)
				return slot
			end
		end
		return nil
	end
	function d.yardAct(slot: any, action: any, nowUnix: number): any
		if slot.round ~= nil then
			return { ok = false, reason = "busy" }
		end
		Game.settle(slot.session, nowUnix)
		local outcome = Game.dispatch(slot.session, action, nowUnix)
		if outcome.ok then
			refresh(slot)
		end
		return outcome
	end
	function d.yardTick(slot: any, nowUnix: number)
		if slot.round == nil then
			Game.settle(slot.session, nowUnix)
		end
	end
	-- The R1 rule: the Tight 5 board after the last one this slot finished, in id order.
	function d.pick(slot: any): any
		local boards = BoardPool.byRecipe("tight5")
		local last = nil
		for index = #slot.results, 1, -1 do
			if slot.results[index].recipe == "tight5" then
				last = slot.results[index]
				break
			end
		end
		if last ~= nil then
			for index, board in boards do
				if board.id == last.board then
					return boards[index % #boards + 1]
				end
			end
		end
		return boards[1]
	end
	function d.board(id: number): any
		return BoardPool.byId(id)
	end
	function d.begin(slot: any, board: any, now: number, nowUnix: number)
		Game.settle(slot.session, nowUnix)
		slot.round = Round.open(board, now)
		refresh(slot)
	end
	function d.act(slot: any, action: any, now: number): any
		if slot.round == nil then
			return { ok = false, reason = "not_in_round" }
		end
		local outcome = Round.act(slot.round, action, now)
		if outcome.ok then
			refresh(slot)
		end
		return outcome
	end
	d.tick = tick
	function d.done(slot: any, now: number): any
		local round = slot.round
		if round == nil then
			return { ok = false, reason = "not_in_round" }
		end
		tick(slot, now)
		if round.endedAt ~= nil then
			return { ok = false, reason = "round_over" }
		end
		finish(slot, now, "done")
		return { ok = true }
	end
	function d.home(slot: any, now: number, nowUnix: number): any
		local round = slot.round
		if round == nil then
			return nil
		end
		tick(slot, now)
		if round.endedAt == nil then
			finish(slot, now, "done")
		end
		local away = Game.collectAway(slot.session, nowUnix)
		slot.round = nil
		refresh(slot)
		return away
	end
	function d.close(slot: any, _nowUnix: number)
		open[slot.index] = nil
		slot.round = nil
		plots[slot.index] = freePlot()
	end
	function d.attrs(slot: any): any
		return table.clone(plotOf(slot.index).attrs)
	end
	function d.baseParts(slot: any): number
		return plotOf(slot.index).baseParts
	end
	function d.plotIndex(slot: any): number
		return slot.index
	end
	function d.boardSeed(slot: any): number?
		local board = synced(slot).data.board
		return if board ~= nil then board.seed else nil
	end
	function d.yardGlow(slot: any): number
		return slot.session.data.glow
	end
	function d.view(slot: any, _now: number): any
		return if slot.round ~= nil then Round.view(slot.round) else nil
	end
	function d.resultView(slot: any): any
		local round = slot.round
		if round == nil or round.endedAt == nil then
			return nil
		end
		local result = Round.result(round)
		return {
			board = result.board,
			recipe = result.recipe,
			points = result.points,
			medal = result.medal,
			bestAt = result.bestAt,
			edits = result.edits,
			endedBy = result.endedBy,
		}
	end
	function d.tightBoards(): any
		local list = {}
		for _, board in BoardPool.byRecipe("tight5") do
			table.insert(list, { id = board.id, seed = board.seed })
		end
		return list
	end
	function d.answerLayout(id: number): string
		local answer = BoardAnswers.byId[id]
		return if answer then answer.layout else ""
	end
	return d
end

local function round1(game: { [string]: Node }): { [string]: any }
	for _, fullName in { Kit.ROUND1.roundService, Kit.ROUND1.resultsPanel } do
		local node = game[fullName]
		if node == nil or node.className ~= "ModuleScript" then
			return fail(`{fullName} is not a ModuleScript in default.project.json`)
		end
	end
	local run = Kit.round1(round1Driver())
	local disagree: { string } = {}
	Kit.round1Contract(run, disagree, "")
	if #disagree > 0 then
		return fail(
			`Lune's run of ROUND-1 disagrees with the Round Toy Contract (Kit.round1Contract):\n  {table.concat(
				disagree,
				"\n  "
			)}`
		)
	end
	local server = bootModules(game, Kit.SERVER_MAIN)
	local client = bootModules(game, Kit.CLIENT_MAIN)
	if not table.find(server, Kit.ROUND1.roundService) or not table.find(client, Kit.ROUND1.resultsPanel) then
		return fail("the R1 boot must require RoundService (server) and ResultsPanel (client) (contract 3.12)")
	end
	-- Each board's Bronze line, by id, for session.sh's "seconds to Bronze" (contract 3.11).
	local bronze: { [string]: number } = {}
	for _, board in require("../../src/shared/Config/BoardPool").boards do
		bronze[tostring(board.id)] = board.bronze
	end
	return {
		run = run,
		bronze = bronze,
		bootModules = { server = server, client = client },
		notes = {
			"the Round remote, the Act route, the Heartbeat end, the state keys and the HUD in play are the phone's (C1) and dryrun_round1's, not this task's",
		},
	}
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

local gameTree = index(sourcemap("default.project.json"))
local chunk1Golden = chunk1(gameTree)
local golden = {
	smoke1 = smoke1(gameTree),
	chunk1 = chunk1Golden,
	chunk2 = chunk2(gameTree),
	chunk3 = chunk3(gameTree),
	round0 = round0(gameTree),
	round1 = round1(gameTree),
	boot = boot(gameTree, chunk1Golden.client),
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
	local chunk = golden.chunk1
	local free = chunk.facts.free
	print(`golden: {golden.smoke1.moduleCount} modules to load, probe layout {golden.smoke1.probe.starter.layout}`)
	print(
		`golden: chunk 1 server plot {free.parts} parts ({free.baseParts} base, 1 spawn), {chunk.maxPlots} plots {chunk.spacing} studs apart`
	)
	print(
		`golden: chunk 1 client draws {chunk.client.pieces} piece parts and {chunk.client.beam} beam parts for layout {chunk.client.layout}`
	)
	print(
		`golden: chunk 1 boot requires {#chunk.bootModules.server} server and {#chunk.bootModules.client} client modules`
	)
	local steps: { string } = {}
	for _, step in golden.chunk2.steps do
		table.insert(steps, if step.ok then step.layout else step.reason)
	end
	print(`golden: chunk 2 script: {table.concat(steps, " | ")}`)
	local glows: { string } = {}
	for _, step in golden.chunk3.steps do
		table.insert(
			glows,
			if step.ok then `{step.label}: Glow {string.format("%.2f", step.glow)}` else `{step.label}: {step.reason}`
		)
	end
	print(`golden: chunk 3 script: {table.concat(glows, " | ")}`)
	local round = golden.round0.run
	print(
		`golden: round0 re-traces {#round.boards} boards; the script on board {round.scriptBoard} ends with {round.result.points} points ({round.result.medal})`
	)
	local r1 = golden.round1.run
	print(
		`golden: round1 boards {r1.b1.id}, {r1.b2.id}, {r1.b3.id}; round 1 {r1.r1End.result.points} ({r1.r1End.result.medal}), round 2 {r1.r2Result.points} ({r1.r2Result.medal}); yard Glow {r1.home1.yardGlow} then {r1.home2.yardGlow}`
	)
	print(`golden: both boot lines say stage={golden.boot.stage} chunk={golden.boot.chunk}`)
	print(
		if quick
			then "golden: quick mode, the specs were not run under Lune"
			else `golden: {golden.specs.specCount} specs and {golden.specs.caseCount} cases expected in the engine`
	)
	print(`golden: specs that cannot run in Roblox: {table.concat(skipped, ", ")}`)
	print(`golden: wrote {outFile}`)
end
