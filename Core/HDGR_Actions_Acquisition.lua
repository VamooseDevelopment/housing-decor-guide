-- HDG actions: Shop by Vendor: its filters, the two views of the goods, the box along the foot.
-- Reducers only; the state they write is built in HDGR_Store.lua.

HDG = HDG or {}

local _toggleBool = HDG.StoreShared.ToggleBool
local VF = HDG.VendorFilters

HDG.Actions:Register{ name = "ACQ_SET_ITEMS_VIEW_MODE",
    persists = true, combatUnsafe = false,
    invalidates = { "account.ui.acquisition.itemsViewMode" },
    reduce = function(state, payload)
        local mode = payload.mode
        if mode == "grid" or mode == "list" then
            state.account.ui.acquisition.itemsViewMode = mode
        end
    end }

-- One action for the vendor and what was picked of the last one: the screen is drawn once.
HDG.Actions:Register{ name = "ACQ_SELECT_VENDOR",
    persists = false, combatUnsafe = false,
    invalidates = { "session.ui.acquisition.selectedNpcID", "session.ui.acquisition.selectedVendorName",
                    "session.ui.acquisition.selectedVendorZone", "session.ui.acquisition.selectedItemID",
                    "session.ui.acquisition.selectedRecipeItemID" },
    reduce = function(state, payload)
        local acq = state.session.ui.acquisition
        acq.selectedNpcID, acq.selectedVendorName, acq.selectedVendorZone = payload.npcID, payload.name, payload.zone
        acq.selectedItemID, acq.selectedRecipeItemID = nil, nil
    end }

HDG.Actions:Register{ name = "ACQ_TOGGLE_PICK",
    persists = true, combatUnsafe = false,
    invalidates = { "account.ui.acquisition.pickFolded" },
    reduce = function(state) _toggleBool(state.account.ui.acquisition, "pickFolded") end }

HDG.Actions:Register{ name = "ACQ_TOGGLE_FILTER",
    persists = false, combatUnsafe = false,
    invalidates = { "session.ui.acquisition.ticks" },
    reduce = function(state, payload) VF.Toggle(state.session.ui.acquisition.ticks, payload.tick) end }

HDG.Actions:Register{ name = "ACQ_TOGGLE_UNCOLLECTED",
    persists = false, combatUnsafe = false,
    invalidates = { "session.ui.acquisition.uncollected" },
    reduce = function(state) _toggleBool(state.session.ui.acquisition, "uncollected") end }

HDG.Actions:Register{ name = "ACQ_TOGGLE_CURRENT_ZONE",
    persists = false, combatUnsafe = false,
    invalidates = { "session.ui.acquisition.inCurrentZone" },
    reduce = function(state) _toggleBool(state.session.ui.acquisition, "inCurrentZone") end }

HDG.Actions:Register{ name = "ACQ_CLEAR_FILTERS",
    persists = false, combatUnsafe = false,
    invalidates = { "session.ui.acquisition.ticks", "session.ui.acquisition.searchQuery",
                    "session.ui.acquisition.uncollected", "session.ui.acquisition.inCurrentZone" },
    reduce = function(state, payload)
        local acq = state.session.ui.acquisition
        if payload.menu then return VF.ClearGroup(acq.ticks, payload.menu) end
        acq.ticks, acq.searchQuery = {}, ""
        acq.uncollected, acq.inCurrentZone = false, false
    end }
