-- HDG.AcquisitionController
-- ============================================================================
-- Shop by Vendor: the filters, the vendors, what the chosen one sells, map pins.
-- Refresh auto-selects first vendor when selection falls outside filtered set;
-- _autoSelectPending guards re-entrancy across flush cycles.
-- Click and tooltip handlers are module-level and read what the paint stamped on
-- the frame (row._ed, a button's _vendor): rows repaint on every scroll, and a
-- closure per paint was garbage each time.

HDG = HDG or {}
HDG.AcquisitionController = HDG.AcquisitionController or {}

local AcquisitionController = HDG.AcquisitionController
local CH = HDG.ControllerHelpers
local V  = HDG.Constants.VENDOR_STAGE
local Pictures = HDG.DecorStageController.Pictures

local function _read(selector)
    return HDG.Selectors:Call(selector, HDG.Store:GetState(), {})
end

-- Re-entrancy guard: set true before auto-select dispatch; cleared on the next valid Refresh.
local _autoSelectPending = false

-- ===== Shared by the rows and the pictures ===================================
-- A pooled row keeps no envelope once released.
local function _clearRowEd(row) row._ed = nil end

-- The picked piece in the Decor browser, where its model and its own notes are.
local function _onShowInDecor() CH.Mechanics.JumpToDecor(_read("acq.selectedItemID")) end

-- ===== Vendor row: name, whose side it is on, its zone =======================
local SIDE_SIZE = 15
local SIDE_ATLAS = {   -- none for a vendor of both
    A = "communities-create-button-wow-alliance",
    H = "communities-create-button-wow-horde",
}

local function _layoutAcqVendorRow(row)
    row._zoneFs = HDG.UI.RowText(row, "small", "Text", "RIGHT")
    row._zoneFs:SetPoint("RIGHT", -8, 0)
    row._zoneFs:SetWordWrap(false)
    row._sideTex = row:CreateTexture(nil, "ARTWORK", nil, 2)   -- over the row's gloss
    row._sideTex:SetSize(SIDE_SIZE, SIDE_SIZE)
    row._sideTex:SetPoint("RIGHT", row._zoneFs, "LEFT", -5, 0)
    row._nameFs = HDG.UI.RowText(row, "body", "Text", "LEFT")
    row._nameFs:SetPoint("LEFT", 8, 0)
    row._nameFs:SetWordWrap(false)
end

-- As wide as its words, up to `cap`: what is beside it takes the rest.
local function _fitText(fs, text, cap)
    fs:SetText(text)
    fs:SetWidth(math.min(cap, math.ceil(fs:GetUnboundedStringWidth()) + 1))
end

local function _paintAcqVendorRow(row, ed)
    _fitText(row._zoneFs, ed.zone, V.ZONE_WIDTH)
    local atlas = SIDE_ATLAS[ed.side]
    row._sideTex:SetShown(atlas ~= nil)
    if atlas then row._sideTex:SetAtlas(atlas) end
    row._nameFs:SetPoint("RIGHT", atlas and row._sideTex or row._zoneFs, "LEFT", -6, 0)
    row._nameFs:SetText(HDG.Theme:CollectionLabel(ed.allCollected, ed.name))
end

local function _onAcqVendorRowClick(self)
    local ed = self._ed
    CH.Mechanics.SelectVendor(ed.npcID, ed.name, ed.catalogZone)   -- catalogZone is byVendor key; display zone may differ
end

local function _wireAcqVendorRow(row, ed)
    row._ed = ed
    row:SetScript("OnClick", _onAcqVendorRowClick)
end

HDG.Rows:Register("acqVendorRow", {
    font    = "body",
    height  = 24,
    factory = HDG.UI.MakeRowFactory({
        layout     = _layoutAcqVendorRow,
        paint      = _paintAcqVendorRow,
        laidOutTag = "_acqVendorLaidOut",
        selectable = true,
        clicks     = "LeftButtonUp",
        wire       = _wireAcqVendorRow,
        resetText  = { "_nameFs", "_zoneFs" },
        reset      = _clearRowEd,
    }),
    -- npcID alone is not unique (~9 vendors appear in multiple zones; one npcID per
    -- zone pair), so the catalog's zone joins it: one row per byVendor (name, zone).
    key     = function(ed)
        if ed.npcID then return "avr_" .. ed.npcID .. "_" .. ed.catalogZone end
        -- exception(nullable): meta-groupings ("Draenor World Vendors") and names VendorAugment cannot resolve have no npcID
        return "avr_name_" .. ed.name .. "_" .. ed.catalogZone
    end,
})

-- ===== The goods ==============================================================

local function _placementLabel(ed)
    if ed.isAllowedIndoors and ed.isAllowedOutdoors then return "Indoor / Outdoor" end
    if ed.isAllowedIndoors then return "Indoor" end
    if ed.isAllowedOutdoors then return "Outdoor" end
    return ""
end

-- The picked piece or recipe, as last read from the Store: the list and the pictures both
-- mark it. A decor and its own recipe can stand in one list, under one itemID.
local _pickKey
local function _goodKey(ed) return ed.itemID and ed.kind .. ":" .. ed.itemID end   -- exception(nullable): a heading is no good
local function _isPicked(ed) return _pickKey ~= nil and _goodKey(ed) == _pickKey end
local function _readPick()
    if _read("acq.selectedRecipe") then return "recipe:" .. _read("acq.selectedRecipeItemID") end
    local id = _read("acq.selectedItemID")
    return id and "item:" .. id   -- exception(nullable): a vendor of recipes only
end

-- A plain click picks it; a recipe picks its recipe too. Shift-click links the item.
local function _onGoodClick(self)
    local ed = self._ed
    if ed.isBand or HDG.UI.LinkedOnShift(ed.itemID) then return end
    CH.Mechanics.SetUITransientView("acquisition", "selectedItemID", ed.itemID)
    CH.Mechanics.SetUITransientView("acquisition", "selectedRecipeItemID", ed.kind == "recipe" and ed.itemID or nil)
end

-- One line of the goods: icon, name ... [chips] price. In the list, and among the pictures
-- for a recipe. The list moves the price in when a line has chips.
local function _layoutLine(row)
    row._iconTex = row:CreateTexture(nil, "ARTWORK", nil, 2)   -- over the row's gloss
    row._iconTex:SetSize(20, 20)
    row._iconTex:SetPoint("LEFT", row, "LEFT", 6, 0)
    row._costFs = HDG.UI.RowText(row, "body", "Text", "RIGHT")
    row._costFs:SetPoint("RIGHT", row, "RIGHT", -6, 0)
    row._costFs:SetWordWrap(false)
    row._lineFs = HDG.UI.RowText(row, "body", "Text", "LEFT")
    row._lineFs:SetPoint("LEFT", row._iconTex, "RIGHT", 7, 0)
    row._lineFs:SetPoint("RIGHT", row._costFs, "LEFT", -8, 0)
    row._lineFs:SetWordWrap(false)
end

-- The item's texture, else its atlas, else the "?" placeholder.
local function _paintItemIcon(tex, ed)
    tex:SetTexCoord(0, 1, 0, 1)
    if ed.kind == "recipe" and ed.professionAtlas then
        tex:SetAtlas(ed.professionAtlas)
    elseif ed.iconTexture then
        tex:SetTexture(ed.iconTexture)
        tex:SetTexCoord(unpack(HDG.Constants.ICON_CROP))
    elseif ed.iconAtlas then
        tex:SetAtlas(ed.iconAtlas)
    else
        tex:SetTexture(HDG.Constants.PLACEHOLDER_ICON)
    end
end

-- The price is the vendor's own: a recipe's, this way of paying (costLineVariant: the list
-- gives an item one line per way), or the one the item has.
local function _paintLine(row, ed)
    _paintItemIcon(row._iconTex, ed)
    _fitText(row._costFs, ed.kind == "recipe" and ed.costText or ed.costLineVariant or ed.costLine, V.PRICE_WIDTH)
    row._lineFs:SetText(HDG.Theme:CollectionLabel(ed.kind == "recipe" and ed.isKnown or ed.isCollected, ed.name))
end

local LINE_PARTS = { "_iconTex", "_costFs", "_lineFs" }

local function _layoutAcqItemRow(row)
    _layoutLine(row)
    row._chipsFs = HDG.UI.RowText(row, "caption", "Text", "RIGHT")
    row._chipsFs:SetPoint("RIGHT", row, "RIGHT", -6, 0)
    row._headFs = HDG.UI.RowText(row, "body", "TextStatus", "LEFT")
    row._headFs:SetPoint("LEFT", row, "LEFT", 6, 0)
end

-- A heading, or a good with its unlock chips. A recipe has none.
local function _paintAcqItemRow(row, ed)
    row._headFs:SetText(ed.isBand and ed.name or "")
    for _, part in ipairs(LINE_PARTS) do row[part]:SetShown(not ed.isBand) end
    local chips = ed.kind == "item" and HDG.UI.UnlockChips(ed.itemID, ed.questDone, ed.achEarned, ed.repMet) or ""
    row._chipsFs:SetText(chips)
    if ed.isBand then return end
    if chips == "" then
        row._costFs:SetPoint("RIGHT", row, "RIGHT", -6, 0)
    else
        row._costFs:SetPoint("RIGHT", row._chipsFs, "LEFT", -8, 0)
    end
    _paintLine(row, ed)
end

HDG.Rows:Register("acqVendorItemListRow", {
    font    = "body",
    height  = V.ROW,
    factory = HDG.UI.MakeRowFactory({
        layout     = _layoutAcqItemRow,
        paint      = _paintAcqItemRow,
        laidOutTag = "_acqItemListLaidOut",
        selectedFn = _isPicked,
        clicks     = "LeftButtonUp",
        wire       = function(row, ed)
            row._ed = ed
            row:SetScript("OnClick", _onGoodClick)
        end,
        resetText  = { "_lineFs", "_costFs", "_chipsFs", "_headFs" },
        reset      = _clearRowEd,
    }),
    key     = function(ed) return ed.bandKey or _goodKey(ed) .. ":" .. (ed.variantIndex or 1) end,   -- exception(nullable): only an item with several ways to pay has an index
})

-- ===== The goods as pictures =================================================
-- The tooltip def and the click are module-level and read what the paint stamped on the
-- cell: it is pooled, so a closure per paint would be garbage each time.
-- The name in Blizzard's gold, the rest tooltip white (TooltipEngine.COLOR: HDG
-- never re-skins GameTooltip, so a scheme colour could vanish on its background).
local function _acqTileDef(self_)
    if not self_._tipName then return nil end   -- exception(nullable): a heading or a recipe line has no tooltip
    local gold  = HDG.TooltipEngine.COLOR.NORMAL
    local lines = { { text = self_._tipName, r = gold.r, g = gold.g, b = gold.b } }
    if self_._tipCost  ~= "" then lines[#lines+1] = "Cost: " .. self_._tipCost end
    if self_._tipPlace ~= "" then lines[#lines+1] = self_._tipPlace end
    lines[#lines+1] = "Stored: " .. self_._tipStored
    lines[#lines+1] = "Placed: " .. self_._tipPlaced
    return { anchor = "ANCHOR_RIGHT", extraLines = lines }
end

-- The tooltip's per-init stamps, read by _acqTileDef.
local function _stampTileTip(cell, ed)
    cell._tipName   = ed.name
    cell._tipCost   = ed.costText
    cell._tipPlace  = _placementLabel(ed)
    cell._tipStored = ed.numStored
    cell._tipPlaced = ed.numPlaced
end

local PIECE_PARTS = { "bg", "icon", "_nameFs", "_check", "_countFs" }

-- A cell is a picture, a heading, or a recipe's line across the grid: the line is a button
-- of its own, with the lists' hover and mark.
local function _layoutTile(cell, cfg)
    Pictures.LayoutPiece(cell, cfg)
    cell:SetScript("OnClick", _onGoodClick)
    HDG.TooltipEngine:Attach(cell, _acqTileDef)
    cell._line = CreateFrame("Button", nil, cell)
    cell._line:SetAllPoints()
    cell._line:SetScript("OnClick", _onGoodClick)
    _layoutLine(cell._line)
end

local function _paintPiece(cell, ed, cfg)
    Pictures.ShowParts(cell, cfg, PIECE_PARTS)
    HDG.CardGrid:PaintIcon(cell, ed.iconTexture, ed.iconAtlas, ed.iconModel)
    HDG.CardGrid:PaintSelected(cell, _isPicked(ed))
    cell._nameFs:SetText(HDG.Theme:CollectionLabel(ed.isCollected, ed.name))
    cell._check:SetShown(ed.isCollected)
    cell._countFs:SetText(ed.numStored > 1 and "x" .. ed.numStored or "")   -- one is what the tick says
    _stampTileTip(cell, ed)
end

local function _paintRecipeLine(cell, ed)
    Pictures.PaintHeading(cell, ed, PIECE_PARTS)
    cell._headFs:Hide()
    cell._line._ed = ed
    HDG.UI.PaintRowChrome(cell._line, _isPicked(ed))
    _paintLine(cell._line, ed)
end

HDG.CardGrid:RegisterCellKind("acqVendorItemTile", {
    template = "Button",
    initFunc = function(cell, ed, cfg)
        if not cell._laidOut then
            _layoutTile(cell, cfg)
            cell._laidOut = true
        end
        cell:Show()
        cell._ed, cell._tipName = ed, nil
        cell._line:SetShown(ed.kind == "recipe")
        if ed.isBand then return Pictures.PaintHeading(cell, ed, PIECE_PARTS) end
        if ed.kind == "recipe" then return _paintRecipeLine(cell, ed) end
        _paintPiece(cell, ed, cfg)
    end,
    resetFunc = function(_pool, cell) cell._ed, cell._tipName = nil, nil end,
})

-- The picked piece beside the map.
HDG.CardGrid:RegisterCellKind("acqPickPicture", {
    template = "Button",
    initFunc = function(cell, ed)
        if not cell._laidOut then
            Pictures.LayoutStrip(cell, function(self) CH.Mechanics.JumpToDecor(self._ed.itemID) end)
            cell.icon:SetSize(V.PICTURE - 24, V.PICTURE - 24)
            cell._laidOut = true
        end
        cell._ed, cell._itemID, cell._name = ed, ed.itemID, ed.name   -- the tooltip's
        HDG.CardGrid:PaintIcon(cell, ed.iconTexture, ed.iconAtlas, ed.iconModel)
    end,
})

-- ===== Filters ================================================================

-- One chip per tick, under the search: a click takes it off.
HDG.ChipStrip:RegisterCellKind("vendorFilterChip", {
    constructor = function(parent, cfg) return HDG.ChipStrip:DefaultChipConstructor(parent, cfg) end,
    binder = function(chip, item)
        if not item then
            chip:Hide()
            chip:SetScript("OnClick", nil)
            return
        end
        HDG.UI:EnsureChipChrome(chip)
        chip:Show()
        chip:SetText(item.label)
        HDG.Theme:Register(chip, "Button", { variant = "chip", active = true })
        chip:RegisterForClicks("LeftButtonUp")
        chip:SetScript("OnClick", function() CH.Mechanics.DispatchNamed("ACQ_TOGGLE_FILTER", { tick = item.tick }) end)
    end,
    sizer = function(item, cfg) return HDG.ChipStrip:DefaultChipSizer({ label = item.label }, cfg) end,
})

local SEARCH_BOX = "acquisitionListPanel.search"

-- Every keystroke dispatches, as on Decor. Clear all blanks the box itself: a focused box
-- is left alone by UI.ReconcileSearchBox.
function AcquisitionController:_wireFilters(rootFrame)
    local onClick = HDG.UI.OnClick
    HDG.UI.WireSearchBox(rootFrame, SEARCH_BOX, "acquisition", "searchQuery")
    onClick(rootFrame, "acquisitionListPanel.filtersBtn", function()
        CH.Mechanics.SetUITransientView("acquisition", "menusOpen", not _read("acq.isMenusOpen"))
    end)
    HDG.UI.W(rootFrame, "acquisitionListPanel.filtersBtn"):SetLinkTarget(rootFrame.panels.acquisitionBarPanel)
    onClick(rootFrame, "acquisitionListPanel.uncollected", function() CH.Mechanics.DispatchNamed("ACQ_TOGGLE_UNCOLLECTED") end)
    onClick(rootFrame, "acquisitionListPanel.currentZone", function() CH.Mechanics.DispatchNamed("ACQ_TOGGLE_CURRENT_ZONE") end)
    onClick(rootFrame, "acquisitionListPanel.resetFilters", function()
        CH.Mechanics.DispatchNamed("ACQ_CLEAR_FILTERS", {})
        HDG.UI.W(rootFrame, SEARCH_BOX):SetText("")
    end)
end

-- ===== Wiring =================================================================

-- Same identity rule as acq.selectedVendor and the auto-select guard in Refresh:
-- npcID when set; for npcID-less vendors (catalog-only NPCs, the synthetic World
-- Vendors groupings) the (name, zone) SelectVendor stamps. A bare `ed.npcID == id`
-- with a nil id matched the FIRST npcID-less row -- a wrong highlight, and a wrong scroll.
local function _isSelectedVendor(ed, id)
    if id ~= nil then return ed.npcID == id end
    local ui = HDG.Store:GetState().session.ui.acquisition  -- exception(false-positive): read per row only when nothing with an npcID is selected; the id cannot carry a name and zone
    if ui.selectedVendorName == nil then return false end
    return ed.npcID == nil and ed.name == ui.selectedVendorName
        and ed.catalogZone == ui.selectedVendorZone
end

-- The arrow keys walk the vendors that are listed.
local function _stepVendor(dir)
    local id = _read("acq.selectedNpcID")
    local v = HDG.ListWalk.Step(_read("acq.vendorRows"), dir, function(ed) return _isSelectedVendor(ed, id) end)
    if v then CH.Mechanics.SelectVendor(v.npcID, v.name, v.catalogZone) end   -- exception(nullable): an empty list has no next vendor
end

-- What can move the picked good: a click, another vendor, or a filter that changes which
-- of the goods stands first.
local PICK_PATHS = { "session.ui.acquisition", "session.resolvers.catalog.tick" }

-- The vendor list's highlight follows the Store, and so do the goods' marks.
function AcquisitionController:_wireLists(rootFrame)
    local vendors = HDG.UI.W(rootFrame, "acquisitionListPanel.vendorList")
    vendors:WireStoreSelectionSync("session.ui.acquisition.selectedNpcID", _isSelectedVendor)
    HDG.UI.WireArrowKeys(vendors, _stepVendor)
    local list, grid = HDG.UI.W(rootFrame, "acquisitionDetailPanel.itemList"), HDG.UI.W(rootFrame, "acquisitionDetailPanel.itemTiles")
    local markList     = HDG.UI.SelectionMarks(list, list.scrollBox, _isPicked)
    local markPictures = HDG.UI.SelectionMarks(grid, grid._scrollBox, _isPicked)
    _pickKey = _readPick()
    HDG.Store:Subscribe(function(_, invalidation)
        if not HDG.Paths.MatchesAny(PICK_PATHS, invalidation) then return end
        local key = _readPick()
        if key == _pickKey then return end
        _pickKey = key
        markList(key, true)
        markPictures(key, true)
    end)
end

-- Map All: pin every filtered vendor with a location, open the map once
-- (HDG.Waypoints:MapAll). Clear pins beside it takes every HDG pin off the map.
function AcquisitionController:_wireMapButtons(rootFrame)
    HDG.UI.OnClick(rootFrame, "acquisitionListPanel.mapAllBtn", function()
        local state = HDG.Store:GetState()
        HDG.Waypoints:MapAll(HDG.Selectors:Call("acq.vendors", state, {}))
    end)
    HDG.UI.OnClick(rootFrame, "acquisitionListPanel.clearPinsBtn", function() HDG.Waypoints:ClearAllMapPins() end)
end

local function _selectedVendor()
    return HDG.Selectors:Call("acq.selectedVendor", HDG.Store:GetState(), {})
end

-- Waypoint and Show on Map for the selected vendor, enabled only with a location
-- (acq.selectedVendorMappable).
function AcquisitionController:_wireVendorNav(rootFrame)
    HDG.UI.WireVendorNav(rootFrame, "acquisitionDetailPanel.waypointBtn",
        "acquisitionDetailPanel.showOnMapBtn", _selectedVendor)
end

-- Wowhead: pops the shared slimline copy field under the clicked logo.
function AcquisitionController:_wireWowheadButton(rootFrame)
    HDG.UI.OnClick(rootFrame, "acquisitionDetailPanel.wowheadBtn", function(btn)
        HDG.UI:UrlCopyPopup():ShowAt(btn, HDG.Selectors:Call("acq.selected.wowheadUrl", HDG.Store:GetState(), {}))
    end)
end

-- Vendor note: per-keystroke dispatch. Race guard: _lastBoundNpcID tracks which vendor's
-- note is displayed (binding-driven SetText runs a frame after npcID flips); OnTextChanged
-- skips when displayed npcID doesn't match selection.
function AcquisitionController:_wireVendorNoteBox(rootFrame)
    HDG.ControllerHelpers.Mechanics.WireNoteBox(
        HDG.UI.W(rootFrame, "acquisitionDetailPanel.vendorNote"),
        function() return HDG.Store:GetState().session.ui.acquisition.selectedNpcID end,
        "npcID", "VENDOR_NOTE_CLEAR", "VENDOR_NOTE_SET")
end

-- + Shopping list: the picked item, from this vendor.
local function _addSelectedItemToCart()
    local item = _read("acq.selectedItem")
    if not item then return end  -- exception(nullable): no item selected, or its catalog row not loaded
    CH.Mechanics.AddToShoppingList(item.itemID, _read("acq.selectedNpcID"), "vendor cart")
end

-- The goods as pictures or a list, the note's box, and the box along the foot.
function AcquisitionController:_wireVendorView(rootFrame)
    local onClick = HDG.UI.OnClick
    for mode, btn in pairs({ grid = "itemsViewGridBtn", list = "itemsViewListBtn" }) do
        onClick(rootFrame, "acquisitionDetailPanel." .. btn, function()
            CH.Mechanics.DispatchNamed("ACQ_SET_ITEMS_VIEW_MODE", { mode = mode })
        end)
    end
    onClick(rootFrame, "acquisitionDetailPanel.noteBtn", function()
        CH.Mechanics.SetUITransientView("acquisition", "noteOpen", not _read("acq.isNoteOpen"))
    end)
    for _, btn in ipairs({ "hideBtn", "showBtn" }) do
        onClick(rootFrame, "acquisitionPickPanel." .. btn, function() CH.Mechanics.DispatchNamed("ACQ_TOGGLE_PICK") end)
    end
    onClick(rootFrame, "acquisitionDetailPanel.selectedAddToCartBtn", _addSelectedItemToCart)
    onClick(rootFrame, "acquisitionPickPanel.showInDecorBtn", _onShowInDecor)
end

function AcquisitionController:Wire(rootFrame)
    self:_wireFilters(rootFrame)
    self:_wireLists(rootFrame)
    self:_wireMapButtons(rootFrame)
    self:_wireVendorNav(rootFrame)
    self:_wireWowheadButton(rootFrame)
    self:_wireVendorNoteBox(rootFrame)
    self:_wireVendorView(rootFrame)
end

-- A selection is "still listed" if it matches a listed vendor by npcID
-- (authoritative when set) OR, for npcID-less vendors, by the (name, zone) the row
-- click stamps. Catalog-only NPCs absent from VendorAugment and synthetic "World
-- Vendors" groupings have npcID == nil; matching them on npcID alone never
-- converges -- auto-select would re-stamp nil every pass, re-triggering Refresh ->
-- Notify -> Refresh until "script ran too long".
local function _selectionListed(vendors, acqUI)
    local curID, curName, curZone = acqUI.selectedNpcID, acqUI.selectedVendorName, acqUI.selectedVendorZone
    if not (curID or curName) then return false end
    for _, v in ipairs(vendors) do
        if (curID and v.npcID == curID)
        or (not curID and v.name == curName and v.catalogZone == curZone) then
            return true
        end
    end
    return false
end

function AcquisitionController:Refresh(rootFrame, ctx)
    -- Auto-select first vendor when the selection is nil or stale.
    if _autoSelectPending then
        _autoSelectPending = false
        return
    end
    local state = HDG.Store:GetState()
    local acqUI = state.session.ui.acquisition
    HDG.UI.ReconcileSearchBox(rootFrame, SEARCH_BOX, acqUI.searchQuery)
    local vendors = HDG.Selectors:Call("acq.vendors", state, {})
    if #vendors == 0 or _selectionListed(vendors, acqUI) then return end
    local first = vendors[1]
    _autoSelectPending = true
    CH.Mechanics.SelectVendor(first.npcID, first.name, first.catalogZone)
end

HDG.Controllers:Register("acquisition", AcquisitionController)
