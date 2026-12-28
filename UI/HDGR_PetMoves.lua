-- HDGR_PetMoves.lua
-- ============================================================================
-- petMoves: a bar divided by how much of its time a pet spends on each idle move (the
-- Pets box, "On its own it will"). A click plays that move on the stage, and an accent line
-- runs along the button for as long as it lasts.
--   binding = "<selector>" -> { { animID, variation, pct, seconds, label }, ... }
-- An empty list reads "The game file does not say."

HDG = HDG or {}
HDG.PetMoves = HDG.PetMoves or {}
local M = HDG.PetMoves

local GAP, MIN_SHARE = 2, 4       -- a move under 4% still gets a button to click
local LABEL_SHARE, FEW = 14, 3    -- a narrow button has no room for its words, unless there are few

-- ===== The line that runs while something plays ==============================
-- OnUpdate only runs WHILE playing.

local function _tick(btn)
    local share = (GetTime() - btn._playStart) / btn._playSeconds
    if share >= 1 then return M.StopLine(btn) end
    btn._playLine:SetWidth(math.max(1, (btn:GetWidth() - 8) * share))
end

local function _line(btn)
    if btn._playLine then return btn._playLine end
    local line = btn:CreateTexture(nil, "OVERLAY")
    line:SetHeight(2)
    line:SetPoint("BOTTOMLEFT", 4, 2)
    line:SetColorTexture(1, 1, 1, 1)
    HDG.UI.ToneTexture(line, "semantic.accent")
    btn._playLine = line
    return line
end

function M.StartLine(btn, seconds)
    local line = _line(btn)
    line:SetWidth(1)
    line:Show()
    btn._playStart, btn._playSeconds = GetTime(), seconds
    btn:SetScript("OnUpdate", _tick)
end
function M.StopLine(btn)
    if btn._playLine then btn._playLine:Hide() end   -- exception(nullable): made when it first plays
    btn:SetScript("OnUpdate", nil)
end

-- ===== The bar ================================================================

local function _onClick(btn)
    local move = btn._move
    HDG.UI:PetStage():PlayPhase(move.animID, move.variation)
    for _, other in ipairs(btn:GetParent()._buttons) do M.StopLine(other) end
    M.StartLine(btn, move.seconds)
end

local function _shareText(pct)
    return pct < 1 and "<1%" or pct .. "%"
end

local function _button(widget, i)
    local btn = widget._buttons[i]
    if btn then return btn end
    btn = HDG.UI.RowButton(widget, "", 10, 10)
    btn:RegisterForClicks("LeftButtonUp")
    btn:SetScript("OnClick", _onClick)
    HDG.TooltipEngine:Attach(btn, HDG.TooltipRecipes.PetMove)
    widget._buttons[i] = btn
    return btn
end

local function _share(move) return math.max(move.pct, MIN_SHARE) end

local function _layoutMoves(widget)
    local moves, w = widget._moves, widget:GetWidth()
    if #moves == 0 or w <= 0 then return end   -- exception(boundary): before the first layout; OnSizeChanged lays it out again
    local total, x = 0, 0
    for _, move in ipairs(moves) do total = total + _share(move) end
    local room = w - GAP * (#moves - 1)
    for i, move in ipairs(moves) do
        local btn, width = widget._buttons[i], room * _share(move) / total
        btn:SetPoint("TOPLEFT", widget, "TOPLEFT", x, 0)
        btn:SetSize(width, widget:GetHeight())
        x = x + width + GAP
    end
end

local function _paintMoves(widget, values)
    local moves = values.items
    if moves == widget._moves then return end   -- a repaint keeps the line of the move that is playing
    widget._moves = moves
    widget._emptyFs:SetShown(#moves == 0)
    for i, move in ipairs(moves) do
        local btn = _button(widget, i)
        M.StopLine(btn)
        btn._move = move
        btn.shareText = _shareText(move.pct)
        local hasWords = move.pct >= LABEL_SHARE or #moves < FEW
        btn:SetText(hasWords and move.label .. "  " .. btn.shareText or "")
        btn:GetFontString():SetWordWrap(false)
        btn:Show()
    end
    for i = #moves + 1, #widget._buttons do
        M.StopLine(widget._buttons[i])
        widget._buttons[i]:Hide()
    end
    _layoutMoves(widget)
end

local function _build(parent)
    local widget = CreateFrame("Frame", nil, parent)
    widget._buttons, widget._moves = {}, {}
    widget._emptyFs = HDG.UI.RowText(widget, "body", "Text", "LEFT")
    widget._emptyFs:SetPoint("LEFT")
    widget._emptyFs:SetText(HDG.Locale:Get("PETS_MOVES_UNKNOWN"))
    widget:SetScript("OnSizeChanged", _layoutMoves)
    return widget
end

HDG.WidgetTypes:Register("petMoves", {
    build        = function(parent) return _build(parent) end,
    dispatch     = { fields = { "items" }, push = _paintMoves },
    input        = { events = { OnSizeChanged = true } },
    destroy      = HDG.UI.DestroyWidget,
    requiresFont = function() return false end,
    specFields   = {},
})
