-- HDGR_Controller_Pets.lua
-- ============================================================================
-- Pets, the other half of the Decor screen: the list as names and as pictures, Full view's
-- strip, the chips, and the box's buttons. What each shows is UI/HDGR_Selectors_Pets.lua.
-- Playing a move or a sound is not state: those clicks drive the stage directly.

HDG = HDG or {}
HDG.Controller_Pets = HDG.Controller_Pets or {}
local PetsController = HDG.Controller_Pets

local CH   = HDG.ControllerHelpers
local A    = HDG.Constants.ACTIONS
local PETS = HDG.Constants.PETS
local PF   = HDG.PetFilters
local Pictures = HDG.DecorStageController.Pictures

local function _read(selector)
    return HDG.Selectors:Call(selector, HDG.Store:GetState(), {})
end
local function _setDecor(key, value) CH.Mechanics.SetUITransientView("decor", key, value) end
local function _dispatch(action, payload) HDG.Store:Dispatch({ type = A[action], payload = payload or {} }) end

local function _select(speciesID) _setDecor("selectedSpeciesID", speciesID) end
local function _onPetClick(frame) _select(frame._ed.speciesID) end

-- The pet on the picture, as last read from the Store: names and pictures both mark it.
local _shownID
local function _isShown(ed) return ed.speciesID ~= nil and ed.speciesID == _shownID end

-- ===== The list as names =====================================================

local function _layoutPetRow(row)
    row._iconTex = row:CreateTexture(nil, "ARTWORK", nil, 2)   -- over the row's gloss
    row._iconTex:SetSize(18, 18)
    row._iconTex:SetPoint("LEFT", 4, 0)
    row._outFs = HDG.UI.RowText(row, "small", "TextSuccess", "RIGHT")
    row._outFs:SetPoint("RIGHT", -6, 0)
    row._nameFs = HDG.UI.RowText(row, "body", "Text", "LEFT")
    row._nameFs:SetPoint("LEFT", row, "LEFT", 28, 0)
    row._nameFs:SetPoint("RIGHT", row._outFs, "LEFT", -6, 0)
    row._nameFs:SetWordWrap(false)
    HDG.TooltipEngine:Attach(row, HDG.TooltipRecipes.PetRow)
end

local function _paintPetRow(row, ed)
    row._ed = ed
    row._iconTex:SetShown(not ed.isBand)
    row._outFs:SetText(ed.isOut and HDG.Locale:Get("PETS_OUT_NOW") or "")
    if ed.isBand then   -- how well what follows fits the ticked rooms and moods
        row._nameFs:SetText(HDG.Theme:ColorCode("semantic.accent") .. ed.name .. "|r")
        return
    end
    row._iconTex:SetTexture(ed.icon)
    row._nameFs:SetText(ed.displayName)
end

HDG.Rows:Register("petRow", {
    font    = "body",
    height  = 24,
    factory = HDG.UI.MakeRowFactory({
        layout     = _layoutPetRow,
        paint      = _paintPetRow,
        laidOutTag = "_petLaidOut",
        selectedFn = _isShown,
        clicks     = "LeftButtonUp",
        wire       = function(row, ed) row:SetScript("OnClick", not ed.isBand and _onPetClick or nil) end,
        resetText  = { "_nameFs", "_outFs" },
        reset      = function(row) row._ed = nil end,
    }),
    -- One row per species: a player can own several of the same pet, but they are
    -- the same size and the same picture, so the list shows one.
    key     = function(ed) return ed.bandKey or ed.speciesID end,
})

-- ===== The list as pictures, and Full view's strip ===========================

local PARTS = { "bg", "icon", "_nameFs" }

HDG.CardGrid:RegisterCellKind("petPicture", {
    template = "Button",
    initFunc = function(cell, ed, cfg)
        if not cell._laidOut then
            Pictures.Layout(cell, cfg)
            cell:SetScript("OnClick", _onPetClick)
            HDG.TooltipEngine:Attach(cell, HDG.TooltipRecipes.PetRow)
            cell._laidOut = true
        end
        cell:Show()
        cell._ed = ed
        if ed.isBand then return Pictures.PaintHeading(cell, ed, PARTS) end
        Pictures.ShowParts(cell, cfg, PARTS)
        HDG.CardGrid:PaintIcon(cell, ed.icon)
        HDG.CardGrid:PaintSelected(cell, _isShown(ed))
        cell._nameFs:SetText(ed.isOut and HDG.Theme:ColorCode("semantic.success") .. ed.displayName .. "|r" or ed.displayName)
    end,
    resetFunc = function(_pool, cell) cell._ed = nil end,
})

HDG.CardGrid:RegisterCellKind("petStripPicture", {
    template = "Button",
    initFunc = function(cell, ed)
        if not cell._laidOut then
            Pictures.LayoutStrip(cell, _onPetClick)
            cell._laidOut = true
        end
        cell._ed = ed
        HDG.CardGrid:PaintIcon(cell, ed.icon)
        HDG.CardGrid:PaintSelected(cell, ed.isShown)
    end,
})

-- ===== Chips ==================================================================

-- A chipStrip cell kind whose chip is one button: onClick(chip, item).
local function _chipKind(name, isActive, onClick)
    HDG.ChipStrip:RegisterCellKind(name, {
        constructor = function(parent, cfg) return HDG.ChipStrip:DefaultChipConstructor(parent, cfg) end,
        binder = function(chip, item)
            HDG.PetMoves.StopLine(chip)   -- pooled: a line mid-way must not survive a rebind
            if not item then
                chip:Hide()
                chip:SetScript("OnClick", nil)
                return
            end
            HDG.UI:EnsureChipChrome(chip)
            chip:Show()
            chip:SetText(item.label)
            HDG.Theme:Register(chip, "Button", { variant = "chip", active = isActive(item) })
            chip:RegisterForClicks("LeftButtonUp")
            chip:SetScript("OnClick", function(self) onClick(self, item) end)
        end,
        sizer = function(item, cfg) return HDG.ChipStrip:DefaultChipSizer({ label = item.label }, cfg) end,
    })
end

-- Under the search: a tick, which the click removes, or a kind the typed letters could
-- mean, which it adds.
_chipKind("petFilterChip", function(item) return item.tick ~= nil end, function(_, item)
    if item.tick then return _dispatch("PETS_TOGGLE_FILTER", { tick = item.tick }) end
    _dispatch("PETS_ADD_KIND", { kind = item.addKind })
end)
-- Also knows: the click plays it.
_chipKind("petAlsoChip", function() return false end, function(_, item)
    HDG.UI:PetStage():PlayPhase(item.animID, 0)
end)

-- ===== Its sound ==============================================================

local _soundAt = {}   -- [first kit] = which of the voice's sounds played last

-- The kit set is sorted, so a fixed kits[1] was often the ambient LOOP -- near silent as a
-- one-shot. Every click plays the NEXT sound in the pet's set instead.
--
-- PlaySound IS C_Sound.PlaySound (Blizzard_SharedXML/Mainline/Sound.lua), whose contract is
-- `success, handle = PlaySound(kitID, ...)`: it REPORTS a kit it would not play. Only one
-- that plays draws the line, over the clip's length: one duration per kit in the data
-- (513/513, verified), a kit's weighted mean where it picks one of several clips.
local function _playSound(btn)
    local voice = _read("pets.voice")
    local key = voice.kits[1]
    local i = (_soundAt[key] or 0) % #voice.kits + 1   -- exception(nullable): this voice has not played yet
    _soundAt[key] = i
    local played, seconds = PlaySound(voice.kits[i]), voice.durs[i]
    if played and seconds > 0 then HDG.PetMoves.StartLine(btn, seconds) end
end

-- ===== Moving through the list ===============================================

local function _step(dir)
    local pet = HDG.ListWalk.Step(_read("pets.items"), dir, _isShown)
    if pet then _select(pet.speciesID) end   -- exception(nullable): an empty list has no next pet
end

-- The marks follow the selection, and a pet picked by the arrow keys scrolls into view.
local SELECTION = { "session.ui.decor.selectedSpeciesID" }
local function _wireLists(rootFrame)
    local list, grid = HDG.UI.W(rootFrame, "petPanel.list"), HDG.UI.W(rootFrame, "petPanel.grid")
    HDG.UI.WireArrowKeys(list, _step)
    HDG.UI.WireArrowKeys(grid, _step)
    local markNames    = HDG.UI.SelectionMarks(list, list.scrollBox, _isShown)
    local markPictures = HDG.UI.SelectionMarks(grid, grid._scrollBox, _isShown)
    HDG.Store:Subscribe(function(_, invalidation)
        if not HDG.Paths.MatchesAny(SELECTION, invalidation) then return end
        _shownID = _read("pets.selectedSpeciesID")
        HDG.PetMoves.StopLine(HDG.UI.W(rootFrame, "petBoxPanel.soundBtn"))
        markNames(_shownID)
        markPictures(_shownID)
    end)
end

-- ===== Wiring =================================================================
-- The contract is Wire AND Refresh: Controllers:RefreshViews calls Refresh on every
-- controller a shown view lists.

local function _wireFilters(rootFrame)
    local onClick = HDG.UI.OnClick
    HDG.UI.WireSearchBox(rootFrame, "petPanel.search", "decor", "searchQuery")
    onClick(rootFrame, "petPanel.filtersBtn", function() _setDecor("petMenusOpen", not _read("pets.isMenusOpen")) end)
    HDG.UI.W(rootFrame, "petPanel.filtersBtn"):SetLinkTarget(rootFrame.panels.petBarPanel)
    for _, bucket in ipairs(PETS.SIZE_BUCKETS) do
        onClick(rootFrame, "petPanel.size_" .. bucket.key, function()
            _dispatch("PETS_TOGGLE_FILTER", { tick = PF.Tick("size", bucket.key) })
        end)
    end
    onClick(rootFrame, "petPanel.resetFilters", function() _dispatch("PETS_CLEAR_FILTERS") end)
end

local function _wirePicture(rootFrame)
    local onClick = HDG.UI.OnClick
    HDG.DecorStageController.WireViewButtons(rootFrame, "petNamePanel")
    onClick(rootFrame, "petNamePanel.previousBtn", function() _step(-1) end)
    onClick(rootFrame, "petNamePanel.nextBtn",     function() _step(1) end)
    onClick(rootFrame, "petBoxPanel.foldBtn",      function() _dispatch("DECOR_TOGGLE_HOW") end)
    onClick(rootFrame, "petBoxPanel.soundBtn",     _playSound)
    onClick(rootFrame, "petBoxPanel.showOn_floor", function() _dispatch("PETS_SHOW_ON") end)
    for _, decorID in ipairs(PETS.SCENE_DECOR) do
        onClick(rootFrame, "petBoxPanel.showOn_" .. decorID, function() _dispatch("PETS_SHOW_ON", { decorID = decorID }) end)
    end
    onClick(rootFrame, "petBoxPanel.besideYou", function() _dispatch("PETS_TOGGLE_BESIDE_YOU") end)
end

-- Summon / Dismiss. Read the LATCHED summon state, not the live API: after a
-- summon GetSummonedPetGUID reads nil for up to 1.5s, so deciding here from the
-- live call would toggle the wrong way. The observer latches on
-- COMPANION_UPDATE and the selector reports it.
--
-- AND NO REFRESH AFTER THE CLICK. COMPANION_UPDATE fires in the same frame
-- carrying the new state -- VPP measured this with /vppr summonprobe -- so
-- repainting here would paint the state we are leaving. The dispatch that the
-- observer raises is what repaints the button.
local function _onSummonClick()
    local petID = _read("pets.selectedPetID")
    if not petID then return end   -- exception(nullable): the shown pet was caged under the click
    if _read("pets.isSelectedSummoned") then HDG.PetObserver:Dismiss() else HDG.PetObserver:Summon(petID) end
end

function PetsController:Wire(rootFrame)
    _shownID = _read("pets.selectedSpeciesID")
    _wireFilters(rootFrame)
    HDG.DecorController.WireSideButtons(rootFrame, "petPanel")
    _wireLists(rootFrame)
    _wirePicture(rootFrame)
    HDG.UI.OnClick(rootFrame, "petDetailPanel.summonBtn", _onSummonClick)
end

function PetsController:Refresh() end   -- the bindings push everything

HDG.Controllers:Register("pets", PetsController)
