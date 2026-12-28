-- HDG actions: Recipe Sources: its filters and groups.
-- Reducers only; the state they write is built in HDGR_Store.lua.

HDG = HDG or {}

local _toggleSetMember = HDG.StoreShared.ToggleSetMember
local _acqToggleFilter = HDG.StoreShared.ToggleFilter

-- Recipe Sources filter axis -> its session.ui.recipeSources set.
local RS_FILTER_SETS = { prof = "profFilter", exp = "expFilter", src = "srcFilter",
                         zone = "zoneFilter", rep = "repFilter", cur = "curFilter" }

HDG.Actions:Register{ name = "RS_TOGGLE_FILTER",
    persists = false, combatUnsafe = false,
    invalidates = function(action)
        local out = {}
        for axis in pairs(action.payload) do
            out[#out + 1] = HDG.Paths.Join("session.ui.recipeSources", RS_FILTER_SETS[axis])
        end
        return out
    end,
    reduce = function(state, payload)
        -- The payload's key is the axis; an unknown axis has no set and errors here.
        local ui = state.session.ui.recipeSources
        for axis, value in pairs(payload) do
            _acqToggleFilter(ui[RS_FILTER_SETS[axis]], value)
        end
    end }

HDG.Actions:Register{ name = "RS_TOGGLE_GROUP",
    persists = false, combatUnsafe = false, retainsScroll = true,   -- a fold is clicked mid-list
    invalidates = { "session.ui.recipeSources.collapsed" },
    reduce = function(state, payload)
        _toggleSetMember(state.session.ui.recipeSources.collapsed, payload.key)
    end }
