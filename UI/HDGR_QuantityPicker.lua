-- HDGR_QuantityPicker.lua -- the buyer: how many of one decor to buy, at a vendor or from
-- the house editor's catalog. Right-click a decor (or Buy in the vendor sidebar): type an
-- amount or step to it, see what it costs against what you hold and the House Chest after it,
-- and Buy runs the paced BuyQueue with its progress and time left.
--
-- This file: the sums, where it buys (QP.VENDOR / QP.CATALOG), the run, opening and closing.
-- What it says is one table (_said), drawn by UI/HDGR_QuantityPickerView.lua. Built once on
-- the first open. Mockup: docs/mockups/hdg-vendor-side (owner, 2026-12-30).
HDG = HDG or {}
HDG.QuantityPicker = HDG.QuantityPicker or {}
local QP = HDG.QuantityPicker

-- ===== Sums ===================================================================
-- An amount that can be bought in one run.
function QP.Clamp(n) return math.max(1, math.min(HDG.Constants.QTYPICKER_MAX_QTY, n)) end

-- What `qty` of a slot spends from each wallet, assessed against the balances:
-- the MerchantWallet spend list (have / short / pct / flagged per wallet).
function QP.Spend(costs, qty, wallet)
    local W = HDG.MerchantWallet
    return W.Assess(W.Spend({ { costs = costs, qty = qty } }), wallet)
end

-- `spend` is QP.Spend's list, so every currency the slot charges -- gold, any currency,
-- items taken as payment, or a mix -- is checked the same way.
-- Decor storage is NOT checked here: see ResolveCapacity.
function QP.CanBuy(qty, spend) return qty > 0 and HDG.MerchantWallet.FirstShort(spend) == nil end

-- How many of this item the active list still wants here: the sum over its
-- entries for the item (merchant.stockedFromList rows), as far as one run goes.
-- 0 when the list doesn't want it.
function QP.ListWant(rows, itemID)
    local n = 0
    for _, s in ipairs(rows) do
        if s.entry.itemID == itemID then n = n + s.entry.qty end
    end
    return math.min(n, HDG.Constants.QTYPICKER_MAX_QTY)
end

-- The Max button: the most the wallet covers, as far as one run goes.
function QP.MaxQty(affordable)
    return math.min(affordable, HDG.Constants.QTYPICKER_MAX_QTY)
end

-- The House Chest after buying `qty`: the raw total (the game's "Total Decor
-- Owned"), the room left under the cap (negative = over), and the game's own
-- count, which leaves exempt decor out. Exempt doesn't move: what a vendor
-- sells counts.
function QP.Storage(owned, exempt, cap, qty)
    local after = owned + qty
    return { after = after, free = cap - after, counter = after - exempt }
end

-- Seconds left in a run, or nil until QTYPICKER_ETA_AFTER units have landed (and
-- once all have). Paced from the FIRST landing, not the click: the first unit
-- lags 2-3s (MERCHANT_BUY_TIMEOUT_SECS) and would inflate every later estimate.
-- Counts down between landings, and holds at 1 while a slow unit is awaited.
function QP.Eta(firstLand, lastLand, landed, total, now)
    if landed < HDG.Constants.QTYPICKER_ETA_AFTER or landed >= total then return nil end
    local perUnit = (lastLand - firstLand) / (landed - 1)
    local left = perUnit * (total - landed) - (now - lastLand)
    return math.max(1, math.ceil(left))
end

-- Resolve current decor storage (owned, exempt, cap) from the capacity cache, which
-- the House aggregator refreshes on every storage, bag and catalog trigger -- while
-- a vendor is open, and everywhere once the HDG window has opened this session
-- (its cold-client gate, docs/COLD_CLIENT_CTD_INVESTIGATION.md). A max of 0 is a
-- cold/uninitialised reading -- treated as UNKNOWN (math.huge: no storage block),
-- NOT a real zero cap. Read on every refresh so a paced buy's landed units
-- (resume) reflect in the numbers.
--
-- owned is the raw total, exempt decor included -- the first return of
-- GetDecorTotalOwnedCount, which the game's House Chest tooltip calls "Total
-- Decor Owned". The game's own count ("Storage") is owned less exempt.
--
-- Storage is SHOWN, never a reason to refuse Buy (owner, 2026-11-06). It used to
-- refuse once the raw total passed the cap, without saying so, and lleucu read the
-- dead Buy button as "not enough gold" (Discord 2026-11-05). HDG can't tell where
-- the game will stop taking decor: its counter lags near the cap, and players
-- find the real limit is the raw total. What it won't take goes to the bags --
-- bought and kept, but it can't be added to storage from there until storage has
-- room. So the dialog warns once the raw total would pass the cap, and buys.
function QP.ResolveCapacity(st)
    local cache = st.account.houseCapacityCache   -- exception(nullable): false until the first capture
    if cache and cache.max > 0 then
        return cache.owned, cache.exempt, cache.max
    end
    return 0, 0, math.huge
end

-- NO STOCK CEILING, deliberately. The merchant scan records numAvailable and it
-- is tempting to cap the amount with it, but housing decor is UNLIMITED stock --
-- there is no limited-supply decor vendor (owner, 2026-08-21). A cap read from
-- numAvailable would therefore only ever be wrong: the field reads -1 for
-- unlimited, and mistaking that for a quantity clamps every purchase to nothing.
--
-- So a run that stops one short is NOT the vendor running dry. It is a purchase
-- that never confirmed -- the reason is on the status line and in the chat log.
--
-- The real ceiling is the wallet, enforced in CanBuy. Decor storage is shown
-- and warned about, not enforced (ResolveCapacity).

-- True while the player has X'd the picker away at this vendor. Cleared on
-- MERCHANT_SHOW (MerchantObserver), so it never outlives the visit that set it.
-- It used to be cleared on every snapshot of an open vendor, and the vendor is
-- re-snapshotted on each list update -- a buy, a filter change -- so the X
-- lasted until the next one.
function QP:IsOptedOut() return self._optedOut == true end
function QP:ClearOptOut()  self._optedOut = false end

-- ===== Where the picker buys: its SOURCE ======================================
-- The vendor (QP.VENDOR) or, on 12.2, Blizzard's catalog in the house editor
-- (QP.CATALOG). The dialog is the same for both; a source says the item's price
-- as it stands now, how much the shopping list still wants, where the dialog
-- opens, how a pick becomes a run, and which action shuts it.
--   stock(itemID)             { name, icon, costs, ... } now, or nil when it no longer sells it
--   listWant(state, itemID)   what the active shopping list still wants of it
--   parent()                  the frame the dialog sits on
--   place(f)                  anchor the dialog; re-anchored on every open, so a drag lasts while it is up
--   enqueue(stock, itemID, qty) -> ok, why
--   opened(stock) / closed()  the dialog opened on this price / closed
--   shut(actionType)          the action that closes the dialog
--   xOptsOut                  the X also stands the picker down until the vendor reopens
--   noteKey                   locale key of a line the pick always shows, or false
--   goneKey                   locale key: the item stopped selling while the dialog was open
--   xRecipe                   the X's tooltip: at a vendor the X also stands the picker down
QP.VENDOR = {
    stock    = function(itemID) return HDG.Store:GetState().session.merchant.byItemID[itemID] end,
    listWant = function(state, itemID)
        return QP.ListWant(HDG.Selectors:Call("merchant.stockedFromList", state, {}), itemID)
    end,
    parent   = function() return _G.UIParent end,
    -- Beside the vendor, over the vendor sidebar if it is showing (owner,
    -- 2026-11-06: the sidebar's room is the better use of the screen).
    place    = function(f)
        f:ClearAllPoints()
        f:SetPoint("TOPLEFT", _G.MerchantFrame, "TOPRIGHT", HDG.Constants.VENDOR_SIDEBAR_GAP, 0)
    end,
    -- itemID rides along so the queue can watch this item's bag count rise: decor
    -- can land in bags as well as in decor storage.
    enqueue  = function(stock, itemID, qty)
        return HDG.BuyQueue:Enqueue({ { index = stock.index, itemID = itemID, qty = qty,
                                        costs = stock.costs, name = stock.name } })
    end,
    opened   = function() end,   -- the open vendor's wallet is kept already
    closed   = function() end,
    shut     = function(actionType)
        return actionType == HDG.Constants.ACTIONS.MERCHANT_SET_STATE and not HDG.Store:GetState().session.merchant.open
    end,
    xOptsOut = true,
    noteKey  = false,
    goneKey  = "QTYPICKER_GONE",
    xRecipe  = "QtyPickerClose",
}

-- The rows of the active list, as QP.ListWant reads them.
local function _activeListRows(state)
    local rows = {}
    for _, e in ipairs(HDG.Selectors:Call("shopping.activeListEntries", state, {})) do rows[#rows + 1] = { entry = e } end
    return rows
end

-- The house editor's catalog (12.2): right-click a card in the house editor
-- window (HouseEditorCompanion). The editor hides UIParent while it is open
-- (Blizzard_HouseEditor: a "full" panel), so the dialog sits on the editor's
-- frame, beside HDG's window.
QP.CATALOG = {
    -- The price is read again at Buy, as at a vendor: it can stop being offered.
    stock    = function(itemID)
        local row = HDG.HousingCatalogObserver:GetRow(itemID)   -- exception(nullable): catalog cold
        local info = row and HDG.HousingCatalogObserver:BuyFromUIInfo(row.decorID)   -- exception(nullable): not offered
        if not info then return nil end
        return { decorID = row.decorID, name = row.name, icon = row.iconTexture,
                 costs = HDG.MerchantObserver:BuyInfoCosts(info) }
    end,
    listWant = function(state, itemID) return QP.ListWant(_activeListRows(state), itemID) end,
    parent   = function() return _G.HouseEditorFrame end,
    place    = function(f)
        f:ClearAllPoints()
        f:SetPoint("TOPLEFT", HDG.Window:EnsureCreated("companion"), "TOPRIGHT", HDG.Constants.VENDOR_SIDEBAR_GAP, 0)
    end,
    enqueue  = function(stock, itemID, qty)
        return HDG.BuyQueue:EnqueueCatalog({ { decorID = stock.decorID, itemID = itemID, qty = qty,
                                               costs = stock.costs, name = stock.name } })
    end,
    opened   = function(stock) HDG.MerchantObserver:WatchCosts(stock.costs) end,
    closed   = function() HDG.MerchantObserver:WatchCosts(nil) end,
    shut     = function(actionType)
        return actionType == HDG.Constants.ACTIONS.PROJECTS_HOUSE_TICK and not HDG.Store:GetState().session.house.editorActive
    end,
    xOptsOut = false,
    noteKey  = "QTYPICKER_NON_REFUNDABLE",   -- Blizzard's own confirm says so
    goneKey  = "QTYPICKER_GONE_CATALOG",
    xRecipe  = "QtyPickerCloseCatalog",
}

-- ===== What it says ===========================================================
local function _text(key) return HDG.Locale:Get(key) end
local function _n(v) return _G.BreakUpLargeNumbers(v) end

-- The wallet as the picker reads it: the snapshot MerchantObserver keeps, the
-- same numbers Buy All's confirm and the vendor sidebar show. In the house
-- editor it is kept for the catalog price being weighed (MerchantObserver:WatchCosts).
local function _wallet() return HDG.Store:GetState().session.merchant.wallet end

-- "You own 13 (1 placed, 8 in bags)". The catalog counts the chest and what is placed, never
-- the bags, and some vendors' decor goes there: 8 bought at Dennia Silvertongue still read
-- "You own 5" (owner, in-game 2026-12-30).
local function _ownWords(itemID)
    local row = HDG.HousingCatalogObserver:GetRow(itemID)
    if not row then return "" end   -- exception(nullable): the catalog has not loaded
    local bags = HDG.BagObserver:GetBagCount(itemID)
    local owned = row.quantity + row.numPlaced + row.remainingRedeemable + bags
    if owned == 0 then return _text("QTYPICKER_OWN_NONE") end
    local where = {}
    if row.numPlaced > 0 then where[1] = _text("QTYPICKER_N_PLACED"):format(row.numPlaced) end
    if bags > 0 then where[#where + 1] = _text("QTYPICKER_N_IN_BAGS"):format(bags) end
    local words = _text("QTYPICKER_OWN"):format(owned)
    return #where == 0 and words or words .. " (" .. table.concat(where, ", ") .. ")"
end

-- The House Chest, named as the game names it: the raw total is its "Total
-- Decor Owned" and the count it shows is "Storage" (owner, 2026-11-06 -- players
-- can match each number to what they see in game). nil when it is not known.
local function _chest(qty)
    local owned, exempt, cap = QP.ResolveCapacity(HDG.Store:GetState())
    if cap == math.huge then return nil end
    local v = QP.Storage(owned, exempt, cap, qty)
    local isOver = v.free < 0
    return { title = _text(qty > 0 and "QTYPICKER_CHEST_AFTER" or "QTYPICKER_CHEST"), isOver = isOver,
             free = _text(isOver and "QTYPICKER_OVER" or "QTYPICKER_FREE"):format(_n(math.abs(v.free))),
             now = owned / cap, after = v.after / cap,
             total = _text("QTYPICKER_OF_CAP"):format(_n(v.after), _n(cap)),
             storage = _text("QTYPICKER_PLUS_EXEMPT"):format(_n(v.counter), _n(exempt)) }
end

local function _shortWords(spend)
    local parts = {}
    for _, e in ipairs(spend) do
        if e.short then parts[#parts + 1] = HDG.ShoppingWords.Amount(e, e.amount - e.have) end
    end
    return _text("SHOP_SHORT"):format(table.concat(parts, "  "))
end
-- "gold, Marl and Apexis Crystals", each more than half of what you hold, or nil.
local function _halfNames(spend)
    local names = {}
    for _, e in ipairs(spend) do
        if e.flagged then names[#names + 1] = e.kind == "gold" and _text("QTYPICKER_GOLD") or HDG.MerchantWallet.Name(e) end
    end
    if #names < 2 then return names[1] end
    local last = table.remove(names)
    return _text("QTYPICKER_AND"):format(table.concat(names, ", "), last)
end

-- Under a pick: how the last run stopped, why it can't be bought, or what the player should
-- know before buying. After a stop the rest of it was weighed when the run began, so its
-- warnings wait for another amount.
local function _pickLines(f, spend, chest)
    if f._isGone then return { _text(f._src.goneKey) }, true end
    if f._qty == 0 then return { _text("QTYPICKER_PICK") } end
    local lines = { f._stopLine }   -- exception(nullable): no run has stopped
    if HDG.MerchantWallet.FirstShort(spend) then
        lines[#lines + 1] = _shortWords(spend)
        return lines, true
    end
    if f._stopLine then return lines end
    if chest and chest.isOver then lines[1] = _text("QTYPICKER_STORAGE_FULL") end   -- exception(nullable): the chest is not known
    local half = _halfNames(spend)
    if half then lines[#lines + 1] = _text("QTYPICKER_HALF"):format(half) end   -- exception(nullable): nothing is over half
    return lines, true
end

-- How the run goes: waiting for the first, the time left once there is a pace,
-- or that Stop is waiting for the unit already on its way.
local function _runLine(f)
    if f._stopping then return _text("QTYPICKER_STOPPING_NOTE") end
    if f._buyDone == 0 then return _text("QTYPICKER_WAITING") end
    local eta = QP.Eta(f._firstLand, f._lastLand, f._buyDone, f._buyTotal, GetTime())
    if not eta then return "" end   -- exception(nullable): no pace yet
    return eta == 1 and _text("QTYPICKER_ETA_ONE") or _text("QTYPICKER_ETA"):format(eta)
end

-- After a whole run the amount reads 0 and still works: say so, or the dialog reads as
-- finished (Vamoose, PTR 2026-12-19).
local function _doneLines(f)
    local secs = math.max(1, math.floor(f._buyEnd - f._buyStart + 0.5))
    local took = secs == 1 and _text("QTYPICKER_BOUGHT_IN_ONE"):format(f._buyDone) or _text("QTYPICKER_BOUGHT_IN"):format(f._buyDone, secs)
    return { took, _text("QTYPICKER_BUY_MORE") }
end

local function _statusLines(f, spend, chest)
    if f._buying then return { _runLine(f) } end
    if f._done then return _doneLines(f) end
    return _pickLines(f, spend, chest)
end

local function _haveWords(costs)
    local have = {}
    for i, e in ipairs(QP.Spend(costs, 1, _wallet())) do have[i] = HDG.ShoppingWords.Amount(e, e.have) end
    return _text("QTYPICKER_HAVE"):format(table.concat(have, "  "))
end

local function _said(f)
    local Amounts, costs = HDG.ShoppingWords.Amounts, f._stock.costs
    local isPick = not (f._buying or f._done)
    local spend  = QP.Spend(costs, f._qty, _wallet())
    local chest  = _chest(isPick and f._qty or 0)   -- during and after a run: as it stands, each unit counted as it lands
    local lines, isWarning = _statusLines(f, spend, chest)
    return {
        each = _text("SHOP_EACH"):format(Amounts(costs, 1)), own = _ownWords(f._itemID), chest = chest,
        shownQty = f._buying and f._buyTotal - f._buyDone or f._qty, qty = f._qty,
        isPick = isPick, isBuying = f._buying, isDone = f._done, isStopping = f._stopping, done = f._buyDone, total = f._buyTotal,
        max = QP.MaxQty(HDG.MerchantWallet.MaxAffordable(costs, _wallet())),
        listWant = f._src.listWant(HDG.Store:GetState(), f._itemID),
        lines = table.concat(lines, "\n"), isWarning = isWarning,
        buyText = f._qty > 0 and _text("QTYPICKER_BUY_FOR"):format(f._qty, Amounts(costs, f._qty)) or _text("QTYPICKER_BUY"),
        canBuy = not f._isGone and QP.CanBuy(f._qty, spend), have = _haveWords(costs),
    }
end

function QP:_Paint() HDG.QuantityPickerView.Paint(self._frame, _said(self._frame)) end

-- ===== An amount ==============================================================
-- Another amount: after a whole run it starts the next pick from 0. The counters used to stay
-- dead until the dialog was opened again (Vamoose, PTR 2026-12-19: after buying some, the
-- counters would not change for another buy). 0 is a field with nothing in it.
function QP:_SetQty(n)
    local f = self._frame
    if f._buying then return end
    f._done, f._isGone, f._stopLine = false, false, nil
    f._qty = n
    self:_Paint()
end
function QP:_Step(by) self:_SetQty(QP.Clamp(self._frame._qty + by)) end
-- Leaving the field with nothing in it: one, as the dialog opens.
function QP:_FieldLeft()
    if self._frame._qty == 0 and not self._frame._done then self:_SetQty(1) end
end

-- ===== Closing ================================================================
-- Any real hide stops a run: Cancel, the X, ESC, the vendor closing, or another
-- window closing this one (UISpecialFrames) -- a run nobody can see or stop must
-- not carry on. Hiding the whole UI (Alt+Z) fires OnHide too, but leaves the
-- window's own shown flag set; a run carries on through that.
-- A closed dialog: stop its run, end its watch. Safe to run twice.
local function _teardown(f)
    if HDG.BuyQueue:IsRunning() then HDG.BuyQueue:Cancel("picker closed") end
    f:SetScript("OnUpdate", nil)
    f._buying, f._done, f._stopping = false, false, false
    f._src.closed()
end
function QP._OnHide(f)
    if not f:IsShown() then _teardown(f) end
end

-- Hide() fires OnHide only on a dialog that was showing. One sitting on the
-- house editor's frame was hidden with it when the editor closed, OnHide came
-- while its own flag still read shown, and this Hide() fires nothing -- so the
-- close tears down itself rather than leaving it to _OnHide.
function QP:_Close()
    local f = self._frame
    f:Hide()
    _teardown(f)
end

-- X = "not at this vendor". Cancel dismisses THIS purchase and the picker comes
-- back on the next right-click; the X stands the picker down until the vendor is
-- reopened, so a player who wants Blizzard's one-at-a-time buying can have it
-- without turning the feature off in Settings. Its tooltip says so: the meaning
-- stays (owner, 2026-11-06), and hovering is where a player can find it.
function QP:_CloseByX()
    if self._frame._src.xOptsOut then self._optedOut = true end
    self:_Close()
end

-- ===== A run ==================================================================
-- Landing times for the ETA, taken when the landed count rises.
local function _noteLanding(f, landed)
    if landed <= f._buyDone then return end
    local now = GetTime()
    f._firstLand = f._firstLand or now   -- exception(nullable): unset until the first landing
    f._lastLand  = now
end

-- Your own Stop, said as such: "then stopped: stopped by user" read the word
-- twice (owner, in-game 2026-11-06). A Stop's reason stands through the
-- drain, so a stall while it waited still reads as yours.
local function _stopLine(f)
    if f._userStopped then return _text("QTYPICKER_YOU_STOPPED"):format(f._buyDone, f._buyTotal) end
    return _text("QTYPICKER_STOPPED"):format(f._buyDone, f._buyTotal, HDG.BuyQueue:LastStopReason())
end

-- When the run ends the tally comes from the QUEUE, not from f._buyDone: that
-- cache is fed by progress dispatches, and one missed dispatch was permanent --
-- a run the queue counted 5 of 5 displayed 4, then offered to buy it again.
-- A run stopped or stalled part-way stays open with the REMAINING count, so one
-- more Buy click continues from here; only a whole one closes itself.
local function _finish(f)
    f:SetScript("OnUpdate", nil)
    f._buyEnd = GetTime()
    f._buyDone, f._buyTotal = HDG.BuyQueue:LastResult()
    f._buying, f._stopping, f._done = false, false, f._buyDone >= f._buyTotal
    f._qty = f._buyTotal - f._buyDone
    if not f._done then f._stopLine = _stopLine(f) end
    QP:_Paint()
    if f._done and HDG.Store:GetState().account.config.merchantQtyPickerAutoClose then QP:_Close() end
end

-- From MERCHANT_BUY_PROGRESS.
function QP:_OnProgress()
    local f = self._frame
    if not f._buying then return end
    local b = HDG.Store:GetState().session.merchant.buying
    if not b then return _finish(f) end   -- exception(nullable): nil once the run has ended
    _noteLanding(f, b.done)
    f._buyDone, f._buyTotal = b.done, b.total
    self:_Paint()
end

-- The line repaints a few times a second so the time left counts down between landings.
local STATUS_SECS = 0.25
local function _onUpdate(f, dt)
    f._acc = f._acc + dt
    if f._acc < STATUS_SECS then return end
    f._acc = 0
    HDG.QuantityPickerView.PaintLines(f, _runLine(f), false)
end
local function _enterBuying(f)
    f._buying, f._stopping, f._userStopped, f._buyTotal, f._buyDone = true, false, false, f._qty, 0
    f._buyStart, f._buyEnd, f._firstLand, f._lastLand, f._stopLine, f._acc = GetTime(), nil, nil, nil, nil, 0
    HDG.QuantityPickerView.LeaveField(f)
    f:SetScript("OnUpdate", _onUpdate)
    QP:_OnProgress()   -- the first count at once
end

-- Stop sends nothing more, but the unit already sent still lands (BuyQueue
-- Cancel), so the run may go on a moment: say so, and take no second click.
function QP:_Stop()
    local f = self._frame
    f._userStopped = true
    HDG.BuyQueue:Cancel("stopped by user")
    if not HDG.BuyQueue:IsRunning() then return end   -- ended at once; _OnProgress has the result
    f._stopping = true
    self:_Paint()
end

function QP:_Buy()
    local f = self._frame
    -- The slot is read now, not when the dialog opened: a filter or page change
    -- while it was open moves the item to another index, and buying by the old
    -- one bought whatever sat there.
    local stock = f._src.stock(f._itemID)
    if not stock then   -- exception(nullable): the item can leave the vendor's list while the dialog is open
        f._isGone = true
        return self:_Paint()
    end
    -- Refused now though Buy was live (the wallet moved since the last repaint):
    -- repaint, which greys Buy and names the reason.
    if not QP.CanBuy(f._qty, QP.Spend(stock.costs, f._qty, _wallet())) then return self:_Paint() end
    local ok, why = f._src.enqueue(stock, f._itemID, f._qty)
    if not ok then HDG.Log:Warn("merchant_buy", why); return end   -- reject: stay open to adjust
    _enterBuying(f)
end

-- ===== Open ===================================================================
-- Opens on what the active list still wants here, else on 1: nobody opens this dialog to buy
-- nothing.
local function _open(itemID, src)
    if HDG.BuyQueue:IsRunning() then return end   -- a buy is mid-flight; keep its picker
    local stock = src.stock(itemID)
    if not stock then return end          -- exception(nullable): slot vanished (page change) between right-click and open
    QP._frame = QP._frame or HDG.QuantityPickerView.Build()   -- exception(nullable): built on the first open
    local f = QP._frame
    f._src, f._itemID, f._stock = src, itemID, stock
    f._buying, f._done, f._stopping, f._isGone, f._stopLine = false, false, false, false, nil
    f:SetScript("OnUpdate", nil)
    f:SetParent(src.parent())
    f:SetFrameStrata("DIALOG")   -- set again: a new parent can carry its own strata
    src.opened(stock)
    src.place(f)
    f._qty = QP.Clamp(src.listWant(HDG.Store:GetState(), itemID))
    HDG.QuantityPickerView.PaintItem(f, itemID, stock, src)
    QP:_Paint()
    f:Show()
end

-- At the vendor: a right-click on a decor merchant row (MerchantObserver), or the sidebar.
function QP:Open(itemID) _open(itemID, QP.VENDOR) end

-- In the house editor (12.2): a right-click on a card HDG can buy from the catalog.
function QP:OpenCatalog(itemID) _open(itemID, QP.CATALOG) end

-- What an open dialog shows moves under it: the wallet as the run spends it ("You have"
-- stayed at the run's start while the vendor window showed the gold going, owner in-game
-- 2026-11-06), the chest and what you own a moment after each landing, the list as what it
-- wanted arrives.
local A = HDG.Constants.ACTIONS
local REPAINTS = { [A.MERCHANT_WALLET_SET] = true, [A.HOUSE_CAPACITY_CACHED] = true,
                   [A.COLLECTION_CATALOG_ROW_COUNTS_UPDATED] = true, [A.SHOPPING_ITEM_PURCHASED] = true }
HDG.Store:Subscribe(function(actionType)
    local f = QP._frame
    if not (f and f:IsShown()) then return end   -- exception(nullable): not opened yet
    if actionType == A.MERCHANT_BUY_PROGRESS then QP:_OnProgress()
    elseif REPAINTS[actionType] then QP:_Paint()
    elseif f._src.shut(actionType) then QP:_Close() end
end)
