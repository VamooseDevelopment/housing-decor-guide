-- HDGR_ZoneMapWidget.lua
-- ============================================================================
-- Widget kind "zoneMap": a zone's map with a numbered quest pin at every place to go to, the
-- picked one gold and on top, a green tick where every decor is collected, and the player's dot while they are in the zone. Decor Quests'
-- By Zone; Shop by Vendor's map of one place is "vendorMap" (HDGR_AcqMapWidget.lua), whose map
-- and dot these are.
--
-- Binding: { zone = { mapID, pins = { { x, y, num, state, isPicked, quest, name } }, you = { x, y } | nil } }
--   x, y: map percent. state: "open" (blue) | "taken" (all there is in the log: grey) | "later"
--   (not on offer yet: grey, no num) | "done" (collected: green, no num).
-- A click hands the pin's record to widget.onPinClick, the controller's.

HDG = HDG or {}
local Pins = HDG.AcqMapWidget.Pins

local function _pinTip(self) return { title = self._pin.name, anchor = "ANCHOR_RIGHT" } end
local function _onPinClick(self) self._map.onPinClick(self._pin) end

-- A drop of another colour over the quest's blue one.
local function _overDrop(pin, level, art)
    local tex = pin:CreateTexture(nil, "BACKGROUND", nil, level)
    tex:SetAllPoints()
    tex:SetTexture(art)
    return tex
end

local function _tickOn(pin)   -- where a quest's "!" stands
    local tex = pin:CreateTexture(nil, "ARTWORK", nil, 1)
    tex:SetAllPoints(pin._mark)
    tex:SetTexture(HDG.Constants.MAP_PIN.QUEST_TICK)
    return tex
end

local function _buildPin(widget)
    local pin = CreateFrame("Button", nil, widget)
    pin._map = widget
    HDG.Waypoints.BuildFace(pin)
    pin._doneDrop   = _overDrop(pin, 1, HDG.Constants.MAP_PIN.QUEST_DROP_DONE)
    pin._pickedDrop = _overDrop(pin, 2, HDG.Constants.MAP_PIN.QUEST_DROP_PICKED)
    pin._tick       = _tickOn(pin)
    pin:SetScript("OnClick", _onPinClick)
    HDG.TooltipEngine:Attach(pin, _pinTip)
    return pin
end

local function _paintPin(pin, rec)
    pin._pin = rec
    HDG.Waypoints.PaintFace(pin, rec.num, "quest")
    local look, isDone = { isPicked = rec.isPicked }, rec.state == "done"
    HDG.Theme:Register(pin._num, "PinNumber", look)
    HDG.Theme:Register(pin._mark, "PinMark", look)
    HDG.Theme:Register(pin._tick, "PinMark", look)
    pin._pickedDrop:SetShown(rec.isPicked)
    pin._doneDrop:SetShown(isDone)
    pin._questDrop:SetDesaturated(rec.state ~= "open")
    pin._mark:SetDesaturated(true)   -- a grey "!", as the game draws a quest not open to you yet
    pin._mark:SetShown(rec.state == "later")
    pin._tick:SetShown(isDone)
end

local function _placePin(widget, canvas, i, rec)
    local pin = widget._pins[i] or _buildPin(widget)   -- exception(nullable): made the first time a zone has so many
    widget._pins[i] = pin
    _paintPin(pin, rec)
    Pins.Anchor(pin, canvas, "BOTTOM", rec.x / 100, rec.y / 100)
    -- Lower down the map is nearer the eye, as on the world map; the picked one over them all.
    pin:SetFrameLevel(canvas:GetFrameLevel() + 2 + math.floor(rec.y) + (rec.isPicked and 101 or 0))
end

local function _placeYou(widget, canvas, you)
    if not you then return end   -- exception(nullable): the player is elsewhere
    widget._you = widget._you or Pins.BuildPlayer(canvas)
    Pins.Anchor(widget._you, canvas, "CENTER", you.x / 100, you.y / 100)
    widget._you:SetFrameLevel(canvas:GetFrameLevel() + 1)
end

local function _push(widget, values)
    local zone = values.zone
    for _, pin in ipairs(widget._pins) do pin:Hide() end
    if widget._you then widget._you:Hide() end   -- exception(nullable): made the first time the player is in a zone shown
    if not zone then return HDG.MapRenderer:Clear(widget) end   -- exception(nullable): another view, or nothing listed
    local canvas, artMapID = HDG.MapRenderer:Render(widget, zone.mapID)
    if not canvas or artMapID ~= zone.mapID then return end   -- exception(boundary): no art of its own; the pins would land wrong on its parent's
    for i, rec in ipairs(zone.pins) do _placePin(widget, canvas, i, rec) end
    _placeYou(widget, canvas, zone.you)
end

HDG.WidgetTypes:Register("zoneMap", {
    build = function(parent)
        local frame = CreateFrame("Frame", nil, parent)
        frame._pins = {}
        return frame
    end,
    dispatch     = { fields = { "zone" }, push = _push },
    requiresFont = function() return false end,
    specFields   = {},
})
