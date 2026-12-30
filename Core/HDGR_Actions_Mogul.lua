-- HDG actions: Mogul and Goblin.
-- Reducers only; the state they write is built in HDGR_Store.lua.

HDG = HDG or {}

local _toggleBool = HDG.StoreShared.ToggleBool

HDG.Actions:Register{ name = "MOGUL_SET_SUBVIEW",
    persists = false, combatUnsafe = false,
    invalidates = { "session.ui.mogul.subView" },
    reduce = function(state, payload)
        state.session.ui.mogul.subView = payload.subView
    end }

-- ===== The Optimizer ==========================================================

local OPTIMIZER = "session.ui.mogul.optimizer."

-- One of its settings (NewAccountUI().optimizer lists them).
HDG.Actions:Register{ name = "OPTIMIZER_SET",
    persists = true, combatUnsafe = false,
    invalidates = function(action) return { "account.ui.optimizer." .. action.payload.key } end,
    reduce = function(state, payload)
        state.account.ui.optimizer[payload.key] = payload.value
    end }

-- By what is planned for: Gold and New decor each keep a sorting of their own.
HDG.Actions:Register{ name = "OPTIMIZER_SET_SORT",
    persists = false, combatUnsafe = false,
    invalidates = { OPTIMIZER .. "sort" },
    reduce = function(state, payload)
        state.session.ui.mogul.optimizer.sort[state.account.ui.optimizer.mode] = { col = payload.col, dir = payload.dir }
    end }

-- The decor whose box is open; nil shuts it, as the open one's own row does.
HDG.Actions:Register{ name = "OPTIMIZER_TOGGLE_ROW",
    persists = false, combatUnsafe = false,
    invalidates = { OPTIMIZER .. "openedItemID" },
    reduce = function(state, payload)
        local o = state.session.ui.mogul.optimizer
        o.openedItemID = payload.itemID ~= o.openedItemID and payload.itemID or nil
    end }

-- The character whose crafts alone are shown; a second click shows everyone's again.
HDG.Actions:Register{ name = "OPTIMIZER_TOGGLE_MAKER",
    persists = false, combatUnsafe = false,
    invalidates = { OPTIMIZER .. "maker" },
    reduce = function(state, payload)
        local o = state.session.ui.mogul.optimizer
        o.maker = payload.charKey ~= o.maker and payload.charKey or nil
    end }

HDG.Actions:Register{ name = "OPTIMIZER_TOGGLE_REST",
    persists = false, combatUnsafe = false,
    invalidates = { OPTIMIZER .. "restOpen" },
    reduce = function(state) _toggleBool(state.session.ui.mogul.optimizer, "restOpen") end }

-- ===== Goblin =================================================================

local GF = HDG.GoblinFilters
local GOBLIN = "session.ui.mogul.goblin."

HDG.Actions:Register{ name = "GOBLIN_TOGGLE_FILTER",
    persists = false, combatUnsafe = false,
    invalidates = { GOBLIN .. "ticks" },
    reduce = function(state, payload) GF.Toggle(state.session.ui.mogul.goblin.ticks, payload.tick) end }

HDG.Actions:Register{ name = "GOBLIN_CLEAR_FILTERS",
    persists = false, combatUnsafe = false,
    invalidates = { GOBLIN .. "ticks", GOBLIN .. "search", GOBLIN .. "haveLumber" },
    reduce = function(state, payload)
        local g = state.session.ui.mogul.goblin
        if payload.menu then return GF.ClearChip(g.ticks, payload.menu) end
        g.ticks, g.search, g.haveLumber = {}, "", false
    end }

HDG.Actions:Register{ name = "GOBLIN_SET_SEARCH",
    persists = false, combatUnsafe = false, noisy = true,
    invalidates = { GOBLIN .. "search" },
    reduce = function(state, payload) state.session.ui.mogul.goblin.search = payload.query end }

HDG.Actions:Register{ name = "GOBLIN_TOGGLE_HAVE_LUMBER",
    persists = false, combatUnsafe = false,
    invalidates = { GOBLIN .. "haveLumber" },
    reduce = function(state) _toggleBool(state.session.ui.mogul.goblin, "haveLumber") end }

-- The decor whose box is open; nil shuts it, as the open one's own row does.
HDG.Actions:Register{ name = "GOBLIN_TOGGLE_ROW_EXPAND",
    persists = false, combatUnsafe = false,
    invalidates = { GOBLIN .. "expandedItemID" },
    reduce = function(state, payload)
        local g = state.session.ui.mogul.goblin
        g.expandedItemID = payload.itemID ~= g.expandedItemID and payload.itemID or nil
    end }

HDG.Actions:Register{ name = "GOBLIN_SET_SORT",
    persists = false, combatUnsafe = false,
    invalidates = { GOBLIN .. "sortCol", GOBLIN .. "sortDir" },
    reduce = function(state, payload)
        local g = state.session.ui.mogul.goblin
        g.sortCol, g.sortDir = payload.col, payload.dir
    end }
