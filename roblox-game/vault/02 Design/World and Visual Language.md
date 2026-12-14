---
tags: [glowyard, design, art]
status: v0.2
---
# World and Visual Language

Everything is created by code from primitive parts. There are no meshes, images or sounds to upload. Part of [[Game Design Document]].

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

## Scene
- **Lighting:** night, deep indigo ambient, a purple haze, one Bloom. All created in code.
- **Glass Sea:** one very large dark slab. (Glass reflectance does not mirror other parts on Roblox; the sea is simply dark.)
- **Sky:** a few hundred tiny neon balls on a far dome, placed from a fixed seed on each client.
- **Yards:** 8 slabs in a ring around the Beacon. Each is a dark block with thin neon trim and wedge keels underneath so it reads as a floating island. The island is as big as the current yard plus a porch for the Sunseed, and grows when the yard expands. Tiles are 6 x 6 studs in a subtle two-tone checker.
- **Beacon:** a tall tapering tower of stacked cylinders at the centre, dark until charged.
- **Plaza:** a ring walkway round the Beacon with the leaderboards, joined to each yard by a glass bridge.

## Pieces
- **Sunseed:** a neon ball in a slowly turning cage of thin gold cylinders, with the yard's one point light.
- **Beam:** thin neon cylinder segments along the traced path, with a bright bead running the route every two seconds.
- **Mirror:** a thin glass slab at 45° with neon edge strips on a pedestal.
- **Crystal:** a cluster of 3-5 stretched blocks capped with wedges, shape seeded per crystal so no two match. Dull glass when unlit, Neon when lit, coloured by tier.
- **Geode:** a rough dark shell of wedges with a glowing seam; opens when its species wakes.
- **Prism:** two wedges forming a triangular glass prism. **Lens:** an upright glass disc with a neon rim. **Tunnel:** two small gates. **Rock:** dark wedge clusters.
- **Light column:** a translucent neon cylinder above each yard; its height shows the yard's rate.
- **Glim:** a small neon ball with two wedge wings and a dot eye.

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

## How it gets checked without Studio
World generators return plain Blueprint data. `tools/preview.luau` renders any Blueprint to a PNG, so layout, scale and palette are reviewed before Roblox Studio is ever opened. Renders go in `Attachments/`. See [[Testing Without Studio]].

## UI
Code-built: dark translucent panels, thick rounded corners, a chunky stroke, large text, one accent colour. Sound is limited to the few effects that ship with the Roblox client, so every action also has a visible response.
