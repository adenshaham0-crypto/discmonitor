--!strict
-- ShopRules: the rules the shop adds on top of the game. Pure, so the server enforces them and the client
-- can grey out a button with the very same functions.
--
--   Time Skips   how much Glow one is worth right now, and the spending guard: no more than
--                Balance.timeSkipDailyLimit of them are offered to a player per UTC day.
--   Aurora       a bought Aurora queues behind the running one, up to Balance.beacon.queueCapSeconds.
--   Starter Kit  a standing allowance of pieces, handed over again in every run (it survives a Sunrise) and
--                only while the yard's normal caps have room, so it is a head start and never extra power.
--
-- Nothing here is random and nothing here knows a price in Robux.
--
-- The two records are saved by StoreService inside the profile (`profile.store.skips`, `profile.store.kit`).
-- They come back from a DataStore, so every function takes them as `any` and treats whatever is malformed as
-- "nothing recorded yet".

local Balance = require("../Config/Balance")
local Guard = require("../Util/Guard")
local Accrual = require("./Accrual")
local Costs = require("./Costs")
local Game = require("./Game")
local Layout = require("./Layout")

local ShopRules = {}

-- `day` is the UTC day number the count belongs to.
export type SkipRecord = { day: number, count: number }
-- Kit pieces handed over so far in run number `run` (the player's Sunrise count at the time).
export type KitRecord = { run: number, mirrors: number, lenses: number }

ShopRules.DAY_SECONDS = 86400
-- More kits than this on one account can only be bad data; it bounds what a corrupt count could hand out.
ShopRules.MAX_KITS = 10

-- Time Skips ------------------------------------------------------------------------------------

-- Seconds of income a Time Skip product stands for, or nil if the key is not a Time Skip.
function ShopRules.skipSeconds(productKey: any): number?
	if type(productKey) ~= "string" then
		return nil
	end
	return Balance.timeSkip[productKey]
end

-- The exact Glow a Time Skip would add right now: what the shop shows before the prompt. It is the amount
-- Game.grantSeconds adds for the same arguments (the spec holds the two together). 0 for any other key.
function ShopRules.skipValue(session: Game.Session, productKey: any, live: Accrual.Live?): number
	local seconds = ShopRules.skipSeconds(productKey)
	if seconds == nil then
		return 0
	end
	return session.baseRate * Accrual.awayLive(live) * math.max(0, seconds)
end

-- The UTC day `now` (unix seconds) falls in.
function ShopRules.day(now: number): number
	return math.floor(now / ShopRules.DAY_SECONDS)
end

-- Time Skips already granted on the day of `now`. A record from any other day counts for nothing.
function ShopRules.skipsToday(record: any, now: number): number
	if type(record) ~= "table" or record.day ~= ShopRules.day(now) then
		return 0
	end
	return if Guard.isInteger(record.count, 0) then record.count else 0
end

-- How many more Time Skips the shop may offer this player today.
function ShopRules.skipsLeft(record: any, now: number): number
	return math.max(0, Balance.timeSkipDailyLimit - ShopRules.skipsToday(record, now))
end

-- The record after one more Time Skip was granted at `now`. Always a new table.
function ShopRules.recordSkip(record: any, now: number): SkipRecord
	return { day = ShopRules.day(now), count = ShopRules.skipsToday(record, now) + 1 }
end

-- Aurora ----------------------------------------------------------------------------------------

-- Seconds of Aurora still to run. `auroraEnds` is the Beacon's AuroraEnds attribute (0 when there is none)
-- and `now` is on the same clock, Workspace:GetServerTimeNow().
function ShopRules.auroraQueued(auroraEnds: any, now: number): number
	if not Guard.isFiniteNumber(auroraEnds) then
		return 0
	end
	return math.max(0, auroraEnds - now)
end

-- True while one more bought Aurora still fits in the queue in full.
function ShopRules.canQueueAurora(auroraEnds: any, now: number): boolean
	local beacon = Balance.beacon
	return ShopRules.auroraQueued(auroraEnds, now) + beacon.boughtAuroraSeconds <= beacon.queueCapSeconds
end

-- Starter Kit -----------------------------------------------------------------------------------

local function kitCount(kits: any): number
	return if Guard.isInteger(kits, 0) then math.min(kits, ShopRules.MAX_KITS) else 0
end

local function delivered(value: any): number
	return if Guard.isInteger(value, 0) then value else 0
end

-- What the record says about the current run. A Sunrise starts a new run, in which nothing has been handed
-- over yet; that is all "the kit survives a Sunrise" takes.
local function kitRecord(record: any, sunrises: number): KitRecord
	if type(record) == "table" and record.run == sunrises then
		return { run = sunrises, mirrors = delivered(record.mirrors), lenses = delivered(record.lenses) }
	end
	return { run = sunrises, mirrors = 0, lenses = 0 }
end

local function due(session: Game.Session, kind: string, owed: number): number
	local room = Costs.cap(kind, session.data.yardSize) - Game.owned(session, kind)
	return math.max(0, math.min(owed, room))
end

-- (mirrors, lenses) that `kits` Starter Kits still owe in this run and that the yard has room for now.
-- `kits` is how many kits the account has been granted (`profile.products.starter_kit`).
function ShopRules.kitDue(session: Game.Session, kits: any, record: any): (number, number)
	local count = kitCount(kits)
	local kit = Balance.starterKit
	local have = kitRecord(record, session.data.sunrises)
	return due(session, "mirror", count * kit.mirrors - have.mirrors),
		due(session, "lens", count * kit.lenses - have.lenses)
end

-- Puts what is due into the bag. Returns the record to save (always a new table) and how many mirrors and
-- lenses were added. Calling it again changes nothing until a cap rises or a Sunrise starts a new run, so it
-- is safe to call after every change to the yard.
function ShopRules.kitDeliver(session: Game.Session, kits: any, record: any): (KitRecord, number, number)
	local data = session.data
	local have = kitRecord(record, data.sunrises)
	local mirrors, lenses = ShopRules.kitDue(session, kits, have)
	if mirrors > 0 then
		local code = Layout.bagCode({ kind = "mirror" }) :: string
		data.bag[code] = (data.bag[code] or 0) + mirrors
		have.mirrors += mirrors
	end
	if lenses > 0 then
		local code = Layout.bagCode({ kind = "lens" }) :: string
		data.bag[code] = (data.bag[code] or 0) + lenses
		have.lenses += lenses
	end
	return have, mirrors, lenses
end

-- The Glow that comes with a Starter Kit, once, at the moment it is granted.
function ShopRules.kitGlow(): number
	return Balance.starterKit.glow
end

return ShopRules
