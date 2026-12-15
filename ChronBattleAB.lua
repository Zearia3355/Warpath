-- Warpath: the Battlegrounds tab's Arathi Basin spread (3.9.0)
-- 2A as round 6 recommends (docs/design/battlegrounds-ux.md):
--   left: the heading, the kicker (matches, won, lost, blows, deaths), the
--   basin's own map printed sepia as a plate with the five bases where they
--   stand and your figures on them (taken, saved, fell, won), the lens
--   under it (from ten matches; before that each base shows taken and
--   saved), "won with" (your rate, the strongest contrasts, the rest
--   scrolling), the laurel shelf, and the standing compacted to three lines;
--   right: Share, and every kept match in a framed sheet that scrolls.
-- Per-base figures are counts per base, never positions (data note,
-- section 11): nothing here is a pin, a haze or an area by another name.
local ADDON, ns = ...
local Book, LG, BG = ns.Book, ns.ChronLedger, ns.ChronBattle
local Battle, Stats, Laurels = ns.Battle, ns.BattleStats, ns.Laurels
local Put, Set, Str, Wpx = Book.Put, Book.Set, Book.Str, Book.Wpx
local INK, FADED, RUBRIC, SHADOW = Book.INK, Book.FADED, Book.RUBRIC, Book.SHADOW
local L0, LR, CX, R0, RR, RCX = LG.G.L0, LG.G.LR, LG.G.CX, LG.G.R0, LG.G.RR, LG.G.RCX

local KEY = "AB"

local G = {
    head = 120, kick = 154,
    -- the plate: 408 x 208 render px; crop: the map's fractions it shows
    plate = { x0 = L0, y0 = 166, x1 = L0 + 408, y1 = 374, crop = { 0.23, 0.24, 0.73, 0.64 } },
    foot = 392, lens = { y = 418, label = L0, x = L0 + 44 },
    won = { sub = 444, rect = { L0, 452, LR, 560 }, win = { L0 + 4, 456, LR - 14, 556 }, cord = { LR - 8, 462, 550 },
            first = 474, step = 22 },
    shelf = { y = 584, x0 = L0 + 22, x1 = LR - 10 },
    rep = { name = 621, bar = 627, est = 647 },
    -- right: the matches
    sheet = { R0, 146, RR, 612 }, win = { R0 + 4, 150, RR - 14, 608 }, cord = { RR - 8, 156, 602 },
    heads = 172, first = 198, step = 26,
    col = { date = R0 + 10, res = R0 + 56, len = R0 + 164, kbd = R0 + 208, bases = R0 + 252, laurel = R0 + 264 },
    detail = 632,
}
BG.ABGEO = G

local LENS = { { "t", "Taken" }, { "s", "Saved" }, { "f", "Fell" }, { "w", "Won" } }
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

local function BuildLeft(L)
    LG.Heading(L, "Arathi Basin", CX, G.head)
    P.kick = LG.Kicker(L, 12)
    P.map = CreateFrame("Frame", nil, L)
    P.map:SetAllPoints(L)
    P.marks = CreateFrame("Frame", nil, L)
    P.marks:SetAllPoints(L)
    P.marks:SetFrameLevel(P.map:GetFrameLevel() + 2)
    P.bases = {}
    for _, p in ipairs(Battle.PLACES[KEY]) do
        local x, y = At(p.x, p.y)
        P.bases[p.key] = {
            mark = Book.Diamond(P.marks, x, y, 6, RUBRIC, INK, "OVERLAY"),
            ring = LG.Ring(P.marks, 28, "OVERLAY"),
            name = Book.Caps(P.marks, "friz", 12, INK, { track = 0.6, layer = "OVERLAY" }),
            fig = Book.Bold(Str(P.marks, "garb", 20, INK, "OVERLAY")),
            fell = Str(P.marks, "gari", 13, Book.FADED2, "OVERLAY"),
            x = x, y = y, p = p,
        }
    end
    P.foot = Str(L, "gari", 14, Book.FADED2)
    P.show = Str(L, "friz", 14, FADED)
    P.lens = {}
    for i, l in ipairs(LENS) do
        local b = ns.Plaque.New(L, ns.Plaque.G, l[1], l[2])
        b:SetScript("OnClick", function(self)
            lens = self.value
            ns.UISound("IG_MAINMENU_OPTION_CHECKBOX_ON", 856)
            ns.Chron.Render()
        end)
        P.lens[i] = b
    end
    P.wonSub = LG.Sub(L)
    P.won = BG.WonBox(L, G.won)
    P.medals, P.medalHot = {}, {}
    P.shelfNone = Str(L, "gari", 14, Book.FADED2)
    P.repName = Str(L, "friz", 14, INK)
    P.repStand = Str(L, "gari", 14, INK)
    P.repBar = BG.StandBar(L)
    P.repEst = Str(L, "gari", 14, Book.FADED2)
end

local function BuildRight(R)
    LG.Heading(R, "The Matches", RCX, G.head)
    P.share = BG.ShareButton(R, function(self)
        local m = P.chosen
        if m then BG.ShareMenu(self, "Share this match", BG.MatchLine(m))
        else BG.ShareMenu(self, "Share Arathi Basin", BG.FieldLine(KEY)) end
    end, function() return P.chosen and "Share this match" or "Share Arathi Basin" end)
    P.sheet = Book.Sheet(R, G.sheet, G.win, G.cord)
    P.sheet.step = G.step
    local ch, ox, oy = P.sheet.child, G.win[1], G.win[2]
    P.o = { ch, ox, oy }
    P.heads = {}
    for i = 1, 6 do P.heads[i] = LG.Head(ch, 10, FADED) end
    P.rows = {}
    P.none = Str(ch, "gari", 15, Book.FADED2)
    P.detail = LG.Lines(R, 14, Book.FADED2)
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
            for k, P_ in pairs(m.place) do
                if P_.t > 0 then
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

local function LayPlate(t, matches)
    local p = G.plate
    local i = Book.WorldPrint(Art, 1, p.crop, p.x0, p.y0, p.x1 - p.x0, p.y1 - p.y0, P.map, { map = 1461, frac = true })
    for k = i, #P.art do P.art[k]:Hide() end
    local n = t and t.n or 0
    local useLens = n >= Stats.MIN
    local won = WonAt(matches)
    -- your base: where you spent the most time
    local most, mostSecs = nil, 0
    for k, T in pairs(t and t.place or {}) do if (T.secs or 0) > mostSecs then most, mostSecs = k, T.secs end end
    local sum = 0
    for key, b in pairs(P.bases) do
        local T = t and t.place[key] or {}
        b.name:Set(b.p.name:upper(), b.x + 11, b.y - 3, "l")
        local fig, fell
        if n == 0 then
            fig = nil
        elseif not useLens then
            fig = (T.t or 0) .. " \194\183 " .. (T.s or 0)
            if (T.f or 0) > 0 then fell = "fell " .. T.f end
            sum = sum + (T.t or 0)
        elseif lens == "w" then
            local e = won[key]
            fig = e and e.n >= Stats.MIN and BG.Pct(e.won / e.n) or "\226\128\147"
            if e and e.n < Stats.MIN then fell = e.n .. " so far" end
        else
            local v = T[lens] or 0
            fig = v > 0 and tostring(v) or "\226\128\147"
            sum = sum + v
        end
        LG.Show(b.fig, fig ~= nil)
        if fig then
            Set(b.fig, fig)
            Put(b.fig, b.x + 11, b.y + 17, "l")
        end
        b.fell:SetShown(fell ~= nil)
        if fell then
            Set(b.fell, fell)
            Put(b.fell, b.x + 15 + (fig and Wpx(b.fig) or 0), b.y + 16, "l")
        end
        b.ring:SetShown(key == most)
        if key == most then b.ring:Set(b.x, b.y, 10, Book.GILT, 0.95, 1.6) end
    end
    -- the plate's foot: what it shows, and the total with what's unplaced
    local un = t and t.unplaced or 0
    local text
    if n == 0 then
        text = "Your figures are written in after your first match."
    elseif not useLens then
        text = ("Taken \194\183 saved at each base; %d taken in all"):format(sum)
            .. (un > 0 and (" (" .. un .. " unplaced)") or "")
    elseif lens == "w" then
        text = "Won: your rate in the matches you took each base"
    else
        local word = lens == "t" and "Taken" or lens == "s" and "Saved" or "Fell"
        text = ("%s: %d in all matches"):format(word, sum) .. ((lens ~= "f" and un > 0) and (" (" .. un .. " unplaced)") or "")
    end
    if most then text = text .. "; ringed: where you spend most time" end
    Set(P.foot, text)
    Put(P.foot, CX, G.foot, "m")
    P.foot:Show()
    -- the lens: Settings' plaques, from ten matches
    P.show:SetShown(useLens)
    for _, b in ipairs(P.lens) do b:SetShown(useLens) end
    if useLens then
        Set(P.show, "Show")
        Put(P.show, G.lens.label, G.lens.y, "l")
        for _, b in ipairs(P.lens) do b:SetChecked(b.value == lens) end
        ns.Plaque.Lay(P.lens, ns.Plaque.G, G.lens.x, LR, G.lens.y)
        for _, b in ipairs(P.lens) do b:Paint(b) end
    end
end

---------------------------------------------------------------------------
-- The laurel shelf and the standing
---------------------------------------------------------------------------

local function Medal(i)
    if not P.medals[i] then
        P.medals[i] = BG.Medal(P.marks)
        local hot = ns.ChronLedger.Hot(P.marks, function(self)
            local e = self.e
            if not e then return false end
            LG.Tip(e.l.name .. (e.step and e.l.steps and (" " .. Book.Roman(e.step):upper()) or ""), 1, 0.82, 0)
            local goal = e.l.steps and e.l.steps[e.step or 1]
            LG.Tip(e.l.rule .. (goal and (": " .. goal) or "") .. ".", 0.9, 0.9, 0.9, true)
            if e.reach then
                LG.Tip(("%d of %d"):format(e.v, e.goal), 0.8, 0.8, 0.8)
            else
                LG.Tip(("Earned %s, the latest %s"):format(e.e.n > 1 and LG.Times(e.e.n) or "once", BG.Day(e.e.last)),
                    0.8, 0.8, 0.8)
            end
        end)
        P.medalHot[i] = hot
    end
    return P.medals[i], P.medalHot[i]
end

-- Earned laurels set by hand along a gently rising line, biggest first,
-- then the next one in reach, faint. Never an even row.
local RISE = { 0, -3, -5, -4, -8, -9, -7, -11, -12, -10, -13, -14 }
local function LayShelf()
    local s = G.shelf
    local earned = Laurels.Earned(KEY)
    local list = {}
    for _, e in ipairs(earned) do list[#list + 1] = e end
    local nx = Laurels.Next(KEY)
    if nx then
        list[#list + 1] = { l = nx.l, reach = true, v = nx.v, goal = nx.goal, step = nx.step + 1,
            tier = Laurels.Tier(nx.l, nx.step + 1) }
    end
    local x, shown = s.x0, 0
    for i, e in ipairs(list) do
        local m, hot = Medal(i)
        local r = (Book.ARTS and BG.MEDAL[e.tier] or BG.MEDAL.common).r + (e.tier == "rare" and 3 or 0)
        if x + r > s.x1 then m:Hide() hot:Hide() else
            local y = s.y + (RISE[i] or -14) + (e.tier == "common" and 3 or e.tier == "rare" and -2 or 0)
            m:Set(e.tier, e.e and e.e.n, x + r, y, e.reach)
            hot.e = e
            Book.Box(hot, x, y - r, x + 2 * r, y + r)
            hot:Show()
            shown = shown + 1
            x = x + 2 * r + ((e.e and e.e.n or 0) > 1 and 26 or 9) + (i % 3 == 0 and 4 or 0)
        end
    end
    for i = #list + 1, #P.medals do P.medals[i]:Hide() P.medalHot[i]:Hide() end
    P.shelfNone:SetShown(#earned == 0)
    if #earned == 0 then
        Set(P.shelfNone, nx and "No laurel yet; the next in reach, faint:" or "Laurels are earned in battle.")
        Put(P.shelfNone, nx and LR - 6 or CX, s.y + 5, nx and "r" or "m")
    end
end

local function LayRep()
    local r = Stats.RepEstimate(KEY)
    local rep = r.rep
    local g = G.rep
    if not rep then
        Set(P.repName, "Your side's faction here: not yet met")
        Put(P.repName, L0, g.name, "l")
        P.repStand:Hide() P.repBar:Hide() P.repEst:Hide()
        return
    end
    Set(P.repName, rep.name or "")
    Put(P.repName, L0, g.name, "l")
    local stand = Stats.StandingName(rep.reaction)
    local ex = r.est == "exalted"
    Set(P.repStand, ex and stand or ("%s, %s / %s"):format(stand, LG.Comma(rep.cur - rep.lo), LG.Comma(rep.hi - rep.lo)))
    Put(P.repStand, LR, g.name, "r")
    P.repStand:Show()
    if ex then P.repBar:Hide() else
        P.repBar:Set(L0, LR, g.bar, (rep.hi > rep.lo) and (rep.cur - rep.lo) / (rep.hi - rep.lo) or 1, 4)
    end
    local nextName = Stats.StandingName((rep.reaction or 4) + 1)
    local est = r.est
    local text
    if ex then text = "Exalted: there is no higher standing."
    elseif est == "few" then text = "An estimate of the matches to " .. nextName .. " comes after 3 matches."
    elseif est == "none" then text = "Your recent matches here gave no reputation."
    elseif type(est) == "table" then
        if est.only then
            text = ("About %d matches to %s if you keep %s."):format(est.n, nextName, est.only)
        else
            text = ("About %d matches to %s"):format(est.n, nextName)
            if est.win ~= est.lose then
                text = text .. (" (%d if you win them all, %d if you lose them all)"):format(est.win or est.n, est.lose or est.n)
            end
            text = text .. "."
        end
    end
    P.repEst:SetShown(text ~= nil)
    if text then
        Set(P.repEst, text)
        Put(P.repEst, L0, g.est, "l")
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
    r = { frame = f, band = Book.Solid(f, "BACKGROUND", LG.BAND, 0.14), date = Str(f, "gari", 15, INK),
        res = Str(f, "friz", 15, INK), len = Str(f, "gari", 15, INK), kbd = Str(f, "gari", 15, INK),
        bases = Str(f, "gari", 15, INK), lname = Str(f, "friz", 12, INK), medal = BG.Medal(f, ch, ox, oy) }
    P.rows[i] = r
    return r
end

local function LayMatches(matches)
    local ch, ox, oy = P.o[1], P.o[2], P.o[3]
    local c = G.col
    local sheet = P.sheet
    sheet:Clear()
    local heads = { { "DATE", c.date, "l" }, { "RESULT", c.res, "l" }, { "LENGTH", c.len, "r" }, { "KB/D", c.kbd, "r" },
        { "BASES", c.bases, "r" }, { "LAUREL", c.laurel, "l" } }
    for i, h in ipairs(heads) do
        P.heads[i]:Set(h[1], h[2], G.heads, h[3], ch, ox, oy)
    end
    local pickAt = BG.state.pick[KEY]
    P.chosen = nil
    local y = G.first
    for i, m in ipairs(matches) do
        local r = Row(i)
        if pickAt and m.at == pickAt then P.chosen = m end
        r.frame.m = m
        Set(r.date, BG.Day(m.at))
        Put(r.date, c.date, y, "l", ch, ox, oy)
        Set(r.res, BG.Res(m))
        Book.Color(r.res, m.res == "won" and RUBRIC or m.res == "left" and FADED or INK)
        Put(r.res, c.res, y, "l", ch, ox, oy)
        Set(r.len, BG.Mins(m.len) or "\226\128\147")
        Put(r.len, c.len, y, "r", ch, ox, oy)
        Set(r.kbd, m.kb and (m.kb .. " / " .. (m.d or 0)) or "\226\128\147")
        Put(r.kbd, c.kbd, y, "r", ch, ox, oy)
        local a, d = m.cols and m.cols[Battle.ASSAULTED], m.cols and m.cols[Battle.DEFENDED]
        Set(r.bases, a and (a .. " \194\183 " .. (d or 0)) or "\226\128\147")
        Put(r.bases, c.bases, y, "r", ch, ox, oy)
        local lk = m.laurels and m.laurels[1]
        local l = lk and Laurels.BY[lk]
        if l then
            local e = Battle.Store().laurels[KEY .. ":" .. lk]
            local tier = Laurels.Tier(l, e and e.step)
            r.medal:Set(tier, nil, c.laurel + 6, y - 5, false, 6)
            local name = l.name .. (#m.laurels > 1 and (" +" .. (#m.laurels - 1)) or "")
            while #name > 4 and Book.Measure("friz", 12, name) > RR - 20 - (c.laurel + 16) do name = LG.Shorten(name) end
            Set(r.lname, name)
            Put(r.lname, c.laurel + 16, y - 1, "l", ch, ox, oy)
            r.lname:Show()
        else
            r.medal:Hide()
            r.lname:Hide()
        end
        for _, fs in ipairs({ r.date, r.res, r.len, r.kbd, r.bases }) do fs:Show() end
        Book.Box(r.band, G.win[1], y - 19, G.win[3], y + 7, ch, ox, oy)
        Book.Box(r.frame, G.win[1], y - 19, G.win[3], y + 7, ch, ox, oy)
        sheet:Add(r.frame, y - 19 - oy, y + 7 - oy)
        r.frame:Show()
        y = y + G.step
    end
    for i = #matches + 1, #P.rows do P.rows[i].frame:Hide() end
    for i, m in ipairs(matches) do P.rows[i].band:SetShown(m == P.chosen) end
    P.none:SetShown(#matches == 0)
    if #matches == 0 then
        Set(P.none, "No match here yet. Each is written in when it ends.")
        Put(P.none, RCX, G.first + 10, "m", ch, ox, oy)
    end
    sheet:SetContent(#matches > 0 and (y - G.step + 10 - G.win[2]) or 0)
end

-- The chosen match (or the latest) in one or two plain lines under the sheet.
local function Detail(m)
    if not m then P.detail:Hide() return end
    local bits = { LG.Day(m.at, "short") .. ", " .. date("%H:%M", m.at) }
    local res = BG.Res(m):lower()
    if m.score and m.score[1] and m.res ~= "left" then
        bits[#bits + 1] = ("%s %s to %s"):format(res, LG.Comma(m.score[1]), LG.Comma(m.score[2]))
    else
        bits[#bits + 1] = res
    end
    if m.dmg then bits[#bits + 1] = LG.Comma(m.dmg) .. " damage, " .. LG.Comma(m.heal or 0) .. " healing" end
    if m.rep and m.rep ~= 0 then
        local rep = Battle.Rep(KEY)
        bits[#bits + 1] = ((rep and rep.name) or "reputation") .. " +" .. m.rep
    end
    if m.spare and m.spareAt then
        local p = Battle.PlaceBy(KEY, "key", m.spareAt)
        bits[#bits + 1] = ("saved the %s with %d s to spare"):format(p and p.name or "?", math.floor(m.spare))
    end
    if m.behind and m.res == "won" then bits[#bits + 1] = "won from " .. m.behind .. " behind" end
    local mates = Stats.Mates(m)
    if #mates > 0 then
        local names = {}
        for i, n in ipairs(mates) do if i <= 3 then names[#names + 1] = (ns.DisplayName and ns.DisplayName(n)) or n end end
        bits[#bits + 1] = "beside " .. table.concat(names, ", ") .. (#mates > 3 and (" and " .. (#mates - 3) .. " others") or "")
    end
    if m.late then bits[#bits + 1] = "joined late" end
    if m.partial then bits[#bits + 1] = "partly recorded" end
    P.detail:Set(table.concat(bits, " \194\183 "), RCX, G.detail, RR - R0 - 8, 18)
end

---------------------------------------------------------------------------
-- Render
---------------------------------------------------------------------------

local function Render(F)
    local t = Battle.Store() and Battle.Store().totals[KEY]
    local matches = Stats.Matches(KEY)
    if not t or t.n == 0 then
        P.kick:Set("No match fought here yet", CX, G.kick, 30, L0, LR)
    else
        P.kick:Set(("%s \194\183 won %d \194\183 lost %d \194\183 %s \194\183 %s"):format(BG.Plural(t.n, "match", "matches"),
            t.w, t.l, BG.Plural(t.kb, "blow", "blows"), BG.Plural(t.d, "death", "deaths")), CX, G.kick, 30, L0, LR)
    end
    LayPlate(t, matches)
    P.wonSub:Set("Won with", L0, G.won.sub, LR)
    local own, rows = Stats.WonWith(KEY)
    P.won:Set(own, rows)
    LayShelf()
    LayRep()
    LayMatches(matches)
    Detail(P.chosen or matches[1])
end

BG.spreads[KEY] = { Build = Build, Render = Render }
