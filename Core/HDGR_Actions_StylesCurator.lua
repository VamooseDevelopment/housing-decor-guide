-- HDG actions: the Style Curator: filters, picks, moves and undo.
-- Reducers only; the state they write is built in HDGR_Store.lua.

HDG = HDG or {}

HDG.Actions:Register{ name = "STYLES_CURATOR_SET_SOURCE",
    persists = false, combatUnsafe = false, 
    invalidates = { "session.ui.styles.curator.sourceMode",
                                               "session.ui.styles.curator.selectedItems",
                                               "session.ui.styles.curator.selectedCount" },
    reduce = function(state, payload)
        state.session.ui.styles.curator.sourceMode = payload.mode
        -- Selection clears when the source changes (selected itemIDs are
        -- meaningless in a different source view).
        state.session.ui.styles.curator.selectedItems = {}
        state.session.ui.styles.curator.selectedCount = 0
    end }

HDG.Actions:Register{ name = "STYLES_CURATOR_TOGGLE_TAG",
    persists = false, combatUnsafe = false,
    invalidates = { "session.ui.styles.curator.tagFilter" },
    reduce = function(state, payload)
        local ticked = state.session.ui.styles.curator.tagFilter
        ticked[payload.tag] = not ticked[payload.tag] or nil
    end }

HDG.Actions:Register{ name = "STYLES_CURATOR_CLEAR_TAGS",
    persists = false, combatUnsafe = false,
    invalidates = { "session.ui.styles.curator.tagFilter" },
    reduce = function(state) state.session.ui.styles.curator.tagFilter = {} end }

HDG.Actions:Register{ name = "STYLES_CURATOR_SET_SEARCH",
    persists = false, combatUnsafe = false, noisy = true,
    invalidates = { "session.ui.styles.curator.searchQuery" },
    reduce = function(state, payload)
        state.session.ui.styles.curator.searchQuery = payload.text
    end }

HDG.Actions:Register{ name = "STYLES_CURATOR_SET_CATEGORY",
    persists = false, combatUnsafe = false, 
    invalidates = { "session.ui.styles.curator.focusedCategoryID",
                                                "session.ui.styles.curator.focusedSubcategoryID" },
    reduce = function(state, payload)
        -- nil categoryID = the "All" icon (clears the filter). Subcategory always
        -- resets when the major category changes -- its list is derived from the
        -- focused category, so a carried-over value would point at a gone subcat.
        state.session.ui.styles.curator.focusedCategoryID    = payload.categoryID
        state.session.ui.styles.curator.focusedSubcategoryID = nil
    end }

HDG.Actions:Register{ name = "STYLES_CURATOR_SET_SUBCATEGORY",
    persists = false, combatUnsafe = false, 
    invalidates = { "session.ui.styles.curator.focusedSubcategoryID" },
    reduce = function(state, payload)
        state.session.ui.styles.curator.focusedSubcategoryID = payload.subcategoryID
    end }

HDG.Actions:Register{ name = "STYLES_CURATOR_TOGGLE_SELECT",
    persists = false, combatUnsafe = false, retainsScroll = true,
    invalidates = { "session.ui.styles.curator.selectedItems",
                                                "session.ui.styles.curator.selectedCount" },
    reduce = function(state, payload)
        local id = payload.itemID
        if id then
            local cur = state.session.ui.styles.curator
            if cur.selectedItems[id] then
                cur.selectedItems[id] = nil
                cur.selectedCount = (cur.selectedCount or 1) - 1
            else
                cur.selectedItems[id] = true
                cur.selectedCount = (cur.selectedCount or 0) + 1
            end
        end
    end }

HDG.Actions:Register{ name = "STYLES_CURATOR_CLEAR_SELECT",
    persists = false, combatUnsafe = false, retainsScroll = true,
    invalidates = { "session.ui.styles.curator.selectedItems",
                                                "session.ui.styles.curator.selectedCount" },
    reduce = function(state, payload)
        state.session.ui.styles.curator.selectedItems = {}
        state.session.ui.styles.curator.selectedCount = 0
    end }

HDG.Actions:Register{ name = "STYLES_CURATOR_HOVER",
    persists = false, combatUnsafe = false,
            noisy = true, retainsScroll = true,
            invalidates = { "session.ui.styles.curator.hoverItemID" },
    reduce = function(state, payload)
        state.session.ui.styles.curator.hoverItemID = payload.itemID
    end }

HDG.Actions:Register{ name = "STYLES_CURATOR_SELECT_TARGET",
    persists = false, combatUnsafe = false, retainsScroll = true,
    invalidates = { "session.ui.styles.curator.selectedTargetID" },
    reduce = function(state, payload)
        state.session.ui.styles.curator.selectedTargetID = payload.targetID
    end }

HDG.Actions:Register{ name = "STYLES_CURATOR_MOVE",
    persists = false, combatUnsafe = false, 
    invalidates = { "account.collections",
                                               "session.ui.styles.curator.selectedItems",
                                               "session.ui.styles.curator.selectedCount",
                                               "session.ui.styles.curator.recentUndo" },
    reduce = function(state, payload)
        -- Move (or Copy) payload.itemIDs from the active source to the target.
        -- itemIDs is the selection the grid SHOWS (styles.curator.shownSelection),
        -- never the whole selection: a search or category filter can hide a
        -- selected item, and moving what the player can't see sent a bell from
        -- one style to another unseen (Discord 2026-11-27). The selection still
        -- clears in full afterwards. payload.targetID overrides selectedTargetID.
        -- Undo is recorded here so it can reverse without the controller's help.
        local cur = state.session.ui.styles.curator
        local targetID = payload.targetID or cur.selectedTargetID
        local sourceMode = cur.sourceMode
        local isCopy = payload.copy and true or false   -- Copy = add to target, keep in source
        local target = targetID and state.account.collections[targetID]
        if not target then return end
        if #payload.itemIDs == 0 then return end   -- nothing shown is selected: no move, no empty undo row
        target.items = target.items or {}

        -- Source collection (when sourceMode is "style:<id>"); nil for
        -- "unassigned" or "all" -- those modes only ADD to the target.
        -- Copy never removes from source either, regardless of mode.
        local sourceID, sourceColl
        if not isCopy and type(sourceMode) == "string" and sourceMode:sub(1, 6) == "style:" then
            sourceID = sourceMode
            sourceColl = state.account.collections[sourceID]
        end

        local movedIDs = {}
        for _, itemID in ipairs(payload.itemIDs) do
            -- Add to target (dedupe).
            local exists = false
            for _, id in ipairs(target.items) do
                if id == itemID then exists = true; break end
            end
            if not exists then
                target.items[#target.items + 1] = itemID
            end
            -- Remove from source if any (move only; copy leaves sourceColl nil).
            if sourceColl and sourceColl.items then
                for i, id in ipairs(sourceColl.items) do
                    if id == itemID then
                        table.remove(sourceColl.items, i)
                        break
                    end
                end
            end
            movedIDs[#movedIDs + 1] = itemID
        end
        -- Record an undo entry (capped to 20; older entries silently drop).
        -- Copy records from=nil so undo only pulls the items back out of the
        -- target (nothing was removed from a source to restore).
        local undo = cur.recentUndo
        undo[#undo + 1] = {
            action   = isCopy and "copy" or "move",
            from     = sourceID,    -- nil for copy, and for Unassigned / All source
            to       = targetID,
            items    = movedIDs,
            ts       = (_G.time and _G.time()) or 0,
        }
        while #undo > 20 do table.remove(undo, 1) end
        -- Clear selection after a successful move.
        cur.selectedItems = {}
        cur.selectedCount = 0
    end }

-- Curator undo: ONE body, two entry points (the chain's only multi-type
-- branch). UNDO pops the top entry; UNDO_AT pops payload.ord. The old
-- chain's early `return`s skipped notify; block returns no-op-notify
-- instead (benign: no state change, identical repaint).
-- Remove the first occurrence of `value` from array `list` (no-op if absent).
local function _listRemoveValue(list, value)
    for i, v in ipairs(list) do
        if v == value then table.remove(list, i); return end
    end
end

-- Append `value` to array `list` only if not already present.
local function _listAddUnique(list, value)
    for _, v in ipairs(list) do
        if v == value then return end
    end
    list[#list + 1] = value
end

local function _curatorUndoAt(state, ord)
        -- Reverse a single move from the stack.
        -- UNDO     -> pops the topmost entry ("Undo last move" button).
        -- UNDO_AT  -> pops the entry at payload.ord (per-row click in the
        --             RECENT (UNDO) panel).
        -- "from" may be nil (Unassigned source) -- in which case removal
        -- from target is sufficient to put items back in the unassigned set.
        -- Note: undoing an old entry while newer entries above it remain
        -- can leave the moved items in multiple style memberships if the
        -- items were re-moved by those newer entries. That's intentionally
        -- self-recoverable -- the user can resolve via another targeted
        -- undo. The alternative (cascade-undo to clicked row) was felt
        -- to lose user intent ("I clicked ONE row, why did 4 actions undo?").
        local cur = state.session.ui.styles.curator
        local collections = state.account.collections
        if ord < 1 or ord > #cur.recentUndo then return end

        local entry = cur.recentUndo[ord]
        table.remove(cur.recentUndo, ord)
        local target = entry.to and collections[entry.to]
        local source = entry.from and collections[entry.from]
        if target and target.items then
            for _, itemID in ipairs(entry.items or {}) do _listRemoveValue(target.items, itemID) end
        end
        if source then
            source.items = source.items or {}
            for _, itemID in ipairs(entry.items or {}) do _listAddUnique(source.items, itemID) end
        end

    -- ===== 14.4 Smart Set Builder ===========================================
end

HDG.Actions:Register{ name = "STYLES_CURATOR_UNDO",
    persists = false, combatUnsafe = false, 
    invalidates = { "account.collections",
                                               "session.ui.styles.curator.recentUndo" },
    reduce = function(state, payload)
        _curatorUndoAt(state, #state.session.ui.styles.curator.recentUndo)
    end }

HDG.Actions:Register{ name = "STYLES_CURATOR_UNDO_AT",
    persists = false, combatUnsafe = false, 
    invalidates = { "account.collections",
                                               "session.ui.styles.curator.recentUndo" },
    reduce = function(state, payload)
        local ord = payload and payload.ord
        if type(ord) ~= "number" then return end
        _curatorUndoAt(state, ord)
    end }
