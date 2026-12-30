-- HDGR_Selectors_Goblin.lua
-- ============================================================================
-- Goblin's table: where the prices come from, the columns, the decor in order, the box of the
-- one that is opened, and the export. The filters and what they leave are
-- HDGR_Selectors_GoblinFilters.lua's; how it is drawn, HDGR_Controller_GoblinRows.lua's.

HDG = HDG or {}
local Selectors = HDG.Selectors
local C  = HDG.Constants
local P  = C.GOBLIN_STAGE
local RM = HDG.RecipeModels
local W  = HDG.CraftWords

local UI_PATH = "session.ui.mogul.goblin"

local _shortMoney = HDG.Format.ShortMoney

local function _text(key) return HDG.Locale:Get(key) end

-- Green for a gain, red for a loss, plain for what is not known.
local function _gain(text, figure)
    if figure == nil then return text end   -- exception(nullable): a price in it is missing
    return HDG.Theme:StateLabel(figure < 0 and "error" or "success", text)
end
-- A share of the price, whole. A craft that costs far more than it brings says only that.
local function _percent(share)
    if share == nil then return "?" end   -- exception(nullable): a price in it is missing
    if share <= -1000 then return "<-999%" end
    return ("%d%%"):format(math.floor(share + 0.5))
end
HDG.GoblinWords = { Gain = _gain, Percent = _percent }

-- A yes or no built on other selectors: fn(read).
local function _flag(name, calls, fn)
    Selectors:Register("goblin." .. name, {
        calls = calls,
        fn = function(state, ctx) return fn(function(call) return Selectors:Call(call, state, ctx) end) end,
    })
end

-- ===== Where the prices come from =============================================
-- As HDG.PriceSource looks for them: the source picked while it is still there, else TSM, then
-- Auctionator, then our own scan.

local LOADED = { TSM = "tsmLoaded", Auctionator = "auctionatorLoaded" }
local SOURCES = { "Auto", "Auctionator", "TSM", "Direct" }

Selectors:Register("goblin.pickedSource", {
    reads = { "account.config.preferredPriceAddon", "session.prices.tsmLoaded", "session.prices.auctionatorLoaded" },
    fn = function(state)
        local picked = state.account.config.preferredPriceAddon
        if not picked or LOADED[picked] and not state.session.prices[LOADED[picked]] then return "Auto" end   -- exception(nullable): nil is Auto
        return picked
    end,
})
Selectors:Register("goblin.usedSource", {
    reads = { "session.prices.tsmLoaded", "session.prices.auctionatorLoaded" }, calls = { "goblin.pickedSource" },
    fn = function(state, ctx)
        local picked, prices = Selectors:Call("goblin.pickedSource", state, ctx), state.session.prices
        if picked ~= "Auto" then return picked end
        return prices.tsmLoaded and "TSM" or prices.auctionatorLoaded and "Auctionator" or "Direct"
    end,
})
for _, source in ipairs(SOURCES) do
    _flag("isSource_" .. source, { "goblin.pickedSource" }, function(read) return read("goblin.pickedSource") == source end)
end
_flag("isTSMActive", { "goblin.usedSource" }, function(read) return read("goblin.usedSource") == "TSM" end)
_flag("isOwnScan", { "goblin.usedSource" }, function(read) return read("goblin.usedSource") == "Direct" end)

Selectors:DefinePath("goblin.hasTSM", "session.prices.tsmLoaded")
Selectors:DefinePath("goblin.hasAuctionator", "session.prices.auctionatorLoaded")

local USED_NAME = { TSM = "GOB_SRC_TSM", Auctionator = "GOB_SRC_AUCTIONATOR", Direct = "GOB_SRC_OURS" }
Selectors:Register("goblin.autoText", {
    reads = { "account.config.locale", "session.prices.tsmLoaded", "session.prices.auctionatorLoaded" },
    fn = function(state)
        local prices = state.session.prices
        local used = prices.tsmLoaded and "TSM" or prices.auctionatorLoaded and "Auctionator" or "Direct"
        return _text("GOB_SRC_AUTO"):format(_text(USED_NAME[used]))
    end,
})

-- ----- Our own scan -----

Selectors:DefinePath("goblin.canScan", "session.prices.isAHOpen")
Selectors:DefinePath("goblin.isScanning", "session.prices.scanning")
_flag("isNotScanning", { "goblin.isScanning" }, function(read) return not read("goblin.isScanning") end)
Selectors:Register("goblin.scanPart", {
    reads = { "session.prices.scanFound", "session.prices.scanTotal" },
    fn = function(state)
        local prices = state.session.prices
        return prices.scanTotal > 0 and prices.scanFound / prices.scanTotal or 0
    end,
})
-- "Scanned 3h ago"; "Listed: scanned 3h ago" while another addon has the prices, and the scan
-- fills only that column. While one runs, how far it is.
Selectors:Register("goblin.scanText", {
    reads = { "account.config.locale", "account.prices.directCacheTime", "session.prices.scanning",
              "session.prices.scanFound", "session.prices.scanTotal" },
    calls = { "goblin.isOwnScan" },
    fn = function(state, ctx)
        local prices, at = state.session.prices, state.account.prices.directCacheTime
        if prices.scanning then return _text("GOB_SCAN_PROGRESS"):format(prices.scanFound, prices.scanTotal) end
        local key = Selectors:Call("goblin.isOwnScan", state, ctx) and "GOB_SCANNED" or "GOB_LISTED_SCANNED"
        if not at then return _text(key .. "_NEVER") end   -- exception(nullable): never scanned
        return _text(key):format(HDG.Format.RelativeTime(_G.time() - at))   -- exception(boundary): the wall clock, for "how long ago"
    end,
})

-- ----- No prices at all -----
-- A table of question marks helps nobody: until the first scan is in, what to do stands in its
-- place, unless another addon has the prices.

Selectors:Register("goblin.isGated", {
    reads = { "account.prices.directCacheTime" }, calls = { "goblin.isOwnScan" },
    fn = function(state, ctx)
        return state.account.prices.directCacheTime == nil and Selectors:Call("goblin.isOwnScan", state, ctx)
    end,
})
_flag("hasTable", { "goblin.isGated" }, function(read) return not read("goblin.isGated") end)
for name, keys in pairs({ gateTitle = { "GOB_GATE_TITLE", "GOB_GATE_BUSY_TITLE" }, gateText = { "GOB_GATE_TEXT", "GOB_GATE_BUSY_TEXT" } }) do
    Selectors:Register("goblin." .. name, {
        reads = { "account.config.locale", "session.prices.scanning" },
        fn = function(state) return _text(state.session.prices.scanning and keys[2] or keys[1]) end,
    })
end
Selectors:Register("goblin.canUseAddon", {   -- neither is installed, so one would help
    reads = { "session.prices.tsmLoaded", "session.prices.auctionatorLoaded", "session.prices.scanning" },
    fn = function(state)
        local prices = state.session.prices
        return not (prices.scanning or prices.tsmLoaded or prices.auctionatorLoaded)
    end,
})

-- ===== The columns ============================================================

local COLUMN = {}
for _, column in ipairs(C.GOBLIN_COLUMNS) do COLUMN[column.id] = column end

-- { col, dir }: TSM's columns can go while the table is sorted by one, and then it is by profit.
Selectors:Register("goblin.sort", {
    memoized = true,
    reads = { UI_PATH .. ".sortCol", UI_PATH .. ".sortDir" }, calls = { "goblin.isTSMActive" },
    fn = function(state, ctx)
        local ui = state.session.ui.mogul.goblin
        if COLUMN[ui.sortCol].isTSM and not Selectors:Call("goblin.isTSMActive", state, ctx) then return { col = "profit", dir = "desc" } end
        return { col = ui.sortCol, dir = ui.sortDir }
    end,
})

-- What the table's head shows, from the left: { id, label, tip, width, isTSM, isText, dir? }, and
-- the action a click on it dispatches.
Selectors:Register("goblin.head", {
    memoized = true,
    reads = { "account.config.locale" }, calls = { "goblin.isTSMActive", "goblin.sort" },
    fn = function(state, ctx)
        local isTSM, sort, columns = Selectors:Call("goblin.isTSMActive", state, ctx), Selectors:Call("goblin.sort", state, ctx), {}
        for _, column in ipairs(C.GOBLIN_COLUMNS) do
            if isTSM or not column.isTSM then
                columns[#columns + 1] = { id = column.id, label = _text(column.label), tip = _text(column.label .. "_TIP"), width = isTSM and column.tight or column.width,
                                          isTSM = column.isTSM, isText = column.isText, dir = column.id == sort.col and sort.dir or nil }
            end
        end
        return { columns = columns, isTSM = isTSM, action = "GOBLIN_SET_SORT" }
    end,
})

-- ===== The decor, in order ====================================================

-- By a column; what has nothing to say there stands last whichever way it goes, and a tie goes
-- by name.
local function _sorter(field, dir)
    local function byName(a, b)
        if a.name ~= b.name then return a.name < b.name end
        return a.itemID < b.itemID
    end
    return function(a, b)
        local x, y = a[field], b[field]
        if x == y then return byName(a, b) end
        if x == nil or y == nil then return y == nil end
        if dir == "asc" then return x < y end
        return x > y
    end
end
HDG.GoblinWords.Sorter = _sorter
Selectors:Register("goblin.rows", {
    memoized = true,
    calls = { "goblin.shown", "goblin.sort" },
    fn = function(state, ctx)
        local sort, out = Selectors:Call("goblin.sort", state, ctx), {}
        for i, m in ipairs(Selectors:Call("goblin.shown", state, ctx)) do out[i] = m end
        table.sort(out, _sorter(COLUMN[sort.col].field, sort.dir))
        return out
    end,
})
_flag("isBlank", { "goblin.isGated", "goblin.hasShown" }, function(read) return not read("goblin.isGated") and not read("goblin.hasShown") end)
_flag("canExport", { "goblin.isGated", "goblin.hasShown" }, function(read) return not read("goblin.isGated") and read("goblin.hasShown") end)

-- ===== The opened decor's box =================================================

-- Its row, while it is listed: a filter that hides it shuts the box.
Selectors:Register("goblin.opened", {
    memoized = true,
    reads = { UI_PATH .. ".expandedItemID" }, calls = { "goblin.shown", "goblin.isGated" },
    fn = function(state, ctx)
        local itemID = state.session.ui.mogul.goblin.expandedItemID
        if not itemID or Selectors:Call("goblin.isGated", state, ctx) then return false end   -- exception(nullable): none is open
        for _, m in ipairs(Selectors:Call("goblin.shown", state, ctx)) do
            if m.itemID == itemID then return m end
        end
        return false
    end,
})
_flag("isBoxOpen", { "mogul.isSubView_goblin", "goblin.opened" }, function(read)
    return read("mogul.isSubView_goblin") and read("goblin.opened") ~= false
end)

-- A selector of the opened decor: fn(m, state, ctx), and what it says while none is open.
local function _ofBox(name, blank, spec)
    local calls = { "goblin.opened" }
    for _, call in ipairs(spec.calls or {}) do calls[#calls + 1] = call end   -- exception(optional): some need only the row
    Selectors:Register("goblin.box." .. name, {
        memoized = spec.memoized, reads = spec.reads, calls = calls,
        fn = function(state, ctx)
            local m = Selectors:Call("goblin.opened", state, ctx)
            if not m then return blank end
            return spec.fn(m, state, ctx)
        end,
    })
end

_ofBox("name", "", { fn = function(m) return m.name end })
_ofBox("facts", "", {
    reads = { "account.config.locale", "account.config.scheme" }, calls = { "recipeSources.models" },
    fn = function(m, state, ctx) return RM.CraftFacts(m, Selectors:Call("recipeSources.models", state, ctx), HDG.Theme:ExpansionCode(m.expansion)) end,
})
_ofBox("known", "", {
    reads = { "account.config.locale", "account.config.scheme" }, calls = { "recipes.knowledge" },
    fn = function(m, state, ctx) return RM.KnownLine(Selectors:Call("recipes.knowledge", state, ctx), m.itemID) end,
})
_ofBox("scene", nil, { memoized = true, fn = function(m) return { itemID = m.itemID, workshop = m.profession } end })
_ofBox("queuedText", "", { fn = function(m) return tostring(m.queued) end })
_ofBox("isQueued", false, { fn = function(m) return m.queued > 0 end })
_ofBox("isNotQueued", false, { fn = function(m) return m.queued == 0 end })

-- ----- The sum -----
-- Lines of { label, value, isTotal? }: what a sale brings, what it costs, what is left.

local function _less(copper) return copper and "-" .. _shortMoney(copper) or "?" end   -- exception(nullable): no price
_ofBox("sum", {}, {
    memoized = true, reads = { "account.config.locale", "account.config.scheme" },
    fn = function(m)
        local cut = m.sellPrice and m.sellPrice - HDG.PriceSource:AfterCut(m.sellPrice)   -- exception(nullable): no price
        return { { label = _text("GOB_COL_SELL"), value = _shortMoney(m.sellPrice) },
                 { label = _text("GOB_AH_CUT"), value = _less(cut) },
                 { label = _text("GOB_COL_COST"), value = _less(m.materialCost) },
                 { label = _text("GOB_COL_PROFIT"), value = _gain(_shortMoney(m.profit), m.profit), isTotal = true } }
    end,
})
_ofBox("more", {}, {
    memoized = true, reads = { "account.config.locale", "account.config.scheme" },
    fn = function(m)
        local listed = m.ahQty and tostring(m.ahQty) or "-"   -- exception(nullable): no scan has read it
        if m.myListedQty then listed = listed .. ", " .. W.Ok(_text("GOB_N_YOURS"):format(m.myListedQty)) end
        return { { label = _text("GOB_COL_MARGIN"), value = _percent(m.margin) },
                 { label = _text("GOB_COL_PER"), value = _shortMoney(m.lumberValue) },
                 { label = _text("GOB_COL_LISTED"), value = listed } }
    end,
})

-- ----- Its materials -----
-- material = { kind, key, itemID, icon, name, have, need, cost?, isLumber }; on the Optimizer
-- `hidesCost` too: its box says elsewhere what there is to buy.

local IS_LUMBER = {}
for _, lumber in ipairs(C.LUMBER_DATA) do IS_LUMBER[lumber.id] = true end

local function _material(itemID, baked, need)
    local price = HDG.PriceSource:GetItemPrice(itemID)   -- exception(nullable): no price source knows this material
    return { kind = "material", key = "m:" .. itemID, itemID = itemID, icon = HDG.ItemNameResolver:ResolveIcon(itemID),
             name = W.NameOf(itemID, baked), have = HDG.BagObserver:GetCounts()[itemID], need = need,
             cost = price and price * need, isLumber = IS_LUMBER[itemID] == true }
end
-- The lumber, then the dearest; what has no price last.
local function _byCost(a, b)
    if a.isLumber ~= b.isLumber then return a.isLumber end
    if a.cost == b.cost then return a.itemID < b.itemID end
    if a.cost == nil or b.cost == nil then return b.cost == nil end
    return a.cost > b.cost
end
HDG.GoblinWords.Material, HDG.GoblinWords.MaterialOrder = _material, _byCost
_ofBox("materials", {}, {
    memoized = true,
    reads = { "account.prices", "account.config.preferredPriceAddon", "session.resolvers.prices.tick", "session.resolvers.bag.tick",
              "session.itemNames.names", "session.resolvers.staticData.tick" },
    calls = { "recipes.db" },
    fn = function(m, state, ctx)
        local out = {}
        for itemID, reagent in pairs(Selectors:Call("recipes.db", state, ctx)[m.itemID].reagents) do out[#out + 1] = _material(itemID, reagent.name, reagent.qty) end
        table.sort(out, _byCost)
        return out
    end,
})
_ofBox("shortText", "", {
    reads = { "account.config.locale", "account.config.scheme" }, calls = { "goblin.box.materials" },
    fn = function(_, state, ctx)
        local short = #W.ShortOf(Selectors:Call("goblin.box.materials", state, ctx))
        return short == 0 and W.Ok(_text("REC_HAVE_ALL")) or W.Low(W.Many("REC_SHORT", short))
    end,
})

-- ===== How high it all stands =================================================

-- The search and the menus, the table, the opened decor's box. The table ends on a whole row,
-- and the box takes what is over.
Selectors:Register("goblin.gridRows", {
    memoized = true, calls = { "goblin.filterActive", "goblin.isBoxOpen", "goblin.isTSMActive" },
    fn = function(state, ctx)
        local head = P.HEAD + (Selectors:Call("goblin.filterActive", state, ctx) and P.CHIPS or 0)
        if not Selectors:Call("goblin.isBoxOpen", state, ctx) then return { head, "fill", P.PAD - P.GAP } end
        local labels = Selectors:Call("goblin.isTSMActive", state, ctx) and P.LABELS_TSM or P.LABELS
        local room   = P.ROOM - head - 2 * P.GAP - P.TABLE_TOP - labels
        local list   = math.floor((room - P.BOX_TOP - P.BOX - P.PAD) / P.ROW) * P.ROW
        return { head, "fill", room - list }
    end,
})

-- ===== CSV export ===========================================================
-- Restores the export HDG classic shipped on the Goblin tab (armaniko,
-- CurseForge 2026-08-12). Donor: archive/HousingDecorGuide_v2.45/UI/Tabs/
-- HDG_GoblinTab.lua GenerateCSV(). The donor's 18 columns keep their names and
-- their order so a sheet built against the old export still lines up; the five
-- columns the rewrite's table gained since are appended AFTER them.

-- Copper -> "g.ss.cc". Deliberately not HDG.Format.Gold: that bakes |cff colour
-- codes, which a spreadsheet imports as literal text.
local function _csvGold(copper)
    if not copper then return "" end  -- exception(nullable): no price known for this item
    -- Split the sign off first. Lua's % takes the sign of the DIVISOR, so on a
    -- negative the floor and the remainder disagree and -123456 formatted as
    -- "-13.65.44" instead of "-12.34.56". profit = sellPrice - materialCost is
    -- unclamped, so every loss-making row -- the ones this export exists to
    -- surface -- was wrong (review 2026-08-23).
    local sign = copper < 0 and "-" or ""
    local c    = math.abs(copper)
    return sign .. ("%d.%02d.%02d"):format(
        math.floor(c / 10000), math.floor((c % 10000) / 100), c % 100)
end

local function _csvPct(v)
    if not v then return "" end  -- exception(nullable): margin needs a sell price
    return ("%.1f"):format(v)
end

-- TSM ships saleRate per-mille (rate x1000); the Rate column divides by 10 to
-- show a percent. Export the percent, so a value in the sheet means the same
-- thing as the value on screen.
local function _csvSaleRate(v)
    if not v then return "" end  -- exception(nullable): needs TSM loaded
    return ("%.1f"):format(v / 10)
end

-- Quote only when the value contains something that would break a field.
-- The donor quoted on comma alone, which emitted malformed CSV for a name
-- carrying a doubled quote; widening it changes nothing for ordinary names.
local function _csvText(s)
    s = tostring(s):gsub('"', '""')
    if s:find('[,"\n]') then return '"' .. s .. '"' end
    return s
end

local _lumberNameByID
local function _lumberName(id)
    if not id then return "" end  -- exception(nullable): recipe uses no lumber
    if not _lumberNameByID then
        _lumberNameByID = {}
        for _, l in ipairs(HDG.Constants.LUMBER_DATA) do _lumberNameByID[l.id] = l.name end
    end
    -- Strict: row.lumberType is only ever set from this same table (Goblin's
    -- _lumberSet), so a miss here is drift we want to see.
    return _lumberNameByID[id]
end

local CSV_HEADER = table.concat({
    "Name", "ItemID", "Profession", "Expansion", "Quality", "LumberType",
    "LumberQty", "LumberValuePer", "LumberValueTotal", "MaterialCost",
    "SellPrice", "Profit", "Margin%", "RegionAvg", "TSMMargin%",
    "KnownByPlayer", "KnownByAlts", "PriceSource",
    -- Added since the donor; the table shows these today.
    "TSMMin", "TSMMarket", "SaleRate", "SoldPerDay", "AHQty",
}, ",")

-- Exports exactly what the table is showing -- filtered and sorted -- because
-- "send this list to someone" is the whole point of the feature.
Selectors:Register("goblin.csv", {
    calls = { "goblin.rows", "recipes.knowledge" },   -- recipes.knowledge: KnownByPlayer / KnownByAlts
    fn = function(state, ctx)
        local rows    = Selectors:Call("goblin.rows", state, ctx)
        local known   = Selectors:Call("recipes.knowledge", state, ctx)
        local out     = { CSV_HEADER }
        for i = 1, #rows do
            local r   = rows[i]
            local lumberTotal = ""
            if r.lumberValue and r.lumberQty then
                lumberTotal = _csvGold(r.lumberValue * r.lumberQty)
            end
            out[#out + 1] = table.concat({
                _csvText(r.name),
                r.itemID,
                _csvText(r.profession),
                _csvText(r.expansion),
                -- Quality: the rewrite carries no quality for a crafted recipe --
                -- not on the row, not in HDGR_DecorDB, not resolved anywhere. The
                -- column holds its place rather than shipping an invented value.
                "",
                _csvText(_lumberName(r.lumberType)),
                r.lumberQty,
                _csvGold(r.lumberValue),
                lumberTotal,
                _csvGold(r.materialCost),
                _csvGold(r.sellPrice),
                _csvGold(r.profit),
                _csvPct(r.margin),
                _csvGold(r.tsmRegion),
                _csvPct(r.tsmPct),
                known.mine[r.itemID] and "Yes" or "No",
                known.alts[r.itemID] and "Yes" or "No",   -- an alt knows it, whether or not you do
                _csvText(r.priceSource or ""),  -- exception(nullable): no price -> no source
                _csvGold(r.tsmMin),
                _csvGold(r.tsmMarket),
                _csvSaleRate(r.saleRate),
                -- Raw units/realm/day: the column compacts big numbers for
                -- width ("1.2k"), which a spreadsheet cannot add up.
                r.soldPerDay or "",  -- exception(nullable): needs TSM loaded
                r.ahQty or "",  -- exception(nullable): no Direct scan for this item
            }, ",")
        end
        return table.concat(out, "\n") .. "\n"
    end,
})
