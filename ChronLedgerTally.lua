-- Warpath: the Ledger's first spread (3.8.5): The Tally | Records
-- docs/design/chronicle-ledger.md, "1. The Tally | Records" (F1); restyled
-- for 3.8.5-test7 to the approved mock (review2 ledger round 13, the type
-- session's Tally).
local ADDON, ns = ...
local Book, LG = ns.Book, ns.ChronLedger
local Put, Set, Str, Wpx = Book.Put, Book.Set, Book.Str, Book.Wpx
local INK, FADED, RUBRIC = Book.INK, Book.FADED, Book.RUBRIC
local L0, LR, CX, R0, RR, RCX = LG.G.L0, LG.G.LR, LG.G.CX, LG.G.R0, LG.G.RR, LG.G.RCX

local myFull
ns.OnBind(function() myFull = ns.myFull end)

-- The approved mock's numbers, render px; y are baselines. The kicker sits
-- under the title. The eleven rows keep test6's quiet ones ("none yet":
-- Joe never agreed to hiding them), so they step 19 (the mock's 24 holds
-- only its seven) in four groups 6 px apart, and the medals sit under them
-- (Claude's call). Tier names at the mock's 13 px, the medal rows spanning
-- the safe rect: Friz in game is wider than the mock's stand-in.
local G = {
    -- on the page-top rule (Book.TOP): 14 px lower with the title (rows keep
    -- the book's 19 px rhythm, art director)
    kicker = { y = 168, px = 12, rules = 40 },
    great = { y = 219, px = 46, cap = 240, capPx = 11, rule = { 190, 257 } },
    -- 3.10 "this month" (stat keeper 3B): a small line under each caption,
    -- an arrow against the month before (green your way, rubric not). Room
    -- for it: the rows 8 px down (the figures stay: the account view's
    -- kicker takes two lines), taken back from the group gaps (6 -> 5), the
    -- air over the multi-kills (27 -> 25) and their medals' air under the
    -- heading (34 -> 31), so the streaks end where they did
    lately = { y = 253, px = 11, tri = 9, gap = 4, space = 4 },
    rows = { x0 = 106, x1 = 486, y = 274, step = 19, gap = 5, lpx = 16, vpx = 18, groups = { 3, 1, 4, 3 } },
    tiers = { after = 25, how = 14, medal = 31, name = 59, lh = 12, namePx = 13, next = 78, x0 = 96, x1 = 498 },   -- 81 (was 87): the streaks keep their room over the footer, rows at 19
    -- the streaks' grid: three columns, medal centres `first` and
    -- `first + pitch` below the sub-heading, names `gap` px right of a medal
    grid = { cols = 3, first = 28, pitch = 30, gap = 7 },
    -- 3.10 (stat keeper 1b): the records split in two, Fights | Nights, a
    -- pair of the game's buttons under the heading as My Lands' continents
    -- (a choice standing free on the page is a button, style guide 6c); the
    -- rows keep their 44 px and start a row lower (Joe: never tighter)
    rec = { head = Book.TOP.title, y = 218, x0 = 600, x1 = 992, lpx = 17, vpx = 19, dx = 612, dy = 18, dpx = 13,
            step = 44, plain = 30, bottom = 640, empty = 224, sw = { cx = 793, y = 174 } },
}
LG.TALLY = G

-- 3.10.1 (Joe 05:55Z Dec 19): the Slayer laurel, Warpath's own kill count at
-- 100, 500 and 1,000 (common, uncommon, rare). Art director 06:03Z: in the
-- Streaks grid's empty sixth cell (nothing moves, it fits at any count),
-- the BG laurels' medallion at the grid's size with their "blade" emblem (no
-- new art), "Slayer" beside it as its neighbours' names; before 100 its
-- neighbours' empty rings with the part done inked over the outer one.
-- One character's own: the account and circle views add several up, so
-- they show none (the cell stays empty there).
G.slayer = { slot = 6, arc = 48, arcW = 1.5, arcA = 0.85 }
LG.SLAYER = { key = "slayer", name = "Slayer", steps = { 100, 500, 1000 }, emblem = "blade",
    rule = "Enemy players killed in the world" }

local MULTI = { { "Double kill", 2, "2 kills" }, { "Triple kill", 3, "3 kills" }, { "Quad kill", 4, "4 kills" },
    { "Bloodbath", 5, "5 or more" } }
local STREAKS = { { "Bloodthirsty", 3 }, { "Rampage", 5 }, { "Warmonger", 10 }, { "Unstoppable", 15 },
    { "Legend of the Warpath", 20 } }
for _, t in ipairs(STREAKS) do t[1] = ns.Phrases.STREAKS[t[2]] or t[1] t[3] = t[2] .. " in a row" end

-- The Tally's rows: label, value, definition, "none yet" (else "none"), in
-- the mock's groups: the fight, the wilds, the road, the corpse runs
-- (Flights taken moved up beside the miles, as the mock has it).
local function TallyRows(s)
    local t = s.tally
    local function N(v) return v > 0 and LG.Comma(v) or nil end
    -- kills but no PvP death yet: said quietly, as the rows not counted yet
    -- (was an em dash)
    local kd = t.deaths > 0 and ("%.2f"):format(t.kills / t.deaths) or nil
    local kdQuiet = t.deaths == 0 and t.kills > 0 and "no deaths yet" or nil
    -- [6] the figure's key (a circle's log answers only some: LG.Answers)
    local yards, ghost = t.yards or 0, t.ghostYards or 0
    local rows = {
        { "Kill-death ratio", kd, "Kills for each PvP death.", nil, kdQuiet, "kd" },
        { "Different foes slain", N(t.foes), "How many different enemies you've slain.", nil, nil, "foes" },
        { "Kills avenged", N(t.avenged), "Kills that avenged your own fresh death.", nil, nil, "avenged" },
        { "Fell to the wilds", N(t.wilds), "Deaths not counted as PvP: to creatures, falls and the world.", nil, nil, "wilds" },
        { "Miles travelled", yards >= 1760 * 0.05 and LG.Comma(yards / 1760, 1) or nil, "Walked, ridden and flown.", nil, nil, "yards" },
        { "Flights taken", N(t.flights or 0), "Flights started at a flight master.", true, nil, "flights" },
        { "Enemies sighted", N(t.sightings or 0), "Enemy players seen.", nil, nil, "sightings" },
        { "Screenshots taken", N(t.shots or 0), "Kill screenshots, on every character.", nil, nil, "shots" },
        { "Corpse runs", N(t.runs or 0), "Walks back to your body.", true, nil, "runs" },
        { "Released at a spirit healer", N(t.spirit or 0), "Resurrections taken at a spirit healer.", true, nil, "spirit" },
        { "Miles walked as a ghost", ghost >= 1760 * 0.05 and LG.Comma(ghost / 1760, 1) or nil,
          "The length of your corpse runs.", true, nil, "ghostYards" },
    }
    -- a circle's definitions speak of the circle, not of you
    if s.circle then
        rows[2][3] = "How many different enemies were slain."
        rows[3][3] = "Kills that avenged the killer's own fresh death."
    end
    return rows
end

local P
local REC_GROUPS   -- the Records' two pages, filled in below

-- "Went your way" green and rubric (style guide 9.5: BG.GOOD / rubric).
local GOOD, BAD = { 34, 80, 26 }, RUBRIC

-- A small filled triangle from 1 px rows, pointing up or down (the
-- Chevron's way: too small for a texture to beat).
local Tri = {}
Tri.__index = Tri
local function NewTri(parent)
    local t = setmetatable({ rows = {} }, Tri)
    for i = 1, 5 do t.rows[i] = Book.Solid(parent, "ARTWORK", GOOD, 1) end
    return t
end
-- x: left edge, y: the baseline of the text it sits beside; 9 wide, 5 tall
-- (rows 9, 7, 5, 3, 1), centred on the small figures' x-height
function Tri:Set(up, col, x, y)
    local r, g, b = Book.RGB(col)
    for k = 0, 4 do
        local t = self.rows[k + 1]
        t:SetColorTexture(r, g, b, 1)
        local row = up and (y - 1 - k) or (y - 5 + k)
        Book.Box(t, x + k, row - 1, x + 9 - k, row)
        t:Show()
    end
end
function Tri:Hide() for _, t in ipairs(self.rows) do t:Hide() end end

local function Late(L)
    return { tri = NewTri(L), fig = Str(L, "friz", G.lately.px, INK), rest = Str(L, "friz", G.lately.px, Book.FADED2) }
end

-- Lay a "12 this month" (arrow first when there's a month to compare), with
-- its centre at cx ("m") or its right edge at cx ("r"). Returns its left edge.
local function LayLate(o, figure, cmp, good, cx, y, align)
    local g = G.lately
    Set(o.fig, figure)
    Set(o.rest, "this month")
    local col = cmp and (good and GOOD or BAD) or Book.FADED2
    Book.Color(o.fig, col)
    local tw = cmp and (g.tri + g.gap) or 0
    local w = tw + Wpx(o.fig) + g.space + Wpx(o.rest)
    local x = align == "r" and (cx - w) or (cx - w / 2)
    x = math.floor(x + 0.5)
    if cmp then o.tri:Set(cmp > 0, col, x, y) else o.tri:Hide() end
    Put(o.fig, x + tw, y, "l")
    Put(o.rest, x + tw + Wpx(o.fig) + g.space, y, "l")
    o.fig:Show() o.rest:Show()
    return x, w
end

local function KD(m)
    if m.d > 0 then return m.k / m.d end
    return nil
end

local function Tiers(F, n)
    local cols = {}
    for i = 1, n do
        cols[i] = { medal = LG.Medal(F.L), names = { Str(F.L, "friz", G.tiers.namePx, INK),
            Str(F.L, "friz", G.tiers.namePx, INK) },
            hot = LG.Hot(F.L, function(self)
                local T, BG = Book.Tip, ns.ChronBattle
                local at = BG and BG.LAUREL_ART and BG.LAUREL_ART[self.streak and "unfallen" or "blade"]
                if at then T.Emblem(T.Cell("laurels", at, 1024, 512, T.INK, 16)) end
                T.Title(self.title)
                T.What(self.streak and "Killing streak" or "Multi-kill")
                T.Rule()
                T.State(self.how)
                T.Rule()
                if (self.n or 0) > 0 then
                    T.Fig("Reached", T.Times(self.n), T.HEAD)
                    if self.last then T.Fig("Latest", T.Day(self.last)) end
                else T.State("Not reached yet", T.GREY) end
            end) }
        local c = cols[i]
        Book.Hover.Mark(c.hot, F.L, { at = function() return c.cx, c.cy, LG.MEDAL.r + 3 end })
    end
    return cols
end

-- A sub-heading, its note after it (small Friz) and a hairline to the
-- column's end.
local function TierHead(L)
    return { sub = LG.Sub(L), how = Str(L, "friz", G.tiers.how, Book.FADED2), rule = Book.Solid(L, "ARTWORK", FADED, 0.3) }
end
local function LayTierHead(h, title, how, y)
    local w = h.sub:Set(title, L0, y, nil)
    Set(h.how, how)
    Put(h.how, L0 + w + 12, y, "l")
    local a = math.floor(L0 + w + 12 + Wpx(h.how) + 10)
    h.rule:SetShown(a + 20 < LR)
    Book.Box(h.rule, a, y - 4, math.max(a + 0.01, LR), y - 3)
end

local function Build(F)
    P = {}
    LG.TALLY.P = P
    local L, R = F.L, F.R
    P.head = LG.Heading(L, "The Tally", CX, LG.G.head.y)
    P.kicker = LG.Kicker(L, G.kicker.px)
    P.great, P.caps = {}, {}
    local third = (LR - L0) / 3
    for i = 1, 3 do
        P.great[i] = Book.Bold(Str(L, "garb", G.great.px, INK))
        P.caps[i] = LG.Head(L, G.great.capPx, FADED)
        if i > 1 then
            local x = math.floor(L0 + third * (i - 1))
            Book.Rect(L, "ARTWORK", RUBRIC, 0.35, x, G.great.rule[1], x + 1, G.great.rule[2])
        end
    end
    P.late, P.lateHot = {}, {}
    local function LateTip(self)
        if not self.lines then return false end
        LG.RowTip(self.title, nil, self.lines)
    end
    for i = 1, 3 do
        P.late[i] = Late(L)
        P.lateHot[i] = LG.Hot(L, LateTip)
        Book.Hover.Row(P.lateHot[i], { click = false, pad = 4 })
    end
    P.rows, P.rowHot = {}, {}
    for i = 1, 11 do
        P.rows[i] = LG.Row(L, G.rows.lpx, G.rows.vpx)
        P.rowHot[i] = LG.Hot(L, function(self)
            LG.RowTip(self.label, self.def, self.more)
        end)
        Book.Hover.Row(P.rowHot[i], { click = false, pad = 6 })
    end
    P.multiHead, P.streakHead = TierHead(L), TierHead(L)
    local BG = ns.ChronBattle
    if BG and BG.Medal then
        P.slayer = BG.Medal(L)
        P.slayerEmpty = LG.Medal(L)
        P.slayerArc = LG.Ring(L, G.slayer.arc, "ARTWORK", 5)
        P.slayerName = Str(L, "friz", G.tiers.namePx, INK)
        P.slayerHot = LG.Hot(L, function(self)
            if not self.e then return false end
            LG.SlayerTip(self.e)
        end)
        local hot = P.slayerHot
        Book.Hover.Mark(hot, L, { at = function() return hot.cx, hot.cy, hot.r end })
    end
    P.multi, P.streaks = Tiers(F, #MULTI), Tiers(F, #STREAKS)

    LG.Heading(R, "Records", RCX, G.rec.head)
    P.recSw = LG.PageSwitch(R, G.rec.sw.cx, G.rec.sw.y, function(i)
        local key = REC_GROUPS[i][1]
        if LG.state.recs ~= key then
            LG.state.recs = key
            Book.Sound("view")
            ns.Chron.Render()
        end
    end)
    P.recs, P.details, P.recHot = {}, {}, {}
    for i = 1, 10 do
        P.recs[i] = LG.Row(R, G.rec.lpx, G.rec.vpx)
        P.details[i] = Str(R, "friz", G.rec.dpx, Book.FADED2)
        P.recHot[i] = LG.Hot(R, function(self)
            local T = Book.Tip
            T.Title(self.label)
            T.Note(self.def, true)
            -- the line under it whole, where the page had to cut it
            if self.whole then T.Rule() GameTooltip:AddLine(self.whole, 1, 1, 1, true) end
            if self.start then T.Hint("Click to open that campaign") end
        end, function(self) if self.start then LG.OpenCampaign(self.start) end end)
        local hot = P.recHot[i]
        Book.Hover.Row(hot, { pad = 6, click = function() return hot.start ~= nil end })
    end
    P.noRecords = Str(R, "gari", 17, FADED)
    Set(P.noRecords, "No records yet. The first blood will be written here.")
    Put(P.noRecords, RCX, G.rec.empty, "m")
end

-- A row of medals across the column, each with its name under it (two
-- lines for the Legend). The how-line ("2 kills", "3 in a row") went into
-- the tooltip, as the mock drops it from the page.
-- 3.8.5-test7 in game: equal fifths left "Warmonger", "Unstoppable" and
-- "Legend of the Warpath" touching, the last running toward the spine (Friz
-- is wider in game). Each column is now as wide as its name, as measured,
-- and the room left over is shared out between them, so every name keeps
-- the same space either side (Claude's call: no shrinking, no second row).
local function LayTiers(cols, list, counts, last, y)
    local t = G.tiers
    local names, widths, total = {}, {}, 0
    for i, tier in ipairs(list) do
        names[i] = tier[1]:find("^Legend of") and { "Legend of", "the Warpath" } or { tier[1] }
        local w = 2 * LG.MEDAL.r
        for _, s in ipairs(names[i]) do w = math.max(w, Book.Measure("friz", t.namePx, s)) end
        widths[i], total = w, total + w
    end
    local gap = math.max(0, (t.x1 - t.x0 - total) / #list)
    local x = t.x0 + gap / 2
    for i, tier in ipairs(list) do
        local c = cols[i]
        local cx = math.floor(x + widths[i] / 2 + 0.5)
        local v = counts[tier[2]] or 0
        c.medal:Set(v, cx, y + t.medal)
        c.cx, c.cy = cx, y + t.medal
        local lines = names[i]
        local yy = y + t.name
        for k = 1, 2 do
            local fs = c.names[k]
            fs:SetShown(lines[k] ~= nil)
            if lines[k] then
                Set(fs, lines[k])
                Book.Color(fs, v > 0 and INK or FADED)
                fs:SetAlpha(v > 0 and 1 or 0.75)
                Put(fs, cx, yy, "m")
                yy = yy + t.lh
            end
        end
        c.hot.title, c.hot.how, c.hot.n, c.hot.last = tier[1], tier[3], v, last[tier[2]]
        Book.Box(c.hot, x - gap / 2 + 1, y + t.medal - 17, x + widths[i] + gap / 2 - 1, yy - 8)
        x = x + widths[i] + gap
    end
end

-- The streaks (3.8.5-test8 in game: five names in one row still ran
-- together, 2-4 px apart): two rows, three then two, each medal with its
-- name to its right in a column of its own (Claude's call: names under two
-- rows of medals don't fit above the footer with the eleven rows kept).
-- A name has its column's width less the medal; "Legend of the Warpath"
-- takes two lines beside its medal.
local function LayGrid(cols, list, counts, last, y)
    local t, g = G.tiers, G.grid
    local cw = (t.x1 - t.x0) / g.cols
    for i, tier in ipairs(list) do
        local c = cols[i]
        local col, row = (i - 1) % g.cols, math.floor((i - 1) / g.cols)
        local x0 = t.x0 + col * cw
        local cx, cy = x0 + LG.MEDAL.r + 1, y + g.first + row * g.pitch
        local v = counts[tier[2]] or 0
        c.medal:Set(v, cx, cy)
        c.cx, c.cy = cx, cy
        local lines = tier[1]:find("^Legend of") and { "Legend of", "the Warpath" } or { tier[1] }
        local yy = cy + (#lines == 2 and -1 or 5)
        for k = 1, 2 do
            local fs = c.names[k]
            fs:SetShown(lines[k] ~= nil)
            if lines[k] then
                Set(fs, lines[k])
                Book.Color(fs, v > 0 and INK or FADED)
                fs:SetAlpha(v > 0 and 1 or 0.75)
                Put(fs, cx + LG.MEDAL.r + g.gap, yy, "l")
                yy = yy + t.lh
            end
        end
        c.hot.title, c.hot.how, c.hot.n, c.hot.last = tier[1], tier[3], v, last[tier[2]]
        c.hot.streak = true
        Book.Box(c.hot, x0, cy - LG.MEDAL.r - 1, x0 + cw - 2, cy + LG.MEDAL.r + 1)
    end
end

local function Faction(ctx)
    if not ctx.account then
        local foe = ns.faction and ns.faction.foe
        return (foe == "Alliance" or foe == "Horde") and foe or "Foes"
    end
    local gdb, one = ns.gdb, nil
    for _, key in ipairs(ctx.s.chars or {}) do
        local f = gdb.chars[key] and gdb.chars[key].faction
        if one and f ~= one then return "Foes" end
        one = f
    end
    return one == "Horde" and "Alliance" or one == "Alliance" and "Horde" or "Foes"
end

-- The Slayer laurel's step for n kills: step (0 = none yet), next goal.
function LG.SlayerStep(n)
    local steps, step = LG.SLAYER.steps, 0
    for i, goal in ipairs(steps) do if n >= goal then step = i end end
    return step, steps[step + 1]
end

-- Its tooltip, as a battleground laurel's (BG.LaurelTip), said plainly.
function LG.SlayerTip(e)
    local T, l, Ls = Book.Tip, LG.SLAYER, ns.Laurels
    local tier = Ls and Ls.Tier(l, math.max(1, e.step)) or "common"
    local at = ns.ChronBattle.LAUREL_ART[l.emblem] or 0
    T.Emblem(T.Cell("laurels", at, 1024, 512, T.INK, 16))
    T.Title(l.name .. (e.step > 0 and (" " .. Book.Roman(e.step):upper()) or ""),
        e.step > 0 and (T.TIER[tier] or T.WHAT) or T.WHAT)
    T.What(("%s laurel, the open world"):format((tier:gsub("^%l", string.upper))))
    T.Rule()
    GameTooltip:AddLine(("%s: %s. Battlegrounds and dungeons don't count."):format(l.rule,
        LG.Comma(l.steps[math.max(1, e.step)])), 1, 1, 1, true)
    T.Rule()
    if e.step > 0 then T.Fig("Killed", LG.Comma(e.n), T.HEAD) end
    if e.goal then
        T.Bar(e.step > 0 and "To the next step" or "Not earned yet", e.n / e.goal, LG.Comma(e.n) .. " of " .. LG.Comma(e.goal), e.step == 0 and T.HEAD or nil)
    end
end

-- The Slayer laurel in the Streaks grid's sixth cell (y: the grid's heading)
local function LaySlayer(ctx, n, y)
    local m, hot = P.slayer, P.slayerHot
    if not m then return end
    local mine = not (ctx.account or ctx.circle or ctx.s.circle)
    if not mine then
        m:Hide() P.slayerEmpty:Hide() P.slayerArc:SetShown(false) LG.Show(P.slayerName, false) hot:Hide()
        return
    end
    local t, g, M = G.tiers, G.grid, LG.MEDAL
    local cw = (t.x1 - t.x0) / g.cols
    local i = G.slayer.slot
    local col, row = (i - 1) % g.cols, math.floor((i - 1) / g.cols)
    local x0 = t.x0 + col * cw
    local cx, cy = x0 + M.r + 1, y + g.first + row * g.pitch
    local step, goal = LG.SlayerStep(n)
    local took = M.r
    if step > 0 then
        P.slayerEmpty:Hide()
        P.slayerArc:SetShown(false)
        took = m:Set("*", ns.Laurels.Tier(LG.SLAYER, step), cx, cy, M.r, { key = LG.SLAYER.emblem })
    else
        -- its neighbours' empty rings, the part done inked over the outer one
        m:Hide()
        P.slayerEmpty:Set(0, cx, cy)
        local arc, k = P.slayerArc, math.floor(G.slayer.arc * n / LG.SLAYER.steps[1])
        arc:Set(cx, cy, M.r - 1, INK, G.slayer.arcA, G.slayer.arcW)
        for j, tex in ipairs(arc.tex) do tex:SetShown(j <= k) end
    end
    local fs = P.slayerName
    Set(fs, LG.SLAYER.name)
    Book.Color(fs, step > 0 and INK or FADED)
    fs:SetAlpha(step > 0 and 1 or 0.75)
    Put(fs, cx + math.max(M.r, took) + g.gap, cy + 5, "l")   -- clear of the rare's wreath
    fs:Show()
    hot.e = { step = step, n = n, goal = goal }
    hot.cx, hot.cy, hot.r = cx, cy, math.max(M.r, took) + 3
    Book.Box(hot, x0, cy - M.r - 1, x0 + cw - 2, cy + M.r + 1)
    hot:Show()
end

local function LayTally(ctx)
    local s = ctx.s
    local t = s.tally
    local since = s.first and ("  \194\183  since " .. LG.Day(s.first, "short")) or ""
    P.kicker:Set((ctx.war or ("The war of " .. ctx.who)) .. since, CX, G.kicker.y, G.kicker.rules, L0, LR + 4)
    local third = (LR - L0) / 3
    local figs = { { t.kills, Faction(ctx) .. " slain" }, { t.deaths, "times fallen" }, { t.best, "best streak" } }
    -- this month against the month before, to the same day; no arrow in the
    -- first month there is (nothing before it to hold it against)
    local late = ns.Ledger.Lately(s.calendar)
    local cmpOn = s.first ~= nil and s.first < late.curStart
    local month, before = ns.MonthName(late.month), ns.MonthName(late.prevMonth)
    local keys = { { "k", 1 }, { "d", -1 }, { "best", 1 } }
    for i, f in ipairs(figs) do
        local cx = L0 + third * (i - 1) + third / 2
        Set(P.great[i], tostring(f[1]))
        Put(P.great[i], cx, G.great.y, "m")
        P.caps[i]:Set(f[2]:upper(), cx, G.great.cap, "m")
        local key, sense = keys[i][1], keys[i][2]
        local a, b = late.cur[key], late.prev[key]
        local cmp = cmpOn and a ~= b and (a > b and 1 or -1) or nil
        local x, w = LayLate(P.late[i], tostring(a), cmp, cmp and cmp * sense > 0, cx, G.lately.y, "m")
        local hot = P.lateHot[i]
        local function Say(n) return key == "best" and n == 0 and "none" or tostring(n) end
        hot.title = key == "k" and "Slain this month" or key == "d" and "Fallen this month" or "Best streak this month"
        hot.lines = { { month .. " so far", Say(a), Book.Tip.HEAD } }
        if cmpOn then
            hot.lines[2] = { before .. " 1 to " .. math.min(late.day, 31), Say(b) }
            hot.lines[3] = { "All of " .. before, Say(late.whole[key]) }
        end
        Book.Box(hot, x - 2, G.lately.y - 11, x + w + 2, G.lately.y + 3)
    end
    local r = G.rows
    local y, i, shown, lastGroup = r.y, 0, 0, nil
    local rows = TallyRows(s)
    -- the rows a circle's log can't answer are left out, the groups closed up
    for gi, n in ipairs(r.groups) do
        for _ = 1, n do
            i = i + 1
            local row = rows[i]
            local on = LG.Answers(s, "tally", row[6])
            P.rowHot[i]:SetShown(on)
            if on then
                if lastGroup and lastGroup ~= gi then y = y + r.gap end
                lastGroup, shown = gi, shown + 1
                local value = row[2] or row[5] or (row[4] and "none yet" or "none")
                P.rows[i]:Set(row[1], value, r.x0, r.x1, y, row[2] == nil)
                local hot = P.rowHot[i]
                hot.label, hot.def, hot.more = row[1], row[3], nil
                -- the kill-death ratio's month is in its hover only (art
                -- director: two ratios on one row read as one going down)
                if row[6] == "kd" then
                    local a, b = KD(late.cur), KD(late.prev)
                    hot.more = { { month .. " so far", a and ("%.2f"):format(a) or (late.cur.k > 0 and "no deaths" or "none"), Book.Tip.HEAD } }
                    if cmpOn then
                        hot.more[2] = { before .. " 1 to " .. late.day, b and ("%.2f"):format(b) or "none" }
                    end
                end
                Book.Box(hot, r.x0, y - 15, r.x1, y + 4)
                y = y + r.step
            else
                P.rows[i]:Hide()
            end
        end
    end
    local sy = y - r.step + G.tiers.after       -- the last row's baseline, then the gap
    LayTierHead(P.multiHead, "Multi-kills", "each within two minutes of the last", sy)
    LayTiers(P.multi, MULTI, s.multi, s.multiLast or {}, sy)
    sy = sy + G.tiers.next
    LayTierHead(P.streakHead, "Streaks", "kills without dying", sy)
    LayGrid(P.streaks, STREAKS, s.streaks, s.streakLast or {}, sy)
    LaySlayer(ctx, t.kills or 0, sy)
end

---------------------------------------------------------------------------
-- Records
---------------------------------------------------------------------------

local VANILLA = { Human = true, Dwarf = true, ["Night Elf"] = true, Gnome = true, Orc = true, Undead = true,
    Tauren = true, Troll = true }

-- A stretch of time: "40 min", "5h 12m", "9 days", "2d 6h".
local function Span(sec)
    sec = math.max(0, math.floor(sec))
    if sec < 3600 then return math.max(1, math.floor(sec / 60 + 0.5)) .. " min" end
    local d, h, m = math.floor(sec / 86400), math.floor(sec % 86400 / 3600), math.floor(sec % 3600 / 60)
    if d == 0 then return h .. "h " .. m .. "m" end
    if d >= 7 or h == 0 then return d .. (d == 1 and " day" or " days") end
    return d .. "d " .. h .. "h"
end
LG.Span = Span

local function Where(map) return map and ns.Chronicler.ZoneName(map) or "somewhere unknown" end
local function Short(key) return key and (LG.Name(key) or key) or nil end

-- "a mage of the High Order Skyborne"; "a dwarf mage" (Claude's call on the
-- wording: the game's races read before the class, others as a people).
local function Who(r)
    local class = r.c and r.c ~= "unknown" and ns.ClassName(r.c):lower() or nil
    if r.ra and VANILLA[r.ra] then
        local s = r.ra:lower() .. (class and (" " .. class) or "")
        return (s:find("^[aeiou]") and "an " or "a ") .. s
    end
    local s = class and ((class:find("^[aeiou]") and "an " or "a ") .. class) or "a foe"
    if r.ra then s = s .. " of the " .. r.ra end
    return s
end

-- Each record: label, value, detail, definition, campaign start, screenshot.
-- `always`: shown as "none yet" until set; the rest only once set.
local RECORDS = {
    { "firstBlood", "First blood", true, "The earliest kill.", function(r)
        return LG.Day(r.t, "short"), ns.MapName(r.map) .. ", " .. (Short(r.f or r.n) or "the foe unnamed") end },
    { "bloodiest", "Bloodiest night", true, "The campaign with the most kills.", function(r)
        return r.kills .. " slain", LG.Day(r.start), r.start end },
    { "hour", "Most in one hour", true, "The most kills in any sixty minutes, starting at a kill.", function(r)
        return tostring(r.n), LG.Day(r.t) .. ", from " .. date("%H:%M", r.t) end },
    { "longest", "Longest streak", true, "The best streak: where and when it peaked.", function(r)
        local d = r.t and (ns.MapName(r.map) .. ", " .. LG.Day(r.t, "short")) or nil
        if d and r.shot then d = d .. "  \194\183  screenshot #" .. r.shot end
        return tostring(r.n), d, nil, r.shot end },
    { "worst", "Worst night", true, "The campaign with the most PvP deaths (on a tie, the fewer kills).", function(r)
        return r.deaths .. " fallen", LG.Day(r.start), r.start end },
    { "smallest", "Smallest prey", true, "The lowest-level foe slain.", function(r)
        return "level " .. r.lv, (Short(r.f or r.n) or "a foe unnamed") .. ", " .. Who(r) .. ", in " .. Where(r.map) end },
    { "longNight", "Longest night", true, "The longest campaign.", function(r)
        local h, m = math.floor(r.played / 3600), math.floor(r.played % 3600 / 60)
        return h .. "h " .. m .. "m", LG.Day(r.start), r.start end },
    { "farthest", "Farthest ridden", true, "The most miles in one campaign.", function(r)
        return ("%.1f mi"):format(r.yards / 1760), LG.Day(r.start), r.start end },
    { "mostSeen", "Most enemies seen", true, "The most enemies sighted in one campaign.", function(r)
        return LG.Comma(r.n), "in one night, " .. LG.Day(r.start), r.start end },
    { "revenge", "Fastest revenge", true, "The quickest kill avenging your own death.", function(r)
        return r.av .. " s", (Short(r.f or r.n) or "a foe") .. ", in " .. Where(r.map) .. ", " .. LG.Day(r.t, "short") end },
    -- 3.10 (stat keeper 1b, Joe 22:01Z Dec 18): three records that can fill
    -- in place of Worst odds won, which never could
    { "debt", "Debt repaid", true, "The longest you waited to slay a player who had slain you.", function(r)
        return Span(r.wait), (Short(r.f or r.n) or "a foe") .. ", who slew you " .. LG.Day(r.d, "short") end },
    { "brawl", "Biggest brawl", true, "The most enemies near you at a kill (the game can only undercount them).",
      function(r)
        return r.foes .. "+ enemies", Where(r.map) .. ", " .. LG.Day(r.t, "short") end },
    { "life", "Longest life", true, "The most time on the warpath between two deaths to players (time logged off doesn't count).",
      function(r)
        local h, m = math.floor(r.span / 3600), math.floor(r.span % 3600 / 60)   -- as Longest night
        return h .. "h " .. m .. "m", "on the warpath, " .. LG.Day(r.from, "short") .. " to " .. LG.Day(r.t, "short") end },
    { "gap", "Widest gap in levels", false, "The kill with the foe most levels above you. A skull-level foe counts as ten or more.",
      function(r)
        if r.skull then
            return "10+ levels", (Short(r.f or r.n) or "a foe") .. ", a skull to your level " .. r.my .. ", " .. LG.Day(r.t, "short")
        end
        return r.gap .. (r.gap == 1 and " level" or " levels"),
            (Short(r.f or r.n) or "a foe") .. ", level " .. r.lv .. " to your " .. r.my .. ", " .. LG.Day(r.t, "short") end },
    { "closest", "Closest call", false, "The kill made at your lowest health.", function(r)
        return r.hp .. "% health", (Short(r.f or r.n) or "a foe") .. ", in " .. Where(r.map) .. ", " .. LG.Day(r.t, "short") end },
}
LG.RECORDS = RECORDS

-- 3.10: which records each button shows, in order (the kills and deaths;
-- the campaigns'). Worst odds won is gone from the page (odds still counted).
REC_GROUPS = { { "fights", "Fights", { "firstBlood", "hour", "longest", "smallest", "revenge", "debt", "brawl", "life", "gap", "closest" } },
    { "nights", "Nights", { "bloodiest", "worst", "longNight", "farthest", "mostSeen" } } }
LG.REC_GROUPS = REC_GROUPS

-- Is the campaign that began at start still kept (db.campaign or db.campaigns)?
local function Kept(start)
    local db = ns.db
    if not db then return false end
    if type(db.campaign) == "table" and db.campaign.start == start then return true end
    for _, c in ipairs(type(db.campaigns) == "table" and db.campaigns or {}) do
        if type(c) == "table" and c.start == start then return true end
    end
    return false
end
LG.CampaignKept = Kept

local function LayRecords(ctx)
    local recs = ctx.s.records or {}
    local list = {}
    local gi = LG.state.recs == "nights" and 2 or 1
    local group = REC_GROUPS[gi]
    local labels = {}
    for i, g in ipairs(REC_GROUPS) do labels[i] = g[2] end
    P.recSw:Set(labels, gi)
    for _, b in ipairs(P.recSw.halves) do b:SetShown(next(recs) ~= nil) end
    local byKey = {}
    for _, spec in ipairs(RECORDS) do byKey[spec[1]] = spec end
    if next(recs) then
        for _, key in ipairs(group[3]) do
            local spec = byKey[key]
            local r = recs[spec[1]]
            if r then
                local value, detail, start, shot = spec[5](r)
                if (ctx.circle or ctx.account and ctx.plural) and r.char then
                    -- whose it is; alone when the record has no where or when (a fold's best streak)
                    local who = (LG.Name(r.char) or r.char):match("^%S+")
                    detail = detail and (detail .. "  \194\183  " .. who) or who
                end
                -- a campaign opens only from this character's own book
                if start and ctx.account and r.char ~= myFull then start = nil end
                -- 3.11: a record outlives its campaign (30 are kept); one that's gone can't open
                if start and not Kept(start) then start = nil end
                local foe = Short(r.f or (type(r.n) == "string" and r.n or nil))   -- the foe a detail names: its class ink (1c)
                list[#list + 1] = { spec[2], value, detail, spec[4], start, shot,
                    foe and { { name = foe, class = r.c ~= "unknown" and r.c or nil } } or nil }
            elseif spec[3] and LG.Answers(ctx.s, "records", spec[1]) then
                list[#list + 1] = { spec[2], "none yet", nil, spec[4] }
            end
        end
    end
    P.noRecords:SetShown(#list == 0)
    if next(recs) then
        Set(P.noRecords, gi == 2 and "No night of war written yet." or "No fight written yet.")
    else
        Set(P.noRecords, "No records yet. The first blood will be written here.")
    end
    Put(P.noRecords, RCX, next(recs) and G.rec.empty or G.rec.sw.y + 6, "m")
    -- 44 apart with a detail, 30 without (a group holds at most ten, so the
    -- 44 holds; closer only in a one-character account view with all ten)
    local g = G.rec
    local need = 0
    for _, e in ipairs(list) do need = need + (e[3] and g.step or g.plain) end
    local bottom = g.bottom - (ctx.only and 28 or 0)   -- room for the line under the records
    local k = math.min(1, (bottom - g.y) / math.max(1, need - g.step + g.dy + 4))
    local y = g.y
    for i = 1, #P.recs do
        local e = list[i]
        local row, d, hot = P.recs[i], P.details[i], P.recHot[i]
        if e then
            row:Set(e[1], e[2], g.x0, g.x1, y, e[2] == "none yet")
            d:SetShown(e[3] ~= nil)
            hot.whole = nil
            if e[3] then
                -- a long detail is cut short with "..." at the value's right edge
                local text = e[3]
                Set(d, text)
                while Wpx(d) > g.x1 - g.dx and #text > 4 do
                    text = LG.Shorten(text)
                    Set(d, text)
                end
                if text ~= e[3] then hot.whole = e[3] end
                Set(d, Book.InkWords(text, e[7]))
                Put(d, g.dx, y + g.dy, "l")
                Book.HoverInked(d, e[7], hot)
            end
            hot.label, hot.def, hot.start, hot.shot = e[1], e[4], e[5], e[6]
            Book.Box(hot, g.x0, y - 17, g.x1, y + (e[3] and g.dy + 5 or 5))
            hot:Show()
            y = y + math.floor((e[3] and g.step or g.plain) * k + 0.5)
        else
            row:Hide()
            d:Hide()
            hot:Hide()
        end
    end
end

local function Render(F, ctx)
    LayTally(ctx)
    LayRecords(ctx)
end

LG.spreads[LG.PAGE.tally] = { Build = Build, Render = Render, only = { 793, 640 } }
