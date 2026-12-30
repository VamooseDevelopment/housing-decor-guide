-- HDG.ListArrivals
-- ============================================================================
-- Takes what was crafted, looted, won or bought at the Auction House off the active shopping
-- list as it reaches the bags (owner, 2026-12-30: "once items are purchased from the shopping
-- list, they should be removed"). What a vendor sells is HDG.MerchantObserver's to credit:
-- it knows of the purchase, and sees decor that goes straight to storage. It calls Credit on
-- every bag change and names the items it is crediting itself, so nothing comes off twice.
--
-- Bags only, on purpose. Decor storage is read late and whole after login, so a rise there can
-- be the storage loading and would empty a list; bags hold still. A bag rise counts by as much
-- as everything held grew, so taking a piece out of the bank is not an arrival (the lumber
-- tracker's rule, HDGR_LumberObserver.lua).

HDG = HDG or {}
HDG.ListArrivals = HDG.ListArrivals or {}
local LA = HDG.ListArrivals

LA._held = LA._held or nil   -- exception(false-positive): idempotent module-load init; nil until the first look, then itemID -> { bags, all }

local function _count(itemID)
    return { bags = HDG.BagObserver:GetBagCount(itemID), all = HDG.BagObserver:GetTotal(itemID) }
end

-- Starts watching what the list gained, stops watching what it lost.
function LA:WatchList()
    local account, held = HDG.Store:GetState().account, {}
    local list = account.vendorShoppingLists[account.activeShoppingListId]
    for _, entry in ipairs(list and list.items or {}) do   -- exception(nullable): no list is active
        held[entry.itemID] = held[entry.itemID] or self._held and self._held[entry.itemID] or _count(entry.itemID)
    end
    self._held = held
end

-- Both counts are read every time: the bank's moves on its own (it loads late, and another
-- character's deposits show in it), and a stale one would make a withdrawal look new.
local function _arrived(before, now)
    return math.max(0, math.min(now.bags - before.bags, now.all - before.all))
end

-- The bags changed. `bought` holds the items a vendor's sale is being credited for. The first
-- look after login only records what the bags hold.
function LA:Credit(bought)
    if not self._held then return self:WatchList() end
    local came = {}
    for itemID, before in pairs(self._held) do
        local now = _count(itemID)
        local qty = _arrived(before, now)
        self._held[itemID] = now
        if qty > 0 and not bought[itemID] then came[itemID] = qty end
    end
    for itemID, qty in pairs(came) do
        HDG.Store:Dispatch({ type = HDG.Constants.ACTIONS.SHOPPING_ITEM_PURCHASED, payload = { itemID = itemID, qty = qty } })
    end
end

local LIST_PATHS = { ["account.vendorShoppingLists"] = true, ["account.activeShoppingListId"] = true }
local function _changesList(paths)
    if type(paths) ~= "table" then return true end   -- exception(optional): a reset names no paths, it changes everything
    for _, path in ipairs(paths) do
        if LIST_PATHS[path] then return true end
    end
    return false
end

HDG.Modules:Declare({
    name = "ListArrivals",
    dependencies = { "BagObserver" },   -- counts come through it (ADR-011)
    onEnable = function(self)
        self._storeToken = HDG.Store:Subscribe(function(_, paths)
            if LA._held and _changesList(paths) then LA:WatchList() end
        end)
    end,
    onShutdown = function(self)
        HDG.Store:Unsubscribe(self._storeToken)
        self._storeToken = nil
    end,
})
