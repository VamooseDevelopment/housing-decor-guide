-- HDG.UI Components
--
-- The curated palette of standard UI elements. Two responsibilities, kept in
-- one file per element so they always change together:
--
--   1. Constructor (HDG.UI:Button, :EditBox, :ScrollBox, ...) -- WoW-aware
--      build of the widget with theme registration and sane defaults.
--   2. HDG.WidgetTypes:Register("kind", { build, skin, dispatch, ... }) --
--      closed-taxonomy registration; Layout:BuildAll routes by spec.kind.
--
-- Build the addon around this standard. The bar for adding a new component
-- is high: prefer extending an existing one (more spec fields) over a new
-- kind. New kinds should represent a genuinely new visual / interactive
-- shape, not a configuration of an existing one.

HDG = HDG or {}
HDG.UI = HDG.UI or {}

-- Log tag for optional Blizzard widget templates that vary by client build
-- (ModelSceneControlFrameTemplate etc.). Failures here are expected on
-- older/non-retail clients; logged at warn so we notice if they break on
-- retail too.
HDG.Log:RegisterTags({ ui_optional = { user = false, level = "warn" } })

local CreateScrollBoxListLinearView = _G.CreateScrollBoxListLinearView
local ScrollUtil = _G.ScrollUtil
local CreateDataProvider = _G.CreateDataProvider
local ScrollBoxConstants = _G.ScrollBoxConstants

local function SetDataProvider(scrollBox, provider, retainScroll)
    -- The headless test mock doesn't implement SetDataProvider; the else-branch
    -- stashes the provider on the frame so tests read it back without mocking
    -- the full ScrollBox API. Production always has the method.
    if scrollBox.SetDataProvider then   -- exception(boundary): mock lacks this method (intentional dual path)
        scrollBox:SetDataProvider(provider, retainScroll)
    else
        scrollBox.provider = provider
        scrollBox.retainScroll = retainScroll
    end
end

-- ===== List data while the window is closed ==================================
-- A list keeps its data provider, and with it every item table, after its window
-- closes: Blizzard's per-row accessor closures share the view, so nothing frees
-- until the rows themselves are released (memory census 2026-10-19: 9.4 MB after
-- browsing). Removing the provider through the ScrollBox releases the rows;
-- clearing _sameItems' record makes the next push refill the list, which then
-- scrolls back to where it was. Used by the list kinds' `release`.
function HDG.UI.ReleaseListData(widget, scrollBox)
    if not scrollBox:HasDataProvider() then return end
    widget._hdgrReleasedScroll = scrollBox:GetScrollPercentage()
    scrollBox:RemoveDataProvider()
    widget._hdgrLastItems = nil
end

-- After a refill, put a released list back at its scroll position.
function HDG.UI.RestoreListScroll(widget, scrollBox)
    local pct = widget._hdgrReleasedScroll
    if not pct then return end
    widget._hdgrReleasedScroll = nil
    scrollBox:SetScrollPercentage(pct, ScrollBoxConstants.NoScrollInterpolation)
end

-- Apply a Theme font role to a widget. Errors loudly if role is missing.
-- No-ops when SetFontObject is absent (test mock; production always has it).
local function applyFontRole(widget, role)
    if not widget then return end
    if not role then
        error("applyFontRole: font role is required (validator should have caught this)", 2)
    end
    local fo = HDG.Theme:GetFont(role)
    if not fo then
        error(("applyFontRole: unknown font role %q"):format(tostring(role)), 2)
    end
    if widget.SetFontObject and type(fo) == "table" and fo.GetFont then
        widget:SetFontObject(fo)
    elseif widget.SetFont and type(fo) == "table" and fo.file then
        widget:SetFont(fo.file, fo.size, fo.flags or "")
    end
end
HDG.UI.applyFontRole = applyFontRole

-- A font-face change re-renders text in place through the shared font objects,
-- but auto-sized widgets measured their text once (at build, or when their
-- binding last pushed), so labels overflowed their slots until /reload.
-- Re-measure every widget of one window that measures itself, before Theme's
-- re-layout of it.
function HDG.UI.RefreshIntrinsicWidths(root)
    if not root then return end  -- exception(nullable): the main window is built on first open
    for _, widget in pairs(root.widgets) do
        -- exception(false-positive): heterogeneous widget walk -- RefreshIntrinsicWidth marks the kinds that measure text
        if widget.RefreshIntrinsicWidth then widget:RefreshIntrinsicWidth() end
    end
end

-- A texture's colour from a theme token: the ToneTexture skinner reads the token stamped
-- on it, so a scheme switch re-tints it. The texture itself is white (an atlas, or
-- SetColorTexture(1, 1, 1, 1)).
function HDG.UI.ToneTexture(tex, token)
    tex._hdgrToneToken = token
    HDG.Theme:Register(tex, "ToneTexture")
end

-- Tertiary inline row button (32x18) for per-row shortcuts (Wpt / Map).
-- Atlas skinner doesn't paint hover for tertiary variant, so hover is inline.
function HDG.UI.RowButton(parent, text, w, h)
    local b = CreateFrame("Button", nil, parent, "BackdropTemplate")
    b:SetSize(w or 32, h or 18)
    b._hdgrVariant = "tertiary"
    local hover = b:CreateTexture(nil, "HIGHLIGHT")
    hover:SetAllPoints()
    local ac = HDG.Theme:GetColor("semantic.accent")
    hover:SetColorTexture(ac.r, ac.g, ac.b, 0.20)
    b._hoverTex = hover   -- the "Button" skinner re-tints this on scheme switch (Theme.lua)
    local label = b:CreateFontString(nil, "OVERLAY")   -- no role of its own: the Button role paints it
    HDG.UI.applyFontRole(label, "caption")
    label:SetJustifyH("CENTER")
    label:SetWordWrap(false)
    label:SetAllPoints()
    label:SetText(text)
    b:SetFontString(label)   -- register so b:SetText() re-labels (callers that set text post-create)
    HDG.Theme:Register(b, "Button")
    return b
end

-- Hand-built button chrome has no native disabled paint (no DisabledFontObject /
-- state texture swap) -- SetEnabled alone blocked clicks while the button still
-- LOOKED live (PTR 2026-07-13). Fade the whole button so disabled reads at a
-- glance. The ONE disabled look: bound buttons (dispatchButton) and row buttons.
-- A light theme draws its own greyed button instead (HDG.Plate.Grey).
HDG.UI.DISABLED_ALPHA = 0.45
function HDG.UI.SetEnabledLook(b, on)
    -- A disabled button gets no OnEnter otherwise, and its tooltip is the
    -- only place that says WHY it is greyed (the layout engine does the same
    -- for its own buttons).
    b:SetMotionScriptsWhileDisabled(true)
    b:SetEnabled(on)
    HDG.Plate.Grey(b, not on)
end

-- Apply a theme color to a texture's vertex tint. No-op if SetVertexColor is absent or color is nil.
function HDG.UI._TintTexture(texture, color, alpha)
    if not (texture and texture.SetVertexColor and color) then return end
    texture:SetVertexColor(color.r, color.g, color.b, alpha or color.a or 1)
end

local function applyFontToFS(fs, role)
    applyFontRole(fs, role)
end

-- ===== Binding-dispatcher primitives ======================================

-- Tostring-coerced (for SetText / SetChipText / SetLabel etc.).
local function _applyBoundString(widget, value, methodName)
    if value == nil or not widget[methodName] then return end
    widget[methodName](widget, tostring(value))
end

-- Boolean-coerced (for SetEnabled / SetActive that want strict true/false).
local function _applyBoundBool(widget, value, methodName)
    if value == nil or not widget[methodName] then return end
    widget[methodName](widget, value and true or false)
end

-- ===== dispatchText helpers ===============================================

-- GetUnboundedStringWidthForText (verified 12.0.5) measures against the FS's font
-- without SetText or render -- correct on hidden/never-rendered FontStrings.
-- Plain GetUnboundedStringWidth() returns 0 until the FS has drawn once.
-- Both are pure reads; Layout stays the sole writer of geometry.
local function _naturalTextWidth(fs, text)
    if not (fs and fs.GetUnboundedStringWidthForText) then return 0 end   -- exception(boundary): headless mock only
    return fs:GetUnboundedStringWidthForText(text or "")
end

local function _updateLabelIntrinsicWidth(widget)
    if not widget.GetUnboundedStringWidth then return end
    local w = _naturalTextWidth(widget, widget.GetText and widget:GetText())
    -- Stamp ALWAYS, incl. 0 for empty text. Leaving a nil/stale intrinsic when a
    -- label empties makes its "auto" slot fall back to "fill" (getAlong) -- a
    -- phantom flex track that splits slack with real fills (e.g. an emptied
    -- expansion badge stealing half the header and parking the milestone at
    -- panel-center). 0 collapses the slot so sibling fills get the full width.
    widget._intrinsicWidth = (w > 0) and (math.ceil(w) + 4) or 0
end

-- Flag when bound text grows past the allocated slot. DEBUG-level (trace-gated):
-- routes to the Debug tab + `/hdgr trace layout` only, NEVER end-user chat. A
-- hot-path Log:Warn here always-printed and spammed testers (2026-06-05) -- this
-- is developer layout instrumentation, not a user-actionable warning.
-- Skipped for wrap-enabled labels (no-wrap width would false-fire) and
-- elastic-width labels ("auto"/"content" slots resize on next LAYOUT pass).
-- Fixed / fill / nil slots are checked -- they won't grow to rescue overruns.
local function _warnLabelOverflow(widget, text)
    if not widget._intrinsicWidth then return end  -- nothing measured
    if widget._hdgrWrap or widget._hdgrTruncates then return end
    local specWidth = widget._hdgrSpecWidth
    if specWidth == "auto" or specWidth == "content" then return end
    local alloc = widget._lastRect and widget._lastRect.width
    if not (alloc and alloc > 0) then return end
    if widget._intrinsicWidth <= alloc + 2 then return end
    if widget._overflowWarnedAt == widget._intrinsicWidth then return end
    widget._overflowWarnedAt = widget._intrinsicWidth
    -- Name the exact widget (LayoutConfig id, stamped by BindingEngine) + its
    -- data binding so the warning points straight at the offending element +
    -- the selector field feeding it, not just the rendered text.
    local bindingSel = widget._hdgrBinding and widget._hdgrBinding.text
    HDG.Log:Debug("layout", string.format(
        "label text overflows allocated width: %dpx in %dpx slot -- widget %s%s -- %q",
        widget._intrinsicWidth, math.floor(alloc + 0.5),
        tostring(widget._hdgrId or "?"),
        (type(bindingSel) == "string") and (" <- " .. bindingSel) or "",
        tostring(text):sub(1, 60)))
end

local function dispatchText(widget, values)
    if values.text == nil or not widget.SetText then return end
    widget:SetText(tostring(values.text))
    _updateLabelIntrinsicWidth(widget)
    _warnLabelOverflow(widget, values.text)
end

local function dispatchButton(widget, values)
    if values.text ~= nil then
        if widget.RefreshIntrinsicWidth then  -- exception(boundary): RefreshIntrinsicWidth only on AutoSizeButton template; other button types lack it
            widget:SetText(tostring(values.text))
            widget:RefreshIntrinsicWidth()
        else
            _applyBoundString(widget, values.text, "SetText")
        end
    end
    if values.enabled ~= nil then
        _applyBoundBool(widget, values.enabled, "SetEnabled")
        HDG.Plate.Grey(widget, not values.enabled)
    end
    _applyBoundBool(widget, values.active,  "SetActive")
end

local function dispatchEditbox(widget, values)
    if values.enabled ~= nil then   -- exception(optional): only a box that can be out of use binds it
        widget:SetEnabled(values.enabled)
        widget:SetAlpha(values.enabled and 1 or HDG.UI.DISABLED_ALPHA)
    end
    if values.text == nil or not widget.SetText then return end
    if widget._hdgrTyping then return end   -- words on their way to the state (UI.WireSearch)
    -- Skip the SetText if the current widget text already matches the desired
    -- value -- prevents cursor resets and OnTextChanged loops when the user
    -- is mid-typing and a state notify fires.
    local current = widget.GetText and widget:GetText() or nil
    if current ~= tostring(values.text) then
        widget:SetText(tostring(values.text))
        if widget._hdgrPlaceholderRefresh then widget._hdgrPlaceholderRefresh() end
    end
end

local function dispatchStatCard(widget, values)
    _applyBoundString(widget, values.value, "SetValue")
    _applyBoundString(widget, values.label, "SetLabel")
end

-- Key-contract check: each item must produce a non-nil unique key (spec section 10).
local function _assertScrollboxKeyContract(widget, items, def)
    local seen = {}
    for i, ed in ipairs(items) do
        local k = def.key(ed, nil)  -- ctx nil today; reserved for future
        if k == nil then
            error(("scrollbox %s: row factory %q produced nil key at index %d"):format(
                tostring(widget.rowKind or "?"), tostring(widget.rowKind), i), 2)
        end
        if seen[k] then
            error(("scrollbox %s: key collision %q at index %d (also at index %d)"):format(
                tostring(widget.rowKind or "?"), tostring(k), i, seen[k]), 2)
        end
        seen[k] = i
    end
end

-- A list is re-pushed on every invalidation that touches its binding closure,
-- and on the OnShow re-push, whether or not its items changed -- and a memoized
-- selector hands back the SAME table on a hit. Rebuilding Blizzard's
-- DataProvider for an identical table released and re-acquired every visible
-- row for nothing (2026-09-13 allocation audit). Identity is the right test
-- for the data: a selector that changed its answer returns a new
-- table (purity), so a same-object push carries no new information. The
-- provider already holds a reference to the items table, so remembering it on
-- the widget retains nothing extra.
-- Same table but painted under an older scheme/font is NOT the same: rows bake
-- Theme colours (ColorCode) into their text at Configure, and a memoized list
-- selector hands back the same table across a scheme switch.
local function _sameItems(widget, items)
    local gen = HDG.Theme.paintGeneration
    if widget._hdgrLastItems == items and widget._hdgrLastPaintGen == gen then return true end
    widget._hdgrLastItems, widget._hdgrLastPaintGen = items, gen
    return false
end

local function dispatchScrollbox(widget, values)
    if values.items == nil or not widget.SetItems then return end
    if _sameItems(widget, values.items) then return end
    -- Key-contract check is debug-only: O(N) walk is meaningful at ~2000 items.
    local def = widget._hdgrRowDef
    if def and def.key then
        local cfg = HDG.Store:GetState().account.config
        if cfg and cfg.debug then
            _assertScrollboxKeyContract(widget, values.items, def)
        end
    end
    widget:SetItems(values.items, true)
end

-- Universal destroy: clears standard scripts + UnregisterAllEvents (per spec 3.6).
-- Theme registry uses weak keys; no manual unregister needed there.
local DESTROY_SCRIPTS = {
    "OnClick", "OnEnter", "OnLeave", "OnMouseDown", "OnMouseUp",
    "OnEnterPressed", "OnEscapePressed", "OnTabPressed", "OnChar",
    "OnTextChanged", "OnEditFocusGained", "OnEditFocusLost",
    "OnKeyDown", "OnKeyUp", "OnDragStart", "OnDragStop",
    "OnShow", "OnHide", "OnUpdate", "OnEvent",
}

function HDG.UI.DestroyWidget(widget)
    if not widget then return end
    -- Blizzard widget methods (SetScript / UnregisterAllEvents) are
    -- guaranteed-present on any widget that has them in its prototype;
    -- no pcall needed. Fail loud if a non-widget table gets passed.
    if widget.SetScript then  -- exception(false-positive): Frame always has SetScript; mock-fidelity guard against partial test widgets
        for _, ev in ipairs(DESTROY_SCRIPTS) do
            widget:SetScript(ev, nil)
        end
    end
    if widget.UnregisterAllEvents then widget:UnregisterAllEvents() end  -- exception(false-positive): Frame always has UnregisterAllEvents; mock-fidelity guard
end

local destroyWidget = HDG.UI.DestroyWidget

-- ===== Frame: bare-minimum primitive (used as a fallback container) =====

function HDG.UI:Frame(parent)
    return CreateFrame("Frame", nil, parent, "BackdropTemplate")
end


-- ===== Spacer: invisible flex Frame =====

function HDG.UI:Spacer(parent)
    return CreateFrame("Frame", nil, parent)
end

HDG.WidgetTypes:Register("spacer", {
    build = function(parent, _spec) return HDG.UI:Spacer(parent) end,
    specFields = {},                   -- pure layout filler
})

-- ===== Label: regular text FontString =====

function HDG.UI:Label(parent, text, font, justifyH, optsTable)
    if not parent or not parent.CreateFontString then return nil end
    local fs = parent:CreateFontString(nil, "OVERLAY")
    -- Font MUST be set before SetText (no inheritsFrom -> "Font not set" error otherwise).
    applyFontToFS(fs, font)
    fs:SetText(text or "")
    fs:SetJustifyH(justifyH or "LEFT")

    local opts = optsTable or {}
    -- `role` names a Theme text role directly (Text/TextDim/TextHeading/...);
    -- Theme:Register loud-warns if the role doesn't exist. No-role -> Text.
    local role = opts.role or "Text"   -- exception(optional): spec.role optional, label defaults to Text

    -- TextDim implies TOP justify (multi-line descriptions) unless overridden.
    local justifyV = opts.justifyV
    if justifyV == nil and role == "TextDim" and fs.SetJustifyV then justifyV = "TOP" end
    if justifyV and fs.SetJustifyV then fs:SetJustifyV(justifyV) end
    if opts.wrap and fs.SetWordWrap then
        fs:SetWordWrap(true)
        fs._hdgrWrap = true   -- dispatchText skips overflow detection on wrap-enabled labels.
    elseif opts.wrap == false and fs.SetWordWrap then
        -- One line, cut with "..." at the slot edge. Cutting is the point, so the
        -- overflow warning stays quiet too.
        fs:SetWordWrap(false)
        fs._hdgrTruncates = true
    end

    HDG.Theme:Register(fs, role)
    fs.RefreshIntrinsicWidth = _updateLabelIntrinsicWidth   -- re-measured on a font-face change
    fs:RefreshIntrinsicWidth()   -- seed _intrinsicWidth for "auto" layout sizing
    return fs
end

-- `skin` omitted: label names its Theme role directly via spec.role at build time;
-- statCard owns two FontStrings with independent roles. Theme:Register on each.
HDG.WidgetTypes:Register("label", {
    build = function(parent, spec)
        local fs = HDG.UI:Label(parent, spec.text or "", spec.font, spec.justifyH, {
            role     = spec.role,
            wrap     = spec.wrap,
            justifyV = spec.justifyV,
        })
        -- Stash the spec.width so dispatchText can distinguish a FIXED slot
        -- (number -> warn loud on overflow) from an auto/fill slot (skip the
        -- overflow check -- the BIND -> LAYOUT pipeline will resize the slot
        -- on the next pass using the freshly-stamped _intrinsicWidth).
        if fs then fs._hdgrSpecWidth = spec.width end
        if spec.shrink then   -- exception(optional): most labels cut or wrap instead
            Mixin(fs, AutoScalingFontStringMixin)
            fs:SetMaxLines(1)
            fs:SetMinLineHeight(spec.shrink)
            fs.OnLayoutChanged = fs.ScaleTextToFit   -- the mixin fits new text; this fits a new width
        end
        if spec.spacing then fs:SetSpacing(spec.spacing) end   -- exception(optional): room between lines, where each says a thing of its own
        return fs
    end,
    dispatch = { fields = { "text" }, push = dispatchText },
    -- shrink: one line, drawn smaller when it does not fit, down to this height
    specFields = { "text", "font", "justifyH", "justifyV", "wrap", "role", "shrink", "spacing" },
})

-- ===== Divider: 1px horizontal hairline rule, theme-coloured ==============

function HDG.UI:Divider(parent)
    if not (parent and CreateFrame) then return nil end
    local frame = CreateFrame("Frame", nil, parent)
    frame:SetHeight(1)
    if frame.CreateTexture then  -- exception(false-positive): Frame always has CreateTexture; mock-fidelity guard
        local tex = frame:CreateTexture(nil, "ARTWORK")
        tex:SetPoint("TOPLEFT")
        tex:SetPoint("TOPRIGHT")
        HDG.Plate.Across(tex, 1)
        -- Register with Theme.Skinners.Divider so theme repaints flow through.
        HDG.Theme:Register(tex, "Divider")
    end
    return frame
end

HDG.WidgetTypes:Register("divider", {
    build = function(parent, _spec) return HDG.UI:Divider(parent) end,
    skin  = "Divider",
    specFields = {},                   -- pure separator; nothing kind-specific
})

-- ===== ProgressBar: thin horizontal coverage indicator ====================
-- SetProgress(p) accepts 0..1 (clamped); binding pushes `progress` updates. SetVariant(state)
-- repaints the fill as ProgressBarFill's state ({ variant }); a caller passes a shared state
-- table, not one per paint. Without it the fill is the historical success green.
-- troughRole (optional): the Theme role of the empty share. The default, InsetBg, is the
-- sunken surface's own colour, so on an inset list it cannot be seen and a part-filled
-- bar reads as a short one; a bar there passes "ProgressBarTrack".
local function _barSetVariant(self, state)
    HDG.Theme:Register(self._hdgrBarFill, "ProgressBarFill", state)
end

function HDG.UI:ProgressBar(parent, troughRole)
    if not (parent and CreateFrame) then return nil end
    local frame = CreateFrame("Frame", nil, parent)
    if frame.CreateTexture then  -- exception(false-positive): Frame always has CreateTexture; mock-fidelity guard
        local trough = frame:CreateTexture(nil, "BACKGROUND")
        trough:SetAllPoints()
        HDG.Theme:Register(trough, troughRole or "InsetBg")   -- exception(optional): troughRole is the caller's choice; absent = the sunken trough
        frame._hdgrBarTrough = trough

        local fill = frame:CreateTexture(nil, "ARTWORK")
        if fill.SetPoint then  -- exception(false-positive): Texture always has SetPoint; mock-fidelity guard
            fill:SetPoint("TOPLEFT", 0, 0)
            fill:SetPoint("BOTTOMLEFT", 0, 0)
        end
        HDG.Theme:Register(fill, "ProgressBarFill")
        frame._hdgrBarFill = fill
    end
    function frame:SetProgress(p)
        if type(p) ~= "number" then p = 0 end
        if p < 0 then p = 0 elseif p > 1 then p = 1 end
        self._hdgrProgress = p
        local w = self:GetWidth() or 0  -- exception(boundary): frame geometry nil before first layout
        if self._hdgrBarFill and self._hdgrBarFill.SetWidth then
            self._hdgrBarFill:SetWidth(math.max(1, w * p))
        end
    end
    frame.SetVariant = _barSetVariant
    frame:SetScript("OnSizeChanged", function(self)
        if self._hdgrProgress then self:SetProgress(self._hdgrProgress) end
    end)
    return frame
end

HDG.WidgetTypes:Register("progressbar", {
    build = function(parent, _spec) return HDG.UI:ProgressBar(parent) end,
    dispatch = {
        fields = { "progress", "variant" },
        push   = function(widget, updates)
            if updates.progress ~= nil and widget.SetProgress then
                widget:SetProgress(updates.progress)
            end
            if updates.variant then widget:SetVariant({ variant = updates.variant }) end   -- exception(optional): most bars are always the success green
        end,
    },
    -- font: declarative no-op for the progress bar -- it has no text region,
    -- but Curator surfaces declare `font = "caption"` alongside their other
    -- widgets for consistency. Accepted + ignored.
    specFields = { "font" },
})

-- ===== BusyDots: three accent dots pulsing in turn, centred in the widget =====
-- "Still working": Aegis's busy-card dots (Aegis UI/Framework.lua BusyPanel),
-- same timing. WoW stops OnUpdate on a hidden frame, so they cost nothing while
-- hidden and there is no ticker to cancel.
local BUSY_DOT, BUSY_PITCH, BUSY_PERIOD, BUSY_STAGGER = 6, 12, 1.1, 0.22

-- A triangle wave per dot, each a stagger behind the last, never fully out.
local function _busyDotAlpha(t, i)
    local p   = (t / BUSY_PERIOD + (i - 1) * BUSY_STAGGER) % 1
    local tri = (p < 0.5) and (p * 2) or (2 - p * 2)
    return 0.25 + 0.75 * tri
end

function HDG.UI:BusyDots(parent)
    local frame = CreateFrame("Frame", nil, parent)
    local dots = {}
    for i = 1, 3 do
        local d = frame:CreateTexture(nil, "ARTWORK")
        d:SetSize(BUSY_DOT, BUSY_DOT)
        d:SetPoint("CENTER", frame, "CENTER", (i - 2) * BUSY_PITCH, 0)
        HDG.Theme:Register(d, "AccentBar")
        dots[i] = d
    end
    frame._hdgrBusyT = 0
    frame:SetScript("OnUpdate", function(self, elapsed)
        self._hdgrBusyT = self._hdgrBusyT + elapsed
        for i, d in ipairs(dots) do d:SetAlpha(_busyDotAlpha(self._hdgrBusyT, i)) end
    end)
    frame._hdgrBusyDots = dots
    return frame
end

-- ===== LinkRow: 24x24 icon (atlas > fileID) + optional label + read-only URL EditBox ====
-- HighlightText on focus for one-click select-all.

function HDG.UI:LinkRow(parent, spec)
    if not (parent and CreateFrame) then return nil end
    local frame = CreateFrame("Frame", nil, parent)
    frame:SetHeight(spec.height or 28)  -- exception(optional): spec field default (validator-guarded)

    -- Icon: 24x24. Atlas (Blizzard atlas name) takes priority over fileID.
    local icon = frame:CreateTexture(nil, "ARTWORK")
    icon:SetSize(24, 24)
    icon:SetPoint("LEFT", frame, "LEFT", 0, 0)
    if spec.iconAtlas and icon.SetAtlas then
        icon:SetAtlas(spec.iconAtlas, false)
    elseif spec.icon and icon.SetTexture then
        icon:SetTexture(spec.icon)
    end
    frame.icon = icon

    -- Optional label fontstring above the editbox (small/dim text).
    local labelFS
    if spec.label and spec.label ~= "" then
        labelFS = frame:CreateFontString(nil, "OVERLAY")
        labelFS:SetPoint("BOTTOMLEFT", icon, "TOPRIGHT", 8, -22)
        applyFontRole(labelFS, "small")
        labelFS:SetText(spec.label)
        -- Registered, not coloured once: a one-off colour kept the old scheme's
        -- grey after a scheme switch.
        HDG.Theme:Register(labelFS, "TextDim")
        frame.label = labelFS
    end

    -- URL EditBox: read-only via OnTextChanged restore. HighlightText on focus
    -- so user gets one-click select-all for Ctrl+C.
    local urlText = spec.url or ""
    local edit = CreateFrame("EditBox", nil, frame, "BackdropTemplate")
    edit:SetHeight(20)
    edit:SetPoint("LEFT", icon, "RIGHT", 8, 0)
    edit:SetPoint("RIGHT", frame, "RIGHT", -8, 0)
    edit:SetAutoFocus(false)
    edit:SetText(urlText)
    edit:SetCursorPosition(0)
    edit:SetTextInsets(6, 6, 0, 0)
    applyFontRole(edit, spec.font or "body")
    edit:SetScript("OnEditFocusGained", function(self) self:HighlightText() end)
    edit:SetScript("OnEscapePressed",  function(self) self:ClearFocus() end)
    edit:SetScript("OnEnterPressed",   function(self) self:ClearFocus() end)
    edit:SetScript("OnTextChanged", function(self)
        if self:GetText() ~= urlText then
            self:SetText(urlText)
            self:SetCursorPosition(0)
        end
    end)
    frame.editbox = edit

    -- Theme-paint the EditBox via the LinkRow skin role.
    HDG.Theme:Register(edit, "LinkRow")

    -- Dynamic setters: binding can drive url/label/icon per-selection.
    -- SetLinkURL must update urlText or the read-only restore reverts it.
    function frame:SetLinkURL(url)
        urlText = url or ""
        edit:SetText(urlText)
        edit:SetCursorPosition(0)
    end
    function frame:SetLinkLabel(text)
        if labelFS then labelFS:SetText(text or "") end
    end
    function frame:SetLinkIcon(path)
        if path and path ~= "" then icon:SetTexture(path) else icon:SetTexture(nil) end
    end

    return frame
end

-- Partial binding: act only on the fields actually bound (icon/label may stay
-- static while url is data-driven).
local function dispatchLinkRow(widget, values)
    if values.url   ~= nil and widget.SetLinkURL   then widget:SetLinkURL(values.url)     end
    if values.label ~= nil and widget.SetLinkLabel then widget:SetLinkLabel(values.label) end
    if values.icon  ~= nil and widget.SetLinkIcon  then widget:SetLinkIcon(values.icon)   end
end

HDG.WidgetTypes:Register("linkRow", {
    build = function(parent, spec) return HDG.UI:LinkRow(parent, spec) end,
    dispatch = { fields = { "url", "label", "icon" }, push = dispatchLinkRow },
    specFields = { "icon", "iconAtlas", "label", "url", "font", "height" },
})

-- ===== Atlas: Frame with a single Texture set to a Blizzard atlas =====

function HDG.UI:Atlas(parent, atlasName, texturePath)
    local frame = CreateFrame("Frame", nil, parent)
    if frame.CreateTexture then  -- exception(false-positive): Frame always has CreateTexture; mock-fidelity guard
        local tex = frame:CreateTexture(nil, "ARTWORK")
        tex:SetAllPoints()
        if tex.SetAtlas and atlasName then
            HDG.UI.WarnIfBadAtlas(atlasName)
            tex:SetAtlas(atlasName, false)
        elseif tex.SetTexture and texturePath then
            tex:SetTexture(texturePath)
        end
        frame.texture = tex
    end
    return frame
end

-- Dark backdrop: one stretched copy of the abstract-waves texture, darkened via vertex
-- multiply (scheme-invariant). Tiling creates hard seams; one stretched copy is correct.
function HDG.UI:ModelBackdrop(parent, sublayer)
    local tex = parent:CreateTexture(nil, "BACKGROUND", nil, sublayer or 0)
    tex:SetAllPoints()  -- one copy, stretched to fill (default texcoord 0,1,0,1)
    tex:SetTexture("Interface\\AddOns\\HousingDecorGuide\\textures\\model_bg_tile")
    tex:SetVertexColor(0.45, 0.45, 0.45, 1)  -- darken pass (VDS-style); tune brightness here
    return tex
end

HDG.WidgetTypes:Register("atlas", {
    specFields = { "atlas", "texture", "tone" },
    build = function(parent, spec)
        local frame = HDG.UI:Atlas(parent, spec.atlas, spec.texture)
        -- Optional tone: tint a white atlas (e.g. the PlayerPartyBlip state dot)
        -- to a scheme token. Scheme-switch-safe via the ToneTexture skinner,
        -- which reads the token stamped on the texture.
        if spec.tone then HDG.UI.ToneTexture(frame.texture, spec.tone) end
        return frame
    end,
})

-- ===== iconToggle: bare atlas glyph, tinted full (active) vs dim (inactive) =====
-- The atlas IS the chrome. Click + tooltip are controller-wired.
local function dispatchIconToggle(widget, values)
    if values.active ~= nil then   -- partial binding: only act when `active` is bound
        widget:SetActive(values.active)
    end
end

local ICON_LABEL_GAP = 4
-- The word beside the glyph: part of the button, so a click on it counts, and
-- `width = "auto"` measures it.
local function _labelIconToggle(btn, spec)
    btn._glyphTex:ClearAllPoints()
    btn._glyphTex:SetSize(spec.size, spec.size)
    btn._glyphTex:SetPoint("LEFT")
    local label = btn:CreateFontString(nil, "OVERLAY")
    applyFontToFS(label, spec.font)
    HDG.Theme:Register(label, "Text")
    label:SetPoint("LEFT", btn._glyphTex, "RIGHT", ICON_LABEL_GAP, 0)
    label:SetText(spec.text)
    btn._label = label
    btn._intrinsicWidth = spec.size + ICON_LABEL_GAP + math.ceil(_naturalTextWidth(label, spec.text))
end

HDG.WidgetTypes:Register("iconToggle", {
    build = function(parent, spec)
        local btn = CreateFrame("Button", nil, parent)
        btn:SetSize(spec.size, spec.size)   -- size is a required iconToggle specField (every widget declares it); strict-read
        local tex = btn:CreateTexture(nil, "ARTWORK")
        tex:SetAllPoints()
        HDG.UI.WarnIfBadAtlas(spec.glyph)
        tex:SetAtlas(spec.glyph)
        btn._glyphTex = tex
        if spec.text then _labelIconToggle(btn, spec) end   -- exception(optional): text declared in iconToggle specFields; absent = the glyph alone
        -- dim (default ON): full color = active, dimmed = inactive.
        -- rotate (opt-in via rotateActive/rotateInactive): swaps glyph rotation.
        -- Keep button SQUARE when rotating, else 90deg turns skew the icon.
        local dim = spec.dimWhenInactive ~= false  -- exception(optional): dimWhenInactive declared in iconToggle specFields; validator catches typos; absent = default-on
        -- gray (opt-in): full color = active, gray = inactive.
        local gray = spec.grayWhenInactive == true  -- exception(optional): grayWhenInactive declared in iconToggle specFields; absent = off
        local rotA, rotI = spec.rotateActive, spec.rotateInactive
        function btn:SetActive(state)
            if gray then self._glyphTex:SetDesaturated(not state) end
            if dim then
                local v = state and 1 or 0.45   -- full = on, dim = off (HDG parity)
                self._glyphTex:SetVertexColor(v, v, v)
            end
            if (rotA ~= nil or rotI ~= nil) and self._glyphTex.SetRotation then
                self._glyphTex:SetRotation(state and (rotA or 0) or (rotI or 0))
            end
        end
        btn:SetActive(false)   -- inactive treatment until the active binding pushes the real value
        return btn
    end,
    dispatch = { fields = { "active" }, push = dispatchIconToggle },
    -- OnClick + the dynamic tooltip are attached by the owning controller.
    input = { events = { OnClick = true, OnEnter = true, OnLeave = true } },
    destroy = destroyWidget,
    requiresFont = function() return false end,
    specFields = { "glyph", "size", "text", "font", "dimWhenInactive", "grayWhenInactive", "rotateActive", "rotateInactive" },
})

-- ===== clickHints: housing-hotkey click glyphs + hover tooltip =====
-- Declare leftText/rightText/dragText (omit to hide). Drag shares the left-button glyph
-- (no separate drag icon on the housing-hotkey sheet).
local CLICKHINT_GLYPH = 16
local CLICKHINT_GAP   = 2

local function buildClickHints(parent, spec)
    local frame = CreateFrame("Frame", nil, parent)
    frame:SetHeight(spec.height)   -- strict: every clickHints widget declares height
    local count = 0
    local function addGlyph(atlas)
        local tex = frame:CreateTexture(nil, "ARTWORK")
        tex:SetAtlas(atlas, false)
        tex:SetSize(CLICKHINT_GLYPH, CLICKHINT_GLYPH)
        HDG.Theme:Register(tex, "MouseGlyph")
        tex:SetPoint("LEFT", frame, "LEFT", count * (CLICKHINT_GLYPH + CLICKHINT_GAP), 0)
        count = count + 1
    end
    -- Left button covers click, drag, AND shift-click (shift is a left-button modifier),
    -- so one leftclick glyph serves all three (shift-only hints still get a glyph).
    if spec.leftText or spec.dragText or spec.shiftText or spec.ctrlText then addGlyph("housing-hotkey-icon-leftclick")  end
    if spec.rightText                                    then addGlyph("housing-hotkey-icon-rightclick") end
    frame:SetWidth(math.max(1, count * CLICKHINT_GLYPH + math.max(0, count - 1) * CLICKHINT_GAP))

    -- Shared with row tooltips so wording never drifts. Shift is a keyboard
    -- modifier: it adds a tooltip line but no mouse glyph (handled above).
    local lines = HDG.TooltipEngine.ClickHintLines(spec)
    if spec.noteText  then lines[#lines + 1] = spec.noteText end   -- plain extra line (e.g. a button hint)
    HDG.TooltipEngine:Attach(frame, {
        title      = spec.title or "Mouse actions",
        extraLines = lines,
        anchor     = "ANCHOR_BOTTOMRIGHT",
    })
    return frame
end

HDG.WidgetTypes:Register("clickHints", {
    specFields = { "leftText", "rightText", "dragText", "shiftText", "ctrlText", "noteText", "title" },
    build = function(parent, spec) return buildClickHints(parent, spec) end,
})

-- Tertiary-button chrome: the shared build for every "common-button-tertiary"
-- widget (HDG.UI:Button / EnsureChipChrome / buildChipButton). Sets the 4 state
-- atlases + the _active*Atlas tags the Skinner reads, re-anchors the state
-- textures (some Blizzard builds default them to atlas-native size, clipping wide
-- buttons), and seeds a centered FontString (atlas buttons have no inherited Text
-- region). Returns the FontString so callers can apply their own font role / text.
local function _applyTertiaryButtonChrome(button)
    button:SetNormalAtlas("common-button-tertiary-normal")
    button:SetHighlightAtlas("common-button-tertiary-hover")
    button:SetPushedAtlas("common-button-tertiary-pressed")
    button:SetDisabledAtlas("common-button-tertiary-disabled")
    button._normalAtlas          = "common-button-tertiary-normal"
    button._activeNormalAtlas    = "common-button-tertiary-depressed-normal"
    button._highlightAtlas       = "common-button-tertiary-hover"
    button._activeHighlightAtlas = "common-button-tertiary-depressed-hover"
    for _, getter in ipairs({"GetNormalTexture", "GetHighlightTexture",
                             "GetPushedTexture", "GetDisabledTexture"}) do
        local t = button[getter] and button[getter](button)
        if t and t.ClearAllPoints and t.SetAllPoints then
            t:ClearAllPoints()
            t:SetAllPoints(button)
        end
    end
    -- y=1: atlas interior shades upward; nudge text to visual center.
    local fs = button:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    fs:SetPoint("CENTER", 0, 1)
    button:SetFontString(fs)
    return fs
end

-- `frameType`: "Button" unless named. The filter-menu dropdown builds the same
-- button on Blizzard's DropdownButton, which is a Button that opens a menu.
function HDG.UI:Button(parent, text, font, frameType)
    -- BlizzardUI (scheme.nativeButtons): build the NATIVE Blizzard button
    -- (UIPanelButtonTemplate), left unskinned -- the real Blizzard look the dark
    -- atlas only approximated. The Button Skinner no-ops on _hdgrNative, so Blizzard
    -- owns the art + font + state textures.
    local scheme = HDG.Theme.currentScheme
    if scheme and scheme.nativeButtons then   -- exception(nullable): currentScheme unset until Theme:Initialize (headless tests build first)
        local button = CreateFrame(frameType or "Button", nil, parent, "UIPanelButtonTemplate")   -- exception(optional): frameType optional, a plain Button by default
        button:SetSize(60, 22)  -- placeholder; layout supplies real width/height
        button._hdgrNative = true
        button:SetText(text or "")
        function button:SetState(updates) HDG.Theme:SetState(self, updates) end
        function button:SetActive(value) HDG.Theme:SetState(self, { active = value and true or false }) end
        button.RefreshIntrinsicWidth = function(btn)
            local fs = btn.GetFontString and btn:GetFontString()
            local w  = _naturalTextWidth(fs, btn.GetText and btn:GetText())
            if w > 0 then btn._intrinsicWidth = math.ceil(w) + 28 end
        end
        button:RefreshIntrinsicWidth()
        return button
    end
    -- common-button-tertiary: dark fill + white border (tints cleanly).
    -- Hand-built (no template) so the FontString + state textures stay under direct control.
    local button = CreateFrame(frameType or "Button", nil, parent)   -- exception(optional): frameType optional, a plain Button by default
    button:SetSize(60, 22)  -- placeholder; layout supplies real width/height
    _applyTertiaryButtonChrome(button)
    button:SetText(text or "")
    applyFontRole(button, font)
    function button:SetState(updates) HDG.Theme:SetState(self, updates) end
    function button:SetActive(value) HDG.Theme:SetState(self, { active = value and true or false }) end
    -- Intrinsic width = text width + ~28px chrome. layout reads _intrinsicWidth for "auto" spec.width.
    button.RefreshIntrinsicWidth = function(btn)
        local fs = (btn.GetFontString and btn:GetFontString()) or btn.Text
        local w = _naturalTextWidth(fs, btn.GetText and btn:GetText())
        if w > 0 then btn._intrinsicWidth = math.ceil(w) + 28 end
    end
    button:RefreshIntrinsicWidth()
    return button
end

-- The caret of a button that opens a menu, right of its words (spec.caret; HDG.Plate tints
-- the light themes' own).
local CARET_SIZE, CARET_INSET, CARET_ROOM = 10, 7, 12
local function _addCaret(button)
    button._caret = button:CreateTexture(nil, "OVERLAY")
    button._caret:SetSize(CARET_SIZE, CARET_SIZE)
    button._caret:SetPoint("RIGHT", -CARET_INSET, 0)
    HDG.Plate.SetCaret(button._caret)
    if button._hdgrNative then return end   -- its template places its words
    local words = button:GetFontString()
    words:ClearAllPoints()
    words:SetPoint("CENTER", -CARET_ROOM / 2, 1)
end

-- Bare atlas-glyph button: atlas IS the button (no nine-slice), crisp at small sizes.
-- Alpha lifts 0.7 -> 1.0 on hover.
function HDG.UI:AtlasButton(parent, atlas, size)
    local btn = CreateFrame("Button", nil, parent)
    btn:SetSize(size, size)
    local tex = btn:CreateTexture(nil, "ARTWORK")
    tex:SetAllPoints()
    tex:SetAtlas(atlas)
    tex:SetAlpha(0.7)
    btn._iconTex = tex
    btn:SetScript("OnEnter", function() tex:SetAlpha(1) end)
    btn:SetScript("OnLeave", function() tex:SetAlpha(0.7) end)
    return btn
end

-- Clip a square texture to a clean disc (CircleMaskScalable), hygiene A9.
function HDG.UI.CircleMask(tex)
    local mask = tex:GetParent():CreateMaskTexture()
    mask:SetAllPoints(tex)
    mask:SetAtlas("CircleMaskScalable")
    tex:AddMaskTexture(mask)
    return mask
end

-- ===== NameLink: make a row's FontString act like a hyperlink ===============
-- Overlay button sized to the painted text; hovering shows an accent underline
-- (+ the attached tooltip); clicking runs the per-paint onClick. The rest of
-- the row keeps its own OnClick (e.g. collapse), so the text is a link INSIDE
-- a still-clickable row. One link per text (a Shopping List item's name and its
-- needs line each have one), kept on the FontString. Pooled: call ShowNameLink
-- per paint, HideTextLink on reset.
function HDG.UI:ShowNameLink(row, nameFs, tooltipRecipe, onClick)
    local btn = nameFs._linkBtn
    if not btn then
        btn = CreateFrame("Button", nil, row)
        btn:SetPoint("TOPLEFT", nameFs, "TOPLEFT", 0, 2)
        btn:SetPoint("BOTTOMLEFT", nameFs, "BOTTOMLEFT", 0, -3)
        local ul = btn:CreateTexture(nil, "OVERLAY")
        HDG.Plate.Across(ul, 1)
        ul:SetPoint("BOTTOMLEFT", btn, "BOTTOMLEFT", 0, 1)
        ul:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", 0, 1)
        HDG.Theme:Register(ul, "AccentBar")
        ul:Hide()
        btn._ul = ul
        btn:SetScript("OnEnter", function(self) self._ul:Show() end)
        btn:SetScript("OnLeave", function(self) self._ul:Hide() end)
        btn:SetScript("OnClick", function(self) if self._onClick then self._onClick() end end)
        nameFs._linkBtn = btn
    end
    HDG.TooltipEngine:Attach(btn, tooltipRecipe)   -- per paint: a pooled row's link can turn from a vendor into an achievement
    btn._onClick = onClick
    -- Width = the painted text, capped to the FontString's region so a long
    -- name's link never spills over the right-side stats.
    local w = (nameFs.GetUnboundedStringWidth and nameFs:GetUnboundedStringWidth())  -- exception(boundary): natural width; GetStringWidth lies when truncated
        or nameFs:GetStringWidth() or 0
    local cap = nameFs:GetWidth()
    if cap and cap > 0 and w > cap then w = cap end  -- exception(boundary): frame geometry 0 before first layout
    btn:SetWidth(math.max(w, 1))
    btn:Show()
    return btn   -- the caller may stamp per-paint data its tooltip recipe reads (Zone Scanner's note)
end

function HDG.UI.HideTextLink(fs)
    if fs and fs._linkBtn then fs._linkBtn:Hide() end   -- exception(nullable): a row reset before its first paint; the link is built on the first one shown
end

-- Apply chip chrome to pooled/bare Button frames. Idempotent via _chipChromeBuilt.
function HDG.UI:EnsureChipChrome(chip)
    if chip._chipChromeBuilt then return end
    chip:EnableMouse(true)
    _applyTertiaryButtonChrome(chip)
    chip._chipChromeBuilt = true
end

-- ===== ChipButton: compact toggleable filter chip =========================
-- Built bare (no template) so font role applies directly and layout measures actual width.
local function buildChipButton(parent, text, font)
    -- Same tertiary atlas family as regular buttons, scaled down.
    -- No -depressed-small variant for active; Skinner's accent tint signals "on".
    local btn = CreateFrame("Button", nil, parent)
    btn:EnableMouse(true)
    btn:SetSize(60, 18)   -- placeholder; RefreshIntrinsicWidth computes real width
    local fs = _applyTertiaryButtonChrome(btn)
    if font then applyFontRole(fs, font) end
    if text then fs:SetText(text) end

    btn.RefreshIntrinsicWidth = function(b)
        local w = _naturalTextWidth(fs, fs.GetText and fs:GetText())
        if w > 0 then b._intrinsicWidth = math.ceil(w) + 12 end
    end
    btn:RefreshIntrinsicWidth()

    function btn:SetState(updates) HDG.Theme:SetState(self, updates) end
    function btn:SetActive(value) HDG.Theme:SetState(self, { active = value and true or false }) end

    return btn
end

-- ===== Dropdown: WowStyle1/Style2/Filter trigger backed by MenuUtil ==========
-- Self-wired via binding = { menu, current } + one of setTransient/setConfig/dispatch.
-- Menu items: { text, value } (radio default) + { kind="title"|"divider"|"checkbox" }.
-- See Reference/UI_HOW_TO.md s34 for the full spec.

-- The select shortcut of a dropdown or radioGroup spec: its fields, and what
-- each must name.
local ON_SELECT_FIELDS = {
    setTransient = { view = true, key = true },
    setConfig    = { key = true },
    dispatch     = { type = true, payloadKey = true },
}
local ON_SELECT_CHECKS = {
    setTransient = function(s)
        if type(s.view) ~= "string" or type(s.key) ~= "string" then
            return "setTransient requires { view = string, key = string }"
        end
    end,
    -- CONFIG_SET errors on a key the schema does not hold.
    setConfig = function(s)
        if type(s.key) ~= "string" then return "setConfig requires { key = string }" end
        if HDG.ConfigSchema.ScopeBy[s.key] == nil then
            return ("setConfig.key %q is not in HDG.ConfigSchema"):format(s.key)
        end
    end,
    dispatch = function(s)
        if type(s.type) ~= "string" or type(s.payloadKey) ~= "string" then
            return "dispatch requires { type = string, payloadKey = string }"
        end
        if not HDG.Constants.ACTIONS[s.type] then
            return ("dispatch.type %q is not in HDG.Constants.ACTIONS"):format(s.type)
        end
    end,
}

-- Exactly one shortcut, naming a real action or config key. Returns the problem
-- or nil: the build errors on it, and Layout:Validate (the kinds' checkSpec)
-- reports it before the tab is ever opened.
local function checkOnSelectSpec(spec)
    local named
    for field in pairs(ON_SELECT_FIELDS) do
        if spec[field] ~= nil then
            if named then return "exactly one of {setTransient, setConfig, dispatch} required" end
            named = field
        end
    end
    if not named then return "exactly one of {setTransient, setConfig, dispatch} required" end
    local shortcut = spec[named]
    if type(shortcut) ~= "table" then return ("%s must be a table"):format(named) end
    for k in pairs(shortcut) do
        if not ON_SELECT_FIELDS[named][k] then return ("%s has unknown field %q"):format(named, tostring(k)) end
    end
    return ON_SELECT_CHECKS[named](shortcut)
end

-- A selector a dropdown spec names outside its binding (a menu button's `rows`,
-- `ticks` and `counts`): the layout validator checks bindings, so these are
-- checked here. Returns the problem or nil.
local function _checkSelectorField(spec, field, required)
    local name = spec[field]
    if name == nil and not required then return nil end
    if type(name) ~= "string" then return ("%s must name a selector"):format(field) end
    if not HDG.Selectors:Has(name) then return ("%s names an unknown selector %q"):format(field, name) end
end

-- What a dropdown has to say about where its menu comes from.
--   variant "menu", multi   rows + ticks on the spec, binding = { count = <selector> }
--   variant "menu", rows    a menu of choices: rows + ticks, binding = { text = <selector> }
--   everything else         binding = { menu = <selector>, current = <selector> }
local function _checkDropdownSource(spec)
    local binding = spec.binding
    if spec.variant == "menu" and spec.multi then
        if type(binding) ~= "table" or type(binding.count) ~= "string" then
            return "a multi menu button requires binding = { count = <selector> }"
        end
        return _checkSelectorField(spec, "rows", true) or _checkSelectorField(spec, "ticks", true)
            or _checkSelectorField(spec, "counts", false)
    end
    if spec.variant == "menu" and spec.rows then
        if type(binding) ~= "table" or type(binding.text) ~= "string" then
            return "a menu button with rows requires binding = { text = <selector> }"
        end
        return _checkSelectorField(spec, "rows", true) or _checkSelectorField(spec, "ticks", true)
    end
    if type(binding) ~= "table" or type(binding.menu) ~= "string" or type(binding.current) ~= "string" then
        return "dropdown widget requires binding = { menu = <selector>, current = <selector> }"
    end
end

local function checkDropdownSpec(spec)
    return checkOnSelectSpec(spec) or _checkDropdownSource(spec)
end

local function buildDropdownOnSelect(spec)
    local problem = checkOnSelectSpec(spec)
    if problem then error("dropdown spec: " .. problem, 2) end
    if spec.setTransient then
        local view, key = spec.setTransient.view, spec.setTransient.key
        return function(value)
            HDG.ControllerHelpers.Mechanics.SetUITransientView(view, key, value)
        end
    end
    if spec.setConfig then
        local key = spec.setConfig.key
        local resolved = HDG.Constants.ACTIONS.CONFIG_SET
        return function(value)
            HDG.Store:Dispatch({
                type    = resolved,
                payload = { key = key, value = value },
            })
        end
    end
    local resolved   = HDG.Constants.ACTIONS[spec.dispatch.type]
    local payloadKey = spec.dispatch.payloadKey
    return function(value)
        HDG.Store:Dispatch({
            type    = resolved,
            payload = { [payloadKey] = value },
        })
    end
end

-- Cap visible rows. Longer lists get a native scrollbar via SetScrollMode.
local DROPDOWN_VISIBLE_ROWS = { menu = 30, other = 20 }   -- a menu button's hangs from the top of the window: 30 rows, the whole Source menu, still fit the screen
local DROPDOWN_ROW_EXTENT   = 20

-- An item's `right` text (a count, or a header's column name) sits in a right-aligned
-- column, Blizzard's Currency Transfer pattern (Blizzard_Menu/11_0_0_MenuImplementationGuide).
-- The menu gives every row its widest row's width, so a RIGHT anchor lines the column up.
-- The extent the initializer returns replaces the measured one, so it carries the whole row.
local DROPDOWN_RIGHT_GAP   = 16
local DROPDOWN_CHECK_GAP   = 7    -- Blizzard's checkbox-to-label gap (MenuVariants.CreateCheckbox)
local DROPDOWN_COUNT_FONT  = "GameFontDisable"
local DROPDOWN_HEADER_FONT = "GameFontNormalSmall"

-- `text`: the column's string, or a function read each time the row draws -- a
-- tick redraws every row of an open menu (MenuResponse.Refresh), so a live count
-- follows the ticks. A row that opens a submenu carries Blizzard's arrow at its
-- right edge; the column steps clear of it.
local DROPDOWN_SUBMENU_ARROW = 16
local function _attachRightColumn(desc, text, font, leadWidth)
    desc:AddInitializer(function(button, description)
        local arrow = description:CanOpenSubmenu() and DROPDOWN_SUBMENU_ARROW or 0
        local fs = button:AttachFontString()
        fs:SetFontObject(font)
        fs:SetHeight(DROPDOWN_ROW_EXTENT)
        fs:SetPoint("RIGHT", -arrow, 0)
        fs:SetJustifyH("RIGHT")
        fs:SetText(type(text) == "function" and text() or text)
        return leadWidth(button) + button.fontString:GetUnboundedStringWidth()
               + DROPDOWN_RIGHT_GAP + fs:GetUnboundedStringWidth() + arrow, DROPDOWN_ROW_EXTENT
    end)
end

local function _checkboxLead(button) return button.leftTexture1:GetWidth() + DROPDOWN_CHECK_GAP end

-- The count column on a context menu's tick row (UI.ShowMenu's `right`).
function HDG.UI.AttachMenuCount(desc, text)
    _attachRightColumn(desc, text, DROPDOWN_COUNT_FONT, _checkboxLead)
end
local function _titleLead() return 0 end

-- A colour square between a tick row's box and its label (the Decor tab's Colour
-- menu). Its width joins the row's lead, so the right column still clears the label.
local DROPDOWN_SWATCH     = 10
local DROPDOWN_SWATCH_GAP = 5
local function _swatchLead(button)
    return _checkboxLead(button) + DROPDOWN_SWATCH + DROPDOWN_SWATCH_GAP
end
local function _attachSwatch(desc, rgb)
    desc:AddInitializer(function(button)
        local sw = button:AttachTexture()
        sw:SetSize(DROPDOWN_SWATCH, DROPDOWN_SWATCH)
        sw:SetPoint("LEFT", button.leftTexture1, "RIGHT", DROPDOWN_CHECK_GAP, 0)
        sw:SetColorTexture(rgb[1], rgb[2], rgb[3], 1)   -- scheme-invariant: the colour the row names
        button.fontString:ClearAllPoints()
        button.fontString:SetPoint("LEFT", sw, "RIGHT", DROPDOWN_SWATCH_GAP, 1)
        return _swatchLead(button) + button.fontString:GetUnboundedStringWidth(), DROPDOWN_ROW_EXTENT
    end)
end

-- A title with a right column is a column header: both halves take the header font.
local function _addDropdownTitle(root, opt)
    local desc = root:CreateTitle(opt.text or "")
    if not opt.right then return end   -- exception(nullable): a plain title has no column
    desc:AddInitializer(function(button) button.fontString:SetFontObject(DROPDOWN_HEADER_FONT) end)
    _attachRightColumn(desc, opt.right, DROPDOWN_HEADER_FONT, _titleLead)
end

local _addDropdownItem   -- forward: a row's children are items too

-- The context every live read of an open menu passes. One table, not one per
-- read: Blizzard asks every row of a menu whether it is ticked after each click
-- (DropdownButton's SignalUpdate walks them all), and redraws every visible row.
local MENU_CTX = {}

-- A tick row's live count when the dropdown names a counts selector
-- ({ [value] = n }), read as the row draws.
local function _liveCount(menu, value)
    return tostring(HDG.Selectors:Call(menu.countsSelector, HDG.Store:GetState(), MENU_CTX)[value] or 0)   -- exception(nullable): no decor carries the value under the current filters
end

-- A tick row's right column: its own `right` text, else its live count.
local function _rightText(opt, menu)
    if opt.right then return opt.right end   -- exception(nullable): only counted menus carry a right column
    if not menu.countsSelector then return nil end   -- exception(optional): spec.counts optional, most menus count nothing
    local value = opt.value
    return function() return _liveCount(menu, value) end
end

-- The callbacks every plain tick row of one generated menu shares. Blizzard hands
-- a row's own value to both (isSelected(data), responder(data, ...)), so a menu
-- needs one pair, not a pair of closures per row -- the Type menu has some 200.
-- isSelected re-reads live state per poll (the menu stays open across toggles).
local function _sharedTickCallbacks(menu)
    local currentSelector = menu.currentSelector
    menu.isTicked = function(value)
        return HDG.Selectors:Call(currentSelector, HDG.Store:GetState(), MENU_CTX)[value] == true
    end
    -- The count column of every counted row that carries no square, as one
    -- initializer: it reads the row's value off its description.
    if menu.countsSelector then   -- exception(optional): spec.counts optional, most menus count nothing
        menu.drawCount = function(button, description)
            local arrow = description:CanOpenSubmenu() and DROPDOWN_SUBMENU_ARROW or 0
            local fs = button:AttachFontString()
            fs:SetFontObject(DROPDOWN_COUNT_FONT)
            fs:SetHeight(DROPDOWN_ROW_EXTENT)
            fs:SetPoint("RIGHT", -arrow, 0)
            fs:SetJustifyH("RIGHT")
            fs:SetText(_liveCount(menu, description:GetData()))
            return _checkboxLead(button) + button.fontString:GetUnboundedStringWidth()
                   + DROPDOWN_RIGHT_GAP + fs:GetUnboundedStringWidth() + arrow, DROPDOWN_ROW_EXTENT
        end
    end
end

-- The "All X" master row: ticked while the set is empty. Its own closure -- it
-- asks a different question from every other row.
local function _allIsTicked(menu)
    local currentSelector = menu.currentSelector
    return function()
        return next(HDG.Selectors:Call(currentSelector, HDG.Store:GetState(), MENU_CTX)) == nil
    end
end

-- `tip`: { title, body } shown on hover, for a row whose name needs explaining.
-- `children`: the rows of the submenu this row opens beside it -- a tick row that
-- is also a submenu is Blizzard's own case (Blizzard_Menu/Menu.lua AttributeRespond).
local function _addDropdownCheckbox(root, opt, menu)
    local isTicked = opt.isAll == true and _allIsTicked(menu) or menu.isTicked
    local desc = root:CreateCheckbox(opt.text or "", isTicked, menu.onSelect, opt.value)
    -- A plain counted row: the menu's shared count column, nothing made per row.
    if menu.drawCount and not (opt.right or opt.swatch or opt.tip) then
        desc:AddInitializer(menu.drawCount)
        return desc
    end
    if opt.swatch then _attachSwatch(desc, opt.swatch) end   -- exception(nullable): only colour rows carry a square
    if opt.tip then   -- exception(nullable): few rows need explaining
        local tip = opt.tip
        desc:SetTooltip(function(tooltip)
            GameTooltip_SetTitle(tooltip, tip.title)
            GameTooltip_AddNormalLine(tooltip, tip.body)
        end)
    end
    local right = _rightText(opt, menu)
    if right then
        _attachRightColumn(desc, right, DROPDOWN_COUNT_FONT, opt.swatch and _swatchLead or _checkboxLead)
    end
    return desc
end

-- A row that runs an action of its own and leaves the menu open (a menu's Clear row).
local function _addDropdownAction(root, opt)
    local action = HDG.Constants.ACTIONS[opt.action]
    if not action then error(("dropdown item: action %q is not in HDG.Constants.ACTIONS"):format(tostring(opt.action)), 2) end
    root:CreateButton(opt.text, function()
        HDG.Store:Dispatch({ type = action, payload = opt.payload })
        return MenuResponse.Refresh
    end)
end

local function _addChildren(desc, opt, menu)
    for _, child in ipairs(opt.children) do _addDropdownItem(desc, child, menu) end
end

-- Add one menu item. radio: compares against `current` snapshot (picking closes the menu).
_addDropdownItem = function(root, opt, menu)
    local kind = opt.kind or "radio"
    if kind == "divider" then
        root:CreateDivider()
    elseif kind == "title" then
        _addDropdownTitle(root, opt)
    elseif kind == "action" then
        _addDropdownAction(root, opt)
    elseif kind == "submenu" then
        _addChildren(root:CreateButton(opt.text), opt, menu)
    elseif kind == "checkbox" then
        local desc = _addDropdownCheckbox(root, opt, menu)
        if opt.children then _addChildren(desc, opt, menu) end   -- exception(nullable): most tick rows open nothing
    else  -- radio
        local value, current = opt.value, menu.current
        local desc = root:CreateRadio(opt.text or "",
            -- `ticks`: a menu can hold several sets of choices, one dot in each.
            menu.byTicks and menu.isTicked or function() return current == value end,
            function() menu.onSelect(value) end,
            value)
        if opt.right then HDG.UI.AttachMenuCount(desc, opt.right) end   -- exception(nullable): few radio menus count anything
    end
end

-- ===== Find box (spec.find) =================================================
-- A box at the top of a long menu that narrows its rows as you type. Every keystroke
-- fills the open menu again, which takes the box away and brings it back, so its text,
-- focus and cursor are put back as it draws. The text goes when the menu closes.
local FIND_HEIGHT, FIND_PAD = 24, 5

local function _refillOpenMenu(dd)
    RunNextFrame(function()   -- not from inside the box's own handler: the refill releases the box
        if dd:IsMenuOpen() then dd:GenerateMenu() end
    end)
end

-- The box's colors are set as it draws, never registered with the Theme: its textures are
-- Blizzard's, and go to other menus when this one closes.
local function _attachFill(row, sublevel, token)
    local tex, c = row:AttachTexture(), HDG.Theme:GetColor(token)
    tex:SetDrawLayer("BACKGROUND", sublevel)
    tex:SetColorTexture(c.r, c.g, c.b, c.a)
    return tex
end

local function _drawFindBox(row, dd, placeholder)
    _attachFill(row, 0, "border.default"):SetAllPoints()
    local fill = _attachFill(row, 1, "ondark.menu")
    local by = HDG.Plate.MenuPixels(1)
    fill:SetPoint("TOPLEFT", by, -by)
    fill:SetPoint("BOTTOMRIGHT", -by, by)
    local hint = row:AttachFontString()
    hint:SetFontObject("GameFontDisable")
    hint:SetPoint("LEFT", FIND_PAD, 0)
    hint:SetTextToFit(placeholder)
    hint:SetShown(dd._hdgrFind == "")
    local box = row:AttachFrame("EditBox")
    box:SetPoint("TOPLEFT", FIND_PAD, 0)
    box:SetPoint("BOTTOMRIGHT", -FIND_PAD, 0)
    box:SetAutoFocus(false)
    box:SetText(dd._hdgrFind)
    box:SetScript("OnEscapePressed", box.ClearFocus)
    box:SetScript("OnEnterPressed", box.ClearFocus)
    box:SetScript("OnTextChanged", function(self, userInput)
        if not userInput or self:GetText() == dd._hdgrFind then return end
        dd._hdgrFind = self:GetText()
        _refillOpenMenu(dd)
    end)
    if dd._hdgrFind ~= "" then
        box:SetFocus()
        box:SetCursorPosition(#dd._hdgrFind)
    end
    return dd._hdgrMenuWidth, FIND_HEIGHT
end

-- The rows a find box leaves: while it holds text, the tick rows whose name has it.
local function _foundRows(items, find)
    if find == "" then return items end
    local needle, out = find:lower(), {}
    for _, opt in ipairs(items) do
        if opt.kind == "checkbox" and opt.text:lower():find(needle, 1, true) then out[#out + 1] = opt end
    end
    return out
end

-- A menu's shape: rows side by side (`columns`), or one list that scrolls past a height.
-- Blizzard's grid and scroll modes do not mix, so a menu takes one of them.
local function _shapeMenu(root, spec, scroll)
    if spec.menuWidth then root:SetMinimumWidth(spec.menuWidth) end   -- exception(optional): menuWidth in the dropdown's specFields
    if spec.columns then
        root:SetGridMode(MenuConstants.VerticalGridDirection, spec.columns)
    elseif scroll then
        root:SetScrollMode(DROPDOWN_VISIBLE_ROWS[spec.variant == "menu" and "menu" or "other"] * DROPDOWN_ROW_EXTENT)
    end
end

-- SetupMenu generator closure. Reads fresh state inside the closure.
-- `scroll`: false leaves the menu unscrolled whatever its length (the Decor Type
-- menu: tick rows that open submenus, which we have not seen inside a scrolling menu).
-- A menu button names its rows and its tick set on the spec (`rows`, `ticks`)
-- rather than binding them: bound, every menu's rows would be built when the tab
-- opens and again on every change they read, for menus nobody opened.
local function buildDropdownGenerator(spec, onSelect)
    local menuSelector    = spec.rows  or spec.binding.menu      -- exception(optional): spec.rows is the menu button's; templates bind their menu
    local currentSelector = spec.ticks or spec.binding.current   -- exception(optional): spec.ticks is the menu button's; templates bind their current
    local scroll = spec.scroll ~= false   -- exception(optional): spec.scroll optional, menus scroll by default
    return function(owner, root)
        -- A menu button asks for its rows only when it opens (_setEmptyMenu).
        if owner._hdgrMenuEmpty then return end
        local state = HDG.Store:GetState()
        local items = HDG.Selectors:Call(menuSelector, state, {})
        local menu = {
            currentSelector = currentSelector,
            countsSelector  = spec.counts,
            onSelect        = onSelect,
            byTicks         = spec.ticks ~= nil,
            current         = HDG.Selectors:Call(currentSelector, state, {}),
        }
        _sharedTickCallbacks(menu)
        -- Before the items: a pixel cap on the height; a short list renders below it
        -- with no scrollbar.
        _shapeMenu(root, spec, scroll)
        if spec.find then   -- exception(optional): find in the dropdown's specFields
            root:CreateFrame():AddInitializer(function(row) return _drawFindBox(row, owner, owner._hdgrFindHint) end)
            items = _foundRows(items, owner._hdgrFind)
        end
        for _, opt in ipairs(items) do
            _addDropdownItem(root, opt, menu)
        end
    end
end

-- Default Style2: `common-dropdown-c-button` atlas + MenuStyle2 dark popup.
-- Has DropdownSelectionTextMixin so the trigger auto-renders from the
-- selected radio. Style1 = lighter chrome; Filter = filter-chip semantics
-- (no auto-render -- dispatchDropdown manually SetTexts the label).
local _DROPDOWN_VARIANT_TEMPLATES = {
    style2 = "WowStyle2DropdownTemplate",
    style1 = "WowStyle1DropdownTemplate",
    filter = "WowStyle1FilterDropdownTemplate",
}

-- Resolve variant string -> Blizzard template. Errors loudly on unknown
-- variant so typos surface at boot rather than silent fallback render.
local function _resolveDropdownTemplate(variant)
    local template = _DROPDOWN_VARIANT_TEMPLATES[variant]
    if not template then
        error(("dropdown: unknown variant %q (expected style2, style1, or filter)"):format(
            tostring(variant)), 3)
    end
    return template
end

-- Validate `spec.binding` shape. Errors loudly if the binding is missing
-- or malformed -- dropdowns require selector names for both the menu
-- contents and the current-value lookup.
local function _validateDropdownBinding(binding)
    if type(binding) ~= "table"
       or type(binding.menu) ~= "string"
       or type(binding.current) ~= "string" then
        error("dropdown widget requires binding = { menu = <selector>, current = <selector> }", 3)
    end
end

-- For style1/style2 dropdowns, attach a SelectionTranslator that prefixes
-- the auto-rendered selection text. Filter variant doesn't get this --
-- it manually SetTexts the label via dispatchDropdown.
-- SetSelectionTranslator's fn is called ONCE PER selected element with the single
-- element description (NOT an array) -- read its label via MenuUtil.GetElementText
-- (same accessor Blizzard's DefaultSelectionTranslator uses).
local function _attachDropdownSelectionPrefix(dd, prefix)
    if not (prefix and dd.SetSelectionTranslator) then return end
    dd:SetSelectionTranslator(function(selection)
        return prefix .. tostring(MenuUtil.GetElementText(selection) or "")
    end)
end

-- Strip a dim trailing description from the closed trigger. Menu rows bake the
-- description into the radio text as "label   |cXXXXXXXX desc|r"; the trigger
-- auto-renders that, which clutters the button. This translator drops everything
-- from the 2+space + color-code separator onward, so the trigger shows the label
-- alone while the open rows keep the description. (A label that is colored from
-- its START -- e.g. themeMenuItems' gold "Housing" -- has no leading double-space
-- before its |c, so it is left intact.)
local function _attachDropdownSuffixStrip(dd)
    if not dd.SetSelectionTranslator then return end
    dd:SetSelectionTranslator(function(selection)
        local label = MenuUtil.GetElementText(selection) or ""
        return (label:gsub("%s%s+|c.*$", ""))
    end)
end

-- ===== Menu button: HDG's own button that opens a dropdown menu ==============
-- variant = "menu". The Decor tab's filter strip holds twenty in two rows, and
-- Blizzard's dropdown templates carry their own art, 60px of text padding and no
-- sign of whether the menu holds a tick. This is HDG.UI:Button built on
-- Blizzard's bare DropdownButton:
--   multi   the menu's name and a caret; once the menu holds ticks, the active
--           fill and the tick count where the caret was. Its width comes from
--           the name alone, so a row of them does not shift as ticks come and go.
--   single  selectionPrefix + the picked row's text, at the width the layout gives.
-- Pressed while its menu is open.
local MENU_CARET_SIZE  = 8
local MENU_CARET_INSET = 5
local MENU_CARET_ROOM  = 14   -- the caret's (or the count's) share of the button's width
local MENU_BADGE       = 16   -- the count's badge: round7.png's own size, wider for two digits
local MENU_BADGE_PAD   = 8
local MENU_LABEL_PAD   = 14   -- the label's own padding, both sides together

local function _layoutMenuButton(dd)
    local caret = dd:CreateTexture(nil, "OVERLAY")
    caret:SetSize(MENU_CARET_SIZE, MENU_CARET_SIZE)
    caret:SetPoint("RIGHT", dd, "RIGHT", -MENU_CARET_INSET, 0)
    HDG.Plate.SetCaret(caret)
    dd._caret = caret
    local badge = dd:CreateTexture(nil, "OVERLAY", nil, 1)
    HDG.UI.RoundedFill(badge)
    badge:SetPoint("RIGHT", dd, "RIGHT", -MENU_CARET_INSET + 2, 0)
    badge:Hide()
    dd._badge = badge
    local count = dd:CreateFontString(nil, "OVERLAY", nil, 2)
    applyFontRole(count, "small")   -- its colour and the badge's: HDG.Plate.PaintBadge, by the Button role
    count:SetPoint("CENTER", badge, "CENTER", 0, 0)
    count:Hide()
    dd._count = count
    -- The label centres in what the caret leaves. A native (BlizzardUI scheme)
    -- button's label belongs to its template: left where it is.
    if not dd._hdgrNative then
        local fs = dd:GetFontString()
        fs:ClearAllPoints()
        fs:SetPoint("CENTER", dd, "CENTER", -MENU_CARET_ROOM / 2, 1)
    end
end

-- The caret, or how many ticks the button's menus hold.
local function _paintMenuCount(dd, n)
    dd._caret:SetShown(n == 0)
    dd._badge:SetShown(n > 0)
    dd._count:SetShown(n > 0)
    dd._count:SetText(n)
    if n > 0 then dd._badge:SetSize(math.max(MENU_BADGE, math.ceil(dd._count:GetStringWidth()) + MENU_BADGE_PAD), MENU_BADGE) end
end

-- A menu button's menu holds no rows until it is opened, and none again once it
-- closes. Blizzard keeps a generated menu's every row on the button (2.5 MB over
-- 22 dropdowns, memory census 2026-10-19), SetupMenu generates at once for a
-- shown button, and the Decor strip alone has twenty of these with some 600 rows
-- between them. The button's label is HDG's own, so nothing needs the rows
-- before the open: both calls below generate an EMPTY menu. OpenMenu always
-- generates again, with the rows.
local function _setEmptyMenu(dd, generate)
    dd._hdgrMenuEmpty = true
    generate(dd, dd._hdgrMenuGenerator)
    dd._hdgrMenuEmpty = nil
end
local function _setupMenu(dd, generator) dd:SetupMenu(generator) end
local function _regenerateMenu(dd) dd:GenerateMenu() end

local function buildMenuButton(parent, spec)
    local problem = _checkDropdownSource(spec)
    if problem then error("dropdown spec: " .. problem, 3) end
    local dd = HDG.UI:Button(parent, spec.placeholder, spec.font, "DropdownButton")
    dd._hdgrFind, dd._hdgrFindHint, dd._hdgrMenuWidth = "", spec.find, spec.menuWidth   -- exception(optional): find and menuWidth in the dropdown's specFields
    dd._hdgrVariant         = "tertiary"   -- the Button skinner's variant, not a dropdown template
    dd._hdgrMenuButton      = true
    dd.menuMixin            = HDG.MenuGround   -- DropdownButtonMixin:CreateDefaultRootMenuDescription reads it
    dd._hdgrMulti           = spec.multi == true
    dd._hdgrSelectionPrefix = spec.selectionPrefix
    dd._hdgrPlaceholder     = spec.placeholder
    _layoutMenuButton(dd)
    HDG.Theme:Register(dd, "Button", { active = false })
    if dd._hdgrMulti then
        dd.RefreshIntrinsicWidth = function(btn)
            local w = _naturalTextWidth(btn:GetFontString(), btn._hdgrPlaceholder)
            if w > 0 then btn._intrinsicWidth = math.ceil(w) + MENU_LABEL_PAD + MENU_CARET_ROOM end
        end
        dd:RefreshIntrinsicWidth()
    end
    if _G.DropdownButtonMixin then   -- exception(boundary): Blizzard's callback registry; the headless mock has no DropdownButtonMixin
        dd:RegisterCallback(_G.DropdownButtonMixin.Event.OnMenuOpen,  function(owner)
            owner:SetButtonState("PUSHED", true)
            HDG.Theme:SetState(owner, { open = true })
        end, dd)
        dd:RegisterCallback(_G.DropdownButtonMixin.Event.OnMenuClose, function(owner)
            owner:SetButtonState("NORMAL")
            HDG.Theme:SetState(owner, { open = false })
            owner._hdgrFind = ""
            _setEmptyMenu(owner, _regenerateMenu)   -- the closed menu's rows go
        end, dd)
    end
    dd._hdgrMenuGenerator = buildDropdownGenerator(spec, buildDropdownOnSelect(spec))
    dd._hdgrMenuReleased = true   -- born released, as buildDropdown: the first push sets the menu up
    return dd
end

local function buildDropdown(parent, spec)
    local variant  = spec.variant or "style2"
    if variant == "menu" then return buildMenuButton(parent, spec) end
    _validateDropdownBinding(spec.binding)
    local template = _resolveDropdownTemplate(variant)

    -- Multi-select (checkbox menu) requires the filter variant: its label is
    -- manually stamped (count-based), whereas style1/2 auto-render a single
    -- selection. Loud error on misuse per closed-schema discipline.
    if spec.multi and variant ~= "filter" then
        error("dropdown spec: multi = true requires variant = \"filter\"", 2)
    end

    local dd = CreateFrame("DropdownButton", nil, parent, template)
    dd._hdgrVariant         = variant
    dd._hdgrMulti           = spec.multi == true
    dd._hdgrSelectionPrefix = spec.selectionPrefix
    dd._hdgrPlaceholder     = spec.placeholder or ""
    if variant == "style2" then HDG.Theme:Register(dd, "TemplateMenu") end   -- the only template a screen uses; the role knows its parts

    -- Placeholder + selection rendering split per template:
    --   filter:           DropdownTextMixin only; dispatchDropdown resolves
    --                     the label from the menu items each push.
    --   style2 / style1:  DropdownSelectionTextMixin auto-renders;
    --                     SetDefaultText is the no-selection fallback;
    --                     selectionPrefix wraps via SetSelectionTranslator.
    if variant == "filter" then
        dd:SetText(dd._hdgrPlaceholder)
    else
        dd:SetDefaultText(dd._hdgrPlaceholder)
        _attachDropdownSelectionPrefix(dd, spec.selectionPrefix)
        if spec.selectionStripSuffix and not spec.selectionPrefix then
            _attachDropdownSuffixStrip(dd)
        end
    end

    if spec.minWidth then dd.resizeToTextMinWidth = spec.minWidth end
    if spec.height and dd.SetHeight then dd:SetHeight(spec.height) end

    -- width="auto" dropdowns: the filter/style template auto-sizes its own
    -- width to the selection text (resizeToTextMinWidth), so a fixed declared
    -- width under-reports the real render and the NEXT widget in a horizontal
    -- section overlaps it. Report the live width as _intrinsicWidth + nudge a
    -- relayout when it changes (mirrors the chipStrip OnSizeChanged pattern) so
    -- the layout positions neighbours after the real right edge. Scoped to
    -- opt-in (width="auto") -- fixed-width dropdowns elsewhere are untouched.
    if spec.width == "auto" then
        dd._intrinsicWidth = spec.minWidth or 100  -- exception(optional): spec field default (validator-guarded)
        dd:HookScript("OnSizeChanged", function(self)
            local w = math.ceil(self:GetWidth() or 0)
            if w > 0 and w ~= self._intrinsicWidth then
                self._intrinsicWidth = w
                if HDG.RequestReflow then HDG:RequestReflow() end   -- exception(nullable): RequestReflow registered at init time; nil in headless mock + early boot
            end
        end)
    elseif variant == "filter" then
        -- width="fill"/fixed FILTER dropdowns: the template's resizeToText shrinks the
        -- button to its label, leaving uneven gaps across the row. Don't DISABLE
        -- resizeToText (that corrupts the FontString layout it co-manages) -- keep it ON
        -- and CLAMP its min/max to the slot the layout assigns, so it fills the slot while
        -- text still renders cleanly. ApplyLayout is the Layout-engine placement override
        -- (Layout:ApplyOne calls it instead of the default SetPoint/SetSize).
        function dd:ApplyLayout(region)
            self:ClearAllPoints()
            self:SetPoint("TOPLEFT", region.x, -region.y)
            self:SetHeight(region.height)
            self.resizeToTextMinWidth = region.width
            self.resizeToTextMaxWidth = region.width
            self:SetWidth(region.width)
        end
    end

    local onSelect = buildDropdownOnSelect(spec)
    dd._hdgrMenuGenerator = buildDropdownGenerator(spec, onSelect)
    -- Born released: the first push sets the menu up (dispatchDropdown). SetupMenu
    -- generates at once for a shown frame and a new one is born shown, so setting
    -- it up here built the menu at build and again at the first push.
    dd._hdgrMenuReleased = true
    return dd
end

-- ===== Set button: opens a bar of menus somewhere else ======================
-- The Decor screen's What, From and Looks. A menu button to look at, but its click opens a
-- bar of menus over the picture: open, it wears the gold frame, and once the bar is known
-- (SetLinkTarget) a gold line runs from it to the bar.
local SET_BOX_OUTSET = 4
local SET_LINK_RISE  = 2    -- over the button: the bar is short, and a line under the button would pass below it
local SET_LINK_LIFT  = 30   -- over the panels between the button and the bar
local function buildSetButton(parent, spec)
    local btn = HDG.UI:Button(parent, spec.text, spec.font)
    btn._hdgrVariant = "tertiary"
    _layoutMenuButton(btn)
    HDG.Theme:Register(btn, "Button", { active = false })
    btn._box = HDG.Gilt.Box(btn, SET_BOX_OUTSET)
    btn._box:Hide()
    function btn:SetLinkTarget(target)
        self._link = HDG.Gilt.Link(self, target, SET_LINK_RISE, SET_LINK_LIFT)
        self._link:SetShown(self._isOpen)
    end
    btn._isOpen = false
    return btn
end

local function dispatchSetButton(widget, values)
    if values.count ~= nil then _paintMenuCount(widget, values.count) end
    if values.open == nil then return end
    widget._isOpen = values.open
    widget:SetActive(values.open)
    widget._box:SetShown(values.open)
    if widget._link then widget._link:SetShown(values.open) end   -- exception(nullable): linked when the screen's controller wires, after the first push
end

HDG.WidgetTypes:Register("setButton", {
    build = buildSetButton,
    dispatch = { fields = { "open", "count" }, push = dispatchSetButton },
    input = { events = { OnClick = true } },
    destroy = destroyWidget,
    specFields = { "text", "font" },
})

-- ===== Glyph button: a small picture of what it switches to ==================
-- Drawn from plain rectangles, so it takes the scheme's colour like the text beside it.
--   names     three lines
--   pictures  four squares
local GLYPHS = {
    names    = { { -6, 4, 12, 2 }, { -6, -1, 12, 2 }, { -6, -6, 12, 2 } },
    pictures = { { -6, 1, 5, 5 }, { 1, 1, 5, 5 }, { -6, -6, 5, 5 }, { 1, -6, 5, 5 } },
}
HDG.WidgetTypes:Register("glyphButton", {
    build = function(parent, spec)
        local btn = HDG.UI:Button(parent, "", "small")   -- it shows no words, but every HDG button carries a font
        btn._hdgrVariant = "tertiary"
        local bits = {}
        for i, r in ipairs(GLYPHS[spec.glyph]) do
            local bit = btn:CreateTexture(nil, "OVERLAY")
            bit:SetSize(r[3], r[4])
            bit:SetPoint("BOTTOMLEFT", btn, "CENTER", r[1], r[2])
            HDG.Theme:Register(bit, "Glyph", { active = false })
            bits[i] = bit
        end
        btn._bits = bits
        return btn
    end,
    dispatch = { fields = { "active" }, push = function(widget, values)
        dispatchButton(widget, values)
        for _, bit in ipairs(widget._bits) do HDG.Theme:SetState(bit, { active = values.active == true }) end
    end },
    skin = "Button",
    input = { events = { OnClick = true } },
    destroy = destroyWidget,
    requiresFont = function() return false end,
    checkSpec = function(spec)
        if not GLYPHS[spec.glyph] then return ("glyph %q is not drawn"):format(tostring(spec.glyph)) end
    end,
    specFields = { "glyph" },
})

-- ===== Backing: the ground a section's widgets stand on ======================
-- Declared in an overlay section (layout = "fill") beside the section it backs. It sits
-- under its panel, so everything else in the panel draws over it; the panel itself is
-- `skin = "Bare"` and has a `level` that leaves room below.
--   panel    a panel's own stone, under the other looks
--   block    the sunken box round the Decor filters; `active` lights its edge
--   plaque   a board with rounded corners: under the large picture, round a recipe's reagents
--   picture  the carved corners over the large picture, and the shade its name reads on
--   page     the same under a page: only one with no painting of its own shows the shade
--   gilt     the gold frame round the open bar of menus
local PICTURE_SHADE_H, PICTURE_SHADE_A = 230, 0.8

local function _halfScaleArt(frame, layer)
    local holder = CreateFrame("Frame", nil, frame)
    holder:SetScale(0.5)   -- the game draws its wooden frame at twice the width wanted here
    holder:SetAllPoints(frame)
    holder:SetFrameLevel(frame:GetFrameLevel())   -- under the panel, as its backing is
    local tex = holder:CreateTexture(nil, layer)
    tex:SetAllPoints()
    return tex
end

local function _pictureShade(frame)
    local shade = frame:CreateTexture(nil, "BACKGROUND")
    shade:SetPoint("TOPLEFT")
    shade:SetPoint("TOPRIGHT")
    shade:SetHeight(PICTURE_SHADE_H)
    shade:SetTexture("Interface\\Buttons\\WHITE8X8")
    shade:SetGradient("VERTICAL", CreateColor(0, 0, 0, 0), CreateColor(0, 0, 0, PICTURE_SHADE_A))   -- scheme-invariant: a shade over whatever background is picked
    return shade
end

-- A box with rounded corners: the edge in full, and the face over it a pixel in, so what the
-- face leaves bare is the border.
function HDG.UI.Plaque(frame)
    frame._edge = frame:CreateTexture(nil, "BACKGROUND", nil, 1)
    frame._edge:SetAllPoints()
    HDG.UI.RoundedFill(frame._edge)
    frame._face = frame:CreateTexture(nil, "BACKGROUND", nil, 2)
    HDG.Plate.Ring(frame._edge, frame._face, 1)
    HDG.UI.RoundedFill(frame._face)
    HDG.Theme:Register(frame, "Plaque")
end

local BACKING_DEPTH = { panel = 2 }   -- levels under the panel; 1 for every other look
local BACKINGS = {
    panel  = function(frame) HDG.Theme:Register(frame, "Frame") end,
    block  = function(frame) HDG.Theme:Register(frame, "FilterBlock", { active = false }) end,
    plaque = function(frame) HDG.UI.Plaque(frame) end,
    picture = function(frame) _pictureShade(frame); HDG.Theme:Register(_halfScaleArt(frame, "BORDER"), "PictureFrame") end,
    page    = function(frame)
        HDG.Theme:Register(_pictureShade(frame), "PageShade")
        HDG.Theme:Register(_halfScaleArt(frame, "BORDER"), "PictureFrame")
    end,
    gilt   = function(frame)
        HDG.UI.ToneTexture(HDG.Gilt.Ground(frame), "surface.sunken")
        HDG.Gilt.Box(frame, 0)
    end,
}
HDG.WidgetTypes:Register("backing", {
    build = function(parent, spec)
        local frame = CreateFrame("Frame", nil, parent, "BackdropTemplate")
        frame:SetFrameLevel(math.max(0, parent:GetFrameLevel() - (BACKING_DEPTH[spec.look] or 1)))
        BACKINGS[spec.look](frame)
        return frame
    end,
    dispatch = { fields = { "active" }, push = function(widget, values)
        HDG.Theme:SetState(widget, { active = values.active == true })
    end },
    checkSpec = function(spec)
        if not BACKINGS[spec.look] then return ("look %q is not a backing"):format(tostring(spec.look)) end
    end,
    specFields = { "look" },
})

-- Find the menu item whose value matches `current` and return its display
-- text. Used only by the Filter variant -- Style1 and Style2 auto-render via
-- DropdownSelectionTextMixin and don't need the manual lookup.
local function resolveFilterLabel(menu, current)
    if type(menu) ~= "table" then return nil end
    for _, opt in ipairs(menu) do
        if opt.value == current and (opt.kind or "radio") == "radio" then
            return opt.text
        end
    end
    return nil
end

-- Multi-select filter label: empty set -> placeholder ("All Expansions"); one
-- selected -> that option's text; several -> "<Noun> [N]" where Noun is the
-- placeholder minus its leading "All " ("All Professions" -> "Professions [3]").
-- `set` is the bound `current` selector value (a { [value]=true } table).
local function resolveMultiFilterLabel(menu, set, placeholder)
    if type(set) ~= "table" then return placeholder end
    local n, only = 0, nil
    for value in pairs(set) do n = n + 1; only = value end
    if n == 0 then return placeholder end
    if n == 1 and type(menu) == "table" then
        for _, opt in ipairs(menu) do
            if opt.value == only then return opt.text end
        end
    end
    local noun = tostring(placeholder):gsub("^All%s+", "")
    return noun .. " [" .. n .. "]"
end

-- Does this push leave the menu showing what it already shows? A GenerateMenu builds
-- every option's element description again, and a push comes on any change to the
-- menu's read closure, mostly not to the options. Compared option by option: most menu
-- selectors aren't memoized, so a fresh table can carry the same options. Records this
-- push as the last one either way.
local function _sameMenu(widget, menu, current)
    local gen = HDG.Theme.paintGeneration
    local last, lastCurrent, lastGen = widget._hdgrLastMenu, widget._hdgrLastCurrent, widget._hdgrLastMenuGen
    widget._hdgrLastMenu, widget._hdgrLastCurrent, widget._hdgrLastMenuGen = menu, current, gen
    if type(menu) ~= "table" or type(last) ~= "table" then return false end   -- exception(nullable): a menu selector can answer nil (resolveFilterLabel takes it too)
    if #menu ~= #last or lastCurrent ~= current or lastGen ~= gen then return false end
    for i, opt in ipairs(menu) do
        local was = last[i]
        if opt.kind ~= was.kind or opt.text ~= was.text or opt.value ~= was.value or opt.isAll ~= was.isAll then
            return false
        end
    end
    return true
end

-- A menu button's push: the menu waits for the open (_setEmptyMenu), so a push
-- only paints the closed button.
--   multi   the tick count (binding.count) where the caret was, and the active fill
--   single  selectionPrefix + the picked row's text (binding.menu / binding.current)
local function _dispatchMenuButton(widget, values)
    if widget._hdgrMenuReleased then
        widget._hdgrMenuReleased = nil
        _setEmptyMenu(widget, _setupMenu)
    end
    if widget._hdgrMulti then
        local n = values.count
        if not n then return end   -- exception(nullable): a partial push carries no count
        -- Every tick pushes all of a strip's buttons (their counts read the same
        -- ticks); only the one whose count moved repaints.
        if n == widget._hdgrCount then return end
        widget._hdgrCount = n
        widget:SetActive(n > 0)
        _paintMenuCount(widget, n)
        return
    end
    if values.text then return widget:SetText(values.text) end   -- exception(optional): a menu of several choices names its own button (binding.text)
    local label = resolveFilterLabel(values.menu, values.current) or widget._hdgrPlaceholder   -- exception(nullable): nothing picked shows the placeholder
    widget:SetText((widget._hdgrSelectionPrefix or "") .. label)   -- exception(optional): spec.selectionPrefix optional
end

local function dispatchDropdown(widget, values)
    if not widget then return end
    if widget._hdgrMenuButton then return _dispatchMenuButton(widget, values) end
    -- RADIO (single-select) menus snapshot `current` at generate time, so they need a
    -- rebuild to repaint the selected dot when state changes externally. CHECKBOX (multi)
    -- menus poll their isSelected fn live (MenuTemplates), so they self-update on click
    -- WITHOUT a rebuild -- and rebuilding an OPEN *scrolling* checkbox menu re-lays-out the
    -- scrollbox on every toggle, which re-fires UpdateToMenuSelections -> UpdateText and
    -- garbles the trigger text (the scroll-bar-only corruption). So skip it for multi.
    if widget._hdgrMenuReleased then
        -- Released while the window was closed: put the generator back. SetupMenu
        -- generates at once for a shown dropdown, so nothing more to do here.
        widget._hdgrMenuReleased = nil
        widget:SetupMenu(widget._hdgrMenuGenerator)
        _sameMenu(widget, values.menu, values.current)   -- record what that generated
    elseif not widget._hdgrMulti and not _sameMenu(widget, values.menu, values.current) then
        widget:GenerateMenu()
    end
    if widget._hdgrVariant == "filter" then
        -- Filter chrome is static-label: resolve the label from the menu items
        -- + current value and stamp via SetText. Multi dropdowns count the set
        -- ("Expansions [2]"); single dropdowns match the one selected value.
        local label
        if widget._hdgrMulti then
            label = resolveMultiFilterLabel(values.menu, values.current, widget._hdgrPlaceholder)
        else
            label = resolveFilterLabel(values.menu, values.current) or widget._hdgrPlaceholder
        end
        if widget._hdgrSelectionPrefix then
            label = widget._hdgrSelectionPrefix .. tostring(label)
        end
        widget:SetText(tostring(label))
    end
end

-- ===== ModelPreview: housing decor 3D preview ===============================
-- Chrome only: atlas bg + PanningModelScene + optional controls/corbels + 2D icon fallback.
-- Widget knows nothing about catalog/dye state; dispatcher resolves itemID at widget seam
-- (keeps selectors pure per spec section 4).

local MODEL_CONTROLS_BOTTOM = 8
local function buildModelPreview(parent, spec)
    local showControls   = spec.showControls
    local showCorbels    = spec.showCorbels
    local showAtlas      = spec.showAtlas
    local bgTile         = spec.bgTile
    local insets         = spec.sceneInsets
    local placeholderStr = spec.placeholder

    local frame = CreateFrame("Frame", nil, parent, "BackdropTemplate")

    -- Dark backdrop (shared helper): one stretched copy of the abstract
    -- texture, no tiling. Sublayer 0 -> below the optional parchment atlas.
    if bgTile then
        frame._bgTile = HDG.UI:ModelBackdrop(frame, 0)
    end

    -- Atlas background. Blizzard's Housing Catalog uses this same atlas
    -- for the model preview pane, so we get the parchment-style chrome
    -- for free. Gated by showAtlas so we can drop it on surfaces that
    -- want the model on a clean background.
    if showAtlas then
        local bgTex = frame:CreateTexture(nil, "BACKGROUND", nil, 1)
        bgTex:SetAllPoints()
        bgTex:SetAtlas("catalog-list-preview-bg")
    end

    if spec.configurableBg then HDG.PreviewGround.Attach(frame) end   -- exception(optional): only the Decor picture has a choice of backgrounds

    -- PanningModelSceneMixinTemplate: left-drag rotate, right-drag pan, scroll zoom.
    local modelScene = CreateFrame("ModelScene", nil, frame, "PanningModelSceneMixinTemplate")
    modelScene:SetPoint("TOPLEFT", insets.left, -insets.top)
    modelScene:SetPoint("BOTTOMRIGHT", -insets.right, insets.bottom)
    modelScene:Hide()
    frame.modelScene = modelScene
    if spec.fit then   -- exception(optional): fit in modelPreview's specFields; absent = the scene's own camera
        HDG.ModelFit.Attach(modelScene, spec.fit.width, spec.fit.height)
        -- The reset button puts the scene's own camera back, so the fit is asked for again.
        modelScene:SetResetCallback(function(scene) HDG.ModelFit.Watch(scene, scene:GetActorByTag("decor")) end)
    end

    -- Where the scene stands inside the pane: a pane that boards and names draw over
    -- moves it as they grow (binding.sceneEdges), and its controls stay under it.
    local function _placeControls(bottom)
        if frame.controls then frame.controls:SetPoint("BOTTOM", frame, "BOTTOM", 0, bottom) end   -- exception(optional): spec.showControls
    end
    function frame:SetSceneEdges(edges)
        if self._sceneEdges == edges then return end
        self._sceneEdges = edges
        modelScene:SetPoint("TOPLEFT", insets.left, -edges.top)
        modelScene:SetPoint("BOTTOMRIGHT", -insets.right, edges.bottom)
        _placeControls(edges.controls)
    end

    -- ModelSceneControlFrameTemplate is a Blizzard SharedXML template: either the
    -- client has it or the whole preview is broken, and that is a load-time fact
    -- rather than a runtime hazard. Strict -- a missing template should error
    -- loudly on the first build, not warn once and leave a preview with no
    -- controls that nobody can explain.
    if showControls then
        local ctrl = CreateFrame("Frame", nil, frame, "ModelSceneControlFrameTemplate")
        ctrl:SetModelScene(modelScene)
        ctrl:Hide()
        frame.controls = ctrl
        _placeControls(MODEL_CONTROLS_BOTTOM)
    end

    -- Decorative corbels: matches Blizzard housing chrome. Pure cosmetic.
    if showCorbels then
        local cl = frame:CreateTexture(nil, "OVERLAY")
        cl:SetSize(66, 50); cl:SetPoint("BOTTOMLEFT", -2, -2)
        cl:SetAtlas("catalog-corbel-bottom-left")
        local cr = frame:CreateTexture(nil, "OVERLAY")
        cr:SetSize(66, 50); cr:SetPoint("BOTTOMRIGHT", 2, -2)
        cr:SetAtlas("catalog-corbel-bottom-right")
    end

    -- 2D icon fallback for items the catalog doesn't have a 3D asset for
    -- (WMO fixtures, achievement decor, items not in live searcher).
    local iconFallback = frame:CreateTexture(nil, "ARTWORK")
    iconFallback:SetSize(128, 128); iconFallback:SetPoint("CENTER")
    iconFallback:Hide()
    frame.iconFallback = iconFallback

    -- "Preview unavailable" text when there's data but no 3D asset and
    -- no icon -- distinct from "Select an item" (which is the empty state).
    local unavail = frame:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    unavail:SetPoint("CENTER", 0, -50)
    unavail:SetText("Preview unavailable")
    unavail:Hide()
    frame.unavail = unavail

    -- Empty-state placeholder. Shown when previewInfo is nil entirely
    -- (no selection yet).
    local placeholder = frame:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    placeholder:SetPoint("CENTER")
    placeholder:SetText(placeholderStr)
    frame.placeholder = placeholder

    -- Default scene ID -- Blizzard's HOUSING_CATALOG_DECOR_MODELSCENEID_DEFAULT
    -- is 859 in current builds. Constants.HousingCatalogConsts is the
    -- forward-compatible source.
    -- The spec is the ONLY source. Every decor-side widget declares
    -- `defaultSceneID = 859` outright; the pets widget omits it deliberately, and
    -- omission has to MEAN "there is no fallback". This used to answer with the
    -- housing decor constant first, so a pet with no scene of its own was framed by
    -- the decor camera -- exactly what our own recorded gotcha for
    -- GetPetModelSceneInfoBySpeciesID forbids (review 2026-08-23). nil is an answer.
    local function GetDefaultSceneID()
        return spec.defaultSceneID  -- exception(optional): declared in specFields; nil = no fallback
    end

    -- Invert pitch so drag-UP tilts UP (PanningModelScene default is reversed).
    -- Idempotent via _hdgrPitchHooked. boundary: retain-orig wrapper, NOT a monkey-patch --
    -- hooksecurefunc can't modify args before the original runs; arg-rewrite is the sanctioned case.
    local function _installInvertedPitchHook(camera)
        if camera._hdgrPitchHooked then return end
        local origHandle = camera.HandleMouseMovement
        camera.HandleMouseMovement = function(self, mode, delta, snap)
            if mode == _G.ORBIT_CAMERA_MOUSE_MODE_PITCH_ROTATION then
                delta = -delta
            end
            return origHandle(self, mode, delta, snap)
        end
        camera._hdgrPitchHooked = true
    end

    -- Enable pitch on left-drag (default = yaw only). Matches Blizzard housing-catalog preview.
    local function _enable3DCameraPitch()
        local camera = modelScene.GetActiveCamera and modelScene:GetActiveCamera()
        if not (camera and camera.SetLeftMouseButtonYMode
                       and _G.ORBIT_CAMERA_MOUSE_MODE_PITCH_ROTATION) then
            return
        end
        camera:SetLeftMouseButtonYMode(_G.ORBIT_CAMERA_MOUSE_MODE_PITCH_ROTATION, true)
        _installInvertedPitchHook(camera)
    end

    local function _pointActorAtAsset(asset, dyes)
        local actor = modelScene.GetActorByTag and modelScene:GetActorByTag("decor")
        if not actor then return end
        actor:SetPreferModelCollisionBounds(not spec.fit)   -- a fitted model is measured by what is drawn
        actor:SetModelByFileID(asset)
        if spec.fit then HDG.ModelFit.Watch(modelScene, actor) end   -- exception(optional): fit in modelPreview's specFields
        -- exception(boundary): SetGradientMaskWithDyes absent on non-dyeable actors
        if dyes and actor.SetGradientMaskWithDyes then
            actor:SetGradientMaskWithDyes(dyes[0], dyes[1], dyes[2])
        end
    end

    -- Try the 3D path: transition to scene ID, configure camera, point
    -- actor. Returns true on success (scene shown), false on Blizzard
    -- failure (caller drops to 2D fallback).
    local function _try3DLoad(info, dyes)
        local sceneID = info.uiModelSceneID or GetDefaultSceneID()
        -- No scene and no declared fallback is a real state, not an error -- hand it
        -- to the 2D path unremarked.
        if not sceneID then return false end
        -- ASK before calling, rather than catching the throw. TransitionToModelSceneID
        -- indexes what GetModelSceneInfoByID returns, so an id the client does not
        -- know errors inside Blizzard's code -- and this used to be a pcall whose
        -- failure was the 2D fallback's trigger. Checking the id is the same
        -- fallback without swallowing anything: a real external boundary
        -- (Blizzard's own scene table) answered with a strict read.
        if not _G.C_ModelInfo.GetModelSceneInfoByID(sceneID) then  -- exception(boundary): unknown sceneID -> the 2D path
            HDG.Log:Warn("model_preview",
                "no model scene " .. tostring(sceneID) .. "; falling back to the icon")
            return false
        end
        modelScene:TransitionToModelSceneID(
            sceneID,
            _G.CAMERA_TRANSITION_TYPE_IMMEDIATE,
            _G.CAMERA_MODIFICATION_TYPE_DISCARD,
            true)
        _enable3DCameraPitch()
        _pointActorAtAsset(info.asset, dyes)
        modelScene:Show()
        if frame.controls then frame.controls:Show() end
        return true
    end

    -- 2D fallback: prefer iconTexture, then iconAtlas; always show the
    -- "Preview unavailable" line so the user sees this isn't a 3D miss.
    local function _show2DFallback(info)
        if info.iconTexture then
            iconFallback:SetTexture(info.iconTexture)
            iconFallback:Show()
        elseif info.iconAtlas and iconFallback.SetAtlas then
            iconFallback:SetAtlas(info.iconAtlas)
            iconFallback:Show()
        end
        unavail:Show()
    end

    -- Reset every per-state widget to its hidden default. Called at the
    -- top of LoadPreviewInfo so the new state paints over a known base.
    local function _resetPreviewState()
        placeholder:Hide()
        modelScene:Hide()
        if frame.controls then frame.controls:Hide() end
        unavail:Hide()
        iconFallback:Hide()
        iconFallback:SetTexture(nil)
        iconFallback:SetAtlas(nil)
    end

    -- Idempotent: same info+dyes = no-op. dyes is part of the cache key (variant switch).
    function frame:LoadPreviewInfo(info, dyes)
        if frame._lastInfo == info and frame._lastDyes == dyes then return end
        frame._lastInfo = info
        frame._lastDyes = dyes

        _resetPreviewState()
        if not info then
            placeholder:Show()
            return
        end
        if info.asset and _try3DLoad(info, dyes) then return end
        _show2DFallback(info)
    end

    -- Initial empty state.
    frame:LoadPreviewInfo(nil)

    return frame
end

local function dispatchModelPreview(widget, values)
    if not widget or not widget.LoadPreviewInfo then return end
    local itemID = values.itemID
    local info = nil
    if itemID and HDG.HousingCatalogObserver and HDG.HousingCatalogObserver.Resolve then  -- exception(boundary): optional module / not yet built
        info = HDG.HousingCatalogObserver:Resolve(itemID)
    end
    local dyes = nil
    if itemID and values.variantKey and HDG.HousingCatalogObserver and HDG.HousingCatalogObserver.GetVariantDyes then  -- exception(boundary): optional module / not yet built; resolved at widget seam for selector purity
        dyes = HDG.HousingCatalogObserver:GetVariantDyes(itemID, values.variantKey)
    end
    if widget._ground then HDG.PreviewGround.Paint(widget, values.bg) end   -- exception(optional): spec.configurableBg
    if values.sceneEdges then widget:SetSceneEdges(values.sceneEdges) end   -- exception(optional): only a pane with boards over it binds sceneEdges
    widget:LoadPreviewInfo(info, dyes)
end

-- The scene is inset by all four sides, read unconditionally at build.
local INSET_SIDES = { top = true, right = true, bottom = true, left = true }
local function checkModelPreviewSpec(spec)
    local insets = spec.sceneInsets
    if type(insets) ~= "table" then return "sceneInsets is required ({ top, right, bottom, left })" end
    for side in pairs(insets) do
        if not INSET_SIDES[side] then return ("sceneInsets has unknown side %q"):format(tostring(side)) end
    end
    for side in pairs(INSET_SIDES) do
        if type(insets[side]) ~= "number" then return ("sceneInsets.%s must be a number"):format(side) end
    end
    if spec.fit and not (type(spec.fit.width) == "number" and type(spec.fit.height) == "number") then   -- exception(optional): fit in modelPreview's specFields
        return "fit takes { width, height }, shares of the scene"
    end
end

HDG.WidgetTypes:Register("modelPreview", {
    build    = function(parent, spec) return buildModelPreview(parent, spec) end,
    dispatch = { fields = { "itemID", "variantKey", "bg", "sceneEdges" }, push = dispatchModelPreview },
    -- No skin: atlas bg owns the chrome; theme tinting would fight catalog-list atlas.
    requiresFont = function() return false end,
    checkSpec = checkModelPreviewSpec,
    destroy = destroyWidget,
    specFields = { "showControls", "showCorbels", "showAtlas", "bgTile",
                   "sceneInsets", "placeholder", "defaultSceneID", "configurableBg", "fit" },
})

HDG.WidgetTypes:Register("dropdown", {
    -- Closed window: drop the generated menu (Blizzard keeps every option's element
    -- description on the button; 2.5 MB over 22 dropdowns, memory census 2026-10-19).
    -- Opening a menu always regenerates it, and the next push sets the generator back.
    release = function(widget)
        widget:ClearMenuState()
        widget._hdgrMenuReleased = true
        widget._hdgrLastMenu = nil   -- the reopen push regenerates and records again
    end,
    build = buildDropdown,
    -- Both fields trigger GenerateMenu so the open popup repaints on external state change.
    dispatch = { fields = { "menu", "current", "count", "text" }, push = dispatchDropdown },
    destroy = destroyWidget,
    requiresFont = function() return false end,
    checkSpec = checkDropdownSpec,
    specFields = {
        "placeholder", "selectionPrefix", "selectionStripSuffix", "variant", "multi",
        "minWidth", "width", "height",
        -- variant "menu": its label font, the selectors its menu reads when it opens
        -- (rows, ticks, live counts), scroll = false
        "font", "rows", "ticks", "counts", "scroll",
        -- its menu's width, rows side by side, and a box that narrows them (its hint)
        "menuWidth", "columns", "find",
        "setTransient", "setConfig", "dispatch",
    },
})

-- ============================================================================
-- radioGroup: inline always-visible radio buttons, { menu, current } binding.
-- Hand-rolled on common-radiobutton-circle/-dot (stacked pair, not a swap --
-- see reference_wow_radio_atlas_stacking.md). UIRadioButtonTemplate uses different atlases.
-- ============================================================================
local RADIO_ATLAS_OFF = "common-radiobutton-circle"
local RADIO_ATLAS_ON  = "common-radiobutton-dot"

local function _makeRadio(group, value, label)
    local btn = CreateFrame("Button", nil, group)
    btn._value = value
    btn:SetHeight(group._radioHeight)
    btn:RegisterForClicks("LeftButtonUp")
    -- Ring always present; dot overlays on top when selected (stacked pair, not a swap).
    local check = btn:CreateTexture(nil, "ARTWORK")
    check:SetSize(16, 16)
    check:SetPoint("LEFT", 0, 0)
    check:SetAtlas(RADIO_ATLAS_OFF)
    btn.check = check
    local dot = btn:CreateTexture(nil, "OVERLAY")
    dot:SetAllPoints(check)
    dot:SetAtlas(RADIO_ATLAS_ON)
    dot:Hide()
    btn.dot = dot
    local fs = btn:CreateFontString(nil, "OVERLAY")
    applyFontRole(fs, group._font)
    fs:SetPoint("LEFT", check, "RIGHT", 4, 0)
    fs:SetJustifyH("LEFT")
    fs:SetText(label or "")
    HDG.Theme:Register(fs, "Text")
    btn.label = fs
    btn:SetScript("OnClick", function() group._onSelect(value) end)
    return btn
end

-- Lay the radios out left to right at their labels' natural width, then stamp the
-- content width (item widths + inter-item gaps, no trailing gap) so a
-- width="auto" radioGroup gets a real slot on the next layout pass. Without this,
-- getAlong treats an unreported intrinsic as "fill". Fixed-width radios ignore it.
-- Re-run as RefreshIntrinsicWidth when the font face changes.
local function _placeRadios(group)
    local x = 0
    for _, r in ipairs(group._radios) do
        r:ClearAllPoints()
        r:SetPoint("LEFT", group, "LEFT", x, 0)
        local w = 16 + 4 + (_naturalTextWidth(r.label, r.label:GetText()) or 30)
        r:SetWidth(w)
        x = x + w + group._spacing
    end
    group._intrinsicWidth = (x > 0) and (x - group._spacing) or 0
end

-- Build radios once (static options), then only repaint dots.
local function _ensureRadios(group, items)
    if group._built then return end
    for _, opt in ipairs(items) do
        group._radios[#group._radios + 1] = _makeRadio(group, opt.value, opt.text)
    end
    group._built = true
    group.RefreshIntrinsicWidth = _placeRadios
    _placeRadios(group)
end

local function buildRadioGroup(parent, spec)
    local group = CreateFrame("Frame", nil, parent)
    group._onSelect    = buildDropdownOnSelect(spec)   -- reuse dropdown's dispatch shortcut
    group._radios      = {}
    group._font        = spec.font
    group._spacing     = spec.spacing or 12  -- exception(optional): spec field default (validator-guarded)
    group._radioHeight = spec.height or 20  -- exception(optional): spec field default (validator-guarded)
    return group
end

local function dispatchRadioGroup(widget, values)
    if not values.menu then return end   -- partial binding: nothing to render without a menu
    _ensureRadios(widget, values.menu)
    for _, radio in ipairs(widget._radios) do
        radio.dot:SetShown(radio._value == values.current)  -- circle stays; dot overlays when selected
    end
end

HDG.WidgetTypes:Register("radioGroup", {
    build    = buildRadioGroup,
    dispatch = { fields = { "menu", "current" }, push = dispatchRadioGroup },
    destroy  = destroyWidget,
    requiresFont = function() return true end,   -- radio labels need a font role
    checkSpec = checkOnSelectSpec,
    specFields = {
        "orientation", "spacing", "font", "width", "height",
        "dispatch", "setTransient", "setConfig",
    },
})

-- ============================================================================
-- statusRail: bottom-of-window log surface. Shows most-recent user-visible entry.
-- Auto-dismisses via OnUpdate ticker (no state dispatch needed for expiry).
-- Binding: { entry = "status.current" } -> entry table or nil.
-- ============================================================================

-- Idle draws nothing, but only the rail's textures and text hide: the frame stays
-- shown once Layout reveals it. The binding engine skips a hidden widget, so a
-- rail that hid its own frame when idle never received the next entry (no "added
-- to shopping list" after a cart add, on any tab: owner 2026-10-31).
local RAIL_LONG = 0.3   -- of the rail: a longer message reaches the quote in its middle
local RAIL_TINT = { dark = 0.25, light = 0.05 }
local RAIL_WORD = 5.5   -- contrast on a light bar, with room for the tint over it
local function _clearStatusRail(rail)
    rail._currentEntry = nil
    rail.bg:Hide()
    rail.stripe:Hide()
    rail.text:SetText("")
end

local function buildStatusRail(parent, spec)
    local frame = CreateFrame("Frame", nil, parent, "BackdropTemplate")

    -- Subtle background tint -- semi-transparent so the window's backdrop
    -- still reads through.
    local bg = frame:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(0, 0, 0, 0.25)
    frame.bg = bg

    -- Severity stripe on the left -- 3px wide vertical bar tinted to the
    -- entry's level. Loud visual cue without taking up width.
    local stripe = frame:CreateTexture(nil, "ARTWORK")
    stripe:SetPoint("TOPLEFT", 0, 0)
    stripe:SetPoint("BOTTOMLEFT", 0, 0)
    stripe:SetWidth(3)
    stripe:SetColorTexture(0.5, 0.5, 0.5, 1)
    frame.stripe = stripe

    -- Text label. Single-line; truncates if too long.
    local text = frame:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    text:SetPoint("LEFT", 10, 0)
    text:SetPoint("RIGHT", -10, 0)
    text:SetJustifyH("LEFT")
    text:SetJustifyV("MIDDLE")
    text:SetWordWrap(false)
    text:SetText("")
    frame.text = text

    -- Born hidden like every widget; Layout shows it, and it stays shown.
    frame:Hide()
    _clearStatusRail(frame)

    function frame:SetEntry(entry)
        if not entry then
            _clearStatusRail(self)
            return
        end
        self._currentEntry = entry
        local r, g, b = HDG.Format.LogColor(entry.level)
        local ground, isLight = HDG.Theme:GetColor("bar.bg"), HDG.Theme:GetScheme().isLight == true
        self.stripe:SetColorTexture(r, g, b, 1)
        local word = { r = r, g = g, b = b }
        if isLight then word = HDGR_ColorMath.Darken(word, ground, RAIL_WORD) end   -- the levels' colours are made for a dark bar
        self.text:SetTextColor(word.r, word.g, word.b, 1)
        self.text:SetShadowColor(0, 0, 0, isLight and 0 or 1)
        self.text:SetText(entry.text)
        if self.text:GetUnboundedStringWidth() > self:GetWidth() * RAIL_LONG then
            self.bg:SetColorTexture(ground.r, ground.g, ground.b, 1)   -- over the quote and the house's level
        else
            self.bg:SetColorTexture(0, 0, 0, isLight and RAIL_TINT.light or RAIL_TINT.dark)
        end
        self.bg:Show()
        self.stripe:Show()
    end

    -- OnUpdate ticker: 0.5s throttle; clears the entry when its duration elapses.
    -- An idle rail, or a sticky entry (no duration), returns at once.
    frame:HookScript("OnUpdate", function(self, elapsed)
        local entry = self._currentEntry
        if not entry or not entry.duration then return end
        self._tickAccum = (self._tickAccum or 0) + elapsed
        if self._tickAccum < 0.5 then return end
        self._tickAccum = 0
        if _G.GetTime() - entry.timestamp >= entry.duration then
            _clearStatusRail(self)
        end
    end)

    return frame
end

local function dispatchStatusRail(widget, values)
    if not widget or not widget.SetEntry then return end
    widget:SetEntry(values.entry)
end

HDG.WidgetTypes:Register("statusRail", {
    build    = function(parent, spec) return buildStatusRail(parent, spec) end,
    dispatch = { fields = { "entry" }, push = dispatchStatusRail },
    requiresFont = function() return false end,
    destroy = destroyWidget,
    specFields = {},                   -- entry flows via binding; no kind-specific fields
})

-- ============================================================================
-- scrollingTextBox: multi-line read-only EditBox (select-all + Ctrl+C).
-- ============================================================================

-- Deferred scroll-to-bottom: one frame for the EditBox to auto-grow before reading scroll range.
-- Self-clearing OnUpdate (no C_Timer per feedback_no_ui_timers).
local function _scheduleScrollToBottom(container)
    if not (container.SetScript and container.SetVerticalScroll) then return end
    container:SetScript("OnUpdate", function(sf)
        sf:SetScript("OnUpdate", nil)
        if sf.GetVerticalScrollRange and sf.SetVerticalScroll then  -- exception(boundary): legacy ScrollFrame API; may be absent on non-ScrollFrame containers
            sf:SetVerticalScroll(sf:GetVerticalScrollRange() or 0)  -- exception(boundary): frame geometry nil before first layout
        end
    end)
end

local function buildScrollingTextBox(parent, spec)
    local maxLetters = spec.maxLetters

    local container = CreateFrame("ScrollFrame", nil, parent, "InputScrollFrameTemplate")
    container.multiLine = true   -- marker for tests + introspection
    if container.CharCount then container.CharCount:Hide() end  -- exception(boundary): CharCount is an InputScrollFrameTemplate sub-widget; absent in some Blizzard template versions
    container:EnableMouse(true)
    local edit = container.EditBox
    if not edit then return container end   -- mock environments without the template

    -- EditBox setup: multi-line, big maxLetters, left-justified.
    edit:SetAutoFocus(false)
    edit:SetMultiLine(true)
    edit:SetMaxLetters(maxLetters)
    edit:SetJustifyH("LEFT")
    edit:SetJustifyV("TOP")

    -- Read-only behavior: still selectable + copyable, but typing doesn't
    -- actually mutate text. We swallow OnChar / OnTextChanged in a way that
    -- preserves Ctrl+A / Ctrl+C accelerators (handled by Blizzard before
    -- our scripts fire). The simplest robust approach: store the canonical
    -- text on the container, restore it on every TextChanged.
    container._canonical = ""
    edit:SetScript("OnTextChanged", function(self, userInput)
        if userInput and container._canonical and self:GetText() ~= container._canonical then
            self:SetText(container._canonical)
        end
    end)

    -- Container resize -> propagate width to the editbox (template doesn't
    -- always forward, copied from VFN's fix).
    container:HookScript("OnSizeChanged", function(sf, w)
        if sf.EditBox and sf.EditBox.SetWidth then  -- exception(boundary): EditBox is an InputScrollFrameTemplate sub-widget; SetWidth absent on some template versions
            sf.EditBox:SetWidth(math.max(1, (w or 0) - 24))
        end
    end)
    container:SetScript("OnMouseDown", function() edit:SetFocus() end)

    -- Public API: SetText updates canonical text, optionally auto-scrolls
    -- to bottom (otherwise resets scroll to top).
    function container:SetText(text, optsArg)
        local s = text or ""
        self._canonical = s
        edit:SetText(s)
        if not self.SetVerticalScroll then return end
        local autoScroll = (optsArg and optsArg.autoScroll) or spec.autoScroll
        if autoScroll then
            _scheduleScrollToBottom(self)
        else
            self:SetVerticalScroll(0)
        end
    end
    function container:GetText() return edit:GetText() end
    function container:SetFocus() edit:SetFocus() end
    function container:ClearFocus() edit:ClearFocus() end

    return container
end

local function dispatchScrollingTextBox(widget, values)
    if not widget or not widget.SetText then return end
    widget:SetText(values.text or "")
end

HDG.WidgetTypes:Register("scrollingTextBox", {
    build    = function(parent, spec) return buildScrollingTextBox(parent, spec) end,
    dispatch = { fields = { "text" }, push = dispatchScrollingTextBox },
    skin     = "LogBox",
    destroy  = destroyWidget,
    specFields = { "font", "maxLetters", "autoScroll" },
})

-- ============================================================================
-- checkbox: UICheckButtonTemplate + text label (right). Binding drives checked state;
-- controller wires OnClick to dispatch. Visual state is purely reactive.
-- ============================================================================
--
-- Spec:
--   { kind = "checkbox", ["in"] = "...",
--     text = "Debug mode",
--     binding = { checked = "config.debug" },
--     options = { width = 24 } }
-- labelBelow = true stacks it instead: the check centred on top, the label
-- centred under it (the house editor window's rail, 64 wide: Owned only).
--
-- HDG.UI:Checkbox is the one builder: the kind below calls it, and bespoke
-- frames (the vendor quantity picker) call it directly and size it themselves.

-- The check over its label, both centred, the click taking the label too.
-- Label from the left edge up to the box; the box at the right edge. The box's hit
-- rect reaches back over the label each time the layout sizes the row.
local function _labelLeftOfCheck(container, check, label, size)
    check:SetPoint("RIGHT", container, "RIGHT", 0, 0)
    label:SetPoint("LEFT", container, "LEFT", 0, 0)
    label:SetPoint("RIGHT", check, "LEFT", -8, 0)
    label:SetJustifyH("LEFT")
    container:SetScript("OnSizeChanged", function(_, width)
        check:SetHitRectInsets(-math.max(0, width - size), 0, 0, 0)
    end)
end

local function _stackCheckLabel(container, check, label, size)
    check:SetPoint("TOP", container, "TOP", 0, 0)
    label:SetPoint("TOP", check, "BOTTOM", 0, -2)
    label:SetJustifyH("CENTER")
    local overhang = math.max(0, label:GetStringWidth() - size) / 2
    check:SetHitRectInsets(-overhang, -overhang, 0, -(label:GetStringHeight() + 2))
end

-- A tick box of `size`, drawn as the theme draws one.
function HDG.UI.TickBox(parent, size)
    local check = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
    check:SetSize(size, size)
    HDG.Theme:Register(check, "TickBox")
    return check
end

-- labelLeft: the label on the left and the box at the widget's right edge, where a
-- settings list keeps its control column (Config tab); the whole width clicks.
function HDG.UI:Checkbox(parent, labelText, font, checkSize, labelBelow, labelLeft)
    -- Wrapping Frame fills the layout slot's full width. The inner CheckButton
    -- stays at its template's natural size (24x24) so the textures don't
    -- stretch into smeared squiggles. The label sits to the right of the
    -- check and runs to the row edge. OnClick + SetChecked/GetChecked are
    -- forwarded so controllers + dispatch.push work transparently on the
    -- wrapper. (Earlier flat-CheckButton version stretched the texture when
    -- the layout engine resized it past 24px.)
    local container = CreateFrame("Frame", nil, parent)
    local size = checkSize or 24   -- exception(optional): checkSize declared in checkbox specFields; absent = the template's 24
    local check = HDG.UI.TickBox(container, size)

    local label = container:CreateFontString(nil, "OVERLAY")
    -- Theme the label (scheme font + Text color via the registry) instead of
    -- the Blizzard GameFontNormal default, which renders gold and ignores the
    -- scheme. Font role from the caller, defaulting to "body".
    applyFontToFS(label, font or "body")   -- exception(optional): font declared in checkbox specFields; absent = body
    HDG.Theme:Register(label, "Text")
    if labelBelow then
        _stackCheckLabel(container, check, label, size)
    elseif labelLeft then
        _labelLeftOfCheck(container, check, label, size)
    else
        check:SetPoint("LEFT", container, "LEFT", 0, 0)
        label:SetPoint("LEFT", check, "RIGHT", 4, 0)
        label:SetPoint("RIGHT", container, "RIGHT", -4, 0)
        label:SetJustifyH("LEFT")
    end

    container._check = check
    container._label = label

    -- Forwarders -- dispatch.push and controller :SetScript("OnClick", ...)
    -- both target the wrapper but should land on the inner CheckButton.
    function container:SetChecked(v) check:SetChecked(v) end
    function container:GetChecked()  return check:GetChecked() end

    local origSetScript = container.SetScript
    function container:SetScript(event, fn)
        if event == "OnClick" then
            check:SetScript("OnClick", fn)
        else
            origSetScript(self, event, fn)
        end
    end

    -- Its words: the click lands on them too, and `width = "auto"` measures them.
    function container:SetText(text)
        label:SetText(text)
        local w = _naturalTextWidth(label, text)
        if not labelBelow and not labelLeft then check:SetHitRectInsets(0, -w - 8, 0, 0) end
        if w > 0 then self._intrinsicWidth = math.ceil(w) + size + 8 end
    end
    container:SetText(labelText)

    -- The layout hooks a declared tooltip onto the wrapper, but the wrapper never
    -- takes the mouse -- the CheckButton does, its hit rect stretched over the
    -- label. Hand hover hooks to the check, still called with the wrapper, which
    -- is where TooltipEngine keeps the tooltip def.
    local origHookScript = container.HookScript
    function container:HookScript(event, fn)
        if event == "OnEnter" or event == "OnLeave" then
            check:HookScript(event, function(_, ...) fn(container, ...) end)
        else
            origHookScript(self, event, fn)
        end
    end

    return container
end

local function dispatchCheckbox(widget, values)
    if values.text ~= nil then widget:SetText(values.text) end   -- exception(optional): most tick boxes keep their spec's words
    if values.checked ~= nil and widget.SetChecked then
        widget:SetChecked(values.checked == true)
    end
    if values.enabled ~= nil then   -- exception(optional): only a box that can be out of use binds it
        HDG.UI.SetEnabledLook(widget._check, values.enabled)
        widget._label:SetAlpha(values.enabled and 1 or HDG.UI.DISABLED_ALPHA)
    end
end

-- setConfig = { key }: the click itself sets that setting (CONFIG_SET), as on a
-- dropdown; the checked binding then pushes the stored value back.
local function _wireCheckboxSetConfig(widget, setConfig)
    local key, setType = setConfig.key, HDG.Constants.ACTIONS.CONFIG_SET
    widget:SetScript("OnClick", function(check)
        HDG.Store:Dispatch({ type = setType, payload = { key = key, value = check:GetChecked() == true } })
    end)
end

-- A checkbox's setConfig names a real setting, as a dropdown's does.
local function checkCheckboxSpec(spec)
    local setConfig = spec.setConfig
    if setConfig == nil then return nil end   -- exception(optional): setConfig in specFields; absent = the controller wires the click
    if type(setConfig) ~= "table" then return "setConfig must be a table" end
    for k in pairs(setConfig) do
        if not ON_SELECT_FIELDS.setConfig[k] then return ("setConfig has unknown field %q"):format(tostring(k)) end
    end
    return ON_SELECT_CHECKS.setConfig(setConfig)
end

HDG.WidgetTypes:Register("checkbox", {
    checkSpec = checkCheckboxSpec,
    build    = function(parent, spec)
        local widget = HDG.UI:Checkbox(parent, spec.text, spec.font, spec.checkSize, spec.labelBelow, spec.labelLeft)
        if spec.setConfig then _wireCheckboxSetConfig(widget, spec.setConfig) end
        return widget
    end,
    dispatch = { fields = { "checked", "text", "enabled" }, push = dispatchCheckbox },
    -- input.events advertises the OnClick handler controllers attach.
    input    = { events = { OnClick = true } },
    destroy  = destroyWidget,
    specFields = { "text", "label", "font", "checkSize", "labelBelow", "labelLeft", "setConfig" },
})

-- (Unified `button` WidgetTypes registration lives below buildToggleButton
--  so all four internal builders are in scope when the closure is created.)

-- ===== factionToggle: two-faction capsule switch ==========================
-- A capsule with a sliding knob, filled in the chosen faction's brand colour:
-- Alliance blue with the knob left, Horde red with it right. Same shape as the
-- toggle in Mingle's settings pane.
--
-- A switch usually reads as on/off, and this has no "off" -- neither faction is
-- the absence of the other. The COLOUR carries what knob position alone cannot,
-- which is why Palette's faction tokens exist: the namespace has been reserved
-- since it was declared, "empty until faction-tint design lands". Callers pair
-- this with a label naming the current side, so the control is never the only
-- thing saying which way it is set.
--
-- Sizing belongs to the layout engine (build never calls SetSize, mirroring
-- radioGroup); spec.height is read only to size the knob against the capsule.

-- textures/round7.png is COPIED FROM AEGIS (Media/), which is where the rounded
-- chrome art is maintained. Aegis's version is ANTIALIASED -- 9 alpha levels, 52
-- partial-coverage pixels -- and Mingle's same-named file is not: Mingle draws a
-- hard staircase on purpose and pixel-snaps every frame to keep it crisp. HDGR
-- does neither, so hard art here would read as ragged rather than sharp. Aegis
-- is the right donor for this addon; Mingle would have been the wrong one.
--
-- textures/disc10.png is GENERATED by tools/gen_toggle_art.py, because Aegis has
-- no circle to borrow -- nothing in it is round at 50%.
--
-- Load both with the DEFAULT filter. NEAREST would throw the antialiasing away,
-- which is the whole reason this art was chosen over Mingle's.
--
-- A Blizzard atlas was considered and rejected (wowlabs-switch-slots-key, the
-- keycap pill on the Plunderstorm sheet -- and its only switch-like member; the
-- name is "the key for switch-slots", not "a switch"). Its gold is painted into
-- the art, and SetVertexColor multiplies, so tinting it Alliance blue gives dark
-- blue-gold rather than blue. White art tinted at runtime is what keeps the
-- faction colours the colours.
--
-- Geometry is dictated by the art, not chosen. round7.png is 16x16 -- 2r+2, so
-- margin 7 + a 2px centre band + margin 7 -- and the capsule is drawn 16 TALL so
-- that centre band renders at its native 2px with nothing stretched at all.
--
-- 14 would also "fit" (7+7 exactly) and was the first attempt, but it is the
-- degenerate slice: a zero-height centre, which is the one case nine-slice has
-- no honest answer for. 16 is also even against the 34px header slot, so the
-- engine's (34-16)/2 centring lands on a whole pixel instead of a half one.
--
-- The disc does not slice and is round only at the size it was drawn: to change
-- it, change SIZE in tools/gen_toggle_art.py and regenerate. The knob inset is
-- DERIVED so the two stay centred on each other when either moves.
local FACTION_CAPSULE_RADIUS = 7
local FACTION_CAPSULE_HEIGHT = 16
local FACTION_KNOB_SIZE      = 10
local FACTION_KNOB_INSET     = (FACTION_CAPSULE_HEIGHT - FACTION_KNOB_SIZE) / 2
local FACTION_ART            = "Interface\\AddOns\\HousingDecorGuide\\textures\\"

local function _factionArt(texture, file)
    texture:SetTexture(FACTION_ART .. file)
end

-- A white rounded rectangle (round7.png, radius 7, sliced) that stretches to any size of 16 or
-- more each way; tint it (ToneTexture, _TintTexture). The faction capsule and the Quest
-- Tracker's any-order box draw with it.
function HDG.UI.RoundedFill(tex)
    _factionArt(tex, "round7.png")
    tex:SetTextureSliceMargins(FACTION_CAPSULE_RADIUS, FACTION_CAPSULE_RADIUS,
                               FACTION_CAPSULE_RADIUS, FACTION_CAPSULE_RADIUS)
    tex:SetTextureSliceMode(Enum.UITextureSliceMode.Stretched)
end

-- The switch itself, as a plain helper: the LayoutConfig widget kind below is
-- one caller, and the copy-requirements dialog -- which is hand-built, not laid
-- out -- is the other. One capsule, two hosts.
function HDG.UI.FactionSwitch(parent)
    local btn = CreateFrame("Button", nil, parent)

    -- The capsule. A backdrop edge is square, always -- which is the whole
    -- reason this is sliced art and not SetColorTexture: the flat version drew
    -- a rectangle with a rectangle sitting in it.
    local capsule = btn:CreateTexture(nil, "BACKGROUND")
    capsule:SetAllPoints()
    HDG.UI.RoundedFill(capsule)
    btn._capsule = capsule

    -- The knob rides at OVERLAY so it draws above the capsule face -- a knob
    -- under the fill is a knob nobody sees.
    local knob = btn:CreateTexture(nil, "OVERLAY")
    knob:SetSize(FACTION_KNOB_SIZE, FACTION_KNOB_SIZE)
    _factionArt(knob, "disc10.png")
    btn._knob = knob

    -- faction is "alliance" | "horde" | nil. nil is "no preference expressed"
    -- (a Pandaren who has not chosen): park the knob left and paint the capsule
    -- neutral rather than showing a side the player has no claim on.
    function btn:SetFaction(faction)
        self._knob:ClearAllPoints()
        if faction == "horde" then
            self._knob:SetPoint("RIGHT", self, "RIGHT", -FACTION_KNOB_INSET, 0)
        else
            self._knob:SetPoint("LEFT", self, "LEFT", FACTION_KNOB_INSET, 0)
        end
        local token = (faction == "horde"    and "faction.Horde")
                   or (faction == "alliance" and "faction.Alliance")
                   or "faction.Neutral"
        HDG.UI._TintTexture(self._capsule, HDG.Palette:GetColor(token))
        HDG.UI._TintTexture(self._knob,    HDG.Theme:GetColor("text.heading"))
        self._faction = faction
    end

    btn:SetFaction(nil)
    btn:SetSize(26, FACTION_CAPSULE_HEIGHT)   -- laid-out hosts overwrite this; hand-built ones keep it
    return btn
end

local function dispatchFactionToggle(widget, values)
    if values.current ~= nil then   -- partial binding: only act when `current` is bound
        widget:SetFaction(values.current)
    end
end

HDG.WidgetTypes:Register("factionToggle", {
    build    = function(parent) return HDG.UI.FactionSwitch(parent) end,
    dispatch = { fields = { "current" }, push = dispatchFactionToggle },
    -- OnClick is attached by the owning controller (it needs the current value
    -- to know which side to flip to).
    input    = { events = { OnClick = true, OnEnter = true, OnLeave = true } },
    destroy  = destroyWidget,
    requiresFont = function() return false end,
    specFields = { "width", "height" },
})


-- ===== Button-factory primitives =========================================

-- Create a square Button with explicit size. Used by close/atlas/toggle
-- button factories that don't inherit a template.
local function _makeSquareButton(parent, size)
    local btn = CreateFrame("Button", nil, parent)
    btn:SetSize(size, size)
    return btn
end

-- Apply the standard 3-atlas trio (normal / pressed / highlight) on a
-- Button. No-op if the widget doesn't expose SetNormalAtlas (mock
-- environments). Boundary check at the entry, then strict reads inside.
local function _setButtonAtlases(button, normalAtlas, pushedAtlas, highlightAtlas)
    if not button.SetNormalAtlas then return end
    button:SetNormalAtlas(normalAtlas)
    button:SetPushedAtlas(pushedAtlas)
    button:SetHighlightAtlas(highlightAtlas)
end

-- Wire hover-state tinting on a button-owned texture (icon, glyph, etc).
-- OnEnter paints with hoverToken, OnLeave restores idleToken. Both tokens
-- are Theme color tokens (e.g. "text.heading" / "text.dim"). Re-reads
-- on each hover so /hdgr theme swaps repaint correctly.
local function _attachIconHoverTint(button, getIconFn, idleToken, hoverToken)
    button:SetScript("OnEnter", function(btn)
        HDG.UI._TintTexture(getIconFn(btn), HDG.Theme:GetColor(hoverToken))
    end)
    button:SetScript("OnLeave", function(btn)
        HDG.UI._TintTexture(getIconFn(btn), HDG.Theme:GetColor(idleToken))
    end)
end

-- ===== CloseButton: bare button with atlas-icon child (VSS pattern) =====
-- Use for X close buttons in panel headers. Different SHAPE from a standard
-- button (no text label, square icon child), so it gets its own kind rather
-- than being a button variant.

-- A button in the title bar: SetActive lights its socket (the window it opens is open), and
-- the BarSocket skinner sizes its picture, which is smaller than the socket.
local function _socketed(button, spec)
    button._iconSize = spec.iconSize
    function button:SetActive(on) HDG.Theme:SetState(self, { active = on }) end
end

local function buildCloseButton(parent, spec)
    local button = _makeSquareButton(parent, spec.size)
    if not button.CreateTexture then return button end   -- mock env
    local onBar = spec.skin == "BarSocket"
    local idle, hovered = onBar and "bar.icon" or "text.dim", onBar and "bar.iconOver" or "text.heading"

    local icon = button:CreateTexture(nil, "ARTWORK")
    icon:SetSize(spec.iconSize, spec.iconSize)
    icon:SetPoint("CENTER")
    -- Close-button atlas is fixed by the `close = true` variant; not a
    -- defensive fallback. A close button that wasn't `XMarksTheSpot`
    -- would be a different kind (atlas button), not a config of this one.
    icon:SetAtlas("XMarksTheSpot")
    -- Toned through the Theme, so a scheme switch re-tints the X (a one-off
    -- tint held the old scheme until the mouse passed over it).
    HDG.UI.ToneTexture(icon, idle)
    button.icon = icon
    if onBar then _socketed(button, spec) end

    _attachIconHoverTint(button, function(btn) return btn.icon end, idle, hovered)
    return button
end

-- (Legacy `closebutton` kind retired in #10.6 -- LayoutConfig panels use
--  kind="button" with options.close = true.)

-- Public constructor, for the hand-built dialogs that have no LayoutConfig entry
-- to declare `close = true` on (the quantity picker). Same widget the declarative
-- path builds, so every X in the addon is the one atlas at one tint.
function HDG.UI:CloseButton(parent, size, iconSize)
    return buildCloseButton(parent, { size = size or 22, iconSize = iconSize or 12 })
end

-- ===== IconButton: 3-state Blizzard atlas button (HDG MakeIconButton pattern)
-- Use for header tab toggles where an icon reads cleaner than a text label.
-- Spec atlasBase = "decor-controls-settings" expects three atlases to exist:
--   <base>-default | <base>-pressed | <base>-active
-- SetActive(bool) swaps the normal atlas to -active so the button reads
-- its toggle state without relying on text prefixes.

-- Tooltip wiring shared by both icon-button factories. Delegates to the
-- TooltipEngine (HookScripts -- composes with the atlas hover-color OnEnter
-- in buildAtlasButton). Per spec section 17.3, this is the standard shape:
-- declare the tooltip data, engine drives GameTooltip.
local function attachIconTooltip(button, spec)
    local tip = spec.tooltip
    if not tip then return end
    if type(tip) == "string" then
        HDG.TooltipEngine:Attach(button, { title = tip, anchor = "ANCHOR_BOTTOMRIGHT" })
    else
        HDG.TooltipEngine:Attach(button, {
            title  = tip.title,
            body   = tip.body,
            anchor = tip.anchor or "ANCHOR_BOTTOMRIGHT",
        })
    end
end

-- AtlasButton: SINGLE-base Blizzard atlas button (3 suffixes:
-- -default / -pressed / -active). SetActive(bool) swaps the normal atlas
-- to "<base>-active". Use for tab-toggles where one atlas family covers
-- both states (e.g. decor-controls-settings, decor-placement-list).
local function buildAtlasButton(parent, spec)
    local button = _makeSquareButton(parent, spec.size)
    local base = spec.atlas
    button._iconBase   = base
    button._iconActive = false
    _setButtonAtlases(button, base .. "-default", base .. "-pressed", base .. "-active")

    function button:SetActive(state)
        self._iconActive = state and true or false
        self:SetNormalAtlas(self._iconBase .. (self._iconActive and "-active" or "-default"))
    end

    attachIconTooltip(button, spec)
    return button
end

-- IconButton: explicit normal/highlight atlas names (NOT the
-- -default/-pressed/-active suffix convention buildAtlasButton uses). The
-- atlases ARE the art (e.g. a minimap POI glyph), so `_ownedArt` tells the
-- Button Skinner to skip vertex-tinting -- otherwise the scheme would recolour
-- the coloured glyph. Normal = default state; highlight shows on hover/press.
local function buildIconButton(parent, spec)
    local button = _makeSquareButton(parent, spec.size)
    button._ownedArt = true
    if spec.normalTexture then
        -- Content-icon from a fileID (e.g. a game item icon) rather than an
        -- atlas. Same _ownedArt skip-tint contract as the atlas path so the
        -- scheme doesn't recolour the icon.
        button:SetNormalTexture(spec.normalTexture)
    else
        _setButtonAtlases(button, spec.normalAtlas,
            spec.highlightAtlas or spec.normalAtlas,
            spec.highlightAtlas or spec.normalAtlas)
    end
    if spec.skin == "BarSocket" then _socketed(button, spec) end
    -- Tooltip is wired centrally by the Layout build chokepoint (recipe-only).
    return button
end

-- ToggleButton: TWO-base Blizzard atlas button. Default state uses
-- spec.atlas; active state swaps to spec.activeAtlas entirely. Both bases
-- ship with -default and -highlight suffixes (no -pressed; pressed falls
-- back to highlight). Optional rotation in radians applies to all three
-- texture states. Use for direction toggles (arrow-down <-> arrow-up,
-- expanded <-> collapsed, etc).
local function buildToggleButton(parent, spec)
    local button = _makeSquareButton(parent, spec.size)
    button._iconBase       = spec.atlas
    button._iconActiveBase = spec.activeAtlas
    button._iconRotation   = spec.rotation
    button._iconActive     = false

    local function applyRotation(tex)
        if tex and button._iconRotation and tex.SetRotation then
            tex:SetRotation(button._iconRotation)
        end
    end
    local function applyAtlases(self)
        local current = self._iconActive and self._iconActiveBase or self._iconBase
        _setButtonAtlases(self, current .. "-default", current .. "-highlight", current .. "-highlight")
        -- SetAtlas resets the texture state; reapply rotation each time.
        applyRotation(self.GetNormalTexture    and self:GetNormalTexture())
        applyRotation(self.GetPushedTexture    and self:GetPushedTexture())
        applyRotation(self.GetHighlightTexture and self:GetHighlightTexture())
    end
    applyAtlases(button)

    function button:SetActive(state)
        self._iconActive = state and true or false
        applyAtlases(self)
    end

    attachIconTooltip(button, spec)
    return button
end

-- navItem retired; sidebar nav is a TreeList (navNode + NavRow skinner).
-- NavRegion (Theme) is kept -- paints the nav panel background (panel_soft).

-- lumberRadar: circular live-render widget. Construction + per-frame
-- paint live in Modules/HDGR_LumberRadar.lua so this file stays focused
-- on widget-type registration. The build callback constructs the frame
-- chrome (rings, player dot, direction line, blip pool); the dispatch
-- callback feeds the latest blip array + scale into the render module;
-- a throttled OnUpdate ticks the live render at 20fps.
--
-- Binding shape (per spec):
--   binding = { blips = "lumber.blipsForRadar", scale = "lumber.radarScale" }
local function buildLumberRadar(parent, spec)
    local frame = CreateFrame("Frame", nil, parent)
    -- The radar paint module owns sizing internally via R.CONFIG.SIZE;
    -- spec.width/height come from the LayoutConfig and let Layout slot
    -- it correctly in the surrounding cells. SetSize gets called again
    -- inside R:Build to make sure the actual paint surface matches the
    -- radar geometry the projection math expects.
    if spec.width and spec.height then
        frame:SetSize(spec.width, spec.height)
    end
    -- Stash the handles table on the frame so dispatch + OnUpdate can
    -- reach the paint state without a closure over `frame` for each.
    frame._radarHandles = HDG.LumberRadar:Build(frame, { size = spec.width })
    -- Throttled render: accumulate elapsed, fire R:Render when over UPDATE_FREQUENCY.
    frame:SetScript("OnUpdate", function(self, elapsed)
        if not self:IsShown() then return end
        self._updateAccum = (self._updateAccum or 0) + elapsed
        if self._updateAccum < HDG.LumberRadar.UPDATE_FREQUENCY then return end
        self._updateAccum = 0
        HDG.LumberRadar:Render(self._radarHandles)
    end)
    return frame
end

local function dispatchLumberRadar(widget, values)
    if not widget._radarHandles then return end
    HDG.LumberRadar:UpdateData(widget._radarHandles, values)
end

HDG.WidgetTypes:Register("lumberRadar", {
    build    = buildLumberRadar,
    dispatch = { fields = { "blips", "scale" }, push = dispatchLumberRadar },
    -- specFields: binding (selector map for blips + scale), width/height
    -- (from LayoutConfig; passed to R:Build for the paint surface).
    specFields = { "binding", "width", "height" },
})

-- Unified `button` WidgetTypes entry. One spec kind, four internal
-- shapes routed by spec fields:
--
--   spec.close = true              -> close-style (X icon, no template)
--   spec.atlas + spec.activeAtlas  -> toggle (two-base atlas swap)
--   spec.atlas (no activeAtlas)    -> atlas (single-base, 3-suffix atlases)
--   (no spec.atlas)                -> text button (UIPanelButtonTemplate)
--
-- Text buttons participate in the variant + state.active model from #10.3.
-- Icon buttons keep their existing SetActive (atlas swap) -- different
-- physical mechanism but the same conceptual flag.
HDG.WidgetTypes:Register("button", {
    build = function(parent, spec)
        if spec.close then
            return buildCloseButton(parent, spec)
        elseif spec.normalAtlas or spec.normalTexture then
            return buildIconButton(parent, spec)
        elseif spec.atlas and spec.activeAtlas then
            return buildToggleButton(parent, spec)
        elseif spec.atlas then
            return buildAtlasButton(parent, spec)
        end
        -- Chip variant: compact tag-style button, custom factory so font
        -- + padding are first-class instead of fighting UIPanelButtonTemplate.
        if spec.variant == "chip" then
            local button = buildChipButton(parent, spec.text, spec.font)
            button._hdgrVariant = "chip"
            button._textTone   = spec.textTone
            return button
        end
        -- Text-button path: standard template + variant identity.
        local button = HDG.UI:Button(parent, spec.text, spec.font)
        button._hdgrVariant = spec.variant
        -- Optional semantic text tone (e.g. textTone = "error" for the
        -- Hard Reset destructive button). Atlas-path Skinner overrides
        -- the default tertiary text color with semantic.<tone> so the
        -- treatment survives theme swaps without imperative SetTextColor.
        button._textTone = spec.textTone
        if spec.caret then _addCaret(button) end   -- exception(optional): only a button that opens a menu
        -- Declarative `tooltip` works for text buttons too (was icon-only):
        -- no-op when tooltip is nil/false, so existing buttons are unaffected.
        attachIconTooltip(button, spec)
        return button
    end,
    dispatch = { fields = { "text", "enabled", "active", "attention" }, push = dispatchButton },
    skin = "Button",
    -- Close variant SetScripts OnEnter/OnLeave internally; controllers attach
    -- OnClick to every button. Declaring input.events makes the script surface
    -- visible to the validator and triggers the mandatory-destroy check.
    input = { events = { OnClick = true, OnEnter = true, OnLeave = true } },
    destroy = destroyWidget,
    -- Icon-only variants (spec.close / spec.atlas) render an atlas
    -- instead of text -- no `font` role required. Text-button paths (no
    -- atlas/close) do need a font. The validator (Layout) consults this
    -- predicate instead of peeking at the spec itself; spec section 5.
    requiresFont = function(spec)
        return not (spec.close == true or spec.atlas ~= nil or spec.normalAtlas ~= nil or spec.normalTexture ~= nil)
    end,
    specFields = {
        "text", "font", "variant", "textTone",         -- text-button path
        "caret",                                       -- it opens a menu
        "close", "atlas", "activeAtlas", "rotation",   -- icon paths
        "normalAtlas", "highlightAtlas",               -- explicit content-icon (no suffix convention)
        "normalTexture",                               -- content-icon from a fileID (item icons)
        "size", "iconSize", "tooltip",                 -- icon sizing + tooltip
        -- Controller-side identifiers. LayoutConfig stamps these on
        -- dynamically-generated button clusters so the matching Controller
        -- can iterate them by tag at Wire() time (chrome tab buttons,
        -- alts population pills, active-filter chip strip, decor toggle
        -- pair, Mogul profession pill strip). Pure data; the build path
        -- doesn't read them.
        "view", "population", "axis",
        "toggle", "profession",
    },
})

function HDG.UI:EditBox(parent, opts, font)
    opts = opts or {}

    -- Local helper: attach a placeholder FontString to an editbox-shaped
    -- widget. The placeholder shows when the editbox is empty and not
    -- focused; it hides on focus or as soon as the user types. WoW EditBox
    -- has no native placeholder, so we paint one as an OVERLAY FontString.
    local function attachPlaceholder(host, edit, text, placeFn)
        if not (text and text ~= "" and host.CreateFontString) then return end
        local ph = host:CreateFontString(nil, "OVERLAY")
        applyFontToFS(ph, font)
        ph:SetText(text)
        -- Wrap ONLY where there is a second line to wrap into. A single-line
        -- EditBox has none, so a placeholder longer than the box wrapped and
        -- spilled out of the frame instead of being clipped (the pet
        -- search box, 2026-08-25). Multiline boxes still wrap.
        ph:SetWordWrap(opts.multiline == true)
        ph:SetJustifyH("LEFT")
        ph:SetJustifyV("TOP")
        HDG.Theme:Register(ph, "TextDim")
        placeFn(ph)
        local function refresh()
            local hasText = (edit.GetText and edit:GetText() or "") ~= ""
            local focused = edit.HasFocus and edit:HasFocus()
            if hasText or focused then ph:Hide() else ph:Show() end
        end
        if edit.HookScript then  -- exception(false-positive): Frame always has HookScript; mock-fidelity guard
            edit:HookScript("OnEditFocusGained", refresh)
            edit:HookScript("OnEditFocusLost",   refresh)
            edit:HookScript("OnTextChanged",     refresh)
        end
        -- Stash a direct refresh handle so callers can force a re-evaluation
        -- after programmatic SetText. OnTextChanged-via-SetText is not
        -- guaranteed across all WoW client versions, so this is the belt
        -- to the hook's suspenders.
        host._hdgrPlaceholderRefresh = refresh
        edit._hdgrPlaceholderRefresh = refresh
        refresh()
    end

    -- Search chrome: magnifier on the left, clear "x" on the right. Ported from
    -- VN's search box (owner likes it) but using Blizzard's own SearchBoxTemplate
    -- art rather than VN's letter-Q stand-in -- the atlases are
    -- `common-search-magnifyingglass` and `common-search-clearbutton`, and the
    -- template dims the glass to 0.6 when idle and lifts it to 1.0 on focus,
    -- which is the affordance doing the work.
    --
    -- The caller's OnTextChanged is NOT taken: this hooks, so the search wiring
    -- that already owns the box keeps owning it.
    local function attachSearchChrome(host, edit, insetL, insetR)
        local glass = host:CreateTexture(nil, "OVERLAY")
        glass:SetAtlas("common-search-magnifyingglass")   -- exception(boundary): Blizzard atlas
        glass:SetSize(12, 12)
        glass:SetPoint("LEFT", 5, 0)
        glass:SetVertexColor(0.6, 0.6, 0.6)

        local clear = CreateFrame("Button", nil, host)
        clear:SetSize(15, 15)
        clear:SetPoint("RIGHT", -3, 0)
        local x = clear:CreateTexture(nil, "OVERLAY")
        x:SetAtlas("common-search-clearbutton")           -- exception(boundary): Blizzard atlas
        x:SetSize(10, 10)
        x:SetPoint("CENTER")
        x:SetAlpha(0.5)
        clear:SetScript("OnEnter", function() x:SetAlpha(1) end)
        clear:SetScript("OnLeave", function() x:SetAlpha(0.5) end)
        clear:SetScript("OnClick", function()
            edit:SetText("")
            edit:ClearFocus()
            -- SetText does not fire OnTextChanged with userInput, so the search
            -- state would keep the old needle while the box read empty. Tell the
            -- consumer explicitly.
            if edit._hdgrOnClear then edit._hdgrOnClear() end
            if edit._hdgrPlaceholderRefresh then edit._hdgrPlaceholderRefresh() end
        end)
        clear:Hide()

        local function refresh()
            local has = (edit.GetText and edit:GetText() or "") ~= ""
            local focused = edit.HasFocus and edit:HasFocus()
            local lit = (has or focused) and 1 or 0.6
            glass:SetVertexColor(lit, lit, lit)
            if has then clear:Show() else clear:Hide() end
        end
        edit:HookScript("OnTextChanged", refresh)
        edit:HookScript("OnEditFocusGained", refresh)
        edit:HookScript("OnEditFocusLost", refresh)
        edit:SetTextInsets(insetL, insetR, 0, 0)
        host._hdgrSearchRefresh = refresh
        edit._hdgrSearchRefresh = refresh
        refresh()
    end

    -- SINGLE-LINE: bare EditBox with backdrop. Standard WoW pattern -- one
    -- frame, native cursor behaviour, no template wrappers. Chrome comes
    -- from the EditBox theme skinner (canvas bg + visible border).
    if opts.multiline ~= true then
        local box = CreateFrame("EditBox", nil, parent, "BackdropTemplate")
        box:SetAutoFocus(false)
        box:SetMultiLine(false)
        box:SetMaxLetters(opts.maxLetters or 4000)  -- exception(optional): option default
        box:SetJustifyH(opts.justifyH or "LEFT")
        box:SetJustifyV(opts.justifyV or "MIDDLE")
        box:EnableMouse(true)
        box:SetScript("OnEnterPressed", function(eb) eb:ClearFocus() end)
        box:SetScript("OnEscapePressed", function(eb) eb:ClearFocus() end)
        -- Theme:Register owned by Layout via WidgetType.skin = "EditBox".
        applyFontRole(box, font)
        box:SetTextInsets(8, 8, 4, 4)
        -- Focus ring: flip the EditBox skinner to border.focus while focused.
        if box.HookScript then  -- exception(false-positive): Frame always has HookScript; mock-fidelity guard
            box:HookScript("OnEditFocusGained", function() HDG.Theme:SetState(box, { focused = true }) end)
            box:HookScript("OnEditFocusLost",   function() HDG.Theme:SetState(box, { focused = false }) end)
        end
        -- Search chrome first: it sets the text insets the placeholder must clear,
        -- so the hint starts after the magnifier instead of underneath it.
        local padL, padR = 8, 8
        if opts.search == true then
            attachSearchChrome(box, box, 20, 20)
            padL, padR = 20, 20
        end
        attachPlaceholder(box, box, opts.placeholder, function(ph)
            ph:SetPoint("LEFT", padL, 0)
            ph:SetPoint("RIGHT", -padR, 0)
        end)
        return box
    end

    -- MULTI-LINE: ScrollFrame container + auto-growing inner EditBox. Without
    -- the wrapper a multi-line WoW EditBox auto-grows to fit content (no
    -- fixed size, no scroll). InputScrollFrameTemplate is Blizzard's standard
    -- multi-line text input -- ScrollFrame clips to a fixed size, EditBox
    -- inside grows, scrollbar appears when content overflows.
    --
    -- This template is multi-line-only by design. Don't try to use it for
    -- single-line inputs (cursor positioning misbehaves; see git history).
    local container = CreateFrame("ScrollFrame", nil, parent, "InputScrollFrameTemplate")
    container.multiLine = true  -- marker for tests + introspection
    if container.CharCount then container.CharCount:Hide() end  -- exception(boundary): CharCount is an InputScrollFrameTemplate sub-widget; absent in some Blizzard template versions
    -- Theme:Register owned by Layout via WidgetType.skin = "EditBox".
    container:EnableMouse(true)
    local edit = container.EditBox
    if not edit then return container end  -- mock environments without the template

    container:SetScript("OnMouseDown", function() edit:SetFocus() end)

    -- Force EditBox width on container resize. The template's OnSizeChanged
    -- updates the ScrollChild but the EditBox anchored inside doesn't always
    -- propagate -- without this, the EditBox stays at its template default
    -- width (~100px) and any non-space char wraps to the next line. Use
    -- HookScript so we don't overwrite the template's own handler.
    container:HookScript("OnSizeChanged", function(sf, w)
        if sf.EditBox and sf.EditBox.SetWidth then
            sf.EditBox:SetWidth(math.max(1, (w or 0) - 24))  -- room for scrollbar
        end
    end)

    edit:SetAutoFocus(false)
    edit:SetMultiLine(true)
    edit:SetMaxLetters(opts.maxLetters or 4000)  -- exception(optional): option default
    edit:SetJustifyH(opts.justifyH or "LEFT")
    edit:SetJustifyV(opts.justifyV or "TOP")
    applyFontRole(edit, font)

    -- Focus ring: the container is the skinned (EditBox) frame; the inner edit
    -- owns focus, so route SetState to the container.
    if edit.HookScript then  -- exception(false-positive): Frame always has HookScript; mock-fidelity guard
        edit:HookScript("OnEditFocusGained", function() HDG.Theme:SetState(container, { focused = true }) end)
        edit:HookScript("OnEditFocusLost",   function() HDG.Theme:SetState(container, { focused = false }) end)
    end

    attachPlaceholder(container, edit, opts.placeholder, function(ph)
        ph:SetPoint("TOPLEFT", 8, -8)
        ph:SetPoint("RIGHT", -24, 0)  -- leave room for the scrollbar
    end)

    -- Forward SetText / GetText / SetScript / SetFocus / ClearFocus to the
    -- inner editbox so controllers can treat the container as the editbox.
    -- (Layout:Apply still calls SetSize on the container, which is what we
    -- want -- the visible viewport stays the spec'd size.)
    function container:SetText(text)
        edit:SetText(text or "")
        -- Reset scroll so loading a short value after a long one doesn't leave
        -- the viewport scrolled past the new content (would render as a
        -- mostly-empty box with stale top region from the previous content).
        container:SetVerticalScroll(0)
    end
    function container:GetText() return edit:GetText() end
    function container:SetFocus() edit:SetFocus() end
    function container:ClearFocus() edit:ClearFocus() end
    function container:HasFocus() return edit:HasFocus() end
    -- Forward script handlers to the inner edit (where text events fire).
    -- OnSizeChanged stays on the container so the engine's SetSize works.
    local TEXT_EVENTS = {
        OnTextChanged = true, OnEditFocusGained = true, OnEditFocusLost = true,
        OnEnterPressed = true, OnEscapePressed = true, OnTabPressed = true,
        OnTextSet = true, OnChar = true,
    }
    local containerSetScript = container.SetScript
    function container:SetScript(name, fn)
        if TEXT_EVENTS[name] then return edit:SetScript(name, fn) end
        return containerSetScript(self, name, fn)
    end

    return container
end

HDG.WidgetTypes:Register("editbox", {
    build = function(parent, spec)
        return HDG.UI:EditBox(parent, spec, spec.font)
    end,
    dispatch = { fields = { "text", "enabled" }, push = dispatchEditbox },
    skin = "EditBox",
    -- HDG.UI:EditBox SetScripts OnEnterPressed/OnEscapePressed/OnTextChanged
    -- and OnMouseDown (container focus delegate). Declaring input.events
    -- engages the validator's mandatory-destroy check.
    input = {
        events = {
            OnEnterPressed = true, OnEscapePressed = true, OnTextChanged = true,
            OnEditFocusGained = true, OnEditFocusLost = true, OnMouseDown = true,
        },
    },
    destroy = destroyWidget,
    specFields = { "text", "font", "multiline", "placeholder", "search", "maxLetters",
                   "justifyH", "justifyV", "wrap", "tags" },
})

-- Shared MinimalScrollBar polish: hide arrows, refit the track, auto-hide
-- when content fits, theme-tint the thumb. Every scrollbox factory in
-- HDG (the legacy HDG.UI:ScrollBox + the newer CardGrid / ChipStrip /
-- TreeList modules) should call this so scrollbars look consistent
-- across tabs. Vamoose flagged that Styles tab bars looked different --
-- they were skipping these steps because the new modules didn't share
-- the polish path.
function HDG.UI:PolishMinimalScrollBar(scrollBar)
    if not scrollBar then return end
    -- Hide the up/down arrows. Mouse-wheel + drag handles all scrolling.
    if scrollBar.Back    then scrollBar.Back:Hide()    end  -- exception(boundary): Back/Forward/Track are MinimalScrollBar template sub-widgets; absent in some Blizzard template versions
    if scrollBar.Forward then scrollBar.Forward:Hide() end  -- exception(boundary): see scrollBar.Back above
    -- Track is normally anchored between the arrow buttons; with arrows
    -- hidden the track inherits that dead space -- re-anchor to fill the
    -- whole bar height.
    if scrollBar.Track and scrollBar.Track.ClearAllPoints then  -- exception(boundary): Track sub-widget; ClearAllPoints guard = template variant check
        scrollBar.Track:ClearAllPoints()
        scrollBar.Track:SetPoint("TOPLEFT",     scrollBar, "TOPLEFT",     0, 0)
        scrollBar.Track:SetPoint("BOTTOMRIGHT", scrollBar, "BOTTOMRIGHT", 0, 0)
    end
    -- Visibility (hide when content fits) is owned by the managed-visibility
    -- behavior wired in CreateScrollBoxSkeleton, which ALSO reclaims the
    -- scrollbar gutter -- so SetHideIfUnscrollable is no longer set here (it
    -- would only hide the bar, leaving the dead gutter). noScrollBar surfaces
    -- hide the bar manually in the skeleton.
    -- Theme-driven thumb tint: ScrollThumb Skinner reads semantic.accent
    -- and tints the three texture children (Begin/Middle/End). Repaints on
    -- Theme:Reload via the registry.
    if scrollBar.Track and scrollBar.Track.Thumb then  -- exception(boundary): Track.Thumb is a MinimalScrollBar template sub-widget; absent in some Blizzard template versions
        HDG.Theme:Register(scrollBar.Track.Thumb, "ScrollThumb")
    end
end

-- Shared scrollbox+scrollbar skeleton. Returns (host, scrollBox, scrollBar)
-- with the bar already polished. Every HDG scrollbox factory builds on
-- this -- the legacy HDG.UI:ScrollBox (LinearView), HDG.CardGrid
-- (LinearView + multi-cell rows), HDG.ChipStrip (SequenceView), and
-- HDG.TreeList (TreeListView). Each adds its OWN view + initializer
-- on top of the shared frame setup.
--
-- Layout:
--   parent
--     host       (fills parent rect)
--       scrollBox  (TOPLEFT 0,0 -- BOTTOMRIGHT -6, 0 -- 6px gutter for the bar
--                   OR BOTTOMRIGHT 0, 0 when opts.noScrollBar = true)
--       scrollBar  (anchored to scrollBox's right edge, +2 x offset;
--                   permanently hidden when opts.noScrollBar = true)
--
-- opts.noScrollBar (default false): for surfaces where scrolling is
--     never appropriate (chip strips that should wrap, not scroll). The
--     bar is still constructed (some Blizzard ScrollBox internals expect
--     it to exist) but hidden + zero-width + given OnShow no-op so any
--     framework re-show is squashed. The scrollBox claims the gutter
--     too so chips can use the full width.
-- Width reserved at scrollBox.BOTTOMRIGHT for the MinimalScrollBar (anchored
-- at scrollBox.TOPRIGHT + 2). Exported so layout math (and the
-- `/hdgr layout` debug helper) can reason about effective scrollbox width
-- without re-reading the SetPoint magic number.
HDG.UI.SCROLLBOX_SCROLLBAR_RESERVE = HDG.Constants.STYLE.SCROLLBAR_RESERVE

function HDG.UI:CreateScrollBoxSkeleton(parent, opts)
    opts = opts or {}
    local host = CreateFrame("Frame", nil, parent)
    local scrollBox = CreateFrame("Frame", nil, host, "WowScrollBoxList")
    scrollBox:SetPoint("TOPLEFT", 0, 0)
    if opts.noScrollBar then
        scrollBox:SetPoint("BOTTOMRIGHT", 0, 0)
    else
        scrollBox:SetPoint("BOTTOMRIGHT", -HDG.UI.SCROLLBOX_SCROLLBAR_RESERVE, 0)
    end
    local scrollBar = CreateFrame("EventFrame", nil, host, "MinimalScrollBar")
    scrollBar:SetPoint("TOPLEFT", scrollBox, "TOPRIGHT", 2, 0)
    scrollBar:SetPoint("BOTTOMLEFT", scrollBox, "BOTTOMRIGHT", 2, 0)
    self:PolishMinimalScrollBar(scrollBar)
    if opts.noScrollBar then
        scrollBar:Hide()
        scrollBar:SetWidth(1)
        -- Defend against ScrollBox internals re-showing the bar
        -- (SetHideIfUnscrollable + AddManagedScrollBarVisibilityBehavior
        -- + RegisterCallback all try to toggle visibility).
        scrollBar:SetScript("OnShow", function(self) self:Hide() end)
    elseif opts.fixedGutter then
        -- Constant-gutter mode (fixed-width sidebars, e.g. the nav). The
        -- scrollBox keeps its static -RESERVE BOTTOMRIGHT (set above) FOREVER --
        -- no managed reclaim swap -- so the content width never changes when the
        -- bar shows/hides. This kills the horizontal "flap" (content reflowing
        -- 6px wider/narrower as HasScrollableExtent crosses the threshold during
        -- boot) that wrapped fixed-width nav labels to two lines. The bar still
        -- auto-hides when the list fits (SetHideIfUnscrollable); the leftover
        -- 6px gutter is invisible on a dark chrome panel. Use ONLY for
        -- fixed-width surfaces -- content panels want the reclaim (else branch).
        if scrollBar.SetHideIfUnscrollable then scrollBar:SetHideIfUnscrollable(true) end  -- exception(boundary): SetHideIfUnscrollable absent in some Blizzard scrollbar template versions
    else
        -- Managed scrollbar visibility + GUTTER RECLAIM. The behavior owns the
        -- bar's show/hide (from HasScrollableExtent) AND swaps the scrollBox
        -- anchors: `withBar` reserves the gutter so rows clear the bar; when
        -- content fits and the bar hides, `withoutBar` extends the scrollBox to
        -- the full host width (no dead gutter). Pattern from
        -- Blizzard_Communities/GuildPerks.lua. Safe to wire pre-view: the Init
        -- force-eval reads GetDerivedExtent (0 with no view) -> not scrollable
        -- -> withoutBar; it re-evaluates on OnLayout once the factory sets the
        -- view + data.
        if _G.CreateAnchor and _G.ScrollUtil and _G.ScrollUtil.AddManagedScrollBarVisibilityBehavior then  -- exception(boundary): CreateAnchor + ScrollUtil are FrameXML globals; absent in headless test mock
            local R = HDG.UI.SCROLLBOX_SCROLLBAR_RESERVE
            local withBar = {
                _G.CreateAnchor("TOPLEFT",     host, "TOPLEFT",      0, 0),
                _G.CreateAnchor("BOTTOMRIGHT", host, "BOTTOMRIGHT", -R, 0),
            }
            local withoutBar = {
                _G.CreateAnchor("TOPLEFT",     host, "TOPLEFT",     0, 0),
                _G.CreateAnchor("BOTTOMRIGHT", host, "BOTTOMRIGHT", 0, 0),
            }
            _G.ScrollUtil.AddManagedScrollBarVisibilityBehavior(scrollBox, scrollBar, withBar, withoutBar)
        end
    end
    -- Stash scrollBox on host so module consumers (which receive the host
    -- as their public "widget" surface) can reach the scrollBox for
    -- SetDataProvider / view operations without an extra arg.
    host._scrollBox = scrollBox
    host._scrollBar = scrollBar
    return host, scrollBox, scrollBar
end

-- Re-initialize a single row whose selection state just changed. Walks
-- the active view to find the registered initializer for elementData and
-- re-invokes it on the row frame. Falls back to ReinitializeFrames() when
-- (a) the frame isn't currently visible (scrolled out of view), or (b)
-- the view doesn't expose the initializer API. The fallback is cheap --
-- bounded by visible viewport row count.
--
-- Public on HDG.UI so SelectionBehavior consumers (ScrollBox, TreeList,
-- future list widgets) share one implementation.
function HDG.UI._ReinitSelectionRow(scrollBox, elementData)
    local frame = scrollBox:FindFrame(elementData)
    if not (frame and scrollBox.GetView) then
        scrollBox:ReinitializeFrames()
        return
    end
    local view = scrollBox:GetView()
    if not (view and view.InvokeInitializer and view.GetElementInitializer) then
        scrollBox:ReinitializeFrames()
        return
    end
    local initializer = view:GetElementInitializer(elementData)
    if not initializer then
        scrollBox:ReinitializeFrames()
        return
    end
    view:InvokeInitializer(frame, initializer)
end


-- ===== Selection reveal ======================================================
-- Scroll a Store-selected row into view. Two-phase, like NavController:
-- RevealActive: WireStoreSelectionSync's sync runs from the BIND stage (SetItems)
-- and from a Store subscriber, both BEFORE the LAYOUT stage has sized the list,
-- and scrolling against the outgoing extent picks the wrong offset -- so the
-- sync only QUEUES the host here. Two drains, one queue: MainFrame's
-- SelectionReveal stage flushes after Layout on the same pass (same-frame reveal
-- when a pass follows), and a coalesced RunNextFrame flush guarantees the drain
-- regardless -- Store subscribers fan out in pairs() order, so the sync can run
-- AFTER the pipeline subscriber for its notification, and a pass under combat
-- lockdown or the MAIN_WINDOW_OPENING pass skips the stage entirely. Without the
-- next-frame drain a queued reveal outlived its frame and yanked a list the
-- player had since scrolled. Hidden lists are dropped, not scrolled: their
-- extent is stale until their view is shown. Keyed by scroll box; the predicate
-- re-resolves the row at flush time because a SetItems in between may have
-- replaced the provider and its eds.
local _pendingReveals, _revealFlushScheduled = {}, false

function HDG.UI.QueueSelectionReveal(scrollBox, predicate)
    _pendingReveals[scrollBox] = predicate
    if _revealFlushScheduled then return end
    _revealFlushScheduled = true
    _G.RunNextFrame(HDG.UI.FlushSelectionReveals)
end

function HDG.UI.FlushSelectionReveals()
    _revealFlushScheduled = false
    local pending = _pendingReveals
    _pendingReveals = {}
    for scrollBox, predicate in pairs(pending) do
        if scrollBox:IsVisible() then
            -- AlignNearest = shortest hop, and a no-op when the row is already fully
            -- in view. noInterpolation: the row was selected by a click, the list
            -- should be there, not travelling.
            scrollBox:ScrollToElementDataByPredicate(predicate, ScrollBoxConstants.AlignNearest, 0, true)
            if scrollBox._standingHeading then scrollBox._standingHeading(predicate) end   -- exception(optional): only Recipes' lists keep a heading over the top row
        end
    end
end

-- For a list whose rows ask what is selected while they paint (the picture grids, the Pets
-- names), where WireStoreSelectionSync stamps it on the row instead. The returned function
-- takes each new selection: the shown list repaints and scrolls to it, unless keepScroll. A
-- hidden list has nothing to push when it comes back (its items did not change), so it
-- repaints then, and scrolls only when the selection is not the one it last showed.
-- `matches(ed, key)` must be false for a nil key.
function HDG.UI.SelectionMarks(widget, scrollBox, matches)
    local key, shownKey, stale
    local function repaint(reveal)
        stale, shownKey = false, key
        scrollBox:ReinitializeFrames()
        if reveal then
            HDG.UI.QueueSelectionReveal(scrollBox, function(ed) return matches(ed, key) end)
        end
    end
    widget:HookScript("OnShow", function()
        if stale then repaint(key ~= shownKey) end
    end)
    return function(newKey, keepScroll)
        key = newKey
        if scrollBox:IsVisible() then repaint(not keepScroll) else stale = true end
    end
end

-- Does an invalidation list name `path` itself (not "*", not a parent)?
local function _invalidationNames(invalidation, path)
    if type(invalidation) ~= "table" then return false end
    for _, p in ipairs(invalidation) do
        if p == path then return true end
    end
    return false
end

function HDG.UI:ScrollBox(parent, opts)
    opts = opts or {}

    -- 6px gutter -- the scrollBox is inset just enough that row content
    -- (with its own 4px right padding) doesn't reach under the scrollbar
    -- thumb. The MinimalScrollBar template is ~10px wide so the bar
    -- bleeds a few pixels past the host's right edge into the panel's
    -- inset chrome area; visually acceptable given how subtle the bar is.
    -- Tighter than the 14px reservation we used initially -- more content
    -- per scrollbox, no clipped text.
    local host, scrollBox, scrollBar = self:CreateScrollBoxSkeleton(parent)

    local view = CreateScrollBoxListLinearView(0, 0, 0, 0, opts.spacing or 0)  -- exception(optional): no spacing default
    if type(opts.rowHeight) == "function" then
        view:SetElementExtentCalculator(opts.rowHeight)
    elseif type(opts.rowHeight) == "number" then
        view:SetElementExtent(opts.rowHeight)
    else
        error("ScrollBox: opts.rowHeight is required (number or function)", 2)
    end

    view:SetElementInitializer(opts.template or "Button", function(row, elementData)
        if row.SetWidth and scrollBox.GetWidth then  -- exception(false-positive): Frame always has SetWidth/GetWidth; mock-fidelity guard
            row:SetWidth(scrollBox:GetWidth())
        end
        -- Centralized zebra parity (HDG-ADR-025 row painting): stamp the row's
        -- 1-based DATA-index parity so the RowChrome skinner can stripe even
        -- rows. Runs before the consumer Configure so its
        -- Theme:Register(row, "RowChrome", ...) repaints with the right parity.
        -- Rows built on other paths (TreeList/nav, CardGrid) never reach here,
        -- so they stay flat -- which is the intended scope (data lists only).
        -- exception(boundary): GetDataProvider/FindIndex are Blizzard ScrollBox APIs and
        -- are absent under the headless test mock.
        local provider = scrollBox.GetDataProvider and scrollBox:GetDataProvider()
        local idx = provider and provider.FindIndex and provider:FindIndex(elementData)
        -- opts.zebra = false: a list that carries its own structure (headings, two-line
        -- rows) stays flat. Header bands and the selected wash are not parity, and stay.
        row._zebraAlt = opts.zebra ~= false and idx ~= nil and idx % 2 == 0   -- exception(optional): zebra declared in scrollbox specFields; absent = banded
        if opts.initializer then
            opts.initializer(row, elementData)
        end
    end)

    if opts.resetter then
        view:SetElementResetter(opts.resetter)
    end

    ScrollUtil.InitScrollBoxListWithScrollBar(scrollBox, scrollBar, view)

    local provider = CreateDataProvider()
    SetDataProvider(scrollBox, provider)

    host.scrollBox = scrollBox
    host.scrollBar = scrollBar
    host.view = view
    host.provider = provider

    -- Optional SelectionBehaviorMixin. Caller passes `opts.selection = true`
    -- or `opts.selection = { deselectable = true, multi = false }`. We always
    -- run Intrusive so `elementData.selected` is stamped directly -- row
    -- initializers can branch on `ed.selected` without consulting the
    -- behavior, matching how `isFavorite` / `isCollected` flow through
    -- decor.items today. Replaces the Store-round-trip-per-click highlight:
    -- the data provider no longer needs to be invalidated to repaint the
    -- selected row, so the items selector can drop `selectedItemID` from its
    -- reads. (The SelectionBehaviorMixin migration is complete addon-wide.)
    if opts.selection and _G.ScrollUtil and _G.ScrollUtil.AddSelectionBehavior then
        local selOpts = type(opts.selection) == "table" and opts.selection or {}
        local Flags   = _G.SelectionBehaviorFlags or {}
        local flagArgs = { Flags.Intrusive }
        -- opts default: deselectable is on unless the caller explicitly opts out.
        if selOpts.deselectable == nil or selOpts.deselectable then flagArgs[#flagArgs+1] = Flags.Deselectable end
        if selOpts.multi then flagArgs[#flagArgs+1] = Flags.MultiSelect end
        host.selectionBehavior = _G.ScrollUtil.AddSelectionBehavior(scrollBox, unpack(flagArgs))

        -- Mirror Blizzard's ProfessionsRecipeList pattern: when selection
        -- changes the behavior fires OnSelectionChanged (twice on swap --
        -- once with selected=false for the old ed, once selected=true for
        -- the new). Find the affected frame and re-run the row initializer
        -- so Configure re-reads ed.selected and repaints chrome. Without
        -- this hook the click only updates the ed.selected stamp -- the
        -- row's visuals stay stale until something else triggers a refresh
        -- (filter change, scroll, etc.).
        if _G.SelectionBehaviorMixin and _G.SelectionBehaviorMixin.Event then  -- exception(boundary): SelectionBehaviorMixin is FrameXML; nil in headless test mock
            host.selectionBehavior:RegisterCallback(
                _G.SelectionBehaviorMixin.Event.OnSelectionChanged,
                function(_, elementData, _selected)
                    HDG.UI._ReinitSelectionRow(scrollBox, elementData)
                end, host)
        end
    end

    function host:SetItems(items, retainScroll)
        local newProvider = CreateDataProvider(items or {})
        SetDataProvider(self.scrollBox, newProvider, retainScroll and ScrollBoxConstants and ScrollBoxConstants.RetainScrollPosition or nil)
        self.provider = newProvider
        HDG.UI.RestoreListScroll(self, self.scrollBox)
        -- Selection re-sync: behavior's internal pointer is now stale (old
        -- eds gone, new eds in their place). Controllers that want to restore
        -- a Store-tracked selection after a filter change call
        -- host:SyncSelection(predicate) below.
        return newProvider
    end

    -- Re-apply a Store-tracked selection after a data-provider replacement.
    -- `predicate(ed) -> bool` walks the new provider; the first match is
    -- handed to SelectElementData (Intrusive flag stamps ed.selected so the
    -- next row Configure sees it). Returns the matched ed or nil. Caller is
    -- responsible for choosing what to do on nil (clear, keep stale, etc).
    function host:SyncSelection(predicate)
        if not (self.selectionBehavior and self.provider and predicate) then return nil end
        local match
        self.provider:ForEach(function(ed)
            if not match and predicate(ed) then match = ed end
        end)
        if match then
            self.selectionBehavior:SelectElementData(match)
        else
            self.selectionBehavior:ClearSelections()
        end
        return match
    end

    -- A list that holds several picks: stamp each row's `pickState` from
    -- `stateOf(ed)` (nil = not picked) and repaint the rows in view once. The
    -- SelectionBehavior would repaint per row, and Select all is 2,000 of them.
    -- Returns the row `isFocus` names, or nil when it is filtered out.
    function host:StampPicks(stateOf, isFocus)
        if not self.provider then return nil end   -- exception(nullable): a closed window's list holds no rows
        local changed, focus = false, nil
        self.provider:ForEach(function(ed)
            local pickState = stateOf(ed)
            if ed.pickState ~= pickState then ed.pickState, changed = pickState, true end
            if isFocus(ed) then focus = ed end
        end)
        if changed then self.scrollBox:ReinitializeFrames() end
        return focus
    end

    -- Bind the SelectionBehavior to a Store-tracked id. Wires both seams:
    --   (a) every SetItems/Refresh re-syncs the behavior to the current
    --       Store id (handles filter changes that replace the provider).
    --   (b) every Store invalidation of `statePath` re-syncs the behavior
    --       (handles a Store-driven selection change without a data refresh
    --       -- e.g. row click -> dispatch action -> we land here).
    -- Both seams also REVEAL the selected row (UI.QueueSelectionReveal).
    -- SelectElementData only stamps + highlights; it never scrolls, so a vendor
    -- jumped to from another window sat highlighted ten screens down (ReganB,
    -- Discord 2026-09-11). Reveal rule, both seams: the selection MOVED (id
    -- differs from the one last revealed), or the Store notification names this
    -- very path (a re-select of the same row from another window). A "*" or
    -- parent-path invalidation (window open, a filter reset, a layout delete)
    -- with the same id is a re-push that kept the selection -- as is a search
    -- keystroke or a catalog tick -- and never yanks the list back to it.
    -- `matchFn` must return false for a nil id: "nothing selected" matches
    -- nothing (a bare `ed.x == id` matched header rows that carry no id).
    -- `statePath` is the dotted Store path (e.g. "session.ui.decor.selectedItemID").
    -- `matchFn(ed, id)` returns true if the elementData represents the id.
    -- Caller pins the returned subscribe token to a frame's lifetime via
    -- the host frame itself (the closure keeps `host` alive; teardown
    -- happens when the addon unloads).
    -- `pickStates` (optional) makes it a list of several picks: called per sync, it
    -- returns the stateOf(ed) StampPicks reads, and statePath's id is the pick the
    -- preview shows. An action that retains the scroll (DECOR_PICK) reveals nothing.
    function host:WireStoreSelectionSync(statePath, matchFn, pickStates)
        if not ((self.selectionBehavior or pickStates) and statePath and matchFn) then return end
        local function read()
            local node = HDG.Store:GetState()
            for segment in statePath:gmatch("[^.]+") do
                node = node and node[segment]
                if node == nil then return nil end
            end
            return node
        end
        local function sync(invalidation, actionType)   -- both nil on the provider re-push seam
            local id = read()
            local predicate = function(ed) return matchFn(ed, id) end
            local match
            if pickStates then match = self:StampPicks(pickStates(), predicate)
            else match = self:SyncSelection(predicate) end
            if not match then return end
            if id == self._revealedSelectionID and not _invalidationNames(invalidation, statePath) then return end
            self._revealedSelectionID = id
            if pickStates and actionType and HDG.Store:GetActionMeta(actionType).retainsScroll then return end
            HDG.UI.QueueSelectionReveal(self.scrollBox, predicate)
        end
        -- (a) Hook the provider-swap path. hooksecurefunc on the host method.
        hooksecurefunc(self, "SetItems", function() sync(nil) end)
        hooksecurefunc(self, "Refresh", function() sync(nil) end)
        -- (b) Store invalidation path. HDG.Paths.MatchesAny handles "*" too.
        self._selectionStoreToken = HDG.Store:Subscribe(function(actionType, invalidation)
            if HDG.Paths.MatchesAny({ statePath }, invalidation) then sync(invalidation, actionType) end
        end)
    end

    function host:Refresh(items)
        if self.provider and self.provider.Flush and self.provider.InsertTable then
            self.provider:Flush()
            if items and #items > 0 then
                self.provider:InsertTable(items)
            end
            return self.provider
        end

        return self:SetItems(items, true)
    end

    -- Custom ApplyLayout: position + force the inner WowScrollBoxList to
    -- recompute its viewport. WowScrollBoxList listens to OnSizeChanged on
    -- its own frame, but the host -> scrollBox propagation can lag a frame;
    -- calling :Update() (or re-applying the data provider) here guarantees
    -- the visible row range expands to fill the new rect immediately.
    function host:ApplyLayout(region)
        if not region then return end
        self:ClearAllPoints()
        self:SetPoint("TOPLEFT", region.x, -region.y)
        self:SetSize(region.width, region.height)
        local sb = self.scrollBox
        if sb then
            if sb.Update then sb:Update()  -- exception(boundary): scrollBox exposes Update or FullUpdate depending on Blizzard template version
            elseif sb.FullUpdate then sb:FullUpdate() end
        end
    end

    return host
end

-- `selection` on a scrollbox or treeList: true, or the SelectionBehavior flags
-- it sets, as booleans.
local SELECTION_FIELDS = { deselectable = true, multi = true }
local function checkSelectionSpec(spec)
    local sel = spec.selection
    if sel == nil or sel == true then return nil end
    if type(sel) ~= "table" then return "selection must be true or { deselectable, multi }" end
    for k, v in pairs(sel) do
        if not SELECTION_FIELDS[k] or type(v) ~= "boolean" then
            return ("selection.%s: only deselectable and multi, each true or false"):format(tostring(k))
        end
    end
end

HDG.WidgetTypes:Register("scrollbox", {
    release = function(widget)
        HDG.UI.ReleaseListData(widget, widget.scrollBox)
        widget.provider = nil
    end,
    build = function(parent, spec)
        local rowKind = spec.rowKind

        -- Single source for row definition: HDG.Rows registry contains the
        -- full shape (font, height) + behaviour (factory) in one entry. The
        -- validator guarantees the entry + its factory exist when rowKind set.
        local row, def
        if rowKind then
            def = HDG.Rows:Get(rowKind)
            if not def then
                error(("scrollbox factory: row %q not registered in HDG.Rows"):format(rowKind), 2)
            end
            row = def.factory(def)
        end

        local scrollOpts = {
            rowHeight = (def and def.height) or spec.rowHeight,
            spacing   = spec.spacing,
            template  = spec.template,
            zebra     = spec.zebra,   -- false = no even-row band (HDG.UI:ScrollBox)
            -- Propagate SelectionBehavior from the spec. Without this
            -- `selection = true` would silently no-op because HDG.UI:ScrollBox
            -- never sees the flag.
            selection = spec.selection,
        }
        if not scrollOpts.rowHeight then
            error("scrollbox factory: rowHeight required (set via row entry in HDG.Rows or spec.rowHeight)", 2)
        end
        if row then
            scrollOpts.initializer = row.Configure
            scrollOpts.resetter    = row.Reset
        end

        local box = HDG.UI:ScrollBox(parent, scrollOpts)
        if box then
            box.rowKind = rowKind
            -- Stash the row def so dispatchScrollbox can call its key()
            -- function for nil + collision detection (spec section 10
            -- rules 5 + 6). Layout's BindingEngine.Apply pushes items
            -- through dispatchScrollbox -> SetItems; we validate there.
            box._hdgrRowDef = def
            -- Theme:Register owned by Layout via WidgetType.skin = "Frame".
        end
        return box
    end,
    dispatch = { fields = { "items" }, push = dispatchScrollbox },
    skin = "Frame",
    checkSpec = checkSelectionSpec,
    specFields = { "rowKind", "rowHeight", "spacing", "template", "selection", "zebra" },
})

-- ===== cardGrid: multi-cell-per-row scrollbox =============================
-- Wraps HDG.CardGrid (Modules/HDGR_CardGrid.lua) so LayoutConfig can
-- declare a card-grid the same way it declares a scrollbox. The grid
-- behaves like a scrollbox but each scrollbox row holds N cells.
--
-- Spec shape:
--   kind = "cardGrid",
--   binding = "<selector returning flat items[]>",
--   options = {
--       cellKind     = "stylesCuratorTile",  -- registered via
--                                            -- HDG.CardGrid:RegisterCellKind
--       cellsPerRow  = 6,
--       cellSize     = 80,
--       cellSpacing  = 4,
--       rowSpacing   = 4,
--   }
--
-- Like the scrollbox widget, the binding pushes `items` through
-- dispatchCardGrid which calls scrollBox:SetItemsCardGrid(items).
-- Action-meta-driven scroll-retain decision. Default = reset to top (HDG's
-- canonical behavior; "tier / filter / style changes can leave the user
-- staring at an empty region"). Actions opt into retain via
-- `retainsScroll = true` in their Init.lua meta entry -- typically those
-- that tweak in-place (select item, toggle multi-select, hover, etc.)
-- without changing the underlying dataset.
local function _shouldRetainScroll(dispatchCtx)
    local actionType = dispatchCtx and dispatchCtx.actionType
    if not actionType then return false end
    local meta = HDG.Store:GetActionMeta(actionType)
    return meta and meta.retainsScroll == true
end

-- Optional live fields: `cellSize` re-sizes every tile (the companion's tile
-- size setting) and `columns` holds exactly that many tiles per row, centred.
-- Either one changing re-lays the same items, so it bypasses the same-items
-- short-circuit.
local function _applyGridShape(widget, values)
    local changed = false
    if values.cellSize ~= nil and values.cellSize ~= widget._cardGridCfg.cellSize then
        HDG.CardGrid:SetCellSize(widget, values.cellSize)
        changed = true
    end
    if values.cellHeight ~= nil and values.cellHeight ~= widget._cardGridCfg.cellHeight then
        HDG.CardGrid:SetCellHeight(widget, values.cellHeight)
        changed = true
    end
    if values.columns ~= nil and values.columns ~= widget._cardGridColumns then
        changed = true
    end
    if values.columns ~= nil then HDG.CardGrid:SetColumns(widget, values.columns) end
    return changed
end

local function dispatchCardGrid(widget, values, dispatchCtx)
    if values.items == nil or not widget._cardGridCfg then return end
    local reshaped = _applyGridShape(widget, values)
    if _sameItems(widget, values.items) and not reshaped then return end
    HDG.CardGrid:SetItems(widget, values.items, _shouldRetainScroll(dispatchCtx))
end

HDG.WidgetTypes:Register("cardGrid", {
    release = function(widget) HDG.UI.ReleaseListData(widget, widget._scrollBox) end,
    build = function(parent, spec)
        if not (HDG.CardGrid.Create) then
            error("cardGrid factory: HDG.CardGrid module not loaded", 2)
        end
        local box, _bar = HDG.CardGrid:Create(parent, {
            cellKind    = spec.cellKind,
            cellSize    = spec.cellSize,
            cellHeight  = spec.cellHeight,
            cellSpacing = spec.cellSpacing,
            rowSpacing  = spec.rowSpacing,
            iconInset   = spec.iconInset,
            -- Constant-width scrollbar gutter: a grid with a live `columns`
            -- binding needs it (HDG.CardGrid:SetColumns).
            fixedGutter = spec.fixedGutter,
            -- cellsPerRow is now advisory (SequenceView wraps based on
            -- actual container width + per-element cellSize). LayoutConfig
            -- entries that still pass it are no-ops.
        })
        return box
    end,
    dispatch = { fields = { "items", "cellSize", "cellHeight", "columns" }, push = dispatchCardGrid },
    skin = "Frame",
    resolveCellKind = function(name) return HDG.CardGrid:GetCellKind(name) end,
    specFields = { "cellKind", "cellSize", "cellHeight", "cellSpacing", "rowSpacing", "cellsPerRow", "iconInset", "fixedGutter" },
})

-- ===== pictureWall: a few pictures that share a box out between them ========
-- Every picture the same size, as large as the box allows for `columns` across. For a
-- handful (the Decor screen's selection, Full view's strip); a long list is a cardGrid.
-- Pictures are drawn by a registered CardGrid cellKind.
local function _layoutWall(widget)
    local n, cols, gap = widget._shown, widget._columns, widget._gap
    local w, h = widget:GetWidth(), widget:GetHeight()
    if n == 0 or w <= 0 or h <= 0 then return end   -- exception(boundary): frame geometry 0 before first layout
    local rows = math.ceil(n / cols)
    local cw, ch = (w - gap * (cols - 1)) / cols, widget._rowHeight or (h - gap * (rows - 1)) / rows   -- exception(optional): rowHeight is in specFields; absent = the rows share the height
    for i = 1, n do
        local cell, col, row = widget._cells[i], (i - 1) % cols, math.floor((i - 1) / cols)
        cell:SetSize(cw, ch)
        cell:ClearAllPoints()
        cell:SetPoint("TOPLEFT", widget, "TOPLEFT", col * (cw + gap), -row * (ch + gap))
    end
end

local function _wallCell(widget, i, kind)
    local cell = widget._cells[i]
    if not cell then
        cell = CreateFrame(kind.template, nil, widget)
        widget._cells[i] = cell
    elseif kind.resetFunc then
        kind.resetFunc(nil, cell)
    end
    return cell
end

-- With rows of a set height the wall is as tall as they are: height = "auto" reads this.
local function _measureWall(widget)
    local rows = math.ceil(widget._shown / widget._columns)
    widget._intrinsicHeight = math.max(1, rows * (widget._rowHeight + widget._gap) - widget._gap)
end

local function dispatchPictureWall(widget, values)
    if values.columns then widget._columns = values.columns end   -- exception(optional): a strip's columns are its spec's
    if values.items then
        local kind = HDG.CardGrid:GetCellKind(widget._cellKind)
        for i, ed in ipairs(values.items) do
            local cell = _wallCell(widget, i, kind)
            kind.initFunc(cell, ed, widget._cfg)
            cell:Show()
        end
        for i = #values.items + 1, #widget._cells do widget._cells[i]:Hide() end
        widget._shown = #values.items
        if widget._rowHeight then _measureWall(widget) end   -- exception(optional): as in _layoutWall
    end
    _layoutWall(widget)
end

HDG.WidgetTypes:Register("pictureWall", {
    build = function(parent, spec)
        local wall = CreateFrame("Frame", nil, parent)
        wall._cells, wall._shown, wall._cfg = {}, 0, {}
        wall._cellKind, wall._gap, wall._columns = spec.cellKind, spec.gap, spec.columns or 1   -- exception(optional): columns can come from the binding instead
        wall._rowHeight = spec.rowHeight
        wall:SetScript("OnSizeChanged", _layoutWall)
        return wall
    end,
    dispatch = { fields = { "items", "columns" }, push = dispatchPictureWall },
    input = { events = { OnSizeChanged = true } },
    destroy = destroyWidget,
    requiresFont = function() return false end,
    resolveCellKind = function(name) return HDG.CardGrid:GetCellKind(name) end,
    specFields = { "cellKind", "gap", "columns", "rowHeight" },
})

-- ===== filmstrip: horizontal single-row scrollable cell strip ==============
-- A horizontal filmstrip for a small ORDERED list where wrapping into rows is
-- wrong -- e.g. the companion's "Recent placements" (newest on the LEFT). Plain
-- ScrollFrame (mouse-wheel scrolls one cell at a time -- the proven HouseTab
-- trophy-shelf pattern), laying each item out left-to-right instead of the
-- cardGrid's wrap-and-vertical-scroll. Renders each item via a registered
-- CardGrid cellKind so it reuses companionGridCell's icon/tooltip/chrome; cells
-- are cached + reused across pushes (the list is small + capped). Items carry a
-- `key`: the strip scrolls back to the start only when the first item's key
-- changes (something new arrived on the left). Any other re-push -- a house
-- tick, the cost toggle -- keeps the player's place.
local function _placeFilmCell(widget, i, ed, kindDef)
    local content, cells, cfg = widget._filmContent, widget._filmCells, widget._filmCfg
    local cell = cells[i]
    local isNew = not cell
    if isNew then
        cell = CreateFrame("Button", nil, content)
        cells[i] = cell
    end
    cell:SetSize(cfg.cellSize, cfg.cellSize * cfg.cellShape)
    cell:ClearAllPoints()
    cell:SetPoint("LEFT", content, "LEFT", (i - 1) * (cfg.cellSize + cfg.cellSpacing), 0)  -- index 1 (newest) -> leftmost
    -- resetFunc only on REUSED cells (clears stale desaturate/scripts/border);
    -- a brand-new cell has no anatomy yet -- initFunc builds it. Mirrors
    -- CardGrid's `if not new` resetter contract.
    if not isNew and kindDef.resetFunc then kindDef.resetFunc(nil, cell) end
    kindDef.initFunc(cell, ed, cfg)
    cell:Show()
end

-- An item with `isShown` (the queue's pictures: the recipe on the page) is slid into view
-- when it becomes another one.
local function _revealFilmItem(widget, items)
    local width, cfg = widget:GetWidth(), widget._filmCfg
    if width <= 1 then return end   -- exception(boundary): frame geometry is 0 before the first layout
    for i, ed in ipairs(items) do
        if ed.isShown and ed.key ~= widget._filmShownKey then
            widget._filmShownKey = ed.key
            local pitch, at = cfg.cellSize + cfg.cellSpacing, widget:GetHorizontalScroll()
            local left, right = (i - 1) * pitch, (i - 1) * pitch + cfg.cellSize
            if left < at then widget:SlideTo(left) elseif right > at + width then widget:SlideTo(right - width) end
        end
    end
end

local function dispatchFilmstrip(widget, values)
    if values.items == nil or not widget._filmContent then return end
    local kindDef = HDG.CardGrid:GetCellKind(widget._filmCellKind)
    if not kindDef then return end
    local content, cells, cfg = widget._filmContent, widget._filmCells, widget._filmCfg
    cfg.cellSize = values.cellSize or cfg.cellSize   -- exception(optional): only a strip that binds it changes size
    local items = values.items
    for i, ed in ipairs(items) do _placeFilmCell(widget, i, ed, kindDef) end
    for i = #items + 1, #cells do cells[i]:Hide() end
    content:SetWidth(math.max(1, #items * (cfg.cellSize + cfg.cellSpacing) - cfg.cellSpacing))
    content:SetHeight(cfg.cellSize * cfg.cellShape)
    widget:UpdateScrollChildRect()
    local firstKey = items[1] and items[1].key   -- exception(nullable): an empty strip has no first item
    if firstKey ~= widget._filmFirstKey then widget:SetHorizontalScroll(0) end   -- newest-left: show what just arrived
    widget._filmFirstKey = firstKey
    _revealFilmItem(widget, items)
    widget._filmSyncBar()
end

-- Thin auto-hiding horizontal scrollbar along the bottom: a track + a
-- draggable thumb (width = viewport/content ratio). Hidden when nothing
-- overflows. The cells sit at the top of the viewport (content is shorter
-- than the frame), so the 3px track at the bottom never overlaps them.
local function _buildFilmBar(scroll, content)
    local track = CreateFrame("Frame", nil, scroll)
    track:SetHeight(3)
    track:SetPoint("BOTTOMLEFT", 0, 0)
    track:SetPoint("BOTTOMRIGHT", 0, 0)
    local trackTex = track:CreateTexture(nil, "BACKGROUND")
    trackTex:SetAllPoints()
    trackTex:SetColorTexture(1, 1, 1, 0.08)
    local thumb = CreateFrame("Frame", nil, track)
    thumb:SetWidth(20)
    local thumbTex = thumb:CreateTexture(nil, "ARTWORK")
    thumbTex:SetAllPoints()
    thumbTex:SetColorTexture(1, 1, 1, 0.35)
    thumb:EnableMouse(true)

    local function syncBar()
        local viewportW = scroll:GetWidth() or 0
        local contentW  = content:GetWidth() or 1
        local range     = scroll:GetHorizontalScrollRange() or 0
        if range <= 0 or viewportW <= 1 then track:Hide(); return end
        track:Show()
        local trackW = track:GetWidth() or viewportW
        local thumbW = math.max(20, math.floor(trackW * viewportW / contentW))
        thumb._maxX  = math.max(0, trackW - thumbW)
        thumb:SetWidth(thumbW)
        local s = scroll:GetHorizontalScroll() or 0
        thumb._x = range > 0 and (s / range) * thumb._maxX or 0
        thumb:ClearAllPoints()
        thumb:SetPoint("TOP"); thumb:SetPoint("BOTTOM")
        thumb:SetPoint("LEFT", track, "LEFT", thumb._x, 0)
    end

    -- Thumb drag: track the cursor in the thumb's local (effective-scale)
    -- space and map its X back to a scroll offset.
    thumb:SetScript("OnMouseDown", function(self) self._drag = { cx = _G.GetCursorPosition(), x = self._x or 0 } end)
    thumb:SetScript("OnMouseUp",   function(self) self._drag = nil end)
    thumb:SetScript("OnHide",      function(self) self._drag = nil end)
    thumb:SetScript("OnUpdate", function(self)
        if not self._drag then return end
        local sc    = track:GetEffectiveScale()
        local newX  = math.max(0, math.min(self._maxX or 0,
            self._drag.x + (_G.GetCursorPosition() / sc - self._drag.cx / sc)))
        local range = scroll:GetHorizontalScrollRange() or 0
        scroll:SetHorizontalScroll((self._maxX or 0) > 0 and (newX / self._maxX) * range or 0)
        syncBar()
    end)
    return syncBar
end

HDG.WidgetTypes:Register("filmstrip", {
    build = function(parent, spec)
        local scroll  = CreateFrame("ScrollFrame", nil, parent)
        local content = CreateFrame("Frame", nil, scroll)
        -- Strict: every filmstrip in LayoutConfig declares both, so the old
        -- `or 60` / `or 5` defaults had never once been reached. They were
        -- annotated as validator-guarded optionals, which asserted a risk that
        -- did not exist -- a filmstrip that omits either should fail loudly
        -- here, not silently render at a size nobody chose.
        local cfg = { cellSize = spec.cellSize, cellSpacing = spec.cellSpacing,
                      cellShape = spec.cellShape or 1,   -- exception(optional): height as a share of the width; absent = square
                      iconInset = spec.iconInset }       -- exception(optional): spec.iconInset optional, CardGrid default
        content:SetSize(1, cfg.cellSize * cfg.cellShape)
        scroll:SetScrollChild(content)
        scroll._filmContent, scroll._filmCells  = content, {}
        scroll._filmCellKind, scroll._filmCfg   = spec.cellKind, cfg
        scroll._filmSyncBar = spec.bar == false and function() end or _buildFilmBar(scroll, content)   -- exception(optional): a strip with buttons at its ends has no bar

        function scroll:SlideTo(x)
            local max = self:GetHorizontalScrollRange() or 0  -- exception(boundary): frame geometry nil before first layout
            self:SetHorizontalScroll(math.max(0, math.min(max, x)))
            self._filmSyncBar()
        end
        -- As many whole cells as show at once, onward (1) or back (-1).
        function scroll:Page(dir)
            local pitch = cfg.cellSize + cfg.cellSpacing
            self:SlideTo(self:GetHorizontalScroll() + dir * math.max(1, math.floor((self:GetWidth() + cfg.cellSpacing) / pitch)) * pitch)
        end
        scroll:EnableMouseWheel(true)
        scroll:SetScript("OnMouseWheel", function(self, delta)
            self:SlideTo(self:GetHorizontalScroll() - delta * (cfg.cellSize + cfg.cellSpacing))
        end)
        return scroll
    end,
    dispatch = { fields = { "items", "cellSize" }, push = dispatchFilmstrip },
    input = { events = { OnMouseWheel = true } },
    destroy = destroyWidget,
    -- No skin: the enclosing inset section provides the chrome; the cells carry
    -- their own visuals (a ScrollFrame has no SetBackdrop for the Frame skin).
    resolveCellKind = function(name) return HDG.CardGrid:GetCellKind(name) end,
    specFields = { "cellKind", "cellSize", "cellShape", "cellSpacing", "iconInset", "bar" },
})

-- ===== treeList: 2-level expandable list ==================================
-- Wraps HDG.TreeList (Modules/HDGR_TreeList.lua) so LayoutConfig can
-- declare a TreeListView-backed expandable list the same way it declares
-- scrollbox / cardGrid / chipStrip. Each tree node carries .kind so the
-- view's element factory routes to the right cell kind.
--
-- Spec shape:
--   kind = "treeList",
--   binding = "<selector returning root nodes (each with .children)>",
--   options = {
--       indent     = N,    -- px per nesting level (override)
--       rowHeight  = N,    -- uniform row height
--       rowSpacing = N,
--   }
local function dispatchTreeList(widget, values, dispatchCtx)
    if values.items == nil or not widget._treeListCfg then return end
    if _sameItems(widget, values.items) then return end
    if HDG.TreeList then  -- exception(false-positive): HDG.TreeList is TOC-guaranteed at runtime; headless test mock omits it
        HDG.TreeList:SetItems(widget, values.items, {
            retainScroll = _shouldRetainScroll(dispatchCtx),
        })
    end
end

HDG.WidgetTypes:Register("treeList", {
    release = function(widget) HDG.UI.ReleaseListData(widget, widget._scrollBox) end,
    build = function(parent, spec)
        if not (HDG.TreeList.Create) then
            error("treeList factory: HDG.TreeList module not loaded", 2)
        end
        local box, _bar = HDG.TreeList:Create(parent, {
            indent     = spec.indent,
            rowHeight  = spec.rowHeight,
            rowSpacing = spec.rowSpacing,
            -- Propagate SelectionBehavior (same as scrollbox factory).
            selection  = spec.selection,
            -- Constant-width scrollbar gutter (no reclaim flap) for fixed-width
            -- surfaces. fixedGutter reserves the 6px bar gutter permanently;
            -- noScrollBar drops the bar entirely + claims the full width (for
            -- surfaces sized to never scroll, e.g. the height-tuned sidebar nav).
            fixedGutter = spec.fixedGutter,
            noScrollBar = spec.noScrollBar,
            kindHeights = spec.kindHeights,   -- each row as high as its cell kind says (its `height`)
        })
        return box
    end,
    dispatch = { fields = { "items" }, push = dispatchTreeList },
    skin = "Frame",
    checkSpec = checkSelectionSpec,
    specFields = { "indent", "rowHeight", "rowSpacing", "selection", "fixedGutter", "noScrollBar", "kindHeights" },
})

-- ===== chipStrip: wrap-and-flow chip row ==================================
-- Wraps HDG.ChipStrip (Modules/HDGR_ChipStrip.lua) so LayoutConfig can
-- declare a SequenceView-backed chip row the same way it declares a
-- scrollbox or cardGrid. Items push through dispatchChipStrip ->
-- HDG.ChipStrip:SetItems.
--
-- Spec shape:
--   kind = "chipStrip",
--   binding = "<selector returning flat items[]>",
--   options = {
--       cellKind  = "<registered cell kind>",  -- optional
--       horizontalSpacing = N, verticalSpacing = N,  -- optional
--       chipHeight = N,  -- optional
--   }
local function dispatchChipStrip(widget, values, dispatchCtx)
    if values.items == nil or not widget._chipStripCfg then return end
    if HDG.ChipStrip then  -- exception(false-positive): HDG.ChipStrip is TOC-guaranteed at runtime; headless test mock omits it
        HDG.ChipStrip:SetItems(widget, values.items, _shouldRetainScroll(dispatchCtx))
    end
end

HDG.WidgetTypes:Register("chipStrip", {
    build = function(parent, spec)
        if not (HDG.ChipStrip.Create) then
            error("chipStrip factory: HDG.ChipStrip module not loaded", 2)
        end
        local box, _bar = HDG.ChipStrip:Create(parent, {
            cellKind          = spec.cellKind,
            chipHeight        = spec.chipHeight,
            chipMinWidth      = spec.chipMinWidth,
            chipPadH          = spec.chipPadH,
            horizontalSpacing = spec.horizontalSpacing,
            verticalSpacing   = spec.verticalSpacing,
            orientation       = spec.orientation,
            chipConstructor   = spec.chipConstructor,
            chipBinder        = spec.chipBinder,
            chipSizer         = spec.chipSizer,
        })
        return box
    end,
    dispatch = { fields = { "items" }, push = dispatchChipStrip },
    skin = "Frame",
    resolveCellKind = function(name) return HDG.ChipStrip:GetCellKind(name) end,
    specFields = { "cellKind", "chipHeight", "chipMinWidth", "chipPadH",
                   "horizontalSpacing", "verticalSpacing", "orientation",
                   "chipConstructor", "chipBinder", "chipSizer" },
})

-- ===== StatCard: big-number + dim-label stat tile ========================
-- Used in the library curator's COORDS / MAP / STATUS row at the top of
-- the right column. Two FontStrings stacked: big number/value on top
-- (heading font, text.primary), dim label below (small, text.dim).
-- SetValue(s) / SetLabel(s) for runtime updates.
function HDG.UI:StatCard(parent, value, label)
    if not (parent and CreateFrame) then return nil end
    local frame = CreateFrame("Frame", nil, parent)
    -- Raised tile (surface.raised) lifts the card off its panel (surface ramp rule 4).
    HDG.Theme:Register(frame, "Raised")
    if frame.CreateFontString then  -- exception(false-positive): Frame always has CreateFontString; mock-fidelity guard
        -- Value + label are anchored as one tight pair, vertically centred in the
        -- tile: value sits just above centre, label directly beneath it. Number stays
        -- on top; the old top/bottom-edge split left a big mid-card gap that made it
        -- ambiguous which label belonged to which number.
        local v = frame:CreateFontString(nil, "OVERLAY")
        if v.SetPoint then  -- exception(false-positive): FontString always has SetPoint; mock-fidelity guard
            v:SetPoint("BOTTOMLEFT",  frame, "LEFT", 8, 1)
            v:SetPoint("BOTTOMRIGHT", frame, "RIGHT", -8, 1)
        end
        v:SetJustifyH("LEFT")
        applyFontRole(v, "heading")
        v:SetText(tostring(value or ""))
        HDG.Theme:Register(v, "Text")
        frame._hdgrStatValue = v

        local l = frame:CreateFontString(nil, "OVERLAY")
        if l.SetPoint then  -- exception(false-positive): FontString always has SetPoint; mock-fidelity guard
            l:SetPoint("TOPLEFT",  v, "BOTTOMLEFT", 0, -2)
            l:SetPoint("TOPRIGHT", v, "BOTTOMRIGHT", 0, -2)
        end
        l:SetJustifyH("LEFT")
        applyFontRole(l, "caption")
        l:SetText(tostring(label or ""))
        HDG.Theme:Register(l, "TextDim")
        frame._hdgrStatLabel = l
    end
    function frame:SetValue(s)
        if self._hdgrStatValue and self._hdgrStatValue.SetText then
            self._hdgrStatValue:SetText(tostring(s or ""))
        end
    end
    function frame:SetLabel(s)
        if self._hdgrStatLabel and self._hdgrStatLabel.SetText then
            self._hdgrStatLabel:SetText(tostring(s or ""))
        end
    end
    return frame
end

HDG.WidgetTypes:Register("statCard", {
    build = function(parent, spec)
        return HDG.UI:StatCard(parent, spec.value, spec.label)
    end,
    dispatch = { fields = { "value", "label" }, push = dispatchStatCard },
    specFields = { "value", "label" },
})

-- (Swatch widget kind removed with the Decor dye-variant strip -- it was the
-- strip's only consumer.)

-- ===== RegisterInputDialog: shared single-line text-input StaticPopup =======
-- Stamps the boilerplate every text-input popup repeated by hand (ACCEPT /
-- CANCEL, no-timeout, exclusive, enter-to-accept, escape + auto-focus on show)
-- and normalizes Midnight's PascalCase `self.EditBox` (was `self.editBox`
-- pre-11.x) in one place. Callers supply only what differs.
--
-- spec:
--   text          -- prompt above the edit box
--   accept         -- accept button label (default ACCEPT)
--   maxLetters     -- edit-box char cap (default 256)
--   editBoxWidth   -- optional fixed width (Blizzard default if omitted)
--   initialText    -- pre-filled + selected on show (default "")
--   onAccept(value, data) -- value is the TRIMMED edit-box text; data is the
--                            StaticPopup_Show data arg. Do validation here.
--
-- Idempotent. Show via StaticPopup_Show(key, textArg, nil, data).
function HDG.UI:RegisterInputDialog(key, spec)
    if _G.StaticPopupDialogs[key] then return end
    local onAccept = spec.onAccept
    local function editBoxOf(self) return self.EditBox or self.editBox end
    _G.StaticPopupDialogs[key] = {
        text         = spec.text or "",
        button1      = spec.accept or _G.ACCEPT,
        button2      = _G.CANCEL,
        timeout      = 0,
        exclusive    = 1,
        whileDead    = 1,
        hideOnEscape = 1,
        hasEditBox   = true,
        maxLetters   = spec.maxLetters or 256,  -- exception(optional): spec field default (validator-guarded)
        editBoxWidth = spec.editBoxWidth,
        -- Per-show `data.prefill` wins over the registration-time initialText --
        -- the same contract UI.Confirm honours -- so a rename box opens on the
        -- current name instead of empty (Projects / Layouts rename, found 2026-09-11).
        OnShow = function(self, data)
            local eb = editBoxOf(self)
            eb:SetText((data and data.prefill) or spec.initialText or "")  -- exception(optional): both prefill sources are optional dialog inputs
            eb:HighlightText()
            eb:SetFocus()
        end,
        OnAccept = function(self, data)
            local value = HDG.Format.Trim(editBoxOf(self):GetText())
            if onAccept then onAccept(value, data) end
        end,
        EditBoxOnEnterPressed = function(self)
            _G.StaticPopup_OnClick(self:GetParent(), 1)
        end,
        EditBoxOnEscapePressed = function(self)
            self:GetParent():Hide()
        end,
    }
end

-- Shared modal dialog shell (hygiene A25): themed movable DIALOG-strata frame
-- + heading + hint slot + multi-line InputScrollFrameTemplate edit. CopyDialog
-- and InputDialog build on this identically; only their buttons/callbacks differ.
local function _buildDialogShell(frameName)
    local f = CreateFrame("Frame", frameName, UIParent, "BackdropTemplate")
    f:SetSize(420, 280)
    f:SetPoint("CENTER")
    f:SetFrameStrata("DIALOG")
    f:SetMovable(true); f:EnableMouse(true); f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop",  f.StopMovingOrSizing)
    HDG.Theme:Register(f, "Frame")

    local title = f:CreateFontString(nil, "OVERLAY")
    title:SetPoint("TOPLEFT", 12, -10)
    applyFontRole(title, "heading")
    HDG.Theme:Register(title, "Text")
    f._title = title

    local hint = f:CreateFontString(nil, "OVERLAY")
    hint:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -2)
    applyFontRole(hint, "small")
    HDG.Theme:Register(hint, "TextDim")
    f._hint = hint

    local sf = CreateFrame("ScrollFrame", nil, f, "InputScrollFrameTemplate")
    sf:SetPoint("TOPLEFT", 12, -50)
    sf:SetPoint("BOTTOMRIGHT", -12, 40)
    if sf.CharCount then sf.CharCount:Hide() end  -- exception(boundary): CharCount is an InputScrollFrameTemplate sub-widget; absent in some Blizzard template versions
    HDG.Theme:Register(sf, "EditBox")
    local edit = sf.EditBox
    if edit then
        edit:SetAutoFocus(false)
        edit:SetMultiLine(true)
        edit:SetMaxLetters(0)
        edit:SetJustifyH("LEFT")
        applyFontRole(edit, "body")
        edit:SetScript("OnEscapePressed", function() f:Hide() end)
    end
    sf:HookScript("OnSizeChanged", function(self_, w)
        if self_.EditBox and self_.EditBox.SetWidth then
            self_.EditBox:SetWidth(math.max(1, (w or 0) - 24))
        end
    end)
    f._edit = edit
    return f
end

-- ===== CopyDialog: shared multi-line "Ctrl+C to copy" popup =================
--
-- WoW's StaticPopup edit field is single-line, so any time we need the user
-- to copy multi-line text (waypoint lists, source paste, exports, etc) we
-- pop this dialog instead. Lazy-singleton: first call builds the frame and
-- caches it on HDG.UI; subsequent calls just populate + show.
--
-- Usage:
--     HDG.UI:CopyDialog():Open("Copy coordinates", text)   -- Open, not Show: Show is the bare frame Show and drops the text

function HDG.UI:CopyDialog()
    if self._copyDialog then return self._copyDialog end
    if not (CreateFrame and UIParent) then return nil end

    local f = _buildDialogShell("HDGR_CopyDialog")
    f._hint:SetText("Ctrl+C to copy. Esc to close.")

    local close = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    close:SetSize(80, 22); close:SetPoint("BOTTOMRIGHT", -12, 10)
    close:SetText("Close")
    close:SetScript("OnClick", function() f:Hide() end)

    -- OPT-IN faction switch. Nine surfaces share this dialog and eight of them
    -- have no faction to express, so it is built once, hidden, and only shown
    -- for a caller that passes `opts.faction`. Bottom-left, clear of Close.
    local fac = HDG.UI.FactionSwitch(f)
    fac:SetPoint("BOTTOMLEFT", 12, 14)
    fac:Hide()
    f._facSwitch = fac

    local facLabel = f:CreateFontString(nil, "OVERLAY")
    HDG.UI.applyFontRole(facLabel, "caption")
    facLabel:SetPoint("LEFT", fac, "RIGHT", 6, 0)
    facLabel:Hide()
    f._facLabel = facLabel

    -- OPT-IN format button, same terms as the faction switch: built once,
    -- hidden, shown only for a caller that passes `opts.sheet`. Left of Close.
    local sheetBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    sheetBtn:SetSize(80, 22); sheetBtn:SetPoint("RIGHT", close, "LEFT", -6, 0)
    sheetBtn:Hide()
    f._sheetBtn = sheetBtn

    local rawShow = f.Show

    -- A re-render can come back empty: the window behind this one stays
    -- clickable, so the blueprint it was opened for may no longer be the
    -- selected one. The text on screen stays.
    function f:_SetBody(text)
        if not text then return end  -- exception(nullable): the caller's selector has nothing to render now
        self._edit:SetText(text)
        self._edit:HighlightText()
        self._edit:SetFocus()
    end

    function f:_PaintExtras()
        local showFaction = self._fspec ~= nil
        self._facSwitch:SetShown(showFaction); self._facLabel:SetShown(showFaction)
        local sspec = self._sspec
        self._sheetBtn:SetShown(sspec ~= nil)
        if sspec then self._sheetBtn:SetText(self._sheetOn and sspec.backLabel or sspec.label) end
    end

    fac:SetScript("OnClick", function()
        local fspec = f._fspec
        local nextFaction = (fac._faction == "alliance") and "horde" or "alliance"
        local newBody, newLabel = fspec.onChange(nextFaction)
        fac:SetFaction(nextFaction)
        f._facLabel:SetText(newLabel)
        f._listBody = newBody or f._listBody  -- exception(nullable): same miss as _SetBody
        -- both formats name vendors, so the one on screen is re-rendered
        f:_SetBody(f._sheetOn and f._sspec.text() or newBody)
    end)

    sheetBtn:SetScript("OnClick", function()
        f._sheetOn = not f._sheetOn
        f:_SetBody(f._sheetOn and f._sspec.text() or f._listBody)
        f:_PaintExtras()
    end)

    -- opts.faction (optional): { current = "alliance"|"horde", label = "Alliance",
    -- onChange = function(nextFaction) -> newBodyText, newLabel }. onChange
    -- re-renders the text in place so the switch shows its effect on the thing
    -- being copied, which is the only reason it belongs on this window rather
    -- than behind it.
    -- opts.sheet (optional): { label = "CSV", backLabel = "List",
    -- text = function() -> the same contents as spreadsheet rows }. The window
    -- always opens on the list.
    function f:Open(titleText, bodyText, opts)
        self._title:SetText(titleText or "Copy")  -- exception(optional): callers may open untitled
        self._listBody = bodyText or ""           -- exception(optional): debug callers pass a possibly-nil dump
        self._fspec = opts and opts.faction  -- exception(optional): only the requirements export passes one
        self._sspec = opts and opts.sheet    -- exception(optional): only the requirements export passes one
        self._sheetOn = false
        if self._fspec then
            self._facSwitch:SetFaction(self._fspec.current)
            self._facLabel:SetText(self._fspec.label)
        end
        self:_SetBody(self._listBody)
        self:_PaintExtras()
        rawShow(self)
    end

    self._copyDialog = f
    return f
end

-- ===== InputDialog: shared multi-line paste-in dialog =======================
--
-- Editable sibling of CopyDialog: same themed frame + multi-line
-- InputScrollFrameTemplate, but with Accept/Cancel buttons + an onAccept
-- callback. For pasting long text IN (shopping-list imports, etc.) where
-- Blizzard's single-line StaticPopup edit box can't show the multi-line blob --
-- so Export (CopyDialog) and Import (InputDialog) now share one look.
-- Lazy-singleton, like CopyDialog.
--
-- Usage:
--     HDG.UI:InputDialog():Open("Import list", {
--         hint = "Paste, then Import.", acceptText = "Import",
--         onAccept = function(text) ... end })

function HDG.UI:InputDialog()
    if self._inputDialog then return self._inputDialog end
    if not (CreateFrame and UIParent) then return nil end

    local f = _buildDialogShell("HDGR_InputDialog")

    local function commit()
        -- Capture the callback before Hide() (OnHide clears _onAccept).
        local text = HDG.Format.Trim(f._edit and f._edit:GetText())
        local cb = f._onAccept
        f:Hide()
        if cb and text ~= "" then cb(text) end
    end

    local accept = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    accept:SetSize(90, 22); accept:SetPoint("BOTTOMRIGHT", -12, 10)
    accept:SetText("Accept")
    accept:SetScript("OnClick", commit)
    f._acceptBtn = accept

    local cancel = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    cancel:SetSize(80, 22); cancel:SetPoint("RIGHT", accept, "LEFT", -8, 0)
    cancel:SetText("Cancel")
    cancel:SetScript("OnClick", function() f:Hide() end)

    -- Drop the callback on hide so a stale closure can't fire on the next open.
    f:SetScript("OnHide", function(self_) self_._onAccept = nil end)

    local rawShow = f.Show
    -- opts = { hint, onAccept, acceptText, initialText }
    function f:Open(titleText, opts)
        opts = opts or {}
        self._title:SetText(titleText or "Paste")
        self._hint:SetText(opts.hint or "Paste, then Accept. Esc to cancel.")
        self._acceptBtn:SetText(opts.acceptText or "Accept")
        self._onAccept = opts.onAccept
        if self._edit then   -- exception(boundary): InputScrollFrameTemplate.EditBox
            self._edit:SetText(opts.initialText or "")
            self._edit:HighlightText()
            self._edit:SetFocus()
        end
        rawShow(self)
    end

    self._inputDialog = f
    return f
end

-- Convenience: open the shared InputDialog. One-liner for the "paste X, then
-- Import" handlers (shopping / crate / layout imports) -- centralizes the
-- pre-first-open boundary guard so each call site stays a single line.
function HDG.UI:PromptInput(titleText, opts)
    local dialog = self:InputDialog()
    if not (dialog and dialog.Open) then return end  -- exception(boundary): UI helper may be unbuilt pre-first-open
    dialog:Open(titleText, opts)
end

-- ===== UrlCopyPopup: shared slimline "Ctrl+C to copy" anchored URL field ====
--
-- Single-line sibling of CopyDialog. For contextual URL copies (wowhead links,
-- shopping-list source URLs, style sources) a heavy centered modal is overkill
-- -- we want a slimline field that pops directly under the clicked anchor with
-- the URL pre-selected for one keystroke. Lazy-singleton, like CopyDialog.
--
-- Usage:
--     HDG.UI:UrlCopyPopup():ShowAt(anchorFrame, url)

function HDG.UI:UrlCopyPopup()
    if self._urlCopyPopup then return self._urlCopyPopup end
    if not (CreateFrame and UIParent) then return nil end

    local f = CreateFrame("Frame", "HDGR_UrlCopyPopup", UIParent, "BackdropTemplate")
    f:SetSize(340, 28)
    f:SetFrameStrata("DIALOG")
    HDG.Theme:Register(f, "Frame")

    local eb = CreateFrame("EditBox", nil, f)
    eb:SetPoint("TOPLEFT",     4, -4)
    eb:SetPoint("BOTTOMRIGHT", -4, 4)
    applyFontRole(eb, "small")
    eb:SetAutoFocus(false)
    eb:SetScript("OnEscapePressed", function(s) s:ClearFocus(); f:Hide() end)
    eb:SetScript("OnEnterPressed",  function(s) s:ClearFocus(); f:Hide() end)
    eb:SetScript("OnEditFocusLost", function() f:Hide() end)
    f._edit = eb

    -- Hidden measuring FontString (same font role as the EditBox) so ShowAt can
    -- fit the box to the URL's natural width via the render-independent
    -- GetUnboundedStringWidthForText (no SetWidth probe; Layout stays sole writer).
    local measure = f:CreateFontString(nil, "OVERLAY")
    applyFontRole(measure, "small")
    measure:Hide()
    f._measure = measure

    -- Box sizing: fit the URL, clamp to a sane band. Long URLs cap at MAX and
    -- the EditBox scrolls horizontally -- HighlightText still selects the full
    -- string, so Ctrl+C copies everything regardless of the visible width.
    local BOX_MIN, BOX_MAX, BOX_PAD = 160, 540, 24

    -- Pop under `anchor` with `url` pre-selected. No-op on empty url so callers
    -- can wire it unconditionally and let the selector gate visibility.
    function f:ShowAt(anchor, url)
        if not (anchor and url and url ~= "") then return end
        local w = _naturalTextWidth(self._measure, url)
        self:SetWidth(math.max(BOX_MIN, math.min(BOX_MAX, math.ceil(w) + BOX_PAD)))
        self:ClearAllPoints()
        self:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -2)
        self._edit:SetText(url)
        self:Show()
        self._edit:HighlightText()
        self._edit:SetFocus()
    end

    self._urlCopyPopup = f
    return f
end

-- ===== Row chrome / badge / map pin constructors ==========================
-- These build the textures + child frames for a scrollbox row (or map pin)
-- ONCE and cache them on the row. They DO NOT read theme colours -- that's
-- the Theme.Skinners.RowChrome / .RowBadge layer. Idempotent: re-calling on
-- an already-built row returns the cached struct.

-- Flat white texture for theme-tinted row chrome (zebra/selected/hover fills).
local WHITE_TEX = "Interface\\Buttons\\WHITE8x8"

-- HDG.UI:RowFirstPaint(row, laidOutTag, layoutFn) -> bool
-- Idempotent first-paint helper for row factories. Wraps the standard
-- `if not row._<tag>LaidOut then ... row._<tag>LaidOut = true end` block that
-- every row factory's Configure() opens with. Returns true on the FIRST call
-- for this pooled row slot (when layoutFn was just executed), false on
-- subsequent calls.
--
-- Used by every HDG.Rows:Register factory. Replaces ~5 lines of boilerplate
-- per factory with one call that takes the per-factory tag string + a layout
-- callback. The callback creates child widgets + registers fonts once.
function HDG.UI:RowFirstPaint(row, laidOutTag, layoutFn)
    if not row or row[laidOutTag] then return false end
    if not row.CreateFontString then return false end
    self:EnsureRowChrome(row)
    layoutFn(row)
    -- NOTE: deliberately does NOT register a theme role for the row. Every
    -- factory declares its OWN row role in paint (RowChrome / RowWoodBeam /
    -- Button) -- there is no implicit default. The prior unconditional
    -- `Theme:Register(row, "Button")` painted a flat backdrop nobody asked for
    -- AND went stale on theme switch wherever a factory then overwrote the
    -- registry with RowChrome (ApplyAll re-runs only the last-registered role).
    row[laidOutTag] = true
    return true
end

function HDG.UI:EnsureRowChrome(row)
    if not row then return nil end
    if row._hdgrChrome then return row._hdgrChrome end
    if not row.CreateTexture then return nil end

    -- Zebra fill (BACKGROUND, bottom layer): EVEN data rows tint to
    -- surface.panel_soft, ODD rows stay hidden so the recessed list well shows
    -- through. Parity is stamped per-row by HDG.UI:ScrollBox's element
    -- initializer (row._zebraAlt) and painted by the RowChrome skinner --
    -- nav/card rows use their own factories, so they never get the stamp and
    -- stay flat. Sublevel -3: under a row's own backdrops (Decor Quests' reward
    -- box, -2/-1), which it hid on even rows (review B3, owner R7 10-29).
    local zebra = row:CreateTexture(nil, "BACKGROUND", nil, -3)
    zebra:SetAllPoints()
    zebra:SetTexture(WHITE_TEX)
    zebra:Hide()

    -- Selected accent wash (BACKGROUND) + 3px left accent bar.
    -- Both hidden until the skinner sees state.selected.
    local selectedBg = row:CreateTexture(nil, "BACKGROUND", nil, 1)
    selectedBg:SetAllPoints()
    selectedBg:SetTexture(WHITE_TEX)
    selectedBg:Hide()
    local accentBar = row:CreateTexture(nil, "OVERLAY")
    accentBar:SetPoint("TOPLEFT", 0, 0)
    accentBar:SetPoint("BOTTOMLEFT", 0, 0)
    accentBar:SetWidth(3)
    accentBar:SetTexture(WHITE_TEX)
    accentBar:Hide()

    -- Mouseover overlay -- tinted to surface.hover by the RowChrome skinner so
    -- it tracks the scheme (and re-tints on Theme:Reload).
    local hover = row:CreateTexture(nil, "HIGHLIGHT")
    hover:SetAllPoints()
    hover:SetTexture(WHITE_TEX)

    row._hdgrChrome = {
        zebra      = zebra,
        selectedBg = selectedBg,
        accentBar  = accentBar,
        hover      = hover,
    }
    return row._hdgrChrome
end
