-- HDG.Selectors -- Mogul Config sub-view
-- ============================================================================
-- Price-source control panel: source preference pills, TSM mode pills, cache
-- freshness display, refresh-scan button label, owned-auctions stats.
-- Pure read-only views over state + module state. Price logic lives in HDG.PriceSource.

HDG = HDG or {}
HDG.Selectors = HDG.Selectors or {}
local Selectors = HDG.Selectors

-- ===== Source preference + availability ====================================
-- Active-state selectors per source. preferredPriceAddon nil = "Auto" fallback
-- chain (TSM > Auctionator > Direct > Vendor); pill highlights when pinned.
do
    local function activeSrc(target)
        return function(state)
            local pref = state.account.config.preferredPriceAddon
            return pref == target
        end
    end
    Selectors:Register("config.sourceActive_Auto", {
        reads = {"account.config.preferredPriceAddon"},
        fn = function(state) return state.account.config.preferredPriceAddon == nil end,
    })
    for _, src in ipairs({"TSM", "Auctionator", "Direct"}) do
        Selectors:Register("config.sourceActive_" .. src,
            { reads = {"account.config.preferredPriceAddon"}, fn = activeSrc(src) })
    end
end

-- TSM + Auctionator pills only show when the addon is loaded.
-- PriceSource:RefreshAddonAvailability snapshots _G probes into session.prices.*
-- on window-open, so these selectors stay pure (no _G probing mid-evaluation).
Selectors:Register("config.tsmAvailable", {
    reads = {"session.prices.tsmLoaded"},
    fn = function(state) return state.session.prices.tsmLoaded end,
})
Selectors:Register("config.auctionatorAvailable", {
    reads = {"session.prices.auctionatorLoaded"},
    fn = function(state) return state.session.prices.auctionatorLoaded end,
})

-- (TSM mode pills retired 2026-06: the Goblin-header source selector replaced the
-- Config auction section, and the per-mode UI was dropped. account.config.tsmPriceMode
-- remains for the price layer's default; nothing sets it any more.)

-- ===== Cache freshness display =============================================
Selectors:Register("config.cacheFreshnessLabel", {
    reads = {"account.prices.directCache", "account.prices.directCacheTime",
             "session.resolvers.prices.tick"},
    fn = function(state)
        local count = 0
        for _ in pairs(state.account.prices.directCache) do count = count + 1 end
        local ts = state.account.prices.directCacheTime
        if not ts then
            return string.format("Direct cache: %d items, never scanned", count)
        end
        local now = _G.time()  -- exception(boundary): wall-clock for "scanned N seconds ago" display
        return string.format("Direct cache: %d items, scanned %s",
            count, HDG.Format.RelativeTime(now - ts))
    end,
})

-- ===== Refresh-scan button label + enabled state ===========================
-- Label flips to "Scanning... N/M" in flight; enabled only when AH window
-- is open (boundary: C_AuctionHouse.SendBrowseQuery requires AH open).
Selectors:Register("config.scanButtonLabel", {
    reads = {"session.prices.scanning", "session.prices.scanFound",
             "session.prices.scanTotal"},
    fn = function(state)
        local s = state.session.prices
        if s.scanning then
            return HDG.Locale:Get("MOG_SCANNING"):format(s.scanFound or 0, s.scanTotal or 0)
        end
        return HDG.Locale:Get("MOG_REFRESH_FROM_AH")
    end,
})

-- ===== Special Thanks credits rows ==========================================
-- Static contributor list. No state reads needed; reads={} so the selector
-- memo never invalidates (the list never changes at runtime).
local _CREDITS_INTRO = "This addon wouldn't be possible without the amazing community. " ..
    "Special thanks to these contributors for their feedback, bug reports, and feature suggestions:"
local _CREDITS_OUTRO = "Want to contribute? Join us on Discord or report issues on CurseForge."

-- Alphabetically sorted by name (case-insensitive). Names with no verified
-- note have note=nil; the row factory renders name only in that case.
-- FLAG for Vamoose: Blixie / Rosemaryn / Saffyre / Scubadog have no confirmed
-- notes (none in the changelog or the HDG channel back to 2026-11-14).
-- Added 2026-12-22 from the changelog's thanks and the HDG Discord channel.
local _CONTRIBUTORS = {
    { name = "Abased",          note = "Feature requests & testing" },
    { name = "Alora",           note = "Bug report (purchase tracking)" },
    { name = "Antrium",         note = "Feature requests (Frugal / sortable views)" },
    { name = "Arduanne",        note = "The PvP decor list" },
    { name = "armaniko",        note = "Feature request" },
    { name = "BaronKarza",      note = "Colorblind Safe theme suggestion & testing" },
    { name = "Blixie",          note = nil },
    { name = "Blue",            note = "Plot-facing maps & testing (used in the Move Planner)" },
    { name = "Boggle",          note = "Title-bar logo artwork, bug reports & a feature suggestion" },
    { name = "Castianna",       note = "Bug reports" },
    { name = "CombatWombatt23", note = "Shopping List & Auctionator ideas, vendor fixes" },
    { name = "Daxxlia",         note = "Testing & feedback" },
    { name = "Deadi",           note = "Goblin Mode feature suggestion" },
    { name = "Discomanco",      note = "Warband grouping debugging & testing" },
    { name = "DiscordianKitty", note = "The idea for My Tags" },
    { name = "Edengonedark",    note = "Feature suggestions" },
    { name = "Filurina",        note = "Quality variant bug report" },
    { name = "Fracture93",      note = "Goblin Mode feature suggestion" },
    { name = "GnuclearGnome",   note = "Bug reports & UI feedback" },
    { name = "Gravebait",       note = "Feature suggestions" },
    { name = "Haisul",          note = "Vendor faction fix" },
    { name = "Hydra",           note = "Bug reports & testing" },
    { name = "JodouKast",       note = "Community support & feature ideas" },
    { name = "Katsmiaou",       note = "Feature suggestions" },
    { name = "KeeperHarvest",   note = "Detailed vendor audit & bug reports" },
    { name = "KevinW",          note = "Decor source bug reports" },
    { name = "lobharvey",       note = "Vendor marks bug report" },
    { name = "Madailein",       note = "New HDG logo artwork & bug reports" },
    { name = "Medivha",         note = "Detailed trainer & vendor data audit" },
    { name = "Nunuman",         note = "Korean localization testing & bug reports" },
    { name = "Panseit",         note = "Panseit's Blizzard UI theme" },
    { name = "pxspin",          note = "Found the bugs, dreamed up the features, never stopped testing" },
    { name = "reganart",        note = "Vendor bug reports, feature requests & the room catalog request" },
    { name = "Rosemaryn",       note = nil },
    { name = "Rylls",           note = "Bug reports & UX feedback" },
    { name = "Saffyre",         note = nil },
    { name = "Scubadog",        note = nil },
    { name = "Soul",            note = "Bug reports & ideas (shopping lists, blueprints)" },
    { name = "Synthea",         note = "Style Curator bug report" },
    { name = "TMcGee92102",     note = "Bank counts request" },
    { name = "txcreek",         note = "Bug reports & testing" },
    { name = "Tzunamis",        note = "Trainer NPC ID bug report" },
    { name = "Vectality",       note = "Feature suggestions & bug reports" },
    { name = "Windgrace90",     note = "Dye count suggestion" },
    { name = "wofw68",          note = "Bank marks suggestion" },
}

Selectors:Register("config.creditsRows", {
    reads = {},  -- static data; no state dependency
    fn = function(_state)
        local rows = {}
        rows[#rows + 1] = { kind = "creditIntro", text = _CREDITS_INTRO }
        for _, c in ipairs(_CONTRIBUTORS) do
            rows[#rows + 1] = { kind = "credit", name = c.name, note = c.note }
        end
        rows[#rows + 1] = { kind = "creditOutro", text = _CREDITS_OUTRO }
        return rows
    end,
})


-- ===== Settings sections (Config tab) =======================================
-- One section shows at a time: its body's visible gate and its entry in the
-- section list both read session.ui.config.section.
for _, sec in ipairs(HDG.Constants.CONFIG_SECTIONS) do
    local key = sec.key
    Selectors:Register("config.sectionIs_" .. key, {
        reads = {"session.ui.config.section"},
        fn = function(state) return state.session.ui.config.section == key end,
    })
end

local _SECTION_TITLE = {}
for _, sec in ipairs(HDG.Constants.CONFIG_SECTIONS) do _SECTION_TITLE[sec.key] = sec.title end

Selectors:Register("config.sectionTitle", {
    reads = {"session.ui.config.section"},
    fn = function(state)
        return HDG.Locale:Get(_SECTION_TITLE[state.session.ui.config.section])
    end,
})

-- ===== Setting values =========================================================
-- On/off settings, each read by its checkbox. (Theme decorations and Debug mode
-- already have config.themeDecorations and config.debug.)
local _FLAGS = {
    "showMinimapButton", "showCompartment", "showProfessionButtons", "hideInCombat",
    "hidePvpDecor",
    "zoneScannerEnabled", "zoneScannerPopup", "zoneScannerPopupShopping", "zoneScannerChat", "zoneScannerSound",
    "catalogTooltip", "tooltipDecorTag", "materialTooltipItemData", "bagBadge",
    "merchantDecorOverlay", "merchantQtyPicker", "merchantVendorSidebar", "catalogDecorOverlay",
    "autoDepositLumber", "mockTSM",
}
for _, key in ipairs(_FLAGS) do
    Selectors:Register("config.opt_" .. key, {
        reads = {"account.config." .. key},
        fn = function(state) return state.account.config[key] == true end,
    })
end

-- The current pick of each dropdown setting.
for _, key in ipairs({ "waypointProvider", "fontFamily", "locale" }) do
    Selectors:Register("config.opt_" .. key, {
        reads = {"account.config." .. key},
        fn = function(state) return state.account.config[key] end,
    })
end

Selectors:Register("config.waypointMenuItems", {
    reads = {},
    fn = function()
        return {
            { value = "auto",     text = "Auto (TomTom if loaded, else Blizzard)" },
            { value = "tomtom",   text = "TomTom (falls back to Blizzard if not installed)" },
            { value = "blizzard", text = "Blizzard" },
        }
    end,
})

Selectors:Register("config.fontMenuItems", {
    reads = {},
    fn = function()
        return {
            { value = "default", text = "Default (locale)" },
            { value = "arialn",  text = "Arial Narrow" },
        }
    end,
})

-- The locales HDG ships, from the Locale module's registry (static after load).
Selectors:Register("config.localeMenuItems", {
    reads = {},
    fn = function()
        local out = {}
        for _, entry in ipairs(HDG.Locale:GetAvailableLocales()) do
            out[#out + 1] = { value = entry.key, text = entry.label }
        end
        return out
    end,
})

-- Quest Tracker: Full or Compact, as two buttons.
for _, style in ipairs({ "full", "compact" }) do
    Selectors:Register("config.trackerStyleIs_" .. style, {
        reads = {"account.config.decorQuestTrackerStyle"},
        fn = function(state) return state.account.config.decorQuestTrackerStyle == style end,
    })
end

-- ===== Theme list ==============================================================
-- Every theme, in HDGR_SchemeMeta's order, two to a row, dark ones then light
-- ones. A swatch carries the theme's own colours (read from its palette, not a
-- built scheme). Panseit's Blizzard UI builds native buttons, so switching to or
-- from it needs a reload: its entry says so.
local LIGHT_PANEL = 0.5   -- a panel brighter than this is a light theme

local function _isLight(swatch)
    local c = swatch.panel
    return (0.299 * c.r + 0.587 * c.g + 0.114 * c.b) > LIGHT_PANEL
end

local function _themeEntry(meta, name, current)
    local swatch = HDG.StaticData.Schemes:Swatch(name)
    return { value = name, label = meta.labels[name], swatch = swatch,
             current = name == current, needsReload = swatch.nativeButtons }
end

local function _pairRows(rows, entries)
    for i = 1, #entries, 2 do
        rows[#rows + 1] = { kind = "pair", left = entries[i], right = entries[i + 1] }
    end
end

Selectors:Register("config.themeRows", {
    reads = {"account.config.scheme", "session.resolvers.staticData.tick"},
    fn = function(state)
        local meta = HDG.StaticData.Schemes:GetMeta()
        local dark, light = {}, {}
        for _, name in ipairs(meta.order) do
            local entry = _themeEntry(meta, name, state.account.config.scheme)
            local family = _isLight(entry.swatch) and light or dark
            family[#family + 1] = entry
        end
        local rows = { { kind = "family", text = HDG.Locale:Get("CFG_THEMES_DARK") } }
        _pairRows(rows, dark)
        rows[#rows + 1] = { kind = "family", text = HDG.Locale:Get("CFG_THEMES_LIGHT") }
        _pairRows(rows, light)
        return rows
    end,
})
