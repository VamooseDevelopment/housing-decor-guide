-- HDG.TooltipRecipes
-- ============================================================================
-- Central registry for every tooltip in HDG. Spec authors reference recipes
-- by name; the layout validator enforces that every widget either declares
-- `tooltip = { recipe = "Name" }` or explicit `tooltip = false`.
--
-- Architecture: docs/HDGR_TOOLTIP_PORT.md (Lattice consumption pattern).
-- Validated production exemplar: VamoosesDyeStudio/Core/VDS_TooltipRecipes.lua.
--
-- Recipe value shapes accepted by HDG.TooltipEngine:
--   table    -- passed directly as the TE def
--   function -- called per hover (function(self) -> def | nil)
--
-- HDG's TooltipEngine does NOT auto-wrap bare strings (VDS does); use the
-- table form { title = "..." } for the simple case. If string-shorthand is
-- desired later, add the wrap in TooltipEngine:Attach OR Components.lua.
--
-- TE def fields (from Core/HDGR_TooltipEngine.lua):
--   title, body, anchor, textFn, itemID, hyperlink, extraLines
--
-- Adding a recipe:
--   1. Add the entry below (alphabetical within its section)
--   2. Reference it via { recipe = "YourRecipeName" } in LayoutConfig spec
--   3. Layout:Validate (gate/addons/hdg/layout_validate.lua, run by deploy) catches name typos
--
-- TODO sections are placeholders; replace stubs as each call site migrates to recipe form.

HDG = HDG or {}

-- ============================================================================
-- Recipes
-- ============================================================================

HDG.TooltipRecipes = HDG.TooltipRecipes or {}

local R = HDG.TooltipRecipes
local function _text(key) return HDG.Locale:Get(key) end

-- ===== Window chrome ========================================================

R.Close = {
    title  = "locale:TIP_CLOSE",
    anchor = "ANCHOR_BOTTOM",
}

-- Shopping list Buy All button.
R.BuyAll = {
    title  = "locale:SHOP_BUY_ALL",
    body   = "locale:SHOP_BUY_ALL_HINT",
    anchor = "ANCHOR_RIGHT",
}

-- The Shopping List window.
local function _activeListName() return HDG.Selectors:Call("shopping.activeListName", HDG.Store:GetState(), {}) end
R.ShopCopyLink    = { title = "locale:SHOP_COPY_LINK",   body = "locale:SHOP_COPY_LINK_BODY",   anchor = "ANCHOR_TOP" }
R.ShopCraftQueue  = { title = "locale:SHOP_CRAFT_QUEUE", body = "locale:SHOP_CRAFT_QUEUE_BODY", anchor = "ANCHOR_TOP" }
R.ShopAuctionator = { title = "locale:SHOP_AUCTIONATOR", body = "locale:SHOP_AUCTIONATOR_BODY", anchor = "ANCHOR_TOP" }

function R.WishAddAll()
    local text = "WISHLIST_ADD_ALL_BODY"
    if not HDG.Selectors:Call("shopping.canAddWishes", HDG.Store:GetState(), {}) then
        text = next(HDG.Store:GetState().account.wishlist) and "WISHLIST_ADD_ALL_DONE" or "WISHLIST_ADD_ALL_NONE"
    end
    return { title = HDG.Locale:Get("WISHLIST_ADD_ALL_TO"):format(_activeListName()), body = HDG.Locale:Get(text):format(_activeListName()), anchor = "ANCHOR_TOP" }
end

-- The windows' settings cogs: each opens HDG's settings at its own section.
R.SettingsCogZone     = { title = "locale:TIP_COG_ZONE_TITLE",     body = "locale:TIP_COG_ZONE_BODY",     anchor = "ANCHOR_BOTTOM" }
R.SettingsCogShopping = { title = "locale:TIP_COG_SHOPPING_TITLE", body = "locale:TIP_COG_SHOPPING_BODY", anchor = "ANCHOR_BOTTOM" }
R.SettingsCogTracker  = { title = "locale:TIP_COG_TRACKER_TITLE",  body = "locale:TIP_COG_TRACKER_BODY",  anchor = "ANCHOR_BOTTOM" }
R.SettingsCogLumber   = { title = "locale:TIP_COG_LUMBER_TITLE",   body = "locale:TIP_COG_LUMBER_BODY",   anchor = "ANCHOR_BOTTOM" }
R.SettingsCogMain     = { title = "locale:TIP_COG_MAIN_TITLE",     body = "locale:TIP_COG_MAIN_BODY",     anchor = "ANCHOR_BOTTOM" }

-- Vendor sidebar title-bar cog: the Config tab at Vendors & Catalog.
R.VendorSidebarSettings = {
    title  = "locale:TIP_VSIDE_SETTINGS_TITLE",
    body   = "locale:TIP_VSIDE_SETTINGS_BODY",
    anchor = "ANCHOR_BOTTOM",
}

R.VendorSidebarWholeList = { title = "locale:SHOP_WHOLE_LIST", body = "locale:TIP_VSIDE_WHOLE_BODY", anchor = "ANCHOR_BOTTOM" }

-- Vendor sidebar title-bar X: hidden for this visit only.
R.VendorSidebarClose = {
    title  = "locale:TIP_VSIDE_CLOSE_TITLE",
    body   = "locale:TIP_VSIDE_CLOSE_BODY",
    anchor = "ANCHOR_BOTTOM",
}

R.ShopNeighborhood = {
    title  = "locale:SHOP_NBHD_TITLE",
    body   = "locale:SHOP_NBHD_HINT",
    anchor = "ANCHOR_RIGHT",
}



-- ===== Outreach (about pane) ================================================

R.Discord = {
    title  = "locale:TIP_DISCORD_TITLE",
    body   = "locale:TIP_DISCORD_BODY",
    anchor = "ANCHOR_RIGHT",
}

R.Coffee = {
    title  = "locale:TIP_COFFEE_TITLE",
    body   = "locale:TIP_COFFEE_BODY",
    anchor = "ANCHOR_RIGHT",
}

-- The tutorial video: Config's About row and the House tab's link box.
R.Tutorial = {
    title  = "locale:TIP_TUTORIAL_TITLE",
    body   = "locale:TIP_TUTORIAL_BODY",
    anchor = "ANCHOR_RIGHT",
}

R.WowheadLink          = { title = "locale:TIP_WOWHEAD_TITLE",         body = "locale:TIP_WOWHEAD_BODY" }
R.ProjectsNewRoom      = { title = "locale:TIP_PROJECTS_NEW_ROOM_TITLE",     body = "locale:TIP_PROJECTS_NEW_ROOM_BODY" }
R.ProjectsOpenArchitect = { title = "locale:TIP_PROJECTS_OPEN_ARCHITECT_TITLE", body = "locale:TIP_PROJECTS_OPEN_ARCHITECT_BODY" }
R.ProjectsLandingEquip = { title = "locale:TIP_PROJECTS_LANDING_EQUIP_TITLE", body = "locale:TIP_PROJECTS_LANDING_EQUIP_BODY" }
R.ProjectsUnassign     = { title = "locale:TIP_PROJECTS_UNASSIGN_TITLE",     body = "locale:TIP_PROJECTS_UNASSIGN_BODY" }
R.ProjectsHelp         = { title = "locale:TIP_PROJECTS_HELP_TITLE",         body = "locale:TIP_PROJECTS_HELP_BODY" }
R.ProjectsAutoAssign   = { title = "locale:TIP_PROJECTS_AUTO_ASSIGN_TITLE",   body = "locale:TIP_PROJECTS_AUTO_ASSIGN_BODY" }
R.ProjectsForkDesign   = { title = "locale:TIP_PROJECTS_FORK_TITLE",          body = "locale:TIP_PROJECTS_FORK_BODY" }
R.ProjectsQueueCraft   = { title = "locale:TIP_PROJECTS_QUEUE_CRAFT_TITLE",   body = "locale:TIP_PROJECTS_QUEUE_CRAFT_BODY" }
R.ProjectsAddShopping  = { title = "locale:TIP_PROJECTS_ADD_SHOPPING_TITLE",  body = "locale:TIP_PROJECTS_ADD_SHOPPING_BODY" }
R.ProjectsNewSet       = { title = "locale:TIP_PROJECTS_NEW_SET_TITLE",      body = "locale:TIP_PROJECTS_NEW_SET_BODY" }
R.ProjectsRoomMore     = { title = "locale:TIP_PROJECTS_ROOM_MORE_TITLE",    body = "locale:TIP_PROJECTS_ROOM_MORE_BODY" }
R.ProjectsSetMore      = { title = "locale:TIP_PROJECTS_SET_MORE_TITLE",     body = "locale:TIP_PROJECTS_SET_MORE_BODY" }
R.ProjectsNewRoomHere  = { title = "locale:TIP_PROJECTS_NEW_ROOM_HERE_TITLE",  body = "locale:TIP_PROJECTS_NEW_ROOM_HERE_BODY" }
R.ProjectsPickerSource = { title = "locale:TIP_PROJECTS_PICKER_SOURCE_TITLE", body = "locale:TIP_PROJECTS_PICKER_SOURCE_BODY" }
R.ProjectsSaveAsSet    = { title = "locale:TIP_PROJECTS_SAVE_AS_SET_TITLE",  body = "locale:TIP_PROJECTS_SAVE_AS_SET_BODY" }
R.ProjectsEquipSet     = { title = "locale:TIP_PROJECTS_EQUIP_SET_TITLE",    body = "locale:TIP_PROJECTS_EQUIP_SET_BODY" }
R.ProjectsImportSet    = { title = "locale:TIP_PROJECTS_IMPORT_SET_TITLE",   body = "locale:TIP_PROJECTS_IMPORT_SET_BODY" }
R.ProjectsDetachCrate  = { title = "locale:TIP_PROJECTS_DETACH_CRATE_TITLE", body = "locale:TIP_PROJECTS_DETACH_CRATE_BODY" }
R.ProjectsCaptureAll   = { title = "locale:TIP_PROJECTS_CAPTURE_ALL_TITLE",  body = "locale:TIP_PROJECTS_CAPTURE_ALL_BODY" }
R.LumberToggle         = { title = "locale:TIP_LUMBER_TOGGLE_TITLE",         body = "locale:TIP_LUMBER_TOGGLE_BODY" }
R.ShoppingToggle       = { title = "locale:TIP_SHOPPING_TOGGLE_TITLE",       body = "locale:TIP_SHOPPING_TOGGLE_BODY" }

-- Essence of Lumber chrome badge: state-aware. Owned -> account-wide total plus
-- a per-character breakdown (class-coloured, bank-stranded count called out,
-- alts flagged as last-login). None -> an educational blurb so the greyed glyph
-- is self-explaining. Computed at hover from the chrome.essenceBadge selector.
R.EssenceBadge = function()
    local sel = HDG.Selectors:Call("chrome.essenceBadge", HDG.Store:GetState(), {})
    local dim = HDG.Theme:ColorCode("ondark.dim")
    if not sel.owned then
        return { title = "Essence of Lumber", anchor = "ANCHOR_LEFT", extraLines = {
            { text = "None across your characters." },
            { text = dim .. "From the weekly neighborhood quest, or ~1% while harvesting lumber.|r" },
        } }
    end
    local extraLines = { { text = ("%d total across your characters"):format(sel.total) } }
    for _, e in ipairs(sel.perChar) do
        local name = HDG.Format.ClassName(e.name, e.classFile)
        if e.bank > 0     then name = name .. dim .. ("  (%d in bank)|r"):format(e.bank) end
        if not e.isCurrent then name = name .. dim .. "  - last login|r" end
        extraLines[#extraLines + 1] = { text = name, right = tostring(e.count) }
    end
    return { title = "Essence of Lumber", anchor = "ANCHOR_LEFT", extraLines = extraLines }
end
R.LumberAutoShow       = { title = "locale:TIP_LUMBER_AUTO_SHOW_TITLE",      body = "locale:TIP_LUMBER_AUTO_SHOW_BODY" }
R.ThemeDecorations     = { title = "locale:TIP_THEME_DECORATIONS_TITLE",     body = "locale:TIP_THEME_DECORATIONS_BODY" }
R.LumberGoal           = { title = "locale:TIP_LUMBER_GOAL_TITLE",           body = "locale:TIP_LUMBER_GOAL_BODY" }
-- The fit verdict in full. Blizzard's reasons are whole sentences, and joined on
-- the verdict's one line they ran off the panel with nothing to hover
-- (CombatWombatt23, Discord 2026-10-31). One reason per line; no tooltip while
-- the blueprint fits or its contents haven't arrived.
function R.BlueprintVerdict()
    local b = HDG.Selectors:Call("blueprints.budgetFit", HDG.Store:GetState(), {})
    if #b.blockingReasons == 0 then return nil end
    return { title = "locale:TIP_BP_VERDICT_TITLE", extraLines = b.blockingReasons, anchor = "ANCHOR_TOP" }
end
R.BlueprintMeterRoom        = { title = "locale:TIP_BP_METER_ROOM",         anchor = "ANCHOR_TOP" }
R.BlueprintMeterInterior    = { title = "locale:TIP_BP_METER_INTERIOR",     anchor = "ANCHOR_TOP" }
R.BlueprintMeterExterior    = { title = "locale:TIP_BP_METER_EXTERIOR",     anchor = "ANCHOR_TOP" }
R.BlueprintMeterInteriorPet = { title = "locale:TIP_BP_METER_INTERIOR_PET", anchor = "ANCHOR_TOP" }
R.BlueprintMeterExteriorPet = { title = "locale:TIP_BP_METER_EXTERIOR_PET", anchor = "ANCHOR_TOP" }
R.VendorJump           = { title = "locale:TIP_VENDOR_JUMP_TITLE",           body = "locale:TIP_VENDOR_JUMP_BODY",    anchor = "ANCHOR_RIGHT" }
-- A Shopping List item's "Needs achievement" line.
R.ShopNeedsAchievement = { title = "locale:TIP_SHOP_NEEDS_ACH_TITLE", body = "locale:TIP_SHOP_NEEDS_ACH_BODY", anchor = "ANCHOR_RIGHT" }
-- The Zone Scanner's vendor name: the same jump, with the vendor's curated note under it
-- ("Classic Timewalking only", owner 2026-12-02). The row stamps the note on the link as
-- `_note` each paint.
function R.VendorJumpNote(self)
    if not self._note then return R.VendorJump end   -- exception(nullable): a curated note, on some vendors only
    return { title = R.VendorJump.title, body = R.VendorJump.body, anchor = R.VendorJump.anchor,
             extraLines = { self._note } }
end
R.ZoneMapOpen          = { title = "locale:TIP_ZONE_MAP_TITLE",              body = "locale:TIP_ZONE_MAP_BODY" }
R.ZoneOpenMain         = { title = "locale:TIP_ZONE_OPEN_MAIN_TITLE",        body = "locale:TIP_ZONE_OPEN_MAIN_BODY" }
R.ZoneTrackShopping    = { title = "locale:TIP_ZONE_TRACK_SHOPPING_TITLE",   body = "locale:TIP_ZONE_TRACK_SHOPPING_BODY", anchor = "ANCHOR_TOP" }
R.QtyPickerAutoClose   = { title = "locale:TIP_QTYPICKER_AUTO_CLOSE_TITLE",  body = "locale:TIP_QTYPICKER_AUTO_CLOSE_BODY", anchor = "ANCHOR_TOP" }
R.QtyPickerClose       = { title = "locale:TIP_QTYPICKER_CLOSE_TITLE",       body = "locale:TIP_QTYPICKER_CLOSE_BODY",      anchor = "ANCHOR_TOP" }
R.QtyPickerCloseCatalog = { title = "locale:TIP_QTYPICKER_CLOSE_TITLE", anchor = "ANCHOR_TOP" }   -- the house editor's catalog: the X only closes

-- Layouts tab actions (effect-focused -- what each does, not just the label).
R.LayoutLoad      = { title = "locale:TIP_LAYOUT_LOAD_TITLE",      body = "locale:TIP_LAYOUT_LOAD_BODY",      anchor = "ANCHOR_TOP" }
R.LayoutShare     = { title = "locale:TIP_LAYOUT_SHARE_TITLE",     body = "locale:TIP_LAYOUT_SHARE_BODY",     anchor = "ANCHOR_TOP" }
R.LayoutImport    = { title = "locale:TIP_LAYOUT_IMPORT_TITLE",    body = "locale:TIP_LAYOUT_IMPORT_BODY",    anchor = "ANCHOR_BOTTOM" }
R.LayoutDuplicate = { title = "locale:TIP_LAYOUT_DUPLICATE_TITLE", body = "locale:TIP_LAYOUT_DUPLICATE_BODY", anchor = "ANCHOR_TOP" }

-- Blueprints tab (12.1) -- effect-focused.
R.BlueprintInspect     = { title = "locale:TIP_BP_INSPECT_TITLE",     body = "locale:TIP_BP_INSPECT_BODY",     anchor = "ANCHOR_TOP" }
R.BlueprintTargetHouse = { title = "locale:TIP_BP_TARGET_TITLE",      body = "locale:TIP_BP_TARGET_BODY",      anchor = "ANCHOR_BOTTOM" }
R.BlueprintCopyCode    = { title = "locale:TIP_BP_COPY_TITLE",        body = "locale:TIP_BP_COPY_BODY",        anchor = "ANCHOR_TOP" }
R.BlueprintRename      = { title = "locale:TIP_BP_RENAME_TITLE",      body = "locale:TIP_BP_RENAME_BODY",      anchor = "ANCHOR_TOP" }
R.BlueprintMissingOnly = { title = "locale:TIP_BP_MISSING_TITLE",     body = "locale:TIP_BP_MISSING_BODY",     anchor = "ANCHOR_TOP" }
R.BlueprintRoute       = { title = "locale:TIP_BP_ROUTE_TITLE",       body = "locale:TIP_BP_ROUTE_BODY",       anchor = "ANCHOR_TOP" }
R.BlueprintImportSet   = { title = "locale:TIP_BP_SET_TITLE",         body = "locale:TIP_BP_SET_BODY",         anchor = "ANCHOR_TOP" }
R.BlueprintArchitect   = { title = "locale:TIP_BP_ARCHITECT_TITLE",   body = "locale:TIP_BP_ARCHITECT_BODY",   anchor = "ANCHOR_TOP" }
R.BlueprintSave        = { title = "locale:TIP_BP_SAVE_TITLE",        body = "locale:TIP_BP_SAVE_BODY",        anchor = "ANCHOR_TOP" }
R.BlueprintLibrary     = { title = "locale:TIP_BP_LIBRARY_TITLE",     body = "locale:TIP_BP_LIBRARY_BODY",     anchor = "ANCHOR_TOP" }
R.BlueprintLibraryBack    = { title = "locale:TIP_BP_LIBRARY_BACK_TITLE",    body = "locale:TIP_BP_LIBRARY_BACK_BODY",    anchor = "ANCHOR_TOP" }
R.BlueprintLibraryInspect = { title = "locale:TIP_BP_LIBRARY_INSPECT_TITLE", body = "locale:TIP_BP_LIBRARY_INSPECT_BODY", anchor = "ANCHOR_TOP" }
R.BlueprintCompareAll = { title = "locale:TIP_BP_COMPARE_ALL_TITLE", body = "locale:TIP_BP_COMPARE_ALL_BODY", anchor = "ANCHOR_TOP" }
R.BlueprintCompare = { title = "locale:TIP_BP_COMPARE_TITLE", body = "locale:TIP_BP_COMPARE_BODY", anchor = "ANCHOR_TOP" }
R.BlueprintLibraryHideBackups = { title = "locale:TIP_BP_LIBRARY_HIDE_TITLE", body = "locale:TIP_BP_LIBRARY_HIDE_BODY", anchor = "ANCHOR_TOP" }
R.BlueprintLink        = { title = "locale:TIP_BP_LINK_TITLE",        body = "locale:TIP_BP_LINK_BODY",        anchor = "ANCHOR_TOP" }
R.BlueprintRefresh     = { title = "locale:TIP_BP_REFRESH_TITLE",     body = "locale:TIP_BP_REFRESH_BODY",     anchor = "ANCHOR_TOP" }
R.BlueprintImportHouse = { title = "locale:TIP_BP_IMPORT_HOUSE_TITLE", body = "locale:TIP_BP_IMPORT_HOUSE_BODY", anchor = "ANCHOR_TOP" }
R.BlueprintCopyReqs    = { title = "locale:TIP_BP_COPY_REQS_TITLE",   body = "locale:TIP_BP_COPY_REQS_BODY",   anchor = "ANCHOR_TOP" }

-- Cost-to-build badge. One line per currency, gold as just another line (owner
-- ruling 2026-08-04) -- housing decor is not a gold-only economy, and a single
-- gold figure would be a different, wrong answer on most builds.
--
-- Amount + icon left, name right. Several housing currencies share near-identical
-- 14px icons, and a 13-line tooltip of "800 <purple gem>" does not say which
-- currency to go earn (Boggle's build, 2026-09-05).
--
-- The unpriced count is stated rather than hidden. Some decor has no catalog
-- cost at all, and a total that quietly omits it looks authoritative while being
-- short -- worse than a total that admits what it could not price.
R.BlueprintCost = function()
    local cost = HDG.Selectors:Call("blueprints.acquisitionCost", HDG.Store:GetState(), {})
    local dim  = HDG.Theme:ColorCode("ondark.dim")
    local lines = {}
    for _, c in ipairs(cost.currencies) do
        local name = HDG.Format.CostName(c)
        lines[#lines + 1] = {
            text  = HDG.Format.FormatCost(c.total, c),
            right = name or ("#" .. tostring(c.currencyID)),  -- exception(nullable): untracked currency unknown to the client
        }
    end
    if cost.unpricedCount > 0 then
        lines[#lines + 1] = { text = " " }
        lines[#lines + 1] = { text = dim .. ("%d of %d missing items have no listed price|r")
            :format(cost.unpricedCount, cost.missingCount), r = 0.75, g = 0.75, b = 0.75 }
    end
    lines[#lines + 1] = { text = dim .. "What you still need, at missing quantities.|r",
                          r = 0.6, g = 0.6, b = 0.6 }
    return { title = "Cost to build", anchor = "ANCHOR_TOP", extraLines = lines }
end

-- Blueprint content row (stamp: row._tipEd, the row's ed envelope; nil on
-- group headers). Decor, room and fixture rows show the server's own tooltip
-- when it sent one -- why a house type is invalid, say -- and nothing otherwise.
--
-- DYE rows translate. HDG counts the whole build against every dye you hold;
-- Blizzard's import window counts only dyes in your bags, and only for decor
-- you already have. A player holding the two windows side by side sees 28/141
-- need 113 in one and 80/141 in the other, so the hover puts both readings in
-- the row's own have/total shape, the counts behind HDG's, and the reason they
-- part. When the game's shortfall can be met from your banks, it says how many
-- to move: that bag count is the only stash an import spends.
--
-- Colours are Blizzard's own tooltip colours (GlobalColor DB2, live
-- 12.1.0.69814), not the scheme's. HDG never re-skins GameTooltip, so its
-- background is always near-black, and the light schemes' dark greens and
-- teals would vanish on it. Everything unmarked stays tooltip white.
local TIP_HDG      = "|cFFFFD200"   -- NORMAL_FONT_COLOR: HDG's reading
local TIP_BLIZZARD = "|cFF82C5FF"   -- BATTLENET_FONT_COLOR: Blizzard's reading
local TIP_GOOD     = "|cFF19FF19"   -- GREEN_FONT_COLOR: covered, and the thing to do
local TIP_NEED     = "|cFFFF8040"   -- ORANGE_FONT_COLOR: still to get

local function _tint(code, text) return code .. text .. "|r" end

local function _dyePair(have, total, need)
    local L = HDG.Locale
    local tail = (need > 0)
        and _tint(TIP_NEED, L:Get("TIP_BP_DYE_NEED"):format(need))
        or  _tint(TIP_GOOD, L:Get("TIP_BP_DYE_COVERED"))
    return ("%d/%d, "):format(have, total) .. tail
end

-- The game's shortfall is met from your banks first: whatever of it the banks
-- hold is a move, not a purchase. Anything left over is inside HDG's own need.
local function _dyeMoveLine(ed)
    local move = math.min(ed.serverNeed, ed.held - ed.inBags)
    if move <= 0 then return nil end
    return _tint(TIP_GOOD, HDG.Locale:Get("TIP_BP_DYE_MOVE"):format(move))
end

local function _dyeLines(ed)
    local L = HDG.Locale
    local lines = {
        { text = L:Get("TIP_BP_DYE_BUILD_USES"), right = tostring(ed.total) },
        { text = L:Get("TIP_BP_DYE_YOU_HOLD"),   right = tostring(ed.held) },
        { text = "    " .. L:Get("TIP_BP_DYE_IN_BAGS"),  right = tostring(ed.inBags) },
        { text = "    " .. L:Get("TIP_BP_DYE_IN_BANKS"), right = tostring(ed.held - ed.inBags) },
        { text = " " },
        { text = _tint(TIP_HDG, L:Get("TIP_BP_DYE_HDG_SHOWS")),
          right = _dyePair(ed.have, ed.total, ed.need) },
        { text = _tint(TIP_BLIZZARD, L:Get("TIP_BP_DYE_BLIZZARD_SHOWS")),
          right = _dyePair(ed.total - ed.serverNeed, ed.total, ed.serverNeed) },
        { text = " " },
    }
    local move = _dyeMoveLine(ed)
    if move then
        lines[#lines + 1] = { text = move }
        lines[#lines + 1] = { text = " " }
    end
    lines[#lines + 1] = { text = L:Get("TIP_BP_DYE_WHY"):format(
        _tint(TIP_BLIZZARD, L:Get("TIP_BP_DYE_NAME_BLIZZARD")), _tint(TIP_HDG, L:Get("TIP_BP_DYE_NAME_HDG"))) }
    lines[#lines + 1] = { text = " " }
    lines[#lines + 1] = { text = L:Get("TIP_BP_DYE_PLACED") }
    return lines
end

R.BlueprintEntry = function(self)
    local ed = self._tipEd
    if not ed then return nil end                  -- exception(nullable): group header rows carry no tooltip
    if ed.ct == 4 then
        return { title = ed.name, body = ed.serverTip, extraLines = _dyeLines(ed) }
    end
    if not ed.serverTip then return nil end        -- exception(optional): the server sends a tooltip for few entries
    return { title = ed.name, body = ed.serverTip }
end

-- Recipes title: guild recipe scan.
R.RecipesScanGuild = { title = "locale:TIP_REC_SCAN_GUILD_TITLE", body = "locale:TIP_REC_SCAN_GUILD_BODY" }

-- ===== Styles ===============================================================
-- Save Snapshot explains its disabled state; severity chips define the
-- HDG-specific band vocabulary (UX review 2026-06-10 #4 + #5).
R.StylesSnapshot = { title = "locale:TIP_STY_SNAPSHOT_TITLE", body = "locale:TIP_STY_SNAPSHOT_BODY", anchor = "ANCHOR_BOTTOMRIGHT" }
R.StylesSeverity_all       = { title = "locale:TIP_STY_SEV_ALL_TITLE",       body = "locale:TIP_STY_SEV_ALL_BODY",       anchor = "ANCHOR_BOTTOMRIGHT" }
R.StylesSeverity_signature = { title = "locale:TIP_STY_SEV_SIGNATURE_TITLE", body = "locale:TIP_STY_SEV_SIGNATURE_BODY", anchor = "ANCHOR_BOTTOMRIGHT" }
R.StylesSeverity_accent    = { title = "locale:TIP_STY_SEV_ACCENT_TITLE",    body = "locale:TIP_STY_SEV_ACCENT_BODY",    anchor = "ANCHOR_BOTTOMRIGHT" }
R.StylesSeverity_versatile = { title = "locale:TIP_STY_SEV_VERSATILE_TITLE", body = "locale:TIP_STY_SEV_VERSATILE_BODY", anchor = "ANCHOR_BOTTOMRIGHT" }
R.StylesSeverity_clashing  = { title = "locale:TIP_STY_SEV_CLASHING_TITLE",  body = "locale:TIP_STY_SEV_CLASHING_BODY",  anchor = "ANCHOR_BOTTOMRIGHT" }

-- Browse list categories (spec HDGR_STYLE_CATEGORIES_SPEC_2026-09-04 s5.5).
R.StylesCategoryNew    = { title = "locale:TIP_STY_CAT_NEW_TITLE",    body = "locale:TIP_STY_CAT_NEW_BODY",    anchor = "ANCHOR_BOTTOM" }
R.StylesCategoryAdd    = { title = "locale:TIP_STY_CAT_ADD_TITLE",    body = "locale:TIP_STY_CAT_ADD_BODY",    anchor = "ANCHOR_BOTTOM" }
R.StylesCategoryFile   = { title = "locale:TIP_STY_CAT_FILE_TITLE",   body = "locale:TIP_STY_CAT_FILE_BODY",   anchor = "ANCHOR_BOTTOM" }
R.StylesCategoryDelete = { title = "locale:TIP_STY_CAT_DELETE_TITLE", body = "locale:TIP_STY_CAT_DELETE_BODY", anchor = "ANCHOR_BOTTOM" }

-- ===== Decor Quests, and its tracker =======================================
R.DqTodo            = { title = "locale:TIP_DQ_TODO_TITLE",            body = "locale:TIP_DQ_TODO_BODY",            anchor = "ANCHOR_BOTTOM" }
R.DqMapZones        = { title = "locale:TIP_DQ_MAP_ALL_TITLE",         body = "locale:TIP_DQ_MAP_ZONES_BODY",       anchor = "ANCHOR_TOP" }
R.DqMapZone         = { title = "locale:DQ_MAP_ALL_N_TIP",             anchor = "ANCHOR_TOP" }
R.DqMapAll          = { title = "locale:TIP_DQ_MAP_ALL_TITLE",         body = "locale:TIP_DQ_MAP_ALL_BODY",         anchor = "ANCHOR_TOP" }
R.RepCanBuy         = { title = "locale:TIP_REP_CAN_BUY_TITLE",        body = "locale:TIP_REP_CAN_BUY_BODY",        anchor = "ANCHOR_BOTTOM" }
R.RepNeedRep        = { title = "locale:TIP_REP_NEED_REP_TITLE",       body = "locale:TIP_REP_NEED_REP_BODY",       anchor = "ANCHOR_BOTTOM" }
R.RepMyFaction      = { title = "locale:TIP_REP_MY_FACTION_TITLE",     body = "locale:TIP_REP_MY_FACTION_BODY",     anchor = "ANCHOR_BOTTOM" }
R.RepMapAll         = { title = "locale:TIP_REP_MAP_ALL_TITLE",        body = "locale:TIP_REP_MAP_ALL_BODY",        anchor = "ANCHOR_TOP" }
R.DqTrackerExpand   = { title = "locale:TIP_DQ_TRK_EXPAND_TITLE",      body = "locale:TIP_DQ_TRK_EXPAND_BODY",      anchor = "ANCHOR_BOTTOM" }
R.DqTrackerClose    = { title = "locale:TIP_DQ_TRK_CLOSE_TITLE",       anchor = "ANCHOR_BOTTOM" }
R.DqTrackerOpen     = { title = "locale:TIP_DQ_TRK_OPEN_TITLE",        anchor = "ANCHOR_TOP" }
R.DqTrackerStop     = { title = "locale:TIP_DQ_TRK_STOP_TITLE",        anchor = "ANCHOR_TOP" }
R.DqTrackerDone     = { title = "locale:TIP_DQ_TRK_DONE_TITLE",        anchor = "ANCHOR_TOP" }
-- Shop by Vendor's Current zone tick: the zones it stands for, or that HDG knows none here.
R.AcqGoodsList      = { title = "locale:DECOR_VIEW_NAMES",    body = "locale:TIP_ACQ_GOODS_LIST_BODY",     anchor = "ANCHOR_BOTTOM" }
R.AcqGoodsPictures  = { title = "locale:DECOR_VIEW_PICTURES", body = "locale:TIP_ACQ_GOODS_PICTURES_BODY", anchor = "ANCHOR_BOTTOM" }
-- What the Current zone tick leaves: `selector` names the listed zones the player stands in,
-- `prefix` the words, which are the screen's own.
local function _currentZoneTip(selector, prefix)
    local state, names = HDG.Store:GetState(), {}
    local function say(key) return HDG.Locale:Get(prefix .. key) end
    for zone in pairs(HDG.Selectors:Call(selector, state, {})) do names[#names + 1] = zone end
    table.sort(names)
    local body
    if #names > 0 then body = say("BODY"):format(table.concat(names, ", "))
    elseif state.session.zone.zoneLevelName ~= "" then body = say("NONE"):format(state.session.zone.zoneLevelName)
    else body = say("NOWHERE") end   -- "" = the game names no zone here
    return { title = say("TITLE"), body = body, anchor = "ANCHOR_BOTTOM" }
end
function R.AcqCurrentZone() return _currentZoneTip("acq.currentZones", "TIP_ACQ_CURRENT_ZONE_") end
function R.RsCurrentZone()  return _currentZoneTip("recipeSources.currentZones", "TIP_RS_CURRENT_ZONE_") end
function R.DqCurrentZone()  return _currentZoneTip("decorQuests.currentZones", "TIP_DQ_CURRENT_ZONE_") end

-- ===== + Shopping list (Decor, Shop by Item, Shop by Vendor) =========================
-- One word on all three buttons: a player who met "+ Wish" in one tab and
-- "+ Cart" (its name then) in another took them for different lists. The vendor one says where
-- the item lands, because it keeps the vendor.
-- Each names the list, since a player can have several.
local function _cartTip(body)
    return function()
        return { title = "locale:TIP_CART_ADD_TITLE", body = body, anchor = "ANCHOR_TOP",
                 extraLines = { HDG.Locale:Get("SHOP_ADDS_TO"):format(_activeListName()) } }
    end
end
R.CartAdd       = _cartTip("locale:TIP_CART_ADD_BODY")
R.CartAddVendor = _cartTip("locale:TIP_CART_ADD_VENDOR_BODY")
R.WishlistAdd   = { title = "locale:WISHLIST_TITLE", body = "locale:WISHLIST_ADD_BODY", anchor = "ANCHOR_TOP" }

-- ===== Decor browser controls ===============================================
R.DecorDestroy      = { title = "locale:TIP_DECOR_DESTROY_TITLE",       body = "locale:TIP_DECOR_DESTROY_BODY",       anchor = "ANCHOR_TOP" }
R.DecorStoredFilter = { title = "locale:TIP_DECOR_STORED_FILTER_TITLE", body = "locale:TIP_DECOR_STORED_FILTER_BODY", anchor = "ANCHOR_BOTTOM" }
-- The filter strip (2026-11): what the search box reads, the list's two views, Clear all, Find similar.
R.DecorSearchHelp   = { title = "locale:TIP_DECOR_SEARCH_TITLE",        body = "locale:TIP_DECOR_SEARCH_BODY",        anchor = "ANCHOR_BOTTOMRIGHT" }   -- beside the list: under the box it hid the ticks and what was found
R.DecorNames        = { title = "locale:DECOR_VIEW_NAMES",              body = "locale:TIP_DECOR_NAMES_BODY",         anchor = "ANCHOR_BOTTOM" }
R.DecorPictures     = { title = "locale:DECOR_VIEW_PICTURES",           body = "locale:TIP_DECOR_PICTURES_BODY",      anchor = "ANCHOR_BOTTOM" }
R.DecorClear        = { title = "locale:COMMON_CLEAR_ALL",              body = "locale:TIP_DECOR_CLEAR_BODY",         anchor = "ANCHOR_BOTTOM" }
R.DecorFindSimilar  = { title = "locale:DECOR_FIND_SIMILAR",            body = "locale:TIP_DECOR_FIND_SIMILAR_BODY",  anchor = "ANCHOR_TOP" }
R.DecorFavorite     = { title = "locale:DECOR_FAVORITE_BTN",            body = "locale:TIP_DECOR_FAVORITE_BODY",      anchor = "ANCHOR_TOP" }
R.DecorOnlyFavorites = { title = "locale:DECOR_FV_FAVORITES",           body = "locale:TIP_DECOR_ONLY_FAVORITES_BODY", anchor = "ANCHOR_BOTTOM" }
R.DecorSelectAll    = { title = "locale:DECOR_SELECT_ALL",              body = "locale:TIP_DECOR_SELECT_ALL_BODY",    anchor = "ANCHOR_BOTTOM" }
R.DecorLink         = { title = "locale:COMMON_LINK_LONG",              body = "locale:TIP_DECOR_LINK_BODY",          anchor = "ANCHOR_TOP" }
R.DecorDestroyOne   = { title = "locale:DECOR_DESTROY_ONE",             body = "locale:TIP_DECOR_DESTROY_ONE_BODY",   anchor = "ANCHOR_TOP" }
R.DecorPicksQueue   = { title = "locale:DECOR_QUEUE_RECIPES",           body = "locale:TIP_DECOR_PICKS_QUEUE_BODY",   anchor = "ANCHOR_TOP" }
R.DecorMyTags       = { title = "locale:DECOR_MY_TAGS_BTN",             body = "locale:TIP_DECOR_MY_TAGS_BODY",       anchor = "ANCHOR_TOP" }

-- ===== Goblin and the Optimizer =============================================
-- The table's own head says what its columns are (UI/HDGR_Controller_GoblinRows.lua).
for name, key in pairs({ SourceAuto = "GOB_TIP_AUTO", SourceAuctionator = "GOB_TIP_AUCTIONATOR", SourceTSM = "GOB_TIP_TSM",
                         SourceDirect = "GOB_TIP_DIRECT", HaveLumber = "GOB_TIP_HAVE_LUMBER", Yours = "GOB_TIP_YOURS",
                         Export = "GOB_TIP_EXPORT" }) do
    R["Goblin" .. name] = { body = "locale:" .. key, anchor = "ANCHOR_BOTTOMRIGHT" }
end
function R.GoblinRefresh()
    local isOpen = HDG.Store:GetState().session.prices.isAHOpen
    return { body = isOpen and "locale:GOB_TIP_REFRESH" or "locale:GOB_TIP_REFRESH_SHUT", anchor = "ANCHOR_BOTTOMRIGHT" }
end
-- The Optimizer's settings. `gold`: what only a plan for gold goes by says so while it is greyed.
local OPTIMIZER_TIPS = {
    goal_gold = "OPT_TIP_GOLD", goal_new = "OPT_TIP_NEW", known_char = "OPT_TIP_CHAR", known_account = "OPT_TIP_ACCOUNT",
    gold = { cost_count = "OPT_TIP_COUNT", cost_ignore = "OPT_TIP_IGNORE", copies_off = "OPT_TIP_ANY", copies_cap = "OPT_TIP_CAP",
             copies_smooth = "OPT_TIP_SMOOTH", few = "OPT_TIP_FEW", save = "OPT_TIP_SAVE" },
}
for id, key in pairs(OPTIMIZER_TIPS) do
    if id ~= "gold" then R["Optimizer_" .. id] = { body = "locale:" .. key, anchor = "ANCHOR_BOTTOMRIGHT" } end
end
for id, key in pairs(OPTIMIZER_TIPS.gold) do
    R["Optimizer_" .. id] = function()
        local isGold = HDG.Selectors:Call("optimizer.isGold", HDG.Store:GetState(), {})
        return { title = not isGold and "locale:OPT_GOLD_ONLY" or nil, body = "locale:" .. (isGold and key or "OPT_TIP_GOLD_ONLY"), anchor = "ANCHOR_BOTTOMRIGHT" }
    end
end
R.OptimizerAddAll     = { body = "locale:OPT_TIP_ADD_ALL", anchor = "ANCHOR_BOTTOMRIGHT" }
R.OptimizerSend       = { body = "locale:OPT_TIP_SEND", anchor = "ANCHOR_BOTTOMRIGHT" }
R.AltsShown           = { body = "locale:ALTS_TIP_SHOWN", anchor = "ANCHOR_BOTTOM" }
R.AltsHidden          = { body = "locale:ALTS_TIP_HIDDEN", anchor = "ANCHOR_BOTTOM" }
R.AltsHide            = { body = "locale:ALTS_TIP_HIDE", anchor = "ANCHOR_BOTTOMRIGHT" }
R.AltsDelete          = { body = "locale:ALTS_TIP_DELETE", anchor = "ANCHOR_BOTTOMRIGHT" }
R.AltsLearn           = { body = "locale:ALTS_TIP_LEARN", anchor = "ANCHOR_BOTTOMRIGHT" }
R.WarehouseSearch     = { body = "locale:WARE_TIP_SEARCH_AH", anchor = "ANCHOR_BOTTOMRIGHT" }
R.OptimizerOpenRecipe = { body = "locale:OPT_TIP_OPEN_RECIPE", anchor = "ANCHOR_TOP" }

-- ===== Recipes: the materials ===============================================
R.RecCount          = { title = "locale:REC_HOW_MANY", anchor = "ANCHOR_TOP" }
R.RecByRecipe       = { title = "locale:REC_GROUP_BY_RECIPE", body = "locale:TIP_REC_BY_RECIPE_BODY", anchor = "ANCHOR_BOTTOMRIGHT" }
-- With every crafted part on hand the box has nothing to do, and says so.
function R.RecBrokenDown()
    local canBreak = HDG.Selectors:Call("recipes.hasPartsShort", HDG.Store:GetState(), {})
    return { title = "locale:REC_BREAK_DOWN", body = canBreak and "locale:TIP_REC_BREAK_DOWN_BODY" or "locale:TIP_REC_BREAK_DOWN_NONE",
             anchor = "ANCHOR_BOTTOMRIGHT" }
end
R.RecipesAddAllToAH = { title = "locale:TIP_REC_ADD_ALL_TITLE",  body = "locale:TIP_REC_ADD_ALL_BODY",  anchor = "ANCHOR_BOTTOMRIGHT" }

-- ===== Recipe Sources =========================================================
R.RsMapAll         = { title = "locale:TIP_RS_MAP_ALL_TITLE",   body = "locale:TIP_RS_MAP_ALL_BODY",   anchor = "ANCHOR_BOTTOM" }
R.RsOpenInRecipes  = { title = "locale:TIP_RS_OPEN_RECIPES_TITLE", body = "locale:TIP_RS_OPEN_RECIPES_BODY", anchor = "ANCHOR_LEFT" }

-- ===== Config: collection cache reset (NOT WarnResetConfig -- that copy is
-- about display options; this button forces a rescan, not a wipe) ============
R.ConfigCollectionReset = { title = "locale:TIP_CONFIG_COLL_RESET_TITLE", body = "locale:TIP_CONFIG_COLL_RESET_BODY", anchor = "ANCHOR_BOTTOM" }

-- ===== Config tab: one per setting ==========================================
-- The setting's own label for the title, its explanation for the body (the texts
-- the Options pages carried before the settings moved, owner 2026-12-22).
R.CfgScale                 = { title = "locale:CFG_SCALE_LABEL",             body = "locale:CFG_TIP_SCALE", anchor = "ANCHOR_RIGHT" }
R.CfgFont                  = { title = "locale:CFG_FONT_LABEL",              body = "locale:CFG_TIP_FONT", anchor = "ANCHOR_RIGHT" }
R.CfgLocale                = { title = "locale:CFG_LOCALE_LABEL",            body = "locale:CFG_TIP_LOCALE", anchor = "ANCHOR_RIGHT" }
R.CfgShowMinimap           = { title = "locale:CFG_OPT_SHOW_MINIMAP",        body = "locale:CFG_TIP_SHOW_MINIMAP", anchor = "ANCHOR_RIGHT" }
R.CfgMinimapReset          = { title = "locale:CFG_MINIMAP_RESET_BTN",       body = "locale:CFG_TIP_MINIMAP_RESET", anchor = "ANCHOR_RIGHT" }
R.CfgCompartment           = { title = "locale:CFG_OPT_COMPARTMENT",         body = "locale:CFG_TIP_COMPARTMENT", anchor = "ANCHOR_RIGHT" }
R.CfgProfessionButtons     = { title = "locale:CFG_OPT_PROFESSION_BUTTONS",  body = "locale:CFG_TIP_PROFESSION_BUTTONS", anchor = "ANCHOR_RIGHT" }
R.CfgHideInCombat          = { title = "locale:CFG_OPT_HIDE_IN_COMBAT",      body = "locale:CFG_TIP_HIDE_IN_COMBAT", anchor = "ANCHOR_RIGHT" }
R.CfgWaypoint              = { title = "locale:CFG_WAYPOINT_LABEL",          body = "locale:CFG_TIP_WAYPOINT", anchor = "ANCHOR_RIGHT" }
R.CfgHidePvp               = { title = "locale:CFG_OPT_HIDE_PVP",            body = "locale:CFG_TIP_HIDE_PVP", anchor = "ANCHOR_RIGHT" }
R.CfgTrackerStyle          = { title = "locale:CFG_GRP_QUEST_TRACKER",       body = "locale:CFG_TIP_TRACKER_STYLE", anchor = "ANCHOR_RIGHT" }
R.CfgZoneEnabled           = { title = "locale:CFG_OPT_ZONE_ENABLED",        body = "locale:CFG_TIP_ZONE_ENABLED", anchor = "ANCHOR_RIGHT" }
R.CfgZonePopup             = { title = "locale:CFG_OPT_ZONE_POPUP",          body = "locale:CFG_TIP_ZONE_POPUP", anchor = "ANCHOR_RIGHT" }
R.CfgZonePopupShopping     = { title = "locale:CFG_OPT_ZONE_POPUP_SHOPPING", body = "locale:CFG_TIP_ZONE_POPUP_SHOPPING", anchor = "ANCHOR_RIGHT" }
R.CfgZoneChat              = { title = "locale:CFG_OPT_ZONE_CHAT",           body = "locale:CFG_TIP_ZONE_CHAT", anchor = "ANCHOR_RIGHT" }
R.CfgZoneSound             = { title = "locale:CFG_OPT_ZONE_SOUND",          body = "locale:CFG_TIP_ZONE_SOUND", anchor = "ANCHOR_RIGHT" }
R.CfgCatalogTooltip        = { title = "locale:CFG_OPT_CATALOG_TOOLTIP",     body = "locale:CFG_TIP_CATALOG_TOOLTIP", anchor = "ANCHOR_RIGHT" }
R.CfgDecorTag              = { title = "locale:CFG_OPT_DECOR_TAG",           body = "locale:CFG_TIP_DECOR_TAG", anchor = "ANCHOR_RIGHT" }
R.CfgMaterialItemData      = { title = "locale:CFG_OPT_MATERIAL_ITEM_DATA",  body = "locale:CFG_TIP_MATERIAL_ITEM_DATA", anchor = "ANCHOR_RIGHT" }
R.CfgBagBadge              = { title = "locale:CFG_OPT_BAG_BADGE",           body = "locale:CFG_TIP_BAG_BADGE", anchor = "ANCHOR_RIGHT" }
R.CfgMerchantOverlay       = { title = "locale:CFG_OPT_MERCHANT_OVERLAY",    body = "locale:CFG_TIP_MERCHANT_OVERLAY", anchor = "ANCHOR_RIGHT" }
R.CfgMerchantQtyPicker     = { title = "locale:CFG_MERCHANT_QTY_PICKER",     body = "locale:CFG_TIP_MERCHANT_QTY_PICKER", anchor = "ANCHOR_RIGHT" }
R.CfgMerchantVendorSidebar = { title = "locale:CFG_MERCHANT_VENDOR_SIDEBAR", body = "locale:CFG_TIP_MERCHANT_VENDOR_SIDEBAR", anchor = "ANCHOR_RIGHT" }
R.CfgCatalogOverlay        = { title = "locale:CFG_OPT_CATALOG_OVERLAY",     body = "locale:CFG_TIP_CATALOG_OVERLAY", anchor = "ANCHOR_RIGHT" }
R.CfgAutoDepositLumber     = { title = "locale:CFG_OPT_AUTO_DEPOSIT_LUMBER", body = "locale:CFG_TIP_AUTO_DEPOSIT_LUMBER", anchor = "ANCHOR_RIGHT" }
R.CfgDebug                 = { title = "locale:CFG_OPT_DEBUG",               body = "locale:CFG_TIP_DEBUG", anchor = "ANCHOR_RIGHT" }
R.CfgMockTsm               = { title = "locale:CFG_OPT_MOCK_TSM",            body = "locale:CFG_TIP_MOCK_TSM", anchor = "ANCHOR_RIGHT" }
R.CfgResetAll              = { title = "locale:CFG_RESET_ALL_BTN",           body = "locale:CFG_TIP_RESET_ALL", anchor = "ANCHOR_RIGHT" }

-- ===== Styles curator controls ==============================================
R.CuratorMove = { title = "locale:TIP_CUR_MOVE_TITLE", body = "locale:TIP_CUR_MOVE_BODY", anchor = "ANCHOR_BOTTOM" }
R.CuratorTag  = { title = "locale:STY_CURATOR_TAG", body = "locale:TIP_CURATOR_TAG_BODY", anchor = "ANCHOR_BOTTOM" }
R.CuratorUndo = { title = "locale:TIP_CUR_UNDO_TITLE", body = "locale:TIP_CUR_UNDO_BODY", anchor = "ANCHOR_BOTTOM" }



-- ===== House-editor companion: mode tabs ===================================
R.CompanionCatalog     = { title = "locale:TIP_COMPANION_CATALOG_TITLE",     body = "locale:TIP_COMPANION_CATALOG_BODY",     anchor = "ANCHOR_BOTTOM" }
R.CompanionStyles      = { title = "locale:TIP_COMPANION_STYLES_TITLE",      body = "locale:TIP_COMPANION_STYLES_BODY",      anchor = "ANCHOR_BOTTOM" }
R.CompanionRooms       = { title = "locale:TIP_COMPANION_ROOMS_TITLE",       body = "locale:TIP_COMPANION_ROOMS_BODY",       anchor = "ANCHOR_BOTTOM" }
R.CompanionSnapshots   = { title = "locale:TIP_COMPANION_SNAPSHOTS_TITLE",   body = "locale:TIP_COMPANION_SNAPSHOTS_BODY",   anchor = "ANCHOR_BOTTOM" }
R.CompanionThemes      = { title = "locale:TIP_COMPANION_THEMES_TITLE",      body = "locale:TIP_COMPANION_THEMES_BODY",      anchor = "ANCHOR_BOTTOM" }
R.CompanionCollections = { title = "locale:TIP_COMPANION_COLLECTIONS_TITLE", body = "locale:TIP_COMPANION_COLLECTIONS_BODY", anchor = "ANCHOR_BOTTOM" }
R.CompanionRecent      = { title = "locale:TIP_COMPANION_RECENT_TITLE",      body = "locale:TIP_COMPANION_RECENT_BODY",      anchor = "ANCHOR_BOTTOM" }
R.CompanionOwnedOnly   = { title = "locale:TIP_COMPANION_OWNED_ONLY_TITLE",  body = "locale:TIP_COMPANION_OWNED_ONLY_BODY",  anchor = "ANCHOR_BOTTOM" }
R.CompanionTileSmaller = { title = "locale:TIP_COMPANION_TILE_SMALLER", anchor = "ANCHOR_BOTTOM" }
R.CompanionTileBigger  = { title = "locale:TIP_COMPANION_TILE_BIGGER",  anchor = "ANCHOR_BOTTOM" }
R.CompanionColsFewer   = { title = "locale:TIP_COMPANION_COLS_FEWER",   anchor = "ANCHOR_BOTTOM" }
R.CompanionColsMore    = { title = "locale:TIP_COMPANION_COLS_MORE",    anchor = "ANCHOR_BOTTOM" }
R.CompanionPicker      = { title = "locale:TIP_COMPANION_PICKER_TITLE", body = "locale:TIP_COMPANION_PICKER_BODY", anchor = "ANCHOR_BOTTOM" }
R.CompanionListPrev    = { title = "locale:TIP_COMPANION_LIST_PREV",    anchor = "ANCHOR_BOTTOM" }
R.CompanionListNext    = { title = "locale:TIP_COMPANION_LIST_NEXT",    anchor = "ANCHOR_BOTTOM" }




R.WarnHardReset = {
    title  = "locale:TIP_WARN_HARD_RESET_TITLE",
    body   = "locale:TIP_WARN_HARD_RESET_BODY",
    anchor = "ANCHOR_BOTTOM",
}

R.WarnClearPins = {
    title  = "locale:TIP_WARN_CLEAR_PINS_TITLE",
    body   = "locale:TIP_WARN_CLEAR_PINS_BODY",
    anchor = "ANCHOR_BOTTOM",
}

-- ============================================================================
-- Composed recipe SCAFFOLDS (function-form, read per-row state stamps)
-- ============================================================================
-- Each recipe gates on expected stamp fields and returns nil if not stamped (pooled-row safety).
-- TODOs are placeholders; replace as each tab is migrated.


-- R2: Decor row -- decor picker, house editor grid.
-- Custom (non-item) tooltip; source + expansion read live at hover from HousingCatalogObserver.
-- stamp: row._itemID, _name, _collected, _storedCount
-- Mouse-action hints shown on every decor row tooltip (same wording as the
-- decor header clickHints; resolved live so a locale switch repaints them).
local DECOR_ROW_HINTS = {
    leftText      = "locale:DECOR_HINT_LEFT",
    rightText     = "locale:DECOR_HINT_RIGHT",
    shiftText     = "locale:DECOR_HINT_SHIFT",
    ctrlText      = "locale:DECOR_HINT_CTRL",
    ctrlShiftText = "locale:DECOR_HINT_CTRL_SHIFT",
}

-- [icon] quality-colored name for a custom (non-item) tooltip title. Quality
-- color + icon come from C_Item; both are nil for an uncached item. Shared by
-- the Decor and Recipe row recipes (identical construction).
local function _buildIconQualityTitle(itemID, name)
    name = name or HDG.ItemNameResolver:ResolveName(itemID)
    local CI = _G.C_Item
    local q  = CI and CI.GetItemQualityByID and CI.GetItemQualityByID(itemID)  -- exception(boundary): nil for uncached
    if q then
        local _, _, _, hex = CI.GetItemQualityColor(q)
        if hex then name = "|c" .. hex .. name .. "|r" end
    end
    local icon = CI and CI.GetItemIconByID and CI.GetItemIconByID(itemID)  -- exception(boundary): nil for uncached
    return icon and (("|T%d:16:16|t "):format(icon) .. name) or name
end

-- Ownership breakdown ("Owned: N (Placed: P, Storage: S[, Redeemable: R])" /
-- "Not collected"), matching the Housing Companion editor tooltip. Counts are
-- aggregate across dye variants (the 12.0.5 catalog API doesn't split them).
local function _appendDecorOwnership(extras, row)
    local storage = row.quantity or 0  -- exception(boundary): catalog struct field sparse
    local placed  = row.numPlaced or 0  -- exception(boundary): catalog struct field sparse
    local redeem  = row.remainingRedeemable or 0  -- exception(boundary): catalog struct field sparse
    local owned   = storage + placed + redeem
    if owned > 0 then
        local parts = { ("Placed: %d"):format(placed), ("Storage: %d"):format(storage) }
        if redeem > 0 then parts[#parts + 1] = ("Redeemable: %d"):format(redeem) end
        extras[#extras + 1] = { text = ("Owned: %d (%s)"):format(owned, table.concat(parts, ", ")), r = 0.4, g = 0.9, b = 0.4 }
    else
        extras[#extras + 1] = { text = "Not collected", r = 0.85, g = 0.72, b = 0.35 }
    end
end

-- Source line(s). Decor is often sold by MORE than one vendor -- list every
-- vendor the way the House Editor / native-catalog tooltip does (ReganB
-- 2026-07-05: browser tooltip showed 1 of the Nightborne Lantern's 2 vendors).
-- Non-vendor sources keep a single line.
local function _appendDecorSource(extras, row)
    local kind = row.sourceType and HDG.Constants.SOURCE_KIND_BY_DONOR[row.sourceType]
    if not (kind and kind.label) then return end
    if kind.key == "VENDOR" and row.vendors and #row.vendors > 0 then
        for _, v in ipairs(row.vendors) do
            local line = kind.label .. ": " .. v.name
            if v.zone and v.zone ~= "" then line = line .. " (" .. v.zone .. ")" end
            extras[#extras + 1] = { text = line, r = 0.6, g = 0.78, b = 0.95 }
        end
    else
        local line = kind.label
        if row.sourceName and row.sourceName ~= "" then
            line = line .. ": " .. row.sourceName
            if row.sourceDetail and row.sourceDetail ~= "" then
                line = line .. " (" .. row.sourceDetail .. ")"
            end
        end
        extras[#extras + 1] = { text = line, r = 0.6, g = 0.78, b = 0.95 }
    end
end

-- Expansion line (skips "" / "?" placeholders).
local function _appendDecorExpansion(extras, row)
    if row.expansion and row.expansion ~= "" and row.expansion ~= "?" then
        extras[#extras + 1] = { text = "Expansion: " .. row.expansion, r = 0.6, g = 0.6, b = 0.6 }
    end
end

-- A plaque row: its words in full, where the row had to cut them short.
function R.DecorHowRow(self)
    local ed = self._ed
    if not ed or not self._nameFs:IsTruncated() then return nil end   -- exception(nullable): a pooled row between lists
    return { title = ed.plain, anchor = "ANCHOR_TOP" }
end
R.DecorHow_vendor      = { title = "locale:ACQ_VIEW_VENDORS",       body = "locale:TIP_DECOR_HOW_VENDOR_BODY", anchor = "ANCHOR_TOP" }
R.DecorHow_achievement = { title = "locale:TIP_SHOP_NEEDS_ACH_TITLE", body = "locale:TIP_SHOP_NEEDS_ACH_BODY",   anchor = "ANCHOR_TOP" }
function R.DecorWallPicture(self)
    return { title = self._ed.name, body = HDG.Locale:Get("TIP_DECOR_WALL_BODY"), anchor = "ANCHOR_TOP" }
end
-- A pet in the list: its family and how big it stands next to the player.
function R.PetRow(self)
    local pet = self._ed
    if not pet or pet.isBand then return nil end   -- exception(nullable): a heading has nothing to add
    local family = HDG.PetObserver:GetFamilies()[pet.petType]
    local size = pet.height and HDG.Locale:Get("PETS_TIP_HEIGHT"):format(pet.height, HDG.Constants.PET_CHARACTER_HEIGHT)
        or HDG.Locale:Get("PETS_TIP_UNMEASURED")   -- exception(nullable): a species nobody has measured
    return { title = pet.displayName, extraLines = { family, size } }
end
-- One move of the pet's bar: narrow ones show no words of their own.
function R.PetMove(self)
    local move = self._move
    return { title = move.label, anchor = "ANCHOR_TOP",
             body = HDG.Locale:Get("PETS_TIP_MOVE"):format(self.shareText, move.seconds) }
end
-- sharedWith counts the OTHER species on this voice: your bunny borrowed a crab's throat.
function R.PetSound()
    local voice = HDG.Selectors:Call("pets.voice", HDG.Store:GetState(), {})
    local shared = voice.sharedWith
    return { title = HDG.Locale:Get("PETS_TIP_SOUND"), anchor = "ANCHOR_TOP",
             body = shared == 1 and HDG.Locale:Get("PETS_TIP_SOUND_ONE")
                 or shared > 1 and HDG.Locale:Get("PETS_TIP_SOUND_SHARED"):format(shared) or nil }
end

function R.DecorStripPicture(self) return { title = self._ed.name, anchor = "ANCHOR_TOP" } end

function R.DecorRow(self)
    if not self._itemID then return nil end
    local extras = {}

    -- Ownership, source, and expansion -- all read live from the catalog row at
    -- hover (fresher than a filter-time stamp).
    local row = HDG.HousingCatalogObserver:GetRow(self._itemID)
    if row then
        _appendDecorOwnership(extras, row)
        local acquired = HDG.Format.AcquiredLine(row)   -- exception(nullable): undated decor
        if acquired then extras[#extras + 1] = { text = acquired, r = 1, g = 1, b = 1 } end
        _appendDecorSource(extras, row)
        _appendDecorExpansion(extras, row)
    end

    HDG.TooltipEngine.AppendClickHints(extras, DECOR_ROW_HINTS)
    return {
        title      = _buildIconQualityTitle(self._itemID, self._name),
        anchor     = "ANCHOR_RIGHT",
        extraLines = extras,
    }
end


-- Decor collection status of the item this recipe produces. Same green/amber as
-- the decor row tooltip; catalog miss (non-decor recipe / uncached) skips the line.
local function _appendRecipeDecorStatus(extras, itemID)
    local crow = HDG.HousingCatalogObserver:GetRow(itemID)
    if not crow then return end
    if crow.isOwned then
        extras[#extras + 1] = { text = "Decor: Collected",     r = 0.4,  g = 0.9,  b = 0.4  }
    else
        extras[#extras + 1] = { text = "Decor: Not collected", r = 0.85, g = 0.72, b = 0.35 }
    end
end

-- Recipe knowledge status, from recipes.knowledge. For alt-known recipes, NAME the alts:
-- knowledge.altChars lists them per recipe, by name -- the same list that decided the
-- recipe is in `alts`, so it always has at least one name.
local function _altNames(altChars)
    local names = {}
    for i, who in ipairs(altChars) do names[i] = who.name end
    return names
end

local function _appendRecipeKnowledge(extras, itemID)
    local state     = HDG.Store:GetState()  -- top-level only: hover-time read
    local knowledge = HDG.Selectors:Call("recipes.knowledge", state)
    if knowledge.mine[itemID] then
        extras[#extras + 1] = { text = "Recipe: Known", r = 0.45, g = 0.82, b = 0.45 }
    elseif knowledge.alts[itemID] then
        extras[#extras + 1] = {
            text = "Recipe: Known by " .. table.concat(_altNames(knowledge.altChars[itemID]), ", "),
            r = 0.85, g = 0.72, b = 0.35,
        }
    else
        extras[#extras + 1] = { text = "Recipe: Not learned", r = 0.78, g = 0.45, b = 0.45 }
    end
end

-- Queue multiplier note + seller stock context (Deadi, Discord 2026-06-13):
-- own-listings count from the AH-open ownedAuctions snapshot + bag count.
local function _appendRecipeStockContext(extras, itemID, counts, mult, isPlanned)
    if mult > 1 and not isPlanned then
        extras[#extras + 1] = { text = ("Queued: %dx -- materials below are for all %d"):format(mult, mult), r = 0.6, g = 0.78, b = 0.95 }
    end
    local mine = HDG.Store:GetState().account.prices.ownedAuctions[itemID]  -- top-level only: hover-time read
    if mine then
        extras[#extras + 1] = { text = ("Yours on AH: x%d"):format(mine.qty), r = 0.45, g = 0.82, b = 0.45 }
    end
    extras[#extras + 1] = {
        text = ("In bags: %d"):format(counts[itemID] or 0),  -- exception(nullable): sparse bag map; miss = 0
        r = 0.75, g = 0.75, b = 0.75,
    }
end

-- Materials (have / need x qty), colored by sufficiency. VisitReagents yields
-- the immediate reagents; bag counts come from the BagObserver fetch.
local function _recipeMaterials(recipe, counts, mult)
    local mats = {}
    HDG.StaticData.Recipes:VisitReagents(recipe, function(slot)
        if slot.itemID and slot.qty then
            mats[#mats + 1] = {
                itemID = slot.itemID, name = slot.name,
                have = counts[slot.itemID] or 0,
                need = slot.qty * mult,
            }
        end
    end)
    return mats
end
-- Recipes' queue: what the crafts before this one leave (recipes.plan's lines).
local function _queuedMaterials(itemID)
    for _, entry in ipairs(HDG.Selectors:Call("recipes.plan", HDG.Store:GetState())) do
        if entry.recipeID == itemID then return entry.lines end
    end
    return {}   -- exception(nullable): it left the queue under the mouse
end
-- A mat's own name is the seed's English one, and a scanned material the seed lacks has none.
local function _appendMaterials(extras, mats, heading)
    if #mats == 0 then return end
    extras[#extras + 1] = { text = heading or "Materials:", r = 0.75, g = 0.75, b = 0.75 }
    for _, m in ipairs(mats) do
        local ok = m.have >= m.need
        extras[#extras + 1] = {
            text = ("  %s  %d/%d"):format(HDG.Format.LocalItemName(m.itemID, m.name), m.have, m.need),
            r = ok and 0.45 or 0.85, g = ok and 0.82 or 0.45, b = 0.45,
        }
    end
end
local function _buildRecipeRowMaterials(extras, recipe, counts, mult, heading)
    _appendMaterials(extras, _recipeMaterials(recipe, counts, mult), heading)
end

-- Where the recipe itself comes from -- the profession book's own answer, via
-- C_TradeSkillUI.GetRecipeSourceText (see Core/HDGR_RecipeSourceParse.lua).
-- Every source it lists, not just the best one: a tooltip has the room, and a
-- recipe sold by two vendors in two zones is exactly the case where naming one
-- is worse than naming both.
--
-- SINGLE LINES, "Kind: where", matching the Decor:/Recipe:/In bags: lines around
-- them. The first cut used AddDoubleLine, which threw the value hard right and
-- left the name, zone and cost running together in one column -- the only lines
-- in the tooltip not shaped like their neighbours.
--
-- COST IS PASSED THROUGH UNTOUCHED, in parentheses. It carries money textures
-- and currency hyperlinks (|Hcurrency:3379|h|T...|t|h), which the tooltip
-- renders as coin and currency icons -- the reason this line is worth having.
--
-- `row._recipeID` is the produced ITEM's id, not a recipe spell id -- HDG's row
-- envelopes use that name for it ("recipeID == produced itemID"). Hence the
-- ForItem call: handing this straight to the spell-keyed getter returns nil for
-- every row, which is how this line silently showed nothing at all.
local function _appendRecipeSource(extras, itemID)
    if not itemID then return end   -- exception(nullable): header rows carry no recipe
    local recipes = HDG.Selectors:Call("recipes.db", HDG.Store:GetState())   -- seed + the player's capture
    local sources = HDG.ProfessionScanner:GetRecipeSourceForItem(itemID, recipes)
    if not sources then return end  -- exception(nullable): ~1 recipe in 20 has no acquisition text
    for _, src in ipairs(sources) do
        -- The game labels one source kind "Recipe", and this tooltip already
        -- has a "Recipe:" line meaning whether you KNOW it. Two lines opening
        -- the same word for different questions is the confusion; "Source"
        -- carries this one instead. (The detail card resolves the same
        -- collision the same way.)
        local label = (src.kind == "Recipe") and "Source" or src.kind
        local line  = label .. ": " .. (src.name or "")
        if src.zone and src.zone ~= "" then line = line .. ", " .. src.zone end
        if src.cost and src.cost ~= "" then line = line .. " (" .. src.cost .. ")" end
        -- A calm blue-grey: the three status lines above own green/amber/red,
        -- and this answers "where", not "how am I doing".
        extras[#extras + 1] = { text = line, r = 0.70, g = 0.78, b = 0.88 }
    end
end

-- R4: Recipe row -- Recipes tab, Mogul, Queue.
-- stamp: row._itemID, _recipeID, optional _qtyMult (queue rows), _clickHints, _isQueued (Recipes' queue),
-- _expansion (the decor tiles), _isPlanned (the Optimizer's rows: _qtyMult is how many its plan makes)
-- Materials computed at hover time from StaticData.Professions + BagObserver.
function R.RecipeRow(self)
    if not self._itemID then return nil end
    local extras = {}
    local counts = HDG.BagObserver:GetCounts() or {}
    local mult   = self._qtyMult or 1  -- queue rows stamp count; other rows leave nil (= 1)

    if self._expansion then extras[1] = { text = HDG.Expansion.GetColorHex(self._expansion) .. self._expansion .. "|r" } end   -- exception(optional): the decor tiles alone stamp it
    _appendRecipeDecorStatus(extras, self._itemID)
    _appendRecipeKnowledge(extras, self._itemID)
    _appendRecipeSource(extras, self._recipeID)
    _appendRecipeStockContext(extras, self._itemID, counts, mult, self._isPlanned)
    -- recipes.db, NOT StaticData.Recipes:Get -- the seed alone is what the panel
    -- stopped reading. The scan overlays 12.1's corrected reagents onto
    -- account.recipeCapture and `recipes.db` merges them, keyed by the same
    -- itemID :Get uses so this is a drop-in. The tooltip was the last consumer
    -- still on the raw file, which is why it quoted pre-12.1 quantities beside a
    -- Materials panel quoting the scanned ones. Memoized on account.recipeCapture,
    -- so a hover costs a memo hit, not a rebuild.
    local rdb    = HDG.Selectors:Call("recipes.db", HDG.Store:GetState())
    local recipe = self._recipeID and rdb[self._recipeID]
    if self._isQueued then _appendMaterials(extras, _queuedMaterials(self._itemID))
    elseif recipe then _buildRecipeRowMaterials(extras, recipe, counts, mult, self._isPlanned and _text("OPT_MATERIALS_FOR"):format(mult) or nil) end

    if self._yoursListed then   -- exception(optional): Goblin's rows alone stamp it
        extras[#extras + 1] = { text = _text("GOB_TIP_YOURS_LISTED"):format(self._yoursListed), r = 0.4, g = 0.9, b = 0.4 }
    end
    -- What its clicks do, for the lists that stamp _clickHints.
    HDG.TooltipEngine.AppendClickHints(extras, self._clickHints)
    return {
        title      = _buildIconQualityTitle(self._itemID, self._name),
        anchor     = "ANCHOR_RIGHT",
        extraLines = extras,
    }
end

-- A crafted item's recipe, for a tooltip that is otherwise the item's own: the
-- profession that makes it, whether you know the recipe, where it is learnt,
-- and its materials as have/need for `qty` crafts. Public because the shopping
-- list's item rows keep Blizzard's item body and add these beneath it (a
-- player asked which profession and what materials a listed item needs). Same
-- helpers and recipes.db read as R.RecipeRow, so the two never disagree.
function R.AppendCraftLines(extras, itemID, qty)
    local recipe = HDG.Selectors:Call("recipes.db", HDG.Store:GetState())[itemID]
    if recipe.profession then  -- exception(nullable): a recipe captured before the profession walk has none yet
        extras[#extras + 1] = { text = "Profession: " .. recipe.profession, r = 0.70, g = 0.78, b = 0.88 }
    end
    _appendRecipeKnowledge(extras, itemID)
    _appendRecipeSource(extras, itemID)
    if qty > 1 then
        extras[#extras + 1] = { text = ("Listed: x%d -- materials below are for all %d"):format(qty, qty), r = 0.6, g = 0.78, b = 0.95 }
    end
    _buildRecipeRowMaterials(extras, recipe, HDG.BagObserver:GetCounts(), qty)
end





-- R9: Material stock -- warehouse + recipes materials rows. One roster covering
-- every character holding the reagent, then the shared warband bank on a single
-- pinned line. Per-character bag/bank splits are deliberately NOT broken out: the
-- Warehouse row's own chips already show where the current character's stock sits,
-- and repeating that per alt buried the one number that matters.
--
-- Character counts come from the characters.reagentStock selector (persisted
-- snapshots, written by Modules/HDGR_ReagentStockObserver.lua). Warband comes from
-- the _tipWarband stamp, which the controllers derive from a live BagObserver
-- split -- a selector must not call a Blizzard API.
--
-- stamp: row._tipName, _tipItemID, _tipWarband, _tipNeed
local WARBAND_ICON = "|A:warbands-icon:14:14|a "

-- Roster rows for this item, unioned across quality-variant siblings: a recipe
-- names one tier and an alt may be holding another. Public because two row
-- tooltips need it (material stock and lumber stock) -- the union is kept HERE
-- rather than inside characters.reagentStock because the variant lookup reads
-- account.reagentVariants, which a selector could not touch without declaring it.
-- Returns rows sorted current-char-first then count-desc, plus their total.
-- `stock` is characters.reagentStock, for a selector that has read it.
function R.CharacterRoster(itemID, stock)
    if not itemID then return {}, 0 end
    local map = stock or HDG.Selectors:Call("characters.reagentStock", HDG.Store:GetState(), {})   -- exception(optional): a hover reads its own
    -- Merged per character (the quality tiers of one reagent add up), keyed by
    -- charKey: keyed by name, an Alice on another realm folded into yours, and the
    -- Lumber hover, which lists alts only, lost her (test audit B1, 2026-10-31).
    local byChar, order, total = {}, {}, 0
    local function absorb(id)
        local entry = map[id]   -- exception(nullable): most items are held by nobody
        if not entry then return end
        total = total + entry.total
        for _, row in ipairs(entry.perChar) do
            local seen = byChar[row.charKey]
            if seen then
                seen.count = seen.count + row.count
            else
                byChar[row.charKey] = { name = row.name, classFile = row.classFile,
                                        count = row.count, isCurrent = row.isCurrent }
                order[#order + 1] = byChar[row.charKey]
            end
        end
    end
    absorb(itemID)
    for _, sib in ipairs(HDG.StaticData.Professions:GetQualityVariants(itemID) or {}) do  -- exception(nullable): most reagents are not tiered
        absorb(sib)
    end
    table.sort(order, function(a, b)
        if a.isCurrent ~= b.isCurrent then return a.isCurrent end
        if a.count ~= b.count then return a.count > b.count end
        return a.name < b.name
    end)
    return order, total
end

-- One character line: class-coloured name, "(you)" on the logged-in character.
local function _rosterLine(lines, row)
    local label = HDG.Format.ClassName(row.name, row.classFile)
    if row.isCurrent then label = label .. " (you)" end
    lines[#lines + 1] = { text = "  " .. label, right = tostring(row.count),
                          r = 0.85, g = 0.85, b = 0.85 }   -- inline: GameTooltip is outside the theme registry
end

local function _appendRoster(lines, roster)
    for _, row in ipairs(roster) do _rosterLine(lines, row) end
end

-- Only alts carry a stale figure; with just your own row the note would lie.
local function _appendStalenessNote(lines, roster)
    for _, row in ipairs(roster) do
        if not row.isCurrent then
            lines[#lines + 1] = { text = _text("REC_TIP_LOGIN"), r = 0.75, g = 0.75, b = 0.75 }
            return
        end
    end
end

local function _goldLine(lines, text, right)
    lines[#lines + 1] = { text = text, right = right, r = 1, g = 0.82, b = 0, rr = 1, rg = 1, rb = 1 }
end

-- Who has how much of it, with the total on top. Returns the lines and the roster.
local function _stockLines(itemID, warband)
    local roster, charTotal = R.CharacterRoster(itemID)
    local total, lines = charTotal + warband, {}
    _goldLine(lines, _text("REC_TIP_STOCK"), total > 0 and tostring(total) or nil)
    _appendRoster(lines, roster)
    if warband > 0 then
        lines[#lines + 1] = { text = "  " .. WARBAND_ICON .. _text("REC_TIP_WARBAND"),
                              right = tostring(warband), r = 0.85, g = 0.85, b = 0.85 }
    end
    if #lines == 1 then   -- header only -> nothing on hand anywhere
        lines[#lines + 1] = { text = _text("REC_TIP_NO_STOCK"), r = 0.85, g = 0.85, b = 0.85 }
    end
    return lines, roster
end

local function _materialTip(self, lines, hints)
    HDG.TooltipEngine.AppendClickHints(lines, hints)
    return {
        title      = self._tipName,
        -- Opt-in: SetItemByID pulls in Blizzard's whole item block plus every
        -- other addon's TooltipDataProcessor lines. Off by default.
        itemID     = HDG.Config:Get("MATERIAL_TOOLTIP_ITEM_DATA") and self._tipItemID or nil,
        extraLines = lines,
    }
end

-- Which queued recipes ask for it, and how much each. In a list broken down to raw materials
-- (`isTotal`: the whole queue's) by that same plan.
local function _appendQueueUsers(lines, itemID, isTotal)
    local state = HDG.Store:GetState()   -- top-level only: hover-time read
    local byItem, users, total = HDG.Selectors:Call("recipes.byItem", state), {}, 0
    for _, entry in ipairs(HDG.Selectors:Call(isTotal and "recipes.shownPlan" or "recipes.plan", state)) do
        for _, line in ipairs(entry.lines) do
            if line.itemID == itemID then
                users[#users + 1] = { name = byItem[entry.recipeID].name, need = line.need }
                total = total + line.need
            end
        end
    end
    if #users == 0 then return end
    _goldLine(lines, _text("REC_TIP_QUEUE"), tostring(total))
    if #users == 1 then lines[#lines + 1] = { text = "  " .. _text("REC_TIP_FOR"):format(users[1].name) }; return end
    for _, user in ipairs(users) do lines[#lines + 1] = { text = "  " .. user.name, right = tostring(user.need) } end
end

-- A material on Recipes: the stock, what is needed here, and what the queue needs it for.
-- stamp: _tipName, _tipItemID, _tipNeed (0 = the row says it), _tipIsTotal, _tipHints
function R.CraftMaterial(self)
    local _, _, warband = HDG.BagObserver:GetSplitWithVariants(self._tipItemID)
    local lines, roster = _stockLines(self._tipItemID, warband)
    _appendStalenessNote(lines, roster)
    if self._tipNeed > 0 then _goldLine(lines, _text("REC_TIP_NEEDED"), tostring(self._tipNeed)) end
    _appendQueueUsers(lines, self._tipItemID, self._tipIsTotal)
    return _materialTip(self, lines, self._tipHints)
end

-- One lumber on the Optimizer: what its plan uses, what that leaves, then who has it.
-- stamp: _tipName, _tipItemID, _tipUsed, _tipLeft
function R.OptimizerLumber(self)
    local _, _, warband = HDG.BagObserver:GetSplitWithVariants(self._tipItemID)
    local lines = {}
    _goldLine(lines, _text("OPT_TIP_USES"), tostring(self._tipUsed))
    _goldLine(lines, _text("OPT_TIP_LEFT"), tostring(self._tipLeft))
    local stock, roster = _stockLines(self._tipItemID, warband)
    for _, line in ipairs(stock) do lines[#lines + 1] = line end
    _appendStalenessNote(lines, roster)
    return { title = self._tipName, extraLines = lines }
end

-- A lumber in the Warehouse's table: the milestone that lets you harvest it while mounted, then
-- the OTHER characters who hold it. This character and the Warband bank are the row's own
-- columns, so the hover leaves them out.
-- stamp: _tipItemID, _tipName, _tipAchieveID
local function _otherCharacters(itemID)
    local others, total = {}, 0
    for _, row in ipairs((R.CharacterRoster(itemID))) do
        if not row.isCurrent then
            others[#others + 1] = row
            total = total + row.count
        end
    end
    return others, total
end

local LUMBER_HINT = { leftText = "locale:WARE_HINT_LUMBER" }
function R.LumberStock(self)
    local lines, progress = {}, HDG.AchievementObserver:GetCriteria(self._tipAchieveID)
    _goldLine(lines, HDG.AchievementObserver:GetName(self._tipAchieveID) or _text("WARE_MILESTONE"),   -- exception(boundary): the game doesn't know it yet
              progress and ("%d / %d"):format(progress.qty, progress.reqQty) or nil)
    local others, total = _otherCharacters(self._tipItemID)
    if #others > 0 then
        _goldLine(lines, _text("WARE_COL_OTHERS"), tostring(total))
        _appendRoster(lines, others)
        _appendStalenessNote(lines, others)
    end
    HDG.TooltipEngine.AppendClickHints(lines, LUMBER_HINT)
    return { title = self._tipName, extraLines = lines }
end

-- ============================================================================
-- Dynamic toggle recipes (function form -- read live state at hover)
-- ============================================================================

-- Zone "Show Collected" toggle. Reads state at hover time so text stays current.
function R.ZoneShowCollected()
    local showing = HDG.Store:GetState().session.ui.zoneScanner.showCollected
    return {
        title  = showing and "Showing collected decor" or "Hiding collected decor",
        body   = showing and "Click to hide decor you've already collected."
                          or  "Click to also show decor you've already collected.",
        anchor = "ANCHOR_RIGHT",
    }
end

-- ============================================================================
-- Map / Waypoint on a vendor (owner 2026-10-15) -- the effect, naming the vendor
-- it targets (the decor card's may not be the one its source line names), or why
-- the button is greyed. `vendor` is { name, zone, mapID, x, y } or nil.
-- ============================================================================

local function _hasLocation(vendor)
    return vendor ~= nil and HDG.VendorRank.HasLocation(vendor.mapID, vendor.x, vendor.y)
end

local function _vendorNavTip(vendor, effectKey)
    if not _hasLocation(vendor) then
        return { title  = HDG.Locale:Get("VENDOR_LOC_UNKNOWN_TITLE"),
                 body   = HDG.Locale:Get("VENDOR_LOC_UNKNOWN_BODY"),
                 anchor = "ANCHOR_TOP" }
    end
    local where = (vendor.zone and vendor.zone ~= "") and (vendor.name .. " (" .. vendor.zone .. ")") or vendor.name
    return { title = vendor.name, body = HDG.Locale:Get(effectKey):format(where), anchor = "ANCHOR_TOP" }
end
R.VendorNavTip = _vendorNavTip   -- row buttons (Acquire item view, Zone) build theirs from their own row

local function _acqVendor()
    return HDG.Selectors:Call("acq.selectedVendor", HDG.Store:GetState(), {})
end

-- Recipe Sources: the picked place of a recipe, and the picked teacher.
local function _rsNav(selector, effectKey)
    return function() return _vendorNavTip(HDG.Selectors:Call(selector, HDG.Store:GetState(), {}), effectKey) end
end
R.RsPlaceWay, R.RsPlaceMap     = _rsNav("recipeSources.spot.nav", "VENDOR_WAY_TIP"),    _rsNav("recipeSources.spot.nav", "VENDOR_MAP_TIP")
R.RsTeacherWay, R.RsTeacherMap = _rsNav("recipeSources.teacher.nav", "VENDOR_WAY_TIP"), _rsNav("recipeSources.teacher.nav", "VENDOR_MAP_TIP")
-- What each Send to Auctionator button sends, by name.
for _, key in ipairs({ "none", "mine", "all" }) do
    R["RsSend_" .. key] = function()
        return { title = HDG.Locale:Get("RS_SEND_TO_AUCTIONATOR"), anchor = "ANCHOR_TOP",
                 body = HDG.Selectors:Call("recipeSources.teacher.sendScopes", HDG.Store:GetState(), {})[key].tipBody }
    end
end
function R.AcqVendorMap()   return _vendorNavTip(_acqVendor(), "VENDOR_MAP_TIP") end
function R.AcqVendorWay()   return _vendorNavTip(_acqVendor(), "VENDOR_WAY_TIP") end
