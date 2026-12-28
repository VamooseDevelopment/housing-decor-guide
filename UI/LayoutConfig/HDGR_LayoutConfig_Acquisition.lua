-- HDGR_LayoutConfig_Acquisition.lua
-- ============================================================================
-- Per-tab LayoutConfig file. Mutates HDG.LayoutConfig at file-load time
-- after the main UI/HDGR_LayoutConfig.lua has assembled the base table.
--
-- Acquisition tab layout: 2-column master/detail.
--   acquisitionListPanel  (list, col 1) -- the vendors, with filters
--   acquisitionDetailPanel (detail, col 2) -- the vendor: its goods, map and notes
--
-- Dynamic widget blocks (generated at load time):
--   acquisitionListPanel.tag_<axis>    (from ACTIVE_FILTER_TAGS)
--   acquisitionListPanel.preset_<value> (from HDG.Constants.ACQ_PRESETS)

HDG = HDG or {}
local LC = HDG.LayoutConfig
local SCREEN = HDG.Constants.SCREEN   -- the size every main-window screen shares

-- ===== View ==================================================================
-- 2-column master/detail.

LC.window.views.acquisition = {
    controllers = { "acquisition" },
    width    = SCREEN.WIDTH,
    height   = SCREEN.HEIGHT,
    columns  = { "fill", "fill" },
    rows     = { "fill" },
    cells    = {
        list   = { col = 1, row = 1, colSpan = 1, rowSpan = 1 },
        detail = { col = 2, row = 1, colSpan = 1, rowSpan = 1 },
    },
}

-- ===== Panels ================================================================

-- Acquisition: master list (left) + detail pane (right).
LC.panels.acquisitionListPanel = {
    kind = "panel",
    cell = { acquisition = "list" },
    visibleInViews = { "acquisition" },
    slots = {
        header = {
            height = 34, layout = "horizontal", gap = "md",
            padding = { top = 0, right = "xl", bottom = 0, left = "xl" },
            chrome = "PanelHeader",
        },
    },
}
LC.panels.acquisitionDetailPanel = {
    kind = "panel",
    cell = { acquisition = "detail" },
    visibleInViews = { "acquisition" },
    slots = {
        header = {
            height = 34, layout = "horizontal", gap = "md",
            padding = { top = 0, right = "xl", bottom = 0, left = "xl" },
            chrome = "PanelHeader",
        },
    },
}

-- ===== Sections -- list panel ================================================

LC.sections["acq.listBody"] = {
    ["in"] = "acquisitionListPanel",
    layout = "vertical",
    padding = "lg",
    gap = "sm",
    order = 10,
}
-- Preset chip strip: source axis single-select (Achieve/Rep/Endeavor/Quest) +
-- vdivider + orthogonal "Missing" checkbox (ANDs with active source).
LC.sections["acq.presetStrip"] = {
    ["in"] = "acq.listBody",
    layout = "horizontal",
    height = 22,
    gap = "sm",
    order = 7,
}
-- SECOND CHIP ROW: the "what can I just go and buy" axis, kept off row 1 rather
-- than appended to it. Row 1 already carries five chips, a divider and the
-- Uncollected checkbox and has no room; and the two rows ask different questions --
-- row 1 is how you EARN a thing, row 2 is what needs nothing earned at all.
-- A sibling section, not anchors: the panel owns the flow (cookbook 14).
LC.sections["acq.presetStrip2"] = {
    ["in"] = "acq.listBody",
    layout = "horizontal",
    height = 22,
    gap = "sm",
    order = 8,
}
LC.sections["acq.filterBar"] = {
    ["in"] = "acq.listBody",
    layout = "horizontal",
    height = 26,
    gap = "md",
    order = 10,
}
-- Advanced filters: toggle row (always visible) + collapsible body (reads acq.advancedFiltersOpen).
LC.sections["acq.advancedToggleRow"] = {
    ["in"] = "acq.listBody",
    layout = "horizontal",
    height = 22,
    gap = "sm",
    order = 12,
}
-- Fixed height: 22px*2 rows + gaps + padding ~= 60px. chrome="inset" groups the dropdowns visually.
LC.sections["acq.advancedFilters"] = {
    ["in"] = "acq.listBody",
    layout = "vertical",
    padding = "sm",
    gap = "sm",
    order = 14,
    height = 60,
    chrome = "inset",
    visible = "acq.advancedFiltersOpen",
}
-- Expansion / Zone / Rep dropdowns side by side.
LC.sections["acq.advancedDropdownRow"] = {
    ["in"] = "acq.advancedFilters",
    layout = "horizontal",
    height = 22,
    gap = "md",
    order = 10,
}
-- Second row: Source dropdown.
LC.sections["acq.advancedSourceRow"] = {
    ["in"] = "acq.advancedFilters",
    layout = "horizontal",
    height = 22,
    gap = "md",
    order = 12,
}
-- Active filters row: label + per-axis tag chips (hidden when axis is default).
LC.sections["acq.activeFiltersRow"] = {
    ["in"] = "acq.listBody",
    layout = "horizontal",
    height = 20,
    gap = "sm",
    order = 16,
}
LC.sections["acq.list"] = {
    ["in"] = "acq.listBody",
    layout = "fill",
    order = 20,
    chrome = "inset",
    visible = "acq.hasResults",   -- hide the well on no-results; blank labels take over
}
-- No-results message: a sibling of the list well, shown when empty.
LC.widgets["acquisitionListPanel.blankVendorIcon"] = {
    tooltip = false,
    kind = "atlas", ["in"] = "acq.listBody",
    visible = "acq.blankVendor",
    atlas = HDG.Constants.BULLET_DOT_ATLAS, tone = "text.dim",
    width = 24, height = 24, order = 25,
}
LC.widgets["acquisitionListPanel.blankVendor"] = {
    tooltip = false,
    kind = "label", ["in"] = "acq.listBody",
    visible = "acq.blankVendor",
    role = "TextDim",
    text = "locale:ACQ_BLANK_VENDOR",
    font = "body", justifyH = "CENTER",
    width = "fill", height = 22, order = 30,
}
-- ===== Sections -- detail panel ==============================================

LC.sections["acq.detailBody"] = {
    ["in"] = "acquisitionDetailPanel",
    layout = "vertical",
    padding = "lg",
    gap = "md",
    order = 10,
}

LC.sections["acq.vendorNoteRow"] = {
    ["in"]   = "acq.detailBody",
    layout   = "horizontal",
    gap      = "sm",
    height   = 48,                -- 2 lines of body text + padding
    order    = 13,
}
LC.sections["acq.itemList"] = {
    ["in"]   = "acq.detailBody",
    layout   = "fill",
    height   = "fill",            -- flex height absorbs slack; without this the
                                  -- scrollbox's intrinsic height (~338px) is
                                  -- counted as fixed -> over-specs detailBody
    order    = 16,
    chrome   = "inset",
}
-- 228px: actionCol needs name(42)+detail(72)+cart(20)+3 buttons(66)+gaps ~226px;
-- 200px over-spec'd actionCol (shoved Show on Map into status rail).
LC.sections["acq.mapRow"] = {
    ["in"]   = "acq.detailBody",
    layout   = "horizontal",
    gap      = "xs",
    height   = 228,
    order    = 24,
}
LC.sections["acq.mapBody"] = {
    ["in"]    = "acq.mapRow",
    layout    = "vertical",
    width     = 310,              -- matches the current texture render size
    height    = 228,
    order     = 10,
    chrome    = "inset",
}
-- Action column: explicit 150px (panel 464 - map 310 - gap 2 = 152).
-- Explicit width needed: nested fill chains didn't propagate to inner labels -- long names overflowed.
LC.sections["acq.actionCol"] = {
    ["in"]    = "acq.mapRow",
    layout    = "vertical",
    width     = 150,
    height    = 228,
    gap       = "xs",
    order     = 20,
}
-- Selected-item info card. Collapses to 0 when nothing selected;
-- spacer below absorbs slack so action buttons anchor at column bottom.
LC.sections["acq.actionCol.selectedBlock"] = {
    ["in"]    = "acq.actionCol",
    layout    = "vertical",
    padding   = "sm",
    gap       = "xs",
    width     = 150,
    height    = 152,              -- name(42) + detail(72) + cartBtn(20) + padding(8) + gaps(2*3=6)
    order     = 10,
    chrome    = "inset",          -- flat recessed (surface.sunken), no accent stripe
    visible   = "acq.hasSelectedItem",
}
-- Slack absorber: height="fill" keeps action buttons anchored at column bottom.
LC.sections["acq.actionCol.spacer"] = {
    ["in"]    = "acq.actionCol",
    layout    = "vertical",
    width     = 150,
    height    = "fill",
    order     = 15,
}
-- Grid/List view-toggle row: paired horizontally to fit the narrow action column.
LC.sections["acq.actionCol.viewToggles"] = {
    ["in"]    = "acq.actionCol",
    layout    = "horizontal",
    width     = 150,
    height    = 22,
    gap       = "xs",
    order     = 25,
}

-- ===== Widgets -- list panel =================================================

LC.widgets["acquisitionListPanel.title"] = {
    tooltip = false,
    kind = "label", ["in"] = "acquisitionListPanel", slot = "header",
    text = "locale:ACQ_VIEW_VENDORS", font = "heading",
    height = 18, width = "auto", order = 10,
}
LC.widgets["acquisitionListPanel.headerSpacer"] = {
    tooltip = false,
    kind = "spacer", ["in"] = "acquisitionListPanel", slot = "header",
    width = "fill", height = 14, order = 15,
}
LC.widgets["acquisitionListPanel.count"] = {
    tooltip = false,
    kind = "label", role = "TextDim", ["in"] = "acquisitionListPanel", slot = "header",
    text = "", font = "small", justifyH = "RIGHT",
    width = "auto", height = 14, order = 20,
    binding = "acq.countLabel",
}
LC.widgets["acquisitionListPanel.search"] = {
    search = true,   -- magnifier + clear "x", as Recipe Sources (Vamoose, 2026-10-26)
    tooltip = false,
    kind = "editbox", ["in"] = "acq.filterBar", font = "body",
    height = 22, width = "fill", order = 10,
    multiline = false,
    placeholder = "locale:ACQ_SEARCH_PLACEHOLDER",
}
LC.widgets["acquisitionListPanel.mapAllBtn"] = {
    tooltip = false,
    kind = "button", ["in"] = "acq.filterBar", font = "small",
    text = "locale:ACQ_MAP_VENDORS", width = "auto", height = 22, order = 20, variant = "tertiary",
    binding = { text = "acq.mapAllLabel" },
}
LC.widgets["acquisitionListPanel.clearPinsBtn"] = {
    tooltip = { recipe = "WarnClearPins" },
    kind = "button", ["in"] = "acq.filterBar", font = "small",
    text = "locale:COMMON_CLEAR_PINS", width = "auto", height = 22, order = 30, variant = "tertiary",
}
-- Faction dropdown: filters vendors by Alliance / Horde / Neutral (sibling of Source dropdown).
LC.widgets["acquisitionListPanel.factionDropdown"] = {
    tooltip = false,
    kind = "dropdown", ["in"] = "acq.advancedSourceRow", variant = "filter", multi = true,
    width = "fill", height = 22, order = 20, minWidth = 130,
    placeholder  = "locale:ACQ_ALL_FACTIONS",
    binding      = { menu = "acq.factionMenuItems", current = "acq.factionFilter" },
    dispatch     = { type = "ACQ_TOGGLE_FACTION", payloadKey = "faction" },
}
-- Currency: what the decor is sold for (acq.currencyOptions -- only currencies some
-- decor costs, gold left to the "Gold, no unlocks" chip).
LC.widgets["acquisitionListPanel.currencyDropdown"] = {
    tooltip = false,
    kind = "dropdown", ["in"] = "acq.advancedSourceRow", variant = "filter", multi = true,
    width = "fill", height = 22, order = 30, minWidth = 130,
    placeholder  = "locale:ACQ_ALL_CURRENCIES",
    binding      = { menu = "acq.currencyMenuItems", current = "acq.currencyFilter" },
    dispatch     = { type = "ACQ_TOGGLE_CURRENCY", payloadKey = "currency" },
}
-- Advanced-filters toggle: label flips between "+ / - Advanced Filters".
LC.widgets["acquisitionListPanel.advancedToggle"] = {
    tooltip = false,
    kind = "button", ["in"] = "acq.advancedToggleRow", font = "small",
    text = "locale:ACQ_ADVANCED_CLOSED", width = "auto", height = 20, order = 10, variant = "tertiary",
    binding = { text = "acq.advancedFiltersLabel" },
}
-- Reset: clears all filter axes. Wired in Controller_Acquisition.
LC.widgets["acquisitionListPanel.resetFilters"] = {
    tooltip = false,
    kind = "button", ["in"] = "acq.advancedToggleRow", font = "small",
    text = "locale:COMMON_CLEAR_ALL", width = "auto", height = 20, order = 20, variant = "tertiary",
}
-- Per-axis dropdowns: multi-select checkbox menus (clone of Recipes). Each dispatches
-- its ACQ_TOGGLE_* action; the "All X" master entry (isAll) clears the set.
LC.widgets["acquisitionListPanel.expansionDropdown"] = {
    tooltip = false,
    kind = "dropdown", ["in"] = "acq.advancedDropdownRow", variant = "filter", multi = true,
    width = "fill", height = 22, order = 10, minWidth = 130,
    placeholder  = "locale:ACQ_ALL_EXPANSIONS",
    binding      = { menu = "acq.expansionMenuItems", current = "acq.expansionFilter" },
    dispatch     = { type = "ACQ_TOGGLE_EXPANSION", payloadKey = "expansion" },
}
LC.widgets["acquisitionListPanel.zoneDropdown"] = {
    tooltip = false,
    kind = "dropdown", ["in"] = "acq.advancedDropdownRow", variant = "filter", multi = true,
    width = "fill", height = 22, order = 20, minWidth = 130,
    placeholder  = "locale:ACQ_ALL_ZONES",
    binding      = { menu = "acq.zoneMenuItems", current = "acq.zoneFilter" },
    dispatch     = { type = "ACQ_TOGGLE_ZONE", payloadKey = "zone" },
}
LC.widgets["acquisitionListPanel.repDropdown"] = {
    tooltip = false,
    kind = "dropdown", ["in"] = "acq.advancedDropdownRow", variant = "filter", multi = true,
    width = "fill", height = 22, order = 30, minWidth = 130,
    placeholder  = "locale:ACQ_ALL_REPS",
    binding      = { menu = "acq.repMenuItems", current = "acq.repFilter" },
    dispatch     = { type = "ACQ_TOGGLE_REP", payloadKey = "rep" },
}
LC.widgets["acquisitionListPanel.sourceDropdown"] = {
    tooltip = false,
    kind = "dropdown", ["in"] = "acq.advancedSourceRow", variant = "filter", multi = true,
    width = "fill", height = 22, order = 10, minWidth = 130,
    placeholder  = "locale:ACQ_ALL_SOURCES",
    binding      = { menu = "acq.sourceMenuItems", current = "acq.sourceFilter" },
    dispatch     = { type = "ACQ_TOGGLE_SOURCE", payloadKey = "source" },
}
-- Active-filters label: flips between "Active filters:" / "No active filters".
LC.widgets["acquisitionListPanel.activeFiltersLabel"] = {
    tooltip = false,
    kind = "label", role = "TextDim", ["in"] = "acq.activeFiltersRow",
    font = "small", text = "locale:ACQ_NO_ACTIVE_FILTERS", height = 14, order = 10,
    binding = "acq.activeFiltersLabel",
}
LC.widgets["acquisitionListPanel.vendorList"] = {
    tooltip = false,
    kind = "scrollbox", ["in"] = "acq.list",
    binding = "acq.vendorRows",
    rowKind   = "acqVendorRow",
    spacing   = 1,
    selection = { deselectable = false },
    order = 10,
}
-- ===== Widgets -- detail panel ===============================================

-- Panel-header: title (fill) + expansion badge (right).
LC.widgets["acquisitionDetailPanel.title"] = {
    tooltip = false,
    kind = "label", ["in"] = "acquisitionDetailPanel", slot = "header",
    text = "locale:ACQ_SELECTED_VENDOR", font = "subheading",
    -- width="fill": title absorbs slack and clips long names gracefully
    -- (auto+headerExpansion overflowed the 460px header on long item names).
    height = 16, width = "fill", order = 10,
    binding = "acq.detailTitle",
}
-- Wowhead button: the selected vendor on Wowhead.
LC.widgets["acquisitionDetailPanel.wowheadBtn"] = {
    tooltip = { recipe = "WowheadLink" },
    kind = "button", ["in"] = "acquisitionDetailPanel", slot = "header", font = "button",
    text = "|TInterface\\AddOns\\HousingDecorGuide\\textures\\wowhead_logo:14:14|t",
    width = 26, height = 22, order = 5, variant = "tertiary",
    visible = "acq.hasSelectedNpc",
}
-- Milestone: "N/M items" beside the title, green+checkmark when allCollected.
-- acq.milestoneText composes color/glyph; font="body" pairs with the subheading title.
LC.widgets["acquisitionDetailPanel.milestone"] = {
    tooltip = false,
    kind = "label", ["in"] = "acquisitionDetailPanel", slot = "header",
    text = "", font = "body", justifyH = "LEFT",
    height = 16, width = "auto", order = 12,
    binding = "acq.milestoneText",
}
-- Expansion badge: lore-colored via the selector. width="auto" sizes it to the
-- badge text -- a fixed cap (was 110) wasted ~60px on short names like "Midnight"
-- (right-justified -> empty gap LEFT of the badge), starving the title fill. Auto
-- gives that slack back to the title; long names ("Warlords of Draenor") size full
-- and the title fill clips gracefully instead.
LC.widgets["acquisitionDetailPanel.headerExpansion"] = {
    tooltip = false,
    kind = "label", ["in"] = "acquisitionDetailPanel", slot = "header",
    text = "", font = "subheading", justifyH = "RIGHT",
    height = 16, width = "auto", order = 20,
    binding = "acq.detailExpansion",
}
-- Vendor-action buttons: beside the map in the action column.
-- Greyed, with a why-tooltip, for a vendor with no location yet (owner 2026-10-15).
LC.widgets["acquisitionDetailPanel.waypointBtn"] = {
    tooltip = { recipe = "AcqVendorWay" },
    kind = "button", ["in"] = "acq.actionCol", font = "button",
    text = "locale:ACQ_WAYPOINT", width = "fill", height = 22, order = 20, variant = "tertiary",
    visible = "acq.hasSelectedVendor",
    binding = { enabled = "acq.selectedVendorMappable" },
}
LC.widgets["acquisitionDetailPanel.showOnMapBtn"] = {
    tooltip = { recipe = "AcqVendorMap" },
    kind = "button", ["in"] = "acq.actionCol", font = "button",
    text = "locale:COMMON_MAP", width = "fill", height = 22, order = 30, variant = "tertiary",
    visible = "acq.hasSelectedVendor",
    binding = { enabled = "acq.selectedVendorMappable" },
}
-- Vendor note editbox (full row width). Grid/List toggles in acq.actionCol.viewToggles.
LC.widgets["acquisitionDetailPanel.vendorNote"] = {
    tooltip = false,
    kind = "editbox", ["in"] = "acq.vendorNoteRow", font = "body",
    text = "", height = 44, width = "fill", order = 10,
    multiline   = true,
    placeholder = "locale:ACQ_VENDOR_NOTE_PLACEHOLDER",
    binding = { text = "acq.selected.note" },
}
LC.widgets["acquisitionDetailPanel.itemsViewGridBtn"] = {
    tooltip = false,
    kind = "button", ["in"] = "acq.actionCol.viewToggles", font = "small",
    text = "locale:ACQ_ITEMS_VIEW_GRID", width = "fill", height = 22, order = 10, variant = "tertiary",
    binding = { active = "acq.isItemsView_grid" },
}
LC.widgets["acquisitionDetailPanel.itemsViewListBtn"] = {
    tooltip = false,
    kind = "button", ["in"] = "acq.actionCol.viewToggles", font = "small",
    text = "locale:ACQ_ITEMS_VIEW_LIST", width = "fill", height = 22, order = 20, variant = "tertiary",
    binding = { active = "acq.isItemsView_list" },
}
-- Subtitle: zone, faction, coords. role = "Text" explicit --
-- was {"dim"} which was nearly unreadable against the dark panel background.
LC.widgets["acquisitionDetailPanel.headerLine"] = {
    tooltip = false,
    kind = "label", role = "Text", ["in"] = "acq.detailBody", font = "body",
    text = "", height = 16, width = "fill", order = 12,
    binding = "acq.selected.headerLine",
}
-- Items area: cardGrid (grid mode) or scrollbox (list mode).
LC.widgets["acquisitionDetailPanel.itemTiles"] = {
    tooltip = false,
    kind = "cardGrid", ["in"] = "acq.itemList",
    binding = "acq.selected.items",
    cellKind    = "acqVendorItemTile",
    cellsPerRow = 7,
    cellSize    = 64,
    order = 10,
    visible = "acq.isItemsView_grid",
}
LC.widgets["acquisitionDetailPanel.itemList"] = {
    tooltip = false,
    kind = "scrollbox", ["in"] = "acq.itemList",
    binding = "acq.selected.listRows",   -- items + interleaved recipe rows
    rowKind = "acqVendorItemListRow",
    spacing = 1,
    order = 10,
    visible = "acq.isItemsView_list",
}
-- Map widget (left side of acq.mapRow).
LC.widgets["acquisitionDetailPanel.vendorMap"] = {
    tooltip = false,
    kind = "vendorMap", ["in"] = "acq.mapBody",
    order = 10,
    binding = { mapPoint = "acq.selected.mapPoint" },
}
-- SELECTED block: visibility cascades from the section -- child widgets ride the collapse.
LC.widgets["acquisitionDetailPanel.selectedName"] = {
    tooltip = false,
    kind = "label", ["in"] = "acq.actionCol.selectedBlock", font = "body",
    text = "", height = 42, width = 138, order = 10,    -- explicit width (fill didn't
    wrap = true,                                        -- explicit width; fill didn't propagate -> long names overflowed
    justifyV = "TOP",
    binding = "acq.selectedItem.name",
}
LC.widgets["acquisitionDetailPanel.selectedDetail"] = {
    tooltip = false,
    kind = "label", ["in"] = "acq.actionCol.selectedBlock", font = "caption",
    text = "", height = 72, width = 138, order = 20,   -- explicit width (fill didn't propagate);
    wrap = true,                                       -- explicit width; fill didn't propagate
    justifyV = "TOP",
    binding = "acq.selectedItem.compactDetail",
}
-- + Shopping list: adds selected item to active shopping list. Wired in HDGR_Controller_Acquisition.
LC.widgets["acquisitionDetailPanel.selectedAddToCartBtn"] = {
    tooltip = { recipe = "CartAddVendor" },
    kind = "button", ["in"] = "acq.actionCol.selectedBlock",
    font = "small", text = "locale:COMMON_ADD_SHOPPING", width = "fill", height = 20,
    order = 30, variant = "tertiary",
}

-- ===== Widgets -- dynamic (generated at load time) ===========================

-- Active-filter tags: one chip per axis, visible when filter is active.
-- ACTIVE_FILTER_TAGS is canonical -- one entry + selector triple + click handler per new axis.
local ACTIVE_FILTER_TAGS = {
    { axis = "search",    visibleSel = "acq.hasSearchFilter",    textSel = "acq.tagSearch"    },
    { axis = "faction",   visibleSel = "acq.hasFactionFilter",   textSel = "acq.tagFaction"   },
    { axis = "expansion", visibleSel = "acq.hasExpansionFilter", textSel = "acq.tagExpansion" },
    { axis = "zone",      visibleSel = "acq.hasZoneFilter",      textSel = "acq.tagZone"      },
    { axis = "rep",       visibleSel = "acq.hasRepFilter",       textSel = "acq.tagRep"       },
    { axis = "preset",    visibleSel = "acq.hasPresetFilter",    textSel = "acq.tagPreset"    },
    { axis = "missing",   visibleSel = "acq.hasMissingFilter",   textSel = "acq.tagMissing"   },
    { axis = "source",    visibleSel = "acq.hasSourceFilter",    textSel = "acq.tagSource"    },
    { axis = "currency",  visibleSel = "acq.hasCurrencyFilter",  textSel = "acq.tagCurrency"  },
}
for i, tag in ipairs(ACTIVE_FILTER_TAGS) do
    LC.widgets["acquisitionListPanel.tag_" .. tag.axis] = {
    tooltip = false,
        kind = "button", ["in"] = "acq.activeFiltersRow", font = "caption",
        text = "", width = "auto", height = 16, order = 20 + i, variant = "chip",
        binding = { text = tag.textSel },
        visible = tag.visibleSel,
        axis = tag.axis,
    }
end
LC._activeFilterTags = ACTIVE_FILTER_TAGS

-- Acquire preset chips: single-select. Generated from ACQ_PRESETS -- add/remove = one-line edit there.
-- `p.row` picks the strip; absent means row 1, so existing entries are untouched.
for i, p in ipairs(HDG.Constants.ACQ_PRESETS or {}) do
    LC.widgets["acquisitionListPanel.preset_" .. p.value] = {
        tooltip = { recipe = "AcqPreset_" .. p.value },
        kind = "button", font = "button",
        ["in"] = (p.row == 2) and "acq.presetStrip2" or "acq.presetStrip",
        text = p.label, width = "auto", height = 22, order = 10 + i, variant = "tertiary",
        binding = { active = "acq.preset.active_" .. p.value },
    }
end
-- Collection axis: vdivider + "Uncollected" checkbox (orthogonal to source; order 20+ = right of chips).
LC.widgets["acquisitionListPanel.presetDivider"] = {
    tooltip = false,
    kind = "vdivider", ["in"] = "acq.presetStrip",
    width = 1, height = 16, order = 20,
}
LC.widgets["acquisitionListPanel.missingToggle"] = {
    tooltip = { recipe = "AcqMissingToggle" },
    kind = "checkbox", ["in"] = "acq.presetStrip", font = "button",
    text = "locale:DECOR_UNCOLLECTED", width = 108, height = 22, order = 21,
    binding = { checked = "acq.missingOnly" },
}
-- Row 2's end mirrors row 1's: vdivider + Current zone. Not a preset -- one click
-- sets the Zone filter to where the player stands (ACQ_SET_ZONE_FILTER), and that
-- filter ANDs with whichever chip is lit. Greyed where HDG knows no vendors.
LC.widgets["acquisitionListPanel.zoneDivider"] = {
    tooltip = false,
    kind = "vdivider", ["in"] = "acq.presetStrip2",
    width = 1, height = 16, order = 20,
}
LC.widgets["acquisitionListPanel.currentZone"] = {
    tooltip = { recipe = "AcqCurrentZone" },
    kind = "button", ["in"] = "acq.presetStrip2", font = "button",
    text = "locale:ACQ_CURRENT_ZONE", width = "auto", height = 22, order = 21, variant = "tertiary",
    binding = { enabled = "acq.hasCurrentZones" },
}
