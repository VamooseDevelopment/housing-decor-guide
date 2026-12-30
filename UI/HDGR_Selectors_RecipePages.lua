-- HDGR_Selectors_RecipePages.lua
-- ============================================================================
-- Recipe Sources' two pages, and the box along the foot of each.
--   the recipe    its decor on the floor of a room, its reagents; the box: where it is
--                 learned, what that costs, what it asks for
--   the teacher   what they teach, in pictures; the box: the picked recipe
-- Recipes and teachers are HDGR_Selectors_RecipeSources.lua's; the filters and the lists
-- HDGR_Selectors_RecipeFilters.lua.

HDG = HDG or {}
local Selectors = HDG.Selectors
local C  = HDG.Constants
local P  = C.RECIPE_STAGE
local RF = HDG.RecipeFilters
local RM = HDG.RecipeModels

local UI_PATH = "session.ui.recipeSources"
local TICK    = "|A:common-icon-checkmark:14:14|a "

local function _text(key) return HDG.Locale:Get(key) end
local function _paint(token, text) return HDG.Theme:ColorCode(token) .. text .. "|r" end

-- A selector of the picked recipe (or teacher), and what it says while there is none.
local function _registerOf(source, name, spec, blank)
    local calls = { source }
    for _, call in ipairs(spec.calls or {}) do calls[#calls + 1] = call end   -- exception(optional): most need only what is picked
    Selectors:Register(name, {
        memoized = spec.memoized, reads = spec.reads, calls = calls,
        fn = function(state, ctx)
            local picked = Selectors:Call(source, state, ctx)
            if not picked then return blank end   -- exception(nullable): nothing picked yet
            return spec.fn(picked, state, ctx)
        end,
    })
end
local function _ofRecipe(name, blank, spec) _registerOf("recipeSources.selectedRecipe", "recipeSources.recipe." .. name, spec, blank) end
local function _ofTeacher(name, blank, spec) _registerOf("recipeSources.selectedTeacher", "recipeSources.teacher." .. name, spec, blank) end

-- ===== What is picked =========================================================

Selectors:Register("recipeSources.selectedRecipe", {
    reads = { UI_PATH .. ".selectedItemID" },
    calls = { "recipeSources.models" },
    fn = function(state, ctx)
        local id = state.session.ui.recipeSources.selectedItemID
        return id and Selectors:Call("recipeSources.models", state, ctx).byItem[id]   -- exception(nullable): nothing picked yet
    end,
})
Selectors:Register("recipeSources.selectedTeacher", {
    reads = { UI_PATH .. ".selectedTeacherKey" },
    calls = { "recipeSources.allTeachers" },
    fn = function(state, ctx)
        local key = state.session.ui.recipeSources.selectedTeacherKey
        return key and Selectors:Call("recipeSources.allTeachers", state, ctx).byKey[key]   -- exception(nullable): nothing picked yet
    end,
})
for name, page in pairs({ showRecipe = { "recipe", "selectedRecipe" }, showTeacher = { "teacher", "selectedTeacher" } }) do
    Selectors:Register("recipeSources." .. name, {
        calls = { "recipeSources.viewMode", "recipeSources." .. page[2] },
        fn = function(state, ctx)
            return Selectors:Call("recipeSources.viewMode", state, ctx) == page[1]
                and Selectors:Call("recipeSources." .. page[2], state, ctx) ~= nil
        end,
    })
end

-- ===== Said on both pages =====================================================

-- "You know this recipe", "Known by Ann, Bob, Cat", or that nobody does. Recipes says it too.
-- `onPicture`: under a page's name, where the ground is dark in every theme.
local function _knownLine(K, itemID, onPicture)
    local ground = onPicture and "ondark" or "semantic"
    local known = RM.KnownState(K, itemID)
    if known == "you" then return TICK .. _paint(ground .. ".success", _text("RS_STATE_YOU")) end
    if known == "none" then return _paint(ground .. ".error", _text("RS_STATE_NONE")) end
    local names = {}
    for i, alt in ipairs(K.altChars[itemID]) do names[i] = onPicture and HDG.Format.ClassName(alt.name, alt.classFile) or HDG.Theme:ClassName(alt.name, alt.classFile) end
    return _paint(ground .. ".success", _text("RS_STATE_ALT")) .. " " .. table.concat(names, ", ")
end
RM.KnownLine = _knownLine

local function _recipeFacts(m)
    if not m.skill then return m.profession end   -- exception(optional): a recipe no harvest has the skill of
    return _text("RS_PROF_SKILL"):format(m.profession, m.skill)
end

local function _costLine(s)
    if s.costText == "" then return nil end
    return _paint("semantic.accent", _text("RS_COSTS")) .. " " .. s.costText
end

-- "Requires Dream Wardens Renown 8  you have 5", green once it is met.
local function _repLine(s)
    if not s.factionID then return nil end   -- exception(nullable): most sources ask for no reputation
    local text = _text("RS_REQUIRES"):format(HDG.Requirements.RecipeRepText(s.factionID, s.minRep))
    local prog = HDG.RepObserver:GetProgress(s.factionID, s.minRep)
    if not prog then return text end   -- exception(nullable): a faction the client doesn't know
    text = text .. "  " .. HDG.Format.ComposeRepProgressSuffix(prog)
    return prog.met and _paint("semantic.success", text) or text
end

local function _whereText(place)
    if not place.zone then return _text("RS_ANYWHERE") end   -- exception(nullable): a drop names no zone
    if not place.x then return place.zoneText end            -- exception(nullable): no location recorded
    return place.zoneText .. "  " .. RM.Coords(place.x, place.y)
end

-- The map's point for a place: its pin when it has coordinates, else the zone alone.
local function _mapPoint(place, name)
    if place.mapID and place.x then
        return { mapID = place.mapID, x = place.x / 100, y = place.y / 100, name = name, zone = place.zoneText, face = "recipe" }
    end
    local mapID = place.zone and HDG.ZoneNameResolver:MapIDForName(place.zone)   -- exception(nullable): a drop names no zone; sub-zones have no uiMap
    if not mapID then return nil end
    return { mapID = mapID, name = name, zone = place.zoneText, noPin = true }
end

-- What the Waypoint and Map buttons send to HDG.Waypoints; nil greys nothing, it hides them.
local function _navOf(place, name)
    if not (place.mapID and place.x) then return nil end   -- exception(nullable): no location recorded
    return { mapID = place.mapID, x = place.x, y = place.y, name = name, zone = place.zoneText, side = place.side, face = "recipe" }
end

local WOWHEAD = "https://www.wowhead.com/%s=%d?utm_source=hdg"

-- ===== The recipe =============================================================

_ofRecipe("name", "", { fn = function(m) return m.name end })
_ofRecipe("facts", "", {
    reads = { "account.config.locale" },
    fn = function(m)
        local hex = HDG.Expansion.GetColorHex(m.expansion)   -- exception(nullable): "?" has no colour of its own
        return _recipeFacts(m) .. "    " .. (hex and hex .. m.expansion .. "|r" or m.expansion)
    end,
})
_ofRecipe("known", "", {
    reads = { "account.config.locale", "account.config.scheme" }, calls = { "recipes.knowledge" },
    fn = function(m, state, ctx) return _knownLine(Selectors:Call("recipes.knowledge", state, ctx), m.itemID, true) end,
})
_ofRecipe("wowheadUrl", nil, { fn = function(m) return WOWHEAD:format("spell", m.spellID) end })

-- ----- Its reagents -----

_ofRecipe("reagents", {}, {
    memoized = true,
    reads = { "session.resolvers.bag.tick", "session.itemNames.names", "session.resolvers.staticData.tick" },
    calls = { "recipes.craftGraph" },
    fn = function(m, state, ctx)
        local counts, out = HDG.BagObserver:GetCounts(), {}
        HDG.StaticData.Professions:VisitBasicSlots(Selectors:Call("recipes.craftGraph", state, ctx)[m.itemID], function(slot)
            local have = counts[slot.itemID] or 0   -- exception(boundary): sparse bag map
            out[#out + 1] = { itemID = slot.itemID, icon = HDG.ItemNameResolver:ResolveIcon(slot.itemID),
                              name = HDG.Format.LocalItemName(slot.itemID, slot.name),
                              have = have, need = slot.qty, isShort = have < slot.qty }
        end)
        return out
    end,
})
Selectors:Register("recipeSources.recipe.hasReagents", {
    calls = { "recipeSources.recipe.reagents" },
    fn = function(state, ctx) return #Selectors:Call("recipeSources.recipe.reagents", state, ctx) > 0 end,
})
-- What Auctionator is sent: { id, qty } per reagent the bags are short of.
Selectors:Register("recipeSources.recipe.missing", {
    memoized = true,
    calls = { "recipeSources.recipe.reagents" },
    fn = function(state, ctx)
        local out = {}
        for _, r in ipairs(Selectors:Call("recipeSources.recipe.reagents", state, ctx)) do
            if r.isShort then out[#out + 1] = { id = r.itemID, qty = r.need - r.have } end
        end
        return out
    end,
})
Selectors:Register("recipeSources.recipe.isShort", {
    calls = { "recipeSources.recipe.missing" },
    fn = function(state, ctx) return #Selectors:Call("recipeSources.recipe.missing", state, ctx) > 0 end,
})
Selectors:Register("recipeSources.recipe.reagentsState", {
    reads = { "account.config.locale", "account.config.scheme" },
    calls = { "recipeSources.recipe.missing" },
    fn = function(state, ctx)
        local n = #Selectors:Call("recipeSources.recipe.missing", state, ctx)
        if n == 0 then return _paint("semantic.success", _text("RS_REAGENTS_ALL")) end
        return _paint("semantic.error", _text("RS_REAGENTS_SHORT"):format(n))
    end,
})

-- ----- Where it is learned -----

-- Every place of every source, once: { key, place, source }, the player's faction's first.
local function _spotsOf(m)
    local mine, other, seen = {}, {}, {}
    for _, s in ipairs(m.sources) do
        for _, p in ipairs(s.places) do
            local key = s.kind .. "|" .. p.key
            local list = p.other and other or mine
            if not seen[key] then
                seen[key] = true
                list[#list + 1] = { key = key, place = p, source = s }
            end
        end
    end
    for _, spot in ipairs(other) do mine[#mine + 1] = spot end
    return mine
end
_ofRecipe("spots", {}, { memoized = true, fn = _spotsOf })

-- The place its map shows: the one clicked, else the first.
Selectors:Register("recipeSources.recipe.spot", {
    reads = { UI_PATH .. ".selectedPlaceKey" },
    calls = { "recipeSources.recipe.spots" },
    fn = function(state, ctx)
        local spots = Selectors:Call("recipeSources.recipe.spots", state, ctx)
        local key = state.session.ui.recipeSources.selectedPlaceKey
        for _, spot in ipairs(spots) do
            if spot.key == key then return spot end
        end
        return spots[1]   -- exception(nullable): a recipe with no source recorded has no place
    end,
})
local function _ofSpot(name, blank, spec) _registerOf("recipeSources.recipe.spot", "recipeSources.spot." .. name, spec, blank) end

_ofSpot("mapPoint", nil, { reads = { "session.npcNames.names" }, memoized = true,
    fn = function(spot) return _mapPoint(spot.place, RM.PlaceName(spot.place)) end })
_ofSpot("nav", nil, { reads = { "session.npcNames.names" }, memoized = true,
    fn = function(spot) return _navOf(spot.place, RM.PlaceName(spot.place)) end })
_ofSpot("isAuction", false, { fn = function(spot) return spot.source.kind == "auction" end })
-- The teacher there, when they teach more than this recipe.
_ofSpot("teacher", nil, { calls = { "recipeSources.allTeachers" }, fn = function(spot, state, ctx)
    local t = Selectors:Call("recipeSources.allTeachers", state, ctx).byKey[spot.place.key]
    return t and #t.recipes > 1 and t or nil   -- exception(nullable): the other faction's teachers are not in By Teacher
end })
_ofSpot("seeAllText", "", { reads = { "account.config.locale" }, calls = { "recipeSources.spot.teacher" }, fn = function(_, state, ctx)
    local t = Selectors:Call("recipeSources.spot.teacher", state, ctx)
    return t and _text("RS_SEE_ALL"):format(#t.recipes) or ""   -- exception(nullable): they teach this one alone
end })

-- One line per place, then what the picked one asks, wrapped and measured.
local function _spotRow(spot, picked)
    local name = RM.PlaceName(spot.place)
    return { kind = "place", key = spot.key, isPicked = spot.key == picked.key, side = spot.place.side,
             how = spot.source.label ~= name and spot.source.label or nil, name = name, where = _whereText(spot.place) }
end
local function _addLine(rows, width, text)
    if not text then return end   -- exception(nullable): most places ask only some of these
    rows[#rows + 1] = { kind = "line", key = "line:" .. text, text = text, lines = HDG.TextMeasure:Lines("body", width, text) }
end
local function _addSpotLines(rows, width, m, spot)
    local s, place = spot.source, spot.place
    local note = s.notes or m.notes   -- exception(optional): most recipes carry no note
    if place.note and not (note and note:find(place.note, 1, true)) then _addLine(rows, width, place.note) end
    _addLine(rows, width, _costLine(s))
    _addLine(rows, width, _repLine(s))
    _addLine(rows, width, note)
end

_ofRecipe("whereRows", {}, {
    memoized = true,
    reads = { "account.config.locale", "account.config.scheme", "session.npcNames.names", "session.itemNames.names",
              "session.resolvers.rep.tick", "session.resolvers.fonts.tick" },
    calls = { "recipeSources.recipe.spots", "recipeSources.recipe.spot", "recipeSources.spot.mapPoint" },
    fn = function(m, state, ctx)
        local rows, picked = {}, Selectors:Call("recipeSources.recipe.spot", state, ctx)
        if not picked then
            _addLine(rows, P.TEXT_WIDTH_NO_MAP, _text("RS_NO_SOURCE"))
            _addLine(rows, P.TEXT_WIDTH_NO_MAP, m.notes)
            return rows
        end
        for _, spot in ipairs(Selectors:Call("recipeSources.recipe.spots", state, ctx)) do rows[#rows + 1] = _spotRow(spot, picked) end
        local hasMap = Selectors:Call("recipeSources.spot.mapPoint", state, ctx) ~= nil
        _addSpotLines(rows, hasMap and P.TEXT_WIDTH or P.TEXT_WIDTH_NO_MAP, m, picked)
        return rows
    end,
})

-- "Trainer: Tzu'kal  Silvermoon City 43.1, 55.6", for the folded box.
_ofRecipe("foldedText", "", {
    reads = { "account.config.locale", "session.npcNames.names" }, calls = { "recipeSources.recipe.spot" },
    fn = function(_, state, ctx)
        local spot = Selectors:Call("recipeSources.recipe.spot", state, ctx)
        if not spot then return _text("RS_NO_SOURCE") end   -- exception(nullable): no source recorded
        local name, how = RM.PlaceName(spot.place), spot.source.label
        return (how ~= name and how .. ": " .. name or name) .. "    " .. _whereText(spot.place)
    end,
})

-- ===== The teacher ============================================================

local SIDE_TEXT = { A = "RS_SIDE_ALLIANCE", H = "RS_SIDE_HORDE", N = "ACQ_SIDE_BOTH" }

_ofTeacher("name", "", { fn = function(t) return t.who end })
_ofTeacher("facts", "", {
    reads = { "account.config.locale" },
    fn = function(t)
        if t.kind == "auction" then return _text("RS_AH_FACTS") end
        local facts = { RM.KindLabel(t.kind), _whereText(t) }
        if t.isNpc then facts[3] = _text(SIDE_TEXT[t.side]) end
        return table.concat(facts, "    ")
    end,
})
_ofTeacher("nav", nil, { memoized = true, fn = function(t) return _navOf(t, t.who) end })
_ofTeacher("mapPoint", nil, { memoized = true, fn = function(t) return _mapPoint(t, t.who) end })
_ofTeacher("wowheadUrl", nil, { fn = function(t) return t.npcID and WOWHEAD:format("npc", t.npcID) end })   -- exception(nullable): a drop is no NPC
_ofTeacher("isAuction", false, { fn = function(t) return t.kind == "auction" end })
_ofTeacher("progress", "", {
    reads = { "account.config.locale", "account.config.scheme" }, calls = { "recipes.knowledge" },
    fn = function(t, state, ctx)
        if #t.recipes == 0 then return _text("RS_TRAINS"):format(RM.SkillLineText(t)) end
        local left = RM.ToLearn(t, Selectors:Call("recipes.knowledge", state, ctx))
        local text = _text("RS_GROUP_LEARNED"):format(#t.recipes - left, #t.recipes)
        return left == 0 and TICK .. _paint("semantic.success", text) or text
    end,
})

-- A trainer's own note, the account's best crafter of their profession, and who still has
-- training to do: a line each.
local function _namedText(named)
    local out = {}
    for i, part in ipairs(named.parts) do out[i] = type(part) == "string" and part or HDG.Theme:ClassName(part.name, part.classFile) end
    return table.concat(out)
end
local TRAINER_CALLS = { "recipeSources.charsNeedingByProfExp", "recipeSources.topDecorCrafterByProf" }
local function _extras(t, state, ctx)
    return RM.TrainerExtras(t, Selectors:Call(TRAINER_CALLS[1], state, ctx), Selectors:Call(TRAINER_CALLS[2], state, ctx))
end
_ofTeacher("note", "", { fn = function(t) return t.note or "" end })   -- exception(optional): most teachers carry no note
_ofTeacher("top", "", { calls = TRAINER_CALLS, reads = { "account.config.locale" }, fn = function(t, state, ctx)
    local _, top = _extras(t, state, ctx)
    return top and _namedText(top) or ""   -- exception(nullable): no trainer, or nobody here crafts it
end })
_ofTeacher("needs", "", { calls = TRAINER_CALLS, reads = { "account.config.locale" }, fn = function(t, state, ctx)
    local needs = _extras(t, state, ctx)
    return needs and _namedText(needs) or ""   -- exception(nullable): no trainer, or everyone is trained
end })
for _, line in ipairs({ "note", "top", "needs" }) do
    Selectors:Register("recipeSources.teacher.has_" .. line, {
        calls = { "recipeSources.teacher." .. line },
        fn = function(state, ctx) return Selectors:Call("recipeSources.teacher." .. line, state, ctx) ~= "" end,
    })
end

-- ----- What they teach, in pictures -----

local HEADING = 24

-- { model, source? } per picture. One who teaches no recipe of their own shows what their
-- training is needed for.
_ofTeacher("taught", {}, {
    memoized = true,
    calls = { "recipeSources.models" },
    fn = function(t, state, ctx)
        if #t.recipes > 0 then return t.recipes end
        local out = {}
        for _, m in ipairs(Selectors:Call("recipeSources.models", state, ctx).list) do
            if t.tiers[m.profession .. "|" .. m.expansion] then out[#out + 1] = { model = m } end
        end
        return out
    end,
})

local function _teachOrder(K)
    return function(a, b)
        local isNewA, isNewB = not RF.IsKnown(K, a.model.itemID), not RF.IsKnown(K, b.model.itemID)
        if isNewA ~= isNewB then return isNewA end
        return RM.ByName(a.model, b.model)
    end
end

-- What the filters ask for, then the rest; not learned first in each.
_ofTeacher("split", { fit = {}, rest = {} }, {
    memoized = true,
    calls = { "recipeSources.teacher.taught", "recipeSources.ask", "recipes.knowledge" },
    fn = function(t, state, ctx)
        local ask, split = Selectors:Call("recipeSources.ask", state, ctx), { fit = {}, rest = {} }
        for _, r in ipairs(Selectors:Call("recipeSources.teacher.taught", state, ctx)) do
            local isFit = #t.recipes == 0 or RF.TeachesFitting(ask, t, r.model)
            table.insert(isFit and split.fit or split.rest, r)
        end
        local order = _teachOrder(Selectors:Call("recipes.knowledge", state, ctx))
        table.sort(split.fit, order)
        table.sort(split.rest, order)
        return split
    end,
})

local function _heading(key, name) return { isBand = true, fullWidth = true, height = HEADING, key = key, name = name } end
local function _addPictures(out, list, K)
    for _, r in ipairs(list) do
        out[#out + 1] = { key = "p:" .. r.model.itemID, itemID = r.model.itemID, name = r.model.name,
                          isKnown = RF.IsKnown(K, r.model.itemID) }
    end
end
local function _fitText(n) return n == 1 and _text("ACQ_FITS_ONE") or _text("ACQ_FITS"):format(n) end

_ofTeacher("pictures", {}, {
    memoized = true,
    reads = { "account.config.locale", "session.resolvers.catalog.tick" },   -- a picture is the catalog's: a new list repaints them
    calls = { "recipeSources.teacher.split", "recipes.knowledge" },
    fn = function(t, state, ctx)
        local split, K, out = Selectors:Call("recipeSources.teacher.split", state, ctx), Selectors:Call("recipes.knowledge", state, ctx), {}
        if #t.recipes == 0 then out[1] = _heading("band:needs", _text("RS_NEED_TRAINING"):format(#split.fit, RM.SkillLineText(t))) end
        local isSplit = #split.fit > 0 and #split.rest > 0
        if isSplit then out[1] = _heading("band:fit", _fitText(#split.fit)) end
        _addPictures(out, split.fit, K)
        if isSplit then out[#out + 1] = _heading("band:rest", _text("ACQ_MORE"):format(#split.rest)) end
        _addPictures(out, split.rest, K)
        return out
    end,
})

-- How many across and how large, by how many there are.
_ofTeacher("tile", P.TILES[1], {
    calls = { "recipeSources.teacher.taught" },
    fn = function(_, state, ctx)
        local n = #Selectors:Call("recipeSources.teacher.taught", state, ctx)
        for _, tile in ipairs(P.TILES) do
            if n <= tile.most then return tile end
        end
    end,
})
for name, field in pairs({ tileColumns = "across", tileWidth = "width", tileHeight = "height" }) do
    Selectors:Register("recipeSources.teacher." .. name, {
        calls = { "recipeSources.teacher.tile" },
        fn = function(state, ctx) return Selectors:Call("recipeSources.teacher.tile", state, ctx)[field] end,
    })
end

-- ----- The picked one, in the box along the foot -----

Selectors:Register("recipeSources.teachPick", {
    reads = { UI_PATH .. ".selectedTeachItemID" },
    calls = { "recipeSources.teacher.split" },
    fn = function(state, ctx)
        local split = Selectors:Call("recipeSources.teacher.split", state, ctx)
        local id = state.session.ui.recipeSources.selectedTeachItemID
        for _, list in ipairs({ split.fit, split.rest }) do
            for _, r in ipairs(list) do
                if r.model.itemID == id then return r end
            end
        end
        return split.fit[1] or split.rest[1]   -- exception(nullable): nothing of theirs fits, or a trainer nothing needs
    end,
})
local function _ofPick(name, blank, spec) _registerOf("recipeSources.teachPick", "recipeSources.teachPick." .. name, spec, blank) end

_ofPick("itemID", nil, { fn = function(r) return r.model.itemID end })
_ofPick("name", "", { fn = function(r) return r.model.name end })
_ofPick("detail", "", {
    memoized = true,
    reads = { "account.config.locale", "account.config.scheme", "session.resolvers.rep.tick", "session.itemNames.names" },
    calls = { "recipes.knowledge" },
    fn = function(r, state, ctx)
        local lines = { _knownLine(Selectors:Call("recipes.knowledge", state, ctx), r.model.itemID), _recipeFacts(r.model) }
        if r.source then   -- exception(optional): one who only trains sells no recipe
            for _, line in ipairs({ _costLine(r.source) or false, _repLine(r.source) or false }) do
                if line then lines[#lines + 1] = line end
            end
        end
        return table.concat(lines, "\n")
    end,
})
-- Beside the map only when the pictures above are small.
_ofPick("pictures", {}, {
    memoized = true,
    reads = { "session.resolvers.catalog.tick" },
    fn = function(r) return { { itemID = r.model.itemID, name = r.model.name } } end,
})
Selectors:Register("recipeSources.teachPick.isSmall", {
    calls = { "recipeSources.teacher.tileColumns" },
    fn = function(state, ctx) return Selectors:Call("recipeSources.teacher.tileColumns", state, ctx) == 5 end,
})

-- ----- The Auction House: its recipes, sent to Auctionator -----

-- Three lists: the ones nobody on the account knows, the ones this character's professions
-- don't know yet, and all of them.
local SEND_SCOPES = { "none", "mine", "all" }

local function _inSendScope(key, m, K, mine)
    if key == "none" then return RM.KnownState(K, m.itemID) == "none" end
    if key == "mine" then return mine[m.profession] == true and not K.mine[m.itemID] end
    return true
end

local function _profList(mine)
    local names = {}
    for name in pairs(mine) do names[#names + 1] = name end
    table.sort(names)
    return table.concat(names, ", ")
end

-- The tooltip's first line says what the button sends; the item names follow.
local function _sendIntro(key, charName, mine)
    if key == "mine" then
        if next(mine) == nil then return _text("RS_SEND_TIP_MINE_NONE"):format(charName) end
        return _text("RS_SEND_TIP_MINE"):format(charName, _profList(mine))
    end
    return _text(key == "none" and "RS_SEND_TIP_NONE" or "RS_SEND_TIP_ALL")
end

local function _addSendItem(scope, r)
    local name, resolved = HDG.ItemNameResolver:ResolveName(r.source.recipeItem)
    scope.count = scope.count + 1
    if not resolved then
        scope.loading = scope.loading + 1
        return
    end
    scope.items[#scope.items + 1] = { id = r.source.recipeItem, qty = 1 }
    scope.names[#scope.names + 1] = name
end

local function _sendScope(key, list, K, mine, charName)
    local scope = { key = key, count = 0, loading = 0, items = {}, names = {} }
    for _, r in ipairs(list) do
        if _inSendScope(key, r.model, K, mine) then _addSendItem(scope, r) end
    end
    local label = key == "mine" and charName or _text(key == "none" and "RS_SEND_NOT_LEARNED" or "RS_SEND_ALL")
    scope.text = _text("RS_SEND_COUNT"):format(label, scope.count)
    scope.tipBody = _sendIntro(key, charName, mine)
    if #scope.names > 0 then scope.tipBody = scope.tipBody .. "\n\n" .. table.concat(scope.names, "\n") end
    return scope
end

_ofTeacher("sendScopes", {}, {
    memoized = true,
    reads = { "account.config.locale", "session.itemNames.names", "session.identity.name", "session.identity.charKey",
              "account.characters.*.professions" },
    calls = { "recipes.knowledge" },
    fn = function(t, state, ctx)
        local list, K = { unpack(t.recipes) }, Selectors:Call("recipes.knowledge", state, ctx)
        table.sort(list, function(a, b) return RM.ByName(a.model, b.model) end)
        local mine, out = RM.MyProfessions(state), {}
        for _, key in ipairs(SEND_SCOPES) do out[key] = _sendScope(key, list, K, mine, state.session.identity.name) end
        return out
    end,
})
for _, key in ipairs(SEND_SCOPES) do
    _ofTeacher("sendText_" .. key, "", { calls = { "recipeSources.teacher.sendScopes" }, fn = function(_, state, ctx)
        return Selectors:Call("recipeSources.teacher.sendScopes", state, ctx)[key].text
    end })
    _ofTeacher("canSend_" .. key, false, { calls = { "recipeSources.teacher.sendScopes" }, fn = function(_, state, ctx)
        return Selectors:Call("recipeSources.teacher.sendScopes", state, ctx)[key].count > 0
    end })
end
Selectors:Register("recipeSources.teacher.isSendReady", {
    reads = { "session.prices.auctionatorLoaded" },
    fn = function(state) return state.session.prices.auctionatorLoaded == true end,
})
Selectors:Register("recipeSources.teacher.sendLabel", {
    reads = { "account.config.locale" }, calls = { "recipeSources.teacher.isSendReady" },
    fn = function(state, ctx)
        local isReady = Selectors:Call("recipeSources.teacher.isSendReady", state, ctx)
        return _text("RS_SEND_TO_AUCTIONATOR") .. ":" .. (isReady and "" or " " .. _text("RS_SEND_NEEDS_AUCTIONATOR"))
    end,
})

-- ===== The box along the foot, and what is above it ============================

Selectors:Register("recipeSources.isPickFolded", {
    reads = { "account.ui.recipeSources.pickFolded" },
    fn = function(state) return state.account.ui.recipeSources.pickFolded end,
})
-- What the box shows is the page's: { By Recipe, By Teacher }.
local BY_PAGE = {
    mapPoint   = { "spot.mapPoint", "teacher.mapPoint" },
    foldedText = { "recipe.foldedText", "teachPick.name" },
}
for name, sources in pairs(BY_PAGE) do
    local ofRecipe, ofTeacher = "recipeSources." .. sources[1], "recipeSources." .. sources[2]
    Selectors:Register("recipeSources." .. name, {
        calls = { "recipeSources.viewMode", ofRecipe, ofTeacher },
        fn = function(state, ctx)
            return Selectors:Call(Selectors:Call("recipeSources.viewMode", state, ctx) == "teacher" and ofTeacher or ofRecipe, state, ctx)
        end,
    })
end
Selectors:Register("recipeSources.pickTitle", {
    reads = { "account.config.locale" }, calls = { "recipeSources.showTeacher", "recipeSources.teachPick.name" },
    fn = function(state, ctx)
        if not Selectors:Call("recipeSources.showTeacher", state, ctx) then return _text("RS_WHERE") end
        return Selectors:Call("recipeSources.teachPick.name", state, ctx)
    end,
})
Selectors:Register("recipeSources.hasPick", {
    calls = { "recipeSources.showRecipe", "recipeSources.showTeacher" },
    fn = function(state, ctx)
        return Selectors:Call("recipeSources.showRecipe", state, ctx) or Selectors:Call("recipeSources.showTeacher", state, ctx)   -- exception(false-positive): either page, not a default
    end,
})
Selectors:Register("recipeSources.isPickOpen", {
    calls = { "recipeSources.isPickFolded" },
    fn = function(state, ctx) return not Selectors:Call("recipeSources.isPickFolded", state, ctx) end,
})
for name, of in pairs({ showTeachActions = "hasTeachPick", showPickPicture = "teachPick.isSmall" }) do
    Selectors:Register("recipeSources." .. name, {
        calls = { "recipeSources.showTeacher", "recipeSources." .. of },
        fn = function(state, ctx)
            return Selectors:Call("recipeSources.showTeacher", state, ctx) and Selectors:Call("recipeSources." .. of, state, ctx)
        end,
    })
end
for id, selector in pairs({ hasMapPoint = "mapPoint", hasSpotNav = "spot.nav", hasSpotTeacher = "spot.teacher", hasTeacherNav = "teacher.nav",
                            hasTeacherUrl = "teacher.wowheadUrl", hasTeachPick = "teachPick" }) do
    Selectors:Register("recipeSources." .. id, {
        calls = { "recipeSources." .. selector },
        fn = function(state, ctx) return Selectors:Call("recipeSources." .. selector, state, ctx) ~= nil end,
    })
end

-- As tall as where it is learned needs, up to a height that leaves the picture its size.
local function _whereHeight(rows)
    local height = P.PICK_HEAD + P.PICK_FOOT
    for _, row in ipairs(rows) do height = height + (row.kind == "place" and P.PLACE or row.lines * P.LINE) end
    return math.min(P.PICK_MOST, math.max(P.PICK_BODY, height))
end
Selectors:Register("recipeSources.pickHeight", {
    calls = { "recipeSources.showRecipe", "recipeSources.showTeacher", "recipeSources.isPickFolded", "recipeSources.recipe.whereRows" },
    fn = function(state, ctx)
        local isRecipe = Selectors:Call("recipeSources.showRecipe", state, ctx)
        if not (isRecipe or Selectors:Call("recipeSources.showTeacher", state, ctx)) then return 0 end
        if Selectors:Call("recipeSources.isPickFolded", state, ctx) then return P.PICK_FOLDED end
        return P.PICK_PAD + (isRecipe and _whereHeight(Selectors:Call("recipeSources.recipe.whereRows", state, ctx)) or P.PICK_BODY)
    end,
})
Selectors:Register("recipeSources.gridRows", {
    calls = { "recipeSources.menusOpen", "recipeSources.pickHeight" },
    fn = function(state, ctx)
        local S = C.DECOR_STAGE
        return { Selectors:Call("recipeSources.menusOpen", state, ctx) and S.BAR_ROW + S.BAR_PAD or 0, "fill",
                 Selectors:Call("recipeSources.pickHeight", state, ctx) }
    end,
})
-- The room the decor stands in: lit for its profession, its floor above the box.
_ofRecipe("scene", nil, {
    memoized = true,
    reads = { "session.resolvers.catalog.tick" }, calls = { "recipeSources.pickHeight" },
    fn = function(m, state, ctx)
        return { color = C.RS_ROOM_LIGHT[m.profession], itemID = m.itemID, foot = Selectors:Call("recipeSources.pickHeight", state, ctx) }
    end,
})
