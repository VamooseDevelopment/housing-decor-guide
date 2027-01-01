-- HDG.RepModels -- Reputations (Acquire > Reputations)
-- ============================================================================
-- Every reputation that gates a housing decor or a decor recipe, where the player stands
-- with each, and the words both of the screen's other selector files say it in. The list and
-- its filters are HDGR_Selectors_RepFilters.lua; the picked reputation's page is
-- HDGR_Selectors_RepPages.lua.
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
-- Everything the panels show is composed over those two: nothing writes into the index.
--
-- Standing is never guessed. The game reports the size of the CURRENT level only, so an
-- exact "<n> rep to go" exists for the very next standing; a farther one counts standings,
-- renown and friendship gates count levels or ranks. With no progress (GetProgress nil, or a
-- gate with no factionID) the standing reads unknown. A standing gate (1-8) on a renown or
-- friendship track compares two scales -- the catalog gates the Tillers' friendships at
-- "Friendly" -- so it reads "Can't check", never met or not.

HDG = HDG or {}
local Selectors = HDG.Selectors

HDG.RepModels = HDG.RepModels or {}
local M = HDG.RepModels
local UNKNOWN_EXP = HDG.RepFilters.UNKNOWN_EXP   -- a rep none of whose vendors VendorAugment places in an expansion
local LEVEL_BASE  = HDG.Constants.REP_LEVEL_BASE   -- codes above it are a level or rank; at or below, a standing

local function L(key) return HDG.Locale:Get(key) end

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
-- recipe three vendors teach is one item with three vendors.
local function _newAcc()
    return { list = {}, byKey = {}, items = {}, vendors = {} }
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
    for _, v in ipairs(item.vendors) do
        if v == have then return end
    end
    item.vendors[#item.vendors + 1] = have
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
             iconTexture = tex, iconAtlas = atlas, code = code, label = tag.standing, vendors = {} }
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
             code = src.minRep, label = _codeLabel(src.factionID, src.minRep), sourceAt = {}, vendors = {} }
end

local function _addRecipeSource(acc, itemID, entry, src)
    local row = HDG.HousingCatalogObserver.byItemID[itemID]
    if not row then return end   -- exception(nullable): a recipe whose decor the catalog does not list has no name or icon to show
    local rep = _repIn(acc, src.factionID, HDG.Constants.REP_FACTIONS[src.factionID].name)
    local item = _addItem(acc, rep, _recipeItem(itemID, entry, src, row))
    local vendor = _recipeVendor(src.npcID)
    item.sourceAt[vendor.key] = src   -- each asks a price of their own
    _linkVendor(acc, rep, item, vendor)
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

-- What the filters ask of it: the zones its vendors stand in, whether its gates are standings,
-- renown or friendship ranks, and what it sells ("decor", or the professions of its recipes).
local function _zones(rep)
    local out, seen = {}, { [""] = true }   -- a vendor nobody has placed names no zone
    for _, v in ipairs(rep.vendors) do
        if not seen[v.zone] then
            seen[v.zone] = true
            out[#out + 1] = v.zone
        end
    end
    table.sort(out)
    return out
end
local function _track(rep)
    if rep.factionID and HDG.Constants.REP_FACTIONS[rep.factionID].friendship then return "friend" end
    local code = rep.items[1].code   -- exception(nullable): a gate worded in a way no code maps to
    return code and code > LEVEL_BASE and "renown" or "standing"
end
local function _gives(rep)
    local out, seen = {}, {}
    for _, item in ipairs(rep.items) do
        local what = item.profession or HDG.RepFilters.DECOR   -- exception(optional): only a recipe has a profession
        if not seen[what] then
            seen[what] = true
            out[#out + 1] = what
        end
    end
    return out
end

-- What the search box matches: the rep's name, its vendors' names and zones, its items.
local function _searchText(rep)
    local parts = { rep.name }
    for _, v in ipairs(rep.vendors) do
        parts[#parts + 1] = v.name
        parts[#parts + 1] = v.zone
    end
    for _, item in ipairs(rep.items) do parts[#parts + 1] = item.name end
    return HDG.SearchText.Loose(table.concat(parts, "\n"))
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
    for _, item in ipairs(rep.items) do table.sort(item.vendors, _byName) end
    rep.zones, rep.track, rep.gives = _zones(rep), _track(rep), _gives(rep)
    rep.expansion = _repExpansion(rep)
    rep.search = _searchText(rep)
    rep.tiers = _tiers(rep.items)
    rep.noun = _noun(rep.nDecor, rep.nRecipe)
end

-- { list = reps by name, byKey = { [key] = rep } }
--   rep  = { key, factionID?, name, side? ("A" / "H" / "N"; nil with no factionID),
--            expansion (display name or "?"), noun ("decor" / "recipe" / "mixed"),
--            nDecor, nRecipe, search, vendors, items, tiers, zones, gives (lists of
--            names), track ("standing" / "renown" / "friend") }
--   item = { key ("d:" / "r:" .. itemID), kind, itemID, name, iconTexture, iconAtlas,
--            code? (nil: unknown), label, vendors (of rep.vendors),
--            [spellID, profession, sourceAt = { [vendor key] = its source }] (recipe) }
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

-- Collected (decor) or known by any character (recipe), account-wide.
local function _isGot(item, env)
    if item.kind == "decor" then return env.collected(item.itemID) == true end
    return (env.knowledge.mine[item.itemID] or env.knowledge.alts[item.itemID]) == true
end

-- What the player has comes first, so a rep's got / total agrees with its page (an other-faction rep's decor collected on an alt reads collected).
local function _itemState(item, st, env)
    if _isGot(item, env) then return "got" end
    if st.other then return "other" end
    local met = HDG.RepObserver.Meets(st.prog, item.code)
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

-- While the first catalog scan runs the index is empty: the list is still loading, not
-- filtered to nothing (2026-12-01 review).
Selectors:Register("reputations.isLoading", {
    reads = { "session.resolvers.catalog.tick" },
    fn = function() return not HDG.HousingCatalogObserver:IsReady() end,
})

-- ============================================================================
-- The words a standing is said in
-- ============================================================================

local SIDE_NAME = { A = "RS_SIDE_ALLIANCE", H = "RS_SIDE_HORDE" }

-- Said of a rep only one side earns; nil for the rest.
function M.SideName(rep) return SIDE_NAME[rep.side] and L(SIDE_NAME[rep.side]) end   -- exception(nullable): most reputations are anyone's
function M.OnlyText(rep) return L("DQ_ONLY"):format(M.SideName(rep)) end

function M.IsKnown(st) return st.prog ~= nil and st.prog.code ~= nil end

-- How far through the current level, 0 to 1, full at the top; 0 with no level size to
-- measure. The only division here, and its divisor is checked.
function M.Part(prog)
    if prog.atTop then return 1 end
    return prog.span > 0 and prog.into / prog.span or 0
end

function M.Amount(n)
    if n <= 0 then return tostring(n) end   -- FormatAmount reads 0 as blank
    return HDG.Format.FormatAmount(n)
end

-- A rank said as its number and its name: "Rank 3, Cordial".
function M.IsNamedRank(prog)
    return prog.type == "friendship" and prog.label ~= "" and not prog.label:find("%d")
end

-- Where the player stands: "Revered", "Renown 9", "Rank 3, Cordial". A rank the game names
-- by its own number ("Stage 3") is left at that.
function M.AtText(prog)
    if prog.type == "renown" then return L("REP_RENOWN_N"):format(prog.code - LEVEL_BASE) end
    if prog.type ~= "friendship" or prog.label:find("%d") then return prog.label end
    local rank = L("REP_RANK_N"):format(prog.code - LEVEL_BASE)
    return M.IsNamedRank(prog) and L("REP_AT_RANK"):format(rank, prog.label) or rank
end

local STEP = { renown = "LEVEL", friendship = "RANK", standard = "STANDING" }

-- How far a gate the player hasn't met is, on the track's own scale. Only the next standing
-- has an exact amount, and only while the game reports its size.
local function _repLeft(prog, code)
    if prog.type ~= "standard" or code ~= prog.code + 1 or prog.span <= 0 then return nil end
    return M.Amount(prog.span - prog.into)
end
function M.ToGo(prog, code)
    local left, n = _repLeft(prog, code), code - prog.code
    if left then return L("REP_TO_GO_REP"):format(left) end
    return L("REP_" .. STEP[prog.type] .. (n == 1 and "" or "S") .. "_TO_GO"):format(n)
end
-- "7,000 to Revered", "2 levels to Renown 11".
function M.ToNext(prog, next)
    local left, n = _repLeft(prog, next.code), next.code - prog.code
    if left then return L("REP_NEXT_REP"):format(left, next.label) end
    return L("REP_NEXT_" .. STEP[prog.type] .. (n == 1 and "" or "S")):format(n, next.label)
end

-- The one worth showing of a rep: the first to buy, else the first its next gate opens, else
-- the first.
function M.Face(rep, st)
    for _, item in ipairs(rep.items) do
        if st.state[item.key] == "buy" then return item end
    end
    for _, item in ipairs(rep.items) do
        if st.next and item.code == st.next.code and st.state[item.key] == "locked" then return item end   -- exception(nullable): nothing left to earn
    end
    return rep.items[1]
end
