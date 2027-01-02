-- HDGR_LayoutConfig_DecorQuests.lua
-- ============================================================================
-- Per-tab LayoutConfig file. Mutates HDG.LayoutConfig at file-load time after
-- the main UI/HDGR_LayoutConfig.lua has assembled the base table.
--
-- Decor Quests: every decor a quest gives, and the quests that lead to it. In Recipe
-- Sources' shape and built with the same kit (HDG.StageLayout, HDGR_LayoutConfig_Decor.lua).
--   decorQuestsListPanel    By Decor | By Chain | By Zone, the filters, the list, the map buttons
--   decorQuestsFramePanel   the wooden frame, and the room the decor stands in
--   decorQuestsPagePanel    the name; By Chain, the chain's decor in pictures
--   decorQuestsBoxPanel     at the right: the quests in order, or what each character did
--   decorQuestsPickPanel    along the foot: the quest to head for, or what is left to do
--   decorQuestsBarPanel     the filter menus, over the top
-- What shows when, and the sizes that move, are UI/HDGR_Selectors_QuestPages.lua. By Zone
-- has panels of its own in the same cells: HDGR_LayoutConfig_QuestZones.lua.

HDG = HDG or {}
local LC    = HDG.LayoutConfig
local C     = HDG.Constants
local STAGE = C.DECOR_STAGE
local ROOM  = C.RECIPE_STAGE   -- the frame and the map are Recipe Sources'
local P     = C.QUEST_STAGE
local Kit   = HDG.StageLayout
local _section, _button, _label, _spacer = Kit.Section, Kit.Button, Kit.Label, Kit.Spacer

-- ===== View ==================================================================

LC.window.views.decorQuests = {
    controllers = { "decorQuests", "questZones" },
    width    = C.SCREEN.WIDTH,
    height   = C.SCREEN.HEIGHT,
    -- Static fallbacks; the selector gives the bar and the two boxes their heights.
    columns  = { STAGE.LIST_WIDTH, "fill", P.BOX_WIDTH, P.BOX_RIGHT - 4 },   -- the window's own gap makes up the rest
    rows     = { 0, P.BOX_TOP, 200, "fill", P.PICK_BODY + P.PICK_PAD },
    dynamicRows = "decorQuests.gridRows",
    cells    = {
        side  = { col = 1, row = 1, colSpan = 1, rowSpan = 5 },
        bar   = { col = 2, row = 1, colSpan = 3, rowSpan = 1 },
        frame = { col = 2, row = 2, colSpan = 3, rowSpan = 4 },
        page  = { col = 2, row = 2, colSpan = 3, rowSpan = 3 },
        box   = { col = 3, row = 3, colSpan = 1, rowSpan = 1 },
        foot  = { col = 2, row = 5, colSpan = 3, rowSpan = 1 },
    },
}

local _panel = Kit.PanelsOf("decorQuests")
_panel("decorQuestsListPanel",  "side",  4)
_panel("decorQuestsFramePanel", "frame", 6)
_panel("decorQuestsPagePanel",  "page",  14, "decorQuests.hasPick")
_panel("decorQuestsBoxPanel",   "box",   24, "decorQuests.showBox")
_panel("decorQuestsPickPanel",  "foot",  24, "decorQuests.hasPick")
_panel("decorQuestsBarPanel",   "bar",   30, "decorQuests.menusOpen")

-- ===== The side: filters =====================================================

Kit.Overlay("dq.side", "decorQuestsListPanel", "panel", {})
_section("dq.sideBody",   "dq.side",       10, { layout = "vertical", padding = 8, gap = 7 })
_section("dq.head",       "dq.sideBody",   10, { layout = "horizontal", height = 24, gap = 5 })
_section("dq.modes",      "dq.sideBody",   20, { layout = "horizontal", height = 24, gap = 0 })
_section("dq.finder",     "dq.sideBody",   30, { layout = "fill", height = "content" })
_section("dq.finderBody", "dq.finder",     10, { layout = "vertical", height = "content", padding = 5, gap = "sm" })
_section("dq.quick",      "dq.finderBody", 20, { layout = "horizontal", height = 22, gap = 6 })
_section("dq.picked",     "dq.finderBody", 30, { layout = "horizontal", height = "content", visible = "decorQuests.hasChips" })
_section("dq.listHead",   "dq.sideBody",   40, { layout = "horizontal", height = 24, gap = 6 })
_section("dq.list",       "dq.sideBody",   50, { layout = "fill", chrome = "inset" })
_section("dq.sideFoot",   "dq.sideBody",   60, { layout = "horizontal", height = 24, gap = 5 })

_label("decorQuestsListPanel.title", "dq.head", 10, {
    font = "heading", role = "TextHeading", text = "locale:DQ_TITLE", width = "fill", height = 24, wrap = false,
})
LC.widgets["decorQuestsListPanel.filtersBtn"] = {
    tooltip = false,
    kind = "setButton", ["in"] = "dq.head", font = "button",
    text = "locale:PETS_FILTERS", width = 112, height = 24, order = 20,
    binding = { open = "decorQuests.menusOpen", count = "decorQuests.menuTickCount" },
}
for i, mode in ipairs({ "decor", "chain", "zone" }) do
    _button("decorQuestsListPanel.mode_" .. mode, "dq.modes", i, {
        tooltip = false, text = "locale:DQ_BY_" .. mode:upper(), width = "fill",
        binding = { active = "decorQuests.isViewMode_" .. mode },
    })
end

LC.widgets["decorQuestsListPanel.blockBacking"] = {
    tooltip = false, kind = "backing", look = "block", ["in"] = "dq.finder", order = 1,
    binding = { active = "decorQuests.filterActive" },
}
LC.widgets["decorQuestsListPanel.search"] = {
    search = true,
    tooltip = false,
    kind = "editbox", ["in"] = "dq.finderBody", font = "body",
    height = 24, width = "fill", order = 10,
    multiline = false,
    placeholder = "locale:DQ_SEARCH_PLACEHOLDER",
    binding = { text = "decorQuests.searchQuery" },
}
LC.widgets["decorQuestsListPanel.todo"] = {
    tooltip = { recipe = "DqTodo" },
    kind = "checkbox", ["in"] = "dq.quick", font = "small", checkSize = 20,
    text = "locale:DQ_TODO", width = "auto", height = 20, order = 10,
    binding = { checked = "decorQuests.todo" },
}
LC.widgets["decorQuestsListPanel.currentZone"] = {
    tooltip = { recipe = "DqCurrentZone" },
    kind = "checkbox", ["in"] = "dq.quick", font = "small", checkSize = 20,
    text = "locale:ACQ_CURRENT_ZONE", width = "auto", height = 20, order = 20,
    binding = { checked = "decorQuests.inCurrentZone" }, visible = "decorQuests.hasCurrentZone",
}
_spacer("decorQuestsListPanel.quickSpacer", "dq.quick", 30, "fill")
Kit.ClearAll("decorQuestsListPanel", "dq.quick", 40, { visible = "decorQuests.filterActive" })
LC.widgets["decorQuestsListPanel.chips"] = {
    tooltip = false,
    kind = "chipStrip", skin = "Bare", ["in"] = "dq.picked", cellKind = "questFilterChip",
    width = "fill", height = "auto", order = 10,
    binding = "decorQuests.chips",
}

-- ===== The side: the list ====================================================

_label("decorQuestsListPanel.count", "dq.listHead", 10, {
    font = "subheading", width = "fill", height = 20, wrap = false, binding = "decorQuests.countLabel",
})
_label("decorQuestsListPanel.collected", "dq.listHead", 20, {
    font = "body", width = "auto", height = 20, justifyH = "RIGHT", binding = "decorQuests.collectedLabel",
})
for i, mode in ipairs({ "decor", "chain" }) do
    LC.widgets["decorQuestsListPanel." .. mode .. "List"] = {
        tooltip = false,
        kind = "scrollbox", ["in"] = "dq.list",
        binding = "decorQuests." .. mode .. "Rows", rowKind = "decorQuestsListRow", spacing = 1, order = i,
        selection = { deselectable = false },
        visible = "decorQuests.isViewMode_" .. mode,
    }
end
_section("dq.listBlank", "dq.list", 30, {
    layout = "vertical", visible = "decorQuests.isBlank",
    padding = { top = 90, right = 16, bottom = 0, left = 16 },
})
_label("decorQuestsListPanel.blankLabel", "dq.listBlank", 10, {
    font = "body", justifyH = "CENTER", wrap = true, width = "fill", height = 50, binding = "decorQuests.blankText",
})
_button("decorQuestsListPanel.mapAllBtn", "dq.sideFoot", 10, {
    tooltip = { recipe = "DqMapAll" }, font = "small", width = "fill",
    binding = { text = "decorQuests.mapAllLabel" }, visible = "decorQuests.hasMappable",
})
_button("decorQuestsListPanel.clearPinsBtn", "dq.sideFoot", 20, {
    tooltip = { recipe = "WarnClearPins" }, font = "small", width = "fill", text = "locale:COMMON_CLEAR_PINS",
})
_button("decorQuestsListPanel.trackerBtn", "dq.sideFoot", 30, {
    tooltip = false, font = "small", width = "fill", text = "locale:DQ_TRACKER_TITLE",
    binding = { active = "decorQuests.trackerShown" },
})

-- ===== The Filters bar =======================================================

Kit.Overlay("dq.bar", "decorQuestsBarPanel", "gilt", {})
_section("dq.barBody", "dq.bar",     10, { layout = "vertical", padding = 10 })
_section("dq.barRow",  "dq.barBody", 10, { layout = "horizontal", height = 24, gap = "sm" })
for i, menu in ipairs(C.DQ_FILTER_MENUS) do
    LC.widgets["decorQuestsBarPanel.filterMenu_" .. menu.id] = {
        tooltip = false,
        kind = "dropdown", ["in"] = "dq.barRow", variant = "menu", multi = true, font = "button",
        width = "fill", height = 24, order = i,
        placeholder = "locale:" .. menu.label,
        -- Named, not bound: read when the menu opens.
        rows      = "decorQuests.filterMenu_" .. menu.id,
        ticks     = "decorQuests.ticks",
        counts    = "decorQuests.filterCounts_" .. menu.id,
        scroll    = true,
        find      = menu.find and "locale:" .. menu.find,
        menuWidth = menu.wide and 262 or 200,
        binding   = { count = "decorQuests.filterMenuCount_" .. menu.id },
        dispatch  = { type = "DQ_TOGGLE_FILTER", payloadKey = "tick" },
    }
end

-- ===== The frame, and the room ===============================================

_section("dq.frame", "decorQuestsFramePanel", 10, { layout = "fill" })
for i, look in ipairs({ "panel", "page" }) do
    LC.widgets["decorQuestsFramePanel." .. look .. "Backing"] = {
        tooltip = false, kind = "backing", look = look, ["in"] = "dq.frame", order = i,
    }
end
_section("dq.room", "dq.frame", 10, { layout = "fill", padding = ROOM.FRAME, visible = "decorQuests.showRoom" })
LC.widgets["decorQuestsFramePanel.scene"] = {
    tooltip = false, kind = "recipeScene", ["in"] = "dq.room", order = 10,
    binding = { scene = "decorQuests.scene" },
}

-- ===== The page ==============================================================

_section("dq.page",      "decorQuestsPagePanel", 10, { layout = "vertical", gap = "sm", padding = { top = 17, right = 16, bottom = P.TILES_FOOT, left = 16 } })
_section("dq.pageName",  "dq.page", 10, { layout = "horizontal", height = 26, gap = 6, padding = { top = 0, right = 4, bottom = 0, left = 8 } })
_section("dq.pageWords", "dq.page", 20, { layout = "vertical", height = 38, gap = "sm", padding = { top = 0, right = P.BOX_WIDTH, bottom = 0, left = 8 } })
_section("dq.tiles",     "dq.page", 30, { layout = "horizontal", visible = "decorQuests.showTiles", padding = { top = 3, right = 0, bottom = 0, left = 4 } })
_label("decorQuestsPagePanel.title", "dq.pageName", 10, {
    font = "title", role = "HeadingOnPicture", width = "fill", height = 26, wrap = false, shrink = 12, binding = "decorQuests.pageName",
})
_button("decorQuestsPagePanel.showInDecorBtn", "dq.pageName", 20, { tooltip = false, binding = { text = "decorQuests.inDecorText" } })
_button("decorQuestsPagePanel.wowheadBtn", "dq.pageName", 30, {
    tooltip = { recipe = "WowheadLink" }, text = "locale:COMMON_WOWHEAD", visible = "decorQuests.isDecorPage",
})
_label("decorQuestsPagePanel.facts", "dq.pageWords", 10, {
    font = "body", role = "TextOnPicture", width = "fill", height = 16, wrap = false, binding = "decorQuests.pageFacts",
})
_label("decorQuestsPagePanel.owned", "dq.pageWords", 20, {
    font = "body", role = "TextOnPicture", width = "fill", height = 18, wrap = false, binding = "decorQuests.pageOwned",
})
LC.widgets["decorQuestsPagePanel.tiles"] = {
    tooltip = false,
    kind = "cardGrid", ["in"] = "dq.tiles", skin = "Bare", cellKind = "questDecorTile",
    width = P.TILES_WIDTH, height = "fill",
    cellSize = 150, cellHeight = P.TILE_MIN, cellSpacing = P.TILE_GAP, rowSpacing = P.TILE_GAP, fixedGutter = true,
    order = 10,
    binding = { items = "decorQuests.tiles", cellSize = "decorQuests.tileWidth",
                cellHeight = "decorQuests.tileHeight", columns = "decorQuests.tileColumns" },
}

-- ===== The quests box ========================================================

Kit.Overlay("dq.box", "decorQuestsBoxPanel", "plaque", {})
_section("dq.boxBody", "dq.box",     10, { layout = "vertical", gap = "sm", padding = { top = 9, right = 7, bottom = 10, left = 9 } })
_section("dq.boxHead", "dq.boxBody", 10, { layout = "horizontal", height = 24, gap = 6 })
_label("decorQuestsBoxPanel.title", "dq.boxHead", 10, {
    font = "subheading", role = "TextHeading", width = "fill", height = 24, wrap = false, binding = "decorQuests.boxTitle",
})
_button("decorQuestsBoxPanel.tabBtn", "dq.boxHead", 20, {
    tooltip = false, font = "small", height = 22, binding = { text = "decorQuests.boxTabText" },
})
LC.widgets["decorQuestsBoxPanel.progress"] = {
    tooltip = false,
    kind = "progressbar", ["in"] = "dq.boxBody", width = "fill", height = 4, order = 20,
    binding = { progress = "decorQuests.progressPart" }, visible = "decorQuests.showProgress",
}
LC.widgets["decorQuestsBoxPanel.rows"] = {
    tooltip = false,
    kind = "scrollbox", ["in"] = "dq.boxBody", skin = "Bare",
    binding = "decorQuests.boxRows", rowKind = "questBoxRow", spacing = 0, order = 30,
    width = "fill", height = "fill", zebra = false,
}

-- ===== The box along the foot ================================================

Kit.Overlay("dq.pick", "decorQuestsPickPanel", "plaque", { padding = { top = 0, right = 16, bottom = 15, left = 16 } })
_section("dq.pickOpen",   "dq.pick", 10, { layout = "horizontal", padding = 13, gap = 14, visible = "decorQuests.isPickOpen" })
_section("dq.pickFolded", "dq.pick", 20, { layout = "horizontal", padding = 13, gap = 8,  visible = "decorQuests.isPickFolded" })
_label("decorQuestsPickPanel.foldedText", "dq.pickFolded", 10, {
    font = "subheading", role = "TextHeading", width = "fill", height = 22, wrap = false, binding = "decorQuests.foldedText",
})
_button("decorQuestsPickPanel.showBtn", "dq.pickFolded", 20, {
    tooltip = false, font = "small", height = 22, text = "locale:DECOR_HOW_SHOW",
})
LC.widgets["decorQuestsPickPanel.map"] = {
    tooltip = false,
    kind = "vendorMap", ["in"] = "dq.pickOpen",
    width = ROOM.MAP_WIDTH, height = ROOM.PICTURE, order = 10,
    binding = { mapPoint = "decorQuests.mapPoint" }, visible = "decorQuests.hasMapPoint",
}
_section("dq.pickBody",    "dq.pickOpen", 20, { layout = "vertical", gap = "sm" })
_section("dq.pickHead",    "dq.pickBody", 10, { layout = "horizontal", height = 22, gap = 8 })
_section("dq.pickActions", "dq.pickBody", 40, { layout = "horizontal", height = 24, gap = 5 })
_label("decorQuestsPickPanel.title", "dq.pickHead", 10, {
    font = "subheading", role = "TextHeading", width = "fill", height = 22, wrap = false, shrink = 11, binding = "decorQuests.footTitle",
})
_button("decorQuestsPickPanel.backBtn", "dq.pickHead", 20, {
    tooltip = false, font = "small", height = 22, binding = { text = "decorQuests.backText" }, visible = "decorQuests.canGoBack",
})
_button("decorQuestsPickPanel.hideBtn", "dq.pickHead", 30, {
    tooltip = false, font = "small", height = 22, text = "locale:DECOR_HOW_HIDE",
})
_label("decorQuestsPickPanel.quest", "dq.pickBody", 20, {
    font = "subheading", width = "fill", height = 18, wrap = false, shrink = 11,
    binding = "decorQuests.footName", visible = "decorQuests.hasFootName",
})
_label("decorQuestsPickPanel.text", "dq.pickBody", 30, {
    font = "body", justifyV = "TOP", wrap = true, width = "fill", height = "fill", binding = "decorQuests.footText",
})
_button("decorQuestsPickPanel.waypointBtn", "dq.pickActions", 10, {
    tooltip = false, font = "small", variant = "primary", binding = { text = "decorQuests.wayText" }, visible = "decorQuests.hasWay",
})
_button("decorQuestsPickPanel.mapBtn", "dq.pickActions", 20, {
    tooltip = false, font = "small", text = "locale:COMMON_MAP", visible = "decorQuests.hasSpot",
})
_button("decorQuestsPickPanel.trackBtn", "dq.pickActions", 30, {
    tooltip = false, font = "small", binding = { text = "decorQuests.trackText", active = "decorQuests.trackOn" }, visible = "decorQuests.canTrack",
})
_button("decorQuestsPickPanel.trackCampaignBtn", "dq.pickActions", 40, {
    tooltip = false, font = "small", binding = { text = "decorQuests.trackCampaignText", active = "decorQuests.trackCampaignOn" }, visible = "decorQuests.canTrackCampaign",
})
_button("decorQuestsPickPanel.chainBtn", "dq.pickActions", 50, {
    tooltip = false, font = "small", binding = { text = "decorQuests.chainOfText" }, visible = "decorQuests.hasChainOf",
})
_button("decorQuestsPickPanel.charactersBtn", "dq.pickActions", 60, {
    tooltip = false, font = "small", text = "locale:DQ_CHARACTERS", binding = { active = "decorQuests.isCharacters" }, visible = "decorQuests.isLone",
})
