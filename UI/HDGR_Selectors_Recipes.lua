-- HDG.Selectors -- Recipes tab + Warehouse sub-view
-- ============================================================================
-- recipes.*: master list, queue, materials projections (Direct/Raw/Grouped).
-- warehouse.*: lumber stocks, all materials, used-in panel.

HDG = HDG or {}
local Selectors = HDG.Selectors

-- Selectors are pure (ADR-003). Recipe DB reads use the ADR-003a
-- deterministic-module-read carve-out (post-init, idempotent, non-Blizzard-API).

-- Declared here, defined with the list: the Warehouse rows above it read it too.
local expansionShort

-- Locale-correct display name: ItemNameResolver (live C_Item.GetItemInfo first) wins; the baked
-- English name is the cold-load placeholder. Matches old HDG's GetLocalizedName "prefer WoW API
-- over hardcoded DB name." Every selector calling this MUST read "session.itemNames.names" so the
-- async resolve (ITEM_INFO_RESOLVED) re-fires it (sweep resolver-facade contract enforces this).
local _localName = HDG.Format.LocalItemName  -- hygiene A16

-- ---------- Resolved recipe DB (seed <- runtime capture) ---------------------
-- Convert a captured reagent set { [rid] = qty } into the DecorDB reagent shape
-- { [rid] = { qty, name } }. Carries the seed's reagent name when the id is
-- unchanged; a genuinely new reagent id (12.1 swap) resolves its name at display
-- via _localName, so a nil name here is fine.
local function _overlayReagents(captured, seedReagents)
    local out = {}
    for rid, qty in pairs(captured) do
        local sr = seedReagents and seedReagents[rid]  -- exception(nullable): new reagent id absent from seed
        out[rid] = { qty = qty, name = sr and sr.name }
    end
    return out
end

-- The single read seam for recipe REAGENTS: the shipped seed (StaticData.Recipes)
-- with runtime-captured reagents overlaid per crafted-decor itemID
-- (account.recipeCapture, filled by ProfessionScanner:CaptureRecipeData). This is
-- how 12.1's reduced-lumber costs reach the UI without a seed reship -- the scan
-- overrides whatever the seed shipped. Identity fields (name/spellID/decorID/
-- category/profession) stay seed-owned; only reagents are corrected on entries the
-- seed knows. A capture's profession is used only for a recipe the seed does not ship.
-- Profession is seed-owned because a recipe never changes profession, and this merge is
-- the one place that holds both the seed and the capture to judge them. Captures saved
-- through 3.39.2 labelled every recipe with the open WINDOW's profession, and a guild scan
-- saved all of Leatherworking's recipes as "Mining" (2026-10-25): with capture-wins, the
-- Recipes list grew a Mining group of Leatherworking decor. Every capture that disagreed
-- with the seed on two accounts was one of those. Judging here repairs those saves on
-- read, with no migration, and a bad label cannot come back the same way.
-- Memoized on account.recipeCapture: rebuilds only when a scan changes capture.
-- Keyed by crafted-decor itemID to match StaticData.Recipes:Get -- consumers that
-- did :Get(itemID) index this by the same key. (GetAll's raw table is keyed by the
-- DecorDB synthetic build-ID instead, so we re-key here; iteration consumers read
-- entry.itemID either way.)
-- The scanner captures the profession name LOCALIZED ("Alchemie" on deDE). Using that
-- for a seed-absent recipe breaks every join against the curated English data --
-- HDGR_Profession.lua's own header calls this out and names captured recipes
-- specifically. Map it back through the alias index here rather than at capture, so
-- SavedVariables already written by a non-enUS client are repaired on read too. An
-- unmapped name is kept as-is: that means PROFESSION_DATA is missing an alias, which is
-- a data gap to fix, not something to silently drop.
local function _canonProfession(name)
    if not name then return nil end   -- exception(nullable): pre-walk captures have no profession yet
    local entry = HDG.Profession.GetByName(name)
    return entry and entry.name or name
end

-- True when a capture's reagents are what the seed entry already ships: the seed
-- ships from scans, so most captures match it (321 of 346 on one account,
-- 2026-10-21), and a copy of each was most of this selector's 749 KB a build.
-- Profession is not compared -- the seed owns it (see recipes.db's header).
local function _captureMatchesSeed(ov, entry)
    local seedReagents = entry.reagents
    if not seedReagents then return next(ov.reagents) == nil end  -- exception(optional): a seed entry may ship without reagents
    for rid, qty in pairs(ov.reagents) do
        local sr = seedReagents[rid]  -- exception(nullable): a reagent the seed does not list
        if not (sr and sr.qty == qty) then return false end
    end
    for rid in pairs(seedReagents) do
        if ov.reagents[rid] == nil then return false end
    end
    return true
end

Selectors:Register("recipes.db", {
    reads    = { "account.recipeCapture", "session.resolvers.staticData.tick" },  -- staticData.tick: ADR-003c GetAll facade contract
    memoized = true,
    fn = function(state)
        local seed = HDG.StaticData.Recipes:GetAll()
        local cap  = state.account.recipeCapture
        local merged = {}
        for _, entry in pairs(seed) do
            if entry.itemID then
                local ov = cap[entry.itemID]  -- exception(nullable): most entries have no override
                if ov and _captureMatchesSeed(ov, entry) then
                    merged[entry.itemID] = entry   -- the capture agrees: share the seed ref
                elseif ov then
                    local m = {}
                    for k, v in pairs(entry) do m[k] = v end
                    m.reagents = _overlayReagents(ov.reagents, entry.reagents)
                    merged[entry.itemID] = m
                else
                    merged[entry.itemID] = entry   -- unchanged: share the seed ref
                end
            end
        end
        -- Materialize captured recipes the seed doesn't ship (new 12.1 recipes): the scan is
        -- the source of truth, seed a shrinking fallback. category is the decor constant;
        -- name/decorID resolve downstream from the catalog + itemID; expansion is the captured
        -- skill-line from the profession book's category-tree walk (nil on pre-walk captures
        -- until the next scan backfills -> uncategorized rather than not-at-all).
        for itemID, ov in pairs(cap) do
            if not merged[itemID] then
                merged[itemID] = {
                    itemID     = itemID,
                    spellID    = ov.spellID,
                    profession = _canonProfession(ov.profession),
                    category   = "House Decor",
                    expansion  = ov.expansion,
                    name       = ov.name,
                    reagents   = _overlayReagents(ov.reagents, nil),
                }
            end
        end
        return merged
    end,
})

-- [spellID] = decor itemID over recipes.db (seed + capture): the decor recipe set the
-- knowledge derivation and ProfessionScanner's spellbook pass both walk. Rebuilt only
-- when recipes.db is.
Selectors:Register("recipes.spellToItem", {
    memoized = true,
    calls    = { "recipes.db" },
    fn = function(state, ctx)
        local out = {}
        for itemID, r in pairs(Selectors:Call("recipes.db", state, ctx)) do
            if r.spellID then out[r.spellID] = itemID end  -- exception(nullable): a capture saved before spellIDs were stamped carries none
        end
        return out
    end,
})

-- [reagent itemID] = { decor itemID, ... } over recipes.db (seed + capture): the item
-- tooltip's "Used in N decor recipes" line and the bag badge. A recipe the player's own
-- scan added or changed counts, as it does in Materials. Rebuilt only when recipes.db is.
local function _addReagentUsers(out, itemID, reagents)
    for reagentID in pairs(reagents) do
        local users = out[reagentID]
        if not users then users = {}; out[reagentID] = users end
        users[#users + 1] = itemID
    end
end

Selectors:Register("recipes.reagentUsers", {
    memoized = true,
    calls    = { "recipes.db" },
    fn = function(state, ctx)
        local out = {}
        for itemID, r in pairs(Selectors:Call("recipes.db", state, ctx)) do
            if r.reagents then _addReagentUsers(out, itemID, r.reagents) end  -- exception(nullable): a seed recipe listed without reagents
        end
        return out
    end,
})

-- One character's decor recipes, from the lists, into a set of crafted itemIDs.
local function _collectKnownDecor(char, spellToItem, into)
    for _, prof in pairs(char.professions) do
        for spellID in pairs(prof.knownRecipes) do
            local itemID = spellToItem[spellID]  -- exception(nullable): most known recipes are not decor
            if itemID then into[itemID] = true end
        end
    end
end

-- One alt's decor recipes into the alt set, and the alt ({ key, name, classFile }) onto each
-- recipe's list (a recipe two of its records list still names it once).
local function _collectAltDecor(charKey, char, spellToItem, alts, altChars)
    local own = {}
    _collectKnownDecor(char, spellToItem, own)
    local who = { key = charKey, name = char.name or charKey, classFile = char.classFile }   -- exception(nullable): a record with no name goes by its key
    for itemID in pairs(own) do
        alts[itemID] = true
        if not altChars[itemID] then altChars[itemID] = {} end   -- exception(nullable): the first alt found for this recipe
        table.insert(altChars[itemID], who)
    end
end

local function _byName(a, b) return a.name < b.name end

-- Who knows each decor recipe -- the one place "known" is decided. `mine` = the
-- logged-in character's lists (counted even when that character is hidden, as the
-- spellbook was); `alts` = every other non-hidden character's. Both are sets of crafted
-- itemIDs; `altChars` lists those alts per itemID ({ key, name, classFile }, by name) for
-- showing who. The lists in account.characters are the only store; ProfessionScanner keeps
-- the logged-in character's in line with the spellbook. It reads one field of each
-- roster record through Paths' "*" segment, so a reagent or essence snapshot (every
-- bag change) leaves the memo alone. Before SESSION_IDENTITY_SET the charKey is "" and
-- everyone non-hidden reads as an alt; the memo drops when identity lands.
Selectors:Register("recipes.knowledge", {
    memoized = true,
    reads    = { "account.characters.*.professions", "account.characters.*.hidden",
                 "account.characters.*.name", "account.characters.*.classFile",
                 "session.identity.charKey" },
    calls    = { "recipes.spellToItem" },
    fn = function(state, ctx)
        local spellToItem = Selectors:Call("recipes.spellToItem", state, ctx)
        local current = state.session.identity.charKey
        local mine, alts, altChars = {}, {}, {}
        for charKey, char in pairs(state.account.characters) do
            if charKey == current then
                _collectKnownDecor(char, spellToItem, mine)
            elseif not char.hidden then
                _collectAltDecor(charKey, char, spellToItem, alts, altChars)
            end
        end
        for _, list in pairs(altChars) do table.sort(list, _byName) end
        return { mine = mine, alts = alts, altChars = altChars }
    end,
})

-- The craft graph PowerCrafter walks (ADR-013 explicit-parameter): the shipped
-- ProfessionsDB closure (fallback) overlaid with runtime capture -- sub-recipe
-- records first, decor records last (capture wins; decor can't collide with a
-- sub but the order makes it deterministic). Captured records synthesize the
-- ProfessionsDB slot shape from their {id=qty} reagent map so VisitBasicSlots
-- reads both identically; the seed's name carries over when known (PowerCrafter
-- falls back to slot.name/itemID otherwise). Keyed by output itemID -- same as
-- ProfessionsDB, so queue recipeIDs (crafted-decor itemIDs) index directly.
-- Seed records decode on first lookup and stay in the graph: readers only ever
-- index it (a queued recipe and the reagents under it), and decoding all ~1,600
-- up front was most of a first Recipes visit (3.5 MB, 2026-10-20 profile).
local function _seedRecord(graph, itemID)
    local rec = HDG.StaticData.Professions:Get(itemID)  -- exception(nullable): gathered and vendor reagents have no producer
    if rec then rawset(graph, itemID, rec) end
    return rec
end
local SEED_GRAPH_META = { __index = _seedRecord }

-- What a captured record keeps of the one it replaces: an earlier overlay's
-- record, else the seed's header (no slots decoded).
local function _priorFields(graph, itemID)
    local prior = rawget(graph, itemID)  -- exception(nullable): only a sub-recipe capture lands first
    if prior then return prior.name, prior.categoryName, prior.outputQtyMin end
    return HDG.StaticData.Professions:GetHeader(itemID)
end

Selectors:Register("recipes.craftGraph", {
    reads    = { "account.recipeCapture", "account.subRecipeCapture",
                 "session.resolvers.staticData.tick" },  -- staticData.tick: ADR-003c facade contract
    memoized = true,
    fn = function(state)
        local graph = setmetatable({}, SEED_GRAPH_META)
        local function overlay(store)
            for itemID, rec in pairs(store) do
                -- Sort by itemID. rec.reagents is an {id=qty} MAP, and pairs() order is
                -- not deterministic under LuaJIT -- but this array replaces the seed's
                -- fixed-order slots, and GetRecipeShortage picks worstShortageItem with a
                -- strict `>`, so on a TIE whichever slot happened to be visited first won.
                -- Ties are the normal case for decor recipes (8/8/8/1), which made the
                -- "you're missing X" reagent flip between logins with no state change.
                local slots = {}
                for rid, qty in pairs(rec.reagents) do
                    slots[#slots + 1] = { type = "basic", qty = qty, itemID = rid }
                end
                table.sort(slots, function(a, b) return a.itemID < b.itemID end)
                -- All nil when the seed does not ship the captured recipe.
                local seedName, seedCategory, seedOutput = _priorFields(graph, itemID)
                graph[itemID] = {
                    itemID       = itemID,
                    recipeID     = rec.spellID,
                    profession   = rec.profession,
                    categoryName = rec.categoryName or seedCategory,
                    name         = seedName,
                    slots        = slots,
                    -- Per-craft yield PowerCrafter divides demand by. Capture first; the
                    -- seed's value when the record was scanned before the field existed.
                    outputQtyMin = rec.outputQtyMin or seedOutput,  -- exception(optional): sparse -- only multi-output recipes carry it
                }
            end
        end
        overlay(state.account.subRecipeCapture)
        overlay(state.account.recipeCapture)
        return graph
    end,
})

-- ---------- Filter state mirrors ---------------------------------------------
Selectors:DefinePath("recipes.searchQuery",      "session.ui.recipes.searchQuery")
Selectors:DefinePath("recipes.selectedRecipeID", "session.ui.recipes.selectedRecipeID")
-- Lumber auto-show toggle state (Warehouse title-bar checkbox). Drives whether
-- the lumber tracker pops automatically on harvest (LumberObserver reads it).
Selectors:Register("warehouse.autoShowLumber", {
    reads = {"account.lumber.config.autoShowOnHarvest"},
    fn = function(state) return state.account.lumber.config.autoShowOnHarvest == true end,
})

-- ============================================================================
-- ===== Warehouse view selectors ==========================================
-- ============================================================================

-- buildLumberRequiredMap: walk recipes.db (DecorDB reagents), accumulate lumber needed
-- across recipes whose produced decor isn't owned. Not cached (COLLECTION_ITEM_LEARNED
-- mutates ownedDecorIDs in-place, so pointer-equality cache misses real ownership
-- changes). Sub-ms in Lua; selector memo de-dupes within a dispatch cycle.

-- {[itemID]=true} set of lumber item IDs for slot filtering.
local function _buildLumberItemSet()
    local set = {}
    for _, l in ipairs(HDG.Constants.LUMBER_DATA) do
        if l.id then set[l.id] = true end
    end
    return set
end

-- Accumulate lumber requirements for one recipe into `out`.
local function _accumulateLumberFromRecipe(recipe, lumberSet, out)
    HDG.StaticData.Recipes:VisitReagents(recipe, function(slot)
        if slot.itemID and slot.qty and lumberSet[slot.itemID] then
            out[slot.itemID] = (out[slot.itemID] or 0) + slot.qty
        end
    end)
end

local function buildLumberRequiredMap(state)
    local owned     = state.account.collection.ownedDecorIDs
    local byItemID  = HDG.HousingCatalogObserver.byItemID
    local lumberSet = _buildLumberItemSet()
    local out       = {}
    local db = Selectors:Call("recipes.db", state)   -- seed <- runtime reagent override
    if type(db) ~= "table" then return out end
    for _, recipe in pairs(db) do
        if recipe.itemID then
            local obsRow  = byItemID[recipe.itemID]
            local decorID = obsRow and obsRow.decorID
            if decorID and not owned[decorID] then
                _accumulateLumberFromRecipe(recipe, lumberSet, out)
            end
        end
    end
    return out
end

-- Shared algorithm (warehouse "Need" + the Lumber Tracker denominator):
-- lumber required across recipes whose produced decor is NOT collected.
-- Registered so both surfaces call ONE implementation and can never drift
-- (owner call 2026-06-11: tracker showed the all-recipes sum, warehouse
-- showed uncollected-only -- 1438 vs 888 on Thalassian).
Selectors:Register("warehouse.lumberRequired", {
    reads = {
        "account.collection.ownedDecorIDs",
        "session.resolvers.catalog.tick",   -- recipe itemID -> decorID via HousingCatalogObserver.byItemID (warms async)
        "session.resolvers.staticData.tick",
    },
    calls = { "recipes.db" },
    fn = function(state)
        return buildLumberRequiredMap(state)
    end,
})

-- Expansion-display -> short-code ("TBC"/"TWW") to avoid crushing the recipe-name column.
expansionShort = function(display)
    return HDG.Expansion.GetShort(display) or display
end

-- ---------- Master list ------------------------------------------------------
-- recipes.allRecipes: flat list joined with known-state + decor-collection state.
-- ProfessionsDB read per ADR-003a carve-out.
Selectors:Register("recipes.allRecipes", {
    memoized = true,  -- perf: ~1050-row walk, read by every list
    calls = { "recipes.db", "recipes.knowledge" },
    reads = {
        "session.itemNames.names",  -- resolver-facade contract (sweep rule 4c)
        "account.collection.ownedDecorIDs",
        "session.resolvers.catalog.tick",
    },
    fn = function(state)
        -- recipes.db = runtime capture (source of truth) UNION the shipped seed (fallback), so
        -- new 12.1 recipes the seed doesn't carry still list. recipeID == produced itemID
        -- (emit r.itemID). expansion is a profession skill-line ("Classic Alchemy") -> normalize
        -- (nil for a not-yet-enriched captured recipe -> uncategorized); icon comes from the item.
        local db = Selectors:Call("recipes.db", state)
        if type(db) ~= "table" then return {} end
        -- isKnown = known by anyone on the account (recipes.knowledge: mine or an alt's).
        local knowledge   = Selectors:Call("recipes.knowledge", state)
        local mine, alts  = knowledge.mine, knowledge.alts
        local owned       = state.account.collection.ownedDecorIDs
        local byItemID    = HDG.HousingCatalogObserver.byItemID
        local out = {}
        for _, r in pairs(db) do
            if r.itemID then
                local obsRow  = byItemID[r.itemID]
                local decorID = obsRow and obsRow.decorID
                local exp     = HDG.Expansion.FromSkillLine(r.expansion)
                out[#out + 1] = {
                    recipeID         = r.itemID,
                    itemID           = r.itemID,
                    name             = _localName(r.itemID, r.name or ("recipe " .. r.itemID)),
                    profession       = r.profession or "",
                    expansion        = exp,
                    expansionShort   = expansionShort(exp),
                    icon             = HDG.ItemNameResolver:ResolveIcon(r.itemID),
                    isKnown          = (mine[r.itemID] or alts[r.itemID]) == true,
                    -- True when the produced decor is owned. Drives green-name treatment.
                    isDecorCollected = (decorID ~= nil) and owned[decorID] and true or false,
                }
            end
        end
        table.sort(out, function(a, b)
            if a.profession == b.profession then return a.name < b.name end
            return a.profession < b.profession
        end)
        return out
    end,
})

-- Decor-itemID set from HousingCatalogObserver (released items only).
-- Rebuilds on sweepGeneration.
Selectors:Register("recipes.decorItemSet", {
    reads    = {"session.resolvers.catalog.tick"},
    memoized = true,
    fn = function()
        local set = {}
        if not HDG.HousingCatalogObserver:IsReady() then return set end
        HDG.HousingCatalogObserver:IterateRows(function(itemID)
            set[itemID] = true
        end)
        return set
    end,
})

-- { [recipeID] = how many are queued }
Selectors:Register("recipes.queuedQtyMap", {
    reads = {"account.craft.queue"},
    fn = function(state)
        local map = {}
        for _, row in ipairs(state.account.craft.queue) do
            map[row.recipeID] = (map[row.recipeID] or 0) + (row.remaining or 0)  -- exception(boundary): queue row from SVars may lack remaining
        end
        return map
    end,
})

-- Scan Guild button label: progress while a harvest runs, else the localized idle text.
Selectors:Register("recipes.scanGuildLabel", {
    reads = { "session.recipeHarvest", "account.config.locale" },
    fn = function(state)
        local h = state.session.recipeHarvest
        if h.active then
            if h.total > 0 then return ("%d/%d %s"):format(h.done, h.total, h.name) end
            return HDG.Locale:Get("REC_SCAN_GUILD_WAIT")
        end
        return HDG.Locale:Get("REC_SCAN_GUILD")
    end,
})
