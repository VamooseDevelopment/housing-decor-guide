-- HDGR_LayoutConfig_StylesPages.lua
-- ============================================================================
-- Per-tab LayoutConfig file. Mutates HDG.LayoutConfig at file-load time
-- after the main UI/HDGR_LayoutConfig.lua has assembled the base table.
--
-- The Styles tab's two main pages, built with the Decor screen's kit (HDG.StageLayout,
-- HDGR_LayoutConfig_Decor.lua). The Curator, the Smart Set builder, Import and Export are
-- stylesPanel (HDGR_LayoutConfig_Styles.lua); one of the three shows at a time.
--   stylesBrowsePanel   every set as a card on a shelf
--   stylesSidePanel     an opened set: the list it came from
--   stylesFramePanel    the wooden frame round it, and the room behind its name
--   stylesStagePanel    its name, its parts and its decor
--   stylesPickPanel     along the foot: the picked piece
-- What shows is UI/HDGR_Selectors_StylesBrowse.lua and UI/HDGR_Selectors_StylesOpen.lua.

HDG = HDG or {}
local LC  = HDG.LayoutConfig
local C   = HDG.Constants
local G   = C.STYLE_STAGE
local S   = C.STYLE_SHELVES
local Kit = HDG.StageLayout
local _section, _button, _label, _spacer = Kit.Section, Kit.Button, Kit.Label, Kit.Spacer

local IS_OPEN = "styles.isView_detail"
local _panel = Kit.PanelsOf("styles")
_panel("stylesBrowsePanel", "body",  4, "styles.isView_landing")
_panel("stylesSidePanel",   "side",  4, IS_OPEN)
_panel("stylesFramePanel",  "frame", 6, IS_OPEN)
_panel("stylesStagePanel",  "stage", 14, IS_OPEN)
_panel("stylesPickPanel",   "foot",  24, "styles.open.hasPick")

-- ===== Browse ================================================================

Kit.Overlay("styles.browse", "stylesBrowsePanel", "panel", {})
_section("styles.browseBody", "styles.browse",     10, { layout = "vertical" })
_section("styles.browseHead", "styles.browseBody", 10, { layout = "horizontal", height = 44, gap = 5,
                                                         padding = { top = 0, right = S.PAD, bottom = 0, left = S.PAD } })
_section("styles.shelves",    "styles.browseBody", 20, { layout = "fill", chrome = "inset" })

for i, tab in ipairs(C.STYLE_TABS) do
    _button("stylesBrowsePanel.tab_" .. tab, "styles.browseHead", i, {
        tooltip = false, height = 26,
        binding = { text = "styles.tabText_" .. tab, active = "styles.landing.isFilter_" .. tab },
    })
end
LC.widgets["stylesBrowsePanel.search"] = {
    search = true,
    tooltip = false,
    kind = "editbox", ["in"] = "styles.browseHead", font = "body",
    height = 26, width = 220, order = 10,
    multiline = false,
    placeholder = "locale:STY_SEARCH_BROWSE",
    binding = { text = "styles.landing.search" },
}
_spacer("stylesBrowsePanel.headSpacer", "styles.browseHead", 20, "fill")
_button("stylesBrowsePanel.saveSnapshot", "styles.browseHead", 30, {
    tooltip = { recipe = "StylesSnapshot" }, height = 26, text = "locale:STY_SAVE_PLACED_DECOR",
    binding = { enabled = "styles.snapshot.canSave" },
})
_button("stylesBrowsePanel.openImport", "styles.browseHead", 40, { tooltip = false, height = 26, text = "locale:STY_IMPORT_BTN" })
_button("stylesBrowsePanel.openExport", "styles.browseHead", 50, { tooltip = false, height = 26, text = "locale:STY_EXPORT_BTN" })
LC.widgets["stylesBrowsePanel.shelves"] = {
    tooltip = false,
    kind = "scrollbox", ["in"] = "styles.shelves",
    binding = "styles.browse.rows", rowKind = "styleShelfRow", spacing = 0, order = 10,
    zebra = false,
}

-- ===== An opened set: the list beside it =====================================

Kit.Overlay("styles.side", "stylesSidePanel", "panel", {})
_section("styles.sideBody", "styles.side",     10, { layout = "vertical", padding = 8, gap = 7 })
_section("styles.sideHead", "styles.sideBody", 10, { layout = "horizontal", height = 24 })
_section("styles.sideFind", "styles.sideBody", 20, { layout = "horizontal", height = 24 })
_section("styles.sideName", "styles.sideBody", 30, { layout = "horizontal", height = 22 })
_section("styles.sideList", "styles.sideBody", 40, { layout = "fill", chrome = "inset" })
_button("stylesSidePanel.back", "styles.sideHead", 10, { tooltip = false, text = "locale:STY_ALL_STYLES" })
LC.widgets["stylesSidePanel.search"] = {
    search = true,
    tooltip = false,
    kind = "editbox", ["in"] = "styles.sideFind", font = "body",
    height = 24, width = "fill", order = 10,
    multiline = false,
    placeholder = "locale:STY_SEARCH_LIST",
    binding = { text = "styles.side.search" },
}
_label("stylesSidePanel.title", "styles.sideName", 10, {
    font = "subheading", role = "TextHeading", width = "fill", height = 20, binding = "styles.side.title",
})
LC.widgets["stylesSidePanel.list"] = {
    tooltip = false,
    kind = "scrollbox", ["in"] = "styles.sideList",
    binding = "styles.side.rows", rowKind = "styleSideRow", spacing = 1, order = 10,
    selection = { deselectable = false },
}

-- ===== An opened set: its room and its name ==================================

local FRAME = 6   -- of the carved frame that covers what is behind it
_section("styles.frame", "stylesFramePanel", 10, { layout = "fill" })
for i, look in ipairs({ "panel", "page" }) do
    LC.widgets["stylesFramePanel." .. look .. "Backing"] = {
        tooltip = false, kind = "backing", look = look, ["in"] = "styles.frame", order = i,
    }
end
_section("styles.banner", "styles.frame", 10, { layout = "vertical", padding = { top = FRAME, right = FRAME, bottom = 0, left = FRAME } })
LC.widgets["stylesFramePanel.scene"] = {
    tooltip = false, kind = "styleScene", ["in"] = "styles.banner",
    width = "fill", height = G.BANNER - FRAME, order = 10,
    binding = { scene = "styles.open.scene" },
}

local TOP, SIDE = 17, 16
local HEAD_PAD = { top = 0, right = 4, bottom = 0, left = 8 }   -- the words stand clear of the corner; the decor doesn't need to
_section("styles.stage", "stylesStagePanel", 10, { layout = "vertical", gap = "sm",
                                                   padding = { top = TOP, right = SIDE, bottom = SIDE, left = SIDE } })
_section("styles.head",    "styles.stage", 10, { layout = "vertical", height = G.HEAD - TOP, gap = "sm", padding = HEAD_PAD })
_section("styles.nameRow", "styles.head",  10, { layout = "horizontal", height = 26, gap = 5 })
_section("styles.words",   "styles.head",  20, { layout = "horizontal", height = 68 })
_section("styles.source",  "styles.head",  30, { layout = "horizontal", height = 22, visible = "styles.detail.hasSourceUrl" })
_section("styles.parts",   "styles.stage", 20, { layout = "horizontal", height = "content", visible = "styles.open.hasParts", padding = HEAD_PAD })
_section("styles.haveRow", "styles.stage", 30, { layout = "horizontal", height = 26, gap = 8, padding = HEAD_PAD })
_section("styles.decor",   "styles.stage", 40, { layout = "fill", padding = 6, chrome = "inset" })

_label("stylesStagePanel.title", "styles.nameRow", 10, {
    font = "title", role = "HeadingOnPicture", width = "fill", height = 26, wrap = false, shrink = 12, binding = "styles.open.name",
})
for i, btn in ipairs({
    { "editBtn",     "STY_EDIT",      "styles.open.isStyle" },
    { "categoryBtn", "STY_CATEGORY",  "styles.open.isStyle", { recipe = "StylesCategoryFile" } },
    { "exportBtn",   "COMMON_EXPORT" },
    { "deleteBtn",   "COMMON_DELETE", "styles.open.isMine" },
}) do
    _button("stylesStagePanel." .. btn[1], "styles.nameRow", 10 + i * 10, {
        tooltip = btn[4] or false, text = "locale:" .. btn[2], visible = btn[3],
        binding = btn[1] == "exportBtn" and { enabled = "styles.open.canExport" } or nil,
    })
end
_label("stylesStagePanel.description", "styles.words", 10, {
    font = "body", role = "TextOnPicture", justifyV = "TOP", wrap = true, width = 352, height = 68, binding = "styles.open.description",
})
_button("stylesStagePanel.sourceLink", "styles.source", 10, {
    tooltip = false, font = "small", height = 22, binding = { text = "styles.detail.sourceButtonText" },
})

-- ===== An opened set: its decor ==============================================

LC.widgets["stylesStagePanel.parts"] = {
    tooltip = false,
    kind = "chipStrip", skin = "Bare", ["in"] = "styles.parts", cellKind = "stylePartChip",
    width = "fill", height = "auto", order = 10,
    binding = "styles.open.partChips",
}
_label("stylesStagePanel.progress", "styles.haveRow", 10, {
    font = "body", width = "auto", height = 20, wrap = false, binding = "styles.open.progress",
})
_button("stylesStagePanel.addMissing", "styles.haveRow", 20, {
    tooltip = false, font = "small", variant = "primary", height = 22, visible = "styles.open.hasMissing",
    binding = { text = "styles.open.missingText", active = "styles.open.isMissingListed" },
})
_spacer("stylesStagePanel.haveSpacer", "styles.haveRow", 15, "fill")
LC.widgets["stylesStagePanel.uncollected"] = {
    tooltip = false,
    kind = "checkbox", ["in"] = "styles.haveRow", font = "small", checkSize = 20,
    text = "locale:DECOR_UNCOLLECTED", width = "auto", height = 20, order = 40,
    binding = { checked = "styles.open.isUncollected" },
}
LC.widgets["stylesStagePanel.search"] = {
    search = true,
    tooltip = false,
    kind = "editbox", ["in"] = "styles.haveRow", font = "body",
    height = 24, width = 150, order = 50,
    multiline = false,
    placeholder = "locale:STY_SEARCH_IN",
    binding = { text = "styles.open.search" },
}
LC.widgets["stylesStagePanel.pieces"] = {
    tooltip = false,
    kind = "cardGrid", ["in"] = "styles.decor",
    binding = "styles.open.cells", cellKind = "stylePiece",
    cellSize = G.CELL, cellHeight = G.CELL_HEIGHT, cellSpacing = 5, rowSpacing = 5, fixedGutter = true,
    order = 10,
}

-- ===== The box along the foot ================================================

Kit.Overlay("styles.pick", "stylesPickPanel", "plaque", { padding = { top = 0, right = 16, bottom = 15, left = 16 } })
_section("styles.pickRow",     "styles.pick",     10, { layout = "horizontal", padding = 13, gap = 14 })
_section("styles.pickBody",    "styles.pickRow",  20, { layout = "vertical", gap = "sm" })
_section("styles.pickHead",    "styles.pickBody", 10, { layout = "horizontal", height = 22, gap = 8 })
_section("styles.pickActions", "styles.pickBody", 30, { layout = "horizontal", height = 24, gap = 5 })
LC.widgets["stylesPickPanel.picture"] = {
    tooltip = false,
    kind = "pictureWall", ["in"] = "styles.pickRow", cellKind = "stylePickPicture", gap = 0,
    width = G.PICTURE, height = G.PICTURE, order = 10,
    binding = "styles.open.pickPictures",
}
_label("stylesPickPanel.name", "styles.pickHead", 10, {
    font = "subheading", role = "TextHeading", width = "fill", height = 22, wrap = false, shrink = 11, binding = "styles.open.pickName",
})
_button("stylesPickPanel.hideBtn", "styles.pickHead", 20, { tooltip = false, font = "small", height = 22, text = "locale:DECOR_HOW_HIDE" })
_label("stylesPickPanel.detail", "styles.pickBody", 20, {
    font = "body", justifyV = "TOP", wrap = true, width = "fill", height = "fill", binding = "styles.open.pickDetail",
})
_button("stylesPickPanel.addToCartBtn", "styles.pickActions", 10, {
    tooltip = false, font = "small", variant = "primary",
    text = "locale:COMMON_ADD_SHOPPING", binding = { active = "styles.open.isPickListed" },   -- another copy each click
})
_button("stylesPickPanel.showInDecorBtn", "styles.pickActions", 20, { tooltip = false, font = "small", text = "locale:ACQ_SHOW_IN_DECOR" })
