-- HDG actions: the Styles tab: landing, my styles and their categories, Smart Sets, import and export.
-- Reducers only; the state they write is built in HDGR_Store.lua.

HDG = HDG or {}

local P = HDG.Paths   -- payload-keyed invalidates
local SwitchView = HDG.StoreShared.SwitchView
local DeleteShoppingList = HDG.StoreShared.DeleteShoppingList

-- Smart Set auto-description: title-cased signature-tag names, sorted + comma-joined
-- (mirrors HDG BuildAutoDescription). Pure; used by the SMARTSET reducer cases.
local function _prettyTag(tag)
    tag = tag:gsub("%-", " ")
    return (tag:gsub("(%a)([%w']*)", function(h, t) return h:upper() .. t end))
end

local function _buildSmartsetAutoDesc(rules)
    local parts = {}
    for _, tags in pairs(rules or {}) do
        for tag, sev in pairs(tags) do
            if sev == "signature" then parts[#parts + 1] = _prettyTag(tag) end
        end
    end
    table.sort(parts)
    return table.concat(parts, ", ")
end

-- Default "<Char> Style <N>" name for a fresh smart-set draft -- N is the
-- monotonic account.collectionSeq+1 (the same N the SAVE id will mint).
local function _seededSmartsetName(account)
    local charName = (UnitName and UnitName("player")) or "My"  -- exception(boundary): player name for default label
    return charName .. " Style " .. ((account.collectionSeq or 0) + 1)  -- exception(boundary): pre-counter saved accounts lack collectionSeq
end

HDG.Actions:Register{ name = "STYLES_EDIT_STYLE",
    persists = false, combatUnsafe = false, 
    invalidates = { "session.ui.styles.view",
                                               "session.ui.styles.curator.sourceMode",
                                               "session.ui.styles.curator.selectedItems",
                                               "session.ui.styles.curator.selectedCount",
                                               "session.ui.styles.curator.selectedTargetID" },
    reduce = function(state, payload)
        -- Deep-link into the Style Curator with this style as the source
        -- (HDG ShowEditor + SetSource parity). collectionID is already the
        -- "style:<uuid>" key the curator's sourceMode consumes; selection
        -- clears (selected itemIDs are meaningless across sources).
        state.session.ui.styles.view = "curator"
        state.session.ui.styles.curator.sourceMode = payload.collectionID
        state.session.ui.styles.curator.selectedItems = {}
        state.session.ui.styles.curator.selectedCount = 0
        -- Clear any stale move-target from a prior curator session, else the
        -- Move button would target the wrong style after a landing deep-link.
        state.session.ui.styles.curator.selectedTargetID = nil
    end }

HDG.Actions:Register{ name = "STYLES_SET_VIEW",
    persists = false, combatUnsafe = false, 
    invalidates = { "session.ui.styles.view",
                                  "session.ui.styles.smartset.draft.displayName" },
    reduce = function(state, payload)
        state.session.ui.styles.view = payload.view
        -- The "Smart Sets" nav leaf opens the builder: seed a fresh draft's default
        -- name here. Only when truly fresh (no draftKey, blank name, no rules) so
        -- navigating away + back preserves an in-progress draft; Save and Cancel
        -- empty the builder.
        if payload.view == "smartset" then
            local s = state.session.ui.styles.smartset
            local blankName = (s.draft.displayName == nil or s.draft.displayName == "")
            -- Name only: every draft reset already sets descAuto, and setting it
            -- here flipped a description the player typed back to generated.
            if not s.draftKey and blankName and not next(s.rules) then
                s.draft.displayName = _seededSmartsetName(state.account)
            end
        end
    end }

HDG.Actions:Register{ name = "STYLES_LANDING_SET_FILTER",
    persists = false, combatUnsafe = false, 
    invalidates = { "session.ui.styles.landing.filter" },
    reduce = function(state, payload)
        state.session.ui.styles.landing.filter = payload.filter
    end }

HDG.Actions:Register{ name = "STYLES_LANDING_SET_SEARCH",
    persists = false, combatUnsafe = false, noisy = true,   -- per keystroke; stays out of the dispatch log like STYLES_DETAIL_SET
    invalidates = { "session.ui.styles.landing.search" },
    reduce = function(state, payload)
        state.session.ui.styles.landing.search = payload.text
    end }

-- Opens a set. From a card on the browse page `group` comes with it and names the list to
-- lay beside it; from that list it stays away, so the list keeps its search and its place.
-- `find` carries a browse search on into the set.
local OPEN_SET_PATHS = { "session.ui.styles.view", "session.ui.styles.selectedID",
                         "session.ui.styles.detail.selectedItemID", "session.ui.styles.detail.search",
                         "session.ui.styles.detail.part", "session.ui.styles.detail.showLoose" }
local OPEN_FROM_CARD_PATHS = { "session.ui.styles.detail.group", "session.ui.styles.detail.sideSearch" }
for _, path in ipairs(OPEN_SET_PATHS) do OPEN_FROM_CARD_PATHS[#OPEN_FROM_CARD_PATHS + 1] = path end
HDG.Actions:Register{ name = "STYLES_SELECT_COLLECTION",
    persists = false, combatUnsafe = false,
    invalidates = function(action) return action.payload.group and OPEN_FROM_CARD_PATHS or OPEN_SET_PATHS end,
    reduce = function(state, payload)
        local ui = state.session.ui.styles
        local detail = ui.detail
        ui.view, ui.selectedID = "detail", payload.collectionID
        detail.selectedItemID, detail.part, detail.showLoose = nil, nil, false
        detail.search = payload.find or ""   -- exception(optional): only a card found by its decor carries a search
        if payload.group then detail.group, detail.sideSearch = payload.group, "" end
    end }

HDG.Actions:Register{ name = "STYLES_DETAIL_SELECT_ITEM",
    persists = false, combatUnsafe = false, retainsScroll = true,
    invalidates = { "session.ui.styles.detail.selectedItemID" },
    reduce = function(state, payload)
        state.session.ui.styles.detail.selectedItemID = payload.itemID   -- nil shuts the box
    end }

-- A search box, a part or the Uncollected tick of the opened set: one key of its bucket.
-- Another part lets the picked piece go: it may not be in that part.
local SET_PART_PATHS = { "session.ui.styles.detail.part", "session.ui.styles.detail.selectedItemID" }
HDG.Actions:Register{ name = "STYLES_DETAIL_SET",
    persists = false, combatUnsafe = false, noisy = true,
    invalidates = function(action)
        if action.payload.key == "part" then return SET_PART_PATHS end
        return { P.Join("session.ui.styles.detail", action.payload.key) }
    end,
    reduce = function(state, payload)
        local detail = state.session.ui.styles.detail
        detail[payload.key] = payload.value
        if payload.key == "part" then detail.selectedItemID = nil end
    end }

HDG.Actions:Register{ name = "STYLES_DETAIL_TOGGLE_LOOSE",
    persists = false, combatUnsafe = false, retainsScroll = true,   -- the button sits under the pictures it adds to
    invalidates = { "session.ui.styles.detail.showLoose" },
    reduce = function(state)
        local detail = state.session.ui.styles.detail
        detail.showLoose = not detail.showLoose
    end }

HDG.Actions:Register{ name = "STYLES_CREATE_STYLE",
    persists = false, combatUnsafe = false, 
    invalidates = { "account.collections",
                                               "session.ui.styles.curator.selectedTargetID" },
    reduce = function(state, payload)
        -- Create a fresh "style:<slug>" collection in account.collections
        -- and auto-select it as the Curator's active target so the user's
        -- next Move lands there without an extra click.
        local name = payload.displayName
        if not (name and name ~= "" and name:gsub("%s", "") ~= "") then return end
        local slug = name:lower():gsub("[^%w]+", "-")
        if slug == "" or slug == "-" then slug = tostring(_G.time and _G.time() or 0) end
        local id = "style:" .. slug
        -- Disambiguate if a style with this slug already exists.
        local cols = state.account.collections or {}
        if cols[id] then
            local suffix = 2
            while cols[id .. "-" .. suffix] do suffix = suffix + 1 end
            id = id .. "-" .. suffix
        end
        state.account.collections = cols
        cols[id] = {
            id          = id,
            type        = "style",
            displayName = name,
            description = "",
            items       = {},
            createdAt   = (_G.time and _G.time()) or 0,
        }
        state.session.ui.styles.curator.selectedTargetID = id
    end }

HDG.Actions:Register{ name = "STYLES_RENAME_STYLE",
    persists = false, combatUnsafe = false, 
    invalidates = { "account.collections" },
    reduce = function(state, payload)
        -- Rename the displayName of a "style:<slug>" collection. ID stays
        -- the same so undo history + memberships keep their links.
        local id   = payload.collectionID
        local name = payload.displayName
        if not (id and name and name ~= "" and name:gsub("%s", "") ~= "") then return end
        local coll = state.account.collections and state.account.collections[id]
        if coll and coll.type == "style" then
            coll.displayName = name
        end
    end }

HDG.Actions:Register{ name = "STYLES_DUPLICATE_STYLE",
    persists = false, combatUnsafe = false, 
    invalidates = { "account.collections",
                                               "session.ui.styles.curator.selectedTargetID" },
    reduce = function(state, payload)
        -- Clone a "style:<slug>" collection. New id is "<src>-copy" with a
        -- numeric suffix if "-copy" is already taken. items[] copied by value.
        local srcID = payload.collectionID
        local cols  = state.account.collections or {}
        local src   = cols[srcID]
        if not (src and src.type == "style") then return end
        local baseID = srcID .. "-copy"
        local newID  = baseID
        local suffix = 2
        while cols[newID] do
            newID = baseID .. "-" .. suffix
            suffix = suffix + 1
        end
        local items = {}
        for i, v in ipairs(src.items or {}) do items[i] = v end
        cols[newID] = {
            id          = newID,
            type        = "style",
            displayName = (src.displayName or srcID) .. " (copy)",
            description = src.description or "",
            categoryID  = src.categoryID,   -- a copy stays beside its source (spec 2.2)
            items       = items,
            createdAt   = (_G.time and _G.time()) or 0,
        }
        state.account.collections = cols
        state.session.ui.styles.curator.selectedTargetID = newID
    end }

HDG.Actions:Register{ name = "STYLES_DELETE_STYLE",
    persists = false, combatUnsafe = false, 
    invalidates = { "account.collections",
                                               "account.vendorShoppingLists",   -- shopping lists live here; deleted via the "vsl:" id prefix
                                               "account.activeShoppingListId", "account.shoppingListSeq",  -- DeleteShoppingList repoints + seeds
                                               "session.ui.styles.view",
                                               "session.ui.styles.curator.selectedTargetID" },
    reduce = function(state, payload)
        -- Delete any user-authored collection -- style / smartset / snapshot
        -- live in account.collections; SHOPPING LISTS live in the separate
        -- account.vendorShoppingLists slot, keyed WITHOUT the "vsl:" prefix the
        -- Browse card carries. Route by prefix so shopping-list deletes hit the
        -- right slot (the old account.collections-only path silently no-op'd them
        -- -- cols["vsl:L1"] is always nil). Pre-authored concept/collection sets
        -- aren't deletable (canDelete=false), so they never reach here. Clears
        -- selectedTargetID if this was the active target so the controls row hides.
        local id  = payload.collectionID
        local cur = state.session.ui.styles.curator
        local vslID = type(id) == "string" and id:match("^vsl:(.+)$")
        if vslID then
            local lists = state.account.vendorShoppingLists
            if not (lists and lists[vslID]) then return end   -- exception(boundary): missing list
            DeleteShoppingList(state.account, vslID)
        else
            local cols = state.account.collections
            if not (id and cols and cols[id]) then return end   -- exception(boundary): missing id / pre-first-save
            cols[id] = nil
        end
        if cur and cur.selectedTargetID == id then
            cur.selectedTargetID = nil
        end
        local ui = state.session.ui.styles
        if ui.view == "detail" and ui.selectedID == id then ui.view = "landing" end   -- the set on show is gone
    end }

-- ===== Style categories (spec HDGR_STYLE_CATEGORIES_SPEC_2026-09-04 s2.2 / s3.1) =====

-- The ONE code path that writes a style's categoryID. Strict on purpose: every
-- collectionID that reaches it came off an opened style or the loose-styles menu a
-- frame earlier, so a nil index here is a bug to surface, not a boundary.
local function _setStyleCategory(state, collectionID, categoryID)
    state.account.collections[collectionID].categoryID = categoryID
end

-- Case-insensitive name match over the registry. Rename can leave two categories
-- with one name; the lowest seq (= oldest) wins so the same dispatch always lands
-- in the same place (spec 2.4).
local function _findStyleCategoryByName(cats, name)
    local needle, found = name:lower(), nil
    for _, cat in pairs(cats) do
        if cat.name:lower() == needle and (not found or cat.seq < found.seq) then found = cat end
    end
    return found and found.id
end

HDG.Actions:Register{ name = "STYLE_CATEGORY_CREATE",
    persists = true,  combatUnsafe = false,  -- writes account.* -> must QueueSave
    invalidates = { "account.styleCategories", "account.styleCategorySeq",
                    "account.collections" },
    reduce = function(state, payload)
        local cats = state.account.styleCategories
        local id = _findStyleCategoryByName(cats, payload.name)
        if not id then
            state.account.styleCategorySeq = state.account.styleCategorySeq + 1
            local seq = state.account.styleCategorySeq
            id = "cat:" .. seq
            cats[id] = { id = id, seq = seq, name = payload.name,
                         createdAt = (_G.time and _G.time()) or 0 }  -- exception(boundary): time() absent in headless tests
        end
        if payload.fileStyleID then _setStyleCategory(state, payload.fileStyleID, id) end
    end }

HDG.Actions:Register{ name = "STYLE_CATEGORY_RENAME",
    persists = true,  combatUnsafe = false,  -- writes account.* -> must QueueSave
    invalidates = { "account.styleCategories" },
    reduce = function(state, payload)
        -- Members point by id, so they need no touch.
        state.account.styleCategories[payload.categoryID].name = payload.name
    end }

HDG.Actions:Register{ name = "STYLE_CATEGORY_DELETE",
    persists = true,  combatUnsafe = false,  -- writes account.* -> must QueueSave
    invalidates = { "account.styleCategories", "account.collections",
                    "account.ui.companion.collapsedGroups" },
    reduce = function(state, payload)
        local id = payload.categoryID
        -- Styles are never deleted with their category; they drop back to loose.
        for collID, coll in pairs(state.account.collections) do
            if coll.categoryID == id then _setStyleCategory(state, collID, nil) end
        end
        state.account.styleCategories[id] = nil
        -- The Companion sidebar keeps a fold per category; without this line a deleted category leaves an orphan key in SavedVariables
        -- that nothing will ever read or clear again.
        state.account.ui.companion.collapsedGroups[id] = nil
    end }

HDG.Actions:Register{ name = "STYLE_SET_CATEGORY",
    persists = true,  combatUnsafe = false,  -- writes account.* -> must QueueSave
    retainsScroll = true,  -- filed from a row menu; don't yank the list to the top
    invalidates = function(action)
        return { P.Join("account.collections", action.payload.collectionID) }
    end,
    reduce = function(state, payload)
        _setStyleCategory(state, payload.collectionID, payload.categoryID)
    end }

-- An empty builder. The name stays blank: opening the view seeds "<Char> Style <N>"
-- (STYLES_SET_VIEW). descAuto: the description tracks the signature tags until the
-- player types their own.
local function _emptySmartsetBuilder(s)
    s.draftKey       = nil
    s.draft          = { id = nil, displayName = "", description = "", type = "smartset", descAuto = true }
    s.rules          = {}
    s.activeAxis     = "room"
    s.activeSeverity = "all"
    s.dirty          = false
end

HDG.Actions:Register{ name = "STYLES_SMARTSET_BEGIN",
    persists = false, combatUnsafe = false, 
    invalidates = { "session.ui.styles.smartset" },
    reduce = function(state, payload)
        -- Seed draft from existing collection (when editing) or from scratch.
        -- The view-switch to "smartset" is dispatched separately by the
        -- entry-point CTA / Detail "Edit" button.
        local s = state.session.ui.styles.smartset
        local existingID = payload.id
        local existing = existingID and state.account.collections
                         and state.account.collections[existingID]
        _emptySmartsetBuilder(s)
        if existing then
            s.draftKey = existingID
            s.draft = {
                id          = existing.id or existingID,
                displayName = existing.displayName or "",
                description = existing.description or "",
                type        = existing.type or "smartset",
                descAuto    = false,   -- editing: preserve the saved description
            }
            -- Deep-copy rules so edits don't mutate the persisted record
            -- until SAVE commits them.
            for axis, tags in pairs(existing.rules or {}) do
                s.rules[axis] = {}
                for tag, sev in pairs(tags) do s.rules[axis][tag] = sev end
            end
        else
            s.draft.displayName = _seededSmartsetName(state.account)
        end
    end }

HDG.Actions:Register{ name = "STYLES_SMARTSET_SET_FIELD",
    persists = false, combatUnsafe = false, 
    invalidates = function(action)
        local field = action.payload and action.payload.field
        local out = { HDG.Paths.Join("session.ui.styles.smartset.draft", field), "session.ui.styles.smartset.dirty" }
        if field == "description" then out[#out + 1] = "session.ui.styles.smartset.draft.descAuto" end
        return out
    end,
    reduce = function(state, payload)
        local s = state.session.ui.styles.smartset
        if payload.field then
            s.draft[payload.field] = payload.value
            -- User typed in the description -> stop auto-tracking the signature tags.
            if payload.field == "description" then s.draft.descAuto = false end
            s.dirty = true
        end
    end }

HDG.Actions:Register{ name = "STYLES_SMARTSET_SET_AXIS",
    persists = false, combatUnsafe = false, 
    invalidates = { "session.ui.styles.smartset.activeAxis" },
    reduce = function(state, payload)
        state.session.ui.styles.smartset.activeAxis = payload.axis
    end }

HDG.Actions:Register{ name = "STYLES_SMARTSET_SET_SEVERITY_TAB",
    persists = false, combatUnsafe = false, 
    invalidates = { "session.ui.styles.smartset.activeSeverity" },
    reduce = function(state, payload)
        state.session.ui.styles.smartset.activeSeverity = payload.sev
    end }

HDG.Actions:Register{ name = "STYLES_SMARTSET_TOGGLE_TAG",
    persists = false, combatUnsafe = false, 
    invalidates = { "session.ui.styles.smartset.rules",
                                                   "session.ui.styles.smartset.dirty",
                                                   "session.ui.styles.smartset.draft.description" },
    reduce = function(state, payload)
        -- Toggle a tag's severity within an axis. payload.severity nil =
        -- remove the tag (untoggle); else set to that severity (overwrite
        -- if already present at a different severity).
        local s = state.session.ui.styles.smartset
        local axis, tag, sev = payload.axis, payload.tag, payload.severity
        if axis and tag then
            s.rules[axis] = s.rules[axis] or {}
            if sev == nil or s.rules[axis][tag] == sev then
                s.rules[axis][tag] = nil
                -- Drop empty axis tables for tidiness (saves serialization size).
                local hasAny = false
                for _ in pairs(s.rules[axis]) do hasAny = true; break end
                if not hasAny then s.rules[axis] = nil end
            else
                s.rules[axis][tag] = sev
            end
            if s.draft.descAuto then s.draft.description = _buildSmartsetAutoDesc(s.rules) end
            s.dirty = true
        end
    end }

HDG.Actions:Register{ name = "STYLES_SMARTSET_CLEAR_ALL",
    persists = false, combatUnsafe = false, 
    invalidates = { "session.ui.styles.smartset.rules",
                                                   "session.ui.styles.smartset.dirty",
                                                   "session.ui.styles.smartset.draft.description" },
    reduce = function(state, payload)
        local s = state.session.ui.styles.smartset
        s.rules = {}
        s.draft.description = ""   -- auto-desc now tracks the (empty) signature set
        s.draft.descAuto    = true
        s.dirty = true
    end }

-- Write one Smart Set record: the builder's Save and Styles Import. A nil id mints
-- a monotonic, collision-free "smartset:<N>" (feedback_no_random_ids_use_counters),
-- sharing the counter with the "<Char> Style <N>" name seed. The rules are copied,
-- so the record never shares a table with session state. Returns the id.
local function _writeSmartsetRecord(state, id, displayName, description, rules)
    if not id then
        state.account.collectionSeq = (state.account.collectionSeq or 0) + 1  -- exception(boundary): pre-counter saved accounts lack collectionSeq
        id = "smartset:" .. state.account.collectionSeq
    end
    local copy = {}
    for axis, tags in pairs(rules) do
        copy[axis] = {}
        for tag, sev in pairs(tags) do copy[axis][tag] = sev end
    end
    state.account.collections = state.account.collections or {}  -- exception(boundary): lazily-created collections map
    local before = state.account.collections[id]   -- exception(nullable): nil for a new set
    state.account.collections[id] = { id = id, type = "smartset", displayName = displayName,
                                      description = description, rules = copy,
                                      createdAt = before and before.createdAt or _G.time() }  -- exception(boundary): wall-clock stamp; Smart Sets had none before v3.59.0
    return id
end

HDG.Actions:Register{ name = "STYLES_SMARTSET_SAVE",
    persists = false, combatUnsafe = false, 
    invalidates = { "account.collections",
                                                   "session.ui.styles.smartset",
                    "account.collectionSeq" },
    reduce = function(state, payload)
        -- Commit the draft to account.collections. New drafts get a fresh
        -- "smartset:<N>" id; edits write through the existing draftKey.
        -- Caller is responsible for view-switching back to landing post-save
        -- (typically via the footer's onClick chain).
        local s = state.session.ui.styles.smartset
        if s.dirty or not s.draftKey then
            _writeSmartsetRecord(state, s.draftKey,
                s.draft.displayName or "Untitled", s.draft.description or "", s.rules or {})
        end
        -- Holding on to the saved set made the next one overwrite it.
        _emptySmartsetBuilder(s)
    end }

HDG.Actions:Register{ name = "STYLES_SMARTSET_CANCEL",
    persists = false, combatUnsafe = false, 
    invalidates = { "session.ui.styles.smartset" },
    reduce = function(state, payload)
        -- Discard the draft. The view switch back to landing fires
        -- separately so callers can also choose to return to a different
        -- view (e.g. Detail when editing an existing smartset).
        _emptySmartsetBuilder(state.session.ui.styles.smartset)

    -- ===== 14.5 Snapshot + Import =========================================
    end }

HDG.Actions:Register{ name = "STYLES_IMPORT_SET_URL",
    persists = false, combatUnsafe = false, 
    invalidates = { "session.ui.styles.import.urlText",
                                                   "session.ui.styles.import.parseDisplayName",
                                                   "session.ui.styles.import.parseSource",
                                                   "session.ui.styles.import.previewItems",
                                                   "session.ui.styles.import.parseUnmatched",
                                                   "session.ui.styles.import.parseSmartSet",
                                                   "session.ui.styles.import.parseError" },
    reduce = function(state, payload)
        state.session.ui.styles.import.urlText = payload.text
        -- Clear stale preview / error / parser hints on text change so the
        -- user sees a fresh state when they re-Parse.
        state.session.ui.styles.import.previewItems      = nil
        state.session.ui.styles.import.parseError        = nil
        state.session.ui.styles.import.parseSource       = nil
        state.session.ui.styles.import.parseDisplayName  = nil
        state.session.ui.styles.import.parseUnmatched    = nil
        state.session.ui.styles.import.parseSmartSet     = nil
    end }

HDG.Actions:Register{ name = "STYLES_IMPORT_PARSE",
    persists = false, combatUnsafe = false, 
    invalidates = { "session.ui.styles.import.previewItems",
                                                   "session.ui.styles.import.parseError",
                                                   "session.ui.styles.import.parseDisplayName",
                                                   "session.ui.styles.import.parseSource",
                                                   "session.ui.styles.import.parseUnmatched",
                                                   "session.ui.styles.import.parseSmartSet" },
    reduce = function(state, payload)
        -- Delegate to HDG.Parsers (Modules/HDGR_Parsers.lua). Walks the
        -- parser registry; first parser to recognize the pasted text wins.
        -- Supports: shopping list / style share blobs (HDGVL:1:),
        -- Smart Set tag codes (HDGSS:1: and the old HDG:1: style code, parseSmartSet),
        -- Blizzard |Hitem chat links, URL ?items=NNN query params (wowhead
        -- / housing.wowdb.com / generic), and a fallback digit-run parser
        -- for raw CSVs.
        local text   = state.session.ui.styles.import.urlText or ""
        local result = HDG.Parsers and HDG.Parsers:Parse(text)  -- exception(boundary): optional module / not yet built
                       or { ok = false, error = "Parsers unavailable" }
        if result.ok then
            state.session.ui.styles.import.previewItems = result.items
            state.session.ui.styles.import.parseError   = nil
            -- Stash hints so the commit step can pick up a parser-suggested
            -- name + source URL. parseUnmatched = entries the live catalog
            -- couldn't resolve (e.g. unreleased decor IDs); drives the status line.
            state.session.ui.styles.import.parseSource     = result.source
            state.session.ui.styles.import.parseDisplayName = result.displayName
            state.session.ui.styles.import.parseUnmatched   = result.unmatched
            state.session.ui.styles.import.parseSmartSet    = result.smartSet
        else
            state.session.ui.styles.import.previewItems = nil
            state.session.ui.styles.import.parseError   = result.error or "Parse failed"
            state.session.ui.styles.import.parseUnmatched = nil
            state.session.ui.styles.import.parseSmartSet  = nil
        end
    end }

HDG.Actions:Register{ name = "STYLES_IMPORT_COMMIT",
    persists = true,  combatUnsafe = false,  -- writes account.collections -> must QueueSave
    invalidates = { "account.collections",
                                                   "session.ui.styles.import" },
    reduce = function(state, payload)
        local preview = state.session.ui.styles.import.previewItems
        if not (preview and #preview > 0) then return end
        local ts = (_G.time and _G.time()) or 0
        local id = "shopping:" .. tostring(ts)
        local sessionImport = state.session.ui.styles.import
        -- Precedence: explicit payload override > parser-suggested name >
        -- timestamp default.
        local name = payload.displayName
                     or sessionImport.parseDisplayName
                     or ("Shopping List " .. tostring(ts))
        state.account.collections = state.account.collections or {}
        state.account.collections[id] = {
            id          = id,
            type        = "shopping",
            displayName = name,
            description = "",
            items       = preview,
            importedAt  = ts,
            source      = sessionImport.parseSource or sessionImport.urlText,
        }
        -- Reset import session UI after a successful commit so re-entering
        -- the Import view starts clean.
        state.session.ui.styles.import.urlText           = ""
        state.session.ui.styles.import.previewItems      = nil
        state.session.ui.styles.import.parseError        = nil
        state.session.ui.styles.import.parseSource       = nil
        state.session.ui.styles.import.parseDisplayName  = nil
        state.session.ui.styles.import.destination       = "style"
    end }

-- Import destination radio: My Styles (style) | Project Set (set) | Shopping List (shopping).
HDG.Actions:Register{ name = "STYLES_IMPORT_SET_DESTINATION",
    persists = false, combatUnsafe = false,
    invalidates = { "session.ui.styles.import" },
    reduce = function(state, payload)
        local d = payload.destination
        if d == "style" or d == "set" or d == "shopping" then
            state.session.ui.styles.import.destination = d
        end
    end }

-- Editable import title. The parser seeds parseDisplayName; the player can override
-- it before committing. Empty -> nil so the commit name falls back to a default
-- (never an empty "" name -- Lua treats "" as truthy).
HDG.Actions:Register{ name = "STYLES_IMPORT_SET_TITLE",
    persists = false, combatUnsafe = false, noisy = true,
    invalidates = { "session.ui.styles.import.parseDisplayName" },
    reduce = function(state, payload)
        local t = payload.text
        state.session.ui.styles.import.parseDisplayName = (t and t ~= "" and t) or nil
    end }

-- Commit the parsed preview as a "My Style" -- an editable type=style collection
-- (shows in Browse -> My Styles, openable in the Style Curator).
HDG.Actions:Register{ name = "STYLES_IMPORT_COMMIT_AS_STYLE",
    persists = true,  combatUnsafe = false,  -- writes account.collections -> must QueueSave
    invalidates = { "account.collections", "session.ui.styles.import" },
    reduce = function(state, payload)
        local imp = state.session.ui.styles.import
        local preview = imp.previewItems
        if not (preview and #preview > 0) then return end
        local ts   = (_G.time and _G.time()) or 0
        local id   = "style:import:" .. tostring(ts)
        local name = payload.displayName or imp.parseDisplayName or ("Imported Style " .. tostring(ts))
        local items = {}
        for i, itemID in ipairs(preview) do items[i] = itemID end
        state.account.collections = state.account.collections or {}  -- exception(boundary): lazily-created collections map
        state.account.collections[id] = {
            id          = id,
            type        = "style",
            displayName = name,
            description = "",
            items       = items,
            createdAt   = ts,
            source      = imp.parseSource or imp.urlText,
        }
        imp.urlText, imp.previewItems, imp.parseError    = "", nil, nil
        imp.parseSource, imp.parseDisplayName            = nil, nil
        imp.destination                                  = "style"
    end }

-- Commit the parsed preview as a Project "My Design" -- a furnishing set in Projects.
-- Mirrors FURN_SET_CREATE's record shape (id/name/items/createdAt + session.furn bump).
HDG.Actions:Register{ name = "STYLES_IMPORT_COMMIT_AS_SET",
    persists = true,  combatUnsafe = false,  -- writes account.furnishingSets -> must QueueSave
    invalidates = { "account.furnishingSets", "session.furn", "session.ui.styles.import",
                    "account.furnishingSetSeq" },
    reduce = function(state, payload)
        local imp = state.session.ui.styles.import
        local preview = imp.previewItems
        if not (preview and #preview > 0) then return end
        local acct = state.account
        acct.furnishingSetSeq = acct.furnishingSetSeq + 1
        local id, items = "set:" .. acct.furnishingSetSeq, {}
        for i, itemID in ipairs(preview) do items[i] = { id = itemID, count = 1 } end
        local ts = (_G.time and _G.time()) or 0
        acct.furnishingSets[id] = {
            id        = id,
            name      = payload.displayName or imp.parseDisplayName or ("Imported Set " .. tostring(ts)),
            items     = items,
            createdAt = ts,
        }
        state.session.furn.lastSetID = id
        state.session.furn.changeSeq = state.session.furn.changeSeq + 1
        imp.urlText, imp.previewItems, imp.parseError    = "", nil, nil
        imp.parseSource, imp.parseDisplayName            = nil, nil
        imp.destination                                  = "style"
    end }

-- Commit a parsed Smart Set code as a Smart Set (Filtered Sets) with its tag
-- rules; the player's own catalog then picks its decor. The title box name wins,
-- then the "<Char> Style <N>" seed; the code's description, then the one the
-- builder writes from the signature tags.
HDG.Actions:Register{ name = "STYLES_IMPORT_COMMIT_AS_SMARTSET",
    persists = true,  combatUnsafe = false,  -- writes account.collections -> must QueueSave
    invalidates = { "account.collections", "account.collectionSeq", "session.ui.styles.import" },
    reduce = function(state, payload)
        local imp = state.session.ui.styles.import
        local set = imp.parseSmartSet
        if not set then return end   -- exception(nullable): nothing parsed yet; a commit no-ops like the sibling commits
        local name = imp.parseDisplayName or _seededSmartsetName(state.account)  -- exception(nullable): the title box clears to nil; a nameless code takes the seed
        local desc = set.description or _buildSmartsetAutoDesc(set.rules)  -- exception(boundary): a code's desc= is optional
        _writeSmartsetRecord(state, nil, name, desc, set.rules)
        imp.urlText, imp.previewItems, imp.parseError    = "", nil, nil
        imp.parseSource, imp.parseDisplayName            = nil, nil
        imp.parseUnmatched, imp.parseSmartSet            = nil, nil
        imp.destination                                  = "style"
    end }

HDG.Actions:Register{ name = "STYLES_IMPORT_RESET",
    persists = false, combatUnsafe = false, 
    invalidates = { "session.ui.styles.import" },
    reduce = function(state, payload)
        state.session.ui.styles.import.urlText           = ""
        state.session.ui.styles.import.previewItems      = nil
        state.session.ui.styles.import.parseError        = nil
        state.session.ui.styles.import.parseSource       = nil
        state.session.ui.styles.import.parseDisplayName  = nil
        state.session.ui.styles.import.parseUnmatched    = nil
        state.session.ui.styles.import.parseSmartSet     = nil
        state.session.ui.styles.import.destination       = "style"
    end }

HDG.Actions:Register{ name = "STYLES_OPEN_IMPORT",
    persists = true,  combatUnsafe = false,
    -- Writes the persistent top-tab (account.ui.view) AND the transient sub-view, so the
    -- Tools > Import launcher (which doesn't go through setView) can land the user in one dispatch.
    invalidates = { "account.ui.view", "session.ui.decor.pinnedSortCounts", "session.ui.decor.fullView",
                    "session.ui.styles.view", "session.ui.styles.import" },
    reduce = function(state, payload)
        SwitchView(state, "styles")
        state.session.ui.styles.view = "import"
        local imp = state.session.ui.styles.import
        imp.urlText, imp.previewItems, imp.parseError       = "", nil, nil
        imp.parseSource, imp.parseDisplayName, imp.destination = nil, nil, "style"
        imp.parseUnmatched, imp.parseSmartSet = nil, nil
    end }

-- Export sub-view. OPEN sets the persistent top-tab + transient sub-view in one
-- dispatch (Tools > Export launcher doesn't go through setView) and resets the
-- selection/format/search. SELECT/SET_FORMAT/SET_SEARCH are transient (no persist).
HDG.Actions:Register{ name = "STYLES_OPEN_EXPORT",
    persists = true,  combatUnsafe = false,
    invalidates = { "account.ui.view", "session.ui.decor.pinnedSortCounts", "session.ui.decor.fullView",
                    "session.ui.styles.view", "session.ui.styles.export" },
    reduce = function(state, payload)
        SwitchView(state, "styles")
        state.session.ui.styles.view = "export"
        local exp = state.session.ui.styles.export
        exp.selectedKey, exp.format, exp.search = nil, "hdg", ""
    end }

HDG.Actions:Register{ name = "STYLES_EXPORT_SELECT",
    persists = false, combatUnsafe = false,
    invalidates = { "session.ui.styles.export" },
    reduce = function(state, payload)
        local exp = state.session.ui.styles.export
        exp.selectedKey = payload.key
        -- DD2 only targets the collection (wowdb's only importer loads ALL your
        -- decor); every other source is HDG-native. Default the format on select.
        exp.format = (payload.key == "collection") and "dd2" or "hdg"
    end }

HDG.Actions:Register{ name = "STYLES_EXPORT_SET_FORMAT",
    persists = false, combatUnsafe = false,
    invalidates = { "session.ui.styles.export" },
    reduce = function(state, payload) state.session.ui.styles.export.format = payload.format end }

HDG.Actions:Register{ name = "STYLES_EXPORT_SET_SEARCH",
    persists = false, combatUnsafe = false,
    invalidates = { "session.ui.styles.export" },
    reduce = function(state, payload) state.session.ui.styles.export.search = payload.text end }

HDG.Actions:Register{ name = "STYLES_INVALIDATE_CACHE",
    persists = false, combatUnsafe = false, 
    invalidates = { "session.styles.changeSeq" },
    reduce = function(state, payload)
        state.session.styles.changeSeq =
            (state.session.styles.changeSeq or 0) + 1
    end }

HDG.Actions:Register{ name = "COLLECTION_STYLE_ITEM_REMOVED",
    persists = true,  combatUnsafe = false,
            retainsScroll = true,
            invalidates = function(action)
                local id = action.payload and action.payload.collectionID
                if id then
                    return { P.Join("account.collections", id, "items") }
                end
                return { "account.collections" }
            end,
    reduce = function(state, payload)
        local coll = payload.collectionID and state.account.collections
                     and state.account.collections[payload.collectionID]
        if coll and coll.items and payload.itemID then
            for i, id in ipairs(coll.items) do
                if id == payload.itemID then
                    table.remove(coll.items, i)
                    break
                end
            end
        end

    -- =====================================================================
    -- Zone Scanner
    -- =====================================================================
    -- ZONE_CHANGED: stamp new mapID, clear expanded set (scrollbox starts collapsed).
    -- Search query intentionally persists across zone changes for multi-zone workflows.
    end }

HDG.Actions:Register{ name = "COLLECTION_STYLE_ITEM_ADDED",
    persists = true,  combatUnsafe = false,
            retainsScroll = true,  -- mid-curate item move; don't yank user to top
            invalidates = function(action)
                local id = action.payload and action.payload.collectionID
                if id then
                    return { P.Join("account.collections", id, "items") }
                end
                return { "account.collections" }
            end,
    reduce = function(state, payload)
        -- Membership write -- adds itemID to collection.items if not present.
        -- 14.0 scaffold: writes through to account.collections directly;
        -- 14.3 (Curator) consumes this when the Move action lands.
        local coll = payload.collectionID and state.account.collections
                     and state.account.collections[payload.collectionID]
        if coll and payload.itemID then
            coll.items = coll.items or {}
            local already = false
            for _, id in ipairs(coll.items) do
                if id == payload.itemID then already = true; break end
            end
            if not already then coll.items[#coll.items + 1] = payload.itemID end
        end
    end }
