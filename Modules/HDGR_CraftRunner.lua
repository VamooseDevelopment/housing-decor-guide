-- HDG.CraftRunner
-- ============================================================================
-- Crafting from Recipes: opens a profession's window at a recipe, starts the crafts, and
-- keeps session.craftRun (whose window is open, and what is being crafted) as the game says.
-- An addon can start a run of crafts but not end one: moving does.
--
-- Counting: _asked is the run the player started here. The game's "stopped" ends what the
-- screen shows; with crafts still to come the next "begin" shows it again where it was.
-- The queue itself counts down in HDGR_CraftEventCollector, however the craft was started.

HDG = HDG or {}
HDG.CraftRunner = HDG.CraftRunner or {}
local CR = HDG.CraftRunner

local _asked   -- { itemID, spellID, done, total }, nil when nothing was started here

local function _dispatch(name, payload)
    HDG.Store:Dispatch({ type = HDG.Constants.ACTIONS[name], payload = payload })
end
local function _craftRun() return HDG.Store:GetState().session.craftRun end
local function _spellOf(itemID)
    return HDG.Selectors:Call("recipes.db", HDG.Store:GetState(), {})[itemID].spellID
end

local function _showRun()
    _dispatch("CRAFT_RUN_SET", { recipeID = _asked.itemID, done = _asked.done, total = _asked.total })
end
local function _endRun()
    if _craftRun().recipeID then _dispatch("CRAFT_RUN_SET", { done = 0, total = 0 }) end
end

-- ===== Public API ===========================================================

function CR:Open(itemID) HDG.ProfessionScanner:OpenRecipe(_spellOf(itemID)) end

-- Must be called from a click: the game starts a craft for nothing else.
function CR:Craft(itemID, count)
    _asked = { itemID = itemID, spellID = _spellOf(itemID), done = 0, total = count }
    HDG.ProfessionScanner:Craft(_asked.spellID, count)
end

-- ===== Module registration ===================================================
HDG.Modules:Declare({
    name = "CraftRunner",
    dependencies = { "ProfessionScanner" },
    blizzardEvents = {
        TRADE_SKILL_SHOW                = { handler = "OnBench" },
        TRADE_SKILL_LIST_UPDATE         = { handler = "OnBench" },   -- the window can show before its profession is in
        TRADE_SKILL_DATA_SOURCE_CHANGED = { handler = "OnBench" },
        TRADE_SKILL_CLOSE               = { handler = "OnBenchClosed" },
        TRADE_SKILL_CRAFT_BEGIN         = { handler = "OnBegin" },
        TRADE_SKILL_ITEM_CRAFTED_RESULT = { handler = "OnResult" },
        UPDATE_TRADESKILL_CAST_STOPPED  = { handler = "OnStopped" },
    },
    OnBench = function()
        local profession = HDG.ProfessionScanner:OpenBook()
        if profession ~= _craftRun().profession then _dispatch("CRAFT_BENCH_SET", { profession = profession }) end
    end,
    OnBenchClosed = function()
        if _craftRun().profession ~= "" then _dispatch("CRAFT_BENCH_SET", { profession = "" }) end
    end,
    OnBegin = function(_, spellID)
        if _asked and _asked.spellID == spellID then _showRun() end
    end,
    OnResult = function(_, data)
        if not (_asked and _asked.itemID == data.itemID) then return end
        _asked.done = _asked.done + 1
        if _asked.done < _asked.total then return _showRun() end
        _asked = nil
        _endRun()
    end,
    OnStopped = function(_, isScrapping)
        if isScrapping then return end
        if HDG.ProfessionScanner:CraftsLeft() == 0 then _asked = nil end
        _endRun()
    end,
})
