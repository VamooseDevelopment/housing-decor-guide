-- HDGR_Controller_DecorTiles.lua
-- ============================================================================
-- A decor as a tile: its picture over its name, a tick once somebody on the account knows its
-- recipe, and by what the screen gives it a quantity and a button that queues one. The
-- Warehouse's two lists of decor and the one in Alts are made of them.
--
-- tile = { itemID, name, isKnown, qty?, queued?, expansion?, isMissing?, isUnknown? }
--   qty         in the corner: how much of the lumber or material it takes
--   queued      with it, the button: how many the craft queue makes, 0 for none
--   isMissing   the name is orange: the character asked about doesn't know the recipe
--   isUnknown   nobody on the account knows it: a click opens Recipe Sources, not Recipes
-- Click and tooltip handlers read the tile stamped on the cell.

HDG = HDG or {}
local CH = HDG.ControllerHelpers
local W  = HDG.CraftWords
local Pictures = HDG.DecorStageController.Pictures

local BUTTON = 20

local function _onClick(cell)
    local tile = cell._ed
    if tile.queued and IsShiftKeyDown() then return HDG.CraftRowActs.Add(tile.itemID, tile.name, 1) end   -- exception(optional): only a tile with the button queues
    if tile.isUnknown then return CH.Mechanics.ShowWhereLearned(tile.itemID) end
    CH.Mechanics.JumpToRecipe(tile.itemID)
end
local function _onAdd(btn)
    local tile = btn:GetParent()._ed
    HDG.CraftRowActs.Add(tile.itemID, tile.name, 1)
end

local OPEN  = { leftText = "locale:TILE_HINT_OPEN" }
local QUEUE = { leftText = "locale:TILE_HINT_OPEN", shiftText = "locale:TILE_HINT_QUEUE" }
local LEARN = { leftText = "locale:TILE_HINT_LEARN" }
-- What HDG.TooltipRecipes.RecipeRow reads off the frame.
local function _tileTip(cell)
    local tile = cell._ed
    cell._itemID, cell._recipeID, cell._name, cell._expansion = tile.itemID, tile.itemID, tile.name, tile.expansion
    cell._clickHints = tile.isUnknown and LEARN or tile.queued and QUEUE or OPEN
    return HDG.TooltipRecipes.RecipeRow(cell)
end
local function _addTip()
    return { title = "locale:TILE_ADD_TITLE", body = "locale:TILE_ADD_BODY", anchor = "ANCHOR_RIGHT" }
end

local function _layoutTile(cell, cfg)
    Pictures.LayoutPiece(cell, cfg)
    cell._check:ClearAllPoints()
    HDG.UI.applyFontRole(cell._countFs, "body")
    HDG.Theme:Register(cell._countFs, "TextStatus")
    cell._countFs:ClearAllPoints()
    cell._addBtn = CreateFrame("Button", nil, cell)
    cell._addBtn:SetHeight(BUTTON)
    HDG.UI:EnsureChipChrome(cell._addBtn)
    cell._addBtn:RegisterForClicks("LeftButtonUp")
    cell._addBtn:SetScript("OnClick", _onAdd)
    HDG.TooltipEngine:Attach(cell._addBtn, _addTip)
    cell:SetScript("OnClick", _onClick)
    HDG.TooltipEngine:Attach(cell, _tileTip)
end

local function _paintAdd(btn, queued)
    btn:SetShown(queued ~= nil)
    if not queued then return end   -- exception(optional): Alts' tiles queue nothing
    btn:SetText(queued > 0 and queued or "+")
    btn:SetWidth(queued > 99 and BUTTON + 10 or BUTTON + 2)
    HDG.Theme:Register(btn, "Button", { variant = "tertiary", active = queued > 0 })
end

-- The grid's tiles change size with how many there are: a pooled cell takes the new one.
local function _paintTile(cell, tile, cfg)
    local high, edge = cfg.cellHeight - Pictures.NAME_HEIGHT, Pictures.Edge(cfg.cellSize)
    cell:SetSize(cfg.cellSize, cfg.cellHeight)
    cell.bg:SetHeight(high)
    HDG.StyleScene.PaintPiece(cell.icon, tile.itemID, cfg.cellSize - 2 * edge, high - 2 * edge)
    cell._check:SetPoint("TOPLEFT", cell.bg, "TOPLEFT", edge, -edge)
    cell._countFs:SetPoint("TOPRIGHT", cell.bg, "TOPRIGHT", -edge, -edge)
    cell._addBtn:SetPoint("BOTTOMRIGHT", cell.bg, "BOTTOMRIGHT", -edge, edge)
    HDG.CardGrid:PaintSelected(cell, false)
    cell._nameFs:SetText(tile.isMissing and W.Low(tile.name) or tile.name)
    cell._check:SetShown(tile.isKnown)
    cell._countFs:SetText(tile.qty or "")   -- exception(optional): Alts' tiles carry none
    _paintAdd(cell._addBtn, tile.queued)
end

HDG.CardGrid:RegisterCellKind("decorTile", {
    template = "Button",
    initFunc = function(cell, tile, cfg)
        if not cell._laidOut then
            _layoutTile(cell, cfg)
            cell._laidOut = true
        end
        cell:Show()
        cell._ed = tile
        _paintTile(cell, tile, cfg)
    end,
    resetFunc = function(_pool, cell) cell._ed = nil end,
})
