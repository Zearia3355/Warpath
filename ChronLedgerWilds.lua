-- Warpath: the Ledger's sixth and seventh spreads (3.8.5):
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
    strip = { labels = 15, figure = 5 },
    wilds = { fig = 200, figPx = 50, cap = 222, sub = 262,
              sheet = { 92, 278, 498 }, win = { 94, 282, 496 }, cord = 489,
              head = 300, first = 326, step = 25, pad = 22, max = 6, name = 108, count = 482,
              note = 22, noteLh = 18, notePx = 15 },
    where = { sheet = { 592, 146, 1002, 452 }, win = { 594, 150, 1000, 448 }, cord = { 993, 156, 442 },
              head = 160, first = 186, step = 24, name = 606, leader = 952, count = 978,
              sub = 486, strip = { 612, 990, 572, 56 }, line = 614 },
    guild = { kicker = 156, sheet = { 92, 172, 498 }, win = { 94, 176, 496 }, cord = 489,
              head = 188, first = 216, step = 46, pad = 30, max = 8, tile = 106, name = 136, slain = 424,
              fallen = 482, band = { 96, 486 }, none = 200 },
    glands = { sheet = { 592, 146, 1002, 430 }, win = { 594, 150, 1000, 426 }, cord = { 993, 156, 420 },
               head = 160, first = 186, step = 24, name = 606, slain = 940, fallen = 978,
               sub = 466, strip = { 612, 990, 556, 56 }, line = 600 },
    emblem = { foot = 650, air = 8, h = 192 },
}
LG.WILDS = G

-- A fitted frame's rect, window and bar for n rows (more than `max`
-- scroll). g: the table's geometry (sheet/win x0, y0, x1; cord's x).
local function Fitted(g, n)
    local rows = math.max(1, math.min(n, g.max))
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

function LG.Strip(parent, x0, x1, base, hgt, what)
    local s = setmetatable({ x0 = x0, x1 = x1, base = base, hgt = hgt, bars = {}, what = what }, Strip)
    Book.Rect(parent, "ARTWORK", INK, 0.45, x0, base + 1, x1, base + 2)
    local step = (x1 - x0) / 24
    for h = 0, 23 do
        local b = { bar = Book.Solid(parent, "ARTWORK", RUBRIC, 0.72), dot = Book.Solid(parent, "ARTWORK", FADED, 0.4),
            hot = LG.Hot(parent, function(self) LG.HourTip(self.h, self.n, s.what) end) }
        b.hot.h = h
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
-- Spread 6: The Wilds | Where the Wilds Strike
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
    P6.skull = Book.Emblem(L, "skull")
    LG.Heading(R, "Where the Wilds Strike", RCX, LG.G.head.y)
    P6.lands = Book.Sheet(R, g.sheet, g.win, g.cord)
    P6.landHead = LG.Head(P6.lands.child, 10, FADED)
    P6.landRows = {}
    LG.Sub(R):Set("At what hour", R0, g.sub, RR)
    P6.strip = LG.Strip(R, g.strip[1], g.strip[2], g.strip[3], g.strip[4], "fell to the wilds")
    P6.line = LG.Lines(R, 16, Book.FADED2)
end

local function CauseRow(sheet, i)
    sheet.rows = sheet.rows or {}
    return Pool(sheet.rows, i, function()
        local w = G.wilds
        local ch, ox, oy = sheet.child, w.win[1], w.win[2]
        local f = CreateFrame("Frame", nil, ch)
        return { frame = f, name = Str(f, "friz", 17, INK), kind = Str(f, "gari", 14, Book.FADED2),
            quiet = Str(f, "gari", 16, Book.FADED2), quiet17 = Str(f, "gari", 17, Book.FADED2),
            num = LG.Num(f, 18, INK, ch, ox, oy), o = { ch, ox, oy } }
    end)
end

-- The causes in a frame fitted to them; returns the frame's foot.
local function LayCauses(wilds)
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
        Set(r.kind, c.how == "beast" and "beast" or "the world")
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

local function Render6(F, ctx)
    local wilds = ctx.s.wilds or {}
    local w, g = G.wilds, G.where
    Set(P6.fig, tostring(wilds.total or 0))
    Put(P6.fig, CX, w.fig, "m")
    P6.sub:Set("What killed " .. ctx.who, L0, w.sub, LR)
    local foot = LayCauses(wilds)
    -- why most rows say "Not recorded" (the mock's note): only while some are
    local un = wilds.unrecorded or 0
    local y = foot + w.note
    if un > 0 then
        local before = un == 1 and "the one before it went unrecorded" or
            ("the " .. ns.NumberWord(un) .. " before it went unrecorded")
        y = P6.note:Set("What struck each blow is written from this version on; " .. before .. ".", CX, y,
            LR - L0 - 60, w.noteLh)
    else
        P6.note:Hide()
    end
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

LG.spreads[6] = { Build = Build6, Render = Render6, only = { 801, 648 } }

---------------------------------------------------------------------------
-- Spread 7: The Guild's War | The Guild's Lands (this character only)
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
            local name = LG.Name(v.n) or "someone unseen"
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
    LG.Heading(L, "The Guild's War", CX, LG.G.head.y)
    LG.Heading(R, "The Guild's Lands", RCX, LG.G.head.y)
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
    LG.Sub(IR):Set("The guild's hours", R0, gl.sub, RR)
    P7.strip = LG.Strip(IR, gl.strip[1], gl.strip[2], gl.strip[3], gl.strip[4], "slain by the guild")
    P7.line = LG.Lines(IR, 15, Book.FADED2)
end

local function MateRow(sheet, win, i)
    sheet.rows = sheet.rows or {}
    return Pool(sheet.rows, i, function()
        local ch, ox, oy = sheet.child, win[1], win[2]
        local f = LG.Hot(ch, MateTip)
        return { frame = f, band = Book.Band(f, ch, ox, oy, LG.BAND, 64 / 255), pointer = Book.Chevron(f, ch, ox, oy),
            tile = LG.Tile(f, ch, ox, oy), name = LG.NameStr(f, 18, ch, ox, oy), you = Str(f, "gari", 15, RUBRIC),
            detail = Str(f, "gari", 14, Book.FADED2), k = LG.Num(f, 19, INK, ch, ox, oy), d = LG.Num(f, 18, INK, ch, ox, oy) }
    end)
end

-- The roster in a frame fitted to it; returns the frame's foot.
local function LayMates(guild)
    local g = G.guild
    local mates = guild.mates or {}
    local rect, win, cord = Fitted(g, #mates)
    local sheet = P7.roster:For(rect, win, cord)
    local ch, ox, oy = sheet.child, win[1], win[2]
    sheet:Clear()
    sheet.heads = sheet.heads or { LG.Head(ch, 10, FADED), LG.Head(ch, 10, FADED) }
    LG.HeadPair(sheet.heads[1], "SLAIN", g.slain, sheet.heads[2], "FALLEN", g.fallen, g.head, ch, ox, oy)
    local y = g.first
    for i, e in ipairs(mates) do
        local r = MateRow(sheet, win, i)
        r.frame.e, r.frame.log = e, guild.log
        Book.Box(r.frame, win[1], y - 22, win[3], y + 24, ch, ox, oy)
        if e.me then r.band:Set(g.band[1], g.band[2], y - 21, y + 23, true, true) else r.band:Hide() end
        r.pointer:SetShown(e.me and true or false)
        if e.me then r.pointer:Set(false, g.band[1] + 1, y - 2) end
        LG.SetTile(r.tile, e.class, g.tile, y - 17, 22)
        local w = r.name:Set(LG.Name(e.name) or e.name, e.class, e.level, g.name, y, g.slain - 40 - g.name - 40)
        r.you:SetShown(e.me and true or false)
        if e.me then
            Set(r.you, "(you)")
            Put(r.you, g.name + w + 6, y, "l", ch, ox, oy)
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
        Set(r.detail, detail)
        Put(r.detail, g.name, y + 17, "l", ch, ox, oy)
        r.k:Set(e.kills, g.slain, y, "r")
        r.d:Set(e.deaths, g.fallen, y, "r")
        sheet:Add(r.frame, y - 22 - oy, y + 24 - oy)
        r.frame:Show()
        y = y + g.step
    end
    for i = #mates + 1, #(sheet.rows or {}) do sheet.rows[i].frame:Hide() end
    sheet:SetContent(#mates > 0 and (y - g.step + 26 - win[2]) or 0)
    return rect[4]
end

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

local function Render7(F, ctx)
    local guild = ctx.s.guild or { mates = {}, lands = {}, hours = {} }
    local inGuild = guild.inGuild or #(guild.mates or {}) > 1
    for _, f in ipairs(P7.inner) do f:SetShown(inGuild and true or false) end
    P7.none:SetShown(not inGuild)
    if not inGuild then
        Set(P7.none, ctx.who .. " rides with no guild.")
        Put(P7.none, CX, G.guild.none, "m")
        return
    end
    local g, gl = G.guild, G.glands
    local since = guild.first and ("  \194\183  since " .. LG.Day(guild.first, "short")) or ""
    -- from the guild's war log (guild sync), the same on every character;
    -- before it, only what reached this one
    P7.kicker:Set((guild.log and "The guild's war log" or ("As it reached " .. ctx.who)) .. since,
        CX, g.kicker, 28, L0 - 6, LR + 4)
    -- the heads are laid out at each draw, with the faces as they measure now
    LG.HeadPair(P7.landHeads[1], "SLAIN", gl.slain, P7.landHeads[2], "FALLEN", gl.fallen, gl.head,
        P7.lands.child, gl.win[1], gl.win[2])
    local foot = LayMates(guild)
    PlaceEmblem(P7.blades, CX, foot)
    LayGuildLands(guild)
    P7.strip:Set(guild.hours or {})
    local mixed = false
    for _, e in ipairs(guild.mates or {}) do if e.pins then mixed = true break end end
    P7.line:Set(not guild.log and ("Only what reached " .. ctx.who .. " while in the field is written here.")
        or mixed and "Rows marked \226\128\156as it reached you\226\128\157 count only the pins that reached you."
        or "Every guildmate's war, as the guild's log holds it.", RCX, gl.line, LG.LINE_W, 18)
end

LG.spreads[7] = { Build = Build7, Render = Render7 }
