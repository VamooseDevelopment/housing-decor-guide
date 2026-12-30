-- HDG.Selectors -- the vendor sidebar: the active list at the vendor you are at.
--
--   merchant.sidebarItems   the list's items here, the ones that can't be bought yet last
--   merchant.sidebarInfo    what stands over them: { parts, height }
--   merchant.sidebarRows    the window's two heights
--
-- A part is { kind, height, top?, ... }, `top` the gap over it. Drawn by
-- UI/HDGR_Controller_VendorSidebar.lua. Which lists have items here, and when the sidebar
-- shows, is UI/HDGR_Selectors_Shopping.lua's.

HDG = HDG or {}
local Selectors = HDG.Selectors
local SIDE  = HDG.Constants.VENDOR_SIDE
local MW    = HDG.MerchantWallet
local Words = HDG.ShoppingWords
local INNER = SIDE.WIDTH - 2 * SIDE.SIDES

local function _text(key) return HDG.Locale:Get(key) end
local function _paint(token, text) return HDG.Theme:ColorCode(token) .. text .. "|r" end

-- ===== The items ==============================================================

local function _priceWords(s)
    local price = Words.Amounts(s.stock.costs, s.entry.qty)
    if s.entry.qty == 1 then return price end
    return _text("VSIDE_FOR"):format(s.entry.qty, price)
end
local function _itemRow(s, vendor)
    local need = not s.buyable and (Words.Needs({ itemID = s.entry.itemID, vendor = vendor }) or _text("VSIDE_LOCKED")) or nil
    return { itemID = s.entry.itemID, npcID = s.entry.npcID, name = HDG.UI.ItemName(s.entry.itemID),
             buyable = s.buyable, need = need, sub = need or _priceWords(s) }
end

Selectors:Register("merchant.sidebarItems", {
    reads = { "session.itemNames.names", "session.resolvers.catalog.tick", "account.config.locale",
              -- What an item still needs, as shopping.trip.
              "session.resolvers.rep.tick", "session.resolvers.questStatus.tick", "session.resolvers.questLog.tick",
              "session.resolvers.achievementStatus.tick", "session.resolvers.questTitles.tick" },
    calls = { "merchant.stockedFromList", "shopping.hereVendor" },
    fn = function(state, ctx)
        local here   = Selectors:Call("shopping.hereVendor", state, ctx)
        local vendor = { mapID = here and here.rec and here.rec.mapID }   -- exception(nullable): no vendor open, or one HDG has no record of
        local rows, locked = {}, {}
        for _, s in ipairs(Selectors:Call("merchant.stockedFromList", state, ctx)) do
            local into = s.buyable and rows or locked
            into[#into + 1] = _itemRow(s, vendor)
        end
        for _, row in ipairs(locked) do rows[#rows + 1] = row end
        return rows
    end,
})

Selectors:Register("merchant.sidebarHasItems", {
    calls = { "merchant.stockedFromList" },
    fn = function(state, ctx) return #Selectors:Call("merchant.stockedFromList", state, ctx) > 0 end,
})

-- ===== What stands over them ==================================================

local function _add(x, part)
    x.parts[#x.parts + 1] = part
    x.height = x.height + part.height + (part.top or 0)   -- exception(optional): most parts follow on
end
local function _addWords(x, text)
    _add(x, { kind = "words", text = text, top = SIDE.WORDS_GAP,
              height = SIDE.WORDS * HDG.TextMeasure:Lines("small", INNER, text) })
end

local function _quantity(items)
    local n = 0
    for _, s in ipairs(items) do n = n + s.entry.qty end
    return n
end
local function _head(name, items)
    local n = _quantity(items)
    return { kind = "head", height = SIDE.HEAD, name = name,
             count = n > 0 and _text("VSIDE_AT_VENDOR"):format(_paint("semantic.success", Words.Items(n))) or _text("VSIDE_NOTHING") }
end

local function _buyText(s)
    if s.totalQty == 0 then return _text("SHOP_BUY_ALL") end
    if #s.spend > 1 then return _text("SHOP_BUY_ALL_COUNT"):format(s.totalQty) end
    return _text("SHOP_BUY_ALL_FOR"):format(s.totalQty, Words.Amounts(s.spend, 1))
end
-- One payment is on the button: what of it is missing, and what the wallet has.
local function _onePayment(e, isBuying)
    local have = _text("SHOP_YOU_HAVE"):format(Words.Amount(e, e.have))
    if not e.short or isBuying then return have end
    return _paint("diag.warn", _text("SHOP_SHORT"):format(Words.Amount(e, e.amount - e.have))) .. "  " .. have
end
-- Gold as a whole number beside its coin; a price with silver in it keeps its own coins.
local COPPER_PER_GOLD = 10000
local function _amountAndPicture(e)
    if e.kind ~= "gold" then return MW.PlainAmount(e, e.amount), e.icon, nil end
    if e.amount % COPPER_PER_GOLD ~= 0 then return MW.PlainAmount(e, e.amount), nil, nil end
    return BreakUpLargeNumbers(e.amount / COPPER_PER_GOLD), nil, HDG.Constants.COIN_ART
end
local function _payment(e, isBuying, isFirst)
    local short = e.short and not isBuying
    local amount, file, atlas = _amountAndPicture(e)
    return { kind = "pay", height = SIDE.PAY, top = isFirst and SIDE.PAY_GAP or 0, name = MW.Name(e), amount = amount, file = file, atlas = atlas,
             isShort = short, have = short and _text("SHOP_N_SHORT"):format(MW.PlainAmount(e, e.amount - e.have))
                                      or _text("SHOP_YOU_HAVE"):format(MW.PlainAmount(e, e.have)) }
end
local function _boughtWords(bought)
    return _text("VSIDE_BOUGHT_FOR"):format(bought.count, Words.Amounts(bought.spend, 1))
end
local function _lockedCount(items)
    local n = 0
    for _, s in ipairs(items) do
        if not s.buyable then n = n + s.entry.qty end
    end
    return n
end

local function _addBuying(x, merchant, summary, items)
    local buying = merchant.buying
    _add(x, { kind = "buy", height = SIDE.TOP + SIDE.BUTTON, buying = buying, text = _buyText(summary),
              canBuy = summary.totalQty > 0 and summary.short == nil })
    if #summary.spend == 1 then _addWords(x, _onePayment(summary.spend[1], buying ~= nil))
    else for i, e in ipairs(summary.spend) do _add(x, _payment(e, buying ~= nil, i == 1)) end end
    if merchant.bought then _addWords(x, _boughtWords(merchant.bought)) end   -- exception(nullable): only after a Buy All
    local locked = _lockedCount(items)
    if locked > 0 then _addWords(x, locked == 1 and _text("VSIDE_LEFT_OUT_ONE") or _text("VSIDE_LEFT_OUT"):format(locked)) end
    x.height = x.height + SIDE.FOOT
end

-- "Tavern garden  5 here" as buttons, as many to a line as go.
local function _addOthers(x, others)
    local label = _text(#others == 1 and "SHOP_OTHER_LIST" or "SHOP_OTHER_LISTS")
    local left  = SIDE.SIDES + HDG.TextMeasure:Width("small", label) + SIDE.CHIP_GAP
    local at, line, chips = left, 0, {}
    for i, list in ipairs(others) do
        local here = _text("VSIDE_HERE"):format(list.here)
        local wide = math.min(INNER, HDG.TextMeasure:Width("small", list.name .. "  " .. here) + SIDE.CHIP_PAD)
        if at + wide > SIDE.WIDTH - SIDE.SIDES then at, line = SIDE.SIDES, line + 1 end
        chips[i] = { list = list, text = list.name .. "  " .. _paint("semantic.success", here), x = at, line = line, width = wide }
        at = at + wide + SIDE.CHIP_GAP
    end
    _add(x, { kind = "lists", label = label, chips = chips, height = SIDE.CHIP_GAP + (line + 1) * SIDE.CHIP_LINE })
end

local function _addSaid(x, text, top)
    _add(x, { kind = "said", text = text, top = top, height = SIDE.SAID * HDG.TextMeasure:Lines("body", INNER, text) })
end
-- Nothing of the list here: what was just bought, and the lists that do have something.
local function _addNothing(x, bought, others)
    if bought then _addSaid(x, _boughtWords(bought), SIDE.SAID_GAP) end   -- exception(nullable): only after a Buy All
    if #others == 0 then
        _addSaid(x, _text("VSIDE_NOTHING_ELSE"), SIDE.SAID_GAP)
    else
        _addSaid(x, _text(#others == 1 and "VSIDE_LIST_HERE" or "VSIDE_LISTS_HERE"), SIDE.SAID_GAP)
        for _, list in ipairs(others) do _add(x, { kind = "pick", list = list, top = SIDE.PICK_GAP, height = SIDE.PICK }) end
    end
    x.height = x.height + SIDE.SIDES
end

local function _others(lists)
    local out = {}
    for _, list in ipairs(lists) do
        if not list.active and list.here > 0 then out[#out + 1] = list end
    end
    return out
end

Selectors:Register("merchant.sidebarInfo", {
    memoized = true,
    reads = { "session.merchant.buying", "session.merchant.bought", "session.resolvers.fonts.tick",
              "account.config.locale", "account.config.scheme" },
    calls = { "merchant.stockedFromList", "merchant.buyAllSummary", "merchant.sidebarLists", "shopping.activeListName" },
    fn = function(state, ctx)
        local merchant = state.session.merchant
        local items  = Selectors:Call("merchant.stockedFromList", state, ctx)
        local others = _others(Selectors:Call("merchant.sidebarLists", state, ctx))
        local x = { parts = {}, height = 0 }
        _add(x, _head(Selectors:Call("shopping.activeListName", state, ctx), items))
        if #items == 0 and not merchant.buying then
            _addNothing(x, merchant.bought, others)
            return x
        end
        _addBuying(x, merchant, Selectors:Call("merchant.buyAllSummary", state, ctx), items)
        if #others > 0 then _addOthers(x, others) end
        return x
    end,
})

-- { title bar, everything under it }.
Selectors:Register("merchant.sidebarRows", {
    calls = { "merchant.sidebarInfo", "merchant.stockedFromList" },
    fn = function(state, ctx)
        local items = #Selectors:Call("merchant.stockedFromList", state, ctx)
        return { SIDE.TITLE, math.min(SIDE.BODY, Selectors:Call("merchant.sidebarInfo", state, ctx).height + items * SIDE.ITEM) }
    end,
})
