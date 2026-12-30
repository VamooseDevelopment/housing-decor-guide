-- HDG.RecipeFilters -- what the Recipe Sources filters ask, and what a recipe or a teacher answers
-- ============================================================================
-- A TICK is one value of one group, written "group:value", as in Shop by Vendor
-- (HDG.VendorFilters, whose tick helpers these are):
--
--   "prof:Tailoring"   "prof:*"    the recipe's profession; * = one of this character's
--   "exp:Midnight"                 its expansion
--   "src:vendor"       "src:*"     how it is learned; * = anything but a vendor or trainer
--   "zone:Dornogal"                where one of its places stands
--   "rep:Dream Wardens" "rep:*"    a reputation one of its sources asks for; * = any
--   "cur:currency:-1"              what one of its sources is paid in (Format.CostKey)
--
-- Any ticked value of a group passes it, and every group with a tick has to pass.
--
-- A TEACHER shows when one of its recipes passes and it answers zone and source itself: a
-- recipe sold in Dornogal and dropped elsewhere lists its Dornogal vendor alone.
--
-- An ASK is what is asked, built by the selector recipeSources.ask:
--   byGroup      { [group] = { [value] = true } }
--   needle       the search in lower case, "" for none
--   unlearned    the Not learned tick
--   zones        { [zone] = true } where the player stands, or nil while that tick is off
--   mine         { [profession] = true }, this character's
--   knowledge    recipes.knowledge
--   npcSearch    recipeSources.npcSearch
-- Models and teachers are HDGR_Selectors_RecipeSources.lua's.
--
-- In Core, not beside the selectors: the reducers flip ticks through it.

HDG = HDG or {}
HDG.RecipeFilters = HDG.RecipeFilters or {}
local RF = HDG.RecipeFilters
local VF = HDG.VendorFilters
local C  = HDG.Constants

RF.ANY = "*"
RF.Tick, RF.Split, RF.Toggle, RF.ClearGroup = VF.Tick, VF.Split, VF.Toggle, VF.ClearGroup

-- The ticks as an ask's byGroup.
function RF.ByGroup(ticks) return (VF.ByGroup(ticks)) end

function RF.IsKnown(knowledge, itemID)
    return knowledge.mine[itemID] == true or knowledge.alts[itemID] == true
end

-- ===== What a recipe answers ==================================================

-- The model's field of values, as a set. Profession and expansion are one value each.
local SETS = { src = "kinds", zone = "zones", rep = "reps", cur = "curs" }
local ONE  = { prof = "profession", exp = "expansion" }

local PEOPLE = { vendor = true, trainer = true, none = true }
local function _isMoreKind(kind) return not PEOPLE[kind] end

-- [group] = does the recipe answer the group's "*"?
local ANY = {}
function ANY.prof(ask, m) return ask.mine[m.profession] == true end
function ANY.rep(_, m) return next(m.reps) ~= nil end
function ANY.src(_, m)
    for kind in pairs(m.kinds) do
        if _isMoreKind(kind) then return true end
    end
    return false
end

local function _has(ask, m, group, value)
    if value == RF.ANY then return ANY[group](ask, m) end
    if ONE[group] then return m[ONE[group]] == value end
    return m[SETS[group]][value] == true
end

local function _hasOneOf(ask, m, group, wanted)
    for value in pairs(wanted) do
        if _has(ask, m, group, value) then return true end
    end
    return false
end

-- Everything but the search. `skip` leaves one group out: a menu's own ticks do not shrink
-- its counts, and the Zone menu's leave out where the player stands as well, or it would
-- only ever offer that.
local function _fits(ask, m, skip)
    if ask.unlearned and RF.IsKnown(ask.knowledge, m.itemID) then return false end
    if ask.zones and skip ~= "zone" and not _hasOneOf(ask, m, "zone", ask.zones) then return false end
    for group, wanted in pairs(ask.byGroup) do
        if group ~= skip and not _hasOneOf(ask, m, group, wanted) then return false end
    end
    return true
end

-- The model's own words, then the names its NPCs go by in the client's language.
local function _saysNeedle(ask, m)
    if ask.needle == "" or m.search:find(ask.needle, 1, true) then return true end
    local names = ask.npcSearch[m.itemID]   -- exception(nullable): no NPC of this recipe has a name of its own here
    return names ~= nil and names:find(ask.needle, 1, true) ~= nil
end

function RF.Passes(ask, m, skip) return _fits(ask, m, skip) and _saysNeedle(ask, m) end

-- { [tick] = how many recipes it would list } for one group.
function RF.Counts(ask, models, group)
    local out = {}
    local function add(value)
        local tick = RF.Tick(group, value)
        out[tick] = (out[tick] or 0) + 1   -- exception(nullable): the first recipe under it
    end
    for _, m in ipairs(models) do
        if RF.Passes(ask, m, group) then
            if ONE[group] then add(m[ONE[group]]) else
                for value in pairs(m[SETS[group]]) do add(value) end
            end
            if ANY[group] and ANY[group](ask, m) then add(RF.ANY) end
        end
    end
    return out
end

-- ===== What a teacher answers =================================================

-- Zone and source are the teacher's own.
local function _standsRight(ask, t)
    local zones, kinds = ask.byGroup.zone, ask.byGroup.src
    if ask.zones and not ask.zones[t.zone or ""] then return false end   -- exception(optional): a drop names no zone
    if zones and not zones[t.zone or ""] then return false end           -- exception(optional): as above
    return not kinds or kinds[t.kind] == true or (kinds[RF.ANY] == true and _isMoreKind(t.kind))
end

-- One who trains a skill line and teaches no recipe itself: nothing of theirs to learn, to
-- pay for or to earn a reputation for.
local function _trainingFits(ask, t)
    local g = ask.byGroup
    if ask.unlearned or g.rep or g.cur then return false end
    for _, tier in pairs(t.tiers) do
        local isProf = not g.prof or g.prof[tier.prof] or (g.prof[RF.ANY] and ask.mine[tier.prof])
        if isProf and (not g.exp or g.exp[tier.tier]) then return true end
    end
    return false
end

-- Does the search name the teacher? Then every recipe of theirs is what was searched for.
local function _isNamed(ask, t) return ask.needle == "" or t.search:find(ask.needle, 1, true) ~= nil end

-- Of what they teach, is this recipe one the filters ask for?
function RF.TeachesFitting(ask, t, m)
    return (_isNamed(ask, t) or m.title:find(ask.needle, 1, true) ~= nil) and _fits(ask, m)
end

function RF.TeacherPasses(ask, t)
    if not _standsRight(ask, t) then return false end
    if #t.recipes == 0 then return _isNamed(ask, t) and _trainingFits(ask, t) end
    for _, r in ipairs(t.recipes) do
        if RF.TeachesFitting(ask, t, r.model) then return true end
    end
    return false
end

-- ===== What the player reads ==================================================

local ANY_LABEL = { prof = "RS_MY_PROFESSIONS", src = "RS_SRC_MORE", rep = "RS_REP_ANY" }

local LABEL = {
    prof = function(value) return value end,
    exp  = function(value) return value end,
    rep  = function(value) return value end,
    src  = function(value) return HDG.Locale:Get("RS_KIND_" .. value:upper()) end,
    zone = function(value) return HDG.ZoneNameResolver:Localize(value) end,
    cur  = function(value) return HDG.DecorFilters.ValueLabel("price", value) end,
}

function RF.Label(group, value)
    if value == RF.ANY then return HDG.Locale:Get(ANY_LABEL[group]) end
    return LABEL[group](value)
end

-- Where a value stands in its menu: these first, in this order, then by name. Those up to
-- HEAD stand over a line.
local FIRST = { prof = { [RF.ANY] = 1 }, rep = { [RF.ANY] = 1 }, zone = {}, exp = {},
                src = { vendor = 1, trainer = 2, [RF.ANY] = 3 },
                cur = { ["currency:" .. C.CURRENCY_GOLD] = 1 } }
local HEAD  = { prof = 1, rep = 1, src = 3 }
for i, e in ipairs(C.EXPANSION_DATA) do FIRST.exp[e.display] = #C.EXPANSION_DATA - i end   -- the newest first

-- A menu's { tick, label, isHead } rows: every value with a count, and any that is ticked.
function RF.MenuValues(group, counts, ticks)
    local out, heads = VF.ValuesOf(group, counts, ticks, function(value) return RF.Label(group, value) end, FIRST[group]), HEAD[group]
    if heads then   -- exception(nullable): most menus set nothing apart
        for _, row in ipairs(out) do row.isHead = row.first <= heads end
    end
    return out
end
