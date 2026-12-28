-- HDGR_PetScene.lua
-- ============================================================================
-- petScene: the pet on the Pets picture, alone, on a bed or a plinth, or beside you.
-- DELIBERATELY simpler than modelPreview: fixed camera set once, actors CREATED,
-- TransitionToModelSceneID never called -- which is exactly what sidesteps both
-- recorded camera traps (MAINTAIN compounding; per-species authored framing).
-- Up to three actors: decor by fileID (bbox-top seats the pet -- decor is static,
-- so unlike a creature's its bbox is trustworthy), pet by displayID, the player
-- via SetModelByUnit. Actors persist for the widget's life and only re-point
-- when their model key changes; async loads all funnel into _seatAndFrame,
-- which reads current state -- so paint is idempotent and racing loads converge.
-- ============================================================================

HDG = HDG or {}

local SCENE_SEAT_LIFT = 0    -- Phase C seat-point data replaces this per-decor

-- The stage's FOV (SetCameraFieldOfView 0.75) is HORIZONTAL: screenshots put
-- the plinth's 1.30-unit width at ~665 px per unit of tan on a 524 px stage,
-- which is 524 / (2 tan 0.375) exactly. The vertical half-angle follows from
-- the scene's aspect, which changes as the box under it folds and Full view opens,
-- so it is read at frame time, not assumed.
local SCENE_TAN_HALF_FOV = math.tan(0.75 / 2)
-- How much of the frame a decor composition fills. Vertical is the tight axis
-- on a 524x300 stage, and the shot exists to show PROPORTION -- a pet on a
-- thing, with air around the pair -- so at 0.6 the decor's base and the pet's
-- crown each sit a fifth of a frame from the edge. Filling it (the old
-- content x 2.6) put the crown on the edge and cropped the dog's ears (2026-08-27).
local SCENE_FILL_V, SCENE_FILL_H = 0.6, 0.7
-- The decor is framed with THIS much room above it for a pet, every time, so
-- the plinth is the same size and in the same place on every card and a pet's
-- size reads against it (owner ruling 2026-08-27: a camera that refits each
-- pet destroys the comparison the shot exists to make). 1.4 is the 75th-
-- percentile shipped pet height; a rendered idle taller than the envelope
-- pushes the camera back rather than cropping to talons (Albino Buzzard).
local SCENE_PET_ENVELOPE = 1.4

-- The pet's RENDERED extent, scene units, relative to its rendered origin. The
-- runtime box of a loaded actor is the Stand animation's bounds (it equals
-- CreatureModelData.GeoBox, verified), i.e. what is on screen -- a reared eel
-- is 1.78 tall where its bind-pose mesh, which is what the shipped height
-- measures, is 0.61, and a chimaeraling's idle is twice its crouch. That box
-- also carries every hover, so no family guess about who floats is needed.
-- Nil until the model streams, and nil for a TRAVELLING idle: a box taller
-- than PET_IDLE_TRAVEL_CAP x the mesh is the volume the pet jumps through
-- (Gill'dan reads 10x; the six pets checked 2026-08-27 all sit under 3.2x),
-- and framing that makes the pet a speck -- the mesh height stands in.
local PET_IDLE_TRAVEL_CAP = 4
local function _petIdleExtent(widget, spec, meshH)
    local pet = widget._petActor
    if not pet then return nil end   -- exception(nullable): a species with no display renders the 2D fallback, no actor
    local _, minY, minZ, _, maxY, maxZ = pet:GetActiveBoundingBox()
    if not minZ then return nil end   -- exception(boundary): box unread until the model streams; the load callback re-frames
    local sc = spec.petScale
    if (maxZ - minZ) * sc > PET_IDLE_TRAVEL_CAP * meshH then return nil end
    return minZ * sc, maxZ * sc, (maxY - minY) * sc
end

-- The framings tuned by eye were tuned on a 524x300 scene. This is how much further back
-- the same view of height needs the camera in this one: 1 there, less in a taller scene.
local TUNED_ASPECT = 300 / 524
local function _aspectPull(widget)
    local w, h = widget._scene:GetWidth(), widget._scene:GetHeight()
    if w == 0 or h == 0 then return 1 end   -- exception(boundary): frame geometry unset before first layout; the size change re-frames
    return TUNED_ASPECT / (h / w)
end
local YOU_MIN_DIST = 6   -- you stand 1.3 to the side of the pet, about 1 across to your outer hand

local function _sceneCamera(widget, topZ, originZ, spec)
    -- Frame what is RENDERED: the idle's extent once the model has streamed,
    -- the shipped bind-pose height until then, both standing on the rendered
    -- origin. The pet's size itself comes from SetRequestedScale in the paint.
    local meshH = spec.petHeight or 0.9  -- exception(nullable): SizeDB miss; median pet frames fine
    local idleBottom, idleTop, idleWidth = _petIdleExtent(widget, spec, meshH)
    local petTop    = originZ + (idleTop or meshH)
    local petBottom = originZ + (idleBottom or 0)
    local petWidth  = idleWidth or spec.petGirth
    if spec.withYou then
        -- Your character is the ruler here (2.24 tall) and this framing was
        -- approved on the old 524x300 stage: aim at 42% of the stack, 2.6x back.
        -- The same share of a taller scene is closer in, down to where you would
        -- run off its side. Distance also frames width -- snakes are 0.1 tall and 3 long.
        local content = math.max(topZ, petTop, 2.6)
        widget._scene:SetCameraPosition(
            math.max(content * 2.6 * _aspectPull(widget), YOU_MIN_DIST, petWidth * 0.8), 0, content * 0.42)
        return
    end
    -- Decor composition: frame the decor from its base (the plinth's is 0.18
    -- below its origin) to its top plus the pet envelope -- a FIXED span per
    -- decor -- widened only when the pet overruns it in height or width (the
    -- bed is 1.86 across; a snake outreaches any decor). Aim at the middle.
    local w, h = widget._scene:GetWidth(), widget._scene:GetHeight()
    if w == 0 or h == 0 then return end   -- exception(boundary): frame geometry unset before first layout; the size change re-frames
    local bottom = math.min(widget._decorBottomZ, petBottom)
    local top    = math.max(topZ + SCENE_PET_ENVELOPE, petTop)
    local dist = math.max(
        (top - bottom) / (2 * SCENE_TAN_HALF_FOV * (h / w) * SCENE_FILL_V),
        math.max(widget._decorWidth, petWidth) / (2 * SCENE_TAN_HALF_FOV * SCENE_FILL_H),
        1.5)
    widget._scene:SetCameraPosition(dist, 0, (top + bottom) / 2)
end

-- Seat + frame from CURRENT widget state; every async load funnels here and the
-- last one wins, so out-of-order streaming converges without tokens. A nil
-- _decorTopZ means the decor is still streaming -- its own load callback
-- re-enters when the box is readable.
-- Alone = PORTRAIT via Blizzard's FULL card recipe, composed = TRUE SCALE.
-- The portrait needs BOTH halves of what ApplyFromModelSceneActorInfo does:
-- SetNormalizedScaleAggressiveness(1) (fit the runtime box -- which sees
-- animation travel and hover, everything offline data cannot) AND
-- SetUseCenterForOrigin (re-origin the model to its box CENTER). The first
-- attempt shipped only the first half and a snake whose travel-box extends
-- off-origin normalized fine but sat OUTSIDE the camera -- the "blank stage".
-- Centered + normalized, every species lands mid-frame at the same fill.
-- True scale (our photo-verified chain) stays for the decor/You compositions,
-- where relative size is the point (ruling 13).
local PORTRAIT_DIST = 3.4   -- frames the mixin's 2.118 reference box with margin

local function _sceneIsPortrait(spec)
    return not spec.decor and not spec.withYou
end

-- ===== portrait orbit (portrait ONLY, deliberately) =========================
-- Spin / zoom exist while the pet stands alone and NOWHERE else. Once the
-- bed, the plinth or your own character is in shot, the framing IS the
-- information -- the whole point of the composed view is true relative scale --
-- and a camera the player has moved quietly destroys the comparison the shot
-- exists to make. So the controls live behind _sceneIsPortrait and the view
-- resets whenever the selection or the composition changes.
--
-- The ACTOR yaws; the camera does not orbit. Lighting is set in world space, so
-- orbiting swings the pet through its own shadow, while yawing keeps the key
-- light on the viewer's side. SetYaw is 0 = facing camera (verified).
local PORTRAIT_ZOOM_MIN, PORTRAIT_ZOOM_MAX = 1.6, 8.0
-- Elevation stops short of overhead. At the poles the look-at degenerates (the
-- camera is directly above the subject with no meaningful horizon) and the model
-- spins on the spot; 75 degrees gives a steep top-down without reaching it.
local PORTRAIT_ELEV_MAX = math.rad(75)

local function _applyPortraitView(widget)
    local v = widget._portrait
    -- The subject never moves: it stands at the origin and turns on the spot.
    -- Sliding the ACTOR was the right-drag pan, and it is gone (2026-08-27) --
    -- decor's drag moves the camera, and so does this.
    if widget._petActor then
        widget._petActor:SetPosition(0, 0, 0)
        widget._petActor:SetYaw(v.yaw)
    end
    -- The camera rides a circle in the XZ plane CENTRED ON THE ORIGIN, because
    -- that is where the subject is -- Blizzard's own note on
    -- SetCameraOrientationByYawPitchRoll reads "yaw=PI = face -X (toward model at
    -- origin)". Pivoting on half the pet's height instead pushed every model
    -- down the frame by exactly that much (2026-08-27: a 1.82 pet lost its legs,
    -- a 0.29 pet barely moved), which is the measurement that proves the subject
    -- is centred on the origin and not standing on it.
    --
    -- PITCH IS +elev, not -elev. The sign is not documented and was settled by
    -- observation: -elev was in place when a vertical drag slid the pet through
    -- the frame instead of orbiting it, which is the camera looking the wrong way
    -- as it rises. If this ever reads as sliding again, the sign is the first
    -- thing to flip -- it is the only unverified term here.
    local ce, se = math.cos(v.elev), math.sin(v.elev)
    local dist = v.dist * math.max(1, _aspectPull(widget))   -- a flatter scene (Full view) would cut off its head and feet
    widget._scene:SetCameraPosition(dist * ce, 0, dist * se)
    widget._scene:SetCameraOrientationByYawPitchRoll(math.pi, v.elev, 0)
end

local function _resetPortraitView(widget)
    widget._portrait = { yaw = 0, elev = 0, dist = PORTRAIT_DIST }
end

-- ONE zoom step, so the wheel and the zoom buttons cannot drift apart. delta is
-- Blizzard's wheel convention (+1 in, -1 out), which is also what the control
-- frame's zoom buttons send -- they call the scene's OnMouseWheel with their own
-- increment rather than having a zoom path of their own.
local function _portraitZoom(widget, delta)
    local v = widget._portrait
    v.dist = math.max(PORTRAIT_ZOOM_MIN,
             math.min(PORTRAIT_ZOOM_MAX, v.dist - delta * (v.dist * 0.12)))
    _applyPortraitView(widget)
end

-- ===== decor's control row, driven by this stage's camera ===================
-- The five buttons under the decor preview are Blizzard's
-- ModelSceneControlFrameTemplate, and they talk to whatever object you hand
-- SetModelScene: zoom calls scene:OnMouseWheel, rotate calls
-- scene:AdjustCameraYaw / StopCameraYaw, reset calls scene:Reset, and
-- UpdateLayout asks scene:GetActiveCamera():GetZoomAvailable() before it will
-- even show the zoom pair.
--
-- Our ModelScene answers none of those: it is NoCameraControl with hand-built
-- actors and no activeCamera, DELIBERATELY -- that is the Phase D ruling
-- (2026-08-24, owner-verified) that sidesteps the MAINTAIN-compounding and
-- per-species-framing traps. So the buttons get a scene-SHAPED object instead,
-- and Blizzard's own button code runs unmodified against it. No hooks, no
-- overridden mixin methods, and the row behaves exactly as it does under decor.
local _ZOOM_AVAILABLE = { GetZoomAvailable = function() return true end }

-- One tick function for every stage, so holding a rotate button does not build a
-- closure per press. The step and the stage both ride the control frame, which
-- makes "stop" a single act: detach the script.
local function _yawTick(ctrl)
    local widget = ctrl._stage
    widget._portrait.yaw = widget._portrait.yaw + ctrl._yawStep
    _applyPortraitView(widget)
end

local function _portraitControlShim(widget, ctrl)
    return {
        GetActiveCamera = function() return _ZOOM_AVAILABLE end,
        OnMouseWheel    = function(_, delta) _portraitZoom(widget, delta) end,
        -- Rotate is press-and-hold: Blizzard's button sets a direction on mouse
        -- down and clears it on mouse up, and the SCENE is expected to apply it
        -- every frame. The ticker is attached for exactly as long as the button
        -- is held -- an OnUpdate that runs while nothing is rotating is work for
        -- no one, and a step left set behind a hidden row would resume spinning
        -- the moment the row came back.
        AdjustCameraYaw = function(_, direction, increment)
            ctrl._yawStep = (direction == "left" and -1 or 1) * (increment or 0.05)
            ctrl:SetScript("OnUpdate", _yawTick)
        end,
        StopCameraYaw   = function() ctrl:SetScript("OnUpdate", nil) end,
        Reset           = function()
            _resetPortraitView(widget)
            _applyPortraitView(widget)
        end,
    }
end

local function _buildPortraitControls(widget)
    -- ModelSceneControlFrameTemplate is Blizzard SharedXML, the same frame the
    -- decor preview builds. Strict: a client without it should error on the
    -- first build rather than quietly produce a stage with no controls.
    local ctrl = CreateFrame("Frame", nil, widget, "ModelSceneControlFrameTemplate")
    ctrl._stage = widget
    ctrl:SetModelScene(_portraitControlShim(widget, ctrl))
    -- A release that lands off the button never reaches OnMouseUp (the recorded
    -- gotcha), and neither does a row hidden mid-hold. Hiding is therefore the
    -- backstop stop, and every path that ends a rotation goes through it.
    ctrl:SetScript("OnHide", function(self) self:SetScript("OnUpdate", nil) end)
    ctrl:Hide()
    return ctrl
end

-- Controls belong to the PORTRAIT and nothing else: once the bed, the plinth or
-- your character is in shot the framing is the information, so there is nothing
-- for a player to adjust and no button offering to.
local function _syncPortraitControls(widget)
    local spec = widget._sceneSpec  -- exception(nullable): nothing selected
    widget._controls:SetShown(spec ~= nil and _sceneIsPortrait(spec))
end

local function _seatAndFrame(widget)
    local spec = widget._sceneSpec
    if not spec then return end        -- exception(nullable): late load callback after deselect
    local topZ = widget._decorTopZ
    if not topZ then return end
    if _sceneIsPortrait(spec) then
        _applyPortraitView(widget)
        return
    end
    -- The SEAT is not always the box top. A bounding box has no idea where a
    -- bed's cushion is -- its top is the crown of the backrest -- so a per-decor
    -- seat wins where we have one, and the box top stands in where we do not
    -- (right for flat-topped decor: the plinth's mesh ends at its box top).
    local seatZ = widget._seatOverride                      -- exception(nullable): /hdg petseat calibration only
             or (spec.decor and spec.decor.seatZ)           -- exception(nullable): decor with no eyeballed seat yet
             or topZ
    local originZ = seatZ + spec.petLift + SCENE_SEAT_LIFT   -- where the model origin renders, scene units
    if widget._petActor then
        -- petLift grounds hovering meshes: fliers are authored above their
        -- origin and render out of frame without it (Amberglow Stinger).
        --
        -- DIVIDED BY THE PET'S SCALE. An actor's position is applied in its own
        -- scaled frame -- the engine renders the origin at z x GetScale(), not
        -- at z -- so a seat in scene units has to be handed over pre-divided or
        -- a 0.3-scale pet lands at a third of the height it was given. That was
        -- the "seated pet sinks / floats" bug: three pets at three scales, all
        -- back-projected from screenshots to origin = z x scale (docs/
        -- HDGR_PET_SEAT_HANDOFF_2026-08-27.md), and the 1.2 once baked for the
        -- plinth was nothing but 0.378 / 0.3001 for the one pet it was eyeballed
        -- with. Scale-1 pets never showed it, which is why a rat on the bed
        -- looked right and a bird on the plinth did not. VPP's size probe hit the
        -- same wall ("SetPosition works in SCENE units which are NOT the
        -- model-box units") without naming it.
        widget._petActor:SetPosition(0, 0, originZ / spec.petScale)
    end
    _sceneCamera(widget, topZ, originZ, spec)
end

-- The three actors are created ONCE per widget and re-pointed thereafter (the
-- modelPreview pattern): a repaint with an unchanged model touches nothing, so
-- reconciliation pushes never reload models or restart their particle effects.
-- Load callbacks are installed once and read current widget state only.
local function _sceneActor(widget, slot, onLoaded)
    local a = widget[slot]
    if not a then
        a = widget._scene:CreateActor(nil, "ModelSceneActorTemplate")
        a:SetOnModelLoadedCallback(onLoaded)
        widget[slot] = a
    end
    return a
end

-- Where the scene stands in the pane: under the name, over the box or the strip, its
-- camera buttons between. A new shape is a new aspect, so the pet is framed again.
local function _placeScene(widget, edges)
    if widget._sceneEdges == edges then return end
    widget._sceneEdges = edges
    widget._scene:SetPoint("TOPLEFT", 8, -edges.top)
    widget._scene:SetPoint("BOTTOMRIGHT", -8, edges.bottom)
    widget._controls:SetPoint("BOTTOM", widget, "BOTTOM", 0, edges.controls)
end

local function dispatchPetScene(widget, values)
    HDG.PreviewGround.Paint(widget, values.bg)
    _placeScene(widget, values.sceneEdges)
    local scene = values.scene
    widget._sceneSpec = scene
    _syncPortraitControls(widget)
    local keys = widget._sceneKeys
    if not scene then
        if keys.decor or keys.pet or keys.you then
            keys.decor, keys.pet, keys.you = nil, nil, nil
            for _, k in ipairs({ "_decorActor", "_petActor", "_youActor" }) do
                if widget[k] then widget[k]:ClearModel() end
            end
        end
        widget._scene:Hide()
        return
    end
    widget._scene:Show()

    local decorFile = scene.decor and scene.decor.file
    if not decorFile then
        -- OUTSIDE the key-change branch: on the widget's very first paint
        -- keys.decor and decorFile are both nil, the branch below is skipped,
        -- and an uninitialized _decorTopZ left _seatAndFrame bailing -- the
        -- first-selected pet painted unseated under the build-time camera.
        widget._decorTopZ, widget._decorBottomZ, widget._decorWidth = 0, 0, 0
    end
    if keys.decor ~= decorFile then
        keys.decor = decorFile
        if decorFile then
            widget._decorTopZ = nil        -- unknown until the load callback reads the box
            local decorActor = _sceneActor(widget, "_decorActor", function(actor)
                if widget._sceneKeys.decor then
                    -- Nil until the model streams -- it RETURNS nil, it does not
                    -- throw, so there was never anything for a pcall to catch.
                    local _, minY, minZ, _, maxY, maxZ = actor:GetActiveBoundingBox()
                    -- exception(boundary): box unread until the model streams
                    widget._decorTopZ    = maxZ or 0.5
                    widget._decorBottomZ = minZ or 0
                    widget._decorWidth   = maxZ and (maxY - minY) or 1
                    _seatAndFrame(widget)
                end
            end)
            -- The render box, no collision preference: a decor M2's collision box
            -- IS its bounding box (plinth 6023432: identical to four decimals),
            -- and the box top is where the mesh really ends -- the seat that once
            -- looked wrong here was the pet's scale, not this box.
            decorActor:SetModelByFileID(decorFile)
        elseif widget._decorActor then
            widget._decorActor:ClearModel()
        end
    end

    if keys.pet ~= scene.petDisplayID then
        keys.pet = scene.petDisplayID
        -- A new subject starts square-on. Inheriting the last pet's spin means
        -- clicking down the list shows you a row of animals facing away.
        _resetPortraitView(widget)
        if scene.petDisplayID then
            -- Blend None: a REUSED actor lerps between models, so stepping the
            -- list morphs one species into the next (VPP DetailView's finding).
            local pet = _sceneActor(widget, "_petActor", function(actor)
                _seatAndFrame(widget)
                -- The authored card kit, not raw sequence-0 looping: a created
                -- actor restarts its idle each cycle, re-firing one-shot
                -- emitters -- short-idle pets (334ms mote) strobe without this.
                local spec = widget._sceneSpec
                local kit = spec and HDG.PetObserver:CardAnimKit(spec.speciesID)
                widget._petKit = kit   -- PlayPhase restores it when the base idle is clicked
                if kit then actor:PlayAnimationKit(kit) end  -- exception(nullable): species without a card kit keeps the default loop
            end)
            pet:SetAnimationBlendOperation(Enum.ModelBlendOperation.None)
            pet:SetModelByCreatureDisplayID(scene.petDisplayID)
            -- NO arg2: the battle-pet display path renders at CARD scale, not
            -- world scale (Carnivorous Lasher: 0.96 in world, ~2x the player on
            -- the card path -- and VPP's banana exists because cards do not
            -- convey true size). Raw load + SceneScaleDB is the verified
            -- world-scale chain; the card KIT, not arg2, is what stops the
            -- short-idle strobe.
        elseif widget._petActor then
            widget._petActor:ClearModel()
        end
    end
    if widget._petActor and scene.petDisplayID then
        -- Template-correct scale: the actor mixin applies requestedScale on load
        -- and on change; raw SetScale fights its OnUpdate machinery. Both knobs
        -- are dirty-checked, so flipping composition re-applies WITHOUT reload.
        local pet = widget._petActor
        if _sceneIsPortrait(scene) then
            pet:SetUseCenterForOrigin(true, true, true)
            pet:SetRequestedScale(1)
            pet:SetNormalizedScaleAggressiveness(1)
        else
            pet:SetUseCenterForOrigin(false, false, false)
            pet:SetRequestedScale(scene.petScale)
            pet:SetNormalizedScaleAggressiveness(0)
        end
    end

    local youOn = scene.withYou or nil
    if keys.you ~= youOn then
        keys.you = youOn
        if youOn then
            _sceneActor(widget, "_youActor", function(actor)
                actor:SetPosition(0, 1.3, 0)   -- 1.6 cropped at the frame edge
            end):SetModelByUnit("player")   -- verified on a created actor (probe /papro you)
        elseif widget._youActor then
            widget._youActor:ClearModel()
        end
    end

    _seatAndFrame(widget)
end

local function buildPetScene(parent, spec)
    local widget = CreateFrame("Frame", nil, parent)
    widget._camDistance = spec.camDistance or 6
    widget._sceneKeys = {}
    HDG.UI:ModelBackdrop(widget, 0)
    HDG.PreviewGround.Attach(widget)
    _resetPortraitView(widget)
    local scene = CreateFrame("ModelScene", nil, widget, "NoCameraControlModelSceneMixinTemplate")
    scene:SetScript("OnSizeChanged", function() _seatAndFrame(widget) end)
    scene:EnableMouse(true)   -- opaque to the world: without this, hovering the stage tooltips units BEHIND the window
    scene:EnableMouseWheel(true)
    scene:SetCameraPosition(widget._camDistance, 0, 1.2)
    scene:SetCameraOrientationByYawPitchRoll(math.pi, 0, 0)
    scene:SetCameraFieldOfView(0.75)
    scene:SetLightDiffuseColor(0.8, 0.8, 0.8)
    scene:SetLightAmbientColor(0.6, 0.6, 0.6)
    scene:SetLightPosition(1, 0, 1)
    scene:SetLightDirection(-1, 0, -1)
    widget._scene = scene

    widget._controls = _buildPortraitControls(widget)

    -- ===== portrait input ===================================================
    -- Drag left/right spins, drag up/down orbits, wheel zooms -- all three inert
    -- unless the pet is alone on the stage. There is no pan: nothing here moves
    -- the pet off the centre of the frame.
    local function portraitOK()
        local cur = widget._sceneSpec  ---@diagnostic disable-line: undefined-field
        return cur ~= nil and _sceneIsPortrait(cur)
    end

    local function onDrag(_, elapsed)
        local x, y = GetCursorPosition()
        local sc = widget:GetEffectiveScale()
        local dx, dy = (x - widget._dragX) / sc, (y - widget._dragY) / sc
        widget._dragX, widget._dragY = x, y
        local v = widget._portrait  ---@diagnostic disable-line: undefined-field
        -- Signs are INVERTED from the obvious reading (owner, 2026-08-26). The
        -- stage yaws the ACTOR rather than orbiting a camera, so "drag right"
        -- has no inherent direction -- turning the model right and swinging the
        -- viewpoint right are opposite motions, and the model-turning reading is
        -- the one that felt backwards in the hand. Same reasoning as the
        -- inverted-pitch hook on modelPreview above.
        v.yaw = v.yaw + dx * 0.012
        v.elev = math.max(-PORTRAIT_ELEV_MAX,
                 math.min(PORTRAIT_ELEV_MAX, v.elev + dy * 0.008))
        _applyPortraitView(widget)
    end

    scene:SetScript("OnMouseDown", function(_, button)
        if button ~= "LeftButton" then return end
        if not portraitOK() then return end
        widget._dragX, widget._dragY = GetCursorPosition()
        widget:SetScript("OnUpdate", onDrag)
    end)
    -- OnMouseUp is NOT a reliable drag-end (recorded gotcha): a release outside
    -- the frame never reaches it. OnHide and a leave both stop the drag too.
    local function stopDrag()
        widget:SetScript("OnUpdate", nil)
    end
    scene:SetScript("OnMouseUp", stopDrag)
    scene:SetScript("OnLeave", stopDrag)
    widget:SetScript("OnHide", stopDrag)

    scene:SetScript("OnMouseWheel", function(_, delta)
        if not portraitOK() then return end
        _portraitZoom(widget, delta)
    end)

    -- Re-seat and re-frame from current widget state. Every async load already
    -- funnels through the same path; this is the door in for a caller that
    -- changed something the dispatcher cannot see -- today only /hdg petseat.
    function widget:Reframe() _seatAndFrame(self) end

    -- The controller's imperative surface (plays are NOT state):
    function widget:PlayPhase(animID, variation)
        local pet = self._petActor  ---@diagnostic disable-line: undefined-field
        if HDG.Store:GetState().account.config.debug then
            _G.print(("[HDG petscene] PlayPhase(%s, %s) actor=%s loaded=%s kit=%s"):format(
                tostring(animID), tostring(variation), tostring(pet ~= nil),
                tostring(pet and pet:IsLoaded()), tostring(self._petKit)))  ---@diagnostic disable-line: undefined-field
        end
        if not pet then return end
        if animID == 0 and (variation or 0) == 0 and self._petKit then
            -- Base idle clicked: restore the card kit rather than raw looping
            -- sequence 0 -- the raw loop restarts one-shot emitters and strobes
            -- short-idle pets (the mote), which the kit exists to prevent.
            pet:PlayAnimationKit(self._petKit)
            return
        end
        pet:StopAnimationKit()   -- the card kit owns the idle; a clicked phase takes over
        pet:SetAnimation(animID, variation)
    end
    return widget
end

HDG.WidgetTypes:Register("petScene", {
    build    = function(parent, spec) return buildPetScene(parent, spec) end,
    dispatch = { fields = { "scene", "bg", "sceneEdges" }, push = dispatchPetScene },
    requiresFont = function() return false end,
    destroy  = HDG.UI.DestroyWidget,
    specFields = { "camDistance" },
})

-- The one stage, for what plays on it and what measures it.
--
-- HDG.mainFrame, not the rootFrame handed to Wire(): that proved to be a
-- different frame whose .widgets never held the stage.
function HDG.UI:PetStage()
    return HDG.mainFrame and HDG.mainFrame.widgets["petDetailPanel.stage"]   -- exception(nullable): no frame before first open
end
