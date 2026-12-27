-- HDGR_LayoutConfig_Reputations.lua
-- ============================================================================
-- Per-tab LayoutConfig file. Mutates HDG.LayoutConfig at file-load time after
-- the main UI/HDGR_LayoutConfig.lua has assembled the base table.
--
-- Reputations (Acquire > Reputations): every rep that gates a decor or a decor recipe,
-- in Decor Quests' two columns (docs/mockups/reputations_lab.html, layout B "By standing").
--   reputationsListPanel   (list, col 1)   -- the presets with counts, search, the
--                                            Expansion menu and Hide other faction,
--                                            the reps grouped by expansion
--   reputationsDetailPanel (detail, col 2) -- one scrollbox: the picked rep's standing,
--                                            its vendors (Waypoint / Show on Map / Vendor),
--                                            then its decor and recipes by the standing
--                                            each needs
--
-- Dynamic widget blocks (generated at load time):
--   reputationsListPanel.preset_<value>  (from HDG.Constants.REP_PRESETS)

HDG = HDG or {}
local LC = HDG.LayoutConfig

-- ===== View ==================================================================

LC.window.views.reputations = {
    controllers = { "reputations" },
    width    = "auto",       -- 4 + 480 + 4 + 480 + 4 = 972 (Decor Quests' columns)
    height   = "auto",       -- chrome + status come from the window's slots
    columns  = { 480, 480 },
    rows     = { 650 },
    cells    = {
        list   = { col = 1, row = 1, colSpan = 1, rowSpan = 1 },
        detail = { col = 2, row = 1, colSpan = 1, rowSpan = 1 },
    },
}

-- ===== Panels ================================================================

-- A fresh header slot per panel (the two panels must not share one table).
local function _headerSlot()
    return {
        height = 34, layout = "horizontal", gap = "md",
        padding = { top = 0, right = "xl", bottom = 0, left = "xl" },
        chrome = "PanelHeader",
    }
end

LC.panels.reputationsListPanel = {
    kind = "panel",
    cell = { reputations = "list" },
    visibleInViews = { "reputations" },
    slots = { header = _headerSlot() },
}
LC.panels.reputationsDetailPanel = {
    kind = "panel",
    cell = { reputations = "detail" },
    visibleInViews = { "reputations" },
    slots = { header = _headerSlot() },
}

-- ===== Sections -- list panel ================================================

LC.sections["reputations.listBody"] = {
    ["in"] = "reputationsListPanel",
    layout = "vertical", padding = "lg", gap = "sm", order = 10,
}
-- The presets as one segmented row, each as wide as the next (the mockup's).
LC.sections["reputations.presetStrip"] = {
    ["in"] = "reputations.listBody",
    layout = "horizontal", height = 24, gap = "xs", order = 5,
}
-- Search, then the Expansion menu and Hide other faction on the same line.
LC.sections["reputations.filterBar"] = {
    ["in"] = "reputations.listBody",
    layout = "horizontal", height = 22, gap = "md", order = 10,
}
LC.sections["reputations.list"] = {
    ["in"] = "reputations.listBody",
    layout = "fill", order = 20, chrome = "inset",
    visible = "reputations.hasResults",   -- the empty state takes over on no results
}
-- The empty state's Reset, centred under its two lines.
LC.sections["reputations.blankActions"] = {
    ["in"] = "reputations.listBody",
    layout = "horizontal", height = 22, gap = "md", order = 40,
    visible = "reputations.noMatch",   -- not while the catalog is still loading: nothing to reset
}

-- ===== Sections -- detail panel ==============================================

LC.sections["reputations.detailBody"] = {
    ["in"] = "reputationsDetailPanel",
    layout = "vertical", padding = "lg", gap = "md", order = 10,
}
LC.sections["reputations.detailList"] = {
    ["in"] = "reputations.detailBody",
    layout = "fill", height = "fill", order = 10, chrome = "inset",
    visible = "reputations.hasSelection",   -- nothing picked: the pick prompt instead
}

-- ===== Widgets -- list panel header ==========================================

LC.widgets["reputationsListPanel.title"] = {
    tooltip = false,
    kind = "label", ["in"] = "reputationsListPanel", slot = "header",
    text = "locale:REP_TITLE", font = "heading",
    height = 18, width = "auto", order = 10,
}
LC.widgets["reputationsListPanel.headerSpacer"] = {
    tooltip = false,
    kind = "spacer", ["in"] = "reputationsListPanel", slot = "header",
    width = "fill", height = 14, order = 15,
}
LC.widgets["reputationsListPanel.count"] = {
    tooltip = false,
    kind = "label", role = "Text", ["in"] = "reputationsListPanel", slot = "header",
    text = "", font = "small", justifyH = "RIGHT",
    width = "auto", height = 14, order = 20,
    binding = "reputations.countLabel",
}

-- ===== Widgets -- list panel body ============================================

LC.widgets["reputationsListPanel.search"] = {
    tooltip = false,
    kind = "editbox", ["in"] = "reputations.filterBar", font = "body",
    height = 22, width = "fill", order = 10,
    multiline = false, search = true,   -- magnifier + clear "x", as every HDG search box
    placeholder = "locale:REP_SEARCH_PLACEHOLDER",
    -- Bound back from state: Reset clears the query, and the box with it.
    binding = { text = "reputations.searchQuery" },
}
-- One expansion at a time: every row writes its own value, so ticking one unticks the rest.
LC.widgets["reputationsListPanel.expansionDropdown"] = {
    tooltip = false,
    kind = "dropdown", ["in"] = "reputations.filterBar", variant = "filter", multi = true,
    width = "auto", height = 22, order = 20, minWidth = 120,
    placeholder = "locale:RS_ALL_EXPANSIONS",
    binding  = { menu = "reputations.expMenuItems", current = "reputations.expTicks" },
    setTransient = { view = "reputations", key = "expFilter" },
}
LC.widgets["reputationsListPanel.hideOther"] = {
    tooltip = false,
    kind = "checkbox", ["in"] = "reputations.filterBar", font = "caption",
    text = "locale:REP_HIDE_OTHER", width = 128, height = 22, order = 30, checkSize = 18,
    binding = { checked = "reputations.hideOther" },
}

LC.widgets["reputationsListPanel.list"] = {
    tooltip = false,
    kind = "scrollbox", ["in"] = "reputations.list",
    binding = "reputations.listRows",
    rowKind = "reputationsListRow",
    spacing = 1,
    zebra = false,   -- flat: the gold headings and two-line rows are the structure (owner, 2026-12-01)
    selection = { deselectable = false },
    order = 10,
}

-- The empty state: what happened, what to do, and the Reset that does it.
LC.widgets["reputationsListPanel.blankIcon"] = {
    tooltip = false,
    kind = "atlas", ["in"] = "reputations.listBody",
    visible = "reputations.isBlank",
    atlas = HDG.Constants.BULLET_DOT_ATLAS, tone = "text.dim",
    width = 24, height = 24, order = 25,
}
LC.widgets["reputationsListPanel.blankTitle"] = {
    tooltip = false,
    kind = "label", ["in"] = "reputations.listBody",
    visible = "reputations.isBlank",
    role = "Text", text = "", binding = "reputations.blankTitle", font = "body", justifyH = "CENTER",   -- "Scanning catalog..." until the first scan lands
    width = "fill", height = 16, order = 30,
}
LC.widgets["reputationsListPanel.blankBody"] = {
    tooltip = false,
    kind = "label", ["in"] = "reputations.listBody",
    visible = "reputations.noMatch",
    role = "TextDim", text = "locale:REP_BLANK_BODY", font = "body", justifyH = "CENTER",
    width = "fill", height = 16, order = 35,
}
LC.widgets["reputationsListPanel.blankSpacerL"] = {
    tooltip = false,
    kind = "spacer", ["in"] = "reputations.blankActions",
    width = "fill", height = 18, order = 10,
}
LC.widgets["reputationsListPanel.resetFilters"] = {
    tooltip = false,
    kind = "button", ["in"] = "reputations.blankActions", font = "caption",
    text = "locale:COMMON_CLEAR_ALL", width = "auto", height = 20, order = 20, variant = "chip",
}
LC.widgets["reputationsListPanel.blankSpacerR"] = {
    tooltip = false,
    kind = "spacer", ["in"] = "reputations.blankActions",
    width = "fill", height = 18, order = 30,
}

-- ===== Widgets -- detail panel ===============================================

-- The badge only while the rep has one (the selector answers nil for a rep both sides earn).
LC.widgets["reputationsDetailPanel.badge"] = {
    tooltip = false,
    kind = "label", ["in"] = "reputationsDetailPanel", slot = "header",
    text = "", font = "subheading",
    height = 16, width = "auto", order = 5,
    binding = "reputations.detailBadge",
    visible = "reputations.detailBadge",
}
LC.widgets["reputationsDetailPanel.title"] = {
    tooltip = false,
    kind = "label", ["in"] = "reputationsDetailPanel", slot = "header",
    text = "locale:REP_PICK_TITLE", font = "subheading",
    height = 16, width = "fill", order = 10,   -- fill: long names clip instead of shoving the expansion out
    binding = "reputations.detailTitle",
}
LC.widgets["reputationsDetailPanel.headerExpansion"] = {
    tooltip = false,
    kind = "label", ["in"] = "reputationsDetailPanel", slot = "header",
    text = "", font = "subheading", justifyH = "RIGHT",
    height = 16, width = "auto", order = 20,
    binding = "reputations.detailExpansion",
}
LC.widgets["reputationsDetailPanel.rows"] = {
    tooltip = false,
    kind = "scrollbox", ["in"] = "reputations.detailList",
    binding = "reputations.detailRows",
    rowKind = "reputationsDetailRow",
    spacing = 1,
    zebra = false,   -- flat, as the list beside it; a tier's heading keeps its band
    order = 10,
}
-- Nothing picked when the tab opens (on purpose): say what picking does.
LC.widgets["reputationsDetailPanel.pickIcon"] = {
    tooltip = false,
    kind = "atlas", ["in"] = "reputations.detailBody",
    visible = "reputations.noSelection",
    atlas = HDG.Constants.BULLET_DOT_ATLAS, tone = "text.dim",
    width = 24, height = 24, order = 20,
}
LC.widgets["reputationsDetailPanel.pickBody"] = {
    tooltip = false,
    kind = "label", ["in"] = "reputations.detailBody",
    visible = "reputations.noSelection",
    role = "TextDim", text = "locale:REP_PICK_BODY", font = "body", justifyH = "CENTER", justifyV = "TOP",
    wrap = true, width = "fill", height = 32, order = 30,
}

-- ===== Widgets -- dynamic (generated at load time) ===========================

-- The presets, each with its count, as one segmented row (the mockup's).
for i, p in ipairs(HDG.Constants.REP_PRESETS) do
    LC.widgets["reputationsListPanel.preset_" .. p.value] = {
        tooltip = false,
        kind = "button", ["in"] = "reputations.presetStrip", font = "button",
        text = "locale:" .. p.key, width = "fill", height = 24, order = 10 + i, variant = "tertiary",
        binding = { text = "reputations.presetLabel_" .. p.value, active = "reputations.preset.active_" .. p.value },
    }
end
