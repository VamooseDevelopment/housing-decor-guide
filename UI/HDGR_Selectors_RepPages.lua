-- HDGR_Selectors_RepPages.lua
-- ============================================================================
-- The picked reputation's page: its name and what is collected, the picture of the item
-- picked from what it sells, the box with the player's standing and the ladder of what each
-- step gives, and the box along the foot for the item: what it costs and who sells it.
-- The reputations and the words for a standing are HDGR_Selectors_Reputations.lua's
-- (HDG.RepModels). Sizes are Constants.REP_STAGE.

HDG = HDG or {}
local Selectors = HDG.Selectors
local C  = HDG.Constants
local P  = C.REP_STAGE
local RM = HDG.RepModels
local RF = HDG.RepFilters
local TICK = "|A:common-icon-checkmark:12:12|a "

local UI_PATH = "session.ui.reputations"

local function _text(key) return HDG.Locale:Get(key) end
local function _paint(token, text) return HDG.Theme:ColorCode(token) .. text .. "|r" end

-- ===== What is picked =========================================================

-- { rep, st }: the picked reputation and where the player stands with it.
Selectors:Register("reputations.subject", {
    memoized = true,
    reads = { UI_PATH .. ".selected" },
    calls = { "reputations.index", "reputations.stats" },
    fn = function(state, ctx)
        local key = state.session.ui.reputations.selected
        local rep = key and Selectors:Call("reputations.index", state, ctx).byKey[key]   -- exception(nullable): nothing picked yet, or a pick the new catalog no longer has
        return rep and { rep = rep, st = Selectors:Call("reputations.stats", state, ctx)[key] } or nil
    end,
})

-- A selector of it, and what it says while there is none.
local function _ofPage(name, blank, spec)
    local calls = { "reputations.subject" }
    for _, call in ipairs(spec.calls or {}) do calls[#calls + 1] = call end   -- exception(optional): some need only what is picked
    Selectors:Register("reputations." .. name, {
        memoized = spec.memoized, reads = spec.reads, calls = calls,
        fn = function(state, ctx)
            local x = Selectors:Call("reputations.subject", state, ctx)
            if not x then return blank end   -- exception(nullable): nothing picked yet
            return spec.fn(x, state, ctx)
        end,
    })
end

_ofPage("hasPick", false, { fn = function() return true end })

-- The row of the list that is picked. By zone a reputation has a row in each of its zones:
-- the one clicked, else its first.
Selectors:Register("reputations.selectedRow", {
    memoized = true,
    reads = { UI_PATH .. ".selected", UI_PATH .. ".selectedRow" },
    calls = { "reputations.listRows" },
    fn = function(state, ctx)
        local ui, first = state.session.ui.reputations, nil
        if not ui.selected then return nil end   -- exception(nullable): nothing picked yet
        for _, row in ipairs(Selectors:Call("reputations.listRows", state, ctx)) do
            if row.rep == ui.selected then
                if row.key == ui.selectedRow then return row.key end
                first = first or row.key
            end
        end
        return first
    end,
})

-- The item picked from what it sells; unpicked, the first worth showing.
_ofPage("item", nil, {
    reads = { UI_PATH .. ".selectedItem" },
    fn = function(x, state)
        for _, item in ipairs(x.rep.items) do
            if item.key == state.session.ui.reputations.selectedItem then return item end
        end
        return RM.Face(x.rep, x.st)
    end,
})
-- Who sells it: the one picked, else the first this character can deal with, else the first.
local function _vendorOf(item, wanted, me)
    local mine
    for _, v in ipairs(item.vendors) do
        if v.key == wanted then return v end
        if not mine and not HDG.VendorRank.OtherSide(v.side, me) then mine = v end
    end
    return mine or item.vendors[1]   -- exception(nullable): a decor whose vendor the catalog doesn't name
end
_ofPage("vendor", nil, {
    reads = { UI_PATH .. ".selectedVendor", "session.identity.factionGroup" },
    calls = { "reputations.item" },
    fn = function(_, state, ctx)
        return _vendorOf(Selectors:Call("reputations.item", state, ctx), state.session.ui.reputations.selectedVendor,
                         state.session.identity.factionGroup)
    end,
})

-- ===== The name, and what is collected ========================================

_ofPage("title", "", { fn = function(x) return x.rep.name end })
_ofPage("facts", "", {
    reads = { "account.config.locale" },
    fn = function(x)
        local exp, side = RF.Label("exp", x.rep.expansion), RM.SideName(x.rep)
        return side and exp .. "   " .. side or exp   -- exception(nullable): most reputations are anyone's
    end,
})
_ofPage("ownedText", "", {   -- on the picture: the ondark colours
    reads = { "account.config.locale", "account.config.scheme" },
    fn = function(x)
        local noun = x.rep.noun:upper()
        if x.st.done and x.st.total == 1 then return TICK .. _paint("ondark.success", _text(x.rep.nDecor == 1 and "REP_TIP_COLLECTED" or "REP_TIP_KNOWN")) end
        if x.st.done then return TICK .. _paint("ondark.success", _text("REP_ALL_N_" .. noun):format(x.st.total)) end
        return _text("REP_N_OF_M_" .. noun):format(x.st.count.got, x.st.total)
    end,
})
_ofPage("showAllText", "", {
    reads = { "account.config.locale" },
    fn = function(x) return _text(x.rep.nDecor == 1 and "ACQ_SHOW_IN_DECOR" or "DQ_ALL_IN_DECOR") end,
})
_ofPage("hasDecor", false, { fn = function(x) return x.rep.nDecor > 0 end })

-- The decor that can be bought now, and whether every one is on the shopping list.
_ofPage("toBuy", { ids = {}, allListed = false }, {
    memoized = true,
    calls = { "shopping.activeListItemIDs" },
    fn = function(x, state, ctx)
        local listed, out = Selectors:Call("shopping.activeListItemIDs", state, ctx), { ids = {}, allListed = true }
        for _, item in ipairs(x.rep.items) do
            if item.kind == "decor" and x.st.state[item.key] == "buy" then
                out.ids[#out.ids + 1] = item.itemID
                out.allListed = out.allListed and listed[item.itemID] == true
            end
        end
        out.allListed = out.allListed and #out.ids > 0
        return out
    end,
})
_ofPage("canList", false, { calls = { "reputations.toBuy" }, fn = function(_, state, ctx)
    return #Selectors:Call("reputations.toBuy", state, ctx).ids > 0
end })
_ofPage("listText", "", {
    reads = { "account.config.locale" }, calls = { "reputations.toBuy" },
    fn = function(_, state, ctx)
        local toBuy = Selectors:Call("reputations.toBuy", state, ctx)
        if #toBuy.ids == 0 then return _text("REP_LIST_NONE") end
        if toBuy.allListed then return TICK .. _text("REP_LISTED"):format(#toBuy.ids) end
        return _text("REP_LIST_ALL"):format(#toBuy.ids)
    end,
})

-- ===== What an item costs, and whether the player has that ====================

local function _decorCost(item, vendor)
    local row = HDG.HousingCatalogObserver.byItemID[item.itemID]
    return vendor and HDG.VendorRank.CostAt(row, vendor) or row.costEntries   -- exception(nullable): no vendor picked
end
-- A source writes its price as copper and { "c" | "i", id, amount } lists.
local function _recipeCost(item, vendor)
    local source, out = item.sourceAt[vendor.key], {}
    if source.copper then out[1] = { currencyID = C.CURRENCY_GOLD, amount = source.copper / 10000 } end
    for _, c in ipairs(source.currency or {}) do   -- exception(optional): one sold for gold alone names none
        out[#out + 1] = { [c[1] == "i" and "itemID" or "currencyID"] = c[2], amount = c[3] }
    end
    return out
end
local function _costOf(item, vendor)
    return item.kind == "decor" and _decorCost(item, vendor) or _recipeCost(item, vendor)
end

local function _costName(e) return HDG.Format.CostName(e) or HDG.Format.CostKey(e) end   -- exception(nullable): a currency the client doesn't know shows its number
-- "1,250 <icon> Resonance Crystals"; gold's coin says it all.
local function _costPart(e)
    if e.currencyID == C.CURRENCY_GOLD then return HDG.Format.FormatCost(e.amount, e) end
    if e.itemID and not e.icon then return RM.Amount(e.amount) .. " " .. _costName(e) end   -- exception(nullable): a recipe's price carries no icon
    return HDG.Format.FormatCost(e.amount, e) .. " " .. _costName(e)
end
local function _isShort(e) return HDG.Wallet.Have(e) < e.amount end
local function _join(parts) return table.concat(parts, " " .. _text("REP_AND") .. " ") end

-- "Costs 1,250 Resonance Crystals and 40 gold": what is still to be bought marks in orange the part
-- the player is short of.
local function _costLine(entries, marksShort)
    if #entries == 0 then return _text("REP_NO_PRICE") end
    local parts = {}
    for i, e in ipairs(entries) do
        local part = _costPart(e)
        parts[i] = marksShort and _isShort(e) and _paint("diag.warn", part) or part
    end
    return _paint("semantic.accent", _text("RS_COSTS")) .. " " .. _join(parts)
end
-- "You need 90 more Dragon Isles Supplies", or nil when the player has it all.
local function _shortLine(entries)
    local parts = {}
    for _, e in ipairs(entries) do
        if _isShort(e) then
            parts[#parts + 1] = _text("REP_N_MORE"):format(RM.Amount(math.ceil(e.amount - HDG.Wallet.Have(e))), _costName(e))
        end
    end
    return #parts > 0 and _text("REP_YOU_NEED"):format(_join(parts)) or nil
end

-- ===== The box along the foot =================================================

local STATE_LINE = {
    got = function(_, item) return TICK .. _paint("semantic.success", _text(item.kind == "decor" and "REP_TIP_COLLECTED" or "REP_TIP_KNOWN")) end,
    buy = function(_, _, entries)
        local short = _shortLine(entries)
        return short and _paint("diag.warn", short) or _paint("semantic.success", _text("REP_CAN_BUY_NOW"))
    end,
    locked  = function(x, item) return _text("REP_NEEDS_HOW"):format(item.label, RM.ToGo(x.st.prog, item.code)) end,
    unknown = function(_, item) return _text("REP_NEEDS_UNKNOWN"):format(item.label) end,
    other   = function(x) return RM.OnlyText(x.rep) end,
}

-- "<book> Inscription recipe", wherever an item is named: the book is its pin's on the map.
local BOOK = ("|T%s:%d:%d|t "):format(C.MAP_PIN.BOOK, P.BOOK, P.BOOK)
local function _recipeText(item) return BOOK .. _text("REP_A_RECIPE"):format(item.profession) end

local function _addLine(rows, width, text)
    rows[#rows + 1] = { kind = "line", key = "line:" .. text, text = text, lines = HDG.TextMeasure:Lines("body", width, text) }
end
local function _whereText(v)
    if not v.canWaypoint then return v.zone end
    return v.zone .. "  " .. HDG.RecipeModels.Coords(v.x, v.y)
end

-- What it is, a line on its state and its price, then a row per vendor.
local function _footRowsOf(x, item, vendor)
    local rows, state = {}, x.st.state[item.key]
    local width = vendor and vendor.mapID and P.TEXT_WIDTH or P.TEXT_WIDTH_NO_MAP
    local entries = _costOf(item, vendor)
    if item.kind == "recipe" then _addLine(rows, width, _recipeText(item)) end
    _addLine(rows, width, STATE_LINE[state](x, item, entries))
    _addLine(rows, width, _costLine(entries, state ~= "got" and state ~= "other"))
    for _, v in ipairs(item.vendors) do
        rows[#rows + 1] = { kind = "vendor", key = v.key, how = #item.vendors == 1 and _text("REP_SOLD_BY") or nil, name = v.name,
                            side = v.side ~= "N" and v.side or nil, where = _whereText(v), isPicked = #item.vendors > 1 and v == vendor }
    end
    return rows
end

local FOOT_READS = { "account.config.locale", "account.config.scheme", "session.itemNames.names", "session.resolvers.wallet.tick",
                     "session.resolvers.bag.tick", "session.resolvers.fonts.tick", "session.resolvers.catalog.tick" }
_ofPage("footRows", {}, {
    memoized = true, reads = FOOT_READS, calls = { "reputations.item", "reputations.vendor" },
    fn = function(x, state, ctx)
        return _footRowsOf(x, Selectors:Call("reputations.item", state, ctx), Selectors:Call("reputations.vendor", state, ctx))
    end,
})
_ofPage("itemName", "", { calls = { "reputations.item" }, fn = function(_, state, ctx) return Selectors:Call("reputations.item", state, ctx).name end })
_ofPage("foldedText", "", {
    memoized = true, reads = FOOT_READS, calls = { "reputations.item", "reputations.vendor" },
    fn = function(_, state, ctx)
        local item = Selectors:Call("reputations.item", state, ctx)
        local parts = {}
        for i, e in ipairs(_costOf(item, Selectors:Call("reputations.vendor", state, ctx))) do parts[i] = _costPart(e) end
        local name = item.kind == "recipe" and BOOK .. item.name or item.name
        return #parts > 0 and _text("REP_FOLDED"):format(name, _join(parts)) or name
    end,
})
_ofPage("isDecor", false, { calls = { "reputations.item" }, fn = function(_, state, ctx) return Selectors:Call("reputations.item", state, ctx).kind == "decor" end })
_ofPage("isRecipe", false, { calls = { "reputations.item" }, fn = function(_, state, ctx) return Selectors:Call("reputations.item", state, ctx).kind == "recipe" end })
_ofPage("isListed", false, {
    calls = { "reputations.item", "shopping.activeListItemIDs" },
    fn = function(_, state, ctx)
        return Selectors:Call("shopping.activeListItemIDs", state, ctx)[Selectors:Call("reputations.item", state, ctx).itemID] == true
    end,
})
_ofPage("addText", "", {
    reads = { "account.config.locale" }, calls = { "reputations.isListed" },
    fn = function(_, state, ctx)
        return Selectors:Call("reputations.isListed", state, ctx) and TICK .. _text("REP_ON_LIST") or _text("COMMON_ADD_SHOPPING")
    end,
})

-- The small map: the vendor's pin, or their zone alone.
_ofPage("mapPoint", nil, {
    memoized = true, calls = { "reputations.vendor", "reputations.isRecipe" },
    fn = function(_, state, ctx)
        local v = Selectors:Call("reputations.vendor", state, ctx)
        if not (v and v.mapID) then return nil end   -- exception(nullable): nobody has placed this vendor
        local point = { mapID = v.mapID, name = v.name, zone = v.zone, face = Selectors:Call("reputations.isRecipe", state, ctx) and "recipe" or nil }
        if v.canWaypoint then point.x, point.y = v.x / 100, v.y / 100 else point.noPin = true end
        return point
    end,
})
_ofPage("hasMapPoint", false, { calls = { "reputations.mapPoint" }, fn = function(_, state, ctx)
    return Selectors:Call("reputations.mapPoint", state, ctx) ~= nil
end })
_ofPage("canGo", false, { calls = { "reputations.vendor" }, fn = function(_, state, ctx)
    local v = Selectors:Call("reputations.vendor", state, ctx)
    return v ~= nil and v.canWaypoint
end })
_ofPage("canOpenVendor", false, { calls = { "reputations.vendor" }, fn = function(_, state, ctx)
    local v = Selectors:Call("reputations.vendor", state, ctx)
    return v ~= nil and v.npcID ~= nil
end })

_ofPage("isPickFolded", false, { reads = { "account.ui.reputations.pickFolded" }, fn = function(_, state) return state.account.ui.reputations.pickFolded end })
_ofPage("isPickOpen", false, { reads = { "account.ui.reputations.pickFolded" }, fn = function(_, state) return not state.account.ui.reputations.pickFolded end })

local function _heightOf(rows)
    local height = 0
    for _, row in ipairs(rows) do height = height + (row.kind == "vendor" and P.VENDOR or row.lines * P.LINE) end
    return height
end
-- One height for all a reputation sells: the ladder must not move as its items are clicked.
_ofPage("pickHeight", 0, {
    memoized = true, reads = { "session.identity.factionGroup", unpack(FOOT_READS) }, calls = { "reputations.isPickFolded" },
    fn = function(x, state, ctx)
        if Selectors:Call("reputations.isPickFolded", state, ctx) then return P.PICK_FOLDED end
        local most = P.PICK_BODY
        for _, item in ipairs(x.rep.items) do
            local rows = _footRowsOf(x, item, _vendorOf(item, nil, state.session.identity.factionGroup))
            most = math.max(most, P.PICK_HEAD + P.PICK_FOOT + _heightOf(rows))
        end
        return P.PICK_PAD + math.min(P.PICK_MOST, most)
    end,
})

-- ===== The standing box =======================================================

_ofPage("atText", "", {
    reads = { "account.config.locale", "account.config.scheme" },
    fn = function(x)
        if x.st.other then return RM.OnlyText(x.rep) end
        if not RM.IsKnown(x.st) then return _text("REP_STANDING_UNKNOWN") end
        local at = RM.AtText(x.st.prog)
        return x.st.prog.atTop and _paint("semantic.success", at) or at
    end,
})
_ofPage("hasStanding", false, { fn = function(x) return not x.st.other and RM.IsKnown(x.st) end })
_ofPage("hasNote", false, { fn = function(x) return x.st.other or not RM.IsKnown(x.st) end })   -- exception(false-positive): either is a reason, not a default
_ofPage("noteText", "", {
    reads = { "account.config.locale" },
    fn = function(x)
        if x.st.other then return _text("REP_CANT_EARN"):format(x.rep.name) end
        return RM.IsKnown(x.st) and "" or _text("REP_NO_STANDING"):format(x.rep.name)
    end,
})
_ofPage("valueText", "", {
    reads = { "account.config.locale" },
    fn = function(x)
        local prog = x.st.prog
        if x.st.other or not RM.IsKnown(x.st) or prog.span <= 0 then return "" end
        return _text("REP_VALUE"):format(RM.Amount(prog.into), RM.Amount(prog.span))
    end,
})
_ofPage("progress", 0, { fn = function(x) return RM.IsKnown(x.st) and RM.Part(x.st.prog) or 0 end })
_ofPage("isMax", false, { fn = function(x) return RM.IsKnown(x.st) and x.st.prog.atTop end })
_ofPage("barVariant", "accent", { calls = { "reputations.isMax" }, fn = function(_, state, ctx)
    return Selectors:Call("reputations.isMax", state, ctx) and "success" or "accent"
end })
_ofPage("watchText", "", { fn = function() return _G.SHOW_FACTION_ON_MAINSCREEN end })   -- the Reputation panel's own words
_ofPage("isWatched", false, {
    reads = { "session.resolvers.rep.tick" },
    fn = function(x) return x.rep.factionID ~= nil and HDG.RepObserver:IsWatched(x.rep.factionID) end,
})

-- ----- The ladder -----
-- A rung per step, then what that step gives: rows by name, or one row of pictures.
--   rung  = { kind, key, label, mark = "met"|"next"|"later"|"unknown", isNext, text?, tone? }
--   item  = { kind, key, item (key), itemID, name, what (a recipe's line), state, isPicked, tip, own (its
--             height without the room under the last) }
--   tiles = { kind, key, size, tiles = { item rows } }
-- Every row carries `height`, and its share of the line between this rung and the next:
-- `line`, the length under its marker (nil at the last), and `fill`, how much of that is
-- behind the player.

local function _markOf(tier, before, x)
    if x.st.other then return "later" end
    if not (tier.code and RM.IsKnown(x.st)) then return "unknown" end   -- exception(nullable): a gate no code maps to
    local met = HDG.RepObserver.Meets(x.st.prog, tier.code)
    if met == nil then return "unknown" end   -- a standing asked of a friendship track: two scales
    if met then return "met" end
    return (before == nil or before == "met") and "next" or "later"
end
local function _toBuyIn(tier, st)
    local n = 0
    for _, item in ipairs(tier.items) do
        if st.state[item.key] == "buy" then n = n + 1 end
    end
    return n
end
local function _rungText(tier, mark, x)
    if x.st.other then return nil end
    if mark == "unknown" then return _text("REP_CANT_CHECK") end
    if mark ~= "met" then return RM.ToGo(x.st.prog, tier.code) end
    local n = _toBuyIn(tier, x.st)
    return n > 0 and _text("REP_N_TO_BUY"):format(n) or nil, "buy"
end
-- How much of the way from one rung to the next is behind the player, 0 to 1.
local function _gone(tier, after, mark, st)
    if mark ~= "met" then return 0 end
    if not after.code then return 0 end   -- exception(nullable): a gate no code maps to
    if after.code <= st.prog.code then return 1 end
    return (st.prog.code - tier.code + RM.Part(st.prog)) / (after.code - tier.code)
end

local function _tipOf(item, x, vendor)
    local lines, entries = {}, _costOf(item, vendor)
    if item.kind == "recipe" then lines[1] = _recipeText(item) end
    lines[#lines + 1] = STATE_LINE[x.st.state[item.key]](x, item, entries)
    lines[#lines + 1] = _costLine(entries, false)
    return { title = item.name, body = table.concat(lines, "\n") }
end

local function _acrossOf(size) return math.floor((P.TILES_WIDTH + P.TILE_GAP) / (size + P.TILE_GAP)) end
local function _tilesHeight(n, size) return math.ceil(n / _acrossOf(size)) * (size + P.TILE_GAP) - P.TILE_GAP end
local function _ladderHeight(tiers, contentHeight)
    local height = -P.RUNG_GAP
    for _, tier in ipairs(tiers) do height = height + P.RUNG + contentHeight(tier.items) + P.RUNG_GAP end
    return height
end
-- A recipe's name may take two lines over the one that says what it is.
local function _itemHeight(item)
    if item.kind ~= "recipe" then return P.ITEM end
    return math.max(P.ITEM, HDG.TextMeasure:Lines("body", P.ITEM_NAME, item.name) * P.ITEM_LINE + P.ITEM_WHAT + P.ITEM_PAD)
end
local function _namesHeight(items)
    local height = 0
    for _, item in ipairs(items) do height = height + _itemHeight(item) end
    return height
end
-- nil = by name; else the size of its pictures.
local function _tileSize(tiers, room)
    if _ladderHeight(tiers, _namesHeight) <= room then return nil end
    for _, size in ipairs(P.TILES) do
        if _ladderHeight(tiers, function(items) return _tilesHeight(#items, size) end) <= room then return size end
    end
    return P.TILES[#P.TILES]
end

local function _contentRows(tier, size, asRow)
    local rows = {}
    for i, item in ipairs(tier.items) do rows[i] = asRow(item) end
    if not size then return rows end
    return { { kind = "tiles", key = "tiles:" .. tier.key, size = size, tiles = rows, height = _tilesHeight(#rows, size) } }
end
-- The line runs from under the rung's marker down through every row to the next rung.
local function _drawLine(rows, gone)
    local length = 0
    for _, row in ipairs(rows) do
        row.line = row.kind == "rung" and row.height - P.MARKER or row.height
        length = length + row.line
    end
    local left = length * gone
    for _, row in ipairs(rows) do
        row.fill = math.min(row.line, left)
        left = left - row.fill
    end
end

local function _rungRows(x, i, mark, size, asRow)
    local tier, after = x.rep.tiers[i], x.rep.tiers[i + 1]
    local text, tone = _rungText(tier, mark, x)
    local rows = { { kind = "rung", key = tier.key, label = tier.label, mark = mark, text = text, tone = tone, height = P.RUNG } }
    for _, row in ipairs(_contentRows(tier, size, asRow)) do rows[#rows + 1] = row end
    if not after then return rows end   -- exception(nullable): the last rung
    rows[#rows].height = rows[#rows].height + P.RUNG_GAP
    _drawLine(rows, _gone(tier, after, mark, x.st))
    return rows
end

local function _barHeight(state, ctx)
    local S = C.DECOR_STAGE
    return Selectors:Call("reputations.menusOpen", state, ctx) and S.BAR_ROW + S.BAR_PAD or 0
end
-- All of the box that is not its ladder.
_ofPage("boxPad", 0, {
    calls = { "reputations.hasStanding" },
    fn = function(_, state, ctx)
        return P.BOX_PAD + (Selectors:Call("reputations.hasStanding", state, ctx) and P.BOX_WATCH or P.BOX_NOTE)
    end,
})
-- The room for the box with the filter bar open: opening it must not redraw the ladder.
_ofPage("tileSize", nil, {
    reads = { "session.resolvers.fonts.tick" },
    calls = { "reputations.pickHeight", "reputations.boxPad" },
    fn = function(x, state, ctx)
        local S = C.DECOR_STAGE
        local room = P.ROOM - P.BOX_TOP - Selectors:Call("reputations.pickHeight", state, ctx) - P.BOX_GAP
                     - S.BAR_ROW - S.BAR_PAD - P.BAR_GAP - Selectors:Call("reputations.boxPad", state, ctx)
        return _tileSize(x.rep.tiers, room)
    end,
})
_ofPage("ladderRows", {}, {
    memoized = true,
    reads = { "session.identity.factionGroup", "session.resolvers.rep.tick", unpack(FOOT_READS) },
    calls = { "reputations.tileSize", "reputations.item" },
    fn = function(x, state, ctx)
        local size, picked, me = Selectors:Call("reputations.tileSize", state, ctx), Selectors:Call("reputations.item", state, ctx), state.session.identity.factionGroup
        local function asRow(item)
            local height = _itemHeight(item)
            return { kind = "item", key = item.key, item = item.key, itemID = item.itemID, name = item.name, state = x.st.state[item.key],
                     what = item.kind == "recipe" and _recipeText(item) or nil,
                     isPicked = item == picked, height = height, own = height, tip = _tipOf(item, x, _vendorOf(item, nil, me)) }
        end
        local out, mark = {}, nil
        for i, tier in ipairs(x.rep.tiers) do
            mark = _markOf(tier, mark, x)
            for _, row in ipairs(_rungRows(x, i, mark, size, asRow)) do out[#out + 1] = row end
        end
        return out
    end,
})

-- As tall as its ladder, up to the box along the foot.
_ofPage("boxHeight", 0, {
    calls = { "reputations.menusOpen", "reputations.pickHeight", "reputations.boxPad", "reputations.ladderRows" },
    fn = function(_, state, ctx)
        local bar, height = _barHeight(state, ctx), Selectors:Call("reputations.boxPad", state, ctx)
        for _, row in ipairs(Selectors:Call("reputations.ladderRows", state, ctx)) do height = height + row.height end
        local most = P.ROOM - P.BOX_TOP - Selectors:Call("reputations.pickHeight", state, ctx) - P.BOX_GAP - (bar > 0 and bar + P.BAR_GAP or 0)
        return math.min(most, height)
    end,
})

-- ===== The page's grid, and the picture =======================================

Selectors:Register("reputations.gridRows", {
    calls = { "reputations.menusOpen", "reputations.boxHeight", "reputations.pickHeight" },
    fn = function(state, ctx)
        return { _barHeight(state, ctx), P.BOX_TOP, Selectors:Call("reputations.boxHeight", state, ctx), "fill",
                 Selectors:Call("reputations.pickHeight", state, ctx) }
    end,
})
_ofPage("scene", nil, {
    memoized = true,
    reads = { "session.resolvers.catalog.tick" },
    calls = { "reputations.pickHeight", "reputations.item" },
    fn = function(x, state, ctx)
        return { color = C.DQ_ROOM_LIGHT[x.rep.expansion], foot = Selectors:Call("reputations.pickHeight", state, ctx), board = P.BOARD,
                 itemID = Selectors:Call("reputations.item", state, ctx).itemID }
    end,
})
