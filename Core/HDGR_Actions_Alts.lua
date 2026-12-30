-- HDG actions: characters: professions, recipes, essence and reagent stock.
-- Reducers only; the state they write is built in HDGR_Store.lua.

HDG = HDG or {}

local P = HDG.Paths   -- payload-keyed invalidates
local _toggleBool = HDG.StoreShared.ToggleBool

-- Upsert the roster record for a character-scoped snapshot action and return it.
-- Every such action carries the same identity fields, so the create-then-refresh
-- block lives here once instead of being copied per action. Identity is refreshed
-- on every call because a rename or a faction-change class swap has to land
-- somewhere, and the scan that notices it is whichever one runs first.
local function _upsertCharacter(state, payload)
    local chars = state.account.characters
    chars[payload.charKey] = chars[payload.charKey] or {
        name        = payload.name,
        realm       = payload.realm,
        class       = payload.class,
        classFile   = payload.classFile,
        hidden      = false,
        lastSeen    = 0,
        professions = {},
    }
    local c = chars[payload.charKey]
    c.name      = payload.name      or c.name
    c.realm     = payload.realm     or c.realm
    c.class     = payload.class     or c.class
    c.classFile = payload.classFile or c.classFile
    c.lastSeen  = (_G.time and _G.time()) or c.lastSeen or 0  -- exception(boundary): time() absent in headless tests
    return c
end

-- invalidates for the per-character stock snapshots (essence, reagent bags, reagent
-- bank). They fire on every reagent or essence count change, so on an existing record
-- they declare only what they change -- the stock field, lastSeen, and an identity field
-- _upsertCharacter refreshes only when the payload differs from the record (a rename, a
-- faction-change class swap) -- and a reader of another per-character field
-- (account.characters.*.professions / .hidden / .name, Paths' "*" segment) keeps its memo.
-- The first sighting of a character creates the whole record, so that dispatch
-- declares the record. _RawDispatch resolves invalidates BEFORE the reducer runs, so
-- the record's absence and its old identity are still visible here.
local UPSERT_FIELDS = { "name", "realm", "class", "classFile" }

local function _stockInvalidates(stockField)
    return function(action)
        local p      = action.payload
        local record = HDG.Paths.Join("account.characters", p.charKey)
        local rec    = HDG.Store:GetState().account.characters[p.charKey]  -- exception(nullable): first sighting -- the reducer creates the record
        if rec == nil then return { record } end
        local paths = { record .. "." .. stockField, record .. ".lastSeen" }
        for _, field in ipairs(UPSERT_FIELDS) do
            -- exception(optional): the upsert keeps the record's value when the payload leaves a field out
            if p[field] ~= nil and p[field] ~= rec[field] then paths[#paths + 1] = record .. "." .. field end
        end
        return paths
    end
end

-- One record per profession. Records are keyed by the LOCALIZED name, so the spellbook
-- pass (CHARACTER_RECIPES_SYNCED) can create one under a spelling the window scan later
-- writes differently; the window scan's record wins and the other key goes. Readers
-- join by professionID and take the first match (HDG.Profession.RecordOf), so two
-- records for one profession would make their counts depend on hash order.
local function _dropOtherRecordsOf(c, professionID, keepKey)
    for key, prof in pairs(c.professions) do
        if key ~= keepKey and prof.professionID == professionID then
            c.professions[key] = nil
        end
    end
end

HDG.Actions:Register{ name = "CHARACTER_PROFESSION_UPDATED",
    persists = true, combatUnsafe = false,
            invalidates = function(action) return { HDG.Paths.Join("account.characters", action.payload and action.payload.charKey) } end,
    reduce = function(state, payload)
        -- Upsert the character entry, then replace this profession's data
        -- in full (skill ladder + known recipes). Other professions on the
        -- same char survive untouched -- each profession scan only carries
        -- its own data.
        if payload.charKey then
            local c = _upsertCharacter(state, payload)
            -- Char-level knowsFindLumber: scanner captures via C_SpellBook
            -- on every prof scan. Tracks per-char awareness of Find Lumber
            -- (the achievement-gated find-spell), surfaced as a cyan
            -- indicator in the Alts char header.
            if payload.knowsFindLumber ~= nil then
                c.knowsFindLumber = payload.knowsFindLumber and true or false
            end
            if payload.profName then
                -- exception(nullable): an id-less payload (test probes; PS:Scan always sends one) must not match id-less records
                if payload.professionID ~= nil then
                    _dropOtherRecordsOf(c, payload.professionID, payload.profName)
                end
                c.professions[payload.profName] = {
                    professionID = payload.professionID,   -- stable TradeSkillLineID; locale-invariant join key (name key stays for back-compat)
                    skillLines   = payload.skillLines,
                    knownRecipes = payload.knownRecipes,
                }
            end
        end
    end }

-- The record a newly learned recipe files under: the one carrying its professionID;
-- else a legacy record under the same localized key that the professionID backfill
-- could not stamp (non-enUS, never rescanned) -- adopted and stamped, never replaced;
-- else a new record. A created record has every field a reader touches, with empty
-- skillLines, so Alts keeps the character in its unscanned population until the
-- window scan fills them.
local function _recordForAdd(c, professionID, key)
    for _, prof in pairs(c.professions) do
        if prof.professionID == professionID then return prof end
    end
    local legacy = c.professions[key]  -- exception(nullable): only an id-less record under the same localized key
    if legacy then
        legacy.professionID = professionID
        return legacy
    end
    local rec = { professionID = professionID, skillLines = {}, knownRecipes = {} }
    c.professions[key] = rec
    return rec
end

-- The spellbook pass's delta for the logged-in character (see the constant). Decor
-- spells only; the window scan owns the rest of each list, the record and skillLines.
-- Removes name the record the pass found the spell in, so an id-less record works too.
HDG.Actions:Register{ name = "CHARACTER_RECIPES_SYNCED",
    persists = true, combatUnsafe = false,
    invalidates = function(action) return { HDG.Paths.Join("account.characters", action.payload.charKey) } end,
    reduce = function(state, payload)
        local c = _upsertCharacter(state, payload)
        for professionID, add in pairs(payload.add) do
            local known = _recordForAdd(c, professionID, add.name).knownRecipes
            for spellID in pairs(add.spells) do known[spellID] = true end
        end
        for key, spells in pairs(payload.remove) do
            local known = c.professions[key].knownRecipes
            for spellID in pairs(spells) do known[spellID] = nil end
        end
    end }

-- Essence of Lumber per-character snapshot. Upserts the char record (creating
-- identity if this alt was never scanned) and replaces the essenceStock split.
-- Only ever the currently-logged-in char is live; alts stay at their last-login
-- snapshot (WoW can't read another character's bags). Soulbound -> no warband.
HDG.Actions:Register{ name = "CHARACTER_ESSENCE_UPDATED",
    persists = true, combatUnsafe = false,
    invalidates = _stockInvalidates("essenceStock"),
    reduce = function(state, payload)
        if payload.charKey then
            _upsertCharacter(state, payload).essenceStock =
                { bag = payload.bag or 0, bank = payload.bank or 0 }
        end
    end }

-- Decor-reagent stock, per character, per stash. `counts` REPLACES the slot
-- wholesale so an item spent to zero disappears instead of lingering at its old
-- figure. Only the logged-in character is ever live; alts sit at their last-login
-- snapshot, because WoW cannot read another character's bags.
--
-- No warband slot, deliberately: that stash is shared across the account, so a
-- per-character copy would report one pile once per character.
local function _reduceReagentStock(state, payload, slot, stamp)
    if not payload.charKey then return end
    local c = _upsertCharacter(state, payload)
    c.reagentStock = c.reagentStock or {}   -- exception(nullable): absent on every record predating this feature
    c.reagentStock[slot]  = payload.counts
    c.reagentStock[stamp] = payload.at
end

HDG.Actions:Register{ name = "CHARACTER_REAGENT_BAGS_UPDATED",
    persists = true, combatUnsafe = false,
    invalidates = _stockInvalidates("reagentStock"),
    reduce = function(state, payload)
        _reduceReagentStock(state, payload, "bag", "bagAt")
    end }

-- Dispatched ONLY after a BANKFRAME_OPENED this session -- see
-- Modules/HDGR_ReagentStockObserver.lua. Blizzard's bank counts come from a cache
-- that is empty until the bank frame opens, so an ungated sweep would overwrite a
-- good bank map with zeros every time an alt logged in without visiting a bank.
HDG.Actions:Register{ name = "CHARACTER_REAGENT_BANK_UPDATED",
    persists = true, combatUnsafe = false,
    invalidates = _stockInvalidates("reagentStock"),
    reduce = function(state, payload)
        _reduceReagentStock(state, payload, "bank", "bankAt")
    end }

-- The character's Decor Quests scan and tracker go with it: the alts block lists scans.
HDG.Actions:Register{ name = "CHARACTER_DELETED",
    persists = true, combatUnsafe = false,
            invalidates = function(action)
                return { HDG.Paths.Join("account.characters", action.payload and action.payload.charKey),
                         "account.decorQuests.alts", "account.decorQuests.tracked" }
            end,
    reduce = function(state, payload)
        if payload.charKey then
            state.account.characters[payload.charKey] = nil
            local dq = state.account.decorQuests
            if dq.alts[payload.charKey] ~= nil then dq.alts[payload.charKey] = nil end         -- an absent key stays absent (Lua 5.1)
            if dq.tracked[payload.charKey] ~= nil then dq.tracked[payload.charKey] = nil end
        end
    end }

HDG.Actions:Register{ name = "CHARACTER_HIDDEN_TOGGLE",
    persists = true, combatUnsafe = false,
            invalidates = function(action)
                local key = action.payload and action.payload.charKey
                if key then
                    return { P.Join("account.characters", tostring(key), "hidden") }
                end
                return { "account.characters" }
            end,
    reduce = function(state, payload)
        local c = state.account.characters[payload.charKey]
        if c then _toggleBool(c, "hidden") end
    end }

HDG.Actions:Register{ name = "ALTS_SET_CHARS_POPULATION",
    persists = false, combatUnsafe = false, 
    invalidates = { "session.ui.alts.charsPopulation" },
    reduce = function(state, payload)
        -- Validate -- silently coerce unknown values to "active".
        local p = payload.population
        if p ~= "active" and p ~= "hidden" then p = "active" end
        state.session.ui.alts.charsPopulation = p
    end }

HDG.Actions:Register{ name = "ALTS_SELECT",
    persists = false, combatUnsafe = false,
    invalidates = { "session.ui.alts.charKey" },
    reduce = function(state, payload) state.session.ui.alts.charKey = payload.charKey end }

HDG.Actions:Register{ name = "ALTS_SELECT_CELL",
    persists = false, combatUnsafe = false,
    invalidates = { "session.ui.alts.profession", "session.ui.alts.expansion" },
    reduce = function(state, payload)
        state.session.ui.alts.profession, state.session.ui.alts.expansion = payload.profession, payload.expansion
    end }
