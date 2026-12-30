-- HDGR_Selectors_Warehouse.lua
-- ============================================================================
-- The Warehouse. Lumber: every expansion's, what it is wanted for, the decor the picked one
-- goes to, and the farming runs. Materials: the filters, the list by where each comes from,
-- and the picked one's page. What a tick means is HDG.WarehouseFilters; how it is drawn,
-- HDGR_Controller_WarehouseRows.lua's.
-- warehouse.lumberRequired and warehouse.autoShowLumber, which the Lumber Tracker and Config
-- read too, are HDGR_Selectors_Recipes.lua's.

HDG = HDG or {}
local Selectors = HDG.Selectors
local C  = HDG.Constants
local P  = C.WAREHOUSE_STAGE
local WF = HDG.WarehouseFilters
local CF = HDG.CraftFilters
local RM = HDG.RecipeModels
local W  = HDG.CraftWords

local UI_PATH = "session.ui.warehouse"

local function _text(key) return HDG.Locale:Get(key) end

for _, field in ipairs({ "mode", "lumberID", "search", "onHand", "queueNeeds" }) do
    Selectors:DefinePath("warehouse." .. field, UI_PATH .. "." .. field)
end
Selectors:DefineEnum("warehouse.isMode", UI_PATH .. ".mode", { "lumber", "materials" })

local LUMBER = {}
for _, lumber in ipairs(C.LUMBER_DATA) do LUMBER[lumber.id] = lumber end

-- ===== What the queue takes ===================================================

local function _addNeed(out, reagents, n)
    for itemID, reagent in pairs(reagents) do out[itemID] = (out[itemID] or 0) + reagent.qty * n end   -- exception(nullable): the first craft to ask
end
-- { [itemID] = how much of it the craft queue asks for }, lumber too.
Selectors:Register("warehouse.queueNeed", {
    memoized = true, calls = { "recipes.queuedQtyMap", "recipes.db" },
    fn = function(state, ctx)
        local db, out = Selectors:Call("recipes.db", state, ctx), {}
        for recipeID, n in pairs(Selectors:Call("recipes.queuedQtyMap", state, ctx)) do
            local recipe = db[recipeID]
            if recipe then _addNeed(out, recipe.reagents, n) end   -- exception(boundary): a queue from the saved data can hold a recipe no longer in ours
        end
        return out
    end,
})

-- ===== Decor as tiles =========================================================

-- { [itemID] = { { m, qty } } }: the released decor each lumber and material goes into. `m` is
-- the recipe's row of recipes.allRecipes.
Selectors:Register("warehouse.usedIn", {
    memoized = true, calls = { "recipes.decorRecipes", "recipes.db" },
    fn = function(state, ctx)
        local db, out = Selectors:Call("recipes.db", state, ctx), {}
        for _, m in ipairs(Selectors:Call("recipes.decorRecipes", state, ctx)) do
            for itemID, reagent in pairs(db[m.itemID].reagents) do
                if not out[itemID] then out[itemID] = {} end   -- exception(nullable): the first decor that takes it
                table.insert(out[itemID], { m = m, qty = reagent.qty })
            end
        end
        return out
    end,
})

-- tile = { itemID, name, qty, isKnown, expansion, queued }: `qty` of the lumber or material it takes.
local function _tileOrder(a, b)
    if a.isKnown ~= b.isKnown then return a.isKnown end
    if a.name == b.name then return a.itemID < b.itemID end
    return a.name < b.name
end
local TILE_CALLS = { "warehouse.usedIn", "recipes.queuedQtyMap" }
-- The decor `reagentID` goes into; isWanted(m) leaves some out.
local function _tilesOf(reagentID, state, ctx, isWanted)
    local queued, out = Selectors:Call("recipes.queuedQtyMap", state, ctx), {}
    for _, use in ipairs(Selectors:Call("warehouse.usedIn", state, ctx)[reagentID] or {}) do   -- exception(nullable): no decor takes it
        local m = use.m
        if not isWanted or isWanted(m) then
            out[#out + 1] = { itemID = m.itemID, name = m.name, qty = use.qty, isKnown = m.isKnown, expansion = m.expansion,
                              queued = queued[m.itemID] or 0 }   -- exception(nullable): not queued
        end
    end
    table.sort(out, _tileOrder)
    return out
end

-- ===== Lumber: the table ======================================================

-- What the table's head shows (the goblinHead widget); it doesn't sort.
Selectors:Register("warehouse.lumberHead", {
    memoized = true, reads = { "account.config.locale" },
    fn = function()
        local columns = {}
        for i, column in ipairs(C.LUMBER_COLUMNS) do
            columns[i] = { id = column.id, label = _text(column.label), tip = _text(column.label .. "_TIP"), width = column.width, isText = column.isText }
        end
        return { columns = columns, isTSM = false }
    end,
})

-- How many your other characters hold in their own bags and banks.
local function _heldByOthers(itemID, stock)
    local total = 0
    for _, who in ipairs((HDG.TooltipRecipes.CharacterRoster(itemID, stock))) do
        if not who.isCurrent then total = total + who.count end
    end
    return total
end
local function _harvest(achieveID)
    if HDG.AchievementObserver:IsEarned(achieveID) then return { isDone = true } end
    return HDG.AchievementObserver:GetCriteria(achieveID) or {}   -- exception(boundary): the game doesn't know the achievement
end

Selectors:Register("warehouse.lumberRows", {
    memoized = true,
    reads = { "session.resolvers.bag.tick", "session.resolvers.achievementStatus.tick", "session.itemNames.names" },
    calls = { "warehouse.lumberRequired", "warehouse.queueNeed", "characters.reagentStock" },
    fn = function(state, ctx)
        local required, queue = Selectors:Call("warehouse.lumberRequired", state, ctx), Selectors:Call("warehouse.queueNeed", state, ctx)
        local stock, out = Selectors:Call("characters.reagentStock", state, ctx), {}
        for i, lumber in ipairs(C.LUMBER_DATA) do
            local bag, bank, warband = HDG.BagObserver:GetSplitWithVariants(lumber.id)
            local harvest = _harvest(lumber.achieveID)
            out[i] = { itemID = lumber.id, name = lumber.shortName, icon = HDG.ItemNameResolver:ResolveIcon(lumber.id), expansion = lumber.expansion,
                       bag = bag, bank = bank, warband = warband, stock = bag + bank + warband,
                       others = _heldByOthers(lumber.id, stock),
                       queue = queue[lumber.id] or 0, needs = required[lumber.id] or 0,   -- exception(nullable): nothing asks for it
                       isDone = harvest.isDone, harvested = harvest.qty, harvestOf = harvest.reqQty, achieveID = lumber.achieveID }
        end
        return out
    end,
})

-- ===== Lumber: the picked one's decor =========================================

local function _isUncollected(m) return not m.isDecorCollected end   -- as warehouse.lumberRequired counts them

Selectors:Register("warehouse.lumberDecor", {
    memoized = true, calls = { "warehouse.lumberID", unpack(TILE_CALLS) },
    fn = function(state, ctx) return _tilesOf(Selectors:Call("warehouse.lumberID", state, ctx), state, ctx, _isUncollected) end,
})
Selectors:Register("warehouse.lumberTitle", {
    reads = { "account.config.locale" }, calls = { "warehouse.lumberID" },
    fn = function(state, ctx) return _text("WARE_UNCOLLECTED"):format(LUMBER[Selectors:Call("warehouse.lumberID", state, ctx)].shortName) end,
})
Selectors:Register("warehouse.lumberCount", {
    reads = { "account.config.locale" }, calls = { "warehouse.lumberDecor" },
    fn = function(state, ctx)
        local tiles, lumber = Selectors:Call("warehouse.lumberDecor", state, ctx), 0
        if #tiles == 0 then return "" end   -- the line under it says so
        for _, tile in ipairs(tiles) do lumber = lumber + tile.qty end
        return _text("WARE_N_DECOR_LUMBER"):format(#tiles, lumber)
    end,
})
Selectors:Register("warehouse.hasLumberDecor", {
    calls = { "warehouse.lumberDecor" }, fn = function(state, ctx) return #Selectors:Call("warehouse.lumberDecor", state, ctx) > 0 end,
})
Selectors:Register("warehouse.isLumberDone", {
    reads = { "session.resolvers.catalog.tick" }, calls = { "warehouse.lumberDecor" },
    fn = function(state, ctx) return HDG.HousingCatalogObserver:IsReady() and #Selectors:Call("warehouse.lumberDecor", state, ctx) == 0 end,
})

-- ===== Lumber: the farming runs ===============================================

-- Those that gathered something, the newest first.
Selectors:Register("warehouse.historyRows", {
    memoized = true, reads = { "account.characters.*.classFile" }, calls = { "data.farmingRuns" },
    fn = function(state, ctx)
        local out = {}
        for _, run in ipairs(Selectors:Call("data.farmingRuns", state, ctx)) do
            local char = state.account.characters[run.charKey]   -- exception(nullable): deleted since
            if run.gained > 0 then
                out[#out + 1] = { key = "run:" .. run.id, name = run.lumberName, expansion = run.expansion, gained = run.gained, zone = run.zone,
                                  character = run.character, classFile = char and char.classFile, duration = run.duration:match("^%S*"), date = run.date }
            end
        end
        return out
    end,
})
Selectors:Register("warehouse.isHistoryBlank", {
    calls = { "warehouse.historyRows" }, fn = function(state, ctx) return #Selectors:Call("warehouse.historyRows", state, ctx) == 0 end,
})

-- ===== Materials: every one a decor takes =====================================

local IS_SOURCE = {}
for _, source in ipairs(C.WAREHOUSE_SOURCES) do IS_SOURCE[source] = true end
-- "Vendor:2500" is "Vendor"; a material read in game since our data was built is "Other".
local function _sourceOf(itemID)
    local source, baked = HDG.StaticData.Reagents:Get(itemID)   -- exception(nullable): not in our data yet
    source = source and source:match("^%a+")
    return IS_SOURCE[source] and source or "Other", baked
end

local function _addUser(m, user)
    if user.profession ~= "" then m.profs[user.profession] = true end   -- captured before the profession walk
    if user.expansion then m.exps[user.expansion] = true end   -- exception(nullable): a recipe scanned before its expansion was
end
-- What bags and queue don't change: { itemID, name, icon, source, profs, exps }.
Selectors:Register("warehouse.materialFacts", {
    memoized = true, reads = { "session.itemNames.names", "session.resolvers.staticData.tick" },
    calls = { "warehouse.usedIn" },
    fn = function(state, ctx)
        local out = {}
        for itemID, uses in pairs(Selectors:Call("warehouse.usedIn", state, ctx)) do
            if not LUMBER[itemID] then
                local source, baked = _sourceOf(itemID)
                local m = { itemID = itemID, name = W.NameOf(itemID, baked), icon = HDG.ItemNameResolver:ResolveIcon(itemID), source = source, profs = {}, exps = {} }
                for _, use in ipairs(uses) do _addUser(m, use.m) end
                out[#out + 1] = m
            end
        end
        return out
    end,
})
local function _countInto(held, reagents)
    for itemID in pairs(reagents) do
        if not (held[itemID] or LUMBER[itemID]) then   -- exception(nullable): the first recipe that takes it
            local bag, bank, warband = HDG.BagObserver:GetSplitWithVariants(itemID)
            held[itemID] = { bag = bag, bank = bank, warband = warband }
        end
    end
end
-- { [itemID] = { bag, bank, warband } }, all quality ranks together. Apart from the facts, which
-- change with every name that arrives: counting took 47 ms in game.
Selectors:Register("warehouse.held", {
    memoized = true, reads = { "session.resolvers.bag.tick" }, calls = { "recipes.decorItemSet", "recipes.db" },
    fn = function(state, ctx)
        local isDecor, out = Selectors:Call("recipes.decorItemSet", state, ctx), {}
        for itemID, recipe in pairs(Selectors:Call("recipes.db", state, ctx)) do
            if isDecor[itemID] then _countInto(out, recipe.reagents) end
        end
        return out
    end,
})
-- With what is held of each and what the queue needs.
Selectors:Register("warehouse.materials", {
    memoized = true, calls = { "warehouse.materialFacts", "warehouse.held", "warehouse.queueNeed" },
    fn = function(state, ctx)
        local held, need, out = Selectors:Call("warehouse.held", state, ctx), Selectors:Call("warehouse.queueNeed", state, ctx), {}
        for i, m in ipairs(Selectors:Call("warehouse.materialFacts", state, ctx)) do
            local h = held[m.itemID]
            out[i] = { itemID = m.itemID, name = m.name, icon = m.icon, source = m.source, profs = m.profs, exps = m.exps,
                       bag = h.bag, bank = h.bank, warband = h.warband, have = h.bag + h.bank + h.warband, need = need[m.itemID] or 0 }   -- exception(nullable): the queue takes none
        end
        return out
    end,
})

-- ===== Materials: the filters =================================================

Selectors:Register("warehouse.ticks", {
    memoized = true, reads = { UI_PATH .. ".ticks", "account.characters.*.professions", "session.identity.charKey" },
    fn = function(state)
        local out = {}
        for tick in pairs(WF.Ticks(state)) do out[tick] = true end
        return out
    end,
})
-- The ask HDG.WarehouseFilters answers. Its shape is documented there.
Selectors:Register("warehouse.ask", {
    memoized = true, reads = { "account.characters.*.professions", "session.identity.charKey" },
    calls = { "warehouse.ticks", "warehouse.search", "warehouse.onHand", "warehouse.queueNeeds" },
    fn = function(state, ctx)
        return { byGroup    = CF.ByGroup(Selectors:Call("warehouse.ticks", state, ctx)),
                 needle     = Selectors:Call("warehouse.search", state, ctx):lower():match("^%s*(.-)%s*$"),
                 onHand     = Selectors:Call("warehouse.onHand", state, ctx),
                 queueNeeds = Selectors:Call("warehouse.queueNeeds", state, ctx),
                 mine       = RM.MyProfessions(state) }
    end,
})
Selectors:Register("warehouse.filterActive", {
    calls = { "warehouse.ticks", "warehouse.search", "warehouse.onHand", "warehouse.queueNeeds" },
    fn = function(state, ctx)
        return next(Selectors:Call("warehouse.ticks", state, ctx)) ~= nil or Selectors:Call("warehouse.search", state, ctx) ~= ""
            or Selectors:Call("warehouse.onHand", state, ctx) or Selectors:Call("warehouse.queueNeeds", state, ctx)   -- exception(false-positive): any of the four, not a default
    end,
})
Selectors:Register("warehouse.menuTicks", {
    memoized = true, calls = { "warehouse.ticks" },
    fn = function(state, ctx) return RM.MenuTicks(Selectors:Call("warehouse.ticks", state, ctx)) end,
})
for _, menu in ipairs(C.WAREHOUSE_FILTER_MENUS) do
    local counts = "warehouse.filterCounts_" .. menu.id
    Selectors:Register(counts, {
        memoized = true, calls = { "warehouse.ask", "warehouse.materials" },
        fn = function(state, ctx) return WF.Counts(Selectors:Call("warehouse.ask", state, ctx), Selectors:Call("warehouse.materials", state, ctx), menu.id) end,
    })
    -- Named by the menu button, not bound: read when the menu opens.
    Selectors:Register("warehouse.filterMenu_" .. menu.id, {
        reads = { "account.config.locale", "account.config.scheme", "session.itemNames.names" }, calls = { counts, "warehouse.ticks" },
        fn = function(state, ctx)
            return RM.MenuRows(menu.id, CF.MenuValues(menu.id, Selectors:Call(counts, state, ctx), Selectors:Call("warehouse.ticks", state, ctx)))
        end,
    })
    Selectors:Register("warehouse.filterMenuCount_" .. menu.id, {
        calls = { "warehouse.ticks" }, fn = function(state, ctx) return RM.CountTicks(Selectors:Call("warehouse.ticks", state, ctx), menu.id) end,
    })
end

-- ===== Materials: the list ====================================================

-- What is on hand first, then by name.
local function _materialOrder(a, b)
    if (a.have > 0) ~= (b.have > 0) then return a.have > 0 end
    if a.name == b.name then return a.itemID < b.itemID end
    return a.name < b.name
end
-- { { source, list } }: what the filters leave, by where it comes from.
Selectors:Register("warehouse.sections", {
    memoized = true, calls = { "warehouse.materials", "warehouse.ask" },
    fn = function(state, ctx)
        local ask, by, out = Selectors:Call("warehouse.ask", state, ctx), {}, {}
        for _, source in ipairs(C.WAREHOUSE_SOURCES) do by[source] = {} end
        for _, m in ipairs(Selectors:Call("warehouse.materials", state, ctx)) do
            if WF.Passes(ask, m) then table.insert(by[m.source], m) end
        end
        for _, source in ipairs(C.WAREHOUSE_SOURCES) do
            table.sort(by[source], _materialOrder)
            if #by[source] > 0 then out[#out + 1] = { source = source, list = by[source] } end
        end
        return out
    end,
})
-- section  = { kind, key, source, label, count, isFolded, isBand }: a band to HDG.ListWalk
-- material = { kind, key, itemID, m }: m a row of warehouse.materials
Selectors:Register("warehouse.materialRows", {
    memoized = true, reads = { "account.config.locale", UI_PATH .. ".collapsed" }, calls = { "warehouse.sections" },
    fn = function(state, ctx)
        local folded, out = state.session.ui.warehouse.collapsed, {}
        for _, section in ipairs(Selectors:Call("warehouse.sections", state, ctx)) do
            local isFolded = folded[section.source] == true
            out[#out + 1] = { kind = "section", key = "s:" .. section.source, source = section.source, isBand = true, label = _text("WARE_SRC_" .. section.source:upper()),
                              count = #section.list, isFolded = isFolded }
            if not isFolded then
                for _, m in ipairs(section.list) do out[#out + 1] = { kind = "material", key = "m:" .. m.itemID, itemID = m.itemID, m = m } end
            end
        end
        return out
    end,
})
Selectors:Register("warehouse.countLabel", {
    reads = { "account.config.locale" }, calls = { "warehouse.sections" },
    fn = function(state, ctx)
        local n = 0
        for _, section in ipairs(Selectors:Call("warehouse.sections", state, ctx)) do n = n + #section.list end
        return W.Many("WARE_N_MATERIALS", n)
    end,
})
Selectors:Register("warehouse.isBlank", {
    calls = { "warehouse.sections" }, fn = function(state, ctx) return #Selectors:Call("warehouse.sections", state, ctx) == 0 end,
})

-- ===== Materials: the picked one's page =======================================

-- The picked one while it is listed, else the first the queue needs, else the first.
Selectors:Register("warehouse.material", {
    memoized = true, reads = { UI_PATH .. ".materialID" }, calls = { "warehouse.sections" },
    fn = function(state, ctx)
        local picked, first, needed = state.session.ui.warehouse.materialID, nil, nil
        for _, section in ipairs(Selectors:Call("warehouse.sections", state, ctx)) do
            for _, m in ipairs(section.list) do
                if m.itemID == picked then return m end
                first, needed = first or m, needed or m.need > 0 and m or nil   -- exception(false-positive): the first of each found, not defaults
            end
        end
        return needed or first or false   -- exception(nullable): nothing is listed
    end,
})
Selectors:Register("warehouse.hasPage", {
    calls = { "warehouse.isMode_materials", "warehouse.material" },
    fn = function(state, ctx) return Selectors:Call("warehouse.isMode_materials", state, ctx) and Selectors:Call("warehouse.material", state, ctx) ~= false end,
})

-- warehouse.page.<name> = spec.fn(material, state, ctx), or `blank` with none listed.
local function _ofPage(name, blank, spec)
    local calls = { "warehouse.material" }
    for _, call in ipairs(spec.calls or {}) do calls[#calls + 1] = call end   -- exception(optional): most need only the material
    Selectors:Register("warehouse.page." .. name, {
        memoized = spec.memoized, reads = spec.reads, calls = calls,
        fn = function(state, ctx)
            local m = Selectors:Call("warehouse.material", state, ctx)
            if not m then return blank end
            return spec.fn(m, state, ctx)
        end,
    })
end

_ofPage("name", "", { fn = function(m) return m.name end })
_ofPage("icon", nil, { fn = function(m) return m.icon end })
_ofPage("facts", "", {
    reads = { "account.config.locale", "account.prices", "account.config.preferredPriceAddon", "session.resolvers.prices.tick" },
    fn = function(m)
        local price, source = HDG.PriceSource:GetItemPrice(m.itemID), _text("WARE_SRC_" .. m.source:upper())   -- exception(nullable): no price source knows it
        return price and _text("WARE_FACTS"):format(source, HDG.Format.ShortMoney(price)) or _text("WARE_FACTS_NO_PRICE"):format(source)
    end,
})
for name, field in pairs({ bag = "bag", bank = "bank", warband = "warband", stock = "have" }) do
    _ofPage(name, "", { fn = function(m) return BreakUpLargeNumbers(m[field]) end })
end

-- line = { key, label, value }
_ofPage("others", {}, {
    memoized = true, reads = { "account.config.locale", "account.config.scheme", "account.reagentVariants" },   -- the roster adds up a reagent's qualities
    calls = { "characters.reagentStock" },
    fn = function(m, state, ctx)
        local out = {}
        for _, who in ipairs((HDG.TooltipRecipes.CharacterRoster(m.itemID, Selectors:Call("characters.reagentStock", state, ctx)))) do
            if not who.isCurrent then out[#out + 1] = { key = "who:" .. #out, label = HDG.Theme:ClassName(who.name, who.classFile), value = BreakUpLargeNumbers(who.count) } end
        end
        if #out == 0 then out[1] = { key = "none", label = _text("WARE_NONE_ELSEWHERE"), value = "" } end
        return out
    end,
})
_ofPage("queueText", "", {
    reads = { "account.config.locale", "account.config.scheme" },
    fn = function(m)
        if m.need == 0 then return "" end
        return m.have < m.need and W.Low(_text("WARE_N_SHORT"):format(m.need - m.have)) or W.Ok(_text("WARE_ENOUGH"))
    end,
})
_ofPage("queueRows", {}, {
    memoized = true, reads = { "account.config.locale" }, calls = { "warehouse.page.tiles" },
    fn = function(_, state, ctx)
        local out = {}
        for _, tile in ipairs(Selectors:Call("warehouse.page.tiles", state, ctx)) do
            if tile.queued > 0 then out[#out + 1] = { key = "q:" .. tile.itemID, label = tile.queued .. " " .. tile.name, value = BreakUpLargeNumbers(tile.queued * tile.qty) } end
        end
        if #out == 0 then out[1] = { key = "none", label = _text("WARE_QUEUE_NONE"), value = "" } end
        return out
    end,
})
_ofPage("tiles", {}, { memoized = true, calls = TILE_CALLS, fn = function(m, state, ctx) return _tilesOf(m.itemID, state, ctx) end })
_ofPage("usedTitle", "", {
    reads = { "account.config.locale" }, calls = { "warehouse.page.tiles" },
    fn = function(_, state, ctx) return _text("WARE_USED_IN"):format(#Selectors:Call("warehouse.page.tiles", state, ctx)) end,
})
_ofPage("knownText", "", {
    reads = { "account.config.locale" }, calls = { "warehouse.page.tiles" },
    fn = function(_, state, ctx)
        local n = 0
        for _, tile in ipairs(Selectors:Call("warehouse.page.tiles", state, ctx)) do n = n + (tile.isKnown and 1 or 0) end
        return _text("WARE_N_KNOWN"):format(n)
    end,
})
-- A handful of pictures are large.
_ofPage("tile", P.TILES[1], {
    calls = { "warehouse.page.tiles" },
    fn = function(_, state, ctx)
        local n = #Selectors:Call("warehouse.page.tiles", state, ctx)
        for _, tile in ipairs(P.TILES) do
            if n <= tile.most then return tile end
        end
    end,
})
for name, field in pairs({ tileColumns = "across", tileWidth = "width", tileHeight = "height" }) do
    Selectors:Register("warehouse.page." .. name, {
        calls = { "warehouse.page.tile" }, fn = function(state, ctx) return Selectors:Call("warehouse.page.tile", state, ctx)[field] end,
    })
end
