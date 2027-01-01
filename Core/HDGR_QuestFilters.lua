-- HDG.QuestFilters -- what the Decor Quests filters ask, and what a quest decor answers
-- ============================================================================
-- A TICK is one value of one group, written "group:value", as in Shop by Vendor
-- (HDG.VendorFilters, whose tick helpers these are):
--
--   "st:progress"        how far this character is (STATES below)
--   "exp:Cataclysm"      an expansion the catalog tags the decor with
--   "zone:Zul'Aman"      where the next quest starts, in the client's language
--   "kind:chain"         a chain, a single quest, a treasure hunt or a repeatable
--   "left:2"             how many quests are left (LEFT below)
--   "who:H"              who can take it: "*" everyone, a faction, or a class or race by name
--
-- Any ticked value of a group passes it, and every group with a tick has to pass.
--
-- An ASK is what is asked, built by the selector decorQuests.ask:
--   byGroup    { [group] = { [value] = true } }
--   todo       the To do tick
--   zones      { [zone] = true } where the player stands, or nil while that tick is off
--   words      the search's words (HDG.SearchText); npcSearch, titleHits and me go with it (HDG.QuestModels.SaysQuery)
--   progress   decorQuests.progress
--   zoneOf     decorQuests.nextZones: { [decorID] = zone }
--   owned      { [decorID] = true }
-- The models are HDGR_Selectors_DecorQuests.lua's.
--
-- In Core, not beside the selectors: the reducers flip ticks through it.

HDG = HDG or {}
HDG.QuestFilters = HDG.QuestFilters or {}
local QF = HDG.QuestFilters
local VF = HDG.VendorFilters
local C  = HDG.Constants

QF.ANYONE = "*"
QF.Tick, QF.Split, QF.Toggle, QF.ClearGroup = VF.Tick, VF.Split, VF.Toggle, VF.ClearGroup

-- The ticks as an ask's byGroup.
function QF.ByGroup(ticks) return (VF.ByGroup(ticks)) end

-- ===== What a decor answers ===================================================

-- "warband": another character finished it. The others are decorQuests.progress's.
function QF.StateOf(m, P)
    local state = P.state[m.decorID]
    if state == "done" and not P.here[m.decorID] then return "warband" end
    return state
end

-- A chain of one quest is a single quest to the player.
function QF.KindOf(m, P)
    if m.repeats then return "repeatable" end
    if m.kind == "chain" and #P.steps[m.decorID] == 1 then return "single" end
    return m.kind
end

-- Quests left: 1, 2 to 5, 6 to 15, 16 or more.
local LEFT = { { most = 1, value = "1" }, { most = 5, value = "2" }, { most = 15, value = "3" }, { most = math.huge, value = "4" } }
local function _left(ask, m)
    local state = ask.progress.state[m.decorID]
    if state ~= "progress" and state ~= "new" then return nil end   -- exception(nullable): nothing is left of a done one
    for _, step in ipairs(LEFT) do
        if ask.progress.left[m.decorID] <= step.most then return step.value end
    end
end

-- One value a group; `exp` holds a list.
local ANSWER = {
    st   = function(ask, m) return QF.StateOf(m, ask.progress) end,
    zone = function(ask, m) return ask.zoneOf[m.decorID] end,   -- exception(nullable): a quest with no map names no zone
    kind = function(ask, m) return QF.KindOf(m, ask.progress) end,
    left = _left,
    who  = function(_, m) return m.side or m.who and (m.whoNot and "!" or "") .. m.who or QF.ANYONE end,   -- exception(optional): most quests are for everyone
}

local function _hasOneOf(ask, m, group, wanted)
    if group ~= "exp" then return wanted[ANSWER[group](ask, m) or ""] == true end   -- exception(nullable): as above
    for _, exp in ipairs(m.exps) do
        if wanted[exp] then return true end
    end
    return false
end

function QF.IsOwned(ask, m) return ask.owned[m.decorID] == true end

-- Not collected, or a chain under way: collected or not, it is being done.
local function _isTodo(ask, m)
    return not QF.IsOwned(ask, m) or ask.progress.state[m.decorID] == "progress"
end

-- `skip` leaves one group out: a menu's own ticks do not shrink its counts, and the Zone
-- menu's leave out where the player stands as well, or it would only ever offer that.
local function _fits(ask, m, skip)
    if ask.todo and not _isTodo(ask, m) then return false end
    if ask.zones and skip ~= "zone" and not _hasOneOf(ask, m, "zone", ask.zones) then return false end
    for group, wanted in pairs(ask.byGroup) do
        if group ~= skip and not _hasOneOf(ask, m, group, wanted) then return false end
    end
    return true
end

function QF.Passes(ask, m, skip) return _fits(ask, m, skip) and HDG.QuestModels.SaysQuery(m, ask) end

-- { [tick] = how many decor it would list } for one group.
function QF.Counts(ask, models, group)
    local out = {}
    local function add(value)
        if not value then return end   -- exception(nullable): a quest with no zone, a done one's quests left
        local tick = QF.Tick(group, value)
        out[tick] = (out[tick] or 0) + 1   -- exception(nullable): the first decor under it
    end
    for _, m in ipairs(models) do
        if QF.Passes(ask, m, group) then
            if group == "exp" then
                for _, exp in ipairs(m.exps) do add(exp) end
            else
                add(ANSWER[group](ask, m))
            end
        end
    end
    return out
end

-- ===== What the player reads ==================================================

local SIDE_ONLY = { A = "RS_SIDE_ALLIANCE", H = "RS_SIDE_HORDE" }

local LABEL = {
    st   = function(value) return HDG.Locale:Get("DQ_ST_" .. value:upper()) end,
    exp  = function(value) return value == HDG.QuestModels.UNKNOWN_EXP and HDG.Locale:Get("DQ_EXP_UNKNOWN") or value end,
    zone = function(value) return value end,
    kind = function(value) return HDG.QuestModels.KindLabel(value) end,
    left = function(value) return HDG.Locale:Get("DQ_LEFT_" .. value) end,
    who  = function(value)
        if value == QF.ANYONE then return HDG.Locale:Get("DQ_WHO_ANYONE") end
        if value:sub(1, 1) == "!" then return HDG.Locale:Get("DQ_NOT_FOR"):format(value:sub(2)) end
        return HDG.Locale:Get("DQ_ONLY"):format(SIDE_ONLY[value] and HDG.Locale:Get(SIDE_ONLY[value]) or value)
    end,
}
function QF.Label(group, value) return LABEL[group](value) end

-- Where a value stands in its menu: these in this order, the rest by name after them.
local FIRST = { zone = {}, exp = {}, left = { ["1"] = 1, ["2"] = 2, ["3"] = 3, ["4"] = 4 },
                st   = { progress = 1, new = 2, done = 3, warband = 4, missing = 5, other = 6 },
                kind = { chain = 1, single = 2, treasure = 3, repeatable = 4 },
                who  = { [QF.ANYONE] = 1, H = 2, A = 3 } }
for i, e in ipairs(C.EXPANSION_DATA) do FIRST.exp[e.display] = #C.EXPANSION_DATA - i end   -- the newest first

-- A menu's { tick, label } rows: every value with a count, and any that is ticked.
function QF.MenuValues(group, counts, ticks)
    return VF.ValuesOf(group, counts, ticks, function(value) return QF.Label(group, value) end, FIRST[group])
end
