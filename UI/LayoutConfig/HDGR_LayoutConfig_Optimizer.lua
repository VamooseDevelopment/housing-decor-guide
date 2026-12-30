-- HDGR_LayoutConfig_Optimizer.lua
-- ============================================================================
-- Per-tab LayoutConfig file. Mutates HDG.LayoutConfig at file-load time.
--
-- The Optimizer: what to craft from the lumber you hold. The Mogul view's other half is Goblin.
--   optimizerSidePanel   the settings, the lumber the plan uses, the price refresh
--   optimizerPlanPanel   what the plan makes, its table, and along the foot what there is to
--                        buy or the box of the decor that is opened
-- What shows when is UI/HDGR_Selectors_Optimizer.lua; the rows are
-- UI/HDGR_Controller_OptimizerRows.lua's, and the table's head is Goblin's.

HDG = HDG or {}
local LC  = HDG.LayoutConfig
local C   = HDG.Constants
local P   = C.OPTIMIZER_STAGE
local Kit = HDG.StageLayout
local _section, _button, _label, _spacer = Kit.Section, Kit.Button, Kit.Label, Kit.Spacer

local _panel = Kit.PanelsOf("mogul")
_panel("optimizerSidePanel", "side", 4, "mogul.isSubView_mogul")
_panel("optimizerPlanPanel", "plan", 4, "mogul.isSubView_mogul")

local function _rule(id, section, order, visible)
    LC.widgets[id] = { tooltip = false, kind = "divider", ["in"] = section, height = 1, order = order, visible = visible }
end
-- A box with rounded corners, and the section on it.
local function _box(id, parent, order, spec)
    _section(id .. "Box", parent, order, { layout = "fill", height = spec.height, visible = spec.visible })
    LC.widgets["optimizerPlanPanel." .. id:gsub("^opt%.", "") .. "Backing"] = {
        tooltip = false, kind = "backing", look = "plaque", ["in"] = id .. "Box", order = 1,
    }
    _section(id, id .. "Box", 10, { layout = spec.layout, height = spec.height == "content" and "content" or nil, gap = spec.gap,
                                    padding = { top = 10, right = 12, bottom = 10, left = 12 } })
end

-- ===== The side: the settings =================================================

Kit.Overlay("opt.side", "optimizerSidePanel", "panel", {})
_section("opt.sideBody", "opt.side", 10, { layout = "vertical", padding = 8, gap = 7 })
_label("optimizerSidePanel.title", "opt.sideBody", 10, {
    font = "heading", role = "TextHeading", text = "locale:OPT_TITLE", width = "fill", height = 24, wrap = false,
})

-- { id, heading, enabled?, choices = { { id, active selector, tooltip } } }
local SETS = {
    { id = "goal", label = "OPT_PLAN_FOR", choices = { { "gold", "optimizer.isGold" }, { "new", "optimizer.isNew" } } },
    { id = "known", label = "OPT_KNOWN_BY", choices = { { "char", "optimizer.isView_char" }, { "account", "optimizer.isView_account" } } },
    { id = "cost", label = "OPT_STILL_NEED", enabled = "optimizer.isGold",
      choices = { { "count", "optimizer.countsCost" }, { "ignore", "optimizer.ignoresCost" } } },
    { id = "copies", label = "OPT_COPIES", enabled = "optimizer.isGold", width = "auto",
      choices = { { "off", "optimizer.isSupply_off" }, { "cap", "optimizer.isSupply_cap" }, { "smooth", "optimizer.isSupply_smooth" } } },
}
for i, set in ipairs(SETS) do
    local id = "opt." .. set.id
    _section(id .. "Set", "opt.sideBody", 10 + i * 10, { layout = "vertical", height = 45, gap = "sm" })
    _section(id, id .. "Set", 20, { layout = "horizontal", height = 24, gap = 0 })
    _label("optimizerSidePanel." .. set.id .. "Label", id .. "Set", 10, {
        font = "subheading", role = "TextHeading", text = "locale:" .. set.label, width = "fill", height = 17, wrap = false, shrink = 9,
    })
    for j, choice in ipairs(set.choices) do
        _button("optimizerSidePanel." .. set.id .. "_" .. choice[1], id, j, {
            tooltip = { recipe = "Optimizer_" .. set.id .. "_" .. choice[1] },
            text = "locale:OPT_" .. set.id:upper() .. "_" .. choice[1]:upper(), width = set.width or "fill",   -- exception(optional): only the copies leave room for a number
            binding = { active = choice[2], enabled = set.enabled },
        })
    end
end
_spacer("optimizerSidePanel.numberGap", "opt.copies", 10, 8)
LC.widgets["optimizerSidePanel.number"] = {
    tooltip = false,
    kind = "editbox", ["in"] = "opt.copies", font = "body", justifyH = "CENTER", maxLetters = 3,
    width = P.NUMBER, height = 24, order = 11,
    multiline = false,
    binding = { text = "optimizer.numberText", enabled = "optimizer.hasNumber" },
}
_spacer("optimizerSidePanel.unitGap", "opt.copies", 12, 5)
_label("optimizerSidePanel.unit", "opt.copies", 13, {
    font = "small", width = "fill", height = 24, wrap = false, shrink = 8, binding = "optimizer.numberUnit",
})

_section("opt.ticks", "opt.sideBody", 60, { layout = "horizontal", height = 22, gap = 12 })
for i, tick in ipairs({ { "few", "OPT_FEW", "optimizer.skipsFew", "optimizer.canCountListed" },
                        { "save", "OPT_SAVE", "optimizer.savesLumber", "optimizer.isGold" } }) do
    LC.widgets["optimizerSidePanel." .. tick[1]] = {
        tooltip = { recipe = "Optimizer_" .. tick[1] },
        kind = "checkbox", ["in"] = "opt.ticks", font = "small", checkSize = 20,
        text = "locale:" .. tick[2], width = "auto", height = 20, order = i * 10,
        binding = { checked = tick[3], enabled = tick[4] },
    }
end

-- ----- The lumber, and the prices -----

_rule("optimizerSidePanel.rule", "opt.sideBody", 70)
_section("opt.lumberHead", "opt.sideBody", 80, { layout = "horizontal", height = 20, gap = 8 })
_label("optimizerSidePanel.lumberTitle", "opt.lumberHead", 10, {
    font = "subheading", role = "TextHeading", text = "locale:GOB_COL_LUMBER", width = "auto", height = 20, wrap = false,
})
_label("optimizerSidePanel.lumberText", "opt.lumberHead", 20, {
    font = "body", justifyH = "RIGHT", width = "fill", height = 20, wrap = false, shrink = 9, binding = "optimizer.lumberText",
})
LC.widgets["optimizerSidePanel.lumber"] = {
    tooltip = false,
    kind = "scrollbox", ["in"] = "opt.sideBody", skin = "Bare",
    binding = "optimizer.lumberRows", rowKind = "optimizerLumberRow", spacing = 0, order = 90,
    width = "fill", height = P.LUMBER * #C.LUMBER_DATA, zebra = false,
}
_spacer("optimizerSidePanel.footGap", "opt.sideBody", 100, "fill")
LC.widgets["optimizerSidePanel.footGap"].height = "fill"
_rule("optimizerSidePanel.footRule", "opt.sideBody", 110)
_section("opt.sideFoot", "opt.sideBody", 120, { layout = "horizontal", height = 24, gap = 8 })
_button("optimizerSidePanel.refreshBtn", "opt.sideFoot", 10, {
    tooltip = { recipe = "GoblinRefresh" }, font = "small", text = "locale:GOB_REFRESH",
    binding = { enabled = "goblin.canScan" }, visible = "goblin.isNotScanning",
})
LC.widgets["optimizerSidePanel.scanBar"] = {
    tooltip = false,
    kind = "progressbar", ["in"] = "opt.sideFoot", width = 110, height = 24, order = 20,
    binding = { progress = "goblin.scanPart" }, visible = "goblin.isScanning",
}
_label("optimizerSidePanel.scanText", "opt.sideFoot", 30, {
    font = "small", width = "fill", height = 24, wrap = false, shrink = 8, binding = "goblin.scanText",
})

-- ===== What the plan makes ====================================================

Kit.Overlay("opt.plan", "optimizerPlanPanel", "panel", {})
_section("opt.planBody", "opt.plan", 10, { layout = "vertical", padding = 8, gap = 8 })

_box("opt.result", "opt.planBody", 10, { layout = "vertical", height = "content", gap = 7, visible = "optimizer.hasPlan" })
_section("opt.resultHead", "opt.result", 10, { layout = "horizontal", height = 26, gap = 7 })
_label("optimizerPlanPanel.title", "opt.resultHead", 10, {
    font = "title", role = "TextHeading", width = "fill", height = 26, wrap = false, shrink = 12, binding = "optimizer.title",
})
_button("optimizerPlanPanel.addAllBtn", "opt.resultHead", 20, {
    tooltip = { recipe = "OptimizerAddAll" }, height = 25, variant = "primary", binding = { text = "optimizer.addAllText" },
})
_button("optimizerPlanPanel.sendBtn", "opt.resultHead", 30, {
    tooltip = { recipe = "OptimizerSend" }, height = 25, text = "locale:RS_AUCTIONATOR", binding = { enabled = "optimizer.canSend" },
})

-- A figure under its name. `font`: the profit stands out.
local function _figure(row, id, order, spec)
    local section = row .. "_" .. id
    _section(section, row, order, { layout = "vertical", width = spec.width, gap = 0 })
    _label("optimizerPlanPanel." .. id .. "Label" .. spec.suffix, section, 10, {
        font = "body", justifyH = spec.justify, text = "locale:" .. spec.label, width = "fill", height = 15, wrap = false, shrink = 9,
    })
    _label("optimizerPlanPanel." .. id .. spec.suffix, section, 20, {
        font = spec.font or "heading", role = "TextHeading", justifyH = spec.justify, width = "fill", height = 23, wrap = false, shrink = 10,   -- exception(optional): only the profit is larger
        binding = "optimizer.total_" .. id,
    })
end
_section("opt.gold", "opt.result", 20, { layout = "horizontal", height = 38, gap = 26, visible = "optimizer.isGold" })
_figure("opt.gold", "sells",  10, { label = "GOB_COL_SELL", width = 100, suffix = "" })
_figure("opt.gold", "cut",    20, { label = "GOB_AH_CUT", width = 118, suffix = "" })
_figure("opt.gold", "buys",   30, { label = "OPT_TO_BUY", width = 122, suffix = "" })
_figure("opt.gold", "profit", 40, { label = "GOB_COL_PROFIT", width = "fill", suffix = "", justify = "RIGHT", font = "title" })
_section("opt.new", "opt.result", 21, { layout = "horizontal", height = 38, gap = 26, visible = "optimizer.isNew" })
_figure("opt.new", "lumber", 10, { label = "GOB_COL_LUMBER", width = 90, suffix = "New" })
_figure("opt.new", "buys",   20, { label = "OPT_TO_BUY", width = "fill", suffix = "New" })

_rule("optimizerPlanPanel.makersRule", "opt.result", 30, "optimizer.hasMakers")
_section("opt.makers", "opt.result", 40, { layout = "horizontal", height = "content", gap = 7, visible = "optimizer.hasMakers" })
_label("optimizerPlanPanel.makersLabel", "opt.makers", 10, {
    font = "body", text = "locale:OPT_CRAFTED_BY", width = "auto", height = 24, wrap = false,
})
LC.widgets["optimizerPlanPanel.makers"] = {
    tooltip = false,   -- each character's button has its own
    kind = "chipStrip", skin = "Bare", ["in"] = "opt.makers", cellKind = "optimizerMaker",
    width = "fill", height = "auto", order = 20, chipHeight = 24, horizontalSpacing = 6, verticalSpacing = 4,
    binding = "optimizer.makers",
}

-- ===== The table ==============================================================

_section("opt.table", "opt.planBody", 20, { layout = "vertical", gap = 0 })
_section("opt.list", "opt.table", 20, { layout = "fill", chrome = "inset", visible = "optimizer.hasPlan" })
LC.widgets["optimizerPlanPanel.head"] = {
    tooltip = false,   -- each label has its own
    kind = "goblinHead", ["in"] = "opt.table", order = 10,
    width = "fill", height = "auto",
    binding = { head = "optimizer.head" }, visible = "optimizer.hasPlan",
}
LC.widgets["optimizerPlanPanel.list"] = {
    tooltip = false,
    kind = "scrollbox", ["in"] = "opt.list",
    binding = "optimizer.rows", rowKind = "optimizerRow", spacing = 0, order = 10,
    selection = { deselectable = false },
}
_section("opt.blankBox", "opt.table", 30, { layout = "fill", chrome = "inset", visible = "optimizer.isBlank" })
_section("opt.blank", "opt.blankBox", 10, { layout = "vertical", gap = 12, padding = { top = 230, right = 110, bottom = 0, left = 110 } })
_label("optimizerPlanPanel.blankTitle", "opt.blank", 10, {
    font = "title", role = "TextHeading", justifyH = "CENTER", text = "locale:OPT_BLANK_TITLE", width = "fill", height = 28, wrap = false,
})
_label("optimizerPlanPanel.blankText", "opt.blank", 20, {
    font = "body", justifyH = "CENTER", justifyV = "TOP", wrap = true, spacing = 3, text = "locale:OPT_BLANK_TEXT", width = "fill", height = 52,
})

-- ===== Along the foot: what there is to buy ===================================

_box("opt.buy", "opt.planBody", 30, { layout = "vertical", height = P.MATERIALS, gap = 5, visible = "optimizer.showsBuy" })
_section("opt.buyHead", "opt.buy", 10, { layout = "horizontal", height = 20, gap = 10 })
_label("optimizerPlanPanel.buyTitle", "opt.buyHead", 10, {
    font = "subheading", role = "TextHeading", text = "locale:OPT_TO_BUY", width = "auto", height = 20, wrap = false,
})
_label("optimizerPlanPanel.buyText", "opt.buyHead", 20, {
    font = "body", width = "fill", height = 20, wrap = false, shrink = 9, binding = "optimizer.buyText",
})
LC.widgets["optimizerPlanPanel.buyList"] = {
    tooltip = false,
    kind = "cardGrid", ["in"] = "opt.buy", skin = "Bare", cellKind = "optimizerBuy",
    width = "fill", height = "fill",
    cellSize = P.MATERIAL_WIDTH, cellHeight = P.MATERIAL, cellSpacing = P.MATERIAL_GAP, rowSpacing = 0, fixedGutter = true,
    order = 20,
    binding = { items = "optimizer.buyRows" },
}

-- ===== Along the foot: the opened decor =======================================

_box("opt.pick", "opt.planBody", 31, { layout = "horizontal", height = P.BOX, gap = 13, visible = "optimizer.isBoxOpen" })
_section("opt.words",    "opt.pick",  20, { layout = "vertical", width = P.BOX_WORDS, gap = 2 })
_section("opt.acts",     "opt.words", 70, { layout = "horizontal", height = 25, gap = 5 })
_section("opt.needs",    "opt.pick",  30, { layout = "vertical", gap = "sm" })
_section("opt.needHead", "opt.needs", 10, { layout = "horizontal", height = 22, gap = 8 })

LC.widgets["optimizerPlanPanel.picture"] = {
    tooltip = false, kind = "workshopPicture", ["in"] = "opt.pick", order = 10,
    width = P.BOX_PICTURE, height = "fill",
    binding = { scene = "optimizer.box.scene" },
}
_label("optimizerPlanPanel.name", "opt.words", 10, {
    font = "heading", role = "TextHeading", width = "fill", height = 20, wrap = false, shrink = 10, binding = "optimizer.box.name",
})
for i, line in ipairs({ "facts", "known" }) do
    _label("optimizerPlanPanel." .. line, "opt.words", 10 + i * 10, {
        font = "body", width = "fill", height = 16, wrap = false, shrink = 8, binding = "optimizer.box." .. line,
    })
end
LC.widgets["optimizerPlanPanel.figures"] = {
    tooltip = false,
    kind = "scrollbox", ["in"] = "opt.words", skin = "Bare",
    binding = "optimizer.box.figures", rowKind = "optimizerFigureRow", spacing = 0, order = 40,
    width = "fill", height = P.FIGURE * 5, zebra = false,
}
_label("optimizerPlanPanel.why", "opt.words", 50, {
    font = "body", width = "fill", height = 16, wrap = false, shrink = 8, binding = "optimizer.box.why",
})
_spacer("optimizerPlanPanel.actsGap", "opt.words", 60, "fill")
LC.widgets["optimizerPlanPanel.actsGap"].height = "fill"

_button("optimizerPlanPanel.addBtn", "opt.acts", 10, {
    tooltip = false, height = 25, variant = "primary", binding = { text = "optimizer.box.addText" }, visible = "optimizer.box.isNotQueued",
})
_label("optimizerPlanPanel.queuedLabel", "opt.acts", 20, {
    font = "body", text = "locale:GOB_QUEUED", width = "auto", height = 25, wrap = false, visible = "optimizer.box.isQueued",
})
_button("optimizerPlanPanel.fewerBtn", "opt.acts", 30, { tooltip = false, height = 25, width = 24, text = "-", visible = "optimizer.box.isQueued" })
_label("optimizerPlanPanel.queued", "opt.acts", 40, {
    font = "body", role = "TextStatus", justifyH = "CENTER", width = 26, height = 25, wrap = false,
    binding = "optimizer.box.queuedText", visible = "optimizer.box.isQueued",
})
_button("optimizerPlanPanel.moreBtn", "opt.acts", 50, { tooltip = false, height = 25, width = 24, text = "+", visible = "optimizer.box.isQueued" })
_button("optimizerPlanPanel.recipeBtn", "opt.acts", 60, {
    tooltip = { recipe = "OptimizerOpenRecipe" }, height = 25, width = "fill", text = "locale:RS_OPEN_IN_RECIPES",
})

_label("optimizerPlanPanel.needTitle", "opt.needHead", 10, {
    font = "subheading", role = "TextHeading", width = "fill", height = 22, wrap = false, shrink = 9, binding = "optimizer.box.materialsTitle",
})
_button("optimizerPlanPanel.closeBtn", "opt.needHead", 20, { tooltip = false, font = "small", width = 22, height = 22, text = "X" })
LC.widgets["optimizerPlanPanel.needs"] = {
    tooltip = false,
    kind = "scrollbox", ["in"] = "opt.needs", skin = "Bare",
    binding = "optimizer.box.materials", rowKind = "goblinMaterialRow", spacing = 0, order = 20,
    width = "fill", height = "fill", zebra = false,
}
