-- HDGR_StyleDialogs.lua
-- ============================================================================
-- What the buttons of the Styles tab ask before they act: the prompts for a new style, a
-- category and a delete, and the two menus that file styles into categories. One of each,
-- for the browse page's shelves, an opened set and the Style Curator.

HDG = HDG or {}
HDG.StyleDialogs = HDG.StyleDialogs or {}
local Dialogs = HDG.StyleDialogs

local function _text(key) return HDG.Locale:Get(key) end
local function _dispatch(name, payload)
    HDG.Store:Dispatch({ type = HDG.Constants.ACTIONS[name], payload = payload })
end

-- ===== A set =================================================================

function Dialogs.NewStyle()
    HDG.UI.Confirm({
        id         = "HDGR_NEW_STYLE",
        text       = "Name the new style:",
        accept     = "Create",
        cancel     = "Cancel",
        input      = true,
        maxLetters = 64,
        onAccept   = function(value)
            local name = HDG.Format.Trim(value)
            if name == "" then return end
            _dispatch("STYLES_CREATE_STYLE", { displayName = name })
            HDG.Log:Info("styles_action", "Created style: " .. name)
        end,
    })
end

-- The set as a code to give away.
function Dialogs.Export(collectionID)
    HDG.UI:CopyDialog():Open("Export Style", HDG.StyleResolve.ShareCode(collectionID, HDG.Store:GetState()))
end

-- Delete-confirm copy keyed by id prefix. "style:" returns decor to Unassigned;
-- other types just remove the entry.
local _DELETE_NOUN = {
    style      = "style",
    smartset   = "Smart Set",
    vsl        = "shopping list",
    snapshot   = "snapshot",
    concept    = "room concept",
    collection = "collection",
}
-- Returns dialog id + text. The id carries the noun because UI.Confirm memoizes
-- a dialog's text per id: one id for every kind meant the first kind deleted in
-- a session set the wording for all of them ("Delete style ...? Items return to
-- Unassigned." on a shopping list). Found 2026-09-11.
local function _deleteConfirm(id)
    local prefix = type(id) == "string" and id:match("^(%w+):") or nil
    local noun   = _DELETE_NOUN[prefix] or "collection"
    local dialogID = "HDGR_DELETE_STYLE_" .. string.upper(prefix or "collection")
    if prefix == "style" then
        return dialogID, 'Delete ' .. noun .. ' "%s"? Items return to Unassigned.'
    end
    return dialogID, 'Delete ' .. noun .. ' "%s"?'
end

-- One function for every delete: the dialogs are kept per noun, with the first caller's
-- handler in them.
local function _dispatchDelete(_, collectionID)
    _dispatch("STYLES_DELETE_STYLE", { collectionID = collectionID })
end

function Dialogs.Delete(collectionID, displayName)
    local dialogID, text = _deleteConfirm(collectionID)
    HDG.UI.Confirm({
        id       = dialogID,
        text     = text,
        textArg1 = displayName,
        accept   = "Delete",
        cancel   = "Cancel",
        data     = collectionID,
        onAccept = _dispatchDelete,
    })
end

-- Everything standing in the player's houses, kept as a set.
function Dialogs.SaveSnapshot()
    -- numPlaced > 0 over the catalog is the only taint-safe way to all placed decor
    -- (GetAllPlacedDecor and the editor hooks taint).
    local items = {}
    HDG.HousingCatalogObserver:IterateRows(function(itemID, row)
        if (row.numPlaced or 0) > 0 then items[#items + 1] = itemID end  -- exception(boundary): catalog struct field sparse
    end)
    if #items == 0 then
        HDG.Log:Warn("styles_action", "Save Placed Decor: nothing placed (or catalog not ready)")
        return
    end
    local ts = HDG.ControllerHelpers.Mechanics.Now()
    _dispatch("STYLES_SNAPSHOT_PLACED", { items = items, takenAt = ts, displayName = "Placed Decor - " .. _G.date("%b %d %H:%M", ts) })
    HDG.Log:Info("styles_action", "Saved placed-decor snapshot (" .. #items .. " items)")
end

-- ===== A category ============================================================

function Dialogs.NewCategory()
    HDG.UI.Confirm({
        id         = "HDGR_NEW_CATEGORY",
        text       = _text("STY_LANDING_POPUP_NEW"),
        accept     = _text("STY_LANDING_CREATE"),
        cancel     = _text("STY_LANDING_CANCEL"),
        input      = true,
        maxLetters = 40,
        onAccept   = function(value)
            local name = HDG.Format.Trim(value)
            if name ~= "" then _dispatch("STYLE_CATEGORY_CREATE", { name = name }) end
        end,
    })
end

function Dialogs.RenameCategory(categoryID, name)
    HDG.UI.Confirm({
        id         = "HDGR_RENAME_CATEGORY",
        text       = _text("STY_LANDING_POPUP_RENAME"),
        textArg1   = name,
        accept     = _text("STY_LANDING_RENAME"),
        cancel     = _text("STY_LANDING_CANCEL"),
        input      = true,
        maxLetters = 40,
        data       = { categoryID = categoryID, prefill = name },
        onAccept   = function(value, data)
            local new = HDG.Format.Trim(value)
            if new ~= "" then _dispatch("STYLE_CATEGORY_RENAME", { categoryID = data.categoryID, name = new }) end
        end,
    })
end

-- Two ids: UI.Confirm keeps a dialog's text from its first use, and an empty category is
-- worded differently.
function Dialogs.DeleteCategory(categoryID, name, count)
    HDG.UI.Confirm({
        id       = count == 0 and "HDGR_DELETE_CATEGORY_EMPTY" or "HDGR_DELETE_CATEGORY",
        text     = _text(count == 0 and "STY_LANDING_POPUP_DELETE_EMPTY" or "STY_LANDING_POPUP_DELETE"),
        textArg1 = name,
        textArg2 = count == 1 and _text("STY_LANDING_ITS_ONE_STYLE") or _text("STY_LANDING_ITS_N_STYLES_FMT"):format(count),
        accept   = _text("STY_LANDING_DELETE"),
        cancel   = _text("STY_LANDING_CANCEL"),
        data     = { categoryID = categoryID },
        onAccept = function(_, data) _dispatch("STYLE_CATEGORY_DELETE", { categoryID = data.categoryID }) end,
    })
end

-- ===== Filing styles into categories =========================================

-- A: per-style radio menu. The ONLY place a style moves between categories or
-- leaves one. "New category..." creates and files in a single dispatch.
function Dialogs.FileInto(anchor, collectionID, displayName, currentCategoryID)
    local A = HDG.Constants.ACTIONS
    local state = HDG.Store:GetState()
    local choices = HDG.Selectors:Call("styles.landing.categoryChoices", state, {})
    local items = { { isTitle = true, text = HDG.Locale:Get("STY_LANDING_FILE_INTO") } }
    for _, c in ipairs(choices) do
        local catID = c.id
        items[#items + 1] = { kind = "radio", text = c.name, value = catID,
            selected = (currentCategoryID == catID),
            callback = function()
                HDG.Store:Dispatch({ type = A.STYLE_SET_CATEGORY,
                    payload = { collectionID = collectionID, categoryID = catID } })
            end }
    end
    items[#items + 1] = { kind = "radio", text = HDG.Locale:Get("STY_LANDING_NO_CATEGORY"), value = "",
        selected = (currentCategoryID == nil),
        callback = function()
            HDG.Store:Dispatch({ type = A.STYLE_SET_CATEGORY,
                payload = { collectionID = collectionID, categoryID = nil } })
        end }
    items[#items + 1] = { isDivider = true }
    items[#items + 1] = { text = HDG.Locale:Get("STY_LANDING_NEW_CATEGORY_MENU"), callback = function()
        HDG.UI.Confirm({
            id         = "HDGR_NEW_CATEGORY_FILE",
            text       = HDG.Locale:Get("STY_LANDING_POPUP_NEW_FILE"),
            textArg1   = displayName,
            accept     = HDG.Locale:Get("STY_LANDING_CREATE"),
            cancel     = HDG.Locale:Get("STY_LANDING_CANCEL"),
            input      = true,
            maxLetters = 40,
            data       = { fileStyleID = collectionID },
            onAccept   = function(value, data)
                local name = HDG.Format.Trim(value)
                if name == "" then return end
                HDG.Store:Dispatch({ type = A.STYLE_CATEGORY_CREATE,
                    payload = { name = name, fileStyleID = data.fileStyleID } })
            end,
        })
    end }
    HDG.UI.ShowMenu(anchor, items)
end

-- B: per-category checkbox menu over the styles NOT in any category (list fixed
-- at open time). Tick = filed now; untick before closing = unfiled. The poll
-- reads the live record, not the loose list, or every tick would bounce back.
function Dialogs.AddStyles(anchor, categoryID, categoryName)
    local A = HDG.Constants.ACTIONS
    local state = HDG.Store:GetState()
    local loose = HDG.Selectors:Call("styles.landing.looseStyles", state, {})
    local countLine = string.format(HDG.Locale:Get("STY_LANDING_LOOSE_COUNT_FMT"), #loose)
    if #loose > 20 then countLine = countLine .. HDG.Locale:Get("STY_LANDING_SCROLLS_HINT") end
    local items = {
        { isTitle = true, text = string.format(HDG.Locale:Get("STY_LANDING_ADD_TO_FMT"), categoryName) },
        { isTitle = true, text = countLine },
    }
    for _, s in ipairs(loose) do
        local id = s.collectionID
        items[#items + 1] = { kind = "checkbox", text = s.displayName,
            isSelected = function()
                return HDG.Store:GetState().account.collections[id].categoryID == categoryID
            end,
            callback = function()
                local filedHere = HDG.Store:GetState().account.collections[id].categoryID == categoryID
                HDG.Store:Dispatch({ type = A.STYLE_SET_CATEGORY,
                    payload = { collectionID = id, categoryID = (not filedHere) and categoryID or nil } })
            end }
    end
    HDG.UI.ShowMenu(anchor, items)
end

