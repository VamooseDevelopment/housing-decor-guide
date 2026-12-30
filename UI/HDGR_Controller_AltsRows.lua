-- HDG.AltsRowActs
-- ============================================================================
-- What Alts draws: the characters' rows and the grid of professions by expansion. The decor
-- under it are HDGR_Controller_DecorTiles.lua's, the buttons HDGR_Controller_Alts.lua's.
-- Click and tooltip handlers are module-level and read what the paint stamped on the frame.

HDG = HDG or {}
HDG.AltsRowActs = HDG.AltsRowActs or {}
local Acts = HDG.AltsRowActs
local C = HDG.Constants
local P = C.ALTS_STAGE
local W = HDG.CraftWords

local WHITE = "Interface\\Buttons\\WHITE8X8"
local FIND_LUMBER = 1256697   -- the spell

local function _text(key) return HDG.Locale:Get(key) end
local function _dispatch(name, payload) HDG.ControllerHelpers.Mechanics.DispatchNamed(name, payload) end

function Acts.Pick(charKey) _dispatch("ALTS_SELECT", { charKey = charKey }) end

-- ===== A character ============================================================

local function _layoutChar(row)
    row._countFs = HDG.UI.RowText(row, "small", "Text", "RIGHT")
    row._countFs:SetPoint("RIGHT", -9, 0)
    row._nameFs = HDG.UI.RowText(row, "body", "Text", "LEFT")
    row._nameFs:SetPoint("TOPLEFT", 9, -6)
    row._nameFs:SetPoint("RIGHT", row._countFs, "LEFT", -6, 0)
    row._nameFs:SetWordWrap(false)
    row._noteFs = HDG.UI.RowText(row, "body", "Text", "LEFT")
    row._noteFs:SetPoint("BOTTOMLEFT", 9, 6)
    row._icons = {}
end

local function _icon(row, i)
    if not row._icons[i] then
        row._icons[i] = row:CreateTexture(nil, "ARTWORK", nil, 2)
        row._icons[i]:SetSize(P.PROF_ICON, P.PROF_ICON)
        row._icons[i]:SetPoint("BOTTOMLEFT", 9 + (i - 1) * (P.PROF_ICON + 4), 6)
    end
    row._icons[i]:Show()
    return row._icons[i]
end
-- Their professions, and Find Lumber last.
local function _paintIcons(row, c)
    local n = 0
    for _, profession in ipairs(c.professions) do
        if profession.atlas and c.key ~= "" then
            n = n + 1
            _icon(row, n):SetAtlas(profession.atlas)
        end
    end
    if c.knowsFindLumber then
        n = n + 1
        local icon = _icon(row, n)
        icon:SetTexture(C_Spell.GetSpellTexture(FIND_LUMBER))
        icon:SetTexCoord(0, 1, 0, 1)   -- a reused one keeps the last profession's part of its sheet
    end
    for i = n + 1, #row._icons do row._icons[i]:Hide() end
end
local function _paintChar(row, ed)
    local c = ed.c
    local isAll = c.key == ""
    row._nameFs:SetText(isAll and _text("ALTS_EVERYONE")
        or HDG.Theme:ClassName(c.name, c.classFile) .. (c.isMe and " " .. _text("ALTS_YOU") or "") .. "  " .. c.realm)
    row._noteFs:SetText(isAll and _text("ALTS_EVERYONE_NOTE") or not c.hasProfessions and not c.knowsFindLumber and _text("ALTS_NO_PROFESSIONS") or "")
    row._countFs:SetText(W.Many("ALTS_RECIPES", c.count))
    _paintIcons(row, c)
end

local function _onChar(row) Acts.Pick(row._ed.key) end
-- What its icons are.
local function _charTip(row)
    local c, lines = row._ed.c, {}
    if c.key == "" then return nil end   -- exception(nullable): All characters says it all on the row
    for _, profession in ipairs(c.professions) do lines[#lines + 1] = { text = profession.name } end
    if c.knowsFindLumber then lines[#lines + 1] = { text = W.CHECK .. " " .. W.Ok(_text("ALTS_FIND_LUMBER")) } end
    return { title = HDG.Theme:ClassName(c.name, c.classFile), extraLines = lines, anchor = "ANCHOR_RIGHT" }
end

HDG.Rows:Register("altsCharRow", {
    font    = "body",
    height  = P.CHARACTER,
    factory = HDG.UI.MakeRowFactory({
        layout     = _layoutChar,
        paint      = _paintChar,
        laidOutTag = "_altsCharLaidOut",
        selectable = true,
        clicks     = "LeftButtonUp",
        wire       = function(row, ed)
            row._ed = ed
            row:SetScript("OnClick", _onChar)
            HDG.TooltipEngine:Attach(row, _charTip)
        end,
        reset      = function(row) row._ed = nil end,
    }),
    key     = function(ed) return "char:" .. ed.key end,
})

-- ===== The grid ===============================================================

local function _tone(host, layer, token, sublevel)
    local tex = host:CreateTexture(nil, layer, nil, sublevel)
    tex:SetTexture(WHITE)
    HDG.UI.ToneTexture(tex, token)
    return tex
end

-- Everyone's in this profession and expansion, whoever's page it is: { c, cell }.
local function _whoHas(profession, index)
    local out = {}
    local shown = HDG.Selectors:Call("alts.shown", HDG.Store:GetState(), {})
    local roster = HDG.Selectors:Call("alts.roster", HDG.Store:GetState(), {})
    local function add(c)
        for _, p in ipairs(c.professions) do
            if p.name == profession and p.cells[index] then out[#out + 1] = { c = c, cell = p.cells[index] } end
        end
    end
    for _, c in ipairs(roster.active) do add(c) end
    if shown.isHidden then add(shown) end
    return out
end
local function _cellTip(btn)
    local index, lines = btn._index, {}
    for _, who in ipairs(_whoHas(btn:GetParent()._row.name, index)) do
        local cell, name = who.cell, HDG.Theme:ClassName(who.c.name, who.c.classFile)
        if cell.total > 0 then name = ("%s  %d/%d"):format(name, cell.known, cell.total) end
        lines[#lines + 1] = { text = name, right = ("%d/%d"):format(cell.current, cell.max) }
    end
    if #lines == 0 then return nil end   -- exception(nullable): nobody has the skill
    return { title = btn:GetParent()._row.name .. ", " .. C.EXPANSION_DATA[index].display, extraLines = lines, anchor = "ANCHOR_RIGHT" }
end
local function _onCell(btn)
    local cell = C.EXPANSION_DATA[btn._index]   -- exception(nullable): the profession's name is all its expansions
    _dispatch("ALTS_SELECT_CELL", { profession = btn:GetParent()._row.name, expansion = cell and cell.display })
end

-- The gold line round the picked cell.
local function _makeFrame(btn)
    local out = {}
    for i, side in ipairs({ { "TOPLEFT", "TOPRIGHT" }, { "BOTTOMLEFT", "BOTTOMRIGHT" }, { "TOPLEFT", "BOTTOMLEFT" }, { "TOPRIGHT", "BOTTOMRIGHT" } }) do
        out[i] = _tone(btn, "OVERLAY", "semantic.accent")
        out[i]:SetPoint(side[1])
        out[i]:SetPoint(side[2])
        if i <= 2 then out[i]:SetHeight(2) else out[i]:SetWidth(2) end
    end
    return out
end
local function _makeCell(row, index)
    local btn = CreateFrame("Button", nil, row)
    btn._index = index
    btn._fillTex = btn:CreateTexture(nil, "BACKGROUND")
    btn._fillTex:SetAllPoints()
    HDG.UI.RoundedFill(btn._fillTex)
    btn._fillTex._hdgrWash = P.WASH
    btn._hoverTex = _tone(btn, "HIGHLIGHT", "surface.hover")
    btn._hoverTex:SetAllPoints()
    btn._frame = _makeFrame(btn)
    btn._knownFs = HDG.UI.RowText(btn, "small", "Text", "CENTER")
    btn._skillFs = HDG.UI.RowText(btn, "caption", "Text", "CENTER")
    btn:RegisterForClicks("LeftButtonUp")
    btn:SetScript("OnClick", _onCell)
    HDG.TooltipEngine:Attach(btn, _cellTip)
    return btn
end
local function _makeName(row)
    local btn = CreateFrame("Button", nil, row)
    btn:SetPoint("TOPLEFT")
    btn:SetPoint("BOTTOMLEFT")
    btn:SetWidth(P.NAME)
    btn._hoverTex = _tone(btn, "HIGHLIGHT", "surface.hover")
    btn._hoverTex:SetAllPoints()
    btn._iconTex = btn:CreateTexture(nil, "ARTWORK")
    btn._iconTex:SetSize(P.GRID_ICON, P.GRID_ICON)
    btn._iconTex:SetPoint("LEFT", 6, 0)
    btn._nameFs = HDG.UI.RowText(btn, "small", "Text", "LEFT")
    btn._nameFs:SetPoint("LEFT", 6 + P.GRID_ICON + 6, 0)
    btn._nameFs:SetPoint("RIGHT", -2, 0)
    btn._nameFs:SetWordWrap(false)
    btn:RegisterForClicks("LeftButtonUp")
    btn:SetScript("OnClick", _onCell)
    return btn
end
local function _makeRow(grid)
    local row = CreateFrame("Frame", nil, grid)
    row._stripeTex = _tone(row, "BACKGROUND", "surface.panel_soft")   -- as the lists' rows
    row._stripeTex:SetAllPoints()
    row._ruleTex = _tone(row, "ARTWORK", "border.default")
    row._ruleTex:SetPoint("TOPLEFT")
    row._ruleTex:SetPoint("TOPRIGHT")
    row._ruleTex:SetHeight(2)
    row._nameBtn = _makeName(row)
    row._cells = {}
    for i in ipairs(C.EXPANSION_DATA) do row._cells[i] = _makeCell(row, i) end
    return row
end

-- How many are known over the skill, or the skill alone where there is no decor to learn.
local function _paintCell(btn, cell)
    local hasDecor = cell ~= nil and cell.total > 0
    btn._fillTex:SetShown(hasDecor)
    btn._skillFs:SetShown(hasDecor)
    btn._knownFs:ClearAllPoints()
    btn._knownFs:SetPoint("CENTER", 0, hasDecor and P.LINES / 2 or 0)
    if not hasDecor then return btn._knownFs:SetText(cell and cell.current or "-") end   -- exception(nullable): nobody has the skill
    HDG.UI.ToneTexture(btn._fillTex, P.TONES[cell.state])
    btn._knownFs:SetText(cell.known .. "/" .. cell.total)
    btn._skillFs:SetText(cell.current)
    btn._skillFs:ClearAllPoints()
    btn._skillFs:SetPoint("CENTER", 0, -P.LINES / 2)
end
local function _paintRow(row, ed, i, high)
    row._row = ed
    row._stripeTex:SetShown(i % 2 == 0)
    row._ruleTex:SetShown(ed.hasRule)
    row._nameBtn._nameFs:SetText(ed.name)
    row._nameBtn._iconTex:SetShown(ed.atlas ~= nil)
    if ed.atlas then row._nameBtn._iconTex:SetAtlas(ed.atlas) end   -- exception(nullable): a record from before professions carried their id
    for index, btn in ipairs(row._cells) do
        btn:SetPoint("TOPLEFT", P.NAME + (index - 1) * P.CELL + 1, -2)
        btn:SetSize(P.CELL - 2, high - 4)
        _paintCell(btn, ed.cells[index])
    end
end

local function _pushGrid(grid, values)
    local data = values.grid
    if data then   -- exception(optional): a push of the picked cell alone
        local high = data.isTall and P.ROW_TALL or P.ROW
        for i, ed in ipairs(data.rows) do
            local row = grid._rows[i] or _makeRow(grid)
            grid._rows[i] = row
            row:SetPoint("TOPLEFT", 0, -P.HEAD - (i - 1) * high)
            row:SetSize(P.NAME + #C.EXPANSION_DATA * P.CELL, high)
            _paintRow(row, ed, i, high)
            row:Show()
        end
        for i = #data.rows + 1, #grid._rows do grid._rows[i]:Hide(); grid._rows[i]._row = nil end
        grid._intrinsicHeight = P.HEAD + #data.rows * high
    end
    Acts.MarkCell(grid, values.cell)
end
function Acts.MarkCell(grid, cell)
    if cell == nil then return end   -- exception(optional): a push of the rows alone
    for _, row in ipairs(grid._rows) do
        local isRow = cell and row._row ~= nil and row._row.name == cell.profession
        for index, btn in ipairs(row._cells) do
            local isOn = isRow and C.EXPANSION_DATA[index].display == cell.expansion
            for _, line in ipairs(btn._frame) do line:SetShown(isOn) end
        end
        HDG.Theme:Register(row._nameBtn._nameFs, isRow and not cell.expansion and "TextStatus" or "Text")
    end
end

local function _expansionTip(frame) return { title = C.EXPANSION_DATA[frame._index].display, anchor = "ANCHOR_TOP" } end
local function _buildHead(grid)
    local ground = grid:CreateTexture(nil, "BACKGROUND")
    ground:SetPoint("TOPLEFT")
    ground:SetPoint("TOPRIGHT")
    ground:SetHeight(P.HEAD - 1)
    HDG.Theme:Register(ground, "SectionBgTint", { token = "surface.panel_header" })
    local title = HDG.UI.RowText(grid, "small", "TextHeading", "LEFT")
    title:SetPoint("LEFT", grid, "TOPLEFT", 9, -P.HEAD / 2)
    title:SetText(_text("REC_HEAD_PROF"))
    for i, expansion in ipairs(C.EXPANSION_DATA) do
        local head = CreateFrame("Frame", nil, grid)
        head:SetSize(P.CELL, P.HEAD)
        head:SetPoint("TOPLEFT", P.NAME + (i - 1) * P.CELL, 0)
        head._index = i
        local fs = HDG.UI.RowText(head, "small", "Text", "CENTER")
        fs:SetPoint("CENTER")
        fs:SetText(HDG.Theme:ExpansionCode(expansion.display) .. expansion.short .. "|r")
        HDG.TooltipEngine:Attach(head, _expansionTip)
    end
end

-- The grid, bound: binding = { grid, cell } (alts.grid, alts.cell). As high as its rows.
HDG.WidgetTypes:Register("altsGrid", {
    build = function(parent)
        local grid = CreateFrame("Frame", nil, parent)
        grid._rows = {}
        _buildHead(grid)
        return grid
    end,
    dispatch = { fields = { "grid", "cell" }, push = _pushGrid },
    skin = "Bare",
    requiresFont = function() return false end,
    specFields = {},
})
