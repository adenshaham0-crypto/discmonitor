--!strict
-- The dressed yard for tools/preview.luau (build/polish/spec.md 2.4, P2): the yard as YardRenderer and the server draw
-- it, without the server's gold SunseedCage (the client hides it), plus YardDress.dress and YardDress.sunseed.
-- The yard is chosen by the DRESS environment variable:
--   DRESS="m1@3,3;c1@3,5 medium"  (default: the starter after the first mirror)  or  DRESS="<layout> <tier>"
-- The preview cannot draw a Roblox Beam, so each sleeve stands in as a translucent block of the same width and
-- colour along its bar, and one bead sits on the first bar. Motes are left out.
local process = require("@lune/process")
local Blueprint = require("../../src/shared/Logic/Blueprint")
local Game = require("../../src/shared/Logic/Game")
local Palette = require("../../src/shared/Config/Palette")
local Quality = require("../../src/shared/Logic/Quality")
local TableUtil = require("../../src/shared/Util/TableUtil")
local YardBlueprint = require("../../src/shared/World/YardBlueprint")
local YardDress = require("../../src/shared/World/YardDress")

local SLEEVE_WIDTH = 4
local SLEEVE_TRANSPARENCY = 0.72
local BEAD_DIAMETER = 0.9

return function(): Blueprint.Blueprint
	local args = string.split(process.env.DRESS or "m1@3,3;c1@3,5 medium", " ")
	local tierName = args[2] or "medium"
	local params = Quality.PARAMS[tierName :: Quality.Tier] or Quality.PARAMS.medium
	local data = TableUtil.deepCopy(Game.newData(1, 1800000000))
	data.layout = args[1] or "m1@3,3;c1@3,5"
	local session = Game.open(data)
	local size, terrain, pieces, result = data.yardSize, session.terrain, session.pieces, session.result

	local scene = Blueprint.new()
	for _, spec in YardBlueprint.build(size, terrain, pieces, result).parts do
		if spec.name ~= "SunseedCage" then
			scene:add(spec)
		end
	end
	scene:merge(YardDress.dress(size, terrain, pieces, result, params))
	scene:merge(YardDress.sunseed(size, terrain))

	local thickness: { [number]: number } = {}
	for _, spec in YardBlueprint.beam(result).parts do
		local index = tonumber(string.match(spec.name or "", "^Beam_(%d+)$"))
		if index ~= nil then
			thickness[index] = math.min(spec.size[1], spec.size[2], spec.size[3])
		end
	end
	local path = YardDress.beamPath(result)
	local widths: { [number]: number } = {}
	for _, entry in path do
		if entry.index <= params.sleeves then
			widths[entry.index] = SLEEVE_WIDTH * (thickness[entry.index] or 0.45)
		end
	end
	-- Where DressController puts each sleeve's Attachments: at a turn the bands meet so the corner is covered once.
	local ends = YardDress.sleeveEnds(path, widths)
	for rank, entry in path do
		local width = widths[entry.index]
		if width == nil then
			continue
		end
		local span = ends[entry.index]
		local dx, dz = span.b[1] - span.a[1], span.b[3] - span.a[3]
		local length = math.abs(dx) + math.abs(dz)
		local size3 = if math.abs(dx) > math.abs(dz) then { length, width, width } else { width, width, length }
		local mid = { (span.a[1] + span.b[1]) / 2, (span.a[2] + span.b[2]) / 2, (span.a[3] + span.b[3]) / 2 }
		scene:block(size3, mid, if entry.power > 1 then Palette.beamFocused else Palette.beam, {
			material = "Neon",
			transparency = SLEEVE_TRANSPARENCY,
			collide = false,
			shadow = false,
			name = `Sleeve_{entry.index}`,
		})
		if rank == 1 and params.bead then
			scene:ball(BEAD_DIAMETER, mid, Palette.beamFocused, {
				material = "Neon",
				collide = false,
				shadow = false,
				name = "Bead",
			})
		end
	end
	return scene
end
