-- HDG actions: the title bar's search (UI/HDGR_Selectors_TitleSearch.lua).
-- Reducers only; the state they write is built in HDGR_Store.lua.

HDG = HDG or {}

-- What was typed. The results start again at their first row.
HDG.Actions:Register{ name = "TITLE_SEARCH_ASK",
    persists = false, combatUnsafe = false, noisy = true,   -- one per pause in the typing
    invalidates = { "session.ui.titleSearch.query", "session.ui.titleSearch.isOpen", "session.ui.titleSearch.pick" },
    reduce = function(state, payload)
        local ui = state.session.ui.titleSearch
        ui.query, ui.isOpen, ui.pick = payload.query, true, ""
    end }

-- The results drop from the box, or go; what was typed stays either way.
HDG.Actions:Register{ name = "TITLE_SEARCH_OPEN",
    persists = false, combatUnsafe = false,
    invalidates = { "session.ui.titleSearch.isOpen" },
    reduce = function(state, payload) state.session.ui.titleSearch.isOpen = payload.isOpen end }

-- The row Enter opens, by its key.
HDG.Actions:Register{ name = "TITLE_SEARCH_PICK",
    persists = false, combatUnsafe = false, noisy = true,   -- one per row the mouse crosses
    invalidates = { "session.ui.titleSearch.pick" },
    reduce = function(state, payload) state.session.ui.titleSearch.pick = payload.key end }

-- The card of ways to search, while the mouse is on the ?.
HDG.Actions:Register{ name = "TITLE_SEARCH_HELP",
    persists = false, combatUnsafe = false, noisy = true,   -- each time the mouse crosses it
    invalidates = { "session.ui.titleSearch.isHelpShown" },
    reduce = function(state, payload) state.session.ui.titleSearch.isHelpShown = payload.isShown end }
