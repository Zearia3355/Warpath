-- Warpath: Etch
-- The page etching (3.9.0, Joe approved 2026-12-16 22:52Z, stylist fill-r14):
-- the book's own sepia line work, printed on the bare paper of every page
-- and grown by rule from what the page holds, never placed by hand per page.
--
--   corners   the corner piece at all eight page corners (outer and spine
--             ends), always shown; controls in a corner sit on top of it
--   runners   tribal-tree limbs from each corner along the top, the foot and
--             the outer side (Book.ETCH), meeting at a knot; full strength in
--             the margins
--   ground    loose scrollwork over the open paper, strongest far from the
--             writing (0.5) and fading to 0.05 beside it
--   calm      every block of writing gets clear paper behind it; the runners
--             only dim there (to 45%) and keep full strength in the margins
--   raised    cards, sheets and plates sit on top: the etching runs on under
--             them and fades over 5 px just outside their edge
--   sketch    a page's printed emblem (the Record's blades) sends scrollwork
--             out from itself; a page with none gets a fleuron in its biggest
--             bare circle (r 56 or more), one arm strong, the rest fainter
--
-- The art is Art/book/etch.tga and etch-run.tga (tools/art/etch.py). Clear
-- paper is the page's own paper (book.tga, Book.Parchment) laid back over the
-- print with a soft edge (the etch-fade masks), so nothing is computed per
-- pixel in the client. What a page holds is read from the kit: every string
-- laid with Book.Put, every Book.Raised, Book.Frame and Book.Emblem that is
-- showing (Book.EtchMark). Book.EtchLay() lays it again; the book calls it
-- after each Render, and Book.Put asks for it on the next frame.
local ADDON, ns = ...
local Book = ns.Book
local ART = Book.ART

-- The etched frame (render px). Footer buttons and anything else on the page
-- keep inside the side lines (style guide 6d): L and R are the side lines'
-- x, TOP and FOOT the top and foot runners' y; the side lines run straight
-- from SIDE[1] to SIDE[2] and the corner pieces fill the rest; SPINE: the
-- spine columns' stems. The page axes (299, 793) are the frame's centres.
Book.ETCH = { L = 85, R = 1006, TOP = 90, FOOT = 680, SIDE = { 136, 640 }, SPINE = { 513, 580 },
    AXIS = { 299, 793 } }

local E = {
    file = ART .. "etch", runFile = ART .. "etch-run", hole = ART .. "etch-hole", emb = ART .. "etch-emb-", fade = ART .. "etch-fade-",
    n = 1024,
    ground = { 0, 0, 475, 622 }, groundAt = { 71, 546 }, top = 77,
    corner = { 480, 0, 96 },
    sprite = { vigL = { 0, 624 }, vigR = { 336, 624 }, ray = { 672, 624 }, w = 336, h = 400, R = 92 },
    run = { 0, 0, 950, 622, at = { 71, 77 } },
    -- where the print may lie on each page (the ground stops here)
    page = { L = { 80, 86, 540, 697 }, R = { 556, 86, 1014, 697 } },
    -- inside these the runners dim near writing; outside (the margins) they keep full strength
    inner = { L = { 96, 100, 502, 652 }, R = { 590, 100, 996, 652 } },
    -- where a page sketch may go, and the axis it leans to
    open = { L = { 96, 100, 500, 660 }, R = { 592, 100, 1000, 660 } },
    axis = { L = 299, R = 793 },
    near = { pad = 6, fade = 110, a = 0.9 },    -- the ground: 0.05 beside writing, 0.5 from 116 px off
    calm = { dx = 14, dy = 10, fade = 26 },     -- clear paper behind each block of writing
    runCalm = 0.55,                             -- the runners keep 45% there
    word = { pad = 4, fade = 10 },              -- and clear 10 px round the words themselves
    card = { fade = 5 },                        -- the etching slips under a card's edge
    block = { gx = 61, gy = 45 },               -- lines closer than this are one block of writing
    vig = { min = 56, max = 92, lean = 0.35, step = 4, keep = 8 },
}

---------------------------------------------------------------------------
-- What the page holds
---------------------------------------------------------------------------

local strings = setmetatable({}, { __mode = "k" })  -- strings laid on the canvas by Book.Put
local marks = setmetatable({}, { __mode = "k" })    -- key -> { kind, rect, probe }

-- kind: "raised" (a card, sheet or plate: covers the etching), "emblem" (a
-- printed picture a page sketch grows from); rect {x0, y0, x1, y1} on the
-- canvas; probe: a region that is visible when the thing is.
function Book.EtchMark(key, kind, rect, probe, name)
    marks[key] = { kind, rect, probe, name }
    Book.EtchDirty()
end

local put = Book.Put
function Book.Put(fs, x, y, align, rel, ox, oy)
    put(fs, x, y, align, rel, ox, oy)
    -- only strings placed on the canvas itself (a scroll child's rows are
    -- placed from their own origin, and lie inside a sheet anyway)
    if ox == nil and oy == nil then
        fs.balign = align or "l"
        strings[fs] = true
    else
        strings[fs] = nil
    end
    Book.EtchDirty()
end

-- Rules and heading ornaments printed beside the writing belong to it
-- (the date line's rules, a heading's swell): they get its clear paper too.
local rule = Book.Rule
function Book.Rule(parent, x0, x1, y, col, a, layer, rel, ox, oy)
    local t = rule(parent, x0, x1, y, col, a, layer, rel, ox, oy)
    if ox == nil and oy == nil then marks[t] = { "ink", { math.floor(x0), math.floor(y), math.floor(x1), math.floor(y) + 1 }, t } end
    return t
end
local ornament = Book.Ornament
function Book.Ornament(parent, cx, y, half)
    local o = ornament(parent, cx, y, half)
    -- the ornament comes back as its parts (Horde and Alliance flavour, Book.OrnamentSide); its swell is the mark
    local t = o and o.flourish or o
    if t then marks[t] = { "ink", { cx - half, y - 6, cx + half, y + 6 }, t } end
    return o
end

local function TextRect(fs)
    if not fs:IsVisible() then return end
    local t = fs:GetText()
    if not t or t == "" or not fs.bx then return end
    local px = fs.bpx or 14
    local w = (fs:GetStringWidth() or 0) * 1.2
    local top, foot = fs.by - 0.78 * px, fs.by + 0.24 * px
    local lines = fs.GetNumLines and fs:GetNumLines() or 1
    if lines and lines > 1 then
        local bw = (fs:GetWidth() or 0) * 1.2
        if bw > 0 then w = math.min(w, bw) end
        foot = fs.by - (Book.ASC[fs.bface] or 0.875) * px + (fs:GetStringHeight() or 0) * 1.2
    end
    if w < 1 then return end
    local x0 = fs.bx
    if fs.balign == "m" then x0 = fs.bx - w / 2 elseif fs.balign == "r" then x0 = fs.bx - w end
    return { x0, top, x0 + w, foot }
end

local function Inside(x, y, r) return x >= r[1] and x < r[3] and y >= r[2] and y < r[4] end
local function Grow(r, dx, dy) return { r[1] - dx, r[2] - (dy or dx), r[3] + dx, r[4] + (dy or dx) } end

-- Rects closer than gx across and gy down (and overlapping, or near, the
-- other way) merge into their bounding box, until none do.
local function Merge(rs, gx, gy)
    local out = {}
    for _, r in ipairs(rs) do out[#out + 1] = { r[1], r[2], r[3], r[4] } end
    local again = true
    while again do
        again = false
        for i = #out, 2, -1 do
            local a = out[i]
            for j = 1, i - 1 do
                local b = out[j]
                local dx = math.max(a[1] - b[3], b[1] - a[3], 0)
                local dy = math.max(a[2] - b[4], b[2] - a[4], 0)
                if dx < gx and dy < gy then
                    b[1], b[2], b[3], b[4] = math.min(a[1], b[1]), math.min(a[2], b[2]), math.max(a[3], b[3]), math.max(a[4], b[4])
                    table.remove(out, i)
                    again = true
                    break
                end
            end
        end
    end
    return out
end

-- The page's layout, by side: { text = lines, blocks, raised, emblems }
local function Read()
    local S = { L = { text = {}, raised = {}, emblems = {} }, R = { text = {}, raised = {}, emblems = {} } }
    local spine = Book.GEO.spine
    for _, m in pairs(marks) do
        if m[3]:IsVisible() and m[2] then
            local r = m[2]
            local side = (r[1] + r[3]) / 2 < spine and "L" or "R"
            if m[1] == "emblem" then
                local list = S[side].emblems
                list[#list + 1] = { r[1], r[2], r[3], r[4], name = m[4] }
            elseif m[1] ~= "ink" then
                local list = S[side].raised
                list[#list + 1] = r
            end
        end
    end
    local inks = {}
    for fs in pairs(strings) do inks[#inks + 1] = TextRect(fs) end
    for _, m in pairs(marks) do
        if m[1] == "ink" and m[3]:IsVisible() then inks[#inks + 1] = m[2] end
    end
    for _, r in ipairs(inks) do
        if r then
            local cx, cy = (r[1] + r[3]) / 2, (r[2] + r[4]) / 2
            local side = cx < spine and "L" or "R"
            local covered = false
            for _, k in ipairs({ "raised", "emblems" }) do
                for _, q in ipairs(S[side][k]) do
                    if Inside(cx, cy, Grow(q, 2)) then covered = true break end
                end
            end
            if not covered and Inside(cx, cy, E.page[side]) then
                local t = S[side].text
                t[#t + 1] = Grow(r, E.word.pad)
            end
        end
    end
    for _, side in ipairs({ "L", "R" }) do
        local P = S[side]
        -- an emblem in a card's well is the card's picture, not the page's
        local keep = {}
        for _, r in ipairs(P.emblems) do
            local cx, cy, inCard = (r[1] + r[3]) / 2, (r[2] + r[4]) / 2, false
            for _, q in ipairs(P.raised) do if Inside(cx, cy, q) then inCard = true break end end
            if not inCard then keep[#keep + 1] = r end
        end
        P.emblems = keep
        P.lines = Merge(P.text, 6, 1)                       -- letters and runs into lines
        P.blocks = Merge(P.lines, E.block.gx, E.block.gy)   -- lines into blocks of writing
    end
    return S
end

---------------------------------------------------------------------------
-- Drawing: a pool of textures on the book, each with its own mask
---------------------------------------------------------------------------

local Pool = {}
Pool.__index = Pool
local function NewPool(f, sub)
    return setmetatable({ f = f, sub = sub, list = {}, n = 0 }, Pool)
end
function Pool:Get()
    self.n = self.n + 1
    local t = self.list[self.n]
    if not t then
        t = self.f:CreateTexture(nil, "BACKGROUND", nil, self.sub)
        t:SetBlendMode("BLEND")
        t.betch = true   -- the book's own print and paper, not page content (the layout tests pass over it)
        self.list[self.n] = t
    end
    if t.emask and t.masked then t:RemoveMaskTexture(t.emask) t.masked = nil end
    t:SetVertexColor(1, 1, 1, 1)
    t:Show()
    return t
end
function Pool:Mask(t, file, x0, y0, x1, y1)
    if not t.emask then t.emask = self.f:CreateMaskTexture() end
    t.emask:SetTexture(file, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    Book.Box(t.emask, x0, y0, x1, y1, self.f)
    t:AddMaskTexture(t.emask)
    t.masked = true
end
function Pool:Reset() self.n = 0 end
function Pool:Done() for i = self.n + 1, #self.list do self.list[i]:Hide() end end

-- A piece of an etch sheet over [x0,x1) x [y0,y1), its texels from (u, v)
-- (flipped across or down), clipped to clip.
local function Art(pool, file, u, v, w, h, x0, y0, flipX, flipY, scale, clip)
    scale = scale or 1
    local x1, y1 = x0 + w * scale, y0 + h * scale
    local cx0, cy0, cx1, cy1 = x0, y0, x1, y1
    if clip then
        cx0, cy0, cx1, cy1 = math.max(x0, clip[1]), math.max(y0, clip[2]), math.min(x1, clip[3]), math.min(y1, clip[4])
        if cx1 - cx0 < 1 or cy1 - cy0 < 1 then return end
    end
    -- texels for the clipped rect, then flipped
    local a0, a1 = (cx0 - x0) / scale, (cx1 - x0) / scale
    local b0, b1 = (cy0 - y0) / scale, (cy1 - y0) / scale
    if flipX then a0, a1 = w - a0, w - a1 end
    if flipY then b0, b1 = h - b0, h - b1 end
    local t = pool:Get()
    t:SetTexture(file)
    t:SetTexCoord((u + a0) / E.n, (u + a1) / E.n, (v + b0) / E.n, (v + b1) / E.n)
    Book.Box(t, cx0, cy0, cx1, cy1, pool.f)
    return t
end

-- Clear paper over [x0,x1) x [y0,y1) at alpha a, fading out over `fade` px
-- outside it; clip: only within this rect; ring: leave the core undrawn (a
-- card covers it anyway).
local FADES = { { "tl", "t", "tr" }, { "l", false, "r" }, { "bl", "b", "br" } }
local function Clear(pool, r, fade, a, clip, ring)
    local x0, y0, x1, y1 = math.floor(r[1]), math.floor(r[2]), math.ceil(r[3]), math.ceil(r[4])
    local xs, ys = { x0 - fade, x0, x1, x1 + fade }, { y0 - fade, y0, y1, y1 + fade }
    for j = 1, 3 do
        for i = 1, 3 do
            local name = FADES[j][i]
            if name or not ring then
                local bx0, by0, bx1, by1 = xs[i], ys[j], xs[i + 1], ys[j + 1]
                local cx0, cy0, cx1, cy1 = bx0, by0, bx1, by1
                if clip then
                    cx0, cy0, cx1, cy1 = math.max(cx0, clip[1]), math.max(cy0, clip[2]), math.min(cx1, clip[3]), math.min(cy1, clip[4])
                end
                if cx1 - cx0 >= 1 and cy1 - cy0 >= 1 then
                    local t = pool:Get()
                    Book.Parchment(t, cx0, cy0, cx1, cy1, 0)
                    Book.Box(t, cx0, cy0, cx1, cy1, pool.f)
                    t:SetVertexColor(1, 1, 1, a)
                    if name then pool:Mask(t, E.fade .. name, bx0, by0, bx1, by1) end
                end
            end
        end
    end
end

-- The round clearing in the ground under a page sketch of radius R
local function Hole(pool, cx, cy, R)
    local h = 1.6 * R
    local x0, y0, x1, y1 = math.floor(cx - h), math.floor(cy - h), math.ceil(cx + h), math.ceil(cy + h)
    local t = pool:Get()
    Book.Parchment(t, x0, y0, x1, y1, 0)
    Book.Box(t, x0, y0, x1, y1, pool.f)
    pool:Mask(t, E.hole, x0, y0, x1, y1)
end

---------------------------------------------------------------------------
-- The page sketch: where it goes
---------------------------------------------------------------------------

local function DistToRect(x, y, r)
    local dx = math.max(r[1] - x, 0, x - r[3])
    local dy = math.max(r[2] - y, 0, y - r[4])
    return math.sqrt(dx * dx + dy * dy), dx == 0 and dy == 0
end

-- The biggest bare circle on a side: clear of cards, writing and its calm
-- paper (plus `keep`), inside the open rect, leaning to the page's axis.
local function Bare(P, side)
    local O, V = E.open[side], E.vig
    local obs = {}
    for _, r in ipairs(P.raised) do obs[#obs + 1] = Grow(r, V.keep) end
    for _, r in ipairs(P.blocks) do obs[#obs + 1] = Grow(r, E.calm.dx + V.keep, E.calm.dy + V.keep) end
    local best, bx, by, br = -1e9, nil, nil, 0
    for y = O[2], O[4], V.step do
        for x = O[1], O[3], V.step do
            local d = math.min(x - O[1], O[3] - x, y - O[2], O[4] - y)
            for _, r in ipairs(obs) do
                local q, inside = DistToRect(x, y, r)
                if inside then d = -1 break end
                if q < d then d = q end
                if d <= 0 then break end
            end
            if d > 0 then
                local s = d - V.lean * math.abs(x - E.axis[side])
                if s > best then best, bx, by, br = s, x, y, d end
            end
        end
    end
    return bx, by, br
end

---------------------------------------------------------------------------
-- The layers, on the book frame between the paper (sublevel -6) and the
-- spine columns (Book.Dress, 1); cards, text and controls are all on the
-- page frames above.
---------------------------------------------------------------------------

local Etch = {}
Etch.__index = Etch

function Book.Etch(f)
    local e = setmetatable({ f = f }, Etch)
    e.ground = NewPool(f, -5)   -- the ground scrollwork
    e.gclear = NewPool(f, -4)   -- the ground laid back: near writing, behind it, round a sketch
    e.runs = NewPool(f, -3)     -- the runners and the page sketch
    e.rclear = NewPool(f, -2)   -- the runners dimmed behind writing (inside the margins)
    e.corners = NewPool(f, -1)  -- the corner pieces
    e.wclear = NewPool(f, 0)    -- clear round the words, and a card's edge
    Book.etch = e
    -- the parts that never move
    local G, C = E.ground, E.corner
    for k, side in ipairs({ "L", "R" }) do
        Art(e.ground, E.file, G[1], G[2], G[3], G[4], E.groundAt[k], E.top, false, false, 1, E.page[side])
    end
    local Rn = E.run
    Art(e.runs, E.runFile, Rn[1], Rn[2], Rn[3], Rn[4], Rn.at[1], Rn.at[2])
    e.fixedRuns = e.runs.n
    local top, foot = 83, 693 - C[3]
    local S = Book.ETCH.SPINE
    for _, c in ipairs({
        { 77, top, false, false }, { 1015 - C[3], top, true, false }, { 77, foot, false, true }, { 1015 - C[3], foot, true, true },
        -- the spine's ends: the rosette caps each column
        { S[1] + 9 - C[3], top, true, false }, { S[2] - 9, top, false, false },
        { S[1] + 9 - C[3], foot, true, true }, { S[2] - 9, foot, false, true },
    }) do
        Art(e.corners, E.file, C[1], C[2], C[3], C[3], c[1], c[2], c[3], c[4])
    end
    return e
end

function Etch:Lay()
    local S = Read()
    for _, p in ipairs({ self.gclear, self.rclear, self.wclear }) do p:Reset() end
    self.runs.n = self.fixedRuns
    for _, side in ipairs({ "L", "R" }) do
        local P = S[side]
        -- the ground fades toward each block of writing, and is clear behind it
        for _, b in ipairs(P.blocks) do
            Clear(self.gclear, Grow(b, E.near.pad), E.near.fade, E.near.a, E.page[side])
        end
        for _, b in ipairs(P.blocks) do
            local c = Grow(b, E.calm.dx, E.calm.dy)
            Clear(self.gclear, c, E.calm.fade, 1, E.page[side])
            Clear(self.rclear, c, E.calm.fade, E.runCalm, E.inner[side])
        end
        -- the page sketch: from the page's own emblem, or in its biggest bare circle
        local em
        for _, r in ipairs(P.emblems) do
            if not em or (r[3] - r[1]) * (r[4] - r[2]) > (em[3] - em[1]) * (em[4] - em[2]) then em = r end
        end
        local Sp = E.sprite
        if em then
            local x, y = (em[1] + em[3]) / 2, (em[2] + em[4]) / 2
            local R = math.min(E.vig.max, math.max(70, math.max(em[3] - em[1], em[4] - em[2]) / 2 + 20))
            Hole(self.gclear, x, y, R)
            local k = R / Sp.R
            Art(self.runs, E.file, Sp.ray[1], Sp.ray[2], Sp.w, Sp.h, x - Sp.w / 2 * k, y - Sp.h / 2 * k, false, false, k, E.page[side])
            -- the emblem itself stays as printed: clear paper under its own ink
            if em.name then
                local t = self.wclear:Get()
                Book.Parchment(t, em[1], em[2], em[3], em[4], 0)
                Book.Box(t, em[1], em[2], em[3], em[4], self.f)
                self.wclear:Mask(t, E.emb .. em.name, em[1], em[2], em[1] + 256, em[2] + 256)
            end
        else
            local x, y, r = Bare(P, side)
            if x and r >= E.vig.min then
                local R = math.min(r, E.vig.max)
                Hole(self.gclear, x, y, R)
                local k, q = R / Sp.R, Sp[side == "L" and "vigL" or "vigR"]
                Art(self.runs, E.file, q[1], q[2], Sp.w, Sp.h, x - Sp.w / 2 * k, y - Sp.h / 2 * k, false, false, k, E.page[side])
            end
        end
        -- clear round the words themselves, and the etching slips under a card's edge
        for _, l in ipairs(P.lines) do Clear(self.wclear, l, E.word.fade, 1) end
        for _, r in ipairs(P.raised) do Clear(self.wclear, r, E.card.fade, 1) end
    end
    for _, p in ipairs({ self.gclear, self.runs, self.rclear, self.wclear }) do p:Done() end
    if self.hidden then self:SetShown(false) end
    self.dirty = nil
end

-- :SetShown(on): the whole etching (a test compares the bare paper with it)
function Etch:SetShown(on)
    self.hidden = not on
    for _, p in ipairs({ self.ground, self.gclear, self.runs, self.rclear, self.corners, self.wclear }) do
        for i = 1, p.n do p.list[i]:SetShown(on) end
    end
end

-- Lay again on the next frame (a page that changes after Render: a turn, a choice)
function Book.EtchDirty()
    local e = Book.etch
    if not e or e.dirty then return end
    e.dirty = true
    C_Timer.After(0, function() if e.dirty and e.f:IsShown() then e:Lay() end end)
end

function Book.EtchLay()
    if Book.etch then Book.etch:Lay() end
end
