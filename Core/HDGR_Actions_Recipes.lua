-- HDG actions: Recipes: the craft queue and history, recipe data, the list and its materials.
-- Reducers only; the state they write is built in HDGR_Store.lua.

HDG = HDG or {}

local _toggleSetMember = HDG.StoreShared.ToggleSetMember
local _toggleBool      = HDG.StoreShared.ToggleBool
local CF = HDG.CraftFilters
local C  = HDG.Constants

-- The queue, and the one Clear queue can put back: a new recipe in an emptied queue drops it.
local QUEUE_PATHS = { "account.craft.queue", "session.ui.recipes.undoQueue" }

local function _queueRecipe(state, payload)
    state.session.ui.recipes.undoQueue = nil
    local q   = state.account.craft.queue
    local qty = payload.qty or 1   -- exception(boundary): slash-command dispatcher may omit qty for default-1 add
    -- Coalesce into an existing row with the same recipeID so repeated
    -- Add clicks accumulate qty instead of producing duplicate rows.
    -- Matches HDG's queue semantics + keeps the byRecipe materials view
    -- from showing the same recipe twice. Same recipeID = same craft;
    -- sessionKey is a tiebreaker for cross-reload disambiguation only.
    local merged = false
    for _, row in ipairs(q) do
        if row.recipeID == payload.recipeID then
            row.requested = (row.requested or 0) + qty  -- exception(false-positive): requested accumulator lazy-init
            row.remaining = (row.remaining or 0) + qty  -- exception(boundary): queue row from SVars may lack remaining
            merged = true
            break
        end
    end
    if not merged then
        q[#q + 1] = {
            recipeID   = payload.recipeID,
            itemID     = payload.itemID,
            requested  = qty,
            remaining  = qty,
            source     = payload.source,
            ts         = (_G.time and _G.time()) or 0,
            sessionKey = payload.sessionKey,   -- reviewer C8: cross-reload disambiguator
        }
    end
end

HDG.Actions:Register{ name = "CRAFT_QUEUE_ADD",
    persists = true, combatUnsafe = false,
    invalidates = QUEUE_PATHS,
    reduce = _queueRecipe }

-- One of each, in one step: a refresh per recipe would stall on a long selection.
-- A decor's recipe goes by the decor's own itemID.
HDG.Actions:Register{ name = "CRAFT_QUEUE_ADD_ALL",
    persists = true, combatUnsafe = false,
    invalidates = QUEUE_PATHS,
    reduce = function(state, payload)
        for _, itemID in ipairs(payload.itemIDs) do
            _queueRecipe(state, { recipeID = itemID, itemID = itemID })
        end
    end }

HDG.Actions:Register{ name = "CRAFT_QUEUE_REMOVE",
    persists = true, combatUnsafe = false,
            invalidates = { "account.craft.queue" },
    reduce = function(state, payload)
        local q = state.account.craft.queue
        if payload.position and q[payload.position] then
            table.remove(q, payload.position)
        end
    end }

HDG.Actions:Register{ name = "CRAFT_QUEUE_CLEAR",
    persists = true, combatUnsafe = false,
    invalidates = QUEUE_PATHS,
    reduce = function(state)
        state.session.ui.recipes.undoQueue = state.account.craft.queue
        state.account.craft.queue = {}
    end }

HDG.Actions:Register{ name = "CRAFT_QUEUE_UNDO_CLEAR",
    persists = true, combatUnsafe = false,
    invalidates = QUEUE_PATHS,
    reduce = function(state)
        local r = state.session.ui.recipes
        state.account.craft.queue, r.undoQueue = r.undoQueue, nil
    end }

HDG.Actions:Register{ name = "CRAFT_QUEUE_SET_COUNT",
    persists = true, combatUnsafe = false,
    invalidates = { "account.craft.queue" },
    reduce = function(state, payload)
        for _, row in ipairs(state.account.craft.queue) do
            if row.recipeID == payload.recipeID then
                row.requested, row.remaining = payload.count, payload.count
                return
            end
        end
    end }

HDG.Actions:Register{ name = "CRAFT_QUEUE_DECREMENT",
    persists = true, combatUnsafe = false,
            invalidates = { "account.craft.queue" },
    reduce = function(state, payload)
        -- Match by (position, recipeID) -- reviewer C2/C4: position alone
        -- isn't unique across a queue mutation, recipeID alone isn't unique
        -- because the same item can come from multiple recipes.
        -- List-side steppers dispatch WITHOUT a position -- fall back to the first matching row.
        local q = state.account.craft.queue
        local pos = payload.position
        if not pos then
            for i, r in ipairs(q) do
                if r.recipeID == payload.recipeID then pos = i; break end
            end
        end
        local row = pos and q[pos]
        if row and row.recipeID == payload.recipeID then
            row.remaining = (row.remaining or 0) - (payload.qty or 1)  -- exception(boundary): queue row from SVars may lack remaining
            if row.remaining <= 0 then
                table.remove(q, pos)
            end
        end
    end }

HDG.Actions:Register{ name = "CRAFT_HISTORY_PUSH",
    persists = true, combatUnsafe = false,
            invalidates = { "account.craft.history.entries", "account.craft.history.nextID",
                            "session.styles.changeSeq" },
    reduce = function(state, payload)
        -- Reviewer C2: `completed` flag defends against phantom history
        -- entries when the matching DECREMENT was a no-op (post-removal
        -- events 5..N of a multi-craft batch).
        -- Field names: eventType + timestamp (HouseAggregator contract).
        if payload.completed or payload.eventType == "learned" then
            local hist = state.account.craft.history
            hist.nextID = hist.nextID + 1
            hist.entries[#hist.entries + 1] = {
                id        = hist.nextID,
                eventType = payload.eventType,
                recipeID  = payload.recipeID,
                itemID    = payload.itemID,
                qty       = payload.qty,
                timestamp = payload.timestamp or (_G.time and _G.time()) or 0,
            }
            local cap = HDG.Constants.CRAFT_HISTORY_CAP
            while #hist.entries > cap do
                table.remove(hist.entries, 1)
            end
            -- A learned decor changes the "Recently Learned" collection -> bump the
            -- styles changeSeq so its resolver + every changeSeq-bound selector (Styles
            -- tab + companion grid) refresh. Completed crafts don't affect it.
            if payload.eventType == "learned" then
                state.session.styles.changeSeq =
                    (state.session.styles.changeSeq or 0) + 1
            end
        end

    -- ===== Per-character roster (alts) ============================
    end }

HDG.Actions:Register{ name = "RECIPE_DATA_CAPTURED",
    persists = true, combatUnsafe = false,
    invalidates = function(action)
        local paths = { "account.recipeCapture" }
        if action.payload and action.payload.subRecipes then
            paths[#paths + 1] = "account.subRecipeCapture"
        end
        if action.payload and action.payload.reagentVariants then
            paths[#paths + 1] = "account.reagentVariants"
        end
        return paths
    end,
    reduce = function(state, payload)
        -- Merge a scanned profession's decor recipes into the account-wide override store
        -- (unions across alts + guild scans). Capture-wins per itemID -- reagents are the
        -- live game's truth. Whole-record replace; no field-level merge needed.
        local store = state.account.recipeCapture
        for itemID, rec in pairs(payload.recipes) do
            store[itemID] = rec
        end
        -- Sub-recipe closure records (optional): PowerCrafter's captured craft graph.
        if payload.subRecipes then
            local subStore = state.account.subRecipeCapture
            for itemID, rec in pairs(payload.subRecipes) do
                subStore[itemID] = rec
            end
        end
        -- Reagent quality groups (optional): any tier satisfies a slot.
        if payload.reagentVariants then
            local vStore = state.account.reagentVariants
            for id, sibs in pairs(payload.reagentVariants) do
                vStore[id] = sibs
            end
        end
    end }

HDG.Actions:Register{ name = "RECIPE_HARVEST_PROGRESS",
    persists = false, combatUnsafe = false,
    invalidates = function() return { "session.recipeHarvest" } end,
    reduce = function(state, payload)
        -- Guild-harvest choreography state (ProfessionScanner:StartGuildHarvest).
        -- phase machine: idle -> headers -> profession(xN) -> complete|error|cancelled.
        local h = state.session.recipeHarvest
        h.phase  = payload.phase
        h.active = payload.phase == "headers" or payload.phase == "profession"
        h.done   = payload.done or 0    -- exception(optional): only "profession"/"complete" phases carry done/total/name
        h.total  = payload.total or 0   -- exception(optional): phase-dependent payload
        h.name   = payload.name or ""   -- exception(optional): phase-dependent payload
    end }

-- ===== The list and its filters ==============================================

HDG.Actions:Register{ name = "RECIPES_TOGGLE_FILTER",
    persists = true, combatUnsafe = false,
    invalidates = function(action) return { CF.PathOf((CF.Split(action.payload.tick))) } end,
    reduce = function(state, payload) CF.Toggle(state, payload.tick) end }

HDG.Actions:Register{ name = "RECIPES_TOGGLE_CAN_CRAFT",
    persists = false, combatUnsafe = false,
    invalidates = { "session.ui.recipes.canCraft" },
    reduce = function(state) _toggleBool(state.session.ui.recipes, "canCraft") end }

local ALL_FILTER_PATHS = { CF.PATHS.prof, CF.PATHS.exp, "session.ui.recipes.ticks",
                           "session.ui.recipes.canCraft", "session.ui.recipes.searchQuery" }
local function _clearFilters(state)
    local r = state.session.ui.recipes
    CF.Clear(state)
    r.canCraft, r.searchQuery = false, ""
end

HDG.Actions:Register{ name = "RECIPES_CLEAR_FILTERS",
    persists = true, combatUnsafe = false,
    invalidates = function(action)
        return action.payload.menu and { CF.PathOf(action.payload.menu) } or ALL_FILTER_PATHS
    end,
    reduce = function(state, payload)
        if payload.menu then return CF.Clear(state, payload.menu) end
        _clearFilters(state)
    end }

HDG.Actions:Register{ name = "RECIPES_TOGGLE_GROUP",
    persists = false, combatUnsafe = false, retainsScroll = true,   -- a fold is clicked mid-list
    invalidates = { "session.ui.recipes.collapsed" },
    reduce = function(state, payload)
        _toggleSetMember(state.session.ui.recipes.collapsed, payload.key)
    end }

-- ===== The page ===============================================================

-- A page opened afresh makes one, with its crafted parts shut.
local PAGE_PATHS = { "session.ui.recipes.selectedRecipeID", "session.ui.recipes.makeCount", "session.ui.recipes.openParts" }
local function _openPage(state, recipeID)
    local r = state.session.ui.recipes
    r.selectedRecipeID, r.makeCount, r.openParts = recipeID, 1, {}
end

local PAGE_UNFOLD_PATHS = { "session.ui.recipes.collapsed", unpack(PAGE_PATHS) }
HDG.Actions:Register{ name = "RECIPES_SELECT_RECIPE",
    persists = false, combatUnsafe = false,
    -- The folds only when it opens one: a click on a row must leave its list's scroll alone.
    invalidates = function(action) return action.payload.unfold and PAGE_UNFOLD_PATHS or PAGE_PATHS end,
    reduce = function(state, payload)
        if payload.unfold then state.session.ui.recipes.collapsed[payload.unfold] = nil end
        _openPage(state, payload.recipeID)
    end }

-- A recipe opened from another window or from the queue's pictures: every recipe is listed when
-- the filters hide this one, and its page shows.
HDG.Actions:Register{ name = "RECIPES_SHOW_RECIPE",
    persists = true, combatUnsafe = false,
    invalidates = { "session.ui.recipes", CF.PATHS.prof, CF.PATHS.exp },
    reduce = function(state, payload)
        if payload.isHidden then _clearFilters(state) end
        local r = state.session.ui.recipes
        r.viewMode, r.collapsed = "all", {}
        _openPage(state, payload.recipeID)
    end }

HDG.Actions:Register{ name = "RECIPES_PICK_QUEUED",
    persists = false, combatUnsafe = false,
    invalidates = { "session.ui.recipes.queuePickID", "session.ui.recipes.openParts" },
    reduce = function(state, payload)
        local r = state.session.ui.recipes
        r.queuePickID, r.openParts = payload.recipeID, {}
    end }

HDG.Actions:Register{ name = "RECIPES_SET_MAKE_COUNT",
    persists = false, combatUnsafe = false,
    invalidates = { "session.ui.recipes.makeCount" },
    reduce = function(state, payload)
        state.session.ui.recipes.makeCount = math.max(1, math.min(C.CRAFT_MAX, payload.count))
    end }

HDG.Actions:Register{ name = "RECIPES_TOGGLE_PART",
    persists = false, combatUnsafe = false, retainsScroll = true,
    invalidates = { "session.ui.recipes.openParts" },
    reduce = function(state, payload) _toggleSetMember(state.session.ui.recipes.openParts, payload.path) end }

HDG.Actions:Register{ name = "RECIPES_TOGGLE_BY_RECIPE",
    persists = false, combatUnsafe = false,
    invalidates = { "session.ui.recipes.byRecipe" },
    reduce = function(state) _toggleBool(state.session.ui.recipes, "byRecipe") end }

HDG.Actions:Register{ name = "RECIPES_TOGGLE_BROKEN_DOWN",
    persists = false, combatUnsafe = false,
    invalidates = { "session.ui.recipes.brokenDown" },
    reduce = function(state) _toggleBool(state.session.ui.recipes, "brokenDown") end }

HDG.Actions:Register{ name = "RECIPES_TOGGLE_QUEUE_BOX",
    persists = true, combatUnsafe = false,
    invalidates = { "account.ui.recipes.queueFolded" },
    reduce = function(state) _toggleBool(state.account.ui.recipes, "queueFolded") end }

-- ===== At the bench (Modules/HDGR_CraftRunner) ===============================

HDG.Actions:Register{ name = "CRAFT_BENCH_SET",
    persists = false, combatUnsafe = false,
    invalidates = { "session.craftRun.profession" },
    reduce = function(state, payload) state.session.craftRun.profession = payload.profession end }

HDG.Actions:Register{ name = "CRAFT_RUN_SET",
    persists = false, combatUnsafe = false,
    invalidates = { "session.craftRun.recipeID", "session.craftRun.done", "session.craftRun.total" },
    reduce = function(state, payload)
        local run = state.session.craftRun
        run.recipeID, run.done, run.total = payload.recipeID, payload.done, payload.total
    end }

-- ===== The Warehouse's list of materials =====================================

local WF = HDG.WarehouseFilters
local WAREHOUSE = "session.ui.warehouse."

-- Which half shows, whose lumber, whose page.
HDG.Actions:Register{ name = "WAREHOUSE_SET",
    persists = false, combatUnsafe = false, retainsScroll = true,
    invalidates = function(action) return { WAREHOUSE .. action.payload.key } end,
    reduce = function(state, payload) state.session.ui.warehouse[payload.key] = payload.value end }

HDG.Actions:Register{ name = "WAREHOUSE_TOGGLE",
    persists = false, combatUnsafe = false,
    invalidates = function(action) return { WAREHOUSE .. action.payload.key } end,
    reduce = function(state, payload) _toggleBool(state.session.ui.warehouse, payload.key) end }

HDG.Actions:Register{ name = "WAREHOUSE_TOGGLE_FILTER",
    persists = false, combatUnsafe = false,
    invalidates = { WAREHOUSE .. "ticks" },
    reduce = function(state, payload) WF.Toggle(state, payload.tick) end }

HDG.Actions:Register{ name = "WAREHOUSE_TOGGLE_SECTION",
    persists = false, combatUnsafe = false, retainsScroll = true,
    invalidates = { WAREHOUSE .. "collapsed" },
    reduce = function(state, payload) _toggleBool(state.session.ui.warehouse.collapsed, payload.source) end }

HDG.Actions:Register{ name = "WAREHOUSE_SET_SEARCH",
    persists = false, combatUnsafe = false, noisy = true,
    invalidates = { WAREHOUSE .. "search" },
    reduce = function(state, payload) state.session.ui.warehouse.search = payload.query end }

HDG.Actions:Register{ name = "WAREHOUSE_CLEAR_FILTERS",
    persists = false, combatUnsafe = false,
    invalidates = { WAREHOUSE .. "ticks", WAREHOUSE .. "search", WAREHOUSE .. "onHand", WAREHOUSE .. "queueNeeds" },
    reduce = function(state)
        local ui = state.session.ui.warehouse
        ui.ticks, ui.search, ui.onHand, ui.queueNeeds = {}, "", false, false
    end }
