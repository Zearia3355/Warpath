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
--   charts    a chart drawn on the paper (bars, lollipop stems and dots,
--             strips, wheels) is content, as writing is (style guide 6l):
--             the ground calms behind it, and the fleuron keeps 12 px clear
--             of it and never covers more than a third of the page's open
--             paper; where it can't, it is left out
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
    -- the fleuron's ink round its centre, per unit of R (etch.tga vigL/vigR: x 46..289, y 71..310 of 336 x 400 at R 92)
    vigInk = { -1.33, -1.41, 1.32, 1.20 },
    chart = { keep = 12, share = 1 / 3, min = 3 },  -- 6l: 12 px clear of a chart; at most a third of the open paper
    hoverGrow = 8,                              -- a card grown this much in place on hover keeps its mark
}

---------------------------------------------------------------------------
-- What the page holds
---------------------------------------------------------------------------

local strings = setmetatable({}, { __mode = "k" })  -- strings laid on the canvas by Book.Put
local marks = setmetatable({}, { __mode = "k" })    -- key -> { kind, rect, probe }

-- kind: "raised" (a card, sheet or plate: covers the etching), "emblem" (a
-- printed picture a page sketch grows from); rect {x0, y0, x1, y1} on the
-- canvas; probe: a region that is visible when the thing is.
-- 3.9.0-test14 (Joe: hovering cards "feels laggy... like it's growing
-- twice"): a mark that comes back unchanged, or a card grown in place on
-- hover (the same centre, every edge out by the same 1 to E.hoverGrow px:
-- the Contents cards, the Dungeons tiles), lays nothing. Each hover used to
-- lay the whole page's etching again on the next frame (~60 ms), which both
-- stalled the hover and moved the etching's edge round the card a frame
-- after the card had grown.
-- 3.10.0-beta1 (Joe: the "double grow" is back): with the card lift
-- animating again (Book.Motion), each frame of the 80 ms lift passes a
-- part-grown rect, whose edges differ from one another by float noise
-- (1.00766782407334 vs ...337), so == read it as moved and the whole
-- etching was laid on every frame of the lift. Edges match to within EPS.
local EPS = 1e-3
local function Grown(r, q)
    if not (r and q) then return false end
    local g = r[1] - q[1]
    if g < -EPS or g > E.hoverGrow + EPS then return false end
    return math.abs(r[2] - q[2] - g) < EPS and math.abs(q[3] - r[3] - g) < EPS and math.abs(q[4] - r[4] - g) < EPS
end
function Book.EtchMark(key, kind, rect, probe, name)
    local m = marks[key]
    if m and m[1] == kind and m[3] == probe and m[4] == name and Grown(m[2], rect) then return end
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

-- Everything else laid on the canvas (Book.Box with no offset): a texture
-- that isn't the book's own print, a card's part or a mark is a chart's
-- ink (a bar, a stem, a dot, a strip, a wheel), read at Lay time (6l).
-- Book.EtchInk(t, rect) records a texture placed some other way (a turned
-- line, LG.Line); rect nil forgets it.
local boxed = setmetatable({}, { __mode = "k" })
function Book.EtchInk(t, r)
    if r and not t.betch and t.GetObjectType and t:GetObjectType() == "Texture" then
        boxed[t] = r
    else
        boxed[t] = nil
    end
end
local box = Book.Box
function Book.Box(t, x0, y0, x1, y1, rel, ox, oy)
    box(t, x0, y0, x1, y1, rel, ox, oy)
    Book.EtchInk(t, ox == nil and oy == nil and { x0, y0, x1, y1 } or nil)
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
    local by = fs.brest or fs.by        -- a hanging tab's word dips on hover (Book.HangTab)
    local top, foot = by - 0.78 * px, by + 0.24 * px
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

-- As Merge, for the many small pieces of a chart: pairs closer than gx
-- across and gy down join one group (union-find), and the groups' boxes
-- are joined again until none are that close.
local function Group(rs, gx, gy)
    local out = rs
    while true do
        local n, up = #out, {}
        for i = 1, n do up[i] = i end
        local function root(i) while up[i] ~= i do up[i] = up[up[i]] i = up[i] end return i end
        local joined = false
        for i = 1, n do
            local a = out[i]
            for j = i + 1, n do
                local b = out[j]
                if math.max(a[1] - b[3], b[1] - a[3], 0) < gx and math.max(a[2] - b[4], b[2] - a[4], 0) < gy then
                    local ri, rj = root(i), root(j)
                    if ri ~= rj then up[rj] = ri joined = true end
                end
            end
        end
        if not joined then return out end
        local box, list = {}, {}
        for i = 1, n do
            local r, k = out[i], root(i)
            local b = box[k]
            if not b then b = { r[1], r[2], r[3], r[4] } box[k] = b list[#list + 1] = b
            else b[1], b[2], b[3], b[4] = math.min(b[1], r[1]), math.min(b[2], r[2]), math.max(b[3], r[3]), math.max(b[4], r[4]) end
        end
        out = list
    end
end

-- The page's layout, by side: { text = lines, blocks, raised, emblems }
local function Read()
    local S = { L = { text = {}, raised = {}, emblems = {}, charts = {} }, R = { text = {}, raised = {}, emblems = {}, charts = {} } }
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
    -- chart ink: a texture drawn on a page frame above the paper (not the
    -- book's own BACKGROUND print and cards, not a control's art), showing,
    -- not a soft shadow, not a mark, and wholly on one page
    local charts = {}
    local C = E.chart
    for t, r in pairs(boxed) do
        local w, h = r[3] - r[1], r[4] - r[2]
        if not marks[t] and not t.bsoft and not t.bbox and w >= 1 and h >= 1 and (w >= C.min or h >= C.min)
                and t:GetDrawLayer() ~= "BACKGROUND" and t:IsVisible() and (t:GetAlpha() or 1) > 0.05 then
            local p = t:GetParent()
            local kind = p and p:GetObjectType()
            if kind ~= "Button" and kind ~= "CheckButton" then charts[#charts + 1] = r end
        end
    end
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
    for _, r in ipairs(charts) do
        local cx, cy = (r[1] + r[3]) / 2, (r[2] + r[4]) / 2
        local side = cx < spine and "L" or "R"
        local covered = false
        for _, k in ipairs({ "raised", "emblems" }) do
            for _, q in ipairs(S[side][k]) do
                if Inside(cx, cy, Grow(q, 2)) then covered = true break end
            end
        end
        -- 3.9.0-test16 (Joe: hovering a Settings row "will sometimes undraw
        -- the etching"): a card's own hover dress (the gilt rim drawn round
        -- the grown card, up to E.hoverGrow past the edge its mark keeps)
        -- is the card's, not a chart beside it on the paper
        for _, q in ipairs(S[side].raised) do
            local g = E.hoverGrow + 1
            if r[1] >= q[1] - g and r[2] >= q[2] - g and r[3] <= q[3] + g and r[4] <= q[4] + g then covered = true break end
        end
        local pg = E.page[side]
        if not covered and r[1] >= pg[1] and r[2] >= pg[2] and r[3] <= pg[3] and r[4] <= pg[4] then
            local P = S[side]
            P.charts[#P.charts + 1] = r
        end
    end
    -- a chart's pieces into one block (its bars, stems and dots), which then
    -- gets calm paper behind it as a block of writing does
    for _, side in ipairs({ "L", "R" }) do
        local P = S[side]
        P.charts = Group(P.charts, E.block.gx, E.block.gy)
        for _, r in ipairs(P.charts) do P.text[#P.text + 1] = Grow(r, E.word.pad) end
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

-- The biggest bare circle on a side: clear of cards, writing and its calm
-- paper (plus `keep`), inside the open rect, leaning to the page's axis.
-- The first point (row by row) with the best score, on a V.step grid.
-- 3.9.0-test14: this search was most of a page's ~60 ms lay (Joe: "the book
-- in general is getting kind of laggy"), so it now finds the same point
-- with far less work: the score can climb at most `reach` within a 4 x 4
-- block of grid points, so a block whose centre's score plus `reach` can't
-- beat the best so far is passed over, and the best starts from the
-- blocks' corners. Same answer as walking every point (EtchBare test).
local function Bare(P, side)
    local O, V = E.open[side], E.vig
    local obs = {}
    for _, r in ipairs(P.raised) do obs[#obs + 1] = Grow(r, V.keep) end
    for _, r in ipairs(P.blocks) do obs[#obs + 1] = Grow(r, E.calm.dx + V.keep, E.calm.dy + V.keep) end
    local n, axis, lean, step = #obs, E.axis[side], V.lean, V.step
    -- clear distance at (x, y): to the open rect's edge or the nearest
    -- obstacle; `inside` if it's in one (DistToRect inline, in squares)
    local function Free(x, y, inside)
        local d = math.min(x - O[1], O[3] - x, y - O[2], O[4] - y)
        if d <= 0 then return d end
        local d2 = d * d
        for i = 1, n do
            local r = obs[i]
            local dx = math.max(r[1] - x, 0, x - r[3])
            local dy = math.max(r[2] - y, 0, y - r[4])
            if dx == 0 and dy == 0 then return inside end
            local q2 = dx * dx + dy * dy
            if q2 < d2 then d2 = q2 end
        end
        return math.sqrt(d2)
    end
    local B = 4 * step                          -- a block: 4 x 4 grid points
    local half = (B - step) / 2                 -- its centre to its farthest point, across and down
    local reach = half * math.sqrt(2) + lean * half + 0.01
    local best = -1e9
    for y = O[2], O[4], B do
        for x = O[1], O[3], B do
            local d = Free(x, y, -1)
            if d > 0 then
                local s = d - lean * math.abs(x - axis)
                if s > best then best = s end
            end
        end
    end
    if best > -1e9 then best = best - 1e-6 end  -- that point itself still wins the walk below
    local cap, cols = {}, math.floor((O[3] - O[1]) / B) + 1
    local bx, by, br = nil, nil, 0
    local j = 0
    for y = O[2], O[4], step do
        local row = math.floor(j / 4) * cols
        local i = 0
        for x = O[1], O[3], step do
            local k = row + math.floor(i / 4)
            local c = cap[k]
            if not c then
                local cx, cy = O[1] + (k - row) * B + half, O[2] + math.floor(j / 4) * B + half
                c = Free(cx, cy, 0) - lean * math.abs(cx - axis) + reach
                cap[k] = c
            end
            if c > best then
                local d = Free(x, y, -1)
                if d > 0 then
                    local s = d - lean * math.abs(x - axis)
                    if s > best then best, bx, by, br = s, x, y, d end
                end
            end
            i = i + 1
        end
        j = j + 1
    end
    return bx, by, br
end
Book.EtchBare = Bare  -- for the test that walks every point

-- The page's open paper (px²): the open rect less its cards and the calm
-- paper round its writing and charts.
local function OpenArea(P, side)
    local O, step = E.open[side], 8
    local obs = {}
    for _, r in ipairs(P.raised) do obs[#obs + 1] = r end
    for _, r in ipairs(P.blocks) do obs[#obs + 1] = Grow(r, E.calm.dx, E.calm.dy) end
    local n = 0
    for y = O[2] + step / 2, O[4], step do
        for x = O[1] + step / 2, O[3], step do
            local free = true
            for _, r in ipairs(obs) do if Inside(x, y, r) then free = false break end end
            if free then n = n + 1 end
        end
    end
    return n * step * step
end

-- The fleuron's ink box at (x, y), radius R
local function VigInk(x, y, R)
    local I = E.vigInk
    return { x + I[1] * R, y + I[2] * R, x + I[3] * R, y + I[4] * R }
end

local function Meets(a, b)
    return a[1] < b[3] and b[1] < a[3] and a[2] < b[4] and b[2] < a[4]
end

-- Style guide 6l: the biggest R (from r down to vig.min) at which the
-- fleuron's ink keeps 12 px clear of every chart and its body (the disc of
-- radius R) covers no more than a third of the open paper; nil if none.
local function VigFit(P, side, x, y, r)
    local C, V = E.chart, E.vig
    local open = OpenArea(P, side)
    local R = math.min(r, V.max)
    while R >= V.min do
        local ink = VigInk(x, y, R)
        local ok = true
        for _, c in ipairs(P.charts) do
            if Meets(ink, Grow(c, C.keep)) then ok = false break end
        end
        -- its body (the round clearing of radius R; the arms fade out past it)
        if ok then ok = math.pi * R * R <= C.share * open end
        if ok then return R end
        R = R - V.step
    end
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
    -- a lay asked for while the book was hidden happens as it shows, before
    -- its first frame is drawn
    f:HookScript("OnShow", function() if e.dirty then e:Lay() end end)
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

-- What a layout lays: every rect it reads (Lay draws from these alone)
local function Sig(S)
    local out = {}
    for _, side in ipairs({ "L", "R" }) do
        local P = S[side]
        for _, k in ipairs({ "raised", "emblems", "charts", "lines", "blocks" }) do
            out[#out + 1] = side .. k
            -- sorted: Read goes through a table in no fixed order, and the same
            -- page in another order isn't a new one (it was drawn again)
            local rects = {}
            for i, r in ipairs(P[k]) do
                rects[i] = ("%.17g,%.17g,%.17g,%.17g,%s"):format(r[1], r[2], r[3], r[4], tostring(r.name))
            end
            table.sort(rects)
            out[#out + 1] = table.concat(rects, ";")
        end
    end
    return table.concat(out, ";")
end

function Etch:Lay()
    -- 3.9.0-test16 (Joe: on opening the book "the page etching is drawn
    -- behind the campaign text", gone a second later or after a page swap;
    -- hovering a Settings row "undraws the etching"): the book lays its
    -- pages before it shows itself, and a hidden page reads as empty (no
    -- writing, no cards), so the etching was laid for a bare page and kept
    -- until something laid it again (a hover, a font settling, a turn). A
    -- hidden book lays nothing: it waits, and lays as it shows (OnShow).
    if not self.f:IsVisible() then
        self.dirty = true
        return
    end
    -- 3.10.0-beta4 (Joe's screenshot: a soft plate floating beside the
    -- shut cover): the cover lays the etching once and holds it
    -- (Book.CoverSplit) while the left page is out of sight. A lay then (a
    -- font settling, a page drawn again) read that page as bare and laid
    -- fresh pieces, lit, where nothing hides them. It waits for the cover
    -- to land (M.CoverLanded lays again).
    if self.held then
        self.dirty = true
        return
    end
    local S = Read()
    -- 3.9.0-test14: the same layout as last time (a hover that relaid a
    -- row's words where they were, a page drawn again unchanged) draws
    -- nothing again
    local sig = Sig(S)
    if sig == self.sig then
        if self.hidden then self:SetShown(false) end
        self.dirty = nil
        return
    end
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
            local R = x and r >= E.vig.min and VigFit(P, side, x, y, r)
            if R then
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
    self.sig = sig
end

-- /warpath etchdump (debug, not in help): what the etching reads as content
-- on each page, and where the fleuron goes, so an in-game layout can be
-- compared with the harness's (test13: Campaigns fleuron off its axis).
-- "/warpath etchdump all" adds every string it reads, with its alpha.
function Book.EtchDump(all)
    local S = Read()
    local function R(r) return ("%d,%d,%d,%d"):format(r[1], r[2], r[3], r[4]) end
    for _, side in ipairs({ "L", "R" }) do
        local P = S[side]
        for _, k in ipairs({ "raised", "emblems", "charts", "blocks" }) do
            for _, r in ipairs(P[k]) do print(("Warpath etch %s %s %s"):format(side, k, R(r))) end
        end
        for fs in pairs(all and strings or {}) do
            local r = TextRect(fs)
            if r then
                local cx = (r[1] + r[3]) / 2
                if (cx < Book.GEO.spine) == (side == "L") then
                    print(("Warpath etch %s text %s a%.2f %q"):format(side, R(r), fs:GetEffectiveAlpha() or 1, (fs:GetText() or ""):sub(1, 24)))
                end
            end
        end
        if #P.emblems == 0 then
            local x, y, r = Bare(P, side)
            print(("Warpath etch %s fleuron %s"):format(side, x and ("%d,%d r%d"):format(x, y, r) or "none"))
        end
    end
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
    C_Timer.After(0, function() if e.dirty and e.f:IsVisible() then e:Lay() end end)
end

function Book.EtchLay()
    if Book.etch then Book.etch:Lay() end
end
