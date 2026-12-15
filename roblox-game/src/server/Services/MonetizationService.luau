--!strict
-- MonetizationService: game passes, developer products, receipts and per-player policy.
--
-- Responsible for everything that touches MarketplaceService and PolicyService on the server: the live
-- per-player pass cache, ProcessReceipt with the idempotency ledger, the purchase prompts, and what the
-- platform allows each player to be shown. It knows nothing about what a pass or product does in this game;
-- StoreService registers that on top.
--
-- Rules that shape the code (Architecture, section 6):
--   * Pass ownership is never persisted. It is read live on join (UserOwnsGamePassAsync) and on
--     PromptGamePassPurchaseFinished, and forgotten when the player leaves, so a free trial, a refund or a
--     purchase made outside the game all come out right on the next join. `profile.passGrants` holds only
--     Studio test grants and support grants.
--   * ProcessReceipt answers PurchaseGranted only when the grant is in the DataStore. The order is: wait for
--     the player's session-locked profile; if the purchase id is already in `profile.receipts` and saved, it
--     was granted before; otherwise run the product's handler, add the id to the ledger in the same breath,
--     save, and answer by the result of that save. Everything else is NotProcessedYet, which makes Roblox
--     deliver the receipt again on the player's next purchase or next join (it never retries on a timer).
--   * Every Catalog id may be 0 ("not created yet"). In Studio a prompt for such an item grants directly so
--     effects can be tested; on live servers it tells the player through the Toast remote that the item is not
--     available yet.

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local PolicyService = game:GetService("PolicyService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")

local Catalog = require(ReplicatedStorage.Shared.Config.Catalog)
local Net = require(ReplicatedStorage.Shared.Net.Net)
local Signal = require(ReplicatedStorage.Shared.Util.Signal)
local TableUtil = require(ReplicatedStorage.Shared.Util.TableUtil)
local ReceiptLedger = require(ServerScriptService.Server.Logic.ReceiptLedger)
local DataService = require(ServerScriptService.Server.Services.DataService)

export type Policy = { paidRandomItemsRestricted: boolean, adsAllowed: boolean, externalLinksAllowed: boolean }
-- `data` is the player's live profile. Return true once the grant has been applied to it, false to leave
-- the purchase unprocessed (Roblox delivers it again later). A handler may yield before it starts changing
-- anything, for instance to wait for the player's session. From its first change until it returns it must
-- not yield: the purchase id is recorded right after, and a save that slipped in between would store the
-- grant without the record that stops it from being granted again.
export type ProductHandler = (player: Player, data: { [string]: any }) -> boolean

-- A receipt can arrive the moment a player joins, before their profile is in. Longer than a load can take.
local PROFILE_WAIT_SECONDS = 90

local OWNERSHIP_ATTEMPTS = 3
local OWNERSHIP_RETRY_SECONDS = 2
-- An ownership check that could not be answered at join is asked again in the background.
local OWNERSHIP_RECHECK_SECONDS = 60
local OWNERSHIP_RECHECKS = 5

local POLICY_ATTEMPTS = 3
local POLICY_RETRY_SECONDS = 3

-- The answer until Roblox has given one, and whenever it cannot: assume nothing is allowed.
local RESTRICTED = table.freeze({
	paidRandomItemsRestricted = true,
	adsAllowed = false,
	externalLinksAllowed = false,
}) :: Policy

local MonetizationService = {}

-- fire(player, passKey) for every owned pass when the player's cache is filled, and again on a new purchase.
MonetizationService.onPassOwned = Signal.new() :: Signal.Signal<Player, string>

local isStudio = false
local started = false

-- [player][passKey] = true. Present only once loadPlayerAsync has run for the player.
local owned: { [Player]: { [string]: boolean } } = {}
-- Passes whose purchase prompt succeeded this visit. Kept apart from `owned` so that a purchase which
-- finishes while loadPlayerAsync is still asking Roblox is not lost.
local boughtThisVisit: { [Player]: { [string]: boolean } } = {}
local policies: { [Player]: Policy } = {}
local handlers: { [string]: ProductHandler } = {}
-- Purchase ids that are in the ledger in memory but not yet confirmed in the DataStore.
local unsaved: { [Player]: { [string]: boolean? } } = {}
-- Receipts being worked on right now. Roblox calls again for a purchase that is still unresolved whenever
-- the player buys something else, and two runs of one receipt must not both reach the handler.
local inFlight: { [string]: boolean } = {}

local function toast(player: Player, text: string, kind: string)
	Net.fireClient(player, "Toast", text, kind)
end

local function isDictionary(value: any): boolean
	if type(value) ~= "table" then
		return false
	end
	for key in value do
		if type(key) ~= "string" then
			return false
		end
	end
	return true
end

-- Passes -------------------------------------------------------------------------------------------

local function markOwned(player: Player, key: string)
	local cache = owned[player]
	if cache == nil or cache[key] then
		return
	end
	cache[key] = true
	MonetizationService.onPassOwned:fire(player, key)
end

-- (true, owns) when Roblox answered, (false, false) when it could not.
local function queryOwnership(userId: number, passId: number): (boolean, boolean)
	for try = 1, OWNERSHIP_ATTEMPTS do
		local ok, result = pcall(function(): boolean
			return MarketplaceService:UserOwnsGamePassAsync(userId, passId)
		end)
		if ok then
			return true, result == true
		end
		if try < OWNERSHIP_ATTEMPTS then
			task.wait(OWNERSHIP_RETRY_SECONDS * try)
		else
			warn(`[MonetizationService] ownership of pass {passId} could not be read: {tostring(result)}`)
		end
	end
	return false, false
end

-- A paying player must not go a whole visit without their pass because Roblox was slow when they joined.
local function recheckLater(player: Player, def: Catalog.PassDef, triesLeft: number)
	task.delay(OWNERSHIP_RECHECK_SECONDS, function()
		local cache = owned[player]
		if player.Parent == nil or cache == nil or cache[def.key] then
			return
		end
		local answered, has = queryOwnership(player.UserId, def.id)
		if answered then
			if has then
				markOwned(player, def.key)
			end
		elseif triesLeft > 1 then
			recheckLater(player, def, triesLeft - 1)
		end
	end)
end

local function onPassPromptFinished(player: Player, passId: number, wasPurchased: boolean)
	-- Also true when a free trial starts. That is fine here: nothing a pass gives is ever saved, and the
	-- cache does not outlive the visit.
	if wasPurchased ~= true then
		return
	end
	local def = Catalog.passById(passId)
	if def == nil then
		return
	end
	local bought = boughtThisVisit[player]
	if bought == nil then
		bought = {}
		boughtThisVisit[player] = bought
	end
	bought[def.key] = true
	markOwned(player, def.key)
end

-- Policy -------------------------------------------------------------------------------------------

local function resolvePolicy(player: Player)
	for try = 1, POLICY_ATTEMPTS do
		local ok, info = pcall(function(): { [string]: any }
			return PolicyService:GetPolicyInfoForPlayerAsync(player)
		end)
		if player.Parent == nil then
			return
		end
		if ok and type(info) == "table" then
			-- AllowedExternalLinkReferences is a legacy field that is always empty today, so links stay off.
			local links = info.AllowedExternalLinkReferences
			policies[player] = {
				paidRandomItemsRestricted = info.ArePaidRandomItemsRestricted ~= false,
				adsAllowed = info.AreAdsAllowed == true,
				externalLinksAllowed = type(links) == "table" and #links > 0,
			}
			return
		end
		if try < POLICY_ATTEMPTS then
			task.wait(POLICY_RETRY_SECONDS * try)
		else
			warn(
				`[MonetizationService] policy for user {player.UserId} could not be read; `
					.. `keeping the most restrictive answer: {tostring(info)}`
			)
		end
	end
end

-- Receipts -----------------------------------------------------------------------------------------

-- Yields until the player's profile is loaded, they leave, or PROFILE_WAIT_SECONDS pass.
local function waitForProfile(player: Player): { [string]: any }?
	local data = DataService.get(player)
	if data ~= nil or player.Parent == nil then
		return data
	end

	local thread = coroutine.running()
	local woken = false
	local timedOut = false
	local function wake()
		if not woken then
			woken = true
			if coroutine.status(thread) == "suspended" then
				task.spawn(thread)
			end
		end
	end
	local loaded = DataService.onLoaded:connect(function(who: Player)
		if who == player then
			wake()
		end
	end)
	local removing = Players.PlayerRemoving:Connect(function(who: Player)
		if who == player then
			wake()
		end
	end)
	local timer = task.delay(PROFILE_WAIT_SECONDS, function()
		timedOut = true
		wake()
	end)
	coroutine.yield()
	loaded:disconnect()
	removing:Disconnect()
	-- Woken by the timer, it is the timer's own thread that is running us: cancelling it would throw.
	if not timedOut then
		task.cancel(timer)
	end
	return DataService.get(player)
end

-- The ledger inside a profile, repaired if what was stored is not a plain array of ids.
local function ledgerOf(data: { [string]: any }): { string }
	local ledger = ReceiptLedger.clean(data.receipts)
	data.receipts = ledger
	return ledger
end

local function settle(
	player: Player,
	def: Catalog.ProductDef,
	handler: ProductHandler,
	purchaseId: string
): Enum.ProductPurchaseDecision
	local notYet = Enum.ProductPurchaseDecision.NotProcessedYet

	local data = waitForProfile(player)
	if data == nil then
		return notYet
	end

	local pending = unsaved[player]
	if pending == nil then
		pending = {}
		unsaved[player] = pending
	end

	if not ReceiptLedger.has(ledgerOf(data), purchaseId) then
		local ok, applied = pcall(handler, player, data)
		if not ok then
			warn(`[MonetizationService] the handler for {def.key} failed: {tostring(applied)}`)
			return notYet
		end
		if applied ~= true then
			return notYet
		end
		-- The handler may have waited before granting. If the profile was released in that time the grant
		-- went with it, unrecorded, and this receipt comes back on the player's next visit.
		if DataService.get(player) ~= data then
			return notYet
		end
		ReceiptLedger.add(ledgerOf(data), purchaseId)
		pending[purchaseId] = true
	elseif not pending[purchaseId] then
		-- Granted and saved before, in this visit or an earlier one. Only the acknowledgement was lost.
		return Enum.ProductPurchaseDecision.PurchaseGranted
	end

	-- Granted in memory, by this call or by an earlier one whose save failed. Roblox may be told so only
	-- once it is in the DataStore; until then the ledger stops a second grant.
	if DataService.saveAsync(player) then
		pending[purchaseId] = nil
		return Enum.ProductPurchaseDecision.PurchaseGranted
	end
	return notYet
end

local function decide(receipt: any): Enum.ProductPurchaseDecision
	local notYet = Enum.ProductPurchaseDecision.NotProcessedYet
	if type(receipt) ~= "table" then
		return notYet
	end
	local purchaseId, userId, productId = receipt.PurchaseId, receipt.PlayerId, receipt.ProductId
	if type(purchaseId) ~= "string" or purchaseId == "" or type(userId) ~= "number" or type(productId) ~= "number" then
		warn("[MonetizationService] a receipt arrived without a usable PurchaseId, PlayerId or ProductId")
		return notYet
	end

	local def = Catalog.productById(productId)
	if def == nil then
		warn(`[MonetizationService] a receipt names product {productId}, which is not in the Catalog`)
		return notYet
	end
	local handler = handlers[def.key]
	if handler == nil then
		warn(`[MonetizationService] no handler is registered for {def.key}; its receipt stays unprocessed`)
		return notYet
	end
	local player = Players:GetPlayerByUserId(userId)
	if player == nil then
		return notYet
	end

	if inFlight[purchaseId] then
		-- The run that is already under way gives Roblox the real answer.
		return notYet
	end
	inFlight[purchaseId] = true
	local ok, decision = pcall(settle, player, def, handler, purchaseId)
	inFlight[purchaseId] = nil
	if not ok then
		warn(`[MonetizationService] processing a receipt for {def.key} failed: {tostring(decision)}`)
		return notYet
	end
	return decision
end

local function processReceipt(receiptInfo: { [string]: any }): Enum.ProductPurchaseDecision
	local ok, decision = pcall(decide, receiptInfo)
	if ok then
		return decision
	end
	warn(`[MonetizationService] ProcessReceipt failed: {tostring(decision)}`)
	return Enum.ProductPurchaseDecision.NotProcessedYet
end

-- Public -------------------------------------------------------------------------------------------

function MonetizationService.init()
	isStudio = RunService:IsStudio()
end

-- Installs ProcessReceipt and PromptGamePassPurchaseFinished, and resolves the policy of each player.
function MonetizationService.start()
	if started then
		return
	end
	started = true

	-- The one place this callback is set: it has to answer for every product the game sells.
	MarketplaceService.ProcessReceipt = processReceipt
	MarketplaceService.PromptGamePassPurchaseFinished:Connect(onPassPromptFinished)

	Players.PlayerAdded:Connect(function(player: Player)
		resolvePolicy(player)
	end)
	for _, player in Players:GetPlayers() do
		task.spawn(resolvePolicy, player)
	end

	Players.PlayerRemoving:Connect(function(player: Player)
		-- Deferred: the leave sequence of other services runs on this same event and still settles the
		-- player's last second of income with the passes they own.
		task.defer(function()
			owned[player] = nil
			boughtThisVisit[player] = nil
			policies[player] = nil
			unsaved[player] = nil
		end)
	end)
end

-- Never yields: reads the per-player cache.
function MonetizationService.ownsPass(player: Player, key: string): boolean
	local cache = owned[player]
	return cache ~= nil and cache[key] == true
end

-- Yields. Fills the cache from UserOwnsGamePassAsync (one call per configured pass) and profile.passGrants.
-- Call after the profile is loaded.
function MonetizationService.loadPlayerAsync(player: Player)
	local found: { [string]: boolean } = {}

	local data = DataService.get(player)
	local grants = if data ~= nil then data.passGrants else nil
	if type(grants) == "table" then
		for key in Catalog.passes do
			if grants[key] == true then
				found[key] = true
			end
		end
	end

	-- One request per configured pass, all sent at once: the engine batches them.
	local userId = player.UserId
	local unanswered: { Catalog.PassDef } = {}
	local outstanding = 0
	local waiting = false
	local thread = coroutine.running()
	for key, def in Catalog.passes do
		if def.id ~= 0 and not found[key] then
			outstanding += 1
			task.spawn(function()
				local answered, has = queryOwnership(userId, def.id)
				if not answered then
					table.insert(unanswered, def)
				elseif has then
					found[key] = true
				end
				outstanding -= 1
				if outstanding == 0 and waiting and coroutine.status(thread) == "suspended" then
					task.spawn(thread)
				end
			end)
		end
	end
	if outstanding > 0 then
		waiting = true
		coroutine.yield()
	end

	if player.Parent == nil then
		return
	end
	local bought = boughtThisVisit[player]
	if bought ~= nil then
		for key in bought do
			found[key] = true
		end
	end

	owned[player] = {}
	for _, key in TableUtil.keys(found) do
		markOwned(player, key)
	end
	for _, def in unanswered do
		recheckLater(player, def, OWNERSHIP_RECHECKS)
	end
end

-- The handler ProcessReceipt runs for the Catalog product `key`.
function MonetizationService.registerProductHandler(key: string, handler: ProductHandler)
	if Catalog.products[key] == nil then
		error(`MonetizationService: "{key}" is not a product in the Catalog`, 2)
	end
	if handlers[key] ~= nil then
		error(`MonetizationService: "{key}" already has a product handler`, 2)
	end
	handlers[key] = handler
end

function MonetizationService.promptPass(player: Player, key: string)
	local def = Catalog.passes[key]
	if def == nil then
		warn(`[MonetizationService] promptPass: "{tostring(key)}" is not a pass in the Catalog`)
		return
	end
	if MonetizationService.ownsPass(player, key) then
		toast(player, `You already own {def.name}.`, "info")
		return
	end

	if def.id ~= 0 then
		local ok, problem = pcall(function()
			MarketplaceService:PromptGamePassPurchase(player, def.id)
		end)
		if not ok then
			warn(`[MonetizationService] the prompt for {key} failed: {tostring(problem)}`)
			toast(player, "The purchase window could not be opened. Please try again.", "warn")
		end
		return
	end

	if not isStudio then
		toast(player, `{def.name} is not available yet.`, "info")
		return
	end

	-- Studio, nothing configured: grant it so the effect can be tested. This is the one thing passGrants is
	-- for besides support grants; a real purchase never writes it.
	local data = DataService.get(player)
	if data == nil or owned[player] == nil then
		toast(player, "Still loading. Please try again in a moment.", "info")
		return
	end
	local grants = data.passGrants
	if not isDictionary(grants) then
		grants = {}
		data.passGrants = grants
	end
	grants[key] = true
	markOwned(player, key)
	toast(player, `Studio test grant: {def.name}.`, "good")
end

function MonetizationService.promptProduct(player: Player, key: string)
	local def = Catalog.products[key]
	if def == nil then
		warn(`[MonetizationService] promptProduct: "{tostring(key)}" is not a product in the Catalog`)
		return
	end

	if def.id ~= 0 then
		local ok, problem = pcall(function()
			MarketplaceService:PromptProductPurchase(player, def.id)
		end)
		if not ok then
			warn(`[MonetizationService] the prompt for {key} failed: {tostring(problem)}`)
			toast(player, "The purchase window could not be opened. Please try again.", "warn")
		end
		return
	end

	if not isStudio then
		toast(player, `{def.name} is not available yet.`, "info")
		return
	end

	-- Studio, nothing configured: run the handler directly so the effect can be tested. There is no receipt
	-- and so no ledger entry.
	local handler = handlers[key]
	local data = DataService.get(player)
	if handler == nil then
		toast(player, `{def.name} does nothing yet.`, "warn")
		return
	end
	if data == nil then
		toast(player, "Still loading. Please try again in a moment.", "info")
		return
	end
	local ok, applied = pcall(handler, player, data)
	if not ok then
		warn(`[MonetizationService] the handler for {key} failed: {tostring(applied)}`)
	end
	if ok and applied == true then
		toast(player, `Studio test grant: {def.name}.`, "good")
		task.spawn(DataService.saveAsync, player)
	else
		toast(player, `{def.name} was not granted.`, "warn")
	end
end

-- What the platform allows this player to be shown, as resolved by start(). Until Roblox has answered (and
-- if it cannot) this is the most restrictive policy. The table is shared and frozen in that case.
function MonetizationService.policy(player: Player): Policy
	return policies[player] or RESTRICTED
end

return MonetizationService
