-- HDG.GoblinFilters -- what the Goblin filters ask, and what a decor answers
-- ============================================================================
-- A TICK is one value of one group, written "group:value", as in Recipes
-- (HDG.CraftFilters) and Recipe Sources (HDG.RecipeFilters, whose tick helpers these are):
--
--   "prof:Tailoring"  "prof:*"     who crafts it; * = one of this character's professions
--   "exp:Midnight"                 its expansion
--   "by:any" "by:none" "by:me" "by:<name>"   who knows its recipe
--   "q:in"  "q:out"                is it in the craft queue
--   "ah:yours"                     some of those listed on the Auction House are the player's
--   "ah:none" "ah:few" "ah:many"   how many are listed; a decor no scan has read answers none
--
-- Any ticked value of a group passes it, and every group with a tick has to pass.
--
-- An ASK is what is asked, built by the selector goblin.ask:
--   byGroup      { [group] = { [value] = true } }
--   needle       the search in lower case, "" for none
--   haveLumber   the Have lumber tick
--   mine         { [profession] = true }, this character's
--   knowledge    recipes.knowledge
-- A decor is a row of goblin.decor.
--
-- In Core, not beside the selectors: the reducers flip ticks through it.

HDG = HDG or {}
HDG.GoblinFilters = HDG.GoblinFilters or {}
local GF = HDG.GoblinFilters
local RF = HDG.RecipeFilters
local CF = HDG.CraftFilters
local C  = HDG.Constants

GF.ANY = RF.ANY
GF.ALL = CF.ALL   -- a menu's own "All professions" row: picking it empties the group
GF.Tick, GF.Split, GF.ByGroup, GF.ClearGroup = RF.Tick, RF.Split, RF.ByGroup, RF.ClearGroup

function GF.Toggle(ticks, tick)
    local group, value = GF.Split(tick)
    if value == GF.ALL then return GF.ClearGroup(ticks, group) end
    RF.Toggle(ticks, tick)
end

-- Known and Your auctions: ticks with a box beside the search. A menu's chip neither counts
-- them nor clears them.
GF.HAS_BOX = { ["by:any"] = true, ["ah:yours"] = true }
function GF.ClearChip(ticks, group)
    for tick in pairs(ticks) do
        if GF.Split(tick) == group and not GF.HAS_BOX[tick] then ticks[tick] = nil end
    end
end

-- ===== What a decor answers ===================================================
-- [group] = its values, written into `out`; returns how many.

local VALUES = { prof = CF.VALUES.prof, exp = CF.VALUES.exp, by = CF.VALUES.by }
function VALUES.q(_, m, out) out[1] = m.queued > 0 and "in" or "out"; return 1 end
function VALUES.ah(_, m, out)
    local n = 0
    if m.myListedQty then n = 1; out[1] = "yours" end
    if m.ahQty == nil then return n end   -- exception(nullable): no scan has read it
    out[n + 1] = m.ahQty == 0 and "none" or m.ahQty < C.GOBLIN_STAGE.FEW_LISTED and "few" or "many"
    return n + 1
end

local _answers = {}   -- one table for every question: nothing keeps it past the next
local function _hasOneOf(ask, m, group, wanted)
    for i = 1, VALUES[group](ask, m, _answers) do
        if wanted[_answers[i]] then return true end
    end
    return false
end

-- Lumber enough for one, on top of what the queue takes. A craft without lumber wants none.
function GF.HasLumber(m) return m.lumberNeed == nil or m.lumberHeld >= m.lumberNeed end   -- exception(nullable): takes no lumber

-- `skip` leaves one group out: a menu's own ticks do not shrink its counts.
function GF.Passes(ask, m, skip)
    if ask.haveLumber and not GF.HasLumber(m) then return false end
    if ask.needle ~= "" and not m.name:lower():find(ask.needle, 1, true) then return false end
    for group, wanted in pairs(ask.byGroup) do
        if group ~= skip and not _hasOneOf(ask, m, group, wanted) then return false end
    end
    return true
end

-- { [tick] = how many decor it would list }; the group's "all" row counts all that the other
-- filters leave.
function GF.Counts(ask, models, group)
    local counts, seen, everything = {}, {}, GF.Tick(group, GF.ALL)
    local function count(tick) counts[tick] = (counts[tick] or 0) + 1 end   -- exception(nullable): the first under it
    for _, m in ipairs(models) do
        if GF.Passes(ask, m, group) then
            count(everything)
            for i = 1, VALUES[group](ask, m, seen) do count(GF.Tick(group, seen[i])) end
        end
    end
    return counts
end

-- ===== What the player reads ==================================================

local WORDS = {
    q  = { ["in"] = "GOB_Q_IN", out = "GOB_Q_OUT" },
    ah = { yours = "GOB_AH_YOURS", none = "GOB_AH_NONE", few = "GOB_AH_FEW", many = "GOB_AH_MANY" },
}
-- `me` is this character's name.
function GF.Label(group, value, me)
    if not WORDS[group] then return CF.Label(group, value, me) end
    return HDG.Locale:Get(WORDS[group][value])
end

local FIRST = { q = { ["in"] = 1, out = 2 }, ah = { yours = 1, none = 2, few = 3, many = 4 } }

-- A menu's { tick, value, label } rows: every value with a count, and any that is ticked.
function GF.MenuValues(group, counts, ticks, me)
    return CF.ValuesOf(group, counts, ticks, function(value) return GF.Label(group, value, me) end, FIRST[group])
end
