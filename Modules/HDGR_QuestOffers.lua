-- HDG.QuestOffers
-- ============================================================================
-- Which quests the game offers this character right now, and where: what the world map draws
-- its "!" from (C_QuestLine; sole owner). Decor Quests is the one reader.
--
-- The game answers for any map from anywhere, but only once it was asked for that map, and
-- the answer comes later with no word on which map it is for (QUESTLINE_UPDATE). So each
-- opening of By Zone is one ROUND: every map a decor quest starts on is asked, a few at a
-- time, the ones at hand first; what has come is read as it comes; and once nothing has come
-- for a while the round is settled and every map asked is read a last time. An empty answer
-- before then only means "not in yet", and never wipes what was known.
-- While By Zone stays open, the game saying it has news (QUESTLINE_UPDATE true), a quest
-- turned in, a zone picked and the player changing zone start a round of the maps at hand
-- alone. Those and the opening also take down where the player stands (DQ_STAND).
-- By Decor and By Chain show one quest: a round there asks for that quest's map alone, once
-- while they stay open and again on such news.
--
--   Of(questID)       -> { name, map, x, y } (map percent, 0-100) while the quest is on offer, or nil
--   LastSeen(questID) -> the same for one offered earlier in the session: a quest in the log
--                        is no longer on offer, and its giver still stands there
--   IsAnswered(map)   -> has the game said all it has for that map? Until then a quest not on
--                        offer there is not known to be held back. A quest turned in makes every
--                        answer an old one: the next quest may be on offer now
--   IsSettled()       -> has a whole round ever finished? Until then "none" is not known

HDG = HDG or {}
HDG.QuestOffers = HDG.QuestOffers or {}
local O = HDG.QuestOffers
local T = HDG.Constants.DQ_OFFERS

O._byMap    = O._byMap or {}      -- [uiMapID] = { [questID] = { map, x, y, isHome } }, as last read
O._offers   = O._offers or {}     -- [questID] = the one of those to use
O._seen     = O._seen or {}       -- [questID] = the last of those, offered or not
O._answered = O._answered or {}   -- [uiMapID] = _turnIns() as the last round over that asked for it began
O._fresh    = O._fresh or {}      -- the same since the last opening or news
O._settled  = false
O._round    = nil                 -- { queue, asked, unread, heardAt, isNews, isWhole, turnIns, reader } while one runs
O._again    = false               -- news came during a round: another follows it

-- Counted by the Store as it takes the action, so no reader sees the new quest with the old answer.
local function _turnIns() return HDG.Store:GetState().session.resolvers.questStatus.tick end

function O:Of(questID)       return self._offers[questID] end
function O:LastSeen(questID) return self._seen[questID] end
function O:IsAnswered(mapID) return self._answered[mapID] == _turnIns() end
function O:IsSettled()       return self._settled end

-- ===== Reading ================================================================

local function _readMap(mapID)
    local out = {}
    for _, info in ipairs(C_QuestLine.GetAvailableQuestLines(mapID)) do
        out[info.questID] = { name = info.questName, map = mapID, x = info.x * 100, y = info.y * 100, isHome = info.startMapID == mapID }
    end
    return out
end

local function _isSame(a, b)
    if not a then return next(b) == nil end   -- exception(nullable): a map read for the first time
    for q, spot in pairs(a) do
        local other = b[q]
        if not other or other.x ~= spot.x or other.y ~= spot.y then return false end
    end
    for q in pairs(b) do if not a[q] then return false end end
    return true
end

-- A city's quests are offered on its own map and on the zone's round it: the map the quest
-- starts on wins, else (a start on a map nobody asks about) the lowest.
function O:_Collect()
    wipe(self._offers)
    for _, mapID in ipairs(HDG.StaticData.DecorQuests:Maps()) do
        for q, spot in pairs(self._byMap[mapID] or {}) do   -- exception(nullable): a map not read yet
            local have = self._offers[q]
            if not have or spot.isHome and not have.isHome then self._offers[q] = spot end
        end
    end
    for q, spot in pairs(self._offers) do self._seen[q] = spot end
end

-- Reads `maps`; an empty answer counts only once the round is over. True when anything changed.
function O:_Read(maps, isOver)
    local changed = false
    for mapID in pairs(maps) do
        local now = _readMap(mapID)
        if next(now) or isOver then
            self._round.unread[mapID] = nil
            if not _isSame(self._byMap[mapID], now) then
                self._byMap[mapID], changed = now, true
            end
        end
    end
    return changed
end

local function _tell() HDG.Store:Dispatch({ type = HDG.Constants.ACTIONS.QUEST_OFFERS_CHANGED }) end

-- ===== A round ================================================================

-- Who reads the answers: "zone" (By Zone, every map), "page" (By Decor and By Chain, the shown
-- quest's), nil while Decor Quests is not on screen.
function O:_Reader()
    local state = HDG.Store:GetState()
    local ui = state.account.ui
    if not ui.mainWindowShown or ui.view ~= "decorQuests" then return nil end
    return state.session.ui.decorQuests.viewMode == "zone" and "zone" or "page"
end

-- Where the player stands, for the order of the givers and the dot on the map.
local function _stand()
    HDG.Store:Dispatch({ type = HDG.Constants.ACTIONS.DQ_STAND, payload = { at = HDG.ZoneObserver:Stand() } })
end

-- The maps at hand: the shown quest's; By Zone, the picked zone, and the player's with what is
-- above it.
function O:_AtHand()
    local state, out = HDG.Store:GetState(), {}
    if self:_Reader() == "page" then return { HDG.Selectors:Call("decorQuests.offerMap", state, {}) } end   -- exception(nullable): nothing to pick up there
    local picked = HDG.Selectors:Call("decorQuests.zone", state, {})
    if picked then out[1] = picked.map end   -- exception(nullable): nothing listed yet
    for _, map in ipairs(HDG.ZoneNameResolver:UpTo(state.session.zone.currentMapID)) do out[#out + 1] = map end
    return out
end

local function _queueOf(first, rest)
    local known, seen, queue = {}, {}, {}
    for _, map in ipairs(HDG.StaticData.DecorQuests:Maps()) do known[map] = true end
    for _, list in ipairs({ first, rest }) do
        for _, map in ipairs(list) do
            if known[map] and not seen[map] then
                seen[map] = true
                queue[#queue + 1] = map
            end
        end
    end
    return queue
end

function O:_Ask()
    local round = self._round
    for _ = 1, math.min(T.PER_ASK, #round.queue) do
        local map = table.remove(round.queue, 1)
        round.asked[map], round.unread[map] = true, true
        C_QuestLine.RequestQuestLinesForMap(map)
    end
    round.heardAt = GetTime()
end

function O:_Finish()
    local changed = self:_Read(self._round.asked, true)
    for map in pairs(self._round.asked) do
        changed = changed or not self:IsAnswered(map)
        self._answered[map], self._fresh[map] = self._round.turnIns, true
    end
    local isFirst = self._round.isWhole and not self._settled
    if isFirst then self._settled = true end
    self._round = nil
    if changed then self:_Collect() end
    if changed or isFirst then _tell() end
    if not self._again then return end
    self._again = false
    self:_Start(self:_AtHand(), {})
end

-- One beat of a round: ask, read what has come, or end it.
function O:_Beat(round)
    if round ~= self._round then return end   -- an opening took its place
    local now = GetTime()
    if self:_Reader() ~= round.reader then
        self._round, self._again = nil, false   -- shut, or the other reader's now: its opening asks again
        return
    end
    if round.queue[1] then self:_Ask() end
    if not round.queue[1] and now - round.heardAt >= T.QUIET then return self:_Finish() end
    if round.isNews and now - round.readAt >= T.READ_EVERY then
        round.isNews, round.readAt = false, now
        if self:_Read(round.unread, false) then
            self:_Collect()
            _tell()
        end
    end
    C_Timer.After(round.queue[1] and T.EVERY or T.READ_EVERY, function() self:_Beat(round) end)
end

-- first: the maps at hand, asked before rest. isWhole: every map there is.
function O:_Start(first, rest, isWhole)
    local queue = _queueOf(first, rest)
    if not queue[1] then return end   -- the player stands where no decor quest starts
    self._round = { queue = queue, asked = {}, unread = {}, heardAt = GetTime(), readAt = 0, isNews = false, isWhole = isWhole, turnIns = _turnIns(), reader = self:_Reader() }
    self:_Beat(self._round)
end

function O:_Renew()
    wipe(self._fresh)
    if not self:_Reader() then return end
    if self._round then self._again = true; return end
    self:_Start(self:_AtHand(), {})
end

-- ===== What starts one ========================================================

function O:OnQuestLineUpdate(requestRequired)
    if requestRequired then return self:_Renew() end
    if self._round then self._round.isNews, self._round.heardAt = true, GetTime() end
end

-- By Decor and By Chain: the shown quest's map, unless it was asked since the opening.
function O:_AskPage()
    local map = self:_AtHand()[1]
    if not map or self._fresh[map] then return end   -- exception(nullable): nothing to pick up there
    local round = self._round
    if round and round.reader == "page" and round.asked[map] then return end   -- exception(nullable): nothing running
    self:_Start({ map }, {})
end

-- Opened: by the window, the tab or one of the three buttons.
local OPENERS = { "account.ui.mainWindowShown", "account.ui.view", "session.ui.decorQuests.viewMode" }
function O:_OnReader(reader)
    if reader == self._reader then return end
    if not self._reader or not reader then wipe(self._fresh) end
    self._reader = reader
    if reader ~= "zone" then return end
    _stand()
    local isWhole = self._round and self._round.isWhole   -- exception(nullable): nothing running; one of the maps at hand alone gives way
    if not isWhole then self:_Start(self:_AtHand(), HDG.StaticData.DecorQuests:Maps(), true) end
end

local PAGE = { "session.ui.decorQuests", "account.ui.mainWindowShown", "account.ui.view" }   -- what can show another quest
function O:_OnStore(actionType, invalidation)
    local A = HDG.Constants.ACTIONS
    if actionType == A.QUEST_STATUS_RESOLVED then return self:_Renew() end
    if (actionType == A.DQ_PICK_ZONE or actionType == A.ZONE_CHANGED) and self:_Reader() == "zone" then
        _stand()
        return self:_Renew()
    end
    if HDG.Paths.MatchesAny(OPENERS, invalidation) then self:_OnReader(self:_Reader()) end
    if self._reader == "page" and HDG.Paths.MatchesAny(PAGE, invalidation) then self:_AskPage() end
end

HDG.Modules:Declare({
    name = "QuestOffers",
    dependencies = { "ZoneObserver", "ZoneNameResolver" },
    ownsBlizzardNamespaces = { "C_QuestLine" },
    blizzardEvents = {
        -- Not debounced: its argument says which of two things it is. The round's beat is what
        -- keeps a burst of them to one read.
        QUESTLINE_UPDATE = { handler = "OnQuestLineUpdate", requiresMainWindow = true },
    },
    OnQuestLineUpdate = function(_, requestRequired) O:OnQuestLineUpdate(requestRequired) end,
    onEnable = function(self)
        self._storeToken = HDG.Store:Subscribe(function(actionType, invalidation) O:_OnStore(actionType, invalidation) end)
    end,
    onShutdown = function(self)
        HDG.Store:Unsubscribe(self._storeToken)
        self._storeToken = nil
    end,
})
