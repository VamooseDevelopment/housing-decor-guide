-- HDG actions: the Architect: houses, layouts and the room catalog (furnishings: HDGR_StoreFurnishings.lua).
-- Reducers only; the state they write is built in HDGR_Store.lua.

HDG = HDG or {}

local _nextVersionID = HDG.StoreShared.NextVersionID

-- Placements for a new what-if layout: copy the source's (tags ride as roomID;
-- rooms are shared by reference, never copied), or seed a from-scratch design
-- with just the centre-canvas Entry anchor. Returns placements, slotSeq. (D1)
local function _copyOrSeedLayoutPlacements(srcLayout)
    if srcLayout then
        local placements = {}
        for key, pl in pairs(srcLayout.placements) do
            placements[key] = { floor = pl.floor, x = pl.x, y = pl.y,
                                rotation = pl.rotation, shape = pl.shape, floors = pl.floors,
                                roomID = pl.roomID,   -- v8: tags copy; rooms shared by reference
                                capturedID = pl.capturedID, capturedName = pl.capturedName }
        end
        return placements, srcLayout.slotSeq or 0
    end
    -- From-scratch: exactly one Entry (the anchor; palette never offers it),
    -- centre-canvas so building starts from the door.
    return { ["slot:1"] = { floor = 1, x = 10, y = 10, rotation = 0, shape = "entry" } }, 1
end

-- Reverse index of roomID TAG -> layouts it appears in. _reindex adds every
-- tag in `placements` to layout `lid` (+1 per copy); _deindex (version delete)
-- drops them. Keyed by TAG, not placement key (review 17: the key form was a
-- silent no-op against account.rooms). (D1)
local function _reindexRoomLayouts(idx, placements, lid)
    for _, pl in pairs(placements) do
        if pl.roomID then
            idx.roomLayouts[pl.roomID] = idx.roomLayouts[pl.roomID] or {}
            idx.roomLayouts[pl.roomID][lid] = (idx.roomLayouts[pl.roomID][lid] or 0) + 1
        end
    end
end

local function _deindexRoomLayouts(idx, placements, lid)
    for _, pl in pairs(placements) do
        if pl.roomID and idx.roomLayouts[pl.roomID] then idx.roomLayouts[pl.roomID][lid] = nil end
    end
end

HDG.Actions:Register{ name = "PROJECTS_UPSERT_HOUSE",
    persists = true, combatUnsafe = false,
            invalidates = { "account.projects.houses" },
    reduce = function(state, payload)
        if payload.houseID then
            local p = state.account.projects
            local house = p.houses[payload.houseID] or {}
            for k, v in pairs(payload.fields or {}) do house[k] = v end
            p.houses[payload.houseID] = house
        end
    end }

HDG.Actions:Register{ name = "PROJECTS_CAPTURE_COMMIT",
    persists = true, combatUnsafe = false,
            invalidates = { "account.projects.houses", "account.projects.layouts", "account.rooms",
                            "session.furn", "session.furnIndex",
                    "account.projects.versionSeq" },
    reduce = function(state, payload)
        -- Atomic apply of a finalized capture; observer pre-computes matched/new/orphan + connections.
        local p = state.account.projects
        if payload.houseID then
            local house = p.houses[payload.houseID] or {}
            house.lastCapturedAt = payload.lastCapturedAt or house.lastCapturedAt
            if payload.houseName        then house.name             = payload.houseName end
            if payload.plotID           then house.plotID           = payload.plotID end
            if payload.neighborhoodName then house.neighborhoodName  = payload.neighborhoodName end
            p.houses[payload.houseID] = house
        end
        -- CAPTURE path mirrors REALITY -> the house's CURRENT layout (never the
        -- active one). v7 truth lives in StoreFurnishings.ApplyCapture: placements
        -- ONLY -- capture can never touch rooms' furnishing fields.
        if payload.houseID then
            HDG.StoreFurnishings.ApplyCapture(state, payload)
        end
    end }

HDG.Actions:Register{ name = "PROJECTS_HOUSE_TICK",
    persists = false, combatUnsafe = false,
    retainsScroll = true,  -- the companion grid reads the budget: each placement re-pushes it in place (Discord 2026-09-06)
    invalidates = { "session.house.budget", "session.house.numFloors", "session.house.editorActive" },
    reduce = function(state, payload)
        -- Partial patch from HousingObserver; each event updates the subset it knows.
        local h = state.session.house
        if payload.budget       then h.budget = payload.budget end
        if payload.numFloors    ~= nil then h.numFloors = payload.numFloors end
        if payload.editorActive ~= nil then h.editorActive = payload.editorActive end
    end }

HDG.Actions:Register{ name = "PROJECTS_ROOM_CATALOG_UPDATED",
    persists = false, combatUnsafe = false, 
    invalidates = { "session.house.roomCatalog" },
    reduce = function(state, payload)
        -- Atomic replace + tick bump; room-source/stock selectors invalidate together.
        local rc = state.session.house.roomCatalog
        rc.byShapeID = payload.byShapeID or {}  -- exception(boundary): atomic-replace; empty keeps table shape if payload omits
        rc.entries   = payload.entries   or {}  -- exception(boundary): atomic-replace; empty keeps table shape if payload omits
        rc.changeSeq      = rc.changeSeq + 1
    end }

HDG.Actions:Register{ name = "PROJECTS_CLEAR_HOUSE",
    persists = true, combatUnsafe = false,
            invalidates = { "account.projects.layouts", "session.furn", "session.furnIndex" },
    reduce = function(state, payload)
        -- Recapture prep. v8: placements persist (ApplyCapture matches by
        -- capturedID in place, so roomID tags survive); only capture-owned
        -- placements above payload.maxFloor are pruned (deleted floors never
        -- get swept). Resets the capture summary echo.
        if payload.houseID then
            HDG.StoreFurnishings.ClearLayout(state, payload)
        end
    end }

HDG.Actions:Register{ name = "PROJECTS_SET_ACTIVE_VERSION",
    persists = true, combatUnsafe = false,
            invalidates = "*",
    reduce = function(state, payload)
        -- Switch active version for a house. Invalidates "*" (canvas reads two-level keys).
        if payload.houseID and payload.versionID then
            local house = state.account.projects.houses[payload.houseID]
            if house then house.activeVersionID = payload.versionID end
        end
    end }

HDG.Actions:Register{ name = "PROJECTS_CREATE_VERSION",
    persists = true, combatUnsafe = false,
            invalidates = "*",
    reduce = function(state, payload)
        -- v7: branch a what-if LAYOUT. Placements copy; ROOMS ARE SHARED BY
        -- REFERENCE (vary a room via a room VARIANT, never per-layout copies).
        if not payload.houseID then return end
        local p     = state.account.projects
        local house = p.houses[payload.houseID]
        if not house then return end  -- exception(nullable): stale UI houseID
        local lid       = _nextVersionID(p)
        local srcLayout = payload.basedOn and p.layouts[payload.basedOn]  -- exception(nullable): from-scratch designs have no basis
        local placements, slotSeq = _copyOrSeedLayoutPlacements(srcLayout)
        p.layouts[lid] = {
            houseID   = payload.houseID, name = payload.name or "What-if",  -- exception(boundary): CREATE_VERSION payload may omit name
            createdAt = payload.createdAt, basedOn = payload.basedOn,
            placements = placements, slotSeq = slotSeq,
        }
        house.activeVersionID = lid
        _reindexRoomLayouts(state.session.furnIndex, placements, lid)
    end }

HDG.Actions:Register{ name = "PROJECTS_DELETE_VERSION",
    persists = true, combatUnsafe = false,
            invalidates = "*",
    reduce = function(state, payload)
        -- v7: remove a what-if LAYOUT (NEVER the live/current one). Rooms and
        -- their furnishings persist by construction -- only references die.
        -- Reverse-index GC prevents phantom "in N layouts" counts (12 #4).
        if payload.houseID and payload.versionID then
            local p     = state.account.projects
            local house = p.houses[payload.houseID]
            local lid   = payload.versionID
            if house and lid ~= house.currentVersionID and p.layouts[lid] then
                _deindexRoomLayouts(state.session.furnIndex, p.layouts[lid].placements, lid)
                p.layouts[lid] = nil
                if house.activeVersionID == lid then
                    house.activeVersionID = house.currentVersionID
                end
                state.session.furn.changeSeq = state.session.furn.changeSeq + 1
            end
        end
    end }

HDG.Actions:Register{ name = "PROJECTS_SET_VERSION_FLOORS",
    persists = true, combatUnsafe = false,
            invalidates = { "account.projects.layouts" },
    reduce = function(state, payload)
        -- Set the floor count on a what-if version (1..3 cap; enforced here too, not just
        -- the controller, so the store never holds an out-of-range value). nil clears the
        -- override -> floorTabs falls back to scanning room IDs + session.house.numFloors.
        if payload.versionID and payload.numFloors ~= nil then
            local layout = state.account.projects.layouts[payload.versionID]   -- exception(nullable): stale UI layout id
            if layout then
                local n = math.max(1, math.min(3, math.floor(payload.numFloors)))
                layout.numFloors = n
            end
        end
    end }

HDG.Actions:Register{ name = "PROJECTS_RENAME_VERSION",
    persists = true, combatUnsafe = false,
            invalidates = { "account.projects.layouts" },
    reduce = function(state, payload)
        -- Rename a version (name only; structural fields stay locked).
        if payload.versionID and payload.name then
            local layout = state.account.projects.layouts[payload.versionID]   -- exception(nullable): stale UI layout id
            if layout then layout.name = payload.name end
        end
    end }

HDG.Actions:Register{ name = "PROJECTS_IMPORT_LAYOUT",
    persists = true, combatUnsafe = false,
            invalidates = "*",
    reduce = function(state, payload)
        -- Thin (matches PROJECTS_PLACE_STACKED): the CONTROLLER builds the version
        -- record from the decoded layout, re-keying roomIDs to the target house. The
        -- reducer only mints the id (the counter is state-resident, so minting must be
        -- reducer-side) + activates it, so the controller can read the id back.
        if payload.houseID and payload.version then
            local p     = state.account.projects
            local house = p.houses[payload.houseID]
            -- Importing into an owned-but-uncaptured house creates its record.
            if not house then house = {}; p.houses[payload.houseID] = house end
            -- Stamp the display name the chooser carried; a captured name
            -- (richer: plot-prefixed) is never overwritten.
            if payload.houseName and (not house.name or house.name == "") then
                house.name = payload.houseName
            end
            local lid = _nextVersionID(p)
            payload.version.placements = payload.version.placements or {}   -- exception(boundary): controller-built record
            p.layouts[lid] = payload.version
            house.activeVersionID = lid
        end
    end }

HDG.Actions:Register{ name = "PROJECTS_FOCUS_HOUSE",
    persists = true, combatUnsafe = false,
            invalidates = "*",
    reduce = function(state, payload)
        -- Switch which house the Architect/Projects views show. A monotonic focusSeq
        -- bump makes this house win the house pick (no separate "active" pointer + no
        -- new selector reads -- focusSeq lives under the house record). Focusing an
        -- as-yet-uncaptured house (picked from the owned-houses dropdown) creates a
        -- focus STUB so the pick sticks; capturing it later UPSERTs the same token.
        if payload.houseID then
            local p     = state.account.projects
            local house = p.houses[payload.houseID]
            if not house then house = {}; p.houses[payload.houseID] = house end
            p.houseFocusSeq = (p.houseFocusSeq or 0) + 1
            house.focusSeq  = p.houseFocusSeq
        end
    end }

HDG.Actions:Register{ name = "PROJECTS_PICKER_SET_SOURCE",
    persists = false, combatUnsafe = false, 
    invalidates = { "session.ui.projects.pickerSource" },
    reduce = function(state, payload)
        -- Picker source axis (dropdown intent; scalar session write).
        state.session.ui.projects.pickerSource = payload.source or "all"
    end }

HDG.Actions:Register{ name = "PROJECTS_FURN_TOGGLE_COLLAPSE",
    persists = false, combatUnsafe = false, 
    invalidates = { "session.ui.projects.furnCollapsed" },
    reduce = function(state, payload)
        -- Fold/unfold one set group in the room detail (reducer-owned flip;
        -- session-only -- the panel is a workspace, not a dashboard).
        if payload.setID then
            local c = state.session.ui.projects.furnCollapsed
            c[payload.setID] = not c[payload.setID] or nil
        end
    end }
