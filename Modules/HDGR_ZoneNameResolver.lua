-- HDG.ZoneNameResolver
-- ============================================================================
-- Zone name -> uiMapID: a curated table of English zone names (HDGR_TrainersDB and
-- the recipe source augment name their places in English), then a one-time
-- C_Map.GetMapInfo scan for client-locale names (catalog zone strings). Localize
-- turns a curated English name into the client's language for display.
-- Silvermoon: mapID 2393 (retail Midnight Silvermoon; avoids the old 110/2393
-- ambiguity where HDG's behavior depended on dict iteration order).

HDG = HDG or {}
HDG.ZoneNameResolver = HDG.ZoneNameResolver or {}
local R = HDG.ZoneNameResolver

R._cache = R._cache or {}   -- [enUSName] = name in the client's language
R._mapNames = R._mapNames or {}   -- [uiMapID] = name, or false when the client has none (MapName)

R.ZONE_MAP_IDS = {
    -- Classic capitals
    ["Stormwind City"]              = 84,
    ["Orgrimmar"]                   = 85,
    ["Ironforge"]                   = 87,
    ["Thunder Bluff"]               = 88,
    ["Darnassus"]                   = 89,
    ["Undercity"]                   = 90,
    ["Silvermoon City"]             = 2393,  -- 12.0 Midnight (was dual 110/2393)
    ["The Exodar"]                  = 103,
    -- Classic / Cataclysm zones used as trainer locations
    ["Elwynn Forest"]               = 37,
    -- TBC
    ["Hellfire Peninsula"]          = 100,
    ["Shattrath City"]              = 111,
    -- Wrath
    ["Dalaran (Northrend)"]         = 125,
    -- MoP
    ["Jade Forest"]                 = 371,
    ["Valley of the Four Winds"]    = 376,
    ["Kun-Lai Summit"]              = 379,
    -- WoD
    ["Stormshield"]                 = 622,
    ["Warspear"]                    = 624,
    -- Legion
    ["Dalaran (Broken Isles)"]      = 627,
    -- BfA
    ["Boralus"]                     = 1161,
    ["Dazar'alor"]                  = 1165,
    -- Shadowlands
    ["Oribos"]                      = 1670,
    -- Dragonflight
    ["Valdrakken"]                  = 2112,
    -- The War Within
    ["Dornogal"]                    = 2339,
    -- Midnight (12.0.7 vendor zones)
    ["Naigtal"]                     = 2600,  -- verified in-game 2026-07-12; NOT 2623 (System=2 variant) or 924 (Legion "Invasion Point: Naigtal")
    -- Midnight trainer locations (TrainersDB). Both names have an older map the scan would find first.
    ["Eversong Woods"]              = 2395,
    ["Zul'Aman"]                    = 2437,
}

-- Zone NAME -> uiMapID. Curated table first (disambiguates duals like
-- Silvermoon), else a lazy one-time C_Map scan index. Catalog zone strings and
-- GetMapInfo names are both client-locale, so the index matches on any locale
-- (unlike the enUS-keyed curated table). First-wins on duplicate names, so
-- old-world maps shadow same-named newer ones -- add a curated entry when a
-- specific dual matters. Used for un-augmented vendors (e.g. 12.0.7 additions):
-- the catalog gives only a zone STRING, this recovers a map to draw.
local SCAN_MAX_UIMAP = 3500   -- 12.x uiMapIDs top out ~2800; headroom for new patches

function R:MapIDForName(zoneName)
    if not zoneName or zoneName == "" then return nil end  -- exception(nullable): vendors can lack a zone string
    local curated = self.ZONE_MAP_IDS[zoneName]
    if curated then return curated end
    if not self._nameIndex then
        local ZONE = Enum.UIMapType.Zone
        local idx, types = {}, {}
        for id = 1, SCAN_MAX_UIMAP do
            local info = C_Map.GetMapInfo(id)  -- exception(boundary): uiMapIDs are sparse; gaps return nil
            if info and info.name and info.name ~= "" then
                -- A real ZONE map always beats a same-named continent/dungeon/
                -- orphan map (duplicate names are common; the lowest ID is often
                -- an old or non-zone variant). Within a type, first-wins.
                local have = idx[info.name]
                if not have or (types[info.name] ~= ZONE and info.mapType == ZONE) then
                    idx[info.name], types[info.name] = id, info.mapType
                end
            end
        end
        self._nameIndex = idx
    end
    return self._nameIndex[zoneName]  -- exception(nullable): sub-zone strings have no uiMap
end

-- An English zone name in the client's language, for display; filters keep the English
-- name. A zone the curated table lacks, or a map the client can't name, stays English.
-- GetMapInfo is synchronous DBC data, so a name never arrives later.
function R:Localize(enUSName)
    local cached = self._cache[enUSName]
    if cached then return cached end
    local mapID = self.ZONE_MAP_IDS[enUSName]
    local info = mapID and C_Map.GetMapInfo(mapID)   -- exception(nullable): a zone the curated table lacks has no map
    local name = (info and info.name ~= nil and info.name ~= "") and info.name or enUSName   -- exception(boundary): GetMapInfo nil or nameless for a retired map
    self._cache[enUSName] = name
    return name
end

-- Maps the game names alike, which Decor Quests lists both of: each is named with its
-- continent, "Dalaran (Northrend)", as the curated names above are (a waypoint to
-- Northrend's from Legion's read as broken, owner 10-29).
R.SAME_NAME_MAPS = { [125] = true, [627] = true }

-- name with the continent of uiMapID, for a map in SAME_NAME_MAPS.
local function _withContinent(name, uiMapID)
    if not (name and R.SAME_NAME_MAPS[uiMapID]) then return name end
    local continent = _G.MapUtil.GetMapParentInfo(uiMapID, _G.Enum.UIMapType.Continent)
    if not continent then return name end   -- exception(boundary): the game places the map on no continent
    return ("%s (%s)"):format(name, continent.name)
end

-- A uiMapID's name in the client's language, or nil when the client has none (an
-- ID it does not know, or a nameless map). Cached: Decor Quests names a zone per
-- quest step, and the same few maps recur across a line.
function R:MapName(uiMapID)
    local cached = self._mapNames[uiMapID]
    if cached ~= nil then return cached or nil end
    local info = C_Map.GetMapInfo(uiMapID)
    local name = info and info.name ~= "" and info.name or false   -- exception(boundary): GetMapInfo nil or nameless for an unknown map
    self._mapNames[uiMapID] = _withContinent(name, uiMapID)
    return self._mapNames[uiMapID] or nil
end

-- ===== How close two maps are ==================================================
-- The game's own map tree: a city sits in its zone, a zone in its continent.

local MAX_DEPTH = 12   -- the tree is five or six deep; a loop in the data must not hang the game
R._lineages = R._lineages or {}   -- exception(false-positive): idempotent module-load init; uiMapID -> itself and every map above it

function R:_Lineage(uiMapID)
    local line = self._lineages[uiMapID]
    if line then return line end
    line = {}
    local id = uiMapID
    while id and id > 0 and #line < MAX_DEPTH do
        local info = C_Map.GetMapInfo(id)
        if not info then break end   -- exception(boundary): GetMapInfo nil for a retired map
        line[#line + 1] = { id = id, type = info.mapType }
        id = info.parentMapID
    end
    self._lineages[uiMapID] = line
    return line
end

-- The zone a map is in: itself when it is one, and when nothing above it is.
local function _zoneAt(line)
    for i, map in ipairs(line) do
        if map.type == Enum.UIMapType.Zone then return i end
    end
    return 1
end

local function _isAbove(line, from, id)
    for i = from, #line do
        if line[i].id == id then return true end
    end
    return false
end

-- A map and the ones it lies in, up to its zone or region: never a continent or above. Empty
-- for a map the client does not know, and where the game names none.
local ABOVE_ZONES = { [Enum.UIMapType.Cosmic] = true, [Enum.UIMapType.World] = true, [Enum.UIMapType.Continent] = true }
function R:UpTo(uiMapID)
    local out = {}
    for _, map in ipairs(self:_Lineage(uiMapID)) do
        if not ABOVE_ZONES[map.type] then out[#out + 1] = map.id end
    end
    return out
end

-- The continent a map lies on, or nil for one on none (an island of its own).
function R:ContinentOf(uiMapID)
    for _, map in ipairs(self:_Lineage(uiMapID)) do
        if map.type == Enum.UIMapType.Continent then return map.id end
    end
    return nil
end

-- 0 the same zone, 1 a zone inside the other or beside it in one region, 2 the same
-- continent, 3 anywhere else. MAP_FAR too when either map is not known.
function R:Closeness(mapA, mapB)
    local FAR = HDG.Constants.MAP_FAR
    if not (mapA and mapB) or mapA == 0 or mapB == 0 then return FAR end   -- exception(nullable): no map indoors, or a vendor with none
    local a, b = self:_Lineage(mapA), self:_Lineage(mapB)
    if #a == 0 or #b == 0 then return FAR end   -- exception(boundary): a map the client does not know
    local za, zb = _zoneAt(a), _zoneAt(b)
    if a[za].id == b[zb].id then return 0 end
    if _isAbove(b, zb + 1, a[za].id) or _isAbove(a, za + 1, b[zb].id) then return 1 end
    for i = za + 1, #a do
        if a[i].type == Enum.UIMapType.World or a[i].type == Enum.UIMapType.Cosmic then return FAR end
        if _isAbove(b, zb + 1, a[i].id) then return a[i].type == Enum.UIMapType.Continent and 2 or 1 end
    end
    return FAR
end

HDG.Modules:Declare({
    name = "ZoneNameResolver",
    dependencies = {},
    -- per ADR-011: sole owner of C_Map.GetMapInfo (MapIDForName's scan, Localize, Closeness).
    -- C_Map partitioned at sub-API; see ZoneObserver / LumberObserver for the rest.
    ownsBlizzardNamespaces = { "C_Map.GetMapInfo" },
})
