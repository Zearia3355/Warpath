-- Warpath: the chronicle's Warpath tab (3.8.5)
-- The book's front page, as docs/design/chronicle-warpath.md sets it. Left:
-- the kicker, the title and a one-paragraph welcome for a first install, an
-- update (the versions as figures) or a later visit, under a sunk initial;
-- a teaching picture of the world map with Warpath's marks, drawn with the
-- map's own looks (ns.MapLook) so the key can't drift from the map; the
-- key, the two how-to lines, the Guild sharing switch. Right: What's New,
-- every release newest first on one inset sheet that scrolls, new releases
-- flanked by gilt diamonds and a "read before" divider after an update.
--
-- Every position is the spec's, in render px (Book.X/Y convert), and the
-- spec's tables are GEOMETRY below, which a test checks the built page against.
local ADDON, ns = ...
local C = ns.C
local Book, Chron = ns.Book, ns.Chron
local view = Chron.view
local Put, Set, Str, Wpx, Measure = Book.Put, Book.Set, Book.Str, Book.Wpx, Book.Measure
local INK, FADED, RUBRIC, SHADOW = Book.INK, Book.FADED, Book.RUBRIC, Book.SHADOW

local db, gdb, cfg, myName
ns.OnBind(function() db, gdb, cfg, myName = ns.db, ns.gdb, ns.cfg, ns.myName end)

local Page = {}
ns.ChronWarpath = Page

-- The spec's geometry (render px on the 1092x748 design canvas; y are
-- baselines unless named top). Code and spec are compared by a test.
local G = {
    -- 3.8.5-test7 (review 2, wpt.py on book v4): everything inside
    -- Book.SAFE (left page x 81-502, right 590-1012, both to y 654)
    L0 = 96, LR = 502, CX = 299, R0 = 586, RR = 1017, RCX = 793,
    -- 3.9.0 (Joe, 2026-12-16: the current look on the Warpath page): the
    -- heading as every other page's (title 25 px on y 128, the kicker 30
    -- above it), which lifts the welcome 38 px and leaves room for a plate
    -- 3.9.0 page-top rule (Book.TOP, test13 A1): the kicker out of the top margin
    -- (110), the title on 134; the picture 6 px shorter keeps the key and all below where it was
    kicker = { y = Book.TOP.kicker, px = 12, track = 1.2, rule = 40, gap = 12, dy = -4 },
    title = { y = Book.TOP.title, px = 25, ratio = 0.78, track = 0.6, orn = Book.TOP.title + 13, half = 110 },
    welcome = { top = 178, px = 18, lh = 22, fig = 20, width = 406, lines = 3 },  -- 3 lines: ends by y 216
    cap = { lines = 3, px = 80, x = 96, stem = 5, foot = 6,
        gw = 26, gtop = 14, gfoot = 5, ggap = 4 },  -- the gilt initial's panel (6k; at least gw wide, ggap to its word)
    -- 3.8.5-test7 in game (Joe's shot 210827): the sharing hint took three
    -- lines, the last by the footer row; the picture 4 px and the key's foot
    -- 10 px higher give it room (Claude's call; wording and sizes kept)
    pic = { w = 322, h = 110, top = 264, cx = 299 },
    -- 3.9.0: the picture and its key on one raised plate (cardstock, the
    -- printed double rule): the key's top rule parts them, its foot rule goes
    plate = { 96, 252, 502, 520 },
    -- the key as a legend plate (K2): four columns, the lines in the first
    -- row and the pins in the second, each mark above its name (two lines
    -- when long, broken where the halves balance), between two rules
    key = { top = 382, x0 = 106, x1 = 492, rule = { 10, { 120, 84, 44 }, 0.45 }, row1 = 30, pitch = 62, foot = 132,
        sw = 40, sh = 26, px = 14, lh = 14, label = 16,
        -- 3.10 (A2): the pins are seals, one size; the enemy's crest stays bare.
        -- shared: a guildmate's and an ally's seal side by side, this far apart
        pins = { kill = 24, death = 24, sight = 28, shared = 22 }, pair = 26, pinDy = -9 },
    button = { cx = 108, cy = 539, size = 24, x = 141, y = 544, px = 16, lh = 20, right = 502, last = 564 },
    share = { box = { 96, 575 }, size = 18, x = 124, y = 590, px = 18, state = 19, gap = 10,
        hint = { y = 612, px = 16, lh = 19, width = 372 } },  -- three lines end by 654
    head = { y = Book.TOP.title, px = 25, orn = Book.TOP.title + 13, half = 110 },
    -- the printed frame (Book.Sheet pulls it inside Book.FRAME.R), the
    -- window 11 px inside it, the bar 22 px in from its right
    sheet = { 590, Book.TOP.body, 995, 653 },
    win = { 601, 169, 975, 643 },
    cord = { 981, 188, 624 },
    col = { 604, 969 },
    first = 33,                                  -- the first heading's baseline below the window's top
    rel = { px = 21, after = 4, titled = 22, title = 20, rule = 12, dy = -6, dia = 22, before = 30 },
    topic = { x = 604, px = 15, before = 26, after = 2 },
    note = { mark = 608, x = 618, px = 15, lh = 19, mw = 6, mh = 8, dy = -5, before = 21, after = 2 },
    between = 12,
    divider = { at = 24, band = { -20, 10 }, rule = 9, after = 40, px = 17, inset = 20 },
    tail = 10,                                   -- the content runs this far past the last release
}
Page.GEOMETRY = G

-- Read releases, after the divider (spec, "Read releases").
local READ_HEAD, READ_NOTE, READ_MARK = { 150, 80, 56 }, { 104, 82, 56 }, { 150, 90, 60 }
local GILT_RULE = { 176, 128, 52 }
local MARK_INK = { 160, 70, 46 }          -- the notes' diamonds (wpt.py)

-- The two how-to lines beside the map button. Each wraps inside the column
-- if the faces run wide; "~" holds two words together. The map line was
-- "On the world map, top right: choose what Warpath shows.", which ran into
-- the gutter in game (3.8.5-test4); the shorter one is Claude's call.
local HOWTO = {
    "World map, top right: choose Warpath's marks.",
    "This book: minimap button or~/warpath~chronicle.",   -- 3.9.0: "the" went, so it fits at Friz 16 after the hang
}
-- One string a sentence, each wrapping on its own, so the last line is
-- never a lone word (3.8.5-test8: the client wrapped "on." alone).
local SHARE_HINT = {
    "Guildmates' kills, deaths and enemy sightings on your map, and yours on theirs.",
    "Only between guildmates who have it on.",
}

-- The key (spec, "Map key"): kind, label, gloss. Pairs: a mark of the top
-- row, then one of the bottom row.
-- 3.10 (A2): the marks sit on seals whose shape says whose: round yours (the
-- kill and the fall), and one cell with a guildmate's square beside an ally's
-- shield. "Your roads" left the key: the map hasn't drawn them since 3.9.0
-- (the Atlas replaced them), so the key no longer teaches them.
local KEY = {
    { "trail", "Today's trail" }, { "kill", "A kill" },
    { "area", "Where you lingered" }, { "death", "Where you fell" },
    { "flight", "A flight you take often" }, { "sight", "An enemy seen" },
    { "haze", "Where you fought" }, { "shared", "Guildmate's or ally's" },
}
Page.KEY = KEY

---------------------------------------------------------------------------
-- The teaching picture (spec, "The map picture"): the World map's art
-- round the Arathi and Hinterlands coast, printed in sepia, with a fixed
-- scene of marks drawn as the map draws them. Places are fractions of the
-- picture, as the design's generator (warpath/r3.py) sets them.
---------------------------------------------------------------------------

-- The design's crop of world.png (1250-1690 x 452-610), in the World
-- map's layer px (1002 x 668; the screenshot's canvas 208-1792 x 61-1117).
local CROP = { 659.2, 247.3, 937.5, 347.3 }

local SCENE = {
    haze = { { 0.55, 0.62, 36, 1 }, { 0.29, 0.62, 18, 200 / 255 } },   -- x, y, radius px, strength
    road = { { 0.17, 0.88 }, { 0.26, 0.74 }, { 0.38, 0.70 }, { 0.50, 0.60 }, { 0.62, 0.52 }, { 0.74, 0.50 } },
    flight = { { 0.08, 0.14 }, { 0.24, 0.10 }, { 0.42, 0.14 }, { 0.57, 0.26 } },
    trail = { { 0.36, 0.95 }, { 0.42, 0.86 }, { 0.45, 0.78 }, { 0.52, 0.74 }, { 0.60, 0.72 } },
    arrow = { 0.45, 0.80 },
    area = { 0.67, 0.70, 32, 20 },              -- centre, radii in px
    -- 3.10 (A2): seals 18 px; a guildmate's kill (square) and an ally's fall (shield) beside yours
    pins = { { "kill", 0.56, 0.55, 18 }, { "kill", 0.48, 0.66, 18 }, { "kill", 0.72, 0.68, 18 },
        { "death", 0.30, 0.62, 18 }, { "sight", 0.74, 0.32, 21 },
        { "skill", 0.62, 0.36, 18 }, { "sdeath", 0.87, 0.52, 18, { al = true } } },
}
Page.SCENE = SCENE

-- How the marks are set in the picture and the key (Claude's call, from
-- the design's widths: a road 3 px of gold on a 5 px casing, 2 px trail
-- and flight dashes, 1.6 px outlines): the map's looks at these sizes.
local MARK = {
    road = { thin = 1.5, wear = 0.5 },           -- full gold, not yet worn into your colours
    trail = { thick = 2, slot = 7, age = 60 },   -- a dash slot in px; trail this many s past the solid line
    area = { thick = 1.6 },
    flight = { thin = 1.1, u = 0.5 },
    life = 12 * 3600,                            -- the default trail length
    haze = { { 0, 0, 1.0, 0, 0.85 }, { -0.35, 0.1, 0.7, 0.2, 0.75 }, { 0.3, -0.15, 0.55, 1, 1 } }, -- dx, dy, r, t, a
    dot = 3.6,                                   -- C.TEX_DOT's size per patch radius (its soft edge)
}

-- A pen: Look's put, drawing each piece as a turned solid on `frame`
-- (masked by `mask` when given). Coordinates are the map's: px from the
-- drawing's origin (render px ox, oy), y negative downward.
local function Pen(frame, mask, ox, oy)
    local pen = { n = 0, tex = {}, dots = {}, nd = 0, pins = {}, np = 0 }
    function pen.put(sub, blend, thick, r, g, b, a, x1, y1, x2, y2)
        pen.n = pen.n + 1
        local t = pen.tex[pen.n]
        if not t then
            t = frame:CreateTexture(nil, "ARTWORK")
            if mask then t:AddMaskTexture(mask) end
            pen.tex[pen.n] = t
        end
        t:SetDrawLayer("ARTWORK", math.max(-8, math.min(7, sub or 0)))
        t:SetBlendMode(blend or "BLEND")
        t:SetColorTexture(r, g, b, a)
        local ax, ay, bx, by = ox + x1, oy - y1, ox + x2, oy - y2
        local len = math.sqrt((bx - ax) ^ 2 + (by - ay) ^ 2)
        t:SetSize(math.max(0.01, len / 1.2), thick / 1.2)
        t:ClearAllPoints()
        t:SetPoint("CENTER", frame, "TOPLEFT", Book.X((ax + bx) / 2), Book.Y((ay + by) / 2))
        t:SetRotation(-math.atan2(by - ay, bx - ax))
        t:Show()
        return t
    end
    function pen.dot(x, y, size, r, g, b, a)
        pen.nd = pen.nd + 1
        local d = pen.dots[pen.nd]
        if not d then
            d = frame:CreateTexture(nil, "BORDER")
            d:SetTexture(C.TEX_DOT)
            d:SetBlendMode("BLEND")
            if mask then d:AddMaskTexture(mask) end
            pen.dots[pen.nd] = d
        end
        d:SetVertexColor(r, g, b)
        d:SetAlpha(a)
        Book.Box(d, ox + x - size / 2, oy + y - size / 2, ox + x + size / 2, oy + y + size / 2, frame)
        d:Show()
        return d
    end
    -- a pin as DrawMarks pins it (Look.Pin, Look.PinCoords, and 3.10 its
    -- seal, Look.Seal), size px square: the seal, or a bare crest. d: whose
    -- (al = an ally's). Returns the glyph; its seal is p.fill and p.rim.
    function pen.pin(kind, x, y, size, fac, d)
        pen.np = pen.np + 1
        local p = pen.pins[pen.np]
        if not p then
            p = frame:CreateTexture(nil, "OVERLAY")
            if mask then p:AddMaskTexture(mask) end
            p.fill = frame:CreateTexture(nil, "ARTWORK", nil, 6)
            p.rim = frame:CreateTexture(nil, "ARTWORK", nil, 7)
            for _, t in ipairs({ p.fill, p.rim }) do
                t:SetTexture(ns.MapLook.SEALS_TEX)
                if mask then t:AddMaskTexture(mask) end
            end
            pen.pins[pen.np] = p
        end
        local tex, r, g, b = ns.MapLook.Pin(kind, fac)
        p:SetTexture(tex)
        p:SetTexCoord(ns.MapLook.PinCoords(kind))
        p:SetVertexColor(r, g, b, 1)
        p:SetDesaturated(kind == "mob")
        p.kind = kind
        local shape, rim, grow, gk, gdy = ns.MapLook.Seal(kind, d)
        local gs, dy = size, 0
        if shape then
            local cut, s = ns.MapLook.SEAL[shape], size * grow
            p.fill:SetTexCoord(unpack(cut.fill))
            p.rim:SetTexCoord(unpack(cut.rim))
            p.rim:SetVertexColor(rim[1], rim[2], rim[3], 1)
            Book.Box(p.fill, ox + x - s / 2, oy + y - s / 2, ox + x + s / 2, oy + y + s / 2, frame)
            Book.Box(p.rim, ox + x - s / 2, oy + y - s / 2, ox + x + s / 2, oy + y + s / 2, frame)
            p.fill:Show()
            p.rim:Show()
            gs, dy = s * gk, s * gdy
        else
            p.fill:Hide()
            p.rim:Hide()
        end
        Book.Box(p, ox + x - gs / 2, oy + y + dy - gs / 2, ox + x + gs / 2, oy + y + dy + gs / 2, frame)
        p:Show()
        return p
    end
    function pen.reset() pen.n, pen.nd, pen.np = 0, 0, 0 end
    function pen.finish()
        for i = pen.n + 1, #pen.tex do pen.tex[i]:Hide() end
        for i = pen.nd + 1, #pen.dots do pen.dots[i]:Hide() end
        for i = pen.np + 1, #pen.pins do pen.pins[i]:Hide() pen.pins[i].fill:Hide() pen.pins[i].rim:Hide() end
    end
    return pen
end

-- The marks, each from points in px (x right, y down) of the drawing.

local function Road(pen, pts, k, fac)
    local m = MARK.road
    local thin = m.thin * (k or 1)
    local core = thin * (1.1 + 1.9 * m.wear)
    for i = 1, #pts - 1 do
        local x1, y1, x2, y2 = pts[i][1], pts[i][2], pts[i + 1][1], pts[i + 1][2]
        -- corners eased as RoadChains joins them: each stretch runs on half
        -- its width into the next
        local dx, dy = x2 - x1, y2 - y1
        local len = math.sqrt(dx * dx + dy * dy)
        local e = len > 0 and core * 0.5 / len or 0
        if i > 1 then x1, y1 = x1 - dx * e, y1 - dy * e end
        if i < #pts - 1 then x2, y2 = x2 + dx * e, y2 + dy * e end
        ns.MapLook.Road(pen.put, 1, m.wear, 0, 1, thin, x1, -y1, x2, -y2, fac)
    end
end

-- Dashes along a path, carried across its corners (Look.Dashes); draw is
-- the put each dash goes through.
local function Along(pts, dash, gap, draw)
    local phase = 0
    for i = 1, #pts - 1 do
        phase = ns.MapLook.Dashes(draw, 6, 1, 0, 0, 0, 1, dash, gap, phase,
            pts[i][1], -pts[i][2], pts[i + 1][1], -pts[i + 1][2])
    end
end

local function Flight(pen, pts)
    local m, look = MARK.flight, ns.MapLook.AIR
    Along(pts, look.dash, look.gap, function(_, _, _, _, _, _, _, x1, y1, x2, y2)
        ns.MapLook.Air(pen.put, m.thin, m.u, 1, x1, y1, x2, y2)
    end)
end

-- Where along a path a point lies nearest, as a distance from its start.
local function Nearest(pts, x, y)
    local best, at, run = math.huge, 0, 0
    for i = 1, #pts - 1 do
        local ax, ay, bx, by = pts[i][1], pts[i][2], pts[i + 1][1], pts[i + 1][2]
        local dx, dy = bx - ax, by - ay
        local L2 = dx * dx + dy * dy
        local u = L2 > 0 and math.max(0, math.min(1, ((x - ax) * dx + (y - ay) * dy) / L2)) or 0
        local px, py = ax + dx * u, ay + dy * u
        local d = (px - x) ^ 2 + (py - y) ^ 2
        if d < best then best, at = d, run + u * math.sqrt(L2) end
        run = run + math.sqrt(L2)
    end
    return at
end

-- The point and heading at distance s along a path.
local function PointAt(pts, s)
    for i = 1, #pts - 1 do
        local ax, ay, bx, by = pts[i][1], pts[i][2], pts[i + 1][1], pts[i + 1][2]
        local L = math.sqrt((bx - ax) ^ 2 + (by - ay) ^ 2)
        if s <= L or i == #pts - 1 then
            local u = L > 0 and math.min(1, s / L) or 0
            return ax + (bx - ax) * u, ay + (by - ay) * u, (bx - ax) / math.max(L, 1e-6), (by - ay) / math.max(L, 1e-6)
        end
        s = s - L
    end
end

-- A sub-path from distance s0 to s1.
local function Cut(pts, s0, s1)
    local out, run = {}, 0
    local x, y = PointAt(pts, s0)
    out[1] = { x, y }
    for i = 2, #pts do
        local L = math.sqrt((pts[i][1] - pts[i - 1][1]) ^ 2 + (pts[i][2] - pts[i - 1][2]) ^ 2)
        run = run + L
        if run > s0 and run < s1 then out[#out + 1] = { pts[i][1], pts[i][2] } end
    end
    x, y = PointAt(pts, s1)
    out[#out + 1] = { x, y }
    return out
end

local function Length(pts)
    local n = 0
    for i = 2, #pts do n = n + math.sqrt((pts[i][1] - pts[i - 1][1]) ^ 2 + (pts[i][2] - pts[i - 1][2]) ^ 2) end
    return n
end

-- Today's trail: cased dashes in the trail's rhythm (Look.RHYTHM) and its
-- colour a minute into the dashes (Look.Trail, your faction's), with one
-- arrow whose tip is at distance `tip` along the path.
local function Trail(pen, pts, tip, fac)
    local Look, rh, m = ns.MapLook, ns.MapLook.RHYTHM, MARK.trail
    local r, g, b, a, tk, fill = Look.Trail(C.LINE_SOLID + m.age, MARK.life, fac)
    local slot, thick = m.slot, m.thick * tk
    local function Cased(_, _, _, _, _, _, _, x1, y1, x2, y2) Look.Cased(pen.put, thick, r, g, b, a, true, x1, y1, x2, y2) end
    local total = Length(pts)
    local back = tip - rh.shaft * slot
    if back > 0 then Along(Cut(pts, 0, math.max(0, back - rh.gap * slot)), fill * slot, rh.gap * slot, Cased) end
    if tip < total then Along(Cut(pts, math.min(total, tip + rh.gap * slot), total), fill * slot, rh.gap * slot, Cased) end
    -- the arrow: its shaft, then the head's wings from the tip
    local ax, ay = PointAt(pts, math.max(0, back))
    local qx, qy, ux, uy = PointAt(pts, tip)
    Cased(nil, nil, nil, nil, nil, nil, nil, ax, -ay, qx, -qy)
    for i = 1, 2 do
        local wx, wy = Look.Wing(i, ux, -uy, fill * slot * rh.head, thick)
        Cased(nil, nil, nil, nil, nil, nil, nil, qx, -qy, qx + wx, -qy + wy)
    end
    return r, g, b
end

-- A lingering area you've left: its outline dashed like the trail, on the
-- trail's casing (DrawOutline's look).
local function Area(pen, cx, cy, rx, ry, fac)
    local Look = ns.MapLook
    local r, g, b, a, tk, fill = Look.Trail(C.LINE_SOLID + MARK.trail.age, MARK.life, fac)
    local pts = {}
    for i = 0, 40 do
        local t = i / 40 * 2 * math.pi
        pts[#pts + 1] = { cx + math.cos(t) * rx * (1 + 0.12 * math.sin(3 * t)), cy + math.sin(t) * ry * (1 + 0.1 * math.cos(2 * t)) }
    end
    local slot, thick = MARK.trail.slot, MARK.area.thick * tk
    Along(pts, slot * fill, slot * (1 - fill), function(_, _, _, _, _, _, _, x1, y1, x2, y2)
        Look.Cased(pen.put, thick, r, g, b, a, true, x1, y1, x2, y2)
    end)
end

-- Battle haze, exaggerated for teaching (spec): soft patches of the map's
-- blood red (Look.Haze) from rust to dark, at full strength.
local function Haze(pen, x, y, R, strength)
    for _, h in ipairs(MARK.haze) do
        local r, g, b = ns.MapLook.Haze(h[4])
        pen.dot(x + h[1] * R, y + h[2] * R, R * h[3] * MARK.dot, r, g, b, h[5] * strength)
    end
end

---------------------------------------------------------------------------
-- Building
---------------------------------------------------------------------------

local P   -- the page's frames and pools, once built

local function Pooled(list, i, make)
    local x = list[i]
    if not x then x = make() list[i] = x end
    return x
end

-- The Guild sharing switch, as Settings' Guild (3.8.3): the game's check
-- button; a preview never changes the setting.
local function ShareCheck(L)
    local g = G.share
    local cb = CreateFrame("CheckButton", nil, L, "UICheckButtonTemplate")
    Book.Box(cb, g.box[1], g.box[2], g.box[1] + g.size + 1, g.box[2] + g.size + 1)
    cb.label = Str(L, "friz", g.px, INK)
    Set(cb.label, "Guild sharing")
    Put(cb.label, g.x, g.y, "l")
    cb.state = Book.Bold(Str(L, "garb", g.state, RUBRIC))
    cb.hint = {}
    cb:SetScript("OnClick", function(self)
        if view.preview then self:SetChecked(cfg.share) return end
        ns.Dispatch("share " .. (self:GetChecked() and "on" or "off"))
        Page.LayShare()
    end)
    return cb
end

local BuildTitlePage

---------------------------------------------------------------------------
-- 3.10 concept C: after an update the left page is the book's title page
-- (the chronicle's name in the reader's class ink, when it was begun, a
-- printer's device, and the chronicle so far in lifetime figures); "Map key" turns to the
-- key page as it was.
---------------------------------------------------------------------------
G.tp = {
    of = { y = 186, px = 12, track = 2.2 },      -- THE CHRONICLE OF
    name = { y = 226, px = 36 },                 -- the reader's name, Morpheus, class ink
    being = { y = 252, px = 17 },                -- italic subtitle
    kept = { y = 276, px = 11, track = 1.6 },    -- KEPT SINCE ... (from the first mark)
    orn = { y = 309, half = 96 },                -- the printer's swell (A5: under the since-update line)
    device = { name = "blades", cy = 368, scale = 0.72 },   -- the printed emblem (print.tga) at 0.72: a device, not a picture
    upd = { y = 294, px = 11, track = 1.4 },     -- A5: SINCE 3.9.0: ... (since the last update)
    since = { top = 446, bottom = 616, head = 470, row1 = 500, pitch = 24, x0 = 140, x1 = 458, px = 16 },
}
-- "The chronicle so far" (Joe 18:53Z: "since you were last here" counted
-- nothing that made sense): lifetime figures the addon already keeps, read
-- live. Each returns label, count (nil hides the row).
local A_RUNS = function()
    local A, n = ns.Atlas, 0
    if not (A and A.Doors) then return nil end
    local ok, doors = pcall(A.Doors)
    if not ok or type(doors) ~= "table" then return nil end
    for _, d in ipairs(doors) do n = n + (d.runs or 0) end
    return n
end
Page.SO_FAR = {
    function() local C = ns.Campaign return "Campaigns ridden", C and C.List and #C.List() end,
    function() return "Enemies slain", ns.db and (ns.db.kills or 0) end,
    function() return "Times fallen", ns.db and (ns.db.deaths or 0) end,
    function() return "Dungeon runs", A_RUNS() end,
    function() local Gr = ns.Grudge return "Grudges held", Gr and Gr.Count and Gr.Count() end,
}

-- The first mark in this character's saved maps (the Ledger's s.first)
local function FirstMark()
    local first
    for _, z in pairs(ns.db and ns.db.maps or {}) do
        for _, m in ipairs(z.marks or {}) do
            local t = m[3]
            if type(t) == "number" and (not first or t < first) then first = t end
        end
    end
    return first
end
-- A3 (Joe 06:25Z: "a less space-consuming way to explain the marks"): one
-- row of the map's marks along the page foot, each named on hover
G.strip = { y = 634, above = 22, pitch = 33, cell = 24, label = 12, gap = 16, pin = 21, pair = 17 }
local GLOSS = {
    trail = "Where you've ridden today. It fades as it ages.",
    area = "Ground you stayed on for a while.",
    flight = "A flight you take often, drawn as a dashed line.",
    haze = "Where fighting happened. Darker means more of it.",
    kill = "An enemy player you killed. Hover it on the map to see who.",
    death = "Where an enemy player killed you.",
    sight = "An enemy player seen nearby.",
    shared = "A guildmate's mark has a square seal, an ally's a shield.",
}
Page.GLOSS = GLOSS
local MONTHS = { "January", "February", "March", "April", "May", "June", "July", "August",
    "September", "October", "November", "December" }

BuildTitlePage = function(L)
    local T = CreateFrame("Frame", nil, L)
    T:SetAllPoints(L)
    P.T = T
    local g = G.tp
    P.tpOf = Book.Caps(T, "friz", g.of.px, FADED, { track = g.of.track })
    P.tpName = Str(T, "morph", g.name.px, RUBRIC)
    Book.Shadow(P.tpName, SHADOW)
    P.tpBeing = Str(T, "gari", g.being.px, FADED)
    P.tpKept = Book.Caps(T, "friz", g.kept.px, FADED, { track = g.kept.track })
    P.tpUpd = Book.Caps(T, "friz", g.upd.px, RUBRIC, { track = g.upd.track })
    P.tpOrn = Book.Ornament(T, G.CX, g.orn.y, g.orn.half)
    P.tpDevice = Book.Emblem(T, g.device.name)
    local under = CreateFrame("Frame", nil, T)
    under:SetAllPoints(T)
    under:SetFrameLevel(math.max(0, T:GetFrameLevel() - 1))
    P.tpPlate = Book.Plate(under)
    P.tpHead = Book.Caps(T, "friz", 12, FADED, { track = 1.2 })
    -- A2 fresh install: the scribe's welcome (Book.Welcome, 310-first-open) stands where So far will be
    P.tpWel = Book.Welcome and Book.Welcome(T)
    P.strip = CreateFrame("Frame", nil, T)
    P.strip:SetAllPoints(T)
    P.stripPen = Pen(P.strip, nil, 0, 0)
    P.stripLabel = Book.Caps(T, "friz", G.strip.label, FADED, { track = 1.2 })
    P.stripHot = {}
    local mu = CreateFrame("Frame", nil, T)
    mu:SetAllPoints(T)
    mu:SetFrameLevel(math.max(0, T:GetFrameLevel() - 1))
    P.mapPlate = Book.Plate(mu)
    P.tpRows = {}
    for i = 1, #Page.SO_FAR do
        P.tpRows[i] = { Str(T, "friz", g.since.px, INK), Book.Bold(Str(T, "garb", g.since.px + 2, RUBRIC)),
            Book.Solid(T, "ARTWORK", { 120, 84, 44 }, 0.35) }
    end
end

-- A4 (Joe 06:35Z: "I did like the map frame, but smaller"): the teaching
-- picture, smaller, on its own plate with the marks row under it, where the
-- device was. Returns the plate's foot.
-- A5 (Joe 06:41Z): the plate as wide as every plate on the page, at the
-- page's foot, the picture filling it as the Campaigns map fills its plate
-- (inset 12, the crop cut to the picture's shape)
G.mp = { x0 = 96, x1 = 502, pad = 12, strip = 20, foot = 18, bottom = 652, top = 498 }
local LayStrip
local function LayMapPlate(top)
    local m = G.mp
    local x0 = m.x0 + m.pad
    local w = m.x1 - m.pad - x0
    local sy = m.bottom - m.foot
    local h = sy - m.strip - (top + m.pad)
    P.picRect = { x0, top + m.pad, x0 + w, top + m.pad + h }
    Book.Box(P.mask, x0, top + m.pad, x0 + w, top + m.pad + h, P.pic)
    -- the crop: the design's width, cut to the picture's shape round its middle
    local cw = CROP[3] - CROP[1]
    local ch, cy = cw * h / w, (CROP[2] + CROP[4]) / 2
    P.crop = { CROP[1], cy - ch / 2, CROP[3], cy + ch / 2 }
    -- the scene's pen draws from the picture's corner: one pen per place
    P.picPens = P.picPens or {}
    local key = x0 .. ":" .. (top + m.pad)
    for k, pn in pairs(P.picPens) do if k ~= key then pn.reset() pn.finish() end end
    P.picPens[key] = P.picPens[key] or Pen(P.pic, P.mask, x0, top + m.pad)
    P.picPen = P.picPens[key]
    LayStrip(sy)
    P.mapPlate:Set(m.x0, top, m.x1, m.bottom)
    P.mapPlate:SetShown(true)
    return m.bottom
end
Page.LayMapPlate = LayMapPlate

LayStrip = function(y)
    local g, pen, fac = G.strip, P.stripPen, ns.faction
    g = setmetatable({ y = y or g.y }, { __index = g })
    local lw = P.stripLabel:Set("MAP MARKS", 0, -100, "l")
    local total = lw + g.gap + #KEY * g.pitch - (g.pitch - g.cell)
    local x = math.floor(G.CX - total / 2)
    P.stripLabel:Set("MAP MARKS", x, g.y + 4, "l")
    x = x + lw + g.gap
    pen.reset()
    local order = { 1, 3, 5, 7, 2, 4, 6, 8 }     -- lines first, then the seals
    for n, i in ipairs(order) do
        local kind, name = KEY[i][1], KEY[i][2]
        local cx, cy, w, h = x + g.cell / 2, g.y, g.cell, 12
        local bx, by = cx - w / 2, cy - h / 2 h = 14
        if kind == "shared" then
            pen.pin("skill", cx - g.pair / 2 + 1, cy, g.pair, fac)
            pen.pin("sdeath", cx + g.pair / 2 + 1, cy, g.pair, fac, { al = true })
        elseif kind == "kill" or kind == "death" or kind == "sight" then
            pen.pin(kind, cx, cy, kind == "sight" and g.pin + 3 or g.pin, fac)
        elseif kind == "trail" then
            local pts = { { bx, by + h }, { bx + w, by } }
            Trail(pen, pts, Nearest(pts, bx + w * 0.6, by + h * 0.4) + 4, fac)
        elseif kind == "area" then
            Area(pen, cx, cy, w / 2, h / 2 - 1, fac)
        elseif kind == "flight" then
            Flight(pen, { { bx, by + h }, { bx + w, by } })
        elseif kind == "haze" then
            Haze(pen, cx, cy, 8, 1)
        end
        local hot = P.stripHot[n]
        if not hot then
            hot = CreateFrame("Frame", nil, P.strip)
            hot:EnableMouse(true)
            hot:SetScript("OnEnter", function(self)
                GameTooltip:SetOwner(self, "ANCHOR_TOP")
                GameTooltip:AddLine(self.name)
                GameTooltip:AddLine(self.gloss, 0.8, 0.8, 0.8, true)
                GameTooltip:Show()
            end)
            hot:SetScript("OnLeave", GameTooltip_Hide)
            Book.Hover.Mark(hot, P.strip, { at = function() return hot.cx, hot.cy, 14 end })
            P.stripHot[n] = hot
        end
        hot.name, hot.gloss, hot.cx = name, GLOSS[kind], cx
        hot.cy = cy
        Book.Box(hot, cx - g.pitch / 2, cy - 13, cx + g.pitch / 2, cy + 13, T)
        hot:Show()
        x = x + g.pitch
    end
    pen.finish()
end
Page.LayStrip = LayStrip

local function LayTitlePage()
    local g = G.tp
    P.tpOf:Set("THE CHRONICLE OF", G.CX, g.of.y, "m")
    local me = ns.DisplayName and ns.DisplayName(myName or "") or myName or "you"
    me = me:match("^%S+") or me
    local class = Book.ClassOf and Book.ClassOf(myName) or (UnitClass and select(2, UnitClass("player")))
    Set(P.tpName, Book.Inked(me, class))
    Put(P.tpName, G.CX, g.name.y, "m")
    Book.HoverInked(P.tpName)                                   -- every class-inked name is hoverable
    Set(P.tpBeing, "being an account of the war as it was fought")
    Put(P.tpBeing, G.CX, g.being.y, "m")
    local t0 = FirstMark()
    if t0 and date then
        local d = date("*t", t0)
        local days = math.max(1, math.floor((time() - t0) / 86400) + 1)
        P.tpKept:Set(("KEPT SINCE %d %s, %s AGO"):format(d.day, MONTHS[d.month]:upper(),
            (days == 1 and "1 DAY" or (days .. " DAYS"))), G.CX, g.kept.y, "m")
        P.tpKept:SetShown(true)
    elseif P.state == "first" and date then
        -- A2: a fresh chronicle reads when it was begun
        local d = date("*t", time())
        P.tpKept:Set(("BEGUN TODAY, %d %s"):format(d.day, MONTHS[d.month]:upper()), G.CX, g.kept.y, "m")
        P.tpKept:SetShown(true)
    else
        P.tpKept:SetShown(false)
    end
    -- A5 (Joe 06:41Z): "so far" as a small since-last-update line. Counts are
    -- snapshotted when a new version is first seen (db.atUpdate); after an
    -- update the line tells what you did on the version before, otherwise
    -- what you've done since this one came in.
    local db = ns.db
    if db and P.state ~= "first" then
        local function Now()
            local Cm = ns.Campaign
            return { v = tostring(ns.VERSION), c = Cm and Cm.List and #Cm.List() or 0, k = db.kills or 0, d = db.deaths or 0 }
        end
        if P.state == "update" and not (db.atUpdate and db.atUpdate.v == tostring(ns.VERSION)) then
            db.prevUpdate, db.atUpdate = db.atUpdate, Now()
            db.prevUpdate = db.prevUpdate and { v = db.prevUpdate.v, c = db.prevUpdate.c, k = db.prevUpdate.k, d = db.prevUpdate.d,
                to = db.atUpdate }
        end
        local from, to = db.atUpdate, Now()
        if P.state == "update" and db.prevUpdate then from, to = db.prevUpdate, db.prevUpdate.to or to end
        local text
        if from then
            local function N(n, one, many) return n .. " " .. (n == 1 and one or many) end
            text = ("SINCE UPDATING: %s \194\183 %s \194\183 %s"):format(N(math.max(0, to.c - from.c), "CAMPAIGN", "CAMPAIGNS"),
                N(math.max(0, to.k - from.k), "KILL", "KILLS"), N(math.max(0, to.d - from.d), "DEATH", "DEATHS"))
        end
        P.tpUpd:SetShown(text ~= nil)
        if text then P.tpUpd:Set(text, G.CX, g.upd.y, "m") end
    else
        P.tpUpd:SetShown(false)
    end
    -- A4: the map plate stands where the device was
    P.tpDevice.mod:Hide() P.tpDevice.add:Hide()
    if false then
    P.tpDevice:Set(G.CX, g.device.cy)
    local d = g.device
    for _, t in ipairs({ P.tpDevice.mod, P.tpDevice.add }) do
        local p = Book.ARTS.emblem[d.name].mod
        local w, h = math.floor(p.w * d.scale), math.floor(p.h * d.scale)
        Book.Box(t, G.CX - math.floor(w / 2), d.cy - math.floor(h / 2), G.CX - math.floor(w / 2) + w, d.cy - math.floor(h / 2) + h)
    end
    end
    local s = g.since
    if P.tpWel then P.tpWel:Hide() end
    if P.tpWel then
        P.tpPlate:SetShown(false) P.tpHead:SetShown(false)
        for _, r in ipairs(P.tpRows) do for _, k in ipairs(r) do k:Hide() end end
        -- A3 (Joe 06:26Z): new readers get what Warpath is about; the device
        -- gives way to it on this one page
        local foot = G.mp.top
        P.tpWel:Set({ cx = G.CX, top = 340, bottom = foot - 12,
            how = "WHAT IT KEEPS",
            line = "Your war, kept in this book and on your map.",
            steps = { "Campaigns: each outing, and its replay.",
                "Grudges: who killed you, and the score.",
                "Ledger, BGs, Dungeons: your record.",
                "Guild and allies: shared map marks." } })   -- one line at the game's width (beta3: "...both ways." wrapped into the plate)
        LayMapPlate(foot)
        return
    end
    LayMapPlate(304)
    s = setmetatable({ top = 452, head = 476, row1 = 506 }, { __index = s })
    P.tpHead:SetShown(true)
    P.tpHead:Set("SO FAR", G.CX, s.head, "m")
    local rows = {}
    for _, f in ipairs(Page.SO_FAR) do
        local ok, label, n = pcall(f)
        if ok and label and type(n) == "number" then rows[#rows + 1] = { label, n == 0 and "none yet" or tostring(n) } end
    end
    local last = s.row1 + (math.max(1, #rows) - 1) * s.pitch
    P.tpPlate:Set(s.x0 - 12, s.top, s.x1 + 12, last + 14)
    for i, r in ipairs(P.tpRows) do
        local row = rows[i]
        for _, k in ipairs(r) do k:SetShown(row ~= nil) end
        if row then
            local y = s.row1 + (i - 1) * s.pitch
            Set(r[1], row[1]) Put(r[1], s.x0 + 8, y, "l")
            Set(r[2], row[2]) Put(r[2], s.x1 - 8, y, "r")
            Book.Box(r[3], s.x0, y + 7, s.x1, y + 8)
            r[3]:SetShown(i < #rows)
        end
    end
end

local function BuildLeft(L)
    P.kicker = Book.Caps(L, "friz", G.kicker.px, FADED, { track = G.kicker.track })
    P.kickerRules = { Book.Rule(L, 0, 1, 0, RUBRIC, 0.55), Book.Rule(L, 0, 1, 0, RUBRIC, 0.55) }
    -- the tab's opener: gilt-edged title, the welcome under an illuminated initial (6k)
    P.title = Book.GiltCaps(L, G.title.px, G.title.ratio, G.title.track)
    Book.Ornament(L, G.CX, G.title.orn, G.title.half)
    -- 3.10 concept C: everything below the heading lives on K (the key
    -- page), so the title page can stand in its place after an update
    local K = CreateFrame("Frame", nil, L)
    K:SetAllPoints(L)
    P.K = K
    BuildTitlePage(L)
    L = K
    P.cap = Str(L, "morph", G.cap.px, RUBRIC)
    Book.Shadow(P.cap, SHADOW)
    P.initial = Book.Initial(L, "tall")
    P.words, P.figs = {}, {}

    -- the plate under the picture and its key (3.9.0)
    local under = CreateFrame("Frame", nil, L)
    under:SetAllPoints(L)
    under:SetFrameLevel(math.max(0, L:GetFrameLevel() - 1))
    P.plate, P.platePrint = Book.Raised(under, "sheet"), Book.Frame(under)

    -- the picture: its own frame, masked
    local pg = G.pic
    local x0 = pg.cx - pg.w / 2
    P.picRect = { x0, pg.top, x0 + pg.w, pg.top + pg.h }
    P.pic = CreateFrame("Frame", nil, P.T)   -- A4: the picture lives on the title page
    P.pic:SetAllPoints(L)
    P.mask = P.pic:CreateMaskTexture()
    P.mask:SetTexture(Book.ART .. "map-mask", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    Book.Box(P.mask, x0, pg.top, x0 + pg.w, pg.top + pg.h, P.pic)
    P.ground = {}
    P.picPen = Pen(P.pic, P.mask, x0, pg.top)

    -- the key
    P.keyFrame = CreateFrame("Frame", nil, L)
    P.keyFrame:SetAllPoints(L)
    P.keyPen = Pen(P.keyFrame, nil, 0, 0)
    P.keyRules = { Book.Solid(L, "ARTWORK", G.key.rule[2], G.key.rule[3]),
        Book.Solid(L, "ARTWORK", G.key.rule[2], G.key.rule[3]) }
    P.keyLabels = {}
    for i = 1, #KEY do P.keyLabels[i] = { Str(L, "friz", G.key.px, INK), Str(L, "friz", G.key.px, INK) } end

    -- the map button, at 24 px, and the two how-to lines
    local bt = G.button
    local half = bt.size / 2
    P.mapButton = CreateFrame("Frame", nil, L)
    Book.Box(P.mapButton, bt.cx - half, bt.cy - half, bt.cx + half, bt.cy + half, L)
    ns.MapButtonArt(P.mapButton, bt.size / 1.2 / 31)
    -- art, for the spacing check: the tracking ring's texture runs 41 px
    -- from the box's corner, so the line hangs 4 px past it (S6)
    P.mapButton.border.bart = true
    P.howTo = {}

    P.share = ShareCheck(L)
    L = P.L
    -- the footer row (Book.Footer): only the count, on the right page
    P.foot = Book.Footer(L)
    -- 3.10 concept C: the title page's way to the key page, and back
    P.keyButton = P.foot:Button("Map key", function()
        P.showKey = not P.showKey
        Chron.Render()
    end, "right")
    -- 3.9.0: this page opens from Settings' What's New card (its bookmark
    -- went to Dungeons): the way back
    P.back = P.foot:Arrow("prev", function() if ns.Chron and ns.Chron.Go then ns.Chron.Go("settings") end end)
    P.footer = P.foot:Count("")
end

local function BuildRight(R)
    local h = Book.Caps(R, "morph", G.head.px, RUBRIC, { ratio = 0.78, track = 0.6, shadow = SHADOW })
    h:Set("What's New", G.RCX, G.head.y, "m")
    P.head = h
    Book.Ornament(R, G.RCX, G.head.orn, G.head.half)
    P.sheet = Book.Sheet(R, G.sheet, G.win, G.cord)
    P.heads, P.topics, P.notes = {}, {}, {}
end

local function Build(book)
    local L = CreateFrame("Frame", nil, book)
    L:SetAllPoints(book)
    local R = CreateFrame("Frame", nil, book)
    R:SetAllPoints(book)
    P = { L = L, R = R }
    book.news = P
    BuildLeft(L)
    BuildRight(R)
end

---------------------------------------------------------------------------
-- Left page
---------------------------------------------------------------------------

-- The first word of your name ("Lethality").
local function Me()
    local me = ns.DisplayName and ns.DisplayName(myName or "") or myName or "you"
    return (me and me:match("^%S+")) or "you"
end

-- Which page this is (spec, "The three states"), from what News knows.
local function State(list)
    local Older = ns.NewIn and ns.NewIn.Older
    local new = 0
    for _, rel in ipairs(list) do
        if view.newSince and Older and Older(view.newSince, rel[1]) then new = new + 1 end
    end
    if not (gdb and gdb.installed) then return "first", new end
    if view.newSince and new > 0 then return "update", new end
    return "settled", new
end
Page.State = State

-- The welcome's words: { text, figure } pieces; "{3.8.2}" marks a figure.
-- Wordings, the spec's first, each shorter; LayWelcome lays the first that
-- fits its three lines (3.8.5-test7; four before the picture moved up). Long test-build versions, a long name or a long date
-- push it down the list; the last has none of them, so it always fits
-- (Claude's call, 2026-11-28, after 3.8.5-test4's ran into the picture).
local function Welcome(state)
    local me = Me()
    if state == "first" then
        local day = ns.DateWords(time())
        return {
            ("Here begins the chronicle of %s, opened on %s. Warpath keeps it, and draws the war on the world "
                .. "map as it is fought, in these marks."):format(me, day),
            ("Here begins the chronicle of %s, opened on %s. Warpath keeps it, and draws the war on the world "
                .. "map in these marks."):format(me, day),
            ("Here begins the chronicle of %s. Warpath keeps it, and draws the war on the world map in these "
                .. "marks."):format(me),
            "Here begins your chronicle. Warpath keeps it, and draws the war on the world map in these marks.",
            "Here begins your chronicle. On the world map, Warpath draws the war in these marks.",
        }
    elseif state == "update" then
        local from, to = view.newSince, tostring(ns.VERSION)
        return {
            ("Warpath was just updated, from {%s} to {%s}. What changed is on the facing page, marked new. On "
                .. "the world map it draws %s's war in these marks."):format(from, to, me),
            ("Warpath was just updated, from {%s} to {%s}. What changed is marked new on the facing page. On "
                .. "the world map it draws these marks."):format(from, to),
            ("Warpath was updated from {%s} to {%s}. What changed is marked new on the facing page; on the "
                .. "world map, these marks."):format(from, to),
            -- 3.8.5-test7: three lines under the initial, the figures kept (Claude's call)
            ("Updated from {%s} to {%s}. What changed is marked new on the facing page. On the world map, "
                .. "these marks."):format(from, to),
            "Warpath was just updated. What changed is marked new on the facing page. On the world map it "
                .. "draws these marks.",
            "Updated: what changed is marked new on the facing page. On the map, these marks.",
        }
    end
    return {
        ("This is the chronicle of %s, kept by Warpath. On the world map it draws the war as it is fought, "
            .. "in these marks."):format(me),
        "This is your chronicle, kept by Warpath. On the world map it draws the war as it is fought, in these "
            .. "marks.",
        "This is your chronicle, kept by Warpath. On the world map it draws the war in these marks.",
    }
end
Page.Welcome = Welcome

-- Pieces: figures alone; a piece starting with punctuation right after a
-- figure stays joined to it.
local function Pieces(text)
    local out = {}
    local pos = 1
    while pos <= #text do
        local a, b, fig = text:find("{([^}]*)}", pos)
        local plain = text:sub(pos, (a or #text + 1) - 1)
        local first = true
        for w in plain:gmatch("%S+") do
            local glued = first and plain:sub(1, 1) ~= " " and #out > 0 and out[#out][2] or false
            out[#out + 1] = { w, false, glued }
            first = false
        end
        if not a then break end
        out[#out + 1] = { fig, true, false }
        pos = b + 1
    end
    return out
end
Page.Pieces = Pieces

local function LayHead(state, new)
    local g = G.kicker
    local text = "VERSION " .. tostring(ns.VERSION)
    if state == "first" then
        text = text .. "  \194\183  A NEW CHRONICLE"
    elseif state == "update" then
        text = text .. "  \194\183  " .. ns.NumberWord(new):upper() .. " NEW RELEASE" .. (new == 1 and "" or "S")
    end
    local w = P.kicker:Set(text:upper(), G.CX, g.y, "m")
    local y = g.y + g.dy
    -- the rules shorten to stay on the page when the kicker runs long
    local r0, r1 = math.floor(G.CX - w / 2 - g.gap), math.floor(G.CX + w / 2 + g.gap)
    local len = math.max(0, math.min(g.rule, r0 - G.L0, G.LR - r1))
    Book.Box(P.kickerRules[1], r0 - len, y, r0, y + 1)
    Book.Box(P.kickerRules[2], r1, y, r1 + len, y + 1)
    P.kickerRules[1]:SetShown(len > 0)
    P.kickerRules[2]:SetShown(len > 0)
    P.kickerText = text
    P.title:Set(state == "first" and "Welcome to Warpath" or (state == "update" and "Welcome Back" or "Warpath"),
        G.CX, G.title.y, "m")
end

-- The welcome under its sunk initial, wrapped by hand (the design's
-- rich_dropcap): each piece its own string, figures in EB Garamond Bold.
local function LayOne(text)
    local wg, cg = G.welcome, G.cap
    local letter = text:sub(1, 1)
    local ind = {}
    if Book.FX.gilt then
        P.cap:Hide()
        -- the panel widens to a wide capital (W): the lines start after its real edge
        local x1 = P.initial:Set(letter, cg.x, wg.top - cg.gtop, cg.x + cg.gw, wg.top + (cg.lines - 1) * wg.lh + cg.gfoot)
        for i = 1, cg.lines do ind[i] = x1 - cg.x + cg.ggap end
    else
        P.initial:Hide()
        P.cap:Show()
        Set(P.cap, letter:upper())
        Put(P.cap, cg.x, wg.top + (cg.lines - 1) * wg.lh, "l")
        local cw = Wpx(P.cap)
        for i = 1, cg.lines - 1 do ind[i] = (Book.STEM[letter:upper()] or 1) * cw + cg.stem end
        ind[cg.lines] = cw + cg.foot
    end
    local function Wide(pc) return pc[2] and Measure("garb", wg.fig, pc[1]) + 1 or Measure("friz", wg.px, pc[1]) end
    local sp = Measure("friz", wg.px, " ")
    local x1 = G.L0 + wg.width
    local n, y = 1, wg.top
    local x = G.L0 + ind[1]
    local nw, nf = 0, 0
    for i, pc in ipairs(Pieces(text:sub(2))) do
        local first = i == 1
        local need = Wide(pc) + ((first or pc[3]) and 0 or sp)
        if x + need > x1 and not first then
            n, y = n + 1, y + wg.lh
            x = G.L0 + (ind[n] or 0)
        elseif not first and not pc[3] then
            x = x + sp
        end
        local fs
        if pc[2] then
            nf = nf + 1
            fs = Pooled(P.figs, nf, function() return Book.Bold(Str(P.K, "garb", wg.fig, RUBRIC)) end)
        else
            nw = nw + 1
            fs = Pooled(P.words, nw, function() return Str(P.K, "friz", wg.px, INK) end)
        end
        local class, lead, core, trail = Book.InkPiece(pc[1])     -- your name in your class's ink (1c)
        Set(fs, (class and not pc[2]) and (lead .. Book.Inked(core, class) .. trail) or pc[1])
        Put(fs, x, y, "l")
        fs:Show()
        Book.HoverInked(fs)
        fs.line = n
        x = x + Wide(pc)
    end
    for k = nw + 1, #P.words do P.words[k]:Hide() end
    for k = nf + 1, #P.figs do P.figs[k]:Hide() end
    P.welcomeLines, P.welcomeEnd = n, y
    return n <= wg.lines
end

Page.LayOne = function(text) return LayOne(text) end

-- The first wording that fits; the last one if none does.
local function LayWelcome(list)
    for i, text in ipairs(list) do
        if LayOne(text) or i == #list then
            P.welcome, P.welcomeChoice = text, i
            return
        end
    end
end

local function LayPicture()
    local pen, r = P.picPen, P.picRect
    local w, h = r[3] - r[1], r[4] - r[2]
    local function At(p) return p[1] * w, p[2] * h end
    -- the ground, printed in sepia
    P.printN = Book.WorldPrint(function(i, blend)
        local t = P.ground[i]
        if not t then
            t = P.pic:CreateTexture(nil, "BACKGROUND", nil, 1)
            t:AddMaskTexture(P.mask)
            P.ground[i] = t
        end
        t:SetBlendMode(blend or "MOD")
        t:SetDesaturated(false)
        t:SetVertexColor(1, 1, 1, 1)
        t:Show()
        return t
    end, 1, P.crop or CROP, r[1], r[2], w, h, P.pic)
    for k = P.printN, #P.ground do P.ground[k]:Hide() end
    -- the marks
    local fac = ns.faction
    pen.reset()
    for _, hz in ipairs(SCENE.haze) do
        local x, y = At(hz)
        Haze(pen, x, y, hz[3], hz[4])
    end
    local function Pts(list)
        local out = {}
        for i, p in ipairs(list) do out[i] = { At(p) } end
        return out
    end
    -- 3.10: no road in the picture; the map hasn't drawn roads since 3.9.0
    Flight(pen, Pts(SCENE.flight))
    local trail = Pts(SCENE.trail)
    Trail(pen, trail, Nearest(trail, At(SCENE.arrow)), fac)
    Area(pen, SCENE.area[1] * w, SCENE.area[2] * h, SCENE.area[3], SCENE.area[4], fac)
    P.scenePins = {}
    for _, pin in ipairs(SCENE.pins) do
        local x, y = At({ pin[2], pin[3] })
        P.scenePins[#P.scenePins + 1] = pen.pin(pin[1], x, y, pin[4], fac, pin[5])
    end
    pen.finish()
end

-- The key as a legend plate (wpt.py key_k2): the line marks in the first
-- row and the pins in the second, each mark big in its 40 x 26 cell above
-- its name, between two thin rules. The marks are the map's own pieces.
local function KeyCell(i)
    local k = G.key
    local col, row = math.floor((i - 1) / 2), (i - 1) % 2       -- KEY pairs a line (row 1) with a pin (row 2)
    local cw = (k.x1 - k.x0) / 4
    return k.x0 + cw * col + cw / 2, k.top + k.row1 + row * k.pitch, cw
end
Page.KeyCell = KeyCell

-- A name in one line, or two broken where the halves balance.
local function KeyLines(text, width)
    if Measure("friz", G.key.px, text) <= width then return { text } end
    local words, best, bi = {}, math.huge, 1
    for w in text:gmatch("%S+") do words[#words + 1] = w end
    for n = 1, #words - 1 do
        local a = Measure("friz", G.key.px, table.concat(words, " ", 1, n))
        local b = Measure("friz", G.key.px, table.concat(words, " ", n + 1))
        if math.abs(a - b) < best then best, bi = math.abs(a - b), n end
    end
    return { table.concat(words, " ", 1, bi), table.concat(words, " ", bi + 1) }
end

local function LayKey()
    local pen, k, fac = P.keyPen, G.key, ns.faction
    local inset = k.rule[1]
    local pl = G.plate
    P.plate:Set(pl[1], pl[2], pl[3], pl[4])
    if Book.RAISED.frame then P.platePrint:Set(pl[1], pl[2], pl[3], pl[4]) else P.platePrint:SetShown(false) end
    Book.Box(P.keyRules[1], k.x0 + inset, k.top, k.x1 - inset, k.top + 1)
    Book.Box(P.keyRules[2], k.x0 + inset, k.top + k.foot, k.x1 - inset, k.top + k.foot + 1)
    P.keyRules[2]:Hide()      -- the plate's edge ends the key
    pen.reset()
    P.keyPins, P.trailColor = {}, nil
    for i, row in ipairs(KEY) do
        local cx, cy, cw = KeyCell(i)
        local w, h = k.sw, k.sh
        local bx, by = cx - w / 2, cy - h + 5        -- the cell's top-left
        local kind = row[1]
        if kind == "shared" then   -- 3.10: whose, by the seal's shape
            P.keyPins.guild = pen.pin("skill", cx - k.pair / 2, cy + k.pinDy, k.pins.shared, fac)
            P.keyPins.ally = pen.pin("sdeath", cx + k.pair / 2, cy + k.pinDy, k.pins.shared, fac, { al = true })
        elseif k.pins[kind] then
            P.keyPins[kind] = pen.pin(kind, cx, cy + k.pinDy, k.pins[kind], fac)
        elseif kind == "road" then
            Road(pen, { { bx + 2, by + h - 5 }, { bx + w * 0.45, by + h * 0.45 }, { bx + w - 2, by + h * 0.3 } }, h / 18 * 1.1, fac)
        elseif kind == "trail" then
            local pts = { { bx + 1, by + h - 6 }, { bx + w - 1, by + 6 } }
            P.trailColor = { Trail(pen, pts, Nearest(pts, bx + w * 0.55, by + h * 0.5) + 4, fac) }
        elseif kind == "area" then
            Area(pen, cx, by + h / 2, w / 2 - 3, h / 2 - 3, fac)
        elseif kind == "flight" then
            Flight(pen, { { bx + 1, by + h - 6 }, { bx + w - 1, by + 6 } })
        elseif kind == "haze" then
            Haze(pen, cx, by + h / 2 - 3, h * 0.3, 1)   -- its soft edge clear of the name
        end
        local lines = KeyLines(row[2], cw - 8)
        for j, fs in ipairs(P.keyLabels[i]) do
            if lines[j] then
                Set(fs, lines[j])
                Put(fs, cx, cy + k.label + (j - 1) * k.lh, "m")
                fs:Show()
            else
                fs:Hide()
            end
        end
    end
    pen.finish()
end

-- Wrapped by hand at a width; "~" joins two words that mustn't part.
local function Wrap(face, px, text, width)
    local lines, line = {}, ""
    for w in text:gmatch("%S+") do
        local cand = line == "" and w or (line .. " " .. w)
        if line ~= "" and Measure(face, px, (cand:gsub("~", " "))) > width then
            lines[#lines + 1] = line
            line = w
        else
            line = cand
        end
    end
    if line ~= "" then lines[#lines + 1] = line end
    for i, l in ipairs(lines) do lines[i] = l:gsub("~", " ") end
    return lines
end
Page.Wrap = Wrap

-- The how-to lines: each starts a line of its own; a wrapped one carries on
-- below, at the same indent, and the next follows it. Only past the game's
-- widths (a face 20% wider than Friz measured in game) would two lines not
-- fit above Guild sharing: then a pixel smaller, then another, so nothing
-- overlaps (a safety net; the game's Friz never takes it).
local function HowToLines(px)
    local out = {}
    for k, text in ipairs(HOWTO) do
        for i, line in ipairs(Wrap("friz", px, text, G.button.right - G.button.x)) do
            out[#out + 1] = { line, k, i == 1 }
        end
    end
    return out
end

local function LayHowTo()
    local bt = G.button
    local px = bt.px
    local lines = HowToLines(px)
    while bt.y + (#lines - 1) * bt.lh > bt.last and px > bt.px - 3 do
        px = px - 1
        lines = HowToLines(px)
    end
    P.mapLine, P.bookLine, P.howToPx = nil, nil, px
    for n, l in ipairs(lines) do
        local fs = Pooled(P.howTo, n, function() return Str(P.K, "friz", bt.px, INK) end)
        Book.Face(fs, "friz", px)
        Set(fs, l[1])
        Put(fs, bt.x, bt.y + (n - 1) * bt.lh, "l")
        fs:Show()
        if l[3] then
            if l[2] == 1 then P.mapLine = fs else P.bookLine = fs end
        end
    end
    for k = #lines + 1, #P.howTo do P.howTo[k]:Hide() end
    P.howToEnd = bt.y + (#lines - 1) * bt.lh
end
Page.HOWTO = HOWTO

function Page.LayShare()
    local cb, g = P.share, G.share
    cb:SetChecked(cfg and cfg.share and true or false)
    Set(cb.state, cfg and cfg.share and "on" or "off")
    local sx = g.x + Wpx(cb.label) + g.gap
    Put(cb.state, sx, g.y, "l")
    -- the label and its state click the box too
    pcall(cb.SetHitRectInsets, cb, 0, -((sx + Wpx(cb.state) - (g.box[1] + g.size + 1)) / 1.2), 0, 0)
    local hint = g.hint
    local n = 0
    for _, sentence in ipairs(SHARE_HINT) do
        for _, line in ipairs(Wrap("gari", hint.px, sentence, hint.width)) do
            n = n + 1
            local fs = Pooled(cb.hint, n, function() return Str(P.K, "gari", hint.px, FADED) end)
            Set(fs, line)
            Put(fs, g.x, hint.y + (n - 1) * hint.lh, "l")
            fs:Show()
        end
    end
    for k = n + 1, #cb.hint do cb.hint[k]:Hide() end
end

---------------------------------------------------------------------------
-- Right page: What's New on the sheet
---------------------------------------------------------------------------

local function Recolor(caps, col, shadow)
    caps.col, caps.shadow = col, shadow
    for _, l in ipairs(caps.letters) do
        Book.Color(l, col)
        if shadow then Book.Shadow(l, shadow) else l:SetShadowOffset(0, 0) end
    end
end

local function Head(i)
    return Pooled(P.heads, i, function()
        local ch, ox, oy = P.sheet.child, G.win[1], G.win[2]
        local h = CreateFrame("Frame", nil, ch)
        h.caps = Book.Caps(h, "morph", G.rel.px, RUBRIC, { ratio = 0.78, track = 0.6, shadow = SHADOW })
        h.ruleL = Book.Solid(h, "ARTWORK", RUBRIC, 0.5)
        h.ruleR = Book.Solid(h, "ARTWORK", RUBRIC, 0.5)
        h.dia = { Book.Diamond(h, 0, 0, 3, Book.GILT, Book.GILT_EDGE, "ARTWORK", ch, ox, oy),
            Book.Diamond(h, 0, 0, 3, Book.GILT, Book.GILT_EDGE, "ARTWORK", ch, ox, oy) }
        h.title = Str(h, "gari", 17, FADED)
        return h
    end)
end

-- A group's sub-heading, the kit's (Book.SubHead: Morpheus small caps 15
-- in rubric with its shadow, a faded hairline after), made here because
-- it sits on the sheet's scroll child, which Book.SubHead can't place on.
local function Topic(i)
    return Pooled(P.topics, i, function()
        local t = CreateFrame("Frame", nil, P.sheet.child)
        t.caps = Book.Caps(t, "morph", G.topic.px, RUBRIC, { ratio = 0.74, track = 0.6, shadow = SHADOW })
        t.rule = Book.Solid(t, "ARTWORK", FADED, 0.35)
        return t
    end)
end

local function Note(i)
    return Pooled(P.notes, i, function()
        local ch, ox, oy = P.sheet.child, G.win[1], G.win[2]
        local n = CreateFrame("Frame", nil, ch)
        n.mark = Book.Lozenge(n, G.note.mw, G.note.mh, MARK_INK, "ARTWORK", ch, ox, oy)
        n.lines = {}
        return n
    end)
end

local function Divider()
    if not P.divider then
        local ch, ox, oy = P.sheet.child, G.win[1], G.win[2]
        local d = CreateFrame("Frame", nil, ch)
        d.band = Book.Band(d, ch, ox, oy, 150 / 255)
        d.text = Str(d, "gari", G.divider.px, RUBRIC)
        d.rule = Book.Solid(d, "ARTWORK", GILT_RULE, 0.9)
        P.divider = d
    end
    return P.divider
end

local function LayRelease(rel, y, new, read, nh)
    local ch, ox, oy = P.sheet.child, G.win[1], G.win[2]
    local x0, x1 = G.col[1], G.col[2]
    local cx = (x0 + x1) / 2
    local g = G.rel
    local h = Head(nh)
    local col = read and READ_HEAD or RUBRIC
    Recolor(h.caps, col, not read and SHADOW or nil)
    local w = h.caps:Set("Version " .. rel[1], cx, y, "m", ch, ox, oy)
    Recolor(h.caps, col, not read and SHADOW or nil)
    local r, gg, b = Book.RGB(col)
    h.ruleL:SetColorTexture(r, gg, b, 0.5)
    h.ruleR:SetColorTexture(r, gg, b, 0.5)
    Book.Box(h.ruleL, math.floor(x0 + 8), y + g.dy, math.floor(cx - w / 2 - g.rule), y + g.dy + 1, ch, ox, oy)
    Book.Box(h.ruleR, math.floor(cx + w / 2 + g.rule), y + g.dy, math.floor(x1 - 8), y + g.dy + 1, ch, ox, oy)
    for k, d in ipairs(h.dia) do
        Book.MoveDiamond(d, cx + (k == 1 and -1 or 1) * (w / 2 + g.dia), y + g.dy)
        Book.ShowDiamond(d, new)
    end
    h.new, h.read, h.version = new, read, rel[1]
    local bottom = y + 8
    if rel.title then
        Set(h.title, rel.title)
        Put(h.title, cx, y + g.title, "m", ch, ox, oy)
        h.title:Show()
        bottom = y + g.title + 6
    else
        h.title:Hide()
    end
    Book.Box(h, x0, y - 22, x1, bottom, ch, ox, oy)
    h:Show()
    P.sheet:Add(h, y - 22 - oy, bottom - oy)
    return y + (rel.title and g.titled or g.after)
end


local function LayNotes(rel, y, read, counts)
    local ch, ox, oy = P.sheet.child, G.win[1], G.win[2]
    local x1, ng, tg = G.col[2], G.note, G.topic
    for _, text in ipairs(rel[2]) do
        local topic = text:sub(1, 3) == "## " and text:sub(4)
        if topic then
            y = y + tg.before
            counts.t = counts.t + 1
            local t = Topic(counts.t)
            Recolor(t.caps, read and READ_HEAD or RUBRIC, not read and SHADOW or nil)
            local w = t.caps:Set(topic, tg.x, y, "l", ch, ox, oy)
            Recolor(t.caps, read and READ_HEAD or RUBRIC, not read and SHADOW or nil)
            Book.Box(t.rule, math.floor(tg.x + w + 10), y - 4, math.max(math.floor(tg.x + w + 10) + 0.01, x1), y - 3, ch, ox, oy)
            Book.Box(t, tg.x, y - 14, x1, y + 4, ch, ox, oy)
            t:Show()
            P.sheet:Add(t, y - 14 - oy, y + 4 - oy)
            y = y + tg.after
        else
            y = y + ng.before
            counts.n = counts.n + 1
            local n = Note(counts.n)
            n.mark:Color(read and READ_MARK or MARK_INK)
            n.mark:Move(ng.mark, y + ng.dy)
            local lines = Wrap("friz", ng.px, text, x1 - ng.x)
            for i, line in ipairs(lines) do
                local fs = Pooled(n.lines, i, function() return Str(n, "friz", ng.px, INK) end)
                Set(fs, line)
                Book.Color(fs, read and READ_NOTE or INK)
                Put(fs, ng.x, y + (i - 1) * ng.lh, "l", ch, ox, oy)
                fs:Show()
            end
            for i = #lines + 1, #n.lines do n.lines[i]:Hide() end
            n.text, n.read = text, read
            Book.Box(n, ng.mark - 5, y - 15, x1, y + (#lines - 1) * ng.lh + 5, ch, ox, oy)
            n:Show()
            P.sheet:Add(n, y - 15 - oy, y + (#lines - 1) * ng.lh + 5 - oy)
            y = y + (#lines - 1) * ng.lh + ng.after
        end
    end
    return y
end

local function LayDivider(y, since)
    local ch, ox, oy = P.sheet.child, G.win[1], G.win[2]
    local x0, x1, dg = G.col[1], G.col[2], G.divider
    local d = Divider()
    y = y + dg.at
    d.band:Set(x0 - 8, x1 + 6, y + dg.band[1], y + dg.band[2], true, true)
    Set(d.text, "read before, at version " .. since)
    Put(d.text, (x0 + x1) / 2, y, "m", ch, ox, oy)
    Book.Box(d.rule, x0 + dg.inset, y + dg.rule, x1 - dg.inset, y + dg.rule + 1, ch, ox, oy)
    Book.Box(d, x0 - 8, y + dg.band[1], x1 + 6, y + dg.band[2], ch, ox, oy)
    d.y = y
    d:Show()
    P.sheet:Add(d, y + dg.band[1] - oy, y + dg.band[2] - oy)
    return y + dg.after - G.rel.before
end

local function LayNews(list, state, new)
    local Older = ns.NewIn and ns.NewIn.Older
    if P.back then P.back:Set("Settings", true) end
    local sheet = P.sheet
    sheet:Clear()
    local y = G.win[2] + G.first - G.rel.before
    local counts = { h = 0, t = 0, n = 0 }
    local crossed = false
    P.order = {}
    for i = #list, 1, -1 do
        local rel = list[i]
        local isNew = state == "update" and Older and Older(view.newSince, rel[1]) and true or false
        local read = state == "update" and not isNew
        if read and not crossed then
            crossed = true
            y = LayDivider(y, view.newSince)
        end
        counts.h = counts.h + 1
        y = LayRelease(rel, y + G.rel.before, isNew, read, counts.h)
        y = LayNotes(rel, y, read, counts) + G.between
        P.order[#P.order + 1] = rel[1]
    end
    if P.divider then P.divider:SetShown(crossed) end
    P.dividerShown = crossed
    for k = counts.h + 1, #P.heads do P.heads[k]:Hide() end
    for k = counts.t + 1, #P.topics do P.topics[k]:Hide() end
    for k = counts.n + 1, #P.notes do P.notes[k]:Hide() end
    P.contentEnd = y
    sheet:SetContent(y - G.win[2] + G.tail)
    local n = #list
    P.foot:Count(n .. " release" .. (n == 1 and "" or "s") .. (state == "update" and ("  \194\183  " .. new .. " new") or ""))
    P.foot:Lay()
end

---------------------------------------------------------------------------
-- Rendering
---------------------------------------------------------------------------

local function Render()
    local book = Chron.book
    book.left.number:SetText("")
    book.right.number:SetText("")
    local list = ns.NewIn and ns.NewIn.List or {}
    local state, new = State(list)
    P.state = state
    LayHead(state, new)
    -- 3.10 landing A2 (Joe 2026-12-18 06:12Z): this page opens after an
    -- update or a fresh install, or from Settings, and is the title page in
    -- every state. The key page is retired (the marks are taught by the map,
    -- replays and the Ledger); sharing lives in Settings > Sharing.
    local title = true
    P.T:SetShown(title)
    P.K:SetShown(not title)
    P.keyButton:SetShown(false)
    P.keyButton:SetText(P.showKey and "Title page" or "Map key")
    if title then LayTitlePage() end
    LayWelcome(Welcome(state))
    LayPicture()
    LayKey()
    LayHowTo()
    Page.LayShare()
    LayNews(list, state, new)
end

Chron.pages.warpath = {
    Build = Build,
    Render = Render,
    -- it opens at the top, where the newest release is
    Reset = function() if P then P.sheet.scroll = 0 end end,
}

function Page.Frames() return P end
