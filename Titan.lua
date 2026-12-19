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
      tooltipTitle = "IMOB v" .. NS.GetVersion(),
      tooltipTextFunction = TitanTooltipText,
      buttonTextFunction = TitanButtonText,
      icon = NS.SPYGLASS,
      iconWidth = 16,
      notes = "Banked mob facts for WoW Forever. Click opens the panel.",
      controlVariables = {
        ShowIcon = true, ShowLabelText = true,
        ShowColoredText = false, DisplayOnRightSide = true,
      },
      savedVariables = {
        ShowIcon = 1, ShowLabelText = 1, DisplayOnRightSide = false,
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
        -- 0.1.3: right-click carved out (HQ-confirmed adaptation of
        -- IGOLD's shipped dispatch). The old passthrough produced no
        -- menu: TitanPanelButton_OnClick resolves to a per-plugin
        -- Prepare-menu function, and IMOB defines none. Hide the hover
        -- tooltips first so the menu opens in front, then let Titan's
        -- own menu builder render the standard plugin menu from this
        -- button's registry (title + control vars); legacy toggle as
        -- fallback; silence anywhere the pieces don't exist.
        local titanTooltip = TitanPanelTooltip
        if titanTooltip and type(titanTooltip.Hide) == "function" then
          titanTooltip:Hide()
        end
        local gameTooltip = GameTooltip
        if gameTooltip and type(gameTooltip.Hide) == "function" then
          gameTooltip:Hide()
        end
        local titanMenu = Titan_Menu
        if type(titanMenu) == "table" and type(titanMenu.AddContextMenu) == "function" then
          titanMenu.AddContextMenu(self, function() end)
          return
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
