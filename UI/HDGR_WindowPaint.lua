-- HDGR_WindowPaint.lua
-- ============================================================================
-- The paint of the main window's own parts: the title bar and the bar along the foot, the
-- buttons at the title's right end, the sidebar and its rows. Each is a role in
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
    tex:SetHeight(h)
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
end

-- `drop`: how far the socket's top comes down, out of the snow.
local function _placeSocket(button, drop)
    button._socketEdge:SetPoint("TOPLEFT", 0, -drop)
    button._socketFace:SetPoint("TOPLEFT", SOCKET.inset, -drop - SOCKET.inset)
    button._socketFace:SetPoint("BOTTOMRIGHT", -SOCKET.inset, SOCKET.inset)
    local size = button._iconSize * (drop > 0 and SOCKET.snowIcon or 1)
    for _, get in ipairs(ICON_STATES) do
        local tex = button[get](button)
        if tex then   -- exception(nullable): the close button draws its X itself and has none of the three
            tex:ClearAllPoints()
            tex:SetPoint("CENTER", 0, -drop / 2)
            tex:SetSize(size, size)
        end
    end
    if button.icon then button.icon:SetPoint("CENTER", 0, -drop / 2) end   -- exception(optional): only the close button's
end

-- state.active: the window the button opens is on the screen.
function Skinners.BarSocket(button, _scheme, state)
    if not button._socketEdge then _buildSocket(button) end
    _placeSocket(button, Theme:Chrome("decorations") and SOCKET.snow or 0)
    local open = state ~= nil and state.active == true
    local face, accent = _token("bar.socket"), _token("bar.line")
    -- The face lets the bar through, and the edge under it would show there: an edge is a
    -- ring only when what is inside it is solid, so the ground is laid over it first.
    local ground = _token("bar.bg")
    local mix = HDGR_ColorMath.Mix(ground, { r = face.r, g = face.g, b = face.b }, face.a)
    _tint(button._socketEdge, open and accent or _token("bar.socketEdge"))
    _tint(button._socketFace, open and HDGR_ColorMath.Mix(mix, accent, SOCKET.glow) or mix)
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
    edge:SetWidth(1)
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
    divider:SetHeight(1)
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
