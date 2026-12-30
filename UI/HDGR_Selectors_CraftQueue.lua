-- HDGR_Selectors_CraftQueue.lua
-- ============================================================================
-- Recipes' craft queue: the plan (HDG.PowerCrafter:Plan -- who gets the stock, in which
-- order), the queue as a list beside the page and as pictures under it, what the whole queue
-- needs, and the box along the foot with the next craft in it.
-- The words both this file and HDGR_Selectors_CraftPages.lua use are HDG.CraftWords, here.

HDG = HDG or {}
local Selectors = HDG.Selectors
local C  = HDG.Constants
local P  = C.CRAFT_STAGE
local _rowFor, _put = HDG.Memo.RowFor, HDG.Memo.Put

local UI_PATH = "session.ui.recipes"
local CHECK   = "|A:common-icon-checkmark:14:14|a "
local SHORT   = "diag.warn"

local function _text(key) return HDG.Locale:Get(key) end
local function _paint(token, text) return HDG.Theme:ColorCode(token) .. text .. "|r" end
local function _ok(text) return _paint("semantic.success", text) end
local function _low(text) return _paint(SHORT, text) end
local function _bad(text) return _paint("semantic.error", text) end
-- One of a thing has words of its own: "1 material short", "4 materials short".
local function _many(key, n) return n == 1 and _text(key .. "_ONE") or _text(key):format(n) end

local IS_LUMBER = {}
for _, l in ipairs(C.LUMBER_DATA) do IS_LUMBER[l.id] = true end

-- ===== Words about a list of materials ========================================
-- A line is { itemID, name, need, have } (HDG.PowerCrafter).

-- What is short: every line, or without the lumber, which nobody sells.
local function _shortOf(lines, canBuyOnly)
    local out = {}
    for _, line in ipairs(lines) do
        if line.have < line.need and not (canBuyOnly and IS_LUMBER[line.itemID]) then out[#out + 1] = line end
    end
    return out
end

-- Gold from one gold up, else silver, rounded up.
local function _money(copper)
    if copper >= 10000 then return HDG.Format.FormatGold(copper + 5000) end
    return math.ceil(copper / 100) .. " " .. C.COIN_SILVER_ATLAS
end

-- "about 51g, 3 with no price", "no price known", or "" with nothing to buy. `suffix` goes
-- after the sum.
local function _costText(lines, suffix)
    local total, unknown = 0, 0
    for _, line in ipairs(_shortOf(lines, true)) do
        local price = HDG.PriceSource:GetItemPrice(line.itemID)
        if price then total = total + price * (line.need - line.have) else unknown = unknown + 1 end   -- exception(nullable): no price source knows it
    end
    if total == 0 then return unknown > 0 and _text("REC_NO_PRICE_KNOWN") or "" end
    local text = _text("REC_ABOUT"):format(_money(total)) .. suffix
    return unknown > 0 and text .. _text("REC_WITH_NO_PRICE"):format(unknown) or text
end

-- What Auctionator is sent.
local function _toBuy(lines)
    local out = {}
    for _, line in ipairs(_shortOf(lines, true)) do out[#out + 1] = { id = line.itemID, qty = line.need - line.have } end
    return out
end

local function _part(share) return math.max(1, math.min(99, math.floor(100 * share + 0.5))) end
-- "All materials" / "59% of materials" / "No materials"; after a comma, in lower case.
local function _shareText(share, isAfterComma)
    if share >= 1 then return _ok(_text(isAfterComma and "REC_SHARE_ALL_LOW" or "REC_SHARE_ALL")) end
    if share <= 0 then return _text(isAfterComma and "REC_SHARE_NONE_LOW" or "REC_SHARE_NONE") end
    return _text("REC_SHARE"):format(_part(share))
end

local function _nameOf(itemID, baked) return HDG.Format.LocalItemName(itemID, baked) end

HDG.CraftWords = {
    CHECK = CHECK, Paint = _paint, Ok = _ok, Low = _low, Bad = _bad, Many = _many, ShortOf = _shortOf,
    Cost = _costText, ToBuy = _toBuy, Share = _shareText, NameOf = _nameOf,
}

-- ===== The recipes, by what they craft ========================================

local BY_ITEM = { __index = function(models, itemID)
    -- exception(boundary): a queue from the saved data can hold a recipe no longer in ours
    local m = { itemID = itemID, recipeID = itemID, name = _nameOf(itemID), profession = "", isDecorCollected = false }
    rawset(models, itemID, m)
    return m
end }
Selectors:Register("recipes.byItem", {
    memoized = true,
    calls = { "recipes.allRecipes" },
    fn = function(state, ctx)
        local out = setmetatable({}, BY_ITEM)
        for _, m in ipairs(Selectors:Call("recipes.allRecipes", state, ctx)) do out[m.itemID] = m end
        return out
    end,
})

-- ===== The plan ===============================================================

local ME, NOBODY = { rank = 1, name = "" }, { rank = 3, name = "" }
local function _makerOf(K, itemID)
    if K.mine[itemID] then return ME end
    local alts = K.altChars[itemID]   -- exception(nullable): no alt knows it
    return alts and { rank = 2, name = alts[1].name, classFile = alts[1].classFile } or NOBODY
end

local function _plan(state, ctx, isBrokenDown)
    local queue, K, makers = state.account.craft.queue, Selectors:Call("recipes.knowledge", state, ctx), {}
    for _, row in ipairs(queue) do makers[row.recipeID] = _makerOf(K, row.recipeID) end
    return HDG.PowerCrafter:Plan(Selectors:Call("recipes.craftGraph", state, ctx), queue, HDG.BagObserver:GetCounts(), makers, isBrokenDown)
end
for name, isBrokenDown in pairs({ plan = false, rawPlan = true }) do
    Selectors:Register("recipes." .. name, {
        memoized = true,
        reads = { "account.craft.queue", "session.resolvers.bag.tick" },
        calls = { "recipes.knowledge", "recipes.craftGraph" },
        fn = function(state, ctx) return _plan(state, ctx, isBrokenDown) end,
    })
end
Selectors:DefinePath("recipes.byRecipe",   UI_PATH .. ".byRecipe")
Selectors:DefinePath("recipes.brokenDown", UI_PATH .. ".brokenDown")

-- How much there is in the queue, how much of it can be crafted now, and its lumber.
Selectors:Register("recipes.queueTotals", {
    memoized = true,
    calls = { "recipes.plan" },
    fn = function(state, ctx)
        local t = { recipes = 0, crafts = 0, ready = 0, lumber = 0 }
        for _, entry in ipairs(Selectors:Call("recipes.plan", state, ctx)) do
            t.recipes, t.crafts, t.ready = t.recipes + 1, t.crafts + entry.n, t.ready + entry.can
            for _, line in ipairs(entry.lines) do
                if IS_LUMBER[line.itemID] then t.lumber = t.lumber + line.need end
            end
        end
        return t
    end,
})
Selectors:Register("recipes.hasQueue", {
    calls = { "recipes.queueTotals" },
    fn = function(state, ctx) return Selectors:Call("recipes.queueTotals", state, ctx).recipes > 0 end,
})
Selectors:Register("recipes.queueButtonText", {
    reads = { "account.config.locale" }, calls = { "recipes.queueTotals" },
    fn = function(state, ctx)
        local n = Selectors:Call("recipes.queueTotals", state, ctx).crafts
        return n == 0 and _text("REC_QUEUE_TITLE") or _text("RS_SEND_COUNT"):format(_text("REC_QUEUE_TITLE"), n)
    end,
})

-- The queued recipe picked beside the page; nil = everything in the queue.
Selectors:Register("recipes.pickedEntry", {
    reads = { UI_PATH .. ".queuePickID" }, calls = { "recipes.plan" },
    fn = function(state, ctx)
        for _, entry in ipairs(Selectors:Call("recipes.plan", state, ctx)) do
            if entry.recipeID == state.session.ui.recipes.queuePickID then return entry end
        end
        return nil   -- exception(nullable): nothing picked, or it left the queue
    end,
})

-- ===== The queue as a list ====================================================
-- everything = { kind, key, count, line }
-- header     = { kind, key, label, count, collapsed, isBand = true }
-- queued     = { kind, key, itemID, name, isCollected, queued, can, part }

local TURN_TEXT = { ready = "REC_TURN_READY", waiting = "REC_TURN_WAITING", none = "REC_TURN_NONE" }
local function _turnKey(entry) return entry.turn == "alt" and "Q:alt:" .. entry.maker.name or "Q:" .. entry.turn end
local function _turnLabel(entry)
    if entry.turn == "alt" then return _text("REC_TURN_ALT"):format(entry.maker.name) end
    return _text(TURN_TEXT[entry.turn])
end

local function _sizeText(t)
    return _many("REC_N_RECIPES", t.recipes) .. ", " .. _many("REC_N_CRAFTS", t.crafts)
end

local function _everythingRow(cache, t)
    local row = _rowFor(cache, "Q", "everything")
    row.name, row.line = _text("REC_QUEUE_ALL"), _sizeText(t) .. ", " .. _text("REC_N_LUMBER"):format(t.lumber)
    return row
end
local function _queuedRow(cache, entry, m)
    local row = _rowFor(cache, "q:" .. entry.recipeID, "queued")
    row.itemID, row.name, row.isCollected = entry.recipeID, m.name, m.isDecorCollected
    row.queued, row.can, row.part = entry.n, entry.can, HDG.PowerCrafter:Coverage(entry.lines)
    return row
end

-- The plan is in bench order, so each turn's recipes stand together.
Selectors:Register("recipes.queueRows", {
    memoized = true,
    reads = { UI_PATH .. ".collapsed", "account.config.locale" },
    calls = { "recipes.plan", "recipes.byItem", "recipes.queueTotals", "recipes._rowCache" },
    fn = function(state, ctx)
        local plan, byItem = Selectors:Call("recipes.plan", state, ctx), Selectors:Call("recipes.byItem", state, ctx)
        local cache, collapsed, out, header = Selectors:Call("recipes._rowCache", state, ctx), state.session.ui.recipes.collapsed, {}, nil
        if #plan == 0 then return out end
        out[1] = _everythingRow(cache, Selectors:Call("recipes.queueTotals", state, ctx))
        for _, entry in ipairs(plan) do
            local key = _turnKey(entry)
            if not header or header.key ~= key then
                header = _rowFor(cache, key, "header")
                header.label, header.crafts, header.collapsed = _turnLabel(entry), 0, collapsed[key] == true
                out[#out + 1] = header
            end
            header.crafts = header.crafts + entry.n
            header.count = tostring(header.crafts)
            if not header.collapsed then out[#out + 1] = _queuedRow(cache, entry, byItem[entry.recipeID]) end
        end
        return out
    end,
})
Selectors:Register("recipes.isQueueBlank", {
    calls = { "recipes.isViewMode_queue", "recipes.hasQueue" },
    fn = function(state, ctx) return Selectors:Call("recipes.isViewMode_queue", state, ctx) and not Selectors:Call("recipes.hasQueue", state, ctx) end,
})
-- Clear queue, and Undo clear once it is empty.
Selectors:Register("recipes.canUndoClear", {
    reads = { UI_PATH .. ".undoQueue" }, calls = { "recipes.hasQueue" },
    fn = function(state, ctx) return state.session.ui.recipes.undoQueue ~= nil and not Selectors:Call("recipes.hasQueue", state, ctx) end,
})
Selectors:Register("recipes.clearText", {
    reads = { "account.config.locale" }, calls = { "recipes.canUndoClear" },
    fn = function(state, ctx) return _text(Selectors:Call("recipes.canUndoClear", state, ctx) and "REC_UNDO_CLEAR" or "REC_CLEAR_QUEUE") end,
})
Selectors:Register("recipes.canClear", {
    calls = { "recipes.canUndoClear", "recipes.hasQueue" },
    fn = function(state, ctx) return Selectors:Call("recipes.canUndoClear", state, ctx) or Selectors:Call("recipes.hasQueue", state, ctx) end,   -- exception(false-positive): either one, not a default
})

-- ===== The queue as pictures, under a recipe's page ===========================

Selectors:DefinePath("recipes.queueFolded", "account.ui.recipes.queueFolded")
Selectors:Register("recipes.showTiles", {
    calls = { "recipes.isViewMode_all", "recipes.hasQueue", "recipes.queueFolded" },
    fn = function(state, ctx)
        return Selectors:Call("recipes.isViewMode_all", state, ctx) and Selectors:Call("recipes.hasQueue", state, ctx)
            and not Selectors:Call("recipes.queueFolded", state, ctx)
    end,
})
Selectors:Register("recipes.foldText", {
    reads = { "account.config.locale" }, calls = { "recipes.queueFolded" },
    fn = function(state, ctx) return _text(Selectors:Call("recipes.queueFolded", state, ctx) and "DECOR_HOW_SHOW" or "DECOR_HOW_HIDE") end,
})
-- "7 crafts, 2 ready now, 79 lumber"
Selectors:Register("recipes.trayText", {
    reads = { "account.config.locale", "account.config.scheme" }, calls = { "recipes.queueTotals" },
    fn = function(state, ctx)
        local t = Selectors:Call("recipes.queueTotals", state, ctx)
        if t.recipes == 0 then return _text("REC_TRAY_EMPTY") end
        local ready = t.ready > 0 and _ok(_text("REC_READY_NOW"):format(t.ready)) or _text("REC_READY_NONE")
        return table.concat({ _many("REC_N_CRAFTS", t.crafts), ready, _text("REC_N_LUMBER"):format(t.lumber) }, ", ")
    end,
})
Selectors:Register("recipes.tiles", {
    memoized = true,
    reads = { "session.resolvers.catalog.tick" },   -- a picture is the catalog's: a new list repaints them
    calls = { "recipes.plan", "recipes.byItem", "recipes.selectedRecipeID" },
    fn = function(state, ctx)
        local byItem, out, shown = Selectors:Call("recipes.byItem", state, ctx), {}, Selectors:Call("recipes.selectedRecipeID", state, ctx)
        for i, entry in ipairs(Selectors:Call("recipes.plan", state, ctx)) do
            out[i] = { key = "t:" .. entry.recipeID, itemID = entry.recipeID, name = byItem[entry.recipeID].name,
                       queued = entry.n, part = HDG.PowerCrafter:Coverage(entry.lines), isReady = entry.turn == "ready",
                       isShown = entry.recipeID == shown }
        end
        return out
    end,
})
-- As large as shares the width; past TILES_FEW they keep a size and the strip slides.
Selectors:Register("recipes.tileSize", {
    calls = { "recipes.plan" },
    fn = function(state, ctx)
        local n = #Selectors:Call("recipes.plan", state, ctx)
        if n > P.TILES_FEW then return P.TILE_MANY end
        return math.min(P.TILE, math.floor((P.TILES_WIDTH - P.TILE_GAP * (n - 1)) / math.max(1, n)))
    end,
})

Selectors:Register("recipes.hasManyTiles", {
    calls = { "recipes.plan" }, fn = function(state, ctx) return #Selectors:Call("recipes.plan", state, ctx) > P.TILES_FEW end,
})

-- ===== What the whole queue needs =============================================

Selectors:Register("recipes.showEverything", {
    calls = { "recipes.isViewMode_queue", "recipes.hasQueue", "recipes.pickedEntry" },
    fn = function(state, ctx)
        return Selectors:Call("recipes.isViewMode_queue", state, ctx) and Selectors:Call("recipes.hasQueue", state, ctx)
            and Selectors:Call("recipes.pickedEntry", state, ctx) == nil
    end,
})
Selectors:Register("recipes.everythingSize", {
    reads = { "account.config.locale" }, calls = { "recipes.queueTotals" },
    fn = function(state, ctx) return _sizeText(Selectors:Call("recipes.queueTotals", state, ctx)) end,
})
Selectors:Register("recipes.shownPlan", {
    calls = { "recipes.brokenDown", "recipes.plan", "recipes.rawPlan" },
    fn = function(state, ctx)
        return Selectors:Call(Selectors:Call("recipes.brokenDown", state, ctx) and "recipes.rawPlan" or "recipes.plan", state, ctx)
    end,
})

-- One line per material over the whole queue, against everything on hand.
local function _total(plan)
    local counts, at, out = HDG.BagObserver:GetCounts(), {}, {}
    for _, entry in ipairs(plan) do
        for _, line in ipairs(entry.lines) do
            local sum = at[line.itemID]
            if not sum then
                sum = { itemID = line.itemID, name = _nameOf(line.itemID, line.name), need = 0, have = counts[line.itemID] or 0 }   -- exception(boundary): sparse bag map
                at[line.itemID], out[#out + 1] = sum, sum
            end
            sum.need = sum.need + line.need
        end
    end
    return out
end
Selectors:Register("recipes.everything", {
    memoized = true,
    reads = { "session.itemNames.names", "session.resolvers.bag.tick" }, calls = { "recipes.shownPlan" },
    fn = function(state, ctx) return _total(Selectors:Call("recipes.shownPlan", state, ctx)) end,
})

-- "9 of 18 materials short, about 311g to buy"
Selectors:Register("recipes.everythingText", {
    reads = { "account.config.locale", "account.config.scheme", "account.prices", "session.resolvers.prices.tick" },
    calls = { "recipes.everything" },
    fn = function(state, ctx)
        local lines = Selectors:Call("recipes.everything", state, ctx)
        local short = #_shortOf(lines)
        if short == 0 then return _ok(CHECK .. _text("REC_HAVE_EVERYTHING")) end
        local text, cost = _low(_text("REC_SHORT_OF"):format(short, #lines)), _costText(lines, _text("REC_TO_BUY_AFTER"))
        return cost == "" and text or text .. ", " .. cost
    end,
})
Selectors:Register("recipes.everythingToBuy", {
    memoized = true, calls = { "recipes.everything" },
    fn = function(state, ctx) return _toBuy(Selectors:Call("recipes.everything", state, ctx)) end,
})
Selectors:Register("recipes.canBuyEverything", {
    calls = { "recipes.everythingToBuy" },
    fn = function(state, ctx) return #Selectors:Call("recipes.everythingToBuy", state, ctx) > 0 end,
})

-- Is a crafted part short, for Break down to do anything?
Selectors:Register("recipes.hasPartsShort", {
    calls = { "recipes.plan", "recipes.craftGraph" },
    fn = function(state, ctx)
        local graph = Selectors:Call("recipes.craftGraph", state, ctx)
        for _, line in ipairs(_shortOf(_total(Selectors:Call("recipes.plan", state, ctx)))) do
            if HDG.PowerCrafter:PartReagents(graph, line.itemID, 1) then return true end
        end
        return false
    end,
})

-- ----- One material -----

-- "Bags 18, Bank 4, Warband bank 25"
local function _whereText(itemID)
    local parts, bag, bank, warband = {}, HDG.BagObserver:GetSplitWithVariants(itemID)
    if bag > 0 then parts[1] = _text("REC_IN_BAGS"):format(bag) end
    if bank > 0 then parts[#parts + 1] = _text("REC_IN_BANK"):format(bank) end
    if warband > 0 then parts[#parts + 1] = _text("REC_IN_WARBAND"):format(warband) end
    return #parts > 0 and table.concat(parts, ", ") or nil   -- exception(nullable): none here
end
-- None here: who on the account has some.
local function _altsText(stock, itemID)
    local entry, total, only, n = stock[itemID], 0, nil, 0   -- exception(nullable): nobody has any
    for _, who in ipairs(entry and entry.perChar or {}) do
        if not who.isCurrent then n, only, total = n + 1, who, total + who.count end
    end
    if n == 0 then return _text("REC_NONE_YET") end
    if n > 1 then return _text("REC_ALTS_HAVE"):format(total) end
    return _text("REC_ALT_HAS"):format(HDG.Theme:ClassName(only.name, only.classFile), only.count)
end

-- x: { graph, stock, counts, ofRecipe }. `ofRecipe`: under a recipe's name, where a stack can
-- be on hand and still go to another craft.
local function _underName(line, x)
    if line.have < line.need then
        local lines, sub = HDG.PowerCrafter:PartReagents(x.graph, line.itemID, 1)
        if lines and sub.profession then return sub.profession end
        local kept = x.ofRecipe and (x.counts[line.itemID] or 0) - line.have or 0   -- exception(boundary): sparse bag map
        if kept > 0 then return _text("REC_KEPT_FOR_OTHERS"):format(kept) end
    end
    return _whereText(line.itemID) or _altsText(x.stock, line.itemID)
end
-- "6 short, 30s"; lumber has no price, and with none on hand the count says it all.
local function _missingText(line)
    local missing, parts = line.need - line.have, {}
    if missing <= 0 then return nil end   -- exception(nullable): nothing short
    if line.have > 0 or IS_LUMBER[line.itemID] then parts[1] = _text("REC_N_SHORT"):format(missing) end
    if not IS_LUMBER[line.itemID] then
        local price = HDG.PriceSource:GetItemPrice(line.itemID)   -- exception(nullable): no price source knows it
        parts[#parts + 1] = price and _money(price * missing) or _text("REC_NO_PRICE")
    end
    return table.concat(parts, ", ")
end
local function _materialRow(line, x, prefix)
    return { kind = "material", key = prefix .. line.itemID, itemID = line.itemID, icon = HDG.ItemNameResolver:ResolveIcon(line.itemID),
             name = _nameOf(line.itemID, line.name), under = _underName(line, x), have = line.have, need = line.need,
             part = math.min(1, line.have / line.need), missing = _missingText(line) }
end

-- Short first, then by name.
local function _byNeed(a, b)
    local isCoveredA, isCoveredB = a.have >= a.need, b.have >= b.need
    if isCoveredA ~= isCoveredB then return isCoveredB end
    if a.name ~= b.name then return a.name < b.name end
    return a.itemID < b.itemID
end
local function _addMaterials(out, lines, x, prefix)
    local rows = {}
    for i, line in ipairs(lines) do rows[i] = _materialRow(line, x, prefix) end
    table.sort(rows, _byNeed)
    for i, row in ipairs(rows) do
        row.place = i % 2 == 0 and "right" or i == #rows and "alone" or "left"   -- of the two across
        out[#out + 1] = row
    end
end

local function _band(out, key, name, more)
    local band = { kind = "band", key = "band:" .. key, isBand = true, fullWidth = true, name = name,
                   height = P.BAND + (#out > 0 and P.BAND_GAP or 0) }
    for field, value in pairs(more or {}) do band[field] = value end   -- exception(optional): most headings are a name
    out[#out + 1] = band
end

-- ----- One total: what is short under how it is come by, then what is there -----

local function _isVendors(itemID) return (HDG.StaticData.Reagents:Get(itemID) or ""):match("^Vendor") ~= nil end   -- exception(nullable): a reagent outside ReagentsDB
local SECTIONS = {
    { key = "lumber",   label = "REC_FROM_LUMBER",  holds = function(line) return IS_LUMBER[line.itemID] end },
    { key = "craft",    label = "REC_FROM_CRAFT",   holds = function(line, x) return HDG.PowerCrafter:PartReagents(x.graph, line.itemID, 1) ~= nil end },
    { key = "vendor",   label = "REC_FROM_VENDORS", holds = function(line) return _isVendors(line.itemID) end },
    { key = "gathered", label = "REC_FROM_GATHER",  holds = function() return true end },
}
local function _sectionOf(line, x)
    if line.have >= line.need then return "have" end
    for _, section in ipairs(SECTIONS) do
        if section.holds(line, x) then return section.key end
    end
end
local function _totalRows(lines, x)
    local held, out = { have = {} }, {}
    for _, section in ipairs(SECTIONS) do held[section.key] = {} end
    for _, line in ipairs(lines) do table.insert(held[_sectionOf(line, x)], line) end
    for _, section in ipairs(SECTIONS) do
        if #held[section.key] > 0 then
            _band(out, section.key, _text(section.label))
            _addMaterials(out, held[section.key], x, "m:")
        end
    end
    if #held.have > 0 then
        _band(out, "have", _text("REC_FROM_HAVE"), { note = tostring(#held.have) })
        _addMaterials(out, held.have, x, "m:")
    end
    return out
end

-- ----- Under each recipe -----

local function _reachText(entry, plain)
    local short = #_shortOf(entry.lines)
    if short == 0 then return _ok(CHECK .. _text("REC_SHARE_ALL")) end
    if plain.can > 0 then return _ok(_text("REC_ENOUGH_FOR"):format(plain.can, plain.n)) end
    return _low(_many("REC_SHORT", short))
end
local function _recipeRows(plan, plainPlan, x, byItem)
    local out = {}
    for i, entry in ipairs(plan) do
        local id = entry.recipeID
        _band(out, id, _text("REC_TIMES"):format(entry.n, byItem[id].name), { itemID = id, note = _reachText(entry, plainPlan[i]) })
        _addMaterials(out, entry.lines, x, id .. ":")
    end
    return out
end

Selectors:Register("recipes.everythingRows", {
    memoized = true,
    reads = { "account.config.locale", "account.config.scheme", "account.prices", "session.resolvers.prices.tick",
              "session.resolvers.bag.tick", "session.itemNames.names", "session.resolvers.staticData.tick" },
    calls = { "recipes.showEverything", "recipes.everything", "recipes.shownPlan", "recipes.plan", "recipes.byRecipe",
              "recipes.brokenDown", "recipes.craftGraph", "characters.reagentStock", "recipes.byItem" },
    fn = function(state, ctx)
        local function read(name) return Selectors:Call(name, state, ctx) end
        if not read("recipes.showEverything") then return {} end
        local isByRecipe = read("recipes.byRecipe")
        local x = { graph = read("recipes.craftGraph"), stock = read("characters.reagentStock"), counts = HDG.BagObserver:GetCounts(),
                    ofRecipe = isByRecipe and not read("recipes.brokenDown") }
        if isByRecipe then return _recipeRows(read("recipes.shownPlan"), read("recipes.plan"), x, read("recipes.byItem")) end
        return _totalRows(read("recipes.everything"), x)
    end,
})

-- ===== The box along the foot, in the queue: one craft ========================
-- The picked one's, or over everything the one to do next: what is being crafted, else the
-- first that can be, else the closest.

Selectors:Register("recipes.footEntry", {
    reads = { "session.craftRun.recipeID" },
    calls = { "recipes.isViewMode_queue", "recipes.pickedEntry", "recipes.plan" },
    fn = function(state, ctx)
        if not Selectors:Call("recipes.isViewMode_queue", state, ctx) then return nil end
        local picked = Selectors:Call("recipes.pickedEntry", state, ctx)
        if picked then return picked end
        local plan, running, can = Selectors:Call("recipes.plan", state, ctx), nil, nil
        for _, entry in ipairs(plan) do
            if entry.recipeID == state.session.craftRun.recipeID then running = entry end
            if entry.can > 0 and not can then can = entry end
        end
        return running or can or plan[1]   -- exception(nullable): an empty queue has no next
    end,
})
local function _ofFoot(name, blank, spec)
    local calls = { "recipes.footEntry" }
    for _, call in ipairs(spec.calls or {}) do calls[#calls + 1] = call end   -- exception(optional): most need only the entry
    Selectors:Register("recipes.foot." .. name, {
        memoized = spec.memoized, reads = spec.reads, calls = calls,
        fn = function(state, ctx)
            local entry = Selectors:Call("recipes.footEntry", state, ctx)
            if not entry then return blank end   -- exception(nullable): nothing queued
            return spec.fn(entry, state, ctx)
        end,
    })
end

_ofFoot("itemID", nil, { fn = function(entry) return entry.recipeID end })
_ofFoot("isRunning", false, {
    reads = { "session.craftRun.recipeID" },
    fn = function(entry, state) return state.session.craftRun.recipeID == entry.recipeID end,
})
-- Its picture only when the page above is not its own.
_ofFoot("pictures", {}, {
    memoized = true, reads = { "session.resolvers.catalog.tick" }, calls = { "recipes.byItem", "recipes.showEverything" },
    fn = function(entry, state, ctx)
        if not Selectors:Call("recipes.showEverything", state, ctx) then return {} end
        return { { itemID = entry.recipeID, name = Selectors:Call("recipes.byItem", state, ctx)[entry.recipeID].name } }
    end,
})
local function _footTitle(entry, name, isLead)
    local text = (isLead or entry.n > 1) and _text("REC_TIMES"):format(entry.n, name) or name
    if not isLead then return text end
    if entry.can > 0 then return _text("REC_NEXT"):format(text) end
    return entry.turn == "waiting" and _text("REC_CLOSEST"):format(text) or text
end
_ofFoot("title", "", {
    reads = { "account.config.locale", "session.craftRun" },
    calls = { "recipes.byItem", "recipes.showEverything", "recipes.foot.isRunning" },
    fn = function(entry, state, ctx)
        local name, run = Selectors:Call("recipes.byItem", state, ctx)[entry.recipeID].name, state.session.craftRun
        if Selectors:Call("recipes.foot.isRunning", state, ctx) then return _text("REC_CRAFTING"):format(run.done + 1, run.total, name) end
        return _footTitle(entry, name, Selectors:Call("recipes.showEverything", state, ctx))
    end,
})
_ofFoot("runPart", 0, {
    reads = { "session.craftRun" }, calls = { "recipes.foot.isRunning" },
    fn = function(_, state, ctx)
        local run = state.session.craftRun
        return Selectors:Call("recipes.foot.isRunning", state, ctx) and run.done / run.total or 0
    end,
})

local function _stateLine(entry)
    if entry.turn == "alt" then return _text("REC_ALT_MAKES"):format(HDG.Theme:ClassName(entry.maker.name, entry.maker.classFile)) end
    if entry.turn == "none" then return _paint("semantic.error", _text("RS_STATE_NONE")) end
    local short = #_shortOf(entry.lines)
    if entry.can == 0 then return _low(_many("REC_SHORT", short)) end
    if entry.can == entry.n then return _ok(_text("REC_READY")) end
    return _ok(_text("REC_READY_PART"):format(entry.can, entry.n)) .. ", " .. _low(_many("REC_SHORT", short) .. _text("REC_FOR_THE_REST"))
end
-- "Craft first 3 Scalewoven Hide (Leatherworking)": the crafted parts it is short of.
local function _firstLine(entry, graph)
    local parts = {}
    for _, line in ipairs(_shortOf(entry.lines)) do
        local lines, sub = HDG.PowerCrafter:PartReagents(graph, line.itemID, 1)
        if lines then
            local text = (line.need - line.have) .. " " .. _nameOf(line.itemID, line.name)
            parts[#parts + 1] = sub.profession and text .. " (" .. sub.profession .. ")" or text   -- exception(nullable): a part the seed names no profession for
        end
    end
    return #parts > 0 and _paint("semantic.accent", _text("REC_CRAFT_FIRST")) .. " " .. table.concat(parts, ", ") or nil   -- exception(nullable): none short
end
_ofFoot("text", "", {
    reads = { "account.config.locale", "account.config.scheme", "session.itemNames.names" },
    calls = { "recipes.craftGraph", "recipes.foot.isRunning" },
    fn = function(entry, state, ctx)
        if Selectors:Call("recipes.foot.isRunning", state, ctx) then return _text("REC_MOVING_STOPS") end
        local first = _firstLine(entry, Selectors:Call("recipes.craftGraph", state, ctx))
        return first and _stateLine(entry) .. "\n" .. first or _stateLine(entry)
    end,
})

-- ----- Its buttons -----

-- What the main button does: open the profession's window, craft them, or show who teaches it.
_ofFoot("act", nil, {
    reads = { "session.craftRun.profession" }, calls = { "recipes.byItem", "recipes.foot.isRunning" },
    fn = function(entry, state, ctx)
        if Selectors:Call("recipes.foot.isRunning", state, ctx) then return nil end
        if entry.turn == "none" then return "learn" end
        if entry.can == 0 then return nil end   -- exception(nullable): nothing to do at the bench yet
        return state.session.craftRun.profession == Selectors:Call("recipes.byItem", state, ctx)[entry.recipeID].profession and "craft" or "open"
    end,
})
_ofFoot("actText", "", {
    reads = { "account.config.locale" }, calls = { "recipes.foot.act", "recipes.byItem" },
    fn = function(entry, state, ctx)
        local act = Selectors:Call("recipes.foot.act", state, ctx)
        if act == "learn" then return _text("RS_WHERE") end
        if act == "open" then return _text("REC_OPEN_BENCH"):format(Selectors:Call("recipes.byItem", state, ctx)[entry.recipeID].profession) end
        return entry.can == entry.n and entry.n > 1 and _text("REC_CRAFT_ALL"):format(entry.n) or _text("REC_CRAFT_N"):format(entry.can)
    end,
})
_ofFoot("hasAct", false, { calls = { "recipes.foot.act" }, fn = function(_, state, ctx) return Selectors:Call("recipes.foot.act", state, ctx) ~= nil end })
-- One alone, beside the button that makes them all.
_ofFoot("canCraftOne", false, { calls = { "recipes.foot.act" }, fn = function(entry, state, ctx)
    return entry.can > 1 and Selectors:Call("recipes.foot.act", state, ctx) == "craft"
end })
_ofFoot("canRemove", false, { calls = { "recipes.foot.isRunning" }, fn = function(_, state, ctx)
    return not Selectors:Call("recipes.foot.isRunning", state, ctx)
end })
Selectors:Register("recipes.hasFoot", {
    calls = { "recipes.footEntry" }, fn = function(state, ctx) return Selectors:Call("recipes.footEntry", state, ctx) ~= nil end,
})
