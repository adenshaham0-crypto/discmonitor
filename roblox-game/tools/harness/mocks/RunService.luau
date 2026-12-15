--!strict
-- RunService: which side the running code is on, and the per-frame events.
--
-- Frame order (one world:advance step): timers that became due -> tweens -> RenderStepped / PreRender and
-- BindToRenderStep callbacks (clients only) -> PreAnimation -> PreSimulation / Stepped -> PostSimulation / Heartbeat.

local Instances = require("../core/Instances")
local Signal = require("../core/Signal")
local Types = require("../core/Types")

local CLIENT_ONLY_EVENTS = { "RenderStepped", "PreRender" }

return function(m: any)
	local function isClientContext(rec: any): boolean
		local ctx = rec.world.scheduler.current
		return ctx ~= nil and ctx.kind == "client"
	end

	m.methods("RunService", {
		IsClient = function(rec: any): any
			return isClientContext(rec)
		end,
		IsServer = function(rec: any): any
			return not isClientContext(rec)
		end,
		IsStudio = function(rec: any): any
			return rec.world.studio
		end,
		IsRunning = function(): any
			return true
		end,
		IsRunMode = function(): any
			return false
		end,
		IsEdit = function(): any
			return false
		end,
		BindToRenderStep = function(rec: any, name: any, priority: any, fn: any)
			local ctx = rec.world.scheduler.current
			if ctx == nil or ctx.kind ~= "client" then
				m.fail("BindToRenderStep can only be called from a client")
			end
			if type(name) ~= "string" or type(priority) ~= "number" or type(fn) ~= "function" then
				m.fail("BindToRenderStep expects (name: string, priority: number, callback: function)")
			end
			local state = Instances.state(rec)
			rec.world.renderSteps.sequence += 1
			table.insert(
				state.bindings,
				{ name = name, priority = priority, fn = fn, ctx = ctx, order = rec.world.renderSteps.sequence }
			)
			table.sort(state.bindings, function(a: any, b: any): boolean
				if a.priority ~= b.priority then
					return a.priority < b.priority
				end
				return a.order < b.order
			end)
		end,
		UnbindFromRenderStep = function(rec: any, name: any)
			local ctx = rec.world.scheduler.current
			local bindings = Instances.state(rec).bindings
			for index = #bindings, 1, -1 do
				if bindings[index].name == name and bindings[index].ctx == ctx then
					table.remove(bindings, index)
				end
			end
		end,
	})

	for _, eventName in CLIENT_ONLY_EVENTS do
		m.property("RunService", eventName, function(rec: any): any
			local ctx = rec.world.scheduler.current
			if ctx ~= nil and ctx.kind ~= "client" then
				m.fail(`{eventName} event can only be used from local scripts`)
			end
			return Instances.state(rec)[eventName]
		end)
	end

	m.onCreate("RunService", function(rec: any)
		local state = Instances.state(rec)
		state.bindings = {}
		for _, eventName in CLIENT_ONLY_EVENTS do
			state[eventName] = Signal.new(rec.world.scheduler, "RunService." .. eventName)
			Instances.trackSignal(rec, state[eventName])
		end
	end)

	m.onWorld(function(world: any)
		world.renderSteps = { sequence = 0 }
		local scheduler = world.scheduler
		local function isClient(ctx: any): boolean
			return ctx ~= nil and ctx.kind == "client"
		end
		table.insert(world.frameHooks, function(dt: number)
			local rec = world.services.RunService
			if rec == nil then
				return
			end
			local state = Instances.state(rec)
			if #state.bindings > 0 then
				for _, binding in table.clone(state.bindings) do
					if not binding.ctx.dead and table.find(state.bindings, binding) then
						scheduler:spawnIn(binding.ctx, binding.fn, dt)
					end
				end
			end
			Signal.fireFiltered(state.RenderStepped, isClient, dt)
			Signal.fireFiltered(state.PreRender, isClient, dt)
			Instances.fire(rec, "PreAnimation", dt)
			Instances.fire(rec, "PreSimulation", dt)
			Instances.fire(rec, "Stepped", world:elapsed(), dt)
			Instances.fire(rec, "PostSimulation", dt)
			Instances.fire(rec, "Heartbeat", dt)
		end)
	end)

	-- Kept here because it is the other half of "which side am I on".
	m.property("Players", "LocalPlayer", function(rec: any): any
		local ctx = rec.world.scheduler.current
		if ctx ~= nil and ctx.kind == "client" then
			return ctx.playerRec.proxy
		end
		return nil
	end)

	local _ = Types
end
