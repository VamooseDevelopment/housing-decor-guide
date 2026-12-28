-- HDG.ListWalk -- moving along a list that has headings in it
-- ============================================================================
-- The Decor and the Pets lists hold rows and headings (isBand). The arrow keys, Full
-- view's arrows and its strip go from row to row and pass the headings by. Pure.

HDG = HDG or {}
HDG.ListWalk = HDG.ListWalk or {}
local W = HDG.ListWalk

-- The row after (dir 1) or before (dir -1) the shown one, round from either end to the
-- other; the first or the last when none is shown. nil for a list with no rows.
function W.Step(rows, dir, isShown)
    local n, at = #rows, nil
    for i, row in ipairs(rows) do
        if not row.isBand and isShown(row) then at = i end
    end
    at = at or (dir > 0 and 0 or n + 1)
    for _ = 1, n do
        at = (at - 1 + dir) % n + 1
        if not rows[at].isBand then return rows[at] end
    end
end

-- The shown row and its neighbours, `count` of them, as toItem(row, isShown) makes them.
function W.Around(rows, count, isShown, toItem)
    local list, at, out = {}, 1, {}
    for _, row in ipairs(rows) do
        if not row.isBand then
            list[#list + 1] = row
            if isShown(row) then at = #list end
        end
    end
    local from = math.max(1, math.min(at - math.floor(count / 2), #list - count + 1))
    for i = from, math.min(from + count - 1, #list) do
        out[#out + 1] = toItem(list[i], i == at)
    end
    return out
end
