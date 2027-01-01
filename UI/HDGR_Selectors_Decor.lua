-- HDG.Selectors -- Decor tab
-- ============================================================================
-- decor.* selectors: catalog, filter chain, selection, variants, aggregates.
-- Helpers stay file-local.

HDG = HDG or {}
local Selectors = HDG.Selectors
local DF = HDG.DecorFilters
-- The ticks with a switch of their own under the search (Constants.DECOR_QUICK_TICKS).
local NEW_TICK, QUICK = DF.Tick("status", "new"), {}
for _, tick in ipairs(HDG.Constants.DECOR_QUICK_TICKS) do QUICK[tick] = true end

-- ============================================================================
-- Decor browser selectors
-- ============================================================================
-- decor.allItems -> unfiltered sorted list from HousingCatalogObserver
-- decor.filterQuery -> current search query
-- decor.matchingRows -> post-filter rows, catalog order
-- decor.items -> the list (scrollbox binds here): matchingRows, Stored-sorted in Stored mode
-- decor.headerLabel -> "OWNED/TOTAL (PCT%)" + optional "* N shown" tail
--
-- The catalog's own rows, sorted by name. Not copies: the observer patches a row's
-- counts in place when the game moves them, so a count change rebuilds this array
-- of references and nothing else (a copy of every row was ~1.7 MB in WoW on every
-- count change with Decor open, memory plan 2026-10-19 sec 6). Rows are the
-- facade's tables: readers never write to them.
Selectors:Register("decor.allItems", {
    reads    = {"account.collection.ownedDecorIDs", "session.resolvers.catalog.tick"},
    memoized = true,
    fn = function(state, ctx)
        if not HDG.HousingCatalogObserver:IsReady() then return {} end
        local items = {}
        HDG.HousingCatalogObserver:IterateRows(function(_, row) items[#items + 1] = row end)
        table.sort(items, function(a, b)
            if a.name == b.name then return (a.itemID or 0) < (b.itemID or 0) end
            return (a.name or "") < (b.name or "")
        end)
        return items
    end,
})

-- Current search query from session state. Defaults to "" (callers need no nil-guard).
Selectors:Register("decor.filterQuery", {
    reads = {"session.ui.decor.searchQuery"},
    fn = function(state, ctx)
        local decor = state.session.ui.decor
        return decor.searchQuery or ""
    end,
})

-- The words decor is found by, for telling a typo (HDG.SearchReader): gathered by the first
-- search that needs them, again once the catalog changes.
Selectors:Register("decor.searchVocab", {
    memoized = true,
    reads = { "session.resolvers.catalog.tick", "session.resolvers.staticData.tick" },
    fn = function() return HDG.SearchReader.NewVocab() end,
})

-- fn(word): does any decor answer it, as it is typed? Then it is no typo.
Selectors:Register("decor.isWordFound", {
    reads = { "session.resolvers.catalog.tick", "session.resolvers.staticData.tick" },
    calls = { "decor.filterKnown" },
    fn = function(state, ctx)
        local known = Selectors:Call("decor.filterKnown", state, ctx)
        return function(word) return HDG.DecorSearch.Finds(word, known) end
    end,
})

-- The search with its typos put right; false when it has none.
Selectors:Register("decor.searchCorrected", {
    memoized = true,
    calls = { "decor.filterQuery", "decor.searchVocab", "decor.isWordFound", "catalog.isReady" },
    fn = function(state, ctx)
        if not Selectors:Call("catalog.isReady", state, ctx) then return false end
        return HDG.SearchReader.Corrected(Selectors:Call("decor.filterQuery", state, ctx), Selectors:Call("decor.searchVocab", state, ctx),
                                          Selectors:Call("decor.isWordFound", state, ctx)) or false   -- exception(nullable): no typo
    end,
})

-- The search as the Decor search reads it (UI/HDGR_DecorSearch.lua): { matches = fn(row), reading }.
-- An empty box matches every row.
Selectors:Register("decor.searchReading", {
    memoized = true,
    reads = { "session.resolvers.catalog.tick", "session.resolvers.staticData.tick" },
    calls = { "decor.filterQuery", "decor.searchCorrected", "decor.filterKnown" },
    fn = function(state, ctx)
        local query = Selectors:Call("decor.searchCorrected", state, ctx) or Selectors:Call("decor.filterQuery", state, ctx)
        local matches, reading = HDG.DecorSearch.Build(query, Selectors:Call("decor.filterKnown", state, ctx))
        return { matches = matches, reading = reading }
    end,
})
Selectors:Register("decor.matchesSearch", {
    calls = { "decor.searchReading" },
    fn = function(state, ctx) return Selectors:Call("decor.searchReading", state, ctx).matches end,
})
-- What was looked for, where that is not each word typed: a typo put right, a filter's word, "not",
-- "or", or the words some decor does fit.
Selectors:Register("decor.searchSaid", {
    reads = { "account.config.locale" },
    calls = { "decor.searchReading", "decor.searchCorrected" },
    fn = function(state, ctx)
        local reading = Selectors:Call("decor.searchReading", state, ctx).reading
        if not HDG.SearchReader.IsSaid(reading) and not Selectors:Call("decor.searchCorrected", state, ctx) then return false end
        return HDG.SearchReader.Said(reading)
    end,
})

-- ===== My Tags ===============================================================

-- A set of the player's tags as a list, by name whatever its case.
local function _myTagNames(set)
    local names = {}
    for tag in pairs(set) do names[#names + 1] = tag end
    table.sort(names, function(a, b)
        local la, lb = a:lower(), b:lower()
        if la ~= lb then return la < lb end
        return a < b
    end)
    return names
end

-- [tag] = { itemID, ... }, the catalog's decor alone: a count beside a tag is what
-- the list it opens shows. A tag on decor the catalog doesn't have keeps its name.
Selectors:Register("decor.myTagItems", {
    memoized = true,
    reads = { "account.myTags", "session.resolvers.catalog.tick" },
    fn = function(state)
        local byItemID, out = HDG.HousingCatalogObserver.byItemID, {}
        for itemID, tags in pairs(state.account.myTags) do
            for tag in pairs(tags) do
                local items = out[tag]
                if not items then
                    items = {}
                    out[tag] = items
                end
                if byItemID[itemID] then items[#items + 1] = itemID end
            end
        end
        return out
    end,
})

-- Every tag the player has made, by name: the My tags menu's rows.
Selectors:Register("decor.myTagNames", {
    calls = { "decor.myTagItems" },
    fn = function(state, ctx) return _myTagNames(Selectors:Call("decor.myTagItems", state, ctx)) end,
})

-- (decor.activeProfessions retired -- profession filtering is the Source menu's
--  "Crafted by" ticks.)

-- Shown items: allItems through the search box (descriptive: decor.matchesSearch),
-- the Destroy list (onlyStored) and the filter menus' ticks (decor.filterUnits) --
-- every one of them, or the closest fits first (decor.match).
-- Data-state gates (catalog Section B):
--   hasItems: catalog ready AND filtered list non-empty -> show list.
--   isBlank:  catalog ready AND filtered list empty     -> "no results".
Selectors:Register("decor.hasItems", {
    calls = { "catalog.isReady", "decor.items" },
    fn = function(state, ctx)
        if not Selectors:Call("catalog.isReady", state, ctx) then return false end
        return #Selectors:Call("decor.items", state, ctx) > 0
    end,
})
Selectors:Register("decor.isBlank", {
    calls = { "catalog.isReady", "decor.items" },
    fn = function(state, ctx)
        if not Selectors:Call("catalog.isReady", state, ctx) then return false end
        return #Selectors:Call("decor.items", state, ctx) == 0
    end,
})

-- ===== decor.matchingRows row helpers =======================================
-- Per-item work split into pure helpers; `f` bundles resolved predicates
-- + filter scalars so each helper takes one context arg.

-- The gates no match mode softens: the search box, the Destroy list (which lists
-- what you own so you can destroy it, hidden PvP decor included) and Hide PvP
-- decor. fn(item) -> boolean.
Selectors:Register("decor.passesBase", {
    calls = { "decor.matchesSearch", "decor.onlyStored", "decor.isStored", "decor.isHiddenPvp" },
    fn = function(state, ctx)
        local matchSearch = Selectors:Call("decor.matchesSearch", state, ctx)
        local onlyStored  = Selectors:Call("decor.onlyStored",    state, ctx)
        local isStored    = Selectors:Call("decor.isStored",      state, ctx)
        local isHiddenPvp = Selectors:Call("decor.isHiddenPvp",   state, ctx)
        return function(item)
            if not matchSearch(item) then return false end
            if onlyStored then return isStored(item.itemID) end
            return not isHiddenPvp(item.itemID)
        end
    end,
})

-- How many of `units` the item fits not, and the last one it missed.
local function _misses(item, units)
    local n, missed = 0, nil
    for i = 1, #units do
        local unit = units[i]
        if not unit.pass(item) then n, missed = n + 1, unit end
    end
    return n, missed
end

-- `units` split into the ones that always narrow and the ones Best first scores.
local function _splitUnits(units)
    local hard, soft = {}, {}
    for _, unit in ipairs(units) do
        local list = unit.hard and hard or soft
        list[#list + 1] = unit
    end
    return hard, soft
end

-- List rows are reused across rebuilds, one table per variantKey: a search keystroke,
-- a favourite or a count change stamped a fresh table for every row that passed
-- (memory plan 2026-10-19 sec 6). A deliberate exception to selector purity: a
-- rebuild overwrites the rows the previous result holds. That is safe because
-- nothing keeps an older result -- the list refills from the new array, which is
-- new on every compute, so `_sameItems` still sees the change. Weak values: the rows
-- go when the window closes (ReleaseListData drops the list's copy, the memo goes
-- with the next invalidation).
local _rowsByKey = setmetatable({}, { __mode = "v" })

-- A list row: the per-view fields, inheriting everything else from its catalog row
-- (`_item`). A row factory's writes land on the list row, never on the catalog row.
local ROW_META = { __index = function(row, key) return row._item[key] end }

-- The row for variantKey, pointed at `item`, holding no flag a fresh row wouldn't:
-- the Intrusive SelectionBehavior writes `selected` onto rows, and the selection
-- sync sets it again after the refill.
local function _reuseRow(variantKey, item)
    local row = _rowsByKey[variantKey]
    if not row then
        row = setmetatable({}, ROW_META)
        _rowsByKey[variantKey] = row
    end
    row._item, row.variantKey, row.selected = item, variantKey, nil
    return row
end

-- `fit` / `fitOf`: Best first's score (how many of the scored filters the decor
-- fits); nil when every listed decor fits them all.
local function _stampDecorRow(item, f, fit, fitOf)
    local id = item.itemID
    local row = _reuseRow(tostring(id) .. ":base", item)
    row.isFavorite       = f.isFavorite(id)
    row.craftableState   = f.craftableState(id)
    row.isCollected      = f.isCollected(id)
    row.inStoredMode     = f.onlyStored == true
    row.destroyableCount = f.destroyableCount(id)
    -- Outside the Stored view, every copy owned (the tooltip's "Owned: N"; owner 10-30: a decor
    -- that is only placed read blank). The Stored view counts storage, all Destroy can act on.
    row.shownCount       = row.inStoredMode and row.destroyableCount or HDG.HousingCatalogObserver:OwnedTotal(id)
    row.fit, row.fitOf   = fit, fitOf
    return row
end

-- A stored-mode row's sort count: the pinned one, else its live count (nothing
-- pinned yet, or a row that joined the list after the pin -- a new search).
local function _sortCount(row, pinned)
    local c = pinned and pinned[row.variantKey]   -- exception(nullable): no pin, or a row the pin never saw
    if c == nil then c = row.destroyableCount end
    return c
end

-- One owned dyed stack's row: the base row's per-view stamps, the stack's own
-- identity and count. Inherits from the catalog row, never from the base list row:
-- the list's Intrusive SelectionBehavior writes `selected` onto the base row, and
-- every variant would read it through.
local function _stampVariantRow(stamped, item, dv)
    local row = _reuseRow(tostring(stamped.itemID) .. ":" .. tostring(dv.variantIdentifier), item)
    row.isFavorite         = stamped.isFavorite
    row.craftableState     = stamped.craftableState
    row.isCollected        = stamped.isCollected
    row.inStoredMode       = stamped.inStoredMode
    row.fit, row.fitOf     = stamped.fit, stamped.fitOf
    row.isVariantRow       = true
    row.variantIdentifier  = dv.variantIdentifier
    row.dyeColorIDs        = dv.dyeColorIDs
    row.dyeColorsByChannel = dv.dyeColorsByChannel
    row.numStored          = dv.numStored
    row.destroyableCount   = dv.numStored
    row.shownCount         = dv.numStored   -- a stack's copies in storage: the catalog doesn't split placed by dye
    row.entryID            = dv.entryID   -- per-variant destroy identity (else destroy hits the base stack)
    return row
end

-- Append base row then one row per owned dyed variant. With Dyed ticked the
-- undyed base is suppressed. variantKey (itemID:variant) is pool + selection
-- identity. Each variant carries its own dv.numStored (not the aggregate base count).
local function _emitDecorRows(out, item, stamped, dyedOnly)
    local dyedVariants = stamped.dyedVariants
    local hasDyed = dyedVariants and #dyedVariants > 0
    -- Base row = the undyed (vid=0) variant. In Stored view, suppress it when the item
    -- has dyed stacks but zero undyed copies (Blizzard's showQuantity > 0) -- else the
    -- undyed slot renders a phantom count that can't be destroyed.
    local hideEmptyUndyed = hasDyed and stamped.inStoredMode and stamped.destroyableCount <= 0
    if not (dyedOnly and hasDyed) and not hideEmptyUndyed then
        out[#out + 1] = stamped
    end
    if not hasDyed then return end
    for _, dv in ipairs(dyedVariants) do
        out[#out + 1] = _stampVariantRow(stamped, item, dv)
    end
end

-- ===== Sort ==================================================================
-- The catalog's rows arrive by name (decor.allItems). Every other order falls
-- back to the name, so two decor that tie stay where the name put them.

local function _byName(a, b)
    local na, nb = a.name or "", b.name or ""   -- exception(boundary): the catalog can answer a row before its name (decor.allItems sorts the same way)
    if na == nb then return a.itemID < b.itemID end
    return na < nb
end

-- A decor's newest expansion: one the game tags with two (Lost Explorers' Mailbox:
-- Battle for Azeroth and Midnight) sorts with the later. 0 = no expansion tag.
local function _expansionRank(item)
    local rank = 0
    if not item.expansion then return rank end   -- exception(nullable): a decor the game tags with no expansion
    for _, name in ipairs(HDG.Expansion.Members(item.expansion)) do
        local index = HDG.Expansion.GetIndex(name)
        if index and index > rank then rank = index end   -- exception(nullable): a tag name EXPANSION_DATA does not know
    end
    return rank
end

-- Each order's sort key, smallest first. The key is worked out once per decor,
-- not once per comparison.
local SORT_KEYS = {
    newest = function(item) return -_expansionRank(item) end,
    cost   = function(item) return item.placementCost or 0 end,   -- exception(boundary): catalog struct field sparse
    owned  = function(item) return -HDG.HousingCatalogObserver:OwnedTotal(item.itemID) end,
    -- 12.2: the latest copy first. Decor the game has no date for go last, by name.
    acquired = function(item) return item.latestAcquiredDateTime and -item.latestAcquiredDateTime or math.huge end,  -- exception(nullable): the game dates only some decor
}

-- `items` in the chosen order: itself for "name" (how it arrived), a sorted copy otherwise.
local function _sortItems(items, sort)
    local keyOf = SORT_KEYS[sort]
    if not keyOf then return items end   -- exception(nullable): "name" has no key, the catalog order is it
    local out, key = {}, {}
    for i = 1, #items do
        local item = items[i]
        out[i], key[item] = item, keyOf(item)
    end
    table.sort(out, function(a, b)
        if key[a] ~= key[b] then return key[a] < key[b] end
        return _byName(a, b)
    end)
    return out
end

-- ===== The two match modes ===================================================

-- A heading row of the Best first list: "Fits 3 of 4 (11)". No itemID, so the row
-- factory wires no click and the header count skips it. Headings come only with
-- a second band, so "all" is never "all 1".
local function _bandRow(fit, fitOf, count)
    local label
    if fit < fitOf then
        label = HDG.Locale:Get("DECOR_BAND_SOME"):format(fit, fitOf, count)
    else
        label = HDG.Locale:Get("DECOR_BAND_ALL"):format(fitOf, count)
    end
    return { variantKey = "band:" .. fit, isBand = true, name = label, fit = fit, fitOf = fitOf,
             fullWidth = true, height = HDG.Constants.DECOR_STAGE.HEADING_HEIGHT }   -- as pictures: across the grid
end

-- Sort: Acquired's headings, by the latest copy against the day's start (mockup
-- signed off 2026-12-19): Today, Yesterday, This week, This month, Earlier, No date.
local DAY = 86400
local function _acquiredBand(item, today)
    local ts = item.latestAcquiredDateTime
    if not ts then return "NONE" end   -- exception(nullable): the game dates only some decor
    if ts >= today then return "TODAY" end
    if ts >= today - DAY then return "YESTERDAY" end
    if ts >= today - 6 * DAY then return "WEEK" end
    if ts >= today - 30 * DAY then return "MONTH" end
    return "EARLIER"
end

-- Decor in acquired order, under a heading per band. Headings only with a second
-- band, as Best first's: one "Today" over the whole list says nothing.
local function _emitAcquiredRows(out, sorted, f)
    local bands, last = 0, nil
    for _, item in ipairs(sorted) do
        local band = _acquiredBand(item, f.today)
        if band ~= last then bands, last = bands + 1, band end
    end
    last = nil
    for _, item in ipairs(sorted) do
        local band = _acquiredBand(item, f.today)
        if bands > 1 and band ~= last then
            out[#out + 1] = { variantKey = "band:acq:" .. band, isBand = true,
                              name = HDG.Locale:Get("DECOR_BAND_ACQ_" .. band),
                              fullWidth = true, height = HDG.Constants.DECOR_STAGE.HEADING_HEIGHT }
            last = band
        end
        _emitDecorRows(out, item, _stampDecorRow(item, f), f.dyedOnly)
    end
end

-- A list without fit headings, in the chosen order.
local function _emitInOrder(out, items, f)
    local sorted = _sortItems(items, f.sort)
    if f.sort == "acquired" then return _emitAcquiredRows(out, sorted, f) end
    for _, item in ipairs(sorted) do
        _emitDecorRows(out, item, _stampDecorRow(item, f), f.dyedOnly)
    end
end

-- Every filter: a decor is listed when it fits them all.
local function _allRows(all, f)
    local out = {}
    -- By name, the catalog's own order: rows are stamped as the walk finds them.
    -- (A second array of what passed was 37 KB on every search, favourite and
    -- count change with Decor open -- offline harness, 2026-11-22.)
    if not SORT_KEYS[f.sort] then
        for _, item in ipairs(all) do
            if f.passesBase(item) and _misses(item, f.units) == 0 then
                _emitDecorRows(out, item, _stampDecorRow(item, f), f.dyedOnly)
            end
        end
        return out
    end
    local items = {}
    for _, item in ipairs(all) do
        if f.passesBase(item) and _misses(item, f.units) == 0 then items[#items + 1] = item end
    end
    _emitInOrder(out, items, f)
    return out
end

-- Best first: the hard filters narrow as ever; every remaining decor is scored by
-- how many of the other filters it fits, and listed under a heading per score,
-- best first -- down to DECOR_BEST_MATCH_MAX_MISSES misses (half the filters once
-- there are many), and never a decor that fits none.
local function _bestRows(all, f, hard, soft)
    local of = #soft
    -- Two misses at most -- or half, once that is the looser of the two: a dozen
    -- ticks (Find similar) would otherwise list next to nothing.
    local floor = math.max(1, math.min(of - HDG.Constants.DECOR_BEST_MATCH_MAX_MISSES, math.ceil(of / 2)))
    local bands = {}
    for _, item in ipairs(all) do
        if f.passesBase(item) and _misses(item, hard) == 0 then
            local fit = of - _misses(item, soft)
            if fit >= floor then
                local band = bands[fit]
                if not band then
                    band = {}
                    bands[fit] = band
                end
                band[#band + 1] = item
            end
        end
    end
    -- Headings and scores only when some decor falls short. Best first is the
    -- default, so a list in which every decor fits every filter reads as the
    -- plain list it is (Sort: Acquired's date headings included).
    local short = false
    for fit = of - 1, floor, -1 do
        if bands[fit] then short = true end
    end
    local out = {}
    for fit = of, floor, -1 do
        local band = bands[fit]
        if band and not short then   -- exception(nullable): no decor scored this fit
            _emitInOrder(out, band, f)
        elseif band then
            out[#out + 1] = _bandRow(fit, of, #band)
            for _, item in ipairs(_sortItems(band, f.sort)) do
                _emitDecorRows(out, item, _stampDecorRow(item, f, fit, of), f.dyedOnly)
            end
        end
    end
    return out
end

-- The Decor list's rows, before the Stored sort. Apart from decor.items so the
-- Destroy list's sort pin, which every tab switch clears, never reaches the
-- rows: outside Stored mode decor.items hands the list this same table back and
-- the list skips its refill (2,000 rows restamped and refilled on every switch in
-- and out of Decor, memory plan 2026-10-19 sec 6).
Selectors:Register("decor.matchingRows", {
    -- Memoized: decor.headerLabel calls through decor.items for "shown N", which
    -- would double-walk ~2000 items per dispatch without caching.
    memoized = true,
    -- The rows' owned count is the catalog observer's own OwnedTotal (review L1, 10-31).
    reads = { "session.resolvers.catalog.tick" },
    calls = {
        "decor.allItems",
        "decor.passesBase",
        "decor.filterUnits",
        "decor.filterTicks",
        "decor.match",
        "decor.sort",
        "decor.onlyStored",
        "decor.isCollected",
        "decor.destroyableCount",
        "decor.isFavorite",
        "decor.craftableState",
        -- Not the selection: the list stamps it on its rows (decor.pickStates), so a
        -- click never rebuilds the list.
    },
    fn = function(state, ctx)
        local all = Selectors:Call("decor.allItems", state, ctx)
        -- Resolve all per-item predicates once (not per row) and bundle into `f`.
        local f = {
            passesBase       = Selectors:Call("decor.passesBase",       state, ctx),
            units            = Selectors:Call("decor.filterUnits",      state, ctx),
            sort             = Selectors:Call("decor.sort",             state, ctx),
            onlyStored       = Selectors:Call("decor.onlyStored",       state, ctx),
            isCollected      = Selectors:Call("decor.isCollected",      state, ctx),
            isFavorite       = Selectors:Call("decor.isFavorite",       state, ctx),
            craftableState   = Selectors:Call("decor.craftableState",   state, ctx),
            destroyableCount = Selectors:Call("decor.destroyableCount", state, ctx),
            dyedOnly         = Selectors:Call("decor.filterTicks",      state, ctx)[HDG.DecorFilters.Tick("status", "dyed")] == true,
            -- Sort: Acquired's Today / Yesterday. Kept until the list next rebuilds.
            today            = HDG.Format.DayStart(_G.time()),  -- exception(boundary): wall clock for the date headings
        }
        if Selectors:Call("decor.match", state, ctx) == "best" then
            local hard, soft = _splitUnits(f.units)
            -- Nothing to score: Best first is Every filter.
            if #soft > 0 then return _bestRows(all, f, hard, soft) end
        end
        return _allRows(all, f)
    end,
})

-- The Decor list. Stored mode (the Destroy list) sorts most-cluttering first
-- (destroyable count desc, name asc), by the pinned counts once the player has
-- destroyed from it -- into a copy, because decor.matchingRows' table is memoized.
-- Best first's headings have nothing to do there: they are dropped.
Selectors:Register("decor.items", {
    memoized = true,
    calls = { "decor.matchingRows", "decor.onlyStored", "decor.pinnedSortCounts" },
    fn = function(state, ctx)
        local rows = Selectors:Call("decor.matchingRows", state, ctx)
        if not Selectors:Call("decor.onlyStored", state, ctx) then return rows end
        local pinned = Selectors:Call("decor.pinnedSortCounts", state, ctx)
        local out = {}
        for _, row in ipairs(rows) do
            if not row.isBand then out[#out + 1] = row end
        end
        table.sort(out, function(a, b)
            local da, db = _sortCount(a, pinned), _sortCount(b, pinned)
            if da ~= db then return da > db end
            local na, nb = a.name or "", b.name or ""   -- exception(boundary): the catalog can answer a row before its name
            if na ~= nb then return na < nb end
            -- Two stacks of one decor, or two decor of one name: without this the
            -- sort is free to swap them between rebuilds.
            return a.variantKey < b.variantKey
        end)
        return out
    end,
})

-- The Destroy decor list's sort order, pinned by the first destroy from it
-- (DECOR_PIN_STORED_SORT) so rows stay put while the player works down it.
Selectors:Register("decor.pinnedSortCounts", {
    reads = {"session.ui.decor.pinnedSortCounts"},
    fn = function(state, ctx)
        return state.session.ui.decor.pinnedSortCounts   -- exception(nullable): nil = not pinned, sort by live counts
    end,
})

-- Decor selection. Detail pane + model preview bind through this chain.
Selectors:Register("decor.selectedItemID", {
    memoized = true,
    reads = {"session.ui.decor.selectedItemID", "session.resolvers.staticData.tick"},
    fn = function(state, ctx)
        local d = state.session.ui.decor
        return d.selectedItemID or nil
    end,
})
-- Which variant row is selected ("itemID:variantIdentifier" or "itemID:base").
-- Drives the dyed model preview; the list's highlight is decor.pickStates.
Selectors:Register("decor.selectedVariantKey", {
    memoized = true,
    reads = {"session.ui.decor.selectedVariantKey"},
    fn = function(state, ctx)
        return state.session.ui.decor.selectedVariantKey or nil
    end,
})

-- ===== The selection ========================================================
-- The selected rows: { { itemID, variantKey } }, one or several (DECOR_SELECT,
-- DECOR_PICK). A piece's undyed row and its dyed stacks are rows of their own.
Selectors:Register("decor.picks", {
    reads = {"session.ui.decor.picks"},
    fn = function(state, ctx) return state.session.ui.decor.picks end,
})

-- Several picked: the wall of pictures takes the one picture's place.
Selectors:Register("decor.hasManyPicks", {
    calls = {"decor.picks"},
    fn = function(state, ctx) return #Selectors:Call("decor.picks", state, ctx) > 1 end,
})

-- { [variantKey] = state } for the list's rows: "only" = the one selected row,
-- "shown" = of several, the one in the preview, "picked" = any other of them.
Selectors:Register("decor.pickStates", {
    memoized = true,
    calls = {"decor.picks", "decor.selectedVariantKey"},
    fn = function(state, ctx)
        local picks = Selectors:Call("decor.picks", state, ctx)
        local shown = Selectors:Call("decor.selectedVariantKey", state, ctx)
        local out = {}
        for _, pick in ipairs(picks) do out[pick.variantKey] = "picked" end
        if shown then out[shown] = #picks > 1 and "shown" or "only" end
        return out
    end,
})

-- The picks' card: one row per pick, by name, with its main source's tag.
Selectors:Register("decor.pickRows", {
    memoized = true,
    calls = {"decor.picks"},
    reads = {"session.resolvers.catalog.tick", "account.config.scheme", "account.config.locale"},
    fn = function(state, ctx)
        local out = {}
        for _, pick in ipairs(Selectors:Call("decor.picks", state, ctx)) do
            local row = HDG.HousingCatalogObserver:GetRow(pick.itemID)
            if row then   -- exception(nullable): the catalog is cold
                local kind = HDG.Constants.SOURCE_KIND_BY_DONOR[row.sourceType]
                out[#out + 1] = {
                    itemID = pick.itemID, variantKey = pick.variantKey,
                    name = row.name or "?",   -- exception(boundary): the catalog can answer a row before its name
                    chip = kind and HDG.Theme:SourceChip(kind.key) or "",
                }
            end
        end
        table.sort(out, function(a, b)
            if a.name ~= b.name then return a.name < b.name end
            return a.variantKey < b.variantKey
        end)
        return out
    end,
})

-- What the shared buttons act on: each decor once, however many of its dyed
-- stacks are picked.
Selectors:Register("decor.pickedItemIDs", {
    memoized = true,
    calls = {"decor.picks"},
    fn = function(state, ctx)
        local seen, out = {}, {}
        for _, pick in ipairs(Selectors:Call("decor.picks", state, ctx)) do
            if not seen[pick.itemID] then
                seen[pick.itemID] = true
                out[#out + 1] = pick.itemID
            end
        end
        return out
    end,
})
-- Those of them a recipe makes.
Selectors:Register("decor.pickedCraftIDs", {
    memoized = true,
    calls = {"decor.pickedItemIDs", "decor.craftableState"},
    fn = function(state, ctx)
        local craftable, out = Selectors:Call("decor.craftableState", state, ctx), {}
        for _, itemID in ipairs(Selectors:Call("decor.pickedItemIDs", state, ctx)) do
            if craftable(itemID) ~= HDG.Constants.RECIPE_STATE.NotARecipe then out[#out + 1] = itemID end
        end
        return out
    end,
})
Selectors:Register("decor.hasPickedCraft", {
    calls = {"decor.pickedCraftIDs"},
    fn = function(state, ctx) return #Selectors:Call("decor.pickedCraftIDs", state, ctx) > 0 end,
})
Selectors:Register("decor.picksAllFavorite", {
    calls = {"decor.pickedItemIDs", "decor.isFavorite"},
    fn = function(state, ctx)
        local isFavorite = Selectors:Call("decor.isFavorite", state, ctx)
        local itemIDs = Selectors:Call("decor.pickedItemIDs", state, ctx)
        for _, itemID in ipairs(itemIDs) do
            if not isFavorite(itemID) then return false end
        end
        return #itemIDs > 0
    end,
})

local function _withCount(text, itemIDs) return ("%s (%d)"):format(text, #itemIDs) end

Selectors:Register("decor.picksTitle", {
    calls = {"decor.picks"},
    reads = {"account.config.locale"},
    fn = function(state, ctx)
        return HDG.Locale:Get("DECOR_PICKS_TITLE"):format(#Selectors:Call("decor.picks", state, ctx))
    end,
})

Selectors:Register("decor.picksQueueText", {
    calls = {"decor.pickedCraftIDs"},
    reads = {"account.config.locale"},
    fn = function(state, ctx)
        return _withCount(HDG.Locale:Get("DECOR_QUEUE_RECIPES"), Selectors:Call("decor.pickedCraftIDs", state, ctx))
    end,
})

-- Observer is primary. Returns nil while catalog loads (layout shows loading panel).
-- destroyTarget: what a destroy acts on for one Decor row -- that row's own
-- variant. variantKey "<itemID>:<variantIdentifier>" names a dyed variant;
-- anything else ("<itemID>:base", or nil) is the undyed stack. Returns the
-- entryVariantID DestroyEntry takes and the stored copies of THAT variant: the
-- base entry's aggregate destroyableInstanceCount is off by one, and a destroy
-- through the base entry never touches dyed copies. nil when the catalog has no
-- row. ONE rule for the detail panel's Destroy button and the selected
-- row's Destroy 1, so the two can never disagree about which copies go.
Selectors:Register("decor.destroyTarget", {
    reads = {"session.resolvers.catalog.tick"},
    fn = function(state, ctx)
        local byItemID = HDG.HousingCatalogObserver.byItemID
        return function(itemID, variantKey)
            local row = byItemID[itemID]
            if not row then return nil end   -- exception(nullable): catalog lookup can miss
            if variantKey and row.dyedVariants then
                for _, dv in ipairs(row.dyedVariants) do
                    if variantKey == tostring(itemID) .. ":" .. tostring(dv.variantIdentifier) then
                        return dv.entryID, dv.numStored
                    end
                end
            end
            return row.entryID, row.undyedNumStored or row.quantity  -- exception(nullable): undyedNumStored nil for non-customizable decor -> all copies undyed
        end
    end,
})

-- destroyProgress: { total, done, name } while HDGR_DestroyQueue runs, nil
-- otherwise. `done` is copies the server took, never copies merely sent.
Selectors:Register("decor.destroyProgress", {
    reads = {"session.destroying"},
    fn = function(state, ctx)
        return state.session.destroying   -- exception(nullable): nil = no run
    end,
})

Selectors:Register("decor.selectedItem", {
    memoized = true,
    calls = {"decor.selectedItemID", "decor.selectedVariantKey", "decor.destroyTarget"},
    reads = {"session.resolvers.catalog.tick", "session.identity.factionGroup"},
    fn = function(state, ctx)
        local id = Selectors:Call("decor.selectedItemID", state, ctx)
        if not id then return nil end
        local row = HDG.HousingCatalogObserver:GetRow(id)
        if not row then return nil end  -- catalog cold or item not in catalog
        -- Primary vendor -- the map/waypoint target and the source-line hyperlink.
        -- NOT a source-priority decision any more: this panel used to recompute
        -- its own vendor-first sourceType while the bake ran quest-first, so the
        -- detail panel and the tooltip for one piece could name different sources.
        local firstVendor = row.vendors and row.vendors[1]
        local mapVendor   = row.vendors and HDG.VendorRank.MapVendor(row.vendors, state.session.identity.factionGroup)
        -- The source line names the spot Map goes to when Map's vendor is the merchant
        -- it names: Jaluu the Generous stands in a shrine per side, and the bake's
        -- first spot is one side's for everyone.
        local lineVendor, lineZone = firstVendor, row.sourceDetail
        if mapVendor and mapVendor.name == row.sourceName then   -- exception(nullable): no vendor with a location
            lineVendor, lineZone = mapVendor, mapVendor.zone
        end

        -- Destroy identity: the selected row's own variant (decor.destroyTarget).
        local vEntryID, vDestroyable = Selectors:Call("decor.destroyTarget", state, ctx)(
            id, Selectors:Call("decor.selectedVariantKey", state, ctx))
        return {
            itemID        = id,
            decorID       = row.decorID,
            name          = row.name or "Unknown",
            profession    = (row.recipe and row.recipe.profession) or "?",
            expansion     = row.expansion or "?",
            sourceType    = row.sourceType,   -- baked vendor-first (_bakeSourceTypes)
            sourceName    = row.sourceName,
            sourceDetail  = lineZone,  -- vendor zone only; nil for a source with no detail
            sourceNpcID   = lineVendor and lineVendor.npcID or nil,  -- exception(nullable): non-vendor sources have no npc; drives the source-line vendor hyperlink
            -- Sold by a vendor at all: + Map / + Way show (greyed when `vendor` is nil).
            hasVendor     = firstVendor ~= nil,
            -- The Map / Way target (same shape Shop-by-Vendor feeds HDG.Waypoints).
            vendor        = mapVendor
                            and { mapID = mapVendor.mapID, x = mapVendor.x, y = mapVendor.y,
                                  name = mapVendor.name, zone = mapVendor.zone, side = mapVendor.side }
                            or nil,  -- exception(nullable): non-vendor decor / no vendor has a location
            sourceTags    = row.sourceTags,   -- full baked tag list for the detail chip strip
            canCustomize  = row.canCustomize or false,
            isOwned       = row.isOwned or false,
            numStored     = row.quantity,
            categoryName             = row.categoryName,
            subcategoryName          = row.subcategoryName,
            isUniqueTrophy           = row.isUniqueTrophy or false,
            isAllowedIndoors         = row.isAllowedIndoors,
            isAllowedOutdoors        = row.isAllowedOutdoors,
            placementCost            = row.placementCost or 0,  -- exception(boundary): catalog struct field sparse
            numPlaced                = row.numPlaced,
            destroyableInstanceCount = vDestroyable,
            firstAcquisitionBonus    = row.firstAcquisitionBonus,
            dataTagsByID             = row.dataTagsByID,
            entryID                  = vEntryID,
        }
    end,
})

-- True when decor.selectedItem resolves to a non-nil record (e.g. Cart+ button gate).
Selectors:Register("decor.hasSelectedItem", {
    calls = {"decor.selectedItem"},
    fn = function(state, ctx)
        return Selectors:Call("decor.selectedItem", state, ctx) ~= nil
    end,
})

-- True when a recipe makes the selected decor -> Queue recipe is shown.
Selectors:Register("decor.selectedItemIsCraftable", {
    calls = {"decor.selectedItemID", "decor.craftableState"},
    fn = function(state, ctx)
        local id = Selectors:Call("decor.selectedItemID", state, ctx)
        return id ~= nil and Selectors:Call("decor.craftableState", state, ctx)(id) ~= HDG.Constants.RECIPE_STATE.NotARecipe
    end,
})

-- Where the RECIPE comes from, for a crafted piece: "Recipe: Profession
-- Trainer -- Classic Alchemy (25)". Distinct from the Profession line above,
-- which says what skill makes it; this says how you get the pattern.
--
-- Reference data, shown whether or not the recipe is known (owner ruling
-- 2026-08-31). Collapses to "" when the piece is not crafted, when the recipe
-- has no acquisition text (about 1 in 20), or before the resolver's first fill
-- -- so an absent answer reads as absent rather than as an empty row.
--
-- "Crafted" is recipes.db's answer: the seed, then the player's own capture for
-- a recipe the seed doesn't ship (owner ruling 2026-10-31). The row's CRAFTED
-- headline can't say it: the catalog bake reads the seed only, so a capture-only
-- piece never gets one. Every seed recipe in the recorded catalog has that
-- headline (305 of 305), so for them the line shows exactly as before.
--
-- session.resolvers.recipeSource.tick is the facade's declared read: without
-- it, a card opened before the first fill would never repaint with the answer.
Selectors:Register("decor.selectedItem.recipeSource", {
    reads = {"account.config.scheme", "session.resolvers.recipeSource.tick"},
    calls = {"decor.selectedItem", "recipes.db"},
    fn = function(state, ctx)
        local v = Selectors:Call("decor.selectedItem", state, ctx)
        if not v then return "" end
        local sources = HDG.ProfessionScanner:GetRecipeSourceForItem(v.itemID, Selectors:Call("recipes.db", state, ctx))
        local best    = HDG.RecipeSourceParse.Best(sources)
        if not best then return "" end
        local where = best.name or ""
        if best.zone and best.zone ~= "" then where = where .. " (" .. best.zone .. ")" end
        -- The kind normally adds the "how" the line's own label cannot say
        -- ("Recipe: Profession Trainer -- Classic Alchemy"). When the game's own
        -- kind IS "Recipe", repeating it reads as a stutter -- "Recipe: Recipe
        -- -- Purchasable on the Auction House" -- so the value stands alone.
        local text = (best.kind == "Recipe") and where
                     or (best.kind .. " -- " .. where)
        local accent = HDG.Theme:ColorCode("semantic.accent")
        local body   = HDG.Theme:GetTextStateColorToken("known_self")
        return string.format("%sRecipe:|r %s%s|r", accent, body, text)
    end,
})

-- Under the Collected line: when or with what the vendor sells it (DecorFormat:Condition),
-- else the named vendor's curated note ("Dragonflight Timewalking only"); "" without either.
Selectors:Register("decor.selectedItem.vendorNote", {
    calls = {"decor.selectedItem"},
    fn = function(state, ctx)
        local v = Selectors:Call("decor.selectedItem", state, ctx)
        if not v then return "" end
        local condition = HDG.DecorFormat:Condition(v)
        if condition then return condition end   -- exception(nullable): holiday stock and garrison vendors only
        if not v.sourceNpcID then return "" end
        return HDG.StaticData.VendorAugment:Get(v.sourceNpcID).note or ""  -- exception(nullable): a curated note, on some vendors only
    end,
})

-- Tags line: the player's own first, in the theme's gold, then the game's (Styles +
-- Factions, baked as row.tagsLabel at BuildRow). One line, cut at its end. This, when it was
-- acquired and its expansion are for the facts on the picture: colours for a dark ground.
Selectors:Register("decor.selectedItem.tagsLabel", {
    reads = {"account.config.scheme", "account.myTags", "session.resolvers.catalog.tick"},
    calls = {"decor.selectedItemID"},
    fn = function(state, ctx)
        local id = Selectors:Call("decor.selectedItemID", state, ctx)
        if not id then return "" end
        local row = HDG.HousingCatalogObserver:GetRow(id)
        local parts, mine = {}, state.account.myTags[id]
        if mine then   -- exception(nullable): most decor carries no tag of the player's
            parts[1] = HDG.Theme:ColorCode("ondark.warning") .. table.concat(_myTagNames(mine), ", ") .. "|r"
        end
        if row and row.tagsLabel and row.tagsLabel ~= "" then
            parts[#parts + 1] = HDG.Theme:ColorCode("ondark.success") .. row.tagsLabel .. "|r"
        end
        if #parts == 0 then return "" end
        return HDG.Theme:ColorCode("ondark.accent") .. "Tags:|r " .. table.concat(parts, ", ")
    end,
})

-- Acquired line (12.2's dates): "Acquired: today, 9:34 PM (first 3 Dec)", the first
-- only when it came on an earlier day. "" when the game has no date for the decor.
Selectors:Register("decor.selectedItem.acquiredLabel", {
    reads = {"account.config.scheme", "session.resolvers.catalog.tick"},
    calls = {"decor.selectedItemID"},
    fn = function(state, ctx)
        local id = Selectors:Call("decor.selectedItemID", state, ctx)
        if not id then return "" end
        local row = HDG.HousingCatalogObserver:GetRow(id)
        if not (row and row.latestAcquiredDateTime) then return "" end   -- exception(nullable): the game dates only some decor
        local Fmt = HDG.Format
        local when = Fmt.AcquiredSpan(row.earliestAcquiredDateTime, row.latestAcquiredDateTime,
                                      Fmt.DayStart(_G.time()))   -- exception(boundary): wall clock for today / yesterday
        return HDG.Theme:ColorCode("ondark.accent") .. HDG.Locale:Get("DECOR_ACQUIRED") .. "|r "
            .. HDG.Theme:ColorCode("ondark.text") .. when .. "|r"
    end,
})

-- Expansion label: baked at BuildRow as row.expansionLabel (Palette is scheme-invariant).
Selectors:Register("decor.selectedItem.headerExpansion", {
    reads = {"session.resolvers.catalog.tick"},
    calls = {"decor.selectedItemID"},
    fn = function(state, ctx)
        local id = Selectors:Call("decor.selectedItemID", state, ctx)
        if not id then return "" end
        local row = HDG.HousingCatalogObserver:GetRow(id)
        return (row and row.expansionLabel) or ""
    end,
})

-- Destroyable flag for the destroy-button widget (visibility / enabled).
-- True when the catalog row reports at least one destroyable instance.
Selectors:Register("decor.selectedItem.destroyable", {
    calls = {"decor.selectedItem"},
    fn = function(state, ctx)
        local v = Selectors:Call("decor.selectedItem", state, ctx)
        return v and (v.destroyableInstanceCount or 0) > 0 or false
    end,
})

-- Destroy button: only show when Stored filter is active AND a destroyable item
-- is selected. Destructive action gated behind the intentional Stored toggle.
Selectors:Register("decor.showDestroyButton", {
    calls = {"decor.onlyStored", "decor.selectedItem.destroyable"},
    fn = function(state, ctx)
        local onlyStored  = Selectors:Call("decor.onlyStored", state, ctx)
        local destroyable = Selectors:Call("decor.selectedItem.destroyable", state, ctx)
        return onlyStored == true and destroyable == true
    end,
})

-- (Dye-variant swatch selectors removed with the in-card variant strip:
-- decor.selectedItem.variants / selectedVariantIdentifier / variantSlot.* /
-- hasVariants. The owned-dyed-variant ROWS + dye-dots still use row.dyedVariants
-- via decor.items + decor.isDyed -- that system is untouched.)

-- User-note text for the note editbox. Empty string when no note set.
Selectors:Register("decor.selectedItem.note", {
    calls = {"decor.selectedItemID"},
    reads = {"account.userNotes"},
    fn = function(state, ctx)
        local id = Selectors:Call("decor.selectedItemID", state, ctx)
        if not id then return "" end
        local notes = state.account.userNotes
        local n = notes[id]
        return (n and n.text) or ""
    end,
})

-- (decor.previewInfo removed: model preview dispatcher resolves selectedItemID
--  -> previewInfo at the UI seam where the Blizzard catalog API call belongs.)

-- Rich header: "1557/1958 (79%)" + "  *  M shown" when any filter is active.
Selectors:Register("decor.headerDenominator", {
    memoized = true,
    calls = {"decor.allItems"},
    fn = function(state, ctx)
        local all = Selectors:Call("decor.allItems", state, ctx)
        return #all
    end,
})

-- What the list holds, for its heading: { shown = decor }. Read off
-- decor.matchingRows, where a decor's rows sit together (its base row, then its dyed
-- stacks), so a decor is counted where its itemID first appears -- no set of the decor
-- seen. (That set was 74 KB on every update of the count line, perf profile
-- 2026-11-22.) Owned dyed stacks would inflate the count every time something is dyed.
Selectors:Register("decor.listSummary", {
    memoized = true,
    calls = {"decor.matchingRows"},
    fn = function(state, ctx)
        local shown, last = 0, nil
        for _, row in ipairs(Selectors:Call("decor.matchingRows", state, ctx)) do
            local id = row.itemID
            if id and id ~= last then   -- exception(nullable): a Best fit heading has no itemID
                last = id
                shown = shown + 1
            end
        end
        return { shown = shown }
    end,
})

-- The heading over the list: "2,484 decor", or what the filters leave of them.
Selectors:Register("decor.countLabel", {
    calls = {"decor.headerDenominator", "decor.filterActive", "decor.listSummary", "decor.searchSaid"},
    fn = function(state, ctx)
        local all = Selectors:Call("decor.headerDenominator", state, ctx)
        if all == 0 then return "" end   -- the catalog has not loaded
        if not Selectors:Call("decor.filterActive", state, ctx) then
            return HDG.Locale:Get("DECOR_COUNT_ALL"):format(HDG.Format.FormatAmount(all))
        end
        local shown = Selectors:Call("decor.listSummary", state, ctx).shown
        local said = Selectors:Call("decor.searchSaid", state, ctx)
        if shown == 0 then return said and HDG.Locale:Get("DECOR_COUNT_NONE_FOR"):format(said) or HDG.Locale:Get("DECOR_COUNT_NONE") end
        if said then return HDG.Locale:Get("DECOR_COUNT_FOUND_FOR"):format(HDG.Format.FormatAmount(shown), said) end
        return HDG.Locale:Get("DECOR_COUNT_FOUND"):format(HDG.Format.FormatAmount(shown))
    end,
})

-- ============================================================================
-- Per-item flag selectors + aggregates
-- ============================================================================
-- Each returns a curried (itemID) -> bool. Closure holds the data lookup;
-- O(1) per item. Hot filter toggles NEVER invalidate these (per ADR-012).

-- isCollected: via Observer:IsOwned (same predicate as BuildRow/PatchCounts/HouseAggregator).
-- Re-fires on the catalog resolver signal (full sweep stamps the generation;
-- incremental PatchCounts invalidates the path signal-only).
Selectors:Register("decor.isCollected", {
    memoized = true,
    reads = {"session.resolvers.catalog.tick"},
    fn = function(state, ctx)
        return function(itemID)
            return HDG.HousingCatalogObserver:IsOwned(itemID)
        end
    end,
})

-- isStored: has destroyable stored copies. quantity (= totalNumStored) > 0 and not a unique
-- trophy. (Was destroyableInstanceCount > 0, but that aggregate is off-by-one -- it read 0 for
-- a lone stored copy and wrongly hid single-copy items from the Stored filter. The old gate
-- excluded trophies only as a side effect of their dic being 0; now it's explicit.)
Selectors:Register("decor.isStored", {
    reads = {"session.resolvers.catalog.tick"},
    fn = function(state, ctx)
        local byItemID = HDG.HousingCatalogObserver.byItemID
        return function(itemID)
            local row = byItemID[itemID]
            -- Stored copies are destroyable (placed ones aren't); unique trophies never are.
            return row.quantity > 0 and not row.isUniqueTrophy
        end
    end,
})

-- destroyableCount: destroyable copies in storage. Used for row stamping + sort order.
-- Called for catalog rows only (the list walks byItemID), whose counts the observer fills.
Selectors:Register("decor.destroyableCount", {
    reads = {"session.resolvers.catalog.tick"},
    fn = function(state, ctx)
        local byItemID = HDG.HousingCatalogObserver.byItemID
        return function(itemID)
            local row = byItemID[itemID]
            -- Undyed row count = the vid=0 variant's real numStored (Blizzard's
            -- GetEntryQuantity), plus remainingRedeemable which redemptions grant as the
            -- base variant -- NOT the aggregate destroyableInstanceCount.
            local undyed = row.undyedNumStored or row.quantity   -- exception(nullable): undyedNumStored nil for non-customizable decor -> all copies undyed
            return undyed + row.remainingRedeemable
        end
    end,
})

-- isFavorite: account.favorites membership.
Selectors:Register("decor.isFavorite", {
    reads = {"account.favorites"},
    fn = function(state, ctx)
        local favs = state.account.favorites
        return function(itemID) return favs[itemID] == true end
    end,
})

Selectors:Register("decor.favoriteButtonText", {
    reads = {"account.config.locale"},
    fn = function()
        return ("|A:%s:12:12|a %s"):format(HDG.Constants.FAVORITE_ATLAS, HDG.Locale:Get("DECOR_FAVORITE_BTN"))
    end,
})

-- craftableState: 4-state recipe knowledge enum (HDG.Constants.RECIPE_STATE). A recipe
-- is any recipes.db entry (seed + capture); who knows it is recipes.knowledge.
Selectors:Register("decor.craftableState", {
    calls = {"recipes.db", "recipes.knowledge"},
    fn = function(state, ctx)
        local db        = Selectors:Call("recipes.db", state, ctx)
        local knowledge = Selectors:Call("recipes.knowledge", state, ctx)
        local mine, alts = knowledge.mine, knowledge.alts
        local S = HDG.Constants.RECIPE_STATE
        return function(itemID)
            if db[itemID] == nil then return S.NotARecipe end
            if mine[itemID] then return S.KnownByCharacter end
            if alts[itemID] then return S.KnownByAlt end
            return S.UnknownOnAccount
        end
    end,
})

-- ===== Filter state surface ===================================================
-- The filter strip's bindings, and the inputs decor.matchingRows composes.

-- "decor" or "pets": which list the tab shows (the Decor | Pets switch).
Selectors:Register("decor.mode", {
    reads = {"session.ui.decor.mode"},
    fn = function(state, ctx)
        return state.session.ui.decor.mode
    end,
})

-- How the list answers the ticks: "all" (a decor has to fit every filter) or
-- "best" (the closest fits first).
Selectors:Register("decor.match", {
    reads = {"session.ui.decor.match"},
    fn = function(state, ctx)
        return state.session.ui.decor.match
    end,
})

-- One boolean per switch position, for the buttons' `active` bindings.
for _, mode in ipairs({ "decor", "pets" }) do
    Selectors:Register("decor.isMode_" .. mode, {
        calls = {"decor.mode"},
        fn = function(state, ctx)
            return Selectors:Call("decor.mode", state, ctx) == mode
        end,
    })
end

-- The Sort menu's two parts: the list's order, and how it answers the filters. A row's
-- value names its part ("sort:name", "match:all"); DECOR_SET_LIST_ORDER writes it.
local function _addOrderRows(items, part, values, prefix)
    items[#items + 1] = { kind = "title", text = HDG.Locale:Get(prefix .. "TITLE") }
    for _, value in ipairs(values) do
        items[#items + 1] = { value = part .. ":" .. value, text = HDG.Locale:Get(prefix .. value:upper()) }
    end
end

-- The list's sort order (Constants.DECOR_SORTS).
Selectors:Register("decor.sort", {
    reads = {"session.ui.decor.sort"},
    fn = function(state, ctx)
        return state.session.ui.decor.sort
    end,
})

Selectors:Register("decor.sortMenuItems", {
    fn = function(state, ctx)
        local items = {}
        _addOrderRows(items, "sort", HDG.Constants.DECOR_SORTS, "DECOR_SORT_")
        _addOrderRows(items, "match", HDG.Constants.DECOR_MATCHES, "DECOR_SHOW_")
        return items
    end,
})
Selectors:Register("decor.sortMenuTicks", {
    calls = {"decor.sort", "decor.match"},
    fn = function(state, ctx)
        return { ["sort:" .. Selectors:Call("decor.sort", state, ctx)] = true,
                 ["match:" .. Selectors:Call("decor.match", state, ctx)] = true }
    end,
})
Selectors:Register("decor.sortButtonText", {
    calls = {"decor.sort"},
    fn = function(state, ctx)
        local sort = Selectors:Call("decor.sort", state, ctx)
        return HDG.Locale:Get("DECOR_SORT_PREFIX") .. HDG.Locale:Get("DECOR_SORT_" .. sort:upper())
    end,
})

-- The filter menus' ticks: { ["group:value"] = true } (Core/HDGR_DecorFilters.lua).
Selectors:Register("decor.filterTicks", {
    reads = {"session.ui.decor.filters.ticks"},
    fn = function(state, ctx)
        return state.session.ui.decor.filters.ticks
    end,
})

-- The Decor Browser heading's Uncollected button: the Collection menu's tick.
Selectors:Register("decor.onlyUncollected", {
    calls = {"decor.filterTicks"},
    fn = function(state, ctx)
        return Selectors:Call("decor.filterTicks", state, ctx)[DF.Tick("status", "uncollected")] == true
    end,
})

-- The heart beside it: the Collection menu's Favorites tick.
Selectors:Register("decor.onlyFavorites", {
    calls = {"decor.filterTicks"},
    fn = function(state, ctx)
        return Selectors:Call("decor.filterTicks", state, ctx)[DF.Tick("status", "favorites")] == true
    end,
})

Selectors:Register("decor.onlyStored", {
    reads = {"session.ui.decor.filters.onlyStored"},
    fn = function(state, ctx)
        local d = state.session.ui.decor
        return d.filters.onlyStored == true
    end,
})

-- (decor.onlyDyed / decor.onlyDyeable retired: Dyed and Dyeable are ticks of the
--  Collection menu.)

-- Curried per-item flag for dyed-or-dyeable filtering. Reads catalog row
-- data populated by ReconcileFull.
Selectors:Register("decor.isDyeable", {
    reads = {"session.resolvers.catalog.tick"},
    fn = function(state, ctx)
        local byItemID = HDG.HousingCatalogObserver.byItemID
        return function(itemID)
            local row = byItemID[itemID]
            return row and row.canCustomize == true or false
        end
    end,
})
Selectors:Register("decor.isDyed", {
    reads = {"session.resolvers.catalog.tick"},
    fn = function(state, ctx)
        local byItemID = HDG.HousingCatalogObserver.byItemID
        return function(itemID)
            local row = byItemID[itemID]
            -- row.dyedVariants is baked by the observer (_bakeVariantDyes) =
            -- owned variants (numStored>0) with an applied dye. Single source of
            -- truth, shared with the decor.matchingRows per-variant expansion.
            return (row and row.dyedVariants and #row.dyedVariants > 0) or false
        end
    end,
})

-- Curried per-item flag for the "New in <patch>" tick. newIds = the batch of
-- itemIDs that appeared in the live catalog under the current client build
-- (observer snapshot diff at _CommitSweep; the first-ever sweep seeds the
-- snapshot silently, so a fresh install has no batch).
Selectors:Register("decor.isNew", {
    reads = {"account.catalogVintage"},
    fn = function(state, ctx)
        local newIds = state.account.catalogVintage.newIds
        return function(itemID) return newIds[itemID] == true end
    end,
})

-- The Collection menu's flags: { [value] = fn(itemID) -> boolean }, one per value
-- of the `status` group (Constants.DECOR_FILTER_GROUPS).
Selectors:Register("decor.filterFlags", {
    reads = {"session.resolvers.catalog.tick"},
    calls = {"decor.isCollected", "decor.isFavorite", "decor.isDyed", "decor.isDyeable", "decor.isNew"},
    fn = function(state, ctx)
        local isCollected = Selectors:Call("decor.isCollected", state, ctx)
        local byItemID = HDG.HousingCatalogObserver.byItemID
        return {
            collected   = isCollected,
            uncollected = function(itemID) return not isCollected(itemID) end,
            favorites   = Selectors:Call("decor.isFavorite", state, ctx),
            -- Decor currently placed in a house (catalog live numPlaced > 0).
            placed      = function(itemID) return byItemID[itemID].numPlaced > 0 end,
            dyeable     = Selectors:Call("decor.isDyeable", state, ctx),
            dyed        = Selectors:Call("decor.isDyed", state, ctx),
            -- Eligible for first-acquisition House XP AND not yet owned.
            housexp     = function(itemID)
                if isCollected(itemID) then return false end
                return byItemID[itemID].firstAcquisitionBonus > 0
            end,
            -- A redeemable token is outstanding AND no copy has been claimed yet
            -- (nothing in storage, nothing placed) -- i.e. still waiting to redeem.
            redeemable  = function(itemID)
                local row = byItemID[itemID]
                return row.remainingRedeemable > 0 and row.quantity == 0 and row.numPlaced == 0
            end,
            new         = Selectors:Call("decor.isNew", state, ctx),
        }
    end,
})

-- What a catalog row does not carry, for DecorFilters (`known`): the collection
-- flags, and the recipe book -- shipped plus captured, so a decor whose recipe was
-- read off a profession window is crafted before HDG ships that recipe (owner
-- ruling 2026-10-31, as the old Crafted tag had it) -- and the player's own tags.
Selectors:Register("decor.filterKnown", {
    reads = {"account.myTags"},
    calls = {"decor.filterFlags", "recipes.db"},
    fn = function(state, ctx)
        return { flags   = Selectors:Call("decor.filterFlags", state, ctx),
                 recipes = Selectors:Call("recipes.db", state, ctx),
                 myTags  = state.account.myTags }
    end,
})

-- The filters in force, compiled once per change of the ticks or of what the
-- player owns: { { id, hard, pass = fn(row) }, ... } (DecorFilters.Units).
Selectors:Register("decor.filterUnits", {
    memoized = true,
    calls = {"decor.filterTicks", "decor.filterKnown"},
    fn = function(state, ctx)
        return DF.Units(Selectors:Call("decor.filterTicks", state, ctx),
                        Selectors:Call("decor.filterKnown", state, ctx))
    end,
})

-- Anything narrowing the list? Drives the count line (whole collection, or
-- what the filters leave).
Selectors:Register("decor.filterActive", {
    calls = { "decor.filterTicks", "decor.onlyStored", "decor.filterQuery" },
    fn = function(state, ctx)
        if next(Selectors:Call("decor.filterTicks", state, ctx)) ~= nil then return true end
        if Selectors:Call("decor.onlyStored", state, ctx) == true then return true end
        return Selectors:Call("decor.filterQuery", state, ctx) ~= ""
    end,
})

-- ===== Menu contents ==========================================================

-- `first`'s values, those that are listed, moved to the head of `values`.
local function _leadWith(values, first)
    local at = 1
    for _, lead in ipairs(first) do
        for i = at, #values do
            if values[i] == lead then
                table.insert(values, at, table.remove(values, i))
                at = at + 1
                break
            end
        end
    end
end

-- A group's values in menu order: the game's Size and Expansion tags and the
-- budget costs by number (the game's own order), names by name, everything else
-- most-used first.
local function _orderValues(group, values, totals)
    if group.order == "id" then
        table.sort(values, function(a, b) return tonumber(a) < tonumber(b) end)
    elseif group.order == "label" then
        local labels = {}
        -- Lower case: a tag of the player's can start with either.
        for _, value in ipairs(values) do labels[value] = DF.ValueLabel(group.id, value):lower() end
        table.sort(values, function(a, b)
            if labels[a] ~= labels[b] then return labels[a] < labels[b] end
            return a < b
        end)
    else
        table.sort(values, function(a, b)
            local ca, cb = totals[DF.Tick(group.id, a)], totals[DF.Tick(group.id, b)]
            if ca ~= cb then return ca > cb end
            return a < b
        end)
    end
    if group.first then _leadWith(values, group.first) end   -- exception(optional): only the Price group leads with some of its values
end

-- What one menu lists: { [group id] = { value, ... } } for its groups. A `fixed`
-- group lists its own values; every other group the values some decor in the
-- catalog carries, found by one walk that reads this menu's groups alone. Run as
-- the menu opens: nothing keeps it.
local function _menuValues(menu, state, ctx)
    local valuesOf, walk = {}, false
    for _, gid in ipairs(menu.groups) do
        local fixed = DF.GroupByID[gid].fixed
        valuesOf[gid] = fixed or {}
        if not fixed then walk = true end
    end
    if not walk then return valuesOf end
    local totals, buf, plan = {}, {}, DF.MenuPlan(menu.id)
    -- No flags: what a menu lists does not depend on what the player owns.
    local known = { recipes = Selectors:Call("recipes.db", state, ctx), myTags = state.account.myTags }
    for _, item in ipairs(Selectors:Call("decor.allItems", state, ctx)) do
        for i = 1, DF.RowTicks(item, known, plan, buf) do
            local tick = buf[i]
            totals[tick] = (totals[tick] or 0) + 1
        end
    end
    for tick in pairs(totals) do
        local gid, value = DF.Split(tick)
        if not DF.GroupByID[gid].fixed then
            local values = valuesOf[gid]
            values[#values + 1] = value
        end
    end
    for _, gid in ipairs(menu.groups) do
        local group = DF.GroupByID[gid]
        if not group.fixed then _orderValues(group, valuesOf[gid], totals) end
    end
    return valuesOf
end

-- The "New in <patch>" flag's build, or nil when the catalog diff holds no batch.
local function _newBuildLabel(state)
    local cv = state.account.catalogVintage
    if next(cv.newIds) == nil then return nil end
    return cv.newBuildLabel
end

-- ===== The New in tick box ====================================================
-- Under the search, below Uncollected (owner 2026-12-02: in a menu it went unseen).
-- Shown only while the catalog diff holds a batch.
Selectors:Register("decor.onlyNew", {
    calls = {"decor.filterTicks"},
    fn = function(state, ctx)
        return Selectors:Call("decor.filterTicks", state, ctx)[DF.Tick("status", "new")] == true
    end,
})
Selectors:Register("decor.newInText", {
    reads = {"account.catalogVintage"},
    fn = function(state, ctx)
        return DF.ValueLabel("status", "new"):format(_newBuildLabel(state) or "?")   -- exception(nullable): no batch, and then the box is hidden
    end,
})
Selectors:Register("decor.showNewIn", {
    reads = {"account.catalogVintage"},
    calls = {"decor.showDecorDetail"},
    fn = function(state, ctx)
        return Selectors:Call("decor.showDecorDetail", state, ctx) and _newBuildLabel(state) ~= nil
    end,
})

-- The rows that explain themselves on hover. Redeemable: the catalog counts the
-- decor as yours before you have ever placed one, which needs saying.
local function _rowTip(gid, value)
    if gid ~= "status" or value ~= "redeemable" then return nil end
    return { title = HDG.Locale:Get("TIP_REDEEMABLE_TAG_TITLE"), body = HDG.Locale:Get("TIP_REDEEMABLE_TAG_BODY") }
end

-- One tick row. `children`: the rows of the submenu it opens (the Type menu).
local function _tickRow(gid, value, children)
    return {
        kind     = "checkbox",
        value    = DF.Tick(gid, value),
        text     = DF.ValueLabel(gid, value),
        tip      = _rowTip(gid, value),
        swatch   = gid == "color" and HDG.Constants.DECOR_FILTER_SWATCHES[value] or nil,   -- exception(nullable): only the Color menu carries squares
        children = children,
    }
end

-- Is a value worth a row? Some decor fits it under the other filters, or it is ticked
-- (it has to come off again), or its group lists everything. "New in" has its own box
-- under the search and is in no menu.
local function _isListed(gid, value, live)
    local tick = DF.Tick(gid, value)
    if tick == NEW_TICK then return false end
    return DF.GroupByID[gid].keep or live.ticks[tick] or (live.counts[tick] or 0) > 0   -- exception(nullable): a value no decor fits has no count
end

-- A group's tick rows appended to `items`, under the group's heading when `titled`. A
-- group with nothing to list yet says so (My Tags before the first tag).
local function _addGroupRows(items, gid, values, live, titled)
    local empty = #values == 0 and DF.GroupByID[gid].empty
    if empty then items[#items + 1] = { kind = "title", text = HDG.Locale:Get(empty) } end
    for _, value in ipairs(values) do
        if _isListed(gid, value, live) then
            if titled then items[#items + 1], titled = { kind = "title", text = DF.GroupLabel(gid) }, false end
            items[#items + 1] = _tickRow(gid, value)
        end
    end
end

-- "Where I am: Dornogal" at the head of the Zone menu: the same tick as the zone's own row.
local function _addCurrentZones(items, live, state, ctx)
    local names = {}
    for zone in pairs(Selectors:Call("acq.currentZones", state, ctx)) do
        if _isListed("zone", zone, live) then names[#names + 1] = zone end
    end
    table.sort(names)
    for _, zone in ipairs(names) do
        local row = _tickRow("zone", zone)
        row.text = HDG.Locale:Get("DECOR_FM_WHERE_I_AM"):format(zone)
        items[#items + 1] = row
    end
    if #names > 0 then items[#items + 1] = { kind = "divider" } end
end

-- The Type menu: each kind a tick row that opens its objects beside it, then the
-- objects no kind claims under "Other".
local function _addTypeRows(items, valuesOf, live)
    local tree, under, other = DF.TypeTree(), {}, {}
    for _, kind in ipairs(valuesOf.category) do under[kind] = {} end
    for _, object in ipairs(valuesOf.subject) do
        if _isListed("subject", object, live) then
            -- Other: no kind claims the object, or the kind that does is one no decor
            -- in this catalog carries (so it has no row to sit under).
            local list = under[tree.kindOf[object]] or other   -- exception(nullable): an object outside the listed kinds
            list[#list + 1] = _tickRow("subject", object)
        end
    end
    for _, kind in ipairs(valuesOf.category) do
        local children = under[kind]
        -- A kind stays while an object under it does: it is the way to that object.
        if #children > 0 or _isListed("category", kind, live) then
            items[#items + 1] = _tickRow("category", kind, #children > 0 and children or nil)
        end
    end
    if #other > 0 then
        items[#items + 1] = { kind = "submenu", text = HDG.Locale:Get("DECOR_FM_OTHER_KIND"), children = other }
    end
end

-- One menu's rows: Clear, then each group's ticks (under its own heading when the
-- menu holds more than one). A value no decor fits under the other filters is left
-- out, so what is listed follows the filters in force when the menu opens; the counts
-- beside the rows are read live from decor.filterCounts as it draws.
-- NOT memoized and bound to no widget: a menu button asks for its rows when it
-- opens (the dropdown's `rows`), so a menu nobody opened costs nothing -- bound,
-- all twenty were built when the tab opened and again on every catalog change
-- (+380 KB to open Decor, +250 KB per count change; offline harness, 2026-11-22).
-- Its value list is one walk of the catalog for this menu's groups (_menuValues).
for _, menu in ipairs(HDG.Constants.DECOR_FILTER_MENUS) do
    Selectors:Register("decor.filterMenu_" .. menu.id, {
        reads = {"account.myTags", "session.resolvers.catalog.tick", "session.itemNames.names"},
        calls = {"decor.allItems", "recipes.db", "decor.filterTicks", "decor.filterCounts_" .. menu.id, "acq.currentZones"},
        fn = function(state, ctx)
            local valuesOf = _menuValues(menu, state, ctx)
            local live = {
                ticks  = Selectors:Call("decor.filterTicks", state, ctx),
                counts = Selectors:Call("decor.filterCounts_" .. menu.id, state, ctx),
            }
            local items = {
                { kind = "action", text = HDG.Locale:Get("DECOR_FM_CLEAR"):format(HDG.Locale:Get(menu.label)),
                  action = "DECOR_CLEAR_FILTERS", payload = { menu = menu.id } },
                { kind = "divider" },
            }
            local head = #items
            if menu.id == "zone" then _addCurrentZones(items, live, state, ctx) end
            if menu.tree then
                _addTypeRows(items, valuesOf, live)
            else
                for _, gid in ipairs(menu.groups) do
                    _addGroupRows(items, gid, valuesOf[gid], live, #menu.groups > 1)
                end
            end
            if #items == head then items[head + 1] = { kind = "title", text = HDG.Locale:Get("DECOR_FM_NONE_FIT") } end
            return items
        end,
    })
end

-- How many values of each menu are ticked: { [menu id] = n }, for the closed
-- buttons, and { [set id] = n } for the three buttons that open them. One walk of the
-- ticks serves them all. The ticks with a switch of their own are not counted: the
-- switch shows them.
Selectors:Register("decor.filterMenuCounts", {
    memoized = true,
    calls = {"decor.filterTicks"},
    fn = function(state, ctx)
        local counts = {}
        for tick in pairs(Selectors:Call("decor.filterTicks", state, ctx)) do
            if not QUICK[tick] then
                local menu = DF.MenuOfGroup[(DF.Split(tick))]
                counts[menu.id]  = (counts[menu.id] or 0) + 1
                counts[menu.set] = (counts[menu.set] or 0) + 1
            end
        end
        return counts
    end,
})
for _, menu in ipairs(HDG.Constants.DECOR_FILTER_MENUS) do
    Selectors:Register("decor.filterMenuCount_" .. menu.id, {
        calls = {"decor.filterMenuCounts"},
        fn = function(state, ctx)
            return Selectors:Call("decor.filterMenuCounts", state, ctx)[menu.id] or 0   -- exception(nullable): a menu with no tick
        end,
    })
end


-- ===== The three filter buttons and their bar =================================

-- Which set's menus are open over the picture; nil = none.
Selectors:Register("decor.filterSet", {
    reads = {"session.ui.decor.filterSet"},
    fn = function(state, ctx) return state.session.ui.decor.filterSet end,
})
for _, set in ipairs(HDG.Constants.DECOR_FILTER_SETS) do
    Selectors:Register("decor.isFilterSet_" .. set.id, {
        calls = {"decor.filterSet"},
        fn = function(state, ctx) return Selectors:Call("decor.filterSet", state, ctx) == set.id end,
    })
    Selectors:Register("decor.filterSetCount_" .. set.id, {
        calls = {"decor.filterMenuCounts"},
        fn = function(state, ctx)
            return Selectors:Call("decor.filterMenuCounts", state, ctx)[set.id] or 0   -- exception(nullable): a set with no tick
        end,
    })
end

-- One menu's counts, for its rows' right column: [tick] = the decor ticking it
-- would list.
--   Every filter: the decor that fit every OTHER filter. Where any one ticked
--                 value passes (Size, Source), a menu's own ticks do not shrink
--                 its own counts. Where every ticked value has to hold (Colour,
--                 Collection), they do: a count is what adding the tick leaves.
--   Best first:   the decor the hard filters leave (the list scores the rest).
-- A decor missing no filter counts for its values in this menu; a decor missing
-- exactly one filter counts only when that is an any-of filter of this menu, for
-- that filter's values. One selector a menu, read live as its rows draw, so only an
-- OPEN menu is ever counted -- and it walks its own groups alone (the count of
-- every menu at once was 22 ms a tick in game, perf profile 2026-11-22).
local function _menuCounts(menuID, state, ctx)
    local passesBase = Selectors:Call("decor.passesBase",  state, ctx)
    local known      = Selectors:Call("decor.filterKnown", state, ctx)
    local units      = Selectors:Call("decor.filterUnits", state, ctx)
    if Selectors:Call("decor.match", state, ctx) == "best" then units = (_splitUnits(units)) end
    local plan, counts, buf = DF.MenuPlan(menuID), {}, {}
    for _, item in ipairs(Selectors:Call("decor.allItems", state, ctx)) do
        if passesBase(item) then
            local misses, missed = _misses(item, units)
            if misses == 0 or (misses == 1 and missed.anyOf and plan.units[missed.id]) then
                local only = missed and missed.id   -- exception(nullable): no miss, every value counts
                for i = 1, DF.RowTicks(item, known, plan, buf) do
                    local tick = buf[i]
                    if not only or DF.UnitOfTick(tick) == only then
                        counts[tick] = (counts[tick] or 0) + 1
                    end
                end
            end
        end
    end
    return counts
end
for _, menu in ipairs(HDG.Constants.DECOR_FILTER_MENUS) do
    Selectors:Register("decor.filterCounts_" .. menu.id, {
        memoized = true,
        calls = {"decor.allItems", "decor.passesBase", "decor.filterUnits", "decor.filterKnown", "decor.match"},
        fn = function(state, ctx) return _menuCounts(menu.id, state, ctx) end,
    })
end

-- ===== Chips: the ticks in force, above the list ==============================

-- A group's ticked values in chip order: its fixed order where it has one, else
-- by what the chip reads.
local function _chipValues(group, values)
    if group.fixed then
        local out = {}
        for _, value in ipairs(group.fixed) do
            if values[value] then out[#out + 1] = value end
        end
        return out
    end
    local out, labels = {}, {}
    for value in pairs(values) do
        out[#out + 1] = value
        labels[value] = DF.ValueLabel(group.id, value)
    end
    table.sort(out, function(a, b)
        if labels[a] ~= labels[b] then return labels[a] < labels[b] end
        return a < b
    end)
    return out
end

-- { [group id] = { [value] = true } } of the ticks that get a chip.
local function _chipTicks(ticks)
    local byGroup = {}
    for tick in pairs(ticks) do
        if not QUICK[tick] then
            local gid, value = DF.Split(tick)
            byGroup[gid] = byGroup[gid] or {}
            byGroup[gid][value] = true
        end
    end
    return byGroup
end

-- One chip per tick, in menu order: { tick, label }; a click removes it. The ticks
-- with a switch of their own get none. Built from the ticks alone -- not from the menus'
-- value lists, which would then be recounted on every catalog change for a row of chips.
Selectors:Register("decor.filterChips", {
    memoized = true,
    reads = {"session.itemNames.names"},   -- a price's label can be an item's name
    calls = {"decor.filterTicks"},
    fn = function(state, ctx)
        local byGroup = _chipTicks(Selectors:Call("decor.filterTicks", state, ctx))
        local chips = {}
        for _, group in ipairs(HDG.Constants.DECOR_FILTER_GROUPS) do
            local values = byGroup[group.id]
            if values then   -- exception(nullable): a group with no tick
                for _, value in ipairs(_chipValues(group, values)) do
                    chips[#chips + 1] = {
                        tick  = DF.Tick(group.id, value),
                        label = HDG.Locale:Get("DECOR_CHIP_VALUE"):format(DF.ValueLabel(group.id, value)),
                    }
                end
            end
        end
        return chips
    end,
})


-- ===== Best first: how the selected decor fits =================================

-- "Fits 3 of 4: misses Colour" under the preview for a decor Best first lists
-- though it falls short; "" for one that fits everything, and in Every filter.
Selectors:Register("decor.selectedItem.fitNote", {
    reads = {"session.resolvers.catalog.tick"},
    calls = {"decor.selectedItemID", "decor.filterUnits", "decor.match"},
    fn = function(state, ctx)
        if Selectors:Call("decor.match", state, ctx) ~= "best" then return "" end
        local id = Selectors:Call("decor.selectedItemID", state, ctx)
        local row = id and HDG.HousingCatalogObserver:GetRow(id)
        if not row then return "" end   -- exception(nullable): nothing selected, or the catalog is cold
        local _, soft = _splitUnits(Selectors:Call("decor.filterUnits", state, ctx))
        if #soft == 0 then return "" end
        local missed = {}
        for _, unit in ipairs(soft) do
            if not unit.pass(row) then missed[#missed + 1] = DF.UnitLabel(unit) end
        end
        if #missed == 0 then return "" end
        return HDG.Locale:Get("DECOR_FIT_SOME"):format(#soft - #missed, #soft, table.concat(missed, ", "))
    end,
})

-- ===== Shu'halo fortunes tracker (DecorWidgets special) ======================
-- Renders only when the selected item is the registered "shuhalo_fortunes" special
-- (DecorWidgets gate). Ownership is impure (GetItemCount) so it goes through the
-- BagObserver facade keyed by session.resolvers.bag.tick -- the selectors stay pure.
local FORTUNE_KEY = "shuhalo_fortunes"

-- The registered entry IFF the selected item is the fortunes special, else nil.
Selectors:Register("decor.fortune.entry", {
    calls = {"decor.selectedItemID"},
    fn = function(state, ctx)
        local id = Selectors:Call("decor.selectedItemID", state, ctx)
        if not id then return nil end
        if HDG.DecorWidgets:KeyFor(id) ~= FORTUNE_KEY then return nil end
        return HDG.DecorWidgets:Get(FORTUNE_KEY)
    end,
})

-- The fortunes show for their own piece alone, not while several are picked.
Selectors:Register("decor.fortune.visible", {
    calls = {"decor.fortune.entry", "decor.hasManyPicks"},
    fn = function(state, ctx)
        return Selectors:Call("decor.fortune.entry", state, ctx) ~= nil
            and not Selectors:Call("decor.hasManyPicks", state, ctx)
    end,
})

-- "Sargle's Fortunes  X/13  (full set = 999g, else gold cap)" header. Live count
-- via BagObserver; the price hook is folded in (the vendor/zone is already on the
-- source line) to keep the block to two lines in the tight detail pane.
Selectors:Register("decor.fortune.header", {
    calls = {"decor.fortune.entry"},
    reads = {"session.resolvers.bag.tick"},
    fn = function(state, ctx)
        local e = Selectors:Call("decor.fortune.entry", state, ctx)
        if not e then return "" end
        local have = 0
        for _, iid in ipairs(e.items) do
            if HDG.BagObserver:GetTotal(iid) > 0 then have = have + 1 end
        end
        return string.format("%s  %d/%d   (%s)", e.title, have, #e.items, e.note)
    end,
})

-- Numbered cells as a single colored string: green (owned) / dim (missing).
-- Cell N == fortune #N (verified itemID-ascending == in-name #N).
Selectors:Register("decor.fortune.cells", {
    calls = {"decor.fortune.entry"},
    reads = {"session.resolvers.bag.tick"},
    fn = function(state, ctx)
        local e = Selectors:Call("decor.fortune.entry", state, ctx)
        if not e then return "" end
        local ownedCC = HDG.Theme:ColorCode("semantic.success")
        local dimCC   = HDG.Theme:ColorCode("text.dim")
        local pieces = {}
        for i, iid in ipairs(e.items) do
            local cc = (HDG.BagObserver:GetTotal(iid) > 0) and ownedCC or dimCC
            pieces[i] = cc .. i .. "|r"
        end
        return table.concat(pieces, "   ")
    end,
})

-- ===== Aggregates ===========================================================

