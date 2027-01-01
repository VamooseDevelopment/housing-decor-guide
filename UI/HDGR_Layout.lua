-- HDG.Layout
--
-- Pure layout engine. Reads HDG.LayoutConfig + a ctx state table, produces a
-- flat placement map keyed by panel/section/widget id. Also builds the frame
-- tree by walking the same spec data via HDG.WidgetTypes.
--
-- Concepts (in order of containment):
--   window           outer frame; rendered in modes (collapsed | expanded)
--   panel            top-level container with an optional chrome (slots)
--   slot             named region inside a panel: "header" | "body" | "footer"
--   section          virtual layout box. Stacks (vertical | horizontal | fill)
--                    its children. May contain other sections or widgets.
--   widget           leaf node. kind names a registered WidgetType (HDG.WidgetTypes).
--
-- Routing: a section / widget declares
--     in   = "<parentPanelOrSectionId>"
--     slot = "header" | "body" | "footer"   (default "body"; ignored when
--                                            the parent is a section, not a panel)
-- which tells the engine where it lives. Slots only exist on panels.
--
-- Public API:
--   Layout:Compute(config, ctx)          -> placements
--   Layout:Apply(rootFrame, placements)
--   Layout:BuildAll(rootFrame, config)
--   Layout:Validate(config) is the gate's (gate/addons/hdg/layout_validate.lua): the config is
--   fixed when HDG ships, so the check stays out of the game.

HDG = HDG or {}
HDG.Layout = HDG.Layout or {}

local Layout = HDG.Layout

local DEFAULT_HEADER_HEIGHT = 34
local DEFAULT_FOOTER_HEIGHT = 28

-- Templates for chromed sections. Sections opt in via spec.chrome = "<name>".
--   card    -> Tooltip-style NineSlice border (matches InputScrollFrameTemplate)
--   inset   -> Flat sunken sub-panel, NO Blizzard template chrome. Just a
--              themed bg texture (surface.sunken) + 1px border drawn by us.
--              We avoid InsetFrameTemplate here because its NineSlice fights
--              custom bg tints and leaves a brown/lit edge no matter what.
--   tooltip -> Same as card, alias
-- A `false` value means "create a plain Frame with no inheritsFrom" and rely
-- on the bg-tint texture + optional border textures for visuals.
local CHROME_TEMPLATES = {
    -- card: flat detail box. `false` = plain Frame;
    -- _attachChromeBgTint paints the fill + accent bar.
    card       = false,
    -- cardBorder: same fill as card, but a 1px border.default edge all round and NO
    -- accent stripe -- a self-contained bordered card.
    cardBorder = false,
    -- popover: a solid surface.panel fill with cardBorder's 1px edge, for a section
    -- that opens OVER other content (the companion's list picker). card's fill is a
    -- 12% tint, so content under a cardBorder popover showed through it.
    popover    = false,
    inset      = false,
    tooltip    = "TooltipBorderedFrameTemplate",
}
Layout.CHROME_TEMPLATES = CHROME_TEMPLATES

-- Helpers --------------------------------------------------------------------

local function clamp(value)
    if not value or value < 0 then return 0 end
    return value
end

local function rect(x, y, w, h)
    return { x = x, y = y, width = clamp(w), height = clamp(h) }
end

-- Resolve a spacing value to a number. Accepts:
--   number          -> returned as-is (one-off geometry escape hatch)
--   "lg" / "md"...  -> looked up via Theme:GetMetric("spacing.<name>")
--   nil             -> 0
-- Unknown tokens fail loud so a typo doesn't silently render zero.
local function resolveSpacing(value)
    if value == nil then return 0 end
    if type(value) == "number" then return value end
    if type(value) == "string" then
        local n = HDG.Theme:GetMetric("spacing." .. value) or nil
        if not n then
            error(("Layout: unknown spacing token %q (expected one of: xs/sm/md/lg/xl/xxl/huge)"):format(value), 3)
        end
        return n
    end
    return 0
end
Layout._resolveSpacing = resolveSpacing  -- exported for tests

-- Sum padding along one axis. Pad shape is the normalized
-- { top, right, bottom, left } table from normalizePadding.
local function _padHorizontal(pad) return pad.left + pad.right end
local function _padVertical(pad)   return pad.top  + pad.bottom end

-- Normalised padding is memoised per padding value (a number, a spacing token
-- or the spec's own table) for the life of the active scheme: the specs are
-- static config and the tokens resolve through the scheme's metrics, so the
-- answer only changes when the scheme does. Every layout pass used to mint 74
-- of these (2026-09-13 audit). Callers only read the result.
local NO_PADDING = { top = 0, right = 0, bottom = 0, left = 0 }
local _padCache, _padCacheScheme = setmetatable({}, { __mode = "k" }), false

local function _normalizePaddingUncached(p)
    if type(p) == "number" or type(p) == "string" then
        local n = resolveSpacing(p)
        return { top = n, right = n, bottom = n, left = n }
    end
    if type(p) == "table" then
        return {
            top    = resolveSpacing(p.top),
            right  = resolveSpacing(p.right),
            bottom = resolveSpacing(p.bottom),
            left   = resolveSpacing(p.left),
        }
    end
    -- Unexpected type (e.g. `padding = true` typo) -> loud-fail rather than silently
    -- rendering with no padding. nil is already handled by the caller (legit "no padding").
    error(("normalizePadding: unexpected padding type %s (want nil / number / spacing-string / table)"):format(type(p)), 4)
end

local function normalizePadding(p)
    if p == nil then return NO_PADDING end
    local scheme = HDG.Theme:GetScheme()
    if scheme ~= _padCacheScheme then
        _padCache, _padCacheScheme = setmetatable({}, { __mode = "k" }), scheme
    end
    local pad = _padCache[p]
    if not pad then
        pad = _normalizePaddingUncached(p)
        _padCache[p] = pad
    end
    return pad
end

local function specFor(config, id)
    return (config.sections and config.sections[id])
        or (config.widgets and config.widgets[id])
        or (config.panels and config.panels[id])
end

-- getAlong returns the spec's primary-axis size. Three forms:
--   number    -> fixed
--   "fill"    -> flex (shares slack with siblings)
--   "auto"    -> resolve from runtime intrinsics (see Layout._intrinsics);
--                falls back to "fill" if the widget hasn't reported one yet.
--   "content" -> sum descendants (handled in measureContent caller path)
--   nil       -> treated as "fill"
local function getAlong(spec, axis, id)
    local val = (axis == "vertical") and spec.height or spec.width
    if val == "auto" then
        local intrinsics = Layout._intrinsics
        local entry = id and intrinsics and intrinsics[id]
        if entry then
            local v = (axis == "vertical") and entry.height or entry.width
            if type(v) == "number" then return v end
        end
        return "fill"  -- intrinsic not (yet) reported -> behave as flex
    end
    return val
end

local function getCross(spec, axis)
    if axis == "vertical" then return spec.width end
    return spec.height
end

-- Window grid ----------------------------------------------------------------

-- Resolve dynamic columns/rows for a view. A view may declare
-- `dynamicColumns = "selector.name"` (and/or `dynamicRows`) to override the
-- static `columns`/`rows` array based on Store state. Selector returning
-- a table replaces the array; nil/false/non-table falls back to the spec.
-- Used by both GetViewDimensions and computeWindowCells so the dynamic
-- value drives both the window's outer size AND the inner cell layout
-- consistently. Lets a tab grow/shrink based on which sub-view is active
-- (Mogul/Goblin TSM column expansion is the seed use case).
function Layout:ResolveViewTracks(viewSpec, dimName)
    local dynKey
    if dimName == "columns" then dynKey = viewSpec.dynamicColumns
    elseif dimName == "rows" then dynKey = viewSpec.dynamicRows end
    if not dynKey then return viewSpec[dimName] end
    -- Strict reads -- a selector error propagates up through the pipeline
    -- (MainFrame:runPipeline, strict per ADR-042) and aborts the pass loudly.
    -- Earlier this site swallowed the error silently and fell back to static
    -- spec, hiding selector bugs.
    local result = HDG.Selectors:Call(dynKey, HDG.Store:GetState())
    if type(result) == "table" then return result end
    -- Selector returned non-table (nil or non-array) -- fall back to spec.
    -- Loud fail would error here; the static fallback is part of the
    -- documented contract for dynamicColumns/dynamicRows ("optional
    -- override").
    return viewSpec[dimName]
end

-- Resolve a view's width/height. When the spec value is "auto", sum the
-- numeric column/row tracks + outer padding + inter-track gaps. Otherwise
-- the literal number is used. "fill" tracks are incompatible with "auto"
-- dimensions -- error loudly so the inconsistency surfaces at startup, not
-- as silent off-by-N-px drift.
--
-- Returns (width, height) -- both numeric, never "auto" or "fill".
function Layout:GetViewDimensions(config, view)
    local windowCfg = config.window
    local viewSpec = windowCfg.views[view]
    if not viewSpec then
        error(("Layout:GetViewDimensions: unknown view %q"):format(tostring(view)), 2)
    end
    local vpad = viewSpec.padding
    if vpad == nil then vpad = windowCfg.padding end   -- as computeWindowCells insets it
    local pads = normalizePadding(vpad)
    local gap = clamp(resolveSpacing(windowCfg.gap))
    local cols = self:ResolveViewTracks(viewSpec, "columns")
    local rows = self:ResolveViewTracks(viewSpec, "rows")

    local function sumTracks(tracks, dimName)
        if type(tracks) ~= "table" or #tracks == 0 then return 0, 0 end
        local sum, occupied = 0, 0
        for i, t in ipairs(tracks) do
            local n = tonumber(t)
            if not n then
                error(("Layout:GetViewDimensions: view %q has non-numeric %s[%d] = %q; \"fill\" is incompatible with %s = \"auto\""):format(
                    view, dimName, i, tostring(t), dimName == "columns" and "width" or "height"), 2)
            end
            sum = sum + n
            if n > 0 then occupied = occupied + 1 end   -- 0-size tracks (collapsed dynamic rows/cols) take no space -> no inter-track gap
        end
        return sum, occupied
    end

    local function resolveDim(value, tracks, dimName, before, after)
        if value == "auto" then
            local sum, count = sumTracks(tracks, dimName)
            return clamp(before) + clamp(after) + sum + math.max(0, count - 1) * gap
        elseif type(value) == "number" then
            return value
        else
            error(("Layout:GetViewDimensions: view %q has invalid width/height %q (expected number or \"auto\")"):format(
                view, tostring(value)), 2)
        end
    end

    local w = resolveDim(viewSpec.width,  cols, "columns", pads.left, pads.right)
    local h = resolveDim(viewSpec.height, rows, "rows", pads.top, pads.bottom)
    return w, h
end

-- ===== Window composition (per ADR-025) =====================================
-- A window owns placement via a `slots` map. `fill` resolves to a view via
-- ResolveFillView; edge slots are literal view names. layout.lua never reads
-- the Store; state arrives via the caller (ctx.state).

-- Resolve which view a window's `fill` slot renders.
--   "@view"          -> the active view (state.account.ui.view; defaultView
--                       fallback when unset, naming a retired view, or naming a
--                       standalone one -- chrome or a satellite's content, which
--                       the window does not build. A real boundary: saved state)
--   any other string -> a fixed view name (a satellite's content)
function Layout:ResolveFillView(config, windowName, state)
    config = config or HDG.LayoutConfig
    local win = config.windows and config.windows[windowName]
    if not win then
        error(("Layout:ResolveFillView: no window %q in config.windows"):format(tostring(windowName)), 2)
    end
    local fill = win.slots and win.slots.fill
    if not fill then
        error(("Layout:ResolveFillView: window %q has no fill slot"):format(tostring(windowName)), 2)
    end
    if fill ~= "@view" then
        return fill
    end
    local v = state.account.ui.view   -- strict: caller passes a live state
    local spec = v and config.window.views[v]
    if spec and not spec.standalone then return v end
    return config.window.defaultView   -- exception(boundary): unset / retired / standalone view
end

-- Resolve a window's slot map into view names. Edge slots (top/bottom/left/
-- right/corner) are literal config/view names; `fill` resolves via
-- ResolveFillView (the only @view-capable slot). Returns a table keyed by
-- slot kind; absent slots are nil.
local function resolveWindowSlots(config, windowName, state)
    local win = config.windows and config.windows[windowName]
    if not win then
        error(("Layout: no window %q in config.windows"):format(tostring(windowName)), 2)
    end
    if not win.slots then
        error(("Layout: window %q has no slots"):format(tostring(windowName)), 2)
    end
    local s = win.slots
    return {
        top    = s.top,
        bottom = s.bottom,
        left   = s.left,
        right  = s.right,
        corner = s.corner,
        fill   = Layout:ResolveFillView(config, windowName, state),  -- reads win.slots.fill + state
    }
end

-- Is this slot on screen? A window can name a selector per slot (`slotVisible`); a slot
-- it hides hands its room to the fill, so the window keeps its size.
local function _slotShown(config, windowName, slot, state)
    local gates = config.windows[windowName].slotVisible   -- exception(optional): slotVisible in FLOAT_WINDOW_FIELDS; absent = every slot shows
    if not (gates and gates[slot]) then return true end
    return HDG.Selectors:Call(gates[slot], state, {}) == true
end

-- A slot-view's natural (w, h) -- 0,0 when the slot is absent.
local function slotDims(config, view)
    if not view then return 0, 0 end
    return Layout:GetViewDimensions(config, view)
end

-- The composed window's natural size from its slot extents:
--   W = left + fill + right     H = top + fill + bottom
-- `fill` drives the body on both axes; edge slots add their fixed extent.
-- `corner` is an overlay (no grid cell), so it doesn't affect the size.
function Layout:ComposeWindowDimensions(config, windowName, state)
    config = config or HDG.LayoutConfig
    local slots = resolveWindowSlots(config, windowName, state)
    local fw, fh = slotDims(config, slots.fill)
    local lw     = (slotDims(config, slots.left))     -- width  (1st return)
    local rw     = (slotDims(config, slots.right))
    local _, th  = slotDims(config, slots.top)        -- height (2nd return)
    local _, bh  = slotDims(config, slots.bottom)
    return lw + fw + rw, th + fh + bh
end

-- The views a window composes right now: its slot views, the fill resolved
-- against state. The main window's pipeline builds, paints and refreshes the
-- controllers of these.
function Layout:WindowViews(config, windowName, state)
    local slots = resolveWindowSlots(config, windowName, state)
    local views = {}
    for _, slot in ipairs({ "top", "bottom", "left", "right", "corner", "fill" }) do
        if slots[slot] then views[#views + 1] = slots[slot] end
    end
    return views
end

-- Compose a window into one merged placements table from its slot map. Each
-- slot is itself a layout config (view); Compute resolves its placements
-- relative to its own origin, and we translate them into the slot's region
-- within the window grid. Slots stack flush (each slot-view carries its own
-- internal padding). `corner` overlays the window's top-right (close button).
-- When only `fill` is present this collapses to a single un-offset Compute --
-- identical to the pre-slot behavior.
function Layout:ComposeWindow(config, windowName, ctx)
    config = config or HDG.LayoutConfig
    ctx = ctx or {}
    local slots = resolveWindowSlots(config, windowName, ctx.state)

    local fw, fh = slotDims(config, slots.fill)
    local lw     = (slotDims(config, slots.left))
    local rw     = (slotDims(config, slots.right))
    local _, th  = slotDims(config, slots.top)
    local _, bh  = slotDims(config, slots.bottom)
    local W      = lw + fw + rw
    local bodyY  = th  -- body row sits below the top slot
    local leftShown = _slotShown(config, windowName, "left", ctx.state)

    -- (view, originX, originY, spanW, spanH) per grid slot, in paint order.
    -- Edge slots span: top/bottom take the full window width W; left/right
    -- cross-fill the body height fh. fill + corner use their natural size
    -- (spanW/spanH nil). spanW/spanH thread to computeWindowCells via
    -- ctx.frameW/frameH so the slot-view's "fill" tracks stretch to the span.
    local placed = {}
    local function add(view, x, y, spanW, spanH)
        if view then placed[#placed + 1] = { view = view, x = x, y = y, spanW = spanW, spanH = spanH } end
    end
    add(slots.top,    0,           0,            W,   th)
    if leftShown then
        add(slots.left, 0,         bodyY,        lw,  fh)
        add(slots.fill, lw,        bodyY,        nil, nil)
    else
        add(slots.fill, 0,         bodyY,        lw + fw, fh)   -- takes the hidden side's room
    end
    add(slots.right,  lw + fw,     bodyY,        rw,  fh)
    add(slots.bottom, 0,           bodyY + fh,   W,   bh)
    if slots.corner then
        local cw = (slotDims(config, slots.corner))
        add(slots.corner, W - cw, 0, nil, nil)  -- overlay, window top-right
    end

    local placements = {}
    for _, s in ipairs(placed) do
        local sub = {}
        for k, v in pairs(ctx) do sub[k] = v end
        sub.view    = s.view
        sub.frameW  = s.spanW   -- nil -> natural size in computeWindowCells
        sub.frameH  = s.spanH
        sub.originX = s.x       -- offsets the slot's CELLS (panel positions);
        sub.originY = s.y       -- sections/widgets follow via parent-relative coords
        local p = self:Compute(config, sub)
        -- Merge directly -- the origin already moved the panels; offsetting
        -- placements again here would double-shift parent-relative children.
        for id, r in pairs(p) do
            placements[id] = r
        end
    end
    return placements
end

-- ===== computeWindowCells helpers =========================================

-- Resolve the cell-name a panel occupies in the named view. Panels have
-- `cell = { viewA = "cellName", viewB = "otherCell", ... }`. Returns nil
-- if the panel has no cell mapping for that view.
--
-- Named "resolve" (not "panel...") because it's an accessor -- returns a
-- value, not a predicate. Sister helpers _panelTargetsView /
-- _panelIsStandaloneOnly are bool predicates and use the _panel* prefix.
local function _resolvePanelCell(panelSpec, view)
    return panelSpec.cell and panelSpec.cell[view] or nil
end

-- Determine which row + col indices have at least one VISIBLE panel.
-- Spanned tracks must stay live even when neighbors are hidden (a colSpan'd
-- panel must keep its sibling track alive or width collapses).
local function _computeLiveRowsCols(panels, view, viewSpec, ctx)
    local liveRows, liveCols = {}, {}
    for panelId, panelSpec in pairs(panels) do
        local visible = ctx == nil or ctx.panelVisible == nil
            or ctx.panelVisible[panelId] ~= false  -- exception(false-positive): map is fully populated by Compute each pass; false = no cell in this view OR hidden by its own visibility selector
        local cellName = _resolvePanelCell(panelSpec, view)
        local cellSpec = cellName and (viewSpec.cells or {})[cellName] or nil
        if visible and cellSpec then
            local rowStart, rowSpan = cellSpec.row, cellSpec.rowSpan
            local colStart, colSpan = cellSpec.col, cellSpec.colSpan
            for r = rowStart, rowStart + rowSpan - 1 do liveRows[r] = true end
            for c = colStart, colStart + colSpan - 1 do liveCols[c] = true end
        end
    end
    return liveRows, liveCols
end

-- Given a track template (e.g. { 200, "fill", 150 }) + total along-axis
-- length + per-track live-mask, return (sizes[], offsets[]) -- the
-- per-track size and absolute offset from origin. "fill" entries split
-- the remaining slack equally. Dead tracks (not in liveMask) get size=0
-- and the previous offset (zero-width gap; downstream knows to skip).
local function _resolveTracks(template, total, gap, liveMask)
    -- A track contributes an inter-track gap only if it actually takes space:
    -- a "fill" track or a fixed track with size > 0. Fixed 0-size tracks (a
    -- dynamicRows/Columns collapse -- e.g. lumber session-only mode zeros the
    -- counter + action rows) add NO gap, else the window gains phantom padding
    -- where the collapsed track used to be. Must stay in lockstep with
    -- GetViewDimensions:sumTracks (same 0-size-excluded gap count).
    local fixedSum, flex, gapCount = 0, 0, 0
    for i, t in ipairs(template) do
        local live = not liveMask or liveMask[i]
        if live then
            if t == "fill" then
                flex = flex + 1
                gapCount = gapCount + 1
            else
                local n = tonumber(t) or 0
                fixedSum = fixedSum + n
                if n > 0 then gapCount = gapCount + 1 end
            end
        end
    end
    local gapTotal = math.max(0, gapCount - 1) * gap
    local flexSize = flex > 0 and math.max(0, (total - fixedSum - gapTotal) / flex) or 0
    local sizes, offsets = {}, {}
    local cursor = 0
    for i, t in ipairs(template) do
        local live = not liveMask or liveMask[i]
        if live then
            sizes[i]   = (t == "fill") and flexSize or (tonumber(t) or 0)
            offsets[i] = cursor
            cursor = cursor + sizes[i]
            if t == "fill" or sizes[i] > 0 then cursor = cursor + gap end
        else
            sizes[i]   = 0
            offsets[i] = cursor
        end
    end
    return sizes, offsets
end

-- Primitive: sum N consecutive track sizes starting at `start`, including
-- gap separators between consecutive non-zero entries. Skips dead tracks
-- (size 0) without consuming a gap. Returns the total along-axis size
-- for a (start, span) cell into a track array.
--
-- This is the canonical "spanned cell along one axis" math -- replaces
-- the col/row dedup that lived twice inside computeWindowCells.
local function _sumSpannedTracks(start, span, sizes, gap, nTracks)
    local total, hasAny = 0, false
    local stop = math.min(start + span - 1, nTracks)
    for i = start, stop do
        local s = sizes[i]
        if s > 0 then
            if hasAny then total = total + gap end
            total = total + s
            hasAny = true
        end
    end
    return total
end

local function computeWindowCells(config, view, ctx)
    local windowCfg = config.window
    local viewSpec  = windowCfg.views[view]
    -- Per-view padding override (HDG-ADR-025): chrome slot-views (status/chrome)
    -- set padding=0 so their content fills the slot flush -- the window's "sm"
    -- padding would otherwise inset + overflow a fixed-height bar (the rail sat
    -- 4px low and spilled past the window bottom). nil -> the window default.
    local vpad = viewSpec.padding
    if vpad == nil then vpad = windowCfg.padding end
    -- Per-side padding: normalizePadding handles a scalar ("sm" -> all sides
    -- equal, the common case) OR a { left/right/top/bottom } table for
    -- asymmetric insets -- e.g. the nav slot sets right=0 so its seam to the
    -- content is a single gap (the content's own left pad), not a doubled one.
    local pads = normalizePadding(vpad)
    local padL, padR = clamp(pads.left), clamp(pads.right)
    local padT, padB = clamp(pads.top),  clamp(pads.bottom)
    local gap = clamp(resolveSpacing(windowCfg.gap))
    -- Slot composition (HDG-ADR-025): an edge slot (top/bottom/left/right)
    -- spans the window's body extent, not the view's own natural size.
    -- ComposeWindow passes the spanned width/height via ctx.frameW/frameH so
    -- the slot-view's "fill" tracks stretch to the window. nil (every non-slot
    -- caller, and the `fill` slot) -> the view's natural GetViewDimensions size.
    local nw, nh = Layout:GetViewDimensions(config, view)
    local frameW = (ctx and ctx.frameW) or nw
    local frameH = (ctx and ctx.frameH) or nh
    local contentW = clamp(frameW - padL - padR)
    local contentH = clamp(frameH - padT - padB)
    -- Slot composition (HDG-ADR-025): ComposeWindow offsets a slot's CELLS
    -- (panel positions -- the only root-anchored placements) by the slot's
    -- region origin. Sections/widgets are parent-relative, so they inherit the
    -- shift via their moved panel -- offsetting them too would double-count
    -- (the dead-band bug). 0 for every non-slot caller.
    local originX = (ctx and ctx.originX) or 0
    local originY = (ctx and ctx.originY) or 0

    -- Honor dynamic columns/rows override (declared via dynamicColumns /
    -- dynamicRows on the view spec). Dynamic resolution drives both the
    -- outer window dimensions (GetViewDimensions above) and these inner
    -- cell tracks so layout stays internally consistent.
    local cols = Layout:ResolveViewTracks(viewSpec, "columns") or { "fill" }
    local rows = Layout:ResolveViewTracks(viewSpec, "rows")    or { "fill" }

    local liveRows, liveCols = _computeLiveRowsCols(config.panels or {}, view, viewSpec, ctx)
    local colSizes, colOffsets = _resolveTracks(cols, contentW, gap, liveCols)
    local rowSizes, rowOffsets = _resolveTracks(rows, contentH, gap, liveRows)

    -- Runtime track resolution. dynamicColumns/dynamicRows can return
    -- fewer tracks than a cell expects (e.g. Architect's detail cell sits
    -- at col=3, but projects.architectColumns drops col 3 while no room
    -- is picked). When the cell's anchor track is out-of-range at the
    -- current runtime resolution, skip rect emission entirely --
    -- panel-iteration in Layout:Compute treats `cells[cellName] == nil`
    -- as hidden.
    local nCols, nRows = #colSizes, #rowSizes
    local cells = {}
    for cellName, cellSpec in pairs(viewSpec.cells or {}) do
        local col, row = cellSpec.col, cellSpec.row
        if col <= nCols and row <= nRows then
            cells[cellName] = rect(
                originX + padL + colOffsets[col],
                originY + padT + rowOffsets[row],
                _sumSpannedTracks(col, cellSpec.colSpan, colSizes, gap, nCols),
                _sumSpannedTracks(row, cellSpec.rowSpan, rowSizes, gap, nRows)
            )
        end
    end

    return cells, frameW, frameH
end

-- Child indexing -- routed by (parentId, slot). Default slot = "body". -------

-- What `visible` (selector / bool / function) says of a spec.
local function _isWanted(spec, state, ctx)
    local v = spec.visible
    if v == nil then return true end   -- no `visible` directive at all -> visible
    if type(v) == "boolean" then return v end
    -- Selector / function form: treat both `false` AND `nil` as hidden.
    -- Earlier code only checked `~= false`, so a selector returning `nil`
    -- (common when `a and a.x ~= nil` short-circuits) was treated as
    -- visible. That caused widgets to render when their visible selector
    -- returned nil (no selection) instead of being hidden.
    local result
    if type(v) == "string" then
        -- Selector form. state is required; a nil state here is a caller bug, so let the
        -- selector strict-read + loud-fail rather than silently defaulting to visible
        -- (the old `and state` fell through to `return true` = render-everything).
        result = HDG.Selectors:Call(v, state, ctx)
    elseif type(v) == "function" then
        result = v(state, ctx)
    else
        return true   -- unknown form: default visible (validator should flag instead)
    end
    return result ~= false and result ~= nil
end

-- Single visibility gate: combines `visibleInViews` (static view-list) AND
-- `visible` (selector / bool / function) into one yes-or-no. If either says
-- "no", the spec is excluded from the index.
--
-- Cascade falls out for free: a hidden parent doesn't appear in its
-- grandparent's child list, so layoutContainer never recurses into it.
-- Children of a hidden parent may still get index entries (under the
-- hidden parent's id) but no one reaches those entries, so no placements
-- are computed and Apply auto-hides the orphans.
local function shouldRender(spec, view, state, ctx)
    local vv = spec.visibleInViews
    if vv ~= nil then
        local found = false
        for _, m in ipairs(vv) do if m == view then found = true; break end end
        if not found then return false end
    end
    return _isWanted(spec, state, ctx)
end

local _enclosingPanelOf  -- forward: defined beside findEnclosingPanel, which it walks

-- `live` = the panel map Compute resolved for this pass: true only for a panel
-- that has a cell in this view AND whose own visibility did not hide it. The
-- placement loop only ever descends from live panels, so a section or widget
-- under any other panel was resolved and indexed for nobody -- and that was
-- most of the work: ~1,080 specs across every view of the addon walked per
-- pass, 170 visibility selectors evaluated, ~2.4 MB allocated per dispatch,
-- three quarters of everything the addon allocated in a session (2026-09-13
-- allocation profile). Now a spec is looked at only when its enclosing panel
-- is live. A spec whose in-chain reaches no panel is a validator error, not a
-- layout case; it indexes nowhere either way.
-- A registered spec the map does not know is either an in-chain that reaches
-- no panel (the validator's job, at boot) or a spec registered AFTER the map
-- was built. Both used to index silently under a parent nobody descends from;
-- with the prune they would vanish from the screen silently instead. Say so.
local function _panelOf(enclosing, id)
    local panel = enclosing[id]
    if panel == nil then
        error(("Layout: spec %q has no enclosing panel in the layout map -- registered after the first Compute, or its in-chain reaches no panel"):format(tostring(id)), 2)
    end
    return panel
end

-- parentId -> slot -> { { id, spec, order }, ... }, every section and widget under its parent.
local function _entriesByParent(config)
    local map = {}
    local function add(parentId, childId, spec)
        if not parentId then return end
        local slot = spec.slot or "body"
        map[parentId] = map[parentId] or {}
        map[parentId][slot] = map[parentId][slot] or {}
        local entries = map[parentId][slot]
        entries[#entries + 1] = { id = childId, spec = spec, order = spec.order }
    end
    for id, spec in pairs(config.sections or {}) do add(spec["in"], id, spec) end
    for id, spec in pairs(config.widgets  or {}) do add(spec["in"], id, spec) end
    return map
end

-- One slot's children in `order`.
local function _bucketOf(parentId, slotName, entries)
    table.sort(entries, function(a, b) return a.order < b.order end)
    local bucket = { parentId = parentId, slotName = slotName, ids = {}, specs = {} }
    for i, e in ipairs(entries) do bucket.ids[i], bucket.specs[i] = e.id, e.spec end
    return bucket
end

-- panelId -> { bucket, ... }: the children of the panel and of every section in it, built
-- once per config (weak key, like the enclosing-panel map). The order is static config;
-- sorting it on every pass, through a scratch entry per spec, was a third of the engine's
-- own per-pass garbage (2026-09-13 audit). By panel, so a pass reads the panels on screen
-- and no others: asking every spec of the addon for its panel, once per slot view, was
-- half of what a click cost (performance review 2026-12-30).
local _bucketsCache = setmetatable({}, { __mode = "k" })
local function _bucketsByPanel(config)
    local byPanel = _bucketsCache[config]
    if byPanel then return byPanel end
    byPanel = {}
    local enclosing = _enclosingPanelOf(config)
    for parentId, slots in pairs(_entriesByParent(config)) do
        for slotName, entries in pairs(slots) do
            local panel = _panelOf(enclosing, entries[1].id)   -- siblings share their parent's panel
            byPanel[panel] = byPanel[panel] or {}
            table.insert(byPanel[panel], _bucketOf(parentId, slotName, entries))
        end
    end
    _bucketsCache[config] = byPanel
    return byPanel
end

-- The ids of a bucket this pass shows, or nil.
local function _shownIds(bucket, view, state, ctx)
    local shown
    for i, spec in ipairs(bucket.specs) do
        if shouldRender(spec, view, state, ctx) then
            shown = shown or {}
            shown[#shown + 1] = bucket.ids[i]
        end
    end
    return shown
end

local function _indexPanel(index, buckets, view, state, ctx)
    for _, bucket in ipairs(buckets) do
        local shown = _shownIds(bucket, view, state, ctx)
        if shown then
            index[bucket.parentId] = index[bucket.parentId] or {}
            index[bucket.parentId][bucket.slotName] = shown
        end
    end
end

local function buildChildIndex(config, view, state, ctx, live)
    local index = {}
    for panelId, buckets in pairs(_bucketsByPanel(config)) do
        if live[panelId] then _indexPanel(index, buckets, view, state, ctx) end
    end
    return index
end

-- Slots ----------------------------------------------------------------------

-- Resolve the layout direction for a (slotName, declaredLayout) pair.
-- Returns the declared value if set; otherwise header/footer default
-- horizontal (read direction matches "by-row toolbar"), all others
-- default vertical (column of stacked widgets). Shared by getPanelSlots
-- (at build-time, writes resolved value into slot table) and by the gate's Layout:Validate.
local function _defaultSlotLayout(slotName, declaredLayout)
    return declaredLayout
        or ((slotName == "header" or slotName == "footer") and "horizontal")
        or "vertical"
end
Layout.DefaultSlotLayout = _defaultSlotLayout

local function getPanelSlots(panelSpec)
    local declared = panelSpec.slots
    if not declared then
        return { body = { layout = panelSpec.bodyLayout or "vertical" } }
    end

    -- Default each slot's layout if missing; default header/footer heights.
    local slots = {}
    for name, slotSpec in pairs(declared) do
        local merged = {}
        for k, v in pairs(slotSpec) do merged[k] = v end
        merged.layout = _defaultSlotLayout(name, merged.layout)
        if name == "header" and not merged.height then merged.height = DEFAULT_HEADER_HEIGHT end
        if name == "footer" and not merged.height then merged.height = DEFAULT_FOOTER_HEIGHT end
        slots[name] = merged
    end
    if not slots.body then
        slots.body = { layout = panelSpec.bodyLayout or "vertical" }
    end
    return slots
end

local function computeSlotRects(panelRect, slots)
    local headerH = slots.header and clamp(slots.header.height) or 0
    local footerH = slots.footer and clamp(slots.footer.height) or 0
    local bodyH = clamp(panelRect.height - headerH - footerH)

    local out = {}
    if slots.header then
        out.header = rect(0, 0, panelRect.width, headerH)
    end
    out.body = rect(0, headerH, panelRect.width, bodyH)
    if slots.footer then
        out.footer = rect(0, headerH + bodyH, panelRect.width, footerH)
    end
    return out
end

-- Stack / fill layout (used by sections AND panel slots) ---------------------

local layoutContainer  -- forward

local function applyPadding(r, paddingSpec)
    local pad = normalizePadding(paddingSpec)
    return rect(r.x + pad.left, r.y + pad.top,
                r.width  - _padHorizontal(pad),
                r.height - _padVertical(pad))
end

-- Pre-pass: sum descendants for "content" sized children. Walks the spec tree
-- (sections + widgets) under the given id, summing fixed sizes and gaps along
-- the parent's axis. Returns nil if any descendant is "fill"/nil (indeterminate).
local measureContent

-- An overlay section is as long as the longest child that has a length of its own; one
-- that only stretches (a backing) does not count. nil when none has.
local function _measureOverlay(children, spec, axis, config, index)
    local longest
    for _, childId in ipairs(children) do
        local cspec = specFor(config, childId)
        local s = cspec and getAlong(cspec, axis, childId)
        if s == "content" then s = measureContent(childId, axis, config, index) end
        if type(s) == "number" then longest = math.max(longest or 0, s) end
    end
    if not longest then return nil end
    local pad = normalizePadding(spec.padding)
    return longest + (axis == "vertical" and _padVertical(pad) or _padHorizontal(pad))
end

measureContent = function(id, axis, config, index)
    local spec = specFor(config, id)
    if not spec then return 0 end

    local own = getAlong(spec, axis, id)
    if type(own) == "number" then return own end

    local slots = index[id] or {}
    -- Sections store all children under "body" key (slots only matter on panels).
    local children = slots.body
    if not children or #children == 0 then return 0 end

    if spec.layout == "fill" then return _measureOverlay(children, spec, axis, config, index) end
    local localAxis = spec.layout == "horizontal" and "horizontal"
        or spec.layout == "vertical" and "vertical"
        or axis  -- inherit from parent for "fill" sections
    -- Asked for the side its children do not run along (a row's height), it is as long as
    -- the longest of them.
    if localAxis ~= axis then return _measureOverlay(children, spec, axis, config, index) end
    local total = 0
    for _, childId in ipairs(children) do
        local cspec = specFor(config, childId)
        if not cspec then return nil end
        local s = getAlong(cspec, localAxis, childId)
        if s == "content" then
            s = measureContent(childId, localAxis, config, index)
        end
        if type(s) ~= "number" then return nil end
        total = total + s
    end
    local gap = clamp(resolveSpacing(spec.gap))
    total = total + math.max(0, #children - 1) * gap

    local pad = normalizePadding(spec.padding)
    return total + (axis == "vertical" and _padVertical(pad) or _padHorizontal(pad))
end

-- Measure children for axis layout. Walks each child once, resolves its
-- along-axis size via spec (number / "fill" / "content"). "content" sizes
-- recurse through measureContent. Returns parallel arrays + totals.
local function _measureStackChildren(children, config, axis, index)
    local sizes = {}
    local fixedSum, flexCount, contentSum = 0, 0, 0
    for _, childId in ipairs(children) do
        local cspec = specFor(config, childId)
        local s = cspec and getAlong(cspec, axis, childId)
        if s == "content" then
            s = measureContent(childId, axis, config, index) or "fill"
        end
        if s == nil or s == "fill" then
            flexCount = flexCount + 1
            sizes[#sizes + 1] = "fill"
        else
            sizes[#sizes + 1] = s
            fixedSum = fixedSum + s
            contentSum = contentSum + s
        end
    end
    return sizes, fixedSum, flexCount, contentSum
end

-- Children's fixed sizes + gap budget exceed the available along-axis
-- length: container will overflow. Dedupe per (containerId, axis, along)
-- so a single bad row only warns once. Routes through Log:Warn so it
-- lands in the debug tab + auto-chat-prints via the trace consumer.
local function _warnOverSpec(containerId, axis, along, fixedSum, gapTotal, flexCount)
    if (fixedSum + gapTotal) <= along + 1 then return end
    Layout._overSpecWarned = Layout._overSpecWarned or {}
    local key = (containerId or "?") .. "|" .. axis .. "|" .. tostring(along)
    if Layout._overSpecWarned[key] then return end
    Layout._overSpecWarned[key] = true
    local text = string.format(
        "over-spec in %q (%s): %dpx available but children need %dpx "
        .. "(fixed=%d, gap=%d, %d flex). Drop a fixed %s or split the container.",
        containerId or "(unknown)", axis, math.floor(along + 0.5),
        math.floor(fixedSum + gapTotal + 0.5), math.floor(fixedSum + 0.5),
        math.floor(gapTotal + 0.5), flexCount,
        axis == "vertical" and "height" or "width")
    HDG.Log:Warn("layout", text)
end

-- Compute one child's rect for stack-axis positioning. Centers across the
-- cross-axis when the child declares a fixed cross-size; otherwise the
-- child fills the cross-axis fully.
local function _computeStackChildRect(axis, inner, cursor, size, crossSize)
    if axis == "vertical" then
        if type(crossSize) == "number" then
            local x = inner.x + (inner.width - crossSize) / 2
            return rect(x, cursor, crossSize, size)
        end
        return rect(inner.x, cursor, inner.width, size)
    end
    -- horizontal
    if type(crossSize) == "number" then
        local y = inner.y + (inner.height - crossSize) / 2
        return rect(cursor, y, size, crossSize)
    end
    return rect(cursor, inner.y, size, inner.height)
end

-- Resolve the starting cursor for an axis layout. Normal layouts start
-- at the inner edge; right-aligned horizontal layouts WITHOUT flex children
-- start past the fixed cluster (flex children absorb slack so the shift
-- would overflow if any are present).
local function _stackStartCursor(specOrSlot, axis, inner, flexCount, contentSum, gapTotal)
    local cursor = (axis == "vertical") and inner.y or inner.x
    if specOrSlot.align == "right" and axis == "horizontal" and flexCount == 0 then
        cursor = inner.x + inner.width - (contentSum + gapTotal)
        -- Overflow (content wider than the container): clamp to the left edge so children
        -- clip INSIDE the container instead of rendering at a negative x off its left.
        -- (_warnOverSpec already fires for this case in layoutStack.)
        if cursor < inner.x then cursor = inner.x end
    end
    return cursor
end

local function layoutStack(specOrSlot, parentRect, children, placements, config, index, containerId)
    local inner = applyPadding(parentRect, specOrSlot.padding)
    local layout = specOrSlot.layout or "vertical"
    local axis = (layout == "horizontal") and "horizontal" or (layout == "fill" and "fill" or "vertical")

    -- Fill axis: every child gets the full inner rect (overlay layout).
    if axis == "fill" then
        for _, childId in ipairs(children) do
            layoutContainer(childId, inner, placements, config, index, false)
        end
        return
    end

    local along    = (axis == "vertical") and inner.height or inner.width
    local gap      = clamp(resolveSpacing(specOrSlot.gap))
    local sizes, fixedSum, flexCount, contentSum = _measureStackChildren(children, config, axis, index)
    local gapTotal = math.max(0, #children - 1) * gap
    local flexAvail = math.max(0, along - fixedSum - gapTotal)
    _warnOverSpec(containerId, axis, along, fixedSum, gapTotal, flexCount)

    local flexSize = flexCount > 0 and (flexAvail / flexCount) or 0
    local cursor = _stackStartCursor(specOrSlot, axis, inner, flexCount, contentSum, gapTotal)

    for i, childId in ipairs(children) do
        local size = sizes[i] == "fill" and flexSize or sizes[i]
        local cspec = specFor(config, childId)
        local crossSize = cspec and getCross(cspec, axis)
        local childRect = _computeStackChildRect(axis, inner, cursor, size, crossSize)
        layoutContainer(childId, childRect, placements, config, index, false)
        cursor = cursor + size + gap
    end
end

-- Container layout -----------------------------------------------------------

-- Lay out one panel: compute slot rects, stamp each slot's placement,
-- delegate each slot's child list to layoutStack.
local function _layoutPanelSlots(id, parentRect, spec, placements, config, index)
    local slots          = getPanelSlots(spec)
    local slotRects      = computeSlotRects(parentRect, slots)
    local panelChildren  = index[id] or {}
    for slotName, slotSpec in pairs(slots) do
        local slotRect = slotRects[slotName]
        if slotRect then
            placements[id .. "." .. slotName] = slotRect
            local children = panelChildren[slotName] or {}
            layoutStack(slotSpec, slotRect, children, placements, config, index,
                        id .. "." .. slotName)
        end
    end
end

-- Lay out one section (non-panel container): stack body children inside
-- parentRect, OR inside a section-local (0,0,w,h) rect when the section
-- declares chrome.
--
-- Chrome detection uses `~= nil` so the `inset` sentinel value
-- (CHROME_TEMPLATES["inset"] = false, meaning "plain Frame, no template
-- inheritance") is still recognised -- otherwise widgets inside an inset
-- section would be section-parented but get panel-relative placements,
-- anchoring them outside the section rect.
local function _layoutSectionChildren(id, parentRect, spec, placements, config, index)
    local slots    = index[id] or {}
    local children = slots.body or {}
    if spec.chrome and CHROME_TEMPLATES[spec.chrome] ~= nil then
        local localRect = rect(0, 0, parentRect.width, parentRect.height)
        layoutStack(spec, localRect, children, placements, config, index, id)
    else
        layoutStack(spec, parentRect, children, placements, config, index, id)
    end
end

layoutContainer = function(id, parentRect, placements, config, index, isPanel)
    placements[id] = parentRect
    local spec = specFor(config, id)
    if not spec then return end
    if isPanel then
        _layoutPanelSlots(id, parentRect, spec, placements, config, index)
    else
        _layoutSectionChildren(id, parentRect, spec, placements, config, index)
    end
end

-- Public API -----------------------------------------------------------------

local _panelVisibleCache = setmetatable({}, { __mode = "k" })
local function _panelVisibleScratch(config, view)
    local byView = _panelVisibleCache[config]
    if not byView then byView = {}; _panelVisibleCache[config] = byView end
    local map = byView[view]
    if not map then map = {}; byView[view] = map end
    return map
end

-- Widget ids whose spec asks for an intrinsic ("auto" width or height), once
-- per config. getAlong reads Layout._intrinsics for these ids and no other.
local _autoSizedCache = setmetatable({}, { __mode = "k" })
local function _autoSizedIds(config)
    local ids = _autoSizedCache[config]
    if ids then return ids end
    ids = {}
    for id, spec in pairs(config.widgets or {}) do
        if spec.width == "auto" or spec.height == "auto" then ids[#ids + 1] = id end
    end
    _autoSizedCache[config] = ids
    return ids
end

-- The intrinsics a Compute reads: id -> { width, height } for each auto-sized
-- widget that has reported one, taken from the widget's _intrinsicWidth/Height
-- (stamped by its dispatcher during Bind). One table per frame, entries reused
-- in place: the previous shape harvested every widget on the frame into fresh
-- tables each pass, 492 of them, 94% for ids no spec ever asked about.
-- nil when the frame has no widget map (nothing built yet).
function Layout:HarvestIntrinsics(frame, config)
    local widgets = frame.widgets
    if not widgets then return nil end
    local out = frame._intrinsics
    if not out then out = {}; frame._intrinsics = out end
    for _, id in ipairs(_autoSizedIds(config)) do
        local w = widgets[id]
        local iw = w and w._intrinsicWidth
        local ih = w and w._intrinsicHeight
        if iw or ih then
            local e = out[id]
            if e then e.width, e.height = iw, ih
            else out[id] = { width = iw, height = ih } end
        else
            out[id] = nil
        end
    end
    return out
end

-- Every state path a layout pass for `view` can depend on: the active view,
-- the view's dynamic track selectors, every `visible` selector of a panel with
-- a cell in the view and of the sections and widgets under those panels, and
-- the bindings of auto-sized widgets (their intrinsics move with their data).
-- "*" when any of those reads "*". Static config, so once per (config, view).
local _viewInterestCache = setmetatable({}, { __mode = "k" })
local function _viewInterest(config, view)
    local byView = _viewInterestCache[config]
    if not byView then byView = {}; _viewInterestCache[config] = byView end
    local interest = byView[view]
    if interest then return interest end

    interest = { "account.ui.view" }
    local function addSelector(sel)
        if interest ~= "*" and type(sel) == "string" then
            interest = HDG.Paths.Union(interest, HDG.Selectors:GetReads(sel))
        end
    end
    local function addBinding(binding)
        if type(binding) == "string" then binding = { binding } end
        if type(binding) ~= "table" then return end
        for _, sel in pairs(binding) do
            if type(sel) == "string" and sel:sub(1, 7) ~= "static:" and sel:sub(1, 7) ~= "locale:" then
                addSelector(sel)
            end
        end
    end

    local viewSpec = config.window.views[view]
    addSelector(viewSpec.dynamicColumns)
    addSelector(viewSpec.dynamicRows)
    local targets = {}
    for panelId, panelSpec in pairs(config.panels or {}) do
        if _resolvePanelCell(panelSpec, view) ~= nil then
            targets[panelId] = true
            addSelector(panelSpec.visible)
        end
    end
    local enclosing = _enclosingPanelOf(config)
    for id, spec in pairs(config.sections or {}) do
        if targets[enclosing[id]] then addSelector(spec.visible) end
    end
    for id, spec in pairs(config.widgets or {}) do
        if targets[enclosing[id]] then
            addSelector(spec.visible)
            if spec.width == "auto" or spec.height == "auto" then addBinding(spec.binding) end
        end
    end
    byView[view] = interest
    return interest
end

-- The interest set of a whole window pass: every slot view it composes. Keyed
-- on the fill view (the edge slots are static per window). The main frame's
-- Layout stage skips Compute when a dispatch touches none of it: before this
-- gate every non-log dispatch ran a full solve, the 260 KB floor of every
-- pipeline pass (2026-09-13 audit, item 5).
local _windowInterestCache = setmetatable({}, { __mode = "k" })
function Layout:WindowInterest(config, windowName, state)
    config = config or HDG.LayoutConfig
    local slots = resolveWindowSlots(config, windowName, state)
    local byFill = _windowInterestCache[config]
    if not byFill then byFill = {}; _windowInterestCache[config] = byFill end
    local key = windowName .. "/" .. tostring(slots.fill)
    local interest = byFill[key]
    if interest then return interest end
    interest = {}
    for _, slot in ipairs({ "top", "bottom", "left", "right", "corner", "fill" }) do
        local view = slots[slot]
        if view then
            interest = HDG.Paths.Union(interest, _viewInterest(config, view))
            if interest == "*" then break end
        end
    end
    for _, sel in pairs(config.windows[windowName].slotVisible or {}) do   -- exception(optional): slotVisible in FLOAT_WINDOW_FIELDS
        interest = HDG.Paths.Union(interest, HDG.Selectors:GetReads(sel))
    end
    byFill[key] = interest
    return interest
end

function Layout:Compute(config, ctx)
    config = config or HDG.LayoutConfig
    if not config then error("Layout:Compute: no config (pass one or set HDG.LayoutConfig)", 2) end
    -- Shallow-copy ctx so Compute doesn't mutate the CALLER's table (purity contract):
    -- it populates panelVisible below + harvests intrinsics. ComposeWindow already passes
    -- a throwaway sub-ctx, but a direct Compute caller shouldn't see injected fields.
    local src = ctx or {}
    ctx = {}
    for k, v in pairs(src) do ctx[k] = v end
    local view = ctx.view or config.window.defaultView

    -- Resolve `visible` selectors on PANELS too. shouldRender
    -- handles sections + widgets already; panels were never evaluated, so
    -- panel.visible bindings (queue/materials/warehouse mode-toggle) were
    -- silently ignored. Populate ctx.panelVisible with the resolved bool
    -- so computeWindowCells + the placement loop both honor it.
    -- The map is fully repopulated below, so one table per (config, view)
    -- serves every pass instead of four fresh 67-entry tables a pass.
    ctx.panelVisible = ctx.panelVisible or _panelVisibleScratch(config, view)
    if config.panels then
        for panelId, panelSpec in pairs(config.panels) do
            -- A panel with no cell in this view cannot render here, so its
            -- visibility selector is not consulted. After this loop the map
            -- reads "live in this pass", which buildChildIndex uses to skip
            -- every subtree the placement loop below would never reach.
            if _resolvePanelCell(panelSpec, view) == nil then
                ctx.panelVisible[panelId] = false
            elseif shouldRender(panelSpec, view, ctx.state, ctx) then
                ctx.panelVisible[panelId] = true
            else
                ctx.panelVisible[panelId] = false
            end
        end
    end

    local cells = computeWindowCells(config, view, ctx)

    local placements = {}
    -- buildChildIndex resolves `visibleInViews` + `visible` for every spec
    -- and excludes hidden entries from the index. layoutContainer then
    -- iterates only visible children, so the flex math allocates the full
    -- slot to siblings of a hidden child without any extra bookkeeping.
    local index = buildChildIndex(config, view, ctx.state, ctx, ctx.panelVisible)

    -- _overSpecWarned dedupe persists across Compute passes (intentional).
    -- Earlier code reset this per-Compute; combined with Log:Warn routing
    -- (which dispatches LOG_PUSH -> Notify -> Refresh -> Compute) it caused
    -- a feedback loop where the layout warning self-triggered indefinitely.
    -- Dedupe key is `(containerId, along)`; geometry changes naturally
    -- introduce new keys and re-fire warnings on real layout-shape shifts.
    -- Intrinsics for `width = "auto"` / `height = "auto"` widgets, harvested
    -- by the caller (MainFrame) from each widget's _intrinsicWidth/Height.
    Layout._intrinsics = ctx.intrinsics

    for panelId, panelSpec in pairs(config.panels or {}) do
        local cellName = _resolvePanelCell(panelSpec, view)
        local visible = ctx.panelVisible == nil or ctx.panelVisible[panelId] ~= false  -- exception(false-positive): map is fully populated by Compute each pass; false = no cell in this view OR hidden by its own visibility selector
        local cellRect = cellName and cells[cellName] or nil
        if cellName and cellRect and visible then
            layoutContainer(panelId, cellRect, placements, config, index, true)
        else
            placements[panelId] = nil
        end
    end

    -- Clear the per-Compute intrinsics scratch (getAlong reads it during the solve above
    -- and nil-checks it). Set fresh each Compute, so no cross-pass leak; threading it
    -- through the solver hot path isn't worth the churn for a non-re-entrant path.
    Layout._intrinsics = nil
    return placements
end

local function rectsEqual(a, b)
    if not a or not b then return false end
    return a.x == b.x and a.y == b.y and a.width == b.width and a.height == b.height
end

local function ApplyOne(widget, region)
    if not widget or not region then return end
    -- Diffing stub: skip if the rect is identical to the last applied. Cheap
    -- win for full-Refresh-on-every-state-change patterns; foundation for a
    -- proper reactive-update layer later (compare prev placements -> only
    -- touch widgets whose rects changed). Sound because Layout is the SOLE
    -- writer of widget geometry -- intrinsic measurement reads natural width via
    -- GetUnboundedStringWidth (a pure read, no SetWidth probe), so nothing
    -- mutates a widget's size out of band to invalidate this cache.
    if rectsEqual(widget._lastRect, region) then return end
    local lr = widget._lastRect
    if lr then  -- reuse in place: one table per widget for life, not per geometry change
        lr.x, lr.y, lr.width, lr.height = region.x, region.y, region.width, region.height
    else
        widget._lastRect = { x = region.x, y = region.y, width = region.width, height = region.height }
    end

    if widget.ApplyLayout then widget:ApplyLayout(region); return end  -- exception(optional): ApplyLayout is an optional override protocol (e.g. CardGrid); absent = default anchor path
    widget:ClearAllPoints()
    widget:SetPoint("TOPLEFT", region.x, -region.y)
    widget:SetSize(region.width, region.height)
    -- Hook for animation / transition layer (no-op today). Surfaces or themes
    -- can attach :OnLayoutChanged(rect) to a widget to react to placement.
    if widget.OnLayoutChanged then  -- exception(optional): OnLayoutChanged is an optional extension protocol; absent = no-op
        widget:OnLayoutChanged(region)   -- strict (ADR-042): attached hooks are internal code, fail loud
    end
end

local function SetVisible(widget, visible)
    if not widget then return end   -- placement id with no built widget (engine-maintained)
    if visible then widget:Show() else widget:Hide() end
end

-- Primitive: apply placements to every (id -> widget) pair, hiding any
-- with no placement and showing those that have one. Optional `onApplied`
-- runs per-applied (widget, region) for per-collection extras like the
-- deferred-skinner logic on slot chromes. True when any onApplied returned true.
local function _applyToPlaced(items, placements, onApplied)
    if not items then return false end
    local flagged = false
    for id, widget in pairs(items) do
        local r = placements[id]
        if r then
            ApplyOne(widget, r)
            SetVisible(widget, true)
            if onApplied and onApplied(id, widget, r) then flagged = true end
        else
            SetVisible(widget, false)
        end
    end
    return flagged
end

-- Deferred skinner application -- runs ONCE per slot chrome, the first
-- time the frame has a real rect. See BuildAll's chrome._pendingSkin
-- assignment for why we can't paint at build-time (zero rect means
-- SetAllPoints anchors into a 0x0 box and bg never paints until next
-- refresh -- visible header flicker).
local function _applyPendingSkin(_id, chrome, _region)
    if not chrome._pendingSkin then return end
    HDG.Theme:Register(chrome, chrome._pendingSkin)
    chrome._pendingSkin = nil
end

-- A placed widget whose binding went stale while it was hidden (or was never
-- pushed) is pushed in the pass that reveals it -- after its Show, so a Frame's
-- OnShow hook gets there first and nothing is pushed twice.
local function _pushStaleBinding(_id, widget, _region)
    return HDG.BindingEngine:PushIfStale(widget)
end

-- Returns true when a revealed widget's push moved an auto-sized intrinsic,
-- i.e. these placements were solved against a stale size.
function Layout:Apply(rootFrame, placements)
    if not rootFrame or not placements then return end
    _applyToPlaced(rootFrame.panels,      placements)
    _applyToPlaced(rootFrame.sections,    placements)
    _applyToPlaced(rootFrame.slotChromes, placements, _applyPendingSkin)
    HDG.BindingEngine:SetRevealing(true)
    local moved = _applyToPlaced(rootFrame.widgets, placements, _pushStaleBinding)
    HDG.BindingEngine:SetRevealing(false)
    return moved
end

-- One window's layout pass: harvest intrinsics, compose, apply. When Apply's
-- reveal pushes moved an auto-sized intrinsic, solve once more; the second
-- Apply finds every placed widget current, so this never loops.
-- With perf on, each step of each pass is a lap of its own (HDG.Perf, layout
-- passes); off, every lap is a nil-check.
local PASS_LAPS = {
    { harvest = "pass 1 harvest", compose = "pass 1 compose", apply = "pass 1 apply" },
    { harvest = "pass 2 harvest", compose = "pass 2 compose", apply = "pass 2 apply" },
}
function Layout:LayoutWindow(frame, config, windowName, state)
    local perf = HDG.Perf
    local laps = perf:OpenLayoutLaps(windowName)
    for pass = 1, 2 do
        local lap = PASS_LAPS[pass]
        local intrinsics = self:HarvestIntrinsics(frame, config)
        perf:LayoutLap(laps, lap.harvest)
        local placements = self:ComposeWindow(config, windowName, {
            state      = state,
            intrinsics = intrinsics,
        })
        perf:LayoutLap(laps, lap.compose)
        frame.placements = placements
        local moved = self:Apply(frame, placements)
        perf:LayoutLap(laps, lap.apply)
        if not moved then break end
    end
    perf:CloseLayoutLaps(laps)
end

-- Build phase ----------------------------------------------------------------

local function findEnclosingPanel(id, config)
    local visited = {}
    local cursor = id
    while cursor and not visited[cursor] do
        visited[cursor] = true
        if config.panels and config.panels[cursor] then return cursor end
        local spec = (config.sections and config.sections[cursor])
                  or (config.widgets and config.widgets[cursor])
        cursor = spec and spec["in"] or nil
    end
    return nil
end

-- Can this widget be used as things stand? The window isn't redrawn in combat, so what is
-- on screen can outlive what it acts on: a closed piece's + Shopping list saved an entry
-- with no item (review 2026-12-30). Clicks, tooltips and typing ask here first.
-- True for what LayoutConfig doesn't name: a list's row acts on its own data.
function Layout:IsOffered(widget)
    if not InCombatLockdown() then return true end   -- out of combat the screen is the state
    local config, state, ctx = HDG.LayoutConfig, HDG.Store:GetState(), {}
    local spec = config.widgets[widget.id]
    if not spec then return true end   -- exception(nullable): a list's row
    local binding = spec.binding
    if type(binding) == "table" and binding.enabled and not HDG.Selectors:Call(binding.enabled, state, ctx) then return false end
    while spec do
        if not _isWanted(spec, state, ctx) then return false end
        local parent = spec["in"]
        spec = parent and (config.sections[parent] or config.panels[parent])   -- exception(nullable): a panel is in nothing
    end
    return true
end

-- id -> enclosing panel for every section and widget, built once per config
-- and cached against the config table itself (weak key, so a test that builds
-- a throwaway config does not pin it). LayoutConfig is assembled at file load
-- and nothing writes its tables afterwards, so the map is as static as the
-- specs it describes. Compute reads it every pass; walking the in-chains each
-- pass instead would spend the pointer hops the prune exists to avoid.
local _enclosingCache = setmetatable({}, { __mode = "k" })
_enclosingPanelOf = function(config)
    local map = _enclosingCache[config]
    if map then return map end
    map = {}
    for id in pairs(config.sections or {}) do map[id] = findEnclosingPanel(id, config) end
    for id in pairs(config.widgets  or {}) do map[id] = findEnclosingPanel(id, config) end
    _enclosingCache[config] = map
    return map
end

-- Walks up the in-chain returning the FIRST chromed section (or panel) that
-- encloses the widget. Used to determine widget parent: chromed sections
-- bear a real Frame and become widget parents; ordinary sections are virtual
-- and their child widgets parent through to the enclosing panel.
local function findEnclosingContainer(id, config)
    local visited = {}
    local cursor = (config.widgets and config.widgets[id]) and config.widgets[id]["in"] or nil
    while cursor and not visited[cursor] do
        visited[cursor] = true
        if config.panels and config.panels[cursor] then return cursor, "panel" end
        local sectionSpec = config.sections and config.sections[cursor]
        -- Note: `CHROME_TEMPLATES[chrome]` may be `false` (the `inset` sentinel
        -- meaning "plain Frame, no template inheritance"). Use `~= nil` so we
        -- recognise the section as a valid widget container in that case --
        -- otherwise widgets inside an inset section would walk past it and
        -- end up parented to the enclosing panel with panel-relative coords.
        if sectionSpec and sectionSpec.chrome and CHROME_TEMPLATES[sectionSpec.chrome] ~= nil then
            return cursor, "section"
        end
        cursor = sectionSpec and sectionSpec["in"] or nil
    end
    return nil, nil
end

-- ===== Layout:BuildAll helpers ============================================

-- Theme tinting tokens for section chrome (Blizzard templates ship with
-- brown/wood/slate bgs that we override via SectionBgTint Skinner).
local CHROME_BG_TOKEN = {
    card       = "surface.hover",    -- accent-washed detail fill (~10%) under the 3px accent bar (a contained detail block, not a lone stripe) -- via _attachChromeBgTint
    cardBorder = "surface.hover",    -- same fill as card; border (not stripe) drawn in _attachChromeBgTint
    popover    = "surface.panel",    -- solid: it covers what is under it; border as cardBorder
    tooltip    = "surface.panel_soft",
    inset      = "surface.sunken",
}

-- Does this panel's cell map target the named view?
local function _panelTargetsView(panelSpec, viewName)
    return _resolvePanelCell(panelSpec, viewName) ~= nil
end

-- Does this panel target ONLY standalone views? (used by excludeStandalone)
local function _panelIsStandaloneOnly(panelSpec, views)
    if not panelSpec.cell then return false end
    local any = false
    for vName in pairs(panelSpec.cell) do
        any = true
        local v = views[vName]
        if not (v and v.standalone) then return false end
    end
    return any  -- false for cell-less panels (defensive)
end

-- View-scope filter: opts.viewFilter restricts to one view; opts.excludeStandalone
-- skips standalone-only panels. Sections/widgets inherit the enclosing panel's verdict.
local function _makePanelPassesFilter(viewFilter, excludeStandalone, views)
    return function(panelSpec)
        if viewFilter and not _panelTargetsView(panelSpec, viewFilter) then return false end
        if excludeStandalone and _panelIsStandaloneOnly(panelSpec, views) then return false end
        return true
    end
end

-- Build a widget by looking up its WidgetType and calling .build.
-- Returns nil if the kind isn't registered or has no build fn.
--
-- Spec section 5: engines are views over the WidgetTypes registry. After
-- build, this consults the kind's `skin` field (string role name per spec
-- section 22) and registers with the Theme engine. Kinds needing a
-- non-default initial Skinner state (chip's `status`) declare an
-- `initialState(spec)` function on the WidgetType; the result is passed
-- through Theme:Register so the role + state land together.
--
-- Build callbacks NEVER call Theme:Register on the kind's root widget --
-- one source of truth for paint role assignment.
-- Display-string spec fields that may carry a "locale:KEY" prefix. Selector-path
-- fields (binding/visible/setConfig) are deliberately excluded -- the BindingEngine
-- already resolves "locale:" on bindings, and resolving a path field would corrupt it.
local LOCALE_TEXT_FIELDS = {
    "text", "label", "placeholder", "title", "value",
    "leftText", "rightText", "shiftText", "ctrlText", "dragText", "noteText", "selectionPrefix", "find",
}
Layout.LOCALE_TEXT_FIELDS = LOCALE_TEXT_FIELDS

-- Return a build-ready spec with any "locale:KEY" display fields resolved to text.
-- Plain specs pass through with no allocation. NEVER mutates the shared LayoutConfig
-- table: doing so would bake the first-built locale and stick it across rebuilds.
local function _resolveLocaleSpec(spec)
    if not HDG.Locale then return spec end  -- exception(boundary): Locale load-order partial in headless tests
    local needsCopy = false
    for _, f in ipairs(LOCALE_TEXT_FIELDS) do
        local v = spec[f]
        if type(v) == "string" and v:sub(1, 7) == "locale:" then needsCopy = true; break end
    end
    if not needsCopy then return spec end
    local copy = {}
    for k, v in pairs(spec) do copy[k] = v end
    for _, f in ipairs(LOCALE_TEXT_FIELDS) do
        copy[f] = HDG.Locale:Resolve(copy[f])
    end
    return copy
end

local function _makeBuildKind(env)
    return function(kind, parent, spec)
        local kindDef = HDG.WidgetTypes:Get(kind)  -- errors loudly if missing
        local widget = kindDef.build(parent, _resolveLocaleSpec(spec))
        if not widget then return nil end
        widget._hdgrKind = kind  -- engine introspection (spec section 5)
        -- Per-spec skin override (spec.skin) wins over the kind's default skin --
        -- lets a panel paint a non-Frame role (e.g. navPanel -> NavRegion
        -- panel_soft) without a dedicated kind. Falls back to kindDef.skin.
        local skinRole = spec.skin or kindDef.skin
        if skinRole then
            local state = nil
            if kindDef.initialState then state = kindDef.initialState(spec) end
            HDG.Theme:Register(widget, skinRole, state, env)
        end
        -- Central tooltip wiring: single point of attach for every kind.
        -- TE handles false (no-op), {recipe=…} (registry), and inline shapes.
        -- TE:Attach's _hdgrTooltipAttached guard prevents double-wire.
        -- Tooltips must also show on DISABLED buttons (they often explain WHY
        -- the button is disabled); OnEnter doesn't fire while disabled unless
        -- motion scripts stay on.
        if spec.tooltip and widget.SetMotionScriptsWhileDisabled then  -- exception(false-positive): mock-fidelity (only Buttons carry the method)
            widget:SetMotionScriptsWhileDisabled(true)
        end
        HDG.TooltipEngine:Attach(widget, spec.tooltip)
        return widget
    end
end

-- Build top-level panels. Skips defaultEnabled=false, already-built, or filtered.
local function _buildPanels(config, rootFrame, buildKind, panelPassesFilter)
    for panelId, panelSpec in pairs(config.panels or {}) do
        if panelSpec.defaultEnabled ~= false
           and not rootFrame.panels[panelId]
           and panelPassesFilter(panelSpec)
        then
            local panel = buildKind(panelSpec.kind or "panel", rootFrame, panelSpec)
            if panel then
                panel.id = panelId
                -- Panels are siblings, so one that covers another says so (`level`);
                -- set before its children are built, which count up from it.
                if panelSpec.level then panel:SetFrameLevel(rootFrame:GetFrameLevel() + panelSpec.level) end   -- exception(optional): level in PANEL_SPEC_FIELDS
                rootFrame.panels[panelId] = panel
            end
        end
    end
end

-- Attach a theme-tinted background texture to a chrome frame so the
-- Blizzard template's bleed (brown wood / slate) is hidden under our
-- palette. SectionBgTint Skinner reads token via Register's stateTable.
local function _attachChromeBgTint(sectionFrame, chrome)
    local bgToken = CHROME_BG_TOKEN[chrome]
    if not (bgToken and sectionFrame.CreateTexture) then return end
    local tint = sectionFrame:CreateTexture(nil, "BACKGROUND", nil, 1)
    if not tint then return end
    tint:SetAllPoints()
    HDG.Theme:Register(tint, "SectionBgTint", { token = bgToken })
    sectionFrame._hdgrBgTint = tint
    -- card: 3px semantic.accent left bar. BORDER layer so it sits above the bg fill.
    if chrome == "card" then
        local bar = sectionFrame:CreateTexture(nil, "BORDER")
        bar:SetPoint("TOPLEFT", 0, 0)
        bar:SetPoint("BOTTOMLEFT", 0, 0)
        bar:SetWidth(3)
        HDG.Theme:Register(bar, "SectionBgTint", { token = "semantic.accent" })
        sectionFrame._hdgrAccentBar = bar
    elseif chrome == "cardBorder" or chrome == "popover" then
        -- 1px border.default edge on all four sides (no accent stripe). Each edge is a
        -- texture registered with the SectionBgTint skinner so it re-tints on theme switch.
        local function _edge(p1, p2, w, h)
            local t = sectionFrame:CreateTexture(nil, "BORDER")
            t:SetPoint(p1, 0, 0); t:SetPoint(p2, 0, 0)
            if w then t:SetWidth(w) end
            if h then t:SetHeight(h) end
            HDG.Theme:Register(t, "SectionBgTint", { token = "border.default" })
            return t
        end
        sectionFrame._hdgrBorder = {
            _edge("TOPLEFT",    "TOPRIGHT",    nil, 1),  -- top
            _edge("BOTTOMLEFT", "BOTTOMRIGHT", nil, 1),  -- bottom
            _edge("TOPLEFT",    "BOTTOMLEFT",  1,  nil), -- left
            _edge("TOPRIGHT",   "BOTTOMRIGHT", 1,  nil), -- right
        }
    end
end

-- Build one section chrome frame inside its enclosing panel. Returns the
-- created frame or nil if either (a) the section doesn't opt-in to chrome,
-- or (b) the enclosing panel didn't build in this BuildAll call (view-
-- scope filter). `template == false` (vs string) means "create plain
-- Frame, no inheritance" -- used by `inset` so we can paint our own
-- sunken look without fighting Blizzard's NineSlice borders.
local function _buildOneSectionChrome(sectionId, sectionSpec, config, rootFrame, enclosingPanelOK)
    local chrome    = sectionSpec.chrome
    local hasChrome = chrome ~= nil and CHROME_TEMPLATES[chrome] ~= nil
    if not hasChrome then return end
    if rootFrame.sections[sectionId] then return end
    local panelId = _enclosingPanelOf(config)[sectionId]
    if not enclosingPanelOK(panelId) then return end
    local template     = CHROME_TEMPLATES[chrome]
    local inheritsFrom = (type(template) == "string") and template or nil
    local panelFrame   = rootFrame.panels[panelId]
    local sectionFrame = CreateFrame("Frame", nil, panelFrame, inheritsFrom)
    if not sectionFrame then return end
    sectionFrame.id = sectionId
    rootFrame.sections[sectionId] = sectionFrame
    _attachChromeBgTint(sectionFrame, chrome)
end

-- Build chrome frames for sections (chrome = "card"|"inset"|"tooltip"|...).
-- Parents to the enclosing panel; becomes widget parent for the section's children.
-- -- engine-internal
local function _buildSectionChromes(config, rootFrame, enclosingPanelOK)
    if not CreateFrame then return end
    for sectionId, sectionSpec in pairs(config.sections or {}) do
        _buildOneSectionChrome(sectionId, sectionSpec, config, rootFrame, enclosingPanelOK)
    end
end

-- Build one panel-slot chrome frame (pure backdrop, lower frame level so
-- widgets in the slot render on top). Skinner application is DEFERRED via
-- _pendingSkin -- running it pre-Apply at zero size lets CreateTexture-
-- based skinners (PanelHeader) anchor SetAllPoints into 0x0 and the bg
-- never paints until next refresh (visible header flicker).
local function _buildOneSlotChrome(panelId, slotName, slotSpec, panelFrame, rootFrame)
    local skinName = slotSpec.chrome
    local key      = panelId .. "." .. slotName
    if not (skinName and not rootFrame.slotChromes[key]) then return end
    local chrome = CreateFrame("Frame", nil, panelFrame, "BackdropTemplate")
    if not chrome then return end
    if chrome.SetFrameLevel and panelFrame.GetFrameLevel then
        chrome:SetFrameLevel(panelFrame:GetFrameLevel())
    end
    chrome._pendingSkin = skinName
    rootFrame.slotChromes[key] = chrome
end

-- Build chrome frames for panel slots (slot.chrome = skinner key). Widgets
-- still parent to the panel; chrome sits at a lower frame level.
local function _buildSlotChromes(config, rootFrame)
    rootFrame.slotChromes = rootFrame.slotChromes or {}
    if not CreateFrame then return end
    for panelId, panelSpec in pairs(config.panels or {}) do
        local panelFrame = rootFrame.panels[panelId]
        if panelFrame and panelSpec.slots then
            for slotName, slotSpec in pairs(panelSpec.slots) do
                _buildOneSlotChrome(panelId, slotName, slotSpec, panelFrame, rootFrame)
            end
        end
    end
end

-- Resolve the parent frame for a widget. Returns (parent, ok). ok=false
-- means skip this widget (view-scope filter scattered its container into
-- a different BuildAll call's rootFrame).
local function _resolveWidgetParent(widgetId, config, rootFrame, viewFilter, excludeStandalone)
    local containerId, containerKind = findEnclosingContainer(widgetId, config)
    if containerKind == "section" then
        local parent = rootFrame.sections[containerId]
        return parent, parent ~= nil
    end
    if containerId then
        local parent = rootFrame.panels[containerId]
        return parent, parent ~= nil
    end
    -- No enclosing container declared -> top-level widget. Only allowed
    -- when this is an unfiltered build.
    return rootFrame, not (viewFilter or excludeStandalone)
end

-- Build leaf widgets. Skips if parent wasn't built in this rootFrame. A widget
-- whose panel is unbuilt belongs to another pass (the main window builds tab by
-- tab), so it is skipped before its in-chain walk: walked in every pass, the
-- walks were 2 MB of the first open (2026-10-20).
local function _buildWidgets(config, rootFrame, buildKind, viewFilter, excludeStandalone)
    local panelOf = _enclosingPanelOf(config)
    for widgetId, widgetSpec in pairs(config.widgets or {}) do
        local panelId = panelOf[widgetId]
        if widgetSpec.defaultEnabled ~= false and not rootFrame.widgets[widgetId]
           and not (panelId and not rootFrame.panels[panelId]) then
            local parent, ok = _resolveWidgetParent(widgetId, config, rootFrame, viewFilter, excludeStandalone)
            if ok then
                local widget = buildKind(widgetSpec.kind, parent, widgetSpec)
                if widget then
                    widget.id = widgetId
                    rootFrame.widgets[widgetId] = widget
                    -- Born hidden: Layout:Apply shows a widget the moment it has a
                    -- placement, and its OnShow hook paints it then. Born shown, every
                    -- widget of every view answered "shown" to the first open's
                    -- wildcard Bind, which pushed all 769 of them before Layout had
                    -- hidden the 27 views not on screen: 21 MB per open (2026-09-13).
                    widget:Hide()
                end
            end
        end
    end
end

function Layout:BuildAll(rootFrame, config, env, opts)
    if not rootFrame then return end
    config = config or HDG.LayoutConfig or {}
    rootFrame.panels   = rootFrame.panels   or {}
    rootFrame.widgets  = rootFrame.widgets  or {}
    rootFrame.sections = rootFrame.sections or {}

    -- env.scheme, when a caller gives one, builds a sub-tree preview in another scheme
    -- without touching Theme.currentScheme; without it a widget is painted in the current one.
    env = env or HDG.Environment._current

    opts = opts or {}
    local viewFilter        = opts.viewFilter
    local excludeStandalone = opts.excludeStandalone == true
    local views             = (config.window and config.window.views) or {}
    local panelPassesFilter = _makePanelPassesFilter(viewFilter, excludeStandalone, views)
    local buildKind         = _makeBuildKind(env)
    local function enclosingPanelOK(panelId)
        return panelId ~= nil and rootFrame.panels[panelId] ~= nil
    end

    _buildPanels(config, rootFrame, buildKind, panelPassesFilter)
    _buildSectionChromes(config, rootFrame, enclosingPanelOK)
    _buildSlotChromes(config, rootFrame)
    _buildWidgets(config, rootFrame, buildKind, viewFilter, excludeStandalone)
end

-- ===== DescribeView (debug helper) =========================================
-- Returns a multi-line string showing the layout chain for a view:
--   view dimensions -> body padding -> per-panel slot widths -> section
--   widths -> widget widths. Uses HDG.mainFrame.placements (the live
--   resolved values) so the dump matches what's actually rendered.
--
-- Surfaced via the Debug tab's layout input + "Describe" button so a
-- contributor doing card-grid math doesn't have to walk 4 files. Width
-- formula for card grids:
--   cardgrid_inner = N * cellSize + (N-1) * cellSpacing + (chrome inset pad)
--   scrollbox_width = host - HDG.UI.SCROLLBOX_SCROLLBAR_RESERVE
--   host = centerColumn (a `fill` widget gets the slack from contentRow)
-- ===== Layout:DescribeView helpers ========================================

-- Format the placement string for a given id. "(not placed)" when the
-- Layout pipeline hasn't produced a placement (e.g. defaultEnabled=false).
local function _formatPlacement(placements, id)
    local p = placements[id]
    if not p then return "(not placed)" end
    return ("%dx%d"):format(p.width or 0, p.height or 0)
end

-- Build the bracketed "[chrome=card, pad=4, ...]" string for a spec.
-- Returns empty string when no extra fields are present.
local function _formatSpecExtras(spec)
    local extras = {}
    if spec.chrome  then extras[#extras + 1] = "chrome=" .. spec.chrome end
    if spec.padding then extras[#extras + 1] = "pad="    .. tostring(spec.padding) end
    if spec.gap     then extras[#extras + 1] = "gap="    .. tostring(spec.gap)     end
    if spec.layout  then extras[#extras + 1] = "layout=" .. spec.layout end
    if spec.kind    then extras[#extras + 1] = "kind="   .. spec.kind   end
    if #extras == 0 then return "" end
    return "  [" .. table.concat(extras, ", ") .. "]"
end

-- "Unknown view foo -- known: a, b, c" error string.
local function _describeUnknownView(viewName, config)
    local known = {}
    for name in pairs(config.window.views) do known[#known + 1] = name end
    table.sort(known)
    return ("unknown view %q -- known: %s"):format(tostring(viewName), table.concat(known, ", "))
end

-- Build the childrenOf reverse-index: { [parentId] = { {id, kind, spec, order}, ... } }
-- Both sections and widgets contribute. Lists sorted by spec.order for
-- deterministic walk output.
local function _buildChildrenOfIndex(config)
    local childrenOf = {}
    local function addChild(parentId, id, kind, spec)
        if not parentId then return end
        childrenOf[parentId] = childrenOf[parentId] or {}
        childrenOf[parentId][#childrenOf[parentId] + 1] = {
            id = id, kind = kind, spec = spec, order = spec.order
        }
    end
    for id, spec in pairs(config.sections or {}) do
        addChild(spec["in"], id, "section", spec)
    end
    for id, spec in pairs(config.widgets or {}) do
        addChild(spec["in"], id, "widget", spec)
    end
    for _, list in pairs(childrenOf) do
        table.sort(list, function(a, b) return (a.order or 0) < (b.order or 0) end)  -- fill/overlay sections omit order
    end
    return childrenOf
end

-- Recursive child walker. Appends "<indent>section foo: 100x200  (spec 100x200)
-- [chrome=card]" lines to `out` for each descendant of parentId.
local function _walkChildren(parentId, indent, childrenOf, placements, out)
    local list = childrenOf[parentId]
    if not list then return end
    for _, c in ipairs(list) do
        local spec = c.spec
        out[#out + 1] = ("%s%-7s %s: %s  (spec %sx%s)%s"):format(
            indent, c.kind, c.id,
            _formatPlacement(placements, c.id),
            tostring(spec.width or "?"), tostring(spec.height or "?"),
            _formatSpecExtras(spec))
        _walkChildren(c.id, indent .. "  ", childrenOf, placements, out)
    end
end

-- View header section: "view X: 800x600" + columns/rows track lists.
local function _describeViewHeader(out, viewName, viewSpec, vw, vh)
    out[#out + 1] = ("view %s: %dx%d"):format(viewName, vw, vh)
    if viewSpec.columns then
        out[#out + 1] = ("  columns: { %s }"):format(table.concat(viewSpec.columns, ", "))
    end
    if viewSpec.rows then
        local rowStrs = {}
        for _, r in ipairs(viewSpec.rows) do rowStrs[#rowStrs + 1] = tostring(r) end
        out[#out + 1] = ("  rows: { %s }"):format(table.concat(rowStrs, ", "))
    end
end

-- Print one panel header + its slots + recurse into its descendants.
local function _describeOnePanel(out, panelId, panelSpec, viewName, viewSpec, placements, childrenOf)
    local cellName = _resolvePanelCell(panelSpec, viewName)
    if not (cellName and viewSpec.cells and viewSpec.cells[cellName]) then return end
    out[#out + 1] = ("panel  %s [cell=%s]: %s"):format(
        panelId, cellName, _formatPlacement(placements, panelId))
    if panelSpec.slots then
        for slotName in pairs(panelSpec.slots) do
            out[#out + 1] = ("  slot %s"):format(slotName)
        end
    end
    _walkChildren(panelId, "  ", childrenOf, placements, out)
end

-- Iterate panels visible in this view + print each.
local function _describeViewPanels(out, config, viewName, viewSpec, placements, childrenOf)
    for panelId, panelSpec in pairs(config.panels or {}) do
        _describeOnePanel(out, panelId, panelSpec, viewName, viewSpec, placements, childrenOf)
    end
end

-- Footer hint: scrollbar reserve constant for card-grid math debugging.
local function _describeViewFooter(out)
    out[#out + 1] = ""
    out[#out + 1] = ("scrollbox scrollbar reserve: %d px"):format(
        HDG.UI.SCROLLBOX_SCROLLBAR_RESERVE)
end

function Layout:DescribeView(viewName)
    local config = HDG.LayoutConfig
    if not (config and config.window and config.window.views) then
        return "Layout:DescribeView: HDG.LayoutConfig missing"
    end
    local viewSpec = config.window.views[viewName]
    if not viewSpec then return _describeUnknownView(viewName, config) end

    local placements = (HDG.mainFrame and HDG.mainFrame.placements) or {}  -- exception(boundary): optional module / not yet built
    local out = {}
    local vw, vh = self:GetViewDimensions(config, viewName)
    local childrenOf = _buildChildrenOfIndex(config)

    _describeViewHeader(out, viewName, viewSpec, vw, vh)
    _describeViewPanels(out, config, viewName, viewSpec, placements, childrenOf)
    _describeViewFooter(out)

    return table.concat(out, "\n")
end
