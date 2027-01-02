-- HDGR_StyleScene.lua
-- ============================================================================
-- The picture of a style: a dim room lit in the style's own colour, with a few of its decor
-- standing on the floor. The Room Concepts' cards, today's room and the head of an opened
-- set are this same room at three sizes (HDG.StyleScene.LAYOUTS). Recipe Sources stands one
-- large decor in it, lit for the recipe's profession (the recipeScene widget).
--
-- The decor are the catalog's pictures, cut to the part they are drawn in, so each stands on
-- the floor and not in the middle of an empty square: the cut is measured beforehand for the
-- covers and what recipes craft (data/HDGR_StyleCovers.lua), and a middle that suits most for
-- any other.

HDG = HDG or {}
HDG.StyleScene = HDG.StyleScene or {}
local Scene = HDG.StyleScene

local WHITE = "Interface\\Buttons\\WHITE8X8"
local GLOW  = "Interface\\AddOns\\HousingDecorGuide\\textures\\hdg_glow.tga"
local SAFE_MIDDLE = { 0.12, 0.88, 0.12, 0.88 }

-- The light in the room is the style's; the room itself is one dark plaster and one dark
-- floor under every colour scheme, as a painting would be.
local WALL_TOP,  WALL_FOOT   = CreateColor(0.114, 0.094, 0.071, 1), CreateColor(0.165, 0.133, 0.102, 1)   -- scheme-invariant: the room's plaster
local FLOOR_BACK, FLOOR_FRONT = CreateColor(0.090, 0.071, 0.051, 1), CreateColor(0.059, 0.043, 0.031, 1)   -- scheme-invariant: the room's floor
local DARK, CLEAR = CreateColor(0.05, 0.04, 0.03, 0.92), CreateColor(0.05, 0.04, 0.03, 0)   -- scheme-invariant: the shade a name reads on
local LAMP = { r = 0.42, g = 0.34, b = 0.21 }   -- scheme-invariant: the light of a set with no colour of its own

-- Where things stand. `floor`: how far down the wall ends. `glow`: width, height, the middle
-- from the left (`fromRight`: from the right) and from the top, strength. `pieces`: width and
-- height of the box a decor is fitted in, its left (or right) edge, and its foot from the bottom.
Scene.LAYOUTS = {
    room = { floor = 118, glow = { 300, 210, 0.5, 102, 0.62 }, pieces = {
        { 62, 108, 9, 57 }, { 124, 94, 52, 49 }, { 62, 96, 9, 57, fromRight = true }, { 44, 38, 46, 43, fromRight = true } } },
    day = { floor = 262, glow = { 600, 400, 0.62, 151, 0.7 }, pieces = {
        { 118, 190, 22, 114 }, { 240, 186, 104, 103 }, { 124, 190, 18, 114, fromRight = true } } },
    banner = { floor = 134, glow = { 460, 260, 0.8, 104, 0.75 }, shade = true, pieces = {
        { 60, 92, 192, 16, fromRight = true }, { 112, 90, 96, 10, fromRight = true },
        { 66, 92, 32, 16, fromRight = true }, { 38, 34, 78, 5, fromRight = true } } },
}

-- ===== A decor's picture =====================================================

-- Its file or atlas and the cut to show, or nil when the game has no picture of it.
local function _source(itemID)
    local cover = HDG.StaticData.Styles:GetCover(itemID)
    if cover then return cover[1], nil, cover[2], cover[3], cover[4], cover[5] end   -- exception(nullable): only covers and what recipes craft are measured
    local row = HDG.HousingCatalogObserver:GetRow(itemID)
    if not row or not (row.iconTexture or row.iconAtlas) then return nil end   -- exception(nullable): the catalog is cold, or the decor has only a model
    if row.iconTexture then return row.iconTexture, nil, unpack(SAFE_MIDDLE) end
    return nil, row.iconAtlas, 0, 1, 0, 1
end

-- The decor as large as fits the box, in its own proportions; hidden when there is no picture.
function Scene.PaintPiece(tex, itemID, boxWidth, boxHeight)
    local file, atlas, left, right, top, bottom = _source(itemID)
    tex:SetShown(file ~= nil or atlas ~= nil)
    if atlas then tex:SetAtlas(atlas) end
    if file then
        tex:SetTexture(file)
        tex:SetTexCoord(left, right, top, bottom)
    end
    if not (file or atlas) then return end
    local wide, high = right - left, bottom - top
    local scale = math.min(boxWidth / wide, boxHeight / high)
    tex:SetSize(wide * scale, high * scale)
end

-- ===== The room ==============================================================

local function _fill(host, sublevel)
    local tex = host:CreateTexture(nil, "BACKGROUND", nil, sublevel)
    tex:SetTexture(WHITE)
    return tex
end

-- The room behind `host`, all in its BACKGROUND layer. Paint it before it shows.
function Scene.Build(host)
    local room = { host = host, pieces = {} }
    room.wall  = _fill(host, 1)
    room.wall:SetGradient("VERTICAL", WALL_FOOT, WALL_TOP)
    room.floor = _fill(host, 1)
    room.floor:SetGradient("VERTICAL", FLOOR_FRONT, FLOOR_BACK)
    room.glow  = host:CreateTexture(nil, "BACKGROUND", nil, 2)
    room.glow:SetTexture(GLOW)
    room.shade = _fill(host, 5)
    room.shade:SetGradient("HORIZONTAL", DARK, CLEAR)
    for i = 1, 4 do room.pieces[i] = host:CreateTexture(nil, "BACKGROUND", nil, i == 4 and 4 or 3) end   -- the small one stands in front
    return room
end

local function _anchorRoom(room, layout, width, inset)
    local host = room.host
    room.wall:SetPoint("TOPLEFT", inset, -inset)
    room.wall:SetPoint("BOTTOMRIGHT", host, "TOPRIGHT", -inset, -layout.floor)
    room.floor:SetPoint("TOPLEFT", inset, -layout.floor)
    room.floor:SetPoint("BOTTOMRIGHT", -inset, inset)
    room.shade:SetPoint("TOPLEFT", inset, -inset)
    room.shade:SetPoint("BOTTOMRIGHT", host, "BOTTOMLEFT", width * 0.78, inset)
end

-- The light keeps inside the room: what would fall past an edge is cut off the texture.
local function _anchorGlow(room, layout, width, height, color)
    local w, h, across, down, strength = unpack(layout.glow)
    local x, y = width * across - w / 2, down - h / 2
    local left, right  = math.max(0, -x / w), math.min(1, (width - x) / w)
    local top,  bottom = math.max(0, -y / h), math.min(1, (height - y) / h)
    room.glow:SetTexCoord(left, right, top, bottom)
    room.glow:SetSize((right - left) * w, (bottom - top) * h)
    room.glow:SetPoint("TOPLEFT", x + left * w, -(y + top * h))
    room.glow:SetVertexColor(color.r, color.g, color.b, strength)
end

local function _standPiece(tex, box, itemID)
    if not (box and itemID) then return tex:Hide() end   -- exception(nullable): fewer decor than places, or the other way round
    Scene.PaintPiece(tex, itemID, box[1], box[2])
    tex:ClearAllPoints()
    local middle = box[3] + box[1] / 2
    if box.fromRight then
        tex:SetPoint("BOTTOM", tex:GetParent(), "BOTTOMRIGHT", -middle, box[4])
    else
        tex:SetPoint("BOTTOM", tex:GetParent(), "BOTTOMLEFT", middle, box[4])
    end
end

-- `layout` one of LAYOUTS; `color` { r, g, b } or nil; `inset` what the host's edge takes.
function Scene.Paint(room, layout, color, pieces, width, height, inset)
    _anchorRoom(room, layout, width, inset)
    _anchorGlow(room, layout, width, height, color or LAMP)   -- exception(optional): the player's own sets and the Collections have no colour
    room.shade:SetShown(layout.shade == true)
    for _, part in ipairs({ "wall", "floor", "glow" }) do room[part]:Show() end
    for i, tex in ipairs(room.pieces) do _standPiece(tex, layout.pieces[i], pieces[i]) end
end

function Scene.Hide(room)
    for _, part in ipairs({ "wall", "floor", "glow", "shade" }) do room[part]:Hide() end
    for _, tex in ipairs(room.pieces) do tex:Hide() end
end

-- A lamp-lit ground for one picture on a small card.
function Scene.PaintNiche(glow, width, height)
    glow:SetTexture(GLOW)
    glow:SetSize(width, height)
    glow:SetVertexColor(LAMP.r, LAMP.g, LAMP.b, 0.85)
end

-- ===== The room at the head of an opened set =================================

HDG.WidgetTypes:Register("styleScene", {
    build = function(parent)
        local frame = CreateFrame("Frame", nil, parent)
        frame:SetFrameLevel(math.max(0, parent:GetFrameLevel() - 1))   -- under the panel's words, as a backing is
        frame._room = Scene.Build(frame)
        frame:SetScript("OnSizeChanged", function(self) if self._scene then Scene.PaintBanner(self) end end)
        return frame
    end,
    dispatch = { fields = { "scene" }, push = function(widget, values)
        if values.scene == nil then return end
        widget._scene = values.scene
        Scene.PaintBanner(widget)
    end },
    skin = "Bare",
    requiresFont = function() return false end,
    specFields = {},
})

function Scene.PaintBanner(widget)
    local width, height = widget:GetWidth(), widget:GetHeight()
    if width <= 0 or height <= 0 then return end   -- exception(boundary): frame geometry is 0 before the first layout
    Scene.Paint(widget._room, Scene.LAYOUTS.banner, widget._scene.color, widget._scene.pieces, width, height, 0)
end

-- ===== The room a recipe's decor stands in ===================================
-- The box along the foot of the page covers the room's front, and grows with what it says:
-- the floor, the light and the decor all stand from its top edge. `scene.board` { left,
-- width } is where the decor stands (Decor Quests': its box of quests moves it); a recipe's
-- without one.

local P = HDG.Constants.RECIPE_STAGE
local LIGHT = { width = 420, height = 330, above = 120, strength = 0.8 }   -- `above` the line where wall meets floor
local SHADOW = { high = 34, below = 13 }
local HEAD_SHADE = 130

local BOARD = { left = P.BOARD_LEFT, width = P.BOARD_WIDTH }
local function _recipeLayout(width, height, foot, board)
    local floor = height - (foot - P.FRAME + P.FLOOR)
    return { floor = floor,
             glow   = { LIGHT.width, LIGHT.height, (board.left + board.width / 2 - P.FRAME) / width, floor - LIGHT.above, LIGHT.strength },
             pieces = { [4] = { board.width, height + 2 * P.FRAME - P.BOARD_TOP - foot - P.BOARD_FOOT,
                                board.left - P.FRAME, foot - P.FRAME + P.BOARD_FOOT } } }
end

-- ----- A workshop's wall -----
-- Recipes' room has the painting of its profession's own window for a wall (`scene.workshop`,
-- "any" for the plain one). With no decor to stand in it, it is all wall, and outside the
-- wooden scheme that wall is the scheme's own colour (`room.plain`).

local WORKSHOP = { atlas = "Professions-Recipe-Background", width = 675, height = 548, past = 40, shade = 0.7 }

local function _artOf(frame)
    local art = {}
    for i, blend in ipairs({ "BLEND", "ADD" }) do   -- the painting is dark: laid over itself, it is twice as light
        art[i] = frame:CreateTexture(nil, "BACKGROUND", nil, 1 + i)
        art[i]:SetBlendMode(blend)
    end
    return art
end
local function _buildArt(room, frame)
    room.art = _artOf(frame)
    room.glow:SetDrawLayer("BACKGROUND", 4)   -- then the shadow, the decor and the shade
    room.pieces[4]:SetDrawLayer("BACKGROUND", 6)
    room.shade:SetDrawLayer("BACKGROUND", 7)
end
local function _workshopAtlas(workshop)
    local own = WORKSHOP.atlas .. "-" .. workshop
    return C_Texture.GetAtlasInfo(own) and own or WORKSHOP.atlas   -- exception(boundary): not every profession has a painting
end
-- From its top, as wide as the room, cut where the floor begins. Returns its atlas.
local function _paintWall(art, workshop, width, floor)
    local atlas = workshop and _workshopAtlas(workshop)   -- exception(optional): only Recipes and Goblin have a workshop
    for _, tex in ipairs(art) do
        tex:SetShown(atlas ~= nil)
        if atlas then
            local info  = C_Texture.GetAtlasInfo(atlas)
            local scale = math.max(width / WORKSHOP.width, (floor + WORKSHOP.past) / WORKSHOP.height)
            local wide, high = info.rightTexCoord - info.leftTexCoord, info.bottomTexCoord - info.topTexCoord
            local side = (1 - width / (WORKSHOP.width * scale)) / 2
            tex:SetTexture(info.file or info.filename)
            tex:SetTexCoord(info.leftTexCoord + wide * side, info.rightTexCoord - wide * side,
                            info.topTexCoord, info.topTexCoord + high * floor / (WORKSHOP.height * scale))
            tex:SetPoint("TOPLEFT")
            tex:SetSize(width, floor)
        end
    end
    return atlas
end
local function _paintArt(room, scene, width, floor)
    room.shade:SetAlpha(_paintWall(room.art, scene.workshop, width, floor) and WORKSHOP.shade or 1)
end

local function _buildRecipeRoom(frame)
    local room = Scene.Build(frame)
    _buildArt(room, frame)
    room.shade:SetGradient("VERTICAL", CLEAR, DARK)   -- the name and the facts read on it
    room.shadow = frame:CreateTexture(nil, "BACKGROUND", nil, 5)
    room.shadow:SetTexture(GLOW)
    room.shadow:SetVertexColor(0, 0, 0, 0.8)   -- scheme-invariant: a shadow
    room.plain = frame:CreateTexture(nil, "BORDER")   -- over all of the room
    room.plain:SetAllPoints()
    HDG.Theme:Register(room.plain, "PageGround")
    return room
end

local function _paintRecipeRoom(widget)
    local width, height, scene = widget:GetWidth(), widget:GetHeight(), widget._scene
    if width <= 0 or height <= 0 then return end   -- exception(boundary): frame geometry is 0 before the first layout
    local room, layout = widget._room, _recipeLayout(width, height, scene.foot, scene.board or BOARD)   -- exception(optional): only Decor Quests places its own
    if not scene.itemID and not scene.isRoom then layout.floor = height end   -- exception(nullable): the whole queue's page has no decor; isRoom: as below
    Scene.Paint(room, layout, scene.color, { [4] = scene.itemID }, width, height, 0)
    room.glow:SetShown(scene.itemID ~= nil)
    room.plain:SetShown(scene.itemID == nil and not scene.isRoom)   -- exception(optional): isRoom is Decor Quests' By Zone, whose pictures hang in the room
    _paintArt(room, scene, width, layout.floor)
    room.shade:ClearAllPoints()
    room.shade:SetPoint("TOPLEFT")
    room.shade:SetPoint("BOTTOMRIGHT", widget, "TOPRIGHT", 0, -HEAD_SHADE)
    room.shade:Show()
    local decor = room.pieces[4]
    room.shadow:SetShown(decor:IsShown())
    room.shadow:SetSize(decor:GetWidth(), SHADOW.high)
    room.shadow:SetPoint("BOTTOM", decor, "BOTTOM", 0, -SHADOW.below)
end

HDG.WidgetTypes:Register("recipeScene", {
    build = function(parent)
        local frame = CreateFrame("Frame", nil, parent)
        frame:SetFrameLevel(math.max(0, parent:GetFrameLevel() - 1))   -- under the page's words, as a backing is
        frame._room = _buildRecipeRoom(frame)
        frame:SetScript("OnSizeChanged", function(self) if self._scene then _paintRecipeRoom(self) end end)
        return frame
    end,
    dispatch = { fields = { "scene" }, push = function(widget, values)
        if values.scene == nil then return end   -- exception(nullable): no recipe picked yet
        widget._scene = values.scene
        _paintRecipeRoom(widget)
    end },
    skin = "Bare",
    requiresFont = function() return false end,
    specFields = {},
})

-- ===== A decor on its workshop's wall ========================================
-- A picture in a box of words: `scene` { itemID, workshop }.

local PICTURE_PAD = 7

local function _paintWorkshopPicture(widget)
    local width, height, scene = widget:GetWidth(), widget:GetHeight(), widget._scene
    if width <= 0 or height <= 0 then return end   -- exception(boundary): frame geometry is 0 before the first layout
    _paintWall(widget._art, scene.workshop, width, height)
    Scene.PaintPiece(widget._decor, scene.itemID, width - 2 * PICTURE_PAD, height - 2 * PICTURE_PAD)
end

HDG.WidgetTypes:Register("workshopPicture", {
    build = function(parent)
        local frame = CreateFrame("Frame", nil, parent)
        frame._art   = _artOf(frame)
        frame._decor = frame:CreateTexture(nil, "ARTWORK")
        frame._decor:SetPoint("CENTER")
        frame:SetScript("OnSizeChanged", function(self) if self._scene then _paintWorkshopPicture(self) end end)
        return frame
    end,
    dispatch = { fields = { "scene" }, push = function(widget, values)
        if values.scene == nil then return end   -- exception(nullable): none is open
        widget._scene = values.scene
        _paintWorkshopPicture(widget)
    end },
    skin = "Bare",
    requiresFont = function() return false end,
    specFields = {},
})
