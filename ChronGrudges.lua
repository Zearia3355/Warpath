-- Warpath: the chronicle's Grudges tab (3.8.5)
-- 3.8.5-test7 (review 2, the approved combined_grudges mock-up; Joe,
-- 2026-11-28): the grudges in a printed frame as tall as their rows, the
-- chosen one's ribbon and band, a how-to under a short list (left); the
-- chosen foe's name as the page title, the account on dotted leaders, the
-- note on ruled lines with a quill, then every grudge's encounters merged in
-- a second printed frame, the day in a gutter, the chosen one's lines washed
-- (right). With no grudge held: the printed banner, one line and the how-to
-- (left), and what the right page will keep.
--
-- Every position is the mock's (review2/pages/grud.py), in render px on the
-- 1092x748 design canvas, pulled inside the kit's safe rects (Book.SAFE,
-- Book.FRAME); GEOMETRY below is that table, and docs/design/
-- chronicle-grudges.md carries it. Names are shown only through
-- ns.DisplayName; the saved keys are never changed here.
local ADDON, ns = ...
local MapName, UISound, Waypoint = ns.MapName, ns.UISound, ns.Waypoint
local Grudge = ns.Grudge
local Book, Chron = ns.Book, ns.Chron
local view = Chron.view
local Put, Set, Str, Wpx = Book.Put, Book.Set, Book.Str, Book.Wpx
local INK, FADED, FADED2, RUBRIC, SHADOW = Book.INK, Book.FADED, Book.FADED2, Book.RUBRIC, Book.SHADOW

local cfg, myName
ns.OnBind(function() cfg, myName = ns.cfg, ns.myName end)

local Page = {}
ns.ChronGrudges = Page

-- The mock's geometry (render px; y are baselines unless named top).
-- Frames are half-open { x0, y0, x1, y1 }; windows likewise.
local G = {
    CX = 299, RCX = 793,
    -- the page-top rule (Book.TOP, test13 A1): the title on 134, all below it 14 px lower
    head = { y = Book.TOP.title, px = 25, orn = Book.TOP.title + 13, half = 110 },
    kicker = { y = 172, px = 12, track = 1.2, rule = 18, gap = 12, dy = -4, empty = 40 },
    -- the list's frame: from y 176, as tall as its rows (24 head + 46 a row
    -- + 34 foot), at most to 652; the window 11 px in, from y 206 to 12 px
    -- above the frame's foot; the bar's groove at x 480
    list = { x0 = 96, x1 = 502, top = 190, max = 652, head = 24, foot = 34, win = 220, inset = 11, winFoot = 12,
        bar = 480, barIn = 16 },
    legend = { y = 214, px = 14 },
    row = { h = 46, pad = 3, tail = 10, x0 = 108, x1 = 474, over = 6, tdy = 9, size = 26, name = 146, ndy = 22,
        gap = 10, sdy = 39, side = 6, rdy = 45, wash = 44, out = 6, outR = 4 },   -- gap 10 (was 6): a name and its level keep the spacing rules' 4 px at game widths
    -- group headings: a crest and a name over a rule; the crest on a tile's corner
    group = { h = 26, x = 108, crest = 22, text = 136, px = 15, ty = 17, rule = 12, badge = { 17, 13, 18 } },
    -- the Alliance / Horde switch, clear of "Inscribe a name..."
    switch = 366,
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
    note = { x0 = 616, x1 = 981, y = 504, lh = 22, rule = 4, rx = 640, text = 644, px = 17, quill = 24 },
    -- (build: the log's printed frame is at least its 9-slice's 80 px, so it starts at 574 to end by 654, inside
    -- the page's safe foot; Encounters moves up with it)
    enc = { y = 554, px = 21, orn = 13, half = 90 },
    log = { frame = { 590, 574, 995, 654 }, win = { 601, 583, 984, 643 }, bar = 973, barIn = 16,
        x0 = 612, x1 = 962, line = 23, pad = 3, tail = 18, time = 664, glyph = 712, gdy = -5, text = 724,
        slewGap = 5, band = { 606, 966, -17, 6 }, rule = -19 },
    empty = { emblem = { 299, 272 }, line = 380, px = 18, howto = 412, hpx = 17, hlh = 21, hw = 358,
        right = { 300, 324 }, rpx = 19, gem = 348 },
}
Page.GEOMETRY = G

local WASH = { 70, 50, 44 }            -- the chosen wash: 14% toward it (hover 7%)
local BAND_COL, BAND_A = { 206, 152, 70 }, 95 / 255   -- the calm paper's gilt (pbase.honour_band)
local NOTE_RULE = { 120, 84, 44 }
local ALLIANCE = { 28, 58, 132 }       -- the Alliance's heading; the Horde's is RUBRIC
local NEAR = 3600                      -- a sighting under an hour old: the sub-line in rubric
local WEEK = 7 * 86400

---------------------------------------------------------------------------
-- Words
---------------------------------------------------------------------------

local function Cap(s) return (s:gsub("^%l", string.upper)) end

local function Times(n) return n == 1 and "once" or n == 2 and "twice" or (ns.NumberWord(n) .. " times") end

local function Me()
    local me = ns.DisplayName and ns.DisplayName(myName or "") or myName
    return (me and me:match("^%S+")) or "You"
end

-- "Nov 19"
local function ShortDate(t)
    local d = date("*t", t)
    return ns.MonthName(d.month):sub(1, 3) .. " " .. d.day
end

-- "Saturday, November 21"
local function LongDate(t)
    local d = date("*t", t)
    return ns.DayName(d.wday) .. ", " .. ns.MonthName(d.month) .. " " .. d.day
end

local function Clock(t) return date("%H:%M", t) end

-- "20 minutes ago", "an hour ago", "3 hours ago", "yesterday", "5 days ago"
local function AgoWords(t)
    local s = math.max(0, time() - t)
    if s < 3600 then return math.max(1, math.floor(s / 60)) .. " minutes ago" end
    if s < 86400 then return s >= 7200 and (math.floor(s / 3600) .. " hours ago") or "an hour ago" end
    local d = math.floor(s / 86400)
    return d == 1 and "yesterday" or (d .. " days ago")
end

local function Zone(z) return z and Cap(MapName(z) or "") or "" end

local function LastSeen(r)
    if Grudge.Own(r) then
        local met
        for _, e in ipairs(r.log or {}) do if e.k == "p" and (not met or e.t > met) then met = e.t end end
        if met and met >= (r.seen and r.seen.t or 0) then return "in your group " .. AgoWords(met) end
    end
    if r.seen then return Zone(r.seen.z) .. ", " .. AgoWords(r.seen.t) end
    return Book.Voice("seen", "unseen since ") .. ShortDate(r.added or time())
end
Page.LastSeen = LastSeen

local function WhoLine(r)
    local bits = {}
    if r.lv then bits[#bits + 1] = "Level " .. (r.lv == -1 and "??" or tostring(r.lv)) end
    if r.ra then bits[#bits + 1] = r.ra end
    if r.class then bits[#bits + 1] = ns.ClassName(r.class) end
    local s = #bits > 0 and table.concat(bits, " ") or "Class unknown"
    if r.gu then s = s .. "  \194\183  <" .. r.gu .. ">" end
    return s
end
Page.WhoLine = WhoLine

local function SettledLately(r)
    local now = time()
    for _, e in ipairs(r.log or {}) do
        if e.k == "k" and now - (e.t or 0) < WEEK then return true end
    end
    return false
end
Page.SettledLately = SettledLately

-- The how-to's last sentence follows the auto-grudge setting (offer, add, off).
local function HowTo(lead, own)
    if own then
        return lead .. " target a player on your side and click the skull on the war table, or inscribe a name below."
            .. " You'll be told when you see them."
    end
    local auto = cfg and cfg.grudge and cfg.grudge.auto or "offer"
    local s = Book.Voice("howMark", lead .. " mark an enemy with the skull on the war table, or set a name down below.")
    local again = (cfg and cfg.grudge and cfg.grudge.after or 1) > 1
    local who = Book.Voice(again and "howWhoAgain" or "howWho", again and " Whoever slays you again and again" or " Whoever slays you")
    if auto == "add" then return s .. who .. Book.Voice("howAdd", " is written in for you.") end
    if auto ~= "off" then return s .. who .. Book.Voice("howOffer", " is offered here.") end
    return s
end
Page.HowTo = HowTo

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
local SHORT = { ["Hillsbrad Foothills"] = "Hillsbrad", ["Eastern Plaguelands"] = "E. Plaguelands",
    ["Western Plaguelands"] = "W. Plaguelands", ["Stranglethorn Vale"] = "Stranglethorn",
    ["Arathi Highlands"] = "Arathi", ["Alterac Mountains"] = "Alterac", ["Dustwallow Marsh"] = "Dustwallow",
    ["The Hinterlands"] = "Hinterlands" }
local function FitZone(z, room)
    if z == "" or Book.Measure("gari", 15, z) <= room then return z end
    local s = SHORT[z]
    return s and Book.Measure("gari", 15, s) <= room and s or ""
end
Page.FitZone = FitZone

---------------------------------------------------------------------------
-- The data: the list, the global log
---------------------------------------------------------------------------

local Samples

-- Which side the page shows: false the enemy (and what's offered), true your own.
local ownSide = false
local tops, heads = {}, {}      -- each row's top in the list, and the group headings

-- The offers as list items: not grudges yet, so no history and no log.
local function OfferItems(list)
    for i, o in ipairs(Grudge.Offers()) do
        local info = { class = o.class, lv = o.lv, added = o.t, kills = 0, deaths = o.n or 1, settled = 0, log = {},
            side = ns.faction.foe }
        info.why = Grudge.Reason(o.full, info, o)
        table.insert(list, i, { full = o.full, r = info, offer = o })
    end
    return list
end

local function GrudgeList()
    if view.preview then ownSide = false return Samples(time()) end
    local list = {}
    for _, it in ipairs(Grudge.List()) do
        if Grudge.Own(it.r) == ownSide then list[#list + 1] = it end
    end
    table.sort(list, function(a, b)
        local ta = a.r.seen and a.r.seen.t or a.r.added or 0
        local tb = b.r.seen and b.r.seen.t or b.r.added or 0
        if ta ~= tb then return ta > tb end
        return a.full < b.full
    end)
    return ownSide and list or OfferItems(list)
end
Page.List = GrudgeList

-- The chosen foe's encounters, newest first (test13 G1: the page is about
-- one foe, so its log is too). A grudge whose log has no inscription (from
-- before the log, 3.5) gets one line, dated when it was added (Claude's call).
-- A death that made the grudge (its reason) and isn't in the log (an offer,
-- or a grudge taken from one before 3.9.0 logged it) gets its line too.
local function FoeLog(item)
    local ev = {}
    if not item then return ev end
    local r = item.r
    local has, fell = item.offer ~= nil, false     -- an offer isn't inscribed
    for j, e in ipairs(r.log or {}) do
        if e.k == "g" or e.k == "a" then has = true end
        if e.k == "d" then fell = true end
        ev[#ev + 1] = { t = e.t or 0, k = e.k, z = e.z, item = item, j = j }
    end
    local w = r.why
    if not fell and w and w.k == "kill" and w.t then
        ev[#ev + 1] = { t = w.t, k = "d", z = w.z, item = item, j = 0 }
    end
    if not has then
        ev[#ev + 1] = { t = r.added or 0, k = r.auto and "a" or "g", item = item, j = math.huge }
    end
    table.sort(ev, function(a, b)
        if a.t ~= b.t then return a.t > b.t end
        return a.j > b.j
    end)
    return ev
end
Page.FoeLog = FoeLog

-- The log as rows, one 23 px line each, with its baseline (render px,
-- unscrolled); the day ("Today", "Nov 21") sits in the gutter of a day's
-- first line, with a faint rule above it from the second day on. Returns
-- the rows and the content's height.
local function LogRows(ev)
    local L = G.log
    local rows, day, y = {}, nil, L.win[2] + L.pad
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
    return rows, #ev > 0 and (y + L.tail - L.win[2]) or 0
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

local P   -- the page's frames and pools, once built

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

local function Tip(owner, item, coords)
    if not (item and GameTooltip) then return end
    local r = item.r
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    local cr, cg, cb = 0.9, 0.9, 0.9
    if r.class then cr, cg, cb = ns.ClassColor(r.class) end
    GameTooltip:AddLine(ns.DisplayName(item.full), cr, cg, cb)
    GameTooltip:AddLine(WhoLine(r), 1, 1, 1)
    if not Grudge.Own(r) then GameTooltip:AddLine(("Slain %s \194\183 fell %s \194\183 settled %s"):format(Times(r.kills or 0), Times(r.deaths or 0),
        Times(r.settled or 0)), 1, 0.82, 0) end
    local seen = "Last seen: " .. LastSeen(r)
    if coords and r.seen and r.seen.x and r.seen.y then
        seen = seen .. (" (%.1f, %.1f)"):format(r.seen.x * 100, r.seen.y * 100)
    end
    GameTooltip:AddLine(seen, 0.8, 0.8, 0.8)
    local why = Grudge.Why(r)
    if r.note then GameTooltip:AddLine("\226\128\156" .. r.note .. "\226\128\157", 1, 1, 1, true) end
    if why then GameTooltip:AddLine(why, 0.8, 0.8, 0.8, true) end
    GameTooltip:Show()
end
Page.Tip = Tip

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

-- Another page opens a grudge here (the Ledger's foes, by saved key): the
-- page keeps its choice by key, so the key is what's set.
function Chron.OpenGrudge(key)
    view.section = "grudges"
    local r = Grudge.Get(key)
    if r then ownSide = Grudge.Own(r) end
    if P then P.pickKey = key end
    Chron.Render()
    for i, it in ipairs(view.grudges or {}) do
        if it.full == key then ScrollTo(i) Chron.Render() return end
    end
end

local function BuildLeft(L)
    local l, g = G.list, G.row
    -- a chapter opener: gold-leaf title (style guide 6k)
    P.head = Book.GiltHeading(L, "Grudges", G.CX, G.head.y, G.head.px, G.head.orn - G.head.y, G.head.half)
    P.kicker = Kicker(L)

    -- the list, in its frame (hidden with it when nothing is held)
    local F = CreateFrame("Frame", nil, L)
    F:SetAllPoints(L)
    P.listF = F
    P.lsheet = Book.Sheet(F, { l.x0, l.top, l.x1 - 1, l.max - 1 },
        { l.x0 + l.inset, l.win, l.x1 - l.inset, l.max - l.winFoot },
        { l.bar, l.win + l.barIn, l.max - l.winFoot - l.barIn })
    P.lsheet.step = g.h
    P.legend = Str(F, "gari", G.legend.px, FADED2)
    Set(P.legend, "slew \194\183 fell")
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

    -- no grudge held: the printed banner, one line, the how-to
    local E = CreateFrame("Frame", nil, L)
    E:SetAllPoints(L)
    P.emptyL = E
    P.banner = Book.Emblem(E, "banner")
    P.banner:Set(G.empty.emblem[1], G.empty.emblem[2])
    P.holds = Str(E, "friz", G.empty.px, INK)
    P.emptyHow = {}

    -- the footer row's buttons (Book.Footer): each under the page it acts on
    P.inscribe = P.foot:Button("Inscribe a name...",
        function() if not view.preview then StaticPopup_Show("WARPATH_GRUDGE_NAME") end end, "left")
    P.sides = P.foot:Switch(function(i)
        if view.preview then return end
        ownSide = i == 2
        P.pickKey, P.lsheet.scroll, P.log.scroll = nil, 0, 0
        view.pick = 1
        Book.Sound("view")
        Render()
    end, nil, 2, G.switch)
end

local function BuildNote(E)
    local n = G.note
    P.quill = NewSpans(E, "ARTWORK")
    P.quill:Begin(E)
    Quill(P.quill, n.x0 - 2, n.y + 7 - n.quill, n.quill)
    P.quill:End()
    P.noteRules = {}
    for k = 1, 2 do
        P.noteRules[k] = Book.Rule(E, n.rx, n.x1, n.y + n.rule + (k - 1) * n.lh, NOTE_RULE, 0.55)
    end
    P.noteText = {}
    for k = 1, 2 do P.noteText[k] = Str(E, "gari", n.px, INK) end
    P.noteHint = Str(E, "gari", n.px, FADED2)
    Set(P.noteHint, "Write a note about them...")
    Put(P.noteHint, n.text, n.y, "l")
    local hit = CreateFrame("Button", nil, E)
    Book.Box(hit, n.x0 - 4, n.y - 20, n.x1, n.y + n.lh + n.rule + 2)
    P.noteHit = hit
    Book.Hover.Row(hit, { on = function() return P.item ~= nil and not view.preview end })
    local box = CreateFrame("EditBox", nil, E)
    Book.Box(box, n.text, n.y - 18, n.x1, n.y + n.rule + 2)
    box:SetAutoFocus(false)
    box:SetMaxLetters(120)
    Book.Face(box, "gari", n.px)        -- a game font first; Garamond once it loads
    box:SetTextColor(Book.RGB(INK))
    box:SetJustifyH("LEFT")
    box:Hide()
    P.noteBox = box
    hit:SetScript("OnClick", function()
        if view.preview or not P.item then return end
        box.full, box.cancel = P.item.full, nil
        box:SetText(P.item.r.note or "")
        for k = 1, 2 do P.noteText[k]:Hide() end
        P.noteHint:Hide()
        box:Show()
        box:SetFocus()
    end)
    local function Done(self)
        if not self:IsShown() then return end
        if not self.cancel and self.full and not view.preview then Grudge.SetNote(self.full, self:GetText()) end
        self:Hide()
        Render()
    end
    box:SetScript("OnEnterPressed", function(self) self:ClearFocus() Done(self) end)
    box:SetScript("OnEscapePressed", function(self) self.cancel = true self:ClearFocus() Done(self) end)
    box:SetScript("OnEditFocusLost", Done)
end

-- An account row: label, leader dots, value (EB Garamond Bold ink; the
-- last-seen row's value italic).
local function AcctRow(E, italic)
    local a = { label = Str(E, "friz", 18, INK), dots = NewSpans(E, "ARTWORK") }
    a.value = italic and Str(E, "gari", 18, INK) or Book.Bold(Str(E, "garb", 21, INK))
    return a
end

-- grudge-plate.tga (512 x 512): the wreath, the score ribbon, the beam-end knobs, the device's rule, the
-- grudge mark, the two small marks. grudge-banners.tga: the side banners, 106 x 152 (Horde, Alliance, house
-- rubric, house ink), each with its name patch below: one line at (84 i, 160), two at (84 i, 200), the
-- patch + 4 px (patch at 1, 1). grudge-beam.tga: the beam at 0, 5, 10 and 12 degrees, right end down, 300 x 128 each,
-- the pivot at the cell's centre.
local ART = "Interface\\AddOns\\" .. ADDON .. "\\Art\\book\\"
local SIDE_CELL = { Horde = 0, Alliance = 1, rubric = 2, ink = 3 }
-- grudge-banners.tga also holds the tuck mask at (0, 256), 146 x 200: opaque but for the right-hand banner's cloth
-- (its box at cell x 40..146, rows 0..152), mirrored for the left banner.
local HOLE = { 0, 256, 146, 200, 40 }
local GP = { frame = { 0, 0, 160, 160 }, bare = { 160, 120, 160, 160 }, ribbon = { 160, 40, 210, 34 }, ribsil = { 160, 80, 210, 34 }, rule = { 336, 16, 64, 8 },
    grudge = { 0, 288, 64, 64 }, won = { 64, 288, 22, 22 }, lost = { 86, 288, 22, 22 } }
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
    for i = 1, 4 do P.acct[i] = AcctRow(E, i == 4) end
    P.seenHit = CreateFrame("Button", nil, E)
    P.seenHit:SetScript("OnEnter", function(self) if not view.preview then Tip(self, P.item, true) end end)
    P.seenHit:SetScript("OnLeave", GameTooltip_Hide)
    Book.Hover.Row(P.seenHit, { click = false, pad = 6 })
    BuildNote(E)

    -- a typed name's side is a guess until you meet them: yours to correct
    P.move = P.foot:Button("Move to Alliance", function()
        if P.item and not P.item.offer and not view.preview then
            local r = P.item.r
            r.side = Grudge.Own(r) and ns.faction.foe or Grudge.MySide()
            ownSide = Grudge.Own(r)
            Grudge.Changed()
        end
    end, "right")
    P.way = P.foot:Button("Waypoint to last sighting", function()
        local s = P.item and P.item.r.seen
        if s and not view.preview then Waypoint(s.z, s.x, s.y, "where you last saw " .. ns.DisplayName(P.item.full)) end
    end, "right")
    P.forgive = P.foot:Button("Forgive", function()
        if P.item and not view.preview then
            StaticPopup_Show("WARPATH_GRUDGE_FORGIVE", ns.DisplayName(P.item.full), nil, P.item.full)
        end
    end, "right")
end

local function BuildEmptyRight(R)
    local E = CreateFrame("Frame", nil, R)
    E:SetAllPoints(R)
    P.emptyR = E
    local e = G.empty
    P.kept = {}
    Lines(P.kept, E, e.rpx, { "When a name is set down,", "its account is kept here." }, G.RCX, e.right[1],
        e.right[2] - e.right[1])
    Book.Diamond(E, G.RCX, e.gem, 3, Book.GILT, Book.GILT_EDGE)
    Book.Rule(E, G.RCX - 50, G.RCX - 10, e.gem, RUBRIC, 0.5)
    Book.Rule(E, G.RCX + 10, G.RCX + 50, e.gem, RUBRIC, 0.5)
end

local function BuildRight(R)
    BuildEntry(R)
    BuildEmptyRight(R)
    local L = G.log
    local F = CreateFrame("Frame", nil, R)
    F:SetAllPoints(R)
    P.encF = F
    P.enc = Book.Heading(F, "Encounters", G.RCX, G.enc.y, G.enc.px, G.enc.orn, G.enc.half)
    local f, w = L.frame, L.win
    P.log = Book.Sheet(F, { f[1], f[2], f[3] - 1, f[4] - 1 }, w, { L.bar, w[2] + L.barIn, w[4] - L.barIn })
    P.log.step = L.line
    -- the frame's fitted foot and the window's inset above it, for sizing to the rows (G3)
    P.logFoot = { P.log.rect[4] + 1, P.log.rect[4] + 1 - P.log.win[4] }
    P.lines = {}
end

-- The sheets lay out only what's in view, again at each scroll.
local LayRows, LayLines
local function OnScroll(sheet, lay)
    local base = sheet.SetScroll
    sheet.SetScroll = function(self, px)
        self.scroll = math.max(0, math.min(px or 0, self:Range()))
        lay(self.scroll)
        base(self, self.scroll)
    end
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
    OnScroll(P.log, function(s) LayLines(s) end)
end

---------------------------------------------------------------------------
-- Left page: the list
---------------------------------------------------------------------------

local function ListRow(i)
    return Pooled(P.rows, i, function()
        local ch, ox, oy = P.lsheet.child, P.lsheet.win[1], P.lsheet.win[2]
        local r = CreateFrame("Button", nil, ch)
        r.band = Book.Band(r, ch, ox, oy, BAND_COL, BAND_A)
        r.wash = Book.Solid(r, "BACKGROUND", WASH, 0.14, 3)
        r.hair = { Book.Solid(r, "BORDER", RUBRIC, 0.7), Book.Solid(r, "BORDER", RUBRIC, 0.7) }
        r.tile = NewTile(r, ch, ox, oy)
        -- over the tile's own layers
        local cf = CreateFrame("Frame", nil, r)
        cf:SetAllPoints(r)
        cf:SetFrameLevel(r:GetFrameLevel() + 3)
        r.crest = cf:CreateTexture(nil, "OVERLAY")
        r.crest:SetTexCoord(0, 0.62, 0, 0.62)
        r.name = Str(r, "friz", 18, INK)
        r.level = Str(r, "friz", 14, Book.LEVEL2)
        r.sub = Str(r, "gari", 15, FADED2)
        r.kills = Book.Bold(Str(r, "garb", 19, INK))
        r.dot = Str(r, "gari", 17, FADED2)
        Set(r.dot, "\194\183")
        r.deaths = Book.Bold(Str(r, "garb", 19, RUBRIC))
        r.none = Str(r, "gari", 15, FADED2)
        Set(r.none, Book.Voice("owed", "still owed"))
        r.rule = Book.Solid(r, "ARTWORK", FADED, 0.16)
        Book.Hover.Row(r, { on = function() return not r.chosen end, inset = 5 })
        r:SetScript("OnClick", function(self) Choose(self.index) end)
        local hit = CreateFrame("Button", nil, r)
        hit:SetPoint("TOPLEFT", r.name, "TOPLEFT")
        hit:SetPoint("BOTTOMRIGHT", r.name, "BOTTOMRIGHT")
        hit.under = r                              -- the row under the name stays lit
        hit:SetScript("OnEnter", function(self) if self.under then r:GetScript("OnEnter")(r) end if not view.preview then Tip(self, r.item) end end)
        hit:SetScript("OnLeave", function(self)
            GameTooltip_Hide()
            if self.under and not r:IsMouseOver() then r:GetScript("OnLeave")(r) end
        end)
        Book.Hover.Words(hit, r.name, { name = function() return r.item and Book.ClassInk(r.item.r.class) end })
        hit:SetScript("OnClick", function() Choose(r.index) end)
        r.hit = hit
        r.hold = Book.RowButton(r, function()
            local it = r.item
            if it and it.offer and not view.preview then
                P.pickKey = it.full
                Grudge.Add(it.full, it.offer.class)
            end
        end, ch, ox, oy)
        r.letgo = Book.RowButton(r, function()
            local it = r.item
            if it and it.offer and not view.preview then Grudge.Decline(it.full) end
        end, ch, ox, oy)
        return r
    end)
end

-- Where each row and heading sits: a heading over each group, then its rows.
local function Measure(list)
    tops, heads = {}, {}
    local y, last = G.row.pad, nil
    for i, item in ipairs(list) do
        local kind = item.offer and "offer" or "held"
        if kind ~= last then
            heads[#heads + 1] = { y = y, offer = item.offer ~= nil }
            y, last = y + G.group.h, kind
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

local function LayHeads()
    local g, ch, ox, oy = G.group, P.lsheet.child, P.lsheet.win[1], P.lsheet.win[2]
    for j, hd in ipairs(heads) do
        local f = Pooled(P.heads, j, function()
            local f = CreateFrame("Frame", nil, ch)
            f.crest = f:CreateTexture(nil, "ARTWORK")
            f.crest:SetTexCoord(0, 0.62, 0, 0.62)
            f.text = Str(f, "friz", g.px, RUBRIC)
            f.rule = Book.Solid(f, "ARTWORK", RUBRIC, 0.45)
            return f
        end)
        local top = oy + hd.y
        Book.Box(f, G.row.x0 - G.row.out, top, P.x1, top + g.h, ch, ox, oy)
        local side = ownSide and Grudge.MySide() or ns.faction.foe
        local x = hd.offer and g.x or g.text
        f.crest:SetShown(not hd.offer)
        if not hd.offer then
            SideCrest(f.crest, side)
            Book.Box(f.crest, g.x, top + 1, g.x + g.crest, top + 1 + g.crest, ch, ox, oy)
        end
        Set(f.text, hd.offer and "Killed you lately. Hold a grudge?"
            or ("The " .. tostring(side) .. (ownSide and ", your own side" or "")))
        Book.Color(f.text, not hd.offer and side == "Alliance" and ALLIANCE or RUBRIC)
        Put(f.text, x, top + g.ty, "l", ch, ox, oy)
        Book.Box(f.rule, x + Wpx(f.text) + 10, top + g.rule, P.x1, top + g.rule + 1, ch, ox, oy)
        local ink = not hd.offer and Book.SideInk(side) or nil
        local cr, cg, cb = Book.RGB(ink or RUBRIC)
        f.rule:SetColorTexture(cr, cg, cb, ink and 0.6 or 0.45)
        f:Show()
    end
    for j = #heads + 1, #P.heads do P.heads[j]:Hide() end
end

-- An offer's line: where, and how often ("Burning Steppes, twice").
local function OfferLine(o)
    local n = o.n or 1
    local often = n == 1 and "" or n == 2 and "twice" or (n .. " times")
    local zone = Zone(o.z)
    return zone .. (zone ~= "" and often ~= "" and ", " or "") .. often
end

local function LayTally(r, rr, x, y)
    local ch, ox, oy = P.lsheet.child, P.lsheet.win[1], P.lsheet.win[2]
    local quiet = r.item.offer ~= nil or Grudge.Own(rr)      -- an offer has buttons; your own side no tally
    local blood = not quiet and (rr.kills or 0) + (rr.deaths or 0) > 0
    r.none:SetShown(not blood and not quiet)
    r.kills:SetShown(blood)
    r.deaths:SetShown(blood)
    r.dot:SetShown(blood)
    if not blood then
        Put(r.none, x, y, "r", ch, ox, oy)
        return
    end
    Set(r.deaths, tostring(rr.deaths or 0))
    Put(r.deaths, x - 1, y, "r", ch, ox, oy)
    x = x - Wpx(r.deaths) - 1 - G.row.side
    Put(r.dot, x, y, "r", ch, ox, oy)
    x = x - Wpx(r.dot) - G.row.side
    Set(r.kills, tostring(rr.kills or 0))
    Put(r.kills, x - 1, y, "r", ch, ox, oy)
end

local function LayRow(r, i, item, n)
    local g, ch, ox, oy = G.row, P.lsheet.child, P.lsheet.win[1], P.lsheet.win[2]
    local top = oy + (tops[i] or g.pad)
    local x1 = P.x1
    local rr = item.r
    r.index, r.item = i, item
    local w0, w1 = g.x0 - g.out, x1 + g.outR
    Book.Box(r, w0, top, w1, top + g.h, ch, ox, oy)
    local gilt, prev, nxt = P.gilt[i], P.gilt[i - 1], P.gilt[i + 1]
    if gilt then
        r.band:Set(w0, w1, prev and top - (g.h - g.wash) or top, top + g.wash, not prev, not nxt)
    else
        r.band:Hide()
    end
    r.chosen = i == view.pick
    Book.Box(r.wash, w0, top, w1, top + g.wash, ch, ox, oy)
    Book.Box(r.hair[1], w0, top, w1, top + 1, ch, ox, oy)
    Book.Box(r.hair[2], w0, top + g.wash - 1, w1, top + g.wash, ch, ox, oy)
    r.wash:SetShown(r.chosen)
    r.hair[1]:SetShown(r.chosen)
    r.hair[2]:SetShown(r.chosen)
    Book.Hover.Refresh(r)
    SetTile(r.tile, rr, g.x0 + 2, top + g.tdy, g.size)
    Set(r.name, ns.DisplayName(item.full))
    Book.NameColor(r.name, rr.class)
    Put(r.name, g.name, top + g.ndy, "l", ch, ox, oy)
    Set(r.level, rr.lv and (rr.lv == -1 and "??" or tostring(rr.lv)) or "")
    Put(r.level, g.name + Wpx(r.name) + g.gap, top + g.ndy, "l", ch, ox, oy)
    local b = G.group.badge
    SideCrest(r.crest, Grudge.Side(rr))
    Book.Box(r.crest, g.x0 + b[1], top + g.tdy + b[2], g.x0 + b[1] + b[3], top + g.tdy + b[2] + b[3], ch, ox, oy)
    Set(r.sub, item.offer and OfferLine(item.offer) or LastSeen(rr) .. (rr.auto and "  \194\183  added automatically" or ""))
    Book.Color(r.sub, rr.seen and time() - rr.seen.t < NEAR and RUBRIC or FADED2)
    Put(r.sub, g.name, top + g.sdy, "l", ch, ox, oy)
    LayTally(r, rr, x1, top + g.ndy)
    if item.offer then
        local x = r.letgo:Set("Let go", x1, top + g.sdy)
        r.hold:Set("Hold", x - Book.ARTS.rowButton.gap, top + g.sdy)
    else
        r.hold:Hide()
        r.letgo:Hide()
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
    LayHeads()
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
    P.gilt = {}
    for i, item in ipairs(list) do P.gilt[i] = SettledLately(item.r) end
    local bot = math.min(l.max, l.top + l.head + Measure(list) - g.pad + l.foot)
    s.print:Set(l.x0, l.top, l.x1, bot)
    s.rect = { l.x0, l.top, l.x1 - 1, bot - 1 }
    s.win[4] = bot - l.winFoot
    Book.Box(s.frame, s.win[1], s.win[2], s.win[3], s.win[4])
    P.listBot = bot
    local content = Measure(list) + g.tail
    P.x1 = content > s.win[4] - s.win[2] and g.x1 - g.over or g.x1
    Put(P.legend, P.x1, G.legend.y, "r")
    P.legend:SetShown(not ownSide)
    s:SetContent(content)
    local h = G.howto
    local short = bot < h.room
    local lines = short and Wrap("gari", h.px, HowTo("To hold a grudge,", ownSide), h.w) or {}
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
-- Left page: the heading's kicker, and the empty page
---------------------------------------------------------------------------

local function Summary(list)
    local now, week, n = time(), 0, 0
    for _, item in ipairs(list) do
        if not item.offer then n = n + 1 end
        for _, e in ipairs(item.r.log or {}) do
            if e.k == "k" and now - (e.t or 0) < WEEK then week = week + 1 end
        end
    end
    if n == 0 then return "No grudges held", week end
    local held = n == 1 and "One grudge" or (Cap(ns.NumberWord(n)) .. " grudges")
    if ownSide then return held .. " held on your own side", week end
    local sworn, paid = Book.Voice("gHeld", "held"), Book.Voice("gPaid", "settled")
    return held .. " " .. sworn .. "  \194\183  " .. (week == 0 and ("none " .. paid .. " this week") or (paid .. " " .. Times(week) .. " this week")), week
end
Page.Summary = Summary

local function LayEmpty()
    local e = G.empty
    Set(P.holds, Me() .. " holds no grudge" .. (ownSide and " on your own side." or "."))
    Put(P.holds, G.CX, e.line, "m", P.emptyL)
    Lines(P.emptyHow, P.emptyL, e.hpx, Wrap("gari", e.hpx, HowTo("To hold one,", ownSide), e.hw), G.CX, e.howto, e.hlh)
end

---------------------------------------------------------------------------
-- Right page: the chosen grudge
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

local function LayAccount(r)
    local a, me = G.acct, P.me
    local function V(n) return (n or 0) == 0 and "none" or tostring(n) end
    local rows = { false, false, { Book.Voice("settledRow", "Settled"), V(r.settled) },
        { "Last seen", (LastSeen(r):gsub("^unseen since", "not since"):gsub("^gone since", "not since"):gsub("^last seen ", "")) } }
    if Grudge.Own(r) then       -- nobody slays their own side: what you know of them instead
        local n = 0
        for _, e in ipairs(r.log or {}) do if e.k == "p" then n = n + 1 end end
        rows = { { "Joined your group", n == 0 and "never" or Times(n) }, false, false, { "Last seen", (LastSeen(r):gsub("^unseen since", "not since"):gsub("^gone since", "not since"):gsub("^last seen ", "")) } }
    end
    local y = a.y - a.lh
    for i = 1, 4 do
        local o, row = P.acct[i], rows[i]
        Set(o.label, row and Book.InkWords(row[1]) or "")
        Book.HoverInked(o.label)
        Set(o.value, row and row[2] or "")
        o.dots:Begin(P.entry)
        o.dots:End()
        if row then
        y = y + a.lh
        Put(o.label, a.x0, y, "l")
        Set(o.value, row[2])
        local italic = i == 4
        Put(o.value, italic and a.x1 or a.x1 - 1, y, "r")
        local vw = Wpx(o.value) + (italic and 0 or 1)
        o.dots:Begin(P.entry)
        o.dots:Dots(a.x0 + Wpx(o.label) + 10 - 4, a.x1 - vw - 10 + 4, y, italic and 0.5 or 0.75)
        o.dots:End()
        end
    end
    Book.Box(P.seenHit, a.x0, y - 18, a.x1, y + 5)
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
local function LayPlate(r, item)
    local g, h, cx = G.plate, P.plate, G.RCX
    local own = Grudge.Own(r)
    local kills, deaths = r.kills or 0, r.deaths or 0
    local lead = own and 0 or (deaths - kills)          -- > 0: they lead, the right end hangs
    local n = math.min(3, math.abs(lead))
    local deg = math.min(g.cap, n * g.step)
    local sgn = lead > 0 and 1 or lead < 0 and -1 or 0
    local a = math.rad(deg) * sgn                         -- right end down when > 0 (screen y down)
    h.deg = deg * sgn
    Cell(h.beam, { 0, 128 * n, 300, 128 }, sgn < 0, "grudge-beam")
    Book.Box(h.beam, cx - 150, g.pivot - 64, cx + 150, g.pivot + 64)
    Cell(h.frame, own and GP.bare or GP.frame)        -- your own side: no beam, so no post for it
    Book.Box(h.frame, cx - 80, g.cy - 80, cx + 80, g.cy + 80)
    Cell(h.grudge, GP.grudge)                             -- the grudge mark for every foe (Joe, r2)
    Book.Box(h.grudge, cx - 32, g.cy - 32, cx + 32, g.cy + 32)
    local score = " \194\183 " .. kills .. "\226\128\147" .. deaths
    local cap = own and "Your own side" or lead > 0 and "Blood owed" .. score or lead < 0 and "Avenged" .. score
        or kills == 0 and "No blood yet" or "Even" .. score
    Set(h.cap, cap) Book.Color(h.cap, LIGHT)
    LayRibbon(h, g, cx, a, own)
    -- whose side each banner is: the sides' own colours, or the house rubric and ink when both are one side
    local mine, theirs = Book.Reader() or Grudge.MySide(), Grudge.Side(r)
    local split = mine ~= theirs and SIDE_CELL[mine] and SIDE_CELL[theirs]
    local _, myClass = UnitClass("player")
    local side = {
        { name = Me(), class = myClass, ink = WON, side = split and mine, cell = split and SIDE_CELL[mine] or SIDE_CELL.rubric, n = kills, mark = GP.won,
            who = Book.WhoIs(Me(), myClass) },
        { name = ns.DisplayName(item.full), class = r.class, ink = LOST, side = split and theirs, cell = split and SIDE_CELL[theirs] or SIDE_CELL.ink,
            n = deaths, mark = GP.lost, who = r.class and Book.WhoIs((ns.DisplayName(item.full) or ""):match("^%S+") or item.full, r.class, { key = item.full }) } }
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

local function LayNote(r)
    local n = G.note
    local editing = P.noteBox:IsShown()
    local noted = (r.note or "") ~= ""
    -- your words in ink and quotes; else what Warpath knows, faded: click to write over it
    local told = noted and ("\226\128\156" .. r.note .. "\226\128\157") or Grudge.Why(r)
    local has = told ~= nil
    local lines = has and Wrap("gari", n.px, told, n.x1 - n.text) or {}
    if #lines > 2 then      -- a long note: the second line ends "...", the tooltip has it all (Claude's call)
        local words = {}
        for w in table.concat(lines, " ", 2):gmatch("%S+") do words[#words + 1] = w end
        repeat
            words[#words] = nil
            lines[2] = table.concat(words, " ") .. "..."
        until #words <= 1 or Book.Measure("gari", n.px, lines[2]) <= n.x1 - n.text
        lines[3] = nil
    end
    for k = 1, 2 do
        local fs = P.noteText[k]
        Set(fs, lines[k] or "")
        Put(fs, n.text, n.y + (k - 1) * n.lh, "l")
        Book.Color(fs, noted and INK or FADED2)
        fs:SetShown(lines[k] ~= nil and not editing)
    end
    P.noteHint:SetShown(not has and not editing)
    if view.preview then P.noteHit:Disable() else P.noteHit:Enable() end
end

local function LayEntry(item)
    local r = item.r
    P.item = item
    local name = ns.DisplayName(item.full)
    local px = TitleSize(name, r.class ~= nil)
    for size, caps in pairs(P.titles) do if size ~= px then caps:SetShown(false) end end
    local t = Title(px)
    local n = G.name
    -- 3.9.0 (axis 793): a long name with its class tile in front would push the tile past the right page's safe
    -- edge (its frame sits 4 px outside x); the name then moves right just enough to keep the tile inside (mockup keeper, BookSafe on p2)
    -- a one-side page's initial takes the side's ground (style guide 6k)
    -- (art director: with a class tile in front, the tile is the title's mark, so no initial)
    local ground = not item.offer and Grudge.Side(r) or nil
    local opt = { bare = r.class ~= nil }
    local w = t:Set(name, G.RCX, n.y, ground, nil, opt)
    if r.class and G.RCX - w / 2 - n.tile < Book.SAFE.R[1] + 4 then
        w = t:Set(name, Book.SAFE.R[1] + 4 + n.tile + math.ceil(w / 2), n.y, ground, nil, opt)
    end
    P.title, P.titlePx = t, px
    if r.class then
        P.tile.blind:Hide()
        P.tile.known:Set(SettledLately(r) and "gold" or "red", r.class, math.max(Book.SAFE.R[1] + 4, math.floor(G.RCX - w / 2 - n.tile)),
            n.y + n.tdy, n.size)
    else
        HideTile(P.tile)        -- nothing known: no tile, the name leads
    end
    Set(P.who, Book.InkWords(WhoLine(r)))
    Put(P.who, G.RCX, G.who.y, "m")
    Book.HoverInked(P.who)
    local offer = item.offer
    local heldWord = (not offer and not Grudge.Own(r)) and Book.Voice("held", "Held since ") or "Held since "
    SetKicker(P.since, offer and "Killed you lately" or heldWord .. LongDate(r.added or time()) .. (r.auto and ", added automatically" or ""),
        G.RCX, G.since.y, G.since.rule)
    -- Horde and Alliance flavour: the page is about one side
    local side = not offer and Grudge.Side(r) or nil
    Book.OrnamentSide(P.orn, side, G.orn.pennant, true, G.orn.top)   -- the Alliance fleurs drop toward the who line: their tight span
    local ink = side and Book.SideInk(side)
    Book.CapsColor(P.since.caps, ink or FADED)
    local cr, cg, cb = Book.RGB(ink or RUBRIC)
    for _, rr in ipairs(P.since.rules) do rr:SetColorTexture(cr, cg, cb, ink and 0.7 or 0.55) end
    LayPlate(r, item)
    LayAccount(r)
    LayNote(r)
    if r.seen and not view.preview then P.way:Enable() else P.way:Disable() end
    if view.preview or offer then P.forgive:Disable() else P.forgive:Enable() end
    if view.preview or offer then P.move:Disable() else P.move:Enable() end
    if offer then P.noteHit:Disable() end
end

---------------------------------------------------------------------------
-- Right page: the encounters
---------------------------------------------------------------------------

local VERB = { g = { "Inscribed ", "" }, a = { "", " added automatically" }, s = { "", " sighted" },
    k = { "", "" }, d = { "Fell to ", "" }, p = { "", " joined you" } }
Page.VERB = VERB

local function LogLine(i)
    return Pooled(P.lines, i, function()
        local ch, ox, oy = P.log.child, P.log.win[1], P.log.win[2]
        local l = CreateFrame("Frame", nil, ch)
        l.band = Book.Band(l, ch, ox, oy, BAND_COL, BAND_A)
        l.wash = Book.Solid(l, "BACKGROUND", WASH, 0.14, 3)
        l.hair = { Book.Solid(l, "BORDER", RUBRIC, 0.7), Book.Solid(l, "BORDER", RUBRIC, 0.7) }
        l.rule = Book.Solid(l, "ARTWORK", FADED, 0.22)
        l.glyph = NewSpans(l, "ARTWORK", 1)
        l.dia = Book.Diamond(l, 0, 0, 4, Book.GILT, Book.GILT_EDGE, "ARTWORK", ch, ox, oy)
        l.day = Str(l, "gari", 15, FADED2)
        l.time = Str(l, "gari", 15, FADED2)
        l.slew = Book.Caps(l, "morph", 15, RUBRIC, { ratio = 0.74, track = 0.6, shadow = SHADOW })
        l.pre = Str(l, "friz", 16, INK)
        l.name = Str(l, "friz", 16, INK)
        l.post = Str(l, "friz", 16, INK)
        l.zone = Str(l, "gari", 15, FADED2)
        local hit = CreateFrame("Button", nil, l)
        hit:SetPoint("TOPLEFT", l.name, "TOPLEFT")
        hit:SetPoint("BOTTOMRIGHT", l.name, "BOTTOMRIGHT")
        hit:SetScript("OnEnter", function(self) if not view.preview then Tip(self, l.e and l.e.item) end end)
        hit:SetScript("OnLeave", GameTooltip_Hide)
        hit:SetScript("OnClick", function()
            local item = l.e and l.e.item
            for k, it in ipairs(view.grudges) do if it == item then Choose(k, true) return end end
        end)
        Book.Hover.Words(hit, nil, { name = function() local it = l.e and l.e.item return it and Book.ClassInk(it.r.class) end })
        l.hit = hit
        return l
    end)
end

-- The right column: where it happened.
local function Right(e, x)
    -- (test13 G1: one foe's log; the account above holds the standing, so an
    -- inscription's line ends with its name)
    if e.k ~= "g" and e.k ~= "a" then return FitZone(Zone(e.z), G.log.x1 - x - 12) end
    return ""
end

local function LayLine(l, row)
    local L = G.log
    local ch, ox, oy = P.log.child, P.log.win[1], P.log.win[2]
    local e, y = row.e, row.y
    local item, b = e.item, L.band
    l.e, l.row = e, row
    Book.Box(l, P.log.win[1], y + b[3], P.log.win[3], y + b[4], ch, ox, oy)
    if e.k == "k" then l.band:Set(b[1], b[2], y + b[3], y + b[4], true, true) else l.band:Hide() end
    local chosen = false        -- every line is the chosen foe's (G1): no wash
    Book.Box(l.wash, b[1], y + b[3], b[2], y + b[4], ch, ox, oy)
    Book.Box(l.hair[1], b[1], y + b[3], b[2], y + b[3] + 1, ch, ox, oy)
    Book.Box(l.hair[2], b[1], y + b[4] - 1, b[2], y + b[4], ch, ox, oy)
    l.wash:SetShown(chosen)
    l.hair[1]:SetShown(chosen)
    l.hair[2]:SetShown(chosen)
    Book.Box(l.rule, L.x0, y + L.rule, L.x1, y + L.rule + 1, ch, ox, oy)
    l.rule:SetShown(row.ruled or false)
    Set(l.day, row.day or "")
    Put(l.day, L.x0, y, "l", ch, ox, oy)
    l.glyph:Begin(ch, ox, oy)
    Glyph(l.glyph, e.k, L.glyph, y + L.gdy)
    l.glyph:End()
    Book.MoveDiamond(l.dia, L.glyph, y + L.gdy)
    Book.ShowDiamond(l.dia, e.k == "k")
    Set(l.time, Clock(e.t))
    Put(l.time, L.time, y, "l", ch, ox, oy)
    local x = L.text
    if e.k == "k" then
        x = x + l.slew:Set("slew", x, y, "l", ch, ox, oy) + L.slewGap
        l.slew:SetShown(true)
    else
        l.slew:Set("", x, y, "l", ch, ox, oy)
    end
    local verb = VERB[e.k] or { "", "" }
    Set(l.pre, verb[1])
    Put(l.pre, x, y, "l", ch, ox, oy)
    x = x + Wpx(l.pre)
    Set(l.name, ns.DisplayName(item.full))
    Book.NameColor(l.name, item.r.class)
    Put(l.name, x, y, "l", ch, ox, oy)
    x = x + Wpx(l.name)
    Set(l.post, verb[2])
    Put(l.post, x, y, "l", ch, ox, oy)
    x = x + Wpx(l.post)
    Set(l.zone, Right(e, x))
    Put(l.zone, L.x1, y, "r", ch, ox, oy)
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
local function LayLog(item)
    local s = P.log
    local rows, content = LogRows(FoeLog(item))
    P.logRows = rows
    local max, inset = P.logFoot[1], P.logFoot[2]
    local bot = math.min(max, s.win[2] + content + inset)
    s.print:Set(s.rect[1], s.rect[2], s.rect[3] + 1, bot)
    s.rect[4] = bot - 1
    s.win[4] = bot - inset
    Book.Box(s.frame, s.win[1], s.win[2], s.win[3], s.win[4])
    s:Repaint()
    local key = item and item.full
    if key ~= P.logFor then s.scroll, P.logFor = 0, key end     -- a new foe's log opens at its newest
    s:SetContent(content)
end
Page.LayLog = LayLog

---------------------------------------------------------------------------
-- Rendering
---------------------------------------------------------------------------

-- The chosen grudge stays chosen by its key while the list re-sorts; when
-- it's forgiven, the one after it is chosen.
local function ResolvePick(list)
    if P.pickKey then
        for i, it in ipairs(list) do if it.full == P.pickKey then view.pick = i return end end
        local at
        for i, k in ipairs(P.order or {}) do if k == P.pickKey then at = i end end
        for j = (at or math.huge) + 1, #(P.order or {}) do
            for i, it in ipairs(list) do if it.full == P.order[j] then view.pick = i return end end
        end
    end
    view.pick = math.max(1, math.min(view.pick or 1, #list))
end

function Render()
    if not P then return end
    local list = GrudgeList()
    view.grudges = list
    ResolvePick(list)
    P.pickKey = list[view.pick] and list[view.pick].full
    P.order = {}
    for i, it in ipairs(list) do P.order[i] = it.full end
    P.me = Me()
    local book = Chron.book
    book.left.number:SetText("")
    book.right.number:SetText("")
    local empty = #list == 0
    SetKicker(P.kicker, (Summary(list)), G.CX, G.kicker.y, empty and G.kicker.empty or G.kicker.rule)
    P.listF:SetShown(not empty)
    P.emptyL:SetShown(empty)
    P.entry:SetShown(not empty)
    P.encF:SetShown(not empty)
    P.emptyR:SetShown(empty)
    P.item = list[view.pick]
    if empty then
        P.list = {}
        LayEmpty()
    else
        LayList(list)
        LayEntry(list[view.pick])
    end
    LayLog(P.item)
    if view.preview then P.inscribe:Disable() else P.inscribe:Enable() end
    P.way:SetShown(not empty)
    P.forgive:SetShown(not empty)
    -- Waypoint needs a sighting; without one its place holds the side's correction
    local seen = P.item and P.item.r.seen
    P.way:SetShown(not empty and (seen ~= nil or P.item.offer ~= nil))
    P.move:SetShown(not empty and not P.way:IsShown())
    P.move:SetText("Move to " .. (ownSide and ns.faction.foe or Grudge.MySide() or ns.faction.foe))
    P.sides.sides = Book.FX.tabs
    P.sides:Set({ ns.faction.foe, Grudge.MySide() or ns.faction.foe }, ownSide and 2 or 1)
    P.foot:Lay()
end

-- The side of the tab being read, while this page is open (not the preview):
-- where a typed name goes when the game can't tell its side (Joe, 2026-12-17).
function Grudge.TabSide()
    if not P or view.preview or not ns.Chronicle or ns.Chronicle.Shown() ~= "grudges" then return end
    return ownSide and Grudge.MySide() or ns.faction.foe
end

Chron.pages.grudges = {
    Build = Build,
    Render = function() Render() end,
    Open = function() if P then P.pickKey, P.order = nil, nil end end,
    Reset = function()
        if not P then return end
        P.lsheet.scroll, P.log.scroll = 0, 0
        if P.noteBox:IsShown() then P.noteBox.cancel = true P.noteBox:ClearFocus() P.noteBox:Hide() end
    end,
    -- the top bookmark: the list from its top, the first grudge picked
    First = function()
        view.pick = 1
        if not P then return end
        P.pickKey, P.order = nil, nil
        P.lsheet.scroll, P.log.scroll = 0, 0
    end,
}

function Page.Frames() return P end

---------------------------------------------------------------------------
-- The samples (the book's preview): the design's made-up busy list
-- (grudges/gdata.py BUSY), First Last names, times from now
---------------------------------------------------------------------------

local BUSY = {
    -- name, class, level, race, guild, kills, deaths, settled, added (days ago), seen {ago, zone}, note, auto, log
    { "Wreckless-Dawnmere", "ROGUE", 60, "Human", "Stormwind Guard", 3, 5, 3, 6, { 20 * 60, 1424 },
        "Camped me at the Tarren Mill flight master. Twice.", nil,
        { { 6 * 86400 + 7200, "d", 1424 }, { 6 * 86400 + 7140, "g" }, { 5 * 86400, "s", 1424 },
            { 5 * 86400 - 600, "d", 1424 }, { 4 * 86400, "k", 1416 }, { 3 * 86400 + 18000, "s", 1417 },
            { 3 * 86400 + 14400, "d", 1417 }, { 2 * 86400, "k", 1424 }, { 2 * 86400 - 1800, "d", 1424 },
            { 86400 + 10800, "s", 1424 }, { 86400 + 7200, "k", 1424 }, { 45 * 60, "d", 1424 }, { 20 * 60, "s", 1424 } } },
    { "Thornhelm-Ironjaw", "PALADIN", 60, "Dwarf", "Ironforge Vanguard", 2, 1, 2, 3, { 3 * 3600, 1423 }, nil, nil,
        { { 3 * 86400, "d", 1423 }, { 3 * 86400 - 60, "g" }, { 2 * 86400, "k", 1423 }, { 3 * 3600, "k", 1423 } } },
    { "Elowen-Starfall", "PRIEST", 58, "Night Elf", nil, 0, 3, 0, 2, { 86400 + 6 * 3600, 1440 }, nil, true,
        { { 2 * 86400, "a" }, { 86400 + 6 * 3600, "s", 1440 } } },
    { "Brask-Holloway", "WARRIOR", 60, "Human", "Lions of Lordaeron", 1, 2, 1, 9, { 2 * 86400, 1434 },
        "Always with a healer.", nil,
        { { 9 * 86400, "g" }, { 2 * 86400 + 3 * 3600, "d", 1434 }, { 2 * 86400 + 2 * 3600, "k", 1434 },
            { 2 * 86400, "s", 1434 }, { 8 * 86400, "d", 1434 } } },
    { "Mirielle-Cogsworth", "MAGE", 59, "Gnome", nil, 4, 0, 4, 12, { 3 * 86400, 1452 }, nil, nil,
        { { 12 * 86400, "g" }, { 3 * 86400, "s", 1452 }, { 11 * 86400, "k", 1452 } } },
    { "Corvane-Ashby", "WARLOCK", 60, "Human", "Shadowfall", 0, 2, 0, 4, { 4 * 86400, 1448 }, nil, nil,
        { { 4 * 86400 + 3600, "d", 1448 }, { 4 * 86400 + 3540, "g" }, { 4 * 86400, "d", 1448 } } },
    { "Hask-Stonebeard", "HUNTER", 57, "Dwarf", nil, 1, 1, 1, 10, { 5 * 86400, 1425 }, nil, nil, {} },
    { "Lyssa-Moonbrook", "DRUID", 60, "Night Elf", "Moonwardens", 0, 0, 0, 8, nil, nil, nil, {} },
    { "Tobren-Fizzlewick", "ROGUE", 55, "Gnome", nil, 2, 4, 2, 14, { 8 * 86400, 1445 }, nil, nil, {} },
    { "Aldric-Vale", "PALADIN", 60, "Human", "Stormwind Guard", 0, 1, 0, 15, { 9 * 86400, 1424 }, nil, nil, {} },
    { "Vexa-Thorne", "MAGE", 60, "Human", nil, 1, 0, 1, 16, nil, nil, nil, {} },
}

-- As saved records { full, r } (the design's order, which is the sort's).
function Samples(now)
    local out = {}
    for i, s in ipairs(BUSY) do
        local r = { class = s[2], lv = s[3], ra = s[4], gu = s[5], kills = s[6], deaths = s[7], settled = s[8],
            side = ns.faction.foe,
            added = now - s[9] * 86400, note = s[11], auto = s[12], log = {} }
        for j, e in ipairs(s[13]) do
            r.log[j] = { t = now - e[1], k = e[2], z = e[3] }
            if e[2] == "g" or e[2] == "a" then r.added = now - e[1] end
        end
        if s[10] then r.seen = { t = now - s[10][1], z = s[10][2], x = 0.5, y = 0.5 } end
        out[i] = { full = s[1], r = r }
    end
    return out
end
Page.Samples = Samples
