local addonName, privateDB = ...
local HDG = _G.HDG

-- ============================================================================
-- HDGR_Waypoints.lua -- Waypoint facade (TomTom optional, Blizzard native fallback)
-- ============================================================================

HDG.Waypoints = {}

-- Log tags registered at file-load (no Modules:Declare block;
-- tags must exist before the first Warn call; HDGR_Log.lua loads first in TOC).
--   waypoints      -- internal diagnostics (debug tab only)
--   waypoints_user -- player-facing waypoint acks (status rail)
HDG.Log:RegisterTags({
    waypoints      = { level = "warn", user = false },
    waypoints_user = { level = "info", user = true, duration = 3 },
})

-- Every line the player reads is a WPT_* locale key, looked up when it prints: the
-- language can change mid-session. The plain `waypoints` tag stays English (Debug tab).
local function L(key) return HDG.Locale:Get(key) end

-- ============================================================================
-- PROVIDER SELECTION
-- ============================================================================

local _tomtomWarnedOnce = false   -- rate-limits the "TomTom not found" log

local function GetWaypointPref()
    -- Strict read: state is guaranteed initialized by onEnable ordering.
    return HDG.Config:Get("WAYPOINT_PROVIDER")
end

local function ShouldUseTomTom()
    local pref = GetWaypointPref()
    if pref == "blizzard" then return false end           -- explicit Blizzard override
    if pref == "tomtom" then
        if TomTom and TomTom.AddWaypoint then return true end
        -- User chose TomTom but it isn't loaded: warn once, fall back.
        if not _tomtomWarnedOnce then
            _tomtomWarnedOnce = true
            HDG.Log:Warn("waypoints", "waypointProvider='tomtom' but TomTom is not installed; falling back to Blizzard waypoints.")
        end
        return false
    end
    -- "auto": TomTom if loaded, else Blizzard.
    return TomTom and TomTom.AddWaypoint and true or false
end

-- ============================================================================
-- COORDINATE NORMALIZATION
-- Converts zone-percent coords (0-100) to WoW map fractions (0-1).
-- Validates mapID and range; returns nil when coords are unusable.
-- ============================================================================

function HDG.Waypoints.ZonePctToMap(mapID, pctX, pctY)
    if not mapID or mapID == 0 then return nil end
    if not C_Map.GetMapInfo(mapID) then return nil end  -- exception(boundary): Blizzard API
    if not pctX or not pctY or (pctX == 0 and pctY == 0) then return nil end
    if pctX < -5 or pctX > 105 or pctY < -5 or pctY > 105 then return nil end
    local mapX = math.max(0, math.min(1, pctX / 100))
    local mapY = math.max(0, math.min(1, pctY / 100))
    return mapID, mapX, mapY
end

-- ============================================================================
-- FEEDBACK LINES (ahead of every caller: they are file locals)
-- ============================================================================

-- Failure feedback: Log:Warn on the user tag -> status rail toast, AND the Log
-- engine auto-chats warn-level entries (shouldTrace), so failures stay visible
-- even with the window closed. No direct print needed.
local function warnLine(msg)
    HDG.Log:Warn("waypoints_user", msg)
end

-- Success feedback: status rail toast. Chat ONLY when the main window (which
-- hosts the rail) is hidden -- waypoints can be set from the standalone zone
-- scanner / shopping windows / map pins, and feedback must not be lost there.
-- Chat stays quiet whenever the rail can show the ack.
local function successLine(msg)
    HDG.Log:Success("waypoints_user", msg)
    if not HDG.Store:GetState().account.ui.mainWindowShown then
        print(HDG.Theme:ColorCode("ondark.success") .. "[HDG]|r " .. msg)  -- exception(boundary): rail not visible; chat is the only feedback surface
    end
end

-- ============================================================================
-- SINGLE WAYPOINT
-- ============================================================================

-- Point (x, y, map fractions) of uiMapID carried onto the parent map `onMap` through the
-- world: the point's world position measured against onMap's corners (a map's x runs along
-- the world's y and its y along the world's x, as VSS's Boundary.PositionOn). Not
-- GetMapRectOnMap: that is where uiMapID is DRAWN on onMap, and Dalaran (125) is drawn on
-- Crystalsong (127) away from where it floats -- the waypoint sat by the Violet Citadel, not
-- at the cooking trainer; through the world it landed on her (in game 10-29). nil when either
-- map has no world position, they are on different continents, or the point is off onMap.
local function _pointOn(uiMapID, onMap, x, y)
    if onMap == uiMapID then return x, y end
    local c, w = C_Map.GetWorldPosFromMapPos(uiMapID, CreateVector2D(x, y))
    local c0, w0 = C_Map.GetWorldPosFromMapPos(onMap, CreateVector2D(0, 0))
    local _, w1 = C_Map.GetWorldPosFromMapPos(onMap, CreateVector2D(1, 1))
    if not (w and w0) or c ~= c0 then return nil end   -- exception(boundary): an instanced map has no world position (MCP gotcha); a parent on another continent
    local px, py = (w.y - w0.y) / (w1.y - w0.y), (w.x - w0.x) / (w1.x - w0.x)
    if px < 0 or px > 1 or py < 0 or py > 1 then return nil end   -- off onMap: a map further up takes it
    return px, py
end

-- The map a Blizzard waypoint goes on and the point there: uiMapID where the game allows
-- waypoints, else the nearest parent map that does, the point carried onto it. A garrison's
-- own map refuses them (Lunarfall 582: CanSetUserWaypointOnMap false; its zone, Shadowmoon
-- Valley 539, takes the same spot -- in game 10-27). nil when no map up the chain does.
local function _waypointMap(uiMapID, x, y)
    local map = uiMapID
    while map ~= 0 do
        if C_Map.CanSetUserWaypointOnMap(map) then
            local px, py = _pointOn(uiMapID, map, x, y)
            if px then return map, px, py end
        end
        map = C_Map.GetMapInfo(map).parentMapID
    end
    return nil
end

-- Core single set -- returns (ok, provider/reason); NO messaging (so :Set and
-- :RunBatch can centralize feedback). Internal-only; public callers use :Set.
function HDG.Waypoints:_doSet(mapID, x, y, title)
    if InCombatLockdown() then return false, "combat" end

    local uiMapID, mapX, mapY = HDG.Waypoints.ZonePctToMap(mapID, x, y)
    if not uiMapID then return false, "no_map" end

    -- TomTom path
    if ShouldUseTomTom() then
        if TomTom and TomTom.AddWaypoint then
            local ok, uid = pcall(function()
                return TomTom:AddWaypoint(uiMapID, mapX, mapY, {
                    title = title or L("WPT_PIN_VENDOR"),
                    persistent = false,
                    from = "HDG",
                })
            end)
            if not ok then
                HDG.Log:Warn("waypoints", "AddWaypoint failed: " .. tostring(uid))
            end
            if ok and uid then
                local okArr, errArr = pcall(function()
                    TomTom:SetCrazyArrow(uid, TomTom.profile.arrow.arrival or 5, title)
                end)
                if not okArr then
                    HDG.Log:Warn("waypoints", "SetCrazyArrow failed: " .. tostring(errArr))
                end
                return true, "tomtom"
            end
        end
        -- Strict TomTom mode but TomTom not available
        local pref = GetWaypointPref()
        if pref == "tomtom" then return false, "no_tomtom" end
    end

    -- Blizzard's own waypoint, super-tracked (what Waypoint UI and the quest arrow show).
    -- A WAYPOINT ONLY (owner 2026-10-15): it neither opens the map nor drops HDG's pin --
    -- that is the Map button's job. A spot no map up the chain takes a waypoint on says so.
    local onMap, wx, wy = _waypointMap(uiMapID, mapX, mapY)
    if not onMap then return false, "unsupported_map" end
    -- SetUserWaypoint answers wasSet (Blizzard's own /mappin and waypoint links check it): a
    -- map that passes CanSet can still refuse the point, and must not read as "set".
    if not C_Map.SetUserWaypoint(UiMapPoint.CreateFromCoordinates(onMap, wx, wy)) then return false, "not_set" end
    C_SuperTrack.SetSuperTrackedUserWaypoint(true)
    return true, "native"
end

-- Public single set. Routes feedback through the central PrintResult so EVERY
-- waypoint action gets one chat line (success/failure + optional opposite-faction
-- note) -- no per-caller hand-rolling. Inside a :RunBatch the result instead
-- ACCUMULATES, and RunBatch emits ONE consolidated line for the whole batch (so
-- "Waypoint All" of N vendors prints once, not N times). `faction` ("A"/"H"/"N",
-- optional) drives the opposite-faction warning on single sets.
function HDG.Waypoints:Set(mapID, x, y, title, faction)
    local ok, provider = self:_doSet(mapID, x, y, title)
    local b = self._batch
    if b then
        if ok then b.count = b.count + 1; b.provider = provider; b.last = title
        else b.failReason = provider end
    else
        self:PrintResult(ok, provider, title, nil, faction)
    end
    return ok, provider
end

-- Blizzard's own arrow on a quest in the log (the Quest Tracker's Quest arrow): the game
-- knows where its objectives are. SetSuperTrackedQuestID takes 0 to clear, never nil.
function HDG.Waypoints:SuperTrackQuest(questID, title)
    if InCombatLockdown() then
        self:PrintResult(false, "combat", title)
        return
    end
    C_SuperTrack.SetSuperTrackedQuestID(questID)
    successLine(L("WPT_ARROW_SET"):format(title))
end

-- A Decor Quests Waypoint (the tracker's, a detail's): Blizzard's arrow on a quest in the
-- log, else a waypoint at the step's start or the vendor's spot. spec = { title, questID |
-- map + x + y (map percent) [+ side] }.
function HDG.Waypoints:FollowQuestStep(spec)
    if spec.questID then
        self:SuperTrackQuest(spec.questID, spec.title)
        return
    end
    self:Set(spec.map, spec.x, spec.y, spec.title, spec.side)
end

-- Run `fn` (which makes multiple :Set calls) as ONE batch: per-set messages are
-- suppressed and a single consolidated PrintResult is emitted afterward. Returns
-- the successful-set count. pcall guarantees _batch is cleared even if `fn`
-- errors (else a stale batch would silently swallow later single-set messages).
function HDG.Waypoints:RunBatch(fn)
    self._batch = { count = 0, provider = nil, failReason = nil }
    local ok, err = pcall(fn)   -- exception(fire-forget): batch body error -- clear _batch regardless; surfaced below
    local b = self._batch
    self._batch = nil
    if not ok then HDG.Log:Warn("waypoints", "RunBatch body error: " .. tostring(err)) end
    if b.count > 0 then
        self:PrintResult(true, b.provider, b.last, b.count)
    else
        self:PrintResult(false, b.failReason or "no_map", nil, nil)
    end
    return b.count
end

-- ============================================================================
-- SHOW ON MAP
-- The "Map" / "Show on Map" button action (vs :Set, the waypoint). Opens the
-- WorldMap focused on the target zone with our own pin, and nothing else. Shared
-- by every Map button and every "map all" in the main window
-- (audit: docs/MAP_WAYPOINT_AUDIT_2026-10-15.md).
-- ============================================================================

-- One-time OnShow hook (wrong-map fix): ShowUIPanel dispatches async to a
-- secure delegate, then WorldMapMixin:OnShow clobbers any inline SetMapID.
-- Our HookScript runs AFTER Blizzard's and re-applies _pendingMapID.
-- Installed flag set before the WorldMapFrame check to avoid infinite retry.
function HDG.Waypoints:_installMapOpenHook()
    if HDG.Waypoints._mapOpenHookInstalled then return end
    HDG.Waypoints._mapOpenHookInstalled = true
    if not (WorldMapFrame and WorldMapFrame.HookScript) then return end
    WorldMapFrame:HookScript("OnShow", function()
        local pending = HDG.Waypoints._pendingMapID
        if not pending then return end
        HDG.Waypoints._pendingMapID = nil
        if WorldMapFrame:GetMapID() ~= pending then
            WorldMapFrame:SetMapID(pending)
        end
    end)
end

-- Open WorldMap at uiMapID; if already shown SetMapID directly, else stash
-- in _pendingMapID for the OnShow hook.
function HDG.Waypoints:OpenWorldMapAt(uiMapID)
    if not uiMapID then return end
    if InCombatLockdown() then return end
    HDG.Waypoints:_installMapOpenHook()
    if WorldMapFrame and WorldMapFrame:IsShown() then
        WorldMapFrame:SetMapID(uiMapID)
    else
        HDG.Waypoints._pendingMapID = uiMapID
        pcall(OpenWorldMap, uiMapID)  -- exception(fire-forget): combat-protected; _pendingMapID is the canonical signal
    end
end

-- The Map button, everywhere: open the world map at the place with HDG's pin on it.
-- A MAP ONLY (owner 2026-10-15) -- it leaves your waypoint alone; Set is the waypoint.
-- Coords are zone-pct (0-100). Says what happened either way, so no caller hand-rolls
-- it and none stays silent (combat and a missing location used to be).
-- stepNum: a Decor Quests step's pin carries its number; nil pins a place.
-- face: what a place's pin carries -- "recipe" where one is learned, "quest" where one starts;
-- nil a decor vendor's bag.
function HDG.Waypoints:ShowOnMap(mapID, pctX, pctY, title, stepNum, face)
    local ok, reason = self:_doShowOnMap(mapID, pctX, pctY, title, stepNum, face)
    if ok then
        successLine(L("WPT_SHOWING"):format(title or L("WPT_NAME_VENDOR")))
    else
        self:PrintResult(false, reason)
    end
    return ok, reason
end

-- The Quest Tracker's place line: a waypoint at the spot AND the map open on it with HDG's
-- pin, in one click (owner 10-30: the map alone isn't much help there). Every other Map
-- stays map only. One chat line, the waypoint's; a map that can't open says why instead.
-- faction: Set's, for its other-faction warning (a done decor's vendor); face: ShowOnMap's.
function HDG.Waypoints:SetAndShow(mapID, pctX, pctY, title, stepNum, faction, face)
    local ok, reason = self:_doShowOnMap(mapID, pctX, pctY, title, stepNum, face)
    if not ok then
        self:PrintResult(false, reason)
        return ok, reason
    end
    return self:Set(mapID, pctX, pctY, title, faction)
end

function HDG.Waypoints:_doShowOnMap(mapID, pctX, pctY, title, stepNum, face)
    if InCombatLockdown() then return false, "combat" end
    local uiMapID, mapX, mapY = HDG.Waypoints.ZonePctToMap(mapID, pctX, pctY)
    if not uiMapID then return false, "no_map" end
    HDG.Waypoints:AddMapPin(uiMapID, mapX, mapY, title or L("WPT_PIN_VENDOR"), stepNum, face)
    HDG.Waypoints:OpenWorldMapAt(uiMapID)
    return true, "native"
end

local _pendingPins = {}     -- [mapID] = { {mapID,x,y,title,num}, ... }

-- "Map all" -- ONE meaning for every list that has it (owner 2026-10-15): pin every
-- vendor in `vendors` that has a location, open the map once, touch no waypoint. It opens
-- where you stand when that zone has a pin, else at the first vendor (owner 12-29). Vendors records are { mapID, x, y, name [, face] } in zone-pct. Returns the count.
function HDG.Waypoints:MapAll(vendors)
    if InCombatLockdown() then
        self:PrintResult(false, "combat")
        return 0
    end
    local placed, firstMapID = self:SetMultiple(vendors)
    if placed == 0 then
        warnLine(L("WPT_MAP_ALL_NONE"))
        return 0
    end
    local here = MapUtil.GetDisplayableMapForPlayer()   -- the zone the world map itself opens on
    self:OpenWorldMapAt(_pendingPins[here] and here or firstMapID)
    successLine(L(placed == 1 and "WPT_MAPPED_ONE" or "WPT_MAPPED"):format(placed))
    return placed
end

-- ============================================================================
-- FEEDBACK MESSAGES
-- ============================================================================

-- Failure lines serve every button (Map and Wpt share the reasons; trainers and
-- Shopping too), so they name the obstacle rather than the action or the target.
-- Values are locale keys, looked up when the line prints.
local FAIL_LINE = {
    combat          = "WPT_FAIL_COMBAT",
    no_tomtom       = "WPT_FAIL_NO_TOMTOM",
    unsupported_map = "WPT_FAIL_UNSUPPORTED_MAP",
    not_set         = "WPT_FAIL_NOT_SET",
    no_map          = "WPT_FAIL_NO_MAP",
}

-- Opposite-faction vendor warning. A whole line per side: the faction's name changes the
-- sentence around it in other languages.
local function _warnOtherFaction(vendorFaction)
    local playerFaction = UnitFactionGroup("player")
    if playerFaction == "Alliance" and vendorFaction == "H" then warnLine(L("WPT_ONLY_HORDE")) end
    if playerFaction == "Horde" and vendorFaction == "A" then warnLine(L("WPT_ONLY_ALLIANCE")) end
end

function HDG.Waypoints:PrintResult(ok, provider, title, count, vendorFaction)
    if not ok then
        -- Every reason is minted in this file; one without a line is a bug here.
        warnLine(L(assert(FAIL_LINE[provider], "Waypoints: no FAIL_LINE for " .. tostring(provider))))
        return
    end
    if count and count > 1 then
        if provider == "tomtom" then
            successLine(L("WPT_SET_TOMTOM_BATCH"):format(count))
        else
            -- Blizzard keeps ONE user waypoint: each Set replaced the last. Say which
            -- one is live rather than promise a route through all of them.
            successLine(L("WPT_SET_BATCH"):format(title or L("WPT_NAME_LAST_VENDOR"), count))
        end
    else
        local name = title or L("WPT_NAME_VENDOR")
        successLine(L(provider == "tomtom" and "WPT_SET_TOMTOM" or "WPT_SET"):format(name))
    end
    if vendorFaction and vendorFaction ~= "N" then _warnOtherFaction(vendorFaction) end
end

-- ============================================================================
-- VENDOR PIN LAYER (taint-safe)
-- Own canvas frame under WorldMapFrame.ScrollContainer.Child + own framepool +
-- EventRegistry MapCanvas.MapSet + hooksecurefunc for resize. Decoupled from
-- Blizzard's MapCanvas pool to avoid pool-contamination taint.
-- ============================================================================

HDGR_VendorPinMixin = HDGR_VendorPinMixin or {}

-- Module-private canvas, pool, and per-frame state.
local _mapFrame
local _pinPool
local _currentMapID
local _mapPinsInitialized = false

local function _getCanvasParent()
    -- Inner scaled canvas (zooms/pans). Pins parented here move with the map.
    local sc = WorldMapFrame.ScrollContainer
    if sc and sc.Child then return sc.Child end
    return WorldMapFrame:GetCanvasContainer()
end

local function _onPinReleased(_, pin)
    pin:OnReleased()
end

-- What a pin carries. The small maps in HDG's window draw the same pins.
--   vendor  a blue drop with Blizzard's decor-vendor bag on its white disc, its tip on the
--           spot: the bag alone is brown and was lost on most zone maps (owner 12-29). Blue
--           in every scheme, because the maps under it do not change with the scheme.
--   recipe  the same drop with a book on it, for where a recipe is learned (owner 12-29)
--   quest   the drop with a deep blue disc: a step's number in white, or a gold mark where a
--           quest without one starts (owner 12-29; it was a gold disc centred on the spot)
local PIN_LEVELS = 100              -- a pin further south draws over one behind it

local PIN = {
    WIDTH = 24, HEIGHT = 30,
    BAG = 14, BOOK = 13, MARK = 13,   -- their sizes: the book's corners stay on the white disc
    ICON_Y = -11.5,                   -- their centre down from the top, the disc's
    WIDE_NUM = 0.85,                  -- a number of three digits, to stay on the disc
}
local PLACE_ICON = { [false] = "_bag", recipe = "_book", quest = "_mark" }

-- art: a texture file, or an atlas.
local function _faceTexture(frame, layer, size, art)
    local tex = frame:CreateTexture(nil, layer)
    if art:find("^Interface") then tex:SetTexture(art) else tex:SetAtlas(art) end
    if not size then
        tex:SetAllPoints()
        return tex
    end
    tex:SetSize(size, size)
    tex:SetPoint("CENTER", frame, "TOP", 0, PIN.ICON_Y)
    return tex
end

-- The drop and all it can carry, on a frame of its own; PaintFace shows one of them.
function HDG.Waypoints.BuildFace(frame)
    local ART = HDG.Constants.MAP_PIN
    frame:SetSize(PIN.WIDTH, PIN.HEIGHT)
    frame._drop      = _faceTexture(frame, "BACKGROUND", nil, ART.DROP)
    frame._questDrop = _faceTexture(frame, "BACKGROUND", nil, ART.QUEST_DROP)
    frame._bag       = _faceTexture(frame, "ARTWORK", PIN.BAG, ART.BAG_ATLAS)
    frame._book      = _faceTexture(frame, "ARTWORK", PIN.BOOK, ART.BOOK)
    frame._mark      = _faceTexture(frame, "ARTWORK", PIN.MARK, ART.QUEST_MARK)
    frame._num = HDG.UI.RowText(frame, "caption", "MapPinNumber", "CENTER")
    frame._num:SetPoint("CENTER", frame, "TOP", 0, PIN.ICON_Y)
end

function HDG.Waypoints.PaintFace(frame, num, face)
    local isQuest = num ~= nil or face == "quest"
    frame._drop:SetShown(not isQuest)
    frame._questDrop:SetShown(isQuest)
    local shown = num == nil and PLACE_ICON[face or false]   -- exception(optional): a decor vendor's pin names no face
    for _, icon in pairs(PLACE_ICON) do frame[icon]:SetShown(icon == shown) end
    frame._num:SetShown(num ~= nil)
    if not num then return end
    frame._num:SetText(num)
    frame._num:SetTextScale(num > 99 and PIN.WIDE_NUM or 1)
end

function HDGR_VendorPinMixin:OnLoad()
    self:SetFrameStrata("HIGH")  -- must be HIGH; canvas default renders behind Blizzard UI
    self:EnableMouse(true)
    -- Frame not Button: Button template is wrong for pool-acquire semantics;
    -- RegisterForClicks is Button-only and crashed on first acquire (removed).
    -- Click routes via OnMouseUp -> self:OnClick (wired in pool createFunc).
    HDG.Waypoints.BuildFace(self)
end

function HDGR_VendorPinMixin:OnAcquired(data)
    self:SetFrameStrata("HIGH")  -- re-stamp on every acquire (recycled pins may have been touched)
    self.data = data
    HDG.Waypoints.PaintFace(self, data.num, data.face)
    self._x, self._y = data.x, data.y
    self:SetFrameLevel(_mapFrame:GetFrameLevel() + 1 + math.floor(data.y * PIN_LEVELS))
    self:ApplyPosition()
    self:Show()
end

function HDGR_VendorPinMixin:OnReleased()
    self:ClearAllPoints()
    self:Hide()
    self.data = nil
    self._x, self._y = nil, nil
end

function HDGR_VendorPinMixin:ApplyPosition()
    local w, h = _mapFrame:GetWidth(), _mapFrame:GetHeight()
    local scale = self:GetScale()
    self:ClearAllPoints()
    self:SetPoint("BOTTOM", _mapFrame, "TOPLEFT",
        (w * self._x) / scale, -(h * self._y) / scale)
end


-- A pin click is a Waypoint click: the facade owns the combat check, the
-- provider choice and the feedback line. Pins hold map fractions; Set takes
-- zone-pct.
function HDGR_VendorPinMixin:OnClick()
    HDG.Waypoints:Set(self.data.mapID, self._x * 100, self._y * 100, self.data.title)
end

-- ---- Render ---------------------------------------------------------------

local function _renderPinsFor(mapID)
    _pinPool:ReleaseAll()
    local list = _pendingPins[mapID]
    if not list then return end
    for _, data in ipairs(list) do
        local pin = _pinPool:Acquire()
        pin:OnAcquired(data)
    end
end

local function _updatePinScales()
    local invScale = 1.0 / WorldMapFrame:GetCanvasScale()
    for pin in _pinPool:EnumerateActive() do
        pin:SetScale(invScale)
        pin:ApplyPosition()
    end
end

local function _refreshAll()
    local mapID = WorldMapFrame:GetMapID()
    if not mapID then return end
    _currentMapID = mapID
    _renderPinsFor(mapID)
    _updatePinScales()
end

local function _onResize()
    if not _currentMapID then return end
    _updatePinScales()
end

-- ---- Public API ----------------------------------------------------------

-- Map on the same vendor twice used to stack a second pin on the first.
local function _pinOn(list, x, y, title)
    for _, p in ipairs(list) do
        if p.x == x and p.y == y and p.title == title then return p end
    end
end

-- stepNum: a Decor Quests step's number (nil for a place); face: ShowOnMap's.
function HDG.Waypoints:AddMapPin(mapID, x, y, title, stepNum, face)
    _pendingPins[mapID] = _pendingPins[mapID] or {}
    local pin = _pinOn(_pendingPins[mapID], x, y, title)
    if not pin then
        pin = { mapID = mapID, x = x, y = y, title = title }
        table.insert(_pendingPins[mapID], pin)
    end
    pin.face, pin.num = face, stepNum   -- one who sells decor and recipes, or gives two quests, shows what was asked for last
    if _mapFrame and WorldMapFrame and WorldMapFrame:IsShown()
       and WorldMapFrame:GetMapID() == mapID then
        _refreshAll()
    end
end

-- Drop map pins for a list of vendor records (each: { mapID, x, y, name }).
-- Skips entries ZonePctToMap can't place (no location yet). Returns the count
-- of pins placed and the first one's map.
function HDG.Waypoints:SetMultiple(vendors)
    -- Replace, never append: each Map All click used to add a second copy of
    -- every pin and the pool grew with it for the session.
    wipe(_pendingPins)
    local placed, firstMapID = 0, nil
    for _, v in ipairs(vendors) do
        local uiMapID, mapX, mapY = HDG.Waypoints.ZonePctToMap(v.mapID, v.x, v.y)
        if uiMapID then
            HDG.Waypoints:AddMapPin(uiMapID, mapX, mapY, v.name or L("WPT_PIN_VENDOR"), nil, v.face)
            placed = placed + 1
            firstMapID = firstMapID or uiMapID
        end
    end
    return placed, firstMapID
end

-- The X by Recipe Sources' and Decor Quests' search boxes.
function HDG.Waypoints:ClearAllMapPins()
    wipe(_pendingPins)
    if _pinPool then _pinPool:ReleaseAll() end
    HDG.Log:Info("waypoints_user", L("WPT_PINS_CLEARED"))
end

-- Drop Decor Quests' step pins (the numbered ones) and keep the places' pins. Returns how
-- many it dropped.
function HDG.Waypoints:ClearStepPins()
    local dropped = 0
    for mapID, list in pairs(_pendingPins) do
        local keep = {}
        for _, p in ipairs(list) do
            if p.num then dropped = dropped + 1 else keep[#keep + 1] = p end
        end
        _pendingPins[mapID] = keep[1] and keep or nil   -- an existing key: clearing it mid-pairs is allowed
    end
    if dropped > 0 and _mapFrame and WorldMapFrame:IsShown() then _refreshAll() end
    return dropped
end

-- ---- Init ----------------------------------------------------------------

function HDG.Waypoints:InitMapPins()
    if _mapPinsInitialized then return end
    if not WorldMapFrame then return end
    _mapPinsInitialized = true

    local canvas = _getCanvasParent()
    _mapFrame = CreateFrame("Frame", nil, canvas)
    _mapFrame:SetAllPoints(canvas)
    _mapFrame:SetFrameLevel(canvas:GetFrameLevel() + 10)

    -- CreateFramePool's 6th arg is called on EACH newly-created pool frame.
    -- Must configure the pool's own frame in-place (not create a second one --
    -- the pool ignores any return value; second-frame pattern means OnReleased=nil,
    -- ReleaseAll crashes on first pin).
    local _vendorPinTooltipDef = function(self)
        local d = self.data
        return {
            title      = d.num and L("WPT_PIN_STEP"):format(d.num, d.title) or d.title,   -- exception(optional): only a step's pin carries num
            extraLines = { { text = L("WPT_PIN_CLICK"), r = 0.78, g = 0.78, b = 0.78 } },
        }
    end

    local frameInitFunc = function(f)
        Mixin(f, HDGR_VendorPinMixin)
        f:OnLoad()
        f:SetScript("OnMouseUp", f.OnClick)
        HDG.TooltipEngine:Attach(f, _vendorPinTooltipDef)
    end
    -- exception(false-positive): CreateFramePool is safe here -- the 12.x taint trap is
    -- SecureActionButtonTemplate DESCENDANTS (protection propagates upward; pool Hide() on
    -- release is combat-locked). Pins are plain insecure frames (texture + OnMouseUp), no
    -- secure children, so CreateUnsecuredRegionPoolInstance is not required.
    _pinPool = CreateFramePool("FRAME", _mapFrame, nil, _onPinReleased, false, frameInitFunc)

    -- MapCanvas.MapSet fires BEFORE canvas geometry settles; poll for non-zero
    -- width before rendering. The map is read when it draws: the first map of a session is
    -- set to the player's zone and then to the one asked for, and a wait that kept the
    -- player's zone drew its pins over the other's (owner 12-29).
    local function _refreshWhenReady(attempts)
        if _mapFrame:GetWidth() > 0 then
            _refreshAll()
        elseif attempts < 30 then
            C_Timer.After(0.1, function() _refreshWhenReady(attempts + 1) end)
        end
    end
    -- Every map canvas fires MapSet (the zone map, the hybrid minimap, the flight map, the
    -- House Finder); only the world map's own one redraws, or another canvas's map wipes our
    -- pins. The world map sets its mapID before it fires, so its own pass this check.
    EventRegistry:RegisterCallback("MapCanvas.MapSet", function(_, mapID)
        if mapID ~= WorldMapFrame:GetMapID() then return end
        _refreshWhenReady(0)
    end, _mapFrame)
    -- Reopening on the map it last showed fires no MapSet (SetMapID skips an unchanged map),
    -- so redraw on every open: a Map clicked, or Stop tracking pressed, while it was closed
    -- (checklist b-next-button, 10-30: the waypoint set, no disc).
    WorldMapFrame:HookScript("OnShow", function() _refreshWhenReady(0) end)

    hooksecurefunc(WorldMapFrame, "OnFrameSizeChanged", _onResize)
    -- Zoom: react to Blizzard's canvas scale-change EVENT (taint-preserving hook),
    -- NOT a per-frame OnUpdate poll. Mirrors MapCanvasPinMixin:OnCanvasScaleChanged --
    -- the canonical map-pin approach; none poll per frame.
    hooksecurefunc(WorldMapFrame, "OnCanvasScaleChanged", _onResize)

    -- Initial render in case Init runs while a map is already open.
    if WorldMapFrame:IsShown() then _refreshAll() end
end
