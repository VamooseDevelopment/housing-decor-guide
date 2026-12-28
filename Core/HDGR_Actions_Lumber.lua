-- HDG actions: lumber sessions, history and window.
-- Reducers only; the state they write is built in HDGR_Store.lua.

HDG = HDG or {}

local _toggleBool = HDG.StoreShared.ToggleBool

HDG.Actions:Register{ name = "LUMBER_HARVESTED",
    persists = false, combatUnsafe = false,
            invalidates = { "session.lumber.blips", "session.lumber.tick", "session.lumber.now",
                            "account.lumber.sessions" },
    reduce = function(state, payload)
        -- Append blip + bump tick. Coords nil when observer can't resolve position
        -- (loading screen, sub-map without world origin) -- skip blip, still bump tick.
        local s = state.session.lumber
        if payload.x and payload.y and payload.mapID then
            s.blips[#s.blips + 1] = {
                lumberID = payload.lumberID,
                qty      = payload.qty,
                x        = payload.x,
                y        = payload.y,
                mapID    = payload.mapID,
                ts       = payload.timestamp,
            }
        end
        s.tick = s.tick + 1
        s.now  = payload.timestamp
        -- Append to the per-char session lastHarvestAt + accumulate count
        -- IF a session is active for this lumberID (otherwise this is a
        -- "between sessions" harvest the observer will start a session on).
        -- The active session's record exists: SESSION_START writes it with activeFarmingID.
        local activeID = s.activeFarmingID
        if activeID == payload.lumberID then
            state.account.lumber.sessions[state.session.identity.charKey][activeID]
                .lastHarvestAt = payload.timestamp
        end
    end }

HDG.Actions:Register{ name = "LUMBER_SESSION_START",
    persists = true, combatUnsafe = false,
            invalidates = { "session.lumber.activeFarmingID", "session.lumber.now",
                            "account.lumber.sessions" },
    reduce = function(state, payload)
        -- First harvest after idle window; seeds per-char session record (startCount = bag total at start).
        local s = state.session.lumber
        s.activeFarmingID = payload.lumberID
        s.now = payload.timestamp
        local charKey = state.session.identity.charKey
        state.account.lumber.sessions[charKey] =
            state.account.lumber.sessions[charKey] or {}
        state.account.lumber.sessions[charKey][payload.lumberID] = {
            startedAt     = payload.timestamp,
            startCount    = payload.startCount,
            lastHarvestAt = payload.timestamp,
            finalizedAt   = nil,
        }
    end }

HDG.Actions:Register{ name = "LUMBER_SESSION_END",
    persists = true, combatUnsafe = false,
            invalidates = { "session.lumber.activeFarmingID",
                            "account.lumber.sessions" },
    reduce = function(state, payload)
        -- Stamps finalizedAt so counter row keeps displaying totals after activeFarmingID clears.
        local s = state.session.lumber
        local activeID = s.activeFarmingID
        if activeID then
            state.account.lumber.sessions[state.session.identity.charKey][activeID]
                .finalizedAt = payload.timestamp
        end
        s.activeFarmingID = nil
    end }

HDG.Actions:Register{ name = "LUMBER_HISTORY_PUSH",
    persists = true, combatUnsafe = false,
            invalidates = { "account.lumber.history" },
    reduce = function(state, payload)
        -- Per-session summary for the Your Data farming log; ring buffer capped at LUMBER_HISTORY_CAP.
        local hist = state.account.lumber.history
        hist.nextID = hist.nextID + 1
        hist.entries[#hist.entries + 1] = {
            id           = hist.nextID,
            lumberID     = payload.lumberID,
            charKey      = payload.charKey,
            startedAt    = payload.startedAt,
            finalizedAt  = payload.finalizedAt,
            sessionTotal = payload.sessionTotal,
            zone         = payload.zone,
            character    = payload.character,
            realm        = payload.realm,
        }
        local cap = HDG.Constants.LUMBER_HISTORY_CAP
        while #hist.entries > cap do
            table.remove(hist.entries, 1)
        end
    end }

HDG.Actions:Register{ name = "LUMBER_BLIP_GC",
    persists = false, combatUnsafe = false,
            invalidates = { "session.lumber.blips" },
    reduce = function(state, payload)
        -- Drop blips older than 1 hr (RESPAWN_SECONDS; distinct from the 600s radar color-cycle constant).
        local s   = state.session.lumber
        local now = payload.now
        local ttl = 3600  -- mirror of HDG.LumberObserver.RESPAWN_SECONDS
        local kept = {}
        for _, b in ipairs(s.blips) do
            if now - b.ts < ttl then kept[#kept + 1] = b end
        end
        s.blips = kept
    end }

HDG.Actions:Register{ name = "LUMBER_TICK",
    persists = false, combatUnsafe = false,
            noisy = true,  -- 1s heartbeat while farming; would flood the dispatch log otherwise
            invalidates = { "session.lumber.tick", "session.lumber.now" },
    reduce = function(state, payload)
        -- 1s heartbeat while farming; invalidates duration+rate selectors without a bag-delta.
        state.session.lumber.tick = state.session.lumber.tick + 1
        state.session.lumber.now  = payload.now
    end }

HDG.Actions:Register{ name = "LUMBER_WINDOW_TOGGLE",
    persists = true, combatUnsafe = false,
            invalidates = { "account.lumber.config.windowVisible" },
    reduce = function(state, payload)
        local c = state.account.lumber.config
        if payload and payload.visible ~= nil then
            c.windowVisible = payload.visible and true or false
        else
            _toggleBool(c, "windowVisible")
        end
    end }

HDG.Actions:Register{ name = "LUMBER_WINDOW_POSITION_SET",
    persists = true, combatUnsafe = false,
            invalidates = { "account.lumber.config.position" },
    reduce = function(state, payload)
        state.account.lumber.config.position = {
            x = payload.x,
            y = payload.y,
        }
    end }

HDG.Actions:Register{ name = "LUMBER_RADAR_COLLAPSE_TOGGLE",
    persists = true, combatUnsafe = false,
            invalidates = { "account.lumber.config.radarCollapsed" },
    reduce = function(state, payload)
        local c = state.account.lumber.config
        _toggleBool(c, "radarCollapsed")
    end }

HDG.Actions:Register{ name = "LUMBER_AUTOSHOW_TOGGLE",
    persists = true, combatUnsafe = false,
            invalidates = { "account.lumber.config.autoShowOnHarvest" },
    reduce = function(state, payload)
        local c = state.account.lumber.config
        _toggleBool(c, "autoShowOnHarvest")
    end }

HDG.Actions:Register{ name = "LUMBER_LIST_COLLAPSE_TOGGLE",
    persists = true, combatUnsafe = false,
            invalidates = { "account.lumber.config.listCollapsed" },
    reduce = function(state, payload)
        local c = state.account.lumber.config
        _toggleBool(c, "listCollapsed")
    end }

HDG.Actions:Register{ name = "LUMBER_GOAL_TOGGLE",
    persists = true, combatUnsafe = false,
            invalidates = { "account.lumber.config.lumberGoal" },
    reduce = function(state, payload)
        local c = state.account.lumber.config
        c.lumberGoal = (c.lumberGoal == "queue") and "decor" or "queue"
    end }
