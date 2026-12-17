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
    -- inside it, with room for a name above each). The map is printed
    -- lighter than the world's (Joe, test11: "the map just looks noisy",
    -- the names "hard to read") and carries the names and marks alone: the
    -- figures moved to the bases table under it.
    plate = { x0 = 96, y0 = 150, x1 = 496, y1 = 322, crop = { 0.2, 0.225, 0.75, 0.66 }, lighten = 0.4 },
    -- the bases, one row each (Joe, test11: the "Show" tabs read as tabs
    -- dropped in the middle of the page; every lens is now a column)
    bases = { 96, 334, 496, 474, step = 20, first = 374 },
    bcol = { name = 106, time = 290, t = 342, s = 394, f = 438, w = 484 },
    -- fastest, average and longest match, at a glance (Joe, 2026-12-15)
    times = { y = 500, xs = { 169, 296, 423 } },
    won = { 96, 520, 496, 620 },
    -- right: Replay | The Matches | Share, the matches, the chosen one's
    -- figures, the laurels, the standing
    replay = Book.HeadCorner("left"),   -- Share's twin, as Campaigns (style guide 6d)
    sheet = { 596, 150, 1006, 334 },
    col = { date = 606, res = 654, len = 706, kbd = 764, dmg = 820, heal = 878 },
    first = 196, step = 28,
    one = { y = 364, rows = { 396, 424 }, xs = { 606, 736, 872 } },
    shelf = { x0 = 606, y = 458, xs = { 30, 128, 222, 316 } },
    rep = { x0 = 606, x1 = 996, y = 562 },
}
BG.ABGEO = G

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

-- A base's mark: the game's own map symbol for it (the landmark icons on
-- Arathi's map: Interface\Minimap\POIIcons; Joe, 2026-12-15: "the symbol
-- for blacksmith, the symbol for farm, instead of just a generic icon"), in
-- your side's held colour. The icon's place on the sheet comes from the
-- client (C_Minimap.GetPOITextureCoords) where it answers; else the old
-- 14-column, 18 px grid (Claude's call; to be checked in game).
-- Where each base's name goes: above its mark (the mocks'), except the
-- Lumber Mill's, set to its left, clear of the Blacksmith's figure below
-- it on the real map (Claude's call).
local NAME_AT = { LM = { -14, 5, "r" } }
-- And each base's figure: under its mark, except the Farm's, to its right,
-- clear of the plate's foot (Claude's call).
local FIG_AT = { FA = { 14, 6, "l" } }

local POI_FILE = "Interface\\Minimap\\POIIcons"
local function POICoords(index)
    if C_Minimap and C_Minimap.GetPOITextureCoords then
        local ok, a, b, c, d = pcall(C_Minimap.GetPOITextureCoords, index)
        if ok and type(a) == "number" and type(d) == "number" then return a, b, c, d end
    end
    local inc = 18 / 256
    local x, y = index % 14, math.floor(index / 14)
    return x * inc, (x + 1) * inc, y * inc, (y + 1) * inc
end
BG.POICoords = POICoords
local function Mark(parent)
    local t = parent:CreateTexture(nil, "OVERLAY", nil, 2)
    t:SetTexture(POI_FILE)
    return t
end
-- The mark is the base's neutral symbol printed in ink: a record of past
-- matches has no side holding the base (Joe, test11: "why are they all red
-- by default?" They were your side's held colour.)
local MARK_INK = { 0.42, 0.30, 0.17 }
local SEPIA = { 74, 46, 20 }        -- the print's darkest ink
local PAPER = { 218, 164, 90 }      -- the page's tone where the plate is printed
local function SetMark(t, key, x, y)
    local base = Battle.POI[KEY] and Battle.POI[KEY][key]
    if not base then t:Hide() return end
    t:SetTexCoord(POICoords(base))
    t:SetDesaturated(true)
    t:SetVertexColor(MARK_INK[1], MARK_INK[2], MARK_INK[3], 1)
    t.bart = "base mark"
    Book.Box(t, x - 10, y - 10, x + 10, y + 10)
    t:Show()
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
        P.bases[p.key] = {
            mark = Mark(P.marks),
            ring = LG.Ring(P.marks, 28, "OVERLAY"),
            -- the printed-map label (style guide 10a): italic in the print's
            -- sepia, cut through the road ink with a 5 px paper gap (Joe,
            -- test11: the names were hard to read over the map)
            name = Str(P.marks, "gari", 15, SEPIA, "OVERLAY"),
            gap = LG.Disc(P.marks, PAPER, 0.92, "ARTWORK", 1),
            p = p,
        }
    end
    -- the bases table: a sheet under the plate
    local b = G.bases
    P.bsheet = BG.RaisedSheet(L, { b[1], b[2], b[3], b[4] }, { b[1] + 4, b[2] + 28, b[3] - 4, b[4] - 4 },
        { b[3] - 10, b[2] + 8, b[4] - 8 })
    P.bheads = {}
    for i = 1, 6 do P.bheads[i] = LG.Head(P.bsheet.over, 10, FADED) end
    P.brows = {}
    for i, p in ipairs(Battle.PLACES[KEY]) do
        local f = P.bsheet.over
        local r = { name = Str(f, "friz", 13, INK), cells = {}, rule = Book.Solid(f, "ARTWORK", BG.LINE, BG.LINEA),
            band = Book.Solid(P.bsheet.over, "BACKGROUND", BG.BAND, BG.BANDA), key = p.key }
        for k = 1, 5 do r.cells[k] = Str(f, "friz", 13, INK) end
        r.most = Book.Bold(Str(f, "friz", 13, INK))
        P.brows[i] = r
    end
    P.times = {}
    for i = 1, 3 do P.times[i] = { label = LG.Head(L, 10, FADED), fig = Book.Bold(Str(L, "garb", 17, INK)) } end
    P.won = BG.WonBox(L, G.won, 3)
end

local function BuildRight(R)
    P.mhead = BG.Head(R, RCX, G.head + 2)
    P.share = BG.ShareButton(R, function(self)
        local m = P.chosen
        if m then BG.ShareMenu(self, "Share this match", BG.MatchLine(m))
        else BG.ShareMenu(self, "Share Arathi Basin", BG.FieldLine(KEY)) end
    end, function() return P.chosen and "Share this match" or "Share Arathi Basin" end)
    -- Replay, Share's twin at the left of the right page, as Campaigns has it
    -- (Joe, test11: "why isn't there a replay button on this page like there
    -- is for campaigns?"). It plays the chosen match's bases changing hands,
    -- both scores and where you fell; greyed, with the reason, when the
    -- match has no timeline (every match kept before the timeline recording).
    local rp = CreateFrame("Button", nil, R, "UIPanelButtonTemplate")
    Book.Box(rp, G.replay[1], G.replay[2], G.replay[3], G.replay[4])
    rp:SetText("Replay")
    if rp.SetMotionScriptsWhileDisabled then rp:SetMotionScriptsWhileDisabled(true) end
    rp:SetScript("OnClick", function() local m = P.shown if m and BG.PlayMatch then BG.PlayMatch(m) end end)
    rp:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine("Replay")
        GameTooltip:AddLine(self.why or "The match on the basin's map: the bases changing hands, both scores, and where you fell.",
            0.8, 0.8, 0.8, true)
        GameTooltip:Show()
    end)
    rp:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    P.replay = rp
    local s = G.sheet
    P.win = { s[1] + 4, s[2] + 28, s[3] - 16, s[4] - 4 }
    P.sheet = BG.RaisedSheet(R, s, P.win, { s[3] - 10, s[2] + 8, s[4] - 8 })
    P.sheet.step = G.step
    P.heads = {}
    for i = 1, 7 do P.heads[i] = LG.Head(P.sheet.over, 10, FADED) end
    local ch = P.sheet.child
    P.o = { ch, P.win[1], P.win[2] }
    P.rows = {}
    P.none = Str(ch, "gari", 15, FADED)
    -- the chosen match (the latest until you pick one): its own figures
    P.oneSub = LG.Sub(R)
    P.one = {}
    for i = 1, 6 do P.one[i] = { label = LG.Head(R, 10, FADED), fig = Book.Bold(Str(R, "garb", 17, INK)) } end
    P.oneNote = Str(R, "gari", 14, Book.FADED2)
    -- the laurels and the standing
    P.shelfHead = LG.Head(R, 10, FADED)
    P.medals, P.medalNames, P.medalHot = {}, {}, {}
    for i = 1, 4 do
        P.medals[i] = BG.Medal(R)
        P.medalNames[i] = Str(R, "friz", 11, INK)
        P.medalHot[i] = LG.Hot(R, function(self)
            local e = self.e
            if not e then return false end
            LG.Tip(e.l.name .. (e.step and e.l.steps and (" " .. Book.Roman(e.step):upper()) or ""), 1, 0.82, 0)
            local goal = e.l.steps and e.l.steps[e.step or 1]
            LG.Tip(e.l.rule .. (goal and (": " .. goal) or "") .. ".", 0.9, 0.9, 0.9, true)
            if e.reach then LG.Tip(("%d of %d"):format(e.v, e.goal), 0.8, 0.8, 0.8)
            else LG.Tip(("Earned %s, the latest %s"):format(e.e.n > 1 and LG.Times(e.e.n) or "once", BG.Day(e.e.last)), 0.8, 0.8, 0.8) end
        end)
    end
    P.shelfNone = Str(R, "gari", 14, FADED)
    P.repCrest = BG.Crest(R)
    P.repName = Book.Bold(Str(R, "friz", 13, RUBRIC))
    P.repStand = Str(R, "friz", 12, FADED)
    P.repBar = BG.StandBar(R)
    P.repEst = Str(R, "friz", 12, FADED)
end

local function Build(F)
    P = { art = {} }
    BG.PAB = P
    BuildLeft(F.L)
    BuildRight(F.R)
end

---------------------------------------------------------------------------
-- The plate and the bases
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

-- Where each base's name goes: above its mark, except the Lumber Mill's,
-- set to its left (the Blacksmith's mark sits above it on the real map).
local NAME_LEFT = { LM = true }

local function LayPlate(t)
    local p = G.plate
    local i = Book.WorldPrint(Art, 1, p.crop, p.x0, p.y0, p.x1 - p.x0, p.y1 - p.y0, P.map,
        { map = 1461, frac = true, lighten = p.lighten })
    for k = i, #P.art do P.art[k]:Hide() end
    -- the base you spent most time at: a gilt ring round its mark
    local most, mostSecs = nil, 0
    for k, T in pairs(t and t.place or {}) do if (T.secs or 0) > mostSecs then most, mostSecs = k, T.secs end end
    P.most = most
    for key, b in pairs(P.bases) do
        b.x, b.y = At(Battle.PlaceAt(KEY, key))
        SetMark(b.mark, key, b.x, b.y)
        Set(b.name, b.p.name)
        local w = Wpx(b.name)
        local nx, ny = NAME_LEFT[key] and (b.x - 16 - w / 2) or b.x, NAME_LEFT[key] and (b.y + 5) or (b.y - 17)
        Put(b.name, nx, ny, "m")
        b.name:Show()
        -- the paper gap: an oval of the page's own tone, 5 px round the ink
        Book.Box(b.gap, nx - w / 2 - 9, ny - 16, nx + w / 2 + 9, ny + 6)
        b.gap:Show()
        b.ring:SetShown(key == most)
        if key == most then b.ring:Set(b.x, b.y, 13, Book.GILT, 0.95, 1.6) end
    end
end

local function Mins0(s) return (s and s >= 30) and BG.Mins(s) or "\226\128\147" end

local function LayBases(t, matches, own)
    local b, c = G.bases, G.bcol
    P.bsheet:Repaint()
    local heads = { { "BASE", c.name, "l" }, { "TIME", c.time, "r" }, { "TAKEN", c.t, "r" }, { "SAVED", c.s, "r" },
        { "FELL", c.f, "r" }, { "WON", c.w, "r" } }
    for i, h in ipairs(heads) do P.bheads[i]:Set(h[1], h[2], b[2] + 18, h[3]) end
    local won = WonAt(matches)
    local n = t and t.n or 0
    local y = b.first
    for i, r in ipairs(P.brows) do
        local T = t and t.place[r.key] or {}
        local isMost = r.key == P.most
        Set(r.name, Battle.PlaceBy(KEY, "key", r.key).name)
        Put(r.name, c.name, y, "l")
        r.name:SetShown(not isMost)
        LG.Show(r.most, isMost)
        if isMost then
            Set(r.most, Battle.PlaceBy(KEY, "key", r.key).name)
            Put(r.most, c.name, y, "l")
        end
        local e = won[r.key]
        local wtext, wcol = "\226\128\147", FADED
        if e and e.n >= Stats.MIN then
            wtext, wcol = BG.Pct(e.won / e.n), (e.won / e.n >= (own.rate or 0)) and RUBRIC or INK
        end
        local vals = {
            { n > 0 and Mins0(T.secs) or "\226\128\147", c.time, INK },
            { tostring(T.t or 0), c.t, (T.t or 0) > 0 and RUBRIC or FADED },
            { tostring(T.s or 0), c.s, (T.s or 0) > 0 and RUBRIC or FADED },
            { tostring(T.f or 0), c.f, (T.f or 0) > 0 and LG.DEATH or FADED },
            { wtext, c.w, wcol },
        }
        for k, v in ipairs(vals) do
            Set(r.cells[k], n > 0 and v[1] or "\226\128\147")
            Book.Color(r.cells[k], n > 0 and v[3] or FADED)
            Put(r.cells[k], v[2], y, "r")
            r.cells[k]:Show()
        end
        r.band:SetShown(isMost)
        Book.Box(r.band, b[1] + 3, y - 14, b[3] - 3, y + 6)
        Book.Box(r.rule, b[1] + 8, y + 6, b[3] - 8, y + 7)
        r.rule:SetShown(i < #P.brows)
        y = y + b.step
    end
end

---------------------------------------------------------------------------
-- The chosen match, the laurels, the standing (right page)
---------------------------------------------------------------------------

local function K(v)
    if not v then return "\226\128\147" end
    if v >= 1000 then return (v >= 100000 and ("%dK"):format(math.floor(v / 1000 + 0.5)) or ("%.1fK"):format(v / 1000)) end
    return tostring(v)
end

local function LayOne(m)
    local g = G.one
    P.shown = m
    local list = {}
    if m then
        local score = m.score and m.score[1] and (", %s to %s"):format(LG.Comma(m.score[1]), LG.Comma(m.score[2])) or ""
        P.oneSub:Set(("%s \194\183 %s%s"):format(BG.Day(m.at), BG.Res(m), score), G.sheet[1] + 10, g.y, G.sheet[3] - 10)
        local top = m.top or {}
        local a, d = m.cols and m.cols[Battle.ASSAULTED], m.cols and m.cols[Battle.DEFENDED]
        list = {
            { "KILLING BLOWS", m.kb, top.kb }, { "KILLS", m.hk }, { "DEATHS", m.d },
            { "DAMAGE", m.dmg and K(m.dmg), top.dmg }, { "HEALING", m.heal and K(m.heal), top.heal },
            { "BASES", a and (a .. " / " .. (d or 0)) },
        }
    end
    P.oneSub:SetShown(m ~= nil)
    for i, e in ipairs(P.one) do
        local v = list[i]
        if v then
            local x, y = g.xs[(i - 1) % 3 + 1], g.rows[math.floor((i - 1) / 3) + 1]
            local lw = e.label:Set(v[1], x, y, "l")
            Set(e.fig, v[2] and tostring(v[2]) or "\226\128\147")
            Book.Color(e.fig, v[2] and (v[3] and RUBRIC or INK) or FADED)
            Put(e.fig, x + lw + 6, y + 2, "l")
            LG.Show(e.fig, true)
        else
            e.label:Set("", 0, 0, "l")
            LG.Show(e.fig, false)
        end
    end
    -- what the rubric means, when anything is rubric; or why the figures are missing
    local note
    if m and not m.kb then
        note = "The scoreboard's figures weren't read at this match's end."
    end
    P.oneNote:SetShown(note ~= nil)
    if note then
        Set(P.oneNote, note)
        Put(P.oneNote, g.xs[1], g.rows[2] + 26, "l")
    end
    -- Replay: there, greyed with the reason when the match has no timeline
    local ok = m and m.tl and #m.tl > 0
    P.replay.why = not ok and (m and "This match was kept before replays were recorded. Matches from now on can be replayed."
        or "No match to replay yet.") or nil
    if ok then P.replay:Enable() else P.replay:Disable() end
end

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
            -- one still to earn: faded, never the pale "to come" tone on words
            -- (Joe, test11: the light grey text "doesn't make sense")
            Book.Color(nm, e.reach and Book.FADED2 or INK)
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
        Put(P.shelfNone, s.x0, s.y + 32, "l")
    end
end

local function LayRep()
    local r = Stats.RepEstimate(KEY)
    local rep = r.rep
    local g = G.rep
    BG.SetCrest(P.repCrest, ns.faction, g.x0 + 8, g.y - 5, 16)
    P.repCrest.bart = "crest"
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
    P.repBar:Set(g.x0, g.x1, g.y + 8, ex and 1 or ((rep.hi > rep.lo) and (rep.cur - rep.lo) / (rep.hi - rep.lo) or 1), 6)
    local nextName = Stats.StandingName((rep.reaction or 4) + 1)
    local est = r.est
    local text
    if ex then text = "Exalted: there is no higher standing"
    elseif est == "few" then text = "matches to " .. nextName .. ": an estimate comes after three matches"
    elseif est == "none" then text = "your recent matches here gave no reputation"
    elseif type(est) == "table" then
        text = est.only and ("about %d matches to %s if you keep %s"):format(est.n, nextName, est.only)
            or ("about %d matches to %s"):format(est.n, nextName)
    end
    P.repEst:SetShown(text ~= nil)
    if text then
        Set(P.repEst, text)
        Put(P.repEst, g.x0, g.y + 30, "l")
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
    r = { frame = f, band = Book.Solid(f, "BACKGROUND", BG.BAND, BG.BANDA), pick = Book.Solid(f, "BACKGROUND", BG.PICK, BG.PICKA, 1),
        edge = Book.Solid(f, "BORDER", RUBRIC, 0.8), rule = Book.Solid(f, "BORDER", BG.LINE, BG.LINEA),
        date = Str(f, "friz", 13, INK), res = Str(f, "friz", 13, INK), resB = Book.Bold(Str(f, "friz", 13, RUBRIC)),
        len = Str(f, "friz", 13, INK), kbd = Str(f, "friz", 13, INK), dmg = Str(f, "friz", 13, INK),
        heal = Str(f, "friz", 13, INK), medal = BG.Medal(f, ch, ox, oy) }
    P.rows[i] = r
    return r
end

local function LayMatches(matches)
    local ch, ox, oy = P.o[1], P.o[2], P.o[3]
    local c, s = G.col, G.sheet
    local x1 = s[3]
    local heads = { { "DATE", c.date, "l" }, { "RESULT", c.res, "l" }, { "LENGTH", c.len, "l" }, { "KB / D", c.kbd, "l" },
        { "DAMAGE", c.dmg, "l" }, { "HEALING", c.heal, "l" }, { "LAUREL", x1 - 26, "r" } }
    for i, h in ipairs(heads) do P.heads[i]:Set(h[1], h[2], s[2] + 18, h[3]) end
    local sheet = P.sheet
    sheet:Repaint()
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
        Set(r.dmg, K(m.dmg))
        Book.Color(r.dmg, m.top and m.top.dmg and RUBRIC or INK)
        Put(r.dmg, c.dmg, y, "l", ch, ox, oy)
        Set(r.heal, K(m.heal))
        Book.Color(r.heal, m.top and m.top.heal and RUBRIC or INK)
        Put(r.heal, c.heal, y, "l", ch, ox, oy)
        for _, fs in ipairs({ r.date, r.len, r.kbd, r.dmg, r.heal }) do fs:Show() end
        -- the laurel: its medallion alone (its name is the medallion's tip
        -- and the laurels below); the row banded
        local lk = m.laurels and m.laurels[1]
        local l = lk and Laurels.BY[lk]
        r.band:SetShown(l ~= nil)
        if l then
            local e = laurelMap[KEY .. ":" .. lk]
            local tier = Laurels.Tier(l, e and e.step)
            r.medal:Set(l.bg == "*" and "*" or KEY, tier, x1 - 44, y - 5, 7)
            Book.Box(r.band, s[1] + 2, y - 18, x1 - 14, y + 9, ch, ox, oy)
        else
            r.medal:Hide()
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

-- Fastest, average and longest match (matches played to the end).
local function LayTimes(matches)
    local lo, hi, sum, n = nil, nil, 0, 0
    for _, m in ipairs(matches) do
        if m.len and m.len > 0 and (m.res == "won" or m.res == "lost") then
            lo, hi = math.min(lo or m.len, m.len), math.max(hi or m.len, m.len)
            sum, n = sum + m.len, n + 1
        end
    end
    local vals = { { "FASTEST", lo }, { "AVERAGE", n > 0 and sum / n or nil }, { "LONGEST", hi } }
    for i, v in ipairs(vals) do
        local x, e = G.times.xs[i], P.times[i]
        e.label:Set(v[1], x - 4, G.times.y, "r")
        Set(e.fig, v[2] and BG.Mins(v[2]) or "\226\128\147")
        Book.Color(e.fig, v[2] and INK or FADED)
        Put(e.fig, x + 4, G.times.y + 2, "l")
        LG.Show(e.fig, true)
    end
end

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
    LayPlate(t)
    LayBases(t, matches, own)
    LayTimes(matches)
    P.won:Set(own, rows)
    P.mhead:Set("The Matches")
    LayMatches(matches)
    LayOne(P.chosen or matches[1])
    LayShelf()
    LayRep()
end

BG.spreads[KEY] = { Build = Build, Render = Render }
