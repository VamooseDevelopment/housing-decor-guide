-- HDGR_LayoutConfig_Mogul.lua
-- ============================================================================
-- Per-tab LayoutConfig file. Mutates HDG.LayoutConfig at file-load time
-- after the main UI/HDGR_LayoutConfig.lua has assembled the base table.
--
-- Mogul: the view the Optimizer (HDGR_LayoutConfig_Optimizer.lua) and Goblin
-- (HDGR_LayoutConfig_Goblin.lua) share. Goblin's table keeps the window's whole width.

HDG = HDG or {}
local LC = HDG.LayoutConfig
local C  = HDG.Constants
local P  = C.GOBLIN_STAGE

LC.window.views.mogul = {
    controllers = { "optimizer", "goblin" },
    width    = C.SCREEN.WIDTH,
    height   = C.SCREEN.HEIGHT,
    columns  = { C.DECOR_STAGE.LIST_WIDTH, "fill" },
    rows     = { P.HEAD, "fill", P.PAD - P.GAP },   -- Goblin's; its selector gives the ends their heights
    dynamicRows = "goblin.gridRows",
    cells    = {
        side  = { col = 1, row = 1, colSpan = 1, rowSpan = 3 },
        plan  = { col = 2, row = 1, colSpan = 1, rowSpan = 3 },
        body  = { col = 1, row = 1, colSpan = 2, rowSpan = 3 },
        head  = { col = 1, row = 1, colSpan = 2, rowSpan = 1 },
        table = { col = 1, row = 2, colSpan = 2, rowSpan = 1 },
        box   = { col = 1, row = 3, colSpan = 2, rowSpan = 1 },
    },
}
