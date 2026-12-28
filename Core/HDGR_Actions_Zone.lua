-- HDG actions: the zone scanner.
-- Reducers only; the state they write is built in HDGR_Store.lua.

HDG = HDG or {}

local _toggleSetMember = HDG.StoreShared.ToggleSetMember

HDG.Actions:Register{ name = "ZONE_CHANGED",
    persists = false, combatUnsafe = false,
            invalidates = { "session.zone.currentMapID",
                            "session.zone.currentZoneName",
                            "session.zone.zoneLevelName",
                            "session.ui.zoneScanner.expanded" },
    reduce = function(state, payload)
        -- ZoneObserver:Probe coerces mapID to a number (0 sentinel on
        -- API miss) and mapName / zoneName to strings ("" sentinel) before
        -- dispatch, so this reducer reads them strictly. Defensive `or 0` / `or ""`
        -- here would mask producer regressions instead of surfacing them.
        state.session.zone.currentMapID    = payload.mapID
        state.session.zone.currentZoneName = payload.mapName
        state.session.zone.zoneLevelName   = payload.zoneName
        state.session.ui.zoneScanner.expanded = {}
    end }

HDG.Actions:Register{ name = "ZONE_POPUP_TOGGLE",
    persists = true, combatUnsafe = false,
            invalidates = { "account.ui.zonePopupShown" },
    reduce = function(state, payload)
        state.account.ui.zonePopupShown =
            not (state.account.ui.zonePopupShown == true)
    end }

HDG.Actions:Register{ name = "ZONE_TOGGLE_VENDOR",
    persists = false, combatUnsafe = false,
            invalidates = { "session.ui.zoneScanner.expanded" },
    reduce = function(state, payload)
        local npcID = payload.npcID
        if type(npcID) == "number" then
            local exp = state.session.ui.zoneScanner.expanded
            _toggleSetMember(exp, npcID)
        end
    end }

HDG.Actions:Register{ name = "ZONE_SET_SEARCH",
    persists = false, combatUnsafe = false,
            invalidates = { "session.ui.zoneScanner.searchQuery" },
    reduce = function(state, payload)
        state.session.ui.zoneScanner.searchQuery =
            type(payload.text) == "string" and payload.text or ""
    end }

HDG.Actions:Register{ name = "ZONE_TOGGLE_COLLECTED",
    persists = false, combatUnsafe = false,
            invalidates = { "session.ui.zoneScanner.showCollected" },
    reduce = function(state, payload)
        state.session.ui.zoneScanner.showCollected =
            not (state.session.ui.zoneScanner.showCollected == true)


    -- =====================================================================
    -- Lumber Tracker
    -- =====================================================================
    end }
