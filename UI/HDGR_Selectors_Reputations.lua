-- HDG.Selectors -- Reputations (Acquire > Reputations)
-- ============================================================================
-- Every reputation that gates a housing decor or a decor recipe: the reps grouped by
-- expansion on the left, the picked rep's standing, vendors and everything behind it,
-- grouped by the standing each needs, on the right (docs/mockups/reputations_lab.html,
-- layout B "By standing").
--
-- Where the gates come from:
--   decor    the catalog row's REP source tag (factionName, standing, factionID -- nil
--            when REP_FACTIONS has no row for the name -- and requiredCode)
--   recipes  HDGR_RecipeSourceAugment vendor sources carrying factionID + minRep
-- Codes are RepObserver's: 1-8 a standing, 9+ a renown level or friendship rank + 8.
-- A rep is keyed by factionID ("f:<id>"). A gate with no factionID is listed by its
-- name ("n:<name>") with no standing: there is no faction to ask the game about.
--
-- Two layers, so a rep gain never walks the catalog again:
--   reputations.index  STATIC: the reps, their vendors, their items in runs of one gate
--                      (catalog and static-data ticks only)
--   reputations.stats  DYNAMIC: per rep, where the player stands (RepObserver), what is
--                      collected or known, each item's state and the counts (rep tick,
--                      identity, the collection, recipe knowledge)
-- Everything the panels show is composed over those two, in new tables: nothing here
-- writes into the index.
--
-- Standing is never guessed. The game reports the size of the CURRENT level only, so
-- an exact "<n> rep to go" exists for the very next standing; a farther one reads
-- "Needs <standing>", and renown and friendship gates count levels or ranks. With no
-- progress (GetProgress nil, or a gate with no factionID) there is no bar and the
-- standing reads unknown. A standing gate (1-8) on a renown or friendship track
-- compares two scales -- the catalog gates the Tillers' friendships at "Friendly" --
-- so it reads "Can't check", never met or not.

HDG = HDG or {}
local Selectors = HDG.Selectors

local UI_PATH     = "session.ui.reputations"
local UNKNOWN_EXP = "?"      -- a rep none of whose vendors VendorAugment places in an expansion
local LEVEL_BASE  = 8        -- codes above it are a level or rank + 8; at or below, a standing
local SUB_JOIN    = " - "    -- an item's second line: its vendors, then its cost
local SIDE_NAME   = { A = "RS_SIDE_ALLIANCE", H = "RS_SIDE_HORDE" }
local GOT_KEY     = { decor = "REP_GOT_DECOR", recipe = "REP_GOT_RECIPES", mixed = "REP_GOT_MIXED" }
local SUMMARY_KEY = { decor = "REP_SUMMARY_DECOR", recipe = "REP_SUMMARY_RECIPES", mixed = "REP_SUMMARY_MIXED" }

local function L(key) return HDG.Locale:Get(key) end

-- ============================================================================
-- State mirrors
-- ============================================================================
-- (selected is not a plain mirror: reputations.selected resolves the key to its rep.)

for _, key in ipairs({ "preset", "searchQuery", "expFilter", "hideOther" }) do
    Selectors:DefinePath("reputations." .. key, UI_PATH .. "." .. key)
end

for _, p in ipairs(HDG.Constants.REP_PRESETS) do
    local value = p.value
    Selectors:Register("reputations.preset.active_" .. value, {
        calls = { "reputations.preset" },
        fn = function(state, ctx) return Selectors:Call("reputations.preset", state, ctx) == value end,
    })
end

-- ============================================================================
-- The static index
-- ============================================================================

local function _repKey(factionID, name)
    if factionID then return "f:" .. factionID end
    return "n:" .. name
end

-- A rep's record, made the first time a gate names it. Its side comes from
-- REP_FACTIONS, strictly: a factionID the table lacks is a row to add there, and errors
-- here. A gate with no factionID has no side, so no badge.
local function _newRep(factionID, name)
    return { key = _repKey(factionID, name), factionID = factionID, name = name,
             side = factionID and HDG.Constants.REP_FACTIONS[factionID].faction,
             items = {}, vendors = {}, nDecor = 0, nRecipe = 0 }
end

-- The walk's scratch: reps by key, and per rep its items and vendors by key, so a
-- recipe three vendors teach is one item naming three vendors.
local function _newAcc()
    return { list = {}, byKey = {}, items = {}, vendors = {}, links = {} }
end

local function _repIn(acc, factionID, name)
    local key = _repKey(factionID, name)
    local rep = acc.byKey[key]
    if rep then return rep end
    rep = _newRep(factionID, name)
    acc.byKey[key], acc.items[key], acc.vendors[key] = rep, {}, {}
    acc.list[#acc.list + 1] = rep
    return rep
end

-- An item behind a rep. A recipe a second vendor of the rep teaches is the same item,
-- gated as its first source is.
local function _addItem(acc, rep, item)
    local have = acc.items[rep.key][item.key]
    if have then return have end
    acc.items[rep.key][item.key] = item
    rep.items[#rep.items + 1] = item
    if item.kind == "decor" then rep.nDecor = rep.nDecor + 1 else rep.nRecipe = rep.nRecipe + 1 end
    return item
end

-- A vendor line: what Waypoint and Show on Map (mapID, x, y, name, side) and Shop by
-- Vendor (Mech.JumpToVendor(npcID, name, zone)) need, plus the expansion VendorAugment
-- gives it. Callers pass an npcID VendorAugment has.
local function _placedVendor(npcID, name, zone)
    local meta = HDG.StaticData.VendorAugment:Get(npcID)
    return { key = "v:" .. npcID, npcID = npcID, name = name, zone = zone,
             mapID = meta.mapID, x = meta.x, y = meta.y, side = meta.faction,
             canWaypoint = HDG.VendorRank.HasLocation(meta.mapID, meta.x, meta.y),
             expansion = HDG.Expansion.GetFull(meta.exp) }
end

-- A catalog vendor keeps the catalog's (client-language) name. With no npcID,
-- VendorAugment could not resolve it: listed by name, with nowhere to send the player.
local function _catalogVendor(v)
    if v.npcID then return _placedVendor(v.npcID, v.name, v.zone) end
    return { key = "v:" .. v.name .. "::" .. v.zone, name = v.name, zone = v.zone, canWaypoint = false }
end

-- A recipe vendor VendorAugment lacks keeps its npc number, as Shop by Vendor's does.
local function _recipeVendor(npcID)
    local meta = HDG.StaticData.VendorAugment:Get(npcID)
    if not meta then   -- exception(nullable): a vendor the augment lacks (RecipeSources:VendorAugmentGaps warns it after the scan)
        return { key = "v:" .. npcID, npcID = npcID, name = "NPC " .. npcID, zone = "", canWaypoint = false }
    end
    return _placedVendor(npcID, meta.name, meta.zone)
end

local function _linkVendor(acc, rep, item, vendor)
    local have = acc.vendors[rep.key][vendor.key]
    if not have then
        acc.vendors[rep.key][vendor.key] = vendor
        rep.vendors[#rep.vendors + 1] = vendor
        have = vendor
    end
    local link = rep.key .. "\31" .. item.key .. "\31" .. have.key
    if acc.links[link] then return end
    acc.links[link] = true
    item.vendorNames[#item.vendorNames + 1] = have.name
end

-- The row's REP source tag (a row carries one tag per kind; BuildRow stamps the list on
-- every row, UNKN when nothing else applies), or nil.
local function _repTag(row)
    for _, tag in ipairs(row.sourceTags) do
        if tag.kind == "REP" then return tag end
    end
    return nil
end

-- requiredCode 0 means the gate's standing text mapped to no code (a wording the
-- catalog observer's map lacks): the requirement is unknown, so nil -- never a 0
-- that reads as "none".
local function _decorItem(row, tag)
    local tex, atlas = HDG.Format.CoerceIconPair(row.iconTexture, row.iconAtlas)
    local code = tag.requiredCode
    if code == 0 then code = nil end
    return { key = "d:" .. row.itemID, kind = "decor", itemID = row.itemID, name = row.name,
             iconTexture = tex, iconAtlas = atlas, code = code, label = tag.standing, vendorNames = {} }
end

-- A tag naming neither a faction nor a factionID (the chip-only REP: an ItemAugment row
-- with a factionID and no factionName) has nothing to list it under, and errors on the
-- key. The shipped ItemAugment has none (2026-12-01: 11 rep rows, every one named).
local function _addDecor(acc, row)
    local tag = _repTag(row)
    if not tag then return end
    local rep = _repIn(acc, tag.factionID, tag.factionName)
    local item = _addItem(acc, rep, _decorItem(row, tag))
    for _, v in ipairs(row.vendors) do _linkVendor(acc, rep, item, _catalogVendor(v)) end
end

-- A recipe source carries a code, not the game's text: name the gate from it.
local function _codeLabel(factionID, code)
    if code <= LEVEL_BASE then return _G["FACTION_STANDING_LABEL" .. code] end
    local key = HDG.Constants.REP_FACTIONS[factionID].friendship and "REP_RANK_N" or "REP_RENOWN_N"
    return L(key):format(code - LEVEL_BASE)
end

-- A recipe's row shows the decor it teaches: its name and icon are the catalog row's.
local function _recipeItem(itemID, entry, src, row)
    local tex, atlas = HDG.Format.CoerceIconPair(row.iconTexture, row.iconAtlas)
    return { key = "r:" .. itemID, kind = "recipe", itemID = itemID, spellID = entry.spellID, name = row.name,
             iconTexture = tex, iconAtlas = atlas, profession = HDG.StaticData.Recipes:Get(itemID).profession,
             code = src.minRep, label = _codeLabel(src.factionID, src.minRep), source = src, vendorNames = {} }
end

local function _addRecipeSource(acc, itemID, entry, src)
    local row = HDG.HousingCatalogObserver.byItemID[itemID]
    if not row then return end   -- exception(nullable): a recipe whose decor the catalog does not list has no name or icon to show
    local rep = _repIn(acc, src.factionID, HDG.Constants.REP_FACTIONS[src.factionID].name)
    local item = _addItem(acc, rep, _recipeItem(itemID, entry, src, row))
    _linkVendor(acc, rep, item, _recipeVendor(src.npcID))
end

local function _addRecipes(acc)
    for itemID, entry in pairs(HDG.StaticData.RecipeSources:GetAll()) do
        for _, src in ipairs(entry.sources) do
            if src.kind == "vendor" and src.factionID then _addRecipeSource(acc, itemID, entry, src) end
        end
    end
end

-- Lowest gate first, an uncoded gate last; then by label (uncoded gates run by their
-- text), name, key.
local function _byGate(a, b)
    if a.code ~= b.code then
        if a.code == nil or b.code == nil then return b.code == nil end
        return a.code < b.code
    end
    if a.label ~= b.label then return a.label < b.label end
    if a.name ~= b.name then return a.name < b.name end
    return a.key < b.key
end

local function _byName(a, b)
    if a.name ~= b.name then return a.name < b.name end
    return a.key < b.key
end

-- The expansion most of the rep's vendors stand in; a tie goes to the newer one.
local function _repExpansion(rep)
    local count, best = {}, nil
    for _, v in ipairs(rep.vendors) do
        if v.expansion then count[v.expansion] = (count[v.expansion] or 0) + 1 end   -- exception(nullable): an unplaced vendor has no expansion; the first of its expansion starts the count
    end
    for exp, n in pairs(count) do
        local newer = best and n == count[best] and HDG.Expansion.GetIndex(exp) > HDG.Expansion.GetIndex(best)
        if best == nil or n > count[best] or newer then best = exp end
    end
    return best or UNKNOWN_EXP
end

-- What the search box matches: the rep's name, its vendors' names and zones, its items.
local function _searchText(rep)
    local parts = { rep.name }
    for _, v in ipairs(rep.vendors) do
        parts[#parts + 1] = v.name
        parts[#parts + 1] = v.zone
    end
    for _, item in ipairs(rep.items) do parts[#parts + 1] = item.name end
    return table.concat(parts, "\n"):lower()
end

-- The items in runs of one gate (they are sorted so): one tier per code, and one per
-- label where the code is unknown.
local function _tierKey(item)
    if item.code then return "t:c" .. item.code end
    return "t:l" .. item.label
end

local function _tiers(items)
    local out, cur = {}, nil
    for _, item in ipairs(items) do
        if not cur or cur.key ~= _tierKey(item) then
            cur = { key = _tierKey(item), code = item.code, label = item.label, items = {} }
            out[#out + 1] = cur
        end
        cur.items[#cur.items + 1] = item
    end
    return out
end

local function _noun(nDecor, nRecipe)
    if nRecipe == 0 then return "decor" end
    if nDecor == 0 then return "recipe" end
    return "mixed"
end

local function _finishRep(rep)
    table.sort(rep.items, _byGate)
    table.sort(rep.vendors, _byName)
    rep.expansion = _repExpansion(rep)
    rep.search = _searchText(rep)
    rep.tiers = _tiers(rep.items)
    rep.noun = _noun(rep.nDecor, rep.nRecipe)
end

-- { list = reps by name, byKey = { [key] = rep } }
--   rep  = { key, factionID?, name, side? ("A" / "H" / "N"; nil with no factionID),
--            expansion (display name or "?"), noun ("decor" / "recipe" / "mixed"),
--            nDecor, nRecipe, search, vendors, items, tiers }
--   item = { key ("d:" / "r:" .. itemID), kind, itemID, name, iconTexture, iconAtlas,
--            code? (nil: unknown), label, vendorNames, [spellID, profession, source] (recipe) }
--   tier = { key, code?, label, items }
-- Decor walk first, so a rep both kinds reach is named as the catalog names it.
Selectors:Register("reputations.index", {
    memoized = true,   -- the catalog walk: on a sweep and on each owned-count signal (both move catalog.tick), never on a rep gain
    reads = { "session.resolvers.catalog.tick", "session.resolvers.staticData.tick" },
    fn = function()
        if not HDG.HousingCatalogObserver:IsReady() then return { list = {}, byKey = {} } end
        local acc = _newAcc()
        for _, row in pairs(HDG.HousingCatalogObserver.byItemID) do _addDecor(acc, row) end
        _addRecipes(acc)
        for _, rep in ipairs(acc.list) do _finishRep(rep) end
        table.sort(acc.list, _byName)
        return { list = acc.list, byKey = acc.byKey }
    end,
})

-- ============================================================================
-- The dynamic layer: where the player stands, each item's state
-- ============================================================================

-- A gate against the player's progress: true met, false not yet, nil can't tell (no
-- progress, no level reported, an uncoded gate, or two scales -- see the header). The
-- top of any track meets every gate.
local function _verdict(prog, code)
    if prog == nil or code == nil then return nil end
    if prog.atTop then return true end
    if prog.code == nil or (code <= LEVEL_BASE) ~= (prog.type == "standard") then return nil end
    return prog.code >= code
end

-- Collected (decor) or known by any character (recipe), account-wide.
local function _isGot(item, env)
    if item.kind == "decor" then return env.collected(item.itemID) == true end
    return (env.knowledge.mine[item.itemID] or env.knowledge.alts[item.itemID]) == true
end

-- What the player has comes first, so a rep's got / total and its Done preset agree with
-- its rows (an other-faction rep's decor collected on an alt reads collected).
local function _itemState(item, st, env)
    if _isGot(item, env) then return "got" end
    if st.other then return "other" end
    local met = _verdict(st.prog, item.code)
    if met == nil then return "unknown" end
    return met and "buy" or "locked"
end

local function _tally(st, item, s)
    st.state[item.key] = s
    st.count[s] = st.count[s] + 1
    if s == "locked" and (st.next == nil or item.code < st.next.code) then
        st.next = { code = item.code, label = item.label, n = 0 }
    end
end

-- How many the next gate unlocks: its items not yet had.
local function _countNext(rep, st)
    if not st.next then return end
    for _, item in ipairs(rep.items) do
        if item.code == st.next.code and st.state[item.key] == "locked" then st.next.n = st.next.n + 1 end
    end
end

-- st = { prog (GetProgress, or nil), other, total, done, next? = { code, label, n },
--        count = { got, buy, locked, other, unknown }, state = { [item key] = one of those } }
local function _repStats(rep, env)
    local prog = rep.factionID and HDG.RepObserver:GetProgress(rep.factionID)   -- exception(nullable): a gate with no factionID has no faction to ask
    local st = { prog = prog, other = rep.side ~= nil and rep.side ~= "N" and rep.side ~= env.me,
                 total = #rep.items, state = {}, count = { got = 0, buy = 0, locked = 0, other = 0, unknown = 0 } }
    for _, item in ipairs(rep.items) do _tally(st, item, _itemState(item, st, env)) end
    _countNext(rep, st)
    st.done = st.count.got == st.total
    return st
end

Selectors:Register("reputations.stats", {
    memoized = true,
    reads = { "session.resolvers.rep.tick", "session.identity.factionGroup" },
    calls = { "reputations.index", "decor.isCollected", "recipes.knowledge" },
    fn = function(state, ctx)
        local env = { me = state.session.identity.factionGroup,
                      collected = Selectors:Call("decor.isCollected", state, ctx),
                      knowledge = Selectors:Call("recipes.knowledge", state, ctx) }
        local out = {}
        for _, rep in ipairs(Selectors:Call("reputations.index", state, ctx).list) do out[rep.key] = _repStats(rep, env) end
        return out
    end,
})

-- ============================================================================
-- Filters, presets and counts
-- ============================================================================

-- earn: a gate this character can still reach. An other-faction rep's items read
-- "other", never "locked", so it never counts here.
local PRESET_PASS = {
    all  = function() return true end,
    buy  = function(st) return st.count.buy > 0 end,
    earn = function(st) return st.count.locked > 0 end,
    done = function(st) return st.done end,
}

local function _query(ui) return ui.searchQuery:match("^%s*(.-)%s*$"):lower() end

local function _shown(rep, st, ui, q)
    return not (ui.hideOther and st.other)
        and (ui.expFilter == "all" or ui.expFilter == rep.expansion)
        and (q == "" or rep.search:find(q, 1, true) ~= nil)
end

-- The reps every filter but the preset lets through, and the stats.
local function _visible(state, ctx)
    local ui, stats, out = state.session.ui.reputations, Selectors:Call("reputations.stats", state, ctx), {}
    local q = _query(ui)
    for _, rep in ipairs(Selectors:Call("reputations.index", state, ctx).list) do
        if _shown(rep, stats[rep.key], ui, q) then out[#out + 1] = rep end
    end
    return out, stats
end

local function _passing(reps, stats, pass)
    local out = {}
    for _, rep in ipairs(reps) do
        if pass(stats[rep.key]) then out[#out + 1] = rep end
    end
    return out
end

Selectors:Register("reputations.filtered", {
    memoized = true,
    reads = { UI_PATH .. ".preset", UI_PATH .. ".searchQuery", UI_PATH .. ".expFilter", UI_PATH .. ".hideOther" },
    calls = { "reputations.index", "reputations.stats" },
    fn = function(state, ctx)
        local reps, stats = _visible(state, ctx)
        return _passing(reps, stats, PRESET_PASS[state.session.ui.reputations.preset])
    end,
})

-- Each preset's count under the other filters (the mockup's: a chip counts what it would list).
Selectors:Register("reputations.presetCounts", {
    memoized = true,
    reads = { UI_PATH .. ".searchQuery", UI_PATH .. ".expFilter", UI_PATH .. ".hideOther" },
    calls = { "reputations.index", "reputations.stats" },
    fn = function(state, ctx)
        local reps, stats = _visible(state, ctx)
        local counts = {}
        for value, pass in pairs(PRESET_PASS) do counts[value] = #_passing(reps, stats, pass) end
        return counts
    end,
})

-- The count in the accent colour, as the mockup's gold counts (a count is read, so never dim).
for _, p in ipairs(HDG.Constants.REP_PRESETS) do
    local value, key = p.value, p.key
    Selectors:Register("reputations.presetLabel_" .. value, {
        reads = { "account.config.scheme" },   -- the count's colour code
        calls = { "reputations.presetCounts" },
        fn = function(state, ctx)
            local n = Selectors:Call("reputations.presetCounts", state, ctx)[value]
            return L("DQ_CHIP_COUNT"):format(L(key), HDG.Theme:ColorCode("semantic.accent") .. n .. "|r")
        end,
    })
end

-- The list header: reps listed, of every rep.
Selectors:Register("reputations.countLabel", {
    calls = { "reputations.filtered", "reputations.index" },
    fn = function(state, ctx)
        return L("REP_COUNT"):format(#Selectors:Call("reputations.filtered", state, ctx),
                                     #Selectors:Call("reputations.index", state, ctx).list)
    end,
})

Selectors:Register("reputations.hasResults", {
    calls = { "reputations.filtered" },
    fn = function(state, ctx) return #Selectors:Call("reputations.filtered", state, ctx) > 0 end,
})
Selectors:Register("reputations.isBlank", {
    calls = { "reputations.hasResults" },
    fn = function(state, ctx) return not Selectors:Call("reputations.hasResults", state, ctx) end,
})
-- While the first catalog scan runs, the index is empty: the list is still loading,
-- not filtered to nothing (2026-12-01 review). The empty state then says so, and
-- offers no Reset: there is nothing to reset.
Selectors:Register("reputations.isLoading", {
    reads = { "session.resolvers.catalog.tick" },
    fn = function() return not HDG.HousingCatalogObserver:IsReady() end,
})
Selectors:Register("reputations.blankTitle", {
    calls = { "reputations.isLoading" },
    fn = function(state, ctx)
        return L(Selectors:Call("reputations.isLoading", state, ctx) and "DECOR_LOADING" or "REP_BLANK_TITLE")
    end,
})
-- Nothing listed because of the filters: the state that explains itself and offers Reset.
Selectors:Register("reputations.noMatch", {
    calls = { "reputations.isBlank", "reputations.isLoading" },
    fn = function(state, ctx)
        return Selectors:Call("reputations.isBlank", state, ctx) and not Selectors:Call("reputations.isLoading", state, ctx)
    end,
})

-- ============================================================================
-- The Expansion menu (one expansion at a time)
-- ============================================================================

local function _expLabel(exp) return exp == UNKNOWN_EXP and L("DQ_EXP_UNKNOWN") or exp end
local function _expColored(exp)
    return (HDG.Expansion.GetColorHex(exp) or "") .. _expLabel(exp) .. "|r"   -- exception(nullable): Unknown has no brand color
end

-- Newest first (the list's group order), Unknown last.
local function _expOrder()
    local out = {}
    for _, e in HDG.Expansion.Each() do table.insert(out, 1, e.display) end
    out[#out + 1] = UNKNOWN_EXP
    return out
end

-- [expansion] = reps in it, over every rep (the menu's counts, the mockup's).
Selectors:Register("reputations.expCounts", {
    memoized = true,
    calls = { "reputations.index" },
    fn = function(state, ctx)
        local counts = {}
        for _, rep in ipairs(Selectors:Call("reputations.index", state, ctx).list) do
            counts[rep.expansion] = (counts[rep.expansion] or 0) + 1   -- exception(nullable): the first rep of its expansion
        end
        return counts
    end,
})

-- Box rows read as one-of: their tick set (reputations.expTicks) holds the one value.
local function _expItem(value, text, n)
    return { kind = "checkbox", value = value, text = text, right = tostring(n) }
end

Selectors:Register("reputations.expMenuItems", {
    calls = { "reputations.expCounts", "reputations.index" },
    fn = function(state, ctx)
        local counts = Selectors:Call("reputations.expCounts", state, ctx)
        local out = { _expItem("all", L("RS_ALL_EXPANSIONS"), #Selectors:Call("reputations.index", state, ctx).list),
                      { kind = "divider" },
                      { kind = "title", text = L("RS_HEAD_EXP"), right = L("REP_HEAD_REPS") } }
        for _, exp in ipairs(_expOrder()) do
            if counts[exp] then out[#out + 1] = _expItem(exp, _expColored(exp), counts[exp]) end
        end
        return out
    end,
})

-- The filter dropdown's tick set, and its label: the one ticked row's text.
Selectors:Register("reputations.expTicks", {
    reads = { UI_PATH .. ".expFilter" },
    fn = function(state) return { [state.session.ui.reputations.expFilter] = true } end,
})

-- ============================================================================
-- Shared wording
-- ============================================================================

local function _onlyText(side) return L("DQ_ONLY"):format(L(SIDE_NAME[side])) end

-- The side badge, on a side-locked rep only.
local function _badge(rep)
    if rep.side == "A" or rep.side == "H" then return rep.side end
    return nil
end

-- Where the player stands is known: progress with a level the API reported.
local function _known(st) return st.prog ~= nil and st.prog.code ~= nil end

-- Percent through the current level, full at the top; nil with no level size to
-- measure (span 0 below the top). The only division here, and its divisor is checked.
local function _pct(prog)
    if prog.atTop then return 100 end
    if prog.span <= 0 then return nil end
    return math.floor(prog.into * 100 / prog.span)
end

local function _amount(n)
    if n <= 0 then return tostring(n) end   -- FormatAmount reads 0 as blank
    return HDG.Format.FormatAmount(n)
end

local function _plural(oneKey, manyKey, n) return L(n == 1 and oneKey or manyKey):format(n) end

-- How far a gate the player hasn't met is, on the track's own scale. Only the next
-- standing has an exact amount, and only while the game reports its size; a farther
-- one is named. The second return is true for the "Needs" form, which stands on its own.
local function _toGo(prog, code, label)
    if prog.type == "renown" then return _plural("REP_LEVEL_TO_GO", "REP_LEVELS_TO_GO", code - prog.code), false end
    if prog.type == "friendship" then return _plural("REP_RANK_TO_GO", "REP_RANKS_TO_GO", code - prog.code), false end
    if code == prog.code + 1 and prog.span > 0 then
        return L("REP_TO_GO_REP"):format(_amount(prog.span - prog.into)), false
    end
    return L("REP_NEEDS"):format(label), true
end

-- A gate that can't be checked: the standing itself is unknown, or it is known on
-- another scale (or the gate has no code).
local function _unknownText(st)
    if _known(st) then return L("REP_CANT_CHECK") end
    return L("REP_STANDING_UNKNOWN")
end

local function _nounCount(nDecor, nRecipe)
    local n = nDecor + nRecipe
    if nRecipe == 0 then return L("REP_N_DECOR"):format(n) end
    if nDecor == 0 then return _plural("REP_N_RECIPE", "REP_N_RECIPES", n) end
    return L("REP_N_MIXED"):format(n)
end

-- ============================================================================
-- The rep list: grouped by expansion, newest first
-- ============================================================================

-- A rep row is one line (owner, 2026-12-01): its count carries the state a second line
-- used to spell out. "buy": something to buy now; "done": everything had. Neither on
-- the other side's rep, which this character can do nothing about.
local function _countTone(st)
    if st.other then return nil end
    if st.count.buy > 0 then return "buy" end
    if st.done then return "done" end
    return nil
end

-- The row's middle. The other side's rep says whose it is, with no bar; a standing the
-- game won't give reads unknown, with no bar; else the bar and the standing, marked
-- once it tops its track.
local function _stampStanding(row, rep, st)
    if st.other then
        row.standingText, row.standingTone = _onlyText(rep.side), "other"
    elseif not _known(st) then
        row.standingText = L("REP_STANDING_UNKNOWN")
    else
        row.pct, row.standingText = _pct(st.prog), st.prog.label
        if st.prog.atTop then row.standingTone = "maxed" end
    end
end

local function _repRow(rep, st)
    local row = { kind = "rep", key = rep.key, factionID = rep.factionID, name = rep.name, badge = _badge(rep),
                  countText = L(GOT_KEY[rep.noun]):format(st.count.got, st.total), countTone = _countTone(st),
                  other = st.other }
    _stampStanding(row, rep, st)
    return row
end

-- Every heading takes the theme's accent (the row paints it), not its expansion's colour.
local function _headerRow(exp, n)
    return { kind = "header", key = "E:" .. exp, label = _expLabel(exp), countText = tostring(n) }
end

local function _appendGroup(out, exp, reps, stats)
    if not reps then return end   -- exception(nullable): no rep listed in this expansion
    out[#out + 1] = _headerRow(exp, #reps)
    for _, rep in ipairs(reps) do out[#out + 1] = _repRow(rep, stats[rep.key]) end
end

-- header = { kind = "header", key, label, countText }
-- rep    = { kind = "rep", key, factionID?, name, badge?, countText,
--            countTone? ("buy" something to buy now / "done" everything had),
--            pct?, standingText, standingTone? ("maxed" at the top of its track /
--            "other" the text says whose rep it is), other }
Selectors:Register("reputations.listRows", {
    memoized = true,
    calls = { "reputations.filtered", "reputations.stats" },
    fn = function(state, ctx)
        local stats, groups, out = Selectors:Call("reputations.stats", state, ctx), {}, {}
        for _, rep in ipairs(Selectors:Call("reputations.filtered", state, ctx)) do
            groups[rep.expansion] = groups[rep.expansion] or {}   -- exception(nullable): the first rep of its expansion
            table.insert(groups[rep.expansion], rep)
        end
        for _, exp in ipairs(_expOrder()) do _appendGroup(out, exp, groups[exp], stats) end
        return out
    end,
})

-- ============================================================================
-- The picked rep
-- ============================================================================
-- Nothing is picked when the tab opens (session.ui.reputations.selected starts nil):
-- the panel asks for a pick. The pick stays while the filters hide its row.

Selectors:Register("reputations.selected", {
    reads = { UI_PATH .. ".selected" },
    calls = { "reputations.index" },
    fn = function(state, ctx)
        local key = state.session.ui.reputations.selected
        if key == nil then return nil end
        return Selectors:Call("reputations.index", state, ctx).byKey[key]   -- exception(nullable): a rep the last sweep dropped
    end,
})

Selectors:Register("reputations.hasSelection", {
    calls = { "reputations.selected" },
    fn = function(state, ctx) return Selectors:Call("reputations.selected", state, ctx) ~= nil end,
})
Selectors:Register("reputations.noSelection", {
    calls = { "reputations.hasSelection" },
    fn = function(state, ctx) return not Selectors:Call("reputations.hasSelection", state, ctx) end,
})

Selectors:Register("reputations.detailTitle", {
    calls = { "reputations.selected" },
    fn = function(state, ctx)
        local rep = Selectors:Call("reputations.selected", state, ctx)
        if not rep then return L("REP_PICK_TITLE") end
        return rep.name
    end,
})

-- The header's badge: the side's letter in its brand colour (Palette, the same in every
-- scheme), or nil for a rep either side earns. The badge label shows only while it has one,
-- so a neutral rep never keeps the last rep's letter.
local SIDE_TOKEN = { A = "faction.Alliance", H = "faction.Horde" }
Selectors:Register("reputations.detailBadge", {
    calls = { "reputations.selected" },
    fn = function(state, ctx)
        local rep = Selectors:Call("reputations.selected", state, ctx)
        if not rep then return nil end
        local side = _badge(rep)
        if not side then return nil end
        return HDG.Palette:ColorCode(SIDE_TOKEN[side]) .. side .. "|r"
    end,
})

Selectors:Register("reputations.detailExpansion", {
    calls = { "reputations.selected" },
    fn = function(state, ctx)
        local rep = Selectors:Call("reputations.selected", state, ctx)
        if not rep then return "" end
        return _expColored(rep.expansion)
    end,
})

-- ----- The standing block -----

local function _otherBlock(rep)
    return { kind = "other", label = _onlyText(rep.side), line = L("REP_CANT_EARN"):format(rep.name),
             behindText = L("REP_BEHIND"):format(_nounCount(rep.nDecor, rep.nRecipe)) }
end

local function _goText(st)
    if not st.next then return nil end
    local phrase, needs = _toGo(st.prog, st.next.code, st.next.label)
    if needs then return phrase end
    return L("REP_GO_FOR"):format(phrase, st.next.label)
end

-- A standing the game reports is one its reputation bar can follow: watchID is the
-- faction "Show as Experience Bar" sets, watched whether the bar follows it now.
local function _liveBlock(rep, st)
    local p = st.prog
    local block = { kind = "live", label = p.label, pct = _pct(p), full = p.atTop, goText = _goText(st),
                    watchID = rep.factionID, watched = HDG.RepObserver:IsWatched(rep.factionID) }
    if block.pct and not p.atTop then block.valueText = L("REP_VALUE"):format(_amount(p.into), _amount(p.span)) end
    return block
end

local function _stampSummary(block, rep, st)
    block.gotText = L(SUMMARY_KEY[rep.noun]):format(st.count.got, st.total)
    if st.count.buy > 0 then block.buyText = L("REP_N_TO_BUY_NOW"):format(st.count.buy) end
    if st.done then block.doneText = L("REP_ALL_DONE") end
    if st.next then block.nextText = L("REP_NEXT_UNLOCKS"):format(st.next.label, st.next.n) end
end

-- nil with nothing picked, else one of
--   { kind = "other", label ("Horde only"), line, behindText }
--   { kind = "unknown", label ("Standing unknown") } + the summary
--   { kind = "live", label, pct?, full, valueText? ("into / span"), goText?,
--     watchID (the faction), watched (the game's bar follows it) } + the summary
-- summary: gotText, buyText?, doneText?, nextText? ("Next: <gate> unlocks N")
Selectors:Register("reputations.standing", {
    reads = { "session.resolvers.rep.tick" },   -- RepObserver:IsWatched, read live
    calls = { "reputations.selected", "reputations.stats" },
    fn = function(state, ctx)
        local rep = Selectors:Call("reputations.selected", state, ctx)
        if not rep then return nil end
        local st = Selectors:Call("reputations.stats", state, ctx)[rep.key]
        if st.other then return _otherBlock(rep) end
        local block = _known(st) and _liveBlock(rep, st) or { kind = "unknown", label = L("REP_STANDING_UNKNOWN") }
        _stampSummary(block, rep, st)
        return block
    end,
})

-- ----- Vendors -----

Selectors:Register("reputations.vendorsTitle", {
    calls = { "reputations.selected" },
    fn = function(state, ctx)
        local rep = Selectors:Call("reputations.selected", state, ctx)
        if not rep then return "" end
        return L(#rep.vendors > 1 and "REP_VENDORS" or "REP_VENDOR")
    end,
})

-- vendor = { kind = "vendor", key, npcID?, name, zone, mapID?, x?, y?, side?, canWaypoint }
Selectors:Register("reputations.vendorRows", {
    calls = { "reputations.selected" },
    fn = function(state, ctx)
        local rep, out = Selectors:Call("reputations.selected", state, ctx), {}
        if not rep then return out end
        for i, v in ipairs(rep.vendors) do
            out[i] = { kind = "vendor", key = v.key, npcID = v.npcID, name = v.name, zone = v.zone,
                       mapID = v.mapID, x = v.x, y = v.y, side = v.side, canWaypoint = v.canWaypoint }
        end
        return out
    end,
})

-- ----- Items, by the standing they need -----

-- Every payment option, as Shop by Vendor's item rows show them.
local function _costText(item)
    if item.kind == "recipe" then return HDG.Format.FormatRecipeCost(item.source) end
    local row = HDG.HousingCatalogObserver.byItemID[item.itemID]
    if #row.costVariants > 0 then return table.concat(row.costVariants, "  or  ") end
    return row.costLine
end

-- "<vendors> - <cost>"; the vendors only when the rep has more than one.
local function _subText(item, showVendors)
    local parts = {}
    if showVendors then parts[#parts + 1] = table.concat(item.vendorNames, ", ") end
    local cost = _costText(item)
    if cost ~= "" then parts[#parts + 1] = cost end
    if #parts == 0 then return nil end
    return table.concat(parts, SUB_JOIN)
end

-- The state mark's tip. Locked and can't-tell both say what the item needs.
local function _stateTip(item, s, rep)
    if s == "got" then return L(item.kind == "recipe" and "REP_TIP_KNOWN" or "REP_TIP_COLLECTED") end
    if s == "buy" then return L("REP_TIP_BUY") end
    if s == "other" then return _onlyText(rep.side) end
    return L("REP_NEEDS"):format(item.label)
end

local function _itemRow(rep, st, item, showVendors)
    local s = st.state[item.key]
    return { kind = "item", key = item.key, itemID = item.itemID, itemKind = item.kind, spellID = item.spellID,
             name = item.name, iconTexture = item.iconTexture, iconAtlas = item.iconAtlas,
             recipeTag = item.profession and L("REP_RECIPE_TAG"):format(item.profession),   -- recipes only
             subText = _subText(item, showVendors), state = s, stateTip = _stateTip(item, s, rep) }
end

local function _tierState(rep, st, tier)
    if st.other then return "other", _onlyText(rep.side) end
    local met = _verdict(st.prog, tier.code)
    if met == true then return "reached", L("REP_REACHED") end
    if met == false then return "away", (_toGo(st.prog, tier.code, tier.label)) end
    return "unknown", _unknownText(st)
end

local function _tierRow(rep, st, tier)
    local nDecor = 0
    for _, item in ipairs(tier.items) do
        if item.kind == "decor" then nDecor = nDecor + 1 end
    end
    local state, text = _tierState(rep, st, tier)
    return { kind = "tier", key = tier.key, label = tier.label, countText = _nounCount(nDecor, #tier.items - nDecor),
             state = state, stateText = text }
end

-- tier = { kind = "tier", key, label, countText, state ("reached" / "away" / "other" /
--          "unknown"), stateText }
-- item = { kind = "item", key, itemID, itemKind ("decor" / "recipe"), spellID?, name,
--          iconTexture?, iconAtlas?, recipeTag?, subText?, state ("got" / "buy" / "locked" /
--          "other" / "unknown"), stateTip }
Selectors:Register("reputations.itemRows", {
    reads = { "session.itemNames.names" },   -- cost lines name the item tokens they ask for
    calls = { "reputations.selected", "reputations.stats" },
    fn = function(state, ctx)
        local rep, out = Selectors:Call("reputations.selected", state, ctx), {}
        if not rep then return out end
        local st, showVendors = Selectors:Call("reputations.stats", state, ctx)[rep.key], #rep.vendors > 1
        for _, tier in ipairs(rep.tiers) do
            out[#out + 1] = _tierRow(rep, st, tier)
            for _, item in ipairs(tier.items) do out[#out + 1] = _itemRow(rep, st, item, showVendors) end
        end
        return out
    end,
})

-- ----- The detail list -----
-- The picked rep in one list, top to bottom: its standing block, the vendors heading and
-- its vendors, then the items by the standing they need. Empty with nothing picked.
-- standing   = { kind = "standing", key = "standing", block = <reputations.standing> }
-- vendorHead = { kind = "vendorHead", key = "vendors", label = <reputations.vendorsTitle> }
-- then reputations.vendorRows' rows and reputations.itemRows' rows, as they are.
local function _appendRows(out, rows)
    for _, r in ipairs(rows) do out[#out + 1] = r end
end

Selectors:Register("reputations.detailRows", {
    calls = { "reputations.standing", "reputations.vendorsTitle", "reputations.vendorRows", "reputations.itemRows" },
    fn = function(state, ctx)
        local block = Selectors:Call("reputations.standing", state, ctx)
        if not block then return {} end
        local out = {
            { kind = "standing", key = "standing", block = block },
            { kind = "vendorHead", key = "vendors", label = Selectors:Call("reputations.vendorsTitle", state, ctx) },
        }
        _appendRows(out, Selectors:Call("reputations.vendorRows", state, ctx))
        _appendRows(out, Selectors:Call("reputations.itemRows", state, ctx))
        return out
    end,
})
