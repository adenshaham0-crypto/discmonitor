--!strict
-- Blueprint: a plain-data description of world geometry made only of primitive parts.
--
-- Every piece of scenery in this game is produced by a pure generator that returns a Blueprint.
-- That keeps world generation deterministic and unit-testable off-platform, lets tools/preview.luau
-- render the world to an image without Roblox Studio, and keeps the Roblox-facing code
-- (Shared.World.BlueprintBuilder) down to "turn each PartSpec into a Part".
--
-- Conventions (identical to Roblox so the builder is a 1:1 mapping):
--   * size/pos are studs {x, y, z}; pos is the part centre relative to the blueprint origin.
--   * rot is BasePart.Orientation in degrees {x, y, z} (applied Y, then X, then Z).
--   * color is {r, g, b} with components 0..255.
--   * Cylinder: the axis runs along local X (size.x = length, size.y = size.z = diameter).
--   * Wedge: the tall vertical face is at local +Z, the slope runs down towards local -Z.

local Blueprint = {}
Blueprint.__index = Blueprint

export type Vec3 = { number }
export type Shape = "Block" | "Ball" | "Cylinder" | "Wedge"
export type LightSpec = { range: number, brightness: number, color: Vec3? }

export type Options = {
	rot: Vec3?,
	material: string?,
	transparency: number?,
	collide: boolean?,
	shadow: boolean?,
	name: string?,
	tags: { string }?,
	light: LightSpec?,
}

export type PartSpec = {
	shape: Shape,
	size: Vec3,
	pos: Vec3,
	color: Vec3,
	rot: Vec3?,
	material: string?, -- Enum.Material item name; nil means SmoothPlastic
	transparency: number?,
	collide: boolean?, -- nil means true
	shadow: boolean?, -- nil means true
	name: string?,
	tags: { string }?, -- CollectionService tags
	light: LightSpec?, -- adds a PointLight
}

export type Blueprint = typeof(setmetatable({} :: { parts: { PartSpec } }, Blueprint))

-- The only materials generators may use; BlueprintBuilder indexes Enum.Material with these names.
Blueprint.MATERIALS = {
	SmoothPlastic = true,
	Plastic = true,
	Neon = true,
	Glass = true,
	Metal = true,
	Wood = true,
	WoodPlanks = true,
	Slate = true,
	Concrete = true,
	Sand = true,
	Grass = true,
	Ice = true,
	Marble = true,
	Granite = true,
	Brick = true,
	Cobblestone = true,
	Foil = true,
	Fabric = true,
	ForceField = true,
} :: { [string]: boolean }

local SHAPES: { [string]: boolean } = { Block = true, Ball = true, Cylinder = true, Wedge = true }

function Blueprint.new(): Blueprint
	return setmetatable({ parts = {} }, Blueprint)
end

function Blueprint.add(self: Blueprint, spec: PartSpec): PartSpec
	table.insert(self.parts, spec)
	return spec
end

local function make(shape: Shape, size: Vec3, pos: Vec3, color: Vec3, options: Options?): PartSpec
	local spec: PartSpec = {
		shape = shape,
		size = { size[1], size[2], size[3] },
		pos = { pos[1], pos[2], pos[3] },
		color = { color[1], color[2], color[3] },
	}
	if options then
		if options.rot then
			spec.rot = { options.rot[1], options.rot[2], options.rot[3] }
		end
		spec.material = options.material
		spec.transparency = options.transparency
		spec.collide = options.collide
		spec.shadow = options.shadow
		spec.name = options.name
		spec.tags = options.tags
		spec.light = options.light
	end
	return spec
end

function Blueprint.block(self: Blueprint, size: Vec3, pos: Vec3, color: Vec3, options: Options?): PartSpec
	return self:add(make("Block", size, pos, color, options))
end

function Blueprint.ball(self: Blueprint, diameter: number, pos: Vec3, color: Vec3, options: Options?): PartSpec
	return self:add(make("Ball", { diameter, diameter, diameter }, pos, color, options))
end

-- A cylinder standing upright (axis along world Y) unless options.rot is given, in which case the
-- raw Roblox convention applies (axis along local X) and `rot` is used as-is.
function Blueprint.cylinder(
	self: Blueprint,
	diameter: number,
	length: number,
	pos: Vec3,
	color: Vec3,
	options: Options?
): PartSpec
	local spec = make("Cylinder", { length, diameter, diameter }, pos, color, options)
	if spec.rot == nil then
		spec.rot = { 0, 0, 90 }
	end
	return self:add(spec)
end

function Blueprint.wedge(self: Blueprint, size: Vec3, pos: Vec3, color: Vec3, options: Options?): PartSpec
	return self:add(make("Wedge", size, pos, color, options))
end

local function rotateY(x: number, z: number, degrees: number): (number, number)
	local r = math.rad(degrees)
	local c, s = math.cos(r), math.sin(r)
	return x * c + z * s, -x * s + z * c
end

-- Copies every part of `other` into this blueprint, rotated `yawDegrees` about the Y axis and then
-- moved by `offset`. Yaw-only keeps this exact: Orientation is applied Y first, so yaws simply add.
function Blueprint.merge(self: Blueprint, other: Blueprint, offset: Vec3?, yawDegrees: number?): Blueprint
	local yaw = yawDegrees or 0
	local ox, oy, oz = 0, 0, 0
	if offset then
		ox, oy, oz = offset[1], offset[2], offset[3]
	end
	for _, source in other.parts do
		local x, z = rotateY(source.pos[1], source.pos[3], yaw)
		local rot = source.rot
		local copy: PartSpec = {
			shape = source.shape,
			size = { source.size[1], source.size[2], source.size[3] },
			pos = { x + ox, source.pos[2] + oy, z + oz },
			color = { source.color[1], source.color[2], source.color[3] },
			material = source.material,
			transparency = source.transparency,
			collide = source.collide,
			shadow = source.shadow,
			name = source.name,
			tags = if source.tags then table.clone(source.tags) else nil,
			light = if source.light then table.clone(source.light) else nil,
		}
		if rot ~= nil or yaw ~= 0 then
			local rx, ry, rz = 0, 0, 0
			if rot then
				rx, ry, rz = rot[1], rot[2], rot[3]
			end
			copy.rot = { rx, ry + yaw, rz }
		end
		table.insert(self.parts, copy)
	end
	return self
end

function Blueprint.count(self: Blueprint): number
	return #self.parts
end

-- Rotation matrix rows for a Roblox Orientation (degrees): R = Ry * Rx * Rz.
function Blueprint.rotationMatrix(rot: Vec3?): { number }
	if rot == nil then
		return { 1, 0, 0, 0, 1, 0, 0, 0, 1 }
	end
	local x, y, z = math.rad(rot[1]), math.rad(rot[2]), math.rad(rot[3])
	local cx, sx = math.cos(x), math.sin(x)
	local cy, sy = math.cos(y), math.sin(y)
	local cz, sz = math.cos(z), math.sin(z)
	return {
		cy * cz + sy * sx * sz,
		-cy * sz + sy * sx * cz,
		sy * cx,
		cx * sz,
		cx * cz,
		-sx,
		-sy * cz + cy * sx * sz,
		sy * sz + cy * sx * cz,
		cy * cx,
	}
end

-- Axis-aligned bounds of the whole blueprint: (min, max). Each part is bounded by its rotated box.
function Blueprint.bounds(self: Blueprint): (Vec3, Vec3)
	if #self.parts == 0 then
		return { 0, 0, 0 }, { 0, 0, 0 }
	end
	local lo: { number } = { math.huge, math.huge, math.huge }
	local hi: { number } = { -math.huge, -math.huge, -math.huge }
	for _, spec in self.parts do
		local m = Blueprint.rotationMatrix(spec.rot)
		local hx, hy, hz = spec.size[1] / 2, spec.size[2] / 2, spec.size[3] / 2
		for axis = 1, 3 do
			local row = (axis - 1) * 3
			local extent = math.abs(m[row + 1]) * hx + math.abs(m[row + 2]) * hy + math.abs(m[row + 3]) * hz
			lo[axis] = math.min(lo[axis], spec.pos[axis] - extent)
			hi[axis] = math.max(hi[axis], spec.pos[axis] + extent)
		end
	end
	return lo, hi
end

local function finite(n: any): boolean
	return type(n) == "number" and n == n and n ~= math.huge and n ~= -math.huge
end

local function vec3Ok(v: any): boolean
	return type(v) == "table" and #v == 3 and finite(v[1]) and finite(v[2]) and finite(v[3])
end

-- Returns a list of human-readable problems (empty when the blueprint is safe to build).
-- Generators' specs assert this is empty so a bad table entry is caught off-platform.
function Blueprint.validate(self: Blueprint): { string }
	local problems: { string } = {}
	for index, spec in self.parts do
		local where = `part #{index}{if spec.name then ` ({spec.name})` else ""}`
		if not SHAPES[spec.shape] then
			table.insert(problems, `{where}: unknown shape {tostring(spec.shape)}`)
		end
		if not vec3Ok(spec.size) then
			table.insert(problems, `{where}: size must be three finite numbers`)
		else
			for axis = 1, 3 do
				if spec.size[axis] < 0.05 or spec.size[axis] > 2048 then
					table.insert(problems, `{where}: size component {spec.size[axis]} outside 0.05..2048`)
				end
			end
		end
		if not vec3Ok(spec.pos) then
			table.insert(problems, `{where}: pos must be three finite numbers`)
		end
		if spec.rot ~= nil and not vec3Ok(spec.rot) then
			table.insert(problems, `{where}: rot must be three finite numbers`)
		end
		if not vec3Ok(spec.color) then
			table.insert(problems, `{where}: color must be three finite numbers`)
		else
			for channel = 1, 3 do
				if spec.color[channel] < 0 or spec.color[channel] > 255 then
					table.insert(problems, `{where}: color component {spec.color[channel]} outside 0..255`)
				end
			end
		end
		if spec.material ~= nil and not Blueprint.MATERIALS[spec.material] then
			table.insert(problems, `{where}: material {spec.material} is not in Blueprint.MATERIALS`)
		end
		if
			spec.transparency ~= nil
			and (not finite(spec.transparency) or spec.transparency < 0 or spec.transparency > 1)
		then
			table.insert(problems, `{where}: transparency must be within 0..1`)
		end
		local light = spec.light
		if light ~= nil then
			if not finite(light.range) or light.range <= 0 or light.range > 60 then
				table.insert(problems, `{where}: light.range must be within 0..60`)
			end
			if not finite(light.brightness) or light.brightness < 0 then
				table.insert(problems, `{where}: light.brightness must be >= 0`)
			end
			if light.color ~= nil and not vec3Ok(light.color) then
				table.insert(problems, `{where}: light.color must be three finite numbers`)
			end
		end
	end
	return problems
end

return Blueprint
