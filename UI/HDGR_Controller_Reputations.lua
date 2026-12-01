-- HDG.ReputationsController
-- ============================================================================
-- Acquire > Reputations: Wire() for the list panel's controls, and two row factories
-- (selectors shape every row in HDGR_Selectors_Reputations.lua; these paint through
-- Theme / Palette and wire clicks off the row's own envelope):
--   reputationsListRow   -- header (an expansion: gold label and edge on the band) /
--                           rep (badge, name ... got of total; the standing bar, where the
--                           player stands ... what is to buy, done or next)
--   reputationsDetailRow -- the picked rep, top to bottom: standing (the block),
--                           vendorHead, vendor (Waypoint / Show on Map / Vendor), tier (a
--                           standing gate), item (hover only: the item's own tooltip)
-- Only a rep row and the vendor buttons take a click. Click handlers are module-level
-- and read what the paint stamped on the frame (row._ed, a button's _vendor): rows
-- repaint on every scroll, and a closure per paint was garbage each time (Recipe
-- Sources' rule).

HDG = HDG or {}
HDG.ReputationsController = HDG.ReputationsController or {}

local Controller = HDG.ReputationsController
local CH = HDG.ControllerHelpers
local VIEW = "reputations"

local CHECK = "|A:common-icon-checkmark:12:12|a"
local LOCK  = "|A:QuestSharing-Padlock:13:11|a"   -- the spellbook's level-link padlock, taller than wide
local WHITE = "Interface\\Buttons\\WHITE8X8"       -- a white base: ToneTexture tints it from the scheme

-- Every expansion heading's label, count and edge: the scheme's gold, so a heading
-- stands apart from the rep rows under it (owner, on the mockup). Never the
-- expansion's own colour, and not the accent: that is blue in most schemes and is
-- what a rep row's "to buy" already uses.
local HEADING_TOKEN = "semantic.warning"

local PAD_X = 8

local function L(key) return HDG.Locale:Get(key) end

-- Faction badge: the side's letter in its brand colour (Palette faction.*), as Decor Quests'.
local SIDE_TOKEN = { A = "faction.Alliance", H = "faction.Horde" }
local function _sideText(side) return HDG.Palette:ColorCode(SIDE_TOKEN[side]) .. side .. "|r" end

local function _resetTexts(row, keys)
    for _, k in ipairs(keys) do
        local fs = row[k]
        fs:SetText("")
        fs:ClearAllPoints()
        fs:SetWidth(0)
        fs:SetWordWrap(false)
    end
end

-- Both lists are inset, so a bar's empty share takes the visible track: every bar runs
-- its full length and the fill reads as a share of it (owner, 2026-12-01).
local BAR_TRACK = "ProgressBarTrack"
-- A standing bar: green once full, the accent while under way (the mockup's).
local BAR_STATE = { [true] = { variant = "success" }, [false] = { variant = "accent" } }
local function _fillBar(bar, pct)
    bar:SetVariant(BAR_STATE[pct >= 100])
    bar:SetProgress(pct / 100)
    bar:Show()
end

-- Text in a tone, or plain. A standing at the top of its track takes the success tone,
-- as its full bar does, so a maxed rep is found at a glance (owner, 2026-12-01).
local function _toned(tone, text)
    if tone then return HDG.UI.Toned(tone, text) end   -- exception(optional): most text is plain
    return text
end

-- ===== List rows ===========================================================

local LIST_HEIGHT = { header = 24, rep = 26 }
local LIST_TEXTS = { "_name", "_count", "_standing" }
local EDGE_W = 3                        -- a heading's gold edge
-- A rep row is one line (owner, 2026-12-01): badge and name | bar | standing | count.
-- The bar starts at one x on every row, so the bars and standings read as columns;
-- the name has the room the longest rep name needs (Gallagio Loyalty Rewards Club).
local REP_BAR_X, REP_BAR_W, REP_BAR_H = 200, 60, 6
local REP_STAND_X = REP_BAR_X + REP_BAR_W + 6
-- The count says what a second line used to: the accent while something is to buy,
-- green once everything is had, plain otherwise.
local COUNT_TONE = { buy = "accent", done = "success" }
-- The standing: green at the top of its track; the other side's "<Side> only" in warning.
local STANDING_TONE = { maxed = "success", other = "warn" }

local function _listRowHeight(_index, ed) return LIST_HEIGHT[ed.kind] end

local function _layoutListRow(row)
    row._name     = HDG.UI.RowText(row, "body", "Text", "LEFT")
    row._count    = HDG.UI.RowText(row, "caption", "Text", "RIGHT")
    row._standing = HDG.UI.RowText(row, "caption", "Text", "LEFT")
    row._bar      = HDG.UI:ProgressBar(row, BAR_TRACK)
    row._bar:SetSize(REP_BAR_W, REP_BAR_H)
    row._edge     = row:CreateTexture(nil, "ARTWORK", nil, 2)
    row._edge:SetTexture(WHITE)
    row._edge:SetPoint("TOPLEFT")
    row._edge:SetPoint("BOTTOMLEFT")
    row._edge:SetWidth(EDGE_W)
    HDG.UI.ToneTexture(row._edge, HEADING_TOKEN)
end

local function _resetListRow(row)
    _resetTexts(row, LIST_TEXTS)
    row._bar:Hide()
    row._bar:ClearAllPoints()
    row._edge:Hide()
    row._ed = nil
end

-- An expansion: its name and rep count in gold, on the header band, with a gold
-- edge. No caret: a heading does not fold.
local function _paintHeader(row, ed)
    HDG.Theme:Register(row, "RowChrome", { header = true })
    local gold = HDG.Theme:ColorCode(HEADING_TOKEN)
    row._edge:Show()
    row._name:SetPoint("LEFT", row, "LEFT", PAD_X + EDGE_W, 0)
    row._name:SetText(gold .. ed.label .. "|r")
    row._count:SetPoint("RIGHT", row, "RIGHT", -PAD_X, 0)
    row._count:SetText(gold .. ed.countText .. "|r")
end

-- Badge and name, clipped short of the bar's column.
local function _paintRepName(row, ed)
    row._name:SetPoint("LEFT", row, "LEFT", PAD_X, 0)
    row._name:SetPoint("RIGHT", row, "LEFT", REP_BAR_X - 8, 0)
    row._name:SetText(ed.badge and (_sideText(ed.badge) .. "  " .. ed.name) or ed.name)   -- exception(optional): only a side's own rep carries a badge
end

-- Got of total, on the right, toned by what is left to do.
local function _paintRepCount(row, ed)
    row._count:SetPoint("RIGHT", row, "RIGHT", -PAD_X, 0)
    row._count:SetText(_toned(COUNT_TONE[ed.countTone], ed.countText))
end

-- The bar, then where the player stands. With no bar (a standing the game won't give,
-- the other side's rep) the bar's place stays empty and the text keeps its column, so
-- the middle text of every row lines up. Clipped short of the count.
local function _paintRepStanding(row, ed)
    if ed.pct then   -- exception(optional): no bar without a standing the game reports, nor on the other side's rep
        row._bar:SetPoint("LEFT", row, "LEFT", REP_BAR_X, 0)
        _fillBar(row._bar, ed.pct)
    end
    row._standing:SetPoint("LEFT", row, "LEFT", REP_STAND_X, 0)
    row._standing:SetPoint("RIGHT", row._count, "LEFT", -6, 0)
    row._standing:SetText(_toned(STANDING_TONE[ed.standingTone], ed.standingText))
end

local function _paintRep(row, ed)
    HDG.UI.PaintRowChrome(row, ed.selected)
    _paintRepName(row, ed)
    _paintRepCount(row, ed)
    _paintRepStanding(row, ed)
end

local function _selectRep(self) CH.Mechanics.SetUITransientView(VIEW, "selected", self._ed.key) end

local LIST_PAINT = { header = _paintHeader, rep = _paintRep }
local LIST_CLICK = { rep = _selectRep }   -- a heading takes no click

-- Only a rep row answers the mouse: a heading neither lights up nor holds a click.
local function _wireListRow(row, ed)
    row._ed = ed
    row:EnableMouse(ed.kind == "rep")
    row:RegisterForClicks("LeftButtonUp")
    row:SetScript("OnClick", LIST_CLICK[ed.kind])
end

local function _listRowFactory(_template)
    return {
        Configure = function(row, ed)
            HDG.UI:RowFirstPaint(row, "_repListLaidOut", _layoutListRow)
            _resetListRow(row)
            LIST_PAINT[ed.kind](row, ed)
            row:SetHeight(_listRowHeight(nil, ed))
            _wireListRow(row, ed)
        end,
        Reset = function(row)
            row:SetScript("OnClick", nil)
            _resetListRow(row)
        end,
    }
end

HDG.Rows:Register("reputationsListRow", {
    font    = "body",
    height  = _listRowHeight,
    factory = _listRowFactory,
    key     = function(ed) return ed.key end,
})

-- ===== Detail rows =========================================================

local DETAIL_HEIGHT = { vendorHead = 26, vendor = 26, tier = 26 }
local DETAIL_TEXTS = { "_title", "_value", "_main", "_sub", "_right" }
-- The standing block: the label, the bar under it, then the summary line.
local STAND_TOP, STAND_BAR_Y, STAND_BAR_H = -6, -29, 8
local STAND_LINE_Y = { [true] = -43, [false] = -29 }   -- the summary: under the bar / under the label
local STAND_HEIGHT = { [true] = 64, [false] = 50 }     -- with a bar / without
-- "Show as Experience Bar": its own line under the summary, on a standing the game reports.
local WATCH_CHECK, WATCH_H, WATCH_GAP = 18, 20, 16     -- the box, its line, summary top to its top
local SUMMARY_GAP = "     "
-- A vendor line's buttons.
local BTN_H = 18
local WAY_W, MAP_W, SHOP_W = 62, 80, 54
-- An item: its picture, its name (and the second line, when it has one), its mark.
local THUMB = { [true] = 30, [false] = 26 }            -- two lines / one
local ITEM_HEIGHT = { [true] = 40, [false] = 32 }
local THUMB_X, ITEM_TEXT_X, MARK_W = 6, 42, 34
-- A tier's state on its right: reached in green, still away or the other side's in warning.
local TIER_TONE = { reached = "success", away = "warn", other = "warn", unknown = "text" }

local function _standingHeight(b)
    local h = STAND_HEIGHT[b.pct ~= nil]
    if b.watchID then return h + WATCH_H end   -- exception(optional): only a standing the game reports can be watched
    return h
end

local function _detailRowHeight(_index, ed)
    if ed.kind == "standing" then return _standingHeight(ed.block) end
    if ed.kind == "item" then return ITEM_HEIGHT[ed.subText ~= nil] end
    return DETAIL_HEIGHT[ed.kind]
end

-- ----- Vendor buttons -----
-- Waypoint and Show on Map need a place (canWaypoint, the test VendorNavTip makes too);
-- Vendor (opens it in Shop by Vendor) needs the vendor's NPC. Greyed otherwise, the tip saying why.

local function _canPlace(v) return v.canWaypoint end
local function _hasNpc(v) return v.npcID ~= nil end

local function _onWaypoint(self) HDG.UI.WaypointToVendor(self._vendor) end
local function _onShowOnMap(self) HDG.UI.ShowVendorOnMap(self._vendor) end
local function _onShop(self)
    local v = self._vendor
    CH.Mechanics.JumpToVendor(v.npcID, v.name, v.zone)
end

local function _wayTip(self) return HDG.TooltipRecipes.VendorNavTip(self._vendor, "VENDOR_WAY_TIP") end
local function _mapTip(self) return HDG.TooltipRecipes.VendorNavTip(self._vendor, "VENDOR_MAP_TIP") end
local function _shopTip(self)
    local v = self._vendor
    if not v.npcID then   -- exception(nullable): a catalog vendor VendorAugment could not resolve has no NPC
        return { title = L("REP_SHOP_NONE_TITLE"), body = L("REP_SHOP_NONE_BODY"), anchor = "ANCHOR_TOP" }
    end
    return { title = L("TIP_VENDOR_JUMP_TITLE"), body = L("REP_SHOP_TIP"):format(v.name), anchor = "ANCHOR_TOP" }
end

-- Placed right to left from the row's edge, so they read Waypoint, Show on Map, Vendor.
local VENDOR_BUTTONS = {
    { field = "_shop", label = "REP_OPEN_VENDOR", width = SHOP_W, click = _onShop,      tip = _shopTip, enabled = _hasNpc },
    { field = "_map",  label = "ACQ_SHOW_ON_MAP", width = MAP_W,  click = _onShowOnMap, tip = _mapTip,  enabled = _canPlace },
    { field = "_way",  label = "ACQ_WAYPOINT",    width = WAY_W,  click = _onWaypoint,  tip = _wayTip,  enabled = _canPlace },
}

local function _makeVendorButton(row, spec)
    local b = HDG.UI.RowButton(row, L(spec.label), spec.width, BTN_H)
    b:RegisterForClicks("LeftButtonUp")
    b:SetScript("OnClick", spec.click)
    HDG.TooltipEngine:Attach(b, spec.tip)
    b:Hide()
    row[spec.field] = b
end

-- An item row's hover: the game's own item tooltip (HDG's decor lines join it there),
-- then what its mark means. Item rows are the only detail rows that take the mouse.
local function _itemTip(self)
    local ed = self._ed
    return { itemID = ed.itemID, anchor = "ANCHOR_RIGHT", extraLines = { ed.stateTip } }
end

local function _layoutDetailRow(row)
    row._title = HDG.UI.RowText(row, "heading", "Text", "LEFT")
    row._value = HDG.UI.RowText(row, "body", "Text", "LEFT")
    row._main  = HDG.UI.RowText(row, "body", "Text", "LEFT")
    row._sub   = HDG.UI.RowText(row, "caption", "Text", "LEFT")
    row._right = HDG.UI.RowText(row, "caption", "Text", "RIGHT")
    row._bar   = HDG.UI:ProgressBar(row, BAR_TRACK)
    row._bar:SetHeight(STAND_BAR_H)
    row._icon  = HDG.UI.MakeCellIcon(row, THUMB[true])
    for _, spec in ipairs(VENDOR_BUTTONS) do _makeVendorButton(row, spec) end
    HDG.TooltipEngine:Attach(row, _itemTip)
    -- No detail row takes a click, so none lights up on hover (an item row shows its tip).
    row._hdgrChrome.hover:Hide()
end

local function _resetDetailRow(row)
    _resetTexts(row, DETAIL_TEXTS)
    row._bar:Hide()
    row._bar:ClearAllPoints()
    if row._watch then row._watch:Hide() end   -- exception(optional): built on a frame's first watchable standing (_watchBox)
    row._icon:Hide()
    row._icon:ClearAllPoints()
    for _, spec in ipairs(VENDOR_BUTTONS) do
        local b = row[spec.field]
        b:Hide()
        b:ClearAllPoints()
        b._vendor = nil
    end
    row._ed = nil
end

-- ----- The standing block -----

-- What the player has of the rep's items, then what to do next: to buy now in the
-- accent, all done in green, the next gate and what it unlocks.
local function _summary(b)
    local parts = { b.gotText }
    if b.buyText then parts[#parts + 1] = HDG.UI.Toned("accent", b.buyText) end      -- exception(optional): nothing to buy now
    if b.doneText then parts[#parts + 1] = HDG.UI.Toned("success", b.doneText) end   -- exception(optional): not everything had yet
    if b.nextText then parts[#parts + 1] = b.nextText end                            -- exception(optional): no gate left to reach
    return table.concat(parts, SUMMARY_GAP)
end

-- The game's own "Show as Experience Bar", in the client's words (its Reputation
-- panel's label and tip). One row of a list is the standing, so the box is built on a
-- frame's first watchable standing, not on every pooled frame.
local function _watchBox(row)
    if row._watch then return row._watch end
    local w = HDG.UI:Checkbox(row, _G.SHOW_FACTION_ON_MAINSCREEN, "caption", WATCH_CHECK)
    w:SetHeight(WATCH_H)
    w:SetScript("OnClick", function() HDG.RepObserver:SetWatched(w._factionID, w:GetChecked() == true) end)
    HDG.TooltipEngine:Attach(w, { title = _G.SHOW_FACTION_ON_MAINSCREEN, body = _G.REPUTATION_SHOW_AS_XP, anchor = "ANCHOR_TOP" })
    row._watch = w
    return w
end

local function _paintWatch(row, b)
    local w = _watchBox(row)
    local y = STAND_LINE_Y[b.pct ~= nil] - WATCH_GAP
    w:ClearAllPoints()
    w:SetPoint("TOPLEFT", row, "TOPLEFT", PAD_X - 3, y)   -- the box's art starts 3px inside its frame
    w:SetPoint("TOPRIGHT", row, "TOPRIGHT", -PAD_X, y)
    w._factionID = b.watchID
    w:SetChecked(b.watched)
    w:Show()
end

local function _paintStandLabel(row, text)
    row._title:SetPoint("TOPLEFT", row, "TOPLEFT", PAD_X, STAND_TOP)
    row._title:SetText(text)
end

local function _paintStandLine(row, hasBar, text)
    local y = STAND_LINE_Y[hasBar]
    row._main:SetPoint("TOPLEFT", row, "TOPLEFT", PAD_X, y)
    row._main:SetPoint("TOPRIGHT", row, "TOPRIGHT", -PAD_X, y)
    row._main:SetText(text)
end

-- The game gives a standing: the label and its numbers, how far the next gate is, the
-- bar when the level has a size, then the summary.
local function _paintLive(row, b)
    _paintStandLabel(row, _toned(b.full and "success" or nil, b.label))
    if b.valueText then   -- exception(optional): none at the top, nor for a level with no size
        row._value:SetPoint("BOTTOMLEFT", row._title, "BOTTOMRIGHT", 8, 1)
        row._value:SetText(b.valueText)
    end
    if b.goText then   -- exception(optional): no gate left to reach
        row._right:SetPoint("TOPRIGHT", row, "TOPRIGHT", -PAD_X, STAND_TOP - 4)
        row._right:SetText(b.goText)
    end
    if b.pct then   -- exception(optional): a level with no size has no bar
        row._bar:SetPoint("TOPLEFT", row, "TOPLEFT", PAD_X, STAND_BAR_Y)
        row._bar:SetPoint("TOPRIGHT", row, "TOPRIGHT", -PAD_X, STAND_BAR_Y)
        _fillBar(row._bar, b.full and 100 or b.pct)
    end
    _paintStandLine(row, b.pct ~= nil, _summary(b))
    _paintWatch(row, b)
end

-- Standing unknown: the label and the summary, never a bar or numbers.
local function _paintUnknown(row, b)
    _paintStandLabel(row, b.label)
    _paintStandLine(row, false, _summary(b))
end

-- The other side's rep: whose it is, in warning, and what stands behind it.
local function _paintOther(row, b)
    _paintStandLabel(row, HDG.UI.Toned("warn", b.label))
    _paintStandLine(row, false, b.line .. SUMMARY_GAP .. b.behindText)
end

local STAND_PAINT = { live = _paintLive, unknown = _paintUnknown, other = _paintOther }

local function _paintStanding(row, ed)
    HDG.UI.PaintRowChrome(row, false)
    STAND_PAINT[ed.block.kind](row, ed.block)
end

-- ----- Vendors -----

-- "Vendor" / "Vendors": a heading on the band, as a tier's is, so the detail reads as
-- its three parts (standing, vendors, tiers).
local function _paintVendorHead(row, ed)
    HDG.Theme:Register(row, "RowChrome", { header = true })
    row._main:SetPoint("LEFT", row, "LEFT", PAD_X, 0)
    row._main:SetText(ed.label)
end

-- Stamps the vendor on each button and places them; returns the leftmost.
local function _placeVendorButtons(row, v)
    local anchor, point, x = row, "RIGHT", -6
    for _, spec in ipairs(VENDOR_BUTTONS) do
        local b = row[spec.field]
        b._vendor = v
        HDG.UI.SetEnabledLook(b, spec.enabled(v))
        b:SetPoint("RIGHT", anchor, point, x, 0)
        b:Show()
        anchor, point, x = b, "LEFT", -4
    end
    return anchor
end

-- Name and zone on one line, clipped short of the buttons. A vendor known only by its
-- NPC number has no zone.
local function _paintVendor(row, ed)
    HDG.UI.PaintRowChrome(row, false)
    local leftmost = _placeVendorButtons(row, ed)
    row._main:SetPoint("LEFT", row, "LEFT", PAD_X, 0)
    row._main:SetPoint("RIGHT", leftmost, "LEFT", -6, 0)
    row._main:SetText(ed.zone == "" and ed.name or (ed.name .. "   " .. ed.zone))
end

-- ----- Tiers and items -----

-- A standing gate: its label and what it holds on the band ... how near the player is.
local function _paintTier(row, ed)
    HDG.Theme:Register(row, "RowChrome", { header = true })
    row._right:SetPoint("RIGHT", row, "RIGHT", -PAD_X, 0)
    row._right:SetText(HDG.UI.Toned(TIER_TONE[ed.state], ed.stateText))
    row._main:SetPoint("LEFT", row, "LEFT", PAD_X, 0)
    row._main:SetText(ed.label)
    row._sub:SetPoint("LEFT", row._main, "RIGHT", 8, 0)
    row._sub:SetText(ed.countText)
end

-- The mark: a check for had, the word Buy (not a button: the row takes no click), a
-- padlock for the rest.
local function _mark(state)
    if state == "got" then return CHECK end
    if state == "buy" then return HDG.UI.Toned("accent", L("REP_BUY")) end
    return LOCK
end

local function _itemName(ed)
    if not ed.recipeTag then return ed.name end   -- exception(optional): only a recipe carries its profession's tag
    return ed.name .. "  " .. HDG.Palette:ColorCode("source.PROFESSION") .. ed.recipeTag .. "|r"
end

local function _paintThumb(tex, ed, size)
    tex:SetSize(size, size)
    HDG.UI.PaintIcon(tex, ed.iconAtlas, ed.iconTexture, HDG.Constants.PLACEHOLDER_ICON)
    if not ed.iconAtlas then tex:SetTexCoord(unpack(HDG.Constants.ICON_CROP)) end   -- exception(optional): an atlas carries its own coords; a file is cropped as every cell icon
    tex:Show()
end

-- Name (and its recipe tag) over the second line, or alone and centred with none.
local function _paintItemText(row, ed)
    row._main:SetText(_itemName(ed))
    if not ed.subText then   -- exception(optional): one vendor and no cost: a single line
        row._main:SetPoint("LEFT", row, "LEFT", ITEM_TEXT_X, 0)
        row._main:SetPoint("RIGHT", row._right, "LEFT", -6, 0)
        return
    end
    row._main:SetPoint("BOTTOMLEFT", row, "LEFT", ITEM_TEXT_X, 1)
    row._main:SetPoint("BOTTOMRIGHT", row._right, "LEFT", -6, 1)
    row._sub:SetPoint("TOPLEFT", row, "LEFT", ITEM_TEXT_X, -2)
    row._sub:SetPoint("TOPRIGHT", row._right, "LEFT", -6, -2)
    row._sub:SetText(ed.subText)
end

local function _paintItem(row, ed)
    HDG.UI.PaintRowChrome(row, false)
    row._icon:SetPoint("LEFT", row, "LEFT", THUMB_X, 0)
    _paintThumb(row._icon, ed, THUMB[ed.subText ~= nil])
    row._right:SetPoint("RIGHT", row, "RIGHT", -PAD_X, 0)
    row._right:SetWidth(MARK_W)
    row._right:SetText(_mark(ed.state))
    _paintItemText(row, ed)
end

local DETAIL_PAINT = {
    standing = _paintStanding, vendorHead = _paintVendorHead, vendor = _paintVendor,
    tier = _paintTier, item = _paintItem,
}

local function _detailRowFactory(_template)
    return {
        Configure = function(row, ed)
            HDG.UI:RowFirstPaint(row, "_repDetailLaidOut", _layoutDetailRow)
            _resetDetailRow(row)
            DETAIL_PAINT[ed.kind](row, ed)
            row:SetHeight(_detailRowHeight(nil, ed))
            row._ed = ed
            row:EnableMouse(ed.kind == "item")   -- an item row's tooltip; nothing here takes a click
        end,
        Reset = function(row) _resetDetailRow(row) end,
    }
end

HDG.Rows:Register("reputationsDetailRow", {
    font    = "body",
    height  = _detailRowHeight,
    factory = _detailRowFactory,
    key     = function(ed) return ed.key end,
})

-- ===== Controller wiring ===================================================

local function _setView(key, value)
    return function() CH.Mechanics.SetUITransientView(VIEW, key, value) end
end

local function _toggleHideOther()
    local on = HDG.Selectors:Call("reputations.hideOther", HDG.Store:GetState(), {})  -- exception(false-positive): top-level controller click, not a row factory
    CH.Mechanics.SetUITransientView(VIEW, "hideOther", not on)
end

local function _resetFilters() CH.Mechanics.DispatchNamed("UI_FILTER_RESET", { tab = VIEW }) end

function Controller:_wireListChrome(rootFrame)
    -- A long expansion name widens the menu button; clip at the panel edge rather than
    -- bleed into the detail panel. Dropdown popups are top-level.
    rootFrame.panels.reputationsListPanel:SetClipsChildren(true)
    for _, p in ipairs(HDG.Constants.REP_PRESETS) do
        HDG.UI.OnClick(rootFrame, "reputationsListPanel.preset_" .. p.value, _setView("preset", p.value))
    end
    HDG.UI.WireSearchBox(rootFrame, "reputationsListPanel.search", VIEW, "searchQuery")
    HDG.UI.OnClick(rootFrame, "reputationsListPanel.hideOther", _toggleHideOther)
    HDG.UI.OnClick(rootFrame, "reputationsListPanel.resetFilters", _resetFilters)
end

-- Selection highlight follows state; a heading never matches, and nothing is picked
-- when the tab opens.
local function _isSelected(ed, key) return key ~= nil and ed.kind == "rep" and ed.key == key end

function Controller:_wireList(rootFrame)
    HDG.UI.W(rootFrame, "reputationsListPanel.list"):WireStoreSelectionSync("session.ui.reputations.selected", _isSelected)
end

function Controller:Wire(rootFrame)
    self:_wireListChrome(rootFrame)
    self:_wireList(rootFrame)
end

function Controller:Refresh(rootFrame, ctx)
    -- Every widget paints through its binding; nothing imperative.
end

HDG.Controllers:Register("reputations", Controller)
