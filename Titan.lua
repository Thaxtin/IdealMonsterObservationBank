-- Ideal Monster Observation Bank — Titan Panel plugin
-- (optional): the IMOB bank at a glance on the Titan bar,
-- on the family's proven pattern. Spyglass icon plus the
-- banked-mob count; its tooltip carries the same stats as
-- the minimap hover, session lines included; click opens
-- the options panel. It exists only when Titan Panel is
-- installed: Ideal Monster Observation Bank never requires
-- Titan, and every Titan-facing call is pcall-guarded so a
-- Titan problem can never break the addon. Nothing is
-- stored in Titan's saved variables beyond Titan's own
-- display toggles for the button.
--
-- This file is the addon's Titan/LDB surface, separated
-- from the core by family rule (2026-12-15): it lives in
-- the same addon folder, loads from the same .toc, and is
-- NOT a load-on-demand companion — the addon is still one
-- line in the AddOns list. The file reads no game state of
-- its own: text, tooltip and clicks pull from the core
-- functions published on the namespace table below.

local NS = IdealMonsterObservationBankNS
if not NS then return end

local TITAN_ID = "IdealMonsterObservationBank"
local titanButton = nil

local function TitanButtonText()
  local mobs = NS.StatsLines()
  return "IMOB: ", string.format("%d mobs banked", mobs)
end

local function TitanTooltipText()
  local mobs, zones = NS.StatsLines()
  local banked, received = NS.SessionStats()
  local stats = NS.GetDB().stats
  local lines = {
    string.format("IMOB bank: %d mobs banked · %d zones covered", mobs, zones),
    string.format("This session: you banked %d · received %d from sharing", banked, received),
    string.format("All time: %d deposits made · %d received", stats.deposited, stats.received),
    " ",
    "Click: open the Ideal Monster Observation Bank panel",
    "Right-click: Titan button options",
  }
  return table.concat(lines, "\n")
end

function NS.RefreshTitan()
  if titanButton and type(TitanPanelButton_UpdateButton) == "function" then
    pcall(TitanPanelButton_UpdateButton, TITAN_ID)
  end
end

-- The family category (0.2.17; rule filed 2026-12-19, proven on
-- IGOLD 0.3.3/0.3.8): every Ideal plugin lives under a custom Titan
-- category named "Ideal". Two INDEPENDENT guarded inserts, each
-- insert-only-if-absent, never coupled to one guard — the pilot's
-- first failure was a coupled guard reading the display list as a
-- bare global (it is a field of Titan's AceLocale locale table).
-- Mirrors IGOLD's shipped EnsureIdealCategory.
local function EnsureIdealCategory()
  -- (a) The internal category list: a plain Titan global.
  local cats = TITAN_PANEL_BUTTONS_PLUGIN_CATEGORY
  if type(cats) == "table" then
    local present = false
    for _, c in ipairs(cats) do
      if c == "Ideal" then present = true break end
    end
    if not present then table.insert(cats, "Ideal") end
  end
  -- (b) The display list: a field of Titan's AceLocale locale
  -- table, reached by Titan's documented route. LibStub on this
  -- client is a callable table, so the lookup goes through pcall;
  -- silent (true) so a missing AceLocale yields nil, not an error.
  -- NB: _G.TITAN_ID is Titan Panel's own global — this file's local
  -- TITAN_ID is IMOB's plugin id and must never be passed here.
  if LibStub then
    local ok, AceLocale = pcall(LibStub, "AceLocale-3.0", true)
    if ok and AceLocale and type(AceLocale.GetLocale) == "function" then
      local okLocale, locale = pcall(AceLocale.GetLocale, AceLocale,
        _G.TITAN_ID or "Titan", true)
      if okLocale and type(locale) == "table" then
        local menu = locale["TITAN_PANEL_MENU_CATEGORIES"]
        if type(menu) == "table" then
          local present = false
          for _, c in ipairs(menu) do
            if c == "Ideal" then present = true break end
          end
          if not present then table.insert(menu, "Ideal") end
        end
      end
    end
  end
end

-- The right-click menu (0.2.20; family brief, HQ 2026-12-19):
-- Titan's menu build looks for registry.menuContextFunction, then
-- registry.menuTextFunction, then a global Prepare function —
-- IMOB had none of the three, so right-click silently opened
-- nothing (Thaxtin confirmed the failure live on the family's
-- buttons). This prepare builds the menu from Titan's own helper
-- kit, each call guarded on its own; the open-panel command calls
-- the same NS.TogglePanel the left-click calls.
local function TitanPrepareMenu()
  if type(TitanPanelRightClickMenu_AddTitle) == "function" then
    TitanPanelRightClickMenu_AddTitle("Ideal Monster Observation Bank")
  end
  if type(TitanPanelRightClickMenu_AddCommand) == "function" then
    TitanPanelRightClickMenu_AddCommand("Open the bank panel", "open", function()
      NS.TogglePanel()
    end)
  end
  if type(TitanPanelRightClickMenu_AddControlVars) == "function" then
    -- Titan's standard block (0.2.30, Thaxtin's direction: the
    -- right-click should mimic Titan's normal right-click, with
    -- the addon's own entries riding on top). AddControlVars
    -- builds it from this registry's controlVariables exactly as
    -- Titan's own plugins present it: separator, Show Icon,
    -- Show Label Text, Show Plugin Text, Display on Right Side,
    -- spacer, Hide. Read at Titan's source (TitanMenu.lua:367).
    TitanPanelRightClickMenu_AddControlVars(TITAN_ID)
  elseif type(TitanPanelRightClickMenu_AddToggleRightSide) == "function" then
    -- Older-Titan fallback: the short 0.2.20 menu.
    if type(TitanPanelRightClickMenu_AddSeparator) == "function" then
      TitanPanelRightClickMenu_AddSeparator()
    end
    TitanPanelRightClickMenu_AddToggleRightSide(TITAN_ID)
    if type(TitanPanelRightClickMenu_AddCommand) == "function" then
      -- Hide rides AddCommand's string route: Titan resolves the
      -- named global and calls it with the value — the plugin id.
      TitanPanelRightClickMenu_AddCommand(HIDE or "Hide", TITAN_ID,
        "TitanPanelRightClickMenu_Hide")
    end
  end
end

local function CreateTitanButton()
  if titanButton then return end
  if type(TitanPanelButton_UpdateButton) ~= "function" then return end
  EnsureIdealCategory()
  local ok = pcall(function()
    local f = CreateFrame("Frame", nil, UIParent)
    local btn = CreateFrame("Button", "TitanPanel" .. TITAN_ID .. "Button", f, "TitanPanelComboTemplate")
    btn:SetFrameStrata("FULLSCREEN")
    btn.registry = {
      id = TITAN_ID,
      category = "Ideal",
      version = NS.GetVersion(),
      menuText = "Ideal Monster Observation Bank",
      menuTextFunction = TitanPrepareMenu,
      tooltipTitle = "IMOB v" .. NS.GetVersion(),
      tooltipTextFunction = TitanTooltipText,
      buttonTextFunction = TitanButtonText,
      icon = NS.SPYGLASS,
      iconWidth = 16,
      notes = "Banked mob facts for WoW Forever. Click opens the panel.",
      controlVariables = {
        ShowIcon = true, ShowLabelText = true,
        ShowColoredText = true, DisplayOnRightSide = true,
      },
      savedVariables = {
        ShowIcon = 1, ShowLabelText = 1, ShowColoredText = 1,
        DisplayOnRightSide = false,
      },
    }
    btn:SetScript("OnShow", function(self)
      if type(TitanPanelButton_OnShow) == "function" then
        pcall(TitanPanelButton_OnShow, self)
      end
      NS.RefreshTitan()
    end)
    btn:SetScript("OnClick", function(self, button)
      if button == "RightButton" then
        -- Hide the hover tooltips first so the menu opens in
        -- front, then Titan's own menu toggle builds the menu
        -- from this button's registry (menuTextFunction, 0.2.20).
        -- The pre-0.2.20 branch preferred an AddContextMenu call
        -- handed an EMPTY prepare function and returned — the
        -- active half of why no menu ever opened.
        local titanTooltip = TitanPanelTooltip
        if titanTooltip and type(titanTooltip.Hide) == "function" then
          titanTooltip:Hide()
        end
        local gameTooltip = GameTooltip
        if gameTooltip and type(gameTooltip.Hide) == "function" then
          gameTooltip:Hide()
        end
        local toggle = TitanPanelRightClickMenu_Toggle
        if type(toggle) == "function" then toggle(self) end
        return
      end
      if button == "LeftButton" then NS.TogglePanel() end
      if type(TitanPanelButton_OnClick) == "function" then
        pcall(TitanPanelButton_OnClick, self, button)
      end
    end)
    titanButton = btn
  end)
  if not ok then titanButton = nil end
end

local titanEv = CreateFrame("Frame")
titanEv:RegisterEvent("PLAYER_LOGIN")
titanEv:SetScript("OnEvent", function()
  CreateTitanButton()
  NS.RefreshTitan()
end)
