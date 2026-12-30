-- HDG.ShoppingController -- the Shopping List window's buttons and menus, and keeping its
-- lists' vendors resolved. What it shows is UI/HDGR_Selectors_ShoppingTrip.lua's; its rows and
-- what they do, UI/HDGR_Controller_ShoppingRows.lua's.

HDG = HDG or {}
HDG.ShoppingController = HDG.ShoppingController or {}

local ShoppingController = HDG.ShoppingController

-- Register at file load (not Wire()) -- callers push to "shopping" before
-- the user visits the Shopping tab, so Wire() may not have run yet.
-- shopping_resolve is the vendor resolve's own line, Debug tab only: the resolve
-- runs a frame after the add or import that woke it, and on the rail its
-- "Resolved vendors" replaced that action's message ("added to shopping list",
-- owner 2026-10-31). The list's vendor headers already show what it did.
if not HDG.Log:HasTag("shopping") then
    HDG.Log:RegisterTags({
        shopping         = { user = true,  level = "info", duration = 3 },
        shopping_resolve = { user = false, level = "debug" },
    })
end

local A = HDG.Constants.ACTIONS

-- ===== Controller lifecycle ====================================================

-- Decode + import an exported list blob (HDG or HDG "HDGVL:1:" format), then
-- log an HDG-style summary. Shared by the Import dialog's onAccept. The codec
-- resolves decorID<->itemID against the catalog observer (Wowhead exports use
-- decorID; HDG exports use decor itemID), so mixed / 3rd-party blobs import clean.
local function _importShoppingList(value)
    local preview = HDG.ShoppingCodec.Decode(value)
    -- Same source collection already present? The import replaces it in place
    -- (dedupe by meta.url) rather than stacking a duplicate -- reflect that in the log.
    local replaced = false
    local url = preview and preview.meta and preview.meta.url
    if url and url ~= "" then
        for _, list in pairs(HDG.Store:GetState().account.vendorShoppingLists) do
            if list.meta and list.meta.url == url then replaced = true; break end
        end
    end
    HDG.Store:Dispatch({ type = A.SHOPPING_LIST_IMPORT, payload = { encoded = value } })
    if preview then
        local src  = (preview.meta and preview.meta.source) or "unknown"
        local desc = (preview.meta and preview.meta.desc)   or preview.name or ""
        local date = HDG.Format.FriendlyDate(preview.meta and preview.meta.date) or ""
        local trailer = desc ~= "" and (" | " .. desc) or ""
        if date ~= "" then trailer = trailer .. " (" .. date .. ")" end
        HDG.Log:Success("shopping",
            ("Imported: %d items | Source: %s%s | %s"):format(
                #preview.items, src, trailer, replaced and "Updated existing list" or "Created as new list"))
        -- Resolve + persist vendor npcIDs on the freshly-imported list (the import
        -- carries the blob's npcIDs verbatim; this fills in the ones it left at 0).
        ShoppingController:_EnrichListVendors(HDG.Store:GetState().account.activeShoppingListId)
    else
        HDG.Log:Warn("shopping",
            "Import failed -- unrecognised format (expected HDGVL:1:...)")
    end
end

-- May an entry that already has a vendor be moved to another one? This is the whole
-- safety rule for re-resolving a list, and there are two moves it allows:
--
--   * Between the housing neighborhoods. 18 merchants stand in both, so it is usually
--     the same person and always the same stock: only which one you walk into changes.
--   * Off the other side's vendor, to one this character can buy from. The list is
--     account-wide, so a character of the other side moves it back the same way.
--
-- An entry pointing at a vendor anywhere else was either bought deliberately from that
-- merchant or is only sold there, and stays put.
local function _mayMove(fromNpc, toNpc, side)
    local Aug  = HDG.StaticData.VendorAugment
    local from, to = Aug:Get(fromNpc), Aug:Get(toNpc)
    if not (from and to) then return false end  -- exception(nullable): vendor not in VendorAugment -- unroutable, so not ours to move
    local N = HDG.Constants.NEIGHBORHOOD_MAP_IDS
    if N[from.mapID] and N[to.mapID] then return true end
    local OtherSide = HDG.VendorRank.OtherSide
    return OtherSide(from.faction, side) and not OtherSide(to.faction, side)
end

-- Resolve + persist vendor npcIDs for a list's entries, so vendor-buyable items
-- leave "Not sold by a vendor", bucket under their vendor, and carry the npcID into
-- Export. Items with no catalog vendor (crafted / drops / quests / achievements)
-- resolve to nothing and correctly stay there. No-op until the catalog
-- has swept (sweepGeneration 0 = no baked vendors yet).
--
-- Runs for entries that ALREADY have a vendor too, not only blanks: flipping the
-- neighborhood toggle, or logging in on the other side, has to move a list that was
-- resolved before it. `_mayMove` is what keeps that from touching anything else on
-- the list.
function ShoppingController:_EnrichListVendors(listID)
    local state = HDG.Store:GetState()
    if state.session.resolvers.catalog.tick == 0 then return end  -- exception(nullable): catalog not swept yet
    local list = listID and state.account.vendorShoppingLists[listID] or nil
    if not list then return end  -- exception(nullable): list may be missing/empty
    local prefFaction  = HDG.Selectors:Call("shopping.neighborhood", state, {})
    local preferredMap = prefFaction
        and HDG.Constants.NEIGHBORHOOD_MAP_BY_FACTION[prefFaction] or nil
    local side = state.session.identity.factionGroup
    local res, n = {}, 0
    for _, entry in ipairs(list.items) do
        local row = HDG.HousingCatalogObserver:GetRow(entry.itemID)
        local best = HDG.VendorRank.Pick(row, preferredMap, side)
        local npc  = best and best.npcID
        if npc and npc ~= entry.npcID
           and (not entry.npcID or _mayMove(entry.npcID, npc, side)) then
            res[entry.itemID] = npc; n = n + 1
        end
    end
    if n > 0 then
        HDG.Store:Dispatch({ type = HDG.Constants.ACTIONS.SHOPPING_RESOLVE_VENDORS,
            payload = { listID = listID, resolutions = res } })
        HDG.Log:Debug("shopping_resolve", "Resolved vendors for " .. n .. " item" .. (n > 1 and "s" or ""))
    end
end

-- Every action that leaves the active list holding entries whose vendor is not
-- resolved yet, or resolved under a preference that no longer applies:
--   DECOR_CATALOG_READY     -- the sweep that makes resolution possible at all
--   SHOPPING_ITEM_ADD       -- an item added from any surface while we're open
--   SHOPPING_ITEMS_ADD      -- several at once, from the Decor tab's selection
--   SHOPPING_LIST_IMPORT    -- an import/re-import REPLACES the list record, so
--                              entries arrive unresolved (npcID 0 decodes to nil)
--   SHOPPING_SET_NEIGHBORHOOD -- re-resolve under the new preference
--   SHOPPING_LIST_ACTIVATE  -- enrich only runs on the ACTIVE list
-- Miss one and its entries sit in "Not sold by a vendor" with no vendor box until the
-- window is closed and reopened, which is the only other enrich trigger (OnShow).
-- IMPORT was the miss Soul reported 2026-09-21: routing a blueprint's missing
-- decor twice dropped every NPC header on the second press, because the first
-- press opened the window (OnShow enriched) and the second had nothing to fire.
local ENRICH_ON = {
    DECOR_CATALOG_READY       = true,
    SHOPPING_ITEM_ADD         = true,
    SHOPPING_ITEMS_ADD        = true,
    SHOPPING_LIST_IMPORT      = true,
    SHOPPING_SET_NEIGHBORHOOD = true,
    SHOPPING_LIST_ACTIVATE    = true,
}

-- Subscribe once (Wire may run per window rebuild).
function ShoppingController:_SubscribeEnrich()
    if self._enrichSubscribed then return end
    self._enrichSubscribed = true
    local triggers = {}
    for name in pairs(ENRICH_ON) do triggers[A[name]] = true end
    HDG.Store:Subscribe(function(actionType)
        if triggers[actionType] then
            self:_EnrichListVendors(HDG.Store:GetState().account.activeShoppingListId)
        end
    end)
end

-- Everything on the Wishlist, in its order.
local function _wishedItemIDs()
    local ids = {}
    for _, e in ipairs(HDG.Selectors:Call("shopping.wishlistEntries", HDG.Store:GetState(), {})) do ids[#ids + 1] = e.itemID end
    return ids
end

local function _confirmClearWishlist()
    HDG.UI.Confirm({
        id       = "HDGR_WISHLIST_CLEAR",
        text     = HDG.Locale:Get("WISHLIST_CLEAR_CONFIRM"),
        accept   = HDG.Locale:Get("COMMON_CLEAR"),
        cancel   = "Cancel",
        onAccept = function() HDG.ControllerHelpers.Mechanics.SetOnWishlist(_wishedItemIDs(), false) end,
    })
end

local function _showsWishlist() return HDG.Selectors:Call("shopping.showsWishlist", HDG.Store:GetState(), {}) end
local function _activeList()
    local account = HDG.Store:GetState().account
    return account.activeShoppingListId, account.vendorShoppingLists[account.activeShoppingListId]
end

-- The list record Export writes: the active list, or the Wishlist as one.
local function _shownList()
    local state = HDG.Store:GetState()
    if not HDG.Selectors:Call("shopping.showsWishlist", state, {}) then
        return HDG.Selectors:Call("shopping.activeList", state, {})
    end
    return { name = HDG.Locale:Get("WISHLIST_TITLE"), items = HDG.Selectors:Call("shopping.wishlistEntries", state, {}) }
end

-- ===== The Edit list menu =====================================================

-- Opens with the current name selected, so the common case (a blueprint import landing as
-- "Aneyiah" when you wanted "Bedroom") is type-over-and-Enter. PromptInput trims and drops an
-- empty string, so a cleared box cancels rather than blanking the name. Asked for by
-- moondazze, who could not tell imported lists apart.
local function _rename()
    local id, list = _activeList()
    HDG.UI:PromptInput(HDG.Locale:Get("SHOP_RENAME_PROMPT"):format(list.name), {
        initialText = list.name,
        acceptText  = HDG.Locale:Get("SHOP_RENAME_LIST"),
        hint        = HDG.Locale:Get("SHOP_RENAME_HINT"),
        onAccept    = function(value)
            HDG.Store:Dispatch({ type = A.SHOPPING_LIST_RENAME, payload = { id = id, name = value } })
            HDG.Log:Success("shopping", "Renamed shopping list to '" .. value .. "'")
        end,
    })
end

-- UI.Confirm memoizes the dialog by id, so the list's name and id go through textArg1 and
-- data: a captured closure would be stale on the second delete.
local function _delete()
    local id, list = _activeList()
    HDG.UI.Confirm({
        id       = "HDGR_SHOPPING_DELETE_LIST",
        text     = "Delete shopping list \"%s\"? This cannot be undone.",
        textArg1 = list.name,
        data     = id,
        accept   = "Delete",
        cancel   = "Cancel",
        onAccept = function(_, listId)
            HDG.Store:Dispatch({ type = A.SHOPPING_LIST_DELETE, payload = { id = listId } })
            HDG.Log:Info("shopping", "Deleted shopping list")
        end,
    })
end

local function _clear()
    if _showsWishlist() then return _confirmClearWishlist() end
    local id, list = _activeList()
    HDG.UI.Confirm({
        id       = "HDGR_SHOPPING_CLEAR_LIST",
        text     = "Clear every item from shopping list \"%s\"? This cannot be undone.",
        textArg1 = list.name,
        data     = id,
        accept   = "Clear",
        cancel   = "Cancel",
        onAccept = function(_, listId)
            HDG.Store:Dispatch({ type = A.SHOPPING_LIST_CLEAR, payload = { id = listId } })
            HDG.Log:Info("shopping", "Cleared all items from active list")
        end,
    })
end

local function _export()
    local list = _shownList()
    HDG.UI:CopyDialog():Open("Export: " .. list.name, HDG.ShoppingCodec.Encode(list))
    HDG.Log:Info("shopping", "Export ready -- copy the text from the dialog")
end

-- Rename and Delete are gray where they can't be done: on the Wishlist, and Delete on the
-- player's only list. With no list at all, everything is.
local function _editMenu()
    local state = HDG.Store:GetState()
    local function can(name) return HDG.Selectors:Call(name, state, {}) == true end
    local _, list = _activeList()
    local none = list == nil and not _showsWishlist()
    local delete = HDG.Locale:Get("COMMON_DELETE")
    if can("shopping.canDelete") then delete = HDG.Theme:ColorCode("semantic.error") .. delete .. "|r" end
    return {
        { text = HDG.Locale:Get("SHOP_RENAME_LIST"), callback = _rename, disabled = none or not can("shopping.canRename") },
        { text = HDG.Locale:Get("COMMON_EXPORT"),    callback = _export, disabled = none },
        { isDivider = true },
        { text = HDG.Locale:Get("COMMON_CLEAR"),     callback = _clear,  disabled = none },
        { text = delete,                             callback = _delete, disabled = none or not can("shopping.canDelete") },
    }
end
local function _openEditMenu(btn) HDG.UI.ShowMenu(btn, _editMenu()) end

function ShoppingController.PromptImport()
    HDG.UI:PromptInput("Import Shopping List", {
        hint       = "Paste an exported list (HDG or HDG), then Import.",
        acceptText = "Import",
        onAccept   = _importShoppingList,
    })
end

function ShoppingController:Wire(rootFrame)
    local A = HDG.Constants.ACTIONS

    -- Refresh the housing catalog when the shopping window opens (mirrors the
    -- house editor -- HouseEditorCompanion:_onEditorShown). RequestLoad is
    -- idempotent: it only sweeps when the catalog is cold (status == "idle").
    -- The sweep populates byItemID + bumps sweepGeneration, so the decor-only
    -- filter in shopping.activeListEntries resolves on open instead of waiting
    -- for an incidental sweep from another surface (tabbing the main window).
    rootFrame:HookScript("OnShow", function()
        HDG.HousingCatalogObserver:RequestLoad("shopping")
        -- Enrich now if the catalog's already warm (re-open); a cold open no-ops
        -- here and the DECOR_CATALOG_READY subscription below catches the sweep.
        ShoppingController:_EnrichListVendors(HDG.Store:GetState().account.activeShoppingListId)
    end)

    ShoppingController:_SubscribeEnrich()

    -- Window chrome close [X]. Dismisses the shopping floating window by
    -- flipping account.ui.shoppingWidgetShown off. HDG.Window's reconciler
    -- owns the resulting Hide() via visibilityBinding.
    HDG.UI.OnClick(rootFrame, "shoppingHeaderPanel.close", function()
        HDG.Store:Dispatch({ type = A.SHOPPING_WIDGET_TOGGLE })
    end)
    HDG.UI.OnClick(rootFrame, "shoppingHeaderPanel.settings", function()
        HDG.SettingsPanel.OpenToSection("vendors")
    end)

    -- Flip the neighborhood preference. Reads the RESOLVED side, not the stored
    -- value: until the player picks one it is stored "" and shown as their own
    -- faction, so flipping the STORED value would write back the side the knob
    -- is already sitting on and the first click would appear to do nothing.
    HDG.UI.OnClick(rootFrame, "shoppingPanel.neighborhoodToggle", function()
        local state   = HDG.Store:GetState()
        local current = HDG.Selectors:Call("shopping.neighborhood", state, {})
        HDG.Store:Dispatch({ type = A.SHOPPING_SET_NEIGHBORHOOD,
            payload = { value = (current == "alliance") and "horde" or "alliance" } })
    end)

    HDG.UI.OnClick(rootFrame, "shoppingPanel.newListBtn", function() _G.StaticPopup_Show("HDGR_SHOPPING_NEW_LIST") end)
    HDG.UI.OnClick(rootFrame, "shoppingPanel.importBtn", ShoppingController.PromptImport)
    HDG.UI.OnClick(rootFrame, "shoppingPanel.editListBtn", _openEditMenu)

    -- The Wishlist's Add all: everything on it onto the active list. It stays on the Wishlist.
    HDG.UI.OnClick(rootFrame, "shoppingPanel.wishAddAllBtn", function()
        HDG.ControllerHelpers.Mechanics.AddAllToShoppingList(_wishedItemIDs(), "wishlist")
    end)

    -- The game can't open a browser: the shared copy field, for Ctrl+C.
    HDG.UI.OnClick(rootFrame, "shoppingPanel.copyLinkBtn", function(btn)
        local attr = HDG.Selectors:Call("shopping.attribution", HDG.Store:GetState(), {})
        HDG.UI:UrlCopyPopup():ShowAt(btn, attr.url)
    end)

    -- One chat line for the whole batch (Waypoints:RunBatch), not one per vendor.
    HDG.UI.OnClick(rootFrame, "shoppingFootPanel.waypointAllBtn", function()
        local vendors = HDG.Selectors:Call("shopping.tripVendors", HDG.Store:GetState(), {})
        HDG.Waypoints:RunBatch(function()
            for _, v in ipairs(vendors) do HDG.Waypoints:Set(v.mapID, v.x, v.y, v.name) end
        end)
    end)

    -- StaticPopups -- register once per session.
    self:_RegisterPopups()
end

function ShoppingController:_RegisterPopups()
    local A = HDG.Constants.ACTIONS

    HDG.UI:RegisterInputDialog("HDGR_SHOPPING_NEW_LIST", {
        text = "Name for new shopping list:",
        maxLetters = 60,
        onAccept = function(value)
            if value == "" then return end
            HDG.Store:Dispatch({ type = A.SHOPPING_LIST_CREATE, payload = { name = value } })
            HDG.Log:Success("shopping", "Created shopping list '" .. value .. "'")
        end,
    })

    -- (Import moved off StaticPopup to HDG.UI:InputDialog -- see Wire's import
    --  button handler + the module-local _importShoppingList.)

    HDG.UI:RegisterInputDialog("HDGR_SHOPPING_SET_QTY", {
        text = "Quantity:",
        maxLetters = 4,
        -- Opens on "1", selected, so Enter is the common case and typing a
        -- different number replaces it. An empty box made the dialog a
        -- two-keystroke minimum and gave no hint what it wanted.
        initialText = "1",
        onAccept = function(value, data)
            local n = tonumber(value) or 1  -- exception(boundary): user input
            HDG.Store:Dispatch({
                type    = A.SHOPPING_ITEM_SET_QTY,
                payload = { listID = data.listID, itemID = data.itemID,
                            npcID = data.npcID, qty = n },
            })
        end,
    })
end

function ShoppingController:Refresh(rootFrame, ctx)
    -- Bindings handle every paint surface; nothing imperative.
end

HDG.Controllers:Register("shopping", ShoppingController)
