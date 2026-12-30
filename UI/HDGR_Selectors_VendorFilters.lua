-- HDGR_Selectors_VendorFilters.lua
-- ============================================================================
-- Shop by Vendor's filters: what they ask, the vendors they leave, the menus with a count
-- beside every value, and the chips under the search. What a tick means and how a vendor
-- answers it is HDG.VendorFilters; the vendors themselves are HDGR_Selectors_Acquisition.lua.

HDG = HDG or {}
local Selectors = HDG.Selectors
local C  = HDG.Constants
local VF = HDG.VendorFilters

local function _text(key) return HDG.Locale:Get(key) end

-- ===== What the filters ask ===================================================

for name, field in pairs({ ticks = "ticks", isUncollected = "uncollected",
                           isInCurrentZone = "inCurrentZone", isMenusOpen = "menusOpen" }) do
    Selectors:Register("acq." .. name, {
        reads = {"session.ui.acquisition." .. field},
        fn = function(state) return state.session.ui.acquisition[field] end,
    })
end

-- The ask HDG.VendorFilters answers. Its shape is documented there.
Selectors:Register("acq.ask", {
    memoized = true,
    calls = {"acq.ticks", "acq.filterQuery", "acq.isUncollected", "acq.isInCurrentZone", "acq.currentZones",
             "decor.isCollected", "decor.isHiddenPvp", "decor.hidesPvp", "recipes.knowledge"},
    fn = function(state, ctx)
        local function read(name) return Selectors:Call(name, state, ctx) end
        local byGroup, recipes = VF.ByGroup(read("acq.ticks"))
        return {
            byGroup     = byGroup,
            recipes     = recipes,
            needle      = read("acq.filterQuery"):lower():match("^%s*(.-)%s*$"),
            uncollected = read("acq.isUncollected"),
            zones       = read("acq.isInCurrentZone") and read("acq.currentZones") or nil,
            isCollected = read("decor.isCollected"),
            isHiddenPvp = read("decor.isHiddenPvp"),
            hidesPvp    = read("decor.hidesPvp"),
            knowledge   = read("recipes.knowledge"),
        }
    end,
})
-- Is there anything to clear? Hide PvP decor is a setting, not a filter.
Selectors:Register("acq.filterActive", {
    calls = {"acq.ticks", "acq.filterQuery", "acq.isUncollected", "acq.isInCurrentZone"},
    fn = function(state, ctx)
        return next(Selectors:Call("acq.ticks", state, ctx)) ~= nil or Selectors:Call("acq.filterQuery", state, ctx) ~= ""
            or Selectors:Call("acq.isUncollected", state, ctx) or Selectors:Call("acq.isInCurrentZone", state, ctx)
    end,
})

-- ===== The vendors that are left ==============================================

Selectors:Register("acq.vendors", {
    memoized = true,  -- perf: filters the vendor walk; memo dedupes per flush
    reads = {"session.resolvers.staticData.tick", "session.resolvers.catalog.tick"},
    calls = {"acq.allVendors", "acq.ask"},
    fn = function(state, ctx)
        local ask, out = Selectors:Call("acq.ask", state, ctx), {}
        for _, v in ipairs(Selectors:Call("acq.allVendors", state, ctx)) do
            if VF.Passes(ask, v) then out[#out + 1] = v end
        end
        return out
    end,
})
Selectors:Register("acq.countLabel", {
    reads = {"account.config.locale"},
    calls = {"acq.vendors", "acq.filterActive"},
    fn = function(state, ctx)
        local n = #Selectors:Call("acq.vendors", state, ctx)
        if n == 0 then return _text("ACQ_COUNT_NONE") end
        if not Selectors:Call("acq.filterActive", state, ctx) then return _text("ACQ_COUNT_ALL"):format(n) end
        return n == 1 and _text("ACQ_COUNT_ONE") or _text("ACQ_COUNT_FOUND"):format(n)
    end,
})

-- ===== The Filters bar ========================================================

local _countTicks = HDG.VendorFilters.CountTicks
-- The Filters button's badge: every tick is in one of its menus.
Selectors:Register("acq.menuTickCount", {
    calls = {"acq.ticks"},
    fn = function(state, ctx) return _countTicks(Selectors:Call("acq.ticks", state, ctx)) end,
})

local function _menuRows(menu, counts, ticks)
    local rows = {
        { kind = "action", text = _text("DECOR_FM_CLEAR"):format(_text(menu.label)),
          action = "ACQ_CLEAR_FILTERS", payload = { menu = menu.id } },
        { kind = "divider" },
    }
    for _, entry in ipairs(VF.MenuValues(menu.id, counts, ticks)) do
        rows[#rows + 1] = { kind = "checkbox", value = entry.tick, text = entry.label }
    end
    if #rows == 2 then rows[3] = { kind = "title", text = _text("DECOR_FM_NONE_FIT") } end
    return rows
end

for _, menu in ipairs(C.VENDOR_FILTER_MENUS) do
    local counts = "acq.filterCounts_" .. menu.id
    Selectors:Register(counts, {
        memoized = true,
        reads = {"session.resolvers.staticData.tick", "session.resolvers.catalog.tick"},
        calls = {"acq.ask", "acq.allVendors"},
        fn = function(state, ctx)
            return VF.Counts(Selectors:Call("acq.ask", state, ctx), Selectors:Call("acq.allVendors", state, ctx), menu.id)
        end,
    })
    -- Named by the menu button, not bound: read when the menu opens.
    Selectors:Register("acq.filterMenu_" .. menu.id, {
        reads = {"account.config.locale", "session.itemNames.names"},
        calls = {counts, "acq.ticks"},
        fn = function(state, ctx)
            return _menuRows(menu, Selectors:Call(counts, state, ctx), Selectors:Call("acq.ticks", state, ctx))
        end,
    })
    Selectors:Register("acq.filterMenuCount_" .. menu.id, {
        calls = {"acq.ticks"},
        fn = function(state, ctx) return _countTicks(Selectors:Call("acq.ticks", state, ctx), menu.id) end,
    })
end

-- ===== Under the search: what is ticked =======================================
-- One chip per tick, in the menus' order, then by name.
local MENU_ORDER = {}
for i, menu in ipairs(C.VENDOR_FILTER_MENUS) do MENU_ORDER[menu.id] = i end

Selectors:Register("acq.chips", {
    memoized = true,
    reads = {"account.config.locale", "session.itemNames.names"},
    calls = {"acq.ticks"},
    fn = function(state, ctx)
        local out = {}
        for tick in pairs(Selectors:Call("acq.ticks", state, ctx)) do
            local group, value = VF.Split(tick)
            out[#out + 1] = { tick = tick, order = MENU_ORDER[group], label = _text("DECOR_CHIP_VALUE"):format(VF.Label(group, value)) }
        end
        table.sort(out, function(a, b)
            if a.order ~= b.order then return a.order < b.order end
            if a.label ~= b.label then return a.label < b.label end
            return a.tick < b.tick
        end)
        return out
    end,
})
Selectors:Register("acq.hasChips", {
    calls = {"acq.ticks"},
    fn = function(state, ctx) return next(Selectors:Call("acq.ticks", state, ctx)) ~= nil end,
})
