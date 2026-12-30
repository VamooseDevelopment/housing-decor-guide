-- HDG.Selectors -- Decor Quests: the quest models, their progress, and the Quest Tracker
-- ============================================================================
-- Every catalog decor a quest rewards (HousingCatalogObserver rows carrying a questID)
-- and the quest line that leads to it (StaticData.DecorQuests). The Decor Quests screen
-- reads them through HDG.QuestModels, at the foot of this file: its filters and lists are
-- HDGR_Selectors_QuestFilters.lua, its pages HDGR_Selectors_QuestPages.lua.
--
-- Done is the WARBAND's (ruling 10-27): a decor reads done once any character finished
-- its decor quest, which unlocks the decor on its vendor for every character. Anything
-- short of that is THIS character's progress -- quests are per character, so an alt
-- walks the chain itself. QuestNameResolver answers done / done on the account / in the
-- log per step, and a step counts only when its gate lets this character take it
-- (session.identity's side, race and class against the step's gate). "Collected" is
-- the account's collection (account.collection.ownedDecorIDs), never a quest flag.
--
-- Three layers, so a quest event does not rebuild the models:
--   decorQuests.models    per decor: its steps for this character (catalog + index +
--                         identity; rebuilt when the catalog's decor change, not their
--                         counts)
--   decorQuests.progress  per decor: steps done, the step to head for, the state
--                         (the quest ticks + the player's picks), in flat maps;
--                         decorQuests.chapters the same per campaign chapter line
--   decorQuests.chains    per chain: its decor and its state, over every decor
-- A model holds only its own steps' questIDs; the decoded lines stay in StaticData's
-- weak cache, and a page decodes the picked decor's line again for its ladder.

HDG = HDG or {}
local Selectors = HDG.Selectors

local UI_PATH = "session.ui.decorQuests"
local TREASURE_SOURCE = "Decor Treasure Hunt"   -- ItemAugment's source name for the neighborhood hunts
local TREASURE_GROUP  = "treasure"              -- the list group (and kind) of those hunts
local UNKNOWN_EXP     = "?"                     -- a decor the catalog tags with no expansion
local SIDE_NAME       = { A = "RS_SIDE_ALLIANCE", H = "RS_SIDE_HORDE" }

local function L(key) return HDG.Locale:Get(key) end

local function _byName(a, b)
    if a.name ~= b.name then return a.name < b.name end
    return a.decorID < b.decorID
end

local _put = HDG.Memo.Put

-- ============================================================================
-- Who a step is for
-- ============================================================================
-- me = { side ("A" / "H" / "N"), raceID, classID } from session.identity.

local function _passes(code, me)
    if code == "" then return true end
    local g = HDG.StaticData.DecorQuests:Gate(code)
    return not g.removed and (g.side == nil or g.side == me.side)
        and (g.races == nil or g.races[me.raceID] == true)
        and (g.classes == nil or g.classes[me.classID] == true)
end

-- A set of class or race IDs as names, sorted: "Evoker", "Dracthyr / Earthen".
local function _names(set, nameOf)
    local out = {}
    for id in pairs(set) do out[#out + 1] = nameOf(id) or ("#" .. id) end   -- exception(nullable): an ID this client cannot name shows its number
    table.sort(out)
    return table.concat(out, " / ")
end

-- The classes a set leaves out, when it holds most of them (11 of 13 reads better as the 2).
local function _classesLeftOut(set)
    local out, n = {}, 0
    for id = 1, HDG.Constants.DQ_CLASS_ID_MAX do
        if set[id] then n = n + 1 else out[id] = true end
    end
    if n * 2 <= HDG.Constants.DQ_CLASS_ID_MAX then return nil end
    return out
end

-- Who a gate is for, when it is not for this character: the other faction when the
-- gate names it, else its classes, else its races ("Alliance", "Evoker"). A class gate
-- that holds most classes names the ones it leaves out, and says so (second return).
local function _whoFor(code, me)
    local g = HDG.StaticData.DecorQuests:Gate(code)
    if g.side and g.side ~= me.side then return L(SIDE_NAME[g.side]), false end
    if g.classes and not g.classes[me.classID] then
        local out = _classesLeftOut(g.classes)
        return _names(out or g.classes, HDG.SessionIdentity.ClassName), out ~= nil
    end
    return _names(g.races, HDG.SessionIdentity.RaceName), false
end

-- "Alliance only", or "Not for Demon Hunter / Evoker" for a class gate named by what it leaves out.
local function _onlyText(m)
    return L(m.whoNot and "DQ_NOT_FOR" or "DQ_ONLY"):format(m.who)
end

-- ============================================================================
-- Models: one per quest decor, its steps for this character
-- ============================================================================
-- model = { decorID, itemID, name, icon, exps, kind, ids, q, twins, lineID, lineName, at, map,
--           questName, side, steps, bc, other, who, whoNot, whyBefore, search, chainKey }
--   exps       every expansion the catalog tags the decor with, oldest first (display names;
--              UNKNOWN_EXP alone when it tags none); exps[1] is the group it lists under.
--              The Expansion filter and its counts match any of them (owner ruling 2026-10-31).
--              No separate field for the first: one more field doubled the hash part of
--              118 of the 320 models, 45 KB held (perf budget, 2026-10-31)
--   (search and npcIDs only on decorQuests.models' list: the tracker's models leave them out)
--   ids        the catalog row's questID: one ID or { ids } (every faction's copy; the
--              warband has done the decor when it has done any of them)
--   q          the decor quest variant this character can take (else the first)
--   twins      the other variants this character can take, or nil (done if any is)
--   at         the decor quest's step in its line (every decor quest is a step of
--              its own line: test_decor_quests_tab pins it on the real index); 1 for
--              a solo quest
--   steps      questIDs this character takes, in order, ending with q
--   bc         [k] = the quest steps[k] is a breadcrumb to, or nil (most ladders hold none);
--              progress leaves out the ones this character no longer needs (_moot)
--   ahead      [k] = steps[k] is a lead-in to a later step of its own line (true / false), on a
--              ladder with a breadcrumb
--   grp        [questID] = the step's any-order group on its line, or nil (most ladders hold none)
--   other      the decor quest is not for this character, or every step before it
--              is not; who names the gate (whoNot: by the classes it leaves out),
--              whyBefore says which of the two
--   chainKey   its By Chain row: "camp:<id>" for a campaign chapter's decor (a campaign
--              is one row), else "L:<lineID>"; absent on a lone quest and a treasure hunt

local function _indexOf(line, q)
    for i = 1, line.n do
        if line.q[i] == q then return i end
    end
    error(("HDG.DecorQuests: quest %d is not a step of its line %q"):format(q, line.name))
end

-- A decor quest's place in the index: lineID, line, at, map, gate. A solo quest has no
-- line and is step 1 of itself; one the index does not know at all has no map and no gate.
local function _locate(q, side)
    local DQ = HDG.StaticData.DecorQuests
    local lineID = DQ:ChainOf(q, side)
    if lineID then
        local line = DQ:Line(lineID)
        local at = _indexOf(line, q)
        return lineID, line, at, DQ:StepMap(line, at, side), line.gate[at]
    end
    local map, gate = DQ:SoloStep(q, side)
    return nil, nil, 1, map or 0, gate or ""   -- exception(nullable): a catalog quest the index does not ship
end

local function _gateOf(q, side)
    local _, _, _, _, gate = _locate(q, side)
    return gate
end

-- The variant to show and its twins: row.questID is one ID or { ids } (the factions'
-- copies). A foreign twin says nothing about this character, so only passing ones count.
local function _variants(questID, me)
    if type(questID) ~= "table" then return questID, nil end
    local q, twins
    for _, id in ipairs(questID) do
        if _passes(_gateOf(id, me.side), me) then
            if q then twins = twins or {}; twins[#twins + 1] = id else q = id end
        end
    end
    return q or questID[1], twins
end

local function _isTreasure(itemID)
    local aug = HDG.StaticData.ItemAugment:Get(itemID)   -- exception(nullable): most decor carries no augment
    local sources = aug and aug.sources                   -- exception(optional): a rep-gate-only augment lists no sources
    if not sources then return false end
    for _, s in ipairs(sources) do
        if s.name == TREASURE_SOURCE then return true end
    end
    return false
end

-- Any-order groups (ruling G, owner 2026-10-27): quests the game hands out together. Their
-- helpers share one table, the file being at Lua's cap of 200 locals.
local Groups = {}

-- Step i of line's any-order group, under its questID.
function Groups.note(m, line, i)
    local g = line.grp and line.grp[i]   -- exception(optional): few lines hold an any-order group
    if not g then return end
    m.grp = m.grp or {}   -- exception(optional): the first grouped step on this ladder
    m.grp[line.q[i]] = g
end

-- Step i of line as the next of m's steps, its group and the quest it is a breadcrumb to.
local function _addStep(m, steps, line, i)
    steps[#steps + 1] = line.q[i]
    Groups.note(m, line, i)
    local leadsTo = line.bc and line.bc[i]   -- exception(optional): few lines hold a breadcrumb
    if not leadsTo then return end
    m.bc, m.ahead = m.bc or {}, m.ahead or {}   -- exception(optional): the first breadcrumb on this ladder
    m.bc[#steps] = leadsTo
    m.ahead[#steps] = line.ahead ~= nil and line.ahead[i] == true   -- exception(optional): few lines hold a lead-in into themselves
end

-- The steps up to the decor quest that this character can take, then the decor quest.
local function _stepsFor(m, line, gate, me)
    local steps = {}
    if line then
        for i = 1, m.at - 1 do
            if _passes(line.gate[i], me) then _addStep(m, steps, line, i) end
        end
    end
    steps[#steps + 1] = m.q
    if line then Groups.note(m, line, m.at) end
    m.steps = steps
    if not _passes(gate, me) then
        m.other = true
        m.who, m.whoNot = _whoFor(gate, me)
    elseif line and m.at > 1 and #steps == 1 then
        m.other, m.whyBefore = true, true
        m.who, m.whoNot = _whoFor(line.gate[1], me)
        m.side = HDG.StaticData.DecorQuests:Gate(line.gate[1]).side   -- exception(nullable): a class's or a race's steps are no faction's
    end
end

local function _zoneName(map)
    if map == 0 then return nil end
    return HDG.ZoneNameResolver:MapName(map)
end

-- The search text and the givers it holds (Search); the tracker's strip of discs (Strip) and
-- its place lines (Place). Helpers in tables:
-- the file is at Lua's cap of 200 locals.
local Search, Strip, Place = {}, {}, {}

-- Whether step i of line shows this character: its gate passes, or it is step keep (a decor's
-- own quest, shown whatever its gate).
function Search.shows(line, i, keep, me)
    return i == keep or _passes(line.gate[i], me)
end

-- Calls visit(acc, lineID, line, upTo, keep, me) for each run of steps m's chain searches by:
-- its own line up to its quest, then for a campaign decor this character can take every other
-- chapter on this side, whole -- the campaign is one chain (one row in By Chain, its chapters
-- in any order), and the garrison's own NPCs (Bodrick Grey, Nixxie) start chapters that hold
-- no decor. The other faction's campaign decor keep to their own chapter, as a line's do to
-- their gates. A visit that returns true ends the walk (a match found), and so does eachRun.
function Search.eachRun(m, line, me, visit, acc)
    if visit(acc, m.lineID, line, m.at, m.at, me) then return true end
    if m.kind ~= "chain" or m.other or not m.chainKey:find("^camp:") then return false end
    local DQ = HDG.StaticData.DecorQuests
    for _, ch in ipairs(DQ:ChaptersFor(DQ:ChapterOf(m.lineID).campaign, me.side)) do
        local chapter = DQ:Line(ch[1])
        if ch[1] ~= m.lineID and visit(acc, ch[1], chapter, chapter.n, nil, me) then return true end
    end
    return false
end

-- A run's visit: appends who starts each step of it this character can take, as StepGivers
-- gives them (npcID, an object's or item's name, or false).
function Search.addGivers(out, lineID, line, upTo, keep, me)
    local all = HDG.StaticData.DecorQuests:StepGivers(lineID, upTo, me.side)
    for i = 1, upTo do
        if Search.shows(line, i, keep, me) then out[#out + 1] = all[i] end
    end
end

-- Who starts the steps m's chain shows this character, its own quest last (solo: just that
-- one; a campaign decor: every chapter's too).
function Search.giversOf(m, line, me)
    if not line then
        local start = HDG.StaticData.DecorQuests:SoloStart(m.q, me.side)
        if not start then return {} end   -- exception(nullable): a catalog quest the index does not ship
        return { start.npcID or start.object or start.item or false }   -- exception(optional): a solo step may name nobody
    end
    local out = {}
    Search.eachRun(m, line, me, Search.addGivers, out)
    return out
end

-- A run's visit: whether a step of it this character can take is one the search names
-- (hits: decorQuests.titleHits).
function Search.runHit(hits, _, line, upTo, keep, me)
    for i = 1, upTo do
        if hits[line.q[i]] and Search.shows(line, i, keep, me) then return true end
    end
    return false
end

-- Whether the search names a step m's chain shows this character (its quests' enUS names,
-- the index's titles): walked per query, not held in m.search -- Twilight Highlands' 243
-- titles would sit in every one of its decor's.
function Search.stepHit(m, f)
    if not m.lineID or next(f.titleHits) == nil then return false end
    return Search.eachRun(m, HDG.StaticData.DecorQuests:Line(m.lineID), f.me, Search.runHit, f.titleHits)
end

-- The search text: the decor, its chain and quest, the zone, and who starts each step in
-- English, each giver once (decorQuests.npcSearch adds the NPCs' names in the client's
-- language, by m.npcIDs).
function Search.text(m, givers)
    local words = { m.name, m.lineName or "", m.questName or "", _zoneName(m.map) or "" }   -- exception(optional): solo decor have no line, uncatalogued quests no name, maps no zone
    local seen = {}
    m.npcIDs = {}
    for _, g in ipairs(givers) do
        if g and not seen[g] then
            seen[g] = true
            if type(g) == "number" then
                m.npcIDs[#m.npcIDs + 1] = g
                g = HDG.StaticData.DecorQuests:NpcName(g)
            end
            words[#words + 1] = g
        end
    end
    return Search.fold(table.concat(words, " "))
end

local function _chainKey(lineID)
    local at = HDG.StaticData.DecorQuests:ChapterOf(lineID)
    if at then return "camp:" .. at.campaign.id end
    return "L:" .. lineID
end

-- The decor's expansions as display names, oldest first (the model's exps). One
-- shared list per stored value: every model of a rebuild holding its own copy
-- cost 18 KB held (perf budget, 2026-10-31). Read it, never write it.
local UNKNOWN_EXPS = { UNKNOWN_EXP }
local _expsByValue = {}
local function _expsOf(row)
    if not row.expansion then return UNKNOWN_EXPS end   -- exception(nullable): a decor the catalog tags with no expansion
    local out = _expsByValue[row.expansion]
    if out then return out end
    out = {}
    for i, name in ipairs(HDG.Expansion.Members(row.expansion)) do
        out[i] = HDG.Expansion.GetFull(name) or UNKNOWN_EXP   -- exception(nullable): a tag name EXPANSION_DATA does not know
    end
    _expsByValue[row.expansion] = out
    return out
end

local function _buildModel(row, me)
    local q, twins = _variants(row.questID, me)
    local lineID, line, at, map, gate = _locate(q, me.side)
    local m = { decorID = row.decorID, itemID = row.itemID, name = row.name, icon = row.iconTexture,
                exps = _expsOf(row),
                ids = row.questID, q = q, twins = twins, lineID = lineID, at = at, map = map, questName = row.quest, other = false,
                lineName = line and line.name,   -- exception(nullable): a solo quest has no line
                side = HDG.StaticData.DecorQuests:Gate(gate).side }
    m.kind = (_isTreasure(row.itemID) and TREASURE_GROUP) or (lineID and "chain") or "single"
    if m.kind == "chain" then m.chainKey = _chainKey(lineID) end
    m.repeats = HDG.StaticData.DecorQuests:Repeat(q)   -- exception(nullable): most decor quests are done once
    _stepsFor(m, line, gate, me)
    return m, line
end

-- Two decor of one chain in the order its quests give them: by chapter, then by quest.
local function _byGiven(a, b)
    local chapterA, chapterB = HDG.StaticData.DecorQuests:ChapterOf(a.lineID), HDG.StaticData.DecorQuests:ChapterOf(b.lineID)
    local ia, ib = chapterA and chapterA.index or 0, chapterB and chapterB.index or 0   -- exception(nullable): a line is in no campaign
    if ia ~= ib then return ia < ib end
    if a.at ~= b.at then return a.at < b.at end
    return a.name < b.name
end

-- [chainKey] = { models }, in the order the chain gives them.
local function _byChain(list)
    local out = {}
    for _, m in ipairs(list) do
        if m.chainKey then
            out[m.chainKey] = out[m.chainKey] or {}
            table.insert(out[m.chainKey], m)
        end
    end
    for _, ms in pairs(out) do table.sort(ms, _byGiven) end
    return out
end

-- Who is looking: the side, race and class a step's gate is read against.
local function _meOf(state)
    local id = state.session.identity
    return { side = id.factionGroup, raceID = id.raceID, classID = id.classID }
end

Selectors:Register("decorQuests.models", {
    memoized = true,
    reads = { "session.catalog.itemCount", "session.resolvers.staticData.tick",
              "session.identity.factionGroup", "session.identity.raceID", "session.identity.classID" },
    fn = function(state)
        local me = _meOf(state)
        local list, byDecor = {}, {}
        for _, row in pairs(HDG.HousingCatalogObserver.byDecorID) do   -- exception(false-positive): the tick moves with counts, which no model holds; itemCount moves with the decor
            if row.questID then
                local m, line = _buildModel(row, me)
                -- Only the list searches: the tracker builds its models from the rows Track
                -- saved, without the search text (review section 5), and its zone list
                -- from the catalog rows that may start there (decorQuests.zoneStarts).
                m.search = Search.text(m, Search.giversOf(m, line, me))
                list[#list + 1] = m
                byDecor[m.decorID] = m
            end
        end
        table.sort(list, _byName)
        return { list = list, byDecor = byDecor, byChain = _byChain(list), me = me }
    end,
})

-- "You have 3" for a repeatable's model: a function, so the rows and the page ask for the
-- ones they show and a count rebuilds no model.
Selectors:Register("decorQuests.haveText", {
    reads = { "session.resolvers.catalog.tick", "account.config.locale" },
    fn = function()
        return function(m) return L("DQ_HAVE_N"):format(HDG.HousingCatalogObserver:OwnedTotal(m.itemID)) end
    end,
})

-- ============================================================================
-- Progress, per decor, in flat maps keyed by decorID
-- ============================================================================
-- state[d] = "done" (the warband's, and collected) | "missing" (the warband's, but not in the
-- collection: it counts as To do, ruling 10-26) | "other" | "progress" | "new"; for all but the other
-- faction's decor also here[d] (this character finished it), nDone[d] (this character's
-- steps done), cur[d] (the step to head for: the player's pick, else the step after the
-- last done one; 0 = none, a done decor until a pick) and left[d] (the steps this
-- character has not done, skipped ones too, so nDone + left = all). steps[d] = the steps
-- those count, every decor's: m.steps less the breadcrumbs this character no longer
-- needs (_moot), m.steps itself when none is.

local function _decorDone(m)
    if HDG.QuestNameResolver:IsComplete(m.q) then return true end
    for _, id in ipairs(m.twins or {}) do   -- exception(optional): most decor quests have no twin
        if HDG.QuestNameResolver:IsComplete(id) then return true end
    end
    return false
end

-- Over the steps before the decor quest: how many are done, the last done one, and
-- whether any is in the log.
local function _countSteps(steps)
    local nDone, lastDone, inLog = 0, 0, false
    for i = 1, #steps - 1 do
        local q = steps[i]
        if HDG.QuestNameResolver:IsComplete(q) then
            nDone, lastDone = nDone + 1, i
        elseif HDG.QuestNameResolver:IsOnQuest(q) then
            inLog = true
        end
    end
    return nDone, lastDone, inLog
end

-- A ladder's pick ("d:<decorID>" | "k:<lineID>") is the quest the player marked Next, never
-- its place: the ladder drops lead-ins as they go moot, and a place slid onto the quest
-- after it (review B1, 10-29). Its helpers share one table (the file's 200-local cap).
local Pick = {}

-- The picked quest: the tracker's, saved with what it follows, else this session's; nil = none.
function Pick.of(key, picks, tracked)
    local saved = tracked and tracked.picks[key]   -- exception(nullable): nothing tracked, or no pick on this ladder
    return saved or picks[key]                     -- exception(nullable): most ladders have no pick
end

-- What this character tracks (account.decorQuests.tracked[charKey]), or nil.
Selectors:Register("decorQuests.tracked", {
    reads = { "account.decorQuests.tracked", "session.identity.charKey" },
    fn = function(state)
        local charKey = HDG.SessionIdentity.GetCharKey(state)
        if not charKey then return nil end   -- exception(nullable): identity resolves after the first paint
        return state.account.decorQuests.tracked[charKey]   -- exception(nullable): nothing tracked
    end,
})

local function _newProgress() return { state = {}, here = {}, nDone = {}, cur = {}, left = {}, steps = {} } end

-- A breadcrumb this character no longer needs: not done here, and it is on the quest the
-- breadcrumb leads to or has done it (ruling 10-27), or -- `past`, a lead-in into its own
-- line further on -- it did a step before it on its road (ruling F, 10-27: a way into the
-- line, not a stop on it). It drops out of the ladder and the count; done, it counts like
-- any step.
local function _moot(q, leadsTo, past)
    if not leadsTo or HDG.QuestNameResolver:IsComplete(q) then return false end   -- exception(optional): most steps are no breadcrumb
    return past or HDG.QuestNameResolver:IsComplete(leadsTo) or HDG.QuestNameResolver:IsOnQuest(leadsTo)
end

-- This character did a step before step i of line on its road (a step it takes).
local function _doneBefore(line, i, me)
    for j = 1, i - 1 do
        if _passes(line.gate[j], me) and HDG.QuestNameResolver:IsComplete(line.q[j]) then return true end
    end
    return false
end

-- Step i of a line is one this character takes now: its gate passes, and it is no breadcrumb
-- _moot leaves out.
local function _takes(line, i, me)
    local past = line.ahead ~= nil and line.ahead[i] == true and _doneBefore(line, i, me)   -- exception(optional): few lines hold a lead-in into themselves
    return _passes(line.gate[i], me) and not _moot(line.q[i], line.bc and line.bc[i], past)   -- exception(optional): few lines hold a breadcrumb
end

-- m's steps for this character now: m.steps without the breadcrumbs _moot leaves out
-- (m.steps are the ones it takes, so `past` = one before k is done).
local function _liveSteps(m)
    if not m.bc then return m.steps end   -- exception(optional): few ladders hold a breadcrumb
    local out, past = {}, false
    for k, q in ipairs(m.steps) do
        if not _moot(q, m.bc[k], past and m.ahead[k]) then out[#out + 1] = q end   -- exception(nullable): bc and ahead are sparse
        past = past or HDG.QuestNameResolver:IsComplete(q)
    end
    return out
end

-- The decor quest is done (by the warband), collected or not.
local function _questDone(s) return s == "done" or s == "missing" end

-- A decor quest the game lets you do again ("daily" | "repeatable", the index's repeats): each
-- turn-in gives another copy, so it is never done (owner 10-29). No quest flags, the character's
-- or the warband's: the copies owned say it all. Its state is "progress" while the quest is in
-- the log, else "new"; never "done" or "missing", so every finished-quest reader passes it by.
-- Helpers in a table: the file is at Lua's 200-local cap.
-- GROUP: the list group (By Decor and By Chain) they all sit in, first. NOTE / TRK: per kind
-- (the index's repeats), the screen's note and the tracker's line with its tone (a plain
-- repeatable has none; a daily warns, the Full mockup).
local Repeats = { GROUP = "repeat",
    NOTE = { daily = "DQ_REPEAT_DAILY_NOTE", missive = "DQ_REPEAT_MISSIVE_NOTE", repeatable = "DQ_REPEAT_NOTE" },
    TRK  = { daily = { "DQ_TRK_DAILY", "warn" }, missive = { "DQ_TRK_MISSIVE", "text" } } }

-- The quest of the decor's in this character's log: its own, or a twin this character can also
-- take (the Trellis's Assault and its missive); nil when neither is.
function Repeats.logged(m)
    if HDG.QuestNameResolver:IsOnQuest(m.q) then return m.q end
    for _, id in ipairs(m.twins or {}) do   -- exception(optional): most decor quests have no twin
        if HDG.QuestNameResolver:IsOnQuest(id) then return id end
    end
    return nil
end

function Repeats.progress(m, P)
    local d = m.decorID
    P.here[d], P.nDone[d], P.cur[d], P.left[d] = false, 0, 1, #P.steps[d]
    P.state[d] = Repeats.logged(m) and "progress" or "new"
end

-- The first step from `from` to n that isDone(subject, i) says this character has not
-- done, or nil.
local function _openFrom(from, n, isDone, subject)
    for i = from, n do
        if not isDone(subject, i) then return i end
    end
    return nil
end

-- sub = { m, steps }: step i of the live steps is done here (the last is the decor quest).
local function _modelStepDone(sub, i)
    if i == #sub.steps then return _decorDone(sub.m) end
    return HDG.QuestNameResolver:IsComplete(sub.steps[i])
end

function Groups.ofModelStep(sub, i)
    return sub.m.grp and sub.m.grp[sub.steps[i]]   -- exception(optional): few ladders hold an any-order group
end

-- Ruling G (owner 2026-10-27): after a step in an any-order group, the group's first other
-- step not done comes next, before anything after the group. nil when step i is in no
-- group, or the rest of it is done: then the step after it. Never i itself: a step just
-- turned in can still read not done (its flag lands after QUEST_TURNED_IN; review B2).
-- groupAt(subject, i) / isDone(subject, i) read step i of the ladder.
function Groups.partner(n, i, groupAt, isDone, subject)
    local g = groupAt(subject, i)
    if not g then return nil end
    for k = 1, n do
        if k ~= i and groupAt(subject, k) == g and not isDone(subject, k) then return k end
    end
    return nil
end

-- Where quest q stands among a ladder's n steps, or nil once it has left the ladder (a
-- lead-in gone moot). ops = { questAt, groupAt, isDone }, each (subject, i) on step i.
function Pick.at(q, n, ops, subject)
    for i = 1, n do
        if ops.questAt(subject, i) == q then return i end
    end
    return nil
end

-- The step a picked quest heads for, or nil (it left the ladder: the natural Next stands).
-- Not done here, it is the pick; on a chain finished here it stands too (a replay: never
-- lock a player out, ruling 10-26). Done on a chain not finished, a finished quest is no
-- step to head for on the way (ruling 10-27): its any-order group's open step comes first
-- (ruling G), else the first step after it not done.
function Pick.headFor(q, n, here, ops, subject)
    local num = Pick.at(q, n, ops, subject)
    if not num or here or not ops.isDone(subject, num) then return num end
    return Groups.partner(n, num, ops.groupAt, ops.isDone, subject) or _openFrom(num + 1, n, ops.isDone, subject)
end

-- A decor's live steps: subject = { m, steps }, steps its quest IDs.
Pick.MODEL = { questAt = function(sub, i) return sub.steps[i] end, groupAt = Groups.ofModelStep, isDone = _modelStepDone }

-- The step after the last done one, or the open one of its any-order group. A subject table
-- only for a ladder with a group: this runs per decor per refresh.
function Pick.after(m, steps, lastDone)
    return (m.grp and lastDone > 0 and Groups.partner(#steps, lastDone, Groups.ofModelStep, _modelStepDone, { m = m, steps = steps }))   -- exception(optional): only ladders with an any-order group carry m.grp
        or (lastDone + 1)
end

-- The step m's ladder heads for with no pick on it; 0 once its quest is done, and for the
-- other faction's.
function Pick.natural(m, P)
    if m.other or _questDone(P.state[m.decorID]) then return 0 end
    if m.repeats then return 1 end
    local steps = P.steps[m.decorID]
    local _, lastDone = _countSteps(steps)
    return Pick.after(m, steps, lastDone)
end

local function _progressOf(m, pick, P, owned)
    local d, steps = m.decorID, _liveSteps(m)
    local n, warband = #steps, HDG.QuestNameResolver:IsCompleteOnAccount(m.ids)
    P.steps[d] = steps
    if m.other then P.state[d] = warband and "done" or "other"; return end
    if m.repeats then return Repeats.progress(m, P) end
    local here = _decorDone(m)
    local nDone, lastDone, inLog = _countSteps(steps)
    if here then
        nDone, lastDone = nDone + 1, n
    else
        inLog = inLog or HDG.QuestNameResolver:IsOnQuest(m.q)
    end
    local done = here or warband
    local cur = done and 0 or Pick.after(m, steps, lastDone)
    if pick then cur = Pick.headFor(pick, n, here, Pick.MODEL, { m = m, steps = steps }) or cur end
    P.here[d], P.nDone[d], P.cur[d] = here, nDone, cur
    P.left[d] = n - nDone
    P.state[d] = (done and (owned[d] and "done" or "missing")) or ((nDone > 0 or inLog) and "progress") or "new"
end

Selectors:Register("decorQuests.progress", {
    memoized = true,
    reads = { "session.resolvers.questStatus.tick", "session.resolvers.questLog.tick", UI_PATH .. ".picks",
              "account.collection.ownedDecorIDs" },
    calls = { "decorQuests.models", "decorQuests.tracked" },
    fn = function(state, ctx)
        local picks, tracked = state.session.ui.decorQuests.picks, Selectors:Call("decorQuests.tracked", state, ctx)
        local P, owned = _newProgress(), state.account.collection.ownedDecorIDs
        for _, m in ipairs(Selectors:Call("decorQuests.models", state, ctx).list) do
            _progressOf(m, Pick.of("d:" .. m.decorID, picks, tracked), P, owned)
        end
        return P
    end,
})

-- This character's progress packed for the others' alts block (DQ_ALT_SCANNED):
-- " decorID=d" per decor it finished (skipped steps or not), " decorID=n/N" per decor
-- it has started, " decorID=x" per decor it can't take. nil until the catalog has
-- loaded (no models): a scan then would read as nothing started.
local function _altPart(m, P)
    local d = m.decorID
    if m.other then return d .. "=x" end
    if P.here[d] then return d .. "=d" end
    if P.nDone[d] > 0 then return d .. "=" .. P.nDone[d] .. "/" .. #P.steps[d] end
    return nil
end

Selectors:Register("decorQuests.altProgress", {
    calls = { "decorQuests.models", "decorQuests.progress" },
    fn = function(state, ctx)
        local M = Selectors:Call("decorQuests.models", state, ctx)
        if #M.list == 0 then return nil end   -- exception(nullable): the catalog loads with the main window
        local P, parts = Selectors:Call("decorQuests.progress", state, ctx), {}
        for _, m in ipairs(M.list) do
            local part = _altPart(m, P)
            if part then parts[#parts + 1] = part end
        end
        return " " .. table.concat(parts, " ") .. " "
    end,
})

-- ============================================================================
-- Campaign chapters: this character's progress (quests are per character)
-- ============================================================================
-- [lineID] = { n (steps done), total (steps this character takes), state ("done" |
-- "progress" | "new"), inLog (a step is in the log) } for every chapter line on this character's side, of the
-- campaigns some decor comes from (no decor, no card). A chapter is in progress once a
-- step is done or in the log.

local function _chapterProgress(lineID, me)
    local line, c = HDG.StaticData.DecorQuests:Line(lineID), { n = 0, total = 0 }
    local inLog = false
    for i = 1, line.n do
        if _takes(line, i, me) then
            c.total = c.total + 1
            if HDG.QuestNameResolver:IsComplete(line.q[i]) then
                c.n = c.n + 1
            else
                inLog = inLog or HDG.QuestNameResolver:IsOnQuest(line.q[i])
            end
        end
    end
    c.state = (c.n == c.total and "done") or ((c.n > 0 or inLog) and "progress") or "new"
    c.inLog = inLog
    return c
end

Selectors:Register("decorQuests.chapters", {
    memoized = true,
    reads = { "session.resolvers.questStatus.tick", "session.resolvers.questLog.tick",
              "session.resolvers.staticData.tick" },
    calls = { "decorQuests.models" },
    fn = function(state, ctx)
        local DQ, M, out = HDG.StaticData.DecorQuests, Selectors:Call("decorQuests.models", state, ctx), {}
        for key, ms in pairs(M.byChain) do
            if key:find("^camp:") then
                local c = DQ:ChapterOf(ms[1].lineID).campaign
                for _, ch in ipairs(DQ:ChaptersFor(c, M.me.side)) do out[ch[1]] = _chapterProgress(ch[1], M.me) end
            end
        end
        return out
    end,
})

-- ============================================================================
-- Chains (By Chain): a line's decor, or a campaign's, as one entry
-- ============================================================================
-- [chainKey] = { key, name, ms (every decor of the chain, whatever the filters), exps,
--   state, n, nDone, far (a line's: the decor with the most steps, its ladder),
--   campaign + chapters (a campaign's: its chapter lines on this side) }.
-- The state comes from all the chain's decor, not only the ones the filters let through
-- (the mockup's rule): done once the warband did every one and they are collected, missing
-- (as a decor's) when it did every one but one is not in the collection, other when every
-- one is the other faction's; a line counts steps, a campaign chapters.

local function _chainState(ms, P, started)
    local done, got, other = true, true, true
    for _, m in ipairs(ms) do
        done = done and _questDone(P.state[m.decorID])
        got = got and P.state[m.decorID] == "done"
        other = other and m.other
    end
    if done then return got and "done" or "missing" end
    return (other and "other") or (started and "progress") or "new"
end

-- The decor this character can take with the most steps, else the first.
local function _farthest(ms)
    local far
    for _, m in ipairs(ms) do
        if not m.other and (far == nil or #m.steps > #far.steps) then far = m end
    end
    return far or ms[1]
end

local function _lineEntry(key, ms, P)
    local far, started = _farthest(ms), false
    for _, m in ipairs(ms) do started = started or (not m.other and P.state[m.decorID] ~= "new") end
    return { key = key, name = far.lineName, ms = ms, exps = far.exps, far = far,
             n = #P.steps[far.decorID], nDone = P.nDone[far.decorID] or 0,   -- exception(nullable): the other faction's decor count no steps
             state = _chainState(ms, P, started) }
end

local function _campaignEntry(key, ms, P, chapters, me)
    local DQ = HDG.StaticData.DecorQuests
    local c = DQ:ChapterOf(ms[1].lineID).campaign
    local list, nDone, started = DQ:ChaptersFor(c, me.side), 0, false
    for _, ch in ipairs(list) do
        local cp = chapters[ch[1]]
        if cp.state == "done" then nDone = nDone + 1 end
        started = started or cp.state ~= "new"
    end
    return { key = key, name = c.name, ms = ms, exps = ms[1].exps, campaign = c,
             chapters = list, n = #list, nDone = nDone,
             state = _chainState(ms, P, started) }
end

Selectors:Register("decorQuests.chains", {
    memoized = true,
    calls = { "decorQuests.models", "decorQuests.progress", "decorQuests.chapters" },
    fn = function(state, ctx)
        local M, P = Selectors:Call("decorQuests.models", state, ctx), Selectors:Call("decorQuests.progress", state, ctx)
        local chapters, out = Selectors:Call("decorQuests.chapters", state, ctx), {}
        for key, ms in pairs(M.byChain) do
            if key:find("^camp:") then
                out[key] = _campaignEntry(key, ms, P, chapters, M.me)
            else
                out[key] = _lineEntry(key, ms, P)
            end
        end
        return out
    end,
})

-- ============================================================================
-- The search
-- ============================================================================

-- The names a decor's NPC givers go by in the client's language where the game has given one
-- that differs from the English the models search, lowercased; nil when none does (every
-- name on an English client). Only names already in session.npcNames.names: asking the game
-- for every giver of every decor (1,208 NPCs) would be a burst of lookups.
local function _localGiverNames(m, names)
    local words = {}
    for _, npcID in ipairs(m.npcIDs) do
        local shown = names[npcID]   -- exception(nullable): a name the game hasn't been asked for
        if shown and shown ~= HDG.StaticData.DecorQuests:NpcName(npcID) then words[#words + 1] = shown end
    end
    if #words == 0 then return nil end
    return Search.fold(table.concat(words, " "))
end

Selectors:Register("decorQuests.npcSearch", {
    memoized = true,
    reads = { "session.npcNames.names" },
    calls = { "decorQuests.models" },
    fn = function(state, ctx)
        local out, names = {}, state.session.npcNames.names
        for _, m in ipairs(Selectors:Call("decorQuests.models", state, ctx).list) do
            out[m.decorID] = _localGiverNames(m, names)
        end
        return out
    end,
})

-- The search box: the model's English words, then its givers' names in the client's language
-- (decorQuests.npcSearch, nil where none differ), then its steps' names.
local function _queryPass(m, f)
    if f.query == "" or m.search:find(f.query, 1, true) then return true end
    local localNames = f.npcSearch[m.decorID]   -- exception(nullable): no giver of this decor has a name of its own here
    return (localNames ~= nil and localNames:find(f.query, 1, true) ~= nil) or Search.stepHit(m, f)
end

-- Text as the search compares it: lowercased, each run of punctuation and spaces one space,
-- trimmed -- so "wanted hogger" finds WANTED:  "Hogger". %p, not %W: a UTF-8 letter's bytes
-- are not punctuation, so a localized name keeps its letters.
function Search.fold(text)
    return (text:lower():gsub("[%p%s]+", " "):match("^ ?(.-) ?$"))
end

-- The search as typed, folded (Search.fold).
function Search.query(ui)
    return Search.fold(ui.searchQuery)
end

-- The quests whose enUS name holds the search (StaticData DecorQuests:TitleHits): one pass
-- over the index's titles per query, so a step's name finds its decor. Not under
-- DQ_STEP_SEARCH_MIN letters: "a" holds 2,120 titles, near every decor, and walked each
-- decor's quest lines on every keystroke (review 2026-10-31 P4).
Selectors:Register("decorQuests.titleHits", {
    memoized = true,
    reads = { UI_PATH .. ".searchQuery", "session.resolvers.staticData.tick" },
    fn = function(state)
        local query = Search.query(state.session.ui.decorQuests)
        if #query < HDG.Constants.DQ_STEP_SEARCH_MIN then return {} end
        return HDG.StaticData.DecorQuests:TitleHits(query)
    end,
})

local function _kindLabel(kind) return L("DQ_KIND_" .. kind:upper()) end

-- The By Decor group a decor lists under while its quests are not under way.
local function _groupKey(m)
    if m.repeats then return Repeats.GROUP end
    if m.kind == TREASURE_GROUP then return TREASURE_GROUP end
    return "E:" .. m.exps[1]
end

-- ============================================================================
-- Ladders: this character's steps of a line
-- ============================================================================
-- Only the steps this character can take (ruling 10-26: respect factions, and the
-- class-only copies), numbered by their place among them. sub = { decor (the decor the
-- ladder heads for: its quest's step reads the warband answer; absent on a chapter's),
-- last (the last step shown: the decor quest's, a chapter's whole line) }.

-- A step's category: "done" (this character), "warband" (only another character of
-- the warband) or "todo". The decor quest reads the progress layer's answer, which
-- counts its twins and every faction's copy.
local function _decorStepCat(m, ctx)
    if ctx.P.here[m.decorID] then return "done" end
    if _questDone(ctx.P.state[m.decorID]) then return "warband" end
    return "todo"
end

local function _stepCat(sub, i, q, ctx)
    if sub.decor and i == sub.decor.at then return _decorStepCat(sub.decor, ctx) end
    if HDG.QuestNameResolver:IsComplete(q) then return "done" end
    if HDG.QuestNameResolver:IsCompleteOnAccount(q) then return "warband" end
    return "todo"
end

-- The steps, in order: i = the step's place in the line (row keys, the reward), num =
-- its place in this character's ladder, leadIn = a breadcrumb (an optional lead-in),
-- grp = its any-order group on the line (nil for most).
local function _ladderSteps(sub, line, ctx)
    local out, at = {}, sub.decor and sub.decor.at   -- exception(optional): a chapter's ladder heads for no decor
    for i = 1, sub.last do
        if i == at or _takes(line, i, ctx.me) then
            local s = { i = i, q = line.q[i], map = HDG.StaticData.DecorQuests:StepMap(line, i, ctx.me.side), num = #out + 1,
                        leadIn = line.bc ~= nil and line.bc[i] ~= nil,   -- exception(optional): few lines hold a breadcrumb
                        grp = line.grp and line.grp[i] }                 -- exception(optional): few lines hold an any-order group
            s.cat = _stepCat(sub, i, s.q, ctx)
            out[s.num] = s
        end
    end
    return out
end

-- Who starts step q, for the "!" of a who line (Place.who): the NPC once the game has the name
-- (NPCNameResolver; nil until then; "(follows you)" for an escort), the object or item the
-- index names; with nobody, how it starts where Wowhead's comments say (the Scouting Map, on
-- its own), else nil. A missive quest starts from the Scouting Missive its NPC sells (the
-- Full mockup).
local function _giverText(start, q)
    if start.npcID then
        local name = HDG.NPCNameResolver:ResolveName(start.npcID, nil)
        if not name then return nil end   -- exception(nullable): the name is not in yet
        local key = (HDG.StaticData.DecorQuests:Follows(q, "start") and "GIVER_FOLLOWS")
            or (HDG.StaticData.DecorQuests:Repeat(q) == "missive" and "GIVER_MISSIVE") or "GIVER"
        return L("DQ_TRK_" .. key):format(name)
    end
    if start.object then return L("DQ_TRK_STARTS_AT"):format(start.object) end
    if start.item then return L("DQ_TRK_STARTS_ITEM"):format(start.item) end
    local how = HDG.StaticData.DecorQuests:StartHow(q)
    return how and L("DQ_TRK_STARTS_" .. how:upper())   -- exception(nullable): nobody says how it starts
end

-- Where to go for a quest: Blizzard's quest arrow while it is in the log, else a waypoint at
-- the spot it starts at; nil with neither. { text, enabled, title, questID | map + x + y }.
-- Every step's own Wpt, the Next block's button and the tracker's take it from here.
local function _questWay(inLog, q, start, title)
    if inLog then return { text = L("DQ_TRK_WAY_ARROW"), enabled = true, questID = q, title = title } end
    if not (start and start.x) then return nil end   -- exception(nullable): a quest the index does not ship, or a step with no known spot
    return { text = L("DQ_TRK_WAY"), enabled = true, map = start.map, x = start.x, y = start.y, title = title }
end

-- Where a step starts: { map, x, y, npcID }, or nil for a catalog quest the index does not ship.
local function _startOf(lad, s, side)
    if lad.lineID then return HDG.StaticData.DecorQuests:StepStart(lad.lineID, s.i, side) end
    return HDG.StaticData.DecorQuests:SoloStart(s.q, side)
end

-- ----- Any-order boxes (ruling G, owner 2026-10-27) -----
-- A box is a group's steps this character takes, two or more: the game hands them out
-- together. The build ships a group only where its steps sit together on the line.

-- [num] = { first, last } for each step of a box in the ladder.
function Groups.boxes(steps)
    local out, at = {}, {}
    for num, s in ipairs(steps) do
        if s.grp then
            local b = at[s.grp] or { first = num }   -- exception(nullable): the group's first step
            b.last, at[s.grp], out[num] = num, b, b
        end
    end
    for num, b in pairs(out) do
        if b.first == b.last then out[num] = nil end
    end
    return out
end

-- ----- A ladder as the tracker reads it, and the Waypoint to its step -----
-- lad = { pickKey, steps, cur, nDone, done, here, lineID, m, rwAt } (the tracker's, see
-- there). The screen reads a decor's the same way, so both point at one spot.

-- A decor's ladder: its line's steps up to the decor quest, or the lone quest.
local function _decorTrackLadder(m, ctx)
    local d, steps = m.decorID, nil
    if m.lineID then
        steps = _ladderSteps({ decor = m, last = m.at }, HDG.StaticData.DecorQuests:Line(m.lineID), ctx)
    else
        local q = (m.repeats and Repeats.logged(m)) or m.q   -- a repeatable: the twin in the log, its arrow
        steps = { { i = 1, q = q, map = m.map, num = 1, cat = _decorStepCat(m, ctx) } }
    end
    return { pickKey = "d:" .. d, steps = steps, cur = ctx.P.cur[d], nDone = ctx.P.nDone[d],
             done = _questDone(ctx.P.state[d]), here = ctx.P.here[d], lineID = m.lineID, m = m, rwAt = #steps }
end

local function _stepTitleOf(lad, s)
    return HDG.QuestNameResolver:TitleOf(s.q, s.num == lad.rwAt and lad.m.questName or nil)   -- exception(optional): only a decor quest has a catalog name
end

-- The step to head for (_questWay): greyed when no spot is known, its tip saying so (why) --
-- for a step the game hands out, where it does (ruling C). num: the step's, for the Map's pin
-- (the tracker's disc, owner 10-29).
local function _stepWay(lad, side)
    local s = lad.steps[lad.cur]
    local inLog = s.cat ~= "done" and HDG.QuestNameResolver:IsOnQuest(s.q)
    local title, start = _stepTitleOf(lad, s), _startOf(lad, s, side)
    local way = _questWay(inLog, s.q, start, title)
    if not way then   -- exception(nullable): a quest the index does not ship, or a step with no known spot
        local zone = start and HDG.StaticData.DecorQuests:GameGives(start, s.q) and _zoneName(s.map)   -- exception(nullable): a quest the index does not ship; a map with no zone
        local why = zone and L("DQ_TRK_GIVEN_REACH"):format(title, zone) or L("DQ_TRK_NO_SPOT"):format(title)
        return { text = L("DQ_TRK_WAY"), enabled = false, why = why }
    end
    way.num = s.num
    return way
end

-- ----- Track buttons -----
-- A button's { key, quest, on, rows, again }: what Track follows ("d:<decorID>" |
-- "k:<lineID>" | "camp:<id>"), the quest it pins (the step the ladder heads for; the first on
-- a done one, followed again from the start; nil for a campaign, which follows the chapter the
-- player is on), whether it is the tracked one, the decor it saves (_trackRow), and (a
-- decor's) whether its quest is done, so Track follows it again.

-- What Track saves of a decor: the catalog row's fields _buildModel reads, and the vendor
-- the tracker names once the quest is done and the decor is not in the collection. The
-- tracker builds its target from these, so it works before the catalog loads (with the
-- main window; the tracker can be up at login without it).
local function _trackRow(decorID, side)
    local row = HDG.HousingCatalogObserver.byDecorID[decorID]
    local v = row.vendors and HDG.VendorRank.MapVendor(row.vendors, side)   -- exception(optional): a decor no vendor sells
    return { decorID = row.decorID, itemID = row.itemID, name = row.name, iconTexture = row.iconTexture,
             expansion = row.expansion, questID = row.questID, quest = row.quest,
             vendor = v and { name = v.name, zone = v.zone, mapID = v.mapID, x = v.x, y = v.y, side = v.side } }
end

local function _trackButton(key, quest, decorIDs, ctx)
    local rows = {}
    for i, d in ipairs(decorIDs) do rows[i] = _trackRow(d, ctx.me.side) end
    -- Its tooltip: a campaign's says the game picks the chapter, a chapter's that it follows
    -- that one (review F6).
    local tip = key:find("^camp:") and L("DQ_TRACK_CAMP_TIP"):format(ctx.chains[key].name)
                or L(key:find("^k:") and "DQ_TRACK_CHAPTER_TIP" or "DQ_TRACK_TIP")
    return { key = key, quest = quest, on = ctx.tracked ~= nil and ctx.tracked.key == key, rows = rows, tip = tip }
end

-- The decorIDs of the models this character can take.
local function _mineIDs(ms)
    local out = {}
    for _, m in ipairs(ms) do
        if not m.other then out[#out + 1] = m.decorID end
    end
    return out
end

local function _catDone(steps, i) return steps[i].cat == "done" end
function Groups.ofStep(steps, i) return steps[i].grp end

-- A ladder's step records (the tracker's and a chapter's): subject = the steps.
Pick.STEPS = { questAt = function(steps, i) return steps[i].q end, groupAt = Groups.ofStep, isDone = _catDone }

-- The watcher's turn-in heads for the same any-order group's open step (DecorQuestWatcher).
HDG.DecorQuestGroups = {
    PartnerOf = function(steps, i) return Groups.partner(#steps, i, Groups.ofStep, _catDone, steps) end,
}

-- A chapter's steps on this character and the step it heads for: the pick (Pick.headFor),
-- else the open step of the last done one's any-order group (Groups.partner), else the one
-- after the last done -- the first not done when the last is -- else none (0: done).
-- Also nDone and done.
local function _chapterSteps(lineID, ctx)
    local line = HDG.StaticData.DecorQuests:Line(lineID)
    local steps = _ladderSteps({ last = line.n }, line, ctx)
    local n, nDone, lastDone = #steps, 0, 0
    for _, st in ipairs(steps) do
        if st.cat == "done" then nDone, lastDone = nDone + 1, st.num end
    end
    local pick, done = Pick.of("k:" .. lineID, ctx.picks, ctx.tracked), nDone == n
    local cur = done and 0 or (lastDone > 0 and Groups.partner(n, lastDone, Groups.ofStep, _catDone, steps))
        or _openFrom(lastDone < n and lastDone + 1 or 1, n, _catDone, steps)
    if pick then cur = Pick.headFor(pick, n, done, Pick.STEPS, steps) or cur end
    return steps, cur, nDone, done
end

-- The chapter a campaign's tracker follows: one with a quest in the log, else the half-done
-- one with the fewest steps left, else none (the game has none on offer).
local function _currentChapter(chapters)
    local best, bestLeft
    for _, c in ipairs(chapters) do
        local left = c.cp.total - c.cp.n
        if c.cp.state ~= "done" and c.cp.inLog then return c end
        if c.cp.state ~= "done" and c.cp.n > 0 and (best == nil or left < bestLeft) then best, bestLeft = c, left end
    end
    return best
end

-- A decor's Track: a campaign's decor follow the campaign (the game picks which chapter
-- comes next, so the decor's own may not be on offer); the other faction's has none.
local function _decorTrack(m, ctx)
    if m.other then return nil end
    if m.chainKey and m.chainKey:find("^camp:") then
        return _trackButton(m.chainKey, nil, _mineIDs(ctx.chains[m.chainKey].ms), ctx)
    end
    local cur = ctx.P.cur[m.decorID]
    local b = _trackButton("d:" .. m.decorID, ctx.P.steps[m.decorID][cur > 0 and cur or 1], { m.decorID }, ctx)
    b.again = _questDone(ctx.P.state[m.decorID])   -- its tooltip says it is followed again
    return b
end

-- ============================================================================
-- The Quest Tracker (a floating window, HDGR_LayoutConfig_DecorQuestTracker.lua)
-- ============================================================================
-- Built from the decor rows Track saved (account.decorQuests.tracked[charKey].rows), not
-- the catalog: that loads with the main window, and the tracker can be up at login
-- without it. What Track follows ("d:<decorID>" | "k:<lineID>" | "camp:<id>") is a
-- ladder, or for a campaign the ladder of the chapter the player is on (none while the
-- game has no chapter on offer). A ladder:
--   pickKey  what a disc click and a turn-in pick, saved with what is tracked
--   steps    this character's steps, as the screen's ladder (i, q, map, num, cat)
--   cur      the step to head for (0 = past the last: the tracker has finished)
--   nDone, done; here (a decor's: this character did its quest)
--   lineID   nil for a lone quest
--   m, rwAt  the decor the ladder ends (nil on a chapter that ends none) and its step

for key, path in pairs({ trackerPosition = "pos", trackerExpanded = "expanded" }) do
    Selectors:DefinePath("decorQuests." .. key, "account.ui.decorQuestTracker." .. path)
end

-- The tracker is up on this character (owner R2, 10-29: per character, as what it follows is).
Selectors:Register("decorQuests.trackerShown", {
    reads = { "account.ui.decorQuestTracker.shown", "session.identity.charKey" },
    fn = function(state)
        local charKey = HDG.SessionIdentity.GetCharKey(state)
        if not charKey then return false end   -- exception(nullable): identity resolves after the first paint
        return state.account.ui.decorQuestTracker.shown[charKey] == true
    end,
})

-- A text row's width: the window's 320 (LayoutConfig_DecorQuestTracker) less its body's padding
-- (spacing.md, 6) each side; a row with a Wpt loses the button (40) and the gap before it,
-- and is at least the button's height (the tracker controller's WPT_H, the tab's 16: review G9).
local TRACKER_TEXT_W, TRACKER_WPT = 308, { w = 44, h = 16 }
local STRIP_MAX              = 7    -- the columns the strip shows (a box is one); the rest count as "+k" steps
local NEXT_TRACKED           = 3    -- the steps after the one to head for the expanded tracker lists
local TRACKER_ICON           = 16
local TRACKER_LINE_H         = { caption = 13, body = 15, subheading = 18 }
-- boxed: a strip with an any-order box, its two rows of discs (the tracker controller's BOX_H).
local TRACKER_STRIP_H        = { plain = 30, boxed = 52 }
-- The rule row and the header's X and arrow: HDG.Constants.DQ_TRACKER, which the tracker
-- controller and LayoutConfig draw them by.
local TRACKER_HEADER_H, TRACKER_BUTTONS_H, TRACKER_BODY_PAD = 28, 30, 8

local function _trackerCtx(state, tracked)
    local me, ms = _meOf(state), {}
    for i, row in ipairs(tracked.rows) do ms[i] = _buildModel(row, me) end
    local ctx = { me = me, ms = ms, P = _newProgress(), tracked = tracked, picks = state.session.ui.decorQuests.picks,
                  owned = state.account.collection.ownedDecorIDs }
    for _, m in ipairs(ms) do _progressOf(m, Pick.of("d:" .. m.decorID, ctx.picks, tracked), ctx.P, ctx.owned) end
    return ctx
end

-- A chapter's ladder: its whole line; the decor it ends (one of the saved rows) marked.
local function _chapterTrackLadder(lineID, ctx)
    local steps, cur, nDone, done = _chapterSteps(lineID, ctx)
    local lad = { pickKey = "k:" .. lineID, steps = steps, cur = cur, nDone = nDone, done = done, here = done, lineID = lineID }
    for _, m in ipairs(ctx.ms) do
        if m.lineID == lineID then lad.m = m end
    end
    if not lad.m then return lad end   -- exception(nullable): most chapters end no decor
    for _, s in ipairs(steps) do
        if s.q == lad.m.q then lad.rwAt = s.num end
    end
    return lad
end

-- A campaign's chapters on this character, each with its progress.
local function _campaignChapters(campaign, me)
    local out = {}
    for i, ch in ipairs(HDG.StaticData.DecorQuests:ChaptersFor(campaign, me.side)) do
        out[i] = { ch = ch, cp = _chapterProgress(ch[1], me) }
    end
    return out
end

local function _allHere(ctx)
    for _, m in ipairs(ctx.ms) do
        if not ctx.P.here[m.decorID] then return false end
    end
    return true
end

local function _chapterName(lineID)
    local at = HDG.StaticData.DecorQuests:ChapterOf(lineID)
    return at.campaign.chapters[at.index][at.side][2], at
end

-- The target: { key, kind, name, icon, sub, count, ladder, ... } (see above).
local function _decorTarget(key, ctx)
    local m = ctx.ms[1]
    return { key = key, kind = "decor", name = m.name, icon = m.icon, sub = m.lineName or _kindLabel(m.kind),   -- exception(nullable): a lone quest has no line
             ladder = _decorTrackLadder(m, ctx) }
end

local function _chapterTarget(key, ctx)
    local lineID = tonumber(key:match("^k:(%d+)$"))
    local name, at = _chapterName(lineID)
    local lad = _chapterTrackLadder(lineID, ctx)
    return { key = key, kind = "chapter", name = name, icon = lad.m and lad.m.icon, sub = at.campaign.name, ladder = lad }   -- exception(nullable): a chapter that ends no decor has no icon
end

local function _campaignTarget(key, ctx)
    local campaign = HDG.StaticData.DecorQuests:ChapterOf(ctx.ms[1].lineID).campaign
    local chapters, nDone = _campaignChapters(campaign, ctx.me), 0
    for _, c in ipairs(chapters) do
        if c.cp.state == "done" then nDone = nDone + 1 end
    end
    local t = { key = key, kind = "campaign", name = campaign.name, chapters = chapters, finished = _allHere(ctx),
                count = L("DQ_TRK_CHAPTERS_OF"):format(nDone, #chapters), icon = ctx.ms[1].icon }
    for _, m in ipairs(ctx.ms) do
        if not ctx.P.here[m.decorID] then t.icon = m.icon; break end
    end
    local cur = not t.finished and _currentChapter(chapters)
    if cur then t.ladder, t.sub = _chapterTrackLadder(cur.ch[1], ctx), cur.ch[2] end
    t.sub = t.sub or (t.finished and "" or L("DQ_TRK_NO_CHAPTER"))
    return t
end

local TRACK_TARGET = { d = _decorTarget, k = _chapterTarget, camp = _campaignTarget }

-- Every decor Track saved is for another faction, race or class now: tracked before a
-- faction or race change, or saved under a name another character took. No ladder.
local function _allOther(ctx)
    for _, m in ipairs(ctx.ms) do
        if not m.other then return false end
    end
    return true
end

local function _otherTarget(key, ctx)
    local m = ctx.ms[1]
    return { key = key, kind = "other", other = true, name = m.name, icon = m.icon, sub = _onlyText(m), count = "" }
end

Selectors:Register("decorQuests.trackerTarget", {
    memoized = true,
    reads = { UI_PATH .. ".picks", "account.collection.ownedDecorIDs", "session.resolvers.questStatus.tick",
              "session.resolvers.questLog.tick", "session.resolvers.staticData.tick",
              "session.identity.factionGroup", "session.identity.raceID", "session.identity.classID" },
    calls = { "decorQuests.tracked" },
    fn = function(state, ctx)
        local tracked = Selectors:Call("decorQuests.tracked", state, ctx)
        if not tracked then return nil end   -- exception(nullable): nothing tracked
        local tctx = _trackerCtx(state, tracked)
        local t = _allOther(tctx) and _otherTarget(tracked.key, tctx)
            or TRACK_TARGET[tracked.key:match("^(%a+):")](tracked.key, tctx)
        t.ctx = tctx
        if not t.count and t.ladder then t.count = L("DQ_TRK_DONE_OF"):format(t.ladder.nDone, #t.ladder.steps) end
        return t
    end,
})

-- ----- The tracker's body: rows, each with its height (the window sizes to them) -----
-- text  { text, tone ("text" | "dim" | "accent" | "success" | "warn" | "error"), font, way,
--         runs = { { tone, text }, ... } (a line in parts: "Complete these:" dim, the place line's
--         gold "!" and "?", the Next line's quest name) }
-- pair  { left, right }: what the target belongs to, and how far along it is
-- strip { discs = { num, state ("target" | "done" | "log" | "ahead"), icon, pick, tip }, before, after, pickKey }

-- way: the row's own Map (a step not in the log: num, its pin's number), Arrow (one in the
-- log) or Track (track: a Collected! card's decor quest in its zone, Place.zoneMore) at its
-- right, which takes TRACKER_WPT.w of each line.
-- The lines are measured in the row's font (an estimate by characters left a blank line
-- under "Next: The Captive Engineer - ready to turn in", 10-27).
local function _textRow(key, text, tone, font, way)
    font = font or "caption"
    local lines = HDG.TextMeasure:Lines(font, TRACKER_TEXT_W - (way and TRACKER_WPT.w or 0), text)
    return { kind = "text", key = key, text = text, tone = tone, font = font, way = way,
             height = math.max(2 + TRACKER_LINE_H[font] * lines, way and TRACKER_WPT.h or 0) }
end

-- A text row in parts, runs = { { tone, text }, ... }: measured as their text joined.
function Place.runsRow(key, runs, font, way)
    local text = {}
    for i, r in ipairs(runs) do text[i] = r[2] end
    local row = _textRow(key, table.concat(text), "text", font, way)
    row.runs = runs
    return row
end

-- The strip's window: STRIP_MAX columns from two before the column to head for.
function Strip.window(n, target)
    if n <= STRIP_MAX then return 1, n end
    local first = math.min(math.max(target - 2, 1), n - STRIP_MAX + 1)
    return first, first + STRIP_MAX - 1
end

-- A disc's state: the step to head for, done, in the log (its own ring: the quests to work on
-- now, owner 10-28), else ahead.
function Strip.disc(lad, s)
    local isCur = s.num == lad.cur
    local d = { num = s.num, state = (isCur and "target") or (s.cat == "done" and "done")
                    or (HDG.QuestNameResolver:IsOnQuest(s.q) and "log") or "ahead",
                tip = L("DQ_TRK_DISC_TIP"):format(s.num, _stepTitleOf(lad, s)) }
    if s.num == lad.rwAt then d.icon = lad.m.icon end
    if not isCur and (lad.here or s.cat ~= "done") then d.pick = s.q end
    return d
end

-- The strip's columns: a step alone, or an any-order box (ruling G) as one, in step order.
function Groups.columns(steps)
    local boxes, cols, num = Groups.boxes(steps), {}, 1
    while num <= #steps do
        local last = boxes[num] and boxes[num].last or num   -- exception(nullable): a step in no box
        cols[#cols + 1] = { first = num, last = last }
        num = last + 1
    end
    return cols
end

function Strip.columnOf(cols, num)
    for k, c in ipairs(cols) do
        if num <= c.last then return k end
    end
    error(("decorQuests: no strip column holds step %d"):format(num))
end

-- A box's column: its discs' range in the strip's discs, its edge in the accent while the step to head for
-- is in it; hovering it lists the box.
function Strip.boxColumn(lad, c, from, discs)
    local tips = {}
    for k = from, #discs do tips[#tips + 1] = discs[k].tip end
    return { from = from, to = #discs, on = lad.cur >= c.first and lad.cur <= c.last,
             tip = L("DQ_TRK_BOX_TIP"), tips = tips }
end

function Strip.addColumn(lad, c, discs, cols)
    local from = #discs + 1
    for num = c.first, c.last do discs[#discs + 1] = Strip.disc(lad, lad.steps[num]) end
    cols[#cols + 1] = c.last > c.first and Strip.boxColumn(lad, c, from, discs) or { from = from, to = from }
end

function Strip.row(lad)
    local all = Groups.columns(lad.steps)
    local first, last = Strip.window(#all, Strip.columnOf(all, lad.cur > 0 and lad.cur or #lad.steps))
    local discs, cols = {}, {}
    for k = first, last do Strip.addColumn(lad, all[k], discs, cols) end
    local boxed = #discs > #cols
    return { kind = "strip", key = "strip", discs = discs, cols = cols, before = all[first].first - 1,
             after = #lad.steps - all[last].last, pickKey = lad.pickKey,
             height = TRACKER_STRIP_H[boxed and "boxed" or "plain"] }
end

local function _endOf(lad, s, side)
    if lad.lineID then return HDG.StaticData.DecorQuests:StepEnd(lad.lineID, s.i, side) end
    return HDG.StaticData.DecorQuests:SoloEnd(s.q, side)
end

-- Who takes finished step q back: "turn in to <NPC>" once the game has the name ("..., who
-- follows you" for an escort), "turn in at <object>"; with nobody, "complete it from your
-- quest tracker" where Wowhead's comments say so, else nil. kp: the strings' prefix, "DQ_"
-- once it is ready to hand in, "DQ_TRK_" for "End: <NPC>" before (owner 10-30).
local function _turnInText(hand, q, kp)
    if not hand then
        local how = HDG.StaticData.DecorQuests:EndHow(q)
        return how and L(kp .. "ENDS_" .. how:upper())   -- exception(nullable): nobody says how it ends
    end
    if hand.object then return L(kp .. "TURN_IN_AT"):format(hand.object) end
    local name = HDG.NPCNameResolver:ResolveName(hand.npcID, nil)
    if not name then return nil end   -- exception(nullable): the name is not in yet
    return L(kp .. (HDG.StaticData.DecorQuests:Follows(q, "end") and "TURN_IN_FOLLOWS" or "TURN_IN_TO")):format(name)
end

-- Who starts step s and who takes it back, as runs { tone, text } after a gold "!" and "?",
-- the quest marks as text (owner 10-30: the game's atlases pad wide): "! <giver>  ? <NPC>",
-- "!? <NPC>" when one does both, the one known; in the log the start is behind you (owner
-- 10-27). A step the game hands out in the zone the line names starts "on arrival" (ruling
-- C). hand: _endOf's. nil while nobody is known.
function Place.trackerWho(lad, s, side, inLog, hand)
    local start
    local from = (not inLog) and _startOf(lad, s, side)   -- exception(nullable): a quest the index does not ship
    if from and _zoneName(s.map) and HDG.StaticData.DecorQuests:GameGives(from, s.q) then start = L("DQ_TRK_START_REACH")
    elseif from then start = _giverText(from, s.q) end
    local finish = _turnInText(hand, s.q, "DQ_TRK_")
    if start and start == finish then return { { "mark", "!?" }, { "text", " " .. start } } end
    local runs = {}
    if start then runs[1], runs[2] = { "mark", "!" }, { "text", " " .. start .. (finish and "  " or "") } end
    local n = #runs
    if finish then runs[n + 1], runs[n + 2] = { "mark", "?" }, { "text", " " .. finish } end
    return runs[1] and runs   -- exception(nullable): nobody known yet
end

-- A box step's name in that line, "(in your log)" after one already taken (the mockup).
function Groups.restName(lad, o)
    local name = _stepTitleOf(lad, o)
    if HDG.QuestNameResolver:IsOnQuest(o.q) then return L("DQ_TRK_REST_IN_LOG"):format(name) end
    return name
end

-- "Complete these:" dim, the quest names in the text colour (the parallel mockup).
function Groups.restRow(rest)
    return Place.runsRow("box", { { "dim", L("DQ_TRK_COMPLETE_THESE") }, { "text", " " .. rest } }, "body")
end

-- The rest of the box the step to head for sits in, not done yet, as "A, B"; nil when it
-- is in none or the rest is done (ruling G, owner 2026-10-27).
function Groups.rest(lad, s)
    if not s.grp then return nil end
    local names = {}
    for _, o in ipairs(lad.steps) do
        if o.grp == s.grp and o ~= s and o.cat ~= "done" then names[#names + 1] = Groups.restName(lad, o) end
    end
    return #names > 0 and table.concat(names, ", ") or nil
end

-- A who line: Place.trackerWho's runs, then " - <zone>" dim, the zone last beside the button that shows
-- it (owner 10-30); the zone alone with nobody known; nil with neither. The tracker's place
-- line, its next steps and a lone quest's. hand: _endOf's.
function Place.who(lad, s, side, inLog, hand)
    local who, zone = Place.trackerWho(lad, s, side, inLog, hand), _zoneName(s.map)
    if not who then return zone and { { "text", zone } } end   -- exception(nullable): nobody known yet, or a map with no zone
    if zone then who[#who + 1] = { "dim", " - " .. zone } end   -- exception(nullable): a step with no map names no zone
    return who
end

-- The place line under the step to head for: its who line, in body like the line above it, as
-- caption read small there (owner 10-30). Once its objectives are done, "turn in to <NPC>"
-- alone in success (ruling A, G2). A line that wraps with the giver and the turn-in apart
-- splits in two, "! giver" over "? NPC - zone" (the Full mockup). way: the step's button, on
-- the last row. Returns the rows: none with nothing known.
function Place.rows(lad, s, side, inLog, ready, way)
    local hand = _endOf(lad, s, side)
    if ready then
        local text = _turnInText(hand, s.q, "DQ_")
        return { text and _textRow("where", text, "success", "body", way) }   -- exception(nullable): no hand-in known
    end
    local who = Place.who(lad, s, side, inLog, hand)
    if not who then return {} end   -- exception(nullable): nobody and no zone known
    local row = Place.runsRow("where", who, "body", way)
    if row.height <= 2 + TRACKER_LINE_H.body or not (who[3] and who[3][1] == "mark") then return { row } end
    return Place.split(who, way)
end

-- "! giver" over "? NPC - zone", the button on the second.
function Place.split(who, way)
    local second = {}
    for i = 3, #who do second[#second + 1] = who[i] end
    local first = { who[1], { "text", (who[2][2]:gsub("%s+$", "")) } }
    return { Place.runsRow("start", first, "body"), Place.runsRow("where", second, "body", way) }
end

-- The step to head for in subheading, its quest's name in the accent, set off from "Next:"
-- (owner 10-30; the Full mockup). key: DQ_TRK_STEP / _IN_LOG / _READY. The title drops a
-- "<campaign>: " the pair row under it already says (review C8).
-- font: subheading; body in the Compact tracker, where it is one of three lines.
function Place.nextLine(lad, s, above, key, way, font)
    local title, prefix = _stepTitleOf(lad, s), above .. ": "
    if title:sub(1, #prefix) == prefix then title = title:sub(#prefix + 1) end
    local pre, post = L(key):match("^(.-)%%s(.*)$")
    return Place.runsRow("line", { { "text", pre }, { "accent", title }, { "text", post } }, font, way)
end

-- The step to head for: its Next line, the place line(s) with the step's one button (Map; the
-- quest arrow once it is in the log; greyed, saying why, with no spot known) -- on the Next
-- line when there is no place line -- then the rest of its any-order box and a repeatable's
-- line (the Full mockup, owner 10-30). above: what the pair row names. inLog, ready: the
-- step's. compact: the
-- Compact tracker's, the Next line in body and nothing under the place line (the Compact
-- mockup: three lines).
function Place.stepRows(out, lad, ctx, above, inLog, ready, compact)
    local s = lad.steps[lad.cur]
    local way = _stepWay(lad, ctx.me.side)
    local place = Place.rows(lad, s, ctx.me.side, inLog, ready, way)
    local key = (ready and "DQ_TRK_READY") or (inLog and "DQ_TRK_IN_LOG") or "DQ_TRK_STEP"
    out[#out + 1] = Place.nextLine(lad, s, above, key, (not place[1]) and way or nil, compact and "body" or "subheading")
    for _, row in ipairs(place) do out[#out + 1] = row end
    if compact then return end
    local rest = Groups.rest(lad, s)
    if rest then out[#out + 1] = Groups.restRow(rest) end
    local trk = lad.m and lad.m.repeats and Repeats.TRK[lad.m.repeats]   -- exception(nullable): a chapter that ends no decor, a decor done once, a plain repeatable
    if trk then out[#out + 1] = _textRow("repeat", L(trk[1]), trk[2], "body") end
end

local function _lineRows(out, lad, ctx, above, compact)
    local s = lad.steps[lad.cur]
    local inLog = s.cat ~= "done" and HDG.QuestNameResolver:IsOnQuest(s.q)
    Place.stepRows(out, lad, ctx, above, inLog, inLog and HDG.QuestNameResolver:IsReadyForTurnIn(s.q), compact)
end

-- An expanded tracker's next steps: NEXT_TRACKED after the one to head for, then the decor
-- quest (or the end); each has its number. Each not done here has its own Wpt.
local function _nextWay(lad, s, side)
    if s.cat == "done" then return nil end
    local way = _questWay(HDG.QuestNameResolver:IsOnQuest(s.q), s.q, _startOf(lad, s, side), _stepTitleOf(lad, s))
    if way then way.num = s.num end   -- exception(nullable): a step with no known spot
    return way
end

local function _nextRow(lad, num, side)
    local s = lad.steps[num]
    local title = _stepTitleOf(lad, s)
    local tag = num == lad.rwAt and lad.m.name or _zoneName(s.map)
    if tag then title = title .. " - " .. tag end   -- exception(nullable): a step with no map names no zone
    return _textRow("n:" .. num, num .. "  " .. title, num == lad.rwAt and "success" or "text", "body", _nextWay(lad, s, side))
end

local function _nextRows(out, lad, side)
    local n = #lad.steps
    local upto = math.min(n, lad.cur + NEXT_TRACKED)
    for num = lad.cur + 1, upto do out[#out + 1] = _nextRow(lad, num, side) end
    local stop = (lad.rwAt and lad.rwAt > upto) and lad.rwAt or n   -- exception(nullable): a chapter that ends no decor runs to its end
    if upto < stop then out[#out + 1] = _nextRow(lad, stop, side) end
    if lad.cur == lad.rwAt then out[#out + 1] = _textRow("isDecor", L("DQ_TRK_IS_DECOR_QUEST"), "success", "body") end
end

-- The vendor Track saved with a decor (nil: no vendor sells it).
local function _vendorOf(m, ctx)
    for _, row in ipairs(ctx.tracked.rows) do
        if row.decorID == m.decorID then return row.vendor end
    end
    error(("HDG.DecorQuests: tracked decor %d has no saved row"):format(m.decorID))
end

-- A decor not in the collection past its last step: the Map to its vendor's spot (+ side);
-- nil when no vendor sells it or its spot is unknown.
local function _vendorWay(m, ctx)
    local v = _vendorOf(m, ctx)
    if not (v and HDG.VendorRank.HasLocation(v.mapID, v.x, v.y)) then return nil end   -- exception(nullable): no vendor sells it, or it has no spot
    return { enabled = true, vendor = true, map = v.mapID, x = v.x, y = v.y, title = v.name, side = v.side }
end

-- Past the last step: the chapter is done, or the decor is collected, or not yet (and who
-- sells it, with the Map to them). No strip then (the Full mockup).
local function _finRows(out, lad, t, ctx)
    if not lad.m then
        out[#out + 1] = _textRow("fin", L("DQ_TRK_CHAPTER_DONE"), "success", "subheading")
        out[#out + 1] = _textRow("fin2", L("DQ_TRK_CHAPTER_DONE_SUB"):format(t.name), "text", "body")
        return out
    end
    if ctx.owned[lad.m.decorID] then
        out[#out + 1] = _textRow("fin", L("DQ_TRK_COLLECTED"), "success", "subheading")
        out[#out + 1] = _textRow("fin2", L("DQ_TRK_COLLECTED_SUB"):format(lad.m.name), "text", "body")
        return out
    end
    local v, text = _vendorOf(lad.m, ctx), L("DQ_TRK_NOT_OWNED"):format(lad.m.name)
    if v then text = text .. " " .. L("DQ_TRK_SOLD_BY"):format(v.name, v.zone) end   -- exception(nullable): a decor no vendor sells
    out[#out + 1] = _textRow("fin", L("DQ_TRK_QUEST_DONE"), "error", "subheading")
    out[#out + 1] = _textRow("fin2", text, "text", "body", _vendorWay(lad.m, ctx))
    return out
end

-- ----- After Collected!: the decor quests that start in its zone (Bold C, owner 10-30) -----
-- Under a rule, "These decor quests start in <zone>:", then each with Track. The zone is the collected decor's own: you stand where you turned it in,
-- and the list holds as you fly off. One starts there when its first step on this character's
-- ladder does, not started here, not yours yet. A campaign's decor are left out: the game picks
-- which chapter comes next, so it starts in no one zone. Off the tab's models and progress
-- (review 2026-10-31 P1/P2): decorQuests.zoneStarts makes models of the few catalog rows that
-- may start here, and keeps them while quest objectives, titles, names and fonts move.

-- Whether row's ladder may start in map: a step up to its decor quest is there. A ladder keeps
-- some of those steps, so this never drops one that starts there; no model for the rest.
function Place.mayStartIn(row, me, map)
    local _, line, at, qMap = _locate(_variants(row.questID, me), me.side)
    if not line then return qMap == map end   -- exception(nullable): a solo quest has no line
    for i = 1, at do
        if HDG.StaticData.DecorQuests:StepMap(line, i, me.side) == map then return true end
    end
    return false
end

-- row's ladder when its decor quest starts in map and is new to this character, else nil.
function Place.startsIn(row, zctx, map, doneID)
    local d = row.decorID
    if not row.questID or d == doneID or zctx.owned[d] or not Place.mayStartIn(row, zctx.me, map) then return nil end
    local m = _buildModel(row, zctx.me)
    if m.other or (m.chainKey and m.chainKey:find("^camp:")) then return nil end
    _progressOf(m, Pick.of("d:" .. d, zctx.picks, zctx.tracked), zctx.P, zctx.owned)
    if zctx.P.state[d] ~= "new" then return nil end
    local lad = _decorTrackLadder(m, zctx)
    local s = lad.steps[1]
    return (s ~= nil and s.map == map) and lad or nil   -- exception(nullable): a ladder its gates leave empty
end

function Place.byName(a, b) return _byName(a.m, b.m) end

-- "<icon> <name> - ! <giver>", the giver left off until the game has the name; its Track.
function Place.zoneRow(lad, zctx)
    local m, s = lad.m, lad.steps[1]
    local from = _startOf(lad, s, zctx.me.side)
    local giver = from and _giverText(from, s.q)   -- exception(nullable): a quest the index does not ship
    local runs = { { "text", HDG.Format.IconMarkup(m.icon, TRACKER_ICON) .. " " .. m.name } }
    if giver then runs[1][2], runs[2], runs[3] = runs[1][2] .. " - ", { "mark", "!" }, { "text", " " .. giver } end   -- exception(nullable): nobody known yet
    return Place.runsRow("z:" .. m.decorID, runs, "body", { enabled = true, track = _decorTrack(m, zctx), title = m.name })
end

-- { map, found = { ladder, ... } by name, zctx } for a collected decor's card, else nil.
Selectors:Register("decorQuests.zoneStarts", {
    memoized = true,
    reads = { "session.resolvers.catalog.tick", "account.collection.ownedDecorIDs", UI_PATH .. ".picks",
              "session.resolvers.questStatus.tick", "session.resolvers.questLog.tick", "session.resolvers.staticData.tick",
              "session.identity.factionGroup", "session.identity.raceID", "session.identity.classID" },
    calls = { "decorQuests.trackerTarget", "decorQuests.tracked" },
    fn = function(state, ctx)
        local t = Selectors:Call("decorQuests.trackerTarget", state, ctx)
        local lad = t and t.ladder   -- exception(nullable): nothing tracked, or a campaign waiting for a chapter
        if not (lad and lad.cur == 0 and lad.m and t.ctx.owned[lad.m.decorID]) then return nil end   -- exception(nullable): only a collected decor's card lists more
        local map = lad.steps[lad.rwAt].map
        local zctx = { me = _meOf(state), P = _newProgress(), owned = state.account.collection.ownedDecorIDs,
                       picks = state.session.ui.decorQuests.picks, tracked = Selectors:Call("decorQuests.tracked", state, ctx) }
        local found = {}
        for _, row in pairs(HDG.HousingCatalogObserver.byDecorID) do
            found[#found + 1] = Place.startsIn(row, zctx, map, lad.m.decorID)
        end
        table.sort(found, Place.byName)
        return { map = map, found = found, zctx = zctx }
    end,
})

function Place.zoneMore(out, state, ctx)
    local z = Selectors:Call("decorQuests.zoneStarts", state, ctx)
    if not z then return out end   -- exception(nullable): not a collected decor's card
    local zone, found = _zoneName(z.map), z.found
    if not (zone and found[1]) then return out end   -- exception(nullable): a map with no zone, or none start there
    out[#out + 1] = { kind = "rule", key = "zrule", height = HDG.Constants.DQ_TRACKER.ruleH }
    local head = #found == 1 and L("DQ_TRK_ZONE_STARTS_ONE") or L("DQ_TRK_ZONE_STARTS")
    out[#out + 1] = _textRow("zone", head:format(zone), "text", "body")
    for _, lad in ipairs(found) do out[#out + 1] = Place.zoneRow(lad, z.zctx) end
    return out
end

-- A lone quest's line under the rule: a repeatable's copies ("Daily - you have 2", the count
-- decorQuests.models shows), else what it is. No strip and no count (the Full mockup).
function Strip.lone(t, m)
    if not (m and m.repeats) then return t.sub end   -- exception(nullable): a one-step chapter ends no decor; a decor done once
    local kind = L(m.repeats == "daily" and "DQ_TRK_KIND_DAILY" or "DQ_GROUP_REPEATABLE")
    if not HDG.HousingCatalogObserver.byItemID[m.itemID] then return kind end   -- exception(nullable): a catalog lookup misses until it loads (login)
    return L("DQ_TRK_HAVE"):format(kind, HDG.HousingCatalogObserver:OwnedTotal(m.itemID))
end

-- A lone quest's row under the rule: its line, and done on this character the right says so,
-- as "again k/N" does on a ladder (owner 10-30: the tracker said Next on a quest Your
-- characters showed done here).
function Strip.loneRow(t, lad)
    local text = Strip.lone(t, lad.m)
    if not lad.here then return _textRow("sub", text, "text", "body") end
    return { kind = "pair", key = "sub", left = text, right = L("DQ_TRK_DONE_HERE"), height = TRACKER_LINE_H.body + 2 }
end

-- Under a rule, how far along: what it belongs to and the count ("again k/N" on a ladder done
-- before), then the strip; a lone quest just its line (the Full mockup, owner 10-30).
function Strip.progress(out, t)
    out[#out + 1] = { kind = "rule", key = "rule", height = HDG.Constants.DQ_TRACKER.ruleH }
    local lad = t.ladder
    if lad and #lad.steps == 1 then   -- exception(nullable): no ladder while a campaign waits, or for another faction's decor
        out[#out + 1] = Strip.loneRow(t, lad)
        return out
    end
    local right = (lad and lad.done) and L("DQ_TRK_AGAIN_OF"):format(lad.cur, #lad.steps) or t.count   -- exception(nullable): as above
    out[#out + 1] = { kind = "pair", key = "sub", left = t.sub, right = right, height = TRACKER_LINE_H.body + 2 }
    if lad then out[#out + 1] = Strip.row(lad) end   -- exception(nullable): as above
    return out
end

-- A ladder's body: the step to head for first, then under a rule how far along, and expanded,
-- the next steps (the Full mockup, owner 10-30); past the last step, how it ended. A lone
-- quest has no next steps, nor the arrow (trackerCanExpand) to hide them, whatever the saved
-- expanded says.
local function _ladderBody(out, t, lad, expanded)
    if lad.cur == 0 then return _finRows(out, lad, t, t.ctx) end
    _lineRows(out, lad, t.ctx, t.sub)
    Strip.progress(out, t)
    if expanded and #lad.steps > 1 then _nextRows(out, lad, t.ctx.me.side) end
    return out
end

-- A campaign's decor still to come here, each with its chapter and who starts it.
local function _waitPart(m)
    local name, at = _chapterName(m.lineID)
    local text = m.name .. " - " .. name
    local npcID = at.campaign.chapters[at.index][at.side][3]
    local giver = npcID and HDG.NPCNameResolver:ResolveName(npcID, nil)   -- exception(optional): an opener Wowhead names no giver for
    if giver then text = text .. ", " .. L("DQ_GIVER"):format(giver) end   -- exception(nullable): the name is not in yet
    return text
end

-- No chapter on offer: the game picks the next, so name what is still to come.
local function _waitRows(out, t)
    local todo, fresh = {}, 0
    for _, m in ipairs(t.ctx.ms) do
        if not t.ctx.P.here[m.decorID] then todo[#todo + 1] = _waitPart(m) end
    end
    for _, c in ipairs(t.chapters) do
        if c.cp.n == 0 and not c.cp.inLog then fresh = fresh + 1 end
    end
    out[#out + 1] = _textRow("wait", L("DQ_TRK_WAIT"), "text", "body")
    out[#out + 1] = _textRow("wait2", L("DQ_TRK_STILL_TO_COME"):format(table.concat(todo, "; "), fresh), "text", "body")
end

local function _trackerBody(t, expanded)
    local out = {}
    if t.ladder then return _ladderBody(out, t, t.ladder, expanded) end
    if t.finished then
        out[1] = _textRow("fin", L("DQ_TRK_ALL_YOURS"):format(#t.ctx.ms), "success", "subheading")
        return out
    end
    if t.other then
        out[1] = _textRow("other", L("DQ_TRK_OTHER"), "warn", "body")
    else
        _waitRows(out, t)
    end
    return Strip.progress(out, t)
end

-- ----- Compact (Config > Lists & Quest Tracker, owner 10-30) -----
-- The name and its count in the header, then the step to head for and its place line with the
-- button: no strip, no next steps, no buttons bar (the Compact mockup). Only with a step to
-- head for (an ended, waiting or other faction's tracker reads as Full), and not while
-- expanded: its arrow opens Full, and folds it back.

-- A step to head for.
function Strip.heads(t)
    return t ~= nil and t.ladder ~= nil and t.ladder.cur > 0   -- exception(nullable): nothing tracked, or a campaign waiting for a chapter
end

-- The count after the name: the Full pair row's right ("3/7 done", "again 2/7"); a lone
-- quest a repeatable's copies ("have 2", the Compact mockup), else done here; nil for a lone
-- quest done nowhere.
function Strip.compactCount(t)
    local lad = t.ladder
    if #lad.steps > 1 then return lad.done and L("DQ_TRK_AGAIN_OF"):format(lad.cur, #lad.steps) or t.count end
    local m = lad.m
    if m and m.repeats and HDG.HousingCatalogObserver.byItemID[m.itemID] then   -- exception(nullable): a catalog lookup misses until it loads (login)
        return L("DQ_TRK_HAVE_SHORT"):format(HDG.HousingCatalogObserver:OwnedTotal(m.itemID))
    end
    return lad.here and L("DQ_TRK_DONE_HERE") or nil   -- exception(nullable): a lone quest done nowhere counts nothing
end

Selectors:Register("decorQuests.trackerCompact", {
    reads = { "account.config.decorQuestTrackerStyle", "account.ui.decorQuestTracker.expanded" },
    calls = { "decorQuests.trackerTarget" },
    fn = function(state, ctx)
        if state.account.config.decorQuestTrackerStyle ~= "compact" or state.account.ui.decorQuestTracker.expanded then return false end
        return Strip.heads(Selectors:Call("decorQuests.trackerTarget", state, ctx))
    end,
})

Selectors:Register("decorQuests.trackerFull", {
    calls = { "decorQuests.trackerCompact" },
    fn = function(state, ctx) return not Selectors:Call("decorQuests.trackerCompact", state, ctx) end,
})

Selectors:Register("decorQuests.trackerRows", {
    memoized = true,
    reads = { "account.ui.decorQuestTracker.expanded", "session.resolvers.questTitles.tick", "session.npcNames.names",
              "session.resolvers.fonts.tick", "session.resolvers.questObjectives.tick", "session.resolvers.catalog.tick" },
    calls = { "decorQuests.trackerTarget", "decorQuests.trackerCompact", "decorQuests.zoneStarts" },
    fn = function(state, ctx)
        local t = Selectors:Call("decorQuests.trackerTarget", state, ctx)
        if not t then return { _textRow("empty", L("DQ_TRACKER_EMPTY"), "dim", "body") } end   -- exception(nullable): nothing tracked
        if not Selectors:Call("decorQuests.trackerCompact", state, ctx) then
            return Place.zoneMore(_trackerBody(t, state.account.ui.decorQuestTracker.expanded), state, ctx)
        end
        local out = {}
        _lineRows(out, t.ladder, t.ctx, t.sub, true)
        return out
    end,
})

Selectors:Register("decorQuests.trackerTitle", {
    -- Compact's count: a repeatable's copies, in the scheme's text colour.
    reads = { "session.resolvers.catalog.tick", "account.config.scheme" },
    calls = { "decorQuests.trackerTarget", "decorQuests.trackerCompact" },
    fn = function(state, ctx)
        local t = Selectors:Call("decorQuests.trackerTarget", state, ctx)
        if not t then return L("DQ_TRACKER_TITLE") end   -- exception(nullable): nothing tracked
        local title = t.name
        if t.icon then title = HDG.Format.IconMarkup(t.icon, TRACKER_ICON) .. " " .. title end   -- exception(nullable): a chapter that ends no decor
        local count = Selectors:Call("decorQuests.trackerCompact", state, ctx) and Strip.compactCount(t)
        if not count then return title end   -- exception(nullable): Full, or a lone quest that counts nothing
        return title .. "  " .. HDG.Theme:ColorCode("text.primary") .. count .. "|r"
    end,
})

-- The expand arrow: the tracker heads for a step with steps after it, or for the decor
-- quest itself (expanded, it says so); a lone quest has none (the Full mockup).
Selectors:Register("decorQuests.trackerCanExpand", {
    calls = { "decorQuests.trackerTarget" },
    fn = function(state, ctx)
        local t = Selectors:Call("decorQuests.trackerTarget", state, ctx)
        local lad = t and t.ladder   -- exception(nullable): nothing tracked, or a campaign waiting for a chapter
        return lad ~= nil and lad.cur > 0 and #lad.steps > 1 and (lad.cur < #lad.steps or lad.cur == lad.rwAt)
    end,
})

-- The arrow: next steps to show (trackerCanExpand), or with Compact chosen, Full to open and
-- fold back -- a lone quest's too, which has no next steps.
Selectors:Register("decorQuests.trackerArrow", {
    reads = { "account.config.decorQuestTrackerStyle" },
    calls = { "decorQuests.trackerCanExpand", "decorQuests.trackerTarget" },
    fn = function(state, ctx)
        if Selectors:Call("decorQuests.trackerCanExpand", state, ctx) then return true end
        return state.account.config.decorQuestTrackerStyle == "compact" and Strip.heads(Selectors:Call("decorQuests.trackerTarget", state, ctx))
    end,
})

Selectors:Register("decorQuests.hasTracked", {
    calls = { "decorQuests.tracked" },
    fn = function(state, ctx) return Selectors:Call("decorQuests.tracked", state, ctx) ~= nil end,
})

-- The window: the header (as tall as its title's lines, the Full mockup), the body's rows,
-- the button bar (none in Compact; it stays on an empty tracker, which keeps Details).
Selectors:Register("decorQuests.trackerDynamicRows", {
    memoized = true,   -- the title's real text layout, 3-5 calls a window refresh (review P6)
    calls = { "decorQuests.trackerRows", "decorQuests.trackerTitle", "decorQuests.trackerArrow", "decorQuests.trackerCompact" },
    fn = function(state, ctx)
        local h = TRACKER_BODY_PAD
        for _, row in ipairs(Selectors:Call("decorQuests.trackerRows", state, ctx)) do h = h + row.height end
        -- The title wraps (the Full mockup): a body row's width less the X, the settings cog
        -- and the arrow, each with the header's gap before it.
        local C = HDG.Constants.DQ_TRACKER
        local w = TRACKER_TEXT_W - (C.closeW + C.gap) - (C.cogW + C.gap)
        if Selectors:Call("decorQuests.trackerArrow", state, ctx) then w = w - (C.arrowW + C.gap) end
        local lines = HDG.TextMeasure:Lines("subheading", w, Selectors:Call("decorQuests.trackerTitle", state, ctx))
        local head = math.max(TRACKER_HEADER_H, C.headPad + lines * TRACKER_LINE_H.subheading)
        return { head, h, Selectors:Call("decorQuests.trackerCompact", state, ctx) and 0 or TRACKER_BUTTONS_H }
    end,
})

-- ----- The tracker's buttons -----

-- Ended: past a ladder's last step, or every decor of a campaign collected. Close (it stops
-- tracking) takes Stop tracking's place then (the Full mockup).
Selectors:Register("decorQuests.trackerEnded", {
    calls = { "decorQuests.trackerTarget" },
    fn = function(state, ctx)
        local t = Selectors:Call("decorQuests.trackerTarget", state, ctx)
        if not t then return false end   -- exception(nullable): nothing tracked
        return t.finished == true or (t.ladder ~= nil and t.ladder.cur == 0)   -- exception(nullable): a campaign waiting for a chapter has no ladder
    end,
})

Selectors:Register("decorQuests.trackerLive", {
    calls = { "decorQuests.hasTracked", "decorQuests.trackerEnded" },
    fn = function(state, ctx)
        return Selectors:Call("decorQuests.hasTracked", state, ctx) and not Selectors:Call("decorQuests.trackerEnded", state, ctx)
    end,
})

-- Stop tracking: while it runs, in Full (Compact has no buttons bar).
Selectors:Register("decorQuests.trackerStopShown", {
    calls = { "decorQuests.trackerLive", "decorQuests.trackerCompact" },
    fn = function(state, ctx)
        return Selectors:Call("decorQuests.trackerLive", state, ctx) and not Selectors:Call("decorQuests.trackerCompact", state, ctx)
    end,
})

-- DQ_SHOW's payload and the way in from Decor. Helpers in a table: the file is
-- near Lua's cap of 200 locals.
local Show = { UNDERWAY = "progress" }   -- the group of what is under way, in both lists

-- DQ_SHOW's payload for a decor: By Decor, its row selected, the groups it can be in unfolded.
function Show.decor(m)
    return { viewMode = "decor", decorID = m.decorID, unfold = { Show.UNDERWAY, _groupKey(m) } }
end

-- Details: DQ_SHOW's payload for what is tracked -- the decor in By Decor, else its
-- campaign in By Chain with the chapter open.
Selectors:Register("decorQuests.trackerOpen", {
    calls = { "decorQuests.trackerTarget" },
    fn = function(state, ctx)
        local t = Selectors:Call("decorQuests.trackerTarget", state, ctx)
        if not t then return nil end   -- exception(nullable): nothing tracked
        local m = t.ctx.ms[1]
        if t.key:find("^d:") then return Show.decor(m) end
        return { viewMode = "chain", chain = m.chainKey, unfold = { Show.UNDERWAY, _groupKey(m) }, chapter = t.ladder and t.ladder.lineID }   -- exception(nullable): a campaign waiting for a chapter opens none
    end,
})

-- ----- The way in from Decor (R4, pick D, owner 10-30) -----
-- Its Quest steps button shows for a decor a quest gives (its catalog row's questID, the
-- test decorQuests.models keeps) and opens Decor Quests on it with Show.decor's payload; a
-- decor two quests give opens on the one this character can take (the model's). Showing the
-- button reads the row alone: the models (about 400 KB) are built on the click, which opens
-- the tab that needs them.

-- The selected item's catalog row when a quest gives it, else nil.
function Show.row(itemID)
    if not itemID then return nil end   -- exception(nullable): nothing selected
    local row = HDG.HousingCatalogObserver:GetRow(itemID)
    return row and row.questID and row   -- exception(nullable): the catalog not in yet; a decor no quest gives
end

function Show.item(itemID, state, ctx)
    local row = Show.row(itemID)
    if not row then return nil end   -- exception(nullable): nothing selected, or a decor no quest gives
    return Show.decor(Selectors:Call("decorQuests.models", state, ctx).byDecor[row.decorID])
end

Selectors:Register("decorQuests.decorTabHasSteps", {
    reads = { "session.resolvers.catalog.tick" },
    calls = { "decor.selectedItemID" },
    fn = function(state, ctx) return Show.row(Selectors:Call("decor.selectedItemID", state, ctx)) ~= nil end,
})

Selectors:Register("decorQuests.decorTabShow", {
    reads = { "session.resolvers.catalog.tick" },
    calls = { "decor.selectedItemID", "decorQuests.models" },
    fn = function(state, ctx) return Show.item(Selectors:Call("decor.selectedItemID", state, ctx), state, ctx) end,
})

-- How many of these decor the player owns.
local function _ownedOf(ms, owned)
    local n = 0
    for _, m in ipairs(ms) do
        if owned[m.decorID] then n = n + 1 end
    end
    return n
end

-- ============================================================================
-- What the screen's own selectors build on
-- ============================================================================

HDG.QuestModels = {
    ChapterLadder = _chapterTrackLadder,
    REPEAT_GROUP = Repeats.GROUP, TREASURE_GROUP = TREASURE_GROUP, UNKNOWN_EXP = UNKNOWN_EXP, REPEAT_NOTE = Repeats.NOTE,
    OwnedOf = _ownedOf, UNDERWAY = Show.UNDERWAY, ByName = _byName, GroupKey = _groupKey, KindLabel = _kindLabel, OnlyText = _onlyText, ZoneName = _zoneName,
    IndexOf = _indexOf, IsQuestDone = _questDone, SaysQuery = _queryPass, Query = Search.query,
    DecorLadder = _decorTrackLadder, ChapterSteps = _chapterSteps, CurrentChapter = _currentChapter, Boxes = Groups.boxes,
    StartOf = _startOf, EndOf = _endOf, StepTitle = _stepTitleOf, StepWay = _stepWay, TurnInText = _turnInText,
    ChapterName = _chapterName, DecorTrack = _decorTrack, TrackButton = _trackButton, MineIDs = _mineIDs,
    NaturalStep = Pick.natural, GiverText = _giverText, CampaignChapters = _campaignChapters,
}
