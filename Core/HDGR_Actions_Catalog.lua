-- HDG actions: the collection, catalog loading, and item and NPC names as they arrive.
-- Reducers only; the state they write is built in HDGR_Store.lua.

HDG = HDG or {}

HDG.Actions:Register{ name = "COLLECTION_RESET",
    persists = true,  combatUnsafe = false,
            invalidates = { "account.collection" },
    reduce = function(state, payload)
        -- Wipe the ownership cache so the next reconciler sweep rebuilds from
        -- scratch. The catalog mirror (decorCatalog/catalogByItem/liveDecorIDs)
        -- HousingCatalogObserver owns the row store and clears it on COLLECTION_RESET.
        state.account.collection.ownedDecorIDs = {}
    end }

HDG.Actions:Register{ name = "COLLECTION_BULK_LOAD",
    persists = true,  combatUnsafe = false,
            invalidates = { "account.collection" },
    reduce = function(state, payload)
        -- Wholesale ownership replace. Catalog mirrors are observer-local;
        -- only ownedDecorIDs persists (warm-start seam: HousingCatalogObserver's
        -- _priorOwnership reads it before the session's first build commits).
        state.account.collection.ownedDecorIDs = payload.owned
    end }

HDG.Actions:Register{ name = "COLLECTION_ITEM_LEARNED",
    persists = true,  combatUnsafe = false,
    retainsScroll = true,  -- one piece changed in place; a grid that resets to the top loses the player's place mid-placement (Discord 2026-09-06)
            invalidates = { "account.collection.ownedDecorIDs" },
    reduce = function(state, payload)
        if payload.decorID then
            state.account.collection.ownedDecorIDs[payload.decorID] = true
        end
    end }

HDG.Actions:Register{ name = "COLLECTION_ITEM_REMOVED",
    persists = true,  combatUnsafe = false,
    retainsScroll = true,  -- one piece changed in place; a grid that resets to the top loses the player's place mid-placement (Discord 2026-09-06)
            invalidates = { "account.collection.ownedDecorIDs" },
    reduce = function(state, payload)
        if payload.decorID then
            state.account.collection.ownedDecorIDs[payload.decorID] = nil
        end
    end }

HDG.Actions:Register{ name = "CATALOG_VINTAGE_UPDATE",
    persists = true,  combatUnsafe = false,
            invalidates = { "account.catalogVintage" },
    reduce = function(state, payload)
        -- Observer snapshot diff (see HousingCatalogObserver:_UpdateVintage).
        -- Seed: first-ever sweep populates the snapshot only -- no batch.
        -- Diff: ids join the snapshot AND the current-build "new" batch; a
        -- build change retires the previous patch's batch first. Same-build
        -- ids (mid-patch hotfix additions) merge into the running batch.
        -- Label stamps on EVERY non-seed dispatch (build + label travel
        -- together in the payload; refreshing only on build change let a
        -- same-build merge keep a stale label).
        local cv = state.account.catalogVintage
        if not payload.isSeed then
            if payload.build ~= cv.newBuild then
                cv.newIds, cv.newBuild = {}, payload.build
            end
            cv.newBuildLabel = payload.label
        end
        for _, itemID in ipairs(payload.ids) do
            cv.snapshot[itemID] = true
            if not payload.isSeed then cv.newIds[itemID] = true end
        end
        cv.snapshotBuild = payload.build
    end }

HDG.Actions:Register{ name = "ITEM_INFO_RESOLVED",
    persists = false, combatUnsafe = false,
    invalidates = { "session.itemNames.names",
                                     "account.craft.queue" },
    reduce = function(state, payload)
        -- Write resolved names to cache; one batched dispatch (not per entry).
        -- Path invalidation on .names IS the re-pull signal (species B --
        -- consumers read the data path; the redundant tick dissolved 2026-06-11).
        local names = state.session.itemNames.names
        if payload.entries then
            for _, e in ipairs(payload.entries) do
                if e.itemID and e.name then names[e.itemID] = e.name end
            end
        end
    end }

HDG.Actions:Register{ name = "NPC_NAMES_RESOLVED",
    persists = false, combatUnsafe = false,
    invalidates = { "session.npcNames.names" },
    reduce = function(state, payload)
        local names = state.session.npcNames.names
        for _, e in ipairs(payload.entries) do names[e.npcID] = e.name end
    end }

HDG.Actions:Register{ name = "CATALOG_LOAD_REQUESTED",
    persists = false, combatUnsafe = false, 
    invalidates = { "session.catalog" },
    reduce = function(state, payload)
        state.session.catalog.status = "loading"
    end }

HDG.Actions:Register{ name = "CATALOG_LOAD_FAILED",
    persists = false, combatUnsafe = false,
    invalidates = { "session.catalog.status" },
    reduce = function(state, payload)
        -- Without this, status stays "loading" -> infinite spinner.
        state.session.catalog.status = "error"
    end }

-- Signal-only: `/hdgr refresh`. The observer reacts (rebuilds every row in a fresh
-- sweep past the in-flight coalesce + idle guard); no state mutation here.
HDG.Actions:Register{ name = "CATALOG_FORCE_RELOAD",
    persists = false, combatUnsafe = false,
    invalidates = {},
    reduce = function() end }

HDG.Actions:Register{ name = "CATALOG_REFRESH_QUEUED",
    persists = false, combatUnsafe = false,
    invalidates = { "session.catalog.refreshPending" },
    reduce = function(state, payload)
        state.session.catalog.refreshPending = true
    end }

HDG.Actions:Register{ name = "CATALOG_CATEGORY_TREE_UPDATED",
    persists = false, combatUnsafe = false, 
    invalidates = { "session.house.categoryTree" },
    reduce = function(state, payload)
        -- Blizzard category/subcategory nav snapshot from the observer. Atomic replace
        -- + tick bump so the curator + projects nav selectors invalidate together.
        local ct = state.session.house.categoryTree
        ct.byID       = payload.byID       or {}  -- exception(boundary): atomic-replace; empty keeps table shape if payload omits
        ct.subcatByID = payload.subcatByID or {}  -- exception(boundary): atomic-replace; empty keeps table shape if payload omits
        ct.rootIDs    = payload.rootIDs    or {}  -- exception(boundary): atomic-replace; empty keeps table shape if payload omits
        ct.changeSeq       = ct.changeSeq + 1
    end }
