-- HDGR_Selectors_RepFilters.lua
-- ============================================================================
-- Reputations' filters and what they leave: the ask, the menus with a count beside every
-- value, the chips under the search, and the list -- by progress (what can be bought first,
-- then the nearest to the next standing), by expansion or by zone. What a tick means is
-- HDG.RepFilters; the reputations and where the player stands are
-- HDGR_Selectors_Reputations.lua (HDG.RepModels). The row factory owns every colour.

HDG = HDG or {}
local Selectors = HDG.Selectors
local C  = HDG.Constants
local RF = HDG.RepFilters
local RM = HDG.RepModels

local UI_PATH = "session.ui.reputations"

local function _text(key) return HDG.Locale:Get(key) end

for _, key in ipairs({ "searchQuery", "ticks", "canBuy", "needRep", "myFaction", "groupBy", "menusOpen" }) do
    Selectors:DefinePath("reputations." .. key, UI_PATH .. "." .. key)
end

-- ===== What the filters ask ===================================================

-- The ask HDG.RepFilters answers. Its shape is documented there.
Selectors:Register("reputations.ask", {
    memoized = true,
    calls = { "reputations.ticks", "reputations.searchQuery", "reputations.canBuy", "reputations.needRep", "reputations.myFaction", "reputations.stats" },
    fn = function(state, ctx)
        local function read(name) return Selectors:Call("reputations." .. name, state, ctx) end
        return { byGroup = RF.ByGroup(read("ticks")), words = HDG.SearchText.Words(read("searchQuery")),
                 canBuy = read("canBuy"), needRep = read("needRep"), myFaction = read("myFaction"), stats = read("stats") }
    end,
})
-- Is there anything to clear?
Selectors:Register("reputations.filterActive", {
    calls = { "reputations.ticks", "reputations.searchQuery", "reputations.canBuy", "reputations.needRep", "reputations.myFaction" },
    fn = function(state, ctx)
        local function read(name) return Selectors:Call("reputations." .. name, state, ctx) end
        return next(read("ticks")) ~= nil or read("searchQuery") ~= "" or read("canBuy") or read("needRep") or read("myFaction")   -- exception(false-positive): any of the ticks, not a default
    end,
})

Selectors:Register("reputations.filtered", {
    memoized = true,
    calls = { "reputations.index", "reputations.ask" },
    fn = function(state, ctx)
        local ask, out = Selectors:Call("reputations.ask", state, ctx), {}
        for _, rep in ipairs(Selectors:Call("reputations.index", state, ctx).list) do
            if RF.Passes(ask, rep) then out[#out + 1] = rep end
        end
        return out
    end,
})

-- ===== The list's heading, and an empty list ==================================

Selectors:Register("reputations.countLabel", {
    reads = { "account.config.locale" },
    calls = { "reputations.filtered", "reputations.filterActive", "reputations.isLoading" },
    fn = function(state, ctx)
        local n = #Selectors:Call("reputations.filtered", state, ctx)
        if Selectors:Call("reputations.isLoading", state, ctx) then return "" end
        if n == 0 then return _text("REP_FOUND_NONE") end
        if not Selectors:Call("reputations.filterActive", state, ctx) then return _text("REP_COUNT"):format(n) end
        return n == 1 and _text("REP_FOUND_ONE") or _text("REP_FOUND"):format(n)
    end,
})
Selectors:Register("reputations.isBlank", {
    calls = { "reputations.filtered" },
    fn = function(state, ctx) return #Selectors:Call("reputations.filtered", state, ctx) == 0 end,
})
Selectors:Register("reputations.blankText", {
    reads = { "account.config.locale" },
    calls = { "reputations.isLoading" },
    fn = function(state, ctx) return _text(Selectors:Call("reputations.isLoading", state, ctx) and "DECOR_LOADING" or "REP_BLANK") end,
})

Selectors:Register("reputations.groupMenuItems", {
    reads = { "account.config.locale" },
    fn = function()
        local items = {}
        for i, id in ipairs(C.REP_GROUPS) do items[i] = { value = id, text = _text("REP_BY_" .. id:upper()) } end
        return items
    end,
})
Selectors:Register("reputations.groupMenuTicks", {
    calls = { "reputations.groupBy" },
    fn = function(state, ctx) return { [Selectors:Call("reputations.groupBy", state, ctx)] = true } end,
})
Selectors:Register("reputations.groupButtonText", {
    reads = { "account.config.locale" }, calls = { "reputations.groupBy" },
    fn = function(state, ctx) return _text("REP_BY_" .. Selectors:Call("reputations.groupBy", state, ctx):upper()) end,
})

-- ===== Map N vendors ==========================================================
-- Every vendor with a known spot of the reputations listed, once each. One walk for the
-- button (the records) and its label (a count), as Decor Quests'.

local function _eachMappable(state, ctx, visit)
    local seen = {}
    for _, rep in ipairs(Selectors:Call("reputations.filtered", state, ctx)) do
        for _, v in ipairs(rep.vendors) do
            if v.canWaypoint and not seen[v.key] then
                seen[v.key] = true
                visit(v, rep)
            end
        end
    end
end
Selectors:Register("reputations.mapPlaces", {
    calls = { "reputations.filtered" },
    fn = function(state, ctx)
        local out = {}
        _eachMappable(state, ctx, function(v, rep)
            out[#out + 1] = { mapID = v.mapID, x = v.x, y = v.y, name = v.name, face = rep.noun == "recipe" and "recipe" or nil }
        end)
        return out
    end,
})
Selectors:Register("reputations.mapCount", {
    calls = { "reputations.filtered" },
    fn = function(state, ctx)
        local n = 0
        _eachMappable(state, ctx, function() n = n + 1 end)
        return n
    end,
})
Selectors:Register("reputations.mapAllLabel", {
    reads = { "account.config.locale" },
    calls = { "reputations.mapCount" },
    fn = function(state, ctx)
        local n = Selectors:Call("reputations.mapCount", state, ctx)
        return n == 1 and _text("REP_MAP_VENDOR") or _text("ACQ_MAP_N_VENDORS"):format(n)
    end,
})
Selectors:Register("reputations.hasMappable", {
    calls = { "reputations.mapCount" },
    fn = function(state, ctx) return Selectors:Call("reputations.mapCount", state, ctx) > 0 end,
})

-- ===== The Filters bar ========================================================

local _countTicks = HDG.VendorFilters.CountTicks
-- The Filters button's badge: every tick is in one of its menus.
Selectors:Register("reputations.menuTickCount", {
    calls = { "reputations.ticks" },
    fn = function(state, ctx) return _countTicks(Selectors:Call("reputations.ticks", state, ctx)) end,
})

local function _menuRows(menu, counts, ticks)
    local rows = {
        { kind = "action", text = _text("DECOR_FM_CLEAR"):format(_text(menu.label)),
          action = "REP_CLEAR_FILTERS", payload = { menu = menu.id } },
        { kind = "divider" },
    }
    local values = RF.MenuValues(menu.id, counts, ticks)
    for _, entry in ipairs(values) do rows[#rows + 1] = { kind = "checkbox", value = entry.tick, text = entry.label } end
    if #values == 0 then rows[#rows + 1] = { kind = "title", text = _text("DECOR_FM_NONE_FIT") } end
    return rows
end

for _, menu in ipairs(C.REP_FILTER_MENUS) do
    local counts = "reputations.filterCounts_" .. menu.id
    Selectors:Register(counts, {
        memoized = true,
        calls = { "reputations.ask", "reputations.index" },
        fn = function(state, ctx)
            return RF.Counts(Selectors:Call("reputations.ask", state, ctx), Selectors:Call("reputations.index", state, ctx).list, menu.id)
        end,
    })
    -- Named by the menu button, not bound: read when the menu opens.
    Selectors:Register("reputations.filterMenu_" .. menu.id, {
        reads = { "account.config.locale" },
        calls = { counts, "reputations.ticks" },
        fn = function(state, ctx)
            return _menuRows(menu, Selectors:Call(counts, state, ctx), Selectors:Call("reputations.ticks", state, ctx))
        end,
    })
    Selectors:Register("reputations.filterMenuCount_" .. menu.id, {
        calls = { "reputations.ticks" },
        fn = function(state, ctx) return _countTicks(Selectors:Call("reputations.ticks", state, ctx), menu.id) end,
    })
end

-- One chip per tick, in the menus' order, then by name.
local MENU_ORDER = {}
for i, menu in ipairs(C.REP_FILTER_MENUS) do MENU_ORDER[menu.id] = i end

Selectors:Register("reputations.chips", {
    memoized = true,
    reads = { "account.config.locale" },
    calls = { "reputations.ticks" },
    fn = function(state, ctx)
        local out = {}
        for tick in pairs(Selectors:Call("reputations.ticks", state, ctx)) do
            local group, value = RF.Split(tick)
            out[#out + 1] = { tick = tick, order = MENU_ORDER[group], label = _text("DECOR_CHIP_VALUE"):format(RF.ChipLabel(group, value)) }
        end
        table.sort(out, function(a, b)
            if a.order ~= b.order then return a.order < b.order end
            if a.label ~= b.label then return a.label < b.label end
            return a.tick < b.tick
        end)
        return out
    end,
})

-- ===== The groups =============================================================
-- Each grouping answers { { key, label, list } }, in order; a rep is in one group, but By
-- zone in every zone one of its vendors stands in.

local function _byName(a, b)
    if a.name ~= b.name then return a.name < b.name end
    return a.key < b.key
end
local function _addGroup(out, key, label, list, before)
    if #list == 0 then return end
    table.sort(list, before)
    out[#out + 1] = { key = key, label = label, list = list }
end

local function _progressOf(st)
    if st.other then return "other" end
    if st.count.buy > 0 then return "buy" end
    if st.count.locked > 0 then return "earn" end
    return st.done and "done" or "unknown"
end
-- How far the next gate is, in levels.
local function _distance(st) return st.next.code - st.prog.code - RM.Part(st.prog) end

local GROUPS = {}
function GROUPS.progress(reps, stats)
    local by, out = { buy = {}, earn = {}, unknown = {}, done = {}, other = {} }, {}
    for _, rep in ipairs(reps) do table.insert(by[_progressOf(stats[rep.key])], rep) end
    _addGroup(out, "buy", _text("REP_GROUP_BUY"), by.buy, function(a, b)
        local x, y = stats[a.key].count.buy, stats[b.key].count.buy
        if x ~= y then return x > y end
        return _byName(a, b)
    end)
    _addGroup(out, "earn", _text("REP_GROUP_EARN"), by.earn, function(a, b)
        local x, y = _distance(stats[a.key]), _distance(stats[b.key])
        if x ~= y then return x < y end
        return _byName(a, b)
    end)
    _addGroup(out, "unknown", _text("REP_STANDING_UNKNOWN"), by.unknown, _byName)
    _addGroup(out, "done", _text("REP_GROUP_DONE"), by.done, _byName)
    if by.other[1] then _addGroup(out, "other", RM.OnlyText(by.other[1]), by.other, _byName) end   -- every one is the other side's
    return out
end
-- What a filter's values are, in the order its menu lists them.
local function _byFilter(group, valuesOf)
    return function(reps)
        local by, counts, out = {}, {}, {}
        for _, rep in ipairs(reps) do
            for _, value in ipairs(valuesOf(rep)) do
                by[value] = by[value] or {}
                table.insert(by[value], rep)
                counts[RF.Tick(group, value)] = 1
            end
        end
        for _, entry in ipairs(RF.MenuValues(group, counts, {})) do
            local _, value = RF.Split(entry.tick)
            _addGroup(out, value, entry.label, by[value], _byName)
        end
        return out
    end
end
GROUPS.exp  = _byFilter("exp", function(rep) return { rep.expansion } end)
GROUPS.zone = _byFilter("zone", function(rep) return #rep.zones > 0 and rep.zones or { _text("REP_NO_ZONE") } end)

-- ===== The rows ===============================================================
-- header = { kind, key, group, label, count, collapsed, isBand = true }
-- rep    = { kind, key, rep, name, itemID (its picture), side?, count = "8 of 15", isDone,
--            at, how?, tone?, part?, isMax }
-- `at`: where the player stands, or why there is no telling; `how`: what comes next, after a
-- comma; `tone`: "buy" | "done". `part`: 0 to 1 through the current level, a line along the foot.
--
-- Rows are reused across rebuilds, one table per row key, as Decor Quests' are: the cache is
-- a memo, so the window's close wipes it.
Selectors:Register("reputations._rowCache", {
    memoized = true,
    reads = {},
    fn = function() return {} end,
})

local _put, _rowFor = HDG.Memo.Put, HDG.Memo.RowFor

-- "2 decor to buy", "1 recipe to buy", "1 decor, 2 recipes to buy"; after a rank and its
-- name there is only room for "3 to buy".
local function _toBuyText(rep, st)
    if RM.IsNamedRank(st.prog) then return _text("REP_N_TO_BUY"):format(st.count.buy) end
    local n = { decor = 0, recipe = 0 }
    for _, item in ipairs(rep.items) do
        if st.state[item.key] == "buy" then n[item.kind] = n[item.kind] + 1 end
    end
    if n.recipe == 0 then return _text("REP_DECOR_TO_BUY"):format(n.decor) end
    local recipes = n.recipe == 1 and _text("REP_RECIPE_TO_BUY") or _text("REP_RECIPES_TO_BUY"):format(n.recipe)
    return n.decor == 0 and recipes or _text("REP_BOTH_TO_BUY"):format(n.decor, recipes)
end
-- What comes next: something to buy, that all of it is had, or how far the next gate is.
local function _howOf(rep, st)
    if st.count.buy > 0 then return _toBuyText(rep, st), "buy" end
    if st.done then return _text(rep.noun == "recipe" and "REP_ALL_KNOWN" or "REP_ALL_COLLECTED"), "done" end
    return st.next and RM.ToNext(st.prog, st.next) or nil, nil   -- exception(nullable): what is left can't be checked
end
-- Under "Alliance only" the rows say where; elsewhere they say whose.
local function _otherText(rep, groupBy)
    return groupBy == "progress" and #rep.zones > 0 and table.concat(rep.zones, ", ") or RM.OnlyText(rep)
end
local function _sayStanding(row, rep, st, groupBy)
    for _, field in ipairs({ "how", "tone", "part" }) do _put(row, field, nil) end
    row.isMax = false
    if st.other then row.at = _otherText(rep, groupBy) return end
    if not RM.IsKnown(st) then row.at = _text("REP_STANDING_UNKNOWN") return end
    row.at, row.isMax = RM.AtText(st.prog), st.prog.atTop
    local how, tone = _howOf(rep, st)
    _put(row, "how", how)
    _put(row, "tone", tone)
    _put(row, "part", RM.Part(st.prog))
end

local function _repRow(cache, key, rep, st, groupBy)
    local row = _rowFor(cache, key, "rep")
    row.rep, row.name, row.itemID = rep.key, rep.name, RM.Face(rep, st).itemID
    row.count = _text("DQ_N_OF_M"):format(st.count.got, st.total)
    row.isDone = st.done and not st.other
    _put(row, "side", RM.SideName(rep) and rep.side or nil)
    _sayStanding(row, rep, st, groupBy)
    return row
end

Selectors:Register("reputations.listRows", {
    memoized = true,
    reads = { UI_PATH .. ".collapsed", "account.config.locale" },
    calls = { "reputations.filtered", "reputations.stats", "reputations.groupBy", "reputations._rowCache" },
    fn = function(state, ctx)
        local cache, stats = Selectors:Call("reputations._rowCache", state, ctx), Selectors:Call("reputations.stats", state, ctx)
        local groupBy, out = Selectors:Call("reputations.groupBy", state, ctx), {}
        for _, g in ipairs(GROUPS[groupBy](Selectors:Call("reputations.filtered", state, ctx), stats)) do
            local key = groupBy .. ":" .. g.key
            local row = _rowFor(cache, "G:" .. key, "header")
            row.group, row.label, row.count, row.collapsed = key, g.label, tostring(#g.list), state.session.ui.reputations.collapsed[key] == true
            out[#out + 1] = row
            for _, rep in ipairs(row.collapsed and {} or g.list) do
                out[#out + 1] = _repRow(cache, key .. ":" .. rep.key, rep, stats[rep.key], groupBy)
            end
        end
        return out
    end,
})
