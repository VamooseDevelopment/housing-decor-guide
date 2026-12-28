-- HDG.AcquisitionController
-- ============================================================================
-- Acquisition tab (Shop by Vendor): search + filter wire-up, row kinds, map pins.
-- Refresh auto-selects first vendor when selection falls outside filtered set;
-- _autoSelectPending guards re-entrancy across flush cycles.
-- Click and tooltip handlers are module-level and read what the paint stamped on
-- the frame (row._ed, a button's _vendor): rows repaint on every scroll, and a
-- closure per paint was garbage each time.

HDG = HDG or {}
HDG.AcquisitionController = HDG.AcquisitionController or {}

local AcquisitionController = HDG.AcquisitionController
local CH = HDG.ControllerHelpers

-- Re-entrancy guard: set true before auto-select dispatch; cleared on the next valid Refresh.
local _autoSelectPending = false


-- ===== Shared row helpers: chip palette, shift-link, envelope ===============
local _gateChips = HDG.UI.GateChips

-- Shift-click links the item in chat (active editbox, or opens chat), as on the
-- Decor browser's rows; true when it did, and the click does nothing else.
local function _linkedOnShift(itemID)
    if not IsShiftKeyDown() then return false end
    HDG.UI.LinkItem(itemID)
    return true
end

-- A pooled row keeps no envelope once released.
local function _clearRowEd(row) row._ed = nil end

-- The right-hand caption (meta / cost) sits left of the chips strip, or at the
-- row's edge when no chip shows.
local function _anchorLeftOfChips(row, fs)
    fs:ClearAllPoints()
    if row._chipsFs:GetText() and row._chipsFs:GetText() ~= "" then
        fs:SetPoint("RIGHT", row._chipsFs, "LEFT", -8, 0)
    else
        fs:SetPoint("RIGHT", row, "RIGHT", -4, 0)
    end
end

-- ===== Vendor row factory: name + zone/faction/expansion meta =================
-- acqVendorRow factory: canonical layout/paint/wire split.
local function _layoutAcqVendorRow(row)
    HDG.UI.LayoutNameMetaRow(row, { leftInset = 4, rightInset = -4, gap = 8 })  -- hygiene A10
end

local function _paintAcqVendorRow(row, ed)
    row._nameFs:SetText(HDG.Theme:CollectionLabel(ed.allCollected, ed.name))

    local parts = {}
    if ed.zone      and ed.zone      ~= "" then parts[#parts+1] = ed.zone end
    if ed.faction   and ed.faction   ~= "" then parts[#parts+1] = ed.faction end
    if ed.expansion and ed.expansion ~= "" then parts[#parts+1] = ed.expansion end
    row._metaFs:SetText(table.concat(parts, "  -  "))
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
    height  = 22,
    factory = HDG.UI.MakeRowFactory({
        layout     = _layoutAcqVendorRow,
        paint      = _paintAcqVendorRow,
        laidOutTag = "_acqVendorLaidOut",
        selectable = true,
        clicks     = "LeftButtonUp",
        wire       = _wireAcqVendorRow,
        resetText  = { "_nameFs", "_metaFs" },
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

-- ===== Cost / placement / chip helpers ===================================
local function _placementLabel(ed)
    if ed.isAllowedIndoors and ed.isAllowedOutdoors then return "Indoor / Outdoor" end
    if ed.isAllowedIndoors then return "Indoor" end
    if ed.isAllowedOutdoors then return "Outdoor" end
    return ""
end

-- ===== Vendor-items list row: icon | name + collected tick | cost ===========
-- acqVendorItemListRow factory: canonical layout/paint/wire split.
local function _layoutAcqItemRow(row)
    HDG.UI:EnsureRowChrome(row)
    -- ARTWORK: above EnsureRowChrome's BACKGROUND fills (zebra/selectedBg).
    local icon = row:CreateTexture(nil, "ARTWORK", nil, 2)
    icon:SetSize(18, 18)
    icon:SetPoint("LEFT", row, "LEFT", 4, 0)
    icon:SetTexCoord(unpack(HDG.Constants.ICON_CROP))
    row._iconTex = icon

    -- Single chips strip at the right edge -- mirrors the left-list-row
    -- pattern; the helper handles which chips apply per ed.
    local chips = row:CreateFontString(nil, "OVERLAY")
    HDG.UI.applyFontRole(chips, "caption")
    chips:SetPoint("RIGHT", row, "RIGHT", -4, 0)
    chips:SetJustifyH("RIGHT")
    row._chipsFs = chips

    local cost = HDG.UI.RowText(row, "caption", "TextDim", "RIGHT")
    row._costFs = cost

    local name = HDG.UI.RowText(row, "body", "Text", "LEFT")
    name:SetPoint("LEFT", icon, "RIGHT", 6, 0)
    row._nameFs = name
end

-- Vendor-items list rows: cost left of the chips, the name between icon and cost.
local function _anchorCostAndName(row)
    _anchorLeftOfChips(row, row._costFs)
    row._nameFs:ClearAllPoints()
    row._nameFs:SetPoint("LEFT",  row._iconTex, "RIGHT", 6, 0)
    row._nameFs:SetPoint("RIGHT", row._costFs,  "LEFT",  -8, 0)
end

-- The item's texture, else its atlas, else the "?" placeholder.
local function _paintItemIcon(tex, ed)
    if ed.iconTexture then
        tex:SetTexture(ed.iconTexture)
    elseif ed.iconAtlas then
        tex:SetAtlas(ed.iconAtlas)
    else
        tex:SetTexture(HDG.Constants.PLACEHOLDER_ICON)
    end
end

local function _paintAcqItemRow(row, ed)
    row._chipsFs:SetText(_gateChips(ed.itemID, ed.questDone, ed.achEarned, ed.repMet))
    _anchorCostAndName(row)
    _paintItemIcon(row._iconTex, ed)
    row._nameFs:SetText(HDG.Theme:CollectionLabel(ed.isCollected, ed.name))

    -- The price, gold and currencies alike, from the catalog's cost line: a
    -- multi-option item (coupons OR gold) carries this row's own option in
    -- costLineVariant (listRows expanded it), any other item its one costLine.
    row._costFs:SetText(ed.costLineVariant or ed.costLine)
end

-- A plain click selects the item; a recipe row selects its recipe too.
local function _onAcqItemRowClick(self)
    local ed = self._ed
    local itemID = ed.itemID
    if _linkedOnShift(itemID) then return end
    CH.Mechanics.SetUITransientView("acquisition", "selectedItemID", itemID)
    CH.Mechanics.SetUITransientView("acquisition", "selectedRecipeItemID",
        ed.kind == "recipe" and itemID or nil)
end

local function _wireAcqItemRow(row, ed)
    row._ed = ed
    row:SetScript("OnClick", _onAcqItemRowClick)
end

-- Recipe rows are interleaved into the vendor item LIST (ed.kind == "recipe"),
-- reusing the item row's layout: profession atlas | "Recipe: <name>" (dim until
-- known) | cost. Chips are blanked and cost re-anchors to the row edge.
local function _paintRecipeListRow(row, ed)
    local atlas = ed.professionAtlas  -- resolved in acq.selected.recipes, not at paint
    if atlas then
        row._iconTex:SetAtlas(atlas)
    else
        row._iconTex:SetTexture(HDG.Constants.PLACEHOLDER_ICON)
    end
    row._chipsFs:SetText("")
    _anchorCostAndName(row)
    row._nameFs:SetText(HDG.Theme:CollectionLabel(ed.isKnown, ed.name))
    row._costFs:SetText(ed.costText)
end

local function _acqItemListRowFactory(template)
    return {
        Configure = function(row, ed)
            HDG.UI:RowFirstPaint(row, "_acqItemListLaidOut", function() _layoutAcqItemRow(row) end)
            HDG.Theme:Register(row, "RowChrome", { selected = ed.selected and true or false })
            if ed.kind == "recipe" then
                _paintRecipeListRow(row, ed)
            else
                _paintAcqItemRow(row, ed)
            end
            _wireAcqItemRow(row, ed)
        end,
        Reset = function(row)
            HDG.UI.ClearRowText(row, "_nameFs", "_costFs")
            row:SetScript("OnClick", nil)
            _clearRowEd(row)
        end,
    }
end
HDG.Rows:Register("acqVendorItemListRow", {
    font    = "body",
    height  = 22,
    factory = _acqItemListRowFactory,
    -- variantIndex disambiguates multi-payment-option items (same itemID, distinct rows).
    key     = function(ed)
        if ed.variantIndex then return "vil_" .. ed.itemID .. "_" .. ed.variantIndex end
        -- exception(nullable): only acq.selected.listRows' per-option copies carry variantIndex
        return "vil_" .. ed.itemID
    end,
})

-- ===== CardGrid cell: acqVendorItemTile =====================================
-- Vendor-detail item tile. Standard anatomy + storage badge + hover tooltip.
-- Click dispatches selectedItemID.
--
-- Tooltip def and click are MODULE-LEVEL and read per-init stamps on the cell
-- (cell._tip*, cell._ed), as the row factories read row._ed: the cell is pooled
-- and re-initialized per item, so a closure per init would be garbage each time.
-- The name in Blizzard's gold, the rest tooltip white (TooltipEngine.COLOR: HDG
-- never re-skins GameTooltip, so a scheme colour could vanish on its background).
local function _acqTileDef(self_)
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

-- Click selects the stamped item; leave drops the hover fill.
local function _onTileClick(self)
    CH.Mechanics.SetUITransientView("acquisition", "selectedItemID", self._ed.itemID)
end
local function _onTileLeave(self)
    self.hoverBg:Hide()
end

HDG.CardGrid:RegisterCellKind("acqVendorItemTile", {
    template = "Button",
    initFunc = function(cell, ed, cfg)
        HDG.CardGrid:EnsureDefaultAnatomy(cell, cfg)
        cell:Show()
        HDG.CardGrid:PaintIcon(cell, ed.iconTexture, ed.iconAtlas, ed.iconModel)
        HDG.CardGrid:PaintCollected(cell, ed.isCollected == true)

        -- Storage badge: only when stored > 1 (1 is the implicit "I have it"
        -- baseline that the checkmark already conveys).
        if (ed.numStored) > 1 then
            HDG.CardGrid:PaintBadge(cell, "x" .. tostring(ed.numStored), 1, 1, 1)
        else
            HDG.CardGrid:PaintBadge(cell, nil)
        end

        cell.label:Hide()
        cell:RegisterForClicks("LeftButtonUp")
        -- Per-init stamps (read by the module-level _acqTileDef / _onTileClick). MUST
        -- be re-stamped every init: the cell is pooled + TE:Attach hooks OnEnter once.
        cell._ed = ed
        _stampTileTip(cell, ed)
        cell:SetScript("OnClick", _onTileClick)
        cell:SetScript("OnLeave", _onTileLeave)
        HDG.TooltipEngine:Attach(cell, _acqTileDef)
    end,
})

-- ===== Controller lifecycle ==================================================

-- Missing is orthogonal to the source chips (ANDs with them). Its tag shows only
-- while it is on, so the tag clears it with the same toggle.
local function _toggleMissing() CH.Mechanics.DispatchNamed("ACQ_TOGGLE_MISSING") end

-- A multi-select axis tag: the toggle with "all" clears the set (reducer contract).
local function _clearAxis(action, key)
    return function() CH.Mechanics.DispatchNamed(action, { [key] = "all" }) end
end

-- The preset tag: re-dispatching the active preset toggles it off (reducer contract).
local function _clearPreset()
    local current = HDG.Selectors:Call("acq.preset", HDG.Store:GetState(), {})
    if current then CH.Mechanics.DispatchNamed("ACQ_SET_PRESET", { value = current }) end
end

-- Current zone: the Zone filter, set once to where the player stands. Enabled
-- only when acq.currentZones holds a zone, so the set is never empty here.
local function _filterToCurrentZone()
    local zones = HDG.Selectors:Call("acq.currentZones", HDG.Store:GetState(), {})
    CH.Mechanics.DispatchNamed("ACQ_SET_ZONE_FILTER", { zones = zones })
end

local SEARCH_BOX = "acquisitionListPanel.search"

-- Explicit, because a focused box is left alone by _reconcileSearchBox.
local function _clearSearchBox(rootFrame) HDG.UI.W(rootFrame, SEARCH_BOX):SetText("") end

-- The list's header: active-filter chips overflow horizontally (the layout engine
-- has no flow/wrap), so clip the list panel -- chips cut off at its edge instead of
-- bleeding into the detail panel; dropdown popups are top-level frames, never
-- clipped. Search dispatches every keystroke (acq.filterQuery feeds the lists), as
-- on Decor. Preset chips: SSoT ACQ_PRESETS; the reducer toggles a re-click off.
function AcquisitionController:_wireListChrome(rootFrame)
    rootFrame.panels.acquisitionListPanel:SetClipsChildren(true)
    HDG.UI.WireSearchBox(rootFrame, SEARCH_BOX, "acquisition", "searchQuery")
    for _, p in ipairs(HDG.Constants.ACQ_PRESETS) do
        HDG.UI.OnClick(rootFrame, "acquisitionListPanel.preset_" .. p.value, function()
            CH.Mechanics.DispatchNamed("ACQ_SET_PRESET", { value = p.value })
        end)
    end
end

-- Missing, Current zone, the Advanced filters toggle (its `visible` binding
-- cascades to the children), and Reset: an atomic clear of every filter axis. The
-- search editbox is user-driven, so Reset blanks it explicitly.
function AcquisitionController:_wireFilters(rootFrame)
    HDG.UI.OnClick(rootFrame, "acquisitionListPanel.missingToggle", _toggleMissing)
    HDG.UI.OnClick(rootFrame, "acquisitionListPanel.currentZone", _filterToCurrentZone)
    HDG.UI.OnClick(rootFrame, "acquisitionListPanel.advancedToggle", function()
        CH.Mechanics.DispatchNamed("ACQ_TOGGLE_ADVANCED_FILTERS")
    end)
    HDG.UI.OnClick(rootFrame, "acquisitionListPanel.resetFilters", function()
        CH.Mechanics.DispatchNamed("UI_FILTER_RESET", { tab = "acquisition" })
        _clearSearchBox(rootFrame)
    end)
end

-- Filter tag chips: a click clears its axis. The tags are LayoutConfig._activeFilterTags
-- (the SSoT); one without a reset here is an error at Wire, not a dead chip.
function AcquisitionController:_wireFilterTags(rootFrame)
    local TAG_RESETS = {
        search    = function()
            CH.Mechanics.SetUITransientView("acquisition", "searchQuery", "")
            _clearSearchBox(rootFrame)
        end,
        faction   = _clearAxis("ACQ_TOGGLE_FACTION",   "faction"),
        expansion = _clearAxis("ACQ_TOGGLE_EXPANSION", "expansion"),
        zone      = _clearAxis("ACQ_TOGGLE_ZONE",      "zone"),
        rep       = _clearAxis("ACQ_TOGGLE_REP",       "rep"),
        source    = _clearAxis("ACQ_TOGGLE_SOURCE",    "source"),
        currency  = _clearAxis("ACQ_TOGGLE_CURRENCY",  "currency"),
        preset    = _clearPreset,
        missing   = _toggleMissing,
    }
    for _, tag in ipairs(HDG.LayoutConfig._activeFilterTags) do
        local reset = TAG_RESETS[tag.axis] or error(("_wireFilterTags: no reset for the %q tag"):format(tag.axis))
        HDG.UI.OnClick(rootFrame, "acquisitionListPanel.tag_" .. tag.axis, reset)
    end
end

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

-- Selection highlight follows state on the vendor list.
function AcquisitionController:_wireLists(rootFrame)
    HDG.UI.W(rootFrame, "acquisitionListPanel.vendorList"):WireStoreSelectionSync(
        "session.ui.acquisition.selectedNpcID", _isSelectedVendor)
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

-- The vendor's items as a grid or a list (account-persisted).
function AcquisitionController:_wireItemsView(rootFrame)
    HDG.UI.OnClick(rootFrame, "acquisitionDetailPanel.itemsViewGridBtn", function()
        CH.Mechanics.DispatchNamed("ACQ_SET_ITEMS_VIEW_MODE", { mode = "grid" })
    end)
    HDG.UI.OnClick(rootFrame, "acquisitionDetailPanel.itemsViewListBtn", function()
        CH.Mechanics.DispatchNamed("ACQ_SET_ITEMS_VIEW_MODE", { mode = "list" })
    end)
end

-- + Shopping list: the picked item, from this vendor.
local function _addSelectedItemToCart()
    local state = HDG.Store:GetState()
    local item  = HDG.Selectors:Call("acq.selectedItem", state, {})
    if not item then return end  -- exception(nullable): no item selected, or its catalog row not loaded
    CH.Mechanics.AddToShoppingList(item.itemID, HDG.Selectors:Call("acq.selectedNpcID", state, {}), "vendor cart")
end

function AcquisitionController:_wireCart(rootFrame)
    HDG.UI.OnClick(rootFrame, "acquisitionDetailPanel.selectedAddToCartBtn", _addSelectedItemToCart)
end

-- The itemID of a decor link, or nil for any other link.
local function _decorLinkItemID(link)
    local kind, payload = strsplit(":", link, 2)
    return kind == "hdgrdecor" and tonumber(payload) or nil
end

-- |Hhdgrdecor:<itemID>|h on the selected item's name (acq.selectedItem.name):
-- click opens the item's Decor entry, where + Shopping list, notes and the model live.
local function _onDecorLinkClick(_, link)
    local itemID = _decorLinkItemID(link)
    if not itemID then return end
    CH.Mechanics.JumpToDecor(itemID)
end

local DECOR_LINK_HINTS = { leftText = "locale:ACQ_DECOR_LINK_HINT" }

local function _onDecorLinkEnter(self, link)
    if not _decorLinkItemID(link) then return end
    local lines = {}
    HDG.TooltipEngine.AppendClickHints(lines, DECOR_LINK_HINTS)
    HDG.TooltipEngine:Show(self, { anchor = "ANCHOR_CURSOR", extraLines = lines })
end

function AcquisitionController:_wireDecorHyperlink(rootFrame)
    HDG.UI.WireHyperlinkHost(rootFrame, "acquisitionDetailPanel.selectedName", _onDecorLinkClick, _onDecorLinkEnter)
end

function AcquisitionController:Wire(rootFrame)
    -- List panel
    self:_wireListChrome(rootFrame)
    self:_wireLists(rootFrame)
    self:_wireFilters(rootFrame)
    self:_wireFilterTags(rootFrame)
    self:_wireMapButtons(rootFrame)
    -- Detail panel
    self:_wireVendorNav(rootFrame)
    self:_wireWowheadButton(rootFrame)
    self:_wireVendorNoteBox(rootFrame)
    self:_wireItemsView(rootFrame)
    self:_wireCart(rootFrame)
    self:_wireDecorHyperlink(rootFrame)
end

-- Search box reconcile: state is the SSoT (JumpToVendor clears searchQuery from
-- another window); never clobber mid-typing.
local function _reconcileSearchBox(rootFrame, query)
    local sb = HDG.UI.W(rootFrame, SEARCH_BOX)
    if not sb:HasFocus() and sb:GetText() ~= query then sb:SetText(query) end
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
    _reconcileSearchBox(rootFrame, acqUI.searchQuery)
    local vendors = HDG.Selectors:Call("acq.vendors", state, {})
    if #vendors == 0 or _selectionListed(vendors, acqUI) then return end
    local first = vendors[1]
    _autoSelectPending = true
    CH.Mechanics.SelectVendor(first.npcID, first.name, first.catalogZone)
end

HDG.Controllers:Register("acquisition", AcquisitionController)
