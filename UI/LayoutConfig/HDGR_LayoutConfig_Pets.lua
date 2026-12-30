-- HDGR_LayoutConfig_Pets.lua
-- ============================================================================
-- Pets, the other half of the Decor screen: its own panels in the Decor view's cells,
-- built with the same kit (HDG.StageLayout, HDGR_LayoutConfig_Decor.lua).
--   petPanel         the switch, the filters, the list
--   petDetailPanel   the picture, over the whole right side
--   petNamePanel     the frame round it, the name and its two lines, Background and Full view
--   petBoxPanel      On its own it will, along the foot
--   petStripPanel    Full view: the list as a strip, along the foot
--   petBarPanel      the filter menus, over the top of the picture
-- The choice of backgrounds is Decor's own panel. What shows when, and every size that
-- moves, is UI/HDGR_Selectors_Pets.lua.

HDG = HDG or {}
local LC    = HDG.LayoutConfig
local C     = HDG.Constants
local STAGE = C.DECOR_STAGE
local Kit   = HDG.StageLayout
local _section, _button, _label, _spacer = Kit.Section, Kit.Button, Kit.Label, Kit.Spacer

Kit.Panel("petDetailPanel", "stage", 1,  "pets.isMode")
Kit.Panel("petPanel",       "side",  4,  "pets.showSide")
Kit.Panel("petNamePanel",   "stage", 14, "pets.isMode")
Kit.Panel("petBoxPanel",    "foot",  24, "pets.showBox")
Kit.Panel("petStripPanel",  "foot",  24, "pets.showStrip")
Kit.Panel("petBarPanel",    "bar",   30, "pets.showMenus")

-- ===== The side: filters =====================================================

Kit.Overlay("pets.side", "petPanel", "panel", {})
_section("pets.sideBody",   "pets.side",       10, { layout = "vertical", padding = 8, gap = 7 })
_section("pets.modes",      "pets.sideBody",    5, { layout = "horizontal", height = STAGE.MODES_HEIGHT, gap = 5, padding = { top = 0, right = 0, bottom = 4, left = 0 } })
_section("pets.sets",       "pets.sideBody",   10, { layout = "horizontal", height = 24, gap = 5 })
_section("pets.finder",     "pets.sideBody",   20, { layout = "fill", height = "content" })
_section("pets.finderBody", "pets.finder",     10, { layout = "vertical", height = "content", padding = 5, gap = "sm" })
_section("pets.quick",      "pets.finderBody", 20, { layout = "horizontal", height = 22, gap = 6 })
_section("pets.listHead",   "pets.sideBody",   30, { layout = "horizontal", height = 24, gap = 5 })
_section("pets.list",       "pets.sideBody",   40, { layout = "fill", chrome = "inset" })

Kit.ModeSwitch("petPanel", "pets.modes")
LC.widgets["petPanel.filtersBtn"] = {
    tooltip = false,
    kind = "setButton", ["in"] = "pets.sets", font = "button",
    text = "locale:PETS_FILTERS", width = "fill", height = 24, order = 20,
    binding = { open = "pets.isMenusOpen", count = "pets.menuTickCount" },
}

LC.widgets["petPanel.blockBacking"] = {
    tooltip = false, kind = "backing", look = "block", ["in"] = "pets.finder", order = 1,
    binding = { active = "pets.filterActive" },
}
-- Decor's own box names decor, so Pets has one of its own. Both write
-- session.ui.decor.searchQuery, so what was typed survives the switch.
LC.widgets["petPanel.search"] = {
    search = true,
    tooltip = false,
    kind = "editbox", ["in"] = "pets.finderBody", font = "body",
    height = 24, width = "fill", order = 10,
    multiline = false,
    placeholder = "locale:PETS_SEARCH_PLACEHOLDER",
    binding = { text = "decor.filterQuery" },
}
_label("petPanel.sizeLabel", "pets.quick", 10, {
    font = "small", role = "TextStatus", text = "locale:PETS_FG_SIZE", width = "auto", height = 20,
})
for i, bucket in ipairs(C.PETS.SIZE_BUCKETS) do
    LC.widgets["petPanel.size_" .. bucket.key] = {
        tooltip = false,
        kind = "checkbox", ["in"] = "pets.quick", font = "small", checkSize = 20,
        text = "locale:PETS_SIZE_" .. bucket.key:upper(), width = "auto", height = 20, order = 10 + i,
        binding = { checked = "pets.isSize_" .. bucket.key },
    }
end
-- After the ticks come the kinds that match what is typed; a click adds one.
Kit.FilterChips("petPanel", "pets", { cellKind = "petFilterChip", binding = "pets.chips" })

-- ===== The side: the list ====================================================

_label("petPanel.count", "pets.listHead", 10, {
    font = "subheading", width = "fill", height = 20, binding = "pets.countLabel",
})
LC.widgets["petPanel.sortDropdown"] = {
    tooltip = false,
    kind = "dropdown", ["in"] = "pets.listHead", variant = "menu", font = "small",
    width = 104, height = 24, order = 20, menuWidth = 170,
    placeholder = "locale:DECOR_SORT_NAME",
    rows     = "pets.sortMenuItems",
    ticks    = "pets.sortMenuTicks",
    binding  = { text = "pets.sortButtonText" },
    dispatch = { type = "PETS_SET_SORT", payloadKey = "sort" },
}
Kit.ListViews("petPanel", "pets.listHead")
-- No `selection`: names and pictures both take the shown pet from the Store
-- (HDGR_Controller_Pets).
LC.widgets["petPanel.list"] = {
    tooltip = false,
    kind = "scrollbox", ["in"] = "pets.list",
    binding = "pets.items", rowKind = "petRow", spacing = 1, order = 10,
    visible = "pets.showList_names",
}
LC.widgets["petPanel.grid"] = {
    tooltip = false,
    kind = "cardGrid", ["in"] = "pets.list",
    binding = "pets.items", cellKind = "petPicture",
    cellSize = 86, cellHeight = 112, cellSpacing = 4, rowSpacing = 4, fixedGutter = true,
    order = 20,
    visible = "pets.showList_pictures",
}
_section("pets.listBlank", "pets.list", 30, {
    layout = "vertical", gap = "sm", visible = "pets.isBlank",
    padding = { top = 90, right = 16, bottom = 0, left = 16 },
})
_label("petPanel.blankLabel", "pets.listBlank", 10, {
    font = "body", justifyH = "CENTER", wrap = true, width = "fill", height = 50, binding = "pets.blankText",
})

-- ===== The Filters bar =======================================================

Kit.Overlay("pets.bar", "petBarPanel", "gilt", {})
_section("pets.barBody", "pets.bar",     10, { layout = "vertical", padding = 10, gap = "sm" })
_section("pets.barRow",  "pets.barBody", 10, { layout = "horizontal", height = 24, gap = "sm" })
for i, menu in ipairs(C.PETS.FILTER_MENUS) do
    LC.widgets["petBarPanel.filterMenu_" .. menu.id] = {
        tooltip = false,
        kind = "dropdown", ["in"] = "pets.barRow", variant = "menu", multi = true, font = "button",
        width = "fill", height = 24, order = i,
        placeholder = "locale:" .. menu.label,
        -- Named, not bound: read when the menu opens.
        rows      = "pets.filterMenu_" .. menu.id,
        ticks     = "pets.ticks",
        counts    = "pets.filterCounts_" .. menu.id,
        scroll    = not menu.columns,
        columns   = menu.columns,
        menuWidth = menu.columns and 370 or 210,
        binding   = { count = "pets.filterMenuCount_" .. menu.id },
        dispatch  = { type = "PETS_TOGGLE_FILTER", payloadKey = "tick" },
    }
end

-- ===== The large picture =====================================================

_section("pets.stage", "petDetailPanel", 10, { layout = "fill" })
LC.widgets["petDetailPanel.stage"] = {
    tooltip = false,
    kind = "petScene", ["in"] = "pets.stage", order = 10,
    binding = { scene = "pets.scene", bg = "decor.previewBg", sceneEdges = "pets.sceneEdges" },
}

Kit.Overlay("pets.name", "petNamePanel", "picture", {})
_section("pets.nameBody",  "pets.name",     10, { layout = "vertical", gap = "sm",
                                                  padding = { top = 17, right = 20, bottom = 0, left = 24 } })
_section("pets.nameRow",   "pets.nameBody", 10, { layout = "horizontal", height = 26, gap = 6 })
_section("pets.arrowsRow", "pets.nameBody", 30, { layout = "horizontal", visible = "pets.showStrip" })
_label("petNamePanel.title", "pets.nameRow", 10, {
    font = "title", role = "HeadingOnPicture", width = "fill", height = 26, wrap = false, shrink = 12,
    binding = "pets.card.title",
})
_button("petNamePanel.backgroundBtn", "pets.nameRow", 30, {
    tooltip = false, text = "locale:DECOR_BACKGROUND_BTN", binding = { active = "decor.isBackgroundOpen" },
})
_button("petNamePanel.fullViewBtn", "pets.nameRow", 40, {
    tooltip = false, binding = { text = "decor.stage.fullViewText", active = "decor.isFullView" },
    visible = "pets.hasSelection",
})
_label("petNamePanel.facts", "pets.nameBody", 20, {
    font = "body", role = "TextOnPicture", justifyV = "TOP", wrap = true, width = "fill", height = STAGE.FACTS_HEIGHT,
    binding = "pets.card.facts",
})
_button("petNamePanel.previousBtn", "pets.arrowsRow", 10, { tooltip = false, font = "heading", text = "<", width = 34, height = 60 })
_spacer("petNamePanel.arrowSpacer", "pets.arrowsRow", 20, "fill")
_button("petNamePanel.nextBtn",     "pets.arrowsRow", 30, { tooltip = false, font = "heading", text = ">", width = 34, height = 60 })

_section("pets.strip", "petStripPanel", 10, { layout = "fill", padding = { top = 0, right = 24, bottom = 20, left = 24 } })
LC.widgets["petStripPanel.pictures"] = {
    tooltip = false,
    kind = "pictureWall", ["in"] = "pets.strip", cellKind = "petStripPicture",
    columns = STAGE.STRIP_COUNT, gap = 4, order = 10,
    binding = "pets.strip.items",
}

-- ===== The box: what it does on its own ======================================

Kit.Overlay("pets.box", "petBoxPanel", "plaque", { padding = { top = 0, right = 16, bottom = 15, left = 16 } })
_section("pets.boxBody", "pets.box",     10, { layout = "vertical", gap = "sm",
                                               padding = { top = 9, right = 10, bottom = 10, left = 10 } })
_section("pets.boxHead", "pets.boxBody", 10, { layout = "horizontal", height = 26, gap = 8 })
_section("pets.boxFoot", "pets.boxBody", 40, { layout = "horizontal", height = 24, gap = 5 })
_label("petBoxPanel.title", "pets.boxHead", 10, {
    font = "subheading", role = "TextHeading", text = "locale:PETS_MOVES_TITLE", width = "fill", height = 22, wrap = false,
})
_button("petBoxPanel.soundBtn", "pets.boxHead", 20, {
    tooltip = { recipe = "PetSound" }, font = "small", height = 22,
    binding = { text = "pets.soundText" }, visible = "pets.showSound",
})
_button("petBoxPanel.foldBtn", "pets.boxHead", 30, {
    tooltip = false, font = "small", height = 22, binding = { text = "decor.stage.foldText" },
})
LC.widgets["petBoxPanel.moves"] = {
    tooltip = false,
    kind = "petMoves", ["in"] = "pets.boxBody", width = "fill", height = 28, order = 20,
    binding = "pets.moves", visible = "pets.showBoxRows",
}
LC.widgets["petBoxPanel.also"] = {
    tooltip = false,
    kind = "chipStrip", skin = "Bare", ["in"] = "pets.boxBody", cellKind = "petAlsoChip",
    width = "fill", height = "auto", order = 30,
    binding = "pets.also", visible = "pets.showAlso",
}

-- What it stands on, and whether you stand beside it.
_label("petBoxPanel.showOnLabel", "pets.boxFoot", 10, {
    font = "small", role = "TextStatus", text = "locale:PETS_SHOW_ON", width = "auto", height = 22,
})
_button("petBoxPanel.showOn_floor", "pets.boxFoot", 11, {
    tooltip = false, font = "small", text = "locale:PETS_SIZE_FLOOR", binding = { active = "pets.isOnFloor" },
})
for i, decorID in ipairs(C.PETS.SCENE_DECOR) do
    _button("petBoxPanel.showOn_" .. decorID, "pets.boxFoot", 11 + i, {
        tooltip = false, font = "small",
        binding = { text = "pets.nameOf_" .. decorID, active = "pets.isOn_" .. decorID },
    })
end
LC.widgets["petBoxPanel.besideYou"] = {
    tooltip = false,
    kind = "checkbox", ["in"] = "pets.boxFoot", font = "small", checkSize = 20,
    text = "locale:PETS_BESIDE_YOU", width = "auto", height = 20, order = 20,
    binding = { checked = "pets.isBesideYou" },
}
_spacer("petBoxPanel.footSpacer", "pets.boxFoot", 30, "fill")
_button("petDetailPanel.summonBtn", "pets.boxFoot", 40, {
    tooltip = false, variant = "primary",
    binding = { text = "pets.summonLabel", enabled = "pets.summonEnabled" },
})
