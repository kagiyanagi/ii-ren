-- Floating mode, Hyprland's half: FloatingMode.qml loads it into the compositor's Lua with
-- dofile and calls install(), again after every config reload (a reload starts a fresh state).
-- It is KWin's and Mutter's floating behaviour, read from their sources:
--   focus      click to focus; the active window is raised; close focuses the next one down
--   placement  centred, cascaded by a 48th of the area off a window it would cover, kept
--              inside the work area; over 80% of the area it opens maximized (Mutter)
--   maximize   a lone tile's box inside gaps_out (TASTE.md 9); restore caps at 80% (Mutter)
--   minimize   parked on a hidden special workspace; an activation brings it back as it was

local M = {}

M.MAX_AREA = 0.8 -- Mutter src/core/window-private.h, MAX_UNMAXIMIZED_WINDOW_AREA
M.INITIAL_SCALE = 0.75 -- AOSP DesktopModeUtils.kt, DESKTOP_MODE_INITIAL_BOUNDS_SCALE
M.CASCADE = 48 -- KWin Workspace::cascadeOffset: a 48th of the area
M.TAG, M.BAR_TAG, M.MINIMIZED = "iifloat", "iibar", "special:minimized"
M.DRAG_KEYS = { "SUPER + mouse:272", "SUPER + mouse:274" } -- hyprland/keybinds.lua's move binds
M.cfg = M.cfg or { bar_classes = {}, side = "top", size = 40, event = "iiFloatingMode", tick = 16 }

-- address -> a window's one record, changed only through M.set: mode, normal (its box when
-- last normal), prev (what a minimize or fullscreen returns to), ws (before a minimize),
-- placed (the maximized box it was given), asked (an activation of it is on its way).
ii_fm_win = ii_fm_win or {}
-- class -> { w, h, max }: the size an app's last window closed at. Wayland gives an app no
-- say in where it opens, and many do not remember their own size.
M.SIZES_FILE = (os.getenv("XDG_STATE_HOME") or ((os.getenv("HOME") or "") .. "/.local/state")) .. "/ii-ren/floating-sizes"

local function n(v) return math.floor(v + 0.5) end
local function near(a, b, d) return math.abs(a - b) <= (d or 2) end
local function clamp(v, lo, hi)
    if hi < lo then return lo end
    return math.max(lo, math.min(hi, v))
end
local function contains(a, b) return a.x0 <= b.x0 and a.y0 <= b.y0 and a.x1 >= b.x1 and a.y1 >= b.y1 end
local function intersects(a, b) return a.x0 < b.x1 and b.x0 < a.x1 and a.y0 < b.y1 and b.y0 < a.y1 end
local function same(a, b)
    return a ~= nil and b ~= nil and near(a.x, b.x) and near(a.y, b.y) and near(a.w, b.w) and near(a.h, b.h)
end

-- Boxes are a window's content, { x, y, w, h }, as Hyprland reports it. `e` says how far its
-- border and controls reach outside it: { b = border, top, right }.

-- The monitor less what panels reserve. No gaps: a maximized window meets the panels.
function M.work_area(m)
    local r, mw, mh = m.reserved, m.width / m.scale, m.height / m.scale
    if m.transform % 2 == 1 then mw, mh = mh, mw end
    return { x0 = m.x + r.left, y0 = m.y + r.top, x1 = m.x + mw - r.right, y1 = m.y + mh - r.bottom }
end

-- Where a normal window's content may go: its border and controls stay inside the area.
function M.room(area, e)
    return { x0 = area.x0 + e.b, y0 = area.y0 + e.top + e.b, x1 = area.x1 - e.right - e.b, y1 = area.y1 - e.b }
end

-- Maximized: where a lone tile sits, inside gaps_out `g`, less the controls.
function M.max_box(area, e, g)
    return M.content({ x0 = area.x0 + g.left, y0 = area.y0 + g.top, x1 = area.x1 - g.right, y1 = area.y1 - g.bottom }, e)
end

-- The content of a window whose whole frame fills `f`.
function M.content(f, e)
    return { x = f.x0 + e.b, y = f.y0 + e.b + e.top, w = f.x1 - f.x0 - 2 * e.b - e.right, h = f.y1 - f.y0 - 2 * e.b - e.top }
end

function M.frame(box, e)
    return { x0 = box.x - e.b, y0 = box.y - e.b - e.top, x1 = box.x + box.w + e.b + e.right, y1 = box.y + box.h + e.b }
end

-- KWin's keepInArea: shrunk to the room if bigger than it, then slid inside.
function M.keep_in(box, room)
    local w, h = math.min(box.w, room.x1 - room.x0), math.min(box.h, room.y1 - room.y0)
    return { x = clamp(box.x, room.x0, room.x1 - w), y = clamp(box.y, room.y0, room.y1 - h), w = w, h = h }
end

-- Where restore puts a window. One that was never anything but maximized gets AOSP's default
-- bounds, 75% of the room, centred.
function M.restore_box(saved, room)
    local rw, rh = room.x1 - room.x0, room.y1 - room.y0
    local w, h, cx, cy
    if saved then
        w, h, cx, cy = saved.w, saved.h, saved.x + saved.w / 2, saved.y + saved.h / 2
        if w * h > rw * rh * M.MAX_AREA then
            local s = math.sqrt(M.MAX_AREA)
            if w > h then
                w, h = rw * s, rw * s * h / w
            else
                w, h = rh * s * w / h, rh * s
            end
        end
    else
        w, h = rw * M.INITIAL_SCALE, rh * M.INITIAL_SCALE
        cx, cy = (room.x0 + room.x1) / 2, (room.y0 + room.y1) / 2
    end
    return M.keep_in({ x = n(cx - w / 2), y = n(cy - h / 2), w = n(w), h = n(h) }, room)
end

-- KWin's cascadeIfCovering, on frames; `others` runs from the top of the stack down. A window
-- already hidden under the ones above it does not count as covered.
function M.cascade(f, others, area)
    local dx, dy = (area.x1 - area.x0) / M.CASCADE, (area.y1 - area.y0) / M.CASCADE
    local p = f
    for _ = 1, #others + 1 do
        local moved, covered = false, nil
        for _, o in ipairs(others) do
            if intersects(o, p) then
                if contains(p, o) and not (covered and contains(covered, o)) then
                    -- On whole pixels, where the windows it placed before sit.
                    local w, h = p.x1 - p.x0, p.y1 - p.y0
                    p = { x0 = n(o.x0 + dx), y0 = n(o.y0 + dy), x1 = n(o.x0 + dx) + w, y1 = n(o.y0 + dy) + h }
                    if p.x1 > area.x1 or p.y1 > area.y1 then return f end
                    moved = true
                    break
                end
                covered = covered and { x0 = math.min(covered.x0, o.x0), y0 = math.min(covered.y0, o.y0),
                    x1 = math.max(covered.x1, o.x1), y1 = math.max(covered.y1, o.y1) } or o
                if contains(covered, area) then break end
            end
        end
        if not moved then return p end
    end
    return p
end

-- A window of `size` whose frame keeps the point `c` at the fraction of it that `c` had of
-- the frame `from` (KWin setInteractiveMoveOffset).
function M.grab_box(from, size, e, c)
    local fx, fy = (c.x - from.x0) / (from.x1 - from.x0), (c.y - from.y0) / (from.y1 - from.y0)
    local fw, fh = size.w + 2 * e.b + e.right, size.h + 2 * e.b + e.top
    return { x = n(c.x - fx * fw + e.b), y = n(c.y - fy * fh + e.b + e.top), w = size.w, h = size.h }
end

-- Everything below talks to Hyprland.

local function tagged(w, tag)
    local t = w.tags
    if type(t) == "string" then t = { t } end
    for _, x in ipairs(t or {}) do
        if x == tag or x == tag .. "*" then return true end
    end
    return false
end

local function box_of(w) return { x = w.at.x, y = w.at.y, w = w.size.x, h = w.size.y } end
local function on_min(w) return w.workspace ~= nil and w.workspace.name == M.MINIMIZED end

-- A workspace the way the move dispatcher takes it back.
local function ws_ref(ws)
    if ws.id > 0 then return ws.id end
    return ws.name:find("^special:") and ws.name or ("name:" .. ws.name)
end

-- What a window's frame adds to its content. `bar` overrides the tag, which a window has
-- not got yet as it opens.
function M.edges(w, bar)
    local e = { b = hl.get_config("general.border_size"), top = 0, right = 0 }
    if bar == nil then bar = tagged(w, M.BAR_TAG) end
    if bar then
        if M.cfg.side == "top" then e.top = M.cfg.size else e.right = M.cfg.size end
    end
    return e
end

function M.place(w, box)
    hl.dispatch(hl.dsp.window.resize({ x = n(box.w), y = n(box.h), window = w }))
    hl.dispatch(hl.dsp.window.move({ x = n(box.x), y = n(box.y), window = w }))
end

local function frame_of(w)
    return M.frame(box_of(w), M.edges(w))
end

local function visible(w)
    return w.mapped and not w.hidden and w.workspace ~= nil and w.workspace.visible and w.monitor ~= nil
end

-- A dock click must not throw the pointer to the middle of the window.
local function focus(w)
    local warps = hl.get_config("cursor.no_warps")
    hl.config({ cursor = { no_warps = true } })
    hl.dispatch(hl.dsp.focus({ window = w }))
    hl.config({ cursor = { no_warps = warps } })
end

-- A window's record, made from what Hyprland shows for one this Lua state has not seen
-- (opened before a reload). A maximized one restores to the size its app last closed at.
function M.get(w)
    local s = ii_fm_win[w.address]
    if s then return s end
    s = { mode = "normal", prev = "normal" }
    ii_fm_win[w.address] = s
    if on_min(w) then
        s.mode, s.prev = "minimized", w.fullscreen_client == 1 and "maximized" or "normal"
    elseif w.fullscreen == 2 then
        s.mode = "fullscreen"
    elseif w.fullscreen == 1 or w.fullscreen_client == 1 then
        s.mode = "maximized"
    end
    if s.mode == "normal" then
        s.normal = box_of(w)
    elseif w.monitor then
        local k, room = M.sizes()[w.class], M.room(M.work_area(w.monitor), M.edges(w))
        if k then s.normal = { x = n((room.x0 + room.x1 - k.w) / 2), y = n((room.y0 + room.y1 - k.h) / 2), w = k.w, h = k.h } end
    end
    return s
end

-- Makes Hyprland match the record, leaving alone what already does, so it can run again at
-- any time. Hyprland's own maximize allows one per workspace, so the mode keeps the client
-- told "maximized" and places the box itself. `box`: where a normal window goes instead.
function M.apply(w, box)
    local s = M.get(w)
    if s.mode == "fullscreen" then return end -- Hyprland's own
    local bars = hl.plugin and hl.plugin.hyprbars
    if s.mode == "minimized" then
        if not on_min(w) then
            local function hide() hl.dispatch(hl.dsp.window.move({ workspace = M.MINIMIZED, follow = false, window = w })) end
            -- It leaves as a closing window does and comes back as an opening one
            -- (scripts/hyprland/hyprbars.patch, hide and show): Hyprland only fades it.
            if bars and bars.hide then bars.hide(w.address, hide) else hide() end
        end
        -- The next window down takes the focus, as in KWin. Left on the hidden window, an
        -- activation of it would be skipped (CWindow::activate: it has the focus already).
        local f = hl.get_active_window()
        if not f or f.address ~= w.address then return end
        local ws = hl.get_windows({ mapped = true })
        for i = #ws, 1, -1 do
            local o = ws[i]
            if o.address ~= w.address and visible(o) and ws_ref(o.workspace) == s.ws then return focus(o) end
        end
        return
    end
    local back = on_min(w)
    if back then
        -- Back to its own workspace, and the hidden one closed wherever an activation opened it.
        local m = w.monitor
        hl.dispatch(hl.dsp.window.move({ workspace = s.ws or (m and m.active_workspace or hl.get_active_workspace()).id, follow = false, window = w }))
        for _, o in ipairs(hl.get_monitors()) do
            local sp = o.active_special_workspace
            if sp and sp.name == M.MINIMIZED then o:set_special_workspace({}) end
        end
    end
    if not w.monitor then return end
    if s.mode == "maximized" then
        if w.fullscreen ~= 0 or w.fullscreen_client ~= 1 then
            hl.dispatch(hl.dsp.window.fullscreen_state({ internal = 0, client = 1, window = w }))
            -- An unsynced window's own fullscreen request (F11, a video) never reaches Hyprland.
            hl.dispatch(hl.dsp.window.set_prop({ prop = "sync_fullscreen", value = "1", window = w }))
        end
        box = M.max_box(M.work_area(w.monitor), M.edges(w), hl.get_config("general.gaps_out"))
        s.placed = box
    else
        if w.fullscreen ~= 0 or w.fullscreen_client ~= 0 then
            hl.dispatch(hl.dsp.window.fullscreen_state({ internal = 0, client = 0, window = w }))
        end
        box = box or s.normal or box_of(w)
        s.normal = box
    end
    local cur = box_of(w)
    if cur.x ~= n(box.x) or cur.y ~= n(box.y) or cur.w ~= n(box.w) or cur.h ~= n(box.h) then M.place(w, box) end
    if back and bars and bars.show then bars.show(w.address) end
end

-- Every change of a window's state, whoever asked for it. `box`: where it goes when it comes
-- out normal, instead of its restore box (a drag's grab, a resize's new size).
function M.set(w, mode, box)
    local s = M.get(w)
    local from = s.mode
    if (mode == "minimized" or mode == "fullscreen") and from ~= "minimized" and from ~= "fullscreen" then s.prev = from end
    if mode == "minimized" and w.workspace and not on_min(w) then s.ws = ws_ref(w.workspace) end
    if mode == "normal" and from == "maximized" and not box and w.monitor then
        box = M.restore_box(s.normal, M.room(M.work_area(w.monitor), M.edges(w)))
    end
    s.mode = mode
    M.apply(w, box)
end

-- Runs fn on the window a millisecond from now, once Hyprland is done with what it was in the
-- middle of (a request, a focus, leaving fullscreen).
function M.later(address, fn)
    hl.timer(function()
        for _, w in ipairs(hl.get_windows({ mapped = true })) do
            if w.address == address then return fn(w) end
        end
    end, { timeout = 1, type = "oneshot" })
end

-- An app's own minimize button (xdg set_minimized), which Hyprland only reports: Chromium and
-- Electron then stop drawing, waiting to be hidden.
function M.minimize(address)
    M.later(address, function(w)
        if M.get(w).mode ~= "minimized" then M.set(w, "minimized") end
    end)
end

-- The dock, Alt+Tab or an app picked this window: a minimized one comes back as it was. Asked
-- rather than left to an activation, which opens the hidden workspace over the screen first.
function M.activate(address)
    for _, w in ipairs(hl.get_windows({ mapped = true })) do
        if w.address == address then
            if M.get(w).mode == "minimized" then M.set(w, M.get(w).prev) end
            hl.dispatch(hl.dsp.window.alter_zorder({ mode = "top", window = w }))
            return focus(w)
        end
    end
end

-- Before a drag reads the window's geometry (the Super+drag bind, hyprbars' title drag): a
-- maximized window comes out at its restored size under the pointer, as KWin's do. `address`
-- is the dragged window, or nil for whichever is under the pointer.
function M.before_drag(address)
    local c = hl.get_cursor_pos()
    if not c then return end
    local ws, target = hl.get_windows({ mapped = true }), nil
    for i = #ws, 1, -1 do
        local w = ws[i]
        if visible(w) then
            if address then
                if w.address == address then target = w break end
            else
                local f = frame_of(w)
                if c.x >= f.x0 and c.x < f.x1 and c.y >= f.y0 and c.y < f.y1 then target = w break end
            end
        end
    end
    if not target or not target.floating or M.get(target).mode ~= "maximized" then return end
    local e = M.edges(target)
    local size = M.restore_box(M.get(target).normal, M.room(M.work_area(target.monitor), e))
    M.set(target, "normal", M.grab_box(frame_of(target), size, e, c))
end

function M.sizes()
    if ii_fm_sizes then return ii_fm_sizes end
    ii_fm_sizes = {}
    local f = io.open(M.SIZES_FILE, "r")
    if f then
        for line in f:lines() do
            local c, w, h, max = line:match("^(%S+) (%d+) (%d+) ([01])$")
            if c then ii_fm_sizes[c] = { w = tonumber(w), h = tonumber(h), max = max == "1" } end
        end
        f:close()
    end
    return ii_fm_sizes
end

local function save_sizes()
    local f = io.open(M.SIZES_FILE, "w")
    if not f then
        os.execute("mkdir -p '" .. M.SIZES_FILE:match("^(.*)/") .. "'")
        f = io.open(M.SIZES_FILE, "w")
    end
    if not f then return end
    for c, v in pairs(M.sizes()) do f:write(string.format("%s %d %d %d\n", c, v.w, v.h, v.max and 1 or 0)) end
    f:close()
end

-- The only window of its class: an app's main window. A dialog has its parent open, so it
-- neither takes the app's size nor writes over it.
local function alone(w)
    for _, o in ipairs(hl.get_windows({ mapped = true })) do
        if o.address ~= w.address and o.class == w.class then return false end
    end
    return true
end

-- As an app's last window closes: the size restore would give it, and whether it was maximized.
function M.remember(w)
    local s = ii_fm_win[w.address]
    if not s or not w.floating or not w.class or not w.class:match("^[%w_.%-]+$") or not alone(w) then return end
    local max = s.mode == "maximized" or ((s.mode == "minimized" or s.mode == "fullscreen") and s.prev == "maximized")
    local b = s.normal or M.sizes()[w.class]
    if not b then return end
    M.sizes()[w.class] = { w = n(b.w), h = n(b.h), max = max }
    save_sizes()
end

-- A new window: auto-maximized, or kept inside the work area and, where Hyprland only centred
-- it, re-centred below the controls and cascaded. One a rule or its parent placed stays put.
-- An app's main window opening centred comes back at the size it closed at.
function M.place_new(w, bar)
    if not w.floating or w.fullscreen ~= 0 or not w.monitor or w.pinned then return end
    local s = ii_fm_win[w.address]
    if s and s.mode ~= "normal" then return end -- it asked to open maximized
    local area, e = M.work_area(w.monitor), M.edges(w, bar)
    local room, box = M.room(area, e), box_of(w)
    local opened = box
    local slack = 2 + (e.top + e.right) / 2
    local centred = near(box.x + box.w / 2, (area.x0 + area.x1) / 2, slack) and near(box.y + box.h / 2, (area.y0 + area.y1) / 2, slack)
    local known = centred and alone(w) and M.sizes()[w.class]
    if known then
        box = { x = n(box.x + (box.w - known.w) / 2), y = n(box.y + (box.h - known.h) / 2), w = known.w, h = known.h }
    end
    s = { mode = "normal", prev = "normal", normal = box }
    ii_fm_win[w.address] = s
    if (known and known.max) or box.w * box.h > (room.x1 - room.x0) * (room.y1 - room.y0) * M.MAX_AREA then
        return M.set(w, "maximized")
    end
    local fit = M.keep_in(box, room)
    if centred then
        fit.x, fit.y = n(room.x0 + (room.x1 - room.x0 - fit.w) / 2), n(room.y0 + (room.y1 - room.y0 - fit.h) / 2)
        -- A pixel off Hyprland's own centring stays on it, so windows opened the same way sit
        -- exactly on each other, which is what the cascade looks for.
        if same(fit, box) then fit = { x = box.x, y = box.y, w = box.w, h = box.h } end
        local others, ws = {}, hl.get_windows({ mapped = true })
        for i = #ws, 1, -1 do
            local o = ws[i]
            -- Its own workspace's windows, shown or not: it may open on one out of sight.
            if o.address ~= w.address and o.mapped and not o.hidden and o.workspace and w.workspace and o.workspace.id == w.workspace.id then
                others[#others + 1] = frame_of(o)
            end
        end
        local f = M.cascade(M.frame(fit, e), others, area)
        fit.x, fit.y = n(f.x0 + e.b), n(f.y0 + e.b + e.top)
    end
    if not same(fit, opened) then M.place(w, fit) end
    s.normal = fit
end

-- Once a tick, per floating window: whatever changed it without going through M.set (a
-- keybind, a drag, the app's own button, a work area that grew), which the record follows.
function M.reconcile(w)
    local s = M.get(w)
    local min = on_min(w)
    if s.mode == "minimized" or min then
        if s.mode ~= "minimized" then return M.set(w, "minimized") end
        if not min then return M.set(w, s.prev) end -- moved out by something else
        return
    end
    s.ws = ws_ref(w.workspace)
    if w.fullscreen == 2 then
        if s.mode ~= "fullscreen" then M.set(w, "fullscreen") end
        return
    end
    if s.mode == "fullscreen" then return M.set(w, s.prev) end
    if s.mode == "normal" then
        -- Hyprland's own maximize, or someone else's fullscreen_state.
        if w.fullscreen ~= 0 or w.fullscreen_client ~= 0 then return M.set(w, "maximized") end
        s.normal = box_of(w)
        return
    end
    -- Maximized. The app's own button, through Hyprland: the client mode alone, no event.
    if w.fullscreen == 0 and w.fullscreen_client == 0 then return M.set(w, "normal") end
    local e = M.edges(w)
    local want, cur, last = M.max_box(M.work_area(w.monitor), e, hl.get_config("general.gaps_out")), box_of(w), s.placed
    if same(cur, want) then
        s.placed = want
    elseif last and not same(cur, last) then
        -- Moved or resized by something else, which takes it out of maximize (KWin): a move
        -- brings it out at its restored size under the pointer, or under its top edge's middle.
        if near(cur.w, last.w) and near(cur.h, last.h) then
            local c, f = hl.get_cursor_pos(), frame_of(w)
            if not c or c.x < f.x0 or c.x >= f.x1 or c.y < f.y0 or c.y >= f.y1 then c = { x = (f.x0 + f.x1) / 2, y = f.y0 } end
            local size = M.restore_box(s.normal, M.room(M.work_area(w.monitor), e))
            M.set(w, "normal", M.grab_box(f, size, e, c))
        else
            M.set(w, "normal", cur)
        end
    else
        M.apply(w) -- its work area changed
    end
end

function M.forget(a)
    ii_fm_win[a] = nil
end

-- The plain Super+drag, as keybinds.lua binds it: Hyprland's move, and the tiling assistant's
-- report of it (unbind takes both).
local function bind_drag(key, fn)
    hl.bind(key, fn, { mouse = true, description = "Window: Move" })
    hl.bind(key, hl.dsp.global("quickshell:tilingDragMove"))
end

function M.install(cfg)
    M.cfg = cfg
    if ii_fm then ii_fm.stop() end
    local fm = { subs = {} }
    ii_fm = fm
    ii_fm_bar_classes = {}
    for _, c in ipairs(cfg.bar_classes or {}) do ii_fm_bar_classes[c] = true end

    -- One of each, kept across toggles.
    if not ii_fm_rule then ii_fm_rule = hl.window_rule({ name = "ii-floating-mode", match = { class = ".*" }, float = true }) end
    ii_fm_rule:set_enabled(true)

    local function on(event, fn) fm.subs[#fm.subs + 1] = hl.on(event, fn) end

    -- What opens now floats because of the mode, so turning it off tiles it again.
    on("window.open", function(w)
        hl.dispatch(hl.dsp.window.tag({ tag = "+" .. M.TAG, window = w }))
        local bar = ii_fm_bar_classes[w.class] == true
        if bar then hl.dispatch(hl.dsp.window.tag({ tag = "+" .. M.BAR_TAG, window = w })) end
        M.place_new(w, bar)
    end)
    on("window.close", function(w)
        if not w then return end
        M.remember(w)
        M.forget(w.address)
    end)
    -- An app's own minimize (xdg or foreign-toplevel set_minimized): Hyprland only reports it.
    on("window.minimize", function(w, minimized)
        if not w then return end
        if minimized == false then
            if M.get(w).mode == "minimized" then M.later(w.address, function(v) M.activate(v.address) end) end
            return
        end
        M.minimize(w.address)
    end)

    -- Anything that asks for a window (the dock's foreign-toplevel activate, an xdg
    -- activation) marks it urgent first, then focuses it (CWindow::activate).
    on("window.urgent", function(w)
        if w and on_min(w) then M.get(w).asked = true end
    end)

    -- KWin's stacking: the active window is on top, whatever activated it. Focusing a
    -- minimized window opens the hidden workspace first; asked for, the window comes back
    -- once Hyprland is done, and not asked for (a panel closing), the workspace goes again.
    on("window.active", function(w)
        if not w then return end
        if on_min(w) then
            local asked = M.get(w).asked
            M.get(w).asked = nil
            return M.later(w.address, function(v)
                if asked then return M.activate(v.address) end
                for _, o in ipairs(hl.get_monitors()) do
                    local sp = o.active_special_workspace
                    if sp and sp.name == M.MINIMIZED then o:set_special_workspace({}) end
                end
            end)
        end
        if not w.floating then return end
        hl.dispatch(hl.dsp.window.alter_zorder({ mode = "top", window = w }))
        for _, p in ipairs(hl.get_windows({ mapped = true })) do
            if p.pinned and p.address ~= w.address then hl.dispatch(hl.dsp.window.alter_zorder({ mode = "top", window = p })) end
        end
    end)

    on("window.fullscreen", function(w)
        if not w or not w.floating or w.pinned then return end
        local s = ii_fm_win[w.address]
        local mode = s and s.mode or "normal"
        if mode == "minimized" then return end
        if w.fullscreen == 1 then
            -- Hyprland maximized it (Super+D, the bar's button, an app's own): a toggle.
            M.set(w, mode == "maximized" and "normal" or "maximized")
        elseif w.fullscreen == 2 then
            if mode ~= "fullscreen" then M.set(w, "fullscreen") end
        elseif mode == "fullscreen" then
            -- Back to what it was, once Hyprland is done leaving fullscreen.
            M.later(w.address, function(v)
                if v.fullscreen == 0 and M.get(v).mode == "fullscreen" then M.set(v, M.get(v).prev) end
            end)
        end
    end)

    -- KWin's focus defaults (kwin.kcfg): click to focus, focus to the window below on close
    -- (stacking, not the pointer), activation allowed, 10px snap zones. The user's own values
    -- come back when the mode goes.
    if not ii_fm_saved then
        ii_fm_saved = {
            input = { follow_mouse = hl.get_config("input.follow_mouse"), focus_on_close = hl.get_config("input.focus_on_close"),
                float_switch_override_focus = hl.get_config("input.float_switch_override_focus") },
            misc = { focus_on_activate = hl.get_config("misc.focus_on_activate") },
            general = { snap = { enabled = hl.get_config("general.snap.enabled"), window_gap = hl.get_config("general.snap.window_gap"),
                monitor_gap = hl.get_config("general.snap.monitor_gap") } },
        }
    end
    hl.config({ input = { follow_mouse = 2, focus_on_close = 2, float_switch_override_focus = 0 }, misc = { focus_on_activate = true },
        general = { snap = { enabled = true, window_gap = 10, monitor_gap = 10 } } })

    -- Super+drag brings a maximized window out under the pointer before Hyprland's drag reads
    -- its box; the plain drag comes back when the mode goes.
    for _, key in ipairs(M.DRAG_KEYS) do
        hl.unbind(key)
        bind_drag(key, function()
            M.before_drag()
            hl.dispatch(hl.dsp.window.drag())
        end)
    end

    -- Hyprland emits nothing when a window moves, so a timer walks the windows every frame and
    -- reports to the shell only when something changed: an idle desktop costs no IPC.
    -- "B border rounding power;M monitor x0 y0 x1 y1;W address x y w h z fs floating max monitor pid class"
    local last = ""
    ii_fm_tick = function()
        local out = { string.format("B %d %d %s", hl.get_config("general.border_size"), hl.get_config("decoration.rounding"),
            hl.get_config("decoration.rounding_power")) }
        for _, m in ipairs(hl.get_monitors()) do
            local a = M.work_area(m)
            out[#out + 1] = string.format("M %s %d %d %d %d", m.name, n(a.x0), n(a.y0), n(a.x1), n(a.y1))
        end
        for _, w in ipairs(hl.get_windows({ mapped = true })) do
            if w.floating and not w.pinned and w.monitor and w.workspace then M.reconcile(w) end
            if visible(w) then
                local s = ii_fm_win[w.address]
                out[#out + 1] = string.format("W %s %d %d %d %d %d %d %d %d %s %d %s", w.address, n(w.at.x), n(w.at.y), n(w.size.x),
                    n(w.size.y), w.focus_history_id, w.fullscreen, w.floating and 1 or 0, s and s.mode == "maximized" and 1 or 0,
                    w.monitor.name, w.pid, (w.class:gsub("[;%s]", "")))
            end
        end
        local s = table.concat(out, ";")
        if s ~= last then
            last = s
            hl.dispatch(hl.dsp.event(M.cfg.event .. ">>" .. s))
        end
    end
    -- Hyprland frees a repeating timer only with its Lua state, so the mode makes one per
    -- state and every later toggle re-arms it.
    if ii_fm_timer then
        ii_fm_timer:set_timeout(M.cfg.tick) -- arms it again too
    else
        ii_fm_timer = hl.timer(function() ii_fm_tick() end, { timeout = M.cfg.tick, type = "repeat" })
    end

    function fm.stop()
        for _, key in ipairs(M.DRAG_KEYS) do
            hl.unbind(key)
            bind_drag(key, hl.dsp.window.drag())
        end
        ii_fm_timer:set_enabled(false)
        ii_fm_rule:set_enabled(false)
        for _, s in ipairs(fm.subs) do s:remove() end
        ii_fm = nil
    end
end

-- Floats every tiled window where it already is, read for all of them first: floating one
-- re-tiles the rest. One whose tile is most of the screen is maximized instead (Mutter).
-- `railed`: the windows that get controls, which give up that much of their tile to them.
function M.float_all(railed)
    local todo = {}
    for _, w in ipairs(hl.get_windows({ floating = false })) do
        if w.mapped and w.fullscreen == 0 and w.monitor then todo[#todo + 1] = { w = w, box = box_of(w) } end
    end
    for _, t in ipairs(todo) do
        local w, box = t.w, t.box
        hl.dispatch(hl.dsp.window.float({ action = "set", window = w }))
        hl.dispatch(hl.dsp.window.tag({ tag = "+" .. M.TAG, window = w }))
        local e = M.edges(w, railed[w.address] == true)
        local room = M.room(M.work_area(w.monitor), e)
        ii_fm_win[w.address] = { mode = "normal", prev = "normal" }
        if box.w * box.h > (room.x1 - room.x0) * (room.y1 - room.y0) * M.MAX_AREA then
            M.set(w, "maximized")
        else
            M.set(w, "normal", { x = box.x, y = box.y + e.top, w = box.w - e.right, h = box.h - e.top })
        end
    end
end

-- Undoes the mode: minimized windows come back, maximized ones are told they are not, and
-- everything the mode floated is tiled again.
function M.disable()
    if ii_fm then ii_fm.stop() end
    if ii_fm_saved then
        hl.config(ii_fm_saved)
        ii_fm_saved = nil
    end
    for _, w in ipairs(hl.get_windows()) do
        local s = ii_fm_win[w.address]
        if s and s.mode == "minimized" then
            s.mode = s.prev
            M.apply(w)
        elseif not s and on_min(w) then
            hl.dispatch(hl.dsp.window.move({ workspace = hl.get_active_workspace().id, follow = false, window = w }))
        end
        if s and s.mode == "maximized" then
            if tagged(w, M.TAG) then
                hl.dispatch(hl.dsp.window.fullscreen_state({ internal = 0, client = 0, window = w }))
            else
                M.set(w, "normal")
            end
        end
    end
    ii_fm_win = {}
    for _, w in ipairs(hl.get_windows({ tag = M.TAG })) do
        hl.dispatch(hl.dsp.window.tag({ tag = "-" .. M.TAG, window = w }))
        hl.dispatch(hl.dsp.window.float({ action = "unset", window = w }))
    end
    for _, w in ipairs(hl.get_windows({ tag = M.BAR_TAG })) do hl.dispatch(hl.dsp.window.tag({ tag = "-" .. M.BAR_TAG, window = w })) end
end

return M
