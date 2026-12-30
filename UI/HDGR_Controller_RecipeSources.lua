-- HDG.RecipeSourcesController
-- ============================================================================
-- Recipe Sources: the filters, the two lists, a recipe's page and a teacher's.
-- Refresh picks the first of the list when what is picked falls outside it;
-- _autoSelectPending guards re-entrancy across flush cycles, as in Shop by Vendor.
-- Click and tooltip handlers are module-level and read what the paint stamped on the
-- frame (row._ed, cell._ed): rows repaint on every scroll, and a closure per paint was
-- garbage each time.

HDG = HDG or {}
HDG.RecipeSourcesController = HDG.RecipeSourcesController or {}

local Controller = HDG.RecipeSourcesController
local CH = HDG.ControllerHelpers
local P  = HDG.Constants.RECIPE_STAGE
local Pictures = HDG.DecorStageController.Pictures
local VIEW = "recipeSources"

local function _text(key) return HDG.Locale:Get(key) end
local function _read(selector) return HDG.Selectors:Call(selector, HDG.Store:GetState(), {}) end
local function _dispatch(name, payload) CH.Mechanics.DispatchNamed(name, payload) end

local _autoSelectPending = false   -- set before an auto-pick; cleared on the next Refresh

-- ===== Picking ================================================================

local function _pickRecipe(itemID) _dispatch("RS_SELECT", { viewMode = "recipe", itemID = itemID }) end
local function _pickTeacher(key) _dispatch("RS_SELECT", { viewMode = "teacher", teacherKey = key }) end

-- ===== Shared by the rows =====================================================

local SIDE_SIZE = 15
local SIDE_ATLAS = {   -- none for a teacher of both
    A = "communities-create-button-wow-alliance",
    H = "communities-create-button-wow-horde",
}
local function _makeSide(row)
    row._sideTex = row:CreateTexture(nil, "ARTWORK", nil, 2)   -- over the row's gloss
    row._sideTex:SetSize(SIDE_SIZE, SIDE_SIZE)
end
local function _paintSide(row, side)
    local atlas = SIDE_ATLAS[side or "N"]   -- exception(optional): a drop stands on no side
    row._sideTex:SetShown(atlas ~= nil)
    if atlas then row._sideTex:SetAtlas(atlas) end
    return atlas ~= nil
end

-- As wide as its words, up to `cap`: what is beside it takes the rest.
local function _fitText(fs, text, cap)
    fs:SetText(text)
    fs:SetWidth(math.min(cap, math.ceil(fs:GetUnboundedStringWidth()) + 1))
end

-- ===== The lists' rows ========================================================
-- A profession or a zone over its recipes or teachers.

local PIN = "Interface\\AddOns\\HousingDecorGuide\\textures\\hdg_vendorpin.tga"

local function _layoutListRow(row)
    row._nameFs = HDG.UI.RowText(row, "body", "Text", "LEFT")
    row._howFs  = HDG.UI.RowText(row, "small", "Text", "RIGHT")
    row._howFs:SetPoint("RIGHT", -8, 0)
    row._foldFs = HDG.UI.RowText(row, "body", "TextStatus", "LEFT")
    row._foldFs:SetPoint("LEFT", 6, 0)
    row._iconTex = row:CreateTexture(nil, "ARTWORK", nil, 2)   -- over the row's gloss
    row._iconTex:SetSize(18, 18)
    row._iconTex:SetPoint("LEFT", 20, 0)
    row._barTex = HDG.UI.FootBar(row, 1)
    _makeSide(row)
end

-- A profession's icon, or the pin that marks the zone the player stands in.
local function _paintHeadIcon(row, ed)
    row._iconTex:SetShown(ed.atlas ~= nil or ed.isHere == true)
    if ed.atlas then row._iconTex:SetAtlas(ed.atlas) elseif ed.isHere then
        row._iconTex:SetTexture(PIN)
        row._iconTex:SetTexCoord(0, 1, 0, 1)
    end
    return row._iconTex:IsShown()
end

local function _paintHeader(row, ed)
    HDG.Theme:Register(row, "RowChrome", { header = true })
    row._foldFs:SetText(HDG.UI.CollapsePrefix(ed.collapsed))
    row._nameFs:SetPoint("LEFT", _paintHeadIcon(row, ed) and 43 or 20, 0)
    row._nameFs:SetText(HDG.Theme:ColorCode("semantic.accent") .. ed.label .. "|r")
    HDG.UI.PaintFootBar(row._barTex, ed.part, HDG.Constants.DECOR_STAGE.LIST_WIDTH - 32, ed.part == 1)
end

-- "You", an alt in the class colour, or how it is learned.
local function _howText(ed)
    return ed.alt and HDG.Theme:ClassName(ed.alt.name, ed.alt.classFile) or ed.how
end

local function _paintEntry(row, ed)
    row._foldFs:SetText("")
    row._iconTex:Hide()
    row._barTex:Hide()
    row._nameFs:SetPoint("LEFT", 12, 0)
    row._nameFs:SetText(HDG.Theme:CollectionLabel(ed.isKnown, ed.name))
end

local function _paintListRow(row, ed)
    row._nameFs:ClearAllPoints()
    local isHeader = ed.kind == "header"
    if isHeader then _paintHeader(row, ed) else _paintEntry(row, ed) end
    _fitText(row._howFs, isHeader and ed.count or _howText(ed), P.HOW_WIDTH)
    local hasSide = _paintSide(row, ed.side)
    row._sideTex:SetPoint("RIGHT", row._howFs, "LEFT", -5, 0)
    row._nameFs:SetPoint("RIGHT", hasSide and row._sideTex or row._howFs, "LEFT", -6, 0)
    row._nameFs:SetWordWrap(false)
end

local LIST_CLICK = {
    header  = function(ed) _dispatch("RS_TOGGLE_GROUP", { key = ed.key }) end,
    recipe  = function(ed) if not HDG.UI.LinkedOnShift(ed.itemID) then _pickRecipe(ed.itemID) end end,
    teacher = function(ed) _pickTeacher(ed.teacherKey) end,
}
local function _onListRowClick(self) LIST_CLICK[self._ed.kind](self._ed) end

-- Every alt who knows it, when the row has room for the first alone.
local function _whoTip(ed)
    local names = {}
    for i, alt in ipairs(ed.alts) do names[i] = HDG.Theme:ClassName(alt.name, alt.classFile) end
    return { title = ed.name, body = _text("RS_STATE_ALT") .. " " .. table.concat(names, ", "), anchor = "ANCHOR_RIGHT" }
end

-- Who knows it, the whole of a name the row had to cut, and what the pin means.
local function _listRowTip(self)
    local ed = self._ed
    if ed.isHere then return { title = ed.label, body = _text("RS_YOU_ARE_HERE"), anchor = "ANCHOR_RIGHT" } end
    if ed.alts then return _whoTip(ed) end
    if ed.kind == "header" or not self._nameFs:IsTruncated() then return nil end   -- exception(nullable): the row says it all
    return { title = ed.name, anchor = "ANCHOR_RIGHT" }
end

local function _wireListRow(row, ed)
    row._ed = ed
    row:SetScript("OnClick", _onListRowClick)
    HDG.TooltipEngine:Attach(row, _listRowTip)
end

local function _listRowHeight(_index, ed) return ed.kind == "header" and P.HEADER or P.ROW end

local function _clearRowEd(row) row._ed = nil end   -- a pooled row keeps no envelope once released

HDG.Rows:Register("recipeSourcesListRow", {
    font    = "body",
    height  = _listRowHeight,
    factory = HDG.UI.MakeRowFactory({
        layout     = _layoutListRow,
        paint      = _paintListRow,
        laidOutTag = "_rsListLaidOut",
        selectable = true,
        clicks     = "LeftButtonUp",
        wire       = _wireListRow,
        resetText  = { "_nameFs", "_howFs", "_foldFs" },
        reset      = _clearRowEd,
    }),
    key     = function(ed) return ed.key end,
})

-- ===== Where a recipe is learned: its places, and what the picked one asks ====

local function _layoutWhereRow(row)
    row._howFs = HDG.UI.RowText(row, "body", "TextStatus", "LEFT")
    row._howFs:SetPoint("LEFT", 6, 0)
    row._whereFs = HDG.UI.RowText(row, "small", "Text", "RIGHT")
    row._whereFs:SetPoint("RIGHT", -6, 0)
    row._nameFs = HDG.UI.RowText(row, "body", "Text", "LEFT")
    row._nameFs:SetWordWrap(false)
    row._lineFs = HDG.UI.RowText(row, "body", "Text", "LEFT")
    row._lineFs:SetPoint("TOPLEFT", 6, -2)
    row._lineFs:SetPoint("BOTTOMRIGHT", -6, 0)
    row._lineFs:SetJustifyV("TOP")
    row._lineFs:SetWordWrap(true)
    _makeSide(row)
end

local function _paintPlace(row, ed)
    row._lineFs:SetText("")
    row._howFs:SetText(ed.how or "")   -- exception(optional): a place that goes by how it is learned needs no word before it
    _fitText(row._whereFs, ed.where, 190)
    local hasSide = _paintSide(row, ed.side)
    row._sideTex:SetPoint("RIGHT", row._whereFs, "LEFT", -5, 0)
    row._nameFs:SetPoint("LEFT", ed.how and row._howFs or row, ed.how and "RIGHT" or "LEFT", ed.how and 7 or 6, 0)
    row._nameFs:SetPoint("RIGHT", hasSide and row._sideTex or row._whereFs, "LEFT", -6, 0)
    row._nameFs:SetText(ed.name)
end

local function _paintWhereRow(row, ed)
    row._nameFs:ClearAllPoints()
    row:EnableMouse(ed.kind == "place")
    if ed.kind == "place" then return _paintPlace(row, ed) end
    for _, part in ipairs({ "_howFs", "_whereFs", "_nameFs" }) do row[part]:SetText("") end
    row._sideTex:Hide()
    row._lineFs:SetText(ed.text)
end

local function _onPlaceClick(self)
    _dispatch("RS_SELECT", { viewMode = "recipe", itemID = _read("recipeSources.selectedRecipe").itemID, placeKey = self._ed.key })
end
local function _whereRowHeight(_index, ed) return ed.kind == "place" and P.PLACE or ed.lines * P.LINE end

HDG.Rows:Register("recipeWhereRow", {
    font    = "body",
    height  = _whereRowHeight,
    factory = HDG.UI.MakeRowFactory({
        layout     = _layoutWhereRow,
        paint      = _paintWhereRow,
        laidOutTag = "_rsWhereLaidOut",
        selectedFn = function(ed) return ed.isPicked end,
        clicks     = "LeftButtonUp",
        wire       = function(row, ed)
            row._ed = ed
            row:SetScript("OnClick", ed.kind == "place" and _onPlaceClick or nil)
        end,
        resetText  = { "_howFs", "_whereFs", "_nameFs", "_lineFs" },
        reset      = _clearRowEd,
    }),
    key     = function(ed) return ed.key end,
})

-- ===== A recipe's reagents ====================================================

local function _reagentTip(self) return { itemID = self._ed.itemID, anchor = "ANCHOR_LEFT" } end

local function _layoutReagent(cell)
    cell.icon = HDG.UI.MakeCellIcon(cell, 22)
    cell.icon:SetPoint("LEFT")
    cell._countFs = HDG.UI.RowText(cell, "body", "Text", "RIGHT")
    cell._countFs:SetPoint("RIGHT")
    cell._nameFs = HDG.UI.RowText(cell, "body", "Text", "LEFT")
    cell._nameFs:SetPoint("LEFT", cell.icon, "RIGHT", 7, 0)
    cell._nameFs:SetPoint("RIGHT", cell._countFs, "LEFT", -6, 0)
    cell._nameFs:SetWordWrap(false)
    HDG.TooltipEngine:Attach(cell, _reagentTip)
end

HDG.CardGrid:RegisterCellKind("recipeReagent", {
    template = "Button",
    initFunc = function(cell, ed)
        if not cell._laidOut then
            _layoutReagent(cell)
            cell._laidOut = true
        end
        cell._ed = ed
        cell.icon:SetTexture(ed.icon)
        cell._nameFs:SetText(ed.name)
        local count = ed.have .. "/" .. ed.need
        cell._countFs:SetText(ed.isShort and HDG.Theme:StateLabel("error", count) or count)
    end,
})

-- ===== What a teacher teaches, in pictures ====================================

-- The picked recipe, as last read from the Store: the pictures mark it.
local _pickID
local function _isPicked(ed) return ed.itemID ~= nil and ed.itemID == _pickID end

local PICTURE_PARTS = { "bg", "icon", "_nameFs", "_check", "_countFs" }
local PICTURE_PAD = 14

local function _onPictureClick(self)
    local ed = self._ed
    if ed.isBand or HDG.UI.LinkedOnShift(ed.itemID) then return end
    _dispatch("RS_SELECT", { viewMode = "teacher", teacherKey = _read("recipeSources.selectedTeacher").key, itemID = ed.itemID })
end
local function _pictureTip(self)
    if self._ed.isBand or not self._nameFs:IsTruncated() then return nil end   -- exception(nullable): the name is all there under it
    return { title = self._ed.name, anchor = "ANCHOR_RIGHT" }
end

local function _paintPicture(cell, ed, cfg)
    Pictures.ShowParts(cell, cfg, PICTURE_PARTS)
    local high = cfg.cellHeight - Pictures.NAME_HEIGHT   -- the tiles' size is the teacher's: a pooled cell takes the new one
    cell.bg:SetHeight(high)
    local edge = Pictures.Edge(cfg.cellSize)
    HDG.StyleScene.PaintPiece(cell.icon, ed.itemID, cfg.cellSize - 2 * edge, high - 2 * edge)
    cell._check:SetPoint("TOPRIGHT", cell.bg, "TOPRIGHT", -edge, -edge)
    HDG.CardGrid:PaintSelected(cell, _isPicked(ed))
    cell._nameFs:SetText(HDG.Theme:CollectionLabel(ed.isKnown, ed.name))
    cell._check:SetShown(ed.isKnown)
end

HDG.CardGrid:RegisterCellKind("recipePicture", {
    template = "Button",
    initFunc = function(cell, ed, cfg)
        if not cell._laidOut then
            Pictures.LayoutPiece(cell, cfg)
            cell:SetScript("OnClick", _onPictureClick)
            HDG.TooltipEngine:Attach(cell, _pictureTip)
            cell._laidOut = true
        end
        cell:Show()
        cell._ed = ed
        if ed.isBand then return Pictures.PaintHeading(cell, ed, PICTURE_PARTS) end
        _paintPicture(cell, ed, cfg)
    end,
    resetFunc = function(_pool, cell) cell._ed = nil end,
})

-- The picked one in the box along the foot, beside small pictures.
local function _onShowPickInDecor() CH.Mechanics.JumpToDecor(_read("recipeSources.teachPick.itemID")) end
HDG.CardGrid:RegisterCellKind("recipePickPicture", {
    template = "Button",
    initFunc = function(cell, ed)
        if not cell._laidOut then
            Pictures.LayoutStrip(cell, function(self) CH.Mechanics.JumpToDecor(self._ed.itemID) end)
            cell._laidOut = true
        end
        cell._ed, cell._itemID, cell._name = ed, ed.itemID, ed.name   -- the tooltip's
        HDG.CardGrid:PaintSelected(cell, false)
        HDG.StyleScene.PaintPiece(cell.icon, ed.itemID, P.PICTURE - PICTURE_PAD, P.PICTURE - PICTURE_PAD)
    end,
})

-- ===== Filters ================================================================

-- One chip per tick, under the search: a click takes it off.
HDG.ChipStrip:RegisterCellKind("recipeFilterChip", {
    constructor = function(parent, cfg) return HDG.ChipStrip:DefaultChipConstructor(parent, cfg) end,
    binder = function(chip, item)
        if not item then
            chip:Hide()
            chip:SetScript("OnClick", nil)
            return
        end
        HDG.UI:EnsureChipChrome(chip)
        chip:Show()
        chip:SetText(item.label)
        HDG.Theme:Register(chip, "Button", { variant = "chip", active = true })
        chip:RegisterForClicks("LeftButtonUp")
        chip:SetScript("OnClick", function() _dispatch("RS_TOGGLE_FILTER", { tick = item.tick }) end)
    end,
    sizer = function(item, cfg) return HDG.ChipStrip:DefaultChipSizer({ label = item.label }, cfg) end,
})

local SEARCH_BOX = "recipeSourcesListPanel.search"

-- Clear all blanks the box itself: a focused box is left alone by UI.ReconcileSearchBox.
function Controller:_wireFilters(rootFrame)
    local onClick = HDG.UI.OnClick
    HDG.UI.WireSearchBox(rootFrame, SEARCH_BOX, VIEW, "searchQuery")
    onClick(rootFrame, "recipeSourcesListPanel.filtersBtn", function()
        CH.Mechanics.SetUITransientView(VIEW, "menusOpen", not _read("recipeSources.menusOpen"))
    end)
    HDG.UI.W(rootFrame, "recipeSourcesListPanel.filtersBtn"):SetLinkTarget(rootFrame.panels.recipeSourcesBarPanel)
    for _, mode in ipairs({ "recipe", "teacher" }) do
        onClick(rootFrame, "recipeSourcesListPanel.mode_" .. mode, function() CH.Mechanics.SetUITransientView(VIEW, "viewMode", mode) end)
    end
    onClick(rootFrame, "recipeSourcesListPanel.unlearned", function() _dispatch("RS_TOGGLE_UNLEARNED") end)
    onClick(rootFrame, "recipeSourcesListPanel.currentZone", function() _dispatch("RS_TOGGLE_CURRENT_ZONE") end)
    onClick(rootFrame, "recipeSourcesListPanel.resetFilters", function()
        _dispatch("RS_CLEAR_FILTERS", {})
        HDG.UI.W(rootFrame, SEARCH_BOX):SetText("")
    end)
end

-- ===== Wiring =================================================================

local function _isRecipe(ed, itemID) return itemID ~= nil and ed.kind == "recipe" and ed.itemID == itemID end
local function _isTeacher(ed, key) return key ~= nil and ed.kind == "teacher" and ed.teacherKey == key end

-- The arrow keys walk what is listed.
local function _walker(rows, picked, matches, pick)
    return function(dir)
        local id = HDG.Store:GetState().session.ui.recipeSources[picked]
        local next = HDG.ListWalk.Step(_read(rows), dir, function(ed) return matches(ed, id) end)
        if next then pick(next) end   -- exception(nullable): an empty list has no next
    end
end

local PICK_PATHS = { "session.ui.recipeSources", "session.resolvers.catalog.tick", "account.characters" }

-- The pictures' mark follows the Store: a click, another teacher, a filter that changes
-- which of them stands first.
local function _markPictures(rootFrame)
    local grid = HDG.UI.W(rootFrame, "recipeSourcesTeacherPanel.pictures")
    local mark = HDG.UI.SelectionMarks(grid, grid._scrollBox, _isPicked)
    _pickID = _read("recipeSources.teachPick.itemID")
    HDG.Store:Subscribe(function(_, invalidation)
        if not HDG.Paths.MatchesAny(PICK_PATHS, invalidation) then return end
        local itemID = _read("recipeSources.teachPick.itemID")
        if itemID == _pickID then return end
        _pickID = itemID
        mark(itemID, true)
    end)
end

function Controller:_wireLists(rootFrame)
    local recipes, teachers = HDG.UI.W(rootFrame, "recipeSourcesListPanel.recipeList"), HDG.UI.W(rootFrame, "recipeSourcesListPanel.teacherList")
    recipes:WireStoreSelectionSync("session.ui.recipeSources.selectedItemID", _isRecipe)
    teachers:WireStoreSelectionSync("session.ui.recipeSources.selectedTeacherKey", _isTeacher)
    HDG.UI.WireArrowKeys(recipes, _walker("recipeSources.recipeRows", "selectedItemID", _isRecipe, function(ed) _pickRecipe(ed.itemID) end))
    HDG.UI.WireArrowKeys(teachers, _walker("recipeSources.teacherRows", "selectedTeacherKey", _isTeacher, function(ed) _pickTeacher(ed.teacherKey) end))
    _markPictures(rootFrame)
end

-- Map N places: pin every place of the shown list with a location, open the map once.
function Controller:_wireMaps(rootFrame)
    HDG.UI.OnClick(rootFrame, "recipeSourcesListPanel.mapAllBtn", function() HDG.Waypoints:MapAll(_read("recipeSources.mapPlaces")) end)
    HDG.UI.OnClick(rootFrame, "recipeSourcesListPanel.clearPinsBtn", function() HDG.Waypoints:ClearAllMapPins() end)
    HDG.UI.WireVendorNav(rootFrame, "recipeSourcesPickPanel.waypointBtn", "recipeSourcesPickPanel.mapBtn",
        function() return _read("recipeSources.spot.nav") end)
    HDG.UI.WireVendorNav(rootFrame, "recipeSourcesTeacherPanel.waypointBtn", "recipeSourcesTeacherPanel.mapBtn",
        function() return _read("recipeSources.teacher.nav") end)
end

-- ----- Auctionator -----

local SEND_LIST = "HDG Recipes"

local function _sendMissing()
    local n, isPresent = HDG.UI.SendReagentsToAuctionator("HDG Recipe Sources", _read("recipeSources.recipe.missing"))
    if not isPresent then return HDG.Log:Info("queue", _text("RS_AUCTIONATOR_MISSING")) end
    HDG.Log:Info("queue", _text("RS_AUCTIONATOR_SENT"):format(n))
end

local function _sendRecipes(items, loading)
    local n, isPresent = HDG.UI.SendReagentsToAuctionator(SEND_LIST, items)
    if not isPresent then return HDG.Log:Info("queue", _text("RS_AUCTIONATOR_MISSING")) end
    if n > 0 then HDG.Log:Info("queue", _text("RS_SEND_SENT"):format(n)) end
    if loading > 0 then HDG.Log:Info("queue", _text("RS_SEND_LOADING"):format(loading)) end
end

local function _sendSpot()
    _sendRecipes({ { id = _read("recipeSources.recipe.spot").source.recipeItem, qty = 1 } }, 0)
end

-- ----- The pages' buttons -----

-- To a recipe or a teacher from the other page. One the filters hide has to be listed first,
-- or the list would pick another.
local function _goTo(isListed, payload)
    if not isListed then _dispatch("RS_CLEAR_FILTERS", {}) end
    _dispatch("RS_SELECT", payload)
end
local function _seeAll()
    local t, isListed = _read("recipeSources.spot.teacher"), false
    for _, listed in ipairs(_read("recipeSources.teachers")) do isListed = isListed or listed.key == t.key end
    _goTo(isListed, { viewMode = "teacher", teacherKey = t.key, itemID = _read("recipeSources.selectedRecipe").itemID,
                      unfold = "T:" .. HDG.RecipeModels.Spot(t) })
end
-- The recipe opens at the teacher it was seen at.
local function _seeRecipe()
    local m, t, isListed = _read("recipeSources.teachPick").model, _read("recipeSources.selectedTeacher"), false
    for _, listed in ipairs(_read("recipeSources.filtered")) do isListed = isListed or listed == m end
    _goTo(isListed, { viewMode = "recipe", itemID = m.itemID, placeKey = t.kind .. "|" .. t.key, unfold = "P:" .. m.profession })
end
local function _recipeID() return _read("recipeSources.selectedRecipe").itemID end
local function _toggleFold() _dispatch("RS_TOGGLE_PICK") end

local PAGE_CLICKS = {
    ["recipeSourcesRecipePanel.showInDecorBtn"] = function() CH.Mechanics.JumpToDecor(_recipeID()) end,
    ["recipeSourcesRecipePanel.openRecipeBtn"]  = function() CH.Mechanics.JumpToRecipe(_recipeID()) end,
    ["recipeSourcesRecipePanel.auctionatorBtn"] = _sendMissing,
    ["recipeSourcesPickPanel.hideBtn"]          = _toggleFold,
    ["recipeSourcesPickPanel.showBtn"]          = _toggleFold,
    ["recipeSourcesPickPanel.sendBtn"]          = _sendSpot,
    ["recipeSourcesPickPanel.seeAllBtn"]        = _seeAll,
    ["recipeSourcesPickPanel.seeRecipeBtn"]     = _seeRecipe,
    ["recipeSourcesPickPanel.showInDecorBtn"]   = _onShowPickInDecor,
}

function Controller:_wirePages(rootFrame)
    for id, onClick in pairs(PAGE_CLICKS) do HDG.UI.OnClick(rootFrame, id, onClick) end
    for panel, url in pairs({ recipeSourcesRecipePanel = "recipeSources.recipe.wowheadUrl", recipeSourcesTeacherPanel = "recipeSources.teacher.wowheadUrl" }) do
        HDG.UI.OnClick(rootFrame, panel .. ".wowheadBtn", function(btn)
            ---@diagnostic disable-next-line: undefined-field
            HDG.UI:UrlCopyPopup():ShowAt(btn, _read(url))   -- the popup frame carries ShowAt (Components.lua)
        end)
    end
    for _, key in ipairs({ "none", "mine", "all" }) do
        HDG.UI.OnClick(rootFrame, "recipeSourcesTeacherPanel.send_" .. key, function()
            local scope = _read("recipeSources.teacher.sendScopes")[key]
            _sendRecipes(scope.items, scope.loading)
        end)
    end
end

function Controller:Wire(rootFrame)
    self:_wireFilters(rootFrame)
    self:_wireLists(rootFrame)
    self:_wireMaps(rootFrame)
    self:_wirePages(rootFrame)
end

-- ===== Refresh ================================================================

-- By Recipe: what is picked if it is listed, else the first by profession, then name.
local function _recipeToPick(ui)
    local first
    for _, m in ipairs(_read("recipeSources.filtered")) do
        if m.itemID == ui.selectedItemID then return nil end
        if not first or m.profession < first.profession then first = m end   -- the list is by name already
    end
    return first
end
-- By Teacher: likewise, the first as the list has them, folded groups and all.
local function _teacherToPick(ui)
    for _, t in ipairs(_read("recipeSources.teachers")) do
        if t.key == ui.selectedTeacherKey then return nil end
    end
    for _, ed in ipairs(_read("recipeSources.teacherRows")) do
        if ed.kind == "teacher" then return ed.teacherKey end
    end
    local first = _read("recipeSources.teachers")[1]   -- exception(nullable): no teacher fits
    return first and first.key
end

function Controller:Refresh(rootFrame, _ctx)
    if _autoSelectPending then
        _autoSelectPending = false
        return
    end
    local ui = HDG.Store:GetState().session.ui.recipeSources
    HDG.UI.ReconcileSearchBox(rootFrame, SEARCH_BOX, ui.searchQuery)
    local isTeacher = ui.viewMode == "teacher"
    local pick = isTeacher and _teacherToPick(ui) or not isTeacher and _recipeToPick(ui)
    if not pick then return end
    _autoSelectPending = true
    if isTeacher then _pickTeacher(pick) else _pickRecipe(pick.itemID) end
end

HDG.Controllers:Register("recipeSources", Controller)
