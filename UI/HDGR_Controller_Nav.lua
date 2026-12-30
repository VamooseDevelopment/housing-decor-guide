-- HDG.NavController
-- ============================================================================
-- Sidebar nav (per ADR-025). treeList bound to nav.tree; click payload dispatches:
--   view -> setView | action -> setView + Dispatch
--   launcher -> Dispatch only | toggleGroup -> NAV_TOGGLE_GROUP (fold a group)

HDG = HDG or {}
HDG.NavController = HDG.NavController or {}

local NavController = HDG.NavController

local function setView(view)
    HDG.Store:Dispatch({
        type    = HDG.Constants.ACTIONS.UI_SET_PERSISTENT,
        payload = { key = "view", value = view },
    })
end

-- Dispatch a node's click payload. Returns nothing; safe to call from OnClick.
local function dispatchClick(click)
    if not click then return end
    local k = click.kind
    if k == "view" then
        setView(click.view)
    elseif k == "action" then
        setView(click.view)
        HDG.Store:Dispatch({ type = HDG.Constants.ACTIONS[click.action], payload = click.payload })
    elseif k == "launcher" then
        HDG.Store:Dispatch({ type = HDG.Constants.ACTIONS[click.action] })
    elseif k == "toggleGroup" then
        HDG.Store:Dispatch({ type = HDG.Constants.ACTIONS.NAV_TOGGLE_GROUP, payload = { view = click.view } })
    end
end

-- Exposed for the controller-wire smoke test.
NavController._dispatchClick = dispatchClick

-- Tooltip for the fold arrow. Reads per-init stamps on its button
-- (stable module-level def + stamps -> safe with idempotent TooltipEngine:Attach).
local function _navFoldTipDef(self_)
    if not self_._hubView then return nil end
    return { title = (self_._navTipCollapsed and "Expand " or "Collapse ")
                     .. (self_._navTipLabel or "group") }
end

-- ===== Cell kind: navNode =====================================================
-- One cell kind for headings and pages. Single FontString (shared via SetText) avoids
-- cross-kind pool recycling that caused the double-text overlay. The textures and their
-- colours are HDG.WindowPaint's (the NavRow role).
local ROW = {
    group = 28, page = 20,                 -- heights
    labelX = 30, labelR = 4, foldR = 20,   -- the label's edges; foldR leaves the arrow its room
    icon = 18, iconX = 6, tile = 21,       -- the tile stands behind the icon on a light theme
    arrow = 10,
    groupDrop = -1,                        -- a heading's line is at its top, so its words sit 1 lower
}

local function _dispatchFold(self_)
    HDG.Store:Dispatch({ type = HDG.Constants.ACTIONS.NAV_TOGGLE_GROUP, payload = { view = self_._hubView } })
end

-- The fold arrow is its own button at the row's right edge. It used to be an unpainted
-- 17px hitbox over the group icon: it worked, but nothing on screen said the groups fold,
-- so nobody found it (Soul, Discord 2026-09-10). The row's own OnClick (icon / label /
-- body) still navigates -- the child button captures only its region.
local function _layoutFoldButton(row)
    local btn = CreateFrame("Button", nil, row)
    btn:SetSize(16, 20)
    btn:SetPoint("RIGHT", row, "RIGHT", -3, ROW.groupDrop)
    btn:RegisterForClicks("LeftButtonUp")
    btn:SetScript("OnClick", _dispatchFold)
    local arrow = btn:CreateTexture(nil, "ARTWORK")
    arrow:SetSize(ROW.arrow, ROW.arrow)
    arrow:SetPoint("CENTER")
    HDG.WindowPaint.SetFoldArrow(arrow)
    HDG.TooltipEngine:Attach(btn, _navFoldTipDef)
    row._fold, row._arrow = btn, arrow
end

local function _layoutNavRow(row)
    HDG.WindowPaint.BuildNavRow(row)
    local icon = row:CreateTexture(nil, "ARTWORK", nil, 2)
    icon:SetSize(ROW.icon, ROW.icon)
    icon:SetPoint("LEFT", row, "LEFT", ROW.iconX, ROW.groupDrop)
    row._icon = icon
    local tile = row:CreateTexture(nil, "ARTWORK", nil, 1)
    HDG.Plate.Rounded(tile)
    tile:SetSize(ROW.tile, ROW.tile)
    tile:SetPoint("CENTER", icon, "CENTER")
    row._tile = tile
    local label = row:CreateFontString(nil, "OVERLAY")
    label:SetJustifyH("LEFT")
    label:SetWordWrap(false)   -- fixed-height rows never reflow
    row._label = label
    _layoutFoldButton(row)
    row:RegisterForClicks("LeftButtonUp")
    row:SetScript("OnEnter", function(self_) HDG.Theme:SetState(self_, { over = true }) end)
    row:SetScript("OnLeave", function(self_) HDG.Theme:SetState(self_, { over = false }) end)
    row._navLaidOut = true
end

local function _paintNavLabel(row, data)
    HDG.UI.applyFontRole(row._label, data.isGroup and "heading" or "body")
    row._label:SetText(data.label)
    local drop = data.isGroup and ROW.groupDrop or 0
    row._label:ClearAllPoints()
    row._label:SetPoint("LEFT",  row, "LEFT",  ROW.labelX, drop)
    row._label:SetPoint("RIGHT", row, "RIGHT", data.groupKey and -ROW.foldR or -ROW.labelR, drop)
end

-- On any group with pages under it; hidden elsewhere so clicks pass to the row.
local function _paintFold(row, data)
    local btn = row._fold
    btn:SetShown(data.groupKey ~= nil)
    btn._hubView, btn._navTipLabel, btn._navTipCollapsed = data.groupKey, data.label, data.isCollapsed
    row._arrow:SetRotation(data.isCollapsed and math.pi / 2 or 0)   -- down while open, to the right while folded
end

local function _paintNavRow(row, data)
    _paintNavLabel(row, data)
    row._icon:SetShown(data.isGroup == true)
    if data.isGroup then
        HDG.UI.WarnIfBadAtlas(data.icon)
        row._icon:SetAtlas(data.icon)
    end
    _paintFold(row, data)
    HDG.Theme:Register(row, "NavRow", {
        group = data.isGroup == true, first = data.isFirst == true, lit = data.active == true,
        over = row:IsMouseOver() == true,   -- a click repaints the row under the mouse, and no OnEnter follows
    })
end

HDG.TreeList:RegisterCellKind("navNode", {
    template = "Button",
    height = function(data) return data.isGroup and ROW.group or ROW.page end,
    initializer = function(row, node)
        local data = node:GetData()
        if not row._navLaidOut then _layoutNavRow(row) end
        _paintNavRow(row, data)
        row:SetScript("OnClick", function() dispatchClick(data.click) end)
    end,
})

-- ===== Reveal the active row =================================================
-- Every nav.tree rebuild discards the scroll offset (TreeList:SetItems ->
-- DiscardScrollPosition), so the row of the page just opened can land below the fold when
-- the sidebar is taller than its room (debug mode's extra row). Scroll it back.
-- nav.tree lights one row, so the first match is the one.
local function _isLit(node) return node:GetData().active end

-- Two-phase: the tree's post-rebuild hook marks the reveal pending, the NavReveal
-- pipeline stage flushes it: SetItems runs in BIND, before LAYOUT gives the sidebar the
-- height the scroll is measured against.
function NavController:RevealActive(rootFrame)
    if not self._revealPending then return end
    self._revealPending = false
    local tree = HDG.UI.W(rootFrame, "navPanel.tree")
    -- AlignNearest = shortest hop, and a no-op when the row is already fully in
    -- view. noInterpolation: the nav is chrome, it shouldn't animate under a
    -- window that just resized. Collapsed hubs carry no children in nav.tree, so
    -- the predicate can never match inside one -- PrepareScrollToElementData
    -- never expands a group behind the Store's back.
    tree._scrollBox:ScrollToElementDataByPredicate(
        _isLit, ScrollBoxConstants.AlignNearest, 0, true)
end

-- Clicks live in cell initializers; active highlight flows via nav.tree's `active` flags.
function NavController:Wire(rootFrame)
    local tree = HDG.UI.W(rootFrame, "navPanel.tree")
    -- Every fill can move the active row (a rebuild discards the scroll offset; an
    -- in-place update moves the highlight), so every fill needs a reveal.
    -- _afterSetItems is TreeList's post-population hook list (the same seam
    -- WireStoreSelectionSync uses).
    tree._afterSetItems = tree._afterSetItems or {}
    tree._afterSetItems[#tree._afterSetItems + 1] = function()
        NavController._revealPending = true
    end
end

function NavController:Refresh(_rootFrame, _ctx) end

HDG.Controllers:Register("nav", NavController)
