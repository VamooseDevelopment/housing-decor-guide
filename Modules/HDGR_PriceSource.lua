-- HDG.PriceSource
-- ============================================================================
-- Price-source facade. Wraps TSM_API / Auctionator.API.v1 / a direct AH
-- browse scan / vendor-sell prices from HDGR_ReagentsDB.
--
-- Source priority (when state.account.config.preferredPriceAddon == nil):
--   1. TSM            (DBMinBuyout, the lowest buyout on the realm)
--   2. Auctionator    (Auctionator.API.v1.GetAuctionPriceByItemID)
--   3. Direct cache   (C_AuctionHouse browse scan into account.prices.directCache)
--   4. Vendor         (HDGR_ReagentsDB "Vendor:N" entries)
--
-- A pinned source ("TSM" / "Auctionator" / "Direct") is the only one tried before Vendor,
-- the final fallback; pinned to an addon that is no longer there, prices go by the order above.
--
-- All cache mutations flow through Store actions (PRICES_DIRECT_SCAN_*);
-- writes go via Dispatch -> reducer so persistence middleware marks the
-- bucket dirty and SavedVariables write follows.

HDG.Log:RegisterTags({ prices_scan = { user = true, level = "warn", duration = 6 } })

HDG = HDG or {}
HDG.PriceSource = HDG.PriceSource or {}
local P = HDG.PriceSource

-- Lazy-built vendor price cache from HDGR_ReagentsDB.
-- A reagent source of "Vendor:1500" yields a vendor copper price.
local _vendorPriceCache

local function buildVendorPriceCache()
    if _vendorPriceCache then return _vendorPriceCache end
    _vendorPriceCache = {}
    local Reagents = HDG.StaticData.Reagents
    for itemID in pairs(Reagents:GetAll()) do
        local copper = Reagents:Get(itemID):match("^Vendor:(%d+)$")
        if copper then
            _vendorPriceCache[itemID] = tonumber(copper)
        end
    end
    return _vendorPriceCache
end

local function getVendorPrice(itemID)
    return buildVendorPriceCache()[itemID]
end

-- Mock-TSM: debug toggle (/hdgr mocktsm or Advanced settings checkbox).
-- Makes IsTSMAvailable()=true and every TSM lookup return a flat 100g so
-- the TSM code path can be exercised without TSM installed. Config-backed
-- (account.config.mockTSM) -- single source of truth for both surfaces.
function P:IsMockTSM()
    return HDG.Store:GetState().account.config.mockTSM == true
end

-- Flat copper price returned for every TSM lookup while Mock TSM is on.
local MOCK_TSM_COPPER = 100 * 100 * 100   -- 100g

-- Source detectors. Call into globals; return false before detected addons load.
function P:IsTSMAvailable()
    if self:IsMockTSM() then return true end
    return _G.TSM_API and _G.TSM_API.GetCustomPriceValue and true or false
end

function P:IsAuctionatorAvailable()
    return _G.Auctionator and _G.Auctionator.API
       and _G.Auctionator.API.v1
       and _G.Auctionator.API.v1.GetAuctionPriceByItemID and true or false
end

-- The source the player picked, while it is still there; nil = Auto.
function P:PinnedSource()
    local picked = HDG.Store:GetState().account.config.preferredPriceAddon
    if picked == "TSM" and not self:IsTSMAvailable() then return nil end
    if picked == "Auctionator" and not self:IsAuctionatorAvailable() then return nil end
    return picked
end

-- ===== Per-source price lookups ============================================

-- One of TSM's own figures for an item. With Mock TSM on, a flat 100g for every key.
local function getTSMByKey(itemID, key)
    if not (itemID and P:IsTSMAvailable()) then return nil end
    if P:IsMockTSM() then return MOCK_TSM_COPPER end
    local price = _G.TSM_API.GetCustomPriceValue(key, "i:" .. tostring(itemID))
    if type(price) == "number" and price > 0 then return price end
    return nil
end
local function getTSMPrice(itemID) return getTSMByKey(itemID, "DBMinBuyout") end

local function getAuctionatorPrice(itemID)
    if not P:IsAuctionatorAvailable() then return nil end
    local price = _G.Auctionator.API.v1.GetAuctionPriceByItemID("HDG", itemID)
    if type(price) == "number" and price > 0 then return price end
    return nil
end

local function getDirectPrice(itemID)
    local state = HDG.Store:GetState()
    local p = state.account.prices.directCache[itemID]
    if type(p) == "number" and p > 0 then return p end
    return nil
end

-- ===== Public API ===========================================================
-- GetItemPrice(itemID [, forceSource])
--   forceSource: optional override ("TSM" | "Auctionator" | "Direct" | "Vendor")
-- Returns: copper, source ("TSM" | "Auctionator" | "Direct" | "Vendor" | nil)
function P:GetItemPrice(itemID, forceSource)
    if not itemID then return nil, nil end
    local preferred = forceSource or self:PinnedSource()

    if     preferred == "TSM" then
        local p = getTSMPrice(itemID); if p then return p, "TSM" end
    elseif preferred == "Auctionator" then
        local p = getAuctionatorPrice(itemID); if p then return p, "Auctionator" end
    elseif preferred == "Direct" then
        local p = getDirectPrice(itemID); if p then return p, "Direct" end
    elseif preferred == "Vendor" then
        local p = getVendorPrice(itemID); if p then return p, "Vendor" end
    else
        -- Default fall-back chain: TSM > Auctionator > Direct > Vendor.
        local p = getTSMPrice(itemID); if p then return p, "TSM" end
        p = getAuctionatorPrice(itemID); if p then return p, "Auctionator" end
        p = getDirectPrice(itemID);      if p then return p, "Direct" end
    end

    -- Vendor floor is always the last resort regardless of pinned source.
    local v = getVendorPrice(itemID)
    if v then return v, "Vendor" end
    return nil, nil
end

-- TSM's figures on their own, for Goblin's six columns, whatever source the prices come from.
function P:GetTSMMinBuyout(itemID)   return getTSMByKey(itemID, "DBMinBuyout")     end
function P:GetTSMMarket(itemID)       return getTSMByKey(itemID, "DBMarket")        end
function P:GetRegionSaleAvg(itemID)   return getTSMByKey(itemID, "DBRegionSaleAvg") end

-- Region sale-velocity metrics. Both need TSM's region AuctionDB data (the TSM Desktop App
-- must be exporting AppData) or return nil. BOTH are sub-1 fractions for slow decor
-- (verified vs a live tooltip -- Animated Sin'dorei Hammer: SaleRate 0.032, AvgDailySold
-- 0.096), and GetCustomPriceValue rounds to a whole number -- so the bare source collapses
-- them to 0. We multiply inside the price string to keep precision past the round:
--   SaleRate   -> "1000 * DBRegionSaleRate" = rate x1000 (per-mille). Sale rate IS a
--                 percentage by definition (the % of postings that sell, always 0..1), so
--                 the row renders rate/10 as a 1-decimal % (0.032 -> 32 -> "3.2%").
--   SoldPerDay -> "1000 * DBRegionSoldPerDay" /1000 = real units/realm/day (0.096 -> "0.10").
function P:GetRegionSaleRate(itemID)
    local v = getTSMByKey(itemID, "1000 * DBRegionSaleRate")
    return v   -- per-mille; the row divides by 10 to show a 1-decimal percent
end
function P:GetRegionSoldPerDay(itemID)
    local v = getTSMByKey(itemID, "1000 * DBRegionSoldPerDay")
    return v and v / 1000 or nil
end

-- What a sale leaves once the Auction House has kept its part.
function P:AfterCut(copper)
    return copper - math.floor(copper * HDG.Constants.AH_CUT_PERCENT / 100)
end

-- Units currently listed on the AH for this item, from the live Direct browse scan
-- (info.totalQuantity). nil = not yet scanned; 0 = scanned, none listed.
function P:GetDirectQty(itemID)
    if not itemID then return nil end
    return HDG.Store:GetState().account.prices.directQtyCache[itemID]
end

-- Writes config flag only; the subscriber reacts to account.config.mockTSM
-- invalidation to refresh availability + nudge price selectors (same path as
-- the Advanced checkbox, so both stay in sync).
function P:ToggleMockTSM()
    local new = not self:IsMockTSM()
    HDG.Store:Dispatch({
        type    = HDG.Constants.ACTIONS.CONFIG_SET,
        payload = { key = "mockTSM", value = new },
    })
    return new
end

-- Snapshot TSM / Auctionator availability into session state. Called on
-- MAIN_WINDOW_OPENING and ToggleMockTSM so Config selectors stay pure
-- (they read the state slot, not _G mid-evaluation).
function P:RefreshAddonAvailability()
    HDG.Store:Dispatch({
        type    = HDG.Constants.ACTIONS.PRICES_ADDONS_AVAILABILITY_CHANGED,
        payload = {
            tsm         = self:IsTSMAvailable(),
            auctionator = self:IsAuctionatorAvailable(),
        },
    })
end

-- ===== Direct AH scan state machine ========================================
-- C_AuctionHouse browse-query pump: it asks for everything listed and keeps the price of what
-- it was given. The Store gets the prices once the whole Auction House was read; a scan cut
-- short leaves the last one's prices, and their date, as they were.

local STALL_SECONDS = 60   -- this long without a page of results and the scan gives up

local scanFrame
local scan = { active = false }   -- while active: needed, prices, quantities, found, total, stallTimer

function P:IsAHOpen() return HDG.Store:GetState().session.prices.isAHOpen end

local function _dispatch(name, payload)
    HDG.Store:Dispatch({ type = HDG.Constants.ACTIONS[name], payload = payload })
end

local function _endScan()
    scan.active = false
    scan.stallTimer:Cancel()
end
local function _stopScan(messageKey)
    _endScan()
    _dispatch("PRICES_DIRECT_SCAN_STOPPED")
    HDG.Log:Warn("prices_scan", HDG.Locale:Get(messageKey))
end
local function _finishScan()
    _endScan()
    for itemID in pairs(scan.needed) do
        scan.prices[itemID]     = scan.prices[itemID] or 0       -- exception(nullable): none listed
        scan.quantities[itemID] = scan.quantities[itemID] or 0   -- exception(nullable): none listed
    end
    _dispatch("PRICES_DIRECT_SCAN_COMPLETED", { prices = scan.prices, quantities = scan.quantities, now = _G.time() })
    HDG.Log:Success("prices_scan", HDG.Locale:Get("GOB_SCAN_DONE"))
end

local function _watchForStall()
    if scan.stallTimer then scan.stallTimer:Cancel() end   -- exception(nullable): the first scan of the session
    scan.stallTimer = C_Timer.NewTimer(STALL_SECONDS, function() _stopScan("GOB_SCAN_STALLED") end)
end

-- One item can be several listings (its levels, its suffixes): the lowest price, all of them counted.
local function _readListing(info)
    local itemID = info.itemKey.itemID
    if not scan.needed[itemID] or info.totalQuantity == 0 then return end
    local lowest = scan.prices[itemID]
    if not lowest then scan.found = scan.found + 1 end
    scan.prices[itemID]     = lowest and math.min(lowest, info.minPrice) or info.minPrice
    scan.quantities[itemID] = (scan.quantities[itemID] or 0) + info.totalQuantity   -- exception(nullable): its first listing
end

local function _readPage(results)
    for _, info in ipairs(results) do _readListing(info) end
    _dispatch("PRICES_DIRECT_SCAN_PROGRESS", { found = scan.found })
    if C_AuctionHouse.HasFullBrowseResults() then return _finishScan() end
    _watchForStall()
    C_AuctionHouse.RequestMoreBrowseResults()
end

local function _forgetRead() scan.found, scan.prices, scan.quantities = 0, {}, {} end

-- "Added" hands over the new page; "updated" means the whole list, from its top.
local function _onScanEvent(_, event, added)
    if not scan.active then return end
    if event == "AUCTION_HOUSE_BROWSE_RESULTS_ADDED" then return _readPage(added) end
    _forgetRead()
    _readPage(C_AuctionHouse.GetBrowseResults())
end

local function _beginScan(itemIDs)
    scan.active, scan.total, scan.needed = true, 0, {}
    _forgetRead()
    for _, itemID in ipairs(itemIDs) do
        if not scan.needed[itemID] then scan.needed[itemID], scan.total = true, scan.total + 1 end
    end
end

-- Reads the Auction House for the prices of `itemIDs`. False when it is not open; one scan at
-- a time, so a second ask while one runs is the first's.
function P:StartDirectScan(itemIDs)
    if not self:IsAHOpen() then return false end
    if scan.active then return true end
    if not scanFrame then
        scanFrame = CreateFrame("Frame")
        scanFrame:RegisterEvent("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
        scanFrame:RegisterEvent("AUCTION_HOUSE_BROWSE_RESULTS_ADDED")
        scanFrame:SetScript("OnEvent", _onScanEvent)
    end
    _beginScan(itemIDs)
    _dispatch("PRICES_DIRECT_SCAN_STARTED", { total = scan.total })
    _watchForStall()
    C_AuctionHouse.SendBrowseQuery({ searchString = "", sorts = {}, filters = {}, itemClassFilters = {} })
    return true
end

function P:OnAuctionHouse(isOpen)
    if self:IsAHOpen() ~= isOpen then _dispatch("PRICES_AUCTION_HOUSE_CHANGED", { isOpen = isOpen }) end   -- the game says closed twice
    if not isOpen and scan.active then _stopScan("GOB_SCAN_CLOSED") end
end

-- ===== Owned auctions ======================================================
-- Queried on AH open; Goblin tab uses this for "already listed" markers.

function P:QueryOwnedAuctions()
    C_AuctionHouse.QueryOwnedAuctions({})
end

function P:ProcessOwnedAuctions()
    local CA = _G.C_AuctionHouse
    if not (CA and CA.GetOwnedAuctions) then return end
    local list = CA.GetOwnedAuctions() or {}
    local out = {}
    for _, a in ipairs(list) do
        local id = a.itemKey and a.itemKey.itemID
        if id then
            local existing = out[id] or { qty = 0, buyout = 0 }
            existing.qty    = existing.qty + (a.quantity or 1)
            existing.buyout = a.buyoutAmount or existing.buyout
            out[id] = existing
        end
    end
    HDG.Store:Dispatch({
        type    = HDG.Constants.ACTIONS.PRICES_OWNED_AUCTIONS_UPDATED,
        payload = { auctions = out },
    })
end

-- ===== Module registration =================================================
HDG.Modules:Declare({
    name = "PriceSource",
    dependencies = {},
    blizzardEvents = {
        -- BROWSE events are consumed by the scan machine's own frame (registered
        -- lazily in StartDirectScan). Here: whether it is open, and what is yours in it.
        -- No requiresMainWindow -- cache helps Goblin tab on next open.
        AUCTION_HOUSE_SHOW     = { handler = "OnAHOpened"   },
        AUCTION_HOUSE_CLOSED   = { handler = "OnAHClosed"   },
        OWNED_AUCTIONS_UPDATED = { handler = "OnOwnedUpdated" },
    },
    OnAHOpened = function()
        P:OnAuctionHouse(true)
        P:QueryOwnedAuctions()
    end,
    OnAHClosed = function() P:OnAuctionHouse(false) end,
    OnOwnedUpdated = function(self)
        P:ProcessOwnedAuctions()
    end,
    onEnable = function(self)
        -- Snapshot addon availability into state on every main-window open.
        -- Subscribe-gated (not eager at load time) so TSM / Auctionator
        -- have loaded their public APIs by the time we probe _G.
        -- Token captured so onShutdown can unsubscribe.
        self._storeToken = HDG.Store:Subscribe(function(actionType, invalidation)
            if actionType == HDG.Constants.ACTIONS.MAIN_WINDOW_OPENING then
                P:RefreshAddonAvailability()
            elseif HDG.Paths.MatchesAny({ "account.config.mockTSM" }, invalidation) then
                -- Re-snapshot so Config tab's tsmLoaded flips + price selectors invalidate.
                P:RefreshAddonAvailability()
                HDG.Store:Dispatch({ type = HDG.Constants.ACTIONS.PRICES_CONFIG_CHANGED })
            end
        end)
    end,
    onShutdown = function(self)
        if self._storeToken then
            HDG.Store:Unsubscribe(self._storeToken)
            self._storeToken = nil
        end
    end,
})
