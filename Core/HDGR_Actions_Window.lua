-- HDG actions: the main window: tabs, filters reset, session, identity, combat.
-- Reducers only; the state they write is built in HDGR_Store.lua.

HDG = HDG or {}

local P = HDG.Paths   -- payload-keyed invalidates
local _toggleBool = HDG.StoreShared.ToggleBool
local SwitchView = HDG.StoreShared.SwitchView
local NewDecorFilters = HDG.StoreShared.NewDecorFilters

HDG.Actions:Register{ name = "UI_SET_PERSISTENT",
    persists = true,  combatUnsafe = false,
            invalidates = function(action)
                local key = action.payload and action.payload.key
                local paths = { HDG.Paths.Join("account.ui", key) }
                if key == "view" then
                    paths[2], paths[3] = "session.ui.decor.pinnedSortCounts", "session.ui.decor.fullView"
                end
                return paths
            end,
    reduce = function(state, payload)
        if payload.key == "view" then
            SwitchView(state, payload.value)
        elseif payload.key ~= nil then
            state.account.ui[payload.key] = payload.value
        end
    end }

HDG.Actions:Register{ name = "UI_SET_TRANSIENT",
    persists = false, combatUnsafe = false,
            invalidates = function(action)
                local p = action.payload or {}
                if p.view then
                    return { P.Join("session.ui", p.view, p.key) }
                end
                return { P.Join("session.ui", p.key) }
            end,
    reduce = function(state, payload)
        if payload.view then
            state.session.ui[payload.view] = state.session.ui[payload.view] or {}
            if payload.key ~= nil then
                state.session.ui[payload.view][payload.key] = payload.value
            end
        else
            if payload.key ~= nil then
                state.session.ui[payload.key] = payload.value
            end
        end
    end }

HDG.Actions:Register{ name = "MAIN_WINDOW_TOGGLE",
    persists = true,  combatUnsafe = false,
            invalidates = { "account.ui.mainWindowShown" },
    reduce = function(state, payload)
        _toggleBool(state.account.ui, "mainWindowShown")
    end }

HDG.Actions:Register{ name = "NAV_TOGGLE_GROUP",
    persists = true,  combatUnsafe = false,
            invalidates = { "account.ui.nav.collapsedGroups" },
    reduce = function(state, payload)
        -- Flip a sidebar parent group's collapsed state (keyed by hub view).
        -- nil-clear when expanding so the set stays sparse (only collapsed groups present).
        local groups = state.account.ui.nav.collapsedGroups
        local v = payload.view
        groups[v] = (not groups[v]) and true or nil
    end }

HDG.Actions:Register{ name = "SESSION_END",
    persists = true,  combatUnsafe = false,
            invalidates = { "account.ui.mainWindowShown",
                            "account.ui.shoppingWidgetShown",
                            "account.ui.zonePopupShown",
                            "account.lumber.config.windowVisible" },
    reduce = function(state, payload)
        -- Force all addon windows closed at logout (don't auto-reopen on /reload).
        -- Zone auto-popup fires on ZONE_CHANGED independently (not from these flags).
        state.account.ui.mainWindowShown        = false
        state.account.ui.shoppingWidgetShown    = false
        state.account.ui.zonePopupShown         = false
        state.account.lumber.config.windowVisible = false
    end }

HDG.Actions:Register{ name = "COMBAT_ENTER",
    persists = false, combatUnsafe = false, 
    invalidates = { "session.combat.inLockdown" },
    reduce = function(state, payload)
        state.session.combat.inLockdown = true
    end }

HDG.Actions:Register{ name = "COMBAT_EXIT",
    persists = false, combatUnsafe = false, 
    invalidates = { "session.combat.inLockdown", "session.combat.queued" },
    reduce = function(state, payload)
        state.session.combat.inLockdown = false
        -- Reducer empties the queue here so middleware never mutates state
        -- directly. CombatMiddleware snapshots the queue BEFORE dispatching
        -- COMBAT_EXIT and re-dispatches the snapshot through the chain.
        state.session.combat.queued = {}
    end }

HDG.Actions:Register{ name = "MAIN_WINDOW_OPENING",
    persists = false, combatUnsafe = false,
            invalidates = "*",
    reduce = function(state, payload)
        -- Lifecycle signal; no mutation. Subscribers handle catch-up.
    end }

HDG.Actions:Register{ name = "SESSION_IDENTITY_SET",
    persists = false, combatUnsafe = false, 
    invalidates = { "session.identity" },
    reduce = function(state, payload)
        -- Strict payload reads: SessionIdentity:onEnable already coerces
        -- nil class/classFile to "" before dispatch (single producer; no
        -- defensive `or` defaults at this internal boundary).
        local id = state.session.identity
        id.name         = payload.name
        id.realm        = payload.realm
        id.class        = payload.class
        id.classFile    = payload.classFile
        id.factionGroup = payload.factionGroup or ""  -- exception(boundary): SESSION_IDENTITY_SET payload may omit factionGroup
        id.raceID       = payload.raceID or 0         -- exception(boundary): SESSION_IDENTITY_SET payload may omit raceID
        id.classID      = payload.classID or 0        -- exception(boundary): SESSION_IDENTITY_SET payload may omit classID
        id.charKey      = id.name .. "-" .. id.realm
    end }

HDG.Actions:Register{ name = "HOLIDAY_SET",
    persists = false, combatUnsafe = false,
    invalidates = { "session.holiday.winterVeil" },
    reduce = function(state, payload)
        state.session.holiday.winterVeil = payload.winterVeil
    end }

HDG.Actions:Register{ name = "COMBAT_QUEUE_ACTION",
    persists = false, combatUnsafe = false, 
    invalidates = { "session.combat.queued" },
    reduce = function(state, payload)
        -- Append a deferred action to the lockdown queue. Middleware dispatches
        -- this when an inbound combat-unsafe action arrives during lockdown;
        -- the inbound action's payload is wrapped inside payload.action.
        state.session.combat.queued = state.session.combat.queued or {}
        if payload.action then
            table.insert(state.session.combat.queued, payload.action)
        end
    end }

HDG.Actions:Register{ name = "UI_FILTER_RESET",
    persists = false, combatUnsafe = false,
            invalidates = function(action)
                local tab = action.payload and action.payload.tab
                if tab and tab ~= "" then
                    if tab == "recipes" then
                        -- recipes' expansion + profession filters are persisted in
                        -- account.ui, outside the session.ui.recipes subtree --
                        -- invalidate all three so the dropdowns + run repaint
                        -- after a reset.
                        return { "session.ui.recipes",
                                 "account.ui.recipes.expansionFilter",
                                 "account.ui.recipes.professionFilterByChar" }
                    end
                    return { "session.ui." .. tab }
                end
                return { "session.ui" }  -- fallback: no tab payload -> broad invalidate
            end,
    reduce = function(state, payload)
        -- Atomic per-tab filter reset (ADR-018). Tab-specific logic lives in
        -- the dispatch table below; no new action enum needed for additional tabs.
        local tab = payload.tab
        if tab == "decor" then
            -- Back to every decor: a jump from another window lands on the decor
            -- list too, so the mode goes with the filters; the pets keep theirs. Match
            -- and sort are how the list is read, not what it holds: both stay.
            state.session.ui.decor.searchQuery = ""
            state.session.ui.decor.filters     = NewDecorFilters()
            state.session.ui.decor.mode        = "decor"
            state.session.ui.decor.pinnedSortCounts = nil
            state.session.ui.decor.fullView    = false
        elseif tab == "acquisition" then
            local acq = state.session.ui.acquisition
            acq.searchQuery     = ""
            acq.preset          = nil
            acq.missingOnly     = false
            acq.factionFilter   = {}
            acq.expansionFilter = {}
            acq.zoneFilter      = {}
            acq.repFilter       = {}
            acq.sourceFilter    = {}
            acq.currencyFilter  = {}
        elseif tab == "recipes" then
            local r = state.session.ui.recipes
            r.searchQuery         = ""
            r.listFilter          = "all"
            -- expansionFilter is account-wide: clear in-place -> all expansions.
            wipe(state.account.ui.recipes.expansionFilter)
            -- professions are per-character: drop this char's entry so it reverts to
            -- the pristine default (= this character's professions).
            state.account.ui.recipes.professionFilterByChar[state.session.identity.charKey] = nil
        elseif tab == "recipeSources" then
            -- Clears the six filter sets, as the mockup's Reset does: the profession
            -- set empties to All Professions. The preset goes back to All too, since it
            -- shows as an active-filter tag. Search and view are kept.
            local rs = state.session.ui.recipeSources
            rs.preset = "all"
            rs.profFilter, rs.expFilter, rs.srcFilter = {}, {}, {}
            rs.zoneFilter, rs.repFilter, rs.curFilter = {}, {}, {}
        elseif tab == "decorQuests" then
            -- The mockup's Reset clears the two filter menus; the preset, Hide
            -- collected and the search stay as the player set them.
            local dq = state.session.ui.decorQuests
            dq.expFilter, dq.kindFilter = {}, {}
        elseif tab == "reputations" then
            -- The mockup's reset: every filter, the box included. The pick stays.
            local rep = state.session.ui.reputations
            rep.preset, rep.searchQuery, rep.expFilter, rep.hideOther = "all", "", "all", false
        end
    end }

HDG.Actions:Register{ name = "UI_SET_VIEW",
    persists = false, combatUnsafe = false, 
    invalidates = { "session.ui.view" },
    reduce = function(state, payload)
        state.session.ui.view = payload.view   -- dispatcher bug if nil; fail loud
    end }
