-- HDG.SearchReader -- what a decor search means, in the player's own words
-- ============================================================================
-- "a cosy lamp for my kitchen, uncollected" asks for cosy, lamp, kitchen and the Uncollected
-- filter; "rug not red" for rugs without red; "chiar" is chair. The lists are data/HDGR_SearchLexicon.lua's. UI/HDGR_DecorSearch.lua
-- finds the decor.
--
--   Same(word)            words that mean it too ({} for most)
--   Read(typed)           the reading: { groups, missing, hasSpecial }, the filler gone. A decor has to
--                         fit every group: { any = { unit, ... }, isNot }. A unit is { word } or a
--                         filter's { phrase, tick }; any one of a group's does ("red or blue"), and
--                         none of an isNot group's may ("not red"). `missing`: the groups no decor
--                         fits beside the others (HDG.DecorSearch)
--   AsTyped(typed)        the reading of every word as it stands
--   Words(reading)        { { word, ... }, ... }: the words decor is found by, a list for each group
--   IsSaid(reading)       does it differ from looking for each word typed?
--   Said(reading)         the reading in words: "Uncollected red or blue rug, not velvet"
--   NewVocab()            every word decor is found by, gathered on the first word that needs it
--   Corrected(query, vocab, isFound)
--                         the query with each typo put right, or nil when there is none. A word
--                         is a typo when nothing decor is found by holds it, it is no other
--                         English word, `isFound(word)` is false, and a word with the same
--                         first letter is an edit or two away.
--
-- Typos are looked for in words of plain letters a to z: in other scripts an edit is not a byte.

HDG = HDG or {}
HDG.SearchReader = HDG.SearchReader or {}
local SR = HDG.SearchReader
local ST = HDG.SearchText
local LIMIT = HDG.Constants.SEARCH_TYPO

local function _lexicon() return HDG.StaticData.SearchWords:GetLexicon() end
local function _joined(typed) return (typed:gsub("'", "")) end

function SR.Same(word)
    local out = {}
    local list = ("\n" .. _lexicon().same):match("\n" .. word .. "=([^\n]*)")
    for same in (list or ""):gmatch("[^,]+") do out[#out + 1] = same end   -- exception(nullable): most words mean only themselves
    return out
end

-- ===== Words that are not looked for ==========================================

local function _isOne(list, word) return _lexicon()[list]:find("%f[%l]" .. word .. "%f[%L]") ~= nil end

-- The filter whose phrase starts at words[i], and how many words that is.
local function _filterAt(words, i)
    for _, filter in ipairs(_lexicon().filters) do
        local n, fits = 0, true
        for w in filter[1]:gmatch("%S+") do
            fits = fits and words[i + n] == w
            n = n + 1
        end
        if fits then return filter, n end
    end
    return nil, 1
end

-- ===== The reading ===========================================================

-- "or" puts the next unit in the last one's group; "and" does too after a "not", so "without
-- candles and skulls" leaves out both.
local function _addUnit(out, unit, join)
    local last = out.groups[#out.groups]
    if last and (join.isOr or (join.isAnd and last.isNot)) and not join.isNot then last.any[#last.any + 1] = unit
    else out.groups[#out.groups + 1] = { any = { unit }, isNot = join.isNot } end
end
local function _joinOf(word, join)
    if _isOne("nots", word) then return { isNot = true } end
    if _isOne("ors", word) then return { isNot = join.isNot, isOr = true } end
    if word == "and" then return { isNot = join.isNot, isAnd = true } end
    return _isOne("filler", word) and join or nil
end

function SR.Read(typed)
    local joined, out, i, join = {}, { groups = {}, missing = {}, hasSpecial = false }, 1, {}
    for k, word in ipairs(typed) do joined[k] = _joined(word) end
    while i <= #typed do
        local filter, n = _filterAt(joined, i)
        local nextJoin = not filter and _joinOf(joined[i], join)
        if not nextJoin then _addUnit(out, filter and { phrase = filter[1], tick = filter[2] } or { word = typed[i] }, join) end
        out.hasSpecial = out.hasSpecial or filter ~= nil or nextJoin ~= nil
        join, i = nextJoin or {}, i + n
    end
    return out
end

function SR.AsTyped(typed)
    local out = { groups = {}, missing = {}, hasSpecial = false }
    for i, word in ipairs(typed) do out.groups[i] = { any = { { word = word } } } end
    return out
end

function SR.Words(reading)
    local out = {}
    for _, group in ipairs(reading.groups) do
        local words = {}
        for _, unit in ipairs(group.any) do words[#words + 1] = unit.word end   -- exception(optional): a filter's unit has no word
        if #words > 0 and not group.isNot then out[#out + 1] = words end
    end
    return out
end

function SR.IsSaid(reading)
    for _, group in ipairs(reading.groups) do
        if group.isNot or #group.any > 1 or group.any[1].tick then return true end
    end
    return #reading.missing > 0
end

local function _text(key) return HDG.Locale:Get(key) end
local function _saidGroup(group)
    local out = {}
    for i, unit in ipairs(group.any) do
        out[i] = unit.word or HDG.DecorFilters.ValueLabel(HDG.DecorFilters.Split(unit.tick))   -- exception(optional): a unit is a word or a filter
    end
    return table.concat(out, " " .. _text("SEARCH_OR") .. " ")
end
-- The filters first, then the words, then what is left out.
function SR.Said(reading)
    local filters, words, nots = {}, {}, {}
    for _, group in ipairs(reading.groups) do
        local out = group.isNot and nots or group.any[1].tick and filters or words
        out[#out + 1] = _saidGroup(group)
    end
    for _, word in ipairs(words) do filters[#filters + 1] = word end
    local said = { filters[1] and table.concat(filters, " ") }   -- exception(nullable): "not red" asks for nothing but that
    for _, word in ipairs(nots) do said[#said + 1] = _text("SEARCH_NOT"):format(word) end
    local all = table.concat(said, ", ")
    if #reading.missing == 0 then return all end
    local missing = {}
    for i, group in ipairs(reading.missing) do missing[i] = _saidGroup(group) end
    return _text("SEARCH_NONE_WITH"):format(all, table.concat(missing, ", "))
end

-- ===== The words decor is found by ===========================================

-- [text] = on how many decor: a tag or a vendor is split into words once, not for every piece.
local function _add(texts, text) texts[text] = (texts[text] or 0) + 1 end
local function _addRow(texts, row, visionWords)
    _add(texts, row.name)
    for _, tag in pairs(row.dataTagsByID or {}) do _add(texts, tag) end   -- exception(boundary): Blizzard struct field optional
    for _, v in ipairs(row.vendors) do
        _add(texts, v.name)
        _add(texts, v.zone)
    end
    _add(texts, HDG.DecorFormat:Condition(row) or "")   -- exception(nullable): holiday stock and garrison vendors only
    _add(texts, row.recipe and row.recipe.profession or "")   -- exception(nullable): most decor is not crafted
    _add(texts, visionWords[row.itemID] or "")   -- exception(nullable): only decor with a vision row has words
end
local function _addStatic(texts)
    for _, values in pairs(HDG.StaticData.Facets:GetVocab()) do
        for _, value in pairs(values) do _add(texts, value) end
    end
    for word in ("\n" .. _lexicon().same):gmatch("\n(%w+)=") do _add(texts, word) end
    for _, filter in ipairs(_lexicon().filters) do _add(texts, filter[1]) end
    for _, list in ipairs({ "filler", "nots", "ors" }) do _add(texts, _lexicon()[list]) end
end

-- "\nword\nword\n", the word on the most decor first: one string of 40 KB, not a table of 5,000.
local function _gather()
    local texts, count, words, visionWords = {}, {}, {}, HDG.StaticData.SearchWords:GetAll()
    HDG.HousingCatalogObserver:IterateRows(function(_, row) _addRow(texts, row, visionWords) end)
    _addStatic(texts)
    for text, n in pairs(texts) do
        for word in ST.Hay(text):gmatch("[^%s|]+") do count[word] = (count[word] or 0) + n end
    end
    for word in pairs(count) do words[#words + 1] = word end
    table.sort(words, function(a, b)
        if count[a] ~= count[b] then return count[a] > count[b] end
        return a < b
    end)
    return "\n" .. table.concat(words, "\n") .. "\n"
end

function SR.NewVocab() return { text = nil } end
local function _textOf(vocab)
    vocab.text = vocab.text or _gather()   -- exception(nullable): nothing has asked yet
    return vocab.text
end

-- ===== Typos =================================================================

local _before, _last, _now = {}, {}, {}
-- Edits between two words: a letter more, a letter less, another letter, or two swapped.
local function _edits(a, b)
    for j = 0, #b do _last[j] = j end
    for i = 1, #a do
        _now[0] = i
        for j = 1, #b do
            local same = a:byte(i) == b:byte(j)
            local n = math.min(_last[j] + 1, _now[j - 1] + 1, _last[j - 1] + (same and 0 or 1))
            if i > 1 and j > 1 and a:byte(i) == b:byte(j - 1) and a:byte(i - 1) == b:byte(j) then n = math.min(n, _before[j - 2] + 1) end
            _now[j] = n
        end
        _before, _last, _now = _last, _now, _before
    end
    return _last[#b]
end

-- The nearest word with the same first letter; of two as near, the one on more decor.
local function _nearest(word, text)
    local allowed = #word >= LIMIT.LONG and 2 or 1
    local best, least = nil, allowed + 1
    for known in text:gmatch("\n(" .. word:sub(1, 1) .. "%l+)%f[\n]") do
        if #known >= LIMIT.MIN and math.abs(#known - #word) < least then
            local edits = _edits(word, known)
            if edits < least then best, least = known, edits end
        end
    end
    return best
end

local function _rightFor(typed, vocab, isFound)
    local word = _joined(typed)
    if #word < LIMIT.MIN or not word:find("^%l+$") or _isOne("real", word) or isFound(typed) then return nil end
    local text, one = _textOf(vocab), ST.Singular(word)
    if text:find(word, 1, true) or (one and text:find(one, 1, true)) then return nil end   -- exception(nullable): only a plural has a singular
    return _nearest(word, text)
end

function SR.Corrected(query, vocab, isFound)
    local out, isChanged = {}, false
    for _, typed in ipairs(ST.Typed(query)) do
        local right = _rightFor(typed, vocab, isFound)
        isChanged = isChanged or right ~= nil
        out[#out + 1] = right or typed   -- exception(nullable): no typo
    end
    return isChanged and table.concat(out, " ") or nil
end
