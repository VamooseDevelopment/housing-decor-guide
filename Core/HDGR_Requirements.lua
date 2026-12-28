-- HDG.Requirements -- can the player buy this yet, and what is still in the way?
-- ============================================================================
-- The one place that decides it, from a catalog row's REP / QUEST / ACH source tags.
-- Decor, Shop by Vendor and the Shopping List ask here, so one decor reads the
-- same on each. Reputations and Recipe Sources judge a standing by RepObserver.Meets,
-- the comparison this uses too.
--
-- The rules:
--   quest, achievement   any character of the warband counts (owner 2026-12-05)
--   reputation           RepObserver.Meets, on the faction's own track
--   neighborhood vendor  sells to anyone: a tag on its stock is another way to get the
--                        piece, never a lock (NEIGHBORHOOD_MAP_IDS says why)
--
-- State reads live facades, so a selector calling it declares the rep, questStatus,
-- questLog and achievementStatus ticks (the RegisterFacadeReads block in
-- HDGR_StoreResolvers holds the sweep to it). IsLock reads the row alone.
--
-- Not here: whose side a vendor is on (VendorRank.OtherSide), and what an open merchant
-- itself refuses to sell (MerchantObserver's isPurchasable).

HDG = HDG or {}
HDG.Requirements = HDG.Requirements or {}
local R = HDG.Requirements

-- Per tag kind: met (true / false / nil can't tell), then whether HDG knows what to ask
-- the game about, then the reputation progress. A new patch's quest or achievement can
-- have no ID in ItemAugment yet, and a standing can be named in words HDG cannot match.
local ASK = {}

function ASK.REP(tag)
    if not tag.factionID then return nil, false end  -- exception(nullable): a faction the catalog names that REP_FACTIONS lacks
    local prog = HDG.RepObserver:GetProgress(tag.factionID, tag.requiredCode)
    return prog and prog.met, tag.requiredCode ~= nil, prog  -- exception(nullable): GetProgress is nil for a faction the client cannot read
end

function ASK.QUEST(_, row)
    if not row.questID then return nil, false end  -- exception(nullable): no quest ID yet
    return HDG.QuestNameResolver:IsCompleteOnAccount(row.questID), true
end

function ASK.ACH(_, row)
    if not row.achievementID then return nil, false end  -- exception(nullable): no achievement ID yet
    return HDG.AchievementObserver:IsEarned(row.achievementID), true
end

-- With a vendor's map, whether THAT vendor sells to anyone; without, whether any does.
local function _soldToAnyone(row, vendorMapID)
    if vendorMapID then return HDG.Constants.NEIGHBORHOOD_MAP_IDS[vendorMapID] == true end
    return HDG.HousingCatalogObserver:IsSoldInNeighborhood(row)
end

-- Whether the tag stands between a player and the vendor at all, met or not.
function R.IsLock(row, tag, vendorMapID)
    return ASK[tag.kind] ~= nil and not _soldToAnyone(row, vendorMapID)
end

-- Where the player stands with one source tag, and the reputation progress behind it:
--   "met"     done
--   "needed"  a lock, not met yet
--   "unsure"  a lock HDG can name but not judge: the game reports no standing, or the
--             gate and the faction's track are on two scales
--   nil       no lock, or one HDG cannot look up
function R.State(row, tag, vendorMapID)
    local ask = ASK[tag.kind]
    if not ask then return nil end  -- exception(nullable): most source kinds lock nothing
    local met, known, prog = ask(tag, row)
    if met then return "met", prog end
    if not known or not R.IsLock(row, tag, vendorMapID) then return nil, prog end
    return met == false and "needed" or "unsure", prog
end

-- The first tag still in the way at this vendor, in the row's own order, and its
-- reputation progress; nil when nothing is.
function R.FirstNeed(row, vendorMapID)
    for _, tag in ipairs(row.sourceTags) do
        local state, prog = R.State(row, tag, vendorMapID)
        if state == "needed" or state == "unsure" then return tag, prog end
    end
    return nil
end

-- Who first finished a quest the row asks for, { name, class }, or nil. `questID` is one
-- ID or the list of a quest's variants. It says WHO only; whether it is done is the
-- game's warband flag (QuestNameResolver:IsCompleteOnAccount).
function R.RecordedCompletion(state, questID)
    local store = state.account.questCompletions
    if type(questID) ~= "table" then return store[questID] end
    for _, id in ipairs(questID) do
        if store[id] then return store[id] end
    end
    return nil
end

-- What a recipe source's reputation gate asks for: "Iskaara Tuskarr Renown 11". A
-- friendship's rank goes unnumbered: its ranks have names.
function R.RecipeRepText(factionID, minRep)
    local faction = HDG.Constants.REP_FACTIONS[factionID]   -- strict: every faction the recipe augment gates by is listed
    if faction.friendship then return HDG.Locale:Get("RS_REP_FRIENDSHIP"):format(faction.name) end
    if minRep > HDG.Constants.REP_LEVEL_BASE then
        return HDG.Locale:Get("RS_REP_RENOWN"):format(faction.name, minRep - HDG.Constants.REP_LEVEL_BASE)
    end
    return faction.name
end

-- NOTHING BETWEEN A PLAYER AND BUYING IT: a vendor sells it, the price is gold and
-- nothing else, and no standing, quest or achievement stands in the way.
--
-- THE EXCLUSIONS ARE THE POINT: promotional and shop decor carries gold prices too.
-- KNOWN LIMIT: this reads the ITEM. A vendor who only appears after a questline is not
-- modelled anywhere in the data, so their gold stock still passes.
local NOT_FOR_SALE = { PROMO = true, SHOP = true }

local function _costsOnlyGold(row)
    for _, e in ipairs(row.costEntries) do
        if e.currencyID ~= HDG.Constants.CURRENCY_GOLD then return false end
    end
    return #row.costEntries > 0
end

function R.IsOpenForGold(row)
    -- The vendor's own standing requirement is no source tag: an item with no source gate
    -- can still sit behind a revered-only merchant.
    if row.factionGate or not row.sourceTags or not _costsOnlyGold(row) then return false end   -- exception(nullable): no source signal is unknown, not open
    local vendor = false
    for _, tag in ipairs(row.sourceTags) do
        if NOT_FOR_SALE[tag.kind] or R.IsLock(row, tag) then return false end
        if tag.kind == "VENDOR" then vendor = true end
    end
    return vendor
end
