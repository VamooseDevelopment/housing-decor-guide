-- HDG.AcqMapWidget
--
-- Custom widget kind "vendorMap" -- renders a zone map into the host frame
-- with the world map's own pin at the selected place and (optionally) a
-- player pin if the player is currently on the same map.
--
-- Binding: { mapPoint = "acq.selected.mapPoint" }. mapPoint shape:
--   { mapID, x, y, name, zone [, face] [, num] }    or    nil  (no vendor selected)
--   face, num: what the pin carries, as on the world map (HDG.Waypoints.PaintFace): "recipe" a
--   book, "quest" its num or a gold mark, nil the decor vendor's bag.
--
-- Map rendering delegates to HDG.MapRenderer (ported from VFN). Pin click:
--   left  -> HDG.Waypoints:Set       (the Waypoint button's action)
--   right -> HDG.Waypoints:ShowOnMap (the Map button's action)
-- Through the shared facade like every other Map/Waypoint control: it guards combat,
-- checks the zone takes waypoints, honours the TomTom setting and says what happened.
--
-- One place pin per widget; no pooling. Player pin is one more, appended
-- when GetPlayerMapPosition returns coordinates on the same map.

HDG                = HDG or {}
HDG.AcqMapWidget   = HDG.AcqMapWidget or {}

local PLAYER_PX     = 20
local PLAYER_HIT_PX = 24

-- _label / _onLeftClick / _onRightClick hang off the pin: it is reused from place to place.
local function _buildPin(parent)
    local pin = CreateFrame("Button", nil, parent)
    pin:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    pin:SetScript("OnClick", function(self, button)
        if button == "LeftButton" and self._onLeftClick then self._onLeftClick() end
        if button == "RightButton" and self._onRightClick then self._onRightClick() end
    end)
    HDG.TooltipEngine:Attach(pin, function(self)
        local extras = {}
        if self._onLeftClick then extras[#extras + 1] = { text = "Left-click", right = "Set waypoint" } end
        if self._onRightClick then extras[#extras + 1] = { text = "Right-click", right = "Show on map" } end
        return { title = self._label, extraLines = extras }
    end)
    return pin
end

local function _buildPlayerPin(parent)
    local pin = _buildPin(parent)
    pin._label = "You"
    pin:SetSize(PLAYER_HIT_PX, PLAYER_HIT_PX)
    local dot = pin:CreateTexture(nil, "OVERLAY", nil, 2)
    dot:SetSize(PLAYER_PX, PLAYER_PX)
    dot:SetPoint("CENTER")
    dot:SetAtlas("AncientMana")
    return pin
end

-- Put a pin's point (its centre, or a drop's tip) at canvas-fraction (x, y), at its own size
-- whatever the canvas is scaled to.
local function _anchorPin(pin, canvas, point, x, y)
    local scale = canvas:GetScale()
    pin:SetParent(canvas)
    pin:SetScale(1 / scale)
    pin:ClearAllPoints()
    pin:SetPoint(point, canvas, "TOPLEFT", x * canvas:GetWidth() * scale, -y * canvas:GetHeight() * scale)
    pin:Show()
end

-- By Zone's map (HDGR_ZoneMapWidget.lua) places its own with these.
HDG.AcqMapWidget.Pins = { BuildPlayer = _buildPlayerPin, Anchor = _anchorPin }

-- ===== The place's pin =====================================================
-- Its clicks read the widget's current point (0-1 map space; the facade takes zone-pct).

local function _wirePlacePin(widget, pin)
    pin._onLeftClick = function()
        local p = widget._currentPoint
        HDG.Waypoints:Set(p.mapID, p.x * 100, p.y * 100, p.name)
    end
    pin._onRightClick = function()
        local p = widget._currentPoint
        HDG.Waypoints:ShowOnMap(p.mapID, p.x * 100, p.y * 100, p.name, p.num, p.face)
    end
    return pin
end

-- The pin the world map shows for it, its tip on the spot.
local function _showPlace(widget, canvas, place)
    local pin = widget._placePin
    if not pin then
        pin = _wirePlacePin(widget, _buildPin(canvas))
        HDG.Waypoints.BuildFace(pin)
        widget._placePin = pin
    end
    HDG.Waypoints.PaintFace(pin, place.num, place.face)
    pin._label = place.name
    _anchorPin(pin, canvas, "BOTTOM", place.x, place.y)
end

local function _hidePins(widget)
    for _, name in ipairs({ "_placePin", "_playerPin" }) do
        if widget[name] then widget[name]:Hide() end   -- exception(nullable): made the first time one is placed
    end
end

-- ===== Widget lifecycle ====================================================

local function buildVendorMap(parent, spec)
    local frame = CreateFrame("Frame", nil, parent)
    -- Sized by the layout engine before dispatch; MapRenderer reads geometry at paint time.

    -- Empty-state label. Centered in the host; hidden when a map is drawn.
    local empty = frame:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    empty:SetPoint("CENTER")
    empty:SetText("Select a vendor to see its zone")
    frame._emptyLabel = empty

    return frame
end

local function dispatchVendorMap(widget, values)
    local point = values and values.mapPoint
    local renderer = HDG.MapRenderer

    if not point then
        renderer:Clear(widget)
        _hidePins(widget)
        if widget._emptyLabel then widget._emptyLabel:Show() end
        return
    end

    if widget._emptyLabel then widget._emptyLabel:Hide() end

    local canvas, artMapID = renderer:Render(widget, point.mapID)
    _hidePins(widget)
    if not canvas then
        if widget._emptyLabel then
            widget._emptyLabel:SetText("Map unavailable for " .. (point.zone or "this zone"))
            widget._emptyLabel:Show()
        end
        return
    end

    -- Only place the pin when artMapID matches point's mapID (MapRenderer may walk up to
    -- a parent zone; child-map coords would land wrong on the parent art).
    -- noPin points (zone resolved from the catalog's zone string, no coords)
    -- draw the map art only -- no pin, no waypoint click.
    if not point.noPin and artMapID == point.mapID then
        widget._currentPoint = point
        _showPlace(widget, canvas, point)
    end

    -- Player pin -- only when the player is on the same artMapID.
    local playerMapID = C_Map.GetBestMapForUnit("player")
    local pos = playerMapID == artMapID and C_Map.GetPlayerMapPosition(playerMapID, "player")
    if not pos then return end   -- exception(boundary): on another map, or nowhere the game gives a position
    local px, py = pos:GetXY()
    if not (px and py and px > 0 and py > 0) then return end   -- exception(boundary): as above
    widget._playerPin = widget._playerPin or _buildPlayerPin(canvas)
    _anchorPin(widget._playerPin, canvas, "CENTER", px, py)
end

HDG.WidgetTypes:Register("vendorMap", {
    build        = buildVendorMap,
    dispatch     = { fields = { "mapPoint" }, push = dispatchVendorMap },
    requiresFont = function() return false end,
    specFields   = {}, -- mapPoint flows via binding; no kind-specific fields
})
