-- HDG actions: HDG's own auction house scan.
-- Reducers only; the state they write is built in HDGR_Store.lua.

HDG = HDG or {}

-- A scan keeps what it reads to itself (HDG.PriceSource) until it is whole: the prices of the
-- last one stand while it runs, and when it is cut short.

HDG.Actions:Register{ name = "PRICES_AUCTION_HOUSE_CHANGED",
    persists = false, combatUnsafe = false,
    invalidates = { "session.prices.isAHOpen" },
    reduce = function(state, payload) state.session.prices.isAHOpen = payload.isOpen end }

local SCAN_PATHS = { "session.prices.scanning", "session.prices.scanFound", "session.prices.scanTotal" }
local function _setScan(state, isRunning, total)
    local s = state.session.prices
    s.scanning, s.scanFound, s.scanTotal = isRunning, 0, total
end

HDG.Actions:Register{ name = "PRICES_DIRECT_SCAN_STARTED",
    persists = false, combatUnsafe = false, invalidates = SCAN_PATHS,
    reduce = function(state, payload) _setScan(state, true, payload.total) end }

HDG.Actions:Register{ name = "PRICES_DIRECT_SCAN_PROGRESS",
    persists = false, combatUnsafe = false,
    invalidates = { "session.prices.scanFound" },
    reduce = function(state, payload) state.session.prices.scanFound = payload.found end }

HDG.Actions:Register{ name = "PRICES_DIRECT_SCAN_STOPPED",
    persists = false, combatUnsafe = false, invalidates = SCAN_PATHS,
    reduce = function(state) _setScan(state, false, 0) end }

-- `prices` and `quantities` hold every item asked for: 0 = none listed.
HDG.Actions:Register{ name = "PRICES_DIRECT_SCAN_COMPLETED",
    persists = true,  combatUnsafe = false,
    invalidates = { "account.prices.directCache", "account.prices.directQtyCache", "account.prices.directCacheTime",
                    unpack(SCAN_PATHS) },
    reduce = function(state, payload)
        local prices = state.account.prices
        prices.directCache, prices.directQtyCache = payload.prices, payload.quantities
        prices.directCacheTime = payload.now
        _setScan(state, false, 0)
    end }

HDG.Actions:Register{ name = "PRICES_OWNED_AUCTIONS_UPDATED",
    persists = true,  combatUnsafe = false,
            invalidates = { "account.prices.ownedAuctions" },
    reduce = function(state, payload)
        state.account.prices.ownedAuctions = payload.auctions
    end }
