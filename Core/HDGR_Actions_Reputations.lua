-- HDG actions: Reputations: its filters, the folds of its list, the box along the foot.
-- Reducers only; the state they write is built in HDGR_Store.lua.

HDG = HDG or {}

local _toggleSetMember = HDG.StoreShared.ToggleSetMember
local _toggleBool      = HDG.StoreShared.ToggleBool
local RF = HDG.RepFilters

HDG.Actions:Register{ name = "REP_TOGGLE_FILTER",
    persists = false, combatUnsafe = false,
    invalidates = { "session.ui.reputations.ticks" },
    reduce = function(state, payload) RF.Toggle(state.session.ui.reputations.ticks, payload.tick) end }

HDG.Actions:Register{ name = "REP_TOGGLE_CAN_BUY",
    persists = false, combatUnsafe = false,
    invalidates = { "session.ui.reputations.canBuy" },
    reduce = function(state) _toggleBool(state.session.ui.reputations, "canBuy") end }

HDG.Actions:Register{ name = "REP_TOGGLE_NEED_REP",
    persists = false, combatUnsafe = false,
    invalidates = { "session.ui.reputations.needRep" },
    reduce = function(state) _toggleBool(state.session.ui.reputations, "needRep") end }

HDG.Actions:Register{ name = "REP_TOGGLE_MY_FACTION",
    persists = false, combatUnsafe = false,
    invalidates = { "session.ui.reputations.myFaction" },
    reduce = function(state) _toggleBool(state.session.ui.reputations, "myFaction") end }

HDG.Actions:Register{ name = "REP_CLEAR_FILTERS",
    persists = false, combatUnsafe = false,
    invalidates = { "session.ui.reputations.ticks", "session.ui.reputations.searchQuery", "session.ui.reputations.canBuy",
                    "session.ui.reputations.needRep", "session.ui.reputations.myFaction" },
    reduce = function(state, payload)
        local ui = state.session.ui.reputations
        if payload.menu then return RF.ClearGroup(ui.ticks, payload.menu) end
        ui.ticks, ui.searchQuery = {}, ""
        ui.canBuy, ui.needRep, ui.myFaction = false, false, false
    end }

HDG.Actions:Register{ name = "REP_TOGGLE_GROUP",
    persists = false, combatUnsafe = false, retainsScroll = true,   -- a fold is clicked mid-list
    invalidates = { "session.ui.reputations.collapsed" },
    reduce = function(state, payload) _toggleSetMember(state.session.ui.reputations.collapsed, payload.key) end }

-- A reputation; one of what it sells (nil = the first worth showing); one of those who sell
-- that (nil = the first of this character's own side). `row`: the list row it was picked from.
HDG.Actions:Register{ name = "REP_SELECT",
    persists = false, combatUnsafe = false,
    invalidates = { "session.ui.reputations.selected", "session.ui.reputations.selectedRow",
                    "session.ui.reputations.selectedItem", "session.ui.reputations.selectedVendor" },
    reduce = function(state, payload)
        local ui = state.session.ui.reputations
        ui.selected, ui.selectedRow = payload.rep, payload.row
        ui.selectedItem, ui.selectedVendor = payload.item, payload.vendor
    end }

HDG.Actions:Register{ name = "REP_TOGGLE_PICK",
    persists = true, combatUnsafe = false,
    invalidates = { "account.ui.reputations.pickFolded" },
    reduce = function(state) _toggleBool(state.account.ui.reputations, "pickFolded") end }
