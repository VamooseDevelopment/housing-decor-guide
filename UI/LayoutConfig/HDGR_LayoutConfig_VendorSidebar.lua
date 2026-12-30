-- HDGR_LayoutConfig_VendorSidebar.lua
-- The vendor sidebar: a satellite window (HDG.Window) beside Blizzard's merchant
-- window, shown when the vendor sells something on any shopping list
-- (merchant.sidebarShown). Mockup docs/mockups/hdg-vendor-side.
--
--   header  the title bar
--   body    which list, Buy All and what it takes, the other lists with items here
--           (one widget, vendorSidebarInfo), then the list's items here
--
-- As tall as what it has to say, up to MerchantFrame's height (merchant.sidebarRows).
-- What it says is UI/HDGR_Selectors_VendorSidebar.lua's, how it is drawn
-- UI/HDGR_Controller_VendorSidebar.lua's.

HDG = HDG or {}
local LC   = HDG.LayoutConfig
local Kit  = HDG.StageLayout
local SIDE = HDG.Constants.VENDOR_SIDE

-- ===== View ==================================================================

LC.window.views.vendorSidebar = {
    controllers = { "vendorSidebar" },
    standalone  = true,
    width       = "auto",      -- 4 + 344 + 4 = 352
    height      = "auto",
    columns     = { SIDE.WIDTH },
    rows        = { SIDE.TITLE, SIDE.BODY },
    dynamicRows = "merchant.sidebarRows",
    cells       = {
        header = { col = 1, row = 1, colSpan = 1, rowSpan = 1 },
        body   = { col = 1, row = 2, colSpan = 1, rowSpan = 1 },
    },
}

-- ===== Panels ================================================================

LC.panels.vendorSidebarHeaderPanel = {
    kind = "panel",
    cell = { vendorSidebar = "header" },
    visibleInViews = { "vendorSidebar" },
    slots = {
        header = {
            height = SIDE.TITLE, layout = "horizontal", gap = "md",
            padding = { top = 0, right = "md", bottom = 0, left = "md" },
            chrome = "PanelHeader",
        },
    },
}
LC.panels.vendorSidebarPanel = {
    kind = "panel",
    cell = { vendorSidebar = "body" },
    visibleInViews = { "vendorSidebar" },
}

-- ===== Sections ==============================================================

Kit.Section("vendorSidebar.body",  "vendorSidebarPanel", 10, { layout = "vertical", gap = 0 })
Kit.Section("vendorSidebar.items", "vendorSidebar.body", 20, { layout = "fill", height = "fill", chrome = "inset",
                                                               visible = "merchant.sidebarHasItems" })

-- ===== The title bar =========================================================

LC.widgets["vendorSidebarHeaderPanel.title"] = {
    tooltip = false,
    kind = "label", role = "TextHeading", ["in"] = "vendorSidebarHeaderPanel", slot = "header",
    text = "locale:SHOP_TITLE", font = "heading",
    height = 18, width = "auto", order = 10,
}
LC.widgets["vendorSidebarHeaderPanel.spacer"] = {
    tooltip = false,
    kind = "spacer", ["in"] = "vendorSidebarHeaderPanel", slot = "header",
    width = "fill", height = 18, order = 15,
}
-- Opens HDG's Config tab at Vendors & Catalog: the sidebar's own switch,
-- the vendor marks and the quantity picker (owner 2026-11-02). Blizzard's
-- raid-frame cog, whose hover art is the same name with "-hover".
LC.widgets["vendorSidebarHeaderPanel.settings"] = {
    tooltip = { recipe = "VendorSidebarSettings" },
    kind = "button", ["in"] = "vendorSidebarHeaderPanel", slot = "header",
    normalAtlas = "GM-icon-settings", highlightAtlas = "GM-icon-settings-hover",
    width = 22, height = 22, size = 22, order = 90,   -- the X's size (18 read small in game)
}
-- Hides the sidebar for this visit (MERCHANT_SIDEBAR_DISMISS); the next vendor
-- opening brings it back. The setting turns it off for good.
LC.widgets["vendorSidebarHeaderPanel.close"] = {
    tooltip = { recipe = "VendorSidebarClose" },
    kind = "button", ["in"] = "vendorSidebarHeaderPanel", slot = "header",
    width = 22, height = 22, order = 95,
    close = true,
    size = 22,
    iconSize = 14,
}

-- ===== The list, what it takes, and its items ================================

LC.widgets["vendorSidebarPanel.info"] = {
    tooltip = false,
    kind = "vendorSidebarInfo", ["in"] = "vendorSidebar.body",
    width = "fill", height = "auto", order = 10,
    binding = { info = "merchant.sidebarInfo" },
}
LC.widgets["vendorSidebarPanel.items"] = {
    tooltip = false,
    kind = "scrollbox", ["in"] = "vendorSidebar.items",
    binding = "merchant.sidebarItems",
    rowKind = "vendorSidebarItemRow", zebra = false,
    order   = 10,
}

-- ===== Satellite window ======================================================
-- Parented to MerchantFrame: it hides with the vendor window and moves with it,
-- and sits against its right edge (anchored to its TOPRIGHT, so a vendor window
-- another addon widens still has the sidebar beside it, not over it), top
-- aligned. Not movable -- it belongs to the vendor window. lazy = "shown": the
-- registry builds it the first time merchant.sidebarShown is true -- including
-- mid-visit, when an item goes on a list or the setting is turned on at the
-- vendor -- so a session that never opens a vendor never builds it.
LC.windows.vendorSidebar = {
    lazy     = "shown",
    parent   = function() return _G.MerchantFrame end,
    slots    = { fill = "vendorSidebar" },
    shown    = "merchant.sidebarShown",
    position = {
        default = { relPoint = "TOPRIGHT", x = HDG.Constants.VENDOR_SIDEBAR_GAP, y = 0 },
        movable = false,
    },
}
