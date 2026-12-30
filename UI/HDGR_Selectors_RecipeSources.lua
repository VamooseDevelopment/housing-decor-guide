-- HDGR_Selectors_RecipeSources.lua
-- ============================================================================
-- What Recipe Sources is made of: every decor recipe (HDGR_DecorDB) with where it is learned
-- (StaticData.RecipeSources), and every teacher those sources name. The screen's filters and
-- its list are HDGR_Selectors_RecipeFilters.lua, its two pages HDGR_Selectors_RecipePages.lua;
-- what the three share is HDG.RecipeModels, at the foot of this file.
--
-- A generic trainer source ("any Classic Alchemy trainer") resolves to TrainersDB's NPCs for
-- the player's faction (session.identity.factionGroup) here, at selector time.

HDG = HDG or {}
local Selectors = HDG.Selectors

local UI_PATH = "session.ui.recipeSources"

-- session.identity.factionGroup is already the data's side code (SessionIdentity stamps
-- "A" / "H" / "N"); only A and H have another faction to dim.
local SIDE_CODE = { A = "A", H = "H" }

local function _kindLabel(kind)
    return HDG.Locale:Get("RS_KIND_" .. kind:upper())
end

local function _byName(a, b)
    if a.name ~= b.name then return a.name < b.name end
    return a.itemID < b.itemID
end

local function _coords(x, y)
    return string.format("%.1f, %.1f", x, y)
end

-- ============================================================================
-- State mirrors
-- ============================================================================

for _, key in ipairs({ "viewMode", "searchQuery", "ticks", "unlearned", "inCurrentZone", "menusOpen", "collapsed",
                       "selectedItemID", "selectedPlaceKey", "selectedTeacherKey", "selectedTeachItemID" }) do
    Selectors:DefinePath("recipeSources." .. key, UI_PATH .. "." .. key)
end

Selectors:Register("recipeSources.isViewMode_recipe", {
    calls = { "recipeSources.viewMode" },
    fn = function(state, ctx) return Selectors:Call("recipeSources.viewMode", state, ctx) == "recipe" end,
})
Selectors:Register("recipeSources.isViewMode_teacher", {
    calls = { "recipeSources.viewMode" },
    fn = function(state, ctx) return Selectors:Call("recipeSources.viewMode", state, ctx) == "teacher" end,
})

-- ============================================================================
-- Recipe models: one per DecorDB recipe, its sources resolved to places
-- ============================================================================
-- place  = { key, name, nameEn, zone, zoneText, mapID, x, y, side ("A"/"H"/"N"), npcID, note, other }
--          key names the teacher: the NPC when there is one, else name + zone.
--          name / zoneText are what the player reads, in the client's language;
--          nameEn / zone are the data's English, and zone is the filter key.
--          other = a vendor or trainer of the opposite faction (listed last, never pinned).
-- source = { kind, label, who, zone, zoneText, side, places, generic, tier, costText,
--            costKeys, factionID, minRep, repName, questID, notes, other }
--          other = a vendor or named trainer whose one place is the opposite faction's;
--          a recipe lists those sources after the ones the player can use.

-- Is a place's side usable by the player? A nil code means no faction to judge by.
local function _isMine(side, code)
    if code == nil then return true end   -- exception(nullable): factionGroup is "" before SESSION_IDENTITY_SET and "Neutral" for an unaligned pandaren
    return side == "N" or side == code
end

local function _placeKey(npcID, name, zone)
    if npcID then return "npc:" .. npcID end
    return "at:" .. name .. "|" .. (zone or "")   -- exception(optional): drop/discovery sources name no zone
end

-- A zone in the client's language, for display (the English name stays the key).
local function _zoneText(zone)
    return zone and HDG.ZoneNameResolver:Localize(zone)   -- exception(optional): a drop names no zone
end

-- An NPC's name in the client's language; English until the client has it.
local function _npcName(npcID, nameEn)
    return (HDG.NPCNameResolver:ResolveName(npcID, nameEn))
end

-- A place's name as the player reads it: an NPC's in the client's language, anything else as
-- the data has it. The models keep English names, so a name arriving rebuilds only what shows
-- names (memory playbook, 2026-10-26: 1,566 KB a name offline). A selector calling this reads
-- session.npcNames.names (NPCNameResolver's facade contract).
local function _placeName(p)
    if p.npcID then return _npcName(p.npcID, p.nameEn) end
    return p.name
end

-- One models build shares its places and place lists across recipes: b = { code (the
-- player's faction code), places, lists, visits }. "Any Classic Alchemy trainer" on 20
-- recipes was 20 copies of every such trainer's place (529 place tables for 177 places;
-- memory playbook, 2026-10-26). Shared tables are read, never written, after the build.
-- Vendor and trainer keys stay apart: one NPC can be both, at two spots.
local function _sharedPlace(b, key, make)
    local place = b.places[key]
    if not place then
        place = make()
        b.places[key] = place
    end
    return place
end

local function _vendorPlace(npcID, b)
    return _sharedPlace(b, "v:" .. npcID, function()
        local v = HDG.StaticData.VendorAugment:Get(npcID)   -- strict: test_recipe_sources pins every vendor source into the augment
        return { key = _placeKey(npcID), name = v.name, nameEn = v.name,
                 zone = v.zone, zoneText = _zoneText(v.zone), mapID = v.mapID,
                 x = v.x, y = v.y, side = v.faction, npcID = npcID, note = v.note, other = not _isMine(v.faction, b.code) }
    end)
end

local function _trainerPlace(p, b)
    return _sharedPlace(b, "t:" .. p.npcID, function()
        return { key = _placeKey(p.npcID), name = p.name, nameEn = p.name,
                 zone = p.zone, zoneText = _zoneText(p.zone), x = p.x, y = p.y,
                 mapID = HDG.ZoneNameResolver.ZONE_MAP_IDS[p.zone],   -- exception(nullable): curated table; a zone it lacks maps nowhere
                 side = p.side, npcID = p.npcID, note = p.note, other = not _isMine(p.side, b.code) }
    end)
end

-- A named trainer's TrainersDB record. The build names trainers out of TrainersDB,
-- so a miss is drift between the two files.
local function _namedTrainer(places, npcID)
    for _, p in ipairs(places) do
        if p.npcID == npcID then return p end
    end
    error(("Recipe Sources: trainer %s is not in TrainersDB for its tier"):format(tostring(npcID)))
end

-- Places or sources, the player's faction's first and the other faction's after, each
-- in data order. Reorders the list in place.
local function _otherLast(items)
    local other, n = {}, 0
    for _, it in ipairs(items) do
        if it.other then other[#other + 1] = it else n = n + 1; items[n] = it end
    end
    for i, it in ipairs(other) do items[n + i] = it end
    return items
end

-- A tier's trainers, your faction's first, then the other faction's: one list
-- per (profession, tier) for the build.
local function _anyTrainerPlaces(places, b, listKey)
    local list = b.lists[listKey]
    if list then return list end
    list = {}
    for _, p in ipairs(places) do list[#list + 1] = _trainerPlace(p, b) end
    b.lists[listKey] = _otherLast(list)
    return list
end

-- A shared list's places your faction can visit, filtered once for the build.
local function _visitList(b, list)
    local visit = b.visits[list]
    if visit then return visit end
    visit = {}
    for _, p in ipairs(list) do
        if not p.other then visit[#visit + 1] = p end
    end
    b.visits[list] = visit
    return visit
end

-- A source with one NPC takes that NPC's name, zone and side; its one-place list is shared.
local function _setSinglePlace(s, b, listKey, p)
    local list = b.lists[listKey]
    if not list then
        list = { p }
        b.lists[listKey] = list
    end
    s.places, s.who, s.zone, s.zoneText, s.side, s.other = list, p.name, p.zone, p.zoneText, p.side, p.other
end

local function _resolveTrainer(s, src, prof, b)
    local places = HDG.StaticData.Trainers:GetPlaces(prof, src.tier)
    if src.npcID then
        _setSinglePlace(s, b, "t:" .. src.npcID, _trainerPlace(_namedTrainer(places, src.npcID), b))
        return
    end
    s.generic = true
    s.places = _anyTrainerPlaces(places, b, prof .. "|" .. src.tier)
    s.visit = _visitList(b, s.places)
    s.who = HDG.Locale:Get("RS_ANY_TRAINER"):format(src.tier)
end

local function _resolveOther(s, src)
    s.who  = src.name or s.label   -- exception(optional): an auction-house source carries no name
    s.zone = src.zone              -- exception(optional): most drops name no zone
    s.zoneText = _zoneText(src.zone)
    s.places = { { key = _placeKey(nil, s.who, src.zone), name = s.who, nameEn = s.who,
                   zone = src.zone, zoneText = s.zoneText } }
end

-- Price keys (Format.CostKey) the source charges, for the Price menu.
local function _costKeys(src)
    local keys = {}
    if src.copper then keys[HDG.Format.CostKey({ currencyID = HDG.Constants.CURRENCY_GOLD })] = true end  -- exception(optional): a source priced only in currencies or items has no copper
    for _, c in ipairs(src.currency or {}) do  -- exception(optional): a gold-only or free source has no currency list
        local e = (c[1] == "i") and { itemID = c[2] } or { currencyID = c[2] }
        keys[HDG.Format.CostKey(e)] = true
    end
    return keys
end

local function _buildSource(src, prof, b)
    local s = { kind = src.kind, label = _kindLabel(src.kind), tier = src.tier,
                costText = HDG.Format.FormatRecipeCost(src), costKeys = _costKeys(src),
                factionID = src.factionID, minRep = src.minRep, questID = src.questID, notes = src.notes,
                recipeItem = src.recipeItem }   -- an auction source's item: what Auctionator searches for
    if src.factionID then  -- exception(optional): most sources carry no rep gate
        s.repName = HDG.Constants.REP_FACTIONS[src.factionID].name   -- strict: Phase 1 added every augment faction
    end
    if src.kind == "vendor" then
        _setSinglePlace(s, b, "v:" .. src.npcID, _vendorPlace(src.npcID, b))
    elseif src.kind == "trainer" then
        _resolveTrainer(s, src, prof, b)
    else
        _resolveOther(s, src)
    end
    return s
end

-- The places a source sends this player: none for the other faction's vendor or named
-- trainer, a generic trainer's own faction's only (filtered once, at the build). Callers
-- only read the list.
local NO_PLACES = {}
local function _visitPlaces(s)
    if s.other then return NO_PLACES end
    return s.visit or s.places   -- exception(optional): only a generic trainer source carries a visit list
end

-- A source's "who" as shown: a vendor's or named trainer's NPC by _placeName, else its label.
local function _sourceWho(s)
    if not s.generic and s.places[1].npcID then return _placeName(s.places[1]) end
    return s.who
end

-- "you" / "alt" / "none", from recipes.knowledge.
local function _knownState(knowledge, itemID)
    if knowledge.mine[itemID] then return "you" end
    if knowledge.alts[itemID] then return "alt" end
    return "none"
end

local function _indexSource(m, s, words)
    m.kinds[s.kind] = true
    if s.repName then m.reps[s.repName] = true end
    for key in pairs(s.costKeys) do m.curs[key] = true end
    words[#words + 1] = s.who
    -- Search matches the English names here; recipeSources.npcSearch adds the client's.
    for _, p in ipairs(_visitPlaces(s)) do
        if p.zone then
            m.zones[p.zone] = true
            words[#words + 1] = p.zone
            words[#words + 1] = p.zoneText
        end
        words[#words + 1] = p.nameEn
    end
end

-- How it is learned, in a word or two: "Vendor", "3 vendors", "Drop, auction".
local MANY = { vendor = "RS_N_VENDORS", trainer = "RS_N_TRAINERS" }
local function _howText(m)
    local seen, labels = {}, {}
    for _, s in ipairs(m.sources) do
        if not seen[s.kind] then
            seen[s.kind] = true
            local label = s.kind == "auction" and HDG.Locale:Get("RS_KIND_AUCTION_SHORT") or s.label
            labels[#labels + 1] = #labels == 0 and label or label:lower()
        end
    end
    if #labels == 0 then return HDG.Locale:Get("RS_KIND_NONE") end
    if #labels > 1 then return table.concat(labels, ", ") end
    local kind = m.sources[1].kind
    if #m.sources > 1 and MANY[kind] then return HDG.Locale:Get(MANY[kind]):format(#m.sources) end
    return m.sources[1].label
end

local function _indexModel(m)
    m.kinds, m.zones, m.reps, m.curs = {}, {}, {}, {}
    local words = { m.name, m.profession, m.expansion, m.notes or "" }   -- exception(optional): most recipes carry no notes
    for _, s in ipairs(m.sources) do _indexSource(m, s, words) end
    if #m.sources == 0 then m.kinds.none = true end
    m.title  = (m.name .. " " .. m.profession):lower()   -- By Teacher's search: what they teach, not where else it is learned
    m.search = table.concat(words, " "):lower()
    m.how    = _howText(m)
end

local function _buildModel(entry, b)
    local aug = HDG.StaticData.RecipeSources:Get(entry.itemID)   -- exception(nullable): a recipe the last harvest did not cover
    local m = { itemID = entry.itemID, spellID = entry.spellID, profession = entry.profession,
                name = HDG.Format.LocalItemName(entry.itemID, entry.name),
                expansion = HDG.Expansion.FromSkillLine(entry.expansion) or "?",   -- exception(nullable): an unrecognised skill line shows "?"
                skillLine = entry.expansion, sources = {} }
    if aug then
        m.skill, m.notes = aug.skill, aug.notes
        for _, src in ipairs(aug.sources) do
            m.sources[#m.sources + 1] = _buildSource(src, entry.profession, b)
        end
        _otherLast(m.sources)
    end
    _indexModel(m)
    return m
end

-- The trainers of the skill line each recipe needs, keyed "<profession>|<tier>": your
-- faction's and both factions', as a generic trainer source lists them in By Teacher.
-- label is the recipe's skill line ("Draenor Tailoring").
local function _tierTrainers(list, b)
    local out = {}
    for _, m in ipairs(list) do
        local key = m.profession .. "|" .. m.expansion
        if not out[key] then
            local places = HDG.StaticData.Trainers:GetPlaces(m.profession, m.expansion) or {}   -- exception(nullable): "?" or a tier TrainersDB lacks has no trainers
            local mine = _visitList(b, _anyTrainerPlaces(places, b, key))
            out[key] = { prof = m.profession, tier = m.expansion, label = m.skillLine, places = mine }
        end
    end
    return out
end

-- { list (by name), byItem, tierTrainers }. Rebuilt when item names or the faction change.
-- NPC names stay English here (_placeName resolves them where they show), and who knows a
-- recipe stays off the models too: the selectors that show it look it up in
-- recipes.knowledge, so learning a recipe no longer rebuilds all 346 (memory playbook: keep
-- the stable part memoized, add the volatile part on top; 1,740 KB a learn offline).
Selectors:Register("recipeSources.models", {
    memoized = true,
    reads = { "session.resolvers.staticData.tick", "session.itemNames.names", "session.identity.factionGroup" },
    fn = function(state)
        local code  = SIDE_CODE[state.session.identity.factionGroup]   -- exception(nullable): "" before identity, "N" unaligned
        local b = { code = code, places = {}, lists = {}, visits = {} }
        local list, byItem = {}, {}
        for _, entry in pairs(HDG.StaticData.Recipes:GetAll()) do
            if entry.itemID then
                local m = _buildModel(entry, b)
                list[#list + 1] = m
                byItem[m.itemID] = m
            end
        end
        table.sort(list, _byName)
        return { list = list, byItem = byItem, tierTrainers = _tierTrainers(list, b) }
    end,
})

-- The names a recipe's NPCs go by in the client's language where they differ from the
-- English ones the models search, lowercased; nil when none differ (every name on an English
-- client). Names arrive after the models are built, so they are searched on top.
local function _localNames(m)
    local words = {}
    for _, s in ipairs(m.sources) do
        for _, p in ipairs(_visitPlaces(s)) do
            local shown = p.npcID and _npcName(p.npcID, p.nameEn)
            if shown and shown ~= p.nameEn then words[#words + 1] = shown end
        end
    end
    if #words == 0 then return nil end
    return table.concat(words, " "):lower()
end

Selectors:Register("recipeSources.npcSearch", {
    memoized = true,
    reads = { "session.npcNames.names" },
    calls = { "recipeSources.models" },
    fn = function(state, ctx)
        local out = {}
        for _, m in ipairs(Selectors:Call("recipeSources.models", state, ctx).list) do out[m.itemID] = _localNames(m) end
        return out
    end,
})

-- ============================================================================
-- This character's professions, and how many recipes of each are known
-- ============================================================================

-- The player's scanned professions by English name, for the "mine" member of the set.
local function _myProfessions(state)
    local char = state.account.characters[state.session.identity.charKey]   -- exception(nullable): char record may not exist yet
    if not char then return {} end
    return HDG.Profession.NamesOf(char)
end

-- [profession] = { known, total } over every recipe, for the group headers.
Selectors:Register("recipeSources.profStats", {
    memoized = true,
    calls = { "recipeSources.models", "recipes.knowledge" },
    fn = function(state, ctx)
        local out, K = {}, Selectors:Call("recipes.knowledge", state, ctx)
        for _, m in ipairs(Selectors:Call("recipeSources.models", state, ctx).list) do
            local s = out[m.profession] or { known = 0, total = 0 }
            s.total = s.total + 1
            if _knownState(K, m.itemID) ~= "none" then s.known = s.known + 1 end
            out[m.profession] = s
        end
        return out
    end,
})

-- ============================================================================
-- Teachers (By Teacher list + teacher detail)
-- ============================================================================
-- teacher = { key, who, zone, mapID, x, y, side, npcID, kind, isNpc, recipes, exps, tiers, skillLines }
--   recipes = { { model, source } } (one per recipe), tiers = the (profession, tier)
--   pairs a trainer serves, for its alts-needing-training line. skillLines = the
--   skill lines a trainer is listed for, for one who teaches no decor recipe. search =
--   the name, as shown and in English, and the zone, lowercased.

local function _newTeacher(place, kind)
    return { key = place.key, who = _placeName(place), zone = place.zone, zoneText = place.zoneText, mapID = place.mapID,
             x = place.x, y = place.y, side = place.side, npcID = place.npcID, note = place.note, kind = kind,
             isNpc = kind == "vendor" or kind == "trainer",
             search = table.concat({ _placeName(place), place.nameEn, place.zone or "", place.zoneText or "" }, " "):lower(),   -- exception(optional): a drop names no zone
             recipes = {}, seen = {}, exps = {}, tiers = {}, skillLines = {} }
end

local function _teacherAt(acc, place, kind)
    local t = acc.byKey[place.key]
    if not t then
        t = _newTeacher(place, kind)
        acc.byKey[place.key] = t
        acc.list[#acc.list + 1] = t
    end
    return t
end

local function _addTeacher(acc, place, s, m)
    local t = _teacherAt(acc, place, s.kind)
    if not t.seen[m.itemID] then
        t.seen[m.itemID] = true
        t.recipes[#t.recipes + 1] = { model = m, source = s }
    end
    t.exps[m.expansion] = true
    if s.kind == "trainer" then t.tiers[m.profession .. "|" .. s.tier] = { prof = m.profession, tier = s.tier } end
end

-- A trainer of a skill line some recipe needs (Vamoose, 2026-10-26): listed even when
-- they teach no decor recipe (the vendor-sold Draenor recipes need Draenor Tailoring).
-- The tier joins their alts-needing-training line; it groups only a trainer listed for
-- the skill line alone, so a decor teacher keeps the group its recipes give it.
local function _addSkillLineTrainer(acc, place, tt)
    local t = _teacherAt(acc, place, "trainer")
    t.tiers[tt.prof .. "|" .. tt.tier] = { prof = tt.prof, tier = tt.tier }
    t.skillLines[tt.label] = tt.tier
end

local function _addSkillLineTrainers(acc, models, tierTrainers)
    local needed = {}
    for _, m in ipairs(models) do needed[m.profession .. "|" .. m.expansion] = true end
    for key in pairs(needed) do
        for _, p in ipairs(tierTrainers[key].places) do _addSkillLineTrainer(acc, p, tierTrainers[key]) end
    end
    for _, t in ipairs(acc.list) do
        if #t.recipes == 0 then
            for _, tier in pairs(t.skillLines) do t.exps[tier] = true end
        end
    end
end

local function _collectTeachers(models, tierTrainers)
    local acc = { list = {}, byKey = {} }
    for _, m in ipairs(models) do
        for _, s in ipairs(m.sources) do
            for _, p in ipairs(_visitPlaces(s)) do _addTeacher(acc, p, s, m) end
        end
    end
    _addSkillLineTrainers(acc, models, tierTrainers)
    return acc
end

-- Every teacher across all recipes: the teacher detail lists all they teach.
Selectors:Register("recipeSources.allTeachers", {
    memoized = true,
    reads = { "session.npcNames.names" },
    calls = { "recipeSources.models" },
    fn = function(state, ctx)
        local models = Selectors:Call("recipeSources.models", state, ctx)
        return _collectTeachers(models.list, models.tierTrainers)
    end,
})

local function _toLearn(t, K)
    local n = 0
    for _, r in ipairs(t.recipes) do
        if _knownState(K, r.model.itemID) == "none" then n = n + 1 end
    end
    return n
end

-- ============================================================================
-- Trainer extras: the alts needing training and the top decor crafter
-- ============================================================================

-- A profession's decor recipe count: its cells' totals (alts.decorRecipeIndex) summed.
local function _sumProfBucketTotal(profBucket)
    local total = 0
    for _, cell in pairs(profBucket) do total = total + cell.total end
    return total
end

-- Known decor recipes for one (char, prof) across the profBucket cells.
local function _countCharKnownInProfBucket(char, profID, profBucket)
    local prof = HDG.Profession.RecordOf(char, profID)
    if not (prof and prof.knownRecipes) then return 0 end   -- exception(nullable): a character without this profession, or one with no scanned recipes
    local known = 0
    for recipeID in pairs(prof.knownRecipes) do
        for _, cell in pairs(profBucket) do
            if cell.recipeSet[recipeID] then
                known = known + 1
                break
            end
        end
    end
    return known
end

-- Who the trainer extras count: hidden alts don't; the character being played does even
-- when hidden, as recipes.knowledge counts its recipes (Vamoose, 2026-10-26).
local function _counts(charKey, char, myKey)
    return not char.hidden or charKey == myKey
end

-- The character knowing the most decor recipes of a profession: (name, knownCount).
local function _findTopCrafterForProf(chars, profID, profBucket, myKey)
    local bestName, bestKnown, bestClass = nil, -1, nil
    for charKey, char in pairs(chars) do
        if _counts(charKey, char, myKey) then
            local known = _countCharKnownInProfBucket(char, profID, profBucket)
            if known > bestKnown then
                bestKnown, bestClass = known, char.classFile
                bestName  = char.name or charKey   -- exception(nullable): a record with no name goes by its key
            end
        end
    end
    return bestName, bestKnown, bestClass
end

-- Top decor crafter per profession: [profName] = { charName, classFile, knownCount, totalCount }.
Selectors:Register("recipeSources.topDecorCrafterByProf", {
    -- One field each of the roster: a reagent or essence snapshot keeps the memo.
    reads = { "account.characters.*.professions", "account.characters.*.hidden", "account.characters.*.name",
              "account.characters.*.classFile", "session.identity.charKey", "session.resolvers.staticData.tick" },
    calls = { "alts.decorRecipeIndex" },
    fn = function(state, ctx)
        local out = {}
        local index = Selectors:Call("alts.decorRecipeIndex", state, ctx)
        local chars, myKey = state.account.characters, state.session.identity.charKey
        for profName, profBucket in pairs(index) do
            local total = _sumProfBucketTotal(profBucket)
            local profID = HDG.Profession.GetByName(profName).id
            local bestName, bestKnown, bestClass = _findTopCrafterForProf(chars, profID, profBucket, myKey)
            if total > 0 and bestName and bestKnown > 0 then
                out[profName] = { charName = bestName, classFile = bestClass, knownCount = bestKnown, totalCount = total }
            end
        end
        return out
    end,
})

-- A char's skill line: the normalized alias first (recipes DB), then the raw expansion name.
local function _charSkillLine(char, profID, expAlias, expName)
    local prof = HDG.Profession.RecordOf(char, profID)
    if not (prof and prof.skillLines) then return nil end   -- exception(nullable): a character without this profession, or one never scanned
    return prof.skillLines[expAlias] or prof.skillLines[expName]   -- exception(nullable): either key, or no line for this tier
end

-- Undertrained = progressed past 0 but not yet capped.
local function _isCharUndertrained(sl)
    return sl and sl.current and sl.max   -- exception(nullable): no skill line, or one without a range
        and sl.current > 0 and sl.current < sl.max
end

-- Undertrained chars for one (profession, expansion): { charName, current, max }[].
-- Counted by the top crafter's rule: hidden alts are left out.
local function _collectUndertrainedChars(chars, profID, expName, myKey)
    local list = {}
    local expAlias = HDG.Expansion.NormalizeAlias(expName) or expName   -- exception(nullable): a TrainersDB tier with no alias
    for charKey, char in pairs(chars) do
        local sl = _counts(charKey, char, myKey) and _charSkillLine(char, profID, expAlias, expName)
        if _isCharUndertrained(sl) then
            list[#list + 1] = { charName = char.name or charKey, classFile = char.classFile, current = sl.current, max = sl.max }   -- exception(nullable): a record with no name goes by its key
        end
    end
    return list
end

-- Chars needing training per (profession, TrainersDB tier): [profName][expName] = list.
Selectors:Register("recipeSources.charsNeedingByProfExp", {
    -- One field each of the roster: a reagent or essence snapshot keeps the memo.
    reads = { "account.characters.*.professions", "account.characters.*.hidden", "account.characters.*.name",
              "account.characters.*.classFile", "session.identity.charKey", "session.resolvers.staticData.tick" },
    fn = function(state)
        local out   = {}
        local chars, myKey = state.account.characters, state.session.identity.charKey
        for profName, profData in pairs(HDG.StaticData.Trainers:GetAll()) do
            local profID, byExp = HDG.Profession.GetByName(profName).id, {}
            for expName in pairs(profData) do
                local list = _collectUndertrainedChars(chars, profID, expName, myKey)
                if #list > 0 then byExp[expName] = list end
            end
            if next(byExp) then out[profName] = byExp end
        end
        return out
    end,
})

-- Alts below cap on any (profession, tier) this trainer serves, deduped by name.
local function _charsNeeding(t, needsBy)
    local out, seen = {}, {}
    for _, pt in pairs(t.tiers) do
        local byExp = needsBy[pt.prof]   -- exception(nullable): no alt below cap in this profession
        for _, c in ipairs(byExp and byExp[pt.tier] or {}) do   -- exception(nullable): none below cap at this tier
            if not seen[c.charName] then seen[c.charName] = true; out[#out + 1] = c end
        end
    end
    table.sort(out, function(a, b) return a.charName < b.charName end)
    return out
end

-- A line naming characters: { text, parts }. The Locale string is formatted with NAME
-- where each name goes, then split, so a translation keeps its own word order. `text` is
-- the plain line; `parts` the same line in pieces for the row factory -- a string in the
-- row's color, { name, classFile } in that character's class color.
local NAME = "\1"
local function _named(formatted, who)
    local parts, plain, k = {}, {}, 0
    for piece in (formatted .. NAME):gmatch("(.-)" .. NAME) do
        if piece ~= "" then parts[#parts + 1], plain[#plain + 1] = piece, piece end
        k = k + 1
        if who[k] then parts[#parts + 1], plain[#plain + 1] = who[k], who[k].name end   -- exception(nullable): the piece after the last name
    end
    return { text = table.concat(plain), parts = parts }
end

-- "Needs training: Gyl 40/100, Ann 12/75".
local function _needsText(needs)
    if #needs == 0 then return nil end
    local pieces, who = {}, {}
    for i, alt in ipairs(needs) do
        pieces[i] = NAME .. string.format(" %d/%d", alt.current, alt.max)
        who[i] = { name = alt.charName, classFile = alt.classFile }
    end
    return _named(HDG.Locale:Get("RS_NEEDS_TRAINING"):format(table.concat(pieces, ", ")), who)
end

local function _topText(t, topByProf)
    for _, pt in pairs(t.tiers) do
        local top = topByProf[pt.prof]   -- exception(nullable): nobody on the account crafts this profession's decor
        if top then
            return _named(HDG.Locale:Get("RS_TOP_CRAFTER"):format(pt.prof, NAME, top.knownCount, top.totalCount),
                { { name = top.charName, classFile = top.classFile } })
        end
    end
    return nil
end

-- A trainer's extras: the alts needing training and the account's top decor
-- crafter. nil for vendors and the rest.
local function _trainerExtras(t, needsBy, topByProf)
    if next(t.tiers) == nil then return nil, nil end
    return _needsText(_charsNeeding(t, needsBy)), _topText(t, topByProf)
end

-- A trainer listed for skill lines alone: "Draenor Tailoring", oldest tier first.
local function _skillLineText(t)
    local labels = {}
    for label in pairs(t.skillLines) do labels[#labels + 1] = label end
    table.sort(labels, function(a, b)
        local ia, ib = HDG.Expansion.GetIndex(t.skillLines[a]), HDG.Expansion.GetIndex(t.skillLines[b])
        if ia ~= ib then return ia < ib end
        return a < b
    end)
    return table.concat(labels, ", ")
end

-- ============================================================================
-- Shared with the list and the pages
-- ============================================================================
-- PlaceName and SourceWho read session.npcNames.names: a selector calling one declares it.

-- By Teacher's group for a teacher: their zone. Places with no one to visit (drops,
-- treasures, discoveries) share one, the last.
local NOBODY = "nobody"
local function _spot(t) return t.isNpc and t.zone or NOBODY end

HDG.RecipeModels = {
    NOBODY = NOBODY, Spot = _spot,
    ByName = _byName, Coords = _coords, KindLabel = _kindLabel,
    PlaceName = _placeName, VisitPlaces = _visitPlaces, SourceWho = _sourceWho,
    KnownState = _knownState, MyProfessions = _myProfessions,
    ToLearn = _toLearn, TrainerExtras = _trainerExtras, SkillLineText = _skillLineText,
}
