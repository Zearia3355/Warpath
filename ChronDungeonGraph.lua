-- Warpath: a dungeon's runs as a chart (3.10.5; Joe, 2026-12-22: "the chart
-- style we have in the BGs", improved, with a history "controllable - like a
-- stock chart"). Under the banners of a dungeon's left page, top to bottom:
-- the heading, how many runs back it goes and the bars or line switch; the
-- four figures, averages of the runs shown, which choose what is charted;
-- the chart, engraved as the battlegrounds' are (style guide, Copperplate);
-- and the whole history as a strip with the part shown framed on it: drag the
-- frame along, or a handle of it to show more or fewer; with everything shown,
-- drag across the runs you want. The wheel over the chart does that too.
-- With the Farming tab open it is of the farms' runs instead, with figures of
-- its own (FARM), as bars (Joe, 2026-12-30).
-- It starts as a line through every run, with its trend (Joe, 2026-12-22).
-- A column is a run: hover it for the run, click to open it.
local ADDON, ns = ...
local Book, LG, BG = ns.Book, ns.ChronLedger, ns.ChronBattle
local INK, FADED, RUBRIC = Book.INK, Book.FADED, Book.RUBRIC
local D = " \194\183 "
local DG = ns.ChronDungeons
local U = DG.U

-- render px
local GR = { x0 = 96, x1 = 502, p1 = 448, head = 449, cap = 465, fig = 480, top = 492, base = 562,   -- p1: the scale's figures are right of it
    s0 = 158, s1 = 442, strip = 575, stripH = 15, date = 587, grip = 9,     -- grip: a handle's width, outside the frame
    wide = 34, fewest = 3, line = 100,      -- a column's widest pitch; the shortest look; more runs than this are a line
    spans = { 5, 10, 25, 50, 100, 250 } }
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

-- With the Farming page open: a farm's runs door to door, those cut short left
-- out of the time (Farm.Best), and what passed outside since the run before.
-- Its figures have the inks of the page beside it (ChronDungeonPage.lua).
local FARM = {
    { key = "time", head = "Farm run times", cap = "Time a run", col = METRICS[1].col, ink = U.TIME, of = function(e) return e.counts and e.secs or nil end, say = U.Clock, low = true,
        tip = "From coming in to leaving, without the runs cut short" },
    { key = "gold", head = "Gold by farm run", cap = "Gold a run", col = METRICS[2].col, of = METRICS[2].of, say = U.Gold, high = true, money = true, tip = METRICS[2].tip },
    { key = "outside", head = "Time outside", cap = "Outside", col = METRICS[4].col, ink = U.TIME, of = function(e) return e.gap end, say = U.Clock, low = true,
        tip = "From leaving one run to entering the next: resets, selling, repairs" },
    { key = "mobs", head = "Mobs by farm run", cap = "Mobs a run", col = METRICS[3].col, ink = BG.GOOD, of = METRICS[3].of, say = METRICS[3].say, high = true, tip = METRICS[3].tip },
}
local function Farming(o) return DG.TopicNow() == "farm" and o.farm and #o.farm.farms > 0 end
local function FarmRuns(o)
    local by, list, B = {}, {}, ns.Farm.Best(o.farm.runs)
    local gaps = ns.Farm.Gaps(o.farm.runs, o.farm.farms)
    for _, r in ipairs(o.farm.runs) do by[r.t] = r end
    for _, e in ipairs(U.Runs(o)) do
        local r = e.farm and by[e.t]
        -- (not the run you're in: it isn't over)
        if e.farm and not (e.run and e.run.open and not (r and r.secs)) then
            e.secs, e.gap, e.mark = r and r.secs, gaps[e.t], ""
            e.counts = e.secs and B and r[B.mobs and "kills" or "n"] >= B.need or false
            list[#list + 1] = e
        end
    end
    return list
end

-- What was picked: the figure, how many runs and how far back. The farms' chart
-- keeps its own, so neither moves the other.
local picked = DG.state
local function Pick(farm)
    if farm then DG.state.farm = DG.state.farm or {} end
    picked = farm and DG.state.farm or DG.state
    return picked
end

-- What is shown: `n` runs, `skip` newer ones left out at the right.
local function Window(o, total)
    local s = picked
    if s.graphOf ~= o.id then s.graphOf, s.skip = o.id, 0 end
    local n = tonumber(s.span) or total
    n = math.max(math.min(GR.fewest, total), math.min(total, n))
    s.skip = math.max(0, math.min(total - n, s.skip or 0))
    return n, s.skip
end
local function Show(n, skip, total)
    local s = picked
    n = math.max(math.min(GR.fewest, total), math.min(total, math.floor(n + 0.5)))
    skip = math.max(0, math.min(total - n, math.floor(skip + 0.5)))
    local span = n >= total and "all" or n
    if s.span == span and s.skip == skip then return end
    s.span, s.skip = span, skip
    ns.Chron.Render()
end

-- The strip's own mouse: the frame's body moves it, a handle resizes it, a click
-- outside brings it there; with every run shown, a drag across it picks the
-- runs it crosses. Kept on screen while it is held (the page is written again
-- at every step). What the mouse would take lights up, with the game's own
-- resize or move cursor (Joe, 2026-12-22: "not obvious enough I can click and
-- drag the timeline").
local EDGE = GR.grip + 2        -- the mouse's reach past the strip's ends
local function Strip(pen)
    local h = pen:Take("strip", function()
        local f = CreateFrame("Button", nil, pen.parent)
        local function X()
            local x = GetCursorPosition()
            return (x / (f:GetEffectiveScale() or 1) - (f:GetLeft() or 0)) * 1.2 + GR.s0 - EDGE
        end
        -- the frame's ends on the strip, and which part of it x is on
        local function Ends(self)
            local step = (GR.s1 - GR.s0) / self.total
            return GR.s1 - (self.n + self.skip) * step, GR.s1 - self.skip * step
        end
        local function Part(self, x)
            local a, b = Ends(self)
            if x >= a - EDGE and x <= a + 3 then return "old" end
            if x >= b - 3 and x <= b + EDGE then return "new" end
            if self.n >= self.total then return "pick" end
            return x > a and x < b and "all" or "out"
        end
        local lit = Book.Solid(f, "OVERLAY", { 255, 244, 214 }, 0.4, 7)
        lit:SetBlendMode("ADD")
        lit:Hide()
        f.lit = lit
        local function Light(self)
            local part = self.drag and self.drag.part or self.over and Part(self, X()) or nil
            local a, b = Ends(self)
            if part == "old" then Book.Box(lit, a - GR.grip, GR.strip - 3, a, GR.strip + GR.stripH + 3)
            elseif part == "new" then Book.Box(lit, b, GR.strip - 3, b + GR.grip, GR.strip + GR.stripH + 3)
            elseif part == "all" then Book.Box(lit, a, GR.strip, b, GR.strip + GR.stripH) end
            lit:SetAlpha(part == "all" and 0.45 or 1)
            lit:SetShown(part == "old" or part == "new" or part == "all")
            if self.part ~= part and SetCursor then
                pcall(SetCursor, (part == "old" or part == "new" or part == "pick") and "UI_RESIZE_CURSOR" or part and "UI_MOVE_CURSOR" or nil)
            end
            self.part = part
        end
        f.Light = Light
        local function Move(self)
            if not IsMouseButtonDown("LeftButton") or not pen.parent:IsVisible() then
                self.drag = nil
                if not self:IsVisible() then self.over = nil end
                self:SetScript("OnUpdate", self.over and Light or nil)
                Light(self)
                return
            end
            local g, step = self.drag, (GR.s1 - GR.s0) / self.total
            if g.part == "pick" then
                local x = math.max(GR.s0, math.min(GR.s1, X()))
                if math.abs(x - g.x) < 5 and not g.on then return end
                g.on = true
                local skip = math.floor((GR.s1 - math.max(x, g.x)) / step)
                Show(math.ceil((GR.s1 - math.min(x, g.x)) / step) - skip, skip, self.total)
                return
            end
            local by = math.floor((X() - g.x) / step + 0.5)
            if g.part == "old" then Show(math.min(g.n - by, self.total - g.skip), g.skip, self.total)
            elseif g.part == "new" then
                local n = math.max(GR.fewest, math.min(g.n + by, g.n + g.skip))
                Show(n, g.skip + g.n - n, self.total)
            else Show(g.n, g.skip - by, self.total) end
            Light(self)
        end
        f:SetScript("OnMouseDown", function(self, button)
            if button ~= "LeftButton" then return end
            if GameTooltip then GameTooltip:Hide() end
            local x, step = X(), (GR.s1 - GR.s0) / self.total
            local part = Part(self, x)
            if part == "out" then part = "all" Show(self.n, (GR.s1 - x) / step - self.n / 2, self.total) end
            self.drag = { x = x, n = self.n, skip = picked.skip, part = part }
            self:SetScript("OnUpdate", Move)
        end)
        f:SetScript("OnEnter", function(self)
            self.over = true
            if self.drag then return end
            self:SetScript("OnUpdate", Light)
            Light(self)
            if not GameTooltip then return end
            Book.Tip.Open(self, "ANCHOR_RIGHT")
            Book.Tip.Title("All " .. self.total .. " runs")
            LG.Tip(self.n >= self.total and "Drag a handle inward, or drag across the runs you want to see closer. The mouse wheel does it over the chart."
                or "Drag the frame to look further back, or a handle to show more or fewer. The mouse wheel does it over the chart.", 0.8, 0.8, 0.8, true)
            Book.Tip.Show()
        end)
        f:SetScript("OnLeave", function(self)
            self.over = nil
            if not self.drag then self:SetScript("OnUpdate", nil) Light(self) end
            if GameTooltip then GameTooltip:Hide() end
        end)
        return f
    end, function(f) if not f.drag then f:Hide() end end)
    Book.Box(h, GR.s0 - EDGE, GR.strip - 4, GR.s1 + EDGE, GR.strip + GR.stripH + 4)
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
    local farm = Farming(o)
    local METRICS, state = farm and FARM or METRICS, Pick(farm)
    local list = {}                 -- newest first; farming's runs are charted with their own page open
    if farm then list = FarmRuns(o)
    else for _, e in ipairs(U.Runs(o)) do if not e.farm then list[#list + 1] = e end end end
    for _, e in ipairs(list) do
        if not farm then e.len, e.mark = U.Time(o, e.run or e.line) end
        e.kills = e.run and e.run.kills or e.line and e.line.kills
    end
    local total = #list
    if total < 2 then
        pen:Sub(farm and FARM[1].head or "Run by run", GR.x0, GR.head, GR.x1)
        if farm then U.Nothing(pen, 299, 520, total == 0 and "Every farm run is charted here." or "The chart starts with your second farm run.") return end
        U.Nothing(pen, 299, 520, total == 0 and #o.log > 0 and "Farming's runs aren't charted here." or total == 0 and o.entered and U.Untold(o, "runs of it") or total == 0 and "Every run is charted here." or "The chart starts with your second run.")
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
        if x.key == state.metric and has > 1 then m = x end
    end
    local line = not farm and DG.state.graph ~= "bars" or n > GR.line
    -- the heading, how far back, and the bars or line switch (the battlegrounds' chip)
    local left = GR.x1
    if n <= GR.line and not farm then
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
    local slope = not farm and c > 2 and (c * xy - xs * ys) / (c * xx - xs * xs) or nil
    local at = slope and (ys - slope * xs) / c
    if slope then
        local on = DG.state.trend ~= false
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
        end, function() if on then DG.state.trend = false else DG.state.trend = nil end Book.Sound("view") ns.Chron.Render() end)
        left = x - w - 10
    end
    if farm and m.key == "time" and not line then
        for _, e in ipairs(shown) do if e.secs and not e.counts then
            left = left - 6
            left = left - pen:Text("gari", 14, FADED, "pale: cut short", left, GR.head, "r") - 10
            break
        end end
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
        else pen:Text("friz", 15, x.ink or INK, x.say(val), cx, GR.fig, "m") end
        if x == m then pen:Fill(RUBRIC, 1, cx - 34, GR.fig + 5, cx + 34, GR.fig + 7) end
        if all then
            pen:Row(cx - 47, GR.cap - 11, cx + 47, GR.fig + 8, function()
                local T = Book.Tip
                T.Title(x.tip)
                T.Rule()
                if val then T.Fig(k < ka and "These " .. U.Plural(k, "run") or "On average", x.say(val), T.HEAD) end
                if k < ka then T.Fig("All " .. ka .. " runs", x.say(all)) end
                if x ~= m and ka > 1 then T.Hint("Click to chart it") end
                return true
            end, x ~= m and ka > 1 and function()
                state.metric = x.key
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
    -- a farm run far longer than the others is drawn broken, or they'd all look the same
    local cap = mx
    if farm and not line then
        local two = 0
        for _, e in ipairs(shown) do local a = m.of(e) if a and a < mx then two = math.max(two, a) end end
        if two > 0 and mx > two * 1.8 then cap = math.max(two * 1.35, sum / k * 1.2) end
    end
    local h, step = GR.base - GR.top, math.min(GR.wide, (GR.p1 - GR.x0) / n)
    local x0 = (GR.x0 + GR.p1) / 2 - step * n / 2
    local function X(i) return x0 + (i - 0.5) * step end
    -- bars stand on zero; the line runs from the lowest run to the highest, as a
    -- stock's does, so a change of a few minutes shows
    local function Y(a)
        if not line then return GR.base - h * math.min(a, cap) / math.max(cap, 0.01) end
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
                if px then pen:Stroke(px, py, x, y, 1.7) end
                px, py = x, y
                pts[#pts + 1] = { x, y }
                -- a dot a run while they stand apart; the best always has one
                if best and best.e == e then pen:Dot(x, y, 3, RUBRIC) elseif step >= 9 then pen:Dot(x, y, 2.2, INK) end
            else
                local col, cross = (m.key == "time" or m.key == "pace") and e.mark ~= "" and FADED or m.col, best and best.e == e
                local top = math.min(y, GR.base - 3)
                if a > cap then
                    pen:Engr(x - cw / 2, top, x + cw / 2, top + 11, col, cross)
                    top = top + 15
                end
                pen:Engr(x - cw / 2, top, x + cw / 2, GR.base + 1, col, cross)
                -- (at the very top it stands at the right, in the same red)
                if farm and cross and step >= 26 and y - 4 > GR.top + 11 then pen:Text("friz", 12, RUBRIC, m.say(a), x, y - 4, "m") end
            end
        elseif farm and m.key == "time" and e.secs and not line then
            pen:Fill(FADED, 0.35, x - cw / 2, math.min(Y(e.secs), GR.base - 3), x + cw / 2, GR.base, "ARTWORK", 3)
        elseif step >= 5 then pen:Fill(FADED, 0.5, x - 2, GR.base - 4, x + 2, GR.base - 3) end
        if step >= 4 or i % 5 == 0 then
            local day = i == 1 or date("%Y%m%d", e.t) ~= date("%Y%m%d", shown[i - 1].t)
            pen:Fill(BG.SEPIA, 0.8, math.floor(x), GR.base + 3, math.floor(x) + 1, GR.base + (day and step >= 4 and 9 or 6), "ARTWORK", 5)
        end
        if step >= 4 then
            pen:Row(x - step / 2, GR.top - 1, x + step / 2, GR.base + 1, function()
                return DG.RunTip(e, "Click to open the run", a and { m.cap .. (best and best.e == e and (m.key == "time" and ", the fastest shown" or ", the best shown") or ""), m.say(a) }
                    or farm and m.key == "time" and e.secs and { "Cut short", U.Clock(e.secs) } or nil)
            end, function() DG.Topic("runs") DG.Night(e.t) end)
        end
    end
    if slope and DG.state.trend ~= false then
        -- cut where it would leave the chart
        local xa, ya, xb, yb = X(1), Y(at + slope), X(n), Y(at + slope * n)
        local function Cut(x, y, x2, y2)
            local to = math.max(GR.top, math.min(GR.base, y))
            return y == to and x or x + (x2 - x) * (to - y) / (y2 - y), to
        end
        local x1, y1 = Cut(xa, ya, xb, yb)
        local x2, y2 = Cut(xb, yb, xa, ya)
        pen:Stroke(x1, y1, x2, y2, 2, RUBRIC)
    end
    -- under the line a wash of the figure's own colour, deepest at the line and
    -- gone at the foot: columns side by side, their tops under the line
    if #pts > 1 then
        local q, w = 1, 1.2
        local tall = GR.base - GR.top
        for x = pts[1][1], pts[#pts][1] - w / 2, w do
            local mid = x + w / 2
            while pts[q + 2] and mid > pts[q + 1][1] do q = q + 1 end
            local a, b = pts[q], pts[q + 1]
            local y = a[2] + (b[2] - a[2]) * (mid - a[1]) / math.max(0.01, b[1] - a[1])
            if GR.base - y > 0.5 then pen:Shade(m.col, 0.06 + 0.34 * (GR.base - y) / tall, 0.06, x, y, x + w, GR.base) end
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
    -- a brass handle at each end, ridged where the thumb goes
    for _, x in ipairs({ fa - GR.grip, fb }) do
        local x1, t, f = x + GR.grip, GR.strip - 3, S + 3
        pen:Fill({ 58, 30, 8 }, 1, x, t, x1, f, "ARTWORK", 4)
        pen:Fill({ 206, 156, 62 }, 1, x + 1, t + 1, x1 - 1, f - 1, "ARTWORK", 5)
        pen:Fill({ 246, 214, 134 }, 1, x + 1, t + 1, x1 - 1, t + 2, "ARTWORK", 6)
        pen:Fill({ 138, 90, 26 }, 1, x + 1, f - 2, x1 - 1, f - 1, "ARTWORK", 6)
        for _, dx in ipairs({ 3, 5 }) do pen:Fill({ 86, 48, 12 }, 1, x + dx, t + 5, x + dx + 1, f - 5, "ARTWORK", 6) end
    end
    local hot = Strip(pen)
    hot.total, hot.n, hot.skip = total, n, skip
    if hot.over or hot.drag then hot:Light() end
    Wheel(pen, n, skip, total)
end
