--!strict
-- Polish check p0_rules (build/polish/spec.md 7.1, P0), no world: the source rules of pass 1, over every file under
-- src/, each finding reported as file:line.
--   R1  Color3.fromRGB / new / fromHSV / fromHex outside Theme.luau, BlueprintBuilder.luau and Loading.client.luau
--   R2  Enum.Font., Font.new(, Font.fromEnum( or Font.fromName( outside Theme.luau and Loading.client.luau
--   R3  RenderStepped or .Completed anywhere
--   R4  the string "UIScale" outside Kit.luau
--   R5  Instance.new("Part" | "WedgePart" | "MeshPart") outside BlueprintBuilder.luau
--   R6  a warn( without "[Glowyard] SCENE" or "[Glowyard] CUE" in a file pass 1 creates (the list of section 4.1);
--       pass 2 (D59, build/pass2/spec.md 6.2 item 8) allows the CUE line, which OnboardingController prints
--   R7  CRLF, or a first line other than --!strict, in any src file
-- Comments are blanked before R1 to R6 look (the Kit header names Tween.Completed and RenderStepped on purpose);
-- strings are kept, since R4 is about a string. A negative test feeds every rule a synthetic violating source, and
-- clean variants of it, so a rule that stops matching fails here.

local fs = require("@lune/fs")

local THEME = "src/client/UI/Theme.luau"
local BLUEPRINT_BUILDER = "src/shared/World/BlueprintBuilder.luau"
local LOADING = "src/first/Loading.client.luau"
local KIT = "src/client/UI/Kit.luau"

-- Section 4.1: the files pass 1 creates. FxController is a rewrite of a skeleton that has no warn, so it is held to
-- the same rule.
local PASS1_FILES = {
	"src/shared/Config/Sounds.luau",
	"src/shared/Config/HudLayout.luau",
	"src/shared/Logic/TextRoles.luau",
	"src/shared/Logic/Quality.luau",
	"src/shared/World/Scenery.luau",
	"src/client/Controllers/SceneController.luau",
	"src/shared/World/YardDress.luau",
	"src/shared/Logic/FxModel.luau",
	"src/client/Controllers/DressController.luau",
	"src/client/Controllers/FxController.luau",
	"src/shared/Logic/Ceremony.luau",
	"src/shared/Logic/Onboarding.luau",
	"src/client/Controllers/OnboardingController.luau",
	"src/client/UI/HoldRing.luau",
	"src/first/Loading.client.luau",
	"src/client/Controllers/SoundController.luau",
	"src/client/Controllers/TransitionController.luau",
	"src/client/Controllers/ShellController.luau",
}

type Finding = { rule: string, path: string, line: number, text: string }

-- The long-bracket level at `at` ("[[" is 0, "[=[" is 1, ...), or nil when there is no long bracket there.
local function longBracket(source: string, at: number): number?
	if string.sub(source, at, at) ~= "[" then
		return nil
	end
	local level = 0
	local index = at + 1
	while string.sub(source, index, index) == "=" do
		level += 1
		index += 1
	end
	if string.sub(source, index, index) == "[" then
		return level
	end
	return nil
end

-- The source with every comment replaced by spaces (newlines kept, so line numbers hold). Strings, including
-- interpolated and long ones, are kept as they are.
local function stripComments(source: string): string
	local out: { string } = {}
	local i = 1
	local n = #source
	local function blank(text: string): string
		return (string.gsub(text, "[^\n]", " "))
	end
	while i <= n do
		local c = string.sub(source, i, i)
		if c == "-" and string.sub(source, i + 1, i + 1) == "-" then
			local level = longBracket(source, i + 2)
			local stop: number
			if level ~= nil then
				local close = "]" .. string.rep("=", level) .. "]"
				local found = string.find(source, close, i + 4 + level, true)
				stop = if found then found + #close - 1 else n
			else
				local found = string.find(source, "\n", i, true)
				stop = if found then found - 1 else n
			end
			table.insert(out, blank(string.sub(source, i, stop)))
			i = stop + 1
		elseif c == '"' or c == "'" or c == "`" then
			local j = i + 1
			while j <= n do
				local d = string.sub(source, j, j)
				if d == "\\" then
					j += 2
				elseif d == c or d == "\n" then
					break
				else
					j += 1
				end
			end
			table.insert(out, string.sub(source, i, math.min(j, n)))
			i = j + 1
		elseif c == "[" and longBracket(source, i) ~= nil then
			local level = longBracket(source, i) :: number
			local close = "]" .. string.rep("=", level) .. "]"
			local found = string.find(source, close, i + 2 + level, true)
			local stop = if found then found + #close - 1 else n
			table.insert(out, string.sub(source, i, stop))
			i = stop + 1
		else
			table.insert(out, c)
			i += 1
		end
	end
	return table.concat(out)
end

local function lineAt(source: string, at: number): number
	local _, count = string.gsub(string.sub(source, 1, at - 1), "\n", "")
	return count + 1
end

local function lineText(source: string, line: number): string
	local index = 0
	for text in string.gmatch(source .. "\n", "([^\n]*)\n") do
		index += 1
		if index == line then
			return (string.gsub(text, "^%s+", ""))
		end
	end
	return ""
end

-- Every match of a plain-text needle, or of a Lua pattern, in `code`, as positions.
local function positions(code: string, needle: string, plain: boolean): { number }
	local found: { number } = {}
	local start = 1
	while true do
		local at, stop = string.find(code, needle, start, plain)
		if at == nil then
			break
		end
		table.insert(found, at)
		start = (stop :: number) + 1
	end
	return found
end

-- The text of the call that opens at `open` (the index of its "("), up to the matching ")".
local function callText(code: string, open: number): string
	local depth = 0
	for index = open, #code do
		local c = string.sub(code, index, index)
		if c == "(" then
			depth += 1
		elseif c == ")" then
			depth -= 1
			if depth == 0 then
				return string.sub(code, open, index)
			end
		end
	end
	return string.sub(code, open)
end

-- Applies R1 to R7 to one file and appends what it finds.
local function scan(path: string, source: string, findings: { Finding })
	local code = stripComments(source)
	local function report(rule: string, at: number)
		local line = lineAt(code, at)
		table.insert(findings, { rule = rule, path = path, line = line, text = lineText(source, line) })
	end
	local isPass1 = table.find(PASS1_FILES, path) ~= nil

	if path ~= THEME and path ~= BLUEPRINT_BUILDER and path ~= LOADING then
		for _, ctor in { "fromRGB", "new", "fromHSV", "fromHex" } do
			for _, at in positions(code, `Color3%.{ctor}%f[^%w_]`, false) do
				report("R1", at)
			end
		end
	end
	if path ~= THEME and path ~= LOADING then
		for _, needle in { "Enum.Font.", "Font.new(", "Font.fromEnum(", "Font.fromName(" } do
			for _, at in positions(code, needle, true) do
				-- "Font.new(" inside "SomethingFont.new(" is someone else's.
				local before = string.sub(code, at - 1, at - 1)
				if needle == "Enum.Font." or not string.match(before, "[%w_]") then
					report("R2", at)
				end
			end
		end
	end
	for _, at in positions(code, "RenderStepped", true) do
		report("R3", at)
	end
	for _, at in positions(code, "%.Completed%f[^%w_]", false) do
		report("R3", at)
	end
	if path ~= KIT then
		for _, at in positions(code, '"UIScale"', true) do
			report("R4", at)
		end
		for _, at in positions(code, "'UIScale'", true) do
			report("R4", at)
		end
	end
	if path ~= BLUEPRINT_BUILDER then
		for _, at in positions(code, "Instance%.new%(%s*[\"']([%w]+)[\"']", false) do
			local className = string.match(code, "Instance%.new%(%s*[\"']([%w]+)[\"']", at)
			if className == "Part" or className == "WedgePart" or className == "MeshPart" then
				report("R5", at)
			end
		end
	end
	if isPass1 then
		for _, at in positions(code, "%f[%w_]warn%s*%(", false) do
			local open = string.find(code, "(", at, true) :: number
			local call = callText(code, open)
			if
				not string.find(call, "[Glowyard] SCENE", 1, true)
				and not string.find(call, "[Glowyard] CUE", 1, true)
			then
				report("R6", at)
			end
		end
	end
	local crlf = string.find(source, "\r\n", 1, true)
	if crlf ~= nil then
		report("R7", crlf)
	end
	local firstLine = string.match(source, "^([^\r\n]*)")
	if firstLine ~= "--!strict" then
		table.insert(findings, { rule = "R7", path = path, line = 1, text = "first line is not --!strict" })
	end
end

local function luauFiles(dir: string, out: { string })
	local names = fs.readDir(dir)
	table.sort(names)
	for _, name in names do
		local path = `{dir}/{name}`
		if fs.isDir(path) then
			luauFiles(path, out)
		elseif string.match(name, "%.luau$") then
			table.insert(out, path)
		end
	end
end

local function rulesOf(findings: { Finding }): { [string]: number }
	local count: { [string]: number } = {}
	for _, finding in findings do
		count[finding.rule] = (count[finding.rule] or 0) + 1
	end
	return count
end

-- A source with the --!strict line and LF endings, so only the rule under test can fire.
local function src(body: string): string
	return "--!strict\n" .. body .. "\n"
end

-- Each case: a synthetic file that must make `rule` (and nothing else) report, then clean variants that must not.
type Case = { rule: string, path: string, source: string, clean: { { path: string, source: string } } }

local CASES: { Case } = {
	{
		rule = "R1",
		path = "src/client/UI/Fake.luau",
		source = src("local c = Color3.fromRGB(1, 2, 3)"),
		clean = {
			{ path = THEME, source = src("local c = Color3.fromRGB(1, 2, 3)") },
			{ path = BLUEPRINT_BUILDER, source = src("local c = Color3.new(1, 1, 1)") },
			{ path = "src/client/UI/Fake.luau", source = src("-- Color3.fromRGB(1, 2, 3) in a comment") },
			{ path = "src/client/UI/Fake.luau", source = src("local c = Theme.rgb(Palette.trim)") },
		},
	},
	{
		rule = "R1",
		path = "src/shared/World/Fake.luau",
		source = src("local c = Color3.fromHex('#ffffff')"),
		clean = {},
	},
	{
		rule = "R2",
		path = "src/client/UI/Fake.luau",
		source = src('local f = Font.new("rbxasset://fonts/families/BuilderSans.json")'),
		clean = {
			{ path = THEME, source = src("local f = Font.fromEnum(Enum.Font.FredokaOne)") },
			{ path = LOADING, source = src("local f = Enum.Font.FredokaOne") },
			{ path = "src/client/UI/Fake.luau", source = src("label.FontFace = Theme.fonts.body") },
		},
	},
	{
		rule = "R2",
		path = "src/client/UI/Fake.luau",
		source = src("label.Font = Enum.Font.GothamBold"),
		clean = {},
	},
	{
		rule = "R3",
		path = "src/client/Controllers/Fake.luau",
		source = src("RunService.RenderStepped:Connect(step)"),
		clean = {
			{ path = "src/client/Controllers/Fake.luau", source = src("RunService:BindToRenderStep(n, 1, step)") },
			{ path = "src/client/Controllers/Fake.luau", source = src("--[[ tween.Completed:Wait() ]] local a = 1") },
		},
	},
	{
		rule = "R3",
		path = "src/client/UI/Fake.luau",
		source = src("tween.Completed:Wait()"),
		clean = {
			{ path = "src/client/UI/Fake.luau", source = src("local stepsCompleted = 0") },
		},
	},
	{
		rule = "R4",
		path = "src/client/UI/Fake.luau",
		source = src('local s = Instance.new("UIScale")'),
		clean = {
			{ path = KIT, source = src('local s = Kit.new("UIScale", {})') },
			{ path = "src/client/UI/Fake.luau", source = src("-- a UIScale named Pop") },
		},
	},
	{
		rule = "R5",
		path = "src/client/Controllers/Fake.luau",
		source = src('local p = Instance.new("Part")'),
		clean = {
			{ path = BLUEPRINT_BUILDER, source = src('local p = Instance.new("Part")') },
			{ path = "src/client/Controllers/Fake.luau", source = src('local e = Instance.new("ParticleEmitter")') },
			{ path = "src/client/Controllers/Fake.luau", source = src('local a = Instance.new("Attachment")') },
		},
	},
	{
		rule = "R5",
		path = "src/client/Controllers/Fake.luau",
		source = src("local w = Instance.new('WedgePart', parent)"),
		clean = {},
	},
	{
		rule = "R6",
		path = "src/client/Controllers/SceneController.luau",
		source = src('warn("tier changed")'),
		clean = {
			{
				path = "src/client/Controllers/SceneController.luau",
				source = src("warn(`[Glowyard] SCENE tier={tier} why={why} fps={fps} scenery={n}`)"),
			},
			{
				path = "src/client/Controllers/SceneController.luau",
				source = src('warn(\n\t"[Glowyard] SCENE tier=low"\n)'),
			},
			{ path = "src/client/UI/Hud.luau", source = src('warn("not a pass-1 file")') },
			{
				path = "src/client/Controllers/OnboardingController.luau",
				source = src("warn(`[Glowyard] CUE id={id} where={where} x={x} y={y} t={t}`)"),
			},
		},
	},
	{
		rule = "R6",
		path = "src/client/Controllers/OnboardingController.luau",
		source = src('warn("CUE id=hint where=tile")'),
		clean = {},
	},
	{
		rule = "R7",
		path = "src/shared/Logic/Fake.luau",
		source = "--!strict\r\nlocal a = 1\r\n",
		clean = {},
	},
	{
		rule = "R7",
		path = "src/shared/Logic/Fake.luau",
		source = "local a = 1\n",
		clean = {
			{ path = "src/shared/Logic/Fake.luau", source = "--!strict\nlocal a = 1\n" },
		},
	},
}

return {
	name = "p0_rules",
	world = false,
	run = function(ctx: any)
		-- Negative test: every rule must catch its synthetic violation, and stay quiet on the clean variants.
		local caught: { [string]: boolean } = {}
		for index, case in CASES do
			local findings: { Finding } = {}
			scan(case.path, case.source, findings)
			local rules = rulesOf(findings)
			if (rules[case.rule] or 0) == 0 then
				ctx.problem(`negative test {index}: {case.rule} did not report {case.path}: {case.source}`)
			else
				caught[case.rule] = true
			end
			for rule, count in rules do
				if rule ~= case.rule then
					ctx.problem(`negative test {index}: {rule} also fired ({count}) on {case.path}`)
				end
			end
			for cleanIndex, clean in case.clean do
				local cleanFindings: { Finding } = {}
				scan(clean.path, clean.source, cleanFindings)
				for _, finding in cleanFindings do
					ctx.problem(
						`negative test {index}.{cleanIndex}: {finding.rule} fired on a clean source in {clean.path}: {finding.text}`
					)
				end
			end
		end
		for _, rule in { "R1", "R2", "R3", "R4", "R5", "R6", "R7" } do
			if not caught[rule] then
				ctx.problem(`the negative test never saw {rule} report`)
			end
		end

		-- The real sources.
		local files: { string } = {}
		luauFiles("src", files)
		if #files == 0 then
			ctx.problem("found no .luau file under src")
		end
		local findings: { Finding } = {}
		for _, path in files do
			scan(path, fs.readFile(path), findings)
		end
		for _, finding in findings do
			ctx.problem(`{finding.rule} {finding.path}:{finding.line}: {finding.text}`)
		end
		ctx.note(`scanned {#files} files under src for R1 to R7: {#findings} findings; negative test {#CASES} cases`)
	end,
}
