-- HDG.PowerCrafter
-- ============================================================================
-- Pure-function DAG resolver for the Recipes tab.
--
-- The "PowerCrafter" name follows the VPC heritage -- it's the engine that
-- turns a queue snapshot into:
--   * a plan: the queued recipes in the order they come to the bench, each with its
--     materials and what is left of the stock when its turn comes (one stack is
--     counted once, however many recipes want it)
--   * the queue's whole demand, direct or broken down (crafted parts expand to what
--     they are made of; parts on hand are used first, and the demand on a part is
--     added up, then divided by its outputQtyMin and rounded up once)
--
-- Architecture rules (locked in):
--   * Pure functions. Inputs: (graph, queue, counts, makers). No Store
--     reads, no Blizzard API. Selectors handle state-snapshotting -- this
--     module just transforms data. (ADR-013 explicit-parameter substitution.)
--   * `graph` is the craft graph: [outputItemID] = recipe record with
--     .slots / .categoryName / .recipeID -- the recipes.craftGraph selector's
--     merge of the shipped ProfessionsDB (fallback) with the runtime capture
--     (account.recipeCapture + account.subRecipeCapture; capture wins).
--     Passing it explicitly (Goblin:BuildProfitData pattern) keeps this
--     module pure AND capture-reactive; the seed-DB read moved to the
--     selector. A graph producer is NECESSARY for a reagent to count as a
--     crafted intermediate but not sufficient: ReagentsDB must not classify
--     the output as a raw material (Gathering / Vendor / Drop / ...). Alchemy
--     transmutes, disenchants and shatters all "produce" raw items from other
--     raw items -- the four Midnight motes form a transmute ring, each 10x the
--     previous -- and walking through them multiplied by 10 per hop until the
--     cycle guard tripped (160k Mote of Light for 36 crafts; KevinW,
--     CurseForge 2026-09-07). See _intermediateRecipe. A reagent ReagentsDB
--     does not know still expands, so a freshly captured intermediate never
--     waits for a data regen.
--   * `counts` is what is on hand, { [itemID] = qty } (sparse).
--   * `makers` says who can craft a queued recipe: { [recipeID] = { rank, name } },
--     rank 1 this character, 2 another character (`name`), 3 nobody.
--
-- Output schemas:
--   A LINE is { itemID, name, need, have }: `name` the seed's, `have` what is left of the
--   stock for it (more than `need` when there is plenty).
--   Reagents(graph, recipeID, n)        -> lines without `have`, in the recipe's order
--   Demand(graph, queue)                -> { [itemID] = qty }, the recipes' own materials
--   CalculateRawMaterials(graph, queue, counts) -> { [itemID] = qty }, broken down
--   Plan(graph, queue, counts, makers, isBrokenDown) -> entries in bench order:
--     { recipeID, itemID, n, maker, turn = "ready"|"waiting"|"alt"|"none", lines,
--       can = how many of the n the stock reaches }

HDG = HDG or {}
HDG.PowerCrafter = HDG.PowerCrafter or {}
local PC = HDG.PowerCrafter

PC.MAX_DEPTH = 6   -- raw walk depth cap (safety net for deep chains; the seed's deepest is 5)

-- Required slots: type=="basic" with itemID+qty (modifying/finishing/automatic are optional embellishments).
local function basicSlots(recipe)
    local out = {}
    HDG.StaticData.Professions:VisitBasicSlots(recipe, function(slot)
        if slot.itemID and slot.qty then out[#out + 1] = slot end
    end)
    return out
end

-- ===== What a recipe takes ==================================================

-- Adds `qty` crafts of a recipe's basic slots to `into` ({ [itemID] = qty }).
local function _addRecipeDemand(graph, into, recipeID, qty)
    for _, slot in ipairs(basicSlots(graph[recipeID])) do
        into[slot.itemID] = (into[slot.itemID] or 0) + slot.qty * qty
    end
end

-- One line per material, in the recipe's order (two slots of one item are one line).
function PC:Reagents(graph, recipeID, n)
    local out, at = {}, {}
    for _, slot in ipairs(basicSlots(graph[recipeID])) do
        local line = at[slot.itemID]
        if not line then
            line = { itemID = slot.itemID, name = slot.name, need = 0 }
            at[slot.itemID], out[#out + 1] = line, line
        end
        line.need = line.need + slot.qty * n
    end
    return out
end

-- The queue's rows still to craft: visit(row, how many).
local function _eachQueued(queue, visit)
    for _, row in ipairs(queue) do
        local n = row.remaining or 0  -- exception(boundary): queue row from SVars may lack remaining
        if row.recipeID and n > 0 then visit(row, n) end
    end
end

function PC:Demand(graph, queue)
    local demand = {}
    _eachQueued(queue, function(row, n) _addRecipeDemand(graph, demand, row.recipeID, n) end)
    return demand
end

-- Milling/prospecting convert raw mats in BULK with RNG output -- there's no fixed
-- yield to divide by, and the products (pigments / gems) are AH-buyable. The raw DAG
-- STOPS at them: expanding to herbs/ore over-counts wildly (one decor needing 145
-- pigment would otherwise demand ~2900 Yseralline Seeds).
local RNG_BULK_CATEGORY = { ["Mass Milling"] = true, ["Mass Prospecting"] = true }

-- The producing recipe of a reagent the walkers may craft-expand, or nil when the
-- reagent is a LEAF: no producer; an RNG bulk conversion (above); or a RAW material
-- that merely has a conversion recipe. ReagentsDB is that last test: anything it
-- classifies other than Crafted (Gathering, Vendor, Drop, Quest, Other) is obtained
-- raw, and the transmute / disenchant / shatter that can also make it is not how
-- you source it. Walking those multiplied the Midnight mote ring by 10 per hop.
-- A reagent ReagentsDB does not know keeps expanding: a freshly captured
-- intermediate must not wait for a data regen to show its materials.
local function _intermediateRecipe(graph, itemID)
    local sub = graph[itemID]  -- exception(nullable): gathered/vendor reagents have no producer
    if not sub then return nil end
    if RNG_BULK_CATEGORY[sub.categoryName] then return nil end
    local source = HDG.StaticData.Reagents:Get(itemID)  -- exception(nullable): reagent outside ReagentsDB
    if source and not source:match("^Crafted") then return nil end
    return sub
end

-- What a crafted part is made of, for `qty` of it: lines, or nil for anything gathered,
-- bought or dropped.
function PC:PartReagents(graph, itemID, qty)
    local sub = _intermediateRecipe(graph, itemID)
    return sub and self:Reagents(graph, itemID, self:CraftsFor(sub, qty)), sub  -- exception(nullable): most materials are not crafted
end

-- Crafts needed to make `q` units of a producer's output. outputQtyMin is the
-- per-craft yield the seed carries for multi-output recipes (Imbued Silkweave
-- makes 10; bolts and bars make 2) and the scanner captures from the schematic.
local function _yieldOf(sub)
    return sub.outputQtyMin or 1  -- exception(optional): sparse -- only multi-output recipes carry it; absent = one per craft
end
function PC:CraftsFor(sub, q) return math.ceil(q / _yieldOf(sub)) end

-- ===== Raw walk: pooled demand, rounded once per intermediate ===============
-- Owner ruling 2026-10-31: an intermediate is crafted for ALL the demand on it --
-- every queue row and every branch that needs it -- and the crafts are rounded up
-- once. Rounding per branch over-counted multi-yield reagents: Blazing Ink and
-- Flourishing Ink each need one Draconic Vial, a craft makes 5, and Raw asked for
-- the materials of two crafts. Pooling needs an intermediate's demand complete
-- before it is crafted, so every consumer is settled before what it consumes.

-- Depth-first post-order: an intermediate is appended after everything it
-- consumes, so walking `order` backwards settles consumers first. Marking on
-- entry skips an edge back to an intermediate still being visited: that edge
-- closes a cycle, its demand arrives after its target is settled, and it stays
-- a leaf (the cycle guard).
local function _appendPostOrder(graph, itemID, mark, order)
    if mark[itemID] or not _intermediateRecipe(graph, itemID) then return end
    mark[itemID] = true
    for _, slot in ipairs(basicSlots(graph[itemID])) do
        _appendPostOrder(graph, slot.itemID, mark, order)
    end
    order[#order + 1] = itemID
end

local function _postOrder(graph, demand)
    local roots, mark, order = {}, {}, {}
    for itemID in pairs(demand) do roots[#roots + 1] = itemID end
    table.sort(roots)   -- where a cycle is cut must not depend on pairs() order
    for _, itemID in ipairs(roots) do _appendPostOrder(graph, itemID, mark, order) end
    return order
end

-- Craft what is short of one intermediate's pooled demand: the ones on hand are used
-- first and stay in `demand`, then what earlier crafts made over (`spare`, whose materials
-- are counted already), the crafts for the rest are rounded up once, and their reagents'
-- demand is raised. depth[x] is x's longest path from the queued recipe (its own reagents
-- are 1); past MAX_DEPTH an intermediate stays a leaf.
local function _settle(graph, itemID, demand, depth, stock, spare)
    local sub, need = graph[itemID], demand[itemID]
    local used = math.min(need, stock[itemID])
    demand[itemID] = used > 0 and used or nil
    local left = need - used - (spare[itemID] or 0)   -- exception(nullable): nothing made over yet
    local crafts = PC:CraftsFor(sub, math.max(0, left))
    spare[itemID] = crafts * _yieldOf(sub) - left
    if crafts == 0 then return end
    for _, line in ipairs(PC:Reagents(graph, itemID, crafts)) do
        local id = line.itemID
        demand[id] = (demand[id] or 0) + line.need
        depth[id] = math.max(depth[id] or 0, depth[itemID] + 1)  -- exception(nullable): first consumer to reach id
    end
end

-- Breaks `demand` ({ [itemID] = qty }) down in place and returns it. Whatever is not
-- crafted stays: raw materials, parts on hand, intermediates past the depth cap, and
-- demand that reaches an intermediate already settled (a cycle).
local function _expandDemand(graph, demand, stock, spare)
    local depth = {}
    for itemID in pairs(demand) do depth[itemID] = 1 end
    local order = _postOrder(graph, demand)
    for i = #order, 1, -1 do
        local itemID = order[i]
        if demand[itemID] and depth[itemID] <= PC.MAX_DEPTH then
            _settle(graph, itemID, demand, depth, stock, spare)
        end
    end
    return demand
end

-- What is on hand, as a pool that reads 0 for what is not and can be drawn down without
-- touching `counts`.
local function _stockOf(counts)
    return setmetatable({}, { __index = function(_, itemID) return counts[itemID] or 0 end })  -- exception(boundary): sparse bag map
end

-- CalculateRawMaterials: the whole queue broken down as ONE demand, so an
-- intermediate two rows share is crafted (and rounded) once.
function PC:CalculateRawMaterials(graph, queue, counts)
    return _expandDemand(graph, self:Demand(graph, queue), _stockOf(counts), {})
end

-- ===== The plan: who gets the stock, in which order =========================
-- Vamoose, 2026-12-29: a stack is counted once. What this character can make now takes its
-- share first, then what is closest to ready, then what other characters make, then what
-- nobody knows.

-- The share of `lines` the stock holds, 0 to 1.
function PC:Coverage(lines)
    local have, need = 0, 0
    for _, line in ipairs(lines) do
        have, need = have + math.min(line.have, line.need), need + line.need
    end
    return need > 0 and have / need or 0
end

local function _measure(lines, stock)
    for _, line in ipairs(lines) do line.have = stock[line.itemID] end
    return lines
end

local function _isCovered(lines)
    for _, line in ipairs(lines) do
        if line.have < line.need then return false end
    end
    return #lines > 0   -- a recipe with no materials on file is not ready
end

local function _byTurn(a, b)
    if a.maker.rank ~= b.maker.rank then return a.maker.rank < b.maker.rank end
    if a.maker.name ~= b.maker.name then return a.maker.name < b.maker.name end
    if a.near ~= b.near then return a.near > b.near end
    return a.position < b.position
end

-- How many of the batch the lines reach.
local function _reach(entry)
    if entry.maker.rank ~= 1 or #entry.lines == 0 then return 0 end
    local can = entry.n
    for _, line in ipairs(entry.lines) do can = math.min(can, math.floor(line.have / (line.need / entry.n))) end
    return can
end

-- The recipe's materials broken down, as lines.
local function _brokenDown(graph, entry, stock, spare)
    local demand, lines = {}, {}
    _addRecipeDemand(graph, demand, entry.recipeID, entry.n)
    for itemID, need in pairs(_expandDemand(graph, demand, stock, spare)) do
        lines[#lines + 1] = { itemID = itemID, need = need }
    end
    table.sort(lines, function(a, b) return a.itemID < b.itemID end)
    return lines
end

local TURN = { "waiting", "alt", "none" }

-- `spare`: what the crafts so far made over, when the plan is broken down; nil when not.
local function _takeTurn(graph, entry, stock, spare, turn)
    _measure(entry.lines, stock)
    entry.turn, entry.can = turn or TURN[entry.maker.rank], _reach(entry)  -- exception(optional): only the ready pass names it
    if spare then entry.lines = _measure(_brokenDown(graph, entry, stock, spare), stock) end
    for _, line in ipairs(entry.lines) do stock[line.itemID] = math.max(0, line.have - line.need) end
end

function PC:Plan(graph, queue, counts, makers, isBrokenDown)
    local entries, stock, spare = {}, _stockOf(counts), isBrokenDown and {} or nil
    _eachQueued(queue, function(row, n)
        local lines = _measure(self:Reagents(graph, row.recipeID, n), stock)
        entries[#entries + 1] = { recipeID = row.recipeID, itemID = row.itemID, n = n, position = #entries,
                                  maker = makers[row.recipeID], lines = lines, near = self:Coverage(lines) }
    end)
    table.sort(entries, _byTurn)
    local out, later = {}, {}
    for _, entry in ipairs(entries) do
        local isReady = entry.maker.rank == 1 and _isCovered(_measure(entry.lines, stock))
        table.insert(isReady and out or later, entry)
        if isReady then _takeTurn(graph, entry, stock, spare, "ready") end
    end
    for _, entry in ipairs(later) do
        _takeTurn(graph, entry, stock, spare)
        out[#out + 1] = entry
    end
    return out
end

-- ===== Module registration ===================================================
HDG.Modules:Declare({
    name = "PowerCrafter",
    dependencies = {},  -- pure stateless transform; no event subscriptions
})
