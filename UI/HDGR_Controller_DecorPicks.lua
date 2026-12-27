-- HDG.DecorPicks
-- ============================================================================
-- The Decor list's selection: what a click, a Ctrl-click, a Shift-click, Select
-- all and the arrow keys pick, and the card and buttons shown while several are
-- picked. The rows themselves are Controller_Decor's.

HDG = HDG or {}
HDG.DecorPicks = HDG.DecorPicks or {}

local DecorPicks = HDG.DecorPicks
local CH = HDG.ControllerHelpers
local A  = HDG.Constants.ACTIONS

local function _read(selector)
    return HDG.Selectors:Call(selector, HDG.Store:GetState(), {})  -- exception(false-positive): top-level controller read, not a row factory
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
    local anchor = HDG.Store:GetState().session.ui.decor.pickAnchor  -- exception(false-positive): top-level controller read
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
    local rows, key = _read("decor.items"), _read("decor.selectedVariantKey")
    local n, at = #rows, nil
    for i, row in ipairs(rows) do
        if row.variantKey == key then at = i end
    end
    at = at or (dir > 0 and 0 or n + 1)
    for _ = 1, n do
        at = (at - 1 + dir) % n + 1
        local row = rows[at]
        if not row.isBand then return CH.Mechanics.SelectDecor(row.itemID, row.variantKey) end
    end
end

-- A row the list no longer has (its last copy was destroyed) leaves the selection.
function DecorPicks.Drop(itemID, variantKey)
    if not _read("decor.pickStates")[variantKey] then return end
    _pick("remove", { { itemID = itemID, variantKey = variantKey } })
end

-- ===== The picks' card ======================================================

local function _onDropClick(btn)
    local ed = btn:GetParent()._ed
    DecorPicks.Drop(ed.itemID, ed.variantKey)
end

local function _layoutPickRow(row)
    local drop = HDG.UI.RowButton(row, "x", 18, 16)
    drop:SetPoint("RIGHT", row, "RIGHT", -2, 0)
    drop:RegisterForClicks("LeftButtonUp")
    drop:SetScript("OnClick", _onDropClick)

    local chip = HDG.UI.RowText(row, "small", "Text", "RIGHT")
    chip:SetPoint("RIGHT", drop, "LEFT", -6, 0)
    row._chipFs = chip

    local name = HDG.UI.RowText(row, "small", "Text", "LEFT")
    name:SetPoint("LEFT", row, "LEFT", 6, 0)
    name:SetPoint("RIGHT", chip, "LEFT", -6, 0)
    name:SetWordWrap(false)
    row._nameFs = name
end

local function _paintPickRow(row, ed)
    row._ed = ed
    row._nameFs:SetText(ed.name)
    row._chipFs:SetText(ed.chip)
end

HDG.Rows:Register("decorPickRow", {
    font    = "small",
    height  = 20,
    factory = HDG.UI.MakeRowFactory({
        layout     = _layoutPickRow,
        paint      = _paintPickRow,
        laidOutTag = "_decorPickLaidOut",
        resetText  = { "_nameFs", "_chipFs" },
        reset      = function(row) row._ed = nil end,
    }),
    key     = function(ed) return ed.variantKey end,
})

-- ===== The shared buttons ===================================================

-- All of them onto the favorites, or off when every one already is.
local function _favoritePicks()
    local itemIDs, on = _read("decor.pickedItemIDs"), not _read("decor.picksAllFavorite")
    HDG.Store:Dispatch({ type = A.FAVORITES_SET, payload = { itemIDs = itemIDs, on = on } })
    HDG.Log:Info("decor_action", (on and "Favorited: " or "Unfavorited: ") .. #itemIDs .. " decor")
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
    onClick(rootFrame, "decorDetailPanel.picksCartBtn", function()
        CH.Mechanics.AddAllToShoppingList(_read("decor.pickedItemIDs"), "decor selection")
    end)
    onClick(rootFrame, "decorDetailPanel.picksFavoriteBtn", _favoritePicks)
    onClick(rootFrame, "decorDetailPanel.picksTagsBtn", function(btn)
        HDG.UI.ShowMyTagsMenu(btn, _read("decor.pickedItemIDs"))
    end)
    onClick(rootFrame, "decorDetailPanel.picksQueueBtn", _queuePicks)
end
