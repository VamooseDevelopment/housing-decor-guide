-- HDG.ChromeController
-- ============================================================================
-- Wires chrome-level controls: close button (X), the Config cog, the Lumber and
-- Shopping toggles.
-- Tab/view navigation lives in NavController (sidebar nav).

HDG = HDG or {}
HDG.ChromeController = HDG.ChromeController or {}

local ChromeController = HDG.ChromeController

-- Essence of Lumber: greyed when none owned. The count beside it is its own label, and
-- the per-alt breakdown lives in the EssenceBadge tooltip recipe. Refresh
-- only fires while the main window paints, so the glyph is always present here.
local function _paintEssence(rootFrame, state)
    local btn = HDG.UI.W(rootFrame, "chromePanel.essence")
    local sel = HDG.Selectors:Call("chrome.essenceBadge", state, {})
    if not btn._essenceReady then
        -- A game item icon is an opaque square, so it reads as a dark tile next
        -- to the transparent atlas glyphs. Crop the icon border, then round it
        -- with a circular mask (HouseTab CircleMaskScalable precedent) so it
        -- sits as a token in the glyph cluster.
        local tex = btn:GetNormalTexture()
        tex:SetTexCoord(unpack(HDG.Constants.ICON_CROP))
        HDG.UI.CircleMask(tex)
        btn._essenceReady = true
    end
    btn:GetNormalTexture():SetDesaturated(not sel.owned)
end

function ChromeController:Wire(rootFrame)
    -- Close [X]: dispatches MAIN_WINDOW_TOGGLE. Shopping + Zone satellites own their own close.
    HDG.UI.OnClick(rootFrame, "chromePanel.close", function()
        HDG.Store:Dispatch({ type = HDG.Constants.ACTIONS.MAIN_WINDOW_TOGGLE })
    end)

    -- Lumber glyph: toggles the floating Lumber Tracker. No `visible` payload --
    -- the reducer flips windowVisible itself (LUMBER_WINDOW_TOGGLE).
    HDG.UI.OnClick(rootFrame, "chromePanel.lumberToggle", function()
        HDG.Store:Dispatch({ type = HDG.Constants.ACTIONS.LUMBER_WINDOW_TOGGLE })
    end)

    -- Cart glyph: toggles the floating Shopping List window (SHOPPING_WIDGET_TOGGLE flips it).
    HDG.UI.OnClick(rootFrame, "chromePanel.shoppingToggle", function()
        HDG.Store:Dispatch({ type = HDG.Constants.ACTIONS.SHOPPING_WIDGET_TOGGLE })
    end)

    -- Cog: the Config tab, at the section last shown there.
    HDG.UI.OnClick(rootFrame, "chromePanel.settings", function()
        HDG.SettingsPanel.OpenConfig()
    end)
end

function ChromeController:Refresh(rootFrame, ctx)
    -- The essence icon's grey is imperative. Tab/view
    -- navigation state lives in NavController (sidebar), not here.
    _paintEssence(rootFrame, ctx.state)
end

HDG.Controllers:Register("chrome", ChromeController)
