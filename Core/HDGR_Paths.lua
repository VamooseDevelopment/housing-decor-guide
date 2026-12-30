-- HDG.Paths
-- ============================================================================
-- State-path notation + matching. See ADR-011.
-- Paths are dotted strings ("account.collection.decorCatalog"). "*" matches everything.
-- Match rule: either path is a segment-aware prefix of the other (not raw-string prefix).
--
-- A READ path may hold a "*" segment: "account.characters.*.professions" matches any one
-- segment there. It lets a selector read one field of every roster record without
-- reading the whole roster, so a write to a sibling field (a character's reagent stock)
-- does not drop it. Only the read side (Matches' first argument, MatchesAny's readsList)
-- is scanned for it: invalidation paths are concrete keys built by Paths.Join.

HDG = HDG or {}
HDG.Paths = HDG.Paths or {}

local Paths = HDG.Paths
local find, sub = string.find, string.sub

-- Segment walk for a read holding "*": every segment both paths have must agree, a "*"
-- agreeing with any. Running out of either path first is the prefix rule below.
local function _wildMatches(read, path)
    local ir, ip = 1, 1
    while ir <= #read and ip <= #path do
        local er = (find(read, ".", ir, true) or #read + 1) - 1
        local ep = (find(path, ".", ip, true) or #path + 1) - 1
        local sr = sub(read, ir, er)
        if sr ~= "*" and sr ~= sub(path, ip, ep) then return false end
        ir, ip = er + 2, ep + 2
    end
    return true
end

-- Whether a read path holds a "*" segment, cached per read string. Reads are the
-- declared set (bounded); the cache never sees an invalidation path.
local _isWild = {}
local function _hasWildSegment(read)
    local w = _isWild[read]
    if w == nil then
        w = find(read, "*", 1, true) ~= nil
        _isWild[read] = w
    end
    return w
end

-- Returns true when a == b OR one is a segment-aware prefix of the other. "*" = universal
-- match. `a` is the read side and may hold a "*" segment (see the header).
function Paths.Matches(a, b)
    if a == nil or b == nil then return false end
    if a == "*" or b == "*" then return true end
    if a == b then return true end
    if _hasWildSegment(a) then return _wildMatches(a, b) end
    -- Swap so `a` is the shorter; check b starts with a .. "."
    if #a > #b then a, b = b, a end
    return b:sub(1, #a + 1) == (a .. ".")
end

-- Returns true when any readsList element intersects any invalidationList element.
-- Empty list matches nothing (no-op action / constant selector).
function Paths.MatchesAny(readsList, invalidationList)
    if readsList == "*" or invalidationList == "*" then return true end
    if type(readsList) ~= "table" or type(invalidationList) ~= "table" then
        return false
    end
    for _, r in ipairs(readsList) do
        for _, i in ipairs(invalidationList) do
            if Paths.Matches(r, i) then return true end
        end
    end
    return false
end

-- ===== Reader index ==========================================================
-- Who reads a changed path. The first change to a path compares it against every read path
-- once, however many readers share it; after that the answer is looked up. Every action asks,
-- with the window closed too: comparing it with each reader's own list every time cost 2 to
-- 6 ms an action (performance review 2026-12-30).
local ReaderIndex = {}
ReaderIndex.__index = ReaderIndex

function Paths.NewReaderIndex()
    return setmetatable({ count = 0, _all = {}, _byRead = {}, _byPath = {} }, ReaderIndex)
end

-- reader: any table, added once. readsList: what it reads, as MatchesAny takes it.
function ReaderIndex:Add(reader, readsList)
    self.count = self.count + 1
    self._all[self.count] = reader
    for _, read in ipairs(readsList == "*" and { "*" } or readsList) do
        local readers = self._byRead[read]
        if not readers then readers = {}; self._byRead[read] = readers end
        readers[#readers + 1] = reader
    end
    if next(self._byPath) then self._byPath = {} end
end

local function _addNew(readers, out, seen)
    for _, reader in ipairs(readers) do
        if not seen[reader] then
            seen[reader] = true
            out[#out + 1] = reader
        end
    end
end

-- "*" is every reader, one that reads nothing included.
function ReaderIndex:_Find(path)
    if path == "*" then return self._all end
    local out, seen = {}, {}
    for read, readers in pairs(self._byRead) do
        if Paths.Matches(read, path) then _addNew(readers, out, seen) end
    end
    return out
end

function ReaderIndex:_ReadersOf(path)
    local readers = self._byPath[path]
    if not readers then
        readers = self:_Find(path)
        self._byPath[path] = readers
    end
    return readers
end

-- invalidation: "*" or a list of paths. The readers it touches, each once. The index's own
-- list, so the caller only reads it.
function ReaderIndex:ReadersOf(invalidation)
    if type(invalidation) == "string" then return self:_ReadersOf(invalidation) end
    if #invalidation == 1 then return self:_ReadersOf(invalidation[1]) end
    local out, seen = {}, {}
    for _, path in ipairs(invalidation) do _addNew(self:_ReadersOf(path), out, seen) end
    return out
end

-- Build a dotted path from segments. Nil/empty segments are skipped silently.
function Paths.Join(...)
    local n = select("#", ...)
    local parts = {}
    for i = 1, n do
        local seg = select(i, ...)
        if seg ~= nil and seg ~= "" then
            parts[#parts + 1] = tostring(seg)
        end
    end
    return table.concat(parts, ".")
end

-- Split a dotted path into segments. "*" returns { "*" }.
function Paths.Parse(path)
    if type(path) ~= "string" or path == "" then return {} end
    local out = {}
    for segment in path:gmatch("([^%.]+)") do
        out[#out + 1] = segment
    end
    return out
end

-- Merge multiple reads lists without duplicates. Any "*" collapses result to "*".
local function _unionAppend(list, out, seen)
    if type(list) ~= "table" then return end
    for _, p in ipairs(list) do
        if type(p) == "string" and not seen[p] then
            seen[p] = true
            out[#out + 1] = p
        end
    end
end

function Paths.Union(...)
    local n = select("#", ...)
    local seen, out = {}, {}
    for i = 1, n do
        local list = select(i, ...)
        if list == "*" then return "*" end
        _unionAppend(list, out, seen)
    end
    return out
end
