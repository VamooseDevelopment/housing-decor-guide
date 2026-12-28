-- HDG.PreviewGround -- the background behind a large picture
-- ============================================================================
-- What the player chose behind the Decor and the Pets picture (account.config
-- decorPreviewBg): one of the game's housing atlases, plain black, our logo, or
-- "default", which leaves the picture's own dark tile bare.

HDG = HDG or {}
HDG.PreviewGround = HDG.PreviewGround or {}
local G = HDG.PreviewGround

local LOGO, LOGO_SIZE = "Interface\\AddOns\\HousingDecorGuide\\textures\\Vamoose_HDG_400", 400

-- Scale-to-cover: oversize the texture so it fills the frame with its own proportions; the
-- frame's SetClipsChildren crops the overflow. SetAllPoints would distort the landscape
-- housing atlases.
local function _cover(frame)
    local ground = frame._ground
    local fw, fh = frame:GetWidth(), frame:GetHeight()
    if not ground.w or fw <= 0 or fh <= 0 then return end   -- exception(boundary): nothing to fit, or before the first layout (OnSizeChanged fits it again)
    local scale = math.max(fw / ground.w, fh / ground.h)
    ground.tex:SetSize(ground.w * scale, ground.h * scale)
    ground.tex:ClearAllPoints()
    ground.tex:SetPoint("CENTER")
end

local OWN = {
    default = function(ground) ground.tex:Hide() end,
    black   = function(ground)   -- a plain fill has no proportions to keep
        ground.tex:SetColorTexture(0, 0, 0, 1)
        ground.tex:ClearAllPoints()
        ground.tex:SetAllPoints()
    end,
    logo    = function(ground)
        ground.tex:SetTexture(LOGO)
        ground.tex:SetTexCoord(0, 1, 0, 1)   -- drop the last atlas's crop
        ground.w, ground.h = LOGO_SIZE, LOGO_SIZE
    end,
}
local function _atlas(ground, name)
    ground.tex:SetAtlas(name)
    local info = C_Texture.GetAtlasInfo(name)
    if info then ground.w, ground.h = info.width, info.height end   -- exception(boundary): nil for an atlas a patch removed
end

function G.Attach(frame)
    local tex = frame:CreateTexture(nil, "BACKGROUND", nil, 2)
    tex:Hide()
    frame._ground = { tex = tex }
    frame:SetClipsChildren(true)
    frame:HookScript("OnSizeChanged", _cover)
end

function G.Paint(frame, choice)
    local ground = frame._ground
    if ground.choice == choice then return end
    ground.choice, ground.w, ground.h = choice, nil, nil
    ground.tex:Show()
    local own = OWN[choice]
    if own then own(ground) else _atlas(ground, choice) end
    _cover(frame)
end
