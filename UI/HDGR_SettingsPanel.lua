-- HDGR_SettingsPanel.lua
-- ============================================================================
-- Where HDG's settings open from outside its Config tab.
--
-- HDG's settings live on its own Config tab (owner 2026-12-22). They were
-- Blizzard Options pages, built from the rows Blizzard pools across every page of
-- the Options window; a row carried HDG's name onto Social's Discord rows, and
-- Blizzard refused their calls with "HousingDecorGuide has been blocked from an
-- action only available to the Blizzard UI" (WoWUIBugs #873; reproduced 12-22).
-- A window's cog also opened them through Settings.OpenToCategory, which refuses
-- an addon caller on retail ("Interface action failed because of an AddOn").
--
--   OpenToSection(key) -- a window's settings cog: HDG's main window on Config,
--                         at that section (HDG.Constants.CONFIG_SECTIONS)
--   OpenConfig()       -- the main window's own cog and the Options page: Config,
--                         at the section last shown there
--   Options > AddOns > Housing Decor Guide -- a canvas page HDG draws itself,
--                         one button that opens the Config tab; no Blizzard
--                         settings rows.

HDG = HDG or {}
HDG.SettingsPanel = HDG.SettingsPanel or {}

local SettingsPanel = HDG.SettingsPanel
local A = HDG.Constants.ACTIONS

-- HDGR_MainFrame's own strata, and the one that clears Blizzard's Options window.
local MAIN_STRATA, OVER_OPTIONS_STRATA = "MEDIUM", "HIGH"
local PAGE_PAD, BUTTON_H, BUTTON_PAD = 16, 24, 32

local SECTION_KEYS = {}
for _, sec in ipairs(HDG.Constants.CONFIG_SECTIONS) do SECTION_KEYS[sec.key] = true end

-- The Config tab at a section, opening the main window if it is shut (never
-- shutting it). The view changes first, so the window opens straight onto Config.
function SettingsPanel.OpenToSection(section)
    if not SECTION_KEYS[section] then
        error(("SettingsPanel.OpenToSection: %q is not a Config section"):format(tostring(section)), 2)
    end
    HDG.Store:Dispatch({ type = A.CONFIG_OPEN_SECTION, payload = { section = section } })
    if not HDG.Store:GetState().account.ui.mainWindowShown then
        HDG.Store:Dispatch({ type = A.MAIN_WINDOW_TOGGLE })
    end
end

function SettingsPanel.OpenConfig()
    SettingsPanel.OpenToSection(HDG.Store:GetState().session.ui.config.section)
end

-- ===== Options > AddOns page =================================================
-- Blizzard's Options window is HIGH strata and HDG's window MEDIUM, so the window
-- the button opens would land under it. Closing the Options window from here would
-- run its commit and OnHide as HDG, the taint this move removes; instead HDG's
-- window rises over it until it closes. (EventRegistry runs the callback through
-- securecallfunction, so it cannot taint that close.)
local function _dropBelowOptions()
    HDG.mainFrame:SetFrameStrata(MAIN_STRATA)
end

local function _openFromOptions()
    SettingsPanel.OpenConfig()
    local frame = HDG.mainFrame
    if not frame then return end   -- exception(nullable): in combat the first build waits for combat end
    frame:SetFrameStrata(OVER_OPTIONS_STRATA)
    frame:Raise()
end

local function _buildOptionsPage()
    local page = CreateFrame("Frame")
    local title = HDG.UI:Label(page, "Housing Decor Guide", "heading")
    title:SetPoint("TOPLEFT", page, "TOPLEFT", PAGE_PAD, -PAGE_PAD)

    local button = HDG.UI:Button(page, HDG.Locale:Get("CFG_OPTIONS_PAGE_BTN"), "body")
    button:SetSize(button:GetFontString():GetStringWidth() + BUTTON_PAD, BUTTON_H)
    button:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -PAGE_PAD)
    button:SetScript("OnClick", _openFromOptions)
    return page
end

-- Called from Init (OnInitialize): the Settings registry is ready at ADDON_LOADED.
function HDG.InitSettingsPanel()
    if SettingsPanel.category then return end  -- exception(false-positive): self-init idempotency guard, not a missing singleton cascade
    local category = Settings.RegisterCanvasLayoutCategory(_buildOptionsPage(), "Housing Decor Guide")
    Settings.RegisterAddOnCategory(category)
    SettingsPanel.category = category
    EventRegistry:RegisterCallback("SettingsPanel.OnHide", function()
        if HDG.mainFrame then _dropBelowOptions() end   -- exception(nullable): the window is built on first open
    end, SettingsPanel)
end
