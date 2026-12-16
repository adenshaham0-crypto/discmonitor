--!strict
-- RoundPurity (Round Toy Contract 1.1): nothing bought may change a round. Reads source files with @lune/fs, so the
-- in-engine spec run skips it (Kit.ALLOWED_SKIPS).
--   1. Round's require closure is exactly the allowed set.
--   2. Round.luau calls none of the Game functions that earn, grant, buy or reset.
--   3. A fixed 30-action script on two boards gives the same outcomes with every Balance.multiplier doubled.
--   4. Nothing under src/shared or src/client names the answers module, except the ANSWERS search string in
--      Main.client.luau, which also requires nothing from a Data folder.
local fs = require("@lune/fs")

local TestKit = require("../lib/TestKit")
local Balance = require("../../src/shared/Config/Balance")
local BoardPool = require("../../src/shared/Config/BoardPool")
local Game = require("../../src/shared/Logic/Game")
local Round = require("../../src/shared/Logic/Round")
local YardGen = require("../../src/shared/Logic/YardGen")

local ROUND_FILE = "src/shared/Logic/Round.luau"
local ALLOWED = {
	"Accrual",
	"Balance",
	"BeamSim",
	"BoardPool",
	"Costs",
	"Game",
	"Guard",
	"Layout",
	"Rng",
	"Round",
	"YardGen",
}
local FORBIDDEN_CALLS = {
	"Game.settle",
	"Game.collectAway",
	"Game.grant",
	"Game.grantSeconds",
	"Game.catchStar",
	"Game.buy",
	"Game.upgrade",
	"Game.expand",
	"Game.sunrise",
}
local ANSWERS_WORD = "Board" .. "Answers" -- split so this file does not match its own search

local function dirname(path: string): string
	return string.match(path, "^(.*)/[^/]*$") or "."
end

local function normalize(path: string): string
	local parts: { string } = {}
	for part in string.gmatch(path, "[^/]+") do
		if part == ".." then
			table.remove(parts)
		elseif part ~= "." then
			table.insert(parts, part)
		end
	end
	return table.concat(parts, "/")
end

-- The module names (file names without .luau) a file reaches through require, itself included. A require that is not a
-- plain relative string is an error: it could reach anything.
local function closure(start: string): ({ string }, { string })
	local seen: { [string]: boolean } = {}
	local names: { string } = {}
	local problems: { string } = {}
	local function visit(file: string)
		if seen[file] then
			return
		end
		seen[file] = true
		table.insert(names, string.match(file, "([^/]+)%.luau$") :: string)
		local source = fs.readFile(file)
		local _, calls = string.gsub(source, "require%s*%(", "")
		local strings = 0
		for target in string.gmatch(source, 'require%s*%(%s*"([^"]+)"%s*%)') do
			strings += 1
			if string.sub(target, 1, 1) ~= "." then
				table.insert(problems, `{file} requires "{target}", which is not a relative path`)
			else
				visit(normalize(dirname(file) .. "/" .. target) .. ".luau")
			end
		end
		if strings ~= calls then
			table.insert(problems, `{file} has {calls - strings} require calls that are not a plain string`)
		end
	end
	visit(start)
	table.sort(names)
	return names, problems
end

-- Every .luau file under a folder.
local function luauFiles(folder: string, out: { string }): { string }
	for _, name in fs.readDir(folder) do
		local path = `{folder}/{name}`
		if fs.isDir(path) then
			luauFiles(path, out)
		elseif string.match(name, "%.luau$") then
			table.insert(out, path)
		end
	end
	return out
end

-- The source with every string literal and comment blanked out, so what is left is code.
local function codeOnly(source: string): string
	local out: { string } = {}
	local i, n = 1, #source
	while i <= n do
		local c = string.sub(source, i, i)
		local two = string.sub(source, i, i + 1)
		if two == "--" then
			local long = string.match(source, "^%-%-%[(=*)%[", i)
			local stop
			if long ~= nil then
				local _, e = string.find(source, `]{long}]`, i, true)
				stop = e or n
			else
				stop = (string.find(source, "\n", i, true) or (n + 1)) - 1
			end
			i = stop + 1
		elseif c == '"' or c == "'" or c == "`" then
			local j = i + 1
			while j <= n and string.sub(source, j, j) ~= c do
				if string.sub(source, j, j) == "\\" then
					j += 1
				end
				j += 1
			end
			table.insert(out, " ")
			i = j + 1
		else
			table.insert(out, c)
			i += 1
		end
	end
	return table.concat(out)
end

-- The 30-action script of section 1.1, run on a board; returns every observable value.
local function script(board: Round.Board): { any }
	local round = Round.open(board, 100)
	local log: { any } = {}
	local terrain = round.session.terrain
	local free: { { number } } = {}
	for y = 1, 5 do
		for x = 1, 5 do
			if YardGen.isFree(terrain, 5, x, y) then
				table.insert(free, { x, y })
			end
		end
	end
	local function tile(index: number): { number }
		return free[(index - 1) % #free + 1]
	end
	local actions: { any } = {}
	for index = 1, 4 do
		local at = tile(index * 3)
		table.insert(actions, { type = "place", code = "c1", x = at[1], y = at[2] })
	end
	for index = 1, 5 do
		local at = tile(index * 3 + 1)
		table.insert(actions, { type = "place", code = "m", x = at[1], y = at[2], o = index % 2 })
	end
	for index = 1, 5 do
		local at = tile(index * 3 + 1)
		table.insert(actions, { type = "flip", x = at[1], y = at[2] })
	end
	table.insert(actions, { type = "buy", kind = "mirror" })
	table.insert(actions, { type = "upgrade", x = tile(3)[1], y = tile(3)[2] })
	table.insert(actions, { type = "expand" })
	table.insert(actions, { type = "pickup", x = tile(3)[1], y = tile(3)[2] })
	table.insert(actions, { type = "place", code = "c1", x = tile(2)[1], y = tile(2)[2] })
	for index = 1, 5 do
		local from, to = tile(index * 3 + 1), tile(index * 3 + 2)
		table.insert(actions, { type = "move", x = from[1], y = from[2], toX = to[1], toY = to[2] })
	end
	for index = 1, 5 do
		local at = tile(index * 3 + 2)
		table.insert(actions, { type = "flip", x = at[1], y = at[2] })
	end
	table.insert(actions, { type = "clear" })
	assert(#actions == 30, "the script must have 30 actions")
	for index, action in actions do
		local outcome = Round.act(round, action, round.startsAt + index)
		if outcome.ok and round.session.baseRate ~= round.session.yardRate then
			error(`action {index}: baseRate {round.session.baseRate} differs from yardRate {round.session.yardRate}`)
		end
		table.insert(
			log,
			{ outcome.ok, outcome.reason or "", round.bestRate, Round.points(round), round.session.data.layout }
		)
	end
	Round.finish(round, round.startsAt + 40, "done")
	local result = Round.result(round)
	table.insert(
		log,
		{ result.points, result.medal, result.bestRate, result.bestAt or -1, result.edits, result.refused }
	)
	return log
end

return function(t: TestKit.TestKit)
	t.describe("RoundPurity", function()
		t.it("reaches exactly the allowed modules through require", function()
			local names, problems = closure(ROUND_FILE)
			t.expect(problems).toEqual({})
			t.expect(names).toEqual(ALLOWED)
		end)

		t.it("calls none of the Game functions that earn, grant, buy or reset", function()
			local code = codeOnly(fs.readFile(ROUND_FILE))
			for _, call in FORBIDDEN_CALLS do
				-- Game.grant must not match inside Game.grantSeconds, and the other way round: match the whole name.
				local pattern = string.gsub(call, "%.", "%%.") .. "[^%w_]"
				t.expect(string.find(code, pattern) == nil).toBe(true)
			end
		end)

		t.it("gives the same round with every Balance.multiplier value doubled", function()
			local boards = { BoardPool.byRecipe("tight5")[1], BoardPool.byRecipe("classic5")[1] }
			local plain: { any } = {}
			for _, board in boards do
				table.insert(plain, script(board))
			end
			local saved = table.clone(Balance.multiplier)
			for key, value in Balance.multiplier do
				(Balance.multiplier :: any)[key] = value * 2
			end
			local ok, doubled = pcall(function(): { any }
				local out: { any } = {}
				for _, board in boards do
					table.insert(out, script(board))
				end
				return out
			end)
			for key, value in saved do
				(Balance.multiplier :: any)[key] = value
			end
			if not ok then
				error(doubled)
			end
			t.expect(doubled).toEqual(plain)
			-- The script did something: at least one accepted edit and one refusal on each board.
			for _, log in plain do
				local accepted, refused = 0, 0
				for index = 1, 30 do
					if log[index][1] then
						accepted += 1
					else
						refused += 1
					end
				end
				t.expect(accepted >= 10).toBe(true)
				t.expect(refused >= 4).toBe(true)
			end
		end)

		t.it("keeps the answers module's name out of src/shared and src/client, but for the ANSWERS search", function()
			local files = luauFiles("src/shared", {})
			luauFiles("src/client", files)
			t.expect(#files > 10).toBe(true)
			for _, file in files do
				local source = fs.readFile(file)
				if file == "src/client/Main.client.luau" then
					t.expect(string.find(source, ANSWERS_WORD, 1, true) ~= nil).toBe(true)
					t.expect(string.find(codeOnly(source), ANSWERS_WORD, 1, true)).toBeNil()
					for target in string.gmatch(source, "require%s*%(([^)]*)%)") do
						t.expect(string.find(target, "Data", 1, true)).toBeNil()
					end
				elseif string.find(source, ANSWERS_WORD, 1, true) then
					error(`{file} names {ANSWERS_WORD}`)
				end
			end
		end)

		t.it("sees through its own source scanner", function()
			t.expect(codeOnly('local a = "x" -- y\nlocal b = `z` --[[ w ]] c')).toBe("local a =   \nlocal b =    c")
			t.expect(string.find(codeOnly('x = "Game.buy(1)"'), "Game.buy", 1, true)).toBeNil()
			t.expect(Game.Reason.badRequest).toBe("bad_request")
		end)
	end)
end
