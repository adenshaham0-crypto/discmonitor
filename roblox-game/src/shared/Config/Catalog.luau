--!strict
-- Everything that can be bought with Robux. `id = 0` means "not created on Creator Hub yet":
-- the game runs fine with zeros, and docs/PUBLISHING.md explains how to fill them in.

export type PassDef = { key: string, id: number, name: string, price: number, description: string }
export type ProductDef = { key: string, id: number, name: string, price: number, description: string }

local Catalog = {}

Catalog.passes = {} :: { [string]: PassDef }
Catalog.products = {} :: { [string]: ProductDef }

function Catalog.passById(id: number): PassDef?
	if id == 0 then
		return nil
	end
	for _, def in Catalog.passes do
		if def.id == id then
			return def
		end
	end
	return nil
end

function Catalog.productById(id: number): ProductDef?
	if id == 0 then
		return nil
	end
	for _, def in Catalog.products do
		if def.id == id then
			return def
		end
	end
	return nil
end

return Catalog
