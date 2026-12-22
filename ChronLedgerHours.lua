-- Warpath: the Ledger's second spread (3.8.5): The Hours | The Calendar
-- docs/design/chronicle-ledger.md, "2. The Hours | The Calendar" (F2);
-- the calendar restyled for 3.8.5-test7 to the approved mock (review2
-- ledger rounds 10 to 13): seals for the day's kills and deaths, the chosen
-- day ringed, its account under the month with "Open this campaign".
local ADDON, ns = ...
local Book, LG, Chron = ns.Book, ns.ChronLedger, ns.Chron
local Put, Set, Str, Wpx = Book.Put, Book.Set, Book.Str, Book.Wpx
local INK, FADED, RUBRIC = Book.INK, Book.FADED, Book.RUBRIC
local L0, LR, CX, R0, RR, RCX = LG.G.L0, LG.G.LR, LG.G.CX, LG.G.R0, LG.G.RR, LG.G.RCX
local DEEP = LG.DEEP

local db, myFull
ns.OnBind(function() db, myFull = ns.db, ns.myFull end)

local G = {
    wheel = { cx = 299, cy = 314, r = 108, reach = { 38, 28 }, inner = 0.42, slice = 4,
              fill = { 140, 40, 20 }, edge = { 90, 20, 10 }, rings = { 0.55, 0.25, 0.45 } },
    week = { head = 490, names = 520, figs = 544, px = 19, inset = 40, under = 5 },
    line = { 602, 624, px = 17 },
    -- the month: six week rows `ch` apart from `top` (42: a six-week month
    -- leaves room for the legend wrapped to three lines above the panel); a quiet day's number
    -- centred at top + `quiet`; a marked day's small number at its cell's
    -- top-left (top + `small`) over its seal (centre top + `seal`)
    cal = { title = 187, titlePx = 19, arrowY = 171, left = 44, right = 17, names = 217,
            top = 229, plate = { 157, 20 }, ch = 42, quiet = 25, small = 13, seal = 31, dpx = 16, spx = 14,
            kill = 13, death = 10, alone = 11, beside = { 14, 8 }, ring = 5, fig = 15,
            dash = 31, key = 34, keyLh = 18, day = { 182, 146, 104, 78, 46 } },
    -- 3.9.0 (6i): the month and its arrows on a plate (`plate`: its top, and
    -- its foot below the last row's seals), everything 12 px lower and the
    -- rows 42 apart (45) so the legend keeps its three lines over the panel
    -- the chosen day's account, fixed under the month
    panel = { head = 575, link = 992, figs = 620, figPx = 30, caps = 642, rule = { 598, 646 } },
}
LG.HOURS = G
local DAYNUM = { 104, 78, 46 }       -- every day number in one strength (round 8)

local DAYS = { "Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun" }
local state = LG.state
local P

---------------------------------------------------------------------------
-- The wheel
---------------------------------------------------------------------------

local function Pt(r, t) return G.wheel.cx + r * math.sin(t), G.wheel.cy - r * math.cos(t) end

local function BuildWheel(L)
    local w = G.wheel
    P.rings = {}
    for i, a in ipairs(w.rings) do
        local ring = LG.Ring(L, 96)
        local rad = i == 1 and w.r or i == 2 and w.r - 3 or w.r * w.inner
        ring:Set(w.cx, w.cy, rad, INK, a, 1)
        P.rings[i] = ring
    end
    for h = 0, 23 do
        local t = 2 * math.pi * h / 24
        local tick = h % 6 == 0 and 7 or 3
        local tex = Book.Solid(L, "ARTWORK", FADED, 1)
        local ax, ay = Pt(w.r + 1, t)
        local bx, by = Pt(w.r + 1 + tick, t)
        LG.Line(tex, ax, ay, bx, by, 1)
    end
    for h, s in pairs({ [0] = "midnight", [6] = "dawn", [12] = "noon", [18] = "dusk" }) do
        local fs = Str(L, "gari", 15, FADED)
        Set(fs, s)
        local x, y = Pt(w.r + 20, 2 * math.pi * h / 24)
        Put(fs, x, y + 5, "m")
    end
    for h = 3, 21, 6 do
        local fs = Str(L, "gari", 15, FADED)
        Set(fs, tostring(h))
        local x, y = Pt(w.r + 16, 2 * math.pi * h / 24)
        Put(fs, x, y + 5, "m")
    end
    P.wedges = {}
    for h = 0, 23 do
        P.wedges[h] = { tex = {}, hot = LG.Hot(L, function(self) LG.HourTip(self.h, self.n, nil, P.hourTotal, P.busiest) end) }
        P.wedges[h].hot.h = h
        local wd = P.wedges[h]
        -- the hour washed from the hub to the rim, as a chart's bar is
        Book.Hover.Row(wd.hot, { click = false, lay = function(t)
            local a, r0 = 2 * math.pi * h / 24, w.r * w.inner + 1
            local ax, ay = Pt(r0, a)
            local bx, by = Pt(w.r - 1, a)
            LG.Line(t, ax, ay, bx, by, 2 * (r0 + w.r) / 2 * math.sin(math.pi / 24), L)
        end })
    end
    Book.Diamond(L, w.cx, w.cy, 4, RUBRIC, { 60, 10, 4 }, "OVERLAY")
end

-- A wedge from the inner ring outward: inner corners at +-0.6w, outer at
-- +-w (w = 0.38 of an hour), drawn as turned slices, the edge first.
local function LayWedge(wd, h, v, top, busiest)
    local w = G.wheel
    local t = 2 * math.pi * h / 24
    local half = 2 * math.pi / 24 * 0.38
    local r0 = w.r * w.inner + 2
    local r1 = r0 + (w.r * (1 - w.inner) - 6) * v / top
    local hw0, hw1 = r0 * math.sin(half * 0.6), r1 * math.sin(half)
    local fill, edge = busiest and DEEP or w.fill, busiest and LG.DEEP_EDGE or w.edge
    local n = math.max(1, math.ceil((r1 - r0) / w.slice))
    local k = 0
    local function Slice(a, b, wid, col)
        k = k + 1
        local tex = wd.tex[k]
        if not tex then tex = P.wheelFrame:CreateTexture(nil, "ARTWORK") wd.tex[k] = tex end
        tex:SetColorTexture(Book.RGB(col))
        tex:SetDrawLayer("ARTWORK", col == edge and 1 or 2)
        local ax, ay = Pt(a, t)
        local bx, by = Pt(b, t)
        LG.Line(tex, ax, ay, bx, by, wid)
    end
    for pass = 1, 2 do
        for j = 1, n do
            local a, b = r0 + (r1 - r0) * (j - 1) / n, r0 + (r1 - r0) * j / n
            local hw = hw0 + (hw1 - hw0) * ((j - 0.5) / n)
            if pass == 1 then
                Slice(j == 1 and a - 1 or a, j == n and b + 1 or b, 2 * hw + 2, edge)
            else
                Slice(a, b, 2 * hw, fill)
            end
        end
    end
    for i = k + 1, #wd.tex do wd.tex[i]:Hide() end
    local mx, my = Pt((r0 + w.r) / 2, t)
    Book.Box(wd.hot, mx - 9, my - 9, mx + 9, my + 9)
end

local function BuildLeft(L)
    LG.Heading(L, "The Hours", CX, LG.G.head.y)
    P.wheelFrame = L
    -- 3.9.0 (6i): the wheel and its hour names on a plate, round what it holds
    P.wheelPlate = Book.Plate(L)
    BuildWheel(L)
    local wk = G.week
    local head = LG.Head(L, 11, FADED)
    head:Set("BY DAY OF THE WEEK", CX, wk.head, "m")
    P.days, P.dayFigs = {}, {}
    local step = (LR - L0 - 2 * wk.inset) / 6
    for i, d in ipairs(DAYS) do
        local x = L0 + wk.inset + (i - 1) * step
        local fs = Str(L, "gari", 16, FADED)
        Set(fs, d)
        Put(fs, x, wk.names, "m")
        P.dayFigs[i] = LG.Num(L, wk.px, INK)
    end
    P.dayHots = LG.Hots(L)
    P.dayRule = Book.Solid(L, "ARTWORK", DEEP, 0.9)
    P.line = LG.Lines(L, G.line.px, Book.FADED2)
end

local function LayLeft(ctx)
    local s = ctx.s
    local w = G.wheel
    -- the frame's width, as the month's plate facing it, from the same top
    P.wheelPlate:Column(G.cal.plate[1], w.cy + w.r + w.reach[2] + Book.PLATE.pad, "L")
    local hours, top, busiest = s.hours or {}, 0, nil
    for h = 0, 23 do
        local v = hours[h] or 0
        if v > top then top, busiest = v, h end
    end
    P.hourTotal, P.busiest = 0, busiest
    for h = 0, 23 do P.hourTotal = P.hourTotal + (hours[h] or 0) end
    for h = 0, 23 do
        local wd, v = P.wedges[h], hours[h] or 0
        wd.hot.n = v
        if v > 0 then
            LayWedge(wd, h, v, top, h == busiest)
        else
            for _, t in ipairs(wd.tex) do t:Hide() end
            local mx, my = Pt((G.wheel.r * G.wheel.inner + 2 + G.wheel.r) / 2, 2 * math.pi * h / 24)
            Book.Box(wd.hot, mx - 9, my - 9, mx + 9, my + 9)
        end
    end
    local wk = G.week
    local days, dtop, dbest = s.weekdays or {}, 0, nil
    for i = 1, 7 do if (days[i] or 0) > dtop then dtop, dbest = days[i], i end end
    local step = (LR - L0 - 2 * wk.inset) / 6
    for i = 1, 7 do
        local x = L0 + wk.inset + (i - 1) * step
        P.dayFigs[i]:Set(days[i] or 0, x, wk.figs, "m", i == dbest and DEEP or INK)
    end
    P.dayHots:Start()
    for i = 1, 7 do
        local x = L0 + wk.inset + (i - 1) * step
        P.dayHots:Row(x - 24, wk.names - 16, x + 24, wk.figs + 6, function()
            LG.CountTip(ns.DayName(i % 7 + 1), i == dbest and "The bloodiest day" or nil, "Slain", days[i] or 0, P.hourTotal,
                ctx.account and "Share of the kills" or "Share of your kills")
        end)
    end
    P.dayHots:Done()
    P.dayRule:SetShown(dbest ~= nil)
    if dbest then
        local x = L0 + wk.inset + (dbest - 1) * step
        Book.Box(P.dayRule, math.floor(x - 10), wk.figs + wk.under, math.floor(x + 10), wk.figs + wk.under + 1)
    end
    if busiest then
        local blade = ctx.plural and (ctx.poss .. " blades are") or (ctx.poss .. " blade is")
        -- one sentence wrapped to the column (two fixed lines ran wide with
        -- the account's "all three characters' blades")
        local wakes = ctx.plural and (ctx.poss .. " blades wake") or (ctx.poss .. " blade wakes")
        P.line:Set(LG.Cap(wakes) .. " at " .. LG.HourWords(busiest) .. ", when " .. ns.NumberWord(top)
            .. " have fallen to " .. (ctx.plural and "them" or "it") .. ", and " .. (ctx.plural and "are" or "is")
            .. " keenest on " .. ns.DayName(dbest % 7 + 1) .. "s.",
            CX, G.line[1], LG.LINE_W, G.line[2] - G.line[1])
    else
        P.line:Set({ LG.Cap(ctx.who) .. (ctx.has or (ctx.plural and " have" or " has")) .. " drawn no blood yet." }, CX, G.line[1])
    end
end

---------------------------------------------------------------------------
-- The calendar
---------------------------------------------------------------------------

local function MonthOf(t)
    local d = date("*t", t)
    return d.year, d.month
end

local function Shift(y, m, by)
    m = m + by
    while m < 1 do m, y = m + 12, y - 1 end
    while m > 12 do m, y = m - 12, y + 1 end
    return y, m
end

local function Bounds(s)
    local ny, nm = MonthOf(time())
    local fy, fm = ny, nm
    if s.first then fy, fm = MonthOf(s.first) end
    return fy * 12 + fm, ny * 12 + nm
end

local function Key(y, m, d) return ("%04d-%02d-%02d"):format(y, m, d) end

local function TurnMonth(by)
    local s = P.s
    if not s then return end
    local lo, hi = Bounds(s)
    local y, m = Shift(state.month[1], state.month[2], by)
    if y * 12 + m < lo or y * 12 + m > hi then return end
    state.month = { y, m }
    Book.Sound("turn")
    Chron.Render()
end

local function ChooseDay(key)
    if not key or state.calDay == key then return end
    state.calDay = key
    Book.Sound("pick")
    Chron.Render()
end

local function CellTip(self)
    local c, T = self.cell, Book.Tip
    T.Title(LG.Day(self.t))
    if not c or (c.k == 0 and c.d == 0) then
        T.Note(c and c.field and "In the field, no blood." or "Not in the field.")
        return
    end
    T.Rule()
    T.Fig("Slain", c.k, T.HEAD)
    if c.d > 0 then T.Fig("Fallen", c.d, T.DEATH) end
    if (c.best or 0) > 1 then T.Fig("Best streak", c.best) end
    local zones = {}
    for z in pairs(c.zones or {}) do zones[#zones + 1] = ns.MapName(z) or "?" end
    table.sort(zones)
    if #zones > 0 then
        T.Rule()
        T.Head(#zones == 1 and "Where" or "Where, " .. #zones .. " lands")
        T.List(zones, 4, function(z) T.What(z) end)
    end
    if self.key ~= state.calDay then T.Hint("Click to choose this day") end
end

-- This character's campaign on a day (noon `t`): one that began that day,
-- the bloodiest if several; else one that ran through it.
local function CampaignOn(t)
    if not db then return end
    local d = date("*t", t)
    local d0 = time({ year = d.year, month = d.month, day = d.day, hour = 0 })
    local d1 = d0 + 86400
    local list = {}
    if db.campaign then list[#list + 1] = db.campaign end
    for _, c in ipairs(db.campaigns or {}) do list[#list + 1] = c end
    local best, spans
    for _, c in ipairs(list) do
        if c.start then
            if c.start >= d0 and c.start < d1 then
                if not best or (c.kills or 0) > (best.kills or 0) then best = c end
            elseif c.start < d0 and (c.stop or time()) >= d0 then
                spans = spans or c
            end
        end
    end
    return best or spans
end

-- 3.9.0 (6i): the month on a plate the width of the page's frame; the
-- grid's seven columns inside it, on the page's axis (793)
local function GridX()
    local f, pad = Book.FRAME.R, Book.PLATE.pad
    return f[1] + pad, f[3] - pad
end

local function BuildRight(R)
    local c = G.cal
    P.calPlate = Book.Plate(R)
    LG.Heading(R, "The Calendar", RCX, LG.G.head.y)
    P.title = Book.Caps(R, "morph", c.titlePx, INK, { ratio = 0.78, track = 0.6 })
    P.prevM = LG.Arrow(R, true, function() TurnMonth(-1) end)
    P.nextM = LG.Arrow(R, false, function() TurnMonth(1) end)
    P.prevName, P.nextName = Str(R, "gari", 15, Book.FADED2), Str(R, "gari", 15, Book.FADED2)
    local g0, g1 = GridX()
    local cw = (g1 - g0) / 7
    for i, d in ipairs(DAYS) do
        local fs = Str(R, "gari", 15, Book.FADED2)
        Set(fs, d)
        Put(fs, g0 + cw * (i - 1) + cw / 2, c.names, "m")
    end
    P.cells = {}
    for i = 1, 31 do
        local cell = {
            num = Str(R, "gari", c.dpx, DAYNUM),
            small = Str(R, "gari", c.spx, DAYNUM),
            kill = LG.Seal(R, c.fig, 3),
            death = LG.Seal(R, c.fig, 5),
            dash = Book.Solid(R, "ARTWORK", DAYNUM, 0.9),
            hot = LG.Hot(R, CellTip, function(self) ChooseDay(self.key) end),
        }
        Book.Hover.Mark(cell.hot, R, { at = function() local a = cell.at if a then return a[1], a[2], a[3] + 3 end end })
        P.cells[i] = cell
    end
    P.chosen = LG.Ring(R, 36, "ARTWORK", 1)
    P.chosenIn = LG.Ring(R, 36, "ARTWORK", 1)
    P.key = LG.Lines(R, 16, Book.FADED2)
    -- the chosen day
    P.dayHead = LG.Sub(R)
    P.open = Str(R, "gari", 17, RUBRIC)
    Set(P.open, "Open this campaign")
    P.openArrow = Book.Chevron(R)
    P.openHot = LG.Hot(R, function(self)
        if not self.start then return false end
        LG.RowTip("Open this campaign", "Begun " .. LG.Day(self.start) .. ".")
    end, function(self) LG.OpenCampaign(self.start) end)
    Book.Hover.Words(P.openHot, nil, { name = function() return RUBRIC end })
    P.figs, P.caps, P.divs = {}, {}, {}
    for i = 1, 3 do
        P.figs[i] = LG.Num(R, G.panel.figPx, INK)
        P.caps[i] = LG.Head(R, 11, FADED)
        P.divs[i] = Book.Solid(R, "ARTWORK", RUBRIC, 0.35)
    end
    P.noDay = Str(R, "gari", 16, Book.FADED2)
end

-- One day: its number, and its seals when there was blood. Returns the
-- centre and radius of what the chosen ring goes round.
local function LayCell(cell, x0, y0, cw, day, info, key, chosen)
    local c = G.cal
    local k, d = info and info.k or 0, info and info.d or 0
    local fought = k + d > 0
    local cx = math.floor(x0 + cw / 2 + 0.5)
    cell.num:SetShown(not fought)
    cell.small:SetShown(fought)
    Set(fought and cell.small or cell.num, tostring(day))
    if fought then
        Put(cell.small, x0 + 3, y0 + c.small, "l")
    else
        Put(cell.num, cx, y0 + c.quiet, "m")
    end
    local field = info and info.field
    cell.dash:SetShown(not fought and field and true or false)
    if not fought and field then Book.Box(cell.dash, cx - 6, y0 + c.dash, cx + 6, y0 + c.dash + 1) end
    local sy = y0 + c.seal
    local ring
    -- 3.9.0-test15 (Derelect's account, "10" on "14"): the black seal tucks under the red one only
    -- while both figures are single digits; with a two-digit figure in either, the two sit clear of
    -- each other (2 px apart, the black one still lower right), the pair centred in the day's cell
    -- (a two-digit death count gets the red seal's size, so its figure stays inside its disc)
    local kx, bx, by, drad = cx, cx + c.beside[1], c.beside[2], c.death
    if k > 0 and d > 0 and (k >= 10 or d >= 10) then
        if d >= 10 then drad = c.kill end
        local apart = c.kill + drad + 2
        local dx = math.sqrt(apart * apart - by * by)
        kx = cx - (dx + drad - c.kill) / 2
        bx = kx + dx
    end
    if k > 0 then
        cell.kill:Set(k, kx, sy, c.kill, LG.SEAL.kill, LG.SEAL.killRim, chosen)
        ring = { kx, sy, c.kill }
    else
        cell.kill:Hide()
    end
    if d > 0 then
        local alone = k == 0
        local dx, dy = alone and 0 or bx - cx, alone and 0 or by
        local rad = alone and c.alone or drad
        cell.death:Set(d, cx + dx, sy + dy, rad, LG.SEAL.death, LG.SEAL.deathRim, chosen)
        if alone then ring = { cx, sy, rad } end
    else
        cell.death:Hide()
    end
    cell.hot.cell, cell.hot.key = info, key
    Book.Box(cell.hot, x0, y0, x0 + cw, y0 + c.ch)
    cell.hot:Show()
    -- a day with seals is marked by their gilt rims; only a day without wears the ring
    cell.at = ring or { cx, y0 + c.quiet - 6, 12 }
    return cell.at, ring ~= nil
end

-- The default chosen day: the month's bloodiest (the latest on a tie),
-- else its latest day of fighting.
local function DefaultDay(cal, year, month, ndays)
    local pick, most = nil, -1
    for d = 1, ndays do
        local info = cal[Key(year, month, d)]
        if info and info.k + info.d > 0 and info.k >= most then pick, most = Key(year, month, d), info.k end
    end
    return pick
end

local function LayPanel(ctx, info, t)
    local p, c = G.panel, G.cal
    local shown = info ~= nil
    P.dayHead:SetShown(shown)
    P.noDay:SetShown(not shown)
    for i = 1, 3 do P.figs[i]:Hide() P.divs[i]:Hide() end
    if not shown then
        P.open:Hide() P.openArrow:SetShown(false) P.openHot:Hide()
        for i = 1, 3 do P.caps[i]:SetShown(false) end
        Set(P.noDay, "No blood this month. Choose another with the arrows.")
        Put(P.noDay, RCX, p.head, "m")
        return
    end
    -- this character's campaign that day (its best streak, and the link);
    -- the account view adds every character's day and has neither
    local camp = not ctx.account and not ctx.circle and CampaignOn(t) or nil
    local lx = p.link
    P.open:SetShown(camp ~= nil)
    P.openArrow:SetShown(camp ~= nil)
    P.openHot:SetShown(camp ~= nil)
    if camp then
        Put(P.open, lx - 12, p.head, "r")
        local w = Wpx(P.open)
        P.openArrow:Set(false, lx - 6, p.head)
        P.openHot.start = camp.start
        Book.Box(P.openHot, lx - 12 - w, p.head - 15, lx + 2, p.head + 5)
        lx = lx - 12 - w - 14
    end
    P.dayHead:Set(LG.Day(t), R0, p.head, lx)
    local figs = { { info.k, "SLAIN" }, { info.d, "FALLEN" } }
    if camp then figs[3] = { camp.best or 0, "BEST STREAK" } end
    local n = #figs
    local part = (RR - R0) / n
    for i, f in ipairs(figs) do
        local cx = R0 + part * (i - 1) + part / 2
        P.figs[i]:Set(f[1], cx, p.figs, "m")
        P.caps[i]:Set(f[2], cx, p.caps, "m")
        P.caps[i]:SetShown(true)
        if i > 1 then
            local x = math.floor(R0 + part * (i - 1))
            Book.Box(P.divs[i], x, p.rule[1], x + 1, p.rule[2])
            P.divs[i]:Show()
        end
    end
    for i = n + 1, 3 do P.caps[i]:SetShown(false) end
end

local function LayRight(ctx)
    local s, c = ctx.s, G.cal
    P.s = s
    local lo, hi = Bounds(s)
    if not state.month then state.month = { MonthOf(time()) } end
    local cur = state.month[1] * 12 + state.month[2]
    if cur < lo or cur > hi then state.month = { MonthOf(time()) } end
    local year, month = state.month[1], state.month[2]
    local mname = ns.MonthName(month)
    local tw = P.title:Set(mname .. " " .. year, RCX, c.title, "m")
    local lx, rx = math.floor(RCX - tw / 2 - c.left), math.floor(RCX + tw / 2 + c.right)
    local key = year * 12 + month
    -- both arrows always, as the mock draws them; at the first and last
    -- month of war they're disabled and the month's name faded (Claude's
    -- call: test6 hid them, which left a bare title)
    for _, a in ipairs({ { P.prevM, P.prevName, key > lo }, { P.nextM, P.nextName, key < hi } }) do
        a[1]:Show()
        a[2]:Show()
        if a[3] then a[1]:Enable() else a[1]:Disable() end
        a[1]:SetAlpha(a[3] and 1 or 0.35)
        a[2]:SetAlpha(a[3] and 1 or 0.45)
    end
    LG.PlaceArrow(P.prevM, true, lx, c.arrowY)
    LG.PlaceArrow(P.nextM, false, rx, c.arrowY)
    local py, pm = Shift(year, month, -1)
    local ny, nm = Shift(year, month, 1)
    Set(P.prevName, ns.MonthName(pm))
    Put(P.prevName, lx - 6, c.title, "r")
    Set(P.nextName, ns.MonthName(nm))
    Put(P.nextName, rx + 31, c.title, "l")

    local first = time({ year = year, month = month, day = 1, hour = 12 })
    local col0 = (date("*t", first).wday + 5) % 7
    local ndays = date("*t", time({ year = ny, month = nm, day = 1, hour = 12 }) - 86400).day
    local rows = math.floor((col0 + ndays + 6) / 7)
    local g0, g1 = GridX()
    local cw = (g1 - g0) / 7
    P.calPlate:Column(c.plate[1], c.top + (rows - 1) * c.ch + c.seal + c.plate[2], "R")
    local cal = s.calendar or {}
    local days, kills, deaths = 0, 0, 0
    for d = 1, ndays do
        local info = cal[Key(year, month, d)]
        if info and info.k + info.d > 0 then days, kills, deaths = days + 1, kills + info.k, deaths + info.d end
    end
    -- the chosen day stays while it's in this month and had blood
    local pick = state.calDay
    local pinfo = pick and cal[pick]
    if not (pick and pick:sub(1, 7) == ("%04d-%02d"):format(year, month) and pinfo and pinfo.k + pinfo.d > 0) then
        pick = DefaultDay(cal, year, month, ndays)
        state.calDay = pick
    end
    local ringAt, pickT
    for d = 1, 31 do
        local cell = P.cells[d]
        if d <= ndays then
            local i = col0 + d - 1
            local x0, y0 = g0 + (i % 7) * cw, c.top + math.floor(i / 7) * c.ch
            local k = Key(year, month, d)
            cell.hot.t = time({ year = year, month = month, day = d, hour = 12 })
            local at, sealed = LayCell(cell, x0, y0, cw, d, cal[k], k, k == pick)
            if k == pick then ringAt, pickT = not sealed and at or nil, cell.hot.t end
        else
            cell.num:Hide() cell.small:Hide() cell.kill:Hide() cell.death:Hide() cell.dash:Hide() cell.hot:Hide()
        end
    end
    P.chosen:SetShown(ringAt ~= nil)
    P.chosenIn:SetShown(ringAt ~= nil)
    if ringAt then
        P.chosen:Set(ringAt[1], ringAt[2], ringAt[3] + c.ring, INK, 0.85, 1.6)
        P.chosenIn:Set(ringAt[1], ringAt[2], ringAt[3] + c.ring - 2, INK, 0.25, 1)
    end
    local y = c.top + rows * c.ch + c.key
    local sum
    if days > 0 then
        sum = LG.Cap(ns.NumberWord(days)) .. (days == 1 and " day" or " days") .. " of war in " .. mname .. ": "
            .. ns.NumberWord(kills) .. " slain, " .. ns.NumberWord(deaths) .. " fallen."
    else
        sum = "No blood in " .. mname .. "."
    end
    -- a circle has no campaigns, so no days in the field
    local key = { ctx.circle and "A red seal for the day's kills, a black for its deaths."
        or "A red seal for the day's kills, a black for its deaths, a dash for a day afield without blood.", sum }
    local last = P.key:Set(key, RCX, y, RR - R0 - 10, c.keyLh) - c.keyLh
    -- a legend wrapped to four lines (the account view's long sum at the game's
    -- width, test13 PC run) rises to keep 20 px over the panel's head
    local limit = G.panel.head - 20
    if last > limit then P.key:Set(key, RCX, y - (last - limit), RR - R0 - 10, c.keyLh) end
    LayPanel(ctx, pick and cal[pick] or nil, pickT)
end

local function Build(F)
    P = {}
    LG.HOURS.P = P
    BuildLeft(F.L)
    BuildRight(F.R)
end

local function Render(F, ctx)
    LayLeft(ctx)
    LayRight(ctx)
end

-- 3.9.0: the account note 6 px higher (642, was 648), clear of the stacked switch
LG.spreads[LG.PAGE.hours] = { Build = Build, Render = Render, only = { 299, 642 } }
