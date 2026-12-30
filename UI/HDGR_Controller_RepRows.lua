-- HDG.RepRows
-- ============================================================================
-- Reputations' rows: the list's, the ladder's, and the lines of the box along the foot. What
-- they say is the selectors' (HDGR_Selectors_RepFilters.lua, HDGR_Selectors_RepPages.lua).
-- Click and tooltip handlers are module-level and read what the paint stamped on the frame
-- (row._ed, tile._ed): rows repaint on every scroll. The clicks are HDG.RepRows.Pick*, which
-- HDGR_Controller_Reputations.lua uses too.

HDG = HDG or {}
HDG.RepRows = HDG.RepRows or {}
local RepRows = HDG.RepRows
local CH = HDG.ControllerHelpers
local C  = HDG.Constants
local P  = C.REP_STAGE
local R  = C.RECIPE_STAGE   -- the headings are Recipe Sources'

local function _text(key) return HDG.Locale:Get(key) end
local function _read(selector) return HDG.Selectors:Call(selector, HDG.Store:GetState(), {}) end
local function _dispatch(name, payload) CH.Mechanics.DispatchNamed(name, payload) end

local WHITE = "Interface\\Buttons\\WHITE8X8"
local CHECK = "|A:common-icon-checkmark:12:12|a"
local SIDE_SIZE = 15
local SIDE_ATLAS = { A = "communities-create-button-wow-alliance", H = "communities-create-button-wow-horde" }

-- ===== Picking ================================================================

function RepRows.PickRep(ed) _dispatch("REP_SELECT", { rep = ed.rep, row = ed.key }) end

-- Shift-click links the item in chat, as in the other lists.
local function _pickItem(ed)
    if IsShiftKeyDown() then return HDG.UI.LinkItem(ed.itemID) end
    local ui = HDG.Store:GetState().session.ui.reputations
    _dispatch("REP_SELECT", { rep = ui.selected, row = ui.selectedRow, item = ed.item })
end
local function _pickVendor(ed)
    local ui = HDG.Store:GetState().session.ui.reputations
    _dispatch("REP_SELECT", { rep = ui.selected, row = ui.selectedRow, item = _read("reputations.item").key, vendor = ed.key })
end

local function _clearRowEd(row) row._ed = nil end   -- a pooled row keeps no envelope once released

local function _makeSide(row)
    row._sideTex = row:CreateTexture(nil, "ARTWORK", nil, 2)
    row._sideTex:SetSize(SIDE_SIZE, SIDE_SIZE)
end
local function _paintSide(row, side)
    row._sideTex:SetShown(side ~= nil)
    if side then row._sideTex:SetAtlas(SIDE_ATLAS[side]) end
    return side ~= nil
end

-- ===== The list's rows ========================================================
-- A heading over its reputations: the picture of what is worth showing, the name, how much is
-- had; under them where the player stands and what comes next, and the bar along the foot.

local PIC_LEFT, NAME_LEFT = 6, 48
local BAR_WIDTH = C.DECOR_STAGE.LIST_WIDTH - 32 - NAME_LEFT

local function _layoutListRow(row)
    row._picTex = row:CreateTexture(nil, "ARTWORK", nil, 2)
    row._picTex:SetPoint("CENTER", row, "LEFT", PIC_LEFT + P.PICTURE / 2, 0)
    row._foldFs = HDG.UI.RowText(row, "body", "TextStatus", "LEFT")
    row._foldFs:SetPoint("LEFT", 6, 0)
    row._countFs = HDG.UI.RowText(row, "small", "Text", "RIGHT")
    row._nameFs = HDG.UI.RowText(row, "body", "Text", "LEFT")
    row._nameFs:SetWordWrap(false)
    row._atFs = HDG.UI.RowText(row, "small", "Text", "LEFT")
    row._atFs:SetPoint("BOTTOMLEFT", NAME_LEFT, 6)
    row._atFs:SetPoint("RIGHT", -8, 0)
    row._atFs:SetWordWrap(false)
    row._barTex = HDG.UI.FootBar(row, NAME_LEFT)
    _makeSide(row)
    row._sideTex:SetPoint("RIGHT", row._countFs, "LEFT", -5, 0)
end

local function _paintHeader(row, ed)
    HDG.Theme:Register(row, "RowChrome", { header = true })
    HDG.UI.applyFontRole(row._nameFs, "body")
    row._foldFs:SetText(HDG.UI.CollapsePrefix(ed.collapsed))
    row._nameFs:SetPoint("LEFT", 20, 0)
    row._nameFs:SetText(HDG.Theme:ColorCode("semantic.accent") .. ed.label .. "|r")
    row._countFs:SetPoint("RIGHT", -8, 0)
    row._atFs:SetText("")
    row._picTex:Hide()
    row._barTex:Hide()
    _paintSide(row, nil)
end

local HOW_TONE = { buy = "semantic.warning", done = "semantic.success" }
local function _howText(ed)
    if not ed.how then return ed.at end   -- exception(optional): nothing to add when the standing can't be read, or another faction's
    local how = ed.tone and HDG.Theme:ColorCode(HOW_TONE[ed.tone]) .. ed.how .. "|r" or ed.how
    return _text("REP_AND_THEN"):format(ed.at, how)
end
local function _paintRep(row, ed)
    HDG.UI.applyFontRole(row._nameFs, #ed.name > P.NAME_LONG and "small" or "body")
    row._foldFs:SetText("")
    row._nameFs:SetPoint("TOPLEFT", NAME_LEFT, -6)
    row._nameFs:SetText(HDG.Theme:CollectionLabel(ed.isDone, ed.name))
    row._countFs:SetPoint("TOPRIGHT", -8, -7)
    row._atFs:SetText(_howText(ed))
    HDG.StyleScene.PaintPiece(row._picTex, ed.itemID, P.PICTURE, P.PICTURE)
    HDG.UI.PaintFootBar(row._barTex, ed.part, BAR_WIDTH, ed.isMax)
    _paintSide(row, ed.side)
end

local function _paintListRow(row, ed)
    row._nameFs:ClearAllPoints()
    row._countFs:ClearAllPoints()
    if ed.kind == "header" then _paintHeader(row, ed) else _paintRep(row, ed) end
    row._countFs:SetText(ed.count)
    row._nameFs:SetPoint("RIGHT", row._sideTex:IsShown() and row._sideTex or row._countFs, "LEFT", -6, 0)
end

local LIST_CLICK = { header = function(ed) _dispatch("REP_TOGGLE_GROUP", { key = ed.group }) end, rep = RepRows.PickRep }
local function _onListRowClick(self) LIST_CLICK[self._ed.kind](self._ed) end

-- The whole of a line the row had to cut.
local function _listTip(self)
    local ed = self._ed
    if ed.kind == "header" or not (self._nameFs:IsTruncated() or self._atFs:IsTruncated()) then return nil end   -- exception(nullable): the row says it all
    return { title = ed.name, body = _howText(ed), anchor = "ANCHOR_RIGHT" }
end

HDG.Rows:Register("repListRow", {
    font    = "body",
    height  = function(_index, ed) return ed.kind == "header" and R.HEADER or P.ROW end,
    factory = HDG.UI.MakeRowFactory({
        layout     = _layoutListRow,
        paint      = _paintListRow,
        laidOutTag = "_repListLaidOut",
        selectable = true,
        clicks     = "LeftButtonUp",
        wire       = function(row, ed)
            row._ed = ed
            row:SetScript("OnClick", _onListRowClick)
            HDG.TooltipEngine:Attach(row, _listTip)
        end,
        resetText  = { "_nameFs", "_countFs", "_foldFs", "_atFs" },
        reset      = _clearRowEd,
    }),
    key     = function(ed) return ed.key end,
})

-- ===== The ladder's rows ======================================================
-- A rung: its marker, the standing, what is there to buy or how far it is. Under it what it
-- gives, by name or as pictures. The line runs down the left through all of them.

local MARKER_IN = 2   -- the ring round a marker
local MARK = {
    met     = { ring = "semantic.success", text = CHECK },
    next    = { ring = "semantic.accent",  text = "|A:QuestSharing-Padlock:13:11|a" },
    later   = { ring = "border.default",   text = "|A:QuestSharing-Padlock:13:11|a" },
    unknown = { ring = "border.default",   text = "?" },
}
local TILE_MARK = 18   -- the bag over a picture that can be bought
local BAG = "|A:" .. C.MAP_PIN.BAG_ATLAS .. ":" .. TILE_MARK .. ":" .. TILE_MARK .. "|a"

local function _itemTip(self)
    local tip = self._ed.tip
    return tip and { title = tip.title, body = tip.body, anchor = "ANCHOR_LEFT" }   -- exception(optional): a rung has none
end
local function _onItemClick(self) _pickItem(self._ed) end

local function _disc(row, size, sublevel)
    local tex = row:CreateTexture(nil, "ARTWORK", nil, sublevel)
    tex:SetSize(size, size)
    tex:SetPoint("CENTER", row, "TOPLEFT", P.MARKER / 2, -P.MARKER / 2)
    tex:SetTexture(WHITE)
    HDG.UI.CircleMask(tex)
    return tex
end
local function _lineTex(row, sublevel, role, state)
    local tex = row:CreateTexture(nil, "ARTWORK", nil, sublevel)
    tex:SetWidth(P.LINE_WIDTH)
    HDG.Theme:Register(tex, role, state)
    return tex
end

local function _makeTile(row, i)
    local tile = CreateFrame("Button", nil, row)
    tile._edge = tile:CreateTexture(nil, "BACKGROUND")
    tile._edge:SetAllPoints()
    tile._edge:SetTexture(WHITE)
    tile._back = tile:CreateTexture(nil, "BORDER")
    tile._back:SetPoint("TOPLEFT", 1, -1)
    tile._back:SetPoint("BOTTOMRIGHT", -1, 1)
    tile._back:SetTexture(WHITE)
    HDG.UI.ToneTexture(tile._back, "surface.canvas")
    tile._picTex = tile:CreateTexture(nil, "ARTWORK")
    tile._picTex:SetPoint("CENTER")
    tile._bookTex = tile:CreateTexture(nil, "OVERLAY")   -- a recipe's: its corner is free of the other mark
    tile._bookTex:SetTexture(C.MAP_PIN.BOOK)
    tile._bookTex:SetSize(P.TILE_BOOK, P.TILE_BOOK)
    tile._bookTex:SetPoint("BOTTOMLEFT", 2, 2)
    tile._markFs = HDG.UI.RowText(tile, "small", "Text", "RIGHT")
    tile._markFs:SetPoint("TOPRIGHT", -1, -1)
    tile:RegisterForClicks("LeftButtonUp")
    tile:SetScript("OnClick", _onItemClick)
    HDG.TooltipEngine:Attach(tile, _itemTip)
    row._tiles[i] = tile
    return tile
end

local function _layoutLadderRow(row)
    row._trackTex = _lineTex(row, 1, "ProgressBarTrack")
    row._fillTex  = _lineTex(row, 2, "ProgressBarFill", { variant = "accent" })
    row._ringTex  = _disc(row, P.MARKER, 3)
    row._discTex  = _disc(row, P.MARKER - 2 * MARKER_IN, 4)
    HDG.UI.ToneTexture(row._discTex, "surface.canvas")
    row._markFs = HDG.UI.RowText(row, "small", "Text", "CENTER")
    row._markFs:SetPoint("CENTER", row._ringTex, "CENTER")
    row._endFs  = HDG.UI.RowText(row, "small", "Text", "RIGHT")
    row._nameFs = HDG.UI.RowText(row, "body", "Text", "LEFT")
    row._whatFs = HDG.UI.RowText(row, "small", "Text", "LEFT")
    row._whatFs:SetPoint("TOPLEFT", row._nameFs, "BOTTOMLEFT", 0, -1)
    row._whatFs:SetPoint("RIGHT", row._nameFs, "RIGHT")
    row._whatFs:SetWordWrap(false)
    row._picTex = row:CreateTexture(nil, "ARTWORK", nil, 3)
    row._tiles  = {}
end

local function _paintLine(row, ed)
    local isRung = ed.kind == "rung"
    for tex, length in pairs({ [row._trackTex] = ed.line or 0, [row._fillTex] = ed.fill or 0 }) do   -- exception(optional): no line under the last rung
        tex:ClearAllPoints()
        tex:SetPoint("TOPLEFT", (P.MARKER - P.LINE_WIDTH) / 2, isRung and -P.MARKER or 0)
        tex:SetHeight(math.max(length, 1))
        tex:SetShown(length > 0)
    end
end

local LADDER_PAINT = {}
function LADDER_PAINT.rung(row, ed)
    local mark = MARK[ed.mark]
    HDG.UI.ToneTexture(row._ringTex, mark.ring)
    row._markFs:SetText(mark.text)
    HDG.UI.applyFontRole(row._nameFs, "subheading")
    row._nameFs:SetWordWrap(false)
    row._nameFs:SetPoint("LEFT", row, "TOPLEFT", P.LEFT, -P.MARKER / 2)
    row._nameFs:SetPoint("RIGHT", row._endFs, "LEFT", -6, 0)
    row._nameFs:SetText(ed.mark == "next" and HDG.Theme:ColorCode("semantic.accent") .. ed.label .. "|r" or ed.label)
    row._endFs:SetPoint("RIGHT", row, "TOPRIGHT", -5, -P.MARKER / 2)
    row._endFs:SetText(ed.tone == "buy" and ed.text and HDG.Theme:ColorCode("semantic.warning") .. ed.text .. "|r" or ed.text or "")   -- exception(optional): nothing to say of a rung all had, or another faction's
end
local ITEM_END = {
    got = CHECK,
    buy = function() return HDG.Theme:ColorCode("semantic.warning") .. _text("REP_BUY") .. "|r" end,
}
function LADDER_PAINT.item(row, ed)
    local mid, ending = -(ed.own - 4) / 2, ITEM_END[ed.state]
    row._picTex:SetPoint("CENTER", row, "TOPLEFT", P.LEFT + 4 + P.ITEM_PICTURE / 2, mid)
    HDG.StyleScene.PaintPiece(row._picTex, ed.itemID, P.ITEM_PICTURE, P.ITEM_PICTURE)
    HDG.UI.applyFontRole(row._nameFs, "body")
    row._nameFs:SetWordWrap(true)
    row._nameFs:SetPoint("LEFT", row, "TOPLEFT", P.LEFT + P.ITEM_PICTURE + 12, ed.what and mid + P.ITEM_WHAT / 2 or mid)
    row._whatFs:SetText(ed.what or "")   -- exception(optional): decor is not marked
    row._nameFs:SetPoint("RIGHT", row._endFs, "LEFT", -6, 0)
    row._nameFs:SetText(ed.isPicked and HDG.Theme:ColorCode("semantic.accent") .. ed.name .. "|r" or HDG.Theme:CollectionLabel(ed.state == "got", ed.name))
    row._endFs:SetPoint("RIGHT", row, "TOPRIGHT", -5, mid)
    row._endFs:SetText(type(ending) == "function" and ending() or ending or "")   -- exception(nullable): only what is had or can be bought is marked
end

local TILE_END = { got = CHECK, buy = BAG }
local function _paintTile(tile, item, size)
    tile._ed = item
    tile:SetSize(size, size)
    HDG.UI.ToneTexture(tile._edge, item.isPicked and "semantic.accent" or "border.default")
    HDG.StyleScene.PaintPiece(tile._picTex, item.itemID, size - 6, size - 6)
    tile._bookTex:SetShown(item.what ~= nil)
    tile._markFs:SetText(TILE_END[item.state] or "")   -- exception(nullable): only what is had or can be bought is marked
end
function LADDER_PAINT.tiles(row, ed)
    local step = ed.size + P.TILE_GAP
    local across = math.floor((P.TILES_WIDTH + P.TILE_GAP) / step)
    for i, item in ipairs(ed.tiles) do
        local tile = row._tiles[i] or _makeTile(row, i)
        tile:ClearAllPoints()
        tile:SetPoint("TOPLEFT", P.LEFT + (i - 1) % across * step, -math.floor((i - 1) / across) * step)
        _paintTile(tile, item, ed.size)
        tile:Show()
    end
end

local function _paintLadderRow(row, ed)
    row._endFs:ClearAllPoints()
    row._nameFs:ClearAllPoints()
    row._picTex:ClearAllPoints()
    for _, text in ipairs({ "_markFs", "_endFs", "_nameFs", "_whatFs" }) do row[text]:SetText("") end
    row._ringTex:SetShown(ed.kind == "rung")
    row._discTex:SetShown(ed.kind == "rung")
    row._picTex:Hide()   -- PaintPiece shows it
    for _, tile in ipairs(row._tiles) do tile:Hide() end
    row:EnableMouse(ed.kind == "item")
    _paintLine(row, ed)
    LADDER_PAINT[ed.kind](row, ed)
end

HDG.Rows:Register("repLadderRow", {
    font    = "body",
    height  = function(_index, ed) return ed.height end,
    factory = HDG.UI.MakeRowFactory({
        layout     = _layoutLadderRow,
        paint      = _paintLadderRow,
        laidOutTag = "_repLadderLaidOut",
        clicks     = "LeftButtonUp",
        wire       = function(row, ed)
            row._ed = ed
            row:SetScript("OnClick", ed.kind == "item" and _onItemClick or nil)
            HDG.TooltipEngine:Attach(row, _itemTip)
        end,
        resetText  = { "_markFs", "_endFs", "_nameFs", "_whatFs" },
        reset      = _clearRowEd,
    }),
    key     = function(ed) return ed.key end,
})

-- ===== The lines of the box along the foot ====================================
-- Words, then who sells it: several vendors are each a row to click.

local WHERE_WIDTH = 190

local function _layoutFootRow(row)
    row._lineFs = HDG.UI.RowText(row, "body", "Text", "LEFT")
    row._lineFs:SetPoint("TOPLEFT", 6, -2)
    row._lineFs:SetPoint("BOTTOMRIGHT", -6, 0)
    row._lineFs:SetJustifyV("TOP")
    row._lineFs:SetWordWrap(true)
    row._howFs = HDG.UI.RowText(row, "body", "TextStatus", "LEFT")
    row._howFs:SetPoint("LEFT", 6, 0)
    row._whereFs = HDG.UI.RowText(row, "small", "Text", "RIGHT")
    row._whereFs:SetPoint("RIGHT", -6, 0)
    row._nameFs = HDG.UI.RowText(row, "body", "Text", "LEFT")
    row._nameFs:SetWordWrap(false)
    _makeSide(row)
end

-- "Sold by", the side's badge, the name, and where they stand.
local function _paintVendor(row, ed)
    row._howFs:SetText(ed.how or "")   -- exception(optional): said once, when there is one vendor
    row._whereFs:SetText(ed.where)
    row._whereFs:SetWidth(math.min(WHERE_WIDTH, math.ceil(row._whereFs:GetUnboundedStringWidth()) + 1))
    local hasSide = _paintSide(row, ed.side)
    local from, edge, gap = ed.how and row._howFs or row, ed.how and "RIGHT" or "LEFT", ed.how and 7 or 6
    if hasSide then
        row._sideTex:SetPoint("LEFT", from, edge, gap, 0)
        from, edge, gap = row._sideTex, "RIGHT", 5
    end
    row._nameFs:SetPoint("LEFT", from, edge, gap, 0)
    row._nameFs:SetPoint("RIGHT", row._whereFs, "LEFT", -6, 0)
    row._nameFs:SetText(ed.name)
end

local function _paintFootRow(row, ed)
    row._nameFs:ClearAllPoints()
    row._sideTex:ClearAllPoints()
    row:EnableMouse(ed.kind == "vendor")
    row._lineFs:SetText(ed.text or "")   -- exception(optional): a vendor has a name instead
    if ed.kind == "vendor" then return _paintVendor(row, ed) end
    for _, part in ipairs({ "_howFs", "_whereFs", "_nameFs" }) do row[part]:SetText("") end
    row._sideTex:Hide()
end

local function _onVendorClick(self) _pickVendor(self._ed) end

HDG.Rows:Register("repFootRow", {
    font    = "body",
    height  = function(_index, ed) return ed.kind == "vendor" and P.VENDOR or ed.lines * P.LINE end,
    factory = HDG.UI.MakeRowFactory({
        layout     = _layoutFootRow,
        paint      = _paintFootRow,
        laidOutTag = "_repFootLaidOut",
        selectedFn = function(ed) return ed.isPicked end,
        clicks     = "LeftButtonUp",
        wire       = function(row, ed)
            row._ed = ed
            row:SetScript("OnClick", ed.kind == "vendor" and _onVendorClick or nil)
        end,
        resetText  = { "_lineFs", "_howFs", "_whereFs", "_nameFs" },
        reset      = _clearRowEd,
    }),
    key     = function(ed) return ed.key end,
})
