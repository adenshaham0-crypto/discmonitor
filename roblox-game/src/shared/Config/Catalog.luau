--!strict
-- Everything that can be bought with Robux, as listed in vault/02 Design/Monetization.md.
--
-- `id = 0` means "not created on Creator Hub yet". The game runs fully with zeros: the shop lists the item
-- without a price and MonetizationService answers a prompt with "not available yet" (or grants directly in
-- Studio, so the effect can be tested). vault/05 Launch/Publishing Checklist.md says how to fill the ids in.
--
-- `price` is only the suggested price to enter on Creator Hub. It is never shown to a player: regional
-- pricing, price tests and subscriber discounts change what each player pays, so the shop fetches the live
-- price on the client. For the same reason no description mentions a price.
--
-- What each item does is not decided here: passes act through Shared.Logic.Entitlements, products through
-- Server.Services.StoreService. tests/specs/Catalog.spec.luau checks the numbers quoted in the descriptions
-- against Shared.Config.Balance, so the text cannot drift from what the game grants.

export type PassDef = { key: string, id: number, name: string, price: number, description: string }
export type ProductDef = { key: string, id: number, name: string, price: number, description: string }

local Catalog = {}

Catalog.passes = {
	double_glow = {
		key = "double_glow",
		id = 0,
		name = "Double Glow",
		price = 249,
		description = "All Glow you earn is doubled, in your yard and in the Lantern while you are away.",
	},
	long_lantern = {
		key = "long_lantern",
		id = 0,
		name = "Long Night Lantern",
		price = 149,
		description = "The Lantern keeps 24 hours of Glow while you are away, instead of 8.",
	},
	spectrum_pack = {
		key = "spectrum_pack",
		id = 0,
		name = "Spectrum Pack",
		price = 129,
		description = "12 beam palettes, 6 crystal glow styles and yard trim colours. Cosmetic only.",
	},
	blueprint_book = {
		key = "blueprint_book",
		id = 0,
		name = "Blueprint Book",
		price = 99,
		description = "Save 6 yard layouts and swap between them in one tap. Everyone has 1 slot for free.",
	},
} :: { [string]: PassDef }

Catalog.products = {
	starter_kit = {
		key = "starter_kit",
		id = 0,
		name = "Starter Kit",
		price = 79,
		description = "Once per account. 3 mirrors and 1 lens that come back after every Sunrise, plus 5,000 Glow. "
			.. "They count toward your yard's normal piece limits, so the lens arrives when your yard can hold one.",
	},
	light_beacon = {
		key = "light_beacon",
		id = 0,
		name = "Light the Beacon",
		price = 59,
		description = "A 10 minute Aurora that doubles Glow for every player on this server, announced with "
			.. "your display name. Auroras queue up, to at most 60 minutes.",
	},
	skip_15m = {
		key = "skip_15m",
		id = 0,
		name = "Time Skip 15 min",
		price = 10,
		description = "15 minutes of Glow at your yard's own rate, added at once. The shop shows the exact amount first.",
	},
	skip_1h = {
		key = "skip_1h",
		id = 0,
		name = "Time Skip 1 hour",
		price = 39,
		description = "1 hour of Glow at your yard's own rate, added at once. The shop shows the exact amount first.",
	},
	skip_8h = {
		key = "skip_8h",
		id = 0,
		name = "Time Skip 8 hours",
		price = 149,
		description = "8 hours of Glow at your yard's own rate, added at once. The shop shows the exact amount first.",
	},
} :: { [string]: ProductDef }

-- The order a shop lists them in (a dictionary has none).
Catalog.passOrder = { "double_glow", "long_lantern", "spectrum_pack", "blueprint_book" }
Catalog.productOrder = { "starter_kit", "light_beacon", "skip_15m", "skip_1h", "skip_8h" }

-- An id of 0 belongs to no item, even though every unconfigured item carries it.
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
