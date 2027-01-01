-- LayoutConfig: the title bar search's results. A part of the main window: it hangs from the
-- box (chromePanel.search), as wide as the box is. Its rows are UI/HDGR_Controller_TitleSearchRows.lua's.

HDG = HDG or {}
local LC   = HDG.LayoutConfig
local SIZE = HDG.Constants.TITLE_SEARCH
local EDGE = SIZE.EDGE
local Kit  = HDG.StageLayout
local PANEL = "titleSearchPanel"

LC.window.views.titleSearch = {
    controllers = { "titleSearch" },
    standalone  = true,
    width       = SIZE.WIDTH,
    height      = "auto",
    padding     = 0,
    columns     = { "fill" },
    rows        = { SIZE.MAX_H },
    dynamicRows = "titleSearch.tracks",
    cells       = { body = { col = 1, row = 1, colSpan = 1, rowSpan = 1 } },
}
LC.panels[PANEL] = {
    kind = "panel", skin = "Bare",   -- the window's own skin paints it
    cell = { titleSearch = "body" },
    visibleInViews = { "titleSearch" },
}

-- ===== What was found ========================================================

Kit.Section("ts.body",  PANEL, 10, { layout = "fill", padding = { top = EDGE, right = EDGE, bottom = EDGE, left = EDGE } })
Kit.Section("ts.found", "ts.body",  20, { layout = "vertical", gap = 0, visible = "titleSearch.hasResults" })
Kit.Section("ts.lists", "ts.found", 10, { layout = "horizontal", gap = 0, padding = { top = 0, right = SIZE.BAR_ROOM, bottom = 0, left = 0 } })
Kit.Section("ts.kinds", "ts.lists", 10, { layout = "fill", width = SIZE.KINDS_W,
                                          padding = { top = SIZE.KINDS_PAD, right = 0, bottom = SIZE.KINDS_PAD, left = 0 } })
Kit.Section("ts.foot",  "ts.found", 20, { layout = "horizontal", height = SIZE.FOOT_H,
                                          padding = { top = 6, right = 11, bottom = 0, left = 11 } })

LC.widgets[PANEL .. ".ground"] = {
    tooltip = false, kind = "titleSearchGround", ["in"] = "ts.body", order = 10, visible = "titleSearch.hasResults",
}
LC.widgets[PANEL .. ".kinds"] = {
    tooltip = false,
    kind = "scrollbox", skin = "Bare", ["in"] = "ts.kinds", order = 10,
    binding = "titleSearch.kindRows", rowKind = "titleSearchKindRow", zebra = false,
}
LC.widgets[PANEL .. ".rows"] = {
    tooltip = false,
    kind = "scrollbox", skin = "Bare", ["in"] = "ts.lists", order = 20,
    binding = "titleSearch.rows", rowKind = "titleSearchRow", zebra = false,
}
Kit.Label(PANEL .. ".keys", "ts.foot", 10, { font = "small", width = "fill", height = 14, binding = { text = "titleSearch.keysText" } })

-- ===== Nothing found =========================================================

Kit.Section("ts.none", "ts.body", 30, { layout = "vertical", visible = "titleSearch.isNothing",
                                        padding = { top = 18, right = 20, bottom = 0, left = 20 } })
Kit.Label(PANEL .. ".nothing", "ts.none", 10, {
    font = "body", wrap = true, spacing = 3, justifyV = "TOP", width = "fill", height = 34, binding = { text = "titleSearch.nothingText" },
})

-- ===== The window ============================================================

LC.windows.titleSearch = {
    slots    = { fill = "titleSearch" },
    shown    = "titleSearch.isShown",
    lazy     = "shown",
    parent   = function() return HDG.mainFrame.widgets["chromePanel.search"] end,
    position = { default = { x = 0, y = 0, relPoint = "BOTTOMLEFT" } },
    overlay  = { level = SIZE.LIFT, skin = "TitleSearchPanel" },
}
