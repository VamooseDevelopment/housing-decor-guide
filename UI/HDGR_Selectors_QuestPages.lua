-- HDGR_Selectors_QuestPages.lua
-- ============================================================================
-- Decor Quests' page: a decor, or a chain with its decor, standing in a room; the quests
-- that lead to it in a box at the right; and along the foot the quest to head for, or what
-- is left once it is done. By Decor and By Chain share every part: what differs is the
-- subject (decorQuests.subject). By Zone has a page of its own (HDGR_Selectors_QuestZones.lua)
-- in the same cells, so the grid and the room answer for all three here. The quests, progress and chains are
-- HDGR_Selectors_DecorQuests.lua's (HDG.QuestModels); the filters and the lists
-- HDGR_Selectors_QuestFilters.lua's.

HDG = HDG or {}
local Selectors = HDG.Selectors
local C  = HDG.Constants
local P  = C.QUEST_STAGE
local QM = HDG.QuestModels

local UI_PATH = "session.ui.decorQuests"
local TICK    = "|A:common-icon-checkmark:14:14|a "

local function _text(key) return HDG.Locale:Get(key) end
local function _paint(token, text) return HDG.Theme:ColorCode(token) .. text .. "|r" end

-- ===== What is picked =========================================================

Selectors:Register("decorQuests.selectedDecor", {
    reads = { UI_PATH .. ".selectedDecorID" },
    calls = { "decorQuests.models" },
    fn = function(state, ctx)
        local id = state.session.ui.decorQuests.selectedDecorID
        return id and Selectors:Call("decorQuests.models", state, ctx).byDecor[id]   -- exception(nullable): nothing picked yet
    end,
})
Selectors:Register("decorQuests.selectedChain", {
    reads = { UI_PATH .. ".selectedChain" },
    calls = { "decorQuests.chains" },
    fn = function(state, ctx)
        local key = state.session.ui.decorQuests.selectedChain
        return key and Selectors:Call("decorQuests.chains", state, ctx)[key]   -- exception(nullable): nothing picked yet
    end,
})
-- The decor picked among the chain's: the one clicked, else the first not collected.
Selectors:Register("decorQuests.chainDecor", {
    reads = { UI_PATH .. ".pickedDecorID", "account.collection.ownedDecorIDs" },
    calls = { "decorQuests.selectedChain" },
    fn = function(state, ctx)
        local e, first = Selectors:Call("decorQuests.selectedChain", state, ctx), nil
        if not e then return nil end   -- exception(nullable): nothing picked yet
        for _, m in ipairs(e.ms) do
            if m.decorID == state.session.ui.decorQuests.pickedDecorID then return m end
            if not first and not state.account.collection.ownedDecorIDs[m.decorID] then first = m end
        end
        return first or e.ms[1]
    end,
})

-- What the page is about: { m (the decor), chain (By Chain; nil By Decor), ladderOf (the decor
-- whose quests it lists; nil for a campaign, whose chapters have their own) }.
Selectors:Register("decorQuests.subject", {
    memoized = true,
    calls = { "decorQuests.isViewMode_zone", "decorQuests.isViewMode_chain", "decorQuests.selectedDecor", "decorQuests.selectedChain", "decorQuests.chainDecor" },
    fn = function(state, ctx)
        if Selectors:Call("decorQuests.isViewMode_zone", state, ctx) then return nil end
        if not Selectors:Call("decorQuests.isViewMode_chain", state, ctx) then
            local m = Selectors:Call("decorQuests.selectedDecor", state, ctx)
            return m and { m = m, ladderOf = m }   -- exception(nullable): nothing picked yet
        end
        local e = Selectors:Call("decorQuests.selectedChain", state, ctx)
        return e and { m = Selectors:Call("decorQuests.chainDecor", state, ctx), chain = e, ladderOf = e.far }   -- exception(nullable): nothing picked yet; a campaign has no far
    end,
})

-- A selector of the subject, and what it says while there is none.
local function _ofPage(name, blank, spec)
    local calls = { "decorQuests.subject" }
    for _, call in ipairs(spec.calls or {}) do calls[#calls + 1] = call end   -- exception(optional): some need only what is picked
    Selectors:Register("decorQuests." .. name, {
        memoized = spec.memoized, reads = spec.reads, calls = calls,
        fn = function(state, ctx)
            local x = Selectors:Call("decorQuests.subject", state, ctx)
            if not x then return blank end   -- exception(nullable): nothing picked yet
            return spec.fn(x, state, ctx)
        end,
    })
end

_ofPage("hasPick", false, { fn = function() return true end })
_ofPage("isCampaign", false, { fn = function(x) return x.chain ~= nil and x.chain.campaign ~= nil end })
_ofPage("isDecorPage", false, { fn = function(x) return x.chain == nil end })
_ofPage("isChainPage", false, { fn = function(x) return x.chain ~= nil end })

-- ===== The quests, in order ===================================================

-- What HDG.QuestModels' ladders are read against.
local LADDER_READS = { UI_PATH .. ".picks", "session.resolvers.staticData.tick", "session.resolvers.questStatus.tick",
                       "session.resolvers.questLog.tick" }
local LADDER_CALLS = { "decorQuests.models", "decorQuests.progress", "decorQuests.tracked", "decorQuests.chains", "decorQuests.chapters" }
local function _ladderCtx(state, ctx)
    local function read(name) return Selectors:Call("decorQuests." .. name, state, ctx) end
    return { me = read("models").me, P = read("progress"), picks = state.session.ui.decorQuests.picks,
             tracked = read("tracked"), chains = read("chains"), chapters = read("chapters") }
end

-- A campaign's chapters, which is shown and which is under way: { list = { { ch, cp } },
-- at, current }; no `current` between chapters, when the game has yet to pick.
-- The one opened, else the one under way, else the first not done, else the first this
-- character has quests in (the other faction's chapters hold none for it).
local function _chapterShown(list, open)
    local underWay, opened, current, first, own = QM.CurrentChapter(list), nil, nil, nil, nil
    for i, c in ipairs(list) do
        if c.ch[1] == open then opened = i end
        if c == underWay then current = i end
        if c.cp.total > 0 then
            own = own or i
            if not first and c.cp.state ~= "done" then first = i end
        end
    end
    return opened or current or first or own, current
end
_ofPage("campaign", nil, {
    memoized = true,
    reads = { UI_PATH .. ".openChapter", "session.resolvers.questStatus.tick", "session.resolvers.questLog.tick", "session.resolvers.staticData.tick" },
    calls = { "decorQuests.models" },
    fn = function(x, state, ctx)
        if not (x.chain and x.chain.campaign) then return nil end   -- exception(nullable): only By Chain, and few chains are campaigns
        local list = QM.CampaignChapters(x.chain.campaign, Selectors:Call("decorQuests.models", state, ctx).me)
        local at, current = _chapterShown(list, state.session.ui.decorQuests.openChapter)
        return { list = list, at = at, current = current }
    end,
})

-- The ladder the box along the foot heads up, and the quests box lists: the decor's, the
-- chain's longest decor's, or the shown chapter's.
_ofPage("ladder", nil, {
    memoized = true, reads = LADDER_READS,
    calls = { "decorQuests.campaign", unpack(LADDER_CALLS) },
    fn = function(x, state, ctx)
        local lctx, camp = _ladderCtx(state, ctx), Selectors:Call("decorQuests.campaign", state, ctx)
        if not camp then return QM.DecorLadder(x.ladderOf, lctx) end   -- exception(nullable): most pages are no campaign's
        lctx.ms = x.chain.ms
        return QM.ChapterLadder(camp.list[camp.at].ch[1], lctx)
    end,
})

-- [questID] = the decor it gives, over every decor.
Selectors:Register("decorQuests.rewards", {
    memoized = true,
    calls = { "decorQuests.models" },
    fn = function(state, ctx)
        local out = {}
        for _, m in ipairs(Selectors:Call("decorQuests.models", state, ctx).list) do
            local q = m.lineID and HDG.StaticData.DecorQuests:Line(m.lineID).q[m.at] or m.q
            out[q] = out[q] or {}
            table.insert(out[q], m)
        end
        return out
    end,
})

-- The decor quest q gives: By Chain only the chain's own.
local function _rewardsOf(x, rewards, q)
    local out = {}
    for _, m in ipairs(rewards[q] or {}) do   -- exception(nullable): most quests give no decor
        if not x.chain or m.chainKey == x.chain.key then out[#out + 1] = m end
    end
    return out
end
local function _icons(list)
    local out = {}
    for i = 1, math.min(#list, P.REWARDS) do
        local m = list[i]
        out[i] = { itemID = m.itemID, decorID = m.decorID, name = m.name }
    end
    return out
end

-- Where a quest picked on it is kept: { key, tracked } (DQ_PICK_STEP; what the tracker
-- follows keeps its own).
_ofPage("pickOn", nil, {
    memoized = true, calls = { "decorQuests.ladder", "decorQuests.tracked" },
    fn = function(_, state, ctx)
        local key, tracked = Selectors:Call("decorQuests.ladder", state, ctx).pickKey, Selectors:Call("decorQuests.tracked", state, ctx)
        return { key = key, tracked = tracked ~= nil and tracked.key == key }   -- exception(nullable): nothing tracked
    end,
})

-- What the ladder says of itself: isOther (this character can't take it), isDone (it, or the
-- warband, has done it), isReplay (done, and one of its quests picked again).
_ofPage("standing", nil, {
    memoized = true,
    calls = { "decorQuests.ladder", "decorQuests.progress" },
    fn = function(x, state, ctx)
        local lad, isOther = Selectors:Call("decorQuests.ladder", state, ctx), x.m.other
        if x.ladderOf then isOther = x.ladderOf.other end   -- exception(optional): a campaign's chapters are read by the picked decor
        local cur = lad.cur or 0   -- exception(nullable): one this character can't take heads nowhere
        return { isOther = isOther, isDone = lad.done, isHere = lad.here == true, cur = cur, n = #lad.steps, nDone = lad.nDone or 0,   -- exception(nullable): likewise
                 isReplay = lad.done and cur > 0 }
    end,
})

-- ===== The quests box =========================================================
-- zone      = { kind, key, label }                    over the quests that start there
-- step      = { kind, key, quest, num, title, who?, mark, isNext, isOptional, inBox, icons, isTwo, isPlain }
-- any       = { kind, key, label, inBox }             over quests to do in any order
-- fold      = { kind, key, foldKey, label }           a run of quests, put away
-- chapter   = { kind, key, lineID, num, name, mark, isNext, count, isOpen, isPlain, icons }
-- character = { kind, key, name, classFile, text, isDone }
-- note      = { kind, key, text }
-- `mark`: "done" | "warband" | nil (its number). `isPlain`: nothing to click.

local MARK = { done = "done", warband = "warband" }

local function _whoOf(lad, s, side)
    local start = QM.StartOf(lad, s, side)
    return start and QM.GiverText(start, s.q)   -- exception(nullable): a quest the index does not ship
end

-- With few quests, and none to do in any order, each has room to name its giver.
local function _isRoomy(steps)
    if #steps >= P.FEW then return false end
    for _, s in ipairs(steps) do
        if s.grp then return false end
    end
    return true
end

-- B = { x, lad, st, rewards, side, isRoomy, isPlain, openFolds, out }, and _addLadder's boxes and
-- openTo (the last quest of the run opened).
local function _addStep(B, num, inBox)
    local s, st = B.lad.steps[num], B.st
    local isNext = num == st.cur
    B.out[#B.out + 1] = {
        kind = "step", key = B.lad.pickKey .. ":" .. num, quest = s.q, num = num, title = QM.StepTitle(B.lad, s),
        who = B.isRoomy and _whoOf(B.lad, s, B.side) or nil,   -- exception(nullable): the name is not in yet
        mark = not st.isOther and not isNext and MARK[s.cat] or nil, isNext = isNext, isOptional = s.leadIn, inBox = inBox,
        isTwo = B.isRoomy, isPlain = B.isPlain or st.isOther or (s.cat == "done" and not st.isHere),   -- one done here is only done again once they all are
        icons = _icons(_rewardsOf(B.x, B.rewards, s.q)),
    }
end

-- A quest that always shows: the last one, and a chain's that give its decor.
local function _isKept(B, num)
    return num == B.st.n or (B.x.chain ~= nil and #_rewardsOf(B.x, B.rewards, B.lad.steps[num].q) > 0)
end

-- The last of a run from `num` that may be put away, and how it reads; nil when it shows.
-- Finished ones up to the one before the next; later ones once they are far enough off.
local function _runFrom(B, num)
    local st, last = B.st, num - 1
    if not st.isDone and B.lad.steps[num].cat == "done" then
        while last + 1 < st.cur - 1 and B.lad.steps[last + 1].cat == "done" and not _isKept(B, last + 1) do last = last + 1 end
        return last, "DQ_FOLD_DONE"
    end
    if num <= math.max(st.cur, 1) + P.SHOWN_AFTER then return nil end
    while last + 1 < st.n and last + 1 ~= st.cur and not _isKept(B, last + 1) do last = last + 1 end
    return last, "DQ_FOLD_LATER"
end
local function _addFold(B, num)
    if num <= B.openTo then return nil end
    local key, last, label = B.lad.pickKey .. ":" .. num, _runFrom(B, num)
    if not last or last - num + 1 < P.FOLD_MIN then return nil end   -- exception(nullable): this one shows
    if B.openFolds[key] then
        B.openTo = last   -- the whole run, not its first quest alone
        return nil
    end
    B.out[#B.out + 1] = { kind = "fold", key = "fold:" .. key, foldKey = key, label = _text(label):format(num, last) }
    return last
end

-- One quest, or its whole any-order box; the last number added.
local function _addSteps(B, num)
    local box = B.boxes[num]
    if not box then   -- exception(nullable): few quests are in one
        _addStep(B, num)
        return num
    end
    B.out[#B.out + 1] = { kind = "any", key = "any:" .. num, label = _text("DQ_ANY_ORDER"), inBox = true }
    for i = box.first, box.last do _addStep(B, i, true) end
    return box.last
end
local function _addLadder(B)
    local num, zone = 1, nil
    B.boxes, B.openTo = QM.Boxes(B.lad.steps), 0
    while num <= B.st.n do
        local last = _addFold(B, num)
        if last then
            zone = nil   -- named again after what is put away
        else
            local name = QM.ZoneName(B.lad.steps[num].map)
            if name and name ~= zone then   -- exception(nullable): a map with no zone
                B.out[#B.out + 1] = { kind = "zone", key = "zone:" .. num, label = name }
                zone = name
            end
            last = _addSteps(B, num)
        end
        num = last + 1
    end
end

local function _chapterDecor(x, lineID)
    local out = {}
    for _, m in ipairs(x.chain.ms) do
        if m.lineID == lineID then out[#out + 1] = m end
    end
    return out
end

-- The chapters, the opened one with its quests under it.
local function _addChapters(B, camp, open)
    if not B.st.isOther then B.out[1] = { kind = "zone", key = "zone:pick", label = _text("DQ_GAME_PICKS") } end
    for i, c in ipairs(camp.list) do
        local lineID, cp = c.ch[1], c.cp
        local isPart, isEmpty = cp.n > 0 and cp.n < cp.total, cp.total == 0
        B.out[#B.out + 1] = { kind = "chapter", key = "chapter:" .. lineID, lineID = lineID, num = i, name = c.ch[2],
                              mark = not isEmpty and MARK[cp.state] or nil, isPlain = isEmpty, isNext = i == camp.current, isOpen = lineID == open,
                              count = isPart and _text("DQ_N_OF_M"):format(cp.n, cp.total) or not isEmpty and tostring(cp.total) or "",
                              icons = _icons(_chapterDecor(B.x, lineID)) }
        if lineID == open then
            for num = 1, B.st.n do _addStep(B, num, true) end
        end
    end
end

_ofPage("questRows", {}, {
    memoized = true,
    reads = { UI_PATH .. ".openFolds", UI_PATH .. ".openChapter", "account.config.locale", "session.npcNames.names",
              "session.resolvers.questTitles.tick", "session.resolvers.catalog.tick" },
    calls = { "decorQuests.ladder", "decorQuests.standing", "decorQuests.campaign", "decorQuests.rewards", "decorQuests.models" },
    fn = function(x, state, ctx)
        local ui, lad, camp = state.session.ui.decorQuests, Selectors:Call("decorQuests.ladder", state, ctx), Selectors:Call("decorQuests.campaign", state, ctx)
        local B = { x = x, lad = lad, st = Selectors:Call("decorQuests.standing", state, ctx), rewards = Selectors:Call("decorQuests.rewards", state, ctx),
                    side = Selectors:Call("decorQuests.models", state, ctx).me.side, isRoomy = not camp and _isRoomy(lad.steps),
                    isPlain = camp ~= nil, openFolds = ui.openFolds, out = {} }
        if camp then _addChapters(B, camp, ui.openChapter) else _addLadder(B) end
        return B.out
    end,
})

-- ----- Your characters: what each did of it -----
-- This one live; the others as they were when Decor Quests was last opened on them
-- (DQ_ALT_SCANNED), newest first; then the ones it was never opened on.

local function _nOfM(n, total) return n == 0 and _text("DQ_ALT_NOT_STARTED") or _text("DQ_N_OF_M"):format(n, total) end

-- A scan's packed progress -> what that character did of decor d.
local function _altText(progress, d)
    local v = progress:match(" " .. d .. "=(%S+) ")
    if not v then return _text("DQ_ALT_NOT_STARTED") end   -- exception(nullable): only started decor are packed
    if v == "x" then return _text("DQ_ALT_CANT") end
    if v == "d" then return _text("DQ_STATE_DONE"), true end
    local n, total = v:match("^(%d+)/(%d+)$")
    if not n then error(("HDG.DecorQuests: alt scan %q for decor %d is not d, x or n/N"):format(v, d)) end
    return _nOfM(tonumber(n), tonumber(total))
end
local function _hereText(m, progress)
    local d = m.decorID
    if m.other then return _text("DQ_ALT_CANT") end
    if progress.here[d] then return _text("DQ_STATE_DONE"), true end
    return _nOfM(progress.nDone[d], #progress.steps[d])
end

local function _altsOf(state)
    local scanned, rest, me = {}, {}, state.session.identity.charKey
    local alts, characters = state.account.decorQuests.alts, state.account.characters
    for key, alt in pairs(alts) do
        local c = characters[key]
        if key ~= me and not (c and c.hidden) then scanned[#scanned + 1] = { key = key, alt = alt } end   -- exception(nullable): a scanned character the roster has not met
    end
    for key, c in pairs(characters) do
        if key ~= me and not c.hidden and not alts[key] then rest[#rest + 1] = { key = key, c = c } end
    end
    table.sort(scanned, function(a, b)
        if a.alt.at ~= b.alt.at then return a.alt.at > b.alt.at end
        return a.key < b.key
    end)
    table.sort(rest, function(a, b) return a.key < b.key end)
    return scanned, rest
end

local function _characterRow(key, name, classFile, text, isDone)
    return { kind = "character", key = "character:" .. key, name = name, classFile = classFile, text = text, isDone = isDone == true }
end

_ofPage("characterRows", {}, {
    memoized = true,
    reads = { "account.decorQuests.alts", "account.characters.*.hidden", "account.characters.*.name", "account.characters.*.classFile",
              "session.identity.charKey", "session.identity.name", "session.identity.classFile", "account.config.locale" },
    calls = { "decorQuests.progress" },
    fn = function(x, state, ctx)
        local m, me = x.ladderOf or x.m, state.session.identity   -- exception(optional): a campaign's chapters are not in the scans, its decor are
        local out = { _characterRow("me", me.name, me.classFile, _hereText(m, Selectors:Call("decorQuests.progress", state, ctx))) }
        local scanned, rest = _altsOf(state)
        for _, a in ipairs(scanned) do out[#out + 1] = _characterRow(a.key, a.alt.name, a.alt.classFile, _altText(a.alt.progress, m.decorID)) end
        for _, r in ipairs(rest) do out[#out + 1] = _characterRow(r.key, r.c.name, r.c.classFile, _text("DQ_ALT_UNCHECKED")) end
        if #rest > 0 then out[#out + 1] = { kind = "note", key = "note:check", text = _text("DQ_ALTS_HOW") } end
        return out
    end,
})

-- ----- The box itself -----

Selectors:Register("decorQuests.isCharacters", {
    calls = { "decorQuests.boxTab" },
    fn = function(state, ctx) return Selectors:Call("decorQuests.boxTab", state, ctx) == "characters" end,
})
-- A decor of one quest has nothing to list: the box along the foot says it all, and the
-- picture takes the room. Its Characters button opens the box.
_ofPage("isLone", false, {
    calls = { "decorQuests.standing" },
    fn = function(x, state, ctx) return x.chain == nil and Selectors:Call("decorQuests.standing", state, ctx).n == 1 end,
})
_ofPage("showBox", false, {
    calls = { "decorQuests.isLone", "decorQuests.isCharacters" },
    fn = function(_, state, ctx)
        return not Selectors:Call("decorQuests.isLone", state, ctx) or Selectors:Call("decorQuests.isCharacters", state, ctx)
    end,
})
_ofPage("boxRows", {}, {
    calls = { "decorQuests.isCharacters", "decorQuests.characterRows", "decorQuests.questRows" },
    fn = function(_, state, ctx)
        return Selectors:Call(Selectors:Call("decorQuests.isCharacters", state, ctx) and "decorQuests.characterRows" or "decorQuests.questRows", state, ctx)
    end,
})

local function _questCount(n) return n == 1 and _text("DQ_ONE_QUEST") or _text("DQ_N_QUESTS"):format(n) end
_ofPage("boxTitle", "", {
    reads = { "account.config.locale" }, calls = { "decorQuests.isCharacters", "decorQuests.campaign", "decorQuests.standing" },
    fn = function(_, state, ctx)
        if Selectors:Call("decorQuests.isCharacters", state, ctx) then return _text("DQ_CHARACTERS") end
        local camp, st = Selectors:Call("decorQuests.campaign", state, ctx), Selectors:Call("decorQuests.standing", state, ctx)
        if camp then return _text("DQ_N_CHAPTERS"):format(#camp.list) end
        if st.isOther then return _questCount(st.n) end
        if st.isHere then return _text("DQ_ALL_N_DONE"):format(st.n) end
        return st.nDone == 0 and _questCount(st.n) or _text("DQ_N_OF_M_DONE"):format(st.nDone, st.n)
    end,
})
_ofPage("boxTabText", "", {
    reads = { "account.config.locale" }, calls = { "decorQuests.isCharacters", "decorQuests.isCampaign" },
    fn = function(_, state, ctx)
        if not Selectors:Call("decorQuests.isCharacters", state, ctx) then return _text("DQ_CHARACTERS") end
        return _text(Selectors:Call("decorQuests.isCampaign", state, ctx) and "DQ_CHAPTERS" or "DQ_QUESTS")
    end,
})
_ofPage("showProgress", false, {
    calls = { "decorQuests.isCharacters", "decorQuests.isCampaign", "decorQuests.isLone", "decorQuests.standing" },
    fn = function(_, state, ctx)
        for _, name in ipairs({ "isCharacters", "isCampaign", "isLone" }) do
            if Selectors:Call("decorQuests." .. name, state, ctx) then return false end
        end
        return not Selectors:Call("decorQuests.standing", state, ctx).isOther
    end,
})
_ofPage("progressPart", 0, {
    calls = { "decorQuests.standing" },
    fn = function(_, state, ctx)
        local st = Selectors:Call("decorQuests.standing", state, ctx)
        return st.isHere and 1 or st.nDone / st.n
    end,
})

-- ===== The box along the foot =================================================

Selectors:Register("decorQuests.isPickFolded", {
    reads = { "account.ui.decorQuests.pickFolded" },
    fn = function(state) return state.account.ui.decorQuests.pickFolded end,
})
Selectors:Register("decorQuests.isPickOpen", {
    calls = { "decorQuests.isPickFolded" },
    fn = function(state, ctx) return not Selectors:Call("decorQuests.isPickFolded", state, ctx) end,
})

-- What it is about: "done" | "missing" (nothing to head for), "none" (a campaign with no
-- decor for this side), "chapter", else "quest".
_ofPage("footKind", "quest", {
    calls = { "decorQuests.standing", "decorQuests.isCampaign", "decorQuests.progress" },
    fn = function(x, state, ctx)
        local st = Selectors:Call("decorQuests.standing", state, ctx)
        if Selectors:Call("decorQuests.isCampaign", state, ctx) then return st.isOther and "none" or "chapter" end
        if st.isDone and not st.isReplay and not st.isOther then
            return Selectors:Call("decorQuests.progress", state, ctx).state[x.m.decorID] == "missing" and "missing" or "done"
        end
        return "quest"
    end,
})

-- The quest it shows: the one to head for; the first of one this character can't take; the
-- last of a chapter that is done.
_ofPage("footStep", nil, {
    calls = { "decorQuests.ladder", "decorQuests.standing" },
    fn = function(x, state, ctx)
        local lad, st = Selectors:Call("decorQuests.ladder", state, ctx), Selectors:Call("decorQuests.standing", state, ctx)
        if st.isOther then return lad.steps[1] end
        return lad.steps[st.cur > 0 and st.cur or st.n]
    end,
})

-- Who sells more copies: one this side can shop at first.
_ofPage("footVendor", nil, {
    reads = { "session.resolvers.catalog.tick" }, calls = { "decorQuests.models" },
    fn = function(x, state, ctx)
        local row = HDG.HousingCatalogObserver.byDecorID[x.m.decorID]
        if not row.vendors then return nil end   -- exception(optional): a decor no vendor sells
        return HDG.VendorRank.MapVendor(row.vendors, Selectors:Call("decorQuests.models", state, ctx).me.side) or HDG.VendorRank.Pick(row)
    end,
})

local FOOT_CALLS = { "decorQuests.footKind", "decorQuests.footStep", "decorQuests.footVendor", "decorQuests.ladder", "decorQuests.standing", "decorQuests.models" }
local FOOT_READS = { "account.config.locale", "session.resolvers.questTitles.tick", "session.resolvers.questLog.tick", "session.npcNames.names" }
-- F = { x, kind, step, vendor, lad, st, side, isVendor (its map and buttons are the vendor's) }.
local function _footOf(x, state, ctx)
    local function read(name) return Selectors:Call("decorQuests." .. name, state, ctx) end
    local F = { x = x, kind = read("footKind"), step = read("footStep"), vendor = read("footVendor"), lad = read("ladder"),
                st = read("standing"), side = read("models").me.side }
    F.isVendor = F.kind == "done" or F.kind == "missing"
    return F
end
local function _inLog(F) return F.step.cat ~= "done" and HDG.QuestNameResolver:IsOnQuest(F.step.q) end

-- The spot its map shows and its buttons lead to: { mapID, x, y, name, zone, side, face, num };
-- no x and y while only the zone is known; nil with neither.
local function _questSpot(F)
    local s, start = F.step, QM.StartOf(F.lad, F.step, F.side)
    local name, zone = QM.StepTitle(F.lad, s), QM.ZoneName(s.map)
    local num = F.st.n > 1 and not F.st.isOther and s.num or nil
    if start and start.x then return { mapID = start.map, x = start.x, y = start.y, name = name, zone = zone, face = "quest", num = num } end   -- exception(nullable): no start recorded
    return zone and { mapID = s.map, name = name, zone = zone, face = "quest" }   -- exception(nullable): a quest nobody has placed
end
local function _vendorSpot(v)
    if not v then return nil end   -- exception(nullable): nobody sells it
    if v.canWaypoint then return { mapID = v.mapID, x = v.x, y = v.y, name = v.name, zone = v.zone, side = v.side } end
    return v.mapID and { mapID = v.mapID, name = v.name, zone = v.zone }   -- exception(nullable): a vendor nobody has placed
end
_ofPage("footSpot", nil, { memoized = true, reads = FOOT_READS, calls = FOOT_CALLS, fn = function(x, state, ctx)
    local F = _footOf(x, state, ctx)
    if F.isVendor then return _vendorSpot(F.vendor) end
    if F.kind == "none" then return nil end
    return _questSpot(F)
end })
-- The map to ask the game about (HDG.QuestOffers): the shown quest's, while it is still to pick up.
_ofPage("offerMap", nil, { reads = FOOT_READS, calls = FOOT_CALLS, fn = function(x, state, ctx)
    local F = _footOf(x, state, ctx)
    if F.kind ~= "quest" or F.st.isOther or F.step.cat == "done" or _inLog(F) then return nil end
    local s = _questSpot(F)
    return s and s.x and s.mapID or nil   -- exception(nullable): a quest nobody has placed (QM.IsHeldBack)
end })
_ofPage("mapPoint", nil, { memoized = true, calls = { "decorQuests.footSpot" }, fn = function(_, state, ctx)
    local s = Selectors:Call("decorQuests.footSpot", state, ctx)
    if not s then return nil end   -- exception(nullable): nowhere known
    if not s.x then return { mapID = s.mapID, name = s.name, zone = s.zone, noPin = true } end   -- exception(nullable): the zone alone
    return { mapID = s.mapID, x = s.x / 100, y = s.y / 100, name = s.name, zone = s.zone, face = s.face, num = s.num }
end })

-- The primary button: the quest's own way there (HDG.Waypoints:FollowQuestStep), or the vendor's
-- waypoint. nil with nothing to lead to, and for a character who can't take the quest.
_ofPage("footWay", nil, { memoized = true, reads = FOOT_READS, calls = FOOT_CALLS, fn = function(x, state, ctx)
    local F = _footOf(x, state, ctx)
    if F.isVendor or F.st.isOther then return nil end   -- "none" is always another's
    local lad = setmetatable({ cur = F.step.num }, { __index = F.lad })   -- a finished chapter heads nowhere: its last quest stands in
    local way = QM.StepWay(lad, F.side)
    return way.enabled and way or nil
end })
Selectors:Register("decorQuests.hasSpot", {
    calls = { "decorQuests.footSpot" },
    fn = function(state, ctx)
        local s = Selectors:Call("decorQuests.footSpot", state, ctx)
        return s ~= nil and s.x ~= nil
    end,
})
Selectors:Register("decorQuests.hasWay", {
    calls = { "decorQuests.footWay", "decorQuests.hasSpot" },
    fn = function(state, ctx) return Selectors:Call("decorQuests.footWay", state, ctx) ~= nil or Selectors:Call("decorQuests.hasSpot", state, ctx) end,   -- exception(false-positive): either leads somewhere
})
Selectors:Register("decorQuests.hasMapPoint", {
    calls = { "decorQuests.mapPoint" },
    fn = function(state, ctx) return Selectors:Call("decorQuests.mapPoint", state, ctx) ~= nil end,
})
Selectors:Register("decorQuests.wayText", {
    reads = { "account.config.locale" }, calls = { "decorQuests.footWay" },
    fn = function(state, ctx)
        local way = Selectors:Call("decorQuests.footWay", state, ctx)
        return _text(way and way.questID and "DQ_TRK_WAY_ARROW" or "ACQ_WAYPOINT")   -- exception(nullable): the vendor's
    end,
})

-- ----- What it says -----

local function _where(s)
    if not s then return nil end   -- exception(nullable): nowhere known
    if not s.x then return s.zone end   -- exception(nullable): the zone alone
    return (s.zone or "") .. "  " .. HDG.RecipeModels.Coords(s.x, s.y)   -- exception(nullable): a map with no zone
end

-- Where a pick can go back to: the quest that would be next without it, "" with none.
_ofPage("backText", "", {
    reads = { "account.config.locale" }, calls = { "decorQuests.standing", "decorQuests.progress", "decorQuests.footKind" },
    fn = function(x, state, ctx)
        local st = Selectors:Call("decorQuests.standing", state, ctx)
        if Selectors:Call("decorQuests.footKind", state, ctx) ~= "quest" or st.isOther then return "" end
        local natural = QM.NaturalStep(x.ladderOf, Selectors:Call("decorQuests.progress", state, ctx))
        if natural == st.cur then return "" end
        return natural == 0 and _text("DQ_BACK") or _text("DQ_BACK_TO"):format(natural)
    end,
})
_ofPage("canGoBack", false, {
    calls = { "decorQuests.backText" },
    fn = function(_, state, ctx) return Selectors:Call("decorQuests.backText", state, ctx) ~= "" end,
})

local function _firstBy(m, completions)
    local by = completions[m.q]
    for _, id in ipairs(m.twins or {}) do by = by or completions[id] end   -- exception(optional): most decor quests have no twin
    return by   -- exception(nullable): done before HDG kept count
end
local function _doneTitle(F, completions)
    local by = _firstBy(F.x.m, completions)
    local name = by and HDG.Theme:ClassName(by.name, by.class)
    if F.st.isHere then return name and _text("DQ_DONE_FIRST_BY"):format(name) or _text("DQ_STATE_DONE") end
    return _text("DQ_DONE_BY"):format(name or _text("DQ_ANOTHER_CHARACTER"))
end
local function _chapterTitle(F, camp)
    local name = camp.list[camp.at].ch[2]
    if F.st.isDone and not F.st.isReplay then return _text("DQ_CHAPTER_IS_DONE"):format(name) end
    return _text(camp.at == camp.current and "DQ_NEXT_CHAPTER_QUEST" or "DQ_CHAPTER_QUEST"):format(name, F.step.num, F.st.n)
end
local function _questTitle(F, isPicked)
    if F.st.isOther then return _text("DQ_STARTS_WITH") end
    if isPicked then return _text("DQ_HEADING_FOR"):format(F.st.cur, F.st.n) end
    return F.st.n > 1 and _text("DQ_NEXT_QUEST"):format(F.st.cur, F.st.n) or _text("DQ_THE_QUEST")
end
_ofPage("footTitle", "", {
    reads = { "account.questCompletions", "account.config.scheme", unpack(FOOT_READS) },
    calls = { "decorQuests.canGoBack", "decorQuests.campaign", unpack(FOOT_CALLS) },
    fn = function(x, state, ctx)
        local F = _footOf(x, state, ctx)
        if F.kind == "missing" then return _paint("semantic.warning", _text("DQ_MISSING_TITLE")) end
        if F.kind == "none" then return QM.OnlyText(x.m) end
        if F.kind == "done" then return _doneTitle(F, state.account.questCompletions) end
        if F.kind == "chapter" then return _chapterTitle(F, Selectors:Call("decorQuests.campaign", state, ctx)) end
        return _questTitle(F, Selectors:Call("decorQuests.canGoBack", state, ctx))
    end,
})
-- Under it, in gold: the quest's name, or who sells more copies.
_ofPage("footName", "", {
    reads = FOOT_READS, calls = FOOT_CALLS,
    fn = function(x, state, ctx)
        local F = _footOf(x, state, ctx)
        if F.kind == "none" or F.kind == "missing" then return "" end
        if F.kind == "done" then return F.vendor and _text("DQ_MORE_FROM"):format(F.vendor.name) or "" end
        return QM.StepTitle(F.lad, F.step)
    end,
})
_ofPage("hasFootName", false, {
    calls = { "decorQuests.footName" },
    fn = function(_, state, ctx) return Selectors:Call("decorQuests.footName", state, ctx) ~= "" end,
})

-- "From Aldrel", "Given when you reach Nagrand", or that nobody has recorded it.
local function _fromLine(F)
    local start = QM.StartOf(F.lad, F.step, F.side)
    local zone = start and HDG.StaticData.DecorQuests:GameGives(start, F.step.q) and QM.ZoneName(F.step.map)   -- exception(nullable): a map with no zone
    if zone then return _text("DQ_GIVEN_REACH"):format(zone) end
    if not start then return _text("DQ_NO_START") end   -- exception(nullable): a quest the index does not ship
    local who = QM.GiverText(start, F.step.q)
    if who then return _text("DQ_FROM"):format(who) end
    return not start.npcID and _text("DQ_NO_START") or nil   -- exception(nullable): the name is not in yet
end
local function _logLine(F)
    if not _inLog(F) then return nil end
    local line = _paint("semantic.success", _text("DQ_IN_LOG") .. ".")
    local turnIn = QM.TurnInText(QM.EndOf(F.lad, F.step, F.side), F.step.q, "DQ_LOG_")
    return turnIn and line .. " " .. turnIn or line   -- exception(nullable): nobody says who takes it back
end

-- The game offers it to this character later, not now.
local function _heldLine(F, spot)
    if F.step.cat == "done" or F.st.isOther or not spot then return nil end   -- exception(nullable): a quest nobody has placed
    return QM.IsHeldBack(F.x.m, F.step.q, F.side, spot.mapID, spot.x) and _paint("semantic.warning", QM.HeldText(F.step.q, F.side)) or nil
end

-- The next quest from `num` on that gives this page's decor, and what it gives.
local function _giftAfter(F, rewards, num)
    if not F.x.chain then return F.st.n, { F.x.m } end
    for i = num, F.st.n do
        local list = _rewardsOf(F.x, rewards, F.lad.steps[i].q)
        if #list > 0 then return i, list end
    end
end
local function _giftNames(F, list)
    if not F.x.chain then return _text("DQ_THE_DECOR") end
    if #list == 1 then return list[1].name end
    return _text("DQ_AND"):format(list[1].name, list[2].name)
end
-- "3 more quests after this, then the decor.", or that this one gives it.
local function _leftLine(F, rewards)
    if F.st.n == 1 then return nil end
    local at, list = _giftAfter(F, rewards, F.step.num)
    if not at then return nil end   -- exception(nullable): past the chain's last decor
    local left = at - F.step.num
    if left == 0 then return _text("DQ_GIVES_YOU"):format(_giftNames(F, list)) end
    local gift = _giftNames(F, list)
    local line = left == 1 and _text("DQ_LEFT_ONE"):format(gift) or _text("DQ_LEFT_MORE"):format(left, gift)
    local lineID = F.lad.lineID
    if lineID > C.DQ_OWN_ROAD_ID or HDG.StaticData.DecorQuests:Line(lineID).n <= C.DQ_WHOLE_ZONE_STEPS then return line end
    return line .. " " .. _text("DQ_WHOLE_ZONE")
end

local SAY = {}
function SAY.none(F) return { _text("DQ_NONE_SIDE"):format(F.x.m.who) } end
function SAY.missing(F, spot)
    return { _text("DQ_MISSING_WHY"), F.vendor and _text("DQ_MISSING_ALSO_SOLD"):format(F.vendor.name, _where(spot) or F.vendor.zone or "?") }   -- exception(nullable): a vendor the augment has no zone for
end
function SAY.done(F, spot)
    return { F.vendor and (_where(spot) or F.vendor.zone) or _text("DQ_NOBODY_SELLS"),   -- exception(nullable): a vendor nobody has placed
             F.st.n > 1 and _text("DQ_DO_AGAIN") or nil }
end
function SAY.chapter(F, spot)
    local names = {}
    for i, m in ipairs(_chapterDecor(F.x, F.lad.lineID)) do names[i] = m.name end
    return { _fromLine(F) or "", _where(spot) or "", _logLine(F) or "",   -- exception(nullable): "" says nothing
             #names > 0 and _text("DQ_CHAPTER_GIVES"):format(table.concat(names, ", ")) or _text("DQ_CHAPTER_GIVES_NONE") }
end
function SAY.quest(F, spot, rewards)
    local last
    if F.st.isOther then last = _paint("semantic.warning", _text("DQ_NOT_YOURS"):format(QM.OnlyText(F.x.ladderOf)))
    elseif F.x.m.repeats then last = _text(QM.REPEAT_NOTE[F.x.m.repeats])
    else last = _leftLine(F, rewards) end
    return { _fromLine(F) or "", _where(spot) or "", _logLine(F) or _heldLine(F, spot) or "", last or "" }   -- exception(nullable): "" says nothing
end
_ofPage("footText", "", {
    memoized = true,
    reads = { "account.config.scheme", "session.resolvers.questOffers.tick", "session.resolvers.questStatus.tick", unpack(FOOT_READS) },
    calls = { "decorQuests.footSpot", "decorQuests.rewards", unpack(FOOT_CALLS) },
    fn = function(x, state, ctx)
        local F, lines = _footOf(x, state, ctx), {}
        local said = SAY[F.kind](F, Selectors:Call("decorQuests.footSpot", state, ctx), Selectors:Call("decorQuests.rewards", state, ctx))
        for i = 1, 4 do
            if said[i] and said[i] ~= "" then lines[#lines + 1] = said[i] end
        end
        return table.concat(lines, "\n")
    end,
})
_ofPage("foldedText", "", {
    reads = FOOT_READS, calls = { "decorQuests.footSpot", unpack(FOOT_CALLS) },
    fn = function(x, state, ctx)
        local F, where = _footOf(x, state, ctx), _where(Selectors:Call("decorQuests.footSpot", state, ctx)) or ""   -- exception(nullable): nowhere known
        if F.kind == "none" then return QM.OnlyText(x.m) end
        if not F.isVendor then return _text("DQ_FOLDED_NEXT"):format(QM.StepTitle(F.lad, F.step), where) end
        return F.vendor and _text("DQ_FOLDED_MORE"):format(F.vendor.name, where) or _text("DQ_STATE_DONE")
    end,
})

-- ----- Its other buttons -----

-- Track follows the ladder on show: { key, quest, on, rows, tip, again }.
_ofPage("track", nil, {
    memoized = true, reads = LADDER_READS,
    calls = { "decorQuests.ladder", "decorQuests.standing", unpack(LADDER_CALLS) },
    fn = function(x, state, ctx)
        local lctx, lad, st = _ladderCtx(state, ctx), Selectors:Call("decorQuests.ladder", state, ctx), Selectors:Call("decorQuests.standing", state, ctx)
        if st.isOther then return nil end
        if x.ladderOf then return QM.DecorTrack(x.ladderOf, lctx) end   -- exception(optional): a campaign's is the shown chapter's
        local b = QM.TrackButton(lad.pickKey, lad.steps[st.cur > 0 and st.cur or 1].q, QM.MineIDs(x.chain.ms), lctx)
        b.again = lad.done
        return b
    end,
})
_ofPage("trackCampaign", nil, {
    memoized = true, reads = LADDER_READS,
    calls = { "decorQuests.isCampaign", "decorQuests.standing", unpack(LADDER_CALLS) },
    fn = function(x, state, ctx)
        if not Selectors:Call("decorQuests.isCampaign", state, ctx) or Selectors:Call("decorQuests.standing", state, ctx).isOther then return nil end
        return QM.TrackButton(x.chain.key, nil, QM.MineIDs(x.chain.ms), _ladderCtx(state, ctx))
    end,
})
for name, key in pairs({ track = "DQ_TRACK", trackCampaign = "DQ_TRACK_CAMPAIGN" }) do
    local source = "decorQuests." .. name
    _ofPage(name .. "Text", "", {
        reads = { "account.config.locale" }, calls = { source, "decorQuests.isCampaign" },
        fn = function(_, state, ctx)
            local b = Selectors:Call(source, state, ctx)
            if b and b.on then return _text("DQ_TRACKING") end   -- exception(nullable): nothing this character can follow
            if name == "track" and Selectors:Call("decorQuests.isCampaign", state, ctx) then return _text("DQ_TRACK_CHAPTER") end
            return _text(key)
        end,
    })
    _ofPage(name .. "On", false, { calls = { source }, fn = function(_, state, ctx)
        local b = Selectors:Call(source, state, ctx)
        return b ~= nil and b.on
    end })
end
-- Nothing to follow once it is done, until one of its quests is picked again.
_ofPage("canTrack", false, { calls = { "decorQuests.track", "decorQuests.footKind" }, fn = function(_, state, ctx)
    local kind = Selectors:Call("decorQuests.footKind", state, ctx)
    return (kind == "quest" or kind == "chapter") and Selectors:Call("decorQuests.track", state, ctx) ~= nil
end })
_ofPage("canTrackCampaign", false, { calls = { "decorQuests.trackCampaign" }, fn = function(_, state, ctx)
    return Selectors:Call("decorQuests.trackCampaign", state, ctx) ~= nil
end })

-- By Decor: to the chain, when it has more to give.
_ofPage("chainOf", nil, { calls = { "decorQuests.chains" }, fn = function(x, state, ctx)
    if x.chain or not x.m.chainKey then return nil end   -- exception(nullable): a lone quest is in no chain
    local e = Selectors:Call("decorQuests.chains", state, ctx)[x.m.chainKey]
    return #e.ms > 1 and e or nil
end })
_ofPage("chainOfText", "", { reads = { "account.config.locale" }, calls = { "decorQuests.chainOf" }, fn = function(_, state, ctx)
    local e = Selectors:Call("decorQuests.chainOf", state, ctx)
    return e and _text("DQ_N_IN_CHAIN"):format(#e.ms) or ""   -- exception(nullable): this decor alone
end })
_ofPage("hasChainOf", false, { calls = { "decorQuests.chainOf" }, fn = function(_, state, ctx)
    return Selectors:Call("decorQuests.chainOf", state, ctx) ~= nil
end })

-- ===== The name over the page =================================================

local LONG_CHAIN = 30   -- letters; a longer name than this gives way to "Quest chain"

local function _decorFacts(m)
    local exp = QM.GroupKey(m):match("^E:(.+)$") or m.exps[1]
    local name = m.lineName and #m.steps > 1 and m.lineName or QM.KindLabel(m.repeats and "repeatable" or m.kind)   -- exception(nullable): a lone quest has no line
    if #name > LONG_CHAIN then name = QM.KindLabel("chain") end
    exp = HDG.QuestFilters.Label("exp", exp)
    return name == exp and name or name .. "    " .. exp
end
_ofPage("pageName", "", { fn = function(x) return x.chain and x.chain.name or x.m.name end })
_ofPage("pageFacts", "", { reads = { "account.config.locale" }, fn = function(x)
    local e = x.chain
    if not e then return _decorFacts(x.m) end
    return (e.campaign and _text("DQ_CAMPAIGN_FACTS"):format(e.n) or _questCount(e.n)) .. "    " .. HDG.QuestFilters.Label("exp", e.exps[1])
end })
_ofPage("pageOwned", "", {   -- on the picture: the ondark colours
    reads = { "account.config.locale", "account.config.scheme", "account.collection.ownedDecorIDs" },
    calls = { "decorQuests.haveText" },
    fn = function(x, state, ctx)
        local owned = state.account.collection.ownedDecorIDs
        if x.chain then
            local got, n = QM.OwnedOf(x.chain.ms, owned), #x.chain.ms
            local text = _text("DQ_CHAIN_COLLECTED"):format(got, n)
            return got == n and TICK .. _paint("ondark.success", text) or text
        end
        if x.m.repeats then return Selectors:Call("decorQuests.haveText", state, ctx)(x.m) end
        if owned[x.m.decorID] then return TICK .. _paint("ondark.success", _text("DQ_IN_COLLECTION")) end
        return _paint("ondark.warning", _text("DQ_NOT_IN_COLLECTION"))
    end,
})
_ofPage("inDecorText", "", { reads = { "account.config.locale" }, fn = function(x)
    return _text(x.chain and #x.chain.ms > 1 and "DQ_ALL_IN_DECOR" or "ACQ_SHOW_IN_DECOR")
end })
_ofPage("wowheadUrl", nil, {
    calls = { "decorQuests.footStep", "decorQuests.footKind" },
    fn = function(x, state, ctx)
        local isQuest = Selectors:Call("decorQuests.footKind", state, ctx) == "quest"
        return ("https://www.wowhead.com/quest=%d?utm_source=hdg"):format(isQuest and Selectors:Call("decorQuests.footStep", state, ctx).q or x.m.q)
    end,
})

-- ===== Sizes ==================================================================

local ROW_HEIGHT = { zone = P.ZONE, any = P.ANY, fold = P.FOLD, chapter = P.CHAPTER, character = P.CHARACTER, note = P.NOTE }
HDG.QuestModels.RowHeight = function(row)
    if row.kind == "step" then return row.isTwo and P.STEP_TWO or P.STEP end
    return ROW_HEIGHT[row.kind]
end

-- As tall as its words need, up to a height that leaves the picture its size.
_ofPage("pickHeight", 0, {
    reads = { "session.resolvers.fonts.tick" },
    calls = { "decorQuests.isPickFolded", "decorQuests.hasMapPoint", "decorQuests.hasFootName", "decorQuests.footText" },
    fn = function(_, state, ctx)
        if Selectors:Call("decorQuests.isPickFolded", state, ctx) then return P.PICK_FOLDED end
        local width = Selectors:Call("decorQuests.hasMapPoint", state, ctx) and P.TEXT_WIDTH or P.TEXT_WIDTH_NO_MAP
        local height = P.PICK_HEAD + P.PICK_FOOT + (Selectors:Call("decorQuests.hasFootName", state, ctx) and P.PICK_QUEST or 0)
        for line in Selectors:Call("decorQuests.footText", state, ctx):gmatch("[^\n]+") do
            height = height + HDG.TextMeasure:Lines("body", width, line) * P.LINE
        end
        return P.PICK_PAD + math.min(P.PICK_MOST, math.max(P.PICK_BODY, height))
    end,
})
local function _barHeight(state, ctx)
    local S = C.DECOR_STAGE
    return Selectors:Call("decorQuests.menusOpen", state, ctx) and S.BAR_ROW + S.BAR_PAD or 0
end
QM.BarHeight = _barHeight   -- By Zone stands under the same bar
-- As tall as its list, up to the box along the foot.
_ofPage("boxHeight", 0, {
    calls = { "decorQuests.menusOpen", "decorQuests.pickHeight", "decorQuests.boxRows", "decorQuests.showProgress" },
    fn = function(_, state, ctx)
        local bar = _barHeight(state, ctx)
        local most = P.ROOM - P.BOX_TOP - Selectors:Call("decorQuests.pickHeight", state, ctx) - P.BOX_GAP - (bar > 0 and bar + P.BAR_GAP or 0)
        local height = P.BOX_PAD + (Selectors:Call("decorQuests.showProgress", state, ctx) and P.BOX_PROGRESS or 0)
        for _, row in ipairs(Selectors:Call("decorQuests.boxRows", state, ctx)) do height = height + QM.RowHeight(row) end
        return math.min(most, height)
    end,
})
Selectors:Register("decorQuests.gridRows", {
    calls = { "decorQuests.menusOpen", "decorQuests.boxHeight", "decorQuests.pickHeight", "decorQuests.zoneBoxHeight", "decorQuests.zoneFootHeight" },
    fn = function(state, ctx)
        local function both(a, b) return Selectors:Call(a, state, ctx) + Selectors:Call(b, state, ctx) end   -- either view's page is 0 while the other shows
        return { _barHeight(state, ctx), P.BOX_TOP, both("decorQuests.boxHeight", "decorQuests.zoneBoxHeight"), "fill",
                 both("decorQuests.pickHeight", "decorQuests.zoneFootHeight") }
    end,
})

-- ----- A chain's decor, each a tile -----

_ofPage("showTiles", false, { fn = function(x) return x.chain ~= nil and #x.chain.ms > 1 end })
-- Two across; two of them stand one over the other, the last of three takes the width.
_ofPage("tileColumns", 1, { fn = function(x) return x.chain ~= nil and #x.chain.ms > 2 and 2 or 1 end })
_ofPage("tileWidth", P.TILES_WIDTH, { calls = { "decorQuests.tileColumns" }, fn = function(_, state, ctx)
    local across, room = Selectors:Call("decorQuests.tileColumns", state, ctx), P.TILES_WIDTH - P.TILES_GUTTER
    return math.floor((room - (across - 1) * P.TILE_GAP) / across)
end })
_ofPage("tileHeight", P.TILE_MIN, {
    calls = { "decorQuests.tileColumns", "decorQuests.pickHeight", "decorQuests.menusOpen" },
    fn = function(x, state, ctx)
        local n, bar = x.chain and #x.chain.ms or 1, _barHeight(state, ctx)
        local lines = math.ceil(n / Selectors:Call("decorQuests.tileColumns", state, ctx))
        local room = P.ROOM - P.TILES_TOP - P.TILES_FOOT - Selectors:Call("decorQuests.pickHeight", state, ctx) - bar
        return math.max(P.TILE_MIN, math.min(n < 4 and P.TILE_MOST or P.TILE_MOST_MANY, math.floor(room / lines) - P.TILE_GAP))
    end,
})
_ofPage("tiles", {}, {
    memoized = true,
    reads = { "account.collection.ownedDecorIDs", "session.resolvers.catalog.tick" },   -- a picture is the catalog's: a new list repaints them
    calls = { "decorQuests.tileHeight" },
    fn = function(x, state, ctx)
        local out, e = {}, x.chain
        if not e then return out end   -- exception(nullable): By Decor has one picture
        for i, m in ipairs(e.ms) do
            local isWide = #e.ms == 3 and i == 3
            out[i] = { key = "t:" .. m.decorID, decorID = m.decorID, itemID = m.itemID, name = m.name,
                       isOwned = state.account.collection.ownedDecorIDs[m.decorID] == true,
                       fullWidth = isWide or nil, height = isWide and Selectors:Call("decorQuests.tileHeight", state, ctx) or nil }
        end
        return out
    end,
})

-- The room it stands in: lit for its expansion, its floor above the box along the foot.
_ofPage("decorScene", nil, {
    memoized = true,
    reads = { "session.resolvers.catalog.tick" },
    calls = { "decorQuests.pickHeight", "decorQuests.showTiles", "decorQuests.showBox" },
    fn = function(x, state, ctx)
        local exp = (x.chain or x.m).exps[1]
        local board = Selectors:Call("decorQuests.showBox", state, ctx) and P.BOARD or P.BOARD_ALONE
        return { color = C.DQ_ROOM_LIGHT[exp], foot = Selectors:Call("decorQuests.pickHeight", state, ctx), board = board,
                 itemID = not Selectors:Call("decorQuests.showTiles", state, ctx) and x.m.itemID or nil }
    end,
})
Selectors:Register("decorQuests.scene", {
    calls = { "decorQuests.isViewMode_zone", "decorQuests.decorScene", "decorQuests.zoneScene" },
    fn = function(state, ctx)
        return Selectors:Call(Selectors:Call("decorQuests.isViewMode_zone", state, ctx) and "decorQuests.zoneScene" or "decorQuests.decorScene", state, ctx)
    end,
})
