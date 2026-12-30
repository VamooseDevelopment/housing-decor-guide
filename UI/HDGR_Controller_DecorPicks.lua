-- HDG.DecorPicks
-- ============================================================================
-- The Decor list's selection: what a click, a Ctrl-click, a Shift-click, Select
-- all and the arrow keys pick, and the buttons that act on it. The rows themselves are
-- Controller_Decor's, the pictures Controller_DecorStage's.

HDG = HDG or {}
HDG.DecorPicks = HDG.DecorPicks or {}

local DecorPicks = HDG.DecorPicks
local CH = HDG.ControllerHelpers
local A  = HDG.Constants.ACTIONS

local function _read(selector)
    return HDG.Selectors:Call(selector, HDG.Store:GetState(), {})
end

-- focus: the row the preview turns to; nil keeps the piece it shows.
-- anchor: the row the next Shift-click measures from; nil keeps the last one.
local function _pick(op, rows, focus, anchor)
    HDG.Store:Dispatch({ type = A.DECOR_PICK, payload = { op = op, rows = rows, focus = focus, anchor = anchor } })
end

-- ===== Clicks ===============================================================

-- The list's rows from one to the other, both included, in list order. nil when
-- either is not listed: the filters can have hidden the row last clicked.
local function _rowsBetween(fromKey, toKey)
    local out, open = {}, false
    for _, row in ipairs(_read("decor.items")) do
        local isEnd = row.variantKey == fromKey or row.variantKey == toKey
        if (open or isEnd) and not row.isBand then out[#out + 1] = row end
        if isEnd and (open or fromKey == toKey) then return out end
        open = open or isEnd
    end
    return nil
end

local function _clickRange(ed, adding)
    local anchor = HDG.Store:GetState().session.ui.decor.pickAnchor  -- exception(false-positive): a click; the anchor is the last row clicked, not this one
    local rows = anchor and _rowsBetween(anchor, ed.variantKey)
    -- Nothing to measure from: the clicked row is where the next range starts.
    _pick(adding and "add" or "set", rows or { ed }, ed.variantKey, not rows and ed.variantKey or nil)
end

local function _clickToggle(ed)
    if _read("decor.pickStates")[ed.variantKey] then
        _pick("remove", { ed }, nil, ed.variantKey)
    else
        _pick("add", { ed }, ed.variantKey, ed.variantKey)
    end
end

-- A left-click on a row: this one alone; with Ctrl (or Cmd on a Mac), on or off;
-- with Shift, everything from the last click to here; with both, that range added.
function DecorPicks.Click(ed)
    local adding = IsControlKeyDown() or IsMetaKeyDown()
    if IsShiftKeyDown() then return _clickRange(ed, adding) end
    if adding then return _clickToggle(ed) end
    CH.Mechanics.SelectDecor(ed.itemID, ed.variantKey)
end

-- Everything the filters show. A selection built from several filters keeps what
-- it holds; the one piece last looked at is no such selection, and gives way.
function DecorPicks.SelectAll()
    local rows = {}
    for _, row in ipairs(_read("decor.items")) do
        if not row.isBand then rows[#rows + 1] = row end
    end
    if #rows == 0 then return end
    _pick(_read("decor.hasManyPicks") and "add" or "set", rows)
end

-- Up and Down: the next row from the one in the preview, round from either end to
-- the other, stepping over headings.
function DecorPicks.Step(dir)
    local key = _read("decor.selectedVariantKey")
    local row = HDG.ListWalk.Step(_read("decor.items"), dir, function(ed) return ed.variantKey == key end)
    if row then CH.Mechanics.SelectDecor(row.itemID, row.variantKey) end   -- exception(nullable): an empty list has no next row
end

-- A row the list no longer has (its last copy was destroyed) leaves the selection.
function DecorPicks.Drop(itemID, variantKey)
    if not _read("decor.pickStates")[variantKey] then return end
    _pick("remove", { { itemID = itemID, variantKey = variantKey } })
end

-- ===== The plaque's buttons, for one piece or everything selected ===========

local function _addToShoppingList()
    local itemIDs = _read("decor.pickedItemIDs")
    if _read("decor.hasManyPicks") then return CH.Mechanics.AddAllToShoppingList(itemIDs, "decor selection") end
    CH.Mechanics.AddToShoppingList(itemIDs[1], nil, "decor cart")
end

-- All of them onto the favorites, or off when every one already is.
local function _toggleFavorites()
    local itemIDs, on = _read("decor.pickedItemIDs"), not _read("decor.picksAllFavorite")
    HDG.Store:Dispatch({ type = A.FAVORITES_SET, payload = { itemIDs = itemIDs, on = on } })
    HDG.Log:Info("decor_action", (on and "Favorited: " or "Unfavorited: ") .. #itemIDs .. " decor")
end

-- All of them onto the Wishlist, or off when every one already is.
local function _toggleWishlist()
    CH.Mechanics.SetOnWishlist(_read("decor.pickedItemIDs"), not _read("decor.isOnWishlist"))
end

local function _queuePicks()
    local itemIDs = _read("decor.pickedCraftIDs")
    HDG.Store:Dispatch({ type = A.CRAFT_QUEUE_ADD_ALL, payload = { itemIDs = itemIDs } })
    HDG.Log:Info("queue", "Added " .. #itemIDs .. (#itemIDs == 1 and " recipe" or " recipes") .. " to the craft queue")
end

function DecorPicks.Wire(rootFrame)
    local onClick = HDG.UI.OnClick
    onClick(rootFrame, "decorPanel.selectAllBtn", DecorPicks.SelectAll)
    onClick(rootFrame, "decorDetailPanel.picksClearBtn", function() CH.Mechanics.SelectDecor(nil, nil) end)
    onClick(rootFrame, "decorDetailPanel.cartBtn", _addToShoppingList)
    onClick(rootFrame, "decorNamePanel.cartBtn", _addToShoppingList)
    onClick(rootFrame, "decorDetailPanel.wishBtn", _toggleWishlist)
    onClick(rootFrame, "decorDetailPanel.favoriteBtn", _toggleFavorites)
    onClick(rootFrame, "decorDetailPanel.myTagsBtn", function(btn)
        HDG.UI.ShowMyTagsMenu(btn, _read("decor.pickedItemIDs"))
    end)
    onClick(rootFrame, "decorDetailPanel.picksQueueBtn", _queuePicks)
end
