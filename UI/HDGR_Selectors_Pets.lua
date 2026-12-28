-- HDGR_Selectors_Pets.lua
-- ============================================================================
-- Pets, the other half of the Decor screen (session.ui.decor.mode): the list and its
-- filters, the picture with the pet on it, and the box under it that says what the pet
-- does on its own. Its state is in the decor session bucket (invariant 16); what a filter
-- asks is HDG.PetFilters.
--
-- Every selector that reaches PetObserver declares
--   reads = { "session.resolvers.pets.tick" }
-- That tick is the re-pull signal for the observer's module-local index of
-- decor-attachable pets (Species-A facade-poll, HDGR_Resolvers.lua). The
-- semantic sweep's resolver-facade rule cross-checks facade against required
-- reads, so dropping the tick fails the gate rather than going stale in silence.

HDG = HDG or {}
local Selectors = HDG.Selectors
local C    = HDG.Constants
local PETS = C.PETS
local PF   = HDG.PetFilters

local function _text(key) return HDG.Locale:Get(key) end
local function _paint(token, text) return HDG.Theme:ColorCode(token) .. text .. "|r" end

-- ===== Which half shows, and which face of it =================================

Selectors:Register("pets.isMode", {
    calls = {"decor.mode"},
    fn = function(state, ctx) return Selectors:Call("decor.mode", state, ctx) == "pets" end,
})
-- Short-circuits on mode BEFORE asking decor.hasItems, so switching to Pets does
-- not depend on catalog state -- the decor list goes away even mid-sweep.
Selectors:Register("decor.showDecorBrowser", {
    calls = {"pets.isMode", "decor.hasItems"},
    fn = function(state, ctx)
        if Selectors:Call("pets.isMode", state, ctx) then return false end
        return Selectors:Call("decor.hasItems", state, ctx)
    end,
})
-- Mode alone, deliberately NOT showDecorBrowser: the picture keeps standing when the
-- decor list is empty.
Selectors:Register("decor.showDecorDetail", {
    calls = {"pets.isMode"},
    fn = function(state, ctx) return not Selectors:Call("pets.isMode", state, ctx) end,
})

-- Register `name`: true while every one of `calls` is.
local function _all(name, calls)
    Selectors:Register(name, {
        calls = calls,
        fn = function(state, ctx)
            for _, call in ipairs(calls) do
                if not Selectors:Call(call, state, ctx) then return false end
            end
            return true
        end,
    })
end
local function _not(name, call)
    Selectors:Register(name, {
        calls = {call},
        fn = function(state, ctx) return not Selectors:Call(call, state, ctx) end,
    })
end
_not("pets.isWindowed", "decor.isFullView")
_not("pets.isBoxOpen",  "decor.isHowFolded")   -- Hide and Show fold both halves' boxes
_not("pets.hasNoItems", "pets.hasItems")
_all("pets.showSide",    {"pets.isMode", "pets.isWindowed"})
_all("pets.isBlank",     {"pets.showSide", "pets.hasNoItems"})
_all("pets.showMenus",   {"pets.showSide", "pets.isMenusOpen"})
_all("pets.showStrip",   {"pets.isMode", "decor.isFullView"})
_all("pets.showBox",     {"pets.showSide", "pets.hasSelection"})
_all("pets.showBoxRows", {"pets.showBox", "pets.isBoxOpen"})
_all("pets.showAlso",    {"pets.showBoxRows", "pets.hasAlso"})
_all("pets.showSound",   {"pets.showBoxRows", "pets.hasSound"})
for _, mode in ipairs({ "names", "pictures" }) do
    _all("pets.showList_" .. mode, {"pets.showSide", "pets.hasItems", "decor.isListMode_" .. mode})
end
Selectors:Register("pets.isMenusOpen", {
    reads = {"session.ui.decor.petMenusOpen"},
    fn = function(state, ctx) return state.session.ui.decor.petMenusOpen end,
})

-- ===== What the filters ask ===================================================

Selectors:Register("pets.ticks", {
    reads = {"session.ui.decor.petTicks"},
    fn = function(state, ctx) return state.session.ui.decor.petTicks end,
})
Selectors:Register("pets.byGroup", {
    memoized = true,
    calls = {"pets.ticks"},
    fn = function(state, ctx) return PF.ByGroup(Selectors:Call("pets.ticks", state, ctx)) end,
})
Selectors:Register("pets.needle", {
    calls = {"decor.filterQuery"},
    fn = function(state, ctx) return Selectors:Call("decor.filterQuery", state, ctx):lower():match("^%s*(.-)%s*$") end,
})
Selectors:Register("pets.filterActive", {
    calls = {"pets.ticks", "pets.needle"},
    fn = function(state, ctx)
        return next(Selectors:Call("pets.ticks", state, ctx)) ~= nil or Selectors:Call("pets.needle", state, ctx) ~= ""
    end,
})
for _, bucket in ipairs(PETS.SIZE_BUCKETS) do
    Selectors:Register("pets.isSize_" .. bucket.key, {
        calls = {"pets.ticks"},
        fn = function(state, ctx)
            return Selectors:Call("pets.ticks", state, ctx)[PF.Tick("size", bucket.key)] == true
        end,
    })
end

-- PetObserver's entries that pass, by name. `skip`: PF.Passes.
local function _passing(state, ctx, skip)
    local byGroup, needle = Selectors:Call("pets.byGroup", state, ctx), Selectors:Call("pets.needle", state, ctx)
    local out = {}
    for _, pet in ipairs(HDG.PetObserver:GetAttachable()) do
        if (needle == "" or PF.Matches(pet, needle)) and PF.Passes(pet, byGroup, skip) then out[#out + 1] = pet end
    end
    return out
end

-- ===== The list ===============================================================
-- Its rows are the observer's own entries, not copies: two thousand envelopes a click was
-- 1.9 MB (2026-09-13 allocation audit). Two rows are ours: the pet that is out, a copy
-- marked isOut, and the headings a room or a mood brings.

Selectors:Register("pets.sort", {
    reads = {"session.ui.decor.petSort"},
    fn = function(state, ctx) return state.session.ui.decor.petSort end,
})

local function _byName(a, b)
    if a.displayName ~= b.displayName then return a.displayName < b.displayName end
    return a.speciesID < b.speciesID
end
-- By height, the unmeasured last whichever way it runs.
local function _byHeight(isFirst)
    return function(a, b)
        if a.height == b.height then return _byName(a, b) end
        if not (a.height and b.height) then return a.height ~= nil end   -- exception(nullable): a species nobody has measured
        return isFirst(a.height, b.height)
    end
end
local ORDER = {
    name     = _byName,
    smallest = _byHeight(function(a, b) return a < b end),
    largest  = _byHeight(function(a, b) return a > b end),
}

local function _markOut(pets)
    local out = HDG.PetObserver:GetSummonedGUID()
    if not out then return end   -- exception(nullable): no pet is out
    for i, pet in ipairs(pets) do
        if pet.petID == out then
            local row = { isOut = true }
            for key, value in pairs(pet) do row[key] = value end
            pets[i] = row
        end
    end
end

-- With a room or a mood ticked: the best fits first, each tier under its heading.
local function _underHeadings(pets, byGroup)
    local tiers, out = { {}, {}, {} }, {}
    for _, pet in ipairs(pets) do
        local tier = tiers[PF.Fit(pet, byGroup)]
        tier[#tier + 1] = pet
    end
    for fit = #tiers, 1, -1 do
        if #tiers[fit] > 0 then
            out[#out + 1] = { bandKey = "band:" .. fit, isBand = true, name = _text(PETS.FIT[fit]),
                              height = C.DECOR_STAGE.HEADING_HEIGHT, fullWidth = true }
            for _, pet in ipairs(tiers[fit]) do out[#out + 1] = pet end
        end
    end
    return out
end

Selectors:Register("pets.matching", {
    memoized = true,
    reads = {"session.resolvers.pets.tick", "session.resolvers.staticData.tick"},
    calls = {"pets.byGroup", "pets.needle"},
    fn = function(state, ctx) return _passing(state, ctx) end,
})
Selectors:Register("pets.items", {
    memoized = true,
    reads = {"session.resolvers.pets.tick", "account.config.locale"},
    calls = {"pets.matching", "pets.byGroup", "pets.sort"},
    fn = function(state, ctx)
        local pets = {}
        for i, pet in ipairs(Selectors:Call("pets.matching", state, ctx)) do pets[i] = pet end
        table.sort(pets, ORDER[Selectors:Call("pets.sort", state, ctx)])
        _markOut(pets)
        local byGroup = Selectors:Call("pets.byGroup", state, ctx)
        if byGroup.room or byGroup.mood then return _underHeadings(pets, byGroup) end
        return pets
    end,
})
Selectors:Register("pets.hasItems", {
    calls = {"pets.matching"},
    fn = function(state, ctx) return #Selectors:Call("pets.matching", state, ctx) > 0 end,
})
Selectors:Register("pets.countLabel", {
    reads = {"account.config.locale"},
    calls = {"pets.matching", "pets.filterActive"},
    fn = function(state, ctx)
        local n = #Selectors:Call("pets.matching", state, ctx)
        if n == 0 then return _text("PETS_COUNT_NONE") end
        local count = HDG.Format.FormatAmount(n)
        if not Selectors:Call("pets.filterActive", state, ctx) then return _text("PETS_COUNT_ALL"):format(count) end
        return n == 1 and _text("PETS_COUNT_ONE") or _text("PETS_COUNT_FOUND"):format(count)
    end,
})
Selectors:Register("pets.blankText", {
    reads = {"account.config.locale"},
    calls = {"pets.filterActive"},
    fn = function(state, ctx)
        return _text(Selectors:Call("pets.filterActive", state, ctx) and "PETS_BLANK" or "PETS_NONE_OWNED")
    end,
})

Selectors:Register("pets.sortMenuItems", {
    reads = {"account.config.locale"},
    fn = function(state, ctx)
        local items = { { kind = "title", text = _text("DECOR_SORT_TITLE") } }
        for _, sort in ipairs(PETS.SORTS) do
            items[#items + 1] = { value = sort, text = _text("PETS_SORT_" .. sort:upper()) }
        end
        return items
    end,
})
Selectors:Register("pets.sortMenuTicks", {
    calls = {"pets.sort"},
    fn = function(state, ctx) return { [Selectors:Call("pets.sort", state, ctx)] = true } end,
})
Selectors:Register("pets.sortButtonText", {
    reads = {"account.config.locale"},
    calls = {"pets.sort"},
    fn = function(state, ctx)
        return _text("DECOR_SORT_PREFIX") .. _text("PETS_SORT_" .. Selectors:Call("pets.sort", state, ctx):upper())
    end,
})

-- ===== The Filters bar ========================================================

local function _keys(list)
    local out = {}
    for i, entry in ipairs(list) do out[i] = entry.key end
    return out
end
local CLADES = {}
for clade in pairs(PETS.CLADE_LIKES) do CLADES[#CLADES + 1] = clade end
table.sort(CLADES)

-- [menu id] -> its values in the order they are listed.
local VALUES = {
    room   = function() return _keys(PETS.ROOMS) end,
    mood   = function() return _keys(PETS.MOODS) end,
    clade  = function() return CLADES end,
    does   = function() return PETS.DOES end,
    family = function()
        local out = {}
        for i in ipairs(HDG.PetObserver:GetFamilies()) do out[i] = tostring(i) end
        return out
    end,
}

local function _tally(pets, keyOf)
    local n = {}
    for _, pet in ipairs(pets) do
        local key = keyOf(pet)
        if key then n[key] = (n[key] or 0) + 1 end   -- exception(nullable): a species newer than the data build has no kind or group
    end
    return n
end
-- A room or a mood lists kinds: the pets are counted by kind once, then its kinds summed.
local function _countLists(entries, pets, group, out)
    local ofKind = _tally(pets, function(pet) return pet.kind end)
    for _, entry in ipairs(entries) do
        local n = 0
        for kind in pairs(entry.kinds) do n = n + (ofKind[kind] or 0) end   -- exception(nullable): none of that kind passes
        out[PF.Tick(group, entry.key)] = n
    end
end
local function _countKeys(pets, group, field, out)
    for value, n in pairs(_tally(pets, function(pet) return pet[field] end)) do out[PF.Tick(group, value)] = n end
end
local COUNT = {
    room   = function(pets, out) _countLists(PETS.ROOMS, pets, "room", out) end,
    mood   = function(pets, out) _countLists(PETS.MOODS, pets, "mood", out) end,
    clade  = function(pets, out) _countKeys(pets, "clade", "clade", out) end,
    family = function(pets, out) _countKeys(pets, "family", "petType", out) end,
    does   = function(pets, out)
        for _, what in ipairs(PETS.DOES) do
            local n = 0
            for _, pet in ipairs(pets) do
                if HDG.StaticData.PetFacts:Does(pet.speciesID, what) then n = n + 1 end
            end
            out[PF.Tick("does", what)] = n
        end
    end,
}

-- A menu's rows: Clear, then each value some pet of yours answers under the other filters.
local function _menuRows(menu, counts, ticks)
    local rows = {
        { kind = "action", text = _text("DECOR_FM_CLEAR"):format(_text(menu.label)),
          action = "PETS_CLEAR_FILTERS", payload = { menu = menu.id } },
        { kind = "divider" },
    }
    for _, value in ipairs(VALUES[menu.id]()) do
        local tick = PF.Tick(menu.id, value)
        if ticks[tick] or (counts[tick] or 0) > 0 then   -- exception(nullable): no pet has that value
            rows[#rows + 1] = { kind = "checkbox", value = tick, text = PF.Label(menu.id, value) }
        end
    end
    if #rows == 2 then rows[3] = { kind = "title", text = _text("DECOR_FM_NONE_FIT") } end
    return rows
end

local function _countTicks(ticks, isCounted)
    local n = 0
    for tick in pairs(ticks) do
        if isCounted[(PF.Split(tick))] then n = n + 1 end
    end
    return n
end

local IN_BAR = {}   -- [group] = true for the groups with a menu
for _, menu in ipairs(PETS.FILTER_MENUS) do
    IN_BAR[menu.id] = true
    local counts, only = "pets.filterCounts_" .. menu.id, { [menu.id] = true }
    Selectors:Register(counts, {
        memoized = true,
        reads = {"session.resolvers.pets.tick", "session.resolvers.staticData.tick"},
        calls = {"pets.byGroup", "pets.needle"},
        fn = function(state, ctx)
            local out = {}
            COUNT[menu.id](_passing(state, ctx, menu.id), out)
            return out
        end,
    })
    Selectors:Register("pets.filterMenu_" .. menu.id, {
        reads = {"session.resolvers.pets.tick", "account.config.locale"},
        calls = {counts, "pets.ticks"},
        fn = function(state, ctx)
            return _menuRows(menu, Selectors:Call(counts, state, ctx), Selectors:Call("pets.ticks", state, ctx))
        end,
    })
    Selectors:Register("pets.filterMenuCount_" .. menu.id, {
        calls = {"pets.ticks"},
        fn = function(state, ctx) return _countTicks(Selectors:Call("pets.ticks", state, ctx), only) end,
    })
end
-- The Filters button's badge. Size and the kinds are not in its menus.
Selectors:Register("pets.menuTickCount", {
    calls = {"pets.ticks"},
    fn = function(state, ctx) return _countTicks(Selectors:Call("pets.ticks", state, ctx), IN_BAR) end,
})

-- ===== Under the search: what is ticked, and the kinds it could mean ==========

local function _addTickChips(out, byGroup)
    for _, group in ipairs(PF.CHIP_GROUPS) do
        local chips = {}
        for value in pairs(byGroup[group] or {}) do   -- exception(nullable): nothing of that group is ticked
            chips[#chips + 1] = { tick = PF.Tick(group, value),
                                  label = _text("DECOR_CHIP_VALUE"):format(PF.Label(group, value)) }
        end
        table.sort(chips, function(a, b)
            if a.label ~= b.label then return a.label < b.label end
            return a.tick < b.tick
        end)
        for _, chip in ipairs(chips) do out[#out + 1] = chip end
    end
end

-- Kinds with a word that starts with what is typed, the commonest first.
local function _addKindChips(out, pets, ticks, needle)
    local kinds, counts = {}, _tally(pets, function(pet)
        local kind = pet.kind
        return kind and PF.KindStarts(kind, needle) and not ticks[PF.Tick("kind", kind)] and kind
    end)
    for kind in pairs(counts) do kinds[#kinds + 1] = kind end
    table.sort(kinds, function(a, b)
        if counts[a] ~= counts[b] then return counts[a] > counts[b] end
        return a < b
    end)
    for i = 1, math.min(#kinds, PETS.SUGGEST_MAX) do
        out[#out + 1] = { addKind = kinds[i],
                          label = _text("PETS_KIND_CHIP"):format(PF.Label("kind", kinds[i]), counts[kinds[i]]) }
    end
end

Selectors:Register("pets.chips", {
    memoized = true,
    reads = {"session.resolvers.pets.tick", "session.resolvers.staticData.tick", "account.config.locale"},
    calls = {"pets.byGroup", "pets.ticks", "pets.needle"},
    fn = function(state, ctx)
        local out, needle = {}, Selectors:Call("pets.needle", state, ctx)
        _addTickChips(out, Selectors:Call("pets.byGroup", state, ctx))
        if #needle >= PETS.SUGGEST_MIN_LETTERS then
            _addKindChips(out, _passing(state, ctx, "kind"), Selectors:Call("pets.ticks", state, ctx), needle)
        end
        return out
    end,
})

-- ===== The pet on the picture =================================================

Selectors:Register("pets.selectedSpeciesID", {
    reads = {"session.ui.decor.selectedSpeciesID"},
    fn = function(state, ctx) return state.session.ui.decor.selectedSpeciesID end,
})
Selectors:Register("pets.selectedPet", {
    memoized = true,
    reads = {"session.resolvers.pets.tick"},
    calls = {"pets.selectedSpeciesID"},
    fn = function(state, ctx)
        local id = Selectors:Call("pets.selectedSpeciesID", state, ctx)
        if not id then return nil end
        return HDG.PetObserver:GetBySpecies(id)   -- exception(nullable): a caged pet can vanish between paints
    end,
})
Selectors:Register("pets.card.title", {
    reads = {"account.config.locale"},
    calls = {"pets.selectedPet"},
    fn = function(state, ctx)
        local pet = Selectors:Call("pets.selectedPet", state, ctx)
        return pet and pet.displayName or _text("PETS_PICK_A_PET")
    end,
})

-- "Critter family, shelf-sized, 0.38 high (you are 2.24), glows"
local function _sizeWords(pet)
    if not pet.height then return _text("PETS_CARD_UNMEASURED") end   -- the honest mark, never a guess
    return _text("PETS_CARD_SIZE_" .. PF.Bucket(pet.height):upper()):format(pet.height, C.PET_CHARACTER_HEIGHT)
end
local function _aboutLine(pet)
    local parts, family = {}, HDG.PetObserver:GetFamilies()[pet.petType]
    if family then parts[1] = _text("PETS_CARD_FAMILY"):format(family) end   -- exception(nullable): an unknown petType has no family string
    parts[#parts + 1] = _sizeWords(pet)
    local does = function(what) return HDG.StaticData.PetFacts:Does(pet.speciesID, what) end
    if does("light") then parts[#parts + 1] = _text("PETS_CARD_LIGHT")
    elseif does("glow") then parts[#parts + 1] = _text("PETS_CARD_GLOWS") end
    return table.concat(parts, ", ")
end

-- The rooms and moods it fits well, the best first and each list's own order after that.
local function _suits(pet)
    local fits, words = {}, {}
    for _, group in ipairs({ "room", "mood" }) do
        for _, entry in ipairs(PETS[group == "room" and "ROOMS" or "MOODS"]) do
            local weight = PF.Weight(pet, group, entry.key) or 0   -- exception(nullable): not on that list
            if weight >= PETS.SUITS_WEIGHT then
                fits[#fits + 1] = { label = entry.label, weight = weight, at = #fits }
            end
        end
    end
    table.sort(fits, function(a, b)
        if a.weight ~= b.weight then return a.weight > b.weight end
        return a.at < b.at
    end)
    for i = 1, math.min(#fits, PETS.SUITS_MAX) do words[i] = fits[i].label end
    return table.concat(words, ", ")
end
local function _likes(pet)
    if not pet.kind then return nil end   -- exception(nullable): a species newer than the data build has no kind or group
    return PETS.KIND_LIKES[pet.kind] or PETS.CLADE_LIKES[pet.clade]   -- exception(nullable): most kinds go by their group
end
local function _homeLine(pet)
    local parts, likes, suits = {}, _likes(pet), _suits(pet)
    if likes then parts[1] = _paint("semantic.accent", _text("PETS_CARD_LIKES")) .. " " .. likes end
    if suits ~= "" then parts[#parts + 1] = _paint("semantic.accent", _text("PETS_CARD_SUITS")) .. " " .. suits end
    return table.concat(parts, "    ")
end

Selectors:Register("pets.card.facts", {
    memoized = true,
    reads = {"account.config.scheme", "account.config.locale",
             "session.resolvers.pets.tick", "session.resolvers.staticData.tick"},
    calls = {"pets.selectedPet"},
    fn = function(state, ctx)
        local pet = Selectors:Call("pets.selectedPet", state, ctx)
        if not pet then return "" end   -- exception(nullable): nothing picked yet
        return _aboutLine(pet) .. "\n" .. _homeLine(pet)
    end,
})

Selectors:Register("pets.showsOn", {
    reads = {"session.ui.decor.petShownOn"},
    fn = function(state, ctx) return state.session.ui.decor.petShownOn end,
})
Selectors:Register("pets.isBesideYou", {
    reads = {"session.ui.decor.petBesideYou"},
    fn = function(state, ctx) return state.session.ui.decor.petBesideYou end,
})
Selectors:Register("pets.isOnFloor", {
    calls = {"pets.showsOn"},
    fn = function(state, ctx) return Selectors:Call("pets.showsOn", state, ctx) == nil end,
})
for _, decorID in ipairs(PETS.SCENE_DECOR) do
    Selectors:Register("pets.isOn_" .. decorID, {
        calls = {"pets.showsOn"},
        fn = function(state, ctx) return Selectors:Call("pets.showsOn", state, ctx) == decorID end,
    })
    Selectors:Register("pets.nameOf_" .. decorID, {
        reads = {"session.resolvers.staticData.tick"},
        fn = function(state, ctx) return HDG.StaticData.PetFacts:SceneDecor()[decorID].name end,
    })
end

local function _sceneDecor(decorID)
    if not decorID then return nil end   -- exception(nullable): the floor
    local decor = HDG.StaticData.PetFacts:SceneDecor()[decorID]
    -- seatZ nil = no measured seat for this decor; the stage falls back to the
    -- bounding-box top, which is right only for flat-topped decor (Constants.PETS.SCENE_SEAT_Z).
    return { decorID = decorID, file = decor.file, name = decor.name,
             seatZ = PETS.SCENE_SEAT_Z[decorID] }   -- exception(nullable): unmeasured decor keeps bbox-top
end
-- What the stage draws (the petScene widget).
Selectors:Register("pets.scene", {
    memoized = true,
    reads = {"session.resolvers.staticData.tick", "session.resolvers.pets.tick"},
    calls = {"pets.selectedPet", "pets.showsOn", "pets.isBesideYou"},
    fn = function(state, ctx)
        local pet = Selectors:Call("pets.selectedPet", state, ctx)
        if not pet then return nil end   -- exception(nullable): empty stage pre-selection
        local facts = HDG.StaticData.PetFacts
        return {
            speciesID    = pet.speciesID,
            petDisplayID = HDG.PetObserver:DisplayID(pet.speciesID),   -- exception(nullable): a species with no display draws nothing
            petHeight    = pet.height,
            petScale     = facts:SceneScale(pet.speciesID),
            petLift      = facts:SceneLift(pet.speciesID),
            petGirth     = facts:SceneGirth(pet.speciesID),
            decor        = _sceneDecor(Selectors:Call("pets.showsOn", state, ctx)),
            withYou      = Selectors:Call("pets.isBesideYou", state, ctx),
        }
    end,
})

-- ===== On its own it will =====================================================

Selectors:Register("pets.animProfile", {
    memoized = true,
    reads = {"session.resolvers.staticData.tick"},
    calls = {"pets.selectedSpeciesID"},
    fn = function(state, ctx)
        local id = Selectors:Call("pets.selectedSpeciesID", state, ctx)
        return id and HDG.StaticData.PetFacts:AnimProfile(id) or nil   -- exception(nullable): nothing picked, or a model the build could not read
    end,
})

-- Its idle moves in the file's order, the commonest first: { animID, variation, pct,
-- seconds, label }. A move somebody has watched has its own words; the plain one is
-- Stand, and the rest are numbered.
Selectors:Register("pets.moves", {
    memoized = true,
    reads = {"account.config.locale"},
    calls = {"pets.animProfile"},
    fn = function(state, ctx)
        local profile, out, unnamed = Selectors:Call("pets.animProfile", state, ctx), {}, 0
        if not profile then return out end   -- exception(nullable): see pets.animProfile
        for i, idle in ipairs(profile.idle) do
            local animID, variation, pct, ms = idle[1], idle[2], idle[3], idle[4]
            local label = profile.labels and profile.labels[animID .. ":" .. variation]   -- exception(nullable): only some models are watched
            if not label and variation == 0 then label = _text("PETS_MOVE_STAND") end
            if not label then
                unnamed = unnamed + 1
                label = _text("PETS_MOVE_IDLE"):format(unnamed)
            end
            out[i] = { animID = animID, variation = variation, pct = pct, seconds = ms / 1000, label = label }
        end
        return out
    end,
})

-- The rest of its repertoire a player would click for fun: { animID, label }. The model
-- carries dozens of fighting and walking animations besides (Constants.PETS.SHOWABLE_ANIMS);
-- two that read the same take one button.
Selectors:Register("pets.also", {
    memoized = true,
    calls = {"pets.animProfile"},
    fn = function(state, ctx)
        local profile, out, seen = Selectors:Call("pets.animProfile", state, ctx), {}, {}
        for _, animID in ipairs(profile and profile.also or {}) do   -- exception(nullable): see pets.animProfile
            local verb = PETS.SHOWABLE_ANIMS[animID]
            if verb and not seen[verb] and #out < PETS.ALSO_MAX then
                seen[verb] = true
                out[#out + 1] = { animID = animID, label = verb }
            end
        end
        return out
    end,
})
Selectors:Register("pets.hasAlso", {
    calls = {"pets.also"},
    fn = function(state, ctx) return #Selectors:Call("pets.also", state, ctx) > 0 end,
})

-- Its voice: { delayMin?, delayMax?, kits, durs, sharedWith }, or nil.
Selectors:Register("pets.voice", {
    memoized = true,
    reads = {"session.resolvers.staticData.tick"},
    calls = {"pets.selectedSpeciesID"},
    fn = function(state, ctx)
        local id = Selectors:Call("pets.selectedSpeciesID", state, ctx)
        return id and HDG.StaticData.PetFacts:Voice(id) or nil   -- exception(nullable): most pets are silent
    end,
})
Selectors:Register("pets.hasSound", {
    calls = {"pets.voice"},
    fn = function(state, ctx) return Selectors:Call("pets.voice", state, ctx) ~= nil end,
})
Selectors:Register("pets.soundText", {
    reads = {"account.config.locale"},
    calls = {"pets.voice"},
    fn = function(state, ctx)
        local voice = Selectors:Call("pets.voice", state, ctx)
        if not voice then return "" end   -- exception(nullable): the button is hidden
        if not voice.delayMin then return _text("PETS_SOUND_SOMETIMES") end   -- exception(nullable): the game file gives some voices no timing
        return _text("PETS_SOUND_EVERY"):format(voice.delayMin, voice.delayMax)
    end,
})

-- ===== Summon / Dismiss =====================================================
-- Ported from VPP, whose comments record what it cost to get right. Four rules,
-- each one a bug that shipped there first:
--
--   1. The LABEL comes from the LATCHED guid, never a live GetSummonedPetGUID --
--      that API reads nil for up to 1.5s after a summon, so a paint driven by the
--      click reads the window instead of the result.
--   2. The controller does NOT repaint after clicking. COMPANION_UPDATE fires in
--      the same frame with the new state (measured, not assumed), and repainting
--      on click would read the state being left.
--   3. Dismiss is SummonPetByGUID(sameGUID) -- a toggle, not a second API.
--   4. Summonability is ASKED. The client refuses in a pet battle, on a vehicle,
--      or in a restricted area.

-- Which owned copy the button acts on. The exemplar petID for the selected
-- species -- the same copy the row shows, so the button and the row agree.
Selectors:Register("pets.selectedPetID", {
    calls = {"pets.selectedPet"},
    fn = function(state, ctx)
        local pet = Selectors:Call("pets.selectedPet", state, ctx)
        return pet and pet.petID or nil   -- exception(nullable): nothing picked yet
    end,
})
Selectors:Register("pets.hasSelection", {
    calls = {"pets.selectedPetID"},
    fn = function(state, ctx) return Selectors:Call("pets.selectedPetID", state, ctx) ~= nil end,
})
Selectors:Register("pets.isSelectedSummoned", {
    memoized = true,
    reads = {"session.resolvers.pets.tick"},
    calls = {"pets.selectedPetID"},
    fn = function(state, ctx)
        local petID = Selectors:Call("pets.selectedPetID", state, ctx)
        if not petID then return false end
        return HDG.PetObserver:GetSummonedGUID() == petID
    end,
})
Selectors:Register("pets.summonLabel", {
    reads = {"account.config.locale"},
    calls = {"pets.isSelectedSummoned"},
    fn = function(state, ctx)
        return _text(Selectors:Call("pets.isSelectedSummoned", state, ctx) and "PETS_DISMISS" or "PETS_SUMMON")
    end,
})
-- Already-out always allows Dismiss; otherwise the client decides. Live read
-- behind the facade, gated by the tick (ADR-031, as AchievementObserver:IsEarned).
Selectors:Register("pets.summonEnabled", {
    reads = {"session.resolvers.pets.tick"},
    calls = {"pets.selectedPetID", "pets.isSelectedSummoned"},
    fn = function(state, ctx)
        local petID = Selectors:Call("pets.selectedPetID", state, ctx)
        if not petID then return false end
        if Selectors:Call("pets.isSelectedSummoned", state, ctx) then return true end
        return HDG.PetObserver:IsSummonable(petID)
    end,
})

-- ===== Full view's strip, and the sizes =======================================

Selectors:Register("pets.strip.items", {
    memoized = true,
    calls = {"pets.showStrip", "pets.items", "pets.selectedSpeciesID"},
    fn = function(state, ctx)
        if not Selectors:Call("pets.showStrip", state, ctx) then return {} end
        local id = Selectors:Call("pets.selectedSpeciesID", state, ctx)
        return HDG.ListWalk.Around(Selectors:Call("pets.items", state, ctx), C.DECOR_STAGE.STRIP_COUNT,
            function(pet) return pet.speciesID == id end,
            function(pet, isShown)
                return { speciesID = pet.speciesID, name = pet.displayName, icon = pet.icon, isShown = isShown }
            end)
    end,
})
Selectors:Register("pets.barHeight", {
    calls = {"pets.showMenus"},
    fn = function(state, ctx)
        return Selectors:Call("pets.showMenus", state, ctx) and C.DECOR_STAGE.BAR_ROW + C.DECOR_STAGE.BAR_PAD or 0
    end,
})

-- The Also knows buttons take a second row once they run past the first. Their real widths
-- are the font's; this is a letter's width and a button's sides, on the wide side.
local ALSO_LETTER, ALSO_SIDES, ALSO_ROOM = 7, 24, 500
local function _alsoRows(also)
    local width = 0
    for _, move in ipairs(also) do width = width + #move.label * ALSO_LETTER + ALSO_SIDES end
    return #also == 0 and 0 or width > ALSO_ROOM and 2 or 1
end
Selectors:Register("pets.alsoHeight", {
    calls = {"pets.also"},
    fn = function(state, ctx) return _alsoRows(Selectors:Call("pets.also", state, ctx)) * C.DECOR_STAGE.PETS_ALSO_ROW end,
})
Selectors:Register("pets.footHeight", {
    calls = {"decor.isFullView", "pets.showBox", "pets.isBoxOpen", "pets.alsoHeight"},
    fn = function(state, ctx)
        local S = C.DECOR_STAGE
        if Selectors:Call("decor.isFullView", state, ctx) then return S.STRIP_HEIGHT end
        if not Selectors:Call("pets.showBox", state, ctx) then return 0 end
        if not Selectors:Call("pets.isBoxOpen", state, ctx) then return S.PETS_PLAQUE_FOLDED end
        return S.PETS_PLAQUE + Selectors:Call("pets.alsoHeight", state, ctx)
    end,
})
-- Where the pet stands: under the name and its lines, over the box or the strip, with the
-- camera buttons between.
Selectors:Register("pets.sceneEdges", {
    memoized = true,
    calls = {"pets.footHeight"},
    fn = function(state, ctx)
        local S = C.DECOR_STAGE
        local foot = math.max(Selectors:Call("pets.footHeight", state, ctx), S.SCENE_FOOT)
        return { top = S.SCENE_TOP, bottom = foot + S.CAMERA_ROOM, controls = foot + S.CAMERA_GAP }
    end,
})
