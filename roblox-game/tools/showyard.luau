--!strict
-- Prints a yard's terrain as text.   lune run tools/showyard.luau [seed|starter] [size]
local process = require("@lune/process")
local BeamSim = require("../src/shared/Logic/BeamSim")
local YardGen = require("../src/shared/Logic/YardGen")

local which = process.args[1] or "starter"
local size = tonumber(process.args[2]) or 11
local terrain = if which == "starter" then YardGen.starter() else YardGen.generate(tonumber(which) or 1)

print(`yard {which}: Sunseed on side {terrain.entry.side} at {terrain.entry.index}, size {size}`)
for y = 1, size do
	local row: { string } = {}
	for x = 1, size do
		local key = BeamSim.key(x, y)
		local mark = if terrain.rocks[key] then "#" else "."
		for index, geode in terrain.geodes do
			if geode.key == key then
				mark = tostring(index)
			end
		end
		table.insert(row, mark)
	end
	print(table.concat(row, " "))
end
