-- HDGR_Selectors_StylesBrowse.lua
-- ============================================================================
-- Styles > Browse: every set of decor as a card on a shelf. The player's own, the Room
-- Concepts and the Collections; and, under a search, the sets with such a decor in them.
--
--   styles.sets         every set with what it holds and how much of it is collected
--   styles.browse.rows  the page, a row a line: headings, lines of cards, words for an empty shelf
--   styles.tabText_*    the tabs over it
--
-- What a set holds is HDG.StyleResolve's answer (HDGR_Selectors_Styles.lua). The cards are
-- drawn by HDGR_Controller_StylesShelves.lua; an opened set is HDGR_Selectors_StylesOpen.lua.

HDG = HDG or {}
local Selectors = HDG.Selectors
local C         = HDG.Constants
local S         = C.STYLE_SHELVES
local Resolve   = HDG.StyleResolve
local ST        = HDG.SearchText

local function _text(key) return HDG.Locale:Get(key) end
local function _amount(n) return n > 0 and HDG.Format.FormatAmount(n) or "0" end

-- ===== What each set holds ===================================================

local GROUP_OF = { style = "mine", smartset = "mine", shopping = "mine", snapshot = "mine",
                   concept = "concept", collection = "collection" }
-- The player's own kinds, in the order the Yours tab lists them. `make` is the button that
-- adds one (HDGR_Controller_StylesShelves.lua, ACTS).
local OWN_KINDS = {
    { type = "style",    make = "newStyle",    plural = "STY_KIND_STYLES",    one = "STY_KIND_STYLE",    none = "STY_NONE_STYLE",    button = "STY_NEW_STYLE" },
    { type = "smartset", make = "newSmartSet", plural = "STY_KIND_SMARTSETS", one = "STY_KIND_SMARTSET", none = "STY_NONE_SMARTSET", button = "STY_NEW_SMARTSET" },
    { type = "shopping", make = "import",      plural = "STY_KIND_SHOPPINGS", one = "STY_KIND_SHOPPING", none = "STY_NONE_SHOPPING", button = "STY_IMPORT_LIST" },
    { type = "snapshot", make = "snapshot",    plural = "STY_KIND_SNAPSHOTS", one = "STY_KIND_SNAPSHOT", none = "STY_NONE_SNAPSHOT", button = "STY_SAVE_PLACED_DECOR" },
}
local OWN_KIND = {}
for _, kind in ipairs(OWN_KINDS) do OWN_KIND[kind.type] = kind end
HDG.StyleResolve.OwnKind = OWN_KIND

-- Scoring the catalog is the slow part, so what the rules pick is kept apart from what is
-- collected: these wait for a change of decor (session.catalog.itemCount), not for every one placed.
-- The Room Concepts don't change at all, the player's Smart Sets with every edit.
Selectors:Register("styles.conceptMembers", {
    memoized = true,
    reads = { "session.catalog.itemCount", "session.resolvers.staticData.tick" },
    fn = function()
        local out = {}
        for id, ids in pairs(Resolve.SignaturesOf(HDG.StaticData.Styles:GetDefinitions())) do
            out["concept:" .. id] = ids
        end
        return out
    end,
})
Selectors:Register("styles.smartsetMembers", {
    memoized = true,
    reads = { "account.collections", "account.myTags", "session.styles.changeSeq", "session.catalog.itemCount",
              "session.resolvers.staticData.tick" },
    fn = function(state)
        local out = {}
        for id, def in pairs(state.account.collections) do
            if def.type == "smartset" then out[id] = Resolve.ItemsFor(id, state) end
        end
        return out
    end,
})

-- A list to shop from and a record of what stands in a house are not there to be completed.
local function _isToCollect(kind) return kind ~= "shopping" and kind ~= "snapshot" end

local function _set(entry, ids, isCollected)
    local have = 0
    for _, itemID in ipairs(ids) do if isCollected(itemID) then have = have + 1 end end
    local def = entry.def
    return {
        id = entry.id, type = entry.type, group = GROUP_OF[entry.type], name = Resolve.EntryName(entry), def = def,
        ids = ids, total = #ids, have = have, toCollect = _isToCollect(entry.type),
        isDone = _isToCollect(entry.type) and #ids > 0 and have == #ids,
        made = def.createdAt or def.takenAt or 0,   -- exception(optional): shipped sets have no date, nor had Smart Sets before v3.59.0
    }
end

-- Newest first, the empty ones after the rest; the shipped sets by name, as they come.
local function _byNewest(a, b)
    if (a.total == 0) ~= (b.total == 0) then return b.total == 0 end
    if a.made ~= b.made then return a.made > b.made end
    return a.name:lower() < b.name:lower()
end

-- { mine = {...}, concept = {...}, collection = {...}, byID = { [id] = set } }
Selectors:Register("styles.sets", {
    memoized = true,
    reads = { "account.collections", "account.vendorShoppingLists", "account.craft.history",
              "session.styles.changeSeq", "session.resolvers.catalog.tick", "session.resolvers.staticData.tick" },
    calls = { "styles.conceptMembers", "styles.smartsetMembers", "decor.isCollected" },
    fn = function(state, ctx)
        local concepts    = Selectors:Call("styles.conceptMembers", state, ctx)
        local smartsets   = Selectors:Call("styles.smartsetMembers", state, ctx)
        local isCollected = Selectors:Call("decor.isCollected", state, ctx)
        local out = { mine = {}, concept = {}, collection = {}, byID = {} }
        for _, entries in pairs(Resolve.Entries(state)) do
            for _, entry in ipairs(entries) do
                local ids = concepts[entry.id] or smartsets[entry.id] or Resolve.EntryItems(entry, state)
                local set = _set(entry, ids, isCollected)
                local group = out[set.group]
                group[#group + 1], out.byID[entry.id] = set, set
            end
        end
        table.sort(out.mine, _byNewest)
        return out
    end,
})

-- ===== The tabs ==============================================================

-- "Room concepts 17". A search leaves the number alone: it is how many there are.
local TAB_WORDS = { all = "COMMON_ALL", mine = "STY_TAB_MINE", concept = "STY_TAB_CONCEPT", collection = "STY_TAB_COLLECTION" }
for _, tab in ipairs(C.STYLE_TABS) do
    Selectors:Register("styles.tabText_" .. tab, {
        reads = { "account.config.locale" },
        calls = { "styles.collectionsByType" },
        fn = function(state, ctx)
            local n = 0
            for kind, count in pairs(Selectors:Call("styles.collectionsByType", state, ctx)) do
                if tab == "all" or GROUP_OF[kind] == tab then n = n + count end
            end
            return ("%s %d"):format(_text(TAB_WORDS[tab]), n)
        end,
    })
end

-- ===== The cards =============================================================

-- "740 of 752 collected"; "" while the catalog is still loading.
local function _progress(set)
    if set.total == 0 then return HDG.HousingCatalogObserver:IsReady() and _text("STY_EMPTY") or "" end
    if set.isDone then return _text("STY_ALL_COLLECTED"):format(_amount(set.total)) end
    return _text("STY_N_COLLECTED"):format(_amount(set.have), _amount(set.total))
end
HDG.StyleResolve.Progress = _progress

-- One of the player's own says what it is first: "Style, 40/47", "Snapshot, 31 placed".
local function _ownLine(set)
    local kind = _text(OWN_KIND[set.type].one)
    if set.total == 0 then return _text("STY_OWN_EMPTY"):format(kind) end
    if set.type == "shopping" then return _text("STY_OWN_DECOR"):format(kind, set.total) end
    if set.type == "snapshot" then return _text("STY_OWN_PLACED"):format(kind, set.total) end
    return ("%s, %d/%d"):format(kind, set.have, set.total)
end

-- What stands for one of the player's own: a piece of each kind of decor in it, then more
-- of the same until the card is full. A decor the game has only a model of is passed over.
local function _pictures(ids)
    local out, more, kinds = {}, {}, {}
    for _, itemID in ipairs(ids) do
        local row = HDG.HousingCatalogObserver:GetRow(itemID)
        if row and not row.iconModel and (row.iconTexture or row.iconAtlas) then   -- exception(nullable): the catalog is cold, or no longer has the decor
            local kind = row.categoryID or "none"   -- exception(boundary): the game puts some decor in no category
            local list = kinds[kind] and more or out
            kinds[kind] = true
            list[#list + 1] = itemID
        end
        if #out == S.PICTURES then return out end
    end
    for _, itemID in ipairs(more) do
        if #out == S.PICTURES then break end
        out[#out + 1] = itemID
    end
    return out
end
HDG.StyleResolve.Pictures = _pictures

local function _card(set, shape)
    return {
        kind = "card", id = set.id, type = set.type, group = set.group, shape = shape,
        name = set.name, line = set.group == "mine" and _ownLine(set) or _progress(set),
        isDone = set.isDone, share = set.toCollect and set.total > 0 and set.have / set.total or nil,
        color = set.def.color, description = set.def.description,
        pieces = set.def.cover or _pictures(set.ids),
    }
end
local function _roomCard(set) return _card(set, "room") end
local function _smallCard(set) return _card(set, "small") end

-- ===== The rows ==============================================================

local function _heading(out, key, text, spec)
    spec = spec or {}
    spec.kind, spec.key, spec.text = "heading", key, text
    spec.height  = spec.isCategory and S.SUBHEADING or S.HEADING
    spec.buttons = spec.buttons or {}
    out[#out + 1] = spec
end
local function _gap(out) out[#out + 1] = { kind = "heading", key = "gap", text = "", height = S.GAP, buttons = {} } end
local function _empty(out, key, text, act, button)
    out[#out + 1] = { kind = "empty", key = "empty:" .. key, text = text, height = S.EMPTY, buttons = { { act = act, text = _text(button) } } }
end

-- Cards side by side, a row for every line of them.
local function _shelf(out, key, across, cellHeight, cards)
    for first = 1, #cards, across do
        local line = {}
        for i = first, math.min(first + across - 1, #cards) do
            cards[i].col = i - first + 1
            line[#line + 1] = cards[i]
        end
        out[#out + 1] = { kind = "shelf", key = key .. ":" .. first, across = across, cellHeight = cellHeight,
                          height = cellHeight + S.GAP, cells = line }
    end
end
local function _cards(sets, make)
    local out = {}
    for i, set in ipairs(sets) do out[i] = make(set) end
    return out
end
local function _smallShelf(out, key, sets) _shelf(out, key, S.SMALLS, S.SMALL, _cards(sets, _smallCard)) end

-- Today's room, twice as tall and as wide, with four more beside it.
local function _dayShelf(out, sets)
    local cards = _cards(sets, _roomCard)
    local day = table.remove(cards, (HDG.Format.DayNumber(_G.time()) - 1) % #cards + 1)   -- exception(boundary): the wall clock picks it
    day.shape, day.col, day.colSpan, day.rowSpan = "day", 1, 2, 2
    local beside = { day }
    for i = 1, math.min(4, #cards) do
        local card = table.remove(cards, 1)
        card.col, card.row = (i - 1) % 2 + 3, i > 2 and 2 or 1
        beside[#beside + 1] = card
    end
    out[#out + 1] = { kind = "shelf", key = "concept:day", across = S.ROOMS, cellHeight = S.ROOM,
                      height = 2 * (S.ROOM + S.GAP), cells = beside }
    _shelf(out, "concept", S.ROOMS, S.ROOM, cards)
end

-- The newest few of the player's own and where to start another.
local function _addYours(out, sets, searching)
    if searching then
        if #sets > 0 then _heading(out, "mine", _text("STY_TAB_MINE")) end
        return _smallShelf(out, "mine", sets)
    end
    local more = #sets > S.YOURS and { { act = "showMine", text = _text("STY_SHOW_ALL"):format(#sets) } }
    _heading(out, "mine", _text("STY_TAB_MINE"), { buttons = more or nil })
    local cards = {}
    for i = 1, math.min(S.YOURS, #sets) do cards[i] = _smallCard(sets[i]) end
    cards[#cards + 1] = { kind = "new", id = "new", colSpan = S.SMALLS - #cards }
    _shelf(out, "mine", S.SMALLS, S.SMALL, cards)
end

-- My Styles by the player's own categories: what is in none first, under a heading only
-- when there are categories to be out of.
local function _addCategories(out, sets, state, searching)
    local cats = state.account.styleCategories
    local byCat, loose = Resolve.ByCategory(sets, cats)
    if next(cats) and #loose > 0 then _heading(out, "cat:loose", _text("STY_LANDING_LOOSE"), { isCategory = true }) end
    _smallShelf(out, "style:loose", loose)
    for _, cat in ipairs(Resolve.SortedCategories(cats)) do
        local inIt = byCat[cat.id]
        if #inIt > 0 or not searching then
            _heading(out, cat.id, cat.name, { isCategory = true, categoryID = cat.id, count = #inIt, buttons = {
                { act = "addStyles", text = _text("STY_LANDING_ADD_STYLES"), tooltip = "StylesCategoryAdd" },
                { act = "renameCategory", text = _text("STY_LANDING_RENAME") },
                { act = "deleteCategory", text = _text("STY_LANDING_DELETE"), tooltip = "StylesCategoryDelete" } } })
            _smallShelf(out, "style:" .. cat.id, inIt)
        end
    end
end

local function _ofKind(sets, kind)
    local out = {}
    for _, set in ipairs(sets) do if set.type == kind then out[#out + 1] = set end end
    return out
end
-- One of the player's kinds on the Yours tab, or the words that stand in for it.
local function _addOwnKind(out, kind, sets, state, searching)
    if #sets == 0 and searching then return end
    local buttons = { { act = kind.make, text = _text(kind.button) } }
    if kind.type == "style" then
        table.insert(buttons, 1, { act = "newCategory", text = _text("STY_LANDING_NEW_CATEGORY"), tooltip = "StylesCategoryNew" })
    end
    _heading(out, kind.type, _text(kind.plural), { buttons = #sets > 0 and buttons or nil })
    if #sets == 0 then return _empty(out, kind.type, _text(kind.none), kind.make, kind.button) end
    if kind.type == "style" then return _addCategories(out, sets, state, searching) end
    _smallShelf(out, kind.type, sets)
end

-- The two shipped shelves. Alone on a tab they need no name over them.
local function _addShipped(out, group, sets, tab, searching)
    if #sets == 0 then return end
    if tab == "all" then _heading(out, group, _text(TAB_WORDS[group])) else _gap(out) end
    if group == "collection" then return _smallShelf(out, group, sets) end
    if searching then return _shelf(out, group, S.ROOMS, S.ROOM, _cards(sets, _roomCard)) end
    _dayShelf(out, sets)
end

-- ===== The search ============================================================

-- itemID -> true for every decor of that name.
local function _namedDecor(words)
    local out = {}
    HDG.HousingCatalogObserver:IterateRows(function(itemID, row)
        if ST.Says(ST.Loose(row.name), words) then out[itemID] = true end
    end)
    return out
end
local function _hitsIn(set, named)
    local hits = {}
    for _, itemID in ipairs(set.ids) do if named[itemID] then hits[#hits + 1] = itemID end end
    return hits
end
-- The sets with such a decor in them, the most of it first. Opening one takes the search along.
local function _addHolders(out, sets, words, typed)
    local named, cards = _namedDecor(words), {}
    for _, set in ipairs(sets) do
        local hits = _hitsIn(set, named)
        if #hits > 0 then
            local card = _smallCard(set)
            card.pieces, card.line, card.find, card.hits = _pictures(hits), _text("STY_N_IN_IT"):format(#hits), typed, #hits
            cards[#cards + 1] = card
        end
    end
    if #cards == 0 then return end
    table.sort(cards, function(a, b)
        if a.hits ~= b.hits then return a.hits > b.hits end
        return a.name < b.name
    end)
    _heading(out, "holders", _text("STY_WITH_DECOR"):format(typed))
    _shelf(out, "holders", S.SMALLS, S.SMALL, cards)
end

-- The sets of the tab, group by group, split by whether the search names them.
local function _split(sets, tab, words)
    local named, others = { mine = {}, concept = {}, collection = {} }, {}
    for group, list in pairs(named) do
        for _, set in ipairs((tab == "all" or tab == group) and sets[group] or {}) do   -- exception(false-positive): a group of another tab has no part in this one
            local into = ST.Says(ST.Loose(set.name), words) and list or others
            into[#into + 1] = set
        end
    end
    return named, others
end

Selectors:Register("styles.browse.rows", {
    memoized = true,
    reads = { "account.config.locale", "account.styleCategories",
              "session.ui.styles.landing.filter", "session.ui.styles.landing.search",
              "session.resolvers.catalog.tick" },
    calls = { "styles.sets" },
    fn = function(state, ctx)
        local landing = state.session.ui.styles.landing
        local tab, typed = landing.filter, HDG.Format.Trim(landing.search)
        local searching, words, out = typed ~= "", ST.Words(typed), {}
        local sets, others = _split(Selectors:Call("styles.sets", state, ctx), tab, words)
        if tab == "all" then _addYours(out, sets.mine, searching) end
        if tab == "mine" then
            for _, kind in ipairs(OWN_KINDS) do _addOwnKind(out, kind, _ofKind(sets.mine, kind.type), state, searching) end
        end
        _addShipped(out, "concept", sets.concept, tab, searching)
        _addShipped(out, "collection", sets.collection, tab, searching)
        if #typed >= S.FIND and #words > 0 then _addHolders(out, others, words, typed) end
        if #out == 0 then
            _gap(out)
            _empty(out, "search", _text("STY_NO_MATCH"):format(typed), "clearSearch", "STY_CLEAR_SEARCH")
        end
        return out
    end,
})
