-- HDG.Selectors: the title bar's search. How a record is matched and ranked is
-- UI/HDGR_TitleSearch.lua's (HDG.TitleSearch); here is what there is to find and what each
-- row says of itself.
--
--   titleSearch.corrected the search with its typos put right, or false
--   titleSearch.asked     what is looked for: that, else the search as typed
--   titleSearch.ask       the words, or false while there are too few letters
--   titleSearch.of_<kind> the hits of one kind (Constants.TITLE_SEARCH.KINDS), best first
--   titleSearch.results   the kinds in the order they show, each with its hits
--   titleSearch.rows      the list on the right: headings and hits
--   titleSearch.kindRows  the list on the left
--   titleSearch.picked    the key of the row that Enter opens, or false
--   titleSearch.tracks    how tall the panel is
--   titleSearch.isHelpShown, .try_<key>, .finds_<key>, .<key>_<column>   the card under the ?
--
-- A hit is its own list row: { kind = "hit", key, group, id, name, fit, sort } and what its
-- kind needs to say more. A search can have 3,000 of them, so what a row says is worked out
-- for the rows on screen alone: `x.face(hit)` -> { line, atlas | itemID, side, isCollected }.

HDG = HDG or {}
local Selectors = HDG.Selectors
local TS   = HDG.TitleSearch
local ST   = HDG.SearchText
local C    = HDG.Constants
local SIZE = C.TITLE_SEARCH

local function _text(key) return HDG.Locale:Get(key) end
local function _accent() return HDG.Theme:ColorCode("semantic.accent") end
local function _count(n) return n == 0 and "0" or HDG.Format.FormatAmount(n) end

-- ===== What was typed ========================================================

Selectors:Register("titleSearch.query", {
    reads = { "session.ui.titleSearch.query" },
    fn = function(state) return state.session.ui.titleSearch.query end,
})
Selectors:Register("titleSearch.ask", {
    memoized = true,
    calls = { "titleSearch.asked" },
    fn = function(state, ctx) return TS.Ask(Selectors:Call("titleSearch.asked", state, ctx)) or false end,   -- exception(nullable): too few letters to look for
})
Selectors:Register("titleSearch.isShown", {
    reads = { "session.ui.titleSearch.isOpen" },
    calls = { "titleSearch.ask" },
    fn = function(state, ctx) return state.session.ui.titleSearch.isOpen and Selectors:Call("titleSearch.ask", state, ctx) ~= false end,
})

-- ===== What there is to find =================================================

local function _hit(group, id, name, fit)
    return { kind = "hit", key = group .. ":" .. id, group = group, id = id, name = name, fit = fit, sort = TS.SortName(name) }
end
local function _add(out, hit)
    out[#out + 1] = hit
    return hit
end

-- A record found by its name, else by `via`; nil when neither answers.
local function _find(out, ask, group, id, name, via)
    local fit = TS.NameFit(name, ask)
    if fit == 0 then
        if not (via and TS.HasVia(name, via, ask)) then return nil end   -- exception(optional): a style has nothing but its name
        fit = TS.VIA
    end
    return _add(out, _hit(group, id, name, fit))
end

-- A heading of the sidebar is a screen of its own when none of its pages is that screen.
local function _isScreen(node)
    if node.noNavigate then return false end
    for _, child in ipairs(node.children or {}) do   -- exception(optional): Decor has no pages under it
        if child.action or child.view == node.view then return false end
    end
    return true
end
local function _screenClick(node, child)
    if child.launcher then return { kind = "launcher", action = child.launcher, window = child.window } end
    if child.action then return { kind = "action", view = node.view, action = child.action, payload = child.payload } end
    return { kind = "view", view = child.view }
end
local function _screen(out, ask, name, via, line, icon, click)
    local hit = _find(out, ask, "screen", name .. ":" .. line, name, via)
    if hit then hit.line, hit.icon, hit.click = line, icon, click end   -- exception(nullable): it does not answer
end

local function _addPages(out, ask, node, isDebug)
    for _, child in ipairs(node.children or {}) do   -- exception(optional): as in _isScreen
        if not child.gatedBy or isDebug then
            local line = child.window and _text("TS_WINDOW") or _text("TS_SCREEN_UNDER"):format(node.label)
            _screen(out, ask, child.label, node.label, line, node.icon, _screenClick(node, child))
        end
    end
end

local FIND = {}

FIND.screen = { reads = { "account.config.locale" }, calls = { "config.debug" },
    fn = function(ask, out, state, ctx)
        local isDebug, tools = Selectors:Call("config.debug", state, ctx), nil
        for _, node in ipairs(C.NAV_TREE) do
            if _isScreen(node) then _screen(out, ask, node.label, nil, _text("TS_SCREEN"), node.icon, { kind = "view", view = node.view }) end
            _addPages(out, ask, node, isDebug)
            if node.collapseKey == "tools" then tools = node end
        end
        local line = _text("TS_SETTINGS")
        for _, sec in ipairs(C.CONFIG_SECTIONS) do
            _screen(out, ask, _text(sec.title), line, line, tools.icon, { kind = "section", section = sec.key })
        end
    end }

FIND.style = { calls = { "styles.sets" },
    fn = function(ask, out, state, ctx)
        for _, set in pairs(Selectors:Call("styles.sets", state, ctx).byID) do
            local hit = _find(out, ask, "style", set.id, set.name)
            if hit then hit.set = set end   -- exception(nullable): it does not answer
        end
    end }

FIND.vendor = { calls = { "acq.allVendors" },
    fn = function(ask, out, state, ctx)
        for _, v in ipairs(Selectors:Call("acq.allVendors", state, ctx)) do
            local hit = ST.Says(v.search, ask.words) and _find(out, ask, "vendor", v.name .. ":" .. v.zone, v.name, v.zone)
            if hit then hit.vendor = v end   -- exception(nullable): it does not answer
        end
    end }

local function _repVendors(rep)
    local names = {}
    for i, v in ipairs(rep.vendors) do names[i] = v.name end
    return table.concat(names, "\n")
end
FIND.rep = { calls = { "reputations.index" },
    fn = function(ask, out, state, ctx)
        for _, rep in ipairs(Selectors:Call("reputations.index", state, ctx).list) do
            local hit = ST.Says(rep.search, ask.words) and _find(out, ask, "rep", rep.key, rep.name, _repVendors(rep))
            if hit then hit.rep = rep end   -- exception(nullable): it does not answer
        end
    end }

-- The kinds found by every word typed.
local OTHER_KINDS = {}
for _, kind in ipairs(SIZE.KINDS) do
    if kind.key ~= "decor" then OTHER_KINDS[#OTHER_KINDS + 1] = "titleSearch.of_" .. kind.key end
end
Selectors:Register("titleSearch.isFoundElsewhere", {
    calls = OTHER_KINDS,
    fn = function(state, ctx)
        for _, name in ipairs(OTHER_KINDS) do
            if #Selectors:Call(name, state, ctx) > 0 then return true end
        end
        return false
    end,
})
local function _matchNone() return false end
-- { { "red", "blue" }, { "rug" } } as they are looked for, and all in one list.
local function _wordLists(reading)
    local lists, all = HDG.SearchReader.Words(reading), {}
    for i, words in ipairs(lists) do
        lists[i] = ST.Words(table.concat(words, " "))
        for _, word in ipairs(lists[i]) do all[#all + 1] = word end
    end
    return lists, all
end
-- What the Decor search makes of it: { matches = fn(row), reading, lists, words = every word decor is
-- found by }. Decor that fits only some of the words is no answer beside a quest of that very name.
Selectors:Register("titleSearch.decorReading", {
    memoized = true,
    reads = { "session.resolvers.catalog.tick", "session.resolvers.staticData.tick" },
    calls = { "titleSearch.asked", "titleSearch.isFoundElsewhere", "decor.filterKnown" },
    fn = function(state, ctx)
        local asked = Selectors:Call("titleSearch.asked", state, ctx)
        local matches, reading = HDG.DecorSearch.Build(asked, Selectors:Call("decor.filterKnown", state, ctx))
        if #reading.missing > 0 and Selectors:Call("titleSearch.isFoundElsewhere", state, ctx) then
            matches, reading = _matchNone, HDG.SearchReader.AsTyped(ST.Typed(asked))
        end
        local lists, words = _wordLists(reading)
        return { matches = matches, reading = reading, lists = lists, words = words }
    end,
})
-- What the Decor search lists (HDG.DecorSearch), so the two agree.
FIND.decor = { reads = { "session.resolvers.catalog.tick" },
    calls = { "titleSearch.decorReading", "decor.isHiddenPvp" },
    fn = function(_ask, out, state, ctx)
        local reading  = Selectors:Call("titleSearch.decorReading", state, ctx)
        local isHidden = Selectors:Call("decor.isHiddenPvp", state, ctx)
        HDG.HousingCatalogObserver:IterateRows(function(itemID, row)
            if reading.matches(row) and not isHidden(itemID) then
                _add(out, _hit("decor", itemID, row.name, math.max(TS.VIA, TS.ChoiceFit(row.name, reading.lists))))
            end
        end)
    end }

-- A quest once, however many decor it leads to: the one it gives, else the first it leads to.
local function _addQuest(found, m, questID, title, fit)
    local gives, was = questID == m.q, found[title]
    if was and (was.gives or not gives) then return end
    local hit = _hit("quest", questID, title, fit)
    hit.model, hit.gives = m, gives
    found[title] = hit
end
local function _addStepsNamed(found, m, titles, ask)
    for _, questID in ipairs(m.steps) do
        local title = titles[questID]
        if title then _addQuest(found, m, questID, title, TS.NameFit(title, ask)) end   -- exception(nullable): a step the search does not name
    end
end
FIND.quest = { calls = { "decorQuests.models" },
    fn = function(ask, out, state, ctx)
        local titles, found = HDG.QuestModels.TitleHits(ask.words), {}
        for _, m in ipairs(Selectors:Call("decorQuests.models", state, ctx).list) do
            _addStepsNamed(found, m, titles, ask)
            local title = HDG.QuestNameResolver:TitleOf(m.q, m.questName)
            local fit = TS.NameFit(title, ask)
            local zone = HDG.QuestModels.ZoneName(m.map)   -- exception(nullable): a quest nobody has placed
            if fit > 0 then _addQuest(found, m, m.q, title, fit)
            elseif zone and TS.HasVia(title, zone, ask) then _addQuest(found, m, m.q, title, TS.VIA) end
        end
        for _, hit in pairs(found) do out[#out + 1] = hit end
    end }

-- The material that answers a word the name does not, by its name; nil for none.
local function _materialFor(name, reagents, words)
    local own = ST.Hay(name)
    for _, word in ipairs(words) do
        if not own:find(word, 1, true) then
            for itemID, info in pairs(reagents or {}) do   -- exception(nullable): a seed recipe listed without reagents
                local material = HDG.Format.LocalItemName(itemID, info.name)
                if TS.Names(material, word) then return material end
            end
        end
    end
    return nil
end
local function _materials(reagents, ask)
    local names = {}
    for _, word in ipairs(ask.words) do
        if #word < SIZE.MATERIAL_LETTERS then return "" end
    end
    for itemID, info in pairs(reagents or {}) do names[#names + 1] = HDG.Format.LocalItemName(itemID, info.name) end   -- exception(nullable): as in _materialFor
    return table.concat(names, "\n")
end
FIND.recipe = { reads = { "session.itemNames.names" }, calls = { "recipes.decorRecipes", "recipes.texts", "recipes.db" },
    fn = function(ask, out, state, ctx)
        local texts, db = Selectors:Call("recipes.texts", state, ctx), Selectors:Call("recipes.db", state, ctx)
        for _, m in ipairs(Selectors:Call("recipes.decorRecipes", state, ctx)) do
            local hit = ST.Says(texts[m.itemID], ask.words)
                and _find(out, ask, "recipe", m.itemID, m.name, _materials(db[m.itemID].reagents, ask))
            if hit then hit.recipe = m end   -- exception(nullable): it does not answer
        end
    end }

-- ===== Typos =================================================================

-- A word of another kind's is no typo either.
local OTHERS = { reads = { "session.ui.titleSearch.query" }, calls = { "titleSearch.query", "decor.searchVocab", "decor.isWordFound", "catalog.isReady" } }
for _, kind in ipairs(SIZE.KINDS) do
    if kind.key ~= "decor" then
        for _, path in ipairs(FIND[kind.key].reads or {}) do OTHERS.reads[#OTHERS.reads + 1] = path end   -- exception(optional): as below
        for _, name in ipairs(FIND[kind.key].calls) do OTHERS.calls[#OTHERS.calls + 1] = name end
    end
end
local function _isFound(word, state, ctx)
    if Selectors:Call("decor.isWordFound", state, ctx)(word) then return true end
    for _, kind in ipairs(SIZE.KINDS) do
        local out = {}
        if kind.key ~= "decor" then FIND[kind.key].fn(TS.AskOf(word), out, state, ctx) end
        if #out > 0 then return true end
    end
    return false
end
Selectors:Register("titleSearch.corrected", {
    memoized = true,
    reads = OTHERS.reads, calls = OTHERS.calls,
    fn = function(state, ctx)
        if not Selectors:Call("catalog.isReady", state, ctx) then return false end
        return HDG.SearchReader.Corrected(Selectors:Call("titleSearch.query", state, ctx), Selectors:Call("decor.searchVocab", state, ctx),
                                          function(word) return _isFound(word, state, ctx) end) or false   -- exception(nullable): no typo
    end,
})
Selectors:Register("titleSearch.asked", {
    calls = { "titleSearch.corrected", "titleSearch.query" },
    fn = function(state, ctx) return Selectors:Call("titleSearch.corrected", state, ctx) or Selectors:Call("titleSearch.query", state, ctx) end,
})

for _, kind in ipairs(SIZE.KINDS) do
    local find = FIND[kind.key]
    local calls = { "titleSearch.ask", "catalog.isReady" }
    for _, name in ipairs(find.calls) do calls[#calls + 1] = name end
    Selectors:Register("titleSearch.of_" .. kind.key, {
        memoized = true,
        reads = find.reads or {}, calls = calls,   -- exception(optional): most are found through selectors alone
        fn = function(state, ctx)
            local ask, out = Selectors:Call("titleSearch.ask", state, ctx), {}
            if not ask or (kind.needsCatalog and not Selectors:Call("catalog.isReady", state, ctx)) then return out end
            find.fn(ask, out, state, ctx)
            table.sort(out, TS.ByFit)
            return out
        end,
    })
end

-- ===== What a row says =======================================================

local function _litVia(text, ask) return TS.Lit(text, ask.words, _accent()) end

-- The words the name does not answer.
local function _missing(hit, words)
    local own, out = ST.Hay(hit.name), {}
    for _, word in ipairs(words) do
        if not own:find(word, 1, true) then out[#out + 1] = word end
    end
    return out
end
local function _says(text, words)
    for _, word in ipairs(words) do
        if TS.Names(text, word) then return true end
    end
    return false
end

local FACE = {}

function FACE.screen(hit) return { line = hit.line, atlas = hit.icon } end

local SET_WORDS = { concept = "TS_ROOM_CONCEPT", collection = "TS_COLLECTION" }
function FACE.style(hit)
    local set = hit.set
    local own = HDG.StyleResolve.OwnKind[set.type]   -- exception(nullable): the shipped sets are nobody's own
    return { line = _text("TS_STYLE_LINE"):format(_text(own and own.one or SET_WORDS[set.type]), set.total), atlas = "catalog-palette-icon" }
end

local function _vendorSells(v, isCollected)
    local goods, have = HDG.VendorFilters.GoodsOf(v), 0
    if #goods == 0 then
        return v.recipeCount == 1 and _text("TS_SELLS_RECIPE") or _text("TS_SELLS_RECIPES"):format(v.recipeCount)
    end
    for _, itemID in ipairs(goods) do if isCollected(itemID) then have = have + 1 end end
    return _text("TS_VENDOR_HAVE"):format(have, #goods)
end
function FACE.vendor(hit, ask, state, ctx)
    local v = hit.vendor
    local sells = _vendorSells(v, Selectors:Call("decor.isCollected", state, ctx))
    local zone = hit.fit == TS.VIA and _litVia(v.zone, ask) or v.zone
    return { line = v.zone == "" and sells or zone .. ", " .. sells, atlas = "housing-decor-vendor_32", side = v.side }   -- exception(boundary): the catalog can ship a vendor with no zone
end

function FACE.rep(hit, ask)
    local rep = hit.rep
    local line = HDG.RepFilters.Label("exp", rep.expansion)
    local first = rep.vendors[1]   -- exception(nullable): a reputation nobody sells for
    if hit.fit == TS.VIA then
        local missing = _missing(hit, ask.words)
        for _, v in ipairs(rep.vendors) do
            if _says(v.name, missing) then line = _text("TS_BY_VENDOR"):format(_litVia(v.name, ask)) break end
        end
    elseif first then line = _text("TS_REP_LINE"):format(line, first.name) end
    return { line = line, itemID = rep.items[1].itemID }
end

-- "Vendor: Kiatke, Stormwind City". A source with no more to say than its kind says it once.
local function _sourceLine(how)
    local kind = C.SOURCE_KIND_BY_KEY[how.kind]
    if not kind or how.plain == kind.label then return how.plain end   -- exception(nullable): the line for no source at all
    local place = how.kind == "VENDOR" and how.meta ~= "" and ", " .. how.meta or ""
    return kind.label .. ": " .. how.plain .. place
end
-- The first way worth naming: "World Vendors" is nobody to go to.
local function _bestSource(hows)
    for _, how in ipairs(hows) do
        local kind = C.SOURCE_KIND_BY_KEY[how.kind]
        if kind and how.plain ~= kind.label and not (how.kind == "VENDOR" and not how.link) then return how end
    end
    return hows[1]
end
local function _sourceSaying(hows, words)
    for _, how in ipairs(hows) do
        if _says(how.plain .. "\n" .. how.meta, words) then return how end
    end
    return nil
end
-- What the decor is found by and its name does not say: each word, or the one that means the same.
local function _decorMissing(hit, row, words, known)
    local out, own = {}, ST.Hay(hit.name)
    for _, word in ipairs(_missing(hit, words)) do
        local said = HDG.DecorSearch.SaidAs(row, word, known)   -- exception(nullable): "red or blue", and it is only one of them
        if said and not own:find(" " .. said .. " ", 1, true) then out[#out + 1] = said end
    end
    return out
end
function FACE.decor(hit, _ask, state, ctx)
    local row  = HDG.HousingCatalogObserver:GetRow(hit.id)
    local words = Selectors:Call("titleSearch.decorReading", state, ctx).words
    local hows, missing = HDG.DecorHow.RowsFor(state, row), _decorMissing(hit, row, words, Selectors:Call("decor.filterKnown", state, ctx))
    local how  = _bestSource(hows)
    local line = _sourceLine(how)
    if #missing > 0 then
        how = _sourceSaying(hows, missing)
        line = how and _litVia(_sourceLine(how), { words = missing }) or _litVia(_text("TS_TAGGED"):format(table.concat(missing, ", ")), { words = missing })   -- exception(nullable): found by what it looks like
    end
    return { line = line, itemID = hit.id, side = how and how.side, isCollected = Selectors:Call("decor.isCollected", state, ctx)(hit.id) }
end

function FACE.quest(hit, ask)
    local m = hit.model
    local line = _text(hit.gives and "TS_QUEST_GIVES" or "TS_QUEST_LEADS"):format(m.name)
    if hit.fit == TS.VIA then line = _text("TS_QUEST_FROM"):format(_litVia(HDG.QuestModels.ZoneName(m.map), ask), m.name) end
    return { line = line, itemID = m.itemID }
end

local function _whoKnows(K, itemID)
    local known = HDG.RecipeModels.KnownState(K, itemID)
    if known == "alt" then return _text("TS_KNOWN_ALT"):format(K.altChars[itemID][1].name) end
    return _text(known == "you" and "TS_KNOWN_YOU" or "TS_KNOWN_NONE")
end
function FACE.recipe(hit, ask, state, ctx)
    local m = hit.recipe
    local line = m.profession .. ", " .. _whoKnows(Selectors:Call("recipes.knowledge", state, ctx), m.itemID)
    if hit.fit == TS.VIA then
        local reagents = Selectors:Call("recipes.db", state, ctx)[m.itemID].reagents
        line = _text("TS_USES"):format(_litVia(_materialFor(hit.name, reagents, ask.words), ask))
    end
    return { line = line, itemID = m.itemID }
end

-- ===== The list ==============================================================

local OF_KINDS = {}
for i, kind in ipairs(SIZE.KINDS) do OF_KINDS[i] = "titleSearch.of_" .. kind.key end

-- { kinds = { { key, spec, hits, count, best, isLoading } }, count, isLoading }
Selectors:Register("titleSearch.results", {
    memoized = true,
    calls = { "catalog.isReady", unpack(OF_KINDS) },
    fn = function(state, ctx)
        local isReady, out = Selectors:Call("catalog.isReady", state, ctx), { kinds = {}, count = 0 }
        for i, spec in ipairs(SIZE.KINDS) do
            local hits = Selectors:Call(OF_KINDS[i], state, ctx)
            out.kinds[i] = { key = spec.key, spec = spec, hits = hits, count = #hits, best = hits[1] and hits[1].fit or 0,   -- exception(nullable): nothing of that kind
                             isLoading = spec.needsCatalog and not isReady }
            out.count = out.count + #hits
        end
        out.isLoading = not isReady
        TS.Order(out.kinds)
        return out
    end,
})

local function _heading(kind)
    local spec = kind.spec
    return { kind = "heading", key = "h:" .. kind.key, group = kind.key, title = _text(spec.title), count = _count(kind.count),
             see = spec.screen and _text("TS_SEE_ALL"):format(_text(spec.screen)) }   -- exception(optional): the screens are on no screen
end
Selectors:Register("titleSearch.rows", {
    memoized = true,
    reads = { "account.config.locale", "account.config.scheme", "session.identity.factionGroup", "session.resolvers.catalog.tick" },
    calls = { "titleSearch.ask", "titleSearch.results", "titleSearch.decorReading", "decor.filterKnown", "decor.isCollected", "recipes.knowledge", "recipes.db" },
    fn = function(state, ctx)
        local ask, res, out = Selectors:Call("titleSearch.ask", state, ctx), Selectors:Call("titleSearch.results", state, ctx), {}
        if not ask then return out end   -- exception(nullable): too few letters
        local decorWords = Selectors:Call("titleSearch.decorReading", state, ctx).words
        local x = { face = function(hit) return FACE[hit.group](hit, ask, state, ctx) end,
                    name = function(hit) return TS.Lit(hit.name, hit.group == "decor" and decorWords or ask.words, _accent()) end }
        for _, kind in ipairs(res.kinds) do
            if kind.count > 0 then out[#out + 1] = _heading(kind) end
            for _, hit in ipairs(kind.hits) do
                hit.x = x
                out[#out + 1] = hit
            end
        end
        if res.isLoading then out[#out + 1] = { kind = "loading", key = "loading", text = _text("TS_LOADING") } end
        return out
    end,
})
Selectors:Register("titleSearch.kindRows", {
    memoized = true,
    reads = { "account.config.locale" },
    calls = { "titleSearch.results" },
    fn = function(state, ctx)
        local out = {}
        for i, kind in ipairs(Selectors:Call("titleSearch.results", state, ctx).kinds) do
            out[i] = { key = kind.key, title = _text(kind.spec.title), isEmpty = kind.count == 0,
                       count = kind.isLoading and "..." or _count(kind.count) }
        end
        return out
    end,
})

-- ===== The panel =============================================================

Selectors:Register("titleSearch.isNothing", {
    calls = { "titleSearch.results" },
    fn = function(state, ctx)
        local res = Selectors:Call("titleSearch.results", state, ctx)
        return res.count == 0 and not res.isLoading
    end,
})
Selectors:Register("titleSearch.hasResults", {
    calls = { "titleSearch.isNothing" },
    fn = function(state, ctx) return not Selectors:Call("titleSearch.isNothing", state, ctx) end,
})
Selectors:Register("titleSearch.nothingText", {
    reads = { "account.config.locale", "account.config.scheme" },
    calls = { "titleSearch.query" },
    fn = function(state, ctx)
        local typed = HDG.Format.Trim(Selectors:Call("titleSearch.query", state, ctx)):gsub("|", "||")   -- a typed | would open a colour code
        return _text("TS_NOTHING"):format(HDG.Theme:ColorCode("text.heading") .. typed .. "|r") .. "\n" .. _text("TS_NOTHING_HINT")
    end,
})

local HEIGHT = { heading = SIZE.HEADING_H, hit = SIZE.ROW_H, loading = SIZE.ROW_H }
-- As tall as its rows, from the kinds' own list up to MAX_H.
local function _listHeight(rows)
    local h = 0
    for _, ed in ipairs(rows) do h = h + HEIGHT[ed.kind] end
    return math.max(#SIZE.KINDS * SIZE.KIND_H + 2 * SIZE.KINDS_PAD, math.min(h, SIZE.MAX_H - SIZE.FOOT_H - 2 * SIZE.EDGE))
end
-- One row: the panel's edges, the lists and the keys under them, or the words for nothing found.
Selectors:Register("titleSearch.tracks", {
    memoized = true,
    calls = { "titleSearch.rows", "titleSearch.isNothing" },
    fn = function(state, ctx)
        if Selectors:Call("titleSearch.isNothing", state, ctx) then return { SIZE.NONE_H } end
        return { _listHeight(Selectors:Call("titleSearch.rows", state, ctx)) + SIZE.FOOT_H + 2 * SIZE.EDGE }
    end,
})

-- "Up, Down pick   Tab next group   Enter open   Esc close"; for a typo or a filter's word, what is shown instead
local KEYS = { "UPDOWN", "TAB", "ENTER", "ESC" }
Selectors:Register("titleSearch.keysText", {
    reads = { "account.config.locale", "account.config.scheme" },
    calls = { "titleSearch.corrected", "titleSearch.decorReading" },
    fn = function(state, ctx)
        local parts, reading = {}, Selectors:Call("titleSearch.decorReading", state, ctx).reading
        if HDG.SearchReader.IsSaid(reading) or Selectors:Call("titleSearch.corrected", state, ctx) then
            return _text("TS_SHOWING"):format(_accent() .. HDG.SearchReader.Said(reading) .. "|r")
        end
        for i, key in ipairs(KEYS) do parts[i] = _accent() .. _text("TS_KEY_" .. key) .. "|r " .. _text("TS_DOES_" .. key) end
        return table.concat(parts, "     ")
    end,
})

-- The one picked while it is still there, else the first hit; false for none.
Selectors:Register("titleSearch.picked", {
    memoized = true,
    reads = { "session.ui.titleSearch.pick" },
    calls = { "titleSearch.rows" },
    fn = function(state, ctx)
        local pick, first = state.session.ui.titleSearch.pick, false
        for _, ed in ipairs(Selectors:Call("titleSearch.rows", state, ctx)) do
            if ed.kind == "hit" then
                if ed.key == pick then return pick end
                first = first or ed.key
            end
        end
        return first
    end,
})

-- ===== The card under the ? ==================================================
-- A column is one text, a line to each thing it says (Constants.TITLE_SEARCH_HELP).

Selectors:Register("titleSearch.isHelpShown", {
    reads = { "session.ui.titleSearch.isHelpShown" },
    fn = function(state) return state.session.ui.titleSearch.isHelpShown end,
})

local function _registerColumn(name, lines)
    Selectors:Register("titleSearch." .. name, {
        reads = { "account.config.locale" },
        fn = function() return table.concat(lines(), "\n") end,
    })
end
local function _numbered(group, key)
    return function()
        local lines = {}
        for i = group.from, group.to do lines[#lines + 1] = HDG.Locale:Get(key .. i) end
        return lines
    end
end
-- The words run across, so a column has every `columns`-th of them.
local function _everyNth(group, column)
    return function()
        local lines, at = {}, 0
        for word in HDG.Locale:Get(group.words):gmatch("%S+") do
            if at % group.columns == column - 1 then lines[#lines + 1] = word end
            at = at + 1
        end
        return lines
    end
end
for _, group in ipairs(C.TITLE_SEARCH_HELP.EXAMPLES) do
    _registerColumn("try_" .. group.key, _numbered(group, "TS_TRY_"))
    _registerColumn("finds_" .. group.key, _numbered(group, "TS_FINDS_"))
end
for _, group in ipairs(C.TITLE_SEARCH_HELP.WORDS) do
    for column = 1, group.columns do _registerColumn(group.key .. "_" .. column, _everyNth(group, column)) end
end
