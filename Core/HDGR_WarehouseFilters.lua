-- HDG.WarehouseFilters -- what the Warehouse's Materials filters ask, and what a material answers
-- ============================================================================
-- A TICK is "group:value", as in Recipes (HDG.CraftFilters):
--
--   "prof:Tailoring"  "prof:*"   a decor of this profession takes it; * = one of this character's
--   "exp:Midnight"               a decor of this expansion takes it
--
-- Any ticked value of a group passes it, and both groups have to pass. A material is taken by
-- decor of several professions and expansions, so it answers with all of them.
--
-- An ASK is what is asked, built by the selector warehouse.ask:
--   byGroup     { [group] = { [value] = true } }
--   needle      the search in lower case, "" for none
--   onHand, queueNeeds   the two ticks beside it
--   mine        { [profession] = true }, this character's
-- A material is a row of warehouse.materials: { name, have, need, profs, exps }.
--
-- In Core, not beside the selectors: the reducers flip ticks through it.

HDG = HDG or {}
HDG.WarehouseFilters = HDG.WarehouseFilters or {}
local WF = HDG.WarehouseFilters
local RF = HDG.RecipeFilters
local CF = HDG.CraftFilters

-- ===== Where the ticks are kept ===============================================
-- For the session. Until one is touched the list starts on this character's professions, or on
-- everything without any; `ticks` is false until then.

function WF.Ticks(state)
    local ticks = state.session.ui.warehouse.ticks
    if ticks then return ticks end
    return next(CF.DefaultProfessions(state)) and { [CF.Tick("prof", CF.ANY)] = true } or {}
end

function WF.Toggle(state, tick)
    local ui, group, value = state.session.ui.warehouse, CF.Split(tick)
    ui.ticks = WF.Ticks(state)
    if value == CF.ALL then return RF.ClearGroup(ui.ticks, group) end
    RF.Toggle(ui.ticks, tick)
end

-- ===== What a material answers ================================================

local VALUES = { prof = "profs", exp = "exps" }

local function _hasOneOf(ask, m, group, wanted)
    for value in pairs(m[VALUES[group]]) do
        if wanted[value] or group == "prof" and wanted[CF.ANY] and ask.mine[value] then return true end
    end
    return false
end

-- `skip` leaves one group out: a menu's own ticks do not shrink its counts.
function WF.Passes(ask, m, skip)
    if ask.onHand and m.have == 0 or ask.queueNeeds and m.need == 0 then return false end
    if ask.needle ~= "" and not m.name:lower():find(ask.needle, 1, true) then return false end
    for group, wanted in pairs(ask.byGroup) do
        if group ~= skip and not _hasOneOf(ask, m, group, wanted) then return false end
    end
    return true
end

local MINE = { [CF.ANY] = true }
-- { [tick] = how many materials it would list }
function WF.Counts(ask, materials, group)
    local counts, any = {}, CF.Tick(group, CF.ANY)
    local function count(tick) counts[tick] = (counts[tick] or 0) + 1 end   -- exception(nullable): the first under it
    for _, m in ipairs(materials) do
        if WF.Passes(ask, m, group) then
            count(CF.Tick(group, CF.ALL))
            for value in pairs(m[VALUES[group]]) do count(CF.Tick(group, value)) end
            if group == "prof" and _hasOneOf(ask, m, group, MINE) then count(any) end
        end
    end
    return counts
end
