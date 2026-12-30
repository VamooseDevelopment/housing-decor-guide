-- HDG.Selectors -- Shopping list (multi-list per-account).
--
-- Selector graph:
--   shopping.activeList          -> active list record or nil
--   shopping.showsWishlist       -> the window shows the Wishlist, not the active list
--   shopping.shownListId         -> what the window shows ("" / "Lnnn" / WISHLIST_ID)
--   shopping.activeListMenuItems -> the player's lists, by name
--   shopping.shownListMenuItems  -> the switcher's menu: the Wishlist, then the player's lists
--   shopping.attribution         -> { source, url, desc, date, author } from list.meta
--   shopping.metaText            -> the line under the switcher: where the list came from
--   shopping.activeListEntries   -> flat list enriched with vendor info
--   shopping.wishlistEntries     -> the same for the Wishlist
--   shopping.shownEntries        -> whichever the window shows
--
-- What the window draws from them (the boxes, the prices, the foot) is
-- UI/HDGR_Selectors_ShoppingTrip.lua's.
--
-- Vendor coords from VendorAugment:Get(npcID). All selectors strict-read.

HDG = HDG or {}
local Selectors = HDG.Selectors

-- Window visibility (account.ui.shoppingWidgetShown, flipped by SHOPPING_WIDGET_TOGGLE).
Selectors:Register("shopping.windowVisible", {
    reads = { "account.ui.shoppingWidgetShown" },
    fn = function(state)
        return state.account.ui.shoppingWidgetShown == true
    end,
})

-- Which housing neighborhood to prefer when BOTH sell the same decor, as a
-- faction key ("alliance"/"horde"), or nil for no preference.
--
-- "" is the stored "never picked a side", where this character's own faction is
-- the sensible opening position -- so a player who never opens the toggle still
-- gets sent to their own neighborhood. SessionIdentity is the ONLY source for
-- that faction ("A"/"H"/"N"); selectors are pure and must never reach for
-- UnitFactionGroup themselves.
--
-- "N" (a Pandaren who has not chosen) returns nil, and nil means "leave the
-- catalog's own order alone" rather than a guess at a neighborhood they have
-- no claim on yet.
Selectors:Register("shopping.neighborhood", {
    reads = { "account.ui.shoppingNeighborhood", "session.identity.factionGroup" },
    fn = function(state)
        local pick = state.account.ui.shoppingNeighborhood
        if pick ~= "" then return pick end
        local fg = state.session.identity.factionGroup
        if fg == "A" then return "alliance" end
        if fg == "H" then return "horde"    end
        return nil
    end,
})

-- Everything under the title bar, at the height the player dragged it to. A height kept from
-- before the window had its foot can be too short for it.
Selectors:Register("shopping.listHeight", {
    reads = { "account.ui.shoppingListHeight" },
    fn = function(state) return math.max(state.account.ui.shoppingListHeight, HDG.Constants.SHOP_TRIP.MIN_HEIGHT) end,
})

-- The word beside the toggle. The switch carries the choice in colour, which
-- is exactly what a colour-blind player cannot read -- so the side is also
-- named. account.config.locale is declared because this sits on the shopping
-- SATELLITE window, which RefreshMainWindow does not repaint on a locale swap.
Selectors:Register("shopping.neighborhoodLabel", {
    calls = { "shopping.neighborhood" },
    reads = { "account.config.locale" },
    fn = function(state, ctx)
        local faction = Selectors:Call("shopping.neighborhood", state, ctx)
        if faction == "alliance" then return HDG.Locale:Get("SHOP_NBHD_ALLIANCE") end
        if faction == "horde"    then return HDG.Locale:Get("SHOP_NBHD_HORDE")    end
        return HDG.Locale:Get("SHOP_NBHD_NONE")
    end,
})

-- Active list record or nil when no list active.
Selectors:Register("shopping.activeList", {
    reads = { "account.vendorShoppingLists", "account.activeShoppingListId" },
    fn = function(state)
        local id = state.account.activeShoppingListId
        if id == "" then return nil end
        return state.account.vendorShoppingLists[id]
    end,
})

-- { [itemID] = true }: the decor on the active list, from any vendor or none.
Selectors:Register("shopping.activeListItemIDs", {
    calls = { "shopping.activeList" },
    fn = function(state, ctx)
        local list, out = Selectors:Call("shopping.activeList", state, ctx), {}
        if not list then return out end   -- exception(nullable): the player has no list yet
        for _, entry in ipairs(list.items) do out[entry.itemID] = true end
        return out
    end,
})

-- The active list's name, for the words that say where "+ Shopping list" puts things.
Selectors:Register("shopping.activeListName", {
    reads = { "account.activeShoppingListId", "account.config.locale" },
    calls = { "shopping.activeListMenuItems" },
    fn = function(state, ctx)
        local id = state.account.activeShoppingListId
        for _, item in ipairs(Selectors:Call("shopping.activeListMenuItems", state, ctx)) do
            if item.value == id then return item.text end
        end
        return HDG.Locale:Get("SHOP_NO_LIST")   -- no list is active
    end,
})

-- ===== What the window shows: the Wishlist, or the active list ===============
-- Everything the window draws reads the shown* selectors; buying, the zone popup and
-- "+ Shopping list" read the active* ones, which never hold the Wishlist.

Selectors:Register("shopping.showsWishlist", {
    reads = { "account.ui.shoppingShowsWishlist" },
    fn = function(state) return state.account.ui.shoppingShowsWishlist end,
})

-- Bare primitive for the switcher's binding.current.
Selectors:Register("shopping.shownListId", {
    reads = { "account.activeShoppingListId" },
    calls = { "shopping.showsWishlist" },
    fn = function(state, ctx)
        if Selectors:Call("shopping.showsWishlist", state, ctx) then return HDG.Constants.WISHLIST_ID end
        return state.account.activeShoppingListId
    end,
})

-- The Wishlist is always there under its own name.
Selectors:Register("shopping.canRename", {
    calls = { "shopping.showsWishlist" },
    fn = function(state, ctx) return not Selectors:Call("shopping.showsWishlist", state, ctx) end,
})

-- Neither the Wishlist nor the only shopping list can go: with a list always left,
-- activeShoppingListId is never "" and "+ Shopping list" always has somewhere to add.
Selectors:Register("shopping.canDelete", {
    calls = { "shopping.showsWishlist", "shopping.hasMultipleLists" },
    fn = function(state, ctx)
        return not Selectors:Call("shopping.showsWishlist", state, ctx)
            and Selectors:Call("shopping.hasMultipleLists", state, ctx)
    end,
})

-- True when the account has >1 shopping list.
Selectors:Register("shopping.hasMultipleLists", {
    reads = { "account.vendorShoppingLists" },
    fn = function(state)
        local n = 0
        for _ in pairs(state.account.vendorShoppingLists) do
            n = n + 1
            if n > 1 then return true end
        end
        return false
    end,
})

-- A list made later has the longer or the greater id: "L9" before "L10".
local function _byNameThenAge(a, b)
    if a.name ~= b.name then return a.name < b.name end
    if #a.id ~= #b.id then return #a.id < #b.id end
    return a.id < b.id
end
-- Menu items for the list-switcher dropdown. Alphabetical by name; of two with one name the
-- later says so: "Void Collection (2)".
Selectors:Register("shopping.activeListMenuItems", {
    reads = { "account.vendorShoppingLists" },
    fn = function(state)
        local items = {}
        local sorted = {}
        for id, list in pairs(state.account.vendorShoppingLists) do
            sorted[#sorted + 1] = { id = id, name = list.name or "Unnamed" }
        end
        table.sort(sorted, _byNameThenAge)
        local seen = {}
        for _, entry in ipairs(sorted) do
            local nth = (seen[entry.name] or 0) + 1   -- exception(false-positive): count accumulator
            seen[entry.name] = nth
            items[#items + 1] = { text = nth > 1 and ("%s (%d)"):format(entry.name, nth) or entry.name, value = entry.id }
        end
        return items
    end,
})

-- What a list holds, its quantities added up: Buy all, the foot box and the menus count alike.
local function _quantity(list)
    local n = 0
    for _, entry in ipairs(list.items) do n = n + (entry.qty or 1) end   -- migration: legacy imports may omit qty
    return n
end

-- "17 here  94": at a vendor, how much of the list it sells comes first.
local function _listCount(total, here)
    if here == 0 then return tostring(total) end
    return HDG.Theme:ColorCode("semantic.success") .. HDG.Locale:Get("VSIDE_HERE"):format(here) .. "|r  " .. total
end

-- The switcher's menu: the Wishlist first, then the player's own lists, those with items at
-- the vendor you are at before the rest.
Selectors:Register("shopping.shownListMenuItems", {
    reads = { "account.wishlist", "account.vendorShoppingLists", "account.config.locale", "account.config.scheme" },
    calls = { "merchant.sidebarLists" },
    fn = function(state, ctx)
        local wishes = 0
        for _ in pairs(state.account.wishlist) do wishes = wishes + 1 end
        local out = {
            { text = HDG.Locale:Get("WISHLIST_TITLE"), value = HDG.Constants.WISHLIST_ID, right = tostring(wishes) },
            { kind = "divider" },
        }
        for _, list in ipairs(Selectors:Call("merchant.sidebarLists", state, ctx)) do
            out[#out + 1] = { text = list.name, value = list.id,
                              right = _listCount(_quantity(state.account.vendorShoppingLists[list.id]), list.here) }
        end
        return out
    end,
})

-- Attribution metadata from list.meta: source, url, desc, date, author.
-- Five fields from the HDG-interop format. Open button needs url specifically.
Selectors:Register("shopping.attribution", {
    calls = { "shopping.activeList" },
    fn = function(state, ctx)
        local list = Selectors:Call("shopping.activeList", state, ctx)
        if not list or not list.meta then
            return { source = nil, url = nil, desc = nil, date = nil, author = nil }
        end
        return {
            source = list.meta.source,
            url    = list.meta.url,
            desc   = list.meta.desc,
            date   = list.meta.date,
            author = list.meta.author,
        }
    end,
})

-- Copy link shows only for a list that came with an address.
Selectors:Register("shopping.hasUrl", {
    calls = { "shopping.attribution", "shopping.showsWishlist" },
    fn = function(state, ctx)
        if Selectors:Call("shopping.showsWishlist", state, ctx) then return false end
        local a = Selectors:Call("shopping.attribution", state, ctx)
        return type(a.url) == "string" and a.url ~= ""
    end,
})

-- "From Wowhead, 9 March 2026"; nothing for a list the player made.
local function _fromText(a)
    if not a.source or a.source == "" or a.source == "player" then return "" end
    local text = HDG.Locale:Get("SHOP_FROM"):format(a.source:sub(1, 1):upper() .. a.source:sub(2))
    local date = HDG.Format.LongDate(a.date)
    return date and text .. ", " .. date or text   -- exception(nullable): not every source dates its lists
end
Selectors:Register("shopping.metaText", {
    reads = { "account.config.locale" },
    calls = { "shopping.attribution", "shopping.showsWishlist" },
    fn = function(state, ctx)
        if Selectors:Call("shopping.showsWishlist", state, ctx) then return HDG.Locale:Get("WISHLIST_SAVED") end
        return _fromText(Selectors:Call("shopping.attribution", state, ctx))
    end,
})
Selectors:Register("shopping.addAllText", {
    reads = { "account.config.locale" },
    calls = { "shopping.activeListName" },
    fn = function(state, ctx)
        return HDG.Locale:Get("WISHLIST_ADD_ALL_TO"):format(Selectors:Call("shopping.activeListName", state, ctx))
    end,
})

-- Per-item enrichment with vendor name/zone/mapID/coords.
-- Wishlist entries (npcID nil) carry vendor = nil.
-- Icon resolved via ItemNameResolver:ResolveIcon (boundary); nil on cache miss
-- queues warm-up; session.itemNames.names bump re-fires this selector.
local function resolveIconID(itemID)
    return HDG.ItemNameResolver:ResolveIcon(itemID)
end

-- (gateFlagsForItem retired: replaced by HousingCatalogObserver._bakeSourceFlags.
--  Chip rendering reads row.sourceFlags via UI.UnlockChips(itemID).)

-- What a shopping list carries: catalog decor, plus the nine Housing Dyes a
-- blueprint's list needs (they have no catalog row). ADR-003a: byItemID is
-- module-internal, not a Blizzard API call. sweepGeneration == 0 (cold): pass all
-- through to avoid discarding decor pre-load.
local function _isShoppable(itemID, sweepGeneration)
    if sweepGeneration == 0 then return true end  -- cold: pass through until sweep
    return HDG.HousingCatalogObserver.byItemID[itemID] ~= nil
        or HDG.Constants.HOUSING_DYE_ITEM_IDS[itemID] == true
end

-- Display-time vendor resolution for wishlist items (no stored npcID): the live
-- catalog's first vendor + VendorAugment, mirroring FindFirstVendorForItem. Never
-- written to state -- this is a render hint so vendor-buyable wishlist items can
-- show "where to buy" without freezing a (possibly wrong / multi-vendor) npcID.
-- Returns a coords-bearing table, a name/zone-only table, or nil (drop/quest/ach
-- items with no vendor).
local function _resolveWishlistVendor(itemID, preferredMapID, side)
    local crow = HDG.HousingCatalogObserver:GetRow(itemID)
    local cv = HDG.VendorRank.Pick(crow, preferredMapID, side)
    if not cv then return nil end  -- exception(nullable): drops/quests/achievements have no vendor
    local npc = HDG.StaticData.VendorAugment:ResolveName(cv.name, cv.zone)
    local aug = npc and HDG.StaticData.VendorAugment:Get(npc)
    if aug and HDG.VendorRank.HasLocation(aug.mapID, aug.x, aug.y) then
        -- Coords resolved: mapID present == waypointable (consumers key on it).
        return { npcID = npc, name = aug.name, zone = aug.zone,
                 mapID = aug.mapID, x = aug.x, y = aug.y }
    end
    -- Augment missing / coordless: catalog name+zone only (no mapID -> no waypoint).
    local name = (aug and aug.name) or cv.name
    if name and name ~= "" then return { name = name, zone = (aug and aug.zone) or cv.zone } end
    return nil
end

-- Where clicking the item's row takes the player: its recipe on the Recipes tab
-- when it is crafted (which profession, what materials -- the question a crafted
-- item on the list raises), else its Decor entry. Crafted = the catalog row has
-- a recipe, the same test that puts it in the Crafting / Auction House section
-- (GetBindTypeForItem). "none" for what the catalog lacks (a housing dye, or
-- anything before the catalog loads): the row then has no plain click.
local function _opensTo(itemID)
    local row = HDG.HousingCatalogObserver:GetRow(itemID)
    if not row then return "none" end  -- exception(nullable): dyes and pre-load items have no catalog row
    if row.recipe then return "recipe" end
    return "decor"
end

-- One entry ({ itemID, npcID?, qty, addedAt }) with everything a row says about it. `where`:
-- { side, map }, the character's faction and the neighborhood they shop in.
local function _enrichEntry(entry, where)
    -- Vendor coords from VendorAugment; wishlist (no npcID) meta is nil.
    local meta = entry.npcID and HDG.StaticData.VendorAugment:Get(entry.npcID) or nil
    return {
        itemID      = entry.itemID,
        npcID       = entry.npcID,
        qty         = entry.qty or 1,   -- migration (legacy import tolerance)
        addedAt     = entry.addedAt,
        iconID      = resolveIconID(entry.itemID),
        -- VendorAugment row: name/zone/mapID/x/y/faction per npcID.
        -- nil when entry is wishlist (no npcID) or npcID not yet in augment.
        vendor = meta and {
            name    = meta.name,
            zone    = meta.zone,
            mapID   = meta.mapID,
            x       = meta.x,
            y       = meta.y,
            faction = meta.faction,
            note    = meta.note,   -- exception(nullable): a curated note, on some vendors only
            otherSide = HDG.VendorRank.OtherSide(meta.faction, where.side),
        } or nil,
        -- Wishlist (no npcID) render hint: where the catalog says it sells.
        availableFrom = (not entry.npcID) and _resolveWishlistVendor(entry.itemID, where.map, where.side) or nil,
        -- BoE = crafted (Professions) = the only AH-tradeable decor -> Auction House
        -- lane. Housing dyes never bind, and the AH is where they are bought.
        isTradeable = HDG.Constants.HOUSING_DYE_ITEM_IDS[entry.itemID] == true
            or HDG.HousingCatalogObserver:GetBindTypeForItem(entry.itemID) == "BoE",
        opens = _opensTo(entry.itemID),
    }
end

local function _where(state, ctx)
    local faction = Selectors:Call("shopping.neighborhood", state, ctx)
    return { side = state.session.identity.factionGroup,
             map  = faction and HDG.Constants.NEIGHBORHOOD_MAP_BY_FACTION[faction] or nil }   -- exception(nullable): no neighborhood preferred
end

Selectors:Register("shopping.activeListEntries", {
    reads = {"session.resolvers.staticData.tick",  "session.itemNames.names", "session.resolvers.catalog.tick",
             "session.identity.factionGroup" },
    calls = { "shopping.activeList", "shopping.neighborhood" },
    fn = function(state, ctx)
        local list = Selectors:Call("shopping.activeList", state, ctx)
        if not list then return {} end
        local sweep = state.session.resolvers.catalog.tick
        -- Only the wishlist hint needs the neighborhood. Entries that already carry an
        -- npcID render the vendor they were resolved to -- ShoppingController
        -- rewrites those on the store when the preference changes, so the
        -- grouping and this hint stay in step without resolving twice.
        local where, out = _where(state, ctx), {}
        for _, entry in ipairs(list.items) do
            -- Drop non-housing items (reagents, crafting mats) that may have
            -- been imported via Wowdb or pushed from the Recipes materials panel.
            -- The shopping list is decor and housing dyes; anything else is noise.
            -- Cold-start (sweep == 0): pass through until catalog loads.
            if _isShoppable(entry.itemID, sweep) then out[#out + 1] = _enrichEntry(entry, where) end
        end
        return out
    end,
})

-- The Wishlist's itemIDs, oldest first.
local function _wishedInOrder(wishlist)
    local ids = {}
    for itemID in pairs(wishlist) do ids[#ids + 1] = itemID end
    table.sort(ids, function(a, b)
        if wishlist[a] ~= wishlist[b] then return wishlist[a] < wishlist[b] end
        return a < b
    end)
    return ids
end

-- The Wishlist as entries: one of each, under the vendor the catalog names. `saved` marks a
-- Wishlist row: whether the player has the piece, and whether the active list does.
Selectors:Register("shopping.wishlistEntries", {
    reads = { "account.wishlist", "session.resolvers.staticData.tick", "session.itemNames.names",
              "session.resolvers.catalog.tick", "session.identity.factionGroup" },
    calls = { "shopping.neighborhood", "shopping.activeListItemIDs", "decor.isCollected" },
    fn = function(state, ctx)
        local where, wishlist = _where(state, ctx), state.account.wishlist
        local listed      = Selectors:Call("shopping.activeListItemIDs", state, ctx)
        local isCollected = Selectors:Call("decor.isCollected", state, ctx)
        local out = {}
        for _, itemID in ipairs(_wishedInOrder(wishlist)) do
            local vendor = HDG.VendorRank.Pick(HDG.HousingCatalogObserver:GetRow(itemID), where.map, where.side)
            local entry = _enrichEntry({ itemID = itemID, qty = 1, addedAt = wishlist[itemID],
                                         npcID = vendor and vendor.npcID or nil }, where)   -- exception(nullable): no vendor sells it
            entry.saved = { collected = isCollected(itemID), listed = listed[itemID] == true }
            out[#out + 1] = entry
        end
        return out
    end,
})

Selectors:Register("shopping.shownEntries", {
    calls = { "shopping.showsWishlist", "shopping.wishlistEntries", "shopping.activeListEntries" },
    fn = function(state, ctx)
        local wishlist = Selectors:Call("shopping.showsWishlist", state, ctx)
        return Selectors:Call(wishlist and "shopping.wishlistEntries" or "shopping.activeListEntries", state, ctx)
    end,
})

-- Whether Add all has anything to add.
Selectors:Register("shopping.canAddWishes", {
    calls = { "shopping.wishlistEntries" },
    fn = function(state, ctx)
        for _, entry in ipairs(Selectors:Call("shopping.wishlistEntries", state, ctx)) do
            if not entry.saved.listed then return true end
        end
        return false
    end,
})

local function _itemsText(n)   return n == 1 and HDG.Locale:Get("SHOP_ITEMS_ONE")   or HDG.Locale:Get("SHOP_ITEMS"):format(n) end
local function _vendorsText(n) return n == 1 and HDG.Locale:Get("SHOP_VENDORS_ONE") or HDG.Locale:Get("SHOP_VENDORS"):format(n) end

-- What a vendor still wants before it sells an item, in words, by source tag kind.
-- Whether it still wants it is Requirements' answer.
local NEED = {}

function NEED.REP(tag, _, at)
    if not at then return HDG.Locale:Get("SHOP_NEEDS"):format(tag.text) end  -- exception(nullable): a faction this character has not met
    return HDG.Locale:Get("SHOP_NEEDS_REP"):format(tag.text, at.label)
end

function NEED.QUEST(tag, questID)
    local one = type(questID) == "table" and questID[1] or questID   -- a side's variants are one quest under one name
    return HDG.Locale:Get("SHOP_NEEDS_QUEST"):format(HDG.QuestNameResolver:TitleOf(one, tag.text))
end

-- The achievement too: the row's line opens it.
function NEED.ACH(tag)
    return HDG.Locale:Get("SHOP_NEEDS_ACH"):format(tag.text), tag.achievementID
end

-- The first thing standing between the player and buying this item from its vendor, or
-- nil, the achievement when that is what it is, and the need's kind. With nothing of the player's own in the
-- way, the holiday or garrison building it waits for.
local function _needsText(item)
    local catRow = HDG.HousingCatalogObserver:GetRow(item.itemID)
    if not catRow then return nil end  -- exception(nullable): the catalog has not loaded yet
    local tag, at = HDG.Requirements.FirstNeed(catRow, item.vendor.mapID)
    if not tag then return HDG.DecorFormat:Condition(catRow) end   -- exception(nullable): nothing in the way
    local text, achievementID = NEED[tag.kind](tag, catRow.questID, at)
    return text, achievementID, tag.kind
end

-- What to know before travelling to a vendor: it belongs to the other side (nothing else
-- about it matters then), else its curated note ("Dragonflight Timewalking only").
local ONLY_SIDE = { A = "SHOP_VENDOR_ALLIANCE", H = "SHOP_VENDOR_HORDE" }
local function _vendorNeedsText(vendor)
    if vendor.otherSide then return HDG.Locale:Get(ONLY_SIDE[vendor.faction]) end
    return vendor.note
end

-- ===== Vendor buying (spec docs/HDGR_VENDOR_BUYING_SPEC.md s4) ===============
-- Join key = "itemID stocked at the OPEN merchant", NOT the list entry's stored
-- npcID, so an equivalent vendor selling the same decor still fulfils the list.
--
-- Any price the vendor charges is bought: gold, a currency, items taken as
-- payment, or a mix (Core/HDGR_MerchantWallet.lua). What stays out of Buy All is
-- what the vendor will not sell you yet (isPurchasable false -- reputation and
-- the like) and a slot whose price has not streamed in.
local W = HDG.MerchantWallet

-- The active list's entries this vendor sells, locked or not:
-- { { entry, stock, buyable }, ... } in list order.
Selectors:Register("merchant.stockedFromList", {
    reads = { "session.merchant.open", "session.merchant.byItemID" },
    calls = { "shopping.activeListEntries" },
    fn = function(state, ctx)
        local m = state.session.merchant
        if not m.open then return {} end
        local out = {}
        for _, e in ipairs(Selectors:Call("shopping.activeListEntries", state, ctx)) do
            local stock = m.byItemID[e.itemID]
            if stock then   -- exception(nullable): this vendor doesn't carry it
                out[#out + 1] = { entry = e, stock = stock, buyable = W.IsBuyable(stock) }
            end
        end
        return out
    end,
})

-- What Buy All buys. Field names ARE the BuyQueue:Enqueue contract ({ index,
-- itemID, qty, costs, name }) -- these rows go straight to Enqueue on accept.
-- npcID rides along to identify the source list entry.
Selectors:Register("merchant.purchasableFromList", {
    calls = { "merchant.stockedFromList" },
    fn = function(state, ctx)
        local out = {}
        for _, s in ipairs(Selectors:Call("merchant.stockedFromList", state, ctx)) do
            if s.buyable then
                out[#out + 1] = { itemID = s.entry.itemID, npcID = s.entry.npcID, name = s.stock.name,
                                  qty = s.entry.qty, index = s.stock.index, costs = s.stock.costs }
            end
        end
        return out
    end,
})

-- The whole run, priced against the wallet: what it spends of each payment
-- (spend: MerchantWallet.Assess entries), the first payment it cannot cover
-- (short, or nil), and how many list items here are left out as locked.
Selectors:Register("merchant.buyAllSummary", {
    reads = { "session.merchant.wallet" },
    calls = { "merchant.purchasableFromList", "merchant.stockedFromList" },
    fn = function(state, ctx)
        local rows = Selectors:Call("merchant.purchasableFromList", state, ctx)
        local qty = 0
        for _, r in ipairs(rows) do qty = qty + r.qty end
        local spend = W.Assess(W.Spend(rows), state.session.merchant.wallet)
        return { rowCount = #rows, totalQty = qty, spend = spend, short = W.FirstShort(spend),
                 lockedCount = #Selectors:Call("merchant.stockedFromList", state, ctx) - #rows }
    end,
})

-- ===== The lists at this vendor, and the sidebar beside it ===================
-- What the sidebar says is UI/HDGR_Selectors_VendorSidebar.lua's.

-- How much of a list this vendor sells, quantities added up as Buy All (N) adds them -- the
-- same items shopping.activeListEntries keeps (catalog decor and housing dyes), so the
-- active list's count and its item rows agree.
local function _countHere(list, byItemID, sweep)
    local n = 0
    for _, entry in ipairs(list.items) do
        if byItemID[entry.itemID] and _isShoppable(entry.itemID, sweep) then n = n + (entry.qty or 1) end   -- migration: legacy imports may omit qty
    end
    return n
end

-- Lists with items at this vendor on top (owner 2026-11-02: with many lists the
-- ones that matter here were scrolled out of sight), then the rest; each half
-- keeps the switcher's order.
local function _hereFirst(rows)
    local out = {}
    for _, r in ipairs(rows) do if r.here > 0 then out[#out + 1] = r end end
    for _, r in ipairs(rows) do if r.here == 0 then out[#out + 1] = r end end
    return out
end

-- Every list: { { id, name, here, active }, ... }, those with items here first.
Selectors:Register("merchant.sidebarLists", {
    reads = { "account.vendorShoppingLists", "account.activeShoppingListId", "session.merchant.open",
              "session.merchant.byItemID", "session.resolvers.catalog.tick" },
    calls = { "shopping.activeListMenuItems" },
    fn = function(state, ctx)
        local m = state.session.merchant
        local lists, active = state.account.vendorShoppingLists, state.account.activeShoppingListId
        local sweep = state.session.resolvers.catalog.tick
        local out = {}
        for _, item in ipairs(Selectors:Call("shopping.activeListMenuItems", state, ctx)) do
            out[#out + 1] = { id = item.value, name = item.text, active = item.value == active,
                              here = m.open and _countHere(lists[item.value], m.byItemID, sweep) or 0 }
        end
        return _hereFirst(out)
    end,
})

-- Shown at an open vendor that sells something on any list, unless the setting
-- is off or the X hid it for this visit. It steps aside for the Shopping List window,
-- which has the same vendor on top. Kept up while a run goes: the purchase
-- credit takes bought items off the list, and the last one landing would
-- otherwise pull the sidebar away from under its own progress bar. And after a whole
-- Buy All, to say what it bought.
Selectors:Register("merchant.sidebarShown", {
    reads = { "session.merchant.open", "session.merchant.sidebarDismissed", "session.merchant.buying",
              "session.merchant.bought", "account.config.merchantVendorSidebar" },
    calls = { "merchant.sidebarLists", "shopping.windowVisible" },
    fn = function(state, ctx)
        local m = state.session.merchant
        if not (m.open and state.account.config.merchantVendorSidebar) or m.sidebarDismissed then return false end
        if Selectors:Call("shopping.windowVisible", state, ctx) then return false end
        if m.buying or m.bought then return true end
        for _, list in ipairs(Selectors:Call("merchant.sidebarLists", state, ctx)) do
            if list.here > 0 then return true end
        end
        return false
    end,
})

-- What the boxes of the Shopping List and the vendor sidebar say of an item and of a vendor
-- (UI/HDGR_Selectors_ShoppingTrip.lua, UI/HDGR_Selectors_VendorSidebar.lua).
HDG.ShoppingWords = { Needs = _needsText, VendorNeeds = _vendorNeedsText, Items = _itemsText, Vendors = _vendorsText }
