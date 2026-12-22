-- Warpath: a dungeon's runs as a chart (3.10.5; Joe, 2026-12-22: "the chart
-- style we have in the BGs", improved, with a history "controllable - like a
-- stock chart"). Under the banners of a dungeon's left page, top to bottom:
-- the heading, how many runs back it goes and the bars or line switch; the
-- four figures, averages of the runs shown, which choose what is charted;
-- the chart, engraved as the battlegrounds' are (style guide, Copperplate);
-- and the whole history as a strip with the part shown framed on it: drag the
-- frame along, or an end of it to show more or fewer. The wheel over the chart
-- does that too. A column is a run: hover it for the run, click to open it.
local ADDON, ns = ...
local Book, LG, BG = ns.Book, ns.ChronLedger, ns.ChronBattle
local INK, FADED, RUBRIC = Book.INK, Book.FADED, Book.RUBRIC
local D = " \194\183 "
local DG = ns.ChronDungeons
local U = DG.U

-- render px
local GR = { x0 = 96, x1 = 502, p1 = 448, head = 449, cap = 465, fig = 480, top = 492, base = 562,   -- p1: the scale's figures are right of it
    s0 = 152, s1 = 446, strip = 577, stripH = 11, date = 587,
    wide = 34, fewest = 3, line = 100,      -- a column's widest pitch; the shortest look; more runs than this are a line
    spans = { 5, 10, 25, 50, 100, 250 }, start = 25 }
DG.GRAPH = GR

local function Per(e, n) return n and n > 0 and n or nil end
local METRICS = {
    { key = "time", head = "Time by run", cap = "Time a run", col = { 126, 44, 22 }, of = function(e) return Per(e, e.len) end, say = U.Dur, low = true,
        fits = function(o, e) return e.mark == "" and e.run and DG.Full(o, e.run) end, tip = "How long each run took" },
    { key = "gold", head = "Gold by run", cap = "Gold a run", col = { 160, 108, 14 }, of = function(e) return Per(e, e.gold) end, say = U.Gold, high = true, money = true,
        tip = "Gold from each run: coin, and items at vendor price" },
    { key = "mobs", head = "Mobs by run", cap = "Mobs a run", col = { 70, 74, 86 }, of = function(e) return Per(e, e.kills) end,
        say = function(n) return tostring(math.floor(n + 0.5)) end, high = true, tip = "Mobs your party killed on each run" },
    { key = "pace", head = "Pace by run", cap = "Time a boss", col = { 58, 104, 82 }, of = function(e) return e.n > 0 and e.len > 0 and e.len / e.n or nil end, say = U.Clock,
        low = true, tip = "Each run's time, shared among its bosses" },
}

-- What is shown: `n` runs, `skip` newer ones left out at the right.
local function Window(o, total)
    local s = DG.state
    if s.graphOf ~= o.id then s.graphOf, s.skip = o.id, 0 end
    local n = s.span == "all" and total or s.span or GR.start
    n = math.max(math.min(GR.fewest, total), math.min(total, n))
    s.skip = math.max(0, math.min(total - n, s.skip or 0))
    return n, s.skip
end
local function Show(n, skip, total)
    local s = DG.state
    n = math.max(math.min(GR.fewest, total), math.min(total, math.floor(n + 0.5)))
    skip = math.max(0, math.min(total - n, math.floor(skip + 0.5)))
    local span = n >= total and "all" or n
    if s.span == span and s.skip == skip then return end
    s.span, s.skip = span, skip
    ns.Chron.Render()
end

-- The strip's own mouse: the frame's body moves it, an end resizes it, a click
-- outside brings it there. Kept on screen while it is held (the page is
-- written again at every step).
local function Strip(pen)
    local h = pen:Take("strip", function()
        local f = CreateFrame("Button", nil, pen.parent)
        local function X()
            local x = GetCursorPosition()
            return (x / (f:GetEffectiveScale() or 1) - (f:GetLeft() or 0)) * 1.2 + GR.s0 - 6
        end
        local function Move(self)
            if not IsMouseButtonDown("LeftButton") or not pen.parent:IsVisible() then
                self.drag = nil
                self:SetScript("OnUpdate", nil)
                return
            end
            local g, step = self.drag, (GR.s1 - GR.s0) / self.total
            local by = math.floor((X() - g.x) / step + 0.5)
            if g.part == "old" then Show(math.min(g.n - by, self.total - g.skip), g.skip, self.total)
            elseif g.part == "new" then
                local n = math.max(GR.fewest, math.min(g.n + by, g.n + g.skip))
                Show(n, g.skip + g.n - n, self.total)
            else Show(g.n, g.skip - by, self.total) end
        end
        f:SetScript("OnMouseDown", function(self, button)
            if button ~= "LeftButton" then return end
            if GameTooltip then GameTooltip:Hide() end
            local x, step = X(), (GR.s1 - GR.s0) / self.total
            local a, b = GR.s1 - (self.n + self.skip) * step, GR.s1 - self.skip * step
            local part = math.abs(x - a) <= 6 and "old" or math.abs(x - b) <= 6 and "new" or "all"
            if part == "all" and (x < a or x > b) then Show(self.n, (GR.s1 - x) / step - self.n / 2, self.total) end
            self.drag = { x = x, n = self.n, skip = DG.state.skip, part = part }
            self:SetScript("OnUpdate", Move)
        end)
        f:SetScript("OnEnter", function(self)
            if self.drag or not GameTooltip then return end
            Book.Tip.Open(self, "ANCHOR_RIGHT")
            LG.Tip("All " .. self.total .. " runs")
            LG.Tip("Drag the frame to look further back, or one of its ends to show more or fewer. The mouse wheel does it over the chart.", 0.8, 0.8, 0.8, true)
            GameTooltip:Show()
        end)
        f:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
        return f
    end, function(f) if not f.drag then f:Hide() end end)
    Book.Box(h, GR.s0 - 6, GR.strip - 3, GR.s1 + 6, GR.strip + GR.stripH + 3)
    h:Show()
    return h
end
local function Wheel(pen, n, skip, total)
    local w = pen:Take("wheel", function()
        local f = CreateFrame("Frame", nil, pen.parent)
        f:EnableMouseWheel(true)
        f:SetScript("OnMouseWheel", function(self, d)
            local to = d > 0 and math.min(self.n - 1, self.n * 0.8) or math.max(self.n + 1, self.n * 1.25)
            Show(to, self.skip, self.total)
        end)
        return f
    end, function(f) f:Hide() end)
    w.n, w.skip, w.total = n, skip, total
    Book.Box(w, GR.x0, GR.top, GR.x1, GR.strip + GR.stripH + 3)
    w:Show()
end

-- Words at the heading's right end: last 5, 10, 25, all. Returns their left edge.
local function Spans(pen, n, skip, total, x1)
    local list = {}
    for _, k in ipairs(GR.spans) do if k < total then list[#list + 1] = k end end
    while #list > 3 do table.remove(list, 1) end
    if #list == 0 then return x1 end
    list[#list + 1] = "all"
    local x = x1
    for i = #list, 1, -1 do
        local k = list[i]
        local on = k == "all" and n == total or k == n and skip == 0
        local w = Book.Measure("friz", 12, tostring(k))
        pen:Text("friz", 12, on and INK or RUBRIC, k, x, GR.head, "r")
        if on then pen:Fill(RUBRIC, 1, x - w, GR.head + 4, x, GR.head + 6)
        else
            pen:Row(x - w - 5, GR.head - 13, x + 5, GR.head + 6, function()
                LG.Tip(k == "all" and "All " .. total .. " runs" or "The last " .. k .. " runs")
                return true
            end, function() Book.Sound("view") Show(k == "all" and total or k, 0, total) end)
        end
        x = x - w - 12
    end
    return x - pen:Text("gari", 14, FADED, "last", x, GR.head, "r") - 10
end

function DG.Graph(pen, o)
    local list = U.Runs(o)          -- newest first
    for _, e in ipairs(list) do
        e.len, e.mark = U.Time(o, e.run or e.line)
        e.kills = e.run and e.run.kills or e.line and e.line.kills
    end
    local total = #list
    if total < 2 then
        pen:Sub("Run by run", GR.x0, GR.head, GR.x1)
        U.Nothing(pen, 299, 520, total == 0 and o.entered and "Only its totals are shared, not its runs." or total == 0 and "Every run is charted here." or "The chart starts with your second run.")
        return
    end
    local n, skip = Window(o, total)
    local shown = {}                -- oldest first, as drawn
    for i = skip + n, skip + 1, -1 do shown[#shown + 1] = list[i] end
    -- a figure picked on another dungeon that has too little of it here
    local m = METRICS[1]
    for _, x in ipairs(METRICS) do
        local has = 0
        for _, e in ipairs(list) do if x.of(e) then has = has + 1 end end
        if x.key == DG.state.metric and has > 1 then m = x end
    end
    local line = DG.state.graph ~= "bars" or n > GR.line
    -- the heading, how far back, and the bars or line switch (the battlegrounds' chip)
    local left = GR.x1
    if n <= GR.line then
        local cx = GR.x1 - 9
        pen:Card(cx - 9, GR.head - 14, cx + 9, GR.head + 2, function() LG.Tip(line and "Show as bars" or "Show as a line") return true end, function()
            DG.state.graph = line and "bars" or nil
            Book.Sound("view") ns.Chron.Render()
        end)
        local g = pen:Pic(BG.KIND_ART, cx - 6, GR.head - 12, cx + 6, GR.head, line and { 2 / 128, 62 / 128, 2 / 64, 62 / 64 } or { 66 / 128, 126 / 128, 2 / 64, 62 / 64 }, { sub = 7 })
        g:SetVertexColor(BG.SEPIA[1] / 255, BG.SEPIA[2] / 255, BG.SEPIA[3] / 255, 1)
        left = GR.x1 - 30
    end
    left = Spans(pen, n, skip, total, left)
    -- the trend: the straight line that fits the runs shown best, and how far it goes
    local xs, ys, xx, xy, c = 0, 0, 0, 0, 0
    for i, e in ipairs(shown) do
        local a = m.of(e)
        if a then xs, ys, xx, xy, c = xs + i, ys + a, xx + i * i, xy + i * a, c + 1 end
    end
    local slope = c > 2 and (c * xy - xs * ys) / (c * xx - xs * xs) or nil
    local at = slope and (ys - slope * xs) / c
    if slope then
        local on = DG.state.trend
        local by = slope * (n - 1)
        local t = on and "trend " .. (by < 0 and "-" or "+") .. m.say(math.abs(by)) or "trend"
        local w = Book.Measure("friz", 12, t)
        local x = left - 10
        pen:Text("friz", 12, on and INK or RUBRIC, t, x, GR.head, "r")
        if on then pen:Fill(RUBRIC, 1, x - w, GR.head + 4, x, GR.head + 6) end
        pen:Row(x - w - 5, GR.head - 13, x + 5, GR.head + 6, function()
            LG.Tip("Trend line")
            LG.Tip(on and "From the first run shown to the last, the line goes " .. (by < 0 and "down" or "up") .. " by " .. m.say(math.abs(by)) .. ". Click to hide it."
                or "Draws a straight line through the runs shown.", 0.8, 0.8, 0.8, true)
            return true
        end, function() DG.state.trend = not on or nil Book.Sound("view") ns.Chron.Render() end)
        left = x - w - 10
    end
    pen:Sub(m.head, GR.x0, GR.head, left)
    -- the four figures, over the runs shown
    for i, x in ipairs(METRICS) do
        local function Of(from)
            local sum, k = 0, 0
            for _, e in ipairs(from) do local a = x.of(e) if a then sum, k = sum + a, k + 1 end end
            return k > 0 and sum / k or nil, k
        end
        local val, k = Of(shown)
        local all, ka = Of(list)
        local cx = GR.x0 + 96 * (i - 0.5)
        pen:Cap(x.cap, cx, GR.cap, "m")
        if not val then pen:Text("friz", 15, FADED, "\226\128\148", cx, GR.fig, "m")
        elseif x.money then pen:Money(val, cx, GR.fig, 15, "m")
        else pen:Text("friz", 15, INK, x.say(val), cx, GR.fig, "m") end
        if x == m then pen:Fill(RUBRIC, 1, cx - 34, GR.fig + 5, cx + 34, GR.fig + 7) end
        if all then
            pen:Row(cx - 47, GR.cap - 11, cx + 47, GR.fig + 8, function()
                LG.Tip(x.tip)
                if val then GameTooltip:AddDoubleLine(k < ka and "These " .. U.Plural(k, "run") or "On average", x.say(val), 0.8, 0.8, 0.8, 1, 1, 1) end
                if k < ka then GameTooltip:AddDoubleLine("All " .. ka .. " runs", x.say(all), 0.8, 0.8, 0.8, 1, 1, 1) end
                return true
            end, x ~= m and ka > 1 and function()
                DG.state.metric = x.key
                Book.Sound("view") ns.Chron.Render()
            end or nil)
        end
    end
    -- the scale
    local mx, mn, sum, k, best = 0, math.huge, 0, 0, nil
    for _, e in ipairs(shown) do
        local a = m.of(e)
        if a then
            mx, mn, sum, k = math.max(mx, a), math.min(mn, a), sum + a, k + 1
            if (not m.fits or m.fits(o, e)) and (not best or (m.low and a < best.a or m.high and a > best.a)) then best = { e = e, a = a } end
        end
    end
    local h, step = GR.base - GR.top, math.min(GR.wide, (GR.p1 - GR.x0) / n)
    local x0 = (GR.x0 + GR.p1) / 2 - step * n / 2
    local function X(i) return x0 + (i - 0.5) * step end
    -- bars stand on zero; the line runs from the lowest run to the highest, as a
    -- stock's does, so a change of a few minutes shows
    local function Y(a)
        if not line then return GR.base - h * a / math.max(mx, 0.01) end
        return mx > mn and GR.base - 5 - (h - 8) * (a - mn) / (mx - mn) or GR.base - h / 2
    end
    if k > 0 then
        -- the scale at the right, as a stock's: the highest, the lowest and the
        -- average, which gives way when it would touch either
        pen:Dash(GR.x0, GR.p1, Y(sum / k), BG.SEPIA, 0.9)
        local yh, yl, ya = Y(mx) + 4, (line and Y(mn) or GR.base) + 4, Y(sum / k) + 4
        local function Ink(a) return best and best.a == a and RUBRIC or INK end
        yh, yl = math.max(yh, GR.top + 9), math.min(yl, GR.base + 1)
        pen:Text("friz", 12, Ink(mx), m.say(mx), GR.x1, yh, "r")
        if mx > mn then
            if line then pen:Text("friz", 12, Ink(mn), m.say(mn), GR.x1, yl, "r") end
            if ya - yh >= 14 and (not line or yl - ya >= 14) then pen:Text("friz", 12, FADED, m.say(sum / k), GR.x1, ya, "r") end
        end
    else pen:Text("gari", 14, FADED, "not written down for these runs", 299, (GR.top + GR.base) / 2 + 4, "m") end
    -- the columns, or the line through the runs
    local open = DG.state.run or list[1].t
    local cw = step >= 12 and math.floor(step * 0.66) or math.max(2, math.floor(step) - 1)
    local px, py, pts = nil, nil, {}
    for i, e in ipairs(shown) do
        local a, x = m.of(e), X(i)
        if DG.TopicNow() == "runs" and e.t == open then pen:Fill(RUBRIC, 0.14, x - step / 2, GR.top - 1, x + step / 2, GR.base) end
        if a then
            local y = Y(a)
            if line then
                if px then pen:Stroke(px, py, x, y, 1.2) end
                px, py = x, y
                pts[#pts + 1] = { x, y }
                if n <= GR.line then pen:Dot(x, y, best and best.e == e and 2.5 or step >= 10 and 2.5 or 1.5, best and best.e == e and RUBRIC or INK) end
            else pen:Engr(x - cw / 2, math.min(y, GR.base - 3), x + cw / 2, GR.base + 1, (m.key == "time" or m.key == "pace") and e.mark ~= "" and FADED or m.col, best and best.e == e) end
        elseif step >= 5 then pen:Fill(FADED, 0.5, x - 2, GR.base - 4, x + 2, GR.base - 3) end
        if step >= 4 or i % 5 == 0 then
            local day = i == 1 or date("%Y%m%d", e.t) ~= date("%Y%m%d", shown[i - 1].t)
            pen:Fill(BG.SEPIA, 0.8, math.floor(x), GR.base + 3, math.floor(x) + 1, GR.base + (day and step >= 4 and 9 or 6), "ARTWORK", 5)
        end
        if step >= 4 then
            pen:Row(x - step / 2, GR.top - 1, x + step / 2, GR.base + 1, function()
                DG.RunTip(e)
                if a then GameTooltip:AddDoubleLine(m.cap .. (best and best.e == e and (m.key == "time" and D .. "the fastest full clear shown" or D .. "the best shown") or ""), m.say(a), 0.8, 0.8, 0.8, 1, 0.82, 0) end
                return true
            end, function() DG.Topic("runs") DG.Night(e.t) end)
        end
    end
    if slope and DG.state.trend then
        -- cut where it would leave the chart
        local function T(i) return at + slope * i end
        local xa, ya, xb, yb = X(1), Y(T(1)), X(n), Y(T(n))
        pen:Stroke(xa, math.max(GR.top, math.min(GR.base, ya)), xb, math.max(GR.top, math.min(GR.base, yb)), 2, RUBRIC)
    end
    if #pts > 1 then
        local q = 1
        for x = math.ceil(pts[1][1]), pts[#pts][1], 3 do
            while pts[q + 2] and x > pts[q + 1][1] do q = q + 1 end
            local a, b = pts[q], pts[q + 1]
            local y = math.floor(a[2] + (b[2] - a[2]) * (x - a[1]) / math.max(0.01, b[1] - a[1]) + 3)
            if GR.base - y >= 1 then pen:Fill(FADED, 0.2, x, y, x + 1, GR.base, "ARTWORK", 1) end
        end
    end
    pen:Fill(BG.SEPIA, 0.9, GR.x0, GR.base, GR.p1, GR.base + 1, "ARTWORK", 5)
    pen:Fill(BG.SEPIA, 0.55, GR.x0, GR.base + 2, GR.p1, GR.base + 3, "ARTWORK", 5)
    -- the whole history
    pen:Text("friz", 12, FADED, U.Day(shown[1].t), GR.x0, GR.date)
    pen:Text("friz", 12, FADED, U.Day(shown[n].t), GR.x1, GR.date, "r")
    if total <= GR.spans[1] then return end
    local S, st = GR.strip + GR.stripH, (GR.s1 - GR.s0) / total
    local all = 0
    for _, e in ipairs(list) do all = math.max(all, m.of(e) or 0) end
    local fa, fb = math.floor(GR.s1 - (n + skip) * st), math.ceil(GR.s1 - skip * st)
    pen:Fill(BG.TRACK, BG.TRACKA, GR.s0, GR.strip, GR.s1, S, "ARTWORK", 0)
    local every = math.max(1, math.ceil(1.5 / st))     -- a long history: the tallest of a few runs is their mark
    local tall = 0
    for i = 1, total do
        tall = math.max(tall, m.of(list[i]) or 0)
        if i % every == 0 or i == total then
            local x = GR.s1 - (i - every / 2) * st
            local lit = i > skip and i <= skip + n
            local w = math.max(0.5, math.min(2, st * every * 0.3))
            if tall > 0 then pen:Fill(lit and m.col or FADED, lit and 0.95 or 0.4, x - w, S - 1 - (GR.stripH - 2) * tall / math.max(all, 0.01), x + w, S - 1, "ARTWORK", 1) end
            tall = 0
        end
    end
    pen:Fill(RUBRIC, 0.10, fa, GR.strip, fb, S, "ARTWORK", 2)
    pen:Fill(RUBRIC, 0.9, fa, GR.strip - 1, fb, GR.strip, "ARTWORK", 3)
    pen:Fill(RUBRIC, 0.9, fa, S, fb, S + 1, "ARTWORK", 3)
    for _, x in ipairs({ fa, fb }) do
        pen:Fill(BG.SEPIA, 1, x - 3, GR.strip - 2, x + 3, S + 2, "ARTWORK", 4)
        pen:Fill(RUBRIC, 1, x - 2, GR.strip - 1, x + 2, S + 1, "ARTWORK", 5)
        pen:Fill({ 246, 226, 186 }, 0.8, x - 0.5, GR.strip + 3, x + 0.5, S - 3, "ARTWORK", 6)
    end
    local hot = Strip(pen)
    hot.total, hot.n, hot.skip = total, n, skip
    Wheel(pen, n, skip, total)
end
