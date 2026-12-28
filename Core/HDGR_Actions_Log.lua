-- HDG actions: the debug log.
-- Reducers only; the state they write is built in HDGR_Store.lua.

HDG = HDG or {}

local _toggleBool = HDG.StoreShared.ToggleBool

HDG.Actions:Register{ name = "LOG_PUSH",
    persists = false, combatUnsafe = false, 
    invalidates = { "session.log.entries",
                    "session.log.nextID", "session.log.dispatchN" },
    reduce = function(state, payload)
        -- Pure append + cap. entry.id is a raw integer (no "log_" prefix needed).
        local log = state.session.log
        log.nextID = (log.nextID or 0) + 1
        local entry = {
            id        = log.nextID,
            tag       = payload.tag,
            level     = payload.level,
            text      = payload.text,
            timestamp = payload.timestamp,
            duration  = payload.duration,
            metadata  = payload.metadata,
        }
        log.entries[#log.entries + 1] = entry
        -- Per-tag sub-cap for the "dispatch" tag; removes oldest first. Running
        -- count (log.dispatchN) replaces the old per-push O(n) rescan; the ring
        -- cap below keeps it honest when it evicts a dispatch entry.
        if entry.tag == "dispatch" then
            log.dispatchN = (log.dispatchN or 0) + 1
            while log.dispatchN > log.dispatchCap do
                for i, e in ipairs(log.entries) do
                    if e.tag == "dispatch" then
                        table.remove(log.entries, i)
                        log.dispatchN = log.dispatchN - 1
                        break
                    end
                end
            end
        end
        -- Overall ring buffer cap.
        local cap = log.cap
        while #log.entries > cap do
            local evicted = table.remove(log.entries, 1)
            if evicted.tag == "dispatch" then
                log.dispatchN = (log.dispatchN or 1) - 1
            end
        end
    end }

HDG.Actions:Register{ name = "LOG_CLEAR",
    persists = false, combatUnsafe = false, 
    invalidates = { "session.log.entries", "session.log.dispatchN" },
    reduce = function(state, payload)
        local log = state.session.log
        if payload.tag and payload.tag ~= "all" and payload.tag ~= "*" then
            local entries = log.entries
            for i = #entries, 1, -1 do
                if entries[i].tag == payload.tag then
                    if entries[i].tag == "dispatch" then
                        log.dispatchN = (log.dispatchN or 1) - 1
                    end
                    table.remove(entries, i)
                end
            end
            if payload.tag == "dispatch" then log.dispatchN = 0 end
        else
            log.entries = {}
            log.dispatchN = 0   -- keep the running dispatch-cap counter honest
        end
    end }

HDG.Actions:Register{ name = "LOG_SET_FILTER",
    persists = false, combatUnsafe = false, 
    invalidates = { "session.log.tabFilter" },
    reduce = function(state, payload)
        local f = state.session.log.tabFilter
        if payload.tag        ~= nil then f.tag        = payload.tag        end
        if payload.level      ~= nil then f.level      = payload.level      end
        if payload.autoScroll ~= nil then f.autoScroll = payload.autoScroll end
    end }

HDG.Actions:Register{ name = "LOG_TOGGLE_AUTOSCROLL",
    persists = false, combatUnsafe = false, 
    invalidates = { "session.log.tabFilter" },
    reduce = function(state, payload)
        local f = state.session.log.tabFilter
        _toggleBool(f, "autoScroll")
    end }

HDG.Actions:Register{ name = "LOG_TRACE_TOGGLE",
    persists = false, combatUnsafe = false, 
    invalidates = { "session.log.activeTraces" },
    reduce = function(state, payload)
        if payload.tag == "*" or payload.tag == "all" then
            -- Wipe all traces (used by /hdgr trace off)
            state.session.log.activeTraces = {}
        elseif payload.tag then
            local on = payload.on
            if on == nil then
                -- Toggle if `on` not provided
                on = not state.session.log.activeTraces[payload.tag]
            end
            state.session.log.activeTraces[payload.tag] = on or nil
        end
    end }
