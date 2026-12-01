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
--   met : true if standing >= requiredCode
--   isMax: renown-only -- true at max renown (gate always met)
--   code : where the player stands, in requiredCode's encoding (1-8 a standing,
--          9+ = renown level or friendship rank + 8); nil when the API gave no level
--   into / span: rep earned into the current level / that level's size, 0 at the top
--   atTop: the track's last level, as Blizzard's rep bar reads it (MAX_REPUTATION_REACTION,
--          a friendship with no nextThreshold, HasMaximumRenown)
-- code/into/span/atTop carry each track on its own scale; no point value is ever
-- assumed for a level the API has not reported.
--
-- IsWatched(factionID) / SetWatched(factionID, on)
--   The game's "Show as Experience Bar" (the Reputation panel's tick box): the one
--   faction its reputation bar follows. Read live behind the same tick.
-- Selectors declare reads = {"session.resolvers.rep.tick"}.

HDG = HDG or {}
HDG.RepObserver = HDG.RepObserver or {}
local R = HDG.RepObserver

-- Log tag for the rep-API boundary (SECRET-value returns / cold-cache nil).

-- Priority: Friendship -> MajorFaction -> Standard (Blizzard's order).
-- Paragon intentionally skipped: decor gates are all <= Exalted.
-- Returns nil if factionID is invalid for all three types.
-- exception(boundary): Blizzard read-only APIs; consumers re-read via REP_PROGRESS_TICK.
function R:GetProgress(factionID, requiredCode)
    if not factionID then return nil end

    -- Friendship: some factions overlay friendship on a classic faction; API takes precedence.
    if C_GossipInfo and C_GossipInfo.GetFriendshipReputation then
        local fr = C_GossipInfo.GetFriendshipReputation(factionID)  -- exception(boundary): reputation API nil for non-rep / invalid faction
        if fr and fr.friendshipFactionID and fr.friendshipFactionID > 0 then
            -- Ranks are 1-based; requiredCode 9+ encodes rank as (code-8),
            -- matching the renown encoding (housing data uniform "13" = rank 5).
            local ranks = C_GossipInfo.GetFriendshipReputationRanks
                          and C_GossipInfo.GetFriendshipReputationRanks(factionID)  -- exception(boundary): reputation API nil for non-rep / invalid faction
            local level        = (ranks and ranks.currentLevel) or 0
            local maxLevel     = (ranks and ranks.maxLevel) or 0
            local requiredRank = (requiredCode and requiredCode >= 9) and (requiredCode - 8) or requiredCode or 0
            local atTop = fr.nextThreshold == nil   -- Blizzard's max-rank test (ReputationBar.lua)
            return {
                type    = "friendship",
                label   = fr.reaction or "",   -- current rank name (e.g. "Cordial")
                current = level,
                max     = maxLevel,
                met     = level >= requiredRank,
                code    = ranks and ranks.currentLevel + 8,   -- exception(boundary): no rank data, no level to report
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
        -- requiredCode 9+ encodes Renown N where N = code-8. 0 = no requirement.
        local requiredRenown = (requiredCode and requiredCode >= 9) and (requiredCode - 8) or 0
        local isMax = C_MajorFactions and C_MajorFactions.HasMaximumRenown
                      and C_MajorFactions.HasMaximumRenown(factionID)
        return {
            type    = "renown",
            label   = "Renown " .. tostring(level),
            current = (mf and mf.renownReputationEarned) or 0,
            max     = (mf and mf.renownLevelThreshold) or 0,
            met     = isMax or level >= requiredRenown,
            isMax   = isMax,
            code    = mf and mf.renownLevel + 8,   -- exception(boundary): no major-faction data, no level to report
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
        met      = (f.reaction or 0) >= (requiredCode or 0),
        code     = f.reaction,
        into     = (f.currentStanding or 0) - thresh,
        span     = atTop and 0 or nextThr - thresh,
        atTop    = atTop,
    }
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
