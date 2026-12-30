-- HDG.CraftRowActs
-- ============================================================================
-- What Recipes draws in its lists: the recipes and the queue at the side, a recipe's
-- materials, the whole queue's, and the queue in pictures along the foot. The screen's
-- buttons are HDGR_Controller_Recipes.lua's.
-- Click and tooltip handlers are module-level and read what the paint stamped on the frame
-- (row._ed), as in Recipe Sources.

HDG = HDG or {}
HDG.CraftRowActs = HDG.CraftRowActs or {}
local Acts = HDG.CraftRowActs
local CH = HDG.ControllerHelpers
local P  = HDG.Constants.CRAFT_STAGE
local W  = HDG.CraftWords
local Pictures = HDG.DecorStageController.Pictures

local WHITE = "Interface\\Buttons\\WHITE8X8"
local CHECK_ATLAS = "common-icon-checkmark"

local function _text(key) return HDG.Locale:Get(key) end
local function _dispatch(name, payload) CH.Mechanics.DispatchNamed(name, payload) end

-- ===== What a click does ======================================================
-- A recipe goes by the item it crafts: `itemID` is its recipeID too.

function Acts.Pick(itemID) _dispatch("RECIPES_SELECT_RECIPE", { recipeID = itemID }) end
-- One in the queue; nil = everything in it.
function Acts.PickQueued(itemID) _dispatch("RECIPES_PICK_QUEUED", { recipeID = itemID }) end
function Acts.Add(itemID, name, qty) HDG.UI.QueueRecipe(itemID, itemID, name, { qty = qty, source = "manual", sessionKey = "ui" }) end
function Acts.TakeOne(itemID) _dispatch("CRAFT_QUEUE_DECREMENT", { recipeID = itemID, qty = 1 }) end
function Acts.Remove(itemID, name)
    for position, row in ipairs(HDG.Store:GetState().account.craft.queue) do
        if row.recipeID == itemID then
            _dispatch("CRAFT_QUEUE_REMOVE", { position = position })
            return HDG.Log:Info("queue", _text("REC_REMOVED"):format(name))
        end
    end
end

-- Shift-click adds one, in either list.
local function _addedOnShift(ed)
    if not IsShiftKeyDown() then return false end
    Acts.Add(ed.itemID, ed.name, 1)
    return true
end

-- ===== Shared pieces ==========================================================

-- A line under something that fills as it is covered.
local function _makeBar(host, high)
    local bar = { ground = host:CreateTexture(nil, "ARTWORK", nil, 3), fill = host:CreateTexture(nil, "ARTWORK", nil, 4) }
    for _, tex in pairs(bar) do
        tex:SetTexture(WHITE)
        tex:SetHeight(high)
    end
    bar.ground:SetVertexColor(0, 0, 0, 0.55)   -- scheme-invariant: a groove
    bar.fill:SetPoint("LEFT", bar.ground, "LEFT")
    return bar
end
local function _paintBar(bar, part, width, isFull)
    bar.ground:Show()
    bar.fill:SetShown(part > 0)
    bar.fill:SetWidth(math.max(1, width * part))
    local c = HDG.Theme:GetColor(isFull and "semantic.success" or "diag.warn")
    bar.fill:SetVertexColor(c.r, c.g, c.b)
end
local function _hideBar(bar)
    bar.ground:Hide()
    bar.fill:Hide()
end

-- A heading's own colour is glass in some schemes: what is under it would show through.
local function _groundHeading(bar)
    local ground = bar:CreateTexture(nil, "BACKGROUND", nil, -8)
    ground:SetAllPoints()
    HDG.Theme:Register(ground, "InsetBg")
    HDG.UI:EnsureRowChrome(bar)
end

-- A long name is written smaller, so that all of it shows.
local function _fitName(fs, name, long, longest)
    HDG.UI.applyFontRole(fs, longest and #name > longest and "caption" or #name > long and "small" or "body")   -- exception(optional): a list's rows have only the one step
    fs:SetText(name)
end

-- ===== The lists at the side ==================================================
-- One row kind for both: a heading, a recipe, everything in the queue, a queued recipe.

local TEXT_LEFT = 48
local STEPPER = { size = 18, qtyFont = "body", qtyWidth = 24 }
local ROOM_PLUS, ROOM_ALL = 28, 76   -- what + takes of the second line; what - n + takes

local function _onPlus(btn)
    local ed = btn:GetParent()._ed
    Acts.Add(ed.itemID, ed.name, 1)
end
local function _onMinus(btn) Acts.TakeOne(btn:GetParent()._ed.itemID) end

local function _layoutHeading(row)
    row._foldFs = HDG.UI.RowText(row, "body", "TextStatus", "LEFT")
    row._foldFs:SetPoint("LEFT", 6, 0)
    row._iconTex = row:CreateTexture(nil, "ARTWORK", nil, 2)   -- over the row's gloss
    row._iconTex:SetPoint("LEFT", 20, 0)
    row._headFs = HDG.UI.RowText(row, "body", "TextStatus", "LEFT")
    row._headFs:SetWordWrap(false)
    row._countFs = HDG.UI.RowText(row, "small", "Text", "RIGHT")
    row._countFs:SetPoint("RIGHT", -8, 0)
end

local function _layoutRecipe(row)
    row._picTex = row:CreateTexture(nil, "ARTWORK", nil, 2)
    row._picTex:SetPoint("CENTER", row, "LEFT", 5 + P.PICTURE / 2, 0)
    row._checkTex = row:CreateTexture(nil, "OVERLAY")
    row._checkTex:SetSize(13, 13)
    row._checkTex:SetPoint("TOPLEFT", 4, -3)
    row._checkTex:SetAtlas(CHECK_ATLAS)
    row._nameFs = HDG.UI.RowText(row, "body", "Text", "LEFT")
    row._nameFs:SetWordWrap(false)
    row._lineFs = HDG.UI.RowText(row, "small", "Text", "LEFT")
    row._lineFs:SetWordWrap(false)
    HDG.UI.WireStepperCluster(row, STEPPER)
    row._plusBtn:ClearAllPoints()
    row._plusBtn:SetPoint("BOTTOMRIGHT", -6, 3)
    row._plusBtn:SetScript("OnClick", _onPlus)
    row._minusBtn:SetScript("OnClick", _onMinus)
end
local function _layoutListRow(row)
    _layoutHeading(row)
    _layoutRecipe(row)
end

local HEADING_PARTS = { "_foldFs", "_iconTex", "_headFs", "_countFs" }
local RECIPE_PARTS  = { "_picTex", "_checkTex", "_plusBtn", "_qtyFs", "_minusBtn", "_nameFs", "_lineFs" }
local function _show(row, parts, isShown)
    for _, part in ipairs(parts) do row[part]:SetShown(isShown) end
end

-- A profession's icon, or the square of an expansion's colour.
local function _paintHeadingIcon(row, ed)
    local size = ed.atlas and 18 or 13
    row._iconTex:SetSize(size, size)
    row._iconTex:SetShown(ed.atlas ~= nil or ed.color ~= nil)
    if ed.atlas then
        row._iconTex:SetVertexColor(1, 1, 1)   -- scheme-invariant: the art's own colours
        row._iconTex:SetAtlas(ed.atlas)
    elseif ed.color then
        row._iconTex:SetTexture(WHITE)
        row._iconTex:SetTexCoord(0, 1, 0, 1)
        row._iconTex:SetVertexColor(unpack(ed.color))   -- scheme-invariant: the expansion's colour
    end
    return row._iconTex:IsShown()
end
local function _paintHeading(row, ed)
    HDG.Theme:Register(row, "RowChrome", { header = true })
    row._foldFs:SetText(HDG.UI.CollapsePrefix(ed.collapsed))
    row._headFs:ClearAllPoints()
    row._headFs:SetPoint("RIGHT", row._countFs, "LEFT", -6, 0)
    row._headFs:SetPoint("LEFT", _paintHeadingIcon(row, ed) and 43 or 20, 0)
    row._headFs:SetText(ed.label)
    row._countFs:SetText(ed.count)
end

-- Under a recipe's name: the material the search found it by, or who makes it and how much
-- of its materials there is.
local function _recipeLine(ed)
    if ed.uses then return ed.uses end
    if ed.known == "you" then return W.Share(ed.part) end
    local who = ed.alt and HDG.Theme:ClassName(ed.alt.name, ed.alt.classFile) or HDG.Theme:StateLabel("error", _text("REC_NOT_LEARNED"))
    return who .. ", " .. W.Share(ed.part, true)
end
local function _queuedLine(ed)
    if ed.can > 0 and ed.can < ed.queued then return W.Ok(_text("REC_ENOUGH_FOR"):format(ed.can, ed.queued)) end
    return W.Share(ed.part)
end

local function _placeWords(row, left, room)
    row._nameFs:ClearAllPoints()
    row._lineFs:ClearAllPoints()
    row._nameFs:SetPoint("TOPLEFT", left, -5)
    row._nameFs:SetPoint("TOPRIGHT", -6, -5)
    row._lineFs:SetPoint("BOTTOMLEFT", left, 6)
    row._lineFs:SetPoint("BOTTOMRIGHT", -room, 6)
end
local function _paintEverything(row, ed)
    _show(row, RECIPE_PARTS, false)
    row._nameFs:Show()
    row._lineFs:Show()
    _placeWords(row, 12, 6)
    _fitName(row._nameFs, ed.name, P.NAME_LONG)
    row._lineFs:SetText(ed.line)
end
local function _paintRecipe(row, ed)
    HDG.StyleScene.PaintPiece(row._picTex, ed.itemID, P.PICTURE - 2, P.PICTURE - 2)
    row._checkTex:SetShown(ed.isCollected)
    row._minusBtn:SetShown(ed.queued > 0)
    row._qtyFs:SetText(ed.queued > 0 and ed.queued or "")
    _placeWords(row, TEXT_LEFT, ed.queued > 0 and ROOM_ALL or ROOM_PLUS)
    _fitName(row._nameFs, ed.name, P.NAME_LONG)
    row._lineFs:SetText(ed.kind == "queued" and _queuedLine(ed) or _recipeLine(ed))
end

local PAINT = { header = _paintHeading, everything = _paintEverything, recipe = _paintRecipe, queued = _paintRecipe }
local function _paintListRow(row, ed)
    local isHeader = ed.kind == "header"
    _show(row, HEADING_PARTS, isHeader)
    _show(row, RECIPE_PARTS, not isHeader)
    PAINT[ed.kind](row, ed)
end

local CLICK = {
    header     = function(ed) _dispatch("RECIPES_TOGGLE_GROUP", { key = ed.key }) end,
    everything = function() Acts.PickQueued(nil) end,
    recipe     = function(ed) if not _addedOnShift(ed) then Acts.Pick(ed.itemID) end end,
    queued     = function(ed) if not _addedOnShift(ed) then Acts.PickQueued(ed.itemID) end end,
}
local function _onListRowLeft(row) CLICK[row._ed.kind](row._ed) end
local function _onListRowRight(row)
    if row._ed.kind == "queued" then Acts.Remove(row._ed.itemID, row._ed.name) end
end

local ADD_HINT    = { shiftText = "locale:REC_HINT_ADD" }
local REMOVE_HINT = { shiftText = "locale:REC_HINT_ADD", rightText = "locale:REC_HINT_REMOVE" }
-- What HDG.TooltipRecipes.RecipeRow reads off the frame.
local function _recipeTip(frame)
    local ed = frame._ed
    if not ed.itemID then return nil end   -- exception(nullable): a heading, and everything in the queue
    local isQueued = ed.kind ~= "recipe"
    frame._itemID, frame._recipeID, frame._name = ed.itemID, ed.itemID, ed.name
    frame._qtyMult, frame._clickHints = isQueued and ed.queued or 1, isQueued and REMOVE_HINT or ADD_HINT
    frame._isQueued = isQueued   -- its materials are what the crafts before it leave
    return HDG.TooltipRecipes.RecipeRow(frame)
end

local function _wireListRow(row, ed)
    row._ed = ed
    HDG.UI.WireLeftRightClick(row, _onListRowLeft, _onListRowRight)
    HDG.TooltipEngine:Attach(row, _recipeTip)
end
local function _clearRowEd(row) row._ed = nil end   -- a pooled row keeps no envelope once released

local LIST_HEIGHT = { header = P.HEADER, everything = P.ROW_ALL, recipe = P.ROW, queued = P.ROW }

HDG.Rows:Register("craftListRow", {
    font    = "body",
    height  = function(_index, ed) return LIST_HEIGHT[ed.kind] end,
    factory = HDG.UI.MakeRowFactory({
        layout     = _layoutListRow,
        paint      = _paintListRow,
        laidOutTag = "_craftListLaidOut",
        selectable = true,
        wire       = _wireListRow,
        reset      = _clearRowEd,
    }),
    key     = function(ed) return ed.key end,
})

-- ----- The heading that stays -----
-- Scrolled into a group, its heading stands over the top of the list.

-- The heading the row at `index` is under; nil on a heading itself and over the queue's first.
local function _headingOver(scrollBox, index, isHeading)
    if not (index and scrollBox:HasDataProvider()) then return nil end   -- exception(nullable): a closed window's list has no data
    local ed = scrollBox:FindElementData(index)
    if not ed or isHeading(ed) then return nil end   -- exception(nullable): an empty list
    for i = index - 1, 1, -1 do
        ed = scrollBox:FindElementData(i)
        if isHeading(ed) then return ed end
    end
end

-- `bar` shows the heading of whatever is at the top of the list. Returns what to call after a
-- refill, which can leave the same rows in view.
local function _standOver(scrollBox, bar, isHeading, paintBar)
    bar:SetFrameLevel(scrollBox:GetFrameLevel() + 20)   -- over the rows
    bar:Hide()
    local function paint(_, index)
        local ed = _headingOver(scrollBox, index, isHeading)
        bar._ed = ed
        bar:SetShown(ed ~= nil)
        if ed then paintBar(bar, ed) end
    end
    scrollBox:RegisterCallback(ScrollBoxListMixin.Event.OnDataRangeChanged, paint, bar)
    return function() paint(nil, scrollBox:HasDataProvider() and scrollBox:GetDataIndexBegin()) end
end

-- Folding from here leaves the heading at the top.
local function _onStandingClick(bar)
    bar._scrollBox:ScrollToElementData(bar._ed, ScrollBoxConstants.AlignBegin, 0, true)
    CLICK.header(bar._ed)
end

local function _makeStandingBar(list, scrollBox)
    local bar = CreateFrame("Button", nil, list)
    bar:SetPoint("TOPLEFT", scrollBox, "TOPLEFT")
    bar:SetPoint("TOPRIGHT", scrollBox, "TOPRIGHT")
    bar:SetHeight(P.HEADER)
    _groundHeading(bar)
    _layoutHeading(bar)
    bar._scrollBox = scrollBox
    bar:SetScript("OnClick", _onStandingClick)
    return bar
end

-- A row revealed at the very top would be under the bar: it goes one heading lower.
local function _clearOfBar(scrollBox, predicate)
    local index = scrollBox:FindElementDataIndexByPredicate(predicate)
    if not index then return end   -- exception(nullable): folded away
    local top = scrollBox:GetExtentUntil(index)
    if top - scrollBox:GetDerivedScrollOffset() < P.HEADER then scrollBox:ScrollToOffset(math.max(0, top - P.HEADER), true) end
end

function Acts.StandingHeading(list)
    local scrollBox = list._scrollBox
    local bar = _makeStandingBar(list, scrollBox)
    local refresh = _standOver(scrollBox, bar, function(ed) return ed.kind == "header" end, _paintHeading)
    scrollBox._standingHeading = function(predicate) _clearOfBar(scrollBox, predicate) end   -- HDG.UI.FlushSelectionReveals calls it
    hooksecurefunc(list, "SetItems", refresh)
end

-- ===== A recipe's materials ===================================================

local REAGENT_HINT = { shiftText = "locale:HINT_SHIFT_AH_SEARCH" }

-- What HDG.TooltipRecipes.CraftMaterial reads off the frame. `needed`: what this place asks
-- for; none over the whole queue, whose own figure says it.
local function _materialTip(frame)
    local ed = frame._ed
    if ed.kind ~= "reagent" and ed.kind ~= "material" then return nil end   -- exception(nullable): a line of words, a heading
    frame._tipItemID, frame._tipName, frame._tipHints = ed.itemID, ed.name, REAGENT_HINT
    frame._tipNeed, frame._tipIsTotal = ed.kind == "reagent" and ed.need or 0, ed.kind == "material"
    return HDG.TooltipRecipes.CraftMaterial(frame)
end

local function _layoutReagentRow(row)
    row._iconTex = HDG.UI.MakeCellIcon(row, 22)
    row._countFs = HDG.UI.RowText(row, "body", "Text", "RIGHT")
    row._countFs:SetPoint("RIGHT", -2, 0)
    row._nameFs = HDG.UI.RowText(row, "body", "Text", "LEFT")
    row._nameFs:SetWordWrap(false)
    HDG.TooltipEngine:Attach(row, _materialTip)
end
local function _paintReagentRow(row, ed)
    row._nameFs:ClearAllPoints()
    row._nameFs:SetPoint("RIGHT", row._countFs, "LEFT", -5, 0)
    row._iconTex:SetShown(ed.kind == "reagent")
    if ed.kind == "kept" then
        HDG.UI.applyFontRole(row._nameFs, "small")
        row._nameFs:SetPoint("LEFT", 29, 2)
        row._nameFs:SetText(ed.text)
        return row._countFs:SetText("")
    end
    local size, left = ed.depth > 0 and 18 or 22, math.min(P.PART_DEEPEST, ed.depth) * P.PART_INDENT
    row._iconTex:SetSize(size, size)
    row._iconTex:SetPoint("LEFT", left, 0)
    row._iconTex:SetTexture(ed.icon)
    row._nameFs:SetPoint("LEFT", left + size + 6, 0)
    local fold = ed.path and W.Paint("semantic.accent", HDG.UI.CollapsePrefix(not ed.isOpen)) or ""
    _fitName(row._nameFs, fold .. ed.name, ed.depth > 0 and 0 or 60)
    local count = ed.have .. "/" .. ed.need
    row._countFs:SetText(ed.have < ed.need and W.Low(count) or W.Ok(count))
end
local function _onReagentClick(row)
    local ed = row._ed
    if ed.kind ~= "reagent" then return end
    if IsShiftKeyDown() then return HDG.UI.LinkMaterial(ed.itemID, ed.name) end
    if ed.path then _dispatch("RECIPES_TOGGLE_PART", { path = ed.path }) end
end

HDG.Rows:Register("craftReagentRow", {
    font    = "body",
    height  = function(_index, ed) return HDG.CraftRows.PageHeight(ed) end,
    factory = HDG.UI.MakeRowFactory({
        layout     = _layoutReagentRow,
        paint      = _paintReagentRow,
        laidOutTag = "_craftReagentLaidOut",
        clicks     = "LeftButtonUp",
        wire       = function(row, ed)
            row._ed = ed
            row:SetScript("OnClick", _onReagentClick)
        end,
        resetText  = { "_nameFs", "_countFs" },
        reset      = _clearRowEd,
    }),
    key     = function(ed) return ed.key end,
})

-- ===== The whole queue's materials, two across ================================

local NAME_LONG, NAME_LONGEST = 24, 32
local MATERIAL_PARTS = { "_groundTex", "_iconTex", "_nameFs", "_underFs", "_countFs", "_missingFs" }
local WORDS_LEFT, WORDS_RIGHT = 47, 8   -- of a material's cell
local BLOCK_WIDTH = 2 * P.MATERIAL_WIDTH + P.MATERIAL_GAP
-- How far a cell draws the ground its group shares: over the gap, and over an empty place.
local GROUND = { left = P.MATERIAL_WIDTH + P.MATERIAL_GAP, right = P.MATERIAL_WIDTH, alone = BLOCK_WIDTH }

-- ----- A group's heading bar -----

local function _onBandClick(bar) Acts.PickQueued(bar._ed.itemID) end
local function _makeBand(parent)
    local bar = CreateFrame("Button", nil, parent)
    bar:SetSize(BLOCK_WIDTH, P.BAND)
    _groundHeading(bar)
    bar._picTex = bar:CreateTexture(nil, "ARTWORK")
    bar._picTex:SetPoint("CENTER", bar, "LEFT", 21, 0)
    bar._noteFs = HDG.UI.RowText(bar, "body", "Text", "RIGHT")
    bar._noteFs:SetPoint("RIGHT", -WORDS_RIGHT, 0)
    bar._headFs = HDG.UI.RowText(bar, "subheading", "TextStatus", "LEFT")
    bar._headFs:SetWordWrap(false)
    bar._headFs:SetPoint("RIGHT", bar._noteFs, "LEFT", -8, 0)
    bar:SetScript("OnClick", _onBandClick)
    return bar
end
local function _paintBand(bar, ed)
    bar._ed = ed
    bar:EnableMouse(ed.itemID ~= nil)   -- only a recipe's heading opens something
    HDG.Theme:Register(bar, "RowChrome", { header = true })
    bar._picTex:SetShown(ed.itemID ~= nil)
    if ed.itemID then HDG.StyleScene.PaintPiece(bar._picTex, ed.itemID, 26, 24) end
    bar._headFs:SetPoint("LEFT", ed.itemID and 40 or 8, 0)
    bar._headFs:SetText(ed.name)
    bar._noteFs:SetText(ed.note or "")   -- exception(optional): most headings are a name
end

-- ----- A material -----

local function _onMaterialClick(cell)
    local ed = cell._ed
    if ed.kind == "material" and IsShiftKeyDown() then HDG.UI.LinkMaterial(ed.itemID, ed.name) end
end

local function _layoutMaterial(cell)
    cell._groundTex = cell:CreateTexture(nil, "BACKGROUND")
    cell._groundTex:SetPoint("TOPLEFT")
    cell._groundTex:SetPoint("BOTTOMLEFT")
    HDG.Theme:Register(cell._groundTex, "InsetBg")
    cell._iconTex = HDG.UI.MakeCellIcon(cell, 32)
    cell._iconTex:SetPoint("LEFT", 7, 2)
    cell._countFs = HDG.UI.RowText(cell, "body", "Text", "RIGHT")
    cell._missingFs = HDG.UI.RowText(cell, "small", "Text", "RIGHT")
    cell._missingFs:SetPoint("BOTTOMRIGHT", -WORDS_RIGHT, 9)
    cell._nameFs = HDG.UI.RowText(cell, "body", "Text", "LEFT")
    cell._nameFs:SetPoint("TOPLEFT", WORDS_LEFT, -6)
    cell._underFs = HDG.UI.RowText(cell, "small", "Text", "LEFT")
    cell._underFs:SetPoint("BOTTOMLEFT", WORDS_LEFT, 9)
    cell._underFs:SetPoint("BOTTOMRIGHT", cell._missingFs, "BOTTOMLEFT", -5, 0)
    for _, part in ipairs({ "_nameFs", "_underFs", "_missingFs" }) do cell[part]:SetWordWrap(false) end
    cell._bar = _makeBar(cell, 2)
    cell._bar.ground:SetPoint("BOTTOMLEFT", WORDS_LEFT, 4)
    cell._bar.ground:SetPoint("BOTTOMRIGHT", -WORDS_RIGHT, 4)
end
local function _paintMaterial(cell, ed, cfg)
    cell:SetSize(cfg.cellSize, cfg.cellHeight)
    _show(cell, MATERIAL_PARTS, true)
    cell._groundTex:SetWidth(GROUND[ed.place])
    cell._iconTex:SetTexture(ed.icon)
    _fitName(cell._nameFs, ed.name, NAME_LONG, NAME_LONGEST)
    cell._underFs:SetText(ed.under)
    local isShort = ed.missing ~= nil
    cell._countFs:ClearAllPoints()
    if isShort then cell._countFs:SetPoint("TOPRIGHT", -WORDS_RIGHT, -6) else cell._countFs:SetPoint("RIGHT", -WORDS_RIGHT, 0) end
    cell._countFs:SetText(isShort and W.Low(ed.have .. " / " .. ed.need) or W.Ok(W.CHECK .. ed.need))
    cell._nameFs:SetPoint("TOPRIGHT", -math.ceil(cell._countFs:GetUnboundedStringWidth()) - WORDS_RIGHT - 5, -6)
    cell._missingFs:SetText(isShort and W.Low(ed.missing) or "")
    _paintBar(cell._bar, ed.part, cfg.cellSize - WORDS_LEFT - WORDS_RIGHT, not isShort)
end

-- A cell is a heading or a material, whichever it last was.
local function _paintHeadingCell(cell, ed)
    cell:SetHeight(ed.height)
    _show(cell, MATERIAL_PARTS, false)
    _hideBar(cell._bar)
    _paintBand(cell._band, ed)
end

HDG.CardGrid:RegisterCellKind("craftMaterial", {
    template = "Button",
    initFunc = function(cell, ed, cfg)
        if not cell._laidOut then
            _layoutMaterial(cell)
            cell._band = _makeBand(cell)
            cell._band:SetPoint("BOTTOMLEFT")   -- the gap is over it
            cell:RegisterForClicks("LeftButtonUp")
            cell:SetScript("OnClick", _onMaterialClick)
            HDG.TooltipEngine:Attach(cell, _materialTip)
            cell._laidOut = true
        end
        cell:Show()
        cell._ed = ed
        cell._band:SetShown(ed.isBand == true)
        if ed.isBand then return _paintHeadingCell(cell, ed) end
        _paintMaterial(cell, ed, cfg)
    end,
    resetFunc = function(_pool, cell) cell._ed = nil end,
})

-- Scrolled into a recipe's materials, its heading stays over them.
function Acts.StandingBand(grid)
    local scrollBox = grid._scrollBox
    local bar = _makeBand(grid)
    bar:SetPoint("TOPLEFT", scrollBox, "TOPLEFT")
    hooksecurefunc(scrollBox, "SetDataProvider", _standOver(scrollBox, bar, function(ed) return ed.isBand end, _paintBand))
end

-- ===== The queue in pictures ==================================================

local TILE_BAR = 4

local function _onTileLeft(cell)
    if not _addedOnShift(cell._ed) then CH.Mechanics.ShowRecipe(cell._ed.itemID) end
end
local function _onTileRight(cell) Acts.Remove(cell._ed.itemID, cell._ed.name) end

local function _layoutTile(cell)
    Pictures.LayoutStrip(cell, nil)
    HDG.TooltipEngine:Attach(cell, _recipeTip)   -- in place of the strip's own
    cell.icon:ClearAllPoints()
    cell.icon:SetPoint("CENTER", 0, 3)
    cell._countBg = cell:CreateTexture(nil, "OVERLAY", nil, 1)
    cell._countBg:SetTexture(WHITE)
    cell._countBg:SetVertexColor(0, 0, 0, 0.7)   -- scheme-invariant: the ground a count reads on
    cell._countFs = HDG.UI.RowText(cell, "body", "TextStatus", "CENTER")
    cell._countFs:SetDrawLayer("OVERLAY", 2)
    cell._countFs:SetPoint("TOPLEFT", 8, -5)
    cell._countBg:SetPoint("TOPLEFT", cell._countFs, "TOPLEFT", -3, 1)
    cell._countBg:SetPoint("BOTTOMRIGHT", cell._countFs, "BOTTOMRIGHT", 3, -1)
    cell._bar = _makeBar(cell, TILE_BAR)
    cell._bar.ground:SetPoint("BOTTOMLEFT", 9, 7)
    cell._bar.ground:SetPoint("BOTTOMRIGHT", -9, 7)
    HDG.UI.WireLeftRightClick(cell, _onTileLeft, _onTileRight)
end

HDG.CardGrid:RegisterCellKind("craftQueueTile", {
    template = "Button",
    initFunc = function(cell, ed, cfg)
        if not cell._laidOut then
            _layoutTile(cell)
            cell._laidOut = true
        end
        cell._ed = ed
        HDG.CardGrid:PaintSelected(cell, ed.isShown)
        HDG.StyleScene.PaintPiece(cell.icon, ed.itemID, cfg.cellSize * 0.78, cfg.cellSize * 0.6)
        cell._countFs:SetText(ed.queued)
        _paintBar(cell._bar, ed.part, cfg.cellSize - 18, ed.isReady)
    end,
})

-- The craft to do next, over everything in the queue: a click opens it.
HDG.CardGrid:RegisterCellKind("craftNextPicture", {
    template = "Button",
    initFunc = function(cell, ed)
        if not cell._laidOut then
            Pictures.LayoutStrip(cell, function(self) Acts.PickQueued(self._ed.itemID) end)
            cell._laidOut = true
        end
        cell._ed = ed
        HDG.CardGrid:PaintSelected(cell, false)
        HDG.StyleScene.PaintPiece(cell.icon, ed.itemID, 74, 58)
    end,
})
