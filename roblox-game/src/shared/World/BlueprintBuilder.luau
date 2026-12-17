--!strict
-- Turns a pure Blueprint (Shared.Logic.Blueprint) into anchored Parts. This is the only place
-- in the game that creates parts, so every visual rule lives here once. Client controllers may attach
-- effects (PointLight, ParticleEmitter, Beam, Attachment) to parts it built, and may set local-only
-- LocalTransparencyModifier and Color on server Base parts; they never create, delete or move a server part.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Blueprint = require(ReplicatedStorage.Shared.Logic.Blueprint)

local BlueprintBuilder = {}

export type BuildOptions = {
	name: string?,
	-- Yield to the scheduler every `yieldEvery` parts so a very large build cannot stall a frame.
	yieldEvery: number?,
}

local SHAPE_TO_PART_TYPE: { [string]: Enum.PartType } = {
	Block = Enum.PartType.Block,
	Ball = Enum.PartType.Ball,
	Cylinder = Enum.PartType.Cylinder,
	Wedge = Enum.PartType.Wedge,
}

local function toColor(c: Blueprint.Vec3): Color3
	return Color3.fromRGB(math.round(c[1]), math.round(c[2]), math.round(c[3]))
end

local function resolveMaterial(name: string?): Enum.Material
	if name == nil then
		return Enum.Material.SmoothPlastic
	end
	-- Blueprint.validate guarantees the name is in Blueprint.MATERIALS; fall back rather than
	-- error so one bad table entry can never break world generation on a live server.
	local ok, material = pcall(function(): Enum.Material
		return (Enum.Material :: any)[name]
	end)
	if ok and material then
		return material
	end
	warn(`[BlueprintBuilder] unknown material "{name}", using SmoothPlastic`)
	return Enum.Material.SmoothPlastic
end

function BlueprintBuilder.createPart(spec: Blueprint.PartSpec, origin: CFrame): Part
	local part = Instance.new("Part")
	part.Name = spec.name or spec.shape
	part.Shape = SHAPE_TO_PART_TYPE[spec.shape] or Enum.PartType.Block
	part.Size = Vector3.new(spec.size[1], spec.size[2], spec.size[3])
	part.Anchored = true
	part.CanCollide = spec.collide ~= false
	part.CanTouch = false
	part.CanQuery = spec.collide ~= false
	part.CastShadow = spec.shadow ~= false
	part.Material = resolveMaterial(spec.material)
	part.Color = toColor(spec.color)
	part.Transparency = spec.transparency or 0
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth

	local rotation = CFrame.identity
	local rot = spec.rot
	if rot then
		rotation = CFrame.fromOrientation(math.rad(rot[1]), math.rad(rot[2]), math.rad(rot[3]))
	end
	part.CFrame = origin * CFrame.new(spec.pos[1], spec.pos[2], spec.pos[3]) * rotation

	local light = spec.light
	if light then
		local pointLight = Instance.new("PointLight")
		pointLight.Range = light.range
		pointLight.Brightness = light.brightness
		pointLight.Color = if light.color then toColor(light.color) else part.Color
		pointLight.Shadows = false
		pointLight.Parent = part
	end

	if spec.tags then
		for _, tag in spec.tags do
			CollectionService:AddTag(part, tag)
		end
	end
	return part
end

-- Builds every part of `blueprint` under a new Model placed at `origin` and parents the model last,
-- so clients receive the finished model instead of a stream of property changes.
function BlueprintBuilder.build(
	blueprint: Blueprint.Blueprint,
	origin: CFrame,
	parent: Instance,
	options: BuildOptions?
): Model
	local model = Instance.new("Model")
	model.Name = if options and options.name then options.name else "Blueprint"
	local yieldEvery = if options and options.yieldEvery then options.yieldEvery else 0

	for index, spec in blueprint.parts do
		local part = BlueprintBuilder.createPart(spec, origin)
		part.Parent = model
		if yieldEvery > 0 and index % yieldEvery == 0 then
			task.wait()
		end
	end

	model.Parent = parent
	return model
end

return BlueprintBuilder
