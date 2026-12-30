-- HDGR_LayoutConfig_RecipeSources.lua
-- ============================================================================
-- Per-tab LayoutConfig file. Mutates HDG.LayoutConfig at file-load time after
-- the main UI/HDGR_LayoutConfig.lua has assembled the base table.
--
-- Recipe Sources: where every decor recipe is learned. In the Decor screen's shape and
-- built with its kit (HDG.StageLayout, HDGR_LayoutConfig_Decor.lua).
--   recipeSourcesListPanel      By Recipe | By Teacher, the filters, the list, the map buttons
--   recipeSourcesFramePanel     the wooden frame, and the room a recipe's decor stands in
--   recipeSourcesRecipePanel    By Recipe: the recipe's name and its reagents
--   recipeSourcesTeacherPanel   By Teacher: who they are, and what they teach in pictures
--   recipeSourcesPickPanel      along the foot: where it is learned, or the picked recipe
--   recipeSourcesBarPanel       the filter menus, over the top
-- What shows when, and the sizes that move, are UI/HDGR_Selectors_RecipePages.lua.

HDG = HDG or {}
local LC    = HDG.LayoutConfig
local C     = HDG.Constants
local STAGE = C.DECOR_STAGE
local P     = C.RECIPE_STAGE
local Kit   = HDG.StageLayout
local _section, _button, _label, _spacer = Kit.Section, Kit.Button, Kit.Label, Kit.Spacer

-- ===== View ==================================================================

LC.window.views.recipeSources = {
    controllers = { "recipeSources" },
    width    = C.SCREEN.WIDTH,
    height   = C.SCREEN.HEIGHT,
    -- Static fallbacks; the selector gives the bar and the box their heights.
    columns  = { STAGE.LIST_WIDTH, "fill" },
    rows     = { 0, "fill", P.PICK_BODY + P.PICK_PAD },
    dynamicRows = "recipeSources.gridRows",
    cells    = {
        side  = { col = 1, row = 1, colSpan = 1, rowSpan = 3 },
        bar   = { col = 2, row = 1, colSpan = 1, rowSpan = 1 },
        frame = { col = 2, row = 2, colSpan = 1, rowSpan = 2 },
        page  = { col = 2, row = 2, colSpan = 1, rowSpan = 1 },
        foot  = { col = 2, row = 3, colSpan = 1, rowSpan = 1 },
    },
}

local _panel = Kit.PanelsOf("recipeSources")
_panel("recipeSourcesListPanel",    "side",  4)
_panel("recipeSourcesFramePanel",   "frame", 6)
_panel("recipeSourcesRecipePanel",  "page",  14, "recipeSources.showRecipe")
_panel("recipeSourcesTeacherPanel", "page",  14, "recipeSources.showTeacher")
_panel("recipeSourcesPickPanel",    "foot",  24, "recipeSources.hasPick")
_panel("recipeSourcesBarPanel",     "bar",   30, "recipeSources.menusOpen")

-- ===== The side: filters =====================================================

Kit.Overlay("rs.side", "recipeSourcesListPanel", "panel", {})
_section("rs.sideBody",   "rs.side",       10, { layout = "vertical", padding = 8, gap = 7 })
_section("rs.head",       "rs.sideBody",   10, { layout = "horizontal", height = 24, gap = 5 })
_section("rs.modes",      "rs.sideBody",   20, { layout = "horizontal", height = 24, gap = 0 })
_section("rs.finder",     "rs.sideBody",   30, { layout = "fill", height = "content" })
_section("rs.finderBody", "rs.finder",     10, { layout = "vertical", height = "content", padding = 5, gap = "sm" })
_section("rs.quick",      "rs.finderBody", 20, { layout = "horizontal", height = 22, gap = 6 })
_section("rs.picked",     "rs.finderBody", 30, { layout = "horizontal", height = "content", visible = "recipeSources.hasChips" })
_section("rs.listHead",   "rs.sideBody",   40, { layout = "horizontal", height = 24, gap = 6 })
_section("rs.list",       "rs.sideBody",   50, { layout = "fill", chrome = "inset" })
_section("rs.sideFoot",   "rs.sideBody",   60, { layout = "horizontal", height = 24, gap = 5 })

_label("recipeSourcesListPanel.title", "rs.head", 10, {
    font = "heading", role = "TextHeading", text = "locale:RS_TITLE", width = "fill", height = 24, wrap = false,
})
LC.widgets["recipeSourcesListPanel.filtersBtn"] = {
    tooltip = false,
    kind = "setButton", ["in"] = "rs.head", font = "button",
    text = "locale:PETS_FILTERS", width = 112, height = 24, order = 20,
    binding = { open = "recipeSources.menusOpen", count = "recipeSources.menuTickCount" },
}
for i, mode in ipairs({ "recipe", "teacher" }) do
    _button("recipeSourcesListPanel.mode_" .. mode, "rs.modes", i, {
        tooltip = false, text = "locale:RS_BY_" .. mode:upper(), width = "fill",
        binding = { active = "recipeSources.isViewMode_" .. mode },
    })
end

LC.widgets["recipeSourcesListPanel.blockBacking"] = {
    tooltip = false, kind = "backing", look = "block", ["in"] = "rs.finder", order = 1,
    binding = { active = "recipeSources.filterActive" },
}
LC.widgets["recipeSourcesListPanel.search"] = {
    search = true,
    tooltip = false,
    kind = "editbox", ["in"] = "rs.finderBody", font = "body",
    height = 24, width = "fill", order = 10,
    multiline = false,
    placeholder = "locale:RS_SEARCH_PLACEHOLDER",
    binding = { text = "recipeSources.searchQuery" },
}
LC.widgets["recipeSourcesListPanel.unlearned"] = {
    tooltip = false,
    kind = "checkbox", ["in"] = "rs.quick", font = "small", checkSize = 20,
    text = "locale:RS_NOT_LEARNED", width = "auto", height = 20, order = 10,
    binding = { checked = "recipeSources.unlearned" },
}
LC.widgets["recipeSourcesListPanel.currentZone"] = {
    tooltip = { recipe = "RsCurrentZone" },
    kind = "checkbox", ["in"] = "rs.quick", font = "small", checkSize = 20,
    text = "locale:ACQ_CURRENT_ZONE", width = "auto", height = 20, order = 20,
    binding = { checked = "recipeSources.inCurrentZone" },
}
_spacer("recipeSourcesListPanel.quickSpacer", "rs.quick", 30, "fill")
Kit.ClearAll("recipeSourcesListPanel", "rs.quick", 40, { visible = "recipeSources.filterActive" })
LC.widgets["recipeSourcesListPanel.chips"] = {
    tooltip = false,
    kind = "chipStrip", skin = "Bare", ["in"] = "rs.picked", cellKind = "recipeFilterChip",
    width = "fill", height = "auto", order = 10,
    binding = "recipeSources.chips",
}

-- ===== The side: the list ====================================================

_label("recipeSourcesListPanel.count", "rs.listHead", 10, {
    font = "subheading", width = "fill", height = 20, wrap = false, binding = "recipeSources.countLabel",
})
_label("recipeSourcesListPanel.learned", "rs.listHead", 20, {
    font = "body", width = "auto", height = 20, justifyH = "RIGHT", binding = "recipeSources.learnedLabel",
})
for i, mode in ipairs({ "recipe", "teacher" }) do
    LC.widgets["recipeSourcesListPanel." .. mode .. "List"] = {
        tooltip = false,
        kind = "scrollbox", ["in"] = "rs.list",
        binding = "recipeSources." .. mode .. "Rows", rowKind = "recipeSourcesListRow", spacing = 1, order = i,
        selection = { deselectable = false },
        visible = "recipeSources.isViewMode_" .. mode,
    }
end
_section("rs.listBlank", "rs.list", 30, {
    layout = "vertical", visible = "recipeSources.isBlank",
    padding = { top = 90, right = 16, bottom = 0, left = 16 },
})
_label("recipeSourcesListPanel.blankLabel", "rs.listBlank", 10, {
    font = "body", justifyH = "CENTER", wrap = true, width = "fill", height = 50, binding = "recipeSources.blankText",
})
_button("recipeSourcesListPanel.mapAllBtn", "rs.sideFoot", 10, {
    tooltip = { recipe = "RsMapAll" }, width = "fill",
    binding = { text = "recipeSources.mapAllLabel", enabled = "recipeSources.hasMappable" },
})
_button("recipeSourcesListPanel.clearPinsBtn", "rs.sideFoot", 20, {
    tooltip = { recipe = "WarnClearPins" }, width = "fill", text = "locale:COMMON_CLEAR_PINS",
})

-- ===== The Filters bar =======================================================

Kit.Overlay("rs.bar", "recipeSourcesBarPanel", "gilt", {})
_section("rs.barBody", "rs.bar",     10, { layout = "vertical", padding = 10 })
_section("rs.barRow",  "rs.barBody", 10, { layout = "horizontal", height = 24, gap = "sm" })
for i, menu in ipairs(C.RS_FILTER_MENUS) do
    LC.widgets["recipeSourcesBarPanel.filterMenu_" .. menu.id] = {
        tooltip = false,
        kind = "dropdown", ["in"] = "rs.barRow", variant = "menu", multi = true, font = "button",
        width = "fill", height = 24, order = i,
        placeholder = "locale:" .. menu.label,
        -- Named, not bound: read when the menu opens.
        rows      = "recipeSources.filterMenu_" .. menu.id,
        ticks     = "recipeSources.ticks",
        counts    = "recipeSources.filterCounts_" .. menu.id,
        scroll    = true,
        find      = menu.find and "locale:" .. menu.find,
        menuWidth = menu.wide and 262 or 200,
        binding   = { count = "recipeSources.filterMenuCount_" .. menu.id },
        dispatch  = { type = "RS_TOGGLE_FILTER", payloadKey = "tick" },
    }
end

-- ===== The frame, and the room ===============================================

_section("rs.frame", "recipeSourcesFramePanel", 10, { layout = "fill" })
for i, look in ipairs({ "panel", "page" }) do
    LC.widgets["recipeSourcesFramePanel." .. look .. "Backing"] = {
        tooltip = false, kind = "backing", look = look, ["in"] = "rs.frame", order = i,
    }
end
_section("rs.room", "rs.frame", 10, { layout = "fill", padding = P.FRAME, visible = "recipeSources.showRecipe" })
LC.widgets["recipeSourcesFramePanel.scene"] = {
    tooltip = false, kind = "recipeScene", ["in"] = "rs.room", order = 10,
    binding = { scene = "recipeSources.recipe.scene" },
}

-- ===== The recipe ============================================================

local PAGE_PAD = { top = 17, right = 16, bottom = 4, left = 16 }
local HEAD_PAD = { top = 0, right = 4, bottom = 0, left = 8 }   -- the words stand clear of the corner; the pictures don't need to

_section("rs.recipe",      "recipeSourcesRecipePanel", 10, { layout = "vertical", gap = "sm", padding = PAGE_PAD })
_section("rs.recipeName",  "rs.recipe",     10, { layout = "horizontal", height = 26, gap = 6, padding = HEAD_PAD })
_section("rs.recipeUnder", "rs.recipe",     20, { layout = "horizontal", gap = 12, padding = HEAD_PAD })
_section("rs.recipeWords", "rs.recipeUnder", 10, { layout = "vertical", gap = "sm" })
_section("rs.needsSide",   "rs.recipeUnder", 20, { layout = "vertical", width = P.NEEDS_WIDTH, visible = "recipeSources.recipe.hasReagents",
                                                   padding = { top = P.NEEDS_TOP - 17 - 26 - 4, right = 0, bottom = 0, left = 0 } })
_section("rs.needsBoard",  "rs.needsSide",   10, { layout = "fill", height = "content" })
_section("rs.needs",       "rs.needsBoard",  10, { layout = "vertical", height = "content", padding = 8, gap = "sm" })
_section("rs.needsHead",   "rs.needs",       10, { layout = "horizontal", height = 20, gap = 6 })
_section("rs.needsFoot",   "rs.needs",       30, { layout = "horizontal", height = 24, gap = 5 })

_label("recipeSourcesRecipePanel.title", "rs.recipeName", 10, {
    font = "title", role = "HeadingOnPicture", width = "fill", height = 26, wrap = false, shrink = 12, binding = "recipeSources.recipe.name",
})
_button("recipeSourcesRecipePanel.showInDecorBtn", "rs.recipeName", 20, { tooltip = false, text = "locale:ACQ_SHOW_IN_DECOR" })
_button("recipeSourcesRecipePanel.wowheadBtn", "rs.recipeName", 30, { tooltip = { recipe = "WowheadLink" }, text = "locale:COMMON_WOWHEAD" })
_label("recipeSourcesRecipePanel.facts", "rs.recipeWords", 10, {
    font = "body", role = "TextOnPicture", width = "fill", height = 16, wrap = false, binding = "recipeSources.recipe.facts",
})
_label("recipeSourcesRecipePanel.known", "rs.recipeWords", 20, {
    font = "body", role = "TextOnPicture", width = "fill", height = 18, wrap = false, binding = "recipeSources.recipe.known",
})
LC.widgets["recipeSourcesRecipePanel.plaqueBacking"] = {
    tooltip = false, kind = "backing", look = "plaque", ["in"] = "rs.needsBoard", order = 1,
}
_label("recipeSourcesRecipePanel.reagentsTitle", "rs.needsHead", 10, {
    font = "subheading", role = "TextHeading", text = "locale:RS_REAGENTS", width = "fill", height = 20, wrap = false,
})
_label("recipeSourcesRecipePanel.reagentsState", "rs.needsHead", 20, {
    font = "body", width = "auto", height = 20, justifyH = "RIGHT", binding = "recipeSources.recipe.reagentsState",
})
LC.widgets["recipeSourcesRecipePanel.reagents"] = {
    tooltip = false,
    kind = "pictureWall", ["in"] = "rs.needs", cellKind = "recipeReagent", gap = 0, rowHeight = P.NEED_ROW,
    width = "fill", height = "auto", order = 20,
    binding = "recipeSources.recipe.reagents",
}
_button("recipeSourcesRecipePanel.openRecipeBtn", "rs.needsFoot", 10, {
    tooltip = { recipe = "RsOpenInRecipes" }, font = "small", width = "fill", text = "locale:RS_OPEN_IN_RECIPES",
})
_button("recipeSourcesRecipePanel.auctionatorBtn", "rs.needsFoot", 20, {
    tooltip = { recipe = "RecipesAddAllToAH" }, font = "small", text = "locale:RS_AUCTIONATOR", visible = "recipeSources.recipe.isShort",
})

-- ===== The teacher ===========================================================

_section("rs.teacher",      "recipeSourcesTeacherPanel", 10, { layout = "vertical", gap = "sm", padding = PAGE_PAD })
_section("rs.teacherName",  "rs.teacher", 10, { layout = "horizontal", height = 26, gap = 6, padding = HEAD_PAD })
_section("rs.teacherFacts", "rs.teacher", 20, { layout = "horizontal", height = 16, padding = HEAD_PAD })
_section("rs.teacherHave",  "rs.teacher", 30, { layout = "horizontal", height = 20, padding = HEAD_PAD })
_section("rs.teacherSend",  "rs.teacher", 70, { layout = "horizontal", height = 24, gap = 5, padding = HEAD_PAD, visible = "recipeSources.teacher.isAuction" })
_section("rs.teaches",      "rs.teacher", 80, { layout = "fill", padding = 6, chrome = "inset" })

_label("recipeSourcesTeacherPanel.title", "rs.teacherName", 10, {
    font = "title", role = "TextHeading", width = "fill", height = 26, wrap = false, shrink = 12, binding = "recipeSources.teacher.name",
})
_button("recipeSourcesTeacherPanel.waypointBtn", "rs.teacherName", 20, {
    tooltip = { recipe = "RsTeacherWay" }, text = "locale:ACQ_WAYPOINT", visible = "recipeSources.hasTeacherNav",
})
_button("recipeSourcesTeacherPanel.mapBtn", "rs.teacherName", 30, {
    tooltip = { recipe = "RsTeacherMap" }, text = "locale:COMMON_MAP", visible = "recipeSources.hasTeacherNav",
})
_button("recipeSourcesTeacherPanel.wowheadBtn", "rs.teacherName", 40, {
    tooltip = { recipe = "WowheadLink" }, text = "locale:COMMON_WOWHEAD", visible = "recipeSources.hasTeacherUrl",
})
_label("recipeSourcesTeacherPanel.facts", "rs.teacherFacts", 10, {
    font = "body", width = "fill", height = 16, wrap = false, binding = "recipeSources.teacher.facts",
})
_label("recipeSourcesTeacherPanel.progress", "rs.teacherHave", 10, {
    font = "body", width = "fill", height = 20, wrap = false, binding = "recipeSources.teacher.progress",
})
for i, line in ipairs({ "note", "top", "needs" }) do
    local row = "rs.teacher_" .. line
    _section(row, "rs.teacher", 30 + i * 10, { layout = "horizontal", height = 16, padding = HEAD_PAD, visible = "recipeSources.teacher.has_" .. line })
    _label("recipeSourcesTeacherPanel." .. line, row, 10, {
        font = "body", width = "fill", height = 16, wrap = false, shrink = 9, binding = "recipeSources.teacher." .. line,
    })
end
_label("recipeSourcesTeacherPanel.sendLabel", "rs.teacherSend", 10, {
    font = "body", width = "auto", height = 24, binding = "recipeSources.teacher.sendLabel",
})
for i, scope in ipairs({ "none", "mine", "all" }) do
    _button("recipeSourcesTeacherPanel.send_" .. scope, "rs.teacherSend", 10 + i * 10, {
        tooltip = { recipe = "RsSend_" .. scope }, visible = "recipeSources.teacher.isSendReady",
        binding = { text = "recipeSources.teacher.sendText_" .. scope, enabled = "recipeSources.teacher.canSend_" .. scope },
    })
end
LC.widgets["recipeSourcesTeacherPanel.pictures"] = {
    tooltip = false,
    kind = "cardGrid", ["in"] = "rs.teaches", cellKind = "recipePicture",
    cellSize = 115, cellHeight = 134, cellSpacing = 5, rowSpacing = 5, fixedGutter = true,
    order = 10,
    binding = { items = "recipeSources.teacher.pictures", cellSize = "recipeSources.teacher.tileWidth",
                cellHeight = "recipeSources.teacher.tileHeight", columns = "recipeSources.teacher.tileColumns" },
}

-- ===== The box along the foot ================================================

Kit.Overlay("rs.pick", "recipeSourcesPickPanel", "plaque", { padding = { top = 0, right = 16, bottom = 15, left = 16 } })
_section("rs.pickOpen",   "rs.pick", 10, { layout = "horizontal", padding = 13, gap = 14, visible = "recipeSources.isPickOpen" })
_section("rs.pickFolded", "rs.pick", 20, { layout = "horizontal", padding = 13, gap = 8,  visible = "recipeSources.isPickFolded" })
_label("recipeSourcesPickPanel.foldedText", "rs.pickFolded", 10, {
    font = "subheading", role = "TextHeading", width = "fill", height = 22, wrap = false, binding = "recipeSources.foldedText",
})
_button("recipeSourcesPickPanel.showBtn", "rs.pickFolded", 20, {
    tooltip = false, font = "small", height = 22, text = "locale:DECOR_HOW_SHOW",
})

LC.widgets["recipeSourcesPickPanel.map"] = {
    tooltip = false,
    kind = "vendorMap", ["in"] = "rs.pickOpen",
    width = P.MAP_WIDTH, height = P.PICTURE, order = 10,
    binding = { mapPoint = "recipeSources.mapPoint" }, visible = "recipeSources.hasMapPoint",
}
LC.widgets["recipeSourcesPickPanel.picture"] = {
    tooltip = false,
    kind = "pictureWall", ["in"] = "rs.pickOpen", cellKind = "recipePickPicture", gap = 0,
    width = P.PICTURE, height = P.PICTURE, order = 20,
    binding = "recipeSources.teachPick.pictures", visible = "recipeSources.showPickPicture",
}
_section("rs.pickBody",     "rs.pickOpen", 30, { layout = "vertical", gap = "sm" })
_section("rs.pickHead",     "rs.pickBody", 10, { layout = "horizontal", height = 22, gap = 8 })
_section("rs.whereActions", "rs.pickBody", 40, { layout = "horizontal", height = 24, gap = 5, visible = "recipeSources.showRecipe" })
_section("rs.teachActions", "rs.pickBody", 50, { layout = "horizontal", height = 24, gap = 5, visible = "recipeSources.showTeachActions" })
_label("recipeSourcesPickPanel.title", "rs.pickHead", 10, {
    font = "subheading", role = "TextHeading", width = "fill", height = 22, wrap = false, shrink = 11, binding = "recipeSources.pickTitle",
})
_button("recipeSourcesPickPanel.hideBtn", "rs.pickHead", 20, {
    tooltip = false, font = "small", height = 22, text = "locale:DECOR_HOW_HIDE",
})
LC.widgets["recipeSourcesPickPanel.where"] = {
    tooltip = false,
    kind = "scrollbox", ["in"] = "rs.pickBody", skin = "Bare",
    binding = "recipeSources.recipe.whereRows", rowKind = "recipeWhereRow", spacing = 0, order = 20,
    width = "fill", height = "fill", zebra = false,
    visible = "recipeSources.showRecipe",
}
_label("recipeSourcesPickPanel.detail", "rs.pickBody", 30, {
    font = "body", justifyV = "TOP", wrap = true, width = "fill", height = "fill",
    binding = "recipeSources.teachPick.detail", visible = "recipeSources.showTeacher",
})
_button("recipeSourcesPickPanel.waypointBtn", "rs.whereActions", 10, {
    tooltip = { recipe = "RsPlaceWay" }, font = "small", variant = "primary", text = "locale:ACQ_WAYPOINT", visible = "recipeSources.hasSpotNav",
})
_button("recipeSourcesPickPanel.mapBtn", "rs.whereActions", 20, {
    tooltip = { recipe = "RsPlaceMap" }, font = "small", text = "locale:COMMON_MAP", visible = "recipeSources.hasSpotNav",
})
_button("recipeSourcesPickPanel.sendBtn", "rs.whereActions", 30, {
    tooltip = false, font = "small", text = "locale:RS_SEND_TO_AUCTIONATOR", visible = "recipeSources.spot.isAuction",
})
_button("recipeSourcesPickPanel.seeAllBtn", "rs.whereActions", 40, {
    tooltip = false, font = "small", binding = { text = "recipeSources.spot.seeAllText" }, visible = "recipeSources.hasSpotTeacher",
})
_button("recipeSourcesPickPanel.seeRecipeBtn", "rs.teachActions", 10, {
    tooltip = false, font = "small", variant = "primary", text = "locale:RS_SEE_RECIPE",
})
_button("recipeSourcesPickPanel.showInDecorBtn", "rs.teachActions", 20, {
    tooltip = false, font = "small", text = "locale:ACQ_SHOW_IN_DECOR",
})
