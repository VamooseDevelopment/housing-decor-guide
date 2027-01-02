-- HDG.Store
-- ============================================================================
-- Single Source of Truth for refactor state. Pure-dispatch architecture (no
-- imperative setters -- everything flows through Dispatch -> reducer).
--
-- State shape:
--   account.* -- persisted to HDG_DB. PersistenceMiddleware writes on every
--                dispatch whose action declares `persists = true` in
--                Core/HDGR_Init's BuildActionMeta.
--   session.* -- transient. Reset on every /reload.
--
-- Pure-dispatch architecture (no imperative setters -- everything flows
-- through Dispatch -> reducer). See HDGR_ARCHITECTURE.md for ADRs.

HDG = HDG or {}

-- ===== State constructors =====================================================

-- Canonical deep copy lives in HDG.TableUtils (cycle-aware, metatable-
-- preserving); the private clone this file carried was a strict subset
-- (hygiene review A'2). TOC loads TableUtils first.
local DeepCopy = HDG.TableUtils.DeepCopy

local function NewConfig()
    return {
        debug              = false,
        mockTSM            = false,   -- debug: mock TSM as the price source (flat 100g)
        -- showMinimapButton: show/hide the LibDBIcon minimap button. Toggled by BOTH
        -- the Settings-panel checkbox and /hdgr minimap; subscriber in
        -- HDGR_MinimapButton forwards to LibDBIcon. (Single flag -- the old separate
        -- showMinimap flag was an oversight; collapsed 2026-06-07.)
        showMinimapButton  = true,
        scheme             = HDG.Constants.DEFAULT_SCHEME,
        -- themeDecorations: a seasonal theme's art over the main window's title bar
        -- (Winter Veil's snow, holly and baubles; Config > Appearance). The art shows
        -- only while that theme is picked; this lets a player keep the colours without it.
        themeDecorations   = true,
        -- winterVeilOffered: the start year of the last Feast of Winter Veil whose
        -- theme offer this profile has answered (0 = never). The offer pops once per
        -- Winter Veil (UI/HDGR_Controller_WinterVeilOffer.lua); a profile setting,
        -- like the theme it offers.
        winterVeilOffered  = 0,
        -- decorPreviewBg: 3D-preview background for the decor browser. "default" =
        -- the dark bgTile backdrop (no atlas); other values are housing-bg atlas names.
        decorPreviewBg     = "default",
        -- UI scale: HDG window only (NOT the global UI scale CVar).
        -- Subscriber in HDGR_Window forwards account.config.scale changes
        -- to MainFrame:SetScale. Range 0.5 -- 1.5 (clamped at write).
        scale              = 1.0,
        -- fontFamily: addon-text font face. "default" = the client's per-locale
        -- STANDARD_TEXT_FONT (glyph-complete everywhere); "arialn" = Arial Narrow
        -- (crisper sub-12px, also carries Cyrillic). Both are glyph-safe on every
        -- locale -- Theme:BuildFontObjects resolves the face, subscriber re-applies live.
        fontFamily         = "default",
        -- Locale follows the same generic CONFIG_SET { key, value } dispatch
        -- pattern as scheme. HDGR_Locale subscribes to invalidation on this
        -- path and forwards to Locale:SetLocale + RefreshMainWindow.
        -- Default sentinel "" means "use GetLocale() at first read"; a
        -- player picking a locale from the Config dropdown stamps a real
        -- value here that survives /reload.
        locale             = "",
        -- Price source preference.
        -- preferredPriceAddon: nil | "TSM" | "Auctionator" | "Direct"
        --   nil  -- fall back chain: TSM > Auctionator > Direct cache > Vendor
        --   "X"  -- force a specific source (with vendor fallback at the end)
        preferredPriceAddon = nil,
        -- Zone Scanner config. Master toggle gates the alert engine entirely;
        -- the sub-flags fan out which surfaces fire on a hit.
        zoneScannerEnabled = true,
        zoneScannerPopup   = false,
        zoneScannerPopupShopping = false,   -- popup for shopping-list items specifically
        zoneScannerChat    = true,
        zoneScannerSound   = false,
        -- Off: the scanner stops matching the shopping list -- its list and
        -- its alerts go by uncollected decor alone (the cart tick on the
        -- scanner's Map All row).
        zoneScannerTrackShopping = true,
        -- tooltipDecorTag: show the HDG catalog line on item tooltips.
        tooltipDecorTag        = true,
        -- catalogTooltip: append HDG's decor-sourcing block to the Housing
        -- catalog hover tooltip (HDG.CatalogTooltip). Surfaced under Helpers.
        catalogTooltip         = true,
        -- bagBadge: mark bag and bank items decor crafting uses (reagents, and items a
        -- vendor takes for a decor recipe) with the HDG logo (Config > Tooltips & Bags).
        bagBadge               = true,
        -- merchantDecorOverlay: mark vendor decor with collected/needed icons (Config > Vendors & Catalog).
        merchantDecorOverlay   = true,
        -- merchantQtyPicker: right-click decor at a vendor -> quantity picker (Config > Vendors & Catalog).
        -- Ships OFF (opt-in): the picker changes right-click behaviour on every vendor decor row.
        merchantQtyPicker      = false,
        -- merchantQtyPickerAutoClose: the picker closes itself once every item is
        -- bought (its own tick box). Off = it stays open on "Close", as it always did.
        merchantQtyPickerAutoClose = false,
        -- merchantVendorSidebar: the shopping-list sidebar beside the vendor window,
        -- shown when a vendor sells something on any list (Config > Vendors & Catalog).
        merchantVendorSidebar  = true,
        -- materialTooltipItemData: render Blizzard's item tooltip above HDG's stock
        -- roster on material rows, which also lets other addons' item-data processors
        -- add their lines there. Ships OFF -- it makes every material hover much
        -- taller, the reason those rows were title-only to begin with.
        materialTooltipItemData = false,
        -- catalogDecorOverlay: red plus on uncollected decor in Blizzard's catalog (Config > Vendors & Catalog).
        catalogDecorOverlay    = true,
        -- autoDepositLumber: on a banker open with Warband Bank access, move all
        -- lumber from bags into the Warband Bank (Config > Lumber). Opt-in default
        -- OFF -- it moves the player's items.
        autoDepositLumber      = false,
        -- hideInCombat: auto-hide all HDG windows on entering combat (restore on exit).
        hideInCombat           = true,
        -- hidePvpDecor: leave PvP decor (Constants.PVP_COST_KEYS) out of the Decor,
        -- Acquire and Zone Scanner lists (Config > Lists & Quest Tracker). Off: everything shows.
        hidePvpDecor           = false,
        -- decorQuestTrackerStyle: "full" | "compact" -- the Quest Tracker's look (Config >
        -- Lists & Quest Tracker, owner 10-30). Compact: the name and count, the step to head for and
        -- its place line, no strip and no buttons; its arrow opens Full.
        decorQuestTrackerStyle = "full",
        -- showCompartment: gate the AddonCompartment click/enter handlers.
        -- NOTE: the TOC AddonCompartmentFunc directive always registers the
        -- icon in Blizzard's compartment drawer; this flag only disables the
        -- click and tooltip handlers. Users who want the icon removed must
        -- use Blizzard's own Edit Mode. Documented limitation.
        showCompartment        = true,
        -- showProfessionButtons: inject "Decor Guide" + "Filter Decor"
        -- buttons into ProfessionsFrame. Subscriber in HDGR_ProfessionButtons.
        showProfessionButtons  = true,
        -- waypointProvider: "auto" | "tomtom" | "blizzard"
        --   "auto"     -> TomTom if loaded, else Blizzard (existing behaviour)
        --   "tomtom"   -> TomTom if available; warns and falls back to Blizzard
        --   "blizzard" -> always Blizzard, TomTom ignored
        waypointProvider       = "auto",
        -- minimapPos: LibDBIcon's own db table (position angle + .hide flag).
        -- Seeded here so MinimapButton hands LibDBIcon a stable, HDG_DB-
        -- persisted table with no lazy `or {}` guard. LibDBIcon writes
        -- .minimapPos on drag and reads .hide on login -- external boundary;
        -- HDG only syncs .hide for visibility (the one write it makes).
        minimapPos             = {},
    }
end

local function NewAccountUI()
    return {
        mainWindowShown = false,
        -- Active tab. Matches a window.views[X] key in LayoutConfig. Persists
        -- across /reload so the user reopens to the same tab. nil falls
        -- back to window.defaultView in MainFrame's PrepareContext stage.
        view            = "decor",
        -- Shopping list widget visibility (parallel slot to mainWindowShown).
        -- Flipped by SHOPPING_WIDGET_TOGGLE; the MainFrame reconciler
        -- subscriber overrides `view` to "shoppingList" when this is true.
        shoppingWidgetShown = false,
        -- Which housing neighborhood the shopping list should send you to when
        -- BOTH sell the same decor. "" = follow this character's faction; the
        -- player's own pick ("alliance"/"horde") persists over it. Both
        -- neighborhoods are shoppable by either faction, so this is travel
        -- convenience -- it reorders vendors, it never hides one.
        shoppingNeighborhood = "",
        -- Height of the shopping window under its title bar: the player drags its bottom
        -- edge (LC.windows.shoppingWindow.resize).
        shoppingListHeight = 650,
        -- The Shopping List window shows the Wishlist rather than the active list. The active
        -- list stays the one that is shopped from.
        shoppingShowsWishlist = false,
        -- Zone Scanner popup visibility (parallel slot to shoppingWidgetShown).
        -- Flipped by ZONE_POPUP_TOGGLE; also set true by HDGR_ZoneAlertEngine
        -- when a zone-entry alert fires AND zoneScannerPopup is true. Persists
        -- across /reload so users who keep it open get it back automatically.
        zonePopupShown = false,
        -- Decor Quests' tracker pop-up (Tools > Quest Tracker, or Track on a decor or a
        -- chain). shown[charKey] persists like zonePopupShown, per character as what it
        -- follows is (owner R2, 10-29); expanded lists the next steps under the strip;
        -- pos = where the player dragged it ({} = the default spot).
        decorQuestTracker = { shown = {}, expanded = false, pos = {} },
        -- Per-tab persistent UI bits. Promoted from session.ui when the
        -- user's expectation is that the setting survives /reload.
        -- Shop by Vendor: the vendor's goods as pictures or a list, and whether the box along
        -- the foot is folded to one line.
        acquisition     = { itemsViewMode = "grid", pickFolded = false },
        -- Recipe Sources: the box along the foot, folded to one line or not.
        recipeSources   = { pickFolded = false },
        -- Decor Quests: likewise.
        decorQuests     = { pickFolded = false },
        -- Reputations: likewise.
        reputations     = { pickFolded = false },
        -- The Optimizer's settings. mode: profit | collection; viewMode: char | account;
        -- optimizeBy: lumberPlusMats (what must still be bought comes off the sale) | lumberOnly;
        -- supplyMode: off | cap (at most supplyCap of one decor) | smooth (each copy sells for
        -- supplyPct % less than the last). fewListed: plan only what enough are listed of.
        optimizer       = {
            mode = "profit", viewMode = "account", optimizeBy = "lumberPlusMats",
            supplyMode = "cap", supplyCap = 5, supplyPct = 7,
            fewListed = true, frugal = false,
        },
        -- The Decor list as names or pictures, and whether "How to get it" is folded to
        -- one line.
        decor           = { listMode = "names", howFolded = false },
        -- Recipes tab persistent filter SETs keyed by display name / profession name.
        -- Empty = "all". Persist across /reload.
        recipes         = {
            expansionFilter  = {},
            -- Profession filter is PER CHARACTER (keyed by charKey -> set). A nil
            -- entry = pristine -> selector defaults to that char's professions.
            professionFilterByChar = {},
            queueFolded      = false,   -- the queue along the foot, to one line
        },
        -- Sidebar nav: collapsed parent groups, keyed by hub view -> true.
        -- Persisted so a collapsed group stays collapsed across /reload.
        nav             = {
            collapsedGroups = {},
        },
        -- Blueprints picker: which of the two list sections ("pasted" | "catalog")
        -- are folded. Sparse set, persisted, like nav.collapsedGroups.
        blueprints      = {
            collapsedSections = {},
            -- Library: leave the game's automatic saves out of the All list. On by
            -- default -- four "Automatic Save" rows buried the owner's own list on
            -- first use; the Backups chip still shows them on request.
            hideBackups = true,
        },
    }
end

-- Per-tab session.ui sub-view shapes. Pre-seeded by NewSessionUI so
-- selectors can read state.session.ui.<view>.<key> directly. Shape is
-- guaranteed; selectors fail loudly on typos (strict reads, ADR-005).

-- Forward-declared; real definition further down (SSoT shared with UI_FILTER_RESET).
local NewDecorFilters

-- Forward-declared; defined alongside the shopping factories further down.
local NewShoppingSessionUI

local function NewDecorSessionUI()
    return {
        searchQuery     = "",
        selectedItemID  = nil,
        -- "decor" or "pets": Pets is a MODE of the decor view (it swaps the list
        -- and the detail pane), not a view of its own, so its selection and its
        -- family filter live in the DECOR bucket too (invariant 16).
        mode            = "decor",
        selectedSpeciesID = nil,
        petTicks        = {},      -- { ["group:value"] = true } (HDG.PetFilters)
        petSort         = "name",  -- Constants.PETS.SORTS; a view setting, so Clear all keeps it
        petMenusOpen    = false,   -- the bar of pet filter menus over the picture
        petShownOn      = nil,     -- what the pet stands on (a PETS.SCENE_DECOR decorID); nil = the floor
        petBesideYou    = false,   -- your character stands beside it
        filters         = NewDecorFilters(),
        -- Which set of filter menus is open over the picture (Constants.DECOR_FILTER_SETS);
        -- nil = none.
        filterSet       = nil,
        -- The picture takes the whole window, the list a strip along its foot.
        fullView        = false,
        -- The note's box is open under the piece's rows.
        noteOpen        = false,
        -- The choice of backgrounds is open over the picture.
        backgroundOpen  = false,
        -- How the list answers the ticks: "all" = a decor has to fit every filter, the
        -- default (owner 2026-12-28, with the large picture); "best" = the closest fits
        -- first (decor.matchingRows). And its sort order (Constants.DECOR_SORTS). View
        -- settings, not filters: Clear all keeps both.
        match           = "all",
        sort            = "name",
        -- { [variantKey] = stored count } the Destroy decor list sorts by once the
        -- player destroys from it (DECOR_PIN_STORED_SORT); nil = sort by live counts.
        pinnedSortCounts = nil,
        -- The selected rows, in the order they were picked: { { itemID, variantKey } }.
        -- selectedItemID / selectedVariantKey are the one the preview and the title
        -- show. pickAnchor is the row a Shift-click measures from.
        picks           = {},
        pickAnchor      = nil,
    }
end

local function NewAcquisitionSessionUI()
    return {
        searchQuery         = "",
        selectedNpcID       = nil,
        selectedItemID      = nil,
        -- The filters (HDG.VendorFilters): the menus' ticks, { ["group:value"] = true }, and
        -- the two with a box of their own. inCurrentZone follows the player from zone to zone.
        ticks               = {},
        uncollected         = false,
        inCurrentZone       = false,
        menusOpen           = false,   -- the bar of filter menus
        noteOpen            = false,   -- the box the vendor's note is written in
    }
end

-- Recipes tab session UI. The profession and expansion ticks are saved, in account.ui.recipes.
local function NewRecipesSessionUI()
    return {
        searchQuery      = "",
        ticks            = {},      -- the other filters' (HDG.CraftFilters)
        canCraft         = false,
        menusOpen        = false,   -- the bar of filter menus
        viewMode         = "all",   -- "all"|"queue"
        groupBy          = "profession",
        collapsed        = {},      -- [group key] = true
        selectedRecipeID = nil,     -- the recipe on the page (= its decor's itemID)
        queuePickID      = nil,     -- in the queue; nil = everything in it
        makeCount        = 1,       -- To make
        openParts        = {},      -- [path] = true: crafted parts opened in the materials box
        byRecipe         = false,   -- the queue's materials under each recipe
        brokenDown       = false,   -- the crafted parts as what they are made of
        undoQueue        = nil,     -- the queue as it was before Clear queue
    }
end

-- What is being crafted, and the profession whose window is open (Modules/HDGR_CraftRunner).
local function NewCraftRun()
    return { profession = "", recipeID = nil, done = 0, total = 0 }
end

-- Warehouse view session state.
local function NewWarehouseSessionUI()
    return {
        mode       = "lumber",   -- "lumber" | "materials": which half shows
        lumberID   = HDG.Constants.LUMBER_DATA[#HDG.Constants.LUMBER_DATA].id,   -- the newest expansion's
        materialID = nil,        -- the material whose page is open
        ticks      = false,      -- the menus' ticks; false until one is touched (HDG.WarehouseFilters)
        search     = "",
        onHand     = false,
        queueNeeds = false,
        collapsed  = {},         -- the list's folded headings, by source
    }
end

-- "Your Data" tab session UI. Holds collapse overrides for the three
-- achievement groups (decor / coupon / lumber). Tri-state per group key
-- "collapse_<group>":
--   absent (nil) -> AUTO: collapse a fully-earned group on first open
--   true         -> user collapsed
--   false        -> user expanded
-- Keys are deliberately ABSENT at seed time so the auto-collapse default
-- applies until the user clicks a group header (UI_SET_TRANSIENT writes
-- session.ui.data.collapse_<group>). data.achievementsData reads this bucket.
local function NewDataSessionUI()
    return {}
end

-- Config tab: the settings section on show (the section list on the left, or a
-- window's settings cog through CONFIG_OPEN_SECTION).
local function NewConfigSessionUI()
    return { section = "appearance" }
end

-- Item name cache. Resolved names are written into `names` by the
-- ITEM_INFO_RESOLVED reducer (which receives entries from
-- ItemNameResolver:Drain). Consumers (selectors / row factories) read via
-- ItemNameResolver:ResolveName which Peeks this cache before re-querying
-- Blizzard -- avoids redundant GetItemInfo calls on the hot path and
-- survives Blizzard cache eviction across long sessions. Species B
-- (state-resident, reducer-written): consumers declare the DATA PATH
-- (session.itemNames.names) in reads -- the batched dispatch invalidates it
-- directly, which is identical in power to the tick this cache used to
-- carry (dissolved 2026-06-11; see TICK_REVALIDATION). The facade contract
-- lives in Resolver:RegisterFacadeReads("ItemNameResolver") below.
local function NewItemNamesSession()
    return {
        names = {},  -- [itemID] = "resolved name"; written by reducer, Peeked by ResolveName
    }
end

-- NPC name cache, the same species as item names: NPCNameResolver:Drain dispatches
-- NPC_NAMES_RESOLVED with the client-language names it got, the reducer writes them
-- here, and ResolveName reads this first. Consumers declare session.npcNames.names
-- (the RegisterFacadeReads contract at the end of this file).
local function NewNpcNamesSession()
    return {
        names = {},  -- [npcID] = name in the client's language
    }
end

-- Price-source session state. PriceSource is a stateful module (external
-- TSM/Auctionator facades + scan progress); its A-side re-pull signal is
-- session.resolvers.prices.tick (Resolver:Register("prices") at this file's
-- EOF) and its B-side data is account.prices.* -- price-consuming selectors
-- declare BOTH. This bucket keeps only the plain session-transient fields.
local function NewPricesSession()
    return {
        -- Live scan progress (transient -- not persisted). Drives the
        -- Config sub-tab's progress strip.
        scanning  = false,
        scanFound = 0,
        scanTotal = 0,
        isAHOpen  = false,   -- the Auction House, which a scan needs
        -- Snapshot of price-addon availability, refreshed on every
        -- MAIN_WINDOW_OPENING by PriceSource:RefreshAddonAvailability.
        -- Selectors read these directly so they stay pure (no _G probes).
        tsmLoaded         = false,
        auctionatorLoaded = false,
    }
end

-- Alts tab session UI. Account Summary always renders;
-- Characters section is a single panel with two pill buttons in the
-- header that toggle which population is shown. `charsPopulation` =
-- "active" (default) or "hidden" -- the latter includes both manually-
-- hidden chars and chars that have never been profession-scanned.
local function NewAltsSessionUI()
    return {
        charsPopulation = "active",   -- "active" (Shown) | "hidden"
        charKey         = "",         -- whose page; "" = All characters
        profession      = nil,        -- the grid's picked cell; nil = the page's own first
        expansion       = nil,        -- nil with a profession = all its expansions
    }
end

-- Mogul tab session UI: the Optimizer and Goblin share one view, and subView says which shows.
local function NewMogulSessionUI()
    return {
        subView   = "goblin",       -- goblin | mogul (the Optimizer); Goblin is the default
        optimizer = {               -- its settings are saved: account.ui.optimizer
            sort         = { profit = { col = "profit", dir = "desc" }, collection = { col = "lumber", dir = "asc" } },   -- by what is planned for: each has columns of its own
            openedItemID = nil,     -- the decor whose box is open
            maker        = nil,     -- the character whose crafts alone are shown
            restOpen     = false,   -- what is not in the plan, under it
        },
        goblin    = {
            ticks          = {},        -- { ["group:value"] = true } (HDG.GoblinFilters)
            search         = "",        -- part of a decor's name
            haveLumber     = false,     -- only crafts whose lumber you hold, on top of what the queue takes
            sortCol        = "profit",  -- an id of GOBLIN_COLUMNS
            sortDir        = "desc",    -- "asc" | "desc"
            expandedItemID = nil,       -- the decor whose box is open
        },
    }
end

-- Styles tab session UI. 14.0 scaffold only seeds the
-- top-level view discriminator + sub-slot scaffolding; per-surface
-- session state (landing filters, curator selectedItems set, smartset
-- draft, etc.) lands as each surface is wired in 14.1-14.6.
local function NewStylesSessionUI()
    return {
        view       = "landing",   -- "landing" | "detail" | "curator" | "smartset" | "import" | "export"
        selectedID = nil,         -- collectionID currently viewed in Detail
        landing    = { filter = "all", search = "" },   -- filter: STYLE_TABS
        detail     = {
            group          = "concept",   -- which of STYLE_TABS the list beside the set holds
            sideSearch     = "",          -- that list's search
            selectedItemID = nil,         -- the piece in the box along the foot
            search         = "",
            part           = nil,         -- index into a Room Concept's subcategories
            uncollected    = false,       -- stays on from set to set
            showLoose      = false,       -- what only shares some of the look
        },
        curator    = {
            sourceMode        = "all",          -- "unassigned" | "all" | "style:<id>" (default: browse everything)
            -- Blizzard category-nav focus (icon rail). nil = "All". Drives the icon
            -- strip + the grid filter (sourceItems) via row.categoryID / subcategoryID.
            focusedCategoryID    = nil,
            focusedSubcategoryID = nil,
            selectedItems     = {},             -- set: [itemID] = true
            selectedCount     = 0,              -- cached count of selectedItems
            selectedTargetID  = nil,            -- highlighted FILE INTO target
            searchQuery       = "",             -- case-insensitive substring filter on the card grid
            tagFilter         = {},             -- set: [tag] = true, the player's own tags every shown decor carries
            recentUndo        = {},             -- LIFO stack of move/copy records
            hoverItemID       = nil,
        },
        -- 14.4 Smart Set Builder draft state. `draft` holds the working
        -- collection record (id, displayName, description). `rules` is a
        -- nested map [axis][tag] = severity ("signature"|"accent"|"clashing").
        -- `activeAxis` drives the middle-column tag list; `activeSeverity`
        -- drives the preview's severity-tab filter. `dirty` flags unsaved
        -- changes so SAVE/CANCEL can no-op the no-edit case.
        smartset   = {
            draftKey       = nil,    -- existing collectionID if editing, nil for new
            draft          = { id = nil, displayName = "", description = "", type = "smartset", descAuto = true },
            activeAxis     = "room", -- current facet axis being edited
            activeSeverity = "all",  -- "all" | "signature" | "accent" | "versatile" | "clashing"
            rules          = {},     -- { [axis] = { [tag] = severity } }
            dirty          = false,
        },
        -- parseSmartSet: a parsed Smart Set code's { rules, tagCount, dropped, description? };
        -- nil for every other parse (Parsers result field smartSet).
        import     = { urlText = "", parseError = nil, previewItems = nil, destination = "style", parseSmartSet = nil },
        export     = { selectedKey = nil, format = "hdg", search = "" },  -- format: "hdg"|"dd2"
    }
end

-- Recipe Sources tab session UI. The tab opens with no filter on (Vamoose, 2026-10-26).
local function NewRecipeSourcesSessionUI()
    return {
        viewMode            = "recipe",      -- "recipe" (By Recipe) | "teacher" (By Teacher)
        searchQuery         = "",
        ticks               = {},            -- { ["group:value"] = true } (HDG.RecipeFilters)
        unlearned           = false,
        inCurrentZone       = false,
        menusOpen           = false,         -- the Filters bar
        collapsed           = {},            -- [groupKey] = true (RS_TOGGLE_GROUP)
        selectedItemID      = nil,           -- By Recipe: the recipe, by what it crafts
        selectedPlaceKey    = nil,           -- the place its map shows; nil = its first
        selectedTeacherKey  = nil,           -- By Teacher
        selectedTeachItemID = nil,           -- the recipe picked among theirs; nil = the first
    }
end

-- Decor Quests tab session UI. The tab opens with no filter on, as Recipe Sources'.
-- picks and openFolds belong to the quests box: the quest the player chose to head for, per
-- ladder (DQ_PICK_STEP; a pick on what the tracker follows is saved with it instead, in
-- account.decorQuests.tracked), and the folded runs of quests they opened (DQ_OPEN_FOLD).
local function NewDecorQuestsSessionUI()
    return {
        viewMode        = "decor",          -- "decor" (By Decor) | "chain" (By Chain) | "zone" (By Zone)
        searchQuery     = "",
        ticks           = {},               -- { ["group:value"] = true } (HDG.QuestFilters)
        todo            = false,
        inCurrentZone   = false,
        menusOpen       = false,            -- the Filters bar
        collapsed       = {},               -- [group key] = true (DQ_TOGGLE_GROUP)
        openFolds       = {},               -- [fold key] = true (DQ_OPEN_FOLD)
        openChapter     = nil,              -- a campaign's chapter, open to its quests: its lineID
        picks           = {},               -- ["d:<decorID>" | "k:<lineID>"] = questID (DQ_PICK_STEP)
        boxTab          = "quests",         -- the quests box: "quests" | "characters"
        selectedDecorID = nil,              -- By Decor
        selectedChain   = nil,              -- By Chain: "L:<lineID>" | "camp:<id>"
        pickedDecorID   = nil,              -- the decor picked among the chain's; nil = the first not collected
        pickedZone      = nil,              -- By Zone: the zone's uiMapID; nil = the player's
        zoneQuest       = nil,              -- the quest picked there; nil = the nearest still to pick up
        zoneDecorID     = nil,              -- the decor picked there; nil = the one its quest is nearest to
        stand           = {},               -- where the player stood when last asked (DQ_STAND): [uiMapID] = { x, y }
    }
end

-- Reputations tab session UI (Acquire > Reputations). Written by HDGR_Actions_Reputations;
-- the search, the grouping and the open menus through UI_SET_TRANSIENT.
local function NewReputationsSessionUI()
    return {
        searchQuery    = "",
        ticks          = {},      -- { ["zone:Suramar"] = true } (HDG.RepFilters)
        canBuy         = false,
        needRep        = false,
        myFaction      = false,
        groupBy        = HDG.Constants.REP_GROUPS[1],
        collapsed      = {},      -- { ["<grouping>:<group>"] = true }
        menusOpen      = false,
        selected       = nil,     -- rep key: "f:<factionID>", or "n:<factionName>" for a gate with no factionID
        selectedRow    = nil,     -- the list row it was picked from: By zone it has several
        selectedItem   = nil,     -- of what it sells: "d:" / "r:" .. itemID; nil = the first worth showing
        selectedVendor = nil,     -- of who sells that; nil = the first of this character's side
    }
end

-- HouseEditor companion session UI. Standalone window (launcher click while HouseEditor open).
local function NewCompanionSessionUI()
    return {
        windowShown      = false,    -- launcher click toggles this
        mode             = "catalog", -- "catalog"|"styles"|"rooms"|"snapshots"|"themes"|"collections"|"recent"; opens on Catalog (owner 11-08)
        search           = "",
        selectedItemID   = nil,      -- the list shown in the grid (varies by mode)
        pickerOpen       = false,    -- the list picker is open over the grid
        lastPick         = {},       -- [mode] = the list last picked there; a mode reopens on it
    }
end

-- Companion account UI: window position persists across sessions. Default
-- nil means "use HouseEditorFrame anchor"; the user dragging the window
-- records position via COMPANION_SET_POSITION.
local function NewCompanionAccountUI()
    return {
        window   = { x = nil, y = nil },   -- nil = default-anchor; numeric = user-positioned
        launcher = { x = nil, y = nil },   -- in-editor launcher button position (nil = default top-left)
        -- Your Styles sidebar group folds. Sparse: present = FOLDED, so a group
        -- the user has never touched is open -- a picker has to show everything
        -- until the user says otherwise. Deliberately NOT Browse's set (which is
        -- present = OPEN): the two lists fold independently.
        collapsedGroups = {},   -- [groupKey] = true; keys "loose" | "cat:<n>" | "smartsets"
        -- Cost-badge toggle (header budget button). Account-wide so a player's
        -- choice survives /reload, logout and switching characters.
        showCost = true,
        -- Owned only (the rail checkbox under Recent): the grid shows only decor
        -- you own. Account-wide, as the cost toggle.
        ownedOnly = false,
        -- Grid tile size (a Constants.COMPANION.TILE_PX key) and columns, set by
        -- the steppers beside the search box. New players start at L x 4.
        tileSize = "L",
        columns  = 4,
    }
end

-- HouseTab session UI. Picker drawer + design-mode editor are transient.
local function NewHouseTabSessionUI()
    return {
        pickerOpen = false,
        designMode = false,
    }
end

-- HouseTab account-side persistence: per-widget customizations.
local function NewHouseTabAccountUI()
    return {
        enabled         = {},   -- [widgetID] = bool (nil = use default)
        order           = {},   -- [widgetID] = number (nil = use default)
        width           = {},   -- [widgetID] = "third"|"twoThirds"|"full"
        layoutOverrides = {},   -- [widgetID] = { height = N } per-widget size overrides
    }
end

-- HouseTab live snapshot session slot. Aggregator dispatches HOUSE_SNAPSHOT_
-- UPDATED with the precomputed snapshot table. snapshotChangeSeq bumps on every
-- dispatch; selectors derived from the snapshot declare reads = {
-- "session.house.snapshotChangeSeq" } to invalidate together.
--
-- ownedHouses: { [houseGUID] = { name, faction, level, favor, maxLevel,
-- thresholds } }. Populated by HousingObserver via HOUSE_LIST_UPDATED
-- (identity fields) + HOUSE_LEVEL_UPDATED (level/favor/thresholds).
-- Reducer preserves level/favor across re-fires of the house-list event.
local function NewHouseSession()
    return {
        snapshot               = {},   -- empty until first aggregator run
        snapshotChangeSeq           = 0,
        ownedHouses            = {},   -- keyed by houseGUID
        activeNeighborhoodGUID = nil,  -- WOWGUID from C_NeighborhoodInitiative.GetActiveNeighborhood
        -- rewardsByLevel[level] = { rewards = {...} } -- per-level reward
        -- cache populated by RECEIVED_HOUSE_LEVEL_REWARDS via
        -- HOUSE_REWARDS_RECEIVED dispatch. Aggregator reads this to
        -- build the nextRewards snapshot field.
        rewardsByLevel         = {},
        -- Live decor budget from PROJECTS_HOUSE_TICK: spend + count, and for the
        -- companion's where-you-are chip the live max and whether you're inside
        -- (the game answers the budget for where you stand). Projects' caps stay
        -- reward-derived; see HousingObserver:_PushHouseTick for the max caveat.
        budget                 = { decorSpent = 0, decorCount = 0, decorMax = 0, inside = false },
        numFloors              = 0,
        editorActive           = false,
        -- Live room catalog snapshotted by HousingCatalogObserver on HOUSING_STORAGE_UPDATED.
        -- byShapeID[shapeID] = entry; entries = full list.
        -- entry = { recordID, shapeID, name, iconAtlas, iconTexture, placementCost,
        --           numStored, numPlaced, quantity, owned, isAllowedIndoors,
        --           isAllowedOutdoors, isPrefab, quality }.
        roomCatalog            = { changeSeq = 0, byShapeID = {}, entries = {} },
        -- Blizzard category/subcategory nav tree (CATALOG_CATEGORY_TREE_UPDATED),
        -- snapshotted from C_HousingCatalog by HousingCatalogObserver. Shared by the
        -- Style Curator + Projects decor picker. iconBase = atlas with Blizzard's baked
        -- state suffix stripped (selectors append _active/_inactive/_active-parent).
        -- byID[catID]       = { id, name, iconBase, orderIndex, subcategoryIDs, anyStoredEntries }
        -- subcatByID[subID] = { id, name, iconBase, orderIndex, parentCategoryID, anyStoredEntries }
        -- rootIDs = top-level catIDs ordered by orderIndex; selectors filter storedOnly.
        categoryTree           = { changeSeq = 0, byID = {}, subcatByID = {}, rootIDs = {} },
    }
end

-- Zone Scanner session UI -- expand-per-vendor, search text, show-collected
-- toggle, all transient (don't survive /reload by design; the popup itself
-- and the master config flags ARE persistent in account.config / account.ui).
local function NewZoneScannerSessionUI()
    return {
        expanded       = {},      -- [npcID] = true when expanded; absent = collapsed
        searchQuery    = "",
        showCollected  = false,
    }
end

local function NewProjectsSessionUI()
    -- Transient nav for the Projects tab (reset to landing on /reload, per decision).
    return {
        activeView      = "landing",   -- "landing" | "architect"
        selectedFloor   = 1,
        canvasMode      = "plan",      -- "plan" (top-down floor) | "section" (isometric whole-house)
        selectedRoomID  = nil,
        -- Layouts tab: the version whose floors the preview/detail show (NOT the
        -- Architect's activeVersionID -- the Layouts preview is independent of editing).
        layoutSelectedVersionID = nil,
        -- (activeMode removed with the Reflect/Plan reshape -- the canvas always renders
        -- the active version; arrangement is by drag / Auto-fill, not a mode toggle.)
        -- Decor picker: crate being added to + search/selection.
        pickerCrateID        = nil,    -- non-nil while the picker is open (the target local set)
        pickerSearch         = "",     -- catalog name filter
        pickerSource         = "all",  -- "all" | "style:<collID>" | "shop:<listID>" (the source axis)
        pickerReturn         = "projectsArchitect",  -- view the picker's Back returns to
        furnCollapsed        = {},     -- [setID] = true -> folded in the room detail (session-only)
        landingRoomID        = nil,    -- landing Rooms-box selection (drives its action rail)
        landingSetID         = nil,    -- landing Sets-box selection (drives its action rail)
        pickerSelectedItemID = nil,    -- drives the modelPreview right pane (hover-driven)
        -- Blizzard category-nav focus (vertical rail in the decor picker). nil = "All".
        focusedCategoryID    = nil,
        focusedSubcategoryID = nil,
        -- Help workspace (the workflow cycle diagram): selected stage + the
        -- view the Back button returns to (Help! opens from landing AND architect).
        helpStage            = 1,
        helpReturn           = "projectsLanding",
    }
end

local function NewRemovalistSessionUI()
    -- Transient for the Removalist plot-move planner (its OWN per-view bucket --
    -- deliberately NOT under session.ui.projects). faction toggle + plot selection.
    return {
        faction      = "alliance",   -- "alliance" | "horde"
        sourcePlot   = nil,          -- selected source plot number (Phase 3)
        targetPlot   = nil,          -- selected target plot number (Phase 3)
        letterFilter = nil,          -- nil = all; "A"|"B"|"C"|"D" filters the plot list
    }
end

-- Blueprints tab (12.1). Server-derived except selection/target pointers; none
-- of this persists. account.blueprints.labels (EnsureStateShape) is the only
-- persisted blueprint state. manifests[code] = {status, reasonCode?, requestedAt?, raw?}.
local function NewBlueprintsSession()
    return {
        -- false at mint on ALL builds (keeps golden-state build-independent);
        -- BlueprintObserver dispatches BLUEPRINT_AVAILABLE_SET(true) at enable on 12.1.
        available       = false,
        -- used/max is the 50-slot catalog budget. An import's automatic save
        -- lands in a separate "Backups" group that does NOT spend a catalog
        -- slot, so it needs its own pair. All four arrive from
        -- COLLECTION_RECEIVED, which replaces this table wholesale -- the
        -- observer has to send all four or the backup pair reads nil.
        slots           = { used = 0, max = 0 },
        groups          = {},                      -- HousingBlueprintInfo rows, grouped
        manifests       = {},                      -- [shareCode] = { status, reasonCode?, requestedAt?, raw? }
        selectedCode    = nil,
        targetHouseGUID = nil,                     -- nil = server defaults to current house
        pendingNow      = 0,                       -- last BLUEPRINT_PENDING_TICK now (elapsed compose)
    }
end

local function NewBlueprintsSessionUI()
    -- exportNeighborhood: which neighborhood the COPIED requirements list names
    -- its vendors for. "" = follow the shopping preference, which is only the
    -- opening position; the copy window's own switch moves it from there.
    --
    -- SESSION, not account, and it deliberately does not write back to the
    -- shopping preference. Choosing who a shared list is written for is a
    -- decision about that export, and it must not quietly change where your own
    -- shopping list sends you.
    --
    -- Library mode (design 2026-09-11, D5-D7): the sub-view, the filter text,
    -- the source chip and the table sort are all session-only; a reload lands
    -- on the picker. subView / libraryQuery / libraryChip are written by
    -- UI_SET_TRANSIENT; the sort has its own action because a header click
    -- flips or resets, which is reducer logic.
    --
    -- librarySelectedKey: the ENTRY key of the Library row last clicked (nil =
    -- resolve the detail strip by code alone). The selected CODE is shared with
    -- the picker, but one code can render two Library rows -- an own blueprint
    -- pasted back in -- and only the clicked row's source says whether "remove"
    -- means Forget or Delete.
    return { missingOnly = false, collapsedGroups = {}, pasteError = false,
             exportNeighborhood = "",
             -- Compare CSV (Library): the share codes ticked for comparison, and
             -- whether a compare is waiting on contents it had to ask for.
             compareTicks = {}, compareWaiting = false,
             subView = "inspect", libraryQuery = "", libraryChip = "all",
             librarySortCol = "date", librarySortDir = "desc",
             librarySelectedKey = nil }
end

local function NewSessionUI()
    return {
        decor        = NewDecorSessionUI(),
        acquisition  = NewAcquisitionSessionUI(),
        recipes      = NewRecipesSessionUI(),
        warehouse    = NewWarehouseSessionUI(),
        alts         = NewAltsSessionUI(),
        mogul        = NewMogulSessionUI(),
        styles       = NewStylesSessionUI(),
        recipeSources = NewRecipeSourcesSessionUI(),
        decorQuests  = NewDecorQuestsSessionUI(),
        reputations  = NewReputationsSessionUI(),
        companion    = NewCompanionSessionUI(),
        houseTab     = NewHouseTabSessionUI(),
        shoppingList = NewShoppingSessionUI(),
        zoneScanner  = NewZoneScannerSessionUI(),
        projects     = NewProjectsSessionUI(),
        removalist   = NewRemovalistSessionUI(),    -- Removalist plot-move planner
        data         = NewDataSessionUI(),         -- Your Data tab: achievement-group collapse
        blueprints   = NewBlueprintsSessionUI(),    -- Blueprints tab transients (12.1)
        config       = NewConfigSessionUI(),        -- Tools > Config: the settings section on show
        titleSearch  = { query = "", isOpen = false, pick = "", isHelpShown = false },   -- the title bar's search; pick = the lit row's key, "" = the first
    }
end

-- Zone state: current mapID (stamped by ZONE_CHANGED; 0 = not yet probed).
-- Lives at session.zone, not session.ui.*, as it's the canonical player-location fact.
-- currentZoneName is the best map's OWN name, which can be a sub-map (an indoor or
-- micro map); zoneLevelName is the zone that map sits in -- what the Zone Scanner names.
local function NewZoneState()
    return { currentMapID = 0, currentZoneName = "", zoneLevelName = "" }
end

-- Lumber Tracker state layout:
-- account.lumber.{config, sessions} (persistent); session.lumber.{activeFarmingID, blips, tick} (transient).
--
-- account.lumber.config: user prefs + drag position (survives /reload).
-- account.lumber.sessions: { [charKey] = { [lumberID] = { startedAt, startCount,
--   lastHarvestAt, finalizedAt? } } } -- finalizedAt set on LUMBER_SESSION_END.
-- session.lumber.activeFarmingID: current lumberID; nil = idle.
-- session.lumber.blips: recent gather events; GC-swept by LUMBER_BLIP_GC.
-- session.lumber.tick: species-E CLOCK (TICK_REVALIDATION) -- bumped by the
-- 1s LUMBER_TICK heartbeat while farming and on blip appends so elapsed/rate
-- displays re-render. A render heartbeat, NOT a change signal: it stays a
-- plain tick, outside the resolver registry, and is the sanctioned narrow
-- exception to the no-UI-timers rule (data-display clock, not a state transition).
local function NewLumberConfig()
    return {
        windowVisible    = false,            -- LUMBER_WINDOW_TOGGLE writes
        position         = { x = 100, y = -150 },  -- TOPLEFT offset
        radarCollapsed   = false,            -- header chevron writes
        listCollapsed    = false,            -- session-only mode: header list-toggle writes (effective only while farming)
        radarScale       = 1.0,              -- the radar's zoom; nothing in the interface changes it
        autoShowOnHarvest = true,            -- opt-out; suppressed for current
                                              -- session when user closes window
        lumberGoal       = "decor",          -- row denominator: "decor" = all uncollected-decor need (default); "queue" = queued-craft need
    }
end

local function NewLumberSession()
    return {
        activeFarmingID = nil,   -- lumberID currently being farmed
        blips           = {},    -- recent gather events (ring buffer)
        tick            = 0,     -- species-E clock; see comment above
        -- GetTime() at the last session start, harvest or heartbeat, stamped by the
        -- observer: blip ages and the session's duration read it, so the selectors
        -- stay pure. nil until the first session start; nothing reads it before.
        now             = nil,
    }
end

-- placedDecor: live map keyed by decorGUID (only stable handle Blizzard exposes).
-- currentArea: area segment of the most recent CUSTOMIZATION_CHANGED burst. An
-- AREA is indoors vs outdoors, NOT a single room -- all interior rooms share one.
-- The Placed list scopes to it, matching Blizzard's own panel (GetAllPlacedDecor
-- is itself area-scoped).
local function NewStylesSession()
    return { changeSeq = 0, placedDecor = {}, currentArea = nil }
end

-- Session log: ring buffer (per ADR-013). dispatchCap sub-caps the "dispatch"
-- tag so user-tagged history isn't drowned by the dispatch firehose.
local function NewSessionLog()
    return {
        entries      = {},
        nextID       = 0,
        cap          = 200,
        dispatchCap  = 50,
        tabFilter    = { tag = "all", level = "all", autoScroll = true },
        activeTraces = {},
    }
end

local function NewSessionCatalog()
    return {
        status          = "idle",   -- "idle" | "loading" | "ready"
        loadedAt        = 0,        -- epoch of last completed load
        itemCount       = 0,
        vendorCount     = 0,
        refreshPending  = false,    -- true after a catalog/storage event; clears on next tab open
    }
end

-- Vendor buying (spec HDGR_VENDOR_BUYING_SPEC.md): MERCHANT_SHOW..CLOSED window.
-- byItemID is the scanned merchant stock; buying carries the paced-queue progress.
local function NewSessionMerchant()
    return {
        open     = false,
        -- [itemID] = { index, name, icon, numAvailable, isPurchasable, costs }.
        -- costs = { {kind, key, amount, id?, name?, icon?}, ... } -- see
        -- HDGR_MerchantWallet.lua; an EMPTY costs list is a price that could not
        -- be read (slot still streaming in), and nothing buys it.
        byItemID = {},
        -- [walletKey] = balance: gold (copper) plus each currency and payment item
        -- the open vendor charges. MerchantObserver keeps it fresh so the
        -- selectors stay pure.
        wallet   = {},
        buying   = nil,   -- { total, done } while HDGR_BuyQueue runs; nil otherwise
        bought   = nil,   -- { count, spend }: what the last Buy All here bought, until something else is done
        -- The vendor sidebar's title-bar X: hidden for the rest of this visit.
        sidebarDismissed = false,
    }
end

-- identity: canonical player tuple. Stamped once by SESSION_IDENTITY_SET.
-- Stable for the session; selectors read these instead of calling UnitName/etc.
-- Empty defaults allow strict reads during the brief boot window (per ADR-005).
local function NewIdentitySession()
    return {
        charKey      = "",
        name         = "",
        realm        = "",
        class        = "",     -- localized class name (e.g. "Warrior")
        classFile    = "",     -- enUS class token (e.g. "WARRIOR")
        factionGroup = "",     -- "A" / "H" / "N" -- matches HDGR_VendorDB row[6]
        raceID       = 0,      -- UnitRace's raceID; 0 = not stamped yet
        classID      = 0,      -- UnitClass's classID; 0 = not stamped yet
    }
end

local function NewDefaultSession()
    return {
        ui             = NewSessionUI(),
        combat         = { inLockdown = false, queued = {} },
        log            = NewSessionLog(),
        -- Facade-poll re-pull signals, one slot per registered resolver
        -- (species A + D; see Core/HDGR_Resolvers.lua + the Resolvers
        -- section at the end of this file).
        resolvers      = HDG.Resolver:MintSlots(),
        itemNames      = NewItemNamesSession(),
        npcNames       = NewNpcNamesSession(),
        prices         = NewPricesSession(),
        styles         = NewStylesSession(),
        zone           = NewZoneState(),
        catalog        = NewSessionCatalog(),
        merchant       = NewSessionMerchant(),
        destroying     = nil,   -- { total, done, name, waiting } while HDGR_DestroyQueue runs; nil otherwise
        lumber         = NewLumberSession(),
        identity       = NewIdentitySession(),
        -- Today's holidays, stamped by HolidayObserver (HOLIDAY_SET). winterVeil =
        -- the start year of the Feast of Winter Veil on now, 0 while it is off.
        holiday        = { winterVeil = 0 },
        daily          = { bestowed = nil, orcQuote = nil },  -- seeded here; EnsureSession no longer needs or-guard
        house          = NewHouseSession(),  -- seeded here; EnsureSession no longer needs or-guard
        -- Furnishings (v7): reducer-minted ID echoes (controllers read the id
        -- of what they just created) + derived reverse indexes (rebuilt on
        -- hydrate, maintained by the FURN_*/LAYOUT_* reducer cases).
        furn           = { lastSetID = nil, lastRoomID = nil, changeSeq = 0 },
        furnIndex      = { setRooms = {}, roomLayouts = {} },  -- [setID]={[roomID]=true} / [roomID]={[layoutID]=true}
        blueprints     = NewBlueprintsSession(),  -- Blueprints tab server-derived slice (12.1)
    }
end

-- account.prices: persistent AH price cache. directCache survives /reload;
-- ownedAuctions cached on AH open so Goblin can mark "already listed" offline.
local function NewPrices()
    return {
        directCache     = {},   -- [itemID] = copper (0 = scanned, not listed)
        directQtyCache  = {},   -- [itemID] = units currently listed (0 = scanned, none listed; nil = unscanned)
        directCacheTime = nil,  -- unix ts of last full scan
        ownedAuctions   = {},   -- [itemID] = { qty, buyout } from C_AuctionHouse
    }
end

-- account.collection: reconciler-owned ownership cache (per ADR-012).
-- Selectors depend on individual sub-paths to avoid full-bucket invalidation.
local function NewCollection()
    return {
        ownedDecorIDs         = {},   -- [decorID] = true (ownership set; persisted SavedVariables warm-start seam)
    }
end

-- Favorites: keyed by itemID (stable across catalog rebuilds; decorIDs are not).
local function NewFavorites()
    return {}   -- [itemID] = true
end

-- The player's own tags (My Tags). A tag exists while a decor carries it: there is
-- no list of tags beside this one.
local function NewMyTags()
    return {}   -- [itemID] = { [tag] = true }
end

-- User notes per item. Keyed by itemID; LRU-pruned at 500 in NOTE_SET reducer.
local function NewUserNotes()
    return {}   -- [itemID] = { text = string, ts = number }
end

-- The Wishlist: decor saved for later. Apart from the shopping lists, so nothing that reads the
-- active list (the zone popup, buying, "+ Shopping list") ever meets it.
local function NewWishlist()
    return {}   -- [itemID] = when it was added
end

-- Multi-list shopping system. shoppingListSeq is monotonic -> collision-free IDs ("L1","L2",...).
-- EnsureShopping reseeds past existing IDs so creates can't collide with deleted slots.
local function NewVendorShoppingLists()
    return {}   -- [listID] = { name, items = {{itemID, npcID?, qty, addedAt}, ...}, meta, createdAt }
end

local function NewActiveShoppingListId()
    return ""   -- "" = no list active (first CREATE auto-activates)
end

local function NewShoppingListSeq()
    return 0    -- counter -- IDs are "L" .. (++seq)
end

-- The Shopping List window's session-only UI bucket: the boxes the player opened (true) or
-- folded (false). One with no entry stands as shopping.tripRows opens it, by where you are.
-- Per-session: cleared on /reload by design; remembering which zones are
-- expanded across sessions has no value -- users open the list, glance,
-- close. Forward-declared above (above NewSessionUI which composes this in).
NewShoppingSessionUI = function()
    return {
        expanded = {},   -- [box key] = true | false
    }
end

-- Vendor notes. Keyed by npcID; LRU-pruned at 100 in VENDOR_NOTE_SET reducer.
local function NewVendorNotes()
    return {}   -- [npcID] = { text = string, ts = number }
end

-- Crafting queue + history. Queue rows persist via SavedVariables; history is a ring buffer
-- (cap = HDG.Constants.CRAFT_HISTORY_CAP). sessionKey disambiguates cross-reload entries.
--
-- Shape:
--   queue   = { [1..n] = { recipeID, itemID, requested, remaining,
--                          source = "tradeskill"|"manual",
--                          ts, sessionKey } }
--   history = { entries = { { id, recipeID, itemID, qty, ts } },
--               nextID  = 0 }
local function NewCraft()
    return {
        queue   = {},
        history = { entries = {}, nextID = 0 },
    }
end

-- Per-character roster. Empty until the first scan dispatches a
-- CHARACTER_PROFESSION_UPDATED. Schema for each entry (keyed by charKey =
-- "Name-Realm"):
--   { name, realm, class, classFile, hidden, lastSeen,
--     essenceStock = { bag, bank },   -- Essence of Lumber snapshot (soulbound; no warband)
--     reagentStock = { bag = {[itemID]=n}, bank = {[itemID]=n}, bagAt, bankAt },
--                                     -- decor reagents; sparse, nonzero only.
--                                     -- NO warband slot: shared stash, counted
--                                     -- once live rather than per character.
--                                     -- bagAt/bankAt are separate because bank
--                                     -- counts only refresh once a bank opens.
--     professions = { [profName] = {          -- keyed by LOCALIZED name (back-compat)
--         professionID = <TradeSkillLineID>,  -- stable, locale-invariant join key
--         skillLines   = { [expName] = { current, max } },
--         knownRecipes = { [recipeID] = true },
--     } } }
local function NewCharacters()
    return {}
end

-- Decor Quests, account side. Quests are per character, so both maps are keyed by charKey.
--   tracked[charKey] = { key, rows, picks }  what the tracker follows: "d:<decorID>" (a
--       decor), "k:<lineID>" (a campaign chapter) or "camp:<id>" (a campaign: it follows the
--       chapter the player is on); rows = the decor it covers, as the catalog rows' fields
--       the models read plus a vendor (the tracker builds from these, the catalog loading
--       only with the main window); and the quest it heads for on each ladder it has shown,
--       picks["d:<decorID>" | "k:<lineID>"] = questID. Saved, so a /reload keeps the tracker on
--       its step; only the player, or a turn-in of that step, moves it (ruling 10-26).
--   alts[charKey] = { name, classFile, at, progress }  what the last scan on that
--       character read (DQ_ALT_SCANNED): progress packs " decorID=d" per decor it finished,
--       " decorID=done/steps" per decor it has started and " decorID=x" per decor it can't
--       take, space-bounded so one match finds a decor; at = when (time()).
local function NewDecorQuestsAccount()
    return { tracked = {}, alts = {} }
end

-- Defaults for session.ui.decor.filters. Single source of truth referenced
-- by NewDecorSessionUI (above; forward-declared so NewDecorSessionUI's
-- body can call it), by UI_FILTER_RESET (atomic write), and by
-- ensureDecorFilters (lazy init inside reducer cases).
NewDecorFilters = function()
    return {
        -- { ["group:value"] = true }: the ticks of the filter menus
        -- (Core/HDGR_DecorFilters.lua). Empty = nothing filtered.
        ticks            = {},
        onlyStored       = false,
    }
end

-- A house VERSION: one design variant (the CURRENT version mirrors reality; what-if
-- versions branch from it). Rooms live HERE (house -> version -> room), keyed by stable
-- roomID; `cell` is a per-room attribute so dragging updates `.cell` while the id (and
-- its crate FK) survive. See docs/HDGR_PROJECTS_PIVOT.md "Layouts = house VERSIONS".
local function NewVersion(houseID, name, createdAt)
    return {
        houseID   = houseID,
        name      = name or "Live",
        createdAt = createdAt,
        basedOn   = nil,       -- parent versionID when branched (what-if); nil for the live version
        numFloors = nil,       -- what-if floor override (1..3); nil = derive from rooms or session
        rooms     = {},        -- [roomID] = RoomRecord { cell = { x, y, rotation, locked }, shape, ... }
    }
end

-- Monotonic version-ID minting. The counter lives in state (account.projects.versionSeq),
-- so the reducer stays a pure function of (state, action): deterministic, collision-free,
-- replayable -- unlike the old random namespacedID("version") which made the reducer
-- non-deterministic. `or 0` is the one legitimate read: a boundary for saved accounts
-- created before the counter existed.
local function _nextVersionID(p)
    p.versionSeq = (p.versionSeq or 0) + 1   -- exception(boundary): pre-counter saved accounts have no versionSeq
    return "version:" .. p.versionSeq
end

-- Resolve (lazily minting on first sight) a house's CURRENT version; returns its
-- versionID. The capture path + the 1->2 migration both funnel reality into the
-- current version. Mints house.currentVersionID/activeVersionID + the version record
-- the first time a never-seen house needs one.
local function _ensureHouseVersion(p, houseID, createdAt)
    local house = p.houses[houseID]
    if not house then house = {}; p.houses[houseID] = house end
    if not house.currentVersionID then
        local vid = _nextVersionID(p)
        house.currentVersionID = vid
        house.activeVersionID  = house.activeVersionID or vid
        p.versions[vid] = NewVersion(houseID, "Live", createdAt)
    end
    return house.currentVersionID
end

local function NewProjectsState()
    -- Persisted house topology (account-shared). v7: layouts hold placements;
    -- persistent rooms live in account.rooms, furnishing sets in
    -- account.furnishingSets (Core/HDGR_StoreFurnishings.lua).
    return {
        schemaVersion = 2,
        versionSeq  = 0,    -- monotonic layout-ID counter (reducer-pure, collision-free minting)
        houseFocusSeq = 0,  -- monotonic focus counter: the house with the highest house.focusSeq is the one the Architect shows
        houses      = {},   -- [houseID]   = { name, plotID, neighborhoodName, lastCapturedAt, currentVersionID, activeVersionID, focusSeq }
        layouts     = {},   -- [layoutID]  = { houseID, name, createdAt, basedOn, slotSeq, placements = { [slot:N] = { floor, x, y, rotation, floors?, shape?, capturedID?, capturedName? } } }
        -- (connectivity is DERIVED from cell-adjacency at render -- not stored)
    }
end

-- ===== Recent Activity (HDG parity) =========================================
-- Persisted per-house edit-session history. Keyed by the STABLE faction house
-- id (makeHouseID) -- NOT the process-scoped C_Housing houseGUID, which changes
-- across reloads. Shape:
--   recentActivity = {
--     lastHouseKey = "house:alliance",        -- house the Recent tab shows
--     houses = { [houseKey] = {
--       sessionOrder = { sid, ... },          -- newest-first
--       sessions = { [sid] = {
--         sessionID, startedAt, endedAt?,     -- endedAt nil => active ("Now")
--         eventCount,                         -- total placed+removed events
--         events = { [itemID] = { itemID, placed, removed, lastTs } },
--       } },
--     } },
--   }
local function NewRecentActivity()
    return { houses = {}, lastHouseKey = nil }
end

-- Patch-vintage tracking: snapshot = every itemID ever seen in the live
-- catalog (account-wide, persisted); newIds = the batch that appeared under
-- the current client build -- drives the decor browser's "New in <patch>"
-- chip. First-ever sweep seeds the snapshot silently (no batch), so existing
-- collections don't read as 100% new on install.
local function NewCatalogVintage()
    return { snapshot = {}, snapshotBuild = 0, newIds = {}, newBuild = 0, newBuildLabel = "" }
end

local function NewDefaultState()
    return {
        account = {
            schemaVersion        = HDG.Constants.SCHEMA_VERSION,
            config               = NewConfig(),
            ui                   = NewAccountUI(),
            collection           = NewCollection(),
            catalogVintage       = NewCatalogVintage(),
            favorites            = NewFavorites(),   -- G2
            wishlist             = NewWishlist(),
            myTags               = NewMyTags(),
            userNotes            = NewUserNotes(),    -- G3
            vendorNotes          = NewVendorNotes(),
            craft                = NewCraft(),        -- queue + history
            characters           = NewCharacters(),   -- alts roster
            decorQuests          = NewDecorQuestsAccount(),   -- Decor Quests: tracked target + alt scans
            prices               = NewPrices(),       -- price cache
            collections          = {},                -- Styles / Snapshots / Shopping / etc., keyed by "<type>:<id>" (crates retired in v7)
            collectionSeq        = 0,                 -- monotonic counter -> collision-free smartset ids + "<Char> Style N" labels
            styleCategories      = {},                -- [categoryID] = { id, seq, name, createdAt } -- My Styles groupings (spec 2.1)
            styleCategorySeq     = 0,                 -- monotonic counter -> "cat:<n>" ids; never name-derived, never random
            -- Furnishings model (v7, docs/crate-redesign/10-FINAL-MODEL.md):
            -- free-standing quantified sets + persistent rooms; layouts hold placements.
            furnishingSets       = {},                -- [setID "set:N"] = { id, name, items = {{id,count},...}, isLocal, ownerRoom, createdAt }
            furnishingSetSeq     = 0,                 -- monotonic set-ID counter
            rooms                = {},                -- [roomID "room:N"] = { id, name, shape, furnishingSetIDs = {...}, legacyID?, createdAt }
            roomSeq              = 0,                 -- monotonic room-ID counter
            projects             = NewProjectsState(),
            questCompletions      = {},                -- account-wide quest completions: [questID] = { name, class } (first char to record wins; QUEST_COMPLETION_RECORDED)
                vendorShoppingLists  = NewVendorShoppingLists(),
            activeShoppingListId = NewActiveShoppingListId(),
            shoppingListSeq      = NewShoppingListSeq(),
            lumber               = { config = NewLumberConfig(), sessions = {}, history = { entries = {}, nextID = 0 } },
            -- Recent Activity: persisted per-house edit-session history (HDG parity).
            recentActivity       = NewRecentActivity(),
            -- Last-known decor storage {owned,exempt,max}; overwritten by HOUSE_CAPACITY_CACHED
            -- on each snapshot, read as the buy-picker fallback. false = never captured.
            houseCapacityCache   = false,
        },
        session = NewDefaultSession(),
    }
end

-- ===== Shape ensurance ========================================================

local function EnsureConfig(account)
    local defaults = NewConfig()
    account.config = account.config or {}
    for key, value in pairs(defaults) do
        if account.config[key] == nil then account.config[key] = value end
    end
end

local function EnsureUI(account)
    local defaults = NewAccountUI()
    account.ui = account.ui or {}
    for key, value in pairs(defaults) do
        if account.ui[key] == nil then account.ui[key] = DeepCopy(value) end
    end
    -- Recipe Sources replaced the Trainers tab (By Teacher carries its trainers), so
    -- a save left on Trainers reopens there rather than on the default tab.
    if account.ui.view == "trainers" then account.ui.view = "recipeSources" end   -- exception(boundary): SV migration -- a tab saved before Trainers was retired
    if account.ui.acquisition.pickFolded == nil then account.ui.acquisition.pickFolded = false end   -- exception(boundary): SV migration -- a save from before the vendor screen had its box
    account.ui.styles = nil   -- exception(boundary): SV migration -- the folds of the old Browse list
    if account.ui.view == "menagerie" then account.ui.view = "decor" end   -- exception(boundary): SV migration -- a tab saved while House had a Pets page of its own
end

local function EnsureCollection(account)
    local defaults = NewCollection()
    account.collection = account.collection or {}
    for key, value in pairs(defaults) do
        if account.collection[key] == nil then account.collection[key] = DeepCopy(value) end
    end
    -- SV migration: nil out legacy catalog mirrors (now owned by observer).
    local col = account.collection
    col.decorCatalog         = nil
    col.catalogByItem        = nil
    col.liveDecorIDs         = nil
    col.lastSweep            = nil
    col.clientVer            = nil
    col.catalogSchemaVersion = nil
end

-- Key-by-key merge from NewCraft -- matches EnsureConfig/EnsureUI pattern so
-- new sub-fields added to NewCraft() flow to existing users on next load.
-- History.entries + nextID also default-merged.
local function EnsureCraft(account)
    account.craft = account.craft or {}
    local defaults = NewCraft()
    for key, value in pairs(defaults) do
        if account.craft[key] == nil then account.craft[key] = DeepCopy(value) end
    end
    account.craft.history = account.craft.history or {}
    for key, value in pairs(defaults.history) do
        if account.craft.history[key] == nil then account.craft.history[key] = DeepCopy(value) end
    end
end

-- Shopping list shape ensurance. Reseeds the monotonic counter past any
-- existing list ID so a partial DB (deleted entries followed by reload)
-- doesn't risk colliding with a previously-used slot. ID format: "L<n>".
-- Seed a default list when the account has none, so "Add to Cart" works out of
-- the box: a brand-new account at load, and SHOPPING_LIST_DELETE removing the
-- last list (both would otherwise sit at vendorShoppingLists = {} +
-- activeShoppingListId = "" -- the "No active shopping list" dead-end, which
-- once lasted until /reload because only load ran this). Mirrors the
-- SHOPPING_LIST_CREATE reducer's record shape + auto-activate.
local function SeedDefaultShoppingList(account)
    if next(account.vendorShoppingLists) ~= nil or account.activeShoppingListId ~= "" then return end
    account.shoppingListSeq = account.shoppingListSeq + 1
    local id = "L" .. tostring(account.shoppingListSeq)
    account.vendorShoppingLists[id] = {
        name      = "Shopping List",
        items     = {},
        meta      = {},
        createdAt = _G.time(),  -- exception(boundary): wall-clock stamp
    }
    account.activeShoppingListId = id
end

-- An active id must name a list that exists: with its list gone it hands over to
-- any remaining list, or to "" when none is left (the seed then mints one).
local function RepointActiveShoppingList(account)
    local active = account.activeShoppingListId
    if active == "" or account.vendorShoppingLists[active] then return end
    local nextId = ""
    for other in pairs(account.vendorShoppingLists) do nextId = other; break end
    account.activeShoppingListId = nextId
end

-- The one delete for a shopping list, shared by the Shopping tab and the Styles
-- card: the card once removed the list alone and left the active id on it, so
-- "+ Cart" reported success while adding to nothing, even after a /reload.
local function DeleteShoppingList(account, id)
    account.vendorShoppingLists[id] = nil
    RepointActiveShoppingList(account)
    -- The last list gone: a fresh default takes its place, as at load.
    SeedDefaultShoppingList(account)
end

-- An entry with no item breaks every screen that reads the list. v3.58.0 could save one: a
-- + Shopping list pressed in combat for a decor just put away (review 2026-12-30).
local function DropBlankShoppingEntries(list)
    for i = #list.items, 1, -1 do
        if list.items[i].itemID == nil then table.remove(list.items, i) end
    end
end

local function EnsureShopping(account)
    if type(account.vendorShoppingLists) ~= "table" then
        account.vendorShoppingLists = NewVendorShoppingLists()
    end
    for _, list in pairs(account.vendorShoppingLists) do DropBlankShoppingEntries(list) end
    if type(account.activeShoppingListId) ~= "string" then
        account.activeShoppingListId = NewActiveShoppingListId()
    end
    if type(account.shoppingListSeq) ~= "number" then
        local maxN = 0
        for id in pairs(account.vendorShoppingLists) do
            local n = tonumber(string.match(id, "^L(%d+)$"))
            if n and n > maxN then maxN = n end
        end
        account.shoppingListSeq = maxN
    end
    -- Saves from before 2026-11-20 can hold an active id on a list the Styles
    -- card deleted; repair it here, where the seed below can then mint a list.
    RepointActiveShoppingList(account)
    -- Runs after the seq reseed above so the new ID can't collide with a
    -- previously-used slot.
    SeedDefaultShoppingList(account)
end

local function EnsureSession(state)
    state.session         = state.session         or NewDefaultSession()
    state.session.ui      = state.session.ui      or NewSessionUI()
    state.session.ui.projects = state.session.ui.projects or NewProjectsSessionUI()
    state.session.ui.recipes = state.session.ui.recipes or NewRecipesSessionUI()
    state.session.ui.warehouse = state.session.ui.warehouse or NewWarehouseSessionUI()
    state.session.combat  = state.session.combat  or { inLockdown = false, queued = {} }
    state.session.log     = state.session.log     or NewSessionLog()
    -- Top-up, not or-guard: the file-load placeholder state mints BEFORE the
    -- Resolver:Register blocks at this file's EOF run, so hydrate re-mints any
    -- slots registered since (see Resolver:EnsureSlots).
    state.session.resolvers = HDG.Resolver:EnsureSlots(state.session.resolvers or {})
    state.session.itemNames  = state.session.itemNames  or NewItemNamesSession()
    state.session.npcNames   = state.session.npcNames   or NewNpcNamesSession()
    state.session.identity = state.session.identity or NewIdentitySession()
    state.session.prices     = state.session.prices     or NewPricesSession()
    state.session.styles    = state.session.styles    or NewStylesSession()
    state.session.ui.styles = state.session.ui.styles or NewStylesSessionUI()
    state.session.ui.houseTab = state.session.ui.houseTab or NewHouseTabSessionUI()
    state.session.ui.data = state.session.ui.data or NewDataSessionUI()  -- Your Data collapse bucket
    state.session.ui.shoppingList = state.session.ui.shoppingList or NewShoppingSessionUI()
    state.session.ui.zoneScanner  = state.session.ui.zoneScanner  or NewZoneScannerSessionUI()
    state.session.ui.removalist    = state.session.ui.removalist    or NewRemovalistSessionUI()
    state.session.zone      = state.session.zone      or NewZoneState()
    state.session.catalog   = state.session.catalog   or NewSessionCatalog()
    state.session.lumber    = state.session.lumber    or NewLumberSession()
    -- Guild recipe harvest choreography state (the Scan Recipes button).
    state.session.craftRun      = state.session.craftRun or NewCraftRun()
    state.session.recipeHarvest = state.session.recipeHarvest
        or { phase = "idle", active = false, done = 0, total = 0, name = "" }
    state.session.blueprints    = state.session.blueprints    or NewBlueprintsSession()
    state.session.ui.blueprints = state.session.ui.blueprints or NewBlueprintsSessionUI()
    -- session.house + session.daily are seeded by NewDefaultSession; EnsureSession
    -- does not need or-guards for them (strict reads from here forward).
end

-- Projects schemaVersion 1 -> 2: the flat `account.projects.rooms[roomID]` map becomes
-- `versions[versionID].rooms[roomID]` (house -> version -> room). Per house, seed a
-- current version; move each flat room (keyed by its parsed houseID) into that version;
-- stamp each crate's versionID from its parent room's house current version; drop the
-- flat `rooms`. boundary: legitimate SV migration -- runs once at LoadFromSavedVariables
-- (ADDON_LOADED), where HDG.Projects.IDs is loaded. Pre-release + cheap (no live users).
local function MigrateProjectsToVersions(state)
    local p = state.account.projects
    if (p.schemaVersion or 1) >= 2 then
        p.rooms = nil   -- guarantee the legacy flat map is gone even on an already-migrated DB
        return
    end
    -- Seed the (pre-v7) versions container ONLY while actually migrating --
    -- post-v7 it stays retired (MigrateToFurnishings consumes + removes it).
    p.versions = p.versions or {}
    local nowTS = (time and time()) or 0   -- exception(boundary): createdAt stamp for seeded versions
    -- Seed a current version for every known house first, then fold each flat room into
    -- its house's current version (minting the house on demand if a room references a
    -- house that was never UPSERT'd -- parsePath gives a well-formed houseID).
    for houseID in pairs(p.houses) do
        local house = p.houses[houseID]
        _ensureHouseVersion(p, houseID, house.lastCapturedAt or nowTS)
    end
    for roomID, room in pairs(p.rooms or {}) do
        local parsed  = HDG.Projects.IDs.parsePath(roomID)
        local houseID = parsed and parsed.houseID
        if houseID then
            local vid = _ensureHouseVersion(p, houseID, nowTS)
            room.cell = room.cell or { x = 0, y = 0, rotation = 0, locked = false }
            room.plannedOnly = nil   -- the captured/planned split is now WHICH version, not a flag
            p.versions[vid].rooms[roomID] = room
        end
    end
    for _, coll in pairs(state.account.collections) do
        if coll.type == "crate" and coll.parent and not coll.versionID then
            local parsed  = HDG.Projects.IDs.parsePath(coll.parent)
            local houseID = parsed and parsed.houseID
            local house   = houseID and p.houses[houseID]
            if house and house.currentVersionID then coll.versionID = house.currentVersionID end
        end
    end
    p.rooms = nil
    p.schemaVersion = 2
end

-- schemaVersion 8 -> 9 (2026-10-26): learned state has one store, each character's
-- professions[*].knownRecipes; recipes.knowledge derives "you / an alt / nobody" from it.
-- The old derived table goes, transformed away in place: its selfKnown was one
-- character's spellbook snapshot (ProfessionScanner's pass rewrites that character's
-- list at its next login) and its altKnown was derived from the lists already. Gated on
-- the data shape, like RetireOldRootKeys -- clearing an absent key costs nothing -- so it
-- runs at every hydrate; the stamp records the format.
local function MigrateLearnedStateToV9(state)
    state.account.recipes = nil   -- exception(boundary): SV migration -- the retired derived table
    if state.account.schemaVersion < 9 then state.account.schemaVersion = 9 end
end

-- schemaVersion 9 -> 10 (2026-10-29): a Decor Quests pick is the quest picked. The test
-- zip (3.40.0-test-decorquests) saved the tracker's picks as places in the ladder, which
-- slid onto another quest when a lead-in dropped out (review B1); a saved place can't be
-- told from a quest ID (some steps' IDs are under 300), so they go and each ladder heads
-- for its natural Next. Version-gated: a v10 pick is a number too.
local function MigrateDecorQuestPicksToV10(state)
    if state.account.schemaVersion >= 10 then return end
    for _, t in pairs(state.account.decorQuests.tracked) do t.picks = {} end
    state.account.schemaVersion = 10
end

-- The tracker's shown flag went per character (owner R2, 10-29). The account-wide one
-- the test zip saved carries over to every character tracking something, so a tracker
-- that was up stays up where it has something to show. Gated on the data shape.
local function MigrateTrackerShownPerCharacter(state)
    local t = state.account.ui.decorQuestTracker
    if type(t.shown) ~= "boolean" then return end   -- exception(boundary): SV migration -- the test zip saved one flag
    local was = t.shown
    t.shown = {}
    for charKey in pairs(state.account.decorQuests.tracked) do t.shown[charKey] = was end
end

-- Recipes profession filters saved on a non-enUS client before the filter joined by
-- professionID hold localized names ("Schneiderei"), and recipe rows carry English ones,
-- so the saved choice matched nothing. Each is re-keyed to its English name, in place.
-- GetByName knows the localized forms (PROFESSION_DATA aliases).
local function CanonProfessionFilterKeys(byChar)
    for _, set in pairs(byChar) do
        local renamed = {}
        for name in pairs(set) do
            local entry = HDG.Profession.GetByName(name)   -- exception(boundary): SV migration -- a name missing from the aliases stays as saved
            if entry and entry.name ~= name then renamed[name] = entry.name end
        end
        for from, to in pairs(renamed) do set[from], set[to] = nil, true end
    end
end

local function EnsureStateShape(state)
    state.account = state.account or {}
    state.account.schemaVersion = state.account.schemaVersion or HDG.Constants.SCHEMA_VERSION
    EnsureConfig(state.account)
    EnsureUI(state.account)
    EnsureCollection(state.account)
    state.account.catalogVintage = state.account.catalogVintage or NewCatalogVintage()   -- exception(boundary): SV migration -- vintage tracking added post-3.3.0
    state.account.favorites   = state.account.favorites   or NewFavorites()
    state.account.wishlist    = state.account.wishlist    or NewWishlist()   -- exception(boundary): SV migration -- the Wishlist added in 3.59.0
    state.account.myTags      = state.account.myTags      or NewMyTags()   -- exception(boundary): SV migration -- My Tags added in 3.55.0
    state.account.userNotes   = state.account.userNotes   or NewUserNotes()
    state.account.vendorNotes = state.account.vendorNotes or NewVendorNotes()
    EnsureCraft(state.account)
    EnsureShopping(state.account)
    state.account.characters  = state.account.characters  or NewCharacters()
    -- Backfill professionID onto pre-existing profession records (SV migration):
    -- records predating ID-stamping are keyed by the localized profession name and
    -- carry no .professionID. Recover it from the English name so the Alts summary
    -- (which joins by ID) keeps working with no rescan on enUS accounts; a localized
    -- (non-enUS) key won't match PROFESSION_DATA and heals on the next profession scan.
    for _, char in pairs(state.account.characters) do
        if type(char.professions) == "table" then   -- exception(boundary): SV migration -- record may be malformed
            for name, prof in pairs(char.professions) do
                if type(prof) == "table" and not prof.professionID then
                    local entry = HDG.Profession.GetByName(name)   -- exception(nullable): localized (non-enUS) key won't match
                    if entry then prof.professionID = entry.id end
                end
            end
        end
    end
    -- Runtime decor-recipe override (itemID -> { reagents = {[id]=qty}, profession }); unions
    -- across alts + guild scans, overrides the seed DB. Plain map; capture-wins per itemID.
    state.account.recipeCapture = state.account.recipeCapture or {}
    -- Sub-recipe craft graph (intermediates decor recipes need, walked to roots) --
    -- PowerCrafter's captured override of the shipped ProfessionsDB closure.
    state.account.subRecipeCapture = state.account.subRecipeCapture or {}
    -- Reagent quality groups ([memberID] = sibling ids): ANY tier satisfies a slot,
    -- so bag counting sums across the group. Captured live; overrides the seed's
    -- frozen variant data (GetQualityVariants reads this first).
    state.account.reagentVariants = state.account.reagentVariants or {}
    state.account.prices      = state.account.prices      or NewPrices()
    state.account.prices.directCache    = state.account.prices.directCache    or {}
    state.account.prices.directQtyCache = state.account.prices.directQtyCache or {}
    state.account.prices.ownedAuctions  = state.account.prices.ownedAuctions  or {}
    state.account.collections = state.account.collections or {}   -- exception(boundary): SavedVariables migration for Styles tab + Crates
    state.account.styleCategories  = state.account.styleCategories  or {}  -- exception(boundary): SV migration -- style categories added post-3.31
    state.account.styleCategorySeq = state.account.styleCategorySeq or 0   -- exception(boundary): pre-counter saved accounts lack styleCategorySeq
    -- Projects topology: re-ensure sub-fields so saves predating a field get it backfilled (SV migration).
    state.account.projects = state.account.projects or NewProjectsState()
    state.account.projects.houses      = state.account.projects.houses      or {}
    state.account.projects.versionSeq  = state.account.projects.versionSeq  or 0
    state.account.projects.houseFocusSeq = state.account.projects.houseFocusSeq or 0
    MigrateProjectsToVersions(state)   -- schemaVersion 1->2: flat rooms -> versions[current].rooms
    HDG.StoreFurnishings.EnsureShape(state)   -- furnishings shape + v6->7 migration (domain store file)
    -- Backfill floors=2 onto PLANNER-placed stair rooms (SV migration, sections
    -- model 2026-08-10): the stair shapes' GetFloors default dropped 2 -> 1
    -- (captured sections own one floor each), so planner records predating the
    -- change -- which carried no explicit .floors -- would silently shrink a
    -- storey. capturedID separates planner rooms (nil) from captured sections.
    for _, layout in pairs(state.account.projects.layouts) do
        if type(layout.placements) == "table" then   -- exception(boundary): SV migration -- record may be malformed
            for _, pl in pairs(layout.placements) do
                if pl.floors == nil and pl.capturedID == nil
                   and HDG.Projects.ShapeAtlas.IsStairShape(pl.shape) then
                    pl.floors = 2
                end
            end
        end
    end
    state.account.questCompletions = state.account.questCompletions or {}   -- exception(boundary): SV migration
    state.account.decorQuests = state.account.decorQuests or NewDecorQuestsAccount()   -- exception(boundary): SV migration -- added with the Decor Quests tracker (3.41)
    state.account.houseCapacityCache = state.account.houseCapacityCache or false   -- exception(boundary): SV migration -- buy-picker storage fallback added post-3.12
    -- A cache saved before it carried the exempt count can't show the buy
    -- picker's exempt or game's-counter figures, so it goes back to never-captured
    -- until the next read rather than showing exempt as 0.
    if state.account.houseCapacityCache and state.account.houseCapacityCache.exempt == nil then   -- exception(boundary): SV migration -- exempt added after 3.41.0, which saved {owned, max}
        state.account.houseCapacityCache = false
    end
    -- Lumber tracker config + per-char sessions. Config key-by-key from NewLumberConfig
    -- so new defaults flow to existing users (SV migration).
    state.account.lumber          = state.account.lumber          or {}
    state.account.lumber.config   = state.account.lumber.config   or {}
    state.account.lumber.sessions = state.account.lumber.sessions or {}
    -- exception(boundary): SV migration -- farming history ring buffer added post-initial-release.
    state.account.lumber.history = state.account.lumber.history or {}
    state.account.lumber.history.entries = state.account.lumber.history.entries or {}
    state.account.lumber.history.nextID  = state.account.lumber.history.nextID  or 0
    local lumberDefaults = NewLumberConfig()
    for key, value in pairs(lumberDefaults) do
        if state.account.lumber.config[key] == nil then
            state.account.lumber.config[key] = DeepCopy(value)
        end
    end
    state.account.ui.companion = state.account.ui.companion or NewCompanionAccountUI()
    state.account.ui.companion.window = state.account.ui.companion.window or { x = nil, y = nil }
    state.account.ui.companion.launcher = state.account.ui.companion.launcher or { x = nil, y = nil }
    state.account.ui.companion.collapsedGroups = state.account.ui.companion.collapsedGroups or {}  -- exception(boundary): SV migration -- companion group folds added post-3.31
    if state.account.ui.companion.showCost == nil then state.account.ui.companion.showCost = true end  -- exception(boundary): SV migration -- cost toggle moved out of session state (false is a real value)
    if state.account.ui.companion.ownedOnly == nil then state.account.ui.companion.ownedOnly = false end  -- exception(boundary): SV migration -- Owned only added 2026-12-19
    state.account.ui.companion.tileSize = state.account.ui.companion.tileSize or "L"  -- exception(boundary): SV migration -- tile size added 2026-11-07
    state.account.ui.companion.columns  = state.account.ui.companion.columns  or 4    -- exception(boundary): SV migration -- columns added 2026-11-07
    -- Recent Activity (HDG parity). boundary: SV migration -- guarantees the
    -- slice for saves created before edit-session history existed.
    state.account.recentActivity = state.account.recentActivity or NewRecentActivity()
    -- Blueprints (12.1): the pasted-code LIBRARY persists (codes + their type
    -- tags + player labels, keyed by shareCode). Manifests stay session -- they
    -- re-fetch from the server on demand.
    state.account.blueprints = state.account.blueprints or { labels = {} }  -- exception(boundary): SV migration, versioned data
    state.account.blueprints.labels      = state.account.blueprints.labels      or {}  -- exception(boundary): SV migration
    state.account.blueprints.pasted      = state.account.blueprints.pasted      or {}  -- exception(boundary): SV migration
    state.account.blueprints.pastedTypes = state.account.blueprints.pastedTypes or {}  -- exception(boundary): SV migration
    state.account.blueprints.factions    = state.account.blueprints.factions    or {}  -- exception(boundary): SV migration (shareCode -> "Alliance"|"Horde")
    state.account.blueprints.pastedAt    = state.account.blueprints.pastedAt    or {}  -- exception(boundary): SV migration (shareCode -> time())
    state.account.blueprints.notes       = state.account.blueprints.notes       or {}  -- exception(boundary): SV migration (shareCode -> note text)
    state.account.blueprints.gone        = state.account.blueprints.gone        or {}  -- exception(boundary): SV migration (shareCode -> true: the server said it no longer exists)
    -- 3.33.0 shipped an `applied` slice for an apply-history ledger that was
    -- cancelled before anything wrote to it. Drop the orphan rather than carry
    -- an empty table in every SavedVariables file forever.
    state.account.blueprints.applied     = nil  -- exception(boundary): SV migration, removes a dead 3.33.0 slice
    state.account.ui.blueprints = state.account.ui.blueprints or { collapsedSections = {} }  -- exception(boundary): SV migration
    state.account.ui.blueprints.collapsedSections = state.account.ui.blueprints.collapsedSections or {}  -- exception(boundary): SV migration
    if state.account.ui.blueprints.hideBackups == nil then state.account.ui.blueprints.hideBackups = true end  -- exception(boundary): SV migration (false is a real value)
    state.account.recentActivity.houses = state.account.recentActivity.houses or {}
    state.account.ui.houseTab = state.account.ui.houseTab or NewHouseTabAccountUI()
    state.account.ui.houseTab.enabled         = state.account.ui.houseTab.enabled         or {}
    state.account.ui.houseTab.order           = state.account.ui.houseTab.order           or {}
    state.account.ui.houseTab.width           = state.account.ui.houseTab.width           or {}
    state.account.ui.houseTab.layoutOverrides = state.account.ui.houseTab.layoutOverrides or {}
    -- Recipes persisted filters (SETs; empty = all). boundary: SV migration --
    -- guarantees the tables for saves created before these fields existed.
    state.account.ui.recipes = state.account.ui.recipes or {}
    state.account.ui.recipes.expansionFilter        = state.account.ui.recipes.expansionFilter        or {}
    state.account.ui.recipes.professionFilterByChar  = state.account.ui.recipes.professionFilterByChar or {}
    if state.account.ui.recipes.queueFolded == nil then state.account.ui.recipes.queueFolded = false end   -- exception(boundary): SV migration
    CanonProfessionFilterKeys(state.account.ui.recipes.professionFilterByChar)
    MigrateLearnedStateToV9(state)   -- after the furnishings step, whose failure path stamps 8
    MigrateDecorQuestPicksToV10(state)   -- after V9, which stamps 9
    MigrateTrackerShownPerCharacter(state)
    EnsureSession(state)
end

-- ===== Store object ===========================================================

HDG.Store = {
    state = NewDefaultState(),
    _subscribers = {},
    _pendingNotifications = nil,
    _flushScheduled = false,
    _loggedSubscriberErrors = {},   -- message -> true; _callSubscriber logs each once per session
    _saveTimer = nil,
    _saveDelay = 1,   -- seconds to coalesce saves
    _hydrated = false,   -- true once LoadFromSavedVariables has adopted the saved account; Flush refuses to write before
}

-- Public accessor for the action-meta table stamped by HDGR_Init.lua at
-- boot. Encapsulates _actionMeta so external readers (Components dispatcher,
-- tests) don't reach into the underscore-prefixed field. Returns nil for
-- unknown action types -- callers should treat nil as "no meta declared,
-- use defaults" (matches the per-field reads in dispatch hot paths).
function HDG.Store:GetActionMeta(actionType)
    return self._actionMeta and self._actionMeta[actionType] or nil
end

function HDG.Store:GetState()
    return self.state
end

function HDG.Store:GetConfig(key)
    -- Strict read of the canonical path. Loud failure (Lua error) if state
    -- hasn't been initialized -- callers must run after Store:LoadFromSavedVariables.
    return self.state.account.config[key]
end

-- Returns a fresh table of the canonical NewConfig() defaults. Used by the
-- Config tab's "Reset all settings to defaults": CONFIG_SET per key with
-- defaults[key] as the value. NewConfig is the single source of truth for
-- default values.
function HDG.Store:GetDefaultConfig()
    return NewConfig()
end

-- ===== Subscribe / Notify =====================================================

function HDG.Store:Subscribe(fn)
    if type(fn) ~= "function" then return nil end
    self._subscribers[fn] = true
    return fn
end

function HDG.Store:Unsubscribe(fn)
    self._subscribers[fn] = nil
end

-- One subscriber call: an error is logged AND re-raised (the HDGR_Modules.lua
-- onInitialize shape). The flush runs outside ErrorBoundaryMiddleware, so before
-- this a subscriber error reached only geterrorhandler() -- silent for a player
-- without BugSack ("window won't open, no errors showing", Discord 2026-10-08,
-- docs/WINDOW_WONT_OPEN_2026-10-08.md). The re-raise keeps ADR-042: nothing is
-- swallowed and the rest of the flush still aborts. Logged once per distinct
-- message: Log:Error dispatches LOG_PUSH, which schedules the next flush, so a
-- subscriber that throws on every action would otherwise log itself every frame.
-- The Log entry lands on the status rail and Debug tab, both inside the main
-- window this failure can keep shut, so the same message also goes straight to
-- chat (PrintDirect: not through the flush that is failing) for the player to report.
local function _callSubscriber(store, fn, n)
    local ok, err = pcall(fn, n.type, n.invalidation, n.action)
    if ok then return end
    local msg = tostring(err)
    if not store._loggedSubscriberErrors[msg] then
        store._loggedSubscriberErrors[msg] = true
        HDG.Log:PrintDirect("error", "Hit an error -- please screenshot this line and report it on Discord: " .. msg)
        HDG.Log:Error("error", ("subscriber error (action=%s): %s"):format(tostring(n.type), msg))
    end
    error(err, 0)   -- level 0: err already carries the subscriber's file:line
end

-- Deferred notification: C_Timer.After(0) batches multiple dispatches in the
-- same frame, fanning each accumulated action out to every subscriber on
-- the next frame. Prevents re-entrant-flush corruption (a subscriber that
-- dispatches back into the store cannot perturb the in-progress loop).
--
-- Each notification carries an `invalidation` value (a list of
-- state paths OR the sentinel "*") so subscribers can filter their work
-- by what actually changed. Subscribers that only consume actionType
-- continue to work -- the second arg is additive.
function HDG.Store:_Notify(actionType, invalidation, action)
    invalidation = invalidation or "*"
    self._pendingNotifications = self._pendingNotifications or {}
    self._pendingNotifications[#self._pendingNotifications + 1] = {
        type        = actionType,
        invalidation = invalidation,
        action      = action,
    }
    if self._flushScheduled then return end
    self._flushScheduled = true

    local function flush()
        local pending = self._pendingNotifications
        self._pendingNotifications = nil
        self._flushScheduled = false
        if not pending then return end
        local snapshot = {}
        for fn in pairs(self._subscribers) do snapshot[#snapshot + 1] = fn end
        -- No swallowing pcall (ADR-042): real bugs must surface loudly. NOTE: this
        -- flush runs on a deferred C_Timer, OUTSIDE the dispatch chain -- so
        -- ErrorBoundaryMiddleware does NOT cover it. _callSubscriber reports a raising
        -- subscriber (chat line + Debug tab + status rail), then re-raises it, which aborts
        -- the remaining subscribers for this flush; that loss is deliberate (the
        -- alternative silently runs downstream subscribers against state the
        -- failed one never processed).
        -- exception(boundary): Perf instrumentation is optional, may be absent in early boot / tests.
        local perf = HDG.Perf
        local timed = perf and perf:Enabled()
        local t0, k0
        if timed then t0, k0 = perf:Open() end

        for _, n in ipairs(pending) do
            for _, fn in ipairs(snapshot) do
                _callSubscriber(self, fn, n)
            end
        end

        if timed then
            perf:RecordFlush(pending, t0, k0, #snapshot)
        end
    end

    C_Timer.After(0, flush)
end

-- Synchronous flush. Used at PLAYER_LOGOUT where the deferred C_Timer.After
-- callback won't fire before the client unloads -- subscribers registered
-- on SESSION_END would be silently dropped otherwise. Drains the same
-- pending queue the deferred flush would, with identical fan-out shape.
function HDG.Store:FlushNotifications()
    if not self._pendingNotifications then return end
    local pending = self._pendingNotifications
    self._pendingNotifications = nil
    self._flushScheduled = false
    local snapshot = {}
    for fn in pairs(self._subscribers) do snapshot[#snapshot + 1] = fn end
    -- Same log-and-re-raise as the deferred flush path.
    for _, n in ipairs(pending) do
        for _, fn in ipairs(snapshot) do
            _callSubscriber(self, fn, n)
        end
    end
end

-- ===== Reducer (pure, no side effects) =======================================
-- Every state mutation in HDG lives here. The middleware chain wraps this
-- call so Logger / Combat / Persistence layers fire at the right edges
-- without the reducer caring.

-- Shared reducer micro-idioms (hygiene review A'1): the boolean flip and the
-- sparse-set membership flip that ~25 toggle reducers hand-rolled inline.
local function _toggleBool(t, field)
    t[field] = not (t[field] == true)
end
local function _toggleSetMember(set, key)
    set[key] = not (set[key] == true) and true or nil
end

-- Multi-select filter-set toggle: value=="all" clears the set (-> "All"); else
-- flip membership (empty set = all).
local function _toggleFilter(set, value)
    if value == "all" then
        wipe(set)
    else
        _toggleSetMember(set, value)
    end
end

function HDG.Store:_RawDispatch(action)
    if type(action) ~= "table" or not action.type then
        error("HDG.Store:_RawDispatch requires {type=..., payload=?}", 2)
    end
    local payload = action.payload or {}
    -- EnsureStateShape deliberately NOT called here (engine-review 2026-06-07,
    -- removed 2026-07-17): it's a boot/migration guard and runs in
    -- LoadFromSavedVariables. Per-dispatch re-minting cost allocations + ~80
    -- field checks on EVERY action and, worse, silently healed shape drift a
    -- reducer bug should surface loudly. HARD_RESET re-mints from
    -- NewDefaultState() and does not depend on this.

    -- Resolve the invalidation set BEFORE running the reducer.
    -- Action meta declares `invalidates` as a static list, a function
    -- (payload-dependent), or "*". Actions without meta or without an
    -- `invalidates` field implicitly default to "*" (refresh-all).
    local invalidation = "*"
    local meta = self._actionMeta and self._actionMeta[action.type]
    if meta then
        local inv = meta.invalidates
        if type(inv) == "function" then
            -- Strict call (ADR-042): invalidates fns are registered internal
            -- code -- a throw aborts the dispatch and surfaces via the outer
            -- ErrorBoundary instead of degrading to refresh-all behind a Warn.
            -- nil return stays the documented refresh-all default.
            invalidation = inv(action) or "*"
        elseif inv ~= nil then
            invalidation = inv
        end
    end

    -- Every action is a self-registered block (HDG.Actions): reduce +
    -- invalidates + flags declared in one place, dispatched by lookup.
    -- Closed taxonomy: an unregistered type is a typo; fail loud.
    local entry = HDG.Actions._entries[action.type]
    if not entry then
        error(("HDG.Store:_RawDispatch: unknown action type %q"):format(
            tostring(action.type)), 2)
    end
    entry.reduce(self.state, payload)

    -- Invalidate memos BEFORE _Notify so subscribers re-resolve selectors with fresh values.
    HDG.Selectors:InvalidateMemos(invalidation)
    self:_Notify(action.type, invalidation, action)
end

-- Public Dispatch defaults to _RawDispatch when no middleware chain has
-- been installed. Middleware.Apply (Core/HDGR_Init) wraps this with the
-- Logger / Combat / Persistence layers.
function HDG.Store:Dispatch(action)
    return self:_RawDispatch(action)
end

-- ===== SavedVariables I/O ====================================================

-- HDG 2.x kept everything at the top of HDG_DB. The 3.0 upgrade copied what it
-- kept into HDG_DB.account and left the originals; nothing has read them since,
-- and on an account that came from 2.x they were 6.7 MB of HDG's 39 MB at login
-- (memory census 2026-10-19). These are every top-level name a 1.x or 2.x release
-- saved (from their tags), plus the 3.0 upgrade notice's flag. Never give a new
-- saved key one of these names: it would be wiped at every load.
local RETIRED_ROOT_KEYS = {
    "__premigration_backup_v1", "_migrated", "_migrationVersion", "activeShoppingListId",
    "activeTab", "altsViewMode", "bgOpacity", "catalogExport", "characterProfessionFilter",
    "characters", "closeProfWindowAfterCraft", "collapsedMaterials", "collection",
    "collections", "config", "craftQuotesEnabled", "craftableFilter", "craftingHistory",
    "craftingQueue", "customDyeThemes", "customStyleOrder", "customStyles", "daily",
    "dbVersion", "debug", "defaultTab", "directPriceCache", "directPriceCacheTime",
    "dyeReplaceBlizzard", "dyeableItems", "expansionFilter", "farmingHistory", "favorites",
    "fontFamily", "fontScale", "framePosition", "hiddenCharacters", "houseTab", "knownFilter",
    "layout", "localeOverride", "lumberAutoShow", "lumberCollapsed", "lumberCoordinates",
    "lumberHUDEnabled", "lumberHUDPosition", "lumberHUDVisible", "lumberPinned",
    "lumberQuotesEnabled", "lumberRadarPinToTracker", "materialSortMode",
    "materialsListPinned", "materialsListPosition", "migrations", "minimap", "mogul",
    "myMaterialsMode", "ownedAuctions", "pinnedLumberPosition", "preferredPriceAddon",
    "professionFilter", "projects", "quotesEnabled", "quotesOnlyChat", "recentActivity",
    "recentActivityCap", "records", "scale", "schemaVersion", "searchReagents",
    "shopListAutoDecrement", "shoppingList", "showLumberMaterials", "showMinimapButton",
    "showProfessionButtons", "showRawMaterials", "styleShoppingList", "stylesCollapsed",
    "theme", "tooltipDecorTag", "trackedReagents", "trainersCollapsed", "tsmPriceMode", "ui",
    "uncollectedFilter", "upgradeNoticeShown", "userNotes", "vamooseChatOutput",
    "vamooseChattiness", "vendorCurrencyCache", "vendorListPinned", "vendorListPosition",
    "vendorNameCache", "vendorNotes", "vendorShoppingList", "vendorShoppingListMeta",
    "vendorShoppingLists", "zoneScannerChat", "zoneScannerEnabled", "zoneScannerPopup",
    "zoneScannerSound", "zoneScannerSquirrels",
}

-- exception(boundary): SavedVariables of unknown vintage. Clearing a name that
-- is not there costs nothing, so this runs at every load rather than keeping a
-- done-flag in the save.
local function RetireOldRootKeys(db)
    for _, key in ipairs(RETIRED_ROOT_KEYS) do db[key] = nil end
end

function HDG.Store:LoadFromSavedVariables()
    _G.HDG_DB = _G.HDG_DB or {}
    RetireOldRootKeys(_G.HDG_DB)
    self.state = NewDefaultState()
    local saved = _G.HDG_DB.account
    -- exception(boundary): SavedVariables of unknown vintage. Every account 3.0 or
    -- later saved is stamped with a schemaVersion. One without is HDG 2.x's (its
    -- house cockpit, not decor data), and the 2.x -> 3.0 conversion was retired in
    -- 2026-10, four months after 3.0: that save starts fresh, and Flush replaces
    -- the 2.x table at logout.
    if saved and type(saved.schemaVersion) == "number" then
        -- Adopt persisted account verbatim, then merge defaults so newly
        -- added keys land for upgraded users (schema migration runs here).
        self.state.account = saved
    end
    -- From here state.account IS the saved account (or a fresh one for a new
    -- install), so a Flush writes the player's data back, never a placeholder.
    self._hydrated = true
    EnsureStateShape(self.state)
    HDG.StoreFurnishings.ScrubFossilPlacements(self.state)   -- hydrate-only: drop pre-v8 room-keyed placements (shape-gated, not version-gated)
    HDG.StoreFurnishings.RebuildIndexes(self.state)   -- hydrate-only: session-derived; reducer cases maintain incrementally
end

-- Coalesced save: dispatches within a frame share one write.
function HDG.Store:QueueSave()
    if self._saveTimer then return end
    self._saveTimer = C_Timer.NewTimer(self._saveDelay, function()
        self._saveTimer = nil
        self:Flush()
    end)
end

-- Flush: by-reference write -- state.account IS HDG_DB.account (no DeepCopy).
-- WoW serializes whatever HDG_DB points at on logout; re-link is a cheap safety check.
function HDG.Store:Flush()
    -- exception(boundary): SavedVariables write. If OnInitialize threw before hydrate
    -- adopted the saved account, state is still the file-load placeholder, and the
    -- PLAYER_LOGOUT handler (registered at file load, so it runs anyway) would write
    -- that empty default over the player's save.
    if not self._hydrated then return end
    _G.HDG_DB = _G.HDG_DB or {}
    _G.HDG_DB.account = self.state.account
end

-- The whole-state reset stays here, beside the constructors it calls. Every other
-- action lives in its feature's HDGR_Actions_<Feature>.lua.
HDG.Actions:Register{ name = "HARD_RESET",
    persists = true,  combatUnsafe = false,
            invalidates = "*",
    reduce = function(state, payload)
        -- In-place account reset. state.account is shared BY REFERENCE (Store.state
        -- + HDG_DB.account via Flush): rebinding a local here resets nothing, and
        -- this action's own persists=true Flush re-links the old table right back
        -- over a bare `HDG_DB = {}` wipe before any /reload can serialize it.
        local fresh = NewDefaultState().account
        for k in pairs(state.account) do state.account[k] = nil end
        for k, v in pairs(fresh) do state.account[k] = v end
        -- NewDefaultState is INCOMPLETE by design debt: post-release slots
        -- (houseTab, lumber, blueprints, recipeCapture, ...) live only as
        -- EnsureStateShape backfills. Run it here so the reset shape is whole --
        -- surfaced 2026-07-17 when the per-dispatch Ensure (which silently healed
        -- this) was removed. Folding backfills into the factories is the real fix
        -- (see TODO: factory completeness).
        EnsureStateShape(state)
        -- The lumber session records just went; an active session would point at none.
        state.session.lumber.activeFarmingID = nil
        -- Fresh SV root: drops profiles + characterSpecific too ("wipes ALL HDG
        -- data"). Seed the active/default profile buckets and the char bucket so
        -- Config reads stay valid until the reload HDG:HardReset runs next.
        local active = _G.HDG_DB_CURRENT_PROFILE or "DEFAULT"  -- exception(boundary): per-char SV, absent on first boot
        _G.HDG_DB = { account = state.account,
                      profiles = { [active] = {}, DEFAULT = {} },
                      characterSpecific = {} }
        _G.HDG_DB_CURRENT_PROFILE = nil
    end }

-- The one way the top tab changes -- every "leave this tab" passes through it.
-- Leaving the Decor tab lets the Destroy decor list re-sort when the player
-- comes back (the pin only holds it still while they are on it). The Styles
-- Import/Export launchers once wrote account.ui.view themselves and skipped the
-- reset, so the list stayed pinned after a visit there.
local function SwitchView(state, view)
    state.account.ui.view = view
    state.session.ui.decor.pinnedSortCounts = nil
    state.session.ui.decor.fullView = false   -- it hides the sidebar, which every other tab needs
end

-- ===== Shared with the action files ==========================================
HDG.StoreShared = {
    ToggleBool = _toggleBool,
    ToggleSetMember = _toggleSetMember,
    ToggleFilter = _toggleFilter,
    SwitchView = SwitchView,
    DeleteShoppingList = DeleteShoppingList,
    NextVersionID = _nextVersionID,
    NewDecorFilters = NewDecorFilters,
}
