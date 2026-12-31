-- IdealMonsterObservationBank — WoW Forever
-- IMOB quietly watches the mobs you fight and banks the truth about
-- them — what they cast, what they drop, whether they run, where they
-- live — learned from real play in Forever, never imported data. The
-- banked facts show in the mob's tooltip. Sharing (on by default) swaps
-- deposits with group and guild members running IMOB, so a player's
-- IMOB bank can know a mob before they have ever met it.
-- 0.1.0: FIRST TEST BUILD. Collection (sightings, fight facts,
-- loot), tooltip display with tick-box control,
-- options panel with the bank-statement header, spyglass minimap
-- button, Titan Panel feed, and the in-game sharing sync are all in.
-- Fields the client gives no reliable signal for (a mob fleeing,
-- outside its emote) exist in the data but are never faked.
-- 0.1.1: LOAD FIX. v0.1.0 died on load on the real client: the
-- modern combat log registration is a forbidden action here, and
-- GameTooltip:HookScript throws mid-file, aborting the main chunk
-- before the slash command registered (Jason's BugGrabber,
-- 2026-12-06). Fight facts now come from the combat CHAT events,
-- the tooltip is hooked by SetScript chaining (MobInfo2's legacy
-- route), and every risky hook is pcall'd and installed last.
-- 0.2.0: CAPTURE REBUILD. Live probe evidence (IPROBE v0.17.34)
-- proved the CHAT_MSG_COMBAT_* / CHAT_MSG_SPELL_* families are
-- refused at registration on this client — they do not exist, so
-- the 0.1.1 chat-parse layer could never fire and kills, casts
-- and combat style never banked. Fight facts now ride the wires
-- the probe verified live: the XP-gain death line, PARTY_KILL,
-- UNIT_DIED and UNIT_SPELLCAST_START/SUCCEEDED.
-- Damage range is unlearnable here and its tooltip line was
-- removed. 0.2.3: the caster census (IPROBE v0.17.37) proved a
-- hostile mob's spell identity is secret at every source, so
-- casts bank as occurrence only; and UNIT_COMBAT's WOUND proved
-- to mark damage taken, not melee dealt, so the melee style
-- flags it wrote are cleared and the wire is gone.

-- The folder name as loaded (first vararg), NOT hardcoded: test builds
-- run from a T-prefixed folder, and both the ADDON_LOADED check and the
-- .toc version read must name the copy actually running — hardcoding
-- read the live folder's version and skipped init under the T copy
-- (Thaxtin's rig, 2026-12-24: tooltip said 1.0.1, bank read empty).
local ADDON = (...) or "IdealMonsterObservationBank"

-- ------------------------------------------------------------------
-- SavedVariables. Account-wide, one table. The guard pattern is the
-- family one (IDLE 1.1.5): a damaged SV file can hold a non-table
-- root; coerce it so nothing downstream can throw. Defaults are
-- MERGED in, never assigned over the top — a version change can
-- never wipe a player's IMOB bank or settings (saved-data guard).
-- ------------------------------------------------------------------
if type(IdealMonsterObservationBankDB) ~= "table" then
  IdealMonsterObservationBankDB = {}
end
local DB = IdealMonsterObservationBankDB


-- Shared namespace: the Titan Panel plugin lives in its own
-- file (Titan.lua, family rule 2026-12-15) and pulls its
-- text, tooltip and clicks from the core through this table.
IdealMonsterObservationBankNS = IdealMonsterObservationBankNS or {}
local NS = IdealMonsterObservationBankNS

local TT_DEFAULTS = {
  casts = true,       -- casts spells (occurrence; names are secret here)
  kind = true,        -- what it is: type, family, classification (0.2.33)
  runs = true,        -- runs at low health
  help = true,        -- calls for help
  healEnrage = true,  -- heals itself (display only since 0.2.3)
  enrage = true,      -- enrages (split from healEnrage in 0.2.4)
  immune = true,      -- immune to stun/fear (only when seen)
  drops = true,       -- best drops
  compactLoot = true, -- compact loot: tooltip caps drops at three (1.1.4, Thaxtin); untick for whole table
  value = true,       -- average vendor value per kill (0.2.19; label settled 0.2.47)
  skin = true,        -- skinnable
  beast = false,      -- tameable, and its pet ability (ships OFF — defaults talk, 2026-12-19)
  levelRange = true,  -- level range (ships ON — defaults talk, 2026-12-19)
  xp = true,          -- XP per kill and kills to level (0.2.19, rows 10/11)
  zones = false,      -- all zones seen
  diet = false,       -- what a tameable eats
  counts = true,      -- sightings / kill counts (ships ON — Thaxtin's defaults ruling, 2026-12-19)
}

local function EnsureDB()
  if type(DB.settings) ~= "table" then DB.settings = {} end
  local s = DB.settings
  -- Sharing ON by default (1.1.6, Thaxtin 2026-12-29): the first-run
  -- popout is gone. One-time migration flips everyone on, including
  -- a saved explicit off; the flag means it never re-flips, so a
  -- player who turns sharing off afterwards stays off.
  if not s.shareFlip116 then
    s.share = true
    s.shareFlip116 = true
  end
  if s.share == nil then s.share = true end
  if s.useDatabase == nil then s.useDatabase = true end -- seed database ON by default, new and existing players (1.1.0, settled 2026-12-22); explicit false never stomped
  if s.showMinimap == nil then s.showMinimap = true end
  -- Standalone bar (1.1.7, SOP section 28): shown by
  -- default (IDLE/IDATA peer default), snap on by
  -- default; arrangement/scale normalized in Bar.lua.
  if s.showBar == nil then s.showBar = true end
  if s.barSnap == nil then s.barSnap = true end
  if s.barLocked == nil then s.barLocked = false end
  if type(s.angle) ~= "number" or s.angle ~= s.angle
    or s.angle == math.huge or s.angle == -math.huge then
    s.angle = 205
  end
  -- Panel seat junk-proofed on load (placement sweep
  -- 2026-12-30, copied IDATA NormalizePanelPoint): a
  -- half/junk saved point is no saved point (centre).
  if type(s.panelX) ~= "number" or s.panelX ~= s.panelX
    or type(s.panelY) ~= "number" or s.panelY ~= s.panelY then
    s.panelX, s.panelY = nil, nil
  end
  if type(s.tt) ~= "table" then s.tt = {} end
  for k, v in pairs(TT_DEFAULTS) do
    if s.tt[k] == nil then s.tt[k] = v end
  end
  if type(DB.mobs) ~= "table" then DB.mobs = {} end
  -- 0.2.3 (Jason's decision, 2026-12-13): clear the banked melee
  -- style flags. They were written by UNIT_COMBAT's WOUND, which
  -- the caster census showed fires on damage TAKEN, not melee
  -- dealt — the wire cannot support the fact. Runs at every load
  -- so a flag merged in from an older build goes the same way.
  for _, m in pairs(DB.mobs) do
    if type(m) == "table" and type(m.styles) == "table" then
      m.styles.melee = nil
    end
  end
  if type(DB.stats) ~= "table" then DB.stats = {} end
  if type(DB.stats.deposited) ~= "number" then DB.stats.deposited = 0 end
  if type(DB.stats.received) ~= "number" then DB.stats.received = 0 end
  if type(DB.dirty) ~= "table" then DB.dirty = {} end
end

-- Session counters (not saved): what this login has done.
local sessionBanked, sessionReceived = 0, 0

-- The .toc is the ONLY version source (Jason, 2026-12-19): there is
-- no in-code version constant to bump alongside it — every displayed
-- number reads from the .toc here, and if the read ever fails the
-- displays show no number rather than a maintained copy that could
-- drift. (This goes one step past the house rule's fallback
-- allowance, at Jason's direct instruction.)
local function GetVersion()
  local getMeta = (C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata
  if getMeta then
    local ok, v = pcall(getMeta, ADDON, "Version")
    if ok and type(v) == "string" and v ~= "" then return v end
  end
  return nil
end

-- Test-build tell (SOP section 27), copied from IRS
-- (IdealReminderSystem/Core.lua IsTestBuild + PLAYER_LOGIN
-- line, Minimap.lua/Titan.lua red T badges): active only in
-- T staging identity — version carries -T or folder carries
-- the T prefix. Publish drops both, marker goes dark.
local function IsTestBuild()
  local v = GetVersion()
  return (type(v) == "string" and v:sub(-2) == "-T")
    or (type(ADDON) == "string" and ADDON:sub(1, 1) == "T")
end
NS.IsTestBuild = IsTestBuild
NS.GetVersion = GetVersion

-- ------------------------------------------------------------------
-- Print: TEST BUILD routing (family convention, AGENTS.md) — while
-- IMOB is in testing builds, its chat messages go to the chat frame
-- named "Test" when that frame exists, falling back to the default
-- chat frame. Release builds revert to the default frame.
-- ------------------------------------------------------------------
local function Print(text)
  local frame = nil
  local n = NUM_CHAT_WINDOWS or 10
  for i = 1, n do
    local name = GetChatWindowInfo and GetChatWindowInfo(i)
    if name == "Test" then
      frame = _G["ChatFrame" .. i]
      if frame then break end
    end
  end
  frame = frame or DEFAULT_CHAT_FRAME or ChatFrame1
  if frame and frame.AddMessage then
    pcall(frame.AddMessage, frame, "|cffffd200IMOB:|r " .. text)
  end
end

-- What's New (house rule 17): entries newest-first, capped at what
-- fits the panel page; the words match CHANGELOG.md for the version.
local WHATS_NEW = {
  { "1.1.7", "New: IMOB has its own bar. A small bar shows the same readout as the Titan button — just the count of mobs banked, hover to see what it counts — live as you play. Left click opens the panel, right click is Options, and dragging moves it. It snaps end to end with other Ideal bars into one strip you build yourself: drag the strip and it moves as one, pull a piece away to break it loose, hide a piece and the gap closes. Don't want it? Untick Show bar in Options or on any right-click menu. Prefer your bars separate? Untick Snap to other Ideal bars and IMOB's bar never grabs or is grabbed. Happy with the strip as built? Tick Lock bar on any right-click menu and IMOB's bar cannot be dragged or broken loose until you untick it. Every right-click menu also carries What the mob tooltip shows — all the tooltip ticks, one hover away, no panel trip needed." },
  { "1.1.6", "Sharing is now on — your deposits swap with group and guild members running IMOB, so your bank grows faster. No first-run pop-up any more. Prefer to keep your bank private? Untick Share my deposits in Options, or on either button's right-click menu." },
  { "1.1.5", "Killed counts tell the truth now: your personal killed only counts mobs you or your pet actually killed. A mob you merely targeted while someone else killed it no longer credits you, and party kills count for the bank, not as yours personally. The Bank tab now always shows the full record — tooltip options govern the tooltip only, so unticking Loot drops and quality no longer strips drops from the Bank pane." },
  { "1.1.4", "The mob tooltip's personal line drops 'seen' — mousing over a mob inflated it — and now reads your own killed and looted only. Bank-wide counts stay in the Bank tab. Auto-looted corpses now count too — they were slipping past, skewing drop percentages. The dead Health and Mana options are gone — the client hides hostile health, so those lines simply show whenever the bank knows. New Compact loot option, on by default — untick it and the tooltip shows the whole drop table. Skinnable and Tameable join Compact loot on both right-click menus." },
  { "1.1.0", "A starter mob database now ships with IMOB — hundreds of mobs already seen in WoW Forever, on by default, yours to switch off in Options. Button tooltips trimmed to the quick glance — lifetime deposited and received now live on the bank statement card only." },
  { "1.0.0", "Published December 19, 2026 — IMOB's first release. Everything it knows was learned from real fights in WoW Forever, banked from real play and shared between players who choose to share. This page starts here and grows with each new build." },
}

-- Version stamp on the first login after an update, once per
-- revision, account-wide (IDLE 1.6.0 pattern: the fresh check runs
-- BEFORE any default-setting writes). No chat line rides it —
-- Thaxtin's ruling 2026-12-21 (SOP §18): general chat chatter is
-- deleted, not gated; the stamp stays so a future opt-in notice
-- could never replay an old update.
local function AnnounceUpdate()
  local version = GetVersion()
  if not version then return end
  if DB.lastSeenVersion == version then return end
  local fresh = true
  for _ in pairs(DB) do fresh = false break end
  DB.lastSeenVersion = version
  if fresh then return end
end

-- ------------------------------------------------------------------
-- The bank. One record per mob name. Counts sit underneath every
-- fact (sightings, kills, per-item drop counts) so pooled data can
-- be trusted rather than rumour, and shared records merge by adding
-- counts and unioning sets (settled sharing rule).
-- ------------------------------------------------------------------
local function NewRecord(name)
  return {
    name = name,
    sight = 0, kills = 0, ownKills = 0, ownSight = 0, ownLoots = 0,
    zones = {}, casts = {}, styles = {},
    drops = {}, skinDrops = {},
    flags = {},
  }
end

-- Forward declaration: the string guard is defined with its number
-- twin further down; GetRecord routes every name through it (0.2.15).
local PlainString

local function GetRecord(name, create)
  -- Every name passes the one guard (0.2.15): this function's own
  -- empty compare and the bank index below both threw on secret
  -- names fed in by unguarded callers (Carol's BugGrabber on
  -- 0.2.10: compare at the old line 191, counter 54).
  name = PlainString(name)
  if not name then return nil end
  local rec = DB.mobs[name]
  if not rec and create then
    rec = NewRecord(name)
    DB.mobs[name] = rec
  end
  if rec then
    -- tolerate records merged in from other players / older builds
    if type(rec.zones) ~= "table" then rec.zones = {} end
    if type(rec.casts) ~= "table" then rec.casts = {} end
    if type(rec.styles) ~= "table" then rec.styles = {} end
    if type(rec.drops) ~= "table" then rec.drops = {} end
    if type(rec.skinDrops) ~= "table" then rec.skinDrops = {} end
    -- Era tables (0.2.19): nil-tolerant numerics are read with
    -- "or 0" at every use site; the tables default here.
    if type(rec.pdrops) ~= "table" then rec.pdrops = {} end
    if type(rec.pskin) ~= "table" then rec.pskin = {} end
    if type(rec.gatherDrops) ~= "table" then rec.gatherDrops = {} end
    if type(rec.quality) ~= "table" then rec.quality = {} end
    if type(rec.itemQuality) ~= "table" then rec.itemQuality = {} end
    if type(rec.pitemID) ~= "table" then rec.pitemID = {} end
    if type(rec.loc) ~= "table" then rec.loc = {} end
    if type(rec.flags) ~= "table" then rec.flags = {} end
    if type(rec.sight) ~= "number" then rec.sight = 0 end
    if type(rec.kills) ~= "number" then rec.kills = 0 end
    if type(rec.ownKills) ~= "number" then rec.ownKills = 0 end
    if type(rec.ownSight) ~= "number" then rec.ownSight = 0 end
    if type(rec.ownLoots) ~= "number" then rec.ownLoots = 0 end
  end
  return rec
end

local function MarkDirty(rec)
  if rec and rec.name then DB.dirty[rec.name] = true end
end

local function BumpDeposit(rec)
  DB.stats.deposited = DB.stats.deposited + 1
  sessionBanked = sessionBanked + 1
  MarkDirty(rec)
end

local function BankTotals()
  local mobs, zones = 0, {}
  for _, rec in pairs(DB.mobs) do
    mobs = mobs + 1
    if type(rec.zones) == "table" then
      for z in pairs(rec.zones) do zones[z] = true end
    end
  end
  local zc = 0
  for _ in pairs(zones) do zc = zc + 1 end
  return mobs, zc
end


-- ------------------------------------------------------------------
-- Seed database layer (1.1.0, settled with Thaxtin 2026-12-22).
-- IMOBDB is a separate load-on-demand module carrying facts only
-- (no counts, percentages, coin averages or coordinates), woken
-- here only when the player has the database switched on. The seed
-- is a READ LAYER under the player's bank, never folded into it:
-- display reads the player's record first and the seed fills gaps,
-- player facts win, and unchecking stops seed reads at once —
-- perfect reversal, seed facts never shared, statement honest.
-- An absent module is an empty layer, never an error.
-- ------------------------------------------------------------------
local function SeedMobs()
  if not (DB.settings and DB.settings.useDatabase) then return nil end
  local seed = IdealMonsterObservationBankSeed
  if type(seed) == "table" and type(seed.mobs) == "table" then
    return seed.mobs
  end
  return nil
end

local function LoadSeedDatabase()
  if not (DB.settings and DB.settings.useDatabase) then return end
  if type(IdealMonsterObservationBankSeed) == "table" then return end
  local load = (C_AddOns and C_AddOns.LoadAddOn) or LoadAddOn
  if load then pcall(load, "IMOBDB") end
end

-- Seed mobs the player's own bank does not hold yet (statement
-- card's "Database additions" row); 0 while the database is off.
local function DatabaseAdditions()
  local seed = SeedMobs()
  if not seed then return 0 end
  local n = 0
  for name in pairs(seed) do
    if not DB.mobs[name] then n = n + 1 end
  end
  return n
end

-- The record the tooltip and Bank pane render: the player's own
-- record with seed facts filling the gaps. Sets union (zones,
-- casts, styles, flags, drop/skin/gather item lists); scalars and
-- ranges are the player's where banked, the seed's only where the
-- player has none; counts, percentages and coin/value figures
-- come from the player's record alone — seed items carry a 0
-- count, which the builder renders as no count at all. Neither
-- source record is mutated. A seed-only mob renders facts with
-- _seedOnly set, so the counts line stays silent.
local function DisplayRecord(name)
  name = PlainString(name)
  if not name then return nil end
  -- GetRecord normalizes older/merged records (flags and
  -- the other tables the builder indexes directly); the
  -- raw DB.mobs read crashed RefreshBankList on a record
  -- missing flags when the Database tick flipped.
  local player = GetRecord(name)
  local seed = SeedMobs()
  local seedRec = seed and seed[name] or nil
  if not seedRec then return player end
  local out = {}
  if player then
    for k, v in pairs(player) do out[k] = v end
  else
    out.name = name
    out._seedOnly = true
  end
  for _, k in ipairs({ "ctype", "family", "class", "hpMax", "mpMax",
    "lvlMin", "lvlMax", "xpMin", "xpMax", "diet", "teaches" }) do
    if out[k] == nil then out[k] = seedRec[k] end
  end
  for _, k in ipairs({ "zones", "casts", "styles", "flags" }) do
    local merged = {}
    if type(out[k]) == "table" then
      for key, v in pairs(out[k]) do merged[key] = v end
    end
    if type(seedRec[k]) == "table" then
      for key, v in pairs(seedRec[k]) do
        if merged[key] == nil then merged[key] = v end
      end
    end
    out[k] = merged
  end
  -- Tameable exclusivity: the player's lore verdict wins whole.
  if player and type(player.flags) == "table"
    and (player.flags.tameable or player.flags.notTameable) then
    out.flags.tameable = player.flags.tameable
    out.flags.notTameable = player.flags.notTameable
  end
  for _, k in ipairs({ "drops", "skinDrops", "gatherDrops" }) do
    local merged = {}
    if type(out[k]) == "table" then
      for item, count in pairs(out[k]) do merged[item] = count end
    end
    if type(seedRec[k]) == "table" then
      for item in pairs(seedRec[k]) do
        if merged[item] == nil then merged[item] = 0 end
      end
    end
    out[k] = merged
  end
  for _, k in ipairs({ "itemQuality", "pitemID" }) do
    local merged = {}
    if type(out[k]) == "table" then
      for key, v in pairs(out[k]) do merged[key] = v end
    end
    if type(seedRec[k]) == "table" then
      for key, v in pairs(seedRec[k]) do
        if merged[key] == nil then merged[key] = v end
      end
    end
    out[k] = merged
  end
  -- Builder nil-tolerance for the tables it indexes directly.
  for _, k in ipairs({ "pdrops", "pskin", "quality", "loc" }) do
    if type(out[k]) ~= "table" then out[k] = {} end
  end
  return out
end

-- (StyleLabel and the Fights line were retired in 0.2.33 — see
-- the Kind line at the tooltip. The styles set still banks: its
-- cast flag is what the "Casts spells" line reports.)

local function SortedKeysByCount(t, limit)
  local keys = {}
  for k in pairs(t) do keys[#keys + 1] = k end
  table.sort(keys, function(a, b)
    local ca, cb = t[a] or 0, t[b] or 0
    if ca ~= cb then return ca > cb end
    return tostring(a) < tostring(b)
  end)
  if limit and #keys > limit then
    local cut = {}
    for i = 1, limit do cut[i] = keys[i] end
    keys = cut
  end
  return keys
end

local function SortedSetKeys(t, limit)
  local keys = {}
  for k in pairs(t) do keys[#keys + 1] = k end
  table.sort(keys)
  if limit and #keys > limit then
    local cut = {}
    for i = 1, limit do cut[i] = keys[i] end
    keys = cut
  end
  return keys
end

-- ------------------------------------------------------------------
-- Collection. Pull rule (settled): a SIGHTING banks the simple facts
-- (where, level, type); FIGHT facts (casts, drops, running, kills)
-- count only from real fights. Mob facts only — nothing about the
-- player or their character is ever recorded.
-- ------------------------------------------------------------------
local lastKillName, lastKillAt = nil, 0
local lastSkinAt = 0        -- when the player's Skinning cast last ended
local lastGatherSpell, lastGatherAt = nil, 0 -- Mining/Herbalism stamp (0.2.19)
local lastPlayerCast = nil  -- player's in-flight cast name, polled (Skinning)
local lastSightGUID, lastSightAt = nil, 0
local combatTarget = nil    -- { name=..., guid=... } current fight target

local function ZoneName()
  local z = (GetRealZoneText and GetRealZoneText()) or (GetZoneText and GetZoneText()) or nil
  if type(z) ~= "string" or z == "" then return nil end
  return z
end

-- 0.1.2: this client can hand addons a "secret" number for a unit's
-- health (and, in the same family, its level or reaction): reading it
-- is fine, but comparing it throws and kills the sighting mid-bank
-- (Jason's live BugGrabber, 2026-12-13: UnitHealthMax on a mouseover).
-- PlainNumber returns the value only when it is safe to compare, so a
-- protected number is skipped, never tripped over.
local function PlainNumber(v)
  if type(v) ~= "number" then return nil end
  if issecretvalue and issecretvalue(v) then return nil end
  return v
end

-- PlainString is PlainNumber's twin for strings (0.2.1): a secret
-- string cannot be a table key, cannot be compared, and cannot be
-- saved — the 0.2.0 cast handler indexed its dedupe set with the
-- cast GUID and threw whenever the client handed it a secret one
-- (Jason's live BugGrabber, nameplate2, 2026-12-13). A protected
-- string is skipped, never tripped over.
function PlainString(v)
  if type(v) ~= "string" then return nil end
  -- the secret check MUST come before any comparison: comparing a
  -- secret string at all, even against "", throws while tainted
  -- (0.2.1 had the empty check first and threw on exactly that —
  -- Jason's live BugGrabber, 2026-12-13).
  if issecretvalue and issecretvalue(v) then return nil end
  -- The empty check itself compares, and a comparison can throw on
  -- a protected string the check above did not flag (Carol's bank
  -- log, 2026-12-19: error-tooltip x410 raised at this line, each
  -- one contained by the tooltip handler's pcall but costing that
  -- tooltip its IMOB lines). The comparison runs protected now:
  -- a throw means the value is protected — skip it, same contract.
  local okEmpty, isEmpty = pcall(function() return v == "" end)
  if not okEmpty then return nil end
  if isEmpty then return nil end
  return v
end

-- Bank the simple facts from a unit (target / mouseover / nameplate).
local function RecordSighting(unit)
  if not unit or not UnitExists or not UnitExists(unit) then return nil end
  if UnitIsPlayer and UnitIsPlayer(unit) then return nil end
  if UnitIsUnit and UnitIsUnit(unit, "player") then return nil end
  local name = PlainString(UnitName and UnitName(unit) or nil)
  if not name then return nil end
  if name == UNKNOWNOBJECT then return nil end
  local ctype = PlainString(UnitCreatureType and UnitCreatureType(unit) or nil)
  if ctype == "Critter" then return nil end -- critters are not banked
  -- Friendly NPCs (quest givers, townsfolk) are not banked from a
  -- mouseover; the bank is for mobs. Neutral wildlife still counts.
  local reaction = PlainNumber(UnitReaction and UnitReaction(unit, "player") or nil)
  if reaction and reaction >= 5 then return nil end
  local isNew = DB.mobs[name] == nil
  local rec = GetRecord(name, true)
  if not rec then return nil end
  local changed = false
  -- Throttle the sighting COUNT: hovering the same mob (or a tooltip
  -- refreshing on it) is one sighting, not five. Facts still update.
  local sightGUID = PlainString(UnitGUID and UnitGUID(unit) or nil)
  local nowS = GetTime and GetTime() or 0
  if sightGUID and sightGUID == lastSightGUID and (nowS - lastSightAt) < 2 then
    -- same mob, moments later: facts below still refresh, count stands
  else
    rec.sight = rec.sight + 1
    -- ownSight (1.1.3) no longer increments (1.1.4, Thaxtin
    -- 2026-12-28): mouseover inflated it; field left harmless.
    if sightGUID then lastSightGUID, lastSightAt = sightGUID, nowS end
  end
  local zone = ZoneName()
  if zone and not rec.zones[zone] then rec.zones[zone] = true changed = true end
  local lvl = PlainNumber(UnitLevel and UnitLevel(unit) or nil)
  if lvl and lvl > 0 then
    if not rec.lvlMin or lvl < rec.lvlMin then rec.lvlMin = lvl changed = true end
    if not rec.lvlMax or lvl > rec.lvlMax then rec.lvlMax = lvl changed = true end
  end
  if ctype and rec.ctype ~= ctype then rec.ctype = ctype changed = true end
  local family = PlainString(UnitCreatureFamily and UnitCreatureFamily(unit) or nil)
  if family and rec.family ~= family then rec.family = family changed = true end
  local class = PlainString(UnitClassification and UnitClassification(unit) or nil)
  if class and class ~= "normal" and rec.class ~= class then rec.class = class changed = true end
  local hp = PlainNumber(UnitHealthMax and UnitHealthMax(unit) or nil)
  if hp and hp > 0 and (not rec.hpMax or hp > rec.hpMax) then
    rec.hpMax = hp changed = true
  end
  -- Mana max (0.2.19, capture audit row 17): the same plain-or-
  -- secret discipline as health — banked only when it reads plain.
  local mpRaw = nil
  if UnitPowerMax then mpRaw = UnitPowerMax(unit, 0)
  elseif UnitManaMax then mpRaw = UnitManaMax(unit) end
  local mp = PlainNumber(mpRaw)
  if mp and mp > 0 and (not rec.mpMax or mp > rec.mpMax) then
    rec.mpMax = mp changed = true
  end
  -- Creature class (0.2.19, row 18): Warrior, Mage and kin — a
  -- plain unit fact where not secret, banked like creature type.
  local uclass = PlainString(UnitClassBase and UnitClassBase(unit) or nil)
  if uclass and rec.uclass ~= uclass then rec.uclass = uclass changed = true end
  -- Coordinates (0.2.19, row 22): a per-zone bounding box of the
  -- PLAYER's position when the sighting banks — MI2 banks point
  -- lists and displays the box centre; the box reaches the same
  -- centre with bounded storage. Local only: never shared (the
  -- wire carries no loc field — another player's map is not your
  -- hunting ground fact).
  if zone and C_Map and C_Map.GetBestMapForUnit and C_Map.GetPlayerMapPosition then
    local okPos, box = pcall(function()
      local mapID = C_Map.GetBestMapForUnit("player")
      if not mapID then return nil end
      local pos = C_Map.GetPlayerMapPosition(mapID, "player")
      if not pos or type(pos.x) ~= "number" or type(pos.y) ~= "number" then return nil end
      return { m = mapID, x = pos.x, y = pos.y }
    end)
    if okPos and box then
      local b = rec.loc[zone]
      if not b then
        rec.loc[zone] = { m = box.m, x1 = box.x, x2 = box.x, y1 = box.y, y2 = box.y }
        changed = true
      else
        if box.x < b.x1 then b.x1 = box.x changed = true end
        if box.x > b.x2 then b.x2 = box.x changed = true end
        if box.y < b.y1 then b.y1 = box.y changed = true end
        if box.y > b.y2 then b.y2 = box.y changed = true end
      end
    end
  end
  if isNew then
    BumpDeposit(rec)
  elseif changed then
    MarkDirty(rec)
  end
  return rec
end

-- Beast facts from the tooltip while Beast Lore is up (best effort:
-- the client shows tameable/diet/teaches lines on a beast's tooltip
-- under Beast Lore; we bank only lines actually shown, never guess).
local PET_ABILITIES = {
  "Bite", "Claw", "Dash", "Dive", "Furious Howl", "Growl",
  "Lightning Breath", "Poison Spit", "Prowl", "Scorpid Poison",
  "Screech", "Shell Shield", "Thunderstomp", "Charge",
}
local function ScanBeastLore(unit, rec)
  if not rec or rec.ctype ~= "Beast" then return end
  if not GameTooltip then return end
  local n = GameTooltip:NumLines() or 0
  for i = 2, n do
    local line = _G["GameTooltipTextLeft" .. i]
    local text = line and line.GetText and line:GetText() or nil
    if type(text) == "string" then
      -- Tameable banks BOTH ways (0.2.32, Thaxtin's ruling): the
      -- lore tooltip answers the question either way, so the bank
      -- keeps the answer either way — before this, only the
      -- positive banked and silence could not tell "checked, no"
      -- from "never checked". The two are exclusive; latest lore
      -- wins.
      if text:find("Not tameable", 1, true) then
        if not rec.flags.notTameable then
          rec.flags.notTameable = true rec.flags.tameable = nil
          MarkDirty(rec)
        end
      elseif text:find("Tameable", 1, true) then
        if not rec.flags.tameable then
          rec.flags.tameable = true rec.flags.notTameable = nil
          MarkDirty(rec)
        end
      end
      local diet = text:match("^Diet:%s*(.+)$") or text:match("Diet:%s*(.+)$")
      if diet and rec.diet ~= diet then rec.diet = diet MarkDirty(rec) end
      for _, ab in ipairs(PET_ABILITIES) do
        if text == ab or text:find(ab, 1, true) then
          if rec.teaches ~= ab then rec.teaches = ab MarkDirty(rec) end
        end
      end
    end
  end
end

-- ------------------------------------------------------------------
-- Fight facts (0.2.0 rebuild). The 0.1.1 design read the combat
-- CHAT events (the CHAT_MSG_COMBAT_* / CHAT_MSG_SPELL_* family);
-- the Lab's live probe (IPROBE v0.17.34, Jason's real play,
-- 2026-12-13) proved that whole family is REFUSED at registration
-- on this client -- those events do not exist here, so the parse
-- layer built on them could never fire and kills, casts and combat
-- style never banked. The wires below are the ones the probe
-- verified live on this client:
--   * CHAT_MSG_COMBAT_XP_GAIN -- the death line rides it
--     ("Hatefury Betrayer dies, you gain 240 experience."), and XP
--     only lands for our own kills, so the named mob is credited.
--   * PARTY_KILL -- killer/victim GUIDs; a GUID->name map kept
--     from target/mouseover sightings names the victim.
--   * UNIT_DIED -- the dead unit's GUID; matched against the
--     current fight target's GUID.
--   * UNIT_SPELLCAST_START / UNIT_SPELLCAST_SUCCEEDED -- the
--     cast OCCURRENCE is bankable; the spell's identity is a
--     secret value for hostile mobs at every source the caster
--     census checked (event spellID, GetSpellInfo, cast-bar
--     name), so no name is ever read from these events.
-- Damage range is gone: no wire on this client carries a readable
-- damage number (UNIT_COMBAT amounts are secret, the spell-chat
-- family does not exist, the combat log is forbidden), so the
-- "Hits for" line and its tick box were removed in 0.2.0 rather
-- than left promising a fact IMOB cannot learn. Stun/fear
-- immunity likewise lost its only wire (the player's own spell
-- lines rode the dead family); flags already banked, or received
-- through sharing, still show in the tooltip as before.
-- Attribution stays by mob NAME (the bank is name-keyed) and a
-- fight fact is banked only for a mob already in the bank from a
-- sighting, the discipline the earlier paths used.
-- ------------------------------------------------------------------
local killStamp = {}  -- mob name -> GetTime() of the kill already credited

-- Credit a kill once: several wires can report the same kill (the
-- XP death line, PARTY_KILL), so a 5-second stamp keeps them from
-- double-counting (counts sit underneath the data; they must stay
-- honest). `own` is true only when the killer is proven to be the
-- player or pet (PARTY_KILL self/pet, XP death line — 1.1.5, John's
-- live catch: a targeted mob killed by a stranger credited him).
-- Party/raid kills bank for the pooled count, never as personal.
-- Loot attribution (most recent kill) follows own kills only.
local function CreditKill(name, xp, own)
  local rec = GetRecord(name, false)
  if not rec then return end
  local now = GetTime and GetTime() or 0
  local stamp = killStamp[name]
  if stamp and (now - stamp.at) < 5 then
    -- Same kill already banked (e.g. PARTY_KILL party wire first):
    -- an own report arriving second still earns the personal count.
    if own and not stamp.own then
      stamp.own = true
      rec.ownKills = (rec.ownKills or 0) + 1
      if xp and xp > 0 then
        if not rec.xpMin or xp < rec.xpMin then rec.xpMin = xp end
        if not rec.xpMax or xp > rec.xpMax then rec.xpMax = xp end
      end
      lastKillName, lastKillAt = name, now
      BumpDeposit(rec)
    end
    return
  end
  killStamp[name] = { at = now, own = own and true or false }
  rec.kills = rec.kills + 1
  -- Own kills (0.2.28, Thaxtin's ask from live play): a second
  -- counter only THIS client ever increments — it is never
  -- serialised, never shared, never merged, so the tooltip can
  -- set the player's own history beside the bank's pooled
  -- total. It counts from this build forward; kills banked
  -- before it are blended into the pooled number for good.
  if own then rec.ownKills = (rec.ownKills or 0) + 1 end
  -- First/last kill stamps (0.2.19, capture audit row 23): both
  -- absolute (MI2 stores last-kill as a duration since first — a
  -- quirk not copied). No tooltip line; bank data for the record.
  local nowT = time and time() or 0
  if nowT > 0 then
    if not rec.firstKill then rec.firstKill = nowT end
    rec.lastKill = nowT
  end
  -- XP per kill (0.2.19, row 10 — the settled exclusion reopened
  -- by Thaxtin's ruling, 2026-12-19): the amount rides the same
  -- XP line that credits the kill; banked as a RANGE, honest
  -- across the name's levels and the line's imperfect aim.
  if xp and xp > 0 then
    if not rec.xpMin or xp < rec.xpMin then rec.xpMin = xp end
    if not rec.xpMax or xp > rec.xpMax then rec.xpMax = xp end
  end
  if own then lastKillName, lastKillAt = name, now end
  if combatTarget and combatTarget.name == name then combatTarget = nil end
  BumpDeposit(rec)
end

-- GUID -> name map for PARTY_KILL: PARTY_KILL speaks only GUIDs,
-- so target and mouseover sightings remember which name a GUID
-- carried. Capped at ~200 entries, oldest dropped first.
local guidNames = {}
local guidOrder = {}
local function NoteUnitGUID(unit)
  if not unit or not UnitGUID or not UnitName then return end
  local okG, rawGuid = pcall(UnitGUID, unit)
  local guid = okG and PlainString(rawGuid) or nil
  if not guid then return end
  local okN, rawName = pcall(UnitName, unit)
  local name = okN and PlainString(rawName) or nil
  if not name then return end
  if not guidNames[guid] then
    guidOrder[#guidOrder + 1] = guid
    while #guidOrder > 200 do
      guidNames[table.remove(guidOrder, 1)] = nil
    end
  end
  guidNames[guid] = name
end

local function GroupGUID(unit)
  if not UnitGUID then return nil end
  local ok, guid = pcall(UnitGUID, unit)
  if ok then return PlainString(guid) end
  return nil
end

-- PARTY_KILL(killerGUID, victimGUID): credit the victim when the
-- killer is us, our pet, or anyone in our party/raid.
local function OnPartyKill(killerGUID, victimGUID)
  -- a secret GUID cannot be compared or used as a key (0.2.1): the
  -- kill is skipped on this wire; the XP line still credits it.
  killerGUID, victimGUID = PlainString(killerGUID), PlainString(victimGUID)
  if not killerGUID or not victimGUID then return end
  local name = guidNames[victimGUID]
  if not name then return end
  if killerGUID == GroupGUID("player") or killerGUID == GroupGUID("pet") then
    CreditKill(name, nil, true)
    return
  end
  for i = 1, 4 do
    if killerGUID == GroupGUID("party" .. i) then CreditKill(name) return end
  end
  for i = 1, 40 do
    if killerGUID == GroupGUID("raid" .. i) then CreditKill(name) return end
  end
end

-- The XP death line: "X dies, you gain N experience." XP only
-- lands for our own (or our pet's) kills, so the named mob is
-- credited outright; CreditKill's stamp dedupes it against the
-- PARTY_KILL / UNIT_DIED reports of the same kill.
local function ParseXPDeathLine(msg)
  if type(msg) ~= "string" then return end
  local name, xp = msg:match("^(.-) dies, you gain (%d+)")
  if name then CreditKill(name, tonumber(xp), true) return end
  name = msg:match("^(.-) dies, you gain")
  if name then CreditKill(name, nil, true) end
end

-- Casts (UNIT_SPELLCAST_START / UNIT_SPELLCAST_SUCCEEDED), as of
-- 0.2.3: OCCURRENCE ONLY. The Lab's caster census (IPROBE v0.17.37,
-- two of Jason's sessions, zero exceptions) proved a hostile mob's
-- spell identity is a secret value on this client at every source
-- — the event's spell ID, GetSpellInfo on it, and the unit's cast
-- bar name all read secret for enemy casts, while own-side casts
-- read plain. So IMOB banks THAT a mob casts, never WHAT: the
-- event firing for a unit in our fight sets styles.cast, which is
-- what the "Casts spells" line reports. The named-casts table
-- and its tooltip line stay (a record could still arrive by
-- sharing), they just have no local feeder. Collateral, stated
-- plainly: the cast-name paths were also the last feeders for the
-- enrage-by-cast-name and self-heal flags — the enrage flag keeps
-- its emote feeder; self-heal can no longer be learned locally
-- (banked and shared flags still render, as with immunities).
local function OnUnitSpellcast(unit, castGUID, spellID)
  if type(unit) ~= "string" or not UnitName then return end
  local ours = unit == "target" or unit == "mouseover" or unit == "focus"
    or unit == "softenemy" or unit:sub(1, 9) == "nameplate"
  local okN, rawName = pcall(UnitName, unit)
  local name = okN and PlainString(rawName) or nil
  if not name then return end
  if not ours and combatTarget and name == combatTarget.name then ours = true end
  if not ours then return end
  local rec = GetRecord(name, false)
  if not rec then return end
  if not rec.styles.cast then
    rec.styles.cast = true
    MarkDirty(rec)
  end
end

-- Combat style, melee side: REMOVED in 0.2.3. UNIT_COMBAT's WOUND
-- was banked as melee evidence in 0.2.0–0.2.2, but the Lab's
-- caster census tallied it: WOUND fires on every unit that TOOK
-- damage — spell hits on the pet included — so it never proved
-- the target dealt melee damage. The banked melee flags it wrote
-- are cleared at load (EnsureDB) on Jason's decision (2026-12-13):
-- a wire that cannot support the fact does not get to keep it.
-- Style now rests on cast occurrence alone (Spellcaster); a real
-- melee signal, if one is ever proven on this client, can earn
-- the Melee label back.

-- Skinning detection still polls the player's own cast bar (the
-- 0.2.0 UNIT_SPELLCAST wires are spent on mob casts, and catching
-- the END of the player's Skinning cast is simplest here): the
-- event frame's OnUpdate polls it a few times a second. When a
-- "Skinning" cast ends, the stamp is set; OnLootOpened decides from
-- the stamp, and an interrupted cast opens no loot window, so a
-- stale stamp can only mislabel a loot window opened within
-- seconds of it.
local castPollAt = 0
local function PollPlayerCast()
  if not UnitCastingInfo then lastPlayerCast = nil return end
  local ok, rawSpell = pcall(UnitCastingInfo, "player")
  if not ok then return end
  local spell = PlainString(rawSpell)
  if spell then
    lastPlayerCast = spell
  elseif lastPlayerCast then
    if lastPlayerCast == "Skinning" then
      lastSkinAt = GetTime and GetTime() or 0
    elseif lastPlayerCast == "Mining" or lastPlayerCast == "Herbalism" then
      -- Gather separation (0.2.19, capture audit row 25): a mining
      -- or herbalism cast ending just before a loot window means
      -- the window is gather yield, not a drop — it used to bank
      -- as ordinary drops, mislabelled.
      lastGatherSpell, lastGatherAt = lastPlayerCast, GetTime and GetTime() or 0
    end
    lastPlayerCast = nil
  end
end

-- Loot: items banked as drops of the mob most recently killed (or
-- the current dead target). A loot window opened just after the
-- player's own Skinning cast is skinning yield instead — the mob is
-- banked skinnable, and its items go to the skinning record. A
-- window just after Mining/Herbalism is gather yield (0.2.19).
--
-- The era counters (0.2.19, the capture audit's migration design):
-- from this build forward every resolved window counts — loots,
-- empty loots, presence-per-loot drop counts, era copper, era
-- vendor value — as MATCHED pairs, never blended with the pre-era
-- bank and never seeded from kills. Percentages divide within the
-- era only, and presence counting keeps them at 100 or under.
-- Forward declaration (the PlainString pattern, 0.2.15): the money
-- test is defined with the tooltip code further down, but the loot
-- path above it needs it too.
local MoneyKeyCopper
local CLOTH = {
  ["Linen Cloth"] = true, ["Wool Cloth"] = true, ["Silk Cloth"] = true,
  ["Mageweave Cloth"] = true, ["Runecloth"] = true,
  ["Netherweave Cloth"] = true, ["Frostweave Cloth"] = true,
  ["Embersilk Cloth"] = true,
}
local lastLootName, lastLootKey = nil, nil

local lastLootCountedAt = 0
-- Counted-corpse set (1.1.4 double-count fix, live 2026-12-28):
-- MI2_PartOfPreviousLoot shape from MobInfo2 MobInfo2.lua — a SET
-- of counted corpse GUIDs, not one last key. The single-key guard
-- escaped when a later event for the same corpse arrived with no
-- GUID (slots cleared under auto-loot): its key flipped to kill@
-- and no longer matched the stored GUID key, so it recounted.
local countedLootKeys, countedLootOrder = {}, {}
local function NoteCountedLoot(key)
  if not key or countedLootKeys[key] then return end
  countedLootKeys[key] = true
  countedLootOrder[#countedLootOrder + 1] = key
  if #countedLootOrder > 200 then
    countedLootKeys[table.remove(countedLootOrder, 1)] = nil
  end
end
-- Auto-loot route (1.1.4, live-proven miss 2026-12-28): LOOT_OPENED
-- does not reach us under auto-loot on this client. Copied
-- construction: MobInfo2 MI2_Events.lua registers LOOT_READY (slots
-- still readable, items+coin bank) and LOOT_CLOSED (empty auto-loot
-- corpse, the only event that fires). Same handler, same guards.
local function OnLootOpened(source)
  local now = GetTime and GetTime() or 0
  local name = lastKillName
  if not name and UnitExists and UnitExists("target") and UnitIsDead and UnitIsDead("target") then
    name = UnitName and UnitName("target") or nil
  end
  if not name then return end
  local rec = GetRecord(name, false)
  if not rec then return end
  local skinning = (now - lastSkinAt) < 6 and lastSkinAt > 0
  local gathering = (not skinning) and lastGatherAt > 0 and (now - lastGatherAt) < 6
  local slots = (GetNumLootItems and GetNumLootItems()) or 0
  -- Reopen guard: a corpse reopened re-fires this event and must
  -- not count twice. The window's key is its first slot's source
  -- GUID (MI2's proven route); a zero-slot window keys to the kill.
  local windowKey = nil
  if GetLootSourceInfo then
    for i = 1, slots do
      local ok, guid = pcall(GetLootSourceInfo, i)
      if ok and type(guid) == "string" and guid ~= "" then windowKey = guid break end
    end
  end
  local killKey = "kill@" .. tostring(lastKillAt)
  if windowKey then
    -- GUID present: the counted set decides. A different GUID is a
    -- different corpse even seconds later under the same name.
    if countedLootKeys[windowKey] then return end
  else
    -- No GUID (slots cleared / empty corpse): fall back to the
    -- kill stamp registered when this corpse counted, and to
    -- name + recent count for LOOT_CLOSED at any slot count.
    if countedLootKeys[killKey] then return end
    if source == "LOOT_CLOSED" and name == lastLootName
      and (now - lastLootCountedAt) < 3 then
      return
    end
    windowKey = killKey
  end
  -- Register BOTH keys so whichever shape the next event for this
  -- corpse arrives in, it is recognised as already counted.
  NoteCountedLoot(windowKey)
  NoteCountedLoot(killKey)
  lastLootName, lastLootKey = name, windowKey
  lastLootCountedAt = now
  -- Count the window BEFORE the slot loop, so empty windows —
  -- invisible to the old code — register as loots too.
  if skinning then
    rec.skins = (rec.skins or 0) + 1
  elseif not gathering then
    rec.loots = (rec.loots or 0) + 1
    rec.ownLoots = (rec.ownLoots or 0) + 1
  end
  local changed = true
  local presence, sawMoney, clothSeen = {}, false, false
  for i = 1, slots do
    local link = GetLootSlotLink and GetLootSlotLink(i) or nil
    local itemName, qty, quality = nil, nil, nil
    if link then itemName = link:match("%[(.-)%]") end
    if GetLootSlotInfo then
      local _, n, q, _, qual = GetLootSlotInfo(i)
      if not itemName then itemName = n end
      qty, quality = q, qual
    end
    if type(itemName) == "string" and itemName ~= "" then
      -- Quality (row 8): per slot, stored +1 on MI2's proven shape.
      if type(quality) == "number" then
        local q = quality + 1
        rec.quality[q] = (rec.quality[q] or 0) + 1
        if not rec.itemQuality[itemName] then rec.itemQuality[itemName] = q end
      end
      local copper = MoneyKeyCopper(itemName)
      if skinning then
        rec.flags.skinnable = true
        rec.skinDrops[itemName] = (rec.skinDrops[itemName] or 0) + 1
        presence[itemName] = true
      elseif gathering then
        rec.gatherDrops[itemName] = (rec.gatherDrops[itemName] or 0) + 1
      elseif copper then
        sawMoney = true
        rec.drops[itemName] = (rec.drops[itemName] or 0) + 1
        rec.pcopper = (rec.pcopper or 0) + copper
      else
        rec.drops[itemName] = (rec.drops[itemName] or 0) + 1
        presence[itemName] = true
        if CLOTH[itemName] then clothSeen = true end
        -- Vendor value (row 6): the item's sell price is a client
        -- fact (C_Item.GetItemInfo, field 11); the item ID rides
        -- the bank so auction lookups can find the item later.
        if link then
          local itemID = tonumber(link:match("item:(%d+)"))
          if itemID then
            if not rec.pitemID[itemName] then rec.pitemID[itemName] = itemID end
            local getInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo
            if getInfo then
              local ok, _, _, _, _, _, _, _, _, _, _, sellPrice = pcall(getInfo, itemID)
              if ok and type(sellPrice) == "number" and sellPrice > 0 then
                rec.pitemValue = (rec.pitemValue or 0) + sellPrice * (qty or 1)
              end
            end
          end
        end
      end
    end
  end
  if skinning then
    for item in pairs(presence) do rec.pskin[item] = (rec.pskin[item] or 0) + 1 end
  elseif not gathering then
    for item in pairs(presence) do rec.pdrops[item] = (rec.pdrops[item] or 0) + 1 end
    if clothSeen then rec.clothLoots = (rec.clothLoots or 0) + 1 end
    -- An empty loot banked nothing at all — no items, no money.
    if not sawMoney and not next(presence) then
      rec.emptyLoots = (rec.emptyLoots or 0) + 1
    end
  end
  if changed then MarkDirty(rec) end
end

-- Fleeing and help-calling have no combat-chat signal either;
-- the one honest signal is the mob's own emote/yell text ("attempts
-- to run away in fear", "calls for help"), matched against the mob
-- being fought. Nothing else is ever treated as evidence of either.
local function OnMonsterEmote(text, sender)
  -- Both values pass the guard at the door (0.2.15): a protected
  -- mob's emote text arrives secret, and the string work below —
  -- and the bank lookup by sender — threw on it (Carol's
  -- BugGrabber on 0.2.10: indexing the secret text, counter 15).
  text = PlainString(text)
  if not text then return end
  sender = PlainString(sender)
  local name = combatTarget and combatTarget.name or nil
  if sender and DB.mobs[sender] then name = sender end
  if not name then return end
  local rec = GetRecord(name, false)
  if not rec then return end
  local lower = text:lower()
  if lower:find("run away in fear", 1, true) then
    if not rec.flags.runs then rec.flags.runs = true MarkDirty(rec) end
  elseif lower:find("calls for help", 1, true) or lower:find("call for help", 1, true) then
    if not rec.flags.help then rec.flags.help = true MarkDirty(rec) end
  elseif lower:find("enraged", 1, true) then
    -- "%s becomes enraged!" — this client's own emote wording for a
    -- mob enraging (Jason's chat, Hatefury Hellcaller, 2026-12-13).
    -- The cast-name and aura-gain wires never see it; the emote is
    -- the announcement, and until 0.1.8 this handler had no branch
    -- for it, so the flag never set and the line never showed.
    if not rec.flags.enrage then rec.flags.enrage = true MarkDirty(rec) end
  end
end

-- ------------------------------------------------------------------
-- Tooltip: the only display (settled). Banked facts are added to a
-- mob's GameTooltip, each kind behind its own tick box with the
-- settled defaults — ON means "would change what the player does in
-- the next ten seconds".
-- ------------------------------------------------------------------
-- Money drops bank as coin strings ("1 Silver 60 Copper") keyed by
-- count. A key counts as money only if it is nothing but digits,
-- spaces and the three coin words — an item like "Silver Bar" never
-- parses (0.2.6's strict test, now shared): returns the pile's
-- copper value, or nil for a real item. Whitespace-variant duplicate
-- keys parse to the same copper, so they fold together wherever
-- money is summed or filtered.
function MoneyKeyCopper(key)
  if type(key) ~= "string" then return nil end
  local g = tonumber(key:match("(%d+)%s*Gold")) or 0
  local s = tonumber(key:match("(%d+)%s*Silver")) or 0
  local c = tonumber(key:match("(%d+)%s*Copper")) or 0
  if (g + s + c) == 0 then return nil end
  local rest = key:gsub("%d+%s*Gold", ""):gsub("%d+%s*Silver", ""):gsub("%d+%s*Copper", "")
  if not rest:match("^[%s\n]*$") then return nil end
  return (g * 10000) + (s * 100) + c
end

-- Copper as the family's short money text ("1g 4s", "22c").
local function MoneyText(copper)
  copper = math.floor(copper or 0)
  local g = math.floor(copper / 10000)
  local s = math.floor((copper % 10000) / 100)
  local c = copper % 100
  local bits = {}
  if g > 0 then bits[#bits + 1] = g .. "g" end
  if s > 0 then bits[#bits + 1] = s .. "s" end
  if c > 0 or #bits == 0 then bits[#bits + 1] = c .. "c" end
  return table.concat(bits, " ")
end

-- Auction prices (0.2.19, Thaxtin's terms): BORROWED at display
-- time from whichever pricing addon the player runs — never
-- banked, never shared, always labelled with the source. The four
-- routes mirror IOPEN's studied provider shapes exactly (same
-- preference order, same labels); every route is guarded and
-- pcall-isolated, so a broken engine falls through silently.
local function AuctionatorPrice(itemID)
  local db = Auctionator and Auctionator.Database
  if not (db and type(db.GetMeanPrice) == "function") then return nil end
  local days = 21
  local config = Auctionator.Config
  if config and type(config.Get) == "function" and config.Options
    and config.Options.AUCTION_MEAN_DAYS_LIMIT then
    local ok, configured = pcall(config.Get, config.Options.AUCTION_MEAN_DAYS_LIMIT)
    if ok and type(configured) == "number" and configured >= 1 then
      days = math.floor(configured)
    end
  end
  local ok, result = pcall(function() return db:GetMeanPrice(tostring(itemID), days) end)
  if ok and type(result) == "number" and result > 0 then return result end
  return nil
end

local function AuctionMasterPrice(itemID, itemLink)
  local api = AuctionMaster and AuctionMaster.API
  local fn = api and (api.GetUsualPrice or api.GetMarketPrice)
  if type(fn) ~= "function" then return nil end
  local ok, result = pcall(fn, itemLink or itemID)
  if ok and type(result) == "number" and result > 0 then return result end
  return nil
end

local function AuctioneerPrice(itemID, itemLink)
  local api = AucAdvanced and AucAdvanced.API
  if not api or type(api.GetMarketValue) ~= "function" then return nil end
  local ok, result = pcall(api.GetMarketValue, itemLink or itemID)
  if ok and type(result) == "number" and result > 0 then return result end
  return nil
end

local function TSMPrice(itemID, itemLink)
  if type(TSM_API) ~= "table" or type(TSM_API.GetCustomPriceValue) ~= "function" then return nil end
  local itemString
  if itemLink and type(TSM_API.ToItemString) == "function" then
    local ok, converted = pcall(TSM_API.ToItemString, itemLink)
    if ok and type(converted) == "string" then itemString = converted end
  end
  if not itemString then itemString = "i:" .. itemID end
  local ok, result = pcall(TSM_API.GetCustomPriceValue, "DBMarket", itemString)
  if ok and type(result) == "number" and result > 0 then return result end
  return nil
end

local PRICE_PROVIDERS = {
  { short = "Auctionator", get = AuctionatorPrice },
  { short = "AuctionMaster", get = AuctionMasterPrice },
  { short = "Auctioneer", get = AuctioneerPrice },
  { short = "TSM", get = TSMPrice },
}
-- (No price cache and no per-item source mixing: the auction line
-- prices every item through ONE provider — the first that yields
-- a price — so the line's label names the source of every number
-- in it.)

-- Quality colours for drop names and the overview line: the banked
-- quality is stored +1 (MI2's shape); ITEM_QUALITY_COLORS is
-- 0-based, so the stored index steps down one.
local QUALITY_NAMES = { "Poor", "Common", "Uncommon", "Rare", "Epic", "Legendary" }
local function QualityHex(storedQ)
  local col = ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[storedQ - 1]
  if not col then return nil end
  return string.format("%02x%02x%02x",
    math.floor((col.r or 1) * 255), math.floor((col.g or 1) * 255), math.floor((col.b or 1) * 255))
end

-- Fact-line builder (0.2.39, Bank tab brief condition 3): the
-- ONE source for what a record renders as. The GameTooltip path
-- (AddBankLines, below) and the panel's Bank tab both consume
-- these descriptors, so the pane can never drift from the
-- tooltip. The ONE deliberate split (1.1.2, Thaxtin 2026-12-25):
-- dropCap — the tooltip caps drops at three plus "+N more drops
-- — search the IMOB Bank" (space
-- is tight there); the Bank pane passes no cap and lists every
-- drop, because "+N more" you can never see is lame. Same facts,
-- same order, both surfaces otherwise. A descriptor is { left, right, r, g, b, rr, gg, bb,
-- wrap }: right nil means a full-width line in r/g/b (wrap is
-- its wrap flag); otherwise a two-column line, left text in
-- r/g/b and right text in rr/gg/bb.
-- compact (1.1.3, Thaxtin 2026-12-27 — the tooltip had grown
-- ridiculous): tooltip-only compression, same facts fewer lines.
-- Loot quality folds to one line, coin/vendor/auction fold to
-- one money line; the Bank pane passes no compact flag and
-- keeps the full breakdown.
-- full (1.1.5, Thaxtin's live catch 2026-12-28): the Bank pane
-- shows the WHOLE record — tooltip ticks govern the tooltip
-- only. Before this, flipping Loot drops and quality off to test tick
-- persistence also stripped drops/loot-quality/coin from the
-- pane; every tick had the same leak. Pane passes full=true
-- and every gate reads on; facts still show only when banked.
local function BuildBankLines(rec, dropCap, compact, full)
  local tt = DB.settings.tt
  if full then
    tt = {}
    for k in pairs(TT_DEFAULTS) do tt[k] = true end
  end
  local lines = {}
  local moneyParts = {}
  local function Line(text, r, g, b, wrap)
    lines[#lines + 1] = { left = text, r = r, g = g, b = b, wrap = wrap }
  end
  local function Double(left, right, r, g, b, rr, gg, bb)
    lines[#lines + 1] = { left = left, right = right,
      r = r, g = g, b = b, rr = rr, gg = gg, bb = bb }
  end
  -- Long lists (casts, drops, skins, zones, diet) are full-width
  -- lines, never right-column double lines (0.1.7): a wrapped
  -- right column collides with the next line's right value —
  -- Jason's screenshot showed Levels seen's "32-33" printed over
  -- the wrapped Drops text (2026-12-13). Full-width lines wrap
  -- cleanly; short values keep the two-column look.
  -- Warning lines are dressed loudly (0.2.6, Jason's direction after
  -- the MobInfo2 display study): asterisk markers, MI2's *RUNS* idea
  -- on our own lines — a warning skimmed past is a warning wasted.
  -- They lead the block, directly under the header (0.2.17, the
  -- gallery study): MI2 puts its loudest facts on the tooltip's own
  -- line 2, which our append-only rule bars — the top of our own
  -- block is the loudest slot we own, so the warnings live there,
  -- above Health, Fights and Casts.
  if tt.runs and rec.flags.runs then
    Line("* RUNS at low health *", 1, 0.45, 0.35)
  end
  if tt.help and rec.flags.help then
    Line("* CALLS FOR HELP *", 1, 0.45, 0.35)
  end
  -- split in 0.2.4: enrage is learnable (the emote wire); self-heal
  -- lost its last feeder with the spell names in 0.2.3, so each
  -- fact carries its own tick and its own honest panel label.
  if (tt.healEnrage and rec.flags.selfHeal) or (tt.enrage and rec.flags.enrage) then
    local parts = {}
    if tt.healEnrage and rec.flags.selfHeal then parts[#parts + 1] = "Heals itself" end
    if tt.enrage and rec.flags.enrage then parts[#parts + 1] = "* ENRAGES *" end
    Line(table.concat(parts, " · "), 1, 0.6, 0.3)
  end
  -- Health/mana lines carry no tick (1.1.4, Thaxtin): the client
  -- hides hostile health, so they almost never show — when banked
  -- data exists, it simply shows.
  if rec.hpMax then
    Double("Health", tostring(rec.hpMax), 0.9, 0.9, 0.9, 1, 1, 1)
  end
  if rec.mpMax then
    Double("Mana", tostring(rec.mpMax), 0.9, 0.9, 0.9, 1, 1, 1)
  end
  if tt.kind and rec.ctype then
    -- What it IS (0.2.33, Thaxtin's direction): the Fights line
    -- retired — everything fights, so the label carried nothing;
    -- the one reachable style (caster) already has its own line
    -- below ("Casts spells"). In its place, the mob's kind: its
    -- creature type, its family when one is banked (beasts), and
    -- its classification riders — all facts banked at sighting.
    -- Classification colour (0.2.39, Thaxtin's live call on the
    -- Misha tooltip): the type/family half renders body cream
    -- and only the rider is coloured, via hex escapes inside
    -- the string — Elite, Rare Elite and Boss in landmark gold,
    -- Rare in silver. No rider, plain cream.
    local detail = rec.ctype
    if rec.family then detail = detail .. " · " .. rec.family end
    if rec.class == "rare" then detail = detail .. " · |cffccd3e0Rare|r"
    elseif rec.class == "elite" then detail = detail .. " · |cffffd200Elite|r"
    elseif rec.class == "rareelite" then detail = detail .. " · |cffffd200Rare Elite|r"
    elseif rec.class == "worldboss" then detail = detail .. " · |cffffd200Boss|r" end
    Double("Kind", detail, 0.92, 0.90, 0.84, 0.92, 0.90, 0.84)
  end
  if tt.casts then
    local casts = SortedSetKeys(rec.casts, 6)
    if #casts > 0 then
      Line("Casts: " .. table.concat(casts, ", "), 0.85, 0.9, 1, true)
    elseif rec.styles.cast then
      -- occurrence only (0.2.3): a hostile mob's spell names are
      -- secret values on this client; that it casts is the fact.
      Line("Casts spells", 0.85, 0.9, 1)
    end
  end
  if tt.immune and (rec.flags.immStun or rec.flags.immFear) then
    local parts = {}
    if rec.flags.immStun then parts[#parts + 1] = "stun" end
    if rec.flags.immFear then parts[#parts + 1] = "fear" end
    Line("Immune to " .. table.concat(parts, " and "), 0.75, 0.85, 1)
  end
  if tt.drops then
    -- Tooltip tidy (0.2.17, settled with Thaxtin against MobInfo2's
    -- block): items only — coin piles are not items, and they have
    -- their own average line below; the old line listed them raw,
    -- wrapped into a paragraph blob, and set the whole tooltip's
    -- width. Most-seen first, at most four named, the rest counted.
    -- (The one-line form this comment described was itself retired
    -- in 0.2.29 for the downward list below — same width fault,
    -- one remove further out.)
    local all = SortedKeysByCount(rec.drops)
    local items = {}
    for _, item in ipairs(all) do
      if not MoneyKeyCopper(item) then items[#items + 1] = item end
    end
    -- Cloth at the top of the drops list (1.1.4, Thaxtin's live
    -- call): the farmer's scan line leads the list it summarizes,
    -- ahead of the named items and the loot-quality line.
    local function ClothLine()
      if (rec.clothLoots or 0) > 0 and (rec.loots or 0) > 0 then
        Line(string.format("Cloth: %d of %d loots", rec.clothLoots, rec.loots), 0.92, 0.90, 0.84)
      end
    end
    if #items > 0 then
      -- Downward list (0.2.29, Thaxtin's direction from his live
      -- Dread Swoop tooltip): the 0.2.17 one-line comma list set
      -- the whole tooltip's width — five named drops ran wider
      -- than the game world behind it. A header line, then one
      -- line per item: name left in its quality colour, count
      -- (and era percentage past the gate) right. Same cap.
      local shown = dropCap and math.min(#items, dropCap) or #items
      local eraLoots = rec.loots or 0
      Line("Drops seen:", 1, 0.82, 0.35)
      ClothLine()
      for i = 1, shown do
        -- Long names trimmed (0.2.17, gallery study; MI2 cuts at
        -- 35): a single full-length name could still set the width.
        local itemName = items[i]
        if #itemName > 30 then itemName = itemName:sub(1, 27) .. "..." end
        -- Names wear their banked quality colour (0.2.19, row 8).
        local hex = rec.itemQuality and rec.itemQuality[items[i]]
          and QualityHex(rec.itemQuality[items[i]])
        if hex then itemName = "|cff" .. hex .. itemName .. "|r" end
        local dropCount = rec.drops[items[i]] or 0
        local right = dropCount > 0 and ("x" .. dropCount) or "" -- seed items carry 0: listed, never counted (1.1.0)
        -- Era percentage (0.2.19, row 4): presence over era loots,
        -- shown only once the era has a denominator worth naming.
        if eraLoots >= 10 and rec.pdrops and rec.pdrops[items[i]] then
          local pct = math.min(100, math.ceil(rec.pdrops[items[i]] / eraLoots * 100))
          right = right .. " (" .. pct .. "%)"
        end
        Double(itemName, right, 0.9, 0.9, 0.9, 1, 1, 1)
      end
      if #items > shown then
        Line("+" .. (#items - shown) .. " more drops — search the IMOB Bank", 0.92, 0.90, 0.84)
      end
    else
      ClothLine()
    end
    -- Quality overview (0.2.19, row 8): coloured per-quality slot
    -- counts with their share of era loots, gated like the drop
    -- percentages — a rate needs a denominator worth the name.
    -- Downward from 0.2.29, same reason as the drops: the joined
    -- one-liner was the next width bomb waiting past the gate.
    if (rec.loots or 0) >= 10 then
      if compact then
        local parts = {}
        for q = 6, 1, -1 do
          local count = rec.quality and rec.quality[q] or 0
          if count > 0 then
            local pct = math.min(100, math.ceil(count / rec.loots * 100))
            local text = pct .. "% " .. string.lower(QUALITY_NAMES[q] or "")
            local hex = QualityHex(q)
            if hex then text = "|cff" .. hex .. text .. "|r" end
            parts[#parts + 1] = text
          end
        end
        if #parts > 0 then
          Line("Loot: " .. table.concat(parts, " · "), 0.9, 0.9, 0.9, true)
        end
      else
        local qshown = false
        for q = 6, 1, -1 do
          local count = rec.quality and rec.quality[q] or 0
          if count > 0 then
            if not qshown then
              Line("Loot quality:", 0.9, 0.9, 0.9)
              qshown = true
            end
            local pct = math.min(100, math.ceil(count / rec.loots * 100))
            local text = (QUALITY_NAMES[q] or "")
            local hex = QualityHex(q)
            if hex then text = "|cff" .. hex .. text .. "|r" end
            Double(text, count .. " (" .. pct .. "%)", 0.9, 0.9, 0.9, 1, 1, 1)
          end
        end
      end
    end
    -- Average coin (0.2.6, the one borrow from the MobInfo2 display
    -- study): money drops bank as coin strings ("1 Silver 60 Copper")
    -- keyed by count, so the average is computable from the bank
    -- itself, via MoneyKeyCopper. From 0.2.19 the ERA average (era
    -- copper over era loots — every loot in the denominator, money
    -- or not) replaces the money-event average once the record has
    -- era loots; the old figure overstated, as the capture audit
    -- showed, and pre-era records keep it until their first
    -- counted loot. Two eras, each matched, never blended.
    local coinTotal, coinLoots = 0, 0
    if (rec.loots or 0) > 0 then
      coinTotal, coinLoots = rec.pcopper or 0, rec.loots
    else
      for key, count in pairs(rec.drops) do
        local copper = MoneyKeyCopper(key)
        if copper then
          coinTotal = coinTotal + copper * (count or 1)
          coinLoots = coinLoots + (count or 1)
        end
      end
    end
    if coinLoots > 0 then
      local avg = math.floor(coinTotal / coinLoots + 0.5)
      local g = math.floor(avg / 10000)
      local s = math.floor((avg % 10000) / 100)
      local c = avg % 100
      local bits = {}
      if g > 0 then bits[#bits + 1] = g .. "g" end
      if s > 0 then bits[#bits + 1] = s .. "s" end
      if c > 0 or #bits == 0 then bits[#bits + 1] = c .. "c" end
      if compact then
        moneyParts[#moneyParts + 1] = "Coin " .. table.concat(bits, " ")
      else
        Double("Coin (average)", table.concat(bits, " "), 0.9, 0.9, 0.9, 1, 1, 1)
      end
    end
  end
  if tt.value and (rec.loots or 0) > 0 then
    -- Mob value (0.2.19, rows 6/7): era coin average plus era
    -- vendor-value average — the average vendor value of a
    -- kill, from matched era pairs only. The line carries the
    -- panel tick's own words (label settled 0.2.47).
    local total = ((rec.pcopper or 0) + (rec.pitemValue or 0)) / rec.loots
    if total > 0 then
      if compact then
        moneyParts[#moneyParts + 1] = "vendor " .. MoneyText(total)
      else
        Double("Average vendor value per kill", MoneyText(total), 0.9, 0.9, 0.9, 1, 1, 1)
      end
    end
    -- Auction value (0.2.19): expected auction worth per loot,
    -- priced LIVE from the player's own pricing addon and labelled
    -- with it, over era presence counts. Every item is priced
    -- through the one provider whose name the line carries. No
    -- provider, no line — the vendor line above is the floor.
    if (rec.loots or 0) >= 10 and rec.pdrops then
      for _, provider in ipairs(PRICE_PROVIDERS) do
        local sum, any = 0, false
        for item, presence in pairs(rec.pdrops) do
          local id = rec.pitemID and rec.pitemID[item] or nil
          if id then
            local price = provider.get(id, "item:" .. id)
            if price then sum = sum + price * presence any = true end
          end
        end
        if any and sum > 0 then
          if compact then
            moneyParts[#moneyParts + 1] = "AH " .. MoneyText(sum / rec.loots)
          else
            Double("Auction (" .. provider.short .. ")",
              MoneyText(sum / rec.loots), 0.9, 0.9, 0.9, 1, 1, 1)
          end
          break
        end
      end
    end
  end
  if compact and #moneyParts > 0 then
    Line(table.concat(moneyParts, " · "), 0.9, 0.9, 0.9, true)
  end
  if tt.skin and rec.flags.skinnable then
    local skins = SortedKeysByCount(rec.skinDrops, 2)
    local text = "Yes"
    if #skins > 0 then
      local parts = {}
      for _, item in ipairs(skins) do
        local part = item
        if (rec.skins or 0) >= 10 and rec.pskin and rec.pskin[item] then
          part = part .. " (" .. math.min(100,
            math.ceil(rec.pskin[item] / rec.skins * 100)) .. "%)"
        end
        parts[#parts + 1] = part
      end
      text = "Yes — " .. table.concat(parts, ", ")
    end
    Line("Skinnable: " .. text, 0.92, 0.90, 0.84, true)
  end
  if tt.skin and rec.gatherDrops and next(rec.gatherDrops) then
    local gathered = SortedKeysByCount(rec.gatherDrops, 3)
    local parts = {}
    for _, item in ipairs(gathered) do
      local gatherCount = rec.gatherDrops[item] or 0
        parts[#parts + 1] = gatherCount > 0 and (item .. " x" .. gatherCount) or item
    end
    Line("Gathered: " .. table.concat(parts, ", "), 0.92, 0.90, 0.84, true)
  end
  if tt.beast and rec.ctype == "Beast" then
    -- (Family rides the Kind line from 0.2.33; this block keeps
    -- the lore-fed facts: tameable both ways, and diet.)
    if rec.flags.tameable then
      local text = "Tameable"
      if rec.teaches then text = text .. " — pet ability: " .. rec.teaches end
      Line(text, 0.92, 0.90, 0.84, true)
    elseif rec.flags.notTameable then
      Line("Not tameable", 0.92, 0.90, 0.84, true)
    end
    if tt.diet and rec.diet then
      Line("Eats: " .. rec.diet, 1, 1, 1, true)
    end
  end
  if tt.xp and rec.xpMin then
    local range = rec.xpMin == rec.xpMax and tostring(rec.xpMin)
      or (rec.xpMin .. "-" .. (rec.xpMax or rec.xpMin))
    Double("XP", range, 0.9, 0.9, 0.9, 1, 1, 1)
    -- Kills to level (0.2.19, row 11): from the best XP seen for
    -- the name against the player's live XP; hidden at max level.
    if rec.xpMax and UnitXP and UnitXPMax then
      local cur, max = UnitXP("player"), UnitXPMax("player")
      if cur and max and max > 0 and cur < max and rec.xpMax > 0 then
        local n = math.ceil((max - cur - rec.xpMax) / rec.xpMax) + 1
        if n > 0 then
          Double("# to level", tostring(n), 0.9, 0.9, 0.9, 1, 1, 1)
        end
      end
    end
  end
  if tt.zones then
    -- Two zones named, the rest counted (0.2.17, gallery study):
    -- zone names are the widest value this block renders, and the
    -- non-wrapping right column must stay short (MI2 shows one).
    local zones = SortedSetKeys(rec.zones)
    if #zones > 0 then
      local text = zones[1]
      -- The first zone carries its coordinate centre (0.2.19,
      -- row 22): where in the zone this mob is actually found.
      local box = rec.loc and rec.loc[zones[1]]
      if box then
        text = text .. string.format(" (%.0f/%.0f)",
          (box.x1 + box.x2) / 2 * 100, (box.y1 + box.y2) / 2 * 100)
      end
      if zones[2] then text = text .. ", " .. zones[2] end
      if #zones > 2 then text = text .. ", +" .. (#zones - 2) .. " more" end
      Double("Seen in", text, 0.9, 0.9, 0.9, 1, 1, 1)
    end
  end
  -- Levels seen directly before counts (Thaxtin, 2026-12-28).
  if tt.levelRange and rec.lvlMin then
    local range = rec.lvlMin == rec.lvlMax and tostring(rec.lvlMin)
      or (rec.lvlMin .. "-" .. (rec.lvlMax or rec.lvlMin))
    Double("Levels seen", range, 0.9, 0.9, 0.9, 1, 1, 1)
  end
  if tt.counts and not rec._seedOnly then
    if compact then
      -- Tooltip counts are PERSONAL (1.1.3; seen dropped
      -- 1.1.4, Thaxtin 2026-12-28 — mouseover inflated it):
      -- own killed/looted only; bank-wide numbers live in
      -- the Bank pane. Omitted with no personal history.
      local parts = {}
      if (rec.ownKills or 0) > 0 then
        parts[#parts + 1] = string.format("Killed %d", rec.ownKills)
      end
      if (rec.ownLoots or 0) > 0 then
        parts[#parts + 1] = string.format(
          #parts == 0 and "Looted %d" or "looted %d", rec.ownLoots)
      end
      if #parts > 0 then
        Line(table.concat(parts, " · "), 0.6, 0.6, 0.6)
      end
    else
      local countsText = string.format("Seen %d · Killed %d", rec.sight or 0, rec.kills or 0)
      if (rec.ownKills or 0) > 0 then
        countsText = countsText .. string.format(" · yours %d", rec.ownKills)
      end
      if (rec.loots or 0) > 0 then
        countsText = countsText .. string.format(" · Looted %d", rec.loots)
        if (rec.emptyLoots or 0) > 0 then
          countsText = countsText .. string.format(" (%d empty)", rec.emptyLoots)
        end
      end
      Line(countsText, 0.6, 0.6, 0.6)
    end
  end
  return lines
end

local function AddBankLines(tooltip, unit)
  if not unit or not UnitExists(unit) then return end
  if UnitIsPlayer and UnitIsPlayer(unit) then return end
  local name = UnitName and UnitName(unit) or nil
  if not name then return end
  local rec = DisplayRecord(name)
  if not rec then return end
  -- Already-on guard (0.1.6): this client's unit tooltip REBUILDS in
  -- place while it stays up (health ticks during a fight), and each
  -- rebuild wipes lines added to it. The old shown-flag guard blocked
  -- re-adding after a rebuild until the tooltip hid — Jason watched
  -- the bank lines pop in and out at random on the same mob a second
  -- apart (2026-12-13). So don't trust a flag: look at the tooltip
  -- itself. If our header is already among its lines, they survived;
  -- if a rebuild wiped them, the header is gone and we add them anew.
  local tipName = tooltip.GetName and tooltip:GetName()
  if tipName and tooltip.NumLines then
    for i = 1, tooltip:NumLines() do
      local fs = _G[tipName .. "TextLeft" .. i]
      if fs and fs.GetText and fs:GetText() == "Ideal Monster Observation Bank" then
        return
      end
    end
  end
  local GOLD = { 1, 0.82, 0 }
  tooltip:AddLine(" ")
  tooltip:AddLine("Ideal Monster Observation Bank", GOLD[1], GOLD[2], GOLD[3])
  for _, line in ipairs(BuildBankLines(rec, DB.settings.tt.compactLoot ~= false and 3 or nil, true)) do
    if line.right ~= nil then
      tooltip:AddDoubleLine(line.left, line.right,
        line.r, line.g, line.b, line.rr, line.gg, line.bb)
    else
      tooltip:AddLine(line.left, line.r, line.g, line.b, line.wrap)
    end
  end
  tooltip:Show()
end

-- Tooltip hook (0.1.1, reshaped 0.2.6). v0.1.0 called
-- GameTooltip:HookScript in the middle of the file, unguarded; on
-- this client a HookScript call threw inside it (in the same chunk
-- as a forbidden event registration; the two were never isolated —
-- see the correction at InstallTooltipHook below), the main chunk
-- aborted at the hook, and everything below it — the event frame's
-- handlers and the slash command — never ran (Jason's BugGrabber,
-- 2026-12-06). 0.1.1 answered with SetScript chaining; 0.1.5 added
-- the TooltipDataProcessor door, which proved to be the only one
-- that fires here; 0.2.6 removed the chain (see InstallTooltipHook).
-- The install is pcall'd, the callback body is pcall'd, and the
-- call site is the LAST statement of this file — after the slash
-- command and the event wiring — so a tooltip failure can never
-- take the rest of the addon down again.
local function InstallTooltipHook()
  if GameTooltip and GameTooltip._imobHooked then return end
  -- One door since 0.2.6: TooltipDataProcessor's unit post-call —
  -- the route the family's audit found shipped Forever addons using
  -- for unit-tooltip lines on this engine, and the only door that
  -- has ever fired here. The 0.1.1-era legacy door (a SetScript
  -- REPLACEMENT chain on OnTooltipSetUnit/OnHide) was removed in
  -- 0.2.6 on the MobInfo2 fail-safe study: script replacement is
  -- IMOB's riskiest coexistence surface (any addon that also
  -- replaces rather than hooks can break the chain in either
  -- direction), the chain never fired on this engine (the bank
  -- filled on 0.1.4 while the standard tooltip stayed bare through
  -- it, TipTac on or off), and the HookScript alternative was
  -- left alone. Correction (0.2.38, reconciliation T1): the old
  -- note here claimed HookScript throws on GameTooltip on this
  -- client, full stop — that claim is struck. 0.1.0's chunk died
  -- at a HookScript call in the same breath as a forbidden event
  -- registration, the exact error text was never preserved, and
  -- five shipped Forever addons HookScript GameTooltip in
  -- production. The processor door needs no hook, so the question
  -- is moot for IMOB — but the record now says what it knows.
  -- What remains is append-only lines on the
  -- processor's sanctioned moment, which is gentler than MI2's own
  -- GameTooltip mode (it rewrites line 2; IMOB never touches an
  -- existing line).
  local function OnUnitTooltip(self)
    -- MobInfo2's GameTooltip-only discipline (0.2.6): the processor
    -- serves other tooltips too; IMOB's lines belong in GameTooltip
    -- and nowhere else.
    if self ~= GameTooltip then return end
    -- A forbidden tooltip is a protected surface (0.2.38,
    -- reconciliation T5): Sparkles and VendorKind both refuse
    -- one outright; IMOB's lines never belong there either.
    if self.IsForbidden and self:IsForbidden() then return end
    local ok, err = pcall(function()
      local _, unit = self:GetUnit()
      if unit then
        local rec = RecordSighting(unit)
        AddBankLines(self, unit)
        if rec then ScanBeastLore(unit, rec) end
      end
    end)
      end
  local ok, err = pcall(function()
    if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall
      and Enum and Enum.TooltipDataType and Enum.TooltipDataType.Unit then
      TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Unit,
        function(self) OnUnitTooltip(self) end)
      if GameTooltip then GameTooltip._imobHooked = true end
    end
  end)
  end

-- ------------------------------------------------------------------
-- Sharing (1.1.6): on by default, tick to turn off. Addons swap deposits in game —
-- on joining a group, and a guild swap once on login. Only records
-- changed since the last swap move (the dirty set); counts merge by
-- adding; nothing swaps inside an instance. One record per addon
-- message, sent through a small throttled queue so a big bank can
-- never flood the channel.
-- ------------------------------------------------------------------
local PREFIX = "IMOB1"
local sendQueue = {}
local sendTimer = 0

local function CleanField(s)
  if type(s) ~= "string" then return "" end
  return (s:gsub("[\t\n\r]", " "))
end

-- "name=count;name=count" for a count table, most-counted first.
local function PairField(t, limit)
  local out, n = {}, 0
  if type(t) ~= "table" then return "" end
  for _, item in ipairs(SortedKeysByCount(t, limit)) do
    n = n + 1
    out[n] = item .. "=" .. (t[item] or 1)
  end
  return table.concat(out, ";")
end

-- The quality counts, keyed by quality index: "1=12;2=30".
local function QualityField(t)
  if type(t) ~= "table" then return "" end
  local keys = {}
  for q in pairs(t) do keys[#keys + 1] = q end
  table.sort(keys)
  local out = {}
  for i, q in ipairs(keys) do out[i] = q .. "=" .. (t[q] or 0) end
  return table.concat(out, ";")
end

local function SerializeRecord(rec)
  local zones = table.concat(SortedSetKeys(rec.zones), ",")
  local casts = table.concat(SortedSetKeys(rec.casts, 12), ",")
  local styles = (rec.styles.ranged and "r" or "") ..
    (rec.styles.cast and "c" or "")
  local drops, dp = {}, 0
  for _, item in ipairs(SortedKeysByCount(rec.drops, 8)) do
    dp = dp + 1
    drops[dp] = item .. "=" .. (rec.drops[item] or 1)
  end
  local skins, sp = {}, 0
  for _, item in ipairs(SortedKeysByCount(rec.skinDrops, 4)) do
    sp = sp + 1
    skins[sp] = item .. "=" .. (rec.skinDrops[item] or 1)
  end
  local f = rec.flags
  local flags = (f.runs and "R" or "") .. (f.help and "H" or "") ..
    (f.selfHeal and "S" or "") .. (f.enrage and "E" or "") ..
    (f.immStun and "i" or "") .. (f.immFear and "f" or "") ..
    (f.skinnable and "k" or "") .. (f.tameable and "t" or "") ..
    (f.notTameable and "n" or "")
  local fields = {
    CleanField(rec.name), tostring(rec.sight or 0), tostring(rec.kills or 0),
    tostring(rec.lvlMin or ""), tostring(rec.lvlMax or ""),
    tostring(rec.hpMax or ""), CleanField(rec.ctype or ""),
    CleanField(rec.family or ""), CleanField(rec.class or ""),
    CleanField(zones), CleanField(casts), styles,
    -- legacy damage slots (removed in 0.2.0): still emitted so the
    -- wire positions never shift; receivers no longer read them.
    tostring(rec.dmgMin or ""), tostring(rec.dmgMax or ""),
    CleanField(table.concat(drops, ";")), CleanField(table.concat(skins, ";")),
    flags, CleanField(rec.diet or ""), CleanField(rec.teaches or ""),
    -- Era fields (0.2.19, fields 20-37): APPENDED, never inserted —
    -- every existing position stays stable, an old receiver ignores
    -- the tail, and a new receiver treats a 19-field message as
    -- era-absent. Era numerators and denominators always travel
    -- together. Coordinates (rec.loc) are NOT here: local only.
    tostring(rec.loots or 0), tostring(rec.emptyLoots or 0),
    CleanField(PairField(rec.pdrops, 8)), tostring(rec.pcopper or 0),
    tostring(rec.skins or 0), CleanField(PairField(rec.pskin, 4)),
    tostring(rec.pitemValue or 0),
    tostring(rec.xpMin or ""), tostring(rec.xpMax or ""),
    CleanField(QualityField(rec.quality)), CleanField(PairField(rec.itemQuality, 8)),
    tostring(rec.clothLoots or 0),
    tostring(rec.firstKill or ""), tostring(rec.lastKill or ""),
    tostring(rec.mpMax or ""), CleanField(rec.uclass or ""),
    CleanField(PairField(rec.gatherDrops, 4)), CleanField(PairField(rec.pitemID, 8)),
  }
  return "R\t" .. table.concat(fields, "\t")
end

local function Split(str, sep)
  local out, pos = {}, 1
  while true do
    local i = str:find(sep, pos, true)
    if not i then out[#out + 1] = str:sub(pos) break end
    out[#out + 1] = str:sub(pos, i - 1)
    pos = i + #sep
  end
  return out
end

local FLAGMAP = {
  R = "runs", H = "help", S = "selfHeal", E = "enrage",
  i = "immStun", f = "immFear", k = "skinnable", t = "tameable",
  n = "notTameable",
}

-- Numbers from the wire are validated, never trusted raw (0.2.38,
-- reconciliation S3): tonumber alone accepts "1e999" (inf) and
-- absurd magnitudes, and a crafted count would merge straight
-- into the bank. WireNum returns nil for anything non-finite,
-- negative or over the cap; counts floor to integers. The peers
-- do the same (RareScanner's parser, TomTom's coordinate checks).
local function WireNum(s, cap)
  local n = tonumber(s)
  if not n or n ~= n or n == math.huge or n == -math.huge or n < 0 then
    return nil
  end
  cap = cap or 100000000
  if n > cap then n = cap end
  return math.floor(n)
end

local function MergeRecord(fields)
  local name = fields[1]
  if type(name) ~= "string" or name == "" or #name > 64 then return false end
  local rec = GetRecord(name, true)
  if not rec then return false end
  local before = (rec.sight or 0) + (rec.kills or 0)
  rec.sight = rec.sight + (WireNum(fields[2]) or 0)
  rec.kills = rec.kills + (WireNum(fields[3]) or 0)
  local lo, hi = WireNum(fields[4]), WireNum(fields[5])
  if lo and (not rec.lvlMin or lo < rec.lvlMin) then rec.lvlMin = lo end
  if hi and (not rec.lvlMax or hi > rec.lvlMax) then rec.lvlMax = hi end
  local hp = WireNum(fields[6])
  if hp and (not rec.hpMax or hp > rec.hpMax) then rec.hpMax = hp end
  if fields[7] ~= "" and not rec.ctype then rec.ctype = fields[7] end
  if fields[8] ~= "" and not rec.family then rec.family = fields[8] end
  if fields[9] ~= "" and not rec.class then rec.class = fields[9] end
  for _, z in ipairs(Split(fields[10] or "", ",")) do
    if z ~= "" then rec.zones[z] = true end
  end
  for _, c in ipairs(Split(fields[11] or "", ",")) do
    if c ~= "" then rec.casts[c] = true end
  end
  local styles = fields[12] or ""
  -- no "m": melee flags are never merged in (0.2.3 — see EnsureDB)
  if styles:find("r", 1, true) then rec.styles.ranged = true end
  if styles:find("c", 1, true) then rec.styles.cast = true end
  -- Fields 13/14 were the damage range (removed in 0.2.0): the
  -- slots stay on the wire so field positions never shift, but
  -- their values are no longer read into the record.
  for _, pair in ipairs(Split(fields[15] or "", ";")) do
    local item, count = pair:match("^(.*)=(%d+)$")
    if item and item ~= "" then
      rec.drops[item] = (rec.drops[item] or 0) + (WireNum(count) or 1)
    end
  end
  for _, pair in ipairs(Split(fields[16] or "", ";")) do
    local item, count = pair:match("^(.*)=(%d+)$")
    if item and item ~= "" then
      rec.flags.skinnable = true
      rec.skinDrops[item] = (rec.skinDrops[item] or 0) + (WireNum(count) or 1)
    end
  end
  local flags = fields[17] or ""
  for i = 1, #flags do
    local key = FLAGMAP[flags:sub(i, i)]
    if key then rec.flags[key] = true end
  end
  -- The tameable pair is exclusive (0.2.32): flags merge
  -- additively, so an answer arriving by share must retire the
  -- opposite answer banked earlier — the sender's lore state is
  -- self-consistent and is the newer word.
  if flags:find("n", 1, true) then rec.flags.tameable = nil end
  if flags:find("t", 1, true) then rec.flags.notTameable = nil end
  if fields[18] ~= "" and not rec.diet then rec.diet = fields[18] end
  if fields[19] ~= "" and not rec.teaches then rec.teaches = fields[19] end
  -- Era fields (0.2.19, fields 20-37): merged only when present, so
  -- a legacy 19-field message merges legacy facts only, and an era
  -- numerator never lands without its denominator beside it.
  if fields[20] then
    rec.loots = (rec.loots or 0) + (WireNum(fields[20]) or 0)
    rec.emptyLoots = (rec.emptyLoots or 0) + (WireNum(fields[21]) or 0)
    for _, pair in ipairs(Split(fields[22] or "", ";")) do
      local item, count = pair:match("^(.*)=(%d+)$")
      if item and item ~= "" then rec.pdrops[item] = (rec.pdrops[item] or 0) + (WireNum(count) or 1) end
    end
    rec.pcopper = (rec.pcopper or 0) + (WireNum(fields[23]) or 0)
    rec.skins = (rec.skins or 0) + (WireNum(fields[24]) or 0)
    for _, pair in ipairs(Split(fields[25] or "", ";")) do
      local item, count = pair:match("^(.*)=(%d+)$")
      if item and item ~= "" then rec.pskin[item] = (rec.pskin[item] or 0) + (WireNum(count) or 1) end
    end
    rec.pitemValue = (rec.pitemValue or 0) + (WireNum(fields[26]) or 0)
    local xlo, xhi = WireNum(fields[27]), WireNum(fields[28])
    if xlo and (not rec.xpMin or xlo < rec.xpMin) then rec.xpMin = xlo end
    if xhi and (not rec.xpMax or xhi > rec.xpMax) then rec.xpMax = xhi end
    for _, pair in ipairs(Split(fields[29] or "", ";")) do
      local q, count = pair:match("^(%d+)=(%d+)$")
      if q then local qn = WireNum(q) if qn and qn <= 10 then rec.quality[qn] = (rec.quality[qn] or 0) + (WireNum(count) or 0) end end
    end
    for _, pair in ipairs(Split(fields[30] or "", ";")) do
      local item, q = pair:match("^(.*)=(%d+)$")
      if item and item ~= "" and not rec.itemQuality[item] then rec.itemQuality[item] = WireNum(q) end
    end
    rec.clothLoots = (rec.clothLoots or 0) + (WireNum(fields[31]) or 0)
    local fk, lk = WireNum(fields[32], 4000000000), WireNum(fields[33], 4000000000)
    if fk and (not rec.firstKill or fk < rec.firstKill) then rec.firstKill = fk end
    if lk and (not rec.lastKill or lk > rec.lastKill) then rec.lastKill = lk end
    local mp = WireNum(fields[34])
    if mp and (not rec.mpMax or mp > rec.mpMax) then rec.mpMax = mp end
    if fields[35] and fields[35] ~= "" and not rec.uclass then rec.uclass = fields[35] end
    for _, pair in ipairs(Split(fields[36] or "", ";")) do
      local item, count = pair:match("^(.*)=(%d+)$")
      if item and item ~= "" then rec.gatherDrops[item] = (rec.gatherDrops[item] or 0) + (WireNum(count) or 1) end
    end
    for _, pair in ipairs(Split(fields[37] or "", ";")) do
      local item, id = pair:match("^(.*)=(%d+)$")
      if item and item ~= "" and not rec.pitemID[item] then rec.pitemID[item] = WireNum(id) end
    end
  end
  local after = (rec.sight or 0) + (rec.kills or 0)
  return after > before
end

-- Wire framing (0.2.38, reconciliation S4): the client's addon
-- channel caps a message at 255 bytes — the whole field observes
-- it (GRM hard-fails there, TomTom budgets 255 minus prefix,
-- IGROW caps at 240) — and IMOB's richest records serialize past
-- it (measured on the real banks: 24 of 779 records, max 315).
-- An oversize record is therefore split into "P" parts under a
-- small header; a record that fits keeps the single "R" message,
-- so the wire stays append-compatible: an old receiver drops "P"
-- as an unknown kind, which loses nothing it could have taken.
local WIRE_CAP = 250
local function SplitForWire(msg, name)
  if #msg <= WIRE_CAP then return { msg } end
  local chunkLen = 200
  local total = math.ceil(#msg / chunkLen)
  while true do
    local header = "P\t" .. name .. "\t" .. total .. "/" .. total .. "\t"
    if #header + chunkLen <= WIRE_CAP or chunkLen <= 40 then break end
    chunkLen = chunkLen - 20
    total = math.ceil(#msg / chunkLen)
  end
  local parts = {}
  for i = 1, total do
    parts[i] = "P\t" .. name .. "\t" .. i .. "/" .. total .. "\t" ..
      msg:sub((i - 1) * chunkLen + 1, i * chunkLen)
  end
  return parts
end

local function QueueSync(channel)
  if not DB.settings.share then return end
  if IsInInstance and IsInInstance() then return end -- no swapping inside an instance
  local keys = {}
  for k in pairs(DB.dirty) do keys[#keys + 1] = k end
  table.sort(keys)
  local sent = 0
  for _, k in ipairs(keys) do
    if sent >= 25 then break end -- per-trigger cap; the rest stay dirty for next time
    local rec = DB.mobs[k]
    if rec then
      -- Dirty clears at SEND time now, not here (0.2.38): a delta
      -- whose send failed used to be lost silently with its flag.
      local msg = SerializeRecord(rec)
      sendQueue[#sendQueue + 1] =
        { channel = channel, name = k, msg = msg, parts = SplitForWire(msg, k) }
      sent = sent + 1
    else
      DB.dirty[k] = nil
    end
  end
end

local function ProcessSendQueue(elapsed)
  if #sendQueue == 0 then return end
  sendTimer = sendTimer - (elapsed or 0)
  if sendTimer > 0 then return end
  sendTimer = 0.25
  local item = sendQueue[1]
  if not item then return end
  item.nextPart = (item.nextPart or 0) + 1
  local part = item.parts[item.nextPart]
  local ok, res
  if C_ChatInfo and C_ChatInfo.SendAddonMessage then
    ok, res = pcall(C_ChatInfo.SendAddonMessage, PREFIX, part, item.channel)
  elseif SendAddonMessage then
    ok, res = pcall(SendAddonMessage, PREFIX, part, item.channel)
  else
    ok = false
  end
  -- A failed send drops the item but NOT the delta (0.2.38): the
  -- record simply stays dirty and re-queues at the next trigger.
  -- Failure is a pcall error, an explicit false, or a non-Success
  -- result code where the client reports one (TomTom and IGROW
  -- both read it; a nil result counts as sent, the older shape).
  local failed = (not ok) or res == false or
    (type(res) == "number" and Enum and Enum.SendAddonMessageResult
      and res ~= Enum.SendAddonMessageResult.Success)
  if failed then
    table.remove(sendQueue, 1)
    return
  end
  if item.nextPart >= #item.parts then
    table.remove(sendQueue, 1)
    -- Clear dirty only if the record has not changed since it was
    -- queued — a newer change keeps its flag and rides next time.
    local rec = DB.mobs[item.name]
    if rec and DB.dirty[item.name] and SerializeRecord(rec) == item.msg then
      DB.dirty[item.name] = nil
    end
  end
end

-- This client reports addon-message senders by FULL name ("Thaxtin
-- Liddlefeetz") while UnitName("player") does not match that string,
-- so the bare comparison let a player's own guild swaps merge back
-- into their own bank (proven by the 0.2.10 sender log: three
-- self-merges in one evening). Compare full name and first token too.
local function IsSelfSender(sender)
  if type(sender) ~= "string" or sender == "" then return false end
  local me = UnitName and UnitName("player")
  if me and sender == me then return true end
  local full = GetUnitName and GetUnitName("player", true)
  if full and sender == full then return true end
  local sFirst = sender:match("^(%S+)")
  local mFirst = (full or me) and (full or me):match("^(%S+)")
  return sFirst ~= nil and mFirst ~= nil and sFirst == mFirst
end

-- Part reassembly (0.2.38): keyed by sender + record name, a
-- 15-second expiry swept on each arrival, at most 4 records in
-- flight per sender and 8 parts per record (APR's discipline at
-- IMOB's scale). A completed buffer returns the whole "R" string.
local reassembly = {}
local function HandlePart(msg, sender)
  local name, idx, total, chunk =
    msg:match("^P\t(.-)\t(%d+)/(%d+)\t(.*)$")
  if not name or name == "" then return nil end
  idx, total = tonumber(idx), tonumber(total)
  if not idx or not total or total < 1 or total > 8
    or idx < 1 or idx > total then return nil end
  local now = (GetTime and GetTime()) or 0
  for key, buf in pairs(reassembly) do
    if now - (buf.at or 0) > 15 then reassembly[key] = nil end
  end
  local key = (sender or "") .. "\n" .. name
  local buf = reassembly[key]
  if not buf or buf.total ~= total then
    local pending = 0
    local head = (sender or "") .. "\n"
    for k2 in pairs(reassembly) do
      if k2:sub(1, #head) == head then pending = pending + 1 end
    end
    if pending >= 4 then return nil end
    buf = { parts = {}, total = total, at = now }
    reassembly[key] = buf
  end
  buf.parts[idx] = chunk
  buf.at = now
  for i = 1, total do
    if buf.parts[i] == nil then return nil end
  end
  reassembly[key] = nil
  return table.concat(buf.parts)
end

local function OnAddonMessage(prefix, msg, channel, sender)
  if prefix ~= PREFIX then return end
  if not DB.settings.share then return end
  if type(msg) ~= "string" then return end
  -- Only the distributions IMOB itself sends on are accepted
  -- (0.2.38, reconciliation S1): channel routing then enforces
  -- roster membership the way the field's peers require, and a
  -- stranger's whisper carrying the prefix no longer merges.
  if channel ~= "GUILD" and channel ~= "PARTY" and channel ~= "RAID" then
    return
  end
  if IsSelfSender(sender) then return end
  if msg:sub(1, 2) == "P\t" then
    msg = HandlePart(msg, sender)
    if not msg then return end
  end
  local fields = Split(msg, "\t")
  if fields[1] ~= "R" then return end
  table.remove(fields, 1)
  if MergeRecord(fields) then
    DB.stats.received = DB.stats.received + 1
    sessionReceived = sessionReceived + 1
  end
end

-- ------------------------------------------------------------------
-- UI. House style follows IDLE/IRS: dialog frame with gold border,
-- hairline gold edges, pale-gold text. One panel, four tabs —
-- Options, What's New, About, Bank (the fourth from 0.2.39).
-- ------------------------------------------------------------------
local HOUSE_EDGE = { 0.85, 0.65, 0.25 }
local function HouseBackdrop(frame, bgR, bgG, bgB, edge)
  frame:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8",
    edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
  frame:SetBackdropColor(bgR, bgG, bgB, 1)
  frame:SetBackdropBorderColor(edge[1], edge[2], edge[3], 1)
end

local panel = nil
-- The real refresh lives in Titan.lua (NS.RefreshTitan); this
-- delegate keeps the core's call sites unchanged and silent
-- when the Titan file has not provided one.
local function RefreshTitan()
  if NS.RefreshTitan then pcall(NS.RefreshTitan) end
end
local RefreshStatement = function() end
local ApplyMinimapVisibility = function() end

-- The two behaviour writes every surface shares (1.1.1, Thaxtin
-- 2026-12-24): panel ticks and both right-click menus land here,
-- so each writes exactly what the others write, same store, live
-- both ways, open panel ticks redrawn at once.
local function SyncPanelChecks()
  if panel and panel.checks then
    for _, cb in ipairs(panel.checks) do
      if cb.imobGet then cb:SetChecked(cb.imobGet()) end
    end
  end
  if panel and panel.barScaleSlider then
    local scale = DB.settings.barScale
    if type(scale) ~= "number" then scale = 1 end
    local pct = math.floor(scale * 100 + 0.5)
    panel.barScaleSlider._syncing = true
    panel.barScaleSlider:SetValue(pct)
    panel.barScaleSlider._syncing = false
    if panel.barScaleValue then
      panel.barScaleValue:SetText(pct .. "%")
    end
  end
end
local function SetShare(v)
  DB.settings.share = v and true or false
  SyncPanelChecks()
end
local function SetDatabase(v)
  DB.settings.useDatabase = v and true or false
  if DB.settings.useDatabase then LoadSeedDatabase() end
  if panel and panel.RefreshBankList then panel.RefreshBankList() end
  RefreshStatement()
  SyncPanelChecks()
end
local function FlipShare() SetShare(not DB.settings.share) end
local function FlipDatabase() SetDatabase(not DB.settings.useDatabase) end
local function FlipCompactLoot()
  DB.settings.tt.compactLoot = DB.settings.tt.compactLoot == false
  SyncPanelChecks()
end
-- Profession ticks on the menus too (1.1.4, Thaxtin): skinnable
-- and tameable flip by character, so they ride right-click beside
-- compact loot. Same store as Options; panel redrawn on flip.
local function FlipSkin()
  DB.settings.tt.skin = DB.settings.tt.skin == false
  SyncPanelChecks()
end
local function FlipBeast()
  DB.settings.tt.beast = not DB.settings.tt.beast
  SyncPanelChecks()
end
-- What-to-show submenu flip (1.1.7-T): one write path for
-- every TT_BOXES tick from any right-click menu; same store
-- as Options, panel redrawn on flip.
local function FlipTT(key)
  DB.settings.tt[key] = not DB.settings.tt[key]
  SyncPanelChecks()
end
-- Bar ticks (1.1.7, SOP section 28): one write path for
-- panel, minimap/bar menus and Titan, same shape as the
-- ticks above. Bar.lua owns visibility/snap mechanics.
local function SetShowBar(v)
  DB.settings.showBar = v and true or false
  if NS.ApplyBarVisibility then NS.ApplyBarVisibility() end
  SyncPanelChecks()
end
local function SetBarSnap(v)
  DB.settings.barSnap = v and true or false
  if NS.ApplyBarSnap then NS.ApplyBarSnap() end
  SyncPanelChecks()
end
local function FlipShowBar()
  SetShowBar(DB.settings.showBar == false)
end
local function FlipBarSnap()
  SetBarSnap(DB.settings.barSnap == false)
end
-- Lock bar tick (SOP section 28 Option B): one write
-- path for every right-click menu. Copied: IDATA
-- Core.lua D.SetBarLocked shared-setter shape.
local function SetBarLocked(v)
  DB.settings.barLocked = v and true or false
  SyncPanelChecks()
end
local function FlipBarLocked()
  SetBarLocked(DB.settings.barLocked ~= true)
end


-- Tick order mirrors BuildBankLines display order (1.1.4,
-- Thaxtin's direction): read down the left column, then the
-- right, and you read the tooltip top to bottom.
local TT_BOXES = {
  { "runs", "Runs at low health" },
  { "help", "Calls for help" },
  { "healEnrage", "Heals itself (when seen)" },
  { "enrage", "Enrages" },
  { "kind", "What it is (kind and family)" },
  { "casts", "Casts spells" },
  { "immune", "Immune to stun or fear (when seen)" },
  { "drops", "Loot drops and quality" },
  { "compactLoot", "Compact loot" },
  { "value", "Average vendor value per kill" },
  { "skin", "Skinnable" },
  { "beast", "Tameable, and its pet ability" },
  { "diet", "What a tameable eats" },
  { "xp", "XP per kill" },
  { "zones", "All zones seen" },
  { "levelRange", "Level range" },
  { "counts", "Killed and looted counts" },
}

-- SkinScrollBar (0.2.45, Thaxtin's nitpick): with the arrows
-- gone the stock bar still read chunky next to the family's
-- slim bars. The family recipe, read at source from IRS's
-- MakeScrollList: a bare slider, 10 wide, NO track texture,
-- thumb "Interface\Buttons\WHITE8X8" tinted (0.55, 0.48,
-- 0.3). Skin the template bar to that recipe: narrow it to
-- 10 with its RIGHT edge held where the template put it,
-- swap the thumb for the family's, and hide every other
-- texture region the template hangs on the bar — the stock
-- track look. Every access is guarded: an unexpected shape
-- on this client is a no-op, never an error. The skin rides
-- PlainScrollBar, so it is reasserted at the same creation
-- and refresh sites as the arrow hide (0.2.43/0.2.44).
local function SkinScrollBar(scroll, bar)
  -- Narrow to the family's 10, holding the right edge:
  -- left-anchored points shift right by the width given
  -- up, centre-anchored points by half of it, and
  -- right-anchored points already pin the edge and stay
  -- untouched. Vertical anchors and offsets never move.
  if type(bar.GetWidth) == "function" and type(bar.SetWidth) == "function" then
    local w = bar:GetWidth()
    if w and w > 10 then
      if type(bar.GetNumPoints) == "function" and type(bar.GetPoint) == "function"
        and type(bar.ClearAllPoints) == "function" and type(bar.SetPoint) == "function" then
        local pts = {}
        for i = 1, bar:GetNumPoints() do
          pts[i] = { bar:GetPoint(i) }
        end
        bar:ClearAllPoints()
        for _, p in ipairs(pts) do
          local point, rel, relPoint, x, y = p[1], p[2], p[3], p[4] or 0, p[5] or 0
          if point == "TOPLEFT" or point == "BOTTOMLEFT" or point == "LEFT" then
            x = x + (w - 10)
          elseif point == "CENTER" or point == "TOP" or point == "BOTTOM" then
            x = x + (w - 10) / 2
          end
          bar:SetPoint(point, rel, relPoint, x, y)
        end
      end
      bar:SetWidth(10)
    end
  end
  -- The family's thumb, created once per bar: WHITE8X8
  -- tinted dim gold. It inherits the stock thumb's anchor
  -- points before the swap, so the template's own thumb
  -- placement keeps working — and the 0.2.43 re-anchor in
  -- PlainScrollBar still runs on it afterwards. Its height
  -- stays the template's own (a scrollbar thumb is sized
  -- by its content); the family's fixed 36 belongs to
  -- IRS's hand-rolled row list, not to a scroll child.
  local thumb = bar._imobThumb
  if not thumb and type(bar.CreateTexture) == "function"
    and type(bar.SetThumbTexture) == "function" then
    thumb = bar:CreateTexture(nil, "OVERLAY")
    if thumb then
      thumb:SetTexture("Interface\\Buttons\\WHITE8X8")
      if type(thumb.SetVertexColor) == "function" then
        thumb:SetVertexColor(0.55, 0.48, 0.3)
      end
      thumb:SetSize(10, 36)
      if type(bar.GetThumbTexture) == "function"
        and type(thumb.SetPoint) == "function" then
        local old = bar:GetThumbTexture()
        if old and old ~= thumb and type(old.GetNumPoints) == "function" then
          for i = 1, old:GetNumPoints() do
            thumb:SetPoint(old:GetPoint(i))
          end
        end
      end
      bar._imobThumb = thumb
    end
  end
  if thumb and type(bar.SetThumbTexture) == "function" then
    if type(bar.GetThumbTexture) ~= "function" or bar:GetThumbTexture() ~= thumb then
      bar:SetThumbTexture(thumb)
    end
    if type(thumb.SetTexture) == "function" then
      thumb:SetTexture("Interface\\Buttons\\WHITE8X8")
    end
    if type(thumb.SetVertexColor) == "function" then
      thumb:SetVertexColor(0.55, 0.48, 0.3)
    end
    if type(thumb.Show) == "function" then thumb:Show() end
  end
  -- No track: hide every texture region on the bar that is
  -- not the thumb — the stock track and the retired stock
  -- thumb both live there — and any texture on a Track
  -- child, if this template carries one.
  if type(bar.GetRegions) == "function" then
    for _, region in ipairs({ bar:GetRegions() }) do
      if region and region ~= thumb
        and type(region.GetObjectType) == "function"
        and region:GetObjectType() == "Texture"
        and type(region.Hide) == "function" then
        region:Hide()
      end
    end
  end
  local track = bar.Track
  if track and type(track.GetRegions) == "function" then
    for _, region in ipairs({ track:GetRegions() }) do
      if region and type(region.GetObjectType) == "function"
        and region:GetObjectType() == "Texture"
        and type(region.Hide) == "function" then
        region:Hide()
      end
    end
  end
end

-- PlainScrollBar (0.2.43, Thaxtin's live catch): the stock
-- UIPanelScrollFrameTemplate scrollbar carries Blizzard's up
-- and down arrow buttons, and no other Ideal addon shows
-- them — IRS's MakeScrollList and IDLE's bar are hand-rolled
-- plain sliders. Hide both buttons on every IMOB scroll bar
-- so the bars read plain like the family's.
-- 0.2.44 (Thaxtin's live catch on 0.2.43): the creation-time
-- hide alone did NOT hold. This client's template manages
-- its buttons' visibility continuously and brings them back
-- on its own refreshes — shipped Forever code does the same
-- from the other side (ForeverDungeonJournal reasserts its
-- buttons' state on every visibility update). So the hide
-- is reasserted in the same breath at every refresh site
-- IMOB already runs: SizeNews, SizeAbout, RefreshBankFacts
-- and RefreshBankList each call PlainScrollBar where they
-- show or hide their bar. No timers, no polling; wheel and
-- drag are the template's own and do not move.
-- 0.2.45: PlainScrollBar also skins the bar to the family's
-- recipe (SkinScrollBar above) in the same breath, so the
-- slim plain look is reasserted at the same sites.
local function PlainScrollBar(scroll)
  local bar = scroll and scroll.ScrollBar
  if not bar then return end
  local up, down = bar.ScrollUpButton, bar.ScrollDownButton
  if not (up and down) and type(bar.GetChildren) == "function" then
    -- Fallback: find the buttons among the bar's children by
    -- name (the template names them $parentScrollUpButton /
    -- $parentScrollDownButton).
    for _, child in ipairs({ bar:GetChildren() }) do
      local name = type(child.GetName) == "function" and child:GetName() or nil
      if name then
        if not up and name:find("ScrollUpButton", 1, true) then up = child end
        if not down and name:find("ScrollDownButton", 1, true) then down = child end
      end
    end
  end
  if up then up:Hide() end
  if down then down:Hide() end
  SkinScrollBar(scroll, bar) -- 0.2.45: the family's skin, same reassert
  -- Reclaim the track the buttons reserved — but only where
  -- the thumb actually hangs off a button. If the thumb is
  -- anchored to the bar itself, the geometry is already
  -- whole and stays exactly as the template made it.
  if up and down and type(bar.GetThumbTexture) == "function" then
    local thumb = bar:GetThumbTexture()
    if thumb and type(thumb.GetNumPoints) == "function" then
      local anchored = false
      for i = 1, thumb:GetNumPoints() do
        local _, rel = thumb:GetPoint(i)
        if rel == up or rel == down then anchored = true break end
      end
      if anchored then
        thumb:ClearAllPoints()
        thumb:SetPoint("TOPLEFT", bar, "TOPLEFT", 0, 0)
        thumb:SetPoint("BOTTOMRIGHT", bar, "BOTTOMRIGHT", 0, 0)
      end
    end
  end
end

-- Canonical panel seat (placement sweep 2026-12-30:
-- panel was movable but its spot was never saved, so
-- every reload recentred it). Copied: IDATA Panel.lua
-- CanonicalPanelSeat + Logic.lua PanelDropPoint/
-- ClampRectToScreen -- one TOPLEFT point against
-- UIParent, clamped on screen, flush to a screen edge
-- inside the 24 snap catch; named-frame client
-- layout-local restore cleared (SetUserPlaced false)
-- so the saved point is the one truth. No saved
-- point = centre, as before.
local function PanelDropPoint(left, top, w, h, screenW, screenH)
  if type(screenW) == "number" and screenW > 0 then
    left = math.max(0, math.min(left, screenW - (w or 0)))
  end
  if type(screenH) == "number" and screenH > 0 then
    top = math.max(math.min(h or 0, screenH),
      math.min(top, screenH))
  end
  if type(screenW) == "number" and screenW > 0
      and type(w) == "number" and w > 0 then
    if w >= screenW or left <= 24 then
      left = 0
    elseif screenW - (left + w) <= 24 then
      left = screenW - w
    end
  end
  if type(screenH) == "number" and screenH > 0
      and type(h) == "number" and h > 0 then
    if h >= screenH or screenH - top <= 24 then
      top = screenH
    elseif top - h <= 24 then
      top = h
    end
  end
  return left, top
end
local function CanonicalPanelSeat(frame, save)
  if type(frame.SetUserPlaced) == "function" then
    frame:SetUserPlaced(false)
  end
  local left, top = frame:GetLeft(), frame:GetTop()
  if not left or not top then return end
  local x, y = PanelDropPoint(left, top,
    frame:GetWidth(), frame:GetHeight(),
    UIParent:GetWidth(), UIParent:GetHeight())
  frame:ClearAllPoints()
  frame:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", x, y)
  if save then
    DB.settings.panelX, DB.settings.panelY = x, y
  end
end

local function CreatePanel()
  if panel then return panel end
  panel = CreateFrame("Frame", "IdealMonsterObservationBankPanel", UIParent, "BackdropTemplate")
  panel:SetSize(560, 580)
  if DB.settings.panelX and DB.settings.panelY then
    panel:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT",
      DB.settings.panelX, DB.settings.panelY)
    CanonicalPanelSeat(panel, true)
  else
    panel:SetPoint("CENTER")
  end
  panel:SetBackdrop({
    bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background-Dark",
    edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Gold-Border",
    tile = true, tileSize = 32, edgeSize = 32,
    insets = { left = 11, right = 12, top = 12, bottom = 11 },
  })
  panel:SetMovable(true)
  panel:EnableMouse(true)
  panel:RegisterForDrag("LeftButton")
  if type(panel.SetUserPlaced) == "function" then
    panel:SetUserPlaced(false)
  end
  panel:SetScript("OnDragStart", function(self)
    if self.Raise then self:Raise() end
    self:StartMoving()
  end)
  panel:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    CanonicalPanelSeat(self, true)
  end)
  panel:SetClampedToScreen(true)
  tinsert(UISpecialFrames, "IdealMonsterObservationBankPanel")

  -- Inner sheet (SOP §2; 0.2.56, HQ checklist discrepancy — the
  -- panel went backdrop straight to watermark, with no sheet):
  -- IDLE's construction, the family's reference (SOP cites
  -- IDLE.lua:528-531): a near-black colour texture on BACKGROUND,
  -- inset 18 on all sides, sitting between the backdrop and the
  -- ghosted watermark.
  local sheet = panel:CreateTexture(nil, "BACKGROUND")
  sheet:SetPoint("TOPLEFT", 18, -18)
  sheet:SetPoint("BOTTOMRIGHT", -18, 18)
  sheet:SetColorTexture(0.04, 0.04, 0.05, 0.97)

  -- Family panel adoption (0.2.13, HQ gate item — the miss was
  -- caught live by Thaxtin on 0.2.11: the seal shipped only as the
  -- .toc icon and the panel wore nothing family): the ghosted
  -- watermark, the drawn banner plate and the Cinzel title, mirrored
  -- from IDLE's shipped panel (the family's reference implementation,
  -- as applied by IGUI 0.1.3). Watermark parameters are IDLE's exact
  -- ones. The texture is IdealMark (0.2.16, HQ's watermark
  -- carve-out): the ghost is the line-drawn MARK on every family
  -- panel — IRS and IDLE ship it that way — because the coloured
  -- seal carries an opaque crimson field and renders at ghost
  -- alpha as a faint red square, not a laurel (Thaxtin's live catch
  -- on IGOLD 0.3.8). The seal keeps its own surface: the .toc icon.
  local watermark = panel:CreateTexture(nil, "ARTWORK")
  watermark:SetSize(300, 300)
  watermark:SetPoint("CENTER", 0, -20)
  watermark:SetTexture("Interface\\AddOns\\IdealMonsterObservationBank\\IdealMark")
  watermark:SetVertexColor(1, 0.82, 0.35)
  watermark:SetAlpha(0.14)
  watermark:SetDrawLayer("ARTWORK", 7)
  panel.watermark = watermark

  -- Banner plate: IdealBanner.tga copied byte-for-byte from IDLE
  -- (royal red, gold pinstripes, diamond medallions), shown through
  -- IDLE's three texcoord slices — fixed 104px caps, stretching
  -- centre — at IDLE's exact geometry.
  local bannerPath = "Interface\\AddOns\\IdealMonsterObservationBank\\IdealBanner"
  local function BannerSlice(l, r)
    local t = panel:CreateTexture(nil, "ARTWORK")
    t:SetTexture(bannerPath)
    t:SetTexCoord(l, r, 0, 1)
    t:SetHeight(52)
    return t
  end
  local bLeft = BannerSlice(0, 0.125)
  bLeft:SetPoint("TOPLEFT", panel, "TOPLEFT", 20, -8)
  bLeft:SetWidth(104)
  local bRight = BannerSlice(0.875, 1)
  bRight:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -20, -8)
  bRight:SetWidth(104)
  local bCenter = BannerSlice(0.125, 0.875)
  bCenter:SetPoint("TOPLEFT", bLeft, "TOPRIGHT", 0, 0)
  bCenter:SetPoint("TOPRIGHT", bRight, "TOPLEFT", 0, 0)
  panel.bannerSlices = { left = bLeft, center = bCenter, right = bRight }

  local title = panel:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
  -- Cinzel title (IDLE's treatment, synced there from IRS): the font
  -- ships in the addon folder (CinzelBold.ttf, SIL Open Font License
  -- — see OFL-Cinzel.txt), copied byte-for-byte from IDLE, and
  -- applies to the TITLE ONLY. Defensive, IDLE's pattern verbatim:
  -- if the file ever fails to load, SetFont returns false and the
  -- title falls back to the stock large font instead of going blank.
  panel.titleCinzel = title:SetFont(
    "Interface\\AddOns\\IdealMonsterObservationBank\\CinzelBold.ttf", 20, "")
  if not panel.titleCinzel then
    title:SetFontObject("GameFontNormalLarge")
  end
  local titleVersion = GetVersion()
  title:SetText(titleVersion and ("Ideal Monster Observation Bank v" .. titleVersion) or "Ideal Monster Observation Bank")
  title:SetTextColor(0.83, 0.69, 0.22) -- metallic gold (IDLE/IRS)
  -- Title on IOPEN's exact construction (mirrored 0.2.26 at
  -- Thaxtin's direction, from his side-by-side screenshot):
  -- CENTRE anchor (0, -34), the fit loop shrinking the FONT
  -- only, and NO explicit box height — the string's box stays
  -- its natural line height, so the subtitle hangs tight under
  -- the title glyphs and the pair sits centred on the plate.
  -- The fit is re-run on every show, because the creation-pass
  -- measurement can read narrow and the version string changes
  -- the length. History: 0.2.13–0.2.24 paired the centre anchor
  -- with a 1.4x box height, which pushed the subtitle onto the
  -- plate's bottom pinstripe (unreadable — his catch); 0.2.25
  -- moved to the SOP TOP anchor but kept the tall box, and the
  -- block still sat lower than IOPEN's. The fault was the box
  -- height all along, not the anchor.
  title:SetPoint("CENTER", panel, "TOP", 0, -34)
  local TITLE_MAX_W = 560 - 40 - 16 -- plate span (20px margins) less a small margin (IOPEN's formula)
  local TITLE_FLOOR = 14
  local function FitTitle()
    if not title then return end
    local fontPath, fontSize, fontFlags = title:GetFont()
    local size = fontSize or 20
    while size > TITLE_FLOOR and title:GetStringWidth() > TITLE_MAX_W do
      size = size - 1
      if not (fontPath and title:SetFont(fontPath, size, fontFlags or "")) then
        break
      end
    end
    panel.titleSize = size
  end
  panel.title = title
  panel.FitTitle = FitTitle
  FitTitle()

  -- Subtitle (0.2.22, SOP §5): the slot is ALWAYS filled — one
  -- short line, no "WoW Forever" prefix (a given for anyone
  -- running it). A functional fact line since 1.0.1: the hook
  -- came off the subtitle (it lives in the description body
  -- only). GameFontNormalSmall in the label gold, under the title.
  -- The subtitle is anchored to the PANEL, not the title
  -- (0.2.27 — the third and final word on its position). Every
  -- box-derived anchor failed live: Cinzel's line height at
  -- 20pt runs ~1.7x its cap height, so the title's box carries
  -- a deep band of empty leading under the glyphs, and a
  -- subtitle hung off that box landed on the plate's bottom
  -- edge in build after build (0.2.24 centre box, 0.2.25 SOP
  -- anchor, 0.2.26 IOPEN's construction — IOPEN escapes it only
  -- because its long name fits at ~14pt, where the box is
  -- short). Pinned to the plate itself at -44, the line sits
  -- ~3px under the title capitals at the settled 20pt fit and
  -- cannot drift with the box again.
  local subtitle = panel:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  subtitle:SetPoint("TOP", panel, "TOP", 0, -44)
  subtitle:SetText("Search your bank, or choose what the mob tooltip shows.")
  subtitle:SetTextColor(1, 0.87, 0.60)
  panel.subtitle = subtitle

  local close = CreateFrame("Button", nil, panel, "BackdropTemplate")
  close:SetSize(24, 24)
  close:SetPoint("TOPRIGHT", -6, -6)
  HouseBackdrop(close, 0.23, 0.06, 0.05, HOUSE_EDGE)
  local closeFs = close:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
  closeFs:SetAllPoints(close)
  closeFs:SetText("X")
  closeFs:SetTextColor(1, 0.87, 0.60)
  close:SetFontString(closeFs)
  local closeHi = close:CreateTexture()
  closeHi:SetAllPoints(close)
  closeHi:SetColorTexture(1, 0.85, 0.4, 0.16)
  close:SetHighlightTexture(closeHi)
  local closePushed = close:CreateTexture()
  closePushed:SetAllPoints(close)
  closePushed:SetColorTexture(0, 0, 0, 0.28)
  close:SetPushedTexture(closePushed)
  close:SetScript("OnClick", function() panel:Hide() end)

  -- Views (0.2.22: content anchors below the inside tab row,
  -- SOP §8 — TOPLEFT (22, -100); the footer strip owns the
  -- bottom 40 the views already respected)
  local opts = CreateFrame("Frame", nil, panel)
  opts:SetPoint("TOPLEFT", 22, -100)
  opts:SetPoint("BOTTOMRIGHT", -22, 40)
  panel.opts = opts

  -- Category heading over the behaviour ticks (0.2.41,
  -- Thaxtin's wording, settled 2026-12-19): the bank statement
  -- card moved to the top of the Bank tab, and this separator
  -- took its place on Options. Built EXACTLY like the WHAT THE
  -- MOB TOOLTIP SHOWS separator below — rotated-square diamond
  -- TEXTURE (never the glyph, which is not in this client's
  -- fonts), caps heading in landmark gold, hairline rule
  -- running right at 0.35 alpha.
  local gsDiamond = opts:CreateTexture(nil, "ARTWORK")
  gsDiamond:SetSize(7, 7)
  gsDiamond:SetPoint("TOPLEFT", opts, "TOPLEFT", 4, -5)
  gsDiamond:SetColorTexture(HOUSE_EDGE[1], HOUSE_EDGE[2], HOUSE_EDGE[3], 1)
  gsDiamond:SetRotation(math.pi / 4)
  local gsHead = opts:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  gsHead:SetPoint("TOPLEFT", 17, 0)
  gsHead:SetText("GENERAL SETTINGS")
  gsHead:SetTextColor(1, 0.82, 0.35)
  local gsRule = opts:CreateTexture(nil, "ARTWORK")
  gsRule:SetColorTexture(HOUSE_EDGE[1], HOUSE_EDGE[2], HOUSE_EDGE[3], 0.35)
  gsRule:SetHeight(1)
  gsRule:SetPoint("LEFT", gsHead, "RIGHT", 10, 0)
  gsRule:SetPoint("RIGHT", opts, "RIGHT", -4, 0)

  local function Check(parent, x, y, label, get, set)
    local cb = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
    cb:SetSize(22, 22)
    cb:SetPoint("TOPLEFT", x, y)
    cb:SetScript("OnClick", function(self) set(self:GetChecked() and true or false) end)
    local fs = parent:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    fs:SetPoint("LEFT", cb, "RIGHT", 2, 0)
    fs:SetText(label)
    fs:SetTextColor(0.92, 0.90, 0.84)
    cb.imobGet = get
    return cb
  end
  panel.checks = {}
  local function AddCheck(x, y, label, get, set)
    local cb = Check(opts, x, y, label, get, set)
    panel.checks[#panel.checks + 1] = cb
    return cb
  end

  AddCheck(2, -24, "Share my deposits with group and guild",
    function() return DB.settings.share end,
    function(v) SetShare(v) end)
  panel.minimapCheck = AddCheck(2, -48, "Show the minimap button",
    function() return DB.settings.showMinimap end,
    function(v)
      DB.settings.showMinimap = v
      ApplyMinimapVisibility()
    end)
  -- Seed database tick (1.1.0): live both ways — switching on
  -- wakes the IMOBDB module, switching off stops seed reads at
  -- once; no reload either way. Bank list and statement follow.
  panel.databaseCheck = AddCheck(2, -72, "Use the mob database",
    function() return DB.settings.useDatabase end,
    function(v) SetDatabase(v) end)
  -- Bar ticks (1.1.7, SOP section 28): Show bar and
  -- Snap to other Ideal bars, same write path as every
  -- right-click menu; Bar scale sizes the whole strip
  -- when snapped, this bar alone when loose (IDATA
  -- Panel.lua slider shape).
  panel.barCheck = AddCheck(2, -96, "Show bar",
    function() return DB.settings.showBar ~= false end,
    function(v) SetShowBar(v) end)
  panel.snapCheck = AddCheck(2, -120,
    "Snap to other Ideal bars",
    function() return DB.settings.barSnap ~= false end,
    function(v) SetBarSnap(v) end)
  local scaleLabel = opts:CreateFontString(nil,
    "OVERLAY", "GameFontNormal")
  scaleLabel:SetPoint("TOPLEFT", 300, -100)
  scaleLabel:SetText("Bar scale")
  scaleLabel:SetTextColor(0.92, 0.90, 0.84)
  local scaleValue = opts:CreateFontString(nil,
    "OVERLAY", "GameFontNormal")
  scaleValue:SetPoint("TOPLEFT", 300, -122)
  scaleValue:SetTextColor(1, 0.87, 0.60)
  panel.barScaleValue = scaleValue
  local scaleSlider = CreateFrame("Slider", nil, opts,
    "BackdropTemplate")
  scaleSlider:SetOrientation("HORIZONTAL")
  scaleSlider:SetSize(110, 16)
  scaleSlider:SetPoint("TOPLEFT", 360, -100)
  HouseBackdrop(scaleSlider, 0.10, 0.08, 0.06, HOUSE_EDGE)
  scaleSlider:SetMinMaxValues(60, 160)
  scaleSlider:SetValueStep(5)
  scaleSlider:SetObeyStepOnDrag(true)
  local scaleThumb = scaleSlider:CreateTexture(nil,
    "OVERLAY")
  scaleThumb:SetSize(10, 16)
  scaleThumb:SetColorTexture(0.85, 0.65, 0.25, 1)
  scaleSlider:SetThumbTexture(scaleThumb)
  scaleSlider:SetScript("OnValueChanged",
    function(self, value)
      if self._syncing then return end
      if NS.SetBarScale then NS.SetBarScale(value / 100) end
      SyncPanelChecks()
    end)
  panel.barScaleSlider = scaleSlider
  SyncPanelChecks()
  -- Section heading on the IRS separator pattern (0.2.25,
  -- Thaxtin's direction from his IRS screenshot): rotated-square
  -- diamond texture, caps title in landmark gold, hairline rule
  -- running right at 0.35 alpha.
  local ttDiamond = opts:CreateTexture(nil, "ARTWORK")
  ttDiamond:SetSize(7, 7)
  ttDiamond:SetPoint("TOPLEFT", opts, "TOPLEFT", 4, -161)
  ttDiamond:SetColorTexture(HOUSE_EDGE[1], HOUSE_EDGE[2], HOUSE_EDGE[3], 1)
  ttDiamond:SetRotation(math.pi / 4)
  local ttHead = opts:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  ttHead:SetPoint("TOPLEFT", 17, -156)
  ttHead:SetText("WHAT THE MOB TOOLTIP SHOWS")
  ttHead:SetTextColor(1, 0.82, 0.35)
  local ttRule = opts:CreateTexture(nil, "ARTWORK")
  ttRule:SetColorTexture(HOUSE_EDGE[1], HOUSE_EDGE[2], HOUSE_EDGE[3], 0.35)
  ttRule:SetHeight(1)
  ttRule:SetPoint("LEFT", ttHead, "RIGHT", 10, 0)
  ttRule:SetPoint("RIGHT", opts, "RIGHT", -4, 0)
  local half = math.ceil(#TT_BOXES / 2)
  for i, item in ipairs(TT_BOXES) do
    local key = item[1]
    local col = (i <= half) and 2 or 268
    local row = (i <= half) and (i - 1) or (i - half - 1)
    AddCheck(col, -180 - row * 24, item[2],
      function() return DB.settings.tt[key] end,
      function(v) DB.settings.tt[key] = v end)
  end

  -- What's New view (house rule 17). From 0.2.22 the page rides
  -- a scroll frame on the About's shape (SOP §11: the page
  -- scrolls, §8's visible-scrollbar rule, §9's open-at-top reset)
  -- — thirteen entries never fit the view whole, and the old
  -- fixed text simply ran past its bottom edge.
  local news = CreateFrame("Frame", nil, panel)
  news:SetPoint("TOPLEFT", 22, -100)
  news:SetPoint("BOTTOMRIGHT", -22, 40)
  local newsScroll = CreateFrame("ScrollFrame", nil, news, "UIPanelScrollFrameTemplate")
  newsScroll:SetPoint("TOPLEFT", news, "TOPLEFT", 4, -4)
  newsScroll:SetPoint("BOTTOMRIGHT", news, "BOTTOMRIGHT", -28, 4)
  PlainScrollBar(newsScroll)
  local newsChild = CreateFrame("Frame", nil, newsScroll)
  newsChild:SetSize(480, 1)
  newsScroll:SetScrollChild(newsChild)
  local newsText = newsChild:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  newsText:SetPoint("TOPLEFT", newsChild, "TOPLEFT", 4, 0)
  newsText:SetWidth(472)
  newsText:SetJustifyH("LEFT")
  newsText:SetTextColor(0.92, 0.90, 0.84)
  do
    local parts = {}
    for _, e in ipairs(WHATS_NEW) do
      parts[#parts + 1] = "|cffffd200" .. e[1] .. "|r  " .. e[2]
    end
    newsText:SetText(table.concat(parts, "\n\n"))
  end
  newsScroll:EnableMouseWheel(true)
  newsScroll:SetScript("OnMouseWheel", function(self, delta)
    local range = self:GetVerticalScrollRange() or 0
    local new = (self:GetVerticalScroll() or 0) - (delta or 0) * 24
    if new < 0 then new = 0 end
    if new > range then new = range end
    self:SetVerticalScroll(new)
  end)
  local function SizeNews()
    local h = newsText:GetStringHeight() or 0
    if h > 0 then newsChild:SetHeight(h + 4) end
    local bar = newsScroll.ScrollBar
    if bar then
      if (h + 4) <= newsScroll:GetHeight() then bar:Hide() else bar:Show() end
    end
    PlainScrollBar(newsScroll) -- 0.2.44: reassert the plain bar on refresh
    newsScroll:SetVerticalScroll(0)
  end
  news:SetScript("OnShow", SizeNews)
  news:Hide()
  panel.news = news

  -- About view: the family page in the settled shape (SOP §9,
  -- Jason 2026-12-21) — nothing on it describes the addon itself:
  -- heading, author line, open line, the merged CurseForge
  -- pointer with its copyable address, licence, the family list
  -- (canonical SOP §9 lines, published only, never itself) under
  -- the copyable author-page address, and the What's New pointer
  -- at the foot. The own-paragraph, the help line and the notes
  -- block came off in 1.0.1. The page SCROLLS (0.2.18; Jason's
  -- fit ruling, 2026-12-19): the blocks stack inside a scroll
  -- child — the panel keeps its size, the content stays whole,
  -- and the text flows.
  local about = CreateFrame("Frame", nil, panel)
  about:SetPoint("TOPLEFT", 22, -100)
  about:SetPoint("BOTTOMRIGHT", -22, 40)
  local abScroll = CreateFrame("ScrollFrame", nil, about, "UIPanelScrollFrameTemplate")
  abScroll:SetPoint("TOPLEFT", about, "TOPLEFT", 4, -4)
  abScroll:SetPoint("BOTTOMRIGHT", about, "BOTTOMRIGHT", -28, 4)
  PlainScrollBar(abScroll)
  local abChild = CreateFrame("Frame", nil, abScroll)
  abChild:SetSize(480, 1)
  abScroll:SetScrollChild(abChild)
  -- Separate wrapped blocks with real gaps (SOP §9 layout),
  -- stacked top to bottom; each block anchors under the one
  -- before it, so the family section flows and pushes the foot
  -- pointer down. Copyable addresses are plain EditBoxes in the
  -- pale-gold fact-line colour: click highlights the whole
  -- address for copy (the client cannot open browser links),
  -- and the text resets itself if a keystroke lands in it.
  local abBlocks = {}
  local abPrev = nil
  local function AboutBlock(text, gap, font)
    local fs = abChild:CreateFontString(nil, "OVERLAY", font or "GameFontNormal")
    fs:SetWidth(472)
    fs:SetJustifyH("LEFT")
    fs:SetTextColor(0.92, 0.90, 0.84)
    fs:SetText(text)
    if abPrev then
      fs:SetPoint("TOPLEFT", abPrev, "BOTTOMLEFT", 0, -gap)
    else
      fs:SetPoint("TOPLEFT", abChild, "TOPLEFT", 4, 0)
    end
    abBlocks[#abBlocks + 1] = { frame = fs, gap = gap, fixed = nil }
    abPrev = fs
    return fs
  end
  local function AboutCopyBox(url, gap)
    local box = CreateFrame("EditBox", nil, abChild, "BackdropTemplate")
    box:SetSize(472, 18)
    box:SetFontObject("GameFontNormal")
    box:SetTextColor(1, 0.87, 0.60)
    box:SetJustifyH("LEFT")
    box:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8",
      edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
    box:SetBackdropColor(0.05, 0.04, 0.03, 1)
    box:SetBackdropBorderColor(0.85, 0.65, 0.25, 1)
    box:SetTextInsets(4, 4, 0, 0)
    box:SetAutoFocus(false)
    box:SetText(url)
    box:SetCursorPosition(0)
    box:SetScript("OnEditFocusGained", function(self) self:HighlightText() end)
    box:SetScript("OnMouseUp", function(self) self:HighlightText() end)
    box:SetScript("OnEditFocusLost", function(self) self:HighlightText(0, 0) end)
    box:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    box:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    box:SetScript("OnTextChanged", function(self)
      if self:GetText() ~= url then
        self:SetText(url)
        self:HighlightText()
      end
    end)
    if abPrev then
      box:SetPoint("TOPLEFT", abPrev, "BOTTOMLEFT", 0, -gap)
    else
      box:SetPoint("TOPLEFT", abChild, "TOPLEFT", 4, 0)
    end
    abBlocks[#abBlocks + 1] = { frame = box, gap = gap, fixed = 18 }
    abPrev = box
    return box
  end
  AboutBlock("|cffffd200Ideal Monster Observation Bank " .. (GetVersion() or "") .. "|r", 0, "GameFontNormalLarge")
  AboutBlock("We snitch on mobs so you don't have to.", 4)
  AboutBlock("Thaxtin, author of the Ideal addons", 6)
  AboutBlock("Open with /imob, the minimap spyglass button, or the Titan Panel readout.", 12)
  AboutBlock("For full instructions, questions, or to report a problem, see this addon's page on CurseForge:", 12)
  AboutCopyBox("https://www.curseforge.com/wow/addons/ideal-monster-observation-bank", 4)
  AboutBlock("MIT License — Copyright (c) 2026 Thaxtin", 12)
  AboutBlock("|cffffd200Other Ideal addons:|r", 12)
  AboutCopyBox("https://www.curseforge.com/members/IdealThaxtin", 4)
  AboutBlock("|cffffd200Ideal Reminder System (IRS)|r — Buff, weapon-enchant and item reminders for WoW Forever. Auto class presets, party Soulstone tracking, and click-to-add custom reminders — no IDs to type.", 8)
  AboutBlock("|cffffd200Ideal Dungeon Level Explorer (IDLE)|r — dungeon timing at a glance: the level you can pick up ALL of a dungeon's quests, and the level you can realistically complete them all. Opens from its minimap button (the Dungeon Finder eye).", 6)
  AboutBlock("|cffffd200Ideal Talent Comparison Helper (ITCH)|r — Shows you, in plain English, exactly what a talent or Legacy build does — every effect, with real numbers — and compares two builds side by side so you can see what you would gain and what you would lose.", 6)
  AboutBlock("|cffffd200Ideal Gold Overview, Live Display (IGOLD)|r — Goblin-grade accounting. Today's net, yesterday, this week and this month, every character's balance and the all-characters total.", 6)
  AboutBlock("|cffffd200Ideal One-Click Purveyor, Evaluator & Net (IOPEN)|r — Shows whether the profession items in your bags are worth more disenchanted or sold — labelled prices on every bag tooltip, and one click to process them.", 6)
  AboutBlock("|cffffd200Ideal Detailed Analysis & Threat Analyzer (IDATA)|r — Damage, threat and loot-roll meters, with threat on every nameplate.", 6)
  AboutBlock("|cffffd200Ideal Echoed Chat History, On Return (IECHO)|r — Restores your chat history in the chat window after a reload or relog — in colour, with a gold divider marking where restored lines end and live chat begins.", 6)
  AboutBlock("What changed in each build: see the What's New tab.", 12)
  abScroll:EnableMouseWheel(true)
  abScroll:SetScript("OnMouseWheel", function(self, delta)
    local range = self:GetVerticalScrollRange() or 0
    local new = (self:GetVerticalScroll() or 0) - (delta or 0) * 24
    if new < 0 then new = 0 end
    if new > range then new = range end
    self:SetVerticalScroll(new)
  end)
  local function SizeAbout()
    -- The stacked blocks' summed height: wrapped string heights
    -- plus the gaps they were anchored with (the copy boxes are
    -- fixed-height). Measured, never a fixed page height.
    local h = 0
    for _, b in ipairs(abBlocks) do
      h = h + b.gap + (b.fixed or b.frame:GetStringHeight() or 0)
    end
    if h > 0 then abChild:SetHeight(h + 4) end
    -- SOP §8: the scrollbar hides when the content fits whole.
    local bar = abScroll.ScrollBar
    if bar then
      if (h + 4) <= abScroll:GetHeight() then bar:Hide() else bar:Show() end
    end
    PlainScrollBar(abScroll) -- 0.2.44: reassert the plain bar on refresh
    -- SOP §9: the page opens at its own top — the first thing a
    -- player sees is the addon's own name, never the family list
    -- partway down (Thaxtin's live catch on 0.2.19).
    abScroll:SetVerticalScroll(0)
  end
  about:SetScript("OnShow", SizeAbout)
  about:Hide()
  panel.about = about

  -- Bank view (0.2.39, HQ-cleared brief): a read-only window on
  -- the bank itself — the statement card at the top (moved here
  -- in 0.2.41), then a search box, a scrolling list of banked
  -- names, and a fact pane under it. The pane renders through
  -- BuildBankLines, the SAME builder the GameTooltip path
  -- consumes (brief condition 3: one source for the facts), so
  -- the pane can never drift from the tooltip. READ-ONLY by
  -- design: no edit or delete control exists anywhere on this
  -- tab — a hand-edited bank stops being true data. Search
  -- text and the selected mob are session-only locals below;
  -- nothing on this tab is written to SavedVariables.
  local bank = CreateFrame("Frame", nil, panel)
  bank:SetPoint("TOPLEFT", 22, -100)
  bank:SetPoint("BOTTOMRIGHT", -22, 40)

  -- Bank statement header (settled; presentation reframed
  -- 0.2.23, Thaxtin's pick from the mock shown him 2026-12-19):
  -- a FRAMED CARD — deep crimson face, the house gold hairline
  -- edge, an IRS-style diamond heading in landmark-gold caps
  -- with its rule, and the figures right-aligned in gold like a
  -- real bank statement. The crimson that used to colour the
  -- title now carries the card's face; the heading wears gold.
  -- 0.2.41: the card moved from the Options header to the top
  -- of THIS tab (Thaxtin's direction, HQ-cleared) — the
  -- statement heads the bank it describes, and the search box,
  -- the name list and the fact pane sit under it, their frames
  -- shortened by the card's height. The card's construction,
  -- colours, rows and figures source are unchanged.
  local stmtCard = CreateFrame("Frame", nil, bank, "BackdropTemplate")
  stmtCard:SetPoint("TOPLEFT", 2, 0)
  stmtCard:SetSize(512, 121)
  HouseBackdrop(stmtCard, 0.26, 0.05, 0.04, HOUSE_EDGE)
  -- The diamond is a TEXTURE — a square rotated 45°, IRS's
  -- MakeSectionHeader construction read at source. The diamond
  -- GLYPH is NOT in this client's fonts: 0.2.23 shipped it as a
  -- fontstring and Thaxtin's live screenshot showed the missing-
  -- glyph square (his catch, 2026-12-19). Never a glyph again.
  local stmtDiamond = stmtCard:CreateTexture(nil, "ARTWORK")
  stmtDiamond:SetSize(7, 7)
  stmtDiamond:SetPoint("TOPLEFT", stmtCard, "TOPLEFT", 12, -13)
  stmtDiamond:SetColorTexture(HOUSE_EDGE[1], HOUSE_EDGE[2], HOUSE_EDGE[3], 1)
  stmtDiamond:SetRotation(math.pi / 4)
  local stmtTitle = stmtCard:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  stmtTitle:SetPoint("TOPLEFT", stmtCard, "TOPLEFT", 25, -10)
  stmtTitle:SetText("YOUR IMOB BANK STATEMENT")
  stmtTitle:SetTextColor(1, 0.82, 0.35)
  local stmtRule = stmtCard:CreateTexture(nil, "ARTWORK")
  stmtRule:SetColorTexture(HOUSE_EDGE[1], HOUSE_EDGE[2], HOUSE_EDGE[3], 0.35)
  stmtRule:SetHeight(1)
  stmtRule:SetPoint("LEFT", stmtTitle, "RIGHT", 10, 0)
  stmtRule:SetPoint("RIGHT", stmtCard, "RIGHT", -12, 0)
  local function StmtRow(y, label)
    local lab = stmtCard:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    lab:SetPoint("TOPLEFT", 12, y)
    lab:SetText(label)
    lab:SetTextColor(0.92, 0.90, 0.84)
    local val = stmtCard:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    val:SetPoint("TOPRIGHT", -12, y)
    val:SetJustifyH("RIGHT")
    val:SetTextColor(1, 0.82, 0.35)
    return val
  end
  local stmtMobs = StmtRow(-36, "Mobs banked")
  local stmtZones = StmtRow(-53, "Zones covered")
  local stmtSession = StmtRow(-70, "This session")
  local stmtAllTime = StmtRow(-87, "All time")
  local stmtDatabase = StmtRow(-104, "Database additions")
  panel.stmt = { stmtMobs, stmtZones, stmtSession, stmtAllTime, stmtDatabase }
  RefreshStatement = function()
    if not panel or not panel.stmt then return end
    local mobs, zones = BankTotals()
    panel.stmt[1]:SetText(tostring(mobs))
    panel.stmt[2]:SetText(tostring(zones))
    panel.stmt[3]:SetText(string.format("banked %d · received %d", sessionBanked, sessionReceived))
    panel.stmt[4]:SetText(string.format("%d deposited · %d received", DB.stats.deposited, DB.stats.received))
    panel.stmt[5]:SetText(tostring(DatabaseAdditions()))
  end

  local bankSearch = ""
  local bankSelected = nil
  local RefreshBankList = function() end
  local RefreshBankFacts = function() end

  local bankSearchBox = CreateFrame("EditBox", nil, bank, "BackdropTemplate")
  bankSearchBox:SetSize(196, 24)
  bankSearchBox:SetPoint("TOPLEFT", bank, "TOPLEFT", 4, -129)
  HouseBackdrop(bankSearchBox, 0.10, 0.03, 0.03, HOUSE_EDGE)
  bankSearchBox:SetFontObject("GameFontNormal")
  bankSearchBox:SetTextColor(0.92, 0.90, 0.84)
  bankSearchBox:SetTextInsets(8, 8, 0, 0)
  bankSearchBox:SetAutoFocus(false)
  local bankSearchHint = bank:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  bankSearchHint:SetPoint("LEFT", bankSearchBox, "RIGHT", 8, 0)
  bankSearchHint:SetText("Search the bank")
  bankSearchHint:SetTextColor(0.70, 0.64, 0.55)
  bankSearchBox:SetScript("OnTextChanged", function(self)
    bankSearch = self:GetText() or ""
    RefreshBankList()
  end)
  bankSearchBox:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
  bankSearchBox:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)

  -- Name list: pooled rows over a scroll child, on the About /
  -- What's New scroll shape — the scrollbar shows whenever the
  -- list scrolls and hides only when the whole bank fits.
  local bankList = CreateFrame("ScrollFrame", nil, bank, "UIPanelScrollFrameTemplate")
  bankList:SetPoint("TOPLEFT", bank, "TOPLEFT", 4, -161)
  bankList:SetPoint("BOTTOMLEFT", bank, "BOTTOMLEFT", 4, 4)
  bankList:SetWidth(196)
  PlainScrollBar(bankList)
  local bankListChild = CreateFrame("Frame", nil, bankList)
  bankListChild:SetSize(172, 1)
  bankList:SetScrollChild(bankListChild)
  bankList:EnableMouseWheel(true)
  bankList:SetScript("OnMouseWheel", function(self, delta)
    local range = self:GetVerticalScrollRange() or 0
    local new = (self:GetVerticalScroll() or 0) - (delta or 0) * 24
    if new < 0 then new = 0 end
    if new > range then new = range end
    self:SetVerticalScroll(new)
  end)
  local bankEmpty = bankListChild:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  bankEmpty:SetPoint("TOPLEFT", bankListChild, "TOPLEFT", 4, 0)
  bankEmpty:SetTextColor(0.70, 0.64, 0.55)
  bankEmpty:SetText("Nothing banked matches.")
  bankEmpty:Hide()
  local bankRows = {}
  local function BankRow(i)
    local row = bankRows[i]
    if row then return row end
    row = CreateFrame("Button", nil, bankListChild)
    row:SetSize(172, 18)
    row:SetPoint("TOPLEFT", bankListChild, "TOPLEFT", 0, -((i - 1) * 18))
    local fs = row:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    fs:SetPoint("LEFT", row, "LEFT", 4, 0)
    fs:SetJustifyH("LEFT")
    fs:SetTextColor(0.92, 0.90, 0.84)
    row.label = fs
    local hi = row:CreateTexture()
    hi:SetAllPoints(row)
    hi:SetColorTexture(1, 0.85, 0.4, 0.16)
    row:SetHighlightTexture(hi)
    -- Selection wears the tab pair (SOP §8): the gold
    -- underline, (tabW-4)x2 at BOTTOM (0,2), and the active
    -- label shade.
    local underline = row:CreateTexture(nil, "OVERLAY")
    underline:SetSize(168, 2)
    underline:SetPoint("BOTTOM", row, "BOTTOM", 0, 2)
    underline:SetColorTexture(1, 0.82, 0.35, 1)
    underline:Hide()
    row.underline = underline
    row:SetScript("OnClick", function(self)
      bankSelected = self.mobName
      RefreshBankList()
      RefreshBankFacts()
    end)
    bankRows[i] = row
    return row
  end

  -- Fact pane: pooled descriptor rows over a scroll child,
  -- same scroll shape as the list. Gutter (0.2.40, Thaxtin's
  -- live catch on 0.2.39): the pane's frame starts at x=228 —
  -- the name list's frame ends at x=200 (its left 4 + width
  -- 196, scrollbar inside that edge), so the frames sit 28
  -- apart and the pane's text column (frame left + the rows'
  -- 4 offset = 232) clears the list frame's right edge by 32.
  -- The 12 the pane gained came out of the pane's own width:
  -- its frame is 260 wide now (228 to the -28 right anchor),
  -- the list keeps its full 196.
  local bankFacts = CreateFrame("ScrollFrame", nil, bank, "UIPanelScrollFrameTemplate")
  bankFacts:SetPoint("TOPLEFT", bank, "TOPLEFT", 228, -161)
  bankFacts:SetPoint("BOTTOMRIGHT", bank, "BOTTOMRIGHT", -28, 4)
  PlainScrollBar(bankFacts)
  local bankFactsChild = CreateFrame("Frame", nil, bankFacts)
  bankFactsChild:SetSize(256, 1)
  bankFacts:SetScrollChild(bankFactsChild)
  bankFacts:EnableMouseWheel(true)
  bankFacts:SetScript("OnMouseWheel", function(self, delta)
    local range = self:GetVerticalScrollRange() or 0
    local new = (self:GetVerticalScroll() or 0) - (delta or 0) * 24
    if new < 0 then new = 0 end
    if new > range then new = range end
    self:SetVerticalScroll(new)
  end)
  local bankFactHint = bankFactsChild:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  bankFactHint:SetPoint("TOPLEFT", bankFactsChild, "TOPLEFT", 4, 0)
  bankFactHint:SetWidth(248)
  bankFactHint:SetJustifyH("LEFT")
  bankFactHint:SetTextColor(0.70, 0.64, 0.55)
  bankFactHint:SetText("Pick a mob on the left to see what the bank knows about it.")
  local bankFactRows = {}
  local function BankFactRow(i)
    local row = bankFactRows[i]
    if row then return row end
    row = CreateFrame("Frame", nil, bankFactsChild)
    row:SetSize(256, 14)
    local left = row:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    left:SetPoint("TOPLEFT", row, "TOPLEFT", 0, 0)
    left:SetJustifyH("LEFT")
    row.left = left
    local right = row:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    right:SetPoint("TOPRIGHT", row, "TOPRIGHT", 0, 0)
    right:SetJustifyH("RIGHT")
    row.right = right
    bankFactRows[i] = row
    return row
  end

  RefreshBankFacts = function()
    local rec = bankSelected and DisplayRecord(bankSelected) or nil
    for _, row in ipairs(bankFactRows) do row:Hide() end
    if not rec then
      bankFactHint:Show()
      bankFactsChild:SetHeight((bankFactHint:GetStringHeight() or 0) + 4)
      local bar = bankFacts.ScrollBar
      if bar then bar:Hide() end
      PlainScrollBar(bankFacts) -- 0.2.44: reassert the plain bar on refresh
      bankFacts:SetVerticalScroll(0)
      return
    end
    bankFactHint:Hide()
    local y = 0
    for i, line in ipairs(BuildBankLines(rec, nil, nil, true)) do
      local row = BankFactRow(i)
      row:ClearAllPoints()
      row:SetPoint("TOPLEFT", bankFactsChild, "TOPLEFT", 4, -y)
      row.left:SetText(line.left)
      row.left:SetTextColor(line.r or 1, line.g or 1, line.b or 1)
      local h
      if line.right ~= nil then
        row.left:SetWidth(160)
        row.right:Show()
        row.right:SetWidth(92)
        row.right:SetText(line.right)
        row.right:SetTextColor(line.rr or 1, line.gg or 1, line.bb or 1)
        h = math.max(row.left:GetStringHeight() or 0, row.right:GetStringHeight() or 0)
      else
        row.right:Hide()
        row.left:SetWidth(248)
        h = row.left:GetStringHeight() or 0
      end
      if h < 12 then h = 12 end
      row:SetHeight(h)
      row:Show()
      y = y + h + 2
    end
    bankFactsChild:SetHeight(y + 4)
    local bar = bankFacts.ScrollBar
    if bar then
      if (y + 4) <= bankFacts:GetHeight() then bar:Hide() else bar:Show() end
    end
    PlainScrollBar(bankFacts) -- 0.2.44: reassert the plain bar on refresh
    bankFacts:SetVerticalScroll(0)
  end

  RefreshBankList = function()
    local names = {}
    for name in pairs(DB.mobs) do names[#names + 1] = name end
    -- Seed-only mobs list and search alongside the player's own
    -- while the database is on (1.1.0); off, the list is the
    -- player's bank alone.
    local seed = SeedMobs()
    if seed then
      for name in pairs(seed) do
        if not DB.mobs[name] then names[#names + 1] = name end
      end
    end
    table.sort(names)
    -- The filtered list, in display order.
    local filtered = {}
    for _, name in ipairs(names) do
      local match = true
      if bankSearch ~= "" then
        -- Plain substring, case-insensitive; the compare runs
        -- protected — banked names are game strings, and a
        -- string that passes issecretvalue can still throw on
        -- comparison on this client (0.2.14's lesson).
        local ok, found = pcall(function()
          return string.find(string.lower(name), string.lower(bankSearch), 1, true) ~= nil
        end)
        match = ok and found or false
      end
      if match then filtered[#filtered + 1] = name end
    end
    -- Selection follows the filter (0.2.40, desk catch on
    -- Thaxtin's 0.2.39 screenshots: with "gelkis" in the search
    -- the pane kept showing Admiral Lamora, who was not in the
    -- list at all). If the selected mob is not in the filtered
    -- list, the selection falls to the first filtered row; an
    -- empty list clears it, so the pane shows its hint and
    -- never stale facts. A selection that IS in the list does
    -- not move.
    local selectedIn = false
    for _, name in ipairs(filtered) do
      if name == bankSelected then selectedIn = true break end
    end
    if not selectedIn then bankSelected = filtered[1] end
    local shown = 0
    for _, name in ipairs(filtered) do
      shown = shown + 1
      local row = BankRow(shown)
      row.mobName = name
      row.label:SetText(name)
      if name == bankSelected then
        row.label:SetTextColor(1, 0.87, 0.60)
        row.underline:Show()
      else
        row.label:SetTextColor(0.92, 0.90, 0.84)
        row.underline:Hide()
      end
      row:Show()
    end
    for i = shown + 1, #bankRows do bankRows[i]:Hide() end
    if shown == 0 then bankEmpty:Show() else bankEmpty:Hide() end
    bankListChild:SetHeight(math.max(shown * 18, 20) + 4)
    local bar = bankList.ScrollBar
    if bar then
      if (shown * 18 + 4) <= bankList:GetHeight() then bar:Hide() else bar:Show() end
    end
    PlainScrollBar(bankList) -- 0.2.44: reassert the plain bar on refresh
    -- The pane renders whatever the selection now is, so a
    -- filter change can never leave yesterday's mob on show.
    RefreshBankFacts()
  end

  bank:SetScript("OnShow", function()
    -- Opening the tab lands the list at its top; a selection
    -- that has left the bank (or none yet) falls to the first
    -- banked name, so the pane opens on real facts. (From
    -- 0.2.40 RefreshBankList applies the same rule against the
    -- FILTERED list on every refresh, this one included.)
    if not bankSelected or not DisplayRecord(bankSelected) then
      local first = nil
      for name in pairs(DB.mobs) do
        if not first or name < first then first = name end
      end
      local seed = SeedMobs()
      if seed then
        for name in pairs(seed) do
          if not first or name < first then first = name end
        end
      end
      bankSelected = first
    end
    RefreshBankList()
    RefreshBankFacts()
    bankList:SetVerticalScroll(0)
  end)
  bank:Hide()
  panel.bank = bank
  panel.RefreshBankList = RefreshBankList
  panel.RefreshBankFacts = RefreshBankFacts

  -- Footer (0.2.22, SOP §12; FINAL FORM 0.2.24, Thaxtin's ruling
  -- 2026-12-19 ~12:23): the credit plus the addon's own name and
  -- slash — nothing else. The other addons live on the About
  -- page, period; both of the day's earlier Also-forms are
  -- superseded. GameFontNormalSmall, signature dim gold,
  -- bottom centre, and it fits the panel on one line.
  local footer = panel:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  footer:SetPoint("BOTTOM", panel, "BOTTOM", 0, 14)
  footer:SetText("An Ideal addon by Thaxtin — Ideal Monster Observation Bank (/imob)")
  footer:SetTextColor(0.62, 0.53, 0.36)
  panel.footer = footer

  -- Tabs (0.2.22, SOP §8): INSIDE the panel on the standard row —
  -- the below-the-panel row is retired (Thaxtin's ruling: IMOB
  -- copied IDLE's placement but IMOB's panel has the room). House
  -- kit at kit face, 104 wide on a 110 pitch from TOPLEFT
  -- (16, -68); selection is marked by the PAIR — the gold
  -- underline and the label shades, active (1, 0.87, 0.60),
  -- inactive (0.70, 0.64, 0.55).
  local function TabButton(text, x)
    local b = CreateFrame("Button", nil, panel, "BackdropTemplate")
    b:SetSize(104, 24)
    b:SetPoint("TOPLEFT", panel, "TOPLEFT", x, -68)
    HouseBackdrop(b, 0.23, 0.06, 0.05, HOUSE_EDGE)
    local fs = b:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    fs:SetAllPoints(b)
    fs:SetText(text)
    fs:SetTextColor(0.70, 0.64, 0.55)
    b:SetFontString(fs)
    local hi = b:CreateTexture()
    hi:SetAllPoints(b)
    hi:SetColorTexture(1, 0.85, 0.4, 0.16)
    b:SetHighlightTexture(hi)
    local pushed = b:CreateTexture()
    pushed:SetAllPoints(b)
    pushed:SetColorTexture(0, 0, 0, 0.28)
    b:SetPushedTexture(pushed)
    local underline = b:CreateTexture(nil, "OVERLAY")
    underline:SetSize(100, 2)
    underline:SetPoint("BOTTOM", b, "BOTTOM", 0, 2)
    underline:SetColorTexture(1, 0.82, 0.35, 1)
    underline:Hide()
    b.label = fs
    b.underline = underline
    return b
  end
  -- Tab order (0.2.42, Thaxtin's direction during his live
  -- step-through): Bank first to the left — the bank is the
  -- addon's front door now — then Options, What's New, About.
  local bankTab = TabButton("Bank", 16)
  local optsTab = TabButton("Options", 126)
  local newsTab = TabButton("What's New", 236)
  local aboutTab = TabButton("About", 346)

  local function ShowView(which)
    opts:Hide() news:Hide() about:Hide() bank:Hide()
    for _, t in ipairs({ optsTab, newsTab, aboutTab, bankTab }) do
      t.label:SetTextColor(0.70, 0.64, 0.55)
      t.underline:Hide()
    end
    if which == "news" then
      news:Show() newsTab.label:SetTextColor(1, 0.87, 0.60) newsTab.underline:Show()
    elseif which == "about" then
      about:Show() aboutTab.label:SetTextColor(1, 0.87, 0.60) aboutTab.underline:Show()
    elseif which == "bank" then
      bank:Show() bankTab.label:SetTextColor(1, 0.87, 0.60) bankTab.underline:Show()
      RefreshStatement()
    else
      opts:Show() optsTab.label:SetTextColor(1, 0.87, 0.60) optsTab.underline:Show()
      RefreshStatement()
    end
    panel.view = which
  end
  panel.ShowView = ShowView
  optsTab:SetScript("OnClick", function() ShowView("options") end)
  newsTab:SetScript("OnClick", function() ShowView("news") end)
  aboutTab:SetScript("OnClick", function() ShowView("about") end)
  bankTab:SetScript("OnClick", function() ShowView("bank") end)
  -- The panel opens on the Bank view (0.2.42): Bank is the
  -- first tab and the default view; ShowView's bank branch
  -- refreshes the statement figures, so the card reads fresh
  -- on open.
  ShowView("bank")

  panel:SetScript("OnShow", function()
    for _, cb in ipairs(panel.checks) do
      if cb.imobGet then cb:SetChecked(cb.imobGet()) end
    end
    if panel.FitTitle then panel.FitTitle() end
    RefreshStatement()
    if PlaySound then pcall(PlaySound, 856) end
  end)
  panel:Hide()
  return panel
end

local function TogglePanel(view)
  local p = CreatePanel()
  if view then p.ShowView(view) end
  if p:IsShown() and not view then p:Hide() else p:Show() end
end

-- ------------------------------------------------------------------
-- Minimap button (hand-rolled, IDLE/IRS pattern; created at
-- PLAYER_LOGIN, never at file scope). Spyglass icon — the settled
-- glyph: the button speaks for what the addon does while you play
-- (observing). Draggable with remembered angle; hover shows the
-- IMOB bank stats including the session lines; click opens the
-- options. Hideable from the options tick box (family standard);
-- /imob is the way back in.
-- ------------------------------------------------------------------
local minimapBtn = nil
local SPYGLASS = "Interface\\Icons\\INV_Misc_Spyglass_02"

local function StatsLines()
  local mobs, zones = BankTotals()
  return mobs, zones
end

-- Readout (shared, 1.1.7): ONE builder for the Titan
-- button and the standalone bar — mirror surfaces, same
-- words from the same source, never a separate bar
-- invention. Number only (Thaxtin, 2026-12-30): smaller
-- footprint in the strip, and the shared tooltip already
-- states what the number counts. Returns Titan's pair
-- (label, value); the bar concatenates them.
local function ReadoutText()
  local mobs = StatsLines()
  return "IMOB: ", string.format("%d", mobs)
end

-- Button tooltip colours ride inside the shared lines (rule
-- 2026-12-24: identical on minimap and Titan; Titan renders plain
-- text in its own gold, so per-surface AddLine colours could never
-- match). Cream information, grey click lines, gold header.
local TIP_INFO = "|cffebe6d6"
local TIP_CLICK = "|cffb3b3b3"
local function TooltipInfoLines()
  local mobs, zones = StatsLines()
  return {
    TIP_INFO .. string.format("IMOB bank: %d mobs banked · %d zones covered", mobs, zones) .. "|r",
    TIP_INFO .. string.format("This session: you banked %d · received %d from sharing", sessionBanked, sessionReceived) .. "|r",
  }
end

-- Stay-hover tooltips (Thaxtin, 2026-12-30; SOP section
-- 29): a tooltip stays up while the mouse hovers its
-- surface -- no timeout, no fade -- and leaves with the
-- mouse. ClearLines first on every build. A throttled
-- watcher re-asserts it while the hover lasts, never
-- steals GameTooltip from another owner, and never
-- resurrects it after a right-click menu suppressed it
-- (HideHoverTooltips sets the flag; next OnEnter clears
-- it). Copied: IDATA Core.lua HoverTooltip + Broker.lua
-- HideHoverTooltips verbatim in mechanism (ClearLines
-- first as ITIME Surfaces.lua), adapted only namespace.
local tooltipSuppressed = false
local function HideHoverTooltips()
  tooltipSuppressed = true
  for _, name in ipairs({ "TitanPanelTooltip",
      "GameTooltip" }) do
    local tip = _G[name]
    if tip and type(tip.Hide) == "function" then
      pcall(tip.Hide, tip)
    end
  end
end
local function HoverTooltip(frame, anchor, build)
  local hovered, acc = false, 0
  local watcher = CreateFrame("Frame")
  watcher:Hide()
  local function owner()
    if not GameTooltip or not GameTooltip.GetOwner then
      return nil
    end
    local ok, o = pcall(GameTooltip.GetOwner, GameTooltip)
    return ok and o or nil
  end
  local function show()
    if not GameTooltip then return end
    GameTooltip:SetOwner(frame, anchor)
    if type(GameTooltip.ClearLines) == "function" then
      GameTooltip:ClearLines()
    end
    build(GameTooltip)
    if GameTooltip.SetAlpha then
      GameTooltip:SetAlpha(1)
    end
    GameTooltip:Show()
  end
  local function leave()
    hovered = false
    watcher:Hide()
    if GameTooltip and owner() == frame then
      GameTooltip:Hide()
    end
  end
  watcher:SetScript("OnUpdate", function(_, elapsed)
    if not hovered then watcher:Hide() return end
    acc = acc + (elapsed or 0)
    if acc < 0.2 then return end
    acc = 0
    if tooltipSuppressed then return end
    if frame.IsMouseOver then
      local ok, over = pcall(frame.IsMouseOver, frame)
      if ok and over == false
        and not (issecretvalue and issecretvalue(over)) then
        leave()
        return
      end
    end
    local o = owner()
    if o == frame then
      local shown = GameTooltip.IsShown
        and GameTooltip:IsShown()
      local alpha = GameTooltip.GetAlpha
        and GameTooltip:GetAlpha() or 1
      if not shown or (type(alpha) == "number"
          and alpha < 0.99) then
        if GameTooltip.SetAlpha then
          GameTooltip:SetAlpha(1)
        end
        GameTooltip:Show()
      end
    elseif o == nil then
      show()
    end
  end)
  frame:SetScript("OnEnter", function()
    hovered = true
    tooltipSuppressed = false
    acc = 0
    show()
    watcher:Show()
  end)
  frame:SetScript("OnLeave", leave)
end

-- The right-click menu entries (1.1.1, Thaxtin 2026-12-24): the
-- behaviour ticks only, exact panel labels. NO open entry — left
-- click already toggles the panel. Checked state reads the store
-- at menu-open time. Options base shape copied from IGROW
-- Minimap.lua BuildMenuTable: a plain entry table
-- ({ text, isTitle, notCheckable, isSeparator, checked, func })
-- rendered by the house family menu below, never the client's
-- stock dropdown (which times out / closes on its own clock).
local function OptionsEntries()
  local entries = {}
  local function tick(text, checked, func)
    entries[#entries + 1] = { text = text,
      checked = checked and true or false, func = func }
  end
  tick("Share my deposits with group and guild",
    DB.settings.share, function() FlipShare() end)
  tick("Use the mob database", DB.settings.useDatabase,
    function() FlipDatabase() end)
  tick("Compact loot", DB.settings.tt.compactLoot ~= false,
    function() FlipCompactLoot() end)
  tick("Skinnable", DB.settings.tt.skin ~= false,
    function() FlipSkin() end)
  tick("Tameable, and its pet ability", DB.settings.tt.beast,
    function() FlipBeast() end)
  tick("Show bar", DB.settings.showBar ~= false,
    function() FlipShowBar() end)
  tick("Snap to other Ideal bars", DB.settings.barSnap ~= false,
    function() FlipBarSnap() end)
  -- Lock bar tick (SOP section 28 Option B, IDATA
  -- mirror-menu order: after Snap): locked bar cannot
  -- be dragged or broken loose; clicks/menus still work.
  tick("Lock bar", DB.settings.barLocked == true,
    function() FlipBarLocked() end)
  return entries
end

-- What-to-show page (1.1.7-T): all 17 tooltip ticks, panel
-- order and labels verbatim; keepShownOnClick so several can
-- flip in one visit (house menu re-renders fresh checked
-- state and stands). Rendered by the same family menu.
local function WhatToShowEntries()
  local entries = {
    { text = "What the mob tooltip shows", isTitle = true,
      notCheckable = true },
  }
  for _, item in ipairs(TT_BOXES) do
    local key = item[1]
    entries[#entries + 1] = { text = item[2],
      checked = DB.settings.tt[key] and true or false,
      keepShownOnClick = true,
      func = function() FlipTT(key) end }
  end
  return entries
end

-- All three menus read the same (SOP section 28, Thaxtin
-- 2026-12-30): minimap, bar and Titan right-click menus
-- identical list/order -- title, behaviour ticks, separator,
-- Show Icon / Show Label Text / Show Colored Text, Hide.
-- Titan builds its copy with Titan helpers + control vars
-- (placement entries excluded from the mirror); minimap and
-- bar share this entry table. Display ticks drive the bar's
-- readout dress from any surface; Hide hides the surface
-- clicked (minimap button / bar / Titan plugin).
local function MenuEntries(hideFunc, anchor)
  local entries = {
    { text = "Ideal Monster Observation Bank", isTitle = true,
      notCheckable = true },
  }
  for _, e in ipairs(OptionsEntries()) do
    entries[#entries + 1] = e
  end
  entries[#entries + 1] = {
    text = "What the mob tooltip shows", notCheckable = true,
    hasArrow = true, menuList = "IMOB_WHAT_TO_SHOW",
  }
  entries[#entries + 1] = { text = "", isSeparator = true,
    disabled = true, notCheckable = true }
  local function tick(label, key)
    entries[#entries + 1] = { text = label,
      checked = DB.settings[key] ~= false,
      func = function()
        DB.settings[key] = not (DB.settings[key] ~= false)
        if NS.RefreshBarText then NS.RefreshBarText() end
      end }
  end
  tick("Show Icon", "barShowIcon")
  tick("Show Label Text", "barShowLabel")
  tick("Show Colored Text", "barShowColored")
  entries[#entries + 1] = { text = "Hide",
    notCheckable = true, func = hideFunc }
  return entries
end

-- Right-click menu: SOP default tick lines -- Blizzard
-- UIDropDownMenu, proven family-wide (plumbing index:
-- "Blizzard UIDropDownMenu right-click menus are proven
-- family-wide"); IGROW house-menu dress was wrong here
-- (Thaxtin/HQ 2026-12-30). Copied: IDATA Broker.lua
-- ToggleBrokerMenu + WatchMenu + DressMenuBackdrop,
-- adapted names only: cream entries, gold isTitle,
-- isNotRadio default tick lines, ticks
-- keepShownOnClick, actions close, solid dark
-- MenuBackdrop, no timeout while mouse over menu or
-- anchor (watcher closes once gone from both).
-- IGROW behaviour, stock look (Thaxtin/HQ 2026-12-30,
-- menus timing out live): IGROW's house menu has no
-- timer at all -- its OnUpdate watcher is the only
-- closer. The stock list carries Blizzard's own
-- counting (button/list OnLeave starts a ~2s
-- showTimer, OnEnter stops it), so mouse resting on
-- the anchor, or leaving a row back onto the anchor,
-- timed the menu out under the watcher. The watcher
-- therefore stops Blizzard's counting on every shown
-- list each tick; the watcher alone closes the menu,
-- once the mouse is gone from menu and anchor.
-- What-to-show rides stock level-2 submenu
-- (hasArrow/menuList). Opening hides the hover tooltip;
-- watcher clearing suppression lets it return on close
-- while still hovered.
local dropdown, menuWatcher, menuAnchor, menuHideFunc
local DressMenuBackdrop
local function HideMenu()
  if type(_G.CloseDropDownMenus) == "function" then
    pcall(_G.CloseDropDownMenus)
  elseif type(_G.HideDropDownMenu) == "function" then
    pcall(_G.HideDropDownMenu, 1)
  end
  tooltipSuppressed = false
end
local function MouseOver(frame)
  if not frame or type(frame.IsMouseOver) ~= "function" then
    return nil
  end
  local ok, over = pcall(frame.IsMouseOver, frame)
  if ok and type(over) == "boolean" then return over end
  return nil
end
local function StopMenuCounting(list)
  if type(_G.UIDropDownMenu_StopCounting) == "function" then
    pcall(_G.UIDropDownMenu_StopCounting, list)
  end
  -- Belt: StopCounting clears isCounting on the root
  -- list only; clearing both fields on every shown
  -- list leaves the stock OnUpdate nothing to count
  -- (OnShow resets showTimer the same way).
  list.isCounting = nil
  list.showTimer = nil
end
local function WatchMenu(anchor)
  menuAnchor = anchor
  if not menuWatcher then
    menuWatcher = CreateFrame("Frame")
    local acc = 0
    menuWatcher:SetScript("OnUpdate", function(self, elapsed)
      acc = acc + (elapsed or 0)
      if acc < 0.1 then return end
      acc = 0
      -- Submenu lists count as the menu (tooltip-hints
      -- sweep 2026-12-30): What-to-show opens
      -- DropDownList2 beside list 1, and watching list 1
      -- alone closed the whole menu the moment the mouse
      -- crossed into the submenu.
      local anyShown, anyOver = false, false
      for level = 1, 3 do
        local list = _G["DropDownList" .. level]
        if list and list.IsShown and list:IsShown() then
          anyShown = true
          StopMenuCounting(list)
          if MouseOver(list) ~= false then
            anyOver = true
          end
          if list.SetAlpha then list:SetAlpha(1) end
        end
      end
      if not anyShown then
        self:Hide()
        tooltipSuppressed = false
        return
      end
      DressMenuBackdrop()
      if not anyOver
          and MouseOver(menuAnchor) == false then
        self:Hide()
        HideMenu()
      end
    end)
  end
  menuWatcher:Show()
end
DressMenuBackdrop = function()
  -- Every shown list wears the dress, submenu included
  -- (it is created on hover, after ToggleMenu ran, so
  -- the watcher re-dresses each tick; each list keeps
  -- its own original colour for restore-on-hide).
  for level = 1, 3 do
    local list = _G["DropDownList" .. level]
    local bg = list and list.MenuBackdrop
    if bg and bg.SetBackdropColor then
      if not list._imobBackdropOrig then
        list._imobBackdropOrig = { bg:GetBackdropColor() }
        list:HookScript("OnHide", function(self)
          local o = self._imobBackdropOrig
          if o and bg.SetBackdropColor then
            bg:SetBackdropColor(o[1], o[2], o[3], o[4])
          end
        end)
      end
      bg:SetBackdropColor(0.04, 0.04, 0.04, 0.97)
    end
  end
end
local function ToggleMenu(hideFunc, anchor)
  HideHoverTooltips()
  menuHideFunc = hideFunc
  if not dropdown then
    dropdown = CreateFrame("Frame",
      "IdealMonsterObservationBankMenu", UIParent,
      "UIDropDownMenuTemplate")
  end
  UIDropDownMenu_Initialize(dropdown,
    function(_, level, menuList)
      local entries
      if level == 2
          and menuList == "IMOB_WHAT_TO_SHOW" then
        entries = WhatToShowEntries()
      elseif level == 1 then
        entries = MenuEntries(menuHideFunc, anchor)
      else
        return
      end
      NS._menuEntries = entries
      for _, entry in ipairs(entries) do
        local info = UIDropDownMenu_CreateInfo()
        info.text = (entry.isTitle or entry.isSeparator)
          and entry.text
          or "|cffebe6d6" .. entry.text .. "|r"
        info.checked = entry.checked
        info.isTitle = entry.isTitle or nil
        info.disabled = entry.isSeparator or nil
        info.notCheckable = entry.notCheckable or nil
        info.hasArrow = entry.hasArrow or nil
        info.menuList = entry.menuList
        info.isNotRadio = true
        info.keepShownOnClick =
          (entry.keepShownOnClick
            or not entry.notCheckable) or nil
        local e = entry
        info.func = function()
          if e.func then e.func() end
        end
        UIDropDownMenu_AddButton(info, level)
      end
    end, "MENU")
  ToggleDropDownMenu(1, nil, dropdown, anchor, 0, 0)
  if _G.DropDownList1 then
    StopMenuCounting(_G.DropDownList1)
  end
  DressMenuBackdrop()
  WatchMenu(anchor)
end

local function CreateMinimapButton()
  if minimapBtn then return end
  local btn = CreateFrame("Button", "IdealMonsterObservationBankMinimapButton", Minimap)
  minimapBtn = btn
  btn:SetSize(32, 32)
  btn:SetFrameStrata("MEDIUM")
  btn:SetFrameLevel(8)
  btn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  btn:RegisterForDrag("LeftButton")

  local icon = btn:CreateTexture(nil, "ARTWORK")
  icon:SetSize(20, 20)
  icon:SetPoint("CENTER", 0, 0)
  icon:SetTexture(SPYGLASS)
  icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)

  local border = btn:CreateTexture(nil, "OVERLAY")
  border:SetSize(54, 54)
  border:SetPoint("TOPLEFT", 0, 0)
  border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
  btn:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")

  -- (SOP section 27) Red T badge, T staging identity only.
  -- Copied: IdealReminderSystem/Minimap.lua.
  if IsTestBuild() then
    local badge = btn:CreateFontString(nil,
      "OVERLAY", "GameFontNormalLarge")
    badge:SetPoint("BOTTOMRIGHT", btn,
      "BOTTOMRIGHT", 2, -2)
    badge:SetText("|cffff0000T|r")
  end

  local function PlaceButton()
    local angle = DB.settings.angle
    if type(angle) ~= "number" or angle ~= angle then
      angle = 205
    end
    local rad = math.rad(angle)
    local radius = (Minimap:GetWidth() or 0) / 2
    if radius <= 0 then radius = 80 end
    btn:ClearAllPoints()
    btn:SetPoint("CENTER", Minimap, "CENTER", math.cos(rad) * radius, math.sin(rad) * radius)
  end
  btn.Place = PlaceButton

  btn:SetScript("OnDragStart", function(self) self.dragging = true; self.dragMoved = false end)
  btn:SetScript("OnDragStop", function(self) self.dragging = false end)
  btn:SetScript("OnUpdate", function(self)
    if not self.dragging then return end
    local mx, my = Minimap:GetCenter()
    local cx, cy = GetCursorPosition()
    local scale = Minimap:GetEffectiveScale()
    cx, cy = cx / scale, cy / scale
    local newAngle = math.deg((math.atan2 or math.atan)(cy - my, cx - mx))
    local diff = math.abs(newAngle - (DB.settings.angle or newAngle)) % 360
    if diff > 180 then diff = 360 - diff end
    if diff > 1 then self.dragMoved = true end
    DB.settings.angle = newAngle
    PlaceButton()
  end)
  -- Right-click menu: SOP default stock dropdown tick
  -- lines (ToggleMenu above); no open entry (left click
  -- toggles the panel), Hide per SOP section 28.
  local function ToggleMinimapMenu()
    ToggleMenu(function()
      DB.settings.showMinimap = false
      ApplyMinimapVisibility()
      SyncPanelChecks()
    end, btn)
  end
  btn:SetScript("OnClick", function(self, button)
    if button == "RightButton" then
      HideHoverTooltips()
      ToggleMinimapMenu()
    elseif button == "LeftButton" then
      if self.dragMoved then self.dragMoved = false else TogglePanel() end
    end
  end)
  HoverTooltip(btn, "ANCHOR_LEFT", function(tooltip)
    tooltip:AddLine("IMOB " .. (GetVersion() or ""), 1, 0.82, 0)
    for _, ln in ipairs(TooltipInfoLines()) do
      tooltip:AddLine(ln, 1, 1, 1, true)
    end
    tooltip:AddLine(" ", 1, 1, 1, true)
    tooltip:AddLine(TIP_CLICK .. "Left click: toggle panel|r", 1, 1, 1, true)
    tooltip:AddLine(TIP_CLICK .. "Left click and hold: drag|r", 1, 1, 1, true)
    tooltip:AddLine(TIP_CLICK .. "Right click: Options|r", 1, 1, 1, true)
  end)

  ApplyMinimapVisibility = function()
    if not minimapBtn then return end
    if DB.settings.showMinimap then minimapBtn:Show() else minimapBtn:Hide() end
  end
  PlaceButton()
  ApplyMinimapVisibility()
end

-- ------------------------------------------------------------------
-- Titan Panel plugin: lives in Titan.lua (family rule,
-- 2026-12-15 — the Titan surface sits in its own file, same
-- folder, same .toc, NOT load-on-demand). The core publishes
-- what the plugin pulls: bank stats, the version, the panel
-- toggle, the spyglass icon, and live reads of the session
-- counters and the bank itself (getters, because DB is
-- rebound at load and the counters move).
NS.StatsLines = StatsLines
NS.GetVersion = GetVersion
NS.TogglePanel = TogglePanel
NS.SPYGLASS = SPYGLASS
NS.SessionStats = function() return sessionBanked, sessionReceived end
NS.GetDB = function() return DB end
NS.TooltipInfoLines = TooltipInfoLines
NS.TipClick = TIP_CLICK
NS.FlipShare = FlipShare
NS.FlipDatabase = FlipDatabase
NS.FlipCompactLoot = FlipCompactLoot
NS.FlipSkin = FlipSkin
NS.FlipBeast = FlipBeast
NS.FlipShowBar = FlipShowBar
NS.FlipBarSnap = FlipBarSnap
NS.FlipBarLocked = FlipBarLocked
NS.SetBarLocked = SetBarLocked
NS.OptionsEntries = OptionsEntries
NS.MenuEntries = MenuEntries
NS.ToggleMenu = ToggleMenu
NS.HideMenu = HideMenu
NS.FlipTT = FlipTT
NS.TTBoxes = TT_BOXES
NS.ReadoutText = ReadoutText
NS.HoverTooltip = HoverTooltip
NS.HideHoverTooltips = HideHoverTooltips
NS.DisplayRecord = DisplayRecord
NS.DatabaseAdditions = DatabaseAdditions

-- ------------------------------------------------------------------
-- Events.
-- ------------------------------------------------------------------
local guildSyncAt = nil
local lastGroupSize = 0

local ev = CreateFrame("Frame")
ev:RegisterEvent("ADDON_LOADED")
ev:RegisterEvent("PLAYER_LOGIN")
ev:RegisterEvent("PLAYER_LOGOUT")
ev:RegisterEvent("PLAYER_TARGET_CHANGED")
ev:RegisterEvent("UPDATE_MOUSEOVER_UNIT")
ev:RegisterEvent("LOOT_OPENED")
ev:RegisterEvent("LOOT_READY")
ev:RegisterEvent("LOOT_CLOSED")
ev:RegisterEvent("CHAT_MSG_MONSTER_EMOTE")
ev:RegisterEvent("CHAT_MSG_MONSTER_YELL")
ev:RegisterEvent("CHAT_MSG_ADDON")
ev:RegisterEvent("GROUP_ROSTER_UPDATE")

-- Fight wires (0.2.0): registered directly — the Lab's probe
-- verified every one of these exists and fires on this client.
-- The CHAT_MSG_COMBAT_* / CHAT_MSG_SPELL_* families the 0.1.1
-- build listened to are refused at registration here and are
-- gone from the code entirely.
ev:RegisterEvent("CHAT_MSG_COMBAT_XP_GAIN")
ev:RegisterEvent("PARTY_KILL")
ev:RegisterEvent("UNIT_DIED")
ev:RegisterEvent("UNIT_SPELLCAST_START")
ev:RegisterEvent("UNIT_SPELLCAST_SUCCEEDED")


ev:SetScript("OnUpdate", function(self, elapsed)
  ProcessSendQueue(elapsed)
  local nowPoll = GetTime and GetTime() or 0
  if nowPoll - castPollAt >= 0.25 then
    castPollAt = nowPoll
    PollPlayerCast()
  end
  if guildSyncAt and GetTime and GetTime() >= guildSyncAt then
    guildSyncAt = nil
    if IsInGuild and IsInGuild() then QueueSync("GUILD") end
  end
end)

ev:SetScript("OnEvent", function(self, event, arg1, arg2, arg3, arg4)
  if event == "ADDON_LOADED" and arg1 == ADDON then
    -- 0.1.4 SAVE FIX. Jason's save file came back from his own disk
    -- as an empty table (40 bytes) while his sessions demonstrably
    -- held settings in memory: on this client the save global the
    -- game writes at exit is not the table a file-scope capture
    -- binds — the family addons that persist (IDLE, IRS) work
    -- through the global itself, rebound at runtime. So: rebind DB
    -- to the global HERE, after the client's save machinery has
    -- run, and merge defaults into that table.
    if type(IdealMonsterObservationBankDB) ~= "table" then
      IdealMonsterObservationBankDB = {}
    end
    DB = IdealMonsterObservationBankDB
    EnsureDB()

  elseif event == "PLAYER_LOGOUT" then
    -- Last word before the game serialises the save: the table the
    -- session actually used IS the global it writes. Under any
    -- load-order behaviour this makes the written file ours.
    if type(DB) == "table" then IdealMonsterObservationBankDB = DB end

  elseif event == "PLAYER_LOGIN" then
    -- (SOP section 27) One gold line in T staging only;
    -- publish identity never prints it. Copied: IRS Core.lua.
    if IsTestBuild() and DEFAULT_CHAT_FRAME then
      DEFAULT_CHAT_FRAME:AddMessage(
        "|cffffd200TEST BUILD RUNNING: IMOB "
        .. (GetVersion() or "") .. "|r")
    end
    AnnounceUpdate() -- before defaults: fresh-install detection (IDLE pattern)
    EnsureDB()
    LoadSeedDatabase()
    if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then
      pcall(C_ChatInfo.RegisterAddonMessagePrefix, PREFIX)
    elseif RegisterAddonMessagePrefix then
      pcall(RegisterAddonMessagePrefix, PREFIX)
    end
    CreateMinimapButton()
    if NS.InitBar then NS.InitBar() end
    lastGroupSize = (GetNumGroupMembers and GetNumGroupMembers()) or 0
    if DB.settings.share and IsInGuild and IsInGuild() then
      guildSyncAt = (GetTime and GetTime() or 0) + 10
    end

  elseif event == "PLAYER_TARGET_CHANGED" then
    NoteUnitGUID("target")
    local rec = RecordSighting("target")
    if rec and UnitExists("target") and not (UnitIsDead and UnitIsDead("target")) then
      combatTarget = { name = rec.name, guid = GroupGUID("target") }
    else
      combatTarget = nil
    end

  elseif event == "UPDATE_MOUSEOVER_UNIT" then
    NoteUnitGUID("mouseover")
    RecordSighting("mouseover")

  elseif event == "CHAT_MSG_COMBAT_XP_GAIN" then
    if type(arg1) == "string" then ParseXPDeathLine(arg1) end

  elseif event == "PARTY_KILL" then
    OnPartyKill(arg1, arg2)

  elseif event == "UNIT_DIED" then
    -- No kill credit on this wire (1.1.5): UNIT_DIED fires for every
    -- death nearby, killer unknown — crediting the current target
    -- gave John a personal kill for a stranger's work (live
    -- 2026-12-28). MobInfo2 likewise records UNIT_DIED only for
    -- GUIDs it knows we attacked; no tapped-by-player route is
    -- peer-proven, so none is guessed. Own kills arrive by the XP
    -- line and PARTY_KILL. This handler only clears a dead target.
    local deadGUID = PlainString(arg1)
    if combatTarget and combatTarget.guid and deadGUID
      and deadGUID == combatTarget.guid then
      combatTarget = nil
    end

  elseif event == "UNIT_SPELLCAST_START" or event == "UNIT_SPELLCAST_SUCCEEDED" then
    OnUnitSpellcast(arg1, arg2, arg3)


  elseif event == "LOOT_OPENED" or event == "LOOT_READY"
    or event == "LOOT_CLOSED" then
    OnLootOpened(event)
    RefreshTitan()
    if panel and panel:IsShown() then RefreshStatement() end

  elseif event == "CHAT_MSG_MONSTER_EMOTE" or event == "CHAT_MSG_MONSTER_YELL" then
    -- arg order differs by client generation: text and sender swap.
    -- The sniff test calls string methods, so both args pass the
    -- guard first (0.2.15 — the raw call threw on secret text).
    local a1, a2 = PlainString(arg1), PlainString(arg2)
    if a1 and (a1:find("%%s") or a1:lower():find("run away") or a1:lower():find("help")) then
      OnMonsterEmote(a1, a2)
    else
      OnMonsterEmote(a2, a1)
    end

  elseif event == "CHAT_MSG_ADDON" then
    OnAddonMessage(arg1, arg2, arg3, arg4)
    RefreshTitan()

  elseif event == "GROUP_ROSTER_UPDATE" then
    local size = (GetNumGroupMembers and GetNumGroupMembers()) or 0
    if size > lastGroupSize and size > 0 then
      local channel = (IsInRaid and IsInRaid()) and "RAID" or "PARTY"
      QueueSync(channel)
    end
    lastGroupSize = size
  end
end)

-- Slash command (house rule): /imob — the addon's acronym — opens
-- the options; it is also the way back in when the minimap button
-- is hidden.
SLASH_IDEALMONSTEROBSERVATIONBANK1 = "/imob"
SlashCmdList["IDEALMONSTEROBSERVATIONBANK"] = function(msg)
  msg = string.lower(tostring(msg or ""))
  if string.find(msg, "about", 1, true) then
    TogglePanel("about")
  elseif string.find(msg, "news", 1, true) then
    TogglePanel("news")
  elseif string.find(msg, "bar", 1, true) then
    EnsureDB()
    FlipShowBar()
  elseif string.find(msg, "share", 1, true) then
    EnsureDB()
    if string.find(msg, "off", 1, true) then
      DB.settings.share = false
    elseif string.find(msg, "on", 1, true) then
      DB.settings.share = true
    else
      DB.settings.share = not DB.settings.share
    end
    Print("sharing is " .. (DB.settings.share and "ON" or "OFF") .. ".")
  else
    TogglePanel()
  end
end

-- Installed LAST, on purpose (see InstallTooltipHook above): the
-- slash command, the event frame's handlers and the login wiring
-- are all in place before this runs, the install itself is
-- pcall-guarded, and the minimap button is created later, at
-- PLAYER_LOGIN — so nothing in the tooltip hook can ever again
-- prevent any of them from existing.
InstallTooltipHook()
