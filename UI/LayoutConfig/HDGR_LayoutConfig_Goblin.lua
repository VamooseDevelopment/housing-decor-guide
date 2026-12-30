-- HDGR_LayoutConfig_Goblin.lua
-- ============================================================================
-- Per-tab LayoutConfig file. Mutates HDG.LayoutConfig at file-load time.
--
-- Goblin: what every craftable decor sells for, costs and leaves. It is the Mogul view's other
-- half (HDGR_LayoutConfig_Mogul.lua has the view and the Optimizer), built with the kit of the
-- Decor screen (HDG.StageLayout). Its table keeps the window's whole width: the columns are what
-- its players come for, and with TSM there are fourteen.
--   goblinPanel        the ground under all of it
--   goblinHeadPanel    the search and its ticks; the five menus, the prices, the count
--   goblinTablePanel   the table, or what to do before there are any prices
--   goblinBoxPanel     the opened decor: the sum, its materials, where to go
-- What shows when, and how high, is UI/HDGR_Selectors_Goblin.lua and _GoblinFilters.lua; the
-- table's head, the rows and the sum are UI/HDGR_Controller_GoblinRows.lua's.

HDG = HDG or {}
local LC  = HDG.LayoutConfig
local C   = HDG.Constants
local P   = C.GOBLIN_STAGE
local Kit = HDG.StageLayout
local _section, _button, _label, _spacer = Kit.Section, Kit.Button, Kit.Label, Kit.Spacer

local _panel = Kit.PanelsOf("mogul")
_panel("goblinPanel",      "body",  4,  "mogul.isSubView_goblin")
_panel("goblinHeadPanel",  "head",  10, "mogul.isSubView_goblin")
_panel("goblinTablePanel", "table", 10, "mogul.isSubView_goblin")
_panel("goblinBoxPanel",   "box",   20, "goblin.isBoxOpen")

Kit.Overlay("gb.ground", "goblinPanel", "panel", {})

-- ===== The head: the search ==================================================

_section("gb.head",     "goblinHeadPanel", 10, { layout = "horizontal", gap = P.HEAD_GAP,
                                                 padding = { top = P.PAD, right = P.PAD, bottom = 0, left = P.PAD } })
_section("gb.left",     "gb.head",   10, { layout = "vertical", width = P.FINDER_WIDTH, gap = 7 })
_section("gb.finder",   "gb.left",   20, { layout = "fill", height = "content" })
_section("goblin.finderBody", "gb.finder", 10, { layout = "vertical", height = "content", padding = 5, gap = "sm" })
_section("gb.quick",    "goblin.finderBody", 20, { layout = "horizontal", height = 22, gap = 6 })

_label("goblinHeadPanel.title", "gb.left", 10, {
    font = "heading", role = "TextHeading", text = "locale:GOB_TITLE", width = "fill", height = 24, wrap = false,
})
LC.widgets["goblinHeadPanel.blockBacking"] = {
    tooltip = false, kind = "backing", look = "block", ["in"] = "gb.finder", order = 1,
    binding = { active = "goblin.filterActive" },
}
LC.widgets["goblinHeadPanel.search"] = {
    search = true,
    tooltip = false,
    kind = "editbox", ["in"] = "goblin.finderBody", font = "body",
    height = 24, width = "fill", order = 10,
    multiline = false,
    placeholder = "locale:GOB_SEARCH",
    binding = { text = "goblin.search" },
}
for i, box in ipairs({ { "known", "REC_KNOWN", "goblin.knownOnly", false }, { "haveLumber", "GOB_HAVE_LUMBER", "goblin.haveLumber", { recipe = "GoblinHaveLumber" } },
                       { "yours", "GOB_YOUR_AUCTIONS", "goblin.yoursOnly", { recipe = "GoblinYours" } } }) do
    LC.widgets["goblinHeadPanel." .. box[1]] = {
        tooltip = box[4],
        kind = "checkbox", ["in"] = "gb.quick", font = "small", checkSize = 20,
        text = "locale:" .. box[2], width = "auto", height = 20, order = i * 10,
        binding = { checked = box[3] },
    }
end
Kit.FilterChips("goblinHeadPanel", "goblin", { cellKind = "goblinFilterChip", binding = "goblin.chips" })

-- ===== The head: the menus, the prices, the count =============================
-- The menus are always out here: the table is worked with them (owner, 2026-12-30).

_section("gb.right",  "gb.head",  20, { layout = "vertical", gap = 0 })
_section("gb.menus",  "gb.right", 10, { layout = "horizontal", height = 24, gap = 5 })
_section("gb.prices", "gb.right", 20, { layout = "horizontal", height = 34, gap = 9, padding = { top = 10, right = 0, bottom = 0, left = 0 } })
_section("gb.source", "gb.prices", 20, { layout = "horizontal", width = "content", gap = 0 })
_section("gb.count",  "gb.right", 40, { layout = "horizontal", height = 22, gap = 6 })

for i, menu in ipairs(C.GOBLIN_FILTER_MENUS) do
    LC.widgets["goblinHeadPanel.filterMenu_" .. menu.id] = {
        tooltip = false,
        kind = "dropdown", ["in"] = "gb.menus", variant = "menu", multi = true, font = "button",
        width = "fill", height = 24, order = i,
        placeholder = "locale:" .. menu.label,
        -- Named, not bound: read when the menu opens.
        rows      = "goblin.filterMenu_" .. menu.id,
        ticks     = "goblin.menuTicks",
        counts    = "goblin.filterCounts_" .. menu.id,
        scroll    = true,
        menuWidth = menu.width,
        binding   = { count = "goblin.filterMenuCount_" .. menu.id },
        dispatch  = { type = "GOBLIN_TOGGLE_FILTER", payloadKey = "tick" },
    }
end

_label("goblinHeadPanel.pricesTitle", "gb.prices", 10, {
    font = "subheading", role = "TextHeading", text = "locale:GOB_PRICES", width = "auto", height = 24, wrap = false,
})
for i, source in ipairs({ { "Auto" }, { "Auctionator", "GOB_SRC_AUCTIONATOR", "goblin.hasAuctionator" },
                          { "TSM", "GOB_SRC_TSM", "goblin.hasTSM" }, { "Direct", "GOB_SRC_DIRECT" } }) do
    local id, words, visible = source[1], source[2], source[3]   -- exception(optional): Auto's words say what it uses; only an addon can be missing
    _button("goblinHeadPanel.source_" .. id, "gb.source", i, {
        tooltip = { recipe = "GoblinSource" .. id }, font = "small",
        text = words and "locale:" .. words or nil,
        binding = { active = "goblin.isSource_" .. id, text = not words and "goblin.autoText" or nil },
        visible = visible,
    })
end
_button("goblinHeadPanel.refreshBtn", "gb.prices", 30, {
    tooltip = { recipe = "GoblinRefresh" }, variant = "primary", font = "small", text = "locale:GOB_REFRESH",
    binding = { enabled = "goblin.canScan" }, visible = "goblin.isNotScanning",
})
LC.widgets["goblinHeadPanel.scanBar"] = {
    tooltip = false,
    kind = "progressbar", ["in"] = "gb.prices", width = 110, height = 24, order = 40,
    binding = { progress = "goblin.scanPart" }, visible = "goblin.isScanning",
}
_label("goblinHeadPanel.scanText", "gb.prices", 50, {
    font = "body", width = "fill", height = 24, wrap = false, shrink = 9, binding = "goblin.scanText",
})
_spacer("goblinHeadPanel.countGap", "gb.right", 30, "fill")
LC.widgets["goblinHeadPanel.countGap"].height = "fill"

_label("goblinHeadPanel.count", "gb.count", 10, {
    font = "subheading", width = "fill", height = 22, wrap = false, binding = "goblin.countLabel", visible = "goblin.hasTable",
})
_spacer("goblinHeadPanel.noCount", "gb.count", 11, "fill")
LC.widgets["goblinHeadPanel.noCount"].visible = "goblin.isGated"
_button("goblinHeadPanel.exportBtn", "gb.count", 20, {
    tooltip = { recipe = "GoblinExport" }, height = 22, text = "locale:COMMON_EXPORT", binding = { enabled = "goblin.canExport" },
})

-- ===== The table =============================================================

_section("gb.tableSide", "goblinTablePanel", 10, { layout = "vertical", gap = 0,
                                                   padding = { top = P.TABLE_TOP, right = P.PAD, bottom = 0, left = P.PAD } })
_section("gb.list",      "gb.tableSide", 20, { layout = "fill", chrome = "inset", visible = "goblin.hasTable" })
LC.widgets["goblinTablePanel.head"] = {
    tooltip = false,   -- each label has its own
    kind = "goblinHead", ["in"] = "gb.tableSide", order = 10,
    width = "fill", height = "auto",
    binding = { head = "goblin.head" }, visible = "goblin.hasTable",
}
LC.widgets["goblinTablePanel.list"] = {
    tooltip = false,
    kind = "scrollbox", ["in"] = "gb.list",
    binding = "goblin.rows", rowKind = "goblinRow", spacing = 0, order = 10,
    selection = { deselectable = false },
}
_section("gb.blank", "gb.list", 20, {
    layout = "vertical", gap = 8, visible = "goblin.isBlank",
    padding = { top = 120, right = 340, bottom = 0, left = 340 },
})
_label("goblinTablePanel.blankLabel", "gb.blank", 10, {
    font = "body", justifyH = "CENTER", wrap = true, width = "fill", height = 36, binding = "goblin.blankText",
})
_button("goblinTablePanel.blankClearBtn", "gb.blank", 20, { tooltip = false, width = "fill", text = "locale:COMMON_CLEAR_ALL" })

-- ----- Before there are any prices -----

_section("gb.gateBox", "gb.tableSide", 30, { layout = "fill", chrome = "inset", visible = "goblin.isGated" })
_section("gb.gate",    "gb.gateBox",   10, { layout = "vertical", gap = 12, padding = { top = 150, right = 230, bottom = 0, left = 230 } })
_label("goblinTablePanel.gateTitle", "gb.gate", 10, {
    font = "title", role = "TextHeading", justifyH = "CENTER", width = "fill", height = 28, wrap = false, binding = "goblin.gateTitle",
})
_label("goblinTablePanel.gateText", "gb.gate", 20, {
    font = "body", justifyH = "CENTER", justifyV = "TOP", wrap = true, spacing = 3, width = "fill", height = 52, binding = "goblin.gateText",
})
_label("goblinTablePanel.gateAddons", "gb.gate", 30, {
    font = "body", justifyH = "CENTER", justifyV = "TOP", wrap = true, spacing = 3, width = "fill", height = 36,
    text = "locale:GOB_GATE_ADDONS", visible = "goblin.canUseAddon",
})

-- ===== The opened decor ======================================================

Kit.Overlay("gb.box", "goblinBoxPanel", "plaque", { padding = { top = P.BOX_TOP, right = P.PAD, bottom = P.PAD, left = P.PAD } })
_section("gb.boxBody",  "gb.box",     10, { layout = "horizontal", gap = 16, padding = { top = 9, right = 12, bottom = 9, left = 12 } })
_section("gb.words",    "gb.boxBody", 20, { layout = "vertical", width = P.BOX_SUM, gap = 3 })
_section("gb.figures",  "gb.words",   40, { layout = "horizontal", gap = 26, padding = { top = 5, right = 0, bottom = 0, left = 0 } })
_section("gb.acts",     "gb.words",   50, { layout = "horizontal", height = 25, gap = 5 })
_section("gb.needs",    "gb.boxBody", 30, { layout = "vertical", gap = "sm" })
_section("gb.needHead", "gb.needs",   10, { layout = "horizontal", height = 22, gap = 8 })

LC.widgets["goblinBoxPanel.picture"] = {
    tooltip = false, kind = "workshopPicture", ["in"] = "gb.boxBody", order = 10,
    width = P.BOX_PICTURE, height = "fill",
    binding = { scene = "goblin.box.scene" },
}
_label("goblinBoxPanel.name", "gb.words", 10, {
    font = "heading", role = "TextHeading", width = "fill", height = 20, wrap = false, shrink = 11, binding = "goblin.box.name",
})
for i, line in ipairs({ "facts", "known" }) do
    _label("goblinBoxPanel." .. line, "gb.words", 10 + i * 10, {
        font = "body", width = "fill", height = 16, wrap = false, shrink = 9, binding = "goblin.box." .. line,
    })
end
for i, sum in ipairs({ "sum", "more" }) do
    LC.widgets["goblinBoxPanel." .. sum] = {
        tooltip = false, kind = "sumLines", ["in"] = "gb.figures", order = i,
        width = "fill", height = "fill",
        binding = { lines = "goblin.box." .. sum },
    }
end
_button("goblinBoxPanel.addBtn", "gb.acts", 10, {
    tooltip = false, height = 25, variant = "primary", text = "locale:REC_ADD", visible = "goblin.box.isNotQueued",
})
_label("goblinBoxPanel.queuedLabel", "gb.acts", 20, {
    font = "body", text = "locale:GOB_QUEUED", width = "auto", height = 25, wrap = false, visible = "goblin.box.isQueued",
})
_button("goblinBoxPanel.fewerBtn", "gb.acts", 30, { tooltip = false, height = 25, width = 24, text = "-", visible = "goblin.box.isQueued" })
_label("goblinBoxPanel.queued", "gb.acts", 40, {
    font = "body", role = "TextStatus", justifyH = "CENTER", width = 26, height = 25, wrap = false, binding = "goblin.box.queuedText", visible = "goblin.box.isQueued",
})
_button("goblinBoxPanel.moreBtn", "gb.acts", 50, { tooltip = false, height = 25, width = 24, text = "+", visible = "goblin.box.isQueued" })
_button("goblinBoxPanel.recipeBtn", "gb.acts", 60, { tooltip = false, height = 25, text = "locale:RS_OPEN_IN_RECIPES" })
_button("goblinBoxPanel.decorBtn", "gb.acts", 70, { tooltip = false, height = 25, text = "locale:ACQ_SHOW_IN_DECOR" })

_label("goblinBoxPanel.needTitle", "gb.needHead", 10, {
    font = "subheading", role = "TextHeading", text = "locale:GOB_MATERIALS_ONE", width = "auto", height = 22, wrap = false,
})
_label("goblinBoxPanel.needText", "gb.needHead", 20, {
    font = "body", width = "fill", height = 22, justifyH = "RIGHT", wrap = false, shrink = 9, binding = "goblin.box.shortText",
})
_button("goblinBoxPanel.closeBtn", "gb.needHead", 30, { tooltip = false, font = "small", width = 22, height = 22, text = "X" })
LC.widgets["goblinBoxPanel.materials"] = {
    tooltip = false,
    kind = "scrollbox", ["in"] = "gb.needs", skin = "Bare",
    binding = "goblin.box.materials", rowKind = "goblinMaterialRow", spacing = 0, order = 20,
    width = "fill", height = "fill", zebra = false,
}
