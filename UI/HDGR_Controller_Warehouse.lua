-- HDG.WarehouseController
-- ============================================================================
-- The Warehouse's controller: Lumber | Materials, the filters, the two lists' selection and
-- keys, and the page's one button. What it draws is HDGR_Controller_WarehouseRows.lua's
-- (HDG.WarehouseRowActs) and, the decor, HDGR_Controller_DecorTiles.lua's.

HDG = HDG or {}
HDG.WarehouseController = HDG.WarehouseController or {}
local Controller = HDG.WarehouseController
local Acts = HDG.WarehouseRowActs

local SEARCH_BOX = "warehouseSidePanel.search"

local function _read(name) return HDG.Selectors:Call(name, HDG.Store:GetState(), {}) end
local function _dispatch(name, payload) HDG.ControllerHelpers.Mechanics.DispatchNamed(name, payload) end

function Controller:_wireFilters(rootFrame)
    local onClick = HDG.UI.OnClick
    for _, panel in ipairs({ "warehouseLumberPanel", "warehouseSidePanel" }) do
        for _, mode in ipairs({ "lumber", "materials" }) do
            onClick(rootFrame, panel .. ".mode_" .. mode, function() Acts.Pick("mode", mode) end)
        end
    end
    onClick(rootFrame, "warehouseLumberPanel.autoShow", function() _dispatch("LUMBER_AUTOSHOW_TOGGLE") end)
    for _, key in ipairs({ "onHand", "queueNeeds" }) do
        onClick(rootFrame, "warehouseSidePanel." .. key, function() _dispatch("WAREHOUSE_TOGGLE", { key = key }) end)
    end
    HDG.UI.WireTextChanged(HDG.UI.W(rootFrame, SEARCH_BOX), function(text) _dispatch("WAREHOUSE_SET_SEARCH", { query = text }) end)
    -- The box itself is blanked too: a focused one keeps what is typed in it.
    local function clearAll()
        _dispatch("WAREHOUSE_CLEAR_FILTERS")
        HDG.UI.W(rootFrame, SEARCH_BOX):SetText("")
    end
    onClick(rootFrame, "warehouseSidePanel.resetFilters", clearAll)
    onClick(rootFrame, "warehouseSidePanel.blankClearBtn", clearAll)
end

-- ===== The two lists ==========================================================

local function _isLumber(ed, itemID) return ed.itemID == itemID end
-- The page falls back to another material when the picked one is not listed, so it is asked.
local function _isShown(ed)
    local m = _read("warehouse.material")
    return m ~= false and ed.itemID == m.itemID
end

-- The arrow keys go from row to row.
local function _stepper(rows, isPicked, key)
    return function(dir)
        local next = HDG.ListWalk.Step(_read(rows), dir, isPicked)
        if next then Acts.Pick(key, next.itemID) end   -- exception(nullable): nothing is listed
    end
end

function Controller:_wireLists(rootFrame)
    local lumber, materials = HDG.UI.W(rootFrame, "warehouseLumberPanel.list"), HDG.UI.W(rootFrame, "warehouseSidePanel.list")
    lumber:WireStoreSelectionSync("session.ui.warehouse.lumberID", _isLumber)
    materials:WireStoreSelectionSync("session.ui.warehouse.materialID", _isShown)
    HDG.UI.WireArrowKeys(lumber, _stepper("warehouse.lumberRows", function(ed) return ed.itemID == _read("warehouse.lumberID") end, "lumberID"))
    HDG.UI.WireArrowKeys(materials, _stepper("warehouse.materialRows", _isShown, "materialID"))
end

function Controller:Wire(rootFrame)
    self:_wireFilters(rootFrame)
    self:_wireLists(rootFrame)
    HDG.UI.OnClick(rootFrame, "warehousePagePanel.searchBtn", function()
        local m = _read("warehouse.material")
        HDG.UI.LinkMaterial(m.itemID, m.name)
    end)
end

function Controller:Refresh(_rootFrame, _ctx) end   -- every part of the screen is bound

HDG.Controllers:Register("warehouse", Controller)
