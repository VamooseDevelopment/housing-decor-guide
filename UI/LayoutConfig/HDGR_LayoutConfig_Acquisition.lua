-- HDGR_LayoutConfig_Acquisition.lua
-- ============================================================================
-- Per-tab LayoutConfig file. Mutates HDG.LayoutConfig at file-load time
-- after the main UI/HDGR_LayoutConfig.lua has assembled the base table.
--
-- Shop by Vendor, in the Decor screen's shape and built with its kit (HDG.StageLayout,
-- HDGR_LayoutConfig_Decor.lua): the vendors and their filters on the left, the chosen
-- vendor on the right.
--   acquisitionListPanel     Filters, the search, the vendors, the map buttons
--   acquisitionFramePanel    the wooden frame, round the whole right side
--   acquisitionDetailPanel   the vendor: name, facts, note, what it sells
--   acquisitionPickPanel     along the foot: its zone's map and the picked piece
--   acquisitionBarPanel      the filter menus, over the top
-- What shows when, and the sizes that move, are UI/HDGR_Selectors_Acquisition.lua.

HDG = HDG or {}
local LC    = HDG.LayoutConfig
local C     = HDG.Constants
local STAGE = C.DECOR_STAGE
local V     = C.VENDOR_STAGE
local Kit   = HDG.StageLayout
local _section, _button, _label, _spacer = Kit.Section, Kit.Button, Kit.Label, Kit.Spacer

-- ===== View ==================================================================

LC.window.views.acquisition = {
    controllers = { "acquisition" },
    width    = C.SCREEN.WIDTH,
    height   = C.SCREEN.HEIGHT,
    -- Static fallbacks; the selector gives the bar and the box their heights.
    columns  = { STAGE.LIST_WIDTH, "fill" },
    rows     = { 0, "fill", V.PICK },
    dynamicRows = "acq.gridRows",
    cells    = {
        side   = { col = 1, row = 1, colSpan = 1, rowSpan = 3 },
        bar    = { col = 2, row = 1, colSpan = 1, rowSpan = 1 },
        frame  = { col = 2, row = 2, colSpan = 1, rowSpan = 2 },
        vendor = { col = 2, row = 2, colSpan = 1, rowSpan = 1 },
        foot   = { col = 2, row = 3, colSpan = 1, rowSpan = 1 },
    },
}

local _panel = Kit.PanelsOf("acquisition")
_panel("acquisitionListPanel",   "side",   4)
_panel("acquisitionFramePanel",  "frame",  6)
_panel("acquisitionDetailPanel", "vendor", 14)
_panel("acquisitionPickPanel",   "foot",   24)
_panel("acquisitionBarPanel",    "bar",    30, "acq.isMenusOpen")

-- ===== The side: filters =====================================================

Kit.Overlay("acq.side", "acquisitionListPanel", "panel", {})
_section("acq.sideBody",   "acq.side",       10, { layout = "vertical", padding = 8, gap = 7 })
_section("acq.head",       "acq.sideBody",   10, { layout = "horizontal", height = 24, gap = 5 })
_section("acq.finder",     "acq.sideBody",   20, { layout = "fill", height = "content" })
_section("acq.finderBody", "acq.finder",     10, { layout = "vertical", height = "content", padding = 5, gap = "sm" })
_section("acq.quick",      "acq.finderBody", 20, { layout = "horizontal", height = 22, gap = 6 })
_section("acq.picked",     "acq.finderBody", 30, { layout = "horizontal", height = "content", visible = "acq.hasChips" })
_section("acq.listHead",   "acq.sideBody",   30, { layout = "horizontal", height = 24 })
_section("acq.list",       "acq.sideBody",   40, { layout = "fill", chrome = "inset" })
_section("acq.sideFoot",   "acq.sideBody",   50, { layout = "horizontal", height = 24, gap = 5 })

_label("acquisitionListPanel.title", "acq.head", 10, {
    font = "heading", role = "TextHeading", text = "locale:ACQ_VIEW_VENDORS", width = "fill", height = 24, wrap = false,
})
LC.widgets["acquisitionListPanel.filtersBtn"] = {
    tooltip = false,
    kind = "setButton", ["in"] = "acq.head", font = "button",
    text = "locale:PETS_FILTERS", width = 112, height = 24, order = 20,
    binding = { open = "acq.isMenusOpen", count = "acq.menuTickCount" },
}

LC.widgets["acquisitionListPanel.blockBacking"] = {
    tooltip = false, kind = "backing", look = "block", ["in"] = "acq.finder", order = 1,
    binding = { active = "acq.filterActive" },
}
LC.widgets["acquisitionListPanel.search"] = {
    search = true,
    tooltip = false,
    kind = "editbox", ["in"] = "acq.finderBody", font = "body",
    height = 24, width = "fill", order = 10,
    multiline = false,
    placeholder = "locale:ACQ_SEARCH_PLACEHOLDER",
    binding = { text = "acq.filterQuery" },
}
LC.widgets["acquisitionListPanel.uncollected"] = {
    tooltip = false,
    kind = "checkbox", ["in"] = "acq.quick", font = "small", checkSize = 20,
    text = "locale:DECOR_UNCOLLECTED", width = "auto", height = 20, order = 10,
    binding = { checked = "acq.isUncollected" },
}
LC.widgets["acquisitionListPanel.currentZone"] = {
    tooltip = { recipe = "AcqCurrentZone" },
    kind = "checkbox", ["in"] = "acq.quick", font = "small", checkSize = 20,
    text = "locale:ACQ_CURRENT_ZONE", width = "auto", height = 20, order = 20,
    binding = { checked = "acq.isInCurrentZone" },
}
_spacer("acquisitionListPanel.quickSpacer", "acq.quick", 30, "fill")
Kit.ClearAll("acquisitionListPanel", "acq.quick", 40, { visible = "acq.filterActive" })
LC.widgets["acquisitionListPanel.chips"] = {
    tooltip = false,
    kind = "chipStrip", skin = "Bare", ["in"] = "acq.picked", cellKind = "vendorFilterChip",
    width = "fill", height = "auto", order = 10,
    binding = "acq.chips",
}

-- ===== The side: the vendors =================================================

_label("acquisitionListPanel.count", "acq.listHead", 10, {
    font = "subheading", width = "fill", height = 20, binding = "acq.countLabel",
})
LC.widgets["acquisitionListPanel.vendorList"] = {
    tooltip = false,
    kind = "scrollbox", ["in"] = "acq.list",
    binding = "acq.vendorRows", rowKind = "acqVendorRow", spacing = 1, order = 10,
    selection = { deselectable = false },
}
_section("acq.listBlank", "acq.list", 30, {
    layout = "vertical", visible = "acq.blankVendor",
    padding = { top = 90, right = 16, bottom = 0, left = 16 },
})
_label("acquisitionListPanel.blankLabel", "acq.listBlank", 10, {
    text = "locale:ACQ_BLANK_VENDOR", font = "body", justifyH = "CENTER", wrap = true, width = "fill", height = 50,
})
-- "Map 47 vendors": what the filters leave, pinned together.
_button("acquisitionListPanel.mapAllBtn", "acq.sideFoot", 10, {
    tooltip = false, width = "fill", binding = { text = "acq.mapAllLabel" }, visible = "acq.hasResults",
})
_button("acquisitionListPanel.clearPinsBtn", "acq.sideFoot", 20, {
    tooltip = { recipe = "WarnClearPins" }, width = "fill", text = "locale:COMMON_CLEAR_PINS",
})

-- ===== The Filters bar =======================================================

Kit.Overlay("acq.bar", "acquisitionBarPanel", "gilt", {})
_section("acq.barBody", "acq.bar",     10, { layout = "vertical", padding = 10 })
_section("acq.barRow",  "acq.barBody", 10, { layout = "horizontal", height = 24, gap = "sm" })
for i, menu in ipairs(C.VENDOR_FILTER_MENUS) do
    LC.widgets["acquisitionBarPanel.filterMenu_" .. menu.id] = {
        tooltip = false,
        kind = "dropdown", ["in"] = "acq.barRow", variant = "menu", multi = true, font = "button",
        width = "fill", height = 24, order = i,
        placeholder = "locale:" .. menu.label,
        -- Named, not bound: read when the menu opens.
        rows      = "acq.filterMenu_" .. menu.id,
        ticks     = "acq.ticks",
        counts    = "acq.filterCounts_" .. menu.id,
        scroll    = true,
        find      = menu.find and "locale:" .. menu.find,
        menuWidth = menu.wide and 262 or 200,
        binding   = { count = "acq.filterMenuCount_" .. menu.id },
        dispatch  = { type = "ACQ_TOGGLE_FILTER", payloadKey = "tick" },
    }
end

-- ===== The chosen vendor =====================================================

_section("acq.frame", "acquisitionFramePanel", 10, { layout = "fill" })
for i, look in ipairs({ "panel", "page" }) do
    LC.widgets["acquisitionFramePanel." .. look .. "Backing"] = {
        tooltip = false, kind = "backing", look = look, ["in"] = "acq.frame", order = i,
    }
end

local HEAD_PAD = { top = 0, right = 4, bottom = 0, left = 8 }   -- the words stand clear of the corner; the goods don't need to
_section("acq.vendor",  "acquisitionDetailPanel", 10, { layout = "vertical", gap = "sm",
                                                        padding = { top = 17, right = 16, bottom = 4, left = 16 } })
_section("acq.nameRow",  "acq.vendor", 10, { layout = "horizontal", height = 26, gap = 6, padding = HEAD_PAD })
_section("acq.factsRow", "acq.vendor", 20, { layout = "horizontal", height = 16, padding = HEAD_PAD })
_section("acq.haveRow",  "acq.vendor", 30, { layout = "horizontal", height = 24, gap = 0, padding = HEAD_PAD,
                                             visible = "acq.hasSelectedVendor" })
_section("acq.curatedRow",  "acq.vendor", 40, { layout = "horizontal", height = 16, padding = HEAD_PAD, visible = "acq.showCuratedNote" })
_section("acq.noteLineRow", "acq.vendor", 50, { layout = "horizontal", height = 16, padding = HEAD_PAD, visible = "acq.showNoteLine" })
_section("acq.noteBoxRow",  "acq.vendor", 60, { layout = "horizontal", height = V.NOTE_BOX, visible = "acq.isNoteOpen" })
_section("acq.goods",       "acq.vendor", 70, { layout = "fill", padding = 6, chrome = "inset", visible = "acq.hasSelectedVendor" })

_label("acquisitionDetailPanel.title", "acq.nameRow", 10, {
    font = "title", role = "TextHeading", width = "fill", height = 26, wrap = false, shrink = 12,
    binding = "acq.selected.title",
})
-- Greyed, with a why-tooltip, for a vendor with no location yet (owner 2026-10-15).
_button("acquisitionDetailPanel.waypointBtn", "acq.nameRow", 20, {
    tooltip = { recipe = "AcqVendorWay" }, text = "locale:ACQ_WAYPOINT",
    binding = { enabled = "acq.selectedVendorMappable" }, visible = "acq.hasSelectedVendor",
})
_button("acquisitionDetailPanel.showOnMapBtn", "acq.nameRow", 30, {
    tooltip = { recipe = "AcqVendorMap" }, text = "locale:COMMON_MAP",
    binding = { enabled = "acq.selectedVendorMappable" }, visible = "acq.hasSelectedVendor",
})
_button("acquisitionDetailPanel.noteBtn", "acq.nameRow", 40, {
    tooltip = false, text = "locale:DECOR_NOTE_BTN", binding = { active = "acq.isNoteOpen" }, visible = "acq.hasSelectedNpc",
})
_button("acquisitionDetailPanel.wowheadBtn", "acq.nameRow", 50, {
    tooltip = { recipe = "WowheadLink" }, text = "locale:COMMON_WOWHEAD", visible = "acq.hasSelectedNpc",
})
_label("acquisitionDetailPanel.facts", "acq.factsRow", 10, {
    font = "body", width = "fill", height = 16, wrap = false, binding = "acq.selected.facts",
})
_label("acquisitionDetailPanel.progress", "acq.haveRow", 10, {
    font = "body", width = "fill", height = 20, wrap = false, binding = "acq.selected.progress",
})
for i, view in ipairs({ { "itemsViewListBtn", "names", "list" }, { "itemsViewGridBtn", "pictures", "grid" } }) do
    LC.widgets["acquisitionDetailPanel." .. view[1]] = {
        tooltip = { recipe = view[2] == "names" and "AcqGoodsList" or "AcqGoodsPictures" },
        kind = "glyphButton", ["in"] = "acq.haveRow", glyph = view[2],
        width = 26, height = 24, order = 20 + i,
        binding = { active = "acq.isItemsView_" .. view[3] },
    }
end
_label("acquisitionDetailPanel.curatedNote", "acq.curatedRow", 10, {
    font = "body", width = "fill", height = 16, wrap = false, binding = "acq.selected.curatedNote",
})
_label("acquisitionDetailPanel.noteLine", "acq.noteLineRow", 10, {
    font = "body", width = "fill", height = 16, wrap = false, binding = "acq.noteLine",
})
LC.widgets["acquisitionDetailPanel.vendorNote"] = {
    tooltip = false,
    kind = "editbox", ["in"] = "acq.noteBoxRow", font = "body",
    height = V.NOTE_BOX - 4, width = "fill", order = 10,
    multiline   = true,
    placeholder = "locale:ACQ_VENDOR_NOTE_PLACEHOLDER",
    binding = { text = "acq.selected.note" },
}

-- What it sells, as pictures or as a list; its recipes are lines in both.
LC.widgets["acquisitionDetailPanel.itemTiles"] = {
    tooltip = false,
    kind = "cardGrid", ["in"] = "acq.goods",
    binding = "acq.selected.pictures", cellKind = "acqVendorItemTile",
    cellSize = V.CELL, cellHeight = V.CELL_HEIGHT, cellSpacing = 5, rowSpacing = 5, fixedGutter = true,
    order = 10,
    visible = "acq.isItemsView_grid",
}
LC.widgets["acquisitionDetailPanel.itemList"] = {
    tooltip = false,
    kind = "scrollbox", ["in"] = "acq.goods",
    binding = "acq.selected.listRows", rowKind = "acqVendorItemListRow", spacing = 1,
    order = 20,
    visible = "acq.isItemsView_list",
}

-- ===== The box along the foot ================================================

Kit.Overlay("acq.pick", "acquisitionPickPanel", "plaque", { padding = { top = 0, right = 16, bottom = 15, left = 16 } })
_section("acq.pickOpen",   "acq.pick", 10, { layout = "horizontal", padding = 13, gap = 14, visible = "acq.isPickOpen" })
_section("acq.pickFolded", "acq.pick", 20, { layout = "horizontal", padding = 13, gap = 8,  visible = "acq.isPickFolded" })
_label("acquisitionPickPanel.foldedText", "acq.pickFolded", 10, {
    font = "subheading", role = "TextHeading", width = "fill", height = 22, wrap = false, binding = "acq.pick.foldedText",
})
_button("acquisitionPickPanel.showBtn", "acq.pickFolded", 20, {
    tooltip = false, font = "small", height = 22, binding = { text = "acq.pick.foldText" },
})

LC.widgets["acquisitionDetailPanel.vendorMap"] = {
    tooltip = false,
    kind = "vendorMap", ["in"] = "acq.pickOpen",
    width = V.MAP_WIDTH, height = V.PICTURE, order = 10,
    binding = { mapPoint = "acq.selected.mapPoint" },
}
LC.widgets["acquisitionPickPanel.picture"] = {
    tooltip = false,
    kind = "pictureWall", ["in"] = "acq.pickOpen", cellKind = "acqPickPicture", gap = 0,
    width = V.PICTURE, height = V.PICTURE, order = 20,
    binding = "acq.pick.pictures", visible = "acq.showPickPicture",
}
_section("acq.pickBody",    "acq.pickOpen", 30, { layout = "vertical", gap = "sm" })
_section("acq.pickHead",    "acq.pickBody", 10, { layout = "horizontal", height = 22, gap = 8 })
_section("acq.pickActions", "acq.pickBody", 30, { layout = "horizontal", height = 24, gap = 5, visible = "acq.hasSelectedItem" })
_label("acquisitionDetailPanel.selectedName", "acq.pickHead", 10, {
    font = "subheading", role = "TextHeading", width = "fill", height = 22, wrap = false, shrink = 11,
    binding = "acq.selectedItem.name",
})
_button("acquisitionPickPanel.hideBtn", "acq.pickHead", 20, {
    tooltip = false, font = "small", height = 22, binding = { text = "acq.pick.foldText" },
})
_label("acquisitionDetailPanel.selectedDetail", "acq.pickBody", 20, {
    font = "body", justifyV = "TOP", wrap = true, width = "fill", height = "fill", binding = "acq.selectedItem.compactDetail",
})
_button("acquisitionDetailPanel.selectedAddToCartBtn", "acq.pickActions", 10, {
    tooltip = { recipe = "CartAddVendor" }, font = "small", variant = "primary",
    text = "locale:COMMON_ADD_SHOPPING", binding = { active = "acq.isPickOnShoppingList" },   -- another copy each click
})
_button("acquisitionPickPanel.showInDecorBtn", "acq.pickActions", 20, {
    tooltip = false, font = "small", text = "locale:ACQ_SHOW_IN_DECOR",
})
