-- HDG.Selectors -- the Shopping List window as a trip: a box per vendor in the order to visit
-- them, then what to craft, then what no vendor sells, and what it all comes to.
--
--   shopping.hereVendor   the vendor whose window is open, as HDG's data knows it
--   shopping.trip         { stops = { ... }, craft, unsold }, everything priced
--   shopping.tripRows     the list: each box as rows, drawn by HDGR_Controller_ShoppingRows.lua
--   shopping.footInfo     the foot box: payments against the wallet, and its words
--   shopping.windowRows   the window's three heights
--
-- The open merchant's npcID is secret at some vendors, so nothing here asks for it: which
-- vendor it is comes from what it sells.

HDG = HDG or {}
local Selectors = HDG.Selectors
local C     = HDG.Constants
local T     = C.SHOP_TRIP
local MW    = HDG.MerchantWallet
local Words = HDG.ShoppingWords
local RM    = HDG.RecipeModels

local function _text(key) return HDG.Locale:Get(key) end
local function _paint(token, text) return HDG.Theme:ColorCode(token) .. text .. "|r" end

-- ===== The vendor you are at ==================================================

-- { [npcID] = how many of the open vendor's goods they sell }.
local function _sellersOf(byItemID)
    local counts = {}
    for itemID in pairs(byItemID) do
        local row = HDG.HousingCatalogObserver:GetRow(itemID)
        for _, v in ipairs(row and row.vendors or {}) do   -- exception(nullable): goods that are not decor, or a cold catalog
            if v.npcID then counts[v.npcID] = (counts[v.npcID] or 0) + 1 end   -- exception(false-positive): count accumulator
        end
    end
    return counts
end

-- The one selling most of it; of two alike (18 merchants stand in both neighborhoods), the one
-- nearer to the player. One on another continent is somebody else with the same goods.
local function _isBetter(a, b)
    if a.sells ~= b.sells then return a.sells > b.sells end
    if a.near ~= b.near then return a.near < b.near end
    return a.npcID < b.npcID
end
Selectors:Register("shopping.hereVendor", {
    memoized = true,
    reads = { "session.merchant.open", "session.merchant.byItemID", "session.zone.currentMapID",
              "session.resolvers.catalog.tick", "session.resolvers.staticData.tick" },
    fn = function(state)
        local merchant, map, best = state.session.merchant, state.session.zone.currentMapID, nil
        if not merchant.open then return nil end   -- exception(nullable): no vendor is open
        for npcID, sells in pairs(_sellersOf(merchant.byItemID)) do
            local rec = HDG.StaticData.VendorAugment:Get(npcID)
            local near = rec and HDG.ZoneNameResolver:Closeness(map, rec.mapID)
            local one = rec and { npcID = npcID, sells = sells, near = near, rec = rec }
            if one and (near < C.MAP_FAR or map == 0) and (not best or _isBetter(one, best)) then best = one end
        end
        return best and { npcID = best.npcID, rec = best.rec } or { npcID = nil, rec = nil }
    end,
})

-- ===== What things cost =======================================================
-- As the catalog's cost entries: { currencyID | itemID, amount, icon }, gold in whole gold.

-- What the open vendor asks, in that shape (HDG.MerchantWallet's holds gold in copper).
local COPPER_PER_GOLD = 10000
local COST_OF = {
    gold     = function(c) return { currencyID = C.CURRENCY_GOLD, amount = c.amount / COPPER_PER_GOLD } end,
    currency = function(c) return { currencyID = c.id, amount = c.amount, icon = c.icon } end,
    item     = function(c) return { itemID = c.id, amount = c.amount, icon = c.icon } end,
}
local function _costsAt(vendor, itemID, stock)
    local out = {}
    if stock then
        for i, c in ipairs(stock.costs) do out[i] = COST_OF[c.kind](c) end
        return out
    end
    local row = HDG.HousingCatalogObserver:GetRow(itemID)
    return row and HDG.VendorRank.CostAt(row, vendor) or out   -- exception(nullable): a cold catalog, or a price nobody has recorded
end

-- Adds `costs`, `qty` times over, to a sum: a list, with the place of each payment in `at`.
local function _addTo(sum, costs, qty)
    for _, e in ipairs(costs) do
        local key = HDG.Format.CostKey(e)
        if not sum.at[key] then
            sum[#sum + 1] = { currencyID = e.currencyID, itemID = e.itemID, icon = e.icon, amount = 0 }
            sum.at[key] = #sum
        end
        local line = sum[sum.at[key]]
        line.amount = line.amount + e.amount * qty
    end
end
local function _payOrder(a, b)
    local goldA, goldB = a.currencyID == C.CURRENCY_GOLD, b.currencyID == C.CURRENCY_GOLD
    if goldA ~= goldB then return goldA end
    if (a.itemID == nil) ~= (b.itemID == nil) then return a.itemID == nil end
    return (a.currencyID or a.itemID) < (b.currencyID or b.itemID)
end
local function _sumOf(items)
    local sum = { at = {} }
    for _, item in ipairs(items) do _addTo(sum, item.costs, item.qty) end
    sum.at = nil
    table.sort(sum, _payOrder)
    return sum
end

local function _costWords(costs, qty)
    local parts = {}
    for i, e in ipairs(costs) do parts[i] = HDG.Format.FormatCost(e.amount * qty, e) end
    return parts
end

-- ===== The boxes ==============================================================

-- "Dennia Silvertongue, Silvermoon City".
local function _whereWords(stop)
    if not stop.zone or stop.zone == "" then return stop.name end   -- exception(nullable): the catalog's "World Vendors" have no zone
    return stop.name .. ", " .. HDG.ZoneNameResolver:Localize(stop.zone)
end

-- An item as its row shows it. `stock`: its slot at the open vendor, whose word on whether it
-- can be bought beats ours.
local function _item(entry, stop, vendor, stock)
    local needs, achievementID, kind = Words.Needs({ itemID = entry.itemID, vendor = vendor })
    local isLocked = needs ~= nil
    if stock then isLocked = not MW.IsBuyable(stock) end
    return {
        itemID = entry.itemID, npcID = entry.npcID, qty = entry.qty, opens = entry.opens, saved = entry.saved,
        vendorID = stop.npcID, vendorName = _whereWords(stop),
        costs = _costsAt(vendor, entry.itemID, stock), isLocked = isLocked,
        needs = isLocked and (needs or _text("VSIDE_LOCKED")) or nil, needKind = isLocked and kind or nil,
        needsAchievementID = isLocked and achievementID or nil,
    }
end

local function _count(items, onlyLocked)
    local n = 0
    for _, item in ipairs(items) do
        if not onlyLocked or item.isLocked then n = n + item.qty end
    end
    return n
end

local function _newStop(key, npcID, vendor, near)
    return { key = key, npcID = npcID, name = vendor.name, zone = vendor.zone, near = near, items = {},
             canMap = HDG.VendorRank.HasLocation(vendor.mapID, vendor.x, vendor.y),
             note = Words.VendorNeeds(vendor) }
end

-- The box an entry goes in at its own vendor, or nil when none sells it.
local function _stopOf(x, entry)
    local vendor = entry.vendor or entry.availableFrom
    if not vendor then return nil end   -- exception(nullable): crafted, dropped or earned
    local npcID = entry.npcID or vendor.npcID   -- exception(nullable): one the catalog names and HDG has no record of
    local key = npcID and "v" .. npcID or "n" .. vendor.name
    if not x.byKey[key] then
        x.byKey[key] = _newStop(key, npcID, vendor, HDG.ZoneNameResolver:Closeness(x.map, vendor.mapID))
        x.stops[#x.stops + 1] = x.byKey[key]
    end
    return x.byKey[key], vendor
end

-- The box of the vendor you are at. It shows even with nothing in it: another list may.
local function _hereStop(here, side)
    local rec = here.rec
    if not rec then return { key = "here", name = _text("SHOP_THIS_VENDOR"), near = 0, items = {}, isHere = true } end   -- exception(nullable): a vendor HDG has no record of
    local vendor = { name = rec.name, zone = rec.zone, mapID = rec.mapID, x = rec.x, y = rec.y, faction = rec.faction,
                     note = rec.note, otherSide = HDG.VendorRank.OtherSide(rec.faction, side) }
    local stop = _newStop("here" .. here.npcID, here.npcID, vendor, 0)
    stop.isHere, stop.vendor = true, vendor
    return stop
end

local function _place(x, entry)
    local stock = x.stock[entry.itemID]
    if stock then   -- exception(nullable): the open vendor does not sell it, or none is open
        x.here.items[#x.here.items + 1] = _item(entry, x.here, x.here.vendor or {}, stock)   -- exception(nullable): a vendor HDG has no record of
        return
    end
    local stop, vendor = _stopOf(x, entry)
    if stop then stop.items[#stop.items + 1] = _item(entry, stop, vendor, nil)
    elseif entry.isTradeable then x.craft[#x.craft + 1] = entry
    else x.unsold[#x.unsold + 1] = entry end
end

-- The nearest first; in the same reach, zone by zone, the one with most to buy there first.
local function _sortStops(stops)
    local inZone = {}
    for _, s in ipairs(stops) do
        s.count = _count(s.items)
        inZone[s.zone or ""] = (inZone[s.zone or ""] or 0) + s.count   -- exception(nullable): the catalog's "World Vendors" have no zone
    end
    table.sort(stops, function(a, b)
        if a.near ~= b.near then return a.near < b.near end
        local za, zb = a.zone or "", b.zone or ""   -- exception(nullable): as above
        if za ~= zb then
            if inZone[za] ~= inZone[zb] then return inZone[za] > inZone[zb] end
            return za < zb
        end
        if a.count ~= b.count then return a.count > b.count end
        return a.name < b.name
    end)
end

-- ===== What to craft or buy at the Auction House ==============================

local function _maker(K, itemID)
    local row = HDG.HousingCatalogObserver:GetRow(itemID)
    local profession = row and row.recipe and row.recipe.profession   -- exception(nullable): housing dyes have no catalog row
    if not profession then return nil end
    local known = RM.KnownState(K, itemID)
    if known == "you" then return _text("SHOP_MAKE_YOU"):format(profession) end
    if known == "none" then return profession end
    return _text("SHOP_MAKE_ALT"):format(profession, K.altChars[itemID][1].name)
end
-- In copper. PriceSource falls back to what a vendor gives for an item, which nobody sells it at.
local function _auctionPrice(itemID)
    local price, source = HDG.PriceSource:GetItemPrice(itemID)
    if source == "Vendor" then return nil end
    return price
end
local function _craftItem(entry, K)
    return { itemID = entry.itemID, qty = entry.qty, opens = entry.opens, saved = entry.saved, isCraft = true,
             sub = _maker(K, entry.itemID), auction = _auctionPrice(entry.itemID) }
end

-- ===== What no vendor sells ===================================================

local function _origin(itemID)
    local row = HDG.HousingCatalogObserver:GetRow(itemID)
    local tag = row and row.sourceTags[1]
    if not tag then return nil, "" end   -- exception(nullable): the catalog is cold, or gives no source
    local from = row.drop or row.treasure or row.event
    local zone = from and from.zone or ""   -- exception(nullable): earned, not found somewhere
    if row.drop then return row.drop.source .. (zone ~= "" and ", " .. zone or ""), zone end
    local kind = C.SOURCE_KIND_BY_KEY[tag.kind].label
    if not tag.text or tag.text == kind then return kind, zone end   -- exception(nullable): some sources are only a kind
    return kind .. ": " .. tag.text, zone
end
local function _unsoldItems(entries)
    local out, inZone = {}, {}
    for i, entry in ipairs(entries) do
        local words, zone = _origin(entry.itemID)
        out[i] = { itemID = entry.itemID, npcID = entry.npcID, qty = entry.qty, opens = entry.opens, saved = entry.saved,
                   isUnsold = true, sub = words, zone = zone, place = i }
        inZone[zone] = (inZone[zone] or 0) + entry.qty   -- exception(false-positive): count accumulator
    end
    table.sort(out, function(a, b)
        if a.zone == b.zone then return a.place < b.place end
        if (a.zone == "") ~= (b.zone == "") then return b.zone == "" end
        if inZone[a.zone] ~= inZone[b.zone] then return inZone[a.zone] > inZone[b.zone] end
        return a.zone < b.zone
    end)
    return out
end

local NONE = {}
Selectors:Register("shopping.trip", {
    memoized = true,
    reads = { "session.merchant.open", "session.merchant.byItemID", "session.zone.currentMapID", "session.identity.factionGroup",
              "session.resolvers.catalog.tick", "session.resolvers.staticData.tick", "session.itemNames.names",
              -- What an item still needs. questLog too: a quest's flag can land after its turn-in, and
              -- leaving the log asks again.
              "session.resolvers.rep.tick", "session.resolvers.questStatus.tick", "session.resolvers.questLog.tick",
              "session.resolvers.achievementStatus.tick", "session.resolvers.questTitles.tick",
              "account.prices", "account.config.preferredPriceAddon", "session.resolvers.prices.tick", "account.config.locale" },
    calls = { "shopping.shownEntries", "shopping.hereVendor", "recipes.knowledge" },
    fn = function(state, ctx)
        local here = Selectors:Call("shopping.hereVendor", state, ctx)
        local x = { stops = {}, byKey = {}, craft = {}, unsold = {}, map = state.session.zone.currentMapID,
                    stock = here and state.session.merchant.byItemID or NONE,
                    here  = here and _hereStop(here, state.session.identity.factionGroup) }
        for _, entry in ipairs(Selectors:Call("shopping.shownEntries", state, ctx)) do _place(x, entry) end
        _sortStops(x.stops)
        local K = Selectors:Call("recipes.knowledge", state, ctx)
        for i, entry in ipairs(x.craft) do x.craft[i] = _craftItem(entry, K) end
        return { here = x.here, stops = x.stops, craft = x.craft, unsold = _unsoldItems(x.unsold) }
    end,
})

-- ===== Rows ===================================================================
-- { kind, id, box, ... }. The rows of one box follow each other; `isFirst` and `isLast` round
-- its corners, `isHere` lights its edge.

-- The other lists with something at this vendor.
Selectors:Register("shopping.otherListsHere", {
    calls = { "merchant.sidebarLists", "shopping.shownListId" },
    fn = function(state, ctx)
        local shown, out = Selectors:Call("shopping.shownListId", state, ctx), {}
        for _, list in ipairs(Selectors:Call("merchant.sidebarLists", state, ctx)) do
            if list.id ~= shown and list.here > 0 then out[#out + 1] = list end
        end
        return out
    end,
})

local WHY = { QUEST = "SHOP_WHY_QUEST", ACH = "SHOP_WHY_ACH", REP = "SHOP_WHY_REP" }
local function _leftOut(items)
    local n, one = 0, nil
    for _, item in ipairs(items) do
        if item.isLocked then n, one = n + item.qty, one or item end
    end
    if n == 0 then return "" end
    if n > 1 then return _text("MERCHANT_LOCKED_MANY"):format(n) end
    return _text(WHY[one.needKind] or "SHOP_WHY_OTHER"):format(HDG.UI.ItemName(one.itemID))   -- exception(nullable): the vendor refuses it and nothing we know of is in the way
end

-- In the colour of the words around it, a button's too, which grays: "1,050 <icon>".
function Words.Amount(e, amount)
    local text = MW.PlainAmount(e, amount)
    return e.kind == "gold" and text or text .. " " .. HDG.Format.IconMarkup(e.icon, 14)
end

-- "1,000 <icon>  500 <coin>": every part of a price, `qty` times.
function Words.Amounts(costs, qty)
    local parts = {}
    for i, e in ipairs(costs) do parts[i] = Words.Amount(e, e.amount * qty) end
    return table.concat(parts, "  ")
end

-- "100 Undercoin"; gold has its coin and needs no name.
local function _shortWords(e)
    local text = MW.PlainAmount(e, e.amount - e.have)
    return e.kind == "gold" and text or text .. " " .. MW.Name(e)
end

-- The button and what stands beside it.
local MOST_ON_BUTTON = 2   -- payments a button has room for
local function _buyRow(state, ctx, items)
    local buying = state.session.merchant.buying
    if buying then return { kind = "buy", buying = buying, note = "" } end
    local s = Selectors:Call("merchant.buyAllSummary", state, ctx)
    local row = { kind = "buy", text = _text("SHOP_BUY_ALL"), canBuy = s.totalQty > 0 and s.short == nil, note = _leftOut(items) }
    if s.totalQty == 0 then return row end
    local costs = {}
    for i, e in ipairs(s.spend) do costs[i] = Words.Amount(e, e.amount) end
    local isOnButton = #costs <= MOST_ON_BUTTON
    row.text = isOnButton and _text("SHOP_BUY_ALL_FOR"):format(s.totalQty, table.concat(costs, " + "))
        or _text("SHOP_BUY_ALL_COUNT"):format(s.totalQty)
    if s.short then
        row.note = _paint("diag.warn", _text("SHOP_SHORT"):format(_shortWords(s.short))) .. " " .. _text("SHOP_ONE_AT_A_TIME")
    elseif not isOnButton then
        row.note = table.concat(costs, "  ") .. (row.note ~= "" and "\n" .. row.note or "")
    end
    return row
end

local function _priceWords(item)
    if item.isUnsold then return "", nil end
    if item.isCraft then
        if not item.auction then return _text("SHOP_NONE_LISTED"), nil end
        return HDG.Format.FormatGold(item.auction * item.qty), item.qty > 1 and _text("SHOP_EACH"):format(HDG.Format.FormatGold(item.auction)) or nil
    end
    if #item.costs == 0 then return _text("SHOP_NO_PRICE"), nil end
    local total = table.concat(_costWords(item.costs, item.qty), "\n")
    if item.qty == 1 or #item.costs > 1 then return total, nil end
    return total, _text("SHOP_EACH"):format(HDG.Format.FormatAmount(item.costs[1].amount))
end
local function _itemRow(item)
    local price, each = _priceWords(item)
    local sub = item.needs or item.sub
    if item.saved and item.saved.collected and not sub then sub = _text("WISHLIST_COLLECTED") end   -- exception(nullable): only a Wishlist row is saved
    return { kind = "item", item = item, name = HDG.UI.ItemName(item.itemID), sub = sub, isNeed = item.needs ~= nil, price = price, each = each }
end

local function _pictureRow(items)
    local across = math.floor((T.ROW_WIDTH - T.PIC_LEFT - T.PIC_RIGHT + T.PIC_GAP) / (T.PIC_WIDTH + T.PIC_GAP))
    return { kind = "pictures", items = items, across = across, lines = math.ceil(#items / across) }
end

-- One box: its heading, `extras`, then its items as rows or, folded, as pictures.
local function _addBox(rows, box, head, extras, items, isOpen)
    local first = #rows + 1
    rows[first] = head
    for _, row in ipairs(extras) do rows[#rows + 1] = row end
    if isOpen then
        for _, item in ipairs(items) do rows[#rows + 1] = _itemRow(item) end
    elseif #items > 0 then
        rows[#rows + 1] = _pictureRow(items)
    end
    head.isOpen, head.isFirst, rows[#rows].isLast = isOpen, true, true
    for i = first, #rows do
        local row = rows[i]
        row.box, row.isHere = box, head.isHere
        row.id = row.item and ("%s:%d:%s"):format(box, row.item.itemID, tostring(row.item.npcID)) or box .. ":" .. row.kind
    end
    rows[#rows + 1] = { kind = "gap", id = box .. ":gap", box = box }
end

local PLACE = { [0] = "SHOP_YOUR_ZONE" }
local function _stopWords(stop)
    local place = stop.isHere and _text("SHOP_YOU_ARE_HERE") or PLACE[stop.near] and _text(PLACE[stop.near])
    if place then return _paint("semantic.success", place) end   -- exception(nullable): only where you are is said so
    return stop.zone and stop.zone ~= "" and HDG.ZoneNameResolver:Localize(stop.zone) or nil   -- exception(nullable): the catalog's "World Vendors" have no zone
end
local function _countWords(stop, listName, isWishlist)
    if #stop.items == 0 then return _text("SHOP_NOTHING_FROM"):format(listName) end
    local locked = _count(stop.items, true)
    if locked == 0 or stop.isHere or isWishlist then return Words.Items(stop.count) end   -- at the vendor, the words beside Buy all say it
    if locked == stop.count then return _paint("diag.warn", _text("SHOP_CANT_BUY_YET")) end
    return _paint("diag.warn", _text("SHOP_CAN_BUY"):format(stop.count - locked, stop.count))
end
local function _stopHead(stop, listName, isWishlist)
    local place, count = _stopWords(stop), _countWords(stop, listName, isWishlist)
    return {
        kind = "head", isHere = stop.isHere, name = stop.name, npcID = stop.npcID, zone = stop.zone, isVendor = stop.npcID ~= nil,
        canMap = stop.canMap, sub = place and place .. ", " .. count or count,
        sum = stop.isHere and {} or _costWords(_sumOf(stop.items), 1),
    }
end

local function _noteRow(note)
    local lines = HDG.TextMeasure:Lines("small", T.ROW_WIDTH - T.NOTE_SIDES, note)
    return { kind = "note", text = note, lines = lines }
end
local function _stopExtras(stop, state, ctx, isWishlist)
    local extras = {}
    if stop.note then extras[1] = _noteRow(stop.note) end   -- exception(nullable): most vendors need no advice
    if not stop.isHere then return extras end
    if not isWishlist and (#stop.items > 0 or state.session.merchant.buying) then extras[#extras + 1] = _buyRow(state, ctx, stop.items) end
    local lists = Selectors:Call("shopping.otherListsHere", state, ctx)
    if #lists > 0 then extras[#extras + 1] = { kind = "lists", lists = lists, lines = math.ceil(#lists / T.LISTS_ACROSS) } end
    return extras
end

-- Open unless the player said otherwise: the vendor you are at and nothing else; away from one,
-- your own zone's; on the Wishlist, all of them.
local function _opensItself(stop, hasHere, isWishlist)
    if hasHere then return stop.isHere == true end
    return isWishlist or stop.near == 0
end
local function _isOpen(expanded, key, default)
    if expanded[key] ~= nil then return expanded[key] end   -- exception(nullable): a box the player has not touched
    return default
end

-- "6 items, about 97,895 gold": what is priced, and a figure only when all of it is.
local function _auctionTotal(items)
    local copper, priced = 0, 0
    for _, item in ipairs(items) do
        if item.auction then copper, priced = copper + item.auction * item.qty, priced + item.qty end   -- exception(nullable): nobody is selling one
    end
    return copper, priced
end
local function _craftHead(items)
    local n = _count(items)
    local copper, priced = _auctionTotal(items)
    local sub = Words.Items(n)
    if priced == n then sub = _text("SHOP_ITEMS_ABOUT"):format(sub, HDG.Format.FormatGold(copper)) end
    return { kind = "head", name = _text("SHOP_CRAFT_HEAD"), sub = sub, isCraft = true, sum = {} }
end

local function _emptyRow(isWishlist)
    return { kind = "empty", id = "empty", box = "empty", isWishlist = isWishlist,
             heading = _text(isWishlist and "WISHLIST_EMPTY_HEAD" or "SHOP_EMPTY_HEAD"),
             text = _text(isWishlist and "WISHLIST_EMPTY" or "SHOP_EMPTY") }
end

local function _stopsInOrder(trip, others)
    local out = {}
    if trip.here and (#trip.here.items > 0 or #others > 0) then
        trip.here.count = _count(trip.here.items)
        out[1] = trip.here
    end
    for _, stop in ipairs(trip.stops) do out[#out + 1] = stop end
    return out
end

Selectors:Register("shopping.tripRows", {
    reads = { "session.ui.shoppingList.expanded", "session.merchant.buying", "session.itemNames.names",
              "session.resolvers.fonts.tick", "session.resolvers.staticData.tick",
              "account.config.locale", "account.config.scheme" },
    calls = { "shopping.trip", "shopping.showsWishlist", "shopping.otherListsHere", "shopping.activeListName", "merchant.buyAllSummary" },
    fn = function(state, ctx)
        local trip       = Selectors:Call("shopping.trip", state, ctx)
        local isWishlist = Selectors:Call("shopping.showsWishlist", state, ctx)
        local stops      = _stopsInOrder(trip, Selectors:Call("shopping.otherListsHere", state, ctx))
        local expanded, rows = state.session.ui.shoppingList.expanded, {}
        local listName = isWishlist and _text("WISHLIST_TITLE") or Selectors:Call("shopping.activeListName", state, ctx)
        local hasHere = stops[1] ~= nil and stops[1].isHere == true
        for _, stop in ipairs(stops) do
            _addBox(rows, stop.key, _stopHead(stop, listName, isWishlist), _stopExtras(stop, state, ctx, isWishlist), stop.items,
                _isOpen(expanded, stop.key, _opensItself(stop, hasHere, isWishlist)))
        end
        if #trip.craft > 0 then
            _addBox(rows, "craft", _craftHead(trip.craft), {}, trip.craft, _isOpen(expanded, "craft", isWishlist))
        end
        if #trip.unsold > 0 then
            local head = { kind = "head", name = _text("SHOP_NOT_SOLD"), sub = Words.Items(_count(trip.unsold)), sum = {} }
            _addBox(rows, "unsold", head, {}, trip.unsold, _isOpen(expanded, "unsold", isWishlist))
        end
        if #rows == 0 then rows[1] = _emptyRow(isWishlist) end
        return rows
    end,
})

-- ===== The foot box ===========================================================

local function _vendorItems(trip)
    local all, vendors = {}, 0
    for _, stop in ipairs(trip.stops) do
        vendors = vendors + 1
        for _, item in ipairs(stop.items) do all[#all + 1] = item end
    end
    local here = trip.here and trip.here.items or NONE   -- exception(nullable): only at a vendor
    for _, item in ipairs(here) do all[#all + 1] = item end
    return all, #here > 0 and vendors + 1 or vendors
end

Selectors:Register("shopping.tripTotals", {
    calls = { "shopping.trip" },
    fn = function(state, ctx)
        local trip = Selectors:Call("shopping.trip", state, ctx)
        local items, vendors = _vendorItems(trip)
        local unpriced = 0
        for _, item in ipairs(items) do
            if #item.costs == 0 then unpriced = unpriced + item.qty end
        end
        local copper, listed = _auctionTotal(trip.craft)
        local toCraft = _count(trip.craft)
        return { items = _count(items) + toCraft + _count(trip.unsold), vendors = vendors, pays = _sumOf(items),
                 unpriced = unpriced, toCraft = toCraft, listed = listed, auction = copper }
    end,
})

local function _craftWords(t)
    if t.listed == 0 then return _text("SHOP_PLUS_CRAFT"):format(t.toCraft) end
    local gold = HDG.Format.FormatGold(t.auction)
    if t.listed == t.toCraft then return _text("SHOP_PLUS_CRAFT_OR"):format(t.toCraft, gold) end
    return _text("SHOP_PLUS_CRAFT_SOME"):format(t.toCraft, t.listed, gold)
end
local function _footWords(t)
    local lines = {}
    if t.toCraft > 0 then lines[1] = _craftWords(t) end
    if t.unpriced > 0 then lines[#lines + 1] = _text(t.unpriced == 1 and "SHOP_UNPRICED_ONE" or "SHOP_UNPRICED"):format(t.unpriced) end
    return lines
end
-- What of the wallet a payment takes, in whole numbers.
local function _pay(e)
    local need, have = math.ceil(e.amount), math.floor(HDG.Wallet.Have(e))
    local short = need > have
    local file, atlas = HDG.Format.CostIcon(e)
    return { file = file, atlas = atlas, amount = BreakUpLargeNumbers(need), cost = e, isShort = short,
             have = _text(short and "SHOP_N_SHORT" or "SHOP_YOU_HAVE"):format(BreakUpLargeNumbers(short and need - have or have)) }
end

-- { pays = { { file or atlas, amount, have, isShort } }, lines = { text } }. Not memoized: the wallet is
-- read live, and its tick rests while every window that shows it is closed.
Selectors:Register("shopping.footInfo", {
    reads = { "session.resolvers.wallet.tick", "account.config.locale" },
    calls = { "shopping.tripTotals" },
    fn = function(state, ctx)
        local totals, pays = Selectors:Call("shopping.tripTotals", state, ctx), {}
        for i, e in ipairs(totals.pays) do pays[i] = _pay(e) end
        return { pays = pays, lines = _footWords(totals) }
    end,
})

Selectors:Register("shopping.footTitle", {
    reads = { "account.config.locale" }, calls = { "shopping.showsWishlist" },
    fn = function(state, ctx)
        return _text(Selectors:Call("shopping.showsWishlist", state, ctx) and "WISHLIST_TITLE" or "SHOP_WHOLE_LIST")
    end,
})
-- "94 items, 9 vendors".
Selectors:Register("shopping.footCount", {
    reads = { "account.config.locale" }, calls = { "shopping.tripTotals" },
    fn = function(state, ctx)
        local t = Selectors:Call("shopping.tripTotals", state, ctx)
        return t.vendors > 0 and Words.Items(t.items) .. ", " .. Words.Vendors(t.vendors) or Words.Items(t.items)
    end,
})

-- The vendors to put waypoints at: { mapID, x, y, name }, in the order of the list.
Selectors:Register("shopping.tripVendors", {
    reads = { "session.resolvers.staticData.tick" }, calls = { "shopping.trip" },
    fn = function(state, ctx)
        local trip, out = Selectors:Call("shopping.trip", state, ctx), {}
        for _, stop in ipairs(trip.stops) do
            if stop.canMap and stop.npcID then out[#out + 1] = HDG.StaticData.VendorAugment:Get(stop.npcID) end
        end
        return out
    end,
})
Selectors:Register("shopping.hasTripVendors", {
    calls = { "shopping.tripVendors" },
    fn = function(state, ctx) return #Selectors:Call("shopping.tripVendors", state, ctx) > 0 end,
})

-- The title bar, the list, the foot box: what the foot needs comes off the list.
local TITLE_BAR, TRACK_GAP = 28, 4
Selectors:Register("shopping.windowRows", {
    calls = { "shopping.listHeight", "shopping.footInfo" },
    fn = function(state, ctx)
        local info = Selectors:Call("shopping.footInfo", state, ctx)
        local foot = T.FOOT + math.ceil(#info.pays / T.PAYS_ACROSS) * T.PAY
        if #info.lines > 0 then foot = foot + (#info.pays > 0 and T.FOOT_RULE or 0) + #info.lines * T.FOOT_LINE end
        return { TITLE_BAR, Selectors:Call("shopping.listHeight", state, ctx) - foot - TRACK_GAP, foot }
    end,
})
