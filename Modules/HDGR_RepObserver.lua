-- HDG.RepObserver
-- ============================================================================
-- Owns C_Reputation / C_MajorFactions / C_GossipInfo. Rep standing is
-- dynamic (advances on quest turn-in / token open) so live reads are gated
-- behind a tick: UPDATE_FACTION -> REP_PROGRESS_TICK -> session.resolvers.rep.tick++
-- -> rep selectors re-run -> call GetProgress() (live read).
--
-- GetProgress(factionID, requiredCode)
--   -> { type, label, current, max, met, [isMax], [reaction] } | nil
--   type: "friendship" / "renown" / "standard"
--   met : Meets(progress, requiredCode)
--   isMax: renown-only -- true at max renown (gate always met)
--   code : where the player stands, in requiredCode's encoding (1-8 a standing,
--          9+ = renown level or friendship rank + 8); nil when the API gave no level
--   into / span: rep earned into the current level / that level's size, 0 at the top
--   atTop: the track's last level, as Blizzard's rep bar reads it (MAX_REPUTATION_REACTION,
--          a friendship with no nextThreshold, HasMaximumRenown)
-- code/into/span/atTop carry each track on its own scale; no point value is ever
-- assumed for a level the API has not reported.
--
-- Meets(progress, requiredCode) -> true / false / nil (can't tell)
--   The ONE comparison of a standing with a gate: every screen's verdict comes from it.
--
-- IsWatched(factionID) / SetWatched(factionID, on)
--   The game's "Show as Experience Bar" (the Reputation panel's tick box): the one
--   faction its reputation bar follows. Read live behind the same tick.
-- Selectors declare reads = {"session.resolvers.rep.tick"}.

HDG = HDG or {}
HDG.RepObserver = HDG.RepObserver or {}
local R = HDG.RepObserver

local LEVEL_BASE = HDG.Constants.REP_LEVEL_BASE

-- Whether progress meets a gate's code. nil when it can't be told: no progress, no level
-- reported, a gate with no code, or two scales -- the catalog gates the Tillers'
-- friendships at "Friendly", a standing, on a track of friendship ranks. The top of any
-- track meets every gate.
function R.Meets(prog, requiredCode)
    if prog == nil or requiredCode == nil then return nil end
    if prog.atTop then return true end
    if prog.code == nil or (requiredCode <= LEVEL_BASE) ~= (prog.type == "standard") then return nil end
    return prog.code >= requiredCode
end

-- Where the player stands with a faction, on its own track.
-- Priority: Friendship -> MajorFaction -> Standard (Blizzard's order).
-- Paragon intentionally skipped: decor gates are all <= Exalted.
-- Returns nil if factionID is invalid for all three types.
-- exception(boundary): Blizzard read-only APIs; consumers re-read via REP_PROGRESS_TICK.
local function _progress(factionID)
    -- Friendship: some factions overlay friendship on a classic faction; API takes precedence.
    if C_GossipInfo and C_GossipInfo.GetFriendshipReputation then
        local fr = C_GossipInfo.GetFriendshipReputation(factionID)  -- exception(boundary): reputation API nil for non-rep / invalid faction
        if fr and fr.friendshipFactionID and fr.friendshipFactionID > 0 then
            local ranks = C_GossipInfo.GetFriendshipReputationRanks
                          and C_GossipInfo.GetFriendshipReputationRanks(factionID)  -- exception(boundary): reputation API nil for non-rep / invalid faction
            local level        = (ranks and ranks.currentLevel) or 0
            local maxLevel     = (ranks and ranks.maxLevel) or 0
            local atTop = fr.nextThreshold == nil   -- Blizzard's max-rank test (ReputationBar.lua)
            return {
                type    = "friendship",
                label   = fr.reaction or "",   -- current rank name (e.g. "Cordial")
                current = level,
                max     = maxLevel,
                code    = ranks and ranks.currentLevel + LEVEL_BASE,   -- exception(boundary): no rank data, no level to report
                into    = fr.standing - fr.reactionThreshold,
                span    = atTop and 0 or fr.nextThreshold - fr.reactionThreshold,
                atTop   = atTop,
            }
        end
    end

    -- Renown
    if C_Reputation.IsMajorFaction and C_Reputation.IsMajorFaction(factionID) then  -- exception(boundary): reputation API nil for non-rep / invalid faction
        local mf = C_MajorFactions and C_MajorFactions.GetMajorFactionData(factionID)  -- exception(boundary): reputation API nil for non-rep / invalid faction
        local level = (mf and mf.renownLevel) or 0
        local isMax = C_MajorFactions and C_MajorFactions.HasMaximumRenown
                      and C_MajorFactions.HasMaximumRenown(factionID)
        return {
            type    = "renown",
            label   = "Renown " .. tostring(level),
            current = (mf and mf.renownReputationEarned) or 0,
            max     = (mf and mf.renownLevelThreshold) or 0,
            isMax   = isMax,
            code    = mf and mf.renownLevel + LEVEL_BASE,   -- exception(boundary): no major-faction data, no level to report
            into    = mf and mf.renownReputationEarned,   -- exception(boundary): no major-faction data, no level to measure
            span    = mf and (isMax and 0 or mf.renownLevelThreshold),   -- exception(boundary): no major-faction data, no level to measure
            atTop   = isMax == true,
        }
    end

    -- Standard 1-8
    local f = C_Reputation.GetFactionDataByID(factionID)  -- exception(boundary): reputation API nil for non-rep / invalid faction
    if not f then return nil end
    local thresh  = f.currentReactionThreshold or 0
    local nextThr = f.nextReactionThreshold or thresh
    local atTop = f.reaction >= MAX_REPUTATION_REACTION   -- Blizzard's isCapped (ReputationFrame.lua)
    return {
        type     = "standard",
        reaction = f.reaction or 0,
        label    = _G["FACTION_STANDING_LABEL" .. (f.reaction or 0)] or "",
        current  = (f.currentStanding or 0) - thresh,
        max      = nextThr - thresh,
        code     = f.reaction,
        into     = (f.currentStanding or 0) - thresh,
        span     = atTop and 0 or nextThr - thresh,
        atTop    = atTop,
    }
end

function R:GetProgress(factionID, requiredCode)
    if not factionID then return nil end
    local prog = _progress(factionID)
    if prog then prog.met = R.Meets(prog, requiredCode) end  -- exception(nullable): nil for a faction the client cannot read
    return prog
end

-- Whether the game's reputation bar follows this faction.
function R:IsWatched(factionID)
    local watched = C_Reputation.GetWatchedFactionData()   -- exception(boundary): nil while no faction is watched
    return watched ~= nil and watched.factionID == factionID
end

-- The Reputation panel's "Show as Experience Bar", on or off. 0 clears it, as
-- Blizzard's own tick boxes pass. The game's bar follows by itself (in game
-- 2026-12-01: the call alone switched it, no reload), so nothing of Blizzard's is
-- called here. The tick is dispatched now so HDG's tick box re-reads at once, not
-- after UPDATE_FACTION's debounce.
function R:SetWatched(factionID, on)
    C_Reputation.SetWatchedFactionByID(on and factionID or 0)
    HDG.Store:Dispatch({ type = HDG.Constants.ACTIONS.REP_PROGRESS_TICK })
end

-- ============================================================================
HDG.Modules:Declare({
    name = "RepObserver",
    ownsBlizzardNamespaces = { "C_Reputation", "C_MajorFactions", "C_GossipInfo" },
    dependencies = {},
    blizzardEvents = {
        -- Debounce the UPDATE_FACTION firehose (fires repeatedly per rep gain).
        UPDATE_FACTION                        = { handler = "OnRepChanged", debounce = 0.5 },
        MAJOR_FACTION_RENOWN_LEVEL_CHANGED    = { handler = "OnRepChanged" },
    },
    OnRepChanged = function(self)
        HDG.Store:Dispatch({ type = HDG.Constants.ACTIONS.REP_PROGRESS_TICK })
    end,
})
