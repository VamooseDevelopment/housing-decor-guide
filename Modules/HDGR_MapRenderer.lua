-- HDG.MapRenderer
--
-- Renders a uiMap's art tiles into a host frame, scaled to fit. Pure-render module.
-- Canvas width/height = scaled map size; pin overlays go at (canvas_w * x, canvas_h * y).
-- Returns nil when uiMapID has no art (continent/world/cosmic) -> caller shows "no preview".
--
-- Public API:
--   HDG.MapRenderer:Render(host, uiMapID)  -> canvas, artMapID
--   HDG.MapRenderer:Clear(host)

HDG = HDG or {}
HDG.MapRenderer = HDG.MapRenderer or {}

local MR = HDG.MapRenderer

-- Walk parents until finding a uiMap with art. Cap at depth 5 to prevent broken-chain loops.
-- Instance maps (Dungeon/Orphan) don't fall through to continent on art miss
-- (boundary: mistyped mapID would silently render wrong zone; hard nil is correct here).
-- UiMapType: 0=Cosmic, 1=World, 2=Continent, 3=Zone, 4=Dungeon, 5=Orphan.
local INSTANCE_MAP_TYPES = { [4] = true, [5] = true }   -- Dungeon, Orphan
local function findArtableMap(uiMapID)
    local origInfo = C_Map.GetMapInfo(uiMapID)
    local origIsInstance = origInfo and INSTANCE_MAP_TYPES[origInfo.mapType] or false
    local walkID = uiMapID
    for depth = 0, 5 do
        local layers = C_Map.GetMapArtLayers(walkID)
        if layers and layers[1] and layers[1].layerWidth and layers[1].layerWidth > 0 then
            return walkID, layers[1]
        end
        -- Instance input + no art at the source: don't fall through to
        -- whatever continent the parent chain leads to.
        if origIsInstance and depth == 0 then return nil end
        local info = C_Map.GetMapInfo(walkID)
        if not info or not info.parentMapID or info.parentMapID == 0 then return nil end
        walkID = info.parentMapID
    end
    return nil
end

-- Texture pool: WoW textures can't be destroyed; reuse across renders.
-- _textureCount = high-water mark; textures beyond it are hidden until reused.
local function _acquireTexture(canvas, drawLayer, sublayer)
    canvas._textures     = canvas._textures     or {}
    canvas._textureCount = (canvas._textureCount or 0) + 1
    local tex = canvas._textures[canvas._textureCount]
    if tex then
        tex:SetDrawLayer(drawLayer, sublayer or 0)  -- exception(boundary): optional param
        tex:ClearAllPoints()
        tex:Show()
    else
        tex = canvas:CreateTexture(nil, drawLayer, nil, sublayer or 0)  -- exception(optional): sublayer param defaults to 0
        canvas._textures[canvas._textureCount] = tex
    end
    return tex
end

local function _resetTexturePool(canvas)
    canvas._drawn = nil
    if not canvas._textures then return end
    for _, tex in ipairs(canvas._textures) do
        tex:Hide()
        tex:SetTexture(nil)
    end
    canvas._textureCount = 0
end

function MR:Clear(host)
    if not host or not host._mapCanvas then return end
    local canvas = host._mapCanvas
    canvas:Hide()
    _resetTexturePool(canvas)
        -- canvas kept on host._mapCanvas for reuse; hiding it hides all pooled textures.
end

-- ===== Render primitives =====================================================

-- Resize/reuse the persistent canvas to fit the map layer (aspect-preserving).
local function _resolveCanvas(host, layer, hostW, hostH)
    local canvas = host._mapCanvas
    if not canvas then
        canvas = CreateFrame("Frame", nil, host)
        host._mapCanvas = canvas
    end
    local scale = math.min(hostW / layer.layerWidth, hostH / layer.layerHeight)
    canvas:Show()
    canvas:SetSize(layer.layerWidth, layer.layerHeight)
    canvas:SetScale(scale)
    -- Centre the scaled map inside the host. SetPoint coords are in the
    -- canvas's own scale, so divide host dims by scale to get the offset
    -- that lands the canvas centre at the host centre.
    canvas:ClearAllPoints()
    canvas:SetPoint("TOPLEFT", host, "TOPLEFT",
         (hostW / scale - layer.layerWidth)  / 2,
        -(hostH / scale - layer.layerHeight) / 2)
    return canvas
end

-- How large the file of a revealed region's piece is, `px` of it drawn: the next power of two,
-- from 16 (Blizzard's MapExplorationDataProvider:RefreshOverlays).
local function _fileSide(px)
    local side = 16
    while side < px do side = side * 2 end
    return side
end

-- Tile a textures array into a cols x rows grid. Used by both base + explored layers.
-- Right/bottom edge tiles are cut to what is left: the whole map's from a full tile, a
-- region's (params.fitted) from a file of about that size.
local function _tileGrid(canvas, drawLayer, sublayer, params)
    local tileW, tileH = params.tileW, params.tileH
    local regW,  regH  = params.regionW, params.regionH
    local ofsX,  ofsY  = params.ofsX or 0, params.ofsY or 0
    local textures     = params.textures
    local cols = math.ceil(regW / tileW)
    local rows = math.ceil(regH / tileH)
    local idx = 1
    for r = 0, rows - 1 do
        for c = 0, cols - 1 do
            if idx > #textures then return end
            local tex = _acquireTexture(canvas, drawLayer, sublayer)
            tex:SetPoint("TOPLEFT", ofsX + c * tileW, -(ofsY + r * tileH))
            local w = math.min(tileW, regW - c * tileW)
            local h = math.min(tileH, regH - r * tileH)
            tex:SetSize(w, h)
            tex:SetTexture(textures[idx], nil, nil, "TRILINEAR")
            local fileW = params.fitted and _fileSide(w) or tileW
            local fileH = params.fitted and _fileSide(h) or tileH
            tex:SetTexCoord(0, w / fileW, 0, h / fileH)
            idx = idx + 1
        end
    end
end

-- Tile the revealed regions of a uiMap (several apart per zone).
-- Sparse fields coerced to 0; regW > 0 check skips empty regions. One the game shows only
-- under the mouse is left out.
local function _renderExploredOverlay(canvas, explored, tileW, tileH)
    for _, info in ipairs(explored) do
        local fileIDs = info.fileDataIDs
        local regW, regH = info.textureWidth or 0, info.textureHeight or 0  -- exception(boundary): Blizzard struct field sparse
        if fileIDs and regW > 0 and regH > 0 and not info.isShownByMouseOver then
            _tileGrid(canvas, "ARTWORK", info.isDrawOnTopLayer and 2 or 1, {
                fitted   = true,
                tileW    = tileW, tileH = tileH,
                regionW  = regW,  regionH = regH,
                ofsX     = info.offsetX or 0,  -- exception(boundary): Blizzard struct field sparse
                ofsY     = info.offsetY or 0,  -- exception(boundary): Blizzard struct field sparse
                textures = fileIDs,
            })
        end
    end
end

-- The map is not seen until its last tile has loaded, as on the game's own map: a zone's
-- revealed regions can be 170 tiles, and they came up over it one black square at a time
-- (owner 2026-12-30). By alpha, since a hidden frame gets no OnUpdate.
local function _showWhenLoaded(canvas)
    for i = 1, canvas._textureCount do
        if not canvas._textures[i]:IsObjectLoaded() then return end
    end
    canvas:SetScript("OnUpdate", nil)
    canvas:SetAlpha(1)
end

-- The whole map, dim, with what the player has revealed bright over it. A map already on the
-- canvas stays there: laid again, the game loads every tile again, and picking the next vendor
-- in a zone did that three times (owner 2026-12-30). Only a newly revealed region changes it.
local function _drawTiles(canvas, artMapID, layer, textures)
    local explored = C_MapExplorationInfo.GetExploredMapTextures(artMapID) or {}   -- exception(boundary): nil for a map with nothing to reveal
    local drawn = artMapID .. ":" .. #explored
    if canvas._drawn == drawn then return end
    _resetTexturePool(canvas)
    canvas._drawn = drawn
    -- Tile size from the layer struct (typically 256x256), for both layers of tiles.
    local tileW = layer.tileWidth  or 256  -- exception(boundary): Blizz struct
    local tileH = layer.tileHeight or 256  -- exception(boundary): map-layer tile size (Blizz struct)
    _tileGrid(canvas, "ARTWORK", 0, {
        tileW    = tileW, tileH = tileH,
        regionW  = layer.layerWidth,
        regionH  = layer.layerHeight,
        textures = textures,
    })
    _renderExploredOverlay(canvas, explored, tileW, tileH)
    canvas:SetAlpha(0)
    canvas:SetScript("OnUpdate", _showWhenLoaded)
end

function MR:Render(host, uiMapID)
    if not host or not uiMapID then return nil end

    local artMapID, layer = findArtableMap(uiMapID)
    if not artMapID or not layer then return nil end

    local textures = C_Map.GetMapArtLayerTextures(artMapID, 1)
    if not textures or #textures == 0 then return nil end

    local hostW, hostH = host:GetWidth(), host:GetHeight()
    if hostW <= 0 or hostH <= 0 then return nil end

    local canvas = _resolveCanvas(host, layer, hostW, hostH)
    _drawTiles(canvas, artMapID, layer, textures)
    return canvas, artMapID
end
