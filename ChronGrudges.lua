-- Warpath: the Friends & Foes tab (3.10.6; the Grudges tab until then)
-- Joe, 2026-12-22: "I imagined a list side and a results side, maybe with a
-- global swapper". The left page lists, the right page is about the chosen
-- row, and one swapper under the book picks Foes, Allies, Guild or Everyone.
-- What is listed and said is ChronFoesList.lua's; this file draws it. The
-- look is the Grudges page's: the list in its printed frame (3.8.5), the
-- scales (3.10 concept B6), the log below.
--
-- Positions are render px on the 1092x748 design canvas, inside the kit's
-- safe rects (Book.SAFE, Book.FRAME). Names are shown only through
-- ns.DisplayName; the saved keys are never changed here. The section's key
-- is still "grudges".
local ADDON, ns = ...
local Waypoint = ns.Waypoint
local Grudge, FL = ns.Grudge, ns.FoesList
local Book, Chron = ns.Book, ns.Chron
local view = Chron.view
local Tip = Book.Tip
local Put, Set, Str, Wpx = Book.Put, Book.Set, Book.Str, Book.Wpx
local INK, FADED, FADED2, RUBRIC, SHADOW = Book.INK, Book.FADED, Book.FADED2, Book.RUBRIC, Book.SHADOW

local Page = {}
ns.ChronGrudges = Page

-- The mock's geometry (render px; y are baselines unless named top).
-- Frames are half-open { x0, y0, x1, y1 }; windows likewise.
local G = {
    CX = 299, RCX = 793,
    kicker = { px = 12, track = 1.2, gap = 12, dy = -4 },
    -- the switch over the list (friends-switch.tga, gen_friends_switch.py): the picture's box, the two medallions'
    -- centres in it, and each name's baseline and size, on the chosen ribbon and on the other
    switch = { x = 96, y = 90, w = 406, h = 150, cx = { 93, 313 }, on = { 129, 20 }, off = { 114, 17 }, hit = { 72, 6, 136 } },
    -- the list's frame, under the switch: as tall as its rows (10 head + 46 a row
    -- + 34 foot), at most to 652; the window 11 px in, from 16 px under the frame's
    -- top to 12 px above its foot; the bar's groove at x 480
    list = { x0 = 96, x1 = 502, top = 244, max = 652, head = 10, foot = 34, win = 260, inset = 11, winFoot = 12,
        bar = 480, barIn = 16 },
    row = { h = 46, pad = 3, tail = 10, x0 = 108, x1 = 474, over = 6, tdy = 9, size = 26, name = 146, ndy = 22,
        gap = 10, sdy = 39, pic = 30, rdy = 45, wash = 44, out = 6, outR = 4 },   -- gap 10 (was 6): a name and its level keep the spacing rules' 4 px at game widths
    -- group headings: words and a rule; a side's crest on a tile's corner
    group = { h = 26, x = 108, px = 15, ty = 17, rule = 12, badge = { 17, 13, 18 }, dot = { 17, 13, 17 } },
    ribbon = { x = 96, dy0 = 4, dy1 = 40, low = 30 },
    howto = { dy = 40, px = 16, lh = 20, w = 368, orn = 66, half = 40, room = 560 },
    -- the right page: the foe's name on the page title's baseline
    name = { y = Book.TOP.title, px = 31, min = 25, fit = 361, tile = 40, tdy = -27, size = 30 },
    -- test13 G2: the pennant (art, S6) keeps 4 px from the name above and the who line below: 16 px, hung from y 135
    orn = { y = 151, half = 120, pennant = 16, top = 145 },
    who = { y = 181, px = 18 },   -- 3.9.0 (Joe, 2026-12-17): 4 px more under the side strip's pennant
    since = { y = 200, rule = 24 },
    -- 3.10 concept B4, scales of blood (stylist, round 4): the grudge mark (skull over blades) in the r2 briar,
    -- a balance beam over it, and a heraldic banner hung from each end: the reader's (left) and the foe's
    -- (right). Each banner's head panel is painted in its side's colour and carries the name on a stitched
    -- linen patch; below, one device on the banner's axis: the mark over a big numeral, ruled either side.
    -- The beam tips toward the side with more, 5 degrees a point to 12 at a lead of 3 (Joe, r3: less tilt;
    -- pre-drawn cells, grudge-beam.tga); the banners hang from its real ends.
    -- Art 1:1 (tools/gen_grudge_plate.py); render px, banner rows from its cell's top. pivot: the beam's boss;
    -- arm: pivot to a hang point. count: the numeral's baseline, 12 px over the swallowtail's apex (139).
    -- AD fixes: the rows below start 4 px lower so the low banner's tail keeps 12 px (S2) over the first row
    -- at the 12-degree cap.
    -- Round 5 (Joe): no crests (the banner's colour says the side); the name in its class ink on a linen patch
    -- stitched onto the head panel (grudge-banners.tga, patch cells): 78 wide (AD), 30 high for one line, 44 for
    -- two, centred in the panel (rows 16..76, middle 46); the name centred on it, 8 px or more each side
    -- (nameDy: the box "m" centres holds the descent; this sets ascender-to-baseline on the patch's middle).
    -- AD fixes (r5): the counts in the book's won/lost inks (BG.GOOD green, rubric); banners 106 wide and the
    -- patch 78, so 8 px of the banner's colour shows each side of it; a long name wraps (a single word too wide
    -- breaks with a hyphen), never smaller; a darker parchment linen; the bodies a light shade of the side's colour.
    -- Round 6 (Joe): the patch in its banner's own colour (a shade deeper, gilt stitch, a shadow under it), the
    -- name in the game's bright class colour with a thin dark shadow (style guide 1c, as on dark chrome); the
    -- bodies back to r4's light wash; the ribbon 210 wide (band 158: "Blood owed · 12–15" with 10 px clear at
    -- each end). Its swallowtails pass behind the banners' cloth when a banner hangs beside them.
    -- Round 6 fix (Joe): the ribbon keeps its size and type (17) but its band is sized to the text, 10 px clear
    -- inside each end (a 3-slice: ribEnd px ends, tail + fold + 8 px of band). A tail that meets a banner tucks
    -- behind it (style guide 6a): the banner is drawn over it, a mask hides it under the banner's light wash, and
    -- the banner's edge casts the soft contact shadow on it (ink 10,3,0 at 55%, gone 7 px out). The band never goes
    -- behind a banner: its ends keep ribClear px from the cloth's edge (edge: banner axis +- ribEdge), nudging the
    -- ribbon toward the high side by up to ribNudge px if they must.
    plate = { pivot = 240, cy = 310, arm = 138, step = 5, cap = 12, banW = 106, banH = 152, banDy = -2,
        mid = 46, patchW = 78, patchStep = 84, patchH = { 30, 44 }, name2 = { 39, 53 }, nameDy = 5, namePx = 14, nameW = 66, panel = 76,
        count = 127, numPx = 30, mark = 22, markGap = 3, numCap = 21, ruleW = 64,
        ribbon = 374, ribW = 210, ribH = 34, caption = 394, capPx = 17,
        ribEnd = 34, ribTail = 26, ribPad = 10, ribClear = 4, ribEdge = 50, ribNudge = 10, shadow = 7, shadowA = 0.55 },
    acct = { x0 = 616, x1 = 981, y = 444, lh = 26, dot = 6 },
    note = { x0 = 616, x1 = 981, lh = 22, rule = 4, rx = 640, text = 644, px = 17, quill = 24 },
    -- a fight's enemies in two columns: the mark, the name, how it stands with them
    foes = { x = 620, col = 188, y = 463, lh = 18, name = 22, px = 14, room = 126, most = 8 },
    -- per kind of page: the prose's (or note's) first baseline and its lines, the log's heading, its frame's top
    -- (the printed frame is at least its 9-slice's 80 px and ends by 654, inside the page's safe foot)
    geo = { fight = { note = 440, lines = 1, enc = 541, top = 557 }, total = { note = 436, lines = 2, enc = 491, top = 507 },
        ally = { note = 436, lines = 2, enc = 491, top = 507 }, mark = { note = 504, lines = 2, enc = 549, top = 565 } },
    -- the log's heading: one line on the table's edge, what it adds up to at its right end (Joe, 2026-12-22: the
    -- centred title, its ornament and a line under them left the table three rows)
    enc = { x0 = 602, x1 = 983, px = 18, spx = 16, gap = 12 },
    log = { x = { 590, 995 }, foot = 654, least = 80, inset = 11, low = 9, bar = 973, barIn = 16,
        x0 = 612, x1 = 962, line = 23, pad = 3, tail = 18, time = 664, glyph = 712, gdy = -5, text = 724,
        slewGap = 5, pic = 18, gate = 14, gap = 8, band = { 606, 966, -17, 6 }, rule = -19 },
    empty = { emblem = { 299, 330 }, line = 438, px = 18, howto = 470, hpx = 17, hlh = 21, hw = 358,
        right = { 300, 324 }, rpx = 19, gem = 348 },
}
Page.GEOMETRY = G

local WASH = { 70, 50, 44 }            -- the chosen wash: 14% toward it (hover 7%)
local BAND_COL, BAND_A = { 206, 152, 70 }, 95 / 255   -- the calm paper's gilt (pbase.honour_band)
local NOTE_RULE = { 120, 84, 44 }
local WEEK = 7 * 86400

---------------------------------------------------------------------------
-- Words
---------------------------------------------------------------------------

local Clock, Zone, First = FL.Clock, FL.Zone, FL.First

-- "Nov 19"
local function ShortDate(t)
    local d = date("*t", t)
    return ns.MonthName(d.month):sub(1, 3) .. " " .. d.day
end

local function SettledLately(r)
    local now = time()
    for _, e in ipairs(r.log or {}) do
        if e.k == "k" and now - (e.t or 0) < WEEK then return true end
    end
    return false
end
Page.SettledLately = SettledLately

-- Wrapped by hand at a width (EB Garamond is the addon's own, so its
-- measure is the game's).
local function Wrap(face, px, text, width)
    local lines, line = {}, ""
    for w in text:gmatch("%S+") do
        local cand = line == "" and w or (line .. " " .. w)
        if line ~= "" and Book.Measure(face, px, cand) > width then
            lines[#lines + 1] = line
            line = w
        else
            line = cand
        end
    end
    if line ~= "" then lines[#lines + 1] = line end
    return lines
end

-- A place said the way players shorten it when the line is full; never cut
-- mid-word: nothing when even that doesn't fit (grud.py fit_zone).
local function FitZone(z, room)
    if z == "" or Book.Measure("gari", 15, z) <= room then return z end
    local s = FL.SHORT[z]
    return s and Book.Measure("gari", 15, s) <= room and s or ""
end
Page.FitZone = FitZone

---------------------------------------------------------------------------
-- What's shown
---------------------------------------------------------------------------

local VIEW                       -- which of FL.VIEWS; nil: as the tab opens (FL.Opening)
local tops, heads = {}, {}      -- each row's top in the list, and the group headings
local P                         -- the page's frames and pools, once built

-- The log as rows, one 23 px line each, with its baseline (render px,
-- unscrolled); the day ("Today", "Nov 21") sits in the gutter of a day's
-- first line, with a faint rule above it from the second day on. Returns
-- the rows and the content's height.
local function LogRows(ev, top)
    local L = G.log
    local rows, day, y = {}, nil, top + L.pad
    local today = date("%Y%m%d")
    for _, e in ipairs(ev) do
        local d = date("%Y%m%d", e.t)
        y = y + L.line
        local row = { e = e, y = y }
        if d ~= day then
            row.day, row.ruled = d == today and "Today" or ShortDate(e.t), day ~= nil
            day = d
        end
        rows[#rows + 1] = row
    end
    return rows, #ev > 0 and (y + L.tail - top) or 0
end
Page.LogRows = LogRows

---------------------------------------------------------------------------
-- Small shapes from 1 px rows (the glyphs, the ribbon, the quill, the
-- leader dots): too small for any texture to beat, as the kit's chevron
---------------------------------------------------------------------------

local Spans = {}
Spans.__index = Spans

local function NewSpans(parent, layer, sub)
    return setmetatable({ parent = parent, layer = layer or "OVERLAY", sub = sub, tex = {}, n = 0 }, Spans)
end

function Spans:Begin(rel, ox, oy) self.n, self.rel, self.ox, self.oy = 0, rel, ox, oy end

function Spans:Add(x0, y0, x1, y1, col, a)
    if x1 - x0 < 0.05 then return end
    self.n = self.n + 1
    local t = self.tex[self.n]
    if not t then
        t = self.parent:CreateTexture(nil, self.layer, nil, self.sub)
        self.tex[self.n] = t
    end
    local r, g, b = Book.RGB(col)
    t:SetColorTexture(r, g, b, a or 1)
    Book.Box(t, x0, y0, x1, y1, self.rel, self.ox, self.oy)
    t:Show()
end

function Spans:End() for i = self.n + 1, #self.tex do self.tex[i]:Hide() end end
function Spans:Hide() self.n = 0 self:End() end

-- A polygon filled row by row, each row sampled at its middle.
function Spans:Poly(pts, col, a)
    local y0, y1 = math.huge, -math.huge
    for _, p in ipairs(pts) do y0, y1 = math.min(y0, p[2]), math.max(y1, p[2]) end
    for r = math.floor(y0), math.ceil(y1) - 1 do
        local yc, xs = r + 0.5, {}
        for i = 1, #pts do
            local p, q = pts[i], pts[i % #pts + 1]
            if (p[2] <= yc and q[2] > yc) or (q[2] <= yc and p[2] > yc) then
                xs[#xs + 1] = p[1] + (yc - p[2]) * (q[1] - p[1]) / (q[2] - p[2])
            end
        end
        table.sort(xs)
        for i = 1, #xs - 1, 2 do self:Add(xs[i], r, xs[i + 1], r + 1, col, a) end
    end
end

-- An ellipse in the box [x0,x1] x [y0,y1]; ring: an outline that wide.
function Spans:Ellipse(x0, y0, x1, y1, col, a, ring)
    local cx, cy, rx, ry = (x0 + x1) / 2, (y0 + y1) / 2, (x1 - x0) / 2, (y1 - y0) / 2
    for r = math.floor(y0), math.ceil(y1) - 1 do
        local d = (r + 0.5 - cy) / ry
        if math.abs(d) < 1 then
            local hw = rx * math.sqrt(1 - d * d)
            local di = ring and (r + 0.5 - cy) / (ry - ring)
            if ring and ry > ring and math.abs(di) < 1 then
                local ihw = (rx - ring) * math.sqrt(1 - di * di)
                self:Add(cx - hw, r, cx - ihw, r + 1, col, a)
                self:Add(cx + ihw, r, cx + hw, r + 1, col, a)
            else
                self:Add(cx - hw, r, cx + hw, r + 1, col, a)
            end
        end
    end
end

-- Leader dots (type kit ink_dots): on a 6 px grid, between x0 and x1, on
-- the baseline y; a 2 px dot each.
function Spans:Dots(x0, x1, y, a)
    local step = G.acct.dot
    local x = math.ceil(x0 / step) * step
    while x < x1 + 1 do
        self:Add(x - 1, y - 1, x + 1, y + 1, FADED2, a)
        x = x + step
    end
end

-- The log's glyphs, 12 px, centred on (x, y) (grud.py glyph): d a skull in
-- rubric, s an eye in faded ink, g/a a quill nib in faded ink. (k, the gilt
-- diamond, is a kit diamond.)
local HOLE = { 236, 200, 140 }
local function Glyph(sp, kind, x, y)
    local s = 12
    if kind == "d" then
        sp:Ellipse(x - s * 0.42, y - s * 0.5, x + s * 0.42, y + s * 0.22, RUBRIC)
        sp:Poly({ { x - s * 0.24, y + s * 0.1 }, { x + s * 0.24, y + s * 0.1 }, { x + s * 0.24, y + s * 0.42 },
            { x - s * 0.24, y + s * 0.42 } }, RUBRIC)
        for _, ex in ipairs({ -0.17, 0.17 }) do
            sp:Ellipse(x + ex * s - s * 0.11, y - s * 0.17, x + ex * s + s * 0.11, y + s * 0.05, HOLE)
        end
    elseif kind == "s" then
        sp:Ellipse(x - s * 0.5, y - s * 0.26, x + s * 0.5, y + s * 0.26, FADED, 1, 1)
        sp:Ellipse(x - s * 0.15, y - s * 0.15, x + s * 0.15, y + s * 0.15, FADED)
    elseif kind == "g" or kind == "a" then
        sp:Poly({ { x - s * 0.1, y + s * 0.5 }, { x + s * 0.45, y - s * 0.5 }, { x + s * 0.12, y - s * 0.1 } }, FADED)
    end
end

-- The chosen row's bookmark: a crimson ribbon end across the frame's left
-- edge at x, with a V notch.
local function Ribbon(sp, x, y0, y1)
    local mid = (y0 + y1) / 2
    sp:Poly({ { x - 9, y0 }, { x + 5, y0 }, { x + 5, y1 }, { x - 9, y1 }, { x - 4, mid } }, { 46, 6, 4 })
    sp:Poly({ { x - 8, y0 + 1 }, { x + 4, y0 + 1 }, { x + 4, y1 - 1 }, { x - 8, y1 - 1 }, { x - 3, mid } }, { 146, 24, 14 })
    sp:Add(x - 6, y0 + 2, x + 4, y0 + 3, { 206, 72, 48 })
end

-- The note's quill (grud.py quill_flat), n px square, its top-left at
-- (x, y): the vane in ink, the shaft lit, the nib at the foot.
local function Quill(sp, x, y, n)
    local c = { 70, 44, 20 }
    local function P(u, v) return { x + n * u, y + n * v } end
    sp:Poly({ P(0.96, 0.02), P(0.80, 0.30), P(0.55, 0.56), P(0.34, 0.70), P(0.40, 0.52), P(0.62, 0.24) }, c)
    sp:Poly({ P(0.96, 0.01), P(0.975, 0.035), P(0.175, 0.875), P(0.145, 0.845) }, { 214, 176, 112 })
    sp:Poly({ P(0.20, 0.80), P(0.27, 0.86), P(0.04, 0.98) }, c)
end

---------------------------------------------------------------------------
-- The unknown foe's tile (pbase.unknown_tile "blind"): the tile's frame
-- blind-tooled into the paper, empty, with a small faded query
---------------------------------------------------------------------------

local Blind = {}
Blind.__index = Blind

local function NewBlind(parent, rel, ox, oy)
    local b = setmetatable({ rel = rel, ox = ox, oy = oy, parts = {} }, Blind)
    local spec = { { { 150, 104, 52 }, 0.24 }, { { 70, 40, 12 }, 0.75 }, { { 70, 40, 12 }, 0.75 },
        { { 255, 236, 196 }, 0.55 }, { { 255, 236, 196 }, 0.55 } }
    for i = 1, 9 do
        local s = spec[i] or { Book.GILT, 0.7 }
        b.parts[i] = Book.Solid(parent, "ARTWORK", s[1], s[2], i == 1 and 0 or 1)
    end
    b.q = Str(parent, "garb", 17, { 92, 60, 30 }, "OVERLAY")
    Set(b.q, "?")
    return b
end

function Blind:Set(x, y, s)
    local p, rel, ox, oy = self.parts, self.rel, self.ox, self.oy
    local boxes = { { x, y, x + s + 1, y + s + 1 }, { x, y, x + s, y + 1 }, { x, y, x + 1, y + s + 1 },
        { x + s, y, x + s + 1, y + s + 1 }, { x, y + s, x + s + 1, y + s + 1 },
        { x + 3, y + 3, x + s - 2, y + 4 }, { x + 3, y + s - 3, x + s - 2, y + s - 2 },
        { x + 3, y + 3, x + 4, y + s - 2 }, { x + s - 3, y + 3, x + s - 2, y + s - 2 } }
    for i, bx in ipairs(boxes) do
        Book.Box(p[i], bx[1], bx[2], bx[3], bx[4], rel, ox, oy)
        p[i]:Show()
    end
    local fs = math.max(12, math.floor(s * 0.66))
    if self.q.bpx ~= fs then Book.Face(self.q, "garb", fs) end
    Put(self.q, x + s / 2 + 1, y + s * 0.5 + fs * 0.34, "m", rel, ox, oy)
    self.q:Show()
end

function Blind:Hide()
    for _, t in ipairs(self.parts) do t:Hide() end
    self.q:Hide()
end

-- A class tile, or the blind one when the class is unknown.
local function NewTile(parent, rel, ox, oy)
    return { known = Book.Tile(parent, rel, ox, oy), blind = NewBlind(parent, rel, ox, oy) }
end

local function SetTile(t, r, x, y, size)
    if r.class then
        t.blind:Hide()
        t.known:Set(SettledLately(r) and "gold" or "red", r.class, x, y, size)
    else
        t.known:Hide()
        t.blind:Set(x, y, size)
    end
end

local function HideTile(t) t.known:Hide() t.blind:Hide() end

---------------------------------------------------------------------------
-- Building
---------------------------------------------------------------------------

local function Pooled(list, i, make)
    local x = list[i]
    if not x then x = make() list[i] = x end
    return x
end

-- A kicker: letterspaced capitals with a short rubric rule each side.
local function Kicker(parent)
    return { caps = Book.Caps(parent, "friz", G.kicker.px, FADED, { track = G.kicker.track }),
        rules = { Book.Rule(parent, 0, 1, 0, RUBRIC, 0.55), Book.Rule(parent, 0, 1, 0, RUBRIC, 0.55) } }
end

local function SetKicker(k, text, cx, y, half)
    local s = Book.SAFE[cx < Book.GEO.spine and "L" or "R"]
    local w = k.caps:Set(text:upper(), cx, y, "m")
    -- a kicker wider than the page (Friz capitals at the game's width, test13
    -- PC run) keeps its first part: "Eleven grudges held"
    local first = text:match("^(.-)%s*\194\183")
    if w > s[3] - s[1] and first then w = k.caps:Set(first:upper(), cx, y, "m") end
    local g, ry = G.kicker, y + G.kicker.dy
    -- both rules shorten alike to stay on the page (Book.SAFE; Claude's call)
    half = math.max(0, math.min(half, s[3] - math.ceil(cx + w / 2 + g.gap), math.floor(cx - w / 2 - g.gap) - s[1]))
    for _, r in ipairs(k.rules) do r:SetShown(half > 0) end
    Book.Box(k.rules[1], math.floor(cx - w / 2 - g.gap - half), ry, math.floor(cx - w / 2 - g.gap), ry + 1)
    Book.Box(k.rules[2], math.floor(cx + w / 2 + g.gap), ry, math.floor(cx + w / 2 + g.gap + half), ry + 1)
    k.width = w
    return w
end

-- Centred lines of faded italic from (cx, y), lh apart, pooled in list.
local function Lines(list, parent, px, texts, cx, y, lh)
    for i, s in ipairs(texts) do
        local fs = Pooled(list, i, function() return Str(parent, "gari", px, FADED2) end)
        Set(fs, s)
        Put(fs, cx, y + (i - 1) * lh, "m", parent)
        fs:Show()
    end
    for i = #texts + 1, #list do list[i]:Hide() end
end

-- A name's tooltip: the Chronicle's own for a player, with what the page
-- knows: a mark's last sighting, its note and why. guess: on a death's line.
local function PersonTip(owner, full, class, r, guess, chars)
    if not full then return end
    local more = { key = Grudge.Key(full) or full }
    if r then
        more.level, more.race, more.guild = r.lv and r.lv > 0 and r.lv or nil, r.ra, r.gu
        more.side = Grudge.Side(r)
        more.lines = { { "Last seen", FL.LastSeen(r) } }
        more.quote = r.note and ("\226\128\156" .. r.note .. "\226\128\157") or Grudge.Why(r)
    end
    if chars and #chars > 1 then
        more.lines = more.lines or {}
        for _, c in ipairs(chars) do
            if c.n ~= full then
                more.lines[#more.lines + 1] = { ns.DisplayName(c.n), (c.l > 0 and c.l .. " " or "") .. (c.k and ns.ClassName(c.k) or "class unknown") }
            end
        end
    end
    if guess then more.hint = "The game hides who struck the blow: this is the best guess." end
    Book.FoeTooltip(owner, Book.WhoIs(ns.DisplayName(full), class, more))
end
Page.PersonTip = PersonTip

local Render
-- Scroll the list so row i is in view.
local function ScrollTo(i)
    local g, s = G.row, P.lsheet
    local top = tops[i] or g.pad
    local h = s:Height()
    local over = i == 1 and G.group.h or 0       -- the first row brings its heading
    if top - g.pad - over < s.scroll then s.scroll = math.max(0, top - g.pad - over)
    elseif top + g.h + g.tail > s.scroll + h then s.scroll = top + g.h + g.tail - h end
end

local function Choose(i, scrollList)
    local item = view.grudges[i]
    if not item then return end
    view.pick, P.pickKey = i, item.full
    if scrollList then ScrollTo(i) end
    Book.Sound("pick")
    Render()
end
Page.Choose = Choose

-- Pick a row by its key, if it's listed: another page's way in.
local function Pick(key)
    if P then P.pickKey = key end
    Chron.Render()
    for i, it in ipairs(view.grudges or {}) do
        if it.full == key then ScrollTo(i) Chron.Render() return true end
    end
end

-- The Ledger's foes open the name you marked, by its saved key.
function Chron.OpenGrudge(key)
    view.section, VIEW = "grudges", FL.FOES
    return Pick(key)
end

-- The allies list (/warpath allies, Settings, a request's chat line).
function Chron.OpenAllies()
    if not (Chron.book and Chron.book:IsShown() and view.section == "grudges") then ns.Chronicle.Open(false, "grudges") end
    VIEW = FL.FRIENDS
    if P then P.pickKey, P.order = nil, nil end
    Chron.Render()
end

local function Live() return not view.preview end

-- Who is online: ask as Friends comes up.
local function AskOnline()
    if VIEW ~= FL.FRIENDS or not Live() then return end
    if ns.Roster then ns.Roster.Ask() end
    if C_FriendList and C_FriendList.ShowFriends then pcall(C_FriendList.ShowFriends) end
end

local function ShowView(i)
    if not Live() or i == VIEW then return end
    VIEW = i
    P.pickKey, P.order, P.lsheet.scroll = nil, nil, 0
    for _, b in pairs(P.logs) do b.sheet.scroll = 0 end
    Book.Sound("view")
    AskOnline()
    Render()
end

-- The switch: Friends and Foes as two medallions joined by a branch and a
-- blade (Joe, 2026-12-22). One picture a state; the one not chosen lights
-- under the pointer and is the one to press.
local SIDES = { FL.FRIENDS, FL.FOES }
local SWITCH_ON, SWITCH_OFF = { 255, 236, 190 }, { 70, 40, 16 }
local function LaySwitch()
    local w, s = P.switch, G.switch
    local on = VIEW == FL.FOES and 2 or 1
    local lit = w.over ~= nil and w.over ~= on and Live()
    local u, v = (on - 1) * 512, lit and 160 or 0
    w.art:SetTexCoord(u / 1024, (u + s.w) / 1024, v / 512, (v + s.h) / 512)
    for i = 1, 2 do
        local how = i == on and s.on or s.off
        w.big[i]:SetShown(i == on)
        w.small[i]:SetShown(i ~= on)
        local f = i == on and w.big[i] or w.small[i]
        Book.Color(f, i == on and SWITCH_ON or lit and RUBRIC or SWITCH_OFF)
        Put(f, s.x + s.cx[i], s.y + how[1], "m", w.F)
    end
end
Page.LaySwitch = LaySwitch

local function BuildSwitch(L)
    local s = G.switch
    local F = CreateFrame("Frame", nil, L)
    F:SetAllPoints(L)
    local w = { F = F, art = Book.Tex(F, "ARTWORK", 1), big = {}, small = {}, hit = {} }
    P.switch = w
    w.art:SetTexture(Book.ART .. "friends-switch")
    Book.Box(w.art, s.x, s.y, s.x + s.w, s.y + s.h)
    for i, v in ipairs(SIDES) do
        for _, k in ipairs({ "big", "small" }) do
            w[k][i] = Book.Bold(Str(F, "morph", k == "big" and s.on[2] or s.off[2], INK, "OVERLAY"))
            Set(w[k][i], FL.VIEWS[v])
        end
        local b = CreateFrame("Button", nil, F)
        Book.Box(b, s.x + s.cx[i] - s.hit[1], s.y + s.hit[2], s.x + s.cx[i] + s.hit[1], s.y + s.hit[3])
        b:SetScript("OnClick", function() ShowView(v) end)
        b:SetScript("OnEnter", function(self)
            w.over = i
            LaySwitch()
            Tip.Control(self, "ANCHOR_TOP", FL.VIEWS[v], (select(2, FL.Rows(v, view.preview))))
        end)
        b:SetScript("OnLeave", function()
            w.over = nil
            LaySwitch()
            GameTooltip_Hide()
        end)
        b.art = w.art            -- like the tabs, its hover is in its own picture (8a, test_hover.py)
        w.hit[i] = b
    end
end

local function BuildLeft(L)
    local l, g = G.list, G.row
    BuildSwitch(L)

    -- the list, in its frame (hidden with it when nothing is held)
    local F = CreateFrame("Frame", nil, L)
    F:SetAllPoints(L)
    P.listF = F
    P.lsheet = Book.Sheet(F, { l.x0, l.top, l.x1 - 1, l.max - 1 },
        { l.x0 + l.inset, l.win, l.x1 - l.inset, l.max - l.winFoot },
        { l.bar, l.win + l.barIn, l.max - l.winFoot - l.barIn })
    P.lsheet.step = g.h
    P.rows, P.heads = {}, {}
    local rf = CreateFrame("Frame", nil, F)
    rf:SetAllPoints(F)
    rf:SetFrameLevel(P.lsheet.frame:GetFrameLevel() + 3)
    -- the bookmark is meant to hang past the card's left edge (9 px), so
    -- the page-margin check lets it cross the margin by that much
    rf.bmark = 9
    P.ribbon = NewSpans(rf, "OVERLAY")
    P.howto = {}
    P.howtoOrn = CreateFrame("Frame", nil, F)
    P.howtoOrn:SetAllPoints(F)

    -- nothing listed: the printed banner, one line, the how-to
    local E = CreateFrame("Frame", nil, L)
    E:SetAllPoints(L)
    P.emptyL = E
    P.banner = Book.Emblem(E, "banner")
    P.banner:Set(G.empty.emblem[1], G.empty.emblem[2])
    P.holds = Str(E, "friz", G.empty.px, INK)
    P.emptyHow = {}

    -- the footer row's buttons (Book.Footer): each under the page it acts on
    P.inscribe = P.foot:Button("Mark a name...", function() if Live() then StaticPopup_Show("WARPATH_GRUDGE_NAME") end end, "left",
        function(self) Tip.Control(self, "ANCHOR_TOP", "Mark a name", "Hold a grudge against someone, on either side. You're told when you see them, or when they join your group.") end)
    P.add = P.foot:Button("Add an ally...", function() if ns.Allies then ns.Allies.AskName() end end, "left")
end

local function BuildNote(E)
    local n = G.note
    P.quill = NewSpans(E, "ARTWORK")
    P.noteRules = {}
    for k = 1, 2 do
        P.noteRules[k] = Book.Rule(E, n.rx, n.x1, k, NOTE_RULE, 0.55)
    end
    P.noteText = {}
    for k = 1, 2 do P.noteText[k] = Str(E, "gari", n.px, INK) end
    P.noteHint = Str(E, "gari", n.px, FADED2)
    Set(P.noteHint, "Write a note about them...")
    local hit = CreateFrame("Button", nil, E)
    P.noteHit = hit
    Book.Hover.Row(hit, { on = function() return P.page ~= nil and P.page.mark ~= nil and Live() end })
    local box = CreateFrame("EditBox", nil, E)
    box:SetAutoFocus(false)
    box:SetMaxLetters(120)
    Book.Face(box, "gari", n.px)        -- a game font first; Garamond once it loads
    box:SetTextColor(Book.RGB(INK))
    box:SetJustifyH("LEFT")
    box:Hide()
    P.noteBox = box
    hit:SetScript("OnClick", function()
        local e = P.page
        if not (e and e.mark and Live()) then return end
        box.full, box.cancel = e.mark, nil
        box:SetText(e.note or "")
        for k = 1, 2 do P.noteText[k]:Hide() end
        P.noteHint:Hide()
        box:Show()
        box:SetFocus()
    end)
    local function Done(self)
        if not self:IsShown() then return end
        if not self.cancel and self.full and Live() then Grudge.SetNote(self.full, self:GetText()) end
        self:Hide()
        Render()
    end
    box:SetScript("OnEnterPressed", function(self) self:ClearFocus() Done(self) end)
    box:SetScript("OnEscapePressed", function(self) self.cancel = true self:ClearFocus() Done(self) end)
    box:SetScript("OnEditFocusLost", Done)
end

-- The note's place moves with the kind of page.
local function PlaceNote(y)
    if P.noteY == y then return end
    P.noteY = y
    local n, E = G.note, P.entry
    P.quill:Begin(E)
    Quill(P.quill, n.x0 - 2, y + 7 - n.quill, n.quill)
    P.quill:End()
    for k = 1, 2 do
        local ry = y + n.rule + (k - 1) * n.lh
        Book.Box(P.noteRules[k], n.rx, ry, n.x1, ry + 1)
    end
    Put(P.noteHint, n.text, y, "l")
    Book.Box(P.noteHit, n.x0 - 4, y - 20, n.x1, y + n.lh + n.rule + 2)
    Book.Box(P.noteBox, n.text, y - 18, n.x1, y + n.rule + 2)
end

-- An account row: label, leader dots, value (EB Garamond Bold ink; the
-- last-seen row's value italic).
local function AcctRow(E, italic)
    local a = { label = Str(E, "friz", 18, INK), dots = NewSpans(E, "ARTWORK") }
    a.value = italic and Str(E, "gari", 18, INK) or Book.Bold(Str(E, "garb", 21, INK))
    return a
end

-- grudge-plate.tga (512 x 512): the wreath, the score ribbon, the beam-end knobs, the device's rule, the
-- grudge mark, the two small marks, the mugs and one mug. grudge-banners.tga: the side banners, 106 x 152 (Horde, Alliance, house
-- rubric, house ink), each with its name patch below: one line at (84 i, 160), two at (84 i, 200), the
-- patch + 4 px (patch at 1, 1). grudge-beam.tga: the beam at 0, 5, 10 and 12 degrees, right end down, 300 x 128 each,
-- the pivot at the cell's centre.
local ART = "Interface\\AddOns\\" .. ADDON .. "\\Art\\book\\"
local SIDE_CELL = { Horde = 0, Alliance = 1, rubric = 2, ink = 3 }
-- grudge-banners.tga also holds the tuck mask at (0, 256), 146 x 200: opaque but for the right-hand banner's cloth
-- (its box at cell x 40..146, rows 0..152), mirrored for the left banner.
local HOLE = { 0, 256, 146, 200, 40 }
local GP = { frame = { 0, 0, 160, 160 }, bare = { 160, 120, 160, 160 }, ribbon = { 160, 40, 210, 34 }, ribsil = { 160, 80, 210, 34 }, rule = { 336, 16, 64, 8 },
    grudge = { 0, 288, 64, 64 }, mugs = { 0, 384, 64, 64 }, mug = { 64, 384, 22, 22 }, won = { 64, 288, 22, 22 }, lost = { 86, 288, 22, 22 } }
local LIGHT = { 250, 233, 198 }       -- paper-light words on the rubric ribbon
-- the counts in the book's own won/lost inks (AD r5): BG.GOOD's green (ChronBattle) and the rubric
local WON, LOST = { 34, 80, 26 }, RUBRIC
local function Cell(t, r, flip, file)
    t:SetTexture(ART .. (file or "grudge-plate"))
    local x0, x1 = r[1] / 512, (r[1] + r[3]) / 512
    if flip then x0, x1 = x1, x0 end
    t:SetTexCoord(x0, x1, r[2] / 512, (r[2] + r[4]) / 512)
end

local function BuildPlate(E)
    local h = { beam = Book.Tex(E, "ARTWORK", 0), grudge = Book.Tex(E, "ARTWORK", 2), frame = Book.Tex(E, "ARTWORK", 3) }
    -- the ribbon in three pieces under the banners (ARTWORK 1), and the banners' contact shadows between them
    h.rib = { Book.Tex(E, "ARTWORK", -1), Book.Tex(E, "ARTWORK", -2), Book.Tex(E, "ARTWORK", -1) }
    h.ribShade, h.hole = {}, {}
    for k = 1, 2 do
        h.ribShade[k] = Book.Tex(E, "ARTWORK", 0) h.ribShade[k].bsoft = true
        h.hole[k] = E:CreateMaskTexture()
    end
    local over = CreateFrame("Frame", nil, E) over:SetAllPoints(E) over:SetFrameLevel(E:GetFrameLevel() + 2)
    h.over = over
    h.cap = Str(over, "gari", G.plate.capPx, INK)
    h.pans = {}
    for k = 1, 2 do
        h.pans[k] = { ban = Book.Tex(E, "ARTWORK", 1), knob = Book.Tex(E, "ARTWORK", 2),
            patch = Book.Tex(E, "ARTWORK", 2), rule = Book.Tex(E, "ARTWORK", 2),
            names = { Str(over, "friz", G.plate.namePx, INK), Str(over, "friz", G.plate.namePx, INK) },
            mark = Book.Tex(over, "ARTWORK", 1), count = Book.Bold(Str(over, "garb", G.plate.numPx, INK)) }
    end
    P.plate = h
end

local function BuildEntry(R)
    local E = CreateFrame("Frame", nil, R)
    E:SetAllPoints(R)
    P.entry = E
    P.tile = NewTile(E, E, Book.OX, Book.OY)
    P.titles = {}
    P.orn = Book.Ornament(E, G.RCX, G.orn.y, G.orn.half)
    P.who = Str(E, "gari", G.who.px, FADED2)
    BuildPlate(E)
    P.since = Kicker(E)
    P.acct = {}
    for i = 1, 2 do P.acct[i] = AcctRow(E, i == 2) end
    P.seenHit = CreateFrame("Button", nil, E)
    P.seenHit:SetScript("OnEnter", function(self)
        local e = P.page
        if e and e.mark and Live() then PersonTip(self, e.mark, e.class, Grudge.Get(e.mark)) end
    end)
    P.seenHit:SetScript("OnLeave", GameTooltip_Hide)
    Book.Hover.Row(P.seenHit, { click = false, pad = 6 })
    BuildNote(E)
    P.foes = {}
    P.foesMore = Str(E, "gari", 15, FADED2)

    local function Marked()
        local e = P.page
        if e and e.mark and Live() then return e.mark, Grudge.Get(e.mark) end
    end
    local function Ally() return P.page and P.page.ally end
    -- a typed name's side is a guess until you meet them: yours to correct
    P.move = P.foot:Button("Move to Alliance", function()
        local _, r = Marked()
        if r then
            r.side = Grudge.Own(r) and ns.faction.foe or Grudge.MySide()
            Grudge.Changed()
        end
    end, "right")
    P.way = P.foot:Button("Waypoint to last sighting", function()
        local full, r = Marked()
        local s = r and r.seen
        if s then Waypoint(s.z, s.x, s.y, "where you last saw " .. ns.DisplayName(full)) end
    end, "right")
    P.forgive = P.foot:Button("Forgive", function()
        local full = Marked()
        if full then StaticPopup_Show("WARPATH_GRUDGE_FORGIVE", ns.DisplayName(full), nil, full) end
    end, "right")
    -- a fight with one enemy: mark them from here
    P.markOne = P.foot:Button("Mark this name", function()
        local e = P.page
        if e and e.one and Live() then Grudge.Add(e.one, e.oneClass) end
    end, "right")
    P.hide = P.foot:Button("Hide kills", function()
        local p = Ally()
        if p then ns.Allies.Hide(p, not p.hide) Render() end
    end, "right", function(self)
        local p = Ally()
        Tip.Control(self, "ANCHOR_TOP", p and p.hide and "Show kills" or "Hide kills", "Whether their kills and deaths count in your Allies pages. Their marks stay on your map, and they aren't told.")
    end)
    P.whisper = P.foot:Button("Whisper", function()
        local e = P.page
        if e and e.ally then ns.Allies.WhisperTo(e.char and e.char.n or ns.Allies.NameOf(e.ally))
        elseif e and e.whisper then ns.Allies.WhisperTo(e.whisper) end
    end, "right")
    P.remove = P.foot:Button("Remove ally...", function() if Ally() then ns.Allies.AskRemove(Ally()) end end, "right")
    P.takeBack = P.foot:Button("Take back the request", function()
        if Ally() then ns.Allies.Remove(Ally()) Render() end
    end, "right")
end

local function BuildEmptyRight(R)
    local E = CreateFrame("Frame", nil, R)
    E:SetAllPoints(R)
    P.emptyR = E
    local e = G.empty
    P.kept = {}
    Lines(P.kept, E, e.rpx, { "When you've fought someone,", "the fight is kept here." }, G.RCX, e.right[1],
        e.right[2] - e.right[1])
    Book.Diamond(E, G.RCX, e.gem, 3, Book.GILT, Book.GILT_EDGE)
    Book.Rule(E, G.RCX - 50, G.RCX - 10, e.gem, RUBRIC, 0.5)
    Book.Rule(E, G.RCX + 10, G.RCX + 50, e.gem, RUBRIC, 0.5)
end

local LayRows, LayLines
-- The sheets lay out only what's in view, again at each scroll.
local function OnScroll(sheet, lay)
    local base = sheet.SetScroll
    sheet.SetScroll = function(self, px)
        self.scroll = math.max(0, math.min(px or 0, self:Range()))
        lay(self.scroll)
        base(self, self.scroll)
    end
end

-- A log per kind of page: its frame starts where that page's words end.
local function UseLog(geo)
    for k, b in pairs(P.logs) do b.F:SetShown(k == geo) end
    local b = P.logs[geo]
    if not b then
        local L, top = G.log, G.geo[geo].top
        b = { F = CreateFrame("Frame", nil, P.encF), lines = {} }
        b.F:SetAllPoints(P.encF)
        local w = { L.x[1] + L.inset, top + L.low, L.x[2] - L.inset, L.foot - L.inset }
        b.sheet = Book.Sheet(b.F, { L.x[1], top, L.x[2] - 1, L.foot - 1 }, w, { L.bar, w[2] + L.barIn, w[4] - L.barIn })
        b.sheet.step = L.line
        -- the frame's fitted foot and the window's inset above it, for sizing to the rows (G3)
        b.foot = { b.sheet.rect[4] + 1, b.sheet.rect[4] + 1 - b.sheet.win[4] }
        b.none = Str(b.F, "gari", 17, FADED2)
        OnScroll(b.sheet, function(s) if P.log == b.sheet then LayLines(s) end end)
        P.logs[geo] = b
    end
    P.log, P.lines, P.logFoot, P.logNone, P.logGeo = b.sheet, b.lines, b.foot, b.none, geo
    return b
end

local function LogHead(b, geo, text, sum, brief)
    local e, y = G.enc, G.geo[geo].enc
    if not b.head then b.head, b.sum = Book.SubHead(b.F, e.px), Str(b.F, "gari", e.spx, FADED2) end
    b.sum:SetShown(sum ~= nil)
    Set(b.sum, sum or "")
    if sum and brief and e.x0 + b.head:Set(text or "", e.x0, y) + 2 * e.gap + Wpx(b.sum) > e.x1 then Set(b.sum, brief) end
    if sum then Put(b.sum, e.x1, y, "r") end
    b.head:Set(text or "", e.x0, y, sum and e.x1 - Wpx(b.sum) - e.gap or e.x1)
    P.enc = text and b.head or nil
end

local function BuildRight(R)
    BuildEntry(R)
    BuildEmptyRight(R)
    local F = CreateFrame("Frame", nil, R)
    F:SetAllPoints(R)
    P.encF, P.logs = F, {}
    UseLog("total")
end

local function Build(book)
    local L = CreateFrame("Frame", nil, book)
    L:SetAllPoints(book)
    local R = CreateFrame("Frame", nil, book)
    R:SetAllPoints(book)
    P = { L = L, R = R, list = {}, logRows = {} }
    book.gr = P
    P.foot = Book.Footer(L)
    BuildLeft(L)
    BuildRight(R)
    OnScroll(P.lsheet, function(s) LayRows(s) end)
end

---------------------------------------------------------------------------
-- Left page: the list
---------------------------------------------------------------------------

local function ListRow(i)
    return Pooled(P.rows, i, function()
        local ch, ox, oy = P.lsheet.child, P.lsheet.win[1], P.lsheet.win[2]
        local r = CreateFrame("Button", nil, ch)
        r.wash = Book.Solid(r, "BACKGROUND", WASH, 0.14, 3)
        r.hair = { Book.Solid(r, "BORDER", RUBRIC, 0.7), Book.Solid(r, "BORDER", RUBRIC, 0.7) }
        r.tile = NewTile(r, ch, ox, oy)
        r.pic = Book.Tex(r, "ARTWORK", 3)
        -- over the tile's own layers
        local cf = CreateFrame("Frame", nil, r)
        cf:SetAllPoints(r)
        cf:SetFrameLevel(r:GetFrameLevel() + 3)
        r.crest = cf:CreateTexture(nil, "OVERLAY")
        r.crest:SetTexCoord(0, 0.62, 0, 0.62)
        r.dot = cf:CreateTexture(nil, "OVERLAY", nil, 1)      -- a friend: on or away, the game's own mark
        r.name = Str(r, "friz", 18, INK)
        r.level = Str(r, "friz", 14, Book.LEVEL2)
        r.sub = Str(r, "gari", 15, FADED2)
        r.kills = Book.Bold(Str(r, "garb", 19, WON))
        r.deaths = Book.Bold(Str(r, "garb", 19, RUBRIC))
        r.note = Str(r, "gari", 15, FADED2)
        r.rule = Book.Solid(r, "ARTWORK", FADED, 0.16)
        Book.Hover.Row(r, { on = function() return not r.chosen end, inset = 5 })
        r:SetScript("OnClick", function(self) Choose(self.index) end)
        local hit = CreateFrame("Button", nil, r)
        hit:SetPoint("TOPLEFT", r.name, "TOPLEFT")
        hit:SetPoint("BOTTOMRIGHT", r.name, "BOTTOMRIGHT")
        hit.under = r                              -- the row under the name stays lit
        hit:SetScript("OnEnter", function(self) if self.under then r:GetScript("OnEnter")(r) end if r.item and r.item.who and Live() then PersonTip(self, r.item.who, r.item.class, r.item.r, nil, r.item.chars) end end)
        hit:SetScript("OnLeave", function(self)
            GameTooltip_Hide()
            if self.under and not r:IsMouseOver() then r:GetScript("OnLeave")(r) end
        end)
        Book.Hover.Words(hit, r.name, { name = function() return r.item and Book.ClassInk(r.item.class) end })
        hit:SetScript("OnClick", function() Choose(r.index) end)
        r.hit = hit
        r.accept = Book.RowButton(r, function() if r.item and r.item.ask then ns.Allies.Accept(r.item.ally) Render() end end, ch, ox, oy)
        r.decline = Book.RowButton(r, function() if r.item and r.item.ask then ns.Allies.Decline(r.item.ally) Render() end end, ch, ox, oy)
        return r
    end)
end

-- Where each row and heading sits: a heading over each group, then its rows.
local function Measure(list)
    tops, heads = {}, {}
    local y, last = G.row.pad, nil
    for i, item in ipairs(list) do
        if item.head ~= last then
            heads[#heads + 1] = { y = y, text = item.head }
            y, last = y + G.group.h, item.head
        end
        tops[i] = y
        y = y + G.row.h
    end
    return y
end

local function SideCrest(tex, side)
    -- the book's own printed sigil (stylist round 1); the client's crest otherwise
    if Book.FX.crest and Book.IsSide(side) then Book.SetSigil(tex, side, "row") return end
    tex:SetTexture((ns.C.FACTION[side] or ns.C.FACTION.Neutral).crest)
    tex:SetTexCoord(0, 0.62, 0, 0.62)
end

local function LayHeads(scroll, h)
    local g, ch, ox, oy = G.group, P.lsheet.child, P.lsheet.win[1], P.lsheet.win[2]
    local n = 0
    for _, hd in ipairs(heads) do
        if hd.y + g.h > scroll - g.h and hd.y < scroll + h + g.h then
            n = n + 1
            local f = Pooled(P.heads, n, function()
                local f = CreateFrame("Frame", nil, ch)
                f.text = Str(f, "friz", g.px, RUBRIC)
                f.rule = Book.Solid(f, "ARTWORK", RUBRIC, 0.45)
                return f
            end)
            local top = oy + hd.y
            Book.Box(f, G.row.x0 - G.row.out, top, P.x1, top + g.h, ch, ox, oy)
            Set(f.text, hd.text)
            Put(f.text, g.x, top + g.ty, "l", ch, ox, oy)
            Book.Box(f.rule, g.x + Wpx(f.text) + 10, top + g.rule, P.x1, top + g.rule + 1, ch, ox, oy)
            f:Show()
        end
    end
    for j = n + 1, #P.heads do P.heads[j]:Hide() end
end

-- What stands at a row's right: a fight's score, or a friend's week.
local function LayTally(r, item, x, y)
    local ch, ox, oy = P.lsheet.child, P.lsheet.win[1], P.lsheet.win[2]
    local s = item.score
    r.kills:SetShown(s ~= nil)
    r.deaths:SetShown(s ~= nil)
    if s then
        Set(r.deaths, tostring(s[2]))
        Put(r.deaths, x - 1, y, "r", ch, ox, oy)
        Set(r.kills, s[1] .. FL.DASH)
        Put(r.kills, x - 1 - Wpx(r.deaths), y, "r", ch, ox, oy)
    end
    r.note:SetShown(item.note ~= nil)
    if item.note then Set(r.note, item.note) Put(r.note, x, y + G.row.sdy - G.row.ndy, "r", ch, ox, oy) end
end

-- A friend's second line: the class, then where they are or when they were
-- last on; without the class (the tile shows it) where the week's kills
-- leave no room for both.
local function FriendSub(r, item, room)
    local sub = item.sub or ""
    if not item.cls then return Set(r.sub, sub) end
    Set(r.sub, item.cls .. "  \194\183  " .. sub)
    if item.note and Wpx(r.sub) + 12 + Wpx(r.note) > room then Set(r.sub, FL.Cap(sub)) end
end

local function LayRow(r, i, item, n)
    local g, ch, ox, oy = G.row, P.lsheet.child, P.lsheet.win[1], P.lsheet.win[2]
    local top = oy + (tops[i] or g.pad)
    local x1 = P.x1
    r.index, r.item = i, item
    local w0, w1 = g.x0 - g.out, x1 + g.outR
    Book.Box(r, w0, top, w1, top + g.h, ch, ox, oy)
    r.chosen = i == view.pick
    Book.Box(r.wash, w0, top, w1, top + g.wash, ch, ox, oy)
    Book.Box(r.hair[1], w0, top, w1, top + 1, ch, ox, oy)
    Book.Box(r.hair[2], w0, top + g.wash - 1, w1, top + g.wash, ch, ox, oy)
    r.wash:SetShown(r.chosen)
    r.hair[1]:SetShown(r.chosen)
    r.hair[2]:SetShown(r.chosen)
    Book.Hover.Refresh(r)
    r.pic:SetShown(item.pic ~= nil)
    r.crest:SetShown(item.crest ~= nil)
    if item.pic then
        HideTile(r.tile)
        Cell(r.pic, GP.grudge)
        Book.Box(r.pic, g.x0, top + g.tdy - 2, g.x0 + g.pic, top + g.tdy - 2 + g.pic, ch, ox, oy)
    else
        SetTile(r.tile, item.r or item, g.x0 + 2, top + g.tdy, g.size)
    end
    if item.crest then
        local b = G.group.badge
        SideCrest(r.crest, item.crest)
        Book.Box(r.crest, g.x0 + b[1], top + g.tdy + b[2], g.x0 + b[1] + b[3], top + g.tdy + b[2] + b[3], ch, ox, oy)
    end
    r.dot:SetShown(item.friend ~= nil)
    if item.friend then
        local b = G.group.dot
        r.dot:SetTexture("Interface\\FriendsFrame\\StatusIcon-" .. (item.on and "Online" or "Offline"))
        Book.Box(r.dot, g.x0 + b[1], top + g.tdy + b[2], g.x0 + b[1] + b[3], top + g.tdy + b[2] + b[3], ch, ox, oy)
    end
    LayTally(r, item, x1, top + g.ndy)
    Set(r.name, item.name)
    -- someone away is in faded ink, as on the game's own friends list
    if item.friend and not item.on then Book.Color(r.name, FADED2) else Book.NameColor(r.name, item.class) end
    Put(r.name, g.name, top + g.ndy, "l", ch, ox, oy)
    r.hit:SetShown(item.who ~= nil)
    Set(r.level, item.lv and (item.lv == -1 and "??" or tostring(item.lv)) or "")
    Put(r.level, g.name + Wpx(r.name) + g.gap, top + g.ndy, "l", ch, ox, oy)
    if item.friend then FriendSub(r, item, x1 - g.name) else Set(r.sub, item.sub or "") end
    Book.Color(r.sub, item.on and WON or FADED2)
    Put(r.sub, g.name, top + g.sdy, "l", ch, ox, oy)
    if item.ask then
        local x = r.decline:Set("Decline", x1, top + g.sdy)
        r.accept:Set("Accept", x - Book.ARTS.rowButton.gap, top + g.sdy)
    else
        r.accept:Hide()
        r.decline:Hide()
    end
    Book.Box(r.rule, g.name, top + g.rdy, x1, top + g.rdy + 1, ch, ox, oy)
    r.rule:SetShown(i < n)
    r:Show()
end

-- The rows in view at this scroll, and the ribbon on the chosen one.
function LayRows(scroll)
    local list, g, s = P.list, G.row, P.lsheet
    s:Clear()
    local h, k = s:Height(), 0
    for i, item in ipairs(list) do
        local top = tops[i]
        if top + g.h > scroll - g.h and top < scroll + h + g.h then
            k = k + 1
            local r = ListRow(k)
            LayRow(r, i, item, #list)
            s:Add(r, top, top + g.h)
        end
    end
    for j = k + 1, #P.rows do P.rows[j]:Hide() end
    LayHeads(scroll, h)
    P.ribbon:Begin(P.listF, Book.OX, Book.OY)
    local y = s.win[2] + (tops[view.pick] or g.pad) - scroll
    local rb = G.ribbon
    if list[view.pick] and y + rb.dy0 >= s.win[2] and y < s.win[4] - rb.low then
        Ribbon(P.ribbon, rb.x, y + rb.dy0, y + rb.dy1)
    end
    P.ribbon:End()
    P.ribbonY = y
end

-- The frame as tall as the rows (to the most it may be), and under a short
-- list the how-to with an ornament (grud.py left(fit=True)).
local function LayList(list)
    local l, g, s = G.list, G.row, P.lsheet
    P.list = list
    local bot = math.min(l.max, l.top + l.head + Measure(list) - g.pad + l.foot)
    s.print:Set(l.x0, l.top, l.x1, bot)
    s.rect = { l.x0, l.top, l.x1 - 1, bot - 1 }
    s:Repaint()
    s.win[4] = bot - l.winFoot
    Book.Box(s.frame, s.win[1], s.win[2], s.win[3], s.win[4])
    P.listBot = bot
    local content = Measure(list) + g.tail
    P.x1 = content > s.win[4] - s.win[2] and g.x1 - g.over or g.x1
    s:SetContent(content)
    local h = G.howto
    local short = bot < h.room
    local lines = short and Wrap("gari", h.px, FL.HowTo(VIEW), h.w) or {}
    Lines(P.howto, P.listF, h.px, lines, G.CX, bot + h.dy, h.lh)
    if short and P.howtoAt ~= bot then
        P.howtoOrn:Hide()
        P.howtoOrn = CreateFrame("Frame", nil, P.listF)
        P.howtoOrn:SetAllPoints(P.listF)
        Book.Tailpiece(P.howtoOrn, G.CX, bot + h.dy + h.orn)
        P.howtoAt = bot
    end
    -- 3.9.0: the tailpiece (dress.tga) only where it ends inside the page's safe rect; a list just short
    -- enough for the how-to can leave no room under it (BookSafe, real characters)
    local tail = Book.ARTS.dress.tail
    P.howtoOrn:SetShown(short and bot + h.dy + h.orn - 5 + tail.h <= Book.SAFE.L[4])
end

---------------------------------------------------------------------------
-- Left page: nothing to list
---------------------------------------------------------------------------

local function LayEmpty()
    local e = G.empty
    Set(P.holds, VIEW == FL.FOES and FL.Me() .. " has fought nobody yet." or "No friends here yet.")
    Put(P.holds, G.CX, e.line, "m", P.emptyL)
    Lines(P.emptyHow, P.emptyL, e.hpx, Wrap("gari", e.hpx, FL.HowTo(VIEW), e.hw), G.CX, e.howto, e.hlh)
end

---------------------------------------------------------------------------
-- Right page: the chosen row's page (FL.Page)
---------------------------------------------------------------------------

local function Title(px)
    return Pooled(P.titles, px, function() return Book.GiltTitle(P.entry, px) end)
end

-- The name's size: 31 down to 25 until it fits (Claude's call).
local function TitleSize(name, bare)
    local n = G.name
    local px = n.px
    -- the gilt initial's box is about 12 px wider than the capital it stands for
    local extra = (Book.FX.gilt and not bare) and 10 or 0
    while px > n.min and Book.Measure("morph", px, name) * 1.05 + extra > n.fit do px = px - 1 end
    return px
end
Page.TitleSize = TitleSize

-- A mark's account: two rows on dotted leaders, between the scales and the note.
local function LayAccount(e)
    local a = G.acct
    local y = a.y - a.lh
    for i = 1, 2 do
        local o, row = P.acct[i], e.acct and e.acct[i]
        Set(o.label, row and Book.InkWords(row[1]) or "")
        Book.HoverInked(o.label)
        Set(o.value, row and row[2] or "")
        o.dots:Begin(P.entry)
        if row then
            y = y + a.lh
            local italic = i == 2
            Put(o.label, a.x0, y, "l")
            Put(o.value, italic and a.x1 or a.x1 - 1, y, "r")
            local vw = Wpx(o.value) + (italic and 0 or 1)
            o.dots:Dots(a.x0 + Wpx(o.label) + 10 - 4, a.x1 - vw - 10 + 4, y, italic and 0.5 or 0.75)
        end
        o.dots:End()
    end
    P.seenHit:SetShown(e.acct ~= nil)
    if e.acct then Book.Box(P.seenHit, a.x0, y - 18, a.x1, y + 5) end
end

-- A banner's name in at most two lines, never smaller: whole if it fits, else the name over its realm
-- ("Savage" / "Druiduser"); a realm too wide for the patch is left off (the page title carries it), and a
-- single name too wide for the patch breaks over two lines with a hyphen ("Holy-" / "stream").
-- consonant pairs that open a syllable together: a banner name's hyphen never splits them
local ONSET = {}
for p in ("bl br ch ck cl cr dr fl fr gh gl gr kn ph pl pr qu sc sh sk sl sm sn sp st sw th tr tw wh wr"):gmatch("%a+") do ONSET[p] = true end
local function BannerName(text)
    local g = G.plate
    local function Fits(s) return Book.Measure("friz", g.namePx, s) <= g.nameW end
    if Fits(text) then return { text } end
    local lines = Wrap("friz", g.namePx, text, g.nameW)
    if #lines == 2 and Fits(lines[1]) and Fits(lines[2]) then return lines end
    local first = text:match("^%S+") or text
    if Fits(first) then return { first } end
    -- a hyphen where a reader would break it (Wreck- / less, Holy- / stream, not Wreckles- / s): between two
    -- consonants that don't start a syllable together, or after a vowel before a consonant; then the most
    -- even. At least 2 letters each side, never inside a UTF-8 character. A name no break fits (twelve W's)
    -- takes the most even break and runs onto the patch's border rather than shrink.
    local function V(c) return c and c:find("^[aeiouyAEIOUY]") ~= nil end
    local function C(c) return c and c:find("^%a") ~= nil and not V(c) end
    local best, bestS, even, evenW
    for i = 2, #first - 2 do
        local b = first:byte(i + 1)
        if not (b >= 0x80 and b < 0xC0) then
            local head, tail = first:sub(1, i) .. "-", first:sub(i + 1)
            local wh, wt = Book.Measure("friz", g.namePx, head), Book.Measure("friz", g.namePx, tail)
            local c1, c2 = first:sub(i, i), first:sub(i + 1, i + 1)
            -- between two consonants best, then after a vowel (not before a w or x, which close it), then anywhere
            local tier = (C(c1) and C(c2) and not ONSET[(c1 .. c2):lower()]) and 0
                or (V(c1) and C(c2) and not c2:find("^[wxWX]")) and 4 or 30
            local score = tier + 0.3 * math.abs(wh - wt)
            if wh <= g.nameW and wt <= g.nameW and (not bestS or score < bestS) then best, bestS = { head, tail }, score end
            if not evenW or math.max(wh, wt) < evenW then even, evenW = { head, tail }, math.max(wh, wt) end
        end
    end
    return best or even or { first }
end
Page.BannerName = BannerName

-- The score ribbon under the device: its band sized to the caption (10 px clear inside each end), a tail
-- that meets a banner tucked behind it with the edge's contact shadow (style guide 6a); the band itself keeps
-- ribClear px from a banner's cloth, nudged toward the high side (at most ribNudge px off the axis) if it must.
local function LayRibbon(h, g, cx, a, own)
    local band = math.ceil(Wpx(h.cap) + 2 * g.ribPad)
    local r0, r1 = g.ribbon, g.ribbon + g.ribH
    local edge, meet = {}, {}
    for k = 1, 2 do
        local s = k == 1 and -1 or 1
        local x = math.floor(cx + s * g.arm * math.cos(a) + 0.5)
        local top = math.floor(g.pivot + s * g.arm * math.sin(a) + g.banDy + 0.5)
        edge[k] = { x = x, top = top, cloth = x - s * g.ribEdge, bot = top + g.banH - 2 }
        meet[k] = not own and edge[k].bot > r0 + 1     -- the banner hangs down beside the band's rows
    end
    local lo, hi = cx - g.ribNudge, cx + g.ribNudge
    if meet[1] then lo = math.max(lo, edge[1].cloth + g.ribClear + math.ceil(band / 2)) end
    if meet[2] then hi = math.min(hi, edge[2].cloth - g.ribClear - band + math.ceil(band / 2)) end
    local c = math.max(lo, math.min(hi, cx))
    if lo > hi then c = cx end                            -- no room either way (not with two-digit counts)
    local b0 = c - math.ceil(band / 2)
    local b1 = b0 + band
    h.ribX = c - cx
    local E, T, rb = g.ribEnd, g.ribTail, GP.ribbon
    local function Part(t, u, w, x0, x1)
        t:SetTexture(ART .. "grudge-plate")
        t:SetTexCoord((rb[1] + u) / 512, (rb[1] + u + w) / 512, rb[2] / 512, (rb[2] + rb[4]) / 512)
        Book.Box(t, x0, r0, x1, r1)
    end
    local mid, pm = band - 2 * (E - T), rb[3] - 2 * E    -- the middle: cropped from the art's centre, stretched past it
    Part(h.rib[1], 0, E, b0 - T, b0 - T + E)
    -- (it runs 1 px under each end, on a lower sublevel, so no seam shows)
    if mid <= pm then Part(h.rib[2], E - 1 + (pm - mid) / 2, mid + 2, b0 - T + E - 1, b1 + T - E + 1)
    else Part(h.rib[2], E, pm, b0 - T + E - 1, b1 + T - E + 1) end
    Part(h.rib[3], rb[3] - E, E, b1 + T - E, b1 + T)
    Put(h.cap, (b0 + b1) / 2, g.caption, "m")
    for k = 1, 2 do
        local t, sh, m, e = h.rib[k == 1 and 1 or 3], h.ribShade[k], h.hole[k], edge[k]
        t:RemoveMaskTexture(m)
        local tip = k == 1 and b0 - T or b1 + T
        local tucks = meet[k] and e.top + g.banH > r0 + 8 and (k == 1 and tip < e.cloth or k == 2 and tip > e.cloth)
        sh:SetShown(tucks and true or false)
        if tucks then
            -- the mask: opaque but for the banner's cloth, laid over the banner's own box
            local w0, w1 = e.x - 53, e.x + 53
            m:SetTexture(ART .. "grudge-banners", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
            local u0, u1 = HOLE[1] / 512, (HOLE[1] + HOLE[3]) / 512
            if k == 1 then u0, u1 = u1, u0 end
            m:SetTexCoord(u0, u1, HOLE[2] / 512, (HOLE[2] + HOLE[4]) / 512)
            if k == 1 then Book.Box(m, w0, e.top, w1 + HOLE[5], e.top + HOLE[4])
            else Book.Box(m, w0 - HOLE[5], e.top, w1, e.top + HOLE[4]) end
            t:AddMaskTexture(m)
            -- the contact shadow: the ribbon's silhouette in ink, from the cloth's edge to 7 px out, as far down
            -- as the banner's side runs
            local inner = e.cloth + (k == 1 and -1 or 1)      -- the cloth's outline (axis +- 49) casts it
            local sx0 = k == 1 and inner or inner - g.shadow
            local cell0 = k == 1 and (sx0 - (b0 - T)) or (rb[3] - E + sx0 - (b1 + T - E))
            local yb = math.min(r1, e.bot)
            local si = GP.ribsil
            sh:SetTexture(ART .. "grudge-plate")
            sh:SetTexCoord((si[1] + cell0) / 512, (si[1] + cell0 + g.shadow) / 512, si[2] / 512, (si[2] + yb - r0) / 512)
            Book.Box(sh, sx0, r0, sx0 + g.shadow, yb)
            local ink, f = { 10 / 255, 3 / 255, 0 }, g.shadowA
            local near, far = CreateColor(ink[1], ink[2], ink[3], f), CreateColor(ink[1], ink[2], ink[3], 0)
            if k == 1 then sh:SetGradient("HORIZONTAL", near, far) else sh:SetGradient("HORIZONTAL", far, near) end
        end
    end
    for i = 1, 3 do h.rib[i]:SetShown(true) end
end

-- The scales: your banner on the left, theirs on the right, each hung from its end of the beam; the beam
-- tips toward the side with more kills (Joe, r3: a little less, so the banners can be longer).
local function LayPlate(e)
    local g, h, cx = G.plate, P.plate, G.RCX
    local own, lead = e.own, e.lead or 0                 -- lead > 0: they lead, the right end hangs
    if own then lead = 0 end
    local n = math.min(3, math.abs(lead))
    local deg = math.min(g.cap, n * g.step)
    local sgn = lead > 0 and 1 or lead < 0 and -1 or 0
    local a = math.rad(deg) * sgn                         -- right end down when > 0 (screen y down)
    h.deg = deg * sgn
    Cell(h.beam, { 0, 128 * n, 300, 128 }, sgn < 0, "grudge-beam")
    Book.Box(h.beam, cx - 150, g.pivot - 64, cx + 150, g.pivot + 64)
    Cell(h.frame, own and GP.bare or GP.frame)        -- your own side: no beam, so no post for it
    Book.Box(h.frame, cx - 80, g.cy - 80, cx + 80, g.cy + 80)
    Cell(h.grudge, e.mugs and GP.mugs or GP.grudge)       -- the grudge mark for every foe (Joe, r2), the mugs for allies
    Book.Box(h.grudge, cx - 32, g.cy - 32, cx + 32, g.cy + 32)
    Set(h.cap, e.cap) Book.Color(h.cap, LIGHT)
    LayRibbon(h, g, cx, a, own)
    -- each banner in its side's own colour, or the house rubric and ink where a side is unknown or both are one
    local mine, theirs = Book.Reader() or Grudge.MySide(), e.right and e.right.side or ns.faction.foe
    local split = SIDE_CELL[mine] and SIDE_CELL[theirs] and (mine ~= theirs or e.geo == "ally")
    local _, myClass = UnitClass("player")
    local side = {}
    for k, w in ipairs({ e.left or {}, e.right or {} }) do
        local class = w.class or w.me and type(myClass) == "string" and myClass or nil
        side[k] = { name = w.name or "", class = class, n = w.n or 0, ink = w.lost and LOST or WON, mark = w.lost and GP.lost or GP.won,
            side = split and (k == 1 and mine or theirs) or nil, cell = split and SIDE_CELL[k == 1 and mine or theirs] or k == 1 and SIDE_CELL.rubric or SIDE_CELL.ink,
            who = (w.me or w.key) and class and Book.WhoIs(w.me and w.name or ns.DisplayName(w.key):match("^%S+"), class, { key = w.key and (Grudge.Key(w.key) or w.key) }) or nil }
    end
    for k, sd in ipairs(side) do
        local o, s = h.pans[k], k == 1 and -1 or 1
        local x = cx + s * g.arm * math.cos(a)
        local y = g.pivot + s * g.arm * math.sin(a)
        local top = math.floor(y + g.banDy + 0.5)
        x = math.floor(x + 0.5)
        Cell(o.ban, { sd.cell * g.banW, 0, g.banW, g.banH }, false, "grudge-banners")
        Book.Box(o.ban, x - g.banW / 2, top, x + g.banW / 2, top + g.banH)
        Cell(o.knob, { 336 + 16 * sd.cell, 0, 14, 14 })
        Book.Box(o.knob, x - 7, math.floor(y + 0.5) - 7, x + 7, math.floor(y + 0.5) + 7)
        -- the name on its patch, stitched onto the head panel, in the game's bright class colour with a thin
        -- dark shadow (r6; style guide 1c: class inks don't read on red/blue cloth), paper-light if unknown;
        -- the patch grows to two lines for a long name, centred in the panel either way
        local lines = BannerName(sd.name)
        local ph = g.patchH[#lines]
        Cell(o.patch, { g.patchStep * sd.cell, #lines == 1 and 160 or 200, g.patchW + 4, ph + 4 }, false, "grudge-banners")
        local py = top + g.mid - ph / 2
        Book.Box(o.patch, x - g.patchW / 2 - 1, py - 1, x + g.patchW / 2 + 3, py + ph + 3)
        local cr0 = Book.GameColor(sd.class)
        for j = 1, 2 do
            local fs = o.names[j]
            fs:SetShown(not own and lines[j] ~= nil)
            if lines[j] then
                Set(fs, lines[j])
                local cr, cg, cb = Book.GameColor(sd.class)
                if cr then fs:SetTextColor(cr, cg, cb) else Book.Color(fs, LIGHT) end
                Book.Shadow(fs)
                Put(fs, x, top + g.nameDy + (#lines == 1 and g.mid or g.name2[j]), "m")
            end
            -- a name in class ink can be hovered (style guide 1c): each of its lines, the realm's too
            Book.HoverName(fs, (lines[j] and cr0 ~= nil) and sd.who or nil)
        end
        -- one device on the banner's axis: the mark over the numeral, a ruled line each side of the mark,
        -- set in the cloth between the panel and the swallowtail (the numeral 12 px over the notch's apex)
        Set(o.count, tostring(sd.n))
        Book.Color(o.count, sd.n == 0 and FADED or sd.ink)
        local base = top + g.count
        local my = base - g.numCap - g.markGap - g.mark
        Cell(o.mark, sd.mark)
        Book.Box(o.mark, x - g.mark / 2, my, x + g.mark / 2, my + g.mark)
        Cell(o.rule, GP.rule)
        Book.Box(o.rule, x - g.ruleW / 2, my + g.mark / 2 - 4, x + g.ruleW / 2, my + g.mark / 2 + 4)
        Put(o.count, x, base, "m")
        o.ban:SetShown(not own) o.knob:SetShown(not own) o.mark:SetShown(not own) o.count:SetShown(not own)
        o.patch:SetShown(not own)
        o.rule:SetShown(not own)
    end
    h.beam:SetShown(not own)
end

-- Your words in ink and quotes; else what Warpath tells, faded. On a mark, a click writes over it.
local function LayNote(e)
    local n, most = G.note, G.geo[e.geo].lines
    PlaceNote(G.geo[e.geo].note)
    local editing = P.noteBox:IsShown()
    local noted = (e.note or "") ~= ""
    local told = noted and ("\226\128\156" .. e.note .. "\226\128\157") or e.prose
    local has = told ~= nil
    local lines = has and Wrap("gari", n.px, told, n.x1 - n.text) or {}
    if #lines > most and e.prose2 and not noted then lines = Wrap("gari", n.px, e.prose2, n.x1 - n.text) end
    if #lines > most then      -- too long: the last line ends "...", the tooltip has a note whole (Claude's call)
        local words = {}
        for w in table.concat(lines, " ", most):gmatch("%S+") do words[#words + 1] = w end
        repeat
            words[#words] = nil
            lines[most] = table.concat(words, " ") .. "..."
        until #words <= 1 or Book.Measure("gari", n.px, lines[most]) <= n.x1 - n.text
        for k = most + 1, #lines do lines[k] = nil end
    end
    for k = 1, 2 do
        local fs = P.noteText[k]
        Set(fs, lines[k] or "")
        Put(fs, n.text, P.noteY + (k - 1) * n.lh, "l")
        Book.Color(fs, noted and INK or FADED2)
        fs:SetShown(lines[k] ~= nil and not editing)
        P.noteRules[k]:SetShown(k <= most and (e.mark ~= nil or lines[k] ~= nil))
    end
    P.noteHint:SetShown(not has and e.mark ~= nil and not editing)
    P.noteHit:SetShown(e.mark ~= nil)
    if Live() then P.noteHit:Enable() else P.noteHit:Disable() end
end

-- A fight's enemies: a skull for one who got the better of you, a sword for
-- one who fell, the name, and how it stands.
local function LayFoes(e)
    local f, list = G.foes, e.foes or {}
    local most = #list > f.most and f.most - 1 or #list
    for i = 1, math.max(most, #P.foes) do
        local o = Pooled(P.foes, i, function()
            return { mark = Book.Tex(P.entry, "ARTWORK", 1), name = Str(P.entry, "friz", f.px, INK), score = Str(P.entry, "friz", f.px - 1, INK) }
        end)
        local w = i <= most and list[i] or nil
        o.mark:SetShown(w ~= nil) o.name:SetShown(w ~= nil) o.score:SetShown(w ~= nil)
        if w then
            local x, y = f.x + (i - 1) % 2 * f.col, f.y + math.floor((i - 1) / 2) * f.lh
            Cell(o.mark, w.k > 0 and w.k >= w.d and GP.won or GP.lost)
            Book.Box(o.mark, x - 1, y - 14, x + 17, y + 4)
            Set(o.name, ns.DisplayName(w.full))
            if Wpx(o.name) > f.room then Set(o.name, First(w.full)) end
            Book.NameColor(o.name, w.class)
            Put(o.name, x + f.name, y, "l")
            Set(o.score, w.k .. FL.DASH .. w.d)
            Book.Color(o.score, w.d > w.k and RUBRIC or WON)
            Put(o.score, x + f.name + Wpx(o.name) + 7, y, "l")
        end
        Book.HoverName(o.name, w and Book.WhoIs(ns.DisplayName(w.full), w.class,
            { key = Grudge.Key(w.full) or w.full, level = w.lv and w.lv > 0 and w.lv or nil, race = w.ra, guild = w.gu }) or nil)
    end
    local more = #list - most
    P.foesMore:SetShown(more > 0)
    if more > 0 then
        Set(P.foesMore, "and " .. FL.Num(more) .. " more")
        Put(P.foesMore, f.x + (most % 2) * f.col + f.name, f.y + math.floor(most / 2) * f.lh, "l")
    end
end

local function LayEntry(e)
    P.page = e
    local tile = e.class ~= nil
    local bare = tile or e.bare or false
    local px = TitleSize(e.title, bare)
    for size, caps in pairs(P.titles) do if size ~= px then caps:SetShown(false) end end
    local t, n = Title(px), G.name
    -- 3.9.0 (axis 793): a long name with its class tile in front would push the tile past the right page's safe
    -- edge (its frame sits 4 px outside x); the name then moves right just enough to keep the tile inside
    -- a one-side page's initial takes the side's ground (style guide 6k); with a class tile the tile is the
    -- title's mark, so no initial
    local opt = { bare = bare }
    local w = t:Set(e.title, G.RCX, n.y, e.side, nil, opt)
    if tile and G.RCX - w / 2 - n.tile < Book.SAFE.R[1] + 4 then
        w = t:Set(e.title, Book.SAFE.R[1] + 4 + n.tile + math.ceil(w / 2), n.y, e.side, nil, opt)
    end
    P.title, P.titlePx = t, px
    P.tile.blind:Hide()
    if tile then
        local r = e.mark and Grudge.Get(e.mark)
        P.tile.known:Set(r and SettledLately(r) and "gold" or "red", e.class, math.max(Book.SAFE.R[1] + 4, math.floor(G.RCX - w / 2 - n.tile)),
            n.y + n.tdy, n.size)
    else
        P.tile.known:Hide()        -- nothing known: no tile, the name leads
    end
    Set(P.who, Book.InkWords(e.who or ""))
    Put(P.who, G.RCX, G.who.y, "m")
    Book.HoverInked(P.who)
    SetKicker(P.since, e.kick or "", G.RCX, G.since.y, G.since.rule)
    -- Horde and Alliance flavour: the page is about one side
    Book.OrnamentSide(P.orn, e.side, G.orn.pennant, true, G.orn.top)   -- the Alliance fleurs drop toward the who line: their tight span
    LayPlate(e)
    LayAccount(e)
    LayNote(e)
    LayFoes(e)
end

---------------------------------------------------------------------------
-- Right page: the log
---------------------------------------------------------------------------

local VERB = { g = { "Marked ", "" }, a = { "", " marked for killing you" }, s = { "", " sighted" },
    k = { "", "" }, d = { "Fell to ", "" }, p = { "", " joined you" }, ["k?"] = { "Slew someone unseen", "" }, ["d?"] = { "Fell to someone unseen", "" },
    side = { "Fought beside ", "" }, mg = { "Mug to ", "" }, mr = { "Mug from ", "" }, dg = { "", "" }, fr = { "", "" } }
Page.VERB = VERB

local function LogLine(i)
    return Pooled(P.lines, i, function()
        local ch, ox, oy = P.log.child, P.log.win[1], P.log.win[2]
        local l = CreateFrame("Frame", nil, ch)
        l.band = Book.Band(l, ch, ox, oy, BAND_COL, BAND_A)
        l.rule = Book.Solid(l, "ARTWORK", FADED, 0.22)
        l.glyph = NewSpans(l, "ARTWORK", 1)
        l.pic = Book.Tex(l, "ARTWORK", 2)
        l.dia = Book.Diamond(l, 0, 0, 4, Book.GILT, Book.GILT_EDGE, "ARTWORK", ch, ox, oy)
        l.day = Str(l, "gari", 15, FADED2)
        l.time = Str(l, "gari", 15, FADED2)
        l.slew = Book.Caps(l, "morph", 15, RUBRIC, { ratio = 0.74, track = 0.6, shadow = SHADOW })
        l.pre = Str(l, "friz", 16, INK)
        l.name = Str(l, "friz", 16, INK)
        l.post = Str(l, "friz", 16, INK)
        l.zone = Str(l, "gari", 15, FADED2)
        l.kills = Book.Bold(Str(l, "garb", 18, WON))
        l.deaths = Book.Bold(Str(l, "garb", 18, RUBRIC))
        local hit = CreateFrame("Button", nil, l)
        hit:SetPoint("TOPLEFT", l.name, "TOPLEFT")
        hit:SetPoint("BOTTOMRIGHT", l.name, "BOTTOMRIGHT")
        hit:SetScript("OnEnter", function(self)
            local e = l.e
            if e and e.full and Live() then PersonTip(self, e.full, e.class, Grudge.Get(e.full), e.k == "d") end
        end)
        hit:SetScript("OnLeave", GameTooltip_Hide)
        hit:SetScript("OnClick", function()
            -- to the row about them, where the list has one
            local e = l.e
            for k, it in ipairs(e and e.full and view.grudges or {}) do
                if k ~= view.pick and (it.kind == "person" or it.kind == "ally" or it.kind == "mark") and ns.Fights.Norm(it.who) == ns.Fights.Norm(e.full) then
                    Choose(k, true)
                    return
                end
            end
        end)
        Book.Hover.Words(hit, nil, { name = function() return l.e and Book.ClassInk(l.e.class) end })
        l.hit = hit
        return l
    end)
end

-- A line's small picture: a blade or a skull for a fight, a mug, a dungeon's gate.
local function LinePic(l, e, y)
    local L, ch, ox, oy = G.log, P.log.child, P.log.win[1], P.log.win[2]
    local cell = e.k == "fr" and (e.kills >= e.deaths and GP.won or GP.lost) or e.k == "side" and GP.won or (e.k == "mg" or e.k == "mr") and GP.mug or nil
    l.pic:SetShown(cell ~= nil or e.k == "dg")
    if cell then Cell(l.pic, cell)
    elseif e.k == "dg" then l.pic:SetTexture(ART .. "deed-gate") l.pic:SetTexCoord(0, 1, 0, 1)
    else return end
    local h = (e.k == "dg" and L.gate or L.pic) / 2
    Book.Box(l.pic, L.glyph - h, y + L.gdy - h, L.glyph + h, y + L.gdy + h, ch, ox, oy)
end

-- The log's names: whole in a fight's and a mark's log, the first alone where a line says more.
local SHORTER = { fr = true, dg = true, side = true, mg = true, mr = true }

local function LayLine(l, row)
    local L = G.log
    local ch, ox, oy = P.log.child, P.log.win[1], P.log.win[2]
    local e, y, b = row.e, row.y, L.band
    l.e, l.row = e, row
    Book.Box(l, P.log.win[1], y + b[3], P.log.win[3], y + b[4], ch, ox, oy)
    if e.k == "k" and P.page.mark then l.band:Set(b[1], b[2], y + b[3], y + b[4], true, true) else l.band:Hide() end
    Book.Box(l.rule, L.x0, y + L.rule, L.x1, y + L.rule + 1, ch, ox, oy)
    l.rule:SetShown(row.ruled or false)
    Set(l.day, row.day or "")
    Put(l.day, L.x0, y, "l", ch, ox, oy)
    l.glyph:Begin(ch, ox, oy)
    Glyph(l.glyph, e.k == "d?" and "d" or e.k, L.glyph, y + L.gdy)
    l.glyph:End()
    Book.MoveDiamond(l.dia, L.glyph, y + L.gdy)
    Book.ShowDiamond(l.dia, e.k == "k" or e.k == "k?")
    LinePic(l, e, y)
    Set(l.time, Clock(e.t))
    Put(l.time, L.time, y, "l", ch, ox, oy)
    local x = L.text
    if e.k == "k" then
        x = x + l.slew:Set("slew", x, y, "l", ch, ox, oy) + L.slewGap
        l.slew:SetShown(true)
    else
        l.slew:Set("", x, y, "l", ch, ox, oy)
    end
    local verb, fr = VERB[e.k] or { "", "" }, e.k == "fr"
    local whom, pre = e.full, fr and not e.full and FL.Place(e.z) or verb[1]
    if e.k == "dg" then
        -- a long dungeon's name gives up its "The", then who it was with, to stay clear of the bar
        local place, who = tostring(e.name), First(e.full or "")
        local function Fits() return x + Book.Measure("friz", 16, place .. " with " .. who) <= L.x1 end
        if not Fits() then place = place:gsub("^The ", "") end
        if whom and Fits() then pre = place .. " with " else whom, pre = nil, tostring(e.name) end
    end
    Set(l.pre, pre)
    Put(l.pre, x, y, "l", ch, ox, oy)
    x = x + Wpx(l.pre)
    Set(l.name, whom and (SHORTER[e.k] and First(whom) or ns.DisplayName(whom)) or "")
    Book.NameColor(l.name, e.class)
    Put(l.name, x, y, "l", ch, ox, oy)
    l.hit:SetShown(whom ~= nil)
    x = x + Wpx(l.name)
    Set(l.post, verb[2])
    Put(l.post, x, y, "l", ch, ox, oy)
    x = x + Wpx(l.post)
    l.kills:SetShown(fr)
    l.deaths:SetShown(fr)
    if fr then
        Set(l.deaths, tostring(e.deaths))
        Put(l.deaths, L.x1 - 1, y, "r", ch, ox, oy)
        Set(l.kills, e.kills .. FL.DASH)
        Put(l.kills, L.x1 - 1 - Wpx(l.deaths), y, "r", ch, ox, oy)
        Set(l.zone, e.right or FitZone(FL.Place(e.z), L.x1 - Wpx(l.deaths) - Wpx(l.kills) - 2 * L.gap - x))
        Put(l.zone, x + L.gap, y, "l", ch, ox, oy)
    else
        -- the right column: where it happened, or a few words on a mug or a dungeon
        local room, right = L.x1 - x - 12, e.right
        if right then right = Book.Measure("gari", 15, right) <= room and right or ""
        elseif e.k == "g" or e.k == "a" then right = ""
        else right = FitZone(Zone(e.z), room) end
        Set(l.zone, right)
        Put(l.zone, L.x1, y, "r", ch, ox, oy)
    end
    l:Show()
end

function LayLines(scroll)
    local s, top0 = P.log, P.log.win[2]
    s:Clear()
    local h, nl = s:Height(), 0
    for _, row in ipairs(P.logRows) do
        local a, b = row.y - 17 - top0, row.y + 6 - top0
        if b > scroll - 30 and a < scroll + h + 30 then
            nl = nl + 1
            local l = LogLine(nl)
            LayLine(l, row)
            s:Add(l, a, b)
        end
    end
    for j = nl + 1, #P.lines do P.lines[j]:Hide() end
end

-- The sheet as tall as its rows (test13 G3), at most to its frame's foot.
local function LayLog(e, key)
    local b = UseLog(e.geo)
    local s, ev = P.log, e.rows or {}
    LogHead(b, e.geo, e.logHead, e.shared, e.shared2)
    b.F:SetShown(e.logHead ~= nil)
    local rows, content = LogRows(ev, s.win[2])
    P.logRows = rows
    local none = #ev == 0 and e.logHead and (e.none or "Nothing yet.") or nil
    P.logNone:SetShown(none ~= nil)
    if none then content = G.log.line + G.log.tail end
    local max, inset = P.logFoot[1], P.logFoot[2]
    -- (never under the printed frame's own least height, G.geo)
    local bot = math.min(max, math.max(s.win[2] + content + inset, s.rect[2] + G.log.least))
    s.print:Set(s.rect[1], s.rect[2], s.rect[3] + 1, bot)
    s.rect[4] = bot - 1
    s.win[4] = bot - inset
    Book.Box(s.frame, s.win[1], s.win[2], s.win[3], s.win[4])
    s:Repaint()
    if none then Set(P.logNone, none) Put(P.logNone, G.RCX, math.floor((s.rect[2] + bot) / 2) + 6, "m") end
    if key ~= P.logFor then s.scroll, P.logFor = 0, key end     -- a new page's log opens at its newest
    s:SetContent(content)
end
Page.LayLog = LayLog

---------------------------------------------------------------------------
-- Rendering
---------------------------------------------------------------------------

-- The chosen row stays chosen by its key while the list changes; when it goes
-- (a mark forgiven, an ally removed), the one after it is chosen. A view opens
-- on its start (FL.Start).
local function ResolvePick(list)
    if P.pickKey then
        for i, it in ipairs(list) do if it.full == P.pickKey then view.pick = i return end end
        local at
        for i, k in ipairs(P.order or {}) do if k == P.pickKey then at = i end end
        for j = (at or math.huge) + 1, #(P.order or {}) do
            for i, it in ipairs(list) do if it.full == P.order[j] then view.pick = i return end end
        end
    end
    view.pick = P.pickKey and math.max(1, math.min(view.pick or 1, #list)) or FL.Start(list)
end

-- The footer: each button under the page it acts on, only where it applies.
local function LayFoot(e)
    local r = e and e.mark and Grudge.Get(e.mark)
    P.inscribe:SetShown(VIEW == FL.FOES)
    P.add:SetShown(VIEW == FL.FRIENDS)
    -- Waypoint needs a sighting; without one its place holds the side's correction
    P.way:SetShown(r ~= nil and r.seen ~= nil)
    P.move:SetShown(r ~= nil and r.seen == nil)
    if r then P.move:SetText("Move to " .. tostring(Grudge.Own(r) and ns.faction.foe or Grudge.MySide() or ns.faction.foe)) end
    P.forgive:SetShown(r ~= nil)
    P.markOne:SetShown(e ~= nil and e.one ~= nil and Live() and not Grudge.Get(e.one))
    local p = e and e.ally
    P.hide:SetShown(p ~= nil and p.st == "ok")
    P.hide:SetText(p and p.hide and "Show kills" or "Hide kills")
    P.whisper:SetShown(p ~= nil or e ~= nil and e.whisper ~= nil)
    P.remove:SetShown(p ~= nil and p.st == "ok")
    P.takeBack:SetShown(p ~= nil and p.st == "asked")
    if Live() then P.inscribe:Enable() else P.inscribe:Disable() end
    P.foot:Lay()
end

function Render()
    if not P then return end
    if view.preview then VIEW = FL.FOES
    elseif not VIEW then VIEW = FL.Opening() AskOnline() end
    local list = FL.Rows(VIEW, view.preview)
    view.grudges = list
    ResolvePick(list)
    local item = list[view.pick]
    local opening = P.pickKey == nil
    P.pickKey, P.item = item and item.full, item
    P.order = {}
    for i, it in ipairs(list) do P.order[i] = it.full end
    local book = Chron.book
    book.left.number:SetText("")
    book.right.number:SetText("")
    local empty = item == nil
    LaySwitch()
    P.listF:SetShown(not empty)
    P.emptyL:SetShown(empty)
    P.entry:SetShown(not empty)
    P.encF:SetShown(not empty)
    P.emptyR:SetShown(empty and VIEW == FL.FOES)
    P.page = nil
    if empty then
        P.list = {}
        LayEmpty()
    else
        LayList(list)
        if opening and view.pick > 1 then        -- where it opens is in view
            ScrollTo(view.pick)
            P.lsheet:SetScroll(P.lsheet.scroll)
        end
        local e = FL.Page(item)
        LayEntry(e)
        LayLog(e, item.full)
    end
    LayFoot(P.page)
end

Chron.pages.grudges = {
    Build = Build,
    Render = function() Render() end,
    Open = function() VIEW = nil if P then P.pickKey, P.order = nil, nil end end,
    Reset = function()
        if not P then return end
        P.lsheet.scroll, P.log.scroll = 0, 0
        if P.noteBox:IsShown() then P.noteBox.cancel = true P.noteBox:ClearFocus() P.noteBox:Hide() end
    end,
    -- the top bookmark: where the view opens
    First = function()
        VIEW = nil
        if not P then return end
        P.pickKey, P.order = nil, nil
        P.lsheet.scroll, P.log.scroll = 0, 0
    end,
}

-- The roster or the game's friends list answered: draw Friends again, once
-- the roster itself is read (Events.lua).
local ev, waiting = CreateFrame("Frame"), false
ev:SetScript("OnEvent", function()
    if waiting or VIEW ~= FL.FRIENDS or view.section ~= "grudges" then return end
    waiting = true
    C_Timer.After(0.1, function()
        waiting = false
        if VIEW == FL.FRIENDS and view.section == "grudges" and Chron.book and Chron.book:IsShown() then Chron.Render() end
    end)
end)
for _, e in ipairs({ "GUILD_ROSTER_UPDATE", "FRIENDLIST_UPDATE" }) do
    if ev.RegisterEvent then pcall(ev.RegisterEvent, ev, e) end
end

function Page.Frames() return P end

-- Which view is up, and showing another (1 Foes, 2 Friends).
function Page.View() return VIEW end
Page.ShowView = ShowView
