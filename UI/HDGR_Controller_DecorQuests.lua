-- HDG.DecorQuestsController
-- ============================================================================
-- Decor Quests: the filters, the two lists, the page with its box of quests, and the box
-- along the foot. Refresh picks the first of the list when what is picked falls outside it;
-- _autoSelectPending guards re-entrancy across flush cycles, as in Recipe Sources.
-- Click and tooltip handlers are module-level and read what the paint stamped on the
-- frame (row._ed, cell._ed): rows repaint on every scroll.

HDG = HDG or {}
HDG.DecorQuestsController = HDG.DecorQuestsController or {}

local Controller = HDG.DecorQuestsController
local CH = HDG.ControllerHelpers
local P  = HDG.Constants.QUEST_STAGE
local R  = HDG.Constants.RECIPE_STAGE   -- the lists' rows are Recipe Sources'
local QM = HDG.QuestModels
local Pictures = HDG.DecorStageController.Pictures
local VIEW = "decorQuests"

local function _text(key) return HDG.Locale:Get(key) end
local function _read(selector) return HDG.Selectors:Call(selector, HDG.Store:GetState(), {}) end
local function _dispatch(name, payload) CH.Mechanics.DispatchNamed(name, payload) end

local TICK = "|A:common-icon-checkmark:12:12|a "
local WHITE = "Interface\\Buttons\\WHITE8X8"

local _autoSelectPending = false   -- set before an auto-pick; cleared on the next Refresh

-- ===== Picking ================================================================

local function _pickDecor(decorID) _dispatch("DQ_SELECT", { viewMode = "decor", decorID = decorID }) end
local function _pickChain(key) _dispatch("DQ_SELECT", { viewMode = "chain", chain = key }) end

-- To a decor or a chain from the other list, its groups unfolded. One the filters hide has
-- to be listed first, or the list would pick another.
local function _goTo(isListed, payload, m)
    if not isListed then _dispatch("DQ_CLEAR_FILTERS", {}) end
    payload.unfold = { QM.UNDERWAY, QM.GroupKey(m) }
    _dispatch("DQ_SELECT", payload)
end
local function _isListed(selector, wanted)
    for _, listed in ipairs(_read(selector)) do
        if listed == wanted then return true end
    end
    return false
end
local function _chainPayload(e, m)
    return { viewMode = "chain", chain = e.key, decorID = m.decorID, chapter = e.campaign and m.lineID or nil }   -- exception(optional): only a campaign has chapters
end
local function _seeChain()
    local e, m = _read("decorQuests.chainOf"), _read("decorQuests.selectedDecor")
    _goTo(_isListed("decorQuests.filteredChains", e), _chainPayload(e, m), e.ms[1])
end

-- A decor of By Zone's, in By Decor.
function Controller.ShowDecor(m)
    _goTo(_isListed("decorQuests.filtered", m), { viewMode = "decor", decorID = m.decorID }, m)
end

-- By Decor | By Chain: the decor's chain, and back to the decor picked among the chain's. By Zone
-- keeps a pick of its own, and leaves theirs as they were.
local function _onMode(mode)
    local from = _read("decorQuests.viewMode")
    if from == mode then return end
    if mode == "zone" or from == "zone" then return CH.Mechanics.SetUITransientView(VIEW, "viewMode", mode) end
    local m = _read(mode == "chain" and "decorQuests.selectedDecor" or "decorQuests.chainDecor")
    if not m or mode == "chain" and not m.chainKey then   -- exception(nullable): nothing picked yet, or a lone quest
        return CH.Mechanics.SetUITransientView(VIEW, "viewMode", mode)
    end
    local unfold = { QM.UNDERWAY, QM.GroupKey(m) }
    local payload = mode == "decor" and { viewMode = "decor", decorID = m.decorID } or _chainPayload(_read("decorQuests.chains")[m.chainKey], m)
    payload.unfold = unfold
    _dispatch("DQ_SELECT", payload)
end

-- ===== The lists' rows ========================================================
-- An expansion, what is under way or a kind of its own, over its decor or its chains.

local SIDE_SIZE = 15
local SIDE_ATLAS = { A = "communities-create-button-wow-alliance", H = "communities-create-button-wow-horde" }

local function _layoutListRow(row)
    row._nameFs = HDG.UI.RowText(row, "body", "Text", "LEFT")
    row._howFs  = HDG.UI.RowText(row, "small", "Text", "RIGHT")
    row._howFs:SetPoint("RIGHT", -8, 0)
    row._foldFs = HDG.UI.RowText(row, "body", "TextStatus", "LEFT")
    row._foldFs:SetPoint("LEFT", 6, 0)
    row._barTex = HDG.UI.FootBar(row, 1)
    row._sideTex = row:CreateTexture(nil, "ARTWORK", nil, 2)
    row._sideTex:SetSize(SIDE_SIZE, SIDE_SIZE)
    row._sideTex:SetPoint("RIGHT", row._howFs, "LEFT", -5, 0)
end

local HOW = {
    done    = function(how) return TICK .. HDG.Theme:StateLabel("success", how) end,
    missing = function(how) return HDG.Theme:ColorCode("semantic.warning") .. how .. "|r" end,
}
local function _paintHeader(row, ed)
    HDG.Theme:Register(row, "RowChrome", { header = true })
    row._foldFs:SetText(HDG.UI.CollapsePrefix(ed.collapsed))
    row._nameFs:SetPoint("LEFT", 20, 0)
    row._nameFs:SetText(HDG.Theme:ColorCode("semantic.accent") .. ed.label .. "|r")
    HDG.UI.PaintFootBar(row._barTex, ed.part, HDG.Constants.DECOR_STAGE.LIST_WIDTH - 32, ed.part == 1)
    row._sideTex:Hide()
    return ed.count
end
local function _paintEntry(row, ed)
    row._foldFs:SetText("")
    row._barTex:Hide()
    row._nameFs:SetPoint("LEFT", 12, 0)
    row._nameFs:SetText(HDG.Theme:CollectionLabel(ed.isOwned, ed.name))
    row._sideTex:SetShown(ed.side ~= nil)
    if ed.side then row._sideTex:SetAtlas(SIDE_ATLAS[ed.side]) end
    return ed.tone and HOW[ed.tone](ed.how) or ed.how
end

local function _paintListRow(row, ed)
    row._nameFs:ClearAllPoints()
    local how = ed.kind == "header" and _paintHeader(row, ed) or _paintEntry(row, ed)
    row._howFs:SetText(how)
    row._howFs:SetWidth(math.min(R.HOW_WIDTH, math.ceil(row._howFs:GetUnboundedStringWidth()) + 1))   -- as wide as its words: the name takes the rest
    row._nameFs:SetPoint("RIGHT", row._sideTex:IsShown() and row._sideTex or row._howFs, "LEFT", -6, 0)
    row._nameFs:SetWordWrap(false)
end

local LIST_CLICK = {
    header = function(ed) _dispatch("DQ_TOGGLE_GROUP", { key = ed.group }) end,
    decor  = function(ed) if not HDG.UI.LinkedOnShift(ed.itemID) then _pickDecor(ed.decorID) end end,
    chain  = function(ed) _pickChain(ed.chain) end,
}
local function _onListRowClick(self) LIST_CLICK[self._ed.kind](self._ed) end

-- The whole of a name the row had to cut.
local function _nameTip(self)
    local ed = self._ed
    if ed.kind == "header" or not self._nameFs:IsTruncated() then return nil end   -- exception(nullable): the row says it all
    return { title = ed.name, anchor = "ANCHOR_RIGHT" }
end
local function _clearRowEd(row) row._ed = nil end   -- a pooled row keeps no envelope once released
-- By Zone's list is this one with zones in it (HDGR_Controller_QuestZones.lua).
Controller.ListRow = { Layout = _layoutListRow, Paint = _paintListRow, NameTip = _nameTip, Clear = _clearRowEd }

HDG.Rows:Register("decorQuestsListRow", {
    font    = "body",
    height  = function(_index, ed) return ed.kind == "header" and R.HEADER or R.ROW end,
    factory = HDG.UI.MakeRowFactory({
        layout     = _layoutListRow,
        paint      = _paintListRow,
        laidOutTag = "_dqListLaidOut",
        selectable = true,
        clicks     = "LeftButtonUp",
        wire       = function(row, ed)
            row._ed = ed
            row:SetScript("OnClick", _onListRowClick)
            HDG.TooltipEngine:Attach(row, _nameTip)
        end,
        resetText  = { "_nameFs", "_howFs", "_foldFs" },
        reset      = _clearRowEd,
    }),
    key     = function(ed) return ed.key end,
})

-- ===== The quests box's rows ==================================================
-- A quest or a chapter: its number in a circle, its name, the decor it gives.

local CIRCLE, ICON, ICON_GAP = 20, 21, 3
local NAME_LEFT = 30

local function _iconTip(self) return { title = self._name, anchor = "ANCHOR_LEFT" } end
local function _onIconClick(self) self:GetParent():Click() end

-- A decor's picture, cut to the decor: whole, at this size it is a few pixels in an empty square.
-- The row's click is its own.
function Controller.MakeIcon(row)
    local btn = CreateFrame("Button", nil, row)
    btn:SetSize(ICON, ICON)
    btn._tex = btn:CreateTexture(nil, "ARTWORK")
    btn._tex:SetPoint("CENTER")
    btn:SetScript("OnClick", _onIconClick)
    HDG.TooltipEngine:Attach(btn, _iconTip)
    return btn
end
function Controller.PaintIcon(btn, icon)
    btn._name = icon.name
    HDG.StyleScene.PaintPiece(btn._tex, icon.itemID, ICON, ICON)
    if btn._tex:IsShown() then return end
    HDG.UI.PaintIcon(btn._tex, nil, HDG.Constants.PLACEHOLDER_ICON)   -- the game has sent no picture of it
    btn._tex:SetTexCoord(0, 1, 0, 1)
    btn._tex:SetSize(ICON, ICON)
    btn._tex:Show()
end
local function _makeRewardIcon(row, i)
    local btn = Controller.MakeIcon(row)
    btn:SetPoint("RIGHT", row._endFs, "LEFT", -((i - 1) * (ICON + ICON_GAP)) - 4, 0)
    return btn
end

local function _layoutBoxRow(row)
    row._washTex = row:CreateTexture(nil, "BACKGROUND", nil, 2)   -- under an any-order box's quests, and an opened chapter's
    row._washTex:SetPoint("TOPLEFT", 3, 0)
    row._washTex:SetPoint("BOTTOMRIGHT", -3, 0)
    row._washTex:SetColorTexture(1, 1, 1, 0.05)   -- scheme-invariant: a light wash
    row._edgeTex = row:CreateTexture(nil, "BACKGROUND", nil, 3)
    row._edgeTex:SetPoint("TOPLEFT", 3, 0)
    row._edgeTex:SetPoint("BOTTOMLEFT", 3, 0)
    row._edgeTex:SetWidth(2)
    row._edgeTex:SetTexture(WHITE)
    HDG.UI.ToneTexture(row._edgeTex, "semantic.accent")
    row._circleTex = row:CreateTexture(nil, "ARTWORK", nil, 1)
    row._circleTex:SetSize(CIRCLE, CIRCLE)
    row._circleTex:SetPoint("LEFT", 7, 0)
    row._circleTex:SetTexture(WHITE)
    HDG.UI.CircleMask(row._circleTex)
    row._numFs = HDG.UI.RowText(row, "small", "Text", "CENTER")
    row._numFs:SetPoint("CENTER", row._circleTex, "CENTER")
    row._endFs = HDG.UI.RowText(row, "small", "Text", "RIGHT")
    row._endFs:SetPoint("RIGHT", -6, 0)
    row._nameFs = HDG.UI.RowText(row, "body", "Text", "LEFT")
    row._whoFs = HDG.UI.RowText(row, "small", "Text", "LEFT")
    row._whoFs:SetPoint("TOPLEFT", row._nameFs, "BOTTOMLEFT", 0, -1)
    row._whoFs:SetPoint("RIGHT", row._nameFs, "RIGHT")
    row._whoFs:SetWordWrap(false)
    row._icons = {}
    for i = 1, P.REWARDS do row._icons[i] = _makeRewardIcon(row, i) end
end

local MARK_TEXT = { done = "|A:common-icon-checkmark:12:12|a", warband = HDG.Constants.DQ_WARBAND_ICON }

local function _paintNumber(row, ed)
    row._circleTex:Show()
    HDG.UI.ToneTexture(row._circleTex, ed.isNext and "semantic.accent" or "surface.panel_header")
    row._numFs:SetText(ed.mark and MARK_TEXT[ed.mark] or ed.isNext and HDG.Theme:ColorCode("surface.canvas") .. ed.num .. "|r" or ed.num)
end
local function _paintIcons(row, icons)
    for i, btn in ipairs(row._icons) do
        local icon = icons[#icons + 1 - i]   -- from the right
        btn:SetShown(icon ~= nil)
        if icon then Controller.PaintIcon(btn, icon) end
    end
end

local function _nameColour(ed)
    if ed.isNext then return HDG.Theme:ColorCode("semantic.accent") .. (ed.title or ed.name) .. "|r" end   -- exception(optional): a quest has a title, a chapter a name
    if ed.mark == "done" then return HDG.Theme:StateLabel("success", ed.title or ed.name) end   -- exception(optional): likewise
    return ed.title or ed.name   -- exception(optional): likewise
end
local function _paintNumbered(row, ed, endText)
    _paintNumber(row, ed)
    _paintIcons(row, ed.icons)
    row._endFs:SetText(endText)
    row._nameFs:SetText(_nameColour(ed))
    row._whoFs:SetText(ed.who or "")   -- exception(optional): only a short ladder names its givers
    row._nameFs:SetPoint("LEFT", NAME_LEFT, ed.who and 7 or 0)
    row._nameFs:SetPoint("RIGHT", row._endFs, "LEFT", -#ed.icons * (ICON + ICON_GAP) - 5, ed.who and 7 or 0)
end

local BOX_PAINT = {}
function BOX_PAINT.step(row, ed) _paintNumbered(row, ed, ed.isOptional and _text("DQ_OPTIONAL") or "") end
function BOX_PAINT.chapter(row, ed) _paintNumbered(row, ed, ed.isPlain and "" or ed.count .. " " .. HDG.UI.CollapsePrefix(not ed.isOpen)) end
function BOX_PAINT.zone(row, ed)
    row._nameFs:SetPoint("BOTTOMLEFT", 7, 3)
    row._nameFs:SetText(HDG.Theme:ColorCode("semantic.accent") .. ed.label .. "|r")
end
function BOX_PAINT.any(row, ed)
    row._nameFs:SetPoint("LEFT", 9, 0)
    row._nameFs:SetText(ed.label)
end
function BOX_PAINT.fold(row, ed)
    row._nameFs:SetPoint("LEFT", 9, 0)
    row._nameFs:SetText(HDG.UI.CollapsePrefix(true) .. " " .. ed.label)
end
function BOX_PAINT.character(row, ed)
    row._endFs:SetText(ed.isDone and TICK .. HDG.Theme:StateLabel("success", ed.text) or ed.text)
    row._nameFs:SetPoint("LEFT", 7, 0)
    row._nameFs:SetPoint("RIGHT", row._endFs, "LEFT", -6, 0)
    row._nameFs:SetText(HDG.Theme:ClassName(ed.name, ed.classFile))
end
function BOX_PAINT.note(row, ed)
    row._nameFs:SetPoint("LEFT", 7, 0)
    row._nameFs:SetPoint("RIGHT", -6, 0)
    row._nameFs:SetText(ed.text)
end

local function _paintBoxRow(row, ed)
    row._nameFs:ClearAllPoints()
    row._nameFs:SetWordWrap(ed.kind == "note")
    row._circleTex:Hide()
    for _, part in ipairs({ "_numFs", "_endFs", "_whoFs" }) do row[part]:SetText("") end
    for _, btn in ipairs(row._icons) do btn:Hide() end
    row._washTex:SetShown(ed.inBox == true)
    row._edgeTex:SetShown(ed.inBox == true)
    BOX_PAINT[ed.kind](row, ed)
end

local BOX_CLICK = {
    fold    = function(ed) _dispatch("DQ_OPEN_FOLD", { key = ed.foldKey }) end,
    chapter = function(ed) _dispatch("DQ_TOGGLE_CHAPTER", { lineID = ed.lineID }) end,
    step    = function(ed)
        local on = _read("decorQuests.pickOn")
        _dispatch("DQ_PICK_STEP", { key = on.key, quest = ed.quest, tracked = on.tracked })
    end,
}
local function _onBoxRowClick(self) BOX_CLICK[self._ed.kind](self._ed) end

local STEP_TIP = { done = "DQ_STEP_TIP_AGAIN", warband = "DQ_STEP_TIP_WARBAND", todo = "DQ_STEP_TIP" }
local BOX_TIP = {
    step    = function(ed) return { title = ed.title, body = not ed.isPlain and _text(STEP_TIP[ed.mark or "todo"]) or nil, anchor = "ANCHOR_LEFT" } end,   -- exception(optional): one not done has no mark
    chapter = function(ed) return { title = ed.name, body = not ed.isPlain and _text(ed.isOpen and "DQ_CHAPTER_HIDE_TIP" or "DQ_CHAPTER_SHOW_TIP") or nil, anchor = "ANCHOR_LEFT" } end,
}
local function _boxRowTip(self)
    local tip = BOX_TIP[self._ed.kind]
    return tip and tip(self._ed)   -- exception(nullable): the rest say it all
end

HDG.Rows:Register("questBoxRow", {
    font    = "body",
    height  = function(_index, ed) return QM.RowHeight(ed) end,
    factory = HDG.UI.MakeRowFactory({
        layout     = _layoutBoxRow,
        paint      = _paintBoxRow,
        laidOutTag = "_dqBoxLaidOut",
        selectedFn = function(ed) return ed.isNext == true end,
        clicks     = "LeftButtonUp",
        wire       = function(row, ed)
            row._ed = ed
            local isLive = BOX_CLICK[ed.kind] ~= nil and not ed.isPlain
            row:SetScript("OnClick", isLive and _onBoxRowClick or nil)
            row:EnableMouse(isLive or BOX_TIP[ed.kind] ~= nil)
            HDG.TooltipEngine:Attach(row, _boxRowTip)
        end,
        resetText  = { "_nameFs", "_whoFs", "_endFs", "_numFs" },
        reset      = _clearRowEd,
    }),
    key     = function(ed) return ed.key end,
})

-- ===== A chain's decor, each a tile ===========================================

local TILE_PARTS = { "bg", "icon", "_nameFs", "_check" }

-- The frame, `high` above the name, in the middle of a cell of this width. Returns its width.
local function _fitFrame(cell, width, high)
    local wide = math.min(width, math.floor(high * P.TILE_SHAPE))
    wide = wide - (width - wide) % 2   -- its middle on a whole pixel
    cell.bg:ClearAllPoints()
    cell.bg:SetPoint("TOP")
    cell.bg:SetSize(wide, high)
    cell._nameFs:ClearAllPoints()   -- a name may be wider than the frame
    cell._nameFs:SetPoint("TOP", cell.bg, "BOTTOM", 0, -1)
    cell._nameFs:SetSize(width - 2, Pictures.NAME_HEIGHT - 1)
    return wide
end

-- The tile, for By Chain and By Zone: a decor in its frame, its name under it in the room.
local function _layoutTile(cell, cfg, onClick, tip)
    Pictures.LayoutPiece(cell, cfg)
    HDG.Theme:Register(cell._nameFs, "TextOnPicture")   -- it stands in the room, not on a panel
    cell:SetScript("OnClick", onClick)
    HDG.TooltipEngine:Attach(cell, tip)
end
local function _paintTile(cell, ed, cfg, width, isPicked)
    cell:Show()
    cell._ed = ed
    Pictures.ShowParts(cell, cfg, TILE_PARTS)
    cell:SetWidth(width)
    local high = cfg.cellHeight - Pictures.NAME_HEIGHT
    local wide = _fitFrame(cell, width, high)   -- the tiles' size is the page's: a pooled cell takes the new one
    local edge = Pictures.Edge(wide)   -- a big tile's frame is thicker
    HDG.StyleScene.PaintPiece(cell.icon, ed.itemID, wide - 2 * edge, high - 2 * edge)
    cell._check:SetPoint("TOPRIGHT", cell.bg, "TOPRIGHT", -edge, -edge)
    HDG.CardGrid:PaintSelected(cell, isPicked)
    cell._check:SetShown(ed.isOwned)
    cell._nameFs:SetText(isPicked and HDG.Theme:ColorCode("ondark.accent") .. ed.name .. "|r" or ed.name)
end
Controller.Tile = { Layout = _layoutTile, Paint = _paintTile }

-- The picked decor, as last read from the Store: the tiles mark it.
local _pickID
local function _isPicked(ed) return ed.decorID == _pickID end

local function _onTileClick(self)
    if HDG.UI.LinkedOnShift(self._ed.itemID) then return end
    local e, m = _read("decorQuests.selectedChain"), _read("decorQuests.models").byDecor[self._ed.decorID]
    _dispatch("DQ_SELECT", _chainPayload(e, m))
end

HDG.CardGrid:RegisterCellKind("questDecorTile", {
    template = "Button",
    initFunc = function(cell, ed, cfg)
        if not cell._laidOut then
            _layoutTile(cell, cfg, _onTileClick, _nameTip)
            cell._laidOut = true
        end
        _paintTile(cell, ed, cfg, ed.fullWidth and P.TILES_WIDTH - P.TILES_GUTTER or cfg.cellSize, _isPicked(ed))
    end,
    resetFunc = function(_pool, cell) cell._ed = nil end,
})

local PICK_PATHS = { "session.ui.decorQuests", "session.resolvers.catalog.tick", "account.collection" }

-- The tiles' mark follows the Store: a click, another chain, a decor that arrives.
local function _markTiles(rootFrame)
    local grid = HDG.UI.W(rootFrame, "decorQuestsPagePanel.tiles")
    local mark = HDG.UI.SelectionMarks(grid, grid._scrollBox, _isPicked)
    local function picked()
        local m = _read("decorQuests.chainDecor")
        return m and m.decorID   -- exception(nullable): nothing picked yet
    end
    _pickID = picked()
    HDG.Store:Subscribe(function(_, invalidation)
        if not HDG.Paths.MatchesAny(PICK_PATHS, invalidation) then return end
        local decorID = picked()
        if decorID == _pickID then return end
        _pickID = decorID
        mark(decorID, true)
    end)
end

-- A long list of quests opens at the one to do next; a quest clicked in it stays where it is.
local function _isNext(ed) return ed.isNext == true end
local function _revealNext(rootFrame)
    local box = HDG.UI.W(rootFrame, "decorQuestsBoxPanel.rows")
    local function page()
        local ui = HDG.Store:GetState().session.ui.decorQuests
        return ui.viewMode == "chain" and ui.selectedChain or ui.selectedDecorID   -- exception(nullable): nothing picked yet
    end
    local shown = page()
    local function reveal() HDG.UI.QueueSelectionReveal(box._scrollBox, _isNext) end
    box:HookScript("OnShow", reveal)
    HDG.Store:Subscribe(function()
        local now = page()
        if now == shown then return end
        shown = now
        reveal()
    end)
end

-- ===== Filters ================================================================

-- One chip per tick, under the search: a click takes it off.
HDG.ChipStrip:RegisterCellKind("questFilterChip", {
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
        chip:SetScript("OnClick", function() _dispatch("DQ_TOGGLE_FILTER", { tick = item.tick }) end)
    end,
    sizer = function(item, cfg) return HDG.ChipStrip:DefaultChipSizer({ label = item.label }, cfg) end,
})

local SEARCH_BOX = "decorQuestsListPanel.search"

-- Clear all blanks the box itself: a focused box is left alone by UI.ReconcileSearchBox.
function Controller:_wireFilters(rootFrame)
    local onClick = HDG.UI.OnClick
    HDG.UI.WireSearchBox(rootFrame, SEARCH_BOX, VIEW, "searchQuery")
    onClick(rootFrame, "decorQuestsListPanel.filtersBtn", function()
        CH.Mechanics.SetUITransientView(VIEW, "menusOpen", not _read("decorQuests.menusOpen"))
    end)
    HDG.UI.W(rootFrame, "decorQuestsListPanel.filtersBtn"):SetLinkTarget(rootFrame.panels.decorQuestsBarPanel)
    for _, mode in ipairs({ "decor", "chain", "zone" }) do
        onClick(rootFrame, "decorQuestsListPanel.mode_" .. mode, function() _onMode(mode) end)
    end
    onClick(rootFrame, "decorQuestsListPanel.todo", function() _dispatch("DQ_TOGGLE_TODO") end)
    onClick(rootFrame, "decorQuestsListPanel.currentZone", function() _dispatch("DQ_TOGGLE_CURRENT_ZONE") end)
    onClick(rootFrame, "decorQuestsListPanel.resetFilters", function()
        _dispatch("DQ_CLEAR_FILTERS", {})
        HDG.UI.W(rootFrame, SEARCH_BOX):SetText("")
    end)
end

-- ===== Wiring =================================================================

local function _isDecor(ed, decorID) return decorID ~= nil and ed.kind == "decor" and ed.decorID == decorID end
local function _isChain(ed, key) return key ~= nil and ed.kind == "chain" and ed.chain == key end

-- The arrow keys walk what is listed.
local function _walker(rows, picked, matches, pick)
    return function(dir)
        local id = HDG.Store:GetState().session.ui.decorQuests[picked]
        local next = HDG.ListWalk.Step(_read(rows), dir, function(ed) return matches(ed, id) end)
        if next then pick(next) end   -- exception(nullable): an empty list has no next
    end
end

function Controller:_wireLists(rootFrame)
    local decor, chains = HDG.UI.W(rootFrame, "decorQuestsListPanel.decorList"), HDG.UI.W(rootFrame, "decorQuestsListPanel.chainList")
    decor:WireStoreSelectionSync("session.ui.decorQuests.selectedDecorID", _isDecor)
    chains:WireStoreSelectionSync("session.ui.decorQuests.selectedChain", _isChain)
    HDG.UI.WireArrowKeys(decor, _walker("decorQuests.decorRows", "selectedDecorID", _isDecor, function(ed) _pickDecor(ed.decorID) end))
    HDG.UI.WireArrowKeys(chains, _walker("decorQuests.chainRows", "selectedChain", _isChain, function(ed) _pickChain(ed.chain) end))
    _markTiles(rootFrame)
    _revealNext(rootFrame)
end

-- ----- The page's buttons -----

-- The quest arrow or a waypoint to where the quest starts; the vendor's waypoint once it is done.
local function _onWay()
    local way = _read("decorQuests.footWay")
    if way then return HDG.Waypoints:FollowQuestStep(way) end   -- exception(nullable): the vendor's, or a quest this character can't take
    HDG.UI.WaypointToVendor(_read("decorQuests.footSpot"))
end
local function _onMap()
    local s = _read("decorQuests.footSpot")
    HDG.Waypoints:ShowOnMap(s.mapID, s.x, s.y, s.name, s.num, s.face)
end
local function _wayTip()
    local way = _read("decorQuests.footWay")
    local key = way and (way.questID and "DQ_ARROW_TIP" or "DQ_WAY_TIP") or "DQ_WAY_VENDOR_TIP"   -- exception(nullable): the vendor's
    return { title = _text(key):format(way and way.title or _read("decorQuests.footSpot").name), anchor = "ANCHOR_TOP" }
end
local function _mapTip() return { title = _text("DQ_SHOW_MAP_TIP"):format(_read("decorQuests.footSpot").name), anchor = "ANCHOR_TOP" } end
local function _trackTip(selector)
    return function()
        local t = _read(selector)
        return { title = t.on and _text("DQ_TRACK_STOP_TIP") or t.again and _text("DQ_TRACK_AGAIN_TIP") or t.tip, anchor = "ANCHOR_TOP" }
    end
end

-- Every decor of the chain, picked in Decor; one alone is shown there.
local function _onShowInDecor()
    local e, m = _read("decorQuests.selectedChain"), _read("decorQuests.subject").m
    CH.Mechanics.JumpToDecor(m.itemID)
    if _read("decorQuests.isDecorPage") or #e.ms == 1 then return end
    local rows = {}
    for i, piece in ipairs(e.ms) do rows[i] = { itemID = piece.itemID, variantKey = piece.itemID .. ":base" } end
    _dispatch("DECOR_PICK", { op = "set", rows = rows, focus = m.itemID .. ":base", anchor = m.itemID .. ":base" })
end
local function _toggleFold() _dispatch("DQ_TOGGLE_PICK") end
local function _toggleTab() CH.Mechanics.SetUITransientView(VIEW, "boxTab", _read("decorQuests.isCharacters") and "quests" or "characters") end
local function _onBack()
    local on = _read("decorQuests.pickOn")
    _dispatch("DQ_PICK_STEP", { key = on.key, tracked = on.tracked })
end

local PAGE_CLICKS = {
    ["decorQuestsListPanel.mapAllBtn"]       = function() HDG.Waypoints:MapAll(_read("decorQuests.mapPlaces")) end,
    ["decorQuestsListPanel.clearPinsBtn"]    = function() HDG.Waypoints:ClearAllMapPins() end,
    ["decorQuestsListPanel.trackerBtn"]      = function() _dispatch("DQ_TRACKER_TOGGLE") end,
    ["decorQuestsPagePanel.showInDecorBtn"]  = _onShowInDecor,
    ["decorQuestsBoxPanel.tabBtn"]           = _toggleTab,
    ["decorQuestsPickPanel.charactersBtn"]   = _toggleTab,
    ["decorQuestsPickPanel.hideBtn"]         = _toggleFold,
    ["decorQuestsPickPanel.showBtn"]         = _toggleFold,
    ["decorQuestsPickPanel.backBtn"]         = _onBack,
    ["decorQuestsPickPanel.waypointBtn"]     = _onWay,
    ["decorQuestsPickPanel.mapBtn"]          = _onMap,
    ["decorQuestsPickPanel.trackBtn"]        = function() CH.Mechanics.TrackDecorQuests(_read("decorQuests.track")) end,
    ["decorQuestsPickPanel.trackCampaignBtn"] = function() CH.Mechanics.TrackDecorQuests(_read("decorQuests.trackCampaign")) end,
    ["decorQuestsPickPanel.chainBtn"]        = _seeChain,
}
local PAGE_TIPS = {
    ["decorQuestsPickPanel.waypointBtn"]      = _wayTip,
    ["decorQuestsPickPanel.mapBtn"]           = _mapTip,
    ["decorQuestsPickPanel.trackBtn"]         = _trackTip("decorQuests.track"),
    ["decorQuestsPickPanel.trackCampaignBtn"] = _trackTip("decorQuests.trackCampaign"),
}

function Controller:_wirePage(rootFrame)
    for id, onClick in pairs(PAGE_CLICKS) do HDG.UI.OnClick(rootFrame, id, onClick) end
    for id, tip in pairs(PAGE_TIPS) do HDG.TooltipEngine:Attach(HDG.UI.W(rootFrame, id), tip) end
    HDG.UI.OnClick(rootFrame, "decorQuestsPagePanel.wowheadBtn", function(btn)
        ---@diagnostic disable-next-line: undefined-field
        HDG.UI:UrlCopyPopup():ShowAt(btn, _read("decorQuests.wowheadUrl"))   -- the popup frame carries ShowAt (Components.lua)
    end)
end

function Controller:Wire(rootFrame)
    self:_wireFilters(rootFrame)
    self:_wireLists(rootFrame)
    self:_wirePage(rootFrame)
end

-- ===== Refresh ================================================================

-- What is picked if it is listed, else the list's first row, whatever group that is in. With
-- every group folded, the first by name.
local function _toPick(listed, picked, rows)
    for _, x in ipairs(listed) do
        if (x.decorID or x.key) == picked then return nil end   -- exception(false-positive): a decor goes by its ID, a chain by its key
    end
    for _, ed in ipairs(rows) do
        if ed.kind ~= "header" then return ed.decorID or ed.chain end   -- exception(false-positive): likewise
    end
    local first = listed[1]
    return first and (first.decorID or first.key)   -- exception(nullable): nothing fits
end

function Controller:Refresh(rootFrame, _ctx)
    if _autoSelectPending then
        _autoSelectPending = false
        return
    end
    local ui = HDG.Store:GetState().session.ui.decorQuests
    HDG.UI.ReconcileSearchBox(rootFrame, SEARCH_BOX, ui.searchQuery)
    if ui.viewMode == "zone" then return end   -- its pick is worked out, never stored (decorQuests.zone)
    local isChain = ui.viewMode == "chain"
    local pick
    if isChain then pick = _toPick(_read("decorQuests.filteredChains"), ui.selectedChain, _read("decorQuests.chainRows"))
    else pick = _toPick(_read("decorQuests.filtered"), ui.selectedDecorID, _read("decorQuests.decorRows")) end
    if not pick then return end
    _autoSelectPending = true
    if isChain then _pickChain(pick) else _pickDecor(pick) end
end

HDG.Controllers:Register("decorQuests", Controller)
