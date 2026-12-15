--!strict
-- Telemetry: thin wrappers over AnalyticsService so the rest of the server can report a funnel step, an
-- economy event or a custom event in one line.
--
-- Responsible for making analytics harmless: every call is wrapped in pcall and runs on its own thread
-- (task.spawn), so reporting can neither throw into game code nor hold it up. Arguments the service would
-- reject are dropped here, quietly: a wrong number in a report must never cost a player anything.
--
-- Analytics limits worth knowing when choosing names (AnalyticsService reference): funnel steps are 1-100,
-- at most 5 currency names, 20 transaction types and 100 item SKUs per experience.

local AnalyticsService = game:GetService("AnalyticsService")

local Telemetry = {}

export type Flow = "source" | "sink"

-- A failing analytics backend fails every call; one line now and then is enough to know about it.
local WARN_INTERVAL_SECONDS = 60
local lastWarnAt = -math.huge

local function isFinite(value: any): boolean
	return type(value) == "number" and value == value and value ~= math.huge and value ~= -math.huge
end

local function report(call: string, message: any)
	local now = os.clock()
	if now - lastWarnAt >= WARN_INTERVAL_SECONDS then
		lastWarnAt = now
		warn(`[Telemetry] {call} failed: {tostring(message)}`)
	end
end

-- Runs `send` on its own thread, inside pcall. The engine methods are documented as not yielding, but a
-- report must not be able to delay a purchase or a save if that ever changes.
local function dispatch(call: string, send: () -> ())
	task.spawn(function()
		local ok, message = pcall(send)
		if not ok then
			report(call, message)
		end
	end)
end

-- AnalyticsService:LogOnboardingFunnelStepEvent. Skipping a step marks the ones before it as done.
function Telemetry.funnel(player: Player, step: number, stepName: string)
	if not isFinite(step) or step < 1 or step > 100 or step % 1 ~= 0 then
		return
	end
	dispatch("funnel", function()
		AnalyticsService:LogOnboardingFunnelStepEvent(player, step, stepName)
	end)
end

-- `balance` is the player's amount of `currency` after the change. `transactionType` is best taken from
-- Enum.AnalyticsEconomyTransactionType (pass its Name, e.g. Enum.AnalyticsEconomyTransactionType.IAP.Name).
function Telemetry.economy(
	player: Player,
	flow: Flow,
	currency: string,
	amount: number,
	balance: number,
	transactionType: string,
	itemSku: string?
)
	-- The service wants a positive amount and a balance that is not negative.
	if not isFinite(amount) or amount <= 0 or not isFinite(balance) then
		return
	end
	local flowType = if flow == "sink" then Enum.AnalyticsEconomyFlowType.Sink else Enum.AnalyticsEconomyFlowType.Source
	local endingBalance = math.max(0, balance)
	dispatch("economy", function()
		AnalyticsService:LogEconomyEvent(player, flowType, currency, amount, endingBalance, transactionType, itemSku)
	end)
end

-- `value` defaults to 1 in the service. Only keys from Enum.AnalyticsCustomFieldKeys in `fields` are used
-- for breakdowns.
function Telemetry.custom(player: Player, eventName: string, value: number?, fields: { [string]: any }?)
	if value ~= nil and not isFinite(value) then
		return
	end
	dispatch("custom", function()
		AnalyticsService:LogCustomEvent(player, eventName, value, fields)
	end)
end

return Telemetry
