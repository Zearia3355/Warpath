-- Warpath: the raids in the chronicle's Dungeons tab (3.10.5)
-- Behind the contents' second tab: every raid as a card, and a Record of
-- their own beside them (raids stay out of the dungeons' totals: Joe,
-- 2026-12-21). A raid's page: its plate, the best and worst there, gear kept;
-- facing it the nights, listed like the run history. A night opens on a page
-- of its own (Joe, 2026-12-22): who came, and every boss in the order it
-- fell with its loot under it. Drawn with Book.Pen; the parts it shares with
-- a dungeon's pages (plate, loot, names, tooltips) are ChronDungeonPage.lua's.
local ADDON, ns = ...
local Book, LG, BG = ns.Book, ns.ChronLedger, ns.ChronBattle
local INK, FADED, RUBRIC = Book.INK, Book.FADED, Book.RUBRIC
local CX, RCX = LG.G.CX, LG.G.RCX
local D = " \194\183 "
local DG = ns.ChronDungeons
local U = DG.U
local DL = ns.DungeonLore
local LABELS = { "Nights", "Bosses", "Loot", "Raiders" }

---------------------------------------------------------------- what's known of a raid

local function Info(o) return DL.Raid(o.id) or { name = o.name, place = "", bosses = {} } end

-- A raid nobody here has entered: the same shape Gather gives the others.
function DG.RaidRow(rec, r)
    local o = rec.dg[r.id]
    return o and o.entered and o or { id = r.id, name = r.name, art = r.art, raid = true, runs = 0, secs = 0, bosses = {}, log = {}, kills = 0,
        deaths = 0, gold = 0, wipes = 0, bwipes = {}, bfast = {}, feats = {}, rolls = { n = 0, won = 0, sum = 0 } }
end

local function Epic(d) return (d.q or 0) >= 4 end
local function Epics(run)
    if not run.drops and not run.calls then return nil end
    local n, mine, dark = 0, 0, 0
    for _, d in ipairs(DG.Loot(run)) do
        if Epic(d) and not d.again then
            n = n + 1
            if d.me then mine = mine + 1 end
            if d.called and not d.winner then dark = dark + 1 end      -- nobody knows who has it
        end
    end
    return n, mine, dark
end

-- One night: { o, run, t, secs, n (bosses down), wipes, deaths, epics,
-- fell = { { name, t, dur } }, tried = { [boss] = wipes }, came = { { name, class } } }
local function Night(o, run)
    local x = { o = o, run = run, t = run.t, secs = run.secs or run.len or 0, len = run.len or 0, deaths = run.deaths, wipes = run.wipes, fell = {}, tried = {} }
    local seen = {}
    local function Is(b) return DL.RaidBoss(o.id, b) end
    for _, b in ipairs(run.fell or run.bosses or {}) do
        local name = Is(type(b) == "table" and b.name or b)
        if not seen[name] then
            seen[name] = true
            x.fell[#x.fell + 1] = { name = name, t = type(b) == "table" and b.t or nil, dur = type(b) == "table" and b.dur or nil }
        end
    end
    x.n = #x.fell
    local pulls = ns.Deeds.Pulls(run.pulls)
    for _, p in ipairs(pulls) do if not p.kill and not p.reset then local b = Is(p.name) x.tried[b] = (x.tried[b] or 0) + 1 end end
    -- a night from before single pulls were kept: with only the one night,
    -- the raid's own counts are that night's
    if #pulls == 0 and #o.log == 1 then
        for b, n in pairs(o.bwipes) do if n > 0 then local c = Is(b) x.tried[c] = (x.tried[c] or 0) + n end end
        for _, f in ipairs(x.fell) do
            if not f.dur then for b, s in pairs(o.bfast) do if Is(b) == f.name then f.dur = s end end end
        end
    end
    x.epics, x.mine, x.dark = Epics(run)
    x.came = {}
    for name, class in pairs(ns.Deeds.Roster(run.roster)) do x.came[#x.came + 1] = { name = name, class = class } end
    table.sort(x.came, function(a, b) if a.class ~= b.class then return a.class < b.class end return a.name < b.name end)
    return x
end

local function Look(o)
    local info = Info(o)
    local v = { info = info, bosses = {}, nights = {}, drops = {}, came = {}, slain = 0, epics = nil, mine = 0, fight = 0 }
    local by = {}
    local function At(b)
        b = DL.RaidBoss(o.id, b)
        by[b] = by[b] or { name = b, n = 0, wipes = 0, deaths = 0 }
        return by[b]
    end
    for b, n in pairs(o.bosses) do local e = At(b) e.n = e.n + n end
    for b, n in pairs(o.bwipes) do local e = At(b) e.wipes = e.wipes + n end
    for b, n in pairs(o.bdeaths or {}) do local e = At(b) e.deaths = e.deaths + n v.deaths = true end
    for b, s in pairs(o.bfast) do local e = At(b) if not e.fast or s < e.fast then e.fast = s end end
    for _, b in ipairs(info.bosses) do v.bosses[#v.bosses + 1] = by[b] or { name = b, n = 0, wipes = 0, deaths = 0 } by[b] = nil end
    local odd = {}
    for _, e in pairs(by) do odd[#odd + 1] = e end
    table.sort(odd, function(a, b) return a.name < b.name end)
    for _, e in ipairs(odd) do v.bosses[#v.bosses + 1] = e end
    for _, e in ipairs(v.bosses) do if e.n > 0 then v.slain = v.slain + 1 end end
    local came = {}
    for i, run in ipairs(o.log) do
        local x = Night(o, run)
        v.nights[i] = x
        v.fight = v.fight + x.len
        if x.epics then v.epics, v.mine, v.dark = (v.epics or 0) + x.epics, v.mine + x.mine, (v.dark or 0) + x.dark end
        for _, m in ipairs(x.came) do
            local e = came[m.name] or { name = m.name, class = m.class, n = 0, t = 0, epics = 0 }
            e.n, e.t = e.n + 1, math.max(e.t, run.t)
            came[m.name] = e
        end
        for _, d in ipairs(DG.Loot(run)) do v.drops[#v.drops + 1] = { d = d, t = run.t } end
    end
    -- who won the epics
    for _, e in ipairs(v.drops) do
        local d = e.d
        if Epic(d) and d.winner and not d.again then
            local m = came[d.winner]
            if not m then m = { name = d.winner, class = d.wclass, n = 0, t = 0, epics = 0 } v.top = v.top or m came[d.winner] = m end
            m.epics = m.epics + 1
        end
    end
    v.top = nil
    for _, m in pairs(came) do
        if m.epics > 0 and (not v.top or m.epics > v.top.epics or (m.epics == v.top.epics and m.name < v.top.name)) then v.top = m end
        if m.n > 0 then v.came[#v.came + 1] = m end
    end
    table.sort(v.came, function(a, b) if a.n ~= b.n then return a.n > b.n end return a.name < b.name end)
    return v
end

-- The fastest and longest kills and the boss that cost most, over some raids'
-- looks; a kill's length from its night, else the raid's fastest for it.
local function Extremes(list)
    local x = {}
    for _, v in ipairs(list) do
        local timed = {}
        for _, n in ipairs(v.nights) do
            for _, f in ipairs(n.fell) do
                if f.dur and f.dur > 0 then
                    timed[f.name] = true
                    if not x.fast or f.dur < x.fast.dur then x.fast = { dur = f.dur, name = f.name, t = n.t, o = n.o } end
                    if not x.slow or f.dur > x.slow.dur then x.slow = { dur = f.dur, name = f.name, t = n.t, o = n.o } end
                end
            end
        end
        for _, b in ipairs(v.bosses) do
            if b.fast and not timed[b.name] then
                if not x.fast or b.fast < x.fast.dur then x.fast = { dur = b.fast, name = b.name } end
                if not x.slow or b.fast > x.slow.dur then x.slow = { dur = b.fast, name = b.name } end
            end
            if b.wipes > 0 and (not x.hard or b.wipes > x.hard.wipes) then x.hard = b end
        end
    end
    return x
end

-- "Fastest kill | 1:32 | Old Gloomlurker", banded; rows: { label, figure, detail, bad, ink, tip }
local function Facts(pen, x0, x1, y, rows)
    U.Bands(pen, #rows, y, 20, x0, x1)
    for i, e in ipairs(rows) do
        local by = y + i * 20 - 6
        if e.tip and e[2] then pen:Row(x0, by - 14, x1, by + 6, e.tip) end
        pen:Text("friz", 13, INK, e[1], x0 + 8, by)
        local w = pen:Text(e[2] and "garb" or "gari", e[2] and 15 or 14, e[2] and (e.bad and RUBRIC or INK) or FADED, e[2] or "none yet", x0 + 124, by)
        if e[2] and e[3] then pen:Text("gari", 14, e.ink or FADED, e[3], x1 - 6, by, "r", { room = x1 - 6 - (x0 + 124 + w + 12), who = e.who }) end
    end
end
local function KillRows(x)
    local T = Book.Tip
    local function Kill(e)
        return e and e.t and function()
            T.Emblem(DG.PlaceEmblem(e.o))
            T.Title(e.name)
            T.What(e.o.name)
            T.Rule()
            T.Fig("Slain in", U.Clock(e.dur), T.HEAD)
            T.Fig("Night", T.Day(e.t))
            return true
        end or nil
    end
    return { { "Fastest kill", x.fast and U.Clock(x.fast.dur), x.fast and x.fast.name, tip = Kill(x.fast) }, { "Longest kill", x.slow and U.Clock(x.slow.dur), x.slow and x.slow.name, tip = Kill(x.slow) },
        { "Hardest boss", x.hard and U.Plural(x.hard.wipes, "wipe"), x.hard and x.hard.name, bad = true, tip = x.hard and function()
            T.Title(x.hard.name)
            T.Rule()
            T.Fig("Wipes", x.hard.wipes, T.DEATH)
            T.Fig("Slain", x.hard.n > 0 and T.Times(x.hard.n) or "not yet")
            if x.hard.fast then T.Fig("Fastest kill", U.Clock(x.hard.fast)) end
            return true
        end } }
end

---------------------------------------------------------------- the cards and their Record

local function Each(rec)
    local list, known = {}, {}
    for i, r in ipairs(DL.RAID) do list[i] = DG.RaidRow(rec, r) known[r.id] = true end
    for _, o in ipairs(rec.rows) do if o.raid and not known[o.id] then list[#list + 1] = o end end
    return list
end

function DG.RaidCards(pen, rec)
    local list, down = Each(rec), 0
    for _, o in ipairs(list) do o.look = Look(o) if o.look.slain > 0 then down = down + 1 end end
    pen:Title("The Raids", "bosses down in " .. down .. " of " .. #list, RCX)
    local pitch = math.min(53, math.floor(477 / #list))
    local h = pitch - 8
    for i, o in ipairs(list) do
        local y0, v = 160 + (i - 1) * pitch, o.look
        local on, m, last = o.entered, y0 + h / 2, o.log[1]
        local tile = DG.Frames().tiles
        tile[i] = { o = o, hot = pen:Card(596, y0, 992, y0 + h, function()
            return DG.DungeonTip(o, "Click to open its page")
        end, function() DG.Open(o.id) end) }
        U.Emblem(pen, o, 602, m - 18, 36)
        local w = pen:Text("friz", 14, on and RUBRIC or FADED, o.name, 648, on and m - 2 or m + 5, "l", { a = on and 1 or 0.75 })
        if on then
            pen:Pips(648, m + 4, v.slain, #v.bosses, math.min(14, 210 / math.max(1, #v.bosses)), 10)
            pen:Text("garb", 16, INK, v.slain .. " of " .. #v.bosses, 966, m + 6, "r")
            local n = U.Plural(o.runs, "night")
            local long = last and n .. D .. U.Day(last.t) or n
            pen:Text("gari", 14, FADED, 656 + w + Book.Measure("gari", 14, long) < 900 and long or n, 656 + w, m - 2)
        end
        pen:Go(982, m + 5, on or false)
    end
end

function DG.RaidRecord(pen, rec)
    local looks, all, n, secs, b, w, dd, ep, mine, since, came = {}, {}, 0, 0, 0, 0, 0, nil, 0, nil, {}
    for _, o in ipairs(Each(rec)) do
        if o.entered then
            local v = Look(o)
            looks[#looks + 1] = v
            n, secs, w, dd = n + o.runs, secs + o.secs, w + o.wipes, dd + o.deaths
            for _, e in ipairs(v.bosses) do b = b + e.n end
            if v.epics then ep, mine = (ep or 0) + v.epics, mine + v.mine end
            if o.first and (not since or o.first < since) then since = o.first end
            for _, x in ipairs(v.nights) do x.of = #v.bosses all[#all + 1] = x end
            for _, m in ipairs(v.came) do
                if not ns.IsMe(m.name) then
                    local e = came[m.name] or { name = m.name, class = m.class, n = 0 }
                    e.n = e.n + m.n
                    came[m.name] = e
                end
            end
        end
    end
    table.sort(all, function(a, c) return a.t > c.t end)
    pen:Title("The Raid Record", n > 0 and "since " .. U.Day(since or all[1] and all[#all].t or time()) or U.Mine() and "begins with your first raid" or nil, CX, true)
    if n == 0 then
        local who = DG.state.who
        if who == "me" or who == "all" then U.Nothing(pen, CX, 200, "The first raid you enter begins this record:", "its nights, its kills and who was at your side.")
        else U.Nothing(pen, CX, 200, "Nothing shared yet. Their raid records", "arrive when they're online with Warpath.") end
        return
    end
    local by = DG.Shares(rec, true)
    local function W(label, key) return DG.WhoTip(label, by, key) end
    U.Panel(pen, { { "Nights", n, INK, tip = W("Nights", "runs") }, { "Time inside", U.Dur(secs), U.TIME, tip = W("Time inside", "secs") },
        { "Per night", U.Dur(secs / n), U.TIME, tip = W("Per night", "avg") }, { "Epics dropped", ep, U.EPIC },
        { "Bosses slain", b, BG.GOOD, tip = W("Bosses slain", "bosses") }, { "Wipes", w, U.Bad(w), tip = W("Wipes", "wipes") },
        { DG.state.who == "me" and "Your deaths" or "Deaths", dd, U.Bad(dd), tip = W("Deaths", "deaths") }, { "Epics won", ep and mine, U.EPIC } })
    pen:Sheet(DG.G.sheet)
    local x0, x1 = 106, 492
    local who = DG.state.who
    pen:Sub("Latest nights", x0, 288, 280)
    pen:Cap("Bosses", 348, 287, "r") pen:Cap("Wipes", 402, 287, "r") pen:Cap("Time", 480, 287, "r")
    if #all == 0 then pen:Text("gari", 14, FADED, "Totals are shared, single nights aren't.", 110, 311) end
    pen:List("latest", who, { 102, 296, 496, 359 }, #all, 21, function(p, i, xr)
        local x = all[i]
        if i % 2 == 1 then p:Band(102, 0, xr, 21) end
        p:Row(102, 0, xr, 21, function() return DG.RunTip({ o = x.o, run = x.run, t = x.t, n = x.n }, "Click to open the night") end, function() DG.Open(x.o.id, x.t) end)
        p:Text("friz", 13, INK, U.Day(x.t), 110, 15)
        p:Text("friz", 13, RUBRIC, x.o.name, 160, 15, "l", { room = 130 })
        U.Num(p, x.n .. " of " .. x.of, 348, 15)
        if x.wipes then U.Num(p, x.wipes, 402, 15, U.Bad(x.wipes)) end
        U.Num(p, U.Dur(x.secs), 480, 15)
    end)
    pen:Sub("Best and worst", x0, 384, x1)
    Facts(pen, 102, 496, 392, KillRows(Extremes(looks)))
    pen:Sub("At your side", x0, 476, x1)
    local list = {}
    for _, m in pairs(came) do list[#list + 1] = m end
    table.sort(list, function(a, c) if a.n ~= c.n then return a.n > c.n end return a.name < c.name end)
    if #list == 0 then pen:Text("gari", 14, FADED, "Everyone who raids with you is counted here.", 110, 499) end
    pen:List("side", who, { 102, 484, 496, 560 }, #list, 19, function(p, i, xr)
        local m = list[i]
        if i % 2 == 1 then p:Band(102, 0, xr, 19) end
        local who = U.NameHover(m)
        if who then p:Row(102, 0, xr, 19, function() Book.Tip.Person(who) return true end) end
        local ink = Book.ClassInk(m.class) or INK
        local a = p:Text("friz", 13, ink, m.name:match("^[^%-]+"), 110, 14, "l", { room = 180 })
        p:Text("gari", 14, ink, (m.class or ""):lower(), 118 + a, 14)
        U.Num(p, U.Plural(m.n, "night"), xr - 8, 14)
    end)
    pen:Sub("Kept from the raids", x0, 582, x1)
    local kept = {}
    for _, k in ipairs(rec.kept) do if rec.dg[k.dg] and rec.dg[k.dg].raid then kept[#kept + 1] = k end end
    if #kept == 0 then pen:Text("gari", 14, FADED, "Raid gear you win and wear for half an hour is written here.", 110, 605) end
    pen:List("keptraids", who, { 102, 590, 496, 628 }, #kept, 19, function(p, i, xr)
        local k = kept[i]
        if i % 2 == 1 then p:Band(102, 0, xr, 19) end
        p:Row(102, 0, xr, 19, function() return DG.KeptTip(k, rec) end)
        local detail = rec.dg[k.dg].name .. ", " .. U.Day(k.t)
        p:Text("friz", 13, DG.QUALITY[k.q] or INK, U.ItemName(k.item), 110, 14, "l", { room = xr - 24 - Book.Measure("gari", 14, detail) - 110 })
        p:Text("gari", 14, FADED, detail, xr - 8, 14, "r")
    end)
end

---------------------------------------------------------------- a raid's left page

-- The banners' figures, broken down.
local function RaidFigs(o, v)
    local T = Book.Tip
    local function Of(title, draw)
        return function() T.Title(title) draw() return true end
    end
    return {
        bosses = Of("Bosses", function()
            local left = {}
            for _, b in ipairs(v.bosses) do if b.n == 0 then left[#left + 1] = b.name end end
            T.Rule()
            T.Bar("Slain", #v.bosses > 0 and v.slain / #v.bosses or 0, v.slain .. " of " .. #v.bosses, T.HEAD)
            if #left > 0 then
                T.Head("Still standing")
                T.List(left, 4, function(b) T.State(b) end)
            end
        end),
        runs = Of("Nights", function()
            T.Rule()
            if #v.nights == 0 then T.Note("Only their totals are shared.") return end
            T.Fig("First", T.Day(o.first or v.nights[#v.nights].t))
            T.Fig("Last", T.Day(v.nights[1].t))
            if o.secs > 0 and o.runs > 0 then T.Fig("Average night", U.Dur(o.secs / o.runs)) end
        end),
        fight = Of("Fighting", function()
            T.Note("From the first pull to the last boss.")
            T.Rule()
            if o.secs > 0 then T.Bar("Of your time inside", v.fight / o.secs, math.min(100, math.floor(v.fight / o.secs * 100 + 0.5)) .. "%") end
            if #v.nights > 0 then T.Fig("A night", U.Dur(v.fight / #v.nights)) end
        end),
        secs = Of("Time inside", function()
            T.Rule()
            if o.runs > 0 then T.Fig("A night", U.Dur(o.secs / o.runs), T.HEAD) end
            local long
            for _, x in ipairs(v.nights) do if not long or x.secs > long.secs then long = x end end
            if long then T.Fig("Longest night", U.Dur(long.secs) .. ", " .. T.Day(long.t)) end
        end),
        wipes = Of("Wipes", function() if o.wipes == 0 then T.Note("None yet.") end DG.ByBoss(v.bosses, "wipes", o.wipes) end),
        deaths = Of("Deaths", function() if o.deaths == 0 then T.Note("None yet.") end DG.ByBoss(v.bosses, "deaths", o.deaths) end),
        came = Of("Raiders", function()
            T.Note("Who came most often.")
            T.Rule()
            local n = math.max(1, #v.nights)
            T.List(v.came, 5, function(m) T.Bar(U.ClassHex(m.class) .. U.Short(m.name) .. "|r", m.n / n, U.Plural(m.n, "night"), nil, T.WHAT) end)
        end),
        epics = Of("Epics", function()
            T.Rule()
            if (v.epics or 0) == 0 then T.Note("None dropped yet.") return end
            T.Bar("Won by you", v.mine / v.epics, v.mine .. " of " .. v.epics, T.HEAD)
            local list = {}
            for _, m in ipairs(v.came) do if m.epics > 0 and not ns.IsMe(m.name) then list[#list + 1] = m end end
            table.sort(list, function(a, b) if a.epics ~= b.epics then return a.epics > b.epics end return a.name < b.name end)
            T.List(list, 4, function(m) T.Bar(U.ClassHex(m.class) .. U.Short(m.name) .. "|r", m.epics / v.epics, m.epics, nil, T.WHAT, T.BAR.rest) end)
            if (v.dark or 0) > 0 then T.Note("Who got " .. v.dark .. " more isn't known.") end
        end),
    }
end

local function Left(pen, rec, o, v)
    local info = v.info
    pen:Title(o.name, info.place .. (o.entered and (D .. U.Plural(o.runs, "night")) or ""), CX)
    local own = RaidFigs(o, v)
    local function W(label, key) return #(o.by or {}) > 1 and DG.WhoTip(label, o.by, key) or own[key] end
    local figs = o.entered and { { "Bosses", v.slain .. " of " .. #v.bosses, tip = own.bosses }, { "Nights", o.runs, tip = W("Nights", "runs") }, { "Fighting", v.fight > 0 and U.Dur(v.fight), tip = own.fight }, { "Inside", o.secs > 0 and U.Dur(o.secs), tip = W("Time inside", "secs") },
        { "Wipes", o.wipes, tip = W("Wipes", "wipes") }, { "Deaths", o.deaths, tip = W("Deaths", "deaths") }, { "Raiders", #v.came > 0 and #v.came, tip = own.came }, { "Epics", v.epics, tip = own.epics } }
    DG.Hero(pen, o, figs or nil, function() return DG.DungeonTip(o) end)
    pen:Sub("Best and worst here", 96, 456, 502)
    local st = DG.RollStats(v.drops)
    local rows, top, c = KillRows(Extremes({ v })), v.top, st.cruel
    rows[4] = { "Most epics won", top and top.epics, top and (ns.IsMe(top.name) and "you" or U.Short(top.name)), ink = top and Book.ClassInk(top.class), who = top and U.NameHover(top) }
    rows[5] = { "Cruellest loss", c and (c.roll .. " to " .. c.wroll), c and U.ItemName(c.item), bad = true, tip = c and function() return DG.RollTip(c, { o.name, c.t and U.Day(c.t) or "" }) end }
    Facts(pen, 96, 502, 464, rows)
    pen:Sub("Kept from here", 96, 592, 368)
    local kept = {}
    for _, k in ipairs(rec.kept) do if k.dg == o.id then kept[#kept + 1] = k end end
    if #kept == 0 then
        pen:Text("gari", 14, FADED, "Gear you win here and wear", 104, 614)
        pen:Text("gari", 14, FADED, "for half an hour is written here.", 104, 632)
    elseif #kept == 1 then
        local k = kept[1]
        pen:Row(96, 600, 368, 638, function() return DG.KeptTip(k, rec) end)
        pen:Text("friz", 13, DG.QUALITY[k.q] or INK, U.ItemName(k.item), 104, 614, "l", { room = 260 })
        pen:Text("gari", 14, FADED, (k.boss and ("from " .. DL.RaidBoss(o.id, k.boss):gsub("^Priestess", "the Priestess") .. ", ") or "") .. U.Day(k.t), 104, 632, "l", { room = 260 })
    else
        pen:List("kepthere", o.id .. DG.state.who, { 96, 600, 372, 638 }, #kept, 19, function(p, i, xr)
            local k = kept[i]
            if i % 2 == 1 then p:Band(96, 0, xr, 19) end
            p:Row(96, 0, xr, 19, function() return DG.KeptTip(k, rec) end)
            p:Text("friz", 13, DG.QUALITY[k.q] or INK, U.ItemName(k.item), 104, 14, "l", { room = xr - 160 })
            U.Num(p, U.Day(k.t), xr - 6, 14)
        end)
    end
    DG.Tail(pen, o)
end

---------------------------------------------------------------- the right page

local function NightsView(pen, o, v)
    local R = DG.PAGE.right
    local list = v.nights
    pen:Title("The Nights", #list > 0 and (U.Plural(#list, "night") .. D .. "click a night to open it") or nil, RCX)
    if #list == 0 then U.Nothing(pen, RCX, 400, "Only their totals are shared, not their nights.") return end
    local cols = { { "Date", 608, "l", by = function(x) return x.t end, main = true }, { "Bosses", 730, by = function(x) return x.n end },
        { "Wipes", 784, by = function(x) return x.wipes end }, { "Deaths", 842, by = function(x) return x.deaths end },
        { "Epics", 892, by = function(x) return x.epics end }, { "Time", 956, by = function(x) return x.secs end } }
    U.Heads(pen, R.head, 598, 988, cols, "nights")
    -- by month, unless it's sorted by something else than its date
    local sorted, by = U.Sorted(list, cols, "nights")
    local flat = (not by or by == "Date") and U.ByMonth(sorted, "night" .. o.id) or {}
    if by and by ~= "Date" then for k, x in ipairs(sorted) do flat[k] = { e = x, k = k } end end
    DG.Rows(pen, "nights", o.id .. DG.state.who .. U.SortSig("nights"), #flat, 20, function(p, i, x1)
        local f = flat[i]
        if f.month then
            local w, dd, ep, s = 0, 0, 0, 0
            for _, x in ipairs(f.month.list) do w, dd, ep, s = w + (x.wipes or 0), dd + (x.deaths or 0), ep + (x.epics or 0), s + x.secs end
            U.MonthBar(p, f.month, "night", 608, R.x0, x1, 20, { { w, 784 }, { dd, 842 }, { ep, 892 }, { U.Dur(s), 956 } })
            return
        end
        local x = f.e
        if f.k % 2 == 1 then p:Band(R.x0, 0, x1, 20) end
        p:Row(R.x0, 0, x1, 20, function() return DG.RunTip({ o = o, run = x.run, t = x.t, n = x.n }, "Click to open the night") end, function() DG.Night(x.t) end)
        p:Text("friz", 13, RUBRIC, U.Day(x.t), 608, 15)
        U.Num(p, x.n .. " of " .. #v.bosses, 730, 15)
        if x.wipes then U.Num(p, x.wipes, 784, 15, U.Bad(x.wipes)) end
        if x.deaths then U.Num(p, x.deaths, 842, 15, U.Bad(x.deaths)) end
        if x.epics then U.Num(p, x.epics, 892, 15, x.epics > 0 and U.EPIC or FADED) end
        U.Num(p, U.Dur(x.secs), 956, 15)
        p:Go(972, 15)
    end, 192)
end

-- One night: who came, then its bosses in the order they fell, each with
-- what it dropped; the ones fought but still standing at the end.
local function NightView(pen, o, v, x)
    local function At(t) return (date("%I:%M", t):gsub("^0", "")) end
    local run = x.run
    -- the whole date, short enough to leave the way back its corner (ChronDungeons.lua, Render)
    pen:Title((date("%B %d", x.t):gsub(" 0", " ")), x.n .. " of " .. #v.bosses .. (run.stop and (D .. At(x.t) .. " to " .. At(run.stop)) or (D .. U.Dur(x.secs))), RCX)
    local top = 178
    if #x.came > 0 then
        pen:Sub(U.Plural(#x.came, "raider"), 608, 186, 984)
        top = DG.Names(pen, x.came, 608, 204, 980, 12, 16) + 8
    end
    local rows, seen = {}, {}
    for _, f in ipairs(x.fell) do rows[#rows + 1] = f seen[f.name] = true end
    for _, b in ipairs(v.bosses) do if not seen[b.name] and x.tried[b.name] then rows[#rows + 1] = { name = b.name, stands = true } end end
    if #rows == 0 then U.Nothing(pen, RCX, 420, "No boss was fought this night.") return end
    local function Is(b) return DL.RaidBoss(o.id, b) end
    local h = math.max(36, math.min(38, math.floor((636 - top) / #rows)))
    DG.Rows(pen, "fell", o.id .. x.t, #rows, h, function(p, i, x1)
        local e = rows[i]
        local wipes, m = x.tried[e.name] or 0, h / 2
        local drops, epics, once = DG.DropsOf(DG.Loot(run), e.name, Is), {}, {}
        for _, d in ipairs(drops) do
            if not d.again then once[#once + 1] = d if Epic(d) then epics[#epics + 1] = d end end
        end
        if i % 2 == 1 then p:Band(596, 0, x1, h) end
        local hot = p:Row(596, 0, x1, h, function()
            local note = e.stands and (U.Plural(wipes, "wipe") .. ", still standing")
                or (wipes > 0 and U.Plural(wipes, "wipe") .. ", then " or "") .. (e.dur and U.Clock(e.dur) or "slain")
            return DG.DropsTip(e.name, note, drops, o)
        end)
        p:Fill(FADED, 0.6, 659, i == 1 and m or 0, 661, i == #rows and m or h, "ARTWORK", 0)
        if e.t then p:Text("friz", 12, FADED, At(e.t), 638, m + 5, "r") end
        p:Seal(i, 660, m, 11, not e.stands, true)
        local right = e.stands and U.Plural(wipes, "wipe") or e.dur and U.Clock(e.dur)
        if right then p:Text("friz", 13, FADED, right, 970, 15, "r") end
        local tries = not e.stands and wipes > 0 and U.Plural(wipes, "wipe")
        local w = p:Text("friz", 13, e.stands and RUBRIC or INK, e.name, 682, 15, "l", { room = tries and 232 - Book.Measure("gari", 14, tries) or 236 })
        if tries then
            if 692 + w + Book.Measure("gari", 14, tries .. " first") <= 924 then tries = tries .. " first" end
            p:Text("gari", 14, RUBRIC, tries, 924, 15, "r")
        end
        if e.stands then p:Text("gari", 13, FADED, "still standing", 682, h - 5)
        else DG.Items(p, #epics > 0 and epics or once, 682, h - 5, 974, 13, 15, 1, function(d) return d.me and RUBRIC or nil end, hot) end
    end, top, 638)
end

local function BossView(pen, o, v)
    local R = DG.PAGE.right
    pen:Title("The Bosses", v.slain .. " of " .. #v.bosses .. " slain", RCX)
    local kx, wx = v.deaths and 804 or 860, v.deaths and 856 or 912
    local function Met(k) return function(b) return b.n + b.wipes + b.deaths > 0 and b[k] or nil end end
    local num = {}
    for i, b in ipairs(v.bosses) do num[b] = i end
    local cols = { { "Boss", 634, "l", by = function(b) return num[b] end, up = true, main = true, what = "the order they stand in" }, { "Kills", kx, by = Met("n") }, { "Wipes", wx, by = Met("wipes") } }
    if v.deaths then cols[#cols + 1] = { "Deaths", 912, by = Met("deaths") } end
    cols[#cols + 1] = { "Fastest", 974, by = Met("fast"), up = true }
    U.Heads(pen, R.head, 598, 988, cols, "bosses")
    local n = #v.bosses
    if n == 0 then U.Nothing(pen, RCX, 400, "No bosses known here yet.") return end
    local function Is(b) return DL.RaidBoss(o.id, b) end
    local all = {}
    for _, e in ipairs(v.drops) do all[#all + 1] = e.d end
    local h = math.max(22, math.min(34, math.floor(441 / n)))
    local list = U.Sorted(v.bosses, cols, "bosses")
    DG.Rows(pen, "bosses", o.id .. DG.state.who .. U.SortSig("bosses"), n, h, function(p, i, x1)
        local b, my = list[i], math.floor(h / 2 + 5)
        if i % 2 == 1 then p:Band(R.x0, 0, x1, h) end
        p:Row(R.x0, 0, x1, h, function()
            return DG.DropsTip(b.name, b.n > 0 and ("slain " .. U.Times(b.n)) or b.wipes > 0 and "still standing" or "not met yet", DG.DropsOf(all, b.name, Is), o)
        end)
        p:Seal(num[b], 616, h / 2, math.min(11, h / 2 - 2), b.n > 0, b.wipes > 0)
        p:Text("friz", 13, b.n > 0 and INK or b.wipes > 0 and RUBRIC or FADED, b.name, 634, my, "l", { room = kx - 30 - 634 })
        if b.n + b.wipes + b.deaths == 0 then p:Text("gari", 14, FADED, "not met yet", 970, my, "r") return end
        U.Num(p, b.n, kx, my, b.n > 0 and BG.GOOD or FADED)
        U.Num(p, b.wipes, wx, my, U.Bad(b.wipes))
        if v.deaths then U.Num(p, b.deaths, 912, my, U.Bad(b.deaths)) end
        if b.fast then U.Num(p, U.Clock(b.fast), 970, my, U.TIME) end
    end)
end

function DG.RaidPage(lp, rp, rec, o)
    local v, topic = Look(o), DG.TopicNow()
    Left(lp, rec, o, v)
    rp:Sheet(DG.PAGE.right)
    if not o.entered then       -- as a dungeon not run yet: one line, no tabs
        rp:Title("The Nights", nil, RCX)
        U.Nothing(rp, RCX, 400, U.NotYet("entered", o.name))
        return
    end
    if topic == "bosses" then BossView(rp, o, v)
    elseif topic == "loot" then DG.LootView(rp, o, v.drops)
    elseif topic == "with" then
        rp:Title("The Raiders", #v.came > 0 and (U.Plural(#v.came, "raider") .. " in " .. U.Plural(#o.log, "night")) or nil, RCX)
        if #v.came == 0 then U.Nothing(rp, RCX, 400, #o.log == 0 and "Only their totals are shared, not who came." or "Who came is written down with each night.")
        else
            DG.MateView(rp, o.id, v.came, { { "Nights", 826, function(m) return m.n end, "n" }, { "Epics won", 902, function(m) return m.epics > 0 and m.epics or nil end, "epics" },
                { "Last", 970, function(m) return U.Day(m.t) end, "t", "the last night" } })
        end
    else
        local night
        for _, x in ipairs(v.nights) do if x.t == DG.state.run then night = x end end
        if night then NightView(rp, o, v, night) else NightsView(rp, o, v) end
    end
    DG.PageTabs(rp, "raid", LABELS)
end
