-- HDGR_WindowPaint.lua
-- ============================================================================
-- The paint of the main window's own parts: the title bar and the bar along the foot, the
-- buttons at the title's right end, the search between them, the sidebar and its rows. Each is a role in
-- HDG.Theme.Skinners; the colours are the scheme's `nav` and `bar` tokens
-- (Core/HDGR_SchemeConstants.lua) and the wood is the Housing scheme's own.

HDG = HDG or {}
HDG.WindowPaint = HDG.WindowPaint or {}
local Paint    = HDG.WindowPaint
local Theme    = HDG.Theme
local Skinners = Theme.Skinners

local ART   = "Interface\\AddOns\\HousingDecorGuide\\textures\\"
local WHITE = "Interface\\Buttons\\WHITE8x8"

local BAR = {
    lineH     = 3,
    topShare  = 0.4,    -- of the bar's height: the light from above ends here and the dark below begins
    lightUp   = { dark = 0.11, light = 0.40 },
    dark      = { dark = 0.18, wood = 0.40, light = 0.07 },
    dropH     = 6,      -- the title bar's shadow on the window under it
    dropLift  = 20,     -- frame levels: over the panels the shadow falls on
    drop      = { dark = 0.53, light = 0.19 },
}
local SOCKET = {
    inset = 1,
    glow  = 0.35,       -- of the accent, over the socket of an open window
    snow  = 3,          -- Winter Veil's snow hangs this far over the sockets' top
    snowIcon = 0.88,
}
local NAV = {
    shadeW = { wood = 30, dark = 27, light = 15 },
    shade  = { wood = 0.53, dark = 0.24, light = 0.08 },
    litSplit = 0.55,    -- of the row: where the lit fill turns from its first slope to its second
}

local function _token(path) return Theme:GetColor(path) end
local function _color(c, a) return CreateColor(c.r, c.g, c.b, a or c.a or 1) end   -- exception(optional): an opaque token carries no alpha
local BLACK, CLEAR_BLACK = CreateColor(0, 0, 0, 1), CreateColor(0, 0, 0, 0)

local function _tint(tex, c) tex:SetVertexColor(c.r, c.g, c.b, c.a or 1) end       -- exception(optional): as in _color

local function _fill(frame, layer, sublevel)
    local tex = frame:CreateTexture(nil, layer, nil, sublevel)
    tex:SetTexture(WHITE)
    return tex
end

-- Across the frame, from its top or its foot, `h` high.
local function _strip(frame, edge, h, layer, sublevel)
    local tex = _fill(frame, layer, sublevel)
    tex:SetPoint(edge .. "LEFT")
    tex:SetPoint(edge .. "RIGHT")
    HDG.Plate.Across(tex, h)
    return tex
end

-- ===== The two bars ==========================================================
-- An upright atlas laid on its side, so its grain runs along the bar.
local function _layAcross(tex, atlas)
    local info = C_Texture.GetAtlasInfo(atlas)
    local l, r, t, b = info.leftTexCoord, info.rightTexCoord, info.topTexCoord, info.bottomTexCoord
    tex:SetTexture(info.file or info.filename)   -- exception(boundary): GetAtlasInfo gives one or the other
    tex:SetTexCoord(l, b, r, b, l, t, r, t)
end

local function _buildBar(frame, height, lineEdge)
    local top = height * BAR.topShare
    local parts = { ground = _fill(frame, "BACKGROUND", 0) }
    parts.ground:SetAllPoints()
    parts.light = _strip(frame, "TOP", top, "BACKGROUND", 1)
    parts.dark = _strip(frame, "BOTTOM", height - top, "BACKGROUND", 1)
    parts.line = _strip(frame, lineEdge, BAR.lineH, "BORDER", 1)
    parts.edges = _strip(frame, lineEdge, BAR.lineH, "BORDER", 2)
    parts.edges:SetTexture(ART .. "hdg_barlineshade")
    frame._bar = parts
    return parts
end

local function _paintGround(tex, wood)
    if wood then
        _layAcross(tex, wood)
        tex:SetVertexColor(1, 1, 1, 1)
        return
    end
    tex:SetTexture(WHITE)
    tex:SetTexCoord(0, 1, 0, 1)
    _tint(tex, _token("bar.bg"))
end

-- The wooden scheme's line is its gilt as drawn; the others tint theirs.
local function _paintLine(parts, wood)
    parts.edges:SetShown(not wood)
    parts.line:SetTexture(ART .. (wood and "hdg_giltline" or "hdg_barline"))
    _tint(parts.line, wood and { r = 1, g = 1, b = 1 } or _token("bar.line"))
end

local function _paintBar(frame, height, lineEdge, scheme)
    local parts, wood = frame._bar or _buildBar(frame, height, lineEdge), Theme:Chrome("titleBand")
    _paintGround(parts.ground, wood)
    local ground = scheme.isLight and "light" or "dark"
    parts.light:SetGradient("VERTICAL", CreateColor(1, 1, 1, 0), CreateColor(1, 1, 1, BAR.lightUp[ground]))
    parts.dark:SetGradient("VERTICAL", CreateColor(0, 0, 0, BAR.dark[wood and "wood" or ground]), CLEAR_BLACK)
    _paintLine(parts, wood)
end

local function _buildDrop(frame)
    local holder = CreateFrame("Frame", nil, frame)
    holder:SetPoint("TOPLEFT", frame, "BOTTOMLEFT")
    holder:SetPoint("TOPRIGHT", frame, "BOTTOMRIGHT")
    holder:SetHeight(BAR.dropH)
    holder:SetFrameLevel(frame:GetFrameLevel() + BAR.dropLift)
    local tex = _fill(holder, "OVERLAY")
    tex:SetAllPoints()
    tex:SetGradient("VERTICAL", CLEAR_BLACK, BLACK)
    frame._drop = tex
    return tex
end

function Skinners.TitleBar(frame, scheme)
    _paintBar(frame, HDG.LayoutConfig.CHROME_HEIGHT, "BOTTOM", scheme)
    local drop = frame._drop or _buildDrop(frame)
    drop:SetAlpha(scheme.isLight and BAR.drop.light or BAR.drop.dark)
end

function Skinners.StatusRail(frame, scheme)
    _paintBar(frame, HDG.LayoutConfig.STATUS_RAIL_HEIGHT, "TOP", scheme)
end

-- Words on either bar and in the sidebar. A light theme's are dark: no shadow.
function Paint.WordShadow(fs, scheme)
    fs:SetShadowOffset(0, scheme.isLight and 0 or -1)
    fs:SetShadowColor(0, 0, 0, scheme.isLight and 0 or 0.8)
end
function Skinners.BarText(fs, scheme)
    local c = _token("bar.text")
    fs:SetTextColor(c.r, c.g, c.b, 1)
    Paint.WordShadow(fs, scheme)
end

-- ===== The title's buttons ===================================================
local ICON_STATES = { "GetNormalTexture", "GetPushedTexture", "GetHighlightTexture" }

local function _buildSocket(button)
    button._socketEdge = button:CreateTexture(nil, "BACKGROUND", nil, 1)
    button._socketFace = button:CreateTexture(nil, "BACKGROUND", nil, 2)
    HDG.Plate.Rounded(button._socketEdge)
    HDG.Plate.Rounded(button._socketFace)
    button._socketEdge:SetPoint("BOTTOMRIGHT")
    HDG.Plate.Ring(button._socketEdge, button._socketFace, SOCKET.inset)
end

-- `drop`: how far the socket's top comes down, out of the snow.
local function _placeSocket(button, drop)
    button._socketEdge:SetPoint("TOPLEFT", 0, -drop)
    local size = button._iconSize * (drop > 0 and SOCKET.snowIcon or 1)
    for _, get in ipairs(ICON_STATES) do
        local tex = button[get](button)
        if tex then   -- exception(nullable): the close button draws its X itself and has none of the three
            tex:ClearAllPoints()
            tex:SetPoint("CENTER", 0, -drop / 2)
            tex:SetSize(size, size)
        end
    end
    if button.icon then button.icon:SetPoint("CENTER", 0, -drop / 2) end   -- exception(optional): only the close button's and the search's ?
end

-- The face lets the bar through, and the edge under it would show there: an edge is a
-- ring only when what is inside it is solid, so the ground is laid over it first.
local function _socketGround()
    local face = _token("bar.socket")
    return HDGR_ColorMath.Mix(_token("bar.bg"), { r = face.r, g = face.g, b = face.b }, face.a)
end

-- state.active: the window the button opens is on the screen.
function Skinners.BarSocket(button, _scheme, state)
    if not button._socketEdge then _buildSocket(button) end
    _placeSocket(button, Theme:Chrome("decorations") and SOCKET.snow or 0)
    local open = state ~= nil and state.active == true
    local accent, mix = _token("bar.line"), _socketGround()
    _tint(button._socketEdge, open and accent or _token("bar.socketEdge"))
    _tint(button._socketFace, open and HDGR_ColorMath.Mix(mix, accent, SOCKET.glow) or mix)
end

-- ===== The bottom bar's size buttons ==========================================
local SIZE_STEP = { inset = 1, bar = 8, thick = 1.5, off = 0.45 }

local function _buildSizeStep(button)
    button._socketEdge = button:CreateTexture(nil, "BACKGROUND", nil, 1)
    button._socketFace = button:CreateTexture(nil, "BACKGROUND", nil, 2)
    HDG.Plate.Rounded(button._socketEdge)
    HDG.Plate.Rounded(button._socketFace)
    button._socketEdge:SetAllPoints()
    HDG.Plate.Ring(button._socketEdge, button._socketFace, SIZE_STEP.inset)
    button._across, button._down = _fill(button, "ARTWORK"), _fill(button, "ARTWORK")
    button._across:SetPoint("CENTER")
    button._across:SetSize(SIZE_STEP.bar, SIZE_STEP.thick)
    button._down:SetPoint("CENTER")
    button._down:SetSize(SIZE_STEP.thick, SIZE_STEP.bar)
end
-- state.isPlus; state.isOff: there is no further to go; state.over: the mouse is on it.
function Skinners.SizeStep(button, _scheme, state)
    if not button._socketEdge then _buildSizeStep(button) end
    _tint(button._socketEdge, _token(state.over and not state.isOff and "bar.line" or "bar.socketEdge"))
    _tint(button._socketFace, _socketGround())
    _tint(button._across, _token("bar.icon"))
    _tint(button._down, _token("bar.icon"))
    button._down:SetShown(state.isPlus)
    button:SetAlpha(state.isOff and SIZE_STEP.off or 1)
end
-- The line between two things a bar says.
function Skinners.BarRule(tex)
    local c = _token("bar.text")
    tex:SetColorTexture(c.r, c.g, c.b, 0.4)
end

-- ===== The sidebar ===========================================================
local function _shadeKind(scheme)
    if Theme:Chrome("navPanel") then return "wood" end
    return scheme.isLight and "light" or "dark"
end

local function _buildNavRegion(frame)
    local ground = _fill(frame, "BACKGROUND", -7)
    ground:SetAllPoints()
    local shade = _fill(frame, "BACKGROUND", -6)
    shade:SetPoint("TOPRIGHT")
    shade:SetPoint("BOTTOMRIGHT")
    local edge = _fill(frame, "BORDER")
    edge:SetPoint("TOPRIGHT")
    edge:SetPoint("BOTTOMRIGHT")
    HDG.Plate.Down(edge, 1)
    frame._nav = { ground = ground, shade = shade, edge = edge }
    return frame._nav
end

function Skinners.NavRegion(frame, scheme)
    local parts, wood, kind = frame._nav or _buildNavRegion(frame), Theme:Chrome("navPanel"), _shadeKind(scheme)
    if wood then
        parts.ground:SetAtlas(wood)
        parts.ground:SetVertexColor(1, 1, 1, 1)
    else
        parts.ground:SetTexture(WHITE)
        parts.ground:SetTexCoord(0, 1, 0, 1)   -- an atlas leaves its own behind
        _tint(parts.ground, _token("nav.bg"))
    end
    parts.shade:SetWidth(NAV.shadeW[kind])
    parts.shade:SetGradient("HORIZONTAL", CLEAR_BLACK, CreateColor(0, 0, 0, NAV.shade[kind]))
    _tint(parts.edge, _token("border.default"))
end

-- ===== A sidebar row =========================================================
-- The row's own textures, for the cell that builds it (UI/HDGR_Controller_Nav.lua).
function Paint.BuildNavRow(row)
    local split = HDG.LayoutConfig.NAV_WIDTH * NAV.litSplit
    local first, second = _fill(row, "BACKGROUND", 1), _fill(row, "BACKGROUND", 1)
    first:SetPoint("TOPLEFT")
    first:SetPoint("BOTTOMLEFT")
    first:SetWidth(split)
    second:SetPoint("TOPLEFT", split, 0)
    second:SetPoint("BOTTOMRIGHT")
    local bar = _fill(row, "BORDER")
    bar:SetPoint("TOPLEFT")
    bar:SetPoint("BOTTOMLEFT")
    bar:SetWidth(3)
    local hover = _fill(row, "HIGHLIGHT")
    hover:SetAllPoints()
    local divider = row:CreateTexture(nil, "BORDER")
    divider:SetTexture(ART .. "hdg_fadeline")
    divider:SetPoint("TOPLEFT", 6, 0)
    divider:SetPoint("TOPRIGHT", -6, 0)
    HDG.Plate.Across(divider, 1)
    divider:SetAlpha(0.45)
    row._paint = { first = first, second = second, bar = bar, hover = hover, divider = divider }
end

function Paint.SetFoldArrow(tex)
    tex:SetTexture(ART .. "hdg_caret")
end

local function _paintLit(parts, lit)
    parts.first:SetShown(lit)
    parts.second:SetShown(lit)
    parts.bar:SetShown(lit)
    if not lit then return end
    local middle = _color(_token("nav.litMiddle"))
    parts.first:SetGradient("HORIZONTAL", _color(_token("nav.lit")), middle)
    parts.second:SetGradient("HORIZONTAL", middle, _color(_token("nav.litEnd")))
    _tint(parts.bar, _token("semantic.accent"))
end

-- The row icons are drawn for a dark ground, so on a light theme each stands on a dark tile.
local function _paintIconTile(row, scheme, isGroup)
    row._tile:SetShown(isGroup and scheme.isLight == true)
    _tint(row._tile, _token("bar.tile"))
end

-- state: group (a heading row, else a page), first (no line over it), lit (the page you are on).
function Skinners.NavRow(row, scheme, state)
    local parts = row._paint
    _paintLit(parts, state.lit)
    _tint(parts.hover, _token("nav.hover"))
    parts.divider:SetShown(state.group and not state.first)
    _tint(parts.divider, _token("nav.line"))
    _paintIconTile(row, scheme, state.group)
    _tint(row._arrow, _token("nav.arrow"))
    local bright = state.lit or state.over
    local word = _token(bright and "nav.current" or state.group and "nav.group" or "nav.page")
    row._label:SetTextColor(word.r, word.g, word.b, 1)
    Paint.WordShadow(row._label, scheme)
end

-- ===== The search ============================================================
-- The box in the title bar and the results under it. Open, the two are one shape: each is a
-- rounded box squared off along the side where the other joins it, and only the box's rule
-- crosses between them.
local SEARCH = {
    edge   = 1,
    radius = { shut = 4, open = 6 },
    corner = 8,        -- of the open box, with a unit to spare
    drop   = 3,        -- its top comes down this far, out from under the wooden frame or Winter Veil's snow
    hint   = 0.82,     -- of the words' own strength
    glassX = 8,
    clearX = -2,
}
-- The list's ground and its headings'. A dark scheme's panel colour is made for a card on the
-- window's dark ground; a whole panel of it is paler than the screen it hangs over.
local function _searchGrounds(scheme)
    if scheme.isLight then return _token("surface.panel"), _token("surface.panel_header") end
    local list = HDGR_ColorMath.Mix(_token("surface.sunken"), _token("surface.panel"), 0.5)
    return list, HDGR_ColorMath.Mix(list, _token("surface.panel_header"), 0.35)
end

-- What stands in a panel starts SEARCH.edge in from its frame, and would cover part of a border
-- a whole pixel wide. So the border gives way: it stands this far outside the frame.
local function _out(edge) return HDG.Plate.Pixels(edge, SEARCH.edge) - SEARCH.edge end

-- `join`: the side the other half is on, "TOP" or "BOTTOM". `drop`: how far its top comes down.
local function _placeHalf(half, join, drop)
    HDG.Plate.Fit(half.edge, function(edge)
        local out = _out(edge)
        edge:SetPoint("TOPLEFT", -out, join == "TOP" and 0 or out - drop)
        edge:SetPoint("BOTTOMRIGHT", out, join == "BOTTOM" and 0 or -out)
    end)
end
local function _buildHalf(frame, join)
    local half = { edge = frame:CreateTexture(nil, "BACKGROUND", nil, 1), face = frame:CreateTexture(nil, "BACKGROUND", nil, 2),
                   squareEdge = _strip(frame, join, SEARCH.corner, "BACKGROUND", 3), squareFace = _fill(frame, "BACKGROUND", 4) }
    _placeHalf(half, join, 0)
    HDG.Plate.Ring(half.edge, half.face, SEARCH.edge)
    half.squareEdge:SetPoint(join .. "LEFT", half.edge, join .. "LEFT")
    half.squareEdge:SetPoint(join .. "RIGHT", half.edge, join .. "RIGHT")
    HDG.Plate.Fit(half.squareFace, function(face)   -- its sides alone: it is open where the halves meet
        local by = HDG.Plate.Pixels(face, SEARCH.edge)
        face:SetPoint("TOPLEFT", half.squareEdge, "TOPLEFT", by, 0)
        face:SetPoint("BOTTOMRIGHT", half.squareEdge, "BOTTOMRIGHT", -by, 0)
    end)
    return half
end
local function _paintHalf(half, edge, face, isJoined)
    local radius = SEARCH.radius[isJoined and "open" or "shut"]
    HDG.Plate.Rounded(half.edge, radius)
    HDG.Plate.Rounded(half.face, radius)
    _tint(half.edge, edge)
    _tint(half.face, face)
    _tint(half.squareEdge, edge)
    _tint(half.squareFace, face)
    half.squareEdge:SetShown(isJoined)
    half.squareFace:SetShown(isJoined)
end

local function _placeBoxWords(box, drop)
    box:SetTextInsets(box._padLeft, box._padRight, drop, 0)
    box._glass:SetPoint("LEFT", SEARCH.glassX, -drop / 2)
    box._hint:SetPoint("LEFT", box._padLeft, -drop / 2)
    box._clear:SetPoint("RIGHT", SEARCH.clearX, -drop / 2)
end
local function _paintBoxWords(box, scheme, isOpen)
    local word = _token(isOpen and "text.heading" or "bar.icon")
    box:SetTextColor(word.r, word.g, word.b, 1)
    box._hint:SetTextColor(word.r, word.g, word.b, SEARCH.hint)
    box:SetShadowColor(0, 0, 0, (isOpen or scheme.isLight) and 0 or 0.8)
    _tint(box._glass, isOpen and _token("semantic.accent") or _token("bar.iconOver"))
    for _, stroke in ipairs(box._strokes) do stroke:SetColorTexture(word.r, word.g, word.b, 1) end
end

-- state.isOpen: its results hang under it. state.over: the mouse is on it.
function Skinners.TitleSearchBox(box, scheme, state)
    local half = box._half
    if not half then
        half = _buildHalf(box, "BOTTOM")
        box._half = half
    end
    local isOpen = state ~= nil and state.isOpen == true
    local drop = (Theme:Chrome("windowBorder") or Theme:Chrome("decorations")) and SEARCH.drop or 0
    _placeHalf(half, "BOTTOM", drop)
    _placeBoxWords(box, drop)
    local isLit = isOpen or (state ~= nil and state.over == true)
    _paintHalf(half, _token(isLit and "bar.frame" or "bar.socketEdge"), _token(isOpen and "surface.sunken" or "bar.well"), isOpen)
    _paintBoxWords(box, scheme, isOpen)
end

-- state.active: the mouse is on it.
function Skinners.TitleSearchHelp(help, scheme, state)
    Skinners.BarSocket(help, scheme, state)
    local word = _token(state ~= nil and state.active and "bar.iconOver" or "bar.icon")
    help.icon:SetTextColor(word.r, word.g, word.b, 1)
    Paint.WordShadow(help.icon, scheme)
end

function Skinners.TitleSearchPanel(frame, scheme)
    local half = frame._half
    if not half then
        half = _buildHalf(frame, "TOP")
        half.rule = _strip(frame, "TOP", 1, "BORDER", 1)
        frame._half = half
    end
    _paintHalf(half, _token("bar.frame"), (_searchGrounds(scheme)), true)
    _tint(half.rule, _token("bar.frame"))
end

-- The card under the ?. It is all the headings' colour; each block under a heading is laid over it.
function Skinners.TitleSearchHelpCard(frame, scheme)
    local card = frame._card
    if not card then
        card = { edge = frame:CreateTexture(nil, "BACKGROUND", nil, 1), face = frame:CreateTexture(nil, "BACKGROUND", nil, 2) }
        HDG.Plate.Fit(card.edge, function(edge)
            local out = _out(edge)
            edge:SetPoint("TOPLEFT", -out, out)
            edge:SetPoint("BOTTOMRIGHT", out, -out)
        end)
        HDG.Plate.Ring(card.edge, card.face, SEARCH.edge)
        HDG.Plate.Rounded(card.edge, SEARCH.radius.open)
        HDG.Plate.Rounded(card.face, SEARCH.radius.open)
        frame._card = card
    end
    local _, band = _searchGrounds(scheme)
    _tint(card.edge, _token("bar.frame"))
    _tint(card.face, band)
end
function Skinners.TitleSearchHelpBlock(frame, scheme)
    local tex = frame._block
    if not tex then
        tex = { list = _fill(frame, "BACKGROUND", 3), over = _strip(frame, "TOP", 1, "BORDER", 1), under = _strip(frame, "BOTTOM", 1, "BORDER", 1) }
        tex.list:SetAllPoints()
        frame._block = tex
    end
    _tint(tex.list, (_searchGrounds(scheme)))
    _tint(tex.over, _token("border.default"))
    _tint(tex.under, _token("border.default"))
end

-- What the results stand on: the kinds' ground, the list's, and the foot's, whose corners are
-- the panel's own.
local function _buildSearchGround(frame)
    local S, tex = HDG.Constants.TITLE_SEARCH, {}
    tex.foot = frame:CreateTexture(nil, "BACKGROUND", nil, 1)
    HDG.Plate.Rounded(tex.foot, SEARCH.radius.open)
    tex.foot:SetPoint("BOTTOMLEFT")
    tex.foot:SetPoint("BOTTOMRIGHT")
    tex.foot:SetHeight(S.FOOT_H + SEARCH.corner)
    tex.kinds, tex.list = _fill(frame, "BACKGROUND", 2), _fill(frame, "BACKGROUND", 2)
    tex.kinds:SetPoint("TOPLEFT")
    tex.kinds:SetPoint("BOTTOMLEFT", 0, S.FOOT_H)
    tex.kinds:SetWidth(S.KINDS_W)
    tex.list:SetPoint("TOPLEFT", S.KINDS_W, 0)
    tex.list:SetPoint("BOTTOMRIGHT", 0, S.FOOT_H)
    tex.side, tex.over = _fill(frame, "BORDER"), _fill(frame, "BORDER")
    tex.side:SetPoint("TOPRIGHT", tex.kinds, "TOPRIGHT")
    tex.side:SetPoint("BOTTOMRIGHT", tex.kinds, "BOTTOMRIGHT")
    HDG.Plate.Down(tex.side, 1)
    tex.over:SetPoint("BOTTOMLEFT", 0, S.FOOT_H)
    tex.over:SetPoint("BOTTOMRIGHT", 0, S.FOOT_H)
    HDG.Plate.Across(tex.over, 1)
    return tex
end
function Skinners.TitleSearchGround(frame, scheme)
    local tex = frame._ground or _buildSearchGround(frame)
    frame._ground = tex
    local list, band = _searchGrounds(scheme)
    _tint(tex.foot, band)
    _tint(tex.kinds, _token("surface.sunken"))
    _tint(tex.list, list)
    _tint(tex.side, _token("border.default"))
    _tint(tex.over, _token("border.default"))
end

-- A heading in the results: its band, its words, and the button to the kind's own screen.
function Skinners.TitleSearchBand(tex, scheme)
    local _, band = _searchGrounds(scheme)
    tex:SetColorTexture(band.r, band.g, band.b, 1)
end
-- A light scheme's colours are made to read on its palest ground; a dark one's are not on these.
local function _writeOn(fs, scheme, c, ground)
    if not scheme.isLight then c = HDGR_ColorMath.Lighten(c, ground, HDGR_ColorMath.WORD) end
    fs:SetTextColor(c.r, c.g, c.b, 1)
end
function Skinners.TitleSearchTitle(fs, scheme)
    local _, band = _searchGrounds(scheme)
    _writeOn(fs, scheme, _token("bar.lead"), band)   -- not the accent: that is what lights the words found
end
-- What to type, in the card's examples.
function Skinners.TitleSearchTyped(fs, scheme)
    _writeOn(fs, scheme, _token("semantic.accent"), (_searchGrounds(scheme)))
end
function Skinners.TitleSearchLink(fs, scheme)
    _writeOn(fs, scheme, _token("semantic.accent"), _token("surface.sunken"))
end
function Skinners.TitleSearchSeeAll(button, scheme, state)
    if not button._edge then
        button._edge, button._face = button:CreateTexture(nil, "BACKGROUND", nil, 3), button:CreateTexture(nil, "BACKGROUND", nil, 4)
        HDG.Plate.Rounded(button._edge)
        HDG.Plate.Rounded(button._face)
        button._edge:SetAllPoints()
        HDG.Plate.Ring(button._edge, button._face, SEARCH.edge)
    end
    local isOver = state ~= nil and state.over == true
    _tint(button._edge, _token(isOver and "semantic.accent" or "border.default"))
    _tint(button._face, _token(scheme.isLight and "surface.raised" or "surface.sunken"))
end
