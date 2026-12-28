-- HDG actions: HDG's own auction house scan.
-- Reducers only; the state they write is built in HDGR_Store.lua.

HDG = HDG or {}

HDG.Actions:Register{ name = "PRICES_DIRECT_SCAN_STARTED",
    persists = true, combatUnsafe = false,
            invalidates = { "session.prices.scanning", "session.prices.scanTotal",
                            "session.prices.scanFound",
                            "account.prices.directCache", "account.prices.directQtyCache",
                            "account.prices.directCacheTime" },
    reduce = function(state, payload)
        -- Replace-on-scan: wipe the previous cache so each scan is a fresh snapshot.
        -- B-side: the account.prices path invalidation IS the consumer signal
        -- (price selectors read account.prices; tick bump dissolved 2026-06-11).
        state.account.prices.directCache = {}
        state.account.prices.directQtyCache = {}
        state.account.prices.directCacheTime = nil
        local s = state.session.prices
        s.scanning  = true
        s.scanFound = 0
        s.scanTotal = payload.total
    end }

HDG.Actions:Register{ name = "PRICES_DIRECT_SCAN_PROGRESS",
    persists = false, combatUnsafe = false, 
    invalidates = { "session.prices.scanFound" },
    reduce = function(state, payload)
        local s = state.session.prices
        s.scanFound = payload.found or s.scanFound
        s.scanTotal = payload.total or s.scanTotal
    end }

HDG.Actions:Register{ name = "PRICES_DIRECT_SCAN_BATCH",
    persists = true,  combatUnsafe = false,
            invalidates = { "account.prices.directCache", "account.prices.directQtyCache" },
    reduce = function(state, payload)
        local cache = state.account.prices.directCache
        for itemID, copper in pairs(payload.prices) do
            cache[itemID] = copper
        end
        local qty = state.account.prices.directQtyCache
        for itemID, n in pairs(payload.quantities or {}) do
            qty[itemID] = n
        end
    end }

HDG.Actions:Register{ name = "PRICES_DIRECT_SCAN_COMPLETED",
    persists = true,  combatUnsafe = false,
            invalidates = { "account.prices.directCache", "account.prices.directQtyCache",
                            "account.prices.directCacheTime",
                            "session.prices.scanning", "session.prices.scanFound", "session.prices.scanTotal" },
    reduce = function(state, payload)
        local cache = state.account.prices.directCache
        local qty   = state.account.prices.directQtyCache
        -- Zero out items we wanted but never saw -- prevents re-scan
        -- attempts every session for items that simply aren't on the AH.
        for itemID in pairs(payload.neededItems) do
            if cache[itemID] == nil then cache[itemID] = 0 end
            if qty[itemID]   == nil then qty[itemID]   = 0 end
        end
        state.account.prices.directCacheTime = payload.now
        local s = state.session.prices
        s.scanning = false
        s.scanFound = 0
        s.scanTotal = 0
    end }

HDG.Actions:Register{ name = "PRICES_OWNED_AUCTIONS_UPDATED",
    persists = true,  combatUnsafe = false,
            invalidates = { "account.prices.ownedAuctions" },
    reduce = function(state, payload)
        state.account.prices.ownedAuctions = payload.auctions

    -- ===== Styles ==================================================
    end }
