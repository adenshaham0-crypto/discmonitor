--!strict
-- ShopPanel: the modal that lists every pass and product in Shared.Config.Catalog.
--
-- Responsible for showing what each item does and for asking the server to prompt a purchase
-- (PromptPurchase(kind: "pass" | "product", key: string)). Rules that shape it (Architecture, section 6):
--   * No price is ever written in code. A price shown to the player is fetched for that player with
--     MarketplaceService:GetProductInfoAsync; an item whose Catalog id is 0 shows no price, only that it is
--     coming soon. With every id at 0 the panel must still open and list everything.
--   * Neutral labels: no countdowns, no "last chance", no sale badges. Nothing sold is random.
--   * An owned pass is shown as owned (SessionController.owns), not offered again.
--
-- SKELETON: the contract names this module without signatures; init / open / close / isOpen are the obvious
-- shape for a panel built on Kit.modal.

local ShopPanel = {}

-- Builds the panel, closed. Called once, after every controller's init().
function ShopPanel.init()
	error("not implemented: ShopPanel.init")
end

function ShopPanel.open()
	error("not implemented: ShopPanel.open")
end

function ShopPanel.close()
	error("not implemented: ShopPanel.close")
end

function ShopPanel.isOpen(): boolean
	error("not implemented: ShopPanel.isOpen")
end

return ShopPanel
