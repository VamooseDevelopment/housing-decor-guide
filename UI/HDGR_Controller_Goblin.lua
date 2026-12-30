-- HDG.GoblinController
-- ============================================================================
-- Goblin's controller: the filters, where the prices come from, the scan, the export, the
-- table's selection and keys, the opened box's buttons. What the table and the box look like is
-- HDGR_Controller_GoblinRows.lua's (HDG.GoblinRowActs). The view is Mogul's, whose other half
-- is HDGR_Controller_Optimizer.lua's.

HDG = HDG or {}
HDG.GoblinController = HDG.GoblinController or {}
local Controller = HDG.GoblinController
local CH   = HDG.ControllerHelpers
local Acts = HDG.GoblinRowActs

local function _text(key) return HDG.Locale:Get(key) end
local function _read(name) return HDG.Selectors:Call(name, HDG.Store:GetState(), {}) end
local function _dispatch(name, payload) CH.Mechanics.DispatchNamed(name, payload) end

-- ===== Filters ================================================================

local SEARCH_BOX = "goblinHeadPanel.search"

-- One chip per tick, or per menu when they are many: a click takes it off. The last is Clear all.
local _clearAll
local function _onChip(item)
    if item.isClear then return _clearAll() end
    if item.menu then return _dispatch("GOBLIN_CLEAR_FILTERS", { menu = item.menu }) end
    _dispatch("GOBLIN_TOGGLE_FILTER", { tick = item.tick })
end
HDG.ChipStrip:RegisterCellKind("goblinFilterChip", {
    constructor = function(parent, cfg) return HDG.ChipStrip:DefaultChipConstructor(parent, cfg) end,
    binder = function(chip, item)
        if not item then
            chip:Hide()
            chip:SetScript("OnClick", nil)
            return
        end
        HDG.UI:EnsureChipChrome(chip)
        chip:Show()
        chip:SetText(item.label)
        HDG.Theme:Register(chip, "Button", { variant = "chip", active = not item.isClear })
        chip:RegisterForClicks("LeftButtonUp")
        chip:SetScript("OnClick", function() _onChip(item) end)
    end,
    sizer = function(item, cfg) return HDG.ChipStrip:DefaultChipSizer({ label = item.label }, cfg) end,
})

function Controller:_wireFilters(rootFrame)
    local onClick = HDG.UI.OnClick
    HDG.UI.WireTextChanged(HDG.UI.W(rootFrame, SEARCH_BOX), function(text) _dispatch("GOBLIN_SET_SEARCH", { query = text }) end)
    -- The box itself is blanked too: a focused one is left alone by UI.ReconcileSearchBox.
    _clearAll = function()
        _dispatch("GOBLIN_CLEAR_FILTERS", {})
        HDG.UI.W(rootFrame, SEARCH_BOX):SetText("")
    end
    onClick(rootFrame, "goblinHeadPanel.known", function() _dispatch("GOBLIN_TOGGLE_FILTER", { tick = "by:any" }) end)
    onClick(rootFrame, "goblinHeadPanel.haveLumber", function() _dispatch("GOBLIN_TOGGLE_HAVE_LUMBER") end)
    onClick(rootFrame, "goblinHeadPanel.yours", function() _dispatch("GOBLIN_TOGGLE_FILTER", { tick = "ah:yours" }) end)
    onClick(rootFrame, "goblinHeadPanel.resetFilters", _clearAll)
    onClick(rootFrame, "goblinTablePanel.blankClearBtn", _clearAll)
end

-- ===== The prices =============================================================

function Controller:_wirePrices(rootFrame)
    for _, source in ipairs({ "Auto", "Auctionator", "TSM", "Direct" }) do
        HDG.UI.OnClick(rootFrame, "goblinHeadPanel.source_" .. source, function()
            _dispatch("PRICES_SET_PREFERRED_SOURCE", { source = source ~= "Auto" and source or nil })   -- none picked is Auto
        end)
    end
    HDG.UI.OnClick(rootFrame, "goblinHeadPanel.refreshBtn", Acts.RefreshPrices)
end

-- The table as it is filtered and sorted.
local function _export()
    local n = #_read("goblin.rows")
    HDG.UI:CopyDialog():Open(_text("MOG_EXPORT_TITLE"):format(n), _read("goblin.csv"))
end

-- ===== The table ==============================================================

local function _isOpened(ed, itemID) return itemID ~= nil and ed.itemID == itemID end

-- The arrow keys go from decor to decor while the box is open; shut, they are the game's.
local function _step(dir)
    local opened = _read("goblin.opened")
    local next = HDG.ListWalk.Step(_read("goblin.rows"), dir, function(ed) return ed.itemID == opened.itemID end)
    if next.itemID ~= opened.itemID then Acts.Open(next.itemID) end
end

function Controller:_wireTable(rootFrame)
    local list = HDG.UI.W(rootFrame, "goblinTablePanel.list")
    list:WireStoreSelectionSync("session.ui.mogul.goblin.expandedItemID", _isOpened)
    HDG.UI.WireArrowKeys(list, _step, function() return _read("goblin.isBoxOpen") end)
    HDG.UI.OnClick(rootFrame, "goblinHeadPanel.exportBtn", _export)
end

-- ===== The opened box =========================================================

local function _opened(act) return function() act(_read("goblin.opened")) end end
local function _add(m) HDG.CraftRowActs.Add(m.itemID, m.name, 1) end

function Controller:_wireBox(rootFrame)
    for button, act in pairs({
        addBtn    = _add,
        moreBtn   = _add,
        fewerBtn  = function(m) HDG.CraftRowActs.TakeOne(m.itemID) end,
        recipeBtn = function(m) CH.Mechanics.JumpToRecipe(m.itemID) end,
        decorBtn  = function(m) CH.Mechanics.JumpToDecor(m.itemID) end,
        closeBtn  = function(m) Acts.Open(m.itemID) end,   -- the open one's own row shuts it
    }) do HDG.UI.OnClick(rootFrame, "goblinBoxPanel." .. button, _opened(act)) end
end

function Controller:Wire(rootFrame)
    self:_wireFilters(rootFrame)
    self:_wirePrices(rootFrame)
    self:_wireTable(rootFrame)
    self:_wireBox(rootFrame)
end

-- ===== Refresh ================================================================

-- The decor whose box was open is no longer listed: it stays shut when the filters let it back.
local function _shutUnlisted()
    local itemID = HDG.Store:GetState().session.ui.mogul.goblin.expandedItemID
    if itemID and _read("goblin.opened") == false then _dispatch("GOBLIN_TOGGLE_ROW_EXPAND", {}) end
end

function Controller:Refresh(rootFrame, _ctx)
    HDG.UI.ReconcileSearchBox(rootFrame, SEARCH_BOX, _read("goblin.search"))
    _shutUnlisted()
end

HDG.Controllers:Register("goblin", Controller)
