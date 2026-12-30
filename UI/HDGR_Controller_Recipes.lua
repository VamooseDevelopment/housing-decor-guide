-- HDG.RecipesController
-- ============================================================================
-- Recipes' controller: the filters, both lists' selection and keys, the page's and the
-- queue's buttons. What the lists, the materials and the pictures look like, and their own
-- clicks, are HDGR_Controller_RecipesRows.lua's (HDG.CraftRowActs).

HDG = HDG or {}
HDG.RecipesController = HDG.RecipesController or {}
local Controller = HDG.RecipesController
local CH   = HDG.ControllerHelpers
local Acts = HDG.CraftRowActs
local C    = HDG.Constants

local VIEW = "recipes"

-- Register at file-load; craft handlers may fire before Wire() runs.
if not HDG.Log:HasTag("craft") then
    HDG.Log:RegisterTags({ craft = { user = true, level = "info", duration = 3 } })
end

local function _text(key) return HDG.Locale:Get(key) end
local function _read(name) return HDG.Selectors:Call(name, HDG.Store:GetState(), {}) end
local function _ui() return HDG.Store:GetState().session.ui.recipes end
local function _dispatch(name, payload) CH.Mechanics.DispatchNamed(name, payload) end
local function _set(key, value) CH.Mechanics.SetUITransientView(VIEW, key, value) end
local function _showView(mode) return function() _set("viewMode", mode) end end

-- ===== Filters ================================================================

local SEARCH_BOX = "recipesListPanel.search"

-- One chip per tick, under the search: a click takes it off. The last is Clear all.
local _clearAll
HDG.ChipStrip:RegisterCellKind("craftFilterChip", {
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
        chip:SetScript("OnClick", function()
            if item.isClear then return _clearAll() end
            _dispatch("RECIPES_TOGGLE_FILTER", { tick = item.tick })
        end)
    end,
    sizer = function(item, cfg) return HDG.ChipStrip:DefaultChipSizer({ label = item.label }, cfg) end,
})

function Controller:_wireFilters(rootFrame)
    local onClick = HDG.UI.OnClick
    HDG.UI.WireSearchBox(rootFrame, SEARCH_BOX, VIEW, "searchQuery")
    -- The box itself is blanked too: a focused one is left alone by UI.ReconcileSearchBox.
    _clearAll = function()
        _dispatch("RECIPES_CLEAR_FILTERS", {})
        HDG.UI.W(rootFrame, SEARCH_BOX):SetText("")
    end
    onClick(rootFrame, "recipesListPanel.filtersBtn", function() _set("menusOpen", not _ui().menusOpen) end)
    HDG.UI.W(rootFrame, "recipesListPanel.filtersBtn"):SetLinkTarget(rootFrame.panels.recipesBarPanel)
    onClick(rootFrame, "recipesListPanel.known", function() _dispatch("RECIPES_TOGGLE_FILTER", { tick = "by:any" }) end)
    onClick(rootFrame, "recipesListPanel.canCraft", function() _dispatch("RECIPES_TOGGLE_CAN_CRAFT") end)
    onClick(rootFrame, "recipesListPanel.uncollected", function() _dispatch("RECIPES_TOGGLE_FILTER", { tick = "own:no" }) end)
    onClick(rootFrame, "recipesListPanel.elsewhereBtn", function() _dispatch("RECIPES_CLEAR_FILTERS", { menu = "prof" }) end)
    onClick(rootFrame, "recipesListPanel.blankClearBtn", _clearAll)
end

-- ===== The lists ==============================================================

local function _isRecipe(ed, itemID) return itemID ~= nil and ed.kind == "recipe" and ed.itemID == itemID end
-- Nothing picked in the queue is everything in it.
local function _isQueued(ed, itemID)
    if ed.kind == "everything" then return _read("recipes.pickedEntry") == nil end
    return itemID ~= nil and ed.kind == "queued" and ed.itemID == itemID
end

-- The arrow keys walk what is listed.
local function _walker(rows, picked, matches, pick)
    return function(dir)
        local id = _ui()[picked]
        local next = HDG.ListWalk.Step(_read(rows), dir, function(ed) return matches(ed, id) end)
        if next then pick(next.itemID) end   -- exception(nullable): an empty list has no next
    end
end

function Controller:_wireLists(rootFrame)
    local all, queue = HDG.UI.W(rootFrame, "recipesListPanel.allList"), HDG.UI.W(rootFrame, "recipesListPanel.queueList")
    all:WireStoreSelectionSync("session.ui.recipes.selectedRecipeID", _isRecipe)
    queue:WireStoreSelectionSync("session.ui.recipes.queuePickID", _isQueued)
    HDG.UI.WireArrowKeys(all, _walker("recipes.listRows", "selectedRecipeID", _isRecipe, Acts.Pick))
    HDG.UI.WireArrowKeys(queue, _walker("recipes.queueRows", "queuePickID", _isQueued, Acts.PickQueued))
    Acts.StandingHeading(all)
    Acts.StandingHeading(queue)
    Acts.StandingBand(HDG.UI.W(rootFrame, "recipesQueuePanel.materials"))
end

-- ===== Buttons ================================================================

-- ----- How many: to make, or of the queued one -----

local function _setCount(count)
    local page = _read("recipes.page")
    if not page.isQueued then return _dispatch("RECIPES_SET_MAKE_COUNT", { count = count }) end
    if count < 1 then return end   -- Remove from queue is the way out
    _dispatch("CRAFT_QUEUE_SET_COUNT", { recipeID = page.itemID, count = math.min(C.CRAFT_MAX, count) })
end
local function _stepCount(by) return function() _setCount(_read("recipes.page").n + by) end end
-- An emptied box waits for its number, and shows the one it stands for when it is left.
local function _wireCountBox(rootFrame)
    local box = HDG.UI.W(rootFrame, "recipesBoxPanel.count")
    HDG.UI.WireTextChanged(box, function(text)
        local count = tonumber(text:match("^%s*(%d+)%s*$"))   -- exception(boundary): what the player typed
        if count and count >= 1 then _setCount(count) end
    end)
    box:HookScript("OnEditFocusLost", function(self)
        if _read("recipes.hasPage") then self:SetText(_read("recipes.page.countText")) end
    end)
end

local function _addShown()
    local page = _read("recipes.page")
    Acts.Add(page.itemID, _read("recipes.page.name"), page.n)
    _dispatch("RECIPES_SET_MAKE_COUNT", { count = 1 })
end

local function _sendToAuctionator(items)
    local n, isPresent = HDG.UI.SendReagentsToAuctionator("HDG Recipe Materials", items)
    HDG.Log:Info("queue", isPresent and _text("RS_AUCTIONATOR_SENT"):format(n) or _text("RS_AUCTIONATOR_MISSING"))
end

-- ----- At the bench -----

local function _craftOrOpen(act, itemID, count)
    if act == "craft" then return HDG.CraftRunner:Craft(itemID, count) end
    HDG.CraftRunner:Open(itemID)
end
local function _onFootAct()
    local act, entry = _read("recipes.foot.act"), _read("recipes.footEntry")
    if act == "learn" then return CH.Mechanics.ShowWhereLearned(entry.recipeID) end
    _craftOrOpen(act, entry.recipeID, entry.can)
end

-- ----- The queue -----

local function _clearOrUndo()
    if _read("recipes.canUndoClear") then return _dispatch("CRAFT_QUEUE_UNDO_CLEAR") end
    _dispatch("CRAFT_QUEUE_CLEAR")
    HDG.Log:Info("queue", _text("REC_QUEUE_CLEARED"))
end
local function _removeShown()
    local itemID = _read("recipes.foot.itemID")
    Acts.Remove(itemID, _read("recipes.byItem")[itemID].name)
end
local function _scanGuild()
    if HDG.Store:GetState().session.recipeHarvest.active then return HDG.ProfessionScanner:CancelGuildHarvest() end
    HDG.ProfessionScanner:StartGuildHarvest()
end

local CLICKS = {
    ["recipesListPanel.mode_all"]        = _showView("all"),
    ["recipesListPanel.mode_queue"]      = _showView("queue"),
    ["recipesListPanel.scanGuild"]       = _scanGuild,
    ["recipesListPanel.clearQueue"]      = _clearOrUndo,
    ["recipesPagePanel.showInDecorBtn"]  = function() CH.Mechanics.JumpToDecor(_read("recipes.page").itemID) end,
    ["recipesPagePanel.whereBtn"]        = function() CH.Mechanics.ShowWhereLearned(_read("recipes.page").itemID) end,
    ["recipesBoxPanel.fewerBtn"]         = _stepCount(-1),
    ["recipesBoxPanel.moreBtn"]          = _stepCount(1),
    ["recipesBoxPanel.addBtn"]           = _addShown,
    ["recipesBoxPanel.auctionatorBtn"]   = function() _sendToAuctionator(_read("recipes.page.toBuy")) end,
    ["recipesBoxPanel.craftBtn"]         = function()
        local page = _read("recipes.page")
        _craftOrOpen(_read("recipes.page.act"), page.itemID, page.n)
    end,
    ["recipesQueuePanel.byRecipe"]       = function() _dispatch("RECIPES_TOGGLE_BY_RECIPE") end,
    ["recipesQueuePanel.brokenDown"]     = function() _dispatch("RECIPES_TOGGLE_BROKEN_DOWN") end,
    ["recipesQueuePanel.auctionatorBtn"] = function() _sendToAuctionator(_read("recipes.everythingToBuy")) end,
    ["recipesNoQueuePanel.allBtn"]       = _showView("all"),
    ["recipesTrayPanel.openBtn"]         = _showView("queue"),
    ["recipesTrayPanel.foldBtn"]         = function() _dispatch("RECIPES_TOGGLE_QUEUE_BOX") end,
    ["recipesCraftPanel.oneBtn"]         = function() HDG.CraftRunner:Craft(_read("recipes.foot.itemID"), 1) end,
    ["recipesCraftPanel.actBtn"]         = _onFootAct,
    ["recipesCraftPanel.removeBtn"]      = _removeShown,
}

function Controller:_wireButtons(rootFrame)
    for id, onClick in pairs(CLICKS) do HDG.UI.OnClick(rootFrame, id, onClick) end
    local tiles = HDG.UI.W(rootFrame, "recipesTrayPanel.tiles")
    HDG.UI.OnClick(rootFrame, "recipesTrayPanel.earlierBtn", function() tiles:Page(-1) end)
    HDG.UI.OnClick(rootFrame, "recipesTrayPanel.laterBtn", function() tiles:Page(1) end)
    _wireCountBox(rootFrame)
end

function Controller:Wire(rootFrame)
    self:_wireFilters(rootFrame)
    self:_wireLists(rootFrame)
    self:_wireButtons(rootFrame)
end

-- ===== Refresh ================================================================

-- What is picked if it is listed, else the first by profession, then name.
local function _recipeToPick(ui)
    local first
    for _, m in ipairs(_read("recipes.shown")) do
        if m.itemID == ui.selectedRecipeID then return nil end
        if not first or m.profession < first.profession
           or m.profession == first.profession and m.name < first.name then first = m end
    end
    return first and first.itemID   -- exception(nullable): no recipe fits
end

-- Picking dispatches, which refreshes again: once is enough.
local _autoSelectPending = false
function Controller:Refresh(rootFrame, _ctx)
    if _autoSelectPending then
        _autoSelectPending = false
        return
    end
    local ui = _ui()
    HDG.UI.ReconcileSearchBox(rootFrame, SEARCH_BOX, ui.searchQuery)
    local pick = ui.viewMode == "all" and _recipeToPick(ui)
    if not pick then return end
    _autoSelectPending = true
    Acts.Pick(pick)
end

HDG.Controllers:Register("recipes", Controller)
