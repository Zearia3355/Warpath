-- Warpath: the Ledger's seventh and eighth spreads (3.8.5; one on since 3.9.0's My Travels):
-- The Wilds | Where the Wilds Strike (F6), The Guild's War | The Guild's
-- Lands (F7). docs/design/chronicle-ledger.md, spreads 6 and 7; restyled
-- for 3.8.5-test7 to the approved mocks (review2 ledger rounds 12 and 13):
-- the short tables in printed frames fitted to their rows, with the printed
-- skull and crossed blades below; the long lists in scrolling frames.
local ADDON, ns = ...
local Book, LG = ns.Book, ns.ChronLedger
local Put, Set, Str, Wpx = Book.Put, Book.Set, Book.Str, Book.Wpx
local INK, FADED, RUBRIC, SHADOW = Book.INK, Book.FADED, Book.RUBRIC, Book.SHADOW
local L0, LR, CX, R0, RR, RCX = LG.G.L0, LG.G.LR, LG.G.CX, LG.G.R0, LG.G.RR, LG.G.RCX

-- Render px, y baselines. Frames inside Book.FRAME (L 90-502, R 590-1003,
-- foot 654); a fitted frame is `pad` px past its last row and at least
-- Book.Frame's 80 px tall; an emblem shows centred in the room below it
-- when that room holds it with `air` to spare.
local G = {
    strip = { labels = 15, figure = 5, figH = 14, overhang = 18, under = 3 },
    wilds = { fig = 212, figPx = 50, cap = 234, sub = 274,
              sheet = { 96, 290, 498 }, win = { 98, 294, 496 }, cord = 489,
              head = 312, first = 338, step = 25, pad = 22, max = 6, name = 108, count = 482,
              note = 24, noteLh = 18, notePx = 15,   -- 3.9.0: 24 (was 22), the note 12 px under its sheet (spacing rules)
              -- 3.9.0: under the causes (and the note), who the wilds take
              -- most (circles) and the deadliest spot, `gap` px apart
              gap = 6 },
    -- 3.9.0 (6i): the hours strip on its plate; the sheet 20 px shorter (it
    -- scrolls) to make room, the strip on the page's axis (624..962, 793)
    where = { sheet = { 592, 158, 995, 444 }, win = { 594, 162, 993, 440 }, cord = { 986, 168, 434 },
              head = 178, first = 204, step = 24, name = 606, leader = 946, count = 972,
              sub = 478, strip = { 624, 962, 573, 48 }, line = 628 },
    guild = { kicker = 170, sheet = { 96, 186, 498 }, win = { 98, 190, 496 }, cord = 489,
              head = 204, first = 232, step = 46, pad = 30, max = 8, tile = 106, name = 136, slain = 424,
              fallen = 482, band = { 100, 486 }, none = 214 },
    glands = { sheet = { 592, 158, 995, 442 }, win = { 594, 162, 993, 438 }, cord = { 986, 168, 432 },
               head = 178, first = 204, step = 24, name = 606, slain = 934, fallen = 972,
               sub = 478, strip = { 624, 962, 573, 48 }, line = 628 },
    emblem = { foot = 650, air = 8, h = 192 },
    -- 3.9.0: former guilds under the roster (tools/design/allies/mock.py's
    -- `former`): the sub-head `head` below the frame's foot, each guild's
    -- name `name` below it and `step` apart, its riders and dates `detail`
    -- under the name, the arrow's square at `arrow`. With former guilds the
    -- roster shows at most `roster` rows (it scrolls), so one always fits;
    -- more than fit go a page at a time.
    former = { head = 46, name = 30, detail = 18, step = 50, x = 106, arrow = 468, foot = 646, roster = 7,
               back = 24, backX = 100 },
}
LG.WILDS = G

-- A fitted frame's rect, window and bar for n rows (more than `max`
-- scroll). g: the table's geometry (sheet/win x0, y0, x1; cord's x).
local function Fitted(g, n, max)
    local rows = math.max(1, math.min(n, max or g.max))
    local y1 = math.max(g.sheet[2] + 80, g.first + (rows - 1) * g.step + g.pad)
    local rect = { g.sheet[1], g.sheet[2], g.sheet[3], y1 }
    local win = { g.win[1], g.win[2], g.win[3], y1 - 4 }
    return rect, win, { g.cord, g.sheet[2] + 10, y1 - 10 }
end

-- The printed emblem centred between y0 and the page's foot, when it fits.
local function PlaceEmblem(e, cx, y0)
    local E = G.emblem
    local room = E.foot - y0
    local on = room >= E.h + 2 * E.air
    e:SetShown(on)
    if on then e:Set(cx, math.floor(y0 + room / 2)) end
end

---------------------------------------------------------------------------
-- The hours strip: 24 bars on a baseline, the busiest in deep rubric with
-- its figure above (directions.py hours_strip, deep rubric for gilt).
---------------------------------------------------------------------------

local Strip = {}
Strip.__index = Strip

function LG.Strip(parent, x0, x1, base, hgt, what, share)
    local s = setmetatable({ x0 = x0, x1 = x1, base = base, hgt = hgt, bars = {}, what = what, share = share }, Strip)
    -- 3.9.0 (6i): every hours strip sits on a plate round its bars, the
    -- busiest figure above them and the hour names under them
    local g = G.strip
    s.plate = Book.Plate(parent)
    s.plate:Around(x0 - g.overhang, base - hgt - g.figure - g.figH, x1 + g.overhang, base + g.labels + g.under)
    Book.Rect(parent, "ARTWORK", INK, 0.45, x0, base + 1, x1, base + 2)
    local step = (x1 - x0) / 24
    for h = 0, 23 do
        local b = { bar = Book.Solid(parent, "ARTWORK", RUBRIC, 0.72), dot = Book.Solid(parent, "ARTWORK", FADED, 0.4),
            hot = LG.Hot(parent, function(self) LG.HourTip(self.h, self.n, s.what, s.total, s.busiest, s.share) end) }
        b.hot.h = h
        Book.Hover.Row(b.hot, { click = false })
        local bx = x0 + h * step
        Book.Box(b.dot, math.floor(bx + step / 2 - 1), base, math.floor(bx + step / 2 + 1), base + 1)
        Book.Box(b.hot, bx, base - hgt - 4, bx + step, base + 4)
        s.bars[h] = b
    end
    s.top = Book.Solid(parent, "ARTWORK", LG.TOP_FIG, 0.9)
    s.fig = Book.Bold(Str(parent, "garb", 15, LG.DEEP))
    for h, label in pairs({ [0] = "midnight", [6] = "6", [12] = "noon", [18] = "18" }) do
        local fs = Str(parent, "friz", 12, Book.FADED2)
        Set(fs, label)
        Put(fs, x0 + h * step + step / 2, base + G.strip.labels, "m")
    end
    return s
end

function Strip:Set(hours)
    local top, busiest = 0, nil
    for h = 0, 23 do if (hours[h] or 0) > top then top, busiest = hours[h], h end end
    self.total, self.busiest = 0, busiest
    for h = 0, 23 do self.total = self.total + (hours[h] or 0) end
    local step = (self.x1 - self.x0) / 24
    for h = 0, 23 do
        local b, v = self.bars[h], hours[h] or 0
        b.hot.n = v
        b.dot:SetShown(v == 0)
        b.bar:SetShown(v > 0)
        if v > 0 then
            local hh = math.max(3, math.floor(self.hgt * v / top))
            local bx = self.x0 + h * step
            Book.Box(b.bar, math.floor(bx + 2), self.base - hh + 1, math.floor(bx + step - 2), self.base + 1)
            local deep = h == busiest
            local r, g, bl = Book.RGB(deep and LG.DEEP or RUBRIC)
            b.bar:SetColorTexture(r, g, bl, deep and 0.95 or 0.72)
            if deep then
                Book.Box(self.top, math.floor(bx + 2), self.base - hh, math.floor(bx + step - 2), self.base - hh + 1)
                Set(self.fig, tostring(v))
                Put(self.fig, bx + step / 2, self.base - hh - G.strip.figure, "m")
            end
        end
    end
    self.top:SetShown(busiest ~= nil)
    LG.Show(self.fig, busiest ~= nil)
    return busiest, top
end

---------------------------------------------------------------------------
-- Sheet rows: a frame per row (for the sheet's fades), its strings placed
-- on the scroll child
---------------------------------------------------------------------------

local function Pool(list, i, make)
    if not list[i] then list[i] = make() end
    return list[i]
end

---------------------------------------------------------------------------
-- Spread 7: The Wilds | Where the Wilds Strike
---------------------------------------------------------------------------

local P6

local CAUSE = { fall = "A fall", drown = "Drowning", fatigue = "Fatigue" }

local function Build6(F)
    local L, R = F.L, F.R
    local w, g = G.wilds, G.where
    P6 = {}
    LG.WILDS.P6 = P6
    LG.Heading(L, "The Wilds", CX, LG.G.head.y)
    P6.fig = Book.Bold(Str(L, "garb", w.figPx, RUBRIC))
    Book.Shadow(P6.fig, SHADOW)
    LG.Head(L, 11, FADED):Set("DEATHS TO BEAST AND WORLD, NOT TO PLAYERS", CX, w.cap, "m")
    P6.sub = LG.Sub(L)
    P6.causes = LG.FitSheet(L)
    P6.note = LG.Lines(L, w.notePx, Book.FADED2)
    P6.takers = LG.Lines(L, w.notePx, Book.FADED2)
    P6.spot = LG.Lines(L, w.notePx, Book.FADED2)
    P6.spotHot = LG.Hot(L, function(self)
        LG.Tip("The deadliest spots")
        for _, line in ipairs(self.lines or {}) do LG.Tip(line, 0.8, 0.8, 0.8, true) end
    end)
    Book.Hover.Row(P6.spotHot, { click = false })
    P6.skull = Book.Emblem(L, "skull")
    LG.Heading(R, "Where the Wilds Strike", RCX, LG.G.head.y)
    P6.lands = Book.Sheet(R, g.sheet, g.win, g.cord)
    P6.landHead = LG.Head(P6.lands.child, 10, FADED)
    P6.landRows = {}
    LG.Sub(R):Set("At what hour", R0, g.sub, RR)
    P6.strip = LG.Strip(R, g.strip[1], g.strip[2], g.strip[3], g.strip[4], "fell to the wilds", "Share of your deaths to the wilds")
    P6.line = LG.Lines(R, 16, Book.FADED2)
end

-- Whose a spot or a taker is: in a circle the player's whole name, in the
-- account view the character's name, else the page's own.
local function WhoOf(ctx, who)
    if not who then return LG.Cap(ctx.who) end
    local name = LG.Name(who) or who
    return ctx.circle and name or (name:match("^%S+") or name)
end

-- The hover on a cause (Joe, 2026-12-16: "who is Chol'aruk and where is
-- he?"): what it is, whom it killed and how often, where, when, and the
-- level then. Only what the client showed at the death: no lore.
local WORLD = { fall = "Falling, from too great a height", drown = "Out of breath, underwater",
    fatigue = "Fatigue, swimming too far out" }
local RANK = { elite = "elite", rare = "rare", rareelite = "rare elite", worldboss = "boss" }

-- "Saturday, December 12, 2026, 7:14 pm"
local function When(t)
    local d = date("*t", t)
    local h = d.hour % 12
    return LG.Day(t) .. ", " .. d.year .. ", " .. (h == 0 and 12 or h) .. (":%02d "):format(d.min)
        .. (d.hour < 12 and "am" or "pm")
end

-- "Jaedenar, Felwood"; without a place, the land alone
local function Where(at)
    local land = at.map and ns.MapName(at.map)
    if at.place and land and at.place ~= land then return at.place .. ", " .. land end
    return at.place or land or "somewhere unnamed"
end

-- "Level 52 elite humanoid", "Boss demon", "Humanoid"; nil with nothing known
local function What(e)
    local kind = e.kind and e.kind:lower()
    local rank = e.ccl and RANK[e.ccl]
    local parts = {}
    if e.clv == -1 then parts[#parts + 1] = rank == "boss" and "Boss" or "Level ??"
    elseif e.clv then parts[#parts + 1] = "Level " .. e.clv end
    if rank and not (e.clv == -1 and rank == "boss") then parts[#parts + 1] = rank end
    parts[#parts + 1] = kind
    local s = table.concat(parts, " ")
    return s ~= "" and LG.Cap(s) or nil
end

local function CauseTip(self)
    local e, ctx = self.e, self.ctx
    if not (e and ctx) then return false end
    local GREY = 0.8
    if e.none then
        LG.Tip("Not recorded")
        LG.Tip("Warpath began noting what struck each blow in 3.8.5; deaths before that have no cause.",
            GREY, GREY, GREY, true)
        return
    end
    LG.Tip(e.how == "beast" and (e.cause or "A creature") or CAUSE[e.how] or e.cause or "?")
    local what = e.how == "beast" and What(e) or WORLD[e.how]
    if what then LG.Tip(what, GREY, GREY, GREY) end
    LG.Tip("Killed " .. ctx.who .. " " .. LG.Times(e.n), 1, 0.82, 0)
    local many = e.takers and (ctx.circle or ctx.plural) and #e.takers > 0
    if many then
        LG.Tip(" ")
        for _, t in ipairs(e.takers) do
            GameTooltip:AddDoubleLine(WhoOf(ctx, t.name), tostring(t.n), 1, 1, 1, GREY, GREY, GREY)
        end
    end
    local where = e.where or {}
    if #where > 0 then
        LG.Tip(" ")
        if #where == 1 then
            LG.Tip("In " .. Where(where[1]), GREY, GREY, GREY)
        else
            LG.Tip("Where", 1, 1, 1)
            for _, at in ipairs(where) do
                GameTooltip:AddDoubleLine(Where(at), tostring(at.n), GREY, GREY, GREY, GREY, GREY, GREY)
            end
        end
    end
    if e.last then
        if #where ~= 1 then LG.Tip(" ") end
        if e.n == 1 or not e.first or e.first == e.last then
            LG.Tip(When(e.last), GREY, GREY, GREY)
        else
            local y0, y1 = date("*t", e.first).year, date("*t", e.last).year
            LG.Tip("First " .. LG.Day(e.first, "short") .. (y0 ~= y1 and (", " .. y0) or "") .. ", last "
                .. LG.Day(e.last, "short") .. ", " .. y1, GREY, GREY, GREY)
        end
        if many and e.lastWho and e.n > 1 then
            LG.Tip("Last: " .. WhoOf(ctx, e.lastWho), GREY, GREY, GREY)
        end
    end
    if e.lo and not many then
        local lv = e.lo == e.hi and ("level " .. e.lo) or ("level " .. e.lo .. " to " .. e.hi)
        LG.Tip(LG.Cap(ctx.who) .. " " .. (ctx.plural and "were " or "was ") .. lv, GREY, GREY, GREY)
    end
end

local function CauseRow(sheet, i)
    sheet.rows = sheet.rows or {}
    return Pool(sheet.rows, i, function()
        local w = G.wilds
        local ch, ox, oy = sheet.child, w.win[1], w.win[2]
        local f = LG.Hot(ch, CauseTip)
        Book.Hover.Row(f, { click = false })
        return { frame = f, name = Str(f, "friz", 17, INK), kind = Str(f, "gari", 14, Book.FADED2),
            quiet = Str(f, "gari", 16, Book.FADED2), quiet17 = Str(f, "gari", 17, Book.FADED2),
            num = LG.Num(f, 18, INK, ch, ox, oy), o = { ch, ox, oy } }
    end)
end

-- The causes in a frame fitted to them; returns the frame's foot.
local function LayCauses(ctx, wilds)
    local w = G.wilds
    local causes = wilds.causes or {}
    local n = #causes + ((wilds.unrecorded or 0) > 0 and 1 or 0)
    local rect, win, cord = Fitted(w, n)
    local sheet = P6.causes:For(rect, win, cord)
    local ch, ox, oy = sheet.child, win[1], win[2]
    sheet:Clear()
    sheet.head = sheet.head or LG.Head(ch, 10, FADED)
    sheet.head:Set("DEATHS", w.count, w.head, "r", ch, ox, oy)
    local y, k = w.first, 0
    for _, c in ipairs(causes) do
        k = k + 1
        local r = CauseRow(sheet, k)
        Set(r.name, c.how == "beast" and (c.cause or "A creature") or CAUSE[c.how] or c.cause or "?")
        Put(r.name, w.name, y, "l", ch, ox, oy)
        r.name:Show()
        -- 3.9.0: the creature's own type ("humanoid", "demon"); every
        -- creature read "beast" before
        Set(r.kind, c.how == "beast" and (c.kind and c.kind:lower() or "creature") or "the world")
        r.frame.e, r.frame.ctx = c, ctx
        Put(r.kind, w.name + 6 + Wpx(r.name), y, "l", ch, ox, oy)
        r.kind:Show()
        r.quiet:Hide()
        r.quiet17:Hide()
        r.num:Set(c.n, w.count, y, "r")
        Book.Box(r.frame, win[1], y - 18, win[3], y + 6, ch, ox, oy)
        sheet:Add(r.frame, y - 18 - oy, y + 6 - oy)
        r.frame:Show()
        y = y + w.step
    end
    if (wilds.unrecorded or 0) > 0 then
        k = k + 1
        local r = CauseRow(sheet, k)
        -- 16 under recorded causes, 17 alone (two strings: no face changes)
        local q = #causes > 0 and r.quiet or r.quiet17
        local other = q == r.quiet and r.quiet17 or r.quiet
        Set(q, #causes > 0 and "Not recorded (before this version)" or "Not recorded")
        Put(q, w.name, y, "l", ch, ox, oy)
        q:Show()
        other:Hide()
        r.name:Hide()
        r.kind:Hide()
        r.num:Set(wilds.unrecorded, w.count, y, "r", Book.FADED2)
        r.frame.e, r.frame.ctx = { none = true }, ctx
        Book.Box(r.frame, win[1], y - 18, win[3], y + 6, ch, ox, oy)
        sheet:Add(r.frame, y - 18 - oy, y + 6 - oy)
        r.frame:Show()
        y = y + w.step
    end
    for i = k + 1, #(sheet.rows or {}) do sheet.rows[i].frame:Hide() end
    -- the content: from the window's top to just under the last row (no
    -- bar while the rows fit: two rows showed one in 3.8.5-test7)
    sheet:SetContent(k > 0 and (y - w.step + 8 - win[2]) or 0)
    return rect[4]
end

local function LandRow(i, sheet, list, win, leader)
    return Pool(list, i, function()
        local ch, ox, oy = sheet.child, win[1], win[2]
        local f = LG.Hot(ch, function(self)
            LG.Tip(ns.MapName(self.land) or "?")
            LG.Tip(self.text, 1, 0.82, 0)
        end)
        Book.Hover.Row(f, { click = false })
        local r = { frame = f, name = Str(f, "gari", 17, INK), a = LG.Num(f, 18, INK, ch, ox, oy),
            b = LG.Num(f, 17, INK, ch, ox, oy) }
        if leader then r.rule = Book.Solid(f, "ARTWORK", FADED, 0.3) end
        return r
    end)
end

local function Ranked(map, total)
    local list = {}
    for id, v in pairs(map or {}) do
        local n = total(v)
        if n > 0 then list[#list + 1] = { id, v, n } end
    end
    table.sort(list, function(a, b)
        if a[3] ~= b[3] then return a[3] > b[3] end
        return (ns.MapName(a[1]) or "") < (ns.MapName(b[1]) or "")
    end)
    return list
end

local function LayWhere(wilds)
    local g = G.where
    local sheet = P6.lands
    local ch, ox, oy = sheet.child, g.win[1], g.win[2]
    sheet:Clear()
    P6.landHead:Set("DEATHS TO THE WILDS", g.count, g.head, "r", ch, ox, oy)
    local list = Ranked(wilds.lands, function(v) return v end)
    local y = g.first
    for i, e in ipairs(list) do
        local r = LandRow(i, sheet, P6.landRows, g.win, true)
        r.frame.land, r.frame.text = e[1], e[3] .. (e[3] == 1 and " death" or " deaths") .. " to the wilds"
        Set(r.name, ns.MapName(e[1]) or "?")
        Put(r.name, g.name, y, "l", ch, ox, oy)
        local a = math.floor(g.name + 6 + Wpx(r.name))
        Book.Box(r.rule, a, y - 4, math.max(a + 0.01, g.leader), y - 3, ch, ox, oy)
        r.a:Set(e[3], g.count, y, "r")
        r.b:Hide()
        Book.Box(r.frame, g.win[1], y - 18, g.win[3], y + 6, ch, ox, oy)
        sheet:Add(r.frame, y - 18 - oy, y + 6 - oy)
        r.frame:Show()
        y = y + g.step
    end
    for i = #list + 1, #P6.landRows do P6.landRows[i].frame:Hide() end
    sheet:SetContent(#list > 0 and (y - g.head + 12) or 0)
end

local function SpotText(ctx, g)
    local times = LG.Times(g.n)
    if g.place then return WhoOf(ctx, g.who) .. " has fallen to the wilds " .. times .. " in " .. g.place .. "." end
    return WhoOf(ctx, g.who) .. " has fallen to the wilds " .. times .. " at one spot in "
        .. (ns.MapName(g.map) or "the wilds") .. "."
end
LG.SpotText = SpotText

-- The deadliest spot (docs/design/allies.md): three deaths or more in one
-- place, in the book's voice; hovering lists the next spots. Returns the
-- next baseline.
local function LaySpot(ctx, wilds, y)
    local w = G.wilds
    local spots = wilds.spots or {}
    local top = spots[1]
    if not (top and top.n >= 3) then
        P6.spot:Hide()
        P6.spotHot:Hide()
        return y
    end
    local y1 = P6.spot:Set(SpotText(ctx, top), CX, y, LR - L0 - 60, w.noteLh)
    local lines = {}
    for i = 2, #spots do
        if spots[i].n >= 2 then lines[#lines + 1] = SpotText(ctx, spots[i]) end
    end
    P6.spotHot.lines = lines
    P6.spotHot:SetShown(#lines > 0)
    Book.Box(P6.spotHot, L0, y - 15, LR, y1 - w.noteLh + 5)
    return y1
end

-- Who the wilds take most, in a circle with two or more taken.
local function LayTakers(ctx, wilds, y)
    local t = wilds.takers or {}
    if not (ctx.circle and #t >= 2) then P6.takers:Hide() return y end
    return P6.takers:Set(WhoOf(ctx, t[1].name) .. " has died to the wilds " .. LG.Times(t[1].n) .. ", the most of "
        .. ctx.who .. ".", CX, y, LR - L0 - 60, G.wilds.noteLh)
end

local function Render6(F, ctx)
    local wilds = ctx.s.wilds or {}
    local w, g = G.wilds, G.where
    Set(P6.fig, tostring(wilds.total or 0))
    Put(P6.fig, CX, w.fig, "m")
    P6.sub:Set("What killed " .. ctx.who, L0, w.sub, LR)
    local foot = LayCauses(ctx, wilds)
    -- why most rows say "Not recorded" (the mock's note): only while some are
    local un = wilds.unrecorded or 0
    local y = foot + w.note
    if un > 0 then
        local before = un == 1 and "the one before it went unrecorded" or
            ("the " .. ns.NumberWord(un) .. " before it went unrecorded")
        y = P6.note:Set("What struck each blow is written from this version on; " .. before .. ".", CX, y,
            LR - L0 - 60, w.noteLh) + w.gap
    else
        P6.note:Hide()
    end
    y = LayTakers(ctx, wilds, y)
    if P6.takers.n and P6.takers.n > 0 and P6.takers.strs[1]:IsShown() then y = y + w.gap end
    y = LaySpot(ctx, wilds, y)
    PlaceEmblem(P6.skull, CX, y)
    LayWhere(wilds)
    local busiest = P6.strip:Set(wilds.hours or {})
    if busiest then
        P6.line:Set("The wilds take " .. ctx.who .. " most often at " .. LG.HourWords(busiest) .. ".", RCX, g.line,
            LG.LINE_W, 18)
    else
        P6.line:Set("The wilds have not taken " .. ctx.who .. " yet.", RCX, g.line, LG.LINE_W, 18)
    end
end

LG.spreads[LG.PAGE.wilds] = { Build = Build6, Render = Render6, only = { 793, 648 } }

---------------------------------------------------------------------------
-- Spread 8: The Guild's War | The Guild's Lands (this character only)
---------------------------------------------------------------------------

local P7
local REACHED = "as it reached you"

local function MateTip(self)
    local e = self.e
    if not e then return false end
    local r, g, b = 0.9, 0.9, 0.9
    if e.class and ns.ClassColor then r, g, b = ns.ClassColor(e.class) end
    LG.Tip(LG.Name(e.name) or e.name, r, g, b)
    local desc = ns.Foes.Describe(e.level, nil, e.class, nil)
    if desc ~= "" then LG.Tip((e.level and "Level " or "") .. desc) end
    if e.rank then LG.Tip(e.rank, 0.8, 0.8, 0.8) end
    if e.note and e.note ~= "" then LG.Tip("\226\128\156" .. e.note .. "\226\128\157", 0.8, 0.8, 0.8) end
    LG.Tip(e.kills .. " slain, " .. e.deaths .. " fallen", 1, 0.82, 0)
    if e.pins and self.log then LG.Tip("Counted from the kills and deaths that reached you", 0.6, 0.6, 0.6) end
    if #(e.victims or {}) > 0 then
        LG.Tip("Slew:", 1, 1, 1)
        for i = 1, math.min(10, #e.victims) do
            local v = e.victims[i]
            local name = LG.Name(v.n) or "a hand unseen"
            if v.c and ns.ClassName then name = name .. " (" .. ns.ClassName(v.c) .. ")" end
            LG.Tip("  " .. name, 0.8, 0.8, 0.8)
        end
    end
end

local function Build7(F)
    local L, R = F.L, F.R
    local gl = G.glands
    P7 = {}
    LG.WILDS.P7 = P7
    P7.headL = LG.Heading(L, "The Guild's War", CX, LG.G.head.y)
    P7.headR = LG.Heading(R, "The Guild's Lands", RCX, LG.G.head.y)
    P7.none = Str(L, "gari", 17, FADED)
    P7.inner = { CreateFrame("Frame", nil, L), CreateFrame("Frame", nil, R) }
    for _, f in ipairs(P7.inner) do f:SetAllPoints(f:GetParent()) end
    local IL, IR = P7.inner[1], P7.inner[2]
    P7.kicker = LG.Kicker(IL, 11)
    P7.roster = LG.FitSheet(IL)
    P7.blades = Book.Emblem(IL, "blades")
    P7.lands = Book.Sheet(IR, gl.sheet, gl.win, gl.cord)
    local lc = P7.lands.child
    P7.landHeads = { LG.Head(lc, 10, FADED), LG.Head(lc, 10, FADED) }
    P7.landRows = {}
    P7.noWord = Str(lc, "gari", 16, FADED)
    Set(P7.noWord, "No word from the guild yet.")
    Put(P7.noWord, gl.name, gl.first, "l", lc, gl.win[1], gl.win[2])
    P7.hoursSub = LG.Sub(IR)
    P7.hoursSub:Set("The guild's hours", R0, gl.sub, RR)
    P7.strip = LG.Strip(IR, gl.strip[1], gl.strip[2], gl.strip[3], gl.strip[4], "slain by the guild", "Share of the guild's kills")
    P7.line = LG.Lines(IR, 15, Book.FADED2)
    -- former guilds and the way back: on the page itself, so they show
    -- with no guild too
    local fb = CreateFrame("Frame", nil, L)
    fb:SetAllPoints(L)
    P7.fb, P7.frows = fb, {}
    P7.fhead = LG.Sub(fb)
    P7.fcount = Str(fb, "gari", 14, Book.FADED2)
    local function Page(d) P7.foff = math.max(0, (P7.foff or 0) + d * (P7.fper or 1)) LG.Render() end
    P7.fprev = LG.Arrow(fb, true, function() Page(-1) end)
    P7.fnext = LG.Arrow(fb, false, function() Page(1) end)
    P7.back = LG.Arrow(fb, true, function() P7.open = nil LG.Render() end)
    P7.backText = Str(fb, "friz", 16, INK)
end

local function MateRow(sheet, win, i)
    sheet.rows = sheet.rows or {}
    return Pool(sheet.rows, i, function()
        local ch, ox, oy = sheet.child, win[1], win[2]
        local f = LG.Hot(ch, MateTip)
        Book.Hover.Row(f, { click = false })
        return { frame = f, band = Book.Band(f, ch, ox, oy, LG.BAND, 64 / 255), pointer = Book.Chevron(f, ch, ox, oy),
            tile = LG.Tile(f, ch, ox, oy), name = LG.NameStr(f, 18, ch, ox, oy), you = Str(f, "gari", 15, RUBRIC),
            detail = Str(f, "gari", 14, Book.FADED2), k = LG.Num(f, 19, INK, ch, ox, oy), d = LG.Num(f, 18, INK, ch, ox, oy) }
    end)
end

-- The roster in a frame fitted to it; returns the frame's foot.
local function LayMates(guild, max)
    local g = G.guild
    local mates = guild.mates or {}
    local rect, win, cord = Fitted(g, #mates, max)
    local sheet = P7.roster:For(rect, win, cord)
    local ch, ox, oy = sheet.child, win[1], win[2]
    sheet:Clear()
    sheet.heads = sheet.heads or { LG.Head(ch, 10, FADED), LG.Head(ch, 10, FADED) }
    LG.HeadPair(sheet.heads[1], "SLAIN", g.slain, sheet.heads[2], "FALLEN", g.fallen, g.head, ch, ox, oy)
    local y = g.first
    for i, e in ipairs(mates) do
        local r = MateRow(sheet, win, i)
        r.frame.e, r.frame.log, r.frame.click = e, guild.log, e.click
        Book.Box(r.frame, win[1], y - 22, win[3], y + 24, ch, ox, oy)
        if e.me then r.band:Set(g.band[1], g.band[2], y - 21, y + 23, true, true) else r.band:Hide() end
        r.pointer:SetShown(e.me and true or false)
        if e.me then r.pointer:Set(false, g.band[1] + 1, y - 2) end
        LG.SetTile(r.tile, e.class, g.tile, y - 17, 22)
        local nm = LG.Name(e.name) or e.name
        local w = r.name:Set(nm, e.class or Book.ClassOf(nm), e.level, g.name, y, g.slain - 40 - g.name - 40)
        -- 3.9.0: "(you)" in rubric, or a row's tag ("ally" on All) faded
        r.you:SetShown((e.me or e.tag) and true or false)
        if e.me or e.tag then
            Set(r.you, e.me and "(you)" or ("(" .. e.tag .. ")"))
            Book.Color(r.you, e.me and RUBRIC or FADED)
            Put(r.you, g.name + w + (e.level and 6 or LG.LEVEL_GAP), y, "l", ch, ox, oy)
        end
        local note = e.note and e.note ~= "" and ("\194\183 \226\128\156" .. e.note .. "\226\128\157") or nil
        local detail = e.rank and (e.rank .. (note and (" " .. note) or "")) or (note and note:sub(4)) or ""
        -- guild sync: beside rows from the log, a row counted from the pins
        -- that reached you says so, in place of its note (the tooltip keeps
        -- it); the rank goes too when the line wouldn't fit in the frame
        if e.pins and guild.log then
            detail = e.rank and (e.rank .. " \194\183 " .. REACHED) or REACHED
            Set(r.detail, detail)
            if Wpx(r.detail) > win[3] - 8 - g.name then detail = REACHED end
        end
        if e.detail then detail = e.detail end -- the Allies page's own (3.9.0)
        Set(r.detail, detail)
        Put(r.detail, g.name, y + 17, "l", ch, ox, oy)
        if e.ask or e.wait then
            r.k:Hide() r.d:Hide() -- a request or one not answered yet: no figures
        else
            r.k:Set(e.kills, g.slain, y, "r")
            r.d:Set(e.deaths, g.fallen, y, "r")
        end
        if P7.rowHook then P7.rowHook(r, e, y, sheet, win, i) end
        sheet:Add(r.frame, y - 22 - oy, y + 24 - oy)
        r.frame:Show()
        y = y + g.step
    end
    for i = #mates + 1, #(sheet.rows or {}) do sheet.rows[i].frame:Hide() end
    if P7.rowHook then P7.rowHook(nil, nil, nil, sheet, win, #mates + 1) end -- the rest's buttons hide
    sheet:SetContent(#mates > 0 and (y - g.step + 26 - win[2]) or 0)
    return rect[4]
end
LG.WILDS.LayMates = function(guild, max) return LayMates(guild, max) end
LG.WILDS.PlaceEmblem = function(cx, y0) return PlaceEmblem(P7.blades, cx, y0) end

local function LayGuildLands(guild)
    local gl = G.glands
    local sheet = P7.lands
    local ch, ox, oy = sheet.child, gl.win[1], gl.win[2]
    sheet:Clear()
    local list = Ranked(guild.lands, function(v) return v.kills + v.deaths end)
    P7.noWord:SetShown(#list == 0)
    local y = gl.first
    for i, e in ipairs(list) do
        local r = LandRow(i, sheet, P7.landRows, gl.win)
        r.frame.land, r.frame.text = e[1], e[2].kills .. " slain, " .. e[2].deaths .. " fallen"
        Set(r.name, ns.MapName(e[1]) or "?")
        Put(r.name, gl.name, y, "l", ch, ox, oy)
        r.a:Set(e[2].kills, gl.slain, y, "r")
        r.b:Set(e[2].deaths, gl.fallen, y, "r")
        Book.Box(r.frame, gl.win[1], y - 18, gl.win[3], y + 6, ch, ox, oy)
        sheet:Add(r.frame, y - 18 - oy, y + 6 - oy)
        r.frame:Show()
        y = y + gl.step
    end
    for i = #list + 1, #P7.landRows do P7.landRows[i].frame:Hide() end
    sheet:SetContent(#list > 0 and (y - gl.head + 12) or 0)
end

local function HideFormers()
    P7.fhead:SetShown(false)
    for _, x in ipairs({ P7.fcount, P7.fprev, P7.fnext, P7.back, P7.backText }) do x:Hide() end
    for _, r in ipairs(P7.frows) do r.name:Hide() r.detail:Hide() r.arrow:Hide() end
end

local function FormerRow(i)
    return Pool(P7.frows, i, function()
        local r = { name = Str(P7.fb, "friz", 18, INK), detail = Str(P7.fb, "gari", 14, Book.FADED2) }
        r.arrow = LG.Arrow(P7.fb, false, function() P7.open = r.id LG.Render() end)
        return r
    end)
end

-- The guilds this character was in, under y0 (the roster's foot, or the
-- "no guild" line): as many as fit above the page's foot, the rest a page
-- at a time. Returns the block's foot.
local function LayFormers(list, y0)
    local F = G.former
    local n = #list
    if n == 0 then return y0 end
    local head = y0 + F.head
    local fits = math.max(1, math.floor((F.foot - head - F.name - F.detail) / F.step) + 1)
    local per = math.min(n, fits)
    local off = P7.foff or 0
    if off >= n then off = 0 end
    off = off - off % per
    P7.foff, P7.fper = off, per
    local paging = n > per
    local x1 = LR - 4
    if paging then
        Set(P7.fcount, (off + 1) .. "\226\128\147" .. math.min(n, off + per) .. " of " .. n)
        Put(P7.fcount, F.arrow - 44, head, "r")
        P7.fcount:Show()
        LG.PlaceArrow(P7.fprev, true, F.arrow - 36, head - 18)
        LG.PlaceArrow(P7.fnext, false, F.arrow, head - 18)
        P7.fprev:SetShown(off > 0)
        P7.fnext:SetShown(off + per < n)
        x1 = F.arrow - 54 - Wpx(P7.fcount)
    end
    P7.fhead:Set("Former guilds", L0, head, x1)
    P7.fhead:SetShown(true)
    local y = head + F.name
    for k = 1, per do
        local e = list[off + k]
        local r = FormerRow(k)
        local text = e.name or "?"
        while #text > 2 and Book.Measure("friz", 18, text) > F.arrow - 14 - F.x do text = LG.Shorten(text) end
        Set(r.name, text)
        Put(r.name, F.x, y, "l")
        local d = e.riders .. (e.riders == 1 and " rider" or " riders")
        if e.first and e.last then
            local a, b = LG.Day(e.first, "short"), LG.Day(e.last, "short")
            d = d .. " \194\183 " .. (a == b and a or (a .. " to " .. b))
        end
        Set(r.detail, d)
        Put(r.detail, F.x, y + F.detail, "l")
        r.id = e.id
        LG.PlaceArrow(r.arrow, false, F.arrow, y - 14)
        r.name:Show() r.detail:Show() r.arrow:Show()
        y = y + F.step
    end
    return y - F.step + F.detail + 8
end

-- Under a former guild's roster: the arrow back to the page you came from.
local function LayBack(foot)
    local F = G.former
    local id = ns.Log and ns.Log.GuildId and ns.Log.GuildId()
    local name = id and id:match("^guild:[^:]*:(.+)$")
    local text = name and ("Back to " .. name) or "Back"
    while #text > 10 and Book.Measure("friz", 16, text) > LR - F.backX - 40 do text = LG.Shorten(text) end
    LG.PlaceArrow(P7.back, true, F.backX, foot + F.back)
    Set(P7.backText, text)
    Put(P7.backText, F.backX + 32, foot + F.back + 18, "l")
    P7.back:Show() P7.backText:Show()
    return foot + F.back + 34
end

-- 3.9.0: the spread's words in each circle (Claude's call on the wording;
-- Allies and All are greyed until allies exist).
local CIRCLE7 = {
    guild = { "The Guild's War", "The Guild's Lands", "The guild's hours", "No word from the guild yet." },
    -- 3.9.0, the approved mocks' words (tools/design/allies/mock.py)
    allies = { "Allies at War", "Allied Lands", "Allied hours", "No word from allies yet.",
        "Your allies' war log", "Each ally's war, as they sent it." },
    all = { "All at War", "All Our Lands", "All our hours", "No word yet.",
        "Your guild and your allies", "Guildmates and allies together, each counted once." },
}

local function Render7(F, ctx)
    HideFormers()
    P7.rowHook = nil
    if ns.ChronAllies then ns.ChronAllies.Hide(P7) end
    local words = CIRCLE7[ctx.circle or "guild"]
    P7.headL:Set(words[1], CX, LG.G.head.y, "m")
    P7.headR:Set(words[2], RCX, LG.G.head.y, "m")
    P7.hoursSub:Set(words[3], R0, G.glands.sub, RR)
    Set(P7.noWord, words[4])
    if ctx.circle then
        -- a circle's own rows from the log: no pins, no former guilds
        local guild = ctx.s.guild or { mates = {}, lands = {}, hours = {} }
        for _, f in ipairs(P7.inner) do f:Show() end
        P7.none:Hide()
        local since = guild.first and ("  \194\183  since " .. LG.Day(guild.first, "short")) or ""
        local CA = ns.ChronAllies
        if CA then CA.Prepare(P7, ctx, guild) end
        local kick = CA and CA.Kicker(ctx, guild)
        if kick then words = { words[1], words[2], words[3], words[4], kick, words[6] } since = "" end
        P7.kicker:Set(words[5] .. since, CX, G.guild.kicker, 28, L0, LR + 4, true)
        local gl = G.glands
        LG.HeadPair(P7.landHeads[1], "SLAIN", gl.slain, P7.landHeads[2], "FALLEN", gl.fallen, gl.head,
            P7.lands.child, gl.win[1], gl.win[2])
        local rows = CA and CA.Rows(ctx, guild)
        local foot = LayMates(rows and { mates = rows, log = guild.log } or guild, rows and G.guild.max or nil)
        if CA and CA.Foot(P7, ctx, foot) then P7.blades:SetShown(false) else PlaceEmblem(P7.blades, CX, foot) end
        LayGuildLands(guild)
        P7.strip:Set(guild.hours or {})
        P7.line:Set(words[6], RCX, gl.line, LG.LINE_W, 18)
        return
    end
    local formers = ns.Ledger.Formers and ns.Ledger.Formers() or {}
    local here = ctx.s.guild or { mates = {}, lands = {}, hours = {} }
    local open, guild = nil, here
    for _, f in ipairs(formers) do if f.id == P7.open then open = f end end
    if open then guild = ns.Ledger.Former(open.id) or here end
    if guild == here then open, P7.open = nil, nil end
    local inGuild = open or here.inGuild or #(here.mates or {}) > 1
    for _, f in ipairs(P7.inner) do f:SetShown(inGuild and true or false) end
    P7.none:SetShown(not inGuild)
    if not inGuild then
        Set(P7.none, ctx.who .. " rides with no guild.")
        Put(P7.none, CX, G.guild.none, "m")
        LayFormers(formers, G.guild.none)
        return
    end
    local g, gl = G.guild, G.glands
    local since = guild.first and ("  \194\183  since " .. LG.Day(guild.first, "short")) or ""
    -- from the guild's war log (guild sync), the same on every character;
    -- before it, only what reached this one; a former guild by its name
    P7.kicker:Set(open and (open.name .. " \194\183 a former guild")
        or ((guild.log and "The guild's war log" or ("As it reached " .. ctx.who)) .. since),
        CX, g.kicker, 28, L0, LR + 4, true)
    -- the heads are laid out at each draw, with the faces as they measure now
    LG.HeadPair(P7.landHeads[1], "SLAIN", gl.slain, P7.landHeads[2], "FALLEN", gl.fallen, gl.head,
        P7.lands.child, gl.win[1], gl.win[2])
    local foot = LayMates(guild, (open or #formers > 0) and G.former.roster or nil)
    foot = open and LayBack(foot) or LayFormers(formers, foot)
    PlaceEmblem(P7.blades, CX, foot)
    LayGuildLands(guild)
    P7.strip:Set(guild.hours or {})
    local mixed = false
    for _, e in ipairs(guild.mates or {}) do if e.pins then mixed = true break end end
    P7.line:Set(open and "Every guildmate's war, as the guild's log held it."
        or not guild.log and ("Only what reached " .. ctx.who .. " while in the field is written here.")
        or mixed and "Rows marked \226\128\156as it reached you\226\128\157 count only the pins that reached you."
        or "Every guildmate's war, as the guild's log holds it.", RCX, gl.line, LG.LINE_W, 18)
end

LG.spreads[LG.PAGE.guild] = { Build = Build7, Render = Render7 }
