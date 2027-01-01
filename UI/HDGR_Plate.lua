-- HDGR_Plate.lua
-- ============================================================================
-- A light theme's own buttons, menus, tick boxes and text boxes. Blizzard's are near-black in every theme, so on
-- a scheme that carries `button.plate` each is drawn here from two rounded fills (an edge, a
-- face) and Blizzard's art is turned clear under them; on the others it is Blizzard's again.
-- Their roles (Button, TemplateMenu, TickBox, EditBox, LogBox) ask on every repaint, so a
-- change of theme swaps them both ways with nothing rebuilt.

HDG = HDG or {}
HDG.Plate = HDG.Plate or {}
local Plate = HDG.Plate

local ART    = "Interface\\AddOns\\HousingDecorGuide\\textures\\"
local ROUND  = { [4] = { art = ART .. "hdg_round4", margin = 5 }, [6] = { art = ART .. "hdg_round6", margin = 7 } }   -- [radius]; margin: the texels that are corner
local GLOSS  = 0.35           -- the light on a face's upper half
local TICK   = {
    share  = 2 / 3,           -- of the box: Blizzard's art keeps as much clear round it
    native = "Interface\\Buttons\\UI-CheckBox-Check",
    nativeOff = "Interface\\Buttons\\UI-CheckBox-Check-Disabled",
}
local STATES = { "GetNormalTexture", "GetPushedTexture", "GetHighlightTexture", "GetDisabledTexture" }

-- A white rounded box that stretches to any size; tint it. `radius`: 4, or 6 for a large panel.
function Plate.Rounded(tex, radius)
    local round = ROUND[radius or 4]   -- exception(optional): a button's corner
    tex:SetTexture(round.art)
    tex:SetTextureSliceMargins(round.margin, round.margin, round.margin, round.margin)
    tex:SetTextureSliceMode(Enum.UITextureSliceMode.Stretched)
end

-- ===== Whole screen pixels ===================================================
-- A thing 1 unit wide is under a pixel on a small screen scale, and rounds to one or to none as
-- it happens to fall: the search's card lost its bottom border that way (Vamoose, 2027-01-01).
-- So a thin line's width, and a border's, is a whole number of pixels and never none. `fit`
-- lays `region` out, and runs again whenever the scale changes (Plate.Refit).
local _fits = {}   -- [region] = fit; a region is never freed
function Plate.Fit(region, fit)
    _fits[region] = fit
    fit(region)
end
function Plate.Refit()
    for region, fit in pairs(_fits) do fit(region) end
end
function Plate.Pixels(region, units) return PixelUtil.GetNearestPixelSize(units, region:GetEffectiveScale(), 1) end

-- A line across or down, `units` thick.
function Plate.Across(tex, units) Plate.Fit(tex, function() tex:SetHeight(Plate.Pixels(tex, units)) end) end
function Plate.Down(tex, units)   Plate.Fit(tex, function() tex:SetWidth(Plate.Pixels(tex, units)) end) end

-- `face` lies on `edge` and leaves `units` of it bare all round: that is the border.
function Plate.Ring(edge, face, units)
    Plate.Fit(face, function()
        local by = Plate.Pixels(edge, units)
        face:SetPoint("TOPLEFT", edge, "TOPLEFT", by, -by)
        face:SetPoint("BOTTOMRIGHT", edge, "BOTTOMRIGHT", -by, by)
    end)
end

-- The same border, where `face` is the one that stays put.
function Plate.Around(edge, face, units)
    Plate.Fit(edge, function()
        local by = Plate.Pixels(edge, units)
        edge:SetPoint("TOPLEFT", face, "TOPLEFT", -by, by)
        edge:SetPoint("BOTTOMRIGHT", face, "BOTTOMRIGHT", by, -by)
    end)
end

-- Four lines round `host`, over all that is drawn in it: for a card its own picture fills, which
-- would cover part of a border laid underneath.
function Plate.Outline(host)
    local function line(from, to, lay)
        local tex = host:CreateTexture(nil, "OVERLAY", nil, 7)
        tex:SetTexture("Interface\\Buttons\\WHITE8X8")
        tex:SetPoint(from)
        tex:SetPoint(to)
        lay(tex, 1)
        return tex
    end
    return { line("TOPLEFT", "TOPRIGHT", Plate.Across), line("BOTTOMLEFT", "BOTTOMRIGHT", Plate.Across),
             line("TOPLEFT", "BOTTOMLEFT", Plate.Down), line("TOPRIGHT", "BOTTOMRIGHT", Plate.Down) }
end

-- A line in a menu. Blizzard sizes a menu only after it is drawn, so it is asked what size that
-- will be; and once, as the menu's textures go back to Blizzard's pool when it closes.
function Plate.MenuPixels(units) return PixelUtil.GetNearestPixelSize(units, GetAppropriateTopLevelParent():GetScale(), 1) end

-- A frame drawn with Blizzard's backdrop and a 1-unit edge: the edge's eight pieces.
local function _fitBackdrop(frame)
    local by = Plate.Pixels(frame, 1)
    for _, corner in ipairs({ frame.TopLeftCorner, frame.TopRightCorner, frame.BottomLeftCorner, frame.BottomRightCorner }) do corner:SetSize(by, by) end
    frame.TopEdge:SetHeight(by)
    frame.BottomEdge:SetHeight(by)
    frame.LeftEdge:SetWidth(by)
    frame.RightEdge:SetWidth(by)
end
function Plate.Backdrop(frame, backdrop)
    if frame:HasBackdropInfo(backdrop) then return end   -- every repaint asks
    frame:SetBackdrop(backdrop)
    Plate.Fit(frame, _fitBackdrop)
end

local function _tint(tex, c, a) tex:SetVertexColor(c.r, c.g, c.b, a or 1) end

local function _buildPair(widget)
    local edge = widget:CreateTexture(nil, "BACKGROUND", nil, 1)
    local face = widget:CreateTexture(nil, "BACKGROUND", nil, 2)
    Plate.Rounded(edge)
    Plate.Rounded(face)
    return { edge = edge, face = face }
end

local function _insetFace(pair, by)
    if pair.by == by then return end
    pair.by = by
    Plate.Ring(pair.edge, pair.face, by)
end

local function _showNative(widget, on)
    for _, get in ipairs(STATES) do
        local tex = widget[get](widget)
        if tex then tex:SetAlpha(on and 1 or 0) end   -- exception(nullable): a hand-built button has only the states it was given
    end
end

-- The font's own shadow is black: right on Blizzard's dark art, a smudge on a pale face.
local function _keepShadow(widget, words) widget._wordShadow = { words:GetShadowColor() } end
local function _returnShadow(widget, words) words:SetShadowColor(unpack(widget._wordShadow)) end
local function _paintWords(words, c)
    words:SetTextColor(c.r, c.g, c.b, 1)
    words:SetShadowColor(0, 0, 0, 0)
end

local function _paintPair(pair, edge, width, face)
    pair.edge:Show()
    _tint(pair.edge, edge)
    _insetFace(pair, width)
    pair.face:Show()
    _tint(pair.face, face)
end
local function _hidePair(pair)
    pair.edge:Hide()
    pair.face:Hide()
end

-- ===== Buttons ===============================================================
local OVER, OUT, DOWN, UP = { over = true }, { over = false }, { down = true }, { down = false }

local function _follow(updates)
    return function(b) if b._plateOn then HDG.Theme:SetState(b, updates) end end
end

local function _build(button)
    local pair = _buildPair(button)
    pair.edge:SetAllPoints()
    pair.gloss = button:CreateTexture(nil, "BACKGROUND", nil, 3)
    pair.gloss:SetTexture("Interface\\Buttons\\WHITE8x8")
    pair.gloss:SetPoint("TOPLEFT", 3, -2)
    pair.gloss:SetPoint("BOTTOMRIGHT", button, "RIGHT", -3, 0)
    pair.gloss:SetGradient("VERTICAL", CreateColor(1, 1, 1, 0), CreateColor(1, 1, 1, GLOSS))
    button._plate = pair
    button:HookScript("OnEnter",     _follow(OVER))
    button:HookScript("OnLeave",     _follow(OUT))
    button:HookScript("OnMouseDown", _follow(DOWN))
    button:HookScript("OnMouseUp",   _follow(UP))
    button:HookScript("OnEnable",    _follow(UP))
    button:HookScript("OnDisable",   _follow(UP))
end

-- What a button shows now: its face (nil = none), its edge and how wide, its words.
local function _look(button, plate, state)
    if not button:IsEnabled() then return nil, plate.off.edge, 1, plate.off.text end
    if state.active then return plate.lit.face, plate.lit.edge, 1, plate.lit.text end
    local word = button._textTone and HDG.Theme:GetColor("semantic." .. button._textTone) or plate.text
    if state.down or state.open then return plate.press, plate.text, 1, word end
    if state.over then return plate.face, plate.text, 2, word end
    return plate.face, plate.edge, 1, word
end

-- A menu button's caret, and the badge that takes its place to count the menu's ticks.
local MENU_CARET = "housing-floor-arrow-down-default"
function Plate.SetCaret(tex)
    HDG.UI.WarnIfBadAtlas(MENU_CARET)
    tex:SetAtlas(MENU_CARET)
end
local function _tintCaret(button, word)
    button._caret:SetTexture(ART .. "hdg_caret")
    button._caret:SetTexCoord(0, 1, 0, 1)
    _tint(button._caret, word)
end
-- The count stands on the accent; the two colours swap on a lit light button, whose
-- face is the accent itself.
function Plate.PaintBadge(button, scheme, state)
    local fill, word = HDG.Theme:GetColor("semantic.accent"), HDG.Theme:GetColor("text.on_accent")
    if scheme.button.plate and state and state.active then fill, word = word, fill end
    _tint(button._badge, fill)
    button._count:SetTextColor(word.r, word.g, word.b, 1)
end

local function _clear(button)
    if not button._plateOn then return end
    button._plateOn = false
    _returnShadow(button, button:GetFontString())
    _hidePair(button._plate)
    button._plate.gloss:Hide()
    _showNative(button, true)
    if button._caret then   -- exception(optional): only a menu button has one
        Plate.SetCaret(button._caret)
        button._caret:SetVertexColor(1, 1, 1, 1)
    end
    if button._hoverTex then button._hoverTex:SetAlpha(1) end   -- exception(optional): RowButton's own
    Plate.Grey(button, button._greyed == true)
end

local function _start(button)
    if button._plateOn then return end
    button._plateOn = true
    if not button._plate then _build(button) end
    _keepShadow(button, button:GetFontString())
    _showNative(button, false)
    if button.SetBackdrop then button:SetBackdrop(nil) end       -- exception(optional): RowButton is drawn with one
    if button._hoverTex then button._hoverTex:SetAlpha(0) end    -- exception(optional): RowButton's own
    Plate.Grey(button, button._greyed == true)
end

-- Draws `button` for a light theme and says so; false on any other, which draws its own. An
-- icon button (an X, an arrow) has no words: its picture is the button in every theme.
function Plate.Paint(button, scheme, state)
    local plate = scheme.button.plate
    if not (plate and button:GetFontString()) then _clear(button); return false end
    _start(button)
    state = state or OUT   -- exception(optional): a button registered with no state has none until it is touched
    local pair, face, edge, width, word = button._plate, _look(button, plate, state)
    _paintPair(pair, edge, width, face or scheme.surface.panel)
    pair.gloss:SetShown(face ~= nil and not state.down and not state.open)
    _paintWords(button:GetFontString(), word)
    if button._caret then _tintCaret(button, word) end   -- exception(optional): only a menu button has one
    return true
end

-- A greyed button: the light themes draw one, the others fade the whole button.
function Plate.Grey(button, greyed)
    button._greyed = greyed
    button:SetAlpha(greyed and not button._plateOn and HDG.UI.DISABLED_ALPHA or 1)
end

-- ===== Blizzard's dropdown (WowStyle2DropdownTemplate) ========================
-- It repaints its art and its words itself on every change of state, so the light version
-- follows that call.
local MENU = { caret = 8, inset = 4 }

local function _artAlpha(dd, a)
    dd.Background:SetAlpha(a)
    dd.Arrow:SetAlpha(a)
end

local function _followMenu(dd)
    if not dd._plateOn then return end
    local scheme = HDG.Theme:GetScheme()
    local state = { open = dd:IsMenuOpen(), down = dd:IsDown(), over = dd:IsOver() }
    local face, edge, width, word = _look(dd, scheme.button.plate, state)
    _paintPair(dd._plate, edge, width, face or scheme.surface.panel)
    _paintWords(dd.Text, word)
    _tint(dd._plate.caret, word)
end

local function _buildMenu(dd)
    local pair = _buildPair(dd)
    pair.edge:SetAllPoints()
    pair.caret = dd:CreateTexture(nil, "OVERLAY")
    pair.caret:SetTexture(ART .. "hdg_caret")
    pair.caret:SetSize(MENU.caret, MENU.caret)
    pair.caret:SetPoint("RIGHT", -MENU.inset, 0)
    dd._plate = pair
    hooksecurefunc(dd, "OnButtonStateChanged", _followMenu)
end

local function _clearMenu(dd)
    if not dd._plateOn then return end
    dd._plateOn = false
    _hidePair(dd._plate)
    dd._plate.caret:Hide()
    _returnShadow(dd, dd.Text)
    _artAlpha(dd, 1)
    dd:OnButtonStateChanged()   -- its words take their own colour again
end

function Plate.PaintMenu(dd, scheme)
    if not scheme.button.plate then return _clearMenu(dd) end
    if not dd._plateOn then
        if not dd._plate then _buildMenu(dd) end
        dd._plateOn = true
        _keepShadow(dd, dd.Text)
        _artAlpha(dd, 0)
        dd._plate.caret:Show()
    end
    _followMenu(dd)
end

-- ===== Blizzard's scrolling text box (InputScrollFrameTemplate) ===============
local BOX_ART = { "TopLeftTex", "TopRightTex", "TopTex", "BottomLeftTex", "BottomRightTex", "BottomTex", "LeftTex", "RightTex", "MiddleTex" }
local BOX_OUT = 4   -- its border stands this far outside the box

local function _boxArtAlpha(box, a)
    for _, part in ipairs(BOX_ART) do box[part]:SetAlpha(a) end
end

local function _clearBox(box)
    if not box._plateOn then return end
    box._plateOn = false
    _hidePair(box._plate)
    _returnShadow(box, box.EditBox)
    _boxArtAlpha(box, 1)
end

local function _startBox(box)
    if box._plateOn then return end
    box._plateOn = true
    if not box._plate then
        box._plate = _buildPair(box)
        box._plate.edge:SetPoint("TOPLEFT", -BOX_OUT, BOX_OUT)
        box._plate.edge:SetPoint("BOTTOMRIGHT", BOX_OUT, -BOX_OUT)
    end
    _keepShadow(box, box.EditBox)
    _boxArtAlpha(box, 0)
end

-- `look` = { ground, word, edge }, what a light theme draws; the others keep Blizzard's art.
function Plate.PaintTextBox(box, scheme, look)
    if not scheme.button.plate then
        _clearBox(box)
        box.EditBox:SetTextColor(look.word.r, look.word.g, look.word.b, 1)
        return
    end
    _startBox(box)
    _paintPair(box._plate, look.edge, 1, look.ground)
    _paintWords(box.EditBox, look.word)
end

-- ===== Tick boxes ============================================================
local function _tickTexture(check, tex, c)
    local size = check:GetWidth() * TICK.share
    tex:ClearAllPoints()
    tex:SetPoint("CENTER")
    tex:SetSize(size, size)
    _tint(tex, c)
end

local function _nativeTick(check, tex)
    tex:ClearAllPoints()
    tex:SetAllPoints(check)
    tex:SetVertexColor(1, 1, 1, 1)
end

local function _clearTick(check)
    if not check._plateOn then return end
    check._plateOn = false
    _hidePair(check._plate)
    _showNative(check, true)
    check:SetCheckedTexture(TICK.native)
    check:SetDisabledCheckedTexture(TICK.nativeOff)
    _nativeTick(check, check:GetCheckedTexture())
    _nativeTick(check, check:GetDisabledCheckedTexture())
end

local function _startTick(check)
    if check._plateOn then return end
    check._plateOn = true
    if not check._plate then
        check._plate = _buildPair(check)
        check._plate.edge:SetPoint("CENTER")
        _insetFace(check._plate, 1)
        check:HookScript("OnEnter", _follow(OVER))
        check:HookScript("OnLeave", _follow(OUT))
        check:HookScript("OnEnable", _follow(OUT))
        check:HookScript("OnDisable", _follow(OUT))
    end
    _showNative(check, false)
    -- The tick is cut out of the ticked box, so the face under it draws the tick itself.
    check:SetCheckedTexture(ART .. "hdg_ticked")
    check:SetDisabledCheckedTexture(ART .. "hdg_ticked")
end

function Plate.PaintTick(check, scheme, state)
    local plate = scheme.button.plate
    if not plate then return _clearTick(check) end
    _startTick(check)
    local pair, size = check._plate, check:GetWidth() * TICK.share
    pair.edge:SetSize(size, size)
    pair.edge:Show()
    pair.face:Show()
    _tint(pair.edge, not check:IsEnabled() and plate.off.edge or state and state.over and plate.text or plate.edge)
    _tint(pair.face, plate.face)
    _tickTexture(check, check:GetCheckedTexture(), plate.lit.face)
    _tickTexture(check, check:GetDisabledCheckedTexture(), plate.off.text)
end
