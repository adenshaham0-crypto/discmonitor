---
tags: [glowyard, launch, checklist]
status: not started
---
# Publishing Checklist

Steps only the account owner can do. I cannot do any of these from the build environment. Rules behind them: [[Monetization and Policy (Dec 2026)]].

## Before first publish
- [ ] Search Roblox for "Glowyard". If a game already uses the name, pick another before any icon or thumbnail work.
- [ ] Install [Rojo](https://rojo.space) and Roblox Studio. From `roblox-game/`, run `rojo build default.project.json -o Glowyard.rbxl` and open the file in Studio (or `rojo serve` with the Studio plugin).
- [ ] Playtest in Studio. Expect problems: nothing has run inside Roblox yet.
- [ ] Publish to a new experience. Keep it private while testing.
- [ ] Game Settings → Security: enable **Studio access to API services** (needed to test saving).
- [ ] Game Settings → Avatar: set **R15 only** (required for the better US 18+ cash-out rate).
- [ ] Set maximum players per server to **8**.

## Account requirements
- [ ] Account in good standing, age-checked, at least 2 days old (needed to release at all).
- [ ] Turn on 2-step verification.
- [ ] Complete the Content Ratings questionnaire accurately (target: Minimal).
- [ ] To reach players under 16: verified account, 2FA, the questionnaire, and either Roblox Plus/Premium for two months or the refundable 1,000 Robux publishing fee. The game then needs 100 plays by highly engaged age-checked 16+ players within 60 days.

## Store items
Create each on Creator Hub → Monetization, then paste its id into `src/shared/Config/Catalog.luau`. Suggested prices are in [[Monetization]]; leave Managed Pricing on.
- [ ] Pass: Double Glow
- [ ] Pass: Long Night Lantern
- [ ] Pass: Spectrum Pack
- [ ] Pass: Blueprint Book
- [ ] Product: Starter Kit
- [ ] Product: Light the Beacon
- [ ] Product: Time Skip 15 min
- [ ] Product: Time Skip 1 hour
- [ ] Product: Time Skip 8 hours
- [ ] Buy each once on a test account and confirm it is granted exactly once, including after rejoining.

## Store page
- [ ] Icon and at least 3 thumbnails (screenshots from the game; thumbnail personalisation on).
- [ ] A short authentic gameplay video.
- [ ] Description with no off-platform links or handles.

## First week
- [ ] Watch daily: play-through rate, first-play bounce, 5-minute survival, day-1 retention, session length.
- [ ] Fix the first-minute funnel before touching the shop.
- [ ] Nominate for the Standout Games sort once it looks finished.

## Later (2,000 monthly visitors)
- [ ] Enable rewarded video and immersive ads (needs ID verification and 2FA).
