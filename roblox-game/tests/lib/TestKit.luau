--!strict
-- Minimal describe/it/expect test kit that runs under Lune (no Roblox needed).
-- A spec file returns `function(t: TestKit) ... end` and registers cases with t.describe / t.it.

export type Expectation = {
	toBe: (expected: any) -> (),
	toEqual: (expected: any) -> (),
	toBeCloseTo: (expected: number, epsilon: number?) -> (),
	toBeTruthy: () -> (),
	toBeFalsy: () -> (),
	toBeNil: () -> (),
	toBeGreaterThan: (expected: number) -> (),
	toBeLessThan: (expected: number) -> (),
	toBeAtLeast: (expected: number) -> (),
	toBeAtMost: (expected: number) -> (),
	toThrow: () -> (),
	toContain: (expected: any) -> (),
}

export type TestKit = {
	describe: (name: string, body: () -> ()) -> (),
	it: (name: string, body: () -> ()) -> (),
	expect: (value: any) -> Expectation,
	deepEqual: (a: any, b: any) -> boolean,
}

local function repr(value: any, depth: number?): string
	local d = depth or 0
	if type(value) == "table" then
		if d > 3 then
			return "{...}"
		end
		local parts = {}
		local keys = {}
		for k in value do
			table.insert(keys, k)
		end
		table.sort(keys, function(a, b)
			return tostring(a) < tostring(b)
		end)
		for _, k in keys do
			table.insert(parts, tostring(k) .. "=" .. repr(value[k], d + 1))
		end
		return "{" .. table.concat(parts, ", ") .. "}"
	elseif type(value) == "string" then
		return string.format("%q", value)
	end
	return tostring(value)
end

local function deepEqual(a: any, b: any): boolean
	if a == b then
		return true
	end
	if type(a) ~= "table" or type(b) ~= "table" then
		return false
	end
	for k, v in a do
		if not deepEqual(v, b[k]) then
			return false
		end
	end
	for k in b do
		if a[k] == nil then
			return false
		end
	end
	return true
end

local TestKitModule = {}

export type Results = { passed: number, failed: number, failures: { string } }

function TestKitModule.new(): (TestKit, Results)
	local results: Results = { passed = 0, failed = 0, failures = {} }
	local stack: { string } = {}

	local function fail(message: string)
		error(message, 0)
	end

	local function expect(value: any): Expectation
		return {
			toBe = function(expected)
				if value ~= expected then
					fail(`expected {repr(expected)}, got {repr(value)}`)
				end
			end,
			toEqual = function(expected)
				if not deepEqual(value, expected) then
					fail(`expected deep-equal {repr(expected)}, got {repr(value)}`)
				end
			end,
			toBeCloseTo = function(expected, epsilon)
				local eps = epsilon or 1e-6
				if type(value) ~= "number" or math.abs(value - expected) > eps then
					fail(`expected {repr(expected)} ±{eps}, got {repr(value)}`)
				end
			end,
			toBeTruthy = function()
				if not value then
					fail(`expected truthy, got {repr(value)}`)
				end
			end,
			toBeFalsy = function()
				if value then
					fail(`expected falsy, got {repr(value)}`)
				end
			end,
			toBeNil = function()
				if value ~= nil then
					fail(`expected nil, got {repr(value)}`)
				end
			end,
			toBeGreaterThan = function(expected)
				if not (value > expected) then
					fail(`expected > {repr(expected)}, got {repr(value)}`)
				end
			end,
			toBeLessThan = function(expected)
				if not (value < expected) then
					fail(`expected < {repr(expected)}, got {repr(value)}`)
				end
			end,
			toBeAtLeast = function(expected)
				if not (value >= expected) then
					fail(`expected >= {repr(expected)}, got {repr(value)}`)
				end
			end,
			toBeAtMost = function(expected)
				if not (value <= expected) then
					fail(`expected <= {repr(expected)}, got {repr(value)}`)
				end
			end,
			toThrow = function()
				if type(value) ~= "function" then
					fail("toThrow expects a function")
				end
				local ok = pcall(value)
				if ok then
					fail("expected function to throw, but it returned normally")
				end
			end,
			toContain = function(expected)
				if type(value) == "string" then
					if not string.find(value, expected, 1, true) then
						fail(`expected string to contain {repr(expected)}, got {repr(value)}`)
					end
					return
				end
				for _, item in value do
					if deepEqual(item, expected) then
						return
					end
				end
				fail(`expected list to contain {repr(expected)}, got {repr(value)}`)
			end,
		}
	end

	local kit: TestKit = {
		describe = function(name, body)
			table.insert(stack, name)
			body()
			table.remove(stack)
		end,
		it = function(name, body)
			local label = table.concat(stack, " > ") .. " > " .. name
			local ok, err = pcall(body)
			if ok then
				results.passed += 1
			else
				results.failed += 1
				table.insert(results.failures, `{label}\n      {tostring(err)}`)
			end
		end,
		expect = expect,
		deepEqual = deepEqual,
	}
	return kit, results
end

return TestKitModule
