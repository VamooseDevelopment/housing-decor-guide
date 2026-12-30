-- HDGR_Controller_StylesOpen.lua
-- ============================================================================
-- An opened set, drawn and wired: the list beside it, its parts, the pictures of its decor
-- and the box along the foot. What shows is HDGR_Selectors_StylesOpen.lua.

HDG = HDG or {}
local C        = HDG.Constants
local G        = C.STYLE_STAGE
local CH       = HDG.ControllerHelpers
local Dialogs  = HDG.StyleDialogs
local Pictures = HDG.DecorStageController.Pictures

local function _dispatch(name, payload) CH.Mechanics.DispatchNamed(name, payload) end
local function _read(selector) return HDG.Selectors:Call(selector, HDG.Store:GetState(), {}) end
local function _setDetail(key, value) _dispatch("STYLES_DETAIL_SET", { key = key, value = value }) end

-- ===== The list beside it ====================================================

local function _layoutSideRow(row)
    row._countFs = HDG.UI.RowText(row, "small", "Text", "RIGHT")
    row._countFs:SetPoint("RIGHT", -8, 0)
    row._countFs:SetWordWrap(false)
    row._nameFs = HDG.UI.RowText(row, "body", "Text", "LEFT")
    row._nameFs:SetPoint("LEFT", 8, 0)
    row._nameFs:SetPoint("RIGHT", row._countFs, "LEFT", -6, 0)
    row._nameFs:SetWordWrap(false)
end
local function _paintSideRow(row, ed)
    local role = ed.isDone and "TextSuccess" or "Text"   -- as on the cards of Browse
    HDG.Theme:Register(row._nameFs, role)
    HDG.Theme:Register(row._countFs, role)
    row._nameFs:SetText(ed.name)
    row._countFs:SetText(ed.count)
end
local function _onSideRowClick(self) _dispatch("STYLES_SELECT_COLLECTION", { collectionID = self._setID }) end

HDG.Rows:Register("styleSideRow", {
    font    = "body",
    height  = 27,
    factory = HDG.UI.MakeRowFactory({
        layout     = _layoutSideRow,
        paint      = _paintSideRow,
        laidOutTag = "_styleSideLaidOut",
        selectable = true,
        clicks     = "LeftButtonUp",
        wire       = function(row, ed)
            row._setID = ed.id
            row:SetScript("OnClick", _onSideRowClick)
        end,
        resetText  = { "_nameFs", "_countFs" },
    }),
    key     = function(ed) return ed.id end,
})

-- ===== Its parts =============================================================

local function _onPartClick(self) _setDetail("part", self._part) end
HDG.ChipStrip:RegisterCellKind("stylePartChip", {
    constructor = function(parent, cfg)
        local chip = HDG.ChipStrip:DefaultChipConstructor(parent, cfg)
        chip:RegisterForClicks("LeftButtonUp")
        return chip
    end,
    binder = function(chip, item)
        if not item then return chip:Hide() end
        HDG.UI:EnsureChipChrome(chip)
        chip:Show()
        chip:SetText(item.label)
        HDG.Theme:Register(chip, "Button", { variant = "chip", active = item.isPicked })
        chip._part = item.part
        chip:SetScript("OnClick", _onPartClick)
    end,
    sizer = function(item, cfg) return HDG.ChipStrip:DefaultChipSizer({ label = item.label }, cfg) end,
})

-- ===== Its decor =============================================================

-- The picked decor as last read from the Store: the grid's mark.
local _pickedID
local function _isPicked(ed) return _pickedID ~= nil and ed.itemID == _pickedID end

-- A click picks a piece, and again lets it go. Shift-click links it in chat.
local function _onPieceClick(self)
    local ed = self._ed
    if ed.isBand then return end
    if IsShiftKeyDown() then return HDG.UI.LinkItem(ed.itemID) end
    _dispatch("STYLES_DETAIL_SELECT_ITEM", { itemID = not _isPicked(ed) and ed.itemID or nil })
end

local PIECE_PARTS = { "bg", "icon", "_nameFs", "_check", "_countFs" }
local function _layoutPiece(cell, cfg)
    Pictures.LayoutPiece(cell, cfg)
    cell:SetScript("OnClick", _onPieceClick)
    HDG.TooltipEngine:Attach(cell, HDG.TooltipRecipes.DecorRow)
    cell._foldBtn = HDG.UI.RowButton(cell, "", 60, 21)
    HDG.UI.applyFontRole(cell._foldBtn:GetFontString(), "small")
    cell._foldBtn:SetPoint("RIGHT", cell, "RIGHT", -6, 0)
    cell._foldBtn:SetScript("OnClick", function() _dispatch("STYLES_DETAIL_TOGGLE_LOOSE") end)
end

local function _paintBand(cell, ed)
    cell._itemID, cell._name = nil, nil
    Pictures.PaintHeading(cell, ed, PIECE_PARTS)
    cell._foldBtn:SetText(ed.button or "")   -- exception(optional): "Nothing here fits" has no button
end
local function _paintPiece(cell, ed, cfg)
    cell._itemID, cell._name = ed.itemID, ed.name   -- the tooltip's
    Pictures.ShowParts(cell, cfg, PIECE_PARTS)
    HDG.CardGrid:PaintIcon(cell, ed.iconTexture, ed.iconAtlas, ed.iconModel)
    HDG.CardGrid:PaintSelected(cell, _isPicked(ed))
    cell._nameFs:SetText(HDG.Theme:CollectionLabel(ed.isCollected, ed.name))
    cell._check:SetShown(ed.isCollected)
    cell._countFs:SetText(ed.numStored > 1 and "x" .. ed.numStored or "")   -- one is what the tick says
end

HDG.CardGrid:RegisterCellKind("stylePiece", {
    template = "Button",
    initFunc = function(cell, ed, cfg)
        if not cell._laidOut then
            _layoutPiece(cell, cfg)
            cell._laidOut = true
        end
        cell:Show()
        cell._ed = ed
        cell._foldBtn:SetShown(ed.button ~= nil)
        if ed.isBand then return _paintBand(cell, ed) end
        _paintPiece(cell, ed, cfg)
    end,
    resetFunc = function(_pool, cell) cell._ed, cell._itemID, cell._name = nil, nil, nil end,
})

-- The picked piece in the box along the foot; a click opens it in the Decor browser.
local function _onShowInDecor() CH.Mechanics.JumpToDecor(HDG.Store:GetState().session.ui.styles.detail.selectedItemID) end
HDG.CardGrid:RegisterCellKind("stylePickPicture", {
    template = "Button",
    initFunc = function(cell, ed)
        if not cell._laidOut then
            Pictures.LayoutStrip(cell, function(self) CH.Mechanics.JumpToDecor(self._ed.itemID) end)
            cell.icon:SetSize(G.PICTURE - 24, G.PICTURE - 24)
            cell._laidOut = true
        end
        cell._ed = ed   -- the tooltip's
        HDG.CardGrid:PaintIcon(cell, ed.iconTexture, ed.iconAtlas, ed.iconModel)
    end,
})

-- ===== Wiring ================================================================

local StylesOpenController = {}

local function _wireSide(rootFrame)
    HDG.UI.OnClick(rootFrame, "stylesSidePanel.back", function() _dispatch("STYLES_SET_VIEW", { view = "landing" }) end)
    HDG.UI.WireTextChanged(HDG.UI.W(rootFrame, "stylesSidePanel.search"), function(text) _setDetail("sideSearch", text) end)
    HDG.UI.W(rootFrame, "stylesSidePanel.list"):WireStoreSelectionSync("session.ui.styles.selectedID",
        function(ed, id) return ed.id == id end)
end

local function _wireSet(rootFrame)
    local onClick = HDG.UI.OnClick
    local function openID() return HDG.Store:GetState().session.ui.styles.selectedID end
    onClick(rootFrame, "stylesStagePanel.editBtn", function() _dispatch("STYLES_EDIT_STYLE", { collectionID = openID() }) end)
    onClick(rootFrame, "stylesStagePanel.categoryBtn", function(btn)
        local set = _read("styles.open.set")
        Dialogs.FileInto(btn, set.id, set.name, set.def.categoryID)
    end)
    onClick(rootFrame, "stylesStagePanel.exportBtn", function() Dialogs.Export(openID()) end)
    onClick(rootFrame, "stylesStagePanel.deleteBtn", function() Dialogs.Delete(openID(), _read("styles.open.name")) end)
    onClick(rootFrame, "stylesStagePanel.sourceLink", function(btn)
        HDG.UI:UrlCopyPopup():ShowAt(btn, _read("styles.detail.sourceUrl"))
    end)
    onClick(rootFrame, "stylesStagePanel.addMissing", function()
        CH.Mechanics.AddAllToShoppingList(_read("styles.open.missing").ids, "styles")
    end)
    onClick(rootFrame, "stylesStagePanel.uncollected", function() _setDetail("uncollected", not _read("styles.open.isUncollected")) end)
    HDG.UI.WireTextChanged(HDG.UI.W(rootFrame, "stylesStagePanel.search"), function(text) _setDetail("search", text) end)
end

local PICK_PATHS = { "session.ui.styles.detail.selectedItemID" }
local function _wirePick(rootFrame)
    local grid = HDG.UI.W(rootFrame, "stylesStagePanel.pieces")
    local mark = HDG.UI.SelectionMarks(grid, grid._scrollBox, _isPicked)
    HDG.Store:Subscribe(function(_, invalidation)
        if not HDG.Paths.MatchesAny(PICK_PATHS, invalidation) then return end
        local id = HDG.Store:GetState().session.ui.styles.detail.selectedItemID
        if id == _pickedID then return end
        _pickedID = id
        mark(id, true)
    end)
    HDG.UI.OnClick(rootFrame, "stylesPickPanel.hideBtn", function() _dispatch("STYLES_DETAIL_SELECT_ITEM", {}) end)
    HDG.UI.OnClick(rootFrame, "stylesPickPanel.showInDecorBtn", _onShowInDecor)
    HDG.UI.OnClick(rootFrame, "stylesPickPanel.addToCartBtn", function() CH.Mechanics.AddToShoppingList(_pickedID, nil, "styles") end)
end

function StylesOpenController:Wire(rootFrame)
    _wireSide(rootFrame)
    _wireSet(rootFrame)
    _wirePick(rootFrame)
end

function StylesOpenController:Refresh() end   -- the bindings push everything

HDG.Controllers:Register("stylesOpen", StylesOpenController)
