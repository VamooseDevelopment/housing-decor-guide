-- HDGR_Selectors_DecorStage.lua
-- ============================================================================
-- What the Decor screen shows round its large picture: the facts beside the model, the
-- "How to get it" plaque under it, the wall and the "Where to get them" plaque while
-- several are selected, the strip along the foot of Full view, and the sizes all of
-- them take. The list and its filters are HDGR_Selectors_Decor.lua.

HDG = HDG or {}
local Selectors = HDG.Selectors
local C = HDG.Constants

local function _cc(token) return HDG.Theme:ColorCode(token) end
local function _paint(token, text) return _cc(token) .. text .. "|r" end

-- ===== View switches ==========================================================

Selectors:Register("decor.isFullView", {
    reads = {"session.ui.decor.fullView"},
    fn = function(state, ctx) return state.session.ui.decor.fullView end,
})
-- The sidebar gives way to it (windows.main.slotVisible).
Selectors:Register("nav.isShown", {
    calls = {"decor.isFullView"},
    fn = function(state, ctx) return not Selectors:Call("decor.isFullView", state, ctx) end,
})
Selectors:Register("decor.isBackgroundOpen", {
    reads = {"session.ui.decor.backgroundOpen"},
    fn = function(state, ctx) return state.session.ui.decor.backgroundOpen end,
})
Selectors:Register("decor.isNoteOpen", {
    reads = {"session.ui.decor.noteOpen"},
    calls = {"decor.showPiecePlaque"},
    fn = function(state, ctx)
        return state.session.ui.decor.noteOpen and Selectors:Call("decor.showPiecePlaque", state, ctx)
    end,
})
-- The player's note on one line, where its box opens, while the box is shut; "" without one.
Selectors:Register("decor.noteLine", {
    reads = {"account.config.scheme", "account.config.locale"},
    calls = {"decor.selectedItem.note"},
    fn = function(state, ctx)
        local text = HDG.Format.OneLine(Selectors:Call("decor.selectedItem.note", state, ctx))
        if text == "" then return "" end
        return _paint("semantic.accent", HDG.Locale:Get("DECOR_NOTE_LINE")) .. " " .. text
    end,
})
Selectors:Register("decor.showNoteLine", {
    calls = {"decor.showPiecePlaque", "decor.isNoteOpen", "decor.noteLine"},
    fn = function(state, ctx)
        return Selectors:Call("decor.showPiecePlaque", state, ctx)
            and not Selectors:Call("decor.isNoteOpen", state, ctx)
            and Selectors:Call("decor.noteLine", state, ctx) ~= ""
    end,
})
-- The rows of the plaque folded away; kept between sessions.
Selectors:Register("decor.isHowFolded", {
    reads = {"account.ui.decor.howFolded"},
    fn = function(state, ctx) return state.account.ui.decor.howFolded end,
})
for _, mode in ipairs({ "names", "pictures" }) do
    Selectors:Register("decor.isListMode_" .. mode, {
        reads = {"account.ui.decor.listMode"},
        fn = function(state, ctx) return state.account.ui.decor.listMode == mode end,
    })
end

-- Which of the stage's three faces shows: one piece, several, or Full view.
Selectors:Register("decor.showPiecePlaque", {
    calls = {"decor.hasSelectedItem", "decor.hasManyPicks", "decor.isFullView"},
    fn = function(state, ctx)
        return Selectors:Call("decor.hasSelectedItem", state, ctx)
            and not Selectors:Call("decor.hasManyPicks", state, ctx)
            and not Selectors:Call("decor.isFullView", state, ctx)
    end,
})

-- The list and its filters: every face but Full view.
Selectors:Register("decor.showSide", {
    calls = {"decor.showDecorDetail", "decor.isFullView"},
    fn = function(state, ctx)
        return Selectors:Call("decor.showDecorDetail", state, ctx) and not Selectors:Call("decor.isFullView", state, ctx)
    end,
})
Selectors:Register("decor.showFilterBar", {
    calls = {"decor.showSide", "decor.filterSet"},
    fn = function(state, ctx)
        return Selectors:Call("decor.showSide", state, ctx) and Selectors:Call("decor.filterSet", state, ctx) ~= nil
    end,
})
-- Full view's own + Shopping list: the plaque that carries it is put away there.
Selectors:Register("decor.showNameCart", {
    calls = {"decor.isFullView", "decor.hasSelectedItem"},
    fn = function(state, ctx)
        return Selectors:Call("decor.isFullView", state, ctx) and Selectors:Call("decor.hasSelectedItem", state, ctx)
    end,
})
Selectors:Register("decor.showWall", {
    calls = {"decor.showSide", "decor.hasManyPicks"},
    fn = function(state, ctx)
        return Selectors:Call("decor.showSide", state, ctx) and Selectors:Call("decor.hasManyPicks", state, ctx)
    end,
})
Selectors:Register("decor.showPlaque", {
    calls = {"decor.showSide", "decor.hasSelectedItem"},
    fn = function(state, ctx)
        return Selectors:Call("decor.showSide", state, ctx) and Selectors:Call("decor.hasSelectedItem", state, ctx)
    end,
})
Selectors:Register("decor.showHowRows", {
    calls = {"decor.showPiecePlaque", "decor.isHowFolded"},
    fn = function(state, ctx)
        return Selectors:Call("decor.showPiecePlaque", state, ctx) and not Selectors:Call("decor.isHowFolded", state, ctx)
    end,
})
Selectors:Register("decor.showPicksQueue", {
    calls = {"decor.showWall", "decor.hasPickedCraft"},
    fn = function(state, ctx)
        return Selectors:Call("decor.showWall", state, ctx) and Selectors:Call("decor.hasPickedCraft", state, ctx)
    end,
})
-- What stands in for the list while there is none to show.
Selectors:Register("decor.showLoading", {
    calls = {"decor.showSide", "catalog.isLoading"},
    fn = function(state, ctx)
        return Selectors:Call("decor.showSide", state, ctx) and Selectors:Call("catalog.isLoading", state, ctx)
    end,
})
Selectors:Register("decor.showError", {
    calls = {"decor.showSide", "catalog.isError"},
    fn = function(state, ctx)
        return Selectors:Call("decor.showSide", state, ctx) and Selectors:Call("catalog.isError", state, ctx)
    end,
})
-- The facts stand down for the wall's pictures; Full view needs a piece to show.
Selectors:Register("decor.showFacts", {
    calls = {"decor.hasSelectedItem", "decor.hasManyPicks"},
    fn = function(state, ctx)
        return Selectors:Call("decor.hasSelectedItem", state, ctx) and not Selectors:Call("decor.hasManyPicks", state, ctx)
    end,
})
for _, mode in ipairs({ "names", "pictures" }) do
    Selectors:Register("decor.showList_" .. mode, {
        calls = {"decor.showDecorBrowser", "decor.isListMode_" .. mode},
        fn = function(state, ctx)
            return Selectors:Call("decor.showDecorBrowser", state, ctx)
                and Selectors:Call("decor.isListMode_" .. mode, state, ctx)
        end,
    })
end

-- ===== The large picture ======================================================

-- Nothing while several are selected: the wall draws them.
Selectors:Register("decor.stage.modelItemID", {
    calls = {"decor.selectedItemID", "decor.hasManyPicks"},
    fn = function(state, ctx)
        if Selectors:Call("decor.hasManyPicks", state, ctx) then return nil end
        return Selectors:Call("decor.selectedItemID", state, ctx)
    end,
})
-- The backgrounds to choose from: { value, text, isChosen }.
Selectors:Register("decor.backgroundChoices", {
    memoized = true,
    calls = {"decor.previewBgMenuItems", "decor.previewBg"},
    fn = function(state, ctx)
        local out, chosen = {}, Selectors:Call("decor.previewBg", state, ctx)
        for i, bg in ipairs(Selectors:Call("decor.previewBgMenuItems", state, ctx)) do
            out[i] = { value = bg.value, text = bg.text, isChosen = bg.value == chosen }
        end
        return out
    end,
})
Selectors:Register("decor.stage.fullViewText", {
    reads = {"account.config.locale"},
    calls = {"decor.isFullView"},
    fn = function(state, ctx)
        return HDG.Locale:Get(Selectors:Call("decor.isFullView", state, ctx) and "DECOR_FULL_VIEW_CLOSE" or "DECOR_FULL_VIEW")
    end,
})

-- ===== The facts beside the model =============================================
-- They stand on the picture, which is dark in every theme: the ondark colours.

local function _selectedRow(state, ctx)
    local id = Selectors:Call("decor.selectedItemID", state, ctx)
    return id and HDG.HousingCatalogObserver:GetRow(id)   -- exception(nullable): nothing selected, or the catalog is cold
end

local function _collectedLine(row)
    if row.isOwned then
        return _paint("ondark.success",
            HDG.Locale:Get("DECOR_STAGE_COLLECTED"):format(row.quantity, row.numPlaced))
    end
    local line = _paint("ondark.error", HDG.Locale:Get("DECOR_STAGE_NOT_COLLECTED"))
    if row.bonusXpLabel then line = line .. "  " .. _paint("ondark.success", row.bonusXpLabel) end   -- exception(nullable): some decor gives no house XP
    return line
end

local function _kindLine(row)
    local parts = {}
    if row.categoryLabel ~= "" then parts[1] = row.categoryLabel end
    if row.sizeLabel and row.sizeLabel ~= "" then parts[#parts + 1] = row.sizeLabel end   -- exception(nullable): the catalog gives some decor no size
    if row.isUniqueTrophy then parts[#parts + 1] = HDG.Locale:Get("DECOR_STAGE_TROPHY") end
    return table.concat(parts, ", ")
end

-- Two lines under the name, clear of a wide model: what the piece is, then where it is from
-- and its tags. Best first's "misses" note goes last, on a line it may have to share.
local FACT_LINES = {
    { "decor.selectedItem.headerExpansion", "decor.selectedItem.acquiredLabel", "decor.selectedItem.tagsLabel" },
    { "decor.selectedItem.fitNote" },
}
local FACT_GAP = "    "

local function _join(parts, sep)
    local said = {}
    for _, part in ipairs(parts) do
        if part ~= "" then said[#said + 1] = part end   -- one with nothing to say is left out
    end
    return table.concat(said, sep)
end

Selectors:Register("decor.stage.facts", {
    reads = {"account.config.scheme", "account.config.locale", "session.resolvers.catalog.tick"},
    calls = {"decor.selectedItemID", "decor.selectedItem.headerExpansion", "decor.selectedItem.tagsLabel",
             "decor.selectedItem.acquiredLabel", "decor.selectedItem.fitNote"},
    fn = function(state, ctx)
        local row = _selectedRow(state, ctx)
        if not row then return "" end   -- exception(nullable): nothing selected
        local lines = { _join({ _collectedLine(row), _kindLine(row), row.placementLabel }, FACT_GAP) }
        for i, names in ipairs(FACT_LINES) do
            local parts = {}
            for n, name in ipairs(names) do parts[n] = Selectors:Call(name, state, ctx) end
            lines[i + 1] = _join(parts, FACT_GAP)
        end
        return _join(lines, "\n")
    end,
})
Selectors:Register("decor.stage.title", {
    reads = {"account.config.locale"},
    calls = {"decor.selectedItem", "decor.hasManyPicks", "decor.picksTitle"},
    fn = function(state, ctx)
        if Selectors:Call("decor.hasManyPicks", state, ctx) then return Selectors:Call("decor.picksTitle", state, ctx) end
        local item = Selectors:Call("decor.selectedItem", state, ctx)
        return item and item.name or HDG.Locale:Get("DECOR_CLICK_AN_ITEM")   -- exception(nullable): nothing selected
    end,
})

-- ===== How to get it: one piece ===============================================
-- A row: { key, chip, text, link, meta, buttons }. `text` and `meta` are painted
-- strings; `link` = { kind = "vendor" | "achievement", id } makes the text a link;
-- `buttons` names the row's buttons (Controller_DecorStage draws them), and `vendor` is
-- what Waypoint and Map act on. `kind`: its Constants.SOURCE_KINDS key, `side`: its vendor's.

-- Each vendor once. The catalog can list one vendor under two zone names; the row whose
-- zone is where VendorAugment puts the vendor wins.
local function _vendorsOf(row)
    local Aug, out, at = HDG.StaticData.VendorAugment, {}, {}
    for _, v in ipairs(row.vendors) do
        local npcID = Aug:ResolveName(v.name, v.zone)
        local meta  = npcID and Aug:Get(npcID)   -- exception(nullable): a vendor VendorAugment cannot resolve has no location
        local entry = { npcID = npcID, name = v.name, zone = v.zone, cost = v.cost }
        if meta then
            entry.mapID, entry.x, entry.y, entry.side, entry.note = meta.mapID, meta.x, meta.y, meta.faction, meta.note
            entry.mappable = HDG.VendorRank.HasLocation(meta.mapID, meta.x, meta.y)
        end
        local seen = npcID and at[npcID]
        if not seen then
            out[#out + 1] = entry
            if npcID then at[npcID] = #out end
        elseif meta.zone == v.zone then
            out[seen] = entry
        end
    end
    return out
end

-- Map's own choice first (your side's, with a location), then by name.
local function _rankVendors(vendors, row, faction)
    local best = HDG.VendorRank.MapVendor(row.vendors, faction)
    table.sort(vendors, function(a, b)
        local fa = best ~= nil and a.name == best.name and a.zone == best.zone   -- exception(nullable): no vendor has a location
        local fb = best ~= nil and b.name == best.name and b.zone == best.zone
        if fa ~= fb then return fa end
        if a.name ~= b.name then return a.name < b.name end
        return a.zone < b.zone
    end)
    return vendors
end

local function _vendorRow(v)
    local link = v.npcID and { kind = "vendor", id = v.npcID }   -- exception(nullable): an unresolved vendor has no page to open
    return {
        key     = "vendor:" .. v.name .. ":" .. v.zone,
        kind    = "VENDOR",
        side    = v.side,
        chip    = HDG.Theme:SourceChip("VENDOR"),
        text    = link and _paint("semantic.accent", v.name) or v.name,
        plain   = v.name,
        link    = link or nil,
        meta    = v.mappable and v.zone or (v.zone ~= "" and v.zone .. ", " or "") .. HDG.Locale:Get("VENDOR_LOC_UNKNOWN"),
        vendor  = v.mappable and v or nil,
        buttons = v.mappable and { "waypoint", "map" } or {},
    }
end

local function _doneText(state, row, tag)
    local rec
    if tag.kind == "QUEST" then rec = HDG.Requirements.RecordedCompletion(state, row.questID) end
    local done = HDG.Locale:Get("DECOR_HOW_DONE")
    if rec then done = done .. ": " .. HDG.Format.ClassColorName(rec.name, rec.class) end   -- exception(nullable): finished where HDG was not watching
    return "|A:common-icon-checkmark:14:14|a " .. _paint("semantic.success", done)
end

-- Where the player stands with one source tag, painted; "" when nothing can be said.
local function _standText(state, row, tag)
    local stands, progress = HDG.Requirements.State(row, tag)
    if stands == "met" then return _doneText(state, row, tag) end
    local suffix = HDG.Format.ComposeRepProgressSuffix(progress)   -- exception(nullable): only a reputation has progress
    if suffix then return suffix end
    if stands == "needed" then return _paint("semantic.error", HDG.Locale:Get("DECOR_HOW_NOT_DONE")) end
    return ""
end

-- One source tag as a row. A tag with no words of its own reads as the catalog's name
-- for the source when it is the piece's main one, else as its kind.
local function _tagRow(state, row, tag, i, hasSteps)
    local kind = C.SOURCE_KIND_BY_KEY[tag.kind]
    local named = row.sourceType == kind.donorCode and row.sourceName ~= "" and row.sourceName
    local text = tag.text or named or kind.label   -- exception(nullable): only some kinds carry words
    local link = tag.kind == "ACH" and row.achievementID and { kind = "achievement", id = row.achievementID } or nil   -- exception(nullable): an achievement named without an ID has nothing to open
    local prefix = tag.factionPrefix and tag.factionPrefix .. " " or ""   -- exception(nullable): one side's sources only
    return {
        key     = "tag:" .. i,
        kind    = tag.kind,
        chip    = HDG.Theme:SourceChip(tag.kind, false, tag.chip),
        text    = prefix .. (link and _paint("semantic.accent", text) or text),
        plain   = text,
        link    = link,
        meta    = _standText(state, row, tag),
        buttons = tag.kind == "QUEST" and hasSteps and { "steps" } or {},
    }
end

local function _addTagRows(out, state, row, hasSteps)
    for i, tag in ipairs(row.sourceTags) do
        if tag.kind ~= "VENDOR" and tag.kind ~= "CRAFT" and tag.kind ~= "UNKN" then
            out[#out + 1] = _tagRow(state, row, tag, i, hasSteps)
        end
    end
end

-- The recipe: what makes the piece, and where the recipe comes from.
local function _addCraftRows(out, state, ctx, item)
    if not Selectors:Call("decor.selectedItemIsCraftable", state, ctx) then return end
    local recipe = Selectors:Call("recipes.db", state, ctx)[item.itemID]
    local named = item.sourceType == C.SOURCE_KIND_BY_KEY.CRAFT.donorCode and item.sourceName ~= "" and item.sourceName
    local text = named or (recipe and recipe.profession) or HDG.Locale:Get("DECOR_HOW_RECIPE")   -- exception(nullable): a captured recipe can lack its profession
    out[#out + 1] = {
        key = "craft", chip = HDG.Theme:SourceChip("CRAFT"), text = text, plain = text,
        meta = "", buttons = { "queue" },
    }
    local from = Selectors:Call("decor.selectedItem.recipeSource", state, ctx)
    if from ~= "" then out[#out + 1] = { key = "recipe", chip = "", text = from, plain = from, meta = "", buttons = {} } end
end

-- A line with no source chip: a vendor's condition, the fortunes tracker's two.
local function _addWords(out, key, text, token)
    if text == "" then return end
    out[#out + 1] = { key = key, chip = "", text = token and _paint(token, text) or text, plain = text, meta = "", buttons = {} }
end

-- The same for any decor, for a screen with a few lines to say it in: its sources, its
-- recipe by name, its vendors.
HDG.DecorHow = HDG.DecorHow or {}
function HDG.DecorHow.RowsFor(state, row)
    local out = {}
    _addTagRows(out, state, row, false)
    for i, tag in ipairs(row.sourceTags) do
        if tag.kind == "CRAFT" then out[#out + 1] = _tagRow(state, row, tag, i, false) end
    end
    for _, v in ipairs(_rankVendors(_vendorsOf(row), row, state.session.identity.factionGroup)) do
        out[#out + 1] = _vendorRow(v)
    end
    if #out == 0 then _addWords(out, "unknown", HDG.Locale:Get("DECOR_HOW_UNKNOWN")) end
    return out
end

Selectors:Register("decor.stage.howRows", {
    memoized = true,
    reads = {"account.config.scheme", "account.config.locale", "account.questCompletions",
             "session.identity.factionGroup", "session.resolvers.staticData.tick",
             "session.resolvers.catalog.tick", "session.resolvers.rep.tick",
             "session.resolvers.questStatus.tick", "session.resolvers.questLog.tick",
             "session.resolvers.achievementStatus.tick"},
    calls = {"decor.selectedItem", "decor.selectedItemID", "decor.selectedItemIsCraftable", "recipes.db",
             "decor.selectedItem.recipeSource", "decor.selectedItem.vendorNote", "decorQuests.decorTabHasSteps",
             "decor.fortune.visible", "decor.fortune.header", "decor.fortune.cells"},
    fn = function(state, ctx)
        local item, row = Selectors:Call("decor.selectedItem", state, ctx), _selectedRow(state, ctx)
        local out = {}
        if not item then return out end   -- exception(nullable): nothing selected
        _addTagRows(out, state, row, Selectors:Call("decorQuests.decorTabHasSteps", state, ctx))
        _addCraftRows(out, state, ctx, item)
        for _, v in ipairs(_rankVendors(_vendorsOf(row), row, state.session.identity.factionGroup)) do
            out[#out + 1] = _vendorRow(v)
        end
        _addWords(out, "note", Selectors:Call("decor.selectedItem.vendorNote", state, ctx), "semantic.warning")
        if Selectors:Call("decor.fortune.visible", state, ctx) then
            _addWords(out, "fortune", Selectors:Call("decor.fortune.header", state, ctx))
            _addWords(out, "fortuneCells", Selectors:Call("decor.fortune.cells", state, ctx))
        end
        if #out == 0 then _addWords(out, "unknown", HDG.Locale:Get("DECOR_HOW_UNKNOWN")) end
        return out
    end,
})

-- "How to get it", and folded, the first place with it: "How to get it: Rae'ana, The
-- Waking Shores".
Selectors:Register("decor.stage.howTitle", {
    reads = {"account.config.scheme", "account.config.locale"},
    calls = {"decor.isHowFolded", "decor.stage.howRows"},
    fn = function(state, ctx)
        local title = HDG.Locale:Get("DECOR_HOW_TITLE")
        if not Selectors:Call("decor.isHowFolded", state, ctx) then return title end
        local rows = Selectors:Call("decor.stage.howRows", state, ctx)
        local first = rows[1]
        for _, row in ipairs(rows) do
            if row.vendor then first = row break end
        end
        if not first then return title end   -- exception(nullable): nothing selected
        local text = first.vendor and first.plain .. ", " .. first.meta or first.plain
        return title .. ": " .. _paint("text.primary", text)
    end,
})
Selectors:Register("decor.stage.foldText", {
    reads = {"account.config.locale"},
    calls = {"decor.isHowFolded"},
    fn = function(state, ctx)
        return HDG.Locale:Get(Selectors:Call("decor.isHowFolded", state, ctx) and "DECOR_HOW_SHOW" or "DECOR_HOW_HIDE")
    end,
})
-- The plaque's heading and price, for one piece or several.
Selectors:Register("decor.plaque.title", {
    reads = {"account.config.locale"},
    calls = {"decor.hasManyPicks", "decor.stage.howTitle"},
    fn = function(state, ctx)
        if Selectors:Call("decor.hasManyPicks", state, ctx) then return HDG.Locale:Get("DECOR_WHERE_TITLE") end
        return Selectors:Call("decor.stage.howTitle", state, ctx)
    end,
})
Selectors:Register("decor.plaque.priceText", {
    calls = {"decor.hasManyPicks", "decor.stage.priceText", "decor.wall.priceText"},
    fn = function(state, ctx)
        local many = Selectors:Call("decor.hasManyPicks", state, ctx)
        return Selectors:Call(many and "decor.wall.priceText" or "decor.stage.priceText", state, ctx)
    end,
})
Selectors:Register("decor.stage.priceText", {
    reads = {"session.resolvers.catalog.tick", "session.itemNames.names"},
    calls = {"decor.selectedItemID"},
    fn = function(state, ctx)
        local row = _selectedRow(state, ctx)
        return row and row.costLine or ""   -- exception(nullable): nothing selected
    end,
})

-- ===== On the shopping list ===================================================

local function _allListed(state, ctx)
    local listed = Selectors:Call("shopping.activeListItemIDs", state, ctx)
    local itemIDs = Selectors:Call("decor.pickedItemIDs", state, ctx)
    for _, itemID in ipairs(itemIDs) do
        if not listed[itemID] then return false end
    end
    return #itemIDs > 0
end
Selectors:Register("decor.isOnShoppingList", {
    calls = {"shopping.activeListItemIDs", "decor.pickedItemIDs"},
    fn = _allListed,
})
local function _forPicks(text, state, ctx)
    if not Selectors:Call("decor.hasManyPicks", state, ctx) then return text end
    return ("%s (%d)"):format(text, #Selectors:Call("decor.pickedItemIDs", state, ctx))
end
-- What a click does: one decor gets another copy each time, so it always offers that. Several
-- get one each of what is missing, so once all of them are on the list there is nothing to add.
Selectors:Register("decor.stage.cartText", {
    reads = {"account.config.locale"},
    calls = {"decor.isOnShoppingList", "decor.pickedItemIDs", "decor.hasManyPicks"},
    fn = function(state, ctx)
        local isDone = Selectors:Call("decor.hasManyPicks", state, ctx) and Selectors:Call("decor.isOnShoppingList", state, ctx)
        return _forPicks(HDG.Locale:Get(isDone and "DECOR_ON_SHOPPING" or "COMMON_ADD_SHOPPING"), state, ctx)
    end,
})
-- Everything selected is on the Wishlist: the button is lit, and takes it off.
Selectors:Register("decor.isOnWishlist", {
    reads = {"account.wishlist"},
    calls = {"decor.pickedItemIDs"},
    fn = function(state, ctx)
        local itemIDs = Selectors:Call("decor.pickedItemIDs", state, ctx)
        for _, itemID in ipairs(itemIDs) do
            if not state.account.wishlist[itemID] then return false end
        end
        return #itemIDs > 0
    end,
})
Selectors:Register("decor.stage.wishText", {
    reads = {"account.config.locale"},
    calls = {"decor.isOnWishlist", "decor.pickedItemIDs", "decor.hasManyPicks"},
    fn = function(state, ctx)
        local on = Selectors:Call("decor.isOnWishlist", state, ctx)
        return _forPicks(HDG.Locale:Get(on and "WISHLIST_ON" or "WISHLIST_ADD"), state, ctx)
    end,
})
Selectors:Register("decor.stage.favoriteText", {
    calls = {"decor.favoriteButtonText", "decor.pickedItemIDs", "decor.hasManyPicks"},
    fn = function(state, ctx) return _forPicks(Selectors:Call("decor.favoriteButtonText", state, ctx), state, ctx) end,
})
Selectors:Register("decor.stage.tagsText", {
    reads = {"account.config.locale"},
    calls = {"decor.pickedItemIDs", "decor.hasManyPicks"},
    fn = function(state, ctx) return _forPicks(HDG.Locale:Get("DECOR_MY_TAGS_BTN"), state, ctx) end,
})
Selectors:Register("decor.stage.wowheadUrl", {
    calls = {"decor.selectedItemID"},
    fn = function(state, ctx)
        local id = Selectors:Call("decor.selectedItemID", state, ctx)
        return id and ("https://www.wowhead.com/item=%d?utm_source=hdg"):format(id) or ""   -- exception(nullable): nothing selected
    end,
})

-- ===== Several selected: the wall and where to get them =======================

Selectors:Register("decor.wall.items", {
    memoized = true,
    calls = {"decor.pickRows"},
    fn = function(state, ctx)
        local out = {}
        for i, row in ipairs(Selectors:Call("decor.pickRows", state, ctx)) do
            if i > C.DECOR_STAGE.WALL_MAX then break end
            out[i] = row
        end
        return out
    end,
})
-- Pictures across: two for up to four, three for up to nine, else four.
Selectors:Register("decor.wall.columns", {
    calls = {"decor.wall.items"},
    fn = function(state, ctx)
        local n = #Selectors:Call("decor.wall.items", state, ctx)
        return n <= 4 and 2 or n <= 9 and 3 or 4
    end,
})

-- The place a piece is filed under: its map vendor, else its main source in words.
local function _placeOf(row, faction)
    local v = _rankVendors(_vendorsOf(row), row, faction)[1]
    if v then return "vendor:" .. (v.npcID or v.name), v, v.name end   -- exception(nullable): an unresolved vendor has no npcID
    local kind = C.SOURCE_KIND_BY_DONOR[row.sourceType]
    local text = row.sourceName ~= "" and row.sourceName or (kind and kind.label)   -- exception(nullable): a source type no kind lists
    if not kind or kind.key == "UNKN" then return "unknown", nil, HDG.Locale:Get("DECOR_WHERE_UNKNOWN") end
    return "source:" .. text, nil, text
end

local function _placeRow(place)
    local v = place.vendor
    local row = v and _vendorRow(v) or { text = place.text, plain = place.text, meta = "", buttons = {} }
    row.key  = place.key
    row.chip = HDG.Locale:Get("DECOR_WHERE_COUNT"):format(place.count)
    return row
end

-- One row per place, the one with most of them first.
Selectors:Register("decor.wall.placeRows", {
    memoized = true,
    reads = {"account.config.scheme", "account.config.locale", "session.identity.factionGroup",
             "session.resolvers.staticData.tick", "session.resolvers.catalog.tick"},
    calls = {"decor.pickedItemIDs"},
    fn = function(state, ctx)
        local places, byKey = {}, {}
        for _, itemID in ipairs(Selectors:Call("decor.pickedItemIDs", state, ctx)) do
            local row = HDG.HousingCatalogObserver:GetRow(itemID)
            if row then   -- exception(nullable): the catalog is cold
                local key, vendor, text = _placeOf(row, state.session.identity.factionGroup)
                local place = byKey[key]
                if not place then
                    place = { key = key, vendor = vendor, text = text, count = 0 }
                    byKey[key], places[#places + 1] = place, place
                end
                place.count = place.count + 1
            end
        end
        table.sort(places, function(a, b)
            if a.count ~= b.count then return a.count > b.count end
            return a.key < b.key
        end)
        for i, place in ipairs(places) do places[i] = _placeRow(place) end
        return places
    end,
})

-- What they cost together, a sum per currency: gold first, then by name.
Selectors:Register("decor.wall.priceText", {
    memoized = true,
    reads = {"session.resolvers.catalog.tick", "session.itemNames.names"},
    calls = {"decor.pickedItemIDs"},
    fn = function(state, ctx)
        local sums, order = {}, {}
        for _, itemID in ipairs(Selectors:Call("decor.pickedItemIDs", state, ctx)) do
            local row = HDG.HousingCatalogObserver:GetRow(itemID)
            for _, e in ipairs(row and row.costEntries or {}) do   -- exception(nullable): the catalog is cold
                local key = HDG.Format.CostKey(e)
                if not sums[key] then
                    sums[key], order[#order + 1] = { total = 0, entry = e }, key
                end
                sums[key].total = sums[key].total + e.amount
            end
        end
        table.sort(order, function(a, b)
            local ga, gb = sums[a].entry.currencyID == C.CURRENCY_GOLD, sums[b].entry.currencyID == C.CURRENCY_GOLD
            if ga ~= gb then return ga end
            return a < b
        end)
        for i, key in ipairs(order) do order[i] = HDG.Format.FormatCost(sums[key].total, sums[key].entry) end
        return table.concat(order, "  ")
    end,
})

-- ===== Full view's strip ======================================================

-- The shown piece with its neighbours in the list, as many as the strip holds.
Selectors:Register("decor.showStrip", {
    calls = {"decor.showDecorDetail", "decor.isFullView"},
    fn = function(state, ctx)
        return Selectors:Call("decor.showDecorDetail", state, ctx) and Selectors:Call("decor.isFullView", state, ctx)
    end,
})
Selectors:Register("decor.strip.items", {
    memoized = true,
    calls = {"decor.items", "decor.selectedVariantKey", "decor.showStrip"},
    fn = function(state, ctx)
        if not Selectors:Call("decor.showStrip", state, ctx) then return {} end
        local key = Selectors:Call("decor.selectedVariantKey", state, ctx)
        return HDG.ListWalk.Around(Selectors:Call("decor.items", state, ctx), C.DECOR_STAGE.STRIP_COUNT,
            function(row) return row.variantKey == key end,
            function(row, isShown)
                return { itemID = row.itemID, variantKey = row.variantKey, name = row.name, isShown = isShown }
            end)
    end,
})

-- ===== The sizes ==============================================================

-- The filter bar: a row of six buttons for each six menus of the open set.
local function _barHeight(state, ctx)
    local set = Selectors:Call("decor.filterSet", state, ctx)
    if not set or Selectors:Call("decor.isFullView", state, ctx) then return 0 end   -- exception(nullable): no set open
    local rows = math.ceil(#HDG.DecorFilters.MenusOfSet[set] / C.DECOR_FILTER_BAR_COLUMNS)
    return rows * C.DECOR_STAGE.BAR_ROW + C.DECOR_STAGE.BAR_PAD
end

-- Rows the plaque shows at once; past it, its list scrolls.
local function _plaqueRows(state, ctx)
    if Selectors:Call("decor.hasManyPicks", state, ctx) then
        return math.min(#Selectors:Call("decor.wall.placeRows", state, ctx), C.DECOR_STAGE.PLAQUE_MAX_ROWS)
    end
    if Selectors:Call("decor.isHowFolded", state, ctx) then return 0 end
    return math.min(#Selectors:Call("decor.stage.howRows", state, ctx), C.DECOR_STAGE.PLAQUE_MAX_ROWS)
end

local function _plaqueHeight(state, ctx)
    local S = C.DECOR_STAGE
    if Selectors:Call("decor.isFullView", state, ctx) then return S.STRIP_HEIGHT end
    if not Selectors:Call("decor.hasSelectedItem", state, ctx) then return 0 end
    local h = S.PLAQUE_PAD + _plaqueRows(state, ctx) * S.PLAQUE_ROW
    if Selectors:Call("decor.isNoteOpen", state, ctx) then return h + S.NOTE_HEIGHT end
    if Selectors:Call("decor.showNoteLine", state, ctx) then return h + S.NOTE_LINE end
    return h
end

-- Where the model stands: under the name, over the plaque or the strip, with its camera
-- buttons between.
Selectors:Register("decor.stage.sceneEdges", {
    memoized = true,
    calls = {"decor.isFullView", "decor.hasSelectedItem", "decor.hasManyPicks",
             "decor.isHowFolded", "decor.isNoteOpen", "decor.showNoteLine", "decor.stage.howRows", "decor.wall.placeRows"},
    fn = function(state, ctx)
        local S = C.DECOR_STAGE
        local foot = math.max(_plaqueHeight(state, ctx), S.SCENE_FOOT)
        return { top = S.SCENE_TOP, bottom = foot + S.CAMERA_ROOM, controls = foot + S.CAMERA_GAP }
    end,
})

Selectors:Register("decor.gridRows", {
    calls = {"pets.isMode", "pets.barHeight", "pets.footHeight",
             "decor.filterSet", "decor.isFullView", "decor.hasSelectedItem", "decor.hasManyPicks",
             "decor.isHowFolded", "decor.isNoteOpen", "decor.showNoteLine", "decor.stage.howRows", "decor.wall.placeRows"},
    fn = function(state, ctx)
        if Selectors:Call("pets.isMode", state, ctx) then
            return { Selectors:Call("pets.barHeight", state, ctx), "fill", Selectors:Call("pets.footHeight", state, ctx) }
        end
        return { _barHeight(state, ctx), "fill", _plaqueHeight(state, ctx) }
    end,
})
Selectors:Register("decor.gridColumns", {
    calls = {"decor.isFullView"},
    fn = function(state, ctx)
        return { Selectors:Call("decor.isFullView", state, ctx) and 0 or C.DECOR_STAGE.LIST_WIDTH, "fill" }
    end,
})
