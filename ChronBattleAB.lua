-- Warpath: the Battlegrounds tab's Arathi Basin spread (3.9.0)
-- Built to the round 6 mock-up r6_AB_won_lens.png (wireframes6.py
-- ab_spread("a")):
--   left: the kicker over the heading, the crest beside it; the basin's own
--   map printed sepia as a plate (408 x 210) with the five bases as banner
--   marks, each name above in italic and its figure under it; the lens
--   (Settings' plaques: Taken, Saved, Deaths, Won) from ten matches, two
--   figures a base before; the "won with" box (your rate, the three
--   strongest, the rest scrolling); the laurels as one strip of
--   medallions with names; the standing in three lines.
--   right: Share; every kept match in a framed sheet, rows that earned a
--   laurel banded, the laurel's medallion and name at the row's end.
-- Per-base figures are counts per base, never positions (data note,
-- section 11): nothing here is a pin, a haze or an area by another name.
local ADDON, ns = ...
local Book, LG, BG = ns.Book, ns.ChronLedger, ns.ChronBattle
local Battle, Stats, Laurels = ns.Battle, ns.BattleStats, ns.Laurels
local Put, Set, Str, Wpx = Book.Put, Book.Set, Book.Str, Book.Wpx
local INK, FADED, RUBRIC = Book.INK, Book.FADED, Book.RUBRIC
local CX, RCX = LG.G.CX, LG.G.RCX

local KEY = "AB"

local G = {
    head = 124,
    -- the plate and the map's fractions it shows (the basin's five bases
    -- inside it, with room for a name above and a figure below each)
    plate = { x0 = 92, y0 = 142, x1 = 500, y1 = 352, crop = { 0.185, 0.215, 0.765, 0.662 } },
    lens = { x = 150, y = 358 },
    won = { 96, 386, 496, 498 },
    shelf = { x0 = 106, y = 520, xs = { 30, 128, 222, 316 } },
    rep = { x0 = 106, x1 = 486, y = 604 },
    -- right: the matches
    sheet = { 596, 156, 1006, 640 },
    col = { date = 606, res = 652, len = 708, kbd = 760, bases = 820 },
    first = 202, step = 28,
}
BG.ABGEO = G

local LENS = { { "t", "Taken" }, { "s", "Saved" }, { "f", "Deaths" }, { "w", "Won" } }
local lens = "t"

local P

local function Art(i, blend)
    local t = P.art[i]
    if not t then t = P.map:CreateTexture(nil, "ARTWORK", nil, 1) P.art[i] = t end
    t:SetBlendMode(blend)
    t:SetDesaturated(false)
    t:SetVertexColor(1, 1, 1, 1)
    t:Show()
    return t
end

-- map fraction -> plate px
local function At(x, y)
    local p, c = G.plate, G.plate.crop
    return p.x0 + (x - c[1]) / (c[3] - c[1]) * (p.x1 - p.x0), p.y0 + (y - c[2]) / (c[4] - c[2]) * (p.y1 - p.y0)
end
BG.ABAt = At

---------------------------------------------------------------------------
-- Build
---------------------------------------------------------------------------

-- A base's banner mark (wireframes5 base_mark): a square stood on its
-- corner, paper with an ink edge and a rubric heart, each turned a little
-- (set by hand, never stamped).
local TURN = { ST = 0.08, GM = -0.06, BS = 0.03, LM = -0.1, FA = 0.05 }
-- Where each base's name goes: above its mark (the mocks'), except the
-- Lumber Mill's, set to its left, clear of the Blacksmith's figure below
-- it on the real map (Claude's call).
local NAME_AT = { LM = { -12, 5, "r" } }
local function Mark(parent, x, y, turn)
    local m = {}
    for i, spec in ipairs({ { INK, 10 }, { { 236, 216, 176 }, 9 }, { RUBRIC, 5 } }) do
        local t = Book.Solid(parent, "OVERLAY", spec[1], 1, i)
        local s = spec[2] * math.sqrt(2) / 1.2
        t:SetSize(s, s)
        t:ClearAllPoints()
        t:SetPoint("CENTER", parent, "TOPLEFT", Book.X(x), Book.Y(y))
        pcall(t.SetRotation, t, math.pi / 4 + turn)
        m[i] = t
    end
    return m
end

-- A small headstone for the Deaths lens: a rounded top over a block.
local function Grave(parent)
    return { top = LG.Disc(parent, FADED, 0.9, "OVERLAY", 1), body = Book.Solid(parent, "OVERLAY", FADED, 0.9, 1) }
end
local function SetGrave(g, x, y)
    LG.SetDisc(g.top, x, y - 7, 3)
    Book.Box(g.body, x - 3, y - 7, x + 3, y)
    g.top:Show() g.body:Show()
end

local function BuildLeft(L)
    P.head = BG.Head(L, CX, G.head, true)
    P.map = CreateFrame("Frame", nil, L)
    P.map:SetAllPoints(L)
    P.marks = CreateFrame("Frame", nil, L)
    P.marks:SetAllPoints(L)
    P.marks:SetFrameLevel(P.map:GetFrameLevel() + 2)
    P.bases = {}
    for _, p in ipairs(Battle.PLACES[KEY]) do
        local x, y = At(p.x, p.y)
        P.bases[p.key] = {
            mark = Mark(P.marks, x, y, TURN[p.key] or 0),
            ring = LG.Ring(P.marks, 28, "OVERLAY"),
            name = Str(P.marks, "gari", 15, INK, "OVERLAY"),
            fig = Book.Bold(Str(P.marks, "garb", 18, RUBRIC, "OVERLAY")),
            word = Str(P.marks, "friz", 11, FADED, "OVERLAY"),
            fell = Str(P.marks, "friz", 11, FADED, "OVERLAY"),
            grave = Grave(P.marks),
            x = x, y = y, p = p,
        }
    end
    P.foot = Str(P.marks, "friz", 12, INK, "OVERLAY")
    P.show = Str(L, "gari", 15, FADED)
    P.lens = {}
    for i, l in ipairs(LENS) do
        local b = ns.Plaque.New(L, ns.Plaque.G, l[1], l[2])
        b:SetScript("OnClick", function(self)
            if lens == self.value then self:SetChecked(true) self:Paint(self) return end
            lens = self.value
            ns.UISound("IG_MAINMENU_OPTION_CHECKBOX_ON", 856)
            ns.Chron.Render()
        end)
        P.lens[i] = b
    end
    P.won = BG.WonBox(L, G.won, 3)
    P.shelfHead = LG.Head(L, 10, FADED)
    P.medals, P.medalNames, P.medalHot = {}, {}, {}
    for i = 1, 4 do
        P.medals[i] = BG.Medal(L)
        P.medalNames[i] = Str(L, "friz", 11, INK)
        P.medalHot[i] = LG.Hot(L, function(self)
            local e = self.e
            if not e then return false end
            LG.Tip(e.l.name .. (e.step and e.l.steps and (" " .. Book.Roman(e.step):upper()) or ""), 1, 0.82, 0)
            local goal = e.l.steps and e.l.steps[e.step or 1]
            LG.Tip(e.l.rule .. (goal and (": " .. goal) or "") .. ".", 0.9, 0.9, 0.9, true)
            if e.reach then LG.Tip(("%d of %d"):format(e.v, e.goal), 0.8, 0.8, 0.8)
            else LG.Tip(("Earned %s, the latest %s"):format(e.e.n > 1 and LG.Times(e.e.n) or "once", BG.Day(e.e.last)), 0.8, 0.8, 0.8) end
        end)
    end
    P.shelfNone = Str(L, "gari", 14, FADED)
    P.repCrest = BG.Crest(L)
    P.repName = Book.Bold(Str(L, "friz", 13, RUBRIC))
    P.repStand = Str(L, "friz", 12, FADED)
    P.repBar = BG.StandBar(L)
    P.repEst = Str(L, "friz", 12, FADED)
end

local function BuildRight(R)
    P.mhead = BG.Head(R, RCX, G.head + 2)
    P.share = BG.ShareButton(R, function(self)
        local m = P.chosen
        if m then BG.ShareMenu(self, "Share this match", BG.MatchLine(m))
        else BG.ShareMenu(self, "Share Arathi Basin", BG.FieldLine(KEY)) end
    end, function() return P.chosen and "Share this match" or "Share Arathi Basin" end)
    local s = G.sheet
    P.win = { s[1] + 4, s[2] + 28, s[3] - 16, s[4] - 4 }
    P.sheet = Book.Sheet(R, s, P.win, { s[3] - 10, s[2] + 8, s[4] - 8 })
    P.sheet.step = G.step
    P.heads = {}
    for i = 1, 6 do P.heads[i] = LG.Head(R, 10, FADED) end
    local ch = P.sheet.child
    P.o = { ch, P.win[1], P.win[2] }
    P.rows = {}
    P.none = Str(ch, "gari", 15, FADED)
end

local function Build(F)
    P = { art = {} }
    BG.PAB = P
    BuildLeft(F.L)
    BuildRight(F.R)
end

---------------------------------------------------------------------------
-- The plate
---------------------------------------------------------------------------

-- Your win rate in matches where you took a base: { won, n } per base.
local function WonAt(matches)
    local out = {}
    for _, m in ipairs(matches) do
        if (m.res == "won" or m.res == "lost") and m.place then
            for k, Q in pairs(m.place) do
                if Q.t > 0 then
                    local e = out[k] or { won = 0, n = 0 }
                    out[k] = e
                    e.n = e.n + 1
                    if m.res == "won" then e.won = e.won + 1 end
                end
            end
        end
    end
    return out
end

local function LayPlate(t, matches, own)
    local p = G.plate
    local i = Book.WorldPrint(Art, 1, p.crop, p.x0, p.y0, p.x1 - p.x0, p.y1 - p.y0, P.map, { map = 1461, frac = true })
    for k = i, #P.art do P.art[k]:Hide() end
    local n = t and t.n or 0
    local useLens = n >= Stats.MIN
    local mode = useLens and lens or "two"
    local won = WonAt(matches)
    -- the base you spend most time at: a gilt ring round its mark
    local most, mostSecs = nil, 0
    for k, T in pairs(t and t.place or {}) do if (T.secs or 0) > mostSecs then most, mostSecs = k, T.secs end end
    local sums = { t = 0, s = 0, f = 0 }
    for key, b in pairs(P.bases) do
        local T = t and t.place[key] or {}
        for k in pairs(sums) do sums[k] = sums[k] + (T[k] or 0) end
        Set(b.name, b.p.name)
        local na = NAME_AT[key]
        if na then Put(b.name, b.x + na[1], b.y + na[2], na[3]) else Put(b.name, b.x, b.y - 15, "m") end
        b.name:Show()
        LG.Show(b.fig, false) b.word:Hide() b.fell:Hide() b.grave.top:Hide() b.grave.body:Hide()
        local fy = b.y + 28
        if n == 0 then
            -- before any match: the names alone
        elseif mode == "two" then
            Set(b.fig, (T.t or 0) .. " \194\183 " .. (T.s or 0))
            Book.Color(b.fig, RUBRIC)
            Put(b.fig, b.x, b.y + 27, "m")
            LG.Show(b.fig, true)
            SetGrave(b.grave, b.x - 10, b.y + 45)
            Set(b.fell, "fell " .. (T.f or 0))
            Put(b.fell, b.x - 3, b.y + 45, "l")
            b.fell:Show()
        elseif mode == "w" then
            local e = won[key]
            if e and e.n >= Stats.MIN then
                local r = e.won / e.n
                Set(b.fig, BG.Pct(r))
                Book.Color(b.fig, r >= (own.rate or 0) and RUBRIC or INK)
                Set(b.word, "of " .. e.n)
            else
                Set(b.fig, "\226\128\147")
                Book.Color(b.fig, FADED)
                Set(b.word, (e and e.n or 0) .. " so far")
            end
            Put(b.fig, b.x, fy, "m")
            LG.Show(b.fig, true)
            Put(b.word, b.x + Wpx(b.fig) / 2 + 3, fy, "l")
            b.word:Show()
        elseif mode == "f" then
            Set(b.fig, tostring(T.f or 0))
            Book.Color(b.fig, INK)
            Put(b.fig, b.x + 4, fy, "m")
            LG.Show(b.fig, true)
            SetGrave(b.grave, b.x + 4 - Wpx(b.fig) / 2 - 7, fy - 2)
        else
            local v = T[mode] or 0
            Set(b.fig, tostring(v))
            Book.Color(b.fig, RUBRIC)
            Put(b.fig, b.x, fy, "m")
            LG.Show(b.fig, true)
            Set(b.word, mode == "t" and "taken" or "saved")
            Put(b.word, b.x + Wpx(b.fig) / 2 + 3, fy, "l")
            b.word:Show()
        end
        b.ring:SetShown(key == most)
        if key == most then b.ring:Set(b.x, b.y, 13, Book.GILT, 0.95, 1.6) end
    end
    -- the plate's foot
    local un = t and t.unplaced or 0
    local unText = un > 0 and ("  (" .. un .. " unplaced)") or ""
    local text, align
    if n == 0 then
        text, align = "your figures are written in after your first match", "r"
    elseif mode == "two" then
        text, align = ("taken \194\183 saved  %d \194\183 %d%s"):format(sums.t, sums.s, unText), "l"
    elseif mode == "w" then
        text, align = ("won, in matches where you took it \194\183 your rate %s"):format(BG.Pct(own.rate)), "r"
    elseif mode == "f" then
        text, align = ("%d deaths, at the base you stood in"):format(sums.f), "r"
    else
        text, align = ("%d %s, all matches%s"):format(sums[mode], mode == "t" and "taken" or "saved",
            mode == "t" and unText or ""), "r"
    end
    Set(P.foot, text)
    Put(P.foot, align == "l" and p.x0 + 10 or p.x1 - 10, p.y1 - 9, align)
    P.foot:Show()
    -- the lens: Settings' plaques, from ten matches
    P.show:SetShown(useLens)
    for _, b in ipairs(P.lens) do b:SetShown(useLens) end
    if useLens then
        Set(P.show, "Show")
        local h = ns.Plaque.G.h
        Put(P.show, G.lens.x, G.lens.y + h - 6, "l")
        for _, b in ipairs(P.lens) do b:SetChecked(b.value == lens) end
        ns.Plaque.Lay(P.lens, ns.Plaque.G, G.lens.x + Wpx(P.show) + 8, CX + 200, G.lens.y + h - 5)
        for _, b in ipairs(P.lens) do b:Paint(b) end
    end
end

---------------------------------------------------------------------------
-- The laurels strip and the standing
---------------------------------------------------------------------------

-- Up to four medallions, biggest first, each a little off the line (set by
-- hand, never an even row), its name under it. If fewer than four are
-- earned, the next one in reach, faint, with its progress.
local OFF = { { -2, -1 }, { 2, 1 }, { -1, -1 }, { 3, 1 } }
local function LayShelf()
    local s = G.shelf
    local earned = Laurels.Earned(KEY)
    local total = 0
    for _, e in ipairs(earned) do total = total + (e.e.n or 1) end
    P.shelfHead:Set(("LAURELS \194\183 %d EARNED"):format(total), s.x0, s.y, "l")
    local list = {}
    for i = 1, math.min(4, #earned) do list[i] = earned[i] end
    local nx = #list < 4 and Laurels.Next(KEY)
    if nx then
        list[#list + 1] = { l = nx.l, reach = true, v = nx.v, goal = nx.goal, step = nx.step + 1,
            tier = Laurels.Tier(nx.l, nx.step + 1) }
    end
    for i = 1, 4 do
        local e, m, nm, hot = list[i], P.medals[i], P.medalNames[i], P.medalHot[i]
        if e then
            local cx, cy = s.x0 + s.xs[i] + OFF[i][1], s.y + 28 + OFF[i][2]
            local r = ({ rare = 15, uncommon = 12, common = 10 })[e.tier] or 10
            m:Set(e.l.bg == "*" and "*" or KEY, e.tier, cx, cy, r, { count = e.e and e.e.n, reach = e.reach,
                progress = e.reach and (e.v / e.goal) or nil })
            local name = e.l.name .. (e.l.steps and e.step and (" " .. Book.Roman(e.step):upper()) or "")
            Set(nm, name)
            Book.Color(nm, e.reach and BG.DIM or INK)
            Put(nm, cx, s.y + 60, "m")
            nm:Show()
            hot.e = e
            Book.Box(hot, cx - 40, cy - r - 4, cx + 40, s.y + 64)
            hot:Show()
        else
            m:Hide() nm:Hide() hot:Hide()
        end
    end
    P.shelfNone:SetShown(#list == 0)
    if #list == 0 then
        Set(P.shelfNone, "Laurels are earned in battle.")
        Put(P.shelfNone, CX, s.y + 32, "m")
    end
end

local function LayRep()
    local r = Stats.RepEstimate(KEY)
    local rep = r.rep
    local g = G.rep
    BG.SetCrest(P.repCrest, ns.faction, g.x0 + 8, g.y - 5, 16)
    if not rep then
        Set(P.repName, "Your side's faction here")
        Put(P.repName, g.x0 + 22, g.y, "l")
        LG.Show(P.repName, true)
        Set(P.repStand, "not yet met")
        Put(P.repStand, g.x1, g.y, "r")
        P.repStand:Show()
        P.repBar:Hide() P.repEst:Hide()
        return
    end
    Set(P.repName, rep.name or "")
    Put(P.repName, g.x0 + 22, g.y, "l")
    LG.Show(P.repName, true)
    local stand = Stats.StandingName(rep.reaction)
    local ex = r.est == "exalted"
    Set(P.repStand, ex and stand or ("%s \194\183 %s / %s"):format(stand, LG.Comma(rep.cur - rep.lo), LG.Comma(rep.hi - rep.lo)))
    Put(P.repStand, g.x1, g.y, "r")
    P.repStand:Show()
    P.repBar:Set(g.x0, g.x1, g.y + 7, ex and 1 or ((rep.hi > rep.lo) and (rep.cur - rep.lo) / (rep.hi - rep.lo) or 1), 6)
    local nextName = Stats.StandingName((rep.reaction or 4) + 1)
    local est = r.est
    local text
    if ex then text = "Exalted: there is no higher standing"
    elseif est == "few" then text = "an estimate of the matches to " .. nextName .. " after 3 matches"
    elseif est == "none" then text = "your recent matches here gave no reputation"
    elseif type(est) == "table" then
        text = est.only and ("about %d matches to %s if you keep %s"):format(est.n, nextName, est.only)
            or ("about %d matches to %s"):format(est.n, nextName)
    end
    P.repEst:SetShown(text ~= nil)
    if text then
        Set(P.repEst, text)
        Put(P.repEst, g.x0, g.y + 29, "l")
    end
end

---------------------------------------------------------------------------
-- The matches
---------------------------------------------------------------------------

local function Row(i)
    local r = P.rows[i]
    if r then return r end
    local ch, ox, oy = P.o[1], P.o[2], P.o[3]
    local f = LG.Hot(ch, nil, function(self)
        if not self.m then return end
        P.chosen = (P.chosen == self.m) and nil or self.m
        BG.state.pick[KEY] = P.chosen and P.chosen.at or nil
        ns.Chron.Render()
    end)
    r = { frame = f, band = Book.Solid(f, "BACKGROUND", BG.BAND, 0.55), pick = Book.Solid(f, "BACKGROUND", BG.PICK, 1, 1),
        edge = Book.Solid(f, "BORDER", RUBRIC, 0.8), rule = Book.Solid(f, "BORDER", BG.LINE, 1),
        date = Str(f, "friz", 13, INK), res = Str(f, "friz", 13, INK), resB = Book.Bold(Str(f, "friz", 13, RUBRIC)),
        len = Str(f, "friz", 13, INK), kbd = Str(f, "friz", 13, INK), bases = Str(f, "friz", 13, INK),
        lname = Str(f, "friz", 11, RUBRIC), medal = BG.Medal(f, ch, ox, oy) }
    P.rows[i] = r
    return r
end

local function LayMatches(matches)
    local ch, ox, oy = P.o[1], P.o[2], P.o[3]
    local c, s = G.col, G.sheet
    local x1 = s[3]
    local heads = { { "DATE", c.date, "l" }, { "RESULT", c.res, "l" }, { "LENGTH", c.len, "l" }, { "KB / D", c.kbd, "l" },
        { "BASES", c.bases, "l" }, { "LAUREL", x1 - 18, "r" } }
    for i, h in ipairs(heads) do P.heads[i]:Set(h[1], h[2], s[2] + 18, h[3]) end
    local sheet = P.sheet
    sheet:Clear()
    local pickAt = BG.state.pick[KEY]
    P.chosen = nil
    local y = G.first
    local laurelMap = Stats.LaurelMap()
    for i, m in ipairs(matches) do
        local r = Row(i)
        if pickAt and m.at == pickAt then P.chosen = m end
        r.frame.m = m
        Set(r.date, BG.Day(m.at))
        Put(r.date, c.date, y, "l", ch, ox, oy)
        local won = m.res == "won"
        LG.Show(r.resB, won)
        r.res:SetShown(not won)
        if won then
            Set(r.resB, "Won")
            Put(r.resB, c.res, y, "l", ch, ox, oy)
        else
            Set(r.res, BG.Res(m))
            Book.Color(r.res, m.res == "left" and FADED or INK)
            Put(r.res, c.res, y, "l", ch, ox, oy)
        end
        Set(r.len, BG.Mins(m.len) or "\226\128\147")
        Put(r.len, c.len, y, "l", ch, ox, oy)
        Set(r.kbd, m.kb and (m.kb .. " / " .. (m.d or 0)) or "\226\128\147")
        Put(r.kbd, c.kbd, y, "l", ch, ox, oy)
        local a, d = m.cols and m.cols[Battle.ASSAULTED], m.cols and m.cols[Battle.DEFENDED]
        Set(r.bases, a and (a .. " / " .. (d or 0)) or "\226\128\147")
        Put(r.bases, c.bases, y, "l", ch, ox, oy)
        for _, fs in ipairs({ r.date, r.len, r.kbd, r.bases }) do fs:Show() end
        local lk = m.laurels and m.laurels[1]
        local l = lk and Laurels.BY[lk]
        r.band:SetShown(l ~= nil)
        if l then
            local e = laurelMap[KEY .. ":" .. lk]
            local tier = Laurels.Tier(l, e and e.step)
            r.medal:Set(l.bg == "*" and "*" or KEY, tier, x1 - 30, y - 5, 7)
            Set(r.lname, l.name)
            Book.Color(r.lname, tier ~= "common" and RUBRIC or INK)
            Put(r.lname, x1 - 50, y, "r", ch, ox, oy)
            r.lname:Show()
            Book.Box(r.band, s[1] + 2, y - 18, x1 - 14, y + 9, ch, ox, oy)
        else
            r.medal:Hide()
            r.lname:Hide()
        end
        Book.Box(r.rule, s[1] + 8, y + 9, x1 - 16, y + 10, ch, ox, oy)
        r.rule:Show()
        Book.Box(r.pick, s[1] + 2, y - 18, x1 - 14, y + 9, ch, ox, oy)
        Book.Box(r.edge, s[1] + 2, y + 8, x1 - 14, y + 9, ch, ox, oy)
        Book.Box(r.frame, s[1] + 2, y - 18, x1 - 14, y + 9, ch, ox, oy)
        sheet:Add(r.frame, y - 18 - oy, y + 9 - oy)
        r.frame:Show()
        y = y + G.step
    end
    for i = #matches + 1, #P.rows do P.rows[i].frame:Hide() end
    for i, m in ipairs(matches) do
        local r = P.rows[i]
        local on = m == P.chosen
        r.pick:SetShown(on)
        r.edge:SetShown(on)
    end
    P.none:SetShown(#matches == 0)
    if #matches == 0 then
        Set(P.none, "No match here yet. Each is written in when it ends.")
        Put(P.none, RCX, G.first + 10, "m", ch, ox, oy)
    end
    sheet:SetContent(#matches > 0 and (y - G.step + 12 - oy) or 0)
end

---------------------------------------------------------------------------
-- Render
---------------------------------------------------------------------------

local function Render(F)
    local t = Stats.Total(KEY)
    local matches = Stats.Matches(KEY)
    local kick
    if not t or (t.n or 0) == 0 then
        kick = "no match fought here yet"
    else
        kick = ("%s \194\183 won %d \194\183 lost %d \194\183 %s \194\183 %s"):format(BG.Plural(t.n, "match", "matches"),
            t.w, t.l, BG.Plural(t.kb, "killing blow", "killing blows"), BG.Plural(t.d, "death", "deaths"))
    end
    P.head:Set("Arathi Basin", kick, ns.faction)
    local own, rows = Stats.WonWith(KEY)
    LayPlate(t, matches, own)
    P.won:Set(own, rows)
    LayShelf()
    LayRep()
    P.mhead:Set("The Matches")
    LayMatches(matches)
end

BG.spreads[KEY] = { Build = Build, Render = Render }
