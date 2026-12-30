-- HDG.WarehouseRowActs
-- ============================================================================
-- What the Warehouse draws: the lumber table's rows (its head is Goblin's) and the farming
-- runs; the materials' list, and the lines and the icon of a material's page. The decor are
-- HDGR_Controller_DecorTiles.lua's, the screen's buttons HDGR_Controller_Warehouse.lua's.
-- Click and tooltip handlers are module-level and read what the paint stamped on the frame.

HDG = HDG or {}
HDG.WarehouseRowActs = HDG.WarehouseRowActs or {}
local Acts = HDG.WarehouseRowActs
local C = HDG.Constants
local P = C.WAREHOUSE_STAGE
local W = HDG.CraftWords

local WHITE = "Interface\\Buttons\\WHITE8X8"
local CELL_PAD = C.GOBLIN_STAGE.CELL_PAD   -- the head's

local function _text(key) return HDG.Locale:Get(key) end
local function _dispatch(name, payload) HDG.ControllerHelpers.Mechanics.DispatchNamed(name, payload) end
local function _clearRowEd(row) row._ed = nil end   -- a pooled row keeps no envelope once released

-- Which half shows ("mode"), whose lumber ("lumberID"), whose page ("materialID").
function Acts.Pick(key, value) _dispatch("WAREHOUSE_SET", { key = key, value = value }) end

-- ===== The lumber table =======================================================

local COLUMN = {}
do
    local left = 0
    for _, column in ipairs(C.LUMBER_COLUMNS) do
        COLUMN[column.id] = { left = left, width = column.width }
        left = left + column.width
    end
end
local NAME_LEFT = CELL_PAD + P.ICON + 7
local BAR_WIDTH = COLUMN.needs.width - P.BAR_COUNT - CELL_PAD - 14

local function _layoutBar(row)
    row._trackTex = row:CreateTexture(nil, "ARTWORK", nil, 1)
    row._trackTex:SetPoint("LEFT", COLUMN.needs.left + 9, 0)
    row._trackTex:SetSize(BAR_WIDTH, P.BAR)
    row._trackTex:SetTexture(WHITE)
    row._trackTex:SetVertexColor(0, 0, 0, 0.55)   -- scheme-invariant: a groove
    row._fillTex = row:CreateTexture(nil, "ARTWORK", nil, 2)
    row._fillTex:SetPoint("LEFT", row._trackTex, "LEFT", 1, 0)
    row._fillTex:SetHeight(P.BAR - 2)
    row._fillTex:SetTexture(WHITE)
end
local function _layoutLumberRow(row)
    row._iconTex = HDG.UI.MakeCellIcon(row, P.ICON)
    row._iconTex:SetPoint("LEFT", CELL_PAD, 0)
    row._cells = {}
    for _, column in ipairs(C.LUMBER_COLUMNS) do
        local from = column.id == "name" and NAME_LEFT or column.isText and CELL_PAD or 0
        local fs = HDG.UI.RowText(row, column.id == "stock" and "subheading" or "body", "Text", column.isText and "LEFT" or "RIGHT")
        fs:SetPoint("LEFT", COLUMN[column.id].left + from, 0)
        fs:SetWidth(column.width - from - (column.isText and 2 or CELL_PAD))
        fs:SetWordWrap(false)
        row._cells[column.id] = fs
    end
    _layoutBar(row)
end

-- Green once there is enough, orange with some of it, red with none; a dash with nothing to make.
local function _needState(ed)
    if ed.stock >= ed.needs then return "semantic.success", W.Ok end
    if ed.stock > 0 then return "semantic.warning", W.Low end
    return "semantic.error", W.Bad
end
local function _paintNeeds(row, ed)
    row._trackTex:SetShown(ed.needs > 0)
    row._fillTex:SetShown(ed.needs > 0 and ed.stock > 0)
    if ed.needs == 0 then return row._cells.needs:SetText("-") end
    local token, paint = _needState(ed)
    row._cells.needs:SetText(paint(ed.stock .. " / " .. ed.needs))
    row._fillTex:SetWidth(math.max(1, (BAR_WIDTH - 2) * (ed.stock >= ed.needs and 1 or ed.stock / ed.needs)))
    HDG.UI.ToneTexture(row._fillTex, token)
end
local function _harvestText(ed)
    if ed.isDone then return W.CHECK .. " " .. W.Ok(_text("WARE_DONE")) end
    return ed.harvested and ed.harvested .. " / " .. ed.harvestOf or "-"   -- exception(nullable): the game hasn't said
end
local function _paintLumberRow(row, ed)
    local colour, cells = HDG.Theme:ExpansionCode(ed.expansion), row._cells
    row._iconTex:SetTexture(ed.icon)
    cells.name:SetText(ed.name)
    cells.expansion:SetText(colour .. ed.expansion .. "|r")
    for _, id in ipairs({ "bag", "bank", "warband", "others" }) do cells[id]:SetText(ed[id] > 0 and BreakUpLargeNumbers(ed[id]) or "-") end
    cells.stock:SetText(BreakUpLargeNumbers(ed.stock))
    local queue = ed.queue > 0 and BreakUpLargeNumbers(ed.queue) or "-"
    cells.queue:SetText(ed.queue > ed.stock and W.Bad(queue) or queue)
    cells.harvest:SetText(_harvestText(ed))
    _paintNeeds(row, ed)
end
local function _lumberTip(row)
    local ed = row._ed
    row._tipItemID, row._tipName, row._tipAchieveID = ed.itemID, HDG.Format.LocalItemName(ed.itemID, ed.name), ed.achieveID
    return HDG.TooltipRecipes.LumberStock(row)
end
local function _onLumber(row) Acts.Pick("lumberID", row._ed.itemID) end

HDG.Rows:Register("warehouseLumberRow", {
    font    = "body",
    height  = P.ROW,
    factory = HDG.UI.MakeRowFactory({
        layout     = _layoutLumberRow,
        paint      = _paintLumberRow,
        laidOutTag = "_warehouseLumberLaidOut",
        selectable = true,
        clicks     = "LeftButtonUp",
        wire       = function(row, ed)
            row._ed = ed
            row:SetScript("OnClick", _onLumber)
            HDG.TooltipEngine:Attach(row, _lumberTip)
        end,
        reset      = _clearRowEd,
    }),
    key     = function(ed) return "lumber:" .. ed.itemID end,
})

-- ===== The farming runs =======================================================

local RUN = { name = 78, gained = 40, who = 82, time = 32, gap = 6 }

local function _layoutRun(row)
    local function words(field, justify, width)
        local fs = HDG.UI.RowText(row, "small", "Text", justify)
        fs:SetWordWrap(false)
        if width then fs:SetWidth(width) end   -- exception(optional): the zone takes what is left
        row[field] = fs
        return fs
    end
    words("_nameFs", "LEFT", RUN.name):SetPoint("LEFT", 2, 0)
    words("_gainedFs", "RIGHT", RUN.gained):SetPoint("LEFT", row._nameFs, "RIGHT", RUN.gap, 0)
    words("_timeFs", "RIGHT", RUN.time):SetPoint("RIGHT", -2, 0)
    words("_whoFs", "LEFT", RUN.who):SetPoint("RIGHT", row._timeFs, "LEFT", -RUN.gap, 0)
    local zone = words("_zoneFs", "LEFT")
    zone:SetPoint("LEFT", row._gainedFs, "RIGHT", RUN.gap, 0)
    zone:SetPoint("RIGHT", row._whoFs, "LEFT", -RUN.gap, 0)
end
local function _paintRun(row, ed)
    row._nameFs:SetText(HDG.Theme:ExpansionCode(ed.expansion) .. ed.name .. "|r")
    row._gainedFs:SetText(W.Ok("+" .. BreakUpLargeNumbers(ed.gained)))
    row._zoneFs:SetText(ed.zone)
    row._whoFs:SetText(ed.classFile and HDG.Theme:ClassName(ed.character, ed.classFile) or ed.character)   -- exception(nullable): a character deleted since
    row._timeFs:SetText(ed.duration)
end
local function _runTip(row)
    local ed = row._ed
    return { title = ed.zone ~= "" and ed.zone or ed.name, body = ed.date, anchor = "ANCHOR_LEFT" }
end

HDG.Rows:Register("warehouseRunRow", {
    font    = "small",
    height  = P.HISTORY,
    factory = HDG.UI.MakeRowFactory({
        layout     = _layoutRun,
        paint      = _paintRun,
        laidOutTag = "_warehouseRunLaidOut",
        wire       = function(row, ed)
            row._ed = ed
            HDG.TooltipEngine:Attach(row, _runTip)
        end,
        resetText  = { "_nameFs", "_gainedFs", "_zoneFs", "_whoFs", "_timeFs" },
        reset      = _clearRowEd,
    }),
    key     = function(ed) return ed.key end,
})

-- ===== The materials' list ====================================================

local PLACES = { { id = "bag", atlas = "bag-main", size = P.PLACE },   -- the backpack: the bank's mark is a sack
                 { id = "bank", atlas = "Banker", size = P.PLACE },
                 { id = "warband", atlas = "warbands-icon", size = P.PLACE } }
local PLACES_WIDTH, COUNT_WIDTH = 3 * (P.PLACE + 3), 62

local function _layoutSection(row)
    row._foldFs = HDG.UI.RowText(row, "body", "TextStatus", "LEFT")
    row._foldFs:SetPoint("LEFT", 6, 0)
    row._headFs = HDG.UI.RowText(row, "body", "TextStatus", "LEFT")
    row._headFs:SetPoint("LEFT", 20, 0)
    row._sumFs = HDG.UI.RowText(row, "small", "Text", "RIGHT")
    row._sumFs:SetPoint("RIGHT", -8, 0)
end
-- Where it lies: each place keeps its own slot, so the marks line up down the list.
local function _layoutPlaces(row)
    row._places = {}
    for i, place in ipairs(PLACES) do
        local tex = row:CreateTexture(nil, "ARTWORK", nil, 2)
        tex:SetAtlas(place.atlas)
        tex:SetSize(place.size, place.size)
        tex:SetPoint("CENTER", row._countFs, "LEFT", (i - 0.5) * (P.PLACE + 3) - PLACES_WIDTH, 0)
        row._places[place.id] = tex
    end
end
local function _layoutMaterialRow(row)
    _layoutSection(row)
    row._iconTex = HDG.UI.MakeCellIcon(row, P.MATERIAL_ICON)
    row._iconTex:SetPoint("LEFT", 7, 0)
    row._countFs = HDG.UI.RowText(row, "body", "Text", "RIGHT")
    row._countFs:SetPoint("RIGHT", -8, 0)
    row._countFs:SetWidth(COUNT_WIDTH)
    row._countFs:SetWordWrap(false)
    _layoutPlaces(row)
    row._nameFs = HDG.UI.RowText(row, "body", "Text", "LEFT")
    row._nameFs:SetPoint("LEFT", row._iconTex, "RIGHT", 7, 0)
    row._nameFs:SetWordWrap(false)
end

local function _show(row, parts, isShown)
    for _, part in ipairs(parts) do row[part]:SetShown(isShown) end
end
local function _paintSection(row, ed)
    HDG.Theme:Register(row, "RowChrome", { header = true })
    for _, tex in pairs(row._places) do tex:Hide() end
    row._foldFs:SetText(HDG.UI.CollapsePrefix(ed.isFolded))
    row._headFs:SetText(ed.label)
    row._sumFs:SetText(ed.count)
end
-- What there is, or against what the queue takes.
local function _countText(m)
    if m.need == 0 then return m.have > 0 and BreakUpLargeNumbers(m.have) or "-" end
    return (m.have < m.need and W.Low or W.Ok)(m.have .. " / " .. m.need)
end
-- The name runs up to the first mark there is.
local function _paintPlaces(row, m)
    local taken = 0
    for i, place in ipairs(PLACES) do
        row._places[place.id]:SetShown(m[place.id] > 0)
        if m[place.id] > 0 and taken == 0 then taken = #PLACES - i + 1 end
    end
    row._nameFs:SetPoint("RIGHT", row._countFs, "LEFT", -taken * (P.PLACE + 3) - 4, 0)
end
local function _paintMaterialRow(row, ed)
    local isSection, m = ed.kind == "section", ed.m
    _show(row, { "_foldFs", "_headFs", "_sumFs" }, isSection)
    _show(row, { "_iconTex", "_nameFs", "_countFs" }, not isSection)
    if isSection then return _paintSection(row, ed) end
    row._iconTex:SetTexture(m.icon)
    row._nameFs:SetText(m.name)
    row._countFs:SetText(_countText(m))
    _paintPlaces(row, m)
end

local MATERIAL_HINTS = { shiftText = "locale:HINT_SHIFT_AH_SEARCH" }
local function _materialTip(row)
    local m = row._ed.m
    if not m then return nil end   -- exception(nullable): a heading
    row._tipItemID, row._tipName, row._tipHints, row._tipNeed, row._tipIsTotal = m.itemID, m.name, MATERIAL_HINTS, 0, false
    return HDG.TooltipRecipes.CraftMaterial(row)
end
local function _onMaterial(row)
    local ed = row._ed
    if ed.kind == "section" then return _dispatch("WAREHOUSE_TOGGLE_SECTION", { source = ed.source }) end
    if IsShiftKeyDown() then return HDG.UI.LinkMaterial(ed.itemID, ed.m.name) end
    Acts.Pick("materialID", ed.itemID)
end

HDG.Rows:Register("warehouseMaterialRow", {
    font    = "body",
    height  = function(_index, ed) return ed.kind == "section" and P.SECTION or P.MATERIAL end,
    factory = HDG.UI.MakeRowFactory({
        layout     = _layoutMaterialRow,
        paint      = _paintMaterialRow,
        laidOutTag = "_warehouseMaterialLaidOut",
        selectable = true,
        clicks     = "LeftButtonUp",
        wire       = function(row, ed)
            row._ed = ed
            row:SetScript("OnClick", _onMaterial)
            HDG.TooltipEngine:Attach(row, _materialTip)
        end,
        reset      = _clearRowEd,
    }),
    key     = function(ed) return ed.key end,
})

-- ===== A material's page ======================================================

-- line = { key, label, value }: who else has it, and what the queue makes of it.
local function _layoutLine(row)
    row._valueFs = HDG.UI.RowText(row, "body", "Text", "RIGHT")
    row._valueFs:SetPoint("RIGHT", -2, 0)
    row._labelFs = HDG.UI.RowText(row, "body", "Text", "LEFT")
    row._labelFs:SetPoint("LEFT")
    row._labelFs:SetPoint("RIGHT", row._valueFs, "LEFT", -6, 0)
    row._labelFs:SetWordWrap(false)
end
HDG.Rows:Register("warehouseLineRow", {
    font    = "body",
    height  = P.LINE,
    factory = HDG.UI.MakeRowFactory({
        layout     = _layoutLine,
        paint      = function(row, ed)
            row._labelFs:SetText(ed.label)
            row._valueFs:SetText(ed.value)
        end,
        laidOutTag = "_warehouseLineLaidOut",
        resetText  = { "_labelFs", "_valueFs" },
    }),
    key     = function(ed) return ed.key end,
})

-- An item's icon, bound: binding = { icon }.
HDG.WidgetTypes:Register("itemIcon", {
    build = function(parent)
        local frame = CreateFrame("Frame", nil, parent)
        local edge = frame:CreateTexture(nil, "BACKGROUND")
        edge:SetTexture(WHITE)
        edge:SetAllPoints()
        HDG.UI.ToneTexture(edge, "border.default")
        frame._iconTex = HDG.UI.MakeCellIcon(frame, 1)
        frame._iconTex:ClearAllPoints()
        frame._iconTex:SetPoint("TOPLEFT", 1, -1)
        frame._iconTex:SetPoint("BOTTOMRIGHT", -1, 1)
        return frame
    end,
    dispatch = { fields = { "icon" }, push = function(frame, values) frame._iconTex:SetTexture(values.icon) end },
    skin = "Bare",
    requiresFont = function() return false end,
    specFields = {},
})
