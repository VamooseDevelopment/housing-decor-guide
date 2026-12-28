-- HDG actions: the Companion window.
-- Reducers only; the state they write is built in HDGR_Store.lua.

HDG = HDG or {}

local _toggleSetMember = HDG.StoreShared.ToggleSetMember

HDG.Actions:Register{ name = "COMPANION_TOGGLE",
    persists = false, combatUnsafe = false, 
    invalidates = { "session.ui.companion.windowShown" },
    reduce = function(state, payload)
        state.session.ui.companion.windowShown =
            not state.session.ui.companion.windowShown
    end }

HDG.Actions:Register{ name = "COMPANION_SET_MODE",
    persists = false, combatUnsafe = false,
    invalidates = { "session.ui.companion.mode", "session.ui.companion.selectedItemID",
                    "session.ui.companion.pickerOpen", "session.ui.companion.lastPick" },
    reduce = function(state, payload)
        -- Each mode keeps the list last picked there (different collection sets);
        -- a mode never visited opens with nothing picked and the controller
        -- picks its first list.
        local ui = state.session.ui.companion
        ui.lastPick[ui.mode] = ui.selectedItemID
        ui.mode = payload.mode
        ui.selectedItemID = ui.lastPick[payload.mode]
        ui.pickerOpen = false
    end }

-- Picking a list (picker row or the prev / next arrows) shows it and closes the
-- picker. keepOpen leaves it open: a Catalog category with subcategories opens
-- them in the picker, so the player can go on to one.
HDG.Actions:Register{ name = "COMPANION_SELECT_ITEM",
    persists = false, combatUnsafe = false,
    invalidates = { "session.ui.companion.selectedItemID", "session.ui.companion.pickerOpen" },
    reduce = function(state, payload)
        if not payload.keepOpen then state.session.ui.companion.pickerOpen = false end
        state.session.ui.companion.selectedItemID = payload.itemID
    end }

HDG.Actions:Register{ name = "COMPANION_TOGGLE_COST",
    persists = true, combatUnsafe = false,
    invalidates = { "account.ui.companion.showCost" },
    reduce = function(state, payload)
        state.account.ui.companion.showCost =
            not state.account.ui.companion.showCost
    end }

HDG.Actions:Register{ name = "COMPANION_TOGGLE_OWNED_ONLY",
    persists = true, combatUnsafe = false,
    invalidates = { "account.ui.companion.ownedOnly" },
    reduce = function(state, payload)
        state.account.ui.companion.ownedOnly =
            not state.account.ui.companion.ownedOnly
    end }

-- Tile size and columns: the steppers clamp and step in the controller; the
-- reducer stores the value it is handed. Saved, so the grid opens as left.
HDG.Actions:Register{ name = "COMPANION_SET_TILE_SIZE",
    persists = true, combatUnsafe = false,
    invalidates = { "account.ui.companion.tileSize" },
    reduce = function(state, payload)
        state.account.ui.companion.tileSize = payload.size
    end }

HDG.Actions:Register{ name = "COMPANION_SET_COLUMNS",
    persists = true, combatUnsafe = false,
    invalidates = { "account.ui.companion.columns" },
    reduce = function(state, payload)
        state.account.ui.companion.columns = payload.columns
    end }

HDG.Actions:Register{ name = "COMPANION_TOGGLE_PICKER",
    persists = false, combatUnsafe = false,
    retainsScroll = true,  -- opening the picker over the grid must not move the grid under it
    invalidates = { "session.ui.companion.pickerOpen" },
    reduce = function(state, payload)
        state.session.ui.companion.pickerOpen = not state.session.ui.companion.pickerOpen
    end }

HDG.Actions:Register{ name = "COMPANION_SET_POSITION",
    persists = true, combatUnsafe = false,
            invalidates = { "account.ui.companion.window" },
    reduce = function(state, payload)
        state.account.ui.companion.window.x = payload.x
        state.account.ui.companion.window.y = payload.y
    end }

HDG.Actions:Register{ name = "COMPANION_SET_LAUNCHER_POSITION",
    persists = true, combatUnsafe = false,
            invalidates = { "account.ui.companion.launcher" },
    reduce = function(state, payload)
        state.account.ui.companion.launcher.x = payload.x
        state.account.ui.companion.launcher.y = payload.y
    end }

HDG.Actions:Register{ name = "COMPANION_TOGGLE_GROUP",
    persists = true,  combatUnsafe = false,  -- writes account.ui -> must QueueSave
    retainsScroll = true,  -- folding a group halfway down must not yank the sidebar to the top
    invalidates = function(action) return { HDG.Paths.Join("account.ui.companion.collapsedGroups", action.payload.key) } end,
    reduce = function(state, payload)
        -- Sparse set, present = folded; the Companion's own set, deliberately not Browse's.
        _toggleSetMember(state.account.ui.companion.collapsedGroups, payload.key)
    end }
