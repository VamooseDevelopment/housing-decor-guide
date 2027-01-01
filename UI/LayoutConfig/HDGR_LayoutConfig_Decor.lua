-- HDGR_LayoutConfig_Decor.lua
-- ============================================================================
-- Per-tab LayoutConfig file. Mutates HDG.LayoutConfig at file-load time
-- after the main UI/HDGR_LayoutConfig.lua has assembled the base table.
--
-- The Decor screen: the list and its filters on the left, one large picture on the
-- right with everything else laid over it. The right side's panels share its ground, so
-- each one that covers another carries a `level`:
--   decorPanel          the filters, the list, what acts on the list
--   decorDetailPanel    the picture, over the whole right side
--   decorNamePanel      the frame round it, the name and facts, Background and Full view
--   decorWallPanel      several selected: a picture of each, in the large picture's place
--   decorPlaquePanel    How to get it / Where to get them, along the foot
--   decorStripPanel     Full view: the list as a strip, along the foot
--   decorBarPanel       the open set's filter menus, over the top of the picture
--   decorBackgroundPanel  the choice of backgrounds
-- Pets, the other half of the screen, lays its own panels in the same cells with the same
-- makers (HDG.StageLayout; HDGR_LayoutConfig_Pets.lua). What shows when, and every size that
-- moves, is UI/HDGR_Selectors_DecorStage.lua.

HDG = HDG or {}
local LC = HDG.LayoutConfig
local C  = HDG.Constants
local STAGE = C.DECOR_STAGE

-- ===== View ==================================================================

LC.window.views.decor = {
    controllers = { "decor", "decorStage", "pets" },
    width    = C.SCREEN.WIDTH,
    height   = C.SCREEN.HEIGHT,
    -- Static fallbacks; the selectors give the bar, the plaque and the list their sizes.
    columns  = { STAGE.LIST_WIDTH, "fill" },
    rows     = { 0, "fill", 0 },
    dynamicColumns = "decor.gridColumns",
    dynamicRows    = "decor.gridRows",
    cells    = {
        side   = { col = 1, row = 1, colSpan = 1, rowSpan = 3 },
        bar    = { col = 2, row = 1, colSpan = 1, rowSpan = 1 },
        stage  = { col = 2, row = 2, colSpan = 1, rowSpan = 2 },
        wall   = { col = 2, row = 2, colSpan = 1, rowSpan = 1 },
        foot   = { col = 2, row = 3, colSpan = 1, rowSpan = 1 },
    },
}

-- ===== Panels ================================================================

-- The panel maker of one view (Shop by Vendor lays its own with it).
local function _panelsOf(view)
    return function(id, cell, level, visible)
        LC.panels[id] = {
            kind = "panel", skin = "Bare", level = level,
            cell = { [view] = cell }, visibleInViews = { view }, visible = visible,
        }
    end
end
local _panel = _panelsOf("decor")
_panel("decorDetailPanel",     "stage", 1,  "decor.showDecorDetail")
_panel("decorPanel",           "side",  4,  "decor.showSide")
_panel("decorNamePanel",       "stage", 14, "decor.showDecorDetail")
_panel("decorWallPanel",       "wall",  20, "decor.showWall")
_panel("decorPlaquePanel",     "foot",  24, "decor.showPlaque")
_panel("decorStripPanel",      "foot",  24, "decor.showStrip")
_panel("decorBarPanel",        "bar",   30, "decor.showFilterBar")
_panel("decorBackgroundPanel", "stage", 40, "decor.isBackgroundOpen")

-- ===== Sections ==============================================================
-- An overlay section holds a backing and the section that stands on it.

local function _overlay(id, panel, look, spec)
    spec["in"], spec.layout, spec.order = panel, "fill", spec.order or 10
    LC.sections[id] = spec
    LC.widgets[panel .. "." .. look .. "Backing"] = {
        tooltip = false, kind = "backing", look = look, ["in"] = id, order = 1,
    }
end
local function _section(id, parent, order, spec)
    spec["in"], spec.order = parent, order
    LC.sections[id] = spec
end

-- The side: Decor | Pets, the set buttons, the finder, the list under its heading, the foot.
_overlay("decor.side", "decorPanel", "panel", {})
_section("decor.sideBody",  "decor.side",     10, { layout = "vertical", padding = 8, gap = 7 })
_section("decor.modes",     "decor.sideBody",  5, { layout = "horizontal", height = STAGE.MODES_HEIGHT, gap = 5, padding = { top = 0, right = 0, bottom = 4, left = 0 } })
_section("decor.sets",      "decor.sideBody", 10, { layout = "horizontal", height = 24, gap = 5 })
_section("decor.finder",    "decor.sideBody", 20, { layout = "fill", height = "content" })
_section("decor.finderBody", "decor.finder",  10, { layout = "vertical", height = "content", padding = 5, gap = "sm" })
_section("decor.quick",     "decor.finderBody", 20, { layout = "horizontal", height = 22, gap = 6 })
-- A line of its own: the list is too narrow for three switches in the longer languages.
_section("decor.quickNew",  "decor.finderBody", 25, { layout = "horizontal", height = 22, gap = 6, visible = "decor.showNewIn" })
_section("decor.listHead",  "decor.sideBody", 30, { layout = "horizontal", height = 24, gap = 5 })
_section("decor.list",      "decor.sideBody", 40, { layout = "fill", chrome = "inset" })
_section("decor.sideFoot",  "decor.sideBody", 50, { layout = "horizontal", height = 24, gap = 5 })

_section("decor.stage", "decorDetailPanel", 10, { layout = "fill" })

-- Over the picture: the name and its buttons, then the facts, or Full view's arrows.
_overlay("decor.name", "decorNamePanel", "picture", {})
_section("decor.nameBody",  "decor.name",     10, { layout = "vertical", gap = "sm",
                                                    padding = { top = 17, right = 20, bottom = 0, left = 24 } })
_section("decor.nameRow",   "decor.nameBody", 10, { layout = "horizontal", height = 26, gap = 6 })
_section("decor.factsRow",  "decor.nameBody", 20, { layout = "horizontal", height = STAGE.FACTS_HEIGHT, visible = "decor.showFacts" })
_section("decor.arrowsRow", "decor.nameBody", 30, { layout = "horizontal", visible = "decor.isFullView" })

_section("decor.wall", "decorWallPanel", 10, { layout = "fill", padding = { top = 62, right = 24, bottom = 6, left = 24 } })
_section("decor.strip", "decorStripPanel", 10, { layout = "fill", padding = { top = 0, right = 24, bottom = 20, left = 24 } })

-- The plaque: heading, its rows, the note or its box, what to do with the piece.
_overlay("decor.plaque", "decorPlaquePanel", "plaque", { padding = { top = 0, right = 16, bottom = 15, left = 16 } })
_section("decor.plaqueBody", "decor.plaque",     10, { layout = "vertical", gap = "sm",
                                                       padding = { top = 9, right = 10, bottom = 10, left = 10 } })
_section("decor.plaqueHead", "decor.plaqueBody", 10, { layout = "horizontal", height = 26, gap = 8 })
_section("decor.actions",    "decor.plaqueBody", 40, { layout = "horizontal", height = 24, gap = 5 })

-- The open set's menus, six to a row.
_overlay("decor.bar", "decorBarPanel", "gilt", {})
_section("decor.barBody", "decor.bar", 10, { layout = "vertical", padding = 10, gap = "sm" })

_section("decor.backgroundBody", "decorBackgroundPanel", 10, { layout = "vertical",
                                                     padding = { top = 48, right = 20, bottom = 0, left = 0 } })
_section("decor.backgroundRow", "decor.backgroundBody", 10, { layout = "horizontal", height = 184 })
_section("decor.backgrounds", "decor.backgroundRow", 20, { layout = "fill", width = 452, padding = 8, chrome = "popover" })

-- ===== Widget makers =========================================================

local function _button(id, section, order, spec)
    spec.kind, spec["in"], spec.order = "button", section, order
    spec.font    = spec.font or "button"
    spec.text    = spec.text or ""            -- its binding fills it
    spec.width   = spec.width or "auto"
    spec.height  = spec.height or 24
    spec.variant = spec.variant or "tertiary"
    LC.widgets[id] = spec
end
local function _label(id, section, order, spec)
    spec.kind, spec["in"], spec.order, spec.tooltip = "label", section, order, false
    spec.text = spec.text or ""
    LC.widgets[id] = spec
end
local function _spacer(id, section, order, width)
    LC.widgets[id] = { tooltip = false, kind = "spacer", ["in"] = section, width = width, height = 10, order = order }
end

-- Decor | Pets: which half of the screen shows, on a line of its own over the filters.
local function _modeSwitch(panel, section)
    for i, mode in ipairs({ "decor", "pets" }) do
        _button(panel .. ".mode_" .. mode, section, i, {
            tooltip = false, text = "locale:DECOR_MODE_" .. mode:upper(), width = "fill",
            binding = { active = "decor.isMode_" .. mode }, view = mode,
        })
    end
end
-- The list as names or as pictures.
local function _listViews(panel, section)
    for i, mode in ipairs({ "names", "pictures" }) do
        LC.widgets[panel .. ".view_" .. mode] = {
            tooltip = { recipe = mode == "names" and "DecorNames" or "DecorPictures" },
            kind = "glyphButton", ["in"] = section, glyph = mode,
            width = 26, height = 24, order = 20 + i,
            binding = { active = "decor.isListMode_" .. mode },
        }
    end
end
local function _clearAll(panel, section, order, spec)
    spec.tooltip, spec.text = { recipe = "DecorClear" }, "locale:COMMON_CLEAR_ALL"
    spec.font, spec.height, spec.variant = "small", 20, "primary"
    _button(panel .. ".resetFilters", section, order, spec)
end
-- What the filters hold, on a line of its own: one chip per tick, a click removes it, and
-- Clear all at the end. Only while there is something to clear.
local function _filterChips(panel, view, chips)
    _section(view .. ".picked", view .. ".finderBody", 30, { layout = "horizontal", height = "content", gap = 6,
                                                             visible = view .. ".filterActive" })
    LC.widgets[panel .. ".chips"] = {
        tooltip = false,
        kind = "chipStrip", skin = "Bare", ["in"] = view .. ".picked",
        cellKind = chips.cellKind,
        width = "fill", height = "auto", order = 10,
        binding = chips.binding,
    }
    _clearAll(panel, view .. ".picked", 20, {})
end
HDG.StageLayout = {
    PanelsOf = _panelsOf, Panel = _panel, Overlay = _overlay, Section = _section,
    Button = _button, Label = _label, Spacer = _spacer,
    ModeSwitch = _modeSwitch, ListViews = _listViews, FilterChips = _filterChips, ClearAll = _clearAll,
}

-- ===== The side: filters =====================================================

_modeSwitch("decorPanel", "decor.modes")

-- What, From, Looks: each opens its bar of menus over the picture, and closes it again.
for i, set in ipairs(C.DECOR_FILTER_SETS) do
    LC.widgets["decorPanel.set_" .. set.id] = {
        tooltip = false,
        kind = "setButton", ["in"] = "decor.sets", font = "button",
        text = "locale:" .. set.label, width = "fill", height = 24, order = i * 10,
        binding = { open = "decor.isFilterSet_" .. set.id, count = "decor.filterSetCount_" .. set.id },
    }
end

LC.widgets["decorPanel.blockBacking"] = {
    tooltip = false, kind = "backing", look = "block", ["in"] = "decor.finder", order = 1,
    binding = { active = "decor.filterActive" },
}
LC.widgets["decorPanel.search"] = {
    search = true,   -- magnifier + clear "x", as Recipe Sources (Vamoose, 2026-10-26)
    tooltip = { recipe = "DecorSearchHelp" },
    kind = "editbox", ["in"] = "decor.finderBody", font = "body",
    height = 24, width = "fill", order = 10,
    multiline = false,
    placeholder = "locale:DECOR_SEARCH_PLACEHOLDER",
    -- Its placeholder names decor, so pets mode has petPanel.search instead. Both write
    -- session.ui.decor.searchQuery, so the query survives the switch. Bound back from
    -- state so a jump from another window (UI_FILTER_RESET) clears the box it can't reach.
    binding = { text = "decor.filterQuery" },
}
-- The ticks with a switch of their own (Constants.DECOR_QUICK_TICKS). Wired in Controller_Decor.
LC.widgets["decorPanel.onlyUncollectedToggle"] = {
    tooltip = false,
    kind = "checkbox", ["in"] = "decor.quick", font = "small", checkSize = 20,
    text = "locale:DECOR_UNCOLLECTED", width = "auto", height = 20, order = 10,
    binding = { checked = "decor.onlyUncollected" },
}
LC.widgets["decorPanel.newInToggle"] = {
    tooltip = false,
    kind = "checkbox", ["in"] = "decor.quickNew", font = "small", checkSize = 20,
    text = "", width = "auto", height = 20, order = 10,
    binding = { text = "decor.newInText", checked = "decor.onlyNew" },
}
-- The heart the list marks a favorite with: red while only favorites are listed, gray while not.
LC.widgets["decorPanel.onlyFavoritesToggle"] = {
    tooltip = { recipe = "DecorOnlyFavorites" },
    kind = "iconToggle", ["in"] = "decor.quick", font = "small",
    glyph = C.FAVORITE_ATLAS, size = 18, dimWhenInactive = false, grayWhenInactive = true,
    text = "locale:DECOR_FV_FAVORITES", width = "auto", height = 20, order = 20,
    binding = { active = "decor.onlyFavorites" },
}
_filterChips("decorPanel", "decor", { cellKind = "decorFilterChip", binding = "decor.filterChips" })

-- ===== The side: the list ====================================================

_label("decorPanel.count", "decor.listHead", 10, {
    font = "subheading", width = "fill", height = 20, wrap = false, shrink = 10, binding = "decor.countLabel",   -- it can name a whole search
})
-- Sort, and whether a decor has to fit every filter: one menu, a choice of each.
LC.widgets["decorPanel.sortDropdown"] = {
    tooltip = false,
    kind = "dropdown", ["in"] = "decor.listHead", variant = "menu", font = "small",
    width = 104, height = 24, order = 20, menuWidth = 170,
    placeholder = "locale:DECOR_SORT_NAME",
    rows     = "decor.sortMenuItems",
    ticks    = "decor.sortMenuTicks",
    binding  = { text = "decor.sortButtonText" },
    dispatch = { type = "DECOR_SET_LIST_ORDER", payloadKey = "order" },
}
_listViews("decorPanel", "decor.listHead")
LC.widgets["decorPanel.list"] = {
    tooltip = false,
    kind = "scrollbox", ["in"] = "decor.list",
    binding = "decor.items",
    rowKind = "decorRow",
    spacing = 1,
    -- No `selection`: several rows can be selected, and Controller_Decor stamps
    -- them from the Store (WireStoreSelectionSync's pickStates).
    order = 10,
    visible = "decor.showList_names",
}
LC.widgets["decorPanel.grid"] = {
    tooltip = false,
    kind = "cardGrid", ["in"] = "decor.list",
    binding = "decor.items",
    cellKind = "decorPicture",
    cellSize = 86, cellHeight = 112, cellSpacing = 4, rowSpacing = 4, fixedGutter = true,
    order = 20,
    visible = "decor.showList_pictures",
}

-- What stands in for the list: reading the catalog, the catalog failing, nothing fits.
local function _listState(id, visible, top)
    _section(id, "decor.list", 30, { layout = "vertical", gap = "sm", visible = visible,
                                     padding = { top = top, right = 16, bottom = 0, left = 16 } })
end
_listState("decor.listLoading", "decor.showLoading", 90)
_listState("decor.listError",   "decor.showError",   80)
_listState("decor.listBlank",   "decor.isBlank",     90)
_label("decorPanel.loadingLabel", "decor.listLoading", 10, {
    text = "locale:DECOR_LOADING", font = "body", justifyH = "CENTER", width = "fill", height = 22,
})
-- A wedged sweep only recovers on a re-kick, and a view switch is the retry gesture
-- (_OnViewChange loading arm).
_label("decorPanel.retryHint", "decor.listLoading", 20, {
    text = "locale:DECOR_LOADING_RETRY", role = "TextInfo", font = "small", justifyH = "CENTER",
    wrap = true, width = "fill", height = 30,
})
_label("decorPanel.errorHeadline", "decor.listError", 10, {
    text = "locale:DECOR_ERROR_HEADLINE", role = "TextWarning", font = "body", justifyH = "CENTER",
    wrap = true, width = "fill", height = 34,
})
_label("decorPanel.errorSub", "decor.listError", 20, {
    text = "locale:DECOR_ERROR_SUB", font = "body", justifyH = "CENTER", wrap = true, width = "fill", height = 50,
})
_label("decorPanel.blankLabel", "decor.listBlank", 10, {
    text = "locale:DECOR_BLANK", font = "body", justifyH = "CENTER", wrap = true, width = "fill", height = 50,
})

_button("decorPanel.selectAllBtn", "decor.sideFoot", 10, {
    tooltip = { recipe = "DecorSelectAll" }, font = "small", text = "locale:DECOR_SELECT_ALL",
})
-- Mouse hints: what each click on a row does.
LC.widgets["decorPanel.clickHints"] = {
    tooltip = false,   -- self-owned tooltip composed from leftText/rightText
    kind = "clickHints", ["in"] = "decor.sideFoot",
    leftText  = "locale:DECOR_HINT_LEFT",
    rightText = "locale:DECOR_HINT_RIGHT",
    shiftText = "locale:DECOR_HINT_SHIFT",
    ctrlText  = "locale:DECOR_HINT_CTRL",
    width = 34, height = 16, order = 20,
}
_spacer("decorPanel.footSpacer", "decor.sideFoot", 30, "fill")
-- The list of what you have in storage, to destroy from. Red: it leads somewhere final.
_button("decorPanel.onlyStoredToggle", "decor.sideFoot", 50, {
    tooltip = { recipe = "DecorStoredFilter" }, font = "small", text = "locale:DECOR_DESTROY_TOGGLE",
    textTone = "error", binding = { active = "decor.onlyStored" }, toggle = "onlyStored",
})

-- ===== The bar of filter menus ================================================
-- One menu button per Constants.DECOR_FILTER_MENUS entry: any number of ticks in any
-- number of menus. A tick dispatches DECOR_TOGGLE_FILTER; the menu's first row clears it.
local MENU_WIDTH = { zone = 250, rep = 250, price = 250, color = 300 }   -- 220 for every other
local ACROSS = C.DECOR_FILTER_BAR_COLUMNS

local function _barRow(set, row)
    local id = ("decor.bar_%s_%d"):format(set.id, row)
    _section(id, "decor.barBody", row, { layout = "horizontal", height = 24, gap = "sm",
                                         visible = "decor.isFilterSet_" .. set.id })
    return id
end
local function _menuButton(menu, section, order)
    LC.widgets["decorBarPanel.filterMenu_" .. menu.id] = {
        tooltip = false,
        kind = "dropdown", ["in"] = section, variant = "menu", multi = true, font = "button",
        width = "fill", height = 24, order = order,
        placeholder = "locale:" .. menu.label,
        -- What the menu reads when it opens: named, not bound, so twenty menus'
        -- rows are not built for a tab on which none is open.
        rows      = "decor.filterMenu_" .. menu.id,
        ticks     = "decor.filterTicks",
        counts    = "decor.filterCounts_" .. menu.id,
        scroll    = not (menu.tree or menu.columns),
        columns   = menu.columns,
        find      = menu.find and "locale:" .. menu.find,
        menuWidth = MENU_WIDTH[menu.id] or 220,
        -- What the closed button shows: how many of its menu's values are ticked.
        binding   = { count = "decor.filterMenuCount_" .. menu.id },
        dispatch  = { type = "DECOR_TOGGLE_FILTER", payloadKey = "tick" },
    }
end
for _, set in ipairs(C.DECOR_FILTER_SETS) do
    local menus = HDG.DecorFilters.MenusOfSet[set.id]
    for row = 1, math.ceil(#menus / ACROSS) do
        local section = _barRow(set, row)
        for col = 1, ACROSS do
            local menu = menus[(row - 1) * ACROSS + col]
            if menu then
                _menuButton(menu, section, col)
            else   -- keeps a short row's buttons the width of the others
                _spacer(("decorBarPanel.gap_%s_%d"):format(set.id, col), section, col, "fill")
            end
        end
    end
end

-- ===== The large picture =====================================================

-- 3D model preview. Dispatcher calls HDG.HousingCatalogObserver:Resolve (keeps selectors pure).
LC.widgets["decorDetailPanel.itemPreview"] = {
    tooltip = false,
    kind = "modelPreview", ["in"] = "decor.stage",
    order = 10,
    binding = { itemID = "decor.stage.modelItemID", variantKey = "decor.selectedVariantKey",
                bg = "decor.previewBg", sceneEdges = "decor.stage.sceneEdges" },
    showControls = true,
    showCorbels  = false,
    showAtlas    = false,
    bgTile         = true,                           -- the dark backdrop (the "default" background)
    configurableBg = true,                           -- the background picker puts an atlas over it
    fit            = { width = 0.8, height = 0.94 }, -- the model fills this much of its room
    placeholder    = "",                             -- the name over the picture says it
    sceneInsets    = { top = STAGE.SCENE_TOP, right = 8, bottom = STAGE.CAMERA_ROOM, left = 8 },
    defaultSceneID = 859,   -- HOUSING_CATALOG_DECOR_MODELSCENEID_DEFAULT (12.0.5)
}

_label("decorNamePanel.title", "decor.nameRow", 10, {
    font = "title", role = "HeadingOnPicture", width = "fill", height = 26, wrap = false, shrink = 12,
    binding = "decor.stage.title",
})
_button("decorNamePanel.cartBtn", "decor.nameRow", 20, {
    tooltip = { recipe = "CartAdd" }, binding = { text = "decor.stage.cartText", active = "decor.isOnShoppingList" },
    visible = "decor.showNameCart",
})
-- Find similar: the piece's own words become the filters, the closest fits first
-- (DECOR_FIND_SIMILAR).
_button("decorDetailPanel.findSimilarBtn", "decor.nameRow", 25, {
    tooltip = { recipe = "DecorFindSimilar" }, text = "locale:DECOR_FIND_SIMILAR", visible = "decor.showPiecePlaque",
})
-- Up here because the plaque's row is full once its buttons carry a count.
_button("decorDetailPanel.picksQueueBtn", "decor.nameRow", 24, {
    tooltip = { recipe = "DecorPicksQueue" }, binding = { text = "decor.picksQueueText" },
    visible = "decor.showPicksQueue",
})
_button("decorDetailPanel.picksClearBtn", "decor.nameRow", 25, {
    tooltip = false, text = "locale:DECOR_CLEAR_SELECTION", visible = "decor.showWall",
})
_button("decorNamePanel.backgroundBtn", "decor.nameRow", 30, {
    tooltip = false, text = "locale:DECOR_BACKGROUND_BTN", binding = { active = "decor.isBackgroundOpen" },
})
_button("decorNamePanel.fullViewBtn", "decor.nameRow", 40, {
    tooltip = false, binding = { text = "decor.stage.fullViewText", active = "decor.isFullView" },
    visible = "decor.showFacts",
})
_label("decorNamePanel.facts", "decor.factsRow", 10, {
    font = "body", role = "TextOnPicture", justifyV = "TOP", wrap = true, width = "fill", height = STAGE.FACTS_HEIGHT,
    binding = "decor.stage.facts",
})
_button("decorNamePanel.previousBtn", "decor.arrowsRow", 10, { tooltip = false, font = "heading", text = "<", width = 34, height = 60 })
_spacer("decorNamePanel.arrowSpacer", "decor.arrowsRow", 20, "fill")
_button("decorNamePanel.nextBtn",     "decor.arrowsRow", 30, { tooltip = false, font = "heading", text = ">", width = 34, height = 60 })

LC.widgets["decorBackgroundPanel.choices"] = {
    tooltip = false,
    kind = "pictureWall", ["in"] = "decor.backgrounds", cellKind = "decorBackground",
    columns = 4, gap = 6, order = 10,
    binding = "decor.backgroundChoices",
}
_spacer("decorBackgroundPanel.spacer", "decor.backgroundRow", 10, "fill")

-- Several selected: a picture of each. Full view: the list's own neighbours.
LC.widgets["decorWallPanel.pictures"] = {
    tooltip = false,
    kind = "pictureWall", ["in"] = "decor.wall", cellKind = "decorWallPicture", gap = 8, order = 10,
    binding = { items = "decor.wall.items", columns = "decor.wall.columns" },
}
LC.widgets["decorStripPanel.pictures"] = {
    tooltip = false,
    kind = "pictureWall", ["in"] = "decor.strip", cellKind = "decorStripPicture",
    columns = STAGE.STRIP_COUNT, gap = 4, order = 10,
    binding = "decor.strip.items",
}

-- ===== The plaque ============================================================

_label("decorPlaquePanel.title", "decor.plaqueHead", 10, {
    font = "subheading", role = "TextHeading", width = "fill", height = 22, wrap = false, binding = "decor.plaque.title",
})
_label("decorPlaquePanel.price", "decor.plaqueHead", 20, {
    font = "subheading", justifyH = "RIGHT", width = "auto", height = 22, binding = "decor.plaque.priceText",
})
-- Only in the Destroy decor list, for a piece with a copy to destroy.
_button("decorDetailPanel.destroyBtn", "decor.plaqueHead", 30, {
    tooltip = { recipe = "DecorDestroy" }, font = "small", text = "locale:DECOR_DESTROY_BTN", height = 22,
    textTone = "error", visible = "decor.showDestroyButton",
})
_button("decorPlaquePanel.foldBtn", "decor.plaqueHead", 40, {
    tooltip = false, font = "small", height = 22, binding = { text = "decor.stage.foldText" },
    visible = "decor.showPiecePlaque",
})
for i, list in ipairs({ { "howList", "decor.stage.howRows", "decor.showHowRows" },
                        { "placeList", "decor.wall.placeRows", "decor.showWall" } }) do
    LC.widgets["decorPlaquePanel." .. list[1]] = {
        tooltip = false,
        kind = "scrollbox", skin = "Bare", ["in"] = "decor.plaqueBody", rowKind = "decorHowRow",
        binding = list[2], visible = list[3], order = 20 + i,
    }
end
LC.widgets["decorDetailPanel.note"] = {
    tooltip = false,
    kind = "editbox", ["in"] = "decor.plaqueBody", font = "body",
    height = STAGE.NOTE_HEIGHT - 4, width = "fill", order = 30,
    multiline   = true,
    placeholder = "locale:DECOR_NOTE_PLACEHOLDER",
    binding = { text = "decor.selectedItem.note" },
    visible = "decor.isNoteOpen",
}
_label("decorDetailPanel.noteLine", "decor.plaqueBody", 31, {
    font = "body", width = "fill", height = STAGE.NOTE_LINE - 4, wrap = false,
    binding = "decor.noteLine", visible = "decor.showNoteLine",
})

-- What to do with the piece, or with everything selected (HDGR_Controller_DecorPicks).
_button("decorDetailPanel.cartBtn", "decor.actions", 10, {
    tooltip = { recipe = "CartAdd" }, font = "small", variant = "primary",
    binding = { text = "decor.stage.cartText", active = "decor.isOnShoppingList" },
})
_button("decorDetailPanel.wishBtn", "decor.actions", 15, {
    tooltip = { recipe = "WishlistAdd" }, font = "small",
    binding = { text = "decor.stage.wishText", active = "decor.isOnWishlist" },
})
_button("decorDetailPanel.favoriteBtn", "decor.actions", 20, {
    tooltip = { recipe = "DecorFavorite" }, font = "small",
    binding = { text = "decor.stage.favoriteText", active = "decor.picksAllFavorite" },
})
_button("decorDetailPanel.myTagsBtn", "decor.actions", 30, {
    tooltip = { recipe = "DecorMyTags" }, font = "small", binding = { text = "decor.stage.tagsText" },
})
_button("decorDetailPanel.noteBtn", "decor.actions", 40, {
    tooltip = false, font = "small", text = "locale:DECOR_NOTE_BTN", binding = { active = "decor.isNoteOpen" },
    visible = "decor.showPiecePlaque",
})
_spacer("decorPlaquePanel.actionSpacer", "decor.actions", 50, "fill")
_button("decorDetailPanel.linkBtn", "decor.actions", 90, {
    tooltip = { recipe = "DecorLink" }, font = "small", text = "locale:COMMON_LINK", visible = "decor.showPiecePlaque",
})
_button("decorDetailPanel.wowheadBtn", "decor.actions", 100, {
    tooltip = { recipe = "WowheadLink" }, font = "small", text = "locale:COMMON_WOWHEAD", visible = "decor.showPiecePlaque",
})
