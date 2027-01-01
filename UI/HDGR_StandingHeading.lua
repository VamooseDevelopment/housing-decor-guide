-- HDG.UI.StandingHeading, HDG.UI.StandOver
-- ============================================================================
-- Scrolled into a group, its heading stands over the top of the list. For any scrollbox
-- whose rows hold their own headings: Recipes' two lists and the title bar's search. StandOver
-- is the part a grid needs, with a bar of its own (Recipes' materials).
--
--   spec.height              the heading's, as its rows have it
--   spec.isHeading(ed)       which rows are headings
--   spec.layout(bar)         as the row kind's own
--   spec.paint(bar, ed)
--   spec.onClick(bar)        optional; bar._ed is the heading it shows

HDG = HDG or {}
HDG.UI = HDG.UI or {}

local LIFT = 20   -- frame levels, over the rows

-- The heading the row at `index` is under; nil on a heading itself and over the first one.
local function _headingOver(scrollBox, index, isHeading)
    if not (index and scrollBox:HasDataProvider()) then return nil end   -- exception(nullable): a closed window's list has no data
    local ed = scrollBox:FindElementData(index)
    if not ed or isHeading(ed) then return nil end   -- exception(nullable): an empty list
    for i = index - 1, 1, -1 do
        ed = scrollBox:FindElementData(i)
        if isHeading(ed) then return ed end
    end
end

-- A heading's own colour is glass in some schemes: what is under it would show through.
function HDG.UI.GroundHeading(bar)
    local ground = bar:CreateTexture(nil, "BACKGROUND", nil, -8)
    ground:SetAllPoints()
    HDG.Theme:Register(ground, "InsetBg")
    HDG.UI:EnsureRowChrome(bar)
end

local function _makeBar(list, scrollBox, spec)
    local bar = CreateFrame("Button", nil, list)
    bar:SetPoint("TOPLEFT", scrollBox, "TOPLEFT")
    bar:SetPoint("TOPRIGHT", scrollBox, "TOPRIGHT")
    bar:SetHeight(spec.height)
    HDG.UI.GroundHeading(bar)
    spec.layout(bar)
    bar._scrollBox = scrollBox
    bar:SetScript("OnClick", spec.onClick)   -- exception(optional): the search's headings only stand there
    return bar
end

-- A row revealed at the very top would be under the bar: it goes one heading lower.
local function _clearOfBar(scrollBox, height, predicate)
    local index = scrollBox:FindElementDataIndexByPredicate(predicate)
    if not index then return end   -- exception(nullable): folded away
    local top = scrollBox:GetExtentUntil(index)
    if top - scrollBox:GetDerivedScrollOffset() < height then scrollBox:ScrollToOffset(math.max(0, top - height), true) end
end

-- `bar` shows the heading of whatever is at the top of the list. Returns what to call after a
-- refill, which can leave the same rows in view.
function HDG.UI.StandOver(scrollBox, bar, isHeading, paint)
    bar:SetFrameLevel(scrollBox:GetFrameLevel() + LIFT)
    bar:Hide()
    local function show(_, index)
        local ed = _headingOver(scrollBox, index, isHeading)
        bar._ed = ed
        bar:SetShown(ed ~= nil)
        if ed then paint(bar, ed) end
    end
    scrollBox:RegisterCallback(ScrollBoxListMixin.Event.OnDataRangeChanged, show, bar)
    return function() show(nil, scrollBox:HasDataProvider() and scrollBox:GetDataIndexBegin()) end
end

function HDG.UI.StandingHeading(list, spec)
    local scrollBox = list._scrollBox
    local refresh = HDG.UI.StandOver(scrollBox, _makeBar(list, scrollBox, spec), spec.isHeading, spec.paint)
    scrollBox._standingHeading = function(predicate) _clearOfBar(scrollBox, spec.height, predicate) end   -- HDG.UI.FlushSelectionReveals calls it
    hooksecurefunc(list, "SetItems", refresh)
end
