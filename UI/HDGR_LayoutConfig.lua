-- HDG.LayoutConfig
-- ============================================================================
-- Declarative spec for the entire UI tree. One file describes the SHARED
-- (cross-tab) shape; per-tab files in UI/LayoutConfig/ mutate this table
-- after it is assembled.
--
-- Tab system. Views share a chrome strip at the top with tab buttons.
-- Each tab's content lives in its own view's cells. Tab clicks dispatch
-- UI_SET_PERSISTENT view=<name>; PrepareContext resolves and Layout swaps
-- panels.
--
-- Per-tab files (loaded after this file in the TOC):
--   UI\LayoutConfig\HDGR_LayoutConfig_Decor.lua
--   UI\LayoutConfig\HDGR_LayoutConfig_Acquisition.lua
--   UI\LayoutConfig\HDGR_LayoutConfig_Recipes.lua
--   UI\LayoutConfig\HDGR_LayoutConfig_Alts.lua
--   UI\LayoutConfig\HDGR_LayoutConfig_Mogul.lua
--   UI\LayoutConfig\HDGR_LayoutConfig_Styles.lua
--   UI\LayoutConfig\HDGR_LayoutConfig_HouseTab.lua
--   UI\LayoutConfig\HDGR_LayoutConfig_Debug.lua
--   UI\LayoutConfig\HDGR_LayoutConfig_Config.lua
--
-- Cross-tab content that stays in this file:
--   chromePanel     -- tab-bar strip visible in every view
--   statusRailPanel -- bottom status bar visible in every view
--   chrome.body / chrome.spacer sections
--   status.body section
--   Chrome strip widgets: title, version, essence, lumber/shopping toggles, close
--   (navigation is the tree in the `left` slot -- HDG-ADR-025; nothing here is
--   generated from HDG.Constants.TABS)

HDG = HDG or {}

-- CHROME_HEIGHT 32: MinimalTabTemplate native is 37px; 32 clips slightly
-- but reads compact. Bump to 38 for full-native chrome.
local CHROME_HEIGHT = 32
local STATUS_RAIL_HEIGHT = 22   -- Bottom-row status surface
local NAV_WIDTH = 150           -- sidebar width (spec section 5)

HDG.LayoutConfig = {
    -- Public re-exports of the chrome sizes. A screen's own size is Constants.SCREEN.
    -- All layout dimensions live in LayoutConfig.
    CHROME_HEIGHT      = CHROME_HEIGHT,
    STATUS_RAIL_HEIGHT = STATUS_RAIL_HEIGHT,
    NAV_WIDTH          = NAV_WIDTH,

    window = {
        padding = "sm",
        gap     = "sm",
        views = {
            -- Per-tab views are declared in UI/LayoutConfig/ files.
            -- "houseTab" view lives in HDGR_LayoutConfig_HouseTab.lua.
            -- Every view lists its `controllers`: the registered controllers that
            -- wire its widgets. A frame wires the controllers of the views it hosts,
            -- and only those (Controllers:WireAll); {} = the view is bindings only.
        },
        defaultView = "decor",
    },

    panels = {
        -- Chrome strip: title + close button. Window composition (HDG-ADR-025):
        -- this panel is the content of the `chrome` slot-view, placed by the
        -- `main` window's `top` slot -- NOT a per-view cell. One slot entry on
        -- the window covers every view; new views need no chrome wiring.
        chromePanel = {
            kind = "panel",
            skin = "TitleBar",   -- UI/HDGR_WindowPaint.lua, as every part of the window's own frame
            cell = { chrome = "body" },
            visibleInViews = { "chrome" },
        },

        -- Status rail: bottom-of-window log surface. Content of the `status`
        -- slot-view, placed by the `main` window's `bottom` slot.
        statusRailPanel = {
            kind = "panel",
            skin = "StatusRail",
            cell = { status = "body" },
            visibleInViews = { "status" },
        },

        -- Per-tab panels live in UI/LayoutConfig/ files:
        --   decorFilterPanel, decorPanel, decorDetailPanel  -> HDGR_LayoutConfig_Decor.lua
        --   acquisitionListPanel, acquisitionDetailPanel    -> HDGR_LayoutConfig_Acquisition.lua
        --   recipesProfPanel, recipesListPanel, ...         -> HDGR_LayoutConfig_Recipes.lua
        --   altsSidePanel, altsPagePanel                    -> HDGR_LayoutConfig_Alts.lua
        --   mogulPanel                                      -> HDGR_LayoutConfig_Mogul.lua
        --   stylesPanel                                     -> HDGR_LayoutConfig_Styles.lua
        --   houseTabPanel, houseTabPickerPanel              -> HDGR_LayoutConfig_HouseTab.lua
        --   debugPanel                                      -> HDGR_LayoutConfig_Debug.lua
        --   configPanel                                     -> HDGR_LayoutConfig_Config.lua
    },

    sections = {
        -- ===== Chrome strip body =====
        ["chrome.body"] = {
            ["in"] = "chromePanel",
            layout = "horizontal",
            padding = { top = 0, bottom = 2, left = 4, right = 4 },   -- bottom: clear of the bar's own line
            gap = "sm",
            order = 10,
        },
        -- Two spacers take the bar's slack between them, so the search stands in the middle
        -- of what the logo and the version leave.
        ["chrome.spacer"] = {
            ["in"]   = "chrome.body",
            layout   = "horizontal",
            width    = "fill",
            height   = 22,
            order    = 50,
        },
        ["chrome.spacerRight"] = {
            ["in"]   = "chrome.body",
            layout   = "horizontal",
            width    = "fill",
            height   = 22,
            order    = 70,
        },

        -- ===== Status rail body =====
        -- Overlay (fill): all children get the full rect. statusRail auto-hides
        -- when idle; status.persistent is always visible underneath.
        ["status.body"] = {
            ["in"] = "statusRailPanel",
            layout = "fill",
            order = 10,
        },
        -- Persistent house-info bar (right-aligned). The quote is a SEPARATE
        -- full-rail overlay (status.quoteLabel, below) so it centres dead-centre
        -- independent of this label's width. align=right pins house-info to the
        -- right edge; top/bottom padding stays 0 so it sits inside the 22px slot
        -- (exception(boundary)); right=6 keeps it off the window border.
        ["status.persistent"] = {
            ["in"]    = "status.body",
            layout    = "horizontal",
            align     = "right",
            padding   = { top = 2, bottom = 0, left = 0, right = 6 },   -- top: clear of the bar's own line
            gap       = 4,
            order     = 1,
        },

        -- The message rail: over the house's level, never over the size buttons.
        ["status.messages"] = {
            ["in"]    = "status.body",
            layout    = "fill",
            padding   = { top = 0, bottom = 0, left = 0, right = HDG.Constants.WINDOW_SIZE.ROOM },
            order     = 10,
        },

        -- Per-tab sections live in UI/LayoutConfig/ files.
    },

    widgets = {
        -- ===== Status rail widget =====
        -- Bound to status.current (most-recent user-visible log entry; nil = idle).
        ["statusRailPanel.rail"] = {
            tooltip = false,
            kind = "statusRail",
            ["in"] = "status.messages",
            order   = 10,
            binding = { entry = "status.current" },
        },

        -- Quote label: a full-rail OVERLAY (sibling of the persistent bar + the log
        -- rail in the fill section status.body), so width=fill gives it the whole rail
        -- and justifyH=CENTER lands it dead-centre -- independent of the house-info
        -- label's width. Being centred also clears the left-aligned log overlay, so the
        -- two no longer collide ("doubling"). order 5: above the persistent bar (1),
        -- below the transient log rail (10).
        ["status.quoteLabel"] = {
            tooltip  = false,
            kind     = "label",
            ["in"]   = "status.body",
            role     = "BarText",
            font     = "small",
            justifyH = "CENTER",
            width    = "fill",
            height   = 14,
            order    = 5,
            binding  = { text = "status.quoteText" },
        },
        -- House info label: right side, sized to its intrinsic text width (width="auto"
        -- -- WITHOUT it the label has no declared size and the stack treats it as flex,
        -- eating half the rail). justifyH=RIGHT pins text to the right of its slot.
        ["status.houseInfoLabel"] = {
            tooltip  = false,
            kind     = "label",
            ["in"]   = "status.persistent",
            role     = "BarText",
            font     = "small",
            justifyH = "RIGHT",
            width    = "auto",
            height   = 14,
            order    = 2,
            binding  = { text = "status.houseInfo" },
        },
        -- The window's size: - 100% + (UI/HDGR_Controller_WindowSize.lua).
        ["status.windowSize"] = {
            tooltip  = false,   -- each part has its own
            kind     = "windowSize",
            ["in"]   = "status.persistent",
            font     = "small",
            width    = "auto",
            height   = HDG.Constants.WINDOW_SIZE.H,
            order    = 3,
            binding  = { size = "status.windowSize" },
        },

        -- Per-tab widgets live in UI/LayoutConfig/ files.
    },
}

-- ============================================================================
-- Windows (HDG-ADR-025: window composition)
-- ============================================================================
-- A flat table. Each window owns placement via a `slots` map over
-- placement-agnostic layout configs, and (later steps) carries `shown` +
-- `position`. layout.lua composes via Layout:ComposeWindow.
--
-- STEP 1: only `main`, with a single `fill` slot bound to "@view" (the active
-- view, account.ui.view). Chrome slots (top/left/bottom/corner) + the
-- satellite windows (lumber/shopping/zone) land in later steps. This step is
-- additive -- the live render path is unchanged until step 2 migrates onto it.
-- Chrome slot-views. per ADR-025. width is a placeholder; ComposeWindow spans
-- it to window width for top/bottom slots. Only height matters.
HDG.LayoutConfig.window.views.chrome = {
    controllers = { "chrome", "titleSearchBox" },
    standalone = true,
    width   = 930,                  -- placeholder; ComposeWindow spans to window width at runtime.
                                    -- Sized past the logo, search, version and buttons' fixed widths so
                                    -- the static over-spec check passes (only height matters live).
    height  = CHROME_HEIGHT,
    padding = 0,                    -- title bar fills the slot flush (same fix as status: window "sm" pad pushed it 4px low + overflowed the slot)
    columns = { "fill" },
    rows    = { CHROME_HEIGHT },
    cells   = { body = { col = 1, row = 1, colSpan = 1, rowSpan = 1 } },
}
HDG.LayoutConfig.window.views.status = {
    controllers = { "windowSize" },
    standalone = true,
    width   = 300,                  -- placeholder; ComposeWindow spans to window width
    height  = STATUS_RAIL_HEIGHT,
    padding = 0,                    -- rail fills the slot flush (window "sm" pad would push it 4px low + overflow)
    columns = { "fill" },
    rows    = { STATUS_RAIL_HEIGHT },
    cells   = { body = { col = 1, row = 1, colSpan = 1, rowSpan = 1 } },
}

HDG.LayoutConfig.windows = {
    main = {
        -- top/bottom = chrome + status rail. left = sidebar nav. fill = active view.
        -- Close button lives inside chrome strip; no corner slot needed.
        slots = { top = "chrome", bottom = "status", left = "nav", fill = "@view" },
        slotVisible = { left = "nav.isShown" },   -- the Decor screen's Full view takes its room
    },
}

-- ============================================================================
-- Chrome strip widgets
-- ============================================================================
-- Window title: the brand logo (textures/title_logo.tga, art by boggle). Main-window
-- only; standalone windows carry their own headers. Source 1520x148 -- the logo is
-- trimmed then given 12px of transparent TOP padding (gravity north) so it sits a
-- touch lower in the 32px strip; width tracks the aspect (1520/148) so it isn't squished.
-- Left buffer: a small spacer before the wordmark so it clears the Housing
-- theme's wood-frame corner (the frame overlay draws inside the panel edge).
-- 2px = the 'xs' spacing step; harmless (and barely visible) on non-atlas themes.
HDG.LayoutConfig.widgets["chromePanel.titleBuffer"] = {
    tooltip = false,
    kind    = "spacer", ["in"] = "chrome.body",
    width   = 2, height = 1, order = 0,
}
HDG.LayoutConfig.widgets["chromePanel.title"] = {
    tooltip  = false,
    kind     = "atlas", ["in"] = "chrome.body",
    texture  = "Interface/AddOns/HousingDecorGuide/textures/title_logo",
    width    = 246, height = 24, order = 1,
}

-- The search. Its results are the window "titleSearch"
-- (UI/LayoutConfig/HDGR_LayoutConfig_TitleSearch.lua), which hangs from this box.
HDG.LayoutConfig.widgets["chromePanel.search"] = {
    tooltip = false,
    kind    = "titleSearchBox", ["in"] = "chrome.body",
    font    = "small", placeholder = "locale:TS_PLACEHOLDER",
    width   = HDG.Constants.TITLE_SEARCH.WIDTH, height = HDG.Constants.TITLE_SEARCH.BOX_H, order = 60,
}
HDG.LayoutConfig.widgets["chromePanel.searchHelp"] = {
    tooltip = false,   -- its card is the window "titleSearchHelp"
    kind    = "titleSearchHelp", ["in"] = "chrome.body",
    font    = "body", width = HDG.Constants.TITLE_SEARCH_HELP.SOCKET, height = HDG.Constants.TITLE_SEARCH_HELP.SOCKET, order = 61,
}

-- Version: right-aligned, just left of the close button (the spacers push both right).
-- Sized to its text ("auto"): with no width it was a second fill track and took half
-- the spacer's slack, so the Winter Veil garland, which runs up to this widget's
-- left edge, stopped mid-bar (2026-11-01).
-- exception(boundary): C_AddOns.GetAddOnMetadata guarded for headless / pre-load.
local _hdgrVersion = (C_AddOns and C_AddOns.GetAddOnMetadata
    and C_AddOns.GetAddOnMetadata("HousingDecorGuide", "Version")) or nil
HDG.LayoutConfig.widgets["chromePanel.version"] = {
    tooltip  = false,
    kind     = "label", role = "BarText", ["in"] = "chrome.body",
    font     = "caption", justifyH = "RIGHT",
    text     = _hdgrVersion and ("v" .. _hdgrVersion) or "",
    width    = "auto", height = 14, order = 90,
}

-- Essence of Lumber: the item icon, the account-wide count beside it, and a
-- cross-character hover. Hover-only (no OnClick); greyed when none owned.
-- ChromeController greys it; the tooltip recipe renders the per-alt breakdown. Sits
-- in the lumber cluster (essence is a lumber byproduct).
HDG.LayoutConfig.widgets["chromePanel.essenceGap"] = {
    tooltip = false, kind = "spacer", ["in"] = "chrome.body", width = 4, height = 1, order = 92,
}
HDG.LayoutConfig.widgets["chromePanel.essence"] = {
    tooltip = { recipe = "EssenceBadge" },
    kind = "button", ["in"] = "chrome.body",
    normalTexture = HDG.Constants.ESSENCE_OF_LUMBER_ICON,
    width = 18, height = 18, size = 18, order = 93,
}
HDG.LayoutConfig.widgets["chromePanel.essenceCount"] = {
    tooltip = false, kind = "label", role = "BarText", ["in"] = "chrome.body",
    font    = "small", width = "auto", height = 14, order = 94,
    binding = { text = "chrome.essenceCount" },
}

-- The four buttons at the title's end stand in sockets (the BarSocket skinner); `active`
-- lights the socket of a window that is open.
local SOCKET_W, SOCKET_H, SOCKET_ICON = 22, 20, 16

-- Lumber Tracker toggle: the Find Lumber glyph, just left of the close button.
-- Click opens/closes the floating Lumber Tracker. LUMBER_WINDOW_TOGGLE auto-flips
-- when dispatched without `visible`; ChromeController wires the OnClick.
HDG.LayoutConfig.widgets["chromePanel.lumberToggle"] = {
    tooltip = { recipe = "LumberToggle" },
    kind = "button", ["in"] = "chrome.body",
    normalAtlas = "Lumber_Tracking", highlightAtlas = "Lumber_Tracking",
    skin = "BarSocket", binding = { active = "lumber.windowVisible" },
    width = SOCKET_W, height = SOCKET_H, size = SOCKET_H, iconSize = SOCKET_ICON, order = 95,
}

-- Shopping List toggle: the cart glyph (same atlas the Shopping window title uses),
-- next to the lumber toggle. Click opens/closes the floating Shopping List window;
-- SHOPPING_WIDGET_TOGGLE auto-flips. ChromeController wires the OnClick.
HDG.LayoutConfig.widgets["chromePanel.shoppingToggle"] = {
    tooltip = { recipe = "ShoppingToggle" },
    kind = "button", ["in"] = "chrome.body",
    normalAtlas = HDG.Constants.SHOPPING_LIST_ICON_ATLAS,
    highlightAtlas = HDG.Constants.SHOPPING_LIST_ICON_ATLAS,
    skin = "BarSocket", binding = { active = "shopping.windowVisible" },
    width = SOCKET_W, height = SOCKET_H, size = SOCKET_H, iconSize = SOCKET_ICON, order = 96,
}

-- Config cog (owner 2026-12-22): between the cart and the close button, the same glyph
-- as the other windows' cogs. Opens the Config tab at the section last shown there;
-- ChromeController wires the OnClick. Its picture is half clear margin, so at the others'
-- size it read half as large (owner 2026-12-22): 30 draws the glyph at their 16.
HDG.LayoutConfig.widgets["chromePanel.settings"] = {
    tooltip = { recipe = "SettingsCogMain" },
    kind = "button", ["in"] = "chrome.body",
    normalAtlas = "GM-icon-settings", highlightAtlas = "GM-icon-settings-hover",
    skin = "BarSocket", binding = { active = "nav.isActive_config" },
    width = SOCKET_W, height = SOCKET_H, size = SOCKET_H, iconSize = 30, order = 97,
}
HDG.LayoutConfig.widgets["chromePanel.closeGap"] = {
    tooltip = false, kind = "spacer", ["in"] = "chrome.body", width = 1, height = 1, order = 98,
}

-- Close button: right-anchored via chrome.spacer slack absorber. Dispatches
-- MAIN_WINDOW_TOGGLE so the window can be reopened from the slash command.
HDG.LayoutConfig.widgets["chromePanel.close"] = {
    tooltip = { recipe = "Close" },
    kind = "button", ["in"] = "chrome.body",
    skin = "BarSocket",
    width = SOCKET_W, height = SOCKET_H, order = 100,
    close = true,
    size = SOCKET_H,
    iconSize = SOCKET_ICON,
}
