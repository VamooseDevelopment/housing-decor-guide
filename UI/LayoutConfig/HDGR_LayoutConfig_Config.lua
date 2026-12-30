-- HDGR_LayoutConfig_Config.lua
-- ============================================================================
-- Per-tab LayoutConfig file. Mutates HDG.LayoutConfig at file-load time
-- after the main UI/HDGR_LayoutConfig.lua has assembled the base table.
--
-- Config tab: every HDG setting (owner 2026-12-22). They left Blizzard's Options
-- pages, whose shared rows carried HDG's name onto other pages there (Social's
-- Discord rows: a FORBIDDEN popup). Mockup: docs/mockups/config_settings_lab.html.
--   configNavPanel (col 1) -- the section list (HDG.Constants.CONFIG_SECTIONS)
--   configPanel    (col 2) -- one section at a time, titled by the section
--
-- A settings row: the label on the left and its control in a column at
-- CONTROL_X. A checkbox row is one checkbox (labelLeft) that ends at the column,
-- so the whole row clicks and its explanation shows on hover; a dropdown, button
-- pair or -/+ row carries its explanation on the control.

HDG = HDG or {}
local LC = HDG.LayoutConfig
local SCREEN = HDG.Constants.SCREEN   -- the size every main-window screen shares

local CONTROL_X  = 340   -- where the control column starts, from the body's left edge
local CONTROL_W  = 220
local CHECK_SIZE = 24
local INDENT     = 18    -- a sub-option (Zone Scanner's) sits this far in
local ROW_H      = 24

-- ===== View ==================================================================

LC.window.views.config = {
    controllers = { "config" },
    width    = SCREEN.WIDTH,
    height   = SCREEN.HEIGHT,
    columns  = { 160, "fill" },   -- section list | the section on show
    rows     = { "fill" },
    cells    = {
        nav  = { col = 1, row = 1, colSpan = 1, rowSpan = 1 },
        body = { col = 2, row = 1, colSpan = 1, rowSpan = 1 },
    },
}

-- ===== Panels ================================================================

local HEADER_SLOT = {
    height = 34, layout = "horizontal", gap = "md",
    padding = { top = 0, right = "xl", bottom = 0, left = "xl" },
    chrome = "PanelHeader",
}

LC.panels.configNavPanel = {
    kind = "panel",
    cell = { config = "nav" },
    visibleInViews = { "config" },
    slots = { header = HEADER_SLOT },
}

LC.panels.configPanel = {
    kind = "panel",
    cell = { config = "body" },
    visibleInViews = { "config" },
    slots = { header = HEADER_SLOT },
}

LC.widgets["configNavPanel.title"] = {
    tooltip = false,
    kind = "label", ["in"] = "configNavPanel", slot = "header",
    text = "locale:CFG_SETTINGS_INDEX", font = "heading",
    height = 18, width = "fill", order = 10,
}

-- The section on show names the panel.
LC.widgets["configPanel.title"] = {
    tooltip = false,
    kind = "label", ["in"] = "configPanel", slot = "header",
    text = "", font = "heading",
    height = 18, width = "fill", order = 10,
    binding = "config.sectionTitle",
}

-- ===== Section list ==========================================================
-- One button per section; ConfigController wires each to UI_SET_TRANSIENT.

LC.sections["configNav.body"] = {
    ["in"] = "configNavPanel", layout = "vertical",
    padding = "sm", gap = 2, order = 10,
}

for i, sec in ipairs(HDG.Constants.CONFIG_SECTIONS) do
    LC.widgets["configNavPanel.sec_" .. sec.key] = {
        tooltip = false,
        kind = "button", ["in"] = "configNav.body", font = "body", variant = "tertiary",
        text = "locale:" .. sec.title, width = "fill", height = ROW_H, order = i * 10,
        binding = { active = "config.sectionIs_" .. sec.key },
    }
end

-- ===== Section bodies ========================================================

LC.sections["config.body"] = {
    ["in"]  = "configPanel",
    layout  = "vertical",
    padding = "lg",
    gap     = "sm",
    order   = 10,
}

for i, sec in ipairs(HDG.Constants.CONFIG_SECTIONS) do
    LC.sections["config.sec_" .. sec.key] = {
        ["in"] = "config.body", layout = "vertical",
        -- About holds the credits list, which takes what the window has left.
        height = sec.key == "about" and "fill" or "content",
        gap = 6, order = i * 10,
        visible = "config.sectionIs_" .. sec.key,
    }
end

-- ===== Row helpers ===========================================================
-- Each row is its own horizontal section inside a section body; `order` places
-- it. Widget ids are configPanel.<id>.

local function _row(parent, id, order, height)
    local sectionID = "config.row_" .. id
    LC.sections[sectionID] = {
        ["in"] = parent, layout = "horizontal",
        height = height or ROW_H, gap = 0, order = order,
    }
    return sectionID
end

-- A gold sub-heading inside a section (Lists, Quest Tracker, Danger Zone, ...).
local function addGroup(parent, id, textKey, order)
    LC.widgets["configPanel." .. id] = {
        tooltip = false,
        kind = "label", role = "TextHeading", ["in"] = _row(parent, id, order, 20),
        text = "locale:" .. textKey, font = "small",
        width = "fill", height = 16, order = 10,
    }
end

-- A setting's label and its checkbox in the control column. `set` names the
-- config key the click sets (CONFIG_SET); without it ConfigController wires it.
local function addCheck(parent, id, def, order)
    local rowID = _row(parent, id, order)
    local indent = def.indent and INDENT or 0
    if def.indent then
        LC.widgets["configPanel." .. id .. "Indent"] = {
            tooltip = false, kind = "spacer", ["in"] = rowID,
            width = INDENT, height = ROW_H, order = 5,
        }
    end
    LC.widgets["configPanel." .. id] = {
        tooltip = def.tip,
        kind = "checkbox", ["in"] = rowID, font = "body", labelLeft = true,
        text = "locale:" .. def.label, width = CONTROL_X + CHECK_SIZE - indent, height = ROW_H, order = 10,
        binding = { checked = def.checked },
        setConfig = def.set and { key = def.set } or nil,   -- exception(optional): checkbox setConfig declared in specFields; absent = controller-wired
    }
end

-- A setting's label and its dropdown in the control column, set declaratively.
local function addDropdown(parent, id, def, order)
    local rowID = _row(parent, id, order, 26)
    LC.widgets["configPanel." .. id .. "Label"] = {
        tooltip = false,
        kind = "label", ["in"] = rowID, font = "body",
        text = "locale:" .. def.label, width = CONTROL_X, height = 22, order = 10,
    }
    LC.widgets["configPanel." .. id] = {
        tooltip = def.tip,
        -- height=25: WowStyle2DropdownTemplate native height; shrinking misaligns the Background atlas.
        kind = "dropdown", ["in"] = rowID, width = CONTROL_W, height = 25, order = 20,
        binding   = { menu = def.menu, current = def.current },
        setConfig = { key = def.set },
    }
end

-- A button on its own row; a hint beside it when given.
local function addButton(parent, id, def, order)
    local rowID = _row(parent, id, order, 26)
    if def.indent then
        LC.widgets["configPanel." .. id .. "Indent"] = {
            tooltip = false, kind = "spacer", ["in"] = rowID,
            width = INDENT, height = ROW_H, order = 5,
        }
    end
    LC.widgets["configPanel." .. id] = {
        tooltip = def.tip,
        kind = "button", ["in"] = rowID, font = "body", variant = def.variant,
        text = "locale:" .. def.text, width = def.width, height = 24, order = 10,
        textTone = def.textTone,
    }
    if def.hint then
        LC.widgets["configPanel." .. id .. "Hint"] = {
            tooltip = false,
            kind = "label", role = "TextDim", ["in"] = rowID, font = "caption",
            text = "locale:" .. def.hint, width = "fill", height = 14, order = 20,
        }
    end
end

local function _section(key) return "config.sec_" .. key end

-- ===== Appearance ============================================================

addGroup(_section("appearance"), "themeGroup", "CFG_THEME_LABEL", 10)

-- Every theme with a swatch of its colours, two to a row (ConfigController's
-- configThemeRow). A click sets the theme.
local THEME_LIST_H = 354   -- every row without a scrollbar (test_window_paint counts them)
LC.widgets["configPanel.themeList"] = {
    tooltip = false,
    kind = "scrollbox", ["in"] = _row(_section("appearance"), "themeList", 20, THEME_LIST_H),
    binding = "config.themeRows",
    rowKind = "configThemeRow",
    spacing = 2,
    width = "fill", height = THEME_LIST_H, order = 10,
}

addCheck(_section("appearance"), "themeDecorationsToggle", {
    label = "CFG_THEME_DECORATIONS", tip = { recipe = "ThemeDecorations" },
    checked = "config.themeDecorations", set = "themeDecorations",
}, 30)

-- HDG window scale: -/+ (CONFIG_SCALE_STEP clamps).
do
    local rowID = _row(_section("appearance"), "scale", 40)
    local tip = { recipe = "CfgScale" }
    LC.widgets["configPanel.scaleLabel"] = {
        tooltip = false,
        kind = "label", ["in"] = rowID, font = "body",
        text = "locale:CFG_SCALE_LABEL", width = CONTROL_X, height = 22, order = 10,
    }
    LC.widgets["configPanel.scaleDecBtn"] = {
        tooltip = tip,
        kind = "button", ["in"] = rowID, font = "small",
        text = "-", width = 24, height = 22, order = 20, variant = "tertiary",
    }
    LC.widgets["configPanel.scaleValue"] = {
        tooltip = false,
        kind = "label", ["in"] = rowID, font = "body", justifyH = "CENTER",
        text = "1.0", width = 40, height = 22, order = 30,
        binding = "config.scale",
    }
    LC.widgets["configPanel.scaleIncBtn"] = {
        tooltip = tip,
        kind = "button", ["in"] = rowID, font = "small",
        text = "+", width = 24, height = 22, order = 40, variant = "tertiary",
    }
end

addDropdown(_section("appearance"), "fontDropdown", {
    label = "CFG_FONT_LABEL", tip = { recipe = "CfgFont" },
    menu = "config.fontMenuItems", current = "config.opt_fontFamily", set = "fontFamily",
}, 50)
addDropdown(_section("appearance"), "localeDropdown", {
    label = "CFG_LOCALE_LABEL", tip = { recipe = "CfgLocale" },
    menu = "config.localeMenuItems", current = "config.opt_locale", set = "locale",
}, 60)

-- ===== General ===============================================================

local function addFlag(parent, id, key, labelKey, recipe, order, indent)
    addCheck(parent, id, {
        label = labelKey, tip = { recipe = recipe },
        checked = "config.opt_" .. key, set = key, indent = indent,
    }, order)
end

addFlag(_section("general"), "showMinimapToggle", "showMinimapButton", "CFG_OPT_SHOW_MINIMAP", "CfgShowMinimap", 10)
addButton(_section("general"), "minimapResetBtn", {
    text = "CFG_MINIMAP_RESET_BTN", tip = { recipe = "CfgMinimapReset" },
    width = "auto", indent = true, variant = "tertiary",
}, 20)
addFlag(_section("general"), "compartmentToggle", "showCompartment", "CFG_OPT_COMPARTMENT", "CfgCompartment", 30)
addFlag(_section("general"), "professionButtonsToggle", "showProfessionButtons", "CFG_OPT_PROFESSION_BUTTONS", "CfgProfessionButtons", 40)
addFlag(_section("general"), "hideInCombatToggle", "hideInCombat", "CFG_OPT_HIDE_IN_COMBAT", "CfgHideInCombat", 50)
addDropdown(_section("general"), "waypointDropdown", {
    label = "CFG_WAYPOINT_LABEL", tip = { recipe = "CfgWaypoint" },
    menu = "config.waypointMenuItems", current = "config.opt_waypointProvider", set = "waypointProvider",
}, 60)

-- ===== Lists & Quest Tracker =================================================

addGroup(_section("questTracker"), "listsGroup", "CFG_GRP_LISTS", 10)
addFlag(_section("questTracker"), "hidePvpToggle", "hidePvpDecor", "CFG_OPT_HIDE_PVP", "CfgHidePvp", 20)
addGroup(_section("questTracker"), "trackerGroup", "CFG_GRP_QUEST_TRACKER", 30)

-- Full or Compact, as two buttons (ConfigController: picking Compact folds an
-- open tracker too).
do
    local rowID = _row(_section("questTracker"), "trackerStyle", 40)
    local tip = { recipe = "CfgTrackerStyle" }
    LC.widgets["configPanel.trackerStyleLabel"] = {
        tooltip = false,
        kind = "label", ["in"] = rowID, font = "body",
        text = "locale:CFG_GRP_QUEST_TRACKER", width = CONTROL_X, height = 22, order = 10,
    }
    for i, style in ipairs({ "full", "compact" }) do
        LC.widgets["configPanel.trackerStyle_" .. style] = {
            tooltip = tip,
            kind = "button", ["in"] = rowID, font = "body", variant = "tertiary",
            text = "locale:CFG_TRACKER_" .. style:upper(), width = CONTROL_W / 2, height = 22, order = 10 + i * 10,
            binding = { active = "config.trackerStyleIs_" .. style },
        }
    end
end

-- ===== Zone Scanner ==========================================================
-- The four alert options show while the scanner is on (they do nothing without it).

addFlag(_section("zoneScanner"), "zoneEnabledToggle", "zoneScannerEnabled", "CFG_OPT_ZONE_ENABLED", "CfgZoneEnabled", 10)
LC.sections["config.zoneAlerts"] = {
    ["in"] = _section("zoneScanner"), layout = "vertical",
    height = "content", gap = 6, order = 20,
    visible = "config.opt_zoneScannerEnabled",
}
addFlag("config.zoneAlerts", "zonePopupToggle", "zoneScannerPopup", "CFG_OPT_ZONE_POPUP", "CfgZonePopup", 10, true)
addFlag("config.zoneAlerts", "zonePopupShoppingToggle", "zoneScannerPopupShopping", "CFG_OPT_ZONE_POPUP_SHOPPING", "CfgZonePopupShopping", 20, true)
addFlag("config.zoneAlerts", "zoneChatToggle", "zoneScannerChat", "CFG_OPT_ZONE_CHAT", "CfgZoneChat", 30, true)
addFlag("config.zoneAlerts", "zoneSoundToggle", "zoneScannerSound", "CFG_OPT_ZONE_SOUND", "CfgZoneSound", 40, true)

-- ===== Tooltips & Bags =======================================================

addGroup(_section("tooltips"), "tooltipsGroup", "CFG_GRP_TOOLTIPS", 10)
addFlag(_section("tooltips"), "catalogTooltipToggle", "catalogTooltip", "CFG_OPT_CATALOG_TOOLTIP", "CfgCatalogTooltip", 20)
addFlag(_section("tooltips"), "decorTagToggle", "tooltipDecorTag", "CFG_OPT_DECOR_TAG", "CfgDecorTag", 30)
addFlag(_section("tooltips"), "materialItemDataToggle", "materialTooltipItemData", "CFG_OPT_MATERIAL_ITEM_DATA", "CfgMaterialItemData", 40)
addGroup(_section("tooltips"), "bagsGroup", "CFG_GRP_BAGS", 50)
addFlag(_section("tooltips"), "bagBadgeToggle", "bagBadge", "CFG_OPT_BAG_BADGE", "CfgBagBadge", 60)

-- ===== Vendors & Catalog =====================================================

addGroup(_section("vendors"), "vendorsGroup", "CFG_GRP_VENDORS", 10)
addFlag(_section("vendors"), "merchantOverlayToggle", "merchantDecorOverlay", "CFG_OPT_MERCHANT_OVERLAY", "CfgMerchantOverlay", 20)
addFlag(_section("vendors"), "merchantQtyPickerToggle", "merchantQtyPicker", "CFG_MERCHANT_QTY_PICKER", "CfgMerchantQtyPicker", 30)
addFlag(_section("vendors"), "merchantSidebarToggle", "merchantVendorSidebar", "CFG_MERCHANT_VENDOR_SIDEBAR", "CfgMerchantVendorSidebar", 40)
addGroup(_section("vendors"), "catalogGroup", "CFG_GRP_CATALOG", 50)
addFlag(_section("vendors"), "catalogOverlayToggle", "catalogDecorOverlay", "CFG_OPT_CATALOG_OVERLAY", "CfgCatalogOverlay", 60)

-- ===== Lumber ================================================================

addFlag(_section("lumber"), "autoDepositToggle", "autoDepositLumber", "CFG_OPT_AUTO_DEPOSIT_LUMBER", "CfgAutoDepositLumber", 10)
-- The Lumber Tracker's auto-open lives on account.lumber.config, outside the
-- config schema: the Warehouse tab's selector and toggle action, wired in
-- ConfigController.
addCheck(_section("lumber"), "lumberAutoShowToggle", {
    label = "WARE_AUTOSHOW_TOGGLE", tip = { recipe = "LumberAutoShow" },
    checked = "warehouse.autoShowLumber",
}, 20)

-- ===== Advanced ==============================================================

addCheck(_section("advanced"), "debugToggle", {
    label = "CFG_OPT_DEBUG", tip = { recipe = "CfgDebug" },
    checked = "config.debug", set = "debug",
}, 10)
addFlag(_section("advanced"), "mockTsmToggle", "mockTSM", "CFG_OPT_MOCK_TSM", "CfgMockTsm", 20)
addGroup(_section("advanced"), "dangerGroup", "CFG_DANGER_SECTION", 30)
addButton(_section("advanced"), "resetAllBtn", {
    text = "CFG_RESET_ALL_BTN", tip = { recipe = "CfgResetAll" },
    width = "auto", variant = "tertiary",
}, 40)
-- Collection reset: one click dispatches COLLECTION_RESET + ReconcileFull.
addButton(_section("advanced"), "collectionResetBtn", {
    text = "CFG_COLLECTION_RESET_BTN", tip = { recipe = "ConfigCollectionReset" },
    width = 200, hint = "CFG_COLLECTION_RESET_HINT", variant = "tertiary",
}, 50)
-- Hard reset: click again within 5 seconds to confirm.
addButton(_section("advanced"), "hardReset", {
    text = "CFG_HARD_RESET_BTN", tip = { recipe = "WarnHardReset" },
    width = 200, hint = "CFG_HARD_RESET_HINT", textTone = "error",
}, 60)

-- ===== About =================================================================

local function addLink(id, def, order)
    LC.widgets["configPanel." .. id] = {
        tooltip = { recipe = def.recipe },
        kind = "linkRow", ["in"] = _row(_section("about"), id, order, 28),
        icon = def.icon, iconAtlas = def.iconAtlas,
        label = "locale:" .. def.label, url = def.url,
        width = "fill", height = 24, order = 10,
    }
end

addLink("tutorialLink", { recipe = "Tutorial", icon = HDG.Constants.TUTORIAL_TEXTURE,
    label = "TUTORIAL_LABEL", url = HDG.Constants.TUTORIAL_URL }, 10)
addLink("discordLink", { recipe = "Discord", icon = HDG.Constants.DISCORD_TEXTURE,
    label = "CFG_DISCORD_LABEL", url = HDG.Constants.DISCORD_URL }, 20)
addLink("coffeeLink", { recipe = "Coffee", iconAtlas = "auctionhouse-icon-coin",
    label = "CFG_COFFEE_LABEL", url = HDG.Constants.COFFEE_URL }, 30)
addGroup(_section("about"), "creditsGroup", "CFG_CREDITS_SECTION", 40)

-- Credits: static rows from config.creditsRows; takes the rest of the section
-- and scrolls.
LC.sections["config.credits"] = {
    ["in"] = _section("about"), layout = "vertical",
    height = "fill", gap = 0, order = 50,
}
LC.widgets["configPanel.creditsScroll"] = {
    tooltip = false,
    kind = "scrollbox", ["in"] = "config.credits",
    binding = "config.creditsRows",
    rowKind = "configCreditRow",
    spacing = 2,
    width = "fill", height = "fill", order = 10,
}
