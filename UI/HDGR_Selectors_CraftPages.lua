-- HDGR_Selectors_CraftPages.lua
-- ============================================================================
-- Recipes' page: one recipe's decor in its workshop, and the materials box beside it. In the
-- list it is the recipe picked there, for as many as you mean to make; in the queue the one
-- picked there, for as many as are queued and with what the crafts before it leave.
-- The filters and the list are HDGR_Selectors_CraftFilters.lua's, the queue and the box along
-- the foot HDGR_Selectors_CraftQueue.lua's. How tall the page's boxes stand is at the end.

HDG = HDG or {}
local Selectors = HDG.Selectors
local C  = HDG.Constants
local P  = C.CRAFT_STAGE
local RM = HDG.RecipeModels
local W  = HDG.CraftWords

local UI_PATH = "session.ui.recipes"

local function _text(key) return HDG.Locale:Get(key) end

-- ===== What is on the page ====================================================

-- { itemID, n, isQueued, lines? }: the recipe, how many of it, and in the queue its own lines.
Selectors:Register("recipes.page", {
    memoized = true,
    reads = { UI_PATH .. ".selectedRecipeID", UI_PATH .. ".makeCount" },
    calls = { "recipes.isViewMode_all", "recipes.pickedEntry" },
    fn = function(state, ctx)
        local ui = state.session.ui.recipes
        if Selectors:Call("recipes.isViewMode_all", state, ctx) then
            return ui.selectedRecipeID and { itemID = ui.selectedRecipeID, n = ui.makeCount, isQueued = false }   -- exception(nullable): the list is empty, or not in yet
        end
        local entry = Selectors:Call("recipes.pickedEntry", state, ctx)
        return entry and { itemID = entry.recipeID, n = entry.n, isQueued = true, lines = entry.lines }   -- exception(nullable): everything in the queue
    end,
})
Selectors:Register("recipes.hasPage", {
    calls = { "recipes.page" },
    fn = function(state, ctx) return (Selectors:Call("recipes.page", state, ctx) or nil) ~= nil end,
})

-- A selector of the page: fn(page, recipe, state, ctx), and what it says while there is none.
local function _ofPage(name, blank, spec)
    local calls = { "recipes.page", "recipes.byItem" }
    for _, call in ipairs(spec.calls or {}) do calls[#calls + 1] = call end   -- exception(optional): most need only the page
    Selectors:Register("recipes.page." .. name, {
        memoized = spec.memoized, reads = spec.reads, calls = calls,
        fn = function(state, ctx)
            local page = Selectors:Call("recipes.page", state, ctx)
            if not page then return blank end   -- exception(nullable): nothing picked
            return spec.fn(page, Selectors:Call("recipes.byItem", state, ctx)[page.itemID], state, ctx)
        end,
    })
end

_ofPage("itemID", nil, { fn = function(page) return page.itemID end })
_ofPage("name", "", { fn = function(_, m) return m.name end })
-- "Leatherworking, skill 80    Legion", on Goblin too. `m`: { itemID, profession, expansion };
-- `code`: the expansion's colour on the ground it stands on, nil for a recipe scanned before it was.
function RM.CraftFacts(m, models, code)
    local model = models.byItem[m.itemID]   -- exception(nullable): a recipe with nothing on where it is learned
    local text = model and model.skill and _text("RS_PROF_SKILL"):format(m.profession, model.skill) or m.profession
    return code and text .. "    " .. code .. m.expansion .. "|r" or text
end
_ofPage("facts", "", {
    reads = { "account.config.locale" }, calls = { "recipeSources.models" },
    fn = function(_, m, state, ctx) return RM.CraftFacts(m, Selectors:Call("recipeSources.models", state, ctx), HDG.Expansion.GetColorHex(m.expansion)) end,
})
_ofPage("known", "", {
    reads = { "account.config.locale", "account.config.scheme" }, calls = { "recipes.knowledge" },
    fn = function(_, m, state, ctx) return RM.KnownLine(Selectors:Call("recipes.knowledge", state, ctx), m.itemID, true) end,
})
-- "You own 2, 1 in your bags, 3 on the Auction House"
_ofPage("stock", "", {
    reads = { "account.config.locale", "session.resolvers.catalog.tick", "session.resolvers.bag.tick", "account.prices.ownedAuctions" },
    fn = function(_, m, state)
        local id, parts = m.itemID, {}
        local owned = HDG.HousingCatalogObserver:GetRow(id) and HDG.HousingCatalogObserver:OwnedTotal(id) or 0   -- exception(boundary): the catalog is cold
        parts[1] = owned > 0 and _text("REC_YOU_OWN"):format(owned) or _text("REC_NOT_COLLECTED_YET")
        local bags = HDG.BagObserver:GetBagCount(id)
        if bags > 0 then parts[2] = _text("REC_N_IN_BAGS"):format(bags) end
        local listed = state.account.prices.ownedAuctions[id]   -- exception(nullable): none of yours listed
        if listed then parts[#parts + 1] = _text("REC_N_ON_AH"):format(listed.qty) end
        return table.concat(parts, ", ")
    end,
})
-- Where it can be learned, while nobody knows it.
_ofPage("from", "", {
    reads = { "account.config.locale", "session.npcNames.names" }, calls = { "recipes.knowledge", "recipeSources.models" },
    fn = function(_, m, state, ctx)
        if RM.KnownState(Selectors:Call("recipes.knowledge", state, ctx), m.itemID) ~= "none" then return "" end
        local model = Selectors:Call("recipeSources.models", state, ctx).byItem[m.itemID]
        local source = model and model.sources[1]   -- exception(nullable): nothing recorded
        if not source then return "" end
        local place = source.places[1]   -- exception(nullable): a source with no place recorded
        local name = place and RM.PlaceName(place) or source.label
        return name == source.label and name or source.label .. ": " .. name
    end,
})
Selectors:Register("recipes.page.hasFrom", {
    calls = { "recipes.page.from" }, fn = function(state, ctx) return Selectors:Call("recipes.page.from", state, ctx) ~= "" end,
})
-- Beside the name; a queued recipe nobody knows has the button in the box along the foot.
_ofPage("hasWhere", false, {
    calls = { "recipes.knowledge" },
    fn = function(page, m, state, ctx)
        local known = RM.KnownState(Selectors:Call("recipes.knowledge", state, ctx), m.itemID)
        return known == "alt" or known == "none" and not page.isQueued
    end,
})

-- ===== Its materials ==========================================================

_ofPage("lines", {}, {
    memoized = true,
    reads = { "session.resolvers.bag.tick" }, calls = { "recipes.craftGraph" },
    fn = function(page, _, state, ctx)
        if page.lines then return page.lines end   -- exception(optional): only a queued recipe's are measured already
        local counts, lines = HDG.BagObserver:GetCounts(), HDG.PowerCrafter:Reagents(Selectors:Call("recipes.craftGraph", state, ctx), page.itemID, page.n)
        for _, line in ipairs(lines) do line.have = counts[line.itemID] or 0 end   -- exception(boundary): sparse bag map
        return lines
    end,
})
_ofPage("short", 0, {
    calls = { "recipes.page.lines" },
    fn = function(_, _, state, ctx) return #W.ShortOf(Selectors:Call("recipes.page.lines", state, ctx)) end,
})
_ofPage("shortText", "", {
    reads = { "account.config.locale", "account.config.scheme" }, calls = { "recipes.page.short" },
    fn = function(_, _, state, ctx)
        local short = Selectors:Call("recipes.page.short", state, ctx)
        return short == 0 and W.Ok(_text("REC_HAVE_ALL")) or W.Low(W.Many("REC_SHORT", short))
    end,
})

-- ----- How many -----

_ofPage("countText", "1", { fn = function(page) return tostring(page.n) end })
_ofPage("countLabel", "", {
    reads = { "account.config.locale" },
    fn = function(page) return _text(page.isQueued and "REC_IN_THE_QUEUE" or "REC_TO_MAKE") end,
})
_ofPage("queuedText", "", {
    reads = { "account.config.locale" }, calls = { "recipes.queuedQtyMap" },
    fn = function(page, _, state, ctx)
        local queued = Selectors:Call("recipes.queuedQtyMap", state, ctx)[page.itemID]   -- exception(nullable): not queued
        return queued and not page.isQueued and _text("REC_N_IN_QUEUE"):format(queued) or ""
    end,
})
Selectors:Register("recipes.page.isQueuedToo", {
    calls = { "recipes.page.queuedText" }, fn = function(state, ctx) return Selectors:Call("recipes.page.queuedText", state, ctx) ~= "" end,
})

-- ----- The list -----
-- reagent = { kind, key, itemID, icon, name, have, need, depth, path?, isOpen }: `path` on a
--           crafted part, which opens to what it is made of
-- kept    = { kind, key, text }: why a stack on hand doesn't count here

-- x: { graph, counts, open }
local function _reagentRow(line, path, depth, isPart, x)
    return { kind = "reagent", key = path, itemID = line.itemID, icon = HDG.ItemNameResolver:ResolveIcon(line.itemID),
             name = W.NameOf(line.itemID, line.name), have = line.have, need = line.need, depth = depth,
             path = isPart and path or nil, isOpen = isPart and x.open[path] == true }
end
-- `above`: the parts this one is inside, so that a pair made of each other can't go round.
local function _addReagent(out, line, above, depth, x)
    local path = above == "" and tostring(line.itemID) or above .. "/" .. line.itemID
    local isInside = ("/" .. above .. "/"):find("/" .. line.itemID .. "/", 1, true) ~= nil
    local parts = not isInside and HDG.PowerCrafter:PartReagents(x.graph, line.itemID, math.max(1, line.need - line.have)) or nil
    out[#out + 1] = _reagentRow(line, path, depth, parts ~= nil, x)
    if not (parts and x.open[path]) then return end
    for _, part in ipairs(parts) do
        part.have = x.counts[part.itemID] or 0   -- exception(boundary): sparse bag map
        _addReagent(out, part, path, depth + 1, x)
    end
end

-- "16 kept for Gilnean Lamp": what is on hand and goes to the crafts before this one.
local function _keptText(line, itemID, plan, x, byItem)
    local kept, first, users = (x.counts[line.itemID] or 0) - line.have, nil, 0   -- exception(boundary): sparse bag map
    if line.have >= line.need or kept <= 0 then return nil end
    for _, entry in ipairs(plan) do
        if entry.recipeID == itemID then break end
        for _, theirs in ipairs(entry.lines) do
            if theirs.itemID == line.itemID then first, users = first or entry, users + 1 end   -- exception(false-positive): the first of them, not a default
        end
    end
    if users == 1 then return _text("REC_KEPT_FOR"):format(kept, byItem[first.recipeID].name) end
    return _text("REC_KEPT_ABOVE"):format(kept, users)
end

_ofPage("rows", {}, {
    memoized = true,
    reads = { UI_PATH .. ".openParts", "account.config.locale", "session.resolvers.bag.tick", "session.itemNames.names", "session.resolvers.staticData.tick" },
    calls = { "recipes.page.lines", "recipes.craftGraph", "recipes.plan" },
    fn = function(page, _, state, ctx)
        local x = { graph = Selectors:Call("recipes.craftGraph", state, ctx), counts = HDG.BagObserver:GetCounts(),
                    open = state.session.ui.recipes.openParts }
        local plan, byItem, out = Selectors:Call("recipes.plan", state, ctx), Selectors:Call("recipes.byItem", state, ctx), {}
        for _, line in ipairs(Selectors:Call("recipes.page.lines", state, ctx)) do
            _addReagent(out, line, "", 0, x)
            local kept = page.isQueued and _keptText(line, page.itemID, plan, x, byItem)
            if kept then out[#out + 1] = { kind = "kept", key = "kept:" .. line.itemID, text = kept } end
        end
        return out
    end,
})

-- ----- What to do about it -----

_ofPage("toBuy", {}, {
    memoized = true, calls = { "recipes.page.lines" },
    fn = function(_, _, state, ctx) return W.ToBuy(Selectors:Call("recipes.page.lines", state, ctx)) end,
})
Selectors:Register("recipes.page.canBuy", {
    calls = { "recipes.page.toBuy" }, fn = function(state, ctx) return #Selectors:Call("recipes.page.toBuy", state, ctx) > 0 end,
})
_ofPage("costText", "", {
    reads = { "account.config.locale", "account.prices", "session.resolvers.prices.tick" }, calls = { "recipes.page.lines" },
    fn = function(_, _, state, ctx) return W.Cost(Selectors:Call("recipes.page.lines", state, ctx), "") end,
})
_ofPage("canAdd", false, { fn = function(page) return not page.isQueued end })
_ofPage("addText", "", {
    reads = { "account.config.locale" },
    fn = function(page) return page.n > 1 and _text("REC_ADD_N"):format(page.n) or _text("REC_ADD") end,
})
-- With everything on hand it can be made without queueing it.
_ofPage("canCraft", false, {
    calls = { "recipes.knowledge", "recipes.page.short", "recipes.page.lines" },
    fn = function(page, m, state, ctx)
        return not page.isQueued and Selectors:Call("recipes.knowledge", state, ctx).mine[m.itemID] == true
            and Selectors:Call("recipes.page.short", state, ctx) == 0 and #Selectors:Call("recipes.page.lines", state, ctx) > 0
    end,
})
_ofPage("act", nil, {
    reads = { "session.craftRun.profession" },
    fn = function(_, m, state) return state.session.craftRun.profession == m.profession and "craft" or "open" end,
})
_ofPage("craftText", "", {
    reads = { "account.config.locale" }, calls = { "recipes.page.act" },
    fn = function(page, m, state, ctx)
        if Selectors:Call("recipes.page.act", state, ctx) == "open" then return _text("REC_OPEN_BENCH"):format(m.profession) end
        return _text("REC_CRAFT_N"):format(page.n)
    end,
})
_ofPage("hasActs", false, {
    calls = { "recipes.page.canBuy" }, fn = function(page, _, state, ctx) return not page.isQueued or Selectors:Call("recipes.page.canBuy", state, ctx) end,
})

-- ===== Sizes ==================================================================

local function _barHeight(state, ctx)
    local S = C.DECOR_STAGE
    return Selectors:Call("recipes.menusOpen", state, ctx) and S.BAR_ROW + S.BAR_PAD or 0
end

-- The craft: its name, then what it waits for, a line or more.
local function _craftHeight(state, ctx)
    if Selectors:Call("recipes.showEverything", state, ctx) then return P.FOOT_CRAFT end
    local height = P.FOOT_HEAD + (Selectors:Call("recipes.foot.isRunning", state, ctx) and P.FOOT_LINE or 0)
    for line in Selectors:Call("recipes.foot.text", state, ctx):gmatch("[^\n]+") do
        height = height + HDG.TextMeasure:Lines("body", P.FOOT_TEXT, line) * P.FOOT_LINE
    end
    return math.max(P.FOOT_ONE, height)
end
local function _trayHeight(state, ctx)
    if not Selectors:Call("recipes.showTiles", state, ctx) then return P.FOOT_HEAD end
    return P.FOOT_HEAD + P.TILE_GAP + math.floor(Selectors:Call("recipes.tileSize", state, ctx) * P.TILE_SHAPE)
end
Selectors:Register("recipes.footHeight", {
    reads = { "session.resolvers.fonts.tick" },
    calls = { "recipes.isViewMode_all", "recipes.hasQueue", "recipes.showTiles", "recipes.tileSize", "recipes.showEverything",
              "recipes.foot.isRunning", "recipes.foot.text" },
    fn = function(state, ctx)
        if Selectors:Call("recipes.isViewMode_all", state, ctx) then return P.FOOT_PAD + _trayHeight(state, ctx) end
        return Selectors:Call("recipes.hasQueue", state, ctx) and P.FOOT_PAD + _craftHeight(state, ctx) or 0
    end,
})

HDG.CraftRows = {}
function HDG.CraftRows.PageHeight(row)
    if row.kind == "kept" then return P.KEPT end
    return row.depth > 0 and P.PART or P.REAGENT
end
-- As tall as its list, up to the box along the foot.
_ofPage("boxHeight", 0, {
    calls = { "recipes.menusOpen", "recipes.footHeight", "recipes.page.rows", "recipes.page.canBuy", "recipes.page.hasActs" },
    fn = function(_, _, state, ctx)
        local bar = _barHeight(state, ctx)
        local most = P.ROOM - P.BOX_TOP - Selectors:Call("recipes.footHeight", state, ctx) - P.BOX_GAP - (bar > 0 and bar + P.BAR_GAP or 0)
        local height = P.BOX_HEAD + P.BOX_PAD + (Selectors:Call("recipes.page.canBuy", state, ctx) and P.BOX_BUY or 0)
            + (Selectors:Call("recipes.page.hasActs", state, ctx) and P.BOX_ACTS or 0)
        for _, row in ipairs(Selectors:Call("recipes.page.rows", state, ctx)) do height = height + HDG.CraftRows.PageHeight(row) end
        return math.min(most, height)
    end,
})
Selectors:Register("recipes.gridRows", {
    calls = { "recipes.menusOpen", "recipes.page.boxHeight", "recipes.footHeight" },
    fn = function(state, ctx)
        return { _barHeight(state, ctx), P.BOX_TOP, Selectors:Call("recipes.page.boxHeight", state, ctx), "fill",
                 Selectors:Call("recipes.footHeight", state, ctx) }
    end,
})

-- The workshop: its profession's, with the decor on the floor; the queue's own is any.
Selectors:Register("recipes.scene", {
    memoized = true,
    reads = { "session.resolvers.catalog.tick" }, calls = { "recipes.page", "recipes.byItem", "recipes.footHeight" },
    fn = function(state, ctx)
        local page, foot = Selectors:Call("recipes.page", state, ctx), Selectors:Call("recipes.footHeight", state, ctx)
        if not page then return { workshop = "any", foot = foot } end   -- exception(nullable): everything in the queue
        local profession = Selectors:Call("recipes.byItem", state, ctx)[page.itemID].profession
        return { workshop = profession, color = C.CRAFT_LIGHT[profession], itemID = page.itemID, foot = foot,
                 board = { left = P.BOARD_LEFT, width = P.BOARD_WIDTH } }
    end,
})
