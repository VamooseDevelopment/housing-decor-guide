-- HDGR_LayoutConfig_Reputations.lua
-- ============================================================================
-- Per-tab LayoutConfig file. Mutates HDG.LayoutConfig at file-load time after
-- the main UI/HDGR_LayoutConfig.lua has assembled the base table.
--
-- Reputations: every reputation that gates a decor or a decor recipe, and what each step of
-- it gives. In Recipe Sources' shape and built with the same kit (HDG.StageLayout,
-- HDGR_LayoutConfig_Decor.lua).
--   reputationsListPanel    the filters, the list, the map buttons
--   reputationsFramePanel   the wooden frame, and the room the item stands in
--   reputationsPagePanel    the name, what is collected
--   reputationsBoxPanel     at the right: the player's standing, and the ladder
--   reputationsPickPanel    along the foot: the item's price, and who sells it
--   reputationsBarPanel     the filter menus, over the top
-- What shows when, and the sizes that move, are UI/HDGR_Selectors_RepPages.lua.

HDG = HDG or {}
local LC    = HDG.LayoutConfig
local C     = HDG.Constants
local STAGE = C.DECOR_STAGE
local ROOM  = C.RECIPE_STAGE   -- the frame and the map are Recipe Sources'
local P     = C.REP_STAGE
local Kit   = HDG.StageLayout
local _section, _button, _label = Kit.Section, Kit.Button, Kit.Label

-- ===== View ==================================================================

LC.window.views.reputations = {
    controllers = { "reputations" },
    width    = C.SCREEN.WIDTH,
    height   = C.SCREEN.HEIGHT,
    -- Static fallbacks; the selector gives the bar and the two boxes their heights.
    columns  = { STAGE.LIST_WIDTH, "fill", P.BOX_WIDTH, P.BOX_RIGHT - 4 },   -- the window's own gap makes up the rest
    rows     = { 0, P.BOX_TOP, 200, "fill", P.PICK_BODY + P.PICK_PAD },
    dynamicRows = "reputations.gridRows",
    cells    = {
        side  = { col = 1, row = 1, colSpan = 1, rowSpan = 5 },
        bar   = { col = 2, row = 1, colSpan = 3, rowSpan = 1 },
        frame = { col = 2, row = 2, colSpan = 3, rowSpan = 4 },
        page  = { col = 2, row = 2, colSpan = 3, rowSpan = 3 },
        box   = { col = 3, row = 3, colSpan = 1, rowSpan = 1 },
        foot  = { col = 2, row = 5, colSpan = 3, rowSpan = 1 },
    },
}

local _panel = Kit.PanelsOf("reputations")
_panel("reputationsListPanel",  "side",  4)
_panel("reputationsFramePanel", "frame", 6)
_panel("reputationsPagePanel",  "page",  14, "reputations.hasPick")
_panel("reputationsBoxPanel",   "box",   24, "reputations.hasPick")
_panel("reputationsPickPanel",  "foot",  24, "reputations.hasPick")
_panel("reputationsBarPanel",   "bar",   30, "reputations.menusOpen")

-- ===== The side: filters =====================================================

Kit.Overlay("reputations.side", "reputationsListPanel", "panel", {})
_section("reputations.sideBody",   "reputations.side",       10, { layout = "vertical", padding = 8, gap = 7 })
_section("reputations.head",       "reputations.sideBody",   10, { layout = "horizontal", height = 24, gap = 5 })
_section("reputations.finder",     "reputations.sideBody",   20, { layout = "fill", height = "content" })
_section("reputations.finderBody", "reputations.finder",     10, { layout = "vertical", height = "content", padding = 5, gap = "sm" })
_section("reputations.quick",      "reputations.finderBody", 20, { layout = "horizontal", height = 22, gap = 6 })
_section("reputations.listHead",   "reputations.sideBody",   40, { layout = "horizontal", height = 24, gap = 6 })
_section("reputations.list",       "reputations.sideBody",   50, { layout = "fill", chrome = "inset" })
_section("reputations.sideFoot",   "reputations.sideBody",   60, { layout = "horizontal", height = 24, gap = 5 })

_label("reputationsListPanel.title", "reputations.head", 10, {
    font = "heading", role = "TextHeading", text = "locale:REP_TITLE", width = "fill", height = 24, wrap = false,
})
LC.widgets["reputationsListPanel.filtersBtn"] = {
    tooltip = false,
    kind = "setButton", ["in"] = "reputations.head", font = "button",
    text = "locale:PETS_FILTERS", width = 112, height = 24, order = 20,
    binding = { open = "reputations.menusOpen", count = "reputations.menuTickCount" },
}
LC.widgets["reputationsListPanel.blockBacking"] = {
    tooltip = false, kind = "backing", look = "block", ["in"] = "reputations.finder", order = 1,
    binding = { active = "reputations.filterActive" },
}
LC.widgets["reputationsListPanel.search"] = {
    search = true,
    tooltip = false,
    kind = "editbox", ["in"] = "reputations.finderBody", font = "body",
    height = 24, width = "fill", order = 10,
    multiline = false,
    placeholder = "locale:REP_SEARCH_PLACEHOLDER",
    binding = { text = "reputations.searchQuery" },
}
for i, tick in ipairs({ { "canBuy", "RepCanBuy", "REP_CAN_BUY" }, { "needRep", "RepNeedRep", "REP_NEED_REP" }, { "myFaction", "RepMyFaction", "REP_MY_FACTION" } }) do
    LC.widgets["reputationsListPanel." .. tick[1]] = {
        tooltip = { recipe = tick[2] },
        kind = "checkbox", ["in"] = "reputations.quick", font = "small", checkSize = 20,
        text = "locale:" .. tick[3], width = "auto", height = 20, order = i * 10,
        binding = { checked = "reputations." .. tick[1] },
    }
end
-- Three ticks fill their line: Clear all stands with the chips.
Kit.FilterChips("reputationsListPanel", "reputations", { cellKind = "repFilterChip", binding = "reputations.chips" })

-- ===== The side: the list ====================================================

_label("reputationsListPanel.count", "reputations.listHead", 10, {
    font = "subheading", width = "fill", height = 20, wrap = false, binding = "reputations.countLabel",
})
LC.widgets["reputationsListPanel.groupBy"] = {
    tooltip = false,
    kind = "dropdown", ["in"] = "reputations.listHead", variant = "menu", font = "small",
    width = 130, height = 22, order = 20,
    rows         = "reputations.groupMenuItems",
    ticks        = "reputations.groupMenuTicks",
    menuWidth    = 130,
    binding      = { text = "reputations.groupButtonText" },
    setTransient = { view = "reputations", key = "groupBy" },
}
LC.widgets["reputationsListPanel.repList"] = {
    tooltip = false,
    kind = "scrollbox", ["in"] = "reputations.list",
    binding = "reputations.listRows", rowKind = "repListRow", spacing = 1, order = 1,
    selection = { deselectable = false },
}
_section("reputations.listBlank", "reputations.list", 30, {
    layout = "vertical", visible = "reputations.isBlank",
    padding = { top = 90, right = 16, bottom = 0, left = 16 },
})
_label("reputationsListPanel.blankLabel", "reputations.listBlank", 10, {
    font = "body", justifyH = "CENTER", wrap = true, width = "fill", height = 50, binding = "reputations.blankText",
})
_button("reputationsListPanel.mapAllBtn", "reputations.sideFoot", 10, {
    tooltip = { recipe = "RepMapAll" }, font = "small", width = "fill",
    binding = { text = "reputations.mapAllLabel", enabled = "reputations.hasMappable" },
})
_button("reputationsListPanel.clearPinsBtn", "reputations.sideFoot", 20, {
    tooltip = { recipe = "WarnClearPins" }, font = "small", width = "fill", text = "locale:COMMON_CLEAR_PINS",
})

-- ===== The Filters bar =======================================================

Kit.Overlay("reputations.bar", "reputationsBarPanel", "gilt", {})
_section("reputations.barBody", "reputations.bar",     10, { layout = "vertical", padding = 10 })
_section("reputations.barRow",  "reputations.barBody", 10, { layout = "horizontal", height = 24, gap = "sm" })
for i, menu in ipairs(C.REP_FILTER_MENUS) do
    LC.widgets["reputationsBarPanel.filterMenu_" .. menu.id] = {
        tooltip = false,
        kind = "dropdown", ["in"] = "reputations.barRow", variant = "menu", multi = true, font = "button",
        width = "fill", height = 24, order = i,
        placeholder = "locale:" .. menu.label,
        -- Named, not bound: read when the menu opens.
        rows      = "reputations.filterMenu_" .. menu.id,
        ticks     = "reputations.ticks",
        counts    = "reputations.filterCounts_" .. menu.id,
        scroll    = true,
        find      = menu.find and "locale:" .. menu.find,
        menuWidth = menu.wide and 262 or 200,
        binding   = { count = "reputations.filterMenuCount_" .. menu.id },
        dispatch  = { type = "REP_TOGGLE_FILTER", payloadKey = "tick" },
    }
end

-- ===== The frame, and the room ===============================================

_section("reputations.frame", "reputationsFramePanel", 10, { layout = "fill" })
for i, look in ipairs({ "panel", "page" }) do
    LC.widgets["reputationsFramePanel." .. look .. "Backing"] = {
        tooltip = false, kind = "backing", look = look, ["in"] = "reputations.frame", order = i,
    }
end
_section("reputations.room", "reputations.frame", 10, { layout = "fill", padding = ROOM.FRAME, visible = "reputations.hasPick" })
LC.widgets["reputationsFramePanel.scene"] = {
    tooltip = false, kind = "recipeScene", ["in"] = "reputations.room", order = 10,
    binding = { scene = "reputations.scene" },
}

-- ===== The page ==============================================================

_section("reputations.page",      "reputationsPagePanel", 10, { layout = "vertical", gap = "sm", padding = { top = 17, right = 16, bottom = 10, left = 16 } })
_section("reputations.pageName",  "reputations.page", 10, { layout = "horizontal", height = 26, gap = 6, padding = { top = 0, right = 4, bottom = 0, left = 8 } })
_section("reputations.pageWords", "reputations.page", 20, { layout = "vertical", height = 38, gap = "sm", padding = { top = 0, right = P.BOX_WIDTH, bottom = 0, left = 8 } })
_label("reputationsPagePanel.title", "reputations.pageName", 10, {
    font = "title", role = "HeadingOnPicture", width = "fill", height = 26, wrap = false, shrink = 12, binding = "reputations.title",
})
_button("reputationsPagePanel.listBtn", "reputations.pageName", 20, {
    tooltip = false, binding = { text = "reputations.listText", enabled = "reputations.canList" }, visible = "reputations.hasDecor",
})
_button("reputationsPagePanel.showInDecorBtn", "reputations.pageName", 30, {
    tooltip = false, binding = { text = "reputations.showAllText" }, visible = "reputations.hasDecor",
})
_label("reputationsPagePanel.facts", "reputations.pageWords", 10, {
    font = "body", role = "TextOnPicture", width = "fill", height = 16, wrap = false, binding = "reputations.facts",
})
_label("reputationsPagePanel.owned", "reputations.pageWords", 20, {
    font = "body", role = "TextOnPicture", width = "fill", height = 18, wrap = false, binding = "reputations.ownedText",
})

-- ===== The standing box ======================================================

Kit.Overlay("reputations.box", "reputationsBoxPanel", "plaque", {})
_section("reputations.boxBody", "reputations.box",     10, { layout = "vertical", gap = "sm", padding = { top = 9, right = 7, bottom = 10, left = 11 } })
_section("reputations.boxHead", "reputations.boxBody", 10, { layout = "horizontal", height = 20, gap = 6, padding = { top = 0, right = 5, bottom = 0, left = 0 } })
_label("reputationsBoxPanel.standing", "reputations.boxHead", 10, {
    font = "heading", width = "fill", height = 20, wrap = false, shrink = 11, binding = "reputations.atText",
})
_label("reputationsBoxPanel.value", "reputations.boxHead", 20, {
    font = "body", width = "auto", height = 20, justifyH = "RIGHT", binding = "reputations.valueText",
})
LC.widgets["reputationsBoxPanel.progress"] = {
    tooltip = false,
    kind = "progressbar", ["in"] = "reputations.boxBody", width = "fill", height = 6, order = 20,
    binding = { progress = "reputations.progress", variant = "reputations.barVariant" }, visible = "reputations.hasStanding",
}
_label("reputationsBoxPanel.note", "reputations.boxBody", 30, {
    font = "body", justifyV = "TOP", wrap = true, width = "fill", height = 28, binding = "reputations.noteText", visible = "reputations.hasNote",
})
LC.widgets["reputationsBoxPanel.ladder"] = {
    tooltip = false,
    kind = "scrollbox", ["in"] = "reputations.boxBody", skin = "Bare",
    binding = "reputations.ladderRows", rowKind = "repLadderRow", spacing = 0, order = 40,
    width = "fill", height = "fill", zebra = false,
}
LC.widgets["reputationsBoxPanel.watchLine"] = {
    tooltip = false, kind = "divider", ["in"] = "reputations.boxBody", height = 1, order = 50, visible = "reputations.hasStanding",
}
LC.widgets["reputationsBoxPanel.watch"] = {
    tooltip = false,   -- the game's own words, attached by the controller
    kind = "checkbox", ["in"] = "reputations.boxBody", font = "small", checkSize = 20,
    width = "auto", height = 20, order = 60,
    binding = { text = "reputations.watchText", checked = "reputations.isWatched" }, visible = "reputations.hasStanding",
}

-- ===== The box along the foot ================================================

Kit.Overlay("reputations.pick", "reputationsPickPanel", "plaque", { padding = { top = 0, right = 16, bottom = 15, left = 16 } })
_section("reputations.pickOpen",   "reputations.pick", 10, { layout = "horizontal", padding = 13, gap = 14, visible = "reputations.isPickOpen" })
_section("reputations.pickFolded", "reputations.pick", 20, { layout = "horizontal", padding = 13, gap = 8,  visible = "reputations.isPickFolded" })
_label("reputationsPickPanel.foldedText", "reputations.pickFolded", 10, {
    font = "subheading", role = "TextHeading", width = "fill", height = 22, wrap = false, binding = "reputations.foldedText",
})
_button("reputationsPickPanel.showBtn", "reputations.pickFolded", 20, {
    tooltip = false, font = "small", height = 22, text = "locale:DECOR_HOW_SHOW",
})
LC.widgets["reputationsPickPanel.map"] = {
    tooltip = false,
    kind = "vendorMap", ["in"] = "reputations.pickOpen",
    width = ROOM.MAP_WIDTH, height = ROOM.PICTURE, order = 10,
    binding = { mapPoint = "reputations.mapPoint" }, visible = "reputations.hasMapPoint",
}
_section("reputations.pickBody",    "reputations.pickOpen", 20, { layout = "vertical", gap = "sm" })
_section("reputations.pickHead",    "reputations.pickBody", 10, { layout = "horizontal", height = 22, gap = 8 })
_section("reputations.pickActions", "reputations.pickBody", 40, { layout = "horizontal", height = 24, gap = 5 })
_label("reputationsPickPanel.title", "reputations.pickHead", 10, {
    font = "subheading", role = "TextHeading", width = "fill", height = 22, wrap = false, shrink = 11, binding = "reputations.itemName",
})
_button("reputationsPickPanel.hideBtn", "reputations.pickHead", 20, {
    tooltip = false, font = "small", height = 22, text = "locale:DECOR_HOW_HIDE",
})
LC.widgets["reputationsPickPanel.rows"] = {
    tooltip = false,
    kind = "scrollbox", ["in"] = "reputations.pickBody", skin = "Bare",
    binding = "reputations.footRows", rowKind = "repFootRow", spacing = 0, order = 30,
    width = "fill", height = "fill", zebra = false,
}
_button("reputationsPickPanel.waypointBtn", "reputations.pickActions", 10, {
    tooltip = false, font = "small", variant = "primary", text = "locale:ACQ_WAYPOINT", binding = { enabled = "reputations.canGo" },
})
_button("reputationsPickPanel.mapBtn", "reputations.pickActions", 20, {
    tooltip = false, font = "small", text = "locale:COMMON_MAP", binding = { enabled = "reputations.canGo" },
})
_button("reputationsPickPanel.vendorBtn", "reputations.pickActions", 30, {
    tooltip = false, font = "small", text = "locale:TIP_VENDOR_JUMP_TITLE", binding = { enabled = "reputations.canOpenVendor" },
})
_button("reputationsPickPanel.addBtn", "reputations.pickActions", 40, {
    tooltip = false, font = "small", binding = { text = "reputations.addText" }, visible = "reputations.isDecor",
})
_button("reputationsPickPanel.recipeBtn", "reputations.pickActions", 50, {
    tooltip = false, font = "small", text = "locale:RS_OPEN_IN_RECIPES", visible = "reputations.isRecipe",
})
