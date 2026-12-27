-- HDG.DecorController
-- ============================================================================
-- Decor browser: filter strip (top chips, toggles, search, tag slots),
-- decorRow factory, note editbox, variant swatches, wishlist + destroy dialog.

HDG = HDG or {}
HDG.DecorController = HDG.DecorController or {}

local DecorController = HDG.DecorController
local CH = HDG.ControllerHelpers

-- ===== Row factory ==========================================================
-- [fav 14x14] [name] ... [dye dots] [collected 12x12] [owned-count 22w (craftable star underlaid top-right)]
-- MakeRowFactory row: layout builds texture children; paint writes per-paint values.

local ATLAS_CHECK        = "common-icon-checkmark"
local ATLAS_CRAFT_STAR   = "auctionhouse-icon-favorite-off"    -- outline variant; accepts SetVertexColor (filled = baked gold)

-- ===== decorRowFactory primitives ============================================

-- The fit score's column: its right edge, its width, and where the name stops
-- while it shows (a dyed stack's droplets take the same stretch, so a stack's
-- row leaves the score to the base row above it).
local FIT_RIGHT, FIT_WIDTH = 46, 26
local NAME_RIGHT, NAME_RIGHT_FIT = 44, FIT_RIGHT + FIT_WIDTH + 2
-- The selected row's Destroy 1, in the Destroy decor view.
local DESTROY_W, DESTROY_H = 84, 19

-- A line along each side of the row the preview shows, while several are picked.
-- The left side has the selected row's own bar.
local function _buildShownEdges(row)
    local edges = {}
    for i, side in ipairs({ { "TOPLEFT", "TOPRIGHT" }, { "BOTTOMLEFT", "BOTTOMRIGHT" }, { "TOPRIGHT", "BOTTOMRIGHT" } }) do
        local line = row:CreateTexture(nil, "OVERLAY")
        line:SetPoint(side[1])
        line:SetPoint(side[2])
        if i == 3 then line:SetWidth(1) else line:SetHeight(1) end
        HDG.Theme:Register(line, "AccentBar")
        edges[i] = line
    end
    return edges
end

local function _onDestroyOneClick(btn)
    local ed = btn:GetParent()._ed
    DecorController:_DestroyOneFromRow(ed.itemID, ed.variantKey, ed.name)
end

local function _buildDestroyOne(row)
    local b = HDG.UI.RowButton(row, HDG.Locale:Get("DECOR_DESTROY_ONE"), DESTROY_W, DESTROY_H)
    b._textTone = "error"
    HDG.Theme:Register(b, "Button")
    HDG.Theme:Register(b:GetFontString(), "TextError")
    HDG.TooltipEngine:Attach(b, HDG.TooltipRecipes.DecorDestroyOne)
    b:RegisterForClicks("LeftButtonUp")
    b:SetScript("OnClick", _onDestroyOneClick)
    return b
end

local function _layoutDecorRow(row)
    HDG.TooltipEngine:Attach(row, HDG.TooltipRecipes.DecorRow)

    local fav = row:CreateTexture(nil, "OVERLAY")
    fav:SetSize(14, 14)
    fav:SetPoint("LEFT", row, "LEFT", 4, 0)
    fav:SetAtlas(HDG.Constants.FAVORITE_ATLAS)
    row._favStar = fav

    -- Owned-count column: always-on, hard right, right-aligned + tabular so digits line
    -- up down the list. The craftable star underlays its top-right corner (below).
    local storedFs = row:CreateFontString(nil, "OVERLAY")
    HDG.UI.applyFontRole(storedFs, "small")
    HDG.Theme:Register(storedFs, "Text")
    storedFs:SetPoint("RIGHT", row, "RIGHT", -4, 0)
    storedFs:SetWidth(22)
    storedFs:SetJustifyH("RIGHT")
    storedFs:SetDrawLayer("OVERLAY", 3)   -- ON TOP of the underlaid craftable star (sublevel 1)
    storedFs:SetShadowColor(0, 0, 0, 1)   -- dark halo keeps digits legible over the star
    storedFs:SetShadowOffset(1, -1)
    row._storedCountFs = storedFs

    local name = row:CreateFontString(nil, "OVERLAY")
    HDG.UI.applyFontRole(name, "subheading")
    HDG.Theme:Register(name, "Text")
    name:SetPoint("LEFT",  fav, "RIGHT", 6, 0)
    name:SetPoint("RIGHT", row, "RIGHT", -44, 0)
    name:SetJustifyH("LEFT")
    row._nameFs = name

    -- Collected check (just left of the count column)
    local check = row:CreateTexture(nil, "OVERLAY")
    check:SetSize(12, 12)
    check:SetPoint("RIGHT", row, "RIGHT", -28, 0)
    check:SetAtlas(ATLAS_CHECK)
    row._checkIcon = check

    -- Best first's score ("3/4"): how many of the scored filters the decor fits.
    -- Left of the collected check; the name gives way while it shows.
    local fit = row:CreateFontString(nil, "OVERLAY")
    HDG.UI.applyFontRole(fit, "small")
    HDG.Theme:Register(fit, "TextInfo")
    fit:SetPoint("RIGHT", row, "RIGHT", -FIT_RIGHT, 0)
    fit:SetWidth(FIT_WIDTH)
    fit:SetJustifyH("RIGHT")
    row._fitFs = fit

    -- Craftable star: small, tucked into the count column's top-right corner so it no
    -- longer eats its own slot -- the count number reads below-left of it.
    local star = row:CreateTexture(nil, "OVERLAY")
    star:SetSize(9, 9)
    -- Top-LEFT of the count column: a right-aligned number leaves the left side empty
    -- (esp. 1-2 digits), so the star tucks up there clear of the digits. Count column
    -- left edge is row-right -26 (RIGHT -4, width 22); star's right edge sits at -17.
    star:SetPoint("TOPRIGHT", row, "TOPRIGHT", -17, -1)
    star:SetDrawLayer("OVERLAY", 1)                       -- behind the count number, for wide (3-digit) counts
    star:SetAtlas(ATLAS_CRAFT_STAR)
    row._craftStar = star

    -- Dye droplets (up to 3): NOT Theme:Register'd (the dye color IS the color; a skinner would clobber it).
    row._droplets = {}
    for i = 1, 3 do
        local d = row:CreateTexture(nil, "OVERLAY")
        d:SetSize(8, 10)
        d:SetAtlas("dye-drop_32")
        d:Hide()
        row._droplets[i] = d
    end

    row._shownEdges = _buildShownEdges(row)
    row._destroyBtn = _buildDestroyOne(row)
end

-- Favourite heart (left edge) + count (right column) -- now independent. The count is
-- ed.shownCount: every copy owned, placed or stored, while browsing; copies in storage in
-- the Stored view, where Destroy acts, and on a dyed stack's row. Blank = none of those.
local function _paintFavAndCount(row, ed)
    if row._favStar then
        if ed.isFavorite then row._favStar:Show() else row._favStar:Hide() end
    end
    if row._storedCountFs then
        local c = ed.shownCount
        if c > 0 then
            row._storedCountFs:SetText(tostring(c))
            row._storedCountFs:Show()
        else
            row._storedCountFs:Hide()
        end
    end
end

-- Collected checkmark from ed.isCollected (canonical predicate via decor.isCollected).
local function _paintCheckmark(row, ed)
    if not row._checkIcon then return end
    if ed.isCollected then row._checkIcon:Show() else row._checkIcon:Hide() end
end

-- Name: uncollected -> accent, collected -> normal text. ed.name stays raw for search/toasts.
local function _paintName(row, ed)
    if not row._nameFs then return end
    row._nameFs:SetText(HDG.Theme:CollectionLabel(ed.isCollected, ed.name))
end

-- Dye droplets: ed.dyeColorIDs is the flat channel-ordered list (sparse 0/1/2, bake-collapsed).
-- Tinted via swatchColorStart.
local function _paintDroplets(row, ed)
    local ids = ed.dyeColorIDs
    for i = 1, 3 do
        local d = row._droplets[i]
        local dyeColorID = ids and ids[i]
        if dyeColorID then
            d:ClearAllPoints()
            d:SetPoint("RIGHT", row, "RIGHT", -44 - (i - 1) * 9, 0)
            local info = HDG.HousingCatalogObserver:GetDyeColorInfo(dyeColorID)
            if info and info.swatchColorStart then
                HDG.UI._TintTexture(d, info.swatchColorStart); d:SetAlpha(1)  -- data: the dye's actual swatch color (runtime)
            else
                HDG.UI._TintTexture(d, { r = 1, g = 1, b = 1 }); d:SetAlpha(0.2)  -- data: no dye -> blank swatch
            end
            d:Show()
        else
            d:Hide()
        end
    end
end

-- Best first's score on a base row: "3/4".
local function _showsFit(ed) return ed.fit ~= nil and not ed.isVariantRow end   -- exception(nullable): fit is nil outside Best first

local function _paintFit(row, ed)
    row._fitFs:SetShown(_showsFit(ed))
    if _showsFit(ed) then row._fitFs:SetText(ed.fit .. "/" .. ed.fitOf) end
end

-- Where the name stops: short of the dye droplets or the score, whichever the row has.
local function _nameRight(ed)
    if _showsFit(ed) then return NAME_RIGHT_FIT end
    local n = ed.dyeColorIDs and #ed.dyeColorIDs or 0   -- exception(nullable): only a dyed stack has dyes
    return n > 0 and NAME_RIGHT + n * 9 + 2 or NAME_RIGHT
end

-- Destroy 1 on the one selected row of the Destroy decor view, then the name in
-- what is left. Pressing it again and again takes one copy each time.
local function _paintDestroyAndName(row, ed)
    local right = _nameRight(ed)
    local shown = ed.inStoredMode and ed.pickState == "only" and ed.destroyableCount > 0
    row._destroyBtn:SetShown(shown)
    if shown then
        row._destroyBtn:SetPoint("RIGHT", row, "RIGHT", -right, 0)
        right = right + DESTROY_W + 4
    end
    row._nameFs:SetPoint("RIGHT", row, "RIGHT", -right, 0)
end

local function _paintShownEdges(row, on)
    for _, line in ipairs(row._shownEdges) do line:SetShown(on) end
end

-- A Best first heading ("Fits 3 of 4 (11)"): the label alone, in the accent colour.
local function _paintBandRow(row, ed)
    row._itemID, row._name = nil, nil
    row._nameFs:SetText(HDG.Theme:ColorCode("semantic.accent") .. ed.name .. "|r")
    row._nameFs:SetPoint("RIGHT", row, "RIGHT", -4, 0)
    row._favStar:Hide()
    row._storedCountFs:Hide()
    row._checkIcon:Hide()
    row._craftStar:Hide()
    row._fitFs:Hide()
    row._destroyBtn:Hide()
    _paintShownEdges(row, false)
    for i = 1, 3 do row._droplets[i]:Hide() end
end

-- Left = select (HDG.DecorPicks), right = favorite toggle. The handlers are file-level and read the
-- row's current data off the frame (row._ed): rows are rewired on every paint, and
-- two closures per paint were garbage on every scroll and refill (memory plan
-- 2026-10-19 sec 6).
local function _onDecorLeftClick(row)
    HDG.DecorPicks.Click(row._ed)
end

-- A row's right-click and the detail pane's Favorite button.
-- Toast reads state BEFORE dispatch (sync Store; order matters).
local function _toggleFavorite(itemID, name)
    local wasFav = HDG.Store:GetState().account.favorites[itemID]  -- exception(false-positive): top-level controller read
    HDG.Store:Dispatch({ type = HDG.Constants.ACTIONS.FAVORITE_TOGGLE, payload = { itemID = itemID } })
    HDG.Log:Info("decor_action", (wasFav and "Unfavorited: " or "Favorited: ") .. name)
end

local function _onDecorRightClick(row)
    _toggleFavorite(row._ed.itemID, row._ed.name)
end

local function _wireDecorClicks(row, ed)
    row._ed = ed
    if not ed.itemID then
        HDG.UI.WireLeftRightClick(row, nil, nil)
        return
    end
    HDG.UI.WireLeftRightClick(row, _onDecorLeftClick, _onDecorRightClick)
end

local function _paintDecorRow(row, ed)
    if ed.isBand then
        _paintBandRow(row, ed)
        return
    end
    row._itemID, row._name = ed.itemID, ed.name   -- R2 tooltip stamps
    _paintName(row, ed)
    _paintDroplets(row, ed)
    _paintFit(row, ed)
    _paintDestroyAndName(row, ed)
    _paintShownEdges(row, ed.pickState == "shown")
    _paintFavAndCount(row, ed)
    _paintCheckmark(row, ed)
    if row._craftStar then
        HDG.UI:PaintCraftStar(row._craftStar, ed.craftableState,
            HDG.Constants.RECIPE_STATE.NotARecipe)
    end
end

-- Clear all: every tick, the search box and the Destroy list, in one atomic
-- UI_FILTER_RESET. The filter strip's button and the chip strip's last chip.
local function _clearAllFilters()
    HDG.Store:Dispatch({ type = HDG.Constants.ACTIONS.UI_FILTER_RESET, payload = { tab = "decor" } })
end

-- One chip per tick above the list ("Colour: Red  x"): a click unticks it. The
-- strip's last chip is Clear all, lit so it reads apart from the filters: the same
-- UI_FILTER_RESET as the filter strip's button.
HDG.ChipStrip:RegisterCellKind("decorFilterChip", {
    constructor = function(parent, cfg)
        return HDG.ChipStrip:DefaultChipConstructor(parent, cfg)
    end,
    binder = function(chip, item, cfg)
        if not item then
            chip:Hide()
            chip:SetScript("OnClick", nil)
            return
        end
        HDG.UI:EnsureChipChrome(chip)
        chip:Show()
        chip:SetText(item.label)
        HDG.Theme:Register(chip, "Button", { variant = "chip", active = item.clearAll == true })
        chip:RegisterForClicks("LeftButtonUp")
        if item.clearAll then
            chip:SetScript("OnClick", _clearAllFilters)
            return
        end
        local tick = item.tick
        chip:SetScript("OnClick", function()
            HDG.Store:Dispatch({ type = HDG.Constants.ACTIONS.DECOR_TOGGLE_FILTER, payload = { tick = tick } })
        end)
    end,
    sizer = function(item, cfg)
        return HDG.ChipStrip:DefaultChipSizer({ label = item.label }, cfg)
    end,
})

HDG.Rows:Register("decorRow", {
    font    = "body",
    height  = 24,
    factory = HDG.UI.MakeRowFactory({
        layout     = _layoutDecorRow,
        paint      = _paintDecorRow,
        laidOutTag = "_decorLaidOut",
        selectedFn = function(ed) return ed.pickState ~= nil end,   -- stamped by the list (StampPicks)
        wire       = _wireDecorClicks,
        resetText  = { "_nameFs" },
        reset      = function(row)
            row._itemID, row._name = nil, nil  -- clear R2 tooltip stamps
            row._ed = nil                      -- the click handlers' row data
            if row._favStar   then row._favStar:Hide()   end
            if row._checkIcon then row._checkIcon:Hide() end
            if row._craftStar then row._craftStar:Hide() end
            if row._fitFs     then row._fitFs:Hide()     end
            -- pre-layout: _droplets nil until _layoutDecorRow runs on a fresh slot.
            if row._droplets then for i = 1, 3 do row._droplets[i]:Hide() end end
            if row._destroyBtn then row._destroyBtn:Hide() end
            if row._shownEdges then _paintShownEdges(row, false) end
        end,
    }),
    -- variantKey = itemID:<variant>|base (stamped by decor.items); itemID alone collides for variant rows.
    key     = function(ed) return ed.variantKey end,
})

-- ===== Controller lifecycle ==================================================

-- ===== Destroy stored-copies dialog =========================================
-- Custom modal with a stepper from 1 to every stored copy:
-- -100 / -10 / - / qty / + / +10 / +100. Asked for on Discord (2026-09-19):
-- clearing 49 copies was 48 clicks, and Soul has 3000 small tiles to clear. The
-- old 99 ceiling went with it -- a 3000-copy stack could never be emptied.
-- DestroyEntry's destroyAll flag is documented as "deletes all entries within the
-- stack", but Blizzard's own storage menu labels it "Destroy (5)"
-- (Blizzard_HousingCatalogEntry.lua bulkDestroyAmount) -- unverified which, so
-- every copy is its own call. The run belongs to Modules/HDGR_DestroyQueue.lua,
-- which paces the calls and counts a copy only when the item's owned total
-- confirms it (a 101-copy burst once kept 22 while the client counted all 101).
-- The dialog stays open on the confirmed done/total counter, with Cancel turned
-- into Stop, until the run ends.
-- Destruction is irreversible; layered guards:
--   1. Show: refuse without valid entryID + count.
--   2. Show: max = destroyableInstanceCount (the per-variant stored copies).
--   3. Steps: clamp into 1..max before mutating qty.
--   4. Render: refreshDestroyDialog re-clamps qty each paint.
--   5. Click: snapshot entryID/name/q into locals (HOUSING_STORAGE_ENTRY_UPDATED
--      dispatches synchronously inside DestroyEntry -- can't read stale state).
--   6. Click: type-validate q; math.floor.
--   7. Click: re-resolve live destroyable count; clamp DOWN only.
--   8. Click: disable Destroy button for the run (double-click guard).
--   9. Run: pcall each DestroyEntry; the first error stops sending (DestroyQueue).
--  10. Hide: stops a run in progress, then clears entryID + name.

local _destroyDialog
local _destroyState = { qty = 1, max = 1, entryID = nil, name = nil, itemID = nil, variantKey = nil }

-- Snapshot destroy params; returns nil on any invalid input (destruction must not proceed ambiguously).
local function validateDestroyArgs(entryID, q, max)
    if entryID == nil then return nil end
    if type(q)   ~= "number" or q ~= q then return nil end   -- nil / NaN
    if type(max) ~= "number" or max < 1 then return nil end
    q = math.floor(q)
    if q < 1 then return nil end
    if q > max then q = max end
    return q
end

-- One stepper button, placed by its offset from the quantity in the middle.
local function _stepperButton(row, label, font, width, xOffset)
    local b = HDG.UI:Button(row, label, font)
    b._hdgrVariant = "tertiary"
    HDG.Theme:Register(b, "Button")
    b:SetSize(width, 32)
    b:ClearAllPoints()
    b:SetPoint("CENTER", row, "CENTER", xOffset, 0)
    return b
end

local function buildDestroyDialog()
    local f = CreateFrame("Frame", "HDGR_DestroyConfirmDialog", _G.UIParent, "BackdropTemplate")   -- exception(boundary): UIParent strata; global name for WoW frame-stacking
    f:SetSize(440, 320)
    f:SetPoint("CENTER")
    f:SetFrameStrata("DIALOG")
    f:SetMovable(true); f:EnableMouse(true); f:SetClampedToScreen(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    -- The Frame skinner paints surface.panel + border.default via
    -- setBackdrop (Theme.lua:253). HDG.UI:CopyDialog uses the same.
    -- There is no "Panel" skinner registered -- that silently no-ops.
    HDG.Theme:Register(f, "Frame")
    f:Hide()

    f.titleFs = f:CreateFontString(nil, "OVERLAY")
    HDG.UI.applyFontRole(f.titleFs, "heading")
    HDG.Theme:Register(f.titleFs, "Text")
    f.titleFs:SetPoint("TOP", 0, -18)
    f.titleFs:SetWidth(400)
    f.titleFs:SetJustifyH("CENTER")
    f.titleFs:SetSpacing(2)

    f.bigWarnFs = f:CreateFontString(nil, "OVERLAY")   -- semantic.error; destructive-action emphasis
    HDG.UI.applyFontRole(f.bigWarnFs, "subheading")
    HDG.Theme:Register(f.bigWarnFs, "Text")
    f.bigWarnFs:SetPoint("TOP", f.titleFs, "BOTTOM", 0, -16)
    f.bigWarnFs:SetWidth(400)
    f.bigWarnFs:SetJustifyH("CENTER")

    -- Sub note: friendly elaboration on the irreversibility.
    f.subNoteFs = f:CreateFontString(nil, "OVERLAY")
    HDG.UI.applyFontRole(f.subNoteFs, "body")
    HDG.Theme:Register(f.subNoteFs, "TextDim")
    f.subNoteFs:SetPoint("TOP", f.bigWarnFs, "BOTTOM", 0, -6)
    f.subNoteFs:SetWidth(400)
    f.subNoteFs:SetJustifyH("CENTER")
    f.subNoteFs:SetSpacing(2)

    -- Stepper row: anchored from BOTTOM so position is fixed regardless of warning text wrap.
    local stepperRow = CreateFrame("Frame", nil, f)
    stepperRow:SetSize(380, 32)
    stepperRow:SetPoint("BOTTOM", 0, 76)
    f.stepperRow = stepperRow

    f.minus100Btn = _stepperButton(stepperRow, "-100", "body", 50, -162)
    f.minus10Btn  = _stepperButton(stepperRow, "-10",  "body", 44, -106)
    f.minusBtn    = _stepperButton(stepperRow, "-",    "heading", 32, -56)

    f.qtyFs = stepperRow:CreateFontString(nil, "OVERLAY")
    HDG.UI.applyFontRole(f.qtyFs, "heading")
    HDG.Theme:Register(f.qtyFs, "Text")
    f.qtyFs:SetPoint("CENTER", stepperRow, "CENTER", 0, 0)
    f.qtyFs:SetWidth(200)   -- wide enough for a run's "3000/3000" counter
    f.qtyFs:SetJustifyH("CENTER")

    f.plusBtn    = _stepperButton(stepperRow, "+",    "heading", 32, 56)
    f.plus10Btn  = _stepperButton(stepperRow, "+10",  "body", 44, 106)
    f.plus100Btn = _stepperButton(stepperRow, "+100", "body", 50, 162)

    f.stepperMaxFs = f:CreateFontString(nil, "OVERLAY")
    HDG.UI.applyFontRole(f.stepperMaxFs, "small")
    HDG.Theme:Register(f.stepperMaxFs, "TextDim")
    f.stepperMaxFs:SetPoint("TOP", stepperRow, "BOTTOM", 0, -4)
    f.stepperMaxFs:SetWidth(400)
    f.stepperMaxFs:SetJustifyH("CENTER")

    f.destroyBtn = HDG.UI:Button(f, "Destroy", "body")
    f.destroyBtn._hdgrVariant = "tertiary"
    f.destroyBtn._textTone = "error"
    HDG.Theme:Register(f.destroyBtn, "Button")
    f.destroyBtn:SetSize(140, 30)
    f.destroyBtn:SetPoint("BOTTOMLEFT", 50, 24)

    f.cancelBtn = HDG.UI:Button(f, "Cancel", "body")
    f.cancelBtn._hdgrVariant = "tertiary"
    HDG.Theme:Register(f.cancelBtn, "Button")
    f.cancelBtn:SetSize(140, 30)
    f.cancelBtn:SetPoint("BOTTOMRIGHT", -50, 24)
    -- Hiding stops a run (OnHide below), so Cancel and Stop are the same click.
    f.cancelBtn:SetScript("OnClick", function() f:Hide() end)

    -- OnHide: stop any run in progress, then clear state + re-enable Destroy
    -- (prevents stale reuse by a future Show). A dialog hidden by anything --
    -- Cancel/Stop, or the whole UI toggled off -- must not keep destroying out
    -- of sight with no Stop button on screen.
    f:SetScript("OnHide", function()
        HDG.DestroyQueue:Stop()
        _destroyState.itemID     = nil
        _destroyState.variantKey = nil
        _destroyState.entryID    = nil
        _destroyState.name    = nil
        _destroyState.qty     = 1
        if f.destroyBtn and f.destroyBtn.SetEnabled then
            f.destroyBtn:SetEnabled(true)
        end
    end)

    return f
end

-- The six step buttons, shown for choosing and hidden while a run counts.
local function _stepButtons(f)
    return { f.minus100Btn, f.minus10Btn, f.minusBtn, f.plusBtn, f.plus10Btn, f.plus100Btn }
end

-- Choosing: "Destroy N copies of <Name>?" over the stepper.
local function _paintDestroyStepper(f, st)
    -- Coerce garbage state: shouldn't happen via Show/+/- paths but guards future callers.
    if type(st.qty) ~= "number" then st.qty = 1 end
    if type(st.max) ~= "number" or st.max < 1 then st.max = 1 end
    if st.qty < 1       then st.qty = 1       end
    if st.qty > st.max  then st.qty = st.max  end
    f.titleFs:SetText(string.format("Destroy %d %s of\n%s%s|r?",
        st.qty, st.qty == 1 and "copy" or "copies",
        HDG.Theme:ColorCode("semantic.accent"), st.name or "this decor"))
    f.subNoteFs:SetText(
        "Destroyed decor is gone permanently.\n" ..
        "If this was a mistake, Vamoose is very sorry -- there is nothing he can do.")
    f.qtyFs:SetText(tostring(st.qty))
    f.stepperMaxFs:SetText(string.format("of %d stored %s", st.max, st.max == 1 and "copy" or "copies"))
    local canDown, canUp = st.qty > 1, st.qty < st.max
    for i, b in ipairs(_stepButtons(f)) do   -- first three step down, last three up
        b:Show()
        if i <= 3 then b:SetEnabled(canDown) else b:SetEnabled(canUp) end
    end
    f.destroyBtn:Show()
    f.cancelBtn:SetText("Cancel")
end

-- Running: the counter replaces the stepper, Destroy goes, and Cancel becomes
-- Stop. While the server has paused taking destroys the note says so -- a
-- counter standing still for seconds otherwise reads as stuck.
local function _paintDestroyProgress(f, run)
    f.titleFs:SetText(string.format("Destroying %d %s of\n%s%s|r",
        run.total, run.total == 1 and "copy" or "copies",
        HDG.Theme:ColorCode("semantic.accent"), run.name))
    if run.waiting then
        f.subNoteFs:SetText(HDG.Theme:ColorCode("semantic.warning") ..
            "The game has paused destroys for a moment.|r\nHDG keeps trying every few seconds -- Stop ends the run.")
    else
        f.subNoteFs:SetText("Stop ends the run. Copies already destroyed stay destroyed.")
    end
    f.qtyFs:SetText(string.format("%d/%d", run.done, run.total))
    f.stepperMaxFs:SetText("destroyed so far")
    for _, b in ipairs(_stepButtons(f)) do b:Hide() end
    f.destroyBtn:Hide()
    f.cancelBtn:SetText("Stop")
end

local function refreshDestroyDialog()
    if not _destroyDialog then return end
    local f = _destroyDialog
    -- The warning is coloured error so the hierarchy reads loud-then-quiet.
    f.bigWarnFs:SetText(HDG.Theme:ColorCode("semantic.error") .. "WARNING: This cannot be undone.|r")
    local run = HDG.Selectors:Call("decor.destroyProgress", HDG.Store:GetState(), {})  -- exception(false-positive): top-level controller read, not a row factory
    if run then
        _paintDestroyProgress(f, run)
    else
        _paintDestroyStepper(f, _destroyState)
    end
end

-- ===== Destroy runs (Modules/HDGR_DestroyQueue.lua) =========================
-- The queue sends and confirms. This controller starts runs, paints the dialog
-- from session.destroying, and when a run ends drops a row it emptied from the
-- selection and closes the dialog. DecorController._destroyTarget = the row the
-- running destroy belongs to, for that rule.

-- Did the run empty its row? Only then does the row leave the selection: it drops
-- out of the Stored list. Copies left over (Destroy 1 taking one of five) are the
-- player's selection to keep, as is any other row -- a run outlasts the click by
-- seconds.
local function _emptiedRow(target)
    local state = HDG.Store:GetState()  -- exception(false-positive): top-level controller read, not a row factory
    local _, left = HDG.Selectors:Call("decor.destroyTarget", state, {})(target.itemID, target.variantKey)
    return (left or 0) == 0  -- exception(nullable): no catalog row left = nothing left
end

-- Hold the Destroy decor list still from its first destroy on: it sorts by
-- stored count, and a re-sort after each destroy slides a different row under
-- the cursor. Pins the counts the list is sorted by right now, before this
-- destroy moves them; leaving the tab lets it re-sort (DECOR_PIN_STORED_SORT).
local function _pinStoredSort()
    local state = HDG.Store:GetState()  -- exception(false-positive): top-level controller read, not a row factory
    if HDG.Selectors:Call("decor.pinnedSortCounts", state, {}) then return end   -- pinned since the player came to the tab
    local counts = {}
    for _, row in ipairs(HDG.Selectors:Call("decor.items", state, {})) do
        counts[row.variantKey] = row.destroyableCount
    end
    HDG.Store:Dispatch({ type = HDG.Constants.ACTIONS.DECOR_PIN_STORED_SORT, payload = { counts = counts } })
end

-- target = { entryID, name, itemID, variantKey }. Starts a run, or adds to the
-- running one for the same row. False, with a message, while another row's runs.
function DecorController:_StartDestroy(target, count)
    _pinStoredSort()
    if not HDG.DestroyQueue:Start(target, count) then
        HDG.Log:Info("decor_action", "Another destroy is still running -- let it finish or Stop it")
        return false
    end
    self._destroyTarget = target
    return true
end

-- The run ended (session.destroying went nil): drop a row it emptied and
-- close the dialog. Hiding the dialog re-enters OnHide -> DestroyQueue:Stop,
-- which finds no run and does nothing.
function DecorController:_OnDestroyEnded()
    local target = self._destroyTarget
    self._destroyTarget = nil
    if target and _emptiedRow(target) then HDG.DecorPicks.Drop(target.itemID, target.variantKey) end
    if _destroyDialog then _destroyDialog:Hide() end
end

-- DECOR_DESTROY_PROGRESS: repaint while the run goes; tidy up once it ends. A
-- frame later, because tidying up dispatches, and a dispatch may not run nested
-- inside another action's subscriber.
function DecorController:_OnDestroyProgress(payload)
    if payload.total then return refreshDestroyDialog() end
    C_Timer.After(0, function() DecorController:_OnDestroyEnded() end)
end

-- Subscribed at file load, like the quantity picker's: a Destroy 1 run
-- has no dialog, and its end still has to be handled whether or not the main
-- window was ever built.
HDG.Store:Subscribe(function(actionType, _, action)
    if actionType == HDG.Constants.ACTIONS.DECOR_DESTROY_PROGRESS then
        DecorController:_OnDestroyProgress(action.payload)
    end
end)

-- The selected row's Destroy 1: one copy of that row's own variant, no
-- dialog. Same gate as the Destroy button (Stored filter on), the same target
-- rule (decor.destroyTarget) and the same queue, so it logs and confirms the same
-- way. Clicking faster than the game confirms adds to the running destroy for
-- that row; another row's run refuses it.
function DecorController:_DestroyOneFromRow(itemID, variantKey, name)
    local state = HDG.Store:GetState()  -- exception(false-positive): top-level controller method (not a row factory)
    if HDG.Selectors:Call("decor.onlyStored", state, {}) ~= true then
        HDG.Log:Info("decor_action", "Turn on the Destroy decor filter to destroy from the list")
        return
    end
    if not HDG.Selectors:Call("decor.isStored", state, {})(itemID) then return end   -- nothing stored, or a unique trophy
    local entryID, count = HDG.Selectors:Call("decor.destroyTarget", state, {})(itemID, variantKey)
    if not entryID or count < 1 then return end   -- exception(nullable): this variant has no stored copy
    self:_StartDestroy({ entryID = entryID, name = name, itemID = itemID, variantKey = variantKey }, 1)
end

-- Move the quantity by `delta`, clamped into 1..max: a +10 near the top lands on
-- max rather than refusing, so the tens are always one click from either end.
local function _stepDestroyQty(delta)
    local st = _destroyState
    st.qty = math.max(1, math.min(st.max, st.qty + delta))
    refreshDestroyDialog()
end

local function ShowDestroyStepperDialog(sel)
    if type(sel) ~= "table" then return end
    local entryID = sel.entryID
    local name    = sel.name or "this decor"
    -- Guard: nothing destroyable -> refuse. Belt-and-braces with decor.showDestroyButton binding.
    local liveMax = math.floor(sel.destroyableInstanceCount or 0)
    if not entryID or liveMax < 1 then return end

    if not _destroyDialog then _destroyDialog = buildDestroyDialog() end
    local f  = _destroyDialog
    -- A run is going: bring its counter back rather than start a second one.
    -- Paint first: a run started by Destroy 1 never painted this dialog,
    -- and an old paint shows a live Destroy button whose click would Stop the run.
    if HDG.DestroyQueue:IsRunning() then refreshDestroyDialog(); f:Show(); f:Raise(); return end
    local st = _destroyState
    st.max     = liveMax
    st.qty     = 1
    st.entryID = entryID
    st.name    = name
    st.itemID  = sel.itemID
    -- The dialog destroys the selected row's variant (decor.selectedItem ->
    -- decor.destroyTarget), so the run remembers which row that was.
    st.variantKey = HDG.Selectors:Call("decor.selectedVariantKey", HDG.Store:GetState(), {})  -- exception(false-positive): top-level controller read, not a row factory

    f.minus100Btn:SetScript("OnClick", function() _stepDestroyQty(-100) end)
    f.minus10Btn:SetScript("OnClick",  function() _stepDestroyQty(-10)  end)
    f.minusBtn:SetScript("OnClick",    function() _stepDestroyQty(-1)   end)
    f.plusBtn:SetScript("OnClick",     function() _stepDestroyQty(1)    end)
    f.plus10Btn:SetScript("OnClick",   function() _stepDestroyQty(10)   end)
    f.plus100Btn:SetScript("OnClick",  function() _stepDestroyQty(100)  end)
    f.destroyBtn:SetScript("OnClick", function()
        local q = validateDestroyArgs(_destroyState.entryID, _destroyState.qty, _destroyState.max)
        if not q then f:Hide(); return end
        -- q is already clamped to the per-variant numStored (max). We deliberately do NOT
        -- re-gate on GetCatalogEntryInfo(entryID).destroyableInstanceCount: on the base/undyed
        -- (vid=0) entry that field is an off-by-one AGGREGATE, which would leave the last undyed
        -- copy undestroyable. Any stale over-count is absorbed by DestroyEntry's graceful no-op.
        f.destroyBtn:SetEnabled(false)   -- guard 8: double-click guard for the run
        -- The run copies what it needs, so the synchronous storage events it fires
        -- cannot read half-updated dialog state.
        DecorController:_StartDestroy({ entryID = _destroyState.entryID, name = _destroyState.name,
            itemID = _destroyState.itemID, variantKey = _destroyState.variantKey }, q)
    end)
    refreshDestroyDialog()
    f:Show(); f:Raise()
end

function DecorController:Wire(rootFrame)
    local searchBox = HDG.UI.WireSearchBox(rootFrame, "decorPanel.search", "decor", "searchQuery")

    self:_wireListBox(rootFrame)
    HDG.DecorPicks.Wire(rootFrame)
    self:_wireFilterStrip(rootFrame)
    self:_wireFilterChips(rootFrame)

    -- Clear all: every tick, the search box and the Destroy list, in one atomic
    -- UI_FILTER_RESET. The menus' own Clear rows dispatch from the menu.
    HDG.UI.OnClick(rootFrame, "decorPanel.resetFilters", function()
        _clearAllFilters()
        if searchBox and searchBox.SetText then searchBox:SetText("") end
    end)

    self:_wireNoteBox(rootFrame)

    -- Destroy button: opens the stepper dialog.
    local destroyBtn = HDG.UI.W(rootFrame, "decorDetailPanel.destroyBtn")
    if destroyBtn and destroyBtn.SetScript then
        destroyBtn:SetScript("OnClick", function()
            local state = HDG.Store:GetState()  -- exception(false-positive): top-level controller method (not a row factory)
            local sel = HDG.Selectors:Call("decor.selectedItem", state, {})
            if not (sel and sel.entryID and (sel.destroyableInstanceCount or 0) > 0) then return end
            ShowDestroyStepperDialog(sel)
        end)
    end

    self:_wireCart(rootFrame)
    self:_wireFavorite(rootFrame)
    self:_wireLinkAndQueue(rootFrame)
    self:_wireVendorNav(rootFrame)
    self:_wireQuestSteps(rootFrame)
    self:_wireVendorHyperlink(rootFrame)
end

-- ===== Wire sub-wirings (extracted from DecorController:Wire) ===============

-- |Hhdgrvendor:<npcID>|h click: route to this vendor in Acquire (vendor view).
-- Closes the #1 cross-tab journey (UX review 2026-06-10): source line -> vendor.
local function _parseVendorLink(link)
    local kind, payload = strsplit(":", link or "", 2)
    if kind ~= "hdgrvendor" or not payload or payload == "" then return nil end
    return tonumber(payload)
end

-- One code path with the zone scanner + shopping list jumps: filter reset, vendor
-- mode, the full SelectVendor stamp (this used to set only selectedNpcID, so the
-- previous vendor's item selection survived the jump).
local function _onVendorLinkClick(_, link)
    local npcID = _parseVendorLink(link)
    if not npcID then return end
    CH.Mechanics.JumpToVendor(npcID, nil, nil)
end

-- The click hint the way every HDG tooltip draws one (TooltipEngine.AppendClickHints).
local VENDOR_LINK_HINTS = { leftText = "View this vendor in Acquire" }

local function _onVendorLinkEnter(self, link)
    if not _parseVendorLink(link) then return end
    local lines = {}
    HDG.TooltipEngine.AppendClickHints(lines, VENDOR_LINK_HINTS)
    HDG.TooltipEngine:Show(self, { anchor = "ANCHOR_CURSOR", extraLines = lines })
end

function DecorController:_wireVendorHyperlink(rootFrame)
    HDG.UI.WireHyperlinkHost(rootFrame, "decorDetailPanel.itemSource", _onVendorLinkClick, _onVendorLinkEnter)
end

-- List box: arrow keys, and the selection stamped on its rows from the Store.
function DecorController:_wireListBox(rootFrame)
    local listBox = HDG.UI.W(rootFrame, "decorPanel.list")
    if listBox and listBox.EnableKeyboard then
        listBox:EnableKeyboard(true)
        listBox:SetScript("OnKeyDown", function(self, key)
                if key ~= "UP" and key ~= "DOWN" then
                    self:SetPropagateKeyboardInput(true)
                    return
                end
                self:SetPropagateKeyboardInput(false)
                HDG.DecorPicks.Step(key == "DOWN" and 1 or -1)
            end)
    end

    -- By variantKey: a decor's dyed rows share its itemID.
    if listBox and listBox.WireStoreSelectionSync then
        listBox:WireStoreSelectionSync("session.ui.decor.selectedVariantKey",
            function(ed, key) return key ~= nil and ed.variantKey == key end,
            function()
                local states = HDG.Selectors:Call("decor.pickStates", HDG.Store:GetState(), {})  -- exception(false-positive): top-level controller read, not a row factory
                return function(ed) return states[ed.variantKey] end
            end)
    end
end

-- The filter strip's switches and the buttons that tick for the player. The
-- filter menus wire themselves (dropdown `dispatch`).
function DecorController:_wireFilterStrip(rootFrame)
    local A = HDG.Constants.ACTIONS
    -- Decor | Pets, and Every filter | Best first: view settings, written through
    -- the generic transient.
    for _, mode in ipairs({ "decor", "pets" }) do
        HDG.UI.OnClick(rootFrame, "decorPanel.mode_" .. mode, function()
            CH.Mechanics.SetUITransientView("decor", "mode", mode)
        end)
    end
    for _, match in ipairs({ "all", "best" }) do
        HDG.UI.OnClick(rootFrame, "decorPanel.match_" .. match, function()
            CH.Mechanics.SetUITransientView("decor", "match", match)
        end)
    end
    -- The Decor Browser heading's Uncollected button is the Collection menu's tick.
    HDG.UI.OnClick(rootFrame, "decorPanel.onlyUncollectedToggle", function()
        HDG.Store:Dispatch({ type = A.DECOR_TOGGLE_FILTER,
                             payload = { tick = HDG.DecorFilters.Tick("status", "uncollected") } })
    end)
    -- The What row's New in button is the Collection menu's tick too.
    HDG.UI.OnClick(rootFrame, "decorPanel.newInToggle", function()
        HDG.Store:Dispatch({ type = A.DECOR_TOGGLE_FILTER,
                             payload = { tick = HDG.DecorFilters.Tick("status", "new") } })
    end)
    HDG.UI.OnClick(rootFrame, "decorPanel.onlyStoredToggle", function()
        HDG.Store:Dispatch({ type = A.DECOR_TOGGLE_ONLY_STORED })
    end)
    HDG.UI.OnClick(rootFrame, "decorDetailPanel.myTagsBtn", function(btn)
        local id = HDG.Selectors:Call("decor.selectedItemID", HDG.Store:GetState(), {})  -- exception(false-positive): top-level controller method (not a row factory)
        HDG.UI.ShowMyTagsMenu(btn, { id })
    end)
    -- Find similar: the selected piece's own words become the filters.
    HDG.UI.OnClick(rootFrame, "decorDetailPanel.findSimilarBtn", function()
        local id = HDG.Selectors:Call("decor.selectedItemID", HDG.Store:GetState(), {})  -- exception(false-positive): top-level controller method (not a row factory)
        local row = id and HDG.HousingCatalogObserver:GetRow(id)
        if not row then return end   -- exception(nullable): nothing selected, or the catalog is cold
        local ticks = HDG.DecorFilters.SimilarTicks(row)
        if next(ticks) == nil then
            HDG.Log:Info("decor_action", row.name .. " has no keywords to match on yet")
            return
        end
        HDG.Store:Dispatch({ type = A.DECOR_FIND_SIMILAR, payload = { ticks = ticks } })
    end)
end

-- The chip strip publishes its real wrapped height to session.ui.decor.chipsHeight;
-- decor.gridRows reads it to size the chips' row exactly. Deferred + deduped so the
-- publish -> relayout -> re-measure cycle converges (the Recipes run strip's pattern).
function DecorController:_wireFilterChips(rootFrame)
    local chips = HDG.UI.W(rootFrame, "decorChipsPanel.chips")
    if not (chips and chips._chipStripCfg) then return end   -- exception(boundary): headless mock builds no ChipStrip
    chips._chipStripCfg.onMeasure = function(h)
        h = math.ceil(h or 0)   -- exception(boundary): FlowContainer reports nil before its first layout
        if h == HDG.Store:GetState().session.ui.decor.chipsHeight then return end  -- exception(false-positive): top-level controller read
        if not _G.RunNextFrame then return end   -- exception(boundary): pre-12.0 / headless
        -- RunNextFrame defers past the in-flight FlowContainer layout (no re-entrant
        -- dispatch), then publishes the measured height and reflows.
        _G.RunNextFrame(function()
            if h == HDG.Store:GetState().session.ui.decor.chipsHeight then return end  -- exception(false-positive): top-level controller read
            CH.Mechanics.SetUITransientView("decor", "chipsHeight", h)
            HDG:RefreshMainWindow()
        end)
    end
end

-- (Dye-variant swatch wiring removed with the in-card variant strip. Owned
-- dyed-variant ROWS still select via selectedVariantKey in the row factory above.)

-- Note editbox: per-keystroke dispatch. Race guard: _lastBoundItemID tracks which item
-- is displayed; OnTextChanged skips when displayed item doesn't match selection.
function DecorController:_wireNoteBox(rootFrame)
    HDG.ControllerHelpers.Mechanics.WireNoteBox(
        HDG.UI.W(rootFrame, "decorDetailPanel.note"),
        function() return HDG.Store:GetState().session.ui.decor.selectedItemID end,  -- exception(false-positive): top-level controller read
        "itemID", "NOTE_CLEAR", "NOTE_SET")
end

-- + Shopping list: the selected item onto the shopping list with no vendor (its "(any vendor)" group).
function DecorController:_wireCart(rootFrame)
    HDG.UI.OnClick(rootFrame, "decorDetailPanel.cartBtn", function()
        local item = HDG.Selectors:Call("decor.selectedItem", HDG.Store:GetState(), {})  -- exception(false-positive): top-level controller click, not a row factory
        if not item then return end  -- exception(nullable): no item selected, or its catalog row not loaded
        CH.Mechanics.AddToShoppingList(item.itemID, nil, "decor cart")
    end)
end

-- Link and Queue recipe, for the selected piece.
function DecorController:_wireLinkAndQueue(rootFrame)
    local function selected()
        return HDG.Selectors:Call("decor.selectedItem", HDG.Store:GetState(), {})  -- exception(false-positive): top-level controller click, not a row factory
    end
    HDG.UI.OnClick(rootFrame, "decorDetailPanel.linkBtn", function()
        HDG.UI.LinkItemInChat(selected().itemID)
    end)
    HDG.UI.OnClick(rootFrame, "decorDetailPanel.queueBtn", function()
        local item = selected()
        HDG.UI.QueueRecipe(item.itemID, item.itemID, item.name)
    end)
end

function DecorController:_wireFavorite(rootFrame)
    HDG.UI.OnClick(rootFrame, "decorDetailPanel.favoriteBtn", function()
        local item = HDG.Selectors:Call("decor.selectedItem", HDG.Store:GetState(), {})  -- exception(false-positive): top-level controller click, not a row factory
        _toggleFavorite(item.itemID, item.name)
    end)
end

-- The decor's map vendor -- the same Waypoint and Show on Map as Shop by Vendor. Both
-- are enabled only with a mapped vendor (decor.selectedItemHasVendorWaypoint).
local function _mapVendor()
    return HDG.Selectors:Call("decor.selectedItem", HDG.Store:GetState(), {}).vendor  -- exception(false-positive): top-level controller click, not a row factory
end

function DecorController:_wireVendorNav(rootFrame)
    HDG.UI.WireVendorNav(rootFrame, "decorDetailPanel.waypointBtn", "decorDetailPanel.showOnMapBtn", _mapVendor)
end

-- Quest steps: Decor Quests on the selected decor (decorQuests.decorTabShow), its steps on
-- screen. Shown only for a decor a quest gives (decorQuests.decorTabHasSteps).
function DecorController:_wireQuestSteps(rootFrame)
    HDG.UI.OnClick(rootFrame, "decorDetailPanel.questStepsBtn", function()
        CH.Mechanics.JumpToDecorQuests(HDG.Selectors:Call("decorQuests.decorTabShow", HDG.Store:GetState(), {}))  -- exception(false-positive): top-level controller click, not a row factory
    end)
end

function DecorController:Refresh(rootFrame, ctx)
    -- Bindings push values; nothing imperative needed.
end

HDG.Controllers:Register("decor", DecorController)
