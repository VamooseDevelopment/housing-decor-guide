-- HDGR_Selectors_GoblinFilters.lua
-- ============================================================================
-- Goblin's filters and what they leave: every decor a recipe crafts with its figures, the
-- ask, the menus with a count beside every value, and the chips under the ticks. What a tick
-- means is HDG.GoblinFilters; the prices, the table and the opened box are
-- HDGR_Selectors_Goblin.lua.

HDG = HDG or {}
local Selectors = HDG.Selectors
local C  = HDG.Constants
local P  = C.GOBLIN_STAGE
local GF = HDG.GoblinFilters
local RM = HDG.RecipeModels

local UI_PATH = "session.ui.mogul.goblin"

local function _text(key) return HDG.Locale:Get(key) end

for _, field in ipairs({ "ticks", "search", "haveLumber" }) do
    Selectors:DefinePath("goblin." .. field, UI_PATH .. "." .. field)
end

-- ===== Every decor, with its figures ==========================================

-- The scored recipes, kept on what the prices come from alone: scoring them again on every bag
-- tick, name and filter was 1.4 MB a time (2026-09-13). A row is its own metatable, so what is
-- read off the player goes on a light copy of it.
Selectors:Register("goblin.profitData", {
    memoized = true,
    calls = { "recipes.db" },
    reads = {
        "account.prices",  -- resolver-facade contract (sweep rule 4c)
        "session.resolvers.prices.tick",
        "account.config.preferredPriceAddon",
    },
    fn = function(state, ctx)
        local data = HDG.Goblin:BuildProfitData(Selectors:Call("recipes.db", state, ctx))
        for _, row in ipairs(data) do row.__index = row end
        return data
    end,
})

-- { [lumber] = how much of it the craft queue takes }
local function _queuedLumber(data, queued)
    local out = {}
    for _, row in ipairs(data) do
        local n = queued[row.itemID]   -- exception(nullable): not queued
        if n and row.lumberType then
            out[row.lumberType] = (out[row.lumberType] or 0) + row.lumberQty * n   -- exception(nullable): the first craft to take it
        end
    end
    return out
end

-- Every decor, in the player's language, with what they hold and have queued and listed:
-- queued, myListedQty; lumberHeld, and lumberNeed (one craft's, on top of the queue's). isTSM:
-- its row shows TSM's columns.
Selectors:Register("goblin.decor", {
    memoized = true,
    calls = { "goblin.profitData", "recipes.queuedQtyMap", "goblin.isTSMActive" },
    reads = {
        "session.itemNames.names", "session.resolvers.bag.tick", "session.resolvers.prices.tick",
        "account.prices", "account.config.preferredPriceAddon",
    },
    fn = function(state, ctx)
        local data, queued = Selectors:Call("goblin.profitData", state, ctx), Selectors:Call("recipes.queuedQtyMap", state, ctx)
        local taken, held, mine, out = _queuedLumber(data, queued), {}, state.account.prices.ownedAuctions, {}
        local isTSM = Selectors:Call("goblin.isTSMActive", state, ctx)
        for i, base in ipairs(data) do
            local lumber = base.lumberType   -- exception(nullable): some crafts take none
            local m = { name = HDG.Format.LocalItemName(base.itemID, base.name), queued = queued[base.itemID] or 0, isTSM = isTSM,   -- exception(nullable): not queued
                        myListedQty = mine[base.itemID] and mine[base.itemID].qty }   -- exception(nullable): none of yours
            if lumber then
                held[lumber] = held[lumber] or HDG.BagObserver:GetTotal(lumber)   -- exception(nullable): its first decor asks
                m.lumberHeld, m.lumberNeed = held[lumber], base.lumberQty + (taken[lumber] or 0)   -- exception(nullable): the queue takes none
            end
            m.__index = m
            out[i] = setmetatable(m, base)
        end
        return out
    end,
})

-- ===== What the filters ask ===================================================

-- The ask HDG.GoblinFilters answers. Its shape is documented there.
Selectors:Register("goblin.ask", {
    memoized = true,
    reads = { "account.characters.*.professions", "session.identity.charKey" },
    calls = { "goblin.ticks", "goblin.search", "goblin.haveLumber", "recipes.knowledge" },
    fn = function(state, ctx)
        return { byGroup    = GF.ByGroup(Selectors:Call("goblin.ticks", state, ctx)),
                 needle     = Selectors:Call("goblin.search", state, ctx):lower():match("^%s*(.-)%s*$"),
                 haveLumber = Selectors:Call("goblin.haveLumber", state, ctx),
                 mine       = RM.MyProfessions(state),
                 knowledge  = Selectors:Call("recipes.knowledge", state, ctx) }
    end,
})
-- Is there anything to clear?
Selectors:Register("goblin.filterActive", {
    calls = { "goblin.ticks", "goblin.search", "goblin.haveLumber" },
    fn = function(state, ctx)
        return next(Selectors:Call("goblin.ticks", state, ctx)) ~= nil or Selectors:Call("goblin.search", state, ctx) ~= ""
            or Selectors:Call("goblin.haveLumber", state, ctx)   -- exception(false-positive): any of the three, not a default
    end,
})
for name, tick in pairs({ knownOnly = GF.Tick("by", "any"), yoursOnly = GF.Tick("ah", "yours") }) do
    Selectors:Register("goblin." .. name, {
        calls = { "goblin.ticks" },
        fn = function(state, ctx) return Selectors:Call("goblin.ticks", state, ctx)[tick] == true end,
    })
end

Selectors:Register("goblin.shown", {
    memoized = true,
    calls = { "goblin.decor", "goblin.ask" },
    fn = function(state, ctx)
        local ask, out = Selectors:Call("goblin.ask", state, ctx), {}
        for _, m in ipairs(Selectors:Call("goblin.decor", state, ctx)) do
            if GF.Passes(ask, m) then out[#out + 1] = m end
        end
        return out
    end,
})

Selectors:Register("goblin.countLabel", {
    reads = { "account.config.locale" }, calls = { "goblin.shown" },
    fn = function(state, ctx)
        local n = #Selectors:Call("goblin.shown", state, ctx)
        return n == 0 and _text("GOB_COUNT_NONE") or n == 1 and _text("GOB_COUNT_ONE") or _text("GOB_COUNT"):format(n)
    end,
})
Selectors:Register("goblin.hasShown", {
    calls = { "goblin.shown" }, fn = function(state, ctx) return #Selectors:Call("goblin.shown", state, ctx) > 0 end,
})
Selectors:Register("goblin.blankText", {
    reads = { "account.config.locale" }, calls = { "goblin.ask" },
    fn = function(state, ctx)
        local needle = Selectors:Call("goblin.ask", state, ctx).needle
        return needle == "" and _text("GOB_BLANK_FILTERS") or _text("REC_BLANK_SEARCH"):format(needle)
    end,
})

-- ===== The menus ==============================================================

local _countTicks = HDG.VendorFilters.CountTicks

local ALL_ROW = { prof = "REC_ALL_PROFESSIONS", exp = "RS_ALL_EXPANSIONS" }

-- The ticks as the menus show them: "All professions" is on while no profession is. The
-- Warehouse's two menus read the same.
function RM.MenuTicks(ticks)
    local out = {}
    for tick in pairs(ticks) do out[tick] = true end
    for group in pairs(ALL_ROW) do
        if _countTicks(ticks, group) == 0 then out[GF.Tick(group, GF.ALL)] = true end
    end
    return out
end
RM.CountTicks = _countTicks

Selectors:Register("goblin.menuTicks", {
    memoized = true,
    calls = { "goblin.ticks" },
    fn = function(state, ctx) return RM.MenuTicks(Selectors:Call("goblin.ticks", state, ctx)) end,
})

-- What stands over a line in its menu, as the "All" rows do.
local OVER_LINE = { [GF.Tick("prof", GF.ANY)] = true, ["by:any"] = true, ["by:none"] = true, ["ah:yours"] = true }

local function _valueRow(group, entry)
    local row, dress = { kind = "checkbox", value = entry.tick, text = entry.label }, RM.DressMenuRow[group]
    if dress then dress(row, entry) end   -- exception(optional): the other menus' rows are a name and a count
    return row
end
-- `values` are MenuValues' of a filter module.
function RM.MenuRows(group, values)
    local rows = {}
    if #values == 0 then return { { kind = "title", text = _text("DECOR_FM_NONE_FIT") } } end
    if ALL_ROW[group] then rows[1] = { kind = "checkbox", value = GF.Tick(group, GF.ALL), text = _text(ALL_ROW[group]) } end
    local wasOver = rows[1] ~= nil
    for _, entry in ipairs(values) do
        local isOver = OVER_LINE[entry.tick] == true
        if wasOver and not isOver then rows[#rows + 1] = { kind = "divider" } end
        wasOver = isOver
        rows[#rows + 1] = _valueRow(group, entry)
    end
    return rows
end

for _, menu in ipairs(C.GOBLIN_FILTER_MENUS) do
    local counts = "goblin.filterCounts_" .. menu.id
    Selectors:Register(counts, {
        memoized = true, calls = { "goblin.ask", "goblin.decor" },
        fn = function(state, ctx)
            return GF.Counts(Selectors:Call("goblin.ask", state, ctx), Selectors:Call("goblin.decor", state, ctx), menu.id)
        end,
    })
    -- Named by the menu button, not bound: read when the menu opens.
    Selectors:Register("goblin.filterMenu_" .. menu.id, {
        reads = { "account.config.locale", "account.config.scheme", "session.itemNames.names", "session.identity.name" },
        calls = { counts, "goblin.ticks" },
        fn = function(state, ctx)
            return RM.MenuRows(menu.id, GF.MenuValues(menu.id, Selectors:Call(counts, state, ctx), Selectors:Call("goblin.ticks", state, ctx), state.session.identity.name))
        end,
    })
    Selectors:Register("goblin.filterMenuCount_" .. menu.id, {
        calls = { "goblin.ticks" },
        fn = function(state, ctx) return _countTicks(Selectors:Call("goblin.ticks", state, ctx), menu.id) end,
    })
end

-- ===== Under the ticks: what else is ticked ===================================
-- One line, whatever is ticked: a chip a tick, in the menus' order; one a menu with how many of
-- its values are ticked when those would not fit; none when neither would, as the menus' own
-- buttons say how many. Known and Your auctions have their own box.

local CHIP_MENU = { ah = "GOB_CHIP_AH" }   -- shorter than its menu's own name

local function _chip(label, tick, menu) return { label = _text("DECOR_CHIP_VALUE"):format(label), tick = tick, menu = menu } end

-- A menu's ticks as chips, by name.
local function _chipsOf(menu, ticks, me)
    local out = {}
    for tick in pairs(ticks) do
        local group, value = GF.Split(tick)
        if group == menu.id and not GF.HAS_BOX[tick] then out[#out + 1] = _chip(GF.Label(group, value, me), tick) end
    end
    table.sort(out, function(a, b) return a.label < b.label end)
    return out
end
local function _foldedChip(menu, n)
    return _chip(_text("GOB_CHIP_MENU"):format(_text(CHIP_MENU[menu.id] or menu.label), n), nil, menu.id)   -- exception(optional): the others' own names are short
end
local function _widthOf(chips)
    local width = 0
    for _, chip in ipairs(chips) do width = width + #chip.label * P.CHIP_LETTER + P.CHIP_PAD end
    return width
end

Selectors:Register("goblin.chips", {
    memoized = true,
    reads = { "account.config.locale", "session.identity.name" },
    calls = { "goblin.ticks" },
    fn = function(state, ctx)
        local ticks, each, folded = Selectors:Call("goblin.ticks", state, ctx), {}, {}
        for _, menu in ipairs(C.GOBLIN_FILTER_MENUS) do
            local chips = _chipsOf(menu, ticks, state.session.identity.name)
            for _, chip in ipairs(chips) do each[#each + 1] = chip end
            if #chips > 0 then folded[#folded + 1] = _foldedChip(menu, #chips) end
        end
        if _widthOf(each) <= P.CHIPS_WIDTH then return each end
        return _widthOf(folded) <= P.CHIPS_WIDTH and folded or {}
    end,
})
