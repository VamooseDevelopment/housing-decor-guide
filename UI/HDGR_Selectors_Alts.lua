-- HDG.Selectors -- Alts
-- ============================================================================
-- Who on the account crafts what. The list names the characters (Shown, or Hidden: the ones
-- put away and the ones with no professions seen yet), the page has the picked one's skill in
-- each profession and expansion and the decor recipes they know, and under it the decor of
-- the picked cell. "All characters" (key "") is the best of everyone shown.
--
--   character  = { key, name, realm, classFile, isMe, isHidden, hasProfessions, knowsFindLumber,
--                  professions, known, count }
--                professions by name; known = { [itemID] = true }, its decor recipes; count of them
--   profession = { name, atlas, isGathering, cells, count }
--                atlas nil for one HDG has no icon for (Fishing); count = its decor recipes known
--   cell       = { current, max, total, known, state }     cells[expansion index], nil = no skill
--                state: "none" no decor recipes here | "all" known | "can" learn some | "low" skill

HDG = HDG or {}
HDG.Selectors = HDG.Selectors or {}
local Selectors = HDG.Selectors
local C = HDG.Constants
local EVERYONE = ""
local WORDS = { "account.config.locale", "account.config.scheme" }   -- what a line of words is made with

local function _text(key) return HDG.Locale:Get(key) end

-- The expansion column a skill line's name belongs to, in whichever spelling the scan saved.
local function aliasIndex(name)
    local canonical = HDG.Expansion.NormalizeAlias(name)
    return canonical and HDG.Expansion.GetIndex(canonical) or nil
end

-- Per-(profession, expansion) decor recipe index, built from HDGR_DecorDB (every
-- entry is a decor recipe by construction) and HDGR_RecipeSourceAugment (each
-- recipe's required skill). Memoized on the static-data tick, so it builds once on
-- first call and persists for the session. recipeSources.topDecorCrafterByProf reads it too.
--
-- Returned shape: out[profName][expDisplay] = { recipeSet, total, skills }.
-- recipeSet is keyed by spellID (which matches char.knownRecipes keys). skills is the skill
-- each recipe asks for (the game's "Requires <Exp> <Prof> (N)") by itemID: from the lowest
-- of those still to learn, the Alts cell says the skill is enough. It replaces a hand table
-- from Wowhead's guides that was wrong on 8 of 102 buckets (docs/HDG_TEST_AUDIT_2026-10-31.md).
--
-- DecorDB's `expansion` field is the profession skill line ("Classic Alchemy",
-- "Kul Tiran Alchemy / Zandalari Alchemy"); HDG.Expansion.FromSkillLine maps it to
-- the display name the EXPANSION_DATA columns use. Stripping the profession and
-- asking GetByApi missed every Battle for Azeroth line.
local function _addToDecorIndex(out, r)
    local expDisplay = HDG.Expansion.FromSkillLine(r.expansion)
    local profBucket = out[r.profession] or {}
    out[r.profession] = profBucket
    local cell = profBucket[expDisplay] or { recipeSet = {}, total = 0, skills = {} }
    profBucket[expDisplay] = cell
    cell.recipeSet[r.spellID] = true
    cell.total = cell.total + 1
    cell.skills[r.itemID] = HDG.StaticData.RecipeSources:Get(r.itemID).skill  -- exception(nullable): the source builder leaves skill nil when the game's text has no "(N)"
end

Selectors:Register("alts.decorRecipeIndex", {
    reads    = {"session.resolvers.staticData.tick"},
    memoized = true,
    fn = function()
        local out = {}
        for _, r in pairs(HDG.StaticData.Recipes:GetAll()) do _addToDecorIndex(out, r) end
        return out
    end,
})

-- { [profession] = { [expansion] = { m, ... } } } of the released decor recipes; `m` is a row of
-- recipes.allRecipes. The skill each asks for is alts.decorRecipeIndex's.
Selectors:Register("alts.recipes", {
    memoized = true, calls = { "recipes.decorRecipes" },
    fn = function(state, ctx)
        local out = {}
        for _, m in ipairs(Selectors:Call("recipes.decorRecipes", state, ctx)) do
            if m.expansion then   -- exception(nullable): a recipe read from the game before its expansion was
                local byExp = out[m.profession] or {}   -- exception(nullable): the profession's first
                out[m.profession] = byExp
                byExp[m.expansion] = byExp[m.expansion] or {}   -- exception(nullable): the expansion's first
                table.insert(byExp[m.expansion], m)
            end
        end
        return out
    end,
})

-- ===== The characters =========================================================

-- One profession's skill per expansion. A line two spellings name keeps the better.
local function _skillOf(prof)
    local out = {}
    for key, line in pairs(prof.skillLines) do
        local i = aliasIndex(key)   -- exception(nullable): a skill line of no expansion
        if i and (line.max or 0) > 0 and (not out[i] or line.current > out[i].current) then   -- exception(boundary): saved data from before a line had its maximum
            out[i] = { current = line.current, max = line.max }
        end
    end
    return out
end

-- The lowest skill any of `list` still to learn asks for.
local function _easiestLeft(list, known, skills)
    local out
    for _, m in ipairs(list) do
        local skill = not known[m.itemID] and skills[m.itemID]   -- exception(nullable): the game names no skill for it
        if skill then out = math.min(out or skill, skill) end   -- exception(nullable): the first
    end
    return out
end
local function _stateOf(cell, needed)
    if cell.total == 0 then return "none" end
    if cell.known >= cell.total then return "all" end
    if needed and cell.current < needed then return "low" end   -- exception(nullable): the game names no skill for them
    return "can"
end
local NO_SKILLS = { skills = {} }
-- Each cell of `skill` with the decor recipes of its expansion and which of them `known` has.
local function _countDecor(profession, skill, known, env)
    local recipes, index = env.recipes[profession.name] or {}, env.index[profession.name] or {}   -- exception(nullable): no decor recipes
    profession.cells = skill
    for i, cell in pairs(skill) do
        local exp = C.EXPANSION_DATA[i].display
        local list = recipes[exp] or {}   -- exception(nullable): none in this expansion
        cell.total, cell.known = #list, 0
        for _, m in ipairs(list) do
            if known[m.itemID] then cell.known = cell.known + 1 end
        end
        cell.state = _stateOf(cell, _easiestLeft(list, known, (index[exp] or NO_SKILLS).skills))   -- exception(nullable): recipes only the game has told of
        profession.count = profession.count + cell.known
    end
    return profession
end

local function _professionRow(entry, name, id)
    return { name = entry and entry.name or name, atlas = entry and entry.atlas or C.OTHER_PROFESSION_ATLASES[id or 0],   -- exception(nullable): Fishing and Archaeology make no decor; a record from before professions carried their id
             isGathering = entry ~= nil and C.GATHERING_PROFESSIONS[entry.name] == true, count = 0 }
end
-- One the character has: a guild's or a linked one is saved with no skill, and is left out.
local function _professionsOf(char, known, env)
    local out = {}
    for name, prof in pairs(char.professions) do
        local skill = _skillOf(prof)
        if next(skill) then
            out[#out + 1] = _countDecor(_professionRow(HDG.Profession.GetByID(prof.professionID), name, prof.professionID), skill, known, env)
        end
    end
    table.sort(out, function(a, b) return a.name < b.name end)
    return out
end

local function _knownOf(char, env)
    local out, count = {}, 0
    for _, prof in pairs(char.professions) do
        for spellID in pairs(prof.knownRecipes) do
            local itemID = env.spellToItem[spellID]   -- exception(nullable): most recipes are not decor
            if itemID and env.isDecor[itemID] and not out[itemID] then out[itemID], count = true, count + 1 end
        end
    end
    return out, count
end

local function _character(key, char, env)
    local known, count = _knownOf(char, env)
    local professions = _professionsOf(char, known, env)
    return {
        key = key, name = char.name or key, realm = char.realm or "", classFile = char.classFile,   -- exception(boundary): saved data from before the name was
        isMe = key == env.me, isHidden = char.hidden == true, knowsFindLumber = char.knowsFindLumber == true,
        hasProfessions = #professions > 0, professions = professions, known = known, count = count,
    }
end

local function _youFirst(a, b)
    if a.isMe ~= b.isMe then return a.isMe end
    if a.name == b.name then return a.key < b.key end
    return a.name < b.name
end
local function _environment(state, ctx)
    local env = { me = HDG.SessionIdentity.GetCharKey(state), isDecor = {} }
    env.recipes, env.index = Selectors:Call("alts.recipes", state, ctx), Selectors:Call("alts.decorRecipeIndex", state, ctx)
    env.spellToItem = Selectors:Call("recipes.spellToItem", state, ctx)
    for _, m in ipairs(Selectors:Call("recipes.decorRecipes", state, ctx)) do env.isDecor[m.itemID] = true end
    return env
end

-- { active = { character }, hidden = { character }, byKey }. It reads one field of each roster
-- record, so a reagent or essence snapshot (every bag change) keeps the memo.
Selectors:Register("alts.roster", {
    memoized = true,
    reads = { "account.characters.*.professions", "account.characters.*.hidden", "account.characters.*.name",
              "account.characters.*.realm", "account.characters.*.classFile", "account.characters.*.knowsFindLumber",
              "session.identity.charKey" },
    calls = { "alts.recipes", "alts.decorRecipeIndex", "recipes.spellToItem", "recipes.decorRecipes" },
    fn = function(state, ctx)
        local env, out = _environment(state, ctx), { active = {}, hidden = {}, byKey = {} }
        for key, char in pairs(state.account.characters) do
            local c = _character(key, char, env)
            table.insert((c.isHidden or not c.hasProfessions) and out.hidden or out.active, c)
            out.byKey[key] = c
        end
        table.sort(out.active, _youFirst)
        table.sort(out.hidden, _youFirst)
        return out
    end,
})

-- ----- All of them -----

local function _bestSkill(chars, name)
    local out = {}
    for _, c in ipairs(chars) do
        for _, profession in ipairs(c.professions) do
            for i, cell in pairs(profession.name == name and profession.cells or {}) do   -- exception(false-positive): another profession has nothing to add
                if not out[i] or cell.current > out[i].current then out[i] = { current = cell.current, max = cell.max } end
            end
        end
    end
    return out
end

-- Everyone shown as one character: every profession, whoever has it.
Selectors:Register("alts.everyone", {
    memoized = true, calls = { "alts.roster", "alts.recipes", "alts.decorRecipeIndex" },
    fn = function(state, ctx)
        local chars = Selectors:Call("alts.roster", state, ctx).active
        local env = { recipes = Selectors:Call("alts.recipes", state, ctx), index = Selectors:Call("alts.decorRecipeIndex", state, ctx) }
        local out = { key = EVERYONE, professions = {}, known = {}, count = 0 }
        for _, c in ipairs(chars) do
            for itemID in pairs(c.known) do
                if not out.known[itemID] then out.known[itemID], out.count = true, out.count + 1 end
            end
        end
        for _, entry in HDG.Profession.Each() do
            table.insert(out.professions, _countDecor(_professionRow(entry), _bestSkill(chars, entry.name), out.known, env))
        end
        return out
    end,
})

-- ===== The list ===============================================================

Selectors:DefinePath("alts.population", "session.ui.alts.charsPopulation")
Selectors:DefineEnum("alts.isPopulation", "session.ui.alts.charsPopulation", { "active", "hidden" })
for population, key in pairs({ active = "ALTS_SHOWN_N", hidden = "ALTS_HIDDEN_N" }) do
    Selectors:Register("alts.tab_" .. population, {
        reads = WORDS, calls = { "alts.roster" },
        fn = function(state, ctx) return _text(key):format(#Selectors:Call("alts.roster", state, ctx)[population]) end,
    })
end

-- row = { key, c }
Selectors:Register("alts.rows", {
    memoized = true, calls = { "alts.population", "alts.roster", "alts.everyone" },
    fn = function(state, ctx)
        local population, out = Selectors:Call("alts.population", state, ctx), {}
        if population == "active" then out[1] = { key = EVERYONE, c = Selectors:Call("alts.everyone", state, ctx) } end
        for _, c in ipairs(Selectors:Call("alts.roster", state, ctx)[population]) do out[#out + 1] = { key = c.key, c = c } end
        return out
    end,
})
Selectors:Register("alts.isListBlank", {
    calls = { "alts.rows" }, fn = function(state, ctx) return #Selectors:Call("alts.rows", state, ctx) == 0 end,
})

-- Whose page shows: the picked one while the list has them, else the first in it.
Selectors:Register("alts.shown", {
    memoized = true, reads = { "session.ui.alts.charKey" }, calls = { "alts.rows", "alts.everyone" },
    fn = function(state, ctx)
        local rows = Selectors:Call("alts.rows", state, ctx)
        for _, row in ipairs(rows) do
            if row.key == state.session.ui.alts.charKey then return row.c end
        end
        return rows[1] and rows[1].c or Selectors:Call("alts.everyone", state, ctx)   -- exception(nullable): nobody is hidden
    end,
})

-- ===== The page's head ========================================================

local function _shown(state, ctx) return Selectors:Call("alts.shown", state, ctx) end

Selectors:Register("alts.isChar",  { calls = { "alts.shown" }, fn = function(state, ctx) return _shown(state, ctx).key ~= EVERYONE end })
Selectors:Register("alts.canHide", { calls = { "alts.shown" }, fn = function(state, ctx)
    local c = _shown(state, ctx)
    return c.key ~= EVERYONE and c.hasProfessions
end })
Selectors:Register("alts.hideText", { reads = WORDS, calls = { "alts.shown" }, fn = function(state, ctx)
    return _text(_shown(state, ctx).isHidden and "ALTS_SHOW" or "ALTS_HIDE")
end })
Selectors:Register("alts.name", { reads = WORDS, calls = { "alts.shown" }, fn = function(state, ctx)
    local c = _shown(state, ctx)
    return c.key == EVERYONE and _text("ALTS_EVERYONE") or HDG.Theme:ClassName(c.name, c.classFile)
end })

local DAY = 86400
local function _lastPlayed(c, lastSeen)
    if c.isMe then return _text("ALTS_PLAYING") end
    if not lastSeen or lastSeen == 0 then return nil end   -- exception(boundary): saved data from before it was kept
    local days = math.floor((_G.time() - lastSeen) / DAY)   -- exception(boundary): the wall clock, for "how long ago"
    return days < 1 and _text("ALTS_PLAYED_TODAY") or HDG.CraftWords.Many("ALTS_PLAYED", days)
end
Selectors:Register("alts.facts", {
    reads = { "account.characters.*.lastSeen", "account.config.locale", "account.config.scheme" }, calls = { "alts.shown" },
    fn = function(state, ctx)
        local c, W = _shown(state, ctx), HDG.CraftWords
        if c.key == EVERYONE then return _text("ALTS_EVERYONE_FACTS") end
        local parts = { c.knowsFindLumber and W.CHECK .. " " .. W.Ok(_text("ALTS_FIND_LUMBER")) or W.Low(_text("ALTS_NO_FIND_LUMBER")) }
        if c.realm ~= "" then table.insert(parts, 1, c.realm) end
        parts[#parts + 1] = _lastPlayed(c, state.account.characters[c.key].lastSeen)
        return table.concat(parts, "    ")
    end,
})

-- ===== The grid ===============================================================

-- A square in a cell's colour, as it looks on the grid's dark ground.
local function _swatch(token)
    local tone, part = HDG.Theme:GetColor(token), C.ALTS_STAGE.WASH
    local function over(v) return math.floor((v * part + 0.07 * (1 - part)) * 255) end
    return ("|TInterface\\Buttons\\WHITE8X8:12:12:0:0:8:8:0:8:0:8:%d:%d:%d|t "):format(over(tone.r), over(tone.g), over(tone.b))
end
-- What the cells' colours say. Written here, not on the widgets, so a change of scheme repaints it.
Selectors:Register("alts.keyText", {
    reads = WORDS,
    fn = function()
        local out = {}
        for i, id in ipairs({ "all", "can", "low" }) do out[i] = _swatch(C.ALTS_STAGE.TONES[id]) .. _text("ALTS_KEY_" .. id:upper()) end
        return table.concat(out, "     ")
    end,
})

Selectors:Register("alts.hasGrid", { calls = { "alts.shown" }, fn = function(state, ctx) return #_shown(state, ctx).professions > 0 end })
Selectors:Register("alts.isBlank", { calls = { "alts.shown" }, fn = function(state, ctx) return #_shown(state, ctx).professions == 0 end })
Selectors:Register("alts.blankText", { reads = WORDS, calls = { "alts.shown" }, fn = function(state, ctx)
    local c = _shown(state, ctx)
    return c.key == EVERYONE and "" or _text("ALTS_BLANK_BODY"):format(c.name)
end })

-- The grid's rows, tall for one character. The gathering professions stand under a rule when
-- every profession is listed.
Selectors:Register("alts.grid", {
    memoized = true, calls = { "alts.shown" },
    fn = function(state, ctx)
        local c, rows, isRuled = _shown(state, ctx), {}, false
        local isAll = c.key == EVERYONE
        for i, p in ipairs(c.professions) do
            rows[i] = { name = p.name, atlas = p.atlas, cells = p.cells, hasRule = isAll and p.isGathering and not isRuled }
            isRuled = isRuled or p.isGathering
        end
        return { rows = rows, isTall = not isAll }
    end,
})

-- ----- The picked cell -----

local function _hasProfession(c, name)
    for _, p in ipairs(c.professions) do
        if p.name == name then return true end
    end
    return false
end
-- Before a pick: one character's profession with the most decor recipes known, whole; for all
-- of them Inscription, which has the most to make, in the newest expansion.
local function _firstCell(c)
    if c.key == EVERYONE then return { profession = C.ALTS_STAGE.FIRST, expansion = C.EXPANSION_DATA[#C.EXPANSION_DATA].display } end
    local best = c.professions[1]
    for _, p in ipairs(c.professions) do
        if p.count > best.count then best = p end
    end
    return { profession = best.name }
end
-- { profession, expansion }, expansion nil for all of them; false with no grid.
Selectors:Register("alts.cell", {
    memoized = true, reads = { "session.ui.alts.profession", "session.ui.alts.expansion" }, calls = { "alts.shown" },
    fn = function(state, ctx)
        local c, ui = _shown(state, ctx), state.session.ui.alts
        if #c.professions == 0 then return false end
        if _hasProfession(c, ui.profession) then return { profession = ui.profession, expansion = ui.expansion } end
        return _firstCell(c)
    end,
})

local function _addTiles(out, list, known)
    for _, m in ipairs(list) do
        local isKnown = known[m.itemID] == true
        out[#out + 1] = { itemID = m.itemID, name = m.name, expansion = m.expansion, isKnown = isKnown, isMissing = not isKnown, isUnknown = not m.isKnown }
    end
end
local function _missingFirst(a, b)
    if a.isKnown ~= b.isKnown then return b.isKnown end
    if a.name == b.name then return a.itemID < b.itemID end
    return a.name < b.name
end
-- The cell's decor (HDGR_Controller_DecorTiles.lua), the ones to learn first.
Selectors:Register("alts.tiles", {
    memoized = true, calls = { "alts.shown", "alts.cell", "alts.recipes" },
    fn = function(state, ctx)
        local cell, out = Selectors:Call("alts.cell", state, ctx), {}
        local byExp = cell and Selectors:Call("alts.recipes", state, ctx)[cell.profession] or {}   -- exception(nullable): no grid, or a profession with no decor
        for expansion, list in pairs(byExp) do
            if not cell.expansion or expansion == cell.expansion then _addTiles(out, list, _shown(state, ctx).known) end
        end
        table.sort(out, _missingFirst)
        return out
    end,
})
Selectors:Register("alts.missing", {
    memoized = true, calls = { "alts.tiles" },
    fn = function(state, ctx)
        local out = {}
        for _, tile in ipairs(Selectors:Call("alts.tiles", state, ctx)) do
            if tile.isMissing then out[#out + 1] = tile end
        end
        return out
    end,
})
Selectors:Register("alts.hasMissing", {
    calls = { "alts.missing" }, fn = function(state, ctx) return #Selectors:Call("alts.missing", state, ctx) > 0 end,
})
Selectors:Register("alts.hasTiles", { calls = { "alts.tiles" }, fn = function(state, ctx) return #Selectors:Call("alts.tiles", state, ctx) > 0 end })
Selectors:Register("alts.noTiles",  { calls = { "alts.tiles" }, fn = function(state, ctx) return #Selectors:Call("alts.tiles", state, ctx) == 0 end })
Selectors:Register("alts.cellTitle", {
    reads = WORDS, calls = { "alts.cell" },
    fn = function(state, ctx)
        local cell = Selectors:Call("alts.cell", state, ctx)
        if not cell then return "" end   -- exception(nullable): no grid
        if not cell.expansion then return cell.profession end
        return cell.profession .. ", " .. HDG.Theme:ExpansionCode(cell.expansion) .. cell.expansion .. "|r"
    end,
})
Selectors:Register("alts.knownText", {
    reads = WORDS, calls = { "alts.tiles", "alts.missing" },
    fn = function(state, ctx)
        local n = #Selectors:Call("alts.tiles", state, ctx)
        return n == 0 and "" or _text("ALTS_KNOWN_OF"):format(n - #Selectors:Call("alts.missing", state, ctx), n)
    end,
})

-- A handful are drawn large. All characters' grid leaves the box one row's room.
Selectors:Register("alts.tile", {
    calls = { "alts.shown", "alts.tiles" },
    fn = function(state, ctx)
        local T = C.ALTS_STAGE.TILES
        if _shown(state, ctx).key == EVERYONE then return T.all end
        local n = #Selectors:Call("alts.tiles", state, ctx)
        for _, tile in ipairs(T) do
            if n <= tile.most then return tile end
        end
    end,
})
for name, field in pairs({ tileColumns = "across", tileWidth = "width", tileHeight = "height" }) do
    Selectors:Register("alts." .. name, { calls = { "alts.tile" }, fn = function(state, ctx) return Selectors:Call("alts.tile", state, ctx)[field] end })
end
