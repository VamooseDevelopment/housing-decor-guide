-- HDG.ConfigController
-- ============================================================================
-- Config tab: every HDG setting, one section at a time (owner 2026-12-22; they
-- left Blizzard's Options pages). The checkboxes and dropdowns set themselves
-- (setConfig in HDGR_LayoutConfig_Config.lua); this wires the rest: the section
-- list, the theme list's rows, scale -/+, the Quest Tracker style, the Lumber
-- Tracker's auto-open, and the resets. Every value on screen is binding-driven.

HDG = HDG or {}
HDG.ConfigController = HDG.ConfigController or {}

local ConfigController = HDG.ConfigController

local HARD_RESET_CONFIRM_WINDOW = 5   -- seconds armed before auto-revert
local RESET_POPUP = "HDGR_SETTINGS_RESET"

local Mech     = HDG.ControllerHelpers.Mechanics
local dispatch = Mech.DispatchNamed  -- hygiene A13

-- ===== Reset all settings ====================================================
-- The settings "Reset all settings to defaults" puts back. Two have no row here:
-- the quantity picker's auto-close (on the picker) and the Zone Scanner's
-- shopping-list tracking (on the Zone window). Theme and Theme decorations are
-- not on the list. The Lumber Tracker's auto-open is, outside the config schema.
local RESETTABLE_KEYS = {
    "showMinimapButton", "showCompartment", "showProfessionButtons", "tooltipDecorTag",
    "catalogTooltip", "bagBadge", "materialTooltipItemData",
    "merchantDecorOverlay", "merchantQtyPicker", "merchantQtyPickerAutoClose", "merchantVendorSidebar",
    "catalogDecorOverlay", "autoDepositLumber", "hideInCombat", "waypointProvider", "scale",
    "hidePvpDecor", "decorQuestTrackerStyle",
    "debug", "mockTSM", "locale", "fontFamily",
    "zoneScannerEnabled", "zoneScannerPopup", "zoneScannerPopupShopping",
    "zoneScannerChat", "zoneScannerSound", "zoneScannerTrackShopping",
}
local LUMBER_AUTOSHOW_DEFAULT = true   -- NewLumberConfig's autoShowOnHarvest

local function _resetAllSettings()
    local defaults = HDG.Store:GetDefaultConfig()
    for _, key in ipairs(RESETTABLE_KEYS) do
        dispatch("CONFIG_SET", { key = key, value = defaults[key] })
    end
    local state = HDG.Store:GetState()
    if HDG.Selectors:Call("warehouse.autoShowLumber", state, {}) ~= LUMBER_AUTOSHOW_DEFAULT then
        dispatch("LUMBER_AUTOSHOW_TOGGLE")
    end
end

-- Declared on each click, so its text is in the language picked now (the tab can
-- change it live).
local function _declareResetPopup()
    _G.StaticPopupDialogs[RESET_POPUP] = {
        text         = HDG.Locale:Get("CFG_RESET_ALL_CONFIRM"),
        button1      = _G.ACCEPT,
        button2      = _G.CANCEL,
        timeout      = 0,
        whileDead    = true,
        hideOnEscape = true,
        OnAccept     = _resetAllSettings,
    }
end

-- Hard reset: first click arms a 5s window; second click fires HARD_RESET.
-- 0.5s OnUpdate auto-reverts on lapse.
local function _wireHardReset(rootFrame)
    local resetBtn = HDG.UI.W(rootFrame, "configPanel.hardReset")
    local armedAt

    local function setLabel(text, colorToken)
        resetBtn:SetText(text)
        local c = HDG.Theme:GetColor(colorToken)
        resetBtn:GetFontString():SetTextColor(c.r, c.g, c.b, c.a)
    end
    local function revert()
        setLabel(HDG.Locale:Get("CFG_HARD_RESET_BTN"), "semantic.error")
        armedAt = nil
    end

    resetBtn:SetScript("OnClick", function()
        local now = GetTime()
        if armedAt and (now - armedAt) < HARD_RESET_CONFIRM_WINDOW then
            revert()
            HDG:HardReset()
        else
            armedAt = now
            setLabel(HDG.Locale:Get("CFG_HARD_RESET_ARMED"), "semantic.error_deep")
        end
    end)

    resetBtn:HookScript("OnUpdate", function(self, elapsed)
        self._tickAccum = (self._tickAccum or 0) + elapsed
        if self._tickAccum < 0.5 then return end
        self._tickAccum = 0
        if armedAt and (GetTime() - armedAt) >= HARD_RESET_CONFIRM_WINDOW then revert() end
    end)
end

-- ===== Credits row factory ===================================================
-- Three row kinds: creditIntro (wrapped body text), credit (name + note line),
-- creditOutro (wrapped body text). All text via Theme:ColorCode tokens; no
-- inline SetTextColor calls.

local function _layoutCreditRow(row)
    -- Wrapped text FontString (intro / outro / credit line).
    local fs = row:CreateFontString(nil, "OVERLAY")
    HDG.UI.applyFontRole(fs, "body")
    HDG.Theme:Register(fs, "Text")
    fs:SetPoint("TOPLEFT",     row, "TOPLEFT",     8, 0)
    fs:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", -8, 0)
    fs:SetJustifyH("LEFT")
    fs:SetJustifyV("MIDDLE")
    fs:SetWordWrap(true)
    row._creditFs = fs
end

local function _paintCreditIntro(row, ed)
    row._creditFs:SetText(ed.text)
end

local function _paintCreditLine(row, ed)
    -- "- <name> - <note>" with accent name, plain-text note, accent dashes.
    -- note is optional; render just "- <name>" when nil.
    local dash = HDG.Theme:ColorCode("semantic.accent") .. "-|r "
    local name = HDG.Theme:ColorCode("semantic.warning") .. ed.name .. "|r"
    if ed.note and ed.note ~= "" then
        local note = HDG.Theme:ColorCode("text.primary") .. "- " .. ed.note .. "|r"
        row._creditFs:SetText(dash .. name .. " " .. note)
    else
        row._creditFs:SetText(dash .. name)
    end
end

local function _paintCreditOutro(row, ed)
    row._creditFs:SetText(ed.text)
end

local function _resetCreditRow(row)
    if row._creditFs then row._creditFs:SetText("") end
end

local function _creditRowFactory(_def)
    return {
        Configure = function(row, ed)
            HDG.UI:RowFirstPaint(row, "_creditLaidOut", function()
                _layoutCreditRow(row)
            end)
            _resetCreditRow(row)
            -- RowChrome skinner tints the hover to surface.hover (+ zebra parity) per paint;
            -- without it EnsureRowChrome's hover stays raw WHITE_TEX -> bright white bar on mouseover.
            HDG.Theme:Register(row, "RowChrome", { selected = false })
            if ed.kind == "creditIntro" then
                _paintCreditIntro(row, ed)
            elseif ed.kind == "credit" then
                _paintCreditLine(row, ed)
            elseif ed.kind == "creditOutro" then
                _paintCreditOutro(row, ed)
            end
        end,
        Reset = function(row)
            _resetCreditRow(row)
        end,
    }
end

HDG.Rows:Register("configCreditRow", {
    font    = "body",
    height  = 20,
    factory = _creditRowFactory,
    key     = function(ed)
        if ed.kind == "creditIntro"  then return "intro" end
        if ed.kind == "creditOutro"  then return "outro" end
        if ed.kind == "credit"       then return "c:" .. tostring(ed.name) end
        return "?"
    end,
})

-- ===== Theme list row factory ================================================
-- A "family" row names Dark or Light; a "pair" row holds two themes side by side.
-- Each theme: a swatch in its own colours (border, panel, accent bar, "Aa" in its
-- text colour), its name, and for Panseit's Blizzard UI a "needs /reload" tag.
-- A click sets the theme; the current one wears the row selection.
local THEME_ROW_H, FAMILY_ROW_H = 24, 20
local SWATCH_W, SWATCH_H, ACCENT_W = 46, 16, 5

-- A swatch shows another theme's own colour, so it is painted with that colour,
-- not through this scheme's registry.
local function _tint(tex, c) tex:SetColorTexture(c.r, c.g, c.b, 1) end   -- inspector: a theme swatch, in another scheme's own colour

local function _layoutThemeCell(cell)
    HDG.UI:EnsureRowChrome(cell)
    cell.border = cell:CreateTexture(nil, "ARTWORK", nil, 1)
    cell.border:SetSize(SWATCH_W, SWATCH_H)
    cell.border:SetPoint("LEFT", cell, "LEFT", 6, 0)
    cell.panel = cell:CreateTexture(nil, "ARTWORK", nil, 2)
    cell.panel:SetPoint("TOPLEFT", cell.border, "TOPLEFT", 1, -1)
    cell.panel:SetPoint("BOTTOMRIGHT", cell.border, "BOTTOMRIGHT", -1, 1)
    cell.accent = cell:CreateTexture(nil, "ARTWORK", nil, 3)
    cell.accent:SetPoint("TOPLEFT", cell.panel, "TOPLEFT", 0, 0)
    cell.accent:SetPoint("BOTTOMLEFT", cell.panel, "BOTTOMLEFT", 0, 0)
    cell.accent:SetWidth(ACCENT_W)
    cell.sample = cell:CreateFontString(nil, "OVERLAY")
    HDG.UI.applyFontRole(cell.sample, "caption")
    cell.sample:SetPoint("LEFT", cell.panel, "LEFT", ACCENT_W + 4, 0)
    cell.sample:SetText("Aa")
    cell.reload = cell:CreateFontString(nil, "OVERLAY")
    HDG.UI.applyFontRole(cell.reload, "caption")
    HDG.Theme:Register(cell.reload, "TextHeading")
    cell.reload:SetPoint("RIGHT", cell, "RIGHT", -6, 0)
    cell.name = cell:CreateFontString(nil, "OVERLAY")
    HDG.UI.applyFontRole(cell.name, "body")
    HDG.Theme:Register(cell.name, "Text")
    cell.name:SetPoint("LEFT", cell.border, "RIGHT", 8, 0)
    cell.name:SetPoint("RIGHT", cell.reload, "LEFT", -6, 0)
    cell.name:SetJustifyH("LEFT")
    cell.name:SetWordWrap(false)
end

local function _wireThemeClicks(cell)
    cell:SetScript("OnClick", function(self)
        dispatch("CONFIG_SET", { key = "scheme", value = self._scheme })
    end)
end

local function _layoutThemeRow(row)
    row._family = row:CreateFontString(nil, "OVERLAY")
    HDG.UI.applyFontRole(row._family, "small")
    HDG.Theme:Register(row._family, "TextHeading")
    row._family:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 4, 2)
    row._left  = CreateFrame("Button", nil, row)
    row._right = CreateFrame("Button", nil, row)
    row._left:SetPoint("TOPLEFT", row, "TOPLEFT", 0, 0)
    row._left:SetPoint("BOTTOMRIGHT", row, "BOTTOM", -2, 0)
    row._right:SetPoint("TOPLEFT", row, "TOP", 2, 0)
    row._right:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", 0, 0)
    for _, cell in ipairs({ row._left, row._right }) do
        _layoutThemeCell(cell)
        _wireThemeClicks(cell)
    end
end

local function _paintThemeCell(cell, entry)
    if not entry then cell:Hide(); return end   -- an odd count leaves the last row's right half empty
    cell:Show()
    cell._scheme = entry.value
    local sw = entry.swatch
    _tint(cell.border, sw.border)
    _tint(cell.panel, sw.panel)
    _tint(cell.accent, sw.accent)
    cell.sample:SetTextColor(sw.text.r, sw.text.g, sw.text.b, 1)   -- inspector: a theme swatch, in another scheme's own colour
    cell.name:SetText(entry.label)
    cell.reload:SetText(entry.needsReload and HDG.Locale:Get("CFG_THEME_NEEDS_RELOAD") or "")
    cell.reload:SetShown(entry.needsReload)
    HDG.Theme:Register(cell, "RowChrome", { selected = entry.current })
end

local function _paintThemeRow(row, ed)
    local isFamily = ed.kind == "family"
    row._family:SetShown(isFamily)
    if isFamily then
        row._family:SetText(ed.text)
        _paintThemeCell(row._left, nil)
        _paintThemeCell(row._right, nil)
        return
    end
    _paintThemeCell(row._left, ed.left)
    _paintThemeCell(row._right, ed.right)
end

HDG.Rows:Register("configThemeRow", {
    font    = "body",
    height  = function(_index, ed) return ed.kind == "family" and FAMILY_ROW_H or THEME_ROW_H end,
    factory = function(_def)
        return {
            Configure = function(row, ed)
                HDG.UI:RowFirstPaint(row, "_themeLaidOut", function() _layoutThemeRow(row) end)
                _paintThemeRow(row, ed)
            end,
            Reset = function(row)
                if row._family then row._family:SetText("") end
            end,
        }
    end,
    key     = function(ed)
        if ed.kind == "family" then return "f:" .. ed.text end
        return "p:" .. ed.left.value
    end,
})

-- ===== Wire ===================================================================

local function _wireSectionList(rootFrame)
    for _, sec in ipairs(HDG.Constants.CONFIG_SECTIONS) do
        local key = sec.key
        HDG.UI.OnClick(rootFrame, "configNavPanel.sec_" .. key, function()
            Mech.SetUITransientView("config", "section", key)
        end)
    end
end

-- Quest Tracker style. Compact shows while the tracker is folded (its saved
-- expanded, the arrow's): picking it folds an open one, or the pick would show
-- no change.
local function _wireTrackerStyle(rootFrame)
    HDG.UI.OnClick(rootFrame, "configPanel.trackerStyle_full", function()
        dispatch("CONFIG_SET", { key = "decorQuestTrackerStyle", value = "full" })
    end)
    HDG.UI.OnClick(rootFrame, "configPanel.trackerStyle_compact", function()
        dispatch("CONFIG_SET", { key = "decorQuestTrackerStyle", value = "compact" })
        dispatch("DQ_TRACKER_EXPAND", { expanded = false })
    end)
end

local function _wireDangerZone(rootFrame)
    HDG.UI.OnClick(rootFrame, "configPanel.resetAllBtn", function()
        _declareResetPopup()
        _G.StaticPopup_Show(RESET_POPUP)
    end)
    -- Collection cache reset (single-click, no confirm).
    HDG.UI.OnClick(rootFrame, "configPanel.collectionResetBtn", function()
        dispatch("COLLECTION_RESET")
        HDG.HousingCatalogObserver:ReconcileFull("collection-cache-reset")
        HDG.Log:Info("catalog_refreshed", "Collection cache reset; rescanning...")
    end)
    _wireHardReset(rootFrame)
end

function ConfigController:Wire(rootFrame)
    _wireSectionList(rootFrame)

    -- CONFIG_SCALE_STEP reducer owns clamp [0.5,1.5]; view dispatches direction only.
    HDG.UI.OnClick(rootFrame, "configPanel.scaleDecBtn", function()
        dispatch("CONFIG_SCALE_STEP", { direction = "dec" })
    end)
    HDG.UI.OnClick(rootFrame, "configPanel.scaleIncBtn", function()
        dispatch("CONFIG_SCALE_STEP", { direction = "inc" })
    end)

    HDG.UI.OnClick(rootFrame, "configPanel.minimapResetBtn", function()
        HDG.MinimapButton:ResetPosition()
    end)

    _wireTrackerStyle(rootFrame)

    -- Lumber Tracker auto-open: the Warehouse tab's toggle action (same bound
    -- selector, so both checkboxes stay in step).
    HDG.UI.OnClick(rootFrame, "configPanel.lumberAutoShowToggle", function()
        dispatch("LUMBER_AUTOSHOW_TOGGLE")
    end)

    _wireDangerZone(rootFrame)
end

-- Everything on the tab is binding-driven.
function ConfigController:Refresh(_rootFrame, _ctx) end

HDG.Controllers:Register("config", ConfigController)
