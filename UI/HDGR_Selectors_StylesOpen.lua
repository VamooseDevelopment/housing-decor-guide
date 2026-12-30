-- HDGR_Selectors_StylesOpen.lua
-- ============================================================================
-- An opened set on the Styles tab: the list it came from, its name over its room, the decor
-- in it as pictures, and along the foot the piece picked from them.
--
-- What every set holds is styles.sets (HDGR_Selectors_StylesBrowse.lua); the record behind
-- the opened one, with where it was imported from, is styles.detail.* (HDGR_Selectors_Styles.lua).

HDG = HDG or {}
local Selectors = HDG.Selectors
local C         = HDG.Constants
local Resolve   = HDG.StyleResolve

local function _text(key) return HDG.Locale:Get(key) end
local function _paint(token, text) return HDG.Theme:ColorCode(token) .. text .. "|r" end

-- ===== The set ===============================================================

-- nil while the page is not on a set, and after the one it was on is deleted.
Selectors:Register("styles.open.set", {
    reads = { "session.ui.styles.selectedID" },
    calls = { "styles.sets" },
    fn = function(state, ctx) return Selectors:Call("styles.sets", state, ctx).byID[state.session.ui.styles.selectedID] end,
})
Selectors:Register("styles.open.name", {
    calls = { "styles.open.set" },
    fn = function(state, ctx)
        local set = Selectors:Call("styles.open.set", state, ctx)
        return set and set.name or ""   -- exception(nullable): no set is open
    end,
})

-- Its own words, or when the player made it: "Style, made 16 Jun 2026".
Selectors:Register("styles.open.description", {
    reads = { "account.config.locale" },
    calls = { "styles.open.set" },
    fn = function(state, ctx)
        local set = Selectors:Call("styles.open.set", state, ctx)
        if not set then return "" end   -- exception(nullable): no set is open
        local words = set.def.description
        if words and words ~= "" then return words end   -- exception(nullable): few of the player's own have a description
        if set.made == 0 then return "" end
        return _text("STY_MADE_ON"):format(_text(Resolve.OwnKind[set.type].one), HDG.Format.ShortDate(set.made))
    end,
})
Selectors:Register("styles.open.scene", {
    memoized = true,
    calls = { "styles.open.set" },
    reads = { "session.resolvers.catalog.tick" },
    fn = function(state, ctx)
        local set = Selectors:Call("styles.open.set", state, ctx)
        if not set then return { pieces = {} } end   -- exception(nullable): no set is open
        return { color = set.def.color, pieces = set.def.cover or Resolve.Pictures(set.ids) }   -- exception(optional): only a shipped set has a cover
    end,
})
Selectors:Register("styles.open.progress", {
    reads = { "account.config.scheme", "account.config.locale" },
    calls = { "styles.open.set" },
    fn = function(state, ctx)
        local set = Selectors:Call("styles.open.set", state, ctx)
        if not set then return "" end   -- exception(nullable): no set is open
        local line = Resolve.Progress(set)
        return set.isDone and _paint("semantic.success", line) or line
    end,
})

-- What can be done with it.
local function _isOpen(test)
    return function(state, ctx)
        local set = Selectors:Call("styles.open.set", state, ctx)
        return set ~= nil and test(set, state)
    end
end
Selectors:Register("styles.open.isStyle", { calls = { "styles.open.set" }, fn = _isOpen(function(set) return set.type == "style" end) })
Selectors:Register("styles.open.isMine",  { calls = { "styles.open.set" }, fn = _isOpen(function(set) return set.group == "mine" end) })
Selectors:Register("styles.open.canExport", {
    reads = { "session.resolvers.catalog.tick" },
    calls = { "styles.open.set" },
    fn = _isOpen(function(set, state)
        return HDG.HousingCatalogObserver:IsReady() or not Resolve.NeedsCatalog(set.id, state)
    end),
})

-- ===== The list beside it ====================================================

local GROUP_WORDS = { mine = "STY_TAB_MINE", concept = "STY_TAB_CONCEPT", collection = "STY_TAB_COLLECTION" }
Selectors:Register("styles.side.title", {
    reads = { "account.config.locale", "session.ui.styles.detail.group" },
    fn = function(state) return _text(GROUP_WORDS[state.session.ui.styles.detail.group]) end,
})
Selectors:Register("styles.side.search", {
    reads = { "session.ui.styles.detail.sideSearch" },
    fn = function(state) return state.session.ui.styles.detail.sideSearch end,
})
Selectors:Register("styles.side.rows", {
    memoized = true,
    reads = { "session.ui.styles.detail.group", "session.ui.styles.detail.sideSearch" },
    calls = { "styles.sets" },
    fn = function(state, ctx)
        local detail, out = state.session.ui.styles.detail, {}
        local needle = HDG.Format.Trim(detail.sideSearch):lower()
        for _, set in ipairs(Selectors:Call("styles.sets", state, ctx)[detail.group]) do
            if set.name:lower():find(needle, 1, true) then
                out[#out + 1] = { id = set.id, name = set.name, isDone = set.isDone,
                                  count = set.toCollect and set.have .. "/" .. set.total or tostring(set.total) }
            end
        end
        return out
    end,
})

-- ===== Its decor =============================================================

-- What is in it, and for a Room Concept what only shares some of the look.
Selectors:Register("styles.open.looser", {
    memoized = true,
    reads = { "account.myTags", "session.catalog.itemCount", "session.resolvers.staticData.tick" },
    calls = { "styles.open.set" },
    fn = function(state, ctx)
        local set = Selectors:Call("styles.open.set", state, ctx)
        if not set or set.type ~= "concept" then return {} end   -- exception(nullable): no set is open
        local _, accents = Resolve.MatchesFor({ rules = Resolve.RulesOf(set.def) }, state)
        return accents
    end,
})

-- The parts a Room Concept is split into, each with the decor that belongs there.
-- { { label, count, holds = { [itemID] = true } }, ... }
Selectors:Register("styles.open.parts", {
    memoized = true,
    reads = { "session.resolvers.staticData.tick" },
    calls = { "styles.open.set", "styles.open.looser", "styles.smartset._facetIndex" },
    fn = function(state, ctx)
        local set, out = Selectors:Call("styles.open.set", state, ctx), {}
        if not set then return out end   -- exception(nullable): no set is open
        local byCategory = Selectors:Call("styles.smartset._facetIndex", state, ctx).category
        for i, part in ipairs(set.def.subcategories or {}) do   -- exception(optional): only the Room Concepts have parts
            local holds, count = {}, 0
            for _, tag in ipairs(part.query.category) do
                for _, itemID in ipairs(byCategory[tag] or {}) do holds[itemID] = true end   -- exception(nullable): no decor of today's catalog has the tag
            end
            for _, itemID in ipairs(set.ids) do if holds[itemID] then count = count + 1 end end
            out[i] = { label = part.label, count = count, holds = holds }
        end
        return out
    end,
})
Selectors:Register("styles.open.hasParts", {
    calls = { "styles.open.parts" },
    fn = function(state, ctx) return #Selectors:Call("styles.open.parts", state, ctx) > 0 end,
})
Selectors:Register("styles.open.partChips", {
    memoized = true,
    reads = { "account.config.locale", "session.ui.styles.detail.part" },
    calls = { "styles.open.parts" },
    fn = function(state, ctx)
        local picked = state.session.ui.styles.detail.part
        local out = { { label = _text("COMMON_ALL"), isPicked = picked == nil } }
        for i, part in ipairs(Selectors:Call("styles.open.parts", state, ctx)) do
            if part.count > 0 then out[#out + 1] = { part = i, label = part.label .. " " .. part.count, isPicked = picked == i } end
        end
        return out
    end,
})

Selectors:Register("styles.open.isUncollected", {
    reads = { "session.ui.styles.detail.uncollected" },
    fn = function(state) return state.session.ui.styles.detail.uncollected end,
})
Selectors:Register("styles.open.search", {
    reads = { "session.ui.styles.detail.search" },
    fn = function(state) return state.session.ui.styles.detail.search end,
})

local function _piece(row, isCollected)
    return { itemID = row.itemID, name = row.name, isCollected = isCollected, numStored = row.quantity,
             iconTexture = row.iconTexture, iconAtlas = row.iconAtlas, iconModel = row.iconModel }
end
-- The cover's decor first, then by name.
local function _sorted(list, cover)
    local rank = {}
    for i, itemID in ipairs(cover) do rank[itemID] = i end
    table.sort(list, function(a, b)
        local ra, rb = rank[a.itemID] or math.huge, rank[b.itemID] or math.huge   -- exception(nullable): only the cover's few are ranked
        if ra ~= rb then return ra < rb end
        if a.name ~= b.name then return a.name < b.name end
        return a.itemID < b.itemID
    end)
    return list
end

-- What the part, the tick and the search leave: { main = pieces, loose = pieces }.
Selectors:Register("styles.open.shown", {
    memoized = true,
    reads = { "session.ui.styles.detail.part", "session.ui.styles.detail.uncollected",
              "session.ui.styles.detail.search", "session.resolvers.catalog.tick" },
    calls = { "styles.open.set", "styles.open.looser", "styles.open.parts", "decor.isCollected" },
    fn = function(state, ctx)
        local set = Selectors:Call("styles.open.set", state, ctx)
        if not set then return { main = {}, loose = {} } end   -- exception(nullable): no set is open
        local detail      = state.session.ui.styles.detail
        local part        = Selectors:Call("styles.open.parts", state, ctx)[detail.part]
        local isCollected = Selectors:Call("decor.isCollected", state, ctx)
        local needle      = HDG.Format.Trim(detail.search):lower()
        local function pieces(ids, cover)
            local out = {}
            for _, itemID in ipairs(ids) do
                local row = HDG.HousingCatalogObserver:GetRow(itemID)
                local have = isCollected(itemID)
                if row and (not part or part.holds[itemID]) and not (detail.uncollected and have)   -- exception(nullable): the catalog is cold, or no longer has the decor
                    and row.name:lower():find(needle, 1, true) then out[#out + 1] = _piece(row, have) end
            end
            return _sorted(out, cover)
        end
        return { main = pieces(set.ids, set.def.cover or {}), loose = pieces(Selectors:Call("styles.open.looser", state, ctx), {}) }   -- exception(optional): only a shipped set has a cover
    end,
})

local BAND_HEIGHT = 30
local function _band(key, name, button)
    return { isBand = true, bandKey = key, name = name, button = button, fullWidth = true, height = BAND_HEIGHT }
end
local function _nothingWords(detail, set)
    if set.total == 0 then return _text("STY_NOTHING_YET") end
    local searching = HDG.Format.Trim(detail.search) ~= "" or detail.part ~= nil
    return _text(detail.uncollected and not searching and "STY_HAVE_ALL" or "STY_NOTHING_FITS")
end

-- The pictures: the set's own, then the looser matches folded under a line of their own.
Selectors:Register("styles.open.cells", {
    memoized = true,
    reads = { "account.config.locale", "session.ui.styles.detail.showLoose", "session.ui.styles.detail.part",
              "session.ui.styles.detail.uncollected", "session.ui.styles.detail.search" },
    calls = { "styles.open.set", "styles.open.shown" },
    fn = function(state, ctx)
        local set, out = Selectors:Call("styles.open.set", state, ctx), {}
        if not set then return out end   -- exception(nullable): no set is open
        local detail = state.session.ui.styles.detail
        local shown  = Selectors:Call("styles.open.shown", state, ctx)
        for i, piece in ipairs(shown.main) do out[i] = piece end
        if #out == 0 then out[1] = _band("nothing", _nothingWords(detail, set)) end
        if #shown.loose == 0 then return out end
        out[#out + 1] = _band("loose", _text("STY_LOOSER"):format(#shown.loose),
                              _text(detail.showLoose and "DECOR_HOW_HIDE" or "DECOR_HOW_SHOW"))
        if detail.showLoose then
            for _, piece in ipairs(shown.loose) do out[#out + 1] = piece end
        end
        return out
    end,
})

-- ===== What is missing =======================================================

-- itemIDs of what shows and is not collected; `listed` how many are on the shopping list.
Selectors:Register("styles.open.missing", {
    memoized = true,
    calls = { "styles.open.shown", "shopping.activeListItemIDs" },
    fn = function(state, ctx)
        local onList = Selectors:Call("shopping.activeListItemIDs", state, ctx)
        local out = { ids = {}, listed = 0 }
        for _, piece in ipairs(Selectors:Call("styles.open.shown", state, ctx).main) do
            if not piece.isCollected then
                out.ids[#out.ids + 1] = piece.itemID
                if onList[piece.itemID] then out.listed = out.listed + 1 end
            end
        end
        return out
    end,
})
Selectors:Register("styles.open.hasMissing", {
    calls = { "styles.open.missing" },
    fn = function(state, ctx) return #Selectors:Call("styles.open.missing", state, ctx).ids > 0 end,
})
Selectors:Register("styles.open.isMissingListed", {
    calls = { "styles.open.missing" },
    fn = function(state, ctx)
        local missing = Selectors:Call("styles.open.missing", state, ctx)
        return #missing.ids > 0 and missing.listed == #missing.ids
    end,
})
Selectors:Register("styles.open.missingText", {
    reads = { "account.config.locale" },
    calls = { "styles.open.missing", "styles.open.isMissingListed" },
    fn = function(state, ctx)
        local n = #Selectors:Call("styles.open.missing", state, ctx).ids
        if Selectors:Call("styles.open.isMissingListed", state, ctx) then return _text("STY_N_LISTED"):format(n) end
        return _text("STY_ADD_MISSING"):format(n)
    end,
})

-- ===== The piece picked ======================================================

Selectors:Register("styles.open.pick", {
    reads = { "session.ui.styles.detail.selectedItemID", "session.resolvers.catalog.tick" },
    fn = function(state)
        local itemID = state.session.ui.styles.detail.selectedItemID
        return itemID and HDG.HousingCatalogObserver:GetRow(itemID)   -- exception(nullable): nothing picked
    end,
})
Selectors:Register("styles.open.hasPick", {
    calls = { "styles.open.pick", "styles.isView_detail" },
    fn = function(state, ctx)
        return Selectors:Call("styles.isView_detail", state, ctx) and Selectors:Call("styles.open.pick", state, ctx) ~= nil
    end,
})
Selectors:Register("styles.open.pickName", {
    calls = { "styles.open.pick" },
    fn = function(state, ctx)
        local row = Selectors:Call("styles.open.pick", state, ctx)
        return row and row.name or ""   -- exception(nullable): nothing picked
    end,
})
Selectors:Register("styles.open.pickPictures", {
    memoized = true,
    calls = { "styles.open.pick" },
    fn = function(state, ctx)
        local row = Selectors:Call("styles.open.pick", state, ctx)
        return { row and _piece(row, row.isOwned) }   -- exception(nullable): nothing picked
    end,
})

-- Collected or not, then how to get it, a line for each way.
local function _howLine(how)
    local line = how.chip .. (how.chip ~= "" and "  " or "") .. how.text
    return how.meta ~= "" and line .. ", " .. how.meta or line
end
Selectors:Register("styles.open.pickDetail", {
    memoized = true,
    reads = { "account.config.scheme", "account.config.locale", "account.questCompletions",
              "session.identity.factionGroup", "session.resolvers.staticData.tick",
              "session.resolvers.catalog.tick", "session.resolvers.rep.tick",
              "session.resolvers.questStatus.tick", "session.resolvers.questLog.tick",
              "session.resolvers.achievementStatus.tick" },
    calls = { "styles.open.pick" },
    fn = function(state, ctx)
        local row = Selectors:Call("styles.open.pick", state, ctx)
        if not row then return "" end   -- exception(nullable): nothing picked
        local lines = { row.isOwned and _paint("semantic.success", _text("DECOR_STAGE_COLLECTED"):format(row.quantity, row.numPlaced))
                        or _paint("semantic.error", _text("DECOR_STAGE_NOT_COLLECTED")) }
        for i, how in ipairs(HDG.DecorHow.RowsFor(state, row)) do
            if i > C.STYLE_STAGE.UNLOCKS then break end
            lines[#lines + 1] = _howLine(how)
        end
        return table.concat(lines, "\n")
    end,
})
Selectors:Register("styles.open.isPickListed", {
    reads = { "session.ui.styles.detail.selectedItemID" },
    calls = { "shopping.activeListItemIDs" },
    fn = function(state, ctx)
        local itemID = state.session.ui.styles.detail.selectedItemID
        return itemID ~= nil and Selectors:Call("shopping.activeListItemIDs", state, ctx)[itemID] == true
    end,
})

-- ===== The sizes =============================================================

-- The box along the foot takes its room only while a piece is picked.
Selectors:Register("styles.gridRows", {
    calls = { "styles.open.hasPick" },
    fn = function(state, ctx) return { "fill", Selectors:Call("styles.open.hasPick", state, ctx) and C.STYLE_STAGE.PICK or 0 } end,
})
