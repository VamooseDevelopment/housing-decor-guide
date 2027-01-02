-- HDG.QuestZonesController
-- ============================================================================
-- Decor Quests, By Zone: the zones, the zone's map and decor, the box of givers and their
-- quests, and the picked quest along the foot. What is picked is worked out
-- (decorQuests.zone, .zonePick): only a click is stored. The rows' and the tiles' parts are the
-- other two views' (HDGR_Controller_DecorQuests.lua).

HDG = HDG or {}
HDG.QuestZonesController = HDG.QuestZonesController or {}

local Controller = HDG.QuestZonesController
local CH = HDG.ControllerHelpers
local R  = HDG.Constants.RECIPE_STAGE
local S  = HDG.Constants.ZONE_STAGE
local QM = HDG.QuestModels
local DQ = HDG.DecorQuestsController
local Pictures = HDG.DecorStageController.Pictures

local VIEW = "decorQuests"

local function _text(key) return HDG.Locale:Get(key) end
local function _read(selector) return HDG.Selectors:Call(selector, HDG.Store:GetState(), {}) end
local function _dispatch(name, payload) CH.Mechanics.DispatchNamed(name, payload) end

-- ===== The zones ==============================================================

-- The zone shown, as last read from the Store: the list marks it.
local _shownMap
local function _isShown(ed) return ed.kind == "zone" and ed.map == _shownMap end

local function _pickZone(ed) _dispatch("DQ_PICK_ZONE", { mapID = ed.map }) end
local function _onListRowClick(self)
    local ed = self._ed
    if ed.kind == "header" then return _dispatch("DQ_TOGGLE_GROUP", { key = ed.group }) end
    _pickZone(ed)
end

HDG.Rows:Register("questZoneListRow", {
    font    = "body",
    height  = function(_index, ed) return ed.kind == "header" and R.HEADER or R.ROW end,
    factory = HDG.UI.MakeRowFactory({
        layout     = DQ.ListRow.Layout,
        paint      = DQ.ListRow.Paint,
        laidOutTag = "_dqListLaidOut",
        selectedFn = _isShown,
        clicks     = "LeftButtonUp",
        wire       = function(row, ed)
            row._ed = ed
            row:SetScript("OnClick", _onListRowClick)
            HDG.TooltipEngine:Attach(row, DQ.ListRow.NameTip)
        end,
        resetText  = { "_nameFs", "_howFs", "_foldFs" },
        reset      = DQ.ListRow.Clear,
    }),
    key     = function(ed) return ed.key end,
})

-- ===== Picking in a zone ======================================================

local function _pickQuest(quest)
    local pick = _read("decorQuests.zonePick")
    _dispatch("DQ_PICK_IN_ZONE", { mapID = _read("decorQuests.zone").map, quest = quest, decorID = pick.m.decorID })
end

-- ===== The box of givers ======================================================

local CIRCLE, TICK, ICON, ICON_GAP = 18, 12, 21, 3
local NAME_LEFT, NAME_TOP = 30, 5
local WHITE = "Interface\\Buttons\\WHITE8X8"

local function _layoutBoxRow(row)
    row._circleTex = row:CreateTexture(nil, "ARTWORK", nil, 1)
    row._circleTex:SetSize(CIRCLE, CIRCLE)
    row._circleTex:SetPoint("LEFT", 6, -1)
    row._circleTex:SetTexture(WHITE)
    HDG.UI.CircleMask(row._circleTex)
    row._tickTex = row:CreateTexture(nil, "ARTWORK", nil, 2)
    row._tickTex:SetSize(TICK, TICK)
    row._tickTex:SetPoint("CENTER", row._circleTex, "CENTER")
    row._tickTex:SetTexture(HDG.Constants.MAP_PIN.QUEST_TICK)
    row._numFs = HDG.UI.RowText(row, "small", "MapPinNumber", "CENTER")
    row._numFs:SetPoint("CENTER", row._circleTex, "CENTER")
    row._giverFs = HDG.UI.RowText(row, "body", "TextHeading", "LEFT")
    row._giverFs:SetPoint("LEFT", NAME_LEFT, -1)
    row._giverFs:SetPoint("RIGHT", -6, -1)
    row._giverFs:SetWordWrap(false)
    row._nameFs = HDG.UI.RowText(row, "body", "TextStatus", "LEFT")
    row._nameFs:SetPoint("TOPLEFT", NAME_LEFT, -NAME_TOP)
    row._nameFs:SetWordWrap(true)
    row._logFs = HDG.UI.RowText(row, "small", "Text", "RIGHT")
    row._noteFs = HDG.UI.RowText(row, "body", "Text", "LEFT")
    row._noteFs:SetPoint("TOPLEFT", 7, -NAME_TOP)
    row._noteFs:SetPoint("RIGHT", -6, 0)
    row._noteFs:SetWordWrap(true)
    row._icons = {}
end

-- At the right of the name; more than a few, on a line of their own under it.
local function _paintIcons(row, ed)
    for i, icon in ipairs(ed.icons) do
        local btn = row._icons[i] or DQ.MakeIcon(row)   -- exception(nullable): made the first time a row has so many
        row._icons[i] = btn
        DQ.PaintIcon(btn, icon)
        btn:ClearAllPoints()
        if ed.isUnder then btn:SetPoint("BOTTOMLEFT", NAME_LEFT + (i - 1) * (ICON + ICON_GAP), 2)
        else btn:SetPoint("TOPRIGHT", -6 - (#ed.icons - i) * (ICON + ICON_GAP), -2) end
        btn:Show()
    end
end

local BOX_PAINT = {}
function BOX_PAINT.giver(row, ed)
    row._giverFs:SetText(ed.name)
    row._circleTex:SetShown(ed.state ~= nil)
    if not ed.state then return end   -- a stop's second giver stands under its pin
    local look = { look = ed.state, isPicked = ed.isPicked }
    HDG.Theme:Register(row._circleTex, "PinDisc", look)
    HDG.Theme:Register(row._numFs, "PinNumber", look)
    HDG.Theme:Register(row._tickTex, "PinMark", look)
    row._numFs:SetText(ed.num or ed.state ~= "done" and "!" or "")   -- exception(nullable): off the walk, as its pin
    row._tickTex:SetShown(ed.state == "done")
end
function BOX_PAINT.quest(row, ed)
    row._nameFs:SetWidth(ed.width)
    row._nameFs:SetText(ed.title)
    _paintIcons(row, ed)
    local word = ed.word
    row._logFs:SetText(word and (word.isGood and HDG.Theme:StateLabel("success", word.text) or word.text) or "")   -- exception(nullable): one to pick up needs none
    row._logFs:ClearAllPoints()
    row._logFs:SetPoint("TOPRIGHT", -8 - (ed.isUnder and 0 or #ed.icons * (ICON + ICON_GAP)), -NAME_TOP - 1)
end
function BOX_PAINT.note(row, ed) row._noteFs:SetText(ed.text) end

local BOX_TEXTS = { "_numFs", "_giverFs", "_nameFs", "_logFs", "_noteFs" }
local function _paintBoxRow(row, ed)
    for _, part in ipairs(BOX_TEXTS) do row[part]:SetText("") end
    row._circleTex:Hide()
    row._tickTex:Hide()
    for _, btn in ipairs(row._icons) do btn:Hide() end
    BOX_PAINT[ed.kind](row, ed)
end

local function _isPicked(ed) return ed.kind == "quest" and ed.isPicked end   -- a giver's is its disc's
local function _onQuestClick(self) _pickQuest(self._ed.quest) end

HDG.Rows:Register("questZoneBoxRow", {
    font    = "body",
    height  = function(_index, ed) return QM.ZoneRowHeight(ed) end,
    factory = HDG.UI.MakeRowFactory({
        layout     = _layoutBoxRow,
        paint      = _paintBoxRow,
        laidOutTag = "_dqZoneBoxLaidOut",
        selectedFn = _isPicked,
        clicks     = "LeftButtonUp",
        wire       = function(row, ed)
            row._ed = ed
            row:SetScript("OnClick", ed.kind == "quest" and _onQuestClick or nil)
            row:EnableMouse(ed.kind == "quest")
        end,
        resetText  = BOX_TEXTS,
        reset      = DQ.ListRow.Clear,
    }),
    key     = function(ed) return ed.key end,
})

-- ===== The decor, in pictures =================================================

local PICTURE_PAD = 14

local function _onTileClick(self)
    local ed = self._ed
    if HDG.UI.LinkedOnShift(ed.itemID) then return end
    _dispatch("DQ_PICK_IN_ZONE", { mapID = _read("decorQuests.zone").map, decorID = ed.decorID })
end
local function _tileTip(self)
    if not self._nameFs:IsTruncated() then return nil end   -- exception(nullable): the tile says it all
    return { title = self._ed.name, anchor = "ANCHOR_RIGHT" }
end
HDG.CardGrid:RegisterCellKind("questZoneTile", {
    template = "Button",
    initFunc = function(cell, ed, cfg)
        if not cell._laidOut then
            DQ.Tile.Layout(cell, cfg, _onTileClick, _tileTip)
            cell._laidOut = true
        end
        DQ.Tile.Paint(cell, ed, cfg, cfg.cellSize, ed.isPicked)
    end,
    resetFunc = function(_pool, cell) cell._ed = nil end,
})

-- The picked decor beside its quest; a click shows all its quests.
local function _onPictureClick(self)
    if HDG.UI.LinkedOnShift(self._ed.itemID) then return end
    DQ.ShowDecor(_read("decorQuests.zonePick").m)
end
local function _pictureTip(self) return { title = self._ed.name, body = _text("DQ_OPEN_BY_DECOR"), anchor = "ANCHOR_RIGHT" } end

HDG.CardGrid:RegisterCellKind("questZonePicture", {
    template = "Button",
    initFunc = function(cell, ed)
        if not cell._laidOut then
            Pictures.LayoutStrip(cell, _onPictureClick)
            HDG.TooltipEngine:Attach(cell, _pictureTip)
            cell._laidOut = true
        end
        cell._ed = ed
        HDG.CardGrid:PaintSelected(cell, false)
        HDG.StyleScene.PaintPiece(cell.icon, ed.itemID, S.PICTURE_WIDTH - 2 * PICTURE_PAD, S.PICTURE - 2 * PICTURE_PAD)
    end,
})

-- ===== Wiring =================================================================

local function _onMap()
    local s = _read("decorQuests.zoneSpot")
    HDG.Waypoints:ShowOnMap(s.mapID, s.x, s.y, s.name, s.num, s.face)
end
local function _wayTip()
    local way = _read("decorQuests.zoneWay")
    return { title = _text(way.questID and "DQ_ARROW_TIP" or "DQ_WAY_TIP"):format(way.title), anchor = "ANCHOR_TOP" }
end
local function _mapTip() return { title = _text("DQ_SHOW_MAP_TIP"):format(_read("decorQuests.zoneSpot").name), anchor = "ANCHOR_TOP" } end
local function _trackTip()
    local t = _read("decorQuests.zoneTrack")
    return { title = t.on and _text("DQ_TRACK_STOP_TIP") or t.tip, anchor = "ANCHOR_TOP" }
end

local CLICKS = {
    ["decorQuestsListPanel.mapZonesBtn"] = function() HDG.Waypoints:MapAll(_read("decorQuests.allZonePlaces")) end,
    ["questZonesPagePanel.mapAllBtn"]    = function() HDG.Waypoints:MapAll(_read("decorQuests.zonePlaces")) end,
    ["questZonesPickPanel.waypointBtn"]  = function() HDG.Waypoints:FollowQuestStep(_read("decorQuests.zoneWay")) end,
    ["questZonesPickPanel.mapBtn"]       = _onMap,
    ["questZonesPickPanel.trackBtn"]     = function() CH.Mechanics.TrackDecorQuests(_read("decorQuests.zoneTrack")) end,
}
local TIPS = {
    ["questZonesPickPanel.waypointBtn"] = _wayTip,
    ["questZonesPickPanel.mapBtn"]      = _mapTip,
    ["questZonesPickPanel.trackBtn"]    = _trackTip,
}

-- The list's mark follows the zone shown: a click, a search, the player crossing into another.
-- And a quest picked by its pin or its decor scrolls into view.
local function _followPick(list, box)
    local mark, shownQuest = HDG.UI.SelectionMarks(list, list._scrollBox, _isShown), nil
    local function read()
        local zone, pick = _read("decorQuests.zone"), _read("decorQuests.zonePick")
        return zone and zone.map, pick and pick.quest.q   -- exception(nullable): another view, or nothing to pick up there
    end
    _shownMap, shownQuest = read()
    HDG.Store:Subscribe(function()
        local ui = HDG.Store:GetState().account.ui
        if not ui.mainWindowShown or ui.view ~= VIEW then return end   -- reading the zone works them all out; coming back is an action, and reads it again
        local map, quest = read()
        if map ~= _shownMap then
            _shownMap = map
            mark(map)
        end
        if quest == shownQuest then return end
        shownQuest = quest
        if quest then HDG.UI.QueueSelectionReveal(box._scrollBox, _isPicked) end
    end)
end

function Controller:Wire(rootFrame)
    for id, onClick in pairs(CLICKS) do HDG.UI.OnClick(rootFrame, id, onClick) end
    for id, tip in pairs(TIPS) do HDG.TooltipEngine:Attach(HDG.UI.W(rootFrame, id), tip) end
    local list = HDG.UI.W(rootFrame, "decorQuestsListPanel.zoneList")
    HDG.UI.WireArrowKeys(list, function(dir)
        local next = HDG.ListWalk.Step(_read("decorQuests.zoneRows"), dir, _isShown)
        if next then _pickZone(next) end   -- exception(nullable): an empty list has no next
    end)
    _followPick(list, HDG.UI.W(rootFrame, "questZonesBoxPanel.rows"))
    HDG.UI.W(rootFrame, "questZonesPagePanel.map").onPinClick = function(pin) _pickQuest(pin.quest) end
end

function Controller:Refresh(_rootFrame, _ctx) end   -- its marks follow the Store (_followPick)

HDG.Controllers:Register("questZones", Controller)
