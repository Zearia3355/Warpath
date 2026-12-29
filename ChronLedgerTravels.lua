-- Warpath: the Ledger's fifth spread (3.9.0): My Travels
-- Joe's brief (2026-12-16, thread "Rethink the map roads feature"): your
-- travel etched into the map, which lands you travel through and which
-- dungeons you run. Built from My Lands (ChronLedgerLands.lua): the same
-- continent print, switch, sheet and account, with ink roads from every
-- land (darker with use, the lesser ones dotted), a portcullis at each
-- dungeon you ran, the lands by miles, and the chosen land's deeds (Deeds.lua).
-- Approved mock: /mnt/project-files/roads-atlas/round3/ (Joe, 08:17Z),
-- "Most hunted" per the art director (18:42Z). Look: visual-language 10a.
-- This character only: roads and deeds are per character.
local ADDON, ns = ...
local Book, LG, Chron = ns.Book, ns.ChronLedger, ns.Chron
local Put, Set, Str, Wpx = Book.Put, Book.Set, Book.Str, Book.Wpx
local INK, FADED, RUBRIC, SHADOW = Book.INK, Book.FADED, Book.RUBRIC, Book.SHADOW
local L0, LR, CX, R0, RR, RCX = LG.G.L0, LG.G.LR, LG.G.CX, LG.G.R0, LG.G.RR, LG.G.RCX

local db, myFull
ns.OnBind(function() db, myFull = ns.db, ns.myFull end)

local Atlas = ns.Atlas
local CITY = Atlas.CITY

-- the spread's body line: where the first content under the Ledger's title
-- starts (146, the switch's top), and where an untitled page starts (A2)
local BODY = Book.TOP.body
local G = {
    -- the continent switch: the kit's (as the footer's), centred here
    -- 3.10: the continents right of centre, the War / Travels buttons left (one row)
    switch = { cx = 366, modeCx = 170, cx0 = 299, groupGap = 20, room = { 96, 502 }, cy = 167, top = 158, y = 174, conts = { { 1414, "Kalimdor" }, { 1415, "Eastern Kingdoms" } } },
    -- the picture ends 20 px above the key's baseline
    -- 3.9.0: the print 5 px shorter and the key 5 px higher (446, 646 before),
    -- clear of the stacked switch, the 20 px between them kept
    -- 3.9.0 (art director): the map sits on a plate (style guide 6i/6l),
    -- 12 px clear all round, centred on the frame's axis (x 299)
    map = { maxw = 380, maxh = 400, top = 204, cx = 299, plate = 12 },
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
             chosenPx = 12, tick = 9, hover = 5, labelH = 16, air = 2 },
    key = 641,
    -- 3.9.0 (Joe, 2026-12-17): TIME (time spent there) replaces RUNS beside
    -- MILES; its "12h 05m" needs the room, so both columns moved
    -- the right page has no title: the list starts at the spread's body line,
    -- level with the left page's first content (the switch), never in the
    -- top margin (Book.TOP rule, test13 A2); the land below 36 px lower, its
    -- gap under the list 6 px shorter
    list = { sheet = { 592, BODY, 995, BODY + 184 }, win = { 594, BODY + 4, 993, BODY + 180 }, cord = { 986, BODY + 10, BODY + 174 },
             heads = BODY + 22, first = BODY + 46, step = 25, name = 606, kills = 872, deaths = 964, px = 17,
             band = { 596, 980 } },
    land = { head = 376, px = 23, figs = 440, figPx = 38, caps = 460, rule = { 412, 466 }, rows = 496, step = 24,
             x0 = 610, x1 = 987, top = 10 },
}
LG.TRAVELS = G

-- its own choice of continent and land (My Lands keeps its own)
local state = { }
G.state = state
local P
local TOP = {}

local SEPIA = { 60, 40, 18 }
local DOOR = { 58, 32, 10 }
local CHOSEN = { 150, 34, 16 }
-- The map's layers (test13 T3): the road ink just over the print (ARTWORK
-- 6), then on OVERLAY the doors (2 to 4), the chosen land's ring and
-- lozenge (5) and the words (6). Names stand straight on the print, with no
-- paper halo (Joe, 3.9.0 test14: it read as white haze; style guide 10a);
-- the road strokes through a name's box are knocked out instead.
local LAYER = { road = 6, mark = 5, words = 6 }

-- Does the stretch a-b pass through the box (Liang-Barsky clipping)?
local function Crosses(ax, ay, bx, by, x0, y0, x1, y1)
    local t0, t1, dx, dy = 0, 1, bx - ax, by - ay
    for _, e in ipairs({ { -dx, ax - x0 }, { dx, x1 - ax }, { -dy, ay - y0 }, { dy, y1 - ay } }) do
        local pp, q = e[1], e[2]
        if pp == 0 then
            if q < 0 then return false end
        else
            local r = q / pp
            if pp < 0 then if r > t1 then return false elseif r > t0 then t0 = r end
            else if r < t0 then return false elseif r < t1 then t1 = r end end
        end
    end
    return true
end
G.Crosses = Crosses

local function OnPic(id, cont, pic, x, y)
    local ok, l, r, t, b = pcall(C_Map.GetMapRectOnMap, id, cont)
    if not (ok and l and r and r - l > 0) then return end
    local crop = pic[5]
    local fx, fy = l + x * (r - l), t + y * (b - t)
    return pic[1] + (fx - crop[1]) / (crop[2] - crop[1]) * pic[3], pic[2] + (fy - crop[3]) / (crop[4] - crop[3]) * pic[4]
end
local function Ink(i, ax, ay, bx, by, w, a, col)
    local t = P.strokes[i]
    if not t then t = P.map:CreateTexture(nil, "OVERLAY") P.strokes[i] = t end
    -- roads just over the print; the chosen land's lozenge over the
    -- names' layer (test13 T3)
    if col then t:SetDrawLayer("OVERLAY", LAYER.mark) else t:SetDrawLayer("ARTWORK", LAYER.road) end
    local r, g, b = Book.RGB(col or SEPIA)
    t:SetColorTexture(r, g, b, a)
    LG.Line(t, ax, ay, bx, by, w, P.L)
    t:Show()
    return i + 1
end
-- A lesser road as dots: short dashes along it
local function Dotted(si, ax, ay, bx, by, w, al)
    local dx, dy = bx - ax, by - ay
    local len = math.sqrt(dx * dx + dy * dy)
    if len < 0.5 then return si end
    w = math.max(w, 1.4)        -- art director: dots no thinner than 1.4
    local dash, gap = 3, 2.5
    local d = 0
    while d < len do
        local e = math.min(len, d + dash)
        si = Ink(si, ax + dx * d / len, ay + dy * d / len, ax + dx * e / len, ay + dy * e / len, w, al)
        d = e + gap
    end
    return si
end

local function OnCont(id, cont)
    for _, z in ipairs(G.zones[cont] or {}) do if z == id then return true end end
    return false
end

-- A dungeon's door (art director, 3.9.0: the Atlas roundel's weight): a
-- paper roundel edged in ink, and on it a printed portcullis (an arch,
-- three bars, a crossbar) above the roads' ink.
local PAPER = { 238, 222, 186 }
local function DoorInk(i, ax, ay, bx, by, w, a)
    local t = P.doorInk[i]
    if not t then t = P.map:CreateTexture(nil, "OVERLAY", nil, 4) P.doorInk[i] = t end
    local r, g, b = Book.RGB(DOOR)
    t:SetColorTexture(r, g, b, a)
    LG.Line(t, ax, ay, bx, by, w, P.L)
    t:Show()
    return i + 1
end
local function Roundel(n, x, y)
    local R = P.doorDisc[n]
    if not R then
        R = { face = LG.Disc(P.map, PAPER, 1, "OVERLAY", 2), edge = LG.Ring(P.map, 16, "OVERLAY", 3) }
        P.doorDisc[n] = R
    end
    LG.SetDisc(R.face, x, y, 9.5, P.L)
    R.face:Show()
    R.edge:Set(x, y, 9.5, INK, 0.85, 1.4, P.L)
    R.edge:SetShown(true)
end
local function Portcullis(di, x, y)
    local R = 5
    local pts = {}
    for k = 0, 6 do local a = math.pi * k / 6 pts[#pts + 1] = { x - R * math.cos(a), y - 1 - R * math.sin(a) } end
    for k = 1, 6 do di = DoorInk(di, pts[k][1], pts[k][2], pts[k + 1][1], pts[k + 1][2], 1.8, 1) end
    di = DoorInk(di, x - R, y - 1, x - R, y + R, 1.8, 1)
    di = DoorInk(di, x + R, y - 1, x + R, y + R, 1.8, 1)
    di = DoorInk(di, x - R - 1.5, y + R, x + R + 1.5, y + R, 2, 1)
    for _, bx in ipairs({ x - 2, x, x + 2 }) do di = DoorInk(di, bx, y - 4, bx, y + R, 1.3, 1) end
    return DoorInk(di, x - R, y + 1, x + R, y + 1, 1.3, 1)
end

local function DoorTip(self)
    local d, DG = self.door, ns.ChronDungeons
    if not d then return false end
    -- the dungeon as its own tab knows it, else what the atlas has
    local o = DG and DG.MyPlace and DG.MyPlace(d.id)
    if o then return DG.DungeonTip(o) end
    local T = Book.Tip
    T.Title(d.name)
    T.What(ns.MapName(d.zone) or "?")
    T.Rule()
    T.Fig("Runs", d.runs, T.HEAD)
    T.Fig("Bosses slain", d.bosses)
    if d.deaths > 0 then T.Fig("Deaths", d.deaths, T.DEATH) end
    if d.best then T.Fig("Fastest", (d.bestOld and "about " or "") .. math.max(1, math.floor(d.best / 60 + 0.5)) .. "m") end
    if d.last then T.Fig("Last run", T.Day(d.last)) end
end

local function Roads(si, cont, pic)
    P.roadSegs = {}
    for id, z in pairs(db.maps or {}) do
        if not CITY[id] then
            Atlas.Stretches(z, function(x1, y1, x2, y2, L)
                local ax, ay = OnPic(id, cont, pic, x1, y1)
                local bx, by = OnPic(id, cont, pic, x2, y2)
                if ax and bx then
                    local w, al = Atlas.Weight(L)
                    local first = si
                    if L < Atlas.LESSER then si = Dotted(si, ax, ay, bx, by, w, al)
                    else si = Ink(si, ax, ay, bx, by, w, al) end
                    P.roadSegs[#P.roadSegs + 1] = { first, si - 1, ax, ay, bx, by }
                end
            end)
        end
    end
    P.doors = {}
    local n, di = 0, 1
    for _, d in ipairs(Atlas.Doors()) do
        if OnCont(d.zone, cont) then
            local x, y = OnPic(d.zone, cont, pic, d.x, d.y)
            if x then
                n = n + 1
                Roundel(n, x, y)
                di = Portcullis(di, x, y)
                local hot = P.doorHot[n]
                if not hot then
                    hot = LG.Hot(P.map, DoorTip)
                    P.doorHot[n] = hot
                    Book.Hover.Mark(hot, P.map, { at = function() return hot.x, hot.y, 12 end })
                end
                hot.door, hot.x, hot.y = d, x, y
                Book.Box(hot, x - 10, y - 10, x + 10, y + 10, P.L)
                hot:Show()
                P.doors[#P.doors + 1] = { name = d.name, runs = d.runs, x = x, y = y, zone = d.zone }
            end
        end
    end
    for k = n + 1, #P.doorHot do P.doorHot[k]:Hide() end
    for k = n + 1, #P.doorDisc do P.doorDisc[k].edge:SetShown(false) P.doorDisc[k].face:Hide() end
    for k = di, #P.doorInk do P.doorInk[k]:Hide() end
    return si
end

local function Choose(cont, land)
    state.cont, state.land = cont, land
    Book.Sound("pick")
    Chron.Render()
end

local function LandTip(self)
    LG.LandTip(self.land, self.land and P.s.lands[self.land], { s = P.s, own = true, travel = true,
        hint = self.land ~= state.land and "Click to open its account" or nil })
end

-- Hover: the land's row and its shape on the map light together, whichever
-- the mouse is on (Book.Hover; silent from the map).
local function Hover(id, on)
    P.hoverId = on and id or nil
    for _, r in ipairs(P.rows or {}) do
        Book.Hover.Light(r, on and r:IsShown() and r.land == id or false, true)
    end
    if P.political then
        P.hoverRing:SetShown(false)
        P.pmap:Hover(on and id or nil)
        return
    end
    local sp = on and P.spots and P.spots[id]
    P.hoverRing:SetShown(sp and id ~= state.land and true or false)
    if sp and id ~= state.land then P.hoverRing:Set(sp.x, sp.y, sp.r + G.mark.hover, RUBRIC, 0.85, 1.6, P.L) end
end

local function HotLand(parent)
    local b = LG.Hot(parent, LandTip, function(self) Choose(state.cont, self.land) end)
    b:SetScript("OnEnter", function(self)
        Hover(self.land, true)
        if GameTooltip then
            Book.Tip.Open(self, "ANCHOR_RIGHT")
            LandTip(self)
            Book.Tip.Show()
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

local function BuildLeft(L)
    P.head = LG.Heading(L, "My Travels", CX, LG.G.head.y)
    local sw = G.switch
    P.conts = PageSwitch(L, sw.cx, sw.y, function(i)
        local id = sw.conts[i][1]
        if state.cont ~= id then
            local cont = P.s.continents[id]
            Choose(id, nil)
        end
    end)
    P.contBtns = P.conts.halves
    P.map = CreateFrame("Frame", nil, L)
    P.map:SetAllPoints(L)
    -- the plate under the print: raised stock and the printed double rule
    local under = CreateFrame("Frame", nil, L)
    under:SetAllPoints(L)
    under:SetFrameLevel(math.max(0, L:GetFrameLevel() - 1))
    P.plate, P.plateRule = Book.Raised(under, "sheet"), Book.Frame(under)
    P.mask = P.map:CreateMaskTexture()
    P.mask:SetTexture(Book.ART .. "map-mask", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    P.art, P.strokes, P.marks, P.ticks, P.doorHot, P.doorInk, P.doorDisc = {}, {}, {}, {}, {}, {}, {}
    P.ring = LG.Ring(P.map, 32, "OVERLAY", LAYER.mark)
    P.hoverRing = LG.Ring(P.map, 28, "OVERLAY", LAYER.mark)
    P.hoverRing:SetShown(false)
    P.chosenName = Book.Caps(P.map, "friz", G.mark.chosenPx, RUBRIC, { track = 1.2, layer = "OVERLAY", sub = LAYER.words })
    -- 3.10: the political map, as War's (LedgerLandsMap.lua)
    P.pmap = LG.LANDMAP.New(P.map, L, {
        pick = function(id) if id ~= state.land and P.listed and P.listed[id] then Choose(state.cont, id) end end,
        hover = function(id) Hover(id, id ~= nil) end,
        tip = function(id) LandTip({ land = id }) end,
    })
    local key = Str(L, "gari", 15, Book.FADED2)
    Set(key, "Inked: the ways you travel, darker with use. Doors: dungeons run.")
    Put(key, CX, G.key, "m")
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
    return { math.max(0, l - 3.2 * m), math.min(1, r + m), math.max(0, t - my), math.min(1, b + my) }
end

-- The continent's tiles cut to the landmass; returns the picture's rect.
local function LayArt(cont)
    local crop = Crop(cont)
    local m = G.map
    P.political = LG.LANDMAP.Data(cont) ~= nil
    if P.political then
        -- 3.10: the political print on the plate My Lands' War side uses (its
        -- picture 382 x 399 from 206), so the map doesn't move when you switch
        local LM, W = LG.LANDMAP, LG.LANDS.map
        local x0, y0 = math.floor(W.cx - LM.PW / 2 + 0.5), W.top
        P.plate:Set(x0 - W.pad, y0 - W.pad, x0 + LM.PW + W.pad, y0 + LM.PH + W.pad)
        if Book.RAISED.frame then P.plateRule:Set(x0 - W.pad, y0 - W.pad, x0 + LM.PW + W.pad, y0 + LM.PH + W.pad) else P.plateRule:SetShown(false) end
        for n = 1, #P.art do P.art[n]:Hide() end
        return P.pmap:Lay(cont, x0, y0)
    end
    P.pmap:Hide()
    local lw, lh = 1002 * (crop[2] - crop[1]), 668 * (crop[4] - crop[3])
    local k = math.min(m.maxw / lw, m.maxh / lh)
    local pw, ph = lw * k, lh * k
    local x0, y0 = m.cx - pw / 2, m.top
    Book.Box(P.mask, x0, y0, x0 + pw, y0 + ph, P.L)
    local c = m.plate
    P.plate:Set(x0 - c, y0 - c, x0 + pw + c, y0 + ph + c)
    if Book.RAISED.frame then P.plateRule:Set(x0 - c, y0 - c, x0 + pw + c, y0 + ph + c) else P.plateRule:SetShown(false) end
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

local function Mark(i)
    local m = P.marks[i]
    if not m then
        m = { k = Book.Bold(Str(P.map, "garb", G.mark.kpx, INK, "OVERLAY", LAYER.words)),
              d = Str(P.map, "garb", G.mark.dpx, Book.FADED2, "OVERLAY", LAYER.words),
              label = Str(P.map, "gari", G.mark.labelPx, G.mark.label, "OVERLAY", LAYER.words),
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
            for _, o in ipairs(taken) do cost = cost + Overlap(b, o) end
            if cost == 0 then return t, b end
            if not bestCost or cost < bestCost then best, bestCost = { t, b }, cost end
        end
    end
    if best then return best[1], best[2] end
end

-- A label's place near its mark (Claude's call on the order): below, above,
-- left, right of its figures, the four corners, at three distances out;
-- slid sideways to stay inside the picture. A label's box is the italic's
-- real height (ascenders to descenders: the test7 boxes were 14 px for a
-- 16 px line, and in game names sat on figures).
local function PlaceLabel(p, w, taken, pic)
    local h, x, y, r = G.mark.labelH, p.x, p.y, p.r
    w = w + 2                                   -- the italic's overhang
    local tries = {}
    for _, d in ipairs({ 3, 11, 21 }) do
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
    local function Inside(b) return b[2] >= y0 and b[4] <= y1 end
    -- test13 T3: names sat on the inked routes. Of the places clear of
    -- every mark and name, take the first that no road crosses, else the
    -- one fewest cross (the knock-out clears what's left)
    local clear, fewest
    for _, t in ipairs(tries) do
        local b = Box(t)
        if Inside(b) then
            local hit = false
            for _, o in ipairs(taken) do if o and Overlap(b, o) > 0 then hit = true break end end
            if not hit then
                local n = 0
                for _, sg in ipairs(P.roadSegs or {}) do
                    if Crosses(sg[3], sg[4], sg[5], sg[6], b[1] - 3, b[2] - 2, b[3] + 3, b[4] + 2) then n = n + 1 end
                end
                if n == 0 then return b end
                if not fewest or n < fewest then clear, fewest = b, n end
            end
        end
    end
    if clear then return clear end
    local _, box = Best(tries, Box, taken, Inside)
    return box or Box({ x - w / 2, y + r + 3 })
end

-- Where a land's figures go: (x, baseline) and their box (the figures' cap
-- height; digits have no descenders).
local function FigureSpot(p, fw, taken, pic)
    local x, y, r = p.x, p.y, p.r
    local tries = {}
    for _, d in ipairs({ 5, 13 }) do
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
    local t, box = Best(tries, Box, taken, function(b)
        return b[1] >= pic[1] + inset and b[3] <= pic[1] + pic[3] - inset and b[2] >= pic[2] + inset
            and b[4] <= pic[2] + pic[4] - inset end)
    if t then return t[1], t[2], box end
    return x + r + 5, y + 5, { x + r + 4, y - 7, x + r + 6 + fw, y + 9 }
end

-- A leader tick from a label set apart from its cross (the mock's Mount
-- Hyjal): from the label's nearest edge toward the cross, stopping short.
local function Tick(i, p, box)
    local t = P.ticks[i]
    if not t then t = P.map:CreateTexture(nil, "OVERLAY", nil, LAYER.words) P.ticks[i] = t end
    local nx = math.max(box[1], math.min(p.x, box[3]))
    local ny = math.max(box[2], math.min(p.y, box[4]))
    local dx, dy = p.x - nx, p.y - ny
    local d = math.sqrt(dx * dx + dy * dy)
    if d < p.r + G.mark.tick then return i end
    -- a name right beside its own figures needs no tick (it would cross them)
    local f = p.fig
    if f and Overlap(box, f, 8) > 0 then return i end
    local ux, uy = dx / d, dy / d
    t:SetColorTexture(Book.RGB(INK))
    t:SetAlpha(0.55)
    LG.Line(t, nx + ux * 2, ny + uy * 2, p.x - ux * (p.r + 3), p.y - uy * (p.r + 3), 1, P.L)
    return i + 1
end

local function LayMarks(cont, pic)
    local s = P.s
    local c = s.continents[cont]
    local placed, si = {}, 1
    P.spots = {}
    si = Roads(si, cont, pic)
    if P.political then
        -- 3.10: every land named on the print, each coloured by its miles (full at the
        -- continent's most travelled); the chosen land outlined in rubric. The
        -- roads and doors stay as they were.
        for n = si, #P.strokes do P.strokes[n]:Hide() end
        for _, m in ipairs(P.marks) do
            LG.Show(m.k, false) m.d:Hide() m.label:Hide() m.hot:Hide() m.hotLabel:Hide()
        end
        for _, t in ipairs(P.ticks) do t:Hide() end
        P.ring:SetShown(false)
        P.chosenName:SetShown(false)
        local most, strength = 0, {}
        for _, id in ipairs(c and c.lands or {}) do most = math.max(most, s.lands[id].yards or 0) end
        for _, id in ipairs(c and c.lands or {}) do
            local y = s.lands[id].yards or 0
            if not CITY[id] and y > 1760 and most > 0 then strength[id] = y / most end
        end
        P.pmap:Paint({ strength = strength, chosen = state.land })
        P.crossBoxes, P.figBoxes, P.labelBoxes, P.crosses, P.placed = {}, {}, P.pmap.boxes, 0, {}
        return
    end
    local order = {}
    for _, id in ipairs(c and c.lands or {}) do if not CITY[id] and (s.lands[id].yards or 0) > 0 then order[#order + 1] = id end end
    table.sort(order, function(a, b) return s.lands[a].yards > s.lands[b].yards end)
    TOP = {}
    for i = 1, math.min(6, #order) do TOP[order[i]] = true end
    TOP[state.land] = true
    for _, id in ipairs(c and c.lands or {}) do
        local l = s.lands[id]
        if TOP[id] then
            local x, y = Spot(id, cont, pic)
            if x then
                local r = 3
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
    local ring, chosenBox = false, nil
    for _, p in ipairs(placed) do
        local rr = p.id == state.land and p.r + G.mark.ring + 1 or p.r + 2
        crosses[#crosses + 1] = { p.x - rr, p.y - rr, p.x + rr, p.y + rr }
        if p.id == state.land then
            P.ring:Set(p.x, p.y, p.r + G.mark.ring, RUBRIC, 1, 2, P.L)
            for k = 0, 5 do
                local d = 4.5 - k * 0.8
                si = Ink(si, p.x - d, p.y, p.x, p.y - d * 1.3, 1.4, 1, CHOSEN)
                si = Ink(si, p.x, p.y - d * 1.3, p.x + d, p.y, 1.4, 1, CHOSEN)
                si = Ink(si, p.x + d, p.y, p.x, p.y + d * 1.3, 1.4, 1, CHOSEN)
                si = Ink(si, p.x, p.y + d * 1.3, p.x - d, p.y, 1.4, 1, CHOSEN)
            end
            ring = true
            -- its name in capitals under the ring, kept inside the picture;
            -- 3.9.0 (test13 T3): 3 px lower, the caps 8 px clear of the
            -- ring's outer edge (they read as touching in game)
            local ny = p.y + p.r + G.mark.ring + 19
            local name = (ns.MapName(p.id) or "?"):upper()
            local w = Book.Measure("friz", G.mark.chosenPx, name) * 1.15
            local lo, hi = pic[1] + G.inset + w / 2, pic[1] + pic[3] - G.inset - w / 2
            local nx = math.max(lo, math.min(hi, p.x))
            w = P.chosenName:Set(name, nx, ny, "m", P.L)
            chosenBox = { nx - w / 2 - 2, ny - 11, nx + w / 2 + 2, ny + 3 }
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
            local ks, ds = "", ""
            local kw = Book.Measure("garb", G.mark.kpx, ks) + 1
            local fw = 6 + kw + Book.Measure("garb", G.mark.dpx, ds)
            local others = { chosenBox }
            for k, o in ipairs(crosses) do if k ~= n then others[#others + 1] = o end end
            for _, o in pairs(figs) do others[#others + 1] = o end
            local fx, by, box = FigureSpot(p, fw, others, pic)
            Set(m.k, ks)
            Put(m.k, fx, by, "l")
            LG.Show(m.k, true)
            Set(m.d, ds)
            Put(m.d, fx + 1 + kw, by, "l")
            m.d:Show()
            p.right = math.max(p.x + p.r, box[3])
            p.fig = box
            figs[n] = box
        end
    end
    local taken = { chosenBox }
    for _, b in ipairs(crosses) do taken[#taken + 1] = b end
    for _, b in pairs(figs) do taken[#taken + 1] = b end
    local labels, ti = {}, 1
    for n, p in ipairs(placed) do
        local m = Mark(n)
        m.hot.land, m.hotLabel.land = p.id, p.id
        Book.Box(m.hot, p.x - p.r - 3, p.y - p.r - 3, p.right, p.y + p.r + 3)
        m.hot:Show()
        if p.id == state.land then
            m.label:Hide()
            labels[#labels + 1] = chosenBox
            Book.Box(m.hotLabel, chosenBox[1], chosenBox[2], chosenBox[3], chosenBox[4])
            m.hotLabel:Show()
        else
            local name = ns.MapName(p.id) or "?"
            Set(m.label, name)
            local box = PlaceLabel(p, Book.Measure("gari", G.mark.labelPx, name), taken, pic)
            taken[#taken + 1] = box
            labels[#labels + 1] = box
            Put(m.label, box[1] + 1, box[2] + 12, "l")
            m.label:Show()
            ti = Tick(ti, p, box)
            Book.Box(m.hotLabel, box[1], box[2], box[3], box[4])
            m.hotLabel:Show()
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

-- The top level, when this character is at it (nil below)
local function AtCap()
    local ok, top = pcall(function() return GetMaxPlayerLevel and GetMaxPlayerLevel() end)
    top = ok and type(top) == "number" and top > 0 and top or 60
    local lv = UnitLevel and UnitLevel("player")
    return type(lv) == "number" and not ns.Secret(lv) and lv >= top and top or nil
end

-- A character from before 3.9.0 has miles older than its time, levels,
-- quests, gold and gear. The page doesn't say so; the tooltips do (Joe,
-- 2026-12-28: "I dont think we need to SAY that in the book").
local function TimeTip()
    local from = Atlas.From()
    if not from then return false end
    LG.RowTip("Time in each land", "Counted since " .. LG.Since(from) .. ". Your miles go back further.")
end

local COUNTED = { [1] = "Creatures slain here", [3] = "Times you levelled here", [4] = "Quests turned in here",
                  [5] = "Gold looted here", [6] = "Gear found here" }
local function CountTip(self)
    local from = Atlas.From()
    if self.row == 1 and self.none and AtCap() then
        LG.RowTip(COUNTED[1], "A creature counts when it gives you experience, so none count at the top level.")
    elseif from then
        LG.RowTip(COUNTED[self.row], "Counted since " .. LG.Since(from) .. ".")
    else
        return false
    end
end

local function BuildRight(R)
    local g = G.list
    P.sheet = Book.Sheet(R, g.sheet, g.win, g.cord)
    local ch = P.sheet.child
    P.heads = { LG.Head(ch, 11, FADED), LG.Head(ch, 11, FADED) }
    P.timeHot = LG.Hot(ch, TimeTip)
    Book.Box(P.timeHot, g.deaths - 44, g.heads - 13, g.deaths + 4, g.heads + 4, ch, g.win[1], g.win[2])
    P.rows = {}
    local h = G.land
    P.title = Book.Caps(R, "morph", h.px, RUBRIC, { ratio = 0.78, track = 0.6, shadow = SHADOW })
    Book.Ornament(R, RCX, h.head + 13, 100)
    P.figs, P.caps, P.dividers = {}, {}, {}
    for i = 1, 3 do
        local fs = Book.Bold(Str(R, "garb", h.figPx, INK))
        Book.Shadow(fs, SHADOW)
        P.figs[i], P.caps[i] = fs, LG.Head(R, 11, FADED)
        if i > 1 then P.dividers[i - 1] = Book.Rect(R, "ARTWORK", RUBRIC, 0.35, 0, h.rule[1], 1, h.rule[2]) end
    end
    P.reck = {}
    for i = 1, 6 do P.reck[i] = LG.Row(R, 17, 19) end
    P.reck[7] = LG.Row(R, 17, 19)
    -- hovers: the foes hunted here, the gear kept
    P.huntHot = LG.Hot(R, function(self) return P.HuntTip(self) end)
    P.gearHot = LG.Hot(R, function(self) return P.GearTip(self) end)
    -- test13 T2: "not counted here" rows say what the campaigns counted
    P.mobsHot = LG.Hot(R, function(self) return P.MissTip(self) end)
    P.goldHot = LG.Hot(R, function(self) return P.MissTip(self) end)
    P.mobsHot.field, P.goldHot.field = "mobs", "gold"
    -- the rows without a tip of their own say since when they count
    P.countHots = {}
    for i in pairs(COUNTED) do
        local b = LG.Hot(R, CountTip)
        b.row, P.countHots[i] = i, b
        Book.Hover.Row(b, { click = false, pad = 6 })
    end
    for _, h in ipairs({ P.huntHot, P.gearHot, P.mobsHot, P.goldHot }) do Book.Hover.Row(h, { click = false, pad = 6 }) end
end

local function ListRow(i)
    local r = P.rows[i]
    if not r then
        local g = G.list
        local ch, ox, oy = P.sheet.child, g.win[1], g.win[2]
        r = HotLand(ch)
        r.band = Book.Band(r, ch, ox, oy, LG.BAND, 70 / 255)
        Book.Hover.Row(r, { on = function() return r.land ~= state.land end })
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
    LG.HeadPair(P.heads[1], "MILES", g.kills, P.heads[2], "TIME", g.deaths, g.heads, ch, ox, oy)
    P.timeHot:SetShown(Atlas.From() ~= nil)
    local c = s.continents[cont]
    local y = g.first
    local lands = {}
    for _, id in ipairs(c and c.lands or {}) do if not CITY[id] and (s.lands[id].yards or 0) > 1760 then lands[#lands + 1] = id end end
    table.sort(lands, function(a, b) return s.lands[a].yards > s.lands[b].yards end)
    for i, id in ipairs(lands) do
        local l, r = s.lands[id], ListRow(i)
        r.land, r.y = id, y
        local chosen = id == state.land
        Book.Box(r, g.band[1], y - 19, g.band[2], y + 6, ch, ox, oy)
        if chosen then r.band:Set(g.band[1], g.band[2], y - 19, y + 6, true, true) else r.band:Hide() end
        Book.Hover.Refresh(r)
        local name = ns.MapName(id) or "?"
        Set(r.name, name)
        Set(r.pick, name)
        r.name:SetShown(not chosen)
        LG.Show(r.pick, chosen)
        Book.Color(r.name, INK)
        Put(r.pick, g.name, y, "l", ch, ox, oy)
        Put(r.name, g.name, y, "l", ch, ox, oy)
        r.k:Set(math.floor((l.yards or 0) / 1760 + 0.5), g.kills, y, "r")
        r.d:Set(Atlas.Time(Atlas.Secs(id)), g.deaths, y, "r")
        sheet:Add(r, y - 19 - oy, y + 6 - oy)
        r:Show()
        y = y + g.step
    end
    for i = #lands + 1, #P.rows do P.rows[i]:Hide() end
    sheet:SetContent(#lands > 0 and (y - g.heads + 12) or 0)
end

-- The foes hunted in a land, most first: { name, n }
local Missed
local function Hunted(st)
    local out = {}
    for name, n in pairs(st and st.foes or {}) do out[#out + 1] = { name, n } end
    table.sort(out, function(a, b) if a[2] ~= b[2] then return a[2] > b[2] end return a[1] < b[1] end)
    return out
end

-- test13 T2: what this land's campaigns counted that the land itself did
-- not. Creatures and coin were only tied to a land from the deeds recorder
-- on, and a zone change it missed sent some nowhere, while the open
-- campaign still counted them. So Hillsbrad read "none yet" beside its
-- campaign's 16 creatures. { mobs, gold, camps } summed over this
-- character's campaigns that passed through the land.
local function CampaignCounts(id)
    local out = { mobs = 0, gold = 0, camps = 0 }
    local ok, list = pcall(function() return ns.Campaign and ns.Campaign.List() end)
    for _, c in ipairs(ok and list or {}) do
        local pve = type(c.pve) == "table" and c.pve
        if pve and c.zones and c.zones[id] then
            out.mobs, out.gold = out.mobs + (pve.mobs or 0), out.gold + (pve.gold or 0)
            out.camps = out.camps + 1
        end
    end
    return out
end
G.CampaignCounts = CampaignCounts

-- The tip line under a "not counted here" row: what the campaigns counted
Missed = function(miss, field)
    local what = field == "mobs" and (miss.mobs == 1 and "1 creature" or (LG.Comma(miss.mobs) .. " creatures"))
        or Atlas.Coin(miss.gold)
    return (miss.camps == 1 and "Your campaign here counted " or "Your campaigns here counted ") .. what
        .. ", but not which land. Counts by land are complete from this version on."
end

local function MissTip(self)
    local miss, field = P.missed, self.field
    if not (miss and field and miss[field] > 0) then return false end
    LG.RowTip(field == "mobs" and "Creatures slain here" or "Gold looted here", Missed(miss, field))
end

-- Creature names only come from XP lines (the kill event hides them), so
-- this is a levelling stat: the tip says so, and at 60 the row is quiet.
local function HuntTip()
    local T, list = Book.Tip, Hunted(Atlas.Stat(state.land))
    T.Title("Hunted here while levelling")
    if #list == 0 then
        -- test13 T4: plain words, for players who don't know the jargon
        T.Note("A creature counts when it gives you experience, so none count at the top level.", true)
        local miss = P.missed
        if miss and miss.mobs > 0 then T.Note(Missed(miss, "mobs"), true) end
        return
    end
    T.Rule()
    for i, e in ipairs(list) do
        if i > 5 then T.Note("and " .. (#list - 5) .. " more") break end
        T.Bar(e[1], e[2] / list[1][2], LG.Comma(e[2]), i == 1 and T.HEAD or nil, T.WHAT, i > 1 and T.BAR.rest or nil)
    end
end

local function GearTip()
    local T, list = Book.Tip, Atlas.Gear(state.land)
    if #list == 0 then return false end
    T.Title("Gear found here and kept on")
    T.Rule()
    T.List(list, 6, function(d)
        local DG = ns.ChronDungeons
        T.Fig(Atlas.ItemName(d.item) or "?", T.Day(d.t), T.GREY, DG and DG.QualityColor and DG.QualityColor(d.q) or T.WHAT)
    end)
end

-- The rows' value fits beside its label and a few dots; else shorter.
local function Fits(label, value, x0, x1)
    return Book.Measure("friz", 17, label) + Book.Measure("garb", 19, value) + 40 <= x1 - x0
end

local function LayLand()
    local h, id = G.land, state.land
    local l = id and P.s.lands[id]
    P.title:Set(l and (ns.MapName(id) or "?") or "", RCX, h.head, "m")
    local st = id and Atlas.Stat(id)
    local figs = { { id and Atlas.Miles(id) or 0, "MILES HERE" }, { id and Atlas.Days(id) or 0, "DAYS VISITED" },
                   { id and Atlas.Runs(id) or 0, "DUNGEON RUNS" } }
    local third = (RR - R0) / #figs
    for i, rule in ipairs(P.dividers) do
        local x = math.floor(R0 + third * i)
        Book.Box(rule, x, h.rule[1], x + 1, h.rule[2])
        rule:Show()
    end
    for i = 1, 3 do
        local f = figs[i]
        local cx = R0 + third * (i - 1) + third / 2
        LG.Show(P.figs[i], true)
        P.caps[i]:SetShown(true)
        Set(P.figs[i], LG.Comma(f[1]))
        Put(P.figs[i], cx, h.figs, "m")
        P.caps[i]:Set(f[2], cx, h.caps, "m")
    end
    -- test13 T2: never "none yet" beside a campaign's own count for this
    -- land; say plainly that it wasn't counted here (the tip says more)
    local miss = id and CampaignCounts(id) or { mobs = 0, gold = 0, camps = 0 }
    local mobs, gold = st and st.mobs or 0, st and st.gold or 0
    miss.mobs = mobs <= 0 and miss.mobs or 0
    miss.gold = gold <= 0 and miss.gold or 0
    P.missed = miss
    -- the most hunted: "Name × N", the count to the tip if it won't fit,
    -- the name never cut. No name read (test13 T4, plain words, art
    -- director): kills the land missed say so; otherwise "none yet" (a
    -- kill is counted with its name, from the experience it gives)
    local hunted = Hunted(st)
    local hunt, huntQuiet
    if hunted[1] then
        hunt = hunted[1][1] .. " \195\151 " .. hunted[1][2]
        if not Fits("Most hunted", hunt, h.x0, h.x1) then hunt = hunted[1][1] end
    elseif miss.mobs > 0 then
        hunt, huntQuiet = "not counted here", true
    else
        hunt, huntQuiet = "none yet", true
    end
    -- gear kept: the newest piece's name, ", N more"
    local gear, gearQuiet = Atlas.Gear(id), false
    local gearText
    if gear[1] then
        gearText = Atlas.ItemName(gear[1].item) or "?"
        if #gear > 1 then
            local more = gearText .. ", " .. (#gear - 1) .. " more"
            if Fits("Gear found here", more, h.x0, h.x1) then gearText = more end
        end
    else
        gearText, gearQuiet = "none yet", true
    end
    -- the dungeon run most from here (its door in this land)
    local best
    for _, d in ipairs(Atlas.Doors()) do if d.zone == id and (not best or d.runs > best.runs) then best = d end end
    local dung, dungQuiet = "none yet", true
    if best then
        dung, dungQuiet = best.name .. " \195\151 " .. best.runs, false
        if not Fits("Most-run dungeon", dung, h.x0, h.x1) then dung = best.name end
    end
    local function N(v) if (v or 0) <= 0 then return "none yet", true end return LG.Comma(v), false end
    local mobsText, mobsQuiet = N(mobs)
    if miss.mobs > 0 then mobsText = "not counted here" end
    local goldText, goldQuiet = "none yet", true
    if gold > 0 then goldText, goldQuiet = Atlas.Coin(gold), false
    elseif miss.gold > 0 then goldText = "not counted here" end
    local rows = {
        { "Mobs slain here", mobsText, mobsQuiet },
        { "Most hunted", hunt, huntQuiet, INK },
        { "Times you levelled here", N(st and st.lvls) },
        { "Quests turned in", N(st and st.quests) },
        { "Gold looted", goldText, goldQuiet },
        { "Gear found here", gearText, gearQuiet, INK },
        { "Most-run dungeon", dung, dungQuiet, INK },
    }
    local y = h.rows
    for i, r in ipairs(rows) do
        P.reck[i]:Set(r[1], r[2], h.x0, h.x1, y, r[3], r[4])
        if i == 2 then Book.Box(P.huntHot, h.x0, y - 17, h.x1, y + 5) P.huntHot:Show() end
        if i == 1 then
            P.mobsHot:SetShown(miss.mobs > 0)
            Book.Box(P.mobsHot, h.x0, y - 17, h.x1, y + 5)
        end
        if i == 5 then
            P.goldHot:SetShown(miss.gold > 0)
            Book.Box(P.goldHot, h.x0, y - 17, h.x1, y + 5)
        end
        local b = P.countHots[i]
        if b then
            b.none = r[3]
            Book.Box(b, h.x0, y - 17, h.x1, y + 5)
            local own = i == 1 and miss.mobs > 0 or i == 5 and miss.gold > 0 or i == 6 and not gearQuiet
            b:SetShown(not own and (Atlas.From() ~= nil or i == 1 and r[3] and AtCap() ~= nil))
        end
        if i == 6 then
            P.gearHot:SetShown(not gearQuiet)
            Book.Box(P.gearHot, h.x0, y - 17, h.x1, y + 5)
        end
        y = y + h.step
    end
end

---------------------------------------------------------------------------

-- The continent: the one you're on, else the one you travelled most; the
-- land: the chosen one while it's on the list, else the most travelled.
local function Pick(s)
    local conts = s.continents or {}
    local cont = state.cont
    if not cont then
        local here = C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player")
        cont = here and (ns.Ledger.ContinentOf(here) or (here == 1414 or here == 1415) and here) or nil
        if cont ~= 1414 and cont ~= 1415 then
            local best = -1
            for id, c in pairs(conts) do
                local y = 0
                for _, l in ipairs(c.lands or {}) do y = y + (s.lands[l].yards or 0) end
                if y > best then cont, best = id, y end
            end
        end
        cont = (cont == 1414 or cont == 1415) and cont or 1415
    end
    local c = conts[cont]
    local land = state.land
    if land and not (P.listed and P.listed[land]) then land = nil end
    if not land then
        local most = -1
        for _, id in ipairs(c and c.lands or {}) do
            local y = s.lands[id].yards or 0
            if not CITY[id] and y > most then land, most = id, y end
        end
    end
    state.cont, state.land = cont, land
end

local function Build(F)
    P = { L = F.L }
    P.HuntTip, P.GearTip, P.MissTip = HuntTip, GearTip, MissTip
    G.P = P
    BuildLeft(F.L)
    BuildRight(F.R)
end

-- the lands this continent's list shows (miles over one, no cities)
local function Listed(s, cont)
    local c, set = s.continents and s.continents[cont], {}
    for _, id in ipairs(c and c.lands or {}) do
        if not CITY[id] and (s.lands[id].yards or 0) > 1760 then set[id] = true end
    end
    return set
end


local function Render(F, ctx)
    P.s = ctx.s
    -- 3.10: one spread with War (My Lands' own heading)
    P.head:Set("My Lands", CX, LG.G.head.y, "m")
    if state.cont then P.listed = Listed(ctx.s, state.cont) end
    Pick(ctx.s)
    P.listed = Listed(ctx.s, state.cont)
    local sw = G.switch
    P.conts:Set({ sw.conts[1][2], sw.conts[2][2] }, state.cont == sw.conts[1][1] and 1 or 2)
    local pic = LayArt(state.cont)
    P.pic = pic
    LayMarks(state.cont, pic)
    -- names knock out the road ink: a stretch under a name (with a little
    -- paper round it) isn't drawn
    local boxes = {}
    for _, b in ipairs(P.labelBoxes or {}) do if b then boxes[#boxes + 1] = b end end
    for _, sg in ipairs(P.roadSegs or {}) do
        for _, b in ipairs(boxes) do
            -- the whole stretch against the box (test13 T3: five samples
            -- along it let a stroke through a name between them)
            if Crosses(sg[3], sg[4], sg[5], sg[6], b[1] - 5, b[2] - 4, b[3] + 5, b[4] + 4) then
                for n = sg[1], sg[2] do P.strokes[n]:Hide() end
                break
            end
        end
    end
    LayList(state.cont)
    LayLand()
    Hover(P.hoverId, P.hoverId ~= nil)
end

G.spread = { Build = Build, Render = Render, only = { 793, 640 } }
G.Hover = Hover

---------------------------------------------------------------------------
-- 3.10 (stat keeper review 1, item 7; Joe 2026-12-18 22:01Z): My Lands and
-- My Travels as one spread. A War / Travels choice beside the continents
-- switches the map's colour, the list's columns and the chosen land's
-- account; the continent (and the land, while it's on both lists) carries
-- across. Travels is this character's own (LG.Travelling).
---------------------------------------------------------------------------

local MODES = { { "war", "War" }, { "travels", "Travels" } }
LG.LMODES = MODES

local function Mode() return LG.state.lmode == "travels" and "travels" or "war" end

local function SetMode(i)
    local to = MODES[i][1]
    local ls = LG.state
    if Mode() == to then return end
    -- the continent and land go with you
    if to == "travels" then state.cont, state.land = ls.cont, ls.land
    else ls.cont, ls.land = state.cont or ls.cont, state.land or ls.land end
    ls.lmode = to
    Book.Sound("view")
    Chron.Render()
end
G.SetMode = SetMode

local function MBuild(F)
    local function Half()
        local h = { L = CreateFrame("Frame", nil, F.L), R = CreateFrame("Frame", nil, F.R) }
        h.L:SetAllPoints(F.L) h.R:SetAllPoints(F.R)
        return h
    end
    F.war, F.trav = Half(), Half()
    LG.LANDS.spread.Build(F.war)
    LG.LANDS.P.mode = "war"
    Build(F.trav)
    -- each half's continent buttons move right; the War / Travels buttons
    -- stand left of them, on the same row
    local sw = LG.LANDS.switch
    F.modes = LG.LANDS.PageSwitch(F.L, sw.modeCx, sw.y, SetMode)
    LG.LANDS.modes = F.modes                    -- for tests
end

local function MRender(F, ctx)
    local mode = Mode()
    local war = mode == "war"
    F.war.L:SetShown(war) F.war.R:SetShown(war)
    F.trav.L:SetShown(not war) F.trav.R:SetShown(not war)
    if war then
        LG.LANDS.spread.Render(F.war, ctx)
    else
        -- the account and circle views don't apply: ctx is this character's (LG.View)
        state.cont = state.cont or LG.state.cont
        Render(F.trav, ctx)
    end
    -- one row, centred on the page's axis: War / Travels, a wider gap, the continents
    local half = war and LG.LANDS.P or P
    local sw = LG.LANDS.switch
    F.modes:Set({ MODES[1][2], MODES[2][2] }, war and 1 or 2)
    local conts = half.conts
    -- War / Travels sit narrow (pad 16, min 0) and each continent takes its own
    -- width, so "Eastern Kingdoms" stays whole on one row inside the page's
    -- frame (AD, 3.10); only past the frame do they stack, modes above
    F.modes.each, F.modes.pad, F.modes.min = true, 16, 0
    conts.each = true
    F.modes:Set({ MODES[1][2], MODES[2][2] }, war and 1 or 2)
    conts:Set({ sw.conts[1][2], sw.conts[2][2] }, conts.chosen)
    local wm, wc = F.modes.span[2] - F.modes.span[1], conts.span[2] - conts.span[1]
    if wm + sw.groupGap + wc <= sw.room[2] - sw.room[1] then
        local x0 = sw.cx0 - (wm + sw.groupGap + wc) / 2
        F.modes:Set({ MODES[1][2], MODES[2][2] }, war and 1 or 2, x0 + wm / 2)
        conts:Set({ sw.conts[1][2], sw.conts[2][2] }, conts.chosen, x0 + wm + sw.groupGap + wc / 2)
    else
        F.modes:Set({ MODES[1][2], MODES[2][2] }, war and 1 or 2, sw.cx0)
        conts:Set({ sw.conts[1][2], sw.conts[2][2] }, conts.chosen, sw.cx0)
    end
    LG.spreads[LG.PAGE.lands].only = (war and LG.LANDS.spread or G.spread).only
end

LG.spreads[LG.PAGE.lands] = { Build = MBuild, Render = MRender, only = { 793, 652 } }
