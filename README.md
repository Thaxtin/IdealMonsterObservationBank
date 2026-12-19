# Ideal Monster Observation Bank

**Status:** v0.2.45 — current build 0.2.45, the family scrollbar build. IMOB's four scrollbars are skinned to the family's own recipe — the one IRS's hand-rolled lists use: a bare bar 10 wide, no framed track, a plain dim-gold thumb — so they read like the rest of the family's bars instead of the stock template's chunky framed one. The skin rides the same helper that hides the arrow buttons and is reasserted at the same refreshes; hide-when-fits, wheel and drag are untouched. Builds on v0.2.44, the plain scrollbar fix. 0.2.43 hid the stock template's arrow buttons once, at creation — and this client's template brought them back on its own refreshes, as Thaxtin's screenshot showed. The hide is now reasserted at every refresh IMOB already runs — the What's New and About sizing passes, the Bank name list and fact pane refreshes — so the bars stay plain. Builds on v0.2.43, the plain scrollbar build. IMOB's scrollbars go plain: the stock scroll template's up and down arrow buttons — which no other Ideal addon shows, IRS and IDLE hand-rolling plain bars — are hidden on all four of IMOB's scroll frames (What's New, About, the Bank name list and the Bank fact pane), and the thumb reclaims the track the buttons reserved where the template anchored it to them. Everything else about the scrolls is untouched: hide-when-fits, wheel and drag all work as before. Builds on v0.2.42, the tab order build. The Bank tab stands first to the left of the tab row — Bank, Options, What's New, About — and the panel opens on it: the bank is the addon's front door now, and the statement card at the top of the tab reads fresh on open. Nothing else moves. Builds on v0.2.41, the statement move build. The bank statement card moves from the Options page header to the top of the Bank tab, above the search box, the name list and the fact pane — the statement heads the bank it describes; the search, list and pane give up the card's height from their own frames, and the panel keeps its size. Where the card sat on Options, a GENERAL SETTINGS separator — the same drawn-diamond construction as the tooltip-ticks heading — now stands over the three behaviour ticks, and the Options content slides up to fill the space. The card itself is unchanged: same framed crimson construction, same four rows, same figures. Builds on v0.2.40, the Bank tab fix build. Two fixes from live use of the Bank tab: the fact pane steps right, clear of the name list's scrollbar, so its text no longer crowds the list; and the pane follows the search — when the mob you were reading is filtered out, the pane moves to the first mob the search leaves standing instead of showing the old one, and an empty search shows the pane's hint rather than stale facts. Builds on v0.2.39, the Bank tab build. The panel gains a fourth tab, Bank: search the whole bank, pick any mob, and read its banked facts in the panel — rendered through the same line builder the mob tooltip uses, so the pane and the tooltip can never disagree. The tab is read-only (no edit or delete anywhere on it) and its search and selection are session-only. Also in that build: the tooltip's pale-green lines move to the family tiers (the drops header in landmark gold, the fact lines in body cream), the Kind line colours only its classification rider (Elite, Rare Elite and Boss in gold, Rare in silver), the minimap right-click menu loses its hide entry (the panel tick is the only hide), and the minimap tooltip orders its clicks left, drag, right. Builds on v0.2.38, the reconciliation fix build, and v0.2.37, the publish build.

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
