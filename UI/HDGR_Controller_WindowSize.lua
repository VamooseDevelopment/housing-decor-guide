-- HDG.WindowSize
-- ============================================================================
-- How large the main window is drawn: the bottom bar's control, and the step it shares with
-- Config's own row. "+" stops at the largest size the screen has room for, which only the
-- client knows, so the grey is painted here and not from a selector.

HDG = HDG or {}
HDG.WindowSize = HDG.WindowSize or {}
local WindowSize = HDG.WindowSize
local CH   = HDG.ControllerHelpers
local SIZE = HDG.Constants.WINDOW_SIZE

local function _text(key) return HDG.Locale:Get(key) end
local function _scale() return HDG.Store:GetState().account.config.scale end

-- ===== The step ==============================================================

local function _largest()
    local w, h = HDG.mainFrame:GetSize()
    local fits = math.min(UIParent:GetWidth() / w, UIParent:GetHeight() / h)
    return math.min(SIZE.MAX, math.floor(fits * SIZE.STEPS) / SIZE.STEPS)
end
function WindowSize.CanStep(direction)
    if direction == "dec" then return _scale() > SIZE.MIN end
    return _scale() < _largest()
end
function WindowSize.Step(direction)
    if WindowSize.CanStep(direction) then CH.Mechanics.DispatchNamed("CONFIG_SCALE_STEP", { direction = direction }) end
end

-- The point under the mouse stays under it, so the button just clicked can be clicked again. A
-- window sized from elsewhere keeps its place. A frame's edges are in its own scale. Every
-- change to the settings comes through here, and one that is not the size must not move it.
local SAME = 0.001
local function _setScale(frame, scale)
    if not frame:IsMouseOver() then return frame:SetScale(scale) end
    local x, y = GetCursorPosition()
    local was = frame:GetEffectiveScale()
    local inX, inY = x / was - frame:GetLeft(), y / was - frame:GetTop()
    frame:SetScale(scale)
    local now = frame:GetEffectiveScale()
    frame:ClearAllPoints()
    frame:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", x / now - inX, y / now - inY)
end
function WindowSize.Apply(frame, scale)
    if math.abs(frame:GetScale() - scale) < SAME then return end
    _setScale(frame, scale)
    HDG.Plate.Refit()
end

-- ===== The control ===========================================================

local GAP = { rule = 8, word = 5, button = 4 }
local RULE_H = 10
local TIP = { inc = "SIZE_TIP_BIGGER", dec = "SIZE_TIP_SMALLER" }

local function _tip(button)
    local isLargest = button._direction == "inc" and not button:IsEnabled()
    return { title = _text("SIZE_TIP_TITLE"), body = _text(isLargest and "SIZE_TIP_LARGEST" or TIP[button._direction]), anchor = "ANCHOR_TOP" }
end
local function _shareTip() return { title = _text("SIZE_TIP_TITLE"), body = _text("SIZE_TIP_RESET"), anchor = "ANCHOR_TOP" } end

local function _makeStep(parent, direction)
    local button = CreateFrame("Button", nil, parent)
    button:SetSize(SIZE.STEP_W, SIZE.H)
    button:SetMotionScriptsWhileDisabled(true)   -- a grey one still says why
    button._direction = direction
    button:SetScript("OnClick", function() WindowSize.Step(direction) end)
    HDG.Theme:Register(button, "SizeStep", { isPlus = direction == "inc" })
    button:HookScript("OnEnter", function() HDG.Theme:SetState(button, { over = true }) end)
    button:HookScript("OnLeave", function() HDG.Theme:SetState(button, { over = false }) end)
    HDG.TooltipEngine:Attach(button, _tip)
    return button
end
local function _makeShare(parent, font)
    local button = CreateFrame("Button", nil, parent)
    button:SetSize(SIZE.SHARE_W, SIZE.H)
    button._textFs = HDG.UI.RowText(button, font, "BarText", "CENTER")
    button._textFs:SetPoint("CENTER")
    button:SetScript("OnClick", function() CH.Mechanics.DispatchNamed("CONFIG_SET", { key = "scale", value = 1 }) end)
    HDG.TooltipEngine:Attach(button, _shareTip)
    return button
end

-- From the right: +, the share, -, the word, and a rule between it and the house's level.
local function _build(parent, spec)
    local frame = CreateFrame("Frame", nil, parent)
    frame._inc = _makeStep(frame, "inc")
    frame._inc:SetPoint("RIGHT")
    frame._share = _makeShare(frame, spec.font)
    frame._share:SetPoint("RIGHT", frame._inc, "LEFT", -GAP.button, 0)
    frame._dec = _makeStep(frame, "dec")
    frame._dec:SetPoint("RIGHT", frame._share, "LEFT", -GAP.button, 0)
    frame._wordFs = HDG.UI.RowText(frame, spec.font, "BarText", "RIGHT")
    frame._wordFs:SetPoint("RIGHT", frame._dec, "LEFT", -GAP.word, 0)
    local rule = frame:CreateTexture(nil, "ARTWORK")
    rule:SetHeight(RULE_H)
    HDG.Plate.Down(rule, 1)
    rule:SetPoint("RIGHT", frame._wordFs, "LEFT", -GAP.rule, 0)
    HDG.Theme:Register(rule, "BarRule")
    return frame
end
local FIXED_W = 2 * SIZE.STEP_W + SIZE.SHARE_W + 2 * GAP.button + GAP.word + GAP.rule + 1 + GAP.rule

local function _push(frame, values)
    frame._wordFs:SetText(values.size.word)
    frame._share._textFs:SetText(values.size.share)
    frame._intrinsicWidth = math.ceil(frame._wordFs:GetUnboundedStringWidth()) + FIXED_W
end

HDG.WidgetTypes:Register("windowSize", {
    build = _build,
    dispatch = { fields = { "size" }, push = _push },
    skin = "Bare",
    requiresFont = function() return true end,
    specFields = { "font" },
})

-- ===== The controller ========================================================

-- Runs on every pass: paints only when it changes.
local function _allow(button)
    local isOn = WindowSize.CanStep(button._direction)
    if button:IsEnabled() == isOn then return end
    button:SetEnabled(isOn)
    HDG.Theme:SetState(button, { isOff = not isOn })
end

local Controller = {}
function Controller:Wire() end   -- its parts are wired as they are made
function Controller:Refresh(rootFrame)
    local control = HDG.UI.W(rootFrame, "status.windowSize")
    _allow(control._dec)
    _allow(control._inc)
end
HDG.Controllers:Register("windowSize", Controller)
