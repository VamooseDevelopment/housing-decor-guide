-- HDG actions: settings and profiles.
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
        -- Step the UI scale by +/-0.1 within [0.5, 1.5] (bounds mirror the Config controller's
        -- SCALE_MIN/MAX/STEP). Reducer owns the clamp; the view dispatches only a direction.
        -- Same dual-write as CONFIG_SET (SV source + in-memory mirror); scale is profile-scoped.
        local cur = state.account.config.scale
        local nxt = cur + (payload.direction == "inc" and 0.1 or -0.1)
        nxt = (payload.direction == "inc") and math.min(1.5, nxt) or math.max(0.5, nxt)
        nxt = math.floor(nxt * 10 + 0.5) / 10
        local scope = HDG.ConfigSchema.ScopeBy["scale"]
        HDG.Config:_GetSourceForScope(scope)["scale"] = nxt
        if scope ~= HDG.Constants.ConfigScope.Account then
            state.account.config.scale = nxt
        end
    end }

HDG.Actions:Register{ name = "PROFILE_CREATE",
    persists = true,  combatUnsafe = false,
            invalidates = { "account.profileList" },
    reduce = function(state, payload)
        local name = payload.name
        if type(name) == "string" and name ~= "" and not HDG_DB.profiles[name] then
            HDG_DB.profiles[name] = {}
            if payload.cloneFrom and HDG_DB.profiles[payload.cloneFrom] then
                for k, v in pairs(HDG_DB.profiles[payload.cloneFrom]) do
                    HDG_DB.profiles[name][k] = v
                end
            end
        end
    end }

-- PROFILE_* reducers: ACCEPTED Invariant-6 deviation (engine-review 2026-06-07,
-- dispositioned 2026-07-17). HDG_DB.profiles IS the persistence root for
-- per-profile config -- deliberately outside state.account; nothing reads it but
-- the hydration path, and the reducer is the natural transaction point (import
-- defaults THEN hydrate mirror, synchronously, before the deferred subscriber
-- flush repaints). A middleware move = same code, new ordering risk, no payoff.
HDG.Actions:Register{ name = "PROFILE_SWITCH",
    persists = true,  combatUnsafe = false,
            invalidates = "*",
    reduce = function(state, payload)
        local name = payload.name
        if type(name) == "string" and HDG_DB.profiles[name] then
            HDG_DB_CURRENT_PROFILE = name
            HDG.Config._activeProfile = name
            HDG.Config:_ImportDefaultsToActiveProfile()
            HDG.Config:_HydrateMirror()
        end
    end }

HDG.Actions:Register{ name = "PROFILE_DELETE",
    persists = true,  combatUnsafe = false,
            invalidates = { "account.profileList" },
    reduce = function(state, payload)
        local name = payload.name
        if type(name) == "string" and name ~= "DEFAULT" and name ~= HDG.Config._activeProfile then
            HDG_DB.profiles[name] = nil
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
