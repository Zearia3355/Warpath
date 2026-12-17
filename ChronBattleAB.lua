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
    -- the head on the book's page-top rule (Book.TOP, test13 A1): the title
    -- 10 px lower than it was, so every left page below moves 8 px down and
    -- the section buttons start at the body line (their box 158..180)
    head = Book.TOP.title,
    -- Summary | Tally | Laurels under the heading (Joe, test11: the
    -- overall summary first, the deeper figures a page on)
    sections = { y = 174 },
    -- the plate: the basin's map, printed light (Joe, test11: "the map just
    -- looks noisy"), the names and marks alone; under it every overall
    -- figure on cardstock (Joe, test11: matches, won, bases taken, saved
    -- "should be on the summary page with the Arathi Basin map"). What you
    -- did at each base is a level down, in the Tally.
    -- Joe, test11: "what is the map conveying?" Under each base, your win
    -- rate in the matches your side held it; the key says so under the plate
    plate = { x0 = 96, y0 = 194, x1 = 502, y1 = 392, crop = { 0.2, 0.2, 0.75, 0.66 }, lighten = 0.4 },
    key = 409,
    glance = { top = 424, x0 = 112, w = 94, step = 44 },   -- columns: BG.G1.glance.xs (test13 B1)
    -- right: Replay | The Matches | Share, the matches, the chosen one's
    -- figures, the laurels, the standing
    replay = Book.HeadCorner("left"),   -- Share's twin, as Campaigns (style guide 6d)
    sheet = { 590, Book.TOP.body, 1006, 342 },
    -- (test13 B2: "DAMAGEHEALING", "Dec 16Won" in game) each column the width of
    -- its head or widest entry at the game's widths, 6 px apart
    col = { date = 606, res = 656, len = 709, kbd = 765, dmg = 807, heal = 868, laurel = 953 },
    -- in a circle (3.9.0): whose first, the length gives way (it's in the
    -- chosen match's figures)
    -- (no room for the LAUREL head here: the medallions speak for themselves)
    colC = { who = 606, whoW = 56, date = 674, res = 724, kbd = 777, dmg = 819, heal = 880, laurel = 966, noLaurelHead = true },
    first = 204, step = 28,
    one = { y = 372, rows = { 404, 432, 460 }, xs = { 606, 736, 872 } },
    shelf = { x0 = 606, y = 492, xs = { 30, 128, 222, 316 } },
    rep = { x0 = 606, x1 = 996, y = 592 },
}
BG.ABGEO = G

local P

local function Decided(m) return m.res == "won" or m.res == "lost" end

-- map fraction -> plate px
local function At(pg, x, y)
    local c = pg.crop
    return pg.x0 + (x - c[1]) / (c[3] - c[1]) * (pg.x1 - pg.x0), pg.y0 + (y - c[2]) / (c[4] - c[2]) * (pg.y1 - pg.y0)
end
BG.ABAt = function(x, y) return At(G.plate, x, y) end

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


-- A plate of the basin (the Summary's, the Tally's): its print, the five
-- marks and names, a gilt ring round one.
local function NewPlate(L, S)
    S.art = {}
    S.map = CreateFrame("Frame", nil, L)
    S.map:SetAllPoints(L)
    S.marks = CreateFrame("Frame", nil, L)
    S.marks:SetAllPoints(L)
    S.marks:SetFrameLevel(S.map:GetFrameLevel() + 2)
    S.bases = {}
    for _, p in ipairs(Battle.PLACES[KEY]) do
        S.bases[p.key] = {
            mark = Mark(S.marks),
            ring = LG.Ring(S.marks, 28, "OVERLAY"),
            -- the printed-map label (style guide 10a): italic in the print's
            -- sepia, straight on the print (3.9.0 test14, Joe: no paper
            -- gap or halo behind map names, it read as white haze)
            name = Str(S.marks, "gari", 15, SEPIA, "OVERLAY"),
            p = p,
        }
    end
    S.Art = function(i, blend)
        local t = S.art[i]
        if not t then t = S.map:CreateTexture(nil, "ARTWORK", nil, 1) S.art[i] = t end
        t:SetBlendMode(blend)
        t:SetDesaturated(false)
        t:SetVertexColor(1, 1, 1, 1)
        t:Show()
        return t
    end
end

local NAME_LEFT = { LM = true }

local function LayPlate(S, pg, ringKey, picked)
    local i = Book.WorldPrint(S.Art, 1, pg.crop, pg.x0, pg.y0, pg.x1 - pg.x0, pg.y1 - pg.y0, S.map,
        { map = 1461, frac = true, lighten = pg.lighten })
    for k = i, #S.art do S.art[k]:Hide() end
    for key, b in pairs(S.bases) do
        b.x, b.y = At(pg, Battle.PlaceAt(KEY, key))
        SetMark(b.mark, key, b.x, b.y)
        Set(b.name, b.p.name)
        local w = Wpx(b.name)
        local nx, ny = NAME_LEFT[key] and (b.x - 16 - w / 2) or b.x, NAME_LEFT[key] and (b.y + 5) or (b.y - 17)
        Put(b.name, nx, ny, "m")
        b.name:Show()
        b.ring:SetShown(key == ringKey)
        -- the Tally's picked base: a rubric ring, its name in rubric
        if key == ringKey then b.ring:Set(b.x, b.y, picked and 14 or 13, picked and RUBRIC or Book.GILT, 0.95, picked and 2.4 or 1.6) end
        Book.Color(b.name, (picked and key == ringKey) and RUBRIC or SEPIA)
    end
end

local function BuildLeft(L)
    P.head = BG.Head(L, CX, G.head, true)
    NewPlate(L, P)
    P.card = BG.Card(L)
    P.glance = {}
    for i = 1, 16 do P.glance[i] = BG.Tile(L) end
    P.key = Str(L, "gari", 13, FADED)
    P.figs = {}
    for _, p in ipairs(Battle.PLACES[KEY]) do
        P.figs[p.key] = { fs = Book.Bold(Str(P.marks, "friz", 12, INK, "OVERLAY")) }
    end
    P.sections = BG.Sections(L)
end

local function BuildRight(R)
    P.mhead = BG.Head(R, RCX, G.head)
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
    for i = 1, 8 do P.one[i] = { label = LG.Head(R, 10, FADED), fig = Book.Bold(Str(R, "garb", 17, INK)) } end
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
    P.allLaurels = BG.Link(R)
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
local function Mins0(s) return (s and s >= 30) and BG.Mins(s) or "\226\128\147" end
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
        -- in a circle: whose match it was, by name
        local whose = BG.Words() and m.who and (BG.First(m.who) .. " \194\183 ") or ""
        P.oneSub:Set(("%s%s \194\183 %s%s"):format(whose, BG.Day(m.at), BG.Res(m), score), G.sheet[1] + 10, g.y, G.sheet[3] - 10)
        local top = m.top or {}
        local a, d = m.cols and m.cols[Battle.ASSAULTED], m.cols and m.cols[Battle.DEFENDED]
        list = {
            -- Joe, test11: "bases 1/0" read as nothing; each in words
            { "KILLING BLOWS", m.kb, top.kb }, { "HONOUR KILLS", m.hk }, { "DEATHS", m.d },
            { "DAMAGE", m.dmg and K(m.dmg), top.dmg }, { "HEALING", m.heal and K(m.heal), top.heal }, { "K/D", m.kb and BG.KD(m.kb, m.d or 0) },
            { "BASES TAKEN", a }, { "BASES SAVED", a and (d or 0) },
        }
        -- no figures read: the rows of dashes give way to the reason (it
        -- overlapped them, test13), the bases stay
        if not m.kb then for i = 1, 6 do list[i] = false end end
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
        Put(P.oneNote, g.xs[1], g.rows[1], "l")
    end
    -- Replay: there, greyed with the reason when the match has no timeline
    local ok = m and m.tl and #m.tl > 0
    P.replay.why = not ok and (m and (m.shared and not m.mine
        and "Only your own matches can be replayed: a shared match carries its figures, not the battle's timeline."
        or "This match was kept before replays were recorded. Matches from now on can be replayed.")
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
    -- laurels, not times earned: the same count as the Record and the
    -- Laurels page ("17 of 24 earned")
    local total = #earned
    local nxHead = #earned < 4 and not BG.Words() and Laurels.Next(KEY)
    -- (test13 B5: "3 EARNED" over four medallions) the faint one is the next in reach
    P.shelfHead:Set(("LAURELS \194\183 %d EARNED%s"):format(total, nxHead and " \194\183 1 IN REACH" or ""), s.x0, s.y, "l")
    -- every laurel, earned or still to earn, a page on (Joe, test11: "where
    -- do I look at my laurels?")
    P.allLaurels:Set("All laurels", "ABL", G.rep.x1, s.y)
    local list = {}
    for i = 1, math.min(4, #earned) do list[i] = earned[i] end
    local nx = #list < 4 and not BG.Words() and Laurels.Next(KEY)
    if nx then
        list[#list + 1] = { l = nx.l, reach = true, v = nx.v, goal = nx.goal, step = nx.step + 1,
            tier = Laurels.Tier(nx.l, nx.step + 1) }
    end
    for i = 1, 4 do
        local e, m, nm, hot = list[i], P.medals[i], P.medalNames[i], P.medalHot[i]
        if e then
            local cx, cy = s.x0 + s.xs[i] + OFF[i][1], s.y + 28 + OFF[i][2]
            local r = ({ rare = 15, uncommon = 12, common = 10 })[e.tier] or 10
            m:Set(e.l.bg == "*" and "*" or KEY, e.tier, cx, cy, r, { key = e.l.key, count = e.e and e.e.n, reach = e.reach,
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
    if ex then text = "Exalted: there is no higher standing."
    elseif est == "few" then text = "The matches to " .. nextName .. " are estimated after three matches here."
    elseif est == "none" then text = "Your recent matches here gave no reputation."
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
        BG.state.pickWho = P.chosen and P.chosen.who or nil
        ns.Chron.Render()
    end)
    r = { frame = f, band = Book.Solid(f, "BACKGROUND", BG.BAND, BG.BANDA), pick = Book.Solid(f, "BACKGROUND", BG.PICK, BG.PICKA, 1),
        edge = Book.Solid(f, "BORDER", RUBRIC, 0.8), rule = Book.Solid(f, "BORDER", BG.LINE, BG.LINEA),
        date = Str(f, "friz", 13, INK), res = Str(f, "friz", 13, INK), resB = Book.Bold(Str(f, "friz", 13, RUBRIC)),
        who = Str(f, "friz", 13, INK),
        len = Str(f, "friz", 13, INK), kbd = Str(f, "friz", 13, INK), dmg = Str(f, "friz", 13, INK),
        heal = Str(f, "friz", 13, INK), medal = BG.Medal(f, ch, ox, oy) }
    P.rows[i] = r
    return r
end

local function LayMatches(matches)
    local ch, ox, oy = P.o[1], P.o[2], P.o[3]
    local W = BG.Words()
    local c, s = W and G.colC or G.col, G.sheet
    local x1 = s[3]
    local heads = { { "DATE", c.date, "l" }, { "RESULT", c.res, "l" }, { "LENGTH", c.len, "l" }, { "KB / D", c.kbd, "l" },
        { "DAMAGE", c.dmg, "l" }, { "HEALING", c.heal, "l" }, { "LAUREL", c.laurel, "m" } }
    if W then heads[3] = { "WHO", c.who, "l" } end
    if c.noLaurelHead then heads[7] = { "", c.laurel, "m" } end
    for i, h in ipairs(heads) do P.heads[i]:Set(h[1], h[2], s[2] + 18, h[3]) end
    local sheet = P.sheet
    sheet:Repaint()
    sheet:Clear()
    local pickAt, pickWho = BG.state.pick[KEY], BG.state.pickWho
    P.chosen = nil
    local y = G.first
    local laurelMap = Stats.LaurelMap()
    for i, m in ipairs(matches) do
        local r = Row(i)
        if pickAt and m.at == pickAt and (not W or not pickWho or m.who == pickWho) then P.chosen = m end
        r.frame.m = m
        Set(r.date, BG.Day(m.at))
        Put(r.date, c.date, y, "l", ch, ox, oy)
        -- whose (a circle): the first name in the class's ink, cut to its column
        r.who:SetShown(W ~= nil)
        if W then
            local name = BG.First(m.who)
            Set(r.who, name)
            while Wpx(r.who) > c.whoW and #name > 3 do name = name:sub(1, -2) Set(r.who, name .. ".") end
            Book.Color(r.who, BG.ClassCol(m.whoC))
            Put(r.who, c.who, y, "l", ch, ox, oy)
            Book.HoverName(r.who, m.whoC and Book.WhoIs(BG.First(m.who), m.whoC, { key = m.who }) or nil, r.frame)
        end
        local won = m.res == "won"
        LG.Show(r.resB, won)
        r.res:SetShown(not won)
        if won then
            Set(r.resB, "Won")
            Book.Color(r.resB, BG.GOOD)
            Put(r.resB, c.res, y, "l", ch, ox, oy)
        else
            Set(r.res, BG.Res(m))
            Book.Color(r.res, m.res == "left" and FADED or m.res == "lost" and BG.BAD or INK)
            Put(r.res, c.res, y, "l", ch, ox, oy)
        end
        r.len:SetShown(not W)
        if not W then
            Set(r.len, BG.Mins(m.len) or "\226\128\147")
            Put(r.len, c.len, y, "l", ch, ox, oy)
        end
        Set(r.kbd, m.kb and (m.kb .. " / " .. (m.d or 0)) or "\226\128\147")
        Put(r.kbd, c.kbd, y, "l", ch, ox, oy)
        Set(r.dmg, K(m.dmg))
        Book.Color(r.dmg, m.top and m.top.dmg and RUBRIC or INK)
        Put(r.dmg, c.dmg, y, "l", ch, ox, oy)
        Set(r.heal, K(m.heal))
        Book.Color(r.heal, m.top and m.top.heal and RUBRIC or INK)
        Put(r.heal, c.heal, y, "l", ch, ox, oy)
        for _, fs in ipairs({ r.date, r.kbd, r.dmg, r.heal }) do fs:Show() end
        -- the laurel: its medallion alone (its name is the medallion's tip
        -- and the laurels below); the row banded
        local lk = m.laurels and m.laurels[1]
        local l = lk and Laurels.BY[lk]
        r.band:SetShown(l ~= nil)
        if l then
            local e = laurelMap[KEY .. ":" .. lk]
            local tier = Laurels.Tier(l, e and e.step)
            r.medal:Set(l.bg == "*" and "*" or KEY, tier, c.laurel, y - 5, 7, { key = l.key })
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
        Set(P.none, BG.Words() and "No match shared here yet. Each comes in when it ends."
            or "No match here yet. Each is written in when it ends.")
        Put(P.none, RCX, G.first + 10, "m", ch, ox, oy)
    end
    sheet:SetContent(#matches > 0 and (y - G.step + 12 - oy) or 0)
end

---------------------------------------------------------------------------
-- The Summary's left page: the plate and every overall figure
---------------------------------------------------------------------------

-- Under each base on the plate: "won 72% of 18", your win rate in the
-- matches your side held it at some point.
local function LayHeld(matches)
    for key, f in pairs(P.figs) do
        local n, w = 0, 0
        for _, m in ipairs(matches) do
            local e = m.place and m.place[key]
            if Decided(m) and e and (e.held or 0) > 0 then n = n + 1 if m.res == "won" then w = w + 1 end end
        end
        local b = P.bases[key]
        local show = n > 0
        LG.Show(f.fs, show)
        if show then
            -- Joe, test11: plain words, "60% won when held"
            Set(f.fs, ("%s won when held"):format(BG.Pct(w / n)))
            Book.Color(f.fs, BG.RateCol(w / n))
            local x, y = b.x, b.y + 25
            if key == "FA" then x = b.x - 4 end
            Put(f.fs, x, y, "m")
        end
    end
    local W = BG.Words()
    local any = false
    for _, f in pairs(P.figs) do if f.fs:IsShown() then any = true end end
    -- (test13 B7: the key promised figures no base had) before any match
    -- recorded which bases were held, the key says so instead
    Set(P.key, not any and "Which bases your side held is written in from this version on."
        or W and ("Under each base: how often %s won when holding it."):format(W.who)
        or "Under each base: how often you won when your side held it.")
    Put(P.key, CX, G.key, "m")
end

local function LayGlance(matches)
    local T = BG.Tally(matches)
    local total = Stats.Total(KEY)
    local n0, r0 = T.n > 0, T.read > 0
    local decided = T.w + T.l
    local function K_(v, ok) return ok and BG.K(v) or nil end
    local g = G.glance
    P.card:Set(nil, g.top)
    -- (labels at game widths: KILLING BLOWS 97, HONOUR KILLS 94, GRUDGES MET 89, BASES TAKEN 86, BEST STREAK 82 px;
    -- the long ones go in the two wide columns, the short ones in the narrow third and fourth)
    BG.Tiles(P.glance, {
        { "MATCHES", K_(T.n, n0) }, { "WON", K_(T.w, n0), BG.GOOD }, { "LOST", K_(T.l, n0), BG.BAD },
        { "WIN RATE", decided > 0 and BG.Pct(T.w / decided) or nil, BG.RateCol(decided > 0 and T.w / decided) },
        { "BASES TAKEN", K_(T.a, r0) },
        BG.Words() and { "TOGETHER", K_(Stats.TogetherCount(KEY), n0) } or { "GRUDGES MET", K_(T.grudged, n0) },
        { "SAVED", K_(T.df, r0) }, { "TIME HERE", BG.Hours(T.secs) },
        { "KILLING BLOWS", K_(T.kb, r0) }, { "HONOUR KILLS", K_(T.hk, r0) }, { "DEATHS", K_(T.d, r0) }, { "K/D", r0 and BG.KD(T.kb, T.d) or nil },
        { "BEST STREAK", total and (total.best or 0) > 0 and tostring(total.best) or nil },
        { "DAMAGE", K_(T.dmg, r0) }, { "HEALING", K_(T.heal, r0) }, { "HONOUR", (T.honor or 0) > 0 and BG.K(T.honor) or nil },
    }, g.x0, g.top + 24, 4, { 0, 110, 220, 298 }, g.step)
    P.card:Close(g.top + 24 + 3 * g.step + 36)
end

local function Render(F)
    local t = Stats.Total(KEY)
    local matches = Stats.Matches(KEY)
    local W = BG.Words()
    local kick
    if not t or (t.n or 0) == 0 then
        kick = W and "no match shared here yet" or "no match fought here yet"
    else
        kick = ("%s since %s"):format(BG.Plural(t.n, "match", "matches"), BG.Day(t.first))
        if W then kick = W.who .. " \194\183 " .. kick end
    end
    P.head:Set("Arathi Basin", kick, ns.faction)
    P.sections:Set(KEY, KEY, CX, G.sections.y)
    -- the base you spent most time at: a gilt ring round its mark
    local most, mostSecs = nil, 0
    for k, T in pairs(t and t.place or {}) do if (T.secs or 0) > mostSecs then most, mostSecs = k, T.secs end end
    LayPlate(P, G.plate, most)
    LayHeld(matches)
    LayGlance(matches)
    P.mhead:Set("The Matches")
    -- a circle's list names whose: a row for each player's match
    local rows = W and Stats.Matches(KEY, nil, true) or matches
    LayMatches(rows)
    LayOne(P.chosen or rows[1])
    local m = P.shown
    -- (S7: the longer kickers ran under Replay and Share; the greyed Replay says why on hover)
    P.mhead:Set("The Matches", m and not (m.tl and #m.tl > 0) and (m.shared and not m.mine and "shared, no replay"
        or "no replay kept") or nil)
    LayShelf()
    LayRep()
end

BG.spreads[KEY] = { Build = Build, Render = Render }

---------------------------------------------------------------------------
-- Shared on the deeper spreads: a card anywhere, a row of choices
---------------------------------------------------------------------------

-- A raised card at any rect (BG.Card is the left page's, with a title).
local function RCard(parent)
    local under = CreateFrame("Frame", nil, parent)
    under:SetAllPoints(parent)
    under:SetFrameLevel(math.max(0, parent:GetFrameLevel() - 1))
    return BG.Raised(under)
end

-- A row of the game's buttons, one chosen (ns.Plaque, as the sections).
local function Choices(parent, labels, onPick)
    local c = { b = {} }
    for i, label in ipairs(labels) do
        local b = ns.Plaque.New(parent, ns.Plaque.G, i, label)
        b:SetScript("OnClick", function(btn)
            if btn.chosen then btn:SetChecked(true) btn:Paint() return end
            onPick(i)
        end)
        c.b[i] = b
    end
    function c:Set(chosen, cx, y)
        local g = ns.Plaque.G
        local w = g.min
        for i, b in ipairs(self.b) do
            b.chosen = i == chosen
            b:SetChecked(b.chosen)
            b:Show()
            w = math.max(w, math.ceil(Wpx(b.text2) + g.pad))
        end
        local total = w * #self.b + g.gap * (#self.b - 1)
        -- never past the page's column (the right page's 600..992)
        if total > 392 then total = 392 end
        local x0 = math.floor(cx - total / 2)
        ns.Plaque.Lay(self.b, g, x0, x0 + total, y)
    end
    return c
end

-- A bar: its label, a track, the share filled, the won part in rubric.
-- ox shifts it to the left page (-500).
local function Bar(parent)
    return { label = Str(parent, "friz", 13, INK), count = Str(parent, "friz", 12, FADED),
        track = Book.Solid(parent, "ARTWORK", BG.TRACK, BG.TRACKA, 1), fill = Book.Solid(parent, "ARTWORK", FADED, 0.75, 2),
        won = Book.Solid(parent, "ARTWORK", BG.GOOD, 0.95, 3) }
end
-- the right page's bars end 10 px inside its plate (986)
local BAR = { x0 = 716, x1 = 900, h = 9, count = 986 }
local function SetBar(e, label, n, won, max, y, ox)
    ox = ox or 0
    Set(e.label, label)
    Put(e.label, 606 + ox, y, "l")
    Book.Box(e.track, BAR.x0 + ox, y - 9, BAR.x1 + ox, y - 9 + BAR.h)
    local w = max > 0 and math.floor((BAR.x1 - BAR.x0) * n / max + 0.5) or 0
    e.fill:SetShown(w > 0)
    e.won:SetShown(won > 0)
    if w > 0 then Book.Box(e.fill, BAR.x0 + ox, y - 9, BAR.x0 + ox + w, y - 9 + BAR.h) end
    if won > 0 then Book.Box(e.won, BAR.x0 + ox, y - 9, BAR.x0 + ox + math.floor(w * won / n + 0.5), y - 9 + BAR.h) end
    Set(e.count, n > 0 and ("%d \194\183 %d won"):format(n, won) or "\226\128\147")
    Book.Color(e.count, n > 0 and INK or FADED)
    Put(e.count, BAR.count + ox - (ox ~= 0 and 6 or 0), y, "r")
end

local function Rate(won, n) return n > 0 and BG.Pct(won / n) or "\226\128\147" end
local function Solid(f, col, a, sub) return Book.Solid(f, "ARTWORK", col, a or 1, sub) end
local function Legend(f) return { sw = Solid(f, RUBRIC, 1, 2), fs = Str(f, "friz", 12, FADED) } end
local function SetLegend(e, col, a, text, x, y)
    e.sw:SetColorTexture(col[1] / 255, col[2] / 255, col[3] / 255, a or 1)
    Book.Box(e.sw, x, y - 9, x + 10, y)
    Set(e.fs, text) Put(e.fs, x + 16, y, "l")
    e.sw:Show() e.fs:Show()
    return x + 16 + Wpx(e.fs) + 16
end

---------------------------------------------------------------------------
-- The Tally (Joe, test11: a level down from the Summary, navigated with
-- "table tab controls", charts beside the tables). Five tabs hang from the
-- rule under the heading: Basin, Bases, Win rates, Times, People. The tab
-- picks both pages: the table on the left, its charts on the right.
---------------------------------------------------------------------------

-- Joe, test11: the tabs stick out of the bottom of the table they switch.
-- Every view's card runs top..rule; the tabs hang from its foot.
local GT = { top = 194, rule = 612 }
-- The right page (test13 B3, B8; style guide 6i/6l): a page heading at the
-- left's height, and under it the charts on a plate (Book.Plate) from the
-- Fields' top line to its foot; everything on it sits RT lower than it did
-- on bare paper (where "Match by match" sat in the top margin)
local RT, RPLATE = 82, { Book.TOP.body, 636 }
-- the basin's own inks (research notes: farmland, timber, forge, ore,
-- leather), one a base, for the Tally's charts
local BASE_INK = { ST = { 150, 66, 40 }, GM = { 168, 118, 18 }, BS = { 70, 74, 86 }, LM = { 86, 58, 34 }, FA = { 222, 198, 128 } }
BG.BASE_INK = BASE_INK
local VERDIGRIS = { 92, 133, 112 }   -- style guide 6e (0.36, 0.52, 0.44): healing, a book ink
BG.ABTGEO = GT

local T
local state = BG.state

local TABS = { { "basin", "Basin" }, { "bases", "Bases" }, { "win", "Wins" }, { "times", "Times" }, { "people", "People" } }

local function Pick(key)
    if state.tally == key then return end
    state.tally = key
    Book.Sound("view")
    ns.Chron.Render()
end
BG.TallyPick = Pick

-- The tabs: the book's view tabs, hung from a printed rule (style guide 6c:
-- a tab hangs from the table it switches), as My Lands' were.
local function Tabs(L, onPick)
    local foot = BG.Frames().foot
    local fake = setmetatable({ frame = L, parent = L, buttons = {} }, getmetatable(foot))
    local sw = fake:Switch(onPick, nil, #TABS)
    sw.at, sw.k = { CX, GT.rule, L, 96 }, 0.7
    sw.frame.btabs = nil
    return sw
end

-- A trend: a figure's stem per match, on a baseline, its dot in the
-- result's ink (won good, lost bad), the best marked with its figure.
local function Trend(R)
    local t = { sub = LG.Sub(R), base = Solid(R, FADED, 0.5, 1), stems = {}, dots = {}, max = Str(R, "friz", 11, FADED),
        avg = Solid(R, INK, 0.35, 1), avgL = Str(R, "friz", 11, FADED) }
    for i = 1, 30 do t.stems[i] = Solid(R, FADED, 0.55, 2) t.dots[i] = Solid(R, RUBRIC, 1, 3) end
    function t:Set(title, ms, key, fmt, X, y, h, r)
        self.sub:SetShown(true) self.base:Show() self.max:Show()
        self.sub:Set(title, 606, y, 986)
        local y1 = y + 24 + h
        Book.Box(self.base, 606, y1, 986, y1 + 1)
        local mx, sum, n = 0, 0, 0
        for _, m in ipairs(ms) do if m[key] then mx = math.max(mx, m[key]) sum = sum + m[key] n = n + 1 end end
        for i = 1, #self.stems do
            local m = ms[i]
            local v = m and m[key]
            local ok = v ~= nil and mx > 0
            self.stems[i]:SetShown(ok) self.dots[i]:SetShown(ok)
            if ok then
                local x = X(i)
                local yy = y1 - math.floor(h * v / mx)
                Book.Box(self.stems[i], x, yy, x + 1, y1)
                local col = m.res == "won" and BG.GOOD or m.res == "lost" and BG.BAD or FADED
                self.dots[i]:SetColorTexture(col[1] / 255, col[2] / 255, col[3] / 255, 1)
                Book.Box(self.dots[i], x - r + 0.5, yy - r, x + r + 0.5, yy + r)
            end
        end
        -- the best and the average together over the chart (test13 B3: the
        -- average under the baseline read as the next chart's)
        Set(self.max, mx > 0 and ("best %s \194\183 average %s"):format(fmt(mx), fmt(math.floor(sum / math.max(1, n) + 0.5))) or "")
        Put(self.max, 986, y + 18, "r")
        self.avgL:Hide()
        self.avg:SetShown(n > 0)
        if n > 0 then
            local ay = y1 - math.floor(h * (sum / n) / mx)
            Book.Box(self.avg, 606, ay, 986, ay + 1)
        end
    end
    function t:Hide()
        self.sub:SetShown(false) self.base:Hide() self.max:Hide() self.avg:Hide() self.avgL:Hide()
        for i = 1, #self.stems do self.stems[i]:Hide() self.dots[i]:Hide() end
    end
    return t
end

local V = {}   -- each tab: Build(L, R) -> view, Lay(view, list)

-- Basin: every figure in all, a match's average, the best match; on the
-- right, match by match: results, damage and healing, blows and deaths.
V.basin = {
    Build = function(L, R)
        local v = {}
        local s = { 96, GT.top, 502, GT.rule }
        v.sheet = BG.RaisedSheet(L, s, { s[1] + 4, s[2] + 28, s[3] - 4, 462 }, { s[3] - 10, s[2] + 8, 452 })
        v.heads = {}
        for i = 1, 4 do v.heads[i] = LG.Head(v.sheet.over, 10, FADED) end
        v.rows = {}
        for i = 1, 11 do
            local o = v.sheet.over
            v.rows[i] = { name = Str(o, "friz", 13, INK), all = Book.Bold(Str(o, "friz", 13, INK)), avg = Str(o, "friz", 13, INK),
                best = Str(o, "friz", 13, INK), rule = Book.Solid(o, "ARTWORK", BG.LINE, BG.LINEA) }
        end
        v.tiles = {}
        for i = 1, 3 do v.tiles[i] = BG.Tile(v.sheet.over) end
        -- week by week: won over lost, a column a week
        v.wkHead = LG.Head(v.sheet.over, 10, FADED)
        v.wk = {}
        for i = 1, 16 do v.wk[i] = { w = Solid(v.sheet.over, BG.GOOD, 0.95, 3), l = Solid(v.sheet.over, BG.BAD, 0.85, 3),
            fs = Str(v.sheet.over, "friz", 11, FADED) } end
        v.wkBase = Solid(v.sheet.over, FADED, 0.5, 2)
        v.wkL = { Str(v.sheet.over, "friz", 11, FADED), Str(v.sheet.over, "friz", 11, FADED) }
        -- right: a trend per figure, a stem per match (Joe, test11: "hard
        -- to tell when a new match starts", "how does that scale with time")
        v.s1 = LG.Sub(R)
        v.cells = {}
        for i = 1, 30 do v.cells[i] = Solid(R, RUBRIC) end
        v.lg = {}
        for i = 1, 3 do v.lg[i] = Legend(R) end
        v.old = Str(R, "gari", 13, FADED)
        v.trends = {}
        for k = 1, 3 do v.trends[k] = Trend(R) end
        v.days = {}
        for i = 1, 12 do v.days[i] = { rule = Solid(R, FADED, 0.7, 1), fs = Str(R, "friz", 11, FADED) } end
        v.note = Str(R, "gari", 13, FADED)
        v.few = LG.Lines(R, 14, FADED)
        v.readNote = LG.Lines(v.sheet.over, 12, FADED)
        return v
    end,
    title = "Match by match",
    Lay = function(v, list)
        local t = BG.Tally(list)
        -- in a circle a best is one player's (from each player's own rows)
        if BG.Words() then t.best = BG.Tally(Stats.Matches(KEY, nil, true)).best end
        local c = { name = 112, all = 318, avg = 402, best = 482 }
        v.sheet:Repaint()
        local hy = GT.top + 20
        v.heads[1]:Set("", c.name, hy, "l")
        v.heads[2]:Set("IN ALL", c.all, hy, "r")
        v.heads[3]:Set("A MATCH", c.avg, hy, "r")
        v.heads[4]:Set("BEST", c.best, hy, "r")
        local read, decided = t.read, t.w + t.l
        local function Avg(x, n)
            n = n or read
            if n <= 0 or not x then return nil end
            local a = x / n
            return a < 10 and ("%.1f"):format(a) or BG.K(a)
        end
        local function In(x) return read > 0 and BG.K(x) or nil end
        local function Best(k) local b = t.best[k] return b and b > 0 and BG.K(b) or nil end
        local total = Stats.Total(KEY) or {}
        local rows = {
            { "Matches", t.n > 0 and BG.K(t.n) or nil },
            { "Won", t.n > 0 and BG.K(t.w) or nil, decided > 0 and BG.Pct(t.w / decided) or nil,
                (total.best or 0) > 0 and (total.best .. " running") or nil },
            { "Bases taken", In(t.a), Avg(t.a), Best("a") },
            { "Bases saved", In(t.df), Avg(t.df), Best("df") },
            { "Killing blows", In(t.kb), Avg(t.kb), Best("kb") },
            { "Honour kills", In(t.hk), Avg(t.hk), Best("hk") },
            { "Deaths", In(t.d), Avg(t.d) },
            { "K/D", read > 0 and BG.KD(t.kb, t.d) or nil },
            { "Damage", In(t.dmg), Avg(t.dmg), Best("dmg") },
            { "Healing", In(t.heal), Avg(t.heal), Best("heal") },
            -- no honour read (none, or 0 from a client that gave none) reads as a dash, not 0
            { "Honour", (t.honor or 0) > 0 and BG.K(t.honor) or nil, (t.honor or 0) > 0 and Avg(t.honor) or nil },
        }
        -- a line under the rows when some matches had no figures (2 px a row for it)
        local unread = t.n - read
        local rstep = (unread > 0 and read > 0) and 20 or 22
        for i, r in ipairs(rows) do
            local e, y = v.rows[i], GT.top + 46 + (i - 1) * rstep
            Set(e.name, r[1]) Put(e.name, c.name, y, "l")
            for _, x in ipairs({ { e.all, c.all, r[2] }, { e.avg, c.avg, r[3] }, { e.best, c.best, r[4] } }) do
                Set(x[1], x[3] or "\226\128\147")
                Book.Color(x[1], x[3] and INK or FADED)
                Put(x[1], x[2], y, "r")
            end
            e.rule:SetShown(i < #rows)
            Book.Box(e.rule, 104, y + 6, 488, y + 7)
        end
        local first, last
        for _, m in ipairs(list) do first, last = math.min(first or m.at, m.at), math.max(last or m.at, m.at) end
        BG.Tiles(v.tiles, { { "FIRST MATCH", first and BG.Day(first) or nil }, { "LATEST", last and BG.Day(last) or nil },
            { "TIME HERE", BG.Hours(t.secs) } }, 112, 490, 3, 128, 44)
        -- (test13 B6) a match whose scoreboard wasn't read counts in Matches
        -- and Won, not in the figures: say so under them
        if not (unread > 0 and read > 0) then v.readNote:Hide() end
        if unread > 0 and read > 0 then
            v.readNote:Set(("Figures from the %s %s whose scoreboard was read; %s had none."):format(ns.NumberWord(read),
                read == 1 and "match" or "matches", unread == 1 and (t.n == 2 and "the other" or "one") or ns.NumberWord(unread)),
                112, GT.top + 46 + 10 * rstep + 22, 370, 15, "l")
        end
        -- week by week (art director: fill the card)
        local weeks, order = {}, {}
        for _, m in ipairs(list) do
            if Decided(m) then
                local wk = math.floor(((m.at or 0) - 345600) / 604800)   -- Monday-based weeks
                local e = weeks[wk]
                if not e then e = { w = 0, l = 0, at = m.at } weeks[wk] = e order[#order + 1] = wk end
                if m.res == "won" then e.w = e.w + 1 else e.l = e.l + 1 end
                e.at = math.min(e.at, m.at)
            end
        end
        table.sort(order)
        while #order > #v.wk do table.remove(order, 1) end
        local wmax = 1
        for _, k in ipairs(order) do wmax = math.max(wmax, weeks[k].w + weeks[k].l) end
        v.wkHead:Set("WEEK BY WEEK", 112, 540, "l")
        local by, hh, cw = 582, 30, math.min(52, math.floor(370 / math.max(1, #order)))
        Book.Box(v.wkBase, 112, by, 482, by + 1)
        for i, e in ipairs(v.wk) do
            local k = order[i]
            local wkE = k and weeks[k]
            e.w:SetShown(wkE ~= nil and wkE.w > 0) e.l:SetShown(wkE ~= nil and wkE.l > 0)
            if wkE then
                local x = 112 + (i - 1) * cw
                local hw = math.floor(hh * wkE.w / wmax)
                local hl = math.floor(hh * wkE.l / wmax)
                if hw > 0 then Book.Box(e.w, x, by - hw, x + cw - 4, by) end
                if hl > 0 then Book.Box(e.l, x, by - hw - hl, x + cw - 4, by - hw) end
                Set(e.fs, BG.Day(wkE.at))
            end
            local lbl = wkE and cw >= 44
            e.fs:SetShown(lbl and true or false)
            if lbl then Put(e.fs, 112 + (i - 1) * cw, by + 16, "l") end
        end
        local fw, lw = order[1] and weeks[order[1]], order[#order] and weeks[order[#order]]
        Set(v.wkL[1], "green won, red lost") Put(v.wkL[1], 482, 540, "r")
        v.wkL[2]:Hide()
        -- right: the latest 30, oldest at the left, one column a match
        local ms = {}
        for i = math.min(#list, 30), 1, -1 do ms[#ms + 1] = list[i] end
        local n = #ms
        local x0, x1 = 606, 986
        local step = (x1 - x0) / math.max(n, 12)
        local function X(i) return math.floor(x0 + (i - 1) * step + step / 2) end
        -- 1. results: a square a match, won in the good ink
        v.s1:Set("Results", 606, 100 + RT, 986)
        for i, e in ipairs(v.cells) do
            local m = ms[i]
            e:SetShown(m ~= nil)
            if m then
                local col = m.res == "won" and BG.GOOD or m.res == "lost" and BG.BAD or BG.TRACK
                e:SetColorTexture(col[1] / 255, col[2] / 255, col[3] / 255, m.res == "left" and 0.4 or 0.9)
                local x = X(i)
                local w = math.max(4, math.floor(step) - 4)
                Book.Box(e, x - w / 2, 116 + RT, x + w / 2, 134 + RT)
            end
        end
        local lx = SetLegend(v.lg[1], BG.GOOD, 0.9, "won", 606, 156 + RT)
        lx = SetLegend(v.lg[2], BG.BAD, 0.9, "lost", lx, 156 + RT)
        SetLegend(v.lg[3], BG.TRACK, 0.4, "left early", lx, 156 + RT)
        -- 2-4. damage, healing, killing blows: a stem a match, its dot in the
        -- result's ink; the same columns as the squares above
        local series = {
            { "Damage", "dmg", function(x) return BG.K(x) end },
            { "Healing", "heal", function(x) return BG.K(x) end },
            { "Killing blows", "kb", function(x) return tostring(x) end },
        }
        local top, gap = 190 + RT, 106
        -- (test13 B3) one or two matches with figures make no chart: a dot on
        -- an empty axis read as broken. Until three, the page says so.
        local withFig = 0
        for _, m in ipairs(ms) do if m.kb then withFig = withFig + 1 end end
        local charted = withFig >= 3
        if charted then v.few:Hide() end
        for k, sr in ipairs(series) do
            if charted then
                v.trends[k]:Set(sr[1], ms, sr[2], sr[3], X, top + (k - 1) * gap, 66, math.max(2, math.min(4, math.floor(step / 4))))
            else v.trends[k]:Hide() end
        end
        if not charted then
            v.few:Set(("Damage, healing and killing blows are charted here match by match once three matches have the scoreboard's figures. So far: %s."):format(
                withFig == 0 and "none" or ns.NumberWord(withFig)), 606, top, 380, 18, "l")
            for _, e in ipairs(v.days) do e.rule:Hide() e.fs:Hide() end
            Set(v.note, (BG.Words() and "The latest %s, all players added, oldest at the left." or "Your latest %s, oldest at the left."):format(
                BG.Plural(n, "match", "matches")))
            Put(v.note, 606, top + 64, "l")
            return top + 64 + 18   -- the plate ends under the note
        end
        -- the days under the columns: a faint rule where a new day starts
        local yb = top + 2 * gap + 24 + 66 + 1
        local d, last = 0, nil
        local lastLabelX = -999
        for i, m in ipairs(ms) do
            local day = date("%Y%m%d", m.at)
            if day ~= last then
                d = d + 1
                local e = v.days[d]
                if e then
                    local x = i == 1 and x0 or math.floor(X(i) - step / 2)
                    Book.Box(e.rule, x, yb, x + 1, yb + 7)
                    e.rule:SetShown(i > 1)
                    Set(e.fs, BG.Day(m.at))
                    local show = x - lastLabelX >= Wpx(e.fs) + 12 and x + Wpx(e.fs) <= x1 - 70
                    e.fs:SetShown(show)
                    if show then Put(e.fs, x + (i == 1 and 0 or 3), yb + 20, "l") lastLabelX = x end
                end
                last = day
            end
        end
        for i = d + 1, #v.days do v.days[i].rule:Hide() v.days[i].fs:Hide() end
        local W = BG.Words()
        Set(v.note, W and ("The latest %s, all players added, oldest at the left."):format(BG.Plural(n, "match", "matches"))
            or ("Your latest %s, oldest at the left. A tick where a new day starts."):format(BG.Plural(n, "match", "matches")))
        Put(v.note, 606, yb + 46, "l")
        return yb + 46 + 18
    end,
}

-- Bases: each base in a row (time, held, won when held, yours); the map;
-- on the right where your time went and the win rate when your side held each.
local BCOL = { { "BASE", 112, "l" }, { "TIME", 250, "r" }, { "HELD", 296, "r" }, { "WON", 344, "r" },
    { "TAKEN", 398, "r" }, { "SAVED", 446, "r" }, { "FELL", 482, "r" } }
V.bases = {
    Build = function(L, R)
        local v = { plate = {} }
        local s = { 96, GT.top, 502, GT.rule }
        v.sheet = BG.RaisedSheet(L, s, { s[1] + 4, s[2] + 28, s[3] - 4, 366 }, { s[3] - 10, s[2] + 8, 356 })
        v.heads = {}
        for i = 1, #BCOL do v.heads[i] = LG.Head(v.sheet.over, 10, FADED) end
        v.rows = {}
        for i = 1, 6 do
            local r = { cells = {}, rule = Book.Solid(v.sheet.over, "ARTWORK", BG.LINE, BG.LINEA) }
            for k = 1, #BCOL do r.cells[k] = Str(v.sheet.over, "friz", 13, INK) end
            v.rows[i] = r
        end
        v.key = LG.Lines(v.sheet.over, 13, FADED)
        NewPlate(v.sheet.over, v.plate)
        v.figs = {}
        for _, p in ipairs(Battle.PLACES[KEY]) do
            v.figs[p.key] = { fs = Book.Bold(Str(v.plate.marks, "friz", 12, INK, "OVERLAY")) }
        end
        v.s1, v.s2 = LG.Sub(R), LG.Sub(R)
        v.seg, v.rowsR, v.won = {}, {}, {}
        for i = 1, 6 do
            v.seg[i] = Solid(R, FADED, 1, 2)
            v.rowsR[i] = { sw = Solid(R, FADED, 1, 2), name = Str(R, "friz", 13, INK), fig = Str(R, "friz", 12, INK) }
            v.won[i] = Bar(R)
        end
        v.line = Solid(R, INK, 0.9, 4)
        v.note = Str(R, "gari", 13, FADED)
        return v
    end,
    Lay = function(v, list)
        local places = {}
        for _, p in ipairs(Battle.PLACES[KEY]) do places[#places + 1] = { key = p.key, name = p.name } end
        places[#places + 1] = { key = "road", name = "The roads", road = true }
        local all = 0
        for _, m in ipairs(list) do all = all + (m.len or 0) end
        for _, p in ipairs(places) do
            p.secs, p.held, p.hw, p.t, p.s, p.f = 0, 0, 0, 0, 0, 0
            for _, m in ipairs(list) do
                local e = p.road and m.road or (m.place and m.place[p.key])
                if e then
                    p.secs, p.t, p.s, p.f = p.secs + (e.secs or 0), p.t + (e.t or 0), p.s + (e.s or 0), p.f + (e.f or 0)
                    if Decided(m) and (e.held or 0) > 0 then p.held = p.held + 1 if m.res == "won" then p.hw = p.hw + 1 end end
                end
            end
        end
        v.sheet:Repaint()
        for i, h in ipairs(BCOL) do v.heads[i]:Set(h[1], h[2], GT.top + 20, h[3]) end
        local dash = "\226\128\147"
        for i, r in ipairs(v.rows) do
            local p = places[i]
            local y = GT.top + 46 + (i - 1) * 22
            local vals = { p.name, p.secs >= 30 and BG.Hours(p.secs) or dash, p.road and dash or tostring(p.held),
                (not p.road and p.held > 0) and BG.Pct(p.hw / p.held) or dash,
                p.road and dash or tostring(p.t), p.road and dash or tostring(p.s), tostring(p.f) }
            for k, c in ipairs(r.cells) do
                Set(c, vals[k])
                Book.Color(c, vals[k] == dash and FADED or (k == 4 and BG.RateCol(p.hw / math.max(1, p.held))) or (k == 7 and p.f > 0 and LG.DEATH) or INK)
                Put(c, BCOL[k][2], y, BCOL[k][3])
            end
            r.rule:SetShown(i < #v.rows)
            Book.Box(r.rule, 104, y + 6, 488, y + 7)
        end
        -- a shared match carries the bases held, not each player's time or
        -- captures there: those stay your own characters' in a circle
        v.key:Set(BG.Words() and ("Held and won: %s. Time, taken, saved and fell: your own characters' alone."):format(BG.Words().matches)
            or "Time: yours there, on the map too. Held: matches your side held it. Won: your rate in those. The rest: yours.",
            112, 380, 370, 18, "l")
        -- the map, beneath: the same bases
        -- the map beneath conveys the same: your time under each base
        LayPlate(v.plate, { x0 = 116, y0 = 404, x1 = 476, y1 = 586, crop = { 0.2, 0.2, 0.75, 0.66 }, lighten = 0.4 })
        for _, p in ipairs(places) do
            local f, b = v.figs[p.key], v.plate.bases[p.key]
            if f then
                local show = p.secs >= 30
                LG.Show(f.fs, show)
                if show then
                    Set(f.fs, BG.Hours(p.secs))
                    local x, y = b.x, b.y + 25
                    Put(f.fs, x, y, "m")
                end
            end
        end
        -- right 1: where your time went
        v.s1:Set("Where your time went", 606, 100 + RT, 986)
        local tot = 0
        for _, p in ipairs(places) do tot = tot + p.secs end
        local x = 606
        local shades = { 1, 0.82, 0.66, 0.52, 0.4, 0.22 }
        for i, p in ipairs(places) do
            local w = tot > 0 and math.floor(380 * p.secs / tot + 0.5) or 0
            local col = BASE_INK[p.key] or FADED
            local a = BASE_INK[p.key] and 0.95 or 0.4
            v.seg[i]:SetColorTexture(col[1] / 255, col[2] / 255, col[3] / 255, a)
            v.seg[i]:SetShown(w > 0)
            if w > 0 then Book.Box(v.seg[i], x, 118 + RT, math.min(986, x + w - 1), 136 + RT) x = x + w end
            local r = v.rowsR[i]
            r.sw:SetColorTexture(col[1] / 255, col[2] / 255, col[3] / 255, a)
            local y = 166 + RT + (i - 1) * 22
            Book.Box(r.sw, 606, y - 10, 618, y + 1)
            r.sw:Show()
            Set(r.name, p.name) Put(r.name, 626, y, "l")
            Set(r.fig, (tot > 0 and p.secs >= 30) and ("%s \194\183 %s"):format(BG.Hours(p.secs), BG.Pct(p.secs / tot)) or dash)
            Put(r.fig, 986, y, "r")
        end
        -- right 2: won when your side held it, against your rate
        v.s2:Set("Won when your side held it", 606, 324 + RT, 986)
        local W, N = 0, 0
        for _, m in ipairs(list) do if Decided(m) then N = N + 1 if m.res == "won" then W = W + 1 end end end
        for i, b in ipairs(v.won) do
            local p = places[i]
            local show = p and not p.road
            b.label:SetShown(show) b.count:SetShown(show) b.track:SetShown(show and p.held > 0)
            if not show then b.fill:Hide() b.won:Hide() else
                local y = 352 + RT + (i - 1) * 24
                SetBar(b, p.name, 100, p.held > 0 and math.floor(100 * p.hw / p.held + 0.5) or 0, 100, y)
                b.fill:Hide()
                local ink = BASE_INK[p.key] or RUBRIC
                b.won:SetColorTexture(ink[1] / 255, ink[2] / 255, ink[3] / 255, 0.95)
                Set(b.count, p.held > 0 and ("%s of %d"):format(BG.Pct(p.hw / p.held), p.held) or dash)
                Put(b.count, 986, y, "r")
            end
        end
        local lx = BAR.x0 + math.floor((BAR.x1 - BAR.x0) * (N > 0 and W / N or 0) + 0.5)
        local anyHeld = false
        for _, p in ipairs(places) do if not p.road and p.held > 0 then anyHeld = true end end
        v.line:SetShown(N > 0 and anyHeld)
        Book.Box(v.line, lx - 1, 340 + RT, lx + 1, 352 + RT + 4 * 24 + 4)
        Set(v.note, not anyHeld and "Recorded from this version on: which bases your side held." or N > 0 and ("The upright line: your rate in all matches, %s."):format(BG.Pct(W / N)) or "")
        Put(v.note, 606, 486 + RT, "l")
        return 486 + RT + 18
    end,
    title = "The bases",
}

-- Win rates: every condition, filtered and sorted; on the right, each
-- against your own rate.
local KINDS = {
    { "All" }, { "Bases", { "held:", "first:", "claim" } }, { "Company", { "guild", "noguild", "mate:" } },
    { "Time", { "eve", "day", "sit1", "sitn" } }, { "Grudges", { "grudge" } },
}
local SORTS = { "Highest", "Lowest", "Most matches" }
local function OfKind(key, kind)
    local pre = KINDS[kind][2]
    if not pre then return true end
    for _, p in ipairs(pre) do if key:sub(1, #p) == p then return true end end
    return false
end
V.win = {
    Build = function(L, R)
        local v = {}
        v.kinds = Choices(L, (function() local l = {} for i, k in ipairs(KINDS) do l[i] = k[1] end return l end)(),
            function(i) state.winKind = i ns.Chron.Render() end)
        v.card = RCard(L)
        -- art director: one row of controls, no figure twice. The card: the
        -- filter and each condition against your rate. The right page: where
        -- you stand, and what's still counting.
        v.note = LG.Lines(L, 13, FADED)
        v.rows = {}
        for i = 1, 14 do
            v.rows[i] = { label = Str(L, "friz", 12, INK), bar = Solid(L, RUBRIC, 0.85, 2), fs = Str(L, "friz", 11, INK) }
        end
        v.mid = Solid(L, INK, 0.9, 3)
        v.none = Str(L, "gari", 14, FADED)
        v.s1 = LG.Sub(R)
        v.tiles = {}
        for i = 1, 3 do v.tiles[i] = BG.Tile(R) end
        v.box = BG.WonBox(R, { 602, 214 + RT, 984, 330 + RT }, 99)   -- centred on 793 (A1)
        v.box.title = "STILL COUNTING"
        v.note2 = LG.Lines(R, 13, FADED)
        return v
    end,
    Lay = function(v)
        local kind = state.winKind or 1
        v.card:Set(96, GT.top, 502, GT.rule)
        v.kinds:Set(kind, CX, 220, 96, 502)
        local own, rows = Stats.WonWith(KEY)
        local out, short = {}, {}
        for _, c in ipairs(rows) do
            if OfKind(c.key, kind) then if c.short then short[#short + 1] = c else out[#out + 1] = c end end
        end
        table.sort(out, function(a, b) if a.rate ~= b.rate then return a.rate > b.rate end return a.key < b.key end)
        table.sort(short, function(a, b) if a.n ~= b.n then return a.n > b.n end return a.key < b.key end)
        -- the card: each condition against your rate, highest first
        local y = v.note:Set(("A bar runs from your rate, %s (the upright line), to your rate when that was true."):format(
            own.rate and BG.Pct(own.rate) or "\226\128\147"), 112, 258, 370, 17, "l")
        local mid, half = 410, 50
        local top = y + 18
        local k, dmax = 0, 0.1
        for _, c in ipairs(out) do dmax = math.max(dmax, math.abs(c.rate - (own.rate or 0))) end
        local step = math.max(22, math.min(32, math.floor((584 - top) / math.max(1, #out))))
        for _, c in ipairs(out) do
            if k < #v.rows then
                k = k + 1
                local r = v.rows[k]
                local yy = top + (k - 1) * step
                local label = c.label
                while #label > 4 and Book.Measure("friz", 12, label) > mid - half - 124 do label = LG.Shorten(label) end
                Set(r.label, label) Put(r.label, 112, yy, "l") r.label:Show()
                local d = c.rate - (own.rate or 0)
                local w = math.floor(half * math.abs(d) / dmax + 0.5)
                local col = d >= 0 and BG.GOOD or BG.BAD
                r.bar:SetColorTexture(col[1] / 255, col[2] / 255, col[3] / 255, 0.85)
                r.bar:SetShown(w > 0)
                if d >= 0 then Book.Box(r.bar, mid, yy - 12, mid + w, yy + 1) else Book.Box(r.bar, mid - w, yy - 12, mid, yy + 1) end
                Set(r.fs, BG.Pct(c.rate)) Book.Color(r.fs, BG.RateCol(c.rate)) r.fs:Show()
                Put(r.fs, 482, yy, "r")
            end
        end
        for i = k + 1, #v.rows do local r = v.rows[i] r.label:Hide() r.bar:Hide() r.fs:Hide() end
        v.mid:SetShown(k > 0)
        Book.Box(v.mid, mid - 1, top - 18, mid + 1, top + (math.max(1, k) - 1) * step + 6)
        v.none:SetShown(k == 0)
        if k == 0 then Set(v.none, ("No condition here has %d matches yet."):format(Stats.MIN)) Put(v.none, 112, top, "l") end
        -- right: where you stand, what's still counting
        v.s1:Set("Where you stand", 606, 100 + RT, 986)
        BG.Tiles(v.tiles, { { "YOUR RATE", own.rate and BG.Pct(own.rate) or nil, BG.RateCol(own.rate) },
            { "COUNTED", tostring(#out) }, { "STILL COUNTING", tostring(#short) } }, 606, 130 + RT, 3, 130, 44)
        v.box:Set(own, short)
        v.note2:Set(("A condition is counted once %d matches share it. Until then it waits here with how many it has."):format(Stats.MIN),
            606, 354 + RT, 380, 18, "l")
    end,
    title = "Win rates", plate = false,
}

-- Times: how long they ran (left), when you fought (right).
local LENS = { { "Under 15m", 0, 900 }, { "15 to 20m", 900, 1200 }, { "20 to 25m", 1200, 1500 },
    { "25 to 30m", 1500, 1800 }, { "30m or more", 1800, math.huge } }
local DAYS = { "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday" }
V.times = {
    Build = function(L, R)
        local v = { lens = {}, hours = {}, days = {} }
        v.card = RCard(L)
        v.s1, v.s3 = LG.Sub(L), LG.Sub(R)
        for i = 1, #LENS do v.lens[i] = Bar(L) end
        v.tiles = {}
        for i = 1, 3 do v.tiles[i] = BG.Tile(L) end
        v.note = Str(L, "gari", 13, FADED)
        -- won % by length (art director: fill the card)
        v.wlHead = LG.Head(L, 10, FADED)
        v.wl = {}
        for i = 1, #LENS do v.wl[i] = { bar = Solid(L, BG.GOOD, 0.9, 3), pct = Str(L, "friz", 11, INK), lbl = Str(L, "friz", 11, FADED) } end
        v.wlBase, v.wlMid = Solid(L, FADED, 0.5, 2), Solid(L, INK, 0.35, 2)
        for i = 1, 7 do v.days[i] = Bar(R) end
        v.note2 = Str(R, "gari", 13, FADED)
        -- the clock round: a column an hour, the won part in rubric
        v.s4 = LG.Sub(R)
        v.cols, v.wcols, v.ticks = {}, {}, {}
        for h = 1, 24 do v.cols[h] = Solid(R, FADED, 0.55, 2) v.wcols[h] = Solid(R, BG.GOOD, 0.95, 3) end
        for i = 1, 5 do v.ticks[i] = Str(R, "friz", 11, FADED) end
        v.base = Solid(R, FADED, 0.5, 1)
        return v
    end,
    Lay = function(v, list)
        local dec = {}
        for _, m in ipairs(list) do if Decided(m) and m.len and m.len > 0 then dec[#dec + 1] = m end end
        v.card:Set(96, GT.top, 502, GT.rule)
        v.s1:Set("How long they ran", 112, GT.top + 26, 482)
        local counts, max = {}, 0
        for i, b in ipairs(LENS) do
            local n, w = 0, 0
            for _, m in ipairs(dec) do if m.len >= b[2] and m.len < b[3] then n = n + 1 if m.res == "won" then w = w + 1 end end end
            counts[i] = { n, w }
            max = math.max(max, n)
        end
        for i, b in ipairs(LENS) do SetBar(v.lens[i], b[1], counts[i][1], counts[i][2], max, GT.top + 56 + (i - 1) * 24, -494) end
        local lo, hi, sum = nil, nil, 0
        for _, m in ipairs(dec) do lo, hi, sum = math.min(lo or m.len, m.len), math.max(hi or m.len, m.len), sum + m.len end
        BG.Tiles(v.tiles, { { "FASTEST", lo and BG.Mins(lo) or nil }, { "AVERAGE", #dec > 0 and BG.Mins(sum / #dec) or nil },
            { "LONGEST", hi and BG.Mins(hi) or nil } }, 112, GT.top + 196, 3, 128, 44)
        Set(v.note, "Matches played to the end. Green: the ones you won.")
        Put(v.note, 112, GT.top + 262, "l")
        v.wlHead:Set("WON BY LENGTH", 112, 494, "l")
        local by, hh, cw = 580, 46, 74
        Book.Box(v.wlBase, 112, by, 482, by + 1)
        local mid = by - math.floor(hh * 0.5)
        Book.Box(v.wlMid, 112, mid, 482, mid + 1)
        local short = { "under 15m", "15-20m", "20-25m", "25-30m", "30m+" }
        for i, e in ipairs(v.wl) do
            local n, w = counts[i][1], counts[i][2]
            local x = 112 + (i - 1) * cw
            local r = n > 0 and w / n or nil
            e.bar:SetShown(r ~= nil and r > 0)
            if r and r > 0 then
                local col = BG.RateCol(r)
                e.bar:SetColorTexture(col[1] / 255, col[2] / 255, col[3] / 255, 0.9)
                Book.Box(e.bar, x + 10, by - math.floor(hh * r), x + cw - 14, by)
            end
            Set(e.pct, r and BG.Pct(r) or "\226\128\147")
            Book.Color(e.pct, r and BG.RateCol(r) or FADED)
            Put(e.pct, x + cw / 2 - 2, by - math.floor(hh * (r or 0)) - 6, "m")
            Set(e.lbl, short[i]) Put(e.lbl, x + cw / 2 - 2, by + 16, "m")
        end
        v.s3:Set("The day", 606, 272 + RT, 986)
        counts, max = {}, 0
        for i = 1, 7 do
            local n, w = 0, 0
            for _, m in ipairs(list) do
                local wd = (tonumber(date("%w", m.at)) + 6) % 7 + 1
                if Decided(m) and wd == i then n = n + 1 if m.res == "won" then w = w + 1 end end
            end
            counts[i] = { n, w }
            max = math.max(max, n)
        end
        for i = 1, 7 do SetBar(v.days[i], DAYS[i], counts[i][1], counts[i][2], max, 302 + RT + (i - 1) * 24) end
        v.s4:Set("Hour by hour", 606, 100 + RT, 986)
        local hn, hw, hm = {}, {}, 1
        for h = 0, 23 do hn[h], hw[h] = 0, 0 end
        for _, m in ipairs(list) do
            if Decided(m) then
                local h = tonumber(date("%H", m.at))
                hn[h] = hn[h] + 1
                if m.res == "won" then hw[h] = hw[h] + 1 end
                hm = math.max(hm, hn[h])
            end
        end
        local cy1, ch, cw = 206 + RT, 80, 15
        Book.Box(v.base, 606, cy1, 606 + 24 * cw - 2, cy1 + 1)
        for h = 0, 23 do
            local x = 606 + h * cw
            local a = math.floor(ch * hn[h] / hm)
            local b = math.floor(ch * hw[h] / hm)
            v.cols[h + 1]:SetShown(a > 0) v.wcols[h + 1]:SetShown(b > 0)
            if a > 0 then Book.Box(v.cols[h + 1], x, cy1 - a, x + cw - 3, cy1) end
            if b > 0 then Book.Box(v.wcols[h + 1], x, cy1 - b, x + cw - 3, cy1) end
        end
        for i, h in ipairs({ 0, 6, 12, 18, 23 }) do
            Set(v.ticks[i], h == 23 and "11 pm" or h == 0 and "midnight" or h == 12 and "noon" or (h < 12 and (h .. " am") or ((h - 12) .. " pm")))
            Put(v.ticks[i], 606 + h * cw + (cw - 3) / 2, cy1 + 18, i == 1 and "l" or i == 5 and "r" or "m")
            if i == 1 then Put(v.ticks[i], 606, cy1 + 18, "l") elseif i == 5 then Put(v.ticks[i], 606 + 24 * cw - 3, cy1 + 18, "r") end
        end
        Set(v.note2, "By your own clock. Green: the matches you won.")
        Put(v.note2, 606, 486 + RT, "l")
        return 486 + RT + 18
    end,
    title = "When you fight",
}

-- A bare bar (no label, no count): track x0..x1, the matches, the won part.
local function MiniBar(b, n, won, max, x0, x1, y)
    b.label:Hide() b.count:Hide()
    Book.Box(b.track, x0, y - 9, x1, y)
    b.track:Show()
    local w = max > 0 and math.floor((x1 - x0) * n / max + 0.5) or 0
    b.fill:SetShown(w > 0) b.won:SetShown(won > 0 and w > 0)
    if w > 0 then Book.Box(b.fill, x0, y - 9, x0 + w, y) end
    if won > 0 and w > 0 then Book.Box(b.won, x0, y - 9, x0 + math.floor(w * won / n + 0.5), y) end
end
local function NoBar(b) b.label:Hide() b.count:Hide() b.track:Hide() b.fill:Hide() b.won:Hide() end

-- People: who fought beside you most, who you faced most, and the grudges
-- you met, by full name in their class's ink.
local function Name(full) return full end
V.people = {
    Build = function(L, R)
        local v = { mates = {}, foes = {}, gr = {} }
        v.card = RCard(L)
        -- (test13 B12: the right page held one line) beside you on the left,
        -- against you on the right: faced most, then grudges met
        v.s1, v.s2, v.s3 = LG.Sub(L), LG.Sub(R), LG.Sub(R)
        for i = 1, 12 do v.mates[i] = { name = Str(L, "friz", 13, INK), tag = Str(L, "friz", 11, RUBRIC), n = Str(L, "friz", 12, INK), bar = Bar(L) } end
        for i = 1, 5 do v.foes[i] = { name = Str(R, "friz", 13, INK), n = Str(R, "friz", 12, INK), bar = Bar(R) } end
        v.none1, v.none2 = Str(L, "gari", 14, FADED), Str(R, "gari", 14, FADED)
        v.k1 = Str(L, "gari", 13, FADED)
        v.note = LG.Lines(R, 13, FADED)
        for i = 1, 8 do v.gr[i] = { name = Str(R, "friz", 13, INK), side = Str(R, "friz", 12, FADED), n = Str(R, "friz", 12, INK),
            rule = Book.Solid(R, "ARTWORK", BG.LINE, BG.LINEA) } end
        -- a circle's leaders (3.9.0): three short boards on the right page
        v.lead = {}
        for i = 1, 4 do
            local b = { sub = LG.Sub(R), card = RCard(R), rows = {} }
            for j = 1, 3 do b.rows[j] = { rank = Str(R, "garb", 15, FADED), name = Book.Bold(Str(R, "friz", 13, INK)),
                n = Book.Bold(Str(R, "garb", 15, INK)), what = Str(R, "friz", 11, FADED) } end
            v.lead[i] = b
        end
        v.leadNote = LG.Lines(R, 13, FADED)
        return v
    end,
    Lay = function(v, list)
        local W = BG.Words()
        if W then return V.people.LayCircle(v, list, W) end
        v.s3:SetShown(true)
        for _, b in ipairs(v.lead) do b.sub:SetShown(false) b.card:SetShown(false)
            for _, r in ipairs(b.rows) do r.rank:Hide() LG.Show(r.name, false) LG.Show(r.n, false) r.what:Hide() end end
        v.leadNote:Hide()
        -- beside you
        local M = {}
        for _, m in ipairs(list) do
            for _, name in ipairs(m.team or {}) do
                local e = M[name] or { name = name, n = 0, w = 0, c = m.teamC and m.teamC[name] }
                M[name] = e
                e.n = e.n + 1
                if m.res == "won" then e.w = e.w + 1 end
                e.c = e.c or (m.teamC and m.teamC[name])
            end
        end
        local mates = {}
        for _, e in pairs(M) do if e.n >= 2 then mates[#mates + 1] = e end end
        table.sort(mates, function(a, b) if a.n ~= b.n then return a.n > b.n end return a.name < b.name end)
        v.s1:Set("Beside you most", 112, GT.top + 26, 482)
        local inGuild = ns.Roster and ns.Roster.Known
        for i, r in ipairs(v.mates) do
            local e = mates[i]
            r.name:SetShown(e ~= nil) r.n:SetShown(e ~= nil)
            local g = e and inGuild and inGuild(e.name)
            r.tag:SetShown(g and true or false)
            if e then
                local y = GT.top + 54 + (i - 1) * 22
                Set(r.name, Name(e.name)) Book.Color(r.name, BG.ClassCol(e.c)) Put(r.name, 112, y, "l")
                Book.HoverName(r.name, e.c and Book.WhoIs(Name(e.name), e.c) or nil)
                if g then Set(r.tag, "guild") Put(r.tag, 112 + Wpx(r.name) + 6, y, "l") end
                Set(r.n, ("%d \194\183 won %d"):format(e.n, e.w)) Put(r.n, 482, y, "r")
                MiniBar(r.bar, e.n, e.w, mates[1].n, 300, 400, y)
            else NoBar(r.bar) end
        end
        v.k1:SetShown(#mates > 0)
        Set(v.k1, "The bars: matches side by side, green the ones you won.")
        local ky = GT.top + 54 + math.min(#mates, #v.mates) * 22 + 8
        Put(v.k1, 106, ky, "l")
        v.card:Set(96, GT.top, 502, GT.rule)
        v.none1:SetShown(#mates == 0)
        if #mates == 0 then Set(v.none1, "Those who fight beside you twice or more.") Put(v.none1, 112, GT.top + 54, "l") end
        -- grudges met, on either side
        local t = BG.Tally(list)
        local rows = {}
        for name, e in pairs(t.grudges) do rows[#rows + 1] = { name = name, e = e } end
        table.sort(rows, function(a, b) if a.e.n ~= b.e.n then return a.e.n > b.e.n end return a.e.last > b.e.last end)
        -- faced most (right page, first)
        local fy = 100 + RT
        v.s2:Set("Faced most", 606, fy, 986)
        local foes = Stats.Acquaintances(5)
        for i, r in ipairs(v.foes) do
            local e = foes[i]
            r.name:SetShown(e ~= nil) r.n:SetShown(e ~= nil)
            if e then
                local yy = fy + 28 + (i - 1) * 22
                Set(r.name, Name(e.n)) Book.Color(r.name, BG.ClassCol(e.c)) Put(r.name, 606, yy, "l")
                Book.HoverName(r.name, e.c and Book.WhoIs(Name(e.n), e.c) or nil)
                Set(r.n, ("against you %d \194\183 won %d"):format(e.met, e.won)) Put(r.n, 986, yy, "r")
                MiniBar(r.bar, e.met, e.won, foes[1].met, 766, 830, yy)
            else NoBar(r.bar) end
        end
        v.none2:SetShown(#foes == 0)
        if #foes == 0 then Set(v.none2, "Enemies you meet in three matches or more are written here.") Put(v.none2, 606, fy + 28, "l") end
        local gy = fy + 28 + math.max(1, #foes) * 22 + 30
        v.s3:Set("Grudges met", 606, gy, 986)
        local y = v.note:Set(#rows == 0 and "No one you hold a grudge against has fought here with you."
            or ("In %d of %s. A grudge can be on either side: against you, or on your own team."):format(t.grudged,
                BG.Plural(t.n, "match", "matches")), 606, gy + 26, 380, 18, "l")
        for i, r in ipairs(v.gr) do
            local e = rows[i]
            r.name:SetShown(e ~= nil) r.side:SetShown(e ~= nil) r.n:SetShown(e ~= nil) r.rule:SetShown(e ~= nil and i < #rows)
            if e then
                local yy = y + 14 + (i - 1) * 24
                local g = ns.Grudge and ns.Grudge.Get and ns.Grudge.Get(e.name)
                local cls = (g and g.class) or (ns.SampleGrudgeClass and ns.SampleGrudgeClass[e.name])
                Set(r.name, Name(e.name)) Book.Color(r.name, BG.ClassCol(cls)) Put(r.name, 606, yy, "l")
                Book.HoverName(r.name, cls and Book.WhoIs(Name(e.name), cls) or nil)
                local bits = {}
                if e.e.foe > 0 then bits[#bits + 1] = ("against you %d"):format(e.e.foe) end
                if e.e.mate > 0 then bits[#bits + 1] = ("with you %d"):format(e.e.mate) end
                Set(r.side, table.concat(bits, " \194\183 ")) Put(r.side, 900, yy, "r")
                Set(r.n, ("won %d"):format(e.e.won or 0)) Put(r.n, 986, yy, "r")
                Book.Box(r.rule, 604, yy + 8, 978, yy + 9)
            end
        end
        local shown = math.min(#rows, #v.gr)
        return shown > 0 and (y + 14 + (shown - 1) * 24 + 22) or y + 4
    end,
    title = "Against you",
}

-- People in a circle: the players, most matches first (yours tagged),
-- whom the circle faced most, and on the right three boards: most
-- matches, most wins, most bases taken.
function V.people.LayCircle(v, list, W)
    local members = Stats.Members(KEY)
    v.s1:Set(W.Poss .. " players", 112, GT.top + 26, 482)
    for i, r in ipairs(v.mates) do
        local e = members[i]
        r.name:SetShown(e ~= nil) r.n:SetShown(e ~= nil)
        r.tag:SetShown(e ~= nil and e.mine == true)
        if e then
            local y = GT.top + 54 + (i - 1) * 22
            Set(r.name, BG.Who(e.who)) Book.Color(r.name, BG.ClassCol(e.c)) Put(r.name, 112, y, "l")
            Book.HoverName(r.name, e.c and Book.WhoIs(BG.Who(e.who), e.c, { key = e.who }) or nil)
            if e.mine then Set(r.tag, "you") Put(r.tag, 112 + Wpx(r.name) + 6, y, "l") end
            Set(r.n, ("%d \194\183 won %d"):format(e.n, e.w)) Put(r.n, 482, y, "r")
            MiniBar(r.bar, e.n, e.w, members[1].n, 300, 400, y)
        else NoBar(r.bar) end
    end
    v.k1:SetShown(#members > 0)
    Set(v.k1, "The bars: each player's matches, green the ones won.")
    Put(v.k1, 106, GT.top + 54 + math.min(#members, #v.mates) * 22 + 8, "l")
    v.card:Set(96, GT.top, 502, GT.rule)
    v.none1:SetShown(#members == 0)
    if #members == 0 then Set(v.none1, "No match shared here yet.") Put(v.none1, 112, GT.top + 54, "l") end
    -- faced most: the circle's
    local fy = GT.top + 54 + math.max(1, math.min(#members, #v.mates)) * 22 + 48
    v.s2:Set("Faced most", 112, fy, 482)
    local foes = Stats.Acquaintances(5)
    for i, r in ipairs(v.foes) do
        local e = foes[i]
        r.name:SetShown(e ~= nil) r.n:SetShown(e ~= nil)
        if e then
            local y = fy + 28 + (i - 1) * 22
            Set(r.name, e.n) Book.Color(r.name, BG.ClassCol(e.c)) Put(r.name, 112, y, "l")
            Book.HoverName(r.name, e.c and Book.WhoIs(e.n, e.c) or nil)
            Set(r.n, ("met %d \194\183 won %d"):format(e.met, e.won)) Put(r.n, 482, y, "r")
            MiniBar(r.bar, e.met, e.won, foes[1].met, 272, 336, y)
        else NoBar(r.bar) end
    end
    v.none2:SetShown(#foes == 0)
    if #foes == 0 then Set(v.none2, "Enemies met in three matches.") Put(v.none2, 112, fy + 28, "l") end
    -- the right page: grudges are yours alone; the leaders instead
    v.s3:SetShown(false) v.note:Hide()
    for _, r in ipairs(v.gr) do r.name:Hide() r.side:Hide() r.n:Hide() r.rule:Hide() end
    -- what the left page's table doesn't already say (art director, r7:
    -- matches and wins there would repeat it)
    local boards = {
        { "Most killing blows", function(e) return e.kb end, "blows" },
        { "Most healing", function(e) return e.heal end, "healed" },
        { "Most bases taken", function(e) return e.a end, "taken" },
        { "Most bases saved", function(e) return e.df end, "saved" },
    }
    -- each board a card like the left page's, its head inside it; four
    -- from the Fields' top line (158) down
    local y = 158
    for i, b in ipairs(v.lead) do
        local bd = boards[i]
        local sorted = {}
        for _, e in ipairs(members) do if bd[2](e) > 0 then sorted[#sorted + 1] = e end end
        table.sort(sorted, function(a, c) local x, z = bd[2](a), bd[2](c) if x ~= z then return x > z end return a.who < c.who end)
        b.sub:Set(bd[1], 604, y + 24, 982)
        b.sub:SetShown(true)
        local top = y + 22
        for j, r in ipairs(b.rows) do
            local e = sorted[j]
            r.rank:SetShown(e ~= nil) LG.Show(r.name, e ~= nil) LG.Show(r.n, e ~= nil) r.what:SetShown(e ~= nil)
            if e then
                local yy = top + 26 + (j - 1) * 22
                Set(r.rank, Book.Roman(j):upper()) Put(r.rank, 606, yy, "l")
                Set(r.name, BG.Who(e.who)) Book.Color(r.name, BG.ClassCol(e.c)) Put(r.name, 642, yy, "l")
                Book.HoverName(r.name, e.c and Book.WhoIs(BG.Who(e.who), e.c, { key = e.who }) or nil)
                Set(r.what, bd[3]) Put(r.what, 980, yy, "r")
                Set(r.n, BG.K(bd[2](e))) Put(r.n, 980 - Wpx(r.what) - 6, yy, "r")
            end
        end
        local rowsN = math.max(1, math.min(3, #sorted))
        local y1 = top + 26 + (rowsN - 1) * 22 + 14
        b.card:Set(590, y, 996, y1)
        y = y1 + 8
    end
    v.leadNote:Set("Each player's own figures, a match fought together counted for each.", 604, y + 16, 390, 18, "l")
end

local function BuildT(F)
    T = { views = {} }
    BG.PABT = T
    local L, R = F.L, F.R
    T.head = BG.Head(L, CX, G.head, true)
    T.sections = BG.Sections(L)
    T.tabs = Tabs(L, function(i) Pick(TABS[i][1]) end)
    -- the right page's heading, and the plate its charts sit on (test13 B3, B8)
    T.rhead = BG.Head(R, RCX, G.head)
    local under = CreateFrame("Frame", nil, R)
    under:SetAllPoints(R)
    under:SetFrameLevel(math.max(0, R:GetFrameLevel() - 1))
    T.rplate = Book.Plate(under, BG.RAISED)
    for _, tb in ipairs(TABS) do
        local fl, fr = CreateFrame("Frame", nil, L), CreateFrame("Frame", nil, R)
        fl:SetAllPoints(L) fr:SetAllPoints(R)
        local v = V[tb[1]].Build(fl, fr)
        v.fl, v.fr = fl, fr
        T.views[tb[1]] = v
    end
end

local function RenderT(F)
    local list = Stats.Matches(KEY)
    local key = state.tally or "basin"
    if not V[key] then key = "basin" end
    local W = BG.Words()
    T.head:Set("The Tally", "Arathi Basin \194\183 " .. (W and (W.who .. " \194\183 ") or "") .. BG.Plural(#list, "match", "matches"), ns.faction)
    T.sections:Set(KEY, "ABT", CX, G.sections.y)
    local labels, chosen = {}, 1
    for i, tb in ipairs(TABS) do labels[i] = tb[2] if tb[1] == key then chosen = i end end
    T.tabs:Set(labels, chosen)
    for name, v in pairs(T.views) do v.fl:SetShown(name == key) v.fr:SetShown(name == key) end
    -- a circle's People page is its leaders' boards, cards of their own
    local circlePeople = key == "people" and W
    T.rhead:Set(circlePeople and "The leaders" or V[key].title or "")
    local plate = V[key].plate ~= false and not circlePeople
    local foot = V[key].Lay(T.views[key], list)
    T.rplate:SetShown(plate)
    if plate then T.rplate:Column(RPLATE[1], foot and math.min(RPLATE[2], foot) or RPLATE[2], "R") end
end

BG.spreads.ABT = { Build = BuildT, Render = RenderT }

---------------------------------------------------------------------------
-- The Laurels (Joe, test11: "I don't know what the laurels mean ... I need
-- a more interesting way to look at this"): a case of medallions, the
-- basin's own or every field's; the one picked, on the right, told in full:
-- what it means, how to earn it, and the matches you earned it in.
---------------------------------------------------------------------------

-- Joe, test11: no "Arathi's own / Every field" toggle (the other fields
-- aren't drawn yet): every laurel the basin can give, in one case of 5 x 5
local GL = { intro = 206, xs = { 136, 216, 296, 376, 456 }, first = 272, step = 80, r = 15, name = 28, w = 78 }
BG.ABLGEO = GL

local LP

local function All()
    local out = {}
    for _, l in ipairs(Laurels.For(KEY)) do if l.bg ~= "*" then out[#out + 1] = l end end
    for _, l in ipairs(Laurels.For(KEY)) do if l.bg == "*" then out[#out + 1] = l end end
    return out
end

local function BuildL(F)
    LP = { cells = {} }
    BG.PABL = LP
    local L, R = F.L, F.R
    LP.head = BG.Head(L, CX, G.head, true)
    LP.sections = BG.Sections(L)
    LP.intro = LG.Lines(L, 14, FADED)
    for i = 1, 25 do
        local c = { medal = BG.Medal(L), ring = L:CreateTexture(nil, "OVERLAY"), name = LG.Lines(L, 12, INK) }
        c.ring:SetTexture(Book.ART .. "medal-arc")
        c.hot = LG.Hot(L, nil, function(self) state.laurel = self.key ns.Chron.Render() end)
        LP.cells[i] = c
    end
    -- the right page: the one picked
    LP.big = BG.Medal(R)
    LP.title = BG.Head(R, RCX, 300)
    LP.about = LG.Lines(R, 15, INK)
    LP.hsub, LP.rsub = LG.Sub(R), LG.Sub(R)
    LP.rule = Str(R, "friz", 13, INK)
    LP.steps = Str(R, "friz", 12, FADED)
    LP.bar = BG.StandBar(R)
    LP.prog = Str(R, "friz", 12, INK)
    LP.rec = Str(R, "friz", 13, INK)
    LP.ms = {}
    for i = 1, 4 do
        local hot = LG.Hot(R, nil, function(self) if self.m then BG.OpenMatch(self.m) end end)
        LP.ms[i] = { hot = hot, day = Str(R, "friz", 13, INK), line = Str(R, "gari", 14, INK) }
    end
end

-- What a laurel stands at for you: earned entry, step, value, next goal.
local function Where(l)
    local t = Stats.Total(KEY) or { n = 0, w = 0, best = 0, cols = {}, place = {} }
    local e = Stats.LaurelMap()[KEY .. ":" .. l.key]
    local step, v, goal
    if l.s then step, v, goal = Laurels.Step(l, t) end
    return e, step, v, goal
end

local function RenderL(F)
    local list = All()
    local got, all = 0, #list
    for _, l in ipairs(list) do if Where(l) then got = got + 1 end end
    local W = BG.Words()
    LP.head:Set("The Laurels", ("Arathi Basin \194\183 %s%d of %d earned"):format(W and (W.who .. " \194\183 ") or "", got, all), ns.faction)
    LP.sections:Set(KEY, "ABL", CX, G.sections.y)
    LP.intro:Set("Honours for deeds in battle. Some come in one match, some build over many. Pick one to read it.",
        CX, GL.intro, 380, 19)
    -- the chosen: the picked one, else the latest earned, else the first
    local chosen
    for _, l in ipairs(list) do if l.key == state.laurel then chosen = l end end
    if not chosen then
        local best
        for _, l in ipairs(list) do
            local e = Where(l)
            if e and (not best or (e.last or 0) > best[2]) then best = { l, e.last or 0 } end
        end
        chosen = best and best[1] or list[1]
    end
    for i, c in ipairs(LP.cells) do
        local l = list[i]
        if not l then
            c.medal:Hide() c.name:Hide() c.hot:Hide() c.ring:Hide()
        else
            local cx = GL.xs[(i - 1) % 5 + 1]
            local cy = GL.first + math.floor((i - 1) / 5) * GL.step
            local e, step, v, goal = Where(l)
            local earned = e ~= nil
            local tier = Laurels.Tier(l, earned and e.step or (step and step + 1) or nil)
            local on = l == chosen
            c.medal:Set(l.bg == "*" and "*" or KEY, tier, cx, cy, GL.r, { key = (not l.hidden or earned) and l.key or nil, reach = not earned,
                progress = (not earned and goal and v) and (v / goal) or nil, count = earned and l.f and e.n or nil,
                clear = on and GL.r + 5 or nil })
            local hidden = l.hidden and not earned
            c.name:Set(hidden and "Hidden" or l.name, cx, cy + GL.name, GL.w, 15)
            -- the one being read: a rubric ring and its name in rubric, as the Tally's picked
            -- base, so it never reads as an earned laurel's gilt (Joe, beta b9). Every earned
            -- medal has a gilt rim and a dark keyline now, so rubric shows on all of them. The
            -- ring is art (medal-arc.tga), not turned pieces, so it sits true in game.
            for _, fs in ipairs(c.name.strs) do Book.Color(fs, on and RUBRIC or earned and INK or FADED) end
            c.ring:SetShown(on)
            if on then
                BG.ArcCell(c.ring, 0, false, cx, cy, GL.r)
                local cr, cg, cb = Book.RGB(RUBRIC)
                c.ring:SetVertexColor(cr, cg, cb, 0.95)
            end
            c.hot.key = l.key
            Book.Box(c.hot, cx - 39, cy - GL.r - 6, cx + 39, cy + GL.name + 18)
            c.hot:Show()
        end
    end
    -- the right page
    local l = chosen
    local e, step, v, goal = Where(l)
    local earned = e ~= nil
    local hidden = l.hidden and not earned
    local tier = Laurels.Tier(l, earned and e.step or (step and step + 1) or nil)
    LP.big:Set(l.bg == "*" and "*" or KEY, tier, RCX, 196, 44, { key = (not hidden) and l.key or nil, reach = not earned,
        progress = (not earned and goal and v) and (v / goal) or nil })
    local name = hidden and "A hidden laurel" or (l.name .. (l.steps and earned and e.step and (" " .. Book.Roman(e.step):upper()) or ""))
    LP.title:Set(name, ("%s \194\183 %s"):format(tier or "", l.bg == "*" and "every field" or "Arathi Basin"))
    local y = LP.about:Set(hidden and "Its deed is told once you've done it." or (l.about or l.rule .. "."), RCX, 344, 380, 21)
    -- how to earn it
    y = y + 14
    LP.hsub:Set("How to earn it", 606, y, 996)
    y = y + 28
    Set(LP.rule, hidden and "Found in battle." or (l.rule .. (l.steps and "" or ".")))
    Put(LP.rule, 606, y, "l")
    LP.steps:SetShown(l.steps ~= nil and not hidden)
    if l.steps and not hidden then
        local bits = {}
        for i, s in ipairs(l.steps) do bits[i] = Book.Roman(i):upper() .. " at " .. s end
        Set(LP.steps, table.concat(bits, " \194\183 "))
        Put(LP.steps, 996, y, "r")
    end
    local reach = goal and v and not hidden
    if reach then
        y = y + 22
        LP.bar:Set(606, 900, y - 8, v / goal, 6)
        Set(LP.prog, ("%d of %d"):format(v, goal))
        Put(LP.prog, 996, y, "r")
        LP.prog:Show()
    else
        LP.bar:Hide() LP.prog:Hide()
    end
    -- your record with it (a circle's: whose, and who most)
    y = y + 36
    LP.rsub:Set(W and (W.Poss .. " record") or "Your record", 606, y, 996)
    y = y + 28
    local when = {}
    if l.f or W then
        for _, m in ipairs(Stats.Matches(KEY, nil, W ~= nil)) do
            for _, k in ipairs(m.laurels or {}) do if k == l.key then when[#when + 1] = m break end end
        end
    end
    local rec
    if not earned then rec = "Not earned yet."
    elseif l.f then
        rec = e.n > 1 and ("Earned %d times \194\183 first %s \194\183 latest %s"):format(e.n, BG.Day(e.first), BG.Day(e.last))
            or ("Earned once, %s"):format(BG.Day(e.last or e.first))
    else
        rec = ("Earned %s"):format(BG.Day(e.last or e.first)) .. (e.step and l.steps and (", step " .. Book.Roman(e.step):upper()) or "")
    end
    if W and earned and e.by then
        local players, most = 0, nil
        for who, n in pairs(e.by) do
            players = players + 1
            if not most or n > e.by[most] or (n == e.by[most] and who < most) then most = who end
        end
        rec = e.n > 1 and ("Earned %d times by %s \194\183 most by %s"):format(e.n, BG.Plural(players, "player", "players"), BG.Them(most))
            or ("Earned once, by %s, %s"):format(BG.Them(most), BG.Day(e.last or e.first))
    end
    Set(LP.rec, rec)
    Book.Color(LP.rec, earned and INK or FADED)
    Put(LP.rec, 606, y, "l")
    for i, r in ipairs(LP.ms) do
        local m = when[i]
        r.day:SetShown(m ~= nil) r.line:SetShown(m ~= nil) r.hot:SetShown(m ~= nil)
        if m then
            local yy = y + 24 + (i - 1) * 21
            Set(r.day, BG.Day(m.at)) Put(r.day, 606, yy, "l")
            local res = m.res == "won" and "won" or m.res == "lost" and "lost" or "left"
            local line = m.score and ("%s, %s to %s"):format(res, LG.Comma(m.score[1]), LG.Comma(m.score[2])) or res
            if W and m.who then line = BG.First(m.who) .. " \194\183 " .. line end
            Set(r.line, line)
            Put(r.line, 672, yy, "l")
            r.hot.m = m
            Book.Box(r.hot, 604, yy - 15, 996, yy + 6)
        end
    end
end

BG.spreads.ABL = { Build = BuildL, Render = RenderL }
