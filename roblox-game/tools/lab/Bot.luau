--!strict
-- Bot: a scripted player that plays the real game rules second by second, so pacing can be
-- measured instead of guessed. It uses only public Game actions, catches stars with a given
-- reliability, rearranges its yard with a given amount of effort, and always buys whatever pays
-- for itself fastest.

local Balance = require("../../src/shared/Config/Balance")
local BeamSim = require("../../src/shared/Logic/BeamSim")
local Costs = require("../../src/shared/Logic/Costs")
local Game = require("../../src/shared/Logic/Game")
local Layout = require("../../src/shared/Logic/Layout")
local Rng = require("../../src/shared/Util/Rng")
local Solver = require("./Solver")
local TableUtil = require("../../src/shared/Util/TableUtil")

local Bot = {}

export type Player = {
	name: string,
	tries: number, -- random rearrangements tried after each purchase
	temperature: number, -- 0 = keep only improvements; above 0 = a careful rethink
	catch: number, -- share of stars caught
	charged: number, -- share of catches made on a lit tile
	reaction: number, -- seconds between two purchases
	live: { doubleGlow: boolean?, plus: boolean? }?,
	longLantern: boolean?,
}

export type Mark = { time: number, label: string }
export type Sample = { time: number, rate: number, glow: number, size: number, bestTier: number }
export type Run = {
	player: Player,
	marks: { Mark },
	-- "New things" in the order they happened (D28, D54 item 24): a yard expansion, the first
	-- placement of a kind of piece that was not in the yard at the start, the first star caught,
	-- and a reward that unlocks something. A new crystal tier is not one of them.
	news: { Mark },
	samples: { Sample },
	purchases: number,
	purchaseTimes: { number }, -- seconds into the run of every purchase
	starShare: number, -- share of all Glow that came from stars
	auroraShare: number, -- share of time spent in an Aurora
	session: Game.Session,
}

-- Random tries are a poor stand-in for a person, who sees structure a random search does not.
-- The numbers are set so the casual player ends up near the "3,000 tries" column of the solver
-- report, the engaged player about three quarters of the way to the best layout, and the expert
-- close to it.
Bot.PLAYERS = {
	casual = { name = "casual", tries = 200, temperature = 0, catch = 0.5, charged = 0.2, reaction = 4 },
	engaged = { name = "engaged", tries = 1200, temperature = 0.03, catch = 0.8, charged = 0.5, reaction = 2 },
	expert = { name = "expert", tries = 6000, temperature = 0.05, catch = 0.95, charged = 0.85, reaction = 1 },
	idle = { name = "idle", tries = 1200, temperature = 0.03, catch = 0, charged = 0, reaction = 2 },
} :: { [string]: Player }

local function inventory(session: Game.Session): { [string]: number }
	local all: { [string]: number } = TableUtil.deepCopy(session.data.bag)
	for _, piece in session.pieces do
		local code = Layout.bagCode(piece) :: string
		all[code] = (all[code] or 0) + 1
	end
	return all
end

local function problemOf(session: Game.Session): Solver.Problem
	return {
		n = session.data.yardSize,
		terrain = session.terrain,
		inventory = inventory(session),
	}
end

-- Rearranges the yard the way this player would, and applies the result through Game actions.
-- `effort` scales the work: a new piece deserves a rethink, an upgrade only a glance.
local function rearrange(session: Game.Session, player: Player, seed: number, effort: number)
	local tries = math.floor(player.tries * effort)
	if tries <= 0 then
		return
	end
	local temperature = if effort >= 1 then player.temperature else 0
	local found = Solver.improve(problemOf(session), session.pieces, tries, seed, temperature)
	if found.rate <= session.yardRate then
		return
	end
	Game.clear(session)
	local keys: { number } = {}
	for key in found.pieces do
		table.insert(keys, key)
	end
	table.sort(keys)
	for _, key in keys do
		local piece = found.pieces[key]
		local x, y = BeamSim.xy(key)
		local outcome = Game.place(session, Layout.bagCode(piece), x, y, piece.o)
		assert(outcome.ok, "bot could not place a piece the solver placed")
	end
end

type Option = {
	label: string,
	cost: number,
	gain: number,
	piece: boolean, -- a new piece or more room, which calls for rearranging the yard
	apply: (Game.Session) -> Game.Outcome,
}

local function copyOf(session: Game.Session): Game.Session
	return Game.open(TableUtil.deepCopy(session.data))
end

-- Everything the player could buy next, with what each would add to the yard's rate.
-- `cheap` is the price below which a piece is simply bought without working out its value.
local function options(session: Game.Session, player: Player, seed: number, cheap: number): { Option }
	local list: { Option } = {}
	local data = session.data

	for _, kind in Costs.KINDS do
		local cost = Game.price(session, kind) :: number
		local allowed = Costs.unlocked(kind, data.yardSize, data.sunrises)
			and Game.owned(session, kind) < Costs.cap(kind, data.yardSize)
		if allowed then
			local gain: number
			if cost <= cheap then
				-- Pocket change: a player buys it and finds a use for it afterwards.
				gain = math.max(session.yardRate, 1)
			else
				local trial = copyOf(session)
				trial.data.glow = cost
				Game.buy(trial, kind)
				local found = Solver.improve(problemOf(trial), trial.pieces, player.tries, seed, player.temperature)
				gain = found.rate - session.yardRate
			end
			table.insert(list, {
				label = kind,
				cost = cost,
				gain = gain,
				piece = true,
				apply = function(target: Game.Session): Game.Outcome
					return Game.buy(target, kind)
				end,
			})
		end
	end

	-- Upgrades: for each tier present, the crystal of that tier that earns the most.
	local bestOfTier: { [number]: number } = {}
	for key, piece in session.pieces do
		if piece.kind == "crystal" then
			local tier = piece.tier or 1
			local current = bestOfTier[tier]
			if current == nil or (session.result.pay[key] or 0) > (session.result.pay[current] or 0) then
				bestOfTier[tier] = key
			end
		end
	end
	for tier, key in bestOfTier do
		local cost = Costs.upgrade(tier)
		if cost ~= nil then
			local x, y = BeamSim.xy(key)
			local trial = copyOf(session)
			trial.data.glow = cost
			if Game.upgrade(trial, x, y).ok then
				table.insert(list, {
					label = `tier {tier + 1}`,
					cost = cost,
					gain = trial.yardRate - session.yardRate,
					piece = false,
					apply = function(target: Game.Session): Game.Outcome
						return Game.upgrade(target, x, y)
					end,
				})
			end
		end
	end

	-- A bigger yard earns nothing by itself. A player buys it for the room, so it is valued at
	-- a share of the current rate, more when the yard is full.
	local expandCost = Costs.expand(data.yardSize)
	if expandCost ~= nil then
		local full = Game.owned(session, "crystal") >= Costs.cap("crystal", data.yardSize)
		table.insert(list, {
			label = `expand to {data.yardSize + 1}`,
			cost = expandCost,
			gain = math.max(session.yardRate, 1) * (if full then 0.5 else 0.15),
			piece = true,
			apply = function(target: Game.Session): Game.Outcome
				return Game.expand(target)
			end,
		})
	end
	return list
end

-- The purchase that pays for itself soonest, counting the wait until it can be afforded.
local function choose(session: Game.Session, player: Player, income: number, seed: number): Option?
	local best: Option? = nil
	local bestScore = math.huge
	local permanent = session.baseRate / math.max(session.yardRate, 1e-9)
	for _, option in options(session, player, seed, income * 10) do
		if option.gain > 0 then
			local wait = math.max(0, option.cost - session.data.glow) / math.max(income, 0.01)
			local payback = option.cost / (option.gain * (if session.yardRate > 0 then permanent else 1))
			local score = wait + payback
			if score < bestScore then
				bestScore = score
				best = option
			end
		end
	end
	return best
end

local function bestTier(session: Game.Session): number
	return Layout.bestTier(session.pieces)
end

-- Leaves the game for `hours` and comes back: the Lantern pays out. Returns what it paid.
function Bot.away(data: Game.Data, hours: number, player: Player): Game.Away
	local session = Game.open(data)
	local live = { doubleGlow = player.live and player.live.doubleGlow, plus = player.live and player.live.plus }
	return Game.collectAway(session, data.settledAt + hours * 3600, live, player.longLantern)
end

export type Config = {
	seed: number?,
	seconds: number?, -- how long to play
	sunrises: number?, -- stop after this many Sunrises; 0 = never take one
	sampleEvery: number?,
	data: Game.Data?, -- start from an existing profile instead of a new one
	log: boolean?, -- print every purchase
}

function Bot.play(player: Player, config: Config?): Run
	local seed = if config and config.seed then config.seed else 1
	local horizon = if config and config.seconds then config.seconds else 3 * 3600
	local stopAfter = if config and config.sunrises then config.sunrises else 1
	local sampleEvery = if config and config.sampleEvery then config.sampleEvery else 60
	local rng = Rng.new(seed)
	local starRng = rng:fork("stars")

	local session = Game.open(if config and config.data then config.data else Game.newData(seed, 0))
	local marks: { Mark } = {}
	local samples: { Sample } = {}
	local seen: { [string]: boolean } = {}
	local function mark(time: number, label: string)
		if not seen[label] then
			seen[label] = true
			table.insert(marks, { time = time, label = label })
		end
	end
	-- New things are recorded once per run of the bot and are not reset by a Sunrise.
	local news: { Mark } = {}
	local told: { [string]: boolean } = {}
	local function new(time: number, label: string)
		if not told[label] then
			told[label] = true
			table.insert(news, { time = time, label = label })
		end
	end
	-- Kinds already standing in the yard at the start are not new (the starter crystal).
	local placedKinds: { [string]: boolean } = {}
	for _, piece in session.pieces do
		placedKinds[piece.kind] = true
	end
	local function noticePlaced(time: number)
		for _, piece in session.pieces do
			if not placedKinds[piece.kind] then
				placedKinds[piece.kind] = true
				new(time, `first {piece.kind} placed`)
				mark(time, `first {piece.kind} placed`)
			end
		end
	end

	local now = session.data.settledAt
	local start = now
	-- The first star ever is scripted (D27): it lands at a fixed second and waits until it is
	-- caught, so every player who catches stars at all gets it, one reaction time after it lands.
	local scriptedStar = (config == nil or config.data == nil) and player.catch > 0
	local nextStar = if scriptedStar
		then now + Balance.firstMinute.starAt + player.reaction
		else now + starRng:nextRange(Balance.star.intervalMin, Balance.star.intervalMax)
	local charges, auroraUntil, auroraSeconds = 0, -1, 0
	local starGlow = 0
	local target: Option? = nil
	local nextAction = now + (if config and config.data then 3 else 8) -- 8 s: the first tap of the tutorial
	local purchases = 0
	local purchaseTimes: { number } = {}
	local tutorialDone = config ~= nil and config.data ~= nil
	local recentIncome = 0

	local reachedTier = 1
	local rethinkAt = 0
	while now - start < horizon and (stopAfter == 0 or session.data.sunrises < stopAfter) do
		now += 1
		local elapsed = now - start
		local aurora = now <= auroraUntil
		if aurora then
			auroraSeconds += 1
		end
		local live = {
			aurora = aurora,
			doubleGlow = player.live and player.live.doubleGlow,
			plus = player.live and player.live.plus,
		}
		local gained = Game.settle(session, now, live)
		recentIncome = recentIncome * 0.9 + gained * 0.1

		if now >= nextStar then
			nextStar = now + starRng:nextRange(Balance.star.intervalMin, Balance.star.intervalMax)
			local waited = scriptedStar
			scriptedStar = false
			if waited or starRng:chance(player.catch) then
				local charged = starRng:chance(player.charged)
				local reward = Game.catchStar(session, charged)
				starGlow += reward
				mark(elapsed, "first star")
				new(elapsed, "first star caught")
				charges += if charged then Balance.beacon.chargedCatch else 1
				if charges >= Balance.beacon.chargesPerPlayer then
					charges -= Balance.beacon.chargesPerPlayer
					auroraUntil = math.max(auroraUntil, now) + Balance.beacon.auroraSeconds
					mark(elapsed, "first Aurora")
				end
			else
				Game.missStar(session)
			end
		end

		if now >= nextAction then
			if not tutorialDone then
				-- The scripted first move: one mirror lights the starting crystal.
				if session.data.yardSeed == 0 and session.data.bag.m ~= nil then
					Game.place(session, "m", 3, 3, 1)
				end
				rearrange(session, player, seed + purchases, 1)
				tutorialDone = true
				mark(elapsed, "first Glow")
				noticePlaced(elapsed)
			end
			if target == nil or now >= rethinkAt then
				-- Star income counts when judging how long a purchase takes to afford.
				target = choose(session, player, math.max(recentIncome, session.baseRate), seed * 1000 + purchases)
				-- While saving up, look again now and then: a star may have changed what is best.
				rethinkAt = now + 90
				if target == nil then
					nextAction = now + 30
				end
			end
			if target ~= nil and session.data.glow >= target.cost then
				local outcome = target.apply(session)
				if outcome.ok then
					if config and config.log then
						print(
							string.format(
								"%5d  %-12s cost %-10.0f gain %-10.1f rate %-10.1f",
								elapsed,
								target.label,
								target.cost,
								target.gain,
								session.yardRate
							)
						)
					end
					purchases += 1
					table.insert(purchaseTimes, elapsed)
					rearrange(session, player, seed * 1000 + purchases, if target.piece then 1 else 0.1)
					-- "Tier k" is reached when half of the placed crystals are at k or better.
					local tiers: { number } = {}
					for _, piece in session.pieces do
						if piece.kind == "crystal" then
							table.insert(tiers, piece.tier or 1)
						end
					end
					table.sort(tiers)
					local median = tiers[(#tiers + 1) // 2] or 1
					while reachedTier < median do
						reachedTier += 1
						mark(elapsed, `half at tier {reachedTier}`)
					end
					mark(elapsed, `first {target.label}`)
					if string.sub(target.label, 1, 6) == "expand" then
						mark(elapsed, target.label)
						local size = session.data.yardSize
						new(elapsed, `yard {size}x{size}`)
						for code in Balance.unlockGift[size] or {} do
							local gift = Layout.fromBagCode(code)
							if gift ~= nil then
								-- The reward for growing: a free piece of a kind that was locked.
								new(elapsed, `reward: free {gift.kind}`)
								mark(elapsed, `first {gift.kind}`)
							end
						end
					end
					noticePlaced(elapsed)
				end
				target = nil
				nextAction = now + player.reaction
			end
		end

		if Game.sunriseRays(session) >= 1 then
			mark(elapsed, "Sunrise available")
			local wanted = Balance.sunrise.raysAtThreshold * (session.data.sunrises + 1)
			if stopAfter > 0 and Game.sunriseRays(session) >= wanted then
				local outcome = Game.sunrise(session, 1, now)
				if outcome.ok then
					table.insert(marks, { time = elapsed, label = `Sunrise {session.data.sunrises}` })
					target = nil
					tutorialDone = false
					nextAction = now + 5
					seen = { ["first star"] = true, ["first Aurora"] = true, ["first Glow"] = true }
					reachedTier = 1
				end
			end
		end

		if elapsed % sampleEvery == 0 then
			table.insert(samples, {
				time = elapsed,
				rate = session.baseRate,
				glow = session.data.lifetimeGlow,
				size = session.data.yardSize,
				bestTier = bestTier(session),
			})
		end
	end

	local played = math.max(1, now - start)
	return {
		player = player,
		marks = marks,
		news = news,
		samples = samples,
		purchases = purchases,
		purchaseTimes = purchaseTimes,
		starShare = starGlow / math.max(1, session.data.lifetimeGlow),
		auroraShare = auroraSeconds / played,
		session = session,
	}
end

-- The time of a mark, or nil if the run never got there.
function Bot.markTime(run: Run, label: string): number?
	for _, mark in run.marks do
		if mark.label == label then
			return mark.time
		end
	end
	return nil
end

-- The longest stretch between `from` and `to` (seconds into the run) with no purchase.
function Bot.longestWait(run: Run, from: number, to: number): number
	local longest, previous = 0, from
	for _, time in run.purchaseTimes do
		if time > from and time <= to then
			longest = math.max(longest, time - previous)
			previous = time
		end
	end
	return math.max(longest, to - previous)
end

-- The longest stretch between `from` and `to` with no new thing, and the second it began. The
-- stretches before the first new thing and after the last one count too.
function Bot.longestQuiet(run: Run, from: number, to: number): (number, number)
	local times: { number } = {}
	for _, item in run.news do
		if item.time > from and item.time <= to then
			table.insert(times, item.time)
		end
	end
	table.sort(times)
	table.insert(times, to)
	local longest, began, previous = 0, from, from
	for _, time in times do
		if time - previous > longest then
			longest = time - previous
			began = previous
		end
		previous = time
	end
	return longest, began
end

return Bot
