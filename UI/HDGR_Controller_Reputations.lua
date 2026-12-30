-- HDG.ReputationsController
-- ============================================================================
-- Reputations: the filters, the list, the page with the ladder of what each standing gives,
-- and the box along the foot. Refresh picks the first of the list when what is picked falls
-- outside it; _autoSelectPending guards re-entrancy across flush cycles, as in Decor Quests.
-- The rows and their clicks are HDGR_Controller_RepRows.lua.

HDG = HDG or {}
HDG.ReputationsController = HDG.ReputationsController or {}

local Controller = HDG.ReputationsController
local CH   = HDG.ControllerHelpers
local Rows = HDG.RepRows
local VIEW = "reputations"

local function _text(key) return HDG.Locale:Get(key) end
local function _read(selector) return HDG.Selectors:Call(selector, HDG.Store:GetState(), {}) end
local function _dispatch(name, payload) CH.Mechanics.DispatchNamed(name, payload) end

local _autoSelectPending = false   -- set before an auto-pick; cleared on the next Refresh

-- ===== Filters ================================================================

-- One chip per tick, under the search: a click takes it off.
HDG.ChipStrip:RegisterCellKind("repFilterChip", {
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
        HDG.Theme:Register(chip, "Button", { variant = "chip", active = true })
        chip:RegisterForClicks("LeftButtonUp")
        chip:SetScript("OnClick", function() _dispatch("REP_TOGGLE_FILTER", { tick = item.tick }) end)
    end,
    sizer = function(item, cfg) return HDG.ChipStrip:DefaultChipSizer({ label = item.label }, cfg) end,
})

local SEARCH_BOX = "reputationsListPanel.search"
local TICKS = { canBuy = "REP_TOGGLE_CAN_BUY", needRep = "REP_TOGGLE_NEED_REP", myFaction = "REP_TOGGLE_MY_FACTION" }

-- Clear all blanks the box itself: a focused box is left alone by UI.ReconcileSearchBox.
function Controller:_wireFilters(rootFrame)
    local onClick = HDG.UI.OnClick
    HDG.UI.WireSearchBox(rootFrame, SEARCH_BOX, VIEW, "searchQuery")
    onClick(rootFrame, "reputationsListPanel.filtersBtn", function()
        CH.Mechanics.SetUITransientView(VIEW, "menusOpen", not _read("reputations.menusOpen"))
    end)
    HDG.UI.W(rootFrame, "reputationsListPanel.filtersBtn"):SetLinkTarget(rootFrame.panels.reputationsBarPanel)
    for id, action in pairs(TICKS) do
        onClick(rootFrame, "reputationsListPanel." .. id, function() _dispatch(action) end)
    end
    onClick(rootFrame, "reputationsListPanel.resetFilters", function()
        _dispatch("REP_CLEAR_FILTERS", {})
        HDG.UI.W(rootFrame, SEARCH_BOX):SetText("")
    end)
end

-- ===== The list ===============================================================

local function _isPicked(ed, rep) return rep ~= nil and ed.key == _read("reputations.selectedRow") end

function Controller:_wireList(rootFrame)
    local list = HDG.UI.W(rootFrame, "reputationsListPanel.repList")
    list:WireStoreSelectionSync("session.ui.reputations.selected", _isPicked)
    HDG.UI.WireArrowKeys(list, function(dir)
        local picked = _read("reputations.selectedRow")
        local next = HDG.ListWalk.Step(_read("reputations.listRows"), dir, function(ed) return picked ~= nil and ed.key == picked end)
        if next then Rows.PickRep(next) end   -- exception(nullable): an empty list has no next
    end)
end

-- ===== The page's buttons =====================================================

-- Off the active list, whichever vendor each was added from.
local function _takeOffList(itemIDs)
    local wanted, entries = {}, {}
    for _, id in ipairs(itemIDs) do wanted[id] = true end
    for _, entry in ipairs(_read("shopping.activeList").items) do
        if wanted[entry.itemID] then entries[#entries + 1] = entry end
    end
    for _, entry in ipairs(entries) do _dispatch("SHOPPING_ITEM_REMOVE", { itemID = entry.itemID, npcID = entry.npcID }) end
end
local function _onListAll()
    local toBuy = _read("reputations.toBuy")
    if toBuy.allListed then return _takeOffList(toBuy.ids) end
    CH.Mechanics.AddAllToShoppingList(toBuy.ids, "reputations")
end
local function _listTip()
    local toBuy = _read("reputations.toBuy")
    local key = #toBuy.ids == 0 and "REP_LIST_NONE_TIP" or toBuy.allListed and "REP_LISTED_TIP" or "REP_LIST_TIP"
    return { title = _text("REP_LIST_NONE"), body = _text(key), anchor = "ANCHOR_BOTTOM" }
end
local function _onAdd()
    local itemID, vendor = _read("reputations.item").itemID, _read("reputations.vendor")
    if _read("reputations.isListed") then return _takeOffList({ itemID }) end
    CH.Mechanics.AddToShoppingList(itemID, vendor and vendor.npcID, "reputations")   -- exception(nullable): a decor whose vendor the catalog doesn't name
end

-- Every decor of it, picked in Decor; one alone is shown there.
local function _onShowInDecor()
    local rows = {}
    for _, item in ipairs(_read("reputations.subject").rep.items) do
        if item.kind == "decor" then rows[#rows + 1] = { itemID = item.itemID, variantKey = item.itemID .. ":base" } end
    end
    CH.Mechanics.JumpToDecor(rows[1].itemID)
    if #rows == 1 then return end
    _dispatch("DECOR_PICK", { op = "set", rows = rows, focus = rows[1].variantKey, anchor = rows[1].variantKey })
end

local function _onMap()
    local v = _read("reputations.vendor")
    HDG.Waypoints:ShowOnMap(v.mapID, v.x, v.y, v.name, nil, _read("reputations.isRecipe") and "recipe" or nil)
end
local function _onVendor()
    local v = _read("reputations.vendor")
    CH.Mechanics.JumpToVendor(v.npcID, v.name, v.zone)
end
local function _navTip(key)
    return function()
        local v = _read("reputations.vendor")
        return v and HDG.TooltipRecipes.VendorNavTip(v, key)   -- exception(nullable): a decor whose vendor the catalog doesn't name
    end
end
local function _vendorTip()
    if not _read("reputations.canOpenVendor") then
        return { title = _text("REP_SHOP_NONE_TITLE"), body = _text("REP_SHOP_NONE_BODY"), anchor = "ANCHOR_TOP" }
    end
    return { title = _text("TIP_VENDOR_JUMP_TITLE"), body = _text("REP_SHOP_TIP"):format(_read("reputations.vendor").name), anchor = "ANCHOR_TOP" }
end
local function _toggleFold() _dispatch("REP_TOGGLE_PICK") end

local PAGE_CLICKS = {
    ["reputationsListPanel.mapAllBtn"]      = function() HDG.Waypoints:MapAll(_read("reputations.mapPlaces")) end,
    ["reputationsListPanel.clearPinsBtn"]   = function() HDG.Waypoints:ClearAllMapPins() end,
    ["reputationsPagePanel.listBtn"]        = _onListAll,
    ["reputationsPagePanel.showInDecorBtn"] = _onShowInDecor,
    ["reputationsPickPanel.hideBtn"]        = _toggleFold,
    ["reputationsPickPanel.showBtn"]        = _toggleFold,
    ["reputationsPickPanel.waypointBtn"]    = function() HDG.UI.WaypointToVendor(_read("reputations.vendor")) end,
    ["reputationsPickPanel.mapBtn"]         = _onMap,
    ["reputationsPickPanel.vendorBtn"]      = _onVendor,
    ["reputationsPickPanel.addBtn"]         = _onAdd,
    ["reputationsPickPanel.recipeBtn"]      = function() CH.Mechanics.JumpToRecipe(_read("reputations.item").itemID) end,
}
local PAGE_TIPS = {
    ["reputationsPagePanel.listBtn"]     = _listTip,
    ["reputationsPickPanel.waypointBtn"] = _navTip("VENDOR_WAY_TIP"),
    ["reputationsPickPanel.mapBtn"]      = _navTip("VENDOR_MAP_TIP"),
    ["reputationsPickPanel.vendorBtn"]   = _vendorTip,
}

-- The game's own switch, in its own words (the Reputation panel's label and tip).
function Controller:_wireWatch(rootFrame)
    local watch = HDG.UI.W(rootFrame, "reputationsBoxPanel.watch")
    HDG.UI.OnClick(rootFrame, "reputationsBoxPanel.watch", function()
        HDG.RepObserver:SetWatched(_read("reputations.subject").rep.factionID, not _read("reputations.isWatched"))
    end)
    HDG.TooltipEngine:Attach(watch, { title = _G.SHOW_FACTION_ON_MAINSCREEN, body = _G.REPUTATION_SHOW_AS_XP, anchor = "ANCHOR_TOP" })
end

function Controller:_wirePage(rootFrame)
    for id, onClick in pairs(PAGE_CLICKS) do HDG.UI.OnClick(rootFrame, id, onClick) end
    for id, tip in pairs(PAGE_TIPS) do HDG.TooltipEngine:Attach(HDG.UI.W(rootFrame, id), tip) end
end

function Controller:Wire(rootFrame)
    self:_wireFilters(rootFrame)
    self:_wireList(rootFrame)
    self:_wirePage(rootFrame)
    self:_wireWatch(rootFrame)
end

-- ===== Refresh ================================================================

-- What is picked if it is listed, else the list's first row, whatever group that is in. With
-- every group folded, the first by name.
local function _toPick(listed, picked, rows)
    for _, rep in ipairs(listed) do
        if rep.key == picked then return nil end
    end
    for _, ed in ipairs(rows) do
        if ed.kind == "rep" then return ed end
    end
    return listed[1] and { rep = listed[1].key }   -- exception(nullable): nothing fits
end

function Controller:Refresh(rootFrame, _ctx)
    if _autoSelectPending then
        _autoSelectPending = false
        return
    end
    local ui = HDG.Store:GetState().session.ui.reputations
    HDG.UI.ReconcileSearchBox(rootFrame, SEARCH_BOX, ui.searchQuery)
    local pick = _toPick(_read("reputations.filtered"), ui.selected, _read("reputations.listRows"))
    if not pick then return end
    _autoSelectPending = true
    Rows.PickRep(pick)
end

HDG.Controllers:Register("reputations", Controller)
