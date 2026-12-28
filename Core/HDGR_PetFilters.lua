-- HDG.PetFilters -- what the Pets filters ask and what a pet answers
-- ============================================================================
-- A TICK is one value of one group, written "group:value", as on the Decor side
-- (HDG.DecorFilters):
--
--   "room:kitchen"  "mood:gothic"   a curated list of kinds with a weight (Constants.PETS)
--   "clade:rodent"                  the creature group
--   "family:9"                      the battle-pet family, by petType
--   "size:shelf"                    a height bucket
--   "kind:fox"                      picked from the kinds the search offers
--   "does:sleeps"                   what its model can do (PetFacts:Does)
--
-- A pet has one kind, one size and one family, so any ticked value of a group passes it.
-- It does many things, so Does asks for all of its ticks. Every group with a tick has to
-- pass. Rooms and moods also rank: a pet fits as well as the weaker of the two.
--
-- In Core, not beside the selectors: the reducers flip ticks through it.
-- Pure: PetObserver's entries and shipped data in, tables and functions out.

HDG = HDG or {}
HDG.PetFilters = HDG.PetFilters or {}
local PF = HDG.PetFilters
local PETS = HDG.Constants.PETS

-- The groups in the order their chips stand. Size is missing: its three boxes say it.
PF.CHIP_GROUPS = { "room", "mood", "clade", "family", "does", "kind" }

function PF.Tick(group, value) return group .. ":" .. value end

-- "group:value" -> group, value.
function PF.Split(tick) return tick:match("^([^:]+):(.+)$") end

-- { [group] = { [value] = true } } of the ticks.
function PF.ByGroup(ticks)
    local out = {}
    for tick in pairs(ticks) do
        local group, value = PF.Split(tick)
        out[group] = out[group] or {}
        out[group][value] = true
    end
    return out
end

-- ===== What a pet answers ====================================================

function PF.Bucket(height)
    if not height then return nil end   -- exception(nullable): a species nobody has measured
    for _, bucket in ipairs(PETS.SIZE_BUCKETS) do
        if height <= bucket.max then return bucket.key end
    end
end

local CURATED = { room = {}, mood = {} }   -- [group][key] = the room or mood
for _, room in ipairs(PETS.ROOMS) do CURATED.room[room.key] = room end
for _, mood in ipairs(PETS.MOODS) do CURATED.mood[mood.key] = mood end

-- How well the pet suits that room or mood (3 best), or nil. One number is both the
-- membership test and the sort key, so a list and its order can never disagree.
function PF.Weight(pet, group, key)
    return CURATED[group][key].kinds[pet.kind or ""]   -- exception(nullable): a species newer than the data build has no kind
end

local HAS = {
    room   = function(pet, key)   return PF.Weight(pet, "room", key) ~= nil end,
    mood   = function(pet, key)   return PF.Weight(pet, "mood", key) ~= nil end,
    clade  = function(pet, value) return pet.clade == value end,
    family = function(pet, value) return pet.petType == tonumber(value) end,
    size   = function(pet, value) return PF.Bucket(pet.height) == value end,
    kind   = function(pet, value) return pet.kind == value end,
    does   = function(pet, value) return HDG.StaticData.PetFacts:Does(pet.speciesID, value) end,
}

local function _anyOf(pet, group, values)
    for value in pairs(values) do
        if HAS[group](pet, value) then return true end
    end
    return false
end
local function _allOf(pet, group, values)
    for value in pairs(values) do
        if not HAS[group](pet, value) then return false end
    end
    return true
end

-- Does the pet pass every group with a tick? `skip` leaves one out: a menu's own counts
-- are what each of its values would list, and its own ticks do not shrink them. Does is
-- never left out, because another of its ticks narrows further.
function PF.Passes(pet, byGroup, skip)
    for group, values in pairs(byGroup) do
        if group == "does" then
            if not _allOf(pet, group, values) then return false end
        elseif group ~= skip and not _anyOf(pet, group, values) then
            return false
        end
    end
    return true
end

-- A kind's name as the search reads it: "greaterslime" -> "ooze".
function PF.KindWords(kind)
    local _, words = HDG.StaticData.PetFacts:KindName(kind)
    return words
end
-- Does a word of the kind's name start with what is typed? "spi" and "tan" find "Spider tank".
function PF.KindStarts(kind, needle)
    return (" " .. PF.KindWords(kind)):find(" " .. needle, 1, true) ~= nil
end

-- The search: the name the player sees, or the kind ("squirrel" is a kind, not a name).
function PF.Matches(pet, needle)
    if pet.displayName:lower():find(needle, 1, true) then return true end
    return pet.kind ~= nil and PF.KindWords(pet.kind):find(needle, 1, true) ~= nil   -- exception(nullable): a species newer than the data build has no kind
end

local function _bestWeight(pet, group, values)
    local best = 0
    for key in pairs(values) do best = math.max(best, PF.Weight(pet, group, key) or 0) end   -- exception(nullable): the pet is on another ticked list
    return best
end

-- How well a pet that passes fits the ticked rooms and moods: 3 belongs, 2 fits, 1 could
-- work. nil when neither has a tick.
function PF.Fit(pet, byGroup)
    local fit
    for _, group in ipairs({ "room", "mood" }) do
        local values = byGroup[group]
        if values then
            local best = _bestWeight(pet, group, values)
            fit = fit and math.min(fit, best) or best
        end
    end
    return fit
end

-- ===== What the player reads ==================================================

local function _capital(words) return (words:gsub("^%l", string.upper)) end

local LABEL = {
    room   = function(key) return CURATED.room[key].label end,
    mood   = function(key) return CURATED.mood[key].label end,
    clade  = _capital,
    family = function(value) return HDG.PetObserver:GetFamilies()[tonumber(value)] end,
    size   = function(key) return HDG.Locale:Get("PETS_SIZE_" .. key:upper()) end,
    kind   = function(kind) return (HDG.StaticData.PetFacts:KindName(kind)) end,
}
local DOES_LABEL = { sound = "PETS_DOES_SOUND", glow = "PETS_DOES_GLOW", light = "PETS_DOES_LIGHT" }
function LABEL.does(value)
    local key = DOES_LABEL[value]
    return key and HDG.Locale:Get(key) or _capital(value)   -- exception(nullable): a move is its own word
end
function PF.Label(group, value) return LABEL[group](value) end

-- ===== Reducer helpers =======================================================

function PF.Toggle(ticks, tick) ticks[tick] = not ticks[tick] or nil end

function PF.ClearGroup(ticks, group)
    for tick in pairs(ticks) do
        if (PF.Split(tick)) == group then ticks[tick] = nil end
    end
end
