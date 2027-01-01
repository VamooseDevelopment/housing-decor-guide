-- HDG.TitleSearchController
-- ============================================================================
-- The title bar's search: the typing, the keys, and where a result opens. One row is lit, and
-- the mouse and the keys share it (session.ui.titleSearch.pick); Enter opens it. The words
-- stay in the box after a result is opened, so the same results are one click away.

HDG = HDG or {}
HDG.TitleSearchController = HDG.TitleSearchController or {}
local Search = HDG.TitleSearchController
local CH   = HDG.ControllerHelpers
local Draw = HDG.TitleSearchRows
local SIZE = HDG.Constants.TITLE_SEARCH
local PICK = "session.ui.titleSearch.pick"

local _box, _panel, _list, _kinds   -- the frames, once wired
local _wait                         -- the pause in the typing, while it runs
local _held                         -- the kind a key or a click went to; the wheel lets go of it
local _mouse = {}                   -- where the cursor last was

local function _read(name) return HDG.Selectors:Call(name, HDG.Store:GetState(), {}) end
local function _dispatch(name, payload) CH.Mechanics.DispatchNamed(name, payload) end

-- ===== The typing ============================================================

local function _setOpen(isOpen)
    if HDG.Store:GetState().session.ui.titleSearch.isOpen ~= isOpen then _dispatch("TITLE_SEARCH_OPEN", { isOpen = isOpen }) end
end
local function _stopWaiting()
    if _wait then _wait:Cancel() end
    _wait = nil
end

-- Looks for what the box says; the same words again only show what they found.
local function _ask()
    _stopWaiting()
    local query = _box:GetText()
    if query == _read("titleSearch.query") then return _setOpen(true) end
    _dispatch("TITLE_SEARCH_ASK", { query = query })
end
local function _onTyped(_, isByPlayer)
    Draw.ShowTyped(_box)
    if not isByPlayer then return end
    _stopWaiting()
    _wait = C_Timer.NewTimer(HDG.Constants.SEARCH_PAUSE, _ask)
end
-- A key pressed inside the pause is about what the box says now.
local function _askNow()
    if _wait then _ask() end
end

local function _empty()
    _box:SetText("")
    Draw.ShowTyped(_box)
    _ask()
end
-- The X: ready for other words.
function Search.Clear()
    _empty()
    _box:SetFocus()
end
local function _leave()
    _stopWaiting()
    _box:ClearFocus()
    _setOpen(false)
end

-- ===== What is lit ===========================================================

local function _hits()
    local out = {}
    for _, ed in ipairs(_read("titleSearch.rows")) do
        if ed.kind == "hit" then out[#out + 1] = ed end
    end
    return out
end
local function _pickedAt(hits)
    local key = _read("titleSearch.picked")
    for i, hit in ipairs(hits) do if hit.key == key then return i end end
    return nil   -- exception(nullable): nothing found
end

-- The kind lit at the side: the one gone to, else the one at the top of the list.
local function _groupInView()
    local scrollBox = _list._scrollBox
    local index = scrollBox:HasDataProvider() and scrollBox:GetDataIndexBegin()
    local ed = index and scrollBox:FindElementData(index)
    return ed and ed.group   -- exception(nullable): an empty list, or the line while the catalog loads
end
local function _lightKind()
    local group = _held or _groupInView()
    if group == Draw.litGroup then return end
    Draw.litGroup = group
    _kinds._scrollBox:ReinitializeFrames()
end

local function _pick(hit)
    _held = hit.group
    _dispatch("TITLE_SEARCH_PICK", { key = hit.key })
    _lightKind()
end
local function _reveal(hit)
    HDG.UI.QueueSelectionReveal(_list._scrollBox, function(ed) return ed.key == hit.key end)
end
local function _move(by)
    _askNow()
    local hits = _hits()
    local at = _pickedAt(hits)
    if not at then return end   -- exception(nullable): nothing found
    local hit = hits[math.max(1, math.min(#hits, at + by))]
    _pick(hit)
    _reveal(hit)
end

-- To a kind's heading, its first result lit.
function Search.Jump(group)
    for _, hit in ipairs(_hits()) do
        if hit.group == group then
            _pick(hit)
            return _list._scrollBox:ScrollToElementDataByPredicate(function(ed) return ed.key == "h:" .. group end, ScrollBoxConstants.AlignBegin, 0, true)
        end
    end
end
local function _nextGroup(by)
    _askNow()
    local hits, groups, at = _hits(), {}, 1
    local lit = hits[_pickedAt(hits)]
    for _, hit in ipairs(hits) do
        if hit.group ~= groups[#groups] then groups[#groups + 1] = hit.group end
        if hit == lit then at = #groups end
    end
    if lit then Search.Jump(groups[(at - 1 + by) % #groups + 1]) end   -- exception(nullable): nothing found
end

-- Rows scroll under a still mouse, and it did not choose them.
local function _hasMoved()
    local x, y = GetCursorPosition()
    local moved = x ~= _mouse.x or y ~= _mouse.y
    _mouse.x, _mouse.y = x, y
    return moved
end
function Search.Hover(key)
    if _hasMoved() and key ~= _read("titleSearch.picked") then _dispatch("TITLE_SEARCH_PICK", { key = key }) end
end

-- ===== Where a result opens ==================================================

local OPEN = {}
local CLICK = {}
function CLICK.section(click)
    CH.Mechanics.SetUIPersistent("view", "config")
    _dispatch("CONFIG_OPEN_SECTION", { section = click.section })
end
-- A launcher shuts a window that is open.
function CLICK.launcher(click)
    if not _read(click.window) then HDG.NavController._dispatchClick(click) end
end
function OPEN.screen(hit)
    local click = CLICK[hit.click.kind] or HDG.NavController._dispatchClick   -- exception(optional): the sidebar's own clicks
    click(hit.click)
end
function OPEN.style(hit)  CH.Mechanics.JumpToStyle(hit.set) end
function OPEN.vendor(hit) CH.Mechanics.JumpToVendor(hit.vendor.npcID, hit.vendor.name, hit.vendor.catalogZone) end
function OPEN.rep(hit)    CH.Mechanics.JumpToReputation(hit.rep.key) end
function OPEN.decor(hit)  CH.Mechanics.JumpToDecor(hit.id) end
function OPEN.quest(hit)  CH.Mechanics.JumpToDecorQuests(HDG.QuestModels.ShowDecor(hit.model)) end
function OPEN.recipe(hit) CH.Mechanics.JumpToRecipe(hit.id) end

function Search.Open(hit)
    _leave()
    OPEN[hit.group](hit)
end
function Search.SeeAll(group)
    for _, kind in ipairs(SIZE.KINDS) do
        if kind.key == group then
            _leave()
            return CH.Mechanics.SearchIn(kind.tab, HDG.Format.Trim(_read("titleSearch.asked")))
        end
    end
end

-- ===== The box ===============================================================

local function _onEnter()
    _askNow()
    local hits = _hits()
    local hit = _read("titleSearch.isShown") and hits[_pickedAt(hits)]
    if hit then Search.Open(hit) end   -- exception(nullable): nothing found
end
local function _onEscape()
    if _box:GetText() ~= "" then _empty() end
    _leave()
end
local MOVES = { UP = -1, DOWN = 1 }
local function _onArrow(_, key)
    if MOVES[key] then _move(MOVES[key]) end   -- exception(optional): Left and Right are the text's own
end
local function _onFocus()
    _box:HighlightText()
    _ask()
end

-- The title bar is another frame, with a controller of its own (HDGR_Controller_TitleSearchBox.lua).
function Search.TakeBox(box)
    _box = box
    _box:SetScript("OnTextChanged", _onTyped)
    _box:SetScript("OnArrowPressed", _onArrow)
    _box:SetScript("OnTabPressed", function() _nextGroup(IsShiftKeyDown() and -1 or 1) end)
    _box:SetScript("OnEnterPressed", _onEnter)
    _box:SetScript("OnEscapePressed", _onEscape)
    _box:HookScript("OnEditFocusGained", _onFocus)
    _box:HookScript("OnEnter", function() HDG.Theme:SetState(_box, { over = true }) end)
    _box:HookScript("OnLeave", function() HDG.Theme:SetState(_box, { over = false }) end)
    _box:HookScript("OnHide", _leave)   -- the main window closed
end

-- The ? shows its card while the mouse is on it.
local function _showHelp(isShown)
    if HDG.Store:GetState().session.ui.titleSearch.isHelpShown ~= isShown then _dispatch("TITLE_SEARCH_HELP", { isShown = isShown }) end
end
function Search.TakeHelp(help)
    help:HookScript("OnEnter", function() _showHelp(true) end)
    help:HookScript("OnLeave", function() _showHelp(false) end)
    help:HookScript("OnHide", function() _showHelp(false) end)   -- the main window closed
end

-- ===== The results ===========================================================

-- Everything outside the search shuts it; the click still does what it does there.
local function _onMouseDown()
    if _list._scrollBar:IsMouseOver() then _held = nil end
    if not (_panel:IsMouseOver() or _box:IsMouseOver()) then _leave() end
end
local function _onShow()
    _held = nil
    _hasMoved()
    _panel:RegisterEvent("GLOBAL_MOUSE_DOWN")
    HDG.Theme:SetState(_box, { isOpen = true })
end
local function _onHide()
    _panel:UnregisterEvent("GLOBAL_MOUSE_DOWN")
    HDG.Theme:SetState(_box, { isOpen = false })
end
-- Other words: back to the top. A key pressed before they were looked for has already moved on
-- in what they found (the list is filled a frame later), and the list follows it.
local function _onRefill()
    local hits = _hits()
    local lit = HDG.Store:GetState().session.ui.titleSearch.pick ~= "" and hits[_pickedAt(hits)]
    _held = lit and lit.group or nil
    if lit then _reveal(lit) end
    _lightKind()
end
local function _onPickChanged(_, invalidation)
    if not HDG.Paths.MatchesAny({ PICK }, invalidation) then return end
    Draw.Mark(_list._scrollBox)
end

local PanelController = {}
function PanelController:Wire(rootFrame)
    _panel = rootFrame.panels.titleSearchPanel
    _list, _kinds = HDG.UI.W(rootFrame, "titleSearchPanel.rows"), HDG.UI.W(rootFrame, "titleSearchPanel.kinds")
    HDG.UI.StandingHeading(_list, Draw.STANDING)
    hooksecurefunc(_list, "SetItems", _onRefill)
    _list._scrollBox:RegisterCallback(ScrollBoxListMixin.Event.OnDataRangeChanged, _lightKind, _list)
    _list._scrollBox:HookScript("OnMouseWheel", function()
        _held = nil
        _lightKind()
    end)
    _panel:SetScript("OnEvent", _onMouseDown)
    _panel:HookScript("OnShow", _onShow)
    _panel:HookScript("OnHide", _onHide)
    HDG.Store:Subscribe(_onPickChanged)
end
function PanelController:Refresh() end   -- its lists are bound
HDG.Controllers:Register("titleSearch", PanelController)
