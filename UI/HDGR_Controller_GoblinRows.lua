-- HDG.GoblinRowActs
-- ============================================================================
-- What Goblin draws: the table's head (the Optimizer's and the Warehouse's too) and its rows, and in the opened
-- decor's box the picture, the sum and the materials. The screen's buttons are HDGR_Controller_Goblin.lua's.
-- Click and tooltip handlers are module-level and read what the paint stamped on the frame.

HDG = HDG or {}
HDG.GoblinRowActs = HDG.GoblinRowActs or {}
local Acts  = HDG.GoblinRowActs
local CH    = HDG.ControllerHelpers
local C     = HDG.Constants
local P     = C.GOBLIN_STAGE
local W     = HDG.CraftWords
local Words = HDG.GoblinWords

local WHITE = "Interface\\Buttons\\WHITE8X8"
local SORT_ARROW = "auctionhouse-ui-sortarrow"
-- TSM's columns stand on a faint blue.
local TSM_TONE, TSM_HEAD, TSM_ROW = "diag.info", 0.16, 0.07
local SORTED = 0.2   -- how strongly the sorted column's head is lit

local function _text(key) return HDG.Locale:Get(key) end
local function _dispatch(name, payload) CH.Mechanics.DispatchNamed(name, payload) end

-- Its box; the open one's shuts.
function Acts.Open(itemID) _dispatch("GOBLIN_TOGGLE_ROW_EXPAND", { itemID = itemID }) end

-- Refresh from AH, here and on the Optimizer: every decor a recipe makes, and everything one is
-- made of.
function Acts.RefreshPrices()
    local ids = {}
    for _, recipe in pairs(HDG.Selectors:Call("recipes.db", HDG.Store:GetState(), {})) do
        ids[#ids + 1] = recipe.itemID
        for reagentID in pairs(recipe.reagents) do ids[#ids + 1] = reagentID end
    end
    HDG.PriceSource:StartDirectScan(ids)
end

local COLUMN = {}
for _, column in ipairs(C.GOBLIN_COLUMNS) do COLUMN[column.id] = column end

local function _wash(host, token, strength, sublevel)
    local tex = host:CreateTexture(nil, "BACKGROUND", nil, sublevel)
    tex:SetTexture(WHITE)
    tex._hdgrWash = strength
    HDG.UI.ToneTexture(tex, token)
    return tex
end

-- ===== The table's head =======================================================

-- A second click on a column turns it round; a first one goes by its own best end.
local function _onHeadClick(btn)
    if not btn._action then return end   -- exception(optional): the Warehouse's lumber keeps the expansions' order
    local column = btn._column
    local first = column.isText and "asc" or "desc"
    local dir = column.dir == nil and first or column.dir == "asc" and "desc" or "asc"
    _dispatch(btn._action, { col = column.id, dir = dir })
end
local function _headTip(btn)
    return { title = btn._column.label, body = btn._column.tip, anchor = "ANCHOR_BOTTOMRIGHT" }
end

local function _makeHeadButton(widget)
    local btn = CreateFrame("Button", nil, widget)
    btn._tsmTex = _wash(btn, TSM_TONE, TSM_HEAD, 1)
    btn._tsmTex:SetAllPoints()
    btn._litTex = _wash(btn, "semantic.accent", SORTED, 2)
    btn._litTex:SetAllPoints()
    btn._hoverTex = btn:CreateTexture(nil, "HIGHLIGHT")
    btn._hoverTex:SetTexture(WHITE)
    btn._hoverTex:SetAllPoints()
    HDG.UI.ToneTexture(btn._hoverTex, "surface.hover")
    btn._labelFs = HDG.UI.RowText(btn, "small", "TextHeading")
    btn._labelFs:SetWordWrap(true)
    btn._arrowTex = btn:CreateTexture(nil, "OVERLAY")
    btn._arrowTex:SetAtlas(SORT_ARROW)
    btn._arrowTex:SetSize(9, 8)
    HDG.UI.ToneTexture(btn._arrowTex, "semantic.accent")
    btn:RegisterForClicks("LeftButtonUp")
    btn:SetScript("OnClick", _onHeadClick)
    HDG.TooltipEngine:Attach(btn, _headTip)
    return btn
end

-- The arrow has a place of its own, so no label moves when the sorting does: under the label,
-- or over it where the labels take two lines.
local function _placeArrow(btn, column, isTSM)
    btn._arrowTex:SetShown(column.dir ~= nil)
    btn._arrowTex:SetTexCoord(0, 1, column.dir == "asc" and 1 or 0, column.dir == "asc" and 0 or 1)
    btn._arrowTex:ClearAllPoints()
    local side, x = column.isText and "LEFT" or "RIGHT", column.isText and P.CELL_PAD or -P.CELL_PAD
    if isTSM then btn._arrowTex:SetPoint("TOP" .. side, x, -4) else btn._arrowTex:SetPoint("BOTTOM" .. side, x, 2) end
end
local function _placeLabel(btn, column, isTSM)
    btn._labelFs:ClearAllPoints()
    btn._labelFs:SetPoint("LEFT", column.isText and P.CELL_PAD or 1, 0)
    btn._labelFs:SetPoint("RIGHT", -P.CELL_PAD, 0)
    if isTSM then btn._labelFs:SetPoint("BOTTOM", 0, 4) end
    btn._labelFs:SetJustifyH(column.isText and "LEFT" or "RIGHT")
    btn._labelFs:SetText(column.label)
end
local function _paintHeadButton(btn, column, isTSM, left)
    btn._column = column
    btn:SetPoint("TOPLEFT", left, 0)
    btn:SetPoint("BOTTOMLEFT", left, 1)   -- over the line
    btn:SetWidth(column.width)
    btn._tsmTex:SetShown(column.isTSM == true)
    btn._litTex:SetShown(column.dir ~= nil)
    _placeArrow(btn, column, isTSM)
    _placeLabel(btn, column, isTSM)
    btn:Show()
end

-- Where TSM's columns begin: a line before them, and whose they are.
local function _markTSM(widget, left)
    widget._tsmLine:SetShown(left ~= nil)
    widget._tsmFs:SetShown(left ~= nil)
    if not left then return end   -- exception(nullable): TSM's columns are not out
    widget._tsmLine:SetPoint("TOPLEFT", left, 0)
    widget._tsmLine:SetPoint("BOTTOMLEFT", left, 0)
    widget._tsmFs:SetPoint("TOPLEFT", left + 8, -4)
end

local function _pushHead(widget, values)
    local head = values.head
    if head == nil then return end   -- exception(optional): a push that is not of the head
    local left, tsmLeft = 0, nil
    for i, column in ipairs(head.columns) do
        widget._buttons[i] = widget._buttons[i] or _makeHeadButton(widget)
        if column.isTSM and not tsmLeft then tsmLeft = left end
        widget._buttons[i]._action = head.action
        widget._buttons[i]._hoverTex:SetShown(head.action ~= nil)
        _paintHeadButton(widget._buttons[i], column, head.isTSM, left)
        left = left + column.width
    end
    for i = #head.columns + 1, #widget._buttons do widget._buttons[i]:Hide() end
    _markTSM(widget, tsmLeft)
    widget._intrinsicHeight = head.isTSM and P.LABELS_TSM or P.LABELS
end

local function _buildHead(parent)
    local widget = CreateFrame("Frame", nil, parent)
    widget._buttons = {}
    local ground = widget:CreateTexture(nil, "BACKGROUND", nil, -1)
    ground:SetAllPoints()
    HDG.Theme:Register(ground, "SectionBgTint", { token = "surface.panel_header" })
    local line = widget:CreateTexture(nil, "ARTWORK")
    line:SetPoint("BOTTOMLEFT")
    line:SetPoint("BOTTOMRIGHT")
    HDG.Plate.Across(line, 1)
    HDG.Theme:Register(line, "Divider")
    local marks = CreateFrame("Frame", nil, widget)   -- over the buttons
    marks:SetAllPoints()
    marks:SetFrameLevel(widget:GetFrameLevel() + 5)
    widget._tsmLine = marks:CreateTexture(nil, "ARTWORK")
    HDG.Plate.Down(widget._tsmLine, 1)
    widget._tsmLine:SetTexture(WHITE)
    HDG.UI.ToneTexture(widget._tsmLine, TSM_TONE)
    widget._tsmFs = HDG.UI.RowText(marks, "small", "TextInfo", "LEFT")
    widget._tsmFs:SetText(_text("GOB_SRC_TSM"))
    return widget
end

HDG.WidgetTypes:Register("goblinHead", {
    build = _buildHead,
    dispatch = { fields = { "head" }, push = _pushHead },
    skin = "Bare",
    requiresFont = function() return false end,
    specFields = {},
})

-- ===== A decor's row ==========================================================

local PIC_WIDTH, PIC_HEIGHT = P.PICTURE, P.PICTURE - 2
local NAME_LEFT = P.CELL_PAD + PIC_WIDTH + 6 + P.PROF_ICON + 6
local NAME_LONG, NAME_LONGEST, WORD_LONG, NAME_WITH_LONG_WORD = 18, 34, 12, 24   -- letters
local LUMBER_LONG = 16

local LUMBER = {}
for _, lumber in ipairs(C.LUMBER_DATA) do LUMBER[lumber.id] = lumber end

-- The decor and its profession, at a row's left; the Optimizer's rows begin the same way.
function Acts.LayoutPicture(row)
    row._picTex = row:CreateTexture(nil, "ARTWORK")
    row._picTex:SetPoint("CENTER", row, "LEFT", P.CELL_PAD + PIC_WIDTH / 2, 0)
    row._profTex = row:CreateTexture(nil, "ARTWORK")
    row._profTex:SetSize(P.PROF_ICON, P.PROF_ICON)
    row._profTex:SetPoint("LEFT", P.CELL_PAD + PIC_WIDTH + 6, 0)
end
local function _layoutQueued(row)
    -- How many are in the queue, over the picture's corner.
    row._queuedFs = HDG.UI.RowText(row, "caption", "TextOnAccent", "CENTER")
    row._queuedFs:SetDrawLayer("OVERLAY", 2)
    row._queuedFs:SetPoint("CENTER", row, "LEFT", P.CELL_PAD + PIC_WIDTH - 3, -7)
    row._queuedTex = row:CreateTexture(nil, "OVERLAY", nil, 1)
    row._queuedTex:SetPoint("CENTER", row._queuedFs)
    HDG.UI.RoundedFill(row._queuedTex)
    HDG.UI.ToneTexture(row._queuedTex, "semantic.accent")
end

local function _layoutGoblinRow(row)
    row._tsmTex = _wash(row, TSM_TONE, TSM_ROW, 2)
    row._tsmLine = row:CreateTexture(nil, "ARTWORK")
    HDG.Plate.Down(row._tsmLine, 1)
    row._tsmLine:SetTexture(WHITE)
    HDG.UI.ToneTexture(row._tsmLine, TSM_TONE)
    Acts.LayoutPicture(row)
    _layoutQueued(row)
    row._cells = {}
    for _, column in ipairs(C.GOBLIN_COLUMNS) do
        local fs = HDG.UI.RowText(row, "body", "Text", column.isText and "LEFT" or "RIGHT")
        fs:SetWordWrap(column.id == "name")
        row._cells[column.id] = fs
    end
    row._cells.name:SetMaxLines(2)
end

-- Where the columns stand: only a table that gains or loses TSM's moves them.
local function _placeCells(row, isTSM)
    if row._isTSM == isTSM then return end
    row._isTSM = isTSM
    row._tsmTex:SetShown(isTSM)
    row._tsmLine:SetShown(isTSM)
    local left, tsmLeft = 0, nil
    for _, column in ipairs(C.GOBLIN_COLUMNS) do
        local fs, width = row._cells[column.id], isTSM and column.tight or column.width
        fs:SetShown(width ~= nil)
        if width then
            if column.isTSM and not tsmLeft then tsmLeft = left end
            local from = column.id == "name" and NAME_LEFT or column.id == "lumber" and P.CELL_PAD or 0
            fs:ClearAllPoints()
            fs:SetPoint("LEFT", left + from, 0)
            fs:SetWidth(width - from - (column.id == "lumber" and 0 or P.CELL_PAD))
            left = left + width
        end
    end
    if not isTSM then return end
    row._tsmTex:SetPoint("TOPLEFT", tsmLeft, 0)
    row._tsmTex:SetPoint("BOTTOMRIGHT", row, "BOTTOMLEFT", left, 0)
    row._tsmLine:SetPoint("TOPLEFT", tsmLeft, 0)
    row._tsmLine:SetPoint("BOTTOMLEFT", tsmLeft, 0)
end

-- Beside TSM's columns a long name goes in smaller letters, on two lines, so that all of it
-- shows.
local function _nameFont(name, isTSM)
    if not isTSM or #name <= NAME_LONG then return "body" end
    local hasLongWord = name:find(("%S"):rep(WORD_LONG)) ~= nil
    if #name > NAME_LONGEST or hasLongWord and #name > NAME_WITH_LONG_WORD then return "caption" end
    return "small"
end

local function _paintQueued(row, queued)
    row._queuedTex:SetShown(queued > 0)
    row._queuedFs:SetText(queued > 0 and queued or "")
    row._queuedTex:SetSize(math.max(14, row._queuedFs:GetUnboundedStringWidth() + 7), 14)
end

-- "Ironwood 23/30": held, then what one craft takes on top of the queue. Red when short.
local function _lumberText(ed)
    if not ed.lumberType then return "" end   -- exception(nullable): takes no lumber
    local lumber = LUMBER[ed.lumberType]
    local text = ("%s %d/%d"):format(lumber.shortName, ed.lumberHeld, ed.lumberNeed)
    if not HDG.GoblinFilters.HasLumber(ed) then return HDG.Theme:StateLabel("error", text), text end
    return HDG.Theme:ExpansionCode(lumber.expansion) .. text .. "|r", text
end

local function _listedText(ed)
    if ed.ahQty == nil then return "-" end   -- exception(nullable): no scan has read it
    local text = BreakUpLargeNumbers(ed.ahQty)
    return ed.myListedQty and W.Ok(text) or text
end
local function _money(field) return function(ed) return HDG.Format.ShortMoney(ed[field]) end end
local CELLS = {
    perLum    = _money("lumberValue"),
    cost      = _money("materialCost"),
    sell      = _money("sellPrice"),
    profit    = function(ed) return Words.Gain(HDG.Format.ShortMoney(ed.profit), ed.profit) end,
    pct       = function(ed) return Words.Gain(Words.Percent(ed.margin), ed.margin) end,
    ahQty     = _listedText,
    tsmMin    = _money("tsmMin"),
    tsmMarket = _money("tsmMarket"),
    tsmRegion = _money("tsmRegion"),
    tsmPct    = function(ed) return Words.Gain(Words.Percent(ed.tsmPct), ed.tsmPct) end,
    saleRate  = function(ed) return ed.saleRate and ("%.1f%%"):format(ed.saleRate / 10) or "?" end,   -- of a thousand; exception(nullable): TSM has none
    soldPerDay = function(ed) return ed.soldPerDay and ("%.2f"):format(ed.soldPerDay) or "?" end,     -- exception(nullable): TSM has none
}

local function _paintGoblinRow(row, ed)
    _placeCells(row, ed.isTSM)
    HDG.StyleScene.PaintPiece(row._picTex, ed.itemID, PIC_WIDTH, PIC_HEIGHT)
    HDG.UI.PaintIcon(row._profTex, HDG.Format.ProfessionAtlas(ed.profession), nil, C.PLACEHOLDER_ICON)
    _paintQueued(row, ed.queued)
    HDG.UI.applyFontRole(row._cells.name, _nameFont(ed.name, ed.isTSM))
    row._cells.name:SetText(ed.name)
    local lumber, plain = _lumberText(ed)
    HDG.UI.applyFontRole(row._cells.lumber, ed.isTSM and plain and #plain > LUMBER_LONG and "small" or "body")   -- exception(nullable): takes no lumber
    row._cells.lumber:SetText(lumber)
    for id, textOf in pairs(CELLS) do
        if ed.isTSM or not COLUMN[id].isTSM then row._cells[id]:SetText(textOf(ed)) end
    end
end

local ROW_HINTS = { leftText = "locale:GOB_HINT_OPEN", shiftText = "locale:REC_HINT_ADD" }
-- What HDG.TooltipRecipes.RecipeRow reads off the frame.
local function _rowTip(row)
    local ed = row._ed
    row._itemID, row._recipeID, row._name, row._clickHints = ed.itemID, ed.itemID, ed.name, ROW_HINTS
    row._yoursListed = ed.myListedQty
    return HDG.TooltipRecipes.RecipeRow(row)
end

local function _onGoblinRowLeft(row)
    local ed = row._ed
    if IsShiftKeyDown() then return HDG.CraftRowActs.Add(ed.itemID, ed.name, 1) end
    Acts.Open(ed.itemID)
end

local function _clearRowEd(row) row._ed = nil end   -- a pooled row keeps no envelope once released

HDG.Rows:Register("goblinRow", {
    font    = "body",
    height  = P.ROW,
    factory = HDG.UI.MakeRowFactory({
        layout     = _layoutGoblinRow,
        paint      = _paintGoblinRow,
        laidOutTag = "_goblinLaidOut",
        selectable = true,
        clicks     = "LeftButtonUp",
        wire       = function(row, ed)
            row._ed = ed
            row:SetScript("OnClick", _onGoblinRowLeft)
            HDG.TooltipEngine:Attach(row, _rowTip)
        end,
        reset      = _clearRowEd,
    }),
    key     = function(ed) return "goblin:" .. ed.itemID end,
})

-- ===== The opened decor: its sum ==============================================
-- `lines` of { label, value, isTotal? }, one under the other; a total stands under a line.

local LINE, TOTAL, TOTAL_GAP = 17, 20, 4

local function _makeLine(widget)
    local line = { labelFs = HDG.UI.RowText(widget, "body", "Text", "LEFT"), valueFs = HDG.UI.RowText(widget, "body", "Text", "RIGHT"),
                   ruleTex = widget:CreateTexture(nil, "ARTWORK") }
    line.valueFs:SetPoint("RIGHT")
    line.labelFs:SetPoint("LEFT")
    line.labelFs:SetPoint("RIGHT", line.valueFs, "LEFT", -6, 0)
    line.labelFs:SetWordWrap(false)
    HDG.Plate.Across(line.ruleTex, 1)
    HDG.Theme:Register(line.ruleTex, "Divider")
    return line
end
local function _paintLine(widget, line, spec, top)
    local font, high = spec.isTotal and "subheading" or "body", spec.isTotal and TOTAL or LINE
    line.ruleTex:SetShown(spec.isTotal == true)
    if spec.isTotal then
        line.ruleTex:SetPoint("TOPLEFT", 0, -top - 1)
        line.ruleTex:SetPoint("TOPRIGHT", 0, -top - 1)
        top = top + TOTAL_GAP
    end
    for _, fs in ipairs({ line.labelFs, line.valueFs }) do
        HDG.UI.applyFontRole(fs, font)
        fs:SetPoint("TOP", widget, "TOP", 0, -top)
        fs:SetHeight(high)
        fs:Show()
    end
    line.labelFs:SetText(spec.label)
    line.valueFs:SetText(spec.value)
    return top + high
end
local function _pushSum(widget, values)
    if values.lines == nil then return end   -- exception(optional): a push that is not of the sum
    local top = 0
    for i, spec in ipairs(values.lines) do
        widget._lines[i] = widget._lines[i] or _makeLine(widget)
        top = _paintLine(widget, widget._lines[i], spec, top)
    end
    for i = #values.lines + 1, #widget._lines do
        for _, region in pairs(widget._lines[i]) do region:Hide() end
    end
end

HDG.WidgetTypes:Register("sumLines", {
    build = function(parent)
        local widget = CreateFrame("Frame", nil, parent)
        widget._lines = {}
        return widget
    end,
    dispatch = { fields = { "lines" }, push = _pushSum },
    skin = "Bare",
    requiresFont = function() return false end,
    specFields = {},
})

-- ===== The opened decor: its materials ========================================

local ICON, COST_WIDTH = 17, 62
local MATERIAL_LONG = 20   -- letters
local MATERIAL_HINT = { shiftText = "locale:HINT_SHIFT_AH_SEARCH" }

local function _materialTip(row)
    local ed = row._ed
    row._tipItemID, row._tipName, row._tipHints = ed.itemID, ed.name, MATERIAL_HINT
    row._tipNeed, row._tipIsTotal = ed.need, false
    return HDG.TooltipRecipes.CraftMaterial(row)
end
local function _onMaterialClick(row)
    if IsShiftKeyDown() then HDG.UI.LinkMaterial(row._ed.itemID, row._ed.name) end
end

local function _layoutMaterialRow(row)
    row._iconTex = HDG.UI.MakeCellIcon(row, ICON)
    row._iconTex:SetPoint("LEFT")
    row._costFs = HDG.UI.RowText(row, "body", "Text", "RIGHT")
    row._costFs:SetPoint("RIGHT", -2, 0)
    row._costFs:SetWidth(COST_WIDTH)
    row._costFs:SetWordWrap(false)
    row._countFs = HDG.UI.RowText(row, "body", "Text", "RIGHT")
    row._countFs:SetPoint("RIGHT", row._costFs, "LEFT", -4, 0)
    row._nameFs = HDG.UI.RowText(row, "body", "Text", "LEFT")
    row._nameFs:SetPoint("LEFT", ICON + 5, 0)
    row._nameFs:SetPoint("RIGHT", row._countFs, "LEFT", -5, 0)
    row._nameFs:SetWordWrap(false)
end
local function _paintMaterialRow(row, ed)
    row._iconTex:SetTexture(ed.icon)
    HDG.UI.applyFontRole(row._nameFs, #ed.name > MATERIAL_LONG and "small" or "body")
    row._nameFs:SetText(ed.name)
    local count = ed.have .. "/" .. ed.need
    row._countFs:SetText(ed.have < ed.need and W.Low(count) or W.Ok(count))
    row._costFs:SetWidth(ed.hidesCost and 1 or COST_WIDTH)
    row._costFs:SetText(ed.hidesCost and "" or ed.isLumber and _text("GOB_GATHERED") or ed.cost and HDG.Format.ShortMoney(ed.cost) or _text("GOB_NO_PRICE"))   -- exception(nullable): nobody prices it
end

HDG.Rows:Register("goblinMaterialRow", {
    font    = "body",
    height  = P.MATERIAL,
    factory = HDG.UI.MakeRowFactory({
        layout     = _layoutMaterialRow,
        paint      = _paintMaterialRow,
        laidOutTag = "_goblinMaterialLaidOut",
        clicks     = "LeftButtonUp",
        wire       = function(row, ed)
            row._ed = ed
            row:SetScript("OnClick", _onMaterialClick)
            HDG.TooltipEngine:Attach(row, _materialTip)
        end,
        resetText  = { "_nameFs", "_countFs", "_costFs" },
        reset      = _clearRowEd,
    }),
    key     = function(ed) return ed.key end,
})
