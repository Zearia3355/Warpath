-- Warpath: the Ledger's third and fifth spreads (3.8.5):
-- Classes Slain | Classes That Slew (F3), Foes of Note | Who They Were (F5).
-- docs/design/chronicle-ledger.md, spreads 3 and 5.
local ADDON, ns = ...
local Book, LG, Chron = ns.Book, ns.ChronLedger, ns.Chron
local Put, Set, Str, Wpx = Book.Put, Book.Set, Book.Str, Book.Wpx
local INK, FADED, RUBRIC = Book.INK, Book.FADED, Book.RUBRIC
local L0, LR, CX, R0, RR, RCX = LG.G.L0, LG.G.LR, LG.G.CX, LG.G.R0, LG.G.RR, LG.G.RCX

local G = {
    classes = { y = 182, step = 42, tile = 30, name = 42, namePx = 18, bar = 190, room = 40, after = 28,
                zero = 10, px = 20, foot = 12, footPx = 17, footLh = 21 },
    -- 3.8.5-test7: inside Book.SAFE / Book.FRAME (the tile at 84, the
    -- counts ending at 494; the sheet's frame 592-1002, its foot at 650)
    -- 3.9.0 (test13 L7): the tables sit on a raised plate the height of
    -- Who They Were's sheet (146-650), so the spread has one cardstock; the
    -- columns move 10 px in from the plate's edges (S3). guildGap: a guild
    -- ends this far before its row's date (L3: room by structure).
    -- (art director: a name matters more than its guild, so the inset comes
    -- out of GUILD and the name keeps the level diff's room)
    foes = { y = 186, heads = 24, rows = 24, step = 26, gap = 22, tile = 108, name = 140, guild = 310, last = 458,
             count = 490, guildGap = 10, namePx = 17, px = 19, max = 6, nameGap = 8,
             lvl = 298,   -- 3.9.0: the level column's right edge (GUILD at 310)
             plate = { 158, 650 }, note = 610, notePx = 15 },
    -- win: 10 px inside the sheet at the top (S3; test13 L5: a scrolled
    -- row was cut against the sheet's top rule). labw: each section's
    -- label column at least; a longer label widens it up to labMax (L1:
    -- "Thundertotem Waterhole" ran into its bar). labGap: label to bar.
    who = { sheet = { 592, 158, 995, 650 }, win = { 594, 168, 993, 640 }, cord = { 986, 168, 634 },
            first = 184, x0 = 602, x1 = 974, inset = 14, section = 26, lh = 24, after = 8,
            labw = { 90, 180, 180 }, labMax = 236, labGap = 14 },
}
LG.CLASSES = G

local CLASSES = ns.Ledger.CLASSES
local state = LG.state

-- "Paladins"; a client without localised names gives the token: title-case it.
local function Plural(c)
    if c == "unknown" then return "Unknown" end
    local n = ns.ClassName(c) or c
    if n == n:upper() then n = n:sub(1, 1) .. n:sub(2):lower() end
    return n .. "s"
end

local function List(words)
    if #words == 1 then return words[1] end
    return table.concat(words, ", ", 1, #words - 1) .. " and " .. words[#words]
end

---------------------------------------------------------------------------
-- Spread 3: the classes
---------------------------------------------------------------------------

local P3

local function ClassTable(F, side)
    local x0 = side == "L" and L0 or R0
    local parent = F[side]
    local t = { rows = {}, x0 = x0, x1 = side == "L" and LR or RR, cx = side == "L" and CX or RCX }
    t.head = LG.Heading(parent, side == "L" and "Classes Slain" or "Classes That Slew", t.cx, LG.G.head.y)
    local col = side == "L" and RUBRIC or LG.DEATH
    for i = 1, 10 do
        t.rows[i] = { tile = LG.Tile(parent), name = Str(parent, "friz", G.classes.namePx, INK),
            bar = LG.Bar(parent, col, side == "L" and 0.78 or 0.55), num = LG.Num(parent, G.classes.px, INK) }
    end
    t.foot = LG.Lines(parent, G.classes.footPx, FADED)
    return t
end

local function Sorted(counts)
    local rows = {}
    for _, c in ipairs(CLASSES) do rows[#rows + 1] = { c, counts[c] or 0 } end
    rows[#rows + 1] = { "unknown", counts.unknown or 0 }
    table.sort(rows, function(a, b)
        if a[2] ~= b[2] then return a[2] > b[2] end
        if (a[1] == "unknown") ~= (b[1] == "unknown") then return b[1] == "unknown" end
        return Plural(a[1]) < Plural(b[1])
    end)
    return rows
end

local function LayTable(t, counts)
    local g = G.classes
    local rows = Sorted(counts)
    local top = 1
    for _, r in ipairs(rows) do top = math.max(top, r[2]) end
    local y = g.y
    for i, r in ipairs(rows) do
        local row, c, n = t.rows[i], r[1], r[2]
        LG.SetTile(row.tile, c, t.x0 + 2, y - 23, g.tile)
        Set(row.name, Plural(c))
        if c ~= "unknown" then      -- a class word is in its ink even at none (style guide 1c)
            Book.NameColor(row.name, c)
        else
            Book.Color(row.name, FADED)
            row.name:SetShadowOffset(0, 0)
        end
        Put(row.name, t.x0 + g.name, y - 2, "l")
        local bx = t.x0 + g.bar
        local span = t.x1 - bx - g.room
        local ex = bx + math.floor(span * n / top)
        row.bar:Set(bx, n > 0 and ex or bx, y - 5)
        row.num:Set(n, n > 0 and ex + g.after or bx + g.zero, y - 2, "r")
        y = y + g.step
    end
    return rows, y
end

-- The top known classes and their count.
local function Leaders(rows)
    local best, names = 0, {}
    for _, r in ipairs(rows) do
        if r[1] ~= "unknown" and r[2] > 0 then
            if r[2] > best then best, names = r[2], { Plural(r[1]):lower() }
            elseif r[2] == best then names[#names + 1] = Plural(r[1]):lower() end
        end
    end
    return names, best
end

local function SlainLine(ctx, rows)
    local names, n = Leaders(rows)
    local blade = ctx.poss .. (ctx.plural and " blades" or " blade")
    if n == 0 then
        local unknown = rows[#rows][1] == "unknown" and 0 or nil
        for _, r in ipairs(rows) do if r[1] == "unknown" then unknown = r[2] end end
        if (unknown or 0) > 0 then return "The game hid the class of every foe to fall to " .. blade .. "." end
        return "None has fallen to " .. blade .. " yet."
    end
    local tail = #names > 1 and (ns.NumberWord(n) .. " of each") or (ns.NumberWord(n) .. " in all")
    return LG.Cap(List(names)) .. " have fallen most often to " .. blade .. ", " .. tail .. "."
end

local function SlewLine(ctx, rows, unknown)
    local names, n = Leaders(rows)
    if n == 0 then
        if unknown > 0 then return "Every hand that struck " .. ctx.who .. " down went unseen." end
        return "No one has struck " .. ctx.who .. " down yet."
    end
    local times = LG.Times(n) .. (#names > 1 and " each" or "")
    if unknown > n then
        return "Most who struck " .. ctx.who .. " down went unseen; of those seen, " .. List(names) .. " struck " .. times .. "."
    end
    return "Of those who struck " .. ctx.who .. " down, " .. List(names) .. " struck most often, " .. times .. "."
end

local function Build3(F)
    P3 = { L = ClassTable(F, "L"), R = ClassTable(F, "R") }
    LG.CLASSES.P3 = P3
end

local function Render3(F, ctx)
    local s = ctx.s
    local g = G.classes
    -- the summary under each table; one that would run past the page's foot
    -- (Book.SAFE, test13 PC run: an account view's long list of names at the
    -- game's width) takes the column's full width to save a line
    local function Foot(t, text, cx, y0, w, side)
        local foot = Book.SAFE[side][4]
        local last = t:Set(text, cx, y0, w - 30, g.footLh) - g.footLh
        if last + 5 > foot then last = t:Set(text, cx, y0, w - 4, g.footLh) - g.footLh end
        -- still past it: it rises, keeping 6 px under its table
        local over = last + 5 - foot
        if over > 0 then t:Set(text, cx, y0 - math.min(over, g.foot - 6), w - 4, g.footLh) end
    end
    local rows, y = LayTable(P3.L, s.slain or {})
    Foot(P3.L.foot, SlainLine(ctx, rows), CX, y + g.foot, LR - L0, "L")
    rows, y = LayTable(P3.R, s.slew or {})
    Foot(P3.R.foot, SlewLine(ctx, rows, (s.slew or {}).unknown or 0), RCX, y + g.foot, RR - R0, "R")
end

LG.spreads[3] = { Build = Build3, Render = Render3, only = { 793, 664 } }

---------------------------------------------------------------------------
-- Spread 6, left: Foes of Note
---------------------------------------------------------------------------

local P5

local function Block(L)
    local b = { sub = LG.Sub(L), heads = {}, rows = {}, none = Str(L, "gari", 16, FADED) }
    Set(b.none, "None yet.")
    for i = 1, 5 do b.heads[i] = LG.Head(L, 10, FADED) end
    for i = 1, G.foes.max do
        local hot = LG.Hot(L, function(self) LG.FoeTip(self.f, self.e) end,
            function(self) if self.f and ns.Grudge.Get(self.f) then LG.OpenGrudge(self.f) end end)
        b.rows[i] = { tile = LG.Tile(L), name = LG.NameStr(L, G.foes.namePx), guild = Str(L, "gari", 15, FADED),
            last = Str(L, "gari", 15, Book.FADED2), count = LG.Num(L, G.foes.px, INK), hot = hot }
    end
    return b
end

-- Shorten with "…" to fit a width.
local function Fit(fs, text, face, px, width)
    local s = text
    while Book.Measure(face, px, s) > width and #s > 3 do
        s = s:gsub("\226\128\166$", ""):gsub("[%z\1-\127\194-\244][\128-\191]*$", "") .. "\226\128\166"
    end
    Set(fs, s)
end

local function LayBlock(b, y, title, list, col, head)
    local g = G.foes
    b.sub:Set(title, g.tile, y, g.count)
    y = y + g.heads
    b.heads[1]:Set("FOE", g.name, y, "l")
    b.heads[2]:Set("GUILD", g.guild, y, "l")
    b.heads[5]:Set("LVL", g.lvl, y, "r")
    LG.HeadPair(b.heads[3], "LAST", g.last, b.heads[4], head, g.count, y)
    y = y + g.rows
    b.none:SetShown(#list == 0)
    if #list == 0 then Put(b.none, g.name, y, "l") end
    for i = 1, g.max do
        local r, e = b.rows[i], list[i]
        if e then
            LG.SetTile(r.tile, e.c, g.tile, y - 17, 22)
            r.name:Set(LG.Name(e.f) or e.n or "Unknown", e.c ~= "unknown" and e.c or nil, e.lv, g.name, y,
                nil, g.lvl)
            local day = e.last and LG.Day(e.last, "abbr")
            r.guild:SetShown(e.gu ~= nil)
            if e.gu then
                -- the guild runs up to its own row's date (cut names show
                -- whole in the row's tooltip, LG.FoeTip)
                local dw = day and Book.Measure("gari", 15, day) or 0
                Fit(r.guild, e.gu, "gari", 15, g.last - dw - g.guildGap - g.guild)
                Put(r.guild, g.guild, y, "l")
            end
            r.last:SetShown(e.last ~= nil)
            if e.last then
                Set(r.last, day)
                Put(r.last, g.last, y, "r")
            end
            r.count:Set(e.count, g.count, y, "r")
            r.hot.f, r.hot.e = e.f, e
            Book.Box(r.hot, g.tile, y - 19, g.count, y + 6)
            r.hot:Show()
            y = y + g.step
        else
            r.tile:Hide() r.name:Hide() r.guild:Hide() r.last:Hide() r.count:Hide() r.hot:Hide()
        end
    end
    if #list == 0 then y = y + g.step end
    return y
end

---------------------------------------------------------------------------
-- Spread 6, right: Who They Were, on a sheet with folding sections
---------------------------------------------------------------------------

local SECTIONS = { "Their levels", "Their races", "Guilds humbled" }

local function Pool(list, i, make)
    if not list[i] then list[i] = make() end
    return list[i]
end

local function BuildWho(R)
    local w = G.who
    LG.Heading(R, "Who They Were", RCX, LG.G.head.y)
    P5.sheet = Book.Sheet(R, w.sheet, w.win, w.cord)
    P5.secs, P5.bars = {}, {}
    local ch = P5.sheet.child
    for i, title in ipairs(SECTIONS) do
        local f = CreateFrame("Button", nil, ch)
        f.chev = Book.Chevron(f, ch, w.win[1], w.win[2])
        f.caps = Book.Caps(f, "morph", 16, RUBRIC, { ratio = 0.76, track = 0.6, shadow = Book.SHADOW })
        f.rule = Book.Solid(f, "ARTWORK", FADED, 0.3)
        f.title, f.index = title, i
        f:SetScript("OnClick", function(self)
            state.whoFolded = state.whoFolded or {}
            state.whoFolded[self.index] = not state.whoFolded[self.index] or nil
            Book.Sound("pick")
            Chron.Render()
        end)
        P5.secs[i] = f
    end
end

local function BarRow(i)
    return Pool(P5.bars, i, function()
        local ch, w = P5.sheet.child, G.who
        local f = CreateFrame("Frame", nil, ch)
        local o = { ch, w.win[1], w.win[2] }
        return { frame = f, label = Str(f, "friz", 16, INK), italic = Str(f, "gari", 16, FADED),
            bar = LG.Bar(f, RUBRIC, 0.78, o[1], o[2], o[3]), num = LG.Num(f, 18, INK, o[1], o[2], o[3]),
            faded = LG.Num(f, 17, FADED, o[1], o[2], o[3]) }
    end)
end

-- rows: { label, n }; extra: { label, n } as a faded figure-only row.
local function LayBars(k, y, rows, extra, labw)
    local w = G.who
    local ch, ox, oy = P5.sheet.child, w.win[1], w.win[2]
    local x0 = w.x0 + w.inset
    local maxn = 1
    for _, r in ipairs(rows) do maxn = math.max(maxn, r[2]) end
    -- the extra row ("No guild", "unknown") is a row like the others: a bar
    -- to its figure (test13 L4: "No guild 2" looked like the smallest)
    if extra and extra[2] > 0 then maxn = math.max(maxn, extra[2]) end
    -- the label column fits the longest label (L1), up to labMax
    for _, r in ipairs(rows) do
        labw = math.max(labw, math.ceil(Book.Measure("friz", 16, r[1])) + w.labGap)
    end
    labw = math.min(labw, w.labMax)
    local span = w.x1 - x0 - labw - 34
    local function Place(r, f) Book.Box(f, w.x0, y - 18, w.x1, y + 6, ch, ox, oy) P5.sheet:Add(f, y - 18 - oy, y + 6 - oy) end
    local any = extra and extra[2] > 0
    for _, row in ipairs(rows) do if row[2] > 0 then any = true end end
    if not any then
        k = k + 1
        local r = BarRow(k)
        r.label:Hide() r.bar:Hide() r.num:Hide() r.faded:Hide()
        Set(r.italic, "None yet.")
        Put(r.italic, x0, y, "l", ch, ox, oy)
        r.italic:Show()
        Place(r, r.frame)
        r.frame:Show()
        return k, y + w.lh
    end
    for _, row in ipairs(rows) do
        k = k + 1
        local r = BarRow(k)
        Fit(r.label, row[1], "friz", 16, labw - w.labGap)
        Put(r.label, x0, y, "l", ch, ox, oy)
        r.label:Show()
        r.italic:Hide()
        r.faded:Hide()
        local ex = x0 + labw + math.floor(span * row[2] / maxn)
        r.bar:Set(x0 + labw, row[2] > 0 and ex or x0 + labw, y - 3)
        r.num:Set(row[2], row[2] > 0 and ex + 26 or x0 + labw + 10, y, "r")
        Place(r, r.frame)
        r.frame:Show()
        y = y + w.lh
    end
    if extra and extra[2] > 0 then
        k = k + 1
        local r = BarRow(k)
        r.label:Hide() r.faded:Hide()
        Set(r.italic, extra[1])
        Put(r.italic, x0, y, "l", ch, ox, oy)
        r.italic:Show()
        local ex = x0 + labw + math.floor(span * extra[2] / maxn)
        r.bar:Set(x0 + labw, ex, y - 3)
        r.num:Set(extra[2], ex + 26, y, "r")
        Place(r, r.frame)
        r.frame:Show()
        y = y + w.lh
    end
    return k, y
end

local function Ranked(counts, skip)
    local rows = {}
    for k, n in pairs(counts or {}) do if k ~= skip and n > 0 then rows[#rows + 1] = { k, n } end end
    table.sort(rows, function(a, b) if a[2] ~= b[2] then return a[2] > b[2] end return a[1] < b[1] end)
    return rows
end

local function LayWho(ctx)
    local w, who = G.who, ctx.s.who or {}
    local sheet = P5.sheet
    local ch, ox, oy = sheet.child, w.win[1], w.win[2]
    sheet:Clear()
    local folded = state.whoFolded or {}
    local levels = {}
    for _, b in ipairs(ns.Ledger.BANDS) do
        if b ~= "unknown" then levels[#levels + 1] = { (b:gsub("%-", "\226\128\147")), (who.levels or {})[b] or 0 } end
    end
    local anyLevel = false
    for _, r in ipairs(levels) do if r[2] > 0 then anyLevel = true end end
    if not anyLevel and ((who.levels or {}).unknown or 0) == 0 then levels = {} end
    local data = {
        { levels, { "unknown", (who.levels or {}).unknown or 0 } },
        { Ranked(who.races, "unknown"), { "unknown", (who.races or {}).unknown or 0 } },
        { Ranked(who.guilds, "none"), { "No guild", (who.guilds or {}).none or 0 } },
    }
    local y, k = w.first, 0
    for i, f in ipairs(P5.secs) do
        local open = not folded[i]
        Book.Box(f, w.win[1], y - 16, w.win[3], y + 6, ch, ox, oy)
        f.chev:Set(open, w.x0, y)
        local tw = f.caps:Set(f.title, w.x0 + 14, y, "l", ch, ox, oy)
        local a = math.floor(w.x0 + 22 + tw)
        Book.Box(f.rule, a, y - 4, math.max(a + 0.01, w.x1 - 10), y - 3, ch, ox, oy)
        sheet:Add(f, y - 16 - oy, y + 6 - oy)
        y = y + w.section
        if open then
            local d = data[i]
            k, y = LayBars(k, y, d[1], d[2], w.labw[i])
            y = y + w.after
        end
    end
    for i = k + 1, #P5.bars do P5.bars[i].frame:Hide() end
    sheet:SetContent(y - w.first + 12)
end

local function Build5(F)
    P5 = { plate = Book.Plate(F.L), slain = Block(F.L), struck = Block(F.L) }
    P5.note = LG.Lines(F.L, G.foes.notePx, FADED)
    LG.CLASSES.P5 = P5
    LG.Heading(F.L, "Foes of Note", CX, LG.G.head.y)
    BuildWho(F.R)
end

-- Whom the second table's foes struck down (test13 L6: "Struck all six
-- characters down" read as one foe killing all six). The Allies circle
-- always holds your own characters too (docs/design/allies.md).
local STRUCK = { guild = "the guild", allies = "you and your allies", all = "the guild and allies" }
local function Struck(ctx)
    if ctx.circle then return STRUCK[ctx.circle] or ctx.who end
    if ctx.plural then return "your characters" end
    return ctx.who
end

local function Render5(F, ctx)
    local foes, g = ctx.s.foes or {}, G.foes
    P5.plate:Column(g.plate[1], g.plate[2], "L")
    local y = LayBlock(P5.slain, g.y, "Slain most", foes.slain or {}, RUBRIC, "SLAIN")
    LayBlock(P5.struck, y + g.gap, "Struck " .. Struck(ctx) .. " down", foes.struck or {}, INK, "KILLS")
    -- test13 L2: with no ally's fights in the log yet, the Allies view is
    -- your own characters' and matches All characters row for row: say so
    local note = ctx.circle == "allies" and not ctx.s.othersFought
    P5.note:Set(note and "No ally has shared a fight yet, so these are your own characters' foes." or "",
        CX, g.note, g.count - g.tile - 20, 19)
    LayWho(ctx)
end

LG.spreads[6] = { Build = Build5, Render = Render5, only = { 299, 640 } }
