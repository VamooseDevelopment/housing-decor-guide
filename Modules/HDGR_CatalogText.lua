-- HDG.CatalogText
-- ============================================================================
-- The catalog's source text, on a client that is not English, back to the English
-- HDG's parser and shipped data are keyed on. Blizzard translates all of it: the
-- label ("Vendor:"), the vendor's name, the zone, the faction. HDG read only the
-- English labels, so every other language had a vendor for 96 of 2,484 decor and a
-- price for 62 (2026-12-27).
--
-- Locale/HDGR_CatalogText_<locale>.lua is Blizzard's own pairing, for the client's
-- language only; no file sets it on an English client, and Line answers with the
-- line it was given. A name newer than the file stays as the client writes it: the
-- vendor still lists with its price, with no map point.

HDG = HDG or {}
HDG.CatalogText = HDG.CatalogText or {}
local T = HDG.CatalogText

-- The labels whose value is a name HDG's data knows in English. A zone is not here:
-- only a vendor's zone is HDG's to match (T:Zone); a drop's is the player's to read.
local NAMES_OF = {
    Vendor = "vendors", Vendors = "vendors", ["Vendor/Zone"] = "vendors",
    Faction = "factions", Renown = "factions", ["Game Mode"] = "modes",
}
local WIDE_COLON = "\239\188\154"   -- Chinese
local NO_BREAK = "\194\160"
-- What stands between thousands: German and Italian a point, French, Spanish and
-- Russian a space, plain or no-break (two widths).
local THOUSANDS = { "%.", " ", NO_BREAK, "\226\128\175" }

local function _names()
    return HDGR_CatalogText   -- exception(optional): only a client whose language has a file has one
end

-- French sets a no-break space on both sides of its colon, which %s does not match.
local function _trimmed(s)
    s = s:match("^%s*(.-)%s*$")
    if s:sub(1, 2) == NO_BREAK then return _trimmed(s:sub(3)) end
    if s:sub(-2) == NO_BREAK then return _trimmed(s:sub(1, -3)) end
    return s
end

-- "2.500|Hcurrency..." -> "2500|Hcurrency...": the parser reads an amount as digits
-- and commas right before its link, so the point made 2,500 cost 500. Twice, for "1 000 000".
local function _plainDigits(s)
    for _, sep in ipairs(THOUSANDS) do
        for _ = 1, 2 do s = s:gsub("(%d)" .. sep .. "(%d%d%d)", "%1%2") end
    end
    s = s:gsub(NO_BREAK, " "):gsub("(%d) +|", "%1|")
    return (s:gsub("(|[ht])(%d)", "%1 %2"))   -- two prices on one line, with nothing between them in some languages
end

local function _split(line)
    local a, b = line:find(":", 1, true)
    local c, d = line:find(WIDE_COLON, 1, true)
    if c and not (a and a < c) then a, b = c, d end
    if not a then return nil end   -- exception(nullable): "Shop" and a price with no label have no colon
    return _trimmed(line:sub(1, a - 1)), _trimmed(line:sub(b + 1))
end

-- One source line in the English form _ParseSourceText reads.
function T:Line(raw)
    local names = _names()
    if not names then return raw end
    local line = _trimmed((raw:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")))
    local whole = names.lines[line] or names.bare[line]
    if whole then return whole end   -- exception(nullable): only the lines Blizzard mislabels, and "Shop"
    -- A price is known by its currency link or coin, whatever word stands before it:
    -- some lines have lost the word, or its colon.
    if line:find("|[HT]") and line:find("%d") then return "Cost: " .. _plainDigits(line:sub((line:find("%d")))) end
    local label, value = _split(line)
    local key = names.labels[label or ""]
    if not key then return raw end   -- exception(nullable): labels the parser ignores in English too ("Profession:")
    local known = NAMES_OF[key]
    return key .. ": " .. (known and names[known][value] or value)
end

-- A vendor's zone in English, for a match with HDG's vendor data.
function T:Zone(zone)
    local names = _names()
    return names and names.zones[zone] or zone   -- exception(nullable): English client, or a zone newer than the file
end
