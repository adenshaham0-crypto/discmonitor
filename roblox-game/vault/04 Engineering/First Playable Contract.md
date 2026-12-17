---
tags: [glowyard, engineering, contract]
status: interfaces still binding; definition of done superseded by D26 on 2026-12-15
updated: 2026-12-15
---
# First Playable Contract

> [!warning] Partly superseded on 2026-12-15
> The interfaces, names, state keys and remotes in this contract still stand. Its definition of done is superseded by D26 (the Yard Toy), and the scope it describes is now split across Stage 1 - Yard Toy and Stage 2 - Thin public build ([[Roadmap]], [[Decisions]]). The Toy's own contract is [[Yard Toy Contract]]. Three of the closing rules below are also out of date: "done when `tools/verify.sh` passes" (now D23: done means it ran in Roblox), the headless runtime (abandoned, D24), and "no uploaded assets of any kind" (now a default, D44).
>
> D54 settles three more points that touch this contract. The plaza, the bridges and walk mode named below come after launch (item 3). Boot is staged: `Main.server` and `Main.client` start only what the current stage has implemented and list it in the file, and the full boot order below stays as the reference for Stage 2 (item 14). The `live` state key will also carry live config overrides from the server to the client's copy of Balance (item 30).

What the first playable build consists of, which module owns what, and the exact interfaces between them. General conventions and the foundation APIs (Net, DataService, MonetizationService, StateService, UI Kit) are in [[Architecture]]; this note adds the game layer on top. The rules themselves are already built and tested as pure modules (see [[Systems Map]]): **glue code never re-implements a rule, it calls `Shared/Logic/Game`.**

## Definition of done for v0.1
A person opens `build/game.rbxl` in Roblox Studio, presses Play, and can:
1. Spawn on their own floating yard in a ring of 8 around a dark Beacon tower.
2. See the Sunseed fire a beam, place the three free mirrors and a crystal, flip mirrors, and watch Glow count up.
3. Buy crystals, mirrors, a prism and a lens, upgrade crystals, move and pick up pieces, expand the yard.
4. Catch falling stars, fill the Beacon, see the Aurora double income.
5. Leave and come back to away earnings (works in Studio with an in-memory store).
6. Take a Sunrise at 20B and choose one of three yards.
7. Open a shop that lists the passes and products, with every id at 0 ("coming soon").

Not in v0.1: Atlas screen, Daily Beam, calendar, boards, Spark Posts, friend bonus, Hint, Meteor Showers, visiting tools, sound design, analytics dashboards.

## The one idea that keeps this small
The server holds a `Game.Session` per player and is the only writer. After every successful action it sends the player their whole `Game.Data` (a few hundred bytes). The client calls `Game.open` on a copy and gets an identical read-only session, so prices, caps, the beam and the Sunrise offers on screen are computed by the same code that the server enforces. Public facts about a yard are attributes on its plot model, so every client can draw every yard with the same pure functions.

## Time
- `now` passed to `Game` functions is always `os.time()` on the server (whole unix seconds; it is what gets saved).
- Anything a client counts down or extrapolates uses `Workspace:GetServerTimeNow()` on both sides.

## Save data (`DataService` template)
**D59 (pass 2):** the template is `ProfileSchema.TEMPLATE` (build/pass2/spec.md 3.1.2), schema version 0; `schemaVersion` is handled by the envelope.
```lua
ProfileSchema.TEMPLATE = {
	game = false,          -- false until the first yard is made, then Game.Data (Game.newData(userId, now)); never holds `board`
	receipts = {},         -- MonetizationService (unstarted); DataService.init asserts it (648-651)
	passGrants = {},       -- MonetizationService (unstarted)
	products = {},         -- StoreService (unstarted): [productKey] = times granted
	firstJoinAt = 0,       -- os.time() of the join that made `game`
	visits = 0,            -- joins that loaded this profile (+1 at join)
	playSeconds = 0,       -- whole seconds in game over all visits (added at finalize)
	lastLeaveAt = 0,       -- os.time() of the last finalize
	rounds = {             -- RoundHistory.History (3.2.1)
		poolVersion = 1,   -- BoardPool.VERSION when last repaired
		n = 0,             -- rounds finished (recorded), all visits
		started = 0,       -- rounds begun, all visits (n <= started)
		medals = { none = 0, bronze = 0, silver = 0, gold = 0, sun = 0 },
		played = { tight5 = {}, classic5 = {} }, -- board ids, least recently begun first, each at most once
		best = {},         -- [tostring(boardId)] = best points, integer 0..1000
		day = 0,           -- UTC day number that paidToday counts: math.floor(os.time() / 86400)
		paidToday = 0,     -- rounds paid in full on `day`
	},
	settings = { music = true, sounds = true },
	funnel = 0,            -- highest funnel step reported (3.7.2)
	funnelYard = {},       -- [milestone name] = true once reported (3.7.2: crystal2, crossed)
}
```
`storeName = "GlowyardProfiles_v1"`. `Game.Data` contains only string keys and plain values, so it saves as is.

## Remotes (`Shared/Net/RemoteNames`)
| Name | Kind | Direction | Arguments | Limit |
|---|---|---|---|---|
| `StateSync` | event | server → client | `(patch, removedKeys)` | existing |
| `GetState` | function | client → server | `() -> state` | existing |
| `Toast` | event | server → client | `(text: string, kind: string?)` | existing |
| `PromptPurchase` | event | client → server | `(kind: "pass" \| "product", key: string)` | 2/s, burst 4 |
| `Act` | function | client → server | `(action: table) -> Game.Outcome` | 10/s, burst 20 |
| `CatchStar` | event | client → server | `(starId: number)` | 4/s, burst 8 |
| `DismissAway` | event | client → server | `()` | 1/s, burst 2 |
| `Fx` | event | server → client | `(kind: string, payload: table?)` | — |

`Act` takes exactly the action tables documented above `Game.dispatch`. The handler checks only that the argument is a table with fewer than 8 keys; `Game.dispatch` validates everything else and never throws on bad input. A refused action returns `{ ok = false, reason = <Game.Reason> }`; the client turns the reason into a message.

`Fx` kinds: `"starCaught" { plot: number, x: number, y: number, charged: boolean, gain: number }` (sent to everyone), `"auroraStart" { ends: number }`, `"sunrise" { plot: number }`, `"species" { id: number }` (owner only).

## Private state (`StateService` keys, one player)
| Key | Value | Written |
|---|---|---|
| `ready` | `true` once the session exists | at load |
| `plot` | plot index 1-8 | at load |
| `data` | the full `Game.Data` table | at load, after every successful action, after any server-side grant, at Sunrise |
| `glow` | `{ value: number, rate: number, at: number }` — Glow, income per second with every live multiplier, and the server time of the sample | every second and with every `data` write |
| `live` | the `Accrual.Live` table currently applied | when it changes |
| `owns` | `{ [passKey]: true }` | at load and on purchase |
| `away` | `{ seconds, gain, full }` or absent | at load if away 60 s or more; removed by `DismissAway` |

The client shows `glow.value + glow.rate * (GetServerTimeNow() - glow.at)` between samples.

## Public world tree (created by the server at boot)
```
Workspace
└── Glowyard                      Folder
    ├── World                     Model   static scenery (sea, plaza, bridges, Beacon tower)
    ├── Beacon                    Model   attributes below; the tower's lit parts live in here
    └── Plots                     Folder
        └── Plot1 … Plot8         Model   pivot = yard origin (tile grid's local 0,0,0), facing the Beacon
            ├── Base              Model   slab, tiles, rocks, geodes, Sunseed — server-built, collidable, rebuilt on expand / Sunrise
            └── Spawn             SpawnLocation (invisible, on the porch)
```
Clients draw pieces, beams and stars into their own non-replicated folder (`Workspace.Glowyard.Plots.PlotN.Client`, created locally).

### Plot attributes
| Attribute | Type | Meaning |
|---|---|---|
| `Index` | number | 1-8, never changes |
| `OwnerUserId` | number | 0 when the plot is free |
| `OwnerName` | string | the owner's `DisplayName`, "" when free |
| `YardSeed` | number | 0 = starter yard |
| `YardSize` | number | 5-11 |
| `Layout` | string | `Layout.encode` text |
| `Rate` | number | base rate (no live multipliers); drives the light column |
| `Rays` | number | |
| `StarId` | number | 0 = no star; otherwise increases with every star on this plot |
| `StarX`, `StarY` | number | tile of the current star |
| `StarEnds` | number | server time at which it fades |

A free plot has `OwnerUserId = 0`, `Layout = ""`, `YardSize = 5`, `YardSeed = 0` and an empty Base.

### Beacon attributes
`Charges` (number), `Needed` (number, `Balance.beacon.chargesPerPlayer x players present`, at least one player's worth), `AuroraEnds` (server time, 0 when no Aurora).

## Coordinates
`YardBlueprint` works in plot-local studs: tile `(x, y)` is centred at `YardBlueprint.tileCenter(x, y)`, the slab top is local `Y = 0`. `WorldGen.plotTransform(index)` gives each plot's world position and yaw. A plot model's pivot is that transform, so `plot:GetPivot():PointToObjectSpace(worldPoint)` followed by `YardBlueprint.tileAt(local.X, local.Z)` turns a tap into a tile.

## Modules to build
Status and owners are tracked in [[Systems Map]]. Signatures below are the contract; private helpers are free.

### Pure (with specs)
```lua
-- Shared/World/WorldGen      static scenery as Blueprint data, previewable with tools/preview.luau
WorldGen.PLOT_COUNT = 8
WorldGen.plotTransform(index: number): { x: number, y: number, z: number, yaw: number }   -- yaw in degrees; the yard's porch faces the Beacon
WorldGen.scenery(): Blueprint.Blueprint                 -- sea, plaza ring, bridges, Beacon tower (dark)
WorldGen.beaconLights(fraction: number, aurora: boolean): Blueprint.Blueprint   -- the lit part of the tower for a charge level
WorldGen.spawnPoint(size: number): { x: number, y: number, z: number }          -- plot-local, on the porch

-- Shared/Logic/Stars         when and where stars fall; deterministic from an Rng
Stars.nextDelay(rng: Rng.Rng, first: boolean): number                 -- seconds until the next star (Balance.star); the first one comes early
Stars.pickTile(session: Game.Session, rng: Rng.Rng): (number?, number?)   -- an empty, non-rock tile inside the current yard; nil if the yard is full
Stars.isCharged(session: Game.Session, x: number, y: number): boolean     -- the beam passes through that tile right now
Stars.beaconNeeded(players: number): number
Stars.beaconCharge(charged: boolean): number                              -- 1, or 2 when charged

-- Shared/Logic/Entitlements  what a player's passes and perks do; never saved
Entitlements.live(owns: { [string]: boolean }, hasPlus: boolean, aurora: boolean): Accrual.Live
Entitlements.longLantern(owns: { [string]: boolean }): boolean

-- Shared/Logic/Goals         the goal chip: first unmet milestone for a session
Goals.current(session: Game.Session): { id: string, text: string, progress: number, target: number }
Goals.sunriseProgress(session: Game.Session): number                      -- 0..1 toward Balance.sunrise.threshold

-- Shared/Config/Catalog      filled in from the Monetization note, every id = 0
-- Server/Logic/ProfileEnvelope, Migrations, ReceiptLedger   as specified in Architecture
```

### Server glue
```lua
-- Server/Services/DataService, MonetizationService, Telemetry    as specified in Architecture

-- Server/Services/WorldService    builds Workspace.Glowyard and the Lighting setup once at boot
WorldService.init()
WorldService.plot(index: number): Model
WorldService.plots(): { Model }
WorldService.beacon(): Model
WorldService.rebuildBase(plot: Model, size: number, terrain: YardGen.Terrain?)   -- nil terrain = empty plot
WorldService.setBeacon(charges: number, needed: number, auroraEnds: number)      -- attributes + lit tower parts

-- Server/Services/YardService     sessions, plots, the Act remote, the one-second tick
YardService.init()
YardService.start()                                   -- hooks PlayerAdded / PlayerRemoving (and players already present)
YardService.session(player: Player): Game.Session?
YardService.plotOf(player: Player): Model?
YardService.live(player: Player): Accrual.Live        -- from Entitlements + the current Aurora
YardService.mutate(player: Player, fn: (session: Game.Session, now: number) -> ())   -- settle, run fn, publish; how every other service changes a session
YardService.publish(player: Player)                   -- push data + glow + plot attributes after a change
YardService.setAurora(active: boolean)                -- EventsService calls this; settles everyone first so the boost applies only from now
YardService.onOpened: Signal                          -- fire(player, session)
YardService.onClosing: Signal                         -- fire(player, session)
```
Join sequence (**D59**, build/pass2/spec.md 3.1.7), in order: skip a player already joined or joining → `GlowyardSave = "loading"` → if every plot is open or reserved: `GlowyardSave = "full"`, `ready = false`, the `FULL` line and a kick with `MESSAGE_FULL`, before any DataStore request → reserve a plot → `DataService.loadAsync` (yields; a kick, a leave or a close ends the join here) → if the player has left by then: release the profile (`task.spawn(DataService.releaseAsync, player)`) and stop → from here on nothing yields: `ProfileSchema.repair` → create `profile.game` with `Game.newData` (and `firstJoinAt`) if `false` → `visits += 1` → `YardService.open(userId, name, now, profile.game, profile.rounds)`, which runs `Game.open` and then `Game.collectAway` before the slot is in `slots` (if it finds no plot, which the reservation prevents: the `FULL` line, release the profile and kick) → set `player.RespawnLocation` → state keys `plot`, `settings`, `history`, and `away` if 60 s or more → publish → `ready = true` → `GlowyardSave = "ready"` → the `VISIT event=join` line → `onOpened` → `DataService.saveSoon` on a first visit. The plot is reserved **before** the load, `MonetizationService` is not called (it is unstarted), and `collectAway` runs inside `YardService.open` before the slot becomes visible to the tick.
Leave sequence (**D59**, build/pass2/spec.md 3.1.8): `finalize` (RoundService ends a touched round and brings an ended one home; settle) → profile counters → `onClosing` → free the plot → `DataService.releaseAsync`; the same `finalize` runs from `DataService.onReleasing` at close.
Every action and every grant goes: `Game.settle(session, now, live)` first, then the change, then `publish`. The profile table saved by DataService holds the same `Game.Data` table the session mutates, so there is nothing to copy back.

```lua
-- Server/Services/EventsService   stars, Beacon, Aurora
EventsService.init()
EventsService.start()
EventsService.startAurora(seconds: number)            -- also used by StoreService for a bought Aurora
```
One star at a time per occupied plot. A star is spawned from `Stars.pickTile`, announced through the plot's `Star*` attributes, and removed when caught or when `StarEnds` passes (then `Game.missStar`). `CatchStar(starId)` is accepted only from the plot's owner, only for the current `StarId`, only before `StarEnds`; the reward is `Game.catchStar(session, Stars.isCharged(...))` inside `YardService.mutate`. Charges go to the Beacon; when `Charges >= Needed` the Aurora starts for `Balance.beacon.auroraSeconds` and the surplus carries over.

```lua
-- Server/Services/StoreService    what each pass and product does, on top of MonetizationService
StoreService.init()
StoreService.start()                                  -- registers product handlers, serves PromptPurchase, keeps the `owns` state key current
```

```lua
-- Server/Main.server.luau         boot order (D59, as build/pass2/spec.md 6.3 (a) and (b) wire it)
Net.setupServer() → StateService → ToyWorld → DataService.init and start (BindToClose is bound before any join)
→ YardService → RoundService → SettingsService → FunnelService, each init then start
-- MonetizationService, WorldService, EventsService and StoreService stay unstarted (D59 item 10)
```

### Client glue
```lua
-- Client/Controllers/SessionController    the read-only mirror of the server's session
SessionController.init()
SessionController.start()
SessionController.session(): Game.Session?            -- rebuilt from the `data` key; nil until ready
SessionController.changed: Signal                     -- fire(session) after every rebuild
SessionController.glow(): (number, number)            -- extrapolated Glow now, income per second
SessionController.plot(): Model?                      -- the local player's plot
SessionController.act(action: { [string]: any }): Game.Outcome    -- yields; invokes Act; on refusal shows a Toast with a plain message
SessionController.owns(passKey: string): boolean

-- Client/Controllers/YardRenderer         draws pieces, beam and star for every plot from its attributes
YardRenderer.init()
YardRenderer.start()                                  -- watches Workspace.Glowyard.Plots; rebuilds a plot's Client folder when Layout / YardSize / YardSeed / Star* change
YardRenderer.tileToWorld(plot: Model, x: number, y: number): Vector3

-- Client/Controllers/BuildController      Yard View camera, tap-to-tile, the edit interaction
BuildController.init()
BuildController.start()
BuildController.setTool(kind: string?)                -- "mirror" | "crystal" | "prism" | "lens" | "tunnel" | nil; the HUD tray calls this
BuildController.tool(): string?
BuildController.toolChanged: Signal
BuildController.tapTile(x: number, y: number)         -- everything a tap on that tile of your own yard does; the input handlers call this, and so can tests
BuildController.selection(): (number?, number?)       -- selected tile on the local player's yard
BuildController.selectionChanged: Signal
BuildController.setYardView(on: boolean)
BuildController.yardViewChanged: Signal

-- Client/Controllers/FxController         Fx remote: bursts, number pops, Aurora sky
-- Client/UI/Theme, Kit, Toast             as specified in Architecture
-- Client/UI/Hud                           Glow and rate, goal chip, Beacon meter, piece tray, selected-piece bar, Expand, Sunrise, Yard View, Shop buttons
-- Client/UI/ShopPanel, AwayPanel, SunrisePanel
-- Client/Main.client.luau                 boot: StateController → SessionController → YardRenderer → BuildController → FxController → UI
```

## The edit interaction (touch first, mouse identical)
- Tap an **empty tile** with a tool selected: place that piece there. Take it from the bag if the bag has one, otherwise buy and place (`{ type = "place", code }` or `{ type = "place", kind }`). New mirrors and prisms start at orientation 0.
- Tap a **mirror or prism**: flip it. This is the most common action and must be one tap.
- Tap any **other piece of yours**, or long-press a mirror: select it. The selected-piece bar offers Upgrade (crystals; shows the price), Move (then tap the destination), Pick up.
- Tap a **star**: `CatchStar`.
- Tap an empty tile with no tool: clear the selection.
- The tray shows, for each kind, the price of the next one and `owned / cap`, greyed out when locked or at the cap. All of it comes from `Game.price`, `Game.owned` and `Costs` on the mirror session.
- Editing is only possible on your own plot. Yard View is a fixed angled top-down camera over your yard; leaving it returns to the normal character camera.

## Clarifications settled while scaffolding (2026-12-15)
The skeleton pass turned this note into typed module files and had to settle what the prose left open. These are now part of the contract; the skeletons in `src/` are the exact signatures.
- **Pure modules under `src/server/Logic` require nothing from `src/shared`.** In the DataModel, ServerScriptService and ReplicatedStorage share no parent folder, so a relative string require between them would pass every check here and fail in Roblox. `ProfileEnvelope`, `Migrations` and `ReceiptLedger` keep the small helpers they need (a deep copy, a reconcile) private to the file.
- **Client modules require each other through `script.Parent`,** never through `game.StarterPlayer`: the running copies live in PlayerScripts, and requiring the originals would load a second set of modules.
- **Signals carry typed payloads:** `DataService.onLoaded / onReleasing (player, profile)`, `MonetizationService.onPassOwned (player, key)`, `YardService.onOpened / onClosing (player, session)`, `SessionController.changed (session)`, `BuildController.toolChanged (kind?)`, `selectionChanged (x?, y?)` with nil, nil when cleared, `yardViewChanged (on)`.
- **Panels:** `ShopPanel`, `AwayPanel` and `SunrisePanel` each have `init()`, `open()`, `close()` and `isOpen()`; `AwayPanel.close()` also fires `DismissAway`. `Hud` and `Toast` have `init()` only. `FxController` has `init()` and `start()`.
- **Kit** props for label, button and progress bar take an optional `name`, because every interactive element needs a stable Name.
- **Boot:** `Main.client` runs every controller `init()` in contract order, then the UI `init()`s (Toast, ShopPanel, AwayPanel, SunrisePanel, Hud), then every controller `start()`. `Main.server` holds the DataService config inline (store name, the save template above, no migrations yet); `WorldService` has no `start()`.
- **`default.project.json`** pins `Workspace.StreamingEnabled = false`: every client must see every plot and its attributes.
- **`WorldService.plots()`** returns plots in index order.
- **`Shared/Logic/ShopRules`** (pure, added by the store work): what a Time Skip is worth right now, the daily Time Skip guard, the bought-Aurora queue cap, and the Starter Kit allowance. The server enforces it and the shop greys out buttons with the same functions. Its records are saved under `profile.store`.

## Rules for everyone building this
- Never compute a price, a reward or a rate outside `Shared/Logic`. If a rule is missing, add it to a pure module with a spec.
- The server validates; the client only asks. Nothing a client sends is trusted beyond what `Game.dispatch` checks.
- Every id in `Catalog` is 0. The game must run completely with zeros, in Studio without DataStore access.
- Mobile first: 44 px touch targets, nothing that needs hover or a keyboard.
- No uploaded assets of any kind. Parts, UI objects and the sounds that ship with the Roblox client only.
- Every button and panel has a stable `Name`, and every input handler ends in a plain function (`BuildController.tapTile`, a button's `Activated`), so the headless runtime can drive the game without a screen.
- A module is done when `tools/verify.sh` passes and, for pure modules, its spec covers it.
