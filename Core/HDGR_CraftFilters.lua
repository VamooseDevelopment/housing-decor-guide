-- HDG.CraftFilters -- what the Recipes filters ask, and what a recipe answers
-- ============================================================================
-- A TICK is one value of one group, written "group:value", as in Recipe Sources
-- (HDG.RecipeFilters, whose tick helpers these are):
--
--   "prof:Tailoring"  "prof:*"     the recipe's profession; * = one of this character's
--   "exp:Midnight"                 its expansion
--   "by:any" "by:none" "by:me" "by:<name>"   who knows it: anyone on the account, nobody, this
--                                  character, an alt (a name's capital keeps it off the words)
--   "mat:ready" .. "mat:none"      how much of its materials the account holds
--   "own:yes"  "own:no"            is its decor collected
--
-- Any ticked value of a group passes it, and every group with a tick has to pass.
--
-- An ASK is what is asked, built by the selector recipes.ask:
--   byGroup      { [group] = { [value] = true } }
--   words        the search's words (HDG.SearchText), none for no search
--   canCraft     the Can craft tick
--   mine         { [profession] = true }, this character's
--   knowledge    recipes.knowledge
--   coverage     { [itemID] = 0..1 }, how much of a recipe's materials is on hand
--   texts        { [itemID] = what the search reads }, recipes.texts; nil with no words
-- A recipe is a row of recipes.allRecipes.
--
-- In Core, not beside the selectors: the reducers flip ticks through it.

HDG = HDG or {}
HDG.CraftFilters = HDG.CraftFilters or {}
local CF = HDG.CraftFilters
local RF = HDG.RecipeFilters
local C  = HDG.Constants

CF.ANY = RF.ANY
CF.ALL = "all"   -- a menu's own "All professions" row: picking it empties the group
CF.Tick, CF.Split, CF.ByGroup = RF.Tick, RF.Split, RF.ByGroup
CF.IsKnown = RF.IsKnown

-- ===== How much of the materials there is =====================================

-- From the fullest: the least a recipe has on hand to stand here.
CF.BUCKETS = { { id = "ready", from = 1 }, { id = "most", from = 0.75 }, { id = "half", from = 0.5 },
               { id = "some", from = 0 }, { id = "none" } }

function CF.Bucket(part)
    if part <= 0 then return "none" end
    for _, b in ipairs(CF.BUCKETS) do
        if part >= b.from then return b.id end
    end
end

-- ===== What a recipe answers ==================================================
-- [group] = its values for this recipe, written into `out`; returns how many.

local VALUES = {}
CF.VALUES = VALUES   -- Goblin's rows answer the first three the same way (HDG.GoblinFilters)
function VALUES.prof(ask, m, out)
    out[1], out[2] = m.profession, CF.ANY
    return ask.mine[m.profession] and 2 or 1
end
function VALUES.exp(_, m, out)
    out[1] = m.expansion
    return m.expansion and 1 or 0   -- exception(nullable): a recipe scanned before its expansion was
end
function VALUES.by(ask, m, out)
    local K, n = ask.knowledge, 1
    if not CF.IsKnown(K, m.itemID) then out[1] = "none"; return 1 end
    out[1] = "any"
    if K.mine[m.itemID] then n = 2; out[2] = "me" end
    for _, alt in ipairs(K.altChars[m.itemID] or {}) do   -- exception(nullable): no alt knows it
        n = n + 1
        out[n] = alt.name
    end
    return n
end
function VALUES.mat(ask, m, out) out[1] = CF.Bucket(ask.coverage[m.itemID]); return 1 end
function VALUES.own(_, m, out) out[1] = m.isDecorCollected and "yes" or "no"; return 1 end

local _answers = {}   -- one table for every question: nothing keeps it past the next
local function _hasOneOf(ask, m, group, wanted)
    for i = 1, VALUES[group](ask, m, _answers) do
        if wanted[_answers[i]] then return true end
    end
    return false
end

function CF.CanCraft(ask, m) return ask.knowledge.mine[m.itemID] == true and ask.coverage[m.itemID] >= 1 end

-- `skip` leaves one group out: a menu's own ticks do not shrink its counts.
function CF.Passes(ask, m, skip)
    if ask.canCraft and not CF.CanCraft(ask, m) then return false end
    if ask.texts and not HDG.SearchText.Says(ask.texts[m.itemID], ask.words) then return false end
    for group, wanted in pairs(ask.byGroup) do
        if group ~= skip and not _hasOneOf(ask, m, group, wanted) then return false end
    end
    return true
end

-- { [tick] = how many recipes it would list }, and how many of them someone knows; the
-- group's "all" row counts every recipe the other filters leave.
local function _count(all, known, tick, isKnown)
    all[tick] = (all[tick] or 0) + 1   -- exception(nullable): the first recipe under it
    if isKnown then known[tick] = (known[tick] or 0) + 1 end   -- exception(nullable): as above
end
function CF.Counts(ask, models, group)
    local all, known, seen, everything = {}, {}, {}, CF.Tick(group, CF.ALL)
    for _, m in ipairs(models) do
        if CF.Passes(ask, m, group) then
            local isKnown = CF.IsKnown(ask.knowledge, m.itemID)
            _count(all, known, everything, isKnown)
            for i = 1, VALUES[group](ask, m, seen) do _count(all, known, CF.Tick(group, seen[i]), isKnown) end
        end
    end
    return all, known
end

-- ===== What the player reads ==================================================

local WORDS = {
    prof = { [CF.ANY] = "RS_MY_PROFESSIONS" },
    by   = { any = "REC_BY_ANY", none = "REC_BY_NONE" },
    mat  = { ready = "REC_MAT_READY", most = "REC_MAT_MOST", half = "REC_MAT_HALF", some = "REC_MAT_SOME", none = "REC_MAT_NONE" },
    own  = { no = "REC_OWN_NO", yes = "REC_OWN_YES" },
}
-- A chip stands away from its menu's heading, so it says more.
local CHIP = { mat = { ready = "REC_CHIP_READY", most = "REC_CHIP_MOST", half = "REC_CHIP_HALF", some = "REC_CHIP_SOME", none = "REC_CHIP_NONE" } }

-- `me` is this character's name.
function CF.Label(group, value, me)
    if group == "by" and value == "me" then return HDG.Locale:Get("REC_BY_ME"):format(me) end
    local key = WORDS[group] and WORDS[group][value]   -- exception(nullable): a name needs no words of ours
    return key and HDG.Locale:Get(key) or value
end
function CF.ChipLabel(group, value, me)
    local key = CHIP[group] and CHIP[group][value]   -- exception(nullable): most chips read as their menu's row
    return key and HDG.Locale:Get(key) or CF.Label(group, value, me)
end

-- Where a value stands in its menu: these first, in this order, then by name.
local FIRST = { prof = { [CF.ANY] = 1 }, exp = {}, by = { any = 1, none = 2, me = 3 },
                mat = { ready = 1, most = 2, half = 3, some = 4, none = 5 }, own = { no = 1, yes = 2 } }
for i, e in ipairs(C.EXPANSION_DATA) do FIRST.exp[e.display] = #C.EXPANSION_DATA - i end   -- the newest first

-- A menu's rows, without the tick that stands for everything: its row is the menu's own first.
-- `place` says which stand before the rest; nil for this module's own groups.
function CF.ValuesOf(group, counts, ticks, labelOf, place)
    local out = HDG.VendorFilters.ValuesOf(group, counts, ticks, labelOf, place or FIRST[group])   -- exception(optional): as above
    for i = #out, 1, -1 do
        if out[i].value == CF.ALL then table.remove(out, i) end
    end
    return out
end
function CF.MenuValues(group, counts, ticks, me)
    return CF.ValuesOf(group, counts, ticks, function(value) return CF.Label(group, value, me) end)
end

-- ===== Where a tick is kept ===================================================
-- Professions are saved per character and expansions for the account, as sets of names from
-- before there were ticks; the rest last until the window closes.

-- What this character's list starts on: its own professions, or everything without any.
function CF.DefaultProfessions(state)
    local char = state.account.characters[state.session.identity.charKey]   -- exception(nullable): char record may not exist yet
    if not char or next(HDG.Profession.NamesOf(char)) == nil then return {} end
    return { [CF.ANY] = true }
end

-- Every tick, wherever it is kept.
function CF.Ticks(state)
    local saved, out = state.account.ui.recipes, {}
    local profs = saved.professionFilterByChar[state.session.identity.charKey] or CF.DefaultProfessions(state)   -- exception(nullable): not chosen yet
    for name in pairs(profs) do out[CF.Tick("prof", name)] = true end
    for name in pairs(saved.expansionFilter) do out[CF.Tick("exp", name)] = true end
    for tick in pairs(state.session.ui.recipes.ticks) do out[tick] = true end
    return out
end

local SETS = {}
function SETS.prof(state)
    local byChar, charKey = state.account.ui.recipes.professionFilterByChar, state.session.identity.charKey
    if not byChar[charKey] then byChar[charKey] = CF.DefaultProfessions(state) end   -- exception(nullable): not chosen yet
    return byChar[charKey]
end
function SETS.exp(state) return state.account.ui.recipes.expansionFilter end

local function _flip(set, key) set[key] = not set[key] or nil end   -- exception(false-positive): an unticked value leaves its set

function CF.Toggle(state, tick)
    local group, value = CF.Split(tick)
    if value == CF.ALL then return CF.Clear(state, group) end
    if SETS[group] then return _flip(SETS[group](state), value) end
    _flip(state.session.ui.recipes.ticks, tick)
end

-- One group's ticks, or every one.
function CF.Clear(state, group)
    if SETS[group] then return wipe(SETS[group](state)) end
    if group then return RF.ClearGroup(state.session.ui.recipes.ticks, group) end
    wipe(SETS.prof(state)); wipe(SETS.exp(state))
    state.session.ui.recipes.ticks = {}
end

CF.PATHS = { prof = "account.ui.recipes.professionFilterByChar", exp = "account.ui.recipes.expansionFilter" }
function CF.PathOf(group) return CF.PATHS[group] or "session.ui.recipes.ticks" end   -- exception(false-positive): the groups that are not saved share one path
