# Ideal Monster Observation Bank

**Status:** v1.1.7 — current build 1.1.7, for WoW Forever 1.60.1.

**Ideal Monster Observation Bank (IMOB) — the truth about mobs, learned from real play.**

IMOB runs in the background while you play and writes down what mobs actually do — whether they cast, their type, health where the game shows it, drops and coin, where they live, whether they run, call for help, or enrage — learned from real fights in WoW Forever, never copied from Classic or Retail data. Banked facts appear in the mob's tooltip, so your bank can know a mob before you have ever met it. No libraries, no dependencies. MIT License — Copyright (c) 2026 Thaxtin (see `LICENSE`). Release notes: see `CHANGELOG.md`.

IMOB is honest about what it cannot know: some facts WoW Forever keeps secret — enemy spell names and damage numbers among them — and IMOB does not pretend to know them. What it banks, it saw.

## What it does

- **Learns from real play:** casts (that a mob casts at all), creature type and family, rare / elite / boss standing, level range, health and mana where the game shows them, drops with counts, coin, vendor value, XP, zones seen, and beast facts — tameable, diet, and the pet ability a tameable carries.
- **Warns you in the tooltip:** mobs that run at low health, call for help, or enrage get a warning line at the top of their IMOB block, where you will see it before the fight teaches you.
- **Every fact behind its own tick:** the Options page lists each kind of line IMOB can add to a tooltip; turn off the ones you do not want. Sensible defaults out of the box — no setup required.
- **A bank you can browse:** the panel's Bank tab holds your whole collection — search it, pick any mob, and read its banked facts, rendered exactly as the tooltip shows them. Read-only: nothing in the bank can be edited or deleted from the panel.
- **Drop percentages that mean something:** once a mob has been looted enough times, its drops carry real percentages, and an auction line appears when Auctionator, AuctionMaster, Auctioneer or TSM is running — labelled with its source, never banked.
- **Your own kills counted:** the counts line shows how many of a mob's kills were yours.

## Sharing

Sharing is on by default. Your deposits swap quietly with group and guild members who also run IMOB with sharing on — counts merge, ranges widen, and the bank grows faster than any one player could grow it alone. Prefer to keep your bank private? Untick "Share my deposits with group and guild" in Options, or on any right-click menu — once off, it stays off. IMOB collects mob facts only — never anything about you or your character. `/imob share` switches it too.

## Use

- `/imob` — open the panel (it opens on the Bank tab). `/imob about` and `/imob news` open it at those tabs.
- The spyglass button by your minimap does the same; drag it around the ring, and hide it from the tick in the panel if you prefer — `/imob` always opens the panel either way.
- IMOB has its own small bar showing "IMOB: N" — hover it and the tooltip says what the number counts. It snaps end to end with other Ideal bars; untick "Show bar" in Options if you prefer it gone.
- If you run Titan Panel, the same readout shows on the Titan bar.

## Installation

**With an addon manager:** install Ideal Monster Observation Bank and pick the **WoW Forever** version.

**Manually:** unzip so the `IdealMonsterObservationBank` folder sits in `World of Warcraft/_forever_/Interface/AddOns/`, with `IdealMonsterObservationBank.toc` inside that folder. In game: AddOns list → enable **Ideal Monster Observation Bank**. It loads only on WoW Forever (interface 16001).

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
