-- HDG.VendorSidebarController
-- ============================================================================
-- The vendor sidebar beside Blizzard's merchant window (layout:
-- UI/LayoutConfig/HDGR_LayoutConfig_VendorSidebar.lua; what it says:
-- UI/HDGR_Selectors_VendorSidebar.lua).
--
--   vendorSidebarInfo     the list, Buy All and what it takes, the other lists here
--   vendorSidebarItemRow  picture | name over its price, or what it still needs | Buy
-- Click handlers are module-level and read what the paint stamped (`_list`, `_ed`).

HDG = HDG or {}
HDG.VendorSidebarController = HDG.VendorSidebarController or {}
local VendorSidebarController = HDG.VendorSidebarController

local A    = HDG.Constants.ACTIONS
local SIDE = HDG.Constants.VENDOR_SIDE

local function _text(key) return HDG.Locale:Get(key) end
local function _dispatch(action, payload) HDG.Store:Dispatch({ type = action, payload = payload }) end

-- ===== The list, what it takes, the other lists ===============================
-- One part of each kind and place, stacked as merchant.sidebarInfo has them.

local function _activate(btn) _dispatch(A.SHOPPING_LIST_ACTIVATE, { id = btn._list.id }) end
-- The window opens on what it last showed, which can be the Wishlist: here it is the list.
local function _wholeList()
    local id = HDG.Store:GetState().account.activeShoppingListId
    if id then _dispatch(A.SHOPPING_LIST_ACTIVATE, { id = id }) end   -- exception(nullable): no list is active
    _dispatch(A.SHOPPING_WIDGET_TOGGLE)
end
local function _listTip(btn)
    return { title = btn._list.name, body = _text("SHOP_OTHER_LIST_TIP"):format(btn._list.name), anchor = "ANCHOR_TOP" }
end

local PARTS = {}

PARTS.head = {
    make = function(part)
        HDG.Theme:Register(part, "PanelHeaderMain")
        part._wholeBtn = HDG.UI:Button(part, _text("SHOP_WHOLE_LIST"), "button")
        part._wholeBtn:SetSize(math.ceil(part._wholeBtn:GetFontString():GetUnboundedStringWidth()) + 22, 24)
        part._wholeBtn:SetPoint("RIGHT", -SIDE.SIDES, 0)
        part._wholeBtn:SetScript("OnClick", _wholeList)
        HDG.TooltipEngine:Attach(part._wholeBtn, { recipe = "VendorSidebarWholeList" })
        part._nameFs  = HDG.UI.RowText(part, "subheading", "TextHeading", "LEFT")
        part._countFs = HDG.UI.RowText(part, "small", "Text", "LEFT")
        for fs, y in pairs({ [part._nameFs] = 9, [part._countFs] = -9 }) do
            fs:SetPoint("LEFT", SIDE.SIDES, y)
            fs:SetPoint("RIGHT", part._wholeBtn, "LEFT", -8, y)
            fs:SetWordWrap(false)
        end
    end,
    paint = function(part, info)
        part._nameFs:SetText(info.name)
        part._countFs:SetText(info.count)
    end,
}

PARTS.buy = {
    make = function(part)
        local buyAllOrStop = HDG.ControllerHelpers.Mechanics.BuyAllOrStop
        HDG.UI.RowLine(part)
        part._btn = HDG.UI.PrimaryButton(part, "", "subheading", buyAllOrStop)
        HDG.TooltipEngine:Attach(part._btn, { recipe = "BuyAll" })
        part._run = HDG.UI.BuyRun(part, "subheading", buyAllOrStop)
        for _, w in ipairs({ part._btn, part._run }) do
            w:SetPoint("BOTTOMLEFT", SIDE.SIDES, 0)
            w:SetSize(SIDE.WIDTH - 2 * SIDE.SIDES, SIDE.BUTTON)
        end
    end,
    paint = function(part, info)
        part._btn:SetShown(info.buying == nil)
        part._run:SetShown(info.buying ~= nil)
        if info.buying then return HDG.UI.PaintBuyRun(part._run, info.buying.done, info.buying.total) end
        part._btn:SetText(info.text)
        HDG.UI.SetEnabledLook(part._btn, info.canBuy)
    end,
}

-- The picture is one of a fixed size: written into the words it grows with the font.
local PAY_ICON = 14
PARTS.pay = {
    make = function(part)
        part._icon = part:CreateTexture(nil, "ARTWORK")
        part._icon:SetSize(PAY_ICON, PAY_ICON)
        part._icon:SetPoint("LEFT", SIDE.SIDES + 4, 0)
        part._amountFs = HDG.UI.RowText(part, "body", "Text", "LEFT")
        part._amountFs:SetPoint("LEFT", part._icon, "RIGHT", 6, 0)
        part._haveFs = HDG.UI.RowText(part, "small", "Text", "RIGHT")
        part._haveFs:SetPoint("RIGHT", -SIDE.SIDES - 4, 0)
        part:EnableMouse(true)
        HDG.TooltipEngine:Attach(part, function(self) return { title = self._info.name } end)
    end,
    paint = function(part, info)
        part._icon:SetShown(info.file ~= nil or info.atlas ~= nil)
        HDG.UI.PaintIcon(part._icon, info.atlas, info.file)
        part._amountFs:SetText(info.amount)
        part._haveFs:SetText(info.have)
        HDG.Theme:Register(part._haveFs, info.isShort and "TextWarning" or "Text")
    end,
}

local function _wordsPart(font, justify)
    return {
        make = function(part)
            part._fs = HDG.UI.RowText(part, font, "Text", justify)
            part._fs:SetPoint("LEFT", SIDE.SIDES, 0)
            part._fs:SetPoint("RIGHT", -SIDE.SIDES, 0)
            part._fs:SetWordWrap(true)
        end,
        paint = function(part, info) part._fs:SetText(info.text) end,
    }
end
PARTS.words = _wordsPart("small", "CENTER")
PARTS.said  = _wordsPart("body", "LEFT")

local function _makeChip(part)
    local b = HDG.UI.SmallButton(part, "", _activate)
    HDG.TooltipEngine:Attach(b, _listTip)
    return b
end
PARTS.lists = {
    make = function(part)
        HDG.UI.RowLine(part)
        part._fs = HDG.UI.RowText(part, "small", "Text", "LEFT")
        part._fs:SetPoint("TOPLEFT", SIDE.SIDES, -SIDE.CHIP_GAP - 5)
    end,
    paint = function(part, info)
        part._fs:SetText(info.label)
        HDG.UI.BeginPoolPass(part, "_chips")
        for i, chip in ipairs(info.chips) do
            local b = HDG.UI.AcquirePooled(part, "_chips", i, _makeChip)
            b._list = chip.list
            b:SetText(chip.text)
            b:SetWidth(chip.width)
            b:ClearAllPoints()
            b:SetPoint("TOPLEFT", chip.x, -SIDE.CHIP_GAP - chip.line * SIDE.CHIP_LINE)
            b:Show()
        end
        HDG.UI.EndPoolPass(part, "_chips")
    end,
}

PARTS.pick = {
    make = function(part)
        part._btn = HDG.UI.RowButton(part, "", SIDE.WIDTH - 2 * SIDE.SIDES, SIDE.PICK)
        part._btn:SetPoint("LEFT", SIDE.SIDES, 0)
        part._btn:SetScript("OnClick", _activate)
        HDG.TooltipEngine:Attach(part._btn, _listTip)
        part._hereFs = HDG.UI.RowText(part._btn, "body", "TextSuccess", "RIGHT")
        part._hereFs:SetPoint("RIGHT", -10, 0)
        local name = part._btn:GetFontString()   -- the button's own words, so they take its colour
        HDG.UI.applyFontRole(name, "body")
        name:ClearAllPoints()
        name:SetPoint("LEFT", 10, 0)
        name:SetPoint("RIGHT", part._hereFs, "LEFT", -8, 0)
        name:SetJustifyH("LEFT")
    end,
    paint = function(part, info)
        part._btn._list = info.list
        part._btn:SetText(info.list.name)
        part._hereFs:SetText(_text("VSIDE_HERE"):format(info.list.here))
    end,
}

local function _makePart(kind)
    return function(widget)
        local part = CreateFrame("Frame", nil, widget)
        PARTS[kind].make(part)
        return part
    end
end
local function _pushInfo(widget, values)
    local info = values.info
    if info == nil then return end   -- exception(optional): a push that is not of the info
    HDG.UI.BeginPoolPass(widget, "_parts")
    local y = 0
    for i, one in ipairs(info.parts) do
        local part = HDG.UI.AcquirePooled(widget, "_parts", one.kind .. i, _makePart(one.kind))
        y = y + (one.top or 0)   -- exception(optional): most parts follow on
        part._info = one
        part:ClearAllPoints()
        part:SetPoint("TOPLEFT", 0, -y)
        part:SetSize(SIDE.WIDTH, one.height)
        PARTS[one.kind].paint(part, one)
        part:Show()
        y = y + one.height
    end
    HDG.UI.EndPoolPass(widget, "_parts")
    widget._intrinsicHeight = info.height
end

HDG.WidgetTypes:Register("vendorSidebarInfo", {
    build = function(parent) return CreateFrame("Frame", nil, parent) end,
    dispatch = { fields = { "info" }, push = _pushInfo },
    skin = "Bare",
    requiresFont = function() return false end,
    specFields = {},
})

-- ===== An item ================================================================

local WELL_W, WELL_H, BUY_X = 44, 41, 9
local NAME_LEFT = 8 + WELL_W + 8

local function _openBuyer(row)
    if row._ed.buyable then HDG.QuantityPicker:Open(row._ed.itemID) end
end
local function _itemTip(row)
    local ed = row._ed
    if ed.buyable then return { itemID = ed.itemID, body = _text("VSIDE_ITEM_CLICK") } end
    return { itemID = ed.itemID, body = ed.need .. "\n" .. _text("VSIDE_ITEM_LOCKED_TIP") }
end
local function _washWhilePointedAt(row) row._wash:SetShown(row:IsMouseOver()) end

local function _layoutItem(row)
    HDG.UI.RowLine(row)
    HDG.UI.RowWash(row)
    row._well, row._pic = HDG.UI.PictureWell(row, WELL_W, WELL_H)
    row._well:SetPoint("LEFT", 8, 0)
    row._buyBtn = HDG.UI.SmallButton(row, _text("VSIDE_BUY"), function() _openBuyer(row) end)
    row._buyBtn:SetHeight(24)
    row._buyBtn:SetPoint("RIGHT", -BUY_X, 0)
    row._buyBtn:HookScript("OnLeave", function() _washWhilePointedAt(row) end)
    row._nameFs = HDG.UI.RowText(row, "body", "Text", "LEFT")
    row._subFs  = HDG.UI.RowText(row, "small", "Text", "LEFT")
    HDG.TooltipEngine:Attach(row, _itemTip)
    row:HookScript("OnEnter", function(self) self._wash:Show() end)
    row:HookScript("OnLeave", _washWhilePointedAt)
end
local function _configureItem(row, ed)
    if not row._well then _layoutItem(row) end
    row._ed = ed
    HDG.StyleScene.PaintPiece(row._pic, ed.itemID, WELL_W - 6, WELL_H - 5)
    row._buyBtn:SetShown(ed.buyable)
    local right = ed.buyable and BUY_X + row._buyBtn:GetWidth() + 8 or BUY_X
    for fs, y in pairs({ [row._nameFs] = 9, [row._subFs] = -9 }) do
        fs:ClearAllPoints()
        fs:SetPoint("LEFT", NAME_LEFT, y)
        fs:SetPoint("RIGHT", -right, y)
        fs:SetWordWrap(false)
    end
    row._nameFs:SetText(ed.name)
    row._subFs:SetText(ed.sub)
    HDG.Theme:Register(row._subFs, ed.buyable and "Text" or "TextWarning")
    row:SetScript("OnClick", _openBuyer)
    _washWhilePointedAt(row)
end

HDG.Rows:Register("vendorSidebarItemRow", {
    font    = "body",
    height  = SIDE.ITEM,
    factory = function() return { Configure = _configureItem, Reset = function(row) row:SetScript("OnClick", nil) end } end,
    -- An item can sit on a list twice, under two vendors: npcID keeps them apart.
    key     = function(ed) return "vsi:" .. ed.itemID .. ":" .. tostring(ed.npcID) end,
})

-- ===== Controller lifecycle ==================================================

function VendorSidebarController:Wire(rootFrame)
    -- The window registry enables the mouse only on movable windows; without it a
    -- click on the sidebar's gaps falls through to the world behind it.
    rootFrame:EnableMouse(true)

    HDG.UI.OnClick(rootFrame, "vendorSidebarHeaderPanel.settings", function()
        HDG.SettingsPanel.OpenToSection("vendors")
    end)
    HDG.UI.OnClick(rootFrame, "vendorSidebarHeaderPanel.close", function() _dispatch(A.MERCHANT_SIDEBAR_DISMISS) end)
end

function VendorSidebarController:Refresh(_rootFrame, _ctx)
    -- Bindings and the row factory paint everything.
end

HDG.Controllers:Register("vendorSidebar", VendorSidebarController)
