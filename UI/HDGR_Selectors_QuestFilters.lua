-- HDGR_Selectors_QuestFilters.lua
-- ============================================================================
-- Decor Quests' filters and what they leave: the ask, the menus with a count beside every
-- value, the chips under the search, and the two lists -- By Decor and By Chain, what is
-- under way first, then by expansion. What a tick means is HDG.QuestFilters; the decor, their
-- quests and the chains are HDGR_Selectors_DecorQuests.lua (HDG.QuestModels). Rows carry
-- plain words and names; the row factory owns every colour.

HDG = HDG or {}
local Selectors = HDG.Selectors
local C  = HDG.Constants
local QF = HDG.QuestFilters
local QM = HDG.QuestModels

local UI_PATH = "session.ui.decorQuests"

local function _text(key) return HDG.Locale:Get(key) end

for _, key in ipairs({ "viewMode", "searchQuery", "ticks", "todo", "inCurrentZone", "menusOpen", "boxTab" }) do
    Selectors:DefinePath("decorQuests." .. key, UI_PATH .. "." .. key)
end
for _, mode in ipairs({ "decor", "chain", "zone" }) do
    Selectors:Register("decorQuests.isViewMode_" .. mode, {
        calls = { "decorQuests.viewMode" },
        fn = function(state, ctx) return Selectors:Call("decorQuests.viewMode", state, ctx) == mode end,
    })
end

-- ===== Where the next quest starts ============================================
-- Flat maps by decorID, as decorQuests.progress's: num (its place among this character's
-- quests), q, zone (in the client's language; nil with no map known), map, and mapID, x, y once a
-- spot is known. The next quest is the one the ladder heads for; the last of a done one, the
-- first of one this character can't take.

local function _nextPlace(m, P)
    if m.other then return 1 end
    local cur = P.cur[m.decorID]
    return cur > 0 and cur or #P.steps[m.decorID]
end

-- The map quest q of a decor is on, where nobody has placed its start.
QM.MapOf = function(m, q, side)
    if not m.lineID then return m.map end
    local DQ = HDG.StaticData.DecorQuests
    local line = DQ:Line(m.lineID)
    local map = DQ:StepMap(line, QM.IndexOf(line, q), side)
    return QM.ZoneName(map) and map or m.map
end

local function _addNext(out, m, P, side)
    local DQ, d, start = HDG.StaticData.DecorQuests, m.decorID, nil
    local num, map = _nextPlace(m, P), m.map
    local q = P.steps[d][num]
    if m.lineID then
        local line = DQ:Line(m.lineID)
        local i = QM.IndexOf(line, q)
        map, start = DQ:StepMap(line, i, side), DQ:StepStart(m.lineID, i, side)
    else
        start = DQ:SoloStart(q, side)
    end
    out.num[d], out.q[d] = num, q
    out.zone[d] = QM.ZoneName(map) or QM.ZoneName(m.map)   -- exception(nullable): a quest nobody has placed
    out.map[d] = start and start.x and start.map or QM.MapOf(m, q, side)   -- exception(nullable): no start recorded
    if start and start.x then out.mapID[d], out.x[d], out.y[d] = start.map, start.x, start.y end   -- exception(nullable): no start recorded
end

Selectors:Register("decorQuests.next", {
    memoized = true,
    reads = { "session.resolvers.staticData.tick" },
    calls = { "decorQuests.models", "decorQuests.progress" },
    fn = function(state, ctx)
        local M, P = Selectors:Call("decorQuests.models", state, ctx), Selectors:Call("decorQuests.progress", state, ctx)
        local out = { num = {}, q = {}, zone = {}, map = {}, mapID = {}, x = {}, y = {} }
        for _, m in ipairs(M.list) do _addNext(out, m, P, M.me.side) end
        return out
    end,
})

-- The quests known to come before q that are not done, and whether any one of them will do.
local function _undoneBefore(q, side)
    local out, ids, isAny = {}, HDG.StaticData.DecorQuests:Before(q, side)
    for _, id in ipairs(ids) do
        local isDone = HDG.QuestNameResolver:IsComplete(id)
        if isDone and isAny then return {}, isAny end
        if not isDone then out[#out + 1] = id end
    end
    return out, isAny
end
QM.IsBehind = function(q, side) return _undoneBefore(q, side)[1] ~= nil end

-- The game answered for the quest's map and is not offering it. A quest known by its zone alone may be
-- offered on another map, so nothing is known of it. Of one the game never lists, only what comes before it is.
QM.IsHeldBack = function(m, q, side, map, x)
    local QO = HDG.QuestOffers
    if m.repeats or QO:Of(q) then return false end
    if not HDG.StaticData.DecorQuests:IsListed(q) then return QM.IsBehind(q, side) end
    if not x or not QO:IsAnswered(map) then return false end
    for _, id in ipairs(m.twins or {}) do if QO:Of(id) then return false end end   -- exception(optional): most decor quests have no twin
    return true
end

-- Why a held back quest isn't on offer: the quest to do first, where one is known and not done.
QM.HeldText = function(q, side)
    local ids, isAny = _undoneBefore(q, side)
    if #ids == 0 then return HDG.Locale:Get("DQ_NOT_OFFERED") end
    local first = HDG.QuestNameResolver:TitleOf(ids[1])
    if ids[2] then first = HDG.Locale:Get(isAny and "DQ_OR" or "DQ_AND"):format(first, HDG.QuestNameResolver:TitleOf(ids[2])) end
    return HDG.Locale:Get("DQ_COMES_AFTER"):format(first)
end

-- The listed zones the player is in, by the names the client gives them.
Selectors:Register("decorQuests.currentZones", {
    memoized = true,
    reads = { "session.zone.currentMapID", "session.zone.currentZoneName", "session.zone.zoneLevelName" },
    calls = { "decorQuests.next" },
    fn = function(state, ctx)
        local zone, listed, out = state.session.zone, {}, {}
        for _, name in pairs(Selectors:Call("decorQuests.next", state, ctx).zone) do listed[name] = true end
        local mapID = zone.currentMapID   -- exception(nullable): the game names no map in some instances
        for _, name in ipairs({ zone.zoneLevelName, zone.currentZoneName, mapID and QM.ZoneName(mapID) or "" }) do   -- exception(nullable): a map with no zone
            if listed[name] then out[name] = true end
        end
        return out
    end,
})

-- ===== What the filters ask ===================================================

-- By Zone lists the player's zone first, so Current zone is not among its filters.
Selectors:Register("decorQuests.hasCurrentZone", {
    calls = { "decorQuests.isViewMode_zone" },
    fn = function(state, ctx) return not Selectors:Call("decorQuests.isViewMode_zone", state, ctx) end,
})
Selectors:Register("decorQuests.isCurrentZoneOn", {
    calls = { "decorQuests.hasCurrentZone", "decorQuests.inCurrentZone" },
    fn = function(state, ctx) return Selectors:Call("decorQuests.hasCurrentZone", state, ctx) and Selectors:Call("decorQuests.inCurrentZone", state, ctx) end,
})
-- The ask HDG.QuestFilters answers. Its shape is documented there.
Selectors:Register("decorQuests.ask", {
    memoized = true,
    reads = { "account.collection.ownedDecorIDs" },
    calls = { "decorQuests.ticks", "decorQuests.searchQuery", "decorQuests.todo", "decorQuests.isCurrentZoneOn", "decorQuests.currentZones",
              "decorQuests.npcSearch", "decorQuests.titleHits", "decorQuests.models", "decorQuests.progress", "decorQuests.next" },
    fn = function(state, ctx)
        local function read(name) return Selectors:Call(name, state, ctx) end
        return {
            byGroup   = QF.ByGroup(read("decorQuests.ticks")),
            todo      = read("decorQuests.todo"),
            zones     = read("decorQuests.isCurrentZoneOn") and read("decorQuests.currentZones") or nil,
            words     = HDG.SearchText.Words(read("decorQuests.searchQuery")),
            npcSearch = read("decorQuests.npcSearch"),
            titleHits = read("decorQuests.titleHits"),
            me        = read("decorQuests.models").me,
            progress  = read("decorQuests.progress"),
            zoneOf    = read("decorQuests.next").zone,
            owned     = state.account.collection.ownedDecorIDs,
        }
    end,
})
-- Is there anything to clear?
Selectors:Register("decorQuests.filterActive", {
    calls = { "decorQuests.ticks", "decorQuests.searchQuery", "decorQuests.todo", "decorQuests.isCurrentZoneOn" },
    fn = function(state, ctx)
        return next(Selectors:Call("decorQuests.ticks", state, ctx)) ~= nil or Selectors:Call("decorQuests.searchQuery", state, ctx) ~= ""
            or Selectors:Call("decorQuests.todo", state, ctx) or Selectors:Call("decorQuests.isCurrentZoneOn", state, ctx)   -- exception(false-positive): either tick, not a default
    end,
})

-- ===== What is left ===========================================================

Selectors:Register("decorQuests.filtered", {
    memoized = true,
    calls = { "decorQuests.models", "decorQuests.ask" },
    fn = function(state, ctx)
        local ask, out = Selectors:Call("decorQuests.ask", state, ctx), {}
        for _, m in ipairs(Selectors:Call("decorQuests.models", state, ctx).list) do
            if QF.Passes(ask, m) then out[#out + 1] = m end
        end
        return out
    end,
})
-- The chains with a decor that fits, by name.
Selectors:Register("decorQuests.filteredChains", {
    memoized = true,
    calls = { "decorQuests.filtered", "decorQuests.chains" },
    fn = function(state, ctx)
        local chains, seen, out = Selectors:Call("decorQuests.chains", state, ctx), {}, {}
        for _, m in ipairs(Selectors:Call("decorQuests.filtered", state, ctx)) do
            local key = m.chainKey   -- exception(nullable): a lone quest is in no chain
            if key and not seen[key] then
                seen[key] = true
                out[#out + 1] = chains[key]
            end
        end
        table.sort(out, function(a, b)
            if a.name ~= b.name then return a.name < b.name end
            return a.key < b.key
        end)
        return out
    end,
})

-- ===== The list's heading =====================================================

local COUNT = { decor = { all = "DQ_COUNT_DECOR",  one = "DQ_FOUND_DECOR_ONE", many = "DQ_FOUND_DECOR",  none = "DQ_FOUND_NO_DECOR", blank = "DQ_BLANK_DECOR" },
                chain = { all = "DQ_COUNT_CHAINS", one = "DQ_FOUND_CHAIN",     many = "DQ_FOUND_CHAINS", none = "DQ_FOUND_NO_CHAIN", blank = "DQ_BLANK_CHAINS" },
                zone  = { all = "DQ_COUNT_ZONES",  one = "DQ_COUNT_ZONE",      many = "DQ_COUNT_ZONES",  none = "DQ_FOUND_NO_ZONE",  blank = "DQ_BLANK_ZONES" } }

Selectors:Register("decorQuests.shownCount", {
    calls = { "decorQuests.viewMode", "decorQuests.filtered", "decorQuests.filteredChains", "decorQuests.zones" },
    fn = function(state, ctx)
        local mode = Selectors:Call("decorQuests.viewMode", state, ctx)
        if mode == "zone" then return #Selectors:Call("decorQuests.zones", state, ctx).list end
        return #Selectors:Call(mode == "chain" and "decorQuests.filteredChains" or "decorQuests.filtered", state, ctx)
    end,
})
Selectors:Register("decorQuests.countLabel", {
    reads = { "account.config.locale" },
    calls = { "decorQuests.viewMode", "decorQuests.shownCount", "decorQuests.filterActive" },
    fn = function(state, ctx)
        local keys, n = COUNT[Selectors:Call("decorQuests.viewMode", state, ctx)], Selectors:Call("decorQuests.shownCount", state, ctx)
        if n == 0 then return _text(keys.none) end
        if not Selectors:Call("decorQuests.filterActive", state, ctx) then return _text(keys.all):format(n) end
        return n == 1 and _text(keys.one) or _text(keys.many):format(n)
    end,
})
-- By Zone: what there is to pick up, or that the game is still answering; nil with neither.
local function _toPickUp(state, ctx)
    if Selectors:Call("decorQuests.isCheckingZones", state, ctx) then return _text("DQ_ZONES_CHECKING") end
    local n = Selectors:Call("decorQuests.zones", state, ctx).nOpen
    if n == 0 then return nil end
    return n == 1 and _text("DQ_PICKUP_ONE") or _text("DQ_PICKUP_MANY"):format(n)
end
-- Beside the count: how many of the shown decor are collected, or how many the shown chains hold.
Selectors:Register("decorQuests.collectedLabel", {
    reads = { "account.config.locale", "account.collection.ownedDecorIDs" },
    calls = { "decorQuests.viewMode", "decorQuests.filtered", "decorQuests.filteredChains", "decorQuests.todo", "decorQuests.zones", "decorQuests.isCheckingZones" },
    fn = function(state, ctx)
        local n, mode = 0, Selectors:Call("decorQuests.viewMode", state, ctx)
        if mode == "chain" then
            for _, e in ipairs(Selectors:Call("decorQuests.filteredChains", state, ctx)) do n = n + #e.ms end
            return n > 0 and _text("DQ_COUNT_DECOR"):format(n) or ""
        end
        local toPickUp = mode == "zone" and _toPickUp(state, ctx)
        if toPickUp then return toPickUp end
        if Selectors:Call("decorQuests.todo", state, ctx) then return "" end
        n = QM.OwnedOf(Selectors:Call("decorQuests.filtered", state, ctx), state.account.collection.ownedDecorIDs)
        return n > 0 and _text("DQ_N_COLLECTED"):format(n) or ""
    end,
})
Selectors:Register("decorQuests.isBlank", {
    calls = { "decorQuests.shownCount" },
    fn = function(state, ctx) return Selectors:Call("decorQuests.shownCount", state, ctx) == 0 end,
})
Selectors:Register("decorQuests.blankText", {
    reads = { "account.config.locale" },
    calls = { "decorQuests.viewMode" },
    fn = function(state, ctx) return _text(COUNT[Selectors:Call("decorQuests.viewMode", state, ctx)].blank) end,
})

-- ===== Map N places ===========================================================
-- The next quest of everything listed that is still to do, one pin to a spot. One walk for
-- the Map button (the records) and its label (a count), as Recipe Sources'.

local STILL_TO_DO = { progress = true, new = true }
local MAPPABLE_CALLS = { "decorQuests.isViewMode_chain", "decorQuests.filtered", "decorQuests.filteredChains", "decorQuests.progress", "decorQuests.next" }

-- A campaign is left out: the game picks which of its chapters comes next.
local function _eachToDo(state, ctx, visit)
    local P = Selectors:Call("decorQuests.progress", state, ctx)
    if not Selectors:Call("decorQuests.isViewMode_chain", state, ctx) then
        for _, m in ipairs(Selectors:Call("decorQuests.filtered", state, ctx)) do
            if STILL_TO_DO[P.state[m.decorID]] then visit(m) end
        end
        return
    end
    for _, e in ipairs(Selectors:Call("decorQuests.filteredChains", state, ctx)) do
        if not e.campaign and STILL_TO_DO[P.state[e.far.decorID]] then visit(e.far) end
    end
end

local function _eachMappable(state, ctx, visit)
    local N, seen = Selectors:Call("decorQuests.next", state, ctx), {}
    _eachToDo(state, ctx, function(m)
        local d = m.decorID
        if not N.x[d] then return end   -- exception(nullable): no start recorded
        local spot = N.mapID[d] * 1e6 + N.x[d] * 1e4 + N.y[d]   -- one number a spot: maps run to 4 digits, x and y to 100.0
        if seen[spot] then return end
        seen[spot] = true
        visit(m, N, d)
    end)
end

Selectors:Register("decorQuests.mapPlaces", {
    reads = { "session.resolvers.questTitles.tick" },
    calls = MAPPABLE_CALLS,
    fn = function(state, ctx)
        local out, P = {}, Selectors:Call("decorQuests.progress", state, ctx)
        _eachMappable(state, ctx, function(m, N, d)
            local name = HDG.QuestNameResolver:TitleOf(N.q[d], N.num[d] == #P.steps[d] and m.questName or nil)   -- exception(optional): only a decor quest has a catalog name
            out[#out + 1] = { mapID = N.mapID[d], x = N.x[d], y = N.y[d], name = name, face = "quest" }
        end)
        return out
    end,
})
Selectors:Register("decorQuests.mapCount", {
    calls = MAPPABLE_CALLS,
    fn = function(state, ctx)
        local n = 0
        _eachMappable(state, ctx, function() n = n + 1 end)
        return n
    end,
})
Selectors:Register("decorQuests.mapAllLabel", {
    reads = { "account.config.locale" },
    calls = { "decorQuests.mapCount" },
    fn = function(state, ctx)
        local n = Selectors:Call("decorQuests.mapCount", state, ctx)
        return n == 1 and _text("RS_MAP_PLACE") or _text("RS_MAP_PLACES"):format(n)
    end,
})
Selectors:Register("decorQuests.hasMappable", {
    calls = { "decorQuests.isViewMode_zone", "decorQuests.mapCount" },
    fn = function(state, ctx)
        return not Selectors:Call("decorQuests.isViewMode_zone", state, ctx) and Selectors:Call("decorQuests.mapCount", state, ctx) > 0
    end,
})

-- ===== The Filters bar ========================================================

local _countTicks = HDG.VendorFilters.CountTicks
-- The Filters button's badge: every tick is in one of its menus.
Selectors:Register("decorQuests.menuTickCount", {
    calls = { "decorQuests.ticks" },
    fn = function(state, ctx) return _countTicks(Selectors:Call("decorQuests.ticks", state, ctx)) end,
})

local function _menuRows(menu, counts, ticks)
    local rows = {
        { kind = "action", text = _text("DECOR_FM_CLEAR"):format(_text(menu.label)),
          action = "DQ_CLEAR_FILTERS", payload = { menu = menu.id } },
        { kind = "divider" },
    }
    if menu.head then rows[3] = { kind = "title", text = _text(menu.head) } end
    local values = QF.MenuValues(menu.id, counts, ticks)
    for _, entry in ipairs(values) do rows[#rows + 1] = { kind = "checkbox", value = entry.tick, text = entry.label } end
    if #values == 0 then rows[#rows + 1] = { kind = "title", text = _text("DECOR_FM_NONE_FIT") } end
    return rows
end

for _, menu in ipairs(C.DQ_FILTER_MENUS) do
    local counts = "decorQuests.filterCounts_" .. menu.id
    Selectors:Register(counts, {
        memoized = true,
        calls = { "decorQuests.ask", "decorQuests.models" },
        fn = function(state, ctx)
            return QF.Counts(Selectors:Call("decorQuests.ask", state, ctx), Selectors:Call("decorQuests.models", state, ctx).list, menu.id)
        end,
    })
    -- Named by the menu button, not bound: read when the menu opens.
    Selectors:Register("decorQuests.filterMenu_" .. menu.id, {
        reads = { "account.config.locale" },
        calls = { counts, "decorQuests.ticks" },
        fn = function(state, ctx)
            return _menuRows(menu, Selectors:Call(counts, state, ctx), Selectors:Call("decorQuests.ticks", state, ctx))
        end,
    })
    Selectors:Register("decorQuests.filterMenuCount_" .. menu.id, {
        calls = { "decorQuests.ticks" },
        fn = function(state, ctx) return _countTicks(Selectors:Call("decorQuests.ticks", state, ctx), menu.id) end,
    })
end

-- ===== Under the search: what is ticked =======================================
-- One chip per tick, in the menus' order, then by name.
local MENU_ORDER = {}
for i, menu in ipairs(C.DQ_FILTER_MENUS) do MENU_ORDER[menu.id] = i end

Selectors:Register("decorQuests.chips", {
    memoized = true,
    reads = { "account.config.locale" },
    calls = { "decorQuests.ticks" },
    fn = function(state, ctx)
        local out = {}
        for tick in pairs(Selectors:Call("decorQuests.ticks", state, ctx)) do
            local group, value = QF.Split(tick)
            out[#out + 1] = { tick = tick, order = MENU_ORDER[group], label = _text("DECOR_CHIP_VALUE"):format(QF.Label(group, value)) }
        end
        table.sort(out, function(a, b)
            if a.order ~= b.order then return a.order < b.order end
            if a.label ~= b.label then return a.label < b.label end
            return a.tick < b.tick
        end)
        return out
    end,
})
Selectors:Register("decorQuests.hasChips", {
    calls = { "decorQuests.ticks" },
    fn = function(state, ctx) return next(Selectors:Call("decorQuests.ticks", state, ctx)) ~= nil end,
})

-- ===== The rows ===============================================================
-- header = { kind, key, label, count, collapsed, part?, isBand = true }
-- decor  = { kind, key, decorID, itemID, name, isOwned, how, tone?, side? }
-- chain  = { kind, key, chain, name, isOwned, how, tone?, side? }
-- `tone`: "done" (how follows a tick) | "missing". `side`: the other faction, whose it is.
--
-- Rows are reused across rebuilds, one table per row key, as Recipe Sources' are (the memory
-- playbook's exception to selector purity): the cache is a memo, so the window's close wipes it.
Selectors:Register("decorQuests._rowCache", {
    memoized = true,
    reads = {},
    fn = function() return {} end,
})

local _put, _rowFor = HDG.Memo.Put, HDG.Memo.RowFor

-- The group something lists under: a repeatable stays with the other repeatables, which come
-- first (owner, 12-29); then what is under way, whatever it is.
local function _groupOf(m, state)
    if state == "progress" and not m.repeats then return QM.UNDERWAY end
    return QM.GroupKey(m)
end

local GROUP_PLACE = { [QM.REPEAT_GROUP] = 0, [QM.UNDERWAY] = 1, ["E:" .. QM.UNKNOWN_EXP] = 100, [QM.TREASURE_GROUP] = 101 }
for i, e in ipairs(C.EXPANSION_DATA) do GROUP_PLACE["E:" .. e.display] = 2 + #C.EXPANSION_DATA - i end   -- the newest first
local GROUP_NAME = { [QM.UNDERWAY] = "DQ_GROUP_UNDERWAY", [QM.REPEAT_GROUP] = "DQ_GROUP_REPEATABLE", [QM.TREASURE_GROUP] = "DQ_GROUP_TREASURE" }
local function _groupLabel(key)
    if GROUP_NAME[key] then return _text(GROUP_NAME[key]) end
    return QF.Label("exp", key:sub(3))   -- "E:<expansion>"
end

-- Collected last, and what the player can do something about before what they can't.
local RANK = { missing = 1, progress = 2, new = 2, other = 3, done = 5 }
local OWNED_RANK = 5

-- entries = { { item, group, rank, left } }: { [group] = its entries, sorted }, and the
-- groups in order. Under way: the fewest quests left first.
local function _grouped(entries)
    local groups, order = {}, {}
    for _, e in ipairs(entries) do
        if not groups[e.group] then
            groups[e.group] = {}
            order[#order + 1] = e.group
        end
        table.insert(groups[e.group], e)
    end
    table.sort(order, function(a, b) return GROUP_PLACE[a] < GROUP_PLACE[b] end)
    for key, list in pairs(groups) do
        table.sort(list, function(a, b)
            if key == QM.UNDERWAY and a.left ~= b.left then return a.left < b.left end
            if key ~= QM.UNDERWAY and a.rank ~= b.rank then return a.rank < b.rank end
            if a.item.name ~= b.item.name then return a.item.name < b.item.name end
            return a.id < b.id
        end)
    end
    return groups, order
end

local function _questCount(n) return n == 1 and _text("DQ_ONE_QUEST") or _text("DQ_N_QUESTS"):format(n) end

-- What a row says at its right, and how: how far you are, or that it is yours; never both.
local function _sayWhose(row, m, me)
    if m.side and m.side ~= me.side then
        row.how = ""
        _put(row, "side", m.side)
        return
    end
    row.how = QM.OnlyText(m)
end

local function _sayDecor(row, m, A)
    local P, d, state = A.P, m.decorID, A.P.state[m.decorID]
    local n = #P.steps[d]
    if m.repeats then row.how = A.haveText(m)
    elseif state == "progress" then row.how = n == 1 and _text("DQ_IN_LOG") or _text("DQ_N_OF_M"):format(P.nDone[d], n)
    elseif state == "missing" then row.how, row.tone = _text("DQ_DECOR_MISSING"), "missing"
    elseif row.isOwned then row.how, row.tone = _text("DQ_ROW_COLLECTED"), "done"
    elseif m.other then _sayWhose(row, m, A.me)
    else row.how = _questCount(n) end
end

local function _decorRow(cache, m, A)
    local row = _rowFor(cache, "d:" .. m.decorID, "decor")
    row.decorID, row.itemID, row.name = m.decorID, m.itemID, m.name
    _put(row, "tone", nil)
    _put(row, "side", m.side and m.side ~= A.me.side and m.side or nil)
    row.isOwned = A.owned[m.decorID] == true and A.P.state[m.decorID] ~= "progress"
    _sayDecor(row, m, A)
    return row
end

-- One faction's chain wears its badge.
local function _sideOf(e, me)
    for _, m in ipairs(e.ms) do
        if not m.side or m.side == me.side then return nil end
    end
    return e.ms[1].side
end

local function _sayChain(row, e, got, me)
    local n = #e.ms
    if e.state == "progress" then row.how = _text("DQ_N_OF_M"):format(e.nDone, e.n)
    elseif row.isOwned then row.how, row.tone = n > 1 and _text("DQ_ALL_COLLECTED"):format(n) or _text("DQ_ROW_COLLECTED"), "done"
    elseif n > 1 then row.how = _text("DQ_N_OF_M_DECOR"):format(got, n)
    elseif e.state == "missing" then row.how, row.tone = _text("DQ_DECOR_MISSING"), "missing"
    elseif e.state == "other" then _sayWhose(row, e.ms[1], me)
    else row.how = e.campaign and "" or _questCount(e.n) end
end

local function _chainRow(cache, e, A)
    local row, got = _rowFor(cache, e.key, "chain"), QM.OwnedOf(e.ms, A.owned)
    row.chain, row.name = e.key, e.name
    _put(row, "tone", nil)
    _put(row, "side", _sideOf(e, A.me))
    row.isOwned = got == #e.ms and e.state ~= "progress"
    _sayChain(row, e, got, A.me)
    return row
end

-- { [group] = { n, got } } over every decor, whatever the filters.
Selectors:Register("decorQuests.groupStats", {
    memoized = true,
    reads = { "account.collection.ownedDecorIDs" },
    calls = { "decorQuests.models", "decorQuests.progress" },
    fn = function(state, ctx)
        local owned, P, out = state.account.collection.ownedDecorIDs, Selectors:Call("decorQuests.progress", state, ctx), {}
        for _, m in ipairs(Selectors:Call("decorQuests.models", state, ctx).list) do
            local key = _groupOf(m, P.state[m.decorID])
            local s = out[key] or { n = 0, got = 0 }   -- exception(nullable): the group's first decor
            s.n, s.got, out[key] = s.n + 1, s.got + (owned[m.decorID] and 1 or 0), s
        end
        return out
    end,
})

-- stat nil: By Chain, whose groups count what is listed.
local function _headerRow(cache, key, isFolded, nListed, stat)
    local row, isUnderway = _rowFor(cache, "G:" .. key, "header"), key == QM.UNDERWAY
    row.group, row.label, row.collapsed = key, _groupLabel(key), isFolded
    _put(row, "part", stat and not isUnderway and stat.got / stat.n or nil)
    if isUnderway then row.count = _text("DQ_UNDERWAY_COUNT"):format(nListed)
    elseif stat then row.count = _text("DQ_GROUP_COLLECTED"):format(stat.got, stat.n)
    else row.count = nListed == 1 and _text("DQ_GROUP_CHAIN") or _text("DQ_GROUP_CHAINS"):format(nListed) end
    return row
end

-- A = { P, me, owned, haveText }, what the rows are said by.
local ROW_READS = { UI_PATH .. ".collapsed", "account.config.locale", "account.collection.ownedDecorIDs" }
local function _rowsOf(state, ctx, entries, rowOf, stats)
    local cache, collapsed, out = Selectors:Call("decorQuests._rowCache", state, ctx), state.session.ui.decorQuests.collapsed, {}
    local A = { P = Selectors:Call("decorQuests.progress", state, ctx), me = Selectors:Call("decorQuests.models", state, ctx).me,
                owned = state.account.collection.ownedDecorIDs, haveText = Selectors:Call("decorQuests.haveText", state, ctx) }
    local groups, order = _grouped(entries)
    for _, key in ipairs(order) do
        local isFolded = collapsed[key] == true
        out[#out + 1] = _headerRow(cache, key, isFolded, #groups[key], stats and stats[key])   -- exception(optional): By Chain has none
        for _, e in ipairs(isFolded and {} or groups[key]) do out[#out + 1] = rowOf(cache, e.item, A) end
    end
    return out
end

Selectors:Register("decorQuests.decorRows", {
    memoized = true,
    reads = ROW_READS,
    calls = { "decorQuests.filtered", "decorQuests.models", "decorQuests.progress", "decorQuests.groupStats", "decorQuests.haveText", "decorQuests._rowCache" },
    fn = function(state, ctx)
        local P, owned, entries = Selectors:Call("decorQuests.progress", state, ctx), state.account.collection.ownedDecorIDs, {}
        for _, m in ipairs(Selectors:Call("decorQuests.filtered", state, ctx)) do
            local d = m.decorID
            entries[#entries + 1] = { item = m, id = d, group = _groupOf(m, P.state[d]), left = P.left[d] or 0,   -- exception(nullable): one this character can't take counts no quests
                                      rank = owned[d] and OWNED_RANK or RANK[P.state[d]] }
        end
        return _rowsOf(state, ctx, entries, _decorRow, Selectors:Call("decorQuests.groupStats", state, ctx))
    end,
})

Selectors:Register("decorQuests.chainRows", {
    memoized = true,
    reads = ROW_READS,
    calls = { "decorQuests.filteredChains", "decorQuests.models", "decorQuests.progress", "decorQuests.haveText", "decorQuests._rowCache" },
    fn = function(state, ctx)
        local owned, entries = state.account.collection.ownedDecorIDs, {}
        for _, e in ipairs(Selectors:Call("decorQuests.filteredChains", state, ctx)) do
            entries[#entries + 1] = { item = e, id = e.key, group = _groupOf(e.ms[1], e.state), left = e.n - e.nDone,
                                      rank = QM.OwnedOf(e.ms, owned) == #e.ms and OWNED_RANK or RANK[e.state] }
        end
        return _rowsOf(state, ctx, entries, _chainRow, nil)
    end,
})
