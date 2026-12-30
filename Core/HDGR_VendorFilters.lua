-- HDG.VendorFilters -- what the Shop by Vendor filters ask and what a vendor answers
-- ============================================================================
-- A TICK is one value of one group, written "group:value", as on the Decor side
-- (HDG.DecorFilters) and the Pets one (HDG.PetFilters):
--
--   "zone:Dornogal"  "zone:*"         where the vendor stands; * = either neighborhood
--   "exp:Midnight"                    an expansion one of its goods is from
--   "side:A"                          whom it sells to: A, H, or N for both
--   "source:quest"                    a SOURCE_KINDS filterValue one of its goods has
--   "source:endeavor"                 sells something for Community Coupons
--   "source:recipes"                  sells a decor recipe
--   "rep:The Assembly of the Deeps"   a reputation one of its goods asks for
--   "price:currency:-1"  "price:open" what it takes for one of its goods (Format.CostKey),
--                                     or gold with nothing to unlock first
--
-- Any ticked value of a group passes it, and every group with a tick has to pass. Zone,
-- faction and reputation are the VENDOR's; source, expansion and price are its GOODS', and
-- one and the same good has to pass all three, so "Quest" and "Gold" find a vendor with a
-- quest decor for gold, not one with a quest decor and something else for gold. Uncollected
-- is a test of the goods too. Recipes stands apart: the vendor has to sell one, whatever
-- its goods are.
--
-- An ASK is what is asked, built by the selector acq.ask:
--   byGroup       { [group] = { [value] = true } }, without "source:recipes"
--   recipes       "source:recipes" is ticked
--   needle        the search in lower case, "" for none
--   uncollected   the tick
--   zones         { [zone] = true } where the player stands, or nil while that tick is off
--   isCollected, isHiddenPvp   fn(itemID)
--   hidesPvp      the Hide PvP decor setting
--   knowledge     recipes.knowledge
--
-- In Core, not beside the selectors: the reducers flip ticks through it.

HDG = HDG or {}
HDG.VendorFilters = HDG.VendorFilters or {}
local VF = HDG.VendorFilters
local C  = HDG.Constants

VF.RECIPES = "source:recipes"
VF.ANY_NEIGHBORHOOD = "*"

function VF.Tick(group, value) return group .. ":" .. value end

-- "group:value" -> group, value. A price's value holds a colon of its own.
function VF.Split(tick) return tick:match("^([^:]+):(.+)$") end

-- The ticks as an ask's byGroup and recipes.
function VF.ByGroup(ticks)
    local out = {}
    for tick in pairs(ticks) do
        if tick ~= VF.RECIPES then
            local group, value = VF.Split(tick)
            out[group] = out[group] or {}
            out[group][value] = true
        end
    end
    return out, ticks[VF.RECIPES] == true
end

-- ===== What one of its goods answers ==========================================

-- One vendor's price for a decor: its own block's when that block carries one, else the
-- decor's shown price.
local function _priceAt(row, v)
    for _, b in ipairs(row.vendors) do
        if b.name == v.name and b.zone == v.catalogZone and b.costEntries then return b.costEntries end   -- exception(nullable): priceless vendor block
    end
    return row.costEntries
end
VF.PriceAt = _priceAt

-- [group] = fn(row, v, out) -> n: the values the decor has in that group, written to
-- out[1..n]. The test and the counts beside a menu's rows both read this, so a count is
-- always what the tick would list. `out` is reused: a table per good per keystroke was
-- 140 KB a pass (2026-10-22).
local VALUES = {}

function VALUES.exp(row, _, out)
    if not row.expansion then return 0 end   -- exception(nullable): a decor tagged with no expansion
    local n = 0
    for _, name in ipairs(HDG.Expansion.Members(row.expansion)) do
        n = n + 1
        out[n] = HDG.Expansion.GetFull(name) or name   -- exception(nullable): a tag name EXPANSION_DATA does not know stands as written
    end
    return n
end

function VALUES.source(row, v, out)
    local n = 0
    for _, tag in ipairs(row.sourceTags) do
        local kind = C.SOURCE_KIND_BY_KEY[tag.kind]
        if kind.useInFilter then
            n = n + 1
            out[n] = kind.filterValue
        end
    end
    for _, e in ipairs(_priceAt(row, v)) do
        if e.currencyID == C.COUPON_CURRENCY_ID then
            n = n + 1
            out[n] = "endeavor"
        end
    end
    return n
end

function VALUES.price(row, v, out)
    local n = 0
    for _, e in ipairs(_priceAt(row, v)) do
        n = n + 1
        out[n] = HDG.Format.CostKey(e)
    end
    if HDG.Requirements.IsOpenForGold(row) then
        n = n + 1
        out[n] = "open"
    end
    return n
end

local GOODS = { "source", "exp", "price" }
local _buf = {}

local function _hasAny(group, row, v, wanted)
    for i = 1, VALUES[group](row, v, _buf) do
        if wanted[_buf[i]] then return true end
    end
    return false
end

-- Uncollected asks for a decor you lack -- or, with Recipes ticked, for a recipe you lack.
local function _wantsUncollectedGoods(ask) return ask.uncollected and not ask.recipes end

-- Is anything asked of the goods? `skip` leaves one group out.
function VF.AsksGoods(ask, skip)
    if _wantsUncollectedGoods(ask) then return true end
    for _, group in ipairs(GOODS) do
        if group ~= skip and ask.byGroup[group] then return true end
    end
    return false
end

-- Does this vendor's decor pass everything asked of the goods?
function VF.GoodFits(ask, v, itemID, skip)
    if ask.isHiddenPvp(itemID) then return false end
    if _wantsUncollectedGoods(ask) and ask.isCollected(itemID) then return false end
    local row = HDG.HousingCatalogObserver:GetRow(itemID)
    for _, group in ipairs(GOODS) do
        local wanted = ask.byGroup[group]
        if wanted and group ~= skip and not _hasAny(group, row, v, wanted) then return false end
    end
    return true
end

-- ===== What the vendor answers ================================================

-- byVendor is keyed by the catalog's zone (v.catalogZone); v.zone is the one shown, which
-- differs for some vendors. {} for a vendor of recipes only.
local NO_GOODS = {}
function VF.GoodsOf(v)
    local entry = HDG.HousingCatalogObserver:GetItemsByVendor(v.name, v.catalogZone)
    return entry and entry.items or NO_GOODS   -- exception(nullable): a recipe-only vendor has no byVendor entry
end

-- Does it sell a recipe the ask is after? The catalog knows a decor's reputation, not a
-- recipe's: that is on the vendor's own offer.
local function _sellsRecipe(ask, v, behindRep)
    local offers = HDG.StaticData.RecipeSources:GetByNpcID(v.npcID)
    if not offers then return false end   -- exception(nullable): most vendors sell no recipe
    local mine, alts = ask.knowledge.mine, ask.knowledge.alts
    for _, offer in ipairs(offers) do
        local isKnown = mine[offer.itemID] or alts[offer.itemID]
        if not (ask.uncollected and isKnown) and not (behindRep and not offer.source.factionID) then return true end
    end
    return false
end

-- Source: Reputation also finds a vendor by a RECIPE behind a reputation. A recipe has no
-- expansion or price here, so not while those are asked.
local function _repRecipeFits(ask, v)
    return not ask.byGroup.exp and not ask.byGroup.price and _sellsRecipe(ask, v, true)
end

local function _goodsPass(ask, v, skip)
    if not VF.AsksGoods(ask, skip) then return true end
    for _, itemID in ipairs(VF.GoodsOf(v)) do
        if VF.GoodFits(ask, v, itemID, skip) then return true end
    end
    local source = skip ~= "source" and ask.byGroup.source
    return source and source.reputation == true and _repRecipeFits(ask, v)
end

-- Its own values, as VALUES has the goods'.
local OWN = {}
function OWN.zone(v, out)
    if v.zone == "" then return 0 end   -- exception(boundary): the catalog can ship a vendor with no Zone: line
    out[1] = v.zone
    if not C.NEIGHBORHOOD_MAP_IDS[v.mapID or 0] then return 1 end   -- exception(nullable): a vendor VendorAugment lacks has no map
    out[2] = VF.ANY_NEIGHBORHOOD
    return 2
end
function OWN.side(v, out)
    out[1] = v.side
    return 1
end
function OWN.rep(v, out)
    local n = 0
    for rep in pairs(v.reps) do
        n = n + 1
        out[n] = rep
    end
    return n
end

local function _ownPass(ask, v, skip)
    for group, values in pairs(OWN) do
        local wanted = ask.byGroup[group]
        if wanted and group ~= skip then
            local hit = false
            for i = 1, values(v, _buf) do hit = hit or wanted[_buf[i]] == true end
            if not hit then return false end
        end
    end
    return true
end

local function _matchesSearch(v, needle)
    return needle == "" or v.name:lower():find(needle, 1, true) ~= nil or v.zone:lower():find(needle, 1, true) ~= nil
end

-- What Hide PvP decor keeps: a vendor with a recipe, or with one decor that isn't PvP.
local function _sellsMoreThanPvp(ask, v)
    if v.recipeCount > 0 then return true end
    for _, itemID in ipairs(VF.GoodsOf(v)) do
        if not ask.isHiddenPvp(itemID) then return true end
    end
    return false
end

-- Everything asked of the vendor but what its goods are. `skip` leaves one group out: a
-- menu's own counts are what each of its values would list, and its own ticks do not shrink
-- them. The Zone menu's leave out where the player stands as well, or it would only ever
-- offer that.
local function _vendorPass(ask, v, skip)
    if not _matchesSearch(v, ask.needle) then return false end
    if ask.zones and skip ~= "zone" and not ask.zones[v.zone] then return false end
    if ask.recipes and not _sellsRecipe(ask, v) then return false end
    if ask.hidesPvp and not _sellsMoreThanPvp(ask, v) then return false end
    return _ownPass(ask, v, skip)
end

-- Does the vendor pass?
function VF.Passes(ask, v, skip) return _vendorPass(ask, v, skip) and _goodsPass(ask, v, skip) end

-- ===== The counts beside a menu's rows ========================================

local function _addTo(seen, n)
    for i = 1, n do seen[_buf[i]] = true end
end

-- Every value of the group its goods, or the vendor itself, would be listed under, as a set.
local function _valuesUnder(ask, v, group, seen)
    if OWN[group] then return _addTo(seen, OWN[group](v, _buf)) end
    for _, itemID in ipairs(VF.GoodsOf(v)) do
        if VF.GoodFits(ask, v, itemID, group) then
            _addTo(seen, VALUES[group](HDG.HousingCatalogObserver:GetRow(itemID), v, _buf))
        end
    end
end

-- The same ask with Recipes ticked too: what that row would list.
local function _withRecipes(ask)
    local out = {}
    for k, value in pairs(ask) do out[k] = value end
    out.recipes = true
    return out
end

-- { [tick] = how many vendors it would list } for one group.
function VF.Counts(ask, vendors, group)
    local out, seen = {}, {}
    local withRecipes = group == "source" and _withRecipes(ask)
    local function add(tick) out[tick] = (out[tick] or 0) + 1 end   -- exception(nullable): the first vendor under it
    for _, v in ipairs(vendors) do
        if _vendorPass(ask, v, group) then
            wipe(seen)
            if _goodsPass(ask, v, group) then _valuesUnder(ask, v, group, seen) end
            -- Beside the goods: a recipe lists the vendor even when no decor of its fits.
            if group == "source" and _repRecipeFits(ask, v) then seen.reputation = true end
            for value in pairs(seen) do add(VF.Tick(group, value)) end
        end
        if withRecipes and v.recipeCount > 0 and VF.Passes(withRecipes, v) then add(VF.RECIPES) end
    end
    return out
end

-- ===== What the player reads ==================================================

local SIDE_LABEL = { A = "RS_SIDE_ALLIANCE", H = "RS_SIDE_HORDE", N = "ACQ_SIDE_BOTH" }
local OWN_SOURCES = { endeavor = "ACQ_SOURCE_ENDEAVOR", recipes = "ACQ_SOURCE_RECIPES" }

local LABEL = {
    exp  = function(value) return value end,
    rep  = function(value) return value end,
    side = function(value) return HDG.Locale:Get(SIDE_LABEL[value]) end,
}
function LABEL.zone(value)
    return value == VF.ANY_NEIGHBORHOOD and HDG.Locale:Get("ACQ_BOTH_NEIGHBORHOODS") or value
end
function LABEL.source(value)
    local own = OWN_SOURCES[value]
    return own and HDG.Locale:Get(own) or C.SOURCE_KIND_BY_FILTER[value].label
end
function LABEL.price(value) return HDG.DecorFilters.ValueLabel("price", value) end

function VF.Label(group, value) return LABEL[group](value) end

-- Where a value stands in its menu: these first, in this order, then by name.
local FIRST = { zone = { [VF.ANY_NEIGHBORHOOD] = 1 }, side = { A = 1, H = 2, N = 3 }, exp = {}, source = {}, rep = {},
                price = { open = 1, ["currency:" .. C.CURRENCY_GOLD] = 2 } }
for i, e in ipairs(C.EXPANSION_DATA) do FIRST.exp[e.display] = i end
for i, k in ipairs(C.SOURCE_KINDS) do FIRST.source[k.filterValue] = i end
FIRST.source.endeavor, FIRST.source.recipes = #C.SOURCE_KINDS + 1, #C.SOURCE_KINDS + 2

local function _byPlace(a, b)
    if a.first ~= b.first then return a.first < b.first end
    if a.label ~= b.label then return a.label < b.label end
    return a.tick < b.tick
end

-- A menu's { tick, value, label, first } rows, for every list's menus: every value with a count,
-- and any that is ticked. `place` says which values stand before the rest, which go by name.
function VF.ValuesOf(group, counts, ticks, labelOf, place)
    local out, listed = {}, {}
    local function add(tick)
        local g, value = VF.Split(tick)
        if g ~= group or listed[tick] then return end
        listed[tick] = true
        out[#out + 1] = { tick = tick, value = value, label = labelOf(value), first = place[value] or math.huge }   -- exception(nullable): most values stand by name
    end
    for tick in pairs(counts) do add(tick) end
    for tick in pairs(ticks) do add(tick) end
    table.sort(out, _byPlace)
    return out
end
function VF.MenuValues(group, counts, ticks)
    return VF.ValuesOf(group, counts, ticks, function(value) return VF.Label(group, value) end, FIRST[group])
end

-- How many are ticked: of one group, or of them all.
function VF.CountTicks(ticks, group)
    local n = 0
    for tick in pairs(ticks) do
        if not group or (VF.Split(tick)) == group then n = n + 1 end
    end
    return n
end

-- ===== Reducer helpers =======================================================

function VF.Toggle(ticks, tick) ticks[tick] = not ticks[tick] or nil end

function VF.ClearGroup(ticks, group)
    for tick in pairs(ticks) do
        if (VF.Split(tick)) == group then ticks[tick] = nil end
    end
end
