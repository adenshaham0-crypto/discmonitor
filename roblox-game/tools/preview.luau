--!strict
-- Renders a Blueprint to a PNG so the code-built world can be inspected without Roblox Studio.
--
--   lune run tools/preview.luau <scene.luau> <out.png> [yaw=35] [pitch=28] [width=1600]
--
-- <scene.luau> (path relative to the project root) must return a Blueprint or a function returning one.
-- Orthographic projection, software z-buffer, flat shading, alpha-blended transparent parts.
-- It is a sanity check of layout, scale and palette, not a preview of Roblox lighting.
local fs = require("@lune/fs")
local process = require("@lune/process")
local serde = require("@lune/serde")

local Blueprint = require("../src/shared/Logic/Blueprint")

type Vec3 = { number }

local scenePath = process.args[1]
local outPath = process.args[2]
if scenePath == nil or outPath == nil then
	print("usage: lune run tools/preview.luau <scene.luau> <out.png> [yaw] [pitch] [width]")
	process.exit(2)
end
local yaw = math.rad(tonumber(process.args[3]) or 35)
local pitch = math.rad(tonumber(process.args[4]) or 28)
local width = math.floor(tonumber(process.args[5]) or 1600)

local sceneModule: any = require("../" .. (string.gsub(scenePath, "%.luau$", "")))
local blueprint: Blueprint.Blueprint = if type(sceneModule) == "function" then sceneModule() else sceneModule

-- Camera basis: `toCamera` points from the scene to the viewer.
local toCamera: Vec3 = { math.sin(yaw) * math.cos(pitch), math.sin(pitch), math.cos(yaw) * math.cos(pitch) }
local right: Vec3 = { math.cos(yaw), 0, -math.sin(yaw) }
local up: Vec3 = { -math.sin(pitch) * math.sin(yaw), math.cos(pitch), -math.sin(pitch) * math.cos(yaw) }
local lightLen = math.sqrt(0.35 ^ 2 + 0.85 ^ 2 + 0.4 ^ 2)
local light: Vec3 = { 0.35 / lightLen, 0.85 / lightLen, 0.4 / lightLen }

local function dot(a: Vec3, b: Vec3): number
	return a[1] * b[1] + a[2] * b[2] + a[3] * b[3]
end

local function unitFaces(shape: string): { { Vec3 } }
	if shape == "Wedge" then
		local a, b, c, d = { -0.5, -0.5, -0.5 }, { 0.5, -0.5, -0.5 }, { 0.5, -0.5, 0.5 }, { -0.5, -0.5, 0.5 }
		local e, f = { -0.5, 0.5, 0.5 }, { 0.5, 0.5, 0.5 }
		return { { a, b, c, d }, { d, c, f, e }, { a, b, f, e }, { a, d, e }, { b, c, f } }
	elseif shape == "Cylinder" then
		local faces: { { Vec3 } } = {}
		local segments = 16
		local capA: { Vec3 }, capB: { Vec3 } = {}, {}
		for i = 0, segments - 1 do
			local t0 = (i / segments) * math.pi * 2
			local t1 = ((i + 1) / segments) * math.pi * 2
			local y0, z0 = math.cos(t0) * 0.5, math.sin(t0) * 0.5
			local y1, z1 = math.cos(t1) * 0.5, math.sin(t1) * 0.5
			table.insert(faces, { { -0.5, y0, z0 }, { 0.5, y0, z0 }, { 0.5, y1, z1 }, { -0.5, y1, z1 } })
			table.insert(capA, { -0.5, y0, z0 })
			table.insert(capB, { 0.5, y0, z0 })
		end
		table.insert(faces, capA)
		table.insert(faces, capB)
		return faces
	end
	local h = 0.5
	return {
		{ { -h, -h, -h }, { h, -h, -h }, { h, h, -h }, { -h, h, -h } },
		{ { -h, -h, h }, { h, -h, h }, { h, h, h }, { -h, h, h } },
		{ { -h, -h, -h }, { -h, -h, h }, { -h, h, h }, { -h, h, -h } },
		{ { h, -h, -h }, { h, -h, h }, { h, h, h }, { h, h, -h } },
		{ { -h, h, -h }, { h, h, -h }, { h, h, h }, { -h, h, h } },
		{ { -h, -h, -h }, { h, -h, -h }, { h, -h, h }, { -h, -h, h } },
	}
end

-- A convex polygon in camera space: flat list x1, y1, d1, x2, y2, d2, ... plus its shaded colour.
type Poly = { verts: { number }, r: number, g: number, b: number, alpha: number, depth: number }
type Ball = { x: number, y: number, d: number, radius: number, color: Vec3, alpha: number, glow: boolean }

local opaque: { Poly } = {}
local translucent: { Poly } = {}
local balls: { Ball } = {}
local minX, maxX, minY, maxY = math.huge, -math.huge, math.huge, -math.huge

local function track(x: number, y: number)
	minX, maxX = math.min(minX, x), math.max(maxX, x)
	minY, maxY = math.min(minY, y), math.max(maxY, y)
end

local faceCache: { [string]: { { Vec3 } } } = {}

for _, spec in blueprint.parts do
	local alpha = 1 - (spec.transparency or 0)
	local glow = spec.material == "Neon"
	if alpha <= 0.02 then
		continue
	end
	if spec.shape == "Ball" then
		local x, y = dot(spec.pos, right), dot(spec.pos, up)
		local radius = spec.size[1] / 2
		track(x - radius, y - radius)
		track(x + radius, y + radius)
		table.insert(
			balls,
			{
				x = x,
				y = y,
				d = dot(spec.pos, toCamera),
				radius = radius,
				color = spec.color,
				alpha = alpha,
				glow = glow,
			}
		)
		continue
	end

	local m = Blueprint.rotationMatrix(spec.rot)
	local cached = faceCache[spec.shape]
	if cached == nil then
		cached = unitFaces(spec.shape)
		faceCache[spec.shape] = cached
	end
	for _, unitFace in cached do
		local world: { Vec3 } = {}
		local cx, cy, cz = 0, 0, 0
		for _, v in unitFace do
			local lx, ly, lz = v[1] * spec.size[1], v[2] * spec.size[2], v[3] * spec.size[3]
			local p = {
				spec.pos[1] + m[1] * lx + m[2] * ly + m[3] * lz,
				spec.pos[2] + m[4] * lx + m[5] * ly + m[6] * lz,
				spec.pos[3] + m[7] * lx + m[8] * ly + m[9] * lz,
			}
			table.insert(world, p)
			cx += p[1]
			cy += p[2]
			cz += p[3]
		end
		local n = #world
		local centroid = { cx / n, cy / n, cz / n }
		-- Face normal from the first three vertices, flipped to point away from the part centre.
		local a, b, c = world[1], world[2], world[3]
		local ux, uy, uz = b[1] - a[1], b[2] - a[2], b[3] - a[3]
		local vx, vy, vz = c[1] - a[1], c[2] - a[2], c[3] - a[3]
		local normal = { uy * vz - uz * vy, uz * vx - ux * vz, ux * vy - uy * vx }
		local length = math.sqrt(dot(normal, normal))
		if length < 1e-9 then
			continue
		end
		normal = { normal[1] / length, normal[2] / length, normal[3] / length }
		local outward = { centroid[1] - spec.pos[1], centroid[2] - spec.pos[2], centroid[3] - spec.pos[3] }
		if dot(normal, outward) < 0 then
			normal = { -normal[1], -normal[2], -normal[3] }
		end
		if dot(normal, toCamera) <= 0.001 then
			continue -- back face
		end
		local verts: { number } = {}
		for _, p in world do
			local x, y = dot(p, right), dot(p, up)
			track(x, y)
			table.insert(verts, x)
			table.insert(verts, y)
			table.insert(verts, dot(p, toCamera))
		end
		local brightness = if glow then 1.08 else 0.48 + 0.52 * math.max(0, dot(normal, light))
		local poly: Poly = {
			verts = verts,
			r = math.clamp(spec.color[1] * brightness, 0, 255),
			g = math.clamp(spec.color[2] * brightness, 0, 255),
			b = math.clamp(spec.color[3] * brightness, 0, 255),
			alpha = alpha,
			depth = dot(centroid, toCamera),
		}
		table.insert(if alpha >= 0.98 then opaque else translucent, poly)
	end
end

if minX == math.huge then
	minX, maxX, minY, maxY = 0, 1, 0, 1
end
local margin = 24
local scale = (width - margin * 2) / math.max(maxX - minX, 1e-6)
local height = math.ceil((maxY - minY) * scale + margin * 2)

local pixels = buffer.create(width * height * 3)
local depthBuffer = buffer.create(width * height * 4)
for i = 0, width * height - 1 do
	buffer.writeu8(pixels, i * 3, 16)
	buffer.writeu8(pixels, i * 3 + 1, 19)
	buffer.writeu8(pixels, i * 3 + 2, 28)
	buffer.writef32(depthBuffer, i * 4, -1e30)
end

local function plot(px: number, py: number, d: number, r: number, g: number, b: number, alpha: number, write: boolean)
	local index = py * width + px
	if d <= buffer.readf32(depthBuffer, index * 4) then
		return
	end
	local o = index * 3
	if alpha >= 0.98 then
		buffer.writeu8(pixels, o, math.floor(r))
		buffer.writeu8(pixels, o + 1, math.floor(g))
		buffer.writeu8(pixels, o + 2, math.floor(b))
	else
		local inv = 1 - alpha
		buffer.writeu8(pixels, o, math.floor(buffer.readu8(pixels, o) * inv + r * alpha))
		buffer.writeu8(pixels, o + 1, math.floor(buffer.readu8(pixels, o + 1) * inv + g * alpha))
		buffer.writeu8(pixels, o + 2, math.floor(buffer.readu8(pixels, o + 2) * inv + b * alpha))
	end
	if write then
		buffer.writef32(depthBuffer, index * 4, d)
	end
end

local function toScreen(x: number, y: number): (number, number)
	return (x - minX) * scale + margin, (maxY - y) * scale + margin
end

local function fillTriangle(
	x1: number,
	y1: number,
	d1: number,
	x2: number,
	y2: number,
	d2: number,
	x3: number,
	y3: number,
	d3: number,
	poly: Poly,
	write: boolean
)
	local area = (x2 - x1) * (y3 - y1) - (x3 - x1) * (y2 - y1)
	if math.abs(area) < 1e-9 then
		return
	end
	local loX = math.max(0, math.floor(math.min(x1, x2, x3)))
	local hiX = math.min(width - 1, math.ceil(math.max(x1, x2, x3)))
	local loY = math.max(0, math.floor(math.min(y1, y2, y3)))
	local hiY = math.min(height - 1, math.ceil(math.max(y1, y2, y3)))
	local r, g, b, alpha = poly.r, poly.g, poly.b, poly.alpha
	for py = loY, hiY do
		local sy = py + 0.5
		for px = loX, hiX do
			local sx = px + 0.5
			local w1 = ((x2 - sx) * (y3 - sy) - (x3 - sx) * (y2 - sy)) / area
			local w2 = ((x3 - sx) * (y1 - sy) - (x1 - sx) * (y3 - sy)) / area
			local w3 = 1 - w1 - w2
			if w1 >= -1e-4 and w2 >= -1e-4 and w3 >= -1e-4 then
				plot(px, py, w1 * d1 + w2 * d2 + w3 * d3, r, g, b, alpha, write)
			end
		end
	end
end

local function fillPoly(poly: Poly, write: boolean)
	local v = poly.verts
	local x1, y1 = toScreen(v[1], v[2])
	for i = 4, #v - 5, 3 do
		local x2, y2 = toScreen(v[i], v[i + 1])
		local x3, y3 = toScreen(v[i + 3], v[i + 4])
		fillTriangle(x1, y1, v[3], x2, y2, v[i + 2], x3, y3, v[i + 5], poly, write)
	end
end

local function fillBall(ball: Ball, write: boolean)
	local cx, cy = toScreen(ball.x, ball.y)
	local radius = ball.radius * scale
	local lightX, lightY, lightD = dot(light, right), dot(light, up), dot(light, toCamera)
	for py = math.max(0, math.floor(cy - radius)), math.min(height - 1, math.ceil(cy + radius)) do
		for px = math.max(0, math.floor(cx - radius)), math.min(width - 1, math.ceil(cx + radius)) do
			local dx, dy = (px + 0.5 - cx) / radius, (cy - (py + 0.5)) / radius
			local rr = dx * dx + dy * dy
			if rr <= 1 then
				local dz = math.sqrt(1 - rr)
				local brightness = if ball.glow
					then 1.08
					else 0.48 + 0.52 * math.max(0, dx * lightX + dy * lightY + dz * lightD)
				plot(
					px,
					py,
					ball.d + dz * ball.radius,
					math.clamp(ball.color[1] * brightness, 0, 255),
					math.clamp(ball.color[2] * brightness, 0, 255),
					math.clamp(ball.color[3] * brightness, 0, 255),
					ball.alpha,
					write
				)
			end
		end
	end
end

for _, poly in opaque do
	fillPoly(poly, true)
end
for _, ball in balls do
	if ball.alpha >= 0.98 then
		fillBall(ball, true)
	end
end
-- Translucent geometry: far to near, depth-tested against opaque geometry but not written.
table.sort(translucent, function(a, b)
	return a.depth < b.depth
end)
for _, poly in translucent do
	fillPoly(poly, false)
end
for _, ball in balls do
	if ball.alpha < 0.98 then
		fillBall(ball, false)
	end
end

-- Minimal PNG encoder (8-bit RGB, no filtering).
local crcTable: { number } = {}
for n = 0, 255 do
	local c = n
	for _ = 1, 8 do
		c = if bit32.band(c, 1) == 1 then bit32.bxor(0xEDB88320, bit32.rshift(c, 1)) else bit32.rshift(c, 1)
	end
	crcTable[n] = c
end

local function crc32(data: string): number
	local c = 0xFFFFFFFF
	for i = 1, #data do
		c = bit32.bxor(crcTable[bit32.band(bit32.bxor(c, string.byte(data, i)), 0xFF)], bit32.rshift(c, 8))
	end
	return bit32.bxor(c, 0xFFFFFFFF)
end

local function chunk(kind: string, data: string): string
	return string.pack(">I4", #data) .. kind .. data .. string.pack(">I4", crc32(kind .. data))
end

local stride = width * 3 + 1
local raw = buffer.create(stride * height)
for y = 0, height - 1 do
	buffer.writeu8(raw, y * stride, 0)
	buffer.copy(raw, y * stride + 1, pixels, y * width * 3, width * 3)
end
local png = "\137PNG\r\n\26\n"
	.. chunk("IHDR", string.pack(">I4I4BBBBB", width, height, 8, 2, 0, 0, 0))
	.. chunk("IDAT", serde.compress("zlib", buffer.tostring(raw)))
	.. chunk("IEND", "")
fs.writeFile(outPath, png)
print(`wrote {outPath}: {#blueprint.parts} parts, {width}x{height}`)
