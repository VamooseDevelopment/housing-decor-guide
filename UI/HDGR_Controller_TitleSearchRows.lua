-- HDG.TitleSearchRows
-- ============================================================================
-- What the title bar's search draws: the box itself, the ? beside it, the kinds beside the results, and the
-- results: a heading, a hit, the line while the catalog loads. What a key or a click does is
-- HDGR_Controller_TitleSearch.lua's.

HDG = HDG or {}
HDG.TitleSearchRows = HDG.TitleSearchRows or {}
local Draw = HDG.TitleSearchRows
local SIZE = HDG.Constants.TITLE_SEARCH

local function _read(name) return HDG.Selectors:Call(name, HDG.Store:GetState(), {}) end

-- ===== The box ===============================================================

local BOX = { padLeft = 27, padRight = 24, glass = 13, x = 4, xThick = 1.5, xButton = 20 }

-- Two strokes, each as far from the middle as BOX.x.
local function _addStroke(button, up)
    local stroke = button:CreateLine(nil, "OVERLAY")
    stroke:SetThickness(BOX.xThick)
    stroke:SetStartPoint("CENTER", button, -BOX.x, -BOX.x * up)
    stroke:SetEndPoint("CENTER", button, BOX.x, BOX.x * up)
    return stroke
end

-- No role of its own: its frame's skinner paints it.
local function _ownText(frame, font, words)
    local fs = frame:CreateFontString(nil, "OVERLAY")
    HDG.UI.applyFontRole(fs, font)
    fs:SetText(words)
    return fs
end

local function _onClear() HDG.TitleSearchController.Clear() end
local function _buildBox(parent, spec)
    local box = HDG.UI:EditBox(parent, {}, spec.font)
    box:SetAltArrowKeyMode(false)   -- Up and Down are the list's
    box._padLeft, box._padRight = BOX.padLeft, BOX.padRight
    box._glass = box:CreateTexture(nil, "OVERLAY")
    box._glass:SetAtlas("common-search-magnifyingglass")
    box._glass:SetSize(BOX.glass, BOX.glass)
    box._hint = _ownText(box, spec.font, spec.placeholder)
    box._hint:SetJustifyH("LEFT")
    box._clear = CreateFrame("Button", nil, box)
    box._clear:SetSize(BOX.xButton, SIZE.BOX_H)
    box._clear:SetScript("OnClick", _onClear)
    box._strokes = { _addStroke(box._clear, 1), _addStroke(box._clear, -1) }
    Draw.ShowTyped(box)
    return box
end

-- The hint gives way to the first letter, and the X comes with it.
function Draw.ShowTyped(box)
    local has = box:GetText() ~= ""
    box._hint:SetShown(not has)
    box._clear:SetShown(has)
end

HDG.WidgetTypes:Register("titleSearchBox", {
    build = _buildBox,
    skin = "TitleSearchBox",
    requiresFont = function() return true end,
    specFields = { "font", "placeholder" },
})

-- The ? beside it: nothing to click, its socket lit while its card is up.
local function _buildHelp(parent, spec)
    local help = CreateFrame("Button", nil, parent)
    help.icon = _ownText(help, spec.font, "?")
    help._iconSize = 0   -- of the BarSocket skinner's pictures, and it has none
    help:HookScript("OnEnter", function() HDG.Theme:SetState(help, { active = true }) end)
    help:HookScript("OnLeave", function() HDG.Theme:SetState(help, { active = false }) end)
    return help
end
HDG.WidgetTypes:Register("titleSearchHelp", {
    build = _buildHelp,
    skin = "TitleSearchHelp",
    requiresFont = function() return true end,
    specFields = { "font" },
})

-- At its panel's own level: one above, it covers the words the panel writes on it.
local function _buildGround(parent)
    local ground = CreateFrame("Frame", nil, parent)
    ground:SetFrameLevel(parent:GetFrameLevel())
    return ground
end
local function _registerGround(kind, skin)
    HDG.WidgetTypes:Register(kind, {
        build = _buildGround,
        skin = skin,
        requiresFont = function() return false end,
        specFields = {},
    })
end
_registerGround("titleSearchGround", "TitleSearchGround")
_registerGround("titleSearchHelpBlock", "TitleSearchHelpBlock")

-- ===== The kinds =============================================================

local function _layoutKind(row)
    row._nameFs = HDG.UI.RowText(row, "body", "Text", "LEFT")
    row._nameFs:SetPoint("LEFT", 11, 0)
    row._countFs = HDG.UI.RowText(row, "body", "Text", "RIGHT")
    row._countFs:SetPoint("RIGHT", -9, 0)
end
local function _paintKind(row, ed)
    local role = ed.isEmpty and "TextDim" or ed.key == Draw.litGroup and "TextHeading" or "Text"
    HDG.Theme:Register(row._nameFs, role)
    HDG.Theme:Register(row._countFs, role)
    row._nameFs:SetText(ed.title)
    row._countFs:SetText(ed.count)
    row:EnableMouse(not ed.isEmpty)
end
local function _onKind(row) HDG.TitleSearchController.Jump(row._ed.key) end
local function _wireKind(row, ed)
    row._ed = ed
    row:SetScript("OnClick", _onKind)
end
local function _clearEd(row) row._ed = nil end   -- a pooled row keeps no envelope once released

HDG.Rows:Register("titleSearchKindRow", {
    font    = "body",
    height  = SIZE.KIND_H,
    factory = HDG.UI.MakeRowFactory({
        layout     = _layoutKind,
        paint      = _paintKind,
        laidOutTag = "_tsKindLaidOut",
        selectedFn = function(ed) return ed.key == Draw.litGroup end,
        wire       = _wireKind,
        reset      = _clearEd,
    }),
    key     = function(ed) return ed.key end,
})

-- ===== A heading =============================================================

local function _onSeeAll(button) HDG.TitleSearchController.SeeAll(button:GetParent()._ed.group) end

local SEE = { h = 20, pad = 18 }
local function _makeSeeAll(row)
    local button = CreateFrame("Button", nil, row)
    button:SetPoint("RIGHT", -8, 0)
    button._textFs = HDG.UI.RowText(button, "small", "TitleSearchLink", "CENTER")
    button._textFs:SetPoint("CENTER")
    button:SetScript("OnClick", _onSeeAll)
    HDG.Theme:Register(button, "TitleSearchSeeAll")
    button:HookScript("OnEnter", function() HDG.Theme:SetState(button, { over = true }) end)
    button:HookScript("OnLeave", function() HDG.Theme:SetState(button, { over = false }) end)
    return button
end

local function _layoutHeading(row)
    row._bandTex = row:CreateTexture(nil, "BACKGROUND", nil, 2)
    row._bandTex:SetAllPoints()
    HDG.Theme:Register(row._bandTex, "TitleSearchBand")
    row._titleFs = HDG.UI.RowText(row, "subheading", "TitleSearchTitle", "LEFT")
    row._titleFs:SetPoint("LEFT", 10, 0)
    row._countFs = HDG.UI.RowText(row, "small", "Text", "LEFT")
    row._countFs:SetPoint("LEFT", row._titleFs, "RIGHT", 6, 0)
    row._see = _makeSeeAll(row)
end
local function _paintHeading(row, ed)
    row._ed = ed
    row._titleFs:SetText(ed.title)
    row._countFs:SetText(ed.count)
    row._see:SetShown(ed.see ~= nil)
    if not ed.see then return end   -- exception(optional): HDG's screens are on no screen of their own
    row._see._textFs:SetText(ed.see)
    row._see:SetSize(math.ceil(row._see._textFs:GetUnboundedStringWidth()) + SEE.pad, SEE.h)
end

-- The heading of the group you are in stays over the list (HDG.UI.StandingHeading).
Draw.STANDING = { height = SIZE.HEADING_H, layout = _layoutHeading, paint = _paintHeading,
                  isHeading = function(ed) return ed.kind == "heading" end }

-- ===== A hit =================================================================

local HIT = {
    picX = 10, picW = 31, picH = 30, icon = 20,
    tile = 24, tileIcon = 17,   -- a light theme's: the icons are drawn for a dark ground
    textX = 49, nameY = -5, lineY = 5, right = -8, side = 15,
}
local SIDE_ATLAS = { A = "communities-create-button-wow-alliance", H = "communities-create-button-wow-horde" }

local function _layoutHit(row)
    row._tileTex = row:CreateTexture(nil, "ARTWORK", nil, 1)
    HDG.Plate.Rounded(row._tileTex)
    row._tileTex:SetSize(HIT.tile, HIT.tile)
    row._tileTex:SetPoint("CENTER", row, "LEFT", HIT.picX + HIT.picW / 2, 0)
    row._picTex = row:CreateTexture(nil, "ARTWORK", nil, 2)
    row._picTex:SetPoint("CENTER", row, "LEFT", HIT.picX + HIT.picW / 2, 0)
    row._checkTex = row:CreateTexture(nil, "OVERLAY")
    row._checkTex:SetSize(13, 13)
    row._checkTex:SetPoint("TOPLEFT", 5, -3)
    row._checkTex:SetAtlas("common-icon-checkmark")
    row._sideTex = row:CreateTexture(nil, "ARTWORK", nil, 2)
    row._sideTex:SetSize(HIT.side, HIT.side)
    row._sideTex:SetPoint("RIGHT", HIT.right, 0)
    row._nameFs = HDG.UI.RowText(row, "body", "TextHeading", "LEFT")
    row._nameFs:SetWordWrap(false)
    row._lineFs = HDG.UI.RowText(row, "small", "Text", "LEFT")
    row._lineFs:SetWordWrap(false)
end

local function _paintPicture(row, face)
    local onTile = face.atlas ~= nil and HDG.Theme:GetScheme().isLight == true
    row._tileTex:SetShown(onTile)
    if not face.atlas then return HDG.StyleScene.PaintPiece(row._picTex, face.itemID, HIT.picW, HIT.picH) end
    local ground, size = HDG.Theme:GetColor("bar.tile"), onTile and HIT.tileIcon or HIT.icon
    row._tileTex:SetVertexColor(ground.r, ground.g, ground.b)
    row._picTex:Show()
    row._picTex:SetAtlas(face.atlas)
    row._picTex:SetSize(size, size)
end
-- Its two lines, short of the badge when there is one.
local function _placeWords(row, side)
    local right = HIT.right - (side and HIT.side + 6 or 0)
    row._nameFs:ClearAllPoints()
    row._nameFs:SetPoint("TOPLEFT", HIT.textX, HIT.nameY)
    row._nameFs:SetPoint("TOPRIGHT", right, HIT.nameY)
    row._lineFs:ClearAllPoints()
    row._lineFs:SetPoint("BOTTOMLEFT", HIT.textX, HIT.lineY)
    row._lineFs:SetPoint("BOTTOMRIGHT", right, HIT.lineY)
end
local function _paintHit(row, ed)
    local face = ed.x.face(ed)
    _paintPicture(row, face)
    local atlas = SIDE_ATLAS[face.side or "N"]   -- exception(optional): most are for both sides
    row._sideTex:SetShown(atlas ~= nil)
    if atlas then row._sideTex:SetAtlas(atlas) end
    row._checkTex:SetShown(face.isCollected == true)
    _placeWords(row, atlas)
    row._nameFs:SetText(ed.x.name(ed))
    row._lineFs:SetText(face.line)
end

local function _paintLoading(row, ed)
    row._lineFs:ClearAllPoints()
    row._lineFs:SetPoint("LEFT", HIT.textX, 0)
    row._lineFs:SetText(ed.text)
end

-- ===== The three as one row kind =============================================

local PARTS = {
    heading = { "_bandTex", "_titleFs", "_countFs", "_see" },
    hit     = { "_tileTex", "_picTex", "_checkTex", "_sideTex", "_nameFs", "_lineFs" },
    loading = { "_lineFs" },
}
local PAINT = { heading = _paintHeading, hit = _paintHit, loading = _paintLoading }

local function _paintRow(row, ed)
    for _, parts in pairs(PARTS) do
        for _, part in ipairs(parts) do row[part]:Hide() end
    end
    for _, part in ipairs(PARTS[ed.kind]) do row[part]:Show() end
    PAINT[ed.kind](row, ed)
end

-- The whole of a line the row had to cut.
local function _tip(row)
    local ed = row._ed
    if ed.kind ~= "hit" or not (row._nameFs:IsTruncated() or row._lineFs:IsTruncated()) then return nil end   -- exception(nullable): the row says it all
    return { title = ed.name, body = ed.x.face(ed).line, anchor = "ANCHOR_RIGHT" }
end
local function _onRow(row)
    if row._ed.kind == "hit" then HDG.TitleSearchController.Open(row._ed) end
end
local function _onRowEnter(row)
    if row._ed.kind == "hit" then HDG.TitleSearchController.Hover(row._ed.key) end
end
local function _wireRow(row, ed)
    row._ed = ed
    row:SetScript("OnClick", _onRow)
    HDG.TooltipEngine:Attach(row, _tip)
    if row._tsHover then return end
    row._tsHover = true
    row:HookScript("OnEnter", _onRowEnter)
end

local HEIGHT = { heading = SIZE.HEADING_H, hit = SIZE.ROW_H, loading = SIZE.ROW_H }
local function _isPicked(ed) return ed.kind == "hit" and ed.key == _read("titleSearch.picked") end

HDG.Rows:Register("titleSearchRow", {
    font    = "body",
    height  = function(_index, ed) return HEIGHT[ed.kind] end,
    factory = HDG.UI.MakeRowFactory({
        layout     = function(row) _layoutHeading(row); _layoutHit(row) end,
        paint      = _paintRow,
        laidOutTag = "_tsRowLaidOut",
        selectedFn = _isPicked,
        wire       = _wireRow,
        reset      = _clearEd,
    }),
    key     = function(ed) return ed.key end,
})

-- The pick moved: only the rows' washes change.
function Draw.Mark(scrollBox)
    scrollBox:ForEachFrame(function(row, ed)
        if ed.kind == "hit" then HDG.UI.PaintRowChrome(row, _isPicked(ed)) end
    end)
end
