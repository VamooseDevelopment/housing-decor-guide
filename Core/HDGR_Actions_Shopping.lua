-- HDG actions: shopping lists.
-- Reducers only; the state they write is built in HDGR_Store.lua.

HDG = HDG or {}

local _toggleBool = HDG.StoreShared.ToggleBool
local _toggleSetMember = HDG.StoreShared.ToggleSetMember
local DeleteShoppingList = HDG.StoreShared.DeleteShoppingList

-- =====================================================================
-- Shopping list
-- =====================================================================

HDG.Actions:Register{ name = "SHOPPING_WIDGET_TOGGLE",
    persists = true, combatUnsafe = false,
            invalidates = { "account.ui.shoppingWidgetShown" },
    reduce = function(state, payload)
        state.account.ui.shoppingWidgetShown =
            not (state.account.ui.shoppingWidgetShown == true)
    end }

HDG.Actions:Register{ name = "SHOPPING_LIST_CREATE",
    persists = true, combatUnsafe = false,
            invalidates = { "account.vendorShoppingLists", "account.activeShoppingListId",
                            "account.shoppingListSeq" },
    reduce = function(state, payload)
        state.account.shoppingListSeq = state.account.shoppingListSeq + 1
        local id = "L" .. tostring(state.account.shoppingListSeq)
        state.account.vendorShoppingLists[id] = {
            name      = type(payload.name) == "string" and payload.name or ("List " .. id),
            items     = {},
            meta      = {},
            createdAt = _G.time(),  -- exception(boundary): wall-clock stamp
        }
        -- Auto-activate the first list created (HDG parity).
        if state.account.activeShoppingListId == "" then
            state.account.activeShoppingListId = id
        end
    end }

HDG.Actions:Register{ name = "SHOPPING_LIST_DELETE",
    persists = true, combatUnsafe = false,
            invalidates = { "account.vendorShoppingLists", "account.activeShoppingListId",
                            "account.shoppingListSeq" },
    reduce = function(state, payload)
        DeleteShoppingList(state.account, payload.id)
    end }

HDG.Actions:Register{ name = "SHOPPING_LIST_RENAME",
    persists = true, combatUnsafe = false,
            invalidates = { "account.vendorShoppingLists" },
    reduce = function(state, payload)
        local list = state.account.vendorShoppingLists[payload.id]
        if list then list.name = tostring(payload.name or list.name) end
    end }

HDG.Actions:Register{ name = "SHOPPING_LIST_ACTIVATE",
    persists = true, combatUnsafe = false,
            invalidates = { "account.activeShoppingListId" },
    reduce = function(state, payload)
        if state.account.vendorShoppingLists[payload.id] then
            state.account.activeShoppingListId = payload.id
        end
    end }

HDG.Actions:Register{ name = "SHOPPING_LIST_CLEAR",
    persists = true, combatUnsafe = false,
            invalidates = { "account.vendorShoppingLists" },
    reduce = function(state, payload)
        local list = state.account.vendorShoppingLists[payload.id]
        if list then list.items = {} end
    end }

HDG.Actions:Register{ name = "SHOPPING_TOGGLE_EXPANDED",
    persists = false, combatUnsafe = false, 
    invalidates = { "session.ui.shoppingList.expanded" },
    reduce = function(state, payload)
        -- Flip a collapse flag (true = COLLAPSED). wishList is a scalar; zones/vendors are maps
        -- keyed by zoneName / npcID. Reducer owns the flip; the view dispatches only which bucket
        -- + key. (Replaces the controller's read-clone-flip-write _patchExpanded.)
        local e = state.session.ui.shoppingList.expanded
        if payload.bucket == "wishList" or payload.bucket == "ahList" then
            _toggleBool(e, payload.bucket)
        elseif payload.bucket and payload.key ~= nil then
            local b = e[payload.bucket]
            _toggleSetMember(b, payload.key)
        end
    end }

local function _addShoppingItem(state, payload)
    local listID = payload.listID or state.account.activeShoppingListId
    local list = state.account.vendorShoppingLists[listID]
    if list then
        -- Coalesce: same (itemID, npcID) tuple bumps qty instead of
        -- producing a duplicate row.
        local merged
        for _, entry in ipairs(list.items) do
            if entry.itemID == payload.itemID and entry.npcID == payload.npcID then
                entry.qty = (entry.qty or 1) + (payload.qty or 1)
                merged = true
                break
            end
        end
        if not merged then
            list.items[#list.items + 1] = {
                itemID  = payload.itemID,
                npcID   = payload.npcID,   -- nil = wishlist
                qty     = payload.qty or 1,  -- exception(boundary): Shopping ADD may omit qty default-1
                addedAt = time(),
            }
        end
    end
end

HDG.Actions:Register{ name = "SHOPPING_ITEM_ADD",
    persists = true, combatUnsafe = false,
    invalidates = { "account.vendorShoppingLists" },
    reduce = _addShoppingItem }

-- One of each onto the active list, in one step (as CRAFT_QUEUE_ADD_ALL).
HDG.Actions:Register{ name = "SHOPPING_ITEMS_ADD",
    persists = true, combatUnsafe = false,
    invalidates = { "account.vendorShoppingLists" },
    reduce = function(state, payload)
        for _, itemID in ipairs(payload.itemIDs) do
            _addShoppingItem(state, { itemID = itemID })
        end
    end }

HDG.Actions:Register{ name = "SHOPPING_ITEM_REMOVE",
    persists = true, combatUnsafe = false,
            invalidates = { "account.vendorShoppingLists" },
    reduce = function(state, payload)
        local listID = payload.listID or state.account.activeShoppingListId
        local list = state.account.vendorShoppingLists[listID]
        if list then
            for i, entry in ipairs(list.items) do
                if entry.itemID == payload.itemID and entry.npcID == payload.npcID then
                    table.remove(list.items, i)
                    break
                end
            end
        end
    end }

HDG.Actions:Register{ name = "SHOPPING_ITEM_SET_QTY",
    persists = true, combatUnsafe = false,
            invalidates = { "account.vendorShoppingLists" },
    reduce = function(state, payload)
        local listID = payload.listID or state.account.activeShoppingListId
        local list = state.account.vendorShoppingLists[listID]
        if list then
            for _, entry in ipairs(list.items) do
                if entry.itemID == payload.itemID and entry.npcID == payload.npcID then
                    entry.qty = math.max(1, math.floor(tonumber(payload.qty) or 1))  -- exception(boundary): string-input qty from EditBox
                    break
                end
            end
        end
    end }

HDG.Actions:Register{ name = "SHOPPING_ITEM_ADJUST_QTY",
    persists = true, combatUnsafe = false,
            invalidates = { "account.vendorShoppingLists" },
    reduce = function(state, payload)
        -- Relative delta applied to CURRENT state, so rapid +/- clicks accumulate:
        -- the row buttons can't snapshot qty (re-render is deferred a frame, so a
        -- captured absolute qty collides). Remove-at-zero lives here, not the
        -- controller, so the whole transition is atomic.
        local listID = payload.listID or state.account.activeShoppingListId
        local list = state.account.vendorShoppingLists[listID]
        if list then
            for i, entry in ipairs(list.items) do
                if entry.itemID == payload.itemID and entry.npcID == payload.npcID then
                    local nextQty = (entry.qty or 1) + payload.delta  -- exception(boundary): legacy shopping entry pre-qty
                    if nextQty <= 0 then
                        table.remove(list.items, i)
                    else
                        entry.qty = nextQty
                    end
                    break
                end
            end
        end
    end }

-- A merchant purchase LANDED (MerchantObserver's purchase credit): take it off
-- the ACTIVE list -- the one on screen. An item can sit on several lists, and the
-- list being shopped from is the one that was bought against. Entries match on
-- itemID alone: the merchant's npcID is never read (a secret at instanced
-- vendors), and the item may be listed under another vendor or as a wish. List
-- order, until the bought quantity is used up; an entry at 0 is removed.
HDG.Actions:Register{ name = "SHOPPING_ITEM_PURCHASED",
    persists = true, combatUnsafe = false,
            invalidates = { "account.vendorShoppingLists" },
    reduce = function(state, payload)
        local list = state.account.vendorShoppingLists[state.account.activeShoppingListId]
        if not list then return end   -- exception(nullable): no list is active
        local left, i = payload.qty, 1
        while left > 0 and i <= #list.items do
            local entry = list.items[i]
            local have = entry.qty or 1   -- exception(boundary): legacy shopping entry pre-qty
            if entry.itemID ~= payload.itemID then
                i = i + 1
            elseif have <= left then
                left = left - have
                table.remove(list.items, i)
            else
                entry.qty = have - left
                left = 0
            end
        end
    end }

-- Resolve one npcID-less wishlist entry to `npc`: merge into an existing
-- (itemID, npcID) vendor row if one exists (coalesce, mirroring ITEM_ADD) and
-- drop the entry, else stamp the npcID onto it. Caller walks high->low so the
-- removed index stays valid.
local function _resolveVendorForEntry(list, i, entry, npc)
    local mergeInto
    for _, other in ipairs(list.items) do
        if other ~= entry and other.itemID == entry.itemID and other.npcID == npc then
            mergeInto = other; break
        end
    end
    if mergeInto then
        mergeInto.qty = (mergeInto.qty or 1) + (entry.qty or 1)
        table.remove(list.items, i)
    else
        entry.npcID = npc
    end
end

HDG.Actions:Register{ name = "SHOPPING_RESOLVE_VENDORS",
    persists = true, combatUnsafe = false,
            invalidates = { "account.vendorShoppingLists" },
    reduce = function(state, payload)
        -- Persist resolved vendor npcIDs onto wishlist (npcID-less) entries so they
        -- bucket under their vendor + travel with Export. resolutions = {[itemID]=npcID}.
        -- Walk high->low: a resolved row that collides with an existing (itemID, npcID)
        -- vendor row merges its qty in and is removed (coalesce, mirroring ITEM_ADD).
        local list = state.account.vendorShoppingLists[payload.listID]
        if not list then return end
        local res = payload.resolutions
        for i = #list.items, 1, -1 do
            local entry = list.items[i]
            local npc = res[entry.itemID]   -- resolved vendor for this itemID, or nil
            -- Applies to entries that ALREADY carry an npcID, not just blanks:
            -- flipping the neighborhood toggle has to move a list that was
            -- resolved under the old preference, or the setting would only ever
            -- affect the next import. The CALLER decides what is safe to move
            -- (ShoppingController's _mayMove), so a vendor picked anywhere else stands.
            if npc and npc ~= entry.npcID then
                _resolveVendorForEntry(list, i, entry, npc)
            end
        end

    -- =========================================================================
    -- Catalog lifecycle
    -- =========================================================================
    end }

HDG.Actions:Register{ name = "SHOPPING_SET_LIST_HEIGHT",
    persists = true, combatUnsafe = false,
            invalidates = { "account.ui.shoppingListHeight" },
    reduce = function(state, payload)
        state.account.ui.shoppingListHeight = payload.height
    end }

HDG.Actions:Register{ name = "SHOPPING_SET_NEIGHBORHOOD",
    persists = true, combatUnsafe = false,
            invalidates = { "account.ui.shoppingNeighborhood" },
    reduce = function(state, payload)
        -- Preference only. The npcIDs already stored on the lists are rewritten
        -- by ShoppingController's enrich pass, which subscribes to this action --
        -- it needs the catalog and VendorAugment to find the twin vendor, and
        -- neither belongs in a reducer.
        state.account.ui.shoppingNeighborhood = payload.value
    end }

-- Append " (2)" / " (3)" ... to a list name that already exists, so the
-- switcher dropdown never shows two indistinguishable entries.
local function _uniqueShoppingListName(lists, name, exceptID)
    name = (type(name) == "string" and name ~= "" and name) or "Imported list"
    local taken = {}
    for id, list in pairs(lists) do
        if id ~= exceptID and list.name then taken[list.name] = true end
    end
    if not taken[name] then return name end
    local n = 2
    while taken[name .. " (" .. n .. ")"] do n = n + 1 end
    return name .. " (" .. n .. ")"
end

HDG.Actions:Register{ name = "SHOPPING_LIST_IMPORT",
    persists = true, combatUnsafe = false,
            invalidates = { "account.vendorShoppingLists", "account.activeShoppingListId",
                            "account.shoppingListSeq" },
    reduce = function(state, payload)
        -- HDG.ShoppingCodec.Decode returns a sanitized list record or nil
        -- on garbage / format-mismatch / wrong magic header. Strict call --
        -- ShoppingCodec is TOC-load-order guaranteed (Modules/ loads before
        -- any user-driven action fires).
        local decoded = HDG.ShoppingCodec.Decode(payload.encoded)
        if decoded then
            -- A list HDG builds itself (the public API) names it as given. The
            -- share string carries ASCII only -- its rule for a string pasted in
            -- from outside, which stays -- and would strip an accented or
            -- Cyrillic house name. Numbered below like any other name.
            if payload.name then decoded.name = payload.name end
            local lists = state.account.vendorShoppingLists
            -- Re-import of the SAME source collection (matched by meta.url) replaces
            -- that list in place -- keeps its id so it stays active/selected -- rather
            -- than stacking an indistinguishable duplicate. A genuinely different list
            -- that happens to share a name is auto-numbered instead.
            local url = decoded.meta and decoded.meta.url
            local existingID
            if url and url ~= "" then
                for id, list in pairs(lists) do
                    if list.meta and list.meta.url == url then existingID = id; break end
                end
            end
            if existingID then
                -- Exclude the list we're replacing from the name-collision check
                -- (its own old name shouldn't force a "(2)"), but still number if
                -- the re-import's name now clashes with a DIFFERENT list.
                decoded.name = _uniqueShoppingListName(lists, decoded.name, existingID)
                lists[existingID] = decoded
                state.account.activeShoppingListId = existingID
            else
                decoded.name = _uniqueShoppingListName(lists, decoded.name)
                state.account.shoppingListSeq = state.account.shoppingListSeq + 1
                local id = "L" .. tostring(state.account.shoppingListSeq)
                lists[id] = decoded
                state.account.activeShoppingListId = id
            end
        end
    end }
