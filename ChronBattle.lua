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
BG.TRACK, BG.TRACKA = { 77, 56, 31 }, 0.16  -- a bar's empty track: faded ink, not cream
BG.LINE, BG.LINEA = { 77, 56, 31 }, 0.28    -- a sheet's row rules: faded ink

-- The spreads in order: the Record, then each battleground whose page is
-- built (Battle.FIELDS' `live`). The guild's spread comes later.
function BG.Pages()
    local list = { { key = "record", name = "The Record" } }
    for _, f in ipairs(Battle.FIELDS) do
        if f.live then list[#list + 1] = { key = f.key, name = f.name } end
    end
    return list
end

-- Memory only, as the Ledger's: the spread you left, the chosen match, the switch.
local state = { page = 1, pick = {}, all = false }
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
function BG.Minutes(s)
    local m = math.max(1, math.floor((s or 0) / 60 + 0.5))
    return m .. (m == 1 and " minute" or " minutes")
end

function BG.Pct(r) return r and (math.floor(r * 100 + 0.5) .. "%") or "" end

function BG.Res(m)
    return m.res == "won" and "Won" or m.res == "lost" and "Lost" or m.res == "left" and "Left" or "Fought"
end

function BG.Day(t) return LG.Day(t, "abbr") end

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

-- A laurel's medallion (round 4): it carries its battleground's emblem
-- (Arathi: five bases in a ring; every battleground: crossed blades). Three
-- tiers by size and material: common printed in ink, tone on tone;
-- uncommon struck in rubric; rare gilt inside a ring of leaves. Not yet
-- earned: a faint broken ring, the emblem faint, an arc for progress.
BG.TIER_R = { common = 10, uncommon = 12, rare = 15 }
local MED = {
    common = { rim = { 77, 56, 31 }, ra = 0.85, fill = { 130, 98, 58 }, fa = 0.35, glyph = INK, ga = 0.85 },
    uncommon = { rim = { 64, 18, 8 }, ra = 1, fill = { 132, 34, 16 }, fa = 1, glyph = { 246, 226, 186 }, ga = 1,
        inner = { 190, 80, 50 } },
    rare = { rim = { 70, 40, 8 }, ra = 1, fill = { 196, 150, 64 }, fa = 1, glyph = { 70, 40, 8 }, ga = 1,
        inner = { 222, 182, 100 }, leaf = { 176, 128, 52 } },
}
BG.MED = MED
local Medal = {}
Medal.__index = Medal
function BG.Medal(parent, rel, ox, oy)
    local m = setmetatable({ parent = parent, rel = rel, ox = ox, oy = oy }, Medal)
    m.rim = LG.Disc(parent, MED.common.rim, 1, "ARTWORK", 2)
    m.fill = LG.Disc(parent, MED.common.fill, 1, "ARTWORK", 3)
    m.inner = LG.Ring(parent, 24, "ARTWORK", 4)
    m.dash = LG.Ring(parent, 24, "ARTWORK", 2)
    m.arc = LG.Ring(parent, 32, "ARTWORK", 2)
    m.leaves = {}
    for i = 1, 14 do m.leaves[i] = Book.Solid(parent, "ARTWORK", MED.rare.leaf, 1, 1) end
    m.glyph = {}
    for i = 1, 5 do m.glyph[i] = Book.Solid(parent, "OVERLAY", INK, 1, 1) end
    m.count = Book.Bold(Str(parent, "garb", 13, RUBRIC, "OVERLAY"))
    return m
end
function Medal:Glyph(bgk, cx, cy, s, col, a)
    local r, g, b = Book.RGB(col)
    local o = { self.rel, self.ox, self.oy }
    for _, t in ipairs(self.glyph) do t:SetColorTexture(r, g, b, a) t:Hide() end
    if bgk == "AB" then
        for i = 1, 5 do
            local ang = (i - 1) * 2 * math.pi / 5 - math.pi / 2
            local x, y = cx + s * 0.62 * math.cos(ang), cy + s * 0.62 * math.sin(ang)
            local h = math.max(1, s * 0.17)
            local t = self.glyph[i]
            t:SetRotation(0)
            Book.Box(t, x - h, y - h, x + h, y + h, o[1], o[2], o[3])
            t:Show()
        end
    else   -- crossed blades
        local w = math.max(1.5, s * 0.22)
        LG.Line(self.glyph[1], cx - s * 0.7, cy + s * 0.7, cx + s * 0.7, cy - s * 0.7, w, o[1], o[2], o[3])
        LG.Line(self.glyph[2], cx - s * 0.7, cy - s * 0.7, cx + s * 0.7, cy + s * 0.7, w, o[1], o[2], o[3])
    end
end
-- bgk: the emblem; tier; (cx, cy); r: its radius (default the tier's);
-- opt.count: a count beside it past 1; opt.reach: faint, with opt.progress
-- (0 to 1). Returns the radius it took, leaves included.
function Medal:Set(bgk, tier, cx, cy, r, opt)
    opt = opt or {}
    local T = MED[tier] or MED.common
    r = r or BG.TIER_R[tier] or 10
    local o = { self.rel, self.ox, self.oy }
    local function Tint(t, col, a) local cr, cg, cb = Book.RGB(col) t:SetVertexColor(cr, cg, cb, a) end
    local reach = opt.reach and true or false
    self.rim:SetShown(not reach)
    self.fill:SetShown(not reach)
    self.inner:SetShown(not reach and T.inner ~= nil)
    self.dash:SetShown(reach)
    self.arc:SetShown(reach and (opt.progress or 0) > 0)
    local leaves = not reach and T.leaf ~= nil and r >= 12
    for _, l in ipairs(self.leaves) do l:SetShown(leaves) end
    if reach then
        self.dash:Set(cx, cy, r, BG.DIM, 0.9, 1, o[1], o[2], o[3])
        for i, t in ipairs(self.dash.tex) do t:SetShown(i % 2 == 1) end
        if (opt.progress or 0) > 0 then
            self.arc:Set(cx, cy, r + 3, FADED, 0.9, 2, o[1], o[2], o[3])
            local k = math.floor(#self.arc.tex * math.min(1, opt.progress) + 0.5)
            for i, t in ipairs(self.arc.tex) do t:SetShown(i <= k) end
        end
        self:Glyph(bgk, cx, cy, r * 0.5, BG.DIM, 0.9)
    else
        Tint(self.rim, T.rim, T.ra)
        Tint(self.fill, T.fill, T.fa)
        LG.SetDisc(self.rim, cx, cy, r + (tier == "rare" and 2 or 0), o[1], o[2], o[3])
        LG.SetDisc(self.fill, cx, cy, r - (tier == "common" and 1 or 0), o[1], o[2], o[3])
        if T.inner then self.inner:Set(cx, cy, r - 4, T.inner, 0.8, 1, o[1], o[2], o[3]) end
        if leaves then
            local lr, lg, lb = Book.RGB(T.leaf)
            for side = 1, 2 do
                for k = 1, 7 do
                    local ang = side == 1 and math.rad(110 + (k - 1) * 22) or math.rad(70 - (k - 1) * 22)
                    local lx, ly = cx + (r + 6) * math.cos(ang), cy + (r + 6) * math.sin(ang)
                    local t = self.leaves[(side - 1) * 7 + k]
                    t:SetColorTexture(lr, lg, lb, 1)
                    LG.Line(t, lx - 4 * math.sin(ang), ly + 4 * math.cos(ang), lx + 4 * math.sin(ang), ly - 4 * math.cos(ang),
                        4, o[1], o[2], o[3])
                end
            end
        end
        self:Glyph(bgk, cx, cy, r * 0.5, T.glyph, T.ga)
    end
    local n = opt.count or 0
    LG.Show(self.count, n > 1 and not reach)
    if n > 1 and not reach then
        Set(self.count, "\195\151" .. n)
        Put(self.count, cx + r + (leaves and 6 or 2), cy + r - 1, "l", o[1], o[2], o[3])
    end
    return r + (leaves and 10 or 0)
end
function Medal:Hide()
    self.rim:Hide() self.fill:Hide()
    self.inner:SetShown(false) self.dash:SetShown(false) self.arc:SetShown(false)
    for _, l in ipairs(self.leaves) do l:Hide() end
    for _, g in ipairs(self.glyph) do g:Hide() end
    LG.Show(self.count, false)
end

-- A raised card (Joe, 2026-12-15: the cards should look "like they're
-- sitting on top of the page a bit more, so they look distinct and
-- clickable"; the won-with box and the match list too): a face a shade
-- paler than the page with a dark edge and a light lip at its top and left,
-- casting the book's sheet shadow (Art/book/sheet-shadow.tga, shipped since
-- 3.8.5 and unused until now) down and right. Hover lifts it: the shadow
-- falls further and the edge turns rubric. Not for anything that can't be
-- pressed or scrolled: a page to come keeps the flat printed frame.
-- The look as data, so renders can set options side by side (Joe,
-- 2026-12-15: the first colours, cream, "not great, at all... should feel
-- part of the book"). The face is the book's own paper (Book.Parchment, the
-- same pixels as the page under it), toned by `tone`: nil (the page itself,
-- lifted only by the shadow and edge), ADD (warmer by saturation, never
-- toward white) or MOD (a heavier, darker card stock). Edge and lip in the
-- book's inks and gilt.
BG.RAISED = { style = "toned", add = { 34, 18, 0 }, mod = { 226, 206, 178 }, warmth = 0.4, sheet = "toned", sheetWarmth = 0.4, sheetStock = 0.5,
    edge = { 77, 46, 18 }, edgeA = 0.85, lip = Book.GILT, lipA = 0.7, low = { 70, 40, 8 }, lowA = 0.45,
    shadow = { 2, 3 }, lift = { 4, 6 }, margin = 16, cut = 26, size = 64 }
local Raised = {}
Raised.__index = Raised
-- kind: "card" (default: BG.RAISED.style, Joe's C warmed) or "sheet" (a
-- box or list: BG.RAISED.sheet, lighter, Joe 2026-12-15: "the tables look
-- darker? The Arathi Basin card is good though").
function BG.Raised(parent, kind)
    local r = setmetatable({ sh = {}, edge = {}, kind = kind or "card" }, Raised)
    for i = 1, 9 do
        local t = parent:CreateTexture(nil, "BACKGROUND", nil, 1)
        t:SetTexture(Book.ART .. "sheet-shadow")
        r.sh[i] = t
    end
    local R = BG.RAISED
    r.face = parent:CreateTexture(nil, "BACKGROUND", nil, 2)
    r.tone = Book.Solid(parent, "BACKGROUND", R.add, 1, 3)
    r.warm = Book.Solid(parent, "BACKGROUND", R.add, 1, 4)
    for i = 1, 4 do r.edge[i] = Book.Solid(parent, "BORDER", R.edge, R.edgeA, 3) end
    r.lipT, r.lipL = Book.Solid(parent, "BORDER", R.lip, R.lipA, 2), Book.Solid(parent, "BORDER", R.lip, R.lipA, 2)
    r.lowB, r.lowR = Book.Solid(parent, "BORDER", R.low, R.lowA, 2), Book.Solid(parent, "BORDER", R.low, R.lowA, 2)
    return r
end
function Raised:Set(x0, y0, x1, y1, lifted)
    local R = BG.RAISED
    self.rect = { x0, y0, x1, y1 }
    local d = lifted and R.lift or R.shadow
    local m, cut, n = R.margin, R.cut, R.size
    local sx0, sy0, sx1, sy1 = x0 + d[1] - m, y0 + d[2] - m, x1 + d[1] + m, y1 + d[2] + m
    local xs, ys = { sx0, sx0 + cut, sx1 - cut, sx1 }, { sy0, sy0 + cut, sy1 - cut, sy1 }
    local ts = { 0, cut / n, 1 - cut / n, 1 }
    for j = 1, 3 do
        for i = 1, 3 do
            local t = self.sh[(j - 1) * 3 + i]
            t:SetTexCoord(ts[i], ts[i + 1], ts[j], ts[j + 1])
            Book.Box(t, xs[i], ys[j], math.max(xs[i] + 0.01, xs[i + 1]), math.max(ys[j] + 0.01, ys[j + 1]))
            t:Show()
        end
    end
    -- the face: the page's own paper over the shadow, then its tone
    Book.Parchment(self.face, x0 + 1, y0 + 1, x1 - 1, y1 - 1)
    Book.Box(self.face, x0 + 1, y0 + 1, x1 - 1, y1 - 1)
    local style = self.kind == "sheet" and R.sheet or R.style
    if style == "warm" or style == "toned" then
        local c = style == "warm" and R.add or R.mod
        -- a table's stock at part strength (Joe: "make the cardstock a bit
        -- more transparent... for the tables"): the MOD colour drawn toward
        -- white, which MOD leaves as it is
        if self.kind == "sheet" and style == "toned" then
            local k = R.sheetStock or 1
            c = { 255 - (255 - c[1]) * k, 255 - (255 - c[2]) * k, 255 - (255 - c[3]) * k }
        end
        self.tone:SetColorTexture(c[1] / 255, c[2] / 255, c[3] / 255, 1)
        self.tone:SetBlendMode(style == "warm" and "ADD" or "MOD")
        Book.Box(self.tone, x0 + 1, y0 + 1, x1 - 1, y1 - 1)
        self.tone:Show()
    else
        self.tone:Hide()
    end
    -- Joe's pick (2026-12-15): C, "with a little warming... not as much as
    -- B": the card stock, then B's warmth at `warmth` of its strength (ADD)
    local w = (style == "toned" or (self.kind == "sheet" and style == "page")) and
        (self.kind == "sheet" and (R.sheetWarmth or 0) or (R.warmth or 0)) or 0
    if w > 0 then
        local c = R.add
        self.warm:SetColorTexture(c[1] * w / 255, c[2] * w / 255, c[3] * w / 255, 1)
        self.warm:SetBlendMode("ADD")
        Book.Box(self.warm, x0 + 1, y0 + 1, x1 - 1, y1 - 1)
        self.warm:Show()
    else
        self.warm:Hide()
    end
    local e = self.edge
    Book.Box(e[1], x0 + 1, y0, x1 - 1, y0 + 1)
    Book.Box(e[2], x0 + 1, y1 - 1, x1 - 1, y1)
    Book.Box(e[3], x0, y0 + 1, x0 + 1, y1 - 1)
    Book.Box(e[4], x1 - 1, y0 + 1, x1, y1 - 1)
    Book.Box(self.lipT, x0 + 1, y0 + 1, x1 - 2, y0 + 2)
    Book.Box(self.lipL, x0 + 1, y0 + 2, x0 + 2, y1 - 2)
    Book.Box(self.lowB, x0 + 2, y1 - 2, x1 - 1, y1 - 1)
    Book.Box(self.lowR, x1 - 2, y0 + 2, x1 - 1, y1 - 2)
    local col = lifted and RUBRIC or R.edge
    for _, t in ipairs(e) do t:SetColorTexture(col[1] / 255, col[2] / 255, col[3] / 255, lifted and 0.95 or R.edgeA) end
    local lip, low = R.lip, R.low
    for _, t in ipairs({ self.lipT, self.lipL }) do t:SetColorTexture(lip[1] / 255, lip[2] / 255, lip[3] / 255, R.lipA) end
    for _, t in ipairs({ self.lowB, self.lowR }) do t:SetColorTexture(low[1] / 255, low[2] / 255, low[3] / 255, R.lowA) end
    for _, t in ipairs(e) do t:Show() end
    for _, t in ipairs({ self.face, self.lipT, self.lipL, self.lowB, self.lowR }) do t:Show() end
end
function Raised:SetShown(on)
    for _, t in ipairs(self.sh) do t:SetShown(on) end
    for _, t in ipairs(self.edge) do t:SetShown(on) end
    for _, t in ipairs({ self.face, self.lipT, self.lipL, self.lowB, self.lowR }) do t:SetShown(on) end
    if not on then self.tone:Hide() self.warm:Hide() end
end
function Raised:Lift(on) if self.rect then self:Set(self.rect[1], self.rect[2], self.rect[3], self.rect[4], on) end end

-- A Book.Sheet raised instead of printed: its printed frame hidden, the
-- raised card under its rows. Rows banded and ruled as the match list's.
-- s.over: a frame above the card for what's printed on it outside the
-- scrolling rows (a box's head line, a list's column heads).
function BG.RaisedSheet(parent, rect, win, cord)
    local holder = CreateFrame("Frame", nil, parent)
    holder:SetAllPoints(parent)
    local card = BG.Raised(holder, "sheet")
    local s = Book.Sheet(parent, rect, win, cord)
    s.print:SetShown(false)
    s.raised = card
    card:Set(s.rect[1], s.rect[2], s.rect[3] + 1, s.rect[4] + 1)
    s.over = CreateFrame("Frame", nil, parent)
    s.over:SetAllPoints(parent)
    s.over:SetFrameLevel(holder:GetFrameLevel() + 3)
    -- painted again on every draw, so a change to BG.RAISED shows
    function s:Repaint() self.raised:Set(self.rect[1], self.rect[2], self.rect[3] + 1, self.rect[4] + 1) end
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
    local f = CreateFrame("Frame", nil, w.o[1])
    r = { frame = f, label = Str(f, "friz", 13, INK), weak = Str(f, "gari", 12, FADED), of = Str(f, "friz", 12, FADED),
        rate = Book.Bold(Str(f, "garb", 15, RUBRIC)), so = Str(f, "gari", 12, BG.DIM),
        edge = Book.Solid(f, "ARTWORK", FADED, 0.5), track = Book.Solid(f, "ARTWORK", BG.TRACK, BG.TRACKA, 1),
        fill = Book.Solid(f, "ARTWORK", RUBRIC, 1, 2), tick = Book.Solid(f, "ARTWORK", INK, 1, 3),
        band = Book.Solid(f, "BACKGROUND", BG.BAND, BG.BANDA), rule = Book.Solid(f, "BORDER", BG.LINE, BG.LINEA) }
    w.rows[i] = r
    return r
end
function WonBox:Set(own, rows)
    self.sheet:Repaint()
    local x0, y0, x1 = self.rect[1], self.rect[2], self.rect[3]
    self.head:Set("WON WITH", x0 + 10, y0 + 17, "l")
    Set(self.rate, own.n > 0 and ("your rate %s, %d of %d"):format(BG.Pct(own.rate), own.won, own.n) or "no match decided yet")
    Put(self.rate, x1 - 16, y0 + 17, "r")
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
        local label = c.label
        local room = (c.short and rx - 130 or bx0 - 92) - lx - (c.weak and 34 or 0)
        while #label > 4 and Book.Measure("friz", 13, label) > room do label = LG.Shorten(label) end
        Set(r.label, label)
        Book.Color(r.label, c.short and BG.DIM or INK)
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
            Set(r.so, c.n .. " so far, shows at " .. Stats.MIN)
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
    local target = UnitExists("target") and UnitIsPlayer("target") and UnitName("target")
    if target and target ~= myName then items[#items + 1] = { text = "Whisper " .. target, func = To("whisper", target) } end
    if not ns.Menu(owner, title, items) then ns.Campaign.Send({ line }, "guild") end
end

-- The game's red push button, where Campaigns has it.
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

-- A heading as the mocks have it: the kicker above (Friz capitals, faded),
-- the title in the book's heading face with its ornament, and the crest to
-- its left when given.
local Head = {}
Head.__index = Head
function BG.Head(parent, cx, y, crest)
    local h = setmetatable({ cx = cx, y = y }, Head)
    h.kick = Book.Caps(parent, "friz", 11, FADED, { track = 1.0 })
    h.title = Book.TitleCaps(parent, 25)
    Book.Ornament(parent, cx, y + 13, 110)
    if crest then h.crest = BG.Crest(parent) end
    return h
end
function Head:Set(title, kick, side)
    local w = self.title:Set(title, self.cx, self.y, "m")
    for _, l in ipairs(self.kick.letters) do l:Hide() end
    if kick then self.kick:Set(kick:upper(), self.cx, self.y - 30, "m") end
    if self.crest then BG.SetCrest(self.crest, side, self.cx - w / 2 - 20, self.y - 8, 22) end
end

---------------------------------------------------------------------------
-- Spread 1: The Record | The Fields (r6_first_spread.png)
---------------------------------------------------------------------------

local G1 = {
    head = 128, won = { 96, 154, 496, 288 }, wonShow = 4,
    x0 = 106, x1 = 486, nameX = 110, noteX = 210, step = 21,
    emblem = { 296, 465 },
    cards = { top = 158, bottom = 636, gap = 8, x0 = 606, x1 = 996 },
}
BG.G1 = G1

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
    P1 = { art = {}, cards = {}, acq = {}, notes = {} }
    BG.P1 = P1
    P1.emblem = Book.Emblem(L, "blades")
    P1.head = BG.Head(L, CX, G1.head)
    P1.won = BG.WonBox(L, G1.won, G1.wonShow)
    P1.acqSub, P1.noteSub, P1.lauSub = LG.Sub(L), LG.Sub(L), LG.Sub(L)
    for i = 1, 3 do
        P1.acq[i] = { name = Book.Bold(Str(L, "friz", 13, INK)), what = Str(L, "gari", 14, FADED), line = Str(L, "friz", 13, INK) }
        local hot = LG.Hot(L, nil, function(self) if self.m then BG.OpenMatch(self.m) end end)
        P1.notes[i] = { hot = hot, label = Book.Bold(Str(L, "friz", 13, INK)), line = Str(L, "gari", 14, INK) }
    end
    P1.acqNone = Str(L, "gari", 14, FADED)
    P1.noteNone = Str(L, "gari", 14, FADED)
    P1.medal = BG.Medal(L)
    P1.laurel = Str(L, "friz", 13, INK)

    P1.fields = BG.Head(R, RCX, G1.head)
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
        if self.key then Book.Color(self.c.name, RUBRIC) self.c.card:Lift(true) end
    end)
    hot:SetScript("OnLeave", function(self)
        if self.key then Book.Color(self.c.name, INK) self.c.card:Lift(false) end
    end)
    local under = CreateFrame("Frame", nil, R)
    under:SetAllPoints(R)
    under:SetFrameLevel(math.max(0, R:GetFrameLevel() - 1))
    c = { hot = hot, frame = Book.Frame(R), card = BG.Raised(under), name = Book.Bold(Str(R, "friz", 16, INK)), wl = Str(R, "friz", 13, FADED),
        latest = Str(R, "friz", 13, INK), tag = Str(R, "gari", 13, FADED), count = Str(R, "friz", 13, RUBRIC),
        soon = Str(R, "gari", 15, BG.DIM), rep = Str(R, "friz", 12, FADED), bar = BG.StandBar(R),
        go = Book.Bold(Str(R, "friz", 16, RUBRIC)), medal = BG.Medal(R), well = Book.Solid(R, "BORDER", FADED, 0.1) }
    hot.c = c
    P1.cards[i] = c
    return c
end

local function LayCard(c, f, y0, ch, ti)
    local g = G1.cards
    local y1 = y0 + ch
    local open = f.live
    -- a page you can open sits on the paper; one to come is printed into it
    if open then
        c.frame:SetShown(false)
        c.card:Set(g.x0, y0, g.x1, y1)
    else
        c.card:SetShown(false)
        c.frame:Set(g.x0, y0, g.x1, y1)
    end
    local dim = not open
    local t = f.key ~= "guild" and Stats.Total(f.key) or nil
    -- the thumbnail: the battleground's map, printed (faint for one to come)
    local tx0, ty0, tx1, ty1 = 618, y0 + 10, 686, y1 - 10
    Book.Box(c.well, tx0, ty0, tx1, ty1)
    c.well:Show()
    local before = ti
    if f.map then
        ti = Book.WorldPrint(Thumb, ti, { 0.2, 0.12, 0.8, 0.88 }, tx0, ty0, tx1 - tx0, ty1 - ty0, P1.artFrame,
            { map = f.map, frac = true, lighten = dim and 0.55 or 0 })
    end
    for k = before, ti - 1 do if P1.art[k] then P1.art[k]:SetAlpha(dim and 0.55 or 1) end end
    local x = 698
    Set(c.name, f.name)
    Book.Color(c.name, dim and BG.DIM or INK)
    Put(c.name, x, y0 + 26, "l")
    LG.Show(c.name, true)
    c.hot.key = open and f.key or nil
    c.hot:EnableMouse(open and true or false)
    Book.Box(c.hot, g.x0, y0, g.x1, y1)
    c.hot:Show()
    LG.Show(c.go, open and true or false)
    if open then
        Set(c.go, ">")
        Put(c.go, 984, y0 + ch / 2 + 6, "r")
    end
    local n = t and t.n or 0
    local rep = f.rep and Battle.Rep(f.key)
    -- the foot: the faction and its standing (a battleground to come too)
    if f.key == "guild" then
        c.rep:Hide() c.bar:Hide()
    elseif rep and rep.name then
        Set(c.rep, rep.name .. " \194\183 " .. Stats.StandingName(rep.reaction))
        Book.Color(c.rep, dim and BG.DIM or FADED)
        Put(c.rep, x, y1 - 12, "l")
        c.rep:Show()
        local share = (rep.hi > rep.lo) and (rep.cur - rep.lo) / (rep.hi - rep.lo) or 1
        c.bar:Set(878, 972, y1 - 19, share, 5, dim)
    else
        Set(c.rep, (Battle.RepName(f.key) or "its faction") .. " \194\183 not met")
        Book.Color(c.rep, BG.DIM)
        Put(c.rep, x, y1 - 12, "l")
        c.rep:Show()
        c.bar:Hide()
    end
    if open and n > 0 then
        c.soon:Hide()
        Set(c.wl, ("%d won \194\183 %d lost"):format(t.w, t.l))
        Put(c.wl, 972, y0 + 26, "r")
        c.wl:Show()
        local earned = Laurels.Earned(f.key)
        local latest
        for _, e in ipairs(earned) do if not latest or (e.e.last or 0) > (latest.e.last or 0) then latest = e end end
        if latest then
            c.medal:Set(latest.l.bg == "*" and "*" or f.key, latest.tier, x + 10, y0 + 47, 8)
            Set(c.latest, latest.l.name)
            Put(c.latest, x + 26, y0 + 52, "l")
            c.latest:Show()
            Set(c.tag, "\194\183 latest")
            Put(c.tag, x + 32 + Wpx(c.latest), y0 + 52, "l")
            c.tag:Show()
            Set(c.count, Plural(#earned, "laurel", "laurels"))
            Put(c.count, 972, y0 + 52, "r")
            c.count:Show()
        else
            c.medal:Hide() c.latest:Hide() c.tag:Hide() c.count:Hide()
        end
    else
        c.wl:Hide() c.medal:Hide() c.latest:Hide() c.tag:Hide() c.count:Hide()
        local text
        if open then text = "not yet fought"
        elseif f.key == "guild" then text = "coming in a later update"
        else text = n > 0 and ("coming in a later update \194\183 " .. Plural(n, "match", "matches") .. " kept")
            or "coming in a later update" end
        Set(c.soon, text)
        Book.Color(c.soon, open and FADED or BG.DIM)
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
        out[#out + 1] = { "Most blows", ("%s, %s: %d, %s"):format(BG.Day(blows.at), Short(blows.bg), blows.kb,
            (blows.d or 0) == 0 and "none fell" or Plural(blows.d, "fall", "falls")), blows }
    end
    return out
end

local function Render1(F)
    local all = Stats.All()
    local hours = math.floor(all.secs / 3600 + 0.5)
    local kick = all.n == 0 and "no match on record yet" or ("%s \194\183 won %d \194\183 lost %d \194\183 %s \194\183 since %s"):format(
        Plural(all.n, "match", "matches"), all.w, all.l, Plural(hours, "hour", "hours"), BG.Day(all.first))
    P1.head:Set("The Record", kick)
    P1.emblem:Set(G1.emblem[1], G1.emblem[2])
    P1.emblem:SetShown(true)
    local own, rows = Stats.WonWith(nil)
    P1.won:Set(own, rows)
    -- old acquaintances: enemies met in three matches, a grudge in rubric
    local y = G1.won[4] + 12
    P1.acqSub:Set("Old acquaintances", G1.x0, y + 8, G1.x1)
    y = y + 32
    local acq = Stats.Acquaintances(3)
    for i, r in ipairs(P1.acq) do
        local e = acq[i]
        if e then
            local name = (ns.DisplayName and ns.DisplayName(e.n)) or e.n
            local grudge = ns.Grudge and ns.Grudge.Get and ns.Grudge.Get(e.n)
            Set(r.name, name)
            Book.Color(r.name, grudge and RUBRIC or INK)
            Put(r.name, G1.nameX, y, "l")
            LG.Show(r.name, true)
            local cls = e.c and ((LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[e.c]) or e.c) or ""
            Set(r.what, cls:lower() .. (grudge and " \194\183 grudge" or ""))
            Book.Color(r.what, grudge and RUBRIC or FADED)
            Put(r.what, G1.nameX + Wpx(r.name) + 6, y, "l")
            r.what:Show()
            Set(r.line, i == 1 and ("met in %d \194\183 your side won %d"):format(e.met, e.won) or ("met in %d \194\183 won %d"):format(e.met, e.won))
            Put(r.line, G1.x1, y, "r")
            r.line:Show()
            y = y + G1.step
        else
            LG.Show(r.name, false) r.what:Hide() r.line:Hide()
        end
    end
    P1.acqNone:SetShown(#acq == 0)
    if #acq == 0 then
        Set(P1.acqNone, "Enemies you meet in three matches are written here.")
        Put(P1.acqNone, G1.nameX, y, "l")
        y = y + G1.step
    end
    -- matches of note
    P1.noteSub:Set("Matches of note", G1.x0, y + 8, G1.x1)
    y = y + 32
    local notes = Notes()
    for i, r in ipairs(P1.notes) do
        local e = notes[i]
        if e then
            Set(r.label, e[1])
            Put(r.label, G1.nameX, y, "l")
            LG.Show(r.label, true)
            Set(r.line, e[2])
            Put(r.line, G1.noteX, y, "l")
            r.line:Show()
            local m = e[3]
            r.hot.m = m and Battle.BY[m.bg] and Battle.BY[m.bg].live and m or nil
            Book.Box(r.hot, G1.x0, y - 16, G1.x1, y + 5)
            r.hot:SetShown(r.hot.m ~= nil)
            y = y + G1.step
        else
            LG.Show(r.label, false) r.line:Hide() r.hot:Hide()
        end
    end
    P1.noteNone:SetShown(#notes == 0)
    if #notes == 0 then
        Set(P1.noteNone, "The longest match, the best day and the most blows, once fought.")
        Put(P1.noteNone, G1.nameX, y, "l")
        y = y + G1.step
    end
    -- laurels
    P1.lauSub:Set("Laurels", G1.x0, y + 8, G1.x1)
    y = y + 34
    local n, latest = Laurels.Summary()
    if latest then
        P1.medal:Set(latest.l.bg == "*" and "*" or latest.bg, Laurels.Tier(latest.l, latest.e.step), 124, y - 4, 12)
        Set(P1.laurel, ("%d earned \194\183 latest %s, %s"):format(n, latest.l.name, BG.Day(latest.e.last)))
        Book.Color(P1.laurel, INK)
        Put(P1.laurel, 152, y + 1, "l")
    else
        P1.medal:Hide()
        Set(P1.laurel, "Laurels are earned in battle.")
        Book.Color(P1.laurel, FADED)
        Put(P1.laurel, G1.nameX, y + 1, "l")
    end
    P1.laurel:Show()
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

local function SetAll(on)
    if state.all == on then return end
    state.all = on
    UISound(on and "IG_MAINMENU_OPTION_CHECKBOX_ON" or "IG_MAINMENU_OPTION_CHECKBOX_OFF", 856)
    Chron.Render()
end
BG.SetAll = SetAll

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
    P.toggle = ft:Switch(function(i) SetAll(i == 2) end, { nil, function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        LG.Tip("All characters")
        LG.Tip("Every character's battles added together. Standing stays this character's.", 0.8, 0.8, 0.8, true)
        GameTooltip:Show()
    end })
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
    Stats.all = state.all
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
    P.toggle:Set({ BG.Me(), "All characters" }, state.all and 2 or 1)
    -- All characters with one character's battles: say so, as the Ledger does
    local who = Stats.Fighters()
    local only = state.all and #who <= 1
    P.only:SetShown(only)
    if only then
        local name = who[1] and (((ns.DisplayName and ns.DisplayName(who[1])) or who[1]):match("^[^%s%-]+")) or BG.Me()
        Set(P.only, "Only " .. name .. " has fought since 3.9.")
        Put(P.only, RCX, 664, "m")
    end
    P.foot:Lay()
end
BG.Render = Render

Chron.pages.battlegrounds = {
    Build = Build,
    Render = Render,
    Open = function() if Battle.Store then Battle.Store() end end,
}

function BG.Frames() return P end
