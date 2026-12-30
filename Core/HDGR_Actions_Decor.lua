-- HDG actions: the Decor tab: filters, selection, favorites, My Tags, notes, destroy progress.
-- Reducers only; the state they write is built in HDGR_Store.lua.

HDG = HDG or {}

local NewDecorFilters = HDG.StoreShared.NewDecorFilters

-- Accessor for session.ui.decor.filters from inside a reducer case. session.*
-- is rebuilt fresh from NewDefaultState every boot and never rehydrated from
-- SV (Store:LoadFromSavedVariables adopts only account.*), so decor.filters is
-- guaranteed seeded by NewDecorSessionUI -- strict read, no lazy-init guard
-- (ADR-005). Returns the table so the case can read-modify-write; mutation
-- stays reducer-owned (invoked from _RawDispatch only).
local function ensureDecorFilters(state)
    return state.session.ui.decor.filters
end

-- One tick of a filter menu on or off. The Type menu's rule (a ticked kind is all
-- of it, so a kind and the objects under it are never ticked together) lives in
-- DecorFilters.Toggle.
HDG.Actions:Register{ name = "DECOR_TOGGLE_FILTER",
    persists = false, combatUnsafe = false,
    invalidates = { "session.ui.decor.filters.ticks" },
    reduce = function(state, payload)
        HDG.DecorFilters.Toggle(ensureDecorFilters(state).ticks, payload.tick)
    end }

-- A menu's Clear row: every tick of that menu's groups.
HDG.Actions:Register{ name = "DECOR_CLEAR_FILTERS",
    persists = false, combatUnsafe = false,
    invalidates = { "session.ui.decor.filters.ticks" },
    reduce = function(state, payload)
        HDG.DecorFilters.ClearMenu(ensureDecorFilters(state).ticks, payload.menu)
    end }

-- Find similar: the selected piece's own words become the filters, the closest
-- fits first. Search and the Destroy list would hide them, so both go.
HDG.Actions:Register{ name = "DECOR_FIND_SIMILAR",
    persists = false, combatUnsafe = false,
    invalidates = {
                "session.ui.decor.filters",
                "session.ui.decor.searchQuery",
                "session.ui.decor.match",
                "session.ui.decor.pinnedSortCounts",
            },
    reduce = function(state, payload)
        local decor = state.session.ui.decor
        decor.filters = NewDecorFilters()
        -- Copied: state does not share a table with whoever dispatched.
        for tick in pairs(payload.ticks) do decor.filters.ticks[tick] = true end
        decor.searchQuery = ""
        decor.match = "best"
        decor.pinnedSortCounts = nil
    end }

HDG.Actions:Register{ name = "DECOR_TOGGLE_ONLY_STORED",
    persists = false, combatUnsafe = false, 
    invalidates = { "session.ui.decor.filters.onlyStored", "session.ui.decor.pinnedSortCounts" },
    reduce = function(state, payload)
        local f = ensureDecorFilters(state)
        f.onlyStored = not f.onlyStored
        state.session.ui.decor.pinnedSortCounts = nil   -- the list comes back freshly sorted
    end }

HDG.Actions:Register{ name = "DECOR_SET_SEARCH",
    persists = false, combatUnsafe = false, noisy = true,
    invalidates = { "session.ui.decor.searchQuery" },
    reduce = function(state, payload)
        state.session.ui.decor.searchQuery = tostring(payload.query)

    -- ===== Favorites (G2) ====================================================
    end }

-- A row of the Sort menu: the list's order, or how it answers the filters.
HDG.Actions:Register{ name = "DECOR_SET_LIST_ORDER",
    persists = false, combatUnsafe = false,
    invalidates = { "session.ui.decor.sort", "session.ui.decor.match" },
    reduce = function(state, payload)
        local part, value = strsplit(":", payload.order, 2)
        state.session.ui.decor[part] = value
    end }

-- The list as names or as pictures.
HDG.Actions:Register{ name = "DECOR_SET_LIST_MODE",
    persists = true, combatUnsafe = false,
    invalidates = { "account.ui.decor.listMode" },
    reduce = function(state, payload)
        state.account.ui.decor.listMode = payload.mode
    end }

-- "How to get it" folded to its title, or open.
HDG.Actions:Register{ name = "DECOR_TOGGLE_HOW",
    persists = true, combatUnsafe = false,
    invalidates = { "account.ui.decor.howFolded" },
    reduce = function(state)
        state.account.ui.decor.howFolded = not state.account.ui.decor.howFolded
    end }

-- ===== The pets' filters and stage ===========================================
-- The other half of the screen: its own ticks and order, the same search box.
HDG.Actions:Register{ name = "PETS_TOGGLE_FILTER",
    persists = false, combatUnsafe = false,
    invalidates = { "session.ui.decor.petTicks" },
    reduce = function(state, payload)
        HDG.PetFilters.Toggle(state.session.ui.decor.petTicks, payload.tick)
    end }

-- A kind the search offered: it becomes a tick, and the letters that found it go.
HDG.Actions:Register{ name = "PETS_ADD_KIND",
    persists = false, combatUnsafe = false,
    invalidates = { "session.ui.decor.petTicks", "session.ui.decor.searchQuery" },
    reduce = function(state, payload)
        local decor = state.session.ui.decor
        decor.petTicks[HDG.PetFilters.Tick("kind", payload.kind)] = true
        decor.searchQuery = ""
    end }

-- A menu's Clear row, or Clear all: every tick and the search.
HDG.Actions:Register{ name = "PETS_CLEAR_FILTERS",
    persists = false, combatUnsafe = false,
    invalidates = { "session.ui.decor.petTicks", "session.ui.decor.searchQuery" },
    reduce = function(state, payload)
        local decor = state.session.ui.decor
        if payload.menu then
            HDG.PetFilters.ClearGroup(decor.petTicks, payload.menu)
            return
        end
        decor.petTicks, decor.searchQuery = {}, ""
    end }

HDG.Actions:Register{ name = "PETS_SET_SORT",
    persists = false, combatUnsafe = false,
    invalidates = { "session.ui.decor.petSort" },
    reduce = function(state, payload) state.session.ui.decor.petSort = payload.sort end }

HDG.Actions:Register{ name = "PETS_SHOW_ON",
    persists = false, combatUnsafe = false,
    invalidates = { "session.ui.decor.petShownOn" },
    reduce = function(state, payload) state.session.ui.decor.petShownOn = payload.decorID end }

HDG.Actions:Register{ name = "PETS_TOGGLE_BESIDE_YOU",
    persists = false, combatUnsafe = false,
    invalidates = { "session.ui.decor.petBesideYou" },
    reduce = function(state)
        state.session.ui.decor.petBesideYou = not state.session.ui.decor.petBesideYou
    end }

-- ===== Decor selection =====================================================
-- One row (DECOR_SELECT) or several (DECOR_PICK). The picks outlast a filter
-- change, so a selection can be built from several filters in turn.
local DECOR_PICK_PATHS = {
    "session.ui.decor.picks", "session.ui.decor.pickAnchor",
    "session.ui.decor.selectedItemID", "session.ui.decor.selectedVariantKey",
}

HDG.Actions:Register{ name = "DECOR_SELECT",
    persists = false, combatUnsafe = false,
    invalidates = DECOR_PICK_PATHS,
    reduce = function(state, payload)
        local decor = state.session.ui.decor
        local key = payload.variantKey   -- exception(nullable): an empty payload clears the selection
        decor.picks = key and { { itemID = payload.itemID, variantKey = key } } or {}
        decor.pickAnchor, decor.selectedVariantKey, decor.selectedItemID = key, key, payload.itemID
    end }

-- `picks` with `rows` left out, then put back at the end when `add`: a row is
-- never in there twice.
local function _pickRows(picks, rows, add)
    local named, out = {}, {}
    for _, row in ipairs(rows) do named[row.variantKey] = true end
    for _, pick in ipairs(picks) do
        if not named[pick.variantKey] then out[#out + 1] = pick end
    end
    if not add then return out end
    for _, row in ipairs(rows) do
        out[#out + 1] = { itemID = row.itemID, variantKey = row.variantKey }
    end
    return out
end

local function _pickByKey(picks, key)
    for _, pick in ipairs(picks) do
        if pick.variantKey == key then return pick end
    end
end

HDG.Actions:Register{ name = "DECOR_PICK",
    persists = false, combatUnsafe = false,
    retainsScroll = true,   -- picked from the list or its card: neither may move under the mouse
    invalidates = DECOR_PICK_PATHS,
    reduce = function(state, payload)
        local decor = state.session.ui.decor
        local before = payload.op == "set" and {} or decor.picks
        decor.picks = _pickRows(before, payload.rows, payload.op ~= "remove")
        -- The preview keeps its piece while that piece is still picked.
        local shown = _pickByKey(decor.picks, payload.focus or decor.selectedVariantKey) or decor.picks[1] or {}
        decor.selectedItemID, decor.selectedVariantKey = shown.itemID, shown.variantKey
        if payload.anchor then decor.pickAnchor = payload.anchor end
    end }

HDG.Actions:Register{ name = "FAVORITES_SET",
    persists = true, combatUnsafe = false,
    invalidates = { "account.favorites" },
    reduce = function(state, payload)
        for _, itemID in ipairs(payload.itemIDs) do
            state.account.favorites[itemID] = payload.on or nil
        end
    end }

HDG.Actions:Register{ name = "WISHLIST_SET",
    persists = true, combatUnsafe = false,
    invalidates = { "account.wishlist" },
    reduce = function(state, payload)
        local wishlist = state.account.wishlist
        for _, itemID in ipairs(payload.itemIDs) do
            if not payload.on then
                wishlist[itemID] = nil
            elseif not wishlist[itemID] then   -- one already there keeps its place
                wishlist[itemID] = _G.time()   -- exception(boundary): wall-clock stamp
            end
        end
    end }

HDG.Actions:Register{ name = "FAVORITE_TOGGLE",
    persists = true, combatUnsafe = false,
            invalidates = { "account.favorites" },
    reduce = function(state, payload)
        if payload.itemID then
            local fav = state.account.favorites
            if fav[payload.itemID] then
                fav[payload.itemID] = nil
            else
                fav[payload.itemID] = true
            end
        end

    -- ===== User notes (G3) ===================================================
    end }

-- "winter lodge" is the "Winter Lodge" already in use: the first spelling stays.
local function _myTagSpelling(myTags, tag)
    local lower = tag:lower()
    for _, tags in pairs(myTags) do
        for name in pairs(tags) do
            if name:lower() == lower then return name end
        end
    end
    return tag
end

HDG.Actions:Register{ name = "MY_TAG_SET",
    persists = true, combatUnsafe = false,
    invalidates = { "account.myTags" },
    reduce = function(state, payload)
        local myTags = state.account.myTags
        local tag = _myTagSpelling(myTags, payload.tag)
        for _, itemID in ipairs(payload.itemIDs) do
            local tags = myTags[itemID] or {}   -- exception(nullable): most decor carries no tag of the player's
            tags[tag] = payload.on or nil
            myTags[itemID] = next(tags) and tags or nil
        end
    end }

HDG.Actions:Register{ name = "NOTE_SET",
    persists = true, combatUnsafe = false,
            -- The whole table, not the one note: past the 500 cap the reducer
            -- evicts the oldest note too, and which one is unknown until it runs.
            invalidates = { "account.userNotes" },
    reduce = function(state, payload)
        if payload.itemID and payload.text ~= nil then
            -- Wall-clock time(), not GetTime(): GetTime is machine uptime and
            -- restarts at a reboot, so a note written after one sorted as the
            -- oldest and evicted itself at the cap. Notes stamped with uptime
            -- before 2026-11-20 sort older than every new note, which they are.
            state.account.userNotes[payload.itemID] = {
                text = payload.text,
                ts   = payload.ts or _G.time(),  -- exception(optional): tests pin ts to order the LRU
            }
            -- LRU cap at 500. Iterate to find oldest; cheap at this size.
            local MAX_NOTES = 500
            local notes = state.account.userNotes
            local count = 0
            for _ in pairs(notes) do count = count + 1 end
            if count > MAX_NOTES then
                -- `n.ts or 0`: tolerates pre-1.0 savedvar entries that
                -- shipped without timestamps. Treats them as oldest so
                -- they evict first when over cap. Mark boundary so the
                -- sweep recognises the migration intent.
                local oldest_id, oldest_ts = nil, math.huge
                for id, n in pairs(notes) do
                    local ts = n.ts or 0  -- migration
                    if ts < oldest_ts then oldest_ts = ts; oldest_id = id end
                end
                if oldest_id then notes[oldest_id] = nil end
            end
        end
    end }

HDG.Actions:Register{ name = "NOTE_CLEAR",
    persists = true, combatUnsafe = false,
            invalidates = function(action) return { HDG.Paths.Join("account.userNotes", action.payload and action.payload.itemID) } end,
    reduce = function(state, payload)
        if payload.itemID then
            state.account.userNotes[payload.itemID] = nil
        end

    -- ===== Vendor notes ======================================================
    end }

HDG.Actions:Register{ name = "VENDOR_NOTE_SET",
    persists = true, combatUnsafe = false,
            -- The whole table, not the one note: past the cap the reducer evicts
            -- the oldest note too, and which one is unknown until it runs.
            invalidates = { "account.vendorNotes" },
    reduce = function(state, payload)
        if payload.npcID and payload.text ~= nil then
            -- time(), not GetTime(): see NOTE_SET above.
            state.account.vendorNotes[payload.npcID] = {
                text = payload.text,
                ts   = payload.ts or _G.time(),  -- exception(optional): tests pin ts to order the LRU
            }
            -- LRU cap at 100 (vendor count is much smaller than item count).
            local MAX_VENDOR_NOTES = 100
            local notes = state.account.vendorNotes
            local count = 0
            for _ in pairs(notes) do count = count + 1 end
            if count > MAX_VENDOR_NOTES then
                -- See item-note LRU comment above: `n.ts or 0` covers
                -- pre-1.0 savedvar entries without timestamps. Migration.
                local oldest_id, oldest_ts = nil, math.huge
                for id, n in pairs(notes) do
                    local ts = n.ts or 0  -- migration
                    if ts < oldest_ts then oldest_ts = ts; oldest_id = id end
                end
                if oldest_id then notes[oldest_id] = nil end
            end
        end
    end }

HDG.Actions:Register{ name = "VENDOR_NOTE_CLEAR",
    persists = true, combatUnsafe = false,
            invalidates = function(action) return { HDG.Paths.Join("account.vendorNotes", action.payload and action.payload.npcID) } end,
    reduce = function(state, payload)
        if payload.npcID then
            state.account.vendorNotes[payload.npcID] = nil
        end

    -- ===== Crafting queue + history ==============================
    end }

-- Destroy queue progress: `done` is copies the SERVER has taken (confirmed by the
-- item's owned total), never copies merely sent; `waiting` = the server has paused
-- taking them and the queue is retrying. Empty payload = the run ended.
HDG.Actions:Register{ name = "DECOR_DESTROY_PROGRESS",
    persists = false, combatUnsafe = false,
    invalidates = { "session.destroying" },
    reduce = function(state, payload)
        if payload.total then
            state.session.destroying = { total = payload.total, done = payload.done, name = payload.name,
                                         waiting = payload.waiting }
        else
            state.session.destroying = nil
        end
    end }

-- The Destroy decor list sorts by stored count, so every destroy would shuffle
-- it and slide another row under the cursor. The first destroy from the list
-- pins the counts it was sorted by; it re-sorts when the player leaves the tab,
-- toggles the filter or resets (those reducers clear the pin).
HDG.Actions:Register{ name = "DECOR_PIN_STORED_SORT",
    persists = false, combatUnsafe = false,
    invalidates = { "session.ui.decor.pinnedSortCounts" },
    reduce = function(state, payload)
        state.session.ui.decor.pinnedSortCounts = payload.counts
    end }
