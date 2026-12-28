-- HDG.Selectors -- Acquisition tab
-- ============================================================================
-- acq.* selectors: Shop by Vendor's list, filter chain and detail panel.

HDG = HDG or {}
local Selectors = HDG.Selectors

-- The chip stamps, by source kind: false fades the chip (a lock not met yet), true is met,
-- nil is no lock or can't tell (HDG.Requirements). Impure calls: the calling selectors read
-- its ticks.
local MET_BY_STATE = { met = true, needed = false }

local function _gateStamps(catRow)
    local questDone, achEarned, repMet
    if not catRow.sourceTags then return nil, nil, nil end  -- exception(nullable): a row with no source signal has no tags
    for _, tag in ipairs(catRow.sourceTags) do
        local met = MET_BY_STATE[HDG.Requirements.State(catRow, tag)]
        if tag.kind == "QUEST" then questDone = met
        elseif tag.kind == "ACH" then achEarned = met
        elseif tag.kind == "REP" then repMet = met end
    end
    return questDone, achEarned, repMet
end

-- ============================================================================
-- Acquisition browser selectors
-- ============================================================================
-- Same composition shape as Decor: allVendors -> filterQuery -> vendors,
-- countLabel composes both. Plus master/detail selectors for the right
-- panel: acq.selectedNpcID + acq.selected.* flat selectors per field.

-- Master vendor list: one row per byVendor (name, zone), joined with VendorAugment
-- for location, allegiance and expansion, plus the vendors who sell only recipes.
--
-- `side` and `reps` are DIFFERENT axes:
--   side = vendor's allegiance (A/H/N) from VendorAugment, or "N" default; `faction`
--          is its label. Named as the catalog's vendor records name it, so one
--          Waypoint path serves every tab (UI.WaypointToVendor).
--   reps = set of rep faction NAMES that gate items this vendor sells.
--          Built from catalog row.factionGate per item -- O(1) at filter
--          time by caching on the vendor record.
--
-- canWaypoint = the vendor has a location (VendorRank.HasLocation). Vendors known
-- only by name, and new ones with no coords yet, still appear with canWaypoint=false.
-- Reads session.resolvers.catalog.tick so the list rebuilds on each sweep.
local FACTION_LABEL = { A = "Alliance", H = "Horde", N = "Neutral" }

-- The rep factions gating any item this vendor sells (the Reputation filter's axis).
local function _vendorReps(catalogVendor)
    local reps = {}
    for _, itemID in ipairs(catalogVendor.items) do
        local gate = HDG.HousingCatalogObserver:GetRow(itemID).factionGate
        if gate and gate.factionName ~= "" then  -- exception(nullable): only a rep-gated item has a factionGate
            reps[gate.factionName] = true
        end
    end
    return reps
end

-- What VendorAugment knows of a vendor: where it stands, its side, expansion and
-- curated note. Its zone is the display one: a curated sub-zone or city
-- ("Dazar'alor") where the catalog ships the parent map ("Zuldazar").
local function _stampVendorAugment(row, meta)
    row.zone        = meta.zone
    row.mapID       = meta.mapID
    row.x, row.y    = meta.x, meta.y   -- nil for a vendor new to the game: a map, no coords yet
    row.side        = meta.faction
    row.faction     = FACTION_LABEL[meta.faction]
    row.expansion   = meta.exp
    row.note        = meta.note   -- a curated endeavor/vendor note, on some vendors only
    row.canWaypoint = HDG.VendorRank.HasLocation(meta.mapID, meta.x, meta.y)
end

-- One catalog vendor's row. catalogZone stays the catalog's zone string: it is
-- the key into byVendor for the click -> stamp -> lookup round-trip, and diverges
-- from the display zone for ~10-20 vendors. ResolveName picks the npcID per
-- (name, zone): ~9 vendor names stand in several zones, one row each.
local function _catalogVendorRow(catalogVendor)
    local npcID = HDG.StaticData.VendorAugment:ResolveName(catalogVendor.name, catalogVendor.zone)
    local row = {
        npcID = npcID, name = catalogVendor.name,
        zone = catalogVendor.zone, catalogZone = catalogVendor.zone,
        side = "N", faction = FACTION_LABEL.N, canWaypoint = false,
        itemCount = #catalogVendor.items, recipeCount = 0, reps = _vendorReps(catalogVendor),
    }
    if npcID then  -- exception(nullable): a name VendorAugment cannot resolve (and the "World Vendors" groupings) has no npcID
        _stampVendorAugment(row, HDG.StaticData.VendorAugment:Get(npcID))
    end
    return row
end

-- One row per npcID. The catalog sometimes lists ONE vendor under several zone
-- strings (Gina Mudclaw -> "Timeless Isle" + "Valley of the Four Winds"; only
-- Valley is real): both resolve to one npcID, and the mislabeled one would be a
-- phantom no click can select. The row whose catalog zone IS its resolved
-- location wins. `seen` maps npcID -> list index.
local function _addVendorRow(list, seen, row)
    local prev = row.npcID and seen[row.npcID]  -- exception(nullable): npcID-less rows never collide
    if not prev then
        list[#list + 1] = row
        if row.npcID then seen[row.npcID] = #list end
    elseif row.catalogZone == row.zone and list[prev].catalogZone ~= row.zone then
        list[prev] = row
    end
end

-- A vendor who sells recipes and no decor, known to VendorAugment alone.
local function _recipeOnlyVendorRow(npcID, meta, recipeCount)
    local row = { npcID = npcID, name = meta.name, catalogZone = meta.zone,
                  itemCount = 0, recipeCount = recipeCount, reps = {} }
    _stampVendorAugment(row, meta)
    return row
end

-- byVendor only knows DECOR sellers, so recipe-only vendors (Lyrendal, Construct
-- V'anore, the Ashran profession vendors) would be invisible. Stamp recipeCount
-- on the catalog vendors that also sell recipes; add the recipe-only ones.
local function _unionRecipeVendors(list, seen)
    for npcID, count in pairs(HDG.StaticData.RecipeSources:VendorCounts()) do
        local meta = HDG.StaticData.VendorAugment:Get(npcID)
        if seen[npcID] then
            list[seen[npcID]].recipeCount = count
        elseif meta then  -- exception(nullable): a recipe vendor VendorAugment lacks is skipped; RecipeSources:VendorAugmentGaps warns it once after the scan
            list[#list + 1] = _recipeOnlyVendorRow(npcID, meta, count)
        end
    end
end

-- pairs() yields byVendor in undefined order: name then zone gives a deterministic
-- display and stable scrollbox row identity.
local function _byNameThenZone(a, b)
    if a.name ~= b.name then return a.name < b.name end
    return a.zone < b.zone
end

Selectors:Register("acq.allVendors", {
    memoized = true,  -- perf: base vendor walk; called transitively ~1000x/session
    reads = {"session.resolvers.staticData.tick",  "session.resolvers.catalog.tick" },
    fn = function()
        if not HDG.HousingCatalogObserver:IsReady() then return {} end
        local list, seen = {}, {}
        for _, catalogVendor in pairs(HDG.HousingCatalogObserver.byVendor) do
            _addVendorRow(list, seen, _catalogVendorRow(catalogVendor))
        end
        _unionRecipeVendors(list, seen)
        table.sort(list, _byNameThenZone)
        return list
    end,
})

Selectors:Register("acq.filterQuery", {
    reads = {"session.ui.acquisition.searchQuery"},
    fn = function(state)
        return state.session.ui.acquisition.searchQuery
    end,
})

-- Detail panel title: vendor name + faction icon. Item count + collected
-- count moved to the sibling milestone label (acq.milestoneText) so the
-- title stays a clean identity slot. Title text is the bare name; the
-- panel header lays it out beside the milestone + expansion badge.
local FACTION_ATLAS = {
    -- Atlas keys match HDG's HDG_AcqRows.lua:508-510 -- the
    -- communities-create-button-* set reads cleanly at 14px.
    A = "communities-create-button-wow-alliance",
    H = "communities-create-button-wow-horde",
    -- Neutral has no faction-specific icon; we omit the marker so the
    -- title reads "Vendor Name" without a placeholder glyph.
}
Selectors:Register("acq.detailTitle", {
    -- account.config.scheme: bakes Theme color codes; re-run on scheme swap.
    reads = {"account.config.scheme"},
    calls = {"acq.selectedVendor"},
    fn = function(state, ctx)
        local vendor = Selectors:Call("acq.selectedVendor", state, ctx)
        if not vendor then return HDG.Locale:Get("ACQ_CLICK_VENDOR") end
        local icon = FACTION_ATLAS[vendor.side]
        local prefix = icon
            and string.format("|A:%s:14:14|a ", icon)
            or  ""
        -- Vendor title colored by whether you've collected everything it sells
        -- (done -> recede; has-missing -> accent) -- matches the vendor rows.
        return prefix .. HDG.Theme:CollectionLabel(vendor.allCollected, vendor.name)
    end,
})

-- Milestone text shown beside the title. "N/M items" when partial (dim),
-- "<check> N/M items" green when all collected, "" when no vendor or no
-- items. Uses the common-icon-checkmark atlas escape (|A:...|a) instead of
-- a raw unicode glyph -- ASCII-clean per CLAUDE.md.
Selectors:Register("acq.milestoneText", {
    reads = {"account.config.scheme"},  -- color codes baked in; re-run on scheme swap
    calls = {"acq.hasSelectedNpc", "acq.selected.items", "acq.selected.recipes"},
    fn = function(state, ctx)
        if not Selectors:Call("acq.hasSelectedNpc", state, ctx) then return "" end
        local items   = Selectors:Call("acq.selected.items", state, ctx)
        local recipes = Selectors:Call("acq.selected.recipes", state, ctx)
        -- Fold recipes into the milestone: total += recipe count, collected +=
        -- known recipes (a known recipe is "done" for this vendor, same as a
        -- collected item). Also gives recipe-only quartermasters a count.
        local total = #items + #recipes
        if total == 0 then return "" end
        local collected = 0
        for _, it in ipairs(items) do
            if it.isCollected then collected = collected + 1 end
        end
        for _, r in ipairs(recipes) do
            if r.isKnown then collected = collected + 1 end
        end
        local text = string.format("%d/%d items", collected, total)
        if collected == total then
            -- All collected: prepend checkmark atlas + wrap in collected color.
            return HDG.Theme:GetTextStateColorToken("collected")
                .. "|A:common-icon-checkmark:12:12|a " .. text .. "|r"
        end
        return text
    end,
})

-- Expansion label for the panel header slot, right-aligned beside the title.
-- Lore-colored via HDG.Expansion.Colored.
Selectors:Register("acq.detailExpansion", {
    calls = {"acq.selectedVendor"},
    fn = function(state, ctx)
        local vendor = Selectors:Call("acq.selectedVendor", state, ctx)
        if not vendor then return "" end  -- exception(nullable): nothing selected yet
        local exp = vendor.expansion
        if not exp or exp == "?" or exp == "" then return "" end  -- exception(nullable): a vendor VendorAugment lacks
        return HDG.Expansion.Colored(exp)
    end,
})

-- Current preset string ("missing" / "achievement" / "reputation" /
-- "crafted" / "quest") or nil.
Selectors:Register("acq.preset", {
    memoized = true,
    reads = {"session.ui.acquisition.preset"},
    fn = function(state)
        local acq = state.session.ui.acquisition
        return acq.preset or nil
    end,
})

-- Per-preset boolean selectors. Drive chip `active` bindings so the
-- currently-selected preset paints highlighted. Generated from
-- HDG.Constants.ACQ_PRESETS.
for _, entry in ipairs(HDG.Constants.ACQ_PRESETS) do
    local captured = entry.value
    Selectors:Register("acq.preset.active_" .. captured, {
        calls = {"acq.preset"},
        fn = function(state, ctx)
            return Selectors:Call("acq.preset", state, ctx) == captured
        end,
    })
end

-- Endeavor currency = Community Coupons (Constants HOUSING_DECOR_CURRENCY_DATA).
local ENDEAVOR_CURRENCY = HDG.Constants.COUPON_CURRENCY_ID
-- Whether a price is Community Coupons, by itemID.
local function _costsEndeavor(itemID)
    local row = HDG.HousingCatalogObserver:GetRow(itemID)
    if not row then return false end  -- exception(nullable): itemID outside the catalog
    for _, e in ipairs(row.costEntries) do
        if e.currencyID == ENDEAVOR_CURRENCY then return true end
    end
    return false
end

-- Curried filter: returns a function (itemID) -> bool. Caller composes
-- into acq.matchesItemFilters, which hands every matcher an itemID: a probe
-- row wrapping it was a table per item per keystroke (~140 KB a build,
-- 2026-10-22). Source-type presets walk row.sourceTags membership via
-- the catalog row (canonical signal -- covers catalog + ItemAugment + recipe-
-- derived). missing/endeavor resolve cost flags by itemID (so both modes share
-- them) -- they're not source kinds.
local function _matchesFlag(flag)
    return function(itemID)
        local catRow = HDG.HousingCatalogObserver:GetRow(itemID)
        if not catRow or not catRow.sourceTags then return false end
        for _, t in ipairs(catRow.sourceTags) do
            if t.kind == flag then return true end
        end
        return false
    end
end
local _PRESET_TO_FLAG = {
    achievement = "ACH",
    quest       = "QUEST",
    reputation  = "REP",
    crafted     = "CRAFT",
}
-- SOLD IN A HOUSING NEIGHBORHOOD. The predicate lives on the catalog observer
-- (IsSoldInNeighborhood) because the companion's "Neighborhood Decor" collection
-- asks the same question; this adapts it to an itemID.
local function _matchesNeighborhood(itemID)
    local catRow = HDG.HousingCatalogObserver:GetRow(itemID)
    if not catRow then return false end  -- exception(nullable): itemID outside the catalog
    return HDG.HousingCatalogObserver:IsSoldInNeighborhood(catRow)
end

-- Gold, no unlocks: the Decor tab's Price menu asks the same (Requirements.IsOpenForGold).
local function _matchesUngated(itemID)
    local catRow = HDG.HousingCatalogObserver:GetRow(itemID)
    return catRow ~= nil and HDG.Requirements.IsOpenForGold(catRow)  -- exception(nullable): itemID outside the catalog
end

Selectors:Register("acq.matchesPreset", {
    -- SOURCE axis only. "missing" moved to acq.matchesMissing (orthogonal).
    reads = {"session.resolvers.catalog.tick"},
    calls = {"acq.preset"},
    fn = function(state, ctx)
        local preset = Selectors:Call("acq.preset", state, ctx)
        if preset == nil then return function() return true end end
        local flag = _PRESET_TO_FLAG[preset]
        if flag then return _matchesFlag(flag) end
        if preset == "endeavor" then
            -- Endeavor = items costing Community Coupons (3363), read from the
            -- catalog row's baked costEntries by itemID (works in both modes).
            return _costsEndeavor
        end
        -- SHARED with the source dropdown, not reimplemented. Both axes ask the
        -- same question of a row; two copies is how the chip and the dropdown
        -- quietly start disagreeing about what "ungated" means.
        if preset == "neighborhood" then return _matchesNeighborhood end
        if preset == "ungated" then return _matchesUngated end
        -- "recipes" is a VENDOR-level filter (recipeCount), applied in acq.vendors;
        -- it doesn't constrain ITEMS, so pass-all here so it composes cleanly.
        if preset == "recipes" then return function() return true end end
        return function() return false end
    end,
})

-- Collection-state axis: the orthogonal "Missing" checkbox toggle. ANDs with
-- the source preset in acq.matchesItemFilters so "missing achieve",
-- "missing rep", etc. compose instead of being mutually exclusive.
Selectors:Register("acq.missingOnly", {
    reads = {"session.ui.acquisition.missingOnly"},
    fn = function(state)
        return state.session.ui.acquisition.missingOnly == true
    end,
})
-- Curried Missing predicate: toggle off -> pass-all; on -> uncollected-only.
-- Mirrors the old matchesPreset "missing" branch (reads owned set live).
Selectors:Register("acq.matchesMissing", {
    reads = {"session.resolvers.catalog.tick"},
    calls = {"acq.missingOnly", "decor.isCollected"},
    fn = function(state, ctx)
        if not Selectors:Call("acq.missingOnly", state, ctx) then
            return function() return true end
        end
        local isColl = Selectors:Call("decor.isCollected", state, ctx)
        return function(itemID)
            return not (isColl and isColl(itemID))
        end
    end,
})

-- Source dropdown state + label + menu + predicate.
Selectors:Register("acq.sourceFilter", {
    reads = {"session.ui.acquisition.sourceFilter"},
    fn = function(state)
        return state.session.ui.acquisition.sourceFilter
    end,
})
Selectors:Register("acq.sourceMenuItems", {
    reads    = {},
    memoized = true,
    fn = function()
        local items = {}
        for _, opt in ipairs(HDG.Constants.ACQ_SOURCES) do
            items[#items + 1] = { kind = "checkbox", value = opt.value, text = opt.label,
                isAll = opt.value == "all" }
        end
        return items
    end,
})
Selectors:Register("acq.hasSourceFilter", {
    calls = {"acq.sourceFilter"},
    fn = function(state, ctx)
        local set = Selectors:Call("acq.sourceFilter", state, ctx)
        return next(set) ~= nil
    end,
})

-- Source dropdown filter. Reads CANONICAL row.sourceTags via the SOURCE_KINDS
-- master table: SOURCE_KIND_BY_FILTER[v].key -> the kind string to check.
-- One lookup, one source of truth.
Selectors:Register("acq.matchesSource", {
    -- sweepGeneration: endeavor/neighborhood/ungated + _matchesFlag read the
    -- catalog row (costEntries / sourceTags) by itemID -- re-resolve on re-sweep.
    reads = {"session.resolvers.catalog.tick"},
    calls = {"acq.sourceFilter"},
    fn = function(state, ctx)
        local set = Selectors:Call("acq.sourceFilter", state, ctx)
        if next(set) == nil then return function() return true end end
        -- Multi-select: build one matcher per selected source value; a row passes if
        -- ANY matches (OR within the source axis).
        local matchers = {}
        for v in pairs(set) do
            local kind = HDG.Constants.SOURCE_KIND_BY_FILTER[v]
            if kind then
                matchers[#matchers + 1] = _matchesFlag(kind.key)
            elseif v == "endeavor" then
                matchers[#matchers + 1] = _costsEndeavor
            elseif v == "neighborhood" then
                matchers[#matchers + 1] = _matchesNeighborhood
            elseif v == "ungated" then
                matchers[#matchers + 1] = _matchesUngated
            end
        end
        if #matchers == 0 then return function() return false end end
        return function(itemID)
            for _, m in ipairs(matchers) do if m(itemID) then return true end end
            return false
        end
    end,
})

-- The item filters (source + expansion + preset, and the Hide PvP decor setting) as
-- one test of an item; a vendor passes by selling >=1 item that does
-- (_vendorSellsMatchingItem). Returns
-- fn(itemID) -> bool, composing the existing matchesSource + matchesPreset
-- closures (which read the catalog row by itemID) plus an expansion check via
-- the catalog's GetExpansionForItem: an item tagged with two expansions passes
-- either one's filter (owner ruling 2026-10-31). sweepGeneration read covers the GetRow /
-- GetExpansionForItem observer-cache lookups; matchesPreset transitively
-- carries decor.isCollected (the "missing" signal).
Selectors:Register("acq.matchesItemFilters", {
    calls = {"acq.matchesSource", "acq.matchesPreset", "acq.matchesMissing", "acq.expansionFilter",
             "decor.isHiddenPvp"},
    reads = {"session.resolvers.catalog.tick"},
    fn = function(state, ctx)
        local matchSource  = Selectors:Call("acq.matchesSource",   state, ctx)
        local matchPreset  = Selectors:Call("acq.matchesPreset",   state, ctx)
        local matchMissing = Selectors:Call("acq.matchesMissing",  state, ctx)
        local isHiddenPvp  = Selectors:Call("decor.isHiddenPvp",   state, ctx)
        local expSet = Selectors:Call("acq.expansionFilter", state, ctx)
        local hasExp = next(expSet) ~= nil
        return function(itemID)
            if not itemID then return false end
            if isHiddenPvp(itemID) then return false end
            if hasExp then
                local exp = HDG.HousingCatalogObserver:GetExpansionForItem(itemID)
                if not (exp and HDG.Expansion.Has(exp, expSet)) then return false end   -- exception(nullable): a decor tagged with no expansion matches no expansion filter
            end
            if matchSource  and not matchSource(itemID)  then return false end
            if matchPreset  and not matchPreset(itemID)  then return false end
            if matchMissing and not matchMissing(itemID) then return false end
            return true
        end
    end,
})

-- Current faction filter ("all" / "Alliance" / "Horde" / "Neutral").
Selectors:Register("acq.factionFilter", {
    reads = {"session.ui.acquisition.factionFilter", "session.resolvers.staticData.tick"},
    fn = function(state)
        return state.session.ui.acquisition.factionFilter   -- multi-select SET ({} = all)
    end,
})

-- Menu items for the faction dropdown. Static enum; no state reads.
Selectors:Register("acq.factionMenuItems", {
    reads    = {},
    memoized = true,
    fn = function()
        return {
            { kind = "checkbox", isAll = true, value = "all", text = "All factions" },
            { kind = "checkbox", value = "Alliance", text = "Alliance" },
            { kind = "checkbox", value = "Horde",    text = "Horde"    },
            { kind = "checkbox", value = "Neutral",  text = "Neutral"  },
        }
    end,
})

-- ===== Currency axis ==========================================================
-- What decor is sold for, so the dropdown never lists a currency nothing costs.
-- Keys are Format.CostKey ("currency:1813", "item:33226"). Gold stays out: the
-- "Gold, no unlocks" chip covers it. Currency names and icons come from the
-- House dashboard's curated HOUSING_DECOR_CURRENCY_DATA, so this selector makes no
-- client call; a currency missing from that table shows its id, which is the cue to
-- add it there. Item tokens (Tricky Treats, Mark of Honor) are named through
-- ItemNameResolver, the boundary for item names, with the icon the catalog's Cost:
-- link carried.
Selectors:Register("acq.currencyFilter", {
    reads = {"session.ui.acquisition.currencyFilter"},
    fn = function(state)
        return state.session.ui.acquisition.currencyFilter   -- multi-select SET ({} = all)
    end,
})

local _curatedCurrency
local function _curatedCurrencyByID()
    if not _curatedCurrency then
        _curatedCurrency = {}
        for _, c in ipairs(HDG.Constants.HOUSING_DECOR_CURRENCY_DATA) do _curatedCurrency[c.id] = c end
    end
    return _curatedCurrency
end

local function _costOption(e)
    if e.itemID then
        return { key = HDG.Format.CostKey(e), name = (HDG.ItemNameResolver:ResolveName(e.itemID)), icon = e.icon }
    end
    local c = _curatedCurrencyByID()[e.currencyID]
    if c then return { key = HDG.Format.CostKey(e), name = c.name, icon = c.icon } end
    return { key = HDG.Format.CostKey(e), name = "Currency #" .. e.currencyID, icon = e.icon }
end

local function _addCostOptions(entries, byKey)
    for _, e in ipairs(entries) do
        if e.currencyID ~= HDG.Constants.CURRENCY_GOLD and not byKey[HDG.Format.CostKey(e)] then
            local opt = _costOption(e)
            byKey[opt.key] = opt
        end
    end
end

-- Every price one catalog row shows, gold left out, into byKey: the row's own
-- costEntries (what the price column reads -- the first vendor price, or the override
-- sources when no vendor block carries one) and each vendor block's price.
local function _collectCostOptions(row, byKey)
    _addCostOptions(row.costEntries, byKey)
    for _, v in ipairs(row.vendors or {}) do                 -- exception(nullable): a vendorless row has no vendors
        if v.costEntries then _addCostOptions(v.costEntries, byKey) end  -- exception(nullable): priceless vendor block
    end
end

local _anyEntryIn = HDG.DecorFilters.AnyEntryIn

-- One vendor's price for a row: its own block's when that block carries one, else
-- the row's shown price (row.costEntries).
local function _priceAt(row, vendorName, catalogZone)
    for _, b in ipairs(row.vendors or {}) do  -- exception(nullable): a vendorless row has no vendors
        if b.name == vendorName and b.zone == catalogZone and b.costEntries then return b.costEntries end  -- exception(nullable): priceless vendor block
    end
    return row.costEntries
end

Selectors:Register("acq.currencyOptions", {
    reads    = {"session.resolvers.catalog.tick", "session.itemNames.names"},
    memoized = true,
    fn = function()
        local byKey, list, nameByKey = {}, {}, {}
        if not HDG.HousingCatalogObserver:IsReady() then return { list = list, nameByKey = nameByKey } end
        HDG.HousingCatalogObserver:IterateRows(function(_, row) _collectCostOptions(row, byKey) end)
        for key, opt in pairs(byKey) do
            list[#list + 1] = opt
            nameByKey[key] = opt.name
        end
        table.sort(list, function(a, b) return a.name < b.name end)
        return { list = list, nameByKey = nameByKey }
    end,
})

Selectors:Register("acq.currencyMenuItems", {
    calls = {"acq.currencyOptions"},
    fn = function(state, ctx)
        local items = { { kind = "checkbox", isAll = true, value = "all", text = "All Currencies" } }
        for _, opt in ipairs(Selectors:Call("acq.currencyOptions", state, ctx).list) do
            -- exception(nullable): an item token's Cost: link can lack its icon; the name still reads
            local text = opt.icon and ("|T%s:14:14|t %s"):format(opt.icon, opt.name) or opt.name
            items[#items + 1] = { kind = "checkbox", value = opt.key, text = text }
        end
        return items
    end,
})

-- ===== PvP decor ==============================================================
-- What the "Hide PvP decor" setting leaves out: decor any vendor prices in Honor or
-- Marks of Honor (Constants.PVP_COST_KEYS), read the way the Currency filter reads
-- prices, so picking Honor there lists the same decor.
Selectors:Register("decor.pvpItemIDs", {
    reads    = {"session.resolvers.catalog.tick"},
    memoized = true,
    fn = function()
        local set = {}
        HDG.HousingCatalogObserver:IterateRows(function(itemID, row)
            if HDG.DecorFilters.SoldFor(row, HDG.Constants.PVP_COST_KEYS) then set[itemID] = true end
        end)
        return set
    end,
})

Selectors:Register("decor.hidesPvp", {
    reads = {"account.config.hidePvpDecor"},
    fn = function(state) return state.account.config.hidePvpDecor end,
})

-- The setting's one predicate for the Decor, Acquire and Zone Scanner lists:
-- fn(itemID) -> true when that decor is hidden. Off hides nothing.
Selectors:Register("decor.isHiddenPvp", {
    calls = {"decor.hidesPvp", "decor.pvpItemIDs"},
    fn = function(state, ctx)
        if not Selectors:Call("decor.hidesPvp", state, ctx) then return function() return false end end
        local pvp = Selectors:Call("decor.pvpItemIDs", state, ctx)
        return function(itemID) return pvp[itemID] == true end
    end,
})

-- ===== Current zone button ====================================================
-- The Zone filter values for where the player stands: the zone the Zone Scanner
-- names, the map's own name (Sinfall, a building with a map of its own), and the
-- zone each vendor standing on this map is filed under (Torv Dubstomp stands on
-- Thunder Totem's map, filed under Highmountain). Only values the Zone dropdown
-- lists are kept, so the set never holds a zone that filters to nothing. Empty
-- where HDG knows no vendors: the button greys out.
Selectors:Register("acq.currentZones", {
    reads    = {"session.zone.currentMapID", "session.zone.currentZoneName",
                "session.zone.zoneLevelName", "session.resolvers.staticData.tick"},
    calls    = {"acq.axisMenuItems"},
    memoized = true,
    fn = function(state, ctx)
        local listed = {}
        for _, item in ipairs(Selectors:Call("acq.axisMenuItems", state, ctx).zone) do
            if not item.isAll then listed[item.value] = true end
        end
        local zone, out = state.session.zone, {}
        local function add(name) if listed[name] then out[name] = true end end
        add(zone.zoneLevelName)
        add(zone.currentZoneName)
        local Aug = HDG.StaticData.VendorAugment
        for _, npcID in ipairs(Aug:GetVendorsByMap(zone.currentMapID) or {}) do  -- exception(nullable): a map with no vendors has no bucket
            add(Aug:Get(npcID).zone)
        end
        return out
    end,
})

Selectors:Register("acq.hasCurrentZones", {
    calls = {"acq.currentZones"},
    fn = function(state, ctx) return next(Selectors:Call("acq.currentZones", state, ctx)) ~= nil end,
})

-- ===== Advanced filters: collapsible state + per-axis dropdowns ============
--
-- Each filter axis follows the same triple: filter (current value), label
-- (display text), menuItems (data-derived options). Helper below cuts
-- the boilerplate so adding a new axis is ~10 lines, not 30.

Selectors:Register("acq.advancedFiltersOpen", {
    reads = {"session.ui.acquisition.advancedFiltersOpen"},
    fn = function(state)
        local acq = state.session.ui.acquisition
        return acq.advancedFiltersOpen == true or false
    end,
})

Selectors:Register("acq.advancedFiltersLabel", {
    calls = {"acq.advancedFiltersOpen"},
    fn = function(state, ctx)
        local open = Selectors:Call("acq.advancedFiltersOpen", state, ctx)
        return open and "- Advanced Filters" or "+ Advanced Filters"
    end,
})

-- Per-axis filter registration. Each call adds three selectors:
--   acq.<axis>Filter      -> current value (default "all")
--   acq.<axis>Label       -> display text ("All <Plural>" when default, else value)
--   acq.<axis>MenuItems   -> sorted unique values from data, "all" pinned first
--
-- `getter` extracts the axis value from a single vendor record. `pluralLabel`
-- is the dropdown's default display ("All Zones", "All Reps", ...).
--
-- Menu items deduplicate via acq.axisMenuItems (shared, memoized);
-- one allVendors walk per invalidation cycle.
Selectors:Register("acq.axisMenuItems", {
    calls = { "acq.allVendors" },
    fn = function(state, ctx)
        local all = Selectors:Call("acq.allVendors", state, ctx)

        -- Single walk of allVendors fills every axis bucket simultaneously.
        -- (expansion is NOT here -- its menu enumerates the EXPANSION_DATA
        -- constant via acq.expansionMenuItems, not vendor-derived data.)
        local seen = { zone = {}, rep = {} }
        for _, v in ipairs(all) do
            local zone = v.zone
            if zone and zone ~= "?" and zone ~= "" then seen.zone[zone] = true end
            if type(v.reps) == "table" then
                for rep in pairs(v.reps) do seen.rep[rep] = true end
            end
        end

        local function bucket(name, label)
            local sorted = {}
            for val in pairs(seen[name]) do sorted[#sorted + 1] = val end
            table.sort(sorted)
            local out = { { kind = "checkbox", isAll = true, value = "all", text = label } }
            for _, val in ipairs(sorted) do
                out[#out + 1] = { kind = "checkbox", value = val, text = val }
            end
            return out
        end

        return {
            zone = bucket("zone", "All Zones"),
            rep  = bucket("rep",  "All Reps"),
        }
    end,
})

local function RegisterAxis(axis, pluralLabel)
    local stateKey = axis .. "Filter"
    Selectors:Register("acq." .. stateKey, {
        reads = { HDG.Paths.Join("session.ui.acquisition", stateKey) },
        fn = function(state)
            return state.session.ui.acquisition[stateKey]   -- multi-select SET ({} = all)
        end,
    })
    Selectors:Register("acq." .. axis .. "MenuItems", {
        -- Calls the shared axisMenuItems selector; framework memoization
        -- guarantees one allVendors walk per invalidation cycle.
        calls = { "acq.axisMenuItems" },
        fn = function(state, ctx)
            local buckets = Selectors:Call("acq.axisMenuItems", state, ctx)
            return buckets[axis] or { { value = "all", text = pluralLabel } }
        end,
    })
end

-- Expansion filter state reader (was RegisterAxis-generated; its menu now
-- enumerates the EXPANSION_DATA constant instead of sparse vendor-derived data).
Selectors:Register("acq.expansionFilter", {
    reads = {"session.ui.acquisition.expansionFilter"},
    fn = function(state)
        return state.session.ui.acquisition.expansionFilter   -- multi-select SET ({} = all)
    end,
})
-- Expansion dropdown options: enumerate the canonical EXPANSION_DATA via
-- HDG.Expansion.Each() (12-expansion lore order), "all" sentinel first. Menu
-- text is tinted with the per-expansion BRAND color via HDG.Expansion.
-- GetColorHex -- the same EXPANSION_DATA.color the Palette "expansion.*"
-- namespace wraps, but from the Core Expansion module (matches the
-- acq.detailExpansion precedent + resolves headless; Palette isn't loaded in
-- the test harness). Brand colors are scheme-invariant -> reads={} memoized
-- stays valid. The WowStyle2 trigger auto-renders the selected radio's text
-- (DropdownSelectionTextMixin -> FontString:SetText renders |c..|r markup), so
-- this colors BOTH the menu rows and the trigger. `value` stays the plain
-- display name (the filter key + `current ==` match). "All" sentinel neutral.
Selectors:Register("acq.expansionMenuItems", {
    reads    = {},
    memoized = true,
    fn = function()
        local out = { { kind = "checkbox", isAll = true, value = "all", text = "All Expansions" } }
        for _, e in HDG.Expansion.Each() do
            out[#out + 1] = {
                kind  = "checkbox",
                value = e.display,
                text  = HDG.Expansion.GetColorHex(e.display) .. e.display .. "|r",
            }
        end
        return out
    end,
})
RegisterAxis("zone", "All Zones")

-- Reputation is per-item, not per-vendor (1:N: a vendor can sell items
-- gated by multiple rep factions). RegisterAxis assumes a single per-vendor
-- value, so rep gets its own three selectors that walk vendor.reps sets.
Selectors:Register("acq.repFilter", {
    reads = {"session.ui.acquisition.repFilter"},
    fn = function(state)
        return state.session.ui.acquisition.repFilter   -- multi-select SET ({} = all)
    end,
})
-- Menu items: union of every vendor's reps set. Shares the axisMenuItems
-- selector with expansion + zone; framework memoization ensures one walk
-- per invalidation cycle.
Selectors:Register("acq.repMenuItems", {
    calls = { "acq.axisMenuItems" },
    fn = function(state, ctx)
        local buckets = Selectors:Call("acq.axisMenuItems", state, ctx)
        return buckets.rep or { { value = "all", text = "All Reps" } }
    end,
})

-- ===== Per-axis "is this filter active?" booleans =========================
-- Drive tag visibility + the "Active filters" label. Each returns true
-- when its axis is anything other than the default.
Selectors:Register("acq.hasSearchFilter", {
    calls = {"acq.filterQuery"},
    fn = function(state, ctx) return Selectors:Call("acq.filterQuery", state, ctx) ~= "" end,
})
Selectors:Register("acq.hasFactionFilter", {
    calls = {"acq.factionFilter"},
    fn = function(state, ctx) return next(Selectors:Call("acq.factionFilter", state, ctx)) ~= nil end,
})
Selectors:Register("acq.hasExpansionFilter", {
    calls = {"acq.expansionFilter"},
    fn = function(state, ctx) return next(Selectors:Call("acq.expansionFilter", state, ctx)) ~= nil end,
})
Selectors:Register("acq.hasZoneFilter", {
    calls = {"acq.zoneFilter"},
    fn = function(state, ctx) return next(Selectors:Call("acq.zoneFilter", state, ctx)) ~= nil end,
})
Selectors:Register("acq.hasRepFilter", {
    calls = {"acq.repFilter"},
    fn = function(state, ctx) return next(Selectors:Call("acq.repFilter", state, ctx)) ~= nil end,
})
Selectors:Register("acq.hasPresetFilter", {
    calls = {"acq.preset"},
    fn = function(state, ctx) return Selectors:Call("acq.preset", state, ctx) ~= nil end,
})
Selectors:Register("acq.hasMissingFilter", {
    calls = {"acq.missingOnly"},
    fn = function(state, ctx) return Selectors:Call("acq.missingOnly", state, ctx) end,
})

Selectors:Register("acq.hasCurrencyFilter", {
    calls = {"acq.currencyFilter"},
    fn = function(state, ctx) return next(Selectors:Call("acq.currencyFilter", state, ctx)) ~= nil end,
})

Selectors:Register("acq.anyFilterActive", {
    calls = {"acq.hasSearchFilter", "acq.hasFactionFilter", "acq.hasExpansionFilter",
             "acq.hasZoneFilter", "acq.hasRepFilter", "acq.hasPresetFilter",
             "acq.hasMissingFilter", "acq.hasSourceFilter", "acq.hasCurrencyFilter"},
    fn = function(state, ctx)
        return Selectors:Call("acq.hasSearchFilter",    state, ctx)
            or Selectors:Call("acq.hasFactionFilter",   state, ctx)
            or Selectors:Call("acq.hasExpansionFilter", state, ctx)
            or Selectors:Call("acq.hasZoneFilter",      state, ctx)
            or Selectors:Call("acq.hasRepFilter",       state, ctx)
            or Selectors:Call("acq.hasPresetFilter",    state, ctx)
            or Selectors:Call("acq.hasMissingFilter",   state, ctx)
            or Selectors:Call("acq.hasSourceFilter",    state, ctx)
            or Selectors:Call("acq.hasCurrencyFilter",  state, ctx)
    end,
})

Selectors:Register("acq.activeFiltersLabel", {
    calls = {"acq.anyFilterActive"},
    fn = function(state, ctx)
        if Selectors:Call("acq.anyFilterActive", state, ctx) then
            return HDG.Locale:Get("ACQ_ACTIVE_FILTERS")
        end
        return HDG.Locale:Get("ACQ_NO_ACTIVE_FILTERS")
    end,
})

-- Tag display text per axis. "Axis: Value [x]" -- the [x] glyph reads as
-- "click to clear" since the whole tag is the click target. Empty when
-- the filter isn't active so the tag's label widget stays blank when
-- visible=false drops the tag from the layout.
local function tagText(axis, valueLabel)
    return string.format("%s: %s  [x]", axis, valueLabel)
end
-- Join a multi-select filter SET's values for the chip text (sorted, stable).
-- labelMap optionally maps internal value -> display label (source axis).
local function _joinSet(set, labelMap)
    local vals = {}
    for v in pairs(set) do vals[#vals + 1] = labelMap and (labelMap[v] or v) or v end
    table.sort(vals)
    -- Cap the chip text so one many-value axis can't blow out the single-line row
    -- (the Layout engine has no flow/wrap): show up to 3, then "+N".
    local n = #vals
    if n <= 3 then return table.concat(vals, ", ") end
    return table.concat({ vals[1], vals[2], vals[3] }, ", ") .. string.format(" +%d", n - 3)
end
Selectors:Register("acq.tagSearch", {
    calls = {"acq.filterQuery"},
    fn = function(state, ctx)
        return tagText("Search", Selectors:Call("acq.filterQuery", state, ctx))
    end,
})
Selectors:Register("acq.tagFaction", {
    calls = {"acq.factionFilter"},
    fn = function(state, ctx)
        return tagText("Faction", _joinSet(Selectors:Call("acq.factionFilter", state, ctx)))
    end,
})
Selectors:Register("acq.tagExpansion", {
    calls = {"acq.expansionFilter"},
    fn = function(state, ctx)
        return tagText("Expansion", _joinSet(Selectors:Call("acq.expansionFilter", state, ctx)))
    end,
})
Selectors:Register("acq.tagZone", {
    calls = {"acq.zoneFilter"},
    fn = function(state, ctx)
        return tagText("Zone", _joinSet(Selectors:Call("acq.zoneFilter", state, ctx)))
    end,
})
Selectors:Register("acq.tagRep", {
    calls = {"acq.repFilter"},
    fn = function(state, ctx)
        return tagText("Rep", _joinSet(Selectors:Call("acq.repFilter", state, ctx)))
    end,
})
-- Preset + source tags. Display the human-readable label
-- (from ACQ_PRESETS / ACQ_SOURCES) rather than the internal value string.
Selectors:Register("acq.tagPreset", {
    calls = {"acq.preset"},
    fn = function(state, ctx)
        local v = Selectors:Call("acq.preset", state, ctx)
        if not v then return "" end
        for _, opt in ipairs(HDG.Constants.ACQ_PRESETS) do
            if opt.value == v then return tagText("Preset", opt.label) end
        end
        return tagText("Preset", v)
    end,
})
-- Uncollected is a valueless toggle, so its tag is just "Uncollected  [x]" (no
-- "Axis: Value" form -- there is no value).
Selectors:Register("acq.tagMissing", {
    calls = {"acq.missingOnly"},
    fn = function(state, ctx)
        if not Selectors:Call("acq.missingOnly", state, ctx) then return "" end
        return HDG.Locale:Get("DECOR_UNCOLLECTED") .. "  [x]"
    end,
})
Selectors:Register("acq.tagSource", {
    calls = {"acq.sourceFilter"},
    fn = function(state, ctx)
        local set = Selectors:Call("acq.sourceFilter", state, ctx)
        if next(set) == nil then return "" end
        local labels = {}
        for _, opt in ipairs(HDG.Constants.ACQ_SOURCES) do labels[opt.value] = opt.label end
        return tagText("Source", _joinSet(set, labels))
    end,
})
Selectors:Register("acq.tagCurrency", {
    calls = {"acq.currencyFilter", "acq.currencyOptions"},
    fn = function(state, ctx)
        local set = Selectors:Call("acq.currencyFilter", state, ctx)
        if next(set) == nil then return "" end
        return tagText("Currency", _joinSet(set, Selectors:Call("acq.currencyOptions", state, ctx).nameByKey))
    end,
})

-- ===== Shop by Vendor filters (acq.vendors) ==================================
-- Resolve a vendor record's byVendor entry. byVendor is keyed by the catalog
-- Zone: line (v.catalogZone); v.zone is the curated DISPLAY zone, which diverges
-- for ~10-20 vendors (curated sub-zone vs catalog's parent map). Centralised so
-- NO caller reconstructs the lookup and picks the wrong zone field -- that
-- divergence silently dropped zone-diverged vendors from filters + allCollected.
local function _vendorEntry(v)
    return HDG.HousingCatalogObserver:GetItemsByVendor(v.name, v.catalogZone)
end

-- A vendor passes an item-intrinsic filter (source / expansion / preset) if it
-- sells >=1 catalog item matching `itemPred` (acq.matchesItemFilters).
local function _vendorSellsMatchingItem(v, itemPred)
    local catalogVendor = _vendorEntry(v)
    if not catalogVendor then return false end  -- exception(nullable): a recipe-only vendor has no byVendor entry
    for _, itemID in ipairs(catalogVendor.items) do
        if itemPred(itemID) then return true end
    end
    return false
end

-- What the Hide PvP decor setting keeps in vendor mode: a vendor with a recipe, or
-- with one decor that isn't PvP. Not an item filter: that dropped every vendor with
-- no decor, which is every recipe-only vendor (caught moving the tests onto the real
-- observer, 2026-10-31). A vendor with no recipe comes from the catalog's byVendor.
local function _sellsMoreThanPvp(v, isHiddenPvp)
    if v.recipeCount > 0 then return true end
    for _, itemID in ipairs(_vendorEntry(v).items) do
        if not isHiddenPvp(itemID) then return true end
    end
    return false
end

-- Currency in vendor mode: the vendor passes if it sells >=1 item for a picked
-- currency at ITS OWN price -- the same item can cost gold here and anima at the
-- next vendor -- and that item also passes the item filters (itemPred nil = none).
local function _vendorSellsFor(v, set, itemPred)
    local catalogVendor = _vendorEntry(v)
    if not catalogVendor then return false end  -- exception(nullable): a recipe-only vendor has no byVendor entry
    for _, itemID in ipairs(catalogVendor.items) do
        local row = HDG.HousingCatalogObserver:GetRow(itemID)
        if row and (not itemPred or itemPred(itemID))  -- exception(boundary): GetRow nil pre-bake
            and _anyEntryIn(_priceAt(row, v.name, v.catalogZone), set) then
            return true
        end
    end
    return false
end

-- True when the vendor sells at least one recipe the player doesn't know.
-- Drives "Recipes + Missing" (missing = unknown recipe, not uncollected decor).
-- `knowledge` is recipes.knowledge (called by acq.vendors); known = by anyone on the account.
local function _vendorHasUnknownRecipe(knowledge, npcID)
    local offers = HDG.StaticData.RecipeSources:GetByNpcID(npcID)
    if not offers then return false end  -- exception(nullable): most vendors sell no recipe
    for _, offer in ipairs(offers) do
        if not (knowledge.mine[offer.itemID] or knowledge.alts[offer.itemID]) then return true end
    end
    return false
end

-- True when the vendor sells at least one rep-gated recipe. Lets the "Rep" preset
-- surface recipe rep gates -- the catalog only knows rep-gated decor; recipe rep
-- gates sit on each vendor's source in the recipe source augment.
local function _vendorHasRepGatedRecipe(npcID)
    local offers = HDG.StaticData.RecipeSources:GetByNpcID(npcID)
    if not offers then return false end  -- exception(nullable): most vendors sell no recipe
    for _, offer in ipairs(offers) do
        if offer.source.factionID then return true end  -- exception(optional): a source with no rep gate has no factionID
    end
    return false
end

-- Multi-field substring match for the search filter. Tests vendor name
-- AND zone (case-insensitive). `needle` is the lowered query.
local function _vendorMatchesSearch(v, needle)
    if v.name:lower():find(needle, 1, true) then return true end
    return v.zone and v.zone:lower():find(needle, 1, true) and true or false
end

-- Rep set-intersect: the vendor sells at least one item gated by ANY picked rep.
local function _vendorHasAnyRep(v, repSet)
    for r in pairs(repSet) do
        if v.reps[r] then return true end
    end
    return false
end

-- The axes acq.vendors filters on, read once per evaluation. The vendor's own axes
-- (search, faction, zone, rep) test the vendor record. The item axes (source /
-- expansion / preset / Missing) flow through the shared item predicate: a vendor
-- passes if it sells >=1 catalog item matching ALL of them, so the achievement / quest presets narrow to empty when no vendor sells
-- such items. The Recipes preset filters VENDORS (recipeCount) instead, so it and
-- its Missing stay out of hasItemFilter.
local function _readVendorFilters(state, ctx)
    local function call(name) return Selectors:Call(name, state, ctx) end
    local query, preset, missingOnly = call("acq.filterQuery"), call("acq.preset"), call("acq.missingOnly")
    local recipesPreset = preset == "recipes"
    local f = {
        needle      = query ~= "" and query:lower() or nil,
        factionSet  = call("acq.factionFilter"),
        zoneSet     = call("acq.zoneFilter"),
        repSet      = call("acq.repFilter"),
        currencySet = call("acq.currencyFilter"),
        preset = preset, recipesPreset = recipesPreset, missingOnly = missingOnly,
        hidesPvp    = call("decor.hidesPvp"),
        hasItemFilter = next(call("acq.sourceFilter")) ~= nil or next(call("acq.expansionFilter")) ~= nil
            or (preset ~= nil and not recipesPreset) or (missingOnly and not recipesPreset),
    }
    f.hasFaction, f.hasZone = next(f.factionSet) ~= nil, next(f.zoneSet) ~= nil
    f.hasRep, f.hasCurrency = next(f.repSet) ~= nil, next(f.currencySet) ~= nil
    return f
end

-- Nothing picked and Hide PvP decor off: acq.vendors is the whole list.
local function _anyVendorFilterOn(f)
    return f.needle ~= nil or f.hasFaction or f.hasZone or f.hasRep or f.hasItemFilter
        or f.recipesPreset or f.hasCurrency or f.hidesPvp
end

-- What the per-vendor test asks besides the picked sets. The item predicate serves
-- the currency check too: under Hide PvP, an Honor price on PvP decor doesn't count.
-- Recipe knowledge is for Recipes + Missing (missing = an unknown recipe).
local function _addVendorPredicates(f, state, ctx)
    if f.hasItemFilter or (f.hidesPvp and not f.recipesPreset) then
        f.itemPred = Selectors:Call("acq.matchesItemFilters", state, ctx)
    end
    f.isHiddenPvp = Selectors:Call("decor.isHiddenPvp", state, ctx)
    if f.recipesPreset and f.missingOnly then
        f.knowledge = Selectors:Call("recipes.knowledge", state, ctx)
    end
end

-- The vendor's own axes: search (name or zone), faction, zone, rep.
local function _ownAxesOK(v, f)
    if f.needle and not _vendorMatchesSearch(v, f.needle) then return false end
    if f.hasFaction and f.factionSet[v.faction] ~= true then return false end
    if f.hasZone and f.zoneSet[v.zone] ~= true then return false end
    return not f.hasRep or _vendorHasAnyRep(v, f.repSet)
end

-- The item axes: the vendor sells >=1 item the item filters pass -- or, under the Rep
-- preset, a rep-gated RECIPE (the catalog only knows rep-gated decor; recipe gates
-- live in RecipeSources) -- and, with a Currency pick, >=1 such item at its own price.
local function _itemAxesOK(v, f)
    if f.hasItemFilter and not _vendorSellsMatchingItem(v, f.itemPred)
            and not (f.preset == "reputation" and _vendorHasRepGatedRecipe(v.npcID)) then
        return false
    end
    return not f.hasCurrency or _vendorSellsFor(v, f.currencySet, f.itemPred)
end

-- The Recipes preset: a vendor selling a recipe; with Missing on, one the account
-- doesn't know.
local function _recipePresetOK(v, f)
    if not f.recipesPreset then return true end
    if f.missingOnly then return _vendorHasUnknownRecipe(f.knowledge, v.npcID) end
    return v.recipeCount > 0
end

-- AND across every axis. Hide PvP decor is a vendor rule (_sellsMoreThanPvp); the
-- item predicate leaves PvP decor out on its own when another item filter is on.
local function _vendorPasses(v, f)
    return _ownAxesOK(v, f) and _itemAxesOK(v, f) and _recipePresetOK(v, f)
        and (not f.hidesPvp or _sellsMoreThanPvp(v, f.isHiddenPvp))
end

-- Filtered vendors: acq.allVendors through every active axis (the helpers above read
-- only through the selectors named in `calls`).
Selectors:Register("acq.vendors", {
    memoized = true,  -- perf: filters the vendor walk; memo dedupes per flush
    reads = {"session.resolvers.staticData.tick"},
    calls = {"recipes.knowledge", "acq.allVendors", "acq.filterQuery", "acq.factionFilter",
             "acq.zoneFilter", "acq.repFilter", "acq.sourceFilter",
             "acq.expansionFilter", "acq.preset", "acq.missingOnly",
             "acq.currencyFilter", "acq.matchesItemFilters", "decor.hidesPvp", "decor.isHiddenPvp"},
    fn = function(state, ctx)
        local all = Selectors:Call("acq.allVendors", state, ctx)
        local f = _readVendorFilters(state, ctx)
        if not _anyVendorFilterOn(f) then return all end
        _addVendorPredicates(f, state, ctx)
        local out = {}
        for _, v in ipairs(all) do
            if _vendorPasses(v, f) then out[#out + 1] = v end
        end
        return out
    end,
})

-- True only when the vendor sells >=1 catalog item AND all are collected: the
-- allCollected stamp acq.vendorRows and acq.selectedVendor put on their copies.
local function vendorAllCollected(v, isColl)
    local catalogVendor = _vendorEntry(v)
    if not catalogVendor or #catalogVendor.items == 0 then return false end  -- exception(nullable): a recipe-only vendor has no byVendor entry
    for _, itemID in ipairs(catalogVendor.items) do
        if not isColl(itemID) then return false end
    end
    return true
end

-- acq.hasResults, blankVendor: data-state gates.
-- Gated on catalog ready so cold load doesn't flash a premature "no match".
Selectors:Register("acq.hasResults", {
    memoized = true,  -- perf: visibility-bound, evaluated every flush
    -- Emptiness counts the filtered acq.vendors (1:1 with vendorRows) -- NOT
    -- acq.vendorRows, which shallow-copies + allCollected-stamps every vendor
    -- purely for presentation.
    calls = { "acq.vendors" },
    fn = function(state, ctx) return #Selectors:Call("acq.vendors", state, ctx) > 0 end,
})
Selectors:Register("acq.blankVendor", {
    memoized = true,  -- perf: visibility-bound, evaluated every flush
    calls = { "acq.hasResults", "catalog.isReady" },
    fn = function(state, ctx)
        return Selectors:Call("catalog.isReady", state, ctx) and not Selectors:Call("acq.hasResults", state, ctx)
    end,
})

Selectors:Register("acq.vendorRows", {
    memoized = true,  -- perf: 1.4ms walk; called by the list binding + hasResults + blankVendor
    reads = {"session.resolvers.catalog.tick"},
    calls = {"acq.vendors", "decor.isCollected"},
    fn = function(state, ctx)
        local vendors = Selectors:Call("acq.vendors",       state, ctx)
        local isColl  = Selectors:Call("decor.isCollected", state, ctx)
        local out = {}
        for _, v in ipairs(vendors) do
            -- Shallow-copy so we can stamp `allCollected` without
            -- mutating the memoized acq.vendors cache.
            local stamped = {}
            for k, val in pairs(v) do stamped[k] = val end
            stamped.allCollected = vendorAllCollected(v, isColl)
            out[#out + 1] = stamped
        end
        return out
    end,
})


-- "Map N Vendors" button label: the waypointable vendors of the filtered set.
Selectors:Register("acq.mapAllLabel", {
    calls = {"acq.vendors"},
    fn = function(state, ctx)
        -- the count it will PIN: a vendor with no location gets no pin
        local n = 0
        for _, v in ipairs(Selectors:Call("acq.vendors", state, ctx)) do
            if v.canWaypoint then n = n + 1 end
        end
        return HDG.Locale:Get("ACQ_MAP_N_VENDORS"):format(n)
    end,
})

-- Count label: "X vendors"; "X of Y" when filtered.
Selectors:Register("acq.countLabel", {
    calls = {"acq.allVendors", "acq.vendors"},
    fn = function(state, ctx)
        local unit    = "vendor"
        local total   = #Selectors:Call("acq.allVendors", state, ctx)
        local visible = #Selectors:Call("acq.vendors",    state, ctx)
        if total == 0 then return "no " .. unit .. "s" end
        if visible == total then
            return visible == 1 and ("1 " .. unit) or string.format("%d %ss", total, unit)
        end
        return string.format("%d of %d %ss", visible, total, unit)
    end,
})

-- Selected-vendor master selector. Reads npcID from session state,
-- looks up the matching record in allVendors. Returns nil if no
-- selection (or selection points at a missing vendor).
Selectors:Register("acq.selectedNpcID", {
    memoized = true,
    reads = {"session.ui.acquisition.selectedNpcID"},
    fn = function(state)
        local acq = state.session.ui.acquisition
        return acq.selectedNpcID or nil
    end,
})

Selectors:Register("acq.selectedVendor", {
    -- npcID-less vendors (catalog-only NPCs absent from VendorAugment, and
    -- synthetic "World Vendors" groupings) carry no npcID, so they resolve via
    -- the (name, zone) the row click stamps -- mirrors acq.selected.items.
    reads = {
        "session.ui.acquisition.selectedVendorName",
        "session.ui.acquisition.selectedVendorZone",
    },
    calls = {"acq.selectedNpcID", "acq.allVendors", "decor.isCollected"},
    fn = function(state, ctx)
        local id   = Selectors:Call("acq.selectedNpcID", state, ctx)
        local acq  = state.session.ui.acquisition
        local name, zone = acq.selectedVendorName, acq.selectedVendorZone
        if not id and not name then return nil end
        local all = Selectors:Call("acq.allVendors", state, ctx)
        for _, v in ipairs(all) do
            if (id and v.npcID == id)
            or (not id and v.name == name and v.catalogZone == zone) then
                -- Shallow-copy and stamp allCollected. acq.allVendors is
                -- memoized so we can't mutate the cached row.
                local isColl  = Selectors:Call("decor.isCollected", state, ctx)
                local stamped = {}
                for k, val in pairs(v) do stamped[k] = val end
                stamped.allCollected = vendorAllCollected(v, isColl)
                return stamped
            end
        end
        return nil
    end,
})

-- Visibility gate for the action buttons (Waypoint / Show on Map) -- hide when
-- no vendor is selected so the action row collapses to zero height. A VENDOR,
-- not an npcID: a vendor new to the game has neither an npcID nor a location
-- yet, and its buttons grey out with the reason rather than vanish (owner
-- 2026-10-15).
Selectors:Register("acq.hasSelectedVendor", {
    calls = {"acq.selectedVendor"},
    fn = function(state, ctx)
        return Selectors:Call("acq.selectedVendor", state, ctx) ~= nil
    end,
})

Selectors:Register("acq.hasSelectedNpc", {
    calls = {"acq.selectedNpcID"},
    fn = function(state, ctx)
        return Selectors:Call("acq.selectedNpcID", state, ctx) ~= nil
    end,
})

-- Header meta line: Zone . Faction . coords. Expansion was removed -- it
-- already lives in the panel header's expansion-badge slot
-- (acq.detailExpansion binding), so duplicating it here was clutter.
-- Coords render without parens for the cleaner look; the curated note ends it.
Selectors:Register("acq.selected.headerLine", {
    calls = {"acq.selectedVendor"},
    fn = function(state, ctx)
        local v = Selectors:Call("acq.selectedVendor", state, ctx)
        if not v then return "" end
        local parts = {}
        if v.zone ~= "" then parts[#parts+1] = v.zone end   -- the catalog can ship a vendor with no Zone: line
        parts[#parts+1] = v.faction
        if v.x and v.y and v.x > 0 and v.y > 0 then  -- exception(nullable): a vendor new to the game has no coords yet
            parts[#parts+1] = string.format("%.1f, %.1f", v.x, v.y)
        else
            -- where the coords would sit: why Waypoint / Show on Map are greyed
            parts[#parts+1] = HDG.Locale:Get("VENDOR_LOC_UNKNOWN")
        end
        if v.note then parts[#parts+1] = v.note end  -- exception(nullable): a curated note, on some vendors only
        return table.concat(parts, "  -  ")
    end,
})

-- True when the selected vendor has a location: enables Waypoint / Show on Map.
-- They stay SHOWN for any selected vendor (owner 2026-10-15) and grey out here.
Selectors:Register("acq.selectedVendorMappable", {
    calls = {"acq.selectedVendor"},
    fn = function(state, ctx)
        local v = Selectors:Call("acq.selectedVendor", state, ctx)
        return v ~= nil and v.canWaypoint
    end,
})

-- "Requires <faction>" on a recipe sold behind a rep gate. A recipe source carries
-- factionID and minRep together. Met-aware through RepObserver, refreshed by the rep tick
-- in reads.
-- Unmet reads as plain text: no dim on readable content (owner 2026-10-31).
local function _recipeRepLine(recipe, textCC)
    local reqStr = HDG.Requirements.RecipeRepText(recipe.factionID, recipe.minRep)
    local prog = HDG.RepObserver:GetProgress(recipe.factionID, recipe.minRep)
    if prog and prog.met then  -- exception(nullable): GetProgress is nil for a faction the client cannot read
        return HDG.Theme:GetTextStateColorToken("collected") .. "|A:common-icon-checkmark:12:12|a " .. HDG.Locale:Get("ACQ_REQUIRES"):format(reqStr) .. "|r"
    end
    return textCC .. HDG.Locale:Get("ACQ_REQUIRES"):format(reqStr) .. "|r"
end

-- A selected recipe shows the RECIPE facts (known / cost / rep / profession), not
-- the crafted item's "Cost: free / Collected" -- those belong to the decor item,
-- listed separately under the Crafted source. "Where" is the recipe-aware
-- "Available from" vendor list below, with Wpt/Map per vendor.
local function _recipeDetailLines(recipe, textCC)
    local lines = {}
    lines[#lines + 1] = textCC .. HDG.Locale:Get(recipe.isKnown and "ACQ_RECIPE_KNOWN" or "ACQ_RECIPE_NOT_KNOWN") .. "|r"
    if recipe.costText ~= "" then lines[#lines + 1] = textCC .. HDG.Locale:Get("ACQ_COST") .. "|r" .. recipe.costText end
    if recipe.factionID then lines[#lines + 1] = _recipeRepLine(recipe, textCC) end  -- exception(nullable): only a rep-gated source carries factionID
    lines[#lines + 1] = textCC .. recipe.profession .. "|r"
    return table.concat(lines, "\n")
end

-- Every payment option (an item buyable for 30 coupons OR 500g shows both), or
-- `freeText` for an item with no cost. costVariants has an entry whenever there
-- is any cost.
local function _itemCostText(row, freeText)
    local cv = row.costVariants
    if #cv > 0 then return table.concat(cv, "  or  ") end
    return row.costLine ~= "" and row.costLine or freeText
end

-- The gate line, met-aware: a green check when satisfied, plain text when not
-- (no dim on readable content, owner 2026-10-31). Mirrors the recipe path.
local function _gateLineText(row, textCC)
    if HDG.Requirements.State(row, row.sourceTags[1]) == "met" then   -- the gate line is the first tag's
        return HDG.Theme:GetTextStateColorToken("collected") .. "|A:common-icon-checkmark:12:12|a " .. row.gateLine .. "|r"
    end
    -- The card is 138px wide and the item list above has the chip: a holiday or a building in words alone.
    return textCC .. (HDG.DecorFormat:TagCondition(row.sourceTags[1]) or row.gateLine) .. "|r"
end

-- Cost, collection (counts flux at runtime, so DecorFormat reads the live row),
-- placement and the gate line, each projected from the row's bake.
local function _itemDetailLines(row, textCC)
    local lines = { textCC .. "Cost: |r" .. _itemCostText(row, "free"), HDG.DecorFormat:Collection(row) }
    if row.placementLabel ~= "" then lines[#lines + 1] = textCC .. row.placementLabel .. "|r" end
    if row.gateLine then lines[#lines + 1] = _gateLineText(row, textCC) end  -- exception(nullable): only a gated item has a gate line
    return table.concat(lines, "\n")
end

-- Compact detail text for the action-column SELECTED block. Multi-line,
-- narrow-column friendly (action col is 150px wide). Each line projects a
-- single field from the catalog row (baked at BuildRow time) or a DecorFormat
-- helper for state-dependent rendering (collection counts flux at runtime).
-- Returns "" when nothing is selected so the parent visibility-gate collapses.
--
-- Reads account.config.scheme so the color codes refresh on scheme swap.
-- staticData.tick covers ItemAugment lookups inside the row bake (gate
-- factionID resolution).
Selectors:Register("acq.selectedItem.compactDetail", {
    calls = {"acq.selectedItemID", "decor.isCollected", "acq.selectedRecipe"},
    -- quest/ach/rep ticks: the gate line is met-aware (green check
    -- when satisfied) -- it refreshes when completion or rep changes.
    reads = {"account.config.scheme", "session.resolvers.staticData.tick",
             "session.resolvers.catalog.tick", "session.resolvers.rep.tick",
             "session.resolvers.questStatus.tick", "session.resolvers.achievementStatus.tick", "session.resolvers.questLog.tick"},
    fn = function(state, ctx)
        local textCC = HDG.Theme:ColorCode("text.primary")
        local recipe = Selectors:Call("acq.selectedRecipe", state, ctx)
        if recipe then return _recipeDetailLines(recipe, textCC) end
        local id = Selectors:Call("acq.selectedItemID", state, ctx)
        if not id then return "" end
        local row = HDG.HousingCatalogObserver:GetRow(id)
        if not row then return "" end  -- exception(nullable): catalog not swept yet
        return _itemDetailLines(row, textCC)
    end,
})


-- Items grid vs list view-mode. Grid (default) = cardGrid icons.
-- List = scrollbox rows showing icon + name + full cost (gold + every
-- currency cost segment). Multi-currency items only render their full
-- cost in list mode.
Selectors:Register("acq.itemsViewMode", {
    reads = {"account.ui.acquisition.itemsViewMode"},
    fn = function(state)
        local ui = state.account.ui.acquisition
        return ui.itemsViewMode or "grid"
    end,
})
Selectors:Register("acq.isItemsView_grid", {
    calls = {"acq.itemsViewMode", "acq.hasRecipes"},
    fn = function(state, ctx)
        -- Recipes render only as rows, so a recipe-selling vendor forces LIST.
        -- Transient override -- the persisted grid/list preference is untouched
        -- and restores when a non-recipe vendor is selected.
        if Selectors:Call("acq.hasRecipes", state, ctx) then return false end
        return Selectors:Call("acq.itemsViewMode", state, ctx) == "grid"
    end,
})
Selectors:Register("acq.isItemsView_list", {
    calls = {"acq.itemsViewMode", "acq.hasRecipes"},
    fn = function(state, ctx)
        if Selectors:Call("acq.hasRecipes", state, ctx) then return true end
        return Selectors:Call("acq.itemsViewMode", state, ctx) == "list"
    end,
})

-- An item's rep gate, the same at every vendor: factionID, minRep and name from
-- ItemAugment (a rep-gated augment row carries all three), else the catalog's
-- Faction: line, which names the faction only. 0 / 0 / "" = no gate.
local function _itemRepGate(catRow, aug)
    if aug and aug.factionID then  -- exception(nullable): ItemAugment is sparse; most items have no row, most rows no rep gate
        return aug.factionID, aug.minRep, aug.factionName
    end
    local gate = catRow.factionGate
    return 0, 0, gate and gate.factionName or ""  -- exception(nullable): only a rep-gated item has a factionGate
end

-- Wowhead URL composition. Matches HDG's WH_BASE + utm_source
-- pattern so referrers track back to the addon family.
Selectors:Register("acq.selected.wowheadUrl", {
    calls = {"acq.selectedNpcID"},
    fn = function(state, ctx)
        local id = Selectors:Call("acq.selectedNpcID", state, ctx)
        if not id then return "" end
        return "https://www.wowhead.com/npc=" .. tostring(id) .. "?utm_source=hdg"
    end,
})

-- One by-vendor item row: catalog facts + gate-met chip-dim stamps (repMet live
-- via the REP sourceTag). Rep name from ItemAugment, supplemented by the catalog
-- factionGate when the augment is silent. numStored / numPlaced are the catalog
-- row's live counts (a placement patches them and invalidates catalog.tick).
-- costText is the detail panel's cost text -- every payment option, each in its
-- own currency -- and "" for a free item, so a tile shows no cost rather than 0.
local function _buildSelectedVendorItem(itemID, catRow, isColl)
    local factionID, minRep, repName = _itemRepGate(catRow, HDG.StaticData.ItemAugment:Get(itemID))
    local iconTex, iconAtl = HDG.Format.CoerceIconPair(catRow.iconTexture, catRow.iconAtlas)
    local questDone, achEarned, repMet = _gateStamps(catRow)
    return {
        questDone         = questDone,
        achEarned         = achEarned,
        repMet            = repMet,
        kind              = "item",
        itemID            = itemID,
        name              = catRow.name,
        isCollected       = isColl(itemID) == true,
        numStored         = catRow.quantity,
        numPlaced         = catRow.numPlaced,
        costText          = _itemCostText(catRow, ""),
        costLine          = catRow.costLine,  -- baked cost line (icons); single-option fallback for costLineVariant
        costVariants      = catRow.costVariants,  -- per-payment-option lines (listRows expands)
        factionID         = factionID,
        minRep            = minRep,
        repName           = repName,
        currCost          = nil,  -- DEFERRED: CostAugment (no integer cost yet)
        questID           = 0,    -- default; real questIDs flow from ItemAugment sources
        achieveID         = 0,    -- DEFERRED: CostAugment
        iconTexture       = iconTex,
        iconAtlas         = iconAtl,
        iconModel         = catRow.iconModel,
        isAllowedIndoors  = catRow.isAllowedIndoors,
        isAllowedOutdoors = catRow.isAllowedOutdoors,
    }
end

-- CardGrid items: all items sold by the selected vendor, shaped
-- for acqVendorItemTile rendering. Sort puts uncollected tiles first,
-- then collected, alphabetical within each group.
--
-- Memoized: 4+ consumers fire on the same dispatch (acq.detailTitle,
-- acq.runSummary.text, items tile/list bindings). Cache invalidates on
-- selectedNpcID change + collection ownership + live-set + catalog
-- updates via the calls-chain reads closure.
Selectors:Register("acq.selected.items", {
    memoized = true,
    calls = {"decor.isCollected", "acq.selectedVendor"},
    reads = {
        "session.resolvers.staticData.tick",  -- ADR-003c StaticData marker (sweep rule 4c)
        "session.resolvers.catalog.tick",
        -- gate-met chip-dim signals (questDone/achEarned/repMet stamped per item below)
        "session.resolvers.questStatus.tick", "session.resolvers.achievementStatus.tick",
        "session.resolvers.questLog.tick", "session.resolvers.rep.tick",
    },
    fn = function(state, ctx)
        -- ONE identity rule for the selected vendor: acq.selectedVendor resolves
        -- npcID first, then the (name, zone) a row click stamps for npcID-less
        -- vendors. This selector used to read the stamps directly, so a jump
        -- from another window -- which carries the npcID and no zone -- painted
        -- the vendor's header but an empty goods list until the row was clicked
        -- by hand (Vamoose, 2026-09-11). byVendor is keyed by (name, catalogZone):
        -- the catalog's zone string, which can diverge from VendorAugment.zone
        -- (catalog ships parent map names like "Zuldazar" where VendorAugment
        -- has the city "Dazar'alor"), so the key comes from the resolved record,
        -- never from the augment.
        local vendor = Selectors:Call("acq.selectedVendor", state, ctx)
        if not vendor then return {} end  -- exception(nullable): nothing selected yet
        local vendorEntry = HDG.HousingCatalogObserver:GetItemsByVendor(vendor.name, vendor.catalogZone)
        if not vendorEntry then return {} end  -- exception(nullable): catalog-only vendor whose bucket the observer has not baked yet
        local isColl = Selectors:Call("decor.isCollected", state, ctx)
        local out = {}
        -- byVendor items come from rows already in byItemID, committed in the same
        -- atomic sweep, so every one has its catalog row (acq.allVendors reads it so too).
        for _, itemID in ipairs(vendorEntry.items) do
            out[#out + 1] = _buildSelectedVendorItem(itemID, HDG.HousingCatalogObserver.byItemID[itemID], isColl)
        end
        table.sort(out, function(a, b)
            if a.isCollected ~= b.isCollected then
                return not a.isCollected   -- uncollected first
            end
            if a.name == b.name then return a.itemID < b.itemID end
            return a.name < b.name
        end)
        return out
    end,
})

-- Recipes the SELECTED vendor sells (Acquire By-Vendor). The catalog can't
-- surface recipe purchases, so this reads RecipeSources' vendor index (the
-- recipe source augment) + recipes.knowledge for known-state. One row per recipe
-- sold by selectedNpcID; cost/rep come from THIS vendor's source record (a recipe
-- sold by 2 vendors thus appears under each, priced at each). Name and profession
-- come from DecorDB. itemNames: an item-token price is written out by name.
Selectors:Register("acq.selected.recipes", {
    memoized = true,
    reads = {
        "session.resolvers.staticData.tick",  -- ADR-003c StaticData marker (sweep rule 4c)
        "session.ui.acquisition.selectedNpcID",
        "session.itemNames.names",
    },
    calls = { "recipes.knowledge" },
    fn = function(state)
        local npcID = state.session.ui.acquisition.selectedNpcID
        if not npcID then return {} end
        local offers = HDG.StaticData.RecipeSources:GetByNpcID(npcID)
        if not offers then return {} end  -- exception(nullable): most vendors sell no recipe
        local knowledge = Selectors:Call("recipes.knowledge", state)
        local out = {}
        for _, offer in ipairs(offers) do
            local entry = HDG.StaticData.Recipes:Get(offer.itemID)
            local src   = offer.source
            out[#out + 1] = {
                kind       = "recipe",
                itemID     = offer.itemID,
                name       = "Recipe: " .. entry.name,
                profession = entry.profession,
                professionAtlas = HDG.Format.ProfessionAtlas(entry.profession),  -- resolved here, not at paint

                isKnown    = (knowledge.mine[offer.itemID] or knowledge.alts[offer.itemID]) == true,
                costText   = HDG.Format.FormatRecipeCost(src),
                factionID  = src.factionID,
                minRep     = src.minRep,
            }
        end
        table.sort(out, function(a, b) return a.name < b.name end)
        return out
    end,
})

-- Visibility gate for the recipe-rows section (true when the selected vendor
-- sells >= 1 recipe). Composes acq.selected.recipes so it shares its memo.
Selectors:Register("acq.hasRecipes", {
    calls = {"acq.selected.recipes"},
    fn = function(state, ctx)
        return #Selectors:Call("acq.selected.recipes", state, ctx) > 0
    end,
})

-- Vendor detail LIST view: items (kind="item") then recipe rows (kind="recipe").
-- The cardGrid stays items-only (acq.selected.items); only this list interleaves
-- recipes. Each source selector tags its own envelopes with `kind`, so this just
-- concatenates -- no mutation of the memoized source results.
Selectors:Register("acq.selected.listRows", {
    memoized = true,
    calls = {"acq.selected.items", "acq.selected.recipes"},
    fn = function(state, ctx)
        local items   = Selectors:Call("acq.selected.items",   state, ctx)
        local recipes = Selectors:Call("acq.selected.recipes", state, ctx)
        -- An item buyable two ways (30 Community Coupons OR 500g) lists once per
        -- payment option here; the cardGrid stays one-tile-per-item (a tile shows
        -- no cost, so a dup would be indistinguishable; its tooltip lists every option).
        local hasMultiCost = false
        for _, it in ipairs(items) do
            if it.costVariants and #it.costVariants > 1 then hasMultiCost = true break end
        end
        if #recipes == 0 and not hasMultiCost then return items end
        local out = {}
        for _, it in ipairs(items) do
            local variants = it.costVariants
            if variants and #variants > 1 then
                -- Shallow-copy per option (do NOT mutate the memoized source row);
                -- costLineVariant tells the row paint to show THIS option's cost.
                for i, line in ipairs(variants) do
                    local copy = {}
                    for k, v in pairs(it) do copy[k] = v end
                    copy.costLineVariant = line
                    copy.variantIndex    = i  -- keeps scrollbox row keys unique
                    out[#out + 1] = copy
                end
            else
                out[#out + 1] = it
            end
        end
        for _, r in ipairs(recipes) do out[#out + 1] = r end
        return out
    end,
})

-- A recipe row sets selectedRecipeItemID (alongside selectedItemID for the
-- model/name); clicking a decor item clears it. Non-nil => the detail pane
-- shows the RECIPE (known/cost/rep), not the crafted item's collected/free state.
Selectors:Register("acq.selectedRecipeItemID", {
    reads = {"session.ui.acquisition.selectedRecipeItemID"},
    fn = function(state)
        return state.session.ui.acquisition.selectedRecipeItemID
    end,
})

-- The selected recipe's envelope, found in the active vendor's recipe list (so
-- cost/rep are this vendor's). nil unless a recipe row is the active selection.
Selectors:Register("acq.selectedRecipe", {
    calls = {"acq.selectedRecipeItemID", "acq.selected.recipes"},
    fn = function(state, ctx)
        local id = Selectors:Call("acq.selectedRecipeItemID", state, ctx)
        if not id then return nil end
        for _, r in ipairs(Selectors:Call("acq.selected.recipes", state, ctx)) do
            if r.itemID == id then return r end
        end
        return nil
    end,
})

-- Map drawer: condensed shape for the vendorMap widget.
-- Returns { mapID, x, y, name, zone } or { mapID, name, zone, noPin } or nil.
-- x/y are 0-1 fractions (VendorDB stores percent 0-100, normalized here).
-- Un-augmented vendors (12.0.7 additions the augment doesn't cover yet) have
-- only the catalog's zone STRING -- resolve it to a uiMapID and draw the zone
-- pinless rather than showing nothing. ZoneNameResolver is a deterministic
-- static facade (RecipeSources:VendorCounts precedent).
Selectors:Register("acq.selected.mapPoint", {
    calls = {"acq.selectedVendor"},
    fn = function(state, ctx)
        local v = Selectors:Call("acq.selectedVendor", state, ctx)
        if not v then return nil end  -- exception(nullable): nothing selected
        if v.mapID and v.mapID ~= 0 then
            return {
                mapID = v.mapID,
                x     = (v.x or 0) / 100,   -- exception(nullable): a vendor new to the game has a map, no coords yet
                y     = (v.y or 0) / 100,   -- exception(nullable): as x
                name  = v.name,
                zone  = v.zone,
            }
        end
        local zoneMapID = HDG.ZoneNameResolver:MapIDForName(v.zone)
        if not zoneMapID then return nil end  -- exception(nullable): sub-zone strings have no uiMap
        return { mapID = zoneMapID, name = v.name, zone = v.zone, noPin = true }
    end,
})

-- True while an item of the vendor is picked: shows the SELECTED block.
Selectors:Register("acq.hasSelectedItem", {
    calls = {"acq.selectedItemID"},
    fn = function(state, ctx)
        return Selectors:Call("acq.selectedItemID", state, ctx) ~= nil
    end,
})

-- Vendor note text. Empty string when no note set, so the
-- editbox binding renders the placeholder. Read keyed by the current
-- selectedNpcID, not selectedVendor -- avoids re-resolving allVendors
-- when only the note text changes.
Selectors:Register("acq.selected.note", {
    calls = {"acq.selectedNpcID"},
    reads = {"account.vendorNotes"},
    fn = function(state, ctx)
        local id = Selectors:Call("acq.selectedNpcID", state, ctx)
        if not id then return "" end
        local notes = state.account.vendorNotes
        local n = notes[id]
        if not n then return "" end  -- exception(nullable): most vendors have no note
        return n.text
    end,
})

-- ===== The picked item =======================================================
Selectors:Register("acq.selectedItemID", {
    memoized = true,
    reads = {"session.ui.acquisition.selectedItemID"},
    fn = function(state)
        local acq = state.session.ui.acquisition
        return acq.selectedItemID or nil
    end,
})


Selectors:Register("acq.selectedItem", {
    memoized = true,
    reads = {"session.resolvers.catalog.tick", "session.ui.acquisition.selectedItemID"},
    fn = function(state)
        local id = state.session.ui.acquisition.selectedItemID
        if not id then return nil end
        local row = HDG.HousingCatalogObserver:GetRow(id)
        if not row then return nil end

        return { itemID = id, name = row.name, isCollected = HDG.HousingCatalogObserver:IsOwned(row) }
    end,
})

-- Selected item's display name. Wraps in the "collected" color token when
-- isCollected so the SELECTED block's name matches the row factory's
-- green-name treatment (rows in the items list use the same wrap). reads
-- account.config.scheme so the baked color refreshes on scheme swap.
Selectors:Register("acq.selectedItem.name", {
    reads = {"account.config.scheme", "session.resolvers.catalog.tick"},
    calls = {"acq.selectedItem", "acq.selectedRecipe"},
    fn = function(state, ctx)
        -- Recipe scroll selected -> "Recipe: <name>" (known -> collected color).
        local recipe = Selectors:Call("acq.selectedRecipe", state, ctx)
        if recipe then return HDG.Theme:CollectionLabel(recipe.isKnown, recipe.name) end
        local v = Selectors:Call("acq.selectedItem", state, ctx)
        if not v then return HDG.Locale:Get("ACQ_CLICK_ITEM") end
        local label = HDG.Theme:CollectionLabel(v.isCollected, v.name)
        -- A decor item's name links to its Decor entry (wired in
        -- AcquisitionController:_wireDecorHyperlink), so a player browsing a
        -- vendor can get there without noting the name and searching for it.
        -- The collected colour stays: it is the item's state, and the link
        -- announces itself on hover.
        if not HDG.HousingCatalogObserver:GetRow(v.itemID) then return label end  -- exception(nullable): a vendor can list an item the catalog lacks
        return "|Hhdgrdecor:" .. v.itemID .. "|h" .. label .. "|h"
    end,
})
