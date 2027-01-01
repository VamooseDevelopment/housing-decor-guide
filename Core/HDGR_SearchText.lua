-- HDG.SearchText -- how a search box's words are looked for in a text
-- ============================================================================
-- One rule for the title bar's search and the screens it opens: a text answers when it holds
-- EVERY word of the search, in any order, and an apostrophe never matters ("zulaman",
-- "zul aman" and "zul'aman" all find Zul'Aman).
--
--   Words(query)       the search as a list of words, lowercase, apostrophes gone
--   Typed(query)       the same list, each word with its apostrophes
--   Singular(word)     the word less its plural ending; nil for a word without one
--   Loose(text)        a text as Says reads it: a word is found anywhere in it
--   Says(loose, words) does it hold them all? No words = yes.
--   Missing(loose, words)  the first it lacks
--   Pattern(word)      the word as a Lua pattern, to find where it stands in a text
--   Fold(text)         " word word ": a whole word is one plain find of " word "
--   Hay(text)          Fold, and the joined form of a text with an apostrophe
--
-- Bytes above 127 are neither punctuation nor spaces, so a UTF-8 name keeps its letters.

HDG = HDG or {}
HDG.SearchText = HDG.SearchText or {}
local ST = HDG.SearchText

function ST.Words(query)
    local words = {}
    for word in query:lower():gsub("'", ""):gmatch("[^%s%p]+") do words[#words + 1] = word end
    return words
end

function ST.Typed(query)
    local words = {}
    for typed in query:lower():gsub("[^%s%P']", " "):gmatch("%S+") do
        if typed:find("[^']") then words[#words + 1] = typed end
    end
    return words
end

-- "boxes", "torches" and "dresses" lose two letters, "berries" three; "axes" and "houses" one.
local ES = { "ches$", "shes$", "sses$", "oxes$" }
function ST.Singular(word)
    if #word <= 3 or word:sub(-1) ~= "s" or word:sub(-2) == "ss" then return nil end
    for _, ending in ipairs(ES) do
        if word:find(ending) then return word:sub(1, -3) end
    end
    if #word > 5 and word:sub(-3) == "ies" then return word:sub(1, -4) .. "y" end
    return word:sub(1, -2)
end

function ST.Loose(text)
    local low = text:lower()
    if not low:find("'", 1, true) then return low end
    return low .. "\n" .. (low:gsub("'", ""))
end

function ST.Says(loose, words)
    for i = 1, #words do
        if not loose:find(words[i], 1, true) then return false end
    end
    return true
end

-- The first word the text does not hold, as a list of one; nil when it holds them all.
function ST.Missing(loose, words)
    for i = 1, #words do
        if not loose:find(words[i], 1, true) then return { words[i] } end
    end
    return nil
end

-- A word as a Lua pattern: either case, and an apostrophe allowed after any letter.
local function _letter(c)
    if not c:find("%a") then return c:find("%w") and c .. "'?" or "%" .. c .. "'?" end
    return "[" .. c .. c:upper() .. "]'?"
end
function ST.Pattern(word) return (word:gsub(".", _letter):sub(1, -3)) end

function ST.Fold(text)
    return " " .. ((text:lower():gsub("[%s%p]+", " ")):match("^ ?(.-) ?$")) .. " "
end

function ST.Hay(text)
    if not text:find("'", 1, true) then return ST.Fold(text) end
    return ST.Fold(text) .. "|" .. ST.Fold((text:gsub("'", "")))
end
