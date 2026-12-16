-- ============================================================================
-- HDGR -- Public API
-- ============================================================================
-- THE ONLY SURFACE ANOTHER ADDON MAY TOUCH. Everything else in HDG is internal
-- and moves without notice; what is declared here is a contract, versioned, and
-- changed by adding rather than by editing.
--
-- WHY IT EXISTS. Aegis's guild blueprint library can tell a member they are
-- missing 35 pieces of a build, and it deliberately knows nothing about where
-- decor comes from -- that is a catalog, a vendor table and a routing engine,
-- all of which live here. Rather than copy any of that into Aegis, Aegis hands
-- over what the SERVER told it and HDG does the part it owns. House Planner
-- does the same with its house and room plans: it counts what is missing and
-- HDG turns that into a list with vendors on it.
--
-- THE CALLER IS NOT TRUSTED TO BE CORRECT, only to be well-meaning. Every
-- argument is checked at this boundary, because a wrong shape from another
-- addon must produce a refusal rather than an error inside HDG's store -- the
-- player would see a HDG error and blame HDG.
--
-- CONSUMERS MUST DEGRADE. HDG is not a dependency of anything that calls this:
-- the calling addon is expected to check `HousingDecorGuide.API` exists and to
-- carry on without it, so nothing here may be required for that addon to work.

-- HDG IS A GLOBAL HERE, not a varargs table -- the convention every other HDGR
-- module follows (`HDG = HDG or {}` with no `local`). Taking the varargs table
-- instead shadowed it with an empty one, so every HDG.* read inside this file
-- came back nil and the first live click threw on HousingCatalogObserver.
HDG = HDG or {}

-- 1: RouteBlueprintToShopping (Aegis).  2: RouteListToShopping (House Planner).
local API = { version = 2 }
HDG.API = API

-- PUBLISHED UNDER THE FULL NAME, not the terse `HDG` global. Another addon
-- reaching for a two-letter global is asking for a collision, and this handle
-- says whose API it is. Aegis reads exactly this.
_G.HousingDecorGuide = _G.HousingDecorGuide or {}
_G.HousingDecorGuide.API = API

-- Blueprint manifest content types. The SAME numbers mean different things in
-- Enum.HousingBlueprintType, which is why they are never called `type` here.
local CT_DECOR, CT_DYE = 3, 4

-- ============================================================================
-- ROUTE A BLUEPRINT'S MISSING PIECES TO A SHOPPING LIST
-- ============================================================================
-- req = {
--   shareCode = "<24 base64 chars>",   -- identity; re-routing UPSERTS its list
--   name      = "Lakeside Retreat",    -- what the list is called
--   entries   = {                      -- straight off the game's own manifest
--     { contentType = 3, recordID = 12345, numMissing = 7 }, ...
--   },
-- }
--
-- Returns  routed, skipped   on success -- how many items landed on the list,
--                            and how many could not be resolved to something
--                            buyable (not in the catalog yet, or structural).
-- Returns  nil, reason       when it will not run: "bad-request", "not-ready".
--
-- IDENTITY IS THE SHARE CODE, matching HDG's own blueprint routing: the list is
-- keyed `blueprint:<shareCode>`, so a member who routes the same build twice
-- refreshes one list instead of collecting duplicates.
--
-- NOT EVERY MISSING PIECE IS BUYABLE. Rooms, house types and fixtures are
-- structural -- there is no vendor for them -- and a decor row the catalog has
-- not baked yet has no itemID. Both are counted as `skipped` and reported to
-- the caller rather than silently dropped, because "35 missing" turning into a
-- list of 23 with no explanation is the kind of arithmetic players screenshot.
function API.RouteBlueprintToShopping(req)
    if type(req) ~= "table" then return nil, "bad-request" end
    local code, name, entries = req.shareCode, req.name, req.entries
    if type(code) ~= "string" or code == "" then return nil, "bad-request" end
    if type(name) ~= "string" or name == "" then return nil, "bad-request" end
    if type(entries) ~= "table" then return nil, "bad-request" end

    -- The catalog is what turns a recordID into something with a vendor. Before
    -- it is ready every lookup would miss and the list would come out empty,
    -- which reads as "this build needs nothing" -- the opposite of the truth.
    if not HDG.HousingCatalogObserver:IsReady() then return nil, "not-ready" end

    local items, skipped = {}, 0
    for _, e in ipairs(entries) do
        local need = type(e) == "table" and e.numMissing or 0
        if type(need) == "number" and need > 0 then
            local ct = e.contentType
            -- npcID 0: the vendor is resolved at routing time from the item,
            -- which is how HDG's own blueprint routing builds these rows.
            local itemID = (ct == CT_DECOR or ct == CT_DYE)
                and HDG.HousingCatalogObserver:ItemIDForEntry(e) or nil
            if itemID then
                items[#items + 1] = { itemID = itemID, npcID = 0, qty = need }
            else
                skipped = skipped + 1
            end
        end
    end

    local encoded = HDG.ShoppingCodec.Encode({
        name = name, items = items,
        meta = { source = "blueprint", url = "blueprint:" .. code, desc = name },
    })
    HDG.Store:Dispatch({ type = HDG.Constants.ACTIONS.SHOPPING_LIST_IMPORT,
                         payload = { encoded = encoded } })
    -- The import makes its list the active one. Count what landed there, not what
    -- was sent: the decoder drops entries the catalog can't match.
    local account = HDG.Store:GetState().account
    local landed  = #account.vendorShoppingLists[account.activeShoppingListId].items

    -- SHOW THE RESULT. A list that lands silently in a closed window is a
    -- click that appeared to do nothing -- same reasoning as HDG's own routing.
    if HDG.Store:GetState().account.ui.shoppingWidgetShown ~= true then
        HDG.Store:Dispatch({ type = HDG.Constants.ACTIONS.SHOPPING_WIDGET_TOGGLE })
    end

    -- TAG "blueprints", NOT "api". Log tags are a closed taxonomy -- Push errors
    -- on an unregistered one -- and they are declared by registered Modules via
    -- `logTags`. This file is deliberately not a Module (no events, no lifecycle,
    -- nothing to initialise), so inventing a tag here would mean declaring one
    -- purely to own a string. The operation IS blueprint routing, and it is what
    -- HDG's own Route to Shopping logs under, so the honest tag already exists.
    HDG.Log:Info("blueprints", ("routed %q via the API: %d item(s), %d skipped")
        :format(name, landed, skipped))
    return landed, skipped
end

-- ============================================================================
-- ROUTE A NAMED LIST TO A SHOPPING LIST (version 2)
-- ============================================================================
-- req = {
--   id      = "vhp:b1" | "vhp:b1:g3",       -- identity; re-sending REFRESHES its list
--   name    = "Lakeside" | "Lakeside: Kitchen",
--   entries = {
--     { contentType = 3, recordID = <decorID>,    count = 2 },
--     { contentType = 4, recordID = <dye itemID>, count = 1 },
--   },
-- }
--
-- Returns  landed, skipped   landed: how many item lines the list now holds.
--                            skipped: the caller's own entry tables that did
--                            not land, in request order ({} when all landed).
-- Returns  nil, reason       when it will not run: "bad-request", "not-ready".
--
-- ONE LIST PER IDENTITY. A house and each of its rooms are separate lists, so
-- the same decor on both is two lines on two lists, never one summed line.
--
-- NOTHING LANDS. When every entry is skipped, or none is sent, an identity HDG
-- already has a list for gets that list emptied in place, and one HDG has
-- never seen gets no list. Either way the active list and the shopping window
-- stay as they are.
--
-- THE NAME ARRIVES WHOLE. It goes to the import beside the share string,
-- because a share string carries ASCII only: a house named with an accent or
-- in Cyrillic would otherwise lose those letters, or all of them.

-- What the shopping window's banner calls the list's origin: "Imported from
-- House Planner: <name>". House Planner is this function's one caller.
local LIST_SOURCE = "House Planner"

-- A count is a whole number of at least one. The codec writes it as text and
-- reads it back with %d, so a 2.5 would vanish on import and come back as
-- "skipped", blaming the catalog for the caller's arithmetic.
local function _isCount(n)
    return type(n) == "number" and n >= 1 and n == math.floor(n)
end

local function _isListEntry(e)
    return type(e) == "table" and type(e.contentType) == "number"
        and type(e.recordID) == "number" and _isCount(e.count)
end

-- The identity rides in the codec's header, which is one line split on commas
-- and not encoded. "vhp:b1,x" comes back as "vhp:b1" and would overwrite the
-- house's list; a line break cuts the header short.
local function _isListID(id)
    return type(id) == "string" and id ~= "" and not id:find("[,\n]")
end

local function _isListRequest(req)
    if type(req) ~= "table" then return false end
    if not _isListID(req.id) then return false end
    if type(req.name) ~= "string" or req.name == "" then return false end
    if type(req.entries) ~= "table" then return false end
    for _, e in ipairs(req.entries) do
        if not _isListEntry(e) then return false end
    end
    return true
end

-- The encoded list, and each entry's item ID by position (false for an entry
-- with nothing to buy: structural, or decor the catalog has no item for).
-- npcID 0: the vendor is resolved from the item, as HDG's own routing does.
local function _encodeList(req)
    local Obs, items, itemIDs = HDG.HousingCatalogObserver, {}, {}
    for i, e in ipairs(req.entries) do
        local itemID = Obs:ItemIDForEntry(e)
        itemIDs[i] = itemID or false
        if itemID then items[#items + 1] = { itemID = itemID, npcID = 0, qty = e.count } end
    end
    local encoded = HDG.ShoppingCodec.Encode({
        name = req.name, items = items,
        meta = { source = LIST_SOURCE, url = req.id, desc = req.name },
    })
    return encoded, itemIDs
end

-- The item IDs the import will keep, read through the decoder the import runs.
-- It drops more than the catalog join does (a dye it does not know, a line it
-- cannot parse), so only its answer says what lands. Encode's own output
-- always decodes.
local function _keptItemIDs(encoded)
    local kept, n = {}, 0
    for _, item in ipairs(HDG.ShoppingCodec.Decode(encoded).items) do
        kept[item.itemID] = true
        n = n + 1
    end
    return kept, n
end

local function _skippedEntries(entries, itemIDs, kept)
    local skipped = {}
    for i, e in ipairs(entries) do
        if not (itemIDs[i] and kept[itemIDs[i]]) then skipped[#skipped + 1] = e end
    end
    return skipped
end

-- The list an identity already has, or nil for one HDG has never seen.
local function _listIDFor(url)
    for id, list in pairs(HDG.Store:GetState().account.vendorShoppingLists) do
        if list.meta and list.meta.url == url then return id end   -- exception(boundary): a list from an older save may carry no meta; the import reducer reads it the same way
    end
    return nil
end

-- Nothing to add (Vamoose, 2026-12-10). A list HDG already has is emptied: a
-- purchase only comes off the ACTIVE list, so once the caller counts nothing
-- missing, the re-send is what clears the lines bought while another list was
-- active. Clearing leaves the active list where it was; an import would make
-- this empty list the active one and put the player's own list out of the window.
local function _emptyList(req, skipped)
    local listID = _listIDFor(req.id)
    if listID then
        HDG.Store:Dispatch({ type = HDG.Constants.ACTIONS.SHOPPING_LIST_CLEAR, payload = { id = listID } })
    end
    HDG.Log:Info("shopping", ("Shopping list %q %s: nothing to add, %d skipped")
        :format(req.name, listID and "emptied" or "not made", #skipped))
end

function API.RouteListToShopping(req)
    if not _isListRequest(req) then return nil, "bad-request" end

    -- HDG loads its catalog on demand, and the caller may be the first thing
    -- this session to need it. Start it, then refuse: the sweep answers on a
    -- later frame, so this call cannot wait for it, and before it lands every
    -- decor would come back skipped. RequestLoad does nothing once a load runs.
    local Obs = HDG.HousingCatalogObserver
    if not Obs:IsReady() then
        Obs:RequestLoad("api")
        return nil, "not-ready"
    end

    local encoded, itemIDs = _encodeList(req)
    local kept, keptCount  = _keptItemIDs(encoded)
    local skipped = _skippedEntries(req.entries, itemIDs, kept)
    if keptCount == 0 then
        _emptyList(req, skipped)
        return 0, skipped
    end

    HDG.Store:Dispatch({ type = HDG.Constants.ACTIONS.SHOPPING_LIST_IMPORT,
                         payload = { encoded = encoded, name = req.name } })
    -- The import makes its list the active one: count what landed there.
    local account = HDG.Store:GetState().account
    local landed  = #account.vendorShoppingLists[account.activeShoppingListId].items
    if account.ui.shoppingWidgetShown ~= true then
        HDG.Store:Dispatch({ type = HDG.Constants.ACTIONS.SHOPPING_WIDGET_TOGGLE })
    end
    HDG.Log:Info("shopping", ("Shopping list %q updated: %d item(s), %d skipped")
        :format(req.name, landed, #skipped))
    return landed, skipped
end
