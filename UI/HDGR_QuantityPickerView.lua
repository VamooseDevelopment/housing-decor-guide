-- HDGR_QuantityPickerView.lua -- how the buyer (UI/HDGR_QuantityPicker.lua) looks:
--   title bar | picture, name, price, what you own | the amount | the House Chest |
--   a line or two of words | Auto-close | Buy and Cancel over what you have.
-- As tall as Blizzard's vendor window (444) and as wide as the vendor sidebar, which it opens
-- over. Mockup: docs/mockups/hdg-vendor-side (owner, 2026-12-30).
HDG = HDG or {}
HDG.QuantityPickerView = HDG.QuantityPickerView or {}
local V = HDG.QuantityPickerView

local ESC_NAME = "HDGR_QuantityPickerFrame"   -- UISpecialFrames finds it as _G[name]
local FRAME_W, FRAME_H, EDGE = 352, 444, 4
local SIDE    = 14                            -- from the window's edge to what stands in it
local INNER_W = FRAME_W - 2 * SIDE
local TITLE_H = 28
local PIC_W, PIC_H, PIC_TOP, PIC_PAD = 118, 90, 40, 5
local WORDS_W  = INNER_W - PIC_W - 11
local LINE_TOP = 139                          -- the line over the amount
local STEP_W, STEP_H, STEP_GAP, FIELD_W, STEP_TOP = 46, 34, 6, 86, 148
local CHIP_H, CHIP_GAP, CHIP_TOP = 24, 6, 188
local CHEST_TOP, CHEST_H, CHEST_PAD, CHEST_BAR = 219, 89, 10, 8
local FOOT_H, TICK_H, BUTTON_H, CANCEL_W, BUTTON_GAP = 66, 22, 32, 78, 8
local WORDS_TOP = CHEST_TOP + CHEST_H         -- the words are centred between the chest and Auto-close
local WORDS_H   = FRAME_H - EDGE - FOOT_H - TICK_H - WORDS_TOP

local function _text(key) return HDG.Locale:Get(key) end
local function _words(parent, font, role, justify) return HDG.UI.RowText(parent, font, role, justify) end
local function QP() return HDG.QuantityPicker end

-- ===== Build ==================================================================

local function _shell()
    local f = HDG.UI:Frame(_G.UIParent)
    f:SetSize(FRAME_W, FRAME_H)
    f:SetFrameStrata("DIALOG")   -- over the vendor sidebar, which it may cover (owner, 2026-11-06)
    f:SetClampedToScreen(true)
    f:EnableMouse(true)          -- swallow clicks so the merchant behind doesn't get them
    -- Draggable for the session: it opens beside the vendor, and the thing you
    -- want to read can still be behind it. Unnamed, so the client never saves a
    -- dragged position over the beside-the-vendor anchor.
    f:SetMovable(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop",  f.StopMovingOrSizing)
    f:Hide()
    HDG.Theme:Register(f, "Canvas")   -- window-body backdrop, matches the main frame
    HDG.UI.AttachWindowFrameBorder(f)
    f:SetScript("OnHide", HDG.QuantityPicker._OnHide)
    -- ESC closes it, as Cancel does.
    _G[ESC_NAME] = f
    table.insert(_G.UISpecialFrames, ESC_NAME)
    return f
end

local function _titleBar(f)
    local bar = CreateFrame("Frame", nil, f)
    bar:SetPoint("TOPLEFT", EDGE, -EDGE)
    bar:SetPoint("TOPRIGHT", -EDGE, -EDGE)
    bar:SetHeight(TITLE_H)
    HDG.Theme:Register(bar, "PanelHeader")
    local title = _words(bar, "heading", "TextHeading", "LEFT")
    title:SetPoint("LEFT", 8, 0)
    title:SetText(_text("QTYPICKER_TITLE"))
    f._xButton = HDG.UI:CloseButton(bar, 22, 14)
    f._xButton:SetPoint("RIGHT", -8, 0)
    f._xButton:SetScript("OnClick", function() QP():_CloseByX() end)
end

local function _item(f)
    local box = CreateFrame("Frame", nil, f)
    box:SetSize(PIC_W, PIC_H)
    box:SetPoint("TOPLEFT", SIDE, -PIC_TOP)
    box:EnableMouse(true)
    HDG.UI.Plaque(box)
    box._pic = box:CreateTexture(nil, "ARTWORK")
    box._pic:SetPoint("CENTER")
    f._picBox = box
    local above
    for _, one in ipairs({ { "_nameFs", "heading", "TextHeading" }, { "_eachFs", "body", "Text" }, { "_ownFs", "body", "Text" }, { "_noteFs", "small", "Text" } }) do
        local fs = _words(f, one[2], one[3], "LEFT")
        fs:SetWidth(WORDS_W)
        if above then fs:SetPoint("TOPLEFT", above, "BOTTOMLEFT", 0, -5) else fs:SetPoint("TOPLEFT", box, "TOPRIGHT", 11, -2) end
        f[one[1]], above = fs, fs
    end
    f._nameFs:SetWordWrap(true)
    f._nameFs:SetMaxLines(2)
    local line = f:CreateTexture(nil, "ARTWORK")
    HDG.Plate.Across(line, 1)
    line:SetPoint("TOPLEFT", EDGE, -LINE_TOP)
    line:SetPoint("TOPRIGHT", -EDGE, -LINE_TOP)
    HDG.Theme:Register(line, "Divider")
end

local function _field(f)
    local field = HDG.UI:EditBox(f, { maxLetters = 3, justifyH = "CENTER" }, "title")
    HDG.Theme:Register(field, "EditBox")
    field:SetNumeric(true)
    field:SetSize(FIELD_W, STEP_H)
    -- As it is typed: clicking Buy does not take the cursor out of the field first.
    field:SetScript("OnTextChanged", function(self, isTyped)
        if isTyped then QP():_SetQty(tonumber(self:GetText()) or 0) end   -- exception(boundary): the field can be empty
    end)
    field:HookScript("OnEditFocusGained", function(self) self:HighlightText() end)   -- what is typed takes the place of what was there
    field:HookScript("OnEditFocusLost", function() QP():_FieldLeft() end)
    field:EnableMouseWheel(true)
    field:SetScript("OnMouseWheel", function(_, by) QP():_Step(by) end)
    f._field = field
    return field
end
-- -10 | -1 | the amount | +1 | +10
local function _amount(f)
    f._steps = {}
    local x = (FRAME_W - (4 * STEP_W + FIELD_W + 4 * STEP_GAP)) / 2
    for _, by in ipairs({ -10, -1, 0, 1, 10 }) do
        local part = by == 0 and _field(f) or HDG.UI:Button(f, (by > 0 and "+" or "") .. by, "subheading")
        if by ~= 0 then
            part:SetSize(STEP_W, STEP_H)
            part:SetScript("OnClick", function() QP():_Step(by) end)
            f._steps[by] = part
        end
        part:SetPoint("TOPLEFT", x, -STEP_TOP)
        x = x + part:GetWidth() + STEP_GAP
    end
end

-- A button that sets the amount to its number.
local function _chip(f, tip)
    local b = HDG.UI.SmallButton(f, "", function(self) QP():_SetQty(self._qty) end)
    b:SetHeight(CHIP_H)
    HDG.TooltipEngine:Attach(b, tip)
    return b
end
local function _chips(f)
    f._listChip = _chip(f, function(self)
        local list = HDG.Selectors:Call("shopping.activeListName", HDG.Store:GetState(), {})
        return { title = self:GetText(), body = _text("QTYPICKER_LIST_TIP"):format(list, self._qty, self._qty), anchor = "ANCHOR_TOP" }
    end)
    f._maxChip = _chip(f, function(self)
        return { title = self:GetText(), body = _text("QTYPICKER_MAX_TIP"):format(self._qty), anchor = "ANCHOR_TOP" }
    end)
end

-- One label/value row of the House Chest, `y` from its top.
local function _chestRow(box, y, font, nameRole)
    local name = _words(box, font, nameRole, "LEFT")
    name:SetPoint("TOPLEFT", CHEST_PAD, -y)
    local value = _words(box, "body", "Text", "RIGHT")
    value:SetPoint("TOPRIGHT", -CHEST_PAD, -y)
    return name, value
end
local BAR_W = INNER_W - 2 * CHEST_PAD
local function _chestBar(box, sublevel)
    local tex = box:CreateTexture(nil, "ARTWORK", nil, sublevel)
    tex:SetTexture("Interface\\Buttons\\WHITE8X8")
    tex:SetHeight(CHEST_BAR)
    tex:SetPoint("TOPLEFT", CHEST_PAD, -28)
    return tex
end
-- Two bars, one track: the one behind fills to the total AFTER the buy, the one in front to
-- what is owned NOW, so the stretch between them is this buy.
local function _chest(f)
    local box = CreateFrame("Frame", nil, f)
    box:SetSize(INNER_W, CHEST_H)
    box:SetPoint("TOPLEFT", SIDE, -CHEST_TOP)
    HDG.UI.Plaque(box)
    box._titleFs, box._freeFs = _chestRow(box, 8, "subheading", "TextHeading")
    box._after, box._now = _chestBar(box, 1), _chestBar(box, 2)
    local trough = _chestBar(box, 0)
    trough:SetWidth(BAR_W)
    HDG.UI.ToneTexture(trough, "surface.sunken")
    local owned, storage
    owned,   box._totalFs   = _chestRow(box, 43, "body", "Text")
    storage, box._storageFs = _chestRow(box, 63, "body", "Text")
    owned:SetText(_text("QTYPICKER_TOTAL_OWNED"))
    storage:SetText(_text("QTYPICKER_COUNTED"))
    f._chest = box
end

-- The words, and the vendor sidebar's busy dots under them while a run goes: a unit
-- takes about 3s to arrive and nothing else moves meanwhile (owner, 2026-11-06).
local function _status(f)
    local host = CreateFrame("Frame", nil, f)
    host:SetSize(INNER_W, WORDS_H)
    host:SetPoint("TOPLEFT", SIDE, -WORDS_TOP)
    f._linesFs = _words(host, "small", "Text", "CENTER")
    f._linesFs:SetWidth(INNER_W)
    f._linesFs:SetWordWrap(true)
    f._busy = HDG.UI:BusyDots(host)
    f._busy:SetSize(INNER_W, 12)
    f._busy:SetPoint("BOTTOM", 0, 5)
    f._words = host
    -- A setting, so it is remembered between vendors and sessions.
    local tick = HDG.UI:Checkbox(f, _text("QTYPICKER_AUTO_CLOSE"), "small", 20)
    tick:SetSize(INNER_W, TICK_H)
    tick:SetPoint("BOTTOMLEFT", SIDE - 2, EDGE + FOOT_H)
    tick:SetScript("OnClick", function() HDG.Config:Set("MERCHANT_QTY_PICKER_AUTO_CLOSE", tick:GetChecked()) end)
    HDG.TooltipEngine:Attach(tick, { recipe = "QtyPickerAutoClose" })
    f._autoClose = tick
end

local function _foot(f)
    local foot = CreateFrame("Frame", nil, f)
    foot:SetHeight(FOOT_H)
    foot:SetPoint("BOTTOMLEFT", EDGE, EDGE)
    foot:SetPoint("BOTTOMRIGHT", -EDGE, EDGE)
    local ground = foot:CreateTexture(nil, "BACKGROUND")
    ground:SetAllPoints()
    ground:SetTexture("Interface\\Buttons\\WHITE8X8")
    HDG.UI.ToneTexture(ground, "surface.panel_header")
    HDG.UI.RowLine(foot)
    local left, top = SIDE - EDGE, -8
    f._buy = HDG.UI.PrimaryButton(foot, "", "subheading", function() QP():_Buy() end)
    f._buy:SetSize(INNER_W - CANCEL_W - BUTTON_GAP, BUTTON_H)
    f._buy:SetPoint("TOPLEFT", left, top)
    f._cancel = HDG.UI:Button(foot, _G.CANCEL, "body")
    f._cancel:SetSize(CANCEL_W, BUTTON_H)
    f._cancel:SetPoint("TOPRIGHT", -left, top)
    f._close = HDG.UI.PrimaryButton(foot, _G.CLOSE, "subheading", function() QP():_Close() end)
    f._cancel:SetScript("OnClick", function() QP():_Close() end)
    f._run = HDG.UI.BuyRun(foot, "subheading", function() QP():_Stop() end)
    for _, whole in ipairs({ f._close, f._run }) do
        whole:SetSize(INNER_W, BUTTON_H)
        whole:SetPoint("TOPLEFT", left, top)
    end
    f._haveFs = _words(foot, "small", "Text", "CENTER")
    f._haveFs:SetPoint("BOTTOM", 0, 7)
end

function V.Build()
    local f = _shell()
    _titleBar(f)
    _item(f)
    _amount(f)
    _chips(f)
    _chest(f)
    _status(f)
    _foot(f)
    return f
end

-- ===== Paint ==================================================================

-- What stays while the dialog is on one decor.
function V.PaintItem(f, itemID, stock, src)
    f._nameFs:SetText(stock.name or "?")   -- exception(nullable): MerchantItemInfo.name is nilable while a slot streams in
    f._noteFs:SetText(src.noteKey and _text(src.noteKey) or "")
    f._autoClose:SetChecked(HDG.Store:GetState().account.config.merchantQtyPickerAutoClose)
    -- The defs are read live: attached again per decor and per place it is bought.
    HDG.TooltipEngine:Attach(f._xButton, { recipe = src.xRecipe })
    HDG.TooltipEngine:Attach(f._picBox, { itemID = itemID })
    local pic = f._picBox._pic
    HDG.StyleScene.PaintPiece(pic, itemID, PIC_W - 2 * PIC_PAD, PIC_H - 8)
    if pic:IsShown() then return end
    pic:SetTexture(stock.icon)   -- no picture of it: the item's own icon
    pic:SetTexCoord(0, 1, 0, 1)
    pic:SetSize(STEP_W, STEP_W)
    pic:Show()
end

function V.LeaveField(f) f._field:ClearFocus() end

local function _paintAmount(f, said)
    -- Written only when it says something else: writing over what is being typed moves the cursor.
    local shown = tonumber(f._field:GetText()) or 0   -- exception(boundary): the field can be empty
    if shown ~= said.shownQty or said.isDone then f._field:SetText(tostring(said.shownQty)) end
    f._field:SetEnabled(not said.isBuying)
    local most = HDG.Constants.QTYPICKER_MAX_QTY
    for by, button in pairs(f._steps) do
        HDG.UI.SetEnabledLook(button, not said.isBuying and (by < 0 and said.qty > 1 or by > 0 and said.qty < most))
    end
end

local function _paintChip(b, key, qty, said)
    b._qty = qty
    b:SetText(_text(key):format(qty))
    b:SetWidth(math.ceil(b:GetFontString():GetUnboundedStringWidth()) + HDG.UI.SMALL_BUTTON_PAD)
    HDG.UI.SetEnabledLook(b, not said.isBuying and qty > 0)
    HDG.Theme:SetState(b, { active = said.isPick and qty > 0 and qty == said.qty })
end
-- "Shopping list: 12" (only when the list wants it) and "Max: 91", centred together.
local function _paintChips(f, said)
    _paintChip(f._maxChip, "QTYPICKER_MAX_N", said.max, said)
    _paintChip(f._listChip, "QTYPICKER_LIST_N", said.listWant, said)
    f._listChip:SetShown(said.listWant > 0)
    local shown = said.listWant > 0 and { f._listChip, f._maxChip } or { f._maxChip }
    local wide = CHIP_GAP * (#shown - 1)
    for _, b in ipairs(shown) do wide = wide + b:GetWidth() end
    local x = (FRAME_W - wide) / 2
    for _, b in ipairs(shown) do
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", x, -CHIP_TOP)
        x = x + b:GetWidth() + CHIP_GAP
    end
end

local function _paintChest(box, chest)
    box:SetShown(chest ~= nil)
    if not chest then return end   -- exception(nullable): the chest is not known
    box._titleFs:SetText(chest.title)
    box._freeFs:SetText(chest.free)
    HDG.Theme:Register(box._freeFs, chest.isOver and "TextWarning" or "TextSuccess")
    for tex, look in pairs({ [box._after] = { chest.after, "text.heading" }, [box._now] = { chest.now, "semantic.accent" } }) do
        tex:SetWidth(math.max(1, BAR_W * math.min(1, look[1])))
        HDG.UI.ToneTexture(tex, chest.isOver and "semantic.warning" or look[2])
    end
    box._totalFs:SetText(chest.total)
    box._storageFs:SetText(chest.storage)
end

function V.PaintLines(f, lines, isWarning)
    f._linesFs:SetText(lines)
    HDG.Theme:Register(f._linesFs, isWarning and "TextWarning" or "Text")
end

-- The price is on the button; one too long for it is written smaller.
local function _paintFoot(f, said)
    f._buy:SetShown(said.isPick)
    f._cancel:SetShown(said.isPick)
    f._close:SetShown(said.isDone)
    f._run:SetShown(said.isBuying)
    f._haveFs:SetText(said.have)
    if said.isBuying then
        HDG.UI.PaintBuyRun(f._run, said.done, said.total)
        HDG.UI.SetEnabledLook(f._run._stopBtn, not said.isStopping)
    end
    f._buy:SetText(said.buyText)
    local fits = HDG.TextMeasure:Width("subheading", said.buyText) <= f._buy:GetWidth() - 12
    HDG.UI.applyFontRole(f._buy:GetFontString(), fits and "subheading" or "small")
    HDG.UI.SetEnabledLook(f._buy, said.canBuy)
end

function V.Paint(f, said)
    f._eachFs:SetText(said.each)
    f._ownFs:SetText(said.own)
    _paintAmount(f, said)
    _paintChips(f, said)
    _paintChest(f._chest, said.chest)
    V.PaintLines(f, said.lines, said.isWarning)
    f._linesFs:ClearAllPoints()
    f._linesFs:SetPoint("CENTER", f._words, "CENTER", 0, said.isBuying and 7 or 0)
    f._busy:SetShown(said.isBuying)
    _paintFoot(f, said)
end
