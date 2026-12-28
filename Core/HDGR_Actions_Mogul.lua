-- HDG actions: Mogul and Goblin.
-- Reducers only; the state they write is built in HDGR_Store.lua.

HDG = HDG or {}

local _toggleBool = HDG.StoreShared.ToggleBool

HDG.Actions:Register{ name = "MOGUL_SET_MODE",
    persists = false, combatUnsafe = false, 
    invalidates = { "session.ui.mogul.mode" },
    reduce = function(state, payload)
        state.session.ui.mogul.mode = payload.mode
    end }

HDG.Actions:Register{ name = "MOGUL_SET_VIEW",
    persists = false, combatUnsafe = false, 
    invalidates = { "session.ui.mogul.viewMode" },
    reduce = function(state, payload)
        state.session.ui.mogul.viewMode = payload.viewMode
    end }

HDG.Actions:Register{ name = "MOGUL_SET_OPTIMIZE_BY",
    persists = false, combatUnsafe = false, 
    invalidates = { "session.ui.mogul.optimizeBy" },
    reduce = function(state, payload)
        state.session.ui.mogul.optimizeBy = payload.optimizeBy
    end }

HDG.Actions:Register{ name = "MOGUL_SET_SUBVIEW",
    persists = false, combatUnsafe = false, 
    invalidates = { "session.ui.mogul.subView" },
    reduce = function(state, payload)
        state.session.ui.mogul.subView = payload.subView
    end }

HDG.Actions:Register{ name = "MOGUL_SET_SUPPLY_MODE",
    persists = false, combatUnsafe = false, 
    invalidates = { "session.ui.mogul.supplyImpact.mode",
                                          "session.ui.mogul.supplyImpact.smoothPct",
                                          "session.ui.mogul.supplyImpact.capN" },
    reduce = function(state, payload)
        local si = state.session.ui.mogul.supplyImpact
        si.mode = payload.mode
    end }

HDG.Actions:Register{ name = "MOGUL_SET_SUPPLY_SMOOTH",
    persists = false, combatUnsafe = false, 
    invalidates = { "session.ui.mogul.supplyImpact.smoothPct" },
    reduce = function(state, payload)
        local si = state.session.ui.mogul.supplyImpact
        si.smoothPct = payload.pct
    end }

HDG.Actions:Register{ name = "MOGUL_SET_SUPPLY_CAP",
    persists = false, combatUnsafe = false, 
    invalidates = { "session.ui.mogul.supplyImpact.capN" },
    reduce = function(state, payload)
        local si = state.session.ui.mogul.supplyImpact
        si.capN = payload.n
    end }

HDG.Actions:Register{ name = "MOGUL_TOGGLE_FRUGAL",
    persists = false, combatUnsafe = false, 
    invalidates = { "session.ui.mogul.frugal" },
    reduce = function(state, payload)
        _toggleBool(state.session.ui.mogul, "frugal")
    end }

HDG.Actions:Register{ name = "GOBLIN_SET_PROFESSION",
    persists = false, combatUnsafe = false,
    invalidates = { "session.ui.mogul.goblin.profession" },
    reduce = function(state, payload)
        state.session.ui.mogul.goblin.profession = payload.profession
    end }

HDG.Actions:Register{ name = "GOBLIN_SET_EXPANSION",
    persists = false, combatUnsafe = false,
    invalidates = { "session.ui.mogul.goblin.expansion" },
    reduce = function(state, payload)
        -- Toggle-to-clear: re-clicking the active expansion clears the filter ("").
        local cur = state.session.ui.mogul.goblin.expansion
        state.session.ui.mogul.goblin.expansion = (cur == payload.expansion) and "" or payload.expansion
    end }

HDG.Actions:Register{ name = "GOBLIN_SET_SEARCH",
    persists = false, combatUnsafe = false, noisy = true,
    invalidates = { "session.ui.mogul.goblin.search" },
    reduce = function(state, payload)
        state.session.ui.mogul.goblin.search    = payload.query
    end }

HDG.Actions:Register{ name = "GOBLIN_SET_KNOWLEDGE",
    persists = false, combatUnsafe = false, 
    invalidates = { "session.ui.mogul.goblin.knowledge" },
    reduce = function(state, payload)
        state.session.ui.mogul.goblin.knowledge = payload.mode
    end }

HDG.Actions:Register{ name = "GOBLIN_SET_QUEUE",
    persists = false, combatUnsafe = false, 
    invalidates = { "session.ui.mogul.goblin.queue" },
    reduce = function(state, payload)
        state.session.ui.mogul.goblin.queue     = payload.mode
    end }

HDG.Actions:Register{ name = "GOBLIN_TOGGLE_AUCTIONS",
    persists = false, combatUnsafe = false,
    invalidates = { "session.ui.mogul.goblin.auctionsOnly" },
    reduce = function(state, payload)
        local g = state.session.ui.mogul.goblin
        _toggleBool(g, "auctionsOnly")
    end }

HDG.Actions:Register{ name = "GOBLIN_TOGGLE_HAVE_LUMBER",
    persists = false, combatUnsafe = false,
    invalidates = { "session.ui.mogul.goblin.haveLumber" },
    reduce = function(state, payload)
        local g = state.session.ui.mogul.goblin
        _toggleBool(g, "haveLumber")
    end }

HDG.Actions:Register{ name = "GOBLIN_TOGGLE_ROW_EXPAND",
    persists = false, combatUnsafe = false, 
    invalidates = { "session.ui.mogul.goblin.expandedItemID" },
    reduce = function(state, payload)
        -- Click row: toggle expansion. Same itemID as currently expanded
        -- collapses; different/new itemID switches the detail panel to it.
        local g = state.session.ui.mogul.goblin
        if g.expandedItemID == payload.itemID then
            g.expandedItemID = nil
        else
            g.expandedItemID = payload.itemID
        end
    end }

HDG.Actions:Register{ name = "GOBLIN_SET_SORT",
    persists = false, combatUnsafe = false, 
    invalidates = { "session.ui.mogul.goblin.sortCol",
                            "session.ui.mogul.goblin.sortDir" },
    reduce = function(state, payload)
        -- Click on header: same column flips direction, new column resets
        -- to the column's natural-desc default (most useful first sort).
        -- Name column defaults to ascending (alphabetical reads better).
        local g = state.session.ui.mogul.goblin
        local col = payload.col
        if g.sortCol == col then
            g.sortDir = (g.sortDir == "desc") and "asc" or "desc"
        else
            g.sortCol = col
            g.sortDir = (col == "name" or col == "lumber") and "asc" or "desc"
        end

    -- ===== Recipes tab session UI ================================
    end }
