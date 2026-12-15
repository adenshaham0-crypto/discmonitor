--!strict
-- game: services, BindToClose and the identity of the running place.

local ApiDump = require("../core/ApiDump")
local Instances = require("../core/Instances")
local Types = require("../core/Types")

-- Services every place has before any script asks for them (so `game.ReplicatedStorage` works).
local STANDARD_SERVICES = {
	"Workspace",
	"Players",
	"Lighting",
	"ReplicatedFirst",
	"ReplicatedStorage",
	"ServerScriptService",
	"ServerStorage",
	"StarterGui",
	"StarterPack",
	"StarterPlayer",
	"SoundService",
	"TextChatService",
}

return function(m: any)
	m.onWorld(function(world: any)
		local options = world.options
		world.placeId = options.placeId or 0
		world.gameId = options.gameId or 0
		world.jobId = options.jobId or "00000000-0000-4000-8000-000000000001"
		for _, name in STANDARD_SERVICES do
			world:service(name)
		end
		local starterPlayer = world:service("StarterPlayer")
		for _, className in { "StarterPlayerScripts", "StarterCharacterScripts" } do
			local rec = Instances.create(world, className, false)
			Instances.setParent(rec, starterPlayer)
		end
	end)

	local function getService(rec: any, name: any): any
		if type(name) ~= "string" then
			m.fail(`invalid argument #1 to 'GetService' (string expected, got {Types.typeof(name)})`)
		end
		if not ApiDump.isService(name) then
			m.fail(`'{name}' is not a valid Service name`)
		end
		return rec.world:service(name).proxy
	end

	m.method("ServiceProvider", "GetService", getService)
	m.method("ServiceProvider", "FindService", function(rec: any, name: any): any
		local service = rec.world.services[name]
		return service and service.proxy
	end)

	m.method("DataModel", "BindToClose", function(rec: any, fn: any)
		local world = rec.world
		local ctx = world.scheduler.current
		if ctx ~= nil and ctx.kind ~= "server" then
			m.fail("BindToClose can only be called on the server.")
		end
		if type(fn) ~= "function" then
			m.fail(`invalid argument #1 to 'BindToClose' (function expected, got {Types.typeof(fn)})`)
		end
		table.insert(world.closeCallbacks, { fn = fn, reason = world.closeReason })
	end)
	m.method("DataModel", "IsLoaded", function(): any
		return true
	end)
	m.method("DataModel", "GetJobsInfo", function(): any
		return {}
	end)

	m.property("DataModel", "Workspace", function(rec: any): any
		return rec.world.workspace
	end)
	m.property("DataModel", "JobId", function(rec: any): any
		-- Studio play sessions have an empty JobId.
		return if rec.world.studio then "" else rec.world.jobId
	end)
	m.property("DataModel", "PlaceId", function(rec: any): any
		return rec.world.placeId
	end)
	m.property("DataModel", "GameId", function(rec: any): any
		return rec.world.gameId
	end)
	m.defaults("DataModel", {
		PlaceVersion = 1,
		CreatorId = 0,
		PrivateServerId = "",
		PrivateServerOwnerId = 0,
	})
end
