-- HDGR_LayoutConfig_Shopping.lua
-- The Shopping List: a floating window of its own (HDG.Window, HDG-ADR-025 step 5), built with
-- the Decor screen's kit (HDG.StageLayout, HDGR_LayoutConfig_Decor.lua).
--
--   header  the title bar
--   body    which list, where it came from, and the trip: a box per vendor
--   foot    what the whole list comes to
--
-- What the list draws is UI/HDGR_Selectors_ShoppingTrip.lua's, its rows
-- UI/HDGR_Controller_ShoppingRows.lua's.

HDG = HDG or {}
local LC  = HDG.LayoutConfig
local Kit = HDG.StageLayout
local MIN_HEIGHT = HDG.Constants.SHOP_TRIP.MIN_HEIGHT

-- ===== View ==================================================================

LC.window.views.shoppingList = {
    controllers = { "shopping" },
    standalone  = true,        -- HDG.Window floating frame; not in main window
    width       = "auto",      -- 4 + 480 + 4 = 488
    height      = "auto",
    columns     = { 480 },
    rows        = { 28, 500, 146 },
    dynamicRows = "shopping.windowRows",
    cells       = {
        header = { col = 1, row = 1, colSpan = 1, rowSpan = 1 },
        body   = { col = 1, row = 2, colSpan = 1, rowSpan = 1 },
        foot   = { col = 1, row = 3, colSpan = 1, rowSpan = 1 },
    },
}

-- ===== Panels ================================================================

LC.panels.shoppingHeaderPanel = {
    kind = "panel",
    cell = { shoppingList = "header" },
    visibleInViews = { "shoppingList" },
    slots = {
        header = {
            height = 28, layout = "horizontal", gap = "md",
            padding = { top = 0, right = "md", bottom = 0, left = "md" },
            chrome = "PanelHeader",
        },
    },
}
LC.panels.shoppingPanel = {
    kind = "panel",
    cell = { shoppingList = "body" },
    visibleInViews = { "shoppingList" },
}
Kit.PanelsOf("shoppingList")("shoppingFootPanel", "foot", 4)

-- ===== Sections ==============================================================

Kit.Section("shopping.body", "shoppingPanel", 10, { layout = "vertical", gap = 0 })
Kit.Section("shopping.lists", "shopping.body", 10, { layout = "horizontal", height = 42, gap = 6,
                                                     padding = { top = 8, right = 10, bottom = 6, left = 10 } })
Kit.Section("shopping.from",  "shopping.body", 20, { layout = "horizontal", height = 27, gap = 7,
                                                     padding = { top = 0, right = 12, bottom = 7, left = 12 } })
Kit.Section("shopping.trip",  "shopping.body", 30, { layout = "fill", height = "fill", chrome = "inset",
                                                     padding = { top = 6, right = 4, bottom = 4, left = 7 } })
-- The dark well is over the panel's own edge: a line closes what is above it and below it.
for id, order in pairs({ tripTop = 25, tripEnd = 35 }) do
    LC.widgets["shoppingPanel." .. id] = { tooltip = false, kind = "divider", ["in"] = "shopping.body", height = 1, order = order }
end

Kit.Overlay("shopping.foot", "shoppingFootPanel", "plaque", { padding = { top = 8, right = 10, bottom = 10, left = 10 } })
Kit.Section("shopping.footBody", "shopping.foot",     10, { layout = "vertical", gap = 0,
                                                            padding = { top = 8, right = 10, bottom = 9, left = 10 } })
Kit.Section("shopping.footHead", "shopping.footBody", 10, { layout = "horizontal", height = 24, gap = 8 })
Kit.Section("shopping.footSums", "shopping.footBody", 20, { layout = "fill", height = "fill" })

-- ===== The title bar =========================================================
-- Icon mirrors NAV_TREE's "Shopping" launcher glyph.
LC.widgets["shoppingHeaderPanel.icon"] = {
    tooltip = false,
    kind = "atlas", ["in"] = "shoppingHeaderPanel", slot = "header",
    atlas = HDG.Constants.SHOPPING_LIST_ICON_ATLAS,
    width = 16, height = 16, order = 5,
}
LC.widgets["shoppingHeaderPanel.title"] = {
    tooltip = false,
    kind = "label", role = "TextHeading", ["in"] = "shoppingHeaderPanel", slot = "header",
    text = "locale:SHOP_TITLE", font = "heading",
    height = 18, width = "auto", order = 10,
}
LC.widgets["shoppingHeaderPanel.spacer"] = {
    tooltip = false,
    kind = "spacer", ["in"] = "shoppingHeaderPanel", slot = "header",
    width = "fill", height = 18, order = 15,
}
-- Mouse-action hints: right of the slack spacer, just left of [X].
LC.widgets["shoppingHeaderPanel.clickHints"] = {
    tooltip = false,   -- self-owned tooltip, composed from leftText/shiftText/rightText
    kind = "clickHints", ["in"] = "shoppingHeaderPanel", slot = "header",
    leftText  = "locale:SHOP_HINT_LEFT",
    shiftText = "locale:SHOP_HINT_SHIFT",
    rightText = "locale:SHOP_HINT_RIGHT",
    width = 34, height = 16, order = 90,
}
-- Settings cog (owner 2026-11-02, as the vendor sidebar's): Config > Vendors & Catalog, where
-- the vendor sidebar, Buy All's quantity picker and the vendor marks are set.
LC.widgets["shoppingHeaderPanel.settings"] = {
    tooltip = { recipe = "SettingsCogShopping" },
    kind = "button", ["in"] = "shoppingHeaderPanel", slot = "header",
    normalAtlas = "GM-icon-settings", highlightAtlas = "GM-icon-settings-hover",
    width = 22, height = 22, size = 22, order = 92,
}
LC.widgets["shoppingHeaderPanel.close"] = {
    tooltip = { recipe = "Close" },
    kind = "button", ["in"] = "shoppingHeaderPanel", slot = "header",
    width = 22, height = 22, order = 95,
    close = true,
    size = 22,
    iconSize = 14,
}

-- ===== Which list ============================================================
-- The Wishlist, then the player's lists. Dispatches SHOPPING_LIST_ACTIVATE { id = value }.
LC.widgets["shoppingPanel.listSwitcher"] = {
    tooltip = false,
    kind = "dropdown", ["in"] = "shopping.lists", variant = "menu", font = "subheading",
    width = "fill", height = 28, order = 10, menuWidth = 290,
    placeholder = "locale:SHOP_NO_LIST",
    binding  = { menu = "shopping.shownListMenuItems", current = "shopping.shownListId" },
    dispatch = { type = "SHOPPING_LIST_ACTIVATE", payloadKey = "id" },
}
Kit.Button("shoppingPanel.newListBtn", "shopping.lists", 20, { tooltip = false, text = "locale:SHOP_NEW_LIST", height = 28 })
Kit.Button("shoppingPanel.importBtn",  "shopping.lists", 30, { tooltip = false, text = "locale:COMMON_IMPORT", height = 28 })
-- Its menu: HDGR_Controller_Shopping.lua.
Kit.Button("shoppingPanel.editListBtn", "shopping.lists", 40, { tooltip = false, text = "locale:SHOP_EDIT_LIST", height = 28, width = 92, caret = true })

-- ===== Where it came from, and where to shop =================================

Kit.Label("shoppingPanel.metaText", "shopping.from", 10, { role = "Text", font = "small", justifyH = "LEFT", width = "fill", height = 14,
                                                           binding = "shopping.metaText" })
Kit.Button("shoppingPanel.copyLinkBtn", "shopping.from", 20, { tooltip = { recipe = "ShopCopyLink" }, text = "locale:SHOP_COPY_LINK",
                                                               font = "small", height = 20, visible = "shopping.hasUrl" })
Kit.Button("shoppingPanel.wishAddAllBtn", "shopping.from", 30, {
    tooltip = { recipe = "WishAddAll" }, font = "small", height = 20, visible = "shopping.showsWishlist",
    binding = { text = "shopping.addAllText", enabled = "shopping.canAddWishes" },
})
-- Which of the two housing neighborhoods to be sent to when both sell the same decor.
Kit.Label("shoppingPanel.neighborhoodTitle", "shopping.from", 40, { role = "Text", font = "small", width = "auto", height = 14,
                                                                    text = "locale:SHOP_NBHD_TITLE" })
LC.widgets["shoppingPanel.neighborhoodToggle"] = {
    tooltip = { recipe = "ShopNeighborhood" },
    kind = "factionToggle", ["in"] = "shopping.from",
    -- height 16 = round7.png's native height (margin 7 + 2px centre + margin 7),
    -- so the capsule is drawn rather than stretched. See FACTION_CAPSULE_HEIGHT.
    width = 26, height = 16, order = 50,
    binding = { current = "shopping.neighborhood" },
}
-- Names the side the colour is showing (see shopping.neighborhoodLabel).
LC.widgets["shoppingPanel.neighborhoodLabel"] = {
    tooltip = { recipe = "ShopNeighborhood" },
    kind = "label", role = "Text", ["in"] = "shopping.from",
    text = "", font = "small", justifyH = "LEFT",
    width = 48, height = 14, order = 60,
    binding = "shopping.neighborhoodLabel",
}

-- ===== The trip ==============================================================

LC.widgets["shoppingPanel.trip"] = {
    tooltip = false,
    kind = "scrollbox", ["in"] = "shopping.trip",
    binding = "shopping.tripRows",
    rowKind = "shoppingRow", zebra = false,
    order   = 10,
}

-- ===== The whole list ========================================================

Kit.Label("shoppingFootPanel.title", "shopping.footHead", 10, { role = "TextHeading", font = "subheading", width = "auto", height = 18,
                                                                binding = "shopping.footTitle" })
Kit.Label("shoppingFootPanel.count", "shopping.footHead", 20, { role = "Text", font = "small", justifyH = "LEFT", width = "fill", height = 14,
                                                                binding = "shopping.footCount" })
Kit.Button("shoppingFootPanel.waypointAllBtn", "shopping.footHead", 30, { tooltip = false, text = "locale:SHOP_WAYPOINT_ALL",
                                                                          binding = { enabled = "shopping.hasTripVendors" } })
LC.widgets["shoppingFootPanel.sums"] = {
    tooltip = false, kind = "payGrid", ["in"] = "shopping.footSums", order = 10,
    binding = { info = "shopping.footInfo" },
}

-- ===== Satellite window (HDG-ADR-025 step 5) ===============================
-- shown = shopping.windowVisible (SHOPPING_WIDGET_TOGGLE). No position persistence; the
-- height is kept.
LC.windows.shoppingWindow = {
    slots    = { fill = "shoppingList" },
    shown    = "shopping.windowVisible",
    lazy     = "shown",
    position = { default = { x = 250, y = -180 }, movable = true },
    resize   = { binding = "shopping.listHeight", setAction = "SHOPPING_SET_LIST_HEIGHT", min = MIN_HEIGHT },
}
