-- Warpath: the chronicle's Battlegrounds tab (3.9.0)
-- As docs/design/battlegrounds-ux.md locks it: spread 1 (1B) is the record
-- and a card for every battleground the game lists; then one spread per
-- battleground (2A), and a last spread for the guild. 3.9.0 builds the
-- record and Arathi Basin's spread (ChronBattleAB.lua). The other
-- battlegrounds' cards and the guild's are printed faint, "coming in a
-- later update", and open nothing; their matches are recorded all the same
-- (Battle.lua), so their pages have history when they ship.
--
-- This file: the tab's frames, the footer (page arrows, "page N of M"),
-- navigation, the Share menu, the pieces both spreads draw (medals, the
-- "won with" box, the standing bar) and spread 1. Positions are render px
-- on the 1092x748 design canvas, as in the Ledger (ChronLedger.lua), whose
-- pieces this tab borrows.
local ADDON, ns = ...
local UISound, Print = ns.UISound, ns.Print
local Book, Chron, LG = ns.Book, ns.Chron, ns.ChronLedger
local Battle, Stats, Laurels = ns.Battle, ns.BattleStats, ns.Laurels
local view = Chron.view
local Put, Set, Str, Wpx = Book.Put, Book.Set, Book.Str, Book.Wpx
local INK, FADED, RUBRIC, SHADOW = Book.INK, Book.FADED, Book.RUBRIC, Book.SHADOW
local L0, LR, CX, R0, RR, RCX = LG.G.L0, LG.G.LR, LG.G.CX, LG.G.R0, LG.G.RR, LG.G.RCX

local db, gdb, myName
ns.OnBind(function() db, gdb, myName = ns.db, ns.gdb, ns.myName end)

local BG = { spreads = {} }
ns.ChronBattle = BG

-- The spreads in order: the record, then each battleground whose page is
-- built (Battle.FIELDS' `live`). The guild's spread comes later.
function BG.Pages()
    local list = { { key = "record", name = "The Record" } }
    for _, f in ipairs(Battle.FIELDS) do
        if f.live then list[#list + 1] = { key = f.key, name = f.name } end
    end
    return list
end

-- Memory only, as the Ledger's: the spread you left, the chosen match.
local state = { page = 1, pick = {} }
BG.state = state

local GEO = {
    head = 120,
    -- spread 1, left: the kicker, Won with (four rows, the rest scroll), old
    -- acquaintances, matches of note, the laurels line
    kick = 156,
    won = { sub = 192, rect = { L0, 202, LR, 338 }, win = { L0 + 4, 206, LR - 14, 334 }, cord = { LR - 8, 212, 328 },
            first = 228, step = 25 },
    acq = { sub = 372, first = 398, step = 24, n = 4 },
    note = { sub = 506, first = 532, step = 24, n = 4 },
    laurel = 638,
    -- spread 1, right: the cards
    cards = { top = 142, h = 92, gap = 6, thumb = 72 },
}
BG.GEO = GEO

---------------------------------------------------------------------------
-- Words
---------------------------------------------------------------------------

function BG.Me()
    local me = ns.DisplayName and ns.DisplayName(myName or "") or myName or "You"
    return (me and me:match("^%S+")) or "You"
end

function BG.Mins(s)
    if not s or s <= 0 then return nil end
    local m = math.floor(s / 60 + 0.5)
    return m < 1 and "under a minute" or m .. " min"
end

function BG.Pct(r) return r and (math.floor(r * 100 + 0.5) .. "%") or "" end

function BG.Res(m)
    return m.res == "won" and "Won" or m.res == "lost" and "Lost" or m.res == "left" and "Left" or "Fought"
end

function BG.Day(t) return LG.Day(t, "abbr") end

local function Plural(n, one, many) return n .. " " .. (n == 1 and one or many) end
BG.Plural = Plural

---------------------------------------------------------------------------
-- Pieces both spreads draw
---------------------------------------------------------------------------

-- A laurel's medal, in three tiers told apart by size and material
-- (round 4): common small in ink, tone on tone; uncommon middle in
-- rubric; rare large and gilt in a ring of leaves. A count beside it when
-- earned more than once. reach: the next standing laurel, faint rings only.
BG.MEDAL = {
    common = { r = 11, rim = { 40, 26, 12 }, fill = { 98, 72, 40 }, a = 0.85 },
    uncommon = { r = 14, rim = { 64, 22, 8 }, fill = { 122, 31, 15 }, a = 1 },
    rare = { r = 17, rim = { 70, 40, 8 }, fill = { 176, 128, 52 }, a = 1, wreath = { 96, 64, 20 } },
    fig = { 246, 226, 186 }, count = Book.COUNT,
}
local Medal = {}
Medal.__index = Medal
function BG.Medal(parent, rel, ox, oy)
    local m = setmetatable({ rel = rel, ox = ox, oy = oy }, Medal)
    m.rim = LG.Disc(parent, BG.MEDAL.common.rim, 1, "ARTWORK", 2)
    m.fill = LG.Disc(parent, BG.MEDAL.common.fill, 1, "ARTWORK", 3)
    m.core = LG.Disc(parent, BG.MEDAL.common.rim, 0.35, "ARTWORK", 4)
    m.wreath = LG.Ring(parent, 36, "ARTWORK", 1)
    m.faint = LG.Ring(parent, 32, "ARTWORK", 1)
    m.count = Str(parent, "gari", 14, BG.MEDAL.count)
    return m
end
-- tier: common/uncommon/rare; n: times earned (a count shows past 1);
-- reach: draw it faint (not yet earned); r: a fixed radius (a match row's
-- small medal: the tier shown by its material only). Returns its radius.
function Medal:Set(tier, n, cx, cy, reach, r)
    local T = BG.MEDAL[tier] or BG.MEDAL.common
    if r then
        local S = {}
        for k, v in pairs(T) do S[k] = v end
        S.r, S.wreath = r, nil
        T = S
    end
    local o = { self.rel, self.ox, self.oy }
    local function Tint(t, col, a) local r, g, b = Book.RGB(col) t:SetVertexColor(r, g, b, a) end
    self.faint:SetShown(reach and true or false)
    for _, t in ipairs({ self.rim, self.fill, self.core }) do t:SetShown(not reach) end
    self.wreath:SetShown(not reach and T.wreath ~= nil)
    if reach then
        self.faint:Set(cx, cy, T.r - 1, FADED, 0.35, 1.4, o[1], o[2], o[3])
    else
        Tint(self.rim, T.rim, T.a)
        Tint(self.fill, T.fill, T.a)
        Tint(self.core, T.rim, 0.3)
        LG.SetDisc(self.rim, cx, cy, T.r, o[1], o[2], o[3])
        LG.SetDisc(self.fill, cx, cy, T.r - 2, o[1], o[2], o[3])
        LG.SetDisc(self.core, cx, cy, math.max(2, T.r * 0.38), o[1], o[2], o[3])
        if T.wreath then self.wreath:Set(cx, cy, T.r + 3, T.wreath, 0.8, 2, o[1], o[2], o[3]) end
    end
    local many = (n or 0) > 1 and not reach
    self.count:SetShown(many)
    if many then
        Set(self.count, "\195\151" .. n)
        Put(self.count, cx + T.r + 3, cy + 5, "l", o[1], o[2], o[3])
    end
    self.r = T.r + (T.wreath and 3 or 0)
    return self.r
end
function Medal:Hide()
    for _, t in ipairs({ self.rim, self.fill, self.core }) do t:Hide() end
    self.wreath:SetShown(false)
    self.faint:SetShown(false)
    self.count:Hide()
end

-- A thin standing bar: a faded track and the reached part in rubric.
local SBar = {}
SBar.__index = SBar
function BG.StandBar(parent)
    local b = setmetatable({}, SBar)
    b.track = Book.Solid(parent, "ARTWORK", FADED, 0.22)
    b.fill = Book.Solid(parent, "ARTWORK", RUBRIC, 0.8, 1)
    return b
end
function SBar:Set(x0, x1, y, share, h)
    h = h or 4
    Book.Box(self.track, x0, y, x1, y + h)
    self.track:Show()
    local w = math.floor((x1 - x0) * math.max(0, math.min(1, share or 0)))
    self.fill:SetShown(w > 0)
    if w > 0 then Book.Box(self.fill, x0, y, x0 + w, y + h) end
end
function SBar:Hide() self.track:Hide() self.fill:Hide() end

-- The "won with" box: a framed sheet; its head line is your own rate,
-- then each condition: its name, "won N of M", a bar with a tick at your
-- own rate and the rate (rubric above yours, ink below). Under ten matches,
-- faded: "N so far, shows at 10". The strongest show first; the rest scroll.
local WonBox = {}
WonBox.__index = WonBox
function BG.WonBox(parent, g)
    local w = setmetatable({ g = g, rows = {} }, WonBox)
    w.sheet = Book.Sheet(parent, g.rect, g.win, g.cord)
    w.sheet.step = g.step
    local ch, ox, oy = w.sheet.child, g.win[1], g.win[2]
    w.o = { ch, ox, oy }
    w.head = Str(ch, "gari", 16, INK)
    w.empty = Str(ch, "gari", 15, Book.FADED2)
    return w
end
local function WonRow(w, i)
    local r = w.rows[i]
    if r then return r end
    local ch = w.o[1]
    local f = CreateFrame("Frame", nil, ch)
    r = { frame = f, label = Str(f, "friz", 14, INK), of = Str(f, "gari", 14, Book.FADED2),
        rate = Book.Bold(Str(f, "garb", 16, INK)), weak = Str(f, "gari", 12, FADED),
        track = Book.Solid(f, "ARTWORK", FADED, 0.2), fill = Book.Solid(f, "ARTWORK", RUBRIC, 0.75, 1),
        tick = Book.Solid(f, "ARTWORK", INK, 0.9, 2) }
    w.rows[i] = r
    return r
end
-- own, rows: Stats.WonWith's. what: where these matches were ("here", "in battle").
function WonBox:Set(own, rows)
    local g, o = self.g, self.o
    local x0, x1 = g.win[1] + 6, g.win[3] - 8
    local sheet = self.sheet
    sheet:Clear()
    local y = g.first
    if own.n == 0 then
        Set(self.head, "No match decided yet.")
    else
        Set(self.head, ("Your own rate: won %d of %d, %s"):format(own.won, own.n, BG.Pct(own.rate)))
    end
    Put(self.head, x0, y, "l", o[1], o[2], o[3])
    self.head:Show()
    y = y + g.step
    local barL, barR = x1 - 128, x1 - 52
    for i, c in ipairs(rows) do
        local r = WonRow(self, i)
        local col = c.short and FADED or INK
        local label = c.label
        local room = (c.short and x1 - 150 or barL - 70) - x0
        while #label > 4 and Book.Measure("friz", 14, label) + (c.weak and 30 or 0) > room do label = LG.Shorten(label) end
        Set(r.label, label)
        Book.Color(r.label, col)
        Put(r.label, x0, y, "l", o[1], o[2], o[3])
        r.label:Show()
        r.weak:SetShown(c.weak and true or false)
        if c.weak then
            Set(r.weak, "weak")
            Put(r.weak, x0 + Wpx(r.label) + 5, y, "l", o[1], o[2], o[3])
        end
        if c.short then
            Set(r.of, c.n .. " so far, shows at " .. Stats.MIN)
            Put(r.of, x1, y, "r", o[1], o[2], o[3])
            LG.Show(r.rate, false)
            r.track:Hide() r.fill:Hide() r.tick:Hide()
        else
            Set(r.of, c.won .. " of " .. c.n)
            Put(r.of, barL - 8, y, "r", o[1], o[2], o[3])
            Book.Box(r.track, barL, y - 7, barR, y - 2, o[1], o[2], o[3])
            r.track:Show()
            local fw = math.floor((barR - barL) * c.rate)
            r.fill:SetShown(fw > 0)
            if fw > 0 then Book.Box(r.fill, barL, y - 7, barL + fw, y - 2, o[1], o[2], o[3]) end
            local tx = math.floor(barL + (barR - barL) * (own.rate or 0))
            Book.Box(r.tick, tx, y - 10, tx + 1, y + 1, o[1], o[2], o[3])
            r.tick:Show()
            Set(r.rate, BG.Pct(c.rate))
            Book.Color(r.rate, own.rate and c.rate > own.rate and RUBRIC or INK)
            Put(r.rate, x1, y, "r", o[1], o[2], o[3])
            LG.Show(r.rate, true)
        end
        r.of:Show()
        Book.Box(r.frame, g.win[1], y - 18, g.win[3], y + 6, o[1], o[2], o[3])
        sheet:Add(r.frame, y - 18 - g.win[2], y + 6 - g.win[2])
        r.frame:Show()
        y = y + g.step
    end
    for i = #rows + 1, #self.rows do self.rows[i].frame:Hide() end
    self.empty:SetShown(#rows == 0)
    if #rows == 0 then
        Set(self.empty, "Rates by company, hour and place appear as matches are recorded.")
        Put(self.empty, x0, y, "l", o[1], o[2], o[3])
    end
    sheet:SetContent(y - g.step + 8 - g.win[2])
end

---------------------------------------------------------------------------
-- Share (plain chat lines, as Campaigns shares; never from inside)
---------------------------------------------------------------------------

local DASH = " \226\128\148 "

function BG.MatchLine(m)
    local f = Battle.BY[m.bg]
    local bits = {}
    local res = m.res == "won" and "victory" or m.res == "lost" and "defeat" or m.res == "left" and "left early" or "fought"
    local head = ("[Warpath] %s, %s%s%s"):format(f and f.name or m.bg, BG.Day(m.at), DASH, res)
    if m.len and m.res ~= "left" then head = head .. " in " .. (BG.Mins(m.len) or "") end
    if m.score and m.score[1] and m.res ~= "left" then head = head .. (", %d to %d"):format(m.score[1], m.score[2]) end
    bits[#bits + 1] = head .. "."
    if m.kb then bits[#bits + 1] = Plural(m.kb, "killing blow", "killing blows") .. ", " .. Plural(m.d or 0, "death", "deaths") .. "." end
    if m.cols and m.cols[Battle.ASSAULTED] then
        bits[#bits + 1] = Plural(m.cols[Battle.ASSAULTED], "base assaulted", "bases assaulted") .. ", " ..
            m.cols[Battle.DEFENDED] .. " defended."
    end
    if m.laurels then
        local l = Laurels.BY[m.laurels[1]]
        if l then bits[#bits + 1] = "Laurel: " .. l.name .. "." end
    end
    return ns.Campaign.Clip(table.concat(bits, " "))
end

function BG.FieldLine(bg)
    local f, t = Battle.BY[bg], Battle.Store() and Battle.Store().totals[bg]
    if not t or t.n == 0 then return nil end
    local s = ("[Warpath] %s%s%d won, %d lost of %d on record."):format(f.name, DASH, t.w, t.l, t.n)
    if t.cols[Battle.ASSAULTED] then
        s = s .. (" %d bases assaulted, %d defended."):format(t.cols[Battle.ASSAULTED], t.cols[Battle.DEFENDED] or 0)
    end
    local rep = Battle.Rep(bg)
    if rep and rep.name then s = s .. " " .. rep.name .. ": " .. Stats.StandingName(rep.reaction) .. "." end
    local n = #Laurels.Earned(bg)
    if n > 0 then s = s .. " " .. Plural(n, "laurel", "laurels") .. "." end
    return ns.Campaign.Clip(s)
end

function BG.RecordLine()
    local s = Stats.All()
    if s.n == 0 then return nil end
    local n = Laurels.Summary()
    return ns.Campaign.Clip(("[Warpath] Battlegrounds%s%d won, %d lost of %d on record.%s"):format(DASH, s.w, s.l, s.n,
        n > 0 and (" " .. Plural(n, "laurel", "laurels") .. " earned.") or ""))
end

-- title: the menu's title; line: the line to send (nil: nothing yet).
function BG.ShareMenu(owner, title, line)
    if not line then Print("nothing to share yet: no match on record here.") return end
    local function To(where, who) return function() ns.Campaign.Send({ line }, where, who) end end
    local items = { { text = "Guild", func = To("guild") }, { text = "Party / raid", func = To("party") },
        { text = "Say", func = To("say") } }
    local target = UnitExists("target") and UnitIsPlayer("target") and UnitName("target")
    if target and target ~= myName then items[#items + 1] = { text = "Whisper " .. target, func = To("whisper", target) } end
    if not ns.Menu(owner, title, items) then ns.Campaign.Send({ line }, "guild") end
end

function BG.ShareButton(parent, onClick, tip)
    local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    Book.Box(b, 942, 99, 1019, 120)
    b:SetText("Share")
    b:SetScript("OnClick", onClick)
    b:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:AddLine(tip())
        GameTooltip:AddLine("One line in guild, party, say or a whisper.", 0.8, 0.8, 0.8)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    return b
end

---------------------------------------------------------------------------
-- Spread 1: The Record | The Battlegrounds
---------------------------------------------------------------------------

local P1

local function Thumb(i, blend)
    local t = P1.art[i]
    if not t then t = P1.artFrame:CreateTexture(nil, "ARTWORK", nil, 1) P1.art[i] = t end
    t:SetBlendMode(blend)
    t:SetDesaturated(false)
    t:SetVertexColor(1, 1, 1, 1)
    t:SetAlpha(1)
    t:Show()
    return t
end

local function Build1(F)
    local L, R = F.L, F.R
    P1 = { art = {}, cards = {} }
    BG.P1 = P1
    LG.Heading(L, "The Record", CX, GEO.head)
    P1.kick = LG.Kicker(L, 12)
    P1.wonSub = LG.Sub(L)
    P1.won = BG.WonBox(L, GEO.won)
    P1.acqSub, P1.noteSub = LG.Sub(L), LG.Sub(L)
    P1.acq, P1.notes = {}, {}
    for i = 1, GEO.acq.n do
        P1.acq[i] = { name = LG.NameStr(L, 15), line = Str(L, "gari", 14, Book.FADED2) }
    end
    for i = 1, GEO.note.n do
        local hot = LG.Hot(L, nil, function(self) if self.m then BG.OpenMatch(self.m) end end)
        P1.notes[i] = { hot = hot, label = Str(L, "friz", 14, INK), line = Str(L, "gari", 14, INK) }
    end
    P1.acqNone = Str(L, "gari", 14, Book.FADED2)
    P1.noteNone = Str(L, "gari", 14, Book.FADED2)
    P1.laurel = Str(L, "gari", 15, INK)
    P1.laurelMedal = BG.Medal(L)

    LG.Heading(R, "The Battlegrounds", RCX, GEO.head)
    P1.share = BG.ShareButton(R, function(self) BG.ShareMenu(self, "Share your record", BG.RecordLine()) end,
        function() return "Share your record" end)
    P1.artFrame = CreateFrame("Frame", nil, R)
    P1.artFrame:SetAllPoints(R)
end

-- A card: a printed frame, a thumbnail of the map (or the battleground's
-- name alone), its name, a line of figures, the standing with its bar and
-- its latest laurel. Faint and closed for a battleground whose page isn't
-- built yet.
local function Card(i)
    local c = P1.cards[i]
    if c then return c end
    local R = P1.artFrame
    local hot = LG.Hot(R, nil, function(self) if self.key then BG.Open(self.key) end end)
    hot:SetScript("OnEnter", function(self) if self.key then Book.Color(self.c.name, RUBRIC) end end)
    hot:SetScript("OnLeave", function(self) if self.key then Book.Color(self.c.name, INK) end end)
    c = { hot = hot, frame = Book.Frame(R), name = Book.Bold(Str(R, "friz", 17, INK)), line = Str(R, "gari", 15, INK),
        rep = Str(R, "gari", 13, Book.FADED2), bar = BG.StandBar(R), soon = Str(R, "gari", 14, FADED),
        medal = BG.Medal(R), lname = Str(R, "gari", 13, INK), lcount = Str(R, "gari", 12, Book.FADED2),
        chev = Str(R, "friz", 13, RUBRIC) }
    hot.c = c
    P1.cards[i] = c
    return c
end

local function LayCard(c, f, y0, ti)
    local g = GEO.cards
    local y1 = y0 + g.h
    c.frame:Set(R0, y0, RR, y1)
    local open = f.live
    local t = Battle.Store() and Battle.Store().totals[f.key]
    -- the thumbnail: the battleground's map, printed; faint for a page to come
    local tx, ty, ts = R0 + 12, y0 + 10, g.thumb
    local before = ti
    if f.map then
        ti = Book.WorldPrint(Thumb, ti, { 0.2, 0.15, 0.8, 0.85 }, tx, ty, ts, ts, P1.artFrame, { map = f.map, frac = true,
            lighten = open and 0 or 0.55 })
    end
    for k = before, ti - 1 do if P1.art[k] then P1.art[k]:SetAlpha(open and 1 or 0.6) end end
    local x = tx + ts + 14
    Set(c.name, f.name)
    Book.Color(c.name, open and INK or FADED)
    Put(c.name, x, y0 + 28, "l")
    LG.Show(c.name, true)
    c.hot.key = open and f.key or nil
    c.hot:EnableMouse(open and true or false)
    Book.Box(c.hot, R0, y0, RR, y1)
    c.hot:Show()
    c.chev:SetShown(open and true or false)
    if open then
        Set(c.chev, "Open")
        Put(c.chev, RR - 12, y0 + 28, "r")
    end
    local n = t and t.n or 0
    if open then
        c.soon:Hide()
        if n == 0 then
            Set(c.line, "Not yet fought")
            Book.Color(c.line, FADED)
        else
            Set(c.line, ("Won %d, lost %d of %d"):format(t.w, t.l, n))
            Book.Color(c.line, INK)
        end
        Put(c.line, x, y0 + 50, "l")
        c.line:Show()
        local rep = Battle.Rep(f.key)
        if rep and rep.name then
            local share = (rep.hi > rep.lo) and (rep.cur - rep.lo) / (rep.hi - rep.lo) or 1
            Set(c.rep, rep.name .. ": " .. Stats.StandingName(rep.reaction))
            Put(c.rep, x, y0 + 70, "l")
            c.rep:Show()
            c.bar:Set(x, x + 150, y0 + 76, share, 3)
        else
            Set(c.rep, "Its faction not yet met")
            Put(c.rep, x, y0 + 70, "l")
            c.rep:Show()
            c.bar:Hide()
        end
        local earned = Laurels.Earned(f.key)
        local latest
        for _, e in ipairs(earned) do if not latest or (e.e.last or 0) > (latest.e.last or 0) then latest = e end end
        if latest then
            c.medal:Set(latest.tier, nil, RR - 128, y0 + 64)
            Set(c.lname, latest.l.name)
            Put(c.lname, RR - 104, y0 + 62, "l")
            c.lname:Show()
            Set(c.lcount, Plural(#earned, "laurel", "laurels"))
            Put(c.lcount, RR - 104, y0 + 78, "l")
            c.lcount:Show()
        else
            c.medal:Hide() c.lname:Hide() c.lcount:Hide()
        end
    else
        c.line:Hide() c.rep:Hide() c.bar:Hide() c.medal:Hide() c.lname:Hide() c.lcount:Hide()
        Set(c.soon, n > 0 and ("Coming in a later update. " .. Plural(n, "match", "matches") .. " kept for it.")
            or "Coming in a later update.")
        Put(c.soon, x, y0 + 54, "l")
        c.soon:Show()
    end
    return ti
end

local function Render1(F)
    local all = Stats.All()
    -- the kicker
    local hours = math.floor(all.secs / 3600 + 0.5)
    if all.n == 0 then
        P1.kick:Set("No match on record yet", CX, GEO.kick, 30, L0, LR)
    else
        P1.kick:Set(("%s \194\183 won %d \194\183 lost %d \194\183 since %s"):format(Plural(all.n, "match", "matches"),
            all.w, all.l, LG.Day(all.first, "short")), CX, GEO.kick, 30, L0, LR)
    end
    -- won with, across every battleground
    P1.wonSub:Set("Won with", L0, GEO.won.sub, LR)
    local own, rows = Stats.WonWith(nil)
    P1.won:Set(own, rows)
    -- old acquaintances
    local g = GEO.acq
    P1.acqSub:Set("Old acquaintances", L0, g.sub, LR)
    local acq = Stats.Acquaintances(g.n)
    for i, r in ipairs(P1.acq) do
        local e = acq[i]
        if e then
            local y = g.first + (i - 1) * g.step
            r.name:Set((ns.DisplayName and ns.DisplayName(e.n)) or e.n, e.c, nil, L0 + 8, y, 200)
            Set(r.line, ("met %s, your side won %d"):format(LG.Times(e.met), e.won))
            Put(r.line, LR - 4, y, "r")
            r.line:Show()
        else
            r.name:Hide() r.line:Hide()
        end
    end
    P1.acqNone:SetShown(#acq == 0)
    if #acq == 0 then
        Set(P1.acqNone, "Enemies you meet in three matches are written here.")
        Put(P1.acqNone, L0 + 8, g.first, "l")
    end
    -- matches of note
    g = GEO.note
    P1.noteSub:Set("Matches of note", L0, g.sub, LR)
    local notes = Stats.OfNote()
    for i, r in ipairs(P1.notes) do
        local e = notes[i]
        if e then
            local y = g.first + (i - 1) * g.step
            local m = e.m
            local f = Battle.BY[m.bg]
            local fig = e.label == "The longest" and BG.Mins(m.len) or e.label == "The fastest victory" and BG.Mins(m.len)
                or e.label == "The most killing blows" and Plural(m.kb, "blow", "blows")
                or e.label == "The most healing" and (LG.Comma(m.heal) .. " healed")
                or (m.score and (m.score[1] .. " to " .. m.score[2])) or ""
            Set(r.label, e.label)
            Put(r.label, L0 + 8, y, "l")
            r.label:Show()
            Set(r.line, ("%s, %s: %s"):format(f and f.name or m.bg, BG.Day(m.at), fig))
            Put(r.line, LR - 4, y, "r")
            r.line:Show()
            r.hot.m = f and f.live and m or nil
            Book.Box(r.hot, L0, y - 18, LR, y + 6)
            r.hot:SetShown(r.hot.m ~= nil)
        else
            r.label:Hide() r.line:Hide() r.hot:Hide()
        end
    end
    P1.noteNone:SetShown(#notes == 0)
    if #notes == 0 then
        Set(P1.noteNone, "None yet: the longest, the fastest win, the most blows and the closest.")
        Put(P1.noteNone, L0 + 8, g.first, "l")
    end
    -- the laurels line
    local n, latest = Laurels.Summary()
    if latest then
        local tier = Laurels.Tier(latest.l, latest.e.step)
        P1.laurelMedal:Set(tier, nil, L0 + 18, GEO.laurel - 6)
        Set(P1.laurel, ("%s earned \194\183 the latest %s, %s"):format(Plural(n, "laurel", "laurels"), latest.l.name,
            BG.Day(latest.e.last)))
        Put(P1.laurel, L0 + 42, GEO.laurel, "l")
    else
        P1.laurelMedal:Hide()
        Set(P1.laurel, "Laurels are earned in battle.")
        Book.Color(P1.laurel, Book.FADED2)
        Put(P1.laurel, CX, GEO.laurel, "m")
    end
    if latest then Book.Color(P1.laurel, INK) end
    P1.laurel:Show()
    -- the cards: every battleground the game lists, then the guild's
    local list = Battle.List()
    local cg, ti = GEO.cards, 1
    local k = 0
    for _, f in ipairs(list) do
        k = k + 1
        ti = LayCard(Card(k), f, cg.top + (k - 1) * (cg.h + cg.gap), ti)
    end
    k = k + 1
    ti = LayCard(Card(k), { key = "guild", name = "The Guild" }, cg.top + (k - 1) * (cg.h + cg.gap), ti)
    for i = k + 1, #P1.cards do
        local c = P1.cards[i]
        c.hot:Hide() c.frame:SetShown(false)
    end
    for i = ti, #P1.art do P1.art[i]:Hide() end
end

BG.spreads.record = { Build = Build1, Render = Render1 }

---------------------------------------------------------------------------
-- The frame: the spreads, the footer, navigation
---------------------------------------------------------------------------

local P

local function Turn(to)
    local pages = BG.Pages()
    if to < 1 or to > #pages or to == state.page then return end
    state.page = to
    UISound("IG_ABILITY_PAGE_TURN", 836)
    Chron.Render()
end
BG.Turn = Turn

-- Open a battleground's spread (a card's click).
function BG.Open(key)
    for i, p in ipairs(BG.Pages()) do if p.key == key then Turn(i) return true end end
end

-- Open the spread a match belongs to with that match chosen.
function BG.OpenMatch(m)
    state.pick[m.bg] = m.at
    if not BG.Open(m.bg) then Chron.Render() end
end

local function Build(book)
    local L = CreateFrame("Frame", nil, book)
    L:SetAllPoints(book)
    local R = CreateFrame("Frame", nil, book)
    R:SetAllPoints(book)
    P = { L = L, R = R, built = {} }
    book.bg = P
    local ft = Book.Footer(L)
    P.foot = ft
    P.prev = ft:Arrow("prev", function() Turn(state.page - 1) end)
    P.next = ft:Arrow("next", function() Turn(state.page + 1) end)
    P.count = ft:Count("")
    P.only = Str(L, "gari", 14, FADED)
end

local function Spread(key)
    local F = P.built[key]
    if not F then
        local sp = BG.spreads[key]
        if not sp then return end
        F = { L = CreateFrame("Frame", nil, P.L), R = CreateFrame("Frame", nil, P.R), key = key }
        F.L:SetAllPoints(P.L)
        F.R:SetAllPoints(P.R)
        sp.Build(F)
        P.built[key] = F
    end
    return F
end
BG.Spread = function(key) return P and Spread(key) end

local function Render()
    if not P then return end
    local book = Chron.book
    book.left.number:SetText("")
    book.right.number:SetText("")
    local pages = BG.Pages()
    if state.page > #pages then state.page = 1 end
    local key = pages[state.page].key
    for k, F in pairs(P.built) do
        F.L:SetShown(k == key)
        F.R:SetShown(k == key)
    end
    local F = Spread(key)
    if F then BG.spreads[key].Render(F) end
    local n = state.page
    if n > 1 then P.prev:Set(pages[n - 1].name) else P.prev:Hide() end
    if n < #pages then P.next:Set(pages[n + 1].name) else P.next:Hide() end
    P.foot:Count("page " .. n .. " of " .. #pages)
    -- 3.9.0 records only this character's matches; the footer says so
    Set(P.only, BG.Me() .. "'s battles, from 3.9 on")
    Put(P.only, Book.Row().ctl, Book.Row().base, "m")
    P.only:Show()
    P.foot:Lay()
end
BG.Render = Render

Chron.pages.battlegrounds = {
    Build = Build,
    Render = Render,
    Open = function() if Battle.Store then Battle.Store() end end,
}

function BG.Frames() return P end
