-- HDG.Controllers Styles
-- ============================================================================
-- Row factories + controller wiring for stylesPanel's pages (Curator, Smart Set builder,
-- Import, Export). Browse is HDGR_Controller_StylesShelves.lua, an opened set
-- HDGR_Controller_StylesOpen.lua, the prompts all of them share HDGR_StyleDialogs.lua.

HDG = HDG or {}
HDG.Controllers = HDG.Controllers or {}

-- Shared name-only tooltip def for pooled CardGrid tiles (reads the per-init
-- self._tooltipName stamp). Shown from WITHIN OnEnter (re-wired every init) -- NOT
-- via TooltipEngine:Attach, whose once-installed HookScript gets clobbered by the
-- per-init OnEnter SetScript on pooled re-acquire (the stale-tooltip class).
local function _stylesNameTipDef(self_)
    local n = self_._tooltipName
    return n and { title = n } or nil
end

-- ===== Row factory: stylesCuratorTargetRow ==================================
-- "FILE INTO" target list row: displayName + count. Also renders the inline
-- actions sub-row (kind = "stylesCuratorTargetActionsRow" -- Rename/Dup/Delete)
-- injected by the selector after the selected target.
local function _buildActionsRowChildren(row)
    if row._actionsBuilt then return end
    row._actionsBuilt = true
    local function mkBtn(text, order)
        local b = HDG.UI:Button(row, text, "small")
        if b and b.SetHeight then b:SetHeight(18) end
        if b and b.SetPoint then
            local frac = (order - 1) / 3
            b:ClearAllPoints()
            b:SetPoint("TOPLEFT",  row, "TOPLEFT",  2 + frac * (row:GetWidth() - 6), 0)
            b:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 2 + frac * (row:GetWidth() - 6), 0)
            b:SetWidth(math.max(40, (row:GetWidth() - 8) / 3))
        end
        return b
    end
    row._btnRename    = mkBtn("Rename", 1)
    row._btnDuplicate = mkBtn("Duplicate", 2)
    row._btnDelete    = mkBtn("Delete", 3)
end

local function _hideActions(row)
    if row._btnRename    then row._btnRename:Hide()    end
    if row._btnDuplicate then row._btnDuplicate:Hide() end
    if row._btnDelete    then row._btnDelete:Hide()    end
end

-- Click closures: rebuilt per Configure so pooled rows track the current target.
local function _onRenameClick(targetID, displayName)
    return function()
        HDG.UI.Confirm({
            id         = "HDGR_RENAME_STYLE",
            text       = 'Rename style "%s":',
            textArg1   = displayName,
            accept     = "Rename",
            cancel     = "Cancel",
            input      = true,
            maxLetters = 64,
            -- prefill: the box opens on the current name (UI.Confirm's OnShow reads
            -- data.prefill); a bare id here left it empty, unlike the category rename.
            data       = { collectionID = targetID, prefill = displayName },
            onAccept   = function(value, data)
                local name = HDG.Format.Trim(value)
                if name == "" then return end
                HDG.Store:Dispatch({
                    type    = HDG.Constants.ACTIONS.STYLES_RENAME_STYLE,
                    payload = { collectionID = data.collectionID, displayName = name },
                })
            end,
        })
    end
end

local function _onDuplicateClick(targetID)
    return function()
        HDG.Store:Dispatch({
            type    = HDG.Constants.ACTIONS.STYLES_DUPLICATE_STYLE,
            payload = { collectionID = targetID },
        })
    end
end

local function _onDeleteClick(targetID, displayName)
    return function() HDG.StyleDialogs.Delete(targetID, displayName) end
end

local function _onSelectTargetClick(targetID)
    return function()
        if not targetID then return end
        HDG.Store:Dispatch({
            type    = HDG.Constants.ACTIONS.STYLES_CURATOR_SELECT_TARGET,
            payload = { targetID = targetID },
        })
    end
end

-- Reanchor one action button; hoisted out of Configure to avoid per-Configure closure.
local function _reanchorActionBtn(row, btn, order)
    if not (btn and btn.SetPoint) then return end
    local w = row:GetWidth() or 200  -- exception(boundary): frame geometry nil before first layout
    local frac = (order - 1) / 3
    btn:ClearAllPoints()
    btn:SetPoint("TOPLEFT",    row, "TOPLEFT",    2 + frac * (w - 6), 0)
    btn:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 2 + frac * (w - 6), 0)
    btn:SetWidth(math.max(40, (w - 8) / 3))
end

-- Actions sub-row: 3 inline buttons (Rename/Dup/Delete), hides name/count.
local function _configureActionsRow(row, ed)
    _hideActions(row)
    _buildActionsRowChildren(row)
    _reanchorActionBtn(row, row._btnRename,    1)
    _reanchorActionBtn(row, row._btnDuplicate, 2)
    _reanchorActionBtn(row, row._btnDelete,    3)
    if row._btnRename    then row._btnRename:Show()    end
    if row._btnDuplicate then row._btnDuplicate:Show() end
    if row._btnDelete    then row._btnDelete:Show()    end
    if row._nameFs  then row._nameFs:SetText("")  end
    HDG.UI.ClearRowText(row, "_countFs")
    HDG.Theme:Register(row, "RowChrome", { selected = false })
    row:SetHeight(22)
    row:SetScript("OnClick", nil)
    local targetID    = ed.collectionID
    local displayName = ed.displayName or "?"
    if row._btnRename and row._btnRename.SetScript then
        row._btnRename:SetScript("OnClick", _onRenameClick(targetID, displayName))
    end
    if row._btnDuplicate and row._btnDuplicate.SetScript then
        row._btnDuplicate:SetScript("OnClick", _onDuplicateClick(targetID))
    end
    if row._btnDelete and row._btnDelete.SetScript then
        row._btnDelete:SetScript("OnClick", _onDeleteClick(targetID, displayName))
    end
end

-- First-paint: name + count. Idempotent via RowFirstPaint sentinel.
local function _layoutTargetRow(row)
    HDG.UI:RowFirstPaint(row, "_stylesCuratorTargetLaidOut", function()
        local name = HDG.UI.RowText(row, "body", "Text", "LEFT")
        name:SetPoint("LEFT",  row, "LEFT",  6, 0)
        name:SetPoint("RIGHT", row, "RIGHT", -32, 0)
        row._nameFs = name
        local count = HDG.UI.RowText(row, "small", "TextDim", "RIGHT")
        count:SetPoint("RIGHT", row, "RIGHT", -6, 0)
        row._countFs = count
    end)
end

-- Default target row: empty-state placeholder OR selectable target.
local function _configureTargetRow(row, ed, template)
    _layoutTargetRow(row)
    _hideActions(row)
    if ed.empty then
        HDG.Theme:Register(row._nameFs, "TextDim")
        row._nameFs:SetText(ed.label or "No styles yet")
        row._countFs:SetText("")
        HDG.Theme:Register(row, "RowWoodBeam", { alpha = 0.4 })  -- scheme-invariant: register first
        HDG.Theme:Register(row, "RowChrome",    { selected = false })  -- scheme-dependent: must win the registry
        row:SetHeight((template.height or 20) * 2)
        row:SetScript("OnClick", nil)
        return
    end
    HDG.Theme:Register(row._nameFs, "Text")
    row._nameFs:SetText(ed.displayName or "?")
    row._countFs:SetText(tostring(ed.count or 0))
    HDG.Theme:Register(row, "RowWoodBeam", { alpha = 0.4 })  -- scheme-invariant: register first
    HDG.Theme:Register(row, "RowChrome",    { selected = ed.isSelected == true })  -- scheme-dependent: must win the registry
    row:SetHeight(template.height)
    row:RegisterForClicks("LeftButtonUp")
    row:SetScript("OnClick", _onSelectTargetClick(ed.collectionID))
end

local function _curatorTargetRowFactory(template)
    return {
        Configure = function(row, ed)
            if ed.kind == "stylesCuratorTargetActionsRow" then
                _configureActionsRow(row, ed)
            else
                _configureTargetRow(row, ed, template)
            end
        end,
        Reset = function(row)
            row:SetScript("OnClick", nil)
            if row._nameFs  then row._nameFs:SetText("")  end
            HDG.UI.ClearRowText(row, "_countFs")
            _hideActions(row)
        end,
    }
end

HDG.Rows:Register("stylesCuratorTargetRow", {
    font    = "body",
    height  = 20,
    factory = _curatorTargetRowFactory,
    key     = function(ed)
        -- Disambiguate target rows vs the injected actions sub-row so
        -- pooling doesn't collide on the same collectionID (both rows
        -- share collectionID for the selected target).
        local prefix = (ed and ed.kind == "stylesCuratorTargetActionsRow")
            and "tgt-act:" or "tgt:"
        return prefix .. tostring(ed and ed.collectionID or "?")
    end,
})

-- ===== Cell kinds: Curator chip strips (FlowContainer) ====================
-- Icon-only cells (atlas already state-resolved by the selector). Name + count
-- live in the hover tooltip. Category + subcategory cells share one factory.
local function _iconCellLabel(item)
    return item.atlas and ("|A:" .. item.atlas .. ":32:32|a") or item.name
end
local function _registerCuratorIconCell(cellName, actionType, payloadKey)
    HDG.ChipStrip:RegisterCellKind(cellName, {
        constructor = function(parent, cfg)
            return HDG.ChipStrip:IconChipConstructor(parent, cfg)
        end,
        binder = function(chip, item, cfg)
            if not item then
                chip:Hide()
                chip:SetScript("OnClick", nil)
                -- Do NOT clear OnEnter/OnLeave: the chip is hidden (no hover), and
                -- clearing them would clobber TooltipEngine:Attach's once-installed
                -- HookScript -> no tooltip after the chip is re-shown (pooled).
                return
            end
            chip:Show()
            chip:SetText(_iconCellLabel(item))  -- atlas glyph IS the cell; _active suffix IS the selection indicator
            if chip.SetScript then  -- exception(false-positive): Frame always has SetScript; mock-fidelity guard
                chip:RegisterForClicks("LeftButtonUp")
                -- isAll clears to nil. Must be a real branch, not `isAll and nil or id`
                -- (Lua 5.1: nil or id returns id; id is 0 = Uncategorized bucket).
                local id; if not item.isAll then id = item.id end
                local itemName, count = item.name, item.count
                chip:SetScript("OnClick", function()
                    HDG.Store:Dispatch({ type = actionType, payload = { [payloadKey] = id } })
                end)
                chip._tooltipName  = itemName
                chip._tooltipCount = count
                HDG.TooltipEngine:Attach(chip, function(self)
                    local n = self._tooltipName
                    if not n then return nil end
                    local c = self._tooltipCount
                    local def = { anchor = "ANCHOR_TOP", title = n }
                    if c then def.extraLines = { { text = c .. " items", r = 0.7, g = 0.7, b = 0.7 } } end
                    return def
                end)
            end
        end,
        sizer = function(item, cfg)
            return HDG.ChipStrip:DefaultChipSizer({ label = _iconCellLabel(item) }, cfg)
        end,
    })
end
_registerCuratorIconCell("curatorCategoryIcon",
    HDG.Constants.ACTIONS.STYLES_CURATOR_SET_CATEGORY, "categoryID")
_registerCuratorIconCell("curatorSubcategoryIcon",
    HDG.Constants.ACTIONS.STYLES_CURATOR_SET_SUBCATEGORY, "subcategoryID")

-- ===== Cell kind: stylesCuratorTile =========================================
-- Icon-only multi-select tile inside HDG.CardGrid.
-- Rich hover tooltip (name + Indoor/Outdoor + Stored/Placed), mirroring
-- acqVendorItemTile. Module-level def + per-init self._tip* stamps: Attach hooks
-- OnEnter once, so a per-acquire closure capturing locals would freeze on a
-- pooled cell's first item (the 2026-06-06 vendor-tile stale-tooltip class).
local function _curatorTileDef(self_)
    if not self_._tipName then return nil end   -- exception(nullable): cell not yet painted
    local th = HDG.Theme:GetColor("text.heading")
    local lines = { { text = self_._tipName, r = th.r, g = th.g, b = th.b } }
    -- Plain strings draw tooltip white: these are read, not hints, so never dim.
    if self_._tipPlace ~= "" then lines[#lines+1] = self_._tipPlace end
    lines[#lines+1] = "Stored: " .. self_._tipStored
    lines[#lines+1] = "Placed: " .. self_._tipPlaced
    return { anchor = "ANCHOR_RIGHT", extraLines = lines }
end

HDG.CardGrid:RegisterCellKind("stylesCuratorTile", {
    template = "Button",
    initFunc = function(cell, ed, cfg)
        HDG.CardGrid:EnsureDefaultAnatomy(cell, cfg)
        cell:Show()
        HDG.CardGrid:PaintIcon(cell, ed.iconTexture, ed.iconAtlas, ed.iconModel)
        HDG.CardGrid:PaintSelected(cell, ed.isSelected == true)
        HDG.CardGrid:PaintMemberBadge(cell, ed.memberCount)  -- set-membership count badge (TOPLEFT)
        -- Label hidden; TooltipEngine carries the name (tile is 80px square).
        if cell.label then cell.label:Hide() end
        cell:RegisterForClicks("LeftButtonUp")
        local itemID = ed.itemID
        local name   = ed.name
        cell:SetScript("OnClick", function()
            if not itemID then return end
            HDG.Store:Dispatch({
                type    = HDG.Constants.ACTIONS.STYLES_CURATOR_TOGGLE_SELECT,
                payload = { itemID = itemID },
            })
        end)
        -- Rich tooltip stamps (read by _curatorTileDef on hover). Indoor/Outdoor
        -- mirrors acqVendorItemTile's _placementLabel; stored/placed = live catalog.
        local indoor, outdoor = ed.isAllowedIndoors, ed.isAllowedOutdoors
        cell._tipName   = name
        cell._tipPlace  = (indoor and outdoor) and "Indoor / Outdoor"
                          or indoor and "Indoor" or outdoor and "Outdoor" or ""
        cell._tipStored = ed.numStored or 0
        cell._tipPlaced = ed.numPlaced or 0
        -- Show the tooltip from WITHIN OnEnter rather than TooltipEngine:Attach:
        -- this tile re-SetScripts OnEnter every init (hover-bg + CURATOR_HOVER
        -- dispatch), which clobbers the once-installed Attach HookScript on pooled
        -- re-acquire -> no tooltip. Doing it here is re-wired + fires every init.
        cell:SetScript("OnEnter", function(self_)
            if self_.hoverBg then self_.hoverBg:Show() end
            if itemID then
                HDG.Store:Dispatch({
                    type    = HDG.Constants.ACTIONS.STYLES_CURATOR_HOVER,
                    payload = { itemID = itemID },
                })
            end
            HDG.TooltipEngine:Show(self_, _curatorTileDef)
        end)
        cell:SetScript("OnLeave", function(self_)
            if self_.hoverBg then self_.hoverBg:Hide() end
            HDG.Store:Dispatch({
                type    = HDG.Constants.ACTIONS.STYLES_CURATOR_HOVER,
                payload = { itemID = nil },
            })
            HDG.TooltipEngine:Hide()
        end)
    end,
    resetFunc = function(_pool, cell)
        cell:SetScript("OnClick", nil)
        cell:SetScript("OnEnter", nil)
        cell:SetScript("OnLeave", nil)
        if cell.hoverBg then cell.hoverBg:Hide() end
    end,
})

-- ===== Row factory: stylesCuratorRecentRow ==================================
-- One line per Recent (Undo) entry. Click dispatches STYLES_CURATOR_UNDO_AT.
local function _wireRowChromeHover(row)
    row:SetScript("OnEnter", function(self_)
        local hover = self_._hdgrChrome and self_._hdgrChrome.hover
        if hover and hover.Show then hover:Show() end
    end)
    row:SetScript("OnLeave", function(self_)
        local hover = self_._hdgrChrome and self_._hdgrChrome.hover
        if hover and hover.Hide then hover:Hide() end
    end)
end

local function _layoutCuratorRecentRow(row)
    local label = HDG.UI.RowText(row, "caption", "Text", "LEFT")
    label:SetPoint("LEFT",  row, "LEFT",  6, 0)
    label:SetPoint("RIGHT", row, "RIGHT", -6, 0)
    row._labelFs = label
end

local function _paintCuratorRecentRow(row, ed)
    row._labelFs:SetText(ed.label or "")
end

-- Click undoes the curator action at this ordinal; hover chrome on top.
local function _wireCuratorRecentRow(row, ed)
    local ord = ed.ord
    row:SetScript("OnClick", function()
        if not ord then return end
        HDG.Store:Dispatch({
            type    = HDG.Constants.ACTIONS.STYLES_CURATOR_UNDO_AT,
            payload = { ord = ord },
        })
    end)
    _wireRowChromeHover(row)
end

HDG.Rows:Register("stylesCuratorRecentRow", {
    font    = "caption",   -- 10px (was "small" 11px) -- per Vamoose
    height  = 14,          -- tighter row to match smaller font (was 16)
    factory = HDG.UI.MakeRowFactory({
        layout     = _layoutCuratorRecentRow,
        paint      = _paintCuratorRecentRow,
        laidOutTag = "_stylesCuratorRecentLaidOut",
        clicks     = "LeftButtonUp",
        wire       = _wireCuratorRecentRow,
        resetText  = { "_labelFs" },
        reset      = function(row)
            row:SetScript("OnEnter", nil)
            row:SetScript("OnLeave", nil)
        end,
    }),
    key     = function(ed) return "rec:" .. tostring(ed and ed.ord or "?") end,
})

-- ===== Row factory: stylesCuratorMembershipRow ==============================
-- One line per collection the hovered item belongs to.
local _layoutCuratorMembershipRow = _layoutCuratorRecentRow  -- hygiene A17: byte-identical layout

local function _paintCuratorMembershipRow(row, ed)
    -- Placeholder ("(unassigned)") dims; real memberships use Text.
    HDG.Theme:Register(row._labelFs, ed.isPlaceholder and "TextDim" or "Text")
    row._labelFs:SetText(ed.label or "")
end

HDG.Rows:Register("stylesCuratorMembershipRow", {
    font    = "caption",   -- 10px (was "small" 11px) -- match Recent rows for right-column consistency
    height  = 14,          -- tighter row to match smaller font (was 16)
    factory = HDG.UI.MakeRowFactory({
        layout     = _layoutCuratorMembershipRow,
        paint      = _paintCuratorMembershipRow,
        laidOutTag = "_stylesCuratorMembershipLaidOut",
        resetText  = { "_labelFs" },
    }),
    key     = function(ed)
        if not ed then return "?" end
        return "mem:" .. tostring(ed.collectionID or ed.label or "?")
    end,
})

-- ===== Row factories: Smart Set Builder =====================================
-- Lazy chrome: axis label (fill, body) + tag count (right, small).
local function _layoutSmartsetAxisRow(row)
    local label = HDG.UI.RowText(row, "body", "Text", "LEFT")
    label:SetPoint("LEFT",  row, "LEFT",  8, 0)
    label:SetPoint("RIGHT", row, "RIGHT", -28, 0)
    row._labelFs = label
    local count = HDG.UI.RowText(row, "small", "TextDim", "RIGHT")
    count:SetPoint("RIGHT", row, "RIGHT", -6, 0)
    row._countFs = count
end

local function _paintSmartsetAxisRow(row, ed)
    HDG.Theme:Register(row._labelFs, ed.isMine and "TextWarning" or "Text")   -- My Tags in the theme's gold
    row._labelFs:SetText(ed.label or ed.axis or "?")
    row._countFs:SetText(ed.tagCount and ed.tagCount > 0 and tostring(ed.tagCount) or "")
end

-- Click sets the active smart-set axis.
local function _wireSmartsetAxisRow(row, ed)
    local axis = ed.axis
    row:SetScript("OnClick", function()
        if not axis then return end
        HDG.Store:Dispatch({
            type    = HDG.Constants.ACTIONS.STYLES_SMARTSET_SET_AXIS,
            payload = { axis = axis },
        })
    end)
end

HDG.Rows:Register("stylesAxisRow", {
    font    = "body",
    height  = 22,
    factory = HDG.UI.MakeRowFactory({
        layout     = _layoutSmartsetAxisRow,
        paint      = _paintSmartsetAxisRow,
        laidOutTag = "_smartsetAxisLaidOut",
        selectedFn = function(ed) return ed.isActive end,
        clicks     = "LeftButtonUp",
        wire       = _wireSmartsetAxisRow,
        resetText  = { "_labelFs", "_countFs" },
    }),
    key     = function(ed) return "axis:" .. tostring(ed and ed.axis or "?") end,
})


-- Tag row: name + tally + affinity hint (green >=40% / red <=5% co-occurrence).
-- Click toggles signature membership. Bands are per-item, not per-tag.
local _AFFINITY_HIGH, _AFFINITY_LOW = 40, 5

-- Lazy chrome: label (fill) + count, both "small".
local function _layoutSmartsetTagRow(row)
    local label = HDG.UI.RowText(row, "small", "Text", "LEFT")
    label:SetPoint("LEFT",  row, "LEFT",  6, 0)
    label:SetPoint("RIGHT", row, "RIGHT", -28, 0)
    row._labelFs = label
    local count = HDG.UI.RowText(row, "small", "TextDim", "RIGHT")
    count:SetPoint("RIGHT", row, "RIGHT", -6, 0)
    row._countFs = count
end

-- Selected (signature) tags get the selected highlight; unselected tags colour
-- by affinity. affinityPct is optional (nil = insufficient data).
local function _paintSmartsetTagRow(row, ed)
    local selected = ed.severity ~= nil
    row._labelFs:SetText(ed.label)
    row._countFs:SetText(ed.count > 0 and tostring(ed.count) or "")
    local labelRole = "Text"
    if not selected then
        local pct = ed.affinityPct  -- exception(boundary): optional co-occurrence data
        if pct and pct >= _AFFINITY_HIGH then labelRole = "TextSuccess"
        elseif pct and pct <= _AFFINITY_LOW then labelRole = "TextError" end
    end
    HDG.Theme:Register(row._labelFs, labelRole)
end

-- Click toggles signature membership. axis threaded at refresh time.
local function _wireSmartsetTagRow(row, ed)
    local axis = ed._axis
    local tag  = ed.tag
    row:SetScript("OnClick", function()
        if not tag then return end
        HDG.Store:Dispatch({
            type    = HDG.Constants.ACTIONS.STYLES_SMARTSET_TOGGLE_TAG,
            payload = { axis = axis, tag = tag, severity = "signature" },
        })
    end)
end

HDG.Rows:Register("stylesTagRow", {
    font    = "small", height = 20,
    factory = HDG.UI.MakeRowFactory({
        layout     = _layoutSmartsetTagRow,
        paint      = _paintSmartsetTagRow,
        laidOutTag = "_smartsetTagLaidOut",
        selectedFn = function(ed) return ed.severity ~= nil end,
        clicks     = "LeftButtonUp",
        wire       = _wireSmartsetTagRow,
        resetText  = { "_labelFs", "_countFs" },
    }),
    key = function(ed) return "tag:" .. tostring(ed and (ed.tag or ed.label) or "?") end,
})

-- ===== Cell kind: stylesPreviewTile =========================================
-- SmartSet centre preview via CardGrid. Band stripe + click-through to the Decor browser.
-- The basket column was removed: a Smart Set is a
-- live facet query; the centre IS the result.
HDG.CardGrid:RegisterCellKind("stylesPreviewTile", {
    template = "Button",
    initFunc = function(cell, ed, cfg)
        HDG.CardGrid:EnsureDefaultAnatomy(cell, cfg)
        cell:Show()
        HDG.CardGrid:PaintIcon(cell, ed.iconTexture, ed.iconAtlas, ed.iconModel)
        HDG.CardGrid:PaintBand(cell, ed.band)
        if cell.label then cell.label:Hide() end
        cell:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        local itemID = ed.itemID
        local name   = ed.name
        cell:SetScript("OnClick", function(_, button)
            if not itemID then return end
            if button == "RightButton" then
                -- The window owns the menu: a tick can take this very tile out of the set.
                HDG.UI.ShowMyTagsMenu(_G.HDGR_MainFrame, { itemID })
                return
            end
            HDG.ControllerHelpers.Mechanics.JumpToDecor(itemID)
        end)
        cell._tooltipName = name
        cell:SetScript("OnEnter", function(self_)
            if self_.hoverBg then self_.hoverBg:Show() end
            HDG.TooltipEngine:Show(self_, _stylesNameTipDef)
        end)
        cell:SetScript("OnLeave", function(self_)
            if self_.hoverBg then self_.hoverBg:Hide() end
            HDG.TooltipEngine:Hide()
        end)
    end,
    resetFunc = function(_pool, cell)
        cell:SetScript("OnClick", nil)
        cell:SetScript("OnEnter", nil)
        cell:SetScript("OnLeave", nil)
        if cell.hoverBg then cell.hoverBg:Hide() end
    end,
})

-- ===== Row factory: stylesImportPreviewRow ==================================
-- One row per parsed itemID ("#id" tail, "unknown" for items not in the
-- catalog), or per tag of a Smart Set code (axis and severity tail, no icon).
local function _layoutImportPreviewRow(row)
    local icon = row:CreateTexture(nil, "OVERLAY")
    icon:SetSize(14, 14)
    icon:SetPoint("LEFT", row, "LEFT", 4, 0)
    row._iconTex = icon
    local name = HDG.UI.RowText(row, "small", "Text", "LEFT")
    name:SetPoint("LEFT",  icon, "RIGHT", 6, 0)
    name:SetPoint("RIGHT", row, "RIGHT", -64, 0)
    row._nameFs = name
    local tail = HDG.UI.RowText(row, "small", "TextDim", "RIGHT")
    tail:SetPoint("RIGHT", row, "RIGHT", -4, 0)
    row._tailFs = tail
end

-- Paint icon from ed.iconTexture (preferred) OR ed.iconAtlas; Hide() when
-- neither is set. Used by import-preview rows where the catalog data may
-- ship one form or the other.
local function _paintIconTextureOrAtlas(icon, ed)
    if not icon then return end
    if ed.iconTexture and icon.SetTexture then
        icon:SetTexture(ed.iconTexture)
        icon:Show()
    elseif ed.iconAtlas and icon.SetAtlas then
        icon:SetAtlas(ed.iconAtlas)
        icon:Show()
    else
        icon:SetTexture(nil)
        icon:Hide()
    end
end

local function _importPreviewRowFactory(template)
    return {
        Configure = function(row, ed)
            HDG.UI:RowFirstPaint(row, "_stylesImportPreviewLaidOut",
                function() _layoutImportPreviewRow(row) end)
            HDG.Theme:Register(row, "RowChrome", { selected = false })
            _paintIconTextureOrAtlas(row._iconTex, ed)
            row._nameFs:SetText(ed.name or "?")
            row._tailFs:SetText(ed.tail)
            row:SetHeight(template.height)
        end,
        Reset = function(row)
            if row._nameFs  then row._nameFs:SetText("") end
            if row._tailFs  then row._tailFs:SetText("") end
            if row._iconTex then row._iconTex:Hide()    end
        end,
    }
end

HDG.Rows:Register("stylesImportPreviewRow", {
    font    = "small", height = 18, factory = _importPreviewRowFactory,
    key = function(ed) return "imp:" .. ed.key end,   -- itemID, or "tag:<axis>:<tag>"
})

-- ===== Row factory: stylesExportSourceRow ===================================
-- "header" rows (group label + count, non-interactive) and "item" rows (name +
-- count hint, click -> STYLES_EXPORT_SELECT). Selection highlight via ed.isSelected.
local function _layoutExportSourceRow(row)
    local label = HDG.UI.RowText(row, "small", "Text", "LEFT")
    label:SetPoint("LEFT",  row, "LEFT", 10, 0)
    label:SetPoint("RIGHT", row, "RIGHT", -70, 0)
    row._exLabel = label
    local tail = HDG.UI.RowText(row, "small", "TextDim", "RIGHT")
    tail:SetPoint("RIGHT", row, "RIGHT", -8, 0)
    row._exTail = tail
end

local function _paintExportHeader(row, ed)
    HDG.UI.applyFontRole(row._exLabel, "subheading")
    row._exLabel:ClearAllPoints()
    row._exLabel:SetPoint("LEFT",  row, "LEFT", 8, 0)
    row._exLabel:SetPoint("RIGHT", row, "RIGHT", -64, 0)
    -- Accent-coloured label = the same distinction the landing headers use.
    row._exLabel:SetText(HDG.Theme:ColorCode("semantic.accent") .. ed.label .. "|r")
    row._exTail:SetText(ed.count and tostring(ed.count) or "")
    row:SetScript("OnClick", nil)
    row:EnableMouse(false)
    HDG.Theme:Register(row, "RowWoodBeam", { alpha = 0.7 })            -- scheme-invariant: register first
    HDG.Theme:Register(row, "RowChrome",   { selected = false })        -- scheme-dependent: must win
end

local function _paintExportItem(row, ed)
    HDG.UI.applyFontRole(row._exLabel, "small")
    row._exLabel:ClearAllPoints()
    row._exLabel:SetPoint("LEFT",  row, "LEFT", 22, 0)   -- indent under the group header
    row._exLabel:SetPoint("RIGHT", row, "RIGHT", -64, 0)
    row._exLabel:SetText(ed.name or "?")
    row._exTail:SetText(ed.countHint and (ed.countHint .. " items") or "")
    row:EnableMouse(true)
    row:RegisterForClicks("LeftButtonUp")
    row:SetScript("OnClick", function()
        HDG.Store:Dispatch({ type = HDG.Constants.ACTIONS.STYLES_EXPORT_SELECT, payload = { key = ed.key } })
    end)
    HDG.Theme:Register(row, "RowWoodBeam", { alpha = 0.2 })            -- scheme-invariant: register first
    HDG.Theme:Register(row, "RowChrome",   { selected = ed.isSelected == true })  -- scheme-dependent: must win
end

local function _exportSourceRowFactory(template)
    return {
        Configure = function(row, ed)
            HDG.UI:RowFirstPaint(row, "_stylesExportRowLaidOut", function() _layoutExportSourceRow(row) end)
            if ed.kind == "header" then _paintExportHeader(row, ed) else _paintExportItem(row, ed) end
            row:SetHeight(template.height)
        end,
        Reset = function(row)
            if row._exLabel then row._exLabel:SetText("") end  -- exception(nullable): fields absent until first layout
            if row._exTail  then row._exTail:SetText("")  end  -- exception(nullable): fields absent until first layout
            row:SetScript("OnClick", nil)
        end,
    }
end

HDG.Rows:Register("stylesExportSourceRow", {
    font = "small", height = 20, factory = _exportSourceRowFactory,
    key = function(ed) return "exp:" .. tostring(ed and (ed.key or ed.label) or "?") end,
})

-- ===== Export code generation ================================================
-- Controller-side: codecs + the catalog observer are non-store singletons, so
-- the export string can't be a selector. Routed by source-key prefix + format.
local function _exportNativeCode(key, st)
    if key == "collection" then
        local obs, items = HDG.HousingCatalogObserver, {}
        obs:RequestLoad("export-collection")
        obs:IterateRows(function(itemID, row)
            if row.decorID and obs:IsOwned(row) then
                items[#items + 1] = { itemID = itemID,
                    qty = (row.quantity or 0) + (row.remainingRedeemable or 0) + (row.numPlaced or 0) }  -- exception(boundary): catalog struct fields sparse
            end
        end)
        return HDG.ShoppingCodec.Encode({ name = "My Decor Collection", items = items, meta = { source = "hdg" } })
    end
    if key:match("^vsl:") then
        local list = st.account.vendorShoppingLists[key:sub(5)]  -- exception(nullable): stale UI key
        if not list then return "" end
        return HDG.ShoppingCodec.Encode(list)
    end
    if key:match("^set:") then
        local set = st.account.furnishingSets[key]  -- exception(nullable): stale UI key
        if not set then return "" end
        return HDG.Projects.CrateCodec.Encode({ name = set.name, decor = set.items })
    end
    if not HDG.StyleResolve.RecordFor(key, st) then return "" end  -- exception(nullable): stale UI key
    return HDG.StyleResolve.ShareCode(key, st)  -- style: / smartset: (its tags) / snapshot: / concept: / collection:
end

local function _exportCaption(fmt, key, count, st)
    local coll = HDG.StyleResolve.RecordFor(key, st)
    if coll and HDG.StyleResolve.SharesTags(coll) then return HDG.Locale:Get("STY_EXPORT_SMARTSET_HINT") end   -- exception(nullable): a furnishing set or the whole collection has no style record
    if fmt ~= "dd2" then return HDG.Locale:Get("STY_EXPORT_HDG_HINT") end
    if key == "collection"  then return string.format(HDG.Locale:Get("STY_EXPORT_DD2_COLLECTION"), count) end
    if key:match("^style:") then return HDG.Locale:Get("STY_EXPORT_DD2_STYLE_LOSSY") end
    return HDG.Locale:Get("STY_EXPORT_DD2_OWNED_WARN")
end

-- Recompute code box + caption when the export selection or format changes.
-- Dirty-check skips redundant re-encodes on unrelated rebinds.
local _exportLast = {}
local function _refreshExportCode(rootFrame)
    local st = HDG.Store:GetState()
    if st.session.ui.styles.view ~= "export" then _exportLast.key = nil; return end
    local exp = st.session.ui.styles.export
    local key, fmt = exp.selectedKey, exp.format

    local codeBox = HDG.UI.W(rootFrame, "stylesPanel.exportCode")
    local caption = HDG.UI.W(rootFrame, "stylesPanel.exportCaption")
    if codeBox.EditBox then  -- exception(boundary): inner EditBox absent in mock template
        codeBox.EditBox:SetMaxLetters(0)
        codeBox.EditBox:SetMaxBytes(0)
    end

    -- The whole collection and a preset whose tags pick its decor need a warm
    -- catalog; retry (don't cache) until ready. A Smart Set shares its tags, so
    -- it never waits (NeedsCatalog).
    local needsCatalog = key == "collection" or HDG.StyleResolve.NeedsCatalog(key, st)
    if needsCatalog and not HDG.HousingCatalogObserver:IsReady() then
        HDG.HousingCatalogObserver:RequestLoad("export-collection")
        codeBox:SetText(""); caption:SetText(HDG.Locale:Get("STY_EXPORT_LOADING"))
        _exportLast.key = nil
        return
    end

    if _exportLast.key == key and _exportLast.fmt == fmt then return end
    _exportLast.key, _exportLast.fmt = key, fmt

    if not key then codeBox:SetText(""); caption:SetText(""); return end

    local code, cap
    if fmt == "dd2" then
        local entries = HDG.ExportAdapter.Entries(key, st)
        code = HDG.DecorDumpCodec.Encode(entries, {})
        cap  = _exportCaption("dd2", key, #entries, st)
    else
        code = _exportNativeCode(key, st)
        cap  = _exportCaption("hdg", key, 0, st)
    end
    codeBox:SetText(code or ""); caption:SetText(cap or "")
end

-- A Smart Set code always lands in Smart Sets (the destination row hides for
-- it). tagCount is read before the commit, which resets the import state.
local function _commitSmartSetImport(tagCount)
    local A = HDG.Constants.ACTIONS
    HDG.Store:Dispatch({ type = A.STYLES_IMPORT_COMMIT_AS_SMARTSET })
    HDG.Store:Dispatch({ type = A.STYLES_SET_VIEW, payload = { view = "landing" } })
    -- styles_action is a user-tag -> this toasts the status rail for ~2s (ADR-013).
    HDG.Log:Info("styles_action", HDG.Locale:Get("STY_IMPORT_SMARTSET_DONE"):format(tagCount))
end

local StylesController = {}

function StylesController:Wire(rootFrame)
    if not HDG.Log:HasTag("styles_action") then
        HDG.Log:RegisterTabTags("styles")
    end

    -- ===== Curator surface =====
    -- Source-mode picker self-wires via kind="dropdown".
    -- Card-grid search: dedicated action (nested curator.searchQuery slot, like detail).
    HDG.UI.WireTextChanged(HDG.UI.W(rootFrame, "stylesPanel.curatorSearch"), function(text)
        HDG.Store:Dispatch({ type = HDG.Constants.ACTIONS.STYLES_CURATOR_SET_SEARCH, payload = { text = text } })
    end)

    -- Move / Copy: reducer guards reject a missing target. Move removes from the
    -- source style; Copy (payload.copy) keeps the items in their source. Only the
    -- selected items the grid shows go: a filtered-out selection stays put.
    local function _curatorFile(copy)
        local state = HDG.Store:GetState()
        local targetID = state.session.ui.styles.curator.selectedTargetID
        if not targetID then return end
        local targetColl = state.account.collections[targetID]  -- nil for invalid ID (handled by reducer)
        local targetName = (targetColl and targetColl.displayName) or targetID
        HDG.Store:Dispatch({
            type    = HDG.Constants.ACTIONS.STYLES_CURATOR_MOVE,
            payload = { targetID = targetID, copy = copy,
                        itemIDs = HDG.Selectors:Call("styles.curator.shownSelection", state, {}) },
        })
        HDG.Log:Info("styles_action",
            (copy and "Copied selected items to " or "Moved selected items to ") .. targetName)
    end
    HDG.UI.OnClick(rootFrame, "stylesPanel.curatorMove", function() _curatorFile(false) end)
    HDG.UI.OnClick(rootFrame, "stylesPanel.curatorCopy", function() _curatorFile(true) end)

    -- Tag selected: the player's own tags on every selected decor the grid shows, as Copy takes.
    HDG.UI.OnClick(rootFrame, "stylesPanel.curatorTag", function(btn)
        HDG.UI.ShowMyTagsMenu(btn, HDG.Selectors:Call("styles.curator.shownSelection", HDG.Store:GetState(), {}))
    end)

    HDG.UI.OnClick(rootFrame, "stylesPanel.curatorNewStyle", HDG.StyleDialogs.NewStyle)

    HDG.UI.OnClick(rootFrame, "stylesPanel.curatorClearSelection", function()
        HDG.Store:Dispatch({
            type = HDG.Constants.ACTIONS.STYLES_CURATOR_CLEAR_SELECT,
        })
    end)
    HDG.UI.OnClick(rootFrame, "stylesPanel.curatorUndoBtn", function()
        HDG.Store:Dispatch({ type = HDG.Constants.ACTIONS.STYLES_CURATOR_UNDO })
        HDG.Log:Info("styles_action", "Undid last move")
    end)

    -- ===== Smart Set Builder =====
    HDG.UI.OnClick(rootFrame, "stylesPanel.smartsetCancel", function()
        HDG.Store:Dispatch({ type = HDG.Constants.ACTIONS.STYLES_SMARTSET_CANCEL })
        HDG.Store:Dispatch({
            type    = HDG.Constants.ACTIONS.STYLES_SET_VIEW,
            payload = { view = "landing" },
        })
    end)

    HDG.UI.OnClick(rootFrame, "stylesPanel.smartsetSave", function()
        HDG.Store:Dispatch({ type = HDG.Constants.ACTIONS.STYLES_SMARTSET_SAVE })
        HDG.Store:Dispatch({
            type    = HDG.Constants.ACTIONS.STYLES_SET_VIEW,
            payload = { view = "landing" },
        })
        HDG.Log:Info("styles_action", "Saved smart set")
    end)

    HDG.UI.OnClick(rootFrame, "stylesPanel.smartsetClear", function()
        -- Confirm before discarding accumulated rules. When the draft has
        -- no rules yet the dispatch is a no-op anyway, so skip the prompt.
        local state = HDG.Store:GetState()
        local hasRules = false
        for _, axisTags in pairs(state.session.ui.styles.smartset.rules) do
            for _ in pairs(axisTags) do hasRules = true; break end
            if hasRules then break end
        end
        if not hasRules then return end
        HDG.UI.Confirm({
            id       = "HDGR_SMARTSET_CLEAR",
            text     = "Discard all rules for this smart set?",
            accept   = "Clear",
            cancel   = "Keep",
            onAccept = function()
                HDG.Store:Dispatch({ type = HDG.Constants.ACTIONS.STYLES_SMARTSET_CLEAR_ALL })
            end,
        })
    end)

    -- Severity chips: each dispatches STYLES_SMARTSET_SET_SEVERITY_TAB.
    local SEVERITY_CHIPS = { "all", "signature", "accent", "versatile", "clashing" }
    for _, value in ipairs(SEVERITY_CHIPS) do
        local v = value
        HDG.UI.OnClick(rootFrame, "stylesPanel.smartsetSeverity_" .. v, function()
            HDG.Store:Dispatch({
                type    = HDG.Constants.ACTIONS.STYLES_SMARTSET_SET_SEVERITY_TAB,
                payload = { sev = v },
            })
        end)
    end

    -- Name/description editboxes: dispatch STYLES_SMARTSET_SET_FIELD.
    local function wireField(widgetId, fieldName)
        HDG.UI.WireTextChanged(HDG.UI.W(rootFrame, widgetId), function(text)
            HDG.Store:Dispatch({
                type    = HDG.Constants.ACTIONS.STYLES_SMARTSET_SET_FIELD,
                payload = { field = fieldName, value = text },
            })
        end)
    end
    wireField("stylesPanel.smartsetNameEdit", "displayName")
    wireField("stylesPanel.smartsetDescEdit", "description")

    -- ===== Import =====
    HDG.UI.OnClick(rootFrame, "stylesPanel.importBack", function()
        HDG.Store:Dispatch({
            type    = HDG.Constants.ACTIONS.STYLES_SET_VIEW,
            payload = { view = "landing" },
        })
    end)
    HDG.UI.OnClick(rootFrame, "stylesPanel.importReset", function()
        HDG.Store:Dispatch({ type = HDG.Constants.ACTIONS.STYLES_IMPORT_RESET })
    end)
    HDG.UI.OnClick(rootFrame, "stylesPanel.importCommit", function()
        local A    = HDG.Constants.ACTIONS
        local imp  = HDG.Store:GetState().session.ui.styles.import
        if imp.parseSmartSet then _commitSmartSetImport(imp.parseSmartSet.tagCount); return end
        local dest = imp.destination
        -- Default destination is "style" (My Styles); see the import factory + radio.
        local commit = (dest == "set"      and A.STYLES_IMPORT_COMMIT_AS_SET)
                    or (dest == "shopping" and A.STYLES_IMPORT_COMMIT)
                    or A.STYLES_IMPORT_COMMIT_AS_STYLE
        -- Snapshot count + name BEFORE committing -- the commit reducer resets import state.
        local count    = #(imp.previewItems or {})
        local destName = (dest == "set" and "Project Sets")
                      or (dest == "shopping" and "Shopping List")
                      or "My Styles"
        local name     = imp.parseDisplayName
        HDG.Store:Dispatch({ type = commit })
        if dest == "set" then
            -- Project Sets live in Projects -- jump there so the user sees the new set.
            HDG.Store:Dispatch({ type = A.UI_SET_PERSISTENT, payload = { key = "view", value = "projectsLanding" } })
        else
            HDG.Store:Dispatch({ type = A.STYLES_SET_VIEW, payload = { view = "landing" } })
        end
        -- styles_action is a user-tag -> this toasts the status rail for ~2s (ADR-013).
        if name and name ~= "" then
            HDG.Log:Info("styles_action", ("Imported \"%s\" to %s (%d items)"):format(name, destName, count))
        else
            HDG.Log:Info("styles_action", ("Imported %d items to %s"):format(count, destName))
        end
    end)

    -- URL editbox: captures the text and auto-parses it (no separate Parse step).
    -- userInput guard skips the binding's own SetText echo, so no feedback loop.
    HDG.UI.WireTextChanged(HDG.UI.W(rootFrame, "stylesPanel.importUrlEdit"), function(text)
        HDG.Store:Dispatch({ type = HDG.Constants.ACTIONS.STYLES_IMPORT_SET_URL, payload = { text = text } })
        HDG.Store:Dispatch({ type = HDG.Constants.ACTIONS.STYLES_IMPORT_PARSE })
    end)


    -- Title editbox: player can rename the parsed build before importing.
    -- userInput guard skips the binding's own SetText echo (parser-seeded value).
    local titleBox = HDG.UI.W(rootFrame, "stylesPanel.importTitleEdit")
    if titleBox and titleBox.SetScript then
        titleBox:SetScript("OnTextChanged", function(self_, userInput)
            if not userInput then return end
            HDG.Store:Dispatch({
                type    = HDG.Constants.ACTIONS.STYLES_IMPORT_SET_TITLE,
                payload = { text = (self_.GetText and self_:GetText()) or "" },
            })
        end)
    end

    -- ===== Export surface =====
    HDG.UI.OnClick(rootFrame, "stylesPanel.exportBack", function()
        HDG.Store:Dispatch({ type = HDG.Constants.ACTIONS.STYLES_SET_VIEW, payload = { view = "landing" } })
    end)
    -- Copy: WoW can't write the clipboard, so focus + highlight all and the user
    -- hits Ctrl+C (same trick as the shared CopyDialog).
    HDG.UI.OnClick(rootFrame, "stylesPanel.exportCopy", function()
        local codeBox = HDG.UI.W(rootFrame, "stylesPanel.exportCode")
        codeBox:SetFocus()
        if codeBox.EditBox then codeBox.EditBox:HighlightText() end  -- exception(boundary): inner EditBox absent in mock template
    end)
    -- Search editbox: dispatch SET_SEARCH on user input (userInput guard skips
    -- the binding's own SetText echo).
    HDG.UI.WireTextChanged(HDG.UI.W(rootFrame, "stylesPanel.exportSearch"), function(text)
        HDG.Store:Dispatch({ type = HDG.Constants.ACTIONS.STYLES_EXPORT_SET_SEARCH, payload = { text = text } })
    end)
    -- Code box: highlight-all on focus so Ctrl+C grabs everything.
    local exportCode = HDG.UI.W(rootFrame, "stylesPanel.exportCode")
    if exportCode and exportCode.EditBox then
        exportCode.EditBox:SetScript("OnEditFocusGained", function(self_) self_:HighlightText() end)
    end
    -- URL box (single-line): highlight-all on focus so the link is one Ctrl+C away.
    local exportUrl = HDG.UI.W(rootFrame, "stylesPanel.exportUrl")
    if exportUrl and exportUrl.SetScript then
        exportUrl:SetScript("OnEditFocusGained", function(self_) self_:HighlightText() end)
    end
end

function StylesController:Refresh(rootFrame, ctx)
    -- Chip strips are binding-engine-driven. Export code box is imperative
    -- (codecs + observer are non-store singletons) -- recompute on rebind.
    _refreshExportCode(rootFrame)
end

HDG.Controllers:Register("styles", StylesController)
