-- HDGR_Selectors_RecipeFilters.lua
-- ============================================================================
-- Recipe Sources' filters and what they leave: the ask, the menus with a count beside every
-- value, the chips under the search, and the two lists -- By Recipe under professions, By
-- Teacher under zones. What a tick means is HDG.RecipeFilters; the recipes and teachers
-- themselves are HDGR_Selectors_RecipeSources.lua. Rows carry plain words and names; the row
-- factory owns every colour.

HDG = HDG or {}
local Selectors = HDG.Selectors
local C  = HDG.Constants
local RF = HDG.RecipeFilters
local RM = HDG.RecipeModels

local UI_PATH = "session.ui.recipeSources"

local function _text(key) return HDG.Locale:Get(key) end

-- ===== Where the player stands ================================================

-- Every zone a teacher stands in, as a set of the data's English names.
Selectors:Register("recipeSources.listedZones", {
    memoized = true,
    calls = { "recipeSources.models" },
    fn = function(state, ctx)
        local models, out = Selectors:Call("recipeSources.models", state, ctx), {}
        for _, m in ipairs(models.list) do
            for zone in pairs(m.zones) do out[zone] = true end
        end
        for _, tt in pairs(models.tierTrainers) do
            for _, p in ipairs(tt.places) do out[p.zone] = true end
        end
        return out
    end,
})

-- The listed zones the player is in: the zone the Zone Scanner names, the map's own name (a
-- city with a map of its own), every listed zone whose curated map is this map, and the zone
-- each vendor standing on this map is filed under. The names are the client's language, so
-- they match the English keys on an English client only; the map IDs match on any (all of
-- TrainersDB's zones are curated).
Selectors:Register("recipeSources.currentZones", {
    memoized = true,
    reads = { "session.zone.currentMapID", "session.zone.currentZoneName",
              "session.zone.zoneLevelName", "session.resolvers.staticData.tick" },
    calls = { "recipeSources.listedZones" },
    fn = function(state, ctx)
        local listed = Selectors:Call("recipeSources.listedZones", state, ctx)
        local zone, out = state.session.zone, {}
        local function add(name) if listed[name] then out[name] = true end end
        add(zone.zoneLevelName)
        add(zone.currentZoneName)
        local mapIDs = HDG.ZoneNameResolver.ZONE_MAP_IDS
        for name in pairs(listed) do
            if mapIDs[name] == zone.currentMapID then out[name] = true end
        end
        local Aug = HDG.StaticData.VendorAugment
        for _, npcID in ipairs(Aug:GetVendorsByMap(zone.currentMapID) or {}) do   -- exception(nullable): a map with no vendors has no bucket
            add(Aug:Get(npcID).zone)
        end
        return out
    end,
})

-- ===== What the filters ask ===================================================

-- The ask HDG.RecipeFilters answers. Its shape is documented there.
Selectors:Register("recipeSources.ask", {
    memoized = true,
    reads = { "account.characters.*.professions", "session.identity.charKey" },
    calls = { "recipeSources.ticks", "recipeSources.searchQuery", "recipeSources.unlearned", "recipeSources.inCurrentZone",
              "recipeSources.currentZones", "recipeSources.npcSearch", "recipes.knowledge" },
    fn = function(state, ctx)
        local function read(name) return Selectors:Call(name, state, ctx) end
        return {
            byGroup   = RF.ByGroup(read("recipeSources.ticks")),
            needle    = read("recipeSources.searchQuery"):lower():match("^%s*(.-)%s*$"),
            unlearned = read("recipeSources.unlearned"),
            zones     = read("recipeSources.inCurrentZone") and read("recipeSources.currentZones") or nil,
            mine      = RM.MyProfessions(state),
            knowledge = read("recipes.knowledge"),
            npcSearch = read("recipeSources.npcSearch"),
        }
    end,
})
-- Is there anything to clear?
Selectors:Register("recipeSources.filterActive", {
    calls = { "recipeSources.ticks", "recipeSources.searchQuery", "recipeSources.unlearned", "recipeSources.inCurrentZone" },
    fn = function(state, ctx)
        return next(Selectors:Call("recipeSources.ticks", state, ctx)) ~= nil or Selectors:Call("recipeSources.searchQuery", state, ctx) ~= ""
            or Selectors:Call("recipeSources.unlearned", state, ctx) or Selectors:Call("recipeSources.inCurrentZone", state, ctx)   -- exception(false-positive): either tick, not a default
    end,
})

-- ===== What is left ===========================================================

Selectors:Register("recipeSources.filtered", {
    memoized = true,
    calls = { "recipeSources.models", "recipeSources.ask" },
    fn = function(state, ctx)
        local ask, out = Selectors:Call("recipeSources.ask", state, ctx), {}
        for _, m in ipairs(Selectors:Call("recipeSources.models", state, ctx).list) do
            if RF.Passes(ask, m) then out[#out + 1] = m end
        end
        return out
    end,
})
Selectors:Register("recipeSources.teachers", {
    memoized = true,
    calls = { "recipeSources.allTeachers", "recipeSources.ask" },
    fn = function(state, ctx)
        local ask, out = Selectors:Call("recipeSources.ask", state, ctx), {}
        for _, t in ipairs(Selectors:Call("recipeSources.allTeachers", state, ctx).list) do
            if RF.TeacherPasses(ask, t) then out[#out + 1] = t end
        end
        return out
    end,
})

-- Different recipes nobody on the account knows, over a list of teachers.
local function _countToLearn(teachers, K)
    local seen, n = {}, 0
    for _, t in ipairs(teachers) do
        for _, r in ipairs(t.recipes) do
            local id = r.model.itemID
            if not seen[id] and not RF.IsKnown(K, id) then
                seen[id], n = true, n + 1
            end
        end
    end
    return n
end

-- ===== The list's heading =====================================================

local COUNT = { recipe  = { all = "RS_COUNT_RECIPES",  one = "RS_FOUND_RECIPE",  many = "RS_FOUND_RECIPES",  none = "RS_FOUND_NO_RECIPES" },
                teacher = { all = "RS_COUNT_TEACHERS", one = "RS_FOUND_TEACHER", many = "RS_FOUND_TEACHERS", none = "RS_FOUND_NO_TEACHERS" } }

Selectors:Register("recipeSources.shownCount", {
    calls = { "recipeSources.viewMode", "recipeSources.filtered", "recipeSources.teachers" },
    fn = function(state, ctx)
        local isTeacher = Selectors:Call("recipeSources.viewMode", state, ctx) == "teacher"
        return #Selectors:Call(isTeacher and "recipeSources.teachers" or "recipeSources.filtered", state, ctx)
    end,
})
Selectors:Register("recipeSources.countLabel", {
    reads = { "account.config.locale" },
    calls = { "recipeSources.viewMode", "recipeSources.shownCount", "recipeSources.filterActive" },
    fn = function(state, ctx)
        local keys, n = COUNT[Selectors:Call("recipeSources.viewMode", state, ctx)], Selectors:Call("recipeSources.shownCount", state, ctx)
        if n == 0 then return _text(keys.none) end
        if not Selectors:Call("recipeSources.filterActive", state, ctx) then return _text(keys.all):format(n) end
        return n == 1 and _text(keys.one) or _text(keys.many):format(n)
    end,
})
-- Beside the count: how many of the shown recipes are known, or what the shown teachers have left.
Selectors:Register("recipeSources.learnedLabel", {
    reads = { "account.config.locale" },
    calls = { "recipeSources.viewMode", "recipeSources.filtered", "recipeSources.teachers", "recipeSources.unlearned", "recipes.knowledge" },
    fn = function(state, ctx)
        local K = Selectors:Call("recipes.knowledge", state, ctx)
        if Selectors:Call("recipeSources.viewMode", state, ctx) == "teacher" then
            local n = _countToLearn(Selectors:Call("recipeSources.teachers", state, ctx), K)
            return n == 1 and _text("RS_LEFT_ONE") or _text("RS_LEFT"):format(n)
        end
        if Selectors:Call("recipeSources.unlearned", state, ctx) then return "" end
        local n = 0
        for _, m in ipairs(Selectors:Call("recipeSources.filtered", state, ctx)) do
            if RF.IsKnown(K, m.itemID) then n = n + 1 end
        end
        return _text("RS_LEARNED"):format(n)
    end,
})
Selectors:Register("recipeSources.hasResults", {
    calls = { "recipeSources.shownCount" },
    fn = function(state, ctx) return Selectors:Call("recipeSources.shownCount", state, ctx) > 0 end,
})
Selectors:Register("recipeSources.isBlank", {
    calls = { "recipeSources.hasResults" },
    fn = function(state, ctx) return not Selectors:Call("recipeSources.hasResults", state, ctx) end,
})
Selectors:Register("recipeSources.blankText", {
    reads = { "account.config.locale" },
    calls = { "recipeSources.viewMode" },
    fn = function(state, ctx)
        return _text(Selectors:Call("recipeSources.viewMode", state, ctx) == "teacher" and "RS_BLANK_TEACHERS" or "RS_BLANK_RECIPES")
    end,
})

-- ===== Map N places ===========================================================

-- A model's places with a location, each once across the list: visit(mapID, x, y, place).
local function _visitModelPlaces(m, seen, visit)
    for _, s in ipairs(m.sources) do
        for _, p in ipairs(RM.VisitPlaces(s)) do
            if p.mapID and p.x and not seen[p.key] then
                seen[p.key] = true
                visit(p.mapID, p.x, p.y, p)
            end
        end
    end
end

-- Every place the shown list can pin, once each; a teacher is one per place already. One
-- walk for the Map button (the records) and its label (a count): the label shows on every
-- filter change, and building a record per place just to count them was 361 KB a By Teacher
-- push offline (memory playbook, 2026-10-26).
local MAPPABLE_CALLS = { "recipeSources.viewMode", "recipeSources.filtered", "recipeSources.teachers" }
local function _eachMappable(state, ctx, visit)
    if Selectors:Call("recipeSources.viewMode", state, ctx) == "teacher" then
        for _, t in ipairs(Selectors:Call("recipeSources.teachers", state, ctx)) do
            if t.mapID and t.x then visit(t.mapID, t.x, t.y, nil, t.who) end
        end
        return
    end
    local seen = {}
    for _, m in ipairs(Selectors:Call("recipeSources.filtered", state, ctx)) do _visitModelPlaces(m, seen, visit) end
end

-- What the button pins: a place's name resolved here, a teacher's already.
Selectors:Register("recipeSources.mapPlaces", {
    reads = { "session.npcNames.names" },
    calls = MAPPABLE_CALLS,
    fn = function(state, ctx)
        local out = {}
        _eachMappable(state, ctx, function(mapID, x, y, place, who)
            out[#out + 1] = { mapID = mapID, x = x, y = y, name = who or RM.PlaceName(place), face = "recipe" }
        end)
        return out
    end,
})
Selectors:Register("recipeSources.mapCount", {
    calls = MAPPABLE_CALLS,
    fn = function(state, ctx)
        local n = 0
        _eachMappable(state, ctx, function() n = n + 1 end)
        return n
    end,
})
Selectors:Register("recipeSources.mapAllLabel", {
    reads = { "account.config.locale" },
    calls = { "recipeSources.mapCount" },
    fn = function(state, ctx)
        local n = Selectors:Call("recipeSources.mapCount", state, ctx)
        return n == 1 and _text("RS_MAP_PLACE") or _text("RS_MAP_PLACES"):format(n)
    end,
})
Selectors:Register("recipeSources.hasMappable", {
    calls = { "recipeSources.mapCount" },
    fn = function(state, ctx) return Selectors:Call("recipeSources.mapCount", state, ctx) > 0 end,
})

-- ===== The Filters bar ========================================================

local _countTicks = HDG.VendorFilters.CountTicks
-- The Filters button's badge: every tick is in one of its menus.
Selectors:Register("recipeSources.menuTickCount", {
    calls = { "recipeSources.ticks" },
    fn = function(state, ctx) return _countTicks(Selectors:Call("recipeSources.ticks", state, ctx)) end,
})

local function _addValues(rows, values)
    local wasHead
    for _, entry in ipairs(values) do
        if wasHead and not entry.isHead then rows[#rows + 1] = { kind = "divider" } end
        rows[#rows + 1] = { kind = "checkbox", value = entry.tick, text = entry.label }
        wasHead = entry.isHead
    end
end

local function _menuRows(menu, counts, ticks)
    local rows = {
        { kind = "action", text = _text("DECOR_FM_CLEAR"):format(_text(menu.label)),
          action = "RS_CLEAR_FILTERS", payload = { menu = menu.id } },
        { kind = "divider" },
    }
    _addValues(rows, RF.MenuValues(menu.id, counts, ticks))
    if #rows == 2 then rows[3] = { kind = "title", text = _text("DECOR_FM_NONE_FIT") } end
    return rows
end

for _, menu in ipairs(C.RS_FILTER_MENUS) do
    local counts = "recipeSources.filterCounts_" .. menu.id
    Selectors:Register(counts, {
        memoized = true,
        calls = { "recipeSources.ask", "recipeSources.models" },
        fn = function(state, ctx)
            return RF.Counts(Selectors:Call("recipeSources.ask", state, ctx), Selectors:Call("recipeSources.models", state, ctx).list, menu.id)
        end,
    })
    -- Named by the menu button, not bound: read when the menu opens.
    Selectors:Register("recipeSources.filterMenu_" .. menu.id, {
        reads = { "account.config.locale", "session.itemNames.names" },
        calls = { counts, "recipeSources.ticks" },
        fn = function(state, ctx)
            return _menuRows(menu, Selectors:Call(counts, state, ctx), Selectors:Call("recipeSources.ticks", state, ctx))
        end,
    })
    Selectors:Register("recipeSources.filterMenuCount_" .. menu.id, {
        calls = { "recipeSources.ticks" },
        fn = function(state, ctx) return _countTicks(Selectors:Call("recipeSources.ticks", state, ctx), menu.id) end,
    })
end

-- ===== Under the search: what is ticked =======================================
-- One chip per tick, in the menus' order, then by name.
local MENU_ORDER = {}
for i, menu in ipairs(C.RS_FILTER_MENUS) do MENU_ORDER[menu.id] = i end

Selectors:Register("recipeSources.chips", {
    memoized = true,
    reads = { "account.config.locale", "session.itemNames.names" },
    calls = { "recipeSources.ticks" },
    fn = function(state, ctx)
        local out = {}
        for tick in pairs(Selectors:Call("recipeSources.ticks", state, ctx)) do
            local group, value = RF.Split(tick)
            out[#out + 1] = { tick = tick, order = MENU_ORDER[group], label = _text("DECOR_CHIP_VALUE"):format(RF.Label(group, value)) }
        end
        table.sort(out, function(a, b)
            if a.order ~= b.order then return a.order < b.order end
            if a.label ~= b.label then return a.label < b.label end
            return a.tick < b.tick
        end)
        return out
    end,
})
Selectors:Register("recipeSources.hasChips", {
    calls = { "recipeSources.ticks" },
    fn = function(state, ctx) return next(Selectors:Call("recipeSources.ticks", state, ctx)) ~= nil end,
})

-- ===== The rows ===============================================================
-- header  = { kind, key, label, count, collapsed, atlas?, part?, isHere?, side?, isBand = true }
-- recipe  = { kind, key, itemID, name, isKnown, how, alt?, alts? }
-- teacher = { kind, key, teacherKey, name, isKnown, how, side? }
--
-- Rows are reused across rebuilds, one table per row key: a keystroke or filter click
-- stamped a fresh table for every row (memory playbook, 2026-10-26: 162 KB a push offline).
-- A deliberate exception to selector purity, as Decor's rows: a rebuild restamps the rows
-- the previous result holds. Safe because nothing keeps an older result -- the list refills
-- from the new array, new on every compute, so `_sameItems` still sees the change. The cache
-- is a memo rather than a file-level table: the window's close wipes every memo, so the whole
-- cache goes (a weak file-level table keeps its hash part).
Selectors:Register("recipeSources._rowCache", {
    memoized = true,
    reads = {},
    fn = function() return {} end,
})

local _put, _rowFor = HDG.Memo.Put, HDG.Memo.RowFor

-- ----- By Recipe -----

local function _groupByProfession(models)
    local groups, order = {}, {}
    for _, m in ipairs(models) do
        if not groups[m.profession] then
            groups[m.profession] = {}
            order[#order + 1] = m.profession
        end
        table.insert(groups[m.profession], m)
    end
    table.sort(order)
    return groups, order
end

-- Who knows it beats how it is learned: "You", or an alt by name.
local function _recipeRow(cache, m, K)
    local row, known = _rowFor(cache, "r:" .. m.itemID, "recipe"), RM.KnownState(K, m.itemID)
    local alts = known == "alt" and K.altChars[m.itemID] or nil
    row.itemID, row.name, row.isKnown = m.itemID, m.name, known ~= "none"
    row.how = known == "you" and _text("RS_YOU") or m.how
    _put(row, "alt", alts and alts[1])
    _put(row, "alts", alts and #alts > 1 and alts or nil)   -- named when the mouse is over the row
    return row
end

local function _professionRow(cache, prof, stat, collapsed)
    local row = _rowFor(cache, "P:" .. prof, "header")
    row.label, row.collapsed = prof, collapsed
    row.count, row.part = _text("RS_GROUP_LEARNED"):format(stat.known, stat.total), stat.known / stat.total
    _put(row, "atlas", HDG.Format.ProfessionAtlas(prof))
    return row
end

Selectors:Register("recipeSources.recipeRows", {
    memoized = true,
    reads = { UI_PATH .. ".collapsed", "account.config.locale" },
    calls = { "recipeSources.filtered", "recipeSources.profStats", "recipeSources._rowCache", "recipes.knowledge" },
    fn = function(state, ctx)
        local cache = Selectors:Call("recipeSources._rowCache", state, ctx)
        local K = Selectors:Call("recipes.knowledge", state, ctx)
        local stats = Selectors:Call("recipeSources.profStats", state, ctx)
        local collapsed = state.session.ui.recipeSources.collapsed
        local groups, order = _groupByProfession(Selectors:Call("recipeSources.filtered", state, ctx))
        local out = {}
        for _, prof in ipairs(order) do
            local isFolded = collapsed["P:" .. prof] == true
            out[#out + 1] = _professionRow(cache, prof, stats[prof], isFolded)
            for _, m in ipairs(isFolded and {} or groups[prof]) do out[#out + 1] = _recipeRow(cache, m, K) end
        end
        return out
    end,
})

-- ----- By Teacher -----

local NOBODY, _spot = RM.NOBODY, RM.Spot

local function _newestExpansion(t)
    local best = 0
    for exp in pairs(t.exps) do best = math.max(best, HDG.Expansion.GetIndex(exp) or 0) end   -- exception(nullable): "?" has no index
    return best
end

-- The zone the player stands in, then the zone with the newest expansion's teachers.
local function _bySpot(groups, here)
    return function(a, b)
        if (a == NOBODY) ~= (b == NOBODY) then return b == NOBODY end
        if (here[a] == true) ~= (here[b] == true) then return here[a] == true end
        if groups[a].rank ~= groups[b].rank then return groups[a].rank > groups[b].rank end
        return a < b
    end
end

local function _groupBySpot(teachers, here)
    local groups, order = {}, {}
    for _, t in ipairs(teachers) do
        local spot = _spot(t)
        if not groups[spot] then
            groups[spot] = { rank = 0 }
            order[#order + 1] = spot
        end
        table.insert(groups[spot], t)
        groups[spot].rank = math.max(groups[spot].rank, _newestExpansion(t))
    end
    table.sort(order, _bySpot(groups, here))
    return groups, order
end

-- Something to learn, then nothing left, then training only.
local function _teacherRank(t, K)
    if #t.recipes == 0 then return 3 end
    return RM.ToLearn(t, K) > 0 and 1 or 2
end
local function _sortTeachers(list, K)
    local rank = {}
    for _, t in ipairs(list) do rank[t] = _teacherRank(t, K) end
    table.sort(list, function(a, b)
        if rank[a] ~= rank[b] then return rank[a] < rank[b] end
        if a.who ~= b.who then return a.who < b.who end
        return a.key < b.key
    end)
end

-- "A" or "H" when everyone here is that faction's: the zone wears the badge, not each row.
local function _sharedSide(list)
    local side = list[1].side
    if #list < 2 or (side ~= "A" and side ~= "H") then return nil end
    for _, t in ipairs(list) do
        if t.side ~= side then return nil end
    end
    return side
end

local function _toLearnText(n) return n > 0 and _text("RS_TO_LEARN"):format(n) or _text("RS_ALL_LEARNED") end

local function _zoneRow(cache, spot, list, K, collapsed, isHere)
    local row = _rowFor(cache, "T:" .. spot, "header")
    row.label = spot == NOBODY and _text("RS_GROUP_OTHER") or list[1].zoneText
    row.collapsed, row.isHere = collapsed, isHere
    row.count = _toLearnText(_countToLearn(list, K))
    _put(row, "side", _sharedSide(list))
    return row
end

local function _teacherRow(cache, t, K, isSideShared)
    local row, left = _rowFor(cache, "t:" .. t.key, "teacher"), RM.ToLearn(t, K)
    local isTraining = #t.recipes == 0
    row.teacherKey, row.name, row.isKnown = t.key, t.who, not isTraining and left == 0
    row.how = isTraining and _text("RS_TRAINING_ONLY") or _toLearnText(left)
    _put(row, "side", not isSideShared and t.side or nil)
    return row
end

Selectors:Register("recipeSources.teacherRows", {
    memoized = true,
    reads = { UI_PATH .. ".collapsed", "account.config.locale" },
    calls = { "recipeSources.teachers", "recipeSources.currentZones", "recipeSources._rowCache", "recipes.knowledge" },
    fn = function(state, ctx)
        local cache = Selectors:Call("recipeSources._rowCache", state, ctx)
        local K     = Selectors:Call("recipes.knowledge", state, ctx)
        local here  = Selectors:Call("recipeSources.currentZones", state, ctx)
        local collapsed = state.session.ui.recipeSources.collapsed
        local groups, order = _groupBySpot(Selectors:Call("recipeSources.teachers", state, ctx), here)
        local out = {}
        for _, spot in ipairs(order) do
            local list, isFolded = groups[spot], collapsed["T:" .. spot] == true
            _sortTeachers(list, K)
            local header = _zoneRow(cache, spot, list, K, isFolded, here[spot] == true)
            out[#out + 1] = header
            for _, t in ipairs(isFolded and {} or list) do out[#out + 1] = _teacherRow(cache, t, K, header.side ~= nil) end
        end
        return out
    end,
})
