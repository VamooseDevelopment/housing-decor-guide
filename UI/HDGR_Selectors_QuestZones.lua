-- HDGR_Selectors_QuestZones.lua
-- ============================================================================
-- Decor Quests, By Zone: By Decor's list (decorQuests.filtered: the same search and filters),
-- zone by zone and giver by giver. The decor, their quests and progress are
-- HDGR_Selectors_DecorQuests.lua's (HDG.QuestModels), each decor's next quest is
-- decorQuests.next, and what the game offers now is HDG.QuestOffers'.
--
-- A decor still to earn is listed at each of its quests that can be picked up now: the ones the
-- game offers, the ones in the log, and its next quest where that is on no line of the game's own
-- (the game says nothing of those). With none of these, and once collected, it is listed at its next quest. An offer is
-- where to go, never proof of what a decor needs.
--
--   quest = { q, map, x, y, state, offerName, questName, start, leads }   x, y: map percent, nil where nobody knows
--     state = "open" (to pick up) | "taken" (in the log) | "later" (not on offer) | "done" (its decor is collected)
--     leads = { { m, left, isOwn, isToEarn } }   the decor it leads to, those still to earn first, then the nearest; isOwn: it gives it
--   zone  = { map, name, continent, quests, decor, nGot, nOpen, spots, stops }
--     spot  = { x, y, quests, start, state, stop }     one giver
--     stop  = { x, y, spots, state, best, num }        givers close enough for one pin; num: its place on the walk, nil with nothing to pick up, or nobody knows where
--     A spot's state and a stop's are their best quest's: a green pin hides nothing still to do. best: the nearest spot in that state.

HDG = HDG or {}
local Selectors = HDG.Selectors
local C  = HDG.Constants
local S  = C.ZONE_STAGE
local P  = C.QUEST_STAGE
local QM = HDG.QuestModels

local UI_PATH = "session.ui.decorQuests"

local function _text(key) return HDG.Locale:Get(key) end
local function _paint(token, text) return HDG.Theme:ColorCode(token) .. text .. "|r" end
local function _say(nOne, nMany, n) return n == 1 and _text(nOne) or _text(nMany):format(n) end

-- ===== The quests to pick up ==================================================

local RANK = { open = 1, taken = 2, later = 3, done = 4 }
local ON_THE_WALK = { open = true, taken = true }

-- Green is collected, quests under way or not: By Decor is where a chain is done again.
local function _isCollected(m, A) return A.owned[m.decorID] == true end
-- Can any of its quests be picked up, or is it only listed? Nobody can say which Treasure Hunt is
-- next, only which is in the log.
local function _isToEarn(m, A)
    if m.other or _isCollected(m, A) then return false end
    if QM.GroupKey(m) == QM.TREASURE_GROUP then return HDG.QuestNameResolver:IsOnQuest(m.q) end
    return A.P.state[m.decorID] ~= "missing"
end

local function _startOf(m, q, side)
    local DQ = HDG.StaticData.DecorQuests
    if not m.lineID then return DQ:SoloStart(q, side) end
    return DQ:StepStart(m.lineID, QM.IndexOf(DQ:Line(m.lineID), q), side)
end

-- Quest q where it can be picked up, or false: done, not on offer, or nobody knows where. One in the
-- log is listed all the same, with no x and y.
local function _pickupOf(m, q, A)
    local QNR, QO = HDG.QuestNameResolver, HDG.QuestOffers
    if QNR:IsComplete(q) then return false end
    local isTaken, offer = QNR:IsOnQuest(q), QO:Of(q)
    if not (isTaken or offer) and (m.repeats or not A.isNext[q] or HDG.StaticData.DecorQuests:IsListed(q) or QM.IsBehind(q, A.side)) then return false end
    local start = _startOf(m, q, A.side)   -- exception(nullable): a catalog quest the index does not ship
    local at = offer or isTaken and QO:LastSeen(q) or start   -- exception(nullable): one in the log the game never offered this session
    local isPlaced = at and at.x ~= nil   -- exception(nullable): as above
    if not (isPlaced or isTaken) then return false end
    return { q = q, side = A.side, map = isPlaced and at.map or QM.MapOf(m, q, A.side), x = isPlaced and at.x or nil, y = isPlaced and at.y or nil, state = isTaken and "taken" or "open", offerName = offer and offer.name, start = start, leads = {} }
end

local function _addLead(quest, m, A)
    local isOwn = quest.q == m.q
    if isOwn then quest.questName = m.questName end
    quest.leads[#quest.leads + 1] = { m = m, left = A.P.left[m.decorID] or 0, isOwn = isOwn, isToEarn = not (m.other or _isCollected(m, A)) }   -- exception(nullable): one this character can't take counts none
end
-- What is picked first, and what the quest is marked for, is a decor there is reason to do it for.
local function _byLeft(a, b)
    if a.isToEarn ~= b.isToEarn then return a.isToEarn end
    if a.left ~= b.left then return a.left < b.left end
    return QM.ByName(a.m, b.m)
end

-- Its quests to pick up; false with none.
local function _addPickups(A, m)
    local any = false
    for _, q in ipairs(A.P.steps[m.decorID]) do
        if A.known[q] == nil then   -- a line's quests are shared by its decor
            A.known[q] = _pickupOf(m, q, A)
            if A.known[q] then A.out[#A.out + 1] = A.known[q] end
        end
        if A.known[q] then
            any = true
            _addLead(A.known[q], m, A)
        end
    end
    return any
end
-- Its next quest; the decor's own once that is done.
local function _addNextQuest(A, m)
    local d, N = m.decorID, A.N
    local q, state = N.q[d], _isCollected(m, A) and "done" or "later"
    local quest = A.known[q]
    if not quest then
        quest = { q = q, side = A.side, map = N.map[d], x = N.x[d], y = N.y[d], state = state, start = _startOf(m, q, A.side), leads = {} }
        A.known[q], A.out[#A.out + 1] = quest, quest
    end
    if RANK[state] < RANK[quest.state] then quest.state = state end
    quest.isDone = quest.isDone or A.P.state[d] == "missing"   -- and a decor of its never came: it can give two
    _addLead(quest, m, A)
end

Selectors:Register("decorQuests.zoneQuests", {
    memoized = true,
    reads = { "session.resolvers.questOffers.tick", "session.resolvers.questStatus.tick", "session.resolvers.questLog.tick",
              "session.resolvers.staticData.tick", "account.collection.ownedDecorIDs" },
    calls = { "decorQuests.models", "decorQuests.filtered", "decorQuests.progress", "decorQuests.next" },
    fn = function(state, ctx)
        local function read(name) return Selectors:Call("decorQuests." .. name, state, ctx) end
        local A = { side = read("models").me.side, P = read("progress"), N = read("next"), owned = state.account.collection.ownedDecorIDs, known = {}, out = {}, isNext = {} }
        local rest = {}
        for _, m in ipairs(read("filtered")) do A.isNext[A.N.q[m.decorID]] = true end
        for _, m in ipairs(read("filtered")) do
            if not (_isToEarn(m, A) and _addPickups(A, m)) then rest[#rest + 1] = m end
        end
        for _, m in ipairs(rest) do _addNextQuest(A, m) end
        for _, quest in ipairs(A.out) do table.sort(quest.leads, _byLeft) end
        return A.out
    end,
})

-- ===== The zones ==============================================================

-- The map is wider than it is high: a percent across is further than a percent down.
local function _far(a, b) return math.sqrt((a.x - b.x) ^ 2 + ((a.y - b.y) * S.MAP_ASPECT) ^ 2) end

local function _giverOf(quest)
    local start = quest.start
    return start and (start.npcID or start.object or start.item) or quest.q   -- exception(nullable): a quest nobody known gives stands alone
end

local function _spotFor(spots, quest)
    local giver = _giverOf(quest)
    for _, spot in ipairs(spots) do
        if spot.giver == giver and (not quest.x or not spot.x or _far(spot, quest) < S.SAME_GIVER) then return spot end
    end
    local spot = { giver = giver, x = quest.x, y = quest.y, start = quest.start, state = quest.state, quests = {} }
    spots[#spots + 1] = spot
    return spot
end

local TOP = { x = 50, y = 0 }   -- a zone the player is not in is read from the top down
-- The walk, nearest first; after it the givers with nothing to pick up, and the ones nobody has placed.
local function _inOrder(spots, at)
    table.sort(spots, function(a, b)
        local walkA, walkB = ON_THE_WALK[a.state] == true, ON_THE_WALK[b.state] == true
        if walkA ~= walkB then return walkA end
        local da, db = a.x and _far(a, at) or math.huge, b.x and _far(b, at) or math.huge
        if da ~= db then return da < db end
        return a.quests[1].q < b.quests[1].q
    end)
end

local function _stopFor(stops, spot)
    for _, stop in ipairs(stops) do
        if spot.x and stop.x and _far(stop, spot) < S.HUB then return stop end
    end
    local num = spot.x and ON_THE_WALK[spot.state] and #stops + 1 or nil   -- the walk's stops come first; exception(nullable): one in the log nobody has placed has no pin
    stops[#stops + 1] = { x = spot.x, y = spot.y, spots = {}, state = spot.state, best = spot, num = num }
    return stops[#stops]
end

local function _byRank(a, b)
    if RANK[a.state] ~= RANK[b.state] then return RANK[a.state] < RANK[b.state] end
    return a.q < b.q
end
-- A zone's givers, and the stops they make.
local function _walk(zone, at)
    table.sort(zone.quests, _byRank)   -- so a giver's first quest, and its state, is the best
    for _, quest in ipairs(zone.quests) do table.insert(_spotFor(zone.spots, quest).quests, quest) end
    _inOrder(zone.spots, at)
    for _, spot in ipairs(zone.spots) do
        spot.stop = _stopFor(zone.stops, spot)
        table.insert(spot.stop.spots, spot)
        if RANK[spot.state] < RANK[spot.stop.state] then spot.stop.state, spot.stop.best = spot.state, spot end
    end
end

local function _newZone(map)
    local continent = HDG.ZoneNameResolver:ContinentOf(map)
    return { map = map, name = QM.ZoneName(map) or "?", continent = C.ZONE_CONTINENT_TWIN[continent or 0] or continent,   -- exception(nullable): a map the client does not name; a zone on no continent
             quests = {}, decor = {}, nGot = 0, nOpen = 0, spots = {}, stops = {} }
end
local function _addDecor(zone, owned)
    local seen = {}
    for _, quest in ipairs(zone.quests) do
        if quest.state == "open" then zone.nOpen = zone.nOpen + 1 end
        for _, lead in ipairs(quest.leads) do
            if not seen[lead.m] then
                seen[lead.m] = true
                zone.decor[#zone.decor + 1] = lead.m
                if owned[lead.m.decorID] then zone.nGot = zone.nGot + 1 end
            end
        end
    end
    table.sort(zone.decor, QM.ByName)
end

-- The player's zone: the first of the maps they stand in with a decor listed, else the zone
-- itself. nil indoors and at sea.
local function _hereOf(byMap, mapID)
    local maps = HDG.ZoneNameResolver:UpTo(mapID)
    for _, map in ipairs(maps) do if byMap[map] then return map end end
    return maps[#maps]   -- exception(nullable): no map there
end
-- The most to pick up first; by name alone until the game has answered, so no zone jumps about.
local function _sortZones(list, isChecking)
    table.sort(list, function(a, b)
        if not isChecking and a.nOpen ~= b.nOpen then return a.nOpen > b.nOpen end
        if a.name ~= b.name then return a.name < b.name end
        return a.map < b.map
    end)
end

-- { list, here (the player's zone, in list or empty; nil with none), nOpen }
Selectors:Register("decorQuests.zones", {
    memoized = true,
    reads = { UI_PATH .. ".stand", "session.zone.currentMapID", "account.collection.ownedDecorIDs" },
    calls = { "decorQuests.zoneQuests", "decorQuests.isCheckingZones", "decorQuests.filterActive" },
    fn = function(state, ctx)
        local stand, byMap, list, nOpen = state.session.ui.decorQuests.stand, {}, {}, 0
        for _, quest in ipairs(Selectors:Call("decorQuests.zoneQuests", state, ctx)) do
            if not byMap[quest.map] then
                byMap[quest.map] = _newZone(quest.map)
                list[#list + 1] = byMap[quest.map]
            end
            table.insert(byMap[quest.map].quests, quest)
        end
        for _, zone in ipairs(list) do
            _addDecor(zone, state.account.collection.ownedDecorIDs)
            _walk(zone, stand[zone.map] or TOP)   -- exception(nullable): the player is elsewhere
            nOpen = nOpen + zone.nOpen
        end
        _sortZones(list, Selectors:Call("decorQuests.isCheckingZones", state, ctx))
        local map = _hereOf(byMap, state.session.zone.currentMapID)
        local here = byMap[map or 0]   -- exception(nullable): no zone indoors
        if map and not here and list[1] and not Selectors:Call("decorQuests.filterActive", state, ctx) then here = _newZone(map) end
        return { list = list, here = here, nOpen = nOpen }
    end,
})

local function _titleOf(quest) return quest.offerName or HDG.QuestNameResolver:TitleOf(quest.q, quest.questName) end   -- exception(nullable): only an offer is named by the game

-- ===== The list ===============================================================

-- The game answers zone by zone over a few seconds the first time: until then nothing is "none".
Selectors:Register("decorQuests.isCheckingZones", {
    reads = { "session.resolvers.questOffers.tick" },
    fn = function() return not HDG.QuestOffers:IsSettled() end,
})
local HERE = "zone:here"
local ELSEWHERE = 0
local PLACE = {}
for i, continent in ipairs(C.ZONE_CONTINENTS) do PLACE[continent] = i end

-- { [continent] = its zones }, and the continents in order: the known ones, any newer one the
-- game has, then the zones on none.
local function _byContinent(list, here)
    local groups, order = {}, {}
    for _, zone in ipairs(list) do
        if zone ~= here then
            local key = zone.continent or ELSEWHERE   -- exception(nullable): on no continent
            if not groups[key] then
                groups[key] = {}
                order[#order + 1] = key
            end
            table.insert(groups[key], zone)
        end
    end
    local function place(key) return PLACE[key] or key == ELSEWHERE and math.huge or #C.ZONE_CONTINENTS + key end   -- exception(nullable): a continent newer than the list
    table.sort(order, function(a, b) return place(a) < place(b) end)
    return groups, order
end

local function _headerRow(key, label, count, isFolded)
    return { kind = "header", key = "G:" .. key, group = key, label = label, count = count, collapsed = isFolded, isBand = true }
end
local function _allCollected(n) return n > 1 and _text("DQ_ALL_COLLECTED"):format(n) or _text("DQ_ROW_COLLECTED") end
local PIN = ("|T%s:15:12|t"):format(C.MAP_PIN.QUEST_DROP)
-- Its quests to pick up beside a pin as the map's, then how much of it is collected.
local function _zoneRow(zone)
    local n, got = #zone.decor, zone.nGot
    local isAll = n > 0 and got == n
    local how = n == 0 and _text("DQ_ZONE_NONE") or isAll and _allCollected(n) or _text("DQ_N_OF_M"):format(got, n)
    if zone.nOpen > 0 then how = PIN .. " " .. zone.nOpen .. "    " .. how end
    return { kind = "zone", key = "zone:" .. zone.map, map = zone.map, name = zone.name, how = how, tone = isAll and "done" or nil, isOwned = isAll }
end

Selectors:Register("decorQuests.zoneRows", {
    memoized = true,
    reads = { UI_PATH .. ".collapsed", "account.config.locale" },
    calls = { "decorQuests.zones" },
    fn = function(state, ctx)
        local shown = Selectors:Call("decorQuests.zones", state, ctx)
        local collapsed, out = state.session.ui.decorQuests.collapsed, {}
        local function add(key, label, count, zones)
            local isFolded = collapsed[key] == true
            out[#out + 1] = _headerRow(key, label, count, isFolded)
            for _, zone in ipairs(isFolded and {} or zones) do out[#out + 1] = _zoneRow(zone) end
        end
        if shown.here then add(HERE, _text("DQ_ZONE_HERE"), "", { shown.here }) end
        local groups, order = _byContinent(shown.list, shown.here)
        for _, continent in ipairs(order) do
            local label = continent == ELSEWHERE and _text("DQ_ZONES_ELSEWHERE") or QM.ZoneName(continent)
            add("zone:" .. continent, label, _say("DQ_COUNT_ZONE", "DQ_COUNT_ZONES", #groups[continent]), groups[continent])
        end
        return out
    end,
})

-- ===== What is picked =========================================================

-- The zone clicked while it is still listed, else the player's, else the first listed. While the
-- game is still answering, an empty "here" stays: the order changes once it has.
local function _pickZone(shown, pickedMap, isChecking)
    if shown.here and shown.here.map == pickedMap then return shown.here end
    for _, zone in ipairs(shown.list) do if zone.map == pickedMap then return zone end end
    if shown.here and (#shown.here.quests > 0 or isChecking) then return shown.here end
    return shown.list[1]   -- exception(nullable): nothing listed
end
Selectors:Register("decorQuests.zone", {
    memoized = true,
    reads = { UI_PATH .. ".pickedZone" },
    calls = { "decorQuests.isViewMode_zone", "decorQuests.zones", "decorQuests.isCheckingZones" },
    fn = function(state, ctx)
        if not Selectors:Call("decorQuests.isViewMode_zone", state, ctx) then return nil end
        return _pickZone(Selectors:Call("decorQuests.zones", state, ctx), state.session.ui.decorQuests.pickedZone,
                         Selectors:Call("decorQuests.isCheckingZones", state, ctx))
    end,
})

local function _leadTo(quest, decorID)
    for _, lead in ipairs(quest.leads) do if lead.m.decorID == decorID then return lead end end
    return nil
end
-- The quest clicked; else one that leads to the decor clicked; else any. Of several, the best:
-- to pick up before in the log, before the rest; of those, the nearest.
local function _pickQuest(zone, questID, decorID)
    local toward, first
    local function better(a, quest) return not a or RANK[quest.state] < RANK[a[1].state] end
    for _, spot in ipairs(zone.spots) do
        for _, quest in ipairs(spot.quests) do
            if quest.q == questID then return quest, spot end
            if decorID and _leadTo(quest, decorID) and better(toward, quest) then toward = { quest, spot } end
            if better(first, quest) then first = { quest, spot } end
        end
    end
    return unpack(toward or first)   -- exception(nullable): no decor clicked, or none of these leads to it
end

-- A selector of the zone, and what it says while there is none.
local function _ofZone(name, blank, spec)
    Selectors:Register("decorQuests." .. name, {
        memoized = spec.memoized, reads = spec.reads, calls = { "decorQuests.zone", unpack(spec.calls or {}) },   -- exception(optional): some need only the zone
        fn = function(state, ctx)
            local zone = Selectors:Call("decorQuests.zone", state, ctx)
            if not zone then return blank end   -- exception(nullable): another view, or nothing listed
            return spec.fn(zone, state, ctx)
        end,
    })
end

-- { quest, spot, m (the picked decor), lead }, or nil in a zone with no quest decor.
_ofZone("zonePick", nil, {
    memoized = true, reads = { UI_PATH .. ".zoneQuest", UI_PATH .. ".zoneDecorID" },
    fn = function(zone, state)
        if #zone.quests == 0 then return nil end
        local ui = state.session.ui.decorQuests
        local quest, spot = _pickQuest(zone, ui.zoneQuest, ui.zoneDecorID)
        local lead = _leadTo(quest, ui.zoneDecorID) or quest.leads[1]   -- exception(nullable): no decor clicked, or another quest's
        return { quest = quest, spot = spot, m = lead.m, lead = lead }
    end,
})
_ofZone("hasZone", false, { fn = function() return true end })
_ofZone("hasZonePick", false, { fn = function(zone) return #zone.quests > 0 end })

-- The room stands behind all three views.
Selectors:Register("decorQuests.showRoom", {
    calls = { "decorQuests.hasPick", "decorQuests.hasZone" },
    fn = function(state, ctx) return Selectors:Call("decorQuests.hasPick", state, ctx) or Selectors:Call("decorQuests.hasZone", state, ctx) end,   -- exception(false-positive): either view's page
})

-- ===== The page ===============================================================

_ofZone("zoneName", "", { fn = function(zone) return zone.name end })
_ofZone("zoneContinent", "", { fn = function(zone)
    return zone.continent and QM.ZoneName(zone.continent) or ""   -- exception(nullable): on no continent
end })
_ofZone("zoneCollected", "", { reads = { "account.config.locale" }, fn = function(zone)
    return #zone.decor > 0 and _text("DQ_GROUP_COLLECTED"):format(zone.nGot, #zone.decor) or ""
end })

-- How a giver is called: by the client's name once the game has it, the index's until then; nil
-- where nobody known gives it.
local function _knownGiver(spot)
    local start = spot.start
    if not start then return nil end   -- exception(nullable): a quest the index does not ship
    if start.npcID then
        return HDG.NPCNameResolver:ResolveName(start.npcID, nil) or HDG.StaticData.DecorQuests:NpcName(start.npcID)   -- exception(nullable): the name is not in yet
    end
    return start.object or start.item
end
local function _giverName(spot)
    local name = _knownGiver(spot)
    if name then return name end
    if not spot.x then return _text("DQ_NO_START") end   -- exception(nullable): nobody knows who or where
    return _text("DQ_GIVER_SPOT"):format(HDG.RecipeModels.Coords(spot.x, spot.y))   -- exception(nullable): nobody known gives it
end

-- A stop's givers, nearest first: { { name, spots } }. By name: one can stand at two spots under one
-- pin, and the game numbers the same person anew for another chapter.
local function _giversOf(stop)
    local givers, byName = {}, {}
    for _, spot in ipairs(stop.spots) do
        local name = _giverName(spot)
        if not byName[name] then
            byName[name] = { name = name, spots = {} }
            givers[#givers + 1] = byName[name]
        end
        table.insert(byName[name].spots, spot)
    end
    return givers
end

-- { mapID, pins = { { x, y, num, state, isPicked, quest, name } }, you = { x, y } | nil }, for the map.
_ofZone("zoneMap", nil, {
    memoized = true, reads = { UI_PATH .. ".stand", "session.npcNames.names" }, calls = { "decorQuests.zonePick" },
    fn = function(zone, state, ctx)
        local pick, pins = Selectors:Call("decorQuests.zonePick", state, ctx), {}
        for _, stop in ipairs(zone.stops) do
            local names = {}
            for i, giver in ipairs(_giversOf(stop)) do names[i] = giver.name end
            if stop.x then   -- exception(nullable): nobody has placed it
                pins[#pins + 1] = { x = stop.x, y = stop.y, num = stop.num, quest = stop.best.quests[1].q, name = table.concat(names, ", "),
                                    state = stop.state, isPicked = pick.spot.stop == stop }
            end
        end
        return { mapID = zone.map, pins = pins, you = state.session.ui.decorQuests.stand[zone.map] }   -- exception(nullable): the player is elsewhere
    end,
})

-- The places with something to pick up, for the world map: one pin to a stop.
local function _addPlaces(out, zone)
    for _, stop in ipairs(zone.stops) do
        if stop.state == "open" then
            out[#out + 1] = { mapID = zone.map, x = stop.x, y = stop.y, name = _giverName(stop.best), face = "quest" }
        end
    end
end
_ofZone("zonePlaces", {}, {
    memoized = true, reads = { "session.npcNames.names" },
    fn = function(zone)
        local out = {}
        _addPlaces(out, zone)
        return out
    end,
})
Selectors:Register("decorQuests.allZonePlaces", {   -- read on the click: it asks for the givers' names
    reads = { "session.npcNames.names" }, calls = { "decorQuests.zones" },
    fn = function(state, ctx)
        local out = {}
        for _, zone in ipairs(Selectors:Call("decorQuests.zones", state, ctx).list) do _addPlaces(out, zone) end
        return out
    end,
})
Selectors:Register("decorQuests.zonePlaceCount", {
    calls = { "decorQuests.zones" },
    fn = function(state, ctx)
        local n = 0
        for _, zone in ipairs(Selectors:Call("decorQuests.zones", state, ctx).list) do
            for _, stop in ipairs(zone.stops) do n = n + (stop.state == "open" and 1 or 0) end
        end
        return n
    end,
})
Selectors:Register("decorQuests.hasZonePlaces", {
    calls = { "decorQuests.isViewMode_zone", "decorQuests.zonePlaceCount" },
    fn = function(state, ctx)
        return Selectors:Call("decorQuests.isViewMode_zone", state, ctx) and Selectors:Call("decorQuests.zonePlaceCount", state, ctx) > 0
    end,
})
Selectors:Register("decorQuests.mapZonesLabel", {
    reads = { "account.config.locale" }, calls = { "decorQuests.zonePlaceCount" },
    fn = function(state, ctx) return _say("RS_MAP_PLACE", "RS_MAP_PLACES", Selectors:Call("decorQuests.zonePlaceCount", state, ctx)) end,
})
_ofZone("canMapZone", false, { calls = { "decorQuests.zonePlaces" }, fn = function(_, state, ctx)
    return #Selectors:Call("decorQuests.zonePlaces", state, ctx) > 1
end })
_ofZone("mapZoneText", "", { reads = { "account.config.locale" }, calls = { "decorQuests.zonePlaces" }, fn = function(_, state, ctx)
    return _text("DQ_MAP_ALL_N"):format(#Selectors:Call("decorQuests.zonePlaces", state, ctx))
end })

-- ===== The box: who to go to, and what to pick up =============================
-- giver = { kind, key, num, state, isPicked (as its pin's; on a stop's first), name }
-- quest = { kind, key, quest, title, state, word, isPicked, icons, isUnder (the icons on a line of their own), lines }
-- note  = { kind, key, text }

local function _isHeldBack(quest)
    local m = quest.leads[1].m
    return quest.state == "later" and not m.other and not quest.isDone and QM.IsHeldBack(m, quest.q, quest.side, quest.map, quest.x)
end
-- Beside the name: { text, isGood } | nil.
local STATE_WORD = { taken = "DQ_IN_LOG", done = "DQ_ROW_COLLECTED" }
local function _wordOf(quest)
    if STATE_WORD[quest.state] then return { text = _text(STATE_WORD[quest.state]), isGood = true } end
    return _isHeldBack(quest) and { text = _text("DQ_NOT_YET") } or nil
end
local function _questRow(quest, pick)
    local icons = {}
    for i, lead in ipairs(quest.leads) do
        icons[i] = { itemID = lead.m.itemID, decorID = lead.m.decorID, name = lead.m.name }
    end
    local title, isUnder, word = _titleOf(quest), #icons > S.FEW_ICONS, _wordOf(quest)
    local width = S.TITLE_WIDTH - (isUnder and 0 or #icons * S.ICON) - (word and S.IN_LOG or 0)
    return { kind = "quest", key = "quest:" .. quest.q, quest = quest.q, title = title, state = quest.state, word = word, isPicked = quest == pick.quest,
             icons = icons, isUnder = isUnder, width = width, lines = HDG.TextMeasure:Lines("body", width, title) }
end
local function _addStop(out, stop, pick)
    for i, giver in ipairs(_giversOf(stop)) do
        out[#out + 1] = { kind = "giver", key = "giver:" .. giver.spots[1].quests[1].q, num = i == 1 and stop.num or nil, state = i == 1 and stop.state or nil,
                          isPicked = pick.spot.stop == stop, name = giver.name }
        for _, spot in ipairs(giver.spots) do
            for _, quest in ipairs(spot.quests) do out[#out + 1] = _questRow(quest, pick) end
        end
    end
end

_ofZone("zoneBoxRows", {}, {
    memoized = true,
    reads = { "account.config.locale", "session.npcNames.names", "session.resolvers.questTitles.tick", "session.resolvers.fonts.tick",
              "session.resolvers.questOffers.tick" },
    calls = { "decorQuests.zonePick" },
    fn = function(zone, state, ctx)
        local pick, out = Selectors:Call("decorQuests.zonePick", state, ctx), {}
        for _, stop in ipairs(zone.stops) do _addStop(out, stop, pick) end
        if #out == 0 then out[1] = { kind = "note", key = "note", text = _text("DQ_ZONE_EMPTY"):format(zone.name) } end
        return out
    end,
})
_ofZone("zoneBoxTitle", "", {
    reads = { "account.config.locale" }, calls = { "decorQuests.isCheckingZones" },
    fn = function(zone, state, ctx)
        if zone.nOpen > 0 then return _say("DQ_PICKUP_ONE", "DQ_PICKUP_MANY", zone.nOpen) end
        if Selectors:Call("decorQuests.isCheckingZones", state, ctx) then return _text("DQ_ZONES_CHECKING") end
        if #zone.decor > 0 and zone.nGot == #zone.decor then return _allCollected(zone.nGot) end
        local best = zone.spots[1]   -- exception(nullable): a zone with no quest decor
        return _text(best and best.state == "taken" and "DQ_PICKUP_DONE" or "DQ_PICKUP_NONE")
    end,
})

QM.ZoneRowHeight = function(row)
    if row.kind == "giver" then return S.GIVER end
    if row.kind == "note" then return S.NOTE end
    return S.QUEST + (row.lines - 1) * S.LINE + (row.isUnder and S.ICONS or 0)
end

-- ===== The box along the foot =================================================

-- A selector of the picked quest, and what it says with none.
local function _ofZonePick(name, blank, spec)
    Selectors:Register("decorQuests." .. name, {
        memoized = spec.memoized, reads = spec.reads, calls = { "decorQuests.zonePick", unpack(spec.calls or {}) },   -- exception(optional): some need only the pick
        fn = function(state, ctx)
            local pick = Selectors:Call("decorQuests.zonePick", state, ctx)
            if not pick then return blank end   -- exception(nullable): nothing to pick up there
            return spec.fn(pick, state, ctx)
        end,
    })
end

local TITLE_READS = { "account.config.locale", "account.config.scheme", "session.resolvers.questTitles.tick" }
_ofZonePick("zoneFootTitle", "", { reads = TITLE_READS, fn = function(pick)
    local title, word = _titleOf(pick.quest), STATE_WORD[pick.quest.state]
    return word and title .. "    " .. _paint("semantic.success", _text(word)) or title   -- exception(nullable): the others say it below, or need no word
end })

-- Why a quest listed is not one to pick up; nil with nothing known against it.
local function _whyNot(pick)
    local m, quest = pick.m, pick.quest
    if quest.state ~= "later" then return nil end
    if m.other then return _text("DQ_NOT_YOURS"):format(QM.OnlyText(m)) end
    if quest.isDone then return _text("DQ_MISSING_TITLE") end
    return _isHeldBack(quest) and QM.HeldText(quest.q, quest.side) or nil
end
-- Who gives it and where; the place alone, or that nobody knows, without a name.
local function _fromLine(spot)
    local name = _knownGiver(spot)
    if not name then return _giverName(spot) end
    local where = spot.x and "  " .. HDG.RecipeModels.Coords(spot.x, spot.y) or ""   -- exception(nullable): nobody has placed it
    return _text("DQ_FROM"):format(name) .. where
end
-- How many quests are to go is said only of a decor still to earn: one this character can't take has no count.
local function _leadLine(lead)
    local name = _paint("semantic.accent", lead.m.name)
    if lead.isOwn then return _text("DQ_ZONE_GIVES"):format(name) end
    if not lead.isToEarn then return _text("DQ_ZONE_LEADS_TO"):format(name) end
    return lead.left == 1 and _text("DQ_ZONE_LEADS_ONE"):format(name) or _text("DQ_ZONE_LEADS"):format(name, lead.left)
end
_ofZonePick("zoneFootText", "", {
    memoized = true, reads = { "account.config.locale", "account.config.scheme", "session.npcNames.names", "session.resolvers.questOffers.tick",
              "session.resolvers.questStatus.tick", "session.resolvers.questTitles.tick" },
    fn = function(pick)
        local why, lines = _whyNot(pick), { _fromLine(pick.spot) }
        if why then lines[2] = _paint("semantic.warning", why) end
        for _, lead in ipairs(pick.quest.leads) do lines[#lines + 1] = _leadLine(lead) end
        return table.concat(lines, "\n")
    end,
})
_ofZonePick("zonePictures", {}, {
    memoized = true, reads = { "session.resolvers.catalog.tick" },
    fn = function(pick) return { { itemID = pick.m.itemID, decorID = pick.m.decorID, name = pick.m.name } } end,
})
-- Where its buttons lead: HDG.Waypoints:FollowQuestStep's, and ShowOnMap's.
_ofZonePick("zoneWay", nil, { memoized = true, reads = TITLE_READS, fn = function(pick)
    local quest, title = pick.quest, _titleOf(pick.quest)
    if quest.state == "taken" then return { text = _text("DQ_TRK_WAY_ARROW"), enabled = true, questID = quest.q, title = title } end
    return { text = _text("DQ_TRK_WAY"), enabled = true, map = quest.map, x = pick.spot.x, y = pick.spot.y, title = title }
end })
_ofZonePick("zoneWayText", "", { reads = { "account.config.locale" }, fn = function(pick)
    return _text(pick.quest.state == "taken" and "DQ_TRK_WAY_ARROW" or "ACQ_WAYPOINT")
end })
_ofZonePick("zoneSpot", nil, { memoized = true, reads = TITLE_READS, fn = function(pick)
    return { mapID = pick.quest.map, x = pick.spot.x, y = pick.spot.y, name = _titleOf(pick.quest), face = "quest" }
end })

_ofZonePick("hasZoneSpot", false, { fn = function(pick) return pick.spot.x ~= nil end })
-- The game's own arrow leads to one in the log, placed or not.
_ofZonePick("hasZoneWay", false, { fn = function(pick) return pick.spot.x ~= nil or pick.quest.state == "taken" end })

_ofZonePick("zoneTrack", nil, {
    memoized = true, reads = { UI_PATH .. ".picks" },
    calls = { "decorQuests.models", "decorQuests.progress", "decorQuests.tracked", "decorQuests.chains", "decorQuests.chapters" },
    fn = function(pick, state, ctx)
        local function read(name) return Selectors:Call("decorQuests." .. name, state, ctx) end
        return QM.DecorTrack(pick.m, { me = read("models").me, P = read("progress"), picks = state.session.ui.decorQuests.picks,
                                       tracked = read("tracked"), chains = read("chains"), chapters = read("chapters") })
    end,
})
_ofZonePick("zoneTrackOn", false, { calls = { "decorQuests.zoneTrack" }, fn = function(_, state, ctx)
    local track = Selectors:Call("decorQuests.zoneTrack", state, ctx)
    return track ~= nil and track.on   -- exception(nullable): another's decor; the button is bound before it is hidden
end })
-- As By Decor's: nothing to follow once it is collected, nor for another's.
_ofZonePick("canTrackZone", false, { calls = { "decorQuests.progress" }, fn = function(pick, state, ctx)
    local at = Selectors:Call("decorQuests.progress", state, ctx).state[pick.m.decorID]
    return pick.quest.state ~= "done" and (at == "new" or at == "progress")
end })
_ofZonePick("zoneTrackText", "", { reads = { "account.config.locale" }, calls = { "decorQuests.zoneTrackOn" }, fn = function(_, state, ctx)
    return _text(Selectors:Call("decorQuests.zoneTrackOn", state, ctx) and "DQ_TRACKING" or "DQ_TRACK")
end })

-- ===== Sizes ==================================================================

-- As tall as its picture, or as what the quest leads to: a line each.
_ofZonePick("zoneFootHeight", 0, { calls = { "decorQuests.zoneFootText" }, fn = function(_, state, ctx)
    local _, breaks = Selectors:Call("decorQuests.zoneFootText", state, ctx):gsub("\n", "")
    local words = S.FOOT_HEAD + S.FOOT_ACTS + S.FOOT_LINE * (breaks + 1)
    return P.PICK_PAD + math.min(P.PICK_MOST, math.max(S.PICTURE, words))
end })
_ofZone("zoneBoxHeight", 0, {
    calls = { "decorQuests.zoneBoxRows", "decorQuests.zoneFootHeight", "decorQuests.menusOpen" },
    fn = function(_, state, ctx)
        local bar = QM.BarHeight(state, ctx)
        local most = P.ROOM - P.BOX_TOP - Selectors:Call("decorQuests.zoneFootHeight", state, ctx) - P.BOX_GAP - (bar > 0 and bar + P.BAR_GAP or 0)
        local height = P.BOX_PAD
        for _, row in ipairs(Selectors:Call("decorQuests.zoneBoxRows", state, ctx)) do height = height + QM.ZoneRowHeight(row) end
        return math.min(most, height)
    end,
})

-- One decor is one big picture; two or four stand two to a row, the rest three.
_ofZone("zoneTileColumns", 1, { fn = function(zone)
    local n = #zone.decor
    if n < 2 then return 1 end
    return (n == 2 or n == 4) and 2 or 3
end })
_ofZone("zoneTileWidth", P.TILES_WIDTH, { calls = { "decorQuests.zoneTileColumns" }, fn = function(_, state, ctx)
    local across = Selectors:Call("decorQuests.zoneTileColumns", state, ctx)
    return math.floor((P.TILES_WIDTH - P.TILES_GUTTER - (across - 1) * S.TILE_GAP) / across)
end })
_ofZone("zoneTileHeight", S.TILE_MIN, {
    calls = { "decorQuests.zoneTileColumns", "decorQuests.zoneFootHeight", "decorQuests.menusOpen" },
    fn = function(zone, state, ctx)
        local lines = math.ceil(#zone.decor / Selectors:Call("decorQuests.zoneTileColumns", state, ctx))
        local room = P.ROOM - S.TILES_TOP - S.TILES_FOOT - Selectors:Call("decorQuests.zoneFootHeight", state, ctx) - QM.BarHeight(state, ctx)
        local tall = math.floor(room / math.max(1, math.min(2, lines))) - S.TILE_GAP   -- past two rows it scrolls
        return math.max(S.TILE_MIN, math.min(#zone.decor == 1 and S.TILE_MOST_ALONE or S.TILE_MOST, tall))
    end,
})
_ofZone("zoneTiles", {}, {
    memoized = true, reads = { "session.resolvers.catalog.tick", "account.collection.ownedDecorIDs" }, calls = { "decorQuests.zonePick" },   -- a picture is the catalog's: a new list repaints them
    fn = function(zone, state, ctx)
        local pick, out = Selectors:Call("decorQuests.zonePick", state, ctx), {}
        for i, m in ipairs(zone.decor) do
            out[i] = { key = "t:" .. m.decorID, decorID = m.decorID, itemID = m.itemID, name = m.name, isPicked = m == pick.m,
                       isOwned = state.account.collection.ownedDecorIDs[m.decorID] == true }
        end
        return out
    end,
})
_ofZone("zoneScene", nil, {
    memoized = true, calls = { "decorQuests.zoneFootHeight" },
    fn = function(zone, state, ctx)
        local m = zone.decor[1]
        return { color = C.DQ_ROOM_LIGHT[m and m.exps[1] or QM.UNKNOWN_EXP], isRoom = true,
                 foot = Selectors:Call("decorQuests.zoneFootHeight", state, ctx), board = P.BOARD }   -- exception(nullable): a zone with nothing to earn
    end,
})
