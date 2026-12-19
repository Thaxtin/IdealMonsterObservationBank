# Changelog — Ideal Monster Observation Bank

## 0.2.19
The capture build (the MobInfo2 capture audit, research_notes/imob-mi2-capture-audit-20261219.md — every MI2 fact judged against Forever, proven against Thaxtin's own 1,500-record MI2 bank; HQ gate-agreed the adopt list; Thaxtin's rulings 2026-12-19 settled the flagged items). What lands: the era counters (loots, empty loots, presence-per-loot pdrops, era copper, era vendor value, skins/pskin — matched pairs from this build forward, never backfilled, never seeded from kills; windows counted before the slot loop so empty loots register; a source-GUID reopen guard); drop percentages (presence ÷ era loots, shown at loots ≥ 10, capped at 100 by construction) on drops and skinning yields; quality banking per slot with coloured drop names and a gated Loot quality overview line; cloth-loot count; vendor item value (C_Item.GetItemInfo sell price × slot quantity, item IDs banked alongside) and the derived Value (average) line; the era coin average replacing the money-event average (the audit's denominator fix); auction value at display time only — borrowed from the player's installed pricing addon (IOPEN's four studied provider routes, one provider per line, labelled, never banked, never shared); XP per kill banked as a range off the XP line that already credits kills (the settled exclusion reopened by Thaxtin's ruling), with a derived # to level line; mana max and creature class at sighting; per-zone coordinate bounding boxes (local only — no wire field, by design); first/last kill timestamps; Mining/Herbalism gather windows separated into gatherDrops. Sharing wire grows by APPEND: fields 20–37 carry the era set (legacy 19-field messages merge legacy facts only). New tooltip ticks: Mana, What a kill is worth, XP per kill — all default on. What did NOT land, by the audit's verdicts: damage, DPS, resists and MI2's immunities are port fiction on this client (zero of 811 records in the live bank; MI2 itself force-disables them here), and the Threat line is the base tooltip's own, not a fact. The test log stays (test vehicle).

## 0.2.18
The About growth, on Jason's fit ruling (2026-12-19, HQ: the About page SCROLLS). The family section grows from two entries to all eight other Ideal addons, verbatim from the completed master (about-tab-master.md) in the master's order — IGROW, ITCH, IMAGE, IGOLD, IOPEN and IGUI join IRS and IDLE; IMOB never lists itself, IPROBE never appears. The page rides a UIPanelScrollFrameTemplate scroll frame on IGUI's proven shape (scroll child, text sized to the child on every show, clamped mouse wheel): the panel keeps its size, the canonical content stays whole, nothing shortened or shrunk. This closes the last item of the 0.2.17 consultation pass. The test log stays (test vehicle).

## 0.2.17
The publish-aimed polish pass (Thaxtin's direction, 2026-12-19; HQ consulted before building, per his instruction — one pass for every outstanding basics item). Built here: (1) the tooltip tidy settled with Thaxtin against MobInfo2's block — the Drops line shows items only (coin piles filtered out via the new shared MoneyKeyCopper test; they already have the Coin (average) line), most-seen first, at most four named with the rest counted ("+N more"), one line never wrapped; "Seen in" becomes a double line in the same column as Coin/Levels; the strict money test is unchanged, now shared between the filter and the average. (2) The Titan "Ideal" category, on IGOLD's proven mechanism: two independent guarded inserts (category global + AceLocale display field, each insert-only-if-absent, never coupled) inside Titan.lua, registry category "Information" → "Ideal"; no X-Category in the .toc. Riding the ruling: the About family-section growth to the eight canonical lines is settled in content and builds the moment Thaxtin's About-fit ruling lands (scroll vs grow vs shorten — HQ's consultation, 2026-12-19); it is not in this build. The test log stays (this build is the test vehicle); stripping it is the publish step. Amended before push at Thaxtin's direction (his one screenshot was a thin sample): the tooltip gallery study (research_notes/imob-tooltip-gallery-20261219.md — MobInfo2's full source, TipTac, Questie, RareScanner, VendorKindTooltip) mostly confirmed the tidy and landed three adopts, folded in here: the warning lines move to the very top of the block, directly under the header (MI2 puts its loudest facts on the tooltip's own line 2, which the append-only rule bars — the top of our block is the loudest slot we own); drop item names trim at 30 characters; "Seen in" names two zones and counts the rest. The study's one open consideration — drop percentages — is NOT adopted: IMOB banks no loots counter (kills are not loots), so a percentage would be a dressed guess; it waits on Thaxtin's data call.

## 0.2.16
HQ panel-basics desk-check round (2026-12-19, from Thaxtin's live catches on IGOLD 0.3.8). Two of the four points were clean on IMOB's desk (movable panel; About verbatim against the master, MIT line and both canonical family entries present). Two were gaps, fixed here: (1) the panel watermark now textures IdealMark.tga — copied byte-for-byte from IDLE — under HQ's watermark carve-out: the ghost is the line-drawn mark on every family panel (IRS and IDLE ship it), because the coloured seal 0.2.13 used carries an opaque crimson field and renders at ghost alpha as a faint red square (Thaxtin's live catch on IGOLD); the seal stays the .toc icon, its proper surface. (2) The three tabs and the Close button had backdrop faces but no mouse highlight; they now carry the same gold-wash highlight as the panel's other buttons. Suite pins updated: the watermark texture and the mark's checksum are pinned, and the panel's highlight count is pinned so a face without a highlight fails the build.

## 0.2.15
Fix (code-proven from Carol's BugGrabber, surfaced by the Lab, 2026-12-19): two more unguarded uses of game strings, the family's known shape. GetRecord compared and indexed names directly — a secret name from an unguarded caller threw (0.2.10 line 191, counter 54); every name now routes through the one string guard before the bank is touched. The monster-emote branch called string methods on the raw event text and the handler looked the sender up unguarded — a protected mob's emote text arrives secret and threw (0.2.10 line 1644, counter 15); both args and the handler's own inputs now pass the guard first, and a protected emote is simply not learned from, which is the standing contract for protected values. Suite pins added for both routes.

## 0.2.14
Fix (code-proven from Carol's test log, 2026-12-19): PlainString's empty-string comparison could throw on a protected string the secret check had not flagged — the error was always contained by the tooltip handler's pcall, so no player ever saw it, but each occurrence (410 folded in her log) cost that mob's tooltip its IMOB lines. The comparison now runs protected; a throw is treated as a protected value and skipped, which is the function's standing contract. Suite pin added so the comparison cannot go unprotected again.

## 0.2.13
Also in this build, at Thaxtin's direction (2026-12-19): the in-code version constant is gone. The .toc is now the only version source in the package — every displayed number reads from it, and the per-build routine of bumping a second copy in the code (and the suite policing the pair) is retired; the suite instead fails any build that grows an in-code version constant again.
Family panel adoption (HQ gate item; the miss was caught live by Thaxtin on 0.2.11 — the seal shipped only as the .toc icon and the panel wore no family branding at all). Mirrored from IDLE's shipped panel, the family's reference implementation, as applied by IGUI 0.1.3: the ghosted seal watermark (IMOB's own IdealSeal.tga at IDLE's exact parameters — 300x300, CENTER 0/-20, gold vertex 1/0.82/0.35, alpha 0.14, ARTWORK sublayer 7); the drawn banner plate (IdealBanner.tga copied byte-for-byte from IDLE, three texcoord slices, 52 high, 104px caps, at IDLE's geometry); and the Cinzel title (CinzelBold.ttf copied byte-for-byte from IDLE with its OFL license file, 20pt with the stock-font fallback, metallic gold), centred on the plate at -34 and fitted to the panel with the IOPEN/IGUI FitTitle pattern (floor 13, re-fit on every show) since a full-name title at 20pt can outrun the panel. The three panel views move down 16px (top -52 → -68) so the statement header clears the plate's bottom edge; all content verified to fit the shortened views on the desk. IMOB's regression suite pins the adoption: watermark parameters, banner slices, Cinzel reference, and the banner/font files' checksums against the family files. Note for install: the two new art files need a full client restart to catalogue on a machine that has never had them (the family's standing note for new texture files).

## 0.2.12
Fix (caught by Thaxtin's screenshot of his own panel): the in-game What's New page had fallen two versions behind — its newest entry was 0.2.9 in both the 0.2.10 and 0.2.11 builds, because the 0.2.10/0.2.11 notes were added to this changelog but never to the panel's own list. The 0.2.10 and 0.2.11 entries are in now (plus this one), the three oldest entries (0.1.0–0.1.2) retire to this changelog to keep the page fitting its panel, and IMOB's regression suite gains a permanent check: the What's New list's top entry must match the build version, so the page cannot drift again unnoticed.

## 0.2.11
Two fixes from the 0.2.10 diagnostic log. (1) Self-merge guard: this client reports share-message senders by full name ("Thaxtin Liddlefeetz"), which the old bare UnitName comparison never matched — a player's own guild swaps could merge back into their own bank and double-count (three self-merges in one logged evening). The guard now compares the full name and first-name token as well. (2) First-run pop-up: the log proved the frame is built at login and is not shown three seconds later, every login — the world-entry settle appears to close it. The pop-up now shows five seconds after login instead of inside the login event; the diagnostic notes stay in and will read SHOWN if the fix lands.

## 0.2.10
Diagnostic test build (no behaviour change): the first-run sharing pop-up has apparently never landed for either of IMOB's two players — the seenIntro flag is false in every saved bank on file, and neither player recalls seeing it — so the test log now notes the intro path (entered / frame built / actually shown three seconds later). The log also notes the sender name on each merged share record, to settle where the received counter's numbers have been coming from. Both notes are anomalies-only lines in the existing capped test log and come out with it in any shipping build.

## 0.2.9
Family consistency alignment (five house rules, 2026-12-15): the bug-report core block now lives in the README (verbatim from SHARED-PATTERNS, with two IMOB fields after it); the README status line names the current build and updates every build from here on; IMOB's regression checks are gathered into a durable suite script (home recorded in the project notes). Displayed versions already read from the .toc via GetVersion with the in-code constant as fallback only, and commit subjects already follow the family pattern — both verified for this build, unchanged.

## 0.2.8
Titan Panel plugin separated into its own file (Titan.lua, family rule 2026-12-15): same folder, same .toc, self-guarded, NOT load-on-demand — the addon stays one line in the AddOns list. The Titan file reads no game state; it pulls text/tooltip/clicks from core functions published on IdealMonsterObservationBankNS (getters for the bank and session counters, since DB is rebound at load). Core's RefreshTitan call sites now delegate to NS.RefreshTitan; the button is created by Titan.lua's own login frame (the IRS shape). Behaviour unchanged: bar short name, full name in the plugin list, mirrored tooltip/clicks, right-click hide-first carve-out intact.

## 0.2.7
Test-build diagnostic logging adopted (family rule, 2026-12-14): a lean, capped (100) anomaly log in the SavedVariables — secret-value guard hits (counted, folded), caught tooltip/install errors, unknown-object sightings, malformed share records. Quiet by default, no UI, rides the existing logout upload (IMOB's file is already in the set on both PCs). Comes out entirely if IMOB ever ships.

## 0.2.6
First-run wording settled with Jason (observes, not just fights; "whether they cast"; no repeated sentences; second button reads "Keep my IMOB bank private"). Tooltip warnings dressed loudly with asterisk markers (* RUNS at low health *, * CALLS FOR HELP *, * ENRAGES *), and a "Coin (average)" line joins the drops — the one borrow from the MobInfo2 display study. Hardening from the same study: the legacy SetScript tooltip chain is removed (it never fired on this client, and script replacement was IMOB's riskiest coexistence surface), and the TooltipDataProcessor path now answers GameTooltip only. README brought up to the family standard (status line and holding pen at the top; body text no longer promises facts this client keeps secret).

## 0.2.5
Button mirror (family rule, 2026-12-14): the Titan and minimap tooltips both open with the short name and the version ("IMOB v0.2.5", read from the .toc) — previously both opened with the full name. The Titan bar text already carried the short name under the standing exception.

## 0.2.4
Wording: the options list now says what each tick actually controls — "Casts spells" instead of "What it casts", "Combat style" instead of the four-style list, and separate ticks for heals (shown when banked or shared) and enrages (learned live).

## 0.2.3
Two corrections from live testing. IMOB now banks that a mob casts spells — shown as "Casts spells" and the Spellcaster style — because a mob's spell names are copy-protected in WoW Forever and can never be read. And the Melee style labels banked so far have been cleared: the signal behind them marked damage taken, not melee dealt, so they were guesses dressed as facts. A side effect of the same protection: whether a mob heals itself can no longer be learned either — it was read from spell names. Banked and shared heal flags still show.

## 0.2.2
Bug fix: the copy-protection check itself stumbled — it compared a protected name before checking whether it was protected. The order is fixed, and every name-like value the game hands IMOB now passes the same check in the safe order.

## 0.2.1
Bug fix: casting mobs no longer trip an error. Some cast details arrive copy-protected from the game; IMOB now skips the protected ones quietly instead of stumbling over them, and reads the spell's name from the mob's own cast bar when the direct route is protected.

## 0.2.0
IMOB now learns kills, casts and combat style from the game's modern signals. The old combat-chat signals it was built on don't exist in WoW Forever, so they never arrived — that's why kills and casts stayed empty. One thing is gone: how hard a mob hits can't be read on this client, so that tooltip line and its tick box have been removed rather than left empty forever.

## 0.1.8
Bug fix: a mob that enrages now gets its "Enrages" tooltip line. The game announces an enrage with an emote — "becomes enraged!" — and IMOB was listening on that channel without recognising the wording, so the fact was never banked.

## 0.1.7
Bug fix: long lists in the tooltip no longer overlap the line beneath them. Drops, casts, skinning results, zones and diet now run full-width, so a long list wraps cleanly instead of colliding with the next line's numbers.

## 0.1.6
Bug fix: the tooltip lines stay put now. They were appearing and vanishing at random on the same mob — this client rebuilds an open tooltip as the mob's health changes, wiping added lines, and IMOB's guard against doubling them stopped it putting them back. IMOB now checks the tooltip itself for its own header, so wiped lines are re-added and surviving lines are never doubled.

## 0.1.5
Bug fix: IMOB's lines now actually reach your mob tooltips. The bank was filling and saving, but the lines rode on an older tooltip hook this client never calls — they now also come through the modern tooltip route other Forever addons use, so hovering a banked mob shows what IMOB knows about it.

## 0.1.4
Bug fix: your IMOB bank and your tick-box choices now save properly. They were being lost every logout and reload — the game was writing an empty save file while your session ran on a different table. IMOB now holds onto the game's own save table, the way the rest of the family does.

## 0.1.3
The Titan Panel button answers a right-click now, with Titan's standard menu for the button — and the version shows in the Titan and minimap tooltips, like the rest of the family.

## 0.1.2
Bug fix: hovering some mobs threw an error and stopped that mob being banked — this client sometimes hands addons a protected health number that cannot be compared. IMOB now skips a protected number instead of tripping over it, so banking continues. The AddOns list also shows the Ideal seal now, like the rest of the family.

## 0.1.1
Load fix: IMOB now loads cleanly on this client — the /imob command, panel and minimap button work again — and fight facts (casts, kills, how hard a mob hits) are learned from combat chat messages, the feed this client actually provides.

## 0.1.0
First test build: IMOB quietly banks the truth about the mobs you fight — casts, drops, whether they run — and shows it in their tooltips. Sharing is opt-in from the first-run screen.
