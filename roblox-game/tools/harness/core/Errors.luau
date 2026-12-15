--!strict
-- Error and traceback hygiene.
--
-- Lune raises errors from its Rust side as `error` userdata whose tostring() is
-- "runtime error: <message>\nstack traceback:\n...", and its coroutine.resume stringifies every error the same way.
-- Roblox scripts expect plain values, so everything that crosses into simulated code goes through Errors.clean.

local Errors = {}

-- Frames from these harness directories are noise for someone debugging game code.
local INTERNAL_MARKERS =
	{ "/tools/harness/core/", "/tools/harness/mocks/", "/tools/harness/datatypes/", "/tools/harness/Harness" }

-- Set HARNESS_DEBUG=1 to keep harness frames in tracebacks when debugging the harness itself.
local keepInternalFrames = false
do
	local ok, process = pcall(require, "@lune/process")
	if ok and process.env.HARNESS_DEBUG ~= nil and process.env.HARNESS_DEBUG ~= "" then
		keepInternalFrames = true
	end
end

local function stripLuneDecoration(message: string): string
	local cut = string.find(message, "\nstack traceback:", 1, true) or string.find(message, "\n[Stack Begin]", 1, true)
	if cut then
		message = string.sub(message, 1, cut - 1)
	end
	message = string.gsub(message, "^runtime error: ", "")
	return message
end

-- Turns whatever a pcall/resume produced into what a Roblox script would have received.
function Errors.clean(err: any): any
	local kind = type(err)
	if kind == "userdata" and (typeof(err) :: string) == "error" then
		return stripLuneDecoration(tostring(err))
	elseif kind == "string" and string.sub(err, 1, 15) == "runtime error: " then
		return stripLuneDecoration(err)
	end
	return err
end

-- Always a string, for logs.
function Errors.message(err: any): string
	local cleaned = Errors.clean(err)
	if type(cleaned) == "string" then
		return cleaned
	end
	return tostring(cleaned)
end

local function isInternalFrame(line: string): boolean
	if keepInternalFrames then
		return false
	end
	for _, marker in INTERNAL_MARKERS do
		if string.find(line, marker, 1, true) then
			return true
		end
	end
	return string.find(line, "[C]", 1, true) ~= nil
end

local function filterFrames(text: string): string
	local kept = {}
	for line in string.gmatch(text, "[^\n]+") do
		if not isInternalFrame(line) then
			table.insert(kept, line)
		end
	end
	return table.concat(kept, "\n")
end

-- Traceback of the calling thread (level counts from the caller) or of another thread, without harness frames.
function Errors.traceback(threadOrLevel: (thread | number)?): string
	if type(threadOrLevel) == "thread" then
		return filterFrames(debug.traceback(threadOrLevel))
	end
	local level = (threadOrLevel or 1) + 1
	return filterFrames(debug.traceback("", level))
end

-- "Script:line" of the innermost simulated-code frame, used to say where a harness complaint came from.
function Errors.callSite(): string
	local trace = Errors.traceback(2)
	local first = string.match(trace, "[^\n]+")
	return first or "<harness>"
end

return Errors
