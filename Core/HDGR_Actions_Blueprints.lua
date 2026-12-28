-- HDG actions: the Blueprints tab and Library.
-- Reducers only; the state they write is built in HDGR_Store.lua.

HDG = HDG or {}

local _toggleSetMember = HDG.StoreShared.ToggleSetMember

-- ===== Blueprints tab (12.1) ================================================
-- All server-derived except SET_LABEL/FORGET (the persisted labels slice).
-- Reduces are STRICT: the observer is the Blizzard boundary and guards there;
-- payloads here are internally guaranteed.

HDG.Actions:Register{ name = "BLUEPRINT_AVAILABLE_SET", persists = false,
    invalidates = { "session.blueprints.available" },
    reduce = function(state, payload) state.session.blueprints.available = payload.available end }

HDG.Actions:Register{ name = "BLUEPRINT_COLLECTION_RECEIVED", persists = false,
    invalidates = { "session.blueprints.groups", "session.blueprints.slots" },
    reduce = function(state, payload)
        state.session.blueprints.groups = payload.groups
        state.session.blueprints.slots  = payload.slots
    end }

HDG.Actions:Register{ name = "BLUEPRINT_CONTENTS_REQUESTED", persists = false,
    invalidates = { "session.blueprints.manifests" },
    reduce = function(state, payload)
        state.session.blueprints.manifests[payload.shareCode] = { status = "pending", requestedAt = payload.requestedAt }
    end }

HDG.Actions:Register{ name = "BLUEPRINT_CONTENTS_RECEIVED", persists = false,
    invalidates = { "session.blueprints.manifests", "account.blueprints.factions", "account.blueprints.gone" },
    reduce = function(state, payload)
        -- Stale-target guard: the manifest carries its own targetHouseGUID; if a
        -- target is selected and this response is for a different one, a newer
        -- request is in flight -- drop it (latest-wins without request tokens).
        local sb = state.session.blueprints
        if sb.targetHouseGUID and payload.raw.targetHouseGUID ~= sb.targetHouseGUID then return end
        sb.manifests[payload.shareCode] = { status = "received", raw = payload.raw }
        state.account.blueprints.gone[payload.shareCode] = nil   -- it answered, so it exists
        -- Faction (House/Exterior only) is derived at the observer boundary and
        -- cached persistently, so the list row stays tinted across reloads.
        if payload.faction then
            state.account.blueprints.factions[payload.shareCode] = payload.faction
        end
    end }

-- payload.gone: the server answered that the blueprint no longer exists (its
-- owner deleted it). That fact is kept across sessions and WRITTEN INTO THE
-- NOTE (owner ruling 2026-11-15: a real note, not a display-only mark), ahead
-- of anything the player wrote, so the Library shows it and the player can
-- choose to forget the code. Written once, when the mark is first set: a note
-- the player then edits or clears is theirs and is not stamped again.
HDG.Actions:Register{ name = "BLUEPRINT_CONTENTS_FAILED", persists = true,
    invalidates = { "session.blueprints.manifests", "account.blueprints.gone", "account.blueprints.notes" },
    reduce = function(state, payload)
        state.session.blueprints.manifests[payload.shareCode] =
            { status = "failed", reasonCode = payload.reasonCode, timedOut = payload.timedOut }
        local ab = state.account.blueprints
        if not payload.gone or ab.gone[payload.shareCode] then return end
        ab.gone[payload.shareCode] = true
        local note = ab.notes[payload.shareCode]  -- exception(nullable): no note yet
        ab.notes[payload.shareCode] = note and (payload.goneNote .. "\n" .. note) or payload.goneNote
    end }

-- Decor storage changed (a purchase, a placement, a crate), so every cached
-- manifest's "have/need" counts may now be wrong. Mark, never fetch: a player
-- buying a hundred pieces one at a time fires this a hundred times, and the
-- fetch belongs to the moment someone looks (row select / the Refresh button).
HDG.Actions:Register{ name = "BLUEPRINT_MANIFESTS_STALE", persists = false,
    invalidates = { "session.blueprints.manifests" },
    reduce = function(state)
        for _, m in pairs(state.session.blueprints.manifests) do
            if m.status == "received" then m.stale = true end
        end
    end }

HDG.Actions:Register{ name = "BLUEPRINT_PENDING_TICK", persists = false,
    invalidates = { "session.blueprints.pendingNow" },
    reduce = function(state, payload) state.session.blueprints.pendingNow = payload.now end }

HDG.Actions:Register{ name = "BLUEPRINT_SELECT", persists = false,
    invalidates = { "session.blueprints.selectedCode" },
    reduce = function(state, payload)
        state.session.blueprints.selectedCode = payload.shareCode
    end }

HDG.Actions:Register{ name = "BLUEPRINT_PASTE_ADD", persists = true,
    invalidates = { "account.blueprints.pasted", "account.blueprints.pastedTypes", "account.blueprints.pastedAt" },
    reduce = function(state, payload)
        local ab = state.account.blueprints
        if payload.blueprintType then ab.pastedTypes[payload.shareCode] = payload.blueprintType end
        for i = 1, #ab.pasted do if ab.pasted[i] == payload.shareCode then return end end
        ab.pasted[#ab.pasted + 1] = payload.shareCode
        -- First paste wins the stamp: a re-paste of a known code is a no-op above.
        if payload.pastedAt then ab.pastedAt[payload.shareCode] = payload.pastedAt end  -- exception(optional): callers that predate the stamp (tests, API) omit it
    end }

HDG.Actions:Register{ name = "BLUEPRINT_SET_TARGET_HOUSE", persists = false,
    invalidates = { "session.blueprints.targetHouseGUID" },
    reduce = function(state, payload) state.session.blueprints.targetHouseGUID = payload.houseGUID end }

HDG.Actions:Register{ name = "BLUEPRINT_SET_LABEL", persists = true,
    invalidates = { "account.blueprints.labels" },
    reduce = function(state, payload) state.account.blueprints.labels[payload.shareCode] = payload.label end }

-- SAFETY: HDG-state-only. NEVER calls C_HousingBlueprint.DeleteBlueprint --
-- Blizzard's real blueprint catalog is never touched. The forget `x` renders
-- ONLY on pasted rows (controller), so there is no HDG path to delete a saved blueprint.
HDG.Actions:Register{ name = "BLUEPRINT_FORGET", persists = true,
    invalidates = { "account.blueprints.pasted", "account.blueprints.pastedTypes",
                    "account.blueprints.labels", "account.blueprints.factions",
                    "account.blueprints.pastedAt", "account.blueprints.notes",
                    "account.blueprints.gone",
                    "session.blueprints.selectedCode", "session.blueprints.manifests" },
    reduce = function(state, payload)
        local ab, sb, np = state.account.blueprints, state.session.blueprints, {}
        for i = 1, #ab.pasted do if ab.pasted[i] ~= payload.shareCode then np[#np + 1] = ab.pasted[i] end end
        ab.pasted = np
        ab.pastedTypes[payload.shareCode] = nil
        ab.labels[payload.shareCode] = nil
        ab.factions[payload.shareCode] = nil
        ab.pastedAt[payload.shareCode] = nil
        ab.notes[payload.shareCode]    = nil
        ab.gone[payload.shareCode]     = nil
        sb.manifests[payload.shareCode] = nil
        if sb.selectedCode == payload.shareCode then sb.selectedCode = np[1] end  -- exception(nullable): may be no codes left
    end }

-- Picker fold sections ("Pasted codes" / "Your catalog"). Sparse set: only
-- folded sections are present, so a never-toggled section reads open.
HDG.Actions:Register{ name = "BLUEPRINT_TOGGLE_SECTION", persists = true,
    retainsScroll = true,  -- a section header is clicked mid-list; yanking to the top loses the user's place
    invalidates = { "account.ui.blueprints.collapsedSections" },
    reduce = function(state, payload)
        _toggleSetMember(state.account.ui.blueprints.collapsedSections, payload.section)
    end }

-- Library preference: leave automatic saves out of the All list.
HDG.Actions:Register{ name = "BLUEPRINT_SET_HIDE_BACKUPS", persists = true,
    invalidates = { "account.ui.blueprints.hideBackups" },
    reduce = function(state, payload) state.account.ui.blueprints.hideBackups = payload.hide == true end }

-- Library column-header click: same column flips direction, a new column
-- resets to the first sort direction declared for it on
-- HDG.Constants.BLUEPRINT_LIBRARY_COLUMNS (text ascending, dates newest first).
HDG.Actions:Register{ name = "BLUEPRINT_LIBRARY_SET_SORT", persists = false,
    invalidates = { "session.ui.blueprints.librarySortCol", "session.ui.blueprints.librarySortDir" },
    reduce = function(state, payload)
        local ui = state.session.ui.blueprints
        if ui.librarySortCol == payload.col then
            ui.librarySortDir = (ui.librarySortDir == "desc") and "asc" or "desc"
        else
            ui.librarySortCol = payload.col
            -- The column table owns each column's first direction, so this
            -- reducer and the header widgets can never disagree about it.
            for _, c in ipairs(HDG.Constants.BLUEPRINT_LIBRARY_COLUMNS) do
                if c.col == payload.col then ui.librarySortDir = c.firstDir end
            end
        end
    end }

-- Free-text note per share code, edited in the Library detail pane. An emptied
-- box dispatches CLEAR rather than SET "" (Mech.WireNoteBox), so `notes` only
-- ever holds codes that still carry text.
HDG.Actions:Register{ name = "BLUEPRINT_SET_NOTE", persists = true,
    invalidates = { "account.blueprints.notes" },
    reduce = function(state, payload) state.account.blueprints.notes[payload.shareCode] = payload.text end }

HDG.Actions:Register{ name = "BLUEPRINT_CLEAR_NOTE", persists = true,
    invalidates = { "account.blueprints.notes" },
    reduce = function(state, payload) state.account.blueprints.notes[payload.shareCode] = nil end }

HDG.Actions:Register{ name = "BLUEPRINT_EXPORT_SUCCESS", persists = false,
    invalidates = { "session.blueprints.selectedCode", "account.blueprints.labels" },
    reduce = function(state, payload)
        state.session.blueprints.selectedCode = payload.shareCode
        -- Optimistic label: show the typed name immediately; the catalog name
        -- (which wins display precedence) replaces it when the collection
        -- round-trip returns. Nil-guarded: replayed/legacy events carry no label.
        if payload.label then  -- exception(optional): label only on live exports
            state.account.blueprints.labels[payload.shareCode] = payload.label
        end
    end }
