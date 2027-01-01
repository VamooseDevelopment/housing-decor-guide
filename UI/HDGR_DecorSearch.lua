-- HDG.DecorSearch -- what a decor search box matches
-- ============================================================================
-- Descriptive search (2026-11). A decor matches when EVERY word of the query is
-- found in at least one of:
--
--   its name           the word anywhere in the name -- what the box always did,
--                      so nothing the name search found is lost
--   its Blizzard tags  a whole word of the game's own tags, in the client's
--                      language ("chair chairs", "Violet / Purple", "Stormwind")
--   the player's tags  a whole word of a tag they put on it (My Tags)
--   its holiday or     a whole word of "Available to purchase just before Hallow's
--   building           End" / "Needs garrison building: Enchanter's Study"
--   its vendors        the start of a word in a vendor's name or zone ("rae" finds Rae'ana,
--                      "silverm" what is sold in Silvermoon City)
--   its profession     a whole word of the profession that crafts it
--   its facets         a whole word of its FacetDB values on every packed axis:
--                      "dark-red" answers dark and red, "silk-velvet" answers
--                      velvet, "wall-mounted" answers wall
--   its vision words   HDGR_DecorSearchDB: the free-text tags of the vision pass
--                      ("high back", "iron banded")
--
-- Names and places match as you type; everything else matches whole words, so "bed" is not
-- every piece that suits a bedroom and "table" is not everything that sits on a
-- tabletop. A plural also asks for its singular ("lamps" finds lamp), and an apostrophe
-- never matters ("zulaman" finds Zul'Aman; HDG.SearchText).
--
-- A word is also looked for as the words that mean the same ("fancy": ornate, elegant), but
-- whole, in the name too. Filler ("for", "my") and the words of a filter ("uncollected") count
-- as typed while some decor's NAME says the whole search ("heart of the"); else the filler is
-- dropped and the filter is the Decor filters' own (UI/HDGR_SearchReader.lua). "Not" leaves out decor that
-- says the word after it, whole: "rug not red" keeps a tattered rug.
--
-- When no decor fits every word, the search is for as many of them as some decor does fit, and
-- the reading's `missing` names the rest. The filters and the nots always hold, and one
-- word at least is kept: nonsense finds nothing.
--
-- Build(query, known) -> fn(row) -> boolean, and the reading it stands for (HDG.SearchReader),
-- over the catalog observer's rows. `known` is what decor.filterKnown gives DecorFilters. A selector
-- that calls it declares the query, that selector and the catalog's tick.

HDG = HDG or {}
HDG.DecorSearch = HDG.DecorSearch or {}
local DS = HDG.DecorSearch

local byte = string.byte

-- Facet values that say "nothing here": never an answer to a search.
local EMPTY_VALUES = { ["none"] = true, ["plain-none"] = true, ["generic"] = true, ["misc"] = true }
DS.EMPTY_VALUES = EMPTY_VALUES   -- the filter menus leave the same values out (Core/HDGR_DecorFilters.lua)

DS.Words = HDG.SearchText.Fold
local ST = HDG.SearchText
local _hay = ST.Hay

-- A tag's words: a Blizzard tag's by tagID (its name never changes in a session), a
-- tag of the player's by its own text. Normalised once, the first time a search
-- meets it.
local _tagWords = {}
local function _tagWordsOf(key, displayName)
    local words = _tagWords[key]
    if not words then
        words = _hay(displayName)
        _tagWords[key] = words
    end
    return words
end

-- [axis][vocabIndex] = the value's words, or false for a value that says
-- nothing. FacetDB's vocabulary is static: built on the first search.
local _vocabWords
local function _facetVocabWords()
    if not _vocabWords then
        _vocabWords = {}
        for axis, values in pairs(HDG.StaticData.Facets:GetVocab()) do
            local byIndex = {}
            for index, value in pairs(values) do
                byIndex[index] = not EMPTY_VALUES[value] and _hay(value)
            end
            _vocabWords[axis] = byIndex
        end
    end
    return _vocabWords
end

-- Does `words` hold the plan's word, or its singular?
local function _holds(words, plan)
    return words:find(plan.whole, 1, true) ~= nil
        or (plan.singularWhole ~= nil and words:find(plan.singularWhole, 1, true) ~= nil)   -- exception(nullable): only a plural has a singular
end

-- [slot] = { [vocabIndex] = true } for every packed-axis value holding the word.
-- Empty for most words: a name fragment or a typo names no facet.
local function _facetHits(plan)
    local vocabWords, hits = _facetVocabWords(), {}
    for slot, axis in ipairs(HDG.StaticData.Facets:GetAxes()) do
        local indexes = {}
        for index, words in pairs(vocabWords[axis]) do
            if words and _holds(words, plan) then indexes[index] = true end   -- exception(nullable): false marks a value that says nothing
        end
        if next(indexes) then hits[slot] = indexes end
    end
    return hits
end

-- One query word, resolved once per query: the forms each source is asked for.
local function _plan(word)
    local plan = { word = word, whole = " " .. word .. " ", start = " " .. word, singular = ST.Singular(word) }
    if plan.singular then plan.singularWhole = " " .. plan.singular .. " " end   -- exception(nullable): only a plural has one
    plan.facetHits = _facetHits(plan)
    return plan
end

-- A typed word with an apostrophe ("sin'dorei") is asked for joined, or as its two halves:
-- the vision words and the facets keep only those.
local function _planTyped(typed)
    local word = typed:gsub("'", "")
    local plan = _plan(word)
    plan.same = {}
    for i, same in ipairs(HDG.SearchReader.Same(word)) do plan.same[i] = _plan(same) end
    if typed:find("'", 1, true) then
        plan.halves = {}
        for half in typed:gmatch("[^']+") do plan.halves[#plan.halves + 1] = _plan(half) end
    end
    return plan
end

local function _plans(typed)
    local plans = {}
    for i, word in ipairs(typed) do plans[i] = _planTyped(word) end
    return plans
end

local function _inName(lowerName, plan)
    return lowerName:find(plan.word, 1, true) ~= nil
        or (plan.singular ~= nil and lowerName:find(plan.singular, 1, true) ~= nil)   -- exception(nullable): only a plural has a singular
end

local function _inTags(tags, plan)
    for tagID, displayName in pairs(tags) do
        if _holds(_tagWordsOf(tagID, displayName), plan) then return true end
    end
    return false
end

-- The start of a word: a vendor's name or zone is typed, as a decor's name is, but "bed" is not
-- every piece sold by someone with "bed" in the middle of a name.
local function _inVendors(vendors, plan)
    for _, v in ipairs(vendors) do
        if _tagWordsOf(v.name, v.name):find(plan.start, 1, true) or _tagWordsOf(v.zone, v.zone):find(plan.start, 1, true) then return true end
    end
    return false
end

local function _inMyTags(tags, plan)
    for tag in pairs(tags) do
        if _holds(_tagWordsOf(tag, tag), plan) then return true end
    end
    return false
end

-- A record's bytes: byte k is where axis k's tags start, byte k+1 where they
-- end (exclusive), each tag its vocab index (Facets:GetAxes).
local function _inFacets(rec, hits)
    for slot, indexes in pairs(hits) do
        local first, stop = byte(rec, slot, slot + 1)
        for p = first, stop - 1 do
            if indexes[byte(rec, p)] then return true end
        end
    end
    return false
end

local function _nameHasWhole(lowerName, word) return lowerName:find("%f[%w]" .. word .. "%f[%W]") ~= nil end

-- What is said of a decor in whole words: its tags, its profession, what it looks like.
local function _isSaid(row, plan, src)
    local tags = row.dataTagsByID
    if tags and _inTags(tags, plan) then return true end   -- exception(boundary): Blizzard struct field optional
    local condition = HDG.DecorFormat:Condition(row)
    if condition and _holds(_tagWordsOf(condition, condition), plan) then return true end   -- exception(nullable): holiday stock and garrison vendors only
    local recipe = row.recipe
    if recipe and _holds(_tagWordsOf(recipe.profession, recipe.profession), plan) then return true end   -- exception(nullable): most decor is not crafted
    local mine = src.myTags[row.itemID]
    if mine and _inMyTags(mine, plan) then return true end   -- exception(nullable): most decor carries no tag of the player's
    local rec = src.facets[row.itemID]
    if rec and _inFacets(rec, plan.facetHits) then return true end   -- exception(nullable): FacetDB tags most catalog items, not all
    local words = src.visionWords[row.itemID]
    return words ~= nil and _holds(words, plan)   -- exception(nullable): only decor with a vision row has words
end

local function _rowHasWord(row, lowerName, plan, src)
    return _inName(lowerName, plan) or _inVendors(row.vendors, plan) or _isSaid(row, plan, src)
end

-- The word of plan.same that the row holds; nil for none.
local function _sameIn(row, lowerName, plan, src)
    for _, same in ipairs(plan.same) do
        if _nameHasWhole(lowerName, same.word) or _isSaid(row, same, src) then return same.word end
    end
    return nil
end

local function _inZones(vendors, plan)
    for _, v in ipairs(vendors) do
        if _holds(_tagWordsOf(v.zone, v.zone), plan) then return true end
    end
    return false
end
-- For a word to leave out: as a whole word, and not in who sells it ("not red" is no quarrel
-- with Captain Red).
local function _rowSaysWord(row, _lowerName, plan, src)
    return _holds(ST.Hay(row.name), plan) or _inZones(row.vendors, plan) or _isSaid(row, plan, src)
end

-- `has`: _rowHasWord, or _rowSaysWord for a word to leave out.
local function _rowAnswers(row, lowerName, plan, src, has)
    if has(row, lowerName, plan, src) or _sameIn(row, lowerName, plan, src) then return true end
    if not plan.halves then return false end   -- exception(optional): only a word typed with an apostrophe
    for _, half in ipairs(plan.halves) do
        if not has(row, lowerName, half, src) then return false end
    end
    return true
end

local function _matchAll() return true end

local function _sources(known)
    return { myTags = known.myTags, facets = HDG.StaticData.Facets:GetAll(), visionWords = HDG.StaticData.SearchWords:GetAll() }
end

-- fn(row): every word of `typed`.
local function _matcher(typed, src)
    local plans = _plans(typed)
    table.sort(plans, function(a, b) return #a.same < #b.same end)   -- a word with others beside it costs the most
    return function(row)
        local lowerName = ST.Loose(row.name)
        for i = 1, #plans do
            if not _rowAnswers(row, lowerName, plans[i], src, _rowHasWord) then return false end
        end
        return true
    end
end

local function _isAnswered(matches)
    for _, row in pairs(HDG.HousingCatalogObserver.byItemID) do
        if matches(row) then return true end
    end
    return false
end

-- fn(row): a name that says the search itself, "heart of the", the last word as far as it is typed.
local function _inNames(query)
    local phrase = " " .. table.concat(ST.Words(query), " ")
    return function(row) return ST.Hay(row.name):find(phrase, 1, true) ~= nil end
end

-- ===== A reading, as tests of a row ==========================================
-- A test is fn(row, lowerName).

-- A filter's word: what the filter lists, and decor that says the word itself ("achievement"
-- is also what a trophy looks like). To leave out, what the filter lists alone.
local function _filterTest(unit, isNot, src, known)
    local pass, plan = HDG.DecorFilters.Units({ [unit.tick] = true }, known)[1].pass, _plan(unit.phrase)
    if isNot then return pass end
    return function(row, lowerName)
        return pass(row) or _isSaid(row, plan, src) or _nameHasWhole(lowerName, plan.singular or plan.word)   -- exception(nullable): only a plural has a singular
    end
end
local function _wordTest(unit, isNot, src)
    local plan, has = _planTyped(unit.word), isNot and _rowSaysWord or _rowHasWord
    return function(row, lowerName) return _rowAnswers(row, lowerName, plan, src, has) end, #plan.same
end

-- { test, group, cost }: any one of the group's units.
local function _groupTest(group, src, known)
    local tests, cost = {}, #group.any
    for i, unit in ipairs(group.any) do
        local same = 0
        if unit.tick then tests[i] = _filterTest(unit, group.isNot, src, known)   -- exception(optional): a unit is a word or a filter
        else tests[i], same = _wordTest(unit, group.isNot, src) end
        cost = cost + same
    end
    local function any(row, lowerName)
        for i = 1, #tests do
            if tests[i](row, lowerName) then return true end
        end
        return false
    end
    return { test = #tests == 1 and tests[1] or any, group = group, cost = cost }
end

local function _isFilter(group)
    for _, unit in ipairs(group.any) do
        if not unit.tick then return false end
    end
    return true
end

-- { words, filters, nots }: lists of _groupTest, the words in the order typed.
local function _testsOf(reading, src, known)
    local out = { words = {}, filters = {}, nots = {} }
    for _, group in ipairs(reading.groups) do
        local list = group.isNot and out.nots or _isFilter(group) and out.filters or out.words
        list[#list + 1] = _groupTest(group, src, known)
    end
    return out
end

local function _isKept(tests, row, lowerName)
    for i = 1, #tests.filters do
        if not tests.filters[i].test(row, lowerName) then return false end
    end
    for i = 1, #tests.nots do
        if tests.nots[i].test(row, lowerName) then return false end
    end
    return true
end
local function _everyTest(tests, words)
    words = { unpack(words) }
    table.sort(words, function(a, b) return a.cost < b.cost end)
    return function(row)
        local lowerName = ST.Loose(row.name)
        for i = 1, #words do
            if not words[i].test(row, lowerName) then return false end
        end
        return _isKept(tests, row, lowerName)
    end
end

-- ===== The closest ===========================================================

-- How many decor fit each set of the words: { [mask] = n }, bit i - 1 for words[i].
local function _countByFit(tests)
    local counts = {}
    for _, row in pairs(HDG.HousingCatalogObserver.byItemID) do
        local lowerName, mask = ST.Loose(row.name), 0
        if _isKept(tests, row, lowerName) then
            for i, word in ipairs(tests.words) do
                if word.test(row, lowerName) then mask = mask + 2 ^ (i - 1) end
            end
            counts[mask] = (counts[mask] or 0) + 1   -- exception(nullable): the first to fit these
        end
    end
    return counts
end

local function _bitCount(mask)
    local n = 0
    while mask > 0 do n, mask = n + mask % 2, math.floor(mask / 2) end
    return n
end
-- The most words; of sets as large, one with the last word, where English puts the thing itself
-- ("spooky halloween tree"); then the one on the most decor, and the later words of two alike.
local function _isBetterFit(a, b)
    if a.bits ~= b.bits then return a.bits > b.bits end
    if a.hasLast ~= b.hasLast then return a.hasLast end
    if a.n ~= b.n then return a.n > b.n end
    return a.mask > b.mask
end
local function _bestFit(counts, last)
    local best = { mask = 0, bits = 0, hasLast = false, n = 0 }
    for mask, n in pairs(counts) do
        local fit = { mask = mask, bits = _bitCount(mask), hasLast = mask >= last, n = n }
        if mask > 0 and _isBetterFit(fit, best) then best = fit end
    end
    return best.mask
end

-- The words that fit, and what the reading is without the others; nil when none do.
local function _closest(tests, reading)
    local best = _bestFit(_countByFit(tests), 2 ^ (#tests.words - 1))
    if best == 0 then return nil end
    local words, isMissing, out = {}, {}, { groups = {}, missing = {} }
    for i, word in ipairs(tests.words) do
        if math.floor(best / 2 ^ (i - 1)) % 2 == 1 then words[#words + 1] = word
        else
            isMissing[word.group] = true
            out.missing[#out.missing + 1] = word.group
        end
    end
    for _, group in ipairs(reading.groups) do
        if not isMissing[group] then out.groups[#out.groups + 1] = group end
    end
    return _everyTest(tests, words), out
end

-- fn(row) -> true when the row answers `query`, and the reading it was found by.
-- An empty query matches everything, through one shared function.
function DS.Build(query, known)
    local typed = ST.Typed(query)
    local asTyped = HDG.SearchReader.AsTyped(typed)
    if #typed == 0 then return _matchAll, asTyped end
    local src, read = _sources(known), HDG.SearchReader.Read(typed)
    if #read.groups == 0 then return _matcher(typed, src), asTyped end   -- filler alone
    local tests = _testsOf(read, src, known)
    if read.hasSpecial and not (#tests.words == 0 and #tests.nots == 0) then
        local matches = _inNames(query)
        if _isAnswered(matches) then return matches, asTyped end
    end
    local matches = _everyTest(tests, tests.words)
    if #tests.words < 2 or _isAnswered(matches) then return matches, read end
    local closest, reading = _closest(tests, read)
    if not closest then return matches, read end   -- exception(nullable): none of the words fits any decor
    return closest, reading
end

-- Does any decor answer this one word?
function DS.Finds(typed, known) return _isAnswered(_matcher({ typed }, _sources(known))) end

-- The word a row answers `typed` with: itself, or the one that means the same. Nil when it does not.
function DS.SaidAs(row, typed, known)
    local plan, lowerName, src = _planTyped(typed), ST.Loose(row.name), _sources(known)
    if _rowHasWord(row, lowerName, plan, src) then return typed end
    return _sameIn(row, lowerName, plan, src) or (_rowAnswers(row, lowerName, plan, src, _rowHasWord) and typed or nil)   -- exception(nullable): answered by its halves, or not at all
end
