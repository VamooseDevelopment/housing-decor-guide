-- HDGR_LayoutConfig_Alts.lua
-- ============================================================================
-- Per-tab LayoutConfig file. Mutates HDG.LayoutConfig at file-load time.
--
-- Alts: who on the account crafts what.
--   altsSidePanel   Shown | Hidden, and the characters
--   altsPagePanel   the picked one's skill by profession and expansion; the picked cell's decor
-- What shows when is UI/HDGR_Selectors_Alts.lua; the rows and the grid are
-- UI/HDGR_Controller_AltsRows.lua's, the decor UI/HDGR_Controller_DecorTiles.lua's.

HDG = HDG or {}
local LC  = HDG.LayoutConfig
local C   = HDG.Constants
local P   = C.ALTS_STAGE
local Kit = HDG.StageLayout
local _section, _button, _label, _spacer = Kit.Section, Kit.Button, Kit.Label, Kit.Spacer

LC.window.views.alts = {
    controllers = { "alts" },
    width    = C.SCREEN.WIDTH,
    height   = C.SCREEN.HEIGHT,
    columns  = { C.DECOR_STAGE.LIST_WIDTH, "fill" },
    rows     = { "fill" },
    cells    = {
        side = { col = 1, row = 1, colSpan = 1, rowSpan = 1 },
        page = { col = 2, row = 1, colSpan = 1, rowSpan = 1 },
    },
}
local _panel = Kit.PanelsOf("alts")
_panel("altsSidePanel", "side", 4)
_panel("altsPagePanel", "page", 4)

-- ===== The characters =========================================================

Kit.Overlay("al.side", "altsSidePanel", "panel", {})
_section("al.sideBody", "al.side", 10, { layout = "vertical", padding = 8, gap = 8 })
_section("al.tabs", "al.sideBody", 20, { layout = "horizontal", height = 25, gap = 0 })
_section("al.list", "al.sideBody", 30, { layout = "fill", chrome = "inset" })
_label("altsSidePanel.title", "al.sideBody", 10, {
    font = "heading", role = "TextHeading", text = "locale:ALTS_TITLE", width = "fill", height = 26, wrap = false,
})
for i, tab in ipairs({ { "active", "AltsShown" }, { "hidden", "AltsHidden" } }) do
    _button("altsSidePanel.tab_" .. tab[1], "al.tabs", i, {
        tooltip = { recipe = tab[2] }, width = "fill", height = 25,
        binding = { text = "alts.tab_" .. tab[1], active = "alts.isPopulation_" .. tab[1] },
    })
end
LC.widgets["altsSidePanel.list"] = {
    tooltip = false,
    kind = "scrollbox", ["in"] = "al.list",
    binding = "alts.rows", rowKind = "altsCharRow", spacing = 0, order = 10,
    selection = { deselectable = false },
}
_section("al.listBlank", "al.list", 20, { layout = "vertical", padding = { top = 60, right = 12, bottom = 0, left = 12 }, visible = "alts.isListBlank" })
_label("altsSidePanel.blank", "al.listBlank", 10, {
    font = "body", justifyH = "CENTER", wrap = true, width = "fill", height = 34, text = "locale:ALTS_NOBODY_HIDDEN",
})

-- ===== The page ===============================================================

Kit.Overlay("al.page", "altsPagePanel", "panel", {})
_section("al.pageBody", "al.page", 10, { layout = "vertical", padding = 8, gap = 8 })

_section("al.head",  "al.pageBody", 10, { layout = "horizontal", height = 50, gap = 13 })
_section("al.words", "al.head", 10, { layout = "vertical", gap = 1, padding = { top = 3, right = 0, bottom = 0, left = 0 } })
_section("al.acts",  "al.head", 20, { layout = "horizontal", width = "content", gap = 8, padding = { top = 12, right = 0, bottom = 0, left = 0 }, visible = "alts.isChar" })
_label("altsPagePanel.name", "al.words", 10, {
    font = "title", role = "TextHeading", width = "fill", height = 27, wrap = false, shrink = 12, binding = "alts.name",
})
_label("altsPagePanel.facts", "al.words", 20, {
    font = "body", width = "fill", height = 18, wrap = false, shrink = 9, binding = "alts.facts",
})
_button("altsPagePanel.hideBtn", "al.acts", 10, {
    tooltip = { recipe = "AltsHide" }, height = 25, visible = "alts.canHide", binding = { text = "alts.hideText" },
})
_button("altsPagePanel.deleteBtn", "al.acts", 20, { tooltip = { recipe = "AltsDelete" }, height = 25, text = "locale:ALTS_DELETE" })

_section("al.key", "al.pageBody", 20, { layout = "horizontal", height = 18, gap = 10, visible = "alts.hasGrid" })
_label("altsPagePanel.key", "al.key", 10, { font = "small", width = "fill", height = 18, wrap = false, shrink = 9, binding = "alts.keyText" })
_label("altsPagePanel.keySkill", "al.key", 20, {
    font = "small", justifyH = "RIGHT", width = 146, height = 18, wrap = false, shrink = 9, text = "locale:ALTS_KEY_SKILL",
})
_section("al.grid", "al.pageBody", 30, { layout = "vertical", height = "content", chrome = "inset", visible = "alts.hasGrid" })
LC.widgets["altsPagePanel.grid"] = {
    tooltip = false,   -- each cell has its own
    kind = "altsGrid", ["in"] = "al.grid", order = 10, width = "fill", height = "auto",
    binding = { grid = "alts.grid", cell = "alts.cell" },
}

_section("al.decorBox", "al.pageBody", 40, { layout = "fill", height = "fill", visible = "alts.hasGrid" })
LC.widgets["altsPagePanel.decorBacking"] = { tooltip = false, kind = "backing", look = "plaque", ["in"] = "al.decorBox", order = 1 }
_section("al.decor", "al.decorBox", 10, { layout = "vertical", gap = 5, padding = { top = 9, right = 12, bottom = 9, left = 12 } })
_section("al.decorHead", "al.decor", 10, { layout = "horizontal", height = 23, gap = 12 })
_label("altsPagePanel.cellTitle", "al.decorHead", 10, {
    font = "subheading", role = "TextHeading", width = "fill", height = 23, wrap = false, shrink = 9, binding = "alts.cellTitle",
})
_label("altsPagePanel.known", "al.decorHead", 20, { font = "body", width = "auto", height = 23, wrap = false, binding = "alts.knownText" })
_button("altsPagePanel.learnBtn", "al.decorHead", 30, {
    tooltip = { recipe = "AltsLearn" }, height = 23, text = "locale:ALTS_LEARN", visible = "alts.hasMissing",
})
_label("altsPagePanel.noDecor", "al.decor", 20, {
    font = "body", text = "locale:ALTS_NO_DECOR", width = "fill", height = 20, wrap = false, visible = "alts.noTiles",
})
LC.widgets["altsPagePanel.decor"] = {
    tooltip = false,   -- each tile has its own
    kind = "cardGrid", ["in"] = "al.decor", skin = "Bare", cellKind = "decorTile",
    width = "fill", height = "fill", order = 30, visible = "alts.hasTiles",
    cellSize = P.TILES.all.width, cellHeight = P.TILES.all.height, cellSpacing = 5, rowSpacing = 6, fixedGutter = true,
    binding = { items = "alts.tiles", cellSize = "alts.tileWidth", cellHeight = "alts.tileHeight", columns = "alts.tileColumns" },
}

_section("al.blank", "al.pageBody", 50, { layout = "vertical", gap = 6, padding = { top = 150, right = 60, bottom = 0, left = 60 }, visible = "alts.isBlank" })
_label("altsPagePanel.blankTitle", "al.blank", 10, {
    font = "heading", role = "TextHeading", justifyH = "CENTER", width = "fill", height = 24, wrap = false, text = "locale:ALTS_BLANK_TITLE",
})
_label("altsPagePanel.blankBody", "al.blank", 20, {
    font = "body", justifyH = "CENTER", width = "fill", height = 54, wrap = true, binding = "alts.blankText",
})
