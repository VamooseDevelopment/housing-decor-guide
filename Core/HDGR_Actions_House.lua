-- HDG actions: the House tab: snapshots, level and rewards, dashboard widgets.
-- Reducers only; the state they write is built in HDGR_Store.lua.

HDG = HDG or {}

local _toggleSetMember = HDG.StoreShared.ToggleSetMember

-- ===== HouseTab dashboard =====

HDG.Actions:Register{ name = "HOUSE_SNAPSHOT_UPDATED",
    persists = false, combatUnsafe = false,
    invalidates = { "session.house.snapshot", "session.house.snapshotChangeSeq" },
    reduce = function(state, payload)
        state.session.house.snapshot     = payload.snapshot
        state.session.house.snapshotChangeSeq = state.session.house.snapshotChangeSeq + 1
    end }

-- Persisted last-known decor storage. Dispatched alongside each snapshot (so it
-- is overwritten on every load/flush that carries capacity), and read as the
-- buy-picker fallback when no live snapshot exists this session.
HDG.Actions:Register{ name = "HOUSE_CAPACITY_CACHED",
    persists = true, combatUnsafe = false,
    invalidates = { "account.houseCapacityCache" },
    reduce = function(state, payload)
        state.account.houseCapacityCache = { owned = payload.owned, exempt = payload.exempt, max = payload.max }
    end }

HDG.Actions:Register{ name = "HOUSE_LIST_UPDATED",
    persists = false, combatUnsafe = false, 
    invalidates = { "session.house.ownedHouses" },
    reduce = function(state, payload)
        -- Identity-only update: ensure an entry exists per houseGUID with
        -- identity fields populated; preserve any previously-captured
        -- level/favor/thresholds across re-fires of the list event
        -- (Blizzard re-fires 3-5 times on login). Faction is derived by
        -- the observer (HouseInfo struct doesn't carry it directly).
        local owned = state.session.house.ownedHouses
        for _, h in ipairs(payload.houses or {}) do
            local guid = h.houseGUID
            if guid then
                owned[guid] = owned[guid] or {}
                owned[guid].name             = h.neighborhoodName or owned[guid].name
                owned[guid].faction          = h.faction          or owned[guid].faction
                owned[guid].neighborhoodGUID = h.neighborhoodGUID or owned[guid].neighborhoodGUID
                -- exception(boundary): HouseInfo.houseName is 0 (number, truthy) for
                -- unnamed houses -- a bare `or` would overwrite a previously-captured
                -- real name with 0 on re-fires (_SIGNATURES.md HouseInfo gotcha).
                local hn = (type(h.houseName) == "string" and h.houseName ~= "") and h.houseName or nil
                owned[guid].houseName        = hn                 or owned[guid].houseName
                owned[guid].plotID           = h.plotID           or owned[guid].plotID
            end
        end
    end }

HDG.Actions:Register{ name = "ACTIVE_NEIGHBORHOOD_UPDATED",
    persists = false, combatUnsafe = false, 
    invalidates = { "session.house.activeNeighborhoodGUID" },
    reduce = function(state, payload)
        -- nil-able: GetActiveNeighborhood returns nil when not in a
        -- neighborhood context. Selector falls back to first owned house.
        state.session.house.activeNeighborhoodGUID = payload.neighborhoodGUID
    end }

HDG.Actions:Register{ name = "DAILY_BESTOWED_UPDATED",
    persists = false, combatUnsafe = false, 
    invalidates = { "session.daily.bestowed" },
    reduce = function(state, payload)
        state.session.daily.bestowed = {
            name    = payload.name,
            quote   = payload.quote,
            dateKey = payload.dateKey,
        }
    end }

HDG.Actions:Register{ name = "DAILY_ORC_QUOTE_SET",
    persists = false, combatUnsafe = false, 
    invalidates = { "session.daily.orcQuote" },
    reduce = function(state, payload)
        state.session.daily.orcQuote = payload.quote
    end }

HDG.Actions:Register{ name = "HOUSE_LEVEL_UPDATED",
    persists = false, combatUnsafe = false, 
    invalidates = { "session.house.ownedHouses" },
    reduce = function(state, payload)
        -- Per-house favor update. Event fires for ALL owned houses on
        -- each request; we target by houseGUID. Ensure an entry exists
        -- (level event may arrive before list event in some replay paths).
        local owned = state.session.house.ownedHouses
        local guid  = payload.houseGUID
        if guid then
            owned[guid] = owned[guid] or {}
            owned[guid].level      = payload.level
            owned[guid].favor      = payload.favor
            owned[guid].maxLevel   = payload.maxLevel
            owned[guid].thresholds = payload.thresholds
        end
    end }

HDG.Actions:Register{ name = "HOUSE_REWARDS_RECEIVED",
    persists = false, combatUnsafe = false, 
    invalidates = { "session.house.rewardsByLevel" },
    reduce = function(state, payload)
        -- Cache the per-level rewards array. RECEIVED_HOUSE_LEVEL_REWARDS
        -- fires once per GetHouseLevelRewardsForLevel(level) call; cache
        -- avoids re-requesting the same level repeatedly.
        local level   = payload.level
        local rewards = payload.rewards
        if type(level) == "number" and type(rewards) == "table" then
            state.session.house.rewardsByLevel[level] = { rewards = rewards }
        end
    end }

HDG.Actions:Register{ name = "HOUSETAB_TOGGLE_WIDGET",
    persists = true, combatUnsafe = false,
            invalidates = function(action) return { HDG.Paths.Join("account.ui.houseTab.enabled", action.payload and action.payload.widgetID) } end,
    reduce = function(state, payload)
        local id = payload.widgetID
        local ht = state.account.ui.houseTab
        _toggleSetMember(ht.enabled, id)
    end }

HDG.Actions:Register{ name = "HOUSETAB_SET_ORDER",
    persists = true, combatUnsafe = false,
            invalidates = function(action) return { HDG.Paths.Join("account.ui.houseTab.order", action.payload and action.payload.widgetID) } end,
    reduce = function(state, payload)
        state.account.ui.houseTab.order[payload.widgetID] = payload.order
    end }

HDG.Actions:Register{ name = "HOUSETAB_SET_ORDERS",
    persists = true, combatUnsafe = false,
            invalidates = { "account.ui.houseTab.order" },
    reduce = function(state, payload)
        state.account.ui.houseTab.order = payload.orders
    end }

HDG.Actions:Register{ name = "HOUSETAB_REORDER_WIDGET",
    persists = true, combatUnsafe = false,
            invalidates = { "account.ui.houseTab.order" },
    reduce = function(state, payload)
        -- Remove srcID from the supplied ordered list, reinsert at insertIdx, renumber to
        -- contiguous order ints. This transition used to live in the controller's
        -- _computePickerOrders; it belongs here. The controller passes the current ordered ids
        -- (a legit one-shot selector read on drag-stop, not a render path).
        local ids, srcID, insertIdx = payload.orderedIDs, payload.srcID, payload.insertIdx
        if ids and srcID and insertIdx then
            local out = {}
            for _, id in ipairs(ids) do if id ~= srcID then out[#out + 1] = id end end
            if insertIdx < 1 then insertIdx = 1 end
            if insertIdx > #out + 1 then insertIdx = #out + 1 end
            table.insert(out, insertIdx, srcID)
            local order = {}
            for i, id in ipairs(out) do order[id] = i end
            state.account.ui.houseTab.order = order
        end
    end }

HDG.Actions:Register{ name = "HOUSETAB_SET_WIDTH",
    persists = true, combatUnsafe = false,
            invalidates = function(action) return { HDG.Paths.Join("account.ui.houseTab.width", action.payload and action.payload.widgetID) } end,
    reduce = function(state, payload)
        state.account.ui.houseTab.width[payload.widgetID] = payload.width
    end }

HDG.Actions:Register{ name = "HOUSETAB_RESIZE_WIDGET",
    persists = true, combatUnsafe = false,
            invalidates = function(action) return { HDG.Paths.Join("account.ui.houseTab.layoutOverrides", action.payload and action.payload.widgetID) } end,
    reduce = function(state, payload)
        local ht = state.account.ui.houseTab
        ht.layoutOverrides[payload.widgetID] = ht.layoutOverrides[payload.widgetID] or {}
        ht.layoutOverrides[payload.widgetID].height = payload.height
    end }

HDG.Actions:Register{ name = "HOUSETAB_RESET_LAYOUT",
    persists = true, combatUnsafe = false,
            invalidates = { "account.ui.houseTab.enabled", "account.ui.houseTab.order",
                            "account.ui.houseTab.width", "account.ui.houseTab.layoutOverrides" },
    reduce = function(state, payload)
        local ht = state.account.ui.houseTab
        ht.enabled         = {}
        ht.order           = {}
        ht.width           = {}
        ht.layoutOverrides = {}
    end }

HDG.Actions:Register{ name = "HOUSETAB_TOGGLE_PICKER",
    persists = false, combatUnsafe = false, 
    invalidates = { "session.ui.houseTab.pickerOpen" },
    reduce = function(state, payload)
        state.session.ui.houseTab.pickerOpen =
            not state.session.ui.houseTab.pickerOpen
    end }

HDG.Actions:Register{ name = "HOUSETAB_TOGGLE_DESIGN_MODE",
    persists = false, combatUnsafe = false, 
    invalidates = { "session.ui.houseTab.designMode" },
    reduce = function(state, payload)
        state.session.ui.houseTab.designMode =
            not state.session.ui.houseTab.designMode
    end }
