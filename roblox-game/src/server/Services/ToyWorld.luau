--!strict
-- ToyWorld: the world of Stage 0 (Engine smoke) and Stage 1 (Yard Toy). One folder, plots in a row, no
-- ring, no plaza, no Beacon. It stands in for WorldService and WorldGen, which stay skeletons until Stage 2.
--
-- Stage 0 surface: origin, buildStage0, describe. buildStage0 is the one entry point that both
-- Main.server.luau and a Luau Execution task call, because Scripts do not run inside a task. It does not
-- yield and reads no clock, so it gives the same result everywhere.
--
-- Yard Toy Contract, "Stage 0 - Engine smoke".

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Game = require(ReplicatedStorage.Shared.Logic.Game)
local BlueprintBuilder = require(ReplicatedStorage.Shared.World.BlueprintBuilder)
local YardBlueprint = require(ReplicatedStorage.Shared.World.YardBlueprint)

local ToyWorld = {}

-- What a test can assert about one plot. Plain values only, so a task can return it as JSON.
export type Facts = {
	plotName: string,
	plotPath: string,
	index: number,
	yardSize: number,
	yardSeed: number,
	layout: string,
	rate: number,
	parts: number, -- every BasePart under the plot, Spawn included
	baseParts: number,
	pieceParts: number,
	beamParts: number,
	tiles: number, -- parts named Tile_<x>_<y>
	lights: number, -- PointLights
	unanchored: number, -- must be 0
	boundsMin: { number }, -- world box of the plot, { x, y, z }
	boundsMax: { number },
	pivot: { number },
	spawn: { number },
	sunseed: { number },
}

ToyWorld.ROOT_NAME = "Glowyard"
-- Studs between plot origins along world X. A full 11 x 11 slab is 75 studs wide.
ToyWorld.PLOT_SPACING = 120
-- The spawn pad sits on the west porch, north of the Sunseed, inside the Yard View frame.
ToyWorld.SPAWN_TILE_X = 0
ToyWorld.SPAWN_TILE_Y = 1

-- The pivot of plot `index`: unrotated, slab top at world Y = 0.
function ToyWorld.origin(index: number): CFrame
	return CFrame.new((index - 1) * ToyWorld.PLOT_SPACING, 0, 0)
end

local function xyz(v: Vector3): { number }
	return { v.X, v.Y, v.Z }
end

local function numberAttribute(plot: Model, name: string): number
	local value = plot:GetAttribute(name)
	return if type(value) == "number" then value else 0
end

local function stringAttribute(plot: Model, name: string): string
	local value = plot:GetAttribute(name)
	return if type(value) == "string" then value else ""
end

local function countParts(root: Instance?): number
	local total = 0
	if root ~= nil then
		for _, item in root:GetDescendants() do
			if item:IsA("BasePart") then
				total += 1
			end
		end
	end
	return total
end

function ToyWorld.describe(plot: Model): Facts
	local parts, tiles, lights, unanchored = 0, 0, 0, 0
	local sunseed = Vector3.zero
	for _, item in plot:GetDescendants() do
		if item:IsA("BasePart") then
			parts += 1
			if not item.Anchored then
				unanchored += 1
			end
			if string.sub(item.Name, 1, 5) == "Tile_" then
				tiles += 1
			elseif item.Name == "Sunseed" then
				sunseed = item.Position
			end
		elseif item:IsA("PointLight") then
			lights += 1
		end
	end

	-- The plot's pivot is unrotated, so this box is aligned with the world axes.
	local boxCFrame, boxSize = plot:GetBoundingBox()
	local spawn = plot:FindFirstChild("Spawn")

	return {
		plotName = plot.Name,
		plotPath = plot:GetFullName(),
		index = numberAttribute(plot, "Index"),
		yardSize = numberAttribute(plot, "YardSize"),
		yardSeed = numberAttribute(plot, "YardSeed"),
		layout = stringAttribute(plot, "Layout"),
		rate = numberAttribute(plot, "Rate"),
		parts = parts,
		baseParts = countParts(plot:FindFirstChild("Base")),
		pieceParts = countParts(plot:FindFirstChild("Pieces")),
		beamParts = countParts(plot:FindFirstChild("Beam")),
		tiles = tiles,
		lights = lights,
		unanchored = unanchored,
		boundsMin = xyz(boxCFrame.Position - boxSize / 2),
		boundsMax = xyz(boxCFrame.Position + boxSize / 2),
		pivot = xyz(plot:GetPivot().Position),
		spawn = if spawn and spawn:IsA("BasePart") then xyz(spawn.Position) else {},
		sunseed = xyz(sunseed),
	}
end

-- Builds Workspace.Glowyard.Plots.Plot1 holding the starter yard of Game.newData: Base, Pieces, Beam and a
-- Spawn pad. Calling it again builds nothing and describes what is there.
function ToyWorld.buildStage0(): Facts
	local existing = Workspace:FindFirstChild(ToyWorld.ROOT_NAME)
	local existingPlots = existing and existing:FindFirstChild("Plots")
	local existingPlot = existingPlots and existingPlots:FindFirstChild("Plot1")
	if existingPlot and existingPlot:IsA("Model") then
		return ToyWorld.describe(existingPlot)
	end

	-- Fixed seed and time: Stage 0 has no player and must not depend on a clock.
	local session = Game.open(Game.newData(0, 0))
	local data = session.data
	local origin = ToyWorld.origin(1)

	local root = Instance.new("Folder")
	root.Name = ToyWorld.ROOT_NAME
	local plots = Instance.new("Folder")
	plots.Name = "Plots"
	plots.Parent = root

	local plot = Instance.new("Model")
	plot.Name = "Plot1"
	plot.WorldPivot = origin
	plot:SetAttribute("Index", 1)
	plot:SetAttribute("OwnerUserId", 0)
	plot:SetAttribute("OwnerName", "")
	plot:SetAttribute("YardSeed", data.yardSeed)
	plot:SetAttribute("YardSize", data.yardSize)
	plot:SetAttribute("Layout", data.layout)
	plot:SetAttribute("Rate", session.baseRate)

	local size, terrain = data.yardSize, session.terrain
	BlueprintBuilder.build(YardBlueprint.base(size, terrain), origin, plot, { name = "Base" })
	BlueprintBuilder.build(
		YardBlueprint.pieces(size, terrain, session.pieces, session.result),
		origin,
		plot,
		{ name = "Pieces" }
	)
	BlueprintBuilder.build(YardBlueprint.beam(session.result), origin, plot, { name = "Beam" })

	-- Sunk into the slab with its top flush, facing east across the yard.
	local x, z = YardBlueprint.tileCenter(ToyWorld.SPAWN_TILE_X, ToyWorld.SPAWN_TILE_Y)
	local spawn = Instance.new("SpawnLocation")
	spawn.Name = "Spawn"
	spawn.Size = Vector3.new(6, 1, 6)
	spawn.Anchored = true
	spawn.Transparency = 1
	spawn.Neutral = true
	spawn.Duration = 0
	spawn.CFrame = origin * CFrame.lookAt(Vector3.new(x, -0.5, z), Vector3.new(x + 1, -0.5, z))
	spawn.Parent = plot

	plot.Parent = plots
	-- Parented last, so a client receives the finished yard in one piece.
	root.Parent = Workspace
	return ToyWorld.describe(plot)
end

return ToyWorld
