-- Warpath: the chronicle's Battlegrounds tab (3.9.0)
-- Built to the round 6 mock-ups (docs/design/battlegrounds-ux.md;
-- tools/design/battlegrounds/wireframes6.py draws them): spread 1 is the
-- Record and the Fields, a card for every battleground the game lists; then
-- one spread per battleground (2A), and a last spread for the guild. 3.9.0
-- builds the Record and Arathi Basin's spread (ChronBattleAB.lua). The other
-- battlegrounds' cards and the guild's are printed faint, "coming in a later
-- update", and open nothing; their matches are recorded all the same
-- (Battle.lua), so their pages have history when they ship.
--
-- This file: the tab's frames, the footer (page arrows, "page N of M", the
-- character switch), navigation, Share, the pieces both spreads draw
-- (medallions, the "won with" box, the standing bar, the crest) and spread
-- 1. Positions are the mocks', in render px on the 1092x748 design canvas.
local ADDON, ns = ...
local UISound, Print = ns.UISound, ns.Print
local Book, Chron, LG = ns.Book, ns.Chron, ns.ChronLedger
local Battle, Stats, Laurels = ns.Battle, ns.BattleStats, ns.Laurels
local Put, Set, Str, Wpx = Book.Put, Book.Set, Book.Str, Book.Wpx
local INK, FADED, RUBRIC = Book.INK, Book.FADED, Book.RUBRIC
local CX, RCX = LG.G.CX, LG.G.RCX

local myName
ns.OnBind(function() myName = ns.myName end)

local BG = { spreads = {} }
ns.ChronBattle = BG

-- The mocks' colours beyond the canon's.
BG.DIM = { 150, 128, 96 }          -- a battleground still to come
BG.BAR = { 120, 96, 66 }           -- a rate below your own
BG.REP = { 70, 110, 60 }           -- the standing bar's fill
BG.BAND, BG.BANDA = { 150, 34, 16 }, 0.08   -- a banded row (a laurel's, every other won-with row): the Ledger's band, fainter
BG.PICK, BG.PICKA = { 150, 34, 16 }, 0.18   -- the chosen row: the Ledger's band (LG.BAND)
-- good and bad (Joe, test11: "won should be a good thing, lost a bad
-- thing"): verdigris and rubric, the book's own inks (style guide 6e)
-- Joe, test11: a true green, darker, not turquoise
BG.GOOD, BG.BAD = { 34, 80, 26 }, Book.RUBRIC
-- each field's own ink for its card (Joe, test11: "Arathi Basin in my mind
-- is a purple battleground"; the Defilers fly Forsaken purple): the name
-- and the won/lost line take it
BG.THEME = { AB = { 92, 46, 112 }, WSG = { 40, 78, 50 }, AV = { 46, 82, 128 }, DI = { 24, 96, 100 } }
function BG.RateCol(r) return r and (r >= 0.5 and BG.GOOD or BG.BAD) or nil end
BG.TRACK, BG.TRACKA = { 77, 56, 31 }, 0.16  -- a bar's empty track: faded ink, not cream
BG.LINE, BG.LINEA = { 77, 56, 31 }, 0.28    -- a sheet's row rules: faded ink

-- The spreads in order: the Record, then each battleground whose page is
-- built (Battle.FIELDS' `live`). The guild's spread comes later.
function BG.Pages()
    local list = { { key = "record", name = "The Record" } }
    for _, f in ipairs(Battle.FIELDS) do
        if f.live then
            list[#list + 1] = { key = f.key, name = f.name }
            -- a battleground's chapter: its summary, then the deeper tally
            -- and every laurel (Joe, test11: "an overall summary, and then
            -- ... those deeper metrics still overall")
            for _, sub in ipairs(BG.SUBPAGES[f.key] or {}) do
                if BG.spreads[sub.key] then list[#list + 1] = { key = sub.key, name = sub.name, of = f.key } end
            end
        end
    end
    return list
end

-- Memory only, as the Ledger's: the spread you left, the chosen match, the switch.
-- circle: "guild", "allies", "all" or nil (3.9.0: the footer's Guild,
-- Allies and All, one choice across the row with Me and All characters).
local state = { page = 1, pick = {}, all = false, circle = nil }
BG.SUBPAGES = { AB = { { key = "ABT", name = "Arathi tally" }, { key = "ABL", name = "Arathi laurels" } } }
BG.state = state

---------------------------------------------------------------------------
-- Words
---------------------------------------------------------------------------

function BG.Me()
    local me = ns.DisplayName and ns.DisplayName(myName or "") or myName or "You"
    return (me and me:match("^%S+")) or "You"
end

function BG.Mins(s)
    if not s or s <= 0 then return nil end
    return math.max(1, math.floor(s / 60 + 0.5)) .. "m"
end
-- A long span: 608 minutes -> 10h 8m (under an hour, as Mins).
function BG.Hours(s)
    if not s or s <= 0 then return nil end
    if s < 3600 then return BG.Mins(s) end
    local m = math.floor(s / 60 + 0.5)
    return ("%dh %dm"):format(math.floor(m / 60), m % 60)
end
function BG.Minutes(s)
    local m = math.max(1, math.floor((s or 0) / 60 + 0.5))
    return m .. (m == 1 and " minute" or " minutes")
end

function BG.Pct(r) return r and (math.floor(r * 100 + 0.5) .. "%") or "" end

function BG.Res(m)
    return m.res == "won" and "Won" or m.res == "lost" and "Lost" or m.res == "left" and "Left" or "Fought"
end

function BG.Day(t) return LG.Day(t, "abbr") end

-- A circle's words, as the Ledger's (Claude's call): "the guild" and its
-- verbs singular, "your allies" and "the guild and allies" plural.
BG.CIRCLES = { "guild", "allies", "all" }
BG.WHO = {
    guild = { who = "the guild", Who = "The guild", poss = "the guild's", Poss = "The guild's", title = "The Guild's Record",
        best = "The guild's best matches", side = "its side", matches = "the guild's matches" },
    allies = { who = "your allies", Who = "Your allies", poss = "your allies'", Poss = "Your allies'", title = "Your Allies' Record",
        best = "Your allies' best matches", side = "their side", matches = "your allies' matches" },
    all = { who = "the guild and allies", Who = "The guild and allies", poss = "the guild's and allies'", Poss = "Together",
        title = "The Record Together", best = "The best matches together", side = "their side", matches = "everyone's matches" },
}
function BG.Circle() return state.circle end
function BG.Words() return state.circle and BG.WHO[state.circle] or nil end
-- A player as the pages name them: Name-Realm (a name kept without its
-- realm loses the dangling hyphen); First: the name alone.
function BG.Who(name) return (tostring(name or ""):gsub("%-$", "")) end
function BG.First(name) return (tostring(name or ""):match("^[^%s%-]+")) or tostring(name or "") end
-- In running words: "you" for the character you're on, else the first name.
function BG.Them(name)
    local me = Battle.MyKey and Battle.MyKey()
    if me and BG.Who(name) == BG.Who(me) then return "you" end
    return BG.First(name)
end

local function Plural(n, one, many) return n .. " " .. (n == 1 and one or many) end
BG.Plural = Plural

local function Short(key) return (Battle.BY[key] and Battle.BY[key].name or key):match("^%S+") end
BG.Short = Short

---------------------------------------------------------------------------
-- Pieces
---------------------------------------------------------------------------

-- The faction crest (the war table's: the game's PvP badge), s px square,
-- centred on (cx, cy).
function BG.Crest(parent)
    local t = parent:CreateTexture(nil, "ARTWORK", nil, 2)
    t:SetTexCoord(0, 0.62, 0, 0.62)
    return t
end
function BG.SetCrest(t, side, cx, cy, s, rel, ox, oy)
    t:SetTexture(side == "Alliance" and "Interface\\TargetingFrame\\UI-PVP-Alliance" or "Interface\\TargetingFrame\\UI-PVP-Horde")
    Book.Box(t, cx - s / 2, cy - s / 2, cx + s / 2, cy + s / 2, rel, ox, oy)
    t:Show()
end

-- A laurel's medallion (round 6): the bare medallion per tier (Art/book/
-- medal.tga; every earned laurel is gilt (beta b9): common a plain gilt coin
-- in a dark keyline; uncommon gilt with a rubric wax seal; rare gilt in a
-- laurel wreath; not yet earned a faint ring, its progress filling that
-- ring from the top, drawn
-- from Art/book/medal-arc.tga in the medal's own box so it stays centred)
-- and over it the laurel's own emblem (Art/book/laurels.tga, one per laurel,
-- white, tinted here by tier). tools/art/laurels.py draws both.
BG.TIER_R = { common = 10, uncommon = 12, rare = 15 }
local MED_COL = { common = 0, uncommon = 1, rare = 2, reach = 3 }
local MED_FACE, MED_WREATH = 42, 60   -- px in the 128 px cell: the face's radius, the wreath's reach
-- laurels.tga's cells, 8 across, in this order; "AB", "*" and "any" stand in
-- for a laurel with no emblem of its own
local EMB = { "banner", "raiser", "tireless", "unmoved", "sword", "handful", "runaway", "odds",
    "every", "nick", "raisers", "holder", "round", "AB", "*", "any",
    "unfallen", "blade", "mender", "hand", "ten", "dear", "feud", "bitter",
    "firstwin", "veteran", "unbroken" }
local EMB_AT = {}
for i, k in ipairs(EMB) do EMB_AT[k] = i - 1 end
BG.LAUREL_ART = EMB_AT
local EMB_TINT = {   -- the emblem's ink on each medallion
    common = { 46, 28, 10, 0.95 }, uncommon = { 240, 196, 168, 1 }, rare = { 92, 58, 14, 0.95 },
    reach = { 77, 56, 31, 0.9 },   -- "not yet", never missing (art director, round 3)
}
-- Art/book/medal-arc.tga: 128 px cells, 8 across, in a medal cell's box. Set
-- 0 (rows 0-1) for row-size medals, set 1 (rows 2-3) thinner for a big one;
-- in each, cell k (1..15) is k/16 of the ring, cell 0 the chosen laurel's ring.
BG.ARC_STEPS = 16
function BG.ArcCell(t, k, big, cx, cy, r, rel, ox, oy)
    local i = (big and BG.ARC_STEPS or 0) + k
    local x, y = i % 8, math.floor(i / 8)
    t:SetTexCoord(x / 8, (x + 1) / 8, y / 4, (y + 1) / 4)
    local half = 64 * r / MED_FACE
    Book.Box(t, cx - half, cy - half, cx + half, cy + half, rel, ox, oy)
    t:Show()
end
local Medal = {}
Medal.__index = Medal
function BG.Medal(parent, rel, ox, oy)
    local m = setmetatable({ parent = parent, rel = rel, ox = ox, oy = oy }, Medal)
    m.tex = parent:CreateTexture(nil, "ARTWORK", nil, 3)
    m.tex:SetTexture(Book.ART .. "medal")
    m.em = parent:CreateTexture(nil, "ARTWORK", nil, 4)
    m.em:SetTexture(Book.ART .. "laurels")
    m.arc = parent:CreateTexture(nil, "ARTWORK", nil, 4)
    m.arc:SetTexture(Book.ART .. "medal-arc")
    m.count = Book.Bold(Str(parent, "garb", 13, RUBRIC, "OVERLAY"))
    return m
end
-- bgk: the battleground ("*" for every field); tier; (cx, cy); r: its face's
-- radius (default the tier's); opt.key: the laurel (its own emblem; without
-- one, the battleground's); opt.count: a count beside it past 1;
-- opt.clear: keep the count right of this radius (a picked laurel's ring);
-- opt.reach: not yet earned, with opt.progress (0 to 1). Returns the radius
-- it took, wreath included.
function Medal:Set(bgk, tier, cx, cy, r, opt)
    opt = opt or {}
    r = r or BG.TIER_R[tier] or 10
    local o = { self.rel, self.ox, self.oy }
    local reach = opt.reach and true or false
    local col = reach and MED_COL.reach or MED_COL[tier] or 0
    local half = 64 * r / MED_FACE
    self.tex:SetTexCoord(col / 4, (col + 1) / 4, 0, 1)
    Book.Box(self.tex, cx - half, cy - half, cx + half, cy + half, o[1], o[2], o[3])
    self.tex:Show()
    local at = EMB_AT[opt.key] or EMB_AT[bgk] or EMB_AT.any
    local ex, ey = at % 8, math.floor(at / 8)
    self.em:SetTexCoord(ex / 8, (ex + 1) / 8, ey / 4, (ey + 1) / 4)
    local tint = EMB_TINT[reach and "reach" or tier] or EMB_TINT.common
    self.em:SetVertexColor(tint[1] / 255, tint[2] / 255, tint[3] / 255, tint[4])
    Book.Box(self.em, cx - half, cy - half, cx + half, cy + half, o[1], o[2], o[3])
    self.em:Show()
    -- progress fills the faint ring itself (beta b9: an arc outside it read
    -- off-centre and reached the name): sixteenths, at least one, never whole
    local p = reach and (opt.progress or 0) or 0
    self.arc:SetShown(p > 0)
    if p > 0 then
        local k = math.max(1, math.min(BG.ARC_STEPS - 1, math.floor(BG.ARC_STEPS * p + 0.5)))
        BG.ArcCell(self.arc, k, r > 24, cx, cy, r, o[1], o[2], o[3])
        local cr, cg, cb = Book.RGB(INK)   -- ink on the faded ring, so the part done reads
        self.arc:SetVertexColor(cr, cg, cb, 0.85)
    end
    local wreath = not reach and col == MED_COL.rare
    local took = wreath and math.floor(r * MED_WREATH / MED_FACE + 0.5) or r
    local n = opt.count or 0
    LG.Show(self.count, n > 1 and not reach)
    if n > 1 and not reach then
        Set(self.count, "\195\151" .. n)
        Put(self.count, cx + math.max(took + 2, opt.clear and opt.clear + 4 or 0), cy + r - 1, "l", o[1], o[2], o[3])
    end
    return took
end
-- A laurel's tooltip (3.10, Joe's B): its emblem and name in its tier's
-- quality colour, what it is, its rule, a gilt hairline, then the figures.
-- e: { l = laurel, step, reach, v, goal, e = { n, last } }
function BG.LaurelTip(e)
    local T, l = Book.Tip, e.l
    local tier = Laurels.Tier(l, e.step)
    local at = EMB_AT[l.key] or EMB_AT[l.bg] or EMB_AT.any
    -- a hidden laurel keeps its secret until it's earned
    if l.hidden and not e.e then
        T.Title("A hidden laurel")
        T.What("Its deed is told once you've done it.")
        return
    end
    T.Emblem(T.Cell("laurels", at, 1024, 512, T.INK, 16))
    T.Title(l.name .. (e.step and l.steps and (" " .. Book.Roman(e.step):upper()) or ""), T.TIER[tier] or T.WHAT)
    local where = l.bg == "*" and "any battleground" or (ns.Battle.BY[l.bg] and ns.Battle.BY[l.bg].name) or l.bg
    T.What(("%s laurel, %s"):format(((tier or "common"):gsub("^%l", string.upper)), where))
    local goal = l.steps and l.steps[e.step or 1]
    T.Rule()
    GameTooltip:AddLine(l.rule .. (goal and (": " .. goal) or "") .. ".", 1, 1, 1, true)
    T.Rule()
    if e.reach then T.Bar("Not earned yet", e.v / e.goal, ("%d of %d"):format(e.v, e.goal), T.HEAD)
    elseif not e.e then T.State("Not earned yet", T.GREY)
    else
        T.Fig("Earned", T.Times(e.e.n), T.HEAD)
        T.Fig("Latest", BG.Day(e.e.last))
    end
end
function Medal:Hide()
    self.tex:Hide() self.em:Hide() self.arc:Hide()
    LG.Show(self.count, false)
end

-- The raised card lives in BookChrome.lua (Book.Raised) since every page
-- uses it; these names stay for this tab's code.
-- 3.9.0 (Joe, 2026-12-16: "I like how the cardstyle ended up looking.
-- Let's apply it to BGs now"): this tab uses the Chronicle's own look.
BG.RAISED = Book.RAISED
function BG.Raised(parent, kind) return Book.Raised(parent, kind, BG.RAISED) end

-- A Book.Sheet raised instead of printed: its printed frame hidden, the
-- raised card under its rows. Rows banded and ruled as the match list's.
-- s.over: a frame above the card for what's printed on it outside the
-- scrolling rows (a box's head line, a list's column heads).
function BG.RaisedSheet(parent, rect, win, cord)
    local s = Book.Sheet(parent, rect, win, cord, BG.RAISED)
    s.over = CreateFrame("Frame", nil, parent)
    s.over:SetAllPoints(parent)
    s.over:SetFrameLevel(s.frame:GetFrameLevel() + 1)
    return s
end

-- The standing bar (the mocks' R1): a framed track, the standing in green.
local SBar = {}
SBar.__index = SBar
function BG.StandBar(parent)
    local b = setmetatable({}, SBar)
    b.edge = Book.Solid(parent, "ARTWORK", FADED, 0.55)
    b.track = Book.Solid(parent, "ARTWORK", BG.TRACK, BG.TRACKA, 1)
    b.fill = Book.Solid(parent, "ARTWORK", BG.REP, 1, 2)
    return b
end
function SBar:Set(x0, x1, y, share, h, dim)
    h = h or 6
    Book.Box(self.edge, x0, y, x1, y + h)
    Book.Box(self.track, x0 + 1, y + 1, x1 - 1, y + h - 1)
    self.edge:Show() self.track:Show()
    local w = math.floor((x1 - x0 - 2) * math.max(0, math.min(1, share or 0)))
    self.fill:SetShown(w > 0)
    self.fill:SetAlpha(dim and 0.4 or 1)
    if w > 0 then Book.Box(self.fill, x0 + 1, y + 1, x0 + 1 + w, y + h - 1) end
end
function SBar:Hide() self.edge:Hide() self.track:Hide() self.fill:Hide() end

-- The whole climb (3.11, Joe 21:39Z Dec 18): four steps, Friendly,
-- Honored, Revered, Exalted, each filling over its own standing, named
-- underneath; then a tile per standing still to come (TO HONORED / TO
-- REVERED / TO EXALTED) with the matches it takes at your recent rate.
local Climb = {}
Climb.__index = Climb
function BG.Climb(parent) return setmetatable({ p = parent, t = {}, f = {} }, Climb) end
function Climb:T(k, col, a, sub)
    local t = self.t[k]
    if not t then t = Book.Solid(self.p, "ARTWORK", col, a, sub) self.t[k] = t end
    t:SetColorTexture(col[1] / 255, col[2] / 255, col[3] / 255, a or 1)
    t:Show()
    return t
end
function Climb:S(k, face, px, col, text, x, y, al)
    local f = self.f[k]
    if not f then f = Str(self.p, face, px, col) self.f[k] = f end
    Book.Color(f, col)
    Set(f, text) Put(f, x, y, al or "l") f:Show()
    return f
end
function Climb:Hide()
    for _, t in pairs(self.t) do t:Hide() end
    for _, f in pairs(self.f) do f:Hide() end
end
local function Track(self, k, x0, x1, y, h, share)
    Book.Box(self:T(k .. "e", FADED, 0.55), x0, y, x1, y + h)
    Book.Box(self:T(k .. "t", BG.TRACK, BG.TRACKA, 1), x0 + 1, y + 1, x1 - 1, y + h - 1)
    local w = math.floor((x1 - x0 - 2) * math.max(0, math.min(1, share or 0)))
    if w > 0 then Book.Box(self:T(k .. "f", BG.REP, 1, 2), x0 + 1, y + 1, x0 + 1 + w, y + h - 1)
    elseif self.t[k .. "f"] then self.t[k .. "f"]:Hide() end
end
-- The standings still to come that the tiles and the card name: Honored,
-- Revered, Exalted (Friendly is the first step; Joe asked for these three).
function BG.ClimbLeft(c)
    local out = {}
    for _, s in ipairs(c.steps) do if not s.done and s.reaction >= 6 then out[#out + 1] = s end end
    return out
end
-- c = Stats.RepClimb; x0..x1 the block's width, y the steps' top.
-- `line` (the few-matches / no-reputation / Exalted sentence) stands where
-- the tiles go when there is nothing to count.
function Climb:Set(c, x0, x1, y, line)
    self:Hide()
    local h, gap = 6, 8
    local n = #c.steps
    local w = (x1 - x0 - gap * (n - 1)) / n
    for i, s in ipairs(c.steps) do
        local a = math.floor(x0 + (i - 1) * (w + gap))
        local b = math.floor(a + w)
        Track(self, "s" .. i, a, b, y, h, s.share)
        self:S("l" .. i, "friz", 12, s.done and INK or FADED, s.name, a, y + h + 16)
    end
    if line then self:S("e", "friz", 12, FADED, line, x0, y + h + 40)
    else self:Tiles(c, x0, x1, y + h + 18) end
end
function Climb:Tiles(c, x0, x1, y)
    local cw = math.floor((x1 - x0) / 3)
    for i, s in ipairs(BG.ClimbLeft(c)) do
        local x = x0 + (i - 1) * cw
        self:S("h" .. i, "friz", 11, FADED, ("TO %s"):format(s.name:upper()), x, y + 18)
        local v = self:S("v" .. i, "garb", 17, INK, s.n and LG.Comma(s.n) or "?", x, y + 38)
        self:S("u" .. i, "gari", 13, FADED, s.n == 1 and "match" or "matches", x + 6 + Wpx(v), y + 38)
    end
end

-- The "won with" box (round 6 (a)/(c)): a framed sheet; "WON WITH" and
-- your rate on its head line; the strongest contrasts (`show` of them, at
-- least one below your rate), then "N more inside, the strongest first",
-- then the rest, scrolling. Each row: the condition, "N of M", the rate
-- (rubric at or above yours, ink below) and a bar with a tick at your rate.
-- Under ten matches: the condition faded and "N so far, shows at 10".
local WonBox = {}
WonBox.__index = WonBox
function BG.WonBox(parent, rect, show, step)
    local w = setmetatable({ rect = rect, show = show, step = step or 22, rows = {} }, WonBox)
    local x0, y0, x1, y1 = rect[1], rect[2], rect[3], rect[4]
    w.win = { x0 + 6, y0 + 24, x1 - 16, y1 - 4 }
    w.sheet = BG.RaisedSheet(parent, rect, w.win, { x1 - 9, y0 + 8, y1 - 8 })
    w.sheet.step = w.step
    w.head = LG.Head(w.sheet.over, 10, FADED)
    w.rate = Str(w.sheet.over, "friz", 11, FADED)
    local ch = w.sheet.child
    w.o = { ch, w.win[1], w.win[2] }
    w.more = Str(ch, "gari", 13, FADED)
    w.empty = Str(ch, "gari", 14, FADED)
    return w
end
local function WonRow(w, i)
    local r = w.rows[i]
    if r then return r end
    local f = LG.Hot(w.o[1], function(self) return self.c and BG.CondTip(self.c, self.own) end)
    Book.Hover.Row(f, { click = false })
    r = { frame = f, label = Str(f, "friz", 13, INK), weak = Str(f, "gari", 12, FADED), of = Str(f, "friz", 12, FADED),
        rate = Book.Bold(Str(f, "garb", 15, RUBRIC)), so = Str(f, "gari", 13, Book.FADED2),
        edge = Book.Solid(f, "ARTWORK", FADED, 0.5), track = Book.Solid(f, "ARTWORK", BG.TRACK, BG.TRACKA, 1),
        fill = Book.Solid(f, "ARTWORK", RUBRIC, 1, 2), tick = Book.Solid(f, "ARTWORK", INK, 1, 3),
        band = Book.Solid(f, "BACKGROUND", BG.BAND, BG.BANDA), rule = Book.Solid(f, "BORDER", BG.LINE, BG.LINEA) }
    w.rows[i] = r
    return r
end
function WonBox:Set(own, rows)
    self.sheet:Repaint()
    local x0, y0, x1 = self.rect[1], self.rect[2], self.rect[3]
    self.head:Set(self.title or "WON WITH", x0 + 10, y0 + 17, "l")
    Set(self.rate, own.n > 0 and ("your rate %s, %d of %d"):format(BG.Pct(own.rate), own.won, own.n) or "no match decided yet")
    Put(self.rate, x1 - 16, y0 + 18, "r")
    local o, win = self.o, self.win
    local lx, rx = x0 + 10, x1 - 16
    local bw = 64
    local bx0 = rx - bw
    local sheet = self.sheet
    sheet:Clear()
    local base = own.rate or 0
    local y = y0 + 40
    local function Row(i, c)
        local r = WonRow(self, i)
        r.frame.c, r.frame.own = c, own
        local label = c.label
        local room = (c.short and rx - 130 or bx0 - 92) - lx - (c.weak and 34 or 0)
        while #label > 4 and Book.Measure("friz", 13, label) > room do label = LG.Shorten(label) end
        Set(r.label, label)
        -- a condition still short of ten matches: faded ink, never the pale
        -- "to come" tone (Joe, test11: "why is it so light and gray?")
        Book.Color(r.label, c.short and FADED or INK)
        Put(r.label, lx, y, "l", o[1], o[2], o[3])
        r.label:Show()
        local full = not c.short
        r.weak:SetShown(c.weak and full or false)
        if c.weak and full then
            Set(r.weak, "weak")
            Put(r.weak, lx + Wpx(r.label) + 6, y, "l", o[1], o[2], o[3])
        end
        r.so:SetShown(not full)
        r.of:SetShown(full)
        LG.Show(r.rate, full)
        for _, t in ipairs({ r.edge, r.track, r.tick }) do t:SetShown(full) end
        r.fill:SetShown(false)
        if full then
            Set(r.of, c.won .. " of " .. c.n)
            Put(r.of, bx0 - 44, y, "r", o[1], o[2], o[3])
            Set(r.rate, BG.Pct(c.rate))
            Book.Color(r.rate, c.rate >= base and RUBRIC or INK)
            Put(r.rate, bx0 - 8, y, "r", o[1], o[2], o[3])
            Book.Box(r.edge, bx0, y - 8, rx, y - 2, o[1], o[2], o[3])
            Book.Box(r.track, bx0 + 1, y - 7, rx - 1, y - 3, o[1], o[2], o[3])
            local fw = math.floor((bw - 2) * c.rate)
            if fw > 0 then
                local col = c.rate >= base and RUBRIC or BG.BAR
                r.fill:SetColorTexture(col[1] / 255, col[2] / 255, col[3] / 255, 1)
                Book.Box(r.fill, bx0 + 1, y - 7, bx0 + 1 + fw, y - 3, o[1], o[2], o[3])
                r.fill:Show()
            end
            local tx = math.floor(bx0 + bw * base)
            Book.Box(r.tick, tx, y - 11, tx + 2, y + 1, o[1], o[2], o[3])
        else
            Set(r.so, ("%d of %d matches"):format(c.n, Stats.MIN))
            Put(r.so, rx, y, "r", o[1], o[2], o[3])
        end
        -- banded and ruled as the match list's rows (Joe: the same pop)
        Book.Box(r.band, win[1] - 2, y - 16, win[3], y + 6, o[1], o[2], o[3])
        r.band:SetShown(i % 2 == 1 and full)
        Book.Box(r.rule, win[1] + 2, y + 6, win[3] - 2, y + 7, o[1], o[2], o[3])
        r.rule:Show()
        Book.Box(r.frame, win[1], y - 16, win[3], y + 6, o[1], o[2], o[3])
        sheet:Add(r.frame, y - 16 - win[2], y + 6 - win[2])
        r.frame:Show()
    end
    local k = 0
    for i = 1, math.min(self.show, #rows) do
        k = k + 1
        Row(k, rows[i])
        y = y + self.step
    end
    local rest = #rows - self.show
    self.more:SetShown(rest > 0)
    if rest > 0 then
        Set(self.more, rest .. " more inside, the strongest first")
        Put(self.more, lx, y - 4, "l", o[1], o[2], o[3])
        y = y + self.step - 4
        for i = self.show + 1, #rows do
            k = k + 1
            Row(k, rows[i])
            y = y + self.step
        end
    end
    for i = k + 1, #self.rows do self.rows[i].frame:Hide() end
    self.empty:SetShown(#rows == 0)
    if #rows == 0 then
        Set(self.empty, "Rates by company, hour and place come as matches are written in.")
        Put(self.empty, lx, y, "l", o[1], o[2], o[3])
        y = y + self.step
    end
    sheet:SetContent(y - self.step + 8 - win[2])
end

-- Totals of a list of matches: n, w, l, left, kb, hk, d, dmg, heal, secs,
-- assaulted, defended, grudged (matches with a grudge on the other side),
-- and each figure's best in one match (best.kb, ...), with that match (bestM).
function BG.Tally(list)
    local t = { n = 0, w = 0, l = 0, left = 0, kb = 0, hk = 0, d = 0, dmg = 0, heal = 0, secs = 0, a = 0, df = 0,
        grudged = 0, read = 0, best = {}, bestM = {}, grudges = {} }
    for _, m in ipairs(list) do
        t.n = t.n + 1
        if m.res == "won" then t.w = t.w + 1 elseif m.res == "lost" then t.l = t.l + 1 else t.left = t.left + 1 end
        t.secs = t.secs + (m.len or 0)
        if m.kb then t.read = t.read + 1 end
        local a, df = m.cols and m.cols[Battle.ASSAULTED], m.cols and m.cols[Battle.DEFENDED]
        -- the scoreboard's figures only from a match where it was read: a
        -- stray death count beside no blows made K/D 3 / 6 (beta b9, B6)
        local v = m.kb and { kb = m.kb, hk = m.hk, d = m.d, dmg = m.dmg, heal = m.heal, a = a, df = df } or { a = a, df = df }
        for k, x in pairs(v) do
            t[k] = t[k] + x
            if k ~= "d" and (not t.best[k] or x > t.best[k]) then t.best[k], t.bestM[k] = x, m end
        end
        if m.honor then t.honor = (t.honor or 0) + m.honor end
        -- grudges met: on the other side or your own (Joe, test11: a
        -- grudge can stand on either), counted once a match
        if m.grudges or m.grudgeMates then
            t.grudged = t.grudged + 1
            for _, name in ipairs(m.grudges or {}) do
                local g = t.grudges[name] or { n = 0, foe = 0, mate = 0, last = 0 }
                t.grudges[name] = g
                g.n, g.foe, g.last = g.n + 1, g.foe + 1, math.max(g.last, m.at or 0)
                if m.res == "won" then g.won = (g.won or 0) + 1 end
            end
            for _, name in ipairs(m.grudgeMates or {}) do
                local g = t.grudges[name] or { n = 0, foe = 0, mate = 0, last = 0 }
                t.grudges[name] = g
                g.n, g.mate, g.last = g.n + 1, g.mate + 1, math.max(g.last, m.at or 0)
                if m.res == "won" then g.won = (g.won or 0) + 1 end
            end
        end
    end
    return t
end

-- A big figure the scribe's way: 12,249 -> 12.2K; 116,597 -> 117K.
function BG.K(v)
    if not v then return "\226\128\147" end
    if v >= 1000000 then return ("%.1fM"):format(v / 1000000) end
    if v >= 100000 then return ("%dK"):format(math.floor(v / 1000 + 0.5)) end
    if v >= 1000 then return ("%.1fK"):format(v / 1000) end
    return tostring(math.floor(v + 0.5))
end

-- Label and figure pairs read across (Friz caps label, Garb figure).
function BG.Pair(parent)
    return { label = LG.Head(parent, 10, FADED), fig = Book.Bold(Str(parent, "garb", 17, INK)) }
end
function BG.SetPair(e, label, v, x, y, col)
    local lw = e.label:Set(label, x, y, "l")
    Set(e.fig, v or "\226\128\147")
    Book.Color(e.fig, v and (col or INK) or FADED)
    Put(e.fig, x + lw + 6, y + 2, "l")
    LG.Show(e.fig, true)
end
function BG.HidePair(e) e.label:Set("", 0, 0, "l") LG.Show(e.fig, false) end

-- A tile: its label in small caps above, its figure under it, both from the
-- tile's left edge, so a grid of them lines up in columns (Joe, test11: the
-- label-and-figure rows "doesn't read pleasantly").
function BG.Tile(parent)
    return { label = LG.Head(parent, 10, FADED), fig = Book.Bold(Str(parent, "garb", 18, INK)) }
end
function BG.SetTile(e, label, v, x, y, col)
    e.label:Set(label, x, y, "l")
    Set(e.fig, v or "\226\128\147")
    Book.Color(e.fig, v and (col or INK) or FADED)
    Put(e.fig, x, y + 22, "l")
    LG.Show(e.fig, true)
end
-- A grid of tiles: cells = { { label, value }, ... }, cols across from x0,
-- `w` apart, rows `step` apart from y0.
-- w: a column's width, or each column's left from x0 (BG.TILE_XS: Friz caps
-- labels draw about a tenth wider in game than measured here, beta b9)
-- x1: the right edge the grid keeps inside (its card's edge less 10 px).
-- The columns keep their places while they fit; a column whose widest label
-- or figure, as the client draws it, would reach the next moves right to
-- keep BG.TILE_GAP, and if that runs past x1 the columns close up from the
-- right, never nearer than the gap (Joe 03:58Z Dec 20: catch overflow
-- generally; the harness's Friz is only an estimate of the client's, and
-- KILLING BLOWS ran into HONOUR KILLS at its widest).
BG.TILE_GAP = 8
function BG.Tiles(tiles, cells, x0, y0, cols, w, step, x1)
    local function At(k) return x0 + (type(w) == "table" and w[k] or (k - 1) * w) end
    local xs, wide = {}, {}
    for k = 1, cols do xs[k] = At(k) end
    for i, e in ipairs(tiles) do
        local c = cells[i]
        if c then
            local k = (i - 1) % cols + 1
            BG.SetTile(e, c[1], c[2], xs[k], y0 + math.floor((i - 1) / cols) * step, c[3])
            wide[k] = math.max(wide[k] or 0, e.label.width or 0, Wpx(e.fig))
        else
            e.label:Set("", 0, 0, "l") LG.Show(e.fig, false)
        end
    end
    local at, moved = Book.Columns(xs, wide, BG.TILE_GAP, x1, 4)
    if not moved then return end
    for i, e in ipairs(tiles) do
        local c = cells[i]
        if c then
            local k = (i - 1) % cols + 1
            BG.SetTile(e, c[1], c[2], at[k], y0 + math.floor((i - 1) / cols) * step, c[3])
        end
    end
end

-- Killing blows for every death: "1.75" (no deaths: the blows alone, "5.0").
function BG.KD(kb, d)
    if not kb then return nil end
    return ("%.2f"):format(kb / math.max(1, d or 0))
end

-- A class's name ink (the kit's, fitted to the paper), else ink.
function BG.ClassCol(token) return (token and Book.CLASS_INK[tostring(token):upper()]) or INK end

-- A battleground's chapter: Summary | Tally | Laurels, a row of the game's
-- buttons under the heading (ns.Plaque, Settings' choices: the chosen one
-- ringed in gilt). The footer's arrows turn the same pages.
BG.SECTIONS = { AB = { { "AB", "Summary" }, { "ABT", "Tally" }, { "ABL", "Laurels" } } }
function BG.Sections(parent)
    local s = { parent = parent, b = {} }
    function s:Set(of, key, cx, y)
        local g = ns.Plaque.G
        local list = BG.SECTIONS[of]
        for i, e in ipairs(list) do
            local b = self.b[i]
            if not b then
                b = ns.Plaque.New(self.parent, g, e[1], e[2])
                b:SetScript("OnClick", function(btn)
                    if btn.chosen then btn:SetChecked(true) btn:Paint() return end
                    BG.Open(btn.value)
                end)
                self.b[i] = b
            end
            b.chosen = e[1] == key
            b:SetChecked(b.chosen)
            b:Show()
        end
        local w = g.min
        for _, b in ipairs(self.b) do w = math.max(w, math.ceil(Wpx(b.text2) + g.pad)) end
        local total = w * #list + g.gap * (#list - 1)
        local x0 = math.floor(cx - total / 2)
        ns.Plaque.Lay(self.b, g, x0, x0 + total, y)
    end
    return s
end

-- A rubric link: words that turn to another page ("All laurels >").
function BG.Link(parent)
    local e = { fs = Str(parent, "friz", 12, RUBRIC) }
    e.hot = LG.Hot(parent, nil, function(self) if self.to then BG.Open(self.to) end end)
    Book.Hover.Words(e.hot, nil, { name = function() return RUBRIC end })
    function e:Set(text, to, x, y, align)
        Set(self.fs, text .. "  >")
        Put(self.fs, x, y, align or "r")
        local x0 = (align or "r") == "r" and x - Wpx(self.fs) or x
        self.hot.to = to
        Book.Box(self.hot, x0 - 2, y - 12, x0 + Wpx(self.fs) + 2, y + 4)
        self.fs:Show() self.hot:Show()
    end
    function e:Hide() self.fs:Hide() self.hot:Hide() end
    return e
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
    if m.len and m.res ~= "left" then head = head .. " in " .. BG.Minutes(m.len) end
    if m.score and m.score[1] and m.res ~= "left" then head = head .. (", %d to %d"):format(m.score[1], m.score[2]) end
    bits[#bits + 1] = head .. "."
    if m.kb then bits[#bits + 1] = Plural(m.kb, "killing blow", "killing blows") .. ", " .. Plural(m.d or 0, "death", "deaths") .. "." end
    if m.cols and m.cols[Battle.ASSAULTED] then
        bits[#bits + 1] = Plural(m.cols[Battle.ASSAULTED], "base assaulted", "bases assaulted") .. ", " ..
            (m.cols[Battle.DEFENDED] or 0) .. " defended."
    end
    if m.laurels then
        local l = Laurels.BY[m.laurels[1]]
        if l then bits[#bits + 1] = "Laurel: " .. l.name .. "." end
    end
    return ns.Campaign.Clip(table.concat(bits, " "))
end

function BG.FieldLine(bg)
    local f, t = Battle.BY[bg], Stats.Total(bg)
    if not t or (t.n or 0) == 0 then return nil end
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
    ns.Campaign.WhisperItems(items, "Whisper this to whom?", function(name) ns.Campaign.Send({ line }, "whisper", name) end)
    if not ns.Menu(owner, title, items) then ns.Campaign.Send({ line }, "guild") end
end

-- The game's red push button, where Campaigns has it.
function BG.ShareButton(parent, onClick, tip)
    local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    local c = Book.HeadCorner("right")   -- inside the etched margin (style guide 6d)
    Book.Box(b, c[1], c[2], c[3], c[4])
    b:SetText("Share")
    b:SetScript("OnClick", onClick)
    b:SetScript("OnEnter", function(self)
        Book.Tip.Control(self, "ANCHOR_LEFT", tip(), "One line in guild, party, say or a whisper.")
    end)
    b:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    return b
end

-- A heading as the mocks have it: the kicker above (Friz capitals, faded),
-- the title in the book's heading face with its ornament, and the crest to
-- its left when given.
local Head = {}
Head.__index = Head
-- gilt: a chapter opener (the tab's first title), in gold leaf (6k)
-- drop: a gilt head under a kicker sets its title (and ornament) this much
-- lower, Book.GILT_KICK, to give the initial room under the kicker (3.10, B3);
-- the kicker stays on Book.TOP.kicker and the page's body drops with it.
function BG.Head(parent, cx, y, crest, gilt, drop)
    local h = setmetatable({ cx = cx, y = y, ty = y + (drop or 0), gilt = gilt }, Head)
    h.kick = Book.Caps(parent, "friz", 11, FADED, { track = 1.0 })
    h.title = gilt and Book.GiltTitle(parent, 25) or Book.TitleCaps(parent, 25)
    h.orn = Book.Ornament(parent, cx, h.ty + 13, 110)
    if crest then h.crest = BG.Crest(parent) end
    return h
end
function Head:Set(title, kick, side)
    if self.room then      -- a long title shrinks to its page (3.10.6), as a campaign's does
        self.title.px = 25
        local w = self.title:Set(title, self.cx, self.ty, "m") or 0
        if w > self.room then self.title.px = math.floor(25 * self.room / w) end
    end
    local w = self.gilt and self.title:Set(title, self.cx, self.ty, nil, nil)
        or self.title:Set(title, self.cx, self.ty, "m")
    for _, l in ipairs(self.kick.letters) do l:Hide() end
    -- the kicker as far above the title as Book.TOP has it (12 px under the etched line on a page top)
    if kick then self.kick:Set(kick:upper(), self.cx, self.y - (Book.TOP.title - Book.TOP.kicker), "m") end
    -- no title, no ornament: a swell under nothing reads as a stray mark (test13 C7)
    Book.OrnamentShown(self.orn, (title or "") ~= "")
    if self.crest then BG.SetCrest(self.crest, side, self.cx - w / 2 - 20, self.ty - 8, 22) end
end

---------------------------------------------------------------------------
-- Spread 1: The Record | The Fields (r6_first_spread.png)
---------------------------------------------------------------------------

local G1 = {
    fresh = 200,   -- a new character's two lines, where the Dungeons Record has its own (DG G.empty.left)
    head = Book.TOP.title, won = { 96, 154, 502, 288 }, wonShow = 4,
    -- every battleground at a glance (Joe, test11, replacing the "won with"
    -- box here: its conditions weren't what he wants first on the index)
    -- on cardstock like the Fields (Joe, test11: the Record beside the
    -- cards looked "not quite right"): one card a section, 96..496
    -- the label columns: KILLING BLOWS and HONOUR KILLS ran into their
    -- neighbours in game (beta b9, test13 B1), so the first two are wider
    glance = { top = 158 + Book.GILT_KICK, x0 = 112, w = 94, step = 44, xs = { 0, 106, 206, 298 } },
    -- the cards span Book.SAFE, 96..502, so the block centres on the
    -- etched frame's axis, 299 (look check A1, mockup keeper 23:45Z)
    x0 = 106, x1 = 486, nameX = 110, noteX = 210, step = 21, cx0 = 96, cx1 = 502,
    emblem = { 299, 465 },
    cards = { top = 158 + Book.GILT_KICK, bottom = 636, gap = 8, x0 = 598, x1 = 988 },
}
BG.G1 = G1

local P1

-- A raised card faded for a thing still to come: its shadow, edge and
-- low side faint, no gilt lip; the face stays whole, so it still covers
-- the page etching (style guide 6i).
function BG.Fade(card, on)
    local a = on and 0.4 or 1
    for _, t in ipairs(card.sh) do t:SetAlpha(a) end
    for _, t in ipairs(card.edge) do t:SetAlpha(a) end
    for _, t in ipairs({ card.lowB, card.lowR }) do t:SetAlpha(a) end
    for _, t in ipairs({ card.lipT, card.lipL }) do t:SetAlpha(on and 0 or 1) end
end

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

-- 3.10 (Joe 2026-12-17, the battlegrounds' hero plate, concept T): the
-- laurelled frame round a battleground's printed map on its Summary,
-- engraved like the dungeon laurel: a double rule with a hatched band, a
-- rubric laurel sprig out of each corner, a gilt arch along the top broken
-- by a gilt lozenge, a gilt rail at the foot
-- (tools/art/hero/gen_bg_frame.py). A 9-slice drawn 1:1, so it fits any
-- field's map: :Lay(x0, y0, x1, y1) frames the map's rect and returns the
-- frame's outer rect.
BG.MAPFRAME = { file = "Interface\\AddOns\\" .. ADDON .. "\\Art\\book\\bg-frame", w = 256, h = 256,
    cut = 64, mid = 16, crest = { 160, 0, 40, 64 }, margin = { 12, 22, 12, 18 } }
function BG.MapFrame(parent, layer, sub)
    local A = BG.MAPFRAME
    local f = { t = {} }
    for i = 1, 9 do
        local t = parent:CreateTexture(nil, layer or "ARTWORK", nil, sub or 5)
        t:SetTexture(A.file)
        f.t[i] = t
    end
    function f:Lay(x0, y0, x1, y1)
        local m, c, e = A.margin, A.cut, A.cut + A.mid
        local X0, Y0, X1, Y1 = x0 - m[1], y0 - m[2], x1 + m[3], y1 + m[4]
        -- the 9-slice: corners and edges from the atlas' top-left 144 x 144, the centre left open
        local xs, ys = { X0, X0 + c, X1 - c, X1 }, { Y0, Y0 + c, Y1 - c, Y1 }
        local us, vs = { 0, c, e, e + c }, { 0, c, e, e + c }
        local k = 0
        for j = 1, 3 do
            for i = 1, 3 do
                if not (i == 2 and j == 2) then
                    k = k + 1
                    local t = self.t[k]
                    t:SetTexCoord(us[i] / A.w, us[i + 1] / A.w, vs[j] / A.h, vs[j + 1] / A.h)
                    Book.Box(t, xs[i], ys[j], xs[i + 1], ys[j + 1])
                    t:Show()
                end
            end
        end
        -- the arch's lozenge at the top's middle
        local r, cx = A.crest, math.floor((X0 + X1) / 2)
        local t = self.t[9]
        t:SetTexCoord(r[1] / A.w, (r[1] + r[3]) / A.w, r[2] / A.h, (r[2] + r[4]) / A.h)
        Book.Box(t, cx - r[3] / 2, Y0, cx + r[3] / 2, Y0 + r[4])
        t:Show()
        self.rect = { X0, Y0, X1, Y1 }
        return X0, Y0, X1, Y1
    end
    function f:SetShown(on) for _, t in ipairs(self.t) do t:SetShown(on) end end
    return f
end

-- A section on cardstock: a raised card with its title set as the Fields'
-- card names (Friz 16, bold). :Set(title, x, y) opens it at y (its top);
-- :Close(y1) sets its foot.
function BG.Card(parent)
    local under = CreateFrame("Frame", nil, parent)
    under:SetAllPoints(parent)
    under:SetFrameLevel(math.max(0, parent:GetFrameLevel() - 1))
    -- its head the book's section head (rubric small caps and a rule), as
    -- every other section (art director, round 3)
    local c = { card = BG.Raised(under), title = LG.Sub(parent) }
    function c:Set(text, y0)
        self.y0 = y0
        self.title:Set(text or "", G1.cx0 + 14, y0 + 26, text and (G1.cx1 - 14) or nil)
    end
    function c:Close(y1) self.card:Set(G1.cx0, self.y0, G1.cx1, y1) end
    return c
end

local function Build1(F)
    local L, R = F.L, F.R
    P1 = { art = {}, cards = {}, acq = {}, notes = {} }
    BG.P1 = P1
    P1.emblem = Book.Emblem(L, "blades")
    P1.head = BG.Head(L, CX, G1.head, nil, true, Book.GILT_KICK)    -- the tab's opener: gold leaf (6k)
    -- the Record's cards in one frame, so a new character's page can set them
    -- aside for the scribe's welcome (3.10, Book.Welcome)
    local RL = CreateFrame("Frame", nil, L)
    RL:SetAllPoints(L)
    P1.rec = RL
    -- a new character's Record: two faded lines on the etched page, as the Dungeons Record (Joe 2026-12-18)
    P1.fresh = { Str(L, "gari", 15, FADED), Str(L, "gari", 15, FADED) }
    P1.glance, P1.bests = {}, {}
    for i = 1, 12 do P1.glance[i] = BG.Tile(RL) end
    -- queue times (3.11, Joe 2026-12-18: "track average queue time for BGs
    -- ... and just generally queue time stats", a section on The Record):
    -- a fourth row under a hairline, its detail on hover
    P1.queue = {}
    for i = 1, 3 do P1.queue[i] = BG.Tile(RL) end
    P1.qRule = Book.Solid(RL, "OVERLAY", FADED, 0.5)
    P1.qHot = LG.Hot(RL)
    -- the detail opens below the row: above it, it would run off the screen's top
    P1.qHot:SetScript("OnEnter", function(self)
        Book.Tip.Open(self, "ANCHOR_BOTTOM")
        BG.QueueTip()
        Book.Tip.Show()
    end)
    Book.Hover.Row(P1.qHot, { click = false })
    P1.bestCtx = {}
    for i = 1, 4 do
        P1.bests[i] = BG.Tile(RL)
        local hot = LG.Hot(RL, function(self) return BG.MatchTip(self.m, { full = true, hint = "Click to read the match" }) end,
            function(self) if self.m then BG.OpenMatch(self.m) end end)
        hot:Hide()
        P1.bestCtx[i] = { fs = Str(RL, "friz", 11, FADED), who = Book.Bold(Str(RL, "friz", 11, INK)), hot = hot }
        Book.Hover.Words(hot, P1.bestCtx[i].fs, { ink = function() return FADED end })
    end
    P1.lauRows = {}
    for i = 1, 2 do
        local hot = LG.Hot(RL, nil, function(self) if self.to then BG.Open(self.to) end end)
        Book.Hover.Row(hot)
        P1.lauRows[i] = { name = Str(RL, "friz", 13, INK), count = Str(RL, "friz", 13, RUBRIC), hot = hot, medal = BG.Medal(RL) }
    end
    P1.bestCard = BG.Card(RL)
    P1.acqSub, P1.noteSub, P1.lauSub = BG.Card(RL), BG.Card(RL), BG.Card(RL)
    P1.glanceCard = BG.Card(RL)
    for i = 1, BG.ACQ do
        P1.acq[i] = { name = Book.Bold(Str(RL, "friz", 13, INK)), what = Str(RL, "gari", 14, FADED), line = Str(RL, "gari", 13, FADED),
            side = Str(RL, "friz", 12, FADED) }
        local hot = LG.Hot(RL, nil, function(self) if self.m then BG.OpenMatch(self.m) end end)
        P1.notes[i] = { hot = hot, label = Book.Bold(Str(RL, "friz", 13, INK)), line = Str(RL, "gari", 14, INK) }
    end
    P1.acqNone = Str(RL, "gari", 14, FADED)
    -- Joe, test11: one tab per side, hung from the card's foot (style 6c)
    do
        local foot = BG.Frames().foot
        local fake = setmetatable({ frame = RL, parent = RL, buttons = {} }, getmetatable(foot))
        P1.acqTabs = fake:Switch(function(i)
            local want = i == 1 and "Alliance" or "Horde"
            if state.acqSide == want then return end
            state.acqSide = want
            ns.Chron.Render()
        end, nil, 2)
        P1.acqTabs.k = 0.7
        P1.acqTabs.frame.btabs = nil
    end
    P1.noteNone = Str(RL, "gari", 14, FADED)
    P1.medal = BG.Medal(RL)
    P1.laurel = Str(RL, "friz", 13, INK)
    P1.lauLink = BG.Link(RL)

    P1.fields = BG.Head(R, RCX, G1.head, nil, nil, Book.GILT_KICK)   -- level with the Record's dropped title (3.10, B3)
    P1.share = BG.ShareButton(R, function(self) BG.ShareMenu(self, "Share your record", BG.RecordLine()) end,
        function() return "Share your record" end)
    P1.artFrame = CreateFrame("Frame", nil, R)
    P1.artFrame:SetAllPoints(R)
end

-- A card (round 4, card4): a framed card with the battleground's map as a
-- thumbnail, its name, "N won · N lost", the latest laurel and the count,
-- the faction and standing with a thin bar, and ">" when it opens. A
-- battleground whose page is still to come: faint, "coming in a later
-- update", and no click.
local function Card(i)
    local c = P1.cards[i]
    if c then return c end
    local R = P1.artFrame
    local hot = LG.Hot(R, nil, function(self) if self.key then BG.Open(self.key) end end)
    hot:SetScript("OnEnter", function(self)
        -- a climb line the card had to shorten (Book.FitText): the whole climb here (art director)
        if self.climb and GameTooltip then
            Book.Tip.Control(self, "ANCHOR_TOP", self.climbName or "", self.climb)
        end
    end)
    hot:SetScript("OnLeave", function(self)
        if self.climb and GameTooltip then GameTooltip:Hide() end
    end)
    local under = CreateFrame("Frame", nil, R)
    under:SetAllPoints(R)
    under:SetFrameLevel(math.max(0, R:GetFrameLevel() - 1))
    c = { hot = hot, frame = Book.Frame(R), card = BG.Raised(under), name = Book.Bold(Str(R, "friz", 16, INK)), wl = Str(R, "friz", 13, FADED),
        latest = Str(R, "friz", 13, INK), tag = Str(R, "gari", 13, FADED), count = Str(R, "friz", 13, RUBRIC),
        soon = Str(R, "gari", 15, BG.DIM), rep = Str(R, "friz", 12, FADED), bar = BG.StandBar(R),
        go = Book.Bold(Str(R, "friz", 16, RUBRIC)), medal = BG.Medal(R), well = Book.Solid(R, "BORDER", FADED, 0.1), em = R:CreateTexture(nil, "ARTWORK", nil, 2) }
    c.em:SetTexture(Book.ART .. "fields")
    Book.Hover.Card(hot, c, { rim = R, name = c.name, ink = function() return c.ink end, on = function() return hot.key ~= nil end })
    P1.cards[i] = c
    return c
end

-- fields.tga's columns (128 px cells, 8 across; row 0 tinted, row 1 faint) and the size drawn in the well
-- (Joe, beta b9: "the emblems can be more prominent": 56 -> 72 in a wider well, the faint ones darker)
local FIELD_EM = { AB = 0, WSG = 1, AV = 2, DI = 3, guild = 4, size = 72 }

local function LayCard(c, f, y0, ch, ti)
    local g = G1.cards
    local y1 = y0 + ch
    local open = f.live
    -- a page you can open is a raised card; one to come is the same card
    -- faded (one cardstock, covering the etching: style guide 6i; art
    -- director, r7)
    c.frame:SetShown(false)
    local dim = not open
    c.rect = { g.x0, y0, g.x1, y1 }
    c.ink = dim and FADED or BG.THEME[f.key] or INK
    c.hot.key = open and f.key or nil
    Book.Hover.Refresh(c.hot)
    BG.Fade(c.card, dim)
    local t = f.key ~= "guild" and Stats.Total(f.key) or nil
    -- the well: the battleground's lore emblem (Art/book/fields.tga, stylist/bg-emblems), hand-tinted
    -- for a field you can open, its faint printed outline for one still to come
    local tx0, ty0, tx1, ty1 = 604, y0 + 6, 682, y1 - 6
    Book.Box(c.well, tx0, ty0, tx1, ty1)
    c.well:Show()
    local col = FIELD_EM[f.key]
    if col then
        local cx, cy, h = (tx0 + tx1) / 2, (ty0 + ty1) / 2, FIELD_EM.size / 2
        c.em:SetTexCoord(col / 8, (col + 1) / 8, dim and 0.5 or 0, dim and 1 or 0.5)
        local k = dim and 0.7 or 1
        c.em:SetVertexColor(k, k, k, 1)
        Book.Box(c.em, cx - h, cy - h, cx + h, cy + h)
        c.em:Show()
    else
        c.em:Hide()
    end
    local x = 690
    Set(c.name, f.name)
    -- a page to come reads as printed, not as greyed out (Joe, test11: the
    -- light grey text "doesn't make sense"): its words in faded ink, its
    -- picture and frame faint
    c.name:SetAlpha(dim and 0.7 or 1)
    Put(c.name, x, y0 + 26, "l")
    LG.Show(c.name, true)
    c.hot:EnableMouse(open and true or false)
    Book.Box(c.hot, g.x0, y0, g.x1, y1)
    c.hot:Show()
    LG.Show(c.go, open and true or false)
    if open then
        Set(c.go, ">")
        Put(c.go, 976, y0 + ch / 2 + 6, "r")
    end
    local n = t and t.n or 0
    local rep = f.rep and Battle.Rep(f.key)
    -- the foot: the faction and its standing (a battleground to come too);
    -- in a circle, who of you plays it most (standing is yours alone)
    local W = BG.Words()
    c.hot.climb = nil
    if c.est and (W or f.key == "guild" or not (rep and rep.name)) then c.est:Hide() end
    if W and f.key ~= "guild" then
        local top = n > 0 and Stats.Members(f.key)[1]
        c.bar:Hide()
        if dim then
            c.rep:Hide()
        elseif top then
            Set(c.rep, ("Played most by %s \194\183 %s"):format(BG.Who(top.who), Plural(top.n, "match", "matches")))
            Book.Color(c.rep, dim and Book.FADED2 or FADED)
        else
            Set(c.rep, "No match shared here yet")
            Book.Color(c.rep, Book.FADED2)
        end
        if not dim then
            Put(c.rep, x, y1 - 13, "l")
            c.rep:Show()
        end
    elseif f.key == "guild" then
        c.rep:Hide() c.bar:Hide()
    elseif rep and rep.name then
        Set(c.rep, rep.name .. " \194\183 " .. Stats.StandingName(rep.reaction))
        Book.Color(c.rep, dim and Book.FADED2 or FADED)
        Put(c.rep, x, y1 - 13, "l")
        c.rep:Show()
        local share = (rep.hi > rep.lo) and (rep.cur - rep.lo) / (rep.hi - rep.lo) or 1
        -- the next standing at a glance (Joe, test11: "I need X amount of
        -- matches to rep up"), the Arathi page's estimate; else the bar
        local r = (not dim) and Stats.RepEstimate and Stats.RepEstimate(f.key)
        local est = r and type(r.est) == "table" and r.est
        c.est = c.est or Str(P1.artFrame, "friz", 12, INK)
        c.est:SetShown(est and true or false)
        local cl = est and (rep.reaction or 0) < 8 and Stats.RepClimb(f.key)
        if cl and #BG.ClimbLeft(cl) > 0 then
            -- the foot in words (3.11): each standing still to come and its matches
            c.bar:Hide() c.est:Hide()
            -- (Joe 03:58Z Dec 20: "Honored 65 · Revered 165 · Exalted 340
            -- matches" ran past the card in game) the whole climb when it
            -- fits the card as the client draws it, else the nearer
            -- standings, else the next one alone
            local parts, tries = {}, {}
            for _, s in ipairs(BG.ClimbLeft(cl)) do
                parts[#parts + 1] = ("%s %s"):format(s.name, s.n and LG.Comma(s.n) or "?")
                table.insert(tries, 1, table.concat(parts, " \194\183 ") .. " matches")
            end
            local line = Book.FitText("friz", 12, g.x1 - 10 - x, unpack(tries, 1, #tries))
            Set(c.rep, line)
            c.hot.climb = line ~= tries[1] and ("Matches still to go at your recent rate: " .. tries[1] .. ".") or nil
            c.hot.climbName = f.name
            Put(c.rep, x, y1 - 13, "l")
        elseif est then
            c.bar:Hide()
            Set(c.est, ("%d matches to %s"):format(est.n, Stats.StandingName((rep.reaction or 4) + 1)))
            Put(c.est, 964, y1 - 13, "r")
        elseif dim then c.bar:Hide() else c.bar:Set(870, 964, y1 - 19, share, 5) end
    else
        Set(c.rep, (Battle.RepName(f.key) or "its faction") .. " \194\183 not met")
        Book.Color(c.rep, Book.FADED2)
        Put(c.rep, x, y1 - 13, "l")
        c.rep:Show()
        c.bar:Hide()
    end
    if open and n > 0 then
        c.soon:Hide()
        Set(c.wl, ("%d won \194\183 %d lost"):format(t.w, t.l))
        Put(c.wl, 964, y0 + 26, "r")
        c.wl:Show()
        local earned = Laurels.Earned(f.key)
        local latest
        for _, e in ipairs(earned) do if not latest or (e.e.last or 0) > (latest.e.last or 0) then latest = e end end
        if latest then
            c.medal:Set(latest.l.bg == "*" and "*" or f.key, latest.tier, x + 10, y0 + 47, 8, { key = latest.l.key })
            Set(c.latest, latest.l.name)
            Put(c.latest, x + 26, y0 + 52, "l")
            c.latest:Show()
            Set(c.tag, "\194\183 latest")
            Put(c.tag, x + 32 + Wpx(c.latest), y0 + 52, "l")
            c.tag:Show()
            Set(c.count, Plural(#earned, "laurel", "laurels"))
            Put(c.count, 960, y0 + 52, "r")   -- 4 px clear of the ">"
            c.count:Show()
        else
            c.medal:Hide() c.latest:Hide() c.tag:Hide() c.count:Hide()
        end
    else
        c.wl:Hide() c.medal:Hide() c.latest:Hide() c.tag:Hide() c.count:Hide()
        local text
        if open then text = W and "no match shared yet" or "not yet fought"
        elseif f.key == "guild" then text = "coming in a later update"
        else text = n > 0 and ("coming in a later update \194\183 " .. Plural(n, "match", "matches") .. " kept")
            or "coming in a later update" end
        Set(c.soon, text)
        Book.Color(c.soon, Book.FADED2)
        Put(c.soon, x, y0 + 52, "l")
        c.soon:Show()
    end
    return ti
end

-- Matches of note (the mock's three): the longest, the best day, the most blows.
local function Notes()
    local list = Stats.Matches()
    local out = {}
    local long, blows
    for i = #list, 1, -1 do   -- oldest first: a tie keeps the earlier
        local m = list[i]
        if m.len and (not long or m.len > long.len) then long = m end
        if (m.kb or 0) > 0 and (not blows or m.kb > blows.kb) then blows = m end
    end
    if long then
        out[#out + 1] = { "Longest", ("%s, %s: %s, %s"):format(BG.Day(long.at), Short(long.bg), BG.Minutes(long.len),
            BG.Res(long):lower()), long }
    end
    local days, best = {}, nil
    for i = #list, 1, -1 do
        local m = list[i]
        local d = date("%Y-%m-%d", m.at)
        local e = days[d]
        if not e then e = { w = 0, n = 0, at = m.at } days[d] = e end
        e.n = e.n + 1
        if m.res == "won" then e.w = e.w + 1 end
        if e.w > 0 and (not best or e.w > best.w or (e.w == best.w and e.n < best.n)) then best = e end
    end
    if best and best.n > 1 then
        out[#out + 1] = { "Best day", ("%s: %s won of %s"):format(BG.Day(best.at), ns.NumberWord(best.w), ns.NumberWord(best.n)) }
    end
    if blows then
        out[#out + 1] = { "Most blows", ("%s, %s: %s, %s"):format(BG.Day(blows.at), Short(blows.bg),
            Plural(blows.kb, "killing blow", "killing blows"), (blows.d or 0) == 0 and "no deaths" or Plural(blows.d, "death", "deaths")), blows }
    end
    return out
end

-- A new character's Record (3.10, Joe 2026-12-18: the Dungeons Record's plain
-- empty page, kept for BGs too): what the record will hold, in two lines.
BG.FRESH = { "Your first battleground match begins this record:", "your score, best matches, laurels and old foes." }

-- Old acquaintances shown on The Record: two (three before 3.11; the queue
-- row took the third's room)
BG.ACQ = 2

-- The day in four blocks of six hours, by the hour you joined the queue:
-- the tooltip's name, the tile's short form.
-- the row's three columns: wider than the grid's four, for the hours'
-- "12 AM - 6 AM" (time queued is in the tooltip)
BG.QXS = { 0, 112, 250 }
BG.QBLOCKS = { { "Night (12 AM \226\128\147 6 AM)", "12 AM \226\128\147 6 AM" }, { "Morning (6 AM \226\128\147 12 PM)", "6 AM \226\128\147 12 PM" },
    { "Afternoon (12 PM \226\128\147 6 PM)", "12 PM \226\128\147 6 PM" }, { "Evening (6 PM \226\128\147 12 AM)", "6 PM \226\128\147 12 AM" } }

-- The queue row's tooltip: every figure the row sums up.
function BG.QueueTip()
    local Q = P1 and P1.qHot.Q
    local T = Book.Tip
    T.Title("Waiting to get in")
    local W = BG.Words()
    if not Q or Q.n == 0 then
        T.Note(W and "No queue shared here yet." or "Every battleground queue you join is timed from this version on.", true)
        return
    end
    T.Note(("%s, %s"):format(W and W.Who or "Yours", Plural(Q.n, "queue", "queues")))
    T.Rule()
    T.Fig("Average wait", BG.Mins(Q.avg))
    if Q.est then T.Fig("The game's average estimate", BG.Mins(Q.est)) end
    if Q.long then T.Fig("Longest", BG.Mins(Q.long)) end
    if Q.secs > 0 then T.Fig("Time queued", BG.Hours(Q.secs)) end
    T.Rule()
    T.Head("By time of day")
    for i, b in ipairs(BG.QBLOCKS) do
        local e = Q.blocks[i]
        T.Fig(b[1], e.n > 0 and BG.Mins(e.sum / e.n) or "\226\128\147", i == Q.best and BG.GOOD_TIP or nil)
    end
    if #Q.fields > 1 or (Q.fields[1] and Q.fields[1].key ~= "AB") then
        T.Rule()
        T.Head("By battleground")
        for _, f in ipairs(Q.fields) do T.Fig(f.name, BG.Mins(f.sum / f.n)) end
    end
    T.Rule()
    T.Fig("Went in", tostring(Q.went))
    if Q.miss > 0 then T.Fig("Missed the call", tostring(Q.miss)) end
    if Q.left > 0 then T.Fig("Left the queue", ("%d (after %s on average)"):format(Q.left, BG.Mins(Q.leftSecs / Q.left))) end
end
BG.GOOD_TIP = { 0.1, 1, 0.1 }

local function Render1(F)
    local all = Stats.All()
    local kick = all.n == 0 and "no match on record yet" or ("%s \194\183 won %d \194\183 lost %d \194\183 %s \194\183 since %s"):format(
        Plural(all.n, "match", "matches"), all.w, all.l,
        -- under an hour in all: minutes, never "0 hours" (Joe's first match, test11)
        all.secs >= 3600 and Plural(math.floor(all.secs / 3600), "hour", "hours") or BG.Minutes(all.secs), BG.Day(all.first))
    local W = BG.Words()
    if W and all.n == 0 then kick = "no match shared yet" end
    P1.head:Set(W and W.title or "The Record", kick)
    P1.emblem:SetShown(false)
    -- a new character: the plain empty page in place of empty cards (3.10)
    local fresh = all.n == 0 and not W
    P1.rec:SetShown(not fresh)
    for i, fs in ipairs(P1.fresh) do
        fs:SetShown(fresh)
        if fresh then
            Set(fs, BG.FRESH[i])
            Put(fs, CX, G1.fresh + (i - 1) * 20, "m")
        end
    end
    -- every battleground's figures, a grid of tiles (Joe, test11: honour,
    -- honour kills, K/D "and stuff like that"; the matches of note gave way
    -- to the bests)
    local T = BG.Tally(Stats.Matches())
    local n0, r0 = T.n > 0, T.read > 0
    local dec = T.w + T.l
    -- in a circle the bests are one player's, so from every player's own
    -- matches (Stats.Matches' each), and named
    local TB = W and BG.Tally(Stats.Matches(nil, nil, true)) or T
    local function K_(v, ok) return ok and BG.K(v) or nil end
    local gl = G1.glance
    P1.glanceCard:Set(nil, gl.top)
    BG.Tiles(P1.glance, {
        { "MATCHES", K_(T.n, n0) }, { "WON", K_(T.w, n0), BG.GOOD }, { "LOST", K_(T.l, n0), BG.BAD },
        { "WIN RATE", dec > 0 and BG.Pct(T.w / dec) or nil, BG.RateCol(dec > 0 and T.w / dec) },
        { "KILLING BLOWS", K_(T.kb, r0) }, { "HONOUR KILLS", K_(T.hk, r0) }, { "DEATHS", K_(T.d, n0) }, { "K/D", r0 and BG.KD(T.kb, T.d) or nil },
        { "DAMAGE", K_(T.dmg, r0) }, { "HEALING", K_(T.heal, r0) }, { "HONOUR", (T.honor or 0) > 0 and BG.K(T.honor) or nil },
        -- Joe, test11: "time spent in battlegrounds collectively"
        { "TIME IN BGS", BG.Hours(T.secs) },
    }, gl.x0, gl.top + 24, 4, gl.xs, gl.step, G1.cx1 - 10)
    local y = gl.top + 24 + 2 * gl.step + 36
    -- queue times: the fourth row, set off by a hairline (3.11)
    local Q = Stats.QueueSum(Stats.Waits())
    local qy = y + 14
    Book.Box(P1.qRule, gl.x0, qy - 17, G1.x1, qy - 16)
    local function M_(s) return s and BG.Mins(s) or nil end
    BG.Tiles(P1.queue, {
        -- "ESTIMATE" (art director 05:10Z Dec 20: at the client's widest Friz "AVERAGE
        -- ESTIMATE" sat 4 px from QUICKEST HOURS); the row's hover says "The game's average estimate"
        { "AVERAGE WAIT", M_(Q.avg) }, { "ESTIMATE", M_(Q.est) },
        { "QUICKEST HOURS", Q.best and BG.QBLOCKS[Q.best][2] or nil },
    }, gl.x0, qy, 3, BG.QXS, gl.step, G1.cx1 - 10)
    Book.Box(P1.qHot, gl.x0 - 4, qy - 6, G1.x1, qy + 40)
    P1.qHot.Q = Q
    y = qy + 36
    P1.glanceCard:Close(y)
    -- your best single match at each
    y = y + 8
    P1.bestCard:Set(W and W.best or "Your best matches", y)
    local longM
    for _, m in ipairs(Stats.Matches()) do if m.len and m.res ~= "left" and (not longM or m.len > longM.len) then longM = m end end
    local bm = TB.bestM
    local bests = {
        { "BLOWS", TB.best.kb and tostring(TB.best.kb) or nil, nil, bm.kb },
        { "DAMAGE", TB.best.dmg and BG.K(TB.best.dmg) or nil, nil, bm.dmg },
        { "HEALING", TB.best.heal and BG.K(TB.best.heal) or nil, nil, bm.heal },
        { "LONGEST", longM and BG.Mins(longM.len) or nil, nil, longM },
    }
    BG.Tiles(P1.bests, bests, gl.x0, y + 52, 4, gl.xs, gl.step, G1.cx1 - 10)
    -- each best: where and when, and a click to that match (Joe, test11:
    -- "what battleground was that in?")
    for i, e in ipairs(P1.bestCtx) do
        local m = bests[i][4]
        e.fs:SetShown(m ~= nil) e.hot:Hide()
        -- from a circle back to yours, the name stayed (beta b9)
        LG.Show(e.who, m ~= nil and W ~= nil)
        if m then
            local f = Battle.BY[m.bg]
            Set(e.fs, ("%s \194\183 %s"):format(f and f.short or m.bg, BG.Day(m.at)))
            local x, yy = gl.x0 + gl.xs[i], y + 52 + 42
            Put(e.fs, x, yy, "l")
            -- whose (Joe: lists name whose they were): the first name in the
            -- class's ink, under where and when
            if W then
                Set(e.who, BG.First(m.who))
                Book.Color(e.who, BG.ClassCol(m.whoC))
                Put(e.who, x, yy + 16, "l")
                Book.HoverName(e.who, m.whoC and Book.WhoIs(BG.First(m.who), m.whoC, { key = m.who }) or nil, e.hot)
            end
            e.hot.m = m
            Book.Box(e.hot, x - 2, yy - 12, x + Wpx(e.fs) + 2, yy + (W and 20 or 4))
        end
    end
    y = y + 52 + 56 + (W and 16 or 0)
    P1.bestCard:Close(y)
    y = y + 8
    -- laurels: each battleground's count, a click to its case (Joe, test11)
    P1.lauSub:Set("Laurels", y)
    y = y + 50
    local map = Stats.LaurelMap()
    local rows = {}
    for _, f in ipairs(Battle.List()) do
        if f.live and BG.spreads[f.key .. "L"] ~= nil or (f.key == "AB" and BG.spreads.ABL) then
            local got, latest = 0, nil
            local list = Laurels.For(f.key)
            for _, l in ipairs(list) do
                local e = map[f.key .. ":" .. l.key]
                if e then got = got + 1 if not latest or (e.last or 0) > (latest.e.last or 0) then latest = { l = l, e = e } end end
            end
            rows[#rows + 1] = { f = f, got = got, all = #list, latest = latest }
        end
    end
    for i, r in ipairs(P1.lauRows) do
        local e = rows[i]
        r.name:SetShown(e ~= nil) r.count:SetShown(e ~= nil) r.hot:SetShown(e ~= nil)
        if not e then r.medal:Hide() else
            local yy = y + (i - 1) * 24
            if e.latest then
                r.medal:Set(e.latest.l.bg == "*" and "*" or e.f.key, Laurels.Tier(e.latest.l, e.latest.e.step), 126, yy - 4, 10, { key = e.latest.l.key })
            else r.medal:Hide() end
            Set(r.name, e.f.name) Put(r.name, 146, yy, "l")
            Set(r.count, ("%d of %d earned  >"):format(e.got, e.all)) Put(r.count, G1.x1, yy, "r")
            r.hot.to = e.f.key .. "L"
            Book.Box(r.hot, 112, yy - 14, G1.x1 + 2, yy + 6)
        end
    end
    y = y + math.max(1, #rows) * 24 - 24
    P1.laurel:Hide()
    P1.medal:Hide() P1.lauLink:Hide()
    P1.lauSub:Close(y + 14)
    y = y + 14 + 8
    -- old acquaintances, last (Joe, test11): enemies met in three matches
    P1.acqSub:Set("Old acquaintances", y)
    y = y + 50
    local mine = (UnitFactionGroup and UnitFactionGroup("player")) or ns.faction
    state.acqSide = state.acqSide or (mine == "Alliance" and "Horde" or "Alliance")
    local acq = Stats.Acquaintances(BG.ACQ, state.acqSide)
    for i, r in ipairs(P1.acq) do
        local e = acq[i]
        if e then
            local name = e.n
            local grudge = ns.Grudge and ns.Grudge.Get and ns.Grudge.Get(e.n)
            Set(r.name, name)
            Book.Color(r.name, BG.ClassCol(e.c))
            Put(r.name, G1.nameX, y, "l")
            LG.Show(r.name, true)
            Book.HoverName(r.name, e.c and Book.WhoIs(name, e.c, { foe = true }) or nil)
            Set(r.what, grudge and "grudge" or "")
            Book.Color(r.what, RUBRIC)
            Put(r.what, G1.nameX + Wpx(r.name) + 6, y, "l")
            r.what:SetShown(grudge ~= nil)
            -- Joe, test11: say plainly how often and on which side
            local side = e.side or state.acqSide
            local cls = e.c and ((LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[e.c]) or tostring(e.c))
            local sideText = cls and (side .. " " .. cls:lower()) or side
            -- in a circle: who of you met them most
            if W and e.most then sideText = sideText .. " \194\183 most against " .. BG.Them(e.most) end
            Set(r.side, sideText)
            Put(r.side, G1.nameX + Wpx(r.name) + 6 + (grudge and (Wpx(r.what) + 6) or 0), y, "l")
            r.side:Show()
            -- under the name, in plain words (Joe, test11: "met in 8" took
            -- reading twice)
            if W then
                -- (2026-12-20) "the guild and allies" twice ran past the card: "Met" when it must
                local n = Plural(e.met, "match", "matches")
                Set(r.line, Book.FitText("gari", 13, G1.cx1 - 10 - G1.nameX,
                     ("Fought %s in %s. %s won %d."):format(W.who, n, W.Who, e.won),
                    ("Met %s in %s. %s won %d."):format(W.who, n, W.Who, e.won)))
            else
                Set(r.line, ("Fought against you in %s. Your side won %d."):format(Plural(e.met, "match", "matches"), e.won))
            end
            Put(r.line, G1.nameX, y + 17, "l")
            r.line:Show()
            y = y + 38
        else
            LG.Show(r.name, false) r.what:Hide() r.line:Hide() r.side:Hide()
        end
    end
    P1.acqNone:SetShown(#acq == 0)
    if #acq == 0 then
        Set(P1.acqNone, W and ("%s players met in three matches by %s are written here."):format(state.acqSide, W.who)
            or ("%s players you meet in three matches are written here."):format(state.acqSide))
        Put(P1.acqNone, G1.nameX, y, "l")
        y = y + G1.step
    end
    local acqEnd = y - (#acq > 0 and 38 or G1.step) + (#acq > 0 and 31 or 14)
    P1.acqSub:Close(acqEnd)
    P1.acqTabs.at = { CX, acqEnd, P1.acqNone:GetParent(), 96 }
    P1.acqTabs:Set({ "Alliance", "Horde" }, state.acqSide == "Alliance" and 1 or 2)
    for _, r in ipairs(P1.notes) do LG.Show(r.label, false) r.line:Hide() r.hot:Hide() end
    P1.noteNone:Hide()
    P1.emblem:SetShown(false)
    -- the fields: every battleground the game lists, then the guild's
    P1.fields:Set("The Fields")
    local list = {}
    for _, f in ipairs(Battle.List()) do list[#list + 1] = f end
    list[#list + 1] = { key = "guild", name = "The Guild" }
    local cg = G1.cards
    local ch = math.floor((cg.bottom - cg.top - cg.gap * (#list - 1)) / #list)
    local ti = 1
    for k, f in ipairs(list) do ti = LayCard(Card(k), f, cg.top + (k - 1) * (ch + cg.gap), ch, ti) end
    for i = #list + 1, #P1.cards do
        local c = P1.cards[i]
        c.hot:Hide() c.frame:SetShown(false) c.card:SetShown(false)
    end
    for i = ti, #P1.art do P1.art[i]:Hide() end
end

BG.spreads.record = { Build = Build1, Render = Render1 }

---------------------------------------------------------------------------
-- The frame: the spreads, the footer, navigation
---------------------------------------------------------------------------

local P

local function Turn(to, moment)
    local pages = BG.Pages()
    if to < 1 or to > #pages or to == state.page then return end
    state.page = to
    Book.Sound(moment or "turn")
    Chron.Render()
end
BG.Turn = Turn

-- Open a battleground's spread (a card's click).
function BG.Open(key)
    for i, p in ipairs(BG.Pages()) do if p.key == key then Turn(i, "card") return true end end
end

-- Open the spread a match belongs to with that match chosen.
function BG.OpenMatch(m)
    state.pick[m.bg] = m.at
    if not BG.Open(m.bg) then Chron.Render() end
end

local function SetAll(on)
    if state.all == on and not state.circle then return end
    state.all, state.circle = on, nil
    Book.Sound("view")
    Chron.Render()
end
BG.SetAll = SetAll

-- A circle's view: the same pages over the guild's, your allies' or both
-- (BattleShare.lua, BattleStats' circle). Only when its log is open.
local function SetCircle(view)
    if state.circle == view then return end
    if view and ns.BattleShare and not ns.BattleShare.Open(view) then return end
    state.circle = view
    Book.Sound("view")
    Chron.Render()
end
BG.SetCircle = SetCircle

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
    -- back to the index, The Record (Foot:Home; Joe 2026-12-17: "no easy
    -- way to jump back to the BG index page")
    P.home = ft:Home(BG.Pages()[1].name, function() Turn(1) end, function(self)
        Book.Tip.Control(self, "ANCHOR_TOP", BG.Pages()[1].name, "Back to the battlegrounds' index.")
    end)
    -- whose battles, as the Ledger's row: yours, all your characters |
    -- the guild's, your allies', both (3.9.0: matches shared through the
    -- war log, BattleShare.lua; greyed when that circle isn't open)
    local CTIPS = {
        "Every guildmate's battles who shares them, yours too. Matches you fought together count once.",
        "Your allies' battles and your own characters'. Matches fought together count once.",
        "You, your guild and your allies together, each match once.",
    }
    local tips = { nil, function(self)
        Book.Tip.Control(self, "ANCHOR_TOP", LG.MINE_LABEL, "Every character's battles added together. Standing stays this character's.")
    end }
    for i, view in ipairs(BG.CIRCLES) do
        tips[2 + i] = function(self)
            local open = ns.BattleShare and ns.BattleShare.Open(view)
            Book.Tip.Control(self, "ANCHOR_TOP", LG.CIRCLE_LABELS[i], CTIPS[i], not open and LG.WhyShut(view) or nil)
        end
    end
    P.toggle = ft:Switch(function(i)
        Chron.who = i
        if i <= 2 then SetAll(i == 2) else SetCircle(BG.CIRCLES[i - 2]) end
    end, tips, 5)
    P.only = Str(L, "gari", 15, FADED)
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
    local BS = ns.BattleShare
    if state.circle and not (BS and BS.Open(state.circle)) then state.circle = nil end
    Stats.all = state.all and not state.circle
    Stats.circle = state.circle
    if state.circle then
        local ok, err = pcall(BS.Harvest)
        if not ok then ns.Print("couldn't read the shared battles: " .. tostring(err)) end
    end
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
    P.home:SetShown(n > 1)
    local labels, dead = { BG.Me(), LG.MINE_LABEL }, {}
    local chosen = state.all and 2 or 1
    for i, view in ipairs(BG.CIRCLES) do
        labels[2 + i] = LG.CIRCLE_LABELS[i]
        if view == state.circle then chosen = 2 + i end
        if not (BS and BS.Open(view)) then dead[2 + i] = true end
    end
    P.toggle:Set(labels, chosen, dead, { [2] = true })
    -- All characters with one character's battles: say so, as the Ledger does
    local who = Stats.Fighters()
    local only = state.all and not state.circle and #who <= 1
    P.only:SetShown(only)
    if only then
        local name = who[1] and (((ns.DisplayName and ns.DisplayName(who[1])) or who[1]):match("^[^%s%-]+")) or BG.Me()
        Set(P.only, "Only " .. name .. " has fought since 3.9.")
        -- past the index the Home button holds the right foot (Joe, test11's
        -- "The Record" button; the note ran into it): at the left foot's end
        if state.page > 1 then Put(P.only, G1.cx1 - 16, 664, "r") else Put(P.only, RCX, 664, "m") end
    end
    P.foot:Lay()
end
BG.Render = Render

Chron.pages.battlegrounds = {
    Build = Build,
    Render = Render,
    Open = function() if Battle.Store then Battle.Store() end end,
    -- the top bookmark: the index, The Record
    First = function() state.page = 1 end,
    -- the shared footer choice (Chron.who); a circle whose log isn't open
    -- falls back at Render and is taken up again next time
    Who = function(i)
        if i <= 2 then state.all, state.circle = i == 2, nil else state.circle = BG.CIRCLES[i - 2] end
    end,
}

function BG.Frames() return P end
