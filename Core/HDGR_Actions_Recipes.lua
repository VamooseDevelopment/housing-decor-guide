-- HDG actions: Recipes: the craft queue and history, recipe data, the list and its materials.
-- Reducers only; the state they write is built in HDGR_Store.lua.

HDG = HDG or {}

local _toggleSetMember = HDG.StoreShared.ToggleSetMember
local _acqToggleFilter = HDG.StoreShared.ToggleFilter

local function _queueRecipe(state, payload)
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
    invalidates = { "account.craft.queue" },
    reduce = _queueRecipe }

-- One of each, in one step: a refresh per recipe would stall on a long selection.
-- A decor's recipe goes by the decor's own itemID.
HDG.Actions:Register{ name = "CRAFT_QUEUE_ADD_ALL",
    persists = true, combatUnsafe = false,
    invalidates = { "account.craft.queue" },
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
            invalidates = { "account.craft.queue" },
    reduce = function(state, payload)
        state.account.craft.queue = {}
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

HDG.Actions:Register{ name = "RECIPES_SET_SEARCH",
    persists = false, combatUnsafe = false, noisy = true,
    invalidates = { "session.ui.recipes.searchQuery" },
    reduce = function(state, payload)
        state.session.ui.recipes.searchQuery = payload.query
    end }

HDG.Actions:Register{ name = "RECIPES_SET_MATERIALS_DEPTH",
    persists = false, combatUnsafe = false, 
    invalidates = { "session.ui.recipes.materialsDepth" },
    reduce = function(state, payload)
        state.session.ui.recipes.materialsDepth = payload.value
    end }

HDG.Actions:Register{ name = "RECIPES_TOGGLE_MATERIALS_GROUPING",
    persists = false, combatUnsafe = false, 
    invalidates = { "session.ui.recipes.materialsGrouping" },
    reduce = function(state, payload)
        local r = state.session.ui.recipes
        r.materialsGrouping = (r.materialsGrouping == "byRecipe") and "totals" or "byRecipe"
    end }

HDG.Actions:Register{ name = "RECIPES_SELECT_RECIPE",
    persists = false, combatUnsafe = false, 
    invalidates = { "session.ui.recipes.selectedRecipeID", "session.ui.recipes.queueSelectedRecipeID",
                    "session.ui.recipes.materialsRecipeID" },
    reduce = function(state, payload)
        state.session.ui.recipes.selectedRecipeID = payload.recipeID
        -- Picking a recipe from the list resets queue scoping: the queue row
        -- deselects + Materials returns to the full-queue aggregate. (Last
        -- selection wins; recipe-list and queue selections are mutually exclusive.)
        state.session.ui.recipes.queueSelectedRecipeID = nil
        state.session.ui.recipes.materialsRecipeID = nil
    end }

-- A recipe opened from another window: the list click's selection and focus, and
-- the materials list goes to this recipe alone even when the queue has rows (the
-- player came to see what IT needs). selectedRecipeID is named in invalidates so
-- the list reveals the row, a re-open of the same recipe included.
HDG.Actions:Register{ name = "RECIPES_SHOW_RECIPE",
    persists = false, combatUnsafe = false,
    invalidates = { "session.ui.recipes.selectedRecipeID", "session.ui.recipes.queueSelectedRecipeID",
                    "session.ui.recipes.materialsRecipeID", "session.ui.recipes.focusedItemID" },
    reduce = function(state, payload)
        local r = state.session.ui.recipes
        r.selectedRecipeID      = payload.recipeID
        r.focusedItemID         = payload.recipeID   -- recipeID == the crafted item's id
        r.materialsRecipeID     = payload.recipeID
        r.queueSelectedRecipeID = nil
    end }

HDG.Actions:Register{ name = "RECIPES_TOGGLE_QUEUE_SELECTION",
    persists = false, combatUnsafe = false, 
    invalidates = { "session.ui.recipes.queueSelectedRecipeID", "session.ui.recipes.materialsRecipeID" },
    reduce = function(state, payload)
        -- Toggle: click-on-selected clears (so mats list returns to the
        -- full-queue aggregate); click-on-other sets to that recipeID.
        -- A queue click takes the materials list back from an opened recipe.
        state.session.ui.recipes.materialsRecipeID = nil
        local cur = state.session.ui.recipes.queueSelectedRecipeID
        if cur == payload.recipeID then
            state.session.ui.recipes.queueSelectedRecipeID = nil
        else
            state.session.ui.recipes.queueSelectedRecipeID = payload.recipeID
        end
    end }

HDG.Actions:Register{ name = "RECIPES_TOGGLE_PROFESSION",
    persists = true,  combatUnsafe = false,
            invalidates = { "account.ui.recipes.professionFilterByChar" },
    reduce = function(state, payload)
        -- Per-character multi-select set toggle (persisted in account.ui, keyed by
        -- charKey). payload.profession == "all" stores an empty set (-> show every
        -- profession); == "mine" presets to THIS character's scanned professions;
        -- otherwise flip that profession's membership.
        local charKey = state.session.identity.charKey
        local byChar  = state.account.ui.recipes.professionFilterByChar
        local char    = state.account.characters[charKey]  -- exception(nullable): char record may not exist yet
        local set     = byChar[charKey]
        if not set then
            -- First explicit choice for this char. Materialize the pristine default
            -- (this char's professions) so a single-profession toggle builds on what
            -- was actually shown -- UNLESS the click is "all" (which wants empty).
            set = {}
            if payload.profession ~= "all" and char then
                for profName in pairs(HDG.Profession.NamesOf(char)) do set[profName] = true end
            end
            byChar[charKey] = set
        end
        if payload.profession == "all" then
            wipe(set)
        elseif payload.profession == "mine" then
            wipe(set)
            if char then
                for profName in pairs(HDG.Profession.NamesOf(char)) do set[profName] = true end
            end
        else
            _toggleSetMember(set, payload.profession)
        end
    end }

HDG.Actions:Register{ name = "RECIPES_TOGGLE_EXPANSION",
    persists = true,  combatUnsafe = false,
            invalidates = { "account.ui.recipes.expansionFilter" },
    reduce = function(state, payload)
        -- Multi-select set toggle (persisted in account.ui). payload.expansion
        -- == "all" clears the set (master "All Expansions" toggle -> show every
        -- expansion); otherwise flip that expansion's membership. Empty = all.
        _acqToggleFilter(state.account.ui.recipes.expansionFilter, payload.expansion)
    end }

HDG.Actions:Register{ name = "RECIPES_SET_LIST_FILTER",
    persists = false, combatUnsafe = false, 
    invalidates = { "session.ui.recipes.listFilter" },
    reduce = function(state, payload)
        state.session.ui.recipes.listFilter = payload.filter
    end }

HDG.Actions:Register{ name = "RECIPES_SELECT_MATERIAL",
    persists = false, combatUnsafe = false, 
    invalidates = { "session.ui.warehouse.selectedMaterialID" },
    reduce = function(state, payload)
        state.session.ui.warehouse.selectedMaterialID = payload.itemID
    end }

HDG.Actions:Register{ name = "RECIPES_SET_WH_MAT_SEARCH",
    persists = false, combatUnsafe = false, noisy = true,
    invalidates = { "session.ui.warehouse.matSearch" },
    reduce = function(state, payload)
        state.session.ui.warehouse.matSearch = payload.query

    -- ===== Cross-feature observer dispatches =====================
    end }
