--!strict
-- Migrations: brings saved profile data up to the current schema.
--
-- Responsible for running the ordered list of schema upgrades a profile has not had yet, then filling any
-- key the template has and the data lacks. A profile's schema version is the number of migrations that have
-- been applied to it, so the list only ever grows at the end. Each migration must be idempotent: a crash
-- between the upgrade and the save means it runs again on the next load, and so does a profile that an older
-- server saved after a newer one had upgraded it.
--
-- Requires: none, deliberately. This file sits in ServerScriptService and Shared.Util.TableUtil in
-- ReplicatedStorage. A relative string require to src/shared resolves on disk (Lune, the type-checker) but not
-- in the DataModel, where the two trees share no parent folder, so it would pass every check here and fail in
-- Roblox. The reconcile step is therefore a private helper in this file. It must behave exactly like
-- TableUtil.reconcile; tests/specs/Migrations.spec.luau compares the two.

local Migrations = {}

-- Changes `data` in place.
export type Migration = (data: { [string]: any }) -> ()

-- Only these are merged into: an empty table qualifies, an array or a mixed table never does.
local function isStringKeyed(t: { [any]: any }): boolean
	for key in t do
		if type(key) ~= "string" then
			return false
		end
	end
	return true
end

local function deepCopy(value: any): any
	if type(value) ~= "table" then
		return value
	end
	local clone = table.clone(value)
	for key, item in clone do
		if type(item) == "table" then
			clone[key] = deepCopy(item)
		end
	end
	return clone
end

local function reconcile(target: { [any]: any }, template: { [any]: any })
	if not isStringKeyed(target) then
		return
	end
	for key, templateValue in template do
		if type(key) == "string" then
			local current = target[key]
			if current == nil then
				-- Deep copy: two players must never share one default table.
				target[key] = deepCopy(templateValue)
			elseif type(current) == "table" and type(templateValue) == "table" then
				reconcile(current, templateValue)
			end
		end
	end
end

-- Runs migrations[fromVersion + 1 .. #migrations] in order, then reconciles `data` with `template` (missing
-- keys are filled with deep copies, existing values are never overwritten). Returns (data, #migrations).
-- A version that is not a whole number from 0 up cannot be trusted, so every migration runs again.
function Migrations.apply(
	data: { [string]: any },
	fromVersion: number,
	migrations: { Migration },
	template: { [string]: any }
): ({ [string]: any }, number)
	local first = 1
	if type(fromVersion) == "number" and fromVersion >= 0 and fromVersion % 1 == 0 then
		first = fromVersion + 1
	end
	for index = first, #migrations do
		migrations[index](data)
	end
	reconcile(data, template)
	return data, #migrations
end

return Migrations
