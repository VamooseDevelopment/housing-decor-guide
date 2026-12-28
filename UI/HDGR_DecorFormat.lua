-- HDG.DecorFormat
-- ============================================================================
-- Canonical render-time formatters for decor-item display surfaces. Detail
-- panels + row factories call into here so visual treatments stay consistent
-- across every consumer (Acquire compact detail, Acquire full detail, Decor
-- browser detail, Shopping rows, Zone rows, Styles rows, etc.).
--
-- The complement to BuildRow's bake step: BuildRow stamps stable plain-text
-- labels onto the row (row.expansion, row.placementLabel, row.costLine,
-- row.gateLine, row.vendorLines[]); DecorFormat handles the STATEFUL or
-- THEMED rendering that has to recompute at refresh time:
--   F:Name(row)           -- quality color + collected-tint flip
--   F:GateChips(row)      -- every source chip, each in its own color
--   F:Condition(row)      -- when, or with what, a vendor sells it, in words
--   F:Collection(row)     -- "Collected (8 [chest]) (1 placed)" with theme colors
--
-- Everything else is a direct row field read (row.costLine, row.placementLabel,
-- row.expansionLabel etc.) -- no helper needed when the bake already produced
-- the final string. Adding a new display dimension = one BuildRow bake line +
-- one panel projection line; no per-surface formatting code.

HDG = HDG or {}
HDG.DecorFormat = HDG.DecorFormat or {}
local F = HDG.DecorFormat

-- ===== Internal helpers ======================================================

-- Item-quality brand color (Blizzard's ITEM_QUALITY_COLORS table; |cffRRGGBB
-- prefix already baked, scheme-invariant). Returns nil for unknown quality so
-- the caller can fall through to plain text.
local function _qualityHex(quality)
    local t = _G.ITEM_QUALITY_COLORS and _G.ITEM_QUALITY_COLORS[quality]
    return t and t.hex
end

-- Atlas/icon strings reused across surfaces.
-- Icon size standardized at 14:14 to match BUDGET_ICON in BuildRow's
-- _bakePlacement; visual weight consistent across decor labels.
local CHEST_ICON = "|A:house-chest-icon:14:14|a"

-- ===== F:Name(row) ===========================================================
-- Item name with display-state coloring. Collected tint wins when owned
-- (Blizzard convention); quality color otherwise. Returns the original name
-- string when no color applies.
function F:Name(row)
    local name = row.name or "?"
    if row.isOwned then
        return HDG.Theme:StateLabel("collected", name)
    end
    local hex = _qualityHex(row.quality)
    if hex then return hex .. name .. "|r" end
    return name
end

-- ===== F:GateChips(row) ======================================================
-- Concatenated chip strip from row.sourceTags (unified bake field): a decor's
-- details show [REP][ACH][VENDOR] etc. Returns "" when no tags. Owned or not, a
-- chip keeps its color: the Collected line says what is owned.
--
-- factionPrefix (Alliance/Horde crest) emitted before its own chip so the
-- crest visually anchors to the REP tag. Only REP carries factionPrefix and
-- REP sorts first via SOURCE_KIND_PRIORITY, so the crest leads the strip.
function F:GateChips(row)
    if not row.sourceTags then return "" end
    local parts = {}
    for _, t in ipairs(row.sourceTags) do
        if t.factionPrefix then parts[#parts+1] = t.factionPrefix end
        parts[#parts+1] = HDG.Format.SourceChip(t.kind, false, t.chip)
    end
    return table.concat(parts, "")
end

-- ===== F:Condition(row) ======================================================
-- What a vendor's stock waits for that is nobody's progress: "Available to purchase
-- just before Hallow's End" (Blizzard's own line, in the client's language), or the
-- garrison building the vendor needs. nil for the rest.
local CONDITION = {}
function CONDITION.HOLIDAY(tag) return tag.text end
function CONDITION.BUILDING(tag) return HDG.Locale:Get("DECOR_NEEDS_BUILDING"):format(tag.text) end

function F:TagCondition(tag)
    local say = CONDITION[tag.kind]
    return say and say(tag)   -- exception(nullable): most source kinds are none
end

function F:Condition(row)
    for _, tag in ipairs(row.sourceTags) do
        local text = F:TagCondition(tag)
        if text then return text end
    end
    return nil
end

-- ===== F:Collection(row) =====================================================
-- "Collected (8 [chest]) (1 placed)" / "Not Collected" with theme colors.
-- Reads row.quantity (stored) + row.numPlaced + row.isOwned (the stable
-- catalog field names).
function F:Collection(row)
    local successCC = HDG.Theme:ColorCode("semantic.success")
    local warningCC = HDG.Theme:ColorCode("semantic.warning")
    local textCC    = HDG.Theme:ColorCode("text.primary")
    local dimCC     = HDG.Theme:ColorCode("text.dim")

    local stored = row.quantity  or 0  -- exception(boundary): catalog struct field sparse
    local placed = row.numPlaced or 0  -- exception(boundary): catalog struct field sparse

    local out
    if row.isOwned then
        out = successCC .. "Collected|r"
        if stored > 0 then
            out = out .. " " .. dimCC .. "(|r"
                .. textCC .. tostring(stored) .. "|r "
                .. CHEST_ICON .. dimCC .. ")|r"
        end
    else
        out = warningCC .. "Not Collected|r"
    end
    if placed > 0 then
        out = out .. " " .. dimCC .. "(|r"
            .. textCC .. tostring(placed) .. " placed|r" .. dimCC .. ")|r"
    end
    return out
end
