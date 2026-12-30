-- HDG.AltsController
-- ============================================================================
-- Alts' controller: Shown | Hidden, the character list's selection and keys, and the page's
-- buttons. What it draws is HDGR_Controller_AltsRows.lua's (HDG.AltsRowActs) and, the decor,
-- HDGR_Controller_DecorTiles.lua's.

HDG = HDG or {}
HDG.AltsController = HDG.AltsController or {}
local Controller = HDG.AltsController
local Acts = HDG.AltsRowActs

HDG.Log:RegisterTags({ alts_action = { user = true, level = "info", duration = 3 } })

local function _read(name) return HDG.Selectors:Call(name, HDG.Store:GetState(), {}) end
local function _dispatch(name, payload) HDG.ControllerHelpers.Mechanics.DispatchNamed(name, payload) end

-- The page falls back to another character when the picked one is not listed, so it is asked.
local function _isShown(ed) return ed.key == _read("alts.shown").key end

-- Name and key travel as textArg1 and data: UI.Confirm keeps the dialog per id, so a text or a
-- closure from the first call is what every later one would run.
local function _onDelete()
    local c = _read("alts.shown")
    HDG.UI.Confirm({
        id = "HDGR_ALTS_DELETE_CHAR", text = HDG.Locale:Get("ALTS_DELETE_ASK"),
        accept = HDG.Locale:Get("ALTS_DELETE"), cancel = _G.CANCEL,
        textArg1 = c.name, data = { charKey = c.key, label = c.name },
        onAccept = function(_, d)
            _dispatch("CHARACTER_DELETED", { charKey = d.charKey })
            HDG.Log:Info("alts_action", HDG.Locale:Get("ALTS_DELETED"):format(d.label))
        end,
    })
end

function Controller:Wire(rootFrame)
    local onClick = HDG.UI.OnClick
    for _, population in ipairs({ "active", "hidden" }) do
        onClick(rootFrame, "altsSidePanel.tab_" .. population, function() _dispatch("ALTS_SET_CHARS_POPULATION", { population = population }) end)
    end
    local list = HDG.UI.W(rootFrame, "altsSidePanel.list")
    list:WireStoreSelectionSync("session.ui.alts.charKey", _isShown)
    HDG.UI.WireArrowKeys(list, function(dir)
        local next = HDG.ListWalk.Step(_read("alts.rows"), dir, _isShown)
        if next then Acts.Pick(next.key) end   -- exception(nullable): nobody is listed
    end)
    onClick(rootFrame, "altsPagePanel.hideBtn", function() _dispatch("CHARACTER_HIDDEN_TOGGLE", { charKey = _read("alts.shown").key }) end)
    onClick(rootFrame, "altsPagePanel.deleteBtn", _onDelete)
    onClick(rootFrame, "altsPagePanel.learnBtn", function()
        local cell = _read("alts.cell")
        HDG.ControllerHelpers.Mechanics.ShowToLearn(cell.profession, cell.expansion, _read("alts.missing"))
    end)
end

function Controller:Refresh(_rootFrame, _ctx) end   -- every part of the screen is bound

HDG.Controllers:Register("alts", Controller)
