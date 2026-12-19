-- Warpath: the Ledger's fourth spread (3.8.5): My Lands
-- docs/design/chronicle-ledger.md, "4. My Lands" (F4): the continent's art
-- printed as the Campaigns route map is, lightened, with a mark on each land
-- fought in (left); the continent's lands on a sheet, and the chosen land's
-- account (right). 3.8.5-test7: the approved mock (review2 ledger rounds
-- 10 to 13): the kit's switch, every land named (the chosen one in rubric
-- capitals under its ring, its figures on the right page), leader ticks,
-- and a hover state on the list and the map.
local ADDON, ns = ...
local Book, LG, Chron = ns.Book, ns.ChronLedger, ns.Chron
local Put, Set, Str, Wpx = Book.Put, Book.Set, Book.Str, Book.Wpx
local INK, FADED, RUBRIC, SHADOW = Book.INK, Book.FADED, Book.RUBRIC, Book.SHADOW
local L0, LR, CX, R0, RR, RCX = LG.G.L0, LG.G.LR, LG.G.CX, LG.G.R0, LG.G.RR, LG.G.RCX

local db, myFull
ns.OnBind(function() db, myFull = ns.db, ns.myFull end)

local G = {
    -- the continent switch: the kit's (as the footer's), centred here
    -- 3.10: the continents right of centre, the War / Travels buttons left (one row)
    switch = { cx = 366, modeCx = 170, cx0 = 299, groupGap = 20, room = { 96, 502 }, cy = 167, top = 158, y = 174, conts = { { 1414, "Kalimdor" }, { 1415, "Eastern Kingdoms" } } },
    -- the picture ends 20 px above the key's baseline
    -- 3.9.0: the print 5 px shorter and the key 5 px higher (446, 646 before),
    -- clear of the stacked switch, the 20 px between them kept
    -- 3.9.0 (6i): the print on a plate (Book.Plate), `pad` clear inside it,
    -- so the picture is the frame's width less the pads (406 - 24) and ends
    -- 12 px over the key's caps
    map = { maxw = 382, maxh = 399, top = 206, cx = 299, pad = 12 },
    -- the landmass: the client's own rects of the continent's zones on it,
    -- added together, with a margin (a share of the larger side); the crop
    -- read off the design's world map cut the Eastern Kingdoms' west coast
    -- in game (3.8.5-test4). crop: the fallback when no zone answers.
    margin = 0.03,
    zones = {
        [1414] = { 1411, 1412, 1413, 1438, 1439, 1440, 1441, 1442, 1443, 1444, 1445, 1446, 1447, 1448, 1449, 1450,
                   1451, 1452, 1454, 1456, 1457 },
        [1415] = { 1416, 1417, 1418, 1419, 1420, 1421, 1422, 1423, 1424, 1425, 1426, 1427, 1428, 1429, 1430, 1431,
                   1432, 1433, 1434, 1435, 1436, 1437, 1453, 1455, 1458 },
    },
    crop = { [1414] = { 0.3365, 0.6804, 0.1307, 0.9791 }, [1415] = { 0.3872, 0.7006, 0.0464, 0.9853 } },
    -- labels stay this far inside the picture's edge
    inset = 4,
    mark = { col = { 150, 26, 14 }, w = 3, kpx = 16, dpx = 15, label = { 58, 32, 10 }, labelPx = 15, ring = 7,
             chosenPx = 12, tick = 9, hover = 5, labelH = 16, air = 2, labelGap = 7 },
    key = 641,
    -- the right page has no title: the list starts on the body line (Book.TOP,
    -- test13 A2), never in the top margin, as My Travels (five rows show, it scrolls);
    -- the land 12 px lower, so the 'only' line keeps its room under it
    list = { sheet = { 592, 158, 995, 318 }, win = { 594, 162, 993, 314 }, cord = { 986, 168, 308 },
             heads = 180, first = 204, step = 25, name = 606, kills = 934, deaths = 972, px = 17,
             band = { 596, 980 } },
    land = { head = 352, px = 23, figs = 416, figPx = 38, caps = 436, rule = { 388, 442 }, rows = 472, step = 24,
             x0 = 610, x1 = 987, top = 10 },
}
LG.LANDS = G

local state = LG.state
local P

local function Fought(l) return l and (l.kills + l.deaths) > 0 end

local function Choose(cont, land)
    state.cont, state.land = cont, land
    Book.Sound("pick")
    Chron.Render()
end

local function LandTip(self)
    local l = self.land and P.s.lands[self.land]
    LG.Tip(ns.MapName(self.land) or "?")
    if not l then return end
    LG.Tip(l.kills .. " slain, " .. l.deaths .. " fallen", 1, 0.82, 0)
    LG.Tip("Best streak here: " .. ((l.best or 0) > 0 and l.best or "none"), 0.8, 0.8, 0.8)
    if self.land ~= state.land then LG.Tip("Click to open its account", 0.1, 1, 0.1) end
end

-- Hover (new in the mock; test6 has none): the land's row gets a faint
-- band and a pointer, its cross a thin ring. Either side starts it.
local function Hover(id, on)
    P.hoverId = on and id or nil
    for _, r in ipairs(P.rows or {}) do
        local h = on and r:IsShown() and r.land == id and r.land ~= state.land
        local b = G.list.band
        if h then r.hover:Set(b[1], b[2], r.y - 19, r.y + 6, true, true) else r.hover:Hide() end
        r.pointer:SetShown(h and true or false)
        if h then r.pointer:Set(false, b[1] + 1, r.y - 4) end
    end
    if P.political then
        P.hoverRing:SetShown(false)
        P.pmap:Hover(on and id or nil)
        return
    end
    local sp = on and P.spots and P.spots[id]
    P.hoverRing:SetShown(sp and id ~= state.land and true or false)
    if sp and id ~= state.land then P.hoverRing:Set(sp.x, sp.y, sp.r + G.mark.hover, INK, 0.7, 1.2, P.L) end
end

local function HotLand(parent)
    local b = LG.Hot(parent, LandTip, function(self) Choose(state.cont, self.land) end)
    b:SetScript("OnEnter", function(self)
        Hover(self.land, true)
        if GameTooltip then
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            LandTip(self)
            GameTooltip:Show()
        end
    end)
    b:SetScript("OnLeave", function(self)
        Hover(self.land, false)
        if GameTooltip then GameTooltip:Hide() end
    end)
    return b
end

---------------------------------------------------------------------------
-- Left: the continent and its marks
---------------------------------------------------------------------------

-- The continents: a row of the game's buttons (ns.Plaque, as Settings'
-- choices), centred on cx under the heading, their labels' baseline at y
-- (3.9.0, Joe, test11: a tab only hangs from the book or from the table it
-- switches; standing free on the page, a choice is a button). The same
-- :Set(labels, chosen) and .halves as the view tabs they replaced.
local function PageSwitch(L, cx, y, onPick)
    local sw = { halves = {} }
    function sw:Set(labels, chosen, at)
        local g = ns.Plaque.G
        for i, label in ipairs(labels) do
            local b = self.halves[i]
            if not b then
                b = ns.Plaque.New(L, g, i, label)
                -- a CheckButton checks itself off when clicked: the chosen continent
                -- stays chosen (one is always picked; Joe, test14)
                b:SetScript("OnClick", function()
                    if b.chosen then b:SetChecked(true) b:Paint() return end
                    onPick(i)
                end)
                self.halves[i] = b
            end
            Book.Set(b.text2, label)
            b.chosen = i == chosen
            b:SetChecked(b.chosen)
        end
        -- each button its own width (the label + pad, at least min) when .each is
        -- set, so "Eastern Kingdoms" keeps its words on one row (AD, 3.10)
        local pad, min = self.pad or g.pad, self.min or g.min
        local ws, total = {}, g.gap * (#labels - 1)
        local w = min
        for _, b in ipairs(self.halves) do w = math.max(w, math.ceil(Book.Wpx(b.text2) + pad)) end
        for i, b in ipairs(self.halves) do
            ws[i] = self.each and math.max(min, math.ceil(Book.Wpx(b.text2) + pad)) or w
            total = total + ws[i]
        end
        local x0 = math.floor((at or cx) - total / 2)
        local x1 = x0
        for i, b in ipairs(self.halves) do x1 = ns.Plaque.Place(b, x1, y, ws[i], g.h) + g.gap end
        x1 = x1 - g.gap
        self.span = { x0, x1, y - g.rise, y - g.rise + g.h }
        self.chosen = chosen
    end
    return sw
end

LG.PageSwitch = PageSwitch   -- 3.10: the Records' Fights | Nights too

local function BuildLeft(L)
    P.head = LG.Heading(L, "My Lands", CX, LG.G.head.y)
    local sw = G.switch
    P.conts = PageSwitch(L, sw.cx, sw.y, function(i)
        local id = sw.conts[i][1]
        if state.cont ~= id then
            local cont = P.s.continents[id]
            Choose(id, cont and (cont.bloodiest or cont.lands[1]) or nil)
        end
    end)
    P.contBtns = P.conts.halves
    P.map = CreateFrame("Frame", nil, L)
    P.map:SetAllPoints(L)
    P.mask = P.map:CreateMaskTexture()
    P.mask:SetTexture(Book.ART .. "map-mask", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    P.art, P.strokes, P.marks, P.ticks = {}, {}, {}, {}
    P.ring = LG.Ring(P.map, 32, "OVERLAY")
    P.hoverRing = LG.Ring(P.map, 28, "OVERLAY")
    P.hoverRing:SetShown(false)
    P.chosenName = Book.Caps(P.map, "friz", G.mark.chosenPx, RUBRIC, { track = 1.2 })
    -- 3.10: the political map (LedgerLandsMap.lua); the land under the mouse
    -- is found by its shape, so the whole land is the button
    P.pmap = LG.LANDMAP.New(P.map, L, {
        pick = function(id) if id ~= state.land then Choose(state.cont, id) end end,
        hover = function(id) Hover(id, id ~= nil) end,
        tip = function(id) LandTip({ land = id }) end,
    })
    P.key = Str(L, "gari", 15, Book.FADED2)
    Put(P.key, CX, G.key, "m")
end

local function ArtTex(i, blend)
    local t = P.art[i]
    if not t then
        -- print layers carry no mask: on Forever MOD ignores one and a masked
        -- ADD draws nothing (Book.WorldPrint lays a soft edge back instead)
        t = P.map:CreateTexture(nil, "ARTWORK", nil, 1)
        P.art[i] = t
    end
    t:SetBlendMode(blend)
    t:SetDesaturated(false)
    t:SetVertexColor(1, 1, 1, 1)
    t:Show()
    return t
end

-- The landmass on the continent's map: every zone's rect on it, added
-- together (with the lands fought in, Mount Hyjal among them), plus a margin.
local function Crop(cont)
    local l, r, t, b = math.huge, -math.huge, math.huge, -math.huge
    local ids = {}
    for _, id in ipairs(G.zones[cont] or {}) do ids[#ids + 1] = id end
    local c = P.s and P.s.continents[cont]
    for _, id in ipairs(c and c.lands or {}) do ids[#ids + 1] = id end
    for _, id in ipairs(ids) do
        local ok, zl, zr, zt, zb = pcall(C_Map.GetMapRectOnMap, id, cont)
        if ok and zl and zr and zt and zb and zr - zl > 0 and zb - zt > 0 then
            l, r, t, b = math.min(l, zl), math.max(r, zr), math.min(t, zt), math.max(b, zb)
        end
    end
    if r <= l then return G.crop[cont] end
    local m = G.margin * math.max(r - l, (b - t) * 668 / 1002)
    local my = m * 1002 / 668
    return { math.max(0, l - m), math.min(1, r + m), math.max(0, t - my), math.min(1, b + my) }
end
LG.LANDS.Crop = Crop

-- The continent's tiles cut to the landmass; returns the picture's rect.
local function LayArt(cont)
    local crop = Crop(cont)
    local m = G.map
    P.political = LG.LANDMAP.Data(cont) ~= nil
    if P.political then
        -- 3.10: our own print of the continent on the same plate (its picture
        -- 382 x 399, as the client's print's largest)
        P.plate = P.plate or Book.Plate(P.L)
        P.plate:Column(m.top - m.pad, m.top + m.maxh + m.pad, "L")
        local inner = P.plate:Inner(m.pad)
        local LM = LG.LANDMAP
        local x0 = math.floor(m.cx - LM.PW / 2 + 0.5)
        local y0 = math.floor(inner[2] + (inner[4] - inner[2] - LM.PH) / 2 + 0.5)
        for n = 1, #P.art do P.art[n]:Hide() end
        return P.pmap:Lay(cont, x0, y0)
    end
    P.pmap:Hide()
    -- 3.9.0 (6i): the plate is the frame's width; the crop widens (or
    -- deepens) round the landmass to the plate's shape, more sea either side
    -- rather than bare plate, as the Campaigns map's crop adapts
    P.plate = P.plate or Book.Plate(P.L)
    local pr = P.plate:Column(m.top - m.pad, m.top + m.maxh + m.pad, "L")
    local inner = P.plate:Inner(m.pad)
    local aw, ah = inner[3] - inner[1], inner[4] - inner[2]
    local function Widen(a, b, want)
        local grow = (want - (b - a)) / 2
        if grow <= 0 then return a, b end
        a, b = a - grow, b + grow
        if a < 0 then b, a = math.min(1, b - a), 0 end
        if b > 1 then a, b = math.max(0, a - (b - 1)), 1 end
        return a, b
    end
    local lw, lh = 1002 * (crop[2] - crop[1]), 668 * (crop[4] - crop[3])
    if lw / lh < aw / ah then
        crop = { crop[1], crop[2], crop[3], crop[4] }
        crop[1], crop[2] = Widen(crop[1], crop[2], lh * aw / ah / 1002)
    else
        crop = { crop[1], crop[2], crop[3], crop[4] }
        crop[3], crop[4] = Widen(crop[3], crop[4], lw * ah / aw / 668)
    end
    lw, lh = 1002 * (crop[2] - crop[1]), 668 * (crop[4] - crop[3])
    local k = math.min(aw / lw, ah / lh)
    local pw, ph = lw * k, lh * k
    local x0, y0 = m.cx - pw / 2, inner[2] + (ah - ph) / 2
    Book.Box(P.mask, x0, y0, x0 + pw, y0 + ph, P.L)
    local i = Book.WorldPrint(ArtTex, 1, { crop[1], crop[3], crop[2], crop[4] }, x0, y0, pw, ph, P.L,
        { map = cont, frac = true, lighten = 0.4 }) - 1
    for n = i + 1, #P.art do P.art[n]:Hide() end
    return { x0, y0, pw, ph, crop }
end

-- Where a land sits in the picture: its rect's centre on the continent.
local function Spot(id, cont, pic)
    local ok, l, r, t, b = pcall(C_Map.GetMapRectOnMap, id, cont)
    if not (ok and l and r and (r - l) > 0) then return end
    local crop = pic[5]
    local fx, fy = (l + r) / 2, (t + b) / 2
    return pic[1] + (fx - crop[1]) / (crop[2] - crop[1]) * pic[3], pic[2] + (fy - crop[3]) / (crop[4] - crop[3]) * pic[4]
end
LG.LANDS.Spot = Spot

local function Stroke(i, ax, ay, bx, by)
    local t = P.strokes[i]
    if not t then t = P.map:CreateTexture(nil, "OVERLAY") P.strokes[i] = t end
    t:SetColorTexture(Book.RGB(G.mark.col))
    LG.Line(t, ax, ay, bx, by, G.mark.w, P.L)
    return i + 1
end

local function Mark(i)
    local m = P.marks[i]
    if not m then
        m = { k = Book.Bold(Str(P.map, "garb", G.mark.kpx, INK)), d = Str(P.map, "garb", G.mark.dpx, Book.FADED2),
              label = Str(P.map, "gari", G.mark.labelPx, G.mark.label),
              hot = HotLand(P.map), hotLabel = HotLand(P.map) }
        P.marks[i] = m
    end
    return m
end

-- How much two boxes overlap, each grown by m px (the air every name,
-- mark and figure keeps from the others: 3.8.5-test7 in game had names
-- touching figures and each other).
local function Overlap(a, b, m)
    m = m or G.mark.air
    local w = math.min(a[3], b[3]) - math.max(a[1], b[1]) + 2 * m
    local h = math.min(a[4], b[4]) - math.max(a[2], b[2]) + 2 * m
    return (w > 0 and h > 0) and w * h or 0
end

-- The first try that keeps its air from everything taken, inside the
-- picture; else the one that overlaps least. tries: { x, top }; box(t)
-- the box a try gives.
local function Best(tries, box, taken, inside)
    local best, bestCost
    for _, t in ipairs(tries) do
        local b = box(t)
        if inside(b) then
            local cost = 0
            -- 3.9.0: a real overlap costs far more than a short air, so when nothing keeps its full air the
            -- fallback still never lays a name on figures (Kalimdor's north at the game's width: 1 px over).
            -- test15: any real overlap at all, however thin, counts in full (a sliver of 0.3 x 0.3 px cost
            -- under the 1000 the callers turn away, and a name sat on a cross)
            for _, o in ipairs(taken) do
                cost = cost + Overlap(b, o) + (Overlap(b, o, 0) > 0 and 1000 + Overlap(b, o, 0) or 0)
            end
            if cost == 0 then return t, b, 0 end
            if not bestCost or cost < bestCost then best, bestCost = { t, b }, cost end
        end
    end
    if best then return best[1], best[2], bestCost end
end
LG.LANDS.Best = Best                            -- for tests

-- A label's place near its mark (Claude's call on the order): below, above,
-- left, right of its figures, the four corners, at three distances out;
-- slid sideways to stay inside the picture. A label's box is the italic's
-- real height (ascenders to descenders: the test7 boxes were 14 px for a
-- 16 px line, and in game names sat on figures).
local function PlaceLabel(p, w, taken, pic)
    local h, x, y, r = G.mark.labelH, p.x, p.y, p.r
    w = w + 2                                   -- the italic's overhang
    local tries = {}
    -- 3.9.0-test14: 31 and 43 too (a leader tick finds its cross), for a crowded continent
    for _, d in ipairs({ 3, 11, 21, 31, 43 }) do
        local add = function(tx, ty) tries[#tries + 1] = { tx, ty } end
        add(x - w / 2, y + r + d)
        add(x - w / 2, y - r - d - h)
        add(x - r - d - 3 - w, y - h / 2)
        add(p.right + d + 3, y - h / 2)
        add(x - w - d, y + r + d - 3)
        add(x + d, y + r + d - 3)
        add(x - w - d, y - r - d - h + 3)
        add(x + d, y - r - d - h + 3)
    end
    local inset = G.inset
    local x0, x1 = pic[1] + inset, pic[1] + pic[3] - inset
    local y0, y1 = pic[2] + inset, pic[2] + pic[4] - inset
    local function Box(t)
        local bx = math.max(x0, math.min(x1 - w, t[1]))
        return { bx, t[2], bx + w, t[2] + h }
    end
    local _, box, cost = Best(tries, Box, taken, function(b) return b[2] >= y0 and b[4] <= y1 end)
    -- 3.9.0-test14 (Joe's newest data, every character): when every spot lies on another name,
    -- figures or cross, the name is left out; the land's hover still names it
    if not box or cost >= 1000 then return nil end
    return box
end

-- Where a land's figures go: (x, baseline) and their box (the figures' cap
-- height; digits have no descenders).
local function FigureSpot(p, fw, taken, pic)
    local x, y, r = p.x, p.y, p.r
    local tries = {}
    -- 3.9.0: 21 and 29 too: at the game's width Kalimdor's north (Felwood, Mount Hyjal, Winterspring) had no
    -- free spot within 13, and one land's figures fell back onto another's
    for _, d in ipairs({ 5, 13, 21, 29, 37 }) do
        local add = function(tx, ty) tries[#tries + 1] = { tx, ty } end
        add(x + r + d, y + 5)
        add(x - r - d - fw, y + 5)
        add(x - fw / 2, y - r - d - 1)
        add(x - fw / 2, y + r + d + 11)
        add(x + r + d - 3, y - r - d + 1)
        add(x + r + d - 3, y + r + d + 9)
        add(x - r - d + 3 - fw, y - r - d + 1)
        add(x - r - d + 3 - fw, y + r + d + 9)
    end
    local inset = G.inset
    local function Box(t) return { t[1] - 1, t[2] - 12, t[1] + fw + 1, t[2] + 4 } end
    local t, box, cost = Best(tries, Box, taken, function(b)
        return b[1] >= pic[1] + inset and b[3] <= pic[1] + pic[3] - inset and b[2] >= pic[2] + inset
            and b[4] <= pic[2] + pic[4] - inset end)
    -- 3.9.0-test14: figures that can only lie on another land's are left out (its hover gives them)
    if t and cost < 1000 then return t[1], t[2], box end
end

-- A leader tick from a label set apart from its cross (the mock's Mount
-- Hyjal): from the label's nearest edge toward the cross, stopping short.
-- 3.9.0 (lands-crowd): a tick never strikes through another name, figures or cross. Given what's
-- taken (obst), a tick that would returns i, nil, true: the caller leaves that name or figures to the
-- land's hover. A tick drawn also returns its line, as small boxes for later names to keep clear of.
local function Through(ax, ay, bx, by, b)
    local n = math.max(1, math.ceil(math.sqrt((bx - ax) ^ 2 + (by - ay) ^ 2) / 2))
    for k = 0, n do
        local x, y = ax + (bx - ax) * k / n, ay + (by - ay) * k / n
        if x > b[1] - 1 and x < b[3] + 1 and y > b[2] - 1 and y < b[4] + 1 then return true end
    end
end
local function Tick(i, p, box, figures, obst)
    local nx = math.max(box[1], math.min(p.x, box[3]))
    local ny = math.max(box[2], math.min(p.y, box[4]))
    local dx, dy = p.x - nx, p.y - ny
    local d = math.sqrt(dx * dx + dy * dy)
    if d < p.r + G.mark.tick then return i end
    -- a name right beside its own figures needs no tick (it would cross them)
    local f = p.fig
    if not figures and f and Overlap(box, f, 8) > 0 then return i end
    local ux, uy = dx / d, dy / d
    local ax, ay, bx, by = nx + ux * 2, ny + uy * 2, p.x - ux * (p.r + 3), p.y - uy * (p.r + 3)
    for _, o in ipairs(obst or {}) do
        local own = o == box or o == f or (p.x >= o[1] and p.x <= o[3] and p.y >= o[2] and p.y <= o[4])
        if not own and Through(ax, ay, bx, by, o) then return i, nil, true end
    end
    local t = P.ticks[i]
    if not t then t = P.map:CreateTexture(nil, "OVERLAY") P.ticks[i] = t end
    t:SetColorTexture(Book.RGB(INK))
    t:SetAlpha(0.55)
    LG.Line(t, ax, ay, bx, by, 1, P.L)
    local line, n = {}, math.max(1, math.ceil(d / 6))
    for k = 0, n do
        local x, y = ax + (bx - ax) * k / n, ay + (by - ay) * k / n
        line[#line + 1] = { x - 1, y - 1, x + 1, y + 1 }
    end
    return i + 1, line
end

-- 3.10 political map: each land fought in coloured by how much (kills and
-- deaths, full at 6), its figures under its name; the rest faint. The old
-- crosses, ticks and rings stay hidden.
local function LayPolitical(cont)
    for _, m in ipairs(P.marks) do
        LG.Show(m.k, false) m.d:Hide() m.label:Hide() m.hot:Hide() m.hotLabel:Hide()
    end
    for _, t in ipairs(P.strokes) do t:Hide() end
    for _, t in ipairs(P.ticks) do t:Hide() end
    P.ring:SetShown(false)
    P.chosenName:SetShown(false)
    local s, c = P.s, P.s.continents[cont]
    local strength, figs = {}, {}
    for _, id in ipairs(c and c.lands or {}) do
        local l = s.lands[id]
        if Fought(l) then
            strength[id] = math.min(1, (l.kills + l.deaths) / 6)
            figs[id] = l.kills .. " \226\128\147 " .. l.deaths
        end
    end
    P.pmap:Paint({ strength = strength, figs = figs, chosen = state.land })
    P.spots, P.placed, P.crosses = {}, {}, 0
    P.crossBoxes, P.figBoxes, P.labelBoxes = {}, {}, P.pmap.boxes
end
LG.LANDS.LayPolitical = LayPolitical

local function LayMarks(cont, pic)
    if P.political then return LayPolitical(cont) end
    local s = P.s
    local c = s.continents[cont]
    local placed, si = {}, 1
    P.spots = {}
    for _, id in ipairs(c and c.lands or {}) do
        local l = s.lands[id]
        if Fought(l) then
            local x, y = Spot(id, cont, pic)
            if x then
                local r = 3 + math.min(4, math.floor((l.kills + l.deaths) / 2))
                si = Stroke(si, x - r, y - r, x + r, y + r)
                si = Stroke(si, x - r, y + r, x + r, y - r)
                placed[#placed + 1] = { id = id, x = x, y = y, r = r, l = l }
                P.spots[id] = { x = x, y = y, r = r }
            end
        end
    end
    for n = si, #P.strokes do P.strokes[n]:Hide() end
    -- every cross (the chosen land's with its ring) and the chosen land's
    -- name are taken first (so no label crosses the ring: the mock's Mount
    -- Hyjal); then each land's figures (none for the chosen land: they're
    -- the right page's); then the labels
    local crosses, figs = {}, {}
    local ring, chosenBox, chosen = false, nil, nil
    for _, p in ipairs(placed) do
        local rr = p.id == state.land and p.r + G.mark.ring + 1 or p.r + 2
        crosses[#crosses + 1] = { p.x - rr, p.y - rr, p.x + rr, p.y + rr }
        p.cross = crosses[#crosses]
        if p.id == state.land then
            P.ring:Set(p.x, p.y, p.r + G.mark.ring, RUBRIC, 1, 2, P.L)
            ring = true
            chosen = p
        end
    end
    -- the chosen land's name in capitals under its ring (else over it, else slid sideways), kept inside
    -- the picture. 3.9.0-test17 (Joe's data, Eastern Plaguelands / The Hinterlands chosen): set under
    -- the ring alone it ran over a neighbour's cross; it now keeps clear of every other cross, and when
    -- no spot is clear it is left out (the right page's head names the chosen land)
    if chosen then
        local p = chosen
        local name = (ns.MapName(p.id) or "?"):upper()
        local w = Book.Measure("friz", G.mark.chosenPx, name) * 1.15
        local lo, hi = pic[1] + G.inset + w / 2, pic[1] + pic[3] - G.inset - w / 2
        local y0, y1 = pic[2] + G.inset, pic[2] + pic[4] - G.inset
        local tries = {}
        for _, ny in ipairs({ p.y + p.r + G.mark.ring + 16, p.y - p.r - G.mark.ring - 6 }) do
            for _, dx in ipairs({ 0, -w / 3, w / 3, -w / 2, w / 2, -2 * w / 3, 2 * w / 3 }) do
                tries[#tries + 1] = { math.max(lo, math.min(hi, p.x + dx)), ny }
            end
        end
        local others = {}
        for _, b in ipairs(crosses) do if b ~= chosen.cross then others[#others + 1] = b end end
        local t, _, cost = Best(tries, function(t) return { t[1] - w / 2 - 2, t[2] - 11, t[1] + w / 2 + 2, t[2] + 3 } end,
            others, function(b) return b[2] >= y0 and b[4] <= y1 end)
        if t and cost < 1000 then
            w = P.chosenName:Set(name, t[1], t[2], "m", P.L)
            chosenBox = { t[1] - w / 2 - 2, t[2] - 11, t[1] + w / 2 + 2, t[2] + 3 }
        end
    end
    -- only ever hidden here: Caps:SetShown(true) would show every letter
    -- it has held, and a longer name's letters came back under a shorter
    -- one (EASTERN PLAGUELANDS' under FELWOOD); :Set shows what it uses
    if not chosenBox then P.chosenName:SetShown(false) end
    for n, p in ipairs(placed) do
        local m = Mark(n)
        if p.id == state.land then
            LG.Show(m.k, false)
            m.d:Hide()
            p.right, p.fig = p.x + p.r, nil
        else
            local ks, ds = tostring(p.l.kills), " \194\183 " .. p.l.deaths
            local kw = Book.Measure("garb", G.mark.kpx, ks) + 1
            local fw = 6 + kw + Book.Measure("garb", G.mark.dpx, ds)
            local others = { chosenBox }
            for k, o in ipairs(crosses) do if k ~= n then others[#others + 1] = o end end
            for _, o in pairs(figs) do others[#others + 1] = o end
            local fx, by, box = FigureSpot(p, fw, others, pic)
            if fx then
                Set(m.k, ks)
                Put(m.k, fx, by, "l")
                LG.Show(m.k, true)
                Set(m.d, ds)
                Put(m.d, fx + 1 + kw, by, "l")
                m.d:Show()
                p.right = math.max(p.x + p.r, box[3])
            else
                LG.Show(m.k, false)
                m.d:Hide()
                p.right = p.x + p.r
            end
            p.fig = box
            figs[n] = box
        end
    end
    -- 3.9.0 (art director, lands-crowd): figures set out on a far ring get the same leader tick
    -- to their cross that a name set apart gets (Tick draws none for figures beside their cross);
    -- figures whose tick would strike through another land's are left to the land's hover
    local ti, figTicks, lines = 1, 0, {}
    for n, p in ipairs(placed) do
        if p.fig then
            local obst = { chosenBox }
            for _, b in ipairs(crosses) do obst[#obst + 1] = b end
            for k, b in pairs(figs) do if k ~= n then obst[#obst + 1] = b end end
            local was, line, blocked = ti, nil, nil
            ti, line, blocked = Tick(ti, p, p.fig, true, obst)
            if blocked then
                local m = Mark(n)
                LG.Show(m.k, false)
                m.d:Hide()
                p.fig, figs[n], p.right = nil, nil, p.x + p.r
            elseif ti > was then
                figTicks = figTicks + 1
                for _, b in ipairs(line) do lines[#lines + 1] = b end
            end
        end
    end
    P.figTicks = figTicks                       -- for tests
    local taken = { chosenBox }
    for _, b in ipairs(crosses) do taken[#taken + 1] = b end
    for _, b in pairs(figs) do taken[#taken + 1] = b end
    for _, b in ipairs(lines) do taken[#taken + 1] = b end
    local labels = {}
    for n, p in ipairs(placed) do
        local m = Mark(n)
        m.hot.land, m.hotLabel.land = p.id, p.id
        Book.Box(m.hot, p.x - p.r - 3, p.y - p.r - 3, p.right, p.y + p.r + 3)
        m.hot:Show()
        if p.id == state.land then
            m.label:Hide()
            if chosenBox then
                labels[#labels + 1] = chosenBox
                Book.Box(m.hotLabel, chosenBox[1], chosenBox[2], chosenBox[3], chosenBox[4])
                m.hotLabel:Show()
            else
                m.hotLabel:Hide()
            end
        else
            local name = ns.MapName(p.id) or "?"
            Set(m.label, name)
            local box = PlaceLabel(p, Book.Measure("gari", G.mark.labelPx, name), taken, pic)
            local line, blocked
            if box then ti, line, blocked = Tick(ti, p, box, false, taken) end
            if box and not blocked then
                -- two names stacked one under the other keep a line's gap (art director: "The
                -- Hinterlands" over "Wetlands" read as one name); the box taken is a line taller
                taken[#taken + 1] = { box[1], box[2] - G.mark.labelGap, box[3], box[4] + G.mark.labelGap }
                for _, b in ipairs(line or {}) do taken[#taken + 1] = b end
                labels[#labels + 1] = box
                Put(m.label, box[1] + 1, box[2] + 12, "l")
                m.label:Show()
                Book.Box(m.hotLabel, box[1], box[2], box[3], box[4])
                m.hotLabel:Show()
            else
                m.label:Hide()
                m.hotLabel:Hide()
            end
        end
    end
    for n = ti, #P.ticks do P.ticks[n]:Hide() end
    -- for tests: the crosses (and the chosen ring), each land's figures by
    -- its place (nil for the chosen land), every name (the chosen one too)
    P.crossBoxes, P.figBoxes, P.labelBoxes, P.crosses = crosses, figs, labels, #placed
    for n = #placed + 1, #P.marks do
        local m = P.marks[n]
        LG.Show(m.k, false) m.d:Hide() m.label:Hide() m.hot:Hide() m.hotLabel:Hide()
    end
    P.ring:SetShown(ring)
    P.placed = placed
end

---------------------------------------------------------------------------
-- Right: the lands on a sheet, the chosen land's account
---------------------------------------------------------------------------

local function BuildRight(R)
    local g = G.list
    P.sheet = Book.Sheet(R, g.sheet, g.win, g.cord)
    local ch = P.sheet.child
    P.heads = { LG.Head(ch, 11, FADED), LG.Head(ch, 11, FADED) }
    P.rows = {}
    local h = G.land
    P.title = Book.Caps(R, "morph", h.px, RUBRIC, { ratio = 0.78, track = 0.6, shadow = SHADOW })
    Book.Ornament(R, RCX, h.head + 13, 100)
    P.figs, P.caps, P.dividers = {}, {}, {}
    for i = 1, 3 do
        local fs = Book.Bold(Str(R, "garb", h.figPx, RUBRIC))
        Book.Shadow(fs, SHADOW)
        P.figs[i], P.caps[i] = fs, LG.Head(R, 11, FADED)
        if i > 1 then P.dividers[i - 1] = Book.Rect(R, "ARTWORK", RUBRIC, 0.35, 0, h.rule[1], 1, h.rule[2]) end
    end
    P.reck = {}
    for i = 1, 6 do P.reck[i] = LG.Row(R, 17, 19, nil, nil, nil, true) end
    P.topLabel = Str(R, "friz", 16, INK)
    Set(P.topLabel, "Slain most here")
    P.topName = LG.NameStr(R, 17)
    P.topCount = Book.Bold(Str(R, "garb", 17, RUBRIC))
    -- no foe to name ("none yet", the account view's "this character
    -- only"): a row like the others, the words as its value, right-aligned
    P.topRow = LG.Row(R, 16, 17, nil, nil, nil, true)
    P.topHot = LG.Hot(R, function(self) if not self.f then return false end LG.FoeTip(self.f, self.e) end,
        function(self) if self.f and ns.Grudge.Get(self.f) then LG.OpenGrudge(self.f) end end)
end

local function ListRow(i)
    local r = P.rows[i]
    if not r then
        local g = G.list
        local ch, ox, oy = P.sheet.child, g.win[1], g.win[2]
        r = HotLand(ch)
        r.band = Book.Band(r, ch, ox, oy, LG.BAND, 70 / 255)
        r.hover = Book.Band(r, ch, ox, oy, { 110, 74, 34 }, 40 / 255)
        r.pointer = Book.Chevron(r, ch, ox, oy)
        r.name = Str(r, "gari", g.px, INK)
        r.pick = Book.Bold(Str(r, "friz", g.px, RUBRIC))   -- the chosen land's name
        r.k = LG.Num(r, 18, INK, ch, ox, oy)
        r.d = LG.Num(r, 17, INK, ch, ox, oy)
        P.rows[i] = r
    end
    return r
end

local function LayList(cont)
    local g = G.list
    local s, sheet = P.s, P.sheet
    local ch, ox, oy = sheet.child, g.win[1], g.win[2]
    sheet:Clear()
    LG.HeadPair(P.heads[1], "KILLS", g.kills, P.heads[2], "DEATHS", g.deaths, g.heads, ch, ox, oy)
    local c = s.continents[cont]
    local y = g.first
    local lands = c and c.lands or {}
    for i, id in ipairs(lands) do
        local l, r = s.lands[id], ListRow(i)
        r.land, r.y = id, y
        local chosen = id == state.land
        Book.Box(r, g.band[1], y - 19, g.band[2], y + 6, ch, ox, oy)
        if chosen then r.band:Set(g.band[1], g.band[2], y - 19, y + 6, true, true) else r.band:Hide() end
        local hov = P.hoverId == id and not chosen
        if hov then r.hover:Set(g.band[1], g.band[2], y - 19, y + 6, true, true) else r.hover:Hide() end
        r.pointer:SetShown(hov)
        if hov then r.pointer:Set(false, g.band[1] + 1, y - 4) end
        local name = ns.MapName(id) or "?"
        Set(r.name, name)
        Set(r.pick, name)
        r.name:SetShown(not chosen)
        LG.Show(r.pick, chosen)
        Book.Color(r.name, Fought(l) and INK or FADED)
        Put(r.pick, g.name, y, "l", ch, ox, oy)
        Put(r.name, g.name, y, "l", ch, ox, oy)
        r.k:Set(l.kills, g.kills, y, "r")
        r.d:Set(l.deaths, g.deaths, y, "r")
        sheet:Add(r, y - 19 - oy, y + 6 - oy)
        r:Show()
        y = y + g.step
    end
    for i = #lands + 1, #P.rows do P.rows[i]:Hide() end
    sheet:SetContent(#lands > 0 and (y - g.heads + 12) or 0)
end

-- This character's foe slain most here, with class and level from the marks.
local function TopFoe(id, top)
    if top.circle then return { c = top.c, lv = top.lv, ra = top.ra, gu = top.gu, n = top.n } end
    local z = db and db.maps and db.maps[id]
    for _, m in ipairs(z and z.marks or {}) do
        if m[4] == "kill" and ((top.f and m.f == top.f) or (not top.f and m.n == top.n)) then
            return { c = m.c, lv = m.lv, ra = m.ra, gu = m.gu, n = m.n }
        end
    end
    return { n = top.n }
end

local function LayLand(ctx)
    local h, id = G.land, state.land
    local l = id and P.s.lands[id]
    local shown = l ~= nil
    P.title:Set(shown and (ns.MapName(id) or "?") or "", RCX, h.head, "m")
    local figs = { { l and l.kills or 0, "SLAIN HERE" }, { l and l.deaths or 0, "FALLEN HERE" }, { l and l.best or 0, "BEST STREAK" } }
    -- a circle knows only the streaks a death ended: no "0 best streak"
    -- under kills; the other two close the gap (3.9.0)
    if ctx.circle and (l and l.best or 0) <= 0 then figs[3] = nil end
    local third = (RR - R0) / #figs
    -- the rules between the figures follow their count (two in a circle
    -- view, test4: a rule at the old third cut "SLAIN HERE"), and a hidden
    -- figure takes its faux-bold twin with it (test4: "5 1", a streak's
    -- figure left from the view before)
    for i, rule in ipairs(P.dividers) do
        rule:SetShown(i < #figs)
        if i < #figs then
            local x = math.floor(R0 + third * i)
            Book.Box(rule, x, h.rule[1], x + 1, h.rule[2])
        end
    end
    for i = 1, 3 do
        local f = figs[i]
        LG.Show(P.figs[i], f ~= nil)
        P.caps[i]:SetShown(f ~= nil)
        if f then
            local cx = R0 + third * (i - 1) + third / 2
            Set(P.figs[i], tostring(f[1]))
            Put(P.figs[i], cx, h.figs, "m")
            P.caps[i]:Set(f[2], cx, h.caps, "m")
        end
    end
    local function V(v, fmt)
        if not v or v == 0 then return "none", true end
        return fmt and fmt:format(v) or LG.Comma(v), false
    end
    local rows = {
        { "Different foes slain here", l and l.foes, nil, nil, "foes" },
        { "Fell to the wilds here", l and l.wilds, nil, nil, "wilds" },
        { "Miles travelled here", l and l.yards and l.yards / 1760 or 0, "%.1f", nil, "yards" },
        { "Enemies sighted here", l and l.sightings, nil, nil, "sightings" },
        { "Guildmates' kills here", l and l.gkills, nil, nil, "gkills" },
        { "Corpse runs here", l and l.runs, nil, "none yet", "runs" },
    }
    -- a circle's log answers only some rows: the rest are left out and
    -- what follows moves up
    local y = h.rows
    for i, r in ipairs(rows) do
        if LG.Answers(P.s, "land", r[5]) then
            local v, quiet = V(r[2], r[3])
            if i == 3 and l and l.yards and l.yards > 0 and l.yards / 1760 < 0.05 then v, quiet = "none", true end
            if quiet and r[4] then v = r[4] end
            if i == 1 and ctx.account then v, quiet = "this character only", true end
            P.reck[i]:Set(r[1], v, h.x0, h.x1, y, quiet)
            y = y + h.step
        else
            P.reck[i]:Hide()
        end
    end
    y = y + h.top
    local x = h.x0 + Wpx(P.topLabel) + 12
    local top = not ctx.account and l and l.top
    if top and ctx.circle then top.circle = true end
    P.topLabel:SetShown(top and true or false)
    LG.Show(P.topCount, top and true or false)
    if top then
        P.topRow:Hide()
        Put(P.topLabel, h.x0, y, "l")
        local e = TopFoe(id, top)
        local w = P.topName:Set(LG.Name(top.f) or top.n or "Unknown", e.c, nil, x, y, h.x1 - x - 40)
        Set(P.topCount, "\195\151" .. top.count)
        Put(P.topCount, x + w + 6, y, "l")
        P.topHot.f, P.topHot.e = top.f, e
        Book.Box(P.topHot, x, y - 16, x + w, y + 5)
        P.topHot:Show()
    else
        P.topName:Hide()
        P.topHot:Hide()
        P.topRow:Set("Slain most here", ctx.account and "this character only" or "none yet", h.x0, h.x1, y, true)
    end
end

---------------------------------------------------------------------------

local function Pick(s)
    local conts = s.continents or {}
    local cont = state.cont
    if not cont then
        local here = C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player")
        cont = here and (ns.Ledger.ContinentOf(here) or (here == 1414 or here == 1415) and here) or nil
        if cont ~= 1414 and cont ~= 1415 then
            local best = -1
            for id, c in pairs(conts) do if c.kills + c.deaths > best then cont, best = id, c.kills + c.deaths end end
        end
        cont = (cont == 1414 or cont == 1415) and cont or 1415
    end
    local c = conts[cont]
    local land = state.land
    if not (land and s.lands[land] and c) then land = nil end
    if land then
        local on = false
        for _, id in ipairs(c.lands) do if id == land then on = true end end
        if not on then land = nil end
    end
    if not land and c then land = c.bloodiest or c.lands[1] end
    state.cont, state.land = cont, land
end

local function Build(F)
    P = { L = F.L }
    LG.LANDS.P = P
    BuildLeft(F.L)
    BuildRight(F.R)
end

local function Render(F, ctx)
    P.s = ctx.s
    -- a circle's lands are everyone's (Claude's call: "Our Lands")
    P.head:Set(ctx.circle and "Our Lands" or "My Lands", CX, LG.G.head.y, "m")
    -- the account view and this character's share a choice only while the
    -- land exists in both
    Pick(ctx.s)
    local sw = G.switch
    P.conts:Set({ sw.conts[1][2], sw.conts[2][2] }, state.cont == sw.conts[1][1] and 1 or 2)
    local pic = LayArt(state.cont)
    P.pic = pic
    -- the key says what the marks mean (3.10: names and figures on the political map)
    Set(P.key, P.political and "Under each name: foes slain \226\128\147 times fallen. Choose a land."
        or "Beside each cross: slain \194\183 fallen. Choose a land to open its account.")
    LayMarks(state.cont, pic)
    LayList(state.cont)
    LayLand(ctx)
    Hover(P.hoverId, P.hoverId ~= nil)
end

-- 3.10: one half of the My Lands spread (War); ChronLedgerTravels.lua puts
-- it together with Travels and registers the spread
LG.LANDS.spread = { Build = Build, Render = Render, only = { 793, 652 } }   -- 652: under the land, 12 px lower with it
LG.LANDS.PageSwitch = PageSwitch
LG.LANDS.Hover = Hover
