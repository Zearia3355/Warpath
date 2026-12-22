local ADDON, ns = ...
local Book = ns.Book

---------------------------------------------------------------------------
-- The mouse-over (visual-language.md, section 8a). One component, so every
-- page answers the mouse the same way. Four kinds, one timing:
--   Card   goes somewhere: the card grows and lifts, gilt rim, fleurons
--   Row    a line in a list, or a chart's bar: a red wash, silent; if it's
--          clicked, a red bar at its left too
--   Mark   a seal, medal or figure: a thin red ring
--   Words  a link in ink turns red; a red link, or a name in class ink, is
--          underlined in its own ink
--
-- How it moves: one number a target, k, from 0 (rest) to 1 (lit), and every
-- part of the look is drawn from k, so nothing arrives before anything else.
-- The frame the mouse arrives it is already T.kick lit. It turns round from
-- wherever it is, never from a pose it hasn't reached. Leaving a card for a
-- name on it (OnLeave, then OnEnter, in one frame) only changes the aim.
---------------------------------------------------------------------------

local H = {
    T = { on = 0.07, off = 0.11, kick = 0.55 },   -- seconds up, seconds down, lit at once (Joe, 2026-12-21: "Snappiest 4px")
    RIM = { 176, 120, 24 },                       -- the gilt round a lit card (the contents cards' own)
    GROW = 4,                                     -- a card's growth a side, render px
    BAND = 0.10, BAR = 2,                         -- a row's wash and its bar's width
}
Book.Hover = H

local at = setmetatable({}, { __mode = "k" })     -- hot frame -> its state

local function Paint(s, k)
    s.k = k
    s.paint(k)
end

local function Aim(s, to)
    if s.to == to then return end
    s.to = to
    local M = Book.Motion
    M.jobs[s] = nil                               -- turned round where it stands, not finished first
    local from = s.k
    if to == 1 then from = math.max(from, H.T.kick) end
    local dur = to == 1 and H.T.on * (1 - from) / (1 - H.T.kick) or H.T.off * from
    M.Run(s, dur, function(p) Paint(s, p >= 1 and to or from + (to - from) * M.Out(p)) end)
end

-- Something lit by other means than its own mouse (a land's row and its
-- shape on the map light together): H.Light(key, on). paint(k) draws the look.
-- opt.on(): false where there is nothing to answer (a chosen row, an empty
-- slot). opt.sound: the book's soft tick (cards and rows that are clicked).
function H.Drive(key, paint, opt)
    at[key] = { k = 0, to = 0, paint = paint, opt = opt or {} }
    return at[key]
end
function H.Light(key, on, quiet)
    local s = at[key]
    if on and s.opt.on and not s.opt.on() then return end
    local tick = s.opt.sound
    if type(tick) == "function" then tick = tick() end
    if on and tick and not quiet and s.to == 0 then Book.Sound("hover", s) end
    Aim(s, on and 1 or 0)
end

-- hot: the frame that takes the mouse. Its scripts are set, not hooked, so a
-- name on it can run them whole by GetScript (Book.HoverName's under).
function H.Attach(hot, paint, opt)
    local s = H.Drive(hot, paint, opt)
    for ev, on in pairs({ OnEnter = true, OnLeave = false }) do
        local was = hot:GetScript(ev)
        hot:SetScript(ev, function(self, ...)
            H.Light(hot, on)
            if was then was(self, ...) end
        end)
    end
    hot:HookScript("OnHide", function() if s.to ~= 0 or s.k ~= 0 then H.Rest(hot) end end)
    return s
end

-- The page was laid out again: draw the look where things now lie, as lit as
-- it was. A target that no longer answers goes back to rest.
function H.Refresh(hot)
    local s = at[hot]
    if not s then return end
    if s.opt.on and not s.opt.on() then H.Rest(hot) else Paint(s, s.k) end
end
function H.Rest(hot)
    local s = at[hot]
    if not s then return end
    Book.Motion.jobs[s] = nil
    s.to = 0
    Paint(s, 0)
end
function H.Kind(hot) return at[hot] and at[hot].opt.kind or nil end
function H.K(hot) return at[hot] and at[hot].k or 0 end
-- Hold a target at k (renders and tests).
function H.Hold(hot, k)
    local s = at[hot]
    if not s or (k > 0 and s.opt.on and not s.opt.on()) then return false end
    Book.Motion.jobs[s] = nil
    s.to = k > 0 and 1 or 0
    Paint(s, k)
    return true
end

local function Mix(a, b, k) return { a[1] + (b[1] - a[1]) * k, a[2] + (b[2] - a[2]) * k, a[3] + (b[3] - a[3]) * k } end
H.Mix = Mix

-- c: { card = Book.Raised, print = Book.Frame or nil, rect = { x0, y0, x1, y1 } }
-- (rect read each time). opt.name: a string that turns red; opt.ink(): its ink at rest.
-- opt.grow: less for a chip (its rim thins with it). opt.also(k, g): what else is drawn on it.
function H.Card(hot, c, opt)
    opt = opt or {}
    opt.kind = "card"
    if opt.sound == nil then opt.sound = true end
    local over = opt.rim or c.card.edge[1]:GetParent()
    local rim = {}
    for i = 1, 4 do rim[i] = Book.Solid(over, "BORDER", H.RIM, 1, 7) rim[i]:Hide() end
    c.hoverRim = rim
    return H.Attach(hot, function(k)
        local r = c.rect
        if not r then return end
        local grow = opt.grow or H.GROW
        local g, w = grow * k, grow / 2
        local x0, y0, x1, y1 = r[1] - g, r[2] - g, r[3] + g, r[4] + g
        c.card:Pose(x0, y0, x1, y1, k)
        if c.print and Book.RAISED.frame then c.print:Set(x0, y0, x1, y1) end
        for i = 1, 4 do rim[i]:SetShown(k > 0) rim[i]:SetAlpha(k) end
        if k > 0 then
            local card = c.card
            card:Box(rim[1], x0, y0, x1, y0 + w) card:Box(rim[2], x0, y1 - w, x1, y1)
            card:Box(rim[3], x0, y0 + w, x0 + w, y1 - w) card:Box(rim[4], x1 - w, y0 + w, x1, y1 - w)
        end
        if opt.name then Book.Color(opt.name, Mix(opt.ink and opt.ink() or Book.INK, Book.RUBRIC, k)) end
        if opt.also then opt.also(k, g) end
    end, opt)
end

-- The wash fills the row's own frame. opt.click(): the row does something
-- (left out: always; false: never, it only has a tooltip).
-- opt.inset: px of the frame's left end hidden behind its window's edge.
-- opt.pad: px the wash runs past the words of a row printed on the bare page.
-- opt.lay(wash): lays it itself (a wheel's hour).
function H.Row(hot, opt)
    opt = opt or {}
    opt.kind = "row"
    if opt.sound == nil then opt.sound = opt.click == nil or opt.click end
    local wash = Book.Solid(hot, "BACKGROUND", Book.RUBRIC, 1, 3)
    local p = (opt.pad or 0) / 1.2
    wash:SetPoint("TOPLEFT", hot, "TOPLEFT", -p, 0)
    wash:SetPoint("BOTTOMRIGHT", hot, "BOTTOMRIGHT", p, 0)
    local bar = Book.Solid(hot, "BORDER", Book.RUBRIC, 1, 3)
    local x = (opt.inset or 0) / 1.2 - p
    bar:SetPoint("TOPLEFT", hot, "TOPLEFT", x, 0)
    bar:SetPoint("BOTTOMRIGHT", hot, "BOTTOMLEFT", x + H.BAR / 1.2, 0)
    wash:Hide() bar:Hide()
    hot.hoverWash, hot.hoverBar = wash, bar
    return H.Attach(hot, function(k)
        local click = opt.click == nil or opt.click and opt.click()
        if opt.lay and k > 0 then opt.lay(wash) end
        wash:SetShown(k > 0) wash:SetAlpha(H.BAND * k)
        bar:SetShown(k > 0 and click and true or false) bar:SetAlpha(0.8 * k)
    end, opt)
end

-- opt.at(): cx, cy, radius of what the ring goes round, in render px.
function H.Mark(hot, parent, opt)
    opt.kind = "mark"
    local ring
    return H.Attach(hot, function(k)
        if k > 0 then
            local x, y, r = opt.at()
            if not x then return end
            ring = ring or ns.ChronLedger.Ring(parent, 36, "ARTWORK", 7)
            if ring.x ~= x or ring.y ~= y or ring.r ~= r then
                ring.x, ring.y, ring.r = x, y, r
                ring:Set(x, y, r, Book.RUBRIC, 1, 1.6)
            end
            for _, t in ipairs(ring.tex) do t:SetAlpha(0.85 * k) end
            ring:SetShown(true)
        elseif ring then
            ring:SetShown(false)
        end
    end, opt)
end

-- fs: a link's string (red at k 1). A name: opt.name, underlined in its own ink.
function H.Words(hot, fs, opt)
    opt = opt or {}
    opt.kind = "words"
    local line
    return H.Attach(hot, function(k)
        if opt.name then
            if not line then
                line = Book.Solid(hot, "ARTWORK", Book.INK, 1)
                line:SetPoint("BOTTOMLEFT", hot, "BOTTOMLEFT", 0, 0)
                line:SetPoint("BOTTOMRIGHT", hot, "BOTTOMRIGHT", 0, 0)
                line:SetHeight(1 / 1.2)
            end
            line:SetShown(k > 0)
            if k > 0 then
                local c = opt.name() or Book.INK
                line:SetColorTexture(c[1] / 255, c[2] / 255, c[3] / 255, 1)
                line:SetAlpha(0.8 * k)
            end
        else
            Book.Color(fs, Mix(opt.ink and opt.ink() or Book.INK, Book.RUBRIC, k))
        end
    end, opt)
end
