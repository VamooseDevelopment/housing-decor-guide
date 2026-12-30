-- HDG actions: Recipe Sources: its filters, the folds of its list, the box along the foot.
-- Reducers only; the state they write is built in HDGR_Store.lua.

HDG = HDG or {}

local _toggleSetMember = HDG.StoreShared.ToggleSetMember
local _toggleBool      = HDG.StoreShared.ToggleBool
local RF = HDG.RecipeFilters

HDG.Actions:Register{ name = "RS_TOGGLE_FILTER",
    persists = false, combatUnsafe = false,
    invalidates = { "session.ui.recipeSources.ticks" },
    reduce = function(state, payload) RF.Toggle(state.session.ui.recipeSources.ticks, payload.tick) end }

HDG.Actions:Register{ name = "RS_TOGGLE_UNLEARNED",
    persists = false, combatUnsafe = false,
    invalidates = { "session.ui.recipeSources.unlearned" },
    reduce = function(state) _toggleBool(state.session.ui.recipeSources, "unlearned") end }

HDG.Actions:Register{ name = "RS_TOGGLE_CURRENT_ZONE",
    persists = false, combatUnsafe = false,
    invalidates = { "session.ui.recipeSources.inCurrentZone" },
    reduce = function(state) _toggleBool(state.session.ui.recipeSources, "inCurrentZone") end }

HDG.Actions:Register{ name = "RS_CLEAR_FILTERS",
    persists = false, combatUnsafe = false,
    invalidates = { "session.ui.recipeSources.ticks", "session.ui.recipeSources.searchQuery",
                    "session.ui.recipeSources.unlearned", "session.ui.recipeSources.inCurrentZone" },
    reduce = function(state, payload)
        local rs = state.session.ui.recipeSources
        if payload.menu then return RF.ClearGroup(rs.ticks, payload.menu) end
        rs.ticks, rs.searchQuery = {}, ""
        rs.unlearned, rs.inCurrentZone = false, false
    end }

HDG.Actions:Register{ name = "RS_TOGGLE_GROUP",
    persists = false, combatUnsafe = false, retainsScroll = true,   -- a fold is clicked mid-list
    invalidates = { "session.ui.recipeSources.collapsed" },
    reduce = function(state, payload)
        _toggleSetMember(state.session.ui.recipeSources.collapsed, payload.key)
    end }

local RS_PICK_PATHS = {
    "session.ui.recipeSources.viewMode",
    "session.ui.recipeSources.selectedItemID", "session.ui.recipeSources.selectedPlaceKey",
    "session.ui.recipeSources.selectedTeacherKey", "session.ui.recipeSources.selectedTeachItemID",
}
local RS_PICK_UNFOLD_PATHS = { "session.ui.recipeSources.collapsed", unpack(RS_PICK_PATHS) }

-- One recipe, or one teacher with a recipe of theirs. By Recipe names the place it is learned
-- at (nil = its first); By Teacher the recipe picked among theirs (nil = their first).
HDG.Actions:Register{ name = "RS_SELECT",
    persists = false, combatUnsafe = false,
    -- The folds only when it opens one: both lists read them, and a click on a row must
    -- leave its list (and its scroll) alone.
    invalidates = function(action)
        return action.payload.unfold and RS_PICK_UNFOLD_PATHS or RS_PICK_PATHS
    end,
    reduce = function(state, payload)
        local rs = state.session.ui.recipeSources
        rs.viewMode = payload.viewMode
        if payload.unfold then rs.collapsed[payload.unfold] = nil end
        if payload.viewMode == "recipe" then
            rs.selectedItemID, rs.selectedPlaceKey = payload.itemID, payload.placeKey
        else
            rs.selectedTeacherKey, rs.selectedTeachItemID = payload.teacherKey, payload.itemID
        end
    end }

HDG.Actions:Register{ name = "RS_TOGGLE_PICK",
    persists = true, combatUnsafe = false,
    invalidates = { "account.ui.recipeSources.pickFolded" },
    reduce = function(state) _toggleBool(state.account.ui.recipeSources, "pickFolded") end }
