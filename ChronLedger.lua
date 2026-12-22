-- Warpath: the chronicle's Ledger tab (3.8.5)
-- Seven spreads, as docs/design/chronicle-ledger.md sets them. This file is
-- the frame they share: the footer (the game's page-turn arrows with the
-- neighbouring spreads' names, "page N of 8", the account toggle), the
-- navigation and its memory, the figures (Ledger.Stats or Ledger.Account),
-- and the drawing pieces every spread uses. Each spread is its own file
-- (ChronLedgerTally, ChronLedgerHours, ChronLedgerClasses, ChronLedgerLands,
-- ChronLedgerWilds), registers in ChronLedger.spreads[n] and is built the
-- first time it's turned to. Page 0 is the contents (3.9.0,
-- ChronLedgerContents): front matter, unnumbered, so the chapters keep
-- "page N of 8".
--
-- Every position is the spec's, in render px on the 1092x748 design canvas
-- (Book.X/Y convert); each spread keeps its numbers as data (GEOMETRY),
-- which tests compare with the built frames.
local ADDON, ns = ...
local UISound = ns.UISound
local Book, Chron = ns.Book, ns.Chron
local view = Chron.view
local Put, Set, Str, Wpx = Book.Put, Book.Set, Book.Str, Book.Wpx
local INK, FADED, RUBRIC, SHADOW, LEVEL = Book.INK, Book.FADED, Book.RUBRIC, Book.SHADOW, Book.LEVEL

local db, gdb, myName
ns.OnBind(function() db, gdb, myName = ns.db, ns.gdb, ns.myName end)

local LG = { spreads = {} }
ns.ChronLedger = LG

-- The spec's colours beyond the canon's.
LG.DEEP, LG.DEEP_EDGE = { 96, 14, 8 }, { 40, 6, 2 }   -- "the most": the busiest hour, day, calendar day
LG.DEATH = { 70, 46, 22 }                             -- deaths' bars and figures
LG.BAND = { 150, 34, 16 }                             -- the chosen row's band
LG.TOP_FIG = { 120, 80, 20 }                          -- an hours strip's busiest figure

local G = {
    -- 3.8.5-test7: the columns inside Book.SAFE (L 81-502, R 590-1012), with
    -- a few px to spare for Friz, which runs wider in game than in renders
    L0 = 96, LR = 498, CX = 299, R0 = 598, RR = 992, RCX = 793,
    -- the page-top rule (Book.TOP, test13 A1): titles on 134, content from 158
    head = { y = Book.TOP.title, px = 25, orn = 13, half = 110 },
    foot = { y = 694, navY = 692, prev = 106, next = 990, page = 793,
             arrowL = { 70.9, 671.6, 705.2 }, arrowR = 1026.1 },
    toggle = { x = 250, y = 675, w = 240, h = 26, px = 14 },   -- one segmented control (T1)
    -- "Only {Name} has opened the chronicle since 3.8.5.": once a spread,
    -- where that spread leaves room (its `only` = { x, y }); at the top of the
    -- pages it ran into the page's edge and the Tally's kicker (3.8.5-test4)
    only = { px = 16, at = { 793, 664 } },
}
LG.G = G
-- 3.10 (stat keeper review 1, items 6 and 7; Joe 2026-12-18): seven spreads.
-- The Foes sit beside The Classes (both are who you fought), and My Lands
-- and My Travels are one spread with a War / Travels choice.
LG.NAMES = { "The Tally", "The Foes", "The Classes", "The Hours", "My Lands", "The Wilds", "The Guild" }
LG.PAGE = { tally = 1, foes = 2, classes = 3, hours = 4, lands = 5, wilds = 6, guild = 7 }
LG.LANDS_N = LG.PAGE.lands
LG.GUILD = LG.PAGE.guild   -- the spread the account view doesn't apply to
-- The circles' switch (3.9.0, docs/design/allies.md): Guild / Allies /
-- All, on every spread that can answer them (step 4 turned it on).
LG.CIRCLES = { "guild", "allies", "all" }
-- the view tabs' words (3.9.0, test13 K2, newcomer clarity 1b): "All characters"
-- beside "All" read as the same thing, so yours say whose they are and the
-- last circle says who it holds
LG.MINE_LABEL = "My characters"
LG.CIRCLE_LABELS = { "Guild", "Allies", "Everyone" }
LG.CIRCLES_ON = true

-- Memory only: the spread you left (0, the contents, until you choose
-- one: 3.9.0), the toggle (account: All characters;
-- circle: "guild", "allies", "all" or nil, one choice across both rows),
-- each spread's choices (month, continent, land, folds). Gone at a
-- /reload (Claude's call).
local state = { page = 0, account = false, circle = nil, lmode = "war" }
LG.state = state

-- Is spread n My Lands showing Travels (this character's only)?
function LG.Travelling(n) return n == LG.PAGE.lands and state.lmode == "travels" end

---------------------------------------------------------------------------
-- Words
---------------------------------------------------------------------------

local function Me()
    local me = ns.DisplayName and ns.DisplayName(myName or "") or myName or "You"
    return (me and me:match("^%S+")) or "You"
end
LG.Me = Me

local function Cap(s) return (s:gsub("^%l", string.upper)) end
LG.Cap = Cap

function LG.Times(n)
    if n == 1 then return "once" elseif n == 2 then return "twice" end
    return ns.NumberWord(n) .. " times"
end

-- 22 -> "ten at night", 19 -> "seven in the evening" (Claude's call on
-- where the evening ends).
function LG.HourWords(h)
    if h == 0 then return "midnight" elseif h == 12 then return "noon" end
    local twelve = h % 12
    local part = h < 12 and "in the morning" or h < 18 and "in the afternoon" or h < 22 and "in the evening" or "at night"
    return ns.NumberWord(twelve) .. " " .. part
end

-- "Tuesday, November 24"; short: "November 24"; abbr: "Nov 24".
function LG.Day(t, how)
    local d = date("*t", t)
    local month = ns.MonthName(d.month)
    if how == "short" then return month .. " " .. d.day end
    if how == "abbr" then return month:sub(1, 3) .. " " .. d.day end
    return ns.DayName(d.wday) .. ", " .. month .. " " .. d.day
end

-- 1402.6 -> "1,402.6"; 1696 -> "1,696"
function LG.Comma(v, places)
    local s = places and ("%." .. places .. "f"):format(v) or tostring(math.floor(v + 0.5))
    local int, frac = s:match("^(%d+)(.*)$")
    if not int then return s end
    int = int:reverse():gsub("(%d%d%d)", "%1,"):reverse():gsub("^,", "")
    return int .. frac
end

-- One character off the end of a text, then an ellipsis.
function LG.Shorten(s)
    s = s:gsub("\226\128\166$", "")
    s = s:gsub("[%z\1-\127\194-\244][\128-\191]*$", "")
    return s .. "\226\128\166"
end

function LG.Name(key) return key and (ns.DisplayName(key) or key) or nil end

---------------------------------------------------------------------------
-- The figures: this character's, or every character's added together
---------------------------------------------------------------------------

local cache = {}

function LG.Invalidate()
    cache = {}
    if ns.LedgerCircle then ns.LedgerCircle.Invalidate() end
end

-- account: Ledger.Account; otherwise Ledger.Stats. Inside pcall: on an
-- error the page says the Ledger couldn't be read.
function LG.Data(account)
    local k = account and "all" or "me"
    if cache[k] == nil then
        local ok, s
        if account then ok, s = pcall(ns.Ledger.Account, gdb)
        else ok, s = pcall(ns.Ledger.Stats, db, gdb) end
        if not ok then ns.Print("couldn't read the Ledger: " .. tostring(s)) end
        cache[k] = ok and s or false
    end
    return cache[k] or nil
end

-- A circle's figures (LedgerCircle), with its spread 7 rows; nil when the
-- log doesn't hold that circle (sharing off, no guild).
function LG.CircleData(view)
    local LC = ns.LedgerCircle
    if not LC then return nil end
    local ok, s = pcall(LC.Data, view)
    if not ok then
        ns.Print("couldn't read the Ledger: " .. tostring(s))
        return nil
    end
    if s and not s.guild then
        local me = ns.Log and ns.Log.MyName and ns.Log.MyName() or myName
        local okG, g = pcall(ns.Ledger.Guild, {}, me, view == "allies" and {} or ns.Ledger.Roster(), s.T)
        if okG then
            g.inGuild, g.log, g.circle = true, true, view
            s.guild = g
        else
            ns.Print("couldn't read the Ledger's rows: " .. tostring(g))
        end
    end
    return s
end

-- A circle's words (Claude's call on the wording): "the guild" and its
-- verbs singular, "your allies" and "the guild and allies" plural.
local CIRCLE_WHO = {
    guild = { "the guild", "the guild's", " has", "The guild's war" },
    allies = { "your allies", "your allies'", " have", "Your allies' war" },
    all = { "the guild and allies", "the guild and allies'", " have", "The war together" },
}
-- war: the Tally's kicker, short enough for one line with "since ..."
function LG.CircleContext(s, view)
    local w = CIRCLE_WHO[view]
    return { s = s, circle = view, me = Me(), who = w[1], poss = w[2], has = w[3], war = w[4], plural = true }
end

-- Whether a spread draws a part of the answer: LG.Answers(s, "tally",
-- "yards") is false for a circle, whose log doesn't carry yards.
function LG.Answers(s, kind, key)
    return not (s and s.answers) or (s.answers[kind] and s.answers[kind][key]) or false
end

-- Whose ledger it is, for the chronicler's lines: who ("Lethality", or "all
-- three characters"), poss ("Lethality's", "all three characters'"),
-- plural (the account's several characters).
function LG.Context(s, account)
    local ctx = { s = s, account = account, me = Me() }
    local n = account and #(s.chars or {}) or 1
    if n > 1 then
        ctx.who = "all " .. ns.NumberWord(n) .. " characters"
        ctx.poss, ctx.plural = ctx.who .. "'", true
    else
        local only = account and s.chars and s.chars[1]
        ctx.who = only and ((ns.DisplayName(only) or only):match("^%S+")) or ctx.me
        ctx.poss = ctx.who .. "'s"
    end
    ctx.only = account and n == 1 and ctx.who or nil
    return ctx
end

---------------------------------------------------------------------------
-- Drawing pieces. Every Set takes render px; rel/ox/oy (a scroll child and
-- its window's top-left) default to the book's top-left.
---------------------------------------------------------------------------

local function Show(fs, on)
    fs:SetShown(on)
end
LG.Show = Show

function LG.Str(parent, face, px, col) return Str(parent, face, px, col) end

-- A page heading: Morpheus small caps in rubric with the 1 px shadow, the
-- ornament 13 px below (half-width 110, or 100 under a smaller heading).
function LG.Heading(parent, text, cx, y, px, half)
    px = px or G.head.px
    local h = Book.Caps(parent, "morph", px, RUBRIC, { ratio = 0.78, track = 0.6, shadow = SHADOW })
    h:Set(text, cx, y, "m")
    Book.Ornament(parent, cx, y + G.head.orn, half or (px > 24 and G.head.half or 100))
    return h
end

-- A sub-heading: Morpheus small caps 16 (lower case at 0.76), rubric, with
-- a faded hairline (0.3) to x1, 5 px above the baseline.
local Sub = {}
Sub.__index = Sub
function LG.Sub(parent, rel, ox, oy)
    return setmetatable({ caps = Book.Caps(parent, "morph", 16, RUBRIC, { ratio = 0.76, track = 0.6, shadow = SHADOW }),
        rule = Book.Solid(parent, "ARTWORK", FADED, 0.3), rel = rel, ox = ox, oy = oy }, Sub)
end
function Sub:Set(text, x, y, x1)
    local w = self.caps:Set(text, x, y, "l", self.rel, self.ox, self.oy)
    local a = math.floor(x + w + 10)
    if x1 and x1 > a then
        Book.Box(self.rule, a, y - 5, math.floor(x1), y - 4, self.rel, self.ox, self.oy)
        self.rule:Show()
    else
        self.rule:Hide()
    end
    self.width = w
    return w
end
function Sub:SetShown(on) self.caps:SetShown(on) self.rule:SetShown(on and self.width ~= nil) end

-- Friz letterspaced capitals, faded, between short rubric rules.
local Kicker = {}
Kicker.__index = Kicker
function LG.Kicker(parent, px)
    return setmetatable({ px = px, caps = Book.Caps(parent, "friz", px, FADED, { track = 1.2 }),
        caps2 = Book.Caps(parent, "friz", px, FADED, { track = 1.2 }),
        rules = { Book.Rule(parent, 0, 1, 0, RUBRIC, 0.55), Book.Rule(parent, 0, 1, 0, RUBRIC, 0.55) } }, Kicker)
end
LG.KICK = { lead = 15, minRule = 6 }
-- rules: each rule's length, cut so neither passes lo / hi (render px) when
-- given: the measured text in game is wider than the design's. When the
-- line with its rules can't fit between lo and hi (3.8.5-test7 in game:
-- "THE WAR OF ALL THREE CHARACTERS . SINCE NOVEMBER 16" ran past the page
-- and onto the figures), it splits at its " . " into two lines centred on
-- y, the rules beside the first. Returns the number of lines.
-- bare: a line that fits without its rules stays one line, its rules left
-- off, for a kicker with a card close under it (2026-12-20: two lines put
-- "since November 26" 6 px onto the Guild spread's sheet, Everyone view).
function Kicker:Set(text, cx, y, rules, lo, hi, bare)
    text = text:upper()
    local one, two = text, nil
    local w = self.caps:Set(one, cx, y, "m")
    local room = (lo and hi) and (hi - lo) or math.huge
    if w + 2 * (12 + LG.KICK.minRule) > room and not (bare and w <= room) then
        local a, b = text:match("^(.-)%s*\194\183%s*(.+)$")
        if a then one, two = a, b end
    end
    self.caps2:SetShown(two ~= nil)
    local y1 = two and math.floor(y - LG.KICK.lead / 2 + 0.5) or y
    w = self.caps:Set(one, cx, y1, "m")
    if two then self.caps2:Set(two, cx, y1 + LG.KICK.lead, "m") end
    local a, b = math.floor(cx - w / 2 - 12), math.floor(cx + w / 2 + 12)
    local l = math.min(rules, lo and a - lo or rules, hi and hi - b or rules)
    for _, r in ipairs(self.rules) do r:SetShown(l >= LG.KICK.minRule) end
    if l >= LG.KICK.minRule then
        Book.Box(self.rules[1], a - l, y1 - 4, a, y1 - 3)
        Book.Box(self.rules[2], b, y1 - 4, b + l, y1 - 3)
    end
    self.width, self.lines = w, two and 2 or 1
    return self.lines
end

-- Column heads: Friz capitals, letterspaced 1.0.
function LG.Head(parent, px, col) return Book.Caps(parent, "friz", px or 10, col or FADED, { track = 1.0 }) end

-- Two column heads right-aligned over their figures at x1 and x2: the first
-- moves left when the second's measured width would reach it (Friz in game
-- is wider than the design's stand-in: "KILLDEATHS", 3.8.5-test4).
LG.HEAD_GAP = 8
function LG.HeadPair(h1, t1, x1, h2, t2, x2, y, rel, ox, oy)
    local w2 = h2:Set(t2, x2, y, "r", rel, ox, oy)
    local w1 = h1:Set(t1, math.min(x1, x2 - w2 - LG.HEAD_GAP), y, "r", rel, ox, oy)
    return w1, w2
end

-- A figure: EB Garamond Bold, faux bold, in ink (3.8.5-test7: figures in
-- ink, only "the most" in deep rubric); a zero is an en dash in EB Garamond
-- Italic, faded, two px smaller.
local Num = {}
Num.__index = Num
function LG.Num(parent, px, col, rel, ox, oy)
    local n = setmetatable({ px = px, col = col or INK, rel = rel, ox = ox, oy = oy }, Num)
    n.fig = Book.Bold(Str(parent, "garb", px, n.col))
    n.dash = Str(parent, "gari", px - 2, FADED)
    Set(n.dash, "\226\128\147")
    return n
end
-- v: a number (0 or nil: the dash) or text; align "r" (default), "l", "m"
function Num:Set(v, x, y, align, col)
    align = align or "r"
    local zero = v == nil or v == 0
    Show(self.fig, not zero)
    self.dash:SetShown(zero)
    if zero then
        Put(self.dash, x, y, align, self.rel, self.ox, self.oy)
        self.w = Wpx(self.dash)
    else
        Book.Color(self.fig, col or self.col)
        Set(self.fig, tostring(v))
        Put(self.fig, align == "r" and x - 1 or x, y, align, self.rel, self.ox, self.oy)
        self.w = Wpx(self.fig) + 1
    end
    return self.w
end
function Num:Hide() Show(self.fig, false) self.dash:Hide() end

-- A reckoning row: Friz label, a dotted leader, the value in EB Garamond
-- Bold, ink (3.8.5-test7, the approved Tally: dots, not a hairline); or a
-- value not yet counted ("none yet", "none") in faded italic at the
-- label's size, the dots fainter. ruled: test6's hairline leader and a
-- rubric value instead (My Lands' account keeps them in the approved mock).
local Row = {}
Row.__index = Row
LG.DOT = { a = 0.75, quiet = 0.45, gap = 8 }
function LG.Row(parent, lpx, vpx, rel, ox, oy, ruled)
    local r = setmetatable({ rel = rel, ox = ox, oy = oy, lpx = lpx, ruled = ruled }, Row)
    r.label = Str(parent, "friz", lpx, INK)
    r.value = Book.Bold(Str(parent, "garb", vpx, ruled and RUBRIC or INK))
    r.quiet = Str(parent, "gari", lpx, Book.FADED2)
    if ruled then r.rule = Book.Solid(parent, "ARTWORK", INK, 0.38) else r.dots = Str(parent, "friz", lpx, FADED) end
    return r
end

-- Dots in the label's face filling [a, b] (render px), right-aligned at b:
-- measured as set, so a wider face in game takes dots off, never runs over.
function LG.Dots(fs, px, a, b, y, rel, ox, oy)
    local room = b - a
    Set(fs, "..........")
    local one = Wpx(fs) / 10
    if one <= 0 then one = Book.Measure("friz", px, "..........") / 10 end
    local n = one > 0 and math.floor(room / one) or 0
    if n < 3 then fs:Hide() return end
    Set(fs, string.rep(".", n))
    while Wpx(fs) + one <= room do
        n = n + 1
        Set(fs, string.rep(".", n))
    end
    while n > 3 and Wpx(fs) > room do
        n = n - 1
        Set(fs, string.rep(".", n))
    end
    Put(fs, b, y, "r", rel, ox, oy)
    fs:Show()
end

function Row:Set(label, value, x0, x1, y, quiet, col)
    local o = { self.rel, self.ox, self.oy }
    Set(self.label, label)
    Put(self.label, x0, y, "l", o[1], o[2], o[3])
    self.label:Show()
    local vw
    Show(self.value, not quiet)
    self.quiet:SetShown(quiet and true or false)
    if quiet then
        Set(self.quiet, value)
        Put(self.quiet, x1, y, "r", o[1], o[2], o[3])
        vw = Wpx(self.quiet)
    else
        Book.Color(self.value, col or (self.ruled and RUBRIC or INK))
        Set(self.value, value)
        Put(self.value, x1 - 1, y, "r", o[1], o[2], o[3])
        vw = Wpx(self.value) + 1
    end
    if self.ruled then
        -- a quiet italic value keeps more air from its rule ("this character
        -- only" sat on it in game)
        local lx = math.floor(x0 + Wpx(self.label) + 10)
        local rx = math.floor(x1 - vw - (quiet and 16 or 10))
        self.rule:SetAlpha(quiet and 0.25 / 0.38 or 1)
        Book.Box(self.rule, lx, y - 1, math.max(lx + 0.01, rx), y, o[1], o[2], o[3])
        self.rule:SetShown(rx > lx)
    else
        self.dots:SetAlpha(quiet and LG.DOT.quiet or LG.DOT.a)
        LG.Dots(self.dots, self.lpx, x0 + Wpx(self.label) + LG.DOT.gap, x1 - vw - LG.DOT.gap, y, o[1], o[2], o[3])
    end
    self.y = y
end
function Row:Hide()
    self.label:Hide() Show(self.value, false) self.quiet:Hide()
    if self.rule then self.rule:Hide() else self.dots:Hide() end
end

-- An inked bar, 9 px tall, ending 1 px above y (directions.py bar()): the
-- top row lighter.
local Bar = {}
Bar.__index = Bar
function LG.Bar(parent, col, a, rel, ox, oy)
    local b = setmetatable({ rel = rel, ox = ox, oy = oy }, Bar)
    b.top = Book.Solid(parent, "ARTWORK", col or RUBRIC, (a or 0.78) * 0.75)
    b.body = Book.Solid(parent, "ARTWORK", col or RUBRIC, a or 0.78)
    return b
end
function Bar:Set(x0, x1, y)
    x0, x1 = math.floor(x0), math.floor(x1)
    local on = x1 > x0
    self.top:SetShown(on)
    self.body:SetShown(on)
    if on then
        Book.Box(self.top, x0, y - 9, x1, y - 8, self.rel, self.ox, self.oy)
        Book.Box(self.body, x0, y - 8, x1, y, self.rel, self.ox, self.oy)
    end
    self.x0, self.x1 = x0, x1
end
function Bar:Hide() self.top:Hide() self.body:Hide() end

-- A class tile: the canon's red tile with the client's class icon; the
-- unknown class shows the question-mark icon.
local QMARK = "Interface\\Icons\\INV_Misc_QuestionMark"
function LG.Tile(parent, rel, ox, oy) return Book.Tile(parent, rel, ox, oy) end
function LG.SetTile(t, class, x, y, size)
    local known = class and class ~= "unknown" and class ~= "UNKNOWN"
    t:Set("red", known and class or nil, x, y, size)
    if not known then
        t.q:Hide()
        t.icon:SetTexture(QMARK)
        t.icon:SetTexCoord(0, 1, 0, 1)
        t.icon:SetAlpha(1)
        Book.Box(t.icon, x + 2, y + 2, x + size - 2, y + size - 2, t.rel, t.ox, t.oy)
        t.icon:Show()
    end
end

-- A name in N2 class colour with a black shadow, then its level in Friz 3
-- pt smaller in the level colour. An unknown class: faded, no shadow.
local Nm = {}
Nm.__index = Nm
-- The room between a name and its level, render px (3.9.0: 5 touched a
-- long name in game, where Friz draws wider than it measures)
LG.LEVEL_GAP = 9
function LG.NameStr(parent, px, rel, ox, oy)
    local n = setmetatable({ px = px, rel = rel, ox = ox, oy = oy }, Nm)
    n.name = Str(parent, "friz", px, INK)
    n.level = Str(parent, "gari", px - 2, Book.LEVEL2)   -- 3.8.5-test7: the level in Garamond italic
    return n
end
-- maxw: the room for name and level together; a longer name is cut with an
-- ellipsis, its level kept (3.8.5-test5: "Xylanthian Warcaster 49" ran over
-- its guild)
-- lvx (3.9.0): the right edge of a level column. The level is right-aligned
-- there instead of trailing the name, so levels line up down a table, and
-- the name is cut to end LEVEL_GAP before the widest level ("60").
function Nm:Set(text, class, lv, x, y, maxw, lvx)
    text = text or ""
    if lvx then maxw = lvx - Book.Measure("gari", self.px - 2, "60") - LG.LEVEL_GAP - x end
    if maxw then
        local lvw = (not lvx and type(lv) == "number" and (lv == -1 or lv > 0)) and
            (LG.LEVEL_GAP + Book.Measure("gari", self.px - 2, lv == -1 and "??" or tostring(lv))) or 0
        while #text > 2 and Book.Measure("friz", self.px, text) + lvw > maxw do text = LG.Shorten(text) end
    end
    self.text = text
    Set(self.name, text)
    -- 3.8.5-test7: the class's ink, no shadow (Book.ClassInk); no class: faded
    Book.Color(self.name, class and Book.ClassInk(class) or FADED)
    self.name:SetShadowOffset(0, 0)
    Put(self.name, x, y, "l", self.rel, self.ox, self.oy)
    self.name:Show()
    local w = Wpx(self.name)
    local lv_ = type(lv) == "number" and (lv == -1 and "??" or lv > 0 and tostring(lv)) or nil
    self.level:SetShown(lv_ ~= nil)
    if lv_ then
        Set(self.level, lv_)
        if lvx then
            Put(self.level, lvx, y, "r", self.rel, self.ox, self.oy)
            w = lvx - x
        else
            Put(self.level, x + w + LG.LEVEL_GAP, y, "l", self.rel, self.ox, self.oy)
            w = w + LG.LEVEL_GAP + Wpx(self.level)
        end
    end
    self.w = w
    return w
end
function Nm:Hide() self.name:Hide() self.level:Hide() end

-- Centred italic lines wrapped to a width: Set returns the baseline after
-- the last line. text: a string, or a table of paragraphs, each starting a
-- new line and each wrapped (3.8.5-test7: a table was set as given, and in
-- game "The wilds take all three characters most often..." ran from the
-- spine to the fray). width: default, the page's column.
local Lines = {}
Lines.__index = Lines
LG.LINE_W = 380
function LG.Lines(parent, px, col, rel, ox, oy)
    return setmetatable({ parent = parent, px = px, col = col or FADED, strs = {}, rel = rel, ox = ox, oy = oy }, Lines)
end
function Lines:Set(text, cx, y, width, lh, align)
    width = width or LG.LINE_W
    local lines = {}
    for _, para in ipairs(type(text) == "table" and text or { text or "" }) do
        local line = ""
        for word in para:gmatch("%S+") do
            local cand = line == "" and word or (line .. " " .. word)
            if line ~= "" and Book.Measure("gari", self.px, cand) > width then
                lines[#lines + 1] = line
                line = word
            else
                line = cand
            end
        end
        if line ~= "" then lines[#lines + 1] = line end
    end
    -- names and class words in class ink (style guide 1c), carried across a wrap
    local inked = {}
    for i, s in ipairs(lines) do inked[i] = Book.InkWords(s, self.who) end
    Book.CarryInk(inked)
    for i, s in ipairs(lines) do
        local fs = self.strs[i]
        if not fs then fs = Str(self.parent, "gari", self.px, self.col) self.strs[i] = fs end
        Set(fs, inked[i])
        Put(fs, cx, y, align or "m", self.rel, self.ox, self.oy)
        fs:Show()
        Book.HoverInked(fs, self.who)
        y = y + (lh or 21)
    end
    for i = #lines + 1, #self.strs do self.strs[i]:Hide() end
    self.n = #lines
    return y
end
function Lines:Hide() for _, fs in ipairs(self.strs) do fs:Hide() end end

-- A straight piece from (ax, ay) to (bx, by), w px thick: a turned texture.
function LG.Line(t, ax, ay, bx, by, w, rel, ox, oy)
    local len = math.sqrt((bx - ax) ^ 2 + (by - ay) ^ 2)
    t:SetSize(math.max(0.01, len / 1.2), w / 1.2)
    t:ClearAllPoints()
    t:SetPoint("CENTER", rel or t:GetParent(), "TOPLEFT", Book.X((ax + bx) / 2, ox), Book.Y((ay + by) / 2, oy))
    t:SetRotation(-math.atan2(by - ay, bx - ax))
    t:Show()
    -- a chart's line is content to the etching (style guide 6l)
    if Book.EtchInk then
        local h = w / 2
        Book.EtchInk(t, ox == nil and oy == nil and { math.min(ax, bx) - h, math.min(ay, by) - h, math.max(ax, bx) + h, math.max(ay, by) + h } or nil)
    end
end

-- A circle of n short turned pieces.
local Ring = {}
Ring.__index = Ring
function LG.Ring(parent, n, layer, sub)
    local r = setmetatable({ tex = {}, n = n }, Ring)
    for i = 1, n do r.tex[i] = parent:CreateTexture(nil, layer or "ARTWORK", nil, sub) end
    return r
end
function Ring:Set(cx, cy, rad, col, a, w, rel, ox, oy)
    local cr, cg, cb = Book.RGB(col)
    for i = 1, self.n do
        local a1, a2 = (i - 1) / self.n * 2 * math.pi, i / self.n * 2 * math.pi
        local t = self.tex[i]
        t:SetColorTexture(cr, cg, cb, a)
        -- each piece a touch long so the joins don't open
        local ext = 0.12 / self.n * 2 * math.pi
        LG.Line(t, cx + rad * math.sin(a1 - ext), cy - rad * math.cos(a1 - ext),
            cx + rad * math.sin(a2 + ext), cy - rad * math.cos(a2 + ext), w or 1, rel, ox, oy)
    end
end
function Ring:SetShown(on) for _, t in ipairs(self.tex) do t:SetShown(on) end end

-- A filled disc: the game's round mask (ns.C.TEX_STEP, the map's step dot)
-- tinted. No Art/book piece is round, so medals and seals are built from
-- these and rings of turned pieces (3.8.5-test7, Claude's call).
function LG.Disc(parent, col, a, layer, sub)
    local t = parent:CreateTexture(nil, layer or "ARTWORK", nil, sub)
    t:SetTexture(ns.C.TEX_STEP)
    local r, g, b = Book.RGB(col)
    t:SetVertexColor(r, g, b, a or 1)
    return t
end
function LG.SetDisc(t, cx, cy, rad, rel, ox, oy)
    Book.Box(t, cx - rad, cy - rad, cx + rad, cy + rad, rel, ox, oy)
    t:Show()
end

-- A medal (the Tally's tiers): earned, a rubric disc in a gilt rim with
-- its count in paper colour; not yet, two faint rings and nothing in them.
LG.MEDAL = { r = 14, rim = { 64, 22, 8 }, gilt = { 176, 128, 52 }, fill = { 118, 26, 12 }, fig = { 246, 226, 186 },
             px = 17, empty = { 77, 56, 31 } }
local Medal = {}
Medal.__index = Medal
function LG.Medal(parent)
    local M = LG.MEDAL
    local m = setmetatable({ parent = parent }, Medal)
    m.rim = LG.Disc(parent, M.rim, 1, "ARTWORK", 1)
    m.gilt = LG.Disc(parent, M.gilt, 1, "ARTWORK", 2)
    m.fill = LG.Disc(parent, M.fill, 1, "ARTWORK", 3)
    m.fig = Book.Bold(Str(parent, "garb", M.px, M.fig, "OVERLAY"))
    m.outer, m.inner = LG.Ring(parent, 40), LG.Ring(parent, 32)
    return m
end
function Medal:Set(n, cx, cy)
    local M = LG.MEDAL
    local won = (n or 0) > 0
    for _, t in ipairs({ self.rim, self.gilt, self.fill }) do t:SetShown(won) end
    LG.Show(self.fig, won)
    self.outer:SetShown(not won)
    self.inner:SetShown(not won)
    if won then
        LG.SetDisc(self.rim, cx, cy, M.r)
        LG.SetDisc(self.gilt, cx, cy, M.r - 1.5)
        LG.SetDisc(self.fill, cx, cy, M.r - 4)
        Set(self.fig, tostring(n))
        Put(self.fig, cx, cy + 6, "m")
    else
        self.outer:Set(cx, cy, M.r - 1, M.empty, 0.42, 1.5)
        self.inner:Set(cx, cy, M.r - 5, M.empty, 0.3, 1.2)
    end
end
function Medal:Hide()
    for _, t in ipairs({ self.rim, self.gilt, self.fill }) do t:Hide() end
    LG.Show(self.fig, false)
    self.outer:SetShown(false)
    self.inner:SetShown(false)
end

-- A seal (the calendar's): a disc with a darker rim and its figure in paper
-- colour. col: the seal's ink; rim: its edge.
LG.SEAL = { kill = { 150, 36, 18 }, killRim = { 92, 18, 8 }, death = { 52, 38, 24 }, deathRim = { 24, 16, 8 },
            fig = { 248, 230, 196 } }
local Seal = {}
Seal.__index = Seal
function LG.Seal(parent, px, sub, rel, ox, oy)
    local s = setmetatable({ rel = rel, ox = ox, oy = oy, px = px }, Seal)
    s.rim = LG.Disc(parent, LG.SEAL.killRim, 1, "ARTWORK", sub or 3)
    s.fill = LG.Disc(parent, LG.SEAL.kill, 1, "ARTWORK", (sub or 3) + 1)
    s.fig = Book.Bold(Str(parent, "garb", px, LG.SEAL.fig, "OVERLAY"))
    return s
end
-- chosen: the book's chosen mark on a seal, a 2 px gilt rim (art director, 3.9.0: the calendar's
-- chosen day, replacing the ring that ran onto its neighbours)
function Seal:Set(n, cx, cy, rad, col, rim, chosen)
    local r, g, b = Book.RGB(chosen and Book.LEAF.face or rim)
    self.rim:SetVertexColor(r, g, b, 1)
    r, g, b = Book.RGB(col)
    self.fill:SetVertexColor(r, g, b, 1)
    self.chosen = chosen and true or nil
    LG.SetDisc(self.rim, cx, cy, rad, self.rel, self.ox, self.oy)
    LG.SetDisc(self.fill, cx, cy, rad - (chosen and 2 or 1.5), self.rel, self.ox, self.oy)
    Set(self.fig, tostring(n))
    Put(self.fig, cx, cy + math.floor(self.px * 0.36 + 0.5), "m", self.rel, self.ox, self.oy)
    LG.Show(self.fig, true)
end
function Seal:Hide() self.rim:Hide() self.fill:Hide() LG.Show(self.fig, false) end

-- A printed sheet fitted to its rows (3.8.5-test7: the Wilds' causes, the
-- Guild's roster): Book.Sheet's size is fixed when it's made, so one sheet
-- is made per height, each on its own frame, and only the one in use shows.
-- fs:For(rect, win, cord) returns the sheet for that rect. look: Book.Sheet's
-- (3.10: "bare" for a window on a plate).
local Fit = {}
Fit.__index = Fit
function LG.FitSheet(parent, look) return setmetatable({ parent = parent, sheets = {}, look = look }, Fit) end
function Fit:For(rect, win, cord)
    local key = table.concat(rect, ",")
    local e = self.sheets[key]
    if not e then
        local hold = CreateFrame("Frame", nil, self.parent)
        hold:SetAllPoints(self.parent)
        e = { hold = hold, sheet = Book.Sheet(hold, rect, win, cord, self.look) }
        self.sheets[key] = e
    end
    for k, o in pairs(self.sheets) do o.hold:SetShown(k == key) end
    self.cur = e.sheet
    return e.sheet, e.hold
end

-- A frame that shows a tooltip and answers a click.
-- Turn to spread n with the turning leaf (Book.Motion): dir 1 forward, -1 back.
function LG.TurnLeaf(dir, n, moment)
    local book = ns.Chron and ns.Chron.book
    if Book.Motion and book then Book.Motion.Turn(book, dir, function() return LG.Turn(n, moment) end) else LG.Turn(n, moment) end
end

function LG.Hot(parent, tip, click)
    local b = CreateFrame("Button", nil, parent)
    b.tip, b.click = tip, click
    b:SetScript("OnEnter", function(self)
        if self.tip and GameTooltip then
            Book.Tip.Open(self, "ANCHOR_RIGHT")
            if self.tip(self) ~= false then Book.Tip.Show() else GameTooltip:Hide() end
        end
    end)
    b:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    b:SetScript("OnClick", function(self) if self.click then self.click(self) end end)
    return b
end

---------------------------------------------------------------------------
-- Targets laid afresh each time a page is drawn: h:Start(), then h:Row(...)
-- for each, then h:Done(). tip() builds the tooltip (false: none); click().
---------------------------------------------------------------------------
local Hots = {}
Hots.__index = Hots
function LG.Hots(parent) return setmetatable({ p = parent, n = 0 }, Hots) end
function Hots:Start() self.n = 0 end
function Hots:Row(x0, y0, x1, y1, tip, click)
    self.n = self.n + 1
    local h = self[self.n]
    if not h then
        h = LG.Hot(self.p)
        Book.Hover.Row(h, { click = function() return h.click ~= nil end })
        self[self.n] = h
    end
    h.tip, h.click = tip, click
    Book.Box(h, x0, y0, x1, y1)
    h:Show()
    return h
end
function Hots:Done() for i = self.n + 1, #self do self[i]:Hide() end end

-- A two-way choice as one segmented control (T1; Joe, 2026-11-28: the C3
-- pair of buttons "do NOT look like toggles, but buttons", then "T1"): two
-- halves of the game's red button (UIPanelButtonTemplate) joined in one
-- frame. The chosen half is pressed in, drawn by us (a dark well with a
-- lip at its top and left, a gold label a pixel down and right): the
-- template's art ignores SetButtonState("PUSHED") on this client, so in
-- 3.8.5-test5 both halves stayed red. It takes no mouse: nothing to press.
-- The other half is the
-- raised button, brighter on hover, and choosing it is the click. A half that
-- doesn't apply ("dead", the Guild spread's All characters) is the template's
-- disabled art with a grey label: no hover, no click.
LG.SEG = { label = { on = { 255, 209, 0 }, off = { 230, 214, 186 }, hover = { 255, 209, 0 }, dead = { 92, 86, 78 } },
           edge = { 30, 8, 4 }, well = { 36, 11, 6 }, rim = { 110, 82, 36 }, lip = { 16, 3, 1 } }
local Seg = {}
Seg.__index = Seg
-- onPick(i): the half i was chosen
function LG.Segment(parent, onPick)
    local s = setmetatable({ parent = parent, halves = {} }, Seg)
    -- over both halves: the joined frame's edge, the line between, the labels
    s.over = CreateFrame("Frame", nil, parent)
    s.over:SetAllPoints(parent)
    for i = 1, 2 do
        local h = { i = i }
        h.frame = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
        -- the pressed-in well, shown instead of the button when this half is chosen
        h.well = CreateFrame("Frame", nil, parent)
        h.well:SetAllPoints(parent)
        h.well:SetFrameLevel(h.frame:GetFrameLevel() + 1)
        h.wellTex = { Book.Solid(h.well, "BACKGROUND", LG.SEG.edge, 1), Book.Solid(h.well, "BORDER", LG.SEG.rim, 1),
            Book.Solid(h.well, "ARTWORK", LG.SEG.well, 1), Book.Solid(h.well, "OVERLAY", LG.SEG.lip, 1),
            Book.Solid(h.well, "OVERLAY", LG.SEG.lip, 1) }
        h.label = Str(s.over, "friz", G.toggle.px, LG.SEG.label.off)
        Book.Shadow(h.label)
        h.frame:SetScript("OnClick", function() if h.how == "off" and onPick then onPick(i) end end)
        h.frame:SetScript("OnEnter", function(self)
            if h.how ~= "off" then return end
            self:LockHighlight()
            Book.Color(h.label, LG.SEG.label.hover)
            if h.tip then h.tip(self) end
        end)
        h.frame:SetScript("OnLeave", function(self)
            self:UnlockHighlight()
            if h.how == "off" then Book.Color(h.label, LG.SEG.label.off) end
            if GameTooltip then GameTooltip:Hide() end
        end)
        s.halves[i] = h
    end
    s.over:SetFrameLevel(s.halves[2].well:GetFrameLevel() + 2)
    s.edges = {}
    for k = 1, 5 do s.edges[k] = Book.Solid(s.over, "OVERLAY", LG.SEG.edge, 1) end
    return s
end
-- labels; (x, y) the control's top-left, w x h render px; chosen: 1 or 2;
-- dead: the half that doesn't apply, or nil
function Seg:Set(labels, x, y, w, h, chosen, dead)
    local half = w / 2
    for i, hf in ipairs(self.halves) do
        local how = i == dead and "dead" or (i == chosen and "on" or "off")
        hf.how = how
        local a = x + (i - 1) * half
        Book.Box(hf.frame, a, y, a + half, y + h)
        if how == "dead" then hf.frame:Disable() else hf.frame:Enable() end
        hf.frame:EnableMouse(how == "off")
        hf.frame:UnlockHighlight()
        hf.frame:SetShown(how ~= "on")
        hf.well:SetShown(how == "on")
        if how == "on" then
            local t, b0 = hf.wellTex, a + half
            Book.Box(t[1], a, y, b0, y + h)
            Book.Box(t[2], a + 1, y + 1, b0 - 1, y + h - 1)
            Book.Box(t[3], a + 2, y + 2, b0 - 2, y + h - 2)
            Book.Box(t[4], a + 2, y + 2, b0 - 2, y + 4)             -- the lip: top
            Book.Box(t[5], a + 2, y + 2, a + 4, y + h - 2)          -- and left
        end
        Set(hf.label, labels[i])
        Book.Color(hf.label, LG.SEG.label[how])
        local dy = how == "on" and 1 or 0     -- pressed in: the label sits a pixel lower and right
        Put(hf.label, a + half / 2 + dy, y + h / 2 + 5 + dy, "m", self.parent)
    end
    local e = self.edges
    Book.Box(e[1], x - 1, y - 1, x + w + 1, y)
    Book.Box(e[2], x - 1, y + h, x + w + 1, y + h + 1)
    Book.Box(e[3], x - 1, y, x, y + h)
    Book.Box(e[4], x + w, y, x + w + 1, y + h)
    Book.Box(e[5], math.floor(x + half), y + 2, math.floor(x + half) + 1, y + h - 2)
    self.chosen, self.dead = chosen, dead
end

-- The game's page-turn arrow (the Campaigns footer's), its visible square's
-- top-left at (vx, vy): the texture has a margin round it.
function LG.Arrow(parent, left, onClick)
    local b = Book.Old.TurnButton(parent, "", left, 18)
    b:SetScript("OnClick", onClick)
    return b
end
function LG.PlaceArrow(b, left, vx, vy)
    local dx = left and 3.0 or 4.4
    Book.Box(b, vx - dx, vy - 4.4, vx - dx + 33.6, vy - 4.4 + 33.6)
end

---------------------------------------------------------------------------
-- Tooltips
---------------------------------------------------------------------------

local function Tip(line, r, g, b, wrap) GameTooltip:AddLine(line, r or 1, g or 1, b or 1, wrap) end
LG.Tip = Tip

-- A foe of the Ledger's (e: { n, c, lv, ra, gu, last }): the person's tooltip.
function LG.FoeTip(f, e)
    Book.Tip.Person({ key = f, name = LG.Name(f) or e.n or "Unknown", class = e.c, level = e.lv, race = e.ra, guild = e.gu, foe = true,
        last = e.last, hint = f and ns.Grudge.Get(f) and "Click to open the grudge" or nil })
end

-- An hour's span as a clock reads it, quick to scan (Joe 02:48Z Dec 18:
-- "3 AM - 4 AM", not "3 to 4 in the morning").
function LG.HourSpan(h)
    local function Clock(x)
        x = x % 24
        local n = x % 12
        return (n == 0 and 12 or n) .. (x < 12 and " AM" or " PM")
    end
    return Clock(h) .. " \226\128\147 " .. Clock(h + 1)
end

-- One hour's bar: the hour in words, then its count. total and busiest
-- (the hour with the most) add its share and say when it's the busiest;
-- share: what the share is of (default "Share of your kills").
function LG.HourTip(h, n, what, total, busiest, share)
    local T = Book.Tip
    T.Title(LG.HourSpan(h))
    if busiest == h and (n or 0) > 0 then T.Note("The busiest hour") end
    T.Rule()
    T.Fig(Cap(what or "slain"), n or 0, T.HEAD)
    if (total or 0) > 0 and (n or 0) > 0 then T.Bar(share or "Share of your kills", n / total, math.floor(100 * n / total + 0.5) .. "%") end
end

---------------------------------------------------------------------------
-- Other tabs: a campaign, a grudge
---------------------------------------------------------------------------

-- Open the campaign that started at `start` on the Campaigns tab.
function LG.OpenCampaign(start)
    if view.preview or not start then return end
    local camp = Chron.pages.campaigns
    view.section = "campaigns"
    if camp and camp.Open then camp.Open(false) end
    if camp and camp.Reset then camp.Reset(Chron.book) end
    for i, c in ipairs(view.list or {}) do if c.start == start then view.page = i end end
    Book.Sound("card")
    Chron.Render()
end

-- Open the Allies page: the Ledger's last spread, Allies (3.9.0:
-- /warpath allies, Settings > Sharing, a request's chat line).
function LG.OpenAllies()
    state.page, state.circle, state.account = LG.GUILD, "allies", false
    Chron.who = 4
    if not (Chron.book and Chron.book:IsShown() and view.section == "ledger") then
        ns.Chronicle.Open(false, "ledger")
        state.page, state.circle = LG.GUILD, "allies"
    end
    LG.Invalidate()
    Chron.Render()
end

-- Open a grudge on the Grudges tab (the page's own hook when it has one).
function LG.OpenGrudge(f)
    if view.preview or not f then return end
    local key = ns.Grudge.Key(f)
    if not key then return end
    Book.Sound("card")
    if Chron.OpenGrudge then return Chron.OpenGrudge(key) end
    view.section = "grudges"
    Chron.Render()
    for i, item in ipairs(view.grudges or {}) do if item.full == key then view.pick = i end end
    Chron.Render()
end

---------------------------------------------------------------------------
-- The frame: two page frames, the footer, the spreads
---------------------------------------------------------------------------

local P   -- the tab's frames, once built

local Render

-- moment: the sound, when it isn't a page turn ("card" from the contents);
-- page 0, the contents, is always "back"
local function Turn(to, moment)
    if to < 0 or to > #LG.NAMES or to == state.page then return false end
    state.page = to
    Book.Sound(to == 0 and "back" or moment or "turn")
    Chron.Render()
    return true
end
LG.Turn = Turn

-- Can spread n answer view ("me", "account", "guild", "allies", "all")?
local function Can(n, view)
    -- the contents answer your character or all of them; a circle's choice
    -- is kept for the chapter you open
    if n == 0 then return view == "me" or view == "account" end
    -- My Lands' Travels is this character's roads and deeds only (3.9.0)
    if LG.Travelling(n) then return view == "me" end
    if view == "me" or view == "account" then return n ~= LG.GUILD end
    -- the Allies page is the allies list: always there, sharing or not (3.9.0)
    if n == LG.GUILD and view == "allies" then return true end
    if not ns.cfg or ns.cfg.share == false then
        if not (ns.Log and ns.Log.On and ns.Log.On()) or view == "guild" then return n == LG.GUILD and view == "guild" end
    end
    if view ~= "guild" and not LG.CIRCLES_ON then return false end
    if n == LG.GUILD then return view == "guild" or LG.CircleData(view) ~= nil end
    return LG.CircleData(view) ~= nil
end
LG.Can = Can

-- Why a circle has nothing to show, and how to turn it on (the grey tabs).
function LG.WhyShut(view)
    local cfg = ns.cfg or {}
    if view == "guild" and not (IsInGuild and IsInGuild()) then return "You aren't in a guild." end
    if view == "guild" and cfg.share == false then return "Turn on \"Share with my guild\" in Settings, Sharing, to see it." end
    if view == "allies" and cfg.allyShare == false then return "Turn on \"Share with allies\" in Settings, Sharing, to see it." end
    if view == "all" and cfg.share == false and cfg.allyShare == false then return "Turn on sharing with your guild or your allies in Settings to see it." end
    return "Nothing is shared with you here yet."
end

-- Why this spread's tab for view is grey; nil when it isn't.
function LG.WhyDead(view)
    local n = state.page
    if Can(n, view) then return nil end
    local yours = view == "me" or view == "account"
    if LG.Travelling(n) then return "Travels are this character's own: nobody's trail is shared." end
    if n == 0 then return "The contents lists your own ledger. Open a chapter to see theirs." end
    if yours then return "This chapter is about the others. Yours are in the chapters before it." end
    return LG.WhyShut(view)
end

-- The view a spread shows: the choice, where the spread can answer it;
-- else the spread's own (The Guild: Guild; the rest: yours). The choice
-- is kept for the next spread.
local function View(n)
    local v = state.circle or (state.account and "account" or "me")
    if Can(n, v) then return v end
    if n == LG.GUILD then return "guild" end
    if LG.Travelling(n) then return "me" end
    return state.account and "account" or "me"
end
LG.View = View

local function SetAccount(on)
    local v = on and "account" or "me"
    if not Can(state.page, v) or View(state.page) == v then return end
    state.account, state.circle = on, nil
    Book.Sound("view")
    Chron.Render()
end

local function SetCircle(i)
    local v = LG.CIRCLES[i]
    if not v or not Can(state.page, v) or View(state.page) == v then return end
    state.circle = v
    Book.Sound("view")
    Chron.Render()
end
LG.SetCircle = SetCircle

-- The footer row (Book.Footer): the neighbouring spreads at the outer
-- corners, the view tabs under the book, "page N of M" on the right page.
local function BuildFooter(L)
    local ft = Book.Footer(L)
    P.foot = ft
    P.prev = ft:Arrow("prev", function() Turn(state.page - 1) end)
    P.next = ft:Arrow("next", function() Turn(state.page + 1) end)
    P.count = ft:Count("")
    -- "Contents" after the count (3.9.0): back to page 0 from any chapter
    -- back to the contents (page 0): the red button (Foot:Home)
    P.toc = ft:Home(LG.TOC_WORD, function() LG.TurnLeaf(-1, 0) end, function(self)
        Book.Tip.Control(self, "ANCHOR_TOP", "Contents", "Back to the Ledger's contents.")
    end)
    -- 3.9.0 (Joe's pick "A", 2026-12-16): one row of view tabs under the
    -- book, yours (your character, All characters) then the circles (Guild,
    -- Allies, All), one choice across them all; it replaced the two
    -- switches stacked in the control slot
    local CTIPS = { "The guild's war log: every guildmate's kills, deaths and deaths to the wilds.",
        "Your allies' war, and your own characters'.", "You, your guild and your allies together, each fight once." }
    local tips = { function(self) Book.Tip.Control(self, "ANCHOR_TOP", Me(), "This character's own ledger.", LG.WhyDead("me")) end,
        function(self) Book.Tip.Control(self, "ANCHOR_TOP", LG.MINE_LABEL, "Every character's ledger added together.", LG.WhyDead("account")) end }
    for i = 1, 3 do
        tips[2 + i] = function(self)
            Book.Tip.Control(self, "ANCHOR_TOP", LG.CIRCLE_LABELS[i], CTIPS[i], LG.WhyDead(LG.CIRCLES[i]))
        end
    end
    P.views = ft:Switch(function(i)
        Chron.who = i
        if i == 1 then SetAccount(false) elseif i == 2 then SetAccount(true) else SetCircle(i - 2) end
    end, tips, 5)
    P.me, P.all = P.views.halves[1], P.views.halves[2]
    P.only = Str(L, "gari", G.only.px, FADED)
    P.failed = Str(L, "gari", 18, FADED)
    Set(P.failed, "The Ledger couldn't be read.")
    Put(P.failed, G.CX, 380, "m")
end

-- A chapter with nothing in it yet (3.10, the scribe's welcome, Joe's pick B):
-- its own two titles, the welcome on the left page (Book.Welcome), and on
-- the right one line of what that page will hold. Only the chapters that
-- count your fights with players: The Tally also counts the wilds, miles and
-- flights, and My Lands, My Travels, the Wilds and the Guild show their own.
LG.WELCOME = {
    [LG.PAGE.hours] = { "The Hours", "The Calendar", emblem = "horn",
        line = "No fight yet, so no hour to call %s's own.",
        steps = { "Fight enemy players at any hour.", "The wheel marks the hours you fight most.",
            "The calendar marks each day's kills and deaths." },
        slot = "Your first fight will be marked here.", ghost = "busiest at 9 pm  \194\183  6 fights in that hour",
        right = "A mark here for every day you fight." },
    [LG.PAGE.classes] = { "Classes Slain", "Classes That Slew", emblem = "shield",
        line = "No one has fallen to %s yet, of any class.",
        steps = { "Defeat enemy players of any class.", "Each class you defeat is counted, the most first.",
            "The facing page counts the classes that defeat you." },
        slot = "Your first kill will be written here.", ghost = "4 slain  \194\183  2 this week",
        right = "Every class that defeats you is counted here." },
    [LG.PAGE.foes] = { "Foes of Note", "Who They Were", emblem = "skull",
        line = "No enemy has fallen to %s yet. The blade is still clean.",
        steps = { "Defeat an enemy player anywhere in the world.",
            "The one you beat most becomes your prey. The one who beats you most, your bane.",
            "Their levels, races and guilds are tallied on the facing page." },
        slot = "Your first foe will be written here.", ghost = "level 60  \194\183  slain twice  \194\183  last in Arathi Highlands",
        right = "The levels, races and guilds of the players you meet, tallied here." },
}

-- Is chapter n empty for this view? Only your own fights (Me, My characters).
function LG.Fresh(n, s, circle)
    if circle or not LG.WELCOME[n] or not s then return false end
    local t = s.tally or {}
    return (t.kills or 0) + (t.deaths or 0) == 0
end

local function BuildWelcome()
    local W = { L = CreateFrame("Frame", nil, P.L), R = CreateFrame("Frame", nil, P.R) }
    W.L:SetAllPoints(P.L) W.R:SetAllPoints(P.R)
    W.headL = Book.Caps(W.L, "morph", G.head.px, RUBRIC, { ratio = 0.78, track = 0.6, shadow = SHADOW })
    W.headR = Book.Caps(W.R, "morph", G.head.px, RUBRIC, { ratio = 0.78, track = 0.6, shadow = SHADOW })
    Book.Ornament(W.L, G.CX, G.head.y + G.head.orn, G.head.half)
    Book.Ornament(W.R, G.RCX, G.head.y + G.head.orn, G.head.half)
    W.welcome = Book.Welcome(W.L)
    W.right = Book.Welcome(W.R)
    P.welcome = W
    return W
end

local function LayWelcome(n)
    local W = P.welcome or BuildWelcome()
    local c = LG.WELCOME[n]
    local who = ns.myName or "you"
    W.headL:Set(c[1], G.CX, G.head.y, "m")
    W.headR:Set(c[2], G.RCX, G.head.y, "m")
    W.welcome:Set({ cx = G.CX, top = Book.TOP.body + 18, emblem = c.emblem, line = c.line:format(who),
        steps = c.steps, slot = c.slot, ghost = c.ghost })
    W.right:Set({ cx = G.RCX, top = Book.TOP.body + 40, bottom = Book.TOP.body + 140, line = c.right })
    W.L:Show() W.R:Show()
end

local function Build(book)
    local L = CreateFrame("Frame", nil, book)
    L:SetAllPoints(book)
    local R = CreateFrame("Frame", nil, book)
    R:SetAllPoints(book)
    P = { L = L, R = R, built = {} }
    book.ledger = P
    BuildFooter(L)
end

-- A spread's frames, built the first time it's shown.
local function Spread(n)
    local F = P.built[n]
    if not F then
        local sp = LG.spreads[n]
        if not sp then return end
        F = { L = CreateFrame("Frame", nil, P.L), R = CreateFrame("Frame", nil, P.R), n = n }
        F.L:SetAllPoints(P.L)
        F.R:SetAllPoints(P.R)
        sp.Build(F)
        P.built[n] = F
    end
    return F
end
LG.Spread = function(n) return P and Spread(n) end

-- "page N of 8"; the way back to the contents is the red button (P.toc)
-- on every chapter, page 1 too: the left arrow alone wasn't enough (Joe,
-- the Dungeons' "< The Dungeons"). The contents' own page shows neither.
LG.TOC_WORD = "Contents"
function LG.LayCount(n)
    if not P then return end
    P.toc:SetShown(n > 0)
    P.foot:Count(n == 0 and "" or ("page " .. n .. " of " .. #LG.NAMES))
end

local function LayFooter(n)
    local names = LG.NAMES
    if n > 1 then P.prev:Set(names[n - 1]) elseif n == 1 then P.prev:Set(LG.TOC_WORD) else P.prev:Hide() end
    if n < #names then P.next:Set(names[n + 1]) else P.next:Hide() end
    LG.LayCount(n)
    local view = View(n)
    local labels, dead = { Me(), LG.MINE_LABEL }, {}
    local chosen = view == "me" and 1 or view == "account" and 2 or nil
    if not Can(n, "me") then dead[1] = true end
    if not Can(n, "account") then dead[2] = true end
    for i, v in ipairs(LG.CIRCLES) do
        labels[2 + i] = LG.CIRCLE_LABELS[i]
        if v == view then chosen = 2 + i end
        if not Can(n, v) then dead[2 + i] = true end
    end
    P.views:Set(labels, chosen, dead, { [2] = true })
    P.foot:Lay()
end

function Render()
    if not P then return end
    local book = Chron.book
    book.left.number:SetText("")
    book.right.number:SetText("")
    local n = state.page
    local view = View(n)
    local circle = (view == "guild" or view == "allies" or view == "all") and view or nil
    local account = view == "account"
    local s
    -- The Guild in Guild is the guild page as before (the roster, pins
    -- that reached you, former guilds); every other circle view is the log's
    if circle and not (n == LG.GUILD and circle == "guild") then s = LG.CircleData(circle)
    else s = LG.Data(account) end
    -- the Allies page is the list even with no log to count from (3.9.0)
    if not s and circle == "allies" and n == LG.GUILD then
        s = { circle = true, answers = {}, guild = { mates = {}, lands = {}, hours = {}, circle = "allies" } }
    end
    for k, F in pairs(P.built) do
        F.L:SetShown(k == n and s ~= nil)
        F.R:SetShown(k == n and s ~= nil)
    end
    P.failed:SetShown(s == nil)
    local ctx = s and (s.circle and LG.CircleContext(s, circle) or LG.Context(s, account))
    local F = s and Spread(n)
    local fresh = LG.Fresh(n, s, circle)
    if F and fresh then
        F.L:Hide() F.R:Hide()
        LayWelcome(n)
    elseif F then
        if P.welcome then P.welcome.L:Hide() P.welcome.R:Hide() end
        F.L:Show()
        F.R:Show()
        LG.spreads[n].Render(F, ctx)
    elseif P.welcome then
        P.welcome.L:Hide() P.welcome.R:Hide()
    end
    local only = ctx and ctx.only
    P.only:SetShown(only ~= nil)
    if only then
        local at = LG.spreads[n] and LG.spreads[n].only or G.only.at
        Set(P.only, "Only " .. only .. " has opened the chronicle since 3.8.5.")
        Put(P.only, at[1], at[2], "m")
    end
    LayFooter(n)
end
LG.Render = Render

-- The guild roster's notes, ranks and levels: ask the client for them when
-- the book opens, and draw again when they arrive while the Guild spread shows.
local ev = CreateFrame("Frame")
ev:SetScript("OnEvent", function()
    if state.page == LG.GUILD and Chron.book and Chron.book:IsShown() and view.section == "ledger" then
        cache.me = nil
        Chron.Render()
    end
end)
if ev.RegisterEvent then pcall(ev.RegisterEvent, ev, "GUILD_ROSTER_UPDATE") end

local function AskRoster()
    if not (IsInGuild and IsInGuild()) then return end
    if C_GuildInfo and C_GuildInfo.GuildRoster then pcall(C_GuildInfo.GuildRoster)
    elseif GuildRoster then pcall(GuildRoster) end
end

Chron.pages.ledger = {
    Build = Build,
    Render = Render,
    -- the Ledger's bookmark pressed while the Ledger is open: the contents (3.9.0)
    Home = function() Turn(0) end,
    -- the top bookmark from another chapter: the contents
    First = function() state.page = 0 end,
    Open = function()
        LG.Invalidate() AskRoster()
        if LG.WILDS.P7 then LG.WILDS.P7.open, LG.WILDS.P7.foff = nil, nil end -- the book opens on your own guild
    end,
    Refresh = function() LG.Invalidate() end,
    -- the shared footer choice (Chron.who); a circle keeps yours behind it
    Who = function(i)
        if i == 1 then state.account, state.circle = false, nil
        elseif i == 2 then state.account, state.circle = true, nil
        else state.circle = LG.CIRCLES[i - 2] end
    end,
}

function LG.Frames() return P end
