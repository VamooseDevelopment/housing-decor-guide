-- HDG actions: settings.
-- Reducers only; the state they write is built in HDGR_Store.lua.

HDG = HDG or {}

local SwitchView = HDG.StoreShared.SwitchView

HDG.Actions:Register{ name = "CONFIG_SET",
    persists = true,  combatUnsafe = false,
            invalidates = function(action) return { HDG.Paths.Join("account.config", action.payload and action.payload.key) } end,
    reduce = function(state, payload)
        if payload.key ~= nil then
            -- Dual-write: SV slot (profile / character / account, routed
            -- by HDG.Config) AND the in-memory mirror at
            -- state.account.config. Mirror keeps existing selectors with
            -- `reads = { "account.config.X" }` working unchanged.
            -- Scope resolution: explicit payload.scope wins; otherwise
            -- look it up from the schema. Keys absent from both are a
            -- schema-drift bug -- crash loudly rather than mis-route the write
            -- (_GetSourceForScope(nil) answers with the profile table, so
            -- without this an unknown key landed there silently).
            local scope = payload.scope or HDG.ConfigSchema.ScopeBy[payload.key]
            if scope == nil then
                error(("CONFIG_SET: %q is not in HDG.ConfigSchema"):format(tostring(payload.key)), 2)
            end
            local src = HDG.Config:_GetSourceForScope(scope)
            src[payload.key] = payload.value
            -- Account-scoped settings (one-time migration flags) live at
            -- the top of HDG_DB and don't belong in the per-profile mirror.
            if scope ~= HDG.Constants.ConfigScope.Account then
                state.account.config[payload.key] = payload.value
            end
        end
    end }

HDG.Actions:Register{ name = "CONFIG_SCALE_STEP",
    persists = true,  combatUnsafe = false,
            invalidates = { "account.config.scale" },
    reduce = function(state, payload)
        -- One step within Constants.WINDOW_SIZE. Reducer owns the clamp; the view dispatches only
        -- a direction (HDG.WindowSize.Step, which also stops at what the screen has room for).
        -- Same dual-write as CONFIG_SET (SV source + in-memory mirror); scale is profile-scoped.
        local cur = state.account.config.scale
        local size = HDG.Constants.WINDOW_SIZE
        local nxt = (math.floor(cur * size.STEPS + 0.5) + (payload.direction == "inc" and 1 or -1)) / size.STEPS
        nxt = math.max(size.MIN, math.min(size.MAX, nxt))
        local scope = HDG.ConfigSchema.ScopeBy["scale"]
        HDG.Config:_GetSourceForScope(scope)["scale"] = nxt
        if scope ~= HDG.Constants.ConfigScope.Account then
            state.account.config.scale = nxt
        end
    end }

-- A window's settings cog: the Config tab at its section. Sets the top tab and the
-- section in one dispatch (the STYLES_OPEN_IMPORT shape); the caller opens the window.
HDG.Actions:Register{ name = "CONFIG_OPEN_SECTION",
    persists = true,  combatUnsafe = false,
    invalidates = { "account.ui.view", "session.ui.decor.pinnedSortCounts", "session.ui.decor.fullView", "session.ui.config.section" },
    reduce = function(state, payload)
        SwitchView(state, "config")
        state.session.ui.config.section = payload.section
    end }
