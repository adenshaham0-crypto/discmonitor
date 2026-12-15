---
tags: [glowyard, engineering, contract]
status: binding
updated: 2026-12-15
---
# Architecture & engineering contract

This project is built **from code** (Rojo + Luau): the world, the UI and every effect are created by scripts,
and the place is never edited by hand in Studio (D46). Primitive parts are the default, not a rule: once Studio
is connected, Studio's generation tools and Creator Store audio may be used where primitives look poor (D44).
This document is the contract every module follows.

## 1. Layout

```
default.project.json      Rojo tree (maps the folders below into the DataModel)
src/shared/   -> ReplicatedStorage.Shared                 (pure logic, config, networking helpers)
src/server/   -> ServerScriptService.Server               (services, server-only logic, Main.server.luau)
src/client/   -> StarterPlayer.StarterPlayerScripts.Client (controllers, UI, Main.client.luau)
tests/        Lune unit tests for pure modules (never shipped)
tools/        verify.sh and other dev tooling (never shipped)
vault/        Obsidian vault: ideas, design, research, architecture, launch checklist, build log
```

## 2. Two kinds of module

**Pure modules** hold every rule of the game (economy math, progression, generation, save migration, rate limits).

- Live in `src/shared/Util`, `src/shared/Logic`, `src/shared/Config`, `src/server/Logic`.
- Use **only** the Luau standard library (`math`, `string`, `table`, `bit32`, `buffer`, `utf8`). No `game`,
  `Instance`, `Vector3`, `task`, `tick`, `os.time`, `Random`, `workspace`. Time is always passed in as a `now` argument.
  Randomness always comes from `Util/Rng`.
- Require each other **by relative string** (`require("./Sibling")`, `require("../Util/Rng")`) so the same file
  loads in Roblox and under Lune. Never use `init.luau` files. That these requires resolve in Roblox has not
  been checked yet; SMOKE-1 in [[Real Engine Testing]] is the check. A pure module under `src/server/Logic`
  requires nothing from `src/shared`, because the two trees share no parent in Roblox ([[First Playable Contract]]).
- Every pure module has a spec in `tests/specs/<Name>.spec.luau`.

**Glue modules** talk to Roblox services and stay thin: validate input, call pure logic, apply the result.

- Live in `src/server/Services`, `src/client/Controllers`, `src/client/UI`, `src/shared/Net`.
- Require other modules by instance path (`require(ReplicatedStorage.Shared.Util.Format)`), resolved by the Rojo
  sourcemap for type-checking.
- Services/controllers are plain tables with `init()` (wire dependencies, no yielding) and optionally `start()`
  (connect events, spawn loops). `Main.server.luau` / `Main.client.luau` call them in a fixed order.

## 3. Style

- `--!strict` as the first line of every file. Export types for every public table shape.
- Tabs, 120 columns, double quotes, always-parenthesised calls (`stylua.toml`). Run `stylua src tests tools`.
- No deprecated APIs: use `task.wait/spawn/defer/delay`, `:Connect`, `Instance.new(class)` then set `Parent` last.
- Every Roblox call that can fail (`DataStore`, `MarketplaceService`, `PolicyService`, `AnalyticsService`,
  `TextService`, `TeleportService`) is wrapped in `pcall` and the failure path is handled, not ignored.
- The server never trusts the client: every remote handler type-checks its arguments (`Util/Guard`), is
  rate-limited, and re-derives costs/rewards from server state.
- No `wait()` polling loops where an event exists. No `while true do` without a yield.
- Comments explain *why*, not *what*.

## 4. Verification

A piece of work is done only when it has run inside real Roblox (D23). Verification has two steps, in this order.

**Step 1: the fast guard, on the build machine.** `tools/verify.sh` must pass before every engine run and
before anything is committed:

1. `stylua --check` formatting
2. `rojo sourcemap` + `luau-lsp analyze` strict type-check against the real Roblox API definitions
3. `lune run tests/run.luau` unit tests
4. `rojo build` produces `build/game.rbxl`

Run one spec with `lune run tests/run.luau <NameFragment>`. What these checks catch and what they miss is in
[[Testing Without Studio]]. Passing them is not a definition of done.

**Step 2: the engine run.** The built place is run in real Roblox by one of the routes in
[[Real Engine Testing]]: published to the private DEV experience and exercised by a Luau task on Roblox's
servers (Route A), played on the owner's phone (Route C1), or playtested in Studio by an agent through
Studio's built-in MCP server (Route B). Each behaviour that actually ran gets one line in
[[Verified in Engine]]. As of 2026-12-15 no engine run has happened.

**How engine-facing code is written (D46).** One chunk per session, in this order: plan (what it builds, what
it assumes about the Roblox API, a pass/fail check), code, `tools/verify.sh`, engine run, commit. A chunk is
about one system and small enough to run in the engine the same day. All world content comes from code in
Git. Studio and MCP are used to run, observe and screenshot, never to hand-edit the place. Each chunk ends
with a short plain-language note for the owner: what it does, what to look for, and what could not be verified.

## 5. Foundation API (concept-independent)

These signatures are fixed. Feature code is written against them.

### `Shared.Util.Signal` (pure)

```lua
export type Connection = { disconnect: (self: Connection) -> (), connected: boolean }
export type Signal<T...> = {
	connect: (self: Signal<T...>, handler: (T...) -> ()) -> Connection,
	once: (self: Signal<T...>, handler: (T...) -> ()) -> Connection,
	fire: (self: Signal<T...>, T...) -> (),
	destroy: (self: Signal<T...>) -> (),
}
Signal.new(): Signal<...any>
```
Handlers run in connection order. A handler that errors must not stop later handlers (the error is reported with
`warn`, or `print` when `warn` is unavailable). Disconnecting during `fire` is safe. When the global `task` exists
handlers are run with `task.spawn` so they may yield; otherwise they are called directly.

### `Shared.Util.Rng` (pure, deterministic)

```lua
Rng.new(seed: number): Rng
Rng.hashString(s: string): number            -- stable 32-bit hash, same result everywhere
rng:nextNumber(): number                      -- [0, 1)
rng:nextRange(min: number, max: number): number   -- [min, max)
rng:nextInt(min: number, max: number): number -- inclusive integers
rng:chance(p: number): boolean
rng:pick<T>(list: {T}): T                     -- errors on empty list
rng:weighted<T>(entries: {{ item: T, weight: number }}): T   -- errors if total weight <= 0
rng:shuffle<T>(list: {T}): {T}                -- in place, returns the list
rng:fork(label: string | number): Rng         -- independent child stream, does not advance the parent
```
32-bit integer arithmetic only (use `bit32`; multiply via 16-bit halves so nothing exceeds 2^53). The same seed
must give the same sequence in Roblox and in Lune.

### `Shared.Util.Format` (pure)

```lua
Format.abbreviate(n: number, decimals: number?): string  -- 999 -> "999", 1234 -> "1.23K", 1.5e6 -> "1.5M"; suffixes K M B T Qa Qi Sx Sp Oc No Dc, then "1.23e36"; trims trailing zeros; handles negatives, NaN ("0") and inf ("∞")
Format.commas(n: number): string              -- 1234567 -> "1,234,567" (integer part of rounded value)
Format.duration(seconds: number): string      -- 45 -> "45s", 125 -> "2m 5s", 3725 -> "1h 2m", 90000 -> "1d 1h"
Format.clock(seconds: number): string         -- 65 -> "01:05", 3725 -> "1:02:05"
Format.percent(fraction: number, decimals: number?): string  -- 0.256 -> "26%"
Format.multiplier(x: number): string          -- 2 -> "x2", 1.5 -> "x1.5", 1.25 -> "x1.25"
```

### `Shared.Util.TableUtil` (pure)

```lua
TableUtil.deepCopy<T>(value: T): T
TableUtil.deepEqual(a: any, b: any): boolean
TableUtil.reconcile(target: {[any]: any}, template: {[any]: any}): {[any]: any}  -- fills keys missing in target with deep copies from template, recursing into string-keyed dictionaries; never overwrites existing values; returns target
TableUtil.count(t: {[any]: any}): number
TableUtil.keys<K>(t: {[K]: any}): {K}         -- sorted when keys are all strings or all numbers
TableUtil.isArray(t: {[any]: any}): boolean
```

### `Shared.Util.Guard` (pure) — remote argument validation

```lua
Guard.isFiniteNumber(v: any): boolean                         -- number, not NaN, not ±inf
Guard.isInteger(v: any, min: number?, max: number?): boolean
Guard.isString(v: any, maxLength: number?): boolean           -- default maxLength 64
Guard.isBoolean(v: any): boolean
Guard.isKeyOf(v: any, dictionary: {[string]: any}): boolean  -- v is a string key present in dictionary
```

### `Shared.Util.RateLimiter` (pure) — token bucket

```lua
RateLimiter.new(ratePerSecond: number, burst: number): RateLimiter
limiter:allow(key: any, now: number, cost: number?): boolean  -- cost defaults to 1
limiter:forget(key: any)
```

### `Shared.Net.RemoteNames` / `Shared.Net.Net` (glue)

`RemoteNames` is data: `{ events = { "StateSync", ... }, functions = { "GetState", ... } }`.

```lua
-- server only
Net.setupServer()                                       -- creates ReplicatedStorage.Remotes with one RemoteEvent / RemoteFunction per name
Net.fireClient(player: Player, name: string, ...: any)
Net.fireAllClients(name: string, ...: any)
Net.onServerEvent(name: string, handler: (player: Player, ...any) -> (), options: HandlerOptions?)
Net.onServerInvoke(name: string, handler: (player: Player, ...any) -> ...any, options: HandlerOptions?)
-- client only
Net.fireServer(name: string, ...: any)
Net.invokeServer(name: string, ...: any): ...any          -- yields
Net.onClientEvent(name: string, handler: (...any) -> ()): RBXScriptConnection

export type HandlerOptions = { rate: number?, burst: number? }   -- per player, per remote; default 8/s, burst 16
```
Server handlers run inside `xpcall` (errors are `warn`ed with traceback and never reach the client). Calls over the
rate limit are dropped (invokes return `nil`). Unknown names error immediately at registration time. The client
side resolves remotes with `WaitForChild`. Per-player limiter state is forgotten on `PlayerRemoving`.

### `Server.Logic.ProfileEnvelope`, `Server.Logic.Migrations`, `Server.Logic.ReceiptLedger` (pure)

```lua
-- What is actually stored in the DataStore
export type Lock = { jobId: string, time: number }
export type Envelope = { data: {[string]: any}, lock: Lock?, schemaVersion: number, createdAt: number, updatedAt: number }

ProfileEnvelope.LOCK_EXPIRY_SECONDS = 600
ProfileEnvelope.fresh(template: {[string]: any}, schemaVersion: number, now: number): Envelope
ProfileEnvelope.canAcquire(envelope: Envelope?, jobId: string, now: number): boolean   -- true if no lock, our lock, or lock older than expiry
ProfileEnvelope.acquire(envelope: Envelope, jobId: string, now: number): Envelope      -- returns the envelope with our lock stamped
ProfileEnvelope.ownedBy(envelope: Envelope?, jobId: string): boolean
ProfileEnvelope.release(envelope: Envelope, now: number): Envelope                    -- lock removed, updatedAt stamped
ProfileEnvelope.isValid(value: any): boolean                                           -- structural check of a stored value

-- Ordered, idempotent schema upgrades
export type Migration = (data: {[string]: any}) -> ()
Migrations.apply(data: {[string]: any}, fromVersion: number, migrations: { Migration }, template: {[string]: any}): ({[string]: any}, number)
-- runs migrations[fromVersion + 1 .. #migrations] in order, then TableUtil.reconcile(data, template); returns (data, #migrations)

-- Idempotency record for developer-product receipts, stored inside the profile as a plain array of purchase ids
ReceiptLedger.MAX_ENTRIES = 250
ReceiptLedger.has(ledger: { string }, purchaseId: string): boolean
ReceiptLedger.add(ledger: { string }, purchaseId: string)        -- appends, drops oldest beyond MAX_ENTRIES, no duplicates
```

### `Server.Services.DataService` (glue)

```lua
export type Config = {
	storeName: string,
	template: {[string]: any},          -- default profile data (deep-copied per player)
	migrations: { Migrations.Migration },
}
DataService.init(config: Config)
DataService.start()                                   -- autosave loop + BindToClose; does NOT hook PlayerAdded
DataService.loadAsync(player: Player): {[string]: any}?   -- yields; session-locked acquire with retries; on failure kicks the player with a friendly message and returns nil
DataService.get(player: Player): {[string]: any}?     -- the live, mutable profile data table (nil until loaded / after release)
DataService.saveAsync(player: Player): boolean        -- yields; true only when the write was confirmed
DataService.releaseAsync(player: Player)              -- final save + unlock; call from PlayerRemoving
DataService.onLoaded: Signal                          -- fire(player, data)
DataService.onReleasing: Signal                       -- fire(player, data) just before the final save
DataService.isMock(): boolean                         -- true when DataStores are unavailable (Studio without API access); an in-memory store is used so the game still runs
```
Rules: `UpdateAsync` only; the session lock is refreshed on every save; a save that finds the lock owned by another
server kicks the player and does not write; autosave every 120 s staggered across players; `BindToClose` releases
all profiles in parallel and waits for them (bounded by ~25 s); DataStore request budget is respected
(`GetRequestBudgetForRequestType`) and retries use exponential backoff. The key is `"p_" .. player.UserId`.
`profile.receipts` (array of purchase ids) and `profile.passGrants` (dictionary) are reserved keys owned by
MonetizationService; the template must include `receipts = {}` and `passGrants = {}`.

### `Shared.Config.Catalog` (data) and `Server.Services.MonetizationService` (glue)

```lua
export type PassDef = { key: string, id: number, name: string, price: number, description: string }
export type ProductDef = { key: string, id: number, name: string, price: number, description: string }
Catalog.passes: {[string]: PassDef}
Catalog.products: {[string]: ProductDef}
Catalog.passById(id: number): PassDef?
Catalog.productById(id: number): ProductDef?
```
`id = 0` means "not created on Creator Hub yet". The game must run perfectly with every id at 0.

```lua
MonetizationService.init()
MonetizationService.start()                               -- installs ProcessReceipt + PromptGamePassPurchaseFinished, resolves policy per player
MonetizationService.ownsPass(player: Player, key: string): boolean        -- never yields; reads the per-player cache
MonetizationService.loadPlayerAsync(player: Player)       -- yields; fills the cache (UserOwnsGamePassAsync per configured pass + profile.passGrants); call after the profile is loaded
MonetizationService.onPassOwned: Signal                   -- fire(player, key) for every owned pass at load and on new purchase
MonetizationService.registerProductHandler(key: string, handler: (player: Player, data: {[string]: any}) -> boolean)
MonetizationService.promptPass(player: Player, key: string)
MonetizationService.promptProduct(player: Player, key: string)
MonetizationService.policy(player: Player): { paidRandomItemsRestricted: boolean, adsAllowed: boolean, externalLinksAllowed: boolean }
```
`ProcessReceipt` contract: unknown product or player/profile not loaded -> `NotProcessedYet`; purchase id already in
`profile.receipts` -> `PurchaseGranted`; otherwise run the handler in `pcall`, on success append to the ledger,
`DataService.saveAsync`, and return `PurchaseGranted` only if that save succeeded (else `NotProcessedYet`; the
ledger prevents a double grant when Roblox retries in the same session). In Studio with an unconfigured id (0),
`promptPass`/`promptProduct` grant directly so effects can be tested before publishing; on live servers they
tell the player the store item is not available yet (via the `Toast` remote).

### `Server.Services.Telemetry` (glue)

```lua
Telemetry.funnel(player: Player, step: number, stepName: string)       -- AnalyticsService:LogOnboardingFunnelStepEvent
Telemetry.economy(player: Player, flow: "source" | "sink", currency: string, amount: number, balance: number, transactionType: string, itemSku: string?)
Telemetry.custom(player: Player, eventName: string, value: number?, fields: {[string]: any}?)
```
All calls are `pcall`ed and non-blocking (`task.spawn`). Never throw.

### `Server.Services.StateService` (glue) and `Client.Controllers.StateController` (glue)

A tiny replicated key/value store per player (the only way gameplay state reaches the UI).

```lua
StateService.init()
StateService.start()                                        -- serves GetState, flushes dirty keys once per Heartbeat
StateService.set(player: Player, key: string, value: any)   -- value must be remote-serialisable; nil removes the key
StateService.setMany(player: Player, patch: {[string]: any})
StateService.get(player: Player, key: string): any
StateService.clear(player: Player)

StateController.init()
StateController.start()                                     -- connects StateSync, then invokes GetState
StateController.get(key: string): any
StateController.observe(key: string, callback: (new: any, old: any) -> ()): () -> ()   -- fires immediately if a value exists; returns a disconnect function
StateController.waitUntilReady()                            -- yields until the first snapshot arrives
```
Wire format: `StateSync(patch: {[string]: any}, removedKeys: { string })`; `GetState() -> {[string]: any}`.
Writes for one player in one frame are batched into a single `StateSync`.

### `Client.UI.Theme`, `Client.UI.Kit`, `Client.UI.Toast` (glue)

Everything is built in code; mobile first (touch targets >= 44 px after scaling; no hover-only affordances).

```lua
Theme.colors: { background, panel, panelAlt, stroke, text, textDim, accent, accentText, good, warn, bad, premium: Color3 }
Theme.font: Font, Theme.fontBold: Font, Theme.corner: UDim, Theme.cornerSmall: UDim, Theme.padding: number

Kit.new(className: string, props: {[string]: any}?, children: { Instance }?): Instance   -- Parent applied last
Kit.screen(name: string, displayOrder: number?): ScreenGui      -- parented to PlayerGui, ResetOnSpawn = false, auto UIScale for small screens
Kit.panel(props: { name: string?, size: UDim2?, position: UDim2?, anchor: Vector2?, parent: Instance?, color: Color3? }): Frame
Kit.label(props: { text: string, size: UDim2?, position: UDim2?, anchor: Vector2?, parent: Instance?, textSize: number?, bold: boolean?, color: Color3?, align: Enum.TextXAlignment? }): TextLabel
Kit.button(props: { text: string, size: UDim2?, position: UDim2?, anchor: Vector2?, parent: Instance?, color: Color3?, textColor: Color3?, textSize: number?, onActivated: (() -> ())? }): TextButton   -- press/hover tween, click sound
Kit.progressBar(props: { size: UDim2?, position: UDim2?, anchor: Vector2?, parent: Instance?, color: Color3? }): { root: Frame, set: (fraction: number, tween: boolean?) -> () }
Kit.modal(props: { name: string, title: string, size: UDim2? }): { root: Frame, body: Frame, open: () -> (), close: () -> (), toggle: () -> (), isOpen: () -> boolean }   -- centered, dim backdrop, close button, only one modal open at a time
Kit.tween(instance: Instance, seconds: number, goal: {[string]: any}, style: Enum.EasingStyle?, direction: Enum.EasingDirection?): Tween
Kit.playSound(kind: "click" | "success" | "error" | "coin")    -- built-in rbxasset sounds only; silently no-ops if missing

Toast.init()                                                    -- also listens to the "Toast" remote: Toast(text: string, kind: string?)
Toast.show(text: string, kind: ("info" | "good" | "warn" | "bad")?)
```
Built-in sounds are the default, not a rule (D44): once Studio is connected, sound effects may come from the
Creator Store audio library, never from generation. All UI styling goes through `Theme` (D52). Sizing rules
are in section 7.

## 6. Platform rules that constrain code (verified against Roblox creator-docs, commit of 2026-12-12)

A local checkout of the official docs lives at `/home/user/roblox/creator-docs` during development
(`content/en-us/reference/engine/classes/*.yaml` is the engine reference). Check it, or
`tools/.cache/globalTypes.d.luau`, before using any API you are not certain about.

- **Never hard-code a price in UI.** Managed Pricing (regional prices, price tests) and Roblox Plus discounts change
  what each player pays. `Catalog.*.price` is only the *suggested* price to enter on Creator Hub. Any price shown to
  a player comes from `MarketplaceService:GetProductInfoAsync(id, Enum.InfoType.GamePass | Enum.InfoType.Product)`
  (`PriceInRobux`) fetched on the client; items with `id = 0` show no price at all.
- **Never persist game-pass ownership or anything a pass grants.** Passes can be on a free trial (one session),
  refunded, or bought outside the game. Ownership is checked live on join (`UserOwnsGamePassAsync`) and on
  `PromptGamePassPurchaseFinished`; pass benefits are applied at runtime from `MonetizationService.ownsPass`.
  Anything consumable or permanent-once-bought is a developer product. (`profile.passGrants` exists only for
  Studio test grants and manual support grants, never for purchases.)
- **Deprecated, do not use:** `MarketplaceService:GetProductInfo` (use `GetProductInfoAsync`), `PlayerOwnsAsset`,
  `Player.MembershipType` (use `Player.HasRobloxSubscription`), `PromptPremiumPurchase`
  (use `PromptRobloxSubscriptionPurchase`).
- **Receipts:** `receiptInfo` has `PurchaseId`, `PlayerId`, `ProductId`, `CurrencySpent`, `ProductPurchaseChannel`.
  Receipts are redelivered on join and on later purchases, in any order, possibly on two servers at once, and are
  never retried on a timer. `PurchaseGranted` only after the grant is saved; otherwise `NotProcessedYet`.
- **No paid random items.** Nothing bought with Robux (directly, or through a currency that Robux can buy) may have
  a random outcome or change the odds of one. Randomness is earned through play only.
- **No fake urgency:** no countdowns that restart, no "last chance" copy, no permanent "sales". Neutral labels.
- **No player-typed text shown to other players** (it would need text filtering and per-minute rate limits). Use
  preset choices. Chat stays the default `TextChatService`; no custom messaging, no off-platform links or handles.
- **Avatars are R15 only** (a Creator Hub setting, see the [[Publishing Checklist]] note): never write code that assumes R6 parts
  (`Torso`, `Left Arm`); use `HumanoidRootPart`, `Humanoid`, `Head`.
- **Content stays Minimal/Mild:** no violence beyond cartoon bumps, no social-hangout framing, no free-form creation.
- **DataStore budgets:** per server `60 + players x 40` requests/min per type, queue of 30; `OrderedDataStore`
  list calls are `5 + players x 2` per minute, so leaderboards refresh on a slow timer and are cached.
  `BindToClose` gives 30 s.
- **Two experiences (D51).** A private "DEV - Glowyard" now, and a separate production experience at launch.
  Data stores belong to one experience, so test saves and live saves can never mix. "Enable Studio Access to
  API Services" is turned on for DEV only, never for the live game. Every engine test targets DEV.
  The production experience gets its own API key with the least access it needs; the DEV key never gains
  access to it. `Catalog` ids are held per environment and chosen by the running experience's id; the
  shape is fixed in Stage 2 (D54 item 16).

## 7. Client technique (D50)

Settled on 2026-12-15 from Roblox's official samples. None of it has run in Roblox yet.

- **Yard View camera.** A Scriptable camera, positioned by a function bound to run every frame. It is fixed:
  no rotate or pan in the Yard Toy. While it is active the default character controls are disabled, so a tap
  never walks the avatar.
- **Tap to tile.** Stays a pure function: a ray through the tap, the plot-local plane, then
  `YardBlueprint.tileAt`. Two lines of Roblox glue sit around it.
- **Responsiveness.** Cheap reversible actions (flip, place from bag, move) are applied to the client's mirror
  session immediately and then replaced by the server's reply. Purchases wait for the server. The server stays
  the only writer.
- **UI sizing.** By Scale, with size constraints and one shared safe margin.
- **Authority.** `Workspace.AuthorityMode` stays at its default. Server Authority is for physics and movement
  games and forces streaming on, while this project pins `StreamingEnabled = false`.
- **Input.** Whether to adopt the Input Action System is decided after the Toy.

The First Playable Contract describes `SessionController.act` as always waiting for the server. The Yard Toy
contract, the first step of Stage 1, will restate it with the rule above.

Sources: [How to make a top down camera system (MOBAs, RTS) on Roblox](https://www.youtube.com/watch?v=qx7T7EDPqPA)
and [How to start using Server Authority on Roblox](https://www.youtube.com/watch?v=-DJy_CfK2Vk); the full list
is in [[Research Sources (Dec 2026)]].
