-- HDG.OptimizerController
-- ============================================================================
-- The Optimizer's controller: its settings, the plan's buttons, the table's selection and keys,
-- the opened box's buttons. What it draws is HDGR_Controller_OptimizerRows.lua's
-- (HDG.OptimizerRowActs). The view is Mogul's, whose other half is Goblin.

HDG = HDG or {}
HDG.OptimizerController = HDG.OptimizerController or {}
local Controller = HDG.OptimizerController
local CH   = HDG.ControllerHelpers
local Acts = HDG.OptimizerRowActs
local MOST = HDG.Constants.OPTIMIZER_STAGE.NUMBER_MOST

local function _text(key) return HDG.Locale:Get(key) end
local function _read(name) return HDG.Selectors:Call(name, HDG.Store:GetState(), {}) end
local function _dispatch(name, payload) CH.Mechanics.DispatchNamed(name, payload) end
local function _settings() return HDG.Store:GetState().account.ui.optimizer end
local function _set(key, value) _dispatch("OPTIMIZER_SET", { key = key, value = value }) end

-- ===== The settings ===========================================================

-- Each button sets one.
local CHOICES = {
    goal_gold   = { "mode", "profit" },               goal_new      = { "mode", "collection" },
    known_char  = { "viewMode", "char" },             known_account = { "viewMode", "account" },
    cost_count  = { "optimizeBy", "lumberPlusMats" }, cost_ignore   = { "optimizeBy", "lumberOnly" },
    copies_off  = { "supplyMode", "off" },            copies_cap    = { "supplyMode", "cap" },
    copies_smooth = { "supplyMode", "smooth" },
}
local TICKS = { few = "fewListed", save = "frugal" }

-- What is typed counts on Enter or on leaving the box; anything but a number puts the old one back.
local function _commitNumber(box)
    local key, n = _read("optimizer.numberKey"), tonumber(box:GetText())
    if key and n then _set(key, math.max(1, math.min(MOST[_settings().supplyMode], math.floor(n)))) end   -- exception(nullable): no number to give
    box:SetText(_read("optimizer.numberText"))
end

function Controller:_wireSettings(rootFrame)
    for id, choice in pairs(CHOICES) do
        HDG.UI.OnClick(rootFrame, "optimizerSidePanel." .. id, function() _set(choice[1], choice[2]) end)
    end
    for id, key in pairs(TICKS) do
        HDG.UI.OnClick(rootFrame, "optimizerSidePanel." .. id, function() _set(key, not _settings()[key]) end)
    end
    local box = HDG.UI.W(rootFrame, "optimizerSidePanel.number")
    box:SetScript("OnEnterPressed", function() box:ClearFocus() end)
    box:HookScript("OnEditFocusLost", function() _commitNumber(box) end)
    HDG.UI.OnClick(rootFrame, "optimizerSidePanel.refreshBtn", HDG.GoblinRowActs.RefreshPrices)
end

-- ===== The plan ===============================================================

-- Everything shown goes on the craft queue, and Recipes opens on it.
local function _addAll()
    local rows = _read("optimizer.shown").rows
    for _, row in ipairs(rows) do
        _dispatch("CRAFT_QUEUE_ADD", { recipeID = row.itemID, itemID = row.itemID, qty = row.crafts, source = "mogul" })
    end
    CH.Mechanics.SetUIPersistent("view", "recipes")
    HDG.Log:Success("queue", _text("OPT_ADDED"):format(#rows))
end
local function _send()
    local terms = {}
    for i, line in ipairs(_read("optimizer.toBuy").lines) do terms[i] = { id = line.itemID, qty = line.qty } end
    local sent, isPresent = HDG.UI.SendReagentsToAuctionator(_text("OPT_LIST_NAME"), terms)
    if not isPresent then return HDG.Log:Warn("shopping", _text("RS_AUCTIONATOR_MISSING")) end
    HDG.Log:Success("shopping", _text("RS_AUCTIONATOR_SENT"):format(sent))
end

local function _isOpened(ed, itemID) return itemID ~= nil and ed.itemID == itemID end

-- The arrow keys go from decor to decor while the box is open; shut, they are the game's.
local function _step(dir)
    local opened = _read("optimizer.opened")
    local next = HDG.ListWalk.Step(_read("optimizer.rows"), dir, function(ed) return ed.itemID == opened.itemID end)
    if next.itemID ~= opened.itemID then Acts.Open(next.itemID) end
end

function Controller:_wirePlan(rootFrame)
    HDG.UI.OnClick(rootFrame, "optimizerPlanPanel.addAllBtn", _addAll)
    HDG.UI.OnClick(rootFrame, "optimizerPlanPanel.sendBtn", _send)
    local list = HDG.UI.W(rootFrame, "optimizerPlanPanel.list")
    list:WireStoreSelectionSync("session.ui.mogul.optimizer.openedItemID", _isOpened)
    HDG.UI.WireArrowKeys(list, _step, function() return _read("optimizer.isBoxOpen") end)
end

-- ===== The opened box =========================================================

local function _opened(act) return function() act(_read("optimizer.opened")) end end

function Controller:_wireBox(rootFrame)
    for button, act in pairs({
        addBtn    = function(row) HDG.CraftRowActs.Add(row.itemID, row.name, math.max(1, row.crafts)) end,
        moreBtn   = function(row) HDG.CraftRowActs.Add(row.itemID, row.name, 1) end,
        fewerBtn  = function(row) HDG.CraftRowActs.TakeOne(row.itemID) end,
        recipeBtn = function(row) CH.Mechanics.JumpToRecipe(row.itemID) end,
        closeBtn  = function(row) Acts.Open(row.itemID) end,   -- the open one's own row shuts it
    }) do HDG.UI.OnClick(rootFrame, "optimizerPlanPanel." .. button, _opened(act)) end
end

function Controller:Wire(rootFrame)
    self:_wireSettings(rootFrame)
    self:_wirePlan(rootFrame)
    self:_wireBox(rootFrame)
end

-- ===== Refresh ================================================================

-- A decor or a character another plan does not have is let go: it stays so when a later one has it.
function Controller:Refresh(_rootFrame, _ctx)
    local ui = HDG.Store:GetState().session.ui.mogul.optimizer
    if ui.maker and _read("optimizer.maker") == false then _dispatch("OPTIMIZER_TOGGLE_MAKER", {}) end
    if ui.openedItemID and _read("optimizer.opened") == false then _dispatch("OPTIMIZER_TOGGLE_ROW", {}) end
end

HDG.Controllers:Register("optimizer", Controller)
