-- HDG actions: the Removalist.
-- Reducers only; the state they write is built in HDGR_Store.lua.

HDG = HDG or {}

HDG.Actions:Register{ name = "REMOVALIST_PICK_PLOT",
    persists = false, combatUnsafe = false,
            invalidates = { "session.ui.removalist.sourcePlot", "session.ui.removalist.targetPlot" },
    reduce = function(state, payload)
        -- Two-click cycle: 1st pick -> source, 2nd (distinct) -> target, else restart.
        local r    = state.session.ui.removalist
        local plot = payload.plot
        if not r.sourcePlot then
            r.sourcePlot = plot
        elseif not r.targetPlot and plot ~= r.sourcePlot then
            r.targetPlot = plot
        else
            r.sourcePlot, r.targetPlot = plot, nil
        end
    end }

HDG.Actions:Register{ name = "REMOVALIST_SWAP",
    persists = false, combatUnsafe = false,
            invalidates = { "session.ui.removalist.sourcePlot", "session.ui.removalist.targetPlot" },
    reduce = function(state, payload)
        local r = state.session.ui.removalist
        r.sourcePlot, r.targetPlot = r.targetPlot, r.sourcePlot
    end }

HDG.Actions:Register{ name = "REMOVALIST_CLEAR",
    persists = false, combatUnsafe = false,
            invalidates = { "session.ui.removalist.sourcePlot", "session.ui.removalist.targetPlot" },
    reduce = function(state, payload)
        local r = state.session.ui.removalist
        r.sourcePlot, r.targetPlot = nil, nil
    end }

HDG.Actions:Register{ name = "REMOVALIST_SET_LETTER_FILTER",
    persists = false, combatUnsafe = false,
            invalidates = { "session.ui.removalist.letterFilter" },
    reduce = function(state, payload)
        -- nil payload (refresh) or re-clicking the active letter clears; else set.
        local r = state.session.ui.removalist
        local l = payload.letter
        if l == nil or r.letterFilter == l then r.letterFilter = nil else r.letterFilter = l end
    end }

HDG.Actions:Register{ name = "REMOVALIST_SET_PLOT",
    persists = false, combatUnsafe = false,
            invalidates = { "session.ui.removalist.sourcePlot", "session.ui.removalist.targetPlot" },
    reduce = function(state, payload)
        -- Map-click selection: the Source map sets source, the Target map sets target.
        local r = state.session.ui.removalist
        if payload.role == "source" then r.sourcePlot = payload.plot
        elseif payload.role == "target" then r.targetPlot = payload.plot end
    end }

HDG.Actions:Register{ name = "REMOVALIST_SET_FACTION",
    persists = false, combatUnsafe = false,
            invalidates = { "session.ui.removalist.faction",
                            "session.ui.removalist.sourcePlot", "session.ui.removalist.targetPlot" },
    reduce = function(state, payload)
        -- A plot number names a different plot on the other faction's map, with its
        -- own letter, so picks kept across a switch read as a wrong move and a wrong
        -- turn. A switch clears both (owner ruling 2026-10-31); re-picking the same
        -- faction is no switch and keeps them. The letter filter stays: both maps
        -- use the same A-D letters.
        local r = state.session.ui.removalist
        if payload.faction ~= r.faction then r.sourcePlot, r.targetPlot = nil, nil end
        r.faction = payload.faction
    end }
