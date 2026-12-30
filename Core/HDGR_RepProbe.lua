-- HDG.RepProbe
-- ============================================================================
-- /hdgr repprobe: is each decor and recipe gated on the reputation HDG says it is?
-- Reads every reputation the game answers for on this character, straight from the API,
-- and sets it beside the one HDG matched to each item. A name the game uses more than
-- once (Bizmo's Brawlpub and its four old seasons) is where a match can be wrong, so
-- those come first, in full. Dev surface: opens the copy window.

HDG = HDG or {}
HDG.RepProbe = {}

local MAX_FACTION_ID = 4000   -- Faction.db2 ends at 2839 on 12.1.7
local SKIP = { description = true, text = true }   -- flavour prose

-- Every field the game gave, by name; false and nil say nothing.
local function _fields(tbl)
    local out = {}
    for k, v in pairs(tbl) do
        if v and not SKIP[k] then out[#out + 1] = k .. "=" .. tostring(v) end
    end
    table.sort(out)
    return table.concat(out, " ")
end

local function _paragonText(id)
    if not C_Reputation.IsFactionParagon(id) then return "" end
    local value, threshold = C_Reputation.GetFactionParagonInfo(id)
    return (" | paragon %s/%s"):format(tostring(value), tostring(threshold))
end

-- One reputation, or nil where the game has nothing for the id. Which call answers is
-- itself a finding: a season can be a friendship and a plain faction at once.
local function _read(id)
    local fr, plain = C_GossipInfo.GetFriendshipReputation(id), C_Reputation.GetFactionDataByID(id)
    if fr and fr.friendshipFactionID == 0 then fr = nil end
    local major = C_Reputation.IsMajorFaction(id) and C_MajorFactions.GetMajorFactionData(id) or nil   -- Preyhunter's Journey answers here alone
    local named = fr or major or plain
    if not named then return nil end   -- exception(boundary): no reputation has this id
    return { id = id, friend = fr, plain = plain, major = major, name = named.name or "?",   -- exception(boundary): FriendshipReputationInfo.name is Nilable
             ranks = fr and C_GossipInfo.GetFriendshipReputationRanks(id),
             progress = HDG.RepObserver:GetProgress(id) }
end

local function _readAll()
    local list, byID = {}, {}
    for id = 1, MAX_FACTION_ID do
        local rep = _read(id)
        if rep then list[#list + 1], byID[id] = rep, rep end
    end
    return list, byID
end

-- The level as the game counts it: RepObserver's code adds 8 to a rank or a renown level.
local function _level(p)
    if not (p and p.code) then return "?" end   -- exception(nullable): the game gave no level
    local base = HDG.Constants.REP_LEVEL_BASE
    return tostring(p.code > base and p.code - base or p.code)
end

local function _short(rep)
    local p = rep.progress
    return ("%d  %s: %s, HDG reads %s level %s, %s of %s%s%s"):format(rep.id, rep.name, p and p.label or "?",
        p and p.type or "nothing", _level(p), tostring(p and p.into), tostring(p and p.span),
        C_Reputation.IsAccountWideReputation(rep.id) and ", account-wide" or "", _paragonText(rep.id))
end

local function _addFull(out, rep)
    out[#out + 1] = "  " .. _short(rep)
    if rep.friend then out[#out + 1] = "      friendship: " .. _fields(rep.friend) end
    if rep.ranks then out[#out + 1] = "      ranks: " .. _fields(rep.ranks) end
    if rep.major then out[#out + 1] = "      renown: " .. _fields(rep.major) end
    if rep.plain then out[#out + 1] = "      reputation: " .. _fields(rep.plain) end
end

-- Other reputations whose name starts with this one's, or the other way about.
local function _namesakes(rep, list)
    local out = {}
    for _, other in ipairs(list) do
        local short, long = rep.name, other.name
        if #short > #long then short, long = long, short end
        if other ~= rep and long:sub(1, #short) == short then out[#out + 1] = other end
    end
    return out
end

local function _verdict(rep, code)
    local met = HDG.RepObserver.Meets(rep.progress, code)
    if met == nil then return "can't tell" end
    return met and "met" or "NOT met"
end

-- Who says the item is gated so: HDG's own record, or the game's catalog text.
local function _saidBy(item)
    if item.kind == "recipe" then return "HDG's recipe data" end
    local fix = HDGR_CatalogOverrides[item.itemID]
    return fix and fix.factionGate and "HDG's own record" or "the catalog"
end

local function _addItems(out, entry, live, others)
    for _, item in ipairs(entry.items) do
        local says = { ("%d %s"):format(live.id, _verdict(live, item.code)) }
        for _, other in ipairs(others) do says[#says + 1] = ("%d %s"):format(other.id, _verdict(other, item.code)) end
        out[#out + 1] = ("    %s %d %s needs %s (from %s): %s"):format(item.kind, item.itemID, item.name, item.label,
            _saidBy(item), table.concat(says, ", "))
    end
end

local function _addMatched(shared, single, entry, list, byID)
    local live = byID[entry.factionID]   -- exception(nullable): a gate naming no factionID, or one the client won't answer for
    if not live then
        shared[#shared + 1] = ("UNREADABLE  %s [%s], %d items"):format(entry.name, tostring(entry.factionID), #entry.items)
        return
    end
    local others = _namesakes(live, list)
    local out = #others > 0 and shared or single
    out[#out + 1] = ("HDG says %s [%d]"):format(entry.name, live.id)
    _addFull(out, live)
    for _, other in ipairs(others) do _addFull(out, other) end
    _addItems(out, entry, live, others)
end

local function _addAll(out, lines)
    for _, line in ipairs(lines) do out[#out + 1] = line end
end

function HDG.RepProbe.Text()
    local list, byID = _readAll()
    local matched = HDG.Selectors:Call("reputations.index", HDG.Store:GetState(), {}).list
    local shared, single = {}, {}
    for _, entry in ipairs(matched) do _addMatched(shared, single, entry, list, byID) end
    local out = { ("repprobe: %s, %s, %d reputations, %d matched to decor"):format(
        UnitName("player"), UnitFactionGroup("player"), #list, #matched), "", "== NAMES THE GAME USES MORE THAN ONCE, OR WON'T ANSWER FOR ==" }
    _addAll(out, shared)
    out[#out + 1] = "\n== THE OTHER REPUTATIONS HDG MATCHED =="
    _addAll(out, single)
    out[#out + 1] = "\n== EVERY REPUTATION ON THIS CHARACTER =="
    for _, rep in ipairs(list) do out[#out + 1] = _short(rep) end
    return table.concat(out, "\n")
end

function HDG.RepProbe.Run()
    if not HDG.HousingCatalogObserver:IsReady() then
        HDG.Log:Notify("info", "repprobe: the decor catalog is not loaded yet. Open HDG, then run this again.")
        return
    end
    HDG.UI:CopyDialog():Open("Reputation probe", HDG.RepProbe.Text())
end
