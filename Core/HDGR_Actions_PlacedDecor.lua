-- HDG actions: what is placed in the house: the placed list and Recent Activity.
-- Reducers only; the state they write is built in HDGR_Store.lua.

HDG = HDG or {}

local RECENT_SESSION_CAP = 20   -- keep N most-recent sessions per house
local RECENT_ACTION_CAP  = 40   -- keep N most-recent place/remove ACTIONS per session (strip feed)

-- Append a placed/removed event to the active session for houseKey, lazily
-- opening a session if none is active (a placement/removal before an explicit
-- RECENT_SESSION_START). Aggregates by itemID. `kind` is "placed" or "removed".
-- Open a fresh RecentActivity session for `house`, sealing the previous one and
-- evicting past the cap. An active session that recorded NO events is reused so
-- opening/closing the editor without placing anything doesn't spam empty
-- sessions. Sibling of _recentAppend ("open a session" vs "append an event"). (D3)
local function _openNewRecentSession(house)
    local newestID = house.sessionOrder[1]
    local newest   = newestID and house.sessions[newestID]
    if newest and not newest.endedAt and (newest.eventCount or 0) == 0 then return end  -- reuse the empty active one
    if newest and not newest.endedAt then newest.endedAt = _G.time() end  -- exception(boundary): wall-clock stamp
    local sid = _G.time()  -- exception(boundary): wall-clock session key (single-player surface; collision accepted, owner call 2026-07-17)
    if house.sessions[sid] then sid = sid + 1 end  -- collision-safe within one second
    house.sessions[sid] = { sessionID = sid, startedAt = sid, endedAt = nil,
                            eventCount = 0, events = {}, actions = {} }
    table.insert(house.sessionOrder, 1, sid)
    while #house.sessionOrder > RECENT_SESSION_CAP do
        house.sessions[table.remove(house.sessionOrder)] = nil
    end
end

local function _recentAppend(state, houseKey, itemID, kind)
    if not (houseKey and itemID) then return end
    local ra = state.account.recentActivity
    local house = ra.houses[houseKey]
    if not house then
        house = { sessionOrder = {}, sessions = {} }
        ra.houses[houseKey] = house
        ra.lastHouseKey = ra.lastHouseKey or houseKey
    end
    local sid     = house.sessionOrder[1]
    local session = sid and house.sessions[sid]
    if not (session and not session.endedAt) then
        sid = (_G.time and _G.time()) or 0   -- exception(boundary): session id = wall-clock stamp
        if house.sessions[sid] then sid = sid + 1 end
        session = { sessionID = sid, startedAt = sid, endedAt = nil, eventCount = 0, events = {}, actions = {} }
        house.sessions[sid] = session
        table.insert(house.sessionOrder, 1, sid)
    end
    local ev = session.events[itemID]
    if not ev then
        ev = { itemID = itemID, placed = 0, removed = 0, lastTs = 0 }
        session.events[itemID] = ev
    end
    ev[kind]          = (ev[kind] or 0) + 1
    ev.lastTs         = (_G.time and _G.time()) or 0   -- exception(boundary): last-event wall-clock stamp
    session.eventCount = (session.eventCount or 0) + 1
    -- Per-ACTION log for the recent STRIP (1 card = 1 place/remove action), newest
    -- first, capped. The `events` aggregate above still powers the recent-MODE grid
    -- (per-item multiples). actions seeded on new sessions; or-{} covers pre-existing
    -- persisted sessions (SV migration boundary).
    session.actions = session.actions or {}
    table.insert(session.actions, 1, { itemID = itemID, kind = kind, ts = ev.lastTs })
    for i = #session.actions, RECENT_ACTION_CAP + 1, -1 do session.actions[i] = nil end
end

HDG.Actions:Register{ name = "STYLES_PLACED_DECOR_REMOVED",
    persists = true, combatUnsafe = false,
    retainsScroll = true,  -- one piece changed in place; a grid that resets to the top loses the player's place mid-placement (Discord 2026-09-06)
            invalidates = { "session.styles.placedDecor", "account.recentActivity" },
    reduce = function(state, payload)
        local guid = payload.decorGUID
        if guid then
            -- Record the removal in RecentActivity. itemID comes from the live
            -- placedDecor entry when present (decor placed/edited this session), else
            -- from payload.itemID (parsed from the GUID in the observer) so removing
            -- PRE-EXISTING decor still counts. Attributed to the active house.
            local entry  = state.session.styles.placedDecor[guid]
            local itemID = (entry and entry.itemID) or payload.itemID
            if itemID then
                _recentAppend(state, state.account.recentActivity.lastHouseKey,
                              itemID, "removed")
            end
            state.session.styles.placedDecor[guid] = nil
        end
    end }

HDG.Actions:Register{ name = "STYLES_PLACED_DECOR_CLEAR",
    persists = false, combatUnsafe = false, 
    invalidates = { "session.styles.placedDecor" },
    reduce = function(state, payload)
        state.session.styles.placedDecor = {}
    end }

HDG.Actions:Register{ name = "RECENT_SESSION_START",
    persists = true, combatUnsafe = false,
            invalidates = { "account.recentActivity", "session.ui.companion.selectedItemID",
                            "session.ui.companion.lastPick" },
    reduce = function(state, payload)
        -- Seal the active (newest, unsealed) session, open a fresh one. Keyed
        -- by the stable faction house id. Caps history at RECENT_SESSION_CAP.
        -- An active session that recorded NO events is reused (so opening/
        -- closing the editor without placing anything doesn't spam empty
        -- "Now (0)" sessions).
        local key = payload.houseKey
        if not key then return end
        local ra = state.account.recentActivity
        ra.lastHouseKey = key
        local house = ra.houses[key]
        if not house then house = { sessionOrder = {}, sessions = {} }; ra.houses[key] = house end
        _openNewRecentSession(house)
        -- A new edit session puts the companion's Recent back on the newest
        -- session: a session picked last time is sealed now, and holding it would
        -- hide everything placed from here on.
        local comp = state.session.ui.companion
        comp.lastPick.recent = nil
        if comp.mode == "recent" then comp.selectedItemID = nil end
    end }

HDG.Actions:Register{ name = "RECENT_DECOR_PLACED",
    persists = true, combatUnsafe = false,
    retainsScroll = true,  -- one piece changed in place; a grid that resets to the top loses the player's place mid-placement (Discord 2026-09-06)
            invalidates = { "account.recentActivity" },
    reduce = function(state, payload)
        _recentAppend(state, payload.houseKey, payload.itemID, "placed")
    end }

HDG.Actions:Register{ name = "STYLES_SNAPSHOT_PLACED",
    persists = true, combatUnsafe = false, invalidates = { "account.collections",
                    "account.collectionSeq" },
    reduce = function(state, payload)
        -- Account-wide snapshot of everything the player has placed. The controller
        -- scans the catalog (numPlaced>0) and passes distinct itemIDs in payload.items
        -- (reducer stays pure -- no observer call here). This is the only taint-safe
        -- full placed-decor list; a per-house split is impossible (GetAllPlacedDecor
        -- taints, editor-frame hooks taint) -- see docs/HDGR_HOUSE_SNAPSHOTS.md.
        -- takenAt + displayName stamped at the dispatch site (date()/time() boundary).
        local items = payload.items or {}  -- exception(boundary): placed-decor list stamped at dispatch site
        if #items == 0 then return end
        local ts = payload.takenAt or 0  -- exception(boundary): takenAt stamped at dispatch site (time() boundary)
        -- Monotonic id (NOT the timestamp) so two snapshots in the same second can't
        -- collide-overwrite; same counter as smartset ids. takenAt stays for display.
        state.account.collectionSeq = (state.account.collectionSeq or 0) + 1  -- exception(boundary): pre-counter saved accounts lack collectionSeq
        local id = "snapshot:" .. state.account.collectionSeq
        state.account.collections = state.account.collections or {}
        state.account.collections[id] = {
            id          = id,
            type        = "snapshot",
            displayName = payload.displayName or ("Snapshot " .. tostring(ts)),
            description = "",
            items       = items,
            takenAt     = ts,
            iconAtlas   = HDG.Constants.SNAPSHOT_ICON_ATLAS,  -- decorate-mode house glyph
        }
    end }

HDG.Actions:Register{ name = "STYLES_PLACED_DECOR_OBSERVED_BATCH",
    persists = false, combatUnsafe = false,
    retainsScroll = true,  -- one piece changed in place; a grid that resets to the top loses the player's place mid-placement (Discord 2026-09-06)
    invalidates = { "session.styles.placedDecor", "session.styles.currentArea" },
    reduce = function(state, payload)
        -- Bulk variant used by HousingObserver to coalesce the
        -- HOUSING_DECOR_CUSTOMIZATION_CHANGED burst on edit-mode entry
        -- (~N events in one frame). One reducer pass writes all entries,
        -- one invalidation, one subscriber fan-out -- vs N dispatches in
        -- the unbatched path.
        --
        -- Bulk fills (edit-mode entry) re-enumerate already-placed decor;
        -- they shouldn't reset placedAt (these aren't "new" placements).
        -- The dispatcher sets payload.bulkFill=true so we preserve existing
        -- placedAt timestamps; only assign a fresh placedAt for GUIDs we
        -- haven't seen before this session.
        local now = time()
        local map = state.session.styles.placedDecor
        for _, e in ipairs(payload.entries) do
            local guid = e.decorGUID
            if guid then
                local existing = map[guid]
                map[guid] = {
                    decorGUID = guid,
                    decorID   = e.decorID,
                    areaID    = e.areaID,
                    itemID    = e.itemID,
                    name      = e.name,
                    placedAt  = (existing and existing.placedAt) or now,
                }
                -- Last burst wins: entering an area re-bursts that area, so the
                -- final entry of the batch names where the player now is.
                --
                -- CAVEAT (review 2026-08-23, NOT fully closed): batch order is Blizzard's
                -- event order, not a statement about where the player stands, and a burst
                -- can carry decor from several areas including neighbouring plots. The
                -- dispatcher now refuses to retarget while the player is not in an owned
                -- house or on an owned plot (HousingObserver stamps payload.ownedContext),
                -- which stops a neighbour's plot hijacking the view from outside. It does NOT settle the
                -- case where a mixed burst arrives while you ARE inside your own house --
                -- areaID is parsed from the decor GUID and no API answers "which area am I
                -- in", so closing that needs a live probe of what a real burst contains.
                if e.areaID and payload.ownedContext ~= false then
                    state.session.styles.currentArea = e.areaID
                end
            end
        end
    end }
