-- HDG.Selectors -- Acquisition tab
-- ============================================================================
-- acq.* selectors: Shop by Vendor's vendors, the chosen one and what it sells. What the
-- filters ask, the list they leave and their menus are HDGR_Selectors_VendorFilters.lua.

HDG = HDG or {}
local Selectors = HDG.Selectors
local C  = HDG.Constants
local VF = HDG.VendorFilters

local function _text(key) return HDG.Locale:Get(key) end
local function _paint(token, text) return HDG.Theme:ColorCode(token) .. text .. "|r" end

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
-- acq.allVendors is the master list; acq.vendors is what the filters leave of it. The
-- right side is acq.selectedNpcID and one acq.selected.* selector per field.

-- Master vendor list: one row per byVendor (name, zone), joined with VendorAugment
-- for location, allegiance and expansion, plus the vendors who sell only recipes.
--
-- `side` and `reps` are DIFFERENT axes:
--   side = vendor's allegiance (A/H/N) from VendorAugment, or "N" default. Named as the catalog's vendor records name it, so one
--          Waypoint path serves every tab (UI.WaypointToVendor).
--   reps = set of rep faction NAMES that gate items this vendor sells.
--          Built from catalog row.factionGate per item -- O(1) at filter
--          time by caching on the vendor record.
--
-- canWaypoint = the vendor has a location (VendorRank.HasLocation). Vendors known
-- only by name, and new ones with no coords yet, still appear with canWaypoint=false.
-- Reads session.resolvers.catalog.tick so the list rebuilds on each sweep.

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
        side = "N", canWaypoint = false,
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
        for _, v in ipairs(list) do v.search = HDG.SearchText.Loose(v.name .. "\n" .. v.zone) end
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

-- ===== Where the player stands ================================================
-- The zone names some vendor is listed under.
Selectors:Register("acq.listedZones", {
    memoized = true,
    calls = {"acq.allVendors"},
    fn = function(state, ctx)
        local out = {}
        for _, v in ipairs(Selectors:Call("acq.allVendors", state, ctx)) do out[v.zone] = true end
        return out
    end,
})
-- The zones that count as where the player stands: the zone the Zone Scanner names, the
-- map's own name (Sinfall, a building with a map of its own), and the zone each vendor
-- standing on this map is filed under (Torv Dubstomp stands on Thunder Totem's map, filed
-- under Highmountain). Only zones some vendor is listed under, so it never holds one that
-- filters to nothing. Empty where HDG knows no vendors.
Selectors:Register("acq.currentZones", {
    reads    = {"session.zone.currentMapID", "session.zone.currentZoneName",
                "session.zone.zoneLevelName", "session.resolvers.staticData.tick"},
    calls    = {"acq.listedZones"},
    memoized = true,
    fn = function(state, ctx)
        local listed = Selectors:Call("acq.listedZones", state, ctx)
        local zone, out = state.session.zone, {}
        local function add(name) if name ~= "" and listed[name] then out[name] = true end end   -- "" = the game names no zone here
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

-- ===== The list ===============================================================

-- Whether the vendor sells decor and every piece is collected.
local function vendorAllCollected(v, isColl)
    local items = VF.GoodsOf(v)
    for _, itemID in ipairs(items) do
        if not isColl(itemID) then return false end
    end
    return #items > 0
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

-- ===== The chosen vendor ======================================================

-- One selector that reads the chosen vendor: fn(vendor, state, ctx), and "" for none.
local function _ofVendor(name, spec)
    local fn = spec.fn
    spec.calls = spec.calls or {}
    table.insert(spec.calls, 1, "acq.selectedVendor")
    spec.fn = function(state, ctx)
        local v = Selectors:Call("acq.selectedVendor", state, ctx)
        return v and fn(v, state, ctx) or ""   -- exception(nullable): nothing chosen
    end
    Selectors:Register(name, spec)
end

_ofVendor("acq.selected.title", { fn = function(v) return v.name end })

-- "Founder's Point  54.4, 32.8  Neutral  Midnight". No coordinates says why Waypoint and
-- Map are greyed.
_ofVendor("acq.selected.facts", {
    reads = {"account.config.locale"},
    fn = function(v)
        local parts = {}
        if v.zone ~= "" then parts[1] = v.zone end   -- exception(boundary): the catalog can ship a vendor with no Zone: line
        parts[#parts + 1] = v.canWaypoint and ("%.1f, %.1f"):format(v.x, v.y) or _text("VENDOR_LOC_UNKNOWN_TITLE")
        parts[#parts + 1] = VF.Label("side", v.side)
        if v.expansion then parts[#parts + 1] = v.expansion end   -- exception(nullable): a vendor VendorAugment lacks has no expansion
        return table.concat(parts, "   ")
    end,
})
-- "14 of 22 collected", ticked and green once it has nothing left for you.
_ofVendor("acq.selected.progress", {
    reads = {"account.config.scheme", "account.config.locale"},
    calls = {"acq.selected.items"},
    fn = function(_, state, ctx)
        local items, have = Selectors:Call("acq.selected.items", state, ctx), 0
        if #items == 0 then return "" end
        for _, item in ipairs(items) do
            if item.isCollected then have = have + 1 end
        end
        local text = _text("ACQ_PROGRESS"):format(have, #items)
        if have < #items then return text end
        return "|A:common-icon-checkmark:14:14|a " .. _paint("semantic.success", text)
    end,
})
-- What HDG knows about the vendor itself ("Holiday hut").
_ofVendor("acq.selected.curatedNote", {
    reads = {"account.config.scheme"},
    fn = function(v) return v.note and _paint("semantic.accent", v.note) end,   -- exception(nullable): on some vendors only
})
Selectors:Register("acq.showCuratedNote", {
    calls = {"acq.selected.curatedNote"},
    fn = function(state, ctx) return Selectors:Call("acq.selected.curatedNote", state, ctx) ~= "" end,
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

-- The goods as pictures or as a list.
for _, mode in ipairs({ "grid", "list" }) do
    Selectors:Register("acq.isItemsView_" .. mode, {
        reads = {"account.ui.acquisition.itemsViewMode"},
        fn = function(state) return state.account.ui.acquisition.itemsViewMode == mode end,
    })
end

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

-- Every way the item can be paid for (30 coupons OR 500g shows both), or "" for none.
-- costVariants has an entry whenever there is any cost.
local function _itemCostText(row)
    local cv = row.costVariants
    if #cv > 0 then return table.concat(cv, "  or  ") end
    return row.costLine
end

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
        costText          = _itemCostText(catRow),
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

-- What the chosen vendor sells, uncollected first, then by name.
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
                fullWidth  = true, height = C.VENDOR_STAGE.ROW,   -- among the pictures it takes a line of its own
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

-- ===== Its goods, by how they answer the filters ==============================
-- { asks, fit, rest }: with nothing asked of the goods every one is in `rest`.
Selectors:Register("acq.selected.split", {
    memoized = true,
    reads = {"session.resolvers.staticData.tick", "session.resolvers.catalog.tick"},
    calls = {"acq.selected.items", "acq.selectedVendor", "acq.ask"},
    fn = function(state, ctx)
        local items = Selectors:Call("acq.selected.items", state, ctx)
        local ask   = Selectors:Call("acq.ask", state, ctx)
        local v     = Selectors:Call("acq.selectedVendor", state, ctx)
        local out   = { asks = #items > 0 and VF.AsksGoods(ask), fit = {}, rest = {} }
        for _, item in ipairs(items) do
            local into = out.asks and VF.GoodFits(ask, v, item.itemID) and out.fit or out.rest
            into[#into + 1] = item
        end
        return out
    end,
})

local function _heading(key, text)
    return { isBand = true, bandKey = key, name = text, fullWidth = true, height = C.DECOR_STAGE.HEADING_HEIGHT }
end
local function _countText(n, one, many) return n == 1 and _text(one) or _text(many):format(n) end

-- An item buyable two ways (30 Community Coupons OR 500g) takes a line per way in the list.
-- variantIndex keeps the rows' keys apart; the copies leave the memoized item alone.
local function _addPerPrice(out, item)
    if #item.costVariants < 2 then out[#out + 1] = item return end
    for i, line in ipairs(item.costVariants) do
        local copy = { costLineVariant = line, variantIndex = i }
        for k, v in pairs(item) do copy[k] = v end
        out[#out + 1] = copy
    end
end
local function _addOnce(out, item) out[#out + 1] = item end

-- What fits under its heading, what doesn't, then the recipes.
local function _goods(state, ctx, addItem)
    local split, recipes = Selectors:Call("acq.selected.split", state, ctx), Selectors:Call("acq.selected.recipes", state, ctx)
    local out = {}
    if #split.fit > 0 then
        out[1] = _heading("band:fit", _countText(#split.fit, "ACQ_FITS_ONE", "ACQ_FITS"))
        for _, item in ipairs(split.fit) do addItem(out, item) end
    end
    if split.asks and #split.rest > 0 then
        out[#out + 1] = _heading("band:rest", _text(#split.fit > 0 and "ACQ_MORE" or "DECOR_COUNT_ALL"):format(#split.rest))
    end
    for _, item in ipairs(split.rest) do addItem(out, item) end
    if #recipes > 0 then
        out[#out + 1] = _heading("band:recipes", _countText(#recipes, "ACQ_RECIPES_ONE", "ACQ_RECIPES"))
        for _, recipe in ipairs(recipes) do out[#out + 1] = recipe end
    end
    return out
end
for name, addItem in pairs({ pictures = _addOnce, listRows = _addPerPrice }) do
    Selectors:Register("acq.selected." .. name, {
        memoized = true,
        reads = {"account.config.locale"},
        calls = {"acq.selected.split", "acq.selected.recipes"},
        fn = function(state, ctx) return _goods(state, ctx, addItem) end,
    })
end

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

-- The note is one line under the vendor's facts, or the box it is written in.
Selectors:Register("acq.isNoteOpen", {
    reads = {"session.ui.acquisition.noteOpen"},
    calls = {"acq.hasSelectedNpc"},
    fn = function(state, ctx)
        return state.session.ui.acquisition.noteOpen and Selectors:Call("acq.hasSelectedNpc", state, ctx)
    end,
})
Selectors:Register("acq.noteLine", {
    reads = {"account.config.scheme", "account.config.locale"},
    calls = {"acq.selected.note"},
    fn = function(state, ctx)
        local text = HDG.Format.OneLine(Selectors:Call("acq.selected.note", state, ctx))
        if text == "" then return "" end
        return _paint("semantic.accent", _text("DECOR_NOTE_LINE")) .. " " .. text
    end,
})
Selectors:Register("acq.showNoteLine", {
    calls = {"acq.isNoteOpen", "acq.noteLine"},
    fn = function(state, ctx)
        return not Selectors:Call("acq.isNoteOpen", state, ctx) and Selectors:Call("acq.noteLine", state, ctx) ~= ""
    end,
})

-- ===== The picked item =======================================================
-- What the player clicked, else the first of the goods, one that fits before the rest, so
-- the box is never empty beside a vendor with decor.
Selectors:Register("acq.selectedItemID", {
    reads = {"session.ui.acquisition.selectedItemID"},
    calls = {"acq.selected.split"},
    fn = function(state, ctx)
        local id = state.session.ui.acquisition.selectedItemID
        if id then return id end
        local split = Selectors:Call("acq.selected.split", state, ctx)
        local first = split.fit[1] or split.rest[1]
        return first and first.itemID   -- exception(nullable): a vendor of recipes only
    end,
})
Selectors:Register("acq.hasSelectedItem", {
    calls = {"acq.selectedItemID"},
    fn = function(state, ctx) return Selectors:Call("acq.selectedItemID", state, ctx) ~= nil end,
})

Selectors:Register("acq.selectedItem", {
    memoized = true,
    reads = {"session.resolvers.catalog.tick"},
    calls = {"acq.selectedItemID"},
    fn = function(state, ctx)
        local id = Selectors:Call("acq.selectedItemID", state, ctx)
        local row = id and HDG.HousingCatalogObserver:GetRow(id)
        if not row then return nil end   -- exception(nullable): nothing picked, or the catalog is cold
        return { itemID = id, name = row.name, iconTexture = row.iconTexture, iconAtlas = row.iconAtlas, iconModel = row.iconModel }
    end,
})
-- The one picture beside the map, as the pictureWall takes it.
Selectors:Register("acq.pick.pictures", {
    memoized = true,
    calls = {"acq.selectedItem"},
    fn = function(state, ctx) return { Selectors:Call("acq.selectedItem", state, ctx) } end,
})
Selectors:Register("acq.selectedItem.name", {
    calls = {"acq.selectedItem", "acq.selectedRecipe"},
    fn = function(state, ctx)
        local shown = Selectors:Call("acq.selectedRecipe", state, ctx) or Selectors:Call("acq.selectedItem", state, ctx)
        return shown and shown.name or ""   -- exception(nullable): a vendor of recipes only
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

-- What stands between the player and the piece, a line each: green with a tick once met.
-- A holiday or a garrison building in the game's own words.
local function _addUnlockLines(lines, row)
    local n = 0
    for _, tag in ipairs(row.sourceTags) do
        local stands = HDG.Requirements.State(row, tag)
        local words  = HDG.DecorFormat:TagCondition(tag) or stands and tag.text
        if words and n < C.VENDOR_STAGE.UNLOCKS then
            n = n + 1
            lines[#lines + 1] = HDG.Theme:SourceChip(tag.kind, false, tag.chip) .. "  "
                .. (stands == "met" and "|A:common-icon-checkmark:12:12|a " .. _paint("semantic.success", words) or words)
        end
    end
end
local function _itemDetailLines(row)
    local lines = {
        row.isOwned and _paint("semantic.success", _text("DECOR_STAGE_COLLECTED"):format(row.quantity, row.numPlaced))
            or _paint("semantic.error", _text("DECOR_STAGE_NOT_COLLECTED")),
    }
    local cost = _itemCostText(row)
    if cost ~= "" then lines[2] = cost end
    _addUnlockLines(lines, row)
    return table.concat(lines, "\n")
end

Selectors:Register("acq.selectedItem.compactDetail", {
    calls = {"acq.selectedItemID", "acq.selectedRecipe", "acq.hasSelectedVendor"},
    -- quest, achievement and reputation ticks: an unlock turns green when it is met.
    reads = {"account.config.scheme", "account.config.locale", "session.resolvers.staticData.tick",
             "session.resolvers.catalog.tick", "session.resolvers.rep.tick",
             "session.resolvers.questStatus.tick", "session.resolvers.achievementStatus.tick", "session.resolvers.questLog.tick"},
    fn = function(state, ctx)
        if not Selectors:Call("acq.hasSelectedVendor", state, ctx) then return "" end
        local recipe = Selectors:Call("acq.selectedRecipe", state, ctx)
        if recipe then return _recipeDetailLines(recipe, HDG.Theme:ColorCode("text.primary")) end
        local id = Selectors:Call("acq.selectedItemID", state, ctx)
        if not id then return _text("ACQ_RECIPES_ONLY") end
        local row = HDG.HousingCatalogObserver:GetRow(id)
        return row and _itemDetailLines(row) or ""   -- exception(nullable): catalog not swept yet
    end,
})

-- ===== The box along the foot =================================================

Selectors:Register("acq.isPickFolded", {
    reads = {"account.ui.acquisition.pickFolded"},
    fn = function(state) return state.account.ui.acquisition.pickFolded end,
})
Selectors:Register("acq.isPickOpen", {
    calls = {"acq.isPickFolded"},
    fn = function(state, ctx) return not Selectors:Call("acq.isPickFolded", state, ctx) end,
})
Selectors:Register("acq.showPickPicture", {
    calls = {"acq.isPickOpen", "acq.selectedItem"},
    fn = function(state, ctx)
        return Selectors:Call("acq.isPickOpen", state, ctx) and Selectors:Call("acq.selectedItem", state, ctx) ~= nil
    end,
})
-- Folded: "Festive Red Candle: 100 gold", or that the map is in here.
Selectors:Register("acq.pick.foldedText", {
    reads = {"account.config.scheme", "account.config.locale", "session.resolvers.catalog.tick"},
    calls = {"acq.selectedItemID", "acq.selectedItem.name", "acq.selectedRecipe"},
    fn = function(state, ctx)
        local name = Selectors:Call("acq.selectedItem.name", state, ctx)
        if name == "" then return _text("COMMON_MAP") end
        local recipe = Selectors:Call("acq.selectedRecipe", state, ctx)
        local cost = recipe and recipe.costText
            or _itemCostText(HDG.HousingCatalogObserver:GetRow(Selectors:Call("acq.selectedItemID", state, ctx)))
        return cost ~= "" and name .. ": " .. _paint("text.primary", cost) or name
    end,
})
Selectors:Register("acq.pick.foldText", {
    reads = {"account.config.locale"},
    calls = {"acq.isPickFolded"},
    fn = function(state, ctx)
        return _text(Selectors:Call("acq.isPickFolded", state, ctx) and "DECOR_HOW_SHOW" or "DECOR_HOW_HIDE")
    end,
})
Selectors:Register("acq.isPickOnShoppingList", {
    calls = {"shopping.activeListItemIDs", "acq.selectedItemID"},
    fn = function(state, ctx)
        local id = Selectors:Call("acq.selectedItemID", state, ctx)
        return id ~= nil and Selectors:Call("shopping.activeListItemIDs", state, ctx)[id] == true
    end,
})

-- ===== The sizes ==============================================================

Selectors:Register("acq.gridRows", {
    calls = {"acq.isMenusOpen", "acq.isPickFolded"},
    fn = function(state, ctx)
        local S, V = C.DECOR_STAGE, C.VENDOR_STAGE
        return { Selectors:Call("acq.isMenusOpen", state, ctx) and S.BAR_ROW + S.BAR_PAD or 0, "fill",
                 Selectors:Call("acq.isPickFolded", state, ctx) and V.PICK_FOLDED or V.PICK }
    end,
})
