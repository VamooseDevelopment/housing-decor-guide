-- HDGR_LayoutConfig_Recipes.lua
-- ============================================================================
-- Per-tab LayoutConfig file. Mutates HDG.LayoutConfig at file-load time after
-- the main UI/HDGR_LayoutConfig.lua has assembled the base table.
--
-- Recipes: what you can craft, and the queue. In Recipe Sources' shape and built with the
-- same kit (HDG.StageLayout, HDGR_LayoutConfig_Decor.lua).
--   recipesListPanel     All Recipes | Queue, the filters, the list
--   recipesFramePanel    the wooden frame, and the workshop the decor stands in
--   recipesPagePanel     one recipe: its name, who knows it, how many there are
--   recipesBoxPanel      at the right: its materials, for as many as you mean to make
--   recipesQueuePanel    in the queue with nothing picked: every material it needs
--   recipesNoQueuePanel  the queue while it is empty
--   recipesTrayPanel     along the foot: the queue in pictures
--   recipesCraftPanel    along the foot, in the queue: the craft to do next
--   recipesBarPanel      the filter menus, over the top
-- What shows when, and the sizes that move, are UI/HDGR_Selectors_CraftFilters.lua,
-- _CraftQueue.lua and _CraftPages.lua.

HDG = HDG or {}
local LC    = HDG.LayoutConfig
local C     = HDG.Constants
local STAGE = C.DECOR_STAGE
local ROOM  = C.RECIPE_STAGE   -- the frame is Recipe Sources'
local P     = C.CRAFT_STAGE
local Kit   = HDG.StageLayout
local _section, _button, _label, _spacer = Kit.Section, Kit.Button, Kit.Label, Kit.Spacer

-- ===== View ==================================================================

LC.window.views.recipes = {
    controllers = { "recipes" },
    width    = C.SCREEN.WIDTH,
    height   = C.SCREEN.HEIGHT,
    -- Static fallbacks; the selector gives the bar and the two boxes their heights.
    columns  = { STAGE.LIST_WIDTH, "fill", P.BOX_WIDTH, P.BOX_RIGHT - 4 },   -- the window's own gap makes up the rest
    rows     = { 0, P.BOX_TOP, 200, "fill", P.FOOT_PAD + P.FOOT_HEAD },
    dynamicRows = "recipes.gridRows",
    cells    = {
        side  = { col = 1, row = 1, colSpan = 1, rowSpan = 5 },
        bar   = { col = 2, row = 1, colSpan = 3, rowSpan = 1 },
        frame = { col = 2, row = 2, colSpan = 3, rowSpan = 4 },
        page  = { col = 2, row = 2, colSpan = 3, rowSpan = 3 },
        box   = { col = 3, row = 3, colSpan = 1, rowSpan = 1 },
        foot  = { col = 2, row = 5, colSpan = 3, rowSpan = 1 },
    },
}

local _panel = Kit.PanelsOf("recipes")
_panel("recipesListPanel",    "side",  4)
_panel("recipesFramePanel",   "frame", 6)
_panel("recipesPagePanel",    "page",  14, "recipes.hasPage")
_panel("recipesQueuePanel",   "page",  14, "recipes.showEverything")
_panel("recipesNoQueuePanel", "page",  14, "recipes.isQueueBlank")
_panel("recipesBoxPanel",     "box",   24, "recipes.hasPage")
_panel("recipesTrayPanel",    "foot",  24, "recipes.isViewMode_all")
_panel("recipesCraftPanel",   "foot",  24, "recipes.hasFoot")
_panel("recipesBarPanel",     "bar",   30, "recipes.menusOpen")

-- ===== The side: filters =====================================================

Kit.Overlay("rc.side", "recipesListPanel", "panel", {})
_section("rc.sideBody",   "rc.side",       10, { layout = "vertical", padding = 8, gap = 7 })
_section("rc.head",       "rc.sideBody",   10, { layout = "horizontal", height = 24, gap = 5 })
_section("rc.modes",      "rc.sideBody",   20, { layout = "horizontal", height = 24, gap = 0 })
_section("rc.finder",     "rc.sideBody",   30, { layout = "fill", height = "content", visible = "recipes.isViewMode_all" })
_section("rc.finderBody", "rc.finder",     10, { layout = "vertical", height = "content", padding = 5, gap = "sm" })
_section("rc.quick",      "rc.finderBody", 20, { layout = "horizontal", height = 22, gap = 6 })
_section("rc.picked",     "rc.finderBody", 30, { layout = "horizontal", height = "content", visible = "recipes.filterActive" })
_section("rc.listHead",   "rc.sideBody",   40, { layout = "horizontal", height = 24, gap = 6, visible = "recipes.isViewMode_all" })
_section("rc.list",       "rc.sideBody",   50, { layout = "fill", chrome = "inset" })
_section("rc.sideFoot",   "rc.sideBody",   60, { layout = "horizontal", height = 24, gap = 5 })

_label("recipesListPanel.title", "rc.head", 10, {
    font = "heading", role = "TextHeading", text = "locale:REC_RECIPES_TITLE", width = "fill", height = 24, wrap = false,
})
LC.widgets["recipesListPanel.filtersBtn"] = {
    tooltip = false,
    kind = "setButton", ["in"] = "rc.head", font = "button",
    text = "locale:PETS_FILTERS", width = 112, height = 24, order = 20,
    binding = { open = "recipes.menusOpen", count = "recipes.menuTickCount" },
    visible = "recipes.isViewMode_all",
}
_button("recipesListPanel.mode_all", "rc.modes", 1, {
    tooltip = false, text = "locale:REC_FILTER_ALL", width = "fill", binding = { active = "recipes.isViewMode_all" },
})
_button("recipesListPanel.mode_queue", "rc.modes", 2, {
    tooltip = false, width = "fill", binding = { active = "recipes.isViewMode_queue", text = "recipes.queueButtonText" },
})

LC.widgets["recipesListPanel.blockBacking"] = {
    tooltip = false, kind = "backing", look = "block", ["in"] = "rc.finder", order = 1,
    binding = { active = "recipes.filterActive" },
}
LC.widgets["recipesListPanel.search"] = {
    search = true,
    tooltip = false,
    kind = "editbox", ["in"] = "rc.finderBody", font = "body",
    height = 24, width = "fill", order = 10,
    multiline = false,
    placeholder = "locale:REC_SEARCH_PLACEHOLDER",
    binding = { text = "recipes.searchQuery" },
}
for i, box in ipairs({ { "known", "REC_KNOWN", "recipes.knownOnly" }, { "canCraft", "REC_CAN_CRAFT", "recipes.canCraft" },
                       { "uncollected", "REC_OWN_NO", "recipes.uncollectedOnly" } }) do
    LC.widgets["recipesListPanel." .. box[1]] = {
        tooltip = false,
        kind = "checkbox", ["in"] = "rc.quick", font = "small", checkSize = 20,
        text = "locale:" .. box[2], width = "auto", height = 20, order = i * 10,
        binding = { checked = box[3] },
    }
end
LC.widgets["recipesListPanel.chips"] = {
    tooltip = false,
    kind = "chipStrip", skin = "Bare", ["in"] = "rc.picked", cellKind = "craftFilterChip",
    width = "fill", height = "auto", order = 10,
    binding = "recipes.chips",
}

-- ===== The side: the list ====================================================

_label("recipesListPanel.count", "rc.listHead", 10, {
    font = "subheading", width = "fill", height = 20, wrap = false, shrink = 11, binding = "recipes.countLabel",
})
LC.widgets["recipesListPanel.groupBy"] = {
    tooltip = false,
    kind = "dropdown", ["in"] = "rc.listHead", variant = "menu", font = "small",
    width = 124, height = 22, order = 20,
    rows         = "recipes.groupMenuItems",
    ticks        = "recipes.groupMenuTicks",
    menuWidth    = 124,
    binding      = { text = "recipes.groupButtonText" },
    setTransient = { view = "recipes", key = "groupBy" },
}
for i, list in ipairs({ { "all", "recipes.listRows" }, { "queue", "recipes.queueRows" } }) do
    LC.widgets["recipesListPanel." .. list[1] .. "List"] = {
        tooltip = false,
        kind = "scrollbox", ["in"] = "rc.list",
        binding = list[2], rowKind = "craftListRow", spacing = 1, order = i,
        selection = { deselectable = false },
        visible = "recipes.isViewMode_" .. list[1],
    }
end
_section("rc.listBlank", "rc.list", 30, {
    layout = "vertical", gap = 8, visible = "recipes.isBlank",
    padding = { top = 90, right = 30, bottom = 0, left = 30 },
})
_label("recipesListPanel.blankLabel", "rc.listBlank", 10, {
    font = "body", justifyH = "CENTER", wrap = true, width = "fill", height = 36, binding = "recipes.blankText",
})
_button("recipesListPanel.elsewhereBtn", "rc.listBlank", 20, {
    tooltip = false, width = "fill", variant = "primary", binding = { text = "recipes.elsewhereText" }, visible = "recipes.hasElsewhere",
})
_button("recipesListPanel.blankClearBtn", "rc.listBlank", 30, { tooltip = false, width = "fill", text = "locale:COMMON_CLEAR_ALL" })
_section("rc.queueBlank", "rc.list", 40, { layout = "vertical", visible = "recipes.isQueueBlank", padding = 14 })
_label("recipesListPanel.queueBlankLabel", "rc.queueBlank", 10, {
    font = "body", width = "fill", height = 20, text = "locale:REC_QUEUE_EMPTY",
})
_button("recipesListPanel.scanGuild", "rc.sideFoot", 10, {
    tooltip = { recipe = "RecipesScanGuild" }, width = "fill",
    binding = { text = "recipes.scanGuildLabel" }, visible = "recipes.isViewMode_all",
})
_button("recipesListPanel.clearQueue", "rc.sideFoot", 20, {
    tooltip = false, width = "fill",
    binding = { text = "recipes.clearText", enabled = "recipes.canClear" }, visible = "recipes.isViewMode_queue",
})

-- ===== The Filters bar =======================================================

Kit.Overlay("rc.bar", "recipesBarPanel", "gilt", {})
_section("rc.barBody", "rc.bar",     10, { layout = "vertical", padding = 10 })
_section("rc.barRow",  "rc.barBody", 10, { layout = "horizontal", height = 24, gap = "sm" })
for i, menu in ipairs(C.CRAFT_FILTER_MENUS) do
    LC.widgets["recipesBarPanel.filterMenu_" .. menu.id] = {
        tooltip = false,
        kind = "dropdown", ["in"] = "rc.barRow", variant = "menu", multi = true, font = "button",
        width = "fill", height = 24, order = i,
        placeholder = "locale:" .. menu.label,
        -- Named, not bound: read when the menu opens.
        rows      = "recipes.filterMenu_" .. menu.id,
        ticks     = "recipes.menuTicks",
        counts    = menu.id ~= "prof" and "recipes.filterCounts_" .. menu.id or nil,   -- a profession's row says how many are known too
        scroll    = true,
        menuWidth = menu.wide and 345 or 225,
        binding   = { count = "recipes.filterMenuCount_" .. menu.id },
        dispatch  = { type = "RECIPES_TOGGLE_FILTER", payloadKey = "tick" },
    }
end

-- ===== The frame, and the workshop ===========================================

_section("rc.frame", "recipesFramePanel", 10, { layout = "fill" })
for i, look in ipairs({ "panel", "page" }) do
    LC.widgets["recipesFramePanel." .. look .. "Backing"] = {
        tooltip = false, kind = "backing", look = look, ["in"] = "rc.frame", order = i,
    }
end
_section("rc.room", "rc.frame", 10, { layout = "fill", padding = ROOM.FRAME })
LC.widgets["recipesFramePanel.scene"] = {
    tooltip = false, kind = "recipeScene", ["in"] = "rc.room", order = 10,
    binding = { scene = "recipes.scene" },
}

-- ===== One recipe ============================================================

local PAGE_PAD = { top = 17, right = 16, bottom = 4, left = 16 }
local HEAD_PAD = { top = 0, right = 4, bottom = 0, left = 8 }   -- the words stand clear of the corner

_section("rc.page",      "recipesPagePanel", 10, { layout = "vertical", gap = "sm", padding = PAGE_PAD })
_section("rc.pageName",  "rc.page", 10, { layout = "horizontal", height = 26, gap = 6, padding = HEAD_PAD })
_section("rc.pageWords", "rc.page", 20, { layout = "vertical", gap = 0, padding = { top = 0, right = P.BOX_WIDTH + 12, bottom = 0, left = 8 } })
_label("recipesPagePanel.title", "rc.pageName", 10, {
    font = "title", role = "HeadingOnPicture", width = "fill", height = 26, wrap = false, shrink = 12, binding = "recipes.page.name",
})
_button("recipesPagePanel.showInDecorBtn", "rc.pageName", 20, { tooltip = false, text = "locale:ACQ_SHOW_IN_DECOR" })
_button("recipesPagePanel.whereBtn", "rc.pageName", 30, { tooltip = false, text = "locale:RS_WHERE", visible = "recipes.page.hasWhere" })
for i, line in ipairs({ "facts", "known", "stock", "from" }) do
    _label("recipesPagePanel." .. line, "rc.pageWords", i * 10, {
        font = "body", role = "TextOnPicture", width = "fill", height = 17, wrap = false, shrink = 9, binding = "recipes.page." .. line,
        visible = line == "from" and "recipes.page.hasFrom" or nil,   -- exception(optional): the other lines always have something to say
    })
end

-- ----- Its materials -----

Kit.Overlay("rc.box", "recipesBoxPanel", "plaque", {})
_section("rc.boxBody",  "rc.box",      10, { layout = "vertical", gap = "sm", padding = { top = 9, right = 7, bottom = 8, left = 9 } })
_section("rc.boxHead",  "rc.boxBody",  10, { layout = "horizontal", height = 22, gap = 6 })
_section("rc.boxCount", "rc.boxBody",  20, { layout = "horizontal", height = 36, gap = 3, padding = { top = 2, right = 0, bottom = 2, left = 0 } })
_section("rc.boxWords", "rc.boxCount", 10, { layout = "vertical", gap = 3 })
_section("rc.boxBuy",   "rc.boxBody",  40, { layout = "horizontal", height = 20, gap = 6, visible = "recipes.page.canBuy" })
_section("rc.boxActs",  "rc.boxBody",  50, { layout = "horizontal", height = 28, gap = 5, visible = "recipes.page.hasActs",
                                             padding = { top = 4, right = 0, bottom = 0, left = 0 } })
_label("recipesBoxPanel.title", "rc.boxHead", 10, {
    font = "subheading", role = "TextHeading", text = "locale:REC_MATERIALS", width = "auto", height = 22, wrap = false,
})
_label("recipesBoxPanel.state", "rc.boxHead", 20, {
    font = "body", width = "fill", height = 22, justifyH = "RIGHT", wrap = false, shrink = 10, binding = "recipes.page.shortText",
})
_label("recipesBoxPanel.countLabel", "rc.boxWords", 10, {
    font = "body", width = "fill", height = "fill", wrap = false, binding = "recipes.page.countLabel",
})
_label("recipesBoxPanel.queued", "rc.boxWords", 20, {
    font = "small", width = "fill", height = 12, wrap = false, binding = "recipes.page.queuedText", visible = "recipes.page.isQueuedToo",
})
_button("recipesBoxPanel.fewerBtn", "rc.boxCount", 20, { tooltip = false, text = "-", width = 24 })
LC.widgets["recipesBoxPanel.count"] = {
    tooltip = { recipe = "RecCount" },
    kind = "editbox", ["in"] = "rc.boxCount", font = "body",
    height = 24, width = 40, order = 30,
    multiline = false, maxLetters = 3, justifyH = "CENTER",
    binding = { text = "recipes.page.countText" },
}
_button("recipesBoxPanel.moreBtn", "rc.boxCount", 40, { tooltip = false, text = "+", width = 24 })
LC.widgets["recipesBoxPanel.rows"] = {
    tooltip = false,
    kind = "scrollbox", ["in"] = "rc.boxBody", skin = "Bare",
    binding = "recipes.page.rows", rowKind = "craftReagentRow", spacing = 0, order = 30,
    width = "fill", height = "fill", zebra = false,
}
_label("recipesBoxPanel.buyLabel", "rc.boxBuy", 10, { font = "body", text = "locale:REC_TO_BUY", width = "auto", height = 20 })
_label("recipesBoxPanel.cost", "rc.boxBuy", 20, {
    font = "body", width = "fill", height = 20, justifyH = "RIGHT", wrap = false, shrink = 9, binding = "recipes.page.costText",
})
_button("recipesBoxPanel.addBtn", "rc.boxActs", 10, {
    tooltip = false, font = "small", width = "fill", variant = "primary", binding = { text = "recipes.page.addText" }, visible = "recipes.page.canAdd",
})
_button("recipesBoxPanel.auctionatorBtn", "rc.boxActs", 20, {
    tooltip = { recipe = "RecipesAddAllToAH" }, font = "small", width = "fill", text = "locale:RS_AUCTIONATOR", visible = "recipes.page.canBuy",
})
_button("recipesBoxPanel.craftBtn", "rc.boxActs", 30, {
    tooltip = false, font = "small", width = "fill", binding = { text = "recipes.page.craftText" }, visible = "recipes.page.canCraft",
})

-- ===== Everything in the queue ===============================================

_section("rc.queue",      "recipesQueuePanel", 10, { layout = "vertical", gap = "sm", padding = PAGE_PAD })
_section("rc.queueName",  "rc.queue", 10, { layout = "horizontal", height = 26, gap = 14, padding = HEAD_PAD })
_section("rc.queueSize",  "rc.queue", 20, { layout = "horizontal", height = 18, padding = HEAD_PAD })
_section("rc.queueState", "rc.queue", 30, { layout = "horizontal", height = 26, gap = 8, padding = HEAD_PAD })
_label("recipesQueuePanel.title", "rc.queueName", 10, {
    font = "title", role = "TextHeading", text = "locale:REC_QUEUE_MATERIALS", width = "fill", height = 26, wrap = false, shrink = 12,
})
for i, box in ipairs({ "byRecipe", "brokenDown" }) do
    LC.widgets["recipesQueuePanel." .. box] = {
        tooltip = { recipe = box == "byRecipe" and "RecByRecipe" or "RecBrokenDown" },
        kind = "checkbox", ["in"] = "rc.queueName", font = "small", checkSize = 20,
        text = box == "byRecipe" and "locale:REC_GROUP_BY_RECIPE" or "locale:REC_BREAK_DOWN",
        width = "auto", height = 20, order = 10 + i * 10,
        binding = { checked = "recipes." .. box },
    }
end
_label("recipesQueuePanel.size", "rc.queueSize", 10, {
    font = "body", width = "fill", height = 18, wrap = false, binding = "recipes.everythingSize",
})
_label("recipesQueuePanel.state", "rc.queueState", 10, {
    font = "body", width = "fill", height = 24, wrap = false, shrink = 10, binding = "recipes.everythingText",
})
_button("recipesQueuePanel.auctionatorBtn", "rc.queueState", 20, {
    tooltip = { recipe = "RecipesAddAllToAH" }, variant = "primary", text = "locale:REC_SEND_SHORT", visible = "recipes.canBuyEverything",
})
LC.widgets["recipesQueuePanel.materials"] = {
    tooltip = false,
    kind = "cardGrid", ["in"] = "rc.queue", skin = "Bare", cellKind = "craftMaterial",
    width = "fill", height = "fill",
    cellSize = P.MATERIAL_WIDTH, cellHeight = P.MATERIAL, cellSpacing = P.MATERIAL_GAP, rowSpacing = 0, fixedGutter = true,
    order = 40,
    binding = { items = "recipes.everythingRows" },
}

_section("rc.noQueue", "recipesNoQueuePanel", 10, { layout = "vertical", gap = 10, padding = { top = 250, right = 200, bottom = 0, left = 200 } })
_label("recipesNoQueuePanel.label", "rc.noQueue", 10, {
    font = "subheading", justifyH = "CENTER", wrap = true, width = "fill", height = 44, text = "locale:REC_QUEUE_EMPTY_HOW",
})
_button("recipesNoQueuePanel.allBtn", "rc.noQueue", 20, {
    tooltip = false, width = "fill", variant = "primary", text = "locale:REC_FILTER_ALL",
})

-- ===== The box along the foot: the queue in pictures =========================

local FOOT_PAD = { top = 0, right = 16, bottom = 15, left = 16 }
local FOOT_IN  = { top = 6, right = 12, bottom = 5, left = 12 }

Kit.Overlay("rc.tray", "recipesTrayPanel", "plaque", { padding = FOOT_PAD })
_section("rc.trayBody",  "rc.tray",     10, { layout = "vertical", gap = P.TILE_GAP, padding = FOOT_IN })
_section("rc.trayHead",  "rc.trayBody", 10, { layout = "horizontal", height = P.FOOT_HEAD, gap = 8 })
_section("rc.trayTiles", "rc.trayBody", 20, { layout = "horizontal", gap = P.TILE_GAP, visible = "recipes.showTiles" })
_label("recipesTrayPanel.title", "rc.trayHead", 10, {
    font = "subheading", role = "TextHeading", text = "locale:REC_QUEUE_TITLE", width = "auto", height = 22,
})
_label("recipesTrayPanel.text", "rc.trayHead", 20, {
    font = "body", width = "fill", height = 22, wrap = false, shrink = 10, binding = "recipes.trayText",
})
_button("recipesTrayPanel.openBtn", "rc.trayHead", 30, {
    tooltip = false, font = "small", height = 22, variant = "primary", text = "locale:REC_OPEN_QUEUE", visible = "recipes.hasQueue",
})
_button("recipesTrayPanel.foldBtn", "rc.trayHead", 40, {
    tooltip = false, font = "small", height = 22, binding = { text = "recipes.foldText" }, visible = "recipes.hasQueue",
})
_button("recipesTrayPanel.earlierBtn", "rc.trayTiles", 10, {
    tooltip = false, text = "<", width = 22, height = "fill", visible = "recipes.hasManyTiles",
})
LC.widgets["recipesTrayPanel.tiles"] = {
    tooltip = false,
    kind = "filmstrip", ["in"] = "rc.trayTiles", cellKind = "craftQueueTile",
    cellSize = P.TILE, cellShape = P.TILE_SHAPE, cellSpacing = P.TILE_GAP, bar = false,
    width = "fill", height = "fill", order = 20,
    binding = { items = "recipes.tiles", cellSize = "recipes.tileSize" },
}
_button("recipesTrayPanel.laterBtn", "rc.trayTiles", 30, {
    tooltip = false, text = ">", width = 22, height = "fill", visible = "recipes.hasManyTiles",
})

-- ===== The box along the foot, in the queue: one craft =======================

Kit.Overlay("rc.craft", "recipesCraftPanel", "plaque", { padding = FOOT_PAD })
_section("rc.craftBody",  "rc.craft",      10, { layout = "horizontal", gap = 14, padding = FOOT_IN })
_section("rc.craftWords", "rc.craftBody",  20, { layout = "vertical", gap = 3 })
_section("rc.craftSide",  "rc.craftBody",  30, { layout = "vertical", width = 160, gap = 4, visible = "recipes.foot.canRemove" })
_section("rc.craftActs",  "rc.craftSide",  10, { layout = "horizontal", height = 24, gap = 5, visible = "recipes.foot.hasAct" })
LC.widgets["recipesCraftPanel.picture"] = {
    tooltip = false,
    kind = "pictureWall", ["in"] = "rc.craftBody", cellKind = "craftNextPicture", gap = 0,
    width = 92, height = "fill", order = 10,
    binding = "recipes.foot.pictures", visible = "recipes.showEverything",
}
_label("recipesCraftPanel.title", "rc.craftWords", 10, {
    font = "subheading", role = "TextHeading", width = "fill", height = 21, wrap = false, shrink = 11, binding = "recipes.foot.title",
})
LC.widgets["recipesCraftPanel.progress"] = {
    tooltip = false,
    kind = "progressbar", ["in"] = "rc.craftWords", width = "fill", height = 6, order = 20,
    binding = { progress = "recipes.foot.runPart" }, visible = "recipes.foot.isRunning",
}
_label("recipesCraftPanel.text", "rc.craftWords", 30, {
    font = "body", justifyV = "TOP", wrap = true, spacing = 3, width = "fill", height = "fill", binding = "recipes.foot.text",
})
_button("recipesCraftPanel.oneBtn", "rc.craftActs", 10, {
    tooltip = false, font = "small", text = "locale:REC_CRAFT_ONE", visible = "recipes.foot.canCraftOne",
})
_button("recipesCraftPanel.actBtn", "rc.craftActs", 20, {
    tooltip = false, font = "small", width = "fill", variant = "primary", binding = { text = "recipes.foot.actText" },
})
_button("recipesCraftPanel.removeBtn", "rc.craftSide", 20, {
    tooltip = false, font = "small", width = "fill", height = 22, text = "locale:REC_REMOVE",
})
