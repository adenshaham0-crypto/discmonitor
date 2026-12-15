--!strict
-- ToyWorld: the world of Stage 0 (Engine smoke) and Stage 1 (Yard Toy). One folder, plots in a row, no
-- ring, no plaza, no Beacon. It stands in for WorldService and WorldGen, which stay skeletons until Stage 2.
--
-- Stage 1 surface (Yard Toy Contract 4.2 and chunk 1): MAX_PLOTS, init, plot, plots, rebuildBase, free,
-- describe, origin. The server builds only what every player shares: each plot's Base and its Spawn pad.
-- Pieces and Beam are drawn by the owning client under plot.Client, so the server never makes them.
--
--   Workspace.Glowyard (Folder)
--   └── Plots (Folder)
--       └── Plot1 … Plot8 (Model)   pivot = origin(index), unrotated. Plot1 from init(), the rest on first use
--           ├── Base (Model)        rebuilt by rebuildBase when the yard grows
--           └── Spawn (SpawnLocation)
--
-- A free plot has OwnerUserId = 0, OwnerName = "", Layout = "", YardSize = 5, YardSeed = 0, Rate = 0, and
-- keeps the starter Base, so Plot1 never looks empty.
--
-- Nothing here yields or reads a clock, so a boot Script and a Luau Execution task get the same result.
--
-- Where plots stand is PlotGrid (Shared/World), so the client works out the same origin from `Index`.
-- The Stage 0 builder (buildStage0) is gone: chunk 1 replaced it, and tools/cloud/tasks/chunk1.luau replaced
-- SMOKE-2.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Balance = require(ReplicatedStorage.Shared.Config.Balance)
local YardGen = require(ReplicatedStorage.Shared.Logic.YardGen)
local BlueprintBuilder = require(ReplicatedStorage.Shared.World.BlueprintBuilder)
local PlotGrid = require(ReplicatedStorage.Shared.World.PlotGrid)
local YardBlueprint = require(ReplicatedStorage.Shared.World.YardBlueprint)

local ToyWorld = {}

-- What a test can assert about one plot. Plain values only, so a task can return it as JSON.
-- The chunk 1 judge (Kit.checkChunk1) compares every key, so a new key here also needs a new expected value
-- in tools/cloud/make_golden.luau.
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
	pieceParts: number, -- 0 when the plot has no Pieces child, which is normal from chunk 1 on
	beamParts: number, -- the same for Beam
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
ToyWorld.PLOTS_NAME = "Plots"
ToyWorld.MAX_PLOTS = PlotGrid.MAX_PLOTS
-- Studs between plot origins along world X (120). A full 11 x 11 slab is 75 studs wide.
ToyWorld.PLOT_SPACING = PlotGrid.SPACING
-- The spawn pad sits on the west porch, north of the Sunseed, inside the Yard View frame.
ToyWorld.SPAWN_TILE_X = 0
ToyWorld.SPAWN_TILE_Y = 1

-- The pivot of plot `index`: unrotated, slab top at world Y = 0.
function ToyWorld.origin(index: number): CFrame
	local x, y, z = PlotGrid.origin(index)
	return CFrame.new(x, y, z)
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

local function checkIndex(index: number)
	if type(index) ~= "number" or index % 1 ~= 0 or index < 1 or index > ToyWorld.MAX_PLOTS then
		error(`ToyWorld: plot index must be a whole number from 1 to {ToyWorld.MAX_PLOTS}, got {tostring(index)}`, 3)
	end
end

-- The attributes of a free plot (Yard Toy Contract 4.2).
local function writeFree(plot: Model)
	plot:SetAttribute("OwnerUserId", 0)
	plot:SetAttribute("OwnerName", "")
	plot:SetAttribute("YardSeed", 0)
	plot:SetAttribute("YardSize", Balance.START_YARD)
	plot:SetAttribute("Layout", "")
	plot:SetAttribute("Rate", 0)
end

-- Sunk into the slab with its top flush, facing east across the yard.
local function makeSpawn(origin: CFrame, plot: Model)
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
end

-- A complete free plot with the starter Base and a Spawn pad, not yet parented.
local function newPlot(index: number): Model
	local origin = ToyWorld.origin(index)
	local plot = Instance.new("Model")
	plot.Name = PlotGrid.plotName(index)
	plot.WorldPivot = origin
	plot:SetAttribute("Index", index)
	writeFree(plot)
	BlueprintBuilder.build(YardBlueprint.base(Balance.START_YARD, YardGen.starter()), origin, plot, { name = "Base" })
	makeSpawn(origin, plot)
	return plot
end

-- Workspace.Glowyard.Plots, made if missing. A new root is parented last, after `first` (if given) is
-- inside it, so a client receives the root and that plot in one piece.
local function plotsFolder(first: number?): Instance
	local root = Workspace:FindFirstChild(ToyWorld.ROOT_NAME)
	if root == nil then
		local folder = Instance.new("Folder")
		folder.Name = ToyWorld.ROOT_NAME
		local plots = Instance.new("Folder")
		plots.Name = ToyWorld.PLOTS_NAME
		plots.Parent = folder
		if first ~= nil then
			newPlot(first).Parent = plots
		end
		folder.Parent = Workspace
		return plots
	end
	local plots = root:FindFirstChild(ToyWorld.PLOTS_NAME)
	if plots == nil then
		local folder = Instance.new("Folder")
		folder.Name = ToyWorld.PLOTS_NAME
		folder.Parent = root
		return folder
	end
	return plots
end

-- Builds Workspace.Glowyard.Plots and Plot1 with the starter Base, so a spawn pad exists before anyone
-- joins. Safe to call more than once: what exists is kept.
function ToyWorld.init()
	plotsFolder(1)
	ToyWorld.plot(1)
end

-- Plot `index` (1 to MAX_PLOTS), built as a free plot on first use. Throws on any other index.
function ToyWorld.plot(index: number): Model
	checkIndex(index)
	local plots = plotsFolder(nil)
	local existing = plots:FindFirstChild(PlotGrid.plotName(index))
	if existing ~= nil and existing:IsA("Model") then
		return existing
	end
	local plot = newPlot(index)
	-- Parented last, so a client receives the finished plot in one piece.
	plot.Parent = plots
	return plot
end

-- The plots that exist now, in index order. Never builds one.
function ToyWorld.plots(): { Model }
	local found: { Model } = {}
	local root = Workspace:FindFirstChild(ToyWorld.ROOT_NAME)
	local plots = root and root:FindFirstChild(ToyWorld.PLOTS_NAME)
	if plots == nil then
		return found
	end
	for index = 1, ToyWorld.MAX_PLOTS do
		local plot = plots:FindFirstChild(PlotGrid.plotName(index))
		if plot ~= nil and plot:IsA("Model") then
			table.insert(found, plot)
		end
	end
	return found
end

-- Replaces the plot's Base with the base of a yard of `size` on `terrain`. Writes no attribute: the
-- caller does that. The origin comes from the plot's Index attribute, the same formula as origin().
function ToyWorld.rebuildBase(plot: Model, size: number, terrain: YardGen.Terrain)
	local origin = ToyWorld.origin(numberAttribute(plot, "Index"))
	local old = plot:FindFirstChild("Base")
	if old ~= nil then
		old:Destroy()
	end
	BlueprintBuilder.build(YardBlueprint.base(size, terrain), origin, plot, { name = "Base" })
end

-- Makes the plot free again: free attributes, and the starter Base if the yard had grown or changed.
function ToyWorld.free(plot: Model)
	local starter = numberAttribute(plot, "YardSize") == Balance.START_YARD and numberAttribute(plot, "YardSeed") == 0
	if not starter then
		ToyWorld.rebuildBase(plot, Balance.START_YARD, YardGen.starter())
	end
	writeFree(plot)
end

-- Reads the plot back; changes nothing.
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
				-- CFrame.Position is BasePart.Position. Read this way, the Lune stand-in in tools/cloud can run it.
				sunseed = item.CFrame.Position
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
		spawn = if spawn and spawn:IsA("BasePart") then xyz(spawn.CFrame.Position) else {},
		sunseed = xyz(sunseed),
	}
end

return ToyWorld
