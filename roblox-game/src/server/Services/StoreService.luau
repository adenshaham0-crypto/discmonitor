--!strict
-- StoreService: what each pass and product in Shared.Config.Catalog does in this game.
--
-- Responsible for the game side of the shop, on top of MonetizationService: the product handlers (through
-- YardService.mutate, so a grant is settled, applied and published like any other change), the PromptPurchase
-- remote with the rules that decide whether an item may be offered right now, and the player's `owns` and
-- `store` state keys. Pass effects are never stored: they are read from MonetizationService.ownsPass when
-- income is computed (Shared.Logic.Entitlements). `profile.products[productKey]` counts grants, which is how a
-- once-per-account item is refused the second time.
--
-- The rules themselves (what a Time Skip is worth, the daily limit, the Aurora queue, what a Starter Kit
-- still owes) are Shared.Logic.ShopRules; this file only applies them.
--
-- Two different questions are kept apart on purpose:
--   * May this be offered? Asked when the client sends PromptPurchase. A Time Skip past the daily limit, a
--     second Starter Kit or an Aurora with no room in the queue is refused here, before any prompt opens.
--   * Was this paid for? Asked by ProcessReceipt. A receipt is always honoured in full, whatever the offer
--     rules say by then: the player has already paid.
--
-- Nothing here is random and nothing shows a price: the client fetches live prices itself.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local Workspace = game:GetService("Workspace")

local Balance = require(ReplicatedStorage.Shared.Config.Balance)
local Catalog = require(ReplicatedStorage.Shared.Config.Catalog)
local Game = require(ReplicatedStorage.Shared.Logic.Game)
local ShopRules = require(ReplicatedStorage.Shared.Logic.ShopRules)
local Net = require(ReplicatedStorage.Shared.Net.Net)
local Format = require(ReplicatedStorage.Shared.Util.Format)
local Guard = require(ReplicatedStorage.Shared.Util.Guard)
local DataService = require(ServerScriptService.Server.Services.DataService)
local EventsService = require(ServerScriptService.Server.Services.EventsService)
local MonetizationService = require(ServerScriptService.Server.Services.MonetizationService)
local StateService = require(ServerScriptService.Server.Services.StateService)
local Telemetry = require(ServerScriptService.Server.Services.Telemetry)
local WorldService = require(ServerScriptService.Server.Services.WorldService)
local YardService = require(ServerScriptService.Server.Services.YardService)

type Profile = { [string]: any }

local PROMPT_LIMIT: Net.HandlerOptions = { rate = 2, burst = 4 }
local MAX_KEY_LENGTH = 40

local STARTER_KIT = "starter_kit"
local LIGHT_BEACON = "light_beacon"

-- A receipt can be delivered while the player is still joining. The grant needs their session.
local SESSION_WAIT_SECONDS = 60
local SESSION_POLL_SECONDS = 0.25
-- A paid Aurora that found the queue full waits for room instead of being cut short.
local AURORA_WAIT_SECONDS = 900
local AURORA_POLL_SECONDS = 5
-- How often the Starter Kit is checked for pieces that a new run or a bigger yard has made room for.
local KIT_SYNC_SECONDS = 1
local KIT_WARN_SECONDS = 60

local StoreService = {}

local started = false

local function toast(player: Player, text: string, kind: string)
	Net.fireClient(player, "Toast", text, kind)
end

-- Profile fields ------------------------------------------------------------------------------------
-- Both come back from a DataStore, so whatever is not a plain string-keyed table is replaced.

local function dictionary(data: Profile, field: string): { [string]: any }
	local value = data[field]
	if type(value) == "table" then
		local plain = true
		for key in value do
			if type(key) ~= "string" then
				plain = false
				break
			end
		end
		if plain then
			return value
		end
	end
	local fresh = {}
	data[field] = fresh
	return fresh
end

-- `profile.store`: { skips = ShopRules.SkipRecord?, kit = ShopRules.KitRecord? }
local function storeOf(data: Profile): { [string]: any }
	return dictionary(data, "store")
end

-- How many times product `key` has been granted to this account.
local function granted(data: Profile, key: string): number
	local count = dictionary(data, "products")[key]
	return if Guard.isInteger(count, 0) then count else 0
end

local function countGrant(data: Profile, key: string): number
	local count = granted(data, key) + 1
	dictionary(data, "products")[key] = count
	return count
end

-- State keys ----------------------------------------------------------------------------------------

local function publishOwns(player: Player)
	local owns: { [string]: boolean } = {}
	for _, key in Catalog.passOrder do
		if MonetizationService.ownsPass(player, key) then
			owns[key] = true
		end
	end
	StateService.set(player, "owns", owns)
end

-- `store` = { skips = { day, count }, bought = { [productKey] = times granted } }: what the shop needs to
-- grey out a Time Skip past the daily limit or a Starter Kit that is already owned, with ShopRules.
local function publishStore(player: Player)
	local data = DataService.get(player)
	if data == nil then
		return
	end
	local now = os.time()
	local bought: { [string]: number } = {}
	for _, key in Catalog.productOrder do
		local count = granted(data, key)
		if count > 0 then
			bought[key] = count
		end
	end
	StateService.set(player, "store", {
		skips = { day = ShopRules.day(now), count = ShopRules.skipsToday(storeOf(data).skips, now) },
		bought = bought,
	})
end

-- Sessions ------------------------------------------------------------------------------------------

-- Yields until the player's session is open, they leave, or SESSION_WAIT_SECONDS pass.
local function waitForSession(player: Player): Game.Session?
	local session = YardService.session(player)
	local waited = 0
	while session == nil and player.Parent ~= nil and waited < SESSION_WAIT_SECONDS do
		task.wait(SESSION_POLL_SECONDS)
		waited += SESSION_POLL_SECONDS
		session = YardService.session(player)
	end
	return session
end

-- A grant may only go into the session that is saved with this very profile. Anything else would be Glow
-- that is acknowledged to Roblox and then never stored.
local function isSaved(player: Player, data: Profile, session: Game.Session): boolean
	if DataService.get(player) ~= data then
		return false
	end
	if session.data ~= data.game then
		warn("[StoreService] a session is not backed by its profile; the purchase is left unprocessed")
		return false
	end
	return true
end

-- Starter Kit ---------------------------------------------------------------------------------------

local function kitText(mirrors: number, lenses: number): string
	local parts: { string } = {}
	if mirrors > 0 then
		table.insert(parts, if mirrors == 1 then "1 mirror" else `{mirrors} mirrors`)
	end
	if lenses > 0 then
		table.insert(parts, if lenses == 1 then "1 lens" else `{lenses} lenses`)
	end
	return table.concat(parts, " and ")
end

-- Hands over the kit pieces that are owed in this run and that the yard has room for. Safe to call at any
-- time: it does nothing until a Sunrise starts a new run or a bigger yard raises a cap.
local function syncKit(player: Player)
	local data = DataService.get(player)
	local session = YardService.session(player)
	if data == nil or session == nil then
		return
	end
	local kits = granted(data, STARTER_KIT)
	if kits <= 0 then
		return
	end
	local dueMirrors, dueLenses = ShopRules.kitDue(session, kits, storeOf(data).kit)
	if dueMirrors <= 0 and dueLenses <= 0 then
		return
	end

	local mirrors, lenses = 0, 0
	YardService.mutate(player, function(current: Game.Session, _now: number)
		if not isSaved(player, data, current) then
			return
		end
		local store = storeOf(data)
		store.kit, mirrors, lenses = ShopRules.kitDeliver(current, kits, store.kit)
	end)
	if mirrors > 0 or lenses > 0 then
		toast(player, `Starter Kit: {kitText(mirrors, lenses)} added to your bag.`, "good")
	end
end

local function grantKit(player: Player, data: Profile): boolean
	if waitForSession(player) == nil then
		return false
	end

	local applied = false
	local glow = ShopRules.kitGlow()
	local balance = 0
	local mirrors, lenses = 0, 0
	YardService.mutate(player, function(session: Game.Session, _now: number)
		if not isSaved(player, data, session) then
			return
		end
		local kits = countGrant(data, STARTER_KIT)
		Game.grant(session, glow)
		local store = storeOf(data)
		store.kit, mirrors, lenses = ShopRules.kitDeliver(session, kits, store.kit)
		balance = session.data.glow
		applied = true
	end)
	if not applied then
		return false
	end

	publishStore(player)
	Telemetry.economy(
		player,
		"source",
		"Glow",
		glow,
		balance,
		Enum.AnalyticsEconomyTransactionType.IAP.Name,
		STARTER_KIT
	)
	local pieces = kitText(mirrors, lenses)
	if pieces ~= "" then
		toast(player, `Starter Kit: {Format.abbreviate(glow)} Glow, and {pieces} in your bag.`, "good")
	else
		toast(
			player,
			`Starter Kit: {Format.abbreviate(glow)} Glow. The pieces arrive as soon as your yard can hold them.`,
			"good"
		)
	end
	return true
end

-- Time Skips ----------------------------------------------------------------------------------------

local function skipHandler(def: Catalog.ProductDef): MonetizationService.ProductHandler
	local key = def.key
	return function(player: Player, data: Profile): boolean
		if waitForSession(player) == nil then
			return false
		end

		local applied = false
		local gained, balance = 0, 0
		YardService.mutate(player, function(session: Game.Session, now: number)
			if not isSaved(player, data, session) then
				return
			end
			local seconds = ShopRules.skipSeconds(key)
			local live = YardService.live(player)
			-- A yard that makes nothing would turn the purchase into nothing. Leaving it unprocessed keeps it
			-- for the player's next visit instead.
			if seconds == nil or ShopRules.skipValue(session, key, live) <= 0 then
				return
			end
			gained = Game.grantSeconds(session, seconds, live)
			local store = storeOf(data)
			store.skips = ShopRules.recordSkip(store.skips, now)
			countGrant(data, key)
			balance = session.data.glow
			applied = true
		end)
		if not applied then
			return false
		end

		publishStore(player)
		Telemetry.economy(player, "source", "Glow", gained, balance, Enum.AnalyticsEconomyTransactionType.IAP.Name, key)
		toast(player, `{def.name}: +{Format.abbreviate(gained)} Glow.`, "good")
		return true
	end
end

-- Aurora --------------------------------------------------------------------------------------------

-- The Beacon's AuroraEnds attribute, 0 when it cannot be read.
local function auroraEnds(): number
	local ok, value = pcall(function(): any
		return WorldService.beacon():GetAttribute("AuroraEnds")
	end)
	return if ok and Guard.isFiniteNumber(value) then value else 0
end

local function hasAuroraRoom(): boolean
	return ShopRules.canQueueAurora(auroraEnds(), Workspace:GetServerTimeNow())
end

local function grantAurora(player: Player, data: Profile): boolean
	-- The prompt is refused while the queue is full, so this happens only when two players buy at the same
	-- moment. Nothing has been changed yet, so waiting here is safe.
	local told = false
	local waited = 0
	while not hasAuroraRoom() do
		if player.Parent == nil or waited >= AURORA_WAIT_SECONDS then
			return false
		end
		if not told then
			told = true
			toast(player, "The Aurora queue is full. Yours starts as soon as there is room.", "info")
		end
		task.wait(AURORA_POLL_SECONDS)
		waited += AURORA_POLL_SECONDS
	end
	if player.Parent == nil or DataService.get(player) ~= data then
		return false
	end

	local seconds = Balance.beacon.boughtAuroraSeconds
	EventsService.startAurora(seconds)
	countGrant(data, LIGHT_BEACON)

	publishStore(player)
	-- The display name is the only text here that comes from a player, and it is one Roblox already
	-- shows to everyone on the server.
	Net.fireAllClients(
		"Toast",
		`{player.DisplayName} lit the Beacon: {Format.duration(seconds)} of Aurora for everyone.`,
		"good"
	)
	return true
end

-- Offers --------------------------------------------------------------------------------------------

-- Why product `key` may not be offered to this player right now, as a message for them, or nil if it may.
local function productRefusal(player: Player, key: string): string?
	local data = DataService.get(player)
	local session = YardService.session(player)
	if data == nil or session == nil then
		return "Still loading. Please try again in a moment."
	end

	if ShopRules.skipSeconds(key) ~= nil then
		-- The spending guard: no more than Balance.timeSkipDailyLimit Time Skips are offered per day.
		if ShopRules.skipsLeft(storeOf(data).skips, os.time()) <= 0 then
			return "That was the last Time Skip for today. More are available tomorrow."
		end
		if ShopRules.skipValue(session, key, YardService.live(player)) <= 0 then
			return "Your yard is not making Glow yet, so a Time Skip would add nothing."
		end
	elseif key == STARTER_KIT then
		if granted(data, STARTER_KIT) > 0 then
			return "You already have the Starter Kit."
		end
	elseif key == LIGHT_BEACON then
		if not hasAuroraRoom() then
			return "The Aurora queue is full. Please try again a little later."
		end
	end
	return nil
end

local function onPromptPurchase(player: Player, kind: any, key: any)
	if not Guard.isString(key, MAX_KEY_LENGTH) then
		return
	end
	if kind == "pass" then
		if Guard.isKeyOf(key, Catalog.passes) then
			MonetizationService.promptPass(player, key)
		end
	elseif kind == "product" then
		if not Guard.isKeyOf(key, Catalog.products) then
			return
		end
		local refusal = productRefusal(player, key)
		if refusal ~= nil then
			toast(player, refusal, "info")
			return
		end
		MonetizationService.promptProduct(player, key)
	end
end

-- Public --------------------------------------------------------------------------------------------

-- Registers the product handlers. Done here and not in start() so that there is never a moment in which
-- ProcessReceipt is installed and a product has no handler.
function StoreService.init()
	MonetizationService.registerProductHandler(STARTER_KIT, grantKit)
	MonetizationService.registerProductHandler(LIGHT_BEACON, grantAurora)
	for _, key in Catalog.productOrder do
		if ShopRules.skipSeconds(key) ~= nil then
			MonetizationService.registerProductHandler(key, skipHandler(Catalog.products[key]))
		end
	end
end

-- Serves PromptPurchase(kind: "pass" | "product", key: string), and keeps the `owns` and `store` state keys
-- current (at load, on MonetizationService.onPassOwned and after every grant).
function StoreService.start()
	if started then
		return
	end
	started = true

	Net.onServerEvent("PromptPurchase", onPromptPurchase, PROMPT_LIMIT)

	YardService.onOpened:connect(function(player: Player, _session: Game.Session)
		publishOwns(player)
		publishStore(player)
		syncKit(player)
	end)

	MonetizationService.onPassOwned:connect(function(player: Player, _key: string)
		publishOwns(player)
		-- Settles and publishes, so the new rate reaches the player now and not with the next action.
		if YardService.session(player) ~= nil then
			YardService.mutate(player, function(_session: Game.Session, _now: number) end)
		end
	end)

	task.spawn(function()
		local warnedAt = -math.huge
		while true do
			task.wait(KIT_SYNC_SECONDS)
			for _, player in Players:GetPlayers() do
				local ok, problem = pcall(syncKit, player)
				if not ok and os.clock() - warnedAt >= KIT_WARN_SECONDS then
					warnedAt = os.clock()
					warn(`[StoreService] the Starter Kit could not be checked: {tostring(problem)}`)
				end
			end
		end
	end)
end

return StoreService
