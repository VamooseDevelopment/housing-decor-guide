-- HDGR_Gilt.lua
-- ============================================================================
-- HDG's gold-line art: the frame round the open filter button and round its menus, and the
-- line with a stud at each end that joins the two. Drawn by housingdecorguide-tools/art/
-- build_art.py at two texels to a unit, so each piece sits in a holder at half scale.
-- The Gilt skinner leaves it gold on the wooden scheme and tints it elsewhere.

HDG = HDG or {}
HDG.Gilt = HDG.Gilt or {}
local Gilt = HDG.Gilt

local ART        = "Interface\\AddOns\\HousingDecorGuide\\textures\\"
local HALF       = 0.5
local BOX_MARGIN = 24          -- texels of giltbox.tga that are corner
local LINE_H, STUD = 10, 28    -- texels

local function _holder(parent)
    local f = CreateFrame("Frame", nil, parent)
    f:SetScale(HALF)
    return f
end

local function _piece(holder, file, sublevel)
    local tex = holder:CreateTexture(nil, "OVERLAY", nil, sublevel)
    tex:SetTexture(ART .. file)
    HDG.Theme:Register(tex, "Gilt")
    return tex
end

-- A gold frame round `host`, `outset` units outside it (negative = inside).
function Gilt.Box(host, outset)
    local f = _holder(host)
    f:SetPoint("TOPLEFT", host, "TOPLEFT", -outset / HALF, outset / HALF)
    f:SetPoint("BOTTOMRIGHT", host, "BOTTOMRIGHT", outset / HALF, -outset / HALF)
    local tex = _piece(f, "hdg_giltbox.tga", 1)
    tex:SetAllPoints()
    tex:SetTextureSliceMargins(BOX_MARGIN, BOX_MARGIN, BOX_MARGIN, BOX_MARGIN)
    tex:SetTextureSliceMode(Enum.UITextureSliceMode.Stretched)
    return f
end

-- The fill inside a Gilt.Box of outset 0, for the caller to colour. The box's line is 5 wide
-- and cuts the corners, so a fill 4 in keeps its edges and its square corners under it.
local GROUND_INSET = 4
function Gilt.Ground(host)
    local ground = host:CreateTexture(nil, "BACKGROUND")
    ground:SetPoint("TOPLEFT", GROUND_INSET, -GROUND_INSET)
    ground:SetPoint("BOTTOMRIGHT", -GROUND_INSET, GROUND_INSET)
    ground:SetColorTexture(1, 1, 1, 1)
    return ground
end

-- The line from over the middle of `host` to the left edge of `target`, `rise` units above
-- `host`. It crosses whatever stands between them, so it draws `lift` levels above `host`.
-- Its height on the screen is the host's alone, so the target gives it a width, not an anchor.
function Gilt.Link(host, target, rise, lift)
    local f = _holder(host)
    f:SetFrameLevel(host:GetFrameLevel() + lift)
    f:SetHeight(LINE_H)
    f:SetPoint("BOTTOMLEFT", host, "TOP", 0, rise / HALF)
    local function reach()
        local from, to = host:GetCenter(), target:GetLeft()
        if from and to then f:SetWidth(math.max(1, (to - from) / HALF)) end   -- exception(boundary): no edges until the screen is first laid out; the target's OnShow asks again
    end
    f:SetScript("OnShow", reach)
    target:HookScript("OnShow", reach)
    host:HookScript("OnSizeChanged", reach)
    reach()
    _piece(f, "hdg_giltline.tga", 1):SetAllPoints()
    for _, side in ipairs({ "LEFT", "RIGHT" }) do
        local stud = _piece(f, "hdg_giltstud.tga", 2)
        stud:SetSize(STUD, STUD)
        stud:SetPoint("CENTER", f, side, 0, 0)
    end
    return f
end
