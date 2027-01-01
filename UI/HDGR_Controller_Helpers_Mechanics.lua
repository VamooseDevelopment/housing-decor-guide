-- HDG.ControllerHelpers.Mechanics
-- State readers + dispatch wrappers. All Store mutation goes through here.
-- No widget access, no paint, no UI workflow.

HDG = HDG or {}
HDG.ControllerHelpers = HDG.ControllerHelpers or {}
HDG.ControllerHelpers.Mechanics = HDG.ControllerHelpers.Mechanics or {}

local Mech = HDG.ControllerHelpers.Mechanics

-- ===== State readers ======================================================

function Mech.GetState()
    return HDG.Store:GetState()
end

-- ===== Dispatch wrappers + domain actions =================================
-- Wall-clock seconds for stamps (createdAt / lastCapturedAt). One annotated
-- boundary instead of 13 hand-rolled copies (hygiene review A2).
function Mech.Now()
    return (time and time()) or 0  -- exception(boundary): time() is a Lua/WoW global
end

-- Dispatch by ACTION NAME (resolves through the closed taxonomy).
function Mech.DispatchNamed(actionType, payload)
    HDG.Store:Dispatch({ type = HDG.Constants.ACTIONS[actionType], payload = payload })
end

function Mech.Dispatch(actionType, payload)
    HDG.Store:Dispatch({ type = actionType, payload = payload })
end

-- account.ui: persists across /reload. session.ui: cleared on /reload.
-- Bucket choice is at the call site.
function Mech.SetUIPersistent(key, value)
    HDG.Store:Dispatch({
        type = HDG.Constants.ACTIONS.UI_SET_PERSISTENT,
        payload = { key = key, value = value },
    })
end

-- Per-view variant: payload.view picks the sub-bucket.
function Mech.SetUITransientView(view, key, value)
    HDG.Store:Dispatch({
        type = HDG.Constants.ACTIONS.UI_SET_TRANSIENT,
        payload = { view = view, key = key, value = value },
    })
end

-- Select a vendor in the acquisition view, from any path (row click, arrow keys,
-- auto-select, cross-window jump). npcID is authoritative; (name, zone) is the
-- npcID-less fallback identity (hygiene A23).
function Mech.SelectVendor(npcID, name, zone)
    Mech.Dispatch(HDG.Constants.ACTIONS.ACQ_SELECT_VENDOR, { npcID = npcID, name = name, zone = zone })
end

-- The Decor list's one selected row; both nil = nothing selected. A click, the arrow
-- keys, Clear and a jump from another window all come through here. Several rows:
-- HDG.DecorPicks.
function Mech.SelectDecor(itemID, variantKey)
    Mech.Dispatch(HDG.Constants.ACTIONS.DECOR_SELECT, { itemID = itemID, variantKey = variantKey })
end

-- Is there a list to add to? Says so when there is not.
local function _hasShoppingList(surface)
    if Mech.GetState().account.activeShoppingListId ~= "" then return true end
    HDG.Log:Warn("shopping", "No active shopping list -- open the Shopping tab to create one (" .. surface .. ")")
    return false
end

-- Add to Cart, from any tab: one of the item onto the active shopping list. npcID
-- files it under that vendor; nil, under "(any vendor)" (the Shopping selector's
-- grouping). `surface` names the button in the no-list warning, so a report says
-- which one was pressed.
function Mech.AddToShoppingList(itemID, npcID, surface)
    if not _hasShoppingList(surface) then return end
    Mech.Dispatch(HDG.Constants.ACTIONS.SHOPPING_ITEM_ADD, { itemID = itemID, npcID = npcID, qty = 1 })
    HDG.Log:Success("shopping", HDG.UI.ItemName(itemID) .. " added to shopping list")
end

-- Onto the Wishlist, or off it.
function Mech.SetOnWishlist(itemIDs, on)
    Mech.Dispatch(HDG.Constants.ACTIONS.WISHLIST_SET, { itemIDs = itemIDs, on = on })
    local what = #itemIDs == 1 and HDG.UI.ItemName(itemIDs[1]) or HDG.Locale:Get("DECOR_WHERE_COUNT"):format(#itemIDs)
    HDG.Log:Success("shopping", HDG.Locale:Get(on and "WISHLIST_ADDED" or "WISHLIST_REMOVED"):format(what))
end

-- One of each onto the active shopping list. What is on it already, from any vendor,
-- is left as it is: adding a filter's decor again must not double the list.
function Mech.AddAllToShoppingList(itemIDs, surface)
    if not _hasShoppingList(surface) then return end
    local listed, new = HDG.Selectors:Call("shopping.activeListItemIDs", Mech.GetState(), {}), {}
    for _, itemID in ipairs(itemIDs) do
        if not listed[itemID] then new[#new + 1] = itemID end
    end
    if #new > 0 then Mech.Dispatch(HDG.Constants.ACTIONS.SHOPPING_ITEMS_ADD, { itemIDs = new }) end
    local already = #itemIDs - #new
    HDG.Log:Success("shopping", "Added " .. #new .. " decor to your shopping list"
        .. (already > 0 and (", " .. already .. " already on it") or ""))
end

-- Delete a design version (a what-if layout), with a confirm. Shared by the
-- Layouts view's Delete button and the Architect's version menu -- one dialog,
-- one wording. A version has no re-import path, so it confirms like every other
-- persisted delete (a mis-click used to remove it outright). Name, ids AND the
-- caller's afterAccept travel in textArg1 + data: UI.Confirm memoizes the dialog
-- per id, so anything the onAccept closure captured at the FIRST call would run
-- for every later one (the two callers pass different follow-ups).
function Mech.ConfirmDeleteVersion(houseID, versionID, name, afterAccept)
    HDG.UI.Confirm({
        id       = "HDGR_PROJECTS_DELETE_VERSION",
        text     = "Delete layout \"%s\"? Its rooms and their furnishings stay in your library; only this arrangement goes.",
        accept   = "Delete", cancel = "Cancel",
        textArg1 = name, data = { houseID = houseID, versionID = versionID, afterAccept = afterAccept },
        onAccept = function(_, d)
            HDG.Store:Dispatch({ type = HDG.Constants.ACTIONS.PROJECTS_DELETE_VERSION,
                payload = { houseID = d.houseID, versionID = d.versionID, ts = Mech.Now() } })  -- exception(boundary): time()
            d.afterAccept()
        end,
    })
end

-- Buy All, shared by the shopping window and the vendor sidebar. A run in flight is stopped.
-- It asks nothing first (owner, 2026-12-31): the button says how many and what they cost, with
-- what you have under it, and Stop takes its place while the run goes.
function Mech.BuyAllOrStop()
    if HDG.BuyQueue:IsRunning() then HDG.BuyQueue:Cancel("stopped by user") return end
    local rows = HDG.Selectors:Call("merchant.purchasableFromList", Mech.GetState(), {})
    if #rows == 0 then return end
    local ok, why = HDG.BuyQueue:EnqueueAll(rows)
    if not ok then HDG.Log:Warn("merchant_buy", why) end
end

local function _openView(view)
    if Mech.GetState().account.ui.mainWindowShown ~= true then
        Mech.Dispatch(HDG.Constants.ACTIONS.MAIN_WINDOW_TOGGLE)
    end
    Mech.SetUIPersistent("view", view)
end
-- Open the main window on a view, with that view's filters reset so the
-- target is listed (a zone filter left on once hid the jumped-to vendor, and the
-- player landed on someone else's goods).
local function _openViewReset(view)
    _openView(view)
    Mech.Dispatch(HDG.Constants.ACTIONS.UI_FILTER_RESET, { tab = view })
end

-- Vendor deep-link: open the main window on Acquire > Shop by Vendor with this
-- vendor selected. Callable from any window (shopping widget / zone popup vendor
-- rows / the Decor source hyperlink). Resets EVERY acquisition filter, not just
-- the search: a zone / source / faction filter or Missing-only that excludes
-- this vendor leaves it out of acq.vendors, and AcquisitionController:Refresh
-- then auto-selects the first vendor that IS listed -- the player landed on
-- someone else's goods (ReganB, Discord 2026-09-11). The search editbox
-- reconciles from state in acquisition Refresh. npcID is authoritative when
-- set; (name, zone) is the fallback identity for npcID-less vendors (mirrors
-- acq.selectedVendor). The selected row scrolls into view via the selection
-- reveal queue (UI.QueueSelectionReveal).
function Mech.JumpToVendor(npcID, name, zone)
    _openViewReset("acquisition")
    Mech.SelectVendor(npcID, name, zone)
end

-- A recipe's page on Recipes (itemID = the crafted decor, which is how recipes are
-- keyed). One the filters leave out of the list clears them, or the list would pick another.
function Mech.ShowRecipe(itemID)
    local isListed = false
    for _, m in ipairs(HDG.Selectors:Call("recipes.shown", Mech.GetState(), {})) do isListed = isListed or m.itemID == itemID end
    Mech.Dispatch(HDG.Constants.ACTIONS.RECIPES_SHOW_RECIPE, { recipeID = itemID, isHidden = not isListed })
end

-- Recipe deep-link: Crafting > Recipes on this recipe, from any window. Its filters are saved
-- with the character, so only a recipe they hide clears them.
function Mech.JumpToRecipe(itemID)
    _openView("recipes")
    Mech.ShowRecipe(itemID)
end

-- Recipe Sources on this recipe; its own filters give way when they hide it.
function Mech.ShowWhereLearned(itemID)
    local A = HDG.Constants.ACTIONS
    local function read(name) return HDG.Selectors:Call(name, Mech.GetState(), {}) end
    _openView("recipeSources")
    local model, isListed = read("recipeSources.models").byItem[itemID], false
    for _, listed in ipairs(read("recipeSources.filtered")) do isListed = isListed or listed == model end
    if not isListed then Mech.Dispatch(A.RS_CLEAR_FILTERS, {}) end
    Mech.Dispatch(A.RS_SELECT, { viewMode = "recipe", itemID = itemID, unfold = "P:" .. read("recipes.byItem")[itemID].profession })
end

-- Recipe Sources on a profession's recipes to learn (`missing` tiles, HDGR_Controller_DecorTiles.lua),
-- of one expansion or of all. Not learned is ticked unless somebody else on the account knows
-- one of them, which it would hide.
function Mech.ShowToLearn(profession, expansion, missing)
    local A, RF, isNew = HDG.Constants.ACTIONS, HDG.RecipeFilters, true
    for _, tile in ipairs(missing) do isNew = isNew and tile.isUnknown end
    _openView("recipeSources")
    Mech.Dispatch(A.RS_CLEAR_FILTERS, {})
    Mech.Dispatch(A.RS_TOGGLE_FILTER, { tick = RF.Tick("prof", profession) })
    if expansion then Mech.Dispatch(A.RS_TOGGLE_FILTER, { tick = RF.Tick("exp", expansion) }) end   -- exception(optional): nil = every expansion
    if isNew then Mech.Dispatch(A.RS_TOGGLE_UNLEARNED, {}) end
    Mech.Dispatch(A.RS_SELECT, { viewMode = "recipe", itemID = missing[1].itemID, unfold = "P:" .. profession })
end

-- Decor deep-link: the Decor browser on this item's undyed row. The list
-- selects by variantKey, and the undyed row's key is "<itemID>:base"
-- (decor.items, HDGR_Selectors_Decor.lua); the reset clears the Dyed and
-- Stored filters that could leave that row out.
function Mech.OpenDecor() _openViewReset("decor") end
function Mech.JumpToDecor(itemID)
    _openViewReset("decor")
    Mech.SelectDecor(itemID, tostring(itemID) .. ":base")
end

-- Decor Quests deep-link (the Quest Tracker's Open in HDG): the tab on what the tracker
-- follows, as DQ_SHOW's payload (decorQuests.trackerOpen) -- the filters cleared, its view,
-- its row, its group unfolded, and a campaign's chapter open.
function Mech.JumpToDecorQuests(show)
    _openView("decorQuests")
    if show then Mech.Dispatch(HDG.Constants.ACTIONS.DQ_SHOW, show) end   -- exception(nullable): the empty tracker's Open has nothing to show, the tab opens as is
end

-- A reputation's page on Reputations (rep = its key), and a set's on Styles (reputations.index,
-- styles.sets).
function Mech.JumpToReputation(rep)
    _openViewReset("reputations")
    Mech.Dispatch(HDG.Constants.ACTIONS.REP_SELECT, { rep = rep })
end
function Mech.JumpToStyle(set)
    _openView("styles")
    Mech.Dispatch(HDG.Constants.ACTIONS.STYLES_SELECT_COLLECTION, { collectionID = set.id, group = set.group })
end

-- The words the title bar's search found things by, in a screen's own search: "See all in ...".
-- Its filters go, or what was counted would not be listed. Recipes' are saved with the
-- character: they go only when nothing found gets past them.
local SEARCH_IN = {}
local function _searchBucket(view)
    return function(text)
        _openViewReset(view)
        Mech.SetUITransientView(view, "searchQuery", text)
    end
end
SEARCH_IN.decor, SEARCH_IN.acquisition = _searchBucket("decor"), _searchBucket("acquisition")
SEARCH_IN.reputations = _searchBucket("reputations")
function SEARCH_IN.decorQuests(text)
    _openView("decorQuests")
    Mech.Dispatch(HDG.Constants.ACTIONS.DQ_CLEAR_FILTERS, {})
    Mech.SetUITransientView("decorQuests", "searchQuery", text)
end
function SEARCH_IN.recipes(text)
    _openView("recipes")
    Mech.SetUITransientView("recipes", "viewMode", "all")
    Mech.SetUITransientView("recipes", "searchQuery", text)
    if #HDG.Selectors:Call("recipes.shown", Mech.GetState(), {}) > 0 then return end
    Mech.Dispatch(HDG.Constants.ACTIONS.RECIPES_CLEAR_FILTERS, {})
    Mech.SetUITransientView("recipes", "searchQuery", text)
end
function SEARCH_IN.styles(text)
    local A = HDG.Constants.ACTIONS
    _openView("styles")
    Mech.Dispatch(A.STYLES_SET_VIEW, { view = "landing" })
    Mech.Dispatch(A.STYLES_LANDING_SET_FILTER, { filter = "all" })
    Mech.Dispatch(A.STYLES_LANDING_SET_SEARCH, { text = text })
end
function Mech.SearchIn(tab, text) SEARCH_IN[tab](text) end

-- Track: a Track button's spec (the selectors' _trackButton) -- follow it, or, already
-- followed (t.on), stop. The tab's Track and the tracker's zone list Track (review L7).
function Mech.TrackDecorQuests(t)
    if t.on then return Mech.StopTrackingDecorQuests() end
    Mech.Dispatch(HDG.Constants.ACTIONS.DQ_TRACK, { key = t.key, quest = t.quest, rows = t.rows })
end

-- Stop tracking, the tracker's or the tab's Tracking: tracking ends and the steps' numbered
-- pins leave the world map with it (owner 10-30: a player could only /reload them away).
-- Vendor pins stay.
function Mech.StopTrackingDecorQuests()
    Mech.Dispatch(HDG.Constants.ACTIONS.DQ_TRACK_STOP)
    if HDG.Waypoints:ClearStepPins() > 0 then
        HDG.Log:Info("waypoints_user", HDG.Locale:Get("DQ_STEP_PINS_CLEARED"))
    end
end

-- Race-guarded note editbox (hygiene A4 -- Decor item notes + Acquisition
-- vendor notes shared this control flow verbatim). The binding-driven SetText
-- lands a frame AFTER the selected id flips, so a hooksecurefunc stamps which
-- id's note the box is DISPLAYING; OnTextChanged skips when the displayed id
-- no longer matches the selection (else a fast selection switch writes one
-- entity's note onto another). getSelectedID returns the current id;
-- clearAction/setAction are ACTION NAMES; idField keys the payload.
--
-- The stamp lives on the captured `noteBox`, NEVER on the handler's `self`: a
-- multiline box forwards OnTextChanged to its inner EditBox (UI.EditBox), so
-- `self` inside the handler is not the frame SetText was hooked on. Keyed on
-- `self`, the stamp reads nil forever and the guard below never fires.
function Mech.WireNoteBox(noteBox, getSelectedID, idField, clearAction, setAction)
    if not (noteBox and noteBox.SetScript) then return end  -- exception(boundary): widget may be absent in this window
    noteBox._lastBoundNoteID = nil
    if not noteBox._setTextHooked then
        hooksecurefunc(noteBox, "SetText", function()
            noteBox._lastBoundNoteID = getSelectedID()
        end)
        noteBox._setTextHooked = true
    end
    noteBox:SetScript("OnTextChanged", function(self, userInput)
        if not userInput then return end
        local id = getSelectedID()
        if not id then return end
        if noteBox._lastBoundNoteID ~= nil and noteBox._lastBoundNoteID ~= id then return end  -- selection switch in progress
        local text = (self.GetText and self:GetText()) or ""
        if text == "" then
            Mech.DispatchNamed(clearAction, { [idField] = id })
        else
            Mech.DispatchNamed(setAction, { [idField] = id, text = text })
        end
    end)
end

-- Resolve a Projects target house then invoke onPick(houseID, houseName): the
-- only owned house goes straight through; 2+ show a titled chooser menu (the
-- Alliance/Horde picker) anchored on `owner`. Returns false without calling
-- onPick when there are no houses -- the caller surfaces its own "visit a house
-- first" message (each uses a different channel). Shared by the Layouts importer
-- and the Blueprints "Open in Architect" flow (hygiene A19).
function Mech.PromptHouseTarget(owner, title, onPick)
    local houses = HDG.Selectors:Call("projects.houseMenuItems", Mech.GetState(), {})
    if #houses == 0 then return false end
    if #houses == 1 then onPick(houses[1].value, houses[1].text); return true end
    local menu = { { isTitle = true, text = title } }
    for _, h in ipairs(houses) do
        local hid, hname = h.value, h.text
        menu[#menu + 1] = { text = h.text, callback = function() onPick(hid, hname) end }
    end
    HDG.UI.ShowMenu(owner, menu)
    return true
end
