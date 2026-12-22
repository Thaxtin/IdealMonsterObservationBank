# Ideal Monster Observation Bank

**Status:** 1.0.1 — current version, for WoW Forever 1.60.1. Live on [CurseForge](https://www.curseforge.com/wow/addons/ideal-monster-observation-bank) · [Wago](https://addons.wago.io/addons/ideal-monster-observation-bank) · [WoWInterface](https://www.wowinterface.com/downloads/info27406-IdealMonsterObservationBank.html).

**The truth about mobs, learned from real play.**

Ideal Monster Observation Bank is lightweight — no libraries, no dependencies. It is designed specifically for WoW Forever, not a port: everything in its bank was learned from real fights in Forever, never copied from Classic or Retail data. It works out of the box on sensible defaults, no setup required — and if you like to tinker, every kind of fact it can show sits behind its own tick.

## Description

### What it does

IMOB runs in the background while you play and writes down what mobs actually do. Banked facts appear in the mob's tooltip, so you can know a mob before you have ever met it: whether it casts, what it drops, what a kill is worth, and — at the top of the block, where you will see it before the fight teaches you — whether it runs at low health, calls for help, or enrages.

Your bank also grows faster than any one player could grow it alone. With sharing on, deposits swap quietly with group and guild members who run IMOB, and the whole collection is yours to browse in the panel whenever you want to check what a mob is known to drop.

### Features

- **Learns from real play:** casts (that a mob casts at all), creature type and family, rare / elite / boss standing, level range, health and mana where the game shows them, drops with counts, coin, vendor value, XP, zones seen, and beast facts — tameable, diet, and the pet ability a tameable carries.
- **Warnings before the fight:** mobs that run at low health, call for help, or enrage get a warning line at the top of their IMOB block.
- **Drop percentages that mean something:** once a mob has been looted enough times, its drops carry real percentages, and an auction line appears when Auctionator, AuctionMaster, Auctioneer or TSM is running — labelled with its source, never banked.
- **Your own kills counted:** the counts line shows how many of a mob's kills were yours.
- **Every fact behind its own tick:** the Options page lists each kind of line IMOB can add to a tooltip; turn off the ones you do not want.
- **A bank you can browse:** the panel's Bank tab holds your whole collection — search it, pick any mob, and read its banked facts, rendered exactly as the tooltip shows them. Read-only: nothing in the bank can be edited or deleted from the panel.
- **Sharing, only if you choose it:** deposits swap with group and guild members who also run IMOB with sharing on — counts merge, ranges widen, and the bank grows from everyone's fights.

### How it works

IMOB collects while you play; there is nothing to start and nothing to feed it. Hover a mob and its banked facts join the tooltip. The first time IMOB runs, a screen explains sharing and asks — sharing is opt-in, never on by default, and IMOB collects mob facts only, never anything about you or your character. Change your mind any time: `/imob popup` reopens the choice, and `/imob share` switches it.

`/imob` opens the panel, on the Bank tab; `/imob about` and `/imob news` open it at those tabs. The spyglass button by your minimap does the same — drag it around the ring, and hide it from the tick in the panel if you prefer. If you run Titan Panel, a readout shows your bank at a glance: "IMOB: N mobs banked".

IMOB is honest about what it cannot know. Some facts WoW Forever keeps secret — enemy spell names and damage numbers among them — and IMOB does not pretend to know them. Health shows only where the game shows it, and drop percentages appear once a mob has been looted enough times for them to mean something. What it banks, it saw.

**With an addon manager:** install Ideal Monster Observation Bank and pick the **WoW Forever** version. **Manually:** unzip so the `IdealMonsterObservationBank` folder sits in `World of Warcraft/_forever_/Interface/AddOns/`, with `IdealMonsterObservationBank.toc` inside that folder. In game: AddOns list → enable **Ideal Monster Observation Bank**. It loads only on WoW Forever (interface 16001).

## The Ideal Family

More from Thaxtin: https://www.curseforge.com/members/IdealThaxtin

- **Ideal Reminder System (IRS)** — Buff, weapon-enchant and item reminders for WoW Forever. Auto class presets, party Soulstone tracking, and click-to-add custom reminders — no IDs to type.
- **Ideal Dungeon Level Explorer (IDLE)** — dungeon timing at a glance: the level you can pick up ALL of a dungeon's quests, and the level you can realistically complete them all. Opens from its minimap button (the Dungeon Finder eye).
- **Ideal Gold Overview, Live Display (IGOLD)** — Your gold, day by day: today's net, yesterday, this week and this month, every character's balance and the all-characters total.
- **Ideal One-Click Purveyor, Evaluator & Net (IOPEN)** — Shows whether the profession items in your bags are worth more disenchanted or sold — labelled prices on every bag tooltip, and one click to process them.

## Bug Report Template

```
Reporting a problem? Copy this and fill it in — and post it in CurseForge Comments:
Version:
What happened:
What you expected instead:
Screenshot or error text, if you have it:
Mob name:
What your bank shows for it, if anything:
```
