-- HDG.RepFilters -- what the Reputations filters ask, and what a reputation answers
-- ============================================================================
-- A TICK is one value of one group, written "group:value", as in Shop by Vendor
-- (HDG.VendorFilters, whose tick helpers these are):
--
--   "exp:Legion"             the expansion most of its vendors stand in, "?" for none
--   "zone:Suramar"           a zone one of its vendors stands in
--   "kind:standing"          Friendly to Exalted, renown, or friendship ranks (friend)
--   "gives:decor"            sells decor, or recipes of the profession named
--   "own:some"               how much of what it sells is collected or known: none, some, all
--
-- Any ticked value of a group passes it, and every group with a tick has to pass.
--
-- An ASK is what is asked, built by the selector reputations.ask:
--   byGroup     { [group] = { [value] = true } }
--   query       the search in lower case, "" for none
--   canBuy      something here can be bought with the standing the player has
--   needRep     something here needs a higher one; with canBuy, either will do
--   myFaction   only what this character can earn
--   stats       reputations.stats, by reputation key
-- The reputations are reputations.index's.
--
-- In Core, not beside the selectors: the reducers flip ticks through it.

HDG = HDG or {}
HDG.RepFilters = HDG.RepFilters or {}
local RF = HDG.RepFilters
local VF = HDG.VendorFilters
local C  = HDG.Constants

RF.DECOR, RF.UNKNOWN_EXP = "decor", "?"
RF.Tick, RF.Split, RF.Toggle, RF.ClearGroup = VF.Tick, VF.Split, VF.Toggle, VF.ClearGroup

-- The ticks as an ask's byGroup.
function RF.ByGroup(ticks) return (VF.ByGroup(ticks)) end

-- ===== What a reputation answers ==============================================

local function _own(st)
    if st.done then return "all" end
    return st.count.got > 0 and "some" or "none"
end

-- The game's own word for how it is earned, where it gives one: Ella's gate is worded as a
-- standing, but she has friendship ranks.
local TRACK_OF = { standard = "standing", renown = "renown", friendship = "friend" }

-- One value a group, or a list of them.
local ANSWER = {
    exp   = function(_, rep) return rep.expansion end,
    zone  = function(_, rep) return rep.zones end,
    kind  = function(ask, rep)
        local prog = ask.stats[rep.key].prog
        return prog and TRACK_OF[prog.type] or rep.track   -- exception(nullable): no standing known, so by its gates
    end,
    gives = function(_, rep) return rep.gives end,
    own   = function(ask, rep) return _own(ask.stats[rep.key]) end,
}

local function _eachAnswer(ask, rep, group, visit)
    local answer = ANSWER[group](ask, rep)
    if type(answer) ~= "table" then return visit(answer) end
    for _, value in ipairs(answer) do visit(value) end
end
local function _hasOneOf(ask, rep, group, wanted)
    local found = false
    _eachAnswer(ask, rep, group, function(value) found = found or wanted[value] == true end)
    return found
end

local function _passesTicks(ask, st)
    if ask.myFaction and st.other then return false end
    if not (ask.canBuy or ask.needRep) then return true end
    return ask.canBuy and st.count.buy > 0 or ask.needRep and st.count.locked > 0
end

-- `skip` leaves one group out: a menu's own ticks do not shrink its counts.
function RF.Passes(ask, rep, skip)
    if not _passesTicks(ask, ask.stats[rep.key]) then return false end
    for group, wanted in pairs(ask.byGroup) do
        if group ~= skip and not _hasOneOf(ask, rep, group, wanted) then return false end
    end
    return ask.query == "" or rep.search:find(ask.query, 1, true) ~= nil
end

-- { [tick] = how many reputations it would list } for one group.
function RF.Counts(ask, reps, group)
    local out = {}
    local function add(value)
        local tick = RF.Tick(group, value)
        out[tick] = (out[tick] or 0) + 1   -- exception(nullable): the first one under it
    end
    for _, rep in ipairs(reps) do
        if RF.Passes(ask, rep, group) then _eachAnswer(ask, rep, group, add) end
    end
    return out
end

-- ===== What the player reads ==================================================

local LABEL = {
    exp   = function(value) return value == RF.UNKNOWN_EXP and HDG.Locale:Get("DQ_EXP_UNKNOWN") or value end,
    zone  = function(value) return value end,
    kind  = function(value) return HDG.Locale:Get("REP_KIND_" .. value:upper()) end,
    gives = function(value) return value == RF.DECOR and HDG.Locale:Get("REP_GIVES_DECOR") or HDG.Locale:Get("REP_GIVES_RECIPES"):format(value) end,
    own   = function(value) return HDG.Locale:Get("REP_OWN_" .. value:upper()) end,
}
function RF.Label(group, value) return LABEL[group](value) end

-- "None yet" alone would not say of what.
function RF.ChipLabel(group, value)
    if group == "own" then return HDG.Locale:Get("REP_OWN_CHIP_" .. value:upper()) end
    return RF.Label(group, value)
end

-- Where a value stands in its menu: these in this order, the rest by name after them.
local FIRST = { zone = {}, exp = {}, kind = { standing = 1, renown = 2, friend = 3 },
                gives = { [RF.DECOR] = 1 }, own = { none = 1, some = 2, all = 3 } }
for i, e in ipairs(C.EXPANSION_DATA) do FIRST.exp[e.display] = #C.EXPANSION_DATA - i end   -- the newest first

-- A menu's { tick, label } rows: every value with a count, and any that is ticked.
function RF.MenuValues(group, counts, ticks)
    return VF.ValuesOf(group, counts, ticks, function(value) return RF.Label(group, value) end, FIRST[group])
end
