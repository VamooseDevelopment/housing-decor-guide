-- HDG actions: Find Decor: its filters and presets.
-- Reducers only; the state they write is built in HDGR_Store.lua.

HDG = HDG or {}

local _toggleBool = HDG.StoreShared.ToggleBool
local _acqToggleFilter = HDG.StoreShared.ToggleFilter

HDG.Actions:Register{ name = "ACQ_SET_ITEMS_VIEW_MODE",
    persists = true,  combatUnsafe = false,
            invalidates = { "account.ui.acquisition.itemsViewMode" },
    reduce = function(state, payload)
        local mode = payload.mode
        if mode == "grid" or mode == "list" then
            -- account.ui.acquisition seeded by EnsureUI on every dispatch (ADR-005)
            state.account.ui.acquisition.itemsViewMode = mode
        end
    end }

HDG.Actions:Register{ name = "ACQ_TOGGLE_ADVANCED_FILTERS",
    persists = false, combatUnsafe = false, 
    invalidates = { "session.ui.acquisition.advancedFiltersOpen" },
    reduce = function(state, payload)
        local a = state.session.ui.acquisition
        _toggleBool(a, "advancedFiltersOpen")
    end }

HDG.Actions:Register{ name = "ACQ_SET_PRESET",
    persists = false, combatUnsafe = false, 
    invalidates = { "session.ui.acquisition.preset" },
    reduce = function(state, payload)
        -- Single-select preset chip; toggling the active value clears it.
        -- Note: Lua 5.1 `(cond) and nil or v` trap -- must use a real branch when value is nil.
        local v = payload.value
        if state.session.ui.acquisition.preset == v then
            state.session.ui.acquisition.preset = nil
        else
            state.session.ui.acquisition.preset = v
        end
    end }

HDG.Actions:Register{ name = "ACQ_TOGGLE_MISSING",
    persists = false, combatUnsafe = false, 
    invalidates = { "session.ui.acquisition.missingOnly" },
    reduce = function(state, payload)
        -- Collection-state toggle, orthogonal to the source preset. Flips so
        -- the Missing checkbox ANDs with whatever source chip is lit.
        state.session.ui.acquisition.missingOnly =
            not state.session.ui.acquisition.missingOnly

    -- Advanced-filter multi-select set toggles. payload.<axis> == "all" clears the
    -- set (master "All X" -> show every value); else flip membership. Empty = all.
    -- Clone of RECIPES_TOGGLE_EXPANSION; session-scoped (no persistence).
    end }

HDG.Actions:Register{ name = "ACQ_TOGGLE_EXPANSION",
    persists = false, combatUnsafe = false, 
    invalidates = { "session.ui.acquisition.expansionFilter" },
    reduce = function(state, payload)
        _acqToggleFilter(state.session.ui.acquisition.expansionFilter, payload.expansion)
    end }

HDG.Actions:Register{ name = "ACQ_TOGGLE_ZONE",
    persists = false, combatUnsafe = false, 
    invalidates = { "session.ui.acquisition.zoneFilter" },
    reduce = function(state, payload)
        _acqToggleFilter(state.session.ui.acquisition.zoneFilter, payload.zone)
    end }

HDG.Actions:Register{ name = "ACQ_TOGGLE_REP",
    persists = false, combatUnsafe = false, 
    invalidates = { "session.ui.acquisition.repFilter" },
    reduce = function(state, payload)
        _acqToggleFilter(state.session.ui.acquisition.repFilter, payload.rep)
    end }

HDG.Actions:Register{ name = "ACQ_TOGGLE_SOURCE",
    persists = false, combatUnsafe = false, 
    invalidates = { "session.ui.acquisition.sourceFilter" },
    reduce = function(state, payload)
        _acqToggleFilter(state.session.ui.acquisition.sourceFilter, payload.source)
    end }

HDG.Actions:Register{ name = "ACQ_TOGGLE_FACTION",
    persists = false, combatUnsafe = false, 
    invalidates = { "session.ui.acquisition.factionFilter" },
    reduce = function(state, payload)
        _acqToggleFilter(state.session.ui.acquisition.factionFilter, payload.faction)
    end }

HDG.Actions:Register{ name = "ACQ_TOGGLE_CURRENCY",
    persists = false, combatUnsafe = false,
    invalidates = { "session.ui.acquisition.currencyFilter" },
    reduce = function(state, payload)
        _acqToggleFilter(state.session.ui.acquisition.currencyFilter, payload.currency)
    end }

HDG.Actions:Register{ name = "ACQ_SET_ZONE_FILTER",
    persists = false, combatUnsafe = false,
    invalidates = { "session.ui.acquisition.zoneFilter" },
    reduce = function(state, payload)
        -- A new table: the controller hands over the set acq.currentZones built,
        -- and the filter must not share it with that selector's result.
        local zones = {}
        for zone in pairs(payload.zones) do zones[zone] = true end
        state.session.ui.acquisition.zoneFilter = zones
    end }
