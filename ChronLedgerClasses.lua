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
    -- 3.10 (Prey and Bane, Joe approved 19:05Z Dec 17): the duel's two
    -- cards above the plate; under them both tables, each showing up to `show`
    -- rows in a window that scrolls with the book's red bar (Joe: long tables
    -- scroll). The plate starts `air` under the cards and ends at `foot`; a
    -- window ends `winPad` under its last row and 10 px inside the plate
    -- (S3). When the room runs short (a two-line name on a card, the Allies
    -- note) the second table, then the first, shows a row fewer, down to
    -- `least`: the rest scroll. The bar's cord sits at `cord`, so the count
    -- column moved in to 472 and the date to 440 (GUILD gives up the room,
    -- art director's rule: a name matters more than its guild).
    foes = { sub = 26, heads = 24, rows = 24, step = 26, gap = 22, tile = 108, name = 140, guild = 310, last = 440,
             count = 472, guildGap = 10, namePx = 17, px = 19, show = 4, least = 2, nameGap = 8,
             lvl = 298,   -- 3.9.0: the level column's right edge (GUILD at 310)
             air = 10, foot = 650, win = { 106, 492 }, winTop = 21, winPad = 6, cord = 490,
             note = 28, noteLh = 19, notePx = 15 },   -- note: the window's foot to its first baseline (12 px clear)
    -- the duel: two facing cards on the axis, the crossed blades between.
    -- A name too wide for its card takes a second line (`lh` lower), and
    -- both cards grow by `lh` so they stay a pair (no shrinking, style
    -- guide 3). A guild never grows them (Render5).
    duel = { y0 = 158, y1 = 298, gap = 62, label = 20, medal = 58, medalR = 20, medalX = 44, tile = 26,
             count = 64, countPx = 34, word = 82, name = 107, line = 125, lh = 20, namePx = 17, linePx = 15,
             blades = 54, pad = 12 },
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
    if c == "unknown" then return "Unseen" end   -- 3.10 (stat keeper 5): the game hid the class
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
            bar = LG.Bar(parent, col, side == "L" and 0.78 or 0.55), num = LG.Num(parent, G.classes.px, INK),
            unseen = Str(parent, "gari", G.classes.px - 2, FADED) }   -- 3.10: Unseen's count, faded italic
    end
    t.foot = LG.Lines(parent, G.classes.footPx, FADED)
    t.hots = LG.Hots(parent)
    return t
end

local function Sorted(counts)
    local rows = {}
    for _, c in ipairs(CLASSES) do rows[#rows + 1] = { c, counts[c] or 0 } end
    rows[#rows + 1] = { "unknown", counts.unknown or 0 }
    -- 3.10 (stat keeper 5, Joe 22:01Z Dec 18): Unseen is pinned last
    -- whatever its count (was sorted by count, 3.8.5)
    table.sort(rows, function(a, b)
        if (a[1] == "unknown") ~= (b[1] == "unknown") then return b[1] == "unknown" end
        if a[2] ~= b[2] then return a[2] > b[2] end
        return Plural(a[1]) < Plural(b[1])
    end)
    return rows
end

local function LayTable(t, counts, ctx)
    local g = G.classes
    local rows = Sorted(counts)
    -- the bars' scale: the seen classes only, so Unseen can't squash them
    local top = 1
    for _, r in ipairs(rows) do if r[1] ~= "unknown" then top = math.max(top, r[2]) end end
    local y = g.y
    t.hots:Start()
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
        local seen = c ~= "unknown"
        local ex = seen and bx + math.floor(span * n / top) or bx
        -- Unseen: faded, no bar (it stands outside the scale), its count
        -- where a bar would start
        local a = seen and 1 or 0.5
        for _, part in ipairs(row.tile.parts) do part:SetAlpha(a) end
        row.tile.icon:SetAlpha(a)
        row.bar:Set(bx, n > 0 and ex or bx, y - 5)
        row.unseen:SetShown(not seen and n > 0)
        if seen or n == 0 then
            row.num:Set(n, n > 0 and ex + g.after or bx + g.zero, y - 2, "r")
        else
            row.num:Hide()
            Set(row.unseen, tostring(n))
            Put(row.unseen, bx + g.zero, y - 2, "r")
        end
        t.hots:Row(t.x0 - 2, y - 24, t.x1 + 2, y + 9, function() LG.ClassTip(Plural(c), c, ctx.s, ctx) end)
        y = y + g.step
    end
    t.hots:Done()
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
    local rows, y = LayTable(P3.L, s.slain or {}, ctx)
    Foot(P3.L.foot, SlainLine(ctx, rows), CX, y + g.foot, LR - L0, "L")
    rows, y = LayTable(P3.R, s.slew or {}, ctx)
    Foot(P3.R.foot, SlewLine(ctx, rows, (s.slew or {}).unknown or 0), RCX, y + g.foot, RR - R0, "R")
end

-- 640 (2026-12-20): at 664 it sat on the Contents button (the footer's Home)
LG.spreads[LG.PAGE.classes] = { Build = Build3, Render = Render3, only = { 793, 640 } }

---------------------------------------------------------------------------
-- Spread 6, left: Foes of Note
---------------------------------------------------------------------------

local P5

-- A table: its sub-head and column heads printed on the plate, its rows
-- in a window that scrolls (a bare Book.Sheet per window size, LG.FitSheet).
-- b.rows is the shown window's rows.
local function Block(L)
    local b = { sub = LG.Sub(L), heads = {}, rows = {}, none = Str(L, "gari", 16, FADED), win = LG.FitSheet(L, "bare") }
    Set(b.none, "None yet.")
    for i = 1, 5 do b.heads[i] = LG.Head(L, 10, FADED) end
    return b
end

local function FoeRow(sheet, win, i)
    sheet.rows = sheet.rows or {}
    if not sheet.rows[i] then
        local ch, ox, oy = sheet.child, win[1], win[2]
        local f = LG.Hot(ch, function(self) LG.FoeTip(self.f, self.e) end,
            function(self) if self.f and ns.Grudge.Get(self.f) then LG.OpenGrudge(self.f) end end)
        Book.Hover.Row(f, { click = function() return f.f and ns.Grudge.Get(f.f) and true or false end })
        sheet.rows[i] = { frame = f, hot = f, tile = LG.Tile(f, ch, ox, oy), name = LG.NameStr(f, G.foes.namePx, ch, ox, oy),
            guild = Str(f, "gari", 15, FADED), last = Str(f, "gari", 15, Book.FADED2),
            count = LG.Num(f, G.foes.px, INK, ch, ox, oy) }
    end
    return sheet.rows[i]
end

-- Shorten with "…" to fit a width.
local function Fit(fs, text, face, px, width)
    local s = text
    while Book.Measure(face, px, s) > width and #s > 3 do
        s = s:gsub("\226\128\166$", ""):gsub("[%z\1-\127\194-\244][\128-\191]*$", "") .. "\226\128\166"
    end
    Set(fs, s)
end

-- The rows' window for a table whose sub-head is at y, showing `vis` rows:
-- its first row's baseline and the window {x0, y0, x1, y1}.
local function Window(y, vis)
    local g = G.foes
    local first = y + g.heads + g.rows
    return first, { g.win[1], first - g.winTop, g.win[2], first + (vis - 1) * g.step + g.winPad }
end

-- A table at y showing `vis` rows (the rest scroll); returns the baseline a
-- row after its window's last, as the tables always stepped.
local function LayBlock(b, y, title, list, head, vis)
    local g = G.foes
    b.sub:Set(title, g.tile, y, g.count)
    local hy = y + g.heads
    b.heads[1]:Set("FOE", g.name, hy, "l")
    b.heads[2]:Set("GUILD", g.guild, hy, "l")
    b.heads[5]:Set("LVL", g.lvl, hy, "r")
    LG.HeadPair(b.heads[3], "LAST", g.last, b.heads[4], head, g.count, hy)
    local first, win = Window(y, vis)
    local sheet = b.win:For({ 96, win[2] - 2, 501, win[4] + 2 }, win, { g.cord, win[2] + 4, win[4] - 6 })
    sheet.step = g.step
    local ch, ox, oy = sheet.child, win[1], win[2]
    sheet:Clear()
    b.none:SetShown(#list == 0)
    if #list == 0 then Put(b.none, g.name, first, "l") end
    local ry = first
    for i, e in ipairs(list) do
        local r = FoeRow(sheet, win, i)
        LG.SetTile(r.tile, e.c, g.tile, ry - 17, 22)
        r.name:Set(LG.Name(e.f) or e.n or "Unknown", e.c ~= "unknown" and e.c or nil, e.lv, g.name, ry, nil, g.lvl)
        local day = e.last and LG.Day(e.last, "abbr")
        r.guild:SetShown(e.gu ~= nil)
        if e.gu then
            -- the guild runs up to its own row's date (cut names show
            -- whole in the row's tooltip, LG.FoeTip)
            local dw = day and Book.Measure("gari", 15, day) or 0
            Fit(r.guild, e.gu, "gari", 15, g.last - dw - g.guildGap - g.guild)
            Put(r.guild, g.guild, ry, "l", ch, ox, oy)
        end
        r.last:SetShown(e.last ~= nil)
        if e.last then
            Set(r.last, day)
            Put(r.last, g.last, ry, "r", ch, ox, oy)
        end
        r.count:Set(e.count, g.count, ry, "r")
        r.hot.f, r.hot.e = e.f, e
        Book.Box(r.frame, win[1], ry - 19, g.count + 4, ry + 6, ch, ox, oy)
        sheet:Add(r.frame, ry - 19 - oy, ry + 6 - oy)
        r.frame:Show()
        ry = ry + g.step
    end
    for i = #list + 1, #(sheet.rows or {}) do sheet.rows[i].frame:Hide() end
    b.rows = sheet.rows or {}
    b.sheet = sheet
    sheet:SetContent(#list > 0 and (ry - g.step + g.winPad - win[2]) or 0)
    return first + vis * g.step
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
        Book.Hover.Row(f)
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
        local f = LG.Hot(ch, function(self)
            if not self.title then return false end
            LG.CountTip(self.title, self.note, "Slain", self.n, self.total, "Share of the kills")
        end)
        Book.Hover.Row(f, { click = false })
        local o = { ch, w.win[1], w.win[2] }
        return { frame = f, label = Str(f, "friz", 16, INK), italic = Str(f, "gari", 16, FADED),
            bar = LG.Bar(f, RUBRIC, 0.78, o[1], o[2], o[3]), num = LG.Num(f, 18, INK, o[1], o[2], o[3]),
            faded = LG.Num(f, 17, FADED, o[1], o[2], o[3]) }
    end)
end

-- rows: { label, n }; extra: { label, n } as a faded figure-only row.
local function LayBars(k, y, rows, extra, labw, what)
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
    local total = extra and extra[2] or 0
    for _, r in ipairs(rows) do total = total + r[2] end
    local function Say(r, title, n, note) r.frame.title, r.frame.n, r.frame.note, r.frame.total = title, n, note, total end
    local span = w.x1 - x0 - labw - 34
    local function Place(r, f) Book.Box(f, w.x0, y - 18, w.x1, y + 6, ch, ox, oy) P5.sheet:Add(f, y - 18 - oy, y + 6 - oy) end
    local any = extra and extra[2] > 0
    for _, row in ipairs(rows) do if row[2] > 0 then any = true end end
    if not any then
        k = k + 1
        local r = BarRow(k)
        r.label:Hide() r.bar:Hide() r.num:Hide() r.faded:Hide()
        Say(r)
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
        Say(r, what == 1 and "Level " .. row[1] or what == 3 and "<" .. row[1] .. ">" or row[1], row[2])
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
        Say(r, what == 3 and "No guild" or what == 1 and "Level unknown" or "Race unknown", extra[2],
            what == 3 and "They wore no guild's name, or it wasn't seen." or "The game didn't show it.")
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
            k, y = LayBars(k, y, d[1], d[2], w.labw[i], i)
            y = y + w.after
        end
    end
    for i = k + 1, #P5.bars do P5.bars[i].frame:Hide() end
    sheet:SetContent(y - w.first + 12)
end

-- Prey and Bane: a card for the foe you slew most and one for the foe who
-- struck you down most, facing across the axis. The class tile sits in the
-- Battlegrounds' wreathed medallion (medal.tga, its rare cell); the blades
-- are the book's printed emblem (print.tga) scaled down to the gap.
local function DuelCard(L)
    local d = G.duel
    local c = { card = Book.Raised(L, "card"), print = Book.Frame(L), label = LG.Head(L, 11, RUBRIC),
        medal = L:CreateTexture(nil, "ARTWORK", nil, 1), tile = LG.Tile(L),
        names = { LG.NameStr(L, d.namePx), LG.NameStr(L, d.namePx) },
        count = LG.Num(L, d.countPx, RUBRIC), word = Str(L, "gari", 15, FADED),
        lines = { Str(L, "gari", d.linePx, FADED), Str(L, "gari", d.linePx, FADED) }, none = Str(L, "gari", 16, FADED) }
    c.name, c.line = c.names[1], c.lines[1]
    c.medal:SetTexture(Book.ART .. "medal")
    Set(c.none, "None yet.")
    c.hot = LG.Hot(L, function(self) LG.FoeTip(self.f, self.e) end,
        function(self) if self.f and ns.Grudge.Get(self.f) then LG.OpenGrudge(self.f) end end)
    Book.Hover.Card(c.hot, c, { rim = L, on = function() return c.hot.e ~= nil end })
    return c
end

local function Cut(text, room)
    local d = G.duel
    while #text > 2 and Book.Measure("friz", d.namePx, text) > room do text = LG.Shorten(text) end
    return text
end

-- A card's name in one line, or two broken at a space (the break that
-- leaves the wider line narrowest). Only a word wider than the whole card
-- is cut with "…"; the card's tooltip gives it whole (LG.FoeTip).
local function NameLines(name, room)
    local d = G.duel
    local W = function(t) return Book.Measure("friz", d.namePx, t) end
    if W(name) <= room then return { name } end
    local best, bw
    local at = 1
    while true do
        local s = name:find(" ", at, true)
        if not s then break end
        local a, b = name:sub(1, s - 1), name:sub(s + 1)
        if a ~= "" and b ~= "" then
            local w = math.max(W(a), W(b))
            if not bw or w < bw then best, bw = { a, b }, w end
        end
        at = s + 1
    end
    if not best then return { Cut(name, room) } end
    return { Cut(best[1], room), Cut(best[2], room) }
end

local function CardRoom(x0, x1) return x1 - x0 - 2 * G.duel.pad end

-- The faded lines under the name: "Level 60  <Guild>" on one line, the
-- guild cut with "…" to fit (the tooltip gives it whole); split: there is
-- room for a second line, so a guild that doesn't fit beside the level
-- takes it (cut only when wider than the card).
local function LevelGuild(e, room, split)
    local px = G.duel.linePx
    local W = function(t) return Book.Measure("gari", px, t) end
    local lv = type(e.lv) == "number" and e.lv > 0 and ("Level " .. e.lv) or nil
    if not e.gu then return { lv or "No guild known" } end
    local one = (lv and (lv .. "  ") or "") .. "<" .. e.gu .. ">"
    if W(one) <= room then return { one } end
    local head = (split or not lv) and "" or (lv .. "  ")
    local gu = e.gu
    while #gu > 1 and W(head .. "<" .. gu .. ">") > room do gu = LG.Shorten(gu) end
    if not lv or not split then return { head .. "<" .. gu .. ">" } end
    return { lv, "<" .. gu .. ">" }
end

-- lines: the card's name, as NameLines gave it; sub: its level and guild
-- lines (LevelGuild); extra: px both cards grew
local function LayCard(c, x0, x1, label, e, word, lines, sub, extra)
    local d = G.duel
    local y0, y1, cx = d.y0, d.y1 + extra, (x0 + x1) / 2
    c.rect, c.hot.e = { x0, y0, x1, y1 }, e
    c.card:Set(x0, y0, x1, y1)
    c.card:SetShown(true)
    c.print:Set(x0, y0, x1, y1)
    c.print:SetShown(true)
    Book.Hover.Refresh(c.hot)
    c.label:Set(label, cx, y0 + d.label, "m")
    local on = e ~= nil
    c.none:SetShown(not on)
    for _, t in ipairs({ c.medal, c.word, c.lines[1], c.lines[2] }) do t:SetShown(on) end
    if not on then
        c.tile:Hide() c.names[1]:Hide() c.names[2]:Hide() c.count:Set(nil, -999, -999) c.count.dash:Hide() c.hot:Hide()
        Book.HoverName(c.names[1].name, nil) Book.HoverName(c.names[2].name, nil)
        Put(c.none, cx, y0 + d.name - 20, "m")
        return
    end
    -- the medallion and its class tile at the card's left, the count to its right
    local mx, my = x0 + d.medalX, y0 + d.medal
    local half = 64 * d.medalR / 42
    c.medal:SetTexCoord(2 / 4, 3 / 4, 0, 1)
    Book.Box(c.medal, mx - half, my - half, mx + half, my + half)
    LG.SetTile(c.tile, e.c, mx - d.tile / 2, my - d.tile / 2, d.tile)
    local nx = (x0 + d.medalX * 2 + x1 - d.pad) / 2 + 4
    c.count:Set(e.count, nx, y0 + d.count, "m")
    Set(c.word, word)
    Put(c.word, nx, y0 + d.word, "m")
    -- the name in its class ink across the card (one line or two), its
    -- level and guild faded under it; a card with a one-line name beside a
    -- taller one keeps its lines centred in the same room
    local ny = y0 + d.name + math.floor((extra - (#lines + #sub - 2) * d.lh) / 2)
    -- a name in class ink can be hovered (style guide 1c), each of its lines; the card keeps its own
    -- highlight and click under it
    local known = e.c and e.c ~= "unknown"
    local who = known and Book.WhoIs(LG.Name(e.f) or e.n or "Unknown", e.c,
        { key = e.f, level = type(e.lv) == "number" and e.lv > 0 and e.lv or nil, race = e.ra, guild = e.gu }) or nil
    for i = 1, 2 do
        local n, t = c.names[i], lines[i]
        if t then
            local w = Book.Measure("friz", d.namePx, t)
            n:Set(t, known and e.c or nil, nil, math.floor(cx - w / 2), ny + (i - 1) * d.lh)
            Book.HoverName(n.name, who, c.hot)
        else
            n:Hide()
            Book.HoverName(n.name, nil)
        end
    end
    for i = 1, 2 do
        local fs = c.lines[i]
        fs:SetShown(sub[i] ~= nil)
        if sub[i] then
            Set(fs, sub[i])
            Put(fs, cx, ny + (#lines + i - 2) * d.lh + d.line - d.name, "m")
        end
    end
    c.hot.f, c.hot.e = e.f, e
    Book.Box(c.hot, x0, y0, x1, y1)
    c.hot:Show()
end

local function Build5(F)
    P5 = { plate = Book.Plate(F.L), slain = Block(F.L), struck = Block(F.L) }
    P5.prey, P5.bane = DuelCard(F.L), DuelCard(F.L)
    -- the blades printed twice over (a second MOD pass): the art director
    -- wanted them at the ink weight of the cards' printed rule (one pass read faint)
    P5.blades = { mod = Book.Tex(F.L, "BORDER", 1), mod2 = Book.Tex(F.L, "BORDER", 2), add = Book.Tex(F.L, "BORDER", 3) }
    P5.note = LG.Lines(F.L, G.foes.notePx, FADED)
    LG.CLASSES.P5 = P5
    LG.Heading(F.L, "Foes of Note", CX, LG.G.head.y)
    BuildWho(F.R)
end

-- Whom the second table's foes struck down (test13 L6: "Struck all six
-- characters down" read as one foe killing all six). The Allies circle
-- always holds your own characters too (docs/design/allies.md).
-- 3.10 (art director, with the Prey and Bane cards' "Our bane"): every
-- circle reads "Struck us down", one voice with the cards above it.
local STRUCK = { guild = "us", allies = "us", all = "us" }
local function Struck(ctx)
    if ctx.circle then return STRUCK[ctx.circle] or ctx.who end
    if ctx.plural then return "your characters" end
    return ctx.who
end

-- The cards' words: yours (one character or all of them, the player either
-- way), or a circle's, which counts you among the guild or allies.
local DUEL = { you = { "Your prey", "Your bane", "slain", "you fell" },
               circle = { "Our prey", "Our bane", "slain", "we fell" } }
LG.CLASSES.DUEL = DUEL

local NOTE = "No ally has shared a fight yet, so these are your own characters' foes."

local function Render5(F, ctx)
    local foes, g, d = ctx.s.foes or {}, G.foes, G.duel
    local Fr = Book.FRAME.L
    local slain, struck = foes.slain or {}, foes.struck or {}
    -- the cards: a name too wide takes a second line, and both cards grow
    local px0, px1, bx0, bx1 = Fr[1], CX - d.gap / 2, CX + d.gap / 2, Fr[3]
    local function Lines(e, x0, x1) return e and NameLines(LG.Name(e.f) or e.n or "Unknown", CardRoom(x0, x1)) or {} end
    local pl, bl = Lines(slain[1], px0, px1), Lines(struck[1], bx0, bx1)
    -- only a name grows the cards; a guild takes a line of its own only
    -- where the pair already has the room, else it is cut beside the level
    -- (art director: a name matters more than its guild)
    local extra = math.max(0, #pl - 1, #bl - 1) * d.lh
    local function Subs(e, x0, x1, names)
        if not e then return {} end
        return LevelGuild(e, CardRoom(x0, x1), #names - 1 < extra / d.lh)
    end
    local ps, bs = Subs(slain[1], px0, px1, pl), Subs(struck[1], bx0, bx1, bl)
    local w = ctx.circle and DUEL.circle or DUEL.you
    LayCard(P5.prey, px0, px1, w[1], slain[1], w[3], pl, ps, extra)
    LayCard(P5.bane, bx0, bx1, w[2], struck[1], w[4], bl, bs, extra)
    local E = Book.ARTS.emblem.blades
    local bw = d.blades
    local bh = math.floor(bw * E.mod.h / E.mod.w + 0.5)
    local by = math.floor((d.y0 + d.y1 + extra) / 2 - bh / 2)
    for key, t in pairs(P5.blades) do
        local mod = key ~= "add"
        Book.Sub(t, E[mod and "mod" or "add"])
        t:SetBlendMode(mod and "MOD" or "ADD")
        Book.Box(t, CX - bw / 2, by, CX + bw / 2, by + bh)
        t:Show()
    end
    -- the plate under the cards to the page's foot
    local top = d.y1 + extra + g.air
    P5.plate:Column(top, g.foot, "L")
    -- test13 L2: with no ally's fights in the log yet, the Allies view is
    -- your own characters' and matches All characters row for row: say so,
    -- under the second table (its window gives up rows for the room)
    local note = ctx.circle == "allies" and not ctx.s.othersFought
    local width = g.win[2] - g.win[1] - 8
    local noteH = note and (P5.note:Set(NOTE, CX, 0, width, g.noteLh) - g.noteLh) or 0
    local limit = g.foot - 10 - (note and (g.note + noteH + 4) or 0)
    local y1 = top + g.sub
    local v1 = math.max(1, math.min(#slain, g.show))
    local v2 = math.max(1, math.min(#struck, g.show))
    local function Bottom()
        local y2 = y1 + g.heads + g.rows + v1 * g.step + g.gap
        local _, win = Window(y2, v2)
        return win[4], y2
    end
    while Bottom() > limit do
        if v2 >= v1 and v2 > g.least then v2 = v2 - 1
        elseif v1 > g.least then v1 = v1 - 1
        elseif v2 > g.least then v2 = v2 - 1
        else break end
    end
    local y = LayBlock(P5.slain, y1, "Slain most", slain, "SLAIN", v1)
    y = LayBlock(P5.struck, y + g.gap, "Struck " .. Struck(ctx) .. " down", struck, "KILLS", v2)
    local _, win2 = Window(y - v2 * g.step - g.heads - g.rows, v2)
    P5.note:Set(note and NOTE or "", CX, win2[4] + g.note, width, g.noteLh)
    LayWho(ctx)
end

LG.spreads[LG.PAGE.foes] = { Build = Build5, Render = Render5, only = { 299, 640 } }
