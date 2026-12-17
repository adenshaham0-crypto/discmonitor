---
tags: [glowyard, design, art]
status: v0.2
updated: 2026-12-15
---
# World and Visual Language

Everything is created by code, and by default from primitive parts. Part of [[Game Design Document]].

## What changed on 2026-12-15
- **Primitives are a default, not a rule (D44).** The world stays generated from code, because that is what lets the whole game be built from Git. But once Studio is connected, Studio's generation tools and Creator Store audio may be used where primitives look poor. Creative direction (references, style) is decided by the owner and me, never left to a generator.
- **Sound comes from the Creator Store audio library (D44),** not from generation.
- **Look is a gate item, not an afterthought (D52).** Before any art pass:
  1. the owner supplies or approves 5-10 reference images (step O7 in [[Owner Track]]);
  2. I write a one-page art spec: palette, materials, lighting;
  3. all UI goes through one Theme module;
  4. Yard Toy testers are asked whether it looks like a finished game.
- **The Yard Toy is greybox on purpose:** plain shapes and no art. It tests whether a person can read the beam and wants to keep going, not whether the game is pretty.

Why the look is a gate: an honest post-mortem of a Claude-built game, [6 Mistakes That Killed My Roblox Game (I Built It With Claude)](https://www.youtube.com/watch?v=ccZnA-t0JDc), reports that the first player comment was "just AI slop" because the menus looked undesigned, and that the phone layout was broken.

The style, palette and pieces below are my starting proposal, written before any of this. They become the art spec only after the owner has picked or approved references. The art pass happens inside Stage 2: after the Stage 1 gate passes, and before the device gate and the store page (D54 item 6 in [[Decisions]]).

## Style: neon on midnight
Dark surfaces let Neon parts and one Bloom effect do the work. That is what blocks, balls, wedges and cylinders are best at, so the constraint becomes the look.

## Palette
| Role | Colour |
|---|---|
| Sea and slabs | near-black indigo |
| Beam (default) | warm gold |
| Trim and UI accent | cyan |
| Crystal tiers 1-16 | a ramp from soft white through green, cyan, blue, violet, magenta to gold (`Shared/Config/Palette`) |
| Good / warn / bad | green / amber / red |
| Purchases | a single gold, used nowhere else |

**Polish pass 1 (D57, 2026-12-16).** The full art spec is build/polish/spec.md section 2. Palette roles it adds: `seaDeep`, `seaSheen`, `glint`, `underglow` (the sea and the pool under the island); `islet`, `isletDark`, `lantern` (the islets); `brass` (the Sunseed cage); `arena` (violet, round mode); `ember` (the timer when hot); `textSoft`, `ink`, `panelTop`, `panelBottom`, `panelEdge`, `primaryDeep` (the UI skin); `ghost` (the onboarding mirror); `haze`, `hazeDecay`, `gradeTint`, `gradeTintRound`, `moonShift` (lighting and post). (`nightFill`, meant for Lighting.OutdoorAmbient, was dropped before the DEV publish: with GlobalShadows off the engine ignores OutdoorAmbient. Spec 12.2, R5.)
Yellow discipline: `beam` is the world's light only; `sunseed` is the Glow currency (Sunseed, sun-dots, Glow icon); `gold` is the gold medal or the top tier only; the timer no longer uses `warn` and turns `ember` when hot. Every colour meaning also has a shape: medals carry letters (B, S, G, SUN), the hot timer pops each second, and Glow always sits next to its sun icon. In the scene, the sea is a SmoothPlastic slab with a ForceField sheen, there is no Sky object (the camera never sees above the horizon), and Lighting's ClockTime, Ambient and GlobalShadows stay as the project file sets them.

## Scene
- **Lighting:** night, deep indigo ambient, a purple haze, one Bloom. All created in code.
- **Glass Sea:** one very large dark slab. (Glass reflectance does not mirror other parts on Roblox; the sea is simply dark.)
- **Sky:** a few hundred tiny neon balls on a far dome, placed from a fixed seed on each client.
- **Yards:** 8 slabs in a ring around the Beacon. Each is a dark block with thin neon trim and wedge keels underneath so it reads as a floating island. The island is as big as the current yard plus a porch for the Sunseed, and grows when the yard expands. Tiles are 6 x 6 studs in a subtle two-tone checker.
- **Beacon:** a tall tapering tower of stacked cylinders at the centre, dark until charged.
- **Plaza:** a ring walkway round the Beacon with the leaderboards, joined to each yard by a glass bridge.

Not all of this is built at once. Stage 1 - Yard Toy draws one yard. Stage 2 - Thin public build draws eight plots in a minimal ring with no plaza features. The plaza, the bridges and walk mode come after launch (D54 item 3). In Stage 2 the avatar spawns at its own yard, and nothing is built for walking around. The boards are deferred to updates after launch (D40).

## Pieces
- **Sunseed:** a neon ball in a slowly turning cage of thin gold cylinders, with the yard's one point light.
- **Beam:** thin neon cylinder segments along the traced path, with a bright bead running the route every two seconds.
- **Mirror:** a thin glass slab at 45° with neon edge strips on a pedestal.
- **Crystal:** a cluster of 3-5 stretched blocks capped with wedges, shape seeded per crystal so no two match. Dull glass when unlit, Neon when lit, coloured by tier.
- **Geode:** a rough dark shell of wedges with a glowing seam; opens when its species wakes.
- **Prism:** two wedges forming a triangular glass prism. **Lens:** an upright glass disc with a neon rim. **Tunnel:** two small gates. **Rock:** dark wedge clusters.
- **Light column:** a translucent neon cylinder above each yard; its height shows the yard's rate. Built in Stage 2, as the cheap ambient sign that other people are there (D54 item 22).
- **Glim:** a small neon ball with two wedge wings and a dot eye. Glim says nothing in the Toy. Whether Glim returns is decided in Stage 2, with the art pass (D54 item 23).

### The beam has to explain itself
These are part of the Yard Toy, because a player who cannot read the beam cannot play (D27):
- **Strength is visible.** The beam's strength is drawn as brightness or width, so a player can see where it is strong without reading a number.
- **The end has a marker.** Where the beam stops, something shows that it stopped there.
- **An unlit crystal looks like it is waiting,** not like it is broken or switched off.
- **A crossed crystal looks different.** A crystal lit from two directions pays twice, and it must look different from one lit once. This is what the crossing lesson in the first two minutes points at.

Whether strength is brightness, width or both, and what each of these looks like exactly, is not decided yet. It gets settled in the real engine while the Toy's first chunk (render the yard and beam from state) is built, and on a phone, not in a PNG.

## First renders
Made by `tools/scenes/yard.luau` and `tools/preview.luau` from the same data the game will build from. The software renderer has no glow or transparency, so the real thing will be softer and brighter.

A 9x9 yard at tier 9, laid out by the solver. The beam is thick where a lens has focused it and thin on prism branches:

![[yard-9x9.png]]

The starter 5x5 yard:

![[yard-5x5-starter.png]]

## Budgets (phones first)
- One point light per yard, not one per crystal. No per-crystal Highlights.
- Other players' yards render at reduced detail from a distance (slab, beam path, column).
- Pieces are pooled and reused; beam segments are rebuilt only when the layout changes.

## Quick preview before the engine run
World generators return plain Blueprint data. `tools/preview.luau` renders any Blueprint to a PNG, so layout, scale and palette can be reviewed here in seconds. Renders go in `Attachments/`. See [[Testing Without Studio]]. This is a quick check, not proof: a look counts as checked only when it has been seen in real Roblox (D23, [[Real Engine Testing]]), and nothing has been yet.

## UI
Code-built: dark translucent panels, thick rounded corners, a chunky stroke, large text, one accent colour. All of it goes through one Theme module (D52). Sound effects come from the Creator Store audio library (D44). Every action also has a visible response, and the Toy is tested with sound off.
