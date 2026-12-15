--!strict
-- RaycastParams / OverlapParams: plain mutable property bags with the right typeof().
-- Spatial queries themselves are not simulated (workspace:Raycast is not mocked); these exist so that code which
-- merely builds its params up front does not crash.

local Types = require("../core/Types")

local Params = {}

local states = setmetatable({}, { __mode = "k" })

local function make(typeName: string, defaults: () -> { [string]: any })
	local meta
	meta = {
		__index = function(self, key)
			local state = states[self]
			if key == "AddToFilter" then
				return function(_, instances)
					if type(instances) == "table" then
						for _, instance in instances do
							table.insert(state.FilterDescendantsInstances, instance)
						end
					else
						table.insert(state.FilterDescendantsInstances, instances)
					end
				end
			end
			local value = state[key]
			if value == nil and defaults()[key] == nil then
				error(`{tostring(key)} is not a valid member of {typeName}`, 2)
			end
			return value
		end,
		__newindex = function(self, key, value)
			local state = states[self]
			if defaults()[key] == nil then
				error(`{tostring(key)} is not a valid member of {typeName}`, 2)
			end
			state[key] = value
		end,
		__tostring = function()
			return typeName
		end,
	}
	return {
		new = function()
			local proxy = Types.proxy(typeName, meta)
			states[proxy] = defaults()
			return proxy
		end,
	}
end

-- Enum values are filled in lazily by Environment (it owns the canonical Enum table).
function Params.build(Enum: any)
	local raycast = make("RaycastParams", function()
		return {
			FilterDescendantsInstances = {},
			FilterType = Enum.RaycastFilterType.Exclude,
			IgnoreWater = false,
			CollisionGroup = "Default",
			RespectCanCollide = false,
			BruteForceAllSlow = false,
		}
	end)
	local overlap = make("OverlapParams", function()
		return {
			FilterDescendantsInstances = {},
			FilterType = Enum.RaycastFilterType.Exclude,
			MaxParts = 0,
			CollisionGroup = "Default",
			RespectCanCollide = false,
			BruteForceAllSlow = false,
			Tolerance = 0,
		}
	end)
	return raycast, overlap
end

return Params
