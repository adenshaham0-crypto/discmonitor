--!strict
-- A stand-in for the handful of Open Cloud calls the scripts in this folder make. It listens on this
-- machine only, so publish.sh, task.sh and specs.sh can be exercised end to end without Roblox:
-- headers, the multipart upload, polling, HTTP 429 with retry-after, log paging, failures, timeouts.
-- Usage: lune run tools/cloud/mock_cloud.luau <port> [scenario]      (tools/cloud/mocktest.sh drives it)
--
-- IT IS NOT ROBLOX AND PROVES NOTHING ABOUT ROBLOX. The answers are shaped after the Open Cloud
-- description (openapi.json: Operation, LuauExecutionSessionTask, ListLuauExecutionSessionTaskLogsResponse).
-- It never runs the script it is sent: the "result" of a task is the table selftest.luau produced for
-- the same task script (build/cloud/selftest/<name>.task.json), found through the script's --@check line.
--
-- Scenarios: ok (default), rate-limited (every first request of a kind answers 429 with retry-after: 1),
-- publish-rejected, task-failed, task-stuck (never leaves PROCESSING), forbidden (403 on the upload),
-- bad-key (403 "Invalid authentication data provided" on everything, as seen from Roblox on 2026-12-15),
-- boot-error (session.sh: the client never printed its BOOT-OK line and the server log holds an error),
-- round-mismatch (session.sh: a round's END points are not the highest best of its act lines),
-- handler-warn and answers-visible (session.sh: a caught handler failure; the client's ANSWERS line says visible=true),
-- and the client's SCENE lines (session.sh, polish spec 12.2 R7): scene-missing (none), scene-empty (the governor line
-- says scenery=0), scene-r1 (both boot lines say chunk R1, before polish pass 1, and there are no SCENE lines),
-- scene-r1-empty (chunk R1, and only a governor line, which says scenery=0), scene-two-devices (two play sessions; the
-- second device's client booted and printed only a governor line, scenery=36: its first build failed silently and a
-- later step down built the scenery, so no why=initial line ever came), scene-lighting (lighting=Soft/false) and scene-old-form
-- (no lighting field, as before the 12.2 hardening).

local fs = require("@lune/fs")
local net = require("@lune/net")
local process = require("@lune/process")
local serde = require("@lune/serde")

local port = tonumber(process.args[1]) or 18089
local scenario = process.args[2] or "ok"

local VERSION = 7
local RESULT_FILES = {
	smoke1 = "build/cloud/selftest/smoke1.task.json",
	chunk1 = "build/cloud/selftest/chunk1.task.json",
	chunk2 = "build/cloud/selftest/chunk2.task.json",
	chunk3 = "build/cloud/selftest/chunk3.task.json",
	specs = "build/cloud/selftest/run_specs.task.json",
}

local seen: { [string]: number } = {}
local function count(key: string): number
	seen[key] = (seen[key] or 0) + 1
	return seen[key]
end

local function json(status: number, value: any, headers: { [string]: string }?): net.ServeResponse
	local all: { [string]: string } = { ["content-type"] = "application/json" }
	for name, text in headers or {} do
		all[name] = text
	end
	return { status = status, headers = all, body = serde.encode("json", value) }
end

-- What the boot lines say: the stage, the chunk and the client's part counts, from golden.json if it is there.
-- scene-r1 and scene-r1-empty boot chunk R1 instead, a build from before polish pass 1.
local function bootFacts(): (string, number, number, string)
	local chunk, pieces, beam, stage = "R0", 5, 2, "round"
	if fs.isFile("build/cloud/golden.json") then
		local boot = serde.decode("json", fs.readFile("build/cloud/golden.json")).boot
		if type(boot) == "table" then
			chunk, pieces, beam, stage = tostring(boot.chunk), boot.pieces, boot.beam, tostring(boot.stage)
		end
	end
	if scenario == "scene-r1" or scenario == "scene-r1-empty" then
		chunk = "R1"
	end
	return chunk, pieces, beam, stage
end

-- The play sessions of the version: one, or two in scene-two-devices (the second one's client prints a governor
-- SCENE line and no why=initial line).
local FIRST_SESSION = "aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee"
local SECOND_SESSION = "ffffffff-bbbb-cccc-dddd-eeeeeeeeeeee"
local function playSessions(): { string }
	if scenario == "scene-two-devices" then
		return { FIRST_SESSION, SECOND_SESSION }
	end
	return { FIRST_SESSION }
end

local uploadedPublished = true
local taskCheck: string? = nil

local function handle(request: net.ServeRequest): net.ServeResponse
	local method, path = request.method, request.path
	local body = if type(request.body) == "string" then request.body else buffer.tostring(request.body :: any)
	print(`mock: {method} {path}`)

	local key = request.headers["x-api-key"]
	if key == nil or key == "" then
		return json(401, { errors = { { code = 0, message = "mock: Invalid Token Scheme" } } })
	elseif scenario == "bad-key" then
		return json(403, { errors = { { code = 0, message = "mock: Invalid authentication data provided" } } })
	end
	if scenario == "rate-limited" and count(method .. " " .. string.gsub(path, "%d+", "N")) == 1 then
		return json(429, { message = "mock: slow down" }, { ["retry-after"] = "1" })
	end

	-- Cloud_GetUniverse and Cloud_GetPlace
	local readUniverse = string.match(path, "^/cloud/v2/universes/(%d+)$")
	if method == "GET" and readUniverse ~= nil then
		return json(200, {
			path = `universes/{readUniverse}`,
			displayName = "DEV - Glowyard (mock)",
			visibility = "PRIVATE",
			rootPlace = `universes/{readUniverse}/places/2222`,
		})
	end
	local placeUniverse, readPlace = string.match(path, "^/cloud/v2/universes/(%d+)/places/(%d+)$")
	if method == "GET" and placeUniverse ~= nil then
		return json(200, {
			path = `universes/{placeUniverse}/places/{readPlace}`,
			displayName = "DEV - Glowyard (mock)",
			serverSize = 8,
		})
	end

	-- Assets_UpdateAsset
	if method == "PATCH" and string.match(path, "^/assets/v1/assets/%d+$") then
		if scenario == "forbidden" then
			return json(403, { code = "PERMISSION_DENIED", message = "mock: missing scope" })
		end
		local contentType = request.headers["content-type"] or ""
		local requestField = string.match(body, 'name="request"\r\n\r\n(.-)\r\n')
		if not string.find(contentType, "multipart/form-data", 1, true) or requestField == nil then
			return json(400, { message = "mock: expected a multipart form with a request field" })
		end
		local decodedOk, fields = pcall(serde.decode, "json" :: "json", requestField)
		if not decodedOk or type(fields.assetId) ~= "number" or fields.assetType ~= "Place" then
			return json(400, { message = "mock: bad request field: " .. requestField })
		end
		if not string.find(body, 'name="fileContent"', 1, true) or not string.find(body, "<roblox!", 1, true) then
			return json(400, { message = "mock: no binary place file in fileContent" })
		end
		uploadedPublished = fields.published == true
		return json(200, { path = "operations/op-123" })
	end

	-- Places_CreatePlaceVersionApiKey (publish.sh --legacy)
	if method == "POST" and string.match(path, "^/universes/v1/%d+/places/%d+/versions$") then
		local versionType = request.query.versionType
		if versionType ~= "Published" and versionType ~= "Saved" then
			return json(400, { message = "mock: versionType must be Published or Saved" })
		elseif not string.find(body, "<roblox!", 1, true) then
			return json(400, { message = "mock: the body is not a binary place file" })
		end
		return json(200, { versionNumber = VERSION })
	end

	-- Assets_GetOperation
	if method == "GET" and path == "/assets/v1/operations/op-123" then
		if count("operation") < 2 then
			return json(200, { path = "operations/op-123", done = false })
		elseif scenario == "publish-rejected" then
			return json(200, {
				path = "operations/op-123",
				done = true,
				error = { code = "INVALID_ARGUMENT", message = "mock: the file is not a place" },
			})
		end
		return json(200, {
			path = "operations/op-123",
			done = true,
			response = { path = "assets/1", revisionId = tostring(VERSION), isPublished = uploadedPublished },
		})
	end

	-- Cloud_CreateLuauExecutionSessionTask__Using_Universes_Places
	local universe, place, version =
		string.match(path, "^/cloud/v2/universes/(%d+)/places/(%d+)/versions/(%d+)/luau%-execution%-session%-tasks$")
	if method == "POST" and universe ~= nil then
		local decodedOk, task = pcall(serde.decode, "json" :: "json", body)
		if not decodedOk or type(task.script) ~= "string" or not string.match(tostring(task.timeout), "^%d+s$") then
			return json(400, { message = "mock: expected { script, timeout }" })
		end
		taskCheck = string.match(task.script, "\n%-%-@check%s+(%w+)")
		seen.task = 0
		return json(200, {
			path = `universes/{universe}/places/{place}/versions/{version}/luau-execution-sessions/s-1/tasks/t-1`,
			state = "QUEUED",
			timeout = task.timeout,
		})
	end

	-- Cloud_GetLuauExecutionSessionTask and Cloud_ListLuauExecutionSessionTaskLogs
	local taskPath, rest = string.match(
		path,
		"^/cloud/v2/(universes/%d+/places/%d+/versions/%d+/luau%-execution%-sessions/s%-1/tasks/t%-1)(.*)$"
	)
	if method == "GET" and taskPath ~= nil and rest == "" then
		local polls = count("task")
		if polls < 2 or scenario == "task-stuck" then
			return json(200, { path = taskPath, state = "PROCESSING" })
		elseif scenario == "task-failed" then
			return json(200, {
				path = taskPath,
				state = "FAILED",
				error = { code = "SCRIPT_ERROR", message = "mock: attempt to index nil with 'Shared'" },
			})
		end
		local file = taskCheck and RESULT_FILES[taskCheck]
		local results: { any } = { { ok = true, note = "mock: no canned result for this script" } }
		if file ~= nil and fs.isFile(file) then
			results = serde.decode("json", fs.readFile(file)).output.results
		end
		return json(200, { path = taskPath, state = "COMPLETE", output = { results = results } })
	end
	if method == "GET" and taskPath ~= nil and rest == "/logs" then
		if request.query.view ~= "STRUCTURED" then
			return json(400, { message = "mock: expected view=STRUCTURED" })
		end
		local function message(text: string, kind: string): any
			return { message = text, createTime = "2026-12-15T00:00:00Z", messageType = kind }
		end
		if request.query.pageToken == nil then
			return json(200, {
				luauExecutionSessionTaskLogs = {
					{ path = taskPath .. "/logs/1", structuredMessages = { message("mock: first page", "OUTPUT") } },
				},
				nextPageToken = "page two/+=",
			})
		elseif request.query.pageToken == "page two/+=" then
			return json(200, {
				luauExecutionSessionTaskLogs = {
					{ path = taskPath .. "/logs/2", structuredMessages = { message("mock: second page", "WARNING") } },
				},
			})
		end
		return json(400, { message = "mock: unknown pageToken " .. tostring(request.query.pageToken) })
	end

	-- session.sh: Cloud_RestartUniverseServers
	if method == "POST" and string.match(path, "^/cloud/v2/universes/%d+:restartServers$") then
		return json(200, {})
	end

	-- session.sh: GameServers_ListGameServers, GameServers_ListGameServerLogs
	local smUniverse, smPlace, smVersion, smRest =
		string.match(path, "^/server%-management/v1/universes/(%d+)/places/(%d+)/versions/(%d+)/game%-servers(.*)$")
	if method == "GET" and smUniverse ~= nil and smRest == "" then
		return json(200, {
			gameServers = { { jobId = "job-1", placeId = smPlace, placeVersion = smVersion, status = "active" } },
		})
	end
	if method == "GET" and smUniverse ~= nil and smRest == "/job-1/logs" then
		local function entry(text: string, severity: number): any
			return { message = text, severity = severity, jobId = "job-1", placeVersion = smVersion, stackTrace = "" }
		end
		if request.query.PageToken == nil then
			return json(200, {
				gameServerLogs = { entry("mock: server starting", 0) },
				nextPageToken = "logs page two",
			})
		end
		local chunk, _, _, stage = bootFacts()
		-- The boot line and the ACT lines are warn lines (severity 2): Roblox keeps only Warning and Error.
		local logs = {
			entry(
				`[Glowyard] BOOT-OK side=server stage={stage} chunk={chunk} plots=1 maxPlots=8 plot=Plot1 base=39 parts=40 pieces=0 beam=0 placeVersion={smVersion}`,
				2
			),
			entry("[Glowyard] ACT plot=1 type=place x=3 y=3 ok=true reason=- layout=m1@3,3;c1@3,5", 2),
			entry("[Glowyard] ACT plot=1 type=flip x=3 y=3 ok=true reason=- layout=m0@3,3;c1@3,5", 2),
			entry("[Glowyard] ACT plot=1 type=place x=1 y=1 ok=true reason=- layout=m0@1,1;m0@3,3;c1@3,5", 2),
			-- One round (Round Toy R1): Bronze is reached at t=12.5 (best 420; every board's Bronze is 200 to 400).
			entry(
				"[Glowyard] ROUND event=start plot=1 board=1001 recipe=tight5 guided=false startsAt=1800000103.000 endsAt=1800000223.000",
				2
			),
			entry(
				"[Glowyard] ROUND event=act plot=1 board=1001 t=1.0 type=place code=c1 x=2 y=2 o=nil ok=true reason=- points=150 best=150",
				2
			),
			entry(
				"[Glowyard] ROUND event=act plot=1 board=1001 t=12.5 type=place code=m x=3 y=2 o=1 ok=true reason=- points=420 best=420",
				2
			),
			entry(
				`[Glowyard] ROUND event=act plot=1 board=1001 t=30.2 type=flip code=nil x=3 y=2 o=nil ok=true reason=- points={if scenario
						== "round-mismatch"
					then "900 best=900"
					else "1000 best=1000"}`,
				2
			),
			entry(
				"[Glowyard] ROUND event=end plot=1 board=1001 points=1000 medal=sun bestAt=30.2 edits=3 refused=0 by=done layout=m1@3,2;c1@2,2",
				2
			),
			entry("[Glowyard] ROUND event=home plot=1 away=130 paid=149.500 glow=160.000 rate=1.1500", 2),
		}
		if scenario == "boot-error" then
			table.insert(logs, entry("mock: ServerScriptService.Server.Main:3: attempt to index nil", 3))
		end
		return json(200, { gameServerLogs = logs })
	end

	-- session.sh: PlaySession_QueryPlaySessions, GameServers_ListClientLogs
	if
		method == "POST"
		and string.match(path, "^/universe%-session%-metadata%-service/v1/universes/%d+/play%-sessions/query$")
	then
		local decodedOk, query = pcall(serde.decode, "json" :: "json", body)
		if not decodedOk or type(query.placeIds) ~= "table" then
			return json(400, { message = "mock: expected a query with placeIds" })
		end
		local sessions: { any } = {}
		for _, id in playSessions() do
			table.insert(sessions, { playSessionId = id, jobId = "job-1" })
		end
		return json(200, { playSessions = sessions, totalCount = #sessions })
	end
	local clientSession = string.match(
		path,
		"^/server%-management/v1/universes/%d+/places/%d+/game%-servers/job%-1/client%-sessions/([%x%-]+)/logs$"
	)
	if method == "GET" and clientSession ~= nil and table.find(playSessions(), clientSession) ~= nil then
		local chunk, pieces, beam, stage = bootFacts()
		local logs = { { message = "mock: client starting", severity = 0, stackTrace = "" } }
		if scenario == "handler-warn" then
			-- A handler failure Signal caught and reported with warn: Warning severity, no [Glowyard] prefix.
			table.insert(logs, {
				message = "[Signal] handler error: ReplicatedStorage.Shared.Util.Signal:30: mock failure in onGlow",
				severity = 2,
				stackTrace = "",
			})
		end
		if scenario ~= "boot-error" then
			table.insert(logs, {
				message = "[Glowyard] PIVOT plot=Plot1 client=0,0,0 expected=0,0,0 match=true",
				severity = 2,
				stackTrace = "",
			})
			table.insert(logs, {
				message = `[Glowyard] BOOT-OK side=client stage={stage} chunk={chunk} plot=Plot1 pieces={pieces} beam={beam} pivot=0,0,0`,
				severity = 2,
				stackTrace = "",
			})
			-- Round Toy R0: the client's smoke check that the board answers did not reach the device.
			table.insert(logs, {
				message = `[Glowyard] ANSWERS side=client visible={if scenario == "answers-visible"
					then "true"
					else "false"}`,
				severity = 2,
				stackTrace = "",
			})
			-- Chunk 3: one TAPMS warn per tap drawn before the server answered. The medians: ms 120.5, release 1.2,
			-- frame 9.1, down 119.3.
			for _, tap in
				{
					{ "3,3", "95.0", "1.0", "7.9", "94.0" },
					{ "3,3", "140.2", "1.2", "9.1", "139.0" },
					{ "1,1", "120.5", "1.4", "16.0", "119.3" },
				}
			do
				table.insert(logs, {
					message = `[Glowyard] TAPMS tile={tap[1]} ms={tap[2]} release={tap[3]} frame={tap[4]} down={tap[5]} action=flip`,
					severity = 2,
					stackTrace = "",
				})
			end
			-- Polish pass 1: SceneController's first scenery build (why=initial) and one governor step down. The
			-- lighting field (12.2 hardening) is LightingStyle.Name/PrioritizeLightingQuality. The second device of
			-- scene-two-devices prints the governor line alone, so a check that counted any SCENE line as the initial
			-- one would pass it.
			if scenario ~= "scene-missing" and scenario ~= "scene-r1" then
				local lighting = if scenario == "scene-old-form"
					then ""
					elseif scenario == "scene-lighting" then " lighting=Soft/false"
					else " lighting=Realistic/true"
				local scenes = {
					{ "medium", "initial", "0", "64" },
					{ "low", "governor", "27.4", if scenario == "scene-empty" then "0" else "36" },
				}
				if scenario == "scene-r1-empty" then
					scenes = { { "low", "governor", "27.4", "0" } }
				elseif clientSession == SECOND_SESSION then
					scenes = { { "low", "governor", "27.4", "36" } }
				end
				for _, scene in scenes do
					table.insert(logs, {
						message = `[Glowyard] SCENE tier={scene[1]} why={scene[2]} fps={scene[3]} scenery={scene[4]}{lighting}`,
						severity = 2,
						stackTrace = "",
					})
				end
			end
		end
		return json(200, { clientLogs = logs })
	end

	return json(404, { message = `mock: no such call: {method} {path}` })
end

net.serve(port, { address = "http://127.0.0.1", handleRequest = handle })
print(`mock: listening on http://127.0.0.1:{port}, scenario {scenario}. This is not Roblox.`)
