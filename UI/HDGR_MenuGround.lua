-- HDGR_MenuGround.lua
-- ============================================================================
-- The ground of a menu button's menu (dropdown variant = "menu"). Blizzard's own is
-- see-through, and these open over the large picture and the words on it. The textures come
-- from Blizzard's pool and go back to it when the menu closes, so they are painted here and
-- never registered with the Theme. Dark in every theme: Blizzard writes a menu's rows in white
-- and gold.

HDG = HDG or {}
local MENU_EDGES = { { "TOPLEFT", "TOPRIGHT" }, { "BOTTOMLEFT", "BOTTOMRIGHT" }, { "TOPLEFT", "BOTTOMLEFT" }, { "TOPRIGHT", "BOTTOMRIGHT" } }
local MENU_INSET, MENU_ROOM = { left = 8, top = 8, right = 8, bottom = 8 }, { width = 20, height = 0 }
HDG.MenuGround = HDG.MenuGround or {}
local MenuGround = HDG.MenuGround

function MenuGround:Generate()
    local ground = self:AttachTexture()
    ground:SetDrawLayer("BACKGROUND", -1)
    ground:SetAllPoints()
    local c = HDG.Theme:GetColor("ondark.menu")
    ground:SetColorTexture(c.r, c.g, c.b, 1)
    local b = HDG.Theme:GetColor("border.default")
    local thick = HDG.Plate.MenuPixels(1)
    for i, side in ipairs(MENU_EDGES) do
        local edge = self:AttachTexture()
        edge:SetDrawLayer("BACKGROUND", 0)
        edge:SetPoint(side[1])
        edge:SetPoint(side[2])
        if i <= 2 then edge:SetHeight(thick) else edge:SetWidth(thick) end
        edge:SetColorTexture(b.r, b.g, b.b, 1)
    end
end
function MenuGround:GetInset() return MENU_INSET end
function MenuGround:GetChildExtentPadding() return MENU_ROOM end
