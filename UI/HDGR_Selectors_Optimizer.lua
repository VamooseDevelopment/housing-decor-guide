-- HDGR_Selectors_Optimizer.lua
-- ============================================================================
-- The Optimizer: its settings, the plan (mogul.plan) as a table whose rows add up, who makes
-- what, the lumber it uses, what it makes you buy, and the box of the decor that is opened.
-- How it is drawn is HDGR_Controller_OptimizerRows.lua's.

HDG = HDG or {}
local Selectors = HDG.Selectors
local C  = HDG.Constants
local RM = HDG.RecipeModels
local W  = HDG.CraftWords
local Words = HDG.GoblinWords

local SETTINGS = "account.ui.optimizer"
local UI_PATH  = "session.ui.mogul.optimizer"
local FEW      = C.GOBLIN_STAGE.FEW_LISTED

local _money = HDG.Format.ShortMoney   -- "?" for what is not known
local function _text(key) return HDG.Locale:Get(key) end
local function _number(n) return BreakUpLargeNumbers(n) end

local LUMBER = {}
for _, lumber in ipairs(C.LUMBER_DATA) do LUMBER[lumber.id] = lumber end

-- A yes or no built on other selectors: fn(read).
local function _flag(name, calls, fn)
    Selectors:Register("optimizer." .. name, {
        calls = calls,
        fn = function(state, ctx) return fn(function(call) return Selectors:Call(call, state, ctx) end) end,
    })
end

-- A sum whose part is unknown is unknown.
local function _plus(sum, part)
    if sum == nil or part == nil then return nil end   -- exception(nullable): a price in it is missing
    return sum + part
end
local function _minus(a, b)
    if a == nil or b == nil then return nil end   -- exception(nullable): a price in it is missing
    return a - b
end
local function _times(n, each) return each and n * each end   -- exception(nullable): no price

-- ===== The settings ===========================================================

Selectors:DefinePath("optimizer.mode", SETTINGS .. ".mode")
_flag("isGold", { "optimizer.mode" }, function(read) return read("optimizer.mode") == "profit" end)
_flag("isNew", { "optimizer.mode" }, function(read) return read("optimizer.mode") == "collection" end)
Selectors:DefineEnum("optimizer.isView", SETTINGS .. ".viewMode", { "char", "account" })

-- What only a plan for gold goes by: unlit, and greyed, in one for new decor.
local function _goldSetting(name, key, value)
    Selectors:Register("optimizer." .. name, {
        reads = { SETTINGS .. "." .. key }, calls = { "optimizer.isGold" },
        fn = function(state, ctx) return Selectors:Call("optimizer.isGold", state, ctx) and state.account.ui.optimizer[key] == value end,
    })
end
_goldSetting("countsCost", "optimizeBy", "lumberPlusMats")
_goldSetting("ignoresCost", "optimizeBy", "lumberOnly")
for _, mode in ipairs({ "off", "cap", "smooth" }) do _goldSetting("isSupply_" .. mode, "supplyMode", mode) end
_goldSetting("savesLumber", "frugal", true)
_goldSetting("wantsListed", "fewListed", true)

-- How many are listed is our own scan's to say, so before the first one there is nothing to go by.
Selectors:Register("optimizer.canCountListed", {
    reads = { "account.prices.directCacheTime" }, calls = { "optimizer.isGold" },
    fn = function(state, ctx) return state.account.prices.directCacheTime ~= nil and Selectors:Call("optimizer.isGold", state, ctx) end,
})
_flag("skipsFew", { "optimizer.wantsListed", "optimizer.canCountListed" }, function(read)
    return read("optimizer.wantsListed") and read("optimizer.canCountListed")
end)

local NUMBER_KEY = { cap = "supplyCap", smooth = "supplyPct" }
_flag("hasNumber", { "optimizer.isGold", "optimizer.isSupply_off" }, function(read) return read("optimizer.isGold") and not read("optimizer.isSupply_off") end)
Selectors:Register("optimizer.numberText", {
    reads = { SETTINGS }, calls = { "optimizer.isGold" },
    fn = function(state, ctx)
        if not Selectors:Call("optimizer.isGold", state, ctx) then return "1" end
        local o = state.account.ui.optimizer
        local key = NUMBER_KEY[o.supplyMode]   -- exception(nullable): any number of copies
        return key and tostring(o[key]) or ""
    end,
})
-- The setting the number is for; nil for any number of copies, and for New decor, whose "1" is
-- shown and never saved.
Selectors:Register("optimizer.numberKey", {
    reads = { SETTINGS .. ".supplyMode" }, calls = { "optimizer.isGold" },
    fn = function(state, ctx)
        if not Selectors:Call("optimizer.isGold", state, ctx) then return nil end
        return NUMBER_KEY[state.account.ui.optimizer.supplyMode]
    end,
})
Selectors:Register("optimizer.numberUnit", {
    reads = { "account.config.locale" }, calls = { "optimizer.isSupply_smooth" },
    fn = function(state, ctx) return Selectors:Call("optimizer.isSupply_smooth", state, ctx) and _text("OPT_PERCENT_A_COPY") or "" end,
})

-- ===== The plan, row by row ===================================================
-- row = { kind, itemID, name, profession, expansion, maker = { key, name, classFile }, makerName,
--         crafts, lumberID, lumber, sells, buys, profit, listed, bought = { [itemID] = qty }, why?,
--         isLoss (what is known of its cost is already more than it brings in) }
-- A row pays for what it makes you buy. What you hold goes to the rows in the plan's own order,
-- so the rows add up to the totals.

-- Who makes it: you, when you know it; else the first by name of the others who do.
local function _makerOf(x, itemID)
    if x.K.mine[itemID] then return x.you end
    return x.K.altChars[itemID][1]
end

-- What `crafts` of it still take from the Auction House, out of what is left: the cost, and what
-- of it is known when a price in it is missing.
local function _buy(score, crafts, left, bought)
    local cost, known = 0, 0
    for _, mat in ipairs(score.nonLumberMats) do
        local need = mat.qty * crafts
        local short = math.max(0, need - left[mat.id])
        if bought then left[mat.id] = math.max(0, left[mat.id] - need) end   -- exception(optional): a decor that is not in the plan takes nothing
        if short > 0 then
            if bought then bought[mat.id] = short end   -- exception(optional): as above
            cost, known = _plus(cost, _times(short, mat.unit)), known + short * (mat.unit or 0)   -- exception(nullable): nobody prices it
        end
    end
    return cost, known
end

local function _planRow(x, score, crafts, bought)
    local recipe, n = score.recipe, math.max(1, crafts)
    local maker = _makerOf(x, recipe.itemID)
    local buys, known = _buy(score, n, x.left, bought)
    return { kind = "optimizerRow", isNew = x.isNew, itemID = recipe.itemID, name = W.NameOf(recipe.itemID, recipe.name),
             profession = recipe.profession, expansion = recipe.expansion, maker = maker, makerName = maker.name,
             crafts = crafts, lumberID = score.lumberReagents[1].id, lumber = n * score.lumberCost, listed = score.listed,
             sells = _times(n, score.sellsFor), brings = _times(n, score.salePrice), buys = buys,
             profit = _minus(_times(n, score.salePrice), buys), bought = bought or {}, score = score,
             isLoss = score.salePrice ~= nil and n * score.salePrice <= known }
end

-- Why it was left out, the first of these that holds.
local function _lumberShort(score, held)
    for _, lumber in ipairs(score.lumberReagents) do
        local short = lumber.qty - held[lumber.id]
        if short > 0 then return _text("OPT_WHY_LUMBER"):format(short, LUMBER[lumber.id].shortName) end
    end
end
local function _why(x, row)
    local short = _lumberShort(row.score, x.heldLumber)
    if short then return short end
    if x.isNew then return _text("OPT_WHY_CHEAPER") end
    if row.sells == nil then return _text("OPT_WHY_NO_PRICE") end
    local listed = row.listed or 0   -- exception(nullable): the last scan did not find it
    if x.skipsFew and listed < FEW then return listed == 0 and _text("GOB_AH_NONE") or _text("OPT_WHY_FEW"):format(listed) end
    if x.countsCost and row.isLoss then return _text("OPT_WHY_LOSS") end
    return _text("OPT_WHY_BETTER")
end

local function _addUse(used, score, crafts)
    for _, lumber in ipairs(score.lumberReagents) do used[lumber.id] = (used[lumber.id] or 0) + crafts * lumber.qty end   -- exception(nullable): this kind's first use
end

Selectors:Register("optimizer.you", {
    memoized = true, reads = { "session.identity.charKey", "account.characters.*.name", "account.characters.*.classFile" },
    fn = function(state)
        local key = state.session.identity.charKey
        local char = state.account.characters[key] or {}   -- exception(boundary): before the login has said who you are
        return { key = key, name = char.name or key, classFile = char.classFile }   -- exception(nullable): a record with no name goes by its key
    end,
})

-- { rows, rest, used = { [lumberID] = qty } }
Selectors:Register("optimizer.plan", {
    memoized = true,
    reads = { "account.config.locale", "session.itemNames.names" },
    calls = { "mogul.plan", "optimizer.isNew", "optimizer.skipsFew", "optimizer.countsCost", "optimizer.you", "recipes.knowledge" },
    fn = function(state, ctx)
        local function read(name) return Selectors:Call(name, state, ctx) end
        local plan = read("mogul.plan")
        local x = { K = read("recipes.knowledge"), you = read("optimizer.you"), left = HDG.TableUtils.DeepCopy(plan.heldMats), heldLumber = plan.heldLumber, isNew = read("optimizer.isNew"),
                    skipsFew = read("optimizer.skipsFew"), countsCost = read("optimizer.countsCost") }
        local out, isPlanned = { rows = {}, rest = {}, used = {} }, {}
        for i, planned in ipairs(plan.rows) do
            out.rows[i] = _planRow(x, planned.score, planned.crafts, {})
            isPlanned[planned.recipe.itemID] = true
            _addUse(out.used, planned.score, planned.crafts)
        end
        for _, score in ipairs(plan.candidates) do
            if not isPlanned[score.recipe.itemID] then
                local row = _planRow(x, score, 0)
                row.why = _why(x, row)
                out.rest[#out.rest + 1] = row
            end
        end
        return out
    end,
})

-- ===== Who makes it ===========================================================

-- Each with crafts in the plan, the most first: { key, name, classFile, crafts, isActive }.
Selectors:Register("optimizer.makers", {
    memoized = true, reads = { UI_PATH .. ".maker" }, calls = { "optimizer.plan", "optimizer.isView_account" },
    fn = function(state, ctx)
        local out, byKey = {}, {}
        if not Selectors:Call("optimizer.isView_account", state, ctx) then return out end
        for _, row in ipairs(Selectors:Call("optimizer.plan", state, ctx).rows) do
            local entry = byKey[row.maker.key]
            if not entry then
                entry = { key = row.maker.key, name = row.maker.name, classFile = row.maker.classFile, crafts = 0,
                          isActive = row.maker.key == state.session.ui.mogul.optimizer.maker }
                byKey[row.maker.key], out[#out + 1] = entry, entry
            end
            entry.crafts = entry.crafts + row.crafts
        end
        table.sort(out, function(a, b)
            if a.crafts ~= b.crafts then return a.crafts > b.crafts end
            return a.key < b.key
        end)
        return out
    end,
})
_flag("hasMakers", { "optimizer.makers" }, function(read) return #read("optimizer.makers") > 0 end)
-- The one picked, while they still make something; false for everyone.
Selectors:Register("optimizer.maker", {
    calls = { "optimizer.makers" },
    fn = function(state, ctx)
        for _, maker in ipairs(Selectors:Call("optimizer.makers", state, ctx)) do
            if maker.isActive then return maker end
        end
        return false
    end,
})

local function _ofMaker(rows, maker)
    if not maker then return rows end
    local out = {}
    for _, row in ipairs(rows) do
        if row.maker.key == maker.key then out[#out + 1] = row end
    end
    return out
end
-- The plan as it is shown: everyone's, or the picked character's part of it.
Selectors:Register("optimizer.shown", {
    memoized = true, calls = { "optimizer.plan", "optimizer.maker" },
    fn = function(state, ctx)
        local plan, maker = Selectors:Call("optimizer.plan", state, ctx), Selectors:Call("optimizer.maker", state, ctx)
        return { rows = _ofMaker(plan.rows, maker), rest = _ofMaker(plan.rest, maker) }
    end,
})
_flag("hasPlan", { "optimizer.plan" }, function(read) return #read("optimizer.plan").rows > 0 end)
_flag("isBlank", { "optimizer.hasPlan" }, function(read) return not read("optimizer.hasPlan") end)

-- ===== The totals =============================================================

Selectors:Register("optimizer.totals", {
    memoized = true, calls = { "optimizer.shown" },
    fn = function(state, ctx)
        local sum = { crafts = 0, lumber = 0, sells = 0, brings = 0, buys = 0 }
        local rows = Selectors:Call("optimizer.shown", state, ctx).rows
        for _, row in ipairs(rows) do
            sum.crafts, sum.lumber = sum.crafts + row.crafts, sum.lumber + row.lumber
            for _, key in ipairs({ "sells", "brings", "buys" }) do sum[key] = _plus(sum[key], row[key]) end
        end
        sum.decor  = #rows
        sum.cut    = _minus(sum.sells, sum.brings)
        sum.profit = _minus(sum.brings, sum.buys)
        return sum
    end,
})
Selectors:Register("optimizer.title", {
    reads = { "account.config.locale", "account.config.scheme" }, calls = { "optimizer.totals", "optimizer.maker", "optimizer.isNew" },
    fn = function(state, ctx)
        local sum, maker = Selectors:Call("optimizer.totals", state, ctx), Selectors:Call("optimizer.maker", state, ctx)
        local title = Selectors:Call("optimizer.isNew", state, ctx) and _text("OPT_NEW_DECOR"):format(sum.crafts)
            or W.Many("OPT_CRAFTS", sum.crafts) .. ", " .. _text("GOB_COUNT"):format(sum.decor)
        return maker and title .. " " .. _text("OPT_BY"):format(HDG.Theme:ClassName(maker.name, maker.classFile)) or title
    end,
})
Selectors:Register("optimizer.addAllText", {
    reads = { "account.config.locale" }, calls = { "optimizer.totals", "optimizer.maker" },
    fn = function(state, ctx)
        if not Selectors:Call("optimizer.maker", state, ctx) then return _text("OPT_ADD_ALL") end
        return _text("OPT_ADD_THESE"):format(Selectors:Call("optimizer.totals", state, ctx).crafts)
    end,
})

-- One figure of the sum: fn(sum, state, ctx).
local function _total(name, spec)
    local calls = { "optimizer.totals" }
    for _, call in ipairs(spec.calls or {}) do calls[#calls + 1] = call end   -- exception(optional): most need only the sum
    Selectors:Register("optimizer.total_" .. name, {
        reads = { "account.config.locale", "account.config.scheme" }, calls = calls,
        fn = function(state, ctx) return spec.fn(Selectors:Call("optimizer.totals", state, ctx), state, ctx) end,
    })
end
_total("lumber", { fn = function(sum) return _number(sum.lumber) end })
_total("sells",  { fn = function(sum) return _money(sum.sells) end })
-- What comes off the sale, with its sign.
local function _taken(n) return (n and n > 0 and "-" or "") .. _money(n) end   -- exception(nullable): a price in it is missing
_total("cut",    { fn = function(sum) return _taken(sum.cut) end })
_total("profit", { fn = function(sum) return Words.Gain(_money(sum.profit), sum.profit) end })
-- For gold it is part of a sum, and unknown when a part of it is; for new decor it says how many.
_total("buys", { calls = { "optimizer.toBuy", "optimizer.isGold" }, fn = function(sum, state, ctx)
    return Selectors:Call("optimizer.isGold", state, ctx) and _taken(sum.buys) or Selectors:Call("optimizer.toBuy", state, ctx).cost
end })

-- ===== Materials to buy =======================================================

-- The dearest first; what has no price last.
local function _byCost(a, b)
    if a.cost == b.cost then return a.itemID < b.itemID end
    if a.cost == nil or b.cost == nil then return b.cost == nil end
    return a.cost > b.cost
end
local function _merge(rows)
    local byID, out = {}, {}
    for _, row in ipairs(rows) do
        for _, mat in ipairs(row.score.nonLumberMats) do
            local qty = row.bought[mat.id]
            if qty then
                local line = byID[mat.id] or { key = mat.id, itemID = mat.id, name = W.NameOf(mat.id, mat.name), qty = 0, unit = mat.unit }
                if not byID[mat.id] then byID[mat.id], out[#out + 1] = line, line end
                line.qty = line.qty + qty
            end
        end
    end
    return out
end
-- { lines = { { itemID, name, icon, qty, cost? } }, cost = "15,681g + 2 with no price" }
Selectors:Register("optimizer.toBuy", {
    memoized = true,
    reads = { "account.config.locale", "session.itemNames.names" }, calls = { "optimizer.shown" },
    fn = function(state, ctx)
        local lines, total, unknown = _merge(Selectors:Call("optimizer.shown", state, ctx).rows), 0, 0
        for _, line in ipairs(lines) do
            line.icon, line.cost = HDG.ItemNameResolver:ResolveIcon(line.itemID), _times(line.qty, line.unit)
            if line.cost then total = total + line.cost else unknown = unknown + 1 end   -- exception(nullable): nobody prices it
        end
        table.sort(lines, _byCost)
        return { lines = lines, cost = unknown > 0 and _text("OPT_NO_PRICE_FOR"):format(_money(total), unknown) or _money(total) }
    end,
})
Selectors:Register("optimizer.buyRows", {
    calls = { "optimizer.toBuy" }, fn = function(state, ctx) return Selectors:Call("optimizer.toBuy", state, ctx).lines end,
})
Selectors:Register("optimizer.buyText", {
    reads = { "account.config.locale" }, calls = { "optimizer.toBuy" },
    fn = function(state, ctx)
        local buy = Selectors:Call("optimizer.toBuy", state, ctx)
        if #buy.lines == 0 then return _text("OPT_BUY_NONE") end
        return W.Many("OPT_KINDS", #buy.lines) .. ", " .. buy.cost
    end,
})
Selectors:Register("optimizer.canSend", {
    reads = { "session.prices.auctionatorLoaded" }, calls = { "optimizer.toBuy" },
    fn = function(state, ctx) return state.session.prices.auctionatorLoaded and #Selectors:Call("optimizer.toBuy", state, ctx).lines > 0 end,
})

-- ===== The lumber =============================================================
-- The whole plan's, whoever's part of it is shown.

Selectors:Register("optimizer.lumberRows", {
    memoized = true, reads = { "session.resolvers.bag.tick" }, calls = { "optimizer.plan" },
    fn = function(state, ctx)
        local used, out = Selectors:Call("optimizer.plan", state, ctx).used, {}
        for i, lumber in ipairs(C.LUMBER_DATA) do
            out[i] = { itemID = lumber.id, name = lumber.shortName, expansion = lumber.expansion, icon = HDG.ItemNameResolver:ResolveIcon(lumber.id),
                       used = used[lumber.id] or 0, held = HDG.BagObserver:GetTotal(lumber.id) }   -- exception(nullable): the plan takes none of it
        end
        return out
    end,
})
Selectors:Register("optimizer.lumberText", {
    reads = { "account.config.locale" }, calls = { "optimizer.lumberRows" },
    fn = function(state, ctx)
        local used, held = 0, 0
        for _, row in ipairs(Selectors:Call("optimizer.lumberRows", state, ctx)) do used, held = used + row.used, held + row.held end
        return _text("OPT_LUMBER_USED"):format(_number(used), _number(held))
    end,
})

-- ===== The table ==============================================================

local COLUMN = {}   -- by what is planned for, then by id
for mode, columns in pairs(C.OPTIMIZER_COLUMNS) do
    COLUMN[mode] = {}
    for _, column in ipairs(columns) do COLUMN[mode][column.id] = column end
end

Selectors:Register("optimizer.sort", {
    reads = { UI_PATH .. ".sort" }, calls = { "optimizer.mode" },
    fn = function(state, ctx) return state.session.ui.mogul.optimizer.sort[Selectors:Call("optimizer.mode", state, ctx)] end,
})
-- What the table's head shows (the goblinHead widget).
Selectors:Register("optimizer.head", {
    memoized = true, reads = { "account.config.locale" }, calls = { "optimizer.mode", "optimizer.sort" },
    fn = function(state, ctx)
        local sort, columns = Selectors:Call("optimizer.sort", state, ctx), {}
        for i, column in ipairs(C.OPTIMIZER_COLUMNS[Selectors:Call("optimizer.mode", state, ctx)]) do
            columns[i] = { id = column.id, label = _text(column.label), tip = _text(column.label .. "_TIP"), width = column.width,
                           isText = column.isText, dir = column.id == sort.col and sort.dir or nil }
        end
        return { columns = columns, isTSM = false, action = "OPTIMIZER_SET_SORT" }
    end,
})
-- The plan's rows, and under them those that are not in it: all in the table's order.
Selectors:Register("optimizer.rows", {
    memoized = true, reads = { UI_PATH .. ".restOpen", "account.config.locale" }, calls = { "optimizer.shown", "optimizer.sort", "optimizer.mode", "optimizer.hasPlan" },
    fn = function(state, ctx)
        local shown, sort, out = Selectors:Call("optimizer.shown", state, ctx), Selectors:Call("optimizer.sort", state, ctx), {}
        if not Selectors:Call("optimizer.hasPlan", state, ctx) then return out end
        local isBefore = Words.Sorter(COLUMN[Selectors:Call("optimizer.mode", state, ctx)][sort.col].field, sort.dir)
        local function append(rows)
            local sorted = {}
            for i, row in ipairs(rows) do sorted[i] = row end
            table.sort(sorted, isBefore)
            for _, row in ipairs(sorted) do out[#out + 1] = row end
        end
        append(shown.rows)
        if #shown.rest == 0 then return out end
        local isOpen = state.session.ui.mogul.optimizer.restOpen
        out[#out + 1] = { kind = "optimizerRest", isBand = true, label = _text("OPT_REST"), count = tostring(#shown.rest), collapsed = not isOpen }
        if isOpen then append(shown.rest) end
        return out
    end,
})

-- ===== The opened decor =======================================================

-- Its row, in the plan or out of it, while it is shown.
Selectors:Register("optimizer.opened", {
    memoized = true, reads = { UI_PATH .. ".openedItemID" }, calls = { "optimizer.shown", "optimizer.hasPlan" },
    fn = function(state, ctx)
        local itemID, shown = state.session.ui.mogul.optimizer.openedItemID, Selectors:Call("optimizer.shown", state, ctx)
        if not itemID or not Selectors:Call("optimizer.hasPlan", state, ctx) then return false end   -- exception(nullable): none is open
        for _, rows in ipairs({ shown.rows, shown.rest }) do
            for _, row in ipairs(rows) do
                if row.itemID == itemID then return row end
            end
        end
        return false
    end,
})
_flag("isBoxOpen", { "optimizer.opened" }, function(read) return read("optimizer.opened") ~= false end)
_flag("showsBuy", { "optimizer.hasPlan", "optimizer.isBoxOpen" }, function(read) return read("optimizer.hasPlan") and not read("optimizer.isBoxOpen") end)

-- A selector of the opened decor: fn(row, state, ctx), and what it says while none is open.
local function _ofBox(name, blank, spec)
    local calls = { "optimizer.opened" }
    for _, call in ipairs(spec.calls or {}) do calls[#calls + 1] = call end   -- exception(optional): some need only the row
    Selectors:Register("optimizer.box." .. name, {
        memoized = spec.memoized, reads = spec.reads, calls = calls,
        fn = function(state, ctx)
            local row = Selectors:Call("optimizer.opened", state, ctx)
            if not row then return blank end
            return spec.fn(row, state, ctx)
        end,
    })
end
local function _copies(row) return math.max(1, row.crafts) end

_ofBox("name", "", { fn = function(row) return row.name end })
_ofBox("facts", "", {
    reads = { "account.config.scheme" },
    fn = function(row)
        local hex = HDG.Theme:ExpansionCode(row.expansion)   -- exception(nullable): a recipe scanned before its expansion was
        return hex and row.profession .. "    " .. hex .. row.expansion .. "|r" or row.profession
    end,
})
_ofBox("known", "", {
    reads = { "account.config.locale", "account.config.scheme" }, calls = { "recipes.knowledge" },
    fn = function(row, state, ctx) return RM.KnownLine(Selectors:Call("recipes.knowledge", state, ctx), row.itemID) end,
})
_ofBox("scene", nil, { memoized = true, fn = function(row) return { itemID = row.itemID, workshop = row.profession } end })
_ofBox("why", "", {
    reads = { "account.config.locale", "account.config.scheme" },
    fn = function(row) return row.why and W.Low(_text("OPT_NOT_PLANNED"):format(row.why)) or "" end,   -- exception(optional): only a decor left out says why
})
_ofBox("addText", "", { reads = { "account.config.locale" }, fn = function(row) return _text("REC_ADD_N"):format(_copies(row)) end })
_ofBox("queued", 0, {
    calls = { "recipes.queuedQtyMap" },
    fn = function(row, state, ctx) return Selectors:Call("recipes.queuedQtyMap", state, ctx)[row.itemID] or 0 end,   -- exception(nullable): not queued
})
_ofBox("queuedText", "", { calls = { "optimizer.box.queued" }, fn = function(_, state, ctx) return tostring(Selectors:Call("optimizer.box.queued", state, ctx)) end })
_ofBox("isQueued", false, { calls = { "optimizer.box.queued" }, fn = function(_, state, ctx) return Selectors:Call("optimizer.box.queued", state, ctx) > 0 end })
_ofBox("isNotQueued", false, { calls = { "optimizer.box.queued" }, fn = function(_, state, ctx) return Selectors:Call("optimizer.box.queued", state, ctx) == 0 end })

-- ----- Its figures: for one, and for all the plan makes -----
-- line = { key, label, each, all?, isHead? }: `each` is the row's own total shared over its copies.

local function _figure(row, label, value, format)
    local n = _copies(row)
    return { key = label, label = label, each = format(value and value / n), all = n > 1 and format(value) or nil }   -- exception(nullable): no price
end
local function _toBuyText(copper) return copper == 0 and _text("OPT_NOTHING") or _money(copper) end
_ofBox("figures", {}, {
    memoized = true, reads = { "account.config.locale", "account.config.scheme" },
    fn = function(row)
        local n, listed = _copies(row), row.listed or 0   -- exception(nullable): the last scan did not find it
        local out = { { key = "head", isHead = true, label = listed == 0 and _text("OPT_NONE_LISTED_NOW") or _text("OPT_LISTED_NOW"):format(listed),
                        each = _text(n > 1 and "OPT_EACH" or "OPT_ONE"), all = n > 1 and _text("OPT_ALL_N"):format(n) or nil },
                      _figure(row, LUMBER[row.lumberID].shortName, row.lumber, _number),
                      _figure(row, _text("GOB_COL_SELL"), row.sells, _money),
                      _figure(row, _text("OPT_COL_BUY"), row.buys, _toBuyText) }
        if row.isNew then return out end
        out[#out + 1] = _figure(row, _text("GOB_COL_PROFIT"), row.profit, function(copper) return Words.Gain(_money(copper), copper) end)
        return out
    end,
})

-- ----- Its materials -----

_ofBox("materialsTitle", "", { reads = { "account.config.locale" }, fn = function(row) return _text("OPT_MATERIALS_FOR"):format(_copies(row)) end })
_ofBox("materials", {}, {
    memoized = true,
    reads = { "account.prices", "account.config.preferredPriceAddon", "session.resolvers.prices.tick", "session.resolvers.bag.tick", "session.itemNames.names" },
    fn = function(row)
        local out = {}
        for _, list in ipairs({ row.score.lumberReagents, row.score.nonLumberMats }) do
            for _, mat in ipairs(list) do
                local line = Words.Material(mat.id, mat.name, mat.qty * _copies(row))
                line.hidesCost = true
                out[#out + 1] = line
            end
        end
        table.sort(out, Words.MaterialOrder)
        return out
    end,
})
