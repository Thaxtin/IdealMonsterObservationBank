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
  -- The core's shared readout builder — the standalone bar
  -- calls the same function, so both surfaces read alike.
  return NS.ReadoutText()
end

local function TitanTooltipText()
  -- The information block is the core's shared builder (same words,
  -- same embedded colours as the minimap tooltip — rule 2026-12-24).
  local lines = {}
  if NS.TooltipInfoLines then
    for _, ln in ipairs(NS.TooltipInfoLines()) do lines[#lines + 1] = ln end
  end
  lines[#lines + 1] = " "
  local click = NS.TipClick or "|cffb3b3b3"
  lines[#lines + 1] = click .. "Left click: toggle panel|r"
  lines[#lines + 1] = click .. "Right click: Options|r"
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
-- kit, each call guarded on its own. Entries (1.1.1, Thaxtin
-- 2026-12-24): the behaviour ticks only, exact panel labels,
-- cream — NO open entry, left click already toggles the panel.
-- Titan's standard block rides under our ticks; the hosted menu
-- background is Titan's own (flagged gap, accepted).
local function TitanPrepareMenu(_, level, menuList)
  -- What-to-show submenu level 2 (1.1.7-T): same 17 ticks,
  -- same order/labels as bar/minimap (core TT_BOXES).
  if level == 2 and menuList == "IMOB_WHAT_TO_SHOW" then
    if type(TitanPanelRightClickMenu_AddButton) == "function"
      and NS.TTBoxes then
      local db = NS.GetDB and NS.GetDB() or nil
      local tt = (type(db) == "table" and type(db.settings) == "table"
        and type(db.settings.tt) == "table") and db.settings.tt or {}
      for _, item in ipairs(NS.TTBoxes) do
        local key = item[1]
        local info = {}
        info.text = "|cffebe6d6" .. item[2] .. "|r"
        info.checked = tt[key] and true or false
        info.keepShownOnClick = true
        info.func = function() if NS.FlipTT then NS.FlipTT(key) end end
        pcall(TitanPanelRightClickMenu_AddButton, info, 2)
      end
    end
    return
  end
  if type(TitanPanelRightClickMenu_AddTitle) == "function" then
    TitanPanelRightClickMenu_AddTitle("Ideal Monster Observation Bank")
  end
  if type(TitanPanelRightClickMenu_AddButton) == "function" then
    local db = NS.GetDB and NS.GetDB() or nil
    local settings = (type(db) == "table" and type(db.settings) == "table")
      and db.settings or {}
    local info = {}
    info.text = "|cffebe6d6Share my deposits with group and guild|r"
    info.checked = settings.share and true or false
    info.func = function() if NS.FlipShare then NS.FlipShare() end end
    pcall(TitanPanelRightClickMenu_AddButton, info)
    info = {}
    info.text = "|cffebe6d6Use the mob database|r"
    info.checked = settings.useDatabase and true or false
    info.func = function() if NS.FlipDatabase then NS.FlipDatabase() end end
    pcall(TitanPanelRightClickMenu_AddButton, info)
    info = {}
    info.text = "|cffebe6d6Compact loot|r"
    info.checked = not (type(settings.tt) == "table" and settings.tt.compactLoot == false)
    info.func = function() if NS.FlipCompactLoot then NS.FlipCompactLoot() end end
    pcall(TitanPanelRightClickMenu_AddButton, info)
    info = {}
    info.text = "|cffebe6d6Skinnable|r"
    info.checked = not (type(settings.tt) == "table" and settings.tt.skin == false)
    info.func = function() if NS.FlipSkin then NS.FlipSkin() end end
    pcall(TitanPanelRightClickMenu_AddButton, info)
    info = {}
    info.text = "|cffebe6d6Tameable, and its pet ability|r"
    info.checked = type(settings.tt) == "table" and settings.tt.beast and true or false
    info.func = function() if NS.FlipBeast then NS.FlipBeast() end end
    pcall(TitanPanelRightClickMenu_AddButton, info)
    info = {}
    info.text = "|cffebe6d6Show bar|r"
    info.checked = settings.showBar ~= false
    info.func = function() if NS.FlipShowBar then NS.FlipShowBar() end end
    pcall(TitanPanelRightClickMenu_AddButton, info)
    info = {}
    info.text = "|cffebe6d6Snap to other Ideal bars|r"
    info.checked = settings.barSnap ~= false
    info.func = function() if NS.FlipBarSnap then NS.FlipBarSnap() end end
    pcall(TitanPanelRightClickMenu_AddButton, info)
    -- Lock bar tick (SOP section 28 Option B): mirrors
    -- the shared core builder, after Snap.
    info = {}
    info.text = "|cffebe6d6Lock bar|r"
    info.checked = settings.barLocked == true
    info.func = function() if NS.FlipBarLocked then NS.FlipBarLocked() end end
    pcall(TitanPanelRightClickMenu_AddButton, info)
    info = {}
    info.text = "|cffebe6d6What the mob tooltip shows|r"
    info.notCheckable = true
    info.hasArrow = true
    info.menuList = "IMOB_WHAT_TO_SHOW"
    pcall(TitanPanelRightClickMenu_AddButton, info)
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
      tooltipTitle = "|cffffd100IMOB " .. (NS.GetVersion() or "") .. "|r",  -- gold header embedded, same as minimap (rule 2026-12-24)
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
        if NS.HideHoverTooltips then
          NS.HideHoverTooltips()
        else
          local titanTooltip = TitanPanelTooltip
          if titanTooltip and type(titanTooltip.Hide) == "function" then
            titanTooltip:Hide()
          end
          local gameTooltip = GameTooltip
          if gameTooltip and type(gameTooltip.Hide) == "function" then
            gameTooltip:Hide()
          end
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
    -- (SOP section 27) Red T badge on the Titan icon,
    -- T staging identity only. Copied: IRS Titan.lua.
    if NS.IsTestBuild and NS.IsTestBuild() then
      local badge = btn:CreateFontString(nil,
        "OVERLAY", "GameFontNormalLarge")
      badge:SetPoint("BOTTOMLEFT", btn,
        "BOTTOMLEFT", 10, -2)
      badge:SetText("|cffff0000T|r")
    end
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
