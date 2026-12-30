-- HDG.ShoppingRows
-- ============================================================================
-- What the Shopping List window draws: the boxes of its trip, row by row, the card a decor
-- shows when pointed at, and the foot's payments. The rows are shopping.tripRows'
-- (UI/HDGR_Selectors_ShoppingTrip.lua); the window's own buttons are HDGR_Controller_Shopping.lua's.
-- A row builds each kind's parts once, on a frame of their own, and shows the kind it is given.
-- Click and tooltip handlers are module-level and read what the paint stamped (`_ed`, `_item`).

HDG = HDG or {}
HDG.ShoppingRows = HDG.ShoppingRows or {}
local SR = HDG.ShoppingRows
local C  = HDG.Constants
local A  = C.ACTIONS
local T  = C.SHOP_TRIP
local CH = HDG.ControllerHelpers

local CARET       = "Interface\\AddOns\\HousingDecorGuide\\textures\\hdg_caret"
local CHECK_ATLAS = "common-icon-checkmark"

local function _text(key) return HDG.Locale:Get(key) end
local function _dispatch(action, payload) HDG.Store:Dispatch({ type = action, payload = payload }) end

-- ===== What a click does ======================================================

local function _open(item)
    if item.opens == "recipe" then CH.Mechanics.JumpToRecipe(item.itemID)
    elseif item.opens == "decor" then CH.Mechanics.JumpToDecor(item.itemID) end
end
local function _adjust(item, delta)
    -- A step, not a total: quick clicks add up against the list as it is now. At 0 the item goes.
    _dispatch(A.SHOPPING_ITEM_ADJUST_QTY, { itemID = item.itemID, npcID = item.npcID, delta = delta })
end
local function _remove(item)
    if item.saved then return CH.Mechanics.SetOnWishlist({ item.itemID }, false) end
    _dispatch(A.SHOPPING_ITEM_REMOVE, { itemID = item.itemID, npcID = item.npcID })
end
local function _vendorOf(npcID)
    return npcID and HDG.StaticData.VendorAugment:Get(npcID)   -- exception(nullable): one HDG has no record of
end
local function _showVendor(npcID)
    local v = _vendorOf(npcID)
    if not v then return HDG.Waypoints:PrintResult(false, "no_map") end   -- exception(nullable): as above
    HDG.Waypoints:ShowOnMap(v.mapID, v.x, v.y, v.name)
end
local function _waypointTo(npcID)
    local v = _vendorOf(npcID)
    HDG.Waypoints:Set(v.mapID, v.x, v.y, v.name)
end

-- Everything in the Crafting / Auction House box, as the shown list has it.
local function _craftItems()
    return HDG.Selectors:Call("shopping.trip", HDG.Store:GetState(), {}).craft
end
local function _toAuctionator(items)
    local list = {}
    for i, item in ipairs(items) do list[i] = { id = item.itemID, qty = item.qty } end
    local n, present = HDG.UI.SendReagentsToAuctionator("HDG Auction House", list)
    if not present then HDG.Log:Warn("shopping", "Auctionator not installed")
    elseif n > 0 then HDG.Log:Info("shopping", "Sent " .. n .. " item" .. (n > 1 and "s" or "") .. " to Auctionator") end
end
local function _sendAllToAuctionator() _toAuctionator(_craftItems()) end
local function _queueAll()
    local n = 0
    for _, item in ipairs(_craftItems()) do
        if HDG.StaticData.Recipes:Get(item.itemID) then
            HDG.UI.QueueRecipe(item.itemID, item.itemID, nil, { qty = item.qty, silent = true })
            n = n + 1
        end
    end
    if n > 0 then HDG.Log:Info("queue", "Added " .. n .. " recipe" .. (n > 1 and "s" or "") .. " to the craft queue")
    else HDG.Log:Warn("shopping", "No craftable items to queue") end
end

local function _askQuantity(item)
    _G.StaticPopup_Show("HDGR_SHOPPING_SET_QTY", nil, nil, {
        listID = HDG.Store:GetState().account.activeShoppingListId, itemID = item.itemID, npcID = item.npcID,
    })
end
function SR.MenuItems(item)
    local out = { { isTitle = true, text = HDG.UI.ItemName(item.itemID) } }
    if item.saved then
        out[2] = { text = _text("WISHLIST_REMOVE"), callback = function() _remove(item) end }
    else
        out[2] = { text = _text("SHOP_SET_QTY"), callback = function() _askQuantity(item) end }
        out[3] = { text = _text("SHOP_REMOVE"),  callback = function() _remove(item) end }
    end
    if item.vendorID then   -- exception(nullable): crafted, dropped or earned
        out[#out + 1] = { text = _text("SHOP_VENDOR_ON_MAP"), callback = function() _showVendor(item.vendorID) end }
    end
    if item.isCraft then
        out[#out + 1] = { text = _text("SHOP_SEARCH_AUCTIONATOR"), callback = function() _toAuctionator({ item }) end }
    end
    return out
end

-- Shift-click links the item, which lands in the Auction House's search box when that is
-- open: the Warehouse and Recipes materials gesture (owner, 2026-09-07).
local function _onItemLeft(self)
    local item = self._item
    if IsShiftKeyDown() then return HDG.UI.LinkMaterial(item.itemID, HDG.UI.ItemName(item.itemID)) end
    _open(item)
end
local function _onItemRight(self) HDG.UI.ShowMenu(self, SR.MenuItems(self._item)) end

-- ===== The card ===============================================================
-- Pointing at a decor shows the game's own tooltip for it, with what it costs, what it still
-- needs and what the clicks do, and its picture, large, on top.

local CARD_W, CARD_H, CARD_PAD = 300, 226, 10

local function _hints(item)
    local open = { recipe = "locale:SHOP_HINT_LEFT_RECIPE", decor = "locale:SHOP_HINT_LEFT_DECOR" }
    return { leftText = open[item.opens], shiftText = "locale:SHOP_HINT_SHIFT",
             rightText = item.saved and "locale:WISHLIST_HINT_RIGHT" or "locale:SHOP_HINT_RIGHT" }
end
local function _costLine(item)
    local one, all = {}, {}
    for i, e in ipairs(item.costs) do
        one[i], all[i] = HDG.Format.FormatCost(e.amount, e), HDG.Format.FormatCost(e.amount * item.qty, e)
    end
    local each = table.concat(one, " + ")
    if item.qty == 1 then return _text("SHOP_TIP_COSTS"):format(each) end
    return _text("SHOP_TIP_COSTS_FOR"):format(each, table.concat(all, " + "), item.qty)
end
function SR.ItemTip(self)
    local item, lines = self._item, {}
    if item.vendorName then lines[1] = { text = _text("SHOP_TIP_VENDOR"):format(item.vendorName) } end   -- exception(nullable): no vendor sells it
    if item.sub then lines[#lines + 1] = { text = item.sub } end   -- exception(nullable): who can make it, or where it drops
    if item.costs and #item.costs > 0 then lines[#lines + 1] = { text = _costLine(item) } end   -- exception(nullable): only a vendor's goods have a cost
    if item.needs then   -- exception(nullable): nothing in the way
        local c = HDG.Theme:GetColor("ondark.warning")
        lines[#lines + 1] = { text = item.needs, r = c.r, g = c.g, b = c.b }
    end
    if item.opens == "recipe" then HDG.TooltipRecipes.AppendCraftLines(lines, item.itemID, item.qty) end
    HDG.TooltipEngine.AppendClickHints(lines, _hints(item))
    return { itemID = item.itemID, anchor = "ANCHOR_RIGHT", extraLines = lines }
end

local card
local function _makeCard()
    card = CreateFrame("Frame", nil, UIParent)
    card:SetSize(CARD_W, CARD_H + CARD_PAD * 2)
    card:SetFrameStrata("TOOLTIP")
    HDG.UI.Plaque(card)
    card._pic = card:CreateTexture(nil, "ARTWORK")
    card._pic:SetPoint("CENTER")
end
-- Over the tooltip, or under it when the screen ends first.
local function _showCard(itemID)
    if not card then _makeCard() end
    HDG.StyleScene.PaintPiece(card._pic, itemID, CARD_W - CARD_PAD * 2, CARD_H)
    if not card._pic:IsShown() then return card:Hide() end   -- exception(nullable): the game has only a model of it
    local tip = _G.GameTooltip
    local room = UIParent:GetHeight() - (tip:GetTop() or 0)   -- exception(boundary): no place yet on the tooltip's first frame
    card:ClearAllPoints()
    if room > card:GetHeight() then card:SetPoint("BOTTOMLEFT", tip, "TOPLEFT", 0, 2)
    else card:SetPoint("TOPLEFT", tip, "BOTTOMLEFT", 0, -2) end
    card:Show()
end
local function _hideCard() if card then card:Hide() end end   -- exception(nullable): nothing pointed at yet

local function _wireDecor(widget)
    HDG.UI.WireLeftRightClick(widget, _onItemLeft, _onItemRight)
    HDG.TooltipEngine:Attach(widget, SR.ItemTip)
    widget:HookScript("OnEnter", function(self) _showCard(self._item.itemID) end)
    widget:HookScript("OnLeave", _hideCard)
    widget:HookScript("OnHide", _hideCard)
end

-- ===== The box a row is part of ===============================================
-- One rounded box runs behind all the rows of a vendor. Each row shows its own stretch of it:
-- the box reaches past the row where the next one carries on, and the row cuts it off.

local PAST = 12   -- more than the corner's radius

local function _rounded(box, sublevel)
    local tex = box:CreateTexture(nil, "BACKGROUND", nil, sublevel)
    HDG.UI.RoundedFill(tex)
    return tex
end
local function _makeBox(row)
    local clip = CreateFrame("Frame", nil, row)
    clip:SetAllPoints()
    clip:SetClipsChildren(true)
    clip:SetFrameLevel(math.max(0, row:GetFrameLevel() - 2))
    local box = CreateFrame("Frame", nil, clip)
    box:SetFrameLevel(math.max(0, row:GetFrameLevel() - 1))
    box._edge, box._face = _rounded(box, 1), _rounded(box, 2)
    box._edge:SetAllPoints()
    box._clip = clip
    row._box = box
end
local function _paintBox(row, ed)
    local box = row._box
    local isPart = ed.isFirst ~= nil or ed.isLast ~= nil or ed.kind ~= "gap" and ed.kind ~= "empty"
    box._clip:SetShown(isPart)
    if not isPart then return end
    local edge = ed.isHere and 2 or 1
    box:ClearAllPoints()
    box:SetPoint("TOPLEFT", box._clip, "TOPLEFT", 0, ed.isFirst and 0 or PAST)
    box:SetPoint("BOTTOMRIGHT", box._clip, "BOTTOMRIGHT", 0, ed.isLast and 0 or -PAST)
    box._face:ClearAllPoints()
    box._face:SetPoint("TOPLEFT", edge, -edge)
    box._face:SetPoint("BOTTOMRIGHT", -edge, edge)
    HDG.UI.ToneTexture(box._edge, ed.isHere and "semantic.accent" or "border.default")
    HDG.UI.ToneTexture(box._face, ed.kind == "head" and "surface.panel_header" or "surface.panel")
end

local function _edOf(btn) return btn:GetParent():GetParent()._ed end

-- ===== A box's heading ========================================================

local HEAD_LEFT = 28

local function _onFold(row)
    local ed = row._ed
    _dispatch(A.SHOPPING_TOGGLE_EXPANDED, { key = ed.box, open = not ed.isOpen })
end
local function _makeHead(part)
    HDG.UI.RowWash(part)
    part._caret = part:CreateTexture(nil, "ARTWORK")
    part._caret:SetTexture(CARET)
    part._caret:SetSize(11, 11)
    part._caret:SetPoint("LEFT", 9, 0)
    HDG.UI.ToneTexture(part._caret, "semantic.accent")
    part._nameFs = HDG.UI.RowText(part, "subheading", "TextHeading", "LEFT")
    part._subFs  = HDG.UI.RowText(part, "small", "Text", "LEFT")
    part._sumFs  = HDG.UI.RowText(part, "body", "Text", "RIGHT")
    part._nameFs:SetWordWrap(false)
    part._subFs:SetWordWrap(false)
    part._waypointBtn    = HDG.UI.SmallButton(part, _text("ACQ_WAYPOINT"), function(b) _waypointTo(_edOf(b).npcID) end)
    part._mapBtn         = HDG.UI.SmallButton(part, _text("COMMON_MAP"), function(b) _showVendor(_edOf(b).npcID) end)
    part._auctionatorBtn = HDG.UI.SmallButton(part, _text("SHOP_AUCTIONATOR"), _sendAllToAuctionator, "ShopAuctionator")
    part._queueBtn       = HDG.UI.SmallButton(part, _text("SHOP_CRAFT_QUEUE"), _queueAll, "ShopCraftQueue")
end

-- From the right edge inward; returns how far in the last one reaches.
local function _placeButtons(part, shown)
    local x = 8
    for _, name in ipairs({ "_waypointBtn", "_mapBtn", "_auctionatorBtn", "_queueBtn" }) do
        local b = part[name]
        b:SetShown(shown[name] == true)
        if shown[name] then
            b:ClearAllPoints()
            b:SetPoint("RIGHT", -x, 0)
            x = x + b:GetWidth() + 6
        end
    end
    return x
end
-- What the vendor asks for it all; from the third payment on, two to a line.
local function _sumLines(sum)
    if #sum <= 2 then return table.concat(sum, "  ") end
    local lines = {}
    for i = 1, #sum, 2 do lines[#lines + 1] = sum[i] .. (sum[i + 1] and "  " .. sum[i + 1] or "") end   -- exception(nullable): an odd one ends the last line
    return table.concat(lines, "\n")
end
-- The price, left of the `x` the buttons take. Returns what the two together take.
local function _paintSum(part, sum, x)
    HDG.UI.applyFontRole(part._sumFs, #sum > 2 and "small" or "body")
    part._sumFs:SetText(_sumLines(sum))
    part._sumFs:ClearAllPoints()
    part._sumFs:SetPoint("RIGHT", -x, 0)
    if #sum == 0 then return x end
    return x + math.ceil(part._sumFs:GetUnboundedStringWidth()) + 8
end
local function _paintHead(part, ed, row)
    part._caret:SetRotation(ed.isOpen and 0 or math.pi / 2)
    local x = _placeButtons(part, { _waypointBtn = ed.canMap and not ed.isHere, _mapBtn = ed.canMap,
                                    _auctionatorBtn = ed.isCraft, _queueBtn = ed.isCraft })
    local right = _paintSum(part, ed.sum, x)
    for fs, y in pairs({ [part._nameFs] = 9, [part._subFs] = -9 }) do
        fs:ClearAllPoints()
        fs:SetPoint("LEFT", HEAD_LEFT, y)
        fs:SetPoint("RIGHT", -right, y)
    end
    part._nameFs:SetText(ed.name)
    part._subFs:SetText(ed.sub)
    if ed.isVendor then   -- the name opens Shop by Vendor; the rest of the heading folds the box
        HDG.UI:ShowNameLink(part, part._nameFs, HDG.TooltipRecipes.VendorJump, function() CH.Mechanics.JumpToVendor(ed.npcID, ed.name, ed.zone) end)
    else
        HDG.UI.HideTextLink(part._nameFs)
    end
    row:RegisterForClicks("LeftButtonUp")
    row:SetScript("OnClick", _onFold)
end

-- ===== Advice, pictures, buying, other lists ==================================

local function _makeNote(part)
    HDG.UI.RowLine(part)
    part._fs = HDG.UI.RowText(part, "small", "TextWarning", "LEFT")
    part._fs:SetPoint("LEFT", T.NOTE_SIDES / 2, 0)
    part._fs:SetPoint("RIGHT", -T.NOTE_SIDES / 2, 0)
    part._fs:SetWordWrap(true)
end
local function _paintNote(part, ed) part._fs:SetText(ed.text) end

local function _makePicture(part)
    local b = CreateFrame("Button", nil, part)
    b:SetSize(T.PIC_WIDTH, T.PIC_HEIGHT)
    b._edge = b:CreateTexture(nil, "BACKGROUND", nil, 3)
    b._edge:SetPoint("TOPLEFT", -1, 1)
    b._edge:SetPoint("BOTTOMRIGHT", 1, -1)
    HDG.Plate.Rounded(b._edge)
    HDG.UI.ToneTexture(b._edge, "diag.warn")
    b._well, b._pic = HDG.UI.PictureWell(b, T.PIC_WIDTH, T.PIC_HEIGHT)
    b._well:SetPoint("CENTER")
    b._qtyFs = HDG.UI.RowText(b, "small", "TextOnPicture", "RIGHT")
    b._qtyFs:SetPoint("BOTTOMRIGHT", -2, 1)
    _wireDecor(b)
    return b
end
local function _paintPictures(part, ed)
    HDG.UI.BeginPoolPass(part, "_pics")
    for i, item in ipairs(ed.items) do
        local b = HDG.UI.AcquirePooled(part, "_pics", i, _makePicture)
        b._item = item
        local col, line = (i - 1) % ed.across, math.floor((i - 1) / ed.across)
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", T.PIC_LEFT + col * (T.PIC_WIDTH + T.PIC_GAP), -5 - line * (T.PIC_HEIGHT + T.PIC_GAP))
        HDG.StyleScene.PaintPiece(b._pic, item.itemID, T.PIC_WIDTH - 6, T.PIC_HEIGHT - 6)
        b._qtyFs:SetText(item.qty > 1 and item.qty or "")
        b._edge:SetShown(item.isLocked == true and not item.saved)
        b:Show()
    end
    HDG.UI.EndPoolPass(part, "_pics")
end

local BUY_H = 32

local function _makeBuy(part)
    part._btn = HDG.UI.PrimaryButton(part, "", "subheading", CH.Mechanics.BuyAllOrStop)
    HDG.TooltipEngine:Attach(part._btn, { recipe = "BuyAll" })
    part._noteFs = HDG.UI.RowText(part, "small", "Text", "LEFT")
    part._noteFs:SetWordWrap(true)
    part._run = HDG.UI.BuyRun(part, "subheading", CH.Mechanics.BuyAllOrStop)
    part._run:SetSize(T.ROW_WIDTH - 20, BUY_H)
    part._run:SetPoint("LEFT", 10, 0)
end
local NOTE_ROOM = 190   -- what the words beside the button are left, whatever the button says
local function _paintBuy(part, ed)
    local isBuying = ed.buying ~= nil
    part._btn:SetShown(not isBuying)
    part._noteFs:SetShown(not isBuying)
    part._run:SetShown(isBuying)
    if isBuying then return HDG.UI.PaintBuyRun(part._run, ed.buying.done, ed.buying.total) end
    local wide = T.ROW_WIDTH - 20
    part._btn:SetText(ed.text)
    if ed.note ~= "" then
        local words = math.ceil(part._btn:GetFontString():GetUnboundedStringWidth()) + 32
        wide = math.min(words, wide - NOTE_ROOM)
    end
    part._btn:SetSize(wide, BUY_H)
    part._btn:ClearAllPoints()
    part._btn:SetPoint("LEFT", 10, 0)
    HDG.UI.SetEnabledLook(part._btn, ed.canBuy)
    part._noteFs:SetText(ed.note)
    part._noteFs:ClearAllPoints()
    part._noteFs:SetPoint("LEFT", part._btn, "RIGHT", 10, 0)
    part._noteFs:SetPoint("RIGHT", -10, 0)
end

local LIST_LEFT = 82
local LIST_W = (T.ROW_WIDTH - LIST_LEFT - 10) / T.LISTS_ACROSS - 6

local function _makeLists(part)
    HDG.UI.RowLine(part)
    part._fs = HDG.UI.RowText(part, "small", "Text", "LEFT")
    part._fs:SetPoint("TOPLEFT", 10, -9)
end
local function _makeListButton(part)
    local b = HDG.UI.SmallButton(part, "", function(self) _dispatch(A.SHOPPING_LIST_ACTIVATE, { id = self._list.id }) end)
    HDG.TooltipEngine:Attach(b, function(self) return { title = self._list.name, body = _text("SHOP_OTHER_LIST_TIP"):format(self._list.name), anchor = "ANCHOR_TOP" } end)
    return b
end
local function _paintLists(part, ed)
    part._fs:SetText(_text(#ed.lists == 1 and "SHOP_OTHER_LIST" or "SHOP_OTHER_LISTS"))
    HDG.UI.BeginPoolPass(part, "_buttons")
    for i, list in ipairs(ed.lists) do
        local b = HDG.UI.AcquirePooled(part, "_buttons", i, _makeListButton)
        b._list = list
        b:SetText(list.name .. "  " .. HDG.Theme:ColorCode("semantic.success") .. _text("VSIDE_HERE"):format(list.here) .. "|r")
        b:SetWidth(math.min(LIST_W, math.ceil(b:GetFontString():GetUnboundedStringWidth()) + HDG.UI.SMALL_BUTTON_PAD))
        local col, line = (i - 1) % T.LISTS_ACROSS, math.floor((i - 1) / T.LISTS_ACROSS)
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", LIST_LEFT + col * (LIST_W + 6), -5 - line * T.LIST_LINE)
        b:Show()
    end
    HDG.UI.EndPoolPass(part, "_buttons")
end

-- ===== An item ================================================================

local WELL_W, WELL_H = 42, 38
local NAME_LEFT = 8 + WELL_W + 7
-- From the row's right edge: the price, the +, the number, the - and the x.
local PRICE_W, PLUS_X, QTY_X, QTY_W, MINUS_X, DELETE_X = 74, 85, 103, 24, 129, 148
local NAME_RIGHT  = { list = 168, saved = 158 }
local WANT_W, WANT_X, SAVED_X = 110, 34, 9
local PRICE_X = { list = 9, saved = WANT_X + WANT_W + 7 }

local function _setTools(row, on)
    local part = row._parts.item
    part._wash:SetShown(on)
    local onList = on and row._item.saved == nil
    for _, name in ipairs({ "_plusBtn", "_minusBtn", "_deleteBtn" }) do part[name]:SetShown(onList) end
end
-- The pointer goes from the row to one of its buttons and back: still on the row.
local function _leaveTools(row) _setTools(row, row:IsMouseOver()) end

local function _toolButton(part, row, atlas, x, onClick)
    local b = HDG.UI:AtlasButton(part, atlas, 15)
    b:SetPoint("RIGHT", -x, 0)
    b:SetScript("OnClick", function() onClick(row._item) end)
    b:HookScript("OnLeave", function() _leaveTools(row) end)
    b:Hide()
    return b
end
local function _onWant(btn)
    local item = btn:GetParent():GetParent()._item
    CH.Mechanics.AddToShoppingList(item.itemID, item.npcID, "wishlist")
end
local function _wantTip(btn)
    local isListed = btn:GetParent():GetParent()._item.saved.listed
    local name = HDG.Selectors:Call("shopping.activeListName", HDG.Store:GetState(), {})
    return { title  = _text(isListed and "DECOR_ON_SHOPPING" or "COMMON_ADD_SHOPPING"),
             body   = _text(isListed and "WISHLIST_ROW_LISTED" or "WISHLIST_ROW_ADD"):format(name), anchor = "ANCHOR_TOP" }
end

local function _makeItem(part, row)
    HDG.UI.RowLine(part)
    HDG.UI.RowWash(part)
    part._well, part._pic = HDG.UI.PictureWell(part, WELL_W, WELL_H)
    part._well:SetPoint("LEFT", 8, 0)
    part._tick = part:CreateTexture(nil, "OVERLAY")
    part._tick:SetSize(14, 14)
    part._tick:SetAtlas(CHECK_ATLAS)
    part._tick:SetPoint("BOTTOMRIGHT", part._well, "BOTTOMRIGHT", 2, -1)
    part._nameFs  = HDG.UI.RowText(part, "body", "Text", "LEFT")
    part._subFs   = HDG.UI.RowText(part, "small", "Text", "LEFT")
    part._subFs:SetWordWrap(false)
    part._qtyFs   = HDG.UI.RowText(part, "body", "Text", "CENTER")
    part._qtyFs:SetPoint("RIGHT", -QTY_X, 0)
    part._qtyFs:SetWidth(QTY_W)
    part._priceFs = HDG.UI.RowText(part, "body", "Text", "RIGHT")
    part._eachFs  = HDG.UI.RowText(part, "caption", "Text", "RIGHT")
    part._plusBtn   = _toolButton(part, row, "communities-chat-icon-plus",  PLUS_X,   function(item) _adjust(item, 1) end)
    part._minusBtn  = _toolButton(part, row, "communities-chat-icon-minus", MINUS_X,  function(item) _adjust(item, -1) end)
    part._deleteBtn = _toolButton(part, row, "transmog-icon-remove",        DELETE_X, _remove)
    part._wantBtn   = HDG.UI.SmallButton(part, "", _onWant)
    part._wantBtn:SetWidth(WANT_W)
    part._wantBtn:SetPoint("RIGHT", -WANT_X, 0)
    HDG.TooltipEngine:Attach(part._wantBtn, _wantTip)
    part._savedDeleteBtn = HDG.UI:AtlasButton(part, "transmog-icon-remove", 15)
    part._savedDeleteBtn:SetPoint("RIGHT", -SAVED_X, 0)
    part._savedDeleteBtn:SetScript("OnClick", function() _remove(row._item) end)
end

local function _twoLines(top, under, isTwo, place)
    top:ClearAllPoints()
    under:ClearAllPoints()
    place(top, isTwo and 8 or 0)
    place(under, -9)
    under:SetShown(isTwo)
end
local function _paintWords(part, ed, right)
    _twoLines(part._nameFs, part._subFs, ed.sub ~= nil, function(fs, y)
        fs:SetPoint("LEFT", NAME_LEFT, y)
        fs:SetPoint("RIGHT", -right, y)
    end)
    part._nameFs:SetWordWrap(ed.sub == nil)
    part._nameFs:SetMaxLines(ed.sub and 1 or 2)
    part._nameFs:SetText(ed.name)
    part._subFs:SetText(ed.sub or "")   -- exception(nullable): nothing to say under it
    HDG.Theme:Register(part._subFs, ed.isNeed and "TextWarning" or "Text")
    -- An achievement it needs opens in the Achievement window (CombatWombatt23 on Discord,
    -- 2026-12-19), as it does from a decor's source line.
    local needsAch = ed.item.needsAchievementID
    if not needsAch then return HDG.UI.HideTextLink(part._subFs) end   -- exception(nullable): only a missing achievement has one
    HDG.UI:ShowNameLink(part, part._subFs, HDG.TooltipRecipes.ShopNeedsAchievement, function() HDG.UI.OpenAchievement(needsAch) end)
end
local function _paintPrice(part, ed, x)
    local small = ed.item.costs and #ed.item.costs or 1   -- exception(nullable): only a vendor's goods have a cost
    HDG.UI.applyFontRole(part._priceFs, (small > 2 or ed.each == nil and not ed.price:find("|")) and "small" or "body")
    _twoLines(part._priceFs, part._eachFs, ed.each ~= nil, function(fs, y) fs:SetPoint("RIGHT", -x, y) end)
    part._priceFs:SetText(ed.price)
    part._eachFs:SetText(ed.each or "")   -- exception(nullable): one of them, or no single price
end
local function _paintWant(part, saved)
    part._wantBtn:SetShown(saved ~= nil)
    part._savedDeleteBtn:SetShown(saved ~= nil)
    part._tick:SetShown(saved ~= nil and saved.collected == true)
    if not saved then return end   -- exception(nullable): only a Wishlist row is saved
    part._wantBtn:SetText(saved.listed and HDG.Theme:ColorCode("semantic.success") .. _text("WISHLIST_ON_LIST") .. "|r" or _text("COMMON_ADD_SHOPPING"))
    HDG.UI.SetEnabledLook(part._wantBtn, not saved.listed)
end
local function _paintItem(part, ed, row)
    local item = ed.item
    local shape = item.saved and "saved" or "list"
    row._item = item
    HDG.StyleScene.PaintPiece(part._pic, item.itemID, WELL_W - 6, WELL_H - 5)
    _paintPrice(part, ed, PRICE_X[shape])
    local right = NAME_RIGHT.list
    if item.saved then right = PRICE_X.saved + (ed.price ~= "" and PRICE_W or 0) end
    _paintWords(part, ed, right)
    part._qtyFs:SetText(item.saved and "" or item.qty)
    _paintWant(part, item.saved)
    _setTools(row, row:IsMouseOver())
    HDG.UI.WireLeftRightClick(row, _onItemLeft, _onItemRight)
end

-- ===== An empty list ==========================================================

local function _makeEmpty(part)
    part._headFs = HDG.UI.RowText(part, "heading", "TextHeading", "CENTER")
    part._headFs:SetPoint("TOP", 0, -46)
    part._fs = HDG.UI.RowText(part, "body", "Text", "CENTER")
    part._fs:SetPoint("TOP", part._headFs, "BOTTOM", 0, -10)
    part._fs:SetWidth(T.ROW_WIDTH - 80)
    part._fs:SetWordWrap(true)
    part._openBtn   = HDG.UI:Button(part, _text("SHOP_OPEN_DECOR"), "button")
    part._importBtn = HDG.UI:Button(part, _text("COMMON_IMPORT"), "button")
    part._openBtn:SetSize(104, 28)
    part._importBtn:SetSize(84, 28)
    part._openBtn:SetScript("OnClick", function() CH.Mechanics.OpenDecor() end)
    part._importBtn:SetScript("OnClick", function() HDG.ShoppingController.PromptImport() end)
end
local function _paintEmpty(part, ed)
    part._headFs:SetText(ed.heading)
    part._fs:SetText(ed.text)
    part._openBtn:ClearAllPoints()
    part._openBtn:SetPoint("TOP", part._fs, "BOTTOM", ed.isWishlist and 0 or -46, -16)
    part._importBtn:ClearAllPoints()
    part._importBtn:SetPoint("LEFT", part._openBtn, "RIGHT", 8, 0)
    part._importBtn:SetShown(not ed.isWishlist)
end

-- ===== The row ================================================================

local function _makeNothing(_part, _row) end
local function _paintNothing(_part, _ed, _row) end
local KINDS = {
    gap      = { make = _makeNothing,  paint = _paintNothing },
    head     = { make = _makeHead,     paint = _paintHead },
    note     = { make = _makeNote,     paint = _paintNote },
    pictures = { make = _makeNothing,  paint = _paintPictures },
    buy      = { make = _makeBuy,      paint = _paintBuy },
    lists    = { make = _makeLists,    paint = _paintLists },
    item     = { make = _makeItem,     paint = _paintItem },
    empty    = { make = _makeEmpty,    paint = _paintEmpty },
}
local HEIGHT = {
    gap      = function() return T.GAP end,
    head     = function() return T.HEAD end,
    note     = function(ed) return T.NOTE_PAD + ed.lines * T.NOTE_LINE end,
    pictures = function(ed) return T.PIC_PAD + ed.lines * (T.PIC_HEIGHT + T.PIC_GAP) - T.PIC_GAP end,
    buy      = function() return T.BUY end,
    lists    = function(ed) return T.LISTS + (ed.lines - 1) * T.LIST_LINE end,
    item     = function() return T.ITEM end,
    empty    = function() return T.EMPTY end,
}
-- The one height for a row: the list counts it and the row is drawn at it.
local function _height(_index, ed) return HEIGHT[ed.kind](ed) end
SR.Height = _height

local function _itemTip(row)
    if row._ed.kind ~= "item" then return nil end   -- exception(nullable): only a decor has a card
    return SR.ItemTip(row)
end
local function _onEnter(row)
    local kind = row._ed.kind
    if kind == "item" then
        _setTools(row, true)
        _showCard(row._item.itemID)
    elseif kind == "head" then
        row._parts.head._wash:Show()
    end
end
local function _onLeave(row)
    _hideCard()
    if row._ed.kind == "item" then _leaveTools(row) end
    if row._parts.head then row._parts.head._wash:Hide() end   -- exception(nullable): built by the first heading the row shows
end
local function _layoutRow(row)
    row._parts = {}
    _makeBox(row)
    HDG.TooltipEngine:Attach(row, _itemTip)
    row:HookScript("OnEnter", _onEnter)
    row:HookScript("OnLeave", _onLeave)
    row:HookScript("OnHide", _hideCard)
end

local function _partFor(row, kind)
    local part = row._parts[kind]
    if part then return part end
    part = CreateFrame("Frame", nil, row)
    part:SetAllPoints()
    row._parts[kind] = part
    KINDS[kind].make(part, row)
    return part
end
local function _configure(row, ed)
    if not row._parts then _layoutRow(row) end
    row._ed, row._item = ed, nil
    row:SetScript("OnClick", nil)
    row:SetHeight(_height(nil, ed))
    _paintBox(row, ed)
    local shown = _partFor(row, ed.kind)
    for _, part in pairs(row._parts) do part:SetShown(part == shown) end
    KINDS[ed.kind].paint(shown, ed, row)
end

HDG.Rows:Register("shoppingRow", {
    font    = "body",
    height  = _height,
    factory = function() return { Configure = _configure, Reset = function(row) row:SetScript("OnClick", nil) end } end,
    key     = function(ed) return ed.id end,
})

-- ===== The foot's payments ====================================================
-- Three to a line: the payment's picture, how much of it, and what the wallet has. Then what
-- the sum leaves out, under a line.

local PAY_ICON, PAY_LEFT = 16, 22   -- the picture; where the words beside it start

local function _makePay(grid)
    local pay = CreateFrame("Frame", nil, grid)
    pay._icon = pay:CreateTexture(nil, "ARTWORK")
    pay._icon:SetSize(PAY_ICON, PAY_ICON)
    pay._amountFs = HDG.UI.RowText(pay, "subheading", "Text", "LEFT")
    pay._amountFs:SetPoint("TOPLEFT", PAY_LEFT, -4)
    pay._icon:SetPoint("RIGHT", pay._amountFs, "LEFT", PAY_ICON - PAY_LEFT, 0)
    pay._haveFs = HDG.UI.RowText(pay, "small", "Text", "LEFT")
    pay._haveFs:SetPoint("TOPLEFT", pay._amountFs, "BOTTOMLEFT", 0, -1)
    pay:EnableMouse(true)
    HDG.TooltipEngine:Attach(pay, function(self) return { title = HDG.Format.CostName(self._pay.cost) } end)
    return pay
end
local function _paintPay(pay, info)
    pay._pay = info
    if info.atlas then pay._icon:SetAtlas(info.atlas) else pay._icon:SetTexture(info.file) end
    if info.file then pay._icon:SetTexCoord(0.08, 0.92, 0.08, 0.92) end   -- an icon file has a border of its own; an atlas sets its own corners
    pay._amountFs:SetText(info.amount)
    pay._haveFs:SetText(info.have)
    HDG.Theme:Register(pay._haveFs, info.isShort and "TextWarning" or "Text")
    pay:Show()
end
local function _paintFoot(grid, info)
    local wide = math.floor(grid:GetWidth() / T.PAYS_ACROSS)
    HDG.UI.BeginPoolPass(grid, "_pays")
    for i, one in ipairs(info.pays) do
        local pay = HDG.UI.AcquirePooled(grid, "_pays", i, _makePay)
        pay:SetSize(wide, T.PAY)
        pay:ClearAllPoints()
        pay:SetPoint("TOPLEFT", ((i - 1) % T.PAYS_ACROSS) * wide, -math.floor((i - 1) / T.PAYS_ACROSS) * T.PAY)
        _paintPay(pay, one)
    end
    HDG.UI.EndPoolPass(grid, "_pays")
    local top = math.ceil(#info.pays / T.PAYS_ACROSS) * T.PAY
    grid._rule:SetShown(#info.pays > 0 and #info.lines > 0)
    grid._rule:SetPoint("TOPLEFT", 0, -top - 4)
    grid._rule:SetPoint("TOPRIGHT", 0, -top - 4)
    grid._wordsFs:SetPoint("TOPLEFT", 0, -top - (#info.pays > 0 and T.FOOT_RULE or 0))
    grid._wordsFs:SetText(table.concat(info.lines, "\n"))
end
local function _pushFoot(grid, values)
    if values.info == nil then return end   -- exception(optional): a push that is not of the sums
    grid._info = values.info
    _paintFoot(grid, values.info)
end

HDG.WidgetTypes:Register("payGrid", {
    build = function(parent)
        local grid = CreateFrame("Frame", nil, parent)
        grid._rule = grid:CreateTexture(nil, "ARTWORK")
        grid._rule:SetHeight(1)
        HDG.Theme:Register(grid._rule, "Divider")
        grid._wordsFs = HDG.UI.RowText(grid, "small", "Text", "LEFT")
        grid._wordsFs:SetSpacing(3)
        grid:SetScript("OnSizeChanged", function(self) if self._info then _paintFoot(self, self._info) end end)
        return grid
    end,
    dispatch = { fields = { "info" }, push = _pushFoot },
    skin = "Bare",
    requiresFont = function() return false end,
    specFields = {},
})
