-- HDG.DecorStageController
-- ============================================================================
-- The Decor screen's large picture and what lies over it: the "How to get it" rows, the
-- pictures (the list's own, the wall of a selection, Full view's strip, the choice of
-- backgrounds), Full view, the fold and the note. What each shows is
-- UI/HDGR_Selectors_DecorStage.lua; the list and its filters are Controller_Decor's.

HDG = HDG or {}
HDG.DecorStageController = HDG.DecorStageController or {}

local DecorStageController = HDG.DecorStageController
local CH = HDG.ControllerHelpers
local A  = HDG.Constants.ACTIONS
local STAGE = HDG.Constants.DECOR_STAGE

local function _read(selector)
    return HDG.Selectors:Call(selector, HDG.Store:GetState(), {})
end
local function _setDecor(key, value) CH.Mechanics.SetUITransientView("decor", key, value) end

-- ===== How to get it / Where to get them: one row ============================
-- [chip 78] [text, a link where it opens something] ... [meta] [button] [button]

local CHIP_W, BTN_H, BTN_PAD, BTN_GAP = 78, 20, 16, 4

local LINKS = {
    vendor      = function(id) CH.Mechanics.JumpToVendor(id, nil, nil) end,
    achievement = function(id) HDG.UI.OpenAchievement(id) end,
}
local BUTTONS = {
    waypoint = { text = "ACQ_WAYPOINT", click = function(ed) HDG.UI.WaypointToVendor(ed.vendor) end },
    map      = { text = "COMMON_MAP",   click = function(ed) HDG.UI.ShowVendorOnMap(ed.vendor) end },
    steps    = { text = "DQ_QUEST_STEPS_BTN", click = function()
        CH.Mechanics.JumpToDecorQuests(_read("decorQuests.decorTabShow"))
    end },
    queue    = { text = "DECOR_QUEUE_BTN", click = function()
        local item = _read("decor.selectedItem")
        HDG.UI.QueueRecipe(item.itemID, item.itemID, item.name)
    end },
}

local function _onHowButton(btn) BUTTONS[btn._does].click(btn:GetParent()._ed) end

local function _layoutHowRow(row)
    row._chipFs = HDG.UI.RowText(row, "small", "Text", "LEFT")
    row._chipFs:SetPoint("LEFT", row, "LEFT", 6, 0)
    row._chipFs:SetWidth(CHIP_W)
    row._chipFs:SetWordWrap(false)
    row._btns = {}
    for i = 1, 2 do
        local b = HDG.UI.RowButton(row, "", 40, BTN_H)
        b:RegisterForClicks("LeftButtonUp")
        b:SetScript("OnClick", _onHowButton)
        row._btns[i] = b
    end
    row._metaFs = HDG.UI.RowText(row, "body", "Text", "RIGHT")
    row._metaFs:SetWordWrap(false)
    row._nameFs = HDG.UI.RowText(row, "body", "Text", "LEFT")
    row._nameFs:SetPoint("LEFT", row, "LEFT", CHIP_W + 8, 0)
    row._nameFs:SetPoint("RIGHT", row._metaFs, "LEFT", -8, 0)
    row._nameFs:SetWordWrap(false)
    HDG.TooltipEngine:Attach(row, HDG.TooltipRecipes.DecorHowRow)
end

-- The row's buttons from the right; the last takes the edge. Returns how much they take.
local function _paintHowButtons(row, names)
    local right = 4
    for i = 2, 1, -1 do
        local b, does = row._btns[i], names[i]
        b._does = does
        b:SetShown(does ~= nil)
        if does then
            b:SetText(HDG.Locale:Get(BUTTONS[does].text))
            b:SetWidth(math.ceil(b:GetFontString():GetUnboundedStringWidth()) + BTN_PAD)
            b:SetPoint("RIGHT", row, "RIGHT", -right, 0)
            right = right + b:GetWidth() + BTN_GAP
        end
    end
    return right
end

local function _paintHowRow(row, ed)
    row._ed = ed
    row._chipFs:SetText(ed.chip)
    row._metaFs:SetText(ed.meta)
    row._metaFs:SetPoint("RIGHT", row, "RIGHT", -(_paintHowButtons(row, ed.buttons) + 4), 0)
    row._nameFs:SetText(ed.text)
    if ed.link then
        HDG.UI:ShowNameLink(row, row._nameFs, HDG.TooltipRecipes["DecorHow_" .. ed.link.kind], function()
            LINKS[ed.link.kind](ed.link.id)
        end)
    else
        HDG.UI.HideTextLink(row._nameFs)
    end
end

HDG.Rows:Register("decorHowRow", {
    font    = "body",
    height  = STAGE.PLAQUE_ROW,
    factory = HDG.UI.MakeRowFactory({
        layout     = _layoutHowRow,
        paint      = _paintHowRow,
        laidOutTag = "_decorHowLaidOut",
        resetText  = { "_chipFs", "_nameFs", "_metaFs" },
        reset      = function(row) row._ed = nil end,
    }),
    key     = function(ed) return ed.key end,
})

-- ===== Pictures ===============================================================

local ATLAS_CHECK = "common-icon-checkmark"
local NAME_H = 26

local function _tile(cell)
    cell.bg = cell:CreateTexture(nil, "BACKGROUND")
    cell.bg:SetPoint("TOPLEFT")
    cell.bg:SetPoint("TOPRIGHT")
    cell.icon = cell:CreateTexture(nil, "ARTWORK")
    cell.icon:SetPoint("CENTER", cell.bg, "CENTER")
    cell.icon:Hide()
    cell.hover = cell:CreateTexture(nil, "HIGHLIGHT")
    cell.hover:SetAllPoints(cell.bg)
    cell.hover:SetAtlas(HDG.CardGrid.CELL_ATLAS_DEFAULT)
    cell.hover:SetBlendMode("ADD")
    cell:RegisterForClicks("LeftButtonUp", "RightButtonUp")
end

-- The catalog's picture of a decor, or its model where the game has no picture.
local function _paintCatalogIcon(cell, itemID)
    local row = HDG.HousingCatalogObserver:GetRow(itemID) or {}   -- exception(nullable): the catalog is cold; the tile keeps the placeholder
    HDG.CardGrid:PaintIcon(cell, row.iconTexture, row.iconAtlas, row.iconModel)
end

-- ===== The list as pictures ==================================================

local _pickStates = {}   -- decor.pickStates, as last read for the grid

-- A picture with its name under it, for decor and for pets; a heading in the same grid
-- hides them and writes its words across.
local function _layoutNamed(cell, cfg)
    _tile(cell)
    cell.bg:SetHeight(cfg.cellHeight - NAME_H)
    cell.icon:SetSize(cfg.cellHeight - NAME_H - 12, cfg.cellHeight - NAME_H - 12)
    cell._nameFs = HDG.UI.RowText(cell, "caption", "Text", "CENTER")
    cell._nameFs:SetPoint("TOPLEFT", cell.bg, "BOTTOMLEFT", 1, -1)
    cell._nameFs:SetPoint("BOTTOMRIGHT", cell, "BOTTOMRIGHT", -1, 0)
    cell._nameFs:SetJustifyV("TOP")
    cell._nameFs:SetMaxLines(2)
    cell._headFs = HDG.UI.RowText(cell, "body", "TextStatus", "LEFT")
    cell._headFs:SetPoint("LEFT", cell, "LEFT", 6, 0)
end

-- How far in from a picture's side its corner marks and the decor stay: the frame's cut
-- corners grow with it.
local function _edge(width) return math.max(6, math.floor(width * 0.09)) end

-- The same with a tick once collected and a count beside it (Shop by Vendor's goods too).
local function _layoutPiece(cell, cfg)
    _layoutNamed(cell, cfg)
    cell._check = cell:CreateTexture(nil, "OVERLAY")
    cell._check:SetSize(12, 12)
    cell._check:SetPoint("TOPRIGHT", cell.bg, "TOPRIGHT", -6, -6)
    cell._check:SetAtlas(ATLAS_CHECK)
    cell._countFs = HDG.UI.RowText(cell, "small", "Text", "RIGHT")
    cell._countFs:SetPoint("RIGHT", cell._check, "LEFT", -2, 0)
end

local function _layoutPicture(cell, cfg)
    _layoutPiece(cell, cfg)
    cell._fav = cell:CreateTexture(nil, "OVERLAY")
    cell._fav:SetSize(14, 14)
    cell._fav:SetPoint("TOPLEFT", cell.bg, "TOPLEFT", 5, -5)
    cell._fav:SetAtlas(HDG.Constants.FAVORITE_ATLAS)
    HDG.TooltipEngine:Attach(cell, HDG.TooltipRecipes.DecorRow)
end

local PIECE_PARTS = { "bg", "icon", "_nameFs", "_check", "_countFs", "_fav" }

-- A heading among the pictures (Best fit first, Acquired, how well a pet fits): its words
-- across the grid.
local function _paintHeading(cell, ed, parts)
    for _, part in ipairs(parts) do cell[part]:Hide() end
    if cell.model then cell.model:Hide() end   -- exception(nullable): only a cell that drew a model has one
    cell:SetHeight(ed.height)
    cell:EnableMouse(false)
    cell._headFs:SetText(ed.name)
    cell._headFs:Show()
end
local function _showParts(cell, cfg, parts)
    for _, part in ipairs(parts) do cell[part]:Show() end
    cell:SetSize(cfg.cellSize, cfg.cellHeight)
    cell:EnableMouse(true)
    cell._headFs:Hide()
end

local function _paintPiece(cell, ed, cfg)
    _showParts(cell, cfg, PIECE_PARTS)
    cell._itemID, cell._name = ed.itemID, ed.name   -- the tooltip's
    _paintCatalogIcon(cell, ed.itemID)
    HDG.CardGrid:PaintSelected(cell, _pickStates[ed.variantKey] ~= nil)
    cell._nameFs:SetText(HDG.Theme:CollectionLabel(ed.isCollected, ed.name))
    cell._check:SetShown(ed.isCollected)
    cell._countFs:SetText(ed.shownCount > 0 and ed.shownCount or "")
    cell._fav:SetShown(ed.isFavorite)
end

local function _onPictureLeft(cell) HDG.DecorPicks.Click(cell._ed) end
local function _onPictureRight(cell) HDG.DecorController.ToggleFavorite(cell._ed.itemID, cell._ed.name) end

HDG.CardGrid:RegisterCellKind("decorPicture", {
    template = "Button",
    initFunc = function(cell, ed, cfg)
        if not cell._laidOut then
            _layoutPicture(cell, cfg)
            cell._laidOut = true
        end
        cell:Show()
        cell._ed = ed
        if ed.isBand then
            cell._itemID, cell._name = nil, nil
            return _paintHeading(cell, ed, PIECE_PARTS)
        end
        _paintPiece(cell, ed, cfg)
        HDG.UI.WireLeftRightClick(cell, _onPictureLeft, _onPictureRight)
    end,
    resetFunc = function(_pool, cell) cell._ed, cell._itemID, cell._name = nil, nil, nil end,
})

local PICK_PATHS = { "session.ui.decor.picks", "session.ui.decor.selectedVariantKey" }

-- The grid's marks follow the selection; a piece picked by the arrow keys, or from another
-- screen, scrolls into view.
local function _wireGrid(grid)
    HDG.UI.WireArrowKeys(grid, HDG.DecorPicks.Step)
    local mark = HDG.UI.SelectionMarks(grid, grid._scrollBox,
        function(ed, key) return key ~= nil and ed.variantKey == key end)
    HDG.Store:Subscribe(function(actionType, invalidation)
        if not HDG.Paths.MatchesAny(PICK_PATHS, invalidation) then return end
        _pickStates = _read("decor.pickStates")
        mark(_read("decor.selectedVariantKey"), HDG.Store:GetActionMeta(actionType).retainsScroll)
    end)
end

-- ===== Several selected: the wall ============================================

local function _onWallClick(cell) HDG.DecorPicks.Drop(cell._ed.itemID, cell._ed.variantKey) end

local function _layoutWallPicture(cell)
    local ground = CreateFrame("Frame", nil, cell, "BackdropTemplate")
    ground:SetAllPoints()
    ground:SetFrameLevel(math.max(0, cell:GetFrameLevel() - 1))   -- under the cell, so its texts and model draw over it
    HDG.Theme:Register(ground, "FilterBlock", { active = false })
    cell._ground = ground
    cell.icon = cell:CreateTexture(nil, "ARTWORK")
    cell.icon:SetPoint("TOPLEFT", cell, "TOPLEFT", 6, -6)
    cell.icon:SetPoint("BOTTOMRIGHT", cell, "BOTTOMRIGHT", -6, 24)
    cell._nameFs = HDG.UI.RowText(cell, "small", "Text", "CENTER")
    cell._nameFs:SetPoint("BOTTOMLEFT", cell, "BOTTOMLEFT", 6, 6)
    cell._nameFs:SetPoint("BOTTOMRIGHT", cell, "BOTTOMRIGHT", -6, 6)
    cell._nameFs:SetWordWrap(false)
    local x = HDG.UI.RowText(cell, "body", "TextStatus", "RIGHT")
    x:SetPoint("TOPRIGHT", cell, "TOPRIGHT", -8, -6)
    x:SetText("x")
    cell:RegisterForClicks("LeftButtonUp")
    cell:SetScript("OnClick", _onWallClick)
    cell:SetScript("OnEnter", function(self) HDG.Theme:SetState(self._ground, { active = true }) end)
    cell:SetScript("OnLeave", function(self) HDG.Theme:SetState(self._ground, { active = false }) end)
    HDG.TooltipEngine:Attach(cell, HDG.TooltipRecipes.DecorWallPicture)
end

HDG.CardGrid:RegisterCellKind("decorWallPicture", {
    template = "Button",
    initFunc = function(cell, ed)
        if not cell._laidOut then
            _layoutWallPicture(cell)
            cell._laidOut = true
        end
        cell._ed = ed
        cell._nameFs:SetText(ed.name)
        local info = HDG.HousingCatalogObserver:Resolve(ed.itemID) or {}   -- exception(nullable): a record the client has not loaded; the tile keeps the placeholder
        HDG.CardGrid:PaintIcon(cell, info.iconTexture, info.iconAtlas, info.asset)
    end,
})

-- ===== Full view's strip =====================================================

local function _layoutStrip(cell, onClick)
    _tile(cell)
    cell.bg:SetPoint("BOTTOMRIGHT")
    cell.icon:SetSize(64, 64)
    cell:SetScript("OnClick", onClick)
    HDG.TooltipEngine:Attach(cell, HDG.TooltipRecipes.DecorStripPicture)
end
-- The Pets half and Shop by Vendor draw their pictures with these.
DecorStageController.Pictures = {
    Layout = _layoutNamed, LayoutPiece = _layoutPiece, LayoutStrip = _layoutStrip, ShowParts = _showParts, PaintHeading = _paintHeading,
    NAME_HEIGHT = NAME_H,
    Edge = _edge,
}

local function _onStripClick(cell) CH.Mechanics.SelectDecor(cell._ed.itemID, cell._ed.variantKey) end

HDG.CardGrid:RegisterCellKind("decorStripPicture", {
    template = "Button",
    initFunc = function(cell, ed)
        if not cell._laidOut then
            _layoutStrip(cell, _onStripClick)
            cell._laidOut = true
        end
        cell._ed = ed
        _paintCatalogIcon(cell, ed.itemID)
        HDG.CardGrid:PaintSelected(cell, ed.isShown)
    end,
})

-- ===== The choice of backgrounds =============================================

local MEDIA = "Interface\\AddOns\\HousingDecorGuide\\textures\\"
-- The three that are not the game's own art; the rest are atlases by name.
local OWN_BACKGROUNDS = {
    default = function(tex) tex:SetTexture(MEDIA .. "model_bg_tile") end,
    black   = function(tex) tex:SetColorTexture(0, 0, 0, 1) end,
    logo    = function(tex) tex:SetTexture(MEDIA .. "Vamoose_HDG_400") end,
}

local function _paintBackground(tex, value)
    tex:SetAtlas("")   -- drop the last atlas's crop before a plain file
    tex:SetTexCoord(0, 1, 0, 1)
    local own = OWN_BACKGROUNDS[value]
    if own then own(tex) else tex:SetAtlas(value) end
end

local function _onBackgroundClick(cell)
    HDG.Store:Dispatch({ type = A.CONFIG_SET, payload = { key = "decorPreviewBg", value = cell._ed.value } })
    _setDecor("backgroundOpen", false)
end

local function _layoutBackground(cell)
    local ground = CreateFrame("Frame", nil, cell, "BackdropTemplate")
    ground:SetAllPoints()
    ground:SetFrameLevel(math.max(0, cell:GetFrameLevel() - 1))
    HDG.Theme:Register(ground, "FilterBlock", { active = false })
    cell._ground = ground
    cell._picture = cell:CreateTexture(nil, "ARTWORK")
    cell._picture:SetPoint("TOPLEFT", 2, -2)
    cell._picture:SetPoint("BOTTOMRIGHT", -2, 18)
    cell._nameFs = HDG.UI.RowText(cell, "small", "Text", "CENTER")
    cell._nameFs:SetPoint("BOTTOMLEFT", 2, 3)
    cell._nameFs:SetPoint("BOTTOMRIGHT", -2, 3)
    cell._nameFs:SetWordWrap(false)
    cell:RegisterForClicks("LeftButtonUp")
    cell:SetScript("OnClick", _onBackgroundClick)
end

HDG.CardGrid:RegisterCellKind("decorBackground", {
    template = "Button",
    initFunc = function(cell, ed)
        if not cell._laidOut then
            _layoutBackground(cell)
            cell._laidOut = true
        end
        cell._ed = ed
        _paintBackground(cell._picture, ed.value)
        cell._nameFs:SetText(ed.text)
        HDG.Theme:SetState(cell._ground, { active = ed.isChosen })
    end,
})

-- ===== Wiring =================================================================

local function _setFullView(on)
    _setDecor("backgroundOpen", false)
    _setDecor("fullView", on)
end

-- Background and Full view, over either half's picture.
function DecorStageController.WireViewButtons(rootFrame, panel)
    HDG.UI.OnClick(rootFrame, panel .. ".fullViewBtn", function() _setFullView(not _read("decor.isFullView")) end)
    HDG.UI.OnClick(rootFrame, panel .. ".backgroundBtn", function()
        _setDecor("backgroundOpen", not _read("decor.isBackgroundOpen"))
    end)
end

function DecorStageController:Wire(rootFrame)
    local onClick = HDG.UI.OnClick
    _wireGrid(HDG.UI.W(rootFrame, "decorPanel.grid"))

    DecorStageController.WireViewButtons(rootFrame, "decorNamePanel")
    onClick(rootFrame, "decorNamePanel.previousBtn", function() HDG.DecorPicks.Step(-1) end)
    onClick(rootFrame, "decorNamePanel.nextBtn",     function() HDG.DecorPicks.Step(1) end)
    onClick(rootFrame, "decorPlaquePanel.foldBtn", function()
        HDG.Store:Dispatch({ type = A.DECOR_TOGGLE_HOW })
    end)
    onClick(rootFrame, "decorDetailPanel.noteBtn", function()
        _setDecor("noteOpen", not _read("decor.isNoteOpen"))
    end)
    onClick(rootFrame, "decorDetailPanel.wowheadBtn", function(btn)
        HDG.UI:UrlCopyPopup():ShowAt(btn, _read("decor.stage.wowheadUrl"))
    end)
end

function DecorStageController:Refresh() end   -- the bindings push everything

HDG.Controllers:Register("decorStage", DecorStageController)
