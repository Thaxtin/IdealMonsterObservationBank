# Ideal Monster Observation Bank

**Status:** v0.2.38 — current build 0.2.38, the reconciliation fix build. Sharing hardened end to end: records too big for one addon message (the richest ones — measured 24 of 779 real bank records over the 255-byte wire cap) now travel in parts and arrive whole, a failed send keeps its delta instead of losing it silently, incoming numbers are validated before they merge, and swaps are accepted on group and guild channels only. Tooltip lines stay off protected tooltips. Builds on v0.2.37, the publish build: the full Ideal family standard, the test log removed for shipping, and the About page naming the published family.

Ideal Monster Observation Bank — quietly learns the truth about WoW Forever mobs: what they cast, what they drop, and whether they run — from real fights, and banks it for your tooltips.

IMOB runs in the background while you play and writes down what mobs actually do — whether they cast, their type, health where the game shows it, drops and coin, where they live, whether they run, call for help, or enrage — learned from real play in WoW Forever, never copied from Classic or Retail data. (Some facts WoW Forever keeps secret — enemy spell names and damage numbers among them — IMOB does not pretend to know.) Banked facts appear in the mob's tooltip, each kind behind its own tick box in the options, with sensible defaults out of the box.

Sharing is opt-in, never on by default: the first-run screen explains it, and turning it on swaps deposits with group and guild members running IMOB, so your IMOB bank can know a mob before you have ever met it. IMOB collects mob facts only — never anything about you or your character.

Open the options with `/imob` or the spyglass button by your minimap. A Titan Panel readout shows your IMOB bank at a glance, if you run Titan.

## Changelog

See CHANGELOG.md. The same notes appear in the addon's What's New tab.

## Reporting a problem

```
Reporting a problem? Copy this and fill it in — and post it in CurseForge Comments:
Version:
What happened:
What you expected instead:
Screenshot or error text, if you have it:
Mob name:
What your bank shows for it, if anything:
```
