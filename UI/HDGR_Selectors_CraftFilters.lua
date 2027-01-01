-- HDGR_Selectors_CraftFilters.lua
-- ============================================================================
-- Recipes' filters and what they leave: the ask, the menus with a count beside every value,
-- the chips under the search, the list's heading and its rows, grouped by profession, by how
-- much of the materials there is, or by expansion. What a tick means is HDG.CraftFilters; the
-- queue's list is HDGR_Selectors_CraftQueue.lua. Rows carry plain words and numbers; the row
-- factory owns every colour.

HDG = HDG or {}
local Selectors = HDG.Selectors
local C  = HDG.Constants
local CF = HDG.CraftFilters
local RM = HDG.RecipeModels
local ST = HDG.SearchText

local UI_PATH = "session.ui.recipes"

local function _text(key) return HDG.Locale:Get(key) end

for _, field in ipairs({ "canCraft", "viewMode", "groupBy" }) do
    Selectors:DefinePath("recipes." .. field, UI_PATH .. "." .. field)
end
Selectors:DefineEnumOver("recipes.isViewMode", "recipes.viewMode", { "all", "queue" })

-- The menus filter the All list: the queue has none.
Selectors:Register("recipes.menusOpen", {
    reads = { UI_PATH .. ".menusOpen" }, calls = { "recipes.isViewMode_all" },
    fn = function(state, ctx) return state.session.ui.recipes.menusOpen and Selectors:Call("recipes.isViewMode_all", state, ctx) end,
})

-- ===== What the filters ask ===================================================

-- Every tick, the saved ones among them.
Selectors:Register("recipes.ticks", {
    memoized = true,
    reads = { UI_PATH .. ".ticks", CF.PATHS.prof, CF.PATHS.exp, "session.identity.charKey", "account.characters.*.professions" },
    fn = function(state) return CF.Ticks(state) end,
})

-- The recipes that craft decor the game has released.
Selectors:Register("recipes.decorRecipes", {
    memoized = true,
    calls = { "recipes.allRecipes", "recipes.decorItemSet" },
    fn = function(state, ctx)
        local isDecor, out = Selectors:Call("recipes.decorItemSet", state, ctx), {}
        for _, m in ipairs(Selectors:Call("recipes.allRecipes", state, ctx)) do
            if isDecor[m.itemID] then out[#out + 1] = m end
        end
        return out
    end,
})

-- What the search reads of each recipe: its name, its profession and its materials.
Selectors:Register("recipes.texts", {
    memoized = true,
    reads = { "session.itemNames.names" },
    calls = { "recipes.decorRecipes", "recipes.db" },
    fn = function(state, ctx)
        local db, out, parts = Selectors:Call("recipes.db", state, ctx), {}, {}
        for _, m in ipairs(Selectors:Call("recipes.decorRecipes", state, ctx)) do
            wipe(parts)
            parts[1], parts[2] = m.name, m.profession
            for itemID, info in pairs(db[m.itemID].reagents or {}) do   -- exception(nullable): a seed recipe listed without reagents
                parts[#parts + 1] = HDG.Format.LocalItemName(itemID, info.name)
            end
            out[m.itemID] = HDG.SearchText.Loose(table.concat(parts, "\n"))
        end
        return out
    end,
})

-- The share of a recipe's materials on hand, 0 to 1. Each recipe is asked alone: the queue is
-- what counts a stack once (HDG.PowerCrafter:Plan).
local function _coverage(reagents, counts)
    local have, need = 0, 0
    for itemID, info in pairs(reagents or {}) do   -- exception(nullable): a seed recipe listed without reagents
        have = have + math.min(counts[itemID], info.qty)
        need = need + info.qty
    end
    return need > 0 and have / need or 0
end
-- Each count is asked of the bags once: recipes share their materials.
local function _countedOnce(counts)
    return setmetatable({}, { __index = function(seen, itemID)
        seen[itemID] = counts[itemID] or 0   -- exception(boundary): sparse bag map
        return rawget(seen, itemID)
    end })
end
-- Not off recipes.decorRecipes: that list is rebuilt for every name that arrives and every decor
-- collected, and the bags would be counted again (31 ms in game).
Selectors:Register("recipes.coverage", {
    memoized = true,
    reads = { "session.resolvers.bag.tick" },
    calls = { "recipes.decorItemSet", "recipes.db" },
    fn = function(state, ctx)
        local isDecor, counts, out = Selectors:Call("recipes.decorItemSet", state, ctx), _countedOnce(HDG.BagObserver:GetCounts()), {}
        for itemID, recipe in pairs(Selectors:Call("recipes.db", state, ctx)) do
            if isDecor[itemID] then out[itemID] = _coverage(recipe.reagents, counts) end
        end
        return out
    end,
})

-- The ask HDG.CraftFilters answers. Its shape is documented there.
Selectors:Register("recipes.ask", {
    memoized = true,
    reads = { "account.characters.*.professions", "session.identity.charKey" },
    calls = { "recipes.ticks", "recipes.searchQuery", "recipes.canCraft", "recipes.knowledge", "recipes.coverage", "recipes.texts" },
    fn = function(state, ctx)
        local words = HDG.SearchText.Words(Selectors:Call("recipes.searchQuery", state, ctx))
        return {
            byGroup   = CF.ByGroup(Selectors:Call("recipes.ticks", state, ctx)),
            words     = words,
            canCraft  = Selectors:Call("recipes.canCraft", state, ctx),
            mine      = RM.MyProfessions(state),
            knowledge = Selectors:Call("recipes.knowledge", state, ctx),
            coverage  = Selectors:Call("recipes.coverage", state, ctx),
            texts     = #words > 0 and Selectors:Call("recipes.texts", state, ctx) or nil,
        }
    end,
})
-- Is there anything to clear?
Selectors:Register("recipes.filterActive", {
    calls = { "recipes.ticks", "recipes.searchQuery", "recipes.canCraft" },
    fn = function(state, ctx)
        return next(Selectors:Call("recipes.ticks", state, ctx)) ~= nil
            or Selectors:Call("recipes.searchQuery", state, ctx) ~= "" or Selectors:Call("recipes.canCraft", state, ctx)   -- exception(false-positive): either tick, not a default
    end,
})
for name, tick in pairs({ knownOnly = CF.Tick("by", "any"), uncollectedOnly = CF.Tick("own", "no") }) do
    Selectors:Register("recipes." .. name, {
        calls = { "recipes.ticks" },
        fn = function(state, ctx) return Selectors:Call("recipes.ticks", state, ctx)[tick] == true end,
    })
end

-- ===== What is left ===========================================================

Selectors:Register("recipes.shown", {
    memoized = true,
    calls = { "recipes.decorRecipes", "recipes.ask" },
    fn = function(state, ctx)
        local ask, out = Selectors:Call("recipes.ask", state, ctx), {}
        for _, m in ipairs(Selectors:Call("recipes.decorRecipes", state, ctx)) do
            if CF.Passes(ask, m) then out[#out + 1] = m end
        end
        return out
    end,
})

-- "36 recipes, 29 known"
Selectors:Register("recipes.countLabel", {
    reads = { "account.config.locale" }, calls = { "recipes.shown", "recipes.knowledge" },
    fn = function(state, ctx)
        local shown, K, known = Selectors:Call("recipes.shown", state, ctx), Selectors:Call("recipes.knowledge", state, ctx), 0
        for _, m in ipairs(shown) do
            if CF.IsKnown(K, m.itemID) then known = known + 1 end
        end
        if #shown == 0 then return _text("REC_COUNT_NONE") end
        return (#shown == 1 and _text("REC_COUNT_ONE") or _text("REC_COUNT"):format(#shown)) .. _text("REC_COUNT_KNOWN"):format(known)
    end,
})

-- Blank only once the catalog is in: a cold load has no recipes yet to have filtered out.
Selectors:Register("recipes.isBlank", {
    calls = { "recipes.shown", "recipes.isViewMode_all", "catalog.isReady" },
    fn = function(state, ctx)
        return Selectors:Call("recipes.isViewMode_all", state, ctx) and #Selectors:Call("recipes.shown", state, ctx) == 0
            and Selectors:Call("catalog.isReady", state, ctx) == true
    end,
})
Selectors:Register("recipes.blankText", {
    reads = { "account.config.locale" }, calls = { "recipes.searchQuery" },
    fn = function(state, ctx)
        local query = HDG.Format.Trim(Selectors:Call("recipes.searchQuery", state, ctx))
        return query == "" and _text("REC_BLANK_FILTERS") or _text("REC_BLANK_SEARCH"):format(query)
    end,
})
-- How many the list would hold in every profession; 0 unless the professions are what hides them.
Selectors:Register("recipes.elsewhereCount", {
    calls = { "recipes.isBlank", "recipes.ask", "recipes.decorRecipes" },
    fn = function(state, ctx)
        local ask, n = Selectors:Call("recipes.ask", state, ctx), 0
        if not (ask.byGroup.prof and Selectors:Call("recipes.isBlank", state, ctx)) then return 0 end
        for _, m in ipairs(Selectors:Call("recipes.decorRecipes", state, ctx)) do
            if CF.Passes(ask, m, "prof") then n = n + 1 end
        end
        return n
    end,
})
Selectors:Register("recipes.hasElsewhere", {
    calls = { "recipes.elsewhereCount" },
    fn = function(state, ctx) return Selectors:Call("recipes.elsewhereCount", state, ctx) > 0 end,
})
Selectors:Register("recipes.elsewhereText", {
    reads = { "account.config.locale" }, calls = { "recipes.elsewhereCount" },
    fn = function(state, ctx) return _text("REC_LOOK_EVERYWHERE"):format(Selectors:Call("recipes.elsewhereCount", state, ctx)) end,
})

-- ===== The Filters bar ========================================================

local _countTicks = HDG.VendorFilters.CountTicks
-- The Filters button's badge: every tick is in one of its menus.
Selectors:Register("recipes.menuTickCount", {
    calls = { "recipes.ticks" },
    fn = function(state, ctx) return _countTicks(Selectors:Call("recipes.ticks", state, ctx)) end,
})
-- The ticks as the menus show them: "All professions" is on while no profession is.
Selectors:Register("recipes.menuTicks", {
    memoized = true,
    calls = { "recipes.ticks" },
    fn = function(state, ctx)
        local ticks, out = Selectors:Call("recipes.ticks", state, ctx), {}
        for tick in pairs(ticks) do out[tick] = true end
        for _, group in ipairs({ "prof", "exp" }) do
            if _countTicks(ticks, group) == 0 then out[CF.Tick(group, CF.ALL)] = true end
        end
        return out
    end,
})

local DIVIDER = { kind = "divider" }

-- "29/36": how many of a profession's recipes someone knows, read as the row draws.
local function _knownOf(tick)
    return function()
        local counts = Selectors:Call("recipes.counts_prof", HDG.Store:GetState(), {})
        return (counts.known[tick] or 0) .. "/" .. (counts.all[tick] or 0)   -- exception(nullable): nothing under it with the other filters
    end
end
local LUMBER = {}
for _, l in ipairs(C.LUMBER_DATA) do LUMBER[l.expansion] = l end

-- What a value's row holds beside its name, by menu. Goblin's two long menus read the same.
RM.DressMenuRow = {}
function RM.DressMenuRow.prof(row, entry)
    local atlas = HDG.Format.ProfessionAtlas(entry.value)   -- exception(nullable): "My professions" has no icon
    if atlas then row.text = ("|A:%s:16:16|a "):format(atlas) .. entry.label end
end
function RM.DressMenuRow.exp(row, entry)
    row.swatch = HDG.Expansion.GetColor(entry.value)
    local lumber = LUMBER[entry.value]   -- exception(nullable): an expansion without a lumber of its own
    if lumber then row.text = entry.label .. "  " .. HDG.Theme:ColorCode("ondark.accent") .. HDG.Format.LocalItemName(lumber.id, lumber.name) .. "|r" end
end

local DRESS = { exp = RM.DressMenuRow.exp }
function DRESS.prof(row, entry)
    row.right = _knownOf(entry.tick)
    RM.DressMenuRow.prof(row, entry)
end

local ALL_ROW = { prof = "REC_ALL_PROFESSIONS", exp = "RS_ALL_EXPANSIONS" }
local function _allRow(group)
    local tick = CF.Tick(group, CF.ALL)
    return { kind = "checkbox", value = tick, text = _text(ALL_ROW[group]), right = group == "prof" and _knownOf(tick) or nil }
end
local function _valueRow(menu, entry)
    local row = { kind = "checkbox", value = entry.tick, text = entry.label }
    if DRESS[menu.id] then DRESS[menu.id](row, entry) end   -- exception(optional): the other menus' rows are a name and a count
    return row
end

-- "My professions" and "All ..." stand over the rest; under Learned by, the characters come
-- after "any" and "nobody".
local PLACE = { ["by:any"] = true, ["by:none"] = true }
local function _addHead(rows, menu, values)
    if menu.id == "prof" then rows[1] = { kind = "title", text = _text("REC_HEAD_PROF"), right = _text("REC_HEAD_KNOWN") } end
    if values[1].value == CF.ANY then rows[#rows + 1] = _valueRow(menu, table.remove(values, 1)) end
    if not ALL_ROW[menu.id] then return end   -- exception(false-positive): only the two long menus have one
    rows[#rows + 1] = _allRow(menu.id)
    rows[#rows + 1] = DIVIDER
end
local function _menuRows(menu, counts, ticks, me)
    local values, rows, wasPlace = CF.MenuValues(menu.id, counts, ticks, me), {}, false
    if #values == 0 then return { { kind = "title", text = _text("DECOR_FM_NONE_FIT") } } end
    _addHead(rows, menu, values)
    for _, entry in ipairs(values) do
        if wasPlace and not PLACE[entry.tick] then rows[#rows + 1] = DIVIDER end
        wasPlace = PLACE[entry.tick] == true
        rows[#rows + 1] = _valueRow(menu, entry)
    end
    return rows
end

for _, menu in ipairs(C.CRAFT_FILTER_MENUS) do
    local counts = "recipes.counts_" .. menu.id   -- { all, known }, each { [tick] = n }
    Selectors:Register(counts, {
        memoized = true, calls = { "recipes.ask", "recipes.decorRecipes" },
        fn = function(state, ctx)
            local all, known = CF.Counts(Selectors:Call("recipes.ask", state, ctx), Selectors:Call("recipes.decorRecipes", state, ctx), menu.id)
            return { all = all, known = known }
        end,
    })
    Selectors:Register("recipes.filterCounts_" .. menu.id, {
        calls = { counts }, fn = function(state, ctx) return Selectors:Call(counts, state, ctx).all end,
    })
    -- Named by the menu button, not bound: read when the menu opens.
    Selectors:Register("recipes.filterMenu_" .. menu.id, {
        reads = { "account.config.locale", "account.config.scheme", "session.itemNames.names", "session.identity.name" },
        calls = { counts, "recipes.ticks" },
        fn = function(state, ctx)
            return _menuRows(menu, Selectors:Call(counts, state, ctx).all, Selectors:Call("recipes.ticks", state, ctx), state.session.identity.name)
        end,
    })
    Selectors:Register("recipes.filterMenuCount_" .. menu.id, {
        calls = { "recipes.ticks" },
        fn = function(state, ctx) return _countTicks(Selectors:Call("recipes.ticks", state, ctx), menu.id) end,
    })
end

-- ===== Under the search: what is ticked =======================================
-- One chip per tick without a box of its own beside them, in the menus' order, then by name;
-- Clear all is the last.

local MENU_ORDER, HAS_BOX = {}, { ["by:any"] = true, ["own:no"] = true }
for i, menu in ipairs(C.CRAFT_FILTER_MENUS) do MENU_ORDER[menu.id] = i end

Selectors:Register("recipes.chips", {
    memoized = true,
    reads = { "account.config.locale", "session.identity.name" },
    calls = { "recipes.ticks", "recipes.filterActive" },
    fn = function(state, ctx)
        local out = {}
        if not Selectors:Call("recipes.filterActive", state, ctx) then return out end
        for tick in pairs(Selectors:Call("recipes.ticks", state, ctx)) do
            local group, value = CF.Split(tick)
            if not HAS_BOX[tick] then
                out[#out + 1] = { tick = tick, order = MENU_ORDER[group],
                                  label = _text("DECOR_CHIP_VALUE"):format(CF.ChipLabel(group, value, state.session.identity.name)) }
            end
        end
        table.sort(out, function(a, b)
            if a.order ~= b.order then return a.order < b.order end
            return a.label < b.label
        end)
        out[#out + 1] = { isClear = true, label = _text("COMMON_CLEAR_ALL") }
        return out
    end,
})

-- ===== How the list is grouped ================================================

Selectors:Register("recipes.groupMenuItems", {
    reads = { "account.config.locale" },
    fn = function()
        local items = {}
        for i, id in ipairs(C.CRAFT_GROUPS) do items[i] = { value = id, text = _text("REC_BY_" .. id:upper()) } end
        return items
    end,
})
Selectors:Register("recipes.groupMenuTicks", {
    calls = { "recipes.groupBy" },
    fn = function(state, ctx) return { [Selectors:Call("recipes.groupBy", state, ctx)] = true } end,
})
Selectors:Register("recipes.groupButtonText", {
    reads = { "account.config.locale" }, calls = { "recipes.groupBy" },
    fn = function(state, ctx) return _text("REC_BY_" .. Selectors:Call("recipes.groupBy", state, ctx):upper()) end,
})

-- ===== The rows ===============================================================
-- header = { kind, key, label, count, collapsed, atlas?, color?, isBand = true }
-- recipe = { kind, key, itemID, name, isCollected, known = "you"|"alt"|"none", alt?, part,
--            uses?, queued }
-- Rows are reused across rebuilds, one table per key, as Recipe Sources' are (and why it is
-- safe is told there: recipeSources._rowCache).

Selectors:Register("recipes._rowCache", { memoized = true, reads = {}, fn = function() return {} end })

local _put, _rowFor = HDG.Memo.Put, HDG.Memo.RowFor

-- "Uses 5 Mote of Light", for a recipe the search found by a material alone.
local function _usesText(ask, m, db)
    local missing = ST.Missing(ST.Loose(m.name .. "\n" .. m.profession), ask.words)
    if not missing then return nil end
    local best
    for itemID, info in pairs(db[m.itemID].reagents) do
        local name = HDG.Format.LocalItemName(itemID, info.name)
        if ST.Says(ST.Loose(name), missing) and (not best or name < best.name) then best = { name = name, qty = info.qty } end
    end
    return _text("REC_USES"):format(best.qty, best.name)
end

local function _recipeRow(cache, m, x)
    local row, known = _rowFor(cache, "r:" .. m.itemID, "recipe"), RM.KnownState(x.K, m.itemID)
    row.itemID, row.name, row.isCollected = m.itemID, m.name, m.isDecorCollected
    row.known, row.part = known, x.ask.coverage[m.itemID]
    row.queued = x.queued[m.itemID] or 0   -- exception(nullable): not queued
    _put(row, "alt", known == "alt" and x.K.altChars[m.itemID][1] or nil)
    _put(row, "uses", _usesText(x.ask, m, x.db))
    return row
end

local function _byName(a, b) return a.name < b.name end

-- How each grouping sorts a recipe, and the groups in the order they stand.
local GROUPS = {}
GROUPS.profession = {
    of = function(m) return "P:" .. m.profession end,
    header = function(row, m)
        row.label = m.profession
        _put(row, "atlas", HDG.Format.ProfessionAtlas(m.profession))
    end,
    place = function(m) return m.profession end,
}
local BUCKET_PLACE = {}
for i, b in ipairs(CF.BUCKETS) do BUCKET_PLACE[b.id] = i end
GROUPS.materials = {
    of = function(m, coverage) return "B:" .. CF.Bucket(coverage[m.itemID]) end,
    header = function(row, m, coverage) row.label = _text("REC_HAVE_" .. CF.Bucket(coverage[m.itemID]):upper()) end,
    place = function(m, coverage) return BUCKET_PLACE[CF.Bucket(coverage[m.itemID])] end,
    byPart = true,
}
GROUPS.expansion = {
    of = function(m) return "E:" .. (m.expansion or "?") end,   -- exception(nullable): a recipe scanned before its expansion was
    header = function(row, m)
        row.label = m.expansion or _text("DQ_EXP_UNKNOWN")   -- exception(nullable): as above
        _put(row, "color", HDG.Expansion.GetColor(m.expansion))
    end,
    place = function(m) return -(HDG.Expansion.GetIndex(m.expansion) or 0) end,   -- exception(nullable): as above; the newest first
}

local function _group(shown, by, coverage)
    local groups, order = {}, {}
    for _, m in ipairs(shown) do
        local key = by.of(m, coverage)
        local g = groups[key]
        if not g then
            g = { key = key, first = m, place = by.place(m, coverage), list = {} }
            groups[key], order[#order + 1] = g, g
        end
        g.list[#g.list + 1] = m
    end
    table.sort(order, function(a, b) return a.place < b.place end)
    return order
end
local function _sortGroup(list, by, coverage)
    table.sort(list, not by.byPart and _byName or function(a, b)
        local x, y = coverage[a.itemID], coverage[b.itemID]
        if x ~= y then return x > y end
        return a.name < b.name
    end)
end

Selectors:Register("recipes.listRows", {
    memoized = true,
    reads = { UI_PATH .. ".collapsed", "account.config.locale", "session.itemNames.names" },
    calls = { "recipes.shown", "recipes.ask", "recipes.db", "recipes.groupBy", "recipes.queuedQtyMap", "recipes.knowledge", "recipes._rowCache" },
    fn = function(state, ctx)
        local function read(name) return Selectors:Call(name, state, ctx) end
        local x = { ask = read("recipes.ask"), K = read("recipes.knowledge"), queued = read("recipes.queuedQtyMap"), db = read("recipes.db") }
        local cache, by, collapsed, out = read("recipes._rowCache"), GROUPS[read("recipes.groupBy")], state.session.ui.recipes.collapsed, {}
        for _, g in ipairs(_group(read("recipes.shown"), by, x.ask.coverage)) do
            local header = _rowFor(cache, g.key, "header")
            by.header(header, g.first, x.ask.coverage)
            header.count, header.collapsed = tostring(#g.list), collapsed[g.key] == true
            out[#out + 1] = header
            if not header.collapsed then
                _sortGroup(g.list, by, x.ask.coverage)
                for _, m in ipairs(g.list) do out[#out + 1] = _recipeRow(cache, m, x) end
            end
        end
        return out
    end,
})
