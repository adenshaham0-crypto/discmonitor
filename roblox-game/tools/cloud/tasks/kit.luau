--!strict
-- Kit: the code that must be identical on both sides of an engine check.
--
-- It runs under Lune on the build machine (tools/cloud/make_golden.luau, compare.luau) and inside Roblox
-- (tools/cloud/bundle.luau pastes this file into every task script). It requires nothing and uses plain
-- Luau only, so the same text gives the expected value on one side and the actual value on the other.
--
--   Kit.probe(req)                              a handful of values computed by the real pure modules
--   Kit.diff(expected, actual, tol, path, out)  deep comparison, differences appended to `out` as text
--   Kit.vec(expected, actual, tol, path, out)   the same for a short list of numbers, with its own tolerance
--   Kit.find(game, fullName)                    an instance by its full name, or nil
--   Kit.CHUNK1                                  the fixed script of the chunk 1 check (keys, names, `now`)
--   Kit.CHUNK2                                  the fixed script of the chunk 2 check (actions, `now`), and the
--                                               values the contract itself names for it
--   Kit.chunk2Contract(steps, problems)         those contract values against a list of step results
--   Kit.CHUNK3, Kit.chunk3Contract              the same for the chunk 3 check (Glow ticking, a crystal bought
--                                               and upgraded, the long tick), and the HUD names it looks for
--   Kit.checkSmoke1 / checkChunk1 / checkChunk2 / checkChunk3 / checkSpecs   the pass rules, applied to what a
--                                               task returns
--   Kit.verdict(label, summary, problems)       prints "<label> OK ..." or "<label> FAIL ..." and the reasons
--   the full names below                        where things live in the two places Rojo builds

local Kit = {}

-- Relative tolerance for numbers that should be the same arithmetic on both sides.
Kit.TOLERANCE = 1e-6

-- The game place (default.project.json). SMOKE-1 requires every ModuleScript under the folders, then the
-- two extra modules. These are the pure modules: requiring them touches no Roblox service.
Kit.SHARED = "ReplicatedStorage.Shared"
Kit.SWEEP_FOLDERS = {
	"ReplicatedStorage.Shared.Util",
	"ReplicatedStorage.Shared.Config",
	"ReplicatedStorage.Shared.Logic",
	"ServerScriptService.Server.Logic",
}
Kit.SWEEP_MODULES = {
	"ReplicatedStorage.Shared.World.YardBlueprint",
	"ReplicatedStorage.Shared.World.WorldGen",
	"ReplicatedStorage.Shared.World.PlotGrid",
}
Kit.SERVER_MAIN = "ServerScriptService.Server.Main"
Kit.CLIENT_MAIN = "StarterPlayer.StarterPlayerScripts.Client.Main"
Kit.TOY_WORLD = "ServerScriptService.Server.Services.ToyWorld"
Kit.YARD_SERVICE = "ServerScriptService.Server.Services.YardService"
Kit.GAME = "ReplicatedStorage.Shared.Logic.Game"
Kit.HUD = "StarterPlayer.StarterPlayerScripts.Client.UI.Hud"

-- The chunk 1 check (Yard Toy Contract, chunk 1, Route A) drives YardService's core with these fixed values.
-- tools/cloud/tasks/chunk1.luau runs them in Roblox and make_golden.luau runs the same sessions under Lune.
-- `first` and `second` are opened, `first` is closed, `third` is opened and must get the freed plot, then
-- players `fill + 1`, `fill + 2`, ... are opened until open returns nil.
Kit.CHUNK1 = {
	now = 1800000000,
	first = { key = 101, name = "Ada" },
	second = { key = 202, name = "Bo" },
	third = { key = 303, name = "Cy" },
	fill = 1000,
	-- open is tried at most this many times while filling, so a broken "full" rule cannot loop forever.
	maxFillTries = 12,
}

-- The chunk 2 check (Yard Toy Contract, chunk 2, Route A) opens one slot and sends these actions through
-- YardService.act, one second apart (`now + step number`). tools/cloud/tasks/chunk2.luau runs them in Roblox, and
-- make_golden.luau runs the same actions straight through Game.settle and Game.dispatch under Lune.
-- Each `action` is a function so that every run gets a fresh table, and so that nil and NaN can be written down.
-- A step with `closeFirst` closes the slot before it acts.
local NAN = 0 / 0
Kit.CHUNK2 = {
	now = 1800000000,
	key = 101,
	name = "Ada",
	steps = {
		{
			label = "place m at 3,3 o=1",
			action = function(): any
				return { type = "place", code = "m", x = 3, y = 3, o = 1 }
			end,
		},
		{
			label = "flip 3,3",
			action = function(): any
				return { type = "flip", x = 3, y = 3 }
			end,
		},
		{
			label = "flip 3,3 back",
			action = function(): any
				return { type = "flip", x = 3, y = 3 }
			end,
		},
		{
			label = "place m at 1,1 o=0",
			action = function(): any
				return { type = "place", code = "m", x = 1, y = 1, o = 0 }
			end,
		},
		{
			label = "place m at 5,5 o=0",
			action = function(): any
				return { type = "place", code = "m", x = 5, y = 5, o = 0 }
			end,
		},
		{
			label = "a fourth m at 2,2",
			action = function(): any
				return { type = "place", code = "m", x = 2, y = 2, o = 0 }
			end,
		},
		{
			label = "junk: nil",
			action = function(): any
				return nil
			end,
		},
		{
			label = "junk: a number",
			action = function(): any
				return 42
			end,
		},
		{
			label = "junk: {}",
			action = function(): any
				return {}
			end,
		},
		{
			label = "junk: a bad code",
			action = function(): any
				return { type = "place", code = "zz", x = 2, y = 2, o = 0 }
			end,
		},
		{
			label = "junk: a NaN coordinate",
			action = function(): any
				return { type = "flip", x = NAN, y = 3 }
			end,
		},
		{
			label = "act on a closed slot",
			closeFirst = true,
			action = function(): any
				return { type = "flip", x = 3, y = 3 }
			end,
		},
	},
	-- What the contract itself says (chunk 2, Route A), checked on the engine's steps and on Lune's, so that a
	-- change in the rules cannot pass by moving both sides at once. Step numbers refer to `steps` above.
	contract = {
		layouts = { [1] = "m1@3,3;c1@3,5", [2] = "m0@3,3;c1@3,5", [3] = "m1@3,3;c1@3,5" },
		rates = { [1] = 1.15, [2] = 0, [3] = 1.15 },
		reasons = {
			[6] = "none_in_bag",
			[7] = "bad_request",
			[8] = "bad_request",
			[9] = "bad_request",
			[10] = "bad_request",
			[11] = "bad_request",
			[12] = "bad_request",
		},
		-- Steps 1 to 5 must be accepted; every later step refused.
		accepted = 5,
	},
}

-- The contract's own values for chunk 2 against a list of step results ({ ok, reason, layout, rate } each).
-- make_golden.luau applies it to Lune's steps (and stops if Lune disagrees); checkChunk2 to the engine's.
function Kit.chunk2Contract(steps: any, problems: { string }, prefix: string)
	local plan = Kit.CHUNK2
	if type(steps) ~= "table" or #steps ~= #plan.steps then
		table.insert(
			problems,
			`{prefix}{#plan.steps} steps expected, got {if type(steps) == "table" then #steps else 0}`
		)
		return
	end
	local contract = plan.contract
	for index, step in steps do
		local label = `{prefix}step {index} ({plan.steps[index].label}): `
		local wantOk = index <= contract.accepted
		if step.ok ~= wantOk then
			table.insert(problems, `{label}ok={tostring(step.ok)}, the contract expects ok={tostring(wantOk)}`)
		end
		local layout = contract.layouts[index]
		if layout ~= nil and step.layout ~= layout then
			table.insert(problems, `{label}Layout {tostring(step.layout)}, the contract expects {layout}`)
		end
		local rate = contract.rates[index]
		if rate ~= nil and not (type(step.rate) == "number" and math.abs(step.rate - rate) <= Kit.TOLERANCE) then
			table.insert(problems, `{label}Rate {tostring(step.rate)}, the contract expects {rate}`)
		end
		local reason = contract.reasons[index]
		if reason ~= nil and step.reason ~= reason then
			table.insert(problems, `{label}reason {tostring(step.reason)}, the contract expects {reason}`)
		end
	end
end

-- The chunk 3 check (Yard Toy Contract, chunk 3, Route A) opens one slot and runs this script through
-- YardService.act and YardService.tick with fixed `now` values (seconds after `now`). tools/cloud/tasks/chunk3.luau
-- runs it in Roblox, and make_golden.luau runs the same script straight through Game.settle and Game.dispatch
-- under Lune. Step kinds:
--   act         YardService.act(slot, action(), now + at)
--   tick        YardService.tick(slot, now + at)
--   tickUntil   from the second after the previous step, YardService.tick one second at a time until the Glow in
--               the session pays Game.upgradePrice for (x, y), at most `maxTicks` times. The next step runs at
--               the second the last tick reached (its `at` is ignored and `follows` is set)
--   tickAfter   YardService.tick(slot, previous second + `seconds`)
-- After each step the task reads the session's Glow and the plot's Layout, Rate and YardSize attributes.
-- Glow is not an attribute (contract 4.2), so it is read from the slot's session, which is the table
-- YardService.act and tick change. Ticks report `paid`: the Glow they added.
Kit.CHUNK3 = {
	now = 1800000000,
	key = 101,
	name = "Ada",
	-- The crystal that is bought and upgraded.
	crystal = { x = 3, y = 4 },
	-- A bound on tickUntil, so a broken price or income cannot loop for ever.
	maxTicks = 600,
	steps = {
		{
			label = "light the crystal: place m at 3,3 o=1",
			kind = "act",
			at = 1,
			action = function(): any
				return { type = "place", code = "m", x = 3, y = 3, o = 1 }
			end,
		},
		{ label = "tick 11 s", kind = "tick", at = 12 },
		{
			label = "buy and place a crystal at 3,4",
			kind = "act",
			at = 12,
			action = function(): any
				return { type = "place", kind = "crystal", x = 3, y = 4 }
			end,
		},
		{
			label = "upgrade 3,4 too early",
			kind = "act",
			at = 13,
			action = function(): any
				return { type = "upgrade", x = 3, y = 4 }
			end,
		},
		{ label = "tick until the upgrade is affordable", kind = "tickUntil" },
		{
			label = "upgrade 3,4",
			kind = "act",
			follows = true,
			action = function(): any
				return { type = "upgrade", x = 3, y = 4 }
			end,
		},
		{ label = "one tick of 1000 s", kind = "tickAfter", seconds = 1000 },
	},
	-- What the contract itself says (chunk 3, Route A), checked on the engine's steps and on Lune's, so that a
	-- change in the rules cannot pass by moving both sides at once. Step numbers refer to `steps` above.
	contract = {
		-- The crystal lights: the starter crystal c1@3,5 is hit by the mirror (the chunk 2 numbers).
		layouts = { [1] = "m1@3,3;c1@3,5" },
		rates = { [1] = 1.15 },
		-- Glow 12.65 after 11 s.
		glows = { [2] = 12.65 },
		-- The crystal costs 12.
		costs = { [3] = 12 },
		reasons = { [4] = "cant_afford" },
		accepted = { [1] = true, [3] = true, [4] = false, [6] = true },
		-- After the upgrade the Layout shows the crystal at tier 2.
		layoutHas = { [6] = "c2@3,4" },
		-- The long tick pays Game.MAX_ONLINE_GAP seconds of income only: 300 s at the rate of that moment.
		longTick = 7,
		longTickSeconds = 300,
	},
	-- The HUD of chunk 3 (contract 4.5, U2 and U5): Hud.init(folder) must build a ScreenGui named Hud with these
	-- names under it, and every TextButton must carry a UISizeConstraint of at least `touchMin` both ways.
	hud = {
		screen = "Hud",
		safe = "Safe",
		names = { "Glow", "Rate", "RatePop", "Tray", "Tray_mirror", "Tray_crystal", "Bar", "Upgrade", "PickUp" },
		touchMin = 44,
		screenInsets = "CoreUISafeInsets",
	},
}

-- The contract's own values for chunk 3 against a list of step results ({ ok, reason, cost, glow, rate, layout,
-- paid } each). make_golden.luau applies it to Lune's steps (and stops if Lune disagrees); checkChunk3 to the
-- engine's.
function Kit.chunk3Contract(steps: any, problems: { string }, prefix: string)
	local plan = Kit.CHUNK3
	if type(steps) ~= "table" or #steps ~= #plan.steps then
		table.insert(
			problems,
			`{prefix}{#plan.steps} steps expected, got {if type(steps) == "table" then #steps else 0}`
		)
		return
	end
	local contract = plan.contract
	local function near(value: any, want: number): boolean
		return type(value) == "number" and math.abs(value - want) <= Kit.TOLERANCE * math.max(1, math.abs(want))
	end
	for index, step in steps do
		local label = `{prefix}step {index} ({plan.steps[index].label}): `
		local wantOk = contract.accepted[index]
		if wantOk ~= nil and step.ok ~= wantOk then
			table.insert(problems, `{label}ok={tostring(step.ok)}, the contract expects ok={tostring(wantOk)}`)
		end
		local layout = contract.layouts[index]
		if layout ~= nil and step.layout ~= layout then
			table.insert(problems, `{label}Layout {tostring(step.layout)}, the contract expects {layout}`)
		end
		local has = contract.layoutHas[index]
		if has ~= nil and not (type(step.layout) == "string" and string.find(step.layout, has, 1, true)) then
			table.insert(problems, `{label}Layout {tostring(step.layout)}, the contract expects it to show {has}`)
		end
		local rate = contract.rates[index]
		if rate ~= nil and not near(step.rate, rate) then
			table.insert(problems, `{label}Rate {tostring(step.rate)}, the contract expects {rate}`)
		end
		local glow = contract.glows[index]
		if glow ~= nil and not near(step.glow, glow) then
			table.insert(problems, `{label}Glow {tostring(step.glow)}, the contract expects {glow}`)
		end
		local cost = contract.costs[index]
		if cost ~= nil and not near(step.cost, cost) then
			table.insert(problems, `{label}cost {tostring(step.cost)}, the contract expects {cost}`)
		end
		local reason = contract.reasons[index]
		if reason ~= nil and step.reason ~= reason then
			table.insert(problems, `{label}reason {tostring(step.reason)}, the contract expects {reason}`)
		end
	end
	local long = steps[contract.longTick]
	local seconds = contract.longTickSeconds
	if type(long) ~= "table" or type(long.rate) ~= "number" or not near(long.paid, long.rate * seconds) then
		table.insert(
			problems,
			`{prefix}step {contract.longTick}: the long tick paid {tostring(type(long) == "table" and long.paid)} at Rate {tostring(
				type(long) == "table" and long.rate
			)}, the contract expects {seconds} s of income only`
		)
	end
	local untilStep = steps[5]
	if type(untilStep) ~= "table" or type(untilStep.ticks) ~= "number" or untilStep.ticks >= plan.maxTicks then
		table.insert(problems, `{prefix}step 5: the upgrade never became affordable within {plan.maxTicks} ticks`)
	end
end

-- The spec place (specs.project.json).
-- ROUND-0 (Round Toy Contract, R0, Route A) ------------------------------------------------------------------
-- The pure round and the first pool, in Roblox: every stored par layout re-traced, a scripted round on the lowest-id
-- Tight 5 board, and the structural checks that the answers stay on the server. Kit.round0 runs the same script on
-- both sides: make_golden.luau calls it with Lune's modules, tasks/round0.luau with the place's.
Kit.ROUND0 = {
	pool = "ReplicatedStorage.Shared.Config.BoardPool",
	round = "ReplicatedStorage.Shared.Logic.Round",
	beamSim = "ReplicatedStorage.Shared.Logic.BeamSim",
	layout = "ReplicatedStorage.Shared.Logic.Layout",
	yardGen = "ReplicatedStorage.Shared.Logic.YardGen",
	answers = "ServerScriptService.Server.Data.BoardAnswers",
	config = "ReplicatedStorage.Shared.Config",
	-- Where an instance named BoardAnswers must not exist (contract R0, Route A step 4).
	hiddenFrom = {
		"ReplicatedStorage",
		"ReplicatedFirst",
		"StarterPlayer",
		"StarterGui",
		"StarterPack",
		"Workspace",
		"Lighting",
	},
	answersName = "BoardAnswers",
	layoutPattern = "[mcpl]%d?@%d+,%d+",
	boardCounts = { tight5 = 60, classic5 = 60 } :: { [string]: number },
	recipe = "tight5", -- the scripted round's board: the lowest-id board of this recipe
	openAt = 100, -- Round.open(board, 100): startsAt 103, endsAt 223
	parAt = 0.5, -- the re-trace places each answer at startsAt + 0.5
	parTolerance = 1e-9, -- relative, for the re-traced par
}

-- Every placed piece of a layout as a bag place action, in key order.
local function placements(Layout: any, BeamSim: any, layout: string): { { [string]: any } }
	local pieces = Layout.decode(layout) or {}
	local keys: { number } = {}
	for key in pieces do
		table.insert(keys, key)
	end
	table.sort(keys)
	local list: { { [string]: any } } = {}
	for _, key in keys do
		local piece = pieces[key]
		local x, y = BeamSim.xy(key)
		local action: { [string]: any } =
			{ type = "place", code = Layout.bagCode(piece), x = x, y = y, o = piece.o, kind = piece.kind }
		table.insert(list, action)
	end
	return list
end

-- The terrain as one string: rock keys, geodes (key:species) and the entry, so both sides can compare it.
local function terrainText(terrain: any): string
	local rocks: { number } = {}
	for key in terrain.rocks do
		table.insert(rocks, key)
	end
	table.sort(rocks)
	local geodes: { string } = {}
	for _, geode in terrain.geodes do
		table.insert(geodes, `{geode.key}:{geode.species}`)
	end
	table.sort(geodes)
	local rockText: { string } = {}
	for _, key in rocks do
		table.insert(rockText, tostring(key))
	end
	return `rocks={table.concat(rockText, ",")};geodes={table.concat(geodes, ",")};entry={terrain.entry.side}{terrain.entry.index}`
end

-- Runs steps 2 and 3 of ROUND-0 with the modules given ({ BoardPool, Round, BeamSim, Layout, YardGen, BoardAnswers })
-- and returns plain values only: the re-trace of every board, the scripted round's steps, and its result.
function Kit.round0(m: { [string]: any }): { [string]: any }
	local plan = Kit.ROUND0
	local BoardPool, Round, BeamSim, Layout, YardGen = m.BoardPool, m.Round, m.BeamSim, m.Layout, m.YardGen
	local answers = m.BoardAnswers.byId
	local out: { [string]: any } = { boards = {}, counts = {}, steps = {}, missing = {} }

	for _, board in BoardPool.boards do
		out.counts[board.recipe] = (out.counts[board.recipe] or 0) + 1
		local answer = answers[board.id]
		if answer == nil then
			table.insert(out.missing, board.id)
			continue
		end
		local terrain = Round.terrain(board)
		local pieces = Layout.decode(answer.layout)
		local rate = if pieces then BeamSim.trace(Layout.toGrid(5, terrain, pieces)).rate else -1
		local round = Round.open(board, 0)
		local refused = 0
		for _, action in placements(Layout, BeamSim, answer.layout) do
			if not Round.act(round, action, round.startsAt + plan.parAt).ok then
				refused += 1
			end
		end
		table.insert(out.boards, {
			id = board.id,
			recipe = board.recipe,
			rate = rate,
			answerPar = answer.par,
			boardPar = board.par,
			points = Round.points(round),
			refused = refused,
			terrain = terrainText(terrain),
		})
	end

	-- The scripted round on the lowest-id board of the recipe.
	local board = BoardPool.byRecipe(plan.recipe)[1]
	if board == nil or answers[board.id] == nil then
		out.scriptError = `no {plan.recipe} board with an answer`
		return out
	end
	out.scriptBoard = board.id
	local round = Round.open(board, plan.openAt)
	local session = round.session
	local placed = placements(Layout, BeamSim, answers[board.id].layout)
	local firstMirror, firstCrystal, lastMirror = nil, nil, nil
	for _, action in placed do
		if action.kind == "mirror" then
			firstMirror = firstMirror or action
			lastMirror = action
		elseif action.kind == "crystal" then
			firstCrystal = firstCrystal or action
		end
	end
	local function emptyTile(): (number, number)
		for y = 1, 5 do
			for x = 1, 5 do
				if session.pieces[BeamSim.key(x, y)] == nil and YardGen.isFree(session.terrain, 5, x, y) then
					return x, y
				end
			end
		end
		return 0, 0
	end
	local function step(label: string, at: number, action: any)
		local outcome = Round.act(round, action, at)
		table.insert(out.steps, {
			label = label,
			at = at,
			ok = outcome.ok == true,
			reason = outcome.reason or "",
			yardRate = session.yardRate,
			bestRate = round.bestRate,
			points = Round.points(round),
			layout = session.data.layout,
		})
	end
	local function strip(action: any): { [string]: any }
		return { type = action.type, code = action.code, x = action.x, y = action.y, o = action.o }
	end
	local open = plan.openAt
	local starts = round.startsAt
	step("place P1 in the countdown", open + 1, strip(placed[1]))
	for j, action in placed do
		step(`place P{j}`, starts + j, strip(action))
	end
	if firstMirror ~= nil then
		step("flip the first mirror", 120, { type = "flip", x = firstMirror.x, y = firstMirror.y })
		step("flip it back", 121, { type = "flip", x = firstMirror.x, y = firstMirror.y })
	end
	if firstCrystal ~= nil then
		step("pick up the first crystal", 122, { type = "pickup", x = firstCrystal.x, y = firstCrystal.y })
		step("place it back", 123, strip(firstCrystal))
	end
	if lastMirror ~= nil then
		local tx, ty = emptyTile()
		out.moveTo = { tx, ty }
		step("move the last mirror", 124, { type = "move", x = lastMirror.x, y = lastMirror.y, toX = tx, toY = ty })
		step("move it back", 125, { type = "move", x = tx, y = ty, toX = lastMirror.x, toY = lastMirror.y })
	end
	local ex, ey = emptyTile()
	local crystal = firstCrystal or placed[1]
	step("buy a crystal", 126, { type = "buy", kind = "crystal" })
	step("buy and place a mirror", 127, { type = "place", kind = "mirror", x = ex, y = ey })
	step("upgrade the first crystal", 128, { type = "upgrade", x = crystal.x, y = crystal.y })
	step("expand", 129, { type = "expand" })
	step("clear", 130, { type = "clear" })
	step("a string", 131, "flip")
	step("place off the board", 132, { type = "place", code = "c1", x = 0, y = 0 })
	Round.finish(round, 140, "done")
	step("place after Done", 141, { type = "place", code = "m", x = ex, y = ey })
	out.result = Round.result(round)
	out.hasMirror = firstMirror ~= nil
	out.placed = #placed
	return out
end

-- The values the contract names for ROUND-0, against a Kit.round0 result. make_golden.luau applies it to Lune's run
-- (and stops if Lune disagrees); checkRound0 to the engine's.
function Kit.round0Contract(run: any, problems: { string }, prefix: string)
	local plan = Kit.ROUND0
	local function problem(text: string)
		table.insert(problems, prefix .. text)
	end
	if type(run) ~= "table" then
		problem("no ROUND-0 run")
		return
	end
	for recipe, want in plan.boardCounts do
		local got = (run.counts or {})[recipe]
		if got ~= want then
			problem(`{tostring(got)} {recipe} boards, expected {want}`)
		end
	end
	for _, id in run.missing or {} do
		problem(`board {id} has no answer`)
	end
	local function near(a: any, b: any): boolean
		return type(a) == "number"
			and type(b) == "number"
			and math.abs(a - b) <= plan.parTolerance * math.max(1, math.abs(b))
	end
	for _, board in run.boards or {} do
		if not near(board.rate, board.answerPar) or not near(board.rate, board.boardPar) then
			problem(
				`board {board.id}: the par layout traces to {tostring(board.rate)}, par is {tostring(board.boardPar)}`
			)
		end
		if board.points ~= 1000 or board.refused ~= 0 then
			problem(
				`board {board.id}: placing the par layout gives {tostring(board.points)} points ({tostring(
					board.refused
				)} refused)`
			)
		end
	end
	if run.scriptError ~= nil then
		problem(tostring(run.scriptError))
		return
	end
	local steps = run.steps or {}
	local byLabel: { [string]: any } = {}
	for _, s in steps do
		byLabel[s.label] = s
	end
	local function expectReason(label: string, reason: string)
		local s = byLabel[label]
		if s == nil or s.ok ~= false or s.reason ~= reason then
			problem(`{label}: expected {reason}, got {if s then (if s.ok then "ok" else s.reason) else "no step"}`)
		end
	end
	expectReason("place P1 in the countdown", "round_not_started")
	local placedCount = tonumber(run.placed) or 0
	for j = 1, placedCount do
		local s = byLabel[`place P{j}`]
		if s == nil or s.ok ~= true then
			problem(`place P{j}: expected ok, got {if s then s.reason else "no step"}`)
		end
	end
	local last = byLabel[`place P{placedCount}`]
	if last == nil or last.points ~= 1000 then
		problem(
			`after the last answer piece the points are {if last then tostring(last.points) else "missing"}, expected 1000`
		)
	end
	if run.hasMirror ~= true then
		problem("the scripted board's answer has no mirror, so the flip and move steps did not run")
	end
	for _, label in { "flip the first mirror", "flip it back" } do
		local s = byLabel[label]
		if s == nil or s.ok ~= true or last == nil or s.bestRate ~= last.bestRate or s.points ~= 1000 then
			problem(`{label}: expected ok with the best and 1000 points unchanged`)
		end
	end
	for _, label in { "pick up the first crystal", "place it back", "move the last mirror", "move it back" } do
		local s = byLabel[label]
		if s == nil or s.ok ~= true then
			problem(`{label}: expected ok, got {if s then s.reason else "no step"}`)
		end
	end
	for _, label in { "buy a crystal", "buy and place a mirror", "upgrade the first crystal", "expand", "clear" } do
		expectReason(label, "round_locked")
	end
	expectReason("a string", "bad_request")
	expectReason("place off the board", "bad_request")
	expectReason("place after Done", "round_over")
	local result = run.result
	if type(result) ~= "table" then
		problem("no Round.result")
	elseif result.endedBy ~= "done" or result.points ~= 1000 or result.medal ~= "sun" then
		problem(
			`result: endedBy={tostring(result.endedBy)} points={tostring(result.points)} medal={tostring(result.medal)}, expected done, 1000, sun`
		)
	end
end

-- Walks every table a config module returns (cycles skipped) and lists the strings that look like a layout or equal
-- one of the answers. Used by ROUND-0 step 4.
function Kit.layoutStrings(
	value: any,
	answerLayouts: { [string]: boolean },
	path: string,
	out: { string },
	seen: { [any]: boolean }?
)
	local visited = seen or {}
	if type(value) == "string" then
		if string.find(value, Kit.ROUND0.layoutPattern) or answerLayouts[value] then
			table.insert(out, `{path} = {value}`)
		end
	elseif type(value) == "table" then
		if visited[value] then
			return
		end
		visited[value] = true
		for key, item in value do
			Kit.layoutStrings(key, answerLayouts, `{path}[key]`, out, visited)
			Kit.layoutStrings(item, answerLayouts, `{path}.{tostring(key)}`, out, visited)
		end
	end
end

Kit.SPECS_FOLDER = "ReplicatedStorage.Repo.tests.specs"
Kit.TEST_KIT = "ReplicatedStorage.Repo.tests.lib.TestKit"

-- "ReplicatedStorage.Shared.Util" -> that instance, or nil. The first name is a service. Names that
-- contain a dot (the spec modules) cannot be looked up this way: find their folder and walk its children.
function Kit.find(game: any, fullName: string): any
	local current: any = nil
	for _, name in string.split(fullName, ".") do
		if current == nil then
			local ok, service = pcall(function()
				return game:GetService(name)
			end)
			if not ok or service == nil then
				return nil
			end
			current = service
		else
			current = current:FindFirstChild(name)
			if current == nil then
				return nil
			end
		end
	end
	return current
end

local function show(value: any): string
	if type(value) == "string" then
		return string.format("%q", value)
	elseif type(value) == "table" then
		local parts: { string } = {}
		for key, item in value do
			table.insert(parts, `{tostring(key)}={show(item)}`)
			if #parts >= 8 then
				table.insert(parts, "...")
				break
			end
		end
		table.sort(parts)
		return "{" .. table.concat(parts, ", ") .. "}"
	end
	return tostring(value)
end

-- Numbers match within `tolerance`, scaled up for large values. Everything else must be equal.
-- A key that is missing on either side is a difference.
function Kit.diff(expected: any, actual: any, tolerance: number, path: string, out: { string })
	if type(expected) ~= type(actual) then
		table.insert(out, `{path}: expected {show(expected)}, got {show(actual)}`)
	elseif type(expected) == "number" then
		local bothNaN = expected ~= expected and actual ~= actual
		local scale = math.max(1, math.abs(expected))
		if not bothNaN and not (math.abs(expected - actual) <= tolerance * scale) then
			table.insert(out, `{path}: expected {expected}, got {actual}`)
		end
	elseif type(expected) == "table" then
		local keys: { any } = {}
		for key in expected do
			table.insert(keys, key)
		end
		for key in actual do
			if expected[key] == nil then
				table.insert(keys, key)
			end
		end
		table.sort(keys, function(a, b)
			return tostring(a) < tostring(b)
		end)
		for _, key in keys do
			Kit.diff(expected[key], actual[key], tolerance, `{path}.{tostring(key)}`, out)
		end
	elseif expected ~= actual then
		table.insert(out, `{path}: expected {show(expected)}, got {show(actual)}`)
	end
end

-- A position or a colour: a list of numbers compared with an absolute tolerance.
function Kit.vec(expected: any, actual: any, tolerance: number, path: string, out: { string })
	if type(expected) ~= "table" or type(actual) ~= "table" or #expected ~= #actual then
		table.insert(out, `{path}: expected {show(expected)}, got {show(actual)}`)
		return
	end
	for index, value in expected do
		local other = actual[index]
		if type(other) ~= "number" or not (math.abs(value - other) <= tolerance) then
			table.insert(out, `{path}[{index}]: expected {value}, got {show(other)} (tolerance {tolerance})`)
		end
	end
end

-- Values that prove the pure rules compute the same thing in Roblox as under Lune.
-- `req("Util/Rng")` must return the module at src/shared/Util/Rng (ReplicatedStorage.Shared.Util.Rng).
-- Nothing here reads a clock or a random source, and every value is a plain string, number or boolean.
function Kit.probe(req: (path: string) -> any): { [string]: any }
	local Rng = req("Util/Rng")
	local Format = req("Util/Format")
	local BeamSim = req("Logic/BeamSim")
	local Costs = req("Logic/Costs")
	local Game = req("Logic/Game")
	local YardGen = req("Logic/YardGen")

	local out: { [string]: any } = {}

	-- The generator: integer draws, raw draws, and the string hash.
	local rng = Rng.new(12345)
	local ints: { number } = {}
	for _ = 1, 5 do
		local draw: number = rng:nextInt(1, 1000000)
		table.insert(ints, draw)
	end
	local floats: { number } = {}
	for _ = 1, 3 do
		local draw: number = rng:nextNumber()
		table.insert(floats, draw)
	end
	out.rng =
		{ ints = ints, floats = floats, hash = Rng.hashString("Glowyard"), fork = rng:fork("yard"):nextInt(1, 1000) }

	-- Number formatting, which leans on string.format and float rounding.
	out.format = {
		abbreviate = Format.abbreviate(1234),
		abbreviateBig = Format.abbreviate(98765432109),
		commas = Format.commas(1234567),
		duration = Format.duration(3725),
		clock = Format.clock(65),
		percent = Format.percent(0.256),
		multiplier = Format.multiplier(1.5),
	}

	-- One BeamSim trace called directly: the starter terrain with the starter crystal moved onto the beam.
	local terrain = YardGen.starter()
	local direct = BeamSim.trace({
		n = 5,
		entry = terrain.entry,
		cells = { [BeamSim.key(3, terrain.entry.index)] = { kind = "crystal", tier = 1 } },
	})
	out.beam = {
		entrySide = terrain.entry.side,
		entryIndex = terrain.entry.index,
		rate = direct.rate,
		tilesLit = direct.tilesLit,
		reach = direct.reach,
		crossLit = direct.crossLit,
		crystalPower = direct.crystalPower,
		segments = #direct.segments,
		truncated = direct.truncated,
	}

	-- The starter state a new player gets, opened through the reducer.
	local session = Game.open(Game.newData(0, 0))
	out.starter = {
		layout = session.data.layout,
		yardSize = session.data.yardSize,
		yardSeed = session.data.yardSeed,
		yardRate = session.yardRate,
		baseRate = session.baseRate,
		mirrorsInBag = session.data.bag.m,
		tilesLit = session.result.tilesLit,
		reach = session.result.reach,
		segments = #session.result.segments,
		check = Game.check(session) or "",
	}

	-- Prices before anything is bought.
	out.costs = {
		crystal = Game.price(session, "crystal"),
		mirror = Game.price(session, "mirror"),
		expand = Costs.expand(session.data.yardSize),
		upgrade = Costs.upgrade(1),
	}

	-- The first move of the game: one mirror from the bag lights the crystal.
	local first = Game.dispatch(session, { type = "place", code = "m", x = 3, y = 3, o = 1 }, 0)
	out.firstMirror = {
		ok = first.ok,
		layout = session.data.layout,
		yardRate = session.yardRate,
		tilesLit = session.result.tilesLit,
	}

	-- The crossing lesson: three mirrors bend the beam back over the crystal, so it is lit on both axes.
	local steps = {
		{ type = "pickup", x = 3, y = 3 },
		{ type = "move", x = 3, y = 5, toX = 2, toY = 3 },
		{ type = "place", code = "m", x = 4, y = 3, o = 1 },
		{ type = "place", code = "m", x = 4, y = 5, o = 0 },
		{ type = "place", code = "m", x = 2, y = 5, o = 1 },
	}
	local allOk = true
	for _, action in steps do
		allOk = Game.dispatch(session, action, 0).ok and allOk
	end
	out.crossing = {
		ok = allOk,
		layout = session.data.layout,
		yardRate = session.yardRate,
		crossLit = session.result.crossLit,
		reach = session.result.reach,
		check = Game.check(session) or "",
	}

	-- A refused action must leave no trace and say why.
	local refused = Game.dispatch(session, { type = "place", code = "m", x = 1, y = 1, o = 0 }, 0)
	out.refused = { ok = refused.ok, reason = refused.reason or "", layout = session.data.layout }

	return out
end

-- The verdicts ---------------------------------------------------------------------------------------------
-- Each check takes the expected values (one section of golden.json) and the table a task returns, and
-- appends every problem it finds to `problems`. The task calls it inside Roblox to print its own OK or
-- FAIL line. tools/cloud/compare.luau calls it again on the build machine with the returned JSON, so the
-- verdict never rests on the engine's word alone.

local function addAll(problems: { string }, prefix: string, items: { string })
	for _, item in items do
		table.insert(problems, prefix .. item)
	end
end

function Kit.checkSmoke1(expected: any, result: any, problems: { string })
	addAll(problems, "not in the place: ", result.missing or {})
	addAll(problems, "require failed: ", result.failed or {})

	-- The expected list comes from the same Rojo project, so a difference here means the published file
	-- is not the tree that was built on the build machine.
	local listDifferences: { string } = {}
	Kit.diff(expected.modules, result.loadedNames or {}, 0, "loaded", listDifferences)
	if #(result.failed or {}) == 0 then
		addAll(problems, "module list: ", listDifferences)
	end

	if result.probeError ~= nil then
		table.insert(problems, "the probe threw: " .. tostring(result.probeError))
	else
		local differences: { string } = {}
		Kit.diff(expected.probe, result.golden, Kit.TOLERANCE, "golden", differences)
		addAll(problems, "differs from Lune: ", differences)
	end

	if result.serverMainClass ~= expected.serverMainClass then
		table.insert(
			problems,
			`{Kit.SERVER_MAIN} is "{tostring(result.serverMainClass)}", expected "{expected.serverMainClass}"`
		)
	end
	if result.clientMainClass ~= expected.clientMainClass then
		table.insert(
			problems,
			`{Kit.CLIENT_MAIN} is "{tostring(result.clientMainClass)}", expected "{expected.clientMainClass}"`
		)
	end
	if result.streaming ~= false then
		table.insert(problems, "Workspace.StreamingEnabled is not false, the project file sets it to false")
	end
	if result.isServer ~= true then
		table.insert(problems, "RunService:IsServer() is not true")
	end
end

-- Absolute tolerances from the Yard Toy Contract, section 3.2. Every other fact is exact.
local FACT_TOLERANCE = { boundsMin = 0.05, boundsMax = 0.05, pivot = 0.001, spawn = 0.001, sunseed = 0.001 }
local LIGHTING_TOLERANCE = 0.01

-- One plot's ToyWorld.describe facts against what Lune computed: positions and bounds within FACT_TOLERANCE,
-- everything else exact, and a key missing on either side is a difference.
local function compareFacts(expected: any, actual: any, path: string, problems: { string })
	if type(actual) ~= "table" then
		table.insert(problems, `{path}: no facts were returned`)
		return
	end
	local differences: { string } = {}
	local expectedPlain: { [string]: any } = {}
	local actualPlain: { [string]: any } = {}
	for key, value in expected do
		if FACT_TOLERANCE[key] == nil then
			expectedPlain[key] = value
		else
			Kit.vec(value, actual[key], FACT_TOLERANCE[key], `{path}.{key}`, differences)
		end
	end
	for key, value in actual do
		if FACT_TOLERANCE[key] == nil then
			actualPlain[key] = value
		end
	end
	Kit.diff(expectedPlain, actualPlain, Kit.TOLERANCE, path, differences)
	addAll(problems, "differs from Lune: ", differences)
end

-- The Lighting block of default.project.json, as the published place carries it.
local function compareLighting(expected: any, result: any, problems: { string }, notCompared: { string })
	if expected.lighting == nil then
		table.insert(notCompared, "lighting: default.project.json has no Lighting block")
	elseif type(result.lighting) ~= "table" then
		table.insert(problems, "no lighting values were returned")
	else
		local differences: { string } = {}
		local want, got = expected.lighting, result.lighting
		Kit.vec({ want.clockTime }, { got.clockTime }, LIGHTING_TOLERANCE, "lighting.clockTime", differences)
		Kit.vec(want.ambient, got.ambient, LIGHTING_TOLERANCE, "lighting.ambient", differences)
		Kit.diff(want.globalShadows, got.globalShadows, 0, "lighting.globalShadows", differences)
		addAll(problems, "differs from the project file: ", differences)
	end
end

-- Chunk 1, Route A (Yard Toy Contract, chunk 1). `result` is what tools/cloud/tasks/chunk1.luau returns.
function Kit.checkChunk1(expected: any, result: any, problems: { string }, notCompared: { string })
	addAll(problems, "require failed: ", result.requireFailed or {})
	if result.error ~= nil then
		table.insert(problems, tostring(result.error))
		return
	end

	-- Every module the chunk 1 boot scripts require, by full name.
	local loaded: { string } = {}
	Kit.diff(expected.bootModules, result.bootModules or {}, 0, "bootModules", loaded)
	addAll(problems, "boot modules: ", loaded)

	-- The plot ToyWorld.init() leaves, each opened plot, and the closed plot, against Lune.
	local facts = result.facts or {}
	compareFacts(expected.facts.free, facts.initial, "initial", problems)
	compareFacts(expected.facts.first, facts.first, "first", problems)
	compareFacts(expected.facts.second, facts.second, "second", problems)
	compareFacts(expected.facts.free, facts.freed, "freed", problems)

	-- Which plot each open claimed: 0 is an open that returned nil.
	local order: { string } = {}
	Kit.diff(expected.indexes, result.indexes or {}, 0, "indexes", order)
	addAll(problems, "plot assignment: ", order)
	if result.reusedSamePlot ~= true then
		table.insert(problems, "the third open did not get the very plot the closed slot had")
	end

	-- Pivots 120 studs apart along X, measured on the plots themselves.
	local first, second = facts.first, facts.second
	if type(first) == "table" and type(second) == "table" and first.pivot and second.pivot then
		local apart: { string } = {}
		Kit.vec(
			{ expected.spacing, 0, 0 },
			{ second.pivot[1] - first.pivot[1], second.pivot[2] - first.pivot[2], second.pivot[3] - first.pivot[3] },
			FACT_TOLERANCE.pivot,
			"Plot2.pivot - Plot1.pivot",
			apart
		)
		addAll(problems, "plot spacing: ", apart)
	end

	-- The owner attributes, and every yard attribute against the session that owns the plot.
	local owners: { string } = {}
	Kit.diff(expected.owners, result.owners or {}, 0, "owners", owners)
	addAll(problems, "owner attributes: ", owners)
	addAll(problems, "attributes differ from the session: ", result.attributeMismatches or {})

	-- The server draws no pieces and no beam: nothing named Pieces, Beam or Client under any plot.
	addAll(problems, "drawn on the server: ", result.serverDrawn or {})

	local tree: { string } = {}
	Kit.diff({ `{expected.rootName}:Folder` }, result.created or {}, 0, "createdInWorkspace", tree)
	Kit.diff(expected.classesWhenFull, result.classesWhenFull or {}, 0, "classesWhenFull", tree)
	Kit.diff(expected.plotChildren, result.plotChildren or {}, 0, "plotChildren", tree)
	Kit.diff(expected.freeAtEnd, result.freeAtEnd or {}, 0, "freeAtEnd", tree)
	addAll(problems, "tree: ", tree)

	compareLighting(expected, result, problems, notCompared)
end

-- The ACT log line (Yard Toy Contract 4.6), as YardService.actLine writes it.
local ACT_PATTERN = "^%[Glowyard%] ACT plot=(%d+) type=(%S+) x=(%S+) y=(%S+) ok=(%a+) reason=(%S+) layout=(%S*)$"

-- Chunk 2, Route A (Yard Toy Contract, chunk 2). `result` is what tools/cloud/tasks/chunk2.luau returns.
function Kit.checkChunk2(expected: any, result: any, problems: { string }, notCompared: { string })
	addAll(problems, "require failed: ", result.requireFailed or {})
	if result.error ~= nil then
		table.insert(problems, tostring(result.error))
		return
	end

	-- Every module the chunk 2 boot scripts require, by full name.
	local loaded: { string } = {}
	Kit.diff(expected.bootModules, result.bootModules or {}, 0, "bootModules", loaded)
	addAll(problems, "boot modules: ", loaded)

	-- The three project-file properties of contract 4.5, as the place carries them.
	local project: { string } = {}
	Kit.diff(expected.project, result.project or {}, 0, "project", project)
	addAll(problems, "differs from the project file: ", project)

	-- No action threw, inside YardService.act or around it.
	addAll(problems, "threw: ", result.threw or {})

	-- Every outcome and the plot's Layout and Rate after it, against Lune.
	local steps: { string } = {}
	Kit.diff(expected.steps, result.steps or {}, Kit.TOLERANCE, "steps", steps)
	addAll(problems, "differs from Lune: ", steps)

	-- The values the contract names, so a change in the rules cannot hide behind a matching Lune run.
	Kit.chunk2Contract(result.steps, problems, "contract: ")

	-- One ACT line per action, in the shape of contract 4.6, agreeing with the outcome and the plot.
	local lines = result.actLines or {}
	if #lines ~= #(result.steps or {}) then
		table.insert(problems, `ACT lines: {#lines} for {#(result.steps or {})} actions`)
	end
	for index, line in lines do
		local plot, _, _, _, ok, _, layout = string.match(line, ACT_PATTERN)
		local step = (result.steps or {})[index]
		if plot == nil then
			table.insert(problems, `ACT line {index} is not in the contract's shape: {line}`)
		elseif type(step) == "table" then
			if ok ~= tostring(step.ok) then
				table.insert(problems, `ACT line {index} says ok={ok}, the outcome was ok={tostring(step.ok)}`)
			end
			if tonumber(plot) ~= result.plotIndex then
				table.insert(
					problems,
					`ACT line {index} says plot={plot}, the slot is plot {tostring(result.plotIndex)}`
				)
			end
			if not step.closed and layout ~= step.layout then
				table.insert(
					problems,
					`ACT line {index} says layout={layout}, the plot's Layout is {tostring(step.layout)}`
				)
			end
		end
	end

	-- The server draws no pieces and no beam.
	addAll(problems, "drawn on the server: ", result.serverDrawn or {})
	if expected.notes then
		for _, note in expected.notes do
			table.insert(notCompared, note)
		end
	end
end

-- Chunk 3, Route A (Yard Toy Contract, chunk 3). `result` is what tools/cloud/tasks/chunk3.luau returns.
function Kit.checkChunk3(expected: any, result: any, problems: { string }, notCompared: { string })
	addAll(problems, "require failed: ", result.requireFailed or {})
	if result.error ~= nil then
		table.insert(problems, tostring(result.error))
		return
	end

	-- Every module the chunk 3 boot scripts require (Hud is new on the client), by full name.
	local loaded: { string } = {}
	Kit.diff(expected.bootModules, result.bootModules or {}, 0, "bootModules", loaded)
	addAll(problems, "boot modules: ", loaded)

	-- No step threw, inside YardService or around it.
	addAll(problems, "threw: ", result.threw or {})

	-- Every outcome, Glow, Rate and Layout after each step, and what each tick paid, against Lune.
	local steps: { string } = {}
	Kit.diff(expected.steps, result.steps or {}, Kit.TOLERANCE, "steps", steps)
	addAll(problems, "differs from Lune: ", steps)

	-- The values the contract names, so a change in the rules cannot hide behind a matching Lune run.
	Kit.chunk3Contract(result.steps, problems, "contract: ")

	-- One ACT line per act step, in the shape of contract 4.6, agreeing with the outcome and the plot.
	local actSteps: { number } = {}
	for index, step in Kit.CHUNK3.steps do
		if step.kind == "act" then
			table.insert(actSteps, index)
		end
	end
	local lines = result.actLines or {}
	if #lines ~= #actSteps then
		table.insert(problems, `ACT lines: {#lines} for {#actSteps} actions`)
	end
	for at, line in lines do
		local plot, _, _, _, ok, _, layout = string.match(line, ACT_PATTERN)
		local step = (result.steps or {})[actSteps[at] or 0]
		if plot == nil then
			table.insert(problems, `ACT line {at} is not in the contract's shape: {line}`)
		elseif type(step) == "table" then
			if ok ~= tostring(step.ok) then
				table.insert(problems, `ACT line {at} says ok={ok}, the outcome was ok={tostring(step.ok)}`)
			end
			if tonumber(plot) ~= result.plotIndex then
				table.insert(problems, `ACT line {at} says plot={plot}, the slot is plot {tostring(result.plotIndex)}`)
			end
			if layout ~= step.layout then
				table.insert(
					problems,
					`ACT line {at} says layout={layout}, the plot's Layout is {tostring(step.layout)}`
				)
			end
		end
	end

	-- The one-second loop (YardService.second) ran without an error. The task's slot belongs to no player, so it
	-- is not in the loop's list and its Glow cannot move; this only guards against a loop that throws or reaches
	-- a slot it should not.
	local loop = result.loop
	if type(loop) ~= "table" or loop.before == nil or loop.before ~= loop.after then
		table.insert(
			problems,
			`YardService.second changed the Glow of a slot with no player: {tostring(
				type(loop) == "table" and loop.before
			)} -> {tostring(type(loop) == "table" and loop.after)}`
		)
	end

	-- The HUD builds in this engine (U2, U5, U1's 44 px minimum), into a Folder of the task's own.
	local hud = result.hud
	local want = Kit.CHUNK3.hud
	if type(hud) ~= "table" or hud.error ~= nil then
		table.insert(
			problems,
			`Hud.init(folder) failed: {if type(hud) == "table" then tostring(hud.error) else "no hud report"}`
		)
	else
		if hud.screenName ~= want.screen or hud.screenClass ~= "ScreenGui" then
			table.insert(
				problems,
				`the HUD is {tostring(hud.screenClass)} {tostring(hud.screenName)}, expected ScreenGui {want.screen}`
			)
		end
		if hud.resetOnSpawn ~= false then
			table.insert(problems, `the HUD's ResetOnSpawn is {tostring(hud.resetOnSpawn)}, expected false (U2)`)
		end
		if hud.screenInsets ~= want.screenInsets then
			table.insert(
				problems,
				`the HUD's ScreenInsets is {tostring(hud.screenInsets)}, expected {want.screenInsets} (U2)`
			)
		end
		if hud.safe ~= true then
			table.insert(problems, `the HUD has no Frame named {want.safe} (U2)`)
		end
		local found = hud.names or {}
		for _, name in want.names do
			if found[name] == nil then
				table.insert(problems, `the HUD has nothing named {name} (U5)`)
			end
		end
		for name, size in hud.buttons or {} do
			if type(size) ~= "table" or (size.x or 0) < want.touchMin or (size.y or 0) < want.touchMin then
				table.insert(
					problems,
					`button {name}: UISizeConstraint.MinSize is {if type(size) == "table"
						then `{tostring(size.x)} x {tostring(size.y)}`
						else "missing"}, expected at least {want.touchMin} x {want.touchMin} (U1)`
				)
			end
		end
		addAll(problems, "a size or position with a pixel part (U1): ", hud.pixelSized or {})
	end

	-- The server draws no pieces and no beam.
	addAll(problems, "drawn on the server: ", result.serverDrawn or {})
	if expected.notes then
		for _, note in expected.notes do
			table.insert(notCompared, note)
		end
	end
end

function Kit.checkRound0(expected: any, result: any, problems: { string }, notCompared: { string })
	local plan = Kit.ROUND0
	addAll(problems, "require failed: ", result.requireFailed or {})
	if result.error ~= nil then
		table.insert(problems, tostring(result.error))
		return
	end

	local loaded: { string } = {}
	Kit.diff(expected.bootModules, result.bootModules or {}, 0, "bootModules", loaded)
	addAll(problems, "boot modules: ", loaded)

	-- Every re-trace, terrain, step and the result, against Lune.
	local differences: { string } = {}
	Kit.diff(expected.run, result.run or {}, Kit.TOLERANCE, "run", differences)
	addAll(problems, "differs from Lune: ", differences)

	-- The values the contract names.
	Kit.round0Contract(result.run, problems, "contract: ")

	-- What decides that a client cannot see the answers.
	local seen = result.visibility
	if type(seen) ~= "table" then
		table.insert(problems, "no visibility report")
	else
		if seen.answersFullName ~= plan.answers then
			table.insert(problems, `BoardAnswers is at {tostring(seen.answersFullName)}, expected {plan.answers}`)
		end
		addAll(problems, `an instance named {plan.answersName} outside ServerScriptService: `, seen.found or {})
		addAll(problems, "a layout string in a replicated config module: ", seen.layouts or {})
		if (seen.configModules or 0) < 1 then
			table.insert(problems, "no config module under ReplicatedStorage.Shared.Config was walked")
		end
	end
	if expected.notes then
		for _, note in expected.notes do
			table.insert(notCompared, note)
		end
	end
end

local MAX_FAILURES_SHOWN = 5

-- The only specs that may be skipped in the engine (Yard Toy Contract 3.3, Round Toy Contract 1.1): Pacing needs
-- tools/lab/Bot, Signal and RoundPurity need @lune/fs. Any other skip is reported, so that a new Lune-only require somewhere cannot quietly
-- empty the spec run and still let it pass.
Kit.ALLOWED_SKIPS = { Pacing = true, Signal = true, RoundPurity = true } :: { [string]: boolean }

function Kit.checkSpecs(expected: any, report: any, problems: { string })
	if report.error ~= nil then
		table.insert(problems, tostring(report.error))
		return
	end

	local names: { string } = {}
	for _, spec in report.specs or {} do
		table.insert(names, spec.name)
	end
	local nameDifferences: { string } = {}
	Kit.diff(expected.names, names, 0, "specNames", nameDifferences)
	addAll(problems, "the place does not hold the specs Lune has: ", nameDifferences)

	local skippedNames: { string } = {}
	for name in expected.skip do
		table.insert(skippedNames, name)
	end
	table.sort(skippedNames)
	for _, name in skippedNames do
		if not Kit.ALLOWED_SKIPS[name] then
			table.insert(problems, `{name}: skipped for a new reason: {tostring(expected.skip[name])}`)
		end
	end

	local ran = 0
	for _, spec in report.specs or {} do
		local name: string = spec.name
		local skipReason = expected.skip[name]
		if spec.status ~= "skipped" then
			ran += 1
		end
		if spec.status == "skipped" then
			if skipReason == nil then
				table.insert(problems, `{name}: skipped, but nothing says it cannot run in Roblox`)
			end
			continue
		elseif skipReason ~= nil then
			table.insert(problems, `{name}: ran, but it was meant to be skipped ({skipReason})`)
			continue
		end

		local failures: { string } = spec.failures or {}
		for index, failure in failures do
			if index <= MAX_FAILURES_SHOWN then
				table.insert(problems, failure)
			end
		end
		if #failures > MAX_FAILURES_SHOWN then
			table.insert(problems, `{name}: and {#failures - MAX_FAILURES_SHOWN} more failures (all are in the report)`)
		end

		local lune = expected.expected[name]
		if lune == nil then
			table.insert(problems, `{name}: Lune has no count for this spec`)
		elseif lune.passed ~= spec.passed or lune.failed ~= spec.failed or spec.failed ~= 0 then
			table.insert(
				problems,
				`{name}: {tostring(spec.passed)} passed and {tostring(spec.failed)} failed in Roblox, {lune.passed} passed and {lune.failed} failed under Lune`
			)
		end
	end
	if ran == 0 then
		table.insert(problems, "no spec ran in Roblox")
	end
end

-- Prints the one line a log reader looks for, then the reasons. Returns whether it was OK.
function Kit.verdict(label: string, summary: string, problems: { string }): boolean
	local ok = #problems == 0
	if ok then
		print(`{label} OK {summary}`)
	else
		print(`{label} FAIL {summary} problems={#problems}`)
		for index, problem in problems do
			if index > 60 then
				print(`{label} ... and {#problems - 60} more`)
				break
			end
			print(`{label} problem: {problem}`)
		end
	end
	return ok
end

return Kit
