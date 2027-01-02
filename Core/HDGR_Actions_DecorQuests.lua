-- HDG actions: Decor Quests and the Quest Tracker.
-- Reducers only; the state they write is built in HDGR_Store.lua.

HDG = HDG or {}

local _toggleBool = HDG.StoreShared.ToggleBool
local _toggleSetMember = HDG.StoreShared.ToggleSetMember
local QF = HDG.QuestFilters

HDG.Actions:Register{ name = "DQ_TOGGLE_FILTER",
    persists = false, combatUnsafe = false,
    invalidates = { "session.ui.decorQuests.ticks" },
    reduce = function(state, payload) QF.Toggle(state.session.ui.decorQuests.ticks, payload.tick) end }

HDG.Actions:Register{ name = "DQ_TOGGLE_TODO",
    persists = false, combatUnsafe = false,
    invalidates = { "session.ui.decorQuests.todo" },
    reduce = function(state) _toggleBool(state.session.ui.decorQuests, "todo") end }

HDG.Actions:Register{ name = "DQ_TOGGLE_CURRENT_ZONE",
    persists = false, combatUnsafe = false,
    invalidates = { "session.ui.decorQuests.inCurrentZone" },
    reduce = function(state) _toggleBool(state.session.ui.decorQuests, "inCurrentZone") end }

local function _clearFilters(dq)
    dq.ticks, dq.searchQuery = {}, ""
    dq.todo, dq.inCurrentZone = false, false
end

HDG.Actions:Register{ name = "DQ_CLEAR_FILTERS",
    persists = false, combatUnsafe = false,
    invalidates = { "session.ui.decorQuests.ticks", "session.ui.decorQuests.searchQuery",
                    "session.ui.decorQuests.todo", "session.ui.decorQuests.inCurrentZone" },
    reduce = function(state, payload)
        local dq = state.session.ui.decorQuests
        if payload.menu then return QF.ClearGroup(dq.ticks, payload.menu) end
        _clearFilters(dq)
    end }

local DQ_PICK_PATHS = {
    "session.ui.decorQuests.viewMode", "session.ui.decorQuests.selectedDecorID", "session.ui.decorQuests.selectedChain",
    "session.ui.decorQuests.pickedDecorID", "session.ui.decorQuests.openFolds", "session.ui.decorQuests.openChapter",
}
local DQ_PICK_UNFOLD_PATHS = { "session.ui.decorQuests.collapsed", unpack(DQ_PICK_PATHS) }

-- One decor, or one chain with a decor of its own (nil = its first not collected). What was
-- open in the quests box is shut: it was the last one's.
local function _select(dq, payload)
    dq.viewMode, dq.openFolds, dq.openChapter = payload.viewMode, {}, payload.chapter
    if payload.viewMode == "decor" then
        dq.selectedDecorID = payload.decorID
    else
        dq.selectedChain, dq.pickedDecorID = payload.chain, payload.decorID
    end
end

HDG.Actions:Register{ name = "DQ_SELECT",
    persists = false, combatUnsafe = false,
    -- The folds only when it opens one: both lists read them, and a click on a row must
    -- leave its list (and its scroll) alone.
    invalidates = function(action)
        return action.payload.unfold and DQ_PICK_UNFOLD_PATHS or DQ_PICK_PATHS
    end,
    reduce = function(state, payload)
        local dq = state.session.ui.decorQuests
        for _, key in ipairs(payload.unfold or {}) do dq.collapsed[key] = nil end   -- exception(optional): only a jump unfolds
        _select(dq, payload)
    end }

-- By Zone: a zone; and a quest or a decor in it. That one names the zone too: until one is
-- clicked the page shows the player's own, and it must not turn to another under them.
local DQ_ZONE_PATHS = { "session.ui.decorQuests.pickedZone", "session.ui.decorQuests.zoneQuest", "session.ui.decorQuests.zoneDecorID" }
local function _pickInZone(state, payload)
    local dq = state.session.ui.decorQuests
    dq.pickedZone, dq.zoneQuest, dq.zoneDecorID = payload.mapID, payload.quest, payload.decorID
end
HDG.Actions:Register{ name = "DQ_PICK_ZONE",
    persists = false, combatUnsafe = false,
    invalidates = DQ_ZONE_PATHS, reduce = _pickInZone }
HDG.Actions:Register{ name = "DQ_PICK_IN_ZONE",
    persists = false, combatUnsafe = false, retainsScroll = true,   -- a quest is clicked mid-list
    invalidates = DQ_ZONE_PATHS, reduce = _pickInZone }

-- Where the player stands, as of a click or a change of zone (HDG.ZoneObserver:Stand).
HDG.Actions:Register{ name = "DQ_STAND",
    persists = false, combatUnsafe = false, retainsScroll = true,
    invalidates = { "session.ui.decorQuests.stand" },
    reduce = function(state, payload) state.session.ui.decorQuests.stand = payload.at end }

HDG.Actions:Register{ name = "DQ_TOGGLE_PICK",
    persists = true, combatUnsafe = false,
    invalidates = { "account.ui.decorQuests.pickFolded" },
    reduce = function(state) _toggleBool(state.account.ui.decorQuests, "pickFolded") end }

HDG.Actions:Register{ name = "DQ_TOGGLE_GROUP",
    persists = false, combatUnsafe = false, retainsScroll = true,   -- a fold is clicked mid-list
    invalidates = { "session.ui.decorQuests.collapsed" },
    reduce = function(state, payload)
        _toggleSetMember(state.session.ui.decorQuests.collapsed, payload.key)
    end }

-- A ladder's folded run of steps, opened. Folds open only: the mockup has no re-fold.
HDG.Actions:Register{ name = "DQ_OPEN_FOLD",
    persists = false, combatUnsafe = false,
    invalidates = { "session.ui.decorQuests.openFolds" },
    reduce = function(state, payload)
        state.session.ui.decorQuests.openFolds[payload.key] = true
    end }

-- A campaign's chapter, opened to its quests (one at a time) or shut again.
HDG.Actions:Register{ name = "DQ_TOGGLE_CHAPTER",
    persists = false, combatUnsafe = false, retainsScroll = true,   -- a chapter is clicked mid-list
    invalidates = { "session.ui.decorQuests.openChapter" },
    reduce = function(state, payload)
        local dq = state.session.ui.decorQuests
        if dq.openChapter == payload.lineID then dq.openChapter = nil else dq.openChapter = payload.lineID end
    end }

-- The step the player picked to head for (any step, done ones too: ruling 10-26) on a
-- ladder: a decor's ("d:<decorID>") or a campaign chapter's ("k:<lineID>"), as the quest
-- picked -- never its place, which slides when a lead-in drops out (review B1). A pick on
-- what the tracker follows (payload.tracked) is saved with it, so the tracker and the
-- ladder agree and a /reload keeps it; any other pick lasts the session. quest nil goes
-- back to the step after the last done one (a turn-in of the tracker's last step).
HDG.Actions:Register{ name = "DQ_PICK_STEP",
    persists = true, combatUnsafe = false, retainsScroll = true,   -- a step is clicked mid-ladder
    invalidates = function(action)
        if action.payload.tracked then return { "account.decorQuests.tracked" } end
        return { "session.ui.decorQuests.picks" }
    end,
    reduce = function(state, payload)
        if payload.tracked then
            state.account.decorQuests.tracked[state.session.identity.charKey].picks[payload.key] = payload.quest
        else
            state.session.ui.decorQuests.picks[payload.key] = payload.quest
        end
    end }

-- Track on a decor, a chapter or a campaign: the tracker follows it, from quest (the step
-- its ladder heads for; the first on a done one, which is followed again from the start;
-- nil for a campaign), and pops up. rows = the decor it saves (the tracker builds from
-- these, not the catalog). Tracking stops through DQ_TRACK_STOP, from the tab too.
HDG.Actions:Register{ name = "DQ_TRACK",
    persists = true, combatUnsafe = false, retainsScroll = true,   -- Track sits mid-detail
    invalidates = { "account.decorQuests.tracked", "account.ui.decorQuestTracker.shown",
                    "session.ui.decorQuests.picks" },
    reduce = function(state, payload)
        local charKey = state.session.identity.charKey
        state.account.decorQuests.tracked[charKey] = { key = payload.key, rows = payload.rows,
            picks = payload.quest and { [payload.key] = payload.quest } or {} }   -- exception(optional): a campaign starts on no step
        state.account.ui.decorQuestTracker.shown[charKey] = true
        -- The ladder's session pick moved into the tracker (payload.step): left behind, it
        -- would come back once tracking stops.
        local picks = state.session.ui.decorQuests.picks
        if picks[payload.key] ~= nil then picks[payload.key] = nil end   -- an absent key stays absent (Lua 5.1)
    end }

-- Stop tracking, the tracker's or the tab's Tracking: nothing tracked, and the tracker
-- closes (owner 10-28; from the tab too, R1 10-29).
HDG.Actions:Register{ name = "DQ_TRACK_STOP",
    persists = true, combatUnsafe = false, retainsScroll = true,
    invalidates = { "account.decorQuests.tracked", "account.ui.decorQuestTracker.shown" },
    reduce = function(state)
        local charKey = state.session.identity.charKey
        state.account.decorQuests.tracked[charKey] = nil
        state.account.ui.decorQuestTracker.shown[charKey] = false
    end }

-- Tools > Quest Tracker and the tracker's close, on this character: payload.visible sets
-- it, no payload flips it.
HDG.Actions:Register{ name = "DQ_TRACKER_TOGGLE",
    persists = true, combatUnsafe = false,
    invalidates = { "account.ui.decorQuestTracker.shown" },
    reduce = function(state, payload)
        local shown, charKey = state.account.ui.decorQuestTracker.shown, state.session.identity.charKey
        if payload and payload.visible ~= nil then   -- exception(optional): the launcher sends no payload
            shown[charKey] = payload.visible
        else
            shown[charKey] = not shown[charKey]
        end
    end }

-- The arrow toggles; payload.expanded sets it (picking Compact folds the tracker, review L6).
HDG.Actions:Register{ name = "DQ_TRACKER_EXPAND",
    persists = true, combatUnsafe = false,
    invalidates = { "account.ui.decorQuestTracker.expanded" },
    reduce = function(state, payload)
        if payload and payload.expanded ~= nil then   -- exception(optional): the arrow sends no payload
            state.account.ui.decorQuestTracker.expanded = payload.expanded
        else
            _toggleBool(state.account.ui.decorQuestTracker, "expanded")
        end
    end }

HDG.Actions:Register{ name = "DQ_TRACKER_POSITION_SET",
    persists = true, combatUnsafe = false,
    invalidates = { "account.ui.decorQuestTracker.pos" },
    reduce = function(state, payload)
        state.account.ui.decorQuestTracker.pos = { x = payload.x, y = payload.y }
    end }

-- The tracker's Open in HDG, and Decor's Quest steps button: the tab on what it follows,
-- every filter cleared so the row is listed (Mech.JumpToVendor's lesson), its groups unfolded
-- and, for a chapter, its quests open. The window and the tab are the caller's
-- (Mech.JumpToDecorQuests).
HDG.Actions:Register{ name = "DQ_SHOW",
    persists = false, combatUnsafe = false,
    -- The picked rows by name too: a list scrolls to one on its exact path (review B4).
    invalidates = { "session.ui.decorQuests", "session.ui.decorQuests.selectedDecorID", "session.ui.decorQuests.selectedChain" },
    reduce = function(state, payload)
        local dq = state.session.ui.decorQuests
        _clearFilters(dq)
        for _, key in ipairs(payload.unfold) do dq.collapsed[key] = nil end
        _select(dq, payload)
    end }

-- What a character has done of each decor, read when Decor Quests opens on it
-- (DecorQuestWatcher): the other characters' alts block shows it.
HDG.Actions:Register{ name = "DQ_ALT_SCANNED",
    persists = true, combatUnsafe = false,
    invalidates = { "account.decorQuests.alts" },
    reduce = function(state, payload)
        state.account.decorQuests.alts[payload.charKey] = { name = payload.name, classFile = payload.classFile,
                                                             at = payload.at, progress = payload.progress }
    end }

HDG.Actions:Register{ name = "QUEST_COMPLETION_RECORDED",
    persists = true, combatUnsafe = false,
            invalidates = { "account.questCompletions" },
    reduce = function(state, payload)
        -- Merge the scanned completions into the account-wide set. First char to
        -- record a quest wins (stable attribution) -- don't overwrite. payload
        -- entries are { [questID] = { name, class } }.
        local store = state.account.questCompletions
        for questID, rec in pairs(payload.completions or {}) do
            if not store[questID] then store[questID] = rec end
        end
    end }
