-- Ideal Monster Observation Bank (IMOB) standalone bar
-- (1.1.7, SOP section 28, Thaxtin 2026-12-30): height
-- 24, width auto-grows, live readout (the Titan button's
-- readout, same shared builder). Left click toggles
-- the panel, right click a menu mirroring the Titan
-- button's right-click menu (SOP section 28): title,
-- share/database/compact loot/skinnable/tameable +
-- Show bar + Snap to other Ideal bars + Lock bar,
-- then Titan's
-- standard display block (Show Icon / Show Label Text /
-- Show Colored Text / Hide) minus Titan-only placement
-- (Display on Right Side / Display in Centre),
-- plain drag moves with snap behaviour. Shown by
-- default, matching the IDLE/IDATA peer bars.
-- Layering (SOP section 28): HIGH strata, frame level
-- by strip order (head lowest, follower +1), dragged
-- bar raises above the strip while dragging.
-- Copied: IDATA Bar.lua + Logic.lua elected-owner
-- (SOP section 28 Option B) + Lock bar mechanism
-- verbatim (2026-12-30: first registered bar is sole
-- layout writer, seat/layout callbacks, manager watcher
-- on a dedicated frame, takeover on owner leaving,
-- barLocked drag guard), adapted only names/readout/
-- menu; and IDATA mechanism redesign verbatim
-- (2026-12-30: canonicalize conflicted claims,
-- drop-seat, seat gate, rejoin hysteresis, approach-side
-- snap gate, flush-left seat, anchor-cycle pin, gated
-- watcher, registry normalization, atomic SaveAll stale-
-- claim save + BarSavedPoint peer-anchored head point,
-- IDATA 14:46), adapted only names/
-- readout/menu; and IDATA plain-drag strip mechanism
-- verbatim (Thaxtin simpler ruling 2026-12-30, Alt
-- route dropped: plain drag on the head/left end
-- moves the strip as one, plain drag on a follower
-- breaks it loose past 40 to rearrange, rejoin under
-- 24, drop seats; BarDragDecision isHead parameter,
-- combo-attach seat on head drop, PinStaleChainHeads
-- head-detach pin kept in LayoutStrip + acting-bar
-- detach paths), adapted only names/id. Whole construction (itself
-- copied from IDLE CreateBar/FlipBarShow house dress:
-- backdrop, icon + readout, highlight/pushed, drag-moved
-- click guard), adapted to IMOB's namespace/readout/
-- menu/tooltip. Snap scoring copied from IDATA
-- Logic.lua SnapSide/BestSnap (ForeverMeter mechanism
-- widened after Thaxtin live "finicky": edge within 24,
-- alignment within 48, nearest side scored), restricted
-- to LEFT/RIGHT with a flush seam; the pure strip logic
-- below is IDATA Logic.lua's bar section (BarSnapSide/
-- BestBarSnap/chains) with the self id renamed.
--
-- Snap strip registry protocol (shared, no host addon):
-- every Ideal bar signs one entry into the global
-- registry list (IdealBarStrip, aliased
-- IdealBarRegistry):
--   { id = "IMOB", frame = <Button>,
--     shown = fn()->bool, snap = fn()->bool,
--     save = fn(entry), setScale = fn(entry, scale),
--     seat = fn(gate), layout = fn() }
-- ELECTED OWNER (SOP section 28 Option B, Thaxtin
-- 2026-12-30; peer model Bazooka/Titan: one host owns
-- the ordered plugin list and every layout write).
-- No host addon here, so the FIRST bar to register is
-- elected owner and is the SOLE layout writer: only
-- the owner anchors/layers strip frames, seats pending
-- pieces (via each entry's seat callback) and settles
-- scale drift, from a watcher on a dedicated always-
-- shown frame (never the bar frame: a hidden bar's
-- OnUpdate stops, and a hidden owner still owns).
-- Every other bar only registers and REQUESTS layout
-- (RequestLayout -> owner entry.layout); it never
-- anchors a peer frame itself. Arrangement data (chain
-- links) may change by the acting bar -- drop, Snap
-- tick, reset -- and the dragger moves the head/loose
-- piece under the cursor; the owner anchors the rest. TAKEOVER:
-- if the owner entry leaves the registry, the next
-- entry in registration order is owner from that
-- moment; its watcher sees the owner id change, seats
-- pending pieces and lays out. Election is registry
-- order only: deterministic, no negotiation. Legacy
-- entries without seat/layout callbacks (pre-Option-B
-- bars) still snap/move/scale; a legacy owner lays
-- out from its own watcher, a legacy piece seats
-- itself -- transition only, until every desk copies
-- this construction verbatim (change only the id,
-- frame, readout and saved fields).
-- Chain links live ONLY in frame.stripAnchor/stripSide
-- (the shipped IDLE/ITIME peer shape: stripAnchor is
-- the entry this bar sits right of). Never publish
-- prev/next fields on shared entries: IGROW reads a
-- prev field as its own dependent-seat trigger and
-- re-anchored a peer bar to itself (BugGrabber
-- 2026-12-30). Subset installs work alone:
-- entries without callbacks still snap, move and scale
-- (frame driven directly); save/setScale callbacks let
-- each addon persist its own arrangement/scale. Legacy
-- entries carrying only id+frame (IDLE first cut) are
-- adopted: chain links derive from frame.stripAnchor /
-- stripSide, and are written back on every change.
-- Settled behaviour: pre-snapped out of the box (new
-- bar snaps onto the strip end automatically), plain
-- drag on the head (left end) moves the strip as one,
-- plain drag on a follower breaks it loose past a
-- small distance to rearrange (under it springs
-- back; no modifier, tooltip teaches both), hide middle
-- closes the gap and reshow slots back, scale applies
-- to the whole strip (loose bars alone), snap/break/
-- rearrange/move locked in combat, arrangement saved
-- in SavedVariables across reload. Snap tick OFF: this
-- bar never grabs or is grabbed (links touching a
-- snap-off entry are ignored when chains are read).

local NS = IdealMonsterObservationBankNS
if not NS then return end
local D = {}
-- Bar state lives in DB.settings beside the other
-- behaviour ticks; D.DB() is that table.
function D.DB()
  local db = NS.GetDB and NS.GetDB() or nil
  if type(db) ~= "table" then db = {} end
  if type(db.settings) ~= "table" then db.settings = {} end
  return db.settings
end

D.BAR_H = 24
D.BAR_SNAP_EDGE = 24
D.BAR_SNAP_ALIGN = 48
-- Break-loose distance (plain drag, no modifier --
-- Thaxtin simpler ruling 2026-12-30, Alt route
-- dropped): dragging a follower piece this far from
-- its seat breaks it loose to rearrange; under it the
-- strip moves as one / the piece springs back. The
-- head (left end) is the strip handle: plain drag
-- moves the whole strip any distance, never breaks.
-- Tooltip teaches both gestures. Copied: Bazooka
-- bar-vs-plugin drag split (Bar.OnDragStart moves the
-- bar, Plugin.OnDragStart detaches the plugin,
-- Bazooka.lua:457/1449) -- head = bar, follower =
-- plugin, no modifier.
D.BAR_BREAK_DIST = 40
-- Rejoin hysteresis: a broken piece must come back
-- well inside the break distance to rejoin. One shared
-- threshold flickered break/rejoin/break on cursor
-- jitter at the boundary, each flip re-laying the
-- strip and waking every peer watcher (desk simulation
-- 2026-12-30: 6 transitions on a 39/41 jitter path).
-- Copied: IDATA Logic.lua mechanism redesign verbatim.
D.BAR_REJOIN_DIST = 24
D.BAR_SCALE_MIN = 0.6
D.BAR_SCALE_MAX = 1.6
-- Layering (SOP section 28, Thaxtin 2026-12-30, peer
-- Titan FULLSCREEN plugins): all bars HIGH strata,
-- frame level by strip order (head lowest, follower
-- +1), dragged bar raises above the strip while
-- dragging. Same-strata no-level bars hide under each
-- other on overlap.
D.BAR_BASE_LEVEL = 10
D.BAR_DRAG_RAISE = 100

-- Width auto-grows to content: icon 16 at x6, text at x27,
-- 8 right padding; never narrower than the house feel.
function D.BarWidth(textWidth, showIcon)
  if type(textWidth) ~= "number" or textWidth ~= textWidth
    or textWidth <= 0 then
    return showIcon == false and 80 or 110
  end
  if showIcon == false then
    return math.max(60, math.ceil(textWidth) + 14)
  end
  return math.max(110, math.ceil(textWidth) + 35)
end
function D.ClampBarScale(v)
  if type(v) ~= "number" or v ~= v then return 1 end
  if v < D.BAR_SCALE_MIN then return D.BAR_SCALE_MIN end
  if v > D.BAR_SCALE_MAX then return D.BAR_SCALE_MAX end
  return v
end
-- Saved bar state, normalized in place: shown default ON,
-- scale clamped, arrangement (prev/next neighbour ids,
-- loose flag, arranged flag) junk-proofed. barArranged
-- false = never placed: first run pre-snaps onto the end
-- of any strip already standing (John Proof discovery).
function D.NormalizeBarState(db)
  db = type(db) == "table" and db or {}
  if type(db.showBar) ~= "boolean" then db.showBar = true end
  -- Snap tick (Thaxtin amendment): default ON; OFF the
  -- bar never snaps or joins the strip.
  if type(db.barSnap) ~= "boolean" then db.barSnap = true end
  -- Lock bar tick (SOP section 28 Option B): default
  -- OFF; locked bar cannot be dragged or broken loose.
  if type(db.barLocked) ~= "boolean" then db.barLocked = false end
  -- Titan standard display block, bar side (SOP 28):
  -- all default ON, matching Titan's savedVariables.
  if type(db.barShowIcon) ~= "boolean" then db.barShowIcon = true end
  if type(db.barShowLabel) ~= "boolean" then db.barShowLabel = true end
  if type(db.barShowColored) ~= "boolean" then db.barShowColored = true end
  db.barScale = D.ClampBarScale(db.barScale)
  if type(db.barPrev) ~= "string" or db.barPrev == ""
    or db.barPrev == "IMOB" then db.barPrev = nil end
  if type(db.barNext) ~= "string" or db.barNext == ""
    or db.barNext == "IMOB" then db.barNext = nil end
  if db.barPrev and db.barPrev == db.barNext then
    db.barNext = nil
  end
  -- Remembered slot: where the bar sat before Snap was
  -- turned off, so turning it back on slots it home.
  if type(db.barSlotPrev) ~= "string"
    or db.barSlotPrev == "" or db.barSlotPrev == "IMOB" then
    db.barSlotPrev = nil
  end
  if type(db.barSlotNext) ~= "string"
    or db.barSlotNext == "" or db.barSlotNext == "IMOB" then
    db.barSlotNext = nil
  end
  if db.barSlotPrev and db.barSlotPrev == db.barSlotNext then
    db.barSlotNext = nil
  end
  db.barLoose = db.barLoose == true
  db.barArranged = db.barArranged == true
  if db.barLoose then db.barPrev, db.barNext = nil, nil end
  local points = { TOPLEFT = true, TOP = true,
    TOPRIGHT = true, LEFT = true, CENTER = true,
    RIGHT = true, BOTTOMLEFT = true, BOTTOM = true,
    BOTTOMRIGHT = true }
  if not points[db.barPoint] or not points[db.barRelPoint]
    or type(db.barX) ~= "number" or db.barX ~= db.barX
    or type(db.barY) ~= "number" or db.barY ~= db.barY then
    db.barPoint, db.barRelPoint = nil, nil
    db.barX, db.barY = nil, nil
  end
  return db
end

-- Side of `other` a dropped bar rect snapped against,
-- LEFT/RIGHT only (end to end), flush seam. Rects are
-- { left, right, bottom, top } (frame GetRect order).
-- Copied scoring: D.SnapSide above, sides restricted.
function D.BarSnapSide(rect, other, edge, align)
  edge = edge or D.BAR_SNAP_EDGE
  align = align or D.BAR_SNAP_ALIGN
  if type(rect) ~= "table" or type(other) ~= "table" then
    return nil
  end
  for i = 1, 4 do
    if type(rect[i]) ~= "number"
      or type(other[i]) ~= "number" then
      return nil
    end
  end
  local crossV = math.min(math.abs(rect[3] - other[3]),
    math.abs(rect[4] - other[4]))
  if crossV > align then return nil end
  -- Approach side gates the candidate: a piece coming
  -- from the left can only seat LEFT, from the right
  -- only RIGHT. Ungated, a piece overlapping a narrow
  -- bar from the left scores its right edge against
  -- the bar's right edge and seats INSIDE the strip
  -- instead of on its left end -- left snap read hard
  -- live while right snap worked (Thaxtin 2026-12-30).
  local centre = (rect[1] + rect[2]) / 2
  local otherCentre = (other[1] + other[2]) / 2
  local candidates = {}
  if centre >= otherCentre then
    candidates[#candidates + 1] = { side = "RIGHT",
      edge = math.abs(rect[1] - other[2]) }
  end
  if centre <= otherCentre then
    candidates[#candidates + 1] = { side = "LEFT",
      edge = math.abs(rect[2] - other[1]) }
  end
  local best, bestScore = nil, nil
  for _, c in ipairs(candidates) do
    if c.edge <= edge then
      local score = c.edge + crossV
      if bestScore == nil or score < bestScore then
        best, bestScore = c.side, score
      end
    end
  end
  return best
end
-- Nearest bar snap among registry others ({ id =, rect = });
-- returns id, side, score or nil. Copied: D.BestSnap
-- nearest-scored shape, LEFT/RIGHT only.
function D.BestBarSnap(rect, others)
  local bestId, bestSide, bestScore = nil, nil, nil
  for _, other in ipairs(others or {}) do
    local side = D.BarSnapSide(rect, other.rect)
    if side then
      local o = other.rect
      local crossV = math.min(math.abs(rect[3] - o[3]),
        math.abs(rect[4] - o[4]))
      local edge = side == "RIGHT"
        and math.abs(rect[1] - o[2])
        or math.abs(rect[2] - o[1])
      local score = edge + crossV
      if bestScore == nil or score < bestScore then
        bestId, bestSide, bestScore = other.id, side, score
      end
    end
  end
  return bestId, bestSide, bestScore
end

-- Strip chain model (pure): nodes is an array of
-- { id =, shown =, prev = id|nil, next = id|nil } in
-- registry order. A strip is one chain; a loose bar is a
-- chain of one. Hidden pieces keep their slot in the
-- chain: the visible list closes the gap, and reshowing
-- slots the piece back where it was.
local function BarNode(nodes, id)
  for _, n in ipairs(nodes or {}) do
    if n.id == id then return n end
  end
  return nil
end
-- All chains, each an ordered id list (hidden included).
-- Registry order breaks ties; cycles and dangling links
-- can never loop or drop a bar.
function D.BarStripChains(nodes)
  nodes = type(nodes) == "table" and nodes or {}
  local seen, chains = {}, {}
  local function walk(start)
    local chain, node = {}, start
    while node and not seen[node.id] do
      seen[node.id] = true
      chain[#chain + 1] = node.id
      node = node.next and BarNode(nodes, node.next) or nil
    end
    if #chain > 0 then chains[#chains + 1] = chain end
  end
  for _, n in ipairs(nodes) do
    if not n.prev or not BarNode(nodes, n.prev) then
      walk(n)
    end
  end
  for _, n in ipairs(nodes) do
    if not seen[n.id] then walk(n) end
  end
  return chains
end
-- Heal conflicting chain claims into one consistent
-- chain per connected strip. Peer bars seat themselves
-- by writing only their own stripAnchor (IDLE
-- AnchorToStrip shape): two pieces can claim the same
-- prev, a LEFT claim can contradict a prev claim, or
-- claims can cycle. Derived naively, the extra piece
-- orphans into its own chain -- LayoutStrip never
-- anchors it, ChainOf calls it loose/head, and the
-- strip falls apart on drag (Thaxtin live 2026-12-30,
-- despite the head handle). A conflicted component is
-- re-ordered by physical left (node.left, registry
-- order breaking ties) -- the strip the player sees --
-- and relinked prev/next consistently. A consistent
-- chain is never touched, so a normal drag/rearrange
-- cannot be re-ordered under the cursor.
-- Copied: none -- new, peer-checked IDLE AnchorToStrip
-- (own-anchor-only writes), ITIME Surfaces.lua and
-- IMOB/IOPEN Bar.lua Nodes derivation (same conflict
-- hole in every copy).
function D.BarStripCanonicalize(nodes)
  nodes = type(nodes) == "table" and nodes or {}
  local byId = {}
  for i, n in ipairs(nodes) do
    n.index = n.index or i
    byId[n.id] = n
  end
  -- Undirected adjacency from every claim, plus the
  -- conflict census: duplicate prev/next claimants or
  -- a prev/next pair that does not answer each other.
  local adj, conflict = {}, {}
  local function link(a, b)
    if not byId[a] or not byId[b] or a == b then
      return
    end
    adj[a] = adj[a] or {}
    adj[b] = adj[b] or {}
    adj[a][b] = true
    adj[b][a] = true
  end
  local prevClaims, nextClaims = {}, {}
  for _, n in ipairs(nodes) do
    if n.prev and byId[n.prev] then
      link(n.id, n.prev)
      prevClaims[n.prev] = (prevClaims[n.prev] or 0) + 1
      if byId[n.prev].next ~= n.id then
        conflict[n.id] = true
        conflict[n.prev] = true
      end
    end
    if n.next and byId[n.next] then
      link(n.id, n.next)
      nextClaims[n.next] = (nextClaims[n.next] or 0) + 1
      if byId[n.next].prev ~= n.id then
        conflict[n.id] = true
        conflict[n.next] = true
      end
    end
  end
  for id, c in pairs(prevClaims) do
    if c > 1 then conflict[id] = true end
  end
  for id, c in pairs(nextClaims) do
    if c > 1 then conflict[id] = true end
  end
  local seen = {}
  for _, start in ipairs(nodes) do
    if not seen[start.id] and adj[start.id] then
      local comp, stack = {}, { start.id }
      seen[start.id] = true
      local bad = false
      while #stack > 0 do
        local id = table.remove(stack)
        comp[#comp + 1] = byId[id]
        if conflict[id] then bad = true end
        for nb in pairs(adj[id] or {}) do
          if not seen[nb] then
            seen[nb] = true
            stack[#stack + 1] = nb
          end
        end
      end
      -- A claim cycle answers itself pairwise, so no
      -- conflict above fires; it shows as at least as
      -- many undirected edges as pieces.
      local edges = 0
      for _, n in ipairs(comp) do
        for _ in pairs(adj[n.id] or {}) do
          edges = edges + 1
        end
      end
      if edges / 2 >= #comp then bad = true end
      if bad and #comp > 1 then
        table.sort(comp, function(a, b)
          local la = type(a.left) == "number"
            and a.left or nil
          local lb = type(b.left) == "number"
            and b.left or nil
          if la and lb and la ~= lb then
            return la < lb
          end
          if la and not lb then return true end
          if lb and not la then return false end
          return (a.index or 0) < (b.index or 0)
        end)
        for i, n in ipairs(comp) do
          n.prev = comp[i - 1] and comp[i - 1].id
            or nil
          n.next = comp[i + 1] and comp[i + 1].id
            or nil
        end
      end
    end
  end
  return nodes
end
-- Visible ids of one chain, in order: hiding a middle
-- piece closes the gap in this list.
function D.BarStripVisible(nodes, chain)
  local out = {}
  for _, id in ipairs(chain or {}) do
    local n = BarNode(nodes, id)
    if n and n.shown ~= false then out[#out + 1] = id end
  end
  return out
end
-- Detach a piece: its neighbours link to each other (gap
-- closes), the piece stands loose. Returns true if the
-- piece was in a chain.
function D.BarStripDetach(nodes, id)
  local node = BarNode(nodes, id)
  if not node then return false end
  local was = node.prev ~= nil or node.next ~= nil
  local prev = node.prev and BarNode(nodes, node.prev)
  local nxt = node.next and BarNode(nodes, node.next)
  if prev then prev.next = node.next end
  if nxt then nxt.prev = node.prev end
  node.prev, node.next = nil, nil
  return was
end
-- Insert a piece beside a target: side "RIGHT" seats it
-- on the target's right, "LEFT" on its left, relinking
-- the chain (rearrange / snap-on / slot-back all land
-- here). The piece's old neighbours close their gap.
function D.BarStripInsert(nodes, id, targetId, side)
  if id == targetId then return false end
  local node = BarNode(nodes, id)
  local target = BarNode(nodes, targetId)
  if not node or not target then return false end
  if side ~= "LEFT" and side ~= "RIGHT" then return false end
  D.BarStripDetach(nodes, id)
  if side == "RIGHT" then
    local nxt = target.next and BarNode(nodes, target.next)
    node.prev, node.next = targetId, target.next
    target.next = id
    if nxt then nxt.prev = id end
  else
    local prev = target.prev and BarNode(nodes, target.prev)
    node.next, node.prev = targetId, target.prev
    target.prev = id
    if prev then prev.next = id end
  end
  return true
end
-- Insert a whole chain beside a target (combo attach,
-- Thaxtin live 2026-12-30: IDATA+IGOLD pair would not
-- attach to the main strip -- plain drag of an in-strip
-- piece never evaluated a drop seat, and inserting the
-- grabbed piece alone would tear the pair's order).
-- Side "LEFT" seats the chain before the target,
-- "RIGHT" after it; both chains keep their internal
-- order. The chain must be a whole chain (head prev
-- and tail next nil in the model); a target inside the
-- chain or junk shapes refuse.
-- Copied: IDATA Logic.lua BarStripInsertChain verbatim.
function D.BarStripInsertChain(nodes, chain, targetId,
    side)
  if type(chain) ~= "table" or #chain == 0 then
    return false
  end
  if side ~= "LEFT" and side ~= "RIGHT" then
    return false
  end
  local target = BarNode(nodes, targetId)
  if not target then return false end
  local head = BarNode(nodes, chain[1])
  local tail = BarNode(nodes, chain[#chain])
  if not head or not tail then return false end
  for _, id in ipairs(chain) do
    if id == targetId or not BarNode(nodes, id) then
      return false
    end
  end
  if head.prev ~= nil or tail.next ~= nil then
    return false
  end
  if side == "LEFT" then
    local prev = target.prev
      and BarNode(nodes, target.prev)
    head.prev = target.prev
    if prev then prev.next = chain[1] end
    tail.next = targetId
    target.prev = chain[#chain]
  else
    local nxt = target.next
      and BarNode(nodes, target.next)
    tail.next = target.next
    if nxt then nxt.prev = chain[#chain] end
    head.prev = targetId
    target.next = chain[1]
  end
  return true
end
-- Pre-snap: a new bar seats on the end of the strip --
-- right of the last piece of the longest chain standing
-- (registry order alone when every bar is loose). A bar
-- alone in the registry stays loose at its default spot.
function D.BarStripAppendEnd(nodes, id)
  local node = BarNode(nodes, id)
  if not node or #(nodes or {}) < 2 then return false end
  local best = nil
  for _, chain in ipairs(D.BarStripChains(nodes)) do
    local hasSelf = false
    for _, cid in ipairs(chain) do
      if cid == id then hasSelf = true end
    end
    if not hasSelf
      and (not best or #chain > #best) then
      best = chain
    end
  end
  if not best then return false end
  return D.BarStripInsert(nodes, id, best[#best], "RIGHT")
end
-- Drag state machine (no modifier): plain drag on
-- the head (left end) moves the strip as one any
-- distance; plain drag on a follower under the break
-- distance moves the strip, past it breaks the piece
-- loose to rearrange (dragged back under the rejoin
-- distance it rejoins its slot -- springs back); the
-- drop seats it in the slot chosen, or loose. Loose
-- bar moves alone. Thaxtin simpler ruling 2026-12-30
-- replaced the Alt detach route; tooltip names the
-- head handle so the middle-piece break reads as
-- rearrange, not a broken strip drag.
-- Copied: IDATA Logic.lua BarDragDecision verbatim
-- (Bazooka Bar.OnDragStart vs Plugin.OnDragStart
-- detachPlugin, Bazooka.lua:457/1449/924).
function D.BarDragDecision(distance, broke, inStrip,
    isHead)
  if not inStrip then return "loose" end
  if isHead then return "strip" end
  if type(distance) ~= "number" or distance ~= distance then
    return broke and "break" or "strip"
  end
  if broke then
    return distance <= D.BAR_REJOIN_DIST
      and "rejoin" or "break"
  end
  if distance <= D.BAR_BREAK_DIST then
    return "strip"
  end
  return "break"
end
-- Elected owner (SOP section 28 Option B, Thaxtin
-- 2026-12-30): peer host model without a host addon --
-- Bazooka/Titan have one host frame owning the ordered
-- plugin list and every layout write; here the FIRST
-- bar to register is elected owner and is the sole
-- layout writer, every other bar only registers its
-- entry and requests layout. Election is registry
-- order (load order): deterministic, no negotiation,
-- no heartbeat. Takeover: if the owner entry leaves
-- the registry (addon disabled/removed, frame gone),
-- the next entry in order is owner from that moment;
-- its watcher sees the owner id change and lays out.
-- A hidden owner still owns: management runs on a
-- dedicated frame, never the bar frame itself (a
-- hidden frame's OnUpdate stops). Pure: entries are
-- plain tables, junk in -> nil out.
-- Copied: IDATA Logic.lua BarStripOwnerId/
-- BarIsStripOwner verbatim.
function D.BarStripOwnerId(entries)
  if type(entries) ~= "table" then return nil end
  local first = entries[1]
  if type(first) ~= "table" then return nil end
  if type(first.id) ~= "string" or first.id == "" then
    return nil
  end
  return first.id
end
function D.BarIsStripOwner(entries, id)
  return id ~= nil and D.BarStripOwnerId(entries) == id
end
-- Drop seat by nearest slot edge (Bazooka Plugin
-- getDropPlace shape, research igrow-full-peer-sweep
-- Bazooka.lua:1665: nearest of each piece's left/right
-- edge-centres to the drop centre decides the slot).
-- Edge-distance scoring alone (BestBarSnap) misses a
-- wide piece dropped overlapping narrow pieces -- both
-- its edges land past the catch -- so rearrange drops
-- read finicky. Gate stays ours: vertical alignment
-- within BAR_SNAP_ALIGN and the rect overlapping or
-- within BAR_SNAP_EDGE horizontally, so a far drop
-- never teleports into the strip.
function D.BarStripDropSeat(rect, others)
  if type(rect) ~= "table" then return nil end
  for i = 1, 4 do
    if type(rect[i]) ~= "number" then return nil end
  end
  local cx = (rect[1] + rect[2]) / 2
  local cy = (rect[3] + rect[4]) / 2
  local bestId, bestSide, bestDist = nil, nil, nil
  for _, other in ipairs(others or {}) do
    local o = other.rect
    if type(o) == "table" and type(o[1]) == "number" then
      local crossV = math.min(math.abs(rect[3] - o[3]),
        math.abs(rect[4] - o[4]))
      local nearX = rect[1] <= o[2] + D.BAR_SNAP_EDGE
        and rect[2] >= o[1] - D.BAR_SNAP_EDGE
      if crossV <= D.BAR_SNAP_ALIGN and nearX then
        local midY = (o[3] + o[4]) / 2
        local ld = (cx - o[1]) ^ 2 + (cy - midY) ^ 2
        local rd = (cx - o[2]) ^ 2 + (cy - midY) ^ 2
        local side, dist = "LEFT", ld
        if rd < ld then side, dist = "RIGHT", rd end
        if bestDist == nil or dist < bestDist then
          bestId, bestSide, bestDist =
            other.id, side, dist
        end
      end
    end
  end
  return bestId, bestSide
end
-- Watcher seat gate: seat ourselves only when the
-- neighbour we remember has newly registered (load
-- order), on first run, or when forced (Snap tick on,
-- init, reset). A deliberate detach -- ours or a
-- peer's -- leaves the neighbour standing and known;
-- reseating then is the strip reforming under the
-- player's hand, and every desk copy doing it is the
-- mechanism war that tore the strip live. Titan/
-- Bazooka never reseat: one host owns the bar and a
-- detached plugin stays detached until dropped back.
function D.BarSeatGate(wantPrev, wantNext, known,
    present, force)
  if force then return true end
  known = type(known) == "table" and known or {}
  present = type(present) == "table" and present or {}
  if wantPrev or wantNext then
    local w = wantPrev or wantNext
    return present[w] == true and not known[w]
  end
  for id in pairs(present) do
    if not known[id] then return true end
  end
  return false
end

-- Copied: IDATA Core.lua D.Readable secret-value guard
-- (SaveOwn's BarSavedPoint call reads GetPoint offsets).
local IsSecret = issecretvalue or function() return false end
local CanAccess = canaccessvalue or function() return true end
function D.Readable(v)
  return v ~= nil and not IsSecret(v) and CanAccess(v)
end

-- Saved head/loose point: only a UIParent-relative
-- anchor may be stored raw. A head anchored to a peer
-- (LEFT to prev RIGHT, 0/0 -- layout inherit or a
-- relinked head) stored raw replays against UIParent
-- on reload and the bar jumps to the screen edge,
-- tearing the strip (desk simulation 2026-12-30).
-- Peer-anchored heads save their physical spot as
-- TOPLEFT against UIParent BOTTOMLEFT instead.
-- Copied: none -- new, peer-checked Bazooka
-- detachPlugin (host owns list + neighbours atomically;
-- our per-addon claims need the same atomic save).
-- (IDATA Logic.lua BarSavedPoint, verbatim.)
function D.BarSavedPoint(point, relIsUIParent, relPoint,
    x, y, left, top, scale)
  if relIsUIParent and type(point) == "string"
    and type(relPoint) == "string"
    and type(x) == "number" and x == x
    and type(y) == "number" and y == y then
    return point, relPoint, x, y
  end
  if type(left) == "number" and left == left
    and type(top) == "number" and top == top then
    if type(scale) ~= "number" or scale <= 0 then
      scale = 1
    end
    return "TOPLEFT", "BOTTOMLEFT",
      left / scale, top / scale
  end
  return nil
end

local barFrame, barEntry = nil, nil
local pendingLayout = false
-- Combat-deferred scale (placement sweep 2026-12-30):
-- SetBarScale in combat writes db.barScale and defers
-- the frame write; SaveOwn rewrites db.barScale from
-- the frame, so a logout in combat silently reverted
-- the deferred scale. Track it; SaveOwn preserves it,
-- regen applies and clears it.
local pendingScale = nil
local drag = nil

local function InCombat()
  return InCombatLockdown and InCombatLockdown()
    and true or false
end

-- One registry list under both names, whichever a peer
-- created first; never two lists.
local function Registry()
  local reg = _G.IdealBarStrip or _G.IdealBarRegistry
  if type(reg) ~= "table" then reg = {} end
  _G.IdealBarStrip = reg
  _G.IdealBarRegistry = reg
  -- Peer shape audit (2026-12-30): shipped IDLE/ITIME
  -- entries are { id =, frame = }; a peer entry without
  -- id (name/key only, or bare frame) crashed the watcher
  -- signature concat at Bar.lua:692. Normalize in place:
  -- derive id from name/key/frame name, drop entries with
  -- no frame to drive. Never trust shared-table shape.
  for i = #reg, 1, -1 do
    local e = reg[i]
    if type(e) ~= "table" or not e.frame then
      table.remove(reg, i)
    elseif type(e.id) ~= "string" or e.id == "" then
      local nm = e.name or e.key
        or (e.frame.GetName and e.frame:GetName())
      e.id = (type(nm) == "string" and nm ~= ""
        and nm) or ("BAR" .. i)
    end
  end
  -- One entry per id, newest wins: a peer that
  -- re-registers without removing its stale entry
  -- leaves two frames claiming one slot, and every
  -- chain derivation after that is guesswork.
  local seenId = {}
  for i = #reg, 1, -1 do
    if seenId[reg[i].id] then
      table.remove(reg, i)
    else
      seenId[reg[i].id] = true
    end
  end
  return reg
end
D.BarRegistry = Registry
D.BarRegistry = Registry

local function EntryById(reg, id)
  for _, e in ipairs(reg) do
    if type(e) == "table" and e.id == id then return e end
  end
  return nil
end
-- Snap tick on a peer entry: function on IDATA/IDLE/
-- IMOB/IOPEN entries, BOOLEAN on shipped bars (SOP
-- section 28 registry protocol -- never call it as a
-- function). Guard every shape; unknown means on.
local function EntrySnapOn(e)
  if e.snap == false then return false end
  if type(e.snap) == "function" then
    local ok, v = pcall(e.snap, e)
    if ok then return v ~= false end
  end
  return true
end

-- A duplicate entry sharing a snap-off entry's frame
-- must not become a grab target through the back door.
local function SnapOffFrame(frame)
  for _, e in ipairs(Registry()) do
    if e.frame == frame and not EntrySnapOn(e) then
      return true
    end
  end
  return false
end
local function EntryShown(e)
  if type(e) ~= "table" then return false end
  if type(e.shown) == "function" then
    local ok, v = pcall(e.shown, e)
    if ok then return v ~= false end
  elseif e.shown == false then
    return false
  end
  return e.frame and e.frame.IsShown
    and e.frame:IsShown() and true or false
end

-- Derive chain nodes from the peer stripAnchor shape:
-- frame.stripAnchor = entry (or frame) this bar sits
-- right of, stripSide "RIGHT" (LEFT = sits left of it).
-- Copied: IDLE AnchorToStrip stripAnchor/stripSide
-- write shape; ITIME Surfaces.lua dependent scan
-- accepting stripAnchor as entry or frame.
local function AnchorId(reg, e)
  local f = e.frame
  local a = f and f.stripAnchor
  if type(a) ~= "table" or a == e or a == f then
    return nil
  end
  if a.id and a.id ~= e.id and EntryById(reg, a.id) then
    return a.id
  end
  for _, o in ipairs(reg) do
    if type(o) == "table" and o.frame == a
      and o.id ~= e.id then return o.id end
  end
  return nil
end
local ownPrev, ownNext = nil, nil
local function Nodes(reg)
  local nodes, byId = {}, {}
  for i, e in ipairs(reg) do
    local n = { id = e.id, shown = EntryShown(e),
      index = i }
    -- Physical left, for healing conflicted claims
    -- into the order the player actually sees.
    if e.frame and e.frame.GetLeft then
      local ok, l = pcall(e.frame.GetLeft, e.frame)
      if ok and type(l) == "number" then
        local k = 1
        if e.frame.GetEffectiveScale and UIParent
            and UIParent.GetEffectiveScale then
          local okS, es = pcall(
            e.frame.GetEffectiveScale, e.frame)
          local us = UIParent:GetEffectiveScale()
          if okS and type(es) == "number"
              and type(us) == "number" and us > 0 then
            k = es / us
          end
        end
        n.left = l * k
      end
    end
    nodes[#nodes + 1] = n
    byId[e.id] = n
  end
  for _, e in ipairs(reg) do
    local aid = AnchorId(reg, e)
    if aid and byId[aid] then
      if e.frame.stripSide == "LEFT" then
        byId[e.id].next = aid
        if byId[aid].prev == nil then
          byId[aid].prev = e.id
        end
      else
        byId[e.id].prev = aid
        if byId[aid].next == nil then
          byId[aid].next = e.id
        end
      end
    end
  end
  -- Heal duplicate/contradicting/cycling claims into
  -- one chain in on-screen order; a consistent chain
  -- passes through untouched.
  D.BarStripCanonicalize(nodes)
  -- Snap off = never grabs or is grabbed (SOP section
  -- 28): a snap-off piece still claiming (or claimed
  -- by) a slot leaves the chain model here, its
  -- neighbours linking across it, so no layout or
  -- strip drag can carry it. ApplyNodes then writes
  -- its stripAnchor away for real.
  for _, e in ipairs(reg) do
    if not EntrySnapOn(e) and byId[e.id] then
      D.BarStripDetach(nodes, e.id)
    end
  end
  return nodes
end
-- Write nodes back ONLY as stripAnchor/stripSide and
-- scrub any prev/next a peer (or older IDATA) left on
-- shared entries, so no peer misreads them.
local function ApplyNodes(reg, nodes)
  for _, n in ipairs(nodes) do
    local e = EntryById(reg, n.id)
    if e then
      e.prev, e.next = nil, nil
      if e.frame then
        local prev = n.prev and EntryById(reg, n.prev)
        e.frame.stripAnchor = prev or nil
        e.frame.stripSide = prev and "RIGHT" or nil
      end
      if n.id == "IMOB" then
        ownPrev, ownNext = n.prev, n.next
      end
    end
  end
end
local function RefreshOwnLinks(reg)
  for _, n in ipairs(Nodes(reg)) do
    if n.id == "IMOB" then
      ownPrev, ownNext = n.prev, n.next
    end
  end
  return ownPrev, ownNext
end
local function ChainOf(reg, id)
  local nodes = Nodes(reg)
  for _, chain in ipairs(D.BarStripChains(nodes)) do
    for _, cid in ipairs(chain) do
      if cid == id then return chain, nodes end
    end
  end
  return { id }, nodes
end

local function SaveEntry(e)
  if type(e.save) == "function" then pcall(e.save, e) end
end
local function SaveChain(reg, chain)
  for _, id in ipairs(chain or {}) do
    local e = EntryById(reg, id)
    if e then SaveEntry(e) end
  end
end
-- Atomic arrangement save (Bazooka detachPlugin shape:
-- host removes from its list and relinks neighbours in
-- one call). Our arrangement lives as per-addon saved
-- neighbour claims; saving only the dragged piece left
-- neighbours claiming it, and forced seat at init
-- resurrected the old chain on reload -- strip reforms
-- at the loose piece, or jumps (simulation 2026-12-30).
-- Deliberate player actions only (drop, Snap tick,
-- reset): at init a pending peer's claim must not be
-- cleared before its neighbour registers.
-- (IDATA Bar.lua SaveAll, verbatim; type guard keeps
-- malformed registry entries from erroring the save.)
local function SaveAll(reg)
  for _, e in ipairs(reg or {}) do
    if type(e) == "table" then SaveEntry(e) end
  end
  -- Own entry may carry no save callback peer-side;
  -- ours does, but never rely on registry shape.
  if barEntry and EntryById(reg, "IMOB") == nil then
    SaveEntry(barEntry)
  end
end

-- Frame position helpers in UIParent coordinates.
local function FrameLeftTop(f)
  local l, t = f:GetLeft(), f:GetTop()
  if not l or not t then return nil end
  local k = f:GetEffectiveScale()
    / UIParent:GetEffectiveScale()
  return l * k, t * k
end
local function PlaceAt(f, left, top)
  local scale = f:GetScale() or 1
  if scale <= 0 then scale = 1 end
  f:ClearAllPoints()
  f:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT",
    left / scale, top / scale)
end
-- Seat our bar flush against a target's left edge,
-- tops aligned. A RIGHT seat gets this free from
-- LayoutStrip anchoring; a LEFT-of-head seat makes
-- our bar the head, and the head keeps its spot -- so
-- without this the dropped gap (up to the 24 catch)
-- and vertical offset (up to the 48 align) stayed in
-- the strip for good. Left snap read hard/broken
-- live while right snap seated flush (2026-12-30).
local function PlaceFlushLeftOf(targetEntry, tl, tt)
  if not barFrame or not targetEntry
      or not targetEntry.frame then
    return
  end
  if not tl then
    tl, tt = FrameLeftTop(targetEntry.frame)
  end
  if not tl then return end
  local k = barFrame:GetEffectiveScale()
    / UIParent:GetEffectiveScale()
  PlaceAt(barFrame, tl - barFrame:GetWidth() * k, tt)
end
-- Would anchoring to `frame` cycle? Walk actual
-- GetPoint relatives (peer may anchor opposite our
-- registry chain: IGROW dependent on IMOB while chain
-- IGROW->IMOB, Bar.lua:208 live). Copied: ITIME
-- Surfaces.lua ChainsToUs cycle-walk shape.
local function DependsOn(frame, target)
  -- Every anchor point, not just point 1: a cycle
  -- through a second point errors SetPoint exactly
  -- the same and aborts the layout mid-chain.
  local seen, stack = {}, { frame }
  while #stack > 0 do
    local cur = table.remove(stack)
    if cur == target then return true end
    if cur and cur ~= UIParent and not seen[cur] then
      seen[cur] = true
      local n = 1
      if cur.GetNumPoints then
        local ok, v = pcall(cur.GetNumPoints, cur)
        if ok and type(v) == "number" and v > 0 then
          n = v
        end
      end
      for i = 1, n do
        local _, rel = cur:GetPoint(i)
        if rel then stack[#stack + 1] = rel end
      end
    end
  end
  return false
end
local function PinIfCycle(anchorFrame, frame)
  if anchorFrame and frame
      and DependsOn(anchorFrame, frame) then
    local l, t = FrameLeftTop(anchorFrame)
    if l then
      PlaceAt(anchorFrame, l, t)
      return true
    end
  end
  return false
end
-- Pin a chain's first visible piece at its current
-- spot when its physical anchor is stale: anchored to
-- a peer that is no longer its prev (head piece
-- Dragged loose -- the follower kept its LEFT-to-
-- head anchor and followed the head wherever it went,
-- combo could not separate, Thaxtin live 2026-12-30;
-- IGOLD follower-detach worked because the head
-- springs/pins, head-detach had no pin). LayoutStrip
-- never anchors a chain head, so without this pin the
-- stale anchor survives every layout. The hidden-head
-- inherit anchor (first visible LEFT to the hidden
-- head) is live, not stale: strip drag moves the head
-- and the follower must follow. Acting-bar detach
-- paths call this too, so separation holds even when
-- a peer owner copy lacks the pin.
-- Copied: IDATA Bar.lua PinStaleChainHeads verbatim
-- (itself PinIfCycle/PlaceAt pin shape above).
local function PinStaleChainHeads(reg, nodes)
  for _, chain in ipairs(D.BarStripChains(nodes)) do
    local visible = D.BarStripVisible(nodes, chain)
    local first = visible[1]
      and EntryById(reg, visible[1])
    if first and first.frame
        and first.frame.GetPoint then
      local _, rel = first.frame:GetPoint(1)
      local head = EntryById(reg, chain[1])
      local inherit = first.id ~= chain[1] and head
        and rel == head.frame
      if rel and rel ~= UIParent and not inherit then
        local l, t = FrameLeftTop(first.frame)
        if l then PlaceAt(first.frame, l, t) end
      end
    end
  end
end
-- Layering (SOP section 28): HIGH strata on every bar
-- in the registry, frame level by strip order -- head
-- lowest (BAR_BASE_LEVEL), each follower +1, hidden
-- pieces keep their order slot. The dragged bar raises
-- above the whole strip while dragging; layout during
-- the drag re-applies the raise, drop restores order.
-- A peer bar mid-drag (frame.dragging, the IDLE/IMOB
-- shape) keeps its raise through our layout too.
-- Copied: IMOB Bar.lua ApplyBarLayering (family copy
-- of this construction, layering aligned first there).
local function ApplyBarLayering(reg, nodes)
  reg = reg or Registry()
  nodes = nodes or Nodes(reg)
  for _, chain in ipairs(D.BarStripChains(nodes)) do
    for i, id in ipairs(chain) do
      local e = EntryById(reg, id)
      if e and e.frame then
        if e.frame.SetFrameStrata then
          pcall(e.frame.SetFrameStrata, e.frame, "HIGH")
        end
        if e.frame.SetFrameLevel then
          local level = D.BAR_BASE_LEVEL + i - 1
          if (drag and barFrame and e.frame == barFrame)
              or e.frame.dragging then
            level = D.BAR_BASE_LEVEL + D.BAR_DRAG_RAISE
          end
          pcall(e.frame.SetFrameLevel, e.frame, level)
        end
      end
    end
  end
end
D.ApplyBarLayering = ApplyBarLayering

-- Lay every chain out flush: head keeps its spot, each
-- visible follower anchors LEFT to the previous visible
-- bar's RIGHT (flush seam, no gap). Hidden pieces keep
-- their chain slot; the visible list closes the gap.
-- A hidden head's spot is inherited by the first visible
-- piece so the strip does not jump. Combat defers.
-- OWNER ONLY: non-owner copies delegate, never write.
local function LayoutStrip()
  local reg = Registry()
  if not D.BarIsStripOwner(reg, "IMOB") then
    -- Not the elected owner: never write layout here.
    local ownerId = D.BarStripOwnerId(reg)
    local owner = ownerId and EntryById(reg, ownerId)
    if owner and type(owner.layout) == "function" then
      pcall(owner.layout)
    end
    return
  end
  local nodes = Nodes(reg)
  ApplyBarLayering(reg, nodes)
  if InCombat() then pendingLayout = true return end
  pendingLayout = false
  -- Write the healed chain back before laying out, so
  -- every peer reads the same stripAnchor links this
  -- layout anchors by (a conflicted claim left in a
  -- peer frame re-orphans its piece on the next read).
  ApplyNodes(reg, nodes)
  PinStaleChainHeads(reg, nodes)
  -- Two passes at most: pinning a cycle breaks the
  -- pinned frame's own anchor to its prev, and that
  -- prev was already laid out this pass -- without a
  -- second pass the pinned piece stays torn off the
  -- strip (its stripAnchor never changed, so the
  -- watcher signature never re-runs layout).
  for _ = 1, 2 do
    local pinned = false
    for _, chain in ipairs(D.BarStripChains(nodes)) do
      local visible = D.BarStripVisible(nodes, chain)
      local prevVisible = nil
      for _, id in ipairs(visible) do
        local e = EntryById(reg, id)
        if e and e.frame then
          if prevVisible and prevVisible.frame ~= e.frame then
            if PinIfCycle(prevVisible.frame, e.frame) then
              pinned = true
            end
            e.frame:ClearAllPoints()
            e.frame:SetPoint("LEFT", prevVisible.frame,
              "RIGHT", 0, 0)
          elseif id ~= chain[1] then
            local head = EntryById(reg, chain[1])
            if head and head.frame and head.frame ~= e.frame then
              if PinIfCycle(head.frame, e.frame) then
                pinned = true
              end
              e.frame:ClearAllPoints()
              e.frame:SetPoint("LEFT", head.frame, "LEFT", 0, 0)
            end
          end
          prevVisible = e
        end
      end
    end
    if not pinned then break end
  end
end
-- Sole layout writer enforcement (Option B): a layout
-- call from a non-owner copy delegates to the elected
-- owner's entry.layout and writes nothing itself; a
-- legacy owner without a layout callback lays out
-- from its own watcher on the signature change.
local function OwnerEntry(reg)
  reg = reg or Registry()
  local id = D.BarStripOwnerId(reg)
  return id and EntryById(reg, id) or nil
end
local function IsOwner(reg)
  return D.BarIsStripOwner(reg or Registry(), "IMOB")
end
local function RequestLayout()
  local reg = Registry()
  if IsOwner(reg) then
    LayoutStrip()
    return
  end
  local owner = OwnerEntry(reg)
  if owner and type(owner.layout) == "function" then
    pcall(owner.layout)
  end
  -- Legacy owner: its watcher owns layout; defer.
end
D.LayoutBarStrip = RequestLayout
D.BarStripOwner = function()
  local owner = OwnerEntry()
  return owner and owner.id or nil
end

-- Scale the whole strip together (loose bar alone):
-- every chain piece takes the scale, callbacks persist
-- it in each addon's own SavedVariables.
local function ApplyStripScale(entry, scale)
  scale = D.ClampBarScale(scale)
  local reg = Registry()
  local chain = ChainOf(reg, entry.id)
  for _, id in ipairs(chain) do
    local e = EntryById(reg, id)
    if e and e.frame then
      if type(e.setScale) == "function" then
        pcall(e.setScale, e, scale)
      else
        e.frame:SetScale(scale)
      end
    end
  end
  if not InCombat() then RequestLayout() end
  return scale
end

-- Our own persistence: arrangement + position + scale,
-- across reload. Position saves for a follower too:
-- arrangement alone reseats only while the neighbour
-- stands -- peer addon off / late on reload left the
-- bar at the default spot instead of where it stood
-- (Thaxtin live 2026-12-30). BarSavedPoint turns the
-- peer anchor into the physical spot.
local function SaveOwn()
  if not barEntry then return end
  RefreshOwnLinks(Registry())
  local db = D.DB()
  db.barPrev, db.barNext = ownPrev, ownNext
  db.barLoose = ownPrev == nil
    and ownNext == nil
  if ownPrev or ownNext then
    db.barSlotPrev, db.barSlotNext =
      ownPrev, ownNext
  elseif db.barSnap ~= false then
    -- Deliberately loose with snap on: no old spot to
    -- return to. Snap off keeps the remembered slot.
    db.barSlotPrev, db.barSlotNext = nil, nil
  end
  db.barArranged = true
  db.barScale = pendingScale
    or D.ClampBarScale(barFrame:GetScale())
  -- Physical point saves for a follower too (Thaxtin
  -- live 2026-12-30: follower carried arrangement only,
  -- so a reload with the neighbour absent or late
  -- dropped the bar at the default top spot -- strip
  -- position lost). Guard: only once the frame truly
  -- stands there -- loose/head (UIParent point is the
  -- spot) or follower anchored to its prev by layout.
  -- A follower not yet laid out (legacy owner, seat
  -- pending) keeps its old saved point instead of
  -- overwriting it with the default/stale spot.
  local point, rel, relPoint, x, y =
    barFrame:GetPoint(1)
  if db.barLoose or ownPrev == nil
      or (rel ~= nil and rel ~= UIParent) then
    local left, top = FrameLeftTop(barFrame)
    local p, rp, px, py = D.BarSavedPoint(point,
      rel == UIParent, relPoint,
      D.Readable(x) and x or nil,
      D.Readable(y) and y or nil,
      left, top, barFrame:GetScale())
    if p then
      db.barPoint, db.barRelPoint = p, rp
      db.barX, db.barY = px, py
    end
  end
end

local function RefreshBarText()
  if not barFrame then return end
  -- Same builder as the Titan button (NS.ReadoutText):
  -- label + value concatenated, nothing bar-only added.
  -- Show Label Text off drops the label, exactly as on
  -- Titan; the value always comes from the same builder.
  local db = D.DB()
  local text = "IMOB"
  if NS.ReadoutText then
    local label, value = NS.ReadoutText()
    text = (db.barShowLabel ~= false and (label or "") or "")
      .. (value or "")
  end
  if barFrame.readout:GetText() ~= text then
    barFrame.readout:SetText(text)
  end
  -- Show Icon / Show Colored Text, bar side.
  if barFrame.icon then
    if db.barShowIcon == false then barFrame.icon:Hide()
    else barFrame.icon:Show() end
    barFrame.readout:ClearAllPoints()
    if db.barShowIcon == false then
      barFrame.readout:SetPoint("LEFT", barFrame, "LEFT", 6, 0)
    else
      barFrame.readout:SetPoint("LEFT", barFrame.icon, "RIGHT", 5, 0)
    end
  end
  if db.barShowColored == false then
    barFrame.readout:SetTextColor(1, 1, 1)
  else
    barFrame.readout:SetTextColor(0.92, 0.90, 0.84)
  end
  local w = nil
  local ok, sw = pcall(function()
    return barFrame.readout:GetStringWidth()
  end)
  if ok and type(sw) == "number" then
    w = D.BarWidth(sw, db.barShowIcon)
    -- Red T badge room on test builds (SOP section 27).
    if NS.IsTestBuild and NS.IsTestBuild() then w = w + 14 end
  end
  if w and math.abs((barFrame:GetWidth() or 0) - w) > 0.5 then
    barFrame:SetWidth(w)
    RequestLayout()
  end
end
function D.RefreshBar()
  RefreshBarText()
end

function D.ApplyBarVisibility()
  if not barFrame then return end
  if D.DB().showBar == false then
    barFrame:Hide()
  else
    barFrame:Show()
    RefreshBarText()
  end
  RequestLayout()
end

local function CursorUI()
  local cx, cy = GetCursorPosition()
  local s = UIParent:GetEffectiveScale()
  return cx / s, cy / s
end
local function FrameRect(f)
  local l, b, w, h = f:GetRect()
  if not l then return nil end
  local k = f:GetEffectiveScale()
    / UIParent:GetEffectiveScale()
  return { l * k, (l + w) * k, b * k, (b + h) * k }
end

-- Drag: plain left drag, no modifier (Thaxtin
-- simpler ruling 2026-12-30, Alt route dropped),
-- clicks preserved by the drag-moved guard (IDLE
-- shape). The head (left end) is the strip handle:
-- plain drag moves the strip as one any distance.
-- Plain drag on a follower under the break distance
-- moves the strip; past it the piece breaks loose
-- and follows the cursor, the strip springs back to
-- its seat with the gap closed; dragged back under
-- the rejoin distance it rejoins its slot. On drop a
-- loose/broken piece snaps flush into the slot
-- chosen (rearrange) or stays loose where dropped.
-- Tooltip names both gestures so a middle-piece
-- break reads as rearrange, not a broken strip drag.
-- Copied: IDATA Bar.lua DragStart/DragUpdate verbatim
-- (Bazooka bar-vs-plugin drag split, Bazooka.lua:
-- 457/1449/924).
local function DragStart(self)
  if InCombat() then return end
  -- Lock bar tick (SOP section 28 Option B): locked
  -- bar cannot be dragged or broken loose. Clicks and
  -- menus still work (dragMoved never sets); a plain
  -- drag on another piece still carries the whole
  -- strip, lock is per-piece against its own
  -- drag/break only.
  if D.DB().barLocked == true then return end
  local reg = Registry()
  RefreshOwnLinks(reg)
  local chain = ChainOf(reg, "IMOB")
  local cx, cy = CursorUI()
  local left, top = FrameLeftTop(self)
  local head = EntryById(reg, chain[1])
  local headLeft, headTop = nil, nil
  if head and head.frame then
    headLeft, headTop = FrameLeftTop(head.frame)
  end
  drag = {
    cx = cx, cy = cy, left = left, top = top,
    headLeft = headLeft, headTop = headTop,
    chain = chain, inStrip = #chain > 1
      and D.DB().barSnap ~= false,
    -- Head grab carries the strip whole; follower
    -- grab breaks loose past the break distance.
    isHead = chain[1] == "IMOB",
    prev = ownPrev, next = ownNext,
    broke = false, moved = false,
  }
  self.dragging = true
  -- Dragged bar raises above the strip (SOP section
  -- 28): owner layout applies layering (frame.dragging
  -- raise), requested, never written here if not owner.
  RequestLayout()
end
local function DragUpdate(self)
  if not drag or not self.dragging then return end
  if InCombat() then return end
  local cx, cy = CursorUI()
  local dx, dy = cx - drag.cx, cy - drag.cy
  local dist = math.sqrt(dx * dx + dy * dy)
  if dist > 2 then drag.moved = true end
  local decision = D.BarDragDecision(dist, drag.broke,
    drag.inStrip, drag.isHead)
  local reg = Registry()
  if decision == "strip" then
    local head = EntryById(reg, drag.chain[1])
    if head and head.frame and drag.headLeft then
      PlaceAt(head.frame, drag.headLeft + dx,
        drag.headTop + dy)
      RequestLayout()
    end
  elseif decision == "break" and not drag.broke then
    drag.broke = true
    -- Remaining strip springs back to its pre-drag seat:
    -- restore the head to where the drag started (the
    -- strip had followed the cursor under the break
    -- distance), detach, gap closes in LayoutStrip.
    local nodes = Nodes(reg)
    D.BarStripDetach(nodes, "IMOB")
    ApplyNodes(reg, nodes)
    -- Head-detach pin: remaining piece was anchored to
    -- us; pin it where it stands or it follows us.
    PinStaleChainHeads(reg, nodes)
    local head = EntryById(reg, drag.chain[1])
    if head and head.frame and drag.headLeft
        and drag.chain[1] ~= "IMOB" then
      PlaceAt(head.frame, drag.headLeft, drag.headTop)
    end
    RequestLayout()
    PlaceAt(self, drag.left + dx, drag.top + dy)
  elseif decision == "rejoin" then
    drag.broke = false
    local nodes = Nodes(reg)
    if drag.prev then
      D.BarStripInsert(nodes, "IMOB", drag.prev, "RIGHT")
    elseif drag.next then
      D.BarStripInsert(nodes, "IMOB", drag.next, "LEFT")
    end
    ApplyNodes(reg, nodes)
    local head = EntryById(reg, drag.chain[1])
    if head and head.frame and drag.headLeft then
      PlaceAt(head.frame, drag.headLeft + dx,
        drag.headTop + dy)
    end
    RequestLayout()
  else -- loose / broken piece follows the cursor
    PlaceAt(self, drag.left + dx, drag.top + dy)
  end
end
local function DragStop(self)
  if not drag then return end
  local wasDrag, broke = drag, drag.broke
  drag = nil
  self.dragging = false
  self.dragMoved = wasDrag.moved
  local reg = Registry()
  if InCombat() then
    -- Combat started mid-drag: arrangement/move locked,
    -- restore the seat and chain as they were.
    local nodes = Nodes(reg)
    D.BarStripDetach(nodes, "IMOB")
    if wasDrag.prev then
      D.BarStripInsert(nodes, "IMOB", wasDrag.prev, "RIGHT")
    elseif wasDrag.next then
      D.BarStripInsert(nodes, "IMOB", wasDrag.next, "LEFT")
    end
    ApplyNodes(reg, nodes)
    local head = EntryById(reg, wasDrag.chain[1])
    if head and head.frame and wasDrag.headLeft
      and wasDrag.chain[1] ~= "IMOB" then
      PlaceAt(head.frame, wasDrag.headLeft, wasDrag.headTop)
    elseif wasDrag.left then
      PlaceAt(self, wasDrag.left, wasDrag.top)
    end
    pendingLayout = true
    RequestLayout() -- raise ends with the drag
    return
  end
  if wasDrag.inStrip and not broke then
    -- Combo attach (Thaxtin live 2026-12-30): a plain
    -- drag moves the strip as one, but dropping the
    -- whole combo flush against another strip must
    -- attach it -- this branch used to save and return
    -- without ever evaluating a seat, so a pair could
    -- neither attach to the main strip nor separate
    -- by its head. Seat reads the combo ends: tail
    -- against a target's left, head against a target's
    -- right; the chain inserts whole, order kept.
    -- Head drag only: a follower nudge under the
    -- break distance springs back, never merges.
    -- Copied: IDATA Bar.lua DragStop verbatim.
    if wasDrag.isHead
        and D.DB().barSnap ~= false then
      local chain, nodes0 = ChainOf(reg, "IMOB")
      local inChain = {}
      for _, id in ipairs(chain) do inChain[id] = true end
      local others = {}
      for _, e in ipairs(reg) do
        if not inChain[e.id] and EntryShown(e)
          and e.frame and EntrySnapOn(e)
          and not SnapOffFrame(e.frame) then
          local r = FrameRect(e.frame)
          if r then
            others[#others + 1] = { id = e.id, rect = r }
          end
        end
      end
      local visible = D.BarStripVisible(nodes0, chain)
      local headE = visible[1]
        and EntryById(reg, visible[1])
      local tailE = visible[#visible]
        and EntryById(reg, visible[#visible])
      local targetId, side = nil, nil
      if tailE and tailE.frame then
        local id, sd = D.BarStripDropSeat(
          FrameRect(tailE.frame), others)
        if id and sd == "LEFT" then
          targetId, side = id, sd
        end
      end
      if not targetId and headE and headE.frame then
        local id, sd = D.BarStripDropSeat(
          FrameRect(headE.frame), others)
        if id and sd == "RIGHT" then
          targetId, side = id, sd
        end
      end
      if targetId then
        local targetEntry = EntryById(reg, targetId)
        local targetLeft, targetTop = nil, nil
        if targetEntry and targetEntry.frame then
          targetLeft, targetTop =
            FrameLeftTop(targetEntry.frame)
        end
        local tChain = ChainOf(reg, targetId)
        local tHead = EntryById(reg, tChain[1])
        local targetScale = tHead and tHead.frame
          and tHead.frame:GetScale() or nil
        local nodes = Nodes(reg)
        if D.BarStripInsertChain(nodes, chain,
            targetId, side) then
          ApplyNodes(reg, nodes)
          if targetScale then
            ApplyStripScale(barEntry, targetScale)
          end
          if side == "LEFT" and targetLeft then
            local width = 0
            for _, id in ipairs(visible) do
              local e = EntryById(reg, id)
              if e and e.frame then
                width = width + e.frame:GetWidth()
                  * e.frame:GetEffectiveScale()
                  / UIParent:GetEffectiveScale()
              end
            end
            local chainHead = EntryById(reg, chain[1])
            if chainHead and chainHead.frame then
              PlaceAt(chainHead.frame,
                targetLeft - width, targetTop)
            end
          end
          RequestLayout()
          SaveAll(reg)
          return
        end
      end
    end
    -- Strip moved as one: every piece saves its part.
    RequestLayout()
    SaveAll(reg)
    return
  end
  -- Loose or broken piece dropped: snap flush to the
  -- nearest strip side in catch range, else stay loose.
  local rect = FrameRect(self)
  local others = {}
  for _, e in ipairs(reg) do
    if e.id ~= "IMOB" and EntryShown(e) and e.frame
      and EntrySnapOn(e) and not SnapOffFrame(e.frame) then
      local r = FrameRect(e.frame)
      if r then others[#others + 1] = { id = e.id, rect = r } end
    end
  end
  local targetId, side = nil, nil
  if rect and D.DB().barSnap ~= false then
    targetId, side = D.BarStripDropSeat(rect, others)
  end
  local nodes = Nodes(reg)
  local targetEntry = targetId
    and EntryById(reg, targetId) or nil
  -- Joining a strip adopts its scale (whole strip one
  -- scale): read the target's scale BEFORE inserting,
  -- because a LEFT seat makes our bar the head and
  -- head-scale-as-truth would then push our scale
  -- onto the strip instead of adopting theirs.
  local targetScale = targetEntry and targetEntry.frame
    and targetEntry.frame:GetScale() or nil
  -- Same pre-read for the flush seat (ITIME Surfaces.lua
  -- DragStop, desk catch 2026-12-30): ApplyStripScale
  -- below lays the strip out, anchoring the target
  -- flush to our dropped spot; flushing against the
  -- target AFTER that reads its moved edge and puts us
  -- back exactly where we dropped -- gap and vertical
  -- offset intact, strip shifted to the piece instead
  -- of the piece snapping to the strip. A RIGHT seat
  -- never showed it: layout anchors us flush to the
  -- unmoved target. Left attach read broken live
  -- while right attach worked (Thaxtin 2026-12-30).
  -- Copied: IDATA Bar.lua DragStop verbatim.
  local targetLeft, targetTop = nil, nil
  if targetEntry and targetEntry.frame then
    targetLeft, targetTop =
      FrameLeftTop(targetEntry.frame)
  end
  if targetId and D.BarStripInsert(nodes, "IMOB",
      targetId, side) then
    ApplyNodes(reg, nodes)
    local chain = ChainOf(reg, "IMOB")
    if targetScale then
      ApplyStripScale(barEntry, targetScale)
    end
    if side == "LEFT" then
      PlaceFlushLeftOf(targetEntry,
        targetLeft, targetTop)
    end
    RequestLayout()
  else
    D.BarStripDetach(nodes, "IMOB")
    ApplyNodes(reg, nodes)
    PinStaleChainHeads(reg, nodes)
    RequestLayout()
  end
  -- Atomic: neighbours' saved claims update with ours,
  -- or reload resurrects the pre-drop chain.
  SaveAll(reg)
end

-- First placement: saved spot, else default top centre
-- below a Titan top bar (IDLE default); arrangement
-- restore / pre-snap then decides the final seat.
local function PlaceOwn()
  local db = D.DB()
  barFrame:ClearAllPoints()
  if db.barPoint and db.barX then
    barFrame:SetPoint(db.barPoint, UIParent,
      db.barRelPoint, db.barX, db.barY)
  else
    barFrame:SetPoint("TOP", UIParent, "TOP", 0, -28)
  end
end

-- Pre-snap onto the end of the longest snap-on strip:
-- a snap-off bar is never grabbed, so chains touching
-- one are not eligible seats (bench catch 1.1.7).
local function TryAppendEnd(reg, nodes)
  local eligible = {}
  for _, n in ipairs(nodes) do
    local e = EntryById(reg, n.id)
    if n.id == "IMOB" or (EntrySnapOn(e)
      and not SnapOffFrame(e.frame)) then
      eligible[#eligible + 1] = { id = n.id,
        shown = n.shown, prev = n.prev, next = n.next }
    end
  end
  -- Links into excluded bars dangle; chains cope.
  if not D.BarStripAppendEnd(eligible, "IMOB") then
    return false
  end
  local target = nil
  for _, n in ipairs(eligible) do
    if n.id == "IMOB" then target = n.prev end
  end
  if not target then return false end
  return D.BarStripInsert(nodes, "IMOB", target, "RIGHT")
end

-- Seat ourselves from saved arrangement, or pre-snap
-- onto the strip end on first run. Neighbours not yet
-- registered (load order) are picked up by the watcher.
-- `gate` is true (forced: init, Snap tick on, reset)
-- or the watcher's known-id set: the watcher seats us
-- only when our remembered neighbour newly registers.
-- Ungated, every signature change reseated a piece a
-- peer had just deliberately detached -- the strip
-- reformed under the player's hand within a watcher
-- tick, and seven desk copies doing it tore the strip
-- apart live (mechanism audit 2026-12-30).
local function SeatOwn(gate)
  local reg0 = Registry()
  RefreshOwnLinks(reg0)
  local db = D.DB()
  -- Seated means the saved prev claim is satisfied
  -- (placement sweep 2026-12-30): a middle piece whose
  -- next neighbour registered first carries ownNext
  -- only, and the old early return left it unanchored
  -- at its saved spot forever, prev never seated.
  if (ownPrev or ownNext)
      and not (db.barPrev and ownPrev ~= db.barPrev) then
    return true
  end
  if db.barSnap == false then return true end -- never joins
  local reg = Registry()
  local nodes = Nodes(reg)
  local wantPrev = db.barPrev or db.barSlotPrev
  local wantNext = db.barNext or db.barSlotNext
  if gate ~= true then
    local present = {}
    for _, e in ipairs(reg) do present[e.id] = true end
    if not D.BarSeatGate(wantPrev, wantNext,
        type(gate) == "table" and gate or {}, present,
        false) then
      -- Neighbour standing and known: the detach was
      -- deliberate, stay loose. Neighbour absent: still
      -- pending its registration.
      if (wantPrev and present[wantPrev])
        or (wantNext and present[wantNext])
        or not (wantPrev or wantNext) then
        return true
      end
      return false
    end
  end
  if (db.barArranged and not db.barLoose)
    or wantPrev or wantNext then
    if wantPrev and EntryById(reg, wantPrev)
      and EntrySnapOn(EntryById(reg, wantPrev)) then
      -- Follower restore: layout anchors us flush to
      -- prev; strip scale is the head's, adopt it
      -- instead of pushing our saved scale strip-wide.
      -- Copied: IDATA Bar.lua SeatOwn verbatim.
      local chain0 = ChainOf(reg, wantPrev)
      local head0 = EntryById(reg, chain0[1])
      local headScale = head0 and head0.frame
        and head0.frame:GetScale() or nil
      -- Middle restore (placement sweep 2026-12-30):
      -- insert detaches first, orphaning a next claim
      -- already standing (next neighbour registered
      -- first). Preserve it across the prev seat.
      local keepNext = ownNext or db.barNext
      D.BarStripInsert(nodes, "IMOB", wantPrev, "RIGHT")
      if keepNext and keepNext ~= wantPrev then
        local me, nxt = nil, nil
        for _, n in ipairs(nodes) do
          if n.id == "IMOB" then me = n end
          if n.id == keepNext then nxt = n end
        end
        if me and nxt and not me.next and not nxt.prev then
          me.next, nxt.prev = keepNext, "IMOB"
        end
      end
      ApplyNodes(reg, nodes)
      if headScale then
        ApplyStripScale(barEntry, headScale)
      end
      RequestLayout()
      SaveOwn()
      return true
    elseif wantNext and EntryById(reg, wantNext)
      and EntrySnapOn(EntryById(reg, wantNext)) then
      local nextEntry = EntryById(reg, wantNext)
      local nextScale = nextEntry.frame
        and nextEntry.frame:GetScale() or nil
      D.BarStripInsert(nodes, "IMOB", wantNext, "LEFT")
      ApplyNodes(reg, nodes)
      if db.barLoose or not db.barPoint then
        -- Rejoining a standing strip (Snap back on) or
        -- no saved spot: flush against the neighbour,
        -- never drag the standing strip to our spot.
        PlaceFlushLeftOf(nextEntry)
      end
      -- Reload head restore (barLoose false, saved
      -- point standing): PlaceOwn already put us at
      -- the strip's saved spot -- keep it. Flush-left
      -- here seated us against the follower's stale
      -- pre-seat spot when the follower registered
      -- first, jumping the strip and overwriting the
      -- saved point with the jumped spot (placement
      -- audit 2026-12-30). Layout pulls the follower
      -- flush to us instead.
      -- Copied: IDATA Bar.lua SeatOwn verbatim.
      if nextScale and db.barLoose then
        ApplyStripScale(barEntry, nextScale)
      end
      RequestLayout()
      SaveOwn()
      return true
    elseif wantPrev or wantNext then
      -- Old spot remembered but neighbour not standing:
      -- watcher seats us when it registers; if a strip
      -- stands without it, the end is the fallback only
      -- on the Snap tick turning back on (SetBarSnap).
      return false
    end
  elseif not db.barArranged then
    if TryAppendEnd(reg, nodes) then
      ApplyNodes(reg, nodes)
      local chain = ChainOf(reg, "IMOB")
      local head = EntryById(reg, chain[1])
      if head and head.frame then
        ApplyStripScale(barEntry, head.frame:GetScale())
      end
      RequestLayout()
      SaveChain(reg, chain)
      SaveOwn()
      return true
    end
    return false -- alone for now; a later bar joins us,
    -- or the watcher seats us when a strip appears
  end
  return true -- deliberately loose
end

-- Right-click menu mirrors the Titan button's menu
-- (SOP section 28, Thaxtin 2026-12-30): title, the
-- core's shared options entries (share/database/
-- compact/skinnable/tameable + Show bar + Snap +
-- Lock bar, same
-- words/order as Titan), then Titan's standard display
-- block -- separator, Show Icon, Show Label Text, Show
-- Colored Text, Hide -- except Titan-only placement
-- (Display on Right Side / Display in Centre), which a
-- free bar has no use for. Hide unticks Show bar.
local function ToggleBarMenu()
  -- SOP default stock dropdown tick lines (core
  -- ToggleMenu, IDATA Broker copy).
  if NS.ToggleMenu then
    NS.ToggleMenu(function()
      if NS.FlipShowBar then NS.FlipShowBar() end
    end, barFrame)
  end
end

NS.RefreshBarText = RefreshBarText
function D.InitBar()
  if barFrame then
    D.ApplyBarVisibility()
    return
  end
  local db = D.NormalizeBarState(D.DB())
  barFrame = CreateFrame("Button", "IdealMonsterObservationBankBar",
    UIParent, "BackdropTemplate")
  barFrame:SetSize(220, D.BAR_H)
  barFrame:SetFrameStrata("HIGH") -- SOP section 28 layering
  barFrame:SetFrameLevel(D.BAR_BASE_LEVEL)
  barFrame:SetClampedToScreen(true)
  barFrame:SetMovable(true)
  barFrame:EnableMouse(true)
  barFrame:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  barFrame:RegisterForDrag("LeftButton")
  barFrame:SetBackdrop({
    bgFile = "Interface\\Buttons\\WHITE8X8",
    edgeFile = "Interface\\Buttons\\WHITE8X8",
    edgeSize = 1,
  })
  barFrame:SetBackdropColor(0.23, 0.06, 0.05, 1)
  barFrame:SetBackdropBorderColor(0.85, 0.65, 0.25, 1)

  local icon = barFrame:CreateTexture(nil, "ARTWORK")
  icon:SetSize(16, 16)
  icon:SetPoint("LEFT", 6, 0)
  icon:SetTexture(NS.SPYGLASS)
  icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  local readout = barFrame:CreateFontString(nil,
    "OVERLAY", "GameFontNormal")
  readout:SetPoint("LEFT", icon, "RIGHT", 5, 0)
  readout:SetJustifyH("LEFT")
  readout:SetTextColor(0.92, 0.90, 0.84)
  barFrame.readout = readout
  barFrame.icon = icon
  local hi = barFrame:CreateTexture()
  hi:SetAllPoints(barFrame)
  hi:SetColorTexture(1, 0.85, 0.4, 0.16)
  barFrame:SetHighlightTexture(hi)
  local pu = barFrame:CreateTexture()
  pu:SetAllPoints(barFrame)
  pu:SetColorTexture(0, 0, 0, 0.28)
  barFrame:SetPushedTexture(pu)
  -- (SOP section 27) Red T badge on the bar too, T
  -- staging identity only. Copied: minimap badge shape
  -- in the core file.
  if NS.IsTestBuild and NS.IsTestBuild() then
    local badge = barFrame:CreateFontString(nil,
      "OVERLAY", "GameFontNormal")
    badge:SetPoint("RIGHT", barFrame, "RIGHT", -3, 0)
    badge:SetText("|cffff0000T|r")
  end

  barFrame:SetScript("OnDragStart", DragStart)
  barFrame:SetScript("OnDragStop", DragStop)
  barFrame:SetScript("OnClick", function(self, button)
    if self.dragMoved then self.dragMoved = false return end
    if button == "RightButton" then
      if NS.HideHoverTooltips then NS.HideHoverTooltips()
      else GameTooltip:Hide() end
      ToggleBarMenu()
    elseif NS.TogglePanel then
      NS.TogglePanel()
    end
  end)
  -- Hover tooltip: same shared info lines as
  -- minimap/Titan; click hints IGROW correct form
  -- verbatim (Thaxtin 2026-12-30): bar toggle /
  -- hold-drag / Options / Drag left end / Drag a bar
  -- away -- bar only, minimap standard three, Titan
  -- toggle/Options. Stay-hover copied IDATA.
  NS.HoverTooltip(barFrame, "ANCHOR_CURSOR",
    function(tooltip)
      tooltip:AddLine("IMOB " .. (NS.GetVersion() or ""),
        1, 0.82, 0)
      for _, ln in ipairs(NS.TooltipInfoLines()) do
        tooltip:AddLine(ln, 1, 1, 1, true)
      end
      tooltip:AddLine(" ", 1, 1, 1, true)
      local click = NS.TipClick or "|cffb3b3b3"
      tooltip:AddLine(click .. "Left click: toggle panel|r",
        1, 1, 1, true)
      tooltip:AddLine(click
        .. "Left click and hold: drag|r", 1, 1, 1, true)
      tooltip:AddLine(click .. "Right click: Options|r",
        1, 1, 1, true)
      tooltip:AddLine(click
        .. "Drag left end: move strip|r", 1, 1, 1, true)
      tooltip:AddLine(click
        .. "Drag a bar away: break loose|r", 1, 1, 1, true)
    end)

  -- Sign into the shared registry (replace a stale own
  -- entry if one somehow stands).
  local reg = Registry()
  for i = #reg, 1, -1 do
    if type(reg[i]) == "table"
      and reg[i].id == "IMOB" then table.remove(reg, i) end
  end
  ownPrev, ownNext = nil, nil
  barEntry = {
    id = "IMOB", frame = barFrame,
    shown = function() return D.DB().showBar ~= false end,
    snap = function() return D.DB().barSnap ~= false end,
    save = function() SaveOwn() end,
    setScale = function(_, scale)
      barFrame:SetScale(D.ClampBarScale(scale))
      D.DB().barScale = D.ClampBarScale(scale)
    end,
    -- Option B callbacks: the elected owner seats
    -- pending pieces and is called for every layout.
    seat = function(gate) return SeatOwn(gate) end,
    layout = function() LayoutStrip() end,
  }
  reg[#reg + 1] = barEntry

  barFrame:SetScale(D.ClampBarScale(db.barScale))
  PlaceOwn()
  if db.barSnap == false then
    local nodes = Nodes(reg)
    D.BarStripDetach(nodes, "IMOB")
    ApplyNodes(reg, nodes)
  end
  RefreshBarText()
  D.ApplyBarVisibility()
  SeatOwn(true)
  -- Saved scale applies strip-wide once seated.
  if ownPrev == nil then
    ApplyStripScale(barEntry, D.DB().barScale)
  end
  RequestLayout()

  -- Watcher: readout stays live; registry changes
  -- (a peer bar registering, hiding, reshowing, scale
  -- drift) re-lay the strip -- gap closes, reshow slots
  -- back, pending neighbours seat, one scale strip-wide.
  local ev = CreateFrame("Frame")
  ev:RegisterEvent("PLAYER_REGEN_ENABLED")
  ev:RegisterEvent("PLAYER_LOGOUT")
  ev:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_LOGOUT" then
      -- Placement final word (Thaxtin live 2026-12-30,
      -- placement still lost): every other save rides a
      -- deliberate action -- drop, seat, snap, scale.
      -- A strip moved by a PEER head drag, a width
      -- change, or a watcher scale heal moves this bar
      -- with no IMOB save, so reload restored the stale
      -- point/scale. Save where we actually stand at
      -- logout, whatever moved us. SaveOwn's follower
      -- guard keeps the old point if layout never
      -- anchored us.
      SaveOwn()
    elseif event == "PLAYER_REGEN_ENABLED" then
      if pendingLayout then
        pendingLayout = false
        -- Capture scale first: ApplyBarSnap's SaveOwn
        -- rewrites barScale from the frame (bench catch).
        local scale = pendingScale or D.DB().barScale
        pendingScale = nil
        D.ApplyBarSnap()
        ApplyStripScale(barEntry, scale)
        RequestLayout()
      end
    end
  end)
  -- Manager watcher (Option B): runs on the dedicated
  -- event frame, never the bar frame -- a hidden bar's
  -- OnUpdate stops, and a hidden owner still owns.
  -- Only the elected owner manages: on a registry
  -- signature change it seats pending pieces (each
  -- entry's seat callback, gate = ids known before the
  -- change), settles scale drift head-wins per chain,
  -- and lays out once. Non-owners only track the
  -- signature/owner so takeover is instant: owner
  -- entry leaves -> next in order manages from that
  -- tick. Watcher never re-seats/re-lays mid-drag --
  -- ours or a peer's (frame.dragging, IDLE/IMOB shape):
  -- a signature change during a drag fights the
  -- cursor; it runs next tick after drop (lastSig and
  -- knownIds untouched while any piece is dragged).
  local acc, lastSig, knownIds = 0, nil, {}
  local lastOwner = D.BarStripOwnerId(Registry())
  local function ManageStrip(r, gate)
    for _, e in ipairs(r) do
      if type(e.seat) == "function" then
        pcall(e.seat, gate)
      elseif e.id == "IMOB" then
        SeatOwn(gate)
      end
      -- Legacy entry without seat: seats itself from
      -- its own watcher (transition only).
    end
    -- One scale strip-wide: head scale wins drift.
    local nodes = Nodes(r)
    for _, chain in ipairs(D.BarStripChains(nodes)) do
      if #chain > 1 then
        local head = EntryById(r, chain[1])
        if head and head.frame then
          local hs = head.frame:GetScale()
          for _, id in ipairs(chain) do
            local e = EntryById(r, id)
            if e and e.frame and math.abs(
                e.frame:GetScale() - hs) > 0.001 then
              ApplyStripScale(head, hs)
              -- Persist the healed scale: a follower
              -- that seated against a head whose saved
              -- scale had not landed yet adopted (and
              -- saved) the stale scale; the drift heal
              -- fixed the frame but not the record, so
              -- every reload re-lost it.
              SaveAll(r)
              break
            end
          end
        end
      end
    end
    LayoutStrip()
  end
  barFrame:SetScript("OnUpdate", function(self)
    if self.dragging then DragUpdate(self) end
  end)
  ev:SetScript("OnUpdate", function(_, elapsed)
    if barFrame.dragging then return end
    acc = acc + (elapsed or 0)
    if acc < 0.25 then return end
    acc = 0
    RefreshBarText()
    local r = Registry()
    for _, e in ipairs(r) do
      if e.frame and e.frame.dragging then return end
    end
    local parts = {}
    for _, e in ipairs(r) do
      parts[#parts + 1] = tostring(e.id)
        .. (EntryShown(e) and ":1" or ":0")
        .. ":" .. tostring(e.frame
          and type(e.frame.stripAnchor) == "table"
          and e.frame.stripAnchor.id or nil)
        .. ":" .. tostring(e.frame
          and e.frame.stripSide or nil)
        .. ":" .. (EntrySnapOn(e) and "1" or "0")
        .. ":" .. string.format("%.3f",
          e.frame and e.frame:GetScale() or 1)
    end
    local sig = table.concat(parts, "|")
    local owner = D.BarStripOwnerId(r)
    if sig ~= lastSig or owner ~= lastOwner then
      -- First tick manages too, gate empty (every
      -- neighbour newly registered): peers register in
      -- the PLAYER_LOGIN burst before any watcher tick,
      -- so a baseline-only first tick swallowed a late
      -- neighbour's registration and a pending follower
      -- never seated -- position lost on reload
      -- (Thaxtin live 2026-12-30). Saved arrangement is
      -- truth at login; a deliberate detach saves loose
      -- before this tick can reseat it.
      -- Combat: do not consume the signature/known set.
      -- A neighbour registering (or owner changing)
      -- during combat was swallowed for good, pending
      -- saved seat never retried after regen --
      -- placement lost. Next tick after combat retries
      -- with the same gate.
      if InCombat() then return end
      local gate = lastSig == nil and {} or knownIds
      lastSig, lastOwner = sig, owner
      if owner == "IMOB" then
        ManageStrip(r, gate)
      else
        -- Non-owner: seat only our own pending saved
        -- claim; layout stays the owner's write,
        -- pre-snap stays the owner's call. Copied:
        -- IDATA Bar.lua watcher non-owner branch
        -- verbatim. Without it a legacy owner (no
        -- seat/layout callbacks, e.g. shipped IDLE
        -- id+frame entry registered first) never
        -- calls our seat callback, and a neighbour
        -- registering after our init left the saved
        -- follower unseated for good -- placement
        -- lost live (re-investigation 2026-12-30;
        -- bench legacy-owner case).
        local db = D.DB()
        if db.barPrev or db.barNext
            or db.barSlotPrev or db.barSlotNext then
          SeatOwn(gate)
        end
      end
      knownIds = {}
      for _, e in ipairs(r) do knownIds[e.id] = true end
    end
  end)
end

-- Snap tick (Thaxtin amendment): OFF detaches the bar
-- (strip closes the gap), it drags loose alone and never
-- snaps; the old slot is remembered. ON re-snaps into
-- the old spot when its neighbour stands, else onto the
-- strip end. Combat defers the rearrangement.
function D.ApplyBarSnap()
  if not barEntry then return end
  if InCombat() then pendingLayout = true return end
  local db = D.DB()
  local reg = Registry()
  if db.barSnap == false then
    RefreshOwnLinks(reg)
    if ownPrev or ownNext then
      db.barSlotPrev, db.barSlotNext =
        ownPrev, ownNext
    end
    local nodes = Nodes(reg)
    D.BarStripDetach(nodes, "IMOB")
    ApplyNodes(reg, nodes)
    PinStaleChainHeads(reg, nodes)
    RequestLayout()
    SaveAll(reg)
  else
    if not SeatOwn(true) then
      -- Old neighbour absent: strip end fallback.
      local nodes = Nodes(reg)
      if TryAppendEnd(reg, nodes) then
        ApplyNodes(reg, nodes)
        local chain = ChainOf(reg, "IMOB")
        local head = EntryById(reg, chain[1])
        if head and head.frame then
          ApplyStripScale(barEntry, head.frame:GetScale())
        end
        RequestLayout()
      end
    end
    SaveAll(reg)
  end
end

-- Scale entry point (panel slider): whole strip when
-- snapped, alone when loose; combat locked.
function D.SetBarScale(scale)
  scale = D.ClampBarScale(scale)
  D.DB().barScale = scale
  if barEntry and InCombat() then
    pendingLayout = true
    pendingScale = scale
  elseif barEntry then
    pendingScale = nil
    ApplyStripScale(barEntry, scale)
    local reg = Registry()
    SaveChain(reg, ChainOf(reg, "IMOB"))
    SaveOwn()
  end
  if D.RefreshPanel then D.RefreshPanel() end
end


-- Publish to the core (panel ticks, menus, login).
NS.InitBar = D.InitBar
NS.ApplyBarVisibility = D.ApplyBarVisibility
NS.ApplyBarSnap = D.ApplyBarSnap
NS.SetBarScale = D.SetBarScale
NS.RefreshBar = D.RefreshBar
NS.BarLogic = D
