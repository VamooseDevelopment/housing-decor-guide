-- HDGR_LayoutConfig_Nav.lua
-- ============================================================================
-- Sidebar navigation -- PURE DATA (HDG-ADR-025 step 4). One `treeList` widget
-- bound to nav.tree. standalone=true -> BuildMainWindow builds it separately.
-- The navNode cell kind is registered by HDG.NavController.

HDG = HDG or {}
local LC = HDG.LayoutConfig
local NAV_WIDTH = LC.NAV_WIDTH   -- 150

-- ===== View ==================================================================
-- height=100 is a placeholder; the `left` slot spans frameH at compose time.
LC.window.views.nav = {
    controllers = { "nav" },
    standalone = true,
    width      = NAV_WIDTH,
    height     = 100,            -- placeholder; left slot spans frameH to body height
    padding    = 0,              -- flush with the bars and the window's side
    columns    = { "fill" },
    rows       = { "fill" },
    cells      = { body = { col = 1, row = 1, colSpan = 1, rowSpan = 1 } },
}

-- ===== Panel / section =======================================================
LC.panels.navPanel = {
    kind = "panel",
    skin = "NavRegion",
    cell = { nav = "body" },
    visibleInViews = { "nav" },
}

LC.sections["nav.body"] = {
    ["in"] = "navPanel",
    layout = "fill",
    padding = { top = 2, bottom = 0, left = 0, right = 1 },   -- right: clear of the region's edge line
    order = 10,
}

-- ===== Widget: the tree ======================================================
-- indent=0: a lit row's fill runs from the window's edge. Every label stands at one x;
-- a heading is told from a page by its size, colour and icon.
LC.widgets["navPanel.tree"] = {
    tooltip    = false,
    kind       = "treeList",
    ["in"]     = "nav.body",
    binding    = "nav.tree",
    skin       = "Bare",     -- the region paints the ground
    kindHeights = true,      -- a heading is higher than a page (the navNode cell kind says how high)
    rowSpacing = 0,
    indent     = 0,
    -- noScrollBar: every group open fits (test_window_paint); the bar only claimed the 6px gutter.
    noScrollBar = true,
}
