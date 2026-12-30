-- HDGR_LayoutConfig_Warehouse.lua
-- ============================================================================
-- Per-tab LayoutConfig file. Mutates HDG.LayoutConfig at file-load time.
--
-- The Warehouse: what you hold. Lumber takes the whole width, Materials a list and a page.
--   warehouseLumberPanel   the lumber table; the decor the picked one goes to, the farming runs
--   warehouseSidePanel     the materials' filters and list
--   warehousePagePanel     the picked material: where it is, what the queue takes, what it makes
-- What shows when is UI/HDGR_Selectors_Warehouse.lua; the rows are
-- UI/HDGR_Controller_WarehouseRows.lua's, the decor UI/HDGR_Controller_DecorTiles.lua's, and
-- the table's head is Goblin's.

HDG = HDG or {}
local LC  = HDG.LayoutConfig
local C   = HDG.Constants
local P   = C.WAREHOUSE_STAGE
local Kit = HDG.StageLayout
local _section, _button, _label, _spacer = Kit.Section, Kit.Button, Kit.Label, Kit.Spacer

LC.window.views.warehouse = {
    controllers = { "warehouse" },
    width    = C.SCREEN.WIDTH,
    height   = C.SCREEN.HEIGHT,
    columns  = { C.DECOR_STAGE.LIST_WIDTH, "fill" },
    rows     = { "fill" },
    cells    = {
        whole = { col = 1, row = 1, colSpan = 2, rowSpan = 1 },
        side  = { col = 1, row = 1, colSpan = 1, rowSpan = 1 },
        page  = { col = 2, row = 1, colSpan = 1, rowSpan = 1 },
    },
}
local _panel = Kit.PanelsOf("warehouse")
_panel("warehouseLumberPanel", "whole", 4, "warehouse.isMode_lumber")
_panel("warehouseSidePanel",   "side",  4, "warehouse.isMode_materials")
_panel("warehousePagePanel",   "page",  4, "warehouse.isMode_materials")

-- A box with rounded corners, and the section on it.
local function _box(panel, id, parent, order, spec)
    _section(id .. "Box", parent, order, { layout = "fill", width = spec.width, height = spec.height })
    LC.widgets[panel .. "." .. id:gsub("^wh%.", "") .. "Backing"] = {
        tooltip = false, kind = "backing", look = "plaque", ["in"] = id .. "Box", order = 1,
    }
    _section(id, id .. "Box", 10, { layout = "vertical", gap = spec.gap or 5, padding = { top = 9, right = 12, bottom = 9, left = 12 } })   -- exception(optional): most boxes' parts stand this close
end
-- A box's heading, and beside it what `count` says.
local function _boxHead(panel, id, title, count)
    local name = id:gsub("^wh%.", "")
    _section(id .. "Head", id, 1, { layout = "horizontal", height = 20, gap = 10 })
    title.font, title.role, title.height, title.wrap = "subheading", "TextHeading", 20, false
    title.width = count and "auto" or "fill"
    _label(panel .. "." .. name .. "Title", id .. "Head", 10, title)
    if not count then return end   -- exception(optional): the farming runs are not counted
    _label(panel .. "." .. name .. "Count", id .. "Head", 20, {
        font = "body", width = "fill", height = 20, wrap = false, shrink = 9, binding = count,
    })
end
-- The screen's name and Lumber | Materials, over either half.
local function _top(panel, parent)
    local id = panel .. "Top"
    _section(id, parent, 10, { layout = "horizontal", height = 26, gap = 14 })
    _section(id .. "Modes", id, 20, { layout = "horizontal", width = 192, gap = 0 })
    _label(panel .. ".title", id, 10, {
        font = "heading", role = "TextHeading", text = "locale:WARE_TITLE", width = 84, height = 26, wrap = false, shrink = 11,
    })
    for i, mode in ipairs({ "lumber", "materials" }) do
        _button(panel .. ".mode_" .. mode, id .. "Modes", i, {
            tooltip = false, text = "locale:WARE_MODE_" .. mode:upper(), width = "fill", height = 25,
            binding = { active = "warehouse.isMode_" .. mode },
        })
    end
    return id
end
-- Decor as tiles (HDGR_Controller_DecorTiles.lua): their size is the binding's.
local function _tiles(id, section, tile, binding)
    LC.widgets[id] = {
        tooltip = false,   -- each tile has its own
        kind = "cardGrid", ["in"] = section, skin = "Bare", cellKind = "decorTile",
        width = "fill", height = "fill", order = 20,
        cellSize = tile.width, cellHeight = tile.height, cellSpacing = 5, rowSpacing = 6, fixedGutter = true,
        binding = binding,
    }
end

-- ===== Lumber =================================================================

Kit.Overlay("wh.lumber", "warehouseLumberPanel", "panel", {})
_section("wh.lumberBody", "wh.lumber", 10, { layout = "vertical", padding = 8, gap = 8 })
local lumberTop = _top("warehouseLumberPanel", "wh.lumberBody")
_spacer("warehouseLumberPanel.topGap", lumberTop, 30, "fill")
LC.widgets["warehouseLumberPanel.autoShow"] = {
    tooltip = { recipe = "LumberAutoShow" },
    kind = "checkbox", ["in"] = lumberTop, font = "small", checkSize = 20,
    text = "locale:WARE_AUTOSHOW_TOGGLE", width = "auto", height = 20, order = 40,
    binding = { checked = "warehouse.autoShowLumber" },
}

_section("wh.table", "wh.lumberBody", 20, { layout = "vertical", height = "content", gap = 0 })
_section("wh.list", "wh.table", 20, { layout = "fill", height = P.ROW * #C.LUMBER_DATA + 2, chrome = "inset" })
LC.widgets["warehouseLumberPanel.head"] = {
    tooltip = false,   -- each label has its own
    kind = "goblinHead", ["in"] = "wh.table", order = 10,
    width = "fill", height = C.GOBLIN_STAGE.LABELS,
    binding = { head = "warehouse.lumberHead" },
}
LC.widgets["warehouseLumberPanel.list"] = {
    tooltip = false,
    kind = "scrollbox", ["in"] = "wh.list",
    binding = "warehouse.lumberRows", rowKind = "warehouseLumberRow", spacing = 0, order = 10,
    selection = { deselectable = false },
}

_section("wh.lower", "wh.lumberBody", 30, { layout = "horizontal", gap = 8 })
_box("warehouseLumberPanel", "wh.goes", "wh.lower", 10, { width = 542 })
_boxHead("warehouseLumberPanel", "wh.goes", { binding = "warehouse.lumberTitle" }, "warehouse.lumberCount")
_tiles("warehouseLumberPanel.decor", "wh.goes", P.LUMBER_TILE, { items = "warehouse.lumberDecor" })
LC.widgets["warehouseLumberPanel.decor"].visible = "warehouse.hasLumberDecor"
_label("warehouseLumberPanel.done", "wh.goes", 30, {
    font = "body", text = "locale:WARE_LUMBER_DONE", width = "fill", height = 20, wrap = false, visible = "warehouse.isLumberDone",
})
_box("warehouseLumberPanel", "wh.runs", "wh.lower", 20, {})
_boxHead("warehouseLumberPanel", "wh.runs", { text = "locale:WARE_HISTORY" })
_label("warehouseLumberPanel.noRuns", "wh.runs", 10, {
    font = "body", text = "locale:WARE_NO_RUNS", width = "fill", height = 20, wrap = false, visible = "warehouse.isHistoryBlank",
})
LC.widgets["warehouseLumberPanel.runsList"] = {
    tooltip = false,
    kind = "scrollbox", ["in"] = "wh.runs", skin = "Bare",
    binding = "warehouse.historyRows", rowKind = "warehouseRunRow", spacing = 0, order = 20,
    width = "fill", height = "fill", zebra = false,
}

-- ===== Materials: the side ====================================================

Kit.Overlay("wh.side", "warehouseSidePanel", "panel", {})
_section("wh.sideBody", "wh.side", 10, { layout = "vertical", padding = 8, gap = 7 })
_top("warehouseSidePanel", "wh.sideBody")
_section("wh.menus",    "wh.sideBody", 20, { layout = "horizontal", height = 24, gap = 5 })
_section("wh.finder",   "wh.sideBody", 30, { layout = "fill", height = "content" })
_section("wh.finderBody", "wh.finder", 10, { layout = "vertical", height = "content", padding = 5, gap = "sm" })
_section("wh.quick",    "wh.finderBody", 20, { layout = "horizontal", height = 22, gap = 8 })
_section("wh.materials", "wh.sideBody", 50, { layout = "fill", chrome = "inset" })

for i, menu in ipairs(C.WAREHOUSE_FILTER_MENUS) do
    LC.widgets["warehouseSidePanel.filterMenu_" .. menu.id] = {
        tooltip = false,
        kind = "dropdown", ["in"] = "wh.menus", variant = "menu", multi = true, font = "button",
        width = "fill", height = 24, order = i,
        placeholder = "locale:" .. menu.label,
        -- Named, not bound: read when the menu opens.
        rows      = "warehouse.filterMenu_" .. menu.id,
        ticks     = "warehouse.menuTicks",
        counts    = "warehouse.filterCounts_" .. menu.id,
        scroll    = true,
        menuWidth = menu.width,
        binding   = { count = "warehouse.filterMenuCount_" .. menu.id },
        dispatch  = { type = "WAREHOUSE_TOGGLE_FILTER", payloadKey = "tick" },
    }
end
LC.widgets["warehouseSidePanel.blockBacking"] = {
    tooltip = false, kind = "backing", look = "block", ["in"] = "wh.finder", order = 1,
    binding = { active = "warehouse.filterActive" },
}
LC.widgets["warehouseSidePanel.search"] = {
    search = true,
    tooltip = false,
    kind = "editbox", ["in"] = "wh.finderBody", font = "body",
    height = 24, width = "fill", order = 10,
    multiline = false,
    placeholder = "locale:WARE_SEARCH",
    binding = { text = "warehouse.search" },
}
for i, tick in ipairs({ { "onHand", "WARE_ON_HAND" }, { "queueNeeds", "WARE_QUEUE_NEEDS" } }) do
    LC.widgets["warehouseSidePanel." .. tick[1]] = {
        tooltip = false,
        kind = "checkbox", ["in"] = "wh.quick", font = "small", checkSize = 20,
        text = "locale:" .. tick[2], width = "auto", height = 20, order = i * 10,
        binding = { checked = "warehouse." .. tick[1] },
    }
end
_spacer("warehouseSidePanel.quickGap", "wh.quick", 30, "fill")
Kit.ClearAll("warehouseSidePanel", "wh.quick", 40, { visible = "warehouse.filterActive" })
_label("warehouseSidePanel.count", "wh.sideBody", 40, {
    font = "subheading", width = "fill", height = 20, wrap = false, binding = "warehouse.countLabel",
})
LC.widgets["warehouseSidePanel.list"] = {
    tooltip = false,
    kind = "scrollbox", ["in"] = "wh.materials",
    binding = "warehouse.materialRows", rowKind = "warehouseMaterialRow", spacing = 0, order = 10,
    selection = { deselectable = false },
}
_section("wh.blank", "wh.materials", 20, { layout = "vertical", gap = 9, padding = { top = 60, right = 12, bottom = 0, left = 12 }, visible = "warehouse.isBlank" })
_section("wh.blankActs", "wh.blank", 20, { layout = "horizontal", height = 24, gap = 0 })
_label("warehouseSidePanel.blank", "wh.blank", 10, {
    font = "body", justifyH = "CENTER", wrap = true, width = "fill", height = 34, text = "locale:WARE_BLANK",
})
_spacer("warehouseSidePanel.blankLeft", "wh.blankActs", 10, "fill")
_button("warehouseSidePanel.blankClearBtn", "wh.blankActs", 20, { tooltip = { recipe = "DecorClear" }, text = "locale:COMMON_CLEAR_ALL", variant = "primary" })
_spacer("warehouseSidePanel.blankRight", "wh.blankActs", 30, "fill")

-- ===== Materials: the page ====================================================

Kit.Overlay("wh.page", "warehousePagePanel", "panel", {})
_section("wh.pageBody", "wh.page", 10, { layout = "vertical", padding = 8, gap = 8, visible = "warehouse.hasPage" })

_section("wh.pageHead",  "wh.pageBody", 10, { layout = "horizontal", height = P.PAGE_ICON, gap = 13 })
_section("wh.pageWords", "wh.pageHead", 20, { layout = "vertical", gap = 2, padding = { top = 5, right = 0, bottom = 0, left = 0 } })
_section("wh.pageActs",  "wh.pageHead", 30, { layout = "horizontal", width = "content", gap = 0, padding = { top = 17, right = 0, bottom = 0, left = 0 } })
LC.widgets["warehousePagePanel.icon"] = {
    tooltip = false, kind = "itemIcon", ["in"] = "wh.pageHead", order = 10, width = P.PAGE_ICON, height = P.PAGE_ICON,
    binding = { icon = "warehouse.page.icon" },
}
_label("warehousePagePanel.name", "wh.pageWords", 10, {
    font = "title", role = "TextHeading", width = "fill", height = 27, wrap = false, shrink = 12, binding = "warehouse.page.name",
})
_label("warehousePagePanel.facts", "wh.pageWords", 20, {
    font = "body", width = "fill", height = 18, wrap = false, shrink = 9, binding = "warehouse.page.facts",
})
_button("warehousePagePanel.searchBtn", "wh.pageActs", 10, {
    tooltip = { recipe = "WarehouseSearch" }, height = 25, text = "locale:WARE_SEARCH_AH",
})

_section("wh.boxes", "wh.pageBody", 20, { layout = "horizontal", height = P.BOXES, gap = 8 })
_box("warehousePagePanel", "wh.have", "wh.boxes", 10, { width = 317, gap = 4 })
_boxHead("warehousePagePanel", "wh.have", { text = "locale:WARE_YOU_HAVE" })
_section("wh.figures", "wh.have", 10, { layout = "horizontal", height = 36, gap = 8 })
for i, figure in ipairs({ { "bag", "WARE_COL_BAGS", 62 }, { "bank", "WARE_COL_BANK", 62 }, { "warband", "WARE_COL_WARBAND", 70 },
                          { "stock", "WARE_COL_STOCK", "fill", "RIGHT" } }) do
    local id, justify = "wh.figure_" .. figure[1], figure[4]   -- exception(optional): only the total stands at the right
    _section(id, "wh.figures", i * 10, { layout = "vertical", width = figure[3], gap = 0 })
    _label("warehousePagePanel." .. figure[1], id, 10, {
        font = "heading", role = "TextStatus", justifyH = justify, width = "fill", height = 20, wrap = false, shrink = 10,
        binding = "warehouse.page." .. figure[1],
    })
    _label("warehousePagePanel." .. figure[1] .. "Label", id, 20, {
        font = "small", justifyH = justify, text = "locale:" .. figure[2], width = "fill", height = 15, wrap = false, shrink = 8,
    })
end
LC.widgets["warehousePagePanel.haveRule"] = { tooltip = false, kind = "divider", ["in"] = "wh.have", height = 1, order = 20 }

_box("warehousePagePanel", "wh.queue", "wh.boxes", 20, { gap = 4 })
_boxHead("warehousePagePanel", "wh.queue", { text = "locale:WARE_YOUR_QUEUE" }, "warehouse.page.queueText")
for i, list in ipairs({ { "others", "wh.have" }, { "queueRows", "wh.queue" } }) do
    LC.widgets["warehousePagePanel." .. list[1]] = {
        tooltip = false,
        kind = "scrollbox", ["in"] = list[2], skin = "Bare",
        binding = "warehouse.page." .. list[1], rowKind = "warehouseLineRow", spacing = 0, order = 20 + i,
        width = "fill", height = "fill", zebra = false,
    }
end

_box("warehousePagePanel", "wh.uses", "wh.pageBody", 30, { height = "fill" })
_boxHead("warehousePagePanel", "wh.uses", { binding = "warehouse.page.usedTitle" }, "warehouse.page.knownText")
_tiles("warehousePagePanel.decor", "wh.uses", P.TILES[2], {
    items = "warehouse.page.tiles", cellSize = "warehouse.page.tileWidth", cellHeight = "warehouse.page.tileHeight", columns = "warehouse.page.tileColumns",
})
