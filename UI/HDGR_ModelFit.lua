-- HDGR_ModelFit.lua
-- ============================================================================
-- Stands a scene's camera so a decor's whole model fills the frame it is drawn in, whatever
-- the model's size and the frame's shape. Blizzard's cameras are set for a square tile and
-- a tall preview: in a wide frame they cut a tall piece's top off and leave a wide one small.
-- The view angle stays Blizzard's; only the aim (the model's middle) and the distance move.

HDG = HDG or {}
HDG.ModelFit = HDG.ModelFit or {}
local ModelFit = HDG.ModelFit

-- How far the mouse wheel goes, as shares of the fitted distance.
local ZOOM_NEAR, ZOOM_FAR = 0.35, 3

-- The model's middle in the scene, and half its size each way. The box ignores the actor's
-- scale, and the actor's position is scaled with the mesh (Blizzard's GetDropShadowFootprint).
local function _boxOf(actor)
    local x1, y1, z1, x2, y2, z2 = actor:GetActiveBoundingBox()
    if not z2 then return nil end   -- exception(boundary): no box until the model streams in; the actor's size callback asks again
    local s = actor:GetScale()
    local px, py, pz = actor:GetPosition()
    local cx, cy, cz = actor:IsUsingCenterForOrigin()
    local middle = {
        (px + (cx and 0 or (x1 + x2) / 2)) * s,
        (py + (cy and 0 or (y1 + y2) / 2)) * s,
        (pz + (cz and 0 or (z1 + z2) / 2)) * s,
    }
    return middle, { (x2 - x1) / 2 * s, (y2 - y1) / 2 * s, (z2 - z1) / 2 * s }
end

-- Screen units one scene unit takes at distance 1, asked of the game's own projection: the
-- view narrows with the frame's shape.
local function _unitsAtOne(scene, camera, middle, right)
    local ax, ay = scene:Project3DPointTo2D(middle[1], middle[2], middle[3])
    local bx, by = scene:Project3DPointTo2D(middle[1] + right[1], middle[2] + right[2], middle[3] + right[3])
    if not (ax and bx) then return nil end   -- exception(boundary): MayReturnNothing before the scene is first drawn; its OnShow asks again
    return math.sqrt((bx - ax) ^ 2 + (by - ay) ^ 2) / scene:GetEffectiveScale() * camera:GetZoomDistance()
end

local function _dot(a, x, y, z) return a[1] * x + a[2] * y + a[3] * z end

-- The nearest distance at which all eight corners of the box stay inside the frame.
local function _distanceFor(half, yaw, axes, reachX, reachY)
    local cos, sin, distance = math.cos(yaw), math.sin(yaw), 0
    for corner = 0, 7 do
        local x = corner % 2 == 0 and half[1] or -half[1]
        local y = math.floor(corner / 2) % 2 == 0 and half[2] or -half[2]
        local z = corner < 4 and half[3] or -half[3]
        x, y = x * cos - y * sin, x * sin + y * cos
        local toward = -_dot(axes.forward, x, y, z)
        distance = math.max(distance,
            toward + math.abs(_dot(axes.right, x, y, z)) * reachX,
            toward + math.abs(_dot(axes.up, x, y, z)) * reachY)
    end
    return distance
end

local function _fit(scene)
    local fit, camera = scene._hdgrFit, scene:GetActiveCamera()
    local w, h = scene:GetSize()
    if not fit.actor or w <= 0 or h <= 0 then return end   -- exception(boundary): no model asked for yet, or no size before the first layout
    local middle, half = _boxOf(fit.actor)
    if not middle then return end   -- exception(nullable): still streaming (_boxOf)
    camera:SetTarget(middle[1], middle[2], middle[3])
    camera:SnapAllInterpolatedValues()
    scene:SynchronizeActiveCamera()
    local axes = { forward = { scene:GetCameraForward() }, right = { scene:GetCameraRight() }, up = { scene:GetCameraUp() } }
    local units = _unitsAtOne(scene, camera, middle, axes.right)
    if not units then return end   -- exception(nullable): not drawn yet (_unitsAtOne)
    local distance = _distanceFor(half, fit.actor:GetYaw(), axes,
        units / (w / 2 * fit.fillW), units / (h / 2 * fit.fillH))
    if distance <= 0 then return end   -- exception(boundary): an empty box, a model with nothing to see
    camera:SetMinZoomDistance(distance * ZOOM_NEAR)
    camera:SetMaxZoomDistance(distance * ZOOM_FAR)
    camera:SetZoomDistance(distance)
    camera:SnapAllInterpolatedValues()
    scene:SynchronizeActiveCamera()
end

-- Once per scene: it fits its model again whenever it changes size or is shown. `fillW` and
-- `fillH`: how much of the frame the model may take, across and up.
function ModelFit.Attach(scene, fillW, fillH)
    scene._hdgrFit = { fillW = fillW, fillH = fillH }
    scene:HookScript("OnSizeChanged", _fit)
    scene:HookScript("OnShow", _fit)
end

-- After each model handed to `actor`. Every model is drawn at one size first, so a mug and
-- a gate both stand where the scene is lit and nothing is too near the camera to draw.
function ModelFit.Watch(scene, actor)
    scene._hdgrFit.actor = actor
    actor:SetOnSizeChangedCallback(function() _fit(scene) end)
    actor:SetNormalizedScaleAggressiveness(1)
    actor:MarkScaleDirty()
    actor:UpdateScale()   -- does nothing until the model is in; the game then calls it
end
