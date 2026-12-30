-- HDG.OptimizerRowActs
-- ============================================================================
-- What the Optimizer draws: the characters who craft the plan, the lumber it uses, the table's
-- rows (its head is Goblin's), what there is to buy, and the opened decor's figures. The
-- screen's buttons are HDGR_Controller_Optimizer.lua's.
-- Click and tooltip handlers are module-level and read what the paint stamped on the frame.

HDG = HDG or {}
HDG.OptimizerRowActs = HDG.OptimizerRowActs or {}
local Acts  = HDG.OptimizerRowActs
local C     = HDG.Constants
local P     = C.OPTIMIZER_STAGE
local G     = C.GOBLIN_STAGE
local W     = HDG.CraftWords
local Words = HDG.GoblinWords

local WHITE = "Interface\\Buttons\\WHITE8X8"

local function _text(key) return HDG.Locale:Get(key) end
local function _dispatch(name, payload) HDG.ControllerHelpers.Mechanics.DispatchNamed(name, payload) end
local function _clearRowEd(row) row._ed = nil end   -- a pooled row keeps no envelope once released

-- Its box; the open one's shuts.
function Acts.Open(itemID) _dispatch("OPTIMIZER_TOGGLE_ROW", { itemID = itemID }) end

local LUMBER = {}
for _, lumber in ipairs(C.LUMBER_DATA) do LUMBER[lumber.id] = lumber end

-- ===== Who crafts it ==========================================================

local MAKER_PAD = 22

local function _makerLabel(maker) return maker.name .. "   " .. maker.crafts end
local function _onMaker(chip) _dispatch("OPTIMIZER_TOGGLE_MAKER", { charKey = chip._maker.key }) end
local function _makerTip() return { body = "locale:OPT_TIP_MAKER", anchor = "ANCHOR_TOP" } end

HDG.ChipStrip:RegisterCellKind("optimizerMaker", {
    constructor = function(parent, cfg)
        local chip = HDG.ChipStrip:DefaultChipConstructor(parent, cfg)
        chip:RegisterForClicks("LeftButtonUp")
        chip:SetScript("OnClick", _onMaker)
        HDG.TooltipEngine:Attach(chip, _makerTip)
        return chip
    end,
    binder = function(chip, maker)
        if not maker then return chip:Hide() end
        chip:Show()
        chip._maker = maker
        chip:SetText(HDG.Theme:ClassName(maker.name, maker.classFile) .. "   " .. maker.crafts)
        HDG.Theme:Register(chip, "Button", { variant = "tertiary", active = maker.isActive })
    end,
    sizer = function(maker, cfg)
        local width, high = HDG.ChipStrip:DefaultChipSizer({ label = _makerLabel(maker) }, cfg)
        return width + MAKER_PAD - cfg.chipPadH, high
    end,
})

-- ===== The lumber =============================================================

local LUMBER_BAR_LEFT = P.LUMBER_ICON + 7 + P.LUMBER_NAME + 7

local function _layoutLumberRow(row)
    row._iconTex = HDG.UI.MakeCellIcon(row, P.LUMBER_ICON)
    row._iconTex:SetPoint("LEFT")
    row._nameFs = HDG.UI.RowText(row, "body", "Text", "LEFT")
    row._nameFs:SetPoint("LEFT", P.LUMBER_ICON + 7, 0)
    row._nameFs:SetWidth(P.LUMBER_NAME)
    row._nameFs:SetWordWrap(false)
    row._countFs = HDG.UI.RowText(row, "body", "Text", "RIGHT")
    row._countFs:SetPoint("RIGHT")
    row._countFs:SetWidth(P.LUMBER_COUNT)
    row._countFs:SetWordWrap(false)
    row._trackTex = row:CreateTexture(nil, "ARTWORK", nil, 1)
    row._trackTex:SetPoint("LEFT", LUMBER_BAR_LEFT, 0)
    row._trackTex:SetPoint("RIGHT", row._countFs, "LEFT", -7, 0)
    row._trackTex:SetHeight(P.LUMBER_BAR)
    row._trackTex:SetTexture(WHITE)
    row._trackTex:SetVertexColor(0, 0, 0, 0.55)   -- scheme-invariant: a groove
    row._fillTex = row:CreateTexture(nil, "ARTWORK", nil, 2)
    row._fillTex:SetPoint("LEFT", row._trackTex, "LEFT", 1, 0)
    row._fillTex:SetHeight(P.LUMBER_BAR - 2)
    row._fillTex:SetTexture(WHITE)
end
local BAR_WIDTH = C.DECOR_STAGE.LIST_WIDTH - 16 - LUMBER_BAR_LEFT - P.LUMBER_COUNT - 7 - 2

local function _paintLumberRow(row, ed)
    row._iconTex:SetTexture(ed.icon)
    row._nameFs:SetText(HDG.Theme:ExpansionCode(ed.expansion) .. ed.name .. "|r")
    row._countFs:SetText(BreakUpLargeNumbers(ed.used) .. " / " .. BreakUpLargeNumbers(ed.held))
    row._fillTex:SetShown(ed.used > 0)
    if ed.used == 0 then return end
    local colour = HDG.Expansion.GetColor(ed.expansion)
    row._fillTex:SetVertexColor(colour[1], colour[2], colour[3])
    row._fillTex:SetWidth(math.max(1, BAR_WIDTH * math.min(1, ed.used / ed.held)))   -- a plan never uses lumber you have none of
end
local function _lumberTip(row)
    local ed = row._ed
    row._tipItemID, row._tipName, row._tipUsed, row._tipLeft = ed.itemID, HDG.Format.LocalItemName(ed.itemID, ed.name), ed.used, ed.held - ed.used
    return HDG.TooltipRecipes.OptimizerLumber(row)
end

HDG.Rows:Register("optimizerLumberRow", {
    font    = "body",
    height  = P.LUMBER,
    factory = HDG.UI.MakeRowFactory({
        layout     = _layoutLumberRow,
        paint      = _paintLumberRow,
        laidOutTag = "_optimizerLumberLaidOut",
        wire       = function(row, ed)
            row._ed = ed
            HDG.TooltipEngine:Attach(row, _lumberTip)
        end,
        resetText  = { "_nameFs", "_countFs" },
        reset      = _clearRowEd,
    }),
    key     = function(ed) return "optlumber:" .. ed.itemID end,
})

-- ===== The table's rows =======================================================
-- A decor, in the plan or out of it, and the bar that folds those that are not.

local NAME_LEFT = G.CELL_PAD + G.PICTURE + 6 + G.PROF_ICON + 6
local NAME_LONG = { profit = 24, collection = 42 }   -- letters
local MAKER_LONG = 11

local function _layoutRest(row)
    row._foldFs = HDG.UI.RowText(row, "body", "Text", "LEFT")
    row._foldFs:SetPoint("LEFT", G.CELL_PAD, 0)
    row._restFs = HDG.UI.RowText(row, "subheading", "TextHeading", "LEFT")
    row._restFs:SetPoint("LEFT", 26, 0)
    row._restCountFs = HDG.UI.RowText(row, "body", "Text", "RIGHT")
    row._restCountFs:SetPoint("RIGHT", -G.CELL_PAD, 0)
end
local function _layoutOptimizerRow(row)
    HDG.GoblinRowActs.LayoutPicture(row)
    row._cells = {}
    for _, column in ipairs(C.OPTIMIZER_COLUMNS.profit) do   -- New decor's are among them
        local fs = HDG.UI.RowText(row, "body", "Text", column.isText and "LEFT" or "RIGHT")
        fs:SetWordWrap(column.id == "name")
        row._cells[column.id] = fs
    end
    row._cells.name:SetMaxLines(2)
    row._whyFs = HDG.UI.RowText(row, "small", "Text", "LEFT")
    row._whyFs:SetPoint("BOTTOMLEFT", NAME_LEFT, 1)
    row._whyFs:SetWordWrap(false)
    _layoutRest(row)
end

-- Where the columns stand: only another kind of plan moves them.
local function _placeCells(row, mode)
    if row._mode == mode then return end
    row._mode = mode
    for _, fs in pairs(row._cells) do fs:Hide() end
    local left = 0
    for _, column in ipairs(C.OPTIMIZER_COLUMNS[mode]) do
        local fs, from = row._cells[column.id], column.id == "name" and NAME_LEFT or column.isText and G.CELL_PAD or 0
        fs:SetWidth(column.width - from - (column.isText and 2 or G.CELL_PAD))
        fs._left = left + from
        fs:ClearAllPoints()
        fs:SetPoint("LEFT", fs._left, 0)
        fs:Show()
        left = left + column.width
    end
    row._whyFs:SetWidth(row._cells.name:GetWidth())
end

-- A decor left out says why under its name, which then keeps to one line.
local function _paintName(row, ed, mode)
    local fs = row._cells.name
    HDG.UI.applyFontRole(fs, (ed.why or #ed.name > NAME_LONG[mode]) and "small" or "body")
    fs:SetMaxLines(ed.why and 1 or 2)
    fs:ClearAllPoints()
    fs:SetPoint(ed.why and "TOPLEFT" or "LEFT", NAME_LEFT, ed.why and -2 or 0)
    fs:SetText(ed.name)
    row._whyFs:SetText(ed.why and W.Low(ed.why) or "")
end

local function _paintDecor(row, ed)
    local mode, cells = ed.isNew and "collection" or "profit", row._cells
    _placeCells(row, mode)
    HDG.StyleScene.PaintPiece(row._picTex, ed.itemID, G.PICTURE, G.PICTURE - 2)
    HDG.UI.PaintIcon(row._profTex, HDG.Format.ProfessionAtlas(ed.profession), nil, C.PLACEHOLDER_ICON)
    _paintName(row, ed, mode)
    local lumber = LUMBER[ed.lumberID]
    HDG.UI.applyFontRole(cells.maker, #ed.makerName > MAKER_LONG and mode == "profit" and "small" or "body")
    cells.maker:SetText(HDG.Theme:ClassName(ed.makerName, ed.maker.classFile))
    cells.make:SetText(ed.crafts > 0 and ed.crafts or "-")
    cells.lumber:SetText(HDG.Theme:ExpansionCode(lumber.expansion) .. lumber.shortName .. " " .. ed.lumber .. "|r")
    cells.sell:SetText(HDG.Format.ShortMoney(ed.sells))
    cells.buy:SetText(ed.buys == 0 and "-" or HDG.Format.ShortMoney(ed.buys))
    cells.profit:SetText(Words.Gain(HDG.Format.ShortMoney(ed.profit), ed.profit))
end
local function _paintRest(row, ed)
    row._mode = nil   -- the next decor drawn here places its columns again
    for _, fs in pairs(row._cells) do fs:Hide() end
    row._whyFs:SetText("")
    row._foldFs:SetText(HDG.UI.CollapsePrefix(ed.collapsed))
    row._restFs:SetText(ed.label)
    row._restCountFs:SetText(ed.count)
end
local function _paintOptimizerRow(row, ed)
    local isRest = ed.kind == "optimizerRest"
    row._picTex:SetShown(not isRest)
    row._profTex:SetShown(not isRest)
    for _, key in ipairs({ "_foldFs", "_restFs", "_restCountFs" }) do row[key]:SetShown(isRest) end
    if isRest then return _paintRest(row, ed) end
    _paintDecor(row, ed)
end

local ROW_HINTS = { leftText = "locale:OPT_HINT_OPEN" }
-- What HDG.TooltipRecipes.RecipeRow reads off the frame.
local function _rowTip(row)
    local ed = row._ed
    if ed.kind == "optimizerRest" then return nil end
    row._itemID, row._recipeID, row._name, row._clickHints = ed.itemID, ed.itemID, ed.name, ROW_HINTS
    row._qtyMult, row._isPlanned = math.max(1, ed.crafts), true
    return HDG.TooltipRecipes.RecipeRow(row)
end
local function _onRowClick(row)
    if row._ed.kind == "optimizerRest" then return _dispatch("OPTIMIZER_TOGGLE_REST") end
    Acts.Open(row._ed.itemID)
end

HDG.Rows:Register("optimizerRow", {
    font    = "body",
    height  = function(_index, ed) return ed.kind == "optimizerRest" and P.REST or P.ROW end,
    factory = HDG.UI.MakeRowFactory({
        layout     = _layoutOptimizerRow,
        paint      = _paintOptimizerRow,
        laidOutTag = "_optimizerLaidOut",
        selectable = true,
        clicks     = "LeftButtonUp",
        wire       = function(row, ed)
            row._ed = ed
            row:SetScript("OnClick", _onRowClick)
            HDG.TooltipEngine:Attach(row, _rowTip)
        end,
        reset      = _clearRowEd,
    }),
    key     = function(ed) return ed.kind == "optimizerRest" and "optrest" or "opt:" .. ed.itemID end,
})

-- ===== What there is to buy ===================================================

local BUY_ICON, BUY_COST, BUY_COUNT = 19, 60, 44
local BUY_HINT = { shiftText = "locale:HINT_SHIFT_AH_SEARCH" }

local function _onBuyClick(cell)
    if IsShiftKeyDown() then HDG.UI.LinkMaterial(cell._ed.itemID, cell._ed.name) end
end
local function _buyTip(cell)
    local ed = cell._ed
    cell._tipItemID, cell._tipName, cell._tipHints, cell._tipNeed, cell._tipIsTotal = ed.itemID, ed.name, BUY_HINT, 0, false
    return HDG.TooltipRecipes.CraftMaterial(cell)
end
local function _layoutBuy(cell)
    cell._iconTex = HDG.UI.MakeCellIcon(cell, BUY_ICON)
    cell._iconTex:SetPoint("LEFT")
    cell._costFs = HDG.UI.RowText(cell, "body", "Text", "RIGHT")
    cell._costFs:SetPoint("RIGHT")
    cell._costFs:SetWidth(BUY_COST)
    cell._countFs = HDG.UI.RowText(cell, "body", "Text", "RIGHT")
    cell._countFs:SetPoint("RIGHT", cell._costFs, "LEFT", -4, 0)
    cell._countFs:SetWidth(BUY_COUNT)
    cell._nameFs = HDG.UI.RowText(cell, "body", "Text", "LEFT")
    cell._nameFs:SetPoint("LEFT", BUY_ICON + 6, 0)
    cell._nameFs:SetPoint("RIGHT", cell._countFs, "LEFT", -5, 0)
    for _, fs in ipairs({ cell._costFs, cell._countFs, cell._nameFs }) do fs:SetWordWrap(false) end
    cell:RegisterForClicks("LeftButtonUp")
    cell:SetScript("OnClick", _onBuyClick)
    HDG.TooltipEngine:Attach(cell, _buyTip)
end
HDG.CardGrid:RegisterCellKind("optimizerBuy", {
    template = "Button",
    initFunc = function(cell, ed)
        if not cell._laidOut then
            _layoutBuy(cell)
            cell._laidOut = true
        end
        cell:Show()
        cell._ed = ed
        cell._iconTex:SetTexture(ed.icon)
        cell._nameFs:SetText(ed.name)
        cell._countFs:SetText(BreakUpLargeNumbers(ed.qty))
        cell._costFs:SetText(ed.cost and HDG.Format.ShortMoney(ed.cost) or _text("GOB_NO_PRICE"))   -- exception(nullable): nobody prices it
    end,
    resetFunc = function(_pool, cell) cell._ed = nil end,
})

-- ===== The opened decor's figures =============================================
-- For one, and for all the plan makes: with only one, a single column.

local FIGURE_COLUMN = 70

local function _layoutFigureRow(row)
    row._allFs = HDG.UI.RowText(row, "body", "Text", "RIGHT")
    row._allFs:SetPoint("RIGHT")
    row._allFs:SetWidth(FIGURE_COLUMN)
    row._eachFs = HDG.UI.RowText(row, "body", "Text", "RIGHT")
    row._eachFs:SetWidth(FIGURE_COLUMN)
    row._labelFs = HDG.UI.RowText(row, "body", "Text", "LEFT")
    row._labelFs:SetPoint("LEFT")
    row._labelFs:SetPoint("RIGHT", row._eachFs, "LEFT", -4, 0)
    row._labelFs:SetWordWrap(false)
end
local function _paintFigureRow(row, ed)
    local function heading(text) return ed.isHead and W.Paint("semantic.accent", text) or text end
    row._labelFs:SetText(ed.label)
    row._eachFs:SetPoint("RIGHT", ed.all and -FIGURE_COLUMN or 0, 0)
    row._eachFs:SetText(heading(ed.each))
    row._allFs:SetText(ed.all and heading(ed.all) or "")
end
HDG.Rows:Register("optimizerFigureRow", {
    font    = "body",
    height  = P.FIGURE,
    factory = HDG.UI.MakeRowFactory({
        layout     = _layoutFigureRow,
        paint      = _paintFigureRow,
        laidOutTag = "_optimizerFigureLaidOut",
        resetText  = { "_labelFs", "_eachFs", "_allFs" },
    }),
    key     = function(ed) return "optfigure:" .. ed.key end,
})
