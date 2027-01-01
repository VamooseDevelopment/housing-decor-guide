-- LayoutConfig: the card under the title bar search's ? (chromePanel.searchHelp): ways to search.
-- Headings, each over a block of columns; a column is one label with a line to each thing it
-- says, so the columns of a block line up. Shown while the mouse is on the ?.

HDG = HDG or {}
local LC   = HDG.LayoutConfig
local SIZE = HDG.Constants.TITLE_SEARCH_HELP
local EDGE = HDG.Constants.TITLE_SEARCH.EDGE
local Kit  = HDG.StageLayout
local VIEW, PANEL = "titleSearchHelp", "titleSearchHelpPanel"

LC.panels[PANEL] = {
    kind = "panel", skin = "Bare",   -- the window's own skin paints it
    cell = { [VIEW] = "body" },
    visibleInViews = { VIEW },
}
Kit.Section("tsh.body", PANEL, 10, { layout = "vertical", gap = 0, padding = { top = EDGE, right = EDGE, bottom = EDGE, left = EDGE } })

-- ===== Headings and blocks ===================================================

local _order, _height = 0, 2 * EDGE
local function _row(id, height, spec)
    _order, _height = _order + 10, _height + height
    spec.height = height
    Kit.Section(id, "tsh.body", _order, spec)
end
-- A line on the card's own colour: a heading, or the last line.
local function _band(key, text, font, role)
    _row("tsh." .. key, SIZE.HEAD_H, { layout = "horizontal", padding = { top = 0, right = SIZE.SIDE, bottom = 0, left = SIZE.SIDE } })
    Kit.Label(PANEL .. "." .. key, "tsh." .. key, 10, { font = font, role = role, text = "locale:" .. text, width = "fill", height = 15 })
end
local function _block(key, lines)
    local id = "tsh." .. key .. "Block"
    _row(id, lines * SIZE.LINE_H + SIZE.PAD, { layout = "fill" })
    LC.widgets[PANEL .. "." .. key .. "Ground"] = { tooltip = false, kind = "titleSearchHelpBlock", ["in"] = id, order = 1 }
    Kit.Section(id .. "Columns", id, 10, { layout = "horizontal", gap = 0,
                                           padding = { top = SIZE.TOP, right = SIZE.SIDE, bottom = 0, left = SIZE.SIDE } })
    return function(name, order, width, role)
        Kit.Label(PANEL .. "." .. name, id .. "Columns", order, {
            font = "body", role = role, wrap = true, spacing = SIZE.LINE_H - SIZE.LETTER_H, justifyV = "TOP",
            width = width, height = lines * SIZE.LINE_H, binding = { text = "titleSearch." .. name },
        })
    end
end

for _, group in ipairs(SIZE.EXAMPLES) do
    _band(group.key, group.title, "subheading", "TitleSearchTitle")
    local column = _block(group.key, group.to - group.from + 1)
    column("try_" .. group.key, 10, SIZE.TRY_W, "TitleSearchTyped")
    column("finds_" .. group.key, 20, "fill", "Text")
end
for _, group in ipairs(SIZE.WORDS) do
    _band(group.key, group.title, "subheading", "TitleSearchTitle")
    local column = _block(group.key, group.lines)
    for i = 1, group.columns do column(group.key .. "_" .. i, i * 10, "fill", "Text") end
end
_band("typos", "TS_HELP_TYPOS", "body", "Text")

-- ===== The window ============================================================

LC.window.views[VIEW] = {
    controllers = {},
    standalone  = true,
    width       = SIZE.WIDTH,
    height      = "auto",
    padding     = 0,
    columns     = { "fill" },
    rows        = { _height },
    cells       = { body = { col = 1, row = 1, colSpan = 1, rowSpan = 1 } },
}
LC.windows[VIEW] = {
    slots    = { fill = VIEW },
    shown    = "titleSearch.isHelpShown",
    lazy     = "shown",
    parent   = function() return HDG.mainFrame.widgets["chromePanel.searchHelp"] end,
    position = { default = { x = SIZE.SOCKET - SIZE.WIDTH, y = -SIZE.DROP, relPoint = "BOTTOMLEFT" } },
    overlay  = { level = SIZE.LIFT, skin = "TitleSearchHelpCard" },
}
