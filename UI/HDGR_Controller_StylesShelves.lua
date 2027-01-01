-- HDGR_Controller_StylesShelves.lua
-- ============================================================================
-- Styles > Browse, drawn: headings with their buttons, lines of cards, and the words that
-- stand in for an empty shelf. What is on them is styles.browse.rows
-- (HDGR_Selectors_StylesBrowse.lua); the rooms on the cards are HDGR_StyleScene.lua.

HDG = HDG or {}
local C       = HDG.Constants
local S       = C.STYLE_SHELVES
local Scene   = HDG.StyleScene
local Dialogs = HDG.StyleDialogs

local function _dispatch(name, payload) HDG.ControllerHelpers.Mechanics.DispatchNamed(name, payload) end
local function _text(key) return HDG.Locale:Get(key) end

-- ===== What the buttons do ===================================================
-- By the `act` of the button in styles.browse.rows; each gets the button and its row.

local ACTS = {
    showMine       = function() _dispatch("STYLES_LANDING_SET_FILTER", { filter = "mine" }) end,
    newStyle       = Dialogs.NewStyle,
    newSmartSet    = function() _dispatch("STYLES_SET_VIEW", { view = "smartset" }) end,
    import         = function() _dispatch("STYLES_OPEN_IMPORT") end,
    snapshot       = Dialogs.SaveSnapshot,
    newCategory    = Dialogs.NewCategory,
    addStyles      = function(btn, ed) Dialogs.AddStyles(btn, ed.categoryID, ed.text) end,
    renameCategory = function(_, ed) Dialogs.RenameCategory(ed.categoryID, ed.text) end,
    deleteCategory = function(_, ed) Dialogs.DeleteCategory(ed.categoryID, ed.text, ed.count) end,
    clearSearch    = function() _dispatch("STYLES_LANDING_SET_SEARCH", { text = "" }) end,
}

-- ===== A row's buttons =======================================================

local BUTTON_H, BUTTON_GAP = 21, 6

local function _onButtonClick(self) ACTS[self._spec.act](self, self._rowEd) end
local function _buttonTip(self) return self._spec.tooltip and HDG.TooltipRecipes[self._spec.tooltip] end   -- exception(optional): most say it all on their face

local function _fitButton(btn, text)
    btn:SetText(text)
    btn:SetWidth(math.ceil(btn:GetFontString():GetUnboundedStringWidth()) + 20)
end
local function _makeButton(parent, onClick)
    local btn = HDG.UI.RowButton(parent, "", 60, BUTTON_H)
    HDG.UI.applyFontRole(btn:GetFontString(), "small")
    btn:SetScript("OnClick", onClick)
    return btn
end

local function _rowButton(row, i)
    local btn = row._btns[i]
    if not btn then
        btn = _makeButton(row, _onButtonClick)
        btn:SetFrameLevel(row:GetFrameLevel() + 4)   -- over the box of an empty shelf
        HDG.TooltipEngine:Attach(btn, _buttonTip)
        row._btns[i] = btn
    end
    return btn
end

-- Right to left from the row's edge, the last of them outermost.
local function _paintButtons(row, ed)
    local specs, right = ed.buttons or {}, -(S.PAD + (ed.kind == "empty" and 8 or 0))   -- exception(optional): a line of cards has none
    for i = #specs, 1, -1 do
        local btn = _rowButton(row, i)
        btn._spec, btn._rowEd = specs[i], ed
        _fitButton(btn, specs[i].text)
        btn:ClearAllPoints()
        btn:SetPoint("RIGHT", row, "RIGHT", right, ed.kind == "empty" and S.GAP / 2 or 0)
        btn:Show()
        right = right - btn:GetWidth() - BUTTON_GAP
    end
    for i = #specs + 1, #row._btns do row._btns[i]:Hide() end
end

-- ===== A card: its parts =====================================================

local NAME_FONT = { small = "body", room = "subheading", day = "title" }
local CAPTION   = { small = S.CAPTION, room = S.CAPTION, day = S.DAY_CAPTION }

local function _solid(card, layer, sublevel, token)
    local tex = card:CreateTexture(nil, layer, nil, sublevel)
    tex:SetTexture("Interface\\Buttons\\WHITE8X8")
    HDG.UI.ToneTexture(tex, token)
    return tex
end

local function _toneEdge(card, token)
    for _, line in ipairs(card._edge) do HDG.UI.ToneTexture(line, token) end
end

local function _buildGround(card)
    card._ground = _solid(card, "BACKGROUND", -7, "surface.sunken")
    card._ground:SetAllPoints()
    card._edge = HDG.Plate.Outline(card)
    _toneEdge(card, "border.default")
    card._room = Scene.Build(card)
    card._niche = card:CreateTexture(nil, "BACKGROUND", nil, -6)
    card._niche:SetPoint("CENTER", card, "TOP", 0, -S.PICTURE / 2)
    card._pics = {}
    for i = 1, S.PICTURES do card._pics[i] = card:CreateTexture(nil, "ARTWORK") end
    local shine = card:CreateTexture(nil, "HIGHLIGHT")
    shine:SetAllPoints(card._ground)
    shine:SetColorTexture(1, 1, 1, 0.05)
    shine:SetBlendMode("ADD")
end

local function _buildCaption(card)
    card._cap = _solid(card, "BORDER", 0, "surface.sunken")
    card._cap:SetPoint("BOTTOMLEFT", card._ground)
    card._cap:SetPoint("BOTTOMRIGHT", card._ground)
    card._nameFs = HDG.UI.RowText(card, "body", "TextHeading", "LEFT")
    card._nameFs:SetWordWrap(false)
    card._lineFs = HDG.UI.RowText(card, "small", "Text", "LEFT")
    card._lineFs:SetWordWrap(false)
    card._descFs = HDG.UI.RowText(card, "small", "Text", "LEFT")
    card._descFs:SetPoint("TOPLEFT", card._cap, "TOPLEFT", 11, -35)
    card._descFs:SetPoint("RIGHT", card._cap, "RIGHT", -11, 0)
    card._descFs:SetMaxLines(4)
    card._share = _solid(card, "ARTWORK", 1, "semantic.success")
    card._share:SetPoint("BOTTOMLEFT", 1, 1)
    card._share:SetHeight(3)
    card._blankFs = HDG.UI.RowText(card, "small", "TextOnPicture", "CENTER")
    card._blankFs:SetPoint("CENTER", card, "TOP", 0, -S.PICTURE / 2)
    card._blankFs:SetText(_text("STY_NOTHING_YET"))
end

-- "Today's room", on a tab at the card's left edge.
local function _buildFlag(card)
    card._flagEdge = _solid(card, "ARTWORK", 2, "semantic.accent")
    card._flag = _solid(card, "ARTWORK", 3, "surface.sunken")
    card._flagFs = HDG.UI.RowText(card, "body", "TextHeading", "LEFT")
    card._flagFs:SetPoint("TOPLEFT", 14, -20)
    card._flagFs:SetText(_text("STY_TODAYS_ROOM"))
    card._flag:SetPoint("TOPLEFT", card._flagFs, "TOPLEFT", -13, 6)
    card._flag:SetPoint("BOTTOMRIGHT", card._flagFs, "BOTTOMRIGHT", 11, -6)
    HDG.Plate.Fit(card._flagEdge, function(edge)   -- three sides: the card's own edge is the fourth
        local by = HDG.Plate.Pixels(edge, 1)
        edge:SetPoint("TOPLEFT", card._flag, "TOPLEFT", 0, by)
        edge:SetPoint("BOTTOMRIGHT", card._flag, "BOTTOMRIGHT", by, -by)
    end)
end

-- Where to start another: two buttons, each with what it makes while there is room to say it.
local STARTS = { { act = "newStyle", text = "STY_NEW_STYLE", why = "STY_NONE_STYLE" },
                 { act = "newSmartSet", text = "STY_NEW_SMARTSET", why = "STY_NONE_SMARTSET" } }
local function _onStartClick(self) ACTS[self._act](self) end
local function _buildStarts(card)
    card._starts = {}
    for i, start in ipairs(STARTS) do
        local btn = _makeButton(card, _onStartClick)
        btn._act = start.act
        btn:SetHeight(26)
        _fitButton(btn, _text(start.text))
        btn._whyFs = HDG.UI.RowText(card, "body", "Text", "LEFT")
        btn._whyFs:SetPoint("TOPLEFT", btn, "BOTTOMLEFT", 0, -8)
        btn._whyFs:SetText(_text(start.why))
        card._starts[i] = btn
    end
end

-- ===== A card: clicks and hover ==============================================

local function _onCardClick(self)
    local ed = self._ed
    if ed.kind == "new" then return end
    _dispatch("STYLES_SELECT_COLLECTION", { collectionID = ed.id, group = ed.group, find = ed.find })
end
local function _onCardEnter(self) if self._ed.kind == "card" then _toneEdge(self, "semantic.accent") end end
local function _onCardLeave(self) _toneEdge(self, "border.default") end
-- What a shipped set is about. Today's room says it on the card.
local function _cardTip(self)
    local ed = self._ed
    if not ed or ed.shape == "day" or not ed.description or ed.description == "" then return nil end   -- exception(nullable): few of the player's own have a description
    return { title = ed.name, body = ed.description, anchor = "ANCHOR_RIGHT" }
end

local function _buildCard(row)
    local card = CreateFrame("Button", nil, row)
    _buildGround(card)
    _buildCaption(card)
    _buildFlag(card)
    _buildStarts(card)
    card:RegisterForClicks("LeftButtonUp")
    card:SetScript("OnClick", _onCardClick)
    card:SetScript("OnEnter", _onCardEnter)
    card:SetScript("OnLeave", _onCardLeave)
    HDG.TooltipEngine:Attach(card, _cardTip)
    return card
end

-- ===== A card: paint =========================================================

-- One picture in the middle, or up to four in the corners.
local function _paintPics(card, pieces, width)
    local four = #pieces > 1
    local boxW, boxH = four and width / 2 - 12 or width - 28, four and 45 or 84
    for i, tex in ipairs(card._pics) do
        if pieces[i] then
            Scene.PaintPiece(tex, pieces[i], boxW, boxH)
            local x = four and (i % 2 == 1 and -width / 4 or width / 4) or 0
            local y = four and (i <= 2 and 26 or 75) or S.PICTURE / 2
            tex:ClearAllPoints()
            tex:SetPoint("CENTER", card, "TOP", x, -y)
        else
            tex:Hide()
        end
    end
end

local function _paintGround(card, ed, width, height)
    local isSmall = ed.shape == "small"
    card._niche:SetShown(isSmall)
    card._blankFs:SetShown(isSmall and #ed.pieces == 0)
    if isSmall then
        Scene.Hide(card._room)
        Scene.PaintNiche(card._niche, width - 2, S.PICTURE - 2)
        return _paintPics(card, ed.pieces, width)
    end
    for _, tex in ipairs(card._pics) do tex:Hide() end
    Scene.Paint(card._room, Scene.LAYOUTS[ed.shape], ed.color, ed.pieces, width, height, 1)
end

-- Today's room has the count beside its name; every other card has it underneath.
local function _placeCaption(card, isDay)
    local pad = isDay and 11 or 8
    card._lineFs:ClearAllPoints()
    card._nameFs:ClearAllPoints()
    card._nameFs:SetPoint("TOPLEFT", card._cap, "TOPLEFT", pad, isDay and -8 or -5)
    if isDay then
        card._lineFs:SetPoint("TOPRIGHT", card._cap, "TOPRIGHT", -pad, -13)
        card._nameFs:SetPoint("RIGHT", card._lineFs, "LEFT", -8, 0)
    else
        card._nameFs:SetPoint("RIGHT", card._cap, "RIGHT", -pad, 0)
        card._lineFs:SetPoint("TOPLEFT", card._nameFs, "BOTTOMLEFT", 0, -3)
        card._lineFs:SetPoint("RIGHT", card._cap, "RIGHT", -pad, 0)
    end
end

local function _paintCaption(card, ed, width)
    local isDay = ed.shape == "day"
    card._cap:SetHeight(CAPTION[ed.shape])
    HDG.UI.applyFontRole(card._nameFs, NAME_FONT[ed.shape])
    _placeCaption(card, isDay)
    card._nameFs:SetText(ed.name)
    HDG.Theme:Register(card._lineFs, ed.isDone and "TextSuccess" or "Text")
    card._lineFs:SetText(ed.line)
    card._descFs:SetText(isDay and ed.description or "")
    card._share:SetShown(ed.share ~= nil and ed.share > 0)
    if ed.share and ed.share > 0 then card._share:SetWidth((width - 2) * ed.share) end   -- exception(nullable): a list or a snapshot is not there to be completed
end

local CARD_PARTS = { "_cap", "_nameFs", "_lineFs", "_descFs", "_share", "_niche", "_blankFs" }
local FLAG_PARTS = { "_flag", "_flagEdge", "_flagFs" }
local function _show(card, parts, shown) for _, part in ipairs(parts) do card[part]:SetShown(shown) end end

-- Side by side with their words while the tile is wide, one over the other when it isn't.
local function _paintStarts(card, ed, width, height)
    local isWide = ed.colSpan > 2
    for i, btn in ipairs(card._starts) do
        btn:ClearAllPoints()
        if isWide then
            btn:SetPoint("TOPLEFT", card, "TOPLEFT", 20 + (i - 1) * (width - 20) / 2, -34)
            btn._whyFs:SetWidth((width - 20) / 2 - 26)
        else
            btn:SetPoint("CENTER", card, "TOP", 0, -height / 2 + (i == 1 and 17 or -17))
        end
        btn:Show()
        btn._whyFs:SetShown(isWide)
    end
end
local function _hideStarts(card)
    for _, btn in ipairs(card._starts) do
        btn:Hide()
        btn._whyFs:Hide()
    end
end

local function _paintNew(card, ed, width, height)
    _show(card, CARD_PARTS, false)
    _show(card, FLAG_PARTS, false)
    Scene.Hide(card._room)
    for _, tex in ipairs(card._pics) do tex:Hide() end
    _paintStarts(card, ed, width, height)
end
local function _paintCard(card, ed, width, height)
    card._ed = ed
    _toneEdge(card, "border.default")
    if ed.kind == "new" then return _paintNew(card, ed, width, height) end
    _hideStarts(card)
    _show(card, CARD_PARTS, true)
    _show(card, FLAG_PARTS, ed.shape == "day")
    _paintGround(card, ed, width, height)
    _paintCaption(card, ed, width)
end

-- ===== A line of cards =======================================================

local function _placeCards(row)
    local ed = row._ed
    row._laidWidth = row:GetWidth()
    local cell = math.floor((row._laidWidth - 2 * S.PAD - (ed.across - 1) * S.GAP) / ed.across)
    if cell <= 0 then return end   -- exception(boundary): frame geometry is 0 before the first layout
    for i, cardEd in ipairs(ed.cells) do
        local card = row._cards[i] or _buildCard(row)
        row._cards[i] = card
        local colSpan, rowSpan = cardEd.colSpan or 1, cardEd.rowSpan or 1   -- exception(optional): only today's room and the new tile span
        local width  = colSpan * cell + (colSpan - 1) * S.GAP
        local height = rowSpan * ed.cellHeight + (rowSpan - 1) * S.GAP
        card:ClearAllPoints()
        card:SetPoint("TOPLEFT", S.PAD + (cardEd.col - 1) * (cell + S.GAP), -((cardEd.row or 1) - 1) * (ed.cellHeight + S.GAP))   -- exception(optional): one line unless today's room is in it
        card:SetSize(width, height)
        _paintCard(card, cardEd, width, height)
        card:Show()
    end
end

-- ===== The row ===============================================================

local function _onRowResized(row, width)
    if row._ed and row._ed.kind == "shelf" and width ~= row._laidWidth then _placeCards(row) end   -- exception(nullable): a pooled row holds nothing between uses
end

local function _layoutRow(row)
    row._btns, row._cards = {}, {}
    row._headFs = HDG.UI.RowText(row, "heading", "TextHeading", "LEFT")
    row._headFs:SetPoint("LEFT", S.PAD, 0)
    row._subFs = HDG.UI.RowText(row, "subheading", "TextHeading", "LEFT")
    row._subFs:SetPoint("LEFT", S.PAD, 0)
    row._box = CreateFrame("Frame", nil, row, "BackdropTemplate")
    row._box:SetPoint("TOPLEFT", S.PAD, 0)
    row._box:SetPoint("BOTTOMRIGHT", -S.PAD, S.GAP)
    HDG.Theme:Register(row._box, "Sunken")
    row._wordsFs = HDG.UI.RowText(row._box, "body", "Text", "LEFT")
    row._wordsFs:SetPoint("LEFT", 12, 0)
    row:SetScript("OnSizeChanged", _onRowResized)
end

local function _configureRow(row, ed)
    -- No row chrome (UI:RowFirstPaint): the cards take the mouse, so the line itself has no wash.
    if not row._cards then _layoutRow(row) end   -- exception(nullable): built the first time the pooled row is used
    row._ed = ed
    row:SetHeight(ed.height)
    local isHeading = ed.kind == "heading"
    row._headFs:SetText(isHeading and not ed.isCategory and ed.text or "")
    row._subFs:SetText(isHeading and ed.isCategory and ed.text or "")
    row._box:SetShown(ed.kind == "empty")
    row._wordsFs:SetText(ed.kind == "empty" and ed.text or "")
    _paintButtons(row, ed)
    for _, card in ipairs(row._cards) do card:Hide() end
    if ed.kind == "shelf" then _placeCards(row) end
end

HDG.Rows:Register("styleShelfRow", {
    font    = "heading",
    height  = function(_index, ed) return ed.height end,
    factory = function() return { Configure = _configureRow, Reset = function(row) row._ed = nil end } end,
    key     = function(ed) return ed.key end,
})

-- ===== Wiring ================================================================

local StylesBrowseController = {}
HDG.StylesBrowseController = StylesBrowseController

function StylesBrowseController:Wire(rootFrame)
    local onClick = HDG.UI.OnClick
    for _, tab in ipairs(C.STYLE_TABS) do
        onClick(rootFrame, "stylesBrowsePanel.tab_" .. tab, function() _dispatch("STYLES_LANDING_SET_FILTER", { filter = tab }) end)
    end
    HDG.UI.WireTextChanged(HDG.UI.W(rootFrame, "stylesBrowsePanel.search"), function(text)
        _dispatch("STYLES_LANDING_SET_SEARCH", { text = text })
    end)
    onClick(rootFrame, "stylesBrowsePanel.saveSnapshot", Dialogs.SaveSnapshot)
    onClick(rootFrame, "stylesBrowsePanel.openImport", ACTS.import)
    onClick(rootFrame, "stylesBrowsePanel.openExport", function() _dispatch("STYLES_OPEN_EXPORT") end)
end

function StylesBrowseController:Refresh() end   -- the bindings push everything

HDG.Controllers:Register("stylesBrowse", StylesBrowseController)
