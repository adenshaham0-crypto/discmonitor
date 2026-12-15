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
}
Kit.SERVER_MAIN = "ServerScriptService.Server.Main"
Kit.CLIENT_MAIN = "StarterPlayer.StarterPlayerScripts.Client.Main"
Kit.TOY_WORLD = "ServerScriptService.Server.Services.ToyWorld"

-- The spec place (specs.project.json).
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
		table.insert(ints, rng:nextInt(1, 1000000))
	end
	local floats: { number } = {}
	for _ = 1, 3 do
		table.insert(floats, rng:nextNumber())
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

return Kit
