-- HDG.TitleSearch -- how well a record answers the title bar's search
-- ============================================================================
-- Pure: words in, numbers and text out. What there is to find, and what each row says of
-- itself, is UI/HDGR_Selectors_TitleSearch.lua's; the words are split by HDG.SearchText.
--
--   Ask(query)            { words, whole }, or nil under MIN_LETTERS
--   AskOf(query)          the same, however short
--   NameFit(name, ask)    STARTS   the name starts with what was typed
--                         WORDS    every word starts a word of the name
--                         INSIDE   every word is somewhere in it
--                         0        it does not say them all
--   ChoiceFit(name, lists)  the same for a word of each list: { { "red", "blue" }, { "rug" } }
--   HasVia(name, via, ask)  the rest of the words start a word of `via` (who sells it, where)
--   Names(text, word)     does a word of the text start with it?
--   Lit(text, words, code)  the text with the letters that matched in `code`'s colour
--   Order(kinds)          the kinds with a name that fits first, the empty ones last

HDG = HDG or {}
HDG.TitleSearch = HDG.TitleSearch or {}
local TS = HDG.TitleSearch
local ST = HDG.SearchText
local C  = HDG.Constants.TITLE_SEARCH

TS.STARTS, TS.WORDS, TS.INSIDE, TS.VIA = 4, 3, 2, 1

function TS.AskOf(query)
    local words = ST.Words(query)
    return { words = words, whole = table.concat(words, " ") }
end
function TS.Ask(query)
    local ask = TS.AskOf(query)
    if #ask.whole < C.MIN_LETTERS then return nil end
    return ask
end

local function _startsWord(hay, word) return hay:find(" " .. word, 1, true) ~= nil end

function TS.Names(text, word) return _startsWord(ST.Hay(text), word) end

local function _every(hay, words, test)
    for i = 1, #words do
        if not test(hay, words[i]) then return false end
    end
    return true
end
local function _isInside(hay, word) return hay:find(word, 1, true) ~= nil end

function TS.NameFit(name, ask)
    if #ask.words == 0 then return 0 end   -- "uncollected" or "not red" alone: no name says it
    local hay = ST.Hay(name)
    if not _every(hay, ask.words, _isInside) then return 0 end
    if hay:find(" " .. ask.whole, 1, true) == 1 or hay:find("| " .. ask.whole, 1, true) then return TS.STARTS end
    return _every(hay, ask.words, _startsWord) and TS.WORDS or TS.INSIDE
end

local function _firstInside(hay, words)
    for _, word in ipairs(words) do
        if _isInside(hay, word) then return word end
    end
    return nil
end
function TS.ChoiceFit(name, lists)
    local hay, chosen = ST.Hay(name), {}
    for i, words in ipairs(lists) do
        chosen[i] = _firstInside(hay, words)
        if not chosen[i] then return 0 end   -- exception(nullable): the name says none of them
    end
    return TS.NameFit(name, TS.AskOf(table.concat(chosen, " ")))
end

function TS.HasVia(name, via, ask)
    local own, other = ST.Hay(name), ST.Hay(via)
    for _, word in ipairs(ask.words) do
        if not own:find(word, 1, true) and not _startsWord(other, word) then return false end
    end
    return true
end

-- ===== The matched letters ===================================================

-- Where the word stands in the text: at the start of a word of it when it can.
local function _span(text, word)
    local pattern = ST.Pattern(word)
    local from, to = text:find("^" .. pattern)
    if from then return from, to end
    from, to = text:find("[%s%p]" .. pattern)
    if from then return from + 1, to end
    return text:find(pattern)
end

local function _byStart(a, b) return a[1] < b[1] end
local function _spans(text, words)
    local out = {}
    for _, word in ipairs(words) do
        local from, to = _span(text, word)
        if from then out[#out + 1] = { from, to } end   -- exception(nullable): the word matched something else of the record's
    end
    table.sort(out, _byStart)
    return out
end

function TS.Lit(text, words, code)
    local parts, at = {}, 1
    for _, span in ipairs(_spans(text, words)) do
        local from = math.max(span[1], at)   -- two words can share letters
        if span[2] >= from then
            parts[#parts + 1] = text:sub(at, from - 1) .. code .. text:sub(from, span[2]) .. "|r"
            at = span[2] + 1
        end
    end
    return table.concat(parts) .. text:sub(at)
end

-- ===== The order =============================================================

-- A name's place in the alphabet: "\"The Harbor\"" files under T.
function TS.SortName(name) return (name:lower():gsub("^[%s%p]+", "")) end

function TS.ByFit(a, b)
    if a.fit ~= b.fit then return a.fit > b.fit end
    if a.sort ~= b.sort then return a.sort < b.sort end
    return a.key < b.key
end

local function _rank(kind)
    if kind.isLoading then return 1 end
    if kind.count == 0 then return 0 end
    if kind.best == TS.STARTS then return 4 end
    return kind.best > TS.VIA and 3 or 2
end
-- `kinds` in its own order where two rank alike.
function TS.Order(kinds)
    for i, kind in ipairs(kinds) do kind.at, kind.rank = i, _rank(kind) end
    table.sort(kinds, function(a, b)
        if a.rank ~= b.rank then return a.rank > b.rank end
        return a.at < b.at
    end)
    return kinds
end
